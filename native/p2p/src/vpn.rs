//! The VPN, for the app's own connections alone: WireGuard to one of the official relays' VPN nodes, run inside this
//! process, behind a SOCKS5 proxy on this machine's loopback that the app sends its own HTTP and WebSocket traffic
//! through, as it does Tor's (src/tor.rs). Nothing else on the device goes through it: the rest of the computer keeps
//! its own route, so the free allowance is spent on Uplink's traffic and no one else's.
//!
//! There is no tunnel of the system's: no tun device, no administrator's rights, no VPN permission on a phone.
//! WireGuard's packets are made and read here by Cloudflare's boringtun (its `noise` module, the protocol and
//! nothing else), and what travels inside them, IPv4 and TCP and DNS, by smoltcp, a TCP/IP stack in Rust. A stream the
//! proxy is asked for is a TCP connection of smoltcp's, whose packets go to the peer in WireGuard's UDP datagrams; its
//! name is looked up through the tunnel, at the DNS server the configuration names, never on this device.
//!
//! - **One VPN for the process.** [`start`] takes a wg-quick configuration and the one SOCKS username the proxy
//!   accepts, binds the proxy on `127.0.0.1` at a port the system picks, and answers that port at once, before the
//!   handshake with the peer is done; a stream asked for meanwhile waits for it ([`FIRST_HANDSHAKE_TIME`]). Starting
//!   again while it runs switches to the new configuration (another node, another key) on the same port and username,
//!   and drops every stream of the old one. [`stop`] ends it all, and its threads are let go.
//! - **Its own threads.** It runs on a tokio runtime of its own (two threads, `ghost-vpn`), as Tor does, made by the
//!   first [`start`] and shut down by [`stop`].
//! - **The proxy is SOCKS5** (RFC 1928) with RFC 1929's username and password, which it insists on: a client that
//!   offers no authentication, or another username, is refused, so another program on the device cannot spend the
//!   person's allowance through it. CONNECT alone, to a name or an IPv4 address; an IPv6 address is answered "address
//!   type not supported" (the node's exit carries IPv4 alone). At most [`MAX_CONNECTIONS`] at once; a handshake has
//!   [`HANDSHAKE_TIME`] to be said.
//! - **Backpressure, not buffers.** Each stream holds a TCP socket of smoltcp's with fixed buffers ([`RX_BUFFER`],
//!   [`TX_BUFFER`]); what the app sends is read from it only as fast as the socket takes it, and what comes back only
//!   as fast as the app reads it, so a slow end slows the other by TCP's own window.
//! - **Idle when nothing flows.** The tunnel's task wakes for a datagram, for a stream that has something to send, for
//!   smoltcp's own timers, and four times a second for WireGuard's (keepalives, rekeying, retries), and not otherwise.
//!
//! What a stream does that fails is answered with RFC 1928's reply codes (src/tor.rs's [`reply`]), and the stream is
//! closed.

use std::{
    collections::VecDeque,
    future::poll_fn,
    hash::{BuildHasher, Hasher},
    io,
    net::{Ipv4Addr, Ipv6Addr, SocketAddr, ToSocketAddrs},
    sync::{
        Arc, Mutex, MutexGuard,
        atomic::{AtomicU64, Ordering},
    },
    task::Poll,
    time::{Duration, Instant},
};

use base64::Engine as _;
use boringtun::{
    noise::{Tunn, TunnResult, errors::WireGuardError},
    x25519::{PublicKey, StaticSecret},
};
use smoltcp::{
    iface::{Config as IfaceConfig, Interface, SocketHandle, SocketSet},
    phy::{Device, DeviceCapabilities, Medium},
    socket::{dns, tcp},
    wire::{DnsQueryType, HardwareAddress, IpAddress, IpCidr, IpEndpoint},
};
use tokio::{
    io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt},
    net::{TcpListener, TcpStream, UdpSocket},
    runtime::Runtime,
    sync::{Notify, Semaphore, watch},
};
use tokio_util::sync::CancellationToken;
use zeroize::Zeroize;

pub use crate::tor::reply;
use crate::tor::reply_bytes;

/// What `ghost_vpn_state` answers: off (never started, or stopped).
pub const OFF: i32 = 0;
/// Started, and no handshake with the peer yet: streams asked for wait for one.
pub const CONNECTING: i32 = 1;
/// A handshake with the peer completed within [`HANDSHAKE_FRESH`].
pub const ON: i32 = 2;
/// No handshake within [`FIRST_HANDSHAKE_TIME`] of the start, or none for [`HANDSHAKE_FRESH`] since the last. It keeps
/// trying: a handshake that comes after puts it back to [`ON`].
pub const FAILED: i32 = 3;

/// What `ghost_vpn_start` answers, where it answers no port: an argument was missing, not UTF-8, or a username RFC 1929
/// cannot carry (empty, or longer than 255 bytes).
pub const BAD_ARGUMENT: i32 = -1;
/// The proxy could not listen on loopback (or its threads could not be made).
pub const NO_LISTENER: i32 = -2;
/// The configuration was not understood. `ghost_vpn_problem` says what of it.
pub const BAD_CONFIG: i32 = -3;
/// The peer's endpoint could not be resolved, or the tunnel's socket could not be made toward it.
pub const NO_ENDPOINT: i32 = -4;

/// SOCKS streams open at once, handshakes included. The next waits, in the system's queue, for one to end.
pub const MAX_CONNECTIONS: usize = 256;
/// How long a SOCKS client has to say what it wants, from the moment it is taken.
pub const HANDSHAKE_TIME: Duration = Duration::from_secs(10);
/// How long a stream asked for waits for the first handshake with the peer; and how long after a start the state is
/// [`CONNECTING`] before it is [`FAILED`].
pub const FIRST_HANDSHAKE_TIME: Duration = Duration::from_secs(20);
/// How old the last handshake may be for the VPN to count as [`ON`]: WireGuard's own REJECT_AFTER_TIME, past which a
/// session's keys are no longer taken. An idle tunnel is rekeyed every [`REKEY_IDLE`], well inside it.
pub const HANDSHAKE_FRESH: Duration = Duration::from_secs(180);
/// How old a session may grow on an idle tunnel before a new handshake is begun. boringtun rekeys by itself only when
/// data is being sent, so a tunnel that carries nothing but keepalives would otherwise go stale and look failed.
pub const REKEY_IDLE: Duration = Duration::from_secs(120);
/// How long a name may take to be looked up through the tunnel. smoltcp asks again over 10 seconds by itself.
pub const RESOLVE_TIME: Duration = Duration::from_secs(15);
/// How long a TCP connection may take to be made through the tunnel, after its name is found.
pub const CONNECT_TIME: Duration = Duration::from_secs(30);
/// How often WireGuard's timers are looked at: keepalives, rekeying, handshakes to try again. boringtun keeps them to
/// the second, so a quarter of one is more than enough, and is what an idle tunnel wakes for.
pub const TIMER_TICK: Duration = Duration::from_millis(250);
/// Each stream's buffers. The receive buffer is TCP's window (scaled): with 128 KiB a stream carries about 20 Mbit/s
/// over a path with 50 ms between the ends, plenty for a messenger, and 256 streams at most hold 48 MiB.
pub const RX_BUFFER: usize = 128 * 1024;
pub const TX_BUFFER: usize = 64 * 1024;
/// The MTU where the configuration gives none: wg-quick's own default.
pub const DEFAULT_MTU: u16 = 1420;
/// The keepalive where the configuration gives none: what the nodes' own configurations ask for, and what keeps a
/// router's mapping for the tunnel's UDP open.
pub const DEFAULT_KEEPALIVE: u16 = 25;
/// Packets held between smoltcp and WireGuard, each way. Past it, what comes in is dropped (TCP sends it again) and
/// smoltcp is told to wait.
const MAX_QUEUED_PACKETS: usize = 2048;
/// How long a stream that has ended may take to say goodbye properly (its FIN and the far end's) before it is reset.
const CLOSING_TIME: Duration = Duration::from_secs(30);
/// How often a handshake is begun again while the peer does not answer.
const RETRY_TIME: Duration = Duration::from_secs(5);
/// The longest problem kept, in bytes.
const MAX_PROBLEM: usize = 400;

