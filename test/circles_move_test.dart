import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/move_statement.dart';
import 'package:ghost_messaging/net/moves.dart';
import 'package:ghost_messaging/voice/voice.dart';

/// Circles when someone starts over with new keys (docs/COMPROMISE_RECOVERY.md, section 6; stage 1, the read side):
/// a member's old id banned and the new one let in, a moved admin asked of the owner, an owner's move taken first seen
/// and the old owner refused after, a competing one freezing the circle, a contested member left alone.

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

Future<void> _until(bool Function() ok, {int seconds = 5}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!ok() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Future<void> _settle([int ms = 60]) => Future<void>.delayed(Duration(milliseconds: ms));

Circle _copy(Circle c) => Circle.fromJson(jsonDecode(jsonEncode(c.toJson())))!;

/// [what] said in [c]'s room by [route], sealed with the seed's key as the room's own business is.
void _sayIn(_Route route, Circle c, Map<String, Object?> what) => route.send(c.room, NetCrypto.seal(c.key, utf8.encode(jsonEncode(what))));

/// What [route] heard in [c]'s room that opens with the seed's key, read.
List<Map<String, dynamic>> _heardIn(_Route route, Circle c) => [
      for (final b in route.heard[c.room] ?? const <Uint8List>[])
        if (NetCrypto.open(c.key, b) case final clear?) (jsonDecode(utf8.decode(clear)) as Map).cast<String, dynamic>(),
    ];

/// The manifest of [from]'s circle under [next], the owner [old] started over as: `om` the move and [old]'s signature
/// handing the circle to [next], the admin list re-signed by [next] one generation up (the write side's, made by hand
/// here). [chain] puts earlier hops before this one.
Future<CircleManifest> _ownerMoved(String seed, CircleManifest from, KeysSigner old, KeysSigner next, {String? name, List<Map<String, Object>> chain = const []}) async {
  final mv = await MoveStatement.make(old, next);
  final sig = await old.sign(CircleManifest.ownerMoveMessage(seed, next.publicKey));
  final owner = NetCrypto.hex(next.publicKey);
  final gv = from.grantsVersion + 1;
  final gs = NetCrypto.hex(await next.sign(CircleManifest.grantsMessage(owner, gv, const {})));
  final hop = CircleManifest.ownerMoveHop(mv, sig);
  final m = CircleManifest(
    owner: owner,
    version: 1,
    name: name ?? from.name,
    hue: from.hue,
    icon: from.icon,
    spaces: from.spaces,
    grantsVersion: gv,
    grantsSig: gs,
    extra: {...from.extra, CircleManifest.ownerMoveField: chain.isEmpty ? hop : [...chain, hop]},
  );
  return m.signedBy(next.id, next.publicKey, next.sign);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  CircleKeys.enabled = true;
  CircleKeys.makes = true;
  CircleKeys.offThread = false;
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null));

  late _Hub hub;
  late KeysSigner owner, maya, mayaNew, sam, thief;
  late Circles mine, copy, hers, his;
  late Circle c;
  late _Route ear;
  final devices = <Circles>[];

  Circles device(KeysSigner who) {
    final d = Circles.forTest(signer: who, route: _Route(hub, who.id));
    devices.add(d);
    return d;
  }

  setUp(() async {
    Moves.instance = Moves();
    hub = _Hub();
    owner = KeysSigner(NetKeys.generate());
    maya = KeysSigner(NetKeys.generate());
    mayaNew = KeysSigner(NetKeys.generate());
    sam = KeysSigner(NetKeys.generate());
    thief = KeysSigner(NetKeys.generate());
    mine = device(owner);
    c = (await mine.make(name: 'Book club'))!;
    // Maya's old identity, on the device someone copied: it stays in the circle, as a thief's copy would.
    copy = device(maya);
    his = device(sam);
    copy.join(_copy(mine.bySeed(c.seed)!));
    his.join(_copy(mine.bySeed(c.seed)!));
    ear = _Route(hub, 'ear');
    await ear.join(c.room, c.token);
    await _until(() => mine.roomOf(c)!.inboxes.length == 2);
    mine.noteSeen(mine.bySeed(c.seed)!, {maya.id: 'Maya Chen', sam.id: 'Sam'});
    his.noteSeen(his.bySeed(c.seed)!, {maya.id: 'Maya Chen'});
  });

  tearDown(() async {
    for (final d in devices) {
      await d.clear();
    }
    devices.clear();
    Moves.instance = Moves();
  });

  /// Maya's new identity comes into the circle (by its link, as the write side will) and says her move there.
  Future<MoveStatement> mayaMoves({bool withWas = true}) async {
    hers = device(mayaNew);
    hers.join(_copy(mine.bySeed(c.seed)!));
    await _until(() => mine.roomOf(c)!.inboxes.keys.any((k) => k.startsWith(mayaNew.id)));
    final mv = await MoveStatement.make(maya, mayaNew);
    final sig = withWas ? await maya.sign(CircleRoom.wasMessage(c.seed, mayaNew.id)) : null;
    hers.roomOf(hers.bySeed(c.seed)!)!.sayMove(mv, sig: sig);
    return mv;
  }

  group('a member', () {
    test('a was carrying the move statement is taken as a move; one whose statement doesn\'t check is read as a bare was, as builds before', () async {
      expect(Moves.instance.retired(maya.id), isFalse);
      await mayaMoves();
      await _until(() => Moves.instance.retired(maya.id));
      expect(Moves.instance.current(maya.id), mayaNew.id);
      await _until(() => his.sameAs(maya.id) == mayaNew.id);
      expect(his.sameAs(maya.id), mayaNew.id, reason: 'a member folds her names');
      expect(his.seenIn(his.bySeed(c.seed)!)[mayaNew.id], 'Maya Chen');

      // A statement changed in transit is no move: the old/new pair beside it is read as builds that know only was do.
      final other = KeysSigner(NetKeys.generate()), next = KeysSigner(NetKeys.generate());
      his.noteSeen(his.bySeed(c.seed)!, {other.id: 'Other'});
      final bad = (await MoveStatement.make(other, next)).toJson()..['t'] = 1;
      final r = _Route(hub, next.id);
      await r.join(c.room, c.token);
      _sayIn(r, c, {'t': 'was', 'mv': bad, 'k': NetCrypto.hex(other.publicKey), 'sig': NetCrypto.hex(await other.sign(CircleRoom.wasMessage(c.seed, next.id)))});
      await _until(() => his.sameAs(other.id) == next.id);
      expect(his.sameAs(other.id), next.id);
      expect(Moves.instance.retired(other.id), isFalse);
      r.leave(c.room);
    });

    test('re-admitted: the old id banned by the owner, her roles carried, and the new key boxed to her new inbox and to none of the old id\'s', () async {
      final reader = CircleRole.make('Reader', perms: {CirclePerm.write});
      expect(await mine.saveRole(mine.bySeed(c.seed)!, reader), isTrue);
      expect(await mine.setRolesOf(mine.bySeed(c.seed)!, maya.id, [reader.id]), isTrue);
      final before = _heardIn(ear, c).length;
      await mayaMoves();
      await _until(() => mine.bySeed(c.seed)!.manifest.removed.contains(maya.id));
      final m = mine.bySeed(c.seed)!.manifest;
      expect(m.removed, contains(maya.id));
      expect(m.removed, isNot(contains(mayaNew.id)));
      expect(m.rolesOf(mayaNew.id).map((r) => r.id), [reader.id], reason: 'her roles go with her');
      expect(mine.sameAs(maya.id), mayaNew.id);
      expect(mine.mayHaveKey(c.seed, mayaNew.id), isTrue);
      expect(mine.mayHaveKey(c.seed, maya.id), isFalse);

      await _until(() => hers.keys!.current(c.seed) != null);
      expect(hers.keys!.current(c.seed)!.epoch, 1, reason: 'her new inbox was handed the new key');
      await _until(() => copy.bySeed(c.seed) == null);
      expect(copy.keys!.current(c.seed), isNull, reason: 'the copied device gets no box');
      final boxes = [
        for (final x in _heardIn(ear, c).skip(before))
          if (x['t'] == 'rk' || x['t'] == 'kb')
            for (final b in (x['x'] as List? ?? const [])) (b as Map)['i'],
      ];
      expect(boxes, contains(mayaNew.id));
      expect(boxes, contains(sam.id));
      expect(boxes, isNot(contains(maya.id)));
      // Once: told of the move again, nothing more is done.
      final v = mine.bySeed(c.seed)!.manifest.version;
      expect(Moves.instance.take(await MoveStatement.make(maya, mayaNew)), MoveTake.repeat);
      expect(await mine.foldMoves(), 0);
      expect(mine.bySeed(c.seed)!.manifest.version, v);
    });

    test('an admin who moved is asked of the owner, not given: the new keys are a member until the owner presses', () async {
      expect(await mine.grantAdmin(mine.bySeed(c.seed)!, maya.id), isTrue);
      await _until(() => his.bySeed(c.seed)!.manifest.granted(maya.id));
      await mayaMoves();
      await _until(() => mine.bySeed(c.seed)!.manifest.removed.contains(maya.id));
      var m = mine.bySeed(c.seed)!.manifest;
      expect(m.granted(maya.id), isFalse);
      expect(m.granted(mayaNew.id), isFalse, reason: 'the grant is the owner\'s to sign, asked, not done');
      final asks = mine.adminAsksIn(mine.bySeed(c.seed)!);
      expect(asks.map((a) => (a.old, a.now)), [(maya.id, mayaNew.id)]);
      expect(mine.adminAskName(asks.single), 'Maya Chen');
      expect(his.adminAsksIn(his.bySeed(c.seed)!), isEmpty, reason: 'only the owner is asked');
      expect(await mine.giveAdminRole(asks.single), isTrue);
      m = mine.bySeed(c.seed)!.manifest;
      expect(m.granted(mayaNew.id), isTrue);
      expect(mine.adminAsksIn(mine.bySeed(c.seed)!), isEmpty);
      await _until(() => hers.bySeed(c.seed)!.manifest.granted(mayaNew.id));
      expect(hers.bySeed(c.seed)!.manifest.canSign(mayaNew.id), isTrue);
    });

    test('a contested move does nothing: neither new id is folded in or let in, and the old id isn\'t banned for it', () async {
      final first = await MoveStatement.make(maya, mayaNew), second = await MoveStatement.make(maya, thief);
      expect(Moves.instance.take(first), MoveTake.first);
      expect(Moves.instance.take(second), MoveTake.contested);
      await mine.foldMoves();
      await _settle();
      final m = mine.bySeed(c.seed)!.manifest;
      expect(m.removed, isEmpty);
      expect(mine.sameAs(maya.id), maya.id);
      expect(mine.seenIn(mine.bySeed(c.seed)!).containsKey(mayaNew.id), isFalse);
      expect(mine.seenIn(mine.bySeed(c.seed)!).containsKey(thief.id), isFalse);
      expect(mine.mayHaveKey(c.seed, mayaNew.id), isFalse);
      expect(mine.mayHaveKey(c.seed, thief.id), isFalse);
      expect(mine.mayHaveKey(c.seed, maya.id), isFalse, reason: 'a move is final: the old id is no one, contested or not');
      expect(mine.adminAsks.value, isEmpty);
    });
  });

  group('the write side (Circles.sayMoved)', () {
    test('a member who starts over says it in every room once, and the owner bans the old id and lets the new one in', () async {
      hers = device(mayaNew);
      hers.join(_copy(mine.bySeed(c.seed)!));
      await _until(() => mine.roomOf(c)!.inboxes.keys.any((k) => k.startsWith(mayaNew.id)));
      final mv = await MoveStatement.make(maya, mayaNew);
      final done = <String>{};
      expect(await hers.sayMoved(maya, mv, done), (told: 1, of: 1));
      expect(done, {c.seed});
      await _until(() => mine.bySeed(c.seed)!.manifest.removed.contains(maya.id));
      expect(mine.mayHaveKey(c.seed, mayaNew.id), isTrue);
      await _until(() => his.sameAs(maya.id) == mayaNew.id);
      final said = _heardIn(ear, c).where((x) => x['t'] == 'was').length;
      expect(said, 1);
      expect(await hers.sayMoved(maya, mv, done), (told: 1, of: 1));
      await _settle();
      expect(_heardIn(ear, c).where((x) => x['t'] == 'was').length, said, reason: 'said once a circle');
    });

    test('an owner who starts over hands the circle to the new keys: admins granted again by the new owner, the old key banned, and a new key it isn\'t given', () async {
      final ownerNew = KeysSigner(NetKeys.generate());
      expect(await mine.grantAdmin(mine.bySeed(c.seed)!, sam.id), isTrue);
      await _until(() => his.bySeed(c.seed)!.manifest.granted(sam.id));
      final theirs = device(ownerNew);
      theirs.join(_copy(mine.bySeed(c.seed)!));
      await _until(() => mine.roomOf(c)!.inboxes.keys.any((k) => k.startsWith(ownerNew.id)));
      final before = _heardIn(ear, c).length;
      final mv = await MoveStatement.make(owner, ownerNew);
      Moves.instance.take(mv);
      expect(await theirs.sayMoved(owner, mv, <String>{}), (told: 1, of: 1));
      expect(theirs.bySeed(c.seed)!.owner, NetCrypto.hex(ownerNew.publicKey));
      await _until(() => his.bySeed(c.seed)!.owner == NetCrypto.hex(ownerNew.publicKey));
      await _until(() => his.bySeed(c.seed)!.manifest.removed.contains(owner.id));
      final m = his.bySeed(c.seed)!.manifest;
      expect(m.ownerId, ownerNew.id);
      expect(m.granted(sam.id), isTrue, reason: 'granted again by the new owner');
      expect(m.removed, contains(owner.id));
      await _until(() => theirs.keys!.current(c.seed) != null);
      final boxes = [
        for (final x in _heardIn(ear, c).skip(before))
          if (x['t'] == 'rk' || x['t'] == 'kb')
            for (final b in (x['x'] as List? ?? const [])) (b as Map)['i'],
      ];
      expect(boxes, isNot(contains(owner.id)), reason: 'the copier holding the old key gets no box');
      // Sam's device, not heard by the new owner's before, has the new key as it asks for it.
      final epoch = theirs.keys!.current(c.seed)!.epoch;
      await _until(() => his.keys!.current(c.seed)?.epoch == epoch);
      expect(his.keys!.current(c.seed)!.epoch, epoch);
      expect(mine.keys!.current(c.seed)?.epoch, isNot(epoch), reason: 'nor does the old owner\'s device');
    });
  });

  group('the owner', () {
    late KeysSigner ownerNew;
    setUp(() => ownerNew = KeysSigner(NetKeys.generate()));

    test('an owner-move is taken first seen; the old owner\'s later manifests are refused at any version; a link from before still joins', () async {
      final link = mine.bySeed(c.seed)!.link;
      final moved = await _ownerMoved(c.seed, his.bySeed(c.seed)!.manifest, owner, ownerNew, name: 'Book club, moved');
      _sayIn(ear, c, {'t': 'circle', 'm': moved.toJson()});
      await _until(() => his.bySeed(c.seed)!.owner == NetCrypto.hex(ownerNew.publicKey));
      final held = his.bySeed(c.seed)!;
      expect(held.owner, NetCrypto.hex(ownerNew.publicKey));
      expect(held.name, 'Book club, moved');
      expect(held.manifest.ownerId, ownerNew.id);
      expect(Moves.instance.current(owner.id), ownerNew.id, reason: 'the statement goes to Moves too');
      expect(Circle.fromJson(jsonDecode(jsonEncode(held.toJson())))?.owner, held.owner, reason: 'kept as the new owner\'s');

      // The old key, at a version and an admin generation far past the new owner's: refused.
      final o = c.manifest.owner;
      const gv = 1000;
      final late = await c.manifest.next(name: 'Taken back', grantsVersion: gv, grantsSig: NetCrypto.hex(await owner.sign(CircleManifest.grantsMessage(o, gv, const {}))), restart: true).signedBy(owner.id, owner.publicKey, owner.sign);
      _sayIn(ear, c, {'t': 'circle', 'm': late.toJson()});
      await _settle();
      expect(his.bySeed(c.seed)!.name, 'Book club, moved');
      expect(his.bySeed(c.seed)!.owner, NetCrypto.hex(ownerNew.publicKey));
      expect(his.join(Circle(seed: c.seed, owner: o, manifest: late)).name, 'Book club, moved', reason: 'nor by any other way in');

      // A device joining by the link from before, which names the old owner, takes the new owner's manifest.
      final dan = KeysSigner(NetKeys.generate());
      final hisNew = device(dan);
      final joined = hisNew.joinLink(link)!;
      expect(joined.owner, o);
      await _until(() => hisNew.bySeed(c.seed)?.owner == NetCrypto.hex(ownerNew.publicKey));
      expect(hisNew.bySeed(c.seed)!.name, 'Book club, moved');

      // The new owner's next change follows as any does.
      final next = await moved.next(name: 'Book club again').signedBy(ownerNew.id, ownerNew.publicKey, ownerNew.sign);
      _sayIn(ear, c, {'t': 'circle', 'm': next.toJson()});
      await _until(() => his.bySeed(c.seed)!.name == 'Book club again');
      expect(his.bySeed(c.seed)!.name, 'Book club again');
    });

    test('a hop that doesn\'t check is no owner-move: a signature for another circle, or a chain that doesn\'t start at the circle\'s owner', () async {
      final other = NetCrypto.hex(NetCrypto.randomBytes(32));
      final wrongCircle = await _ownerMoved(other, c.manifest, owner, ownerNew);
      expect(wrongCircle.ownerMoves(c.seed), isNull);
      expect(c.merged(wrongCircle), isNull);
      final stranger = KeysSigner(NetKeys.generate());
      final notFromOwner = await _ownerMoved(c.seed, c.manifest, stranger, ownerNew);
      expect(notFromOwner.ownerMoves(c.seed), isNotNull);
      expect(notFromOwner.ownerChainFrom(c.owner, c.seed), isNull);
      expect(c.merged(notFromOwner), isNull);
      final good = await _ownerMoved(c.seed, c.manifest, owner, ownerNew);
      expect(c.merged(good)?.owner, NetCrypto.hex(ownerNew.publicKey));
      // Moved twice: a link naming the first owner follows both hops.
      final third = KeysSigner(NetKeys.generate());
      final twice = await _ownerMoved(c.seed, good, ownerNew, third, chain: [(good.extra[CircleManifest.ownerMoveField] as Map).cast<String, Object>()]);
      expect(twice.ownerChainFrom(c.owner, c.seed)?.length, 2);
      expect(c.merged(twice)?.owner, NetCrypto.hex(third.publicKey));
    });

    test('a competing owner-move freezes the circle: no manifest change from either until its person picks', () async {
      final moved = await _ownerMoved(c.seed, his.bySeed(c.seed)!.manifest, owner, ownerNew);
      _sayIn(ear, c, {'t': 'circle', 'm': moved.toJson()});
      await _until(() => his.bySeed(c.seed)!.owner == NetCrypto.hex(ownerNew.publicKey));

      // The copier of the old key makes a move of its own, to a key of theirs.
      final theirs = await _ownerMoved(c.seed, c.manifest, owner, thief, name: 'Thief\'s club');
      _sayIn(ear, c, {'t': 'circle', 'm': theirs.toJson()});
      await _until(() => his.ownerContested(c.seed));
      expect(his.ownerContested(c.seed), isTrue);
      expect(his.ownerClaims(c.seed), [NetCrypto.hex(ownerNew.publicKey), NetCrypto.hex(thief.publicKey)]);
      expect(his.bySeed(c.seed)!.owner, NetCrypto.hex(ownerNew.publicKey), reason: 'nothing switches silently');

      // Neither changes it meanwhile.
      final fromNew = await moved.next(name: 'From the new owner').signedBy(ownerNew.id, ownerNew.publicKey, ownerNew.sign);
      final fromThief = await theirs.next(name: 'From the thief').signedBy(thief.id, thief.publicKey, thief.sign);
      _sayIn(ear, c, {'t': 'circle', 'm': fromNew.toJson()});
      _sayIn(ear, c, {'t': 'circle', 'm': fromThief.toJson()});
      await _settle();
      expect(his.bySeed(c.seed)!.name, 'Book club');

      // Picked, after comparing a safety number: the new owner's changes are taken again, the thief's never.
      expect(his.chooseOwner(c.seed, NetCrypto.hex(ownerNew.publicKey)), isTrue);
      expect(his.ownerContested(c.seed), isFalse);
      final later = await fromNew.next(name: 'Settled').signedBy(ownerNew.id, ownerNew.publicKey, ownerNew.sign);
      _sayIn(ear, c, {'t': 'circle', 'm': later.toJson()});
      await _until(() => his.bySeed(c.seed)!.name == 'Settled');
      expect(his.bySeed(c.seed)!.name, 'Settled');
      final thiefLater = await fromThief.next(name: 'Thief again').signedBy(thief.id, thief.publicKey, thief.sign);
      _sayIn(ear, c, {'t': 'circle', 'm': thiefLater.toJson()});
      await _settle();
      expect(his.ownerContested(c.seed), isFalse);
      expect(his.bySeed(c.seed)!.name, 'Settled');
    });

    test('picking the other claimant puts the circle under them, by the manifest that claimed it', () async {
      final moved = await _ownerMoved(c.seed, his.bySeed(c.seed)!.manifest, owner, ownerNew);
      _sayIn(ear, c, {'t': 'circle', 'm': moved.toJson()});
      await _until(() => his.bySeed(c.seed)!.owner == NetCrypto.hex(ownerNew.publicKey));
      final other = await _ownerMoved(c.seed, c.manifest, owner, thief, name: 'The real one');
      _sayIn(ear, c, {'t': 'circle', 'm': other.toJson()});
      await _until(() => his.ownerContested(c.seed));
      expect(his.chooseOwner(c.seed, NetCrypto.hex(thief.publicKey)), isTrue);
      expect(his.bySeed(c.seed)!.owner, NetCrypto.hex(thief.publicKey));
      expect(his.bySeed(c.seed)!.name, 'The real one');
      final fromNew = await moved.next(name: 'Not taken').signedBy(ownerNew.id, ownerNew.publicKey, ownerNew.sign);
      _sayIn(ear, c, {'t': 'circle', 'm': fromNew.toJson()});
      await _settle();
      expect(his.ownerContested(c.seed), isFalse);
      expect(his.bySeed(c.seed)!.name, 'The real one');
    });
  });
}
