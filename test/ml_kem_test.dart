import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/ml_kem.dart';
import 'package:pointycastle/export.dart';

/// ML-KEM-768 (lib/net/ml_kem.dart) held to two implementations made apart from it. Go 1.26's crypto/mlkem, through
/// test/vectors/ml_kem_768.json (tool/ml_kem_vectors.go writes it): its keys from seeds, its derandomized
/// encapsulations, its implicit rejection values, the keys it refuses, and its own 100-round accumulated test.
/// OpenSSL 3.5 or later, asked live where it is installed (skipped where it isn't, so CI passes without it): a key
/// from a seed, and a secret carried each way between it and us. Then what no other implementation is needed for:
/// round trips with random keys, inputs of the wrong size, and section 7's checks.
void main() {
  final file = jsonDecode(File('test/vectors/ml_kem_768.json').readAsStringSync()) as Map<String, dynamic>;
  final keys = (file['keys'] as List).cast<Map<String, dynamic>>();
  Uint8List bytes(Object? hex) => NetCrypto.unhex(hex as String);
  String short(Object? hex) => '${(hex as String).substring(0, 12)}…';

  group('Go\'s crypto/mlkem (test/vectors/ml_kem_768.json)', () {
    test('the file is Go 1.26\'s, with keys from edge and made seeds, one of which needs a fourth XOF block', () {
      expect(file['made_by'], contains('go1.26'));
      expect(keys.length, greaterThanOrEqualTo(6));
      expect(keys.first['seed'], '00' * 64);
      expect(keys[1]['seed'], 'ff' * 64);
      // SampleNTT reads SHAKE128 168 bytes at a time until it has 256 coefficients; three blocks are enough nearly
      // always, and a key whose matrix needs a fourth shows the reading doesn't stop at three.
      expect(keys.any((k) => k['most_xof_blocks'] == 4), isTrue);
    });

    for (final k in keys) {
      final seed = bytes(k['seed']);
      final encapsulations = (k['encapsulations'] as List).cast<Map<String, dynamic>>();
      final tampered = (k['tampered'] as List).cast<Map<String, dynamic>>();

      test('the key from seed ${short(k['seed'])} is Go\'s: ek and the 2400-byte dk, byte for byte', () {
        final pair = MlKem768.keyPairFromSeed(seed);
        expect(NetCrypto.hex(pair.encapsulationKey), k['ek']);
        expect(NetCrypto.hex(pair.decapsulationKey), k['dk']);
      });

      test('seed ${short(k['seed'])}: encapsulating with Go\'s m gives Go\'s ciphertext and secret, and decapsulating Go\'s ciphertext gives its secret', () {
        final pair = MlKem768.keyPairFromSeed(seed);
        for (final e in encapsulations) {
          final ours = MlKem768.encapsulate(bytes(k['ek']), message: bytes(e['m']));
          expect(NetCrypto.hex(ours.ciphertext), e['c']);
          expect(NetCrypto.hex(ours.sharedSecret), e['k']);
          expect(NetCrypto.hex(MlKem768.decapsulate(pair.decapsulationKey, bytes(e['c']))), e['k']);
          // And with Go's dk, not ours (the same bytes, if the test above passed).
          expect(NetCrypto.hex(MlKem768.decapsulate(bytes(k['dk']), bytes(e['c']))), e['k']);
        }
      });

      test('seed ${short(k['seed'])}: a ciphertext with a bit flipped (${tampered.map((t) => t['changed']).join('; ')}) gives Go\'s rejection value', () {
        for (final t in tampered) {
          final got = MlKem768.decapsulate(bytes(k['dk']), bytes(t['c']));
          expect(NetCrypto.hex(got), t['k']);
          expect(encapsulations.map((e) => e['k']), isNot(contains(t['k'])));
        }
      });
    }

    test('a key whose every coefficient is q - 1 is taken, and encapsulates to it as Go does', () {
      final edge = file['edge_encapsulation'] as Map<String, dynamic>;
      final ours = MlKem768.encapsulate(bytes(edge['ek']), message: bytes(edge['m']));
      expect(NetCrypto.hex(ours.ciphertext), edge['c']);
      expect(NetCrypto.hex(ours.sharedSecret), edge['k']);
    });

    test('every key Go refuses is refused (section 7.2): coefficients of q, q + 1 and 4095, a byte short, a byte long', () {
      final refused = (file['refused_encapsulation_keys'] as List).cast<Map<String, dynamic>>();
      expect(refused.length, 5);
      for (final r in refused) {
        expect(() => MlKem768.encapsulate(bytes(r['ek'])), throwsArgumentError, reason: r['why'] as String);
      }
    });

    test('pointycastle\'s SHAKE128 read in pieces of any size gives Go\'s one long output', () {
      final shake = file['shake128'] as Map<String, dynamic>;
      final input = bytes(shake['input']), want = shake['output'] as String;
      final length = want.length ~/ 2;
      expect(length, greaterThan(168 * 4));
      for (final pieces in [
        [length],
        [168],
        [3],
        [1, 2, 165, 168, 169, 7],
        [100, 200, 300],
      ]) {
        final xof = SHAKEDigest(128)..update(input, 0, input.length);
        final out = Uint8List(length);
        var at = 0, p = 0;
        while (at < length) {
          final n = pieces[p++ % pieces.length].clamp(1, length - at);
          xof.doOutput(out, at, n);
          at += n;
        }
        expect(NetCrypto.hex(out), want, reason: 'pieces of $pieces');
      }
    });

    test('Go\'s own accumulated test: ${(file['accumulated'] as Map)['n']} rounds of keygen, encapsulation and decapsulation of a random ciphertext, summed', () {
      final accumulated = file['accumulated'] as Map<String, dynamic>;
      // As src/crypto/mlkem/mlkem_test.go's TestAccumulated: seeds, messages and the random ciphertexts all read in
      // turn from one SHAKE128 of nothing; everything made written into another, whose first 32 bytes are the sum.
      final s = SHAKEDigest(128), o = SHAKEDigest(128);
      Uint8List read(int n) {
        final out = Uint8List(n);
        s.doOutput(out, 0, n);
        return out;
      }

      void write(Uint8List b) => o.update(b, 0, b.length);
      for (var i = 0; i < (accumulated['n'] as int); i++) {
        final pair = MlKem768.keyPairFromSeed(read(64));
        write(pair.encapsulationKey);
        final e = MlKem768.encapsulate(pair.encapsulationKey, message: read(32));
        write(e.ciphertext);
        write(e.sharedSecret);
        expect(MlKem768.decapsulate(pair.decapsulationKey, e.ciphertext), e.sharedSecret);
        write(MlKem768.decapsulate(pair.decapsulationKey, read(1088)));
      }
      final sum = Uint8List(32);
      o.doFinalRange(sum, 0, 32);
      expect(NetCrypto.hex(sum), accumulated['shake128']);
    });
  });

  _openSslTests();

  group('round trips and inputs', () {
    test('random keys: the seed makes the same keys again, and each side ends with the same secret', () {
      for (var i = 0; i < 5; i++) {
        final made = MlKem768.generate();
        expect(made.seed.length, MlKem768.seedBytes);
        expect(made.keys.encapsulationKey.length, MlKem768.encapsulationKeyBytes);
        expect(made.keys.decapsulationKey.length, MlKem768.decapsulationKeyBytes);
        final again = MlKem768.keyPairFromSeed(made.seed);
        expect(again.encapsulationKey, made.keys.encapsulationKey);
        expect(again.decapsulationKey, made.keys.decapsulationKey);

        final e = MlKem768.encapsulate(made.keys.encapsulationKey);
        expect(e.ciphertext.length, MlKem768.ciphertextBytes);
        expect(e.sharedSecret.length, MlKem768.sharedSecretBytes);
        expect(MlKem768.decapsulate(made.keys.decapsulationKey, e.ciphertext), e.sharedSecret);

        // Encapsulating again to the same key: another message, so another ciphertext and secret.
        final other = MlKem768.encapsulate(made.keys.encapsulationKey);
        expect(other.ciphertext, isNot(e.ciphertext));
        expect(other.sharedSecret, isNot(e.sharedSecret));
      }
      expect(MlKem768.generate().seed, isNot(MlKem768.generate().seed));
    });

    test('a changed ciphertext gives J(z || c), as SHAKE256 makes it here, never the secret and never an error', () {
      final made = MlKem768.generate();
      final e = MlKem768.encapsulate(made.keys.encapsulationKey);
      final z = made.seed.sublist(32);
      for (final at in [0, 1, 500, 959, 960, 1087]) {
        final bad = Uint8List.fromList(e.ciphertext)..[at] ^= 0x10;
        final got = MlKem768.decapsulate(made.keys.decapsulationKey, bad);
        final j = Uint8List(32);
        (SHAKEDigest(256)..update(Uint8List.fromList([...z, ...bad]), 0, 32 + bad.length)).doFinalRange(j, 0, 32);
        expect(got, j, reason: 'byte $at');
        expect(got, isNot(e.sharedSecret));
      }
      // A ciphertext of zeros, and one of random bytes: also rejected quietly.
      expect(MlKem768.decapsulate(made.keys.decapsulationKey, Uint8List(MlKem768.ciphertextBytes)).length, 32);
      expect(MlKem768.decapsulate(made.keys.decapsulationKey, NetCrypto.randomBytes(MlKem768.ciphertextBytes)), isNot(e.sharedSecret));
    });

    test('inputs of the wrong size are refused', () {
      final made = MlKem768.generate();
      final e = MlKem768.encapsulate(made.keys.encapsulationKey);
      for (final n in [0, 32, 63, 65]) {
        expect(() => MlKem768.keyPairFromSeed(Uint8List(n)), throwsArgumentError, reason: 'seed of $n');
      }
      for (final n in [0, 1183, 1185, 2400]) {
        expect(() => MlKem768.encapsulate(Uint8List(n)), throwsArgumentError, reason: 'ek of $n');
      }
      for (final n in [0, 31, 33]) {
        expect(() => MlKem768.encapsulate(made.keys.encapsulationKey, message: Uint8List(n)), throwsArgumentError, reason: 'message of $n');
      }
      for (final n in [0, 1087, 1089, 1184]) {
        expect(() => MlKem768.decapsulate(made.keys.decapsulationKey, Uint8List(n)), throwsArgumentError, reason: 'ciphertext of $n');
      }
      for (final n in [0, 64, 2399, 2401]) {
        expect(() => MlKem768.decapsulate(Uint8List(n), e.ciphertext), throwsArgumentError, reason: 'dk of $n');
      }
    });

    test('an encapsulation key with a coefficient of q or more is refused (section 7.2), and q - 1 anywhere is taken', () {
      final ek = MlKem768.generate().keys.encapsulationKey;
      // Coefficient [index] (0 to 767) of t̂ set to [value]: two 12-bit values to three bytes, the even one low.
      Uint8List withCoefficient(int index, int value) {
        final b = Uint8List.fromList(ek);
        final at = index ~/ 2 * 3;
        var x = b[at] | b[at + 1] << 8 | b[at + 2] << 16;
        x = index.isEven ? (x & ~0xfff) | value : (x & ~(0xfff << 12)) | value << 12;
        b[at] = x & 0xff;
        b[at + 1] = x >> 8 & 0xff;
        b[at + 2] = x >> 16 & 0xff;
        return b;
      }

      for (final index in [0, 1, 255, 256, 511, 512, 766, 767]) {
        for (final value in [3329, 3330, 4095]) {
          expect(() => MlKem768.encapsulate(withCoefficient(index, value)), throwsArgumentError, reason: 'coefficient $index = $value');
        }
        expect(MlKem768.encapsulate(withCoefficient(index, 3328)).ciphertext.length, MlKem768.ciphertextBytes);
      }
      // ρ is any 32 bytes.
      final rhoAllOnes = Uint8List.fromList(ek)..fillRange(1152, 1184, 0xff);
      expect(MlKem768.encapsulate(rhoAllOnes).ciphertext.length, MlKem768.ciphertextBytes);
    });

    test('a decapsulation key whose H(ek) is not its ek\'s is refused (section 7.3); the parts the check doesn\'t cover are not', () {
      final made = MlKem768.generate();
      final e = MlKem768.encapsulate(made.keys.encapsulationKey);
      final dk = made.keys.decapsulationKey;
      for (final at in [1152, 2000, 2335, 2336, 2367]) {
        final bad = Uint8List.fromList(dk)..[at] ^= 1;
        expect(() => MlKem768.decapsulate(bad, e.ciphertext), throwsArgumentError, reason: 'byte $at');
      }
      // A changed ŝ or z isn't caught by the check: it gives a rejection value, not the secret, and no error.
      for (final at in [0, 1151, 2368, 2399]) {
        final changed = Uint8List.fromList(dk)..[at] ^= 1;
        final got = MlKem768.decapsulate(changed, e.ciphertext);
        if (at < 1152) expect(got, isNot(e.sharedSecret), reason: 'byte $at');
        if (at >= 2368) expect(got, e.sharedSecret, reason: 'z is used only to reject, byte $at');
      }
    });

    test('Compress gives the standard\'s rounding, x·2^d/q to the nearest with halves up, for every x below q', () {
      for (final d in [1, 4, 5, 10]) {
        for (var x = 0; x < 3329; x++) {
          final want = ((x << (d + 1)) + 3329) ~/ (2 * 3329) % (1 << d);
          if (MlKem768.debugCompress(x, d) != want) fail('Compress_$d($x) is ${MlKem768.debugCompress(x, d)}, not $want');
        }
      }
    });
  });
}

