//! Tor, for the app's "Through Tor" mode: Arti (the Tor Project's own Tor, in Rust) behind a SOCKS5 proxy on this
//! machine's loopback, which the app sends all of its own HTTP and WebSocket traffic through (its relay, which may be
//! a `.onion` address, and every other web service it asks). Calls (WebRTC, UDP) never go through it: Tor carries
//! TCP streams and nothing else.
//!
//! Nothing of it runs until [`start`] is called (`ghost_tor_start`): no thread, no file, no socket. A person who never
//! turns Tor on runs none of it, but for one thing as the library is loaded: Arti's onion service client
//! (tor-hsclient) registers a description of its one kind of key with the `inventory` crate, which compiles that to an
//! initialiser (`__mod_init_func` on a Mac, `.init_array` on Android and Linux, `.CRT$XCU` on Windows). It links one
//! static record into a static list, an atomic swap of a pointer: no allocation, file, thread or socket, and nothing
//! else of Arti. It is the library's only initialiser; without onion services it would have none.
//!
//! - **One Tor for the process.** [`start`] makes Arti's client and binds the proxy on `127.0.0.1` at a port the system
//!   picks, and answers that port at once, before Tor has its directory. Bootstrapping goes on in the background, and
//!   a stream asked for meanwhile waits for it (two minutes at most, all told). Starting again while it runs answers
//!   the same port. [`stop`] ends it all: the proxy, every stream through it, and Arti, whose threads are let go.
//! - **Its own threads.** Tor runs on a tokio runtime of its own (two threads, `ghost-tor`), not the direct network's
//!   (src/ffi.rs). Made by [`start`] and shut down by [`stop`], so stopping takes every task of Tor's with it, Arti's
//!   own background work included, without asking Arti to wind each one down; Arti has no call that does. And the
//!   direct network's two threads are never held up by Tor's directory work (parsing thousands of relays'
//!   descriptors as it bootstraps), nor Tor's by them.
//! - **The proxy is SOCKS5** (RFC 1928, and RFC 1929's username and password): CONNECT alone, to a name (resolved at
//!   the far end of Tor, never on this device), an IPv4 or an IPv6 address. BIND and UDP ASSOCIATE are answered "not
//!   supported". At most [`MAX_CONNECTIONS`] at once; a handshake has [`HANDSHAKE_TIME`] to be said.
//! - **Isolation.** Streams whose SOCKS usernames differ never share a circuit: each username has an Arti isolation
//!   token of its own. The app gives the host it is reaching as the username, so no two services' traffic is ever
//!   carried together for an exit to tie together. Streams that sent no username share one token. The password is
//!   taken and ignored.
//! - **Onion services**: a `.onion` name is reached as an onion service, end to end inside Tor.
//!
//! What a stream does that fails is answered with RFC 1928's reply codes ([`reply_for`]), and the stream is closed.

use std::{
    collections::HashMap,
    io,
    net::{IpAddr, Ipv4Addr, Ipv6Addr},
    path::Path,
    sync::{
        Arc, Mutex, MutexGuard,
        atomic::{AtomicI32, Ordering},
    },
    time::Duration,
};

use arti_client::{
    DataStream, ErrorKind, HasKind, IsolationToken, StreamPrefs, TorAddr, TorClient,
    config::{BoolOrAuto, TorClientConfigBuilder},
};
use n0_future::StreamExt;
use tokio::{
    io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt},
    net::{TcpListener, TcpStream},
    runtime::Runtime,
    sync::Semaphore,
};
use tor_rtcompat::tokio::TokioRustlsRuntime;

/// What `ghost_tor_state` answers: off (never started, or stopped).
pub const OFF: i32 = 0;
/// Bootstrapping: the proxy takes streams, which wait for Tor to be ready.
pub const STARTING: i32 = 1;
/// Tor has what it needs to make circuits: a stream is begun the moment it is asked for.
pub const READY: i32 = 2;
/// Bootstrapping gave up. The proxy still takes streams, and each one has Arti try again; so does a second start.
pub const FAILED: i32 = 3;

/// What `ghost_tor_start` answers, where it answers no port: an argument was missing or not UTF-8.
pub const BAD_ARGUMENT: i32 = -1;
/// The proxy could not listen on loopback.
pub const NO_LISTENER: i32 = -2;
/// Tor could not be set up (its folders, its threads, its configuration). `ghost_tor_problem` says why.
pub const NO_TOR: i32 = -3;

/// SOCKS streams open at once, handshakes included. The next waits, in the system's queue, for one to end.
pub const MAX_CONNECTIONS: usize = 256;
/// How long a SOCKS client has to say what it wants, from the moment it is taken: a client that stalls there holds a
/// place for no longer.
pub const HANDSHAKE_TIME: Duration = Duration::from_secs(10);
/// How long a stream may take to be begun through Tor, from the end of its handshake: waiting for bootstrapping to
/// finish, a circuit, the exit's (or the onion service's) answer. Past it the client is answered "TTL expired".
pub const CONNECT_TIME: Duration = Duration::from_secs(120);
/// SOCKS usernames remembered, each with its isolation token. Past this many the map is emptied and begun again:
/// a name seen again then gets a new token, so streams are only ever more isolated by it, never less.
pub const MAX_USERNAMES: usize = 1024;
/// The longest problem kept, in bytes: enough to say what went wrong, not a log.
const MAX_PROBLEM: usize = 400;

/// RFC 1928's reply codes, the ones this proxy answers.
pub mod reply {
    /// The stream is open: what follows is the far end's.
    pub const SUCCEEDED: u8 = 0x00;
    /// Anything not said better below.
    pub const GENERAL_FAILURE: u8 = 0x01;
    /// An address Tor will not reach (this device, its network) or that the exit's policy refuses.
    pub const NOT_ALLOWED: u8 = 0x02;
    /// The exit could not reach the network the host is on, or no exit would take the stream.
    pub const NETWORK_UNREACHABLE: u8 = 0x03;
    /// No such host (the exit's lookup failed), an onion service that could not be found or reached, or a name that is
    /// no name.
    pub const HOST_UNREACHABLE: u8 = 0x04;
    /// The host refused the connection.
    pub const CONNECTION_REFUSED: u8 = 0x05;
    /// It took too long: Tor's own timeouts, the exit's, or [`super::CONNECT_TIME`].
    pub const TTL_EXPIRED: u8 = 0x06;
    /// BIND or UDP ASSOCIATE (or any command but CONNECT).
    pub const COMMAND_NOT_SUPPORTED: u8 = 0x07;
    /// An address type that is none of the three.
    pub const ADDRESS_TYPE_NOT_SUPPORTED: u8 = 0x08;
}

