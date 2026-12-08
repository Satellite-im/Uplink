/*
 * The direct network's core (native/p2p; docs/OPEN_NETWORK.md, section 2): the whole C interface.
 *
 * A node is a number. Commands go in as bytes; events come out as messages the library posts to the Dart port the
 * node was made with, through the Dart VM's own Dart_PostCObject: the library never calls into Dart, so it cannot call
 * an isolate that has gone (a post to its port fails, and every node made for that port is then let go). README.md
 * beside this folder lays out commands, events and messages. lib/net/p2p/node_ffi.dart is the one caller.
 *
 * Nothing here waits on the network, and every function may be called from any thread.
 */
#ifndef GHOST_P2P_H
#define GHOST_P2P_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* What ghost_p2p_abi() answers in this version of the interface. A caller that finds another number uses nothing. */
#define GHOST_P2P_ABI 2

/* The Dart VM interface's major version (DART_API_DL_MAJOR_VERSION) whose message layout the library writes. */
#define GHOST_P2P_DART_API_MAJOR 2

/* What ghost_p2p_command() answers. */
#define GHOST_P2P_OK 0
#define GHOST_P2P_NO_NODE (-1)   /* There is no such node. */
#define GHOST_P2P_MALFORMED (-2) /* The command could not be read. */
#define GHOST_P2P_NO_STREAM (-3) /* SEND: there is no such stream (it has closed). */
#define GHOST_P2P_OVERFLOW (-4)  /* SEND: the stream's queue was full, and the stream is now closed. */
#define GHOST_P2P_TOO_LONG (-5)  /* SEND: the frame is longer than a stream carries (1 MiB). */
#define GHOST_P2P_PANICKED (-6)  /* A bug in the library was caught. */

/* Dart_PostCObject, as the Dart VM gives it (NativeApi.postCObject): the port, then the message. */
typedef bool (*ghost_p2p_post_cb)(int64_t port, void *message);

/* The number of this interface: GHOST_P2P_ABI. */
uint32_t ghost_p2p_abi(void);

/*
 * Whether this copy of the library has what it needs of the system to make a node: on Android, the app's context,
 * which Kotlin hands over (P2pCore.kt, the first time the app starts a node); elsewhere nothing. 1 or 0.
 */
int32_t ghost_p2p_ready(void);

/*
 * The node id a node key makes, with nothing started. `secret` is 32 bytes; `out` is room for 32.
 * Answers GHOST_P2P_OK, or GHOST_P2P_MALFORMED where either is null.
 */
int32_t ghost_p2p_node_id(const uint8_t *secret, uint8_t *out);

/*
 * Makes a node, not started, whose events are posted to the Dart port `port` (RawReceivePort.sendPort.nativePort)
 * through `post`. `dart_api_major` is NativeApi.majorVersion: another than GHOST_P2P_DART_API_MAJOR lays messages out
 * otherwise, and no node is made. Answers its number, or 0 where it could not be made. Each message is a list: the
 * node's number, then each event's bytes in order, and for a FRAME event its frame's bytes after it.
 */
uint64_t ghost_p2p_new(int64_t port, ghost_p2p_post_cb post, int64_t dart_api_major);

/*
 * Gives a node a command: `len` bytes, read before this returns and not kept. Answers one of the numbers above.
 * What the command comes to is said in events.
 */
int32_t ghost_p2p_command(uint64_t node, const uint8_t *command, size_t len);

/*
 * Stops a node and forgets it. Once this has returned nothing more of it is posted; its links and sockets close in
 * the background, within a few seconds.
 */
void ghost_p2p_drop(uint64_t node);

/*
 * ghost_p2p_drop with the node's number as the token: for a NativeFinalizer attached to each node, so that the nodes
 * of an isolate that ends are stopped as it ends, even ones that would never have posted again.
 */
void ghost_p2p_finalize(void *token);

/*
 * Tor (native/p2p/src/tor.rs): Arti behind a SOCKS5 proxy on 127.0.0.1, for the app's "Through Tor" mode. Looked up
 * apart from the functions above, and outside GHOST_P2P_ABI: a library without them offers no Tor. Nothing of Tor
 * runs, or is made, until ghost_tor_start is called. Every function may be called from any thread.
 */