/// The DER an ML-KEM-768 encapsulation key is wrapped in as a SubjectPublicKeyInfo: NIST's algorithm identifier for
/// it (OID 2.16.840.1.101.3.4.4.2), then a BIT STRING of the 1184 bytes. Every key OpenSSL makes here is held to it.
final _spkiPrefix = NetCrypto.unhex('308204b2300b0609608648016503040402038204a100');

/// The OpenSSL 3.5-or-later binaries found here, one for each version: Homebrew's, then whatever `openssl` is.
List<({String path, String version})> _findOpenSsl() {
  final candidates = ['/opt/homebrew/bin/openssl', '/opt/homebrew/opt/openssl@3/bin/openssl', '/usr/local/bin/openssl', '/usr/local/opt/openssl@3/bin/openssl', 'openssl'];
  final found = <({String path, String version})>[];
  for (final path in candidates) {
    try {
      final r = Process.runSync(path, ['version']);
      final m = RegExp(r'^OpenSSL (\d+)\.(\d+)\.(\d+)').firstMatch('${r.stdout}'.trim());
      if (r.exitCode != 0 || m == null) continue;
      final major = int.parse(m.group(1)!), minor = int.parse(m.group(2)!);
      if (major < 3 || (major == 3 && minor < 5)) continue;
      final version = '$major.$minor.${m.group(3)}';
      if (!found.any((f) => f.version == version)) found.add((path: path, version: version));
    } catch (_) {
      // Not there.
    }
  }
  return found;
}