/// A lock that a panic elsewhere has not made useless.
fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|poisoned| poisoned.into_inner())
}

// ---------------------------------------------------------------------------------------------------------------------
// One Tor for the process.

/// How a run of Tor stands: what `ghost_tor_state`, `ghost_tor_progress` and `ghost_tor_problem` read. Each run has
/// its own, so that what is left of a run being shut down never writes over the next one's.
struct Status {
    state: AtomicI32,
    progress: AtomicI32,
    problem: Mutex<String>,
}

impl Status {
    fn set_problem(&self, problem: String) {
        *lock(&self.problem) = short(problem);
    }
}

/// Tor while it runs: its threads, the proxy's port, how it stands, and Arti's client.
struct Run {
    runtime: Runtime,
    port: u16,
    status: Arc<Status>,
    client: Arc<TorClient<TokioRustlsRuntime>>,
}

/// The run there is, if any. Held only for a moment: what reads how Tor stands never waits on a start or a stop.
static RUN: Mutex<Option<Run>> = Mutex::new(None);
/// Held through the whole of a start or a stop, so that one never overlaps the other.
static CONTROL: Mutex<()> = Mutex::new(());
/// The problem of a start that failed, or of the last run once it is stopped: what `ghost_tor_problem` says while
/// nothing runs.
static LAST_PROBLEM: Mutex<String> = Mutex::new(String::new());

/// Starts Tor (once for the process) and its proxy, and answers the proxy's port at once; bootstrapping goes on in
/// the background. Running already: the same port (and where bootstrapping had failed, it is begun again). The two
/// folders are made where missing: `state_dir` keeps what Tor learns and should keep (its guards), `cache_dir` the
/// directory it downloads, which may be deleted whenever Tor is off. Answers the port, or [`NO_LISTENER`] or
/// [`NO_TOR`].
pub fn start(state_dir: &Path, cache_dir: &Path) -> Result<u16, i32> {
    let _one = lock(&CONTROL);
    if let Some(run) = lock(&RUN).as_ref() {
        if run.status.state.load(Ordering::Relaxed) == FAILED {
            bootstrap(run);
        }
        return Ok(run.port);
    }
    lock(&LAST_PROBLEM).clear();
    let failed = |code: i32, problem: String| {
        *lock(&LAST_PROBLEM) = short(problem);
        code
    };

    // The port first: a listener that binds is what the caller is answered.
    let listener = std::net::TcpListener::bind((Ipv4Addr::LOCALHOST, 0))
        .and_then(|listener| listener.set_nonblocking(true).map(|()| listener))
        .map_err(|e| failed(NO_LISTENER, format!("the proxy could not listen on loopback: {e}")))?;
    let port = listener.local_addr().map_err(|e| failed(NO_LISTENER, format!("the proxy has no port: {e}")))?.port();

    let runtime = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(2)
        .thread_name("ghost-tor")
        .enable_all()
        .build()
        .map_err(|e| failed(NO_TOR, format!("Tor's threads could not be made: {e}")))?;
    let client = {
        let _inside = runtime.enter();
        client(&runtime, state_dir, cache_dir).map_err(|problem| failed(NO_TOR, problem))?
    };
    let status = Arc::new(Status { state: AtomicI32::new(STARTING), progress: AtomicI32::new(0), problem: Mutex::new(String::new()) });
    {
        let _inside = runtime.enter();
        let listener = TcpListener::from_std(listener).map_err(|e| failed(NO_LISTENER, format!("the proxy could not listen: {e}")))?;
        let proxy = Arc::new(Proxy { client: client.clone(), isolation: Isolation::new() });
        runtime.spawn(serve(listener, proxy));
        runtime.spawn(watch(client.clone(), status.clone()));
    }
    let run = Run { runtime, port, status, client };
    bootstrap(&run);
    *lock(&RUN) = Some(run);
    Ok(port)
}

/// Stops Tor: the proxy, every stream through it, and Arti. Its threads are given two seconds to let go of what they
/// hold (Arti's folders are locked while it runs), so that a start straight after finds them free. Nothing happens
/// where Tor is off.
pub fn stop() {
    let _one = lock(&CONTROL);
    let Some(run) = lock(&RUN).take() else { return };
    let Run { runtime, status, client, .. } = run;
    *lock(&LAST_PROBLEM) = lock(&status.problem).clone();
    drop(client);
    // Every task is dropped where it waits, streams and Arti's own work alike, and with them every socket.
    runtime.shutdown_timeout(Duration::from_secs(2));
}

/// [`OFF`], [`STARTING`], [`READY`] or [`FAILED`].
pub fn state() -> i32 {
    lock(&RUN).as_ref().map_or(OFF, |run| run.status.state.load(Ordering::Relaxed))
}

/// How far bootstrapping has come, 0 to 100 (100 only when [`READY`]). 0 while off.
pub fn progress() -> i32 {
    lock(&RUN).as_ref().map_or(0, |run| run.status.progress.load(Ordering::Relaxed))
}

/// The last problem: since Tor was last ready, while it runs (what has it stuck while it bootstraps, or why it gave
/// up); while it is off, why it could not start, or the last run's. Empty where there is none.
pub fn problem() -> String {
    match lock(&RUN).as_ref() {
        Some(run) => lock(&run.status.problem).clone(),
        None => lock(&LAST_PROBLEM).clone(),
    }
}