/* What ghost_tor_start answers where it answers no port. */
#define GHOST_TOR_BAD_ARGUMENT (-1) /* A folder was null, empty or not UTF-8. */
#define GHOST_TOR_NO_LISTENER (-2)  /* The proxy could not listen on loopback. */
#define GHOST_TOR_NO_TOR (-3)       /* Tor could not be set up (ghost_tor_problem says why). */

/* What ghost_tor_state answers. */
#define GHOST_TOR_OFF 0
#define GHOST_TOR_STARTING 1 /* Bootstrapping: streams asked for wait for it. */
#define GHOST_TOR_READY 2
#define GHOST_TOR_FAILED 3   /* Bootstrapping gave up; a stream asked for, or ghost_tor_start again, tries once more. */

/*
 * Starts Tor once for the process and a SOCKS5 listener on 127.0.0.1 (a port the system picks). Answers the port
 * (1..65535) at once, before bootstrapping is done (streams asked for meanwhile wait for it, two minutes at most), or
 * one of the negative codes above. A second call while it runs answers the same port. state_dir and cache_dir:
 * NUL-terminated UTF-8 paths, made where missing.
 */
int32_t ghost_tor_start(const char *state_dir, const char *cache_dir);

/* GHOST_TOR_OFF, _STARTING, _READY or _FAILED. */
int32_t ghost_tor_state(void);

/* Bootstrap progress, 0..100 (100 only when ready; 0 while off). */
int32_t ghost_tor_progress(void);

/*
 * Writes the last problem (UTF-8, no NUL) into buf, at most len bytes; answers its whole length in bytes (0: none).
 * With buf null or len 0, writes nothing and answers the length.
 */
int32_t ghost_tor_problem(uint8_t *buf, int32_t len);

/* Stops Tor and the listener, closing every stream through it. Safe to call when off. Start may be called again after. */
void ghost_tor_stop(void);

/*
 * The VPN (native/p2p/src/vpn.rs): WireGuard (boringtun, with smoltcp's TCP/IP) inside this process, behind a SOCKS5
 * proxy on 127.0.0.1, for the app's own connections alone; no tunnel of the system's. Looked up apart from the
 * functions above, and outside GHOST_P2P_ABI, as Tor's are: a library without them offers no VPN. Nothing of it runs,
 * or is made, until ghost_vpn_start is called. Every function may be called from any thread.
 */

/* What ghost_vpn_start answers where it answers no port. */
#define GHOST_VPN_BAD_ARGUMENT (-1) /* Null or not UTF-8, or a username of no bytes or more than 255. */
#define GHOST_VPN_NO_LISTENER (-2)  /* The proxy could not listen on loopback. */
#define GHOST_VPN_BAD_CONFIG (-3)   /* The configuration was not understood (ghost_vpn_problem says what of it). */
#define GHOST_VPN_NO_ENDPOINT (-4)  /* The peer's Endpoint could not be resolved. */

/* What ghost_vpn_state answers. */
#define GHOST_VPN_OFF 0
#define GHOST_VPN_CONNECTING 1 /* No handshake yet since the start: streams asked for wait for one (20 s at most). */
#define GHOST_VPN_ON 2         /* A handshake with the peer in the last 180 s. */
#define GHOST_VPN_FAILED 3     /* None within 20 s of the start, or none for 180 s. It keeps trying. */

/*
 * Starts the VPN and a SOCKS5 listener on 127.0.0.1 (a port the system picks). config: wg-quick's text ([Interface]
 * PrivateKey, Address (the first IPv4 one), DNS (the first IPv4 one), MTU (1420); one [Peer] with PublicKey, Endpoint
 * (host:port, resolved here by the system, once), PresharedKey, PersistentKeepalive (25); AllowedIPs ignored). user:
 * the one RFC 1929 username the proxy takes (any password); no authentication and other usernames are refused.
 * Answers the port (1..65535) at once, before the handshake, or one of the negative codes above. Called again while
 * it runs: switches to the new configuration on the same port, keeping the first username, and drops open streams;
 * one that fails leaves the tunnel there was. NUL-terminated UTF-8 strings.
 */
