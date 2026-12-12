import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/automod/automod.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/circles/claude.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/forward_secrecy.dart' show MemoryFsStore;
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/ml_kem.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/polls.dart';
import 'package:ghost_messaging/voice/space_seals.dart';
import 'package:ghost_messaging/voice/voice.dart';
import 'package:ghost_messaging/voice/web_roster.dart';

/// A circle's key changed when someone is put out (GMFB-26, lib/circles/circle_keys.dart, docs/FORWARD_SECRECY.md):
/// the keys on their own, then circles on a stand-in for the relay's rooms, with a listener that keeps hearing what is
/// said after a ban, as a changed app could.

class _Hub {
  final Map<String, List<_Route>> rooms = {};
}

class _Route implements VoiceRoute {
  _Route(this.hub, this.me);
  final _Hub hub;
  @override
  final String me;
  final _events = StreamController<RoomEvent>.broadcast();
  final _packets = StreamController<({String room, String from, Uint8List bytes})>.broadcast();
  final _looks = StreamController<({String room, List<String> members})>.broadcast();

  /// Everything this route heard, by room: what a listener that never leaves keeps.
  final Map<String, List<Uint8List>> heard = {};

  @override
  Future<List<String>> join(String room, String token) async {
    final r = hub.rooms[room] ??= [];
    final first = !r.any((o) => o.me == me);
    final others = {for (final o in r) if (o.me != me) o.me}.toList();
    if (!r.contains(this)) r.add(this);
    if (first) {
      for (final o in r) {
        if (o.me != me) scheduleMicrotask(() => o._events.add(RoomEvent(room, came: me)));
      }
    }
    return others;
  }

  @override
  void leave(String room) {
    final r = hub.rooms[room];
    if (r == null || !r.remove(this)) return;
    if (r.any((o) => o.me == me)) return;
    for (final o in r) {
      scheduleMicrotask(() => o._events.add(RoomEvent(room, went: me)));
    }
  }

  @override
  void send(String room, Uint8List bytes) {
    for (final o in [...?hub.rooms[room]]) {
      if (!identical(o, this)) {
        scheduleMicrotask(() {
          (o.heard[room] ??= []).add(bytes);
          o._packets.add((room: room, from: me, bytes: bytes));
        });
      }
    }
  }

  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => _events.stream;
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => _packets.stream;
  @override
  Stream<({String room, List<String> members})> get looks => _looks.stream;
}

class _NoMedia implements VoiceMedia {
  @override
  final ValueNotifier<Map<String, double>> levels = ValueNotifier(const {});
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  set muted(bool on) {}
  @override
  set deafened(bool on) {}
  @override
  Future<void> setVideo(bool on) async {}
  @override
  VoicePeer peer(String id, {required void Function(Map<String, dynamic> candidate) onCandidate}) => throw UnimplementedError();
  @override
  void setPeerVolume(String id, double volume) {}
  @override
  void setPeerMuted(String id, bool muted) {}
}