/// Arti's client, made (not bootstrapped) on `runtime`, which the caller has entered.
///
/// Storage: Arti checks the permissions of its folders and of every folder above them (fs-mistrust), and refuses to
/// run where any could be written by another user. That check is turned off here, for both folders. An app's private
/// folders are inside the system's own (Android's `/data/user/0/<app>`, a Mac app's container, Windows' AppData), and
/// those above them belong to the system and are laid out as the system sees fit: on Android, for one, the app's own
/// folder can be group-searchable, which the check takes for a fault, and Tor would never start. The protection the
/// check stands for, that no one else can write what Tor keeps, is the app sandbox's on a phone, and the user
/// account's on a desktop; and what is kept is a public directory and which relays this device uses as guards, never a
/// key.
fn client(runtime: &Runtime, state_dir: &Path, cache_dir: &Path) -> Result<Arc<TorClient<TokioRustlsRuntime>>, String> {
    for dir in [state_dir, cache_dir] {
        std::fs::create_dir_all(dir).map_err(|e| format!("Tor's folder {} could not be made: {e}", dir.display()))?;
    }
    // Arti's TLS (to the relays) is rustls with ring, the provider iroh already uses here: no OpenSSL, no aws-lc.
    // rustls asks for a provider for the whole process; one that is already there is kept.
    let _ = rustls::crypto::ring::default_provider().install_default();
    let mut config = TorClientConfigBuilder::from_directories(state_dir, cache_dir);
    config.storage().permissions().dangerously_trust_everyone();
    config.address_filter().allow_onion_addrs(true);
    let config = config.build().map_err(|e| format!("Tor's configuration was refused: {}", describe(&e)))?;
    TorClient::with_runtime(TokioRustlsRuntime::from(runtime.handle().clone()))
        .config(config)
        // Only while another run's threads still hold the folders' locks, as one just stopped may for a moment.
        .local_resource_timeout(Duration::from_secs(1))
        .create_unbootstrapped()
        .map_err(|e| format!("Tor could not be set up: {}", describe(&e)))
}

/// Bootstraps `run` in the background: its state is [`STARTING`] until the directory is in, [`READY`] then, or
/// [`FAILED`] (with the problem) where Arti gives up, which it does only after many tries over a long while; a
/// device that is offline stays [`STARTING`], and the problem says what has it stuck.
fn bootstrap(run: &Run) {
    run.status.state.store(STARTING, Ordering::Relaxed);
    let (client, status) = (run.client.clone(), run.status.clone());
    run.runtime.spawn(async move {
        match client.bootstrap().await {
            Ok(()) => ready(&status),
            Err(e) => {
                status.set_problem(format!("Tor could not bootstrap: {}", describe(&e)));
                status.state.store(FAILED, Ordering::Relaxed);
            }
        }
    });
}

/// Follows Arti's bootstrap events for the life of the run: the progress, whether it is ready, and what has it stuck.
/// Ready can be lost again (a device that slept for hours has a directory too old to use): the state is then
/// [`STARTING`] until Arti has a fresh one, which it fetches by itself.
async fn watch(client: Arc<TorClient<TokioRustlsRuntime>>, status: Arc<Status>) {
    let mut events = client.bootstrap_events();
    while let Some(now) = events.next().await {
        if now.ready_for_traffic() {
            ready(&status);
            continue;
        }
        status.progress.store(percent(now.as_frac()), Ordering::Relaxed);
        let _ = status.state.compare_exchange(READY, STARTING, Ordering::Relaxed, Ordering::Relaxed);
        if let Some(blockage) = now.blocked() {
            status.set_problem(format!("Tor is stuck: {blockage}"));
        }
    }
}

/// Tor is ready: 100, and any problem from before is over.
fn ready(status: &Status) {
    if status.state.swap(READY, Ordering::Relaxed) != READY {
        lock(&status.problem).clear();
    }
    status.progress.store(100, Ordering::Relaxed);
}

/// Arti's fraction as a percentage short of 100, which is kept for ready.
fn percent(fraction: f32) -> i32 {
    if fraction.is_nan() { 0 } else { ((fraction * 100.0).floor() as i32).clamp(0, 99) }
}

