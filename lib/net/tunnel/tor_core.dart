/// Tor, where this build carries it: Arti in the Rust core (native/p2p, src/tor.rs), reached through `dart:ffi`
/// (tor_core_io.dart). A browser has neither, and a build for one finds none (tor_core_web.dart).
library;

export 'tor_core_io.dart' if (dart.library.js_interop) 'tor_core_web.dart';