void _openSslTests() {
  final found = _findOpenSsl();
  if (found.isEmpty) {
    test('OpenSSL agrees', () {}, skip: 'no OpenSSL 3.5 or later here (ML-KEM came in 3.5); Go\'s vectors still ran');
    return;
  }
  for (final openssl in found) {
    group('OpenSSL ${openssl.version} (${openssl.path}), live', () {
      late Directory dir;
      setUpAll(() => dir = Directory.systemTemp.createTempSync('ml_kem_openssl_'));
      tearDownAll(() => dir.deleteSync(recursive: true));

      String path(String name) => '${dir.path}/$name';
      void run(List<String> args) {
        final r = Process.runSync(openssl.path, args);
        if (r.exitCode != 0) fail('openssl ${args.join(' ')} failed: ${r.stderr}');
      }

      /// A key OpenSSL makes, from [seed] if given: its private key file, and the ek and the 2400-byte dk read out of
      /// its DER (a PKCS#8 holding both the seed and the expanded key, OpenSSL's default; the seed is checked too).
      ({String file, Uint8List ek, Uint8List dk}) opensslKey(String name, {Uint8List? seed}) {
        run([
          'genpkey', '-algorithm', 'ML-KEM-768',
          if (seed != null) ...['-pkeyopt', 'hexseed:${NetCrypto.hex(seed)}'],
          '-outform', 'DER', '-out', path('$name.der'), '-outpubkey', path('$name.pub.der'),
        ]);
        final private = File(path('$name.der')).readAsBytesSync(), public = File(path('$name.pub.der')).readAsBytesSync();
        expect(public.length, _spkiPrefix.length + MlKem768.encapsulationKeyBytes);
        expect(public.sublist(0, _spkiPrefix.length), _spkiPrefix);
        final dkAt = private.length - MlKem768.decapsulationKeyBytes;
        expect(private.sublist(dkAt - 4, dkAt), [0x04, 0x82, 0x09, 0x60], reason: 'an OCTET STRING of 2400 bytes last');
        if (seed != null) expect(private.sublist(dkAt - 4 - 64 - 2, dkAt - 4), [0x04, 0x40, ...seed], reason: 'then the seed before it');
        return (file: path('$name.der'), ek: public.sublist(_spkiPrefix.length), dk: private.sublist(dkAt));
      }

      test('a key from a hex seed is ours: the same ek, and the same 2400-byte dk', () {
        for (final seed in [Uint8List.fromList(List.generate(64, (i) => (i * 7 + 1) & 0xff)), NetCrypto.randomBytes(64)]) {
          final theirs = opensslKey('seeded', seed: seed);
          final ours = MlKem768.keyPairFromSeed(seed);
          expect(NetCrypto.hex(ours.encapsulationKey), NetCrypto.hex(theirs.ek));
          expect(NetCrypto.hex(ours.decapsulationKey), NetCrypto.hex(theirs.dk));
        }
      });

      test('OpenSSL encapsulates to our key, and we decapsulate its secret', () {
        for (var i = 0; i < 3; i++) {
          final ours = MlKem768.generate().keys;
          File(path('ours.pub.der')).writeAsBytesSync([..._spkiPrefix, ...ours.encapsulationKey]);
          run(['pkeyutl', '-encap', '-pubin', '-inkey', path('ours.pub.der'), '-out', path('ct.bin'), '-secret', path('ss.bin')]);
          final ct = File(path('ct.bin')).readAsBytesSync();
          expect(ct.length, MlKem768.ciphertextBytes);
          expect(NetCrypto.hex(MlKem768.decapsulate(ours.decapsulationKey, ct)), NetCrypto.hex(File(path('ss.bin')).readAsBytesSync()));
        }
      });

      test('we encapsulate to OpenSSL\'s key, and it decapsulates our secret', () {
        for (var i = 0; i < 3; i++) {
          final theirs = opensslKey('theirs');
          final e = MlKem768.encapsulate(theirs.ek);
          File(path('ct.bin')).writeAsBytesSync(e.ciphertext);
          run(['pkeyutl', '-decap', '-inkey', theirs.file, '-in', path('ct.bin'), '-out', path('ss.bin')]);
          expect(NetCrypto.hex(File(path('ss.bin')).readAsBytesSync()), NetCrypto.hex(e.sharedSecret));
        }
      });

      test('a changed ciphertext: OpenSSL\'s implicit rejection value is ours', () {
        final seed = NetCrypto.randomBytes(64);
        final theirs = opensslKey('reject', seed: seed);
        final e = MlKem768.encapsulate(theirs.ek);
        for (final at in [3, 1000]) {
          final bad = Uint8List.fromList(e.ciphertext)..[at] ^= 0x04;
          File(path('bad.bin')).writeAsBytesSync(bad);
          run(['pkeyutl', '-decap', '-inkey', theirs.file, '-in', path('bad.bin'), '-out', path('ss.bin')]);
          final rejected = File(path('ss.bin')).readAsBytesSync();
          expect(NetCrypto.hex(MlKem768.decapsulate(MlKem768.keyPairFromSeed(seed).decapsulationKey, bad)), NetCrypto.hex(rejected));
          expect(rejected, isNot(e.sharedSecret));
        }
      });
    });
  }
}