/// An error and what it came from, each said once: Arti's errors say little on their own.
fn describe(error: &dyn std::error::Error) -> String {
    let mut text = error.to_string();
    let mut source = error.source();
    while let Some(cause) = source {
        let more = cause.to_string();
        if !text.contains(&more) {
            text.push_str(": ");
            text.push_str(&more);
        }
        source = cause.source();
    }
    text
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

// ---------------------------------------------------------------------------------------------------------------------
// The proxy.

/// What every stream of a run's proxy shares: Arti's client, and the isolation tokens.
struct Proxy {
    client: Arc<TorClient<TokioRustlsRuntime>>,
    isolation: Isolation,
}

/// An isolation token for each SOCKS username (one for every stream that gave none): streams with different tokens
/// never share a circuit.
struct Isolation {
    anonymous: IsolationToken,
    named: Mutex<HashMap<Vec<u8>, IsolationToken>>,
}

impl Isolation {
    fn new() -> Self {
        Isolation { anonymous: IsolationToken::new(), named: Mutex::new(HashMap::new()) }
    }

    /// The token for streams that gave `user` (None: no username at all). The same name, the same token, until
    /// [`MAX_USERNAMES`] names have been seen and the map is begun again.
    fn token(&self, user: Option<&[u8]>) -> IsolationToken {
        let Some(user) = user else { return self.anonymous };
        let mut named = lock(&self.named);
        if named.len() >= MAX_USERNAMES && !named.contains_key(user) {
            named.clear();
        }
        *named.entry(user.to_vec()).or_insert_with(IsolationToken::new)
    }
}

/// Takes SOCKS clients for as long as the run lasts, [`MAX_CONNECTIONS`] at most at once.
async fn serve(listener: TcpListener, proxy: Arc<Proxy>) {
    let places = Arc::new(Semaphore::new(MAX_CONNECTIONS));
    loop {
        let Ok(place) = places.clone().acquire_owned().await else { return };
        match listener.accept().await {
            Ok((client, _)) => {
                let proxy = proxy.clone();
                tokio::spawn(async move {
                    session(client, &proxy).await;
                    drop(place);
                });
            }
            // Out of file handles, say: not a reason to spin.
            Err(_) => tokio::time::sleep(Duration::from_millis(100)).await,
        }
    }
}

/// One SOCKS client: its handshake, its stream begun through Tor, and the bytes both ways until either end closes.
async fn session(mut client: TcpStream, proxy: &Proxy) {
    let _ = client.set_nodelay(true);
    let Ok(Ok(request)) = tokio::time::timeout(HANDSHAKE_TIME, handshake(&mut client)).await else { return };
    let Ok(target) = request.tor_addr() else {
        let _ = client.write_all(&reply_bytes(reply::HOST_UNREACHABLE)).await;
        return;
    };
    let mut prefs = StreamPrefs::new();
    prefs.connect_to_onion_services(BoolOrAuto::Explicit(true));
    prefs.set_isolation(proxy.isolation.token(request.user.as_deref()));
    let stream = match tokio::time::timeout(CONNECT_TIME, proxy.client.connect_with_prefs(target, &prefs)).await {
        Ok(Ok(stream)) => stream,
        Ok(Err(e)) => {
            let _ = client.write_all(&reply_bytes(reply_for(e.kind()))).await;
            return;
        }
        Err(_) => {
            let _ = client.write_all(&reply_bytes(reply::TTL_EXPIRED)).await;
            return;
        }
    };
    if client.write_all(&reply_bytes(reply::SUCCEEDED)).await.is_err() {
        return;
    }
    let (client_reads, client_writes) = client.into_split();
    let (tor_reads, tor_writes) = DataStream::split(stream);
    relay(client_reads, client_writes, tor_reads, tor_writes).await;
}

/// Copies both ways until the stream is over, then lets every half go (which closes the Tor stream, if Tor has not).
///
/// Tor has no half-closed stream: ending the writing half of a Tor stream ends it both ways. So when the client is
/// done sending (it shuts its writing half: an HTTP client may, once its request is sent) what it sent is flushed into
/// Tor and the Tor stream is left open, for the answer to come back on; the stream is over when Tor's end closes (the
/// client's writing half is then shut too, so it sees the end), or when either side fails.
async fn relay<CR, CW, TR, TW>(mut client_reads: CR, mut client_writes: CW, mut tor_reads: TR, mut tor_writes: TW)
where
    CR: AsyncRead + Unpin,
    CW: AsyncWrite + Unpin,
    TR: AsyncRead + Unpin,
    TW: AsyncWrite + Unpin,
{
    // tokio's copy flushes whenever what it reads from has nothing more for now, so a short message is never left in
    // a half-filled Tor cell.
    let up = async {
        tokio::io::copy(&mut client_reads, &mut tor_writes).await?;
        tor_writes.flush().await
    };
    let down = async {
        let copied = tokio::io::copy(&mut tor_reads, &mut client_writes).await;
        let _ = client_writes.shutdown().await;
        copied
    };
    tokio::pin!(up, down);
    tokio::select! {
        _ = &mut down => {}
        sent = &mut up => {
            if sent.is_ok() {
                let _ = down.await;
            }
        }
    }
}

/// The RFC 1928 reply to an Arti error, by its kind.
pub fn reply_for(kind: ErrorKind) -> u8 {
    use ErrorKind as K;
    match kind {
        K::ForbiddenStreamTarget | K::ExitPolicyRejected | K::OnionServiceMissingClientAuth | K::OnionServiceWrongClientAuth => reply::NOT_ALLOWED,
        K::RemoteNetworkFailed | K::NoExit | K::NoPath => reply::NETWORK_UNREACHABLE,
        K::RemoteHostNotFound
        | K::RemoteHostResolutionFailed
        | K::InvalidStreamTarget
        | K::OnionServiceNotFound
        | K::OnionServiceNotRunning
        | K::OnionServiceConnectionFailed
        | K::OnionServiceProtocolViolation
        | K::OnionServiceAddressInvalid => reply::HOST_UNREACHABLE,
        K::RemoteConnectionRefused => reply::CONNECTION_REFUSED,
        K::RemoteNetworkTimeout | K::TorNetworkTimeout | K::ExitTimeout => reply::TTL_EXPIRED,
        _ => reply::GENERAL_FAILURE,
    }
}

// ---------------------------------------------------------------------------------------------------------------------
// SOCKS5, as bytes.

/// Where a SOCKS client asked to go.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Target {
    /// A name, resolved at the far end of Tor (or a `.onion` service's), never on this device.
    Name(String),
    Ip(IpAddr),
}

/// What a SOCKS client asked for, once its handshake is read.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Request {
    /// The username it gave (RFC 1929), or None where it asked for no authentication.
    pub user: Option<Vec<u8>>,
    pub target: Target,
    pub port: u16,
}

impl Request {
    /// Where Arti is to go. A name is handed over as it came; an address too ("dangerously" is Arti's word for an
    /// address someone may have looked up on this device, which this proxy never does: the client sent it so).
    fn tor_addr(&self) -> Result<TorAddr, arti_client::TorAddrError> {
        match &self.target {
            Target::Name(name) => TorAddr::from((name.as_str(), self.port)),
            Target::Ip(ip) => TorAddr::dangerously_from((*ip, self.port)),
        }
    }
}

/// Why a handshake ended without a request. The stream is closed either way.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Refused {
    /// Not SOCKS5, cut short, or the client went: nothing more is said to it.
    Malformed,
    /// It offered neither "no authentication" nor "username and password": it was told so (`05 ff`).
    NoMethod,
    /// Its username and password came in a version that is not RFC 1929's: it was told they failed (`01 01`).
    BadAuth,
    /// It asked for what is not done here, and had this reply.
    Replied(u8),
}

/// Version 5, and RFC 1929's version 1 of username and password.
const SOCKS5: u8 = 5;
const AUTH_VERSION: u8 = 1;
/// The methods taken: none, and a username and password (any).
const NO_AUTH: u8 = 0x00;
const USER_PASS: u8 = 0x02;
const NO_ACCEPTABLE_METHOD: u8 = 0xff;
const CONNECT: u8 = 0x01;
const IPV4: u8 = 0x01;
const NAME: u8 = 0x03;
const IPV6: u8 = 0x04;