/// A lock that a panic elsewhere has not made useless.
fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|poisoned| poisoned.into_inner())
}

/// At most [`MAX_PROBLEM`] bytes, cut where a character ends.
fn short(mut text: String) -> String {
    if text.len() > MAX_PROBLEM {
        let mut end = MAX_PROBLEM;
        while !text.is_char_boundary(end) {
            end -= 1;
        }
        text.truncate(end);
    }
    text
}

/// 64 bits nobody chose: for smoltcp's own randomness (TCP's first sequence numbers, DNS's ids and ports), the first
/// local port, and boringtun's session index. None of it is a secret: all of it travels inside the encrypted tunnel.
fn random() -> u64 {
    let mut hasher = std::collections::hash_map::RandomState::new().build_hasher();
    hasher.write_u128(Instant::now().elapsed().as_nanos() ^ std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_nanos()));
    hasher.finish()
}

// ---------------------------------------------------------------------------------------------------------------------
// The configuration.

/// What the VPN is told by a wg-quick configuration, the part of it that is used.
#[derive(Clone, PartialEq, Eq)]
pub struct Config {
    /// `[Interface] PrivateKey`.
    pub private_key: [u8; 32],
    /// `[Interface] Address`: the first IPv4 one (an IPv6 one is passed over).
    pub address: Ipv4Addr,
    /// `[Interface] DNS`: the first IPv4 server (a search domain or an IPv6 server is passed over).
    pub dns: Ipv4Addr,
    /// `[Interface] MTU`, or [`DEFAULT_MTU`].
    pub mtu: u16,
    /// `[Peer] PublicKey`.
    pub peer_public_key: [u8; 32],
    /// `[Peer] PresharedKey`, where there is one.
    pub preshared_key: Option<[u8; 32]>,
    /// `[Peer] Endpoint`: the host (a name or an address) and the port.
    pub endpoint_host: String,
    pub endpoint_port: u16,
    /// `[Peer] PersistentKeepalive` in seconds, or [`DEFAULT_KEEPALIVE`]; 0 (or `off`): none.
    pub keepalive: u16,
}

impl Drop for Config {
    fn drop(&mut self) {
        self.private_key.zeroize();
        if let Some(key) = self.preshared_key.as_mut() {
            key.zeroize();
        }
    }
}

impl std::fmt::Debug for Config {
    // Never the private or preshared key.
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("Config")
            .field("address", &self.address)
            .field("dns", &self.dns)
            .field("mtu", &self.mtu)
            .field("endpoint", &format_args!("{}:{}", self.endpoint_host, self.endpoint_port))
            .field("keepalive", &self.keepalive)
            .finish_non_exhaustive()
    }
}

/// Reads a wg-quick configuration: `[Interface]` with PrivateKey, Address, DNS and perhaps MTU; one `[Peer]` with
/// PublicKey, Endpoint, and perhaps PresharedKey and PersistentKeepalive. AllowedIPs is passed over (everything
/// through the proxy goes to the peer), as is anything else wg-quick knows (ListenPort, Table, PostUp...). Names are
/// taken in any case, `#` begins a comment. What is wrong is said in words, for `ghost_vpn_problem`.
pub fn parse(text: &str) -> Result<Config, String> {
    #[derive(PartialEq)]
    enum Section {
        None,
        Interface,
        Peer,
    }
    let mut section = Section::None;
    let (mut interfaces, mut peers) = (0, 0);
    let (mut private_key, mut address, mut dns, mut mtu) = (None, None, None, None);
    let (mut public_key, mut preshared_key, mut endpoint, mut keepalive) = (None, None, None, None);

    for (number, line) in text.lines().enumerate() {
        let number = number + 1;
        let line = line.split('#').next().unwrap_or("").trim();
        if line.is_empty() {
            continue;
        }
        if line.starts_with('[') {
            section = match line.to_ascii_lowercase().as_str() {
                "[interface]" => {
                    interfaces += 1;
                    Section::Interface
                }
                "[peer]" => {
                    peers += 1;
                    Section::Peer
                }
                _ => return Err(format!("line {number}: no such section as {line}")),
            };
            continue;
        }
        let Some((key, value)) = line.split_once('=') else { return Err(format!("line {number}: not a `name = value`")) };
        let (key, value) = (key.trim().to_ascii_lowercase(), value.trim());
        match (&section, key.as_str()) {
            // The name is not said back: on a line that is no `name = value` (`PrivateKey: …=`), what stands before the
            // one `=` there is, a key's padding, is the key itself.
            (Section::None, _) => return Err(format!("line {number}: a setting before any section")),
            (Section::Interface, "privatekey") => private_key = Some(key32(value).map_err(|e| format!("PrivateKey: {e}"))?),
            (Section::Interface, "address") => {
                if address.is_none() {
                    address = first_ipv4(value, true).map_err(|e| format!("Address: {e}"))?;
                }
            }
            (Section::Interface, "dns") => {
                if dns.is_none() {
                    dns = first_ipv4(value, false).map_err(|e| format!("DNS: {e}"))?;
                }
            }
            (Section::Interface, "mtu") => match value.parse::<u16>() {
                Ok(n) if (576..=9000).contains(&n) => mtu = Some(n),
                _ => return Err(format!("MTU: {value} is not one from 576 to 9000")),
            },
            (Section::Peer, "publickey") => public_key = Some(key32(value).map_err(|e| format!("PublicKey: {e}"))?),
            (Section::Peer, "presharedkey") => preshared_key = Some(key32(value).map_err(|e| format!("PresharedKey: {e}"))?),
            (Section::Peer, "endpoint") => endpoint = Some(host_port(value).ok_or_else(|| format!("Endpoint: {value} is not host:port"))?),
            (Section::Peer, "persistentkeepalive") => {
                keepalive = Some(if value.eq_ignore_ascii_case("off") {
                    0
                } else {
                    value.parse::<u16>().map_err(|_| format!("PersistentKeepalive: {value} is not a number of seconds"))?
                })
            }
            _ => {}
        }
    }

    if interfaces != 1 {
        return Err(format!("{interfaces} [Interface] sections, where one is needed"));
    }
    if peers != 1 {
        return Err(format!("{peers} [Peer] sections, where one is needed"));
    }
    let (endpoint_host, endpoint_port) = endpoint.ok_or("no Endpoint")?;
    Ok(Config {
        private_key: private_key.ok_or("no PrivateKey")?,
        address: address.ok_or("no IPv4 Address")?,
        dns: dns.ok_or("no IPv4 DNS server")?,
        mtu: mtu.unwrap_or(DEFAULT_MTU),
        peer_public_key: public_key.ok_or("no PublicKey")?,
        preshared_key,
        endpoint_host,
        endpoint_port,
        keepalive: keepalive.unwrap_or(DEFAULT_KEEPALIVE),
    })
}