Future<void> _until(bool Function() ok, {int seconds = 5}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!ok() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Future<void> _settle([int ms = 60]) => Future<void>.delayed(Duration(milliseconds: ms));

Circle _copy(Circle c) => Circle.fromJson(jsonDecode(jsonEncode(c.toJson())))!;

/// Whether [bytes] opens for anyone holding only the seeds (what a banned member keeps): the circle's own key or a
/// space's, the old way, or under an epoch [keys] holds.
bool _opensWithSeedsOnly(Circle c, Uint8List bytes, {CircleKeys? keys}) {
  if (NetCrypto.open(c.key, bytes) != null) return true;
  for (final s in c.spaces) {
    if (NetCrypto.open(c.channelOf(s).key, bytes) != null) return true;
  }
  if (keys != null) {
    if (keys.open(c.seed, c.key, 'circle', bytes).clear != null) return true;
    for (final s in c.spaces) {
      if (keys.open(c.seed, c.channelOf(s).key, 'space', bytes).clear != null) return true;
    }
  }
  return false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  CircleKeys.enabled = true;
  CircleKeys.makes = true;
  CircleKeys.offThread = false;
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null));

  group('the keys', () {
    late NetKeys owner, maya, sam;
    late Circles mine;
    late Circle c;

    setUp(() async {
      owner = NetKeys.generate();
      maya = NetKeys.generate();
      sam = NetKeys.generate();
      mine = Circles.forTest(signer: KeysSigner(owner), route: _Route(_Hub(), owner.id));
      c = (await mine.make(name: 'Book club'))!;
    });
    tearDown(() => mine.clear());

    Future<CircleInbox> inboxOf(CircleKeys keys, NetKeys who) async => CircleKeys.inboxOf(c.seed, who.id, await keys.inboxSaid(c.seed, KeysSigner(who)))!;

    test('an inbox is only its identity\'s: another name, or a changed key, is refused', () async {
      final k = CircleKeys.fresh();
      final said = await k.inboxSaid(c.seed, KeysSigner(maya));
      expect(CircleKeys.inboxOf(c.seed, maya.id, said), isNotNull);
      expect(CircleKeys.inboxOf(c.seed, sam.id, said), isNull, reason: 'said as someone else');
      expect(CircleKeys.inboxOf('${c.seed.substring(1)}0', maya.id, said), isNull, reason: 'another circle');
      expect(CircleKeys.inboxOf(c.seed, maya.id, {...said, 'b': NetCrypto.hex(NetKeys.generate().public)}), isNull, reason: 'another inbox under her signature');
    });

    test('after a change the seed alone opens nothing, an older key opens nothing newer, and the old sealing still opens', () async {
      final ownerKeys = mine.keys!, mayaKeys = CircleKeys.fresh(), samKeys = CircleKeys.fresh();
      final said = (await ownerKeys.rotate(c, KeysSigner(owner), [await inboxOf(mayaKeys, maya)]))!;
      expect(said.single['t'], 'rk');
      expect(mayaKeys.take(c, maya.id, said.single), isTrue);
      expect(samKeys.take(c, sam.id, said.single), isFalse, reason: 'no box for Sam');
      expect(mayaKeys.current(c.seed)!.epoch, 1);
      expect(samKeys.lacking(c.seed), isTrue, reason: 'he knows a newer key exists, and has none');

      final one = ownerKeys.seal(c.seed, c.key, 'circle', utf8.encode('said in epoch 1'))!;
      expect(utf8.decode(mayaKeys.open(c.seed, c.key, 'circle', one).clear!), 'said in epoch 1');
      expect(_opensWithSeedsOnly(c, one, keys: samKeys), isFalse);
      expect(samKeys.open(c.seed, c.key, 'circle', one).unknown, isTrue);
      expect(mayaKeys.open(c.seed, c.key, 'space', one).clear, isNull, reason: 'a room\'s and a space\'s keys are apart');

      // Changed again without her: what she holds opens nothing of epoch 2, and all of epoch 1 still.
      await ownerKeys.rotate(c, KeysSigner(owner), const []);
      final two = ownerKeys.seal(c.seed, c.key, 'circle', utf8.encode('said in epoch 2'))!;
      expect(mayaKeys.open(c.seed, c.key, 'circle', two).clear, isNull);
      expect(mayaKeys.open(c.seed, c.key, 'circle', two).unknown, isTrue);
      expect(mayaKeys.open(c.seed, c.key, 'circle', one).clear, isNotNull);
      expect(ownerKeys.open(c.seed, c.key, 'circle', one).clear, isNotNull, reason: 'the owner keeps every epoch it held');

      // What a build from before says, the old way, opens for everyone.
      final old = NetCrypto.seal(c.key, utf8.encode('from an old build'));
      for (final k in [ownerKeys, mayaKeys, samKeys]) {
        expect(k.open(c.seed, c.key, 'circle', old).clear, isNotNull);
      }
      // Changed by a byte: nothing.
      expect(mayaKeys.open(c.seed, c.key, 'circle', Uint8List.fromList(one)..[30] ^= 1).clear, isNull);
    });

    test('only the owner or an admin can change the key, and nobody can hand out a key of their own making', () async {
      final mayaKeys = CircleKeys.fresh(), samKeys = CircleKeys.fresh();
      final mayaInbox = await inboxOf(mayaKeys, maya);
      expect(await samKeys.rotate(c, KeysSigner(sam), [mayaInbox]), isNull, reason: 'Sam may not change the circle');

      // A header Sam signs himself is not believed even where it is put together by hand.
      final key = NetCrypto.randomBytes(32);
      final forged = CircleEpoch(seed: c.seed, epoch: 5, commit: CircleKeys.commitOf(c.seed, 5, key), by: sam.id, byKey: NetCrypto.hex(sam.public), at: 1, sig: '');
      final signedBySam = forged.withSig(NetCrypto.hex(NetCrypto.sign(sam, forged.signed)));
      expect(mayaKeys.take(c, maya.id, {'t': 'kb', 'h': signedBySam.toJson(), 'x': []}), isFalse);
      expect(mayaKeys.newest(c.seed), isNull);

      // The owner's real header, with a box Sam made for Maya holding a key of his: refused, it is not the key the
      // owner committed to.
      final real = (await mine.keys!.rotate(c, KeysSigner(owner), const []))!.single;
      final h = CircleEpoch.fromJson(real['h'])!;
      final once = NetKeys.generate();
      final shared = NetCrypto.agree(once, mayaInbox.key)!;
      final k = NetCrypto.hkdf(salt: c.key, ikm: shared, info: utf8.encode('ghost-circle box v1|${c.seed}|${h.epoch}|${h.commit}|${maya.id}|${mayaInbox.device}'));
      final box = {'i': maya.id, 'd': mayaInbox.device, 'o': NetCrypto.hex(once.public), 's': base64Encode(NetCrypto.seal(k, NetCrypto.randomBytes(32)))};
      expect(mayaKeys.take(c, maya.id, {'t': 'kb', 'h': real['h'], 'x': [box]}), isFalse);
      expect(mayaKeys.current(c.seed), isNull);
      // The real key, handed on by anyone who holds it: taken.
      final handed = mine.keys!.handOn(c, mayaInbox)!;
      expect(mayaKeys.take(c, maya.id, handed), isTrue);
      expect(mayaKeys.current(c.seed)!.epoch, h.epoch);
    });

    test('kept across a start, in the secret store; forgotten with the circle', () async {
      final store = MemoryFsStore();
      final k = CircleKeys(secrets: store);
      await k.load();
      final inbox = NetCrypto.hex(k.inboxKey);
      final said = (await mine.keys!.rotate(c, KeysSigner(owner), [await inboxOf(k, maya)]))!;
      expect(k.take(c, maya.id, said.single), isTrue);
      await k.flushed();
      final again = CircleKeys(secrets: store);
      await again.load();
      expect(NetCrypto.hex(again.inboxKey), inbox);
      expect(again.device, k.device);
      expect(again.current(c.seed)!.epoch, 1);
      final sealed = mine.keys!.seal(c.seed, c.key, 'space', [1, 2, 3])!;
      expect(again.open(c.seed, c.key, 'space', sealed).clear, [1, 2, 3]);
      await again.forget(c.seed);
      await again.flushed();
      final third = CircleKeys(secrets: store);
      await third.load();
      expect(third.current(c.seed), isNull);
    });

    test('knowing of a newer key than it holds, a device seals nothing at all, not under the older key', () async {
      final mayaKeys = CircleKeys.fresh();
      final first = (await mine.keys!.rotate(c, KeysSigner(owner), [await inboxOf(mayaKeys, maya)]))!.single;
      expect(mayaKeys.take(c, maya.id, first), isTrue);
      final second = (await mine.keys!.rotate(c, KeysSigner(owner), const []))!.single;
      mayaKeys.take(c, maya.id, second);
      expect(mayaKeys.lacking(c.seed), isTrue);
      expect(mayaKeys.seal(c.seed, c.key, 'space', [1]), isNull, reason: 'epoch 1, which someone put out at epoch 2 holds, is not used');
    });

    test('an asker away through several changes is handed every key after its own, oldest first', () async {
      final ownerKeys = mine.keys!, mayaKeys = CircleKeys.fresh();
      final inbox = await inboxOf(mayaKeys, maya);
      await ownerKeys.rotate(c, KeysSigner(owner), const []);
      final one = ownerKeys.seal(c.seed, c.key, 'space', utf8.encode('epoch one'))!;
      await ownerKeys.rotate(c, KeysSigner(owner), const []);
      final two = ownerKeys.seal(c.seed, c.key, 'space', utf8.encode('epoch two'))!;
      final handed = ownerKeys.handOnSince(c, inbox, 0);
      expect(handed.map((m) => (m['h'] as Map)['e']), [1, 2]);
      for (final m in handed) {
        mayaKeys.take(c, maya.id, m);
      }
      expect(utf8.decode(mayaKeys.open(c.seed, c.key, 'space', one).clear!), 'epoch one');
      expect(utf8.decode(mayaKeys.open(c.seed, c.key, 'space', two).clear!), 'epoch two');
      expect(ownerKeys.handOnSince(c, inbox, 1).map((m) => (m['h'] as Map)['e']), [2]);
    });

    test('a header taken stays believed when its signer stops being an admin; a new one from them is refused', () async {
      final admin = NetKeys.generate();
      expect(await mine.grantAdmin(mine.bySeed(c.seed)!, admin.id), isTrue);
      final adminKeys = CircleKeys.fresh(), mayaKeys = CircleKeys.fresh(), laterKeys = CircleKeys.fresh();
      final said = (await adminKeys.rotate(mine.bySeed(c.seed)!, KeysSigner(admin), [await inboxOf(mayaKeys, maya)]))!.single;
      expect(mayaKeys.take(mine.bySeed(c.seed)!, maya.id, said), isTrue);
      expect(CircleEpoch.fromJson(said['h'])!.gv, mine.bySeed(c.seed)!.manifest.grantsVersion, reason: 'the admin list it was made under is signed in');
      mine.keys!.take(mine.bySeed(c.seed)!, owner.id, said);
      // The admin is made not one: Maya keeps sealing under epoch 1, never falling back to the seed's key.
      expect(await mine.grantAdmin(mine.bySeed(c.seed)!, admin.id, on: false), isTrue);
      expect(mayaKeys.current(c.seed)?.epoch, 1);
      final sealed = mayaKeys.seal(c.seed, c.key, 'space', [1])!;
      expect(NetCrypto.open(c.key, sealed), isNull);
      // Someone who hadn't taken it refuses it now; and the owner made a new key, since the newest was theirs.
      expect(laterKeys.take(mine.bySeed(c.seed)!, maya.id, said), isFalse);
      expect(mine.keys!.newest(c.seed)?.by, owner.id, reason: 'the owner changed the key when the admin who made the newest stopped being one');
    });

    test('a header far ahead is known (so nothing is sealed until its key comes); one at the edge of the counter can\'t be read', () async {
      final mayaKeys = CircleKeys.fresh();
      final key = NetCrypto.randomBytes(32);
      CircleEpoch at(int e) {
        final u = CircleEpoch(seed: c.seed, epoch: e, commit: CircleKeys.commitOf(c.seed, e, key), by: owner.id, byKey: NetCrypto.hex(owner.public), at: 1, sig: '');
        return u.withSig(NetCrypto.hex(NetCrypto.sign(owner, u.signed)));
      }
      mayaKeys.take(mine.bySeed(c.seed)!, maya.id, {'h': at(12).toJson(), 'x': []});
      expect(mayaKeys.newest(c.seed)?.epoch, 12);
      expect(mayaKeys.lacking(c.seed), isTrue);
      expect(mayaKeys.seal(c.seed, c.key, 'space', [1]), isNull, reason: 'knowing epochs and holding none, never the seed\'s key');
      expect(CircleEpoch.fromJson(at(0xffffffff).toJson()), isNull);
    });

    test('two headers for one epoch: only the device that made the losing one changes it again, and once', () async {
      final admin = NetKeys.generate();
      expect(await mine.grantAdmin(mine.bySeed(c.seed)!, admin.id), isTrue);
      final adminKeys = CircleKeys.fresh(), ownersMac = CircleKeys.fresh();
      final a = (await mine.keys!.rotate(mine.bySeed(c.seed)!, KeysSigner(owner), const []))!.single;
      final b = (await adminKeys.rotate(mine.bySeed(c.seed)!, KeysSigner(admin), const []))!.single;
      for (final k in [mine.keys!, adminKeys, ownersMac]) {
        k.take(mine.bySeed(c.seed)!, owner.id, a);
        k.take(mine.bySeed(c.seed)!, admin.id, b);
        expect(k.split(c.seed), isTrue);
      }
      final ca = CircleEpoch.fromJson(a['h'])!.commit, cb = CircleEpoch.fromJson(b['h'])!.commit;
      final ownerLost = ca.compareTo(cb) > 0;
      expect(mine.keys!.shouldChangeAgain(c.seed), ownerLost);
      expect(adminKeys.shouldChangeAgain(c.seed), !ownerLost);
      expect(ownersMac.shouldChangeAgain(c.seed), isFalse, reason: 'the owner\'s other device didn\'t make it');
      final loser = ownerLost ? mine.keys! : adminKeys;
      loser.changingAgain(c.seed);
      expect(loser.shouldChangeAgain(c.seed), isFalse, reason: 'once per epoch');
    });

    test('kept inboxes: once a day; signing out forgets every key and makes a new inbox', () async {
      final k = CircleKeys.fresh();
      expect(k.keepInboxNow(c.seed), isTrue);
      k.keptInbox(c.seed);
      expect(k.keepInboxNow(c.seed), isFalse);
      await mine.keys!.rotate(c, KeysSigner(owner), const []);
      final inbox = NetCrypto.hex(mine.keys!.inboxKey);
      await mine.keys!.wipe();
      expect(mine.keys!.current(c.seed), isNull);
      expect(NetCrypto.hex(mine.keys!.inboxKey), isNot(inbox));
    });

    // B4 (Matt, 2026-12-05, of "Keys heal after a device is broken into": "Yes, B4 next").
    test('an inbox is made anew each week: a copy of the device taken before gets no key made after, and a box sealed to the one before still opens for 38 days', () async {
      var now = DateTime.utc(2026, 12, 5).millisecondsSinceEpoch;
      const day = 24 * 3600 * 1000;
      final store = MemoryFsStore();
      final k = CircleKeys(secrets: store)..clock = () => now;
      await k.load();
      await k.flushed();
      // Someone copies the device: its secrets as they are now.
      final copied = MemoryFsStore();
      await copied.write(CircleKeys.secretsName, (await store.read(CircleKeys.secretsName))!);
      final thief = CircleKeys(secrets: copied)..clock = () => now;
      await thief.load();
      final before = await inboxOf(k, maya);
      var renewed = 0;
      k.renewed.listen((_) => renewed++);
      now += 6 * day;
      expect(k.renewInbox(), isFalse, reason: 'six days old');
      now += day;
      expect(k.renewInbox(), isTrue, reason: 'a week old');
      await _settle(5);
      expect(renewed, 1);
      expect(NetCrypto.hex(k.inboxKey), isNot(NetCrypto.hex(before.key)));
      expect(k.oldInboxes, 1);
      expect(k.renewInbox(), isFalse, reason: 'just made');
      // An admin who hadn't heard of the new one yet: the box to the one before still opens here (and for the copy).
      final late = (await mine.keys!.rotate(c, KeysSigner(owner), [before]))!.single;
      expect(k.take(c, maya.id, late), isTrue);
      // Keys made once the new one is heard are boxed to it: the copy holds the one before only.
      final next = (await mine.keys!.rotate(c, KeysSigner(owner), [await inboxOf(k, maya)]))!.single;
      expect(thief.take(c, maya.id, next), isFalse, reason: 'the copy opens nothing boxed to the new inbox');
      expect(k.take(c, maya.id, next), isTrue);
      expect(k.current(c.seed)!.epoch, 2);
      // Kept across a start, the one before with it.
      await k.flushed();
      final again = CircleKeys(secrets: store)..clock = () => now;
      await again.load();
      expect(NetCrypto.hex(again.inboxKey), NetCrypto.hex(k.inboxKey));
      expect(again.inboxMade, k.inboxMade);
      expect(again.oldInboxes, 1);
      // 38 days after it was put away (and a new one made in each week between), the one before is let go.
      for (var w = 0; w < 6; w++) {
        now += 7 * day;
        expect(again.renewInbox(), isTrue);
      }
      expect(again.oldInboxes, 6, reason: '42 days on: the first put away is gone');
      final tooLate = (await mine.keys!.rotate(c, KeysSigner(owner), [before]))!.single;
      expect(again.take(c, maya.id, tooLate), isFalse);
    });

    test('a new inbox is to be kept by the relay at once, whenever the last was; one kept by a build from before is counted from now', () async {
      var now = DateTime.utc(2026, 12, 5).millisecondsSinceEpoch;
      final k = CircleKeys(secrets: MemoryFsStore())..clock = () => now;
      await k.load();
      k.keptInbox(c.seed);
      expect(k.keepInboxNow(c.seed), isFalse);
      now += 7 * 24 * 3600 * 1000;
      k.keptInbox(c.seed);
      now += 60000;
      expect(k.renewInbox(), isTrue);
      expect(k.keepInboxNow(c.seed), isTrue, reason: 'kept today, but before the new one');
      // A build from before kept no time with its inbox: it isn't made anew the day the device updates.
      final old = MemoryFsStore();
      await old.write(CircleKeys.secretsName, jsonEncode({'d': 'a' * 32, 'i': NetCrypto.hex(NetKeys.generate().scalar), 'c': {}}));
      final updated = CircleKeys(secrets: old)..clock = () => now;
      await updated.load();
      expect(updated.inboxMade, now);
      expect(updated.renewInbox(), isFalse);
    });

    test('many members: the boxes go in several messages, each with the header', () async {
      final inboxes = [for (var i = 0; i < CircleKeys.boxesPerMessage + 5; i++) CircleInbox(id: NetCrypto.hex(NetCrypto.randomBytes(16)), device: NetCrypto.hex(NetCrypto.randomBytes(16)), key: NetKeys.generate().public)];
      final said = (await mine.keys!.rotate(c, KeysSigner(owner), inboxes))!;
      expect(said.map((m) => m['t']), ['rk', 'kb']);
      expect([for (final m in said) (m['x'] as List).length], [CircleKeys.boxesPerMessage, 5]);
      expect(utf8.encode(jsonEncode(said.first)).length, lessThan(64 * 1024));
    });

    test('a new key for 1,000 member devices on P-256 alone (builds from before): 5 messages under 64 KB, about 240 bytes a box; large circles less often', () async {
      final inboxes = [for (var i = 0; i < 1000; i++) CircleInbox(id: NetCrypto.hex(NetCrypto.randomBytes(16)), device: NetCrypto.hex(NetCrypto.randomBytes(16)), key: NetKeys.generate().public)];
      final said = (await mine.keys!.rotate(c, KeysSigner(owner), inboxes))!;
      expect(said, hasLength(5));
      final sizes = [for (final m in said) utf8.encode(jsonEncode(m)).length];
      expect(sizes.every((n) => n < 64 * 1024), isTrue, reason: '$sizes');
      final total = sizes.fold(0, (a, b) => a + b);
      expect(total, lessThan(1000 * 260), reason: 'about 240 bytes a box: $total in all');
      expect(total, greaterThan(1000 * 150));
      expect(CircleKeys.renewEveryFor(1000), const Duration(days: 7));
      expect(CircleKeys.renewEveryFor(1001), const Duration(days: 14));
      expect(CircleKeys.renewEveryFor(10000), const Duration(days: 14));
      expect(CircleKeys.renewEveryFor(10001), const Duration(days: 30));
    });

    // Post-quantum for circles (Matt, 2026-12-06: "enable post quantum encryption on circles and spaces";
    // docs/POST_QUANTUM.md, "Circles").
    group('post-quantum', () {
      tearDown(() => CircleKeys.postQuantum = true);

      test('an inbox says its ML-KEM key, signed with it; a key handed to it is sealed with both secrets and opens', () async {
        expect(CircleKeys.postQuantum, isTrue, reason: 'on as it ships');
        final mayaKeys = CircleKeys.fresh();
        final said = await mayaKeys.inboxSaid(c.seed, KeysSigner(maya));
        expect(said['q'], isA<String>());
        final inbox = CircleKeys.inboxOf(c.seed, maya.id, said)!;
        expect(inbox.kem, hasLength(MlKem768.encapsulationKeyBytes));
        final rk = (await mine.keys!.rotate(c, KeysSigner(owner), [inbox]))!.single;
        final box = (rk['x'] as List).single as Map;
        expect(base64Decode(box['c'] as String), hasLength(MlKem768.ciphertextBytes));
        expect(mayaKeys.take(c, maya.id, rk), isTrue);
        final sealed = mine.keys!.seal(c.seed, c.key, 'space', utf8.encode('under a key handed post-quantum'))!;
        expect(utf8.decode(mayaKeys.open(c.seed, c.key, 'space', sealed).clear!), 'under a key handed post-quantum');
      });

      test('the box opens only whole: without its ciphertext, or with another, it is no key; nor is it taken on P-256 alone', () async {
        final mayaKeys = CircleKeys.fresh();
        final rk = (await mine.keys!.rotate(c, KeysSigner(owner), [await inboxOf(mayaKeys, maya)]))!.single;
        final box = Map<String, Object?>.from((rk['x'] as List).single as Map);
        Map<String, Object?> withBox(Map<String, Object?> b) => {...rk, 'x': [b]};
        expect(mayaKeys.take(c, maya.id, withBox({...box}..remove('c'))), isFalse, reason: 'P-256 alone opens nothing');
        final other = MlKem768.encapsulate(MlKem768.generate().keys.encapsulationKey).ciphertext;
        expect(mayaKeys.take(c, maya.id, withBox({...box, 'c': base64Encode(other)})), isFalse, reason: 'another ciphertext');
        expect(mayaKeys.take(c, maya.id, withBox({...box, 'c': 'not base64!'})), isFalse);
        expect(mayaKeys.take(c, maya.id, withBox(box)), isTrue);
      });

      test('an ML-KEM key said under someone else\'s signature, or changed, is not used: the inbox is boxed on P-256', () async {
        final mayaKeys = CircleKeys.fresh(), samKeys = CircleKeys.fresh();
        final hers = await mayaKeys.inboxSaid(c.seed, KeysSigner(maya));
        final his = await samKeys.inboxSaid(c.seed, KeysSigner(sam));
        expect(CircleKeys.inboxOf(c.seed, maya.id, {...hers, 'q': his['q']})!.kem, isNull, reason: 'Sam\'s key beside her inbox');
        expect(CircleKeys.inboxOf(c.seed, maya.id, {...hers, 'sq': his['sq']})!.kem, isNull);
        final bad = base64Decode(hers['q'] as String)..[0] ^= 1;
        expect(CircleKeys.inboxOf(c.seed, maya.id, {...hers, 'q': base64Encode(bad)})!.kem, isNull);
        final unfit = Uint8List(MlKem768.encapsulationKeyBytes)..fillRange(0, 3, 0xff);
        expect(CircleKeys.kemFits(unfit), isFalse, reason: 'a number past q');
      });

      test('a mixed circle: an inbox from a build from before (no ML-KEM key) gets a P-256 box in the same change, and both read', () async {
        final mayaKeys = CircleKeys.fresh(), oldSam = CircleKeys.fresh();
        final samSaid = await oldSam.inboxSaid(c.seed, KeysSigner(sam))
          ..remove('q')
          ..remove('sq');
        final rk = (await mine.keys!.rotate(c, KeysSigner(owner), [await inboxOf(mayaKeys, maya), CircleKeys.inboxOf(c.seed, sam.id, samSaid)!]))!.single;
        final boxes = {for (final b in rk['x'] as List) (b as Map)['i']: b};
        expect(boxes[maya.id]!.containsKey('c'), isTrue);
        expect(boxes[sam.id]!.containsKey('c'), isFalse, reason: 'P-256 alone, as a build from before opens it');
        expect(mayaKeys.take(c, maya.id, rk), isTrue);
        expect(oldSam.take(c, sam.id, rk), isTrue);
        // A device set to Standard says no ML-KEM key, and is boxed the same way.
        CircleKeys.postQuantum = false;
        expect((await oldSam.inboxSaid(c.seed, KeysSigner(sam))).containsKey('q'), isFalse);
      });

      test('a copy of the device without its ML-KEM secret (a build from before took it) opens no box sealed post-quantum', () async {
        final store = MemoryFsStore();
        final k = CircleKeys(secrets: store);
        await k.load();
        await k.flushed();
        final kept = jsonDecode((await store.read(CircleKeys.secretsName))!) as Map;
        expect(kept['iq'], isA<String>(), reason: 'kept in the secret store with the inbox');
        // The thief holds the inbox's P-256 key only.
        final copied = MemoryFsStore();
        await copied.write(CircleKeys.secretsName, jsonEncode({...kept}..remove('iq')));
        final thief = CircleKeys(secrets: copied);
        await thief.load();
        expect(NetCrypto.hex(thief.inboxKey), NetCrypto.hex(k.inboxKey));
        final rk = (await mine.keys!.rotate(c, KeysSigner(owner), [await inboxOf(k, maya)]))!.single;
        expect(thief.take(c, maya.id, rk), isFalse);
        expect(k.take(c, maya.id, rk), isTrue);
      });

      test('kept from a build from before: the inbox gets an ML-KEM key at once; renewed, the old one is kept with it 38 days', () async {
        var now = DateTime.utc(2026, 12, 6).millisecondsSinceEpoch;
        const day = 24 * 3600 * 1000;
        final store = MemoryFsStore();
        await store.write(CircleKeys.secretsName, jsonEncode({'d': 'a' * 32, 'i': NetCrypto.hex(NetKeys.generate().scalar), 'im': now, 'c': {}}));
        final k = CircleKeys(secrets: store)..clock = () => now;
        await k.load();
        await k.flushed();
        expect((jsonDecode((await store.read(CircleKeys.secretsName))!) as Map)['iq'], isA<String>());
        final before = await inboxOf(k, maya);
        expect(before.kem, isNotNull);
        now += 7 * day;
        expect(k.renewInbox(), isTrue);
        final after = await inboxOf(k, maya);
        expect(NetCrypto.hex(after.kem!), isNot(NetCrypto.hex(before.kem!)), reason: 'a new ML-KEM key with the new inbox');
        // Kept across a start: a box sealed to the one before still opens.
        await k.flushed();
        final again = CircleKeys(secrets: store)..clock = () => now;
        await again.load();
        expect(again.take(c, maya.id, (await mine.keys!.rotate(c, KeysSigner(owner), [before]))!.single), isTrue);
        expect(again.take(c, maya.id, (await mine.keys!.rotate(c, KeysSigner(owner), [after]))!.single), isTrue);
      });

      test('the cost: 1,000 member devices post-quantum are about 1,700 bytes a box in messages under 64 KB; past 2,000, P-256 alone', () async {
        CircleInbox inbox() => CircleInbox(
              id: NetCrypto.hex(NetCrypto.randomBytes(16)),
              device: NetCrypto.hex(NetCrypto.randomBytes(16)),
              key: NetKeys.generate().public,
              kem: MlKem768.generate().keys.encapsulationKey,
            );
        final said = (await mine.keys!.rotate(c, KeysSigner(owner), [for (var i = 0; i < 1000; i++) inbox()]))!;
        final sizes = [for (final m in said) utf8.encode(jsonEncode(m)).length];
        expect(sizes.every((n) => n < 64 * 1024), isTrue, reason: '$sizes');
        final total = sizes.fold(0, (a, b) => a + b);
        expect(total, inInclusiveRange(1000 * 1600, 1000 * 1800), reason: 'about 1,700 bytes a box: $total in all');
        expect(said.length, inInclusiveRange(30, 40), reason: '${said.length} messages');
        expect(said.first['t'], 'rk');
        expect(said.skip(1).every((m) => m['t'] == 'kb'), isTrue);
        expect([for (final m in said) ...(m['x'] as List)], hasLength(1000));
        // Past [pqBoxesMost], none is post-quantum: the relay's room couldn't keep them.
        final one = MlKem768.generate().keys.encapsulationKey;
        final many = [for (var i = 0; i <= CircleKeys.pqBoxesMost; i++) CircleInbox(id: NetCrypto.hex(NetCrypto.randomBytes(16)), device: NetCrypto.hex(NetCrypto.randomBytes(16)), key: NetKeys.generate().public, kem: one)];
        final big = (await mine.keys!.rotate(c, KeysSigner(owner), many))!;
        expect([for (final m in big) ...(m['x'] as List)].any((b) => (b as Map).containsKey('c')), isFalse);
      });
    });

    test('only talk since the newest key was made counts, and it is kept across a start', () async {
      expect(CircleKeys.renews, isTrue, reason: 'on as it ships');
      var now = DateTime.now().millisecondsSinceEpoch;
      final store = MemoryFsStore();
      final k = CircleKeys(secrets: store)..clock = () => now;
      await k.load();
      expect(k.renewDue(c.seed, devices: 3), isFalse, reason: 'nothing said');
      k.noteSaid(c.seed);
      expect(k.renewDue(c.seed, devices: 3), isTrue, reason: 'said, and no key yet');
      now += 60000;
      mine.keys!.clock = () => now;
      final said = (await mine.keys!.rotate(c, KeysSigner(owner), [await inboxOf(k, maya)]))!;
      expect(k.take(c, maya.id, said.single), isTrue);
      now += const Duration(days: 8).inMilliseconds;
      expect(k.renewDue(c.seed, devices: 3), isFalse, reason: 'nothing said since it was made');
      k.noteSaid(c.seed);
      expect(k.renewDue(c.seed, devices: 3), isTrue);
      expect(k.renewDue(c.seed, devices: 3000), isFalse, reason: 'a large circle: every two weeks');
      await k.flushed();
      final again = CircleKeys(secrets: store)..clock = () => now;
      await again.load();
      expect(again.renewDue(c.seed, devices: 3), isTrue, reason: 'kept');
    });

    test('a manifest naming a key it hasn\'t heard the header of: known, nothing sealed under the seed, kept', () async {
      final store = MemoryFsStore();
      final k = CircleKeys(secrets: store);
      await k.load();
      expect(k.lacking(c.seed), isFalse);
      expect(k.hint(c.seed, 2), isTrue);
      expect(k.hint(c.seed, 2), isFalse, reason: 'known already');
      expect(k.hint(c.seed, 1), isFalse, reason: 'never lowered');
      expect(k.known(c.seed), 2);
      expect(k.lacking(c.seed), isTrue);
      expect(k.seal(c.seed, c.key, 'space', [1]), isNull);
      await k.flushed();
      final again = CircleKeys(secrets: store);
      await again.load();
      expect(again.known(c.seed), 2, reason: 'kept across a start');
      expect(again.lacking(c.seed), isTrue);
      // A key made on a device that knows only the hint goes past it.
      final ownerKeys = mine.keys!..hint(c.seed, 2);
      final said = (await ownerKeys.rotate(c, KeysSigner(owner), const []))!;
      expect(CircleEpoch.fromJson(said.single['h'])!.epoch, 3);
    });

    test('past the moments after a change, what is under the seed\'s key or an older one is stale; a restart has no grace', () async {
      final store = MemoryFsStore();
      final mayaKeys = CircleKeys(secrets: store);
      await mayaKeys.load();
      var now = 1000000;
      mayaKeys.clock = () => now;
      final old = NetCrypto.seal(c.key, utf8.encode('the old way'));
      expect(mayaKeys.open(c.seed, c.key, 'space', old).stale, isFalse, reason: 'no epoch known: as before');

      final ownerKeys = mine.keys!;
      expect(mayaKeys.take(c, maya.id, (await ownerKeys.rotate(c, KeysSigner(owner), [await inboxOf(mayaKeys, maya)]))!.single), isTrue);
      final one = ownerKeys.seal(c.seed, c.key, 'space', [1])!;
      expect(mayaKeys.open(c.seed, c.key, 'space', one).stale, isFalse);
      expect(mayaKeys.open(c.seed, c.key, 'space', old).stale, isFalse, reason: 'within the grace after she learned of it');
      now += CircleKeys.graceAfterChange.inMilliseconds + 1;
      final o = mayaKeys.open(c.seed, c.key, 'space', old);
      expect(o.clear, isNotNull, reason: 'it opens; the caller drops it');
      expect(o.stale, isTrue);
      expect(mayaKeys.open(c.seed, c.key, 'space', one).stale, isFalse, reason: 'the newest key is never stale');

      // Changed again: epoch 1 is stale after its own grace, epoch 2 not.
      expect(mayaKeys.take(c, maya.id, (await ownerKeys.rotate(c, KeysSigner(owner), [await inboxOf(mayaKeys, maya)]))!.single), isTrue);
      expect(mayaKeys.open(c.seed, c.key, 'space', one).stale, isFalse);
      now += CircleKeys.graceAfterChange.inMilliseconds + 1;
      expect(mayaKeys.open(c.seed, c.key, 'space', one).stale, isTrue);
      expect(mayaKeys.open(c.seed, c.key, 'space', ownerKeys.seal(c.seed, c.key, 'space', [2])!).stale, isFalse);

      // Started again just after a change: no grace, as nothing says when it learned of it.
      await mayaKeys.flushed();
      final again = CircleKeys(secrets: store);
      await again.load();
      expect(again.open(c.seed, c.key, 'space', old).stale, isTrue);
    });

    test('a call\'s key is apart from a space\'s and the room\'s', () async {
      final mayaKeys = CircleKeys.fresh();
      expect(mayaKeys.take(c, maya.id, (await mine.keys!.rotate(c, KeysSigner(owner), [await inboxOf(mayaKeys, maya)]))!.single), isTrue);
      final call = mine.keys!.seal(c.seed, c.key, 'call', [7])!;
      expect(mayaKeys.open(c.seed, c.key, 'call', call).clear, [7]);
      expect(mayaKeys.open(c.seed, c.key, 'space', call).clear, isNull);
      expect(mayaKeys.open(c.seed, c.key, 'circle', call).clear, isNull);
    });
  });

  group('in circles', () {
    late _Hub hub;
    late NetKeys owner, maya, sam;
    late Circles mine, hers, his;
    late Circle c;
    final closing = <Future<void> Function()>[];

    setUp(() async {
      hub = _Hub();
      owner = NetKeys.generate();
      maya = NetKeys.generate();
      sam = NetKeys.generate();
      mine = Circles.forTest(signer: KeysSigner(owner), route: _Route(hub, owner.id));
      c = (await mine.make(name: 'Book club'))!;
      hers = Circles.forTest(signer: KeysSigner(maya), route: _Route(hub, maya.id));
      his = Circles.forTest(signer: KeysSigner(sam), route: _Route(hub, sam.id));
      hers.join(_copy(mine.bySeed(c.seed)!));
      his.join(_copy(mine.bySeed(c.seed)!));
      // Everyone in, and each one's inbox heard by the owner.
      await _until(() => mine.roomOf(c)!.inboxes.length == 2);
      expect(mine.roomOf(c)!.inboxes.keys.map((k) => k.split(':').first).toSet(), {maya.id, sam.id});
    });

    tearDown(() async {
      for (final f in closing.reversed) {
        await f();
      }
      closing.clear();
      for (final x in [mine, hers, his]) {
        await x.clear();
      }
    });

    /// A listener in [c]'s rooms under Sam's name that never leaves: what a changed app of his could keep hearing.
    Future<_Route> eavesdropper() async {
      final ear = _Route(hub, sam.id);
      await ear.join(c.room, c.token);
      for (final s in c.spaces) {
        await ear.join(c.channelOf(s).chatRoom, c.channelOf(s).chatToken);
      }
      return ear;
    }

    Future<HangoutRoom> space(Circles device, NetKeys who, String name) async {
      final text = mine.bySeed(c.seed)!.spaces.firstWhere((s) => s.kind == SpaceKind.text);
      final room = HangoutRoom(channel: mine.bySeed(c.seed)!.channelOf(text), route: _Route(hub, who.id), name: name, signer: KeysSigner(who))..circleKeys = device.keys;
      await room.open();
      closing.add(room.close);
      return room;
    }

    test('banned: everyone else gets the new key, and nothing said after opens for him, in the circle\'s room or its spaces', () async {
      final ear = await eavesdropper();
      final ownerSpace = await space(mine, owner, 'Owner'), hersSpace = await space(hers, maya, 'Maya');
      expect(ownerSpace.send('before the ban'), isTrue);
      await _until(() => hersSpace.messages.any((m) => m.text == 'before the ban'));

      expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => his.bySeed(c.seed) == null);
      expect(his.bySeed(c.seed), isNull, reason: 'his own app left, as before');
      await _until(() => hers.keys!.current(c.seed) != null);
      expect(hers.keys!.current(c.seed)!.epoch, 1);
      expect(his.keys!.current(c.seed), isNull);

      final heardBefore = {for (final e in ear.heard.entries) e.key: e.value.length};
      await mine.edit(mine.bySeed(c.seed)!, name: 'Book club (new)');
      await _until(() => hers.bySeed(c.seed)!.name == 'Book club (new)');
      expect(hers.bySeed(c.seed)!.name, 'Book club (new)', reason: 'the manifest under the new key reaches her');
      expect(ownerSpace.send('after the ban'), isTrue);
      await _until(() => hersSpace.messages.any((m) => m.text == 'after the ban'));
      expect(hersSpace.messages.map((m) => m.text), contains('after the ban'));
      await _settle();

      final after = [
        for (final e in ear.heard.entries)
          ...e.value.skip(heardBefore[e.key] ?? 0),
      ];
      expect(after, isNotEmpty, reason: 'he still hears the packets');
      // The key's own messages (inboxes, boxes) are sealed with the seed's key: what he can open of those says nothing.
      final opened = [
        for (final b in after)
          if (_opensWithSeedsOnly(c, b, keys: his.keys)) jsonDecode(utf8.decode(NetCrypto.open(c.key, b) ?? [])) as Map,
      ];
      // The circle's own business (its manifest, joins, asking) goes under the seed's key so a member behind on the key
      // isn't stuck (B5); its spaces' words never.
      expect(opened.map((m) => m['t']).toSet().difference({'ik', 'k?', 'kb', 'rk', 'circle', 'sync?', 'joined'}), isEmpty, reason: 'no message: only the circle\'s own business');
      expect(opened.any((m) => jsonEncode(m).contains('after the ban')), isFalse);
    });

    // What was said under a key since changed comes to a device only in another device's history, sealed under the
    // newest: since 0aed7901 only the answerer's own words were taken from one, so the rest was lost to a member who
    // came in after the change. Signed by their writers, they come again (Matt, 2026-12-11: "start on the per-message
    // author signatures").
    test('what was said under an older key reaches a member who comes in after the change, from another member\'s history, signed by its writer', () async {
      final ownerSpace = await space(mine, owner, 'Owner'), hersSpace = await space(hers, maya, 'Maya');
      expect(ownerSpace.send('said under the first key'), isTrue);
      await _until(() => hersSpace.messages.any((m) => m.text == 'said under the first key'));
      expect(await mine.rotateKey(mine.bySeed(c.seed)!), isTrue);
      await _until(() => hers.keys!.current(c.seed) != null && his.keys!.current(c.seed) != null);
      expect(his.keys!.current(c.seed)!.epoch, 1);
      expect(ownerSpace.send('said under the second'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(hersSpace.send('and Maya\'s'), isTrue);
      await _until(() => hersSpace.messages.length == 3 && hersSpace.messages.every((m) => m.handable));
      expect([for (final m in hersSpace.messages) m.handable], [true, true, true]);
      // The owner goes; Sam's device comes in, and Maya's is the one that answers it, under the newest key.
      await ownerSpace.close();
      final hisSpace = await space(his, sam, 'Sam');
      await _until(() => hisSpace.messages.length == 3);
      expect(hisSpace.messages.map((m) => (m.text, m.from)), [('said under the first key', owner.id), ('said under the second', owner.id), ('and Maya\'s', maya.id)]);
    });

    // GMFB-26, step 1 of "Switching it on" (docs/FORWARD_SECRECY.md): every device takes part, none makes a key yet.
    test('a device that doesn\'t make keys changes nothing at a ban, and still takes and reads a key a device that does made', () async {
      final ownerSpace = await space(mine, owner, 'Owner'), hersSpace = await space(hers, maya, 'Maya');
      CircleKeys.makes = false;
      addTearDown(() => CircleKeys.makes = true);
      expect(await mine.rotateKey(mine.bySeed(c.seed)!), isFalse, reason: 'not made by this build');
      expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => his.bySeed(c.seed) == null);
      await _settle();
      expect([mine.keys!.current(c.seed), hers.keys!.current(c.seed)], [isNull, isNull], reason: 'no new key at the ban');
      expect(ownerSpace.send('sealed as before'), isTrue);
      await _until(() => hersSpace.messages.any((m) => m.text == 'sealed as before'));
      // A device of a later build, which makes keys, changes it: this one, which doesn't, takes it and reads under it.
      CircleKeys.makes = true;
      expect(await mine.rotateKey(mine.bySeed(c.seed)!), isTrue);
      CircleKeys.makes = false;
      await _until(() => hers.keys!.current(c.seed) != null);
      expect(hers.keys!.current(c.seed)!.epoch, 1);
      expect(ownerSpace.send('under the new key'), isTrue);
      await _until(() => hersSpace.messages.any((m) => m.text == 'under the new key'));
      expect(hersSpace.messages.map((m) => m.text), contains('under the new key'));
      // And what she says goes under it too, which the owner reads.
      expect(hersSpace.send('her answer'), isTrue);
      await _until(() => ownerSpace.messages.any((m) => m.text == 'her answer'));
    });

    test('a banned member asking for the key is not answered; a second device of a member is', () async {
      expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => hers.keys!.current(c.seed) != null);

      // Sam's changed app asks, with a real inbox of his.
      final samKeys = CircleKeys.fresh();
      final ear = await eavesdropper();
      ear.send(c.room, NetCrypto.seal(c.key, utf8.encode(jsonEncode({'t': 'k?', 'ik': await samKeys.inboxSaid(c.seed, KeysSigner(sam))}))));
      await _settle(400);
      for (final b in ear.heard[c.room] ?? const <Uint8List>[]) {
        final clear = NetCrypto.open(c.key, b);
        if (clear != null) samKeys.take(c, sam.id, jsonDecode(utf8.decode(clear)) as Map);
      }
      expect(samKeys.current(c.seed), isNull);

      // Nor is he under a new key of his, slipped into the room with its token and never seen come in.
      final eve = NetKeys.generate(), eveKeys = CircleKeys.fresh();
      final eveEar = _Route(hub, eve.id);
      await eveEar.join(c.room, c.token);
      eveEar.send(c.room, NetCrypto.seal(c.key, utf8.encode(jsonEncode({'t': 'k?', 'ik': await eveKeys.inboxSaid(c.seed, KeysSigner(eve))}))));
      await _settle(400);
      for (final b in eveEar.heard[c.room] ?? const <Uint8List>[]) {
        final clear = NetCrypto.open(c.key, b);
        if (clear != null) eveKeys.take(c, eve.id, jsonDecode(utf8.decode(clear)) as Map);
      }
      expect(eveKeys.current(c.seed), isNull);
      expect(mine.mayHaveKey(c.seed, eve.id), isFalse);

      // Maya's computer comes in after the change: it asks, is answered, and reads what is said.
      final hersToo = Circles.forTest(signer: KeysSigner(maya), route: _Route(hub, maya.id));
      closing.add(hersToo.clear);
      hersToo.join(_copy(hers.bySeed(c.seed)!));
      await _until(() => hersToo.keys!.current(c.seed) != null);
      expect(hersToo.keys!.current(c.seed)!.epoch, 1);
      await mine.edit(mine.bySeed(c.seed)!, name: 'Read on her computer');
      await _until(() => hersToo.bySeed(c.seed)!.name == 'Read on her computer');
      expect(hersToo.bySeed(c.seed)!.name, 'Read on her computer');
    });

    test('a member without the new key waits to post, and posts under it once it comes; the banned one reads neither', () async {
      final ear = await eavesdropper();
      expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => hers.keys!.current(c.seed) != null);
      // Maya's computer: in the room, knowing the new header, without its key yet.
      final laterKeys = CircleKeys.fresh();
      final h = hers.keys!.current(c.seed)!;
      laterKeys.take(hers.bySeed(c.seed)!, maya.id, {'h': h.toJson(), 'x': []});
      expect(laterKeys.lacking(c.seed), isTrue);
      final text = mine.bySeed(c.seed)!.spaces.firstWhere((s) => s.kind == SpaceKind.text);
      final channel = mine.bySeed(c.seed)!.channelOf(text);
      final later = HangoutRoom(channel: channel, route: _Route(hub, maya.id), name: 'Maya too', signer: KeysSigner(maya))..circleKeys = laterKeys;
      await later.open();
      closing.add(later.close);
      final ownerSpace = await space(mine, owner, 'Owner');
      final heardBefore = ear.heard[channel.chatRoom]?.length ?? 0;
      later.send('written while waiting');
      await _settle();
      expect(later.waitingForKey, isTrue);
      expect(ownerSpace.messages.any((m) => m.text == 'written while waiting'), isFalse);
      for (final b in (ear.heard[channel.chatRoom] ?? const <Uint8List>[]).skip(heardBefore)) {
        expect(_opensWithSeedsOnly(c, b), isFalse, reason: 'nothing under a key the banned one holds');
      }
      // Something said now under the new key can't be opened yet: kept.
      ownerSpace.send('said before the key came');
      await _settle();
      expect(later.messages.any((m) => m.text == 'said before the key came'), isFalse);
      // The owner's space is gone before the key comes, so nobody answers a sync: only what was kept can be read.
      await ownerSpace.close();
      final heardMid = ear.heard[channel.chatRoom]?.length ?? 0;
      // The key comes: what waited goes, and what was kept is read.
      final inbox = CircleKeys.inboxOf(c.seed, maya.id, await laterKeys.inboxSaid(c.seed, KeysSigner(maya)))!;
      expect(laterKeys.take(hers.bySeed(c.seed)!, maya.id, mine.keys!.handOn(mine.bySeed(c.seed)!, inbox)!), isTrue);
      await _until(() => later.messages.any((m) => m.text == 'said before the key came'));
      expect(later.messages.map((m) => m.text), contains('said before the key came'));
      await _settle();
      final out = [
        for (final b in (ear.heard[channel.chatRoom] ?? const <Uint8List>[]).skip(heardMid))
          if (mine.keys!.open(c.seed, channel.key, 'space', b).clear case final clear?) utf8.decode(clear),
      ];
      expect(out.any((w) => w.contains('written while waiting')), isTrue, reason: 'it went once the key came, under it');
      expect(later.waitingForKey, isFalse);
    });

    test('two admins change the key at once: it is changed again, past both', () async {
      final admin = NetKeys.generate();
      expect(await mine.grantAdmin(mine.bySeed(c.seed)!, admin.id), isTrue);
      final theirs = Circles.forTest(signer: KeysSigner(admin), route: _Route(hub, admin.id));
      closing.add(theirs.clear);
      theirs.join(_copy(mine.bySeed(c.seed)!));
      await _until(() => (theirs.bySeed(c.seed)?.manifest.canSign(admin.id) ?? false) && mine.roomOf(c)!.inboxes.length == 3);
      await Future.wait([mine.rotateKey(mine.bySeed(c.seed)!), theirs.rotateKey(theirs.bySeed(c.seed)!)]);
      await _until(() => (mine.keys!.newest(c.seed)?.epoch ?? 0) >= 2 && !mine.keys!.split(c.seed) && (hers.keys!.current(c.seed)?.epoch ?? 0) >= 2);
      expect(mine.keys!.newest(c.seed)!.epoch, 2);
      expect(mine.keys!.split(c.seed), isFalse);
      expect(hers.keys!.current(c.seed)!.epoch, 2);
    });

    // B6 (Matt, 2026-12-06): "Renew this circle's key", pressed by the owner or an admin, whatever the schedule says.
    test('the owner renews the key with a press, schedule off: Maya takes it, reads under it, and may not press herself', () async {
      CircleKeys.renews = false;
      addTearDown(() => CircleKeys.renews = true);
      final ownerSpace = await space(mine, owner, 'Owner'), hersSpace = await space(hers, maya, 'Maya');
      expect(ownerSpace.send('before'), isTrue);
      await _until(() => hersSpace.messages.any((m) => m.text == 'before'));
      final was = mine.keys!.newest(c.seed)?.epoch ?? 0;
      expect(mine.mayRenewKey(mine.bySeed(c.seed)!), isTrue);
      expect(hers.mayRenewKey(hers.bySeed(c.seed)!), isFalse, reason: 'not the owner or an admin');
      expect(await hers.renewKeyNow(hers.bySeed(c.seed)!), isFalse);
      final pressed = mine.renewKeyNow(mine.bySeed(c.seed)!);
      expect(mine.renewingKey(c), isTrue);
      expect(await mine.renewKeyNow(mine.bySeed(c.seed)!), isFalse, reason: 'one at a time');
      expect(await pressed, isTrue);
      expect(mine.renewingKey(c), isFalse);
      expect(mine.keys!.newest(c.seed)!.epoch, was + 1);
      await _until(() => hers.keys!.current(c.seed)?.epoch == was + 1);
      await _until(() => !hersSpace.waitingForKey);
      expect(ownerSpace.send('after the press'), isTrue);
      await _until(() => hersSpace.messages.any((m) => m.text == 'after the press'));
      expect(hersSpace.messages.map((m) => m.text), containsAll(['before', 'after the press']));
      // A build that makes no keys can't.
      CircleKeys.makes = false;
      addTearDown(() => CircleKeys.makes = true);
      expect(mine.mayRenewKey(mine.bySeed(c.seed)!), isFalse);
    });

    // B5 (Matt, 2026-12-05, of "Keys heal after a device is broken into": "Yes, B5 next"): a new key on a schedule.
    group('a new key each week', () {
      // On as it ships (Matt, 2026-12-06: "Turn on B5"); each test that turns it off puts it back.
      setUp(() => CircleKeys.renews = true);
      tearDown(() => CircleKeys.renews = true);
      const day = Duration(days: 1);

      test('with talk under the newest key, the owner makes a new one once it is a week old; without talk, none', () async {
        var now = DateTime.now().millisecondsSinceEpoch;
        mine.keys!.clock = () => now;
        final ownerSpace = await space(mine, owner, 'Owner'), hersSpace = await space(hers, maya, 'Maya');
        // A circle that never had a key of its own: the first talk gives it one.
        expect(mine.lookRenewKeys(), 0, reason: 'nothing said yet');
        expect(ownerSpace.send('first words'), isTrue);
        await _until(() => hersSpace.messages.any((m) => m.text == 'first words'));
        // Half an hour on: past this device's own turn (a part of half an hour by its name).
        now += const Duration(minutes: 31).inMilliseconds;
        expect(mine.lookRenewKeys(), 1);
        await _until(() => hers.keys!.current(c.seed)?.epoch == 1);
        expect(hers.keys!.current(c.seed)!.epoch, 1);
        // Eight days on, nothing said under it: no new key.
        now += (day * 8).inMilliseconds;
        expect(mine.lookRenewKeys(), 0, reason: 'nothing said since it was made');
        // Said under it, six days after it was made: not yet.
        now = mine.keys!.newest(c.seed)!.at + (day * 6).inMilliseconds;
        expect(ownerSpace.send('a week of talk'), isTrue);
        await _until(() => hersSpace.messages.any((m) => m.text == 'a week of talk'));
        expect(mine.lookRenewKeys(), 0, reason: 'six days old');
        // A week and an hour: a new one, which Maya takes, and the talk goes on under it.
        now = mine.keys!.newest(c.seed)!.at + (day * 7 + const Duration(hours: 1)).inMilliseconds;
        expect(mine.lookRenewKeys(), 1);
        expect(mine.lookRenewKeys(), 0, reason: 'once, while it is being made');
        await _until(() => hers.keys!.current(c.seed)?.epoch == 2);
        expect(hers.keys!.current(c.seed)!.epoch, 2);
        expect(mine.bySeed(c.seed)!.manifest.keyEpoch, 2, reason: 'named in the manifest too');
        await _until(() => !hersSpace.waitingForKey);
        expect(ownerSpace.send('under the new key'), isTrue);
        await _until(() => hersSpace.messages.any((m) => m.text == 'under the new key'));
        expect(hersSpace.messages.map((m) => m.text), contains('under the new key'));
        // Maya isn't an admin: she never makes one.
        hers.keys!.clock = () => now + (day * 30).inMilliseconds;
        expect(hers.lookRenewKeys(), 0);
      });

      test('a device that was away when the key was made asks for it as it comes, and is handed it', () async {
        var now = DateTime.now().millisecondsSinceEpoch;
        mine.keys!.clock = () => now;
        final ownerSpace = await space(mine, owner, 'Owner');
        expect(ownerSpace.send('talk'), isTrue);
        now += const Duration(minutes: 31).inMilliseconds;
        expect(mine.lookRenewKeys(), 1);
        await _until(() => mine.bySeed(c.seed)!.manifest.keyEpoch == 1);
        // Maya's other device, away until now: it knows the key from the manifest, asks, and is answered.
        final away = Circles.forTest(signer: KeysSigner(maya), route: _Route(hub, maya.id));
        closing.add(away.clear);
        away.join(_copy(mine.bySeed(c.seed)!));
        await _until(() => away.keys!.current(c.seed)?.epoch == 1);
        expect(away.keys!.current(c.seed)!.epoch, 1);
      });

      test('switched off (as it shipped until 2026-12-06), or for a key that can\'t be made, nothing is made however long it has been', () async {
        var now = DateTime.now().millisecondsSinceEpoch;
        mine.keys!.clock = () => now;
        final ownerSpace = await space(mine, owner, 'Owner');
        expect(ownerSpace.send('talk'), isTrue);
        now += (day * 60).inMilliseconds;
        CircleKeys.renews = false;
        expect(mine.lookRenewKeys(), 0);
        expect(mine.keys!.renewDue(c.seed, devices: 2), isFalse);
        CircleKeys.renews = true;
        CircleKeys.makes = false;
        try {
          expect(mine.keys!.renewDue(c.seed, devices: 2), isFalse);
        } finally {
          CircleKeys.makes = true;
        }
        expect(mine.keys!.renewDue(c.seed, devices: 2), isTrue);
      });

      test('two admins due at once: both make one, and it settles past both, as any two do', () async {
        final admin = NetKeys.generate();
        expect(await mine.grantAdmin(mine.bySeed(c.seed)!, admin.id), isTrue);
        final theirs = Circles.forTest(signer: KeysSigner(admin), route: _Route(hub, admin.id));
        closing.add(theirs.clear);
        theirs.join(_copy(mine.bySeed(c.seed)!));
        await _until(() => (theirs.bySeed(c.seed)?.manifest.canSign(admin.id) ?? false) && mine.roomOf(c)!.inboxes.length == 3);
        // Something said that both heard, and both far past their turns.
        final ownerSpace = await space(mine, owner, 'Owner'), theirSpace = await space(theirs, admin, 'Admin');
        expect(ownerSpace.send('talk'), isTrue);
        await _until(() => theirSpace.messages.any((m) => m.text == 'talk'));
        final later = DateTime.now().add(const Duration(days: 9)).millisecondsSinceEpoch;
        mine.keys!.clock = () => later;
        theirs.keys!.clock = () => later;
        expect(mine.lookRenewKeys() + theirs.lookRenewKeys(), 2);
        await _until(() => (mine.keys!.newest(c.seed)?.epoch ?? 0) >= 2 && !mine.keys!.split(c.seed) && (hers.keys!.current(c.seed)?.epoch ?? 0) >= 2);
        expect(mine.keys!.newest(c.seed)!.epoch, 2);
        expect(mine.keys!.split(c.seed), isFalse);
        expect(hers.keys!.current(c.seed)!.epoch, 2);
      });

      test('the owner and admins here take turns an hour apart, by their ids', () async {
        final admin = NetKeys.generate();
        expect(await mine.grantAdmin(mine.bySeed(c.seed)!, admin.id), isTrue);
        final theirs = Circles.forTest(signer: KeysSigner(admin), route: _Route(hub, admin.id));
        closing.add(theirs.clear);
        theirs.join(_copy(mine.bySeed(c.seed)!));
        await _until(() => (theirs.bySeed(c.seed)?.manifest.canSign(admin.id) ?? false) && mine.roomOf(c)!.present.contains(admin.id) && theirs.roomOf(c)!.present.contains(owner.id));
        final ownerSpace = await space(mine, owner, 'Owner'), theirSpace = await space(theirs, admin, 'Admin');
        expect(ownerSpace.send('talk'), isTrue);
        await _until(() => theirSpace.messages.any((m) => m.text == 'talk'));
        // A circle's first key: just past the longest of a device's own half hour after the talk, only the first by id
        // is due; the next is an hour behind.
        final at = DateTime.now().add(const Duration(minutes: 31)).millisecondsSinceEpoch;
        mine.keys!.clock = () => at;
        theirs.keys!.clock = () => at;
        final ownerFirst = owner.id.compareTo(admin.id) < 0;
        expect([mine.lookRenewKeys(), theirs.lookRenewKeys()], ownerFirst ? [1, 0] : [0, 1]);
      });
    });

    test('a new inbox is said in the circle\'s room at once, and the next key is boxed to it', () async {
      final room = mine.roomOf(c)!;
      final was = NetCrypto.hex(room.inboxes.values.firstWhere((i) => i.id == maya.id).key);
      expect(was, NetCrypto.hex(hers.keys!.inboxKey));
      final now = DateTime.now().add(const Duration(days: 8)).millisecondsSinceEpoch;
      hers.keys!.clock = () => now;
      expect(hers.keys!.renewInbox(), isTrue);
      final fresh = NetCrypto.hex(hers.keys!.inboxKey);
      await _until(() => NetCrypto.hex(room.inboxes.values.firstWhere((i) => i.id == maya.id).key) == fresh);
      expect(NetCrypto.hex(room.inboxes.values.firstWhere((i) => i.id == maya.id).key), fresh);
      expect(room.inboxes.values.where((i) => i.id == maya.id), hasLength(1), reason: 'in the place of the one before');
      expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => hers.keys!.current(c.seed) != null);
      expect(hers.keys!.current(c.seed)!.epoch, 1);
    });

    test('inboxes: no more than eight kept for one id', () async {
      final ear = await eavesdropper();
      for (var i = 0; i < 12; i++) {
        final k = CircleKeys.fresh();
        ear.send(c.room, NetCrypto.seal(c.key, utf8.encode(jsonEncode(await k.inboxSaid(c.seed, KeysSigner(sam))))));
      }
      await _settle();
      expect(mine.roomOf(c)!.inboxes.values.where((i) => i.id == sam.id).length, CircleRoom.mostInboxes);
    });

    test('two admins at once, the owner on two devices: changed again once, and it settles', () async {
      final admin = NetKeys.generate();
      expect(await mine.grantAdmin(mine.bySeed(c.seed)!, admin.id), isTrue);
      final ownersMac = Circles.forTest(signer: KeysSigner(owner), route: _Route(hub, owner.id));
      final theirs = Circles.forTest(signer: KeysSigner(admin), route: _Route(hub, admin.id));
      closing.add(ownersMac.clear);
      closing.add(theirs.clear);
      ownersMac.join(_copy(mine.bySeed(c.seed)!));
      theirs.join(_copy(mine.bySeed(c.seed)!));
      await _until(() => (theirs.bySeed(c.seed)?.manifest.canSign(admin.id) ?? false) && mine.roomOf(c)!.inboxes.length >= 3);
      await Future.wait([mine.rotateKey(mine.bySeed(c.seed)!), theirs.rotateKey(theirs.bySeed(c.seed)!)]);
      await _until(() => (mine.keys!.newest(c.seed)?.epoch ?? 0) >= 2 && !mine.keys!.split(c.seed));
      final settled = mine.keys!.newest(c.seed)!.epoch;
      await _settle(3000);
      expect(mine.keys!.newest(c.seed)!.epoch, settled, reason: 'no more changes: it doesn\'t loop');
      expect(settled, 2);
      expect(mine.keys!.split(c.seed), isFalse);
    });

    test('what waits for the key is kept across a restart, at most a hundred, and goes once the key comes', () async {
      expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      final laterKeys = CircleKeys.fresh();
      final h = mine.keys!.current(c.seed)!;
      laterKeys.take(mine.bySeed(c.seed)!, maya.id, {'h': h.toJson(), 'x': []});
      final text = mine.bySeed(c.seed)!.spaces.firstWhere((s) => s.kind == SpaceKind.text);
      final channel = mine.bySeed(c.seed)!.channelOf(text);
      final store = MemoryHangoutStore();
      final first = HangoutRoom(channel: channel, route: _Route(hub, maya.id), name: 'Maya', signer: KeysSigner(maya), store: store)..circleKeys = laterKeys;
      await first.open();
      for (var i = 0; i < 105; i++) {
        first.send('waiting $i');
      }
      await first.close();
      // The app starts again: the same store, a new room.
      final again = HangoutRoom(channel: channel, route: _Route(hub, maya.id), name: 'Maya', signer: KeysSigner(maya), store: store)..circleKeys = laterKeys;
      expect(again.waitingForKey, isTrue);
      final ownerSpace = await space(mine, owner, 'Owner');
      await again.open();
      closing.add(again.close);
      final inbox = CircleKeys.inboxOf(c.seed, maya.id, await laterKeys.inboxSaid(c.seed, KeysSigner(maya)))!;
      laterKeys.take(mine.bySeed(c.seed)!, maya.id, mine.keys!.handOn(mine.bySeed(c.seed)!, inbox)!);
      await _until(() => ownerSpace.messages.any((m) => m.text == 'waiting 104'));
      final got = [for (final m in ownerSpace.messages) if (m.text.startsWith('waiting ')) m.text];
      expect(got.length, lessThanOrEqualTo(CircleRoom.mostWaiting + 1), reason: 'at most a hundred kept (a sync may be among them)');
      expect(got, contains('waiting 104'));
      expect(got, isNot(contains('waiting 0')), reason: 'the oldest went past the cap');
    });

    test('two devices of one member asking at once are each answered', () async {
      expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => hers.keys!.current(c.seed) != null);
      final one = CircleKeys.fresh(), two = CircleKeys.fresh();
      final ear = _Route(hub, maya.id);
      await ear.join(c.room, c.token);
      for (final k in [one, two]) {
        ear.send(c.room, NetCrypto.seal(c.key, utf8.encode(jsonEncode({'t': 'k?', 'ke': 0, 'ik': await k.inboxSaid(c.seed, KeysSigner(maya))}))));
      }
      await _settle(800);
      for (final b in ear.heard[c.room] ?? const <Uint8List>[]) {
        final clear = NetCrypto.open(c.key, b);
        if (clear == null) continue;
        final m = jsonDecode(utf8.decode(clear)) as Map;
        for (final k in [one, two]) {
          k.take(mine.bySeed(c.seed)!, maya.id, m);
        }
      }
      expect(one.current(c.seed), isNotNull);
      expect(two.current(c.seed), isNotNull);
    });

    test('kicked: a new key too; coming back openly by the link, he is given it again', () async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(await mine.kickMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => his.bySeed(c.seed) == null);
      await _until(() => hers.keys!.current(c.seed) != null);
      expect(his.keys!.current(c.seed), isNull);
      expect(mine.mayHaveKey(c.seed, sam.id), isFalse);
      final whileOut = mine.keys!.seal(c.seed, c.key, 'space', utf8.encode('said while he was out'))!;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      his.removedFrom.value = null;
      his.join(Circle.fromLink(mine.bySeed(c.seed)!.link)!);
      await _until(() => his.keys!.current(c.seed) != null);
      expect(mine.mayHaveKey(c.seed, sam.id), isTrue, reason: 'he said he came, after the kick');
      // Not the key from while he was out (B9): a new one, made after he came back.
      expect(his.keys!.current(c.seed)!.epoch, 2);
      expect(his.keys!.open(c.seed, c.key, 'space', whileOut).clear, isNull, reason: 'what was said while he was out stays shut to him');
      expect(his.bySeed(c.seed), isNotNull);
    });

    // GMFB-26, step 2 of "Switching it on": the gaps for chat and calls.

    test('a new key is named in the manifest: a brand-new device that hears no header still waits for it, not the seed', () async {
      expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => mine.bySeed(c.seed)!.manifest.keyEpoch == 1);
      expect(mine.bySeed(c.seed)!.manifest.keyEpoch, 1, reason: 'the manifest says epoch 1, signed by the owner');
      // Maya's new phone, on a relay where nobody else is now: no kept `rk`, nobody to answer a sync, only the manifest.
      final alone = _Hub();
      final newPhone = Circles.forTest(signer: KeysSigner(maya), route: _Route(alone, maya.id));
      closing.add(newPhone.clear);
      newPhone.join(_copy(mine.bySeed(c.seed)!));
      await _settle();
      expect(newPhone.keys!.newest(c.seed), isNull, reason: 'no header heard');
      expect(newPhone.keys!.lacking(c.seed), isTrue, reason: 'the manifest says a key exists that it lacks');
      final text = mine.bySeed(c.seed)!.spaces.firstWhere((s) => s.kind == SpaceKind.text);
      final channel = mine.bySeed(c.seed)!.channelOf(text);
      final ear = _Route(alone, sam.id);
      await ear.join(channel.chatRoom, channel.chatToken);
      final room = HangoutRoom(channel: channel, route: _Route(alone, maya.id), name: 'Maya', signer: KeysSigner(maya))..circleKeys = newPhone.keys;
      await room.open();
      closing.add(room.close);
      room.send('from my new phone');
      await _settle();
      expect(room.waitingForKey, isTrue);
      for (final b in ear.heard[channel.chatRoom] ?? const <Uint8List>[]) {
        expect(_opensWithSeedsOnly(c, b), isFalse, reason: 'nothing under the seed, which Sam holds');
      }
    });

    // Matt, 2026-12-12: "a real space linked to the alpha testers circle through the SDK ... users should be able to pick
    // a username and chat from the website". The page is a room opened from the space's link alone, as the SDK opens it.
    group('a space open to websites', () {
      Future<HangoutRoom> room(Circles device, String seed, NetKeys who, String name) async {
        final r = HangoutRoom(channel: device.bySeed(c.seed)!.channelOf(device.bySeed(c.seed)!.space(seed)!), route: _Route(hub, who.id), name: name, signer: KeysSigner(who))..circleKeys = device.keys;
        await r.open();
        closing.add(r.close);
        return r;
      }

      Future<HangoutRoom> page(String link, NetKeys who) async {
        final r = HangoutRoom(channel: VoiceChannel.fromLink(link)!, route: _Route(hub, who.id), name: 'Visitor', signer: KeysSigner(who))..circleKeys = null;
        await r.open();
        closing.add(r.close);
        return r;
      }

      CircleSpace texting() => mine.bySeed(c.seed)!.spaces.firstWhere((s) => s.kind == SpaceKind.text);

      /// Opens the circle's texting space, and answers its new seed.
      Future<String> opened() async {
        final was = texting();
        expect(await mine.setWeb(mine.bySeed(c.seed)!, was.seed, true), isTrue);
        final now = texting();
        expect(now.seed, isNot(was.seed), reason: 'a seed of its own: the relay holds a month of what was said under the old one');
        await _until(() => hers.bySeed(c.seed)!.space(now.seed)?.webOpen ?? false);
        expect(hers.bySeed(c.seed)!.space(was.seed), isNull);
        return now.seed;
      }

      Future<void> mirror(HangoutRoom r, {AutomodRules rules = AutomodRules.defaults}) {
        final m = mine.bySeed(c.seed)!.manifest;
        // One badly formed id among those put out has no page refuse them all.
        return r.mirrorToWeb(admins: {...m.adminGrants.keys}, moderators: const {}, removed: {...m.removed, 'not an id', 'A' * 32}, rules: rules);
      }

      test('a page and the circle read each other; who the members are, and what came as the circle\'s alone, never reaches it', () async {
        expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
        await _until(() => hers.keys!.current(c.seed) != null);
        // Past the moments after the key changed, when the seed's key is no longer taken in the circle's other spaces.
        for (final k in [mine.keys!, hers.keys!]) {
          final real = k.clock;
          k.clock = () => real() + CircleKeys.graceAfterChange.inMilliseconds + 1000;
        }
        final seed = await opened();
        final ownerSpace = await room(mine, seed, owner, 'Owner'), hersSpace = await room(hers, seed, maya, 'Maya');
        final visitor = NetKeys.generate();
        final ear = _Route(hub, sam.id);
        await ear.join(ownerSpace.channel.chatRoom, ownerSpace.channel.chatToken);
        await mirror(ownerSpace, rules: const AutomodRules(level: AutomodLevel.strict));
        await _settle();

        // An app from before this is in it too: what it says goes under the circle's key, for the circle.
        final old = hersSpace.channel;
        final words = {'t': 'msg', 'id': 'a' * 32, 'x': 'from an older app', 'at': DateTime.now().millisecondsSinceEpoch, 'n': 'Maya'};
        final older = _Route(hub, maya.id);
        await older.join(old.chatRoom, old.chatToken);
        final seal = NetCrypto.sign(maya, SpaceSeals.messageBytes(old.chatRoom, maya.id, words, SpaceSeals.wordsHash('from an older app', const [])));
        older.send(old.chatRoom, hers.keys!.seal(c.seed, old.key, 'space', utf8.encode(jsonEncode({...words, 'sl': SpaceSeals.pack(maya.public, seal)})))!);
        await _until(() => ownerSpace.messages.any((m) => m.text == 'from an older app'));
        expect(ownerSpace.messages.map((m) => m.text), contains('from an older app'));

        final web = await page(ownerSpace.channel.link, visitor);
        await _settle(200);
        expect(web.messages, isEmpty);
        expect(web.present.values.where((x) => x.name.isNotEmpty), isEmpty, reason: 'members who have not written there are not named');

        expect(web.send('hello from the website'), isTrue);
        await _until(() => ownerSpace.messages.any((m) => m.text == 'hello from the website') && hersSpace.messages.any((m) => m.text == 'hello from the website'));
        expect(hersSpace.messages.map((m) => m.text), contains('hello from the website'));
        expect(hersSpace.send('hello from the app'), isTrue);
        await _until(() => web.messages.any((m) => m.text == 'hello from the app') && ownerSpace.messages.any((m) => m.text == 'hello from the app'));
        expect(web.messages.map((m) => m.text), ['hello from the website', 'hello from the app']);
        await _until(() => web.present[maya.id]?.name == 'Maya');
        expect(web.present[maya.id]?.name, 'Maya', reason: 'named once she has written');
        expect(web.present[owner.id]?.name ?? '', '');

        // Only those in the circle are taken for it: what its Claude answers, which its owner pays for.
        HangoutMessage at(HangoutRoom r, String text) => r.messages.firstWhere((m) => m.text == text);
        expect(ownerSpace.fromCircle(at(ownerSpace, 'hello from the app')), isTrue);
        expect(ownerSpace.fromCircle(at(ownerSpace, 'hello from the website')), isFalse);

        // A reply to what is the circle's alone carries its words.
        expect(hersSpace.sendWith(text: 'about the older one', reply: SpaceReply.of(at(ownerSpace, 'from an older app'))), isTrue);
        await _until(() => ownerSpace.messages.any((m) => m.text == 'about the older one'));
        expect(ownerSpace.messages.map((m) => m.text), contains('about the older one'));

        // Claude, on a connection of its own that came since: asked by the circle alone it answers so, and asked where
        // pages read, it goes by what they read (lib/circles/claude.dart).
        final asked = at(ownerSpace, 'from an older app');
        expect(ownerSpace.circleOnly(asked), isTrue);
        final publicly = ClaudeHost.historyFor(ownerSpace, at(ownerSpace, 'hello from the app')).join('\n');
        expect(publicly, contains('hello from the website'));
        expect(publicly, isNot(contains('from an older app')));
        final claude = await room(hers, seed, NetKeys.generate(), 'Claude');
        claude.keepForCircle(asked.id);
        expect(claude.sendWith(text: 'an answer for the circle', reply: SpaceReply.of(asked), thread: asked.id), isTrue);
        await _until(() => ownerSpace.messages.any((m) => m.text == 'an answer for the circle'));
        expect(ownerSpace.circleOnly(at(ownerSpace, 'an answer for the circle')), isTrue);
        // Gone before anyone new comes: the lowest id there answers them, and it has only what was said since it came.
        await claude.close();
        await _settle(100);

        // A page come later is handed what pages may read; one of the circle come new, all of it.
        final late = await page(ownerSpace.channel.link, NetKeys.generate());
        final phone = await room(hers, seed, maya, 'Maya');
        await _until(() => ['from an older app', 'hello from the website', 'hello from the app', 'about the older one'].every((w) => phone.messages.any((m) => m.text == w)) && late.messages.any((m) => m.text == 'hello from the app'));
        expect(phone.messages.map((m) => m.text), containsAll(['from an older app', 'hello from the website', 'hello from the app', 'about the older one']));
        expect(late.messages.map((m) => m.text), contains('hello from the app'));
        await _settle(200);
        for (final p in [web, late]) {
          expect(p.messages.map((m) => m.text), everyElement(isNot(anyOf('from an older app', 'about the older one'))));
        }
        final read = [for (final b in ear.heard[ownerSpace.channel.chatRoom] ?? const <Uint8List>[]) if (NetCrypto.open(ownerSpace.channel.key, b) case final clear?) utf8.decode(clear)].join();
        expect(read, contains('hello from the app'));
        for (final secret in ['from an older app', 'an answer for the circle', 'about the older one', '"ph"', '"st":', '"u":']) {
          expect(read, isNot(contains(secret)));
        }

        // A vote, a reaction, an edit and an approval each name what they are about: inside, where that is the circle's.
        final mineOnly = at(hersSpace, 'about the older one');
        expect(hersSpace.sendPoll('a poll for everyone', const PollSpec(options: ['yes', 'no'])), isTrue);
        hersSpace.edit(mineOnly, 'about the older one, changed');
        hersSpace.react(mineOnly, '👍');
        await _until(() => ownerSpace.messages.any((m) => m.text == 'about the older one, changed'));
        expect(await ownerSpace.approve(HeldMessage(at(ownerSpace, 'about the older one, changed'), automodCheck(''))), isTrue);
        final asks = await page(ownerSpace.channel.link, NetKeys.generate());
        await _until(() => asks.messages.any((m) => m.text == 'hello from the app'));
        await _settle(200);
        final since = [for (final b in ear.heard[ownerSpace.channel.chatRoom] ?? const <Uint8List>[]) if (NetCrypto.open(ownerSpace.channel.key, b) case final clear?) utf8.decode(clear)].join();
        expect(since, contains('a poll for everyone'));
        expect(since, isNot(contains(mineOnly.id)));

        // Its deletion too, told to a page that already knows its id's first letters, as the reviewer tried.
        ownerSpace.delete(at(ownerSpace, 'from an older app'));
        final probe = _Route(hub, sam.id);
        await probe.join(ownerSpace.channel.chatRoom, ownerSpace.channel.chatToken);
        final nosy = NetKeys.generate(), asking = _Route(hub, nosy.id);
        await asking.join(ownerSpace.channel.chatRoom, ownerSpace.channel.chatToken);
        asking.send(ownerSpace.channel.chatRoom, NetCrypto.seal(ownerSpace.channel.key, utf8.encode(jsonEncode({'t': 'sync?', 'since': 0, 'have': [HangoutRoom.syncMark('a' * 32)]}))));
        await _settle(200);
        final told = [for (final b in probe.heard[ownerSpace.channel.chatRoom] ?? const <Uint8List>[]) if (NetCrypto.open(ownerSpace.channel.key, b) case final clear?) utf8.decode(clear)].join();
        expect(told, contains('hello from the app'));
        expect(told, isNot(contains('a' * 32)));
        expect(since, isNot(contains('a' * 32)));

        // What a page goes by: whoever the circle put out is banned, and the automod is the circle's.
        final r = ownerSpace.webRoster!;
        expect(r.banned, {sam.id});
        expect(r.epoch, 1);
        expect(read, contains(r.json['s'] as String));
        expect(web.automod.level, AutomodLevel.strict);
        // Said again, nothing having changed, it is the same one.
        await mirror(ownerSpace, rules: const AutomodRules(level: AutomodLevel.strict));
        expect(ownerSpace.webRoster!.json['s'], r.json['s']);
        expect(WebRoster.read(r.json, owner: ownerSpace.channel.owner, room: 'b' * 32), isNull, reason: 'of its own space alone');
      });

      test('closed, it keeps its chat and a page reads nothing more nor is heard; opened again, the old link opens nothing', () async {
        // The circle has no key of its own yet: an app from before this would say all it says under the key the link gives.
        expect(mine.keys!.current(c.seed), isNull);
        final seed = await opened();
        expect(mine.keys!.current(c.seed), isNotNull);
        await _until(() => hers.keys!.current(c.seed) != null);
        expect(hers.bySeed(c.seed)!.manifest.extra['ke'], 1, reason: 'a device without the key yet knows there is one');
        final ownerSpace = await room(mine, seed, owner, 'Owner'), hersSpace = await room(hers, seed, maya, 'Maya');
        final link = ownerSpace.channel.link;
        final web = await page(link, NetKeys.generate());
        expect(ownerSpace.send('while it was open'), isTrue);
        await _until(() => web.messages.isNotEmpty && hersSpace.messages.isNotEmpty);
        expect(web.messages.map((m) => m.text), ['while it was open']);

        expect(await mine.setWeb(mine.bySeed(c.seed)!, seed, false), isTrue);
        await _until(() => !(hers.bySeed(c.seed)!.space(seed)!.webOpen));
        ownerSpace.updateChannel(mine.bySeed(c.seed)!.channelOf(mine.bySeed(c.seed)!.space(seed)!));
        hersSpace.updateChannel(hers.bySeed(c.seed)!.channelOf(hers.bySeed(c.seed)!.space(seed)!));
        expect(ownerSpace.channel.web, 0);
        expect(ownerSpace.send('just us again'), isTrue);
        await _until(() => hersSpace.messages.any((m) => m.text == 'just us again'));
        expect(hersSpace.messages.map((m) => m.text), ['while it was open', 'just us again']);
        web.send('still there?');
        await _settle(200);
        expect(web.messages.map((m) => m.text), isNot(contains('just us again')));
        expect(ownerSpace.messages.map((m) => m.text), isNot(contains('still there?')));

        final again = await opened();
        final fresh = await room(mine, again, owner, 'Owner');
        expect(fresh.channel.link, isNot(link));
        expect(fresh.channel.chatRoom, isNot(ownerSpace.channel.chatRoom));
      });

      test('someone put out who comes back by the link, holding the seed and the keys from before, is taken for a page\'s visitor', () async {
        final seed = await opened();
        final o = await room(mine, seed, owner, 'Owner');
        await _until(() => his.keys!.current(c.seed) != null);
        final again = NetKeys.generate();
        final back = await room(his, seed, again, 'Sam');
        expect(back.send('while still in the circle'), isTrue);
        await _until(() => o.messages.isNotEmpty);
        expect(o.fromCircle(o.messages.single), isTrue);

        expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
        final real = mine.keys!.clock;
        mine.keys!.clock = () => real() + CircleKeys.graceAfterChange.inMilliseconds + 1000;
        expect(back.send('after being put out'), isTrue);
        await _until(() => o.messages.length == 2);
        expect(o.fromCircle(o.messages.last), isFalse);
        expect(o.fromCircle(o.messages.first), isTrue, reason: 'shown as it came, whatever the key is now');
        final kept = HangoutRoom(channel: o.channel, route: _Route(hub, owner.id), name: 'Owner', store: o.store)..circleKeys = mine.keys;
        expect([for (final m in kept.messages) kept.fromCircle(m)], [true, false], reason: 'and after a restart');
      });

      test('marked open by hand over the seed it had, what this device held before is never handed to a page', () async {
        final s = texting();
        final o = await room(mine, s.seed, owner, 'Owner');
        expect(o.send('said before'), isTrue);
        final at = o.channel;
        o.updateChannel(VoiceChannel(seed: at.seed, name: at.name, kind: at.kind, owner: at.owner, circle: at.circle, web: 1));
        expect(o.send('said since'), isTrue);
        final p = await page(at.link, NetKeys.generate());
        await _until(() => p.messages.isNotEmpty);
        await _settle(200);
        expect(p.messages.map((m) => m.text), ['said since']);
      });

      test('only whoever manages spaces opens one, and every device checks it; never one with a call, read-only, or an old list put back', () async {
        final text = texting(), voice = mine.bySeed(c.seed)!.spaces.firstWhere((s) => s.kind == SpaceKind.voice);
        expect(await hers.setWeb(hers.bySeed(c.seed)!, text.seed, true), isFalse, reason: 'a member');
        expect(await mine.setWeb(mine.bySeed(c.seed)!, voice.seed, true), isFalse, reason: 'it has a call');
        // A member's own list with the mark in it, signed with her key: no list at all to anyone.
        final m = mine.bySeed(c.seed)!.manifest;
        final forged = await m.next(spaces: [for (final s in m.spaces) s.seed == text.seed ? s.copyWith(extra: {...s.extra, 'web': 1}) : s]).signedBy(maya.id, maya.public, (b) async => NetCrypto.sign(maya, b));
        expect(mine.bySeed(c.seed)!.merged(forged), isNull);

        // The list from before it was opened, and the one from while it was, put back by a relay: neither is taken.
        final before = m;
        final seed = await opened();
        final during = mine.bySeed(c.seed)!.manifest;
        expect(hers.bySeed(c.seed)!.merged(before), isNull);
        expect(await mine.setWeb(mine.bySeed(c.seed)!, seed, false), isTrue);
        await _until(() => !(hers.bySeed(c.seed)!.space(seed)!.webOpen));
        expect(hers.bySeed(c.seed)!.merged(during), isNull);

        // Made read-only while open: nothing more goes under the key its link gives.
        final open = await opened();
        expect(await mine.setReadOnly(mine.bySeed(c.seed)!, open, true), isTrue);
        final shut = mine.bySeed(c.seed)!;
        expect(shut.space(open)!.webOpen, isFalse);
        expect(shut.channelOf(shut.space(open)!).web, 0);
      });
    });

    test('past the moments after a change, the seed\'s key is not taken in a space: someone holding it can\'t write there', () async {
      final hersSpace = await space(hers, maya, 'Maya');
      expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => hers.keys!.current(c.seed) != null);
      // Someone with the seeds who never came in openly (Sam under a new key, say), writing with a build that seals the
      // old way.
      final eve = NetKeys.generate();
      final text = mine.bySeed(c.seed)!.spaces.firstWhere((s) => s.kind == SpaceKind.text);
      final evesRoom = HangoutRoom(channel: mine.bySeed(c.seed)!.channelOf(text), route: _Route(hub, eve.id), name: 'Eve', signer: KeysSigner(eve))..circleKeys = null;
      await evesRoom.open();
      closing.add(evesRoom.close);
      // In the moments after the change, what was on its way under the old key is still taken.
      evesRoom.send('just before she heard');
      await _until(() => hersSpace.messages.any((m) => m.text == 'just before she heard'));
      expect(hersSpace.messages.map((m) => m.text), contains('just before she heard'));
      // Later, nothing under it.
      final real = hers.keys!.clock;
      hers.keys!.clock = () => real() + CircleKeys.graceAfterChange.inMilliseconds + 1000;
      evesRoom.send('written later under the seed');
      await _settle(200);
      expect(hersSpace.messages.any((m) => m.text == 'written later under the seed'), isFalse);
    });

    test('a call in a circle\'s space is set up under its newest key: what is said under the seed later is not heard', () async {
      expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => hers.keys!.current(c.seed) != null);
      final voice = mine.bySeed(c.seed)!.spaces.firstWhere((s) => s.kind == SpaceKind.voice);
      final channel = mine.bySeed(c.seed)!.channelOf(voice);
      final ear = _Route(hub, sam.id);
      await ear.join(channel.room, channel.token);
      final call = VoiceSession(channel: channel, route: _Route(hub, maya.id), media: _NoMedia(), name: 'Maya')..circleKeys = hers.keys
        // The listener in the room is Sam, whom the call refuses as it does anyone banned: no connection is offered him.
        ..refuse = ((id) => id == sam.id);
      await call.join();
      closing.add(call.leave);
      await _settle();
      // What she says opens under the circle's newest key for the call, and with nothing Sam holds.
      final said = ear.heard[channel.room] ?? const <Uint8List>[];
      expect(said, isNotEmpty);
      for (final b in said) {
        expect(NetCrypto.open(channel.key, b), isNull, reason: 'not under the seed');
        expect(mine.keys!.open(c.seed, channel.key, 'call', b).clear, isNotNull, reason: 'under the newest key, for a call');
      }
      // Someone with the seed says who they are in the call, the old way: in the moments after the change, heard.
      void sayAs(String id, String name) => _Route(hub, id).send(channel.room, NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'me', 'n': name}))));
      sayAs(NetKeys.generate().id, 'Early');
      await _until(() => call.members.values.any((m) => m.name == 'Early'));
      expect(call.members.values.map((m) => m.name), contains('Early'));
      final real = hers.keys!.clock;
      hers.keys!.clock = () => real() + CircleKeys.graceAfterChange.inMilliseconds + 1000;
      sayAs(NetKeys.generate().id, 'Late');
      await _settle(200);
      expect(call.members.values.any((m) => m.name == 'Late'), isFalse, reason: 'not heard, so nothing is offered to them');
    });

    test('in a call, a device without the circle\'s newest key says nothing, and says who it is once the key comes', () async {
      expect(await mine.removeMember(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => hers.keys!.current(c.seed) != null);
      final laterKeys = CircleKeys.fresh();
      laterKeys.take(hers.bySeed(c.seed)!, maya.id, {'h': hers.keys!.current(c.seed)!.toJson(), 'x': []});
      expect(laterKeys.lacking(c.seed), isTrue);
      final voice = mine.bySeed(c.seed)!.spaces.firstWhere((s) => s.kind == SpaceKind.voice);
      final channel = mine.bySeed(c.seed)!.channelOf(voice);
      final ear = _Route(hub, sam.id);
      await ear.join(channel.room, channel.token);
      final call = VoiceSession(channel: channel, route: _Route(hub, maya.id), media: _NoMedia(), name: 'Maya too')..circleKeys = laterKeys
        // The listener in the room is Sam, whom the call refuses as it does anyone banned: no connection is offered him.
        ..refuse = ((id) => id == sam.id);
      await call.join();
      closing.add(call.leave);
      await _settle();
      expect(ear.heard[channel.room] ?? const <Uint8List>[], isEmpty, reason: 'nothing said under an older key or the seed');
      final inbox = CircleKeys.inboxOf(c.seed, maya.id, await laterKeys.inboxSaid(c.seed, KeysSigner(maya)))!;
      expect(laterKeys.take(hers.bySeed(c.seed)!, maya.id, mine.keys!.handOn(mine.bySeed(c.seed)!, inbox)!), isTrue);
      await _until(() => (ear.heard[channel.room] ?? const <Uint8List>[]).isNotEmpty);
      final said = [
        for (final b in ear.heard[channel.room] ?? const <Uint8List>[])
          if (mine.keys!.open(c.seed, channel.key, 'call', b).clear case final clear?) jsonDecode(utf8.decode(clear)) as Map,
      ];
      expect(said.any((m) => m['t'] == 'me' && m['n'] == 'Maya too'), isTrue, reason: 'said once the key came, under it');
    });
  });

  test('someone kicked who came back is still let have the key after the app starts again', () async {
    final app = AppState();
    final owner = NetKeys.generate(), sam = NetKeys.generate();
    final first = Circles.forTest(signer: KeysSigner(owner), route: _Route(_Hub(), owner.id), app: app);
    final c = (await first.make(name: 'Book club'))!;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(await first.kickMember(first.bySeed(c.seed)!, sam.id), isTrue);
    expect(first.mayHaveKey(c.seed, sam.id), isFalse);
    first.heardJoined(first.bySeed(c.seed)!, sam.id, 'Sam', DateTime.now().millisecondsSinceEpoch + 1000);
    expect(first.mayHaveKey(c.seed, sam.id), isTrue);
    await first.clear();
    final again = Circles.forTest(signer: KeysSigner(owner), app: app);
    expect(again.mayHaveKey(c.seed, sam.id), isTrue);
  });

  test('when members last came is trimmed by who came longest ago, not by who was written first', () async {
    final app = AppState();
    final owner = NetKeys.generate();
    final circles = Circles.forTest(signer: KeysSigner(owner), route: _Route(_Hub(), owner.id), app: app);
    final c = (await circles.make(name: 'Big'))!;
    final now = DateTime.now().millisecondsSinceEpoch;
    circles.heardJoined(circles.bySeed(c.seed)!, 'recent', 'R', now);
    for (var i = 0; i < 400; i++) {
      circles.heardJoined(circles.bySeed(c.seed)!, 'm$i', 'M', now - 1000000 + i);
    }
    final kept = (jsonDecode(app.choice('circles_last_join', '{}')) as Map)[c.seed] as Map;
    expect(kept.containsKey('recent'), isTrue);
    expect(kept.containsKey('m0'), isFalse);
    await circles.clear();
  });

  group('with circle keys switched off', () {
    setUp(() => CircleKeys.enabled = false);
    tearDown(() => CircleKeys.enabled = true);

    test('what a build with them on left waiting in a space goes, under the seed\'s key', () async {
      final hub = _Hub();
      final owner = NetKeys.generate(), maya = NetKeys.generate();
      final mine = Circles.forTest(signer: KeysSigner(owner), route: _Route(hub, owner.id));
      addTearDown(mine.clear);
      expect(mine.keys, isNull);
      final c = (await mine.make(name: 'Book club'))!;
      final text = c.spaces.firstWhere((s) => s.kind == SpaceKind.text);
      final channel = c.channelOf(text);
      final store = MemoryHangoutStore()..keepVotes('${channel.chatRoom}:u', jsonEncode([
            {'w': {'t': 'msg', 'id': 'm-left', 'x': 'left waiting', 'at': 1, 'n': 'Maya'}, 'k': true, 'r': false},
          ]));
      final theirs = HangoutRoom(channel: channel, route: _Route(hub, owner.id), name: 'Owner', signer: KeysSigner(owner));
      await theirs.open();
      addTearDown(theirs.close);
      final hers = HangoutRoom(channel: channel, route: _Route(hub, maya.id), name: 'Maya', signer: KeysSigner(maya), store: store);
      expect(hers.circleKeys, isNull);
      await hers.open();
      addTearDown(hers.close);
      await _until(() => theirs.messages.any((m) => m.text == 'left waiting'));
      expect(theirs.messages.map((m) => m.text), contains('left waiting'));
      expect(hers.waitingForKey, isFalse);
    });

    test('an inbox or a banned notice heard in a circle\'s room does nothing', () async {
      final hub = _Hub();
      final owner = NetKeys.generate(), sam = NetKeys.generate();
      final mine = Circles.forTest(signer: KeysSigner(owner), route: _Route(hub, owner.id));
      final his = Circles.forTest(signer: KeysSigner(sam), route: _Route(hub, sam.id));
      addTearDown(mine.clear);
      addTearDown(his.clear);
      final c = (await mine.make(name: 'Book club'))!;
      his.join(_copy(mine.bySeed(c.seed)!));
      await _until(() => his.bySeed(c.seed)?.manifest.isSigned ?? false);
      final ear = _Route(hub, owner.id);
      await ear.join(c.room, c.token);
      final k = CircleKeys.fresh();
      ear.send(c.room, NetCrypto.seal(c.key, utf8.encode(jsonEncode(await k.inboxSaid(c.seed, KeysSigner(owner))))));
      final at = DateTime.now().millisecondsSinceEpoch;
      final sig = NetCrypto.sign(owner, CircleRoom.outMessage(c.seed, sam.id, at));
      ear.send(c.room, NetCrypto.seal(c.key, utf8.encode(jsonEncode({'t': 'out', 'to': sam.id, 'at': at, 'k': NetCrypto.hex(owner.public), 'sig': NetCrypto.hex(sig)}))));
      await _settle(150);
      expect(mine.roomOf(c)!.inboxes, isEmpty);
      expect(his.bySeed(c.seed), isNotNull, reason: 'not put out by a notice the manifest doesn\'t back');
    });
  });
}