/// A reply: the code, and as the bound address `0.0.0.0:0` (Tor does not say where the exit connected from).
pub fn reply_bytes(code: u8) -> [u8; 10] {
    [SOCKS5, code, 0, IPV4, 0, 0, 0, 0, 0, 0]
}

/// Reads a SOCKS5 client's greeting, its username and password where it chose to send them, and its request, and
/// answers each step. On success nothing has been sent yet about the request itself: the caller answers it once the
/// stream through Tor is open, or has failed. Nothing is read past the request, so what a client sends before its
/// answer (as some send their TLS greeting) is left for the stream.
///
/// "Username and password" is chosen over "no authentication" where both are offered: the username is what keeps
/// streams apart, and a client that offers it means it to be used.
pub async fn handshake<S: AsyncRead + AsyncWrite + Unpin>(s: &mut S) -> Result<Request, Refused> {
    let [version, count] = read_array(s).await?;
    if version != SOCKS5 {
        return Err(Refused::Malformed);
    }
    let mut methods = vec![0u8; count as usize];
    read(s, &mut methods).await?;
    let user = if methods.contains(&USER_PASS) {
        write(s, &[SOCKS5, USER_PASS]).await?;
        let [version, length] = read_array(s).await?;
        if version != AUTH_VERSION {
            let _ = write(s, &[AUTH_VERSION, 1]).await;
            return Err(Refused::BadAuth);
        }
        let mut user = vec![0u8; length as usize];
        read(s, &mut user).await?;
        let [length] = read_array(s).await?;
        let mut password = vec![0u8; length as usize];
        read(s, &mut password).await?;
        write(s, &[AUTH_VERSION, 0]).await?;
        Some(user)
    } else if methods.contains(&NO_AUTH) {
        write(s, &[SOCKS5, NO_AUTH]).await?;
        None
    } else {
        let _ = write(s, &[SOCKS5, NO_ACCEPTABLE_METHOD]).await;
        return Err(Refused::NoMethod);
    };

    let [version, command, _reserved, kind] = read_array(s).await?;
    if version != SOCKS5 {
        return Err(Refused::Malformed);
    }
    if command != CONNECT {
        return refuse(s, reply::COMMAND_NOT_SUPPORTED).await;
    }
    let target = match kind {
        IPV4 => Target::Ip(IpAddr::V4(Ipv4Addr::from(read_array::<_, 4>(s).await?))),
        IPV6 => Target::Ip(IpAddr::V6(Ipv6Addr::from(read_array::<_, 16>(s).await?))),
        NAME => {
            let [length] = read_array(s).await?;
            let mut name = vec![0u8; length as usize];
            read(s, &mut name).await?;
            match String::from_utf8(name) {
                Ok(name) if !name.is_empty() => Target::Name(name),
                // Read to the end first, so that what is refused is the name and not the stream.
                _ => {
                    read_array::<_, 2>(s).await?;
                    return refuse(s, reply::HOST_UNREACHABLE).await;
                }
            }
        }
        _ => return refuse(s, reply::ADDRESS_TYPE_NOT_SUPPORTED).await,
    };
    let port = u16::from_be_bytes(read_array(s).await?);
    Ok(Request { user, target, port })
}

/// Answers `code` and ends the handshake.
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
mod tests {
    use super::*;
    use tokio::io::duplex;

    /// Plays a client: sends `sent` all at once, then reads whatever the proxy answered until it is done.
    async fn exchange(sent: &[u8]) -> (Result<Request, Refused>, Vec<u8>) {
        let (mut client, mut proxy) = duplex(1024);
        client.write_all(sent).await.unwrap();
        // Done sending: what is not there the proxy finds missing, rather than waiting for it.
        client.shutdown().await.unwrap();
        let result = handshake(&mut proxy).await;
        drop(proxy);
        let mut heard = Vec::new();
        client.read_to_end(&mut heard).await.unwrap();
        (result, heard)
    }

    fn name_request(name: &[u8], port: u16) -> Vec<u8> {
        let mut bytes = vec![SOCKS5, CONNECT, 0, NAME, name.len() as u8];
        bytes.extend_from_slice(name);
        bytes.extend_from_slice(&port.to_be_bytes());
        bytes
    }

    #[tokio::test]
    async fn no_authentication_and_a_name() {
        let mut sent = vec![SOCKS5, 1, NO_AUTH];
        sent.extend(name_request(b"relay.example.onion", 443));
        let (result, heard) = exchange(&sent).await;
        assert_eq!(result, Ok(Request { user: None, target: Target::Name("relay.example.onion".into()), port: 443 }));
        assert_eq!(heard, [SOCKS5, NO_AUTH], "the request itself is answered by the caller, not the handshake");
    }

    #[tokio::test]
    async fn a_username_and_password_and_the_username_is_kept() {
        let mut sent = vec![SOCKS5, 2, NO_AUTH, USER_PASS, AUTH_VERSION, 11];
        sent.extend_from_slice(b"example.com");
        sent.extend_from_slice(&[3]);
        sent.extend_from_slice(b"any");
        sent.extend(name_request(b"example.com", 80));
        let (result, heard) = exchange(&sent).await;
        assert_eq!(result, Ok(Request { user: Some(b"example.com".to_vec()), target: Target::Name("example.com".into()), port: 80 }));
        assert_eq!(heard, [SOCKS5, USER_PASS, AUTH_VERSION, 0], "username and password is chosen when offered, and any is taken");
    }

    #[tokio::test]
    async fn an_empty_username_and_password_are_taken() {
        let mut sent = vec![SOCKS5, 1, USER_PASS, AUTH_VERSION, 0, 0];
        sent.extend(name_request(b"a.example", 1));
        let (result, heard) = exchange(&sent).await;
        assert_eq!(result.unwrap().user, Some(Vec::new()));
        assert_eq!(heard, [SOCKS5, USER_PASS, AUTH_VERSION, 0]);
    }