/// A key as wg-quick writes one: 32 bytes in standard base64.
fn key32(value: &str) -> Result<[u8; 32], &'static str> {
    let mut bytes = base64::engine::general_purpose::STANDARD.decode(value).map_err(|_| "not base64")?;
    let key = <[u8; 32]>::try_from(bytes.as_slice()).map_err(|_| "not 32 bytes");
    bytes.zeroize();
    key
}

/// The first IPv4 address in a comma-separated list, with or without a prefix length (`10.64.3.17/32`). IPv6 ones are
/// passed over, and so (where `strict` is false: DNS's list may hold search domains) is anything that is no address.
fn first_ipv4(list: &str, strict: bool) -> Result<Option<Ipv4Addr>, String> {
    for item in list.split(',').map(str::trim).filter(|item| !item.is_empty()) {
        let (addr, prefix) = item.split_once('/').map_or((item, None), |(addr, prefix)| (addr, Some(prefix)));
        if let Ok(v4) = addr.parse::<Ipv4Addr>() {
            if let Some(prefix) = prefix
                && !matches!(prefix.parse::<u8>(), Ok(0..=32))
            {
                return Err(format!("{item} has no prefix length IPv4 can have"));
            }
            if v4.is_unspecified() || v4.is_broadcast() || v4.is_multicast() {
                return Err(format!("{item} is no one host's address"));
            }
            return Ok(Some(v4));
        }
        if addr.parse::<Ipv6Addr>().is_err() && strict {
            return Err(format!("{item} is not an address"));
        }
    }
    Ok(None)
}

/// `host:port`, `[v6]:port`, or `v4:port`.
fn host_port(value: &str) -> Option<(String, u16)> {
    let (host, port) = value.rsplit_once(':')?;
    let host = host.strip_prefix('[').and_then(|h| h.strip_suffix(']')).unwrap_or(host);
    let port: u16 = port.parse().ok().filter(|&p| p != 0)?;
    (!host.is_empty() && !host.contains(char::is_whitespace)).then(|| (host.to_string(), port))
}

/// The endpoint's address, by the system's resolver: an IPv4 one where there is one (the nodes are reached over
/// IPv4 first), or whatever came first.
fn resolve_endpoint(config: &Config) -> Result<SocketAddr, String> {
    let found: Vec<SocketAddr> = (config.endpoint_host.as_str(), config.endpoint_port)
        .to_socket_addrs()
        .map_err(|e| format!("the VPN server {} could not be found: {e}", config.endpoint_host))?
        .collect();
    found.iter().find(|a| a.is_ipv4()).or(found.first()).copied().ok_or_else(|| format!("the VPN server {} has no address", config.endpoint_host))
}

// ---------------------------------------------------------------------------------------------------------------------
// One VPN for the process.

/// The VPN while it runs: its threads, the proxy's port, and what the proxy shares with every stream.
struct Run {
    runtime: Runtime,
    port: u16,
    shared: Arc<Shared>,
}

/// What every stream of a run's proxy shares: the username it takes, and the tunnel there is now (replaced whole by a
/// start with another configuration).
struct Shared {
    user: Vec<u8>,
    tunnel: Mutex<Option<Arc<Tunnel>>>,
}

impl Shared {
    fn tunnel(&self) -> Option<Arc<Tunnel>> {
        lock(&self.tunnel).clone()
    }
}

/// The run there is, if any. Held only for a moment.
static RUN: Mutex<Option<Run>> = Mutex::new(None);
/// Held through the whole of a start or a stop, so that one never overlaps the other.
static CONTROL: Mutex<()> = Mutex::new(());
/// The problem of a start that failed while nothing ran, or the last run's once it is stopped.
static LAST_PROBLEM: Mutex<String> = Mutex::new(String::new());

/// Starts the VPN, or switches it to another configuration where it runs, and answers the proxy's port at once (the
/// same port on a switch, and the username given first is kept). The endpoint's name is resolved here, by the system,
/// once. Answers the port, or [`BAD_ARGUMENT`], [`NO_LISTENER`], [`BAD_CONFIG`] or [`NO_ENDPOINT`]; on a switch that
/// fails, the tunnel there was runs on and its problem says why the switch failed.
pub fn start(config: &str, user: &str) -> Result<u16, i32> {
    let _one = lock(&CONTROL);
    let running = lock(&RUN).as_ref().map(|run| (run.port, run.shared.clone(), run.runtime.handle().clone()));
    let failed = |code: i32, problem: String| {
        let problem = short(problem);
        match running.as_ref().and_then(|(_, shared, _)| shared.tunnel()) {
            Some(tunnel) => *lock(&tunnel.problem) = problem,
            None => *lock(&LAST_PROBLEM) = problem,
        }
        code
    };
    if running.is_none() && (user.is_empty() || user.len() > 255) {
        return Err(failed(BAD_ARGUMENT, "the proxy's username must be 1 to 255 bytes".into()));
    }
    let config = parse(config).map_err(|e| failed(BAD_CONFIG, format!("the VPN's configuration was not understood: {e}")))?;
    let endpoint = resolve_endpoint(&config).map_err(|e| failed(NO_ENDPOINT, e))?;

    if let Some((port, shared, handle)) = &running {
        let tunnel = {
            let _inside = handle.enter();
            Tunnel::start(&config, endpoint).map_err(|e| failed(NO_ENDPOINT, e))?
        };
        if let Some(old) = lock(&shared.tunnel).replace(tunnel) {
            old.closed.cancel();
        }
        return Ok(*port);
    }

    lock(&LAST_PROBLEM).clear();
    let listener = std::net::TcpListener::bind((Ipv4Addr::LOCALHOST, 0))
        .and_then(|listener| listener.set_nonblocking(true).map(|()| listener))
        .map_err(|e| failed(NO_LISTENER, format!("the proxy could not listen on loopback: {e}")))?;
    let port = listener.local_addr().map_err(|e| failed(NO_LISTENER, format!("the proxy has no port: {e}")))?.port();
    let runtime = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(2)
        .thread_name("ghost-vpn")
        .enable_all()
        .build()
        .map_err(|e| failed(NO_LISTENER, format!("the VPN's threads could not be made: {e}")))?;
    let shared = {
        let _inside = runtime.enter();
        let tunnel = Tunnel::start(&config, endpoint).map_err(|e| failed(NO_ENDPOINT, e))?;
        let listener = TcpListener::from_std(listener).map_err(|e| failed(NO_LISTENER, format!("the proxy could not listen: {e}")))?;
        let shared = Arc::new(Shared { user: user.as_bytes().to_vec(), tunnel: Mutex::new(Some(tunnel)) });
        runtime.spawn(serve(listener, shared.clone()));
        shared
    };
    *lock(&RUN) = Some(Run { runtime, port, shared });
    Ok(port)
}