int32_t ghost_vpn_start(const char *config, const char *user);

/* GHOST_VPN_OFF, _CONNECTING, _ON or _FAILED. */
int32_t ghost_vpn_state(void);

/*
 * Bytes received from and sent to the peer in UDP datagrams (what the node counts against the allowance), since the
 * last ghost_vpn_start that started or switched the tunnel. Either pointer may be null. 0, or -1 while off.
 */
int32_t ghost_vpn_stats(uint64_t *rx, uint64_t *tx);

/*
 * Writes the VPN's problem (UTF-8, no NUL) into buf, at most len bytes; answers its whole length in bytes (0: none).
 * With buf null or len 0, writes nothing and answers the length.
 */
int32_t ghost_vpn_problem(uint8_t *buf, int32_t len);

/* Stops the VPN and the listener, closing every stream through it. Safe to call when off. Start may be called again. */
void ghost_vpn_stop(void);

/*
 * ML-KEM-768 (NIST FIPS 203; native/p2p/src/mlkem.rs, Cryspen's libcrux-ml-kem): the post-quantum half of forward
 * secrecy's one-off keys. Looked up apart from the functions above, and outside GHOST_P2P_ABI: a library without them
 * leaves the app its own ML-KEM in Dart (lib/net/ml_kem.dart). They keep no state and start nothing; each may be
 * called from any thread, from several at once. Every input is read whole before anything is written, so an answer
 * may go into the buffer an input came in. The caller makes the seed and the message from a secure random source.
 */

/* What ghost_mlkem768_* answer. On anything but GHOST_MLKEM_OK every answer buffer is written with zeros. */
#define GHOST_MLKEM_OK 0
#define GHOST_MLKEM_BAD_KEY (-1)   /* The key fails FIPS 203 section 7: 7.2's check of ek, or 7.3's hash check of dk. */
#define GHOST_MLKEM_MALFORMED (-2) /* A pointer was null. Nothing is written. */
#define GHOST_MLKEM_PANICKED (-6)  /* A bug in the library was caught. */

/* Sizes, FIPS 203 table 3. */
#define GHOST_MLKEM768_SEED_BYTES 64 /* d || z */
#define GHOST_MLKEM768_EK_BYTES 1184
#define GHOST_MLKEM768_DK_BYTES 2400
#define GHOST_MLKEM768_CT_BYTES 1088
#define GHOST_MLKEM768_SS_BYTES 32
#define GHOST_MLKEM768_M_BYTES 32

/*
 * ML-KEM.KeyGen_internal(d, z), seed = d || z: the encapsulation key into ek, the decapsulation key
 * (dk_PKE || ek || H(ek) || z) into dk. GHOST_MLKEM_OK, or _MALFORMED.
 */
int32_t ghost_mlkem768_keypair(const uint8_t seed[64], uint8_t ek[1184], uint8_t dk[2400]);

/*
 * ML-KEM.Encaps_internal(ek, m), after section 7.2's check of ek (every coefficient below q): the ciphertext into ct,
 * the shared secret into ss. GHOST_MLKEM_OK; _BAD_KEY where ek fails the check; or _MALFORMED.
 */
int32_t ghost_mlkem768_encaps(const uint8_t ek[1184], const uint8_t m[32], uint8_t ct[1088], uint8_t ss[32]);

/*
 * ML-KEM.Decaps(dk, ct), after section 7.3's hash check of dk (the H(ek) it holds is its ek's), every time: the shared
 * secret into ss, or for a ciphertext that was changed the implicit rejection value J(z || ct), never an error.
 * GHOST_MLKEM_OK; _BAD_KEY where dk fails the check; or _MALFORMED.
 */
int32_t ghost_mlkem768_decaps(const uint8_t dk[2400], const uint8_t ct[1088], uint8_t ss[32]);

#ifdef __cplusplus
}
#endif

#endif
