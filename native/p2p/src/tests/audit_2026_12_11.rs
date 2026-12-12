//! The audit of 2026-12-11: tests of what it looked at, and of what it fixed.

use super::*;
use iroh::endpoint::{Connection, RecvStream, SendStream};
use std::time::Instant;

/// A stranger's link with `host`, and a stream on it that the host took (which keeps it from being let go as idle).
async fn strangers_link(from: &Endpoint, host: &Dev, hint: &Hint) -> (Connection, SendStream, RecvStream) {
    let conn = soon("a stranger's link", from.connect(at(host.id, hint), ALPN)).await.expect("a link");
    let (mut send, mut recv) = soon("a stream", conn.open_bi()).await.expect("a stream");
    send.write_all(&[1]).await.expect("the channel");
    let mut answer = [0u8; 1];
    soon("the answer", recv.read_exact(&mut answer)).await.expect("an answer");
    assert_eq!(answer[0], 1, "the stream was not taken");
    (conn, send, recv)
}

/// M1 (fixed): one endpoint, with one key at one address, took all 128 places there are for strangers' links, and the
/// next stranger was told the node was busy. One address has sixteen now, whatever keys are used there: the next from
/// it is told so, a stranger at another address still gets in, and a link let go gives its place back. Each caller sends
/// from one address only: on a machine with two, one that dialled 127.0.0.1 sometimes sent from the other, where there
/// were places left, and about one run in six failed (the second audit's R1).
#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
async fn audit_one_address_has_sixteen_strangers_links_and_no_more() {
    let mut host = hosting(201, None, vec![]).await;
    let elsewhere = said(&mut host).await;
    let hint = Hint { helper: None, addresses: vec![format!("127.0.0.1:{}", port_of(&elsewhere))] };
    let (one, two) = (by_hand_from(202, Ipv4Addr::LOCALHOST).await, by_hand_from(207, Ipv4Addr::LOCALHOST).await);
    let mut held = Vec::new();
    for n in 0..16 {
        held.push(strangers_link(if n % 2 == 0 { &one } else { &two }, &host, &hint).await);
    }
    // The seventeenth from that address, with a key of its own: no place.
    let mut other = Dev::new(203);
    let config = other.config();
    other.node.start_with(config, TestSetup { from: Some(Ipv4Addr::LOCALHOST), ..TestSetup::default() });
    other.came_up().await;
    let (why, message) = other.open(1, host.id, 1, &hint).await.expect_err("a seventeenth link from one address was taken");
    assert_eq!(why, OpenError::Unreachable);
    assert_eq!(message, "It has all the links it takes.");
    // From another address (this machine's own on its network) there is one.
    let there: SocketAddr = elsewhere.addresses[0].parse().unwrap();
    let IpAddr::V4(there) = there.ip() else { panic!("{there} is no IPv4 address") };
    let away = by_hand_from(208, there).await;
    let _kept = strangers_link(&away, &host, &elsewhere).await;
    // One of the sixteen lets go: its place is there for the next.
    let (conn, ..) = held.pop().unwrap();
    conn.close(iroh::endpoint::VarInt::from_u32(0), b"");
    let began = Instant::now();
    let mut n = 2;
    while other.open(n, host.id, 1, &hint).await.is_err() {
        assert!(began.elapsed() < Duration::from_secs(10), "the place was never given back");
        tokio::time::sleep(Duration::from_millis(100)).await;
        n += 1;
    }
}

