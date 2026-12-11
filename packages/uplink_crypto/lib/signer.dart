/// Who signs: a name, a public key, and a way to sign with the private one, which stays wherever it is kept (Android's
/// keystore on a phone). What Uplink's relay hello and a plugin's review signature are made with.
library;

import 'dart:typed_data';

import 'crypto.dart';

/// Who this install is to a hub: its name, its public key, and a way to sign with the private one, which stays
/// wherever it is kept (Android's keystore on a phone).
abstract class NetSigner {
  /// Its name on the hub (made from its public key), and the public key itself.
  String get id;
  Uint8List get publicKey;

  /// A signature over [message]: r then s, 64 bytes.
  Future<Uint8List> sign(List<int> message);
}

/// A signer whose key pair is held in Dart: a computer, and the tests.
class KeysSigner implements NetSigner {
  KeysSigner(this.keys);
  final NetKeys keys;
  @override
  String get id => keys.id;
  @override
  Uint8List get publicKey => keys.public;
  @override
  Future<Uint8List> sign(List<int> message) async => NetCrypto.sign(keys, message);
}