    #[tokio::test]
    async fn ipv4_and_ipv6_addresses() {
        let mut sent = vec![SOCKS5, 1, NO_AUTH, SOCKS5, CONNECT, 0, IPV4, 93, 184, 216, 34];
        sent.extend_from_slice(&8443u16.to_be_bytes());
        let (result, _) = exchange(&sent).await;
        assert_eq!(result.unwrap().target, Target::Ip("93.184.216.34".parse().unwrap()));

        let v6: Ipv6Addr = "2001:db8::1".parse().unwrap();
        let mut sent = vec![SOCKS5, 1, NO_AUTH, SOCKS5, CONNECT, 0, IPV6];
        sent.extend_from_slice(&v6.octets());
        sent.extend_from_slice(&443u16.to_be_bytes());
        let (result, _) = exchange(&sent).await;
        let request = result.unwrap();
        assert_eq!((request.target, request.port), (Target::Ip(IpAddr::V6(v6)), 443));
    }

    #[tokio::test]
    async fn no_method_it_takes() {
        // GSSAPI alone.
        let (result, heard) = exchange(&[SOCKS5, 1, 0x01]).await;
        assert_eq!(result, Err(Refused::NoMethod));
        assert_eq!(heard, [SOCKS5, NO_ACCEPTABLE_METHOD]);
        let (result, heard) = exchange(&[SOCKS5, 0]).await;
        assert_eq!(result, Err(Refused::NoMethod));
        assert_eq!(heard, [SOCKS5, NO_ACCEPTABLE_METHOD]);
    }

    #[tokio::test]
    async fn not_socks5_is_closed_on_without_a_word() {
        // SOCKS4's CONNECT, and an HTTP request sent to the wrong port.
        for sent in [&[4u8, 1, 0, 80, 1, 2, 3, 4, 0][..], b"GET / HTTP/1.1\r\n\r\n"] {
            let (result, heard) = exchange(sent).await;
            assert_eq!(result, Err(Refused::Malformed));
            assert!(heard.is_empty());
        }
    }

    #[tokio::test]
    async fn a_username_and_password_in_another_version_fail() {
        let (result, heard) = exchange(&[SOCKS5, 1, USER_PASS, 5, 1, b'a', 1, b'b']).await;
        assert_eq!(result, Err(Refused::BadAuth));
        assert_eq!(heard, [SOCKS5, USER_PASS, AUTH_VERSION, 1]);
    }

    #[tokio::test]
    async fn bind_and_udp_associate_are_not_supported() {
        for command in [0x02, 0x03, 0x09] {
            let sent = [SOCKS5, 1, NO_AUTH, SOCKS5, command, 0, IPV4, 1, 2, 3, 4, 0, 80];
            let (result, heard) = exchange(&sent).await;
            assert_eq!(result, Err(Refused::Replied(reply::COMMAND_NOT_SUPPORTED)));
            assert_eq!(heard[..2], [SOCKS5, NO_AUTH]);
            assert_eq!(heard[2..], reply_bytes(reply::COMMAND_NOT_SUPPORTED));
        }
    }

    #[tokio::test]
    async fn an_unknown_address_type_is_not_supported() {
        let (result, heard) = exchange(&[SOCKS5, 1, NO_AUTH, SOCKS5, CONNECT, 0, 0x05, 1, 2, 3]).await;
        assert_eq!(result, Err(Refused::Replied(reply::ADDRESS_TYPE_NOT_SUPPORTED)));
        assert_eq!(heard[2..], reply_bytes(reply::ADDRESS_TYPE_NOT_SUPPORTED));
    }

    #[tokio::test]
    async fn an_empty_name_or_one_not_utf8_is_unreachable() {
        for name in [&b""[..], &[0xff, 0xfe, b'x'][..]] {
            let mut sent = vec![SOCKS5, 1, NO_AUTH];
            sent.extend(name_request(name, 443));
            let (result, heard) = exchange(&sent).await;
            assert_eq!(result, Err(Refused::Replied(reply::HOST_UNREACHABLE)));
            assert_eq!(heard[2..], reply_bytes(reply::HOST_UNREACHABLE));
        }
    }

    #[tokio::test]
    async fn cut_short_anywhere_is_malformed() {
        let mut whole = vec![SOCKS5, 1, USER_PASS, AUTH_VERSION, 1, b'u', 1, b'p'];
        whole.extend(name_request(b"example.com", 443));
        for end in 0..whole.len() {
            let (result, _) = exchange(&whole[..end]).await;
            assert_eq!(result, Err(Refused::Malformed), "cut at {end}");
        }
        assert!(exchange(&whole).await.0.is_ok());
    }

    #[tokio::test]
    async fn what_follows_the_request_is_left_for_the_stream() {
        let mut sent = vec![SOCKS5, 1, NO_AUTH];
        sent.extend(name_request(b"example.com", 443));
        sent.extend_from_slice(b"\x16\x03\x01early");
        let (mut client, mut proxy) = duplex(1024);
        client.write_all(&sent).await.unwrap();
        handshake(&mut proxy).await.unwrap();
        let mut rest = [0u8; 8];
        proxy.read_exact(&mut rest).await.unwrap();
        assert_eq!(&rest, b"\x16\x03\x01early");
    }

    #[tokio::test]
    async fn a_stalled_handshake_runs_out_of_time() {
        let (_client, mut proxy) = duplex(64);
        let waited = tokio::time::timeout(Duration::from_millis(50), handshake(&mut proxy)).await;
        assert!(waited.is_err(), "a client that says nothing is not waited on past the handshake's time");
    }

    #[test]
    fn a_reply_is_laid_out_as_rfc_1928_says() {
        assert_eq!(reply_bytes(reply::SUCCEEDED), [5, 0, 0, 1, 0, 0, 0, 0, 0, 0]);
        assert_eq!(reply_bytes(reply::TTL_EXPIRED), [5, 6, 0, 1, 0, 0, 0, 0, 0, 0]);
    }

