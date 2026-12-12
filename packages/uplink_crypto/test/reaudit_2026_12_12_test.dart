import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:uplink_crypto/crypto.dart';
import 'package:uplink_crypto/forward_secrecy.dart';
import 'package:uplink_crypto/packet.dart';
import 'package:uplink_crypto/seen.dart';

/// What the second audit (2026-12-12) found of the first one's fixes, in this package: L7's rest, N2 and N3.
void main() {
  final from = 'aa' * 16, other = 'bb' * 16;
  final key = NetCrypto.randomBytes(32);

  group('a packet in parts is done with only once it opened (L7)', () {
    /// [piece] with its last byte changed: a forged piece for the same place.
    Uint8List forged(Uint8List piece, int by) => Uint8List.fromList(piece)..[piece.length - 1] ^= by;
    List<Uint8List> parts(int n) => Packet.split(Packet.wrap(from: from, sealed: true, payload: NetCrypto.seal(key, List.filled(n * 100 - 40, 7))), 100 + Packet.partHead)!;

    /// Whether the message arrives where the pieces come in [order], opened as the app opens them: each joining
    /// tried, and the joiner told when one opened.
    bool arrives(List<Uint8List> order, {PartJoiner? joiner}) {
      final j = joiner ?? PartJoiner();
      var times = 0;
      for (final p in order) {
        final part = Packet.parse(p)!;
        if (j.join(part).any((w) => w.sealed && !w.fs && NetCrypto.open(key, w.payload) != null)) {
          j.opened(part);
          times++;
        }
      }
      expect(times, lessThan(2), reason: 'a packet is handed over once');
      return times == 1;
    }

    test('one forged last piece, come before the real ones, loses nothing', () {
      final p = parts(3);
      expect(p.length, 3);
      expect(arrives([forged(p.last, 1), ...p]), isTrue);
    });

    test('nor a forged piece for any place, before or among the real ones', () {
      final p = parts(3);
      for (var place = 0; place < 3; place++) {
        expect(arrives([forged(p[place], 1), ...p]), isTrue, reason: 'forged $place first');
        expect(arrives([p[0], forged(p[place], 1), p[1], p[2]]), isTrue, reason: 'forged $place after the first');
        expect(arrives([...p.reversed.take(2), forged(p[place], 1), p[0]]), isTrue, reason: 'forged $place before the last to come');
      }
    });

    test('nor one forged for every place but the last, of six', () {
      final q = parts(6);
      expect(arrives([for (final x in q.take(q.length - 1)) forged(x, 1), ...q]), isTrue);
    });

    test('nor a copy of the last piece that says the packet is another kind', () {
      final p = parts(3);
      // The same bytes, said to be forward secret: the whole then opens as nothing, and the real piece is one more rival.
      final lying = Uint8List.fromList(p.last)..[0] ^= 4;
      expect(Packet.parse(lying)!.fs, isTrue);
      expect(arrives([p[0], p[1], lying, p.last]), isTrue);
      expect(arrives([lying, ...p]), isTrue);
    });

    test('the same piece come again makes nothing to try twice, and what opened is let go of', () {
      final p = parts(3), j = PartJoiner();
      expect(j.join(Packet.parse(p[0])!), isEmpty);
      expect(j.join(Packet.parse(p[0])!), isEmpty);
      expect(j.join(Packet.parse(p[1])!), isEmpty);
      final wholes = j.join(Packet.parse(p[2])!);
      expect(wholes, hasLength(1));
      // Not said to have opened: the same last piece again gives nothing more to try.
      expect(j.join(Packet.parse(p[2])!), isEmpty);
      j.opened(Packet.parse(p[2])!);
      // Let go of: its pieces start a packet afresh.
      expect(j.join(Packet.parse(p[2])!), isEmpty);
      expect(j.join(Packet.parse(p[0])!), isEmpty);
      expect(j.join(Packet.parse(p[1])!), hasLength(1));
    });

    test('no more joinings are handed back for one piece than ever, and what never opens goes after ten minutes', () {
      var now = DateTime.utc(2026, 12, 12);
      final j = PartJoiner(now: () => now), p = parts(3);
      var most = 0;
      for (final piece in [for (var i = 1; i < 9; i++) forged(p[0], i), for (var i = 1; i < 9; i++) forged(p[1], i), for (var i = 1; i < 9; i++) forged(p[2], i)]) {
        final n = j.join(Packet.parse(piece)!).length;
        if (n > most) most = n;
      }
      expect(most, PartJoiner.mostWholes);
      now = now.add(const Duration(minutes: 11));
      // Gone: the real pieces make the packet on their own.
      expect(arrives(p, joiner: j), isTrue);
    });

    test('add, for whoever opens nothing, is done with a packet as its last place fills', () {
      final p = parts(3), j = PartJoiner();
      expect(j.add(Packet.parse(p[0])!), isNull);
      expect(j.add(Packet.parse(p[1])!), isNull);
      expect(j.add(Packet.parse(p[2])!), isNotNull);
      expect(j.add(Packet.parse(p[2])!), isNull);
    });
  });

  group('the list of envelopes seen, and a clock that was wrong for one start (N2)', () {
    test('a start with the clock days back keeps the days since', () async {
      var t = DateTime.utc(2026, 12, 12, 12);
      final store = MemoryFsStore();
      Future<SeenEnvelopes> started() async {
        final s = SeenEnvelopes(store: store, now: () => t);
        await s.load();
        return s;
      }

      final first = await started();
      expect(first.take('bob:1', t.millisecondsSinceEpoch), Seen.fresh);
      await first.flush();
      final right = t;
      for (final back in const [2, 3, 30, 90, 20800]) {
        t = right.subtract(Duration(days: back));
        final wrong = await started();
        expect(wrong.had('bob:1'), isTrue, reason: 'known with the clock $back days back');
        wrong.take('bob:back$back', t.millisecondsSinceEpoch);
        await wrong.flush();
        t = right;
        final again = await started();
        expect(again.take('bob:1', t.millisecondsSinceEpoch), Seen.before, reason: 'and after it, with the clock right');
        // What was taken that day is under that day: kept while it is within the forty.
        expect(again.had('bob:back$back'), back <= 40);
      }
    });

    test('a day kept from ahead is dropped forty days after its own date, and the list is read once however often asked', () async {
      var t = DateTime.utc(2026, 12, 12, 12);
      final store = MemoryFsStore();
      final s = SeenEnvelopes(store: store, now: () => t);
      await Future.wait([s.load(), s.load()]);
      s.take('bob:2', t.millisecondsSinceEpoch);
      await s.flush();
      final right = t;
      t = right.subtract(const Duration(days: 5));
      final c = SeenEnvelopes(store: store, now: () => t);
      await c.load();
      expect(c.had('bob:2'), isTrue);
      await c.flush();
      t = right.add(const Duration(days: 41, hours: 1));
      final d = SeenEnvelopes(store: store, now: () => t);
      await d.load();
      expect(d.had('bob:2'), isFalse);
    });

    test('what this device sealed is noted whatever its date, once, and kept', () async {
      final t = DateTime.utc(2026, 12, 12, 12);
      final store = MemoryFsStore();
      final s = SeenEnvelopes(store: store, now: () => t);
      await s.load();
      expect(s.had('mine:bob:1'), isFalse);
      s.note('mine:bob:1');
      s.note('mine:bob:1');
      expect(s.had('mine:bob:1'), isTrue);
      await s.flush();
      final again = SeenEnvelopes(store: store, now: () => t);
      await again.load();
      expect(again.had('mine:bob:1'), isTrue);
      expect(again.dated(t.millisecondsSinceEpoch), isNull);
      expect(again.dated(t.subtract(const Duration(days: 32)).millisecondsSinceEpoch), Seen.tooOld);
      expect(again.dated(t.add(const Duration(days: 2)).millisecondsSinceEpoch), Seen.tooNew);
    });
  });

  group('what a device reads, said beside its prekey (N3)', () {
    final t = DateTime.utc(2026, 12, 12);
    ForwardSecrecy device(String d) => ForwardSecrecy(device: d, secrets: MemoryFsStore(), plain: MemoryFsStore(), now: () => t);

    test('an earlier offer of the same prekey, said again, does not turn the new seals off', () async {
      final a = device('11' * 16), b = device('22' * 16);
      await a.load();
      await b.load();
      final now = b.bundle!.toJson(), before = Map.of(now)..remove('v');
      a.heard(other, before);
      expect(a.readsNew(other), isFalse, reason: 'a build from before');
      a.heard(other, now);
      expect(a.readsNew(other), isTrue, reason: 'updated, its prekey kept');
      a.heard(other, before);
      expect(a.readsNew(other), isTrue, reason: 'its earlier word, sent again by whoever carried it');
    });

    test('a new prekey says afresh what its device reads', () async {
      var at = t;
      final a = device('11' * 16);
      final b = ForwardSecrecy(device: '22' * 16, secrets: MemoryFsStore(), plain: MemoryFsStore(), now: () => at);
      await a.load();
      await b.load();
      a.heard(other, b.bundle!.toJson());
      expect(a.readsNew(other), isTrue);
      at = at.add(const Duration(hours: 7));
      await b.refresh();
      final next = b.bundle!.toJson()..remove('v');
      a.heard(other, next);
      expect(a.readsNew(other), isFalse, reason: 'a device put back to a build from before, with a prekey of its own');
    });
  });
}