/// Stops the VPN: the proxy, every stream through it, the tunnel, and its threads. Nothing happens where it is off.
pub fn stop() {
    let _one = lock(&CONTROL);
    let Some(run) = lock(&RUN).take() else { return };
    let Run { runtime, shared, .. } = run;
    if let Some(tunnel) = lock(&shared.tunnel).take() {
        *lock(&LAST_PROBLEM) = tunnel.problem();
        tunnel.closed.cancel();
    }
    // Every task is dropped where it waits, and with them every socket.
    runtime.shutdown_timeout(Duration::from_secs(2));
}

/// [`OFF`], [`CONNECTING`], [`ON`] or [`FAILED`].
pub fn state() -> i32 {
    current().map_or(OFF, |tunnel| tunnel.state())
}

/// Bytes received from the peer and sent to it, in UDP datagrams, since the tunnel there is now was started: what the
/// node counts against the allowance. None while off.
pub fn stats() -> Option<(u64, u64)> {
    current().map(|tunnel| (tunnel.rx.load(Ordering::Relaxed), tunnel.tx.load(Ordering::Relaxed)))
}

/// What is wrong, while it runs (why it is failing, what a switch to another configuration ran into); while it is
/// off, why it could not start, or the last run's. Empty where there is nothing.
pub fn problem() -> String {
    match current() {
        Some(tunnel) => tunnel.problem(),
        None => lock(&LAST_PROBLEM).clone(),
    }
}

fn current() -> Option<Arc<Tunnel>> {
    lock(&RUN).as_ref().and_then(|run| run.shared.tunnel())
}

// ---------------------------------------------------------------------------------------------------------------------
// The tunnel: WireGuard to the peer, and smoltcp inside it.

/// One configuration's tunnel: its TCP/IP, how it stands, and what it has carried. Its task (`engine`) holds
/// boringtun's state and the UDP socket; the streams reach smoltcp through `stack`, each for a moment at a time.
struct Tunnel {
    stack: Mutex<Stack>,
    /// Told whenever a stream has given smoltcp something to send or taken something it had received, so that the
    /// engine polls it.
    kick: Notify,
    /// Cancelled when the tunnel is replaced or stopped: its engine and every stream through it end.
    closed: CancellationToken,
    started: Instant,
    /// When the last handshake with the peer completed, in milliseconds after `started`, plus one; 0: none yet.
    handshake_at: AtomicU64,
    /// True from the first handshake: what a stream asked for before it waits for.
    up: watch::Sender<bool>,
    rx: AtomicU64,
    tx: AtomicU64,
    problem: Mutex<String>,
    /// The endpoint, as the problem names it.
    endpoint: String,
}

impl Tunnel {
    /// Makes the tunnel's UDP socket toward `endpoint` and its stack, and starts its engine on the runtime the caller
    /// has entered. The first handshake is sent at once.
    fn start(config: &Config, endpoint: SocketAddr) -> Result<Arc<Tunnel>, String> {
        let local: SocketAddr = if endpoint.is_ipv4() { (Ipv4Addr::UNSPECIFIED, 0).into() } else { (Ipv6Addr::UNSPECIFIED, 0).into() };
        let udp = std::net::UdpSocket::bind(local)
            .and_then(|udp| udp.connect(endpoint).map(|()| udp))
            .and_then(|udp| udp.set_nonblocking(true).map(|()| udp))
            .and_then(UdpSocket::from_std)
            .map_err(|e| format!("the VPN's socket toward {endpoint} could not be made: {e}"))?;
        let tunn = Tunn::new(
            StaticSecret::from(config.private_key),
            PublicKey::from(config.peer_public_key),
            config.preshared_key,
            (config.keepalive > 0).then_some(config.keepalive),
            // boringtun keeps the low 8 bits of its index for itself.
            (random() as u32) >> 8,
            None,
        );
        let tunnel = Arc::new(Tunnel {
            stack: Mutex::new(Stack::new(config)),
            kick: Notify::new(),
            closed: CancellationToken::new(),
            started: Instant::now(),
            handshake_at: AtomicU64::new(0),
            up: watch::Sender::new(false),
            rx: AtomicU64::new(0),
            tx: AtomicU64::new(0),
            problem: Mutex::new(String::new()),
            endpoint: format!("{}:{}", config.endpoint_host, config.endpoint_port),
        });
        tokio::spawn(engine(tunnel.clone(), tunn, udp));
        Ok(tunnel)
    }

    fn since_handshake(&self, now: Instant) -> Option<Duration> {
        match self.handshake_at.load(Ordering::Relaxed) {
            0 => None,
            at => Some(now.saturating_duration_since(self.started + Duration::from_millis(at - 1))),
        }
    }

    fn state(&self) -> i32 {
        let now = Instant::now();
        state_of(now.saturating_duration_since(self.started), self.since_handshake(now))
    }

    fn problem(&self) -> String {
        let problem = lock(&self.problem).clone();
        if !problem.is_empty() || self.state() != FAILED {
            return problem;
        }
        match self.since_handshake(Instant::now()) {
            None => format!("no answer from the VPN server {} in {} seconds", self.endpoint, FIRST_HANDSHAKE_TIME.as_secs()),
            Some(age) => format!("no handshake with the VPN server {} for {} seconds", self.endpoint, age.as_secs()),
        }
    }

    /// Notes a handshake `age` old, where it is newer than the last: the first lets waiting streams go, and any clears
    /// the problem there was.
    fn handshaken(&self, age: Duration) {
        let Some(at) = Instant::now().checked_sub(age) else { return };
        let ms = at.saturating_duration_since(self.started).as_millis() as u64 + 1;
        if self.handshake_at.fetch_max(ms, Ordering::Relaxed) < ms {
            lock(&self.problem).clear();
            self.up.send_replace(true);
        }
    }

