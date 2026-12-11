/// ML-KEM-768 in the Rust core (native/p2p, src/mlkem.rs: Cryspen's libcrux), reached through `dart:ffi`
/// (ml_kem_native_io.dart), for lib/net/ml_kem.dart to hand its work to wherever the core is there. A browser has
/// neither, and a build for one finds none (ml_kem_native_web.dart): there, as on an iPhone (whose app carries no core
/// yet) and with a core from before these functions, ML-KEM is the Dart one's.
library;

export 'ml_kem_native_io.dart' if (dart.library.js_interop) 'ml_kem_native_web.dart';
