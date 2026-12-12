//! The VPN's tests: its configuration, its SOCKS handshake, and the whole of it end to end inside this process, against
//! a WireGuard node of the test's own (boringtun and smoltcp again, on a UDP socket on loopback) with a DNS server and
//! an echo service behind it.

use super::*;
use std::{
    io::{Read, Write},
    net::UdpSocket as StdUdp,
    sync::atomic::AtomicBool,
    thread::JoinHandle,
};
use smoltcp::socket::udp;
use tokio::io::duplex;

/// Every test that starts the VPN (one for the process) holds this: src/ffi.rs's too.
pub(crate) static ONE: Mutex<()> = Mutex::new(());

const USER: &str = "uplink-test";

fn b64(bytes: &[u8]) -> String {
    base64::engine::general_purpose::STANDARD.encode(bytes)
}

fn public_of(secret: [u8; 32]) -> [u8; 32] {
    PublicKey::from(&StaticSecret::from(secret)).to_bytes()
}

// ---------------------------------------------------------------------------------------------------------------------
// The configuration.

const GOOD: &str = "\
# made by the node
[Interface]
PrivateKey = AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE=
Address = fd00::17/128, 10.64.3.17/32
DNS = 10.64.0.1, 10.64.0.2
MTU = 1380

[Peer]
PublicKey = AgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgI=
AllowedIPs = 0.0.0.0/0, ::/0
Endpoint = node.example.com:51820
PersistentKeepalive = 15
";

#[test]
fn a_wg_quick_configuration_is_read() {
    let config = parse(GOOD).unwrap();
    assert_eq!(config.private_key, [1; 32]);
    assert_eq!(config.peer_public_key, [2; 32]);
    assert_eq!(config.address, Ipv4Addr::new(10, 64, 3, 17), "the IPv4 address, past the IPv6 one");
    assert_eq!(config.dns, Ipv4Addr::new(10, 64, 0, 1), "the first DNS server");
    assert_eq!(config.mtu, 1380);
    assert_eq!((config.endpoint_host.as_str(), config.endpoint_port), ("node.example.com", 51820));
    assert_eq!(config.keepalive, 15);
    assert_eq!(config.preshared_key, None);
    assert!(!format!("{config:?}").contains("AQEB"), "the private key is never in Debug");
}

#[test]
fn what_a_configuration_leaves_out_has_its_default() {
    let text = "[interface]\nprivatekey=AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE=\naddress=10.9.0.2\ndns=search.example, fd00::1, 10.9.0.1\n\
                ListenPort = 51820\n[PEER]\npublickey=AgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgI=\nendpoint=[2001:db8::1]:443\n\
                PresharedKey = AwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwM=\n";
    let config = parse(text).unwrap();
    assert_eq!(config.address, Ipv4Addr::new(10, 9, 0, 2));
    assert_eq!(config.dns, Ipv4Addr::new(10, 9, 0, 1), "a search domain and an IPv6 server are passed over");
    assert_eq!(config.mtu, DEFAULT_MTU);
    assert_eq!(config.keepalive, DEFAULT_KEEPALIVE);
    assert_eq!((config.endpoint_host.as_str(), config.endpoint_port), ("2001:db8::1", 443));
    assert_eq!(config.preshared_key, Some([3; 32]));
    let off = parse(&GOOD.replace("PersistentKeepalive = 15", "PersistentKeepalive = off")).unwrap();
    assert_eq!(off.keepalive, 0);
}