    fn set_problem(&self, problem: String) {
        *lock(&self.problem) = short(problem);
    }

    /// Waits for the first handshake, [`FIRST_HANDSHAKE_TIME`] at most. True where there has been one.
    async fn wait_up(&self) -> bool {
        let mut up = self.up.subscribe();
        matches!(tokio::time::timeout(FIRST_HANDSHAKE_TIME, up.wait_for(|up| *up)).await, Ok(Ok(_)))
    }
}

/// The state from how long the tunnel has run and how old its last handshake is.
pub fn state_of(since_start: Duration, since_handshake: Option<Duration>) -> i32 {
    match since_handshake {
        None if since_start < FIRST_HANDSHAKE_TIME => CONNECTING,
        None => FAILED,
        Some(age) if age < HANDSHAKE_FRESH => ON,
        Some(_) => FAILED,
    }
}

/// smoltcp's side: the interface, its sockets (the DNS one, and each stream's TCP one), and the packets between it and
/// WireGuard.
struct Stack {
    iface: Interface,
    device: Queues,
    sockets: SocketSet<'static>,
    dns: SocketHandle,
    /// smoltcp's clock begins at the tunnel's start.
    origin: Instant,
    next_port: u16,
    /// Streams that have ended, each with when it is to be reset if it has not finished closing by then.
    closing: Vec<(SocketHandle, Instant)>,
}

/// The local ports a stream's TCP connection is made from: IANA's dynamic range.
const FIRST_PORT: u16 = 49152;

impl Stack {
    fn new(config: &Config) -> Stack {
        let seed = random();
        let mut device = Queues { rx: VecDeque::new(), tx: Vec::new(), mtu: usize::from(config.mtu) };
        let mut iface_config = IfaceConfig::new(HardwareAddress::Ip);
        iface_config.random_seed = seed;
        let origin = Instant::now();
        let mut iface = Interface::new(iface_config, &mut device, smoltcp::time::Instant::ZERO);
        iface.update_ip_addrs(|addrs| {
            let _ = addrs.push(IpCidr::new(IpAddress::Ipv4(config.address), 32));
        });
        // Everything is off this /32, through the peer: smoltcp asks for a gateway, and over IP alone (no Ethernet, so
        // no neighbour to look up) any address will do as one.
        let _ = iface.routes_mut().add_default_ipv4_route(config.address);
        let mut sockets = SocketSet::new(Vec::new());
        let dns = sockets.add(dns::Socket::new(&[IpAddress::Ipv4(config.dns)], Vec::new()));
        let next_port = FIRST_PORT + (seed >> 48) as u16 % (u16::MAX - FIRST_PORT);
        Stack { iface, device, sockets, dns, origin, next_port, closing: Vec::new() }
    }

    fn now(&self) -> smoltcp::time::Instant {
        smoltcp::time::Instant::from_micros(self.origin.elapsed().as_micros() as i64)
    }

    /// A local port no TCP socket here has.
    fn local_port(&mut self) -> u16 {
        loop {
            let port = self.next_port;
            self.next_port = if port == u16::MAX { FIRST_PORT } else { port + 1 };
            let taken = self.sockets.iter().any(|(_, socket)| match socket {
                smoltcp::socket::Socket::Tcp(tcp) => tcp.local_endpoint().is_some_and(|e| e.port == port),
                _ => false,
            });
            if !taken {
                return port;
            }
        }
    }

    /// Polls smoltcp: what came in is taken to the sockets, and what they have to send is put out. Streams that have
    /// finished closing are let go. Answers when it next wants to be polled.
    fn poll(&mut self) -> Option<Duration> {
        let now = self.now();
        let Stack { iface, device, sockets, closing, .. } = self;
        iface.poll(now, device, sockets);
        let wall = Instant::now();
        closing.retain(|&(handle, deadline)| {
            let socket = sockets.get_mut::<tcp::Socket>(handle);
            match socket.state() {
                tcp::State::Closed | tcp::State::TimeWait => {
                    sockets.remove(handle);
                    false
                }
                _ => {
                    if wall >= deadline {
                        socket.abort();
                    }
                    true
                }
            }
        });
        iface.poll_delay(now, sockets).map(Duration::from)
    }
}

/// The device smoltcp sends and receives through: two queues of IP packets, the engine's to fill and empty.
struct Queues {
    rx: VecDeque<Vec<u8>>,
    tx: Vec<Vec<u8>>,
    mtu: usize,
}

struct RxToken(Vec<u8>);
struct TxToken<'a>(&'a mut Vec<Vec<u8>>);

impl smoltcp::phy::RxToken for RxToken {
    fn consume<R, F: FnOnce(&[u8]) -> R>(self, f: F) -> R {
        f(&self.0)
    }
}

impl smoltcp::phy::TxToken for TxToken<'_> {
    fn consume<R, F: FnOnce(&mut [u8]) -> R>(self, len: usize, f: F) -> R {
        let mut packet = vec![0u8; len];
        let answer = f(&mut packet);
        self.0.push(packet);
        answer
    }
}

impl Device for Queues {
    type RxToken<'a> = RxToken;
    type TxToken<'a> = TxToken<'a>;

    fn receive(&mut self, _now: smoltcp::time::Instant) -> Option<(RxToken, TxToken<'_>)> {
        let packet = self.rx.pop_front()?;
        Some((RxToken(packet), TxToken(&mut self.tx)))
    }

    fn transmit(&mut self, _now: smoltcp::time::Instant) -> Option<TxToken<'_>> {
        (self.tx.len() < MAX_QUEUED_PACKETS).then(|| TxToken(&mut self.tx))
    }

    fn capabilities(&self) -> DeviceCapabilities {
        let mut capabilities = DeviceCapabilities::default();
        capabilities.medium = Medium::Ip;
        capabilities.max_transmission_unit = self.mtu;
        capabilities
    }
}

/// Sends one datagram to the peer, and counts it.
async fn send(udp: &UdpSocket, tunnel: &Tunnel, datagram: &[u8]) {
    match udp.send(datagram).await {
        Ok(n) => {
            tunnel.tx.fetch_add(n as u64, Ordering::Relaxed);
        }
        Err(e) => tunnel.set_problem(format!("the VPN server {} could not be sent to: {e}", tunnel.endpoint)),
    }
}

