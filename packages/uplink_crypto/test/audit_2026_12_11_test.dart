import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:uplink_crypto/crypto.dart';
import 'package:uplink_crypto/account_crypto.dart';
import 'package:uplink_crypto/forward_secrecy.dart';
import 'package:uplink_crypto/ml_kem.dart';
import 'package:uplink_crypto/packet.dart';
import 'package:uplink_crypto/seen.dart';

/// What the audit of 2026-12-11 found and had changed, held so it stays changed.
void main() {
  test('verifyOnce never answers yes for a signature or a key of the wrong length (L1)', () {
    final k = NetKeys.generate();
    for (var n = 0;; n++) {
      final msg = utf8.encode('grant admin to bob #$n');
      final sig = NetCrypto.sign(k, msg);
      final z = sig.indexOf(0);
      if (z <= 0 || z >= 63) continue;
      expect(NetCrypto.verifyOnce(k.public, msg, sig), isTrue);
      // The same remembered name, cut at the signature's zero byte: a shorter signature over a longer message.
      expect(NetCrypto.verifyOnce(k.public, [...sig.sublist(z + 1), 0, ...msg], sig.sublist(0, z)), isFalse);
      break;
    }
  });

  test('unhex takes hex digits only (L4)', () {
    expect(NetCrypto.unhex('0aFf'), [10, 255]);
    for (final s in ['-f', '+f', ' f', 'f ', '0x', 'zz']) {
      expect(() => NetCrypto.unhex(s), throwsFormatException, reason: s);
    }
  });

  test('a prekey that is no point on the curve is not taken (L2)', () async {
    final fs = ForwardSecrecy(device: 'bb' * 16, secrets: MemoryFsStore(), plain: MemoryFsStore());
    await fs.load();
    Uint8List? off;
    for (var i = 1; off == null; i++) {
      final c = Uint8List(33)
        ..[0] = 2
        ..[32] = i;
      if (!NetCrypto.isPoint(c)) off = c;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    expect(fs.heard('11' * 16, {'d': 'aa' * 16, 'p': '01020304', 'k': base64Encode(off), 'm': now}), isFalse);
    expect(fs.canSealTo('11' * 16), isFalse);
    expect(fs.heard('11' * 16, {'d': 'aa' * 16, 'p': '01020304', 'k': base64Encode(NetKeys.generate().public), 'm': now}), isTrue);
    await fs.flush();
  });

  test('wipe leaves nothing of the packets passed on', () async {
    final plain = MemoryFsStore();
    final fs = ForwardSecrecy(device: 'bb' * 16, secrets: MemoryFsStore(), plain: plain);
    await fs.load();
    fs.markPassed('abc');
    await fs.flush();
    await fs.wipe();
    expect(plain.kept[ForwardSecrecy.passedName], '');
  });

  test('Argon2 settings cheaper than an account is made with are not taken (L3)', () async {
    final weak = {'v': 1, 'k': 'argon2id', 'm': 8192, 't': 1, 'p': 1, 's': base64Encode(Uint8List(16))};
    expect(await PasswordKey.forKdf(weak, 'hunter2'), isNull);
    expect(await PasswordKey.forKdf({...weak, 'm': AccountCrypto.argonMemoryKiB}, 'hunter2'), isNull, reason: 'one pass');
    expect(await PasswordKey.forKdf({...weak, 't': AccountCrypto.argonPasses}, 'hunter2'), isNull, reason: '8 MiB');
  });

  test('the reduction mod q without a division is % for every value it can meet (L6)', () {
    for (var a = 0; a < 1 << 26; a++) {
      if (MlKem768.debugMod(a) != a % 3329) fail('$a');
    }
  });

  test('a forged part does not lose the packet: both are kept, and every joining handed back (L7)', () {
    final j = PartJoiner();
    final p = Packet.wrap(from: '11' * 16, sealed: true, payload: List.filled(300, 7));
    final parts = Packet.split(p, 133)!;
    expect(parts.length, greaterThan(2));
    final forged = Uint8List.fromList(parts[0])..[Packet.partHead] = 99;
    expect(j.join(Packet.parse(forged)!), isEmpty);
    expect(j.join(Packet.parse(parts[0])!), isEmpty);
    expect(j.join(Packet.parse(parts[0])!), isEmpty, reason: 'the same piece twice is one');
    var wholes = <Packet>[];
    for (final x in parts.skip(1)) {
      wholes = j.join(Packet.parse(x)!);
    }
    expect(wholes.length, 2);
    expect(wholes.where((w) => w.payload.every((b) => b == 7)).length, 1);
    // No more than mostRivals for a place, nor mostWholes in all.
    final k = PartJoiner();
    for (var n = 0; n < 10; n++) {
      for (var i = 0; i < parts.length - 1; i++) {
        k.join(Packet.parse(Uint8List.fromList(parts[i])..[Packet.partHead] = n)!);
      }
    }
    expect(k.join(Packet.parse(parts.last)!).length, PartJoiner.mostWholes);
  });

  group('a packet sealed for one direction (M1)', () {
    final a = NetKeys.generate(), b = NetKeys.generate();
    final key = NetCrypto.netKey(NetCrypto.conversationKey(a, b.public)!);
    final clear = utf8.encode('hello');

    test('the old seal opens at the end that made it: what a relay could hand back', () {
      expect(NetCrypto.open(key, NetCrypto.seal(key, clear)), clear);
    });

    test('only the other end opens it', () {
      final sealed = NetCrypto.sealFrom(key, clear, from: a.id, to: b.id);
      expect(NetCrypto.openFrom(key, sealed, from: a.id, to: b.id), clear);
      expect(NetCrypto.openFrom(key, sealed, from: b.id, to: a.id), isNull, reason: 'handed back to its sender as the other\'s');
      expect(NetCrypto.open(key, sealed), isNull, reason: 'nor as an old-sealed one');
      expect(NetCrypto.openFrom(key, NetCrypto.seal(key, clear), from: a.id, to: b.id), isNull);
      expect(() => NetCrypto.sealFrom(key, clear, from: a.id, to: a.id), throwsArgumentError);
    });

    test('its packet says so, whole and in parts, and a forward-secret packet\'s flag 8 is still passed on', () {
      final p = Packet.parse(Packet.wrap(from: a.id, sealed: true, directed: true, payload: List.filled(400, 1)))!;
      expect((p.sealed, p.fs, p.directed, p.passed), (true, false, true, false));
      final j = PartJoiner();
      Packet? whole;
      for (final x in Packet.split(Packet.wrap(from: a.id, sealed: true, directed: true, payload: List.filled(400, 1)), 133)!) {
        whole = j.add(Packet.parse(x)!);
      }
      expect(whole!.directed, isTrue);
      final f = Packet.parse(Packet.wrap(from: a.id, sealed: true, fs: true, passed: true, payload: [1]))!;
      expect((f.fs, f.passed, f.directed), (true, true, false));
      expect(Packet.parse(Packet.wrap(from: a.id, sealed: true, payload: [1]))!.directed, isFalse);
    });
  });

  group('post-quantum scheme 2, bound to both public keys (L5)', () {
    late ForwardSecrecy fs;
    final pair = Uint8List(32);
    setUp(() async {
      ForwardSecrecy.offThread = false;
      fs = ForwardSecrecy(device: 'bb' * 16, secrets: MemoryFsStore(), plain: MemoryFsStore());
      await fs.load();
    });
    tearDown(() => fs.flush());

    test('this build says it reads it, and a build from before says nothing', () {
      expect(fs.bundle!.toJson()['v'], ForwardSecrecy.reads);
      expect(FsBundle.fromJson(fs.bundle!.toJson())!.reads, ForwardSecrecy.reads);
      expect(FsBundle.fromJson(fs.bundle!.toJson()..remove('v'))!.reads, 0);
    });

    test('sealed and opened; scheme 1 still opens; neither opens as the other', () {
      final two = ForwardSecrecy.seal(from: '11' * 16, to: '22' * 16, pairKey: pair, clear: [1, 2, 3], targets: [fs.bundle!], pq: true, bound: true);
      expect(two[1], ForwardSecrecy.pqBoundScheme);
      final one = ForwardSecrecy.seal(from: '11' * 16, to: '22' * 16, pairKey: pair, clear: [4], targets: [fs.bundle!], pq: true);
      expect(one[1], ForwardSecrecy.pqScheme);
      expect(fs.wouldOpen(from: '11' * 16, to: '22' * 16, pairKey: pair, payload: two), isTrue);
      expect(fs.open(from: '11' * 16, to: '22' * 16, pairKey: pair, payload: two).clear, [1, 2, 3]);
      expect(fs.open(from: '11' * 16, to: '22' * 16, pairKey: pair, payload: one).clear, [4]);
      expect(fs.open(from: '11' * 16, to: '22' * 16, pairKey: pair, payload: Uint8List.fromList(two)..[1] = 1).result, FsResult.bad);
      expect(fs.open(from: '11' * 16, to: '22' * 16, pairKey: pair, payload: Uint8List.fromList(one)..[1] = 2).result, FsResult.bad);
    });

    test('readsNew: every device of theirs said so, and none of theirs is old', () async {
      final other = ForwardSecrecy(device: 'cc' * 16, secrets: MemoryFsStore(), plain: MemoryFsStore());
      await other.load();
      expect(fs.readsNew('11' * 16), isFalse, reason: 'nobody heard from');
      fs.heard('11' * 16, other.bundle!.toJson());
      expect(fs.readsNew('11' * 16), isTrue);
      final third = ForwardSecrecy(device: 'dd' * 16, secrets: MemoryFsStore(), plain: MemoryFsStore());
      await third.load();
      fs.heard('11' * 16, third.bundle!.toJson()..remove('v'));
      expect(fs.readsNew('11' * 16), isFalse, reason: 'one device from before');
      fs.heard('11' * 16, third.bundle!.toJson());
      expect(fs.readsNew('11' * 16), isTrue, reason: 'the same prekey said again by a newer build');
      fs.sawOld('11' * 16, device: 'ee' * 16);
      expect(fs.readsNew('11' * 16), isFalse);
      await other.flush();
      await third.flush();
    });
  });

  group('envelopes seen before, kept across restarts (M2)', () {
    var now = DateTime.utc(2026, 12, 11, 12);
    final store = MemoryFsStore();
    Future<SeenEnvelopes> open() async {
      final s = SeenEnvelopes(store: store, now: () => now);
      await s.load();
      return s;
    }

    test('new once, however many came since and across a restart; too old and too far ahead are not taken', () async {
      var s = await open();
      final at = now.millisecondsSinceEpoch;
      expect(s.take('a:1', at), Seen.fresh);
      expect(s.take('a:1', at), Seen.before);
      for (var i = 0; i < 20000; i++) {
        s.take('b:$i', at);
      }
      expect(s.take('a:1', at), Seen.before);
      await s.flush();
      s = await open();
      expect(s.take('a:1', at), Seen.before, reason: 'after a restart');
      expect(s.take('a:2', at - SeenEnvelopes.oldest.inMilliseconds - 1), Seen.tooOld);
      expect(s.take('a:3', at + SeenEnvelopes.ahead.inMilliseconds + 1), Seen.tooNew);
      expect(s.take('a:4', at - SeenEnvelopes.oldest.inMilliseconds + 1000), Seen.fresh, reason: 'what a relay held a month');
      await s.flush();
      // Thirty days on it is still remembered; by the time it is forgotten it is too old to be taken.
      now = now.add(const Duration(days: 30));
      s = await open();
      expect(s.take('a:1', at), Seen.before);
      await s.flush();
      expect(s.take('c:1', at - const Duration(days: 400).inMilliseconds, aged: false), Seen.fresh, reason: 'forward secret: its date is not held against it');
      expect(s.take('c:1', at - const Duration(days: 400).inMilliseconds, aged: false), Seen.before);
      now = now.add(const Duration(days: 11));
      s = await open();
      expect(s.had('a:1'), isFalse);
      expect(s.take('a:1', at), Seen.tooOld);
      await s.flush();
      expect(store.kept['${SeenEnvelopes.name}_${at ~/ 86400000}'], '');
      await s.wipe();
      expect(store.kept[SeenEnvelopes.name], '');
    });
  });
}