    #[test]
    fn arti_errors_have_the_rfc_replies() {
        assert_eq!(reply_for(ErrorKind::RemoteHostNotFound), reply::HOST_UNREACHABLE);
        assert_eq!(reply_for(ErrorKind::OnionServiceNotFound), reply::HOST_UNREACHABLE);
        assert_eq!(reply_for(ErrorKind::RemoteConnectionRefused), reply::CONNECTION_REFUSED);
        assert_eq!(reply_for(ErrorKind::RemoteNetworkTimeout), reply::TTL_EXPIRED);
        assert_eq!(reply_for(ErrorKind::TorNetworkTimeout), reply::TTL_EXPIRED);
        assert_eq!(reply_for(ErrorKind::ForbiddenStreamTarget), reply::NOT_ALLOWED);
        assert_eq!(reply_for(ErrorKind::ExitPolicyRejected), reply::NOT_ALLOWED);
        assert_eq!(reply_for(ErrorKind::RemoteNetworkFailed), reply::NETWORK_UNREACHABLE);
        assert_eq!(reply_for(ErrorKind::Internal), reply::GENERAL_FAILURE);
        assert_eq!(reply_for(ErrorKind::BootstrapRequired), reply::GENERAL_FAILURE);
    }

    #[test]
    fn a_target_is_handed_to_arti_as_it_came() {
        let name = Request { user: None, target: Target::Name("example.com".into()), port: 443 };
        assert_eq!(name.tor_addr().unwrap().to_string(), "example.com:443");
        let onion = "2gzyxa5ihm7nsggfxnu52rck2vv4rvmdlkiu3zzui5du4xyclen53wid.onion";
        let request = Request { user: None, target: Target::Name(onion.into()), port: 80 };
        assert!(request.tor_addr().is_ok());
        let v6 = Request { user: None, target: Target::Ip("2001:db8::1".parse().unwrap()), port: 443 };
        assert_eq!(v6.tor_addr().unwrap().to_string(), "[2001:db8::1]:443");
        let bad = Request { user: None, target: Target::Name("no spaces.example".into()), port: 443 };
        assert!(bad.tor_addr().is_err());
    }

    #[test]
    fn different_usernames_never_share_a_token() {
        let isolation = Isolation::new();
        let a = isolation.token(Some(b"relay.example"));
        assert_eq!(a, isolation.token(Some(b"relay.example")), "the same name keeps its token");
        assert_ne!(a, isolation.token(Some(b"other.example")));
        assert_ne!(a, isolation.token(Some(b"")));
        assert_eq!(isolation.token(None), isolation.token(None), "streams that gave no name share one");
        assert_ne!(isolation.token(None), isolation.token(Some(b"")));
        assert_ne!(isolation.token(None), a);

        // Past the most, the map is begun again: a name seen before gets a new token, never another name's.
        let mut seen = vec![a];
        for n in 0..MAX_USERNAMES + 10 {
            seen.push(isolation.token(Some(format!("host{n}.example").as_bytes())));
        }
        assert!(lock(&isolation.named).len() <= MAX_USERNAMES);
        let again = isolation.token(Some(b"relay.example"));
        assert_ne!(again, a);
        let mut sorted = seen.clone();
        sorted.sort();
        sorted.dedup();
        assert_eq!(sorted.len(), seen.len(), "every name had a token of its own");
        assert!(!seen.contains(&again));
    }

    #[test]
    fn percent_is_100_only_when_ready() {
        assert_eq!(percent(0.0), 0);
        assert_eq!(percent(0.456), 45);
        assert_eq!(percent(1.0), 99);
        assert_eq!(percent(f32::NAN), 0);
        assert_eq!(percent(-1.0), 0);
    }

    #[test]
    fn a_problem_is_cut_where_a_character_ends() {
        let long = "é".repeat(MAX_PROBLEM);
        let cut = short(long);
        assert!(cut.len() <= MAX_PROBLEM && cut.len() >= MAX_PROBLEM - 1);
        assert!(cut.chars().all(|c| c == 'é'));
    }

    /// The client says what it has to say and shuts its half: that is flushed into Tor, Tor's end is not told (a Tor
    /// stream shut is shut both ways), and its answer still comes back, then the end.
    #[tokio::test]
    async fn a_client_that_is_done_sending_still_hears_the_answer() {
        let (mut client, near) = duplex(64);
        let (far, mut tor) = duplex(64);
        let (near_reads, near_writes) = tokio::io::split(near);
        let (far_reads, far_writes) = tokio::io::split(far);
        let relaying = tokio::spawn(relay(near_reads, near_writes, far_reads, far_writes));

        client.write_all(b"GET / HTTP/1.0\r\n\r\n").await.unwrap();
        client.shutdown().await.unwrap();
        let mut asked = [0u8; 18];
        tor.read_exact(&mut asked).await.unwrap();
        assert_eq!(&asked, b"GET / HTTP/1.0\r\n\r\n");
        let mut more = [0u8; 1];
        let ended = tokio::time::timeout(Duration::from_millis(100), tor.read(&mut more)).await;
        assert!(ended.is_err(), "Tor's end was told the stream was over while its answer was still to come");

        tor.write_all(b"HTTP/1.0 200 OK\r\n\r\nhello").await.unwrap();
        drop(tor);
        let mut answer = Vec::new();
        client.read_to_end(&mut answer).await.unwrap();
        assert_eq!(answer, b"HTTP/1.0 200 OK\r\n\r\nhello");
        tokio::time::timeout(Duration::from_secs(5), relaying).await.expect("the relay ended").unwrap();
    }

    /// Tor's end closes while the client is still sending: the client sees the end, and the relay is over.
    #[tokio::test]
    async fn when_tor_closes_the_stream_is_over() {
        let (mut client, near) = duplex(64);
        let (far, mut tor) = duplex(64);
        let (near_reads, near_writes) = tokio::io::split(near);
        let (far_reads, far_writes) = tokio::io::split(far);
        let relaying = tokio::spawn(relay(near_reads, near_writes, far_reads, far_writes));

        client.write_all(b"ping").await.unwrap();
        let mut ping = [0u8; 4];
        tor.read_exact(&mut ping).await.unwrap();
        tor.write_all(b"bye").await.unwrap();
        drop(tor);
        let mut heard = Vec::new();
        client.read_to_end(&mut heard).await.unwrap();
        assert_eq!(heard, b"bye");
        tokio::time::timeout(Duration::from_secs(5), relaying).await.expect("the relay ended").unwrap();
    }