/// The tunnel's one task, for as long as it lasts: datagrams from the peer into smoltcp, smoltcp's packets out to the
/// peer, and WireGuard's timers. Wakes only for one of those, for a stream, or for smoltcp's own timers.
async fn engine(tunnel: Arc<Tunnel>, mut tunn: Tunn, udp: UdpSocket) {
    let mut incoming = vec![0u8; 65536];
    // boringtun writes a datagram into this: a packet and 32 bytes more, at least 148.
    let mut scratch = vec![0u8; 65536 + 64];
    let mut ticks = tokio::time::interval(TIMER_TICK);
    ticks.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Delay);
    let mut retry_at = Instant::now() + RETRY_TIME;
    let mut delay: Option<Duration> = None;

    if let TunnResult::WriteToNetwork(datagram) = tunn.format_handshake_initiation(&mut scratch, false) {
        send(&udp, &tunnel, datagram).await;
    }

    loop {
        let sleep = tokio::time::sleep(delay.unwrap_or(Duration::ZERO));
        tokio::select! {
            biased;
            _ = tunnel.closed.cancelled() => return,
            got = udp.recv(&mut incoming) => {
                match got {
                    Ok(n) => {
                        datagram(&tunnel, &mut tunn, &udp, &incoming[..n], &mut scratch).await;
                        // Whatever else is already there, before smoltcp is polled.
                        for _ in 0..256 {
                            match udp.try_recv(&mut incoming) {
                                Ok(n) => datagram(&tunnel, &mut tunn, &udp, &incoming[..n], &mut scratch).await,
                                Err(_) => break,
                            }
                        }
                    }
                    // A connected UDP socket hears of an ICMP error this way: the peer's port closed, say. Noted, and
                    // not a reason to spin.
                    Err(e) => {
                        tunnel.set_problem(format!("the VPN server {} could not be reached: {e}", tunnel.endpoint));
                        tokio::time::sleep(Duration::from_millis(100)).await;
                    }
                }
            }
            _ = tunnel.kick.notified() => {}
            _ = ticks.tick() => {
                let now = Instant::now();
                match tunn.update_timers(&mut scratch) {
                    TunnResult::WriteToNetwork(datagram) => send(&udp, &tunnel, datagram).await,
                    // boringtun gave up on a handshake (90 seconds with no answer): it is begun again, as long as the
                    // tunnel lasts.
                    TunnResult::Err(WireGuardError::ConnectionExpired) if now >= retry_at => {
                        retry_at = now + RETRY_TIME;
                        if let TunnResult::WriteToNetwork(datagram) = tunn.format_handshake_initiation(&mut scratch, false) {
                            send(&udp, &tunnel, datagram).await;
                        }
                    }
                    _ => {}
                }
                if tunn.time_since_last_handshake().is_some_and(|age| age >= REKEY_IDLE) && now >= retry_at {
                    retry_at = now + RETRY_TIME;
                    if let TunnResult::WriteToNetwork(datagram) = tunn.format_handshake_initiation(&mut scratch, false) {
                        send(&udp, &tunnel, datagram).await;
                    }
                }
            }
            _ = sleep, if delay.is_some() => {}
        }

        let (outgoing, next) = {
            let mut stack = lock(&tunnel.stack);
            let next = stack.poll();
            (std::mem::take(&mut stack.device.tx), next)
        };
        delay = next;
        for packet in outgoing {
            // With no session yet, boringtun queues the packet and answers with a handshake (or nothing, where one is
            // under way); the packet goes once the handshake is done.
            if let TunnResult::WriteToNetwork(datagram) = tunn.encapsulate(&packet, &mut scratch) {
                send(&udp, &tunnel, datagram).await;
            }
        }
        if let Some(age) = tunn.time_since_last_handshake() {
            tunnel.handshaken(age);
        }
    }
}

/// One datagram from the peer: a handshake's answer (and what was waiting for it, sent now), a keepalive, or a packet
/// for smoltcp.
async fn datagram(tunnel: &Tunnel, tunn: &mut Tunn, udp: &UdpSocket, bytes: &[u8], scratch: &mut [u8]) {
    tunnel.rx.fetch_add(bytes.len() as u64, Ordering::Relaxed);
    let mut input = bytes;
    loop {
        match tunn.decapsulate(None, input, scratch) {
            TunnResult::WriteToNetwork(datagram) => {
                send(udp, tunnel, datagram).await;
                // As boringtun asks: again with nothing, until it has nothing more queued to send.
                input = &[];
            }
            TunnResult::WriteToTunnelV4(packet, _) => {
                let mut stack = lock(&tunnel.stack);
                if stack.device.rx.len() < MAX_QUEUED_PACKETS {
                    stack.device.rx.push_back(packet.to_vec());
                }
                return;
            }
            _ => return,
        }
    }
}

// ---------------------------------------------------------------------------------------------------------------------
// A stream: a TCP connection of smoltcp's.

/// A stream's TCP socket in the tunnel's stack. Let go of, it is closed (or reset, where it ended badly) and left for
/// the engine to remove once it has.
struct Stream {
    tunnel: Arc<Tunnel>,
    handle: SocketHandle,
    /// Reset rather than closed when let go.
    reset: bool,
}

impl Stream {
    /// A TCP connection to `to`, waited for until it is made or refused.
    async fn connect(tunnel: &Arc<Tunnel>, to: IpEndpoint) -> Result<Stream, u8> {
        let handle = {
            let mut stack = lock(&tunnel.stack);
            let mut socket = tcp::Socket::new(tcp::SocketBuffer::new(vec![0u8; RX_BUFFER]), tcp::SocketBuffer::new(vec![0u8; TX_BUFFER]));
            // What the app writes is sent as it comes (as the proxy's own TCP to the app has no delay), and backs off as a
            // lossy path asks.
            socket.set_nagle_enabled(false);
            socket.set_congestion_control(tcp::CongestionControl::Reno);
            let port = stack.local_port();
            let Stack { iface, sockets, .. } = &mut *stack;
            let handle = sockets.add(socket);
            if sockets.get_mut::<tcp::Socket>(handle).connect(iface.context(), to, port).is_err() {
                sockets.remove(handle);
                return Err(reply::HOST_UNREACHABLE);
            }
            handle
        };
        let mut stream = Stream { tunnel: tunnel.clone(), handle, reset: true };
        tunnel.kick.notify_one();
        poll_fn(|cx| {
            let mut stack = lock(&stream.tunnel.stack);
            let socket = stack.sockets.get_mut::<tcp::Socket>(stream.handle);
            match socket.state() {
                tcp::State::SynSent | tcp::State::SynReceived => {
                    socket.register_send_waker(cx.waker());
                    Poll::Pending
                }
                // Refused: the far end answered the SYN with a reset.
                tcp::State::Closed => Poll::Ready(Err(reply::CONNECTION_REFUSED)),
                _ => Poll::Ready(Ok(())),
            }
        })
        .await?;
        stream.reset = false;
        Ok(stream)
    }

    /// Some of `data` handed to the socket, once it has room: how much. An error once the stream cannot send.
    async fn send(&self, data: &[u8]) -> io::Result<usize> {
        let sent = poll_fn(|cx| {
            let mut stack = lock(&self.tunnel.stack);
            let socket = stack.sockets.get_mut::<tcp::Socket>(self.handle);
            if !socket.may_send() {
                return Poll::Ready(Err(io::Error::from(io::ErrorKind::BrokenPipe)));
            }
            match socket.send_slice(data) {
                Ok(0) => {
                    socket.register_send_waker(cx.waker());
                    Poll::Pending
                }
                Ok(n) => Poll::Ready(Ok(n)),
                Err(_) => Poll::Ready(Err(io::Error::from(io::ErrorKind::BrokenPipe))),
            }
        })
        .await?;
        self.tunnel.kick.notify_one();
        Ok(sent)
    }