#[test]
fn a_configuration_that_is_wrong_is_refused_and_says_why() {
    let cases: &[(&str, &str)] = &[
        ("", "[Interface]"),
        ("PrivateKey = AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE=", "before any section"),
        ("[Interface]\nPrivateKey = x\n", "PrivateKey: not base64"),
        ("[Wat]\n", "no such section"),
        ("[Interface]\nnonsense\n", "not a `name = value`"),
    ];
    for (text, says) in cases {
        let problem = parse(text).unwrap_err();
        assert!(problem.contains(says), "{text:?} said {problem:?}");
    }
    for (from, to, says) in [
        ("PrivateKey = AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE=", "PrivateKey = AQEB", "PrivateKey: not 32 bytes"),
        ("PrivateKey = AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE=\n", "", "no PrivateKey"),
        ("Address = fd00::17/128, 10.64.3.17/32", "Address = fd00::17/128", "no IPv4 Address"),
        ("Address = fd00::17/128, 10.64.3.17/32", "Address = 10.64.3.17/40", "prefix length"),
        ("Address = fd00::17/128, 10.64.3.17/32", "Address = here", "not an address"),
        ("DNS = 10.64.0.1, 10.64.0.2", "DNS = fd00::1", "no IPv4 DNS server"),
        ("MTU = 1380", "MTU = 80", "MTU"),
        ("Endpoint = node.example.com:51820", "Endpoint = node.example.com", "Endpoint"),
        ("Endpoint = node.example.com:51820", "Endpoint = node.example.com:0", "Endpoint"),
        ("Endpoint = node.example.com:51820\n", "", "no Endpoint"),
        ("PersistentKeepalive = 15", "PersistentKeepalive = often", "PersistentKeepalive"),
        ("PublicKey = AgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgI=\n", "", "no PublicKey"),
        ("[Peer]", "[Peer]\n[Peer]", "2 [Peer] sections"),
        ("[Interface]", "[Interface]\n[Interface]", "2 [Interface] sections"),
    ] {
        assert!(GOOD.contains(from), "{from}");
        let problem = parse(&GOOD.replace(from, to)).unwrap_err();
        assert!(problem.contains(says), "{to:?} said {problem:?}");
    }
}

#[test]
fn the_state_follows_the_handshakes() {
    let s = Duration::from_secs;
    assert_eq!(state_of(s(0), None), CONNECTING);
    assert_eq!(state_of(s(19), None), CONNECTING);
    assert_eq!(state_of(s(20), None), FAILED, "no handshake within 20 seconds of the start");
    assert_eq!(state_of(s(3), Some(s(1))), ON);
    assert_eq!(state_of(s(500), Some(s(179))), ON);
    assert_eq!(state_of(s(500), Some(s(180))), FAILED, "none for 180 seconds");
}

#[test]
fn a_problem_is_cut_where_a_character_ends() {
    let cut = short("é".repeat(MAX_PROBLEM));
    assert!(cut.len() <= MAX_PROBLEM && cut.chars().all(|c| c == 'é'));
}

// ---------------------------------------------------------------------------------------------------------------------
// SOCKS, as bytes.

async fn exchange(sent: &[u8]) -> (Result<Request, Refused>, Vec<u8>) {
    let (mut client, mut proxy) = duplex(1024);
    client.write_all(sent).await.unwrap();
    client.shutdown().await.unwrap();
    let result = handshake(&mut proxy, USER.as_bytes()).await;
    drop(proxy);
    let mut heard = Vec::new();
    client.read_to_end(&mut heard).await.unwrap();
    (result, heard)
}

fn auth(user: &[u8]) -> Vec<u8> {
    let mut bytes = vec![AUTH_VERSION, user.len() as u8];
    bytes.extend_from_slice(user);
    bytes.extend_from_slice(&[1, b'-']);
    bytes
}

fn name_request(name: &[u8], port: u16) -> Vec<u8> {
    let mut bytes = vec![SOCKS5, CONNECT, 0, NAME, name.len() as u8];
    bytes.extend_from_slice(name);
    bytes.extend_from_slice(&port.to_be_bytes());
    bytes
}

#[tokio::test]
async fn the_username_it_was_given_and_a_name() {
    let mut sent = vec![SOCKS5, 2, 0x00, USER_PASS];
    sent.extend(auth(USER.as_bytes()));
    sent.extend(name_request(b"relay.example", 443));
    let (result, heard) = exchange(&sent).await;
    assert_eq!(result, Ok(Request { target: Target::Name("relay.example".into()), port: 443 }));
    assert_eq!(heard, [SOCKS5, USER_PASS, AUTH_VERSION, 0]);

    let mut sent = vec![SOCKS5, 1, USER_PASS];
    sent.extend(auth(USER.as_bytes()));
    sent.extend_from_slice(&[SOCKS5, CONNECT, 0, IPV4, 93, 184, 216, 34, 0x01, 0xbb]);
    assert_eq!(exchange(&sent).await.0, Ok(Request { target: Target::Ip(Ipv4Addr::new(93, 184, 216, 34)), port: 443 }));

    // An IPv4 address given as a name is taken as the address: it is not asked of DNS.
    let mut sent = vec![SOCKS5, 1, USER_PASS];
    sent.extend(auth(USER.as_bytes()));
    sent.extend(name_request(b"10.1.2.3", 80));
    assert_eq!(exchange(&sent).await.0, Ok(Request { target: Target::Ip(Ipv4Addr::new(10, 1, 2, 3)), port: 80 }));
}

