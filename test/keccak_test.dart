import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/keccak.dart';
import 'package:pointycastle/export.dart';

/// lib/net/keccak.dart held to pointycastle's SHA-3 and SHAKE, which it replaces for ML-KEM, at every length around a
/// block's edge and in pieces, and to FIPS 202's examples.
void main() {
  Uint8List pcShake(int bits, Uint8List data, int length) {
    final x = SHAKEDigest(bits)..update(data, 0, data.length);
    final out = Uint8List(length);
    x.doFinalRange(out, 0, length);
    return out;
  }

  test('FIPS 202\'s examples: SHA3-256 and SHA3-512 of nothing and of "abc", SHAKE128 and SHAKE256 of nothing', () {
    expect(NetCrypto.hex(Keccak.sha3_256Of(Uint8List(0))), 'a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a');
    expect(NetCrypto.hex(Keccak.sha3_256Of(Uint8List.fromList('abc'.codeUnits))), '3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532');
    expect(NetCrypto.hex(Keccak.sha3_512Of(Uint8List.fromList('abc'.codeUnits))),
        'b751850b1a57168a5693cd924b6b096e08f621827444f70d884f5d0240d2712e10e116e9192af3c91a7ec57647e3934057340b4cf408d5a56592f8274eec53f0');
    expect(NetCrypto.hex(Keccak.shake128Of(Uint8List(0), 32)), '7f9c2ba4e88f827d616045507605853ed73b8093f6efbc88eb1a6eacfa66ef26');
    expect(NetCrypto.hex(Keccak.shake256Of(Uint8List(0), 32)), '46b9dd2b0ba88d13233b3feb743eeb243fcd52ea62b81b82b50c27646ed5762f');
  });

  test('the same as pointycastle for every input length from 0 to 3 blocks and outputs across block edges', () {
    final r = Random(7);
    for (var n = 0; n <= 3 * 168 + 2; n++) {
      final data = Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
      expect(Keccak.sha3_256Of(data), SHA3Digest(256).process(data), reason: 'SHA3-256 of $n bytes');
      expect(Keccak.sha3_512Of(data), SHA3Digest(512).process(data), reason: 'SHA3-512 of $n bytes');
      final len = 1 + r.nextInt(600);
      expect(Keccak.shake128Of(data, len), pcShake(128, data, len), reason: 'SHAKE128 of $n bytes, $len out');
      expect(Keccak.shake256Of(data, len), pcShake(256, data, len), reason: 'SHAKE256 of $n bytes, $len out');
    }
  });

  test('taken in and read out in pieces of any size, the same as all at once', () {
    final r = Random(11);
    final data = Uint8List.fromList(List.generate(1000, (_) => r.nextInt(256)));
    final whole = Keccak.shake128Of(data, 2000);
    for (var trial = 0; trial < 50; trial++) {
      final k = Keccak.shake128();
      var at = 0;
      while (at < data.length) {
        final n = min(r.nextInt(200), data.length - at);
        if (n == 1) {
          k.absorbByte(data[at]);
        } else {
          k.absorb(data, at, at + n);
        }
        at += n;
      }
      final out = Uint8List(2000);
      var o = 0;
      while (o < out.length) {
        final n = min(1 + r.nextInt(300), out.length - o);
        k.squeeze(out, o, n);
        o += n;
      }
      expect(out, whole);
    }
  });
}