    /// What has come in, into `buf`: how much; 0 once the far end is done sending. An error where it reset.
    async fn recv(&self, buf: &mut [u8]) -> io::Result<usize> {
        let got = poll_fn(|cx| {
            let mut stack = lock(&self.tunnel.stack);
            let socket = stack.sockets.get_mut::<tcp::Socket>(self.handle);
            if socket.can_recv() {
                return Poll::Ready(socket.recv_slice(buf).map_err(|_| io::Error::from(io::ErrorKind::ConnectionReset)));
            }
            if !socket.may_recv() {
                // Closed with nothing left: reset (a stream closed properly ends in CLOSE-WAIT or TIME-WAIT here).
                return Poll::Ready(if socket.state() == tcp::State::Closed { Err(io::Error::from(io::ErrorKind::ConnectionReset)) } else { Ok(0) });
            }
            socket.register_recv_waker(cx.waker());
            Poll::Pending
        })
        .await?;
        // Room was made in the window: the engine says so to the far end.
        self.tunnel.kick.notify_one();
        Ok(got)
    }

    /// The app is done sending: a FIN, after whatever is still to go.
    fn finish(&self) {
        lock(&self.tunnel.stack).sockets.get_mut::<tcp::Socket>(self.handle).close();
        self.tunnel.kick.notify_one();
    }
}

impl Drop for Stream {
    fn drop(&mut self) {
        let mut stack = lock(&self.tunnel.stack);
        let socket = stack.sockets.get_mut::<tcp::Socket>(self.handle);
        if self.reset { socket.abort() } else { socket.close() }
        stack.closing.push((self.handle, Instant::now() + CLOSING_TIME));
        drop(stack);
        self.tunnel.kick.notify_one();
    }
}

/// A DNS query of smoltcp's under way: cancelled where it is let go before it is answered.
struct Query {
    tunnel: Arc<Tunnel>,
    handle: Option<dns::QueryHandle>,
}

impl Drop for Query {
    fn drop(&mut self) {
        if let Some(handle) = self.handle.take() {
            let mut stack = lock(&self.tunnel.stack);
            let dns = stack.dns;
            stack.sockets.get_mut::<dns::Socket>(dns).cancel_query(handle);
        }
    }
}

/// `name`'s IPv4 address, asked of the configuration's DNS server through the tunnel (an A record).
async fn resolve(tunnel: &Arc<Tunnel>, name: &str) -> Result<Ipv4Addr, ()> {
    let handle = {
        let mut stack = lock(&tunnel.stack);
        let Stack { iface, sockets, dns, .. } = &mut *stack;
        sockets.get_mut::<dns::Socket>(*dns).start_query(iface.context(), name, DnsQueryType::A).map_err(|_| ())?
    };
    let mut query = Query { tunnel: tunnel.clone(), handle: Some(handle) };
    tunnel.kick.notify_one();
    poll_fn(|cx| {
        let mut stack = lock(&query.tunnel.stack);
        let dns = stack.dns;
        let socket = stack.sockets.get_mut::<dns::Socket>(dns);
        match socket.get_query_result(handle) {
            Err(dns::GetQueryResultError::Pending) => {
                socket.register_query_waker(handle, cx.waker());
                Poll::Pending
            }
            // Answered either way: the slot is free already.
            answer => {
                query.handle = None;
                #[allow(unreachable_patterns)]
                let v4 = answer.ok().and_then(|addrs| addrs.into_iter().find_map(|addr| match addr {
                    IpAddress::Ipv4(v4) => Some(v4),
                    _ => None,
                }));
                Poll::Ready(v4.ok_or(()))
            }
        }
    })
    .await
}

// ---------------------------------------------------------------------------------------------------------------------
// The proxy.

/// Takes SOCKS clients for as long as the run lasts, [`MAX_CONNECTIONS`] at most at once.
async fn serve(listener: TcpListener, shared: Arc<Shared>) {
    let places = Arc::new(Semaphore::new(MAX_CONNECTIONS));
    loop {
        let Ok(place) = places.clone().acquire_owned().await else { return };
        match listener.accept().await {
            Ok((client, _)) => {
                let shared = shared.clone();
                tokio::spawn(async move {
                    session(client, &shared).await;
                    drop(place);
                });
            }
            // Out of file handles, say: not a reason to spin.
            Err(_) => tokio::time::sleep(Duration::from_millis(100)).await,
        }
    }
}

/// One SOCKS client: its handshake, its stream through the tunnel there is now, and the bytes both ways until the
/// stream is over or the tunnel is replaced.
async fn session(mut client: TcpStream, shared: &Shared) {
    let _ = client.set_nodelay(true);
    let Ok(Ok(request)) = tokio::time::timeout(HANDSHAKE_TIME, handshake(&mut client, &shared.user)).await else { return };
    let Some(tunnel) = shared.tunnel() else {
        let _ = client.write_all(&reply_bytes(reply::GENERAL_FAILURE)).await;
        return;
    };
    let closed = tunnel.closed.clone();
    tokio::select! {
        _ = closed.cancelled() => {}
        _ = carry(client, request, &tunnel) => {}
    }
}

/// Opens the stream a request asks for and carries it, answering the client as RFC 1928 says.
async fn carry(mut client: TcpStream, request: Request, tunnel: &Arc<Tunnel>) {
    let answer = async {
        if !tunnel.wait_up().await {
            return Err(reply::NETWORK_UNREACHABLE);
        }
        let address = match &request.target {
            Target::Ip(v4) => *v4,
            Target::Name(name) => match tokio::time::timeout(RESOLVE_TIME, resolve(tunnel, name)).await {
                Ok(Ok(v4)) => v4,
                Ok(Err(())) => return Err(reply::HOST_UNREACHABLE),
                Err(_) => return Err(reply::TTL_EXPIRED),
            },
        };
        match tokio::time::timeout(CONNECT_TIME, Stream::connect(tunnel, IpEndpoint::new(IpAddress::Ipv4(address), request.port))).await {
            Ok(made) => made,
            Err(_) => Err(reply::TTL_EXPIRED),
        }
    };
    let mut stream = match answer.await {
        Ok(stream) => stream,
        Err(code) => {
            let _ = client.write_all(&reply_bytes(code)).await;
            return;
        }
    };
    if client.write_all(&reply_bytes(reply::SUCCEEDED)).await.is_err() {
        stream.reset = true;
        return;
    }
    if relay(client, &stream).await.is_err() {
        stream.reset = true;
    }
}

