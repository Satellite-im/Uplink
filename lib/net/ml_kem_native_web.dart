/// A browser has no `dart:ffi` and no Rust core: [MlKemNative.available] is false, and lib/net/ml_kem.dart does
/// ML-KEM-768 in its own Dart.
library;

import 'dart:typed_data';

abstract final class MlKemNative {
  static const int ok = 0, badKey = -1;

  static bool get available => false;

  static int keyPair(Uint8List seed, Uint8List encapsulationKey, Uint8List decapsulationKey) => throw UnsupportedError('no ML-KEM core in a browser');

  static int encapsulate(Uint8List encapsulationKey, Uint8List message, Uint8List ciphertext, Uint8List sharedSecret) =>
      throw UnsupportedError('no ML-KEM core in a browser');

  static int decapsulate(Uint8List decapsulationKey, Uint8List ciphertext, Uint8List sharedSecret) =>
      throw UnsupportedError('no ML-KEM core in a browser');
}