/// M1, its other way in (fixed): through a link helper this node sees only a caller's id, and ids are free to make. One
/// id has no more links than one address, and all who come that way no more than half the places, so a machine with
/// many ids leaves room for strangers straight to the address. (The limits are small here: two links an id, three
/// through helpers.)
#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
async fn audit_strangers_through_helpers_leave_places_for_the_rest() {
    assert_eq!(Limits::USUAL.helper_stranger_links, 64);
    let (map, url, _helper) = iroh::test_utils::run_relay_server().await.expect("a link helper");
    let written = url.to_string().trim_end_matches('/').to_string();
    let limits = Limits { stranger_links: 2, helper_stranger_links: 3, ..Limits::USUAL };
    let mut host = up_with(212, limits, Some(&map), vec![written]).await;
    host.node.open_to_all(only(&[1]));
    let port = loop {
        let (helper, addresses) = host.whereabouts().await;
        let v4 = addresses.iter().filter_map(|a| a.parse::<SocketAddr>().ok()).find(|a| a.is_ipv4());
        if let (Some(_), Some(a)) = (helper, v4) {
            break a.port();
        }
    };
    // Callers with no way but the helper.
    let by_helper = async |n: u8| {
        Endpoint::builder(presets::Minimal)
            .secret_key(SecretKey::from_bytes(&[n; 32]))
            .relay_mode(RelayMode::Custom(map.clone()))
            .ca_tls_config(iroh::tls::CaTlsConfig::insecure_skip_verify())
            .clear_ip_transports()
            .bind()
            .await
            .expect("an endpoint")
    };
    let there = EndpointAddr::from_parts(EndpointId::from_bytes(&host.id).unwrap(), [TransportAddr::Relay(url.clone())]);
    // A link, or none where the host turned it away: with "busy", or, where that came before the caller's own handshake
    // had ended, with what QUIC says instead (that the application closed it). Anything else is no refusal.
    let call = async |from: &Endpoint| -> Option<(Connection, SendStream, RecvStream)> {
        let conn = soon("a link through the helper", from.connect(there.clone(), ALPN)).await;
        let conn = match conn {
            Ok(conn) => conn,
            Err(e) => {
                assert!(format!("{e:#}").contains("closed during the handshake"), "{e:#}");
                return None;
            }
        };
        let answered = async {
            let (mut send, mut recv) = conn.open_bi().await.ok()?;
            send.write_all(&[1]).await.ok()?;
            let mut answer = [0u8; 1];
            recv.read_exact(&mut answer).await.ok()?;
            Some((send, recv))
        };
        if let Some((send, recv)) = soon("the answer", answered).await {
            return Some((conn, send, recv));
        }
        let why = soon("why it was closed", conn.closed()).await;
        let refused = match &why {
            iroh::endpoint::ConnectionError::ApplicationClosed(c) => c.reason.as_ref() == b"busy",
            why => format!("{why:?}").contains("APPLICATION_ERROR"),
        };
        assert!(refused, "{why:?}");
        None
    };
    let (one, two, three) = (by_helper(213).await, by_helper(214).await, by_helper(215).await);
    let _a = call(&one).await.expect("one id's first link");
    let _b = call(&one).await.expect("one id's second link");
    assert!(call(&one).await.is_none(), "one id had a third link");
    let last = call(&two).await.expect("another id's link");
    assert!(call(&three).await.is_none(), "a fourth link through helpers was taken");
    // Straight to the address there is still a place.
    let straight = by_hand(216).await;
    let _c = strangers_link(&straight, &host, &Hint { helper: None, addresses: vec![format!("127.0.0.1:{port}")] }).await;
    // And one let go through the helper gives its place back.
    last.0.close(iroh::endpoint::VarInt::from_u32(0), b"");
    let began = Instant::now();
    while call(&three).await.is_none() {
        assert!(began.elapsed() < Duration::from_secs(10), "the place was never given back");
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
}

/// L1 (fixed): callers that cannot be answered at the address they give (as a packet that only says it comes from a
/// friend's address cannot) took all four places that address may have, and the friend there was not answered. A few
/// packets a second keep it so. Asked to show the address is theirs from the third on, they take two, and the friend
/// gets in. Shown both ways: without the fix's limit, then with it.
#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
async fn audit_callers_that_cannot_be_answered_leave_room_at_their_address() {
    for fixed in [false, true] {
        let n = if fixed { 211 } else { 209 };
        // Ten seconds to say who they are, rather than three, stands for a stream of such packets.
        let usual = Limits { identity: Duration::from_secs(10), ..Limits::USUAL };
        let limits = if fixed { usual } else { Limits { retry_from_source: usize::MAX, ..usual } };
        let mut host = up_with(n, limits, None, vec![]).await;
        let hint = host.here().await;
        let mut friend = Dev::new(n + 1);
        friend.up().await;
        host.node.allow(friend.id, only(&[0]));
        let port = hint.addresses[0].parse::<SocketAddr>().unwrap().port();
        let _stalled = stall(host.id, port, 8).await;
        handshaking(&host, if fixed { 2 } else { 4 }).await;
        let opened = friend.open_within(1, host.id, 0, &hint, Duration::from_secs(4)).await;
        assert_eq!(opened.is_ok(), fixed, "fixed {fixed}: {opened:?}");
    }
}

/// A small, fixed stream of numbers (xorshift): the same inputs every run.
struct Rng(u64);

impl Rng {
    fn next(&mut self) -> u64 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        self.0
    }
    fn below(&mut self, n: usize) -> usize {
        (self.next() % n as u64) as usize
    }
}