#[tokio::test]
async fn no_authentication_is_refused() {
    let mut sent = vec![SOCKS5, 1, 0x00];
    sent.extend(name_request(b"relay.example", 443));
    let (result, heard) = exchange(&sent).await;
    assert_eq!(result, Err(Refused::NoMethod));
    assert_eq!(heard, [SOCKS5, NO_ACCEPTABLE_METHOD]);
}

#[tokio::test]
async fn another_username_is_refused() {
    for user in [&b"someone-else"[..], b"", b"uplink-tes", b"uplink-test2"] {
        let mut sent = vec![SOCKS5, 1, USER_PASS];
        sent.extend(auth(user));
        sent.extend(name_request(b"relay.example", 443));
        let (result, heard) = exchange(&sent).await;
        assert_eq!(result, Err(Refused::BadAuth), "{user:?}");
        assert_eq!(heard, [SOCKS5, USER_PASS, AUTH_VERSION, 1], "{user:?}");
    }
    let (result, heard) = exchange(&[SOCKS5, 1, USER_PASS, 5, 1, b'a', 1, b'b']).await;
    assert_eq!(result, Err(Refused::BadAuth));
    assert_eq!(heard, [SOCKS5, USER_PASS, AUTH_VERSION, 1]);
}

#[tokio::test]
async fn ipv6_bind_and_the_unknown_are_not_supported() {
    let mut start = vec![SOCKS5, 1, USER_PASS];
    start.extend(auth(USER.as_bytes()));

    let mut sent = start.clone();
    sent.extend_from_slice(&[SOCKS5, CONNECT, 0, IPV6]);
    sent.extend_from_slice(&"2001:db8::1".parse::<Ipv6Addr>().unwrap().octets());
    sent.extend_from_slice(&443u16.to_be_bytes());
    let (result, heard) = exchange(&sent).await;
    assert_eq!(result, Err(Refused::Replied(reply::ADDRESS_TYPE_NOT_SUPPORTED)));
    assert_eq!(heard[4..], reply_bytes(reply::ADDRESS_TYPE_NOT_SUPPORTED));

    for name in [&b"2001:db8::1"[..], b"[2001:db8::1]"] {
        let mut sent = start.clone();
        sent.extend(name_request(name, 443));
        assert_eq!(exchange(&sent).await.0, Err(Refused::Replied(reply::ADDRESS_TYPE_NOT_SUPPORTED)), "{name:?}");
    }

    for command in [0x02, 0x03] {
        let mut sent = start.clone();
        sent.extend_from_slice(&[SOCKS5, command, 0, IPV4, 1, 2, 3, 4, 0, 80]);
        assert_eq!(exchange(&sent).await.0, Err(Refused::Replied(reply::COMMAND_NOT_SUPPORTED)));
    }

    let mut sent = start.clone();
    sent.extend_from_slice(&[SOCKS5, CONNECT, 0, 0x05, 1, 2]);
    assert_eq!(exchange(&sent).await.0, Err(Refused::Replied(reply::ADDRESS_TYPE_NOT_SUPPORTED)));

    let mut sent = start.clone();
    sent.extend(name_request(b"", 443));
    assert_eq!(exchange(&sent).await.0, Err(Refused::Replied(reply::HOST_UNREACHABLE)));
}

#[tokio::test]
async fn cut_short_anywhere_is_malformed() {
    let mut whole = vec![SOCKS5, 1, USER_PASS];
    whole.extend(auth(USER.as_bytes()));
    whole.extend(name_request(b"example.com", 443));
    for end in 0..whole.len() {
        assert_eq!(exchange(&whole[..end]).await.0, Err(Refused::Malformed), "cut at {end}");
    }
    assert!(exchange(&whole).await.0.is_ok());
    assert_eq!(exchange(b"GET / HTTP/1.1\r\n\r\n").await.0, Err(Refused::Malformed));
}

// ---------------------------------------------------------------------------------------------------------------------
// A WireGuard node of the test's own.

