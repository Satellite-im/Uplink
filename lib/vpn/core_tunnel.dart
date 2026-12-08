/// The VPN for Uplink alone, where this build carries it: WireGuard in the Rust core (native/p2p, src/vpn.rs) behind a
/// SOCKS5 proxy on this device's loopback, reached through `dart:ffi` (core_tunnel_io.dart). A browser has none
/// (core_tunnel_web.dart).
library;

export 'core_tunnel_io.dart' if (dart.library.js_interop) 'core_tunnel_web.dart';