/// Copies both ways until both are done, or either fails. TCP has half-closed streams, so each way ends by itself:
/// the app shutting its writing half is a FIN to the far end, and the far end's FIN shuts the app's reading half.
async fn relay(client: TcpStream, stream: &Stream) -> io::Result<()> {
    let (mut reads, mut writes) = client.into_split();
    let up = async {
        let mut buf = vec![0u8; 16 * 1024];
        loop {
            let n = reads.read(&mut buf).await?;
            if n == 0 {
                stream.finish();
                return Ok::<_, io::Error>(());
            }
            let mut rest = &buf[..n];
            while !rest.is_empty() {
                let sent = stream.send(rest).await?;
                rest = &rest[sent..];
            }
        }
    };
    let down = async {
        let mut buf = vec![0u8; 16 * 1024];
        loop {
            let n = stream.recv(&mut buf).await?;
            if n == 0 {
                let _ = writes.shutdown().await;
                return Ok::<_, io::Error>(());
            }
            writes.write_all(&buf[..n]).await?;
        }
    };
    tokio::try_join!(up, down).map(|_| ())
}

// ---------------------------------------------------------------------------------------------------------------------
// SOCKS5, as bytes, with a username required.

/// Where a SOCKS client asked to go.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Target {
    /// A name, looked up through the tunnel.
    Name(String),
    Ip(Ipv4Addr),
}

/// What a SOCKS client asked for, once its handshake is read.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Request {
    pub target: Target,
    pub port: u16,
}

/// Why a handshake ended without a request. The stream is closed either way.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Refused {
    /// Not SOCKS5, cut short, or the client went: nothing more is said to it.
    Malformed,
    /// It did not offer a username and password: it was told no method it offered is taken (`05 ff`).
    NoMethod,
    /// Its username was not the one this proxy takes, or came in another version than RFC 1929's: it was told so
    /// (`01 01`).
    BadAuth,
    /// It asked for what is not done here, and had this reply.
    Replied(u8),
}

const SOCKS5: u8 = 5;
const AUTH_VERSION: u8 = 1;
const USER_PASS: u8 = 0x02;
const NO_ACCEPTABLE_METHOD: u8 = 0xff;
const CONNECT: u8 = 0x01;
const IPV4: u8 = 0x01;
const NAME: u8 = 0x03;
const IPV6: u8 = 0x04;

/// Reads a SOCKS5 client's greeting, its username and password (required, and the username must be `user`; the
/// password is taken and not looked at), and its request, and answers each step but the last: the caller answers the
/// request once the stream is open, or has failed. Nothing is read past the request.
pub async fn handshake<S: AsyncRead + AsyncWrite + Unpin>(s: &mut S, user: &[u8]) -> Result<Request, Refused> {
    let [version, count] = read_array(s).await?;
    if version != SOCKS5 {
        return Err(Refused::Malformed);
    }
    let mut methods = vec![0u8; count as usize];
    read(s, &mut methods).await?;
    if !methods.contains(&USER_PASS) {
        let _ = write(s, &[SOCKS5, NO_ACCEPTABLE_METHOD]).await;
        return Err(Refused::NoMethod);
    }
    write(s, &[SOCKS5, USER_PASS]).await?;
    let [version, length] = read_array(s).await?;
    if version != AUTH_VERSION {
        let _ = write(s, &[AUTH_VERSION, 1]).await;
        return Err(Refused::BadAuth);
    }
    let mut given = vec![0u8; length as usize];
    read(s, &mut given).await?;
    let [length] = read_array(s).await?;
    let mut password = vec![0u8; length as usize];
    read(s, &mut password).await?;
    if !same(&given, user) {
        let _ = write(s, &[AUTH_VERSION, 1]).await;
        return Err(Refused::BadAuth);
    }
    write(s, &[AUTH_VERSION, 0]).await?;

    let [version, command, _reserved, kind] = read_array(s).await?;
    if version != SOCKS5 {
        return Err(Refused::Malformed);
    }
    if command != CONNECT {
        return refuse(s, reply::COMMAND_NOT_SUPPORTED).await;
    }
    let target = match kind {
        IPV4 => Target::Ip(Ipv4Addr::from(read_array::<_, 4>(s).await?)),
        IPV6 => {
            // Read to the end first, so that what is refused is the address and not the stream.
            read_array::<_, 18>(s).await?;
            return refuse(s, reply::ADDRESS_TYPE_NOT_SUPPORTED).await;
        }
        NAME => {
            let [length] = read_array(s).await?;
            let mut name = vec![0u8; length as usize];
            read(s, &mut name).await?;
            let name = String::from_utf8(name).ok().filter(|name| !name.is_empty());
            let name_v6 = name.as_deref().is_some_and(|n| n.trim_start_matches('[').trim_end_matches(']').parse::<Ipv6Addr>().is_ok());
            match name {
                _ if name_v6 => {
                    read_array::<_, 2>(s).await?;
                    return refuse(s, reply::ADDRESS_TYPE_NOT_SUPPORTED).await;
                }
                Some(name) => match name.parse::<Ipv4Addr>() {
                    Ok(v4) => Target::Ip(v4),
                    Err(_) => Target::Name(name),
                },
                None => {
                    read_array::<_, 2>(s).await?;
                    return refuse(s, reply::HOST_UNREACHABLE).await;
                }
            }
        }
        _ => return refuse(s, reply::ADDRESS_TYPE_NOT_SUPPORTED).await,
    };
    let port = u16::from_be_bytes(read_array(s).await?);
    if port == 0 {
        return refuse(s, reply::HOST_UNREACHABLE).await;
    }
    Ok(Request { target, port })
}

/// Whether two byte strings are the same, in a time that says nothing of where they first differ: the username is
/// the one thing that keeps another program on the device out of the proxy.
fn same(a: &[u8], b: &[u8]) -> bool {
    a.len() == b.len() && std::hint::black_box(a.iter().zip(b).fold(0u8, |differ, (x, y)| differ | (x ^ y))) == 0
}

async fn refuse<S: AsyncWrite + Unpin>(s: &mut S, code: u8) -> Result<Request, Refused> {
    let _ = write(s, &reply_bytes(code)).await;
    Err(Refused::Replied(code))
}

async fn read<S: AsyncRead + Unpin>(s: &mut S, buf: &mut [u8]) -> Result<(), Refused> {
    s.read_exact(buf).await.map(|_| ()).map_err(|_: io::Error| Refused::Malformed)
}

async fn read_array<S: AsyncRead + Unpin, const N: usize>(s: &mut S) -> Result<[u8; N], Refused> {
    let mut buf = [0u8; N];
    read(s, &mut buf).await?;
    Ok(buf)
}

async fn write<S: AsyncWrite + Unpin>(s: &mut S, bytes: &[u8]) -> Result<(), Refused> {
    s.write_all(bytes).await.map_err(|_| Refused::Malformed)
}

#[cfg(test)]
pub(crate) mod tests;