/// The node: boringtun and smoltcp on a UDP socket on loopback, as a relay's node is on the internet. Behind it, on
/// 10.N.0.0/16: a DNS server at 10.N.0.1 that knows `echo.test` (10.N.0.80) and nothing else, an echo service at
/// 10.N.0.80:7, and nothing at all on 10.N.0.80:9 (a connection there is reset). Counts what it receives and sends.
struct Node {
    port: u16,
    secret: [u8; 32],
    net: u8,
    stop: Arc<AtomicBool>,
    rx: Arc<AtomicU64>,
    tx: Arc<AtomicU64>,
    thread: Option<JoinHandle<()>>,
}

impl Drop for Node {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

impl Node {
    fn start(secret: [u8; 32], client_secret: [u8; 32], net: u8) -> Node {
        let udp = StdUdp::bind((Ipv4Addr::LOCALHOST, 0)).unwrap();
        udp.set_read_timeout(Some(Duration::from_millis(1))).unwrap();
        let port = udp.local_addr().unwrap().port();
        let (stop, rx, tx) = (Arc::new(AtomicBool::new(false)), Arc::new(AtomicU64::new(0)), Arc::new(AtomicU64::new(0)));
        let thread = {
            let (stop, rx, tx) = (stop.clone(), rx.clone(), tx.clone());
            std::thread::spawn(move || run_node(udp, secret, public_of(client_secret), net, &stop, &rx, &tx))
        };
        Node { port, secret, net, stop, rx, tx, thread: Some(thread) }
    }