/// Commands read from a million random and changed buffers: never a panic, never a list or a text past its most.
#[test]
fn audit_commands_from_random_bytes_never_panic() {
    use crate::wire::{Command, FRAME_AT, MAX_ADDRESSES, MAX_HELPERS, MAX_LISTED, cmd};
    let mut rng = Rng(0x2026_1211);
    let mut start = vec![cmd::START, 1];
    start.extend_from_slice(&[7; 32]);
    start.extend_from_slice(&[1, 0, 20]);
    start.extend_from_slice(b"https://link.example");
    let mut open = vec![cmd::OPEN, 0, 0, 0, 9];
    open.extend_from_slice(&[3; 32]);
    open.extend_from_slice(&[1, 0, 0, 19, 136, 0, 0, 1, 14]);
    open.extend_from_slice(b"127.0.0.1:4433");
    let mut taken = vec![cmd::TAKEN, 0, 2];
    taken.extend_from_slice(&[1; 32]);
    let seeds = [start, open, taken, vec![cmd::DONE, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1], vec![cmd::ALLOW; 40], vec![cmd::SEND; 12]];
    let mut read = 0;
    for _ in 0..1_000_000 {
        let mut bytes = if rng.below(4) == 0 {
            let n = rng.below(200);
            (0..n).map(|_| rng.next() as u8).collect::<Vec<u8>>()
        } else {
            seeds[rng.below(seeds.len())].clone()
        };
        for _ in 0..rng.below(4) {
            match rng.below(3) {
                0 if !bytes.is_empty() => {
                    let at = rng.below(bytes.len());
                    bytes[at] = rng.next() as u8;
                }
                1 => bytes.truncate(rng.below(bytes.len() + 1)),
                _ => bytes.push(rng.next() as u8),
            }
        }
        match Command::decode(&bytes) {
            Ok(Command::Start(c)) => assert!(c.helpers.len() <= MAX_HELPERS),
            Ok(Command::Open { hint, .. }) => assert!(hint.addresses.len() <= MAX_ADDRESSES),
            Ok(Command::Taken { list }) => assert!(list.len() <= MAX_LISTED),
            Ok(Command::Done { list }) => assert!(list.len() <= MAX_LISTED),
            Ok(Command::Send { len, .. }) => assert_eq!(len, bytes.len() - FRAME_AT),
            Ok(_) => {}
            Err(_) => continue,
        }
        read += 1;
    }
    assert!(read > 10_000, "the run read {read} commands: it shows little");
}

/// Tor's SOCKS handshake given random and changed bytes: it ends (with a request or a refusal), and never panics.
#[tokio::test]
async fn audit_socks_handshakes_from_random_bytes_end() {
    use crate::tor::handshake;
    use tokio::io::AsyncWriteExt;
    let mut rng = Rng(0x50c5);
    let seed = b"\x05\x02\x00\x02\x01\x04host\x01x\x05\x01\x00\x03\x0bexample.com\x01\xbb";
    let mut asked = 0;
    for _ in 0..20_000 {
        let mut bytes = seed.to_vec();
        for _ in 0..rng.below(3) {
            let at = rng.below(bytes.len());
            bytes[at] = rng.next() as u8;
        }
        let (mut client, mut proxy) = tokio::io::duplex(2048);
        client.write_all(&bytes).await.unwrap();
        client.shutdown().await.unwrap();
        if timeout(Duration::from_secs(2), handshake(&mut proxy)).await.expect("the handshake never ended").is_ok() {
            asked += 1;
        }
    }
    assert!(asked > 1_000, "{asked} handshakes were taken: it shows little");
}