    /// The whole of it, over the network: Tor bootstraps in a folder of its own, and a TLS request through the proxy
    /// reaches check.torproject.org, which says it came through Tor; an onion service answers too; and a stop closes
    /// the proxy. Needs the internet, and a minute or two:
    ///
    ///     cargo test --release live_tor -- --ignored --nocapture
    #[test]
    #[ignore]
    fn live_tor_bootstraps_and_carries_tls_and_onion_streams() {
        use std::io::{Read, Write};
        use std::time::Instant;

        let root = std::env::temp_dir().join(format!("ghost-tor-test-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        let begun = Instant::now();
        let port = start(&root.join("state"), &root.join("cache")).expect("Tor started");
        assert!(port > 0);
        assert_eq!(start(&root.join("elsewhere"), &root.join("elsewhere")), Ok(port), "a second start answers the same port");
        assert_ne!(state(), OFF);

        // A stream asked for at once waits for bootstrapping.
        let mut last = -1;
        while state() != READY {
            assert!(begun.elapsed() < Duration::from_secs(240), "not ready after 4 minutes: {}% ({})", progress(), problem());
            if progress() != last {
                last = progress();
                println!("bootstrapping: {last}% {}", problem());
            }
            std::thread::sleep(Duration::from_millis(250));
        }
        assert_eq!(progress(), 100);
        println!("ready after {:.1}s", begun.elapsed().as_secs_f32());

        // SOCKS5 by hand, with the host as the username, as the app does.
        let socks = |host: &str, port_there: u16| -> std::net::TcpStream {
            let mut s = std::net::TcpStream::connect(("127.0.0.1", port)).unwrap();
            s.set_read_timeout(Some(Duration::from_secs(150))).unwrap();
            s.write_all(&[SOCKS5, 1, USER_PASS]).unwrap();
            let mut answer = [0u8; 2];
            s.read_exact(&mut answer).unwrap();
            assert_eq!(answer, [SOCKS5, USER_PASS]);
            let mut auth = vec![AUTH_VERSION, host.len() as u8];
            auth.extend_from_slice(host.as_bytes());
            auth.extend_from_slice(&[1, b'x']);
            s.write_all(&auth).unwrap();
            s.read_exact(&mut answer).unwrap();
            assert_eq!(answer, [AUTH_VERSION, 0]);
            s.write_all(&name_request(host.as_bytes(), port_there)).unwrap();
            let mut reply = [0u8; 10];
            s.read_exact(&mut reply).unwrap();
            assert_eq!(reply[1], reply::SUCCEEDED, "{host}:{port_there} was answered {:#04x}", reply[1]);
            s
        };

        let asked = Instant::now();
        let host = "check.torproject.org";
        let roots = rustls::RootCertStore { roots: webpki_roots::TLS_SERVER_ROOTS.to_vec() };
        let tls = rustls::ClientConfig::builder_with_provider(Arc::new(rustls::crypto::ring::default_provider()))
            .with_safe_default_protocol_versions()
            .unwrap()
            .with_root_certificates(roots)
            .with_no_client_auth();
        let connection = rustls::ClientConnection::new(Arc::new(tls), host.try_into().unwrap()).unwrap();
        let mut stream = rustls::StreamOwned::new(connection, socks(host, 443));
        write!(stream, "GET /api/ip HTTP/1.1\r\nHost: {host}\r\nConnection: close\r\nUser-Agent: ghost-tor-test\r\n\r\n").unwrap();
        let mut answer = Vec::new();
        let _ = stream.read_to_end(&mut answer);
        let answer = String::from_utf8_lossy(&answer);
        let status = answer.lines().next().unwrap_or_default();
        println!("https://{host}/api/ip, {:.1}s: {status} {}", asked.elapsed().as_secs_f32(), answer.lines().last().unwrap_or_default());
        assert!(status.starts_with("HTTP/1.1 200"), "{answer}");
        assert!(answer.contains("\"IsTor\":true"), "check.torproject.org did not see Tor: {answer}");

        // The Tor Project's own site, as an onion service.
        let asked = Instant::now();
        let onion = "2gzyxa5ihm7nsggfxnu52rck2vv4rvmdlkiu3zzui5du4xyclen53wid.onion";
        let mut stream = socks(onion, 80);
        write!(stream, "HEAD / HTTP/1.1\r\nHost: {onion}\r\nConnection: close\r\n\r\n").unwrap();
        let mut answer = Vec::new();
        let _ = stream.read_to_end(&mut answer);
        let answer = String::from_utf8_lossy(&answer);
        let status = answer.lines().next().unwrap_or_default();
        println!("http://{onion}/, {:.1}s: {status}", asked.elapsed().as_secs_f32());
        assert!(status.starts_with("HTTP/1.1 "), "{answer}");

        let stopping = Instant::now();
        stop();
        println!("stopped in {} ms", stopping.elapsed().as_millis());
        assert_eq!(state(), OFF);
        assert_eq!(progress(), 0);
        assert!(std::net::TcpStream::connect(("127.0.0.1", port)).is_err(), "the proxy was still listening after a stop");
        stop();

        // Started again straight after, on the same folders (their locks let go), with the directory already in.
        let again = Instant::now();
        let port = start(&root.join("state"), &root.join("cache")).expect("Tor started again");
        while state() != READY {
            assert!(again.elapsed() < Duration::from_secs(120), "not ready again after 2 minutes: {}% ({})", progress(), problem());
            std::thread::sleep(Duration::from_millis(100));
        }
        println!("ready again after {:.1}s, on port {port}", again.elapsed().as_secs_f32());
        stop();
        let _ = std::fs::remove_dir_all(&root);
    }
}