    /// The configuration a client with `secret` is handed for this node.
    fn config(&self, client_secret: [u8; 32]) -> String {
        let n = self.net;
        format!(
            "[Interface]\nPrivateKey = {}\nAddress = 10.{n}.3.17/32, fd00::17/128\nDNS = 10.{n}.0.1\n\n[Peer]\nPublicKey = {}\n\
             AllowedIPs = 0.0.0.0/0\nEndpoint = localhost:{}\nPersistentKeepalive = 25\n",
            b64(&client_secret),
            b64(&public_of(self.secret)),
            self.port
        )
    }
}

fn run_node(udp: StdUdp, secret: [u8; 32], client: [u8; 32], net: u8, stop: &AtomicBool, rx: &AtomicU64, tx: &AtomicU64) {
    let mut tunn = Tunn::new(StaticSecret::from(secret), PublicKey::from(client), None, None, 7, None);
    let mut device = Queues { rx: VecDeque::new(), tx: Vec::new(), mtu: 1420 };
    let origin = Instant::now();
    let now = || smoltcp::time::Instant::from_micros(origin.elapsed().as_micros() as i64);
    let mut iface = Interface::new(IfaceConfig::new(HardwareAddress::Ip), &mut device, now());
    let dns_at = Ipv4Addr::new(10, net, 0, 1);
    let host = Ipv4Addr::new(10, net, 0, 80);
    iface.update_ip_addrs(|addrs| {
        addrs.push(IpCidr::new(IpAddress::Ipv4(dns_at), 16)).unwrap();
        addrs.push(IpCidr::new(IpAddress::Ipv4(host), 16)).unwrap();
    });
    let mut sockets = SocketSet::new(Vec::new());
    let mut dns = udp::Socket::new(
        udp::PacketBuffer::new(vec![udp::PacketMetadata::EMPTY; 16], vec![0u8; 8192]),
        udp::PacketBuffer::new(vec![udp::PacketMetadata::EMPTY; 16], vec![0u8; 8192]),
    );
    dns.bind(IpEndpoint::new(IpAddress::Ipv4(dns_at), 53)).unwrap();
    let dns = sockets.add(dns);
    let listener = || {
        let mut socket = tcp::Socket::new(tcp::SocketBuffer::new(vec![0u8; 65536]), tcp::SocketBuffer::new(vec![0u8; 65536]));
        socket.listen(IpEndpoint::new(IpAddress::Ipv4(host), 7)).unwrap();
        socket
    };
    let mut echoes: Vec<SocketHandle> = (0..4).map(|_| sockets.add(listener())).collect();

    let mut incoming = vec![0u8; 65536];
    let mut scratch = vec![0u8; 65536 + 64];
    let mut client_at: Option<SocketAddr> = None;
    let mut last_tick = Instant::now();
    let mut buf = vec![0u8; 65536];
    while !stop.load(Ordering::Relaxed) {
        if let Ok((n, from)) = udp.recv_from(&mut incoming) {
            rx.fetch_add(n as u64, Ordering::Relaxed);
            client_at = Some(from);
            let mut input = &incoming[..n];
            loop {
                match tunn.decapsulate(None, input, &mut scratch) {
                    TunnResult::WriteToNetwork(datagram) => {
                        tx.fetch_add(udp.send_to(datagram, from).unwrap() as u64, Ordering::Relaxed);
                        input = &[];
                    }
                    TunnResult::WriteToTunnelV4(packet, _) => {
                        device.rx.push_back(packet.to_vec());
                        break;
                    }
                    _ => break,
                }
            }
        }
        if last_tick.elapsed() >= Duration::from_millis(100) {
            last_tick = Instant::now();
            if let (TunnResult::WriteToNetwork(datagram), Some(to)) = (tunn.update_timers(&mut scratch), client_at) {
                tx.fetch_add(udp.send_to(datagram, to).unwrap() as u64, Ordering::Relaxed);
            }
        }
        iface.poll(now(), &mut device, &mut sockets);

        // DNS: echo.test, and nothing else.
        let socket = sockets.get_mut::<udp::Socket>(dns);
        while let Ok((query, meta)) = socket.recv() {
            let answer = dns_answer(query, host);
            let _ = socket.send_slice(&answer, meta.endpoint);
        }
        // Echo: what comes in goes back, as fast as it can be sent; the far end's FIN is answered with one.
        for &handle in &echoes {
            let socket = sockets.get_mut::<tcp::Socket>(handle);
            while socket.can_recv() && socket.can_send() {
                let room = (socket.send_capacity() - socket.send_queue()).min(buf.len());
                let n = socket.recv_slice(&mut buf[..room]).unwrap();
                if n == 0 {
                    break;
                }
                assert_eq!(socket.send_slice(&buf[..n]).unwrap(), n);
            }
            if !socket.may_recv() && socket.recv_queue() == 0 && socket.state() == tcp::State::CloseWait {
                socket.close();
            }
        }
        echoes.retain(|&handle| {
            if sockets.get::<tcp::Socket>(handle).state() == tcp::State::Closed {
                sockets.remove(handle);
                false
            } else {
                true
            }
        });
        let listening = echoes.iter().filter(|&&h| sockets.get::<tcp::Socket>(h).state() == tcp::State::Listen).count();
        for _ in listening..2 {
            echoes.push(sockets.add(listener()));
        }
        iface.poll(now(), &mut device, &mut sockets);

        if let Some(to) = client_at {
            for packet in std::mem::take(&mut device.tx) {
                if let TunnResult::WriteToNetwork(datagram) = tunn.encapsulate(&packet, &mut scratch) {
                    tx.fetch_add(udp.send_to(datagram, to).unwrap() as u64, Ordering::Relaxed);
                }
            }
        }
    }
}

/// The DNS server's answer to `query`: echo.test's A record, or "no such name".
fn dns_answer(query: &[u8], host: Ipv4Addr) -> Vec<u8> {
    let mut at = 12;
    let mut labels = Vec::new();
    while query[at] != 0 {
        let length = query[at] as usize;
        labels.push(String::from_utf8_lossy(&query[at + 1..at + 1 + length]).to_string());
        at += 1 + length;
    }
    let question_end = at + 5;
    let known = labels.join(".") == "echo.test";
    let mut answer = query[..2].to_vec();
    answer.extend_from_slice(if known { &[0x81, 0x80] } else { &[0x81, 0x83] });
    answer.extend_from_slice(&[0, 1, 0, u8::from(known), 0, 0, 0, 0]);
    answer.extend_from_slice(&query[12..question_end]);
    if known {
        answer.extend_from_slice(&[0xc0, 0x0c, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4]);
        answer.extend_from_slice(&host.octets());
    }
    answer
}

// ---------------------------------------------------------------------------------------------------------------------
// The whole of it.

/// SOCKS5 by hand, as the app does it (lib/net/tunnel/socks.dart): username and password, the password "-". The
/// stream, or the reply it was refused with.
fn socks(port: u16, user: &str, host: &str, port_there: u16) -> Result<std::net::TcpStream, u8> {
    let mut s = std::net::TcpStream::connect((Ipv4Addr::LOCALHOST, port)).unwrap();
    s.set_read_timeout(Some(Duration::from_secs(40))).unwrap();
    s.write_all(&[SOCKS5, 1, USER_PASS]).unwrap();
    let mut answer = [0u8; 2];
    s.read_exact(&mut answer).unwrap();
    assert_eq!(answer, [SOCKS5, USER_PASS]);
    s.write_all(&auth(user.as_bytes())).unwrap();
    s.read_exact(&mut answer).unwrap();
    if answer != [AUTH_VERSION, 0] {
        return Err(0xff);
    }
    s.write_all(&name_request(host.as_bytes(), port_there)).unwrap();
    let mut reply = [0u8; 10];
    s.read_exact(&mut reply).unwrap();
    if reply[1] != reply::SUCCEEDED {
        return Err(reply[1]);
    }
    Ok(s)
}

/// Sends `size` bytes through an echo and reads them back at the same time, and checks they are the same.
fn echo(stream: std::net::TcpStream, size: usize) {
    let pattern = |i: usize| (i * 31 + i / 997) as u8;
    let mut writing = stream.try_clone().unwrap();
    let writer = std::thread::spawn(move || {
        let block: Vec<u8> = (0..size).map(pattern).collect();
        for chunk in block.chunks(50_000) {
            writing.write_all(chunk).unwrap();
        }
        writing.shutdown(std::net::Shutdown::Write).unwrap();
    });
    let mut back = Vec::with_capacity(size);
    let mut reading = stream;
    reading.read_to_end(&mut back).unwrap();
    writer.join().unwrap();
    assert_eq!(back.len(), size, "all of it came back, and then the end");
    assert!(back.iter().enumerate().all(|(i, &b)| b == pattern(i)), "what came back is what was sent");
}

fn wait_for(what: &str, within: Duration, mut done: impl FnMut() -> bool) {
    let begun = Instant::now();
    while !done() {
        assert!(begun.elapsed() < within, "{what}: not within {within:?} ({})", problem());
        std::thread::sleep(Duration::from_millis(20));
    }
}

#[test]
fn end_to_end_through_a_node_of_our_own() {
    let _one = lock(&ONE);
    let client = [11u8; 32];
    let node = Node::start([12u8; 32], client, 64);
    let net = node.net;

    // Answered at once, before the handshake.
    let begun = Instant::now();
    let port = start(&node.config(client), USER).expect("started");
    assert!(begun.elapsed() < Duration::from_secs(2));
    assert!(port > 0);
    assert!(matches!(state(), CONNECTING | ON));

    // A stream asked for at once waits for the handshake, then a name is looked up through the tunnel and 4 MiB go
    // each way.
    let stream = socks(port, USER, "echo.test", 7).expect("a stream to the echo");
    assert_eq!(state(), ON);
    let moved = Instant::now();
    echo(stream, 4 << 20);
    println!("4 MiB each way in {} ms", moved.elapsed().as_millis());
    let (rx, tx) = stats().unwrap();
    assert!(rx > 4 << 20 && tx > 4 << 20, "rx {rx}, tx {tx}");
    let (mut c_rx, mut c_tx) = (0u64, 0u64);
    assert_eq!(unsafe { crate::ffi::ghost_vpn_stats(&mut c_rx, &mut c_tx) }, 0);
    assert!(c_rx >= rx && c_tx >= tx, "the C function counts the same");
    assert_eq!(crate::ffi::ghost_vpn_state(), ON);
    // What the client counts is what the node counts, the other way about (on loopback nothing is lost), but for a
    // datagram or two still on its way.
    wait_for("the counts agree", Duration::from_secs(5), || {
        let (rx, tx) = stats().unwrap();
        rx == node.tx.load(Ordering::Relaxed) && tx == node.rx.load(Ordering::Relaxed)
    });

    // An address, as an address.
    echo(socks(port, USER, &format!("10.{net}.0.80"), 7).unwrap(), 1000);

    // Refusals, by RFC 1928's codes.
    assert_eq!(socks(port, "someone-else", "echo.test", 7).unwrap_err(), 0xff, "another username");
    assert_eq!(socks(port, USER, "nowhere.test", 7).unwrap_err(), reply::HOST_UNREACHABLE, "no such name");
    assert_eq!(socks(port, USER, "echo.test", 9).unwrap_err(), reply::CONNECTION_REFUSED, "nothing there");
    {
        let mut s = std::net::TcpStream::connect((Ipv4Addr::LOCALHOST, port)).unwrap();
        s.write_all(&[SOCKS5, 1, 0x00]).unwrap();
        let mut answer = [0u8; 2];
        s.read_exact(&mut answer).unwrap();
        assert_eq!(answer, [SOCKS5, NO_ACCEPTABLE_METHOD], "no authentication");
    }

    // A second start switches to another node, on the same port: the old one's streams are dropped, and the new one's
    // stats begin at nothing.
    let mut open = socks(port, USER, "echo.test", 7).unwrap();
    open.write_all(b"ping").unwrap();
    let mut pong = [0u8; 4];
    open.read_exact(&mut pong).unwrap();
    assert_eq!(&pong, b"ping");
    let other = Node::start([13u8; 32], client, 65);
    assert_eq!(start(&other.config(client), "ignored"), Ok(port), "the same port");
    open.set_read_timeout(Some(Duration::from_secs(5))).unwrap();
    let mut rest = Vec::new();
    assert!(matches!(open.read_to_end(&mut rest), Ok(0) | Err(_)), "the old node's stream was dropped");
    let stream = socks(port, USER, "echo.test", 7).expect("a stream through the other node");
    assert_eq!(stream.peer_addr().unwrap().port(), port);
    echo(stream, 100_000);
    let (rx, tx) = stats().unwrap();
    assert!(rx < 1 << 20 && tx < 1 << 20, "counted from the switch: rx {rx}, tx {tx}");
    assert!(other.rx.load(Ordering::Relaxed) > 0);
    assert_eq!(socks(port, "ignored", "echo.test", 7).unwrap_err(), 0xff, "the first username is kept");

    // A switch to a configuration that is no good leaves the tunnel there is, and says why.
    assert_eq!(start("[Interface]\n", USER), Err(BAD_CONFIG));
    assert!(problem().contains("not understood"), "{}", problem());
    assert_eq!(state(), ON);
    echo(socks(port, USER, "echo.test", 7).unwrap(), 1000);

    // Stopped: nothing listens, nothing is counted, and a second stop does nothing.
    stop();
    assert_eq!(state(), OFF);
    assert_eq!(stats(), None);
    assert!(std::net::TcpStream::connect((Ipv4Addr::LOCALHOST, port)).is_err(), "the proxy still listened");
    stop();
    assert_eq!(state(), OFF);

    // And started again.
    let again = start(&node.config(client), USER).expect("started again");
    echo(socks(again, USER, "echo.test", 7).unwrap(), 10_000);
    stop();
}

#[test]
fn a_node_that_never_answers_is_waited_for_then_failed() {
    let _one = lock(&ONE);
    // A UDP port nobody reads: the handshake goes nowhere.
    let silent = StdUdp::bind((Ipv4Addr::LOCALHOST, 0)).unwrap();
    let config = GOOD.replace("node.example.com:51820", &format!("127.0.0.1:{}", silent.local_addr().unwrap().port()));
    let port = start(&config, USER).unwrap();
    assert_eq!(state(), CONNECTING);
    let asked = Instant::now();
    assert_eq!(socks(port, USER, "echo.test", 7).unwrap_err(), reply::NETWORK_UNREACHABLE);
    let waited = asked.elapsed();
    assert!(waited >= FIRST_HANDSHAKE_TIME - Duration::from_millis(500) && waited < FIRST_HANDSHAKE_TIME + Duration::from_secs(5), "{waited:?}");
    wait_for("failed", Duration::from_secs(3), || state() == FAILED);
    assert!(problem().contains("no answer"), "{}", problem());
    let (_, tx) = stats().unwrap();
    assert!(tx >= 148, "the handshake was sent: {tx}");
    stop();
    assert!(problem().contains("no answer"), "the last run's problem is kept: {}", problem());
}

#[test]
fn a_start_that_cannot_be_made_says_why() {
    let _one = lock(&ONE);
    assert_eq!(start(GOOD, ""), Err(BAD_ARGUMENT));
    assert_eq!(start("nothing", USER), Err(BAD_CONFIG));
    assert!(problem().contains("not understood"));
    assert_eq!(start(&GOOD.replace("node.example.com", "nowhere.invalid"), USER), Err(NO_ENDPOINT));
    assert!(problem().contains("could not be found"), "{}", problem());
    assert_eq!(state(), OFF);
    assert_eq!(stats(), None);
}

// ---------------------------------------------------------------------------------------------------------------------
// The audit of 2026-12-11.

/// I-V1, and I2 of the second audit: a problem never says back what the configuration held. A line before any section
/// was said back, and so were a section and a key on one line (its line break lost) and whatever stood where an
/// address, an endpoint, an MTU or a keepalive goes; any of them can be a key.
#[test]
fn audit_a_problem_never_says_a_key_back() {
    let key = "QUJDREVGR0hJSktMTU5PUFFSU1RVVldYWVphYmNkZWY=";
    let said = |text: &str, says: &str| {
        let problem = parse(text).unwrap_err();
        assert!(problem.contains(says), "{text:?} said {problem:?}");
        assert!(!problem.to_ascii_lowercase().contains(&key[..8].to_ascii_lowercase()), "the problem says the key: {problem}");
    };
    for line in [format!("PrivateKey: {key}"), format!("PrivateKey {key}"), format!("PresharedKey: {key}")] {
        said(&format!("{line}\n{GOOD}"), "line 1: a setting before any section");
    }
    said(&format!("[Interface] PrivateKey = {key}\n"), "line 1: no such section");
    said(&format!("[Interface]\n{}\n", &key[..43]), "line 2: not a `name = value`");
    said(&format!("[Interface]\nPrivateKey = {key}{key}\n"), "line 2: PrivateKey: not base64");
    for (setting, says) in [
        ("Address", "line 2: Address: not an address"),
        ("MTU", "line 2: MTU: not one from 576 to 9000"),
    ] {
        said(&format!("[Interface]\n{setting} = {key}\n"), says);
    }
    for (setting, says) in [
        ("Endpoint", "line 2: Endpoint: not host:port"),
        ("PersistentKeepalive", "line 2: PersistentKeepalive: not a number of seconds"),
    ] {
        said(&format!("[Peer]\n{setting} = {key}\n"), says);
    }
    // One that reads as an endpoint, and whose host is then not found.
    let config = parse(&GOOD.replace("node.example.com:51820", &format!("{key}:51820"))).unwrap();
    let problem = resolve_endpoint(&config).unwrap_err();
    assert!(problem.contains("could not be found"), "{problem}");
    assert!(!problem.contains(&key[..8]), "the problem says the key: {problem}");
}

/// I-V2: the username is compared whole, whatever it shares with the one that is taken.
#[test]
fn audit_usernames_are_compared_whole() {
    assert!(same(b"uplink-test", b"uplink-test"));
    assert!(same(b"", b""));
    for other in [&b"uplink-tesT"[..], b"Uplink-test", b"uplink-tes", b"uplink-test1", b""] {
        assert!(!same(other, b"uplink-test"), "{other:?}");
    }
}

/// Configurations changed at random, 200,000 of them: each is read or refused, never a panic, and one that is read has
/// a port, a host and an MTU in its range.
#[test]
fn audit_changed_configurations_never_panic() {
    let mut x = 0x2026_1211u64;
    let mut next = move || {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        x
    };
    const CHARS: &[u8] = b"[]=:/,.#\n AaZz09+-x";
    let (mut read, mut refused) = (0, 0);
    for _ in 0..200_000 {
        let mut text = GOOD.as_bytes().to_vec();
        for _ in 0..next() % 4 {
            let at = next() as usize % text.len();
            let c = CHARS[next() as usize % CHARS.len()];
            match next() % 3 {
                0 => text[at] = c,
                1 => text.insert(at, c),
                _ => {
                    text.remove(at);
                }
            }
        }
        match parse(std::str::from_utf8(&text).unwrap()) {
            Ok(config) => {
                assert!(config.endpoint_port != 0 && !config.endpoint_host.is_empty() && (576..=9000).contains(&config.mtu));
                read += 1;
            }
            Err(_) => refused += 1,
        }
    }
    assert!(read > 1_000 && refused > 1_000, "{read} read, {refused} refused: it shows little");
}
