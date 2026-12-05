import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/forward_secrecy.dart';
import 'package:ghost_messaging/net/ml_kem.dart';
import 'package:ghost_messaging/net/ml_kem_native.dart';
import 'package:ghost_messaging/net/ml_kem_native_web.dart' as web;
import 'package:pointycastle/export.dart';

/// ML-KEM-768 in the Rust core (native/p2p, src/mlkem.rs: libcrux; lib/net/ml_kem_native.dart) held to the pure-Dart
/// one (lib/net/ml_kem.dart), which test/ml_kem_test.dart holds to Go and OpenSSL: the same bytes for every vector in
/// test/vectors/ml_kem_768.json and for a few hundred random seeds and messages, each one's ciphertexts opened by the
/// other, the same keys refused, and forward secrecy's post-quantum sealing across the two.
///
/// It needs the core built with ML-KEM in it, which `flutter test` finds by GHOST_P2P_LIB:
///
///     (cd native/p2p && cargo build --release)
///     GHOST_P2P_LIB=$PWD/native/p2p/target/release/libghost_p2p.dylib flutter test test/ml_kem_native_test.dart
///
/// Where none loads (no GHOST_P2P_LIB, or a core from before ML-KEM, such as an older build/p2p/mac), every test that
/// needs it is skipped and says why; test/ml_kem_test.dart and test/forward_secrecy_test.dart then run on the Dart one.
/// GHOST_MLKEM_BENCH=1 adds a measurement of each, printed.
void main() {
  final loaded = MlKemNative.available;
  final skip = loaded
      ? null
      : 'no Rust core with ML-KEM loads here (GHOST_P2P_LIB is ${Platform.environment['GHOST_P2P_LIB'] ?? 'not set'}): build native/p2p '
            '(cargo build --release) and run with GHOST_P2P_LIB=\$PWD/native/p2p/target/release/libghost_p2p.dylib';
  final file = jsonDecode(File('test/vectors/ml_kem_768.json').readAsStringSync()) as Map<String, dynamic>;
  final keys = (file['keys'] as List).cast<Map<String, dynamic>>();
  Uint8List bytes(Object? hex) => NetCrypto.unhex(hex as String);

  /// [work] done in Dart, with the core there.
  T inDart<T>(T Function() work) {
    MlKem768.debugNative = false;
    try {
      return work();
    } finally {
      MlKem768.debugNative = true;
    }
  }

  /// [work] done in the core.
  T inCore<T>(T Function() work) {
    expect(MlKem768.usesNative, isTrue);
    return work();
  }

  test('a browser has no core: the Dart one does the work there', () {
    expect(web.MlKemNative.available, isFalse);
  });

  test('which one is in use: the core where it loads and the switch lets it, else Dart', () {
    expect(MlKem768.usesNative, loaded);
    MlKem768.debugNative = false;
    addTearDown(() => MlKem768.debugNative = true);
    expect(MlKem768.usesNative, isFalse);
    MlKem768.debugNative = true;
    expect(MlKem768.usesNative, loaded);
  });

  group('the core against the Dart one', () {
    for (final k in keys) {
      test('Go\'s seed ${(k['seed'] as String).substring(0, 12)}…: the same keys, ciphertexts, secrets and rejection values', () {
        final seed = bytes(k['seed']);
        final ours = inCore(() => MlKem768.keyPairFromSeed(seed));
        final dart = inDart(() => MlKem768.keyPairFromSeed(seed));
        expect(NetCrypto.hex(ours.encapsulationKey), k['ek']);
        expect(NetCrypto.hex(ours.decapsulationKey), k['dk']);
        expect(ours.encapsulationKey, dart.encapsulationKey);
        expect(ours.decapsulationKey, dart.decapsulationKey);
        for (final e in (k['encapsulations'] as List).cast<Map<String, dynamic>>()) {
          final m = bytes(e['m']);
          final core = inCore(() => MlKem768.encapsulate(ours.encapsulationKey, message: m));
          expect(NetCrypto.hex(core.ciphertext), e['c']);
          expect(NetCrypto.hex(core.sharedSecret), e['k']);
          expect(NetCrypto.hex(inCore(() => MlKem768.decapsulate(ours.decapsulationKey, bytes(e['c'])))), e['k']);
        }
        for (final t in (k['tampered'] as List).cast<Map<String, dynamic>>()) {
          final c = bytes(t['c']);
          expect(NetCrypto.hex(inCore(() => MlKem768.decapsulate(ours.decapsulationKey, c))), t['k']);
          expect(inCore(() => MlKem768.decapsulate(ours.decapsulationKey, c)), inDart(() => MlKem768.decapsulate(dart.decapsulationKey, c)));
        }
      }, skip: skip);
    }

    test('the edge key (every coefficient q - 1) is taken by both, and every key Go refuses is refused by both', () {
      final edge = file['edge_encapsulation'] as Map<String, dynamic>;
      final core = inCore(() => MlKem768.encapsulate(bytes(edge['ek']), message: bytes(edge['m'])));
      expect(NetCrypto.hex(core.ciphertext), edge['c']);
      expect(NetCrypto.hex(core.sharedSecret), edge['k']);
      for (final r in (file['refused_encapsulation_keys'] as List).cast<Map<String, dynamic>>()) {
        expect(() => inCore(() => MlKem768.encapsulate(bytes(r['ek']))), throwsArgumentError, reason: 'the core: ${r['why']}');
        expect(() => inDart(() => MlKem768.encapsulate(bytes(r['ek']))), throwsArgumentError, reason: 'Dart: ${r['why']}');
      }
    }, skip: skip);

    test('Go\'s accumulated test, in the core: ${(file['accumulated'] as Map)['n']} rounds summed', () {
      final accumulated = file['accumulated'] as Map<String, dynamic>;
      final s = SHAKEDigest(128), o = SHAKEDigest(128);
      Uint8List read(int n) {
        final out = Uint8List(n);
        s.doOutput(out, 0, n);
        return out;
      }

      void write(Uint8List b) => o.update(b, 0, b.length);
      inCore(() {
        for (var i = 0; i < (accumulated['n'] as int); i++) {
          final pair = MlKem768.keyPairFromSeed(read(64));
          write(pair.encapsulationKey);
          final e = MlKem768.encapsulate(pair.encapsulationKey, message: read(32));
          write(e.ciphertext);
          write(e.sharedSecret);
          write(MlKem768.decapsulate(pair.decapsulationKey, read(1088)));
        }
      });
      final sum = Uint8List(32);
      o.doFinalRange(sum, 0, 32);
      expect(NetCrypto.hex(sum), accumulated['shake128']);
    }, skip: skip);

    test('300 random seeds and messages: the same bytes from both, and what one encapsulates the other decapsulates', () {
      for (var i = 0; i < 300; i++) {
        final seed = NetCrypto.randomBytes(64), m = NetCrypto.randomBytes(32);
        final core = inCore(() => MlKem768.keyPairFromSeed(seed)), dart = inDart(() => MlKem768.keyPairFromSeed(seed));
        expect(core.encapsulationKey, dart.encapsulationKey, reason: 'ek, seed ${NetCrypto.hex(seed)}');
        expect(core.decapsulationKey, dart.decapsulationKey, reason: 'dk, seed ${NetCrypto.hex(seed)}');

        final byCore = inCore(() => MlKem768.encapsulate(core.encapsulationKey, message: m));
        final byDart = inDart(() => MlKem768.encapsulate(core.encapsulationKey, message: m));
        expect(byCore.ciphertext, byDart.ciphertext, reason: 'c, seed ${NetCrypto.hex(seed)}, m ${NetCrypto.hex(m)}');
        expect(byCore.sharedSecret, byDart.sharedSecret, reason: 'K, seed ${NetCrypto.hex(seed)}, m ${NetCrypto.hex(m)}');

        // Each way: encapsulated with no message given (each side's own random m), opened by the other.
        final fromCore = inCore(() => MlKem768.encapsulate(core.encapsulationKey));
        expect(inDart(() => MlKem768.decapsulate(core.decapsulationKey, fromCore.ciphertext)), fromCore.sharedSecret);
        final fromDart = inDart(() => MlKem768.encapsulate(core.encapsulationKey));
        expect(inCore(() => MlKem768.decapsulate(core.decapsulationKey, fromDart.ciphertext)), fromDart.sharedSecret);

        // A changed ciphertext: the same rejection value from both, never the secret.
        final bad = Uint8List.fromList(byCore.ciphertext)..[i * 37 % MlKem768.ciphertextBytes] ^= 1 << (i % 8);
        final rejected = inCore(() => MlKem768.decapsulate(core.decapsulationKey, bad));
        expect(rejected, inDart(() => MlKem768.decapsulate(core.decapsulationKey, bad)));
        expect(rejected, isNot(byCore.sharedSecret));
      }
    }, skip: skip);

    test('inputs that are views into larger lists give the same bytes as copies', () {
      final room = NetCrypto.randomBytes(64 + 3000);
      final seed = Uint8List.sublistView(room, 7, 71);
      final pair = inCore(() => MlKem768.keyPairFromSeed(seed));
      expect(pair.encapsulationKey, inDart(() => MlKem768.keyPairFromSeed(Uint8List.fromList(seed))).encapsulationKey);
      final ekView = Uint8List(1184 + 5)..setAll(5, pair.encapsulationKey);
      final m = Uint8List.sublistView(room, 100, 132);
      final e = inCore(() => MlKem768.encapsulate(Uint8List.sublistView(ekView, 5), message: m));
      expect(e.sharedSecret, inDart(() => MlKem768.encapsulate(pair.encapsulationKey, message: Uint8List.fromList(m))).sharedSecret);
      final dkView = Uint8List(2400 + 3)..setAll(3, pair.decapsulationKey);
      final cView = Uint8List(1088 + 9)..setAll(9, e.ciphertext);
      expect(inCore(() => MlKem768.decapsulate(Uint8List.sublistView(dkView, 3), Uint8List.sublistView(cView, 9))), e.sharedSecret);
    }, skip: skip);

    test('the same keys refused by both: coefficients of q or more, and a decapsulation key whose H(ek) is not its ek\'s', () {
      final made = inCore(MlKem768.generate);
      final ek = made.keys.encapsulationKey, dk = made.keys.decapsulationKey;
      final e = inCore(() => MlKem768.encapsulate(ek));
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
          final bad = withCoefficient(index, value);
          expect(() => inCore(() => MlKem768.encapsulate(bad)), throwsArgumentError, reason: 'the core: coefficient $index = $value');
          expect(() => inDart(() => MlKem768.encapsulate(bad)), throwsArgumentError, reason: 'Dart: coefficient $index = $value');
        }
        final edge = withCoefficient(index, 3328), m = NetCrypto.randomBytes(32);
        expect(inCore(() => MlKem768.encapsulate(edge, message: m)).ciphertext, inDart(() => MlKem768.encapsulate(edge, message: m)).ciphertext);
      }
      for (final at in [1152, 2000, 2335, 2336, 2367]) {
        final bad = Uint8List.fromList(dk)..[at] ^= 1;
        expect(() => inCore(() => MlKem768.decapsulate(bad, e.ciphertext)), throwsArgumentError, reason: 'the core: byte $at');
        expect(() => inDart(() => MlKem768.decapsulate(bad, e.ciphertext)), throwsArgumentError, reason: 'Dart: byte $at');
      }
      // ŝ and z are outside the check: the same answer from both, the rejection value or (z) the secret.
      for (final at in [0, 1151, 2368, 2399]) {
        final changed = Uint8List.fromList(dk)..[at] ^= 1;
        expect(
          inCore(() => MlKem768.decapsulate(changed, e.ciphertext)),
          inDart(() => MlKem768.decapsulate(changed, e.ciphertext)),
          reason: 'byte $at',
        );
      }
      // Wrong sizes are the Dart side's to refuse, before the core is asked.
      expect(() => inCore(() => MlKem768.keyPairFromSeed(Uint8List(63))), throwsArgumentError);
      expect(() => inCore(() => MlKem768.encapsulate(Uint8List(1183))), throwsArgumentError);
      expect(() => inCore(() => MlKem768.encapsulate(ek, message: Uint8List(31))), throwsArgumentError);
      expect(() => inCore(() => MlKem768.decapsulate(dk, Uint8List(1087))), throwsArgumentError);
      expect(() => inCore(() => MlKem768.decapsulate(Uint8List(2401), e.ciphertext)), throwsArgumentError);
      // And MlKemNative itself never hands the core a list of another size.
      expect(() => MlKemNative.keyPair(Uint8List(64), Uint8List(1184), Uint8List(2399)), throwsArgumentError);
      expect(() => MlKemNative.decapsulate(Uint8List(2400), Uint8List(1088), Uint8List(31)), throwsArgumentError);
    }, skip: skip);

    test('opened lazily in each isolate for itself: another isolate finds the core, and the switch is this isolate\'s', () async {
      final seed = NetCrypto.randomBytes(64);
      MlKem768.debugNative = false;
      addTearDown(() => MlKem768.debugNative = true);
      expect(MlKem768.usesNative, isFalse);
      final there = await Isolate.run(() => (MlKem768.usesNative, MlKem768.keyPairFromSeed(seed).encapsulationKey));
      expect(there.$1, isTrue, reason: 'a new isolate has its own switch, on, and opens the core for itself');
      expect(there.$2, MlKem768.keyPairFromSeed(seed).encapsulationKey);
    }, skip: skip);
  });

  group('forward secrecy with the core', () {
    Future<ForwardSecrecy> device() async {
      final fs = ForwardSecrecy(device: NetCrypto.hex(NetCrypto.randomBytes(16)), secrets: MemoryFsStore(), plain: MemoryFsStore())..wantsPq = true;
      await fs.load();
      return fs;
    }

    test('post-quantum sealed with the core opens with Dart, and the other way, for two devices at once', () async {
      ForwardSecrecy.offThread = false;
      addTearDown(() => ForwardSecrecy.offThread = true);
      final b1 = await device(), b2 = await device();
      final key = NetCrypto.randomBytes(32), from = NetCrypto.hex(NetCrypto.randomBytes(16)), to = NetCrypto.hex(NetCrypto.randomBytes(16));
      Uint8List seal(String words) =>
          ForwardSecrecy.seal(from: from, to: to, pairKey: key, clear: utf8.encode(words), targets: [b1.bundle!, b2.bundle!], pq: true);
      String? open(ForwardSecrecy fs, Uint8List sealed) {
        final o = fs.open(from: from, to: to, pairKey: key, payload: sealed);
        expect(o.result, FsResult.opened);
        return utf8.decode(o.clear!);
      }

      final byCore = inCore(() => seal('sealed in the core'));
      expect(byCore.sublist(0, 2), [0, ForwardSecrecy.pqScheme]);
      for (final fs in [b1, b2]) {
        expect(inDart(() => open(fs, byCore)), 'sealed in the core');
      }
      final byDart = inDart(() => seal('sealed in Dart'));
      for (final fs in [b1, b2]) {
        expect(inCore(() => open(fs, byDart)), 'sealed in Dart');
      }
    }, skip: skip);

    test('post-quantum sealed and opened on the worker isolate, which opens the core for itself', () async {
      ForwardSecrecy.offThread = true;
      addTearDown(ForwardSecrecy.stopWorker);
      final b = await device();
      final key = NetCrypto.randomBytes(32), from = NetCrypto.hex(NetCrypto.randomBytes(16)), to = NetCrypto.hex(NetCrypto.randomBytes(16));
      final sealed = await ForwardSecrecy.sealAway(from: from, to: to, pairKey: key, clear: utf8.encode('away'), targets: [b.bundle!], pq: true);
      expect(sealed.first, 0);
      final o = await b.openAway(from: from, to: to, pairKey: key, payload: sealed);
      expect(o.result, FsResult.opened);
      expect(utf8.decode(o.clear!), 'away');
    }, skip: skip);
  });

  test(
    'timings: key pair, encapsulation and decapsulation, the core against Dart',
    () {
      // Each warmed up first (the Dart one is JIT-compiled under `flutter test`), then timed over many rounds.
      String time(String what, void Function() work, {int rounds = 2000}) {
        for (var i = 0; i < rounds ~/ 4; i++) {
          work();
        }
        final watch = Stopwatch()..start();
        for (var i = 0; i < rounds; i++) {
          work();
        }
        return '$what ${(watch.elapsedMicroseconds / rounds).toStringAsFixed(1)} µs';
      }

      final seed = NetCrypto.randomBytes(64), m = NetCrypto.randomBytes(32);
      final pair = MlKem768.keyPairFromSeed(seed);
      final e = MlKem768.encapsulate(pair.encapsulationKey);
      for (final (name, run) in [('core', inCore<void>), ('Dart', inDart<void>)]) {
        final lines = <String>[];
        run(() {
          lines.add(time('key pair', () => MlKem768.keyPairFromSeed(seed)));
          // With m given, as a key pair is with its seed: the random bytes the app's own random makes either way are
          // timed apart.
          lines.add(time('encapsulate', () => MlKem768.encapsulate(pair.encapsulationKey, message: m)));
          lines.add(time('decapsulate', () => MlKem768.decapsulate(pair.decapsulationKey, e.ciphertext)));
        });
        // ignore: avoid_print
        print('ML-KEM-768, $name: ${lines.join(', ')}');
      }
      // ignore: avoid_print
      print('and the 32 random bytes of an encapsulation\'s m (NetCrypto.randomBytes): ${time('', () => NetCrypto.randomBytes(32)).trim()}');
    },
    skip: skip ?? (Platform.environment['GHOST_MLKEM_BENCH'] == '1' ? null : 'set GHOST_MLKEM_BENCH=1 to measure'),
  );
}
