import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/forward_secrecy.dart';
import 'package:ghost_messaging/net/ml_kem.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/net/switchboard.dart';

/// Forward secrecy between friends and between an account's own devices (GMFB-26, lib/net/forward_secrecy.dart,
/// docs/FORWARD_SECRECY.md): the sealing on its own, then switchboards talking over a stand-in for the relay's hub that
/// hands a packet for an id to every device of it that is connected, or keeps it for the first to come.

String _device() => NetCrypto.hex(NetCrypto.randomBytes(16));

/// A clock a test moves on by hand.
class Clock {
  // From now: an envelope carries the real time it was made, which freshness is judged against.
  DateTime t = DateTime.now();
  DateTime now() => t;
  void pass(Duration d) => t = t.add(d);
}

/// One device's forward secrecy with its own stores, as the app keeps them.
class Dev {
  Dev(this.clock, {String? device, MemoryFsStore? secrets}) : device = device ?? _device(), secrets = secrets ?? MemoryFsStore();
  final Clock clock;
  final String device;
  final MemoryFsStore secrets;
  final plain = MemoryFsStore();
  late ForwardSecrecy fs = ForwardSecrecy(device: device, secrets: secrets, plain: plain, now: clock.now);

  /// The app started again: a new ForwardSecrecy reading the same stores.
  Future<ForwardSecrecy> restart() async {
    await fs.flush();
    fs = ForwardSecrecy(device: device, secrets: secrets, plain: plain, now: clock.now);
    await fs.load();
    return fs;
  }
}

/// A secret store that can be made to fail, as an iPhone's Keychain does before its first unlock.
class FlakyStore extends MemoryFsStore {
  bool failReads = false, failWrites = false;
  @override
  Future<String?> read(String name) async {
    if (failReads) throw StateError('locked');
    return super.read(name);
  }

  @override
  Future<void> write(String name, String value) async {
    if (failWrites) throw StateError('locked');
    return super.write(name, value);
  }
}

/// The relay's hub, as far as this needs: a packet for an id goes to every connected device of that id but the one
/// that sent it, or is held for whichever device of it connects first (relay/lib/hub.dart).
class Bus {
  final Map<String, List<BusCarrier>> here = {};
  final Map<String, List<(String, Uint8List)>> held = {};

  /// Every packet carried, by who sent it, for a test to look at or play again.
  final List<Uint8List> carried = [];
}

class BusCarrier implements Carrier {
  BusCarrier(this.bus, this.owner, {this.id = 'hub', this.traits = const CarrierTraits(maxPacket: 64 * 1024, ackWait: Duration(milliseconds: 150))});
  final Bus bus;
  final String owner;
  @override
  final String id;
  @override
  String get name => id;
  @override
  String get about => '';
  @override
  final CarrierTraits traits;
  @override
  final ValueNotifier<CarrierState> state = ValueNotifier(CarrierState.off);
  @override
  String? problem;
  final _arrived = StreamController<Arrived>.broadcast();
  @override
  Stream<Arrived> get arrived => _arrived.stream;

  /// Whatever is sent is dropped while this is set (a packet lost on the way).
  bool lose = false;

  void take(Uint8List packet, {String? from}) => _arrived.add(Arrived(id, packet, from: from));

  @override
  Future<void> start() async {
    state.value = CarrierState.up;
    final list = bus.here[owner] ??= [];
    if (!list.contains(this)) list.add(this);
    for (final h in bus.held.remove(owner) ?? const <(String, Uint8List)>[]) {
      take(h.$2, from: h.$1);
    }
  }

  @override
  Future<void> stop() async {
    state.value = CarrierState.off;
    bus.here[owner]?.remove(this);
  }

  @override
  bool reaches(Peer peer) => true;

  @override
  Future<Handed> send(Peer peer, Uint8List packet) async {
    bus.carried.add(packet);
    if (lose) return Handed.passed;
    final there = [for (final c in bus.here[peer.id] ?? const <BusCarrier>[]) if (!identical(c, this)) c];
    if (there.isEmpty) {
      (bus.held[peer.id] ??= []).add((owner, packet));
      return Handed.held;
    }
    for (final c in there) {
      scheduleMicrotask(() => c.take(packet, from: owner));
    }
    return Handed.passed;
  }
}

class Book implements PeerBook {
  final Map<String, Peer> all = {};
  @override
  Peer? byId(String id) => all[id];
}

/// An account: one identity, the words' key its devices seal copies to each other with, and its devices.
class Account {
  Account(this.name);
  final String name;
  final keys = NetKeys.generate();
  final mineKey = NetCrypto.randomBytes(32);
  String get id => keys.id;
}

/// One device of an account on the bus: its switchboard, its forward secrecy (or none: a build from before), and
/// what reached it.
class Phone {
  Phone(this.account, this.bus, this.clock, {bool fs = true, List<Carrier> extra = const [], MemoryFsStore? secrets}) : dev = Dev(clock, secrets: secrets) {
    hub = BusCarrier(bus, account.id);
    book.all[account.id] = Peer(id: account.id, key: account.mineKey);
    _fs = fs;
    _extra = extra;
  }
  final Account account;
  final Bus bus;
  final Clock clock;
  final Dev dev;
  late final BusCarrier hub;
  final book = Book();
  late final bool _fs;
  late final List<Carrier> _extra;
  late Switchboard board;
  final got = <Received>[];

  Future<Phone> up() async {
    if (_fs) await dev.fs.tryLoad();
    board = Switchboard(me: account.id, peers: book, carriers: [hub, ..._extra], now: clock.now, fs: _fs ? dev.fs : null);
    board.received.listen(got.add);
    await board.start();
    return this;
  }

  /// Knows [other] as a friend: the pair's key from the two identities.
  void befriend(Account other) => book.all[other.id] = Peer(id: other.id, key: NetCrypto.netKey(NetCrypto.conversationKey(account.keys, other.keys.public)!), name: other.name);

  Peer peerOf(Account other) => book.all[other.id]!;
  Peer get mine => book.all[account.id]!;

  Future<Delivery> say(Account to, String words, {String? id}) => board.send(peerOf(to), Envelope(id: id, kind: 'text', body: {'t': words}));

  List<String> get words => [for (final r in got) if (r.envelope.kind == 'text') r.envelope.body['t'] as String];

  /// Starts again, as after the app was closed: a new switchboard, its forward secrecy read from what was kept.
  Future<void> restart() async {
    await board.dispose();
    got.clear();
    if (_fs) await dev.restart();
    board = Switchboard(me: account.id, peers: book, carriers: [hub, ..._extra], now: clock.now, fs: _fs ? dev.fs : null);
    board.received.listen(got.add);
  }
}

bool _isFs(Uint8List packet) => Packet.parse(packet)!.fs;

Future<void> _tick([int ms = 40]) => Future<void>.delayed(Duration(milliseconds: ms));

Future<void> _until(bool Function() ok) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (!ok() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  // Sealing and opening off the screens' isolate is held to in one test below; the rest run inline, for speed.
  ForwardSecrecy.offThread = false;

  group('the sealing', () {
    late Clock clock;
    late Dev a, b1, b2;
    final from = _device(), to = _device();
    late Uint8List pairKey;

    setUp(() async {
      clock = Clock();
      a = Dev(clock);
      b1 = Dev(clock);
      b2 = Dev(clock);
      for (final d in [a, b1, b2]) {
        await d.fs.load();
      }
      pairKey = NetCrypto.randomBytes(32);
    });

    Uint8List sealFor(List<Dev> devices, String words) => ForwardSecrecy.seal(from: from, to: to, pairKey: pairKey, clear: utf8.encode(words), targets: [for (final d in devices) d.fs.bundle!]);

    test('what is sealed for a device opens there, for each device of the account it was sealed for, and nowhere else', () async {
      final sealed = sealFor([b1, b2], 'see you at 7');
      for (final d in [b1, b2]) {
        final o = d.fs.open(from: from, to: to, pairKey: pairKey, payload: sealed);
        expect(o.result, FsResult.opened);
        expect(utf8.decode(o.clear!), 'see you at 7');
      }
      expect(a.fs.open(from: from, to: to, pairKey: pairKey, payload: sealed).result, FsResult.notForThisDevice);
    });

    test('the pair\'s key, who it is from and to, and every byte are part of it', () async {
      final sealed = sealFor([b1], 'hello');
      expect(b1.fs.open(from: from, to: to, pairKey: NetCrypto.randomBytes(32), payload: sealed).result, FsResult.bad, reason: 'another pair\'s key');
      expect(b1.fs.open(from: to, to: from, pairKey: pairKey, payload: sealed).result, FsResult.bad, reason: 'from and to the other way');
      for (final at in [1, 40, 60, sealed.length - 30, sealed.length - 1]) {
        final changed = Uint8List.fromList(sealed)..[at] ^= 1;
        expect(b1.fs.open(from: from, to: to, pairKey: pairKey, payload: changed).result, isNot(FsResult.opened), reason: 'byte $at changed');
      }
      expect(b1.fs.open(from: from, to: to, pairKey: pairKey, payload: sealed.sublist(0, 60)).result, FsResult.bad);
      expect(b1.fs.open(from: from, to: to, pairKey: pairKey, payload: sealed).result, FsResult.opened, reason: 'unchanged, it still opens');
    });

    test('the long-term keys are not enough: neither the pair\'s key alone nor the device again without its kept prekeys opens it', () async {
      final sealed = sealFor([b1], 'what the words alone must not open');
      // Whoever has the account's words has the identity, so the pair's key: the old sealing would open with it.
      expect(NetCrypto.open(pairKey, sealed), isNull);
      expect(NetCrypto.open(pairKey, sealed.sublist(34 + 80)), isNull);
      // The same device's name, the same pair's key, but not the prekeys it kept: a device restored from the words.
      final restored = ForwardSecrecy(device: b1.device, secrets: MemoryFsStore(), plain: MemoryFsStore(), now: clock.now);
      await restored.load();
      expect(restored.open(from: from, to: to, pairKey: pairKey, payload: sealed).result, FsResult.noPrekey);
    });

    test('a one-off key is made for each packet and kept nowhere', () async {
      final writes = b1.secrets.writes + b1.plain.writes + a.secrets.writes + a.plain.writes;
      final one = sealFor([b1], 'same words'), two = sealFor([b1], 'same words');
      expect(one.sublist(1, 34), isNot(two.sublist(1, 34)), reason: 'a new one-off key each time');
      expect(b1.secrets.writes + b1.plain.writes + a.secrets.writes + a.plain.writes, writes, reason: 'sealing keeps nothing');
    });

    test('a new prekey every 6 hours; the old one still opens what was sealed to it until it is deleted, then nothing does', () async {
      final first = b1.fs.bundle!;
      final early = sealFor([b1], 'sealed to the first prekey');
      clock.pass(const Duration(days: 1, minutes: 1));
      expect(b1.fs.due, isTrue);
      await b1.fs.refresh();
      expect(b1.fs.bundle!.prekey, isNot(first.prekey));
      expect(b1.fs.heldPrekeys, contains(first.prekey));
      expect(b1.fs.open(from: from, to: to, pairKey: pairKey, payload: early).result, FsResult.opened);
      final kept = b1.secrets.kept[ForwardSecrecy.secretsName]!;
      expect(kept, contains(first.prekey));
      // Fifteen days after it was made, its private half is gone from memory and from what is kept.
      clock.pass(ForwardSecrecy.keepFor - const Duration(days: 1));
      expect(b1.fs.open(from: from, to: to, pairKey: pairKey, payload: early).result, FsResult.noPrekey, reason: 'past keepFor it is not used even before it is deleted');
      await b1.fs.refresh();
      expect(b1.fs.heldPrekeys, isNot(contains(first.prekey)));
      expect(b1.secrets.kept[ForwardSecrecy.secretsName]!, isNot(contains(first.prekey)));
      final again = await b1.restart();
      expect(again.open(from: from, to: to, pairKey: pairKey, payload: early).result, FsResult.noPrekey);
    });

    test('a new prekey every 6 hours and not before (Matt, 2026-12-05, "Yes, D8 next"; it was a day)', () async {
      expect(ForwardSecrecy.rotateEvery, const Duration(hours: 6));
      final first = b1.fs.bundle!.prekey;
      clock.pass(const Duration(hours: 5, minutes: 59));
      expect(b1.fs.due, isFalse);
      await b1.fs.refresh();
      expect(b1.fs.bundle!.prekey, first);
      clock.pass(const Duration(minutes: 1));
      expect(b1.fs.due, isTrue);
      await b1.fs.refresh();
      expect(b1.fs.bundle!.prekey, isNot(first));
      expect(b1.fs.heldPrekeys, hasLength(2));
    });

    test('a device talking all through keepFor keeps at most about 153 prekeys, under 40 KB with their ML-KEM seeds', () async {
      var most = 0, mostText = 0;
      for (var h = 0; h < 40 * 24; h++) {
        clock.pass(const Duration(hours: 1));
        if (b1.fs.due) await b1.fs.refresh();
        most = max(most, b1.fs.heldPrekeys.length);
        mostText = max(mostText, b1.secrets.kept[ForwardSecrecy.secretsName]!.length);
      }
      final bound = ForwardSecrecy.keepFor.inHours ~/ ForwardSecrecy.rotateEvery.inHours + 1;
      expect(bound, 153);
      expect(most, lessThanOrEqualTo(bound));
      expect(most, greaterThan(bound - 3), reason: 'it does reach about that many');
      expect(mostText, lessThan(40 * 1024));
      // The newest is still offered with its ML-KEM key.
      expect(b1.fs.bundle!.kem, isNotNull);
    });

    test('someone who copied a device\'s secrets opens what was sealed before its next prekey, and nothing sealed after a friend has heard of it', () async {
      final before = sealFor([b1], 'sealed before the copy was 6 hours old');
      final stolen = MemoryFsStore()..kept.addAll(b1.secrets.kept);
      clock.pass(ForwardSecrecy.rotateEvery);
      await b1.fs.refresh();
      // The friend has heard of the new prekey (an envelope from b1 carried it): what it seals now goes to that one.
      final after = sealFor([b1], 'sealed after');
      expect(b1.fs.open(from: from, to: to, pairKey: pairKey, payload: after).result, FsResult.opened);
      final thief = Dev(clock, device: b1.device, secrets: stolen);
      await thief.fs.load();
      expect(thief.fs.open(from: from, to: to, pairKey: pairKey, payload: before).result, FsResult.opened, reason: 'what it copied it holds');
      expect(thief.fs.open(from: from, to: to, pairKey: pairKey, payload: after).result, FsResult.noPrekey);
    });

    test('a packet opened once is a replay after, also once the app has started again', () async {
      final sealed = sealFor([b1], 'once');
      expect(b1.fs.open(from: from, to: to, pairKey: pairKey, payload: sealed).result, FsResult.opened);
      expect(b1.fs.open(from: from, to: to, pairKey: pairKey, payload: sealed).result, FsResult.replay);
      final again = await b1.restart();
      expect(again.open(from: from, to: to, pairKey: pairKey, payload: sealed).result, FsResult.replay);
      expect(again.open(from: from, to: to, pairKey: pairKey, payload: sealFor([b1], 'twice')).result, FsResult.opened, reason: 'the same words sealed again are another packet');
    });

    test('what is heard of others: newer only, never this device\'s own, never far in the future, never past the most devices', () async {
      final peer = NetCrypto.hex(NetCrypto.randomBytes(16));
      expect(a.fs.heard(peer, b1.fs.bundle!.toJson()), isTrue);
      expect(a.fs.heard(peer, b1.fs.bundle!.toJson()), isFalse, reason: 'the same again is nothing new');
      expect(a.fs.heard(peer, a.fs.bundle!.toJson()), isFalse, reason: 'its own');
      expect(a.fs.heard(peer, {'d': 'x', 'p': '00', 'k': '', 'm': 0}), isFalse);
      final future = FsBundle(device: _device(), prekey: '01020304', key: NetKeys.generate().public, made: clock.now().add(const Duration(days: 3)).millisecondsSinceEpoch);
      expect(a.fs.heard(peer, future.toJson()), isFalse);
      final older = FsBundle(device: b1.device, prekey: '01020304', key: NetKeys.generate().public, made: b1.fs.bundle!.made - 1000);
      expect(a.fs.heard(peer, older.toJson()), isFalse);
      expect(a.fs.targets(peer).single.prekey, b1.fs.bundle!.prekey);
      for (var i = 0; i < ForwardSecrecy.mostDevices + 3; i++) {
        a.fs.heard(peer, FsBundle(device: _device(), prekey: '0000000$i', key: NetKeys.generate().public, made: clock.now().millisecondsSinceEpoch + i).toJson());
      }
      expect(a.fs.targets(peer).length, ForwardSecrecy.mostDevices);
      // Kept across a start.
      final again = await a.restart();
      expect(again.targets(peer).length, ForwardSecrecy.mostDevices);
    });

    test('a prekey heard of is sealed to for a week, and not after', () async {
      final peer = NetCrypto.hex(NetCrypto.randomBytes(16));
      a.fs.heard(peer, b1.fs.bundle!.toJson());
      clock.pass(ForwardSecrecy.useFor - const Duration(minutes: 1));
      expect(a.fs.canSealTo(peer), isTrue);
      clock.pass(const Duration(minutes: 2));
      expect(a.fs.canSealTo(peer), isFalse);
    });

    test('signing out deletes it all', () async {
      final peer = NetCrypto.hex(NetCrypto.randomBytes(16));
      b1.fs.heard(peer, a.fs.bundle!.toJson());
      await b1.fs.wipe();
      expect(b1.fs.heldPrekeys, isEmpty);
      expect(b1.secrets.kept[ForwardSecrecy.secretsName], '');
      expect(b1.fs.canSealTo(peer), isFalse);
    });
  });

  group('between friends, through the switchboard', () {
    late Clock clock;
    late Bus bus;
    late Account alice, bob;

    setUp(() {
      clock = Clock();
      bus = Bus();
      alice = Account('Alice');
      bob = Account('Bob');
    });

    Future<Phone> phone(Account who, List<Account> friends, {bool fs = true, List<Carrier> extra = const []}) async {
      final p = Phone(who, bus, clock, fs: fs, extra: extra);
      for (final f in friends) {
        p.befriend(f);
      }
      return p.up();
    }

    test('the first message goes the old way carrying the prekey; the answer brings theirs; from then on it is forward secret', () async {
      final a = await phone(alice, [bob]), b = await phone(bob, [alice]);
      var d = await a.say(bob, 'hi bob');
      expect(d.acked, isTrue);
      expect(_isFs(bus.carried.first), isFalse, reason: 'nothing heard of Bob\'s devices yet');
      expect(b.dev.fs.canSealTo(alice.id), isTrue, reason: 'Alice\'s prekey came with it');
      expect(a.dev.fs.canSealTo(bob.id), isTrue, reason: 'Bob\'s came with his answer');
      final before = bus.carried.length;
      d = await a.say(bob, 'now forward secret');
      expect(d.acked, isTrue);
      expect(_isFs(bus.carried[before]), isTrue);
      await b.say(alice, 'and back');
      await _tick();
      expect(b.words, ['hi bob', 'now forward secret']);
      expect(a.words, ['and back']);
      final kinds = [for (final p in bus.carried.skip(before)) (fs: _isFs(p), ack: !_isFs(p))];
      expect(kinds.where((k) => k.fs).length, 2, reason: 'the two texts');
      expect(kinds.where((k) => !k.fs).length, 2, reason: 'the two answers go the old way: nothing in them to keep');
    });

    test('an old build on one side: everything goes the old way, both ways, and nothing is lost', () async {
      final a = await phone(alice, [bob]), b = await phone(bob, [alice], fs: false);
      for (var i = 0; i < 3; i++) {
        expect((await a.say(bob, 'new to old $i')).acked, isTrue);
        expect((await b.say(alice, 'old to new $i')).acked, isTrue);
      }
      await _tick();
      expect(b.words, ['new to old 0', 'new to old 1', 'new to old 2']);
      expect(a.words, ['old to new 0', 'old to new 1', 'old to new 2']);
      expect(bus.carried.any(_isFs), isFalse);
      expect(a.dev.fs.canSealTo(bob.id), isFalse);
    });

    test('lost and out of order: each packet opens on its own', () async {
      final a = await phone(alice, [bob]), b = await phone(bob, [alice]);
      await a.say(bob, 'warm up');
      await b.hub.stop();
      // Bob away: three are held, then the middle one is lost, and the others come last first.
      for (final w in ['one', 'two', 'three']) {
        await a.say(bob, w);
      }
      final held = bus.held.remove(bob.id)!;
      expect(held.map((h) => _isFs(h.$2)), everyElement(isTrue));
      await b.hub.start();
      b.hub.take(held[2].$2);
      b.hub.take(held[0].$2);
      await _tick();
      expect(b.words, ['warm up', 'three', 'one']);
    });

    test('a prekey rotated meanwhile: what was sealed to the old one still opens; what comes after is sealed to the new one', () async {
      final a = await phone(alice, [bob]), b = await phone(bob, [alice]);
      await a.say(bob, 'warm up');
      final old = b.dev.fs.bundle!.prekey;
      await b.hub.stop();
      await a.say(bob, 'sealed to the old prekey');
      clock.pass(const Duration(days: 2));
      await b.dev.fs.refresh();
      expect(b.dev.fs.bundle!.prekey, isNot(old));
      await b.hub.start();
      await _tick();
      expect(b.words, contains('sealed to the old prekey'));
      await b.say(alice, 'my new prekey goes with this');
      await _tick();
      expect(a.dev.fs.targets(bob.id).single.prekey, b.dev.fs.bundle!.prekey);
    });

    test('a replayed packet is answered but not passed on, also after the app started again', () async {
      final a = await phone(alice, [bob]), b = await phone(bob, [alice]);
      await a.say(bob, 'warm up');
      final before = bus.carried.length;
      await a.say(bob, 'pay me 5');
      final packet = bus.carried[before];
      expect(_isFs(packet), isTrue);
      await _tick();
      b.hub.take(packet);
      await _tick();
      expect(b.words.where((w) => w == 'pay me 5').length, 1);
      await b.restart();
      await b.board.start();
      b.hub.take(packet);
      await _tick();
      expect(b.words, isEmpty, reason: 'the switchboard forgot it, the prekey\'s record did not');
    });

    test('silence past a week: the prekey heard is stale, so one goes the old way, and its answer makes the next forward secret', () async {
      final a = await phone(alice, [bob]), b = await phone(bob, [alice]);
      await a.say(bob, 'warm up');
      clock.pass(ForwardSecrecy.useFor + const Duration(hours: 1));
      await b.dev.fs.refresh();
      final before = bus.carried.length;
      await a.say(bob, 'after a long time');
      expect(_isFs(bus.carried[before]), isFalse);
      await a.say(bob, 'and again');
      await _tick();
      expect(bus.carried.skip(before + 2).where((p) => Packet.parse(p)!.from == alice.id).any(_isFs), isTrue);
      expect(b.words, ['warm up', 'after a long time', 'and again']);
    });

    test('a route that carries only small packets takes the old sealing, with no prekey', () async {
      final smsA = BusCarrier(bus, alice.id, id: 'sms', traits: const CarrierTraits(maxPacket: 133, maxParts: 8, metered: true, live: false));
      final smsB = BusCarrier(bus, bob.id, id: 'sms', traits: const CarrierTraits(maxPacket: 133, maxParts: 8, metered: true, live: false));
      final a = await phone(alice, [bob], extra: [smsA]);
      await phone(bob, [alice], extra: [smsB]);
      await a.say(bob, 'warm up');
      final before = bus.carried.length;
      await a.board.send(a.peerOf(bob), Envelope(kind: 'call', body: {'r': 1}), metered: true, only: {'sms'});
      final sent = bus.carried.skip(before).toList();
      expect(sent, hasLength(1), reason: 'one data text');
      expect(_isFs(sent.single), isFalse);
      expect(sent.single.length, lessThanOrEqualTo(133));
    });
  });

  group('one account on several devices', () {
    late Clock clock;
    late Bus bus;
    late Account alice, bob;

    setUp(() {
      clock = Clock();
      bus = Bus();
      alice = Account('Alice');
      bob = Account('Bob');
    });

    Future<Phone> phone(Account who, List<Account> friends, {bool fs = true}) async {
      final p = Phone(who, bus, clock, fs: fs);
      for (final f in friends) {
        p.befriend(f);
      }
      return p.up();
    }

    test('a packet for an account opens on each of its devices that has offered a prekey', () async {
      final a = await phone(alice, [bob]);
      final phoneB = await phone(bob, [alice]), macB = await phone(bob, [alice]);
      await phoneB.say(alice, 'from the phone');
      await macB.say(alice, 'from the mac');
      await _tick();
      expect(a.dev.fs.targets(bob.id).map((t) => t.device).toSet(), {phoneB.dev.device, macB.dev.device});
      final before = bus.carried.length;
      await a.say(bob, 'to both');
      await _tick();
      expect(_isFs(bus.carried[before]), isTrue);
      expect(phoneB.words, contains('to both'));
      expect(macB.words, contains('to both'));
    });

    test('held for an account while it is away: whichever of its devices comes first opens it', () async {
      final a = await phone(alice, [bob]);
      final phoneB = await phone(bob, [alice]), macB = await phone(bob, [alice]);
      await phoneB.say(alice, 'p');
      await macB.say(alice, 'm');
      await _tick();
      await phoneB.hub.stop();
      await macB.hub.stop();
      expect((await a.say(bob, 'kept for bob')).handed, Handed.held);
      await macB.hub.start();
      await _tick();
      expect(macB.words, contains('kept for bob'));
      expect(phoneB.words, isNot(contains('kept for bob')), reason: 'the relay gave it to the first device to come (GMFB-21 copies take it on)');
    });

    test('a device the sender has not heard of yet answers with its prekey, and the next try reaches it', () async {
      final a = await phone(alice, [bob]);
      final phoneB = await phone(bob, [alice]);
      await phoneB.say(alice, 'p');
      await _tick();
      await phoneB.hub.stop();
      final windowsB = await phone(bob, [alice]);
      // Sealed for the phone alone; the new device can't open it, answers with its prekey, and the switchboard sends it
      // again at once, sealed for it too: answered within the same wait.
      final first = await a.say(bob, 'are you there', id: 'aaaaaaaaaaaaaaaa');
      await _tick();
      expect(a.dev.fs.targets(bob.id).map((t) => t.device), contains(windowsB.dev.device), reason: 'its prekey came back');
      expect(first.acked, isTrue);
      expect(windowsB.words, ['are you there']);
      expect(a.board.unanswered, 0);
    });

    test('copies to the account\'s own devices (GMFB-21) are forward secret too, once the devices have heard of each other', () async {
      final phoneB = await phone(bob, []), macB = await phone(bob, []);
      expect((await phoneB.board.send(phoneB.mine, Envelope(kind: 'mine', body: {'t': 'copy one'}))).acked, isTrue);
      await _tick();
      expect(macB.got.single.envelope.body['t'], 'copy one');
      expect(_isFs(bus.carried.first), isFalse, reason: 'nothing heard of the mac yet');
      expect(phoneB.dev.fs.targets(bob.id).single.device, macB.dev.device, reason: 'the mac\'s answer said its prekey');
      final before = bus.carried.length;
      await phoneB.board.send(phoneB.mine, Envelope(kind: 'mine', body: {'t': 'copy two'}));
      await _tick();
      expect(_isFs(bus.carried[before]), isTrue);
      expect(macB.got.map((r) => r.envelope.body['t']), ['copy one', 'copy two']);
      // Not opened by the words' key, which is what sealed copies until now.
      expect(NetCrypto.open(bob.mineKey, Packet.parse(bus.carried[before])!.payload), isNull);
    });

    test('an old build on one of the account\'s devices goes on with the old sealing for copies to it', () async {
      final phoneB = await phone(bob, []), oldMac = await phone(bob, [], fs: false);
      for (final t in ['one', 'two']) {
        await phoneB.board.send(phoneB.mine, Envelope(kind: 'mine', body: {'t': t}));
      }
      await _tick();
      expect(oldMac.got.map((r) => r.envelope.body['t']), ['one', 'two']);
      expect(bus.carried.any(_isFs), isFalse);
    });
    test('a call ringing (not sent again by Friends) reaches a device the sender had not heard of, the only one online', () async {
      final a = await phone(alice, [bob]);
      final phoneB = await phone(bob, [alice]);
      await phoneB.say(alice, 'p');
      await _tick();
      await phoneB.hub.stop();
      final macB = await phone(bob, [alice]);
      final d = await a.board.send(a.peerOf(bob), Envelope(kind: 'voice', body: {'t': 'call', 'i': 'c1'}), urgent: true);
      await _tick(80);
      expect(macB.got.where((r) => r.envelope.kind == 'voice').length, 1, reason: 'sent again by the switchboard, sealed for the mac too');
      expect(d.sent, isTrue);
      expect(a.board.unanswered, 0);
    });

    /// Bob's phone and Mac, each having heard of the other (a copy each way), and Alice having heard of the phone
    /// only: the Mac is new to her.
    Future<(Phone, Phone, Phone)> phoneAndNewMac() async {
      final a = await phone(alice, [bob]);
      final phoneB = await phone(bob, [alice]);
      await phoneB.say(alice, 'p');
      await _tick();
      final macB = await phone(bob, [alice]);
      await macB.board.send(macB.mine, Envelope(kind: 'mine', body: {'t': 'mac copy'}));
      await phoneB.board.send(phoneB.mine, Envelope(kind: 'mine', body: {'t': 'phone copy'}));
      await _tick();
      expect(macB.dev.fs.devicesOf(bob.id), {phoneB.dev.device});
      return (a, phoneB, macB);
    }

    test('a device that can\'t open a packet passes it on, still sealed, to its own account: the sleeping phone opens it later', () async {
      final (a, phoneB, macB) = await phoneAndNewMac();
      await phoneB.hub.stop();
      // Nothing is sent again here (no answer wanted): only the passing on can bring it to the phone.
      await a.board.send(a.peerOf(bob), Envelope(kind: 'group', body: {'g': 'x', 'do': 'text', 't': 'for the group'}, ack: false));
      await _tick(80);
      expect(macB.got.where((r) => r.envelope.kind == 'group'), isEmpty);
      final held = bus.held[bob.id]!;
      expect(held, hasLength(1), reason: 'passed on to Bob\'s own name, held for his phone');
      expect(Packet.parse(held.single.$2)!.passed, isTrue, reason: 'marked as passed on');
      await phoneB.hub.start();
      await _tick(80);
      expect(phoneB.got.where((r) => r.envelope.kind == 'group').single.envelope.body['t'], 'for the group');
    });

    test('passing on: whenever another device is named, not one that names only this one, never a stranger\'s say-so, and not without limit', () async {
      final (a, phoneB, macB) = await phoneAndNewMac();
      await phoneB.hub.stop();
      final key = a.peerOf(bob).key!;
      final stranger = Dev(clock);
      await stranger.fs.load();
      Uint8List forged(List<FsBundle> to, {bool passed = false}) => Packet.wrap(from: alice.id, sealed: true, fs: true, passed: passed, payload: ForwardSecrecy.seal(from: alice.id, to: bob.id, pairKey: key, clear: Envelope(kind: 'x', ack: false).encode(), targets: to));
      // Naming only the mac itself (under a prekey it lost): nobody else to pass it to.
      final macOnly = FsBundle(device: macB.dev.device, prekey: '00000001', key: NetKeys.generate().public, made: clock.now().millisecondsSinceEpoch);
      macB.hub.take(forged([macOnly]), from: alice.id);
      await _tick();
      expect(bus.held[bob.id], isNull);
      // Passed on by another device of Bob's (flag 8, from Bob): not passed on again by this one.
      macB.hub.take(forged([phoneB.dev.fs.bundle!], passed: true), from: bob.id);
      await _tick();
      expect(bus.held[bob.id], isNull);
      // Claiming to be Alice's while the hub says someone else sent it: dropped.
      macB.hub.take(forged([phoneB.dev.fs.bundle!]), from: stranger.device);
      await _tick();
      expect(bus.held[bob.id], isNull);
      // Naming a device the mac has never heard of (the phone, after a week away, is forgotten): still passed on.
      macB.hub.take(forged([stranger.fs.bundle!]), from: alice.id);
      await _tick();
      expect(bus.held[bob.id], hasLength(1));
      bus.held.remove(bob.id);
      // At most passOnBytes a window.
      for (var i = 0; i < 400; i++) {
        macB.hub.take(Packet.wrap(from: alice.id, sealed: true, fs: true, payload: ForwardSecrecy.seal(from: alice.id, to: bob.id, pairKey: key, clear: List.filled(1000, i % 256), targets: [phoneB.dev.fs.bundle!])), from: alice.id);
      }
      await _tick(300);
      final bytes = bus.held[bob.id]!.fold<int>(0, (n, h) => n + h.$2.length);
      expect(bytes, lessThanOrEqualTo(Switchboard.passOnBytes + 4096));
    });

    test('handed back what it passed on (alone online, an old relay): put back on the account three times in all, across restarts', () async {
      final (a, phoneB, macB) = await phoneAndNewMac();
      await phoneB.hub.stop();
      final key = a.peerOf(bob).key!;
      final real = Packet.wrap(from: alice.id, sealed: true, fs: true, payload: ForwardSecrecy.seal(from: alice.id, to: bob.id, pairKey: key, clear: Envelope(kind: 'x', ack: false).encode(), targets: [phoneB.dev.fs.bundle!]));
      macB.hub.take(real, from: alice.id);
      await _tick();
      expect(bus.held[bob.id], hasLength(1));
      // The mac comes back alone three times: each time the relay hands it back, and it is put back.
      for (var i = 0; i < 2; i++) {
        await macB.restart();
        await macB.board.start();
        await _tick();
        expect(bus.held[bob.id], hasLength(1), reason: 'put back on Bob\'s name (time ${i + 2})');
      }
      await macB.restart();
      await macB.board.start();
      await _tick();
      expect(bus.held[bob.id] ?? const [], isEmpty, reason: 'three times in all, then let go');
      // The phone, had it come in time, would have opened it: the same packet passed on reaches it.
      macB.hub.take(real, from: alice.id);
      await _tick();
      expect(bus.held[bob.id] ?? const [], isEmpty, reason: 'the same packet again is not passed on again');
    });

    test('a device whose forward secrecy hasn\'t loaded says which it is: only it gets an old copy, until it offers a prekey; it passes on too', () async {
      final a = await phone(alice, [bob]);
      final phoneB = await phone(bob, [alice]);
      await phoneB.say(alice, 'p');
      await a.say(bob, 'warm');
      await _tick();
      final locked = FlakyStore()..failReads = true;
      final ipad = await Phone(bob, bus, clock, secrets: locked).up();
      ipad.befriend(alice);
      await a.board.send(a.peerOf(bob), Envelope(kind: 'voice', body: {'t': 'call', 'i': 'c7'}));
      await _tick(150);
      expect(ipad.got.where((r) => r.envelope.kind == 'voice').length, 1, reason: 'its old copy');
      expect(phoneB.got.where((r) => r.envelope.kind == 'voice').length, 1, reason: 'once, though it came twice');
      expect(a.dev.fs.needsOld(bob.id), isTrue);
      final before = bus.carried.length;
      await a.say(bob, 'still forward secret for the phone');
      final sent = bus.carried.skip(before).where((p) => Packet.parse(p)!.from == alice.id).toList();
      expect(sent.any(_isFs), isTrue, reason: 'the phone still gets it forward secret');
      expect(sent.any((p) => !_isFs(p)), isTrue, reason: 'the iPad an old copy');
      // The iPad unlocks and offers a prekey: no more old copies.
      locked.failReads = false;
      expect(await ipad.dev.fs.tryLoad(), isTrue);
      await ipad.say(alice, 'unlocked');
      await _tick();
      expect(a.dev.fs.needsOld(bob.id), isFalse);
      // And while locked, a packet it couldn't open was passed on for the phone.
      await phoneB.hub.stop();
      await ipad.hub.stop();
      locked.failReads = true;
      final ipad2 = await Phone(bob, bus, clock, secrets: locked).up();
      ipad2.befriend(alice);
      bus.held.remove(bob.id);
      final key = a.peerOf(bob).key!;
      ipad2.hub.take(Packet.wrap(from: alice.id, sealed: true, fs: true, payload: ForwardSecrecy.seal(from: alice.id, to: bob.id, pairKey: key, clear: Envelope(kind: 'x', ack: false).encode(), targets: [phoneB.dev.fs.bundle!])), from: alice.id);
      await _tick();
      expect(bus.held[bob.id]?.where((h) => Packet.parse(h.$2)!.passed), isNotEmpty);
    });

    test('the worker isolate: one that hangs or dies doesn\'t stop anything, and a failed start isn\'t kept', () async {
      ForwardSecrecy.offThread = true;
      ForwardSecrecy.debugWorkerJobFor = const Duration(milliseconds: 300);
      addTearDown(() {
        ForwardSecrecy.offThread = false;
        ForwardSecrecy.debugWorkerHangs = false;
        ForwardSecrecy.debugFailWorkerStarts = 0;
        ForwardSecrecy.debugWorkerJobFor = const Duration(seconds: 5);
        ForwardSecrecy.stopWorker();
      });
      final b = Dev(clock);
      await b.fs.load();
      final key = NetCrypto.randomBytes(32), from = _device(), to = _device();
      // A start that fails: done here instead, and the next call starts one.
      ForwardSecrecy.debugFailWorkerStarts = 1;
      final one = await ForwardSecrecy.sealAway(from: from, to: to, pairKey: key, clear: [1], targets: [b.fs.bundle!]);
      expect(b.fs.open(from: from, to: to, pairKey: key, payload: one).result, FsResult.opened);
      expect(ForwardSecrecy.debugWorkerHeld, isFalse, reason: 'the failed start is not kept');
      await ForwardSecrecy.sealAway(from: from, to: to, pairKey: key, clear: [2], targets: [b.fs.bundle!]);
      expect(ForwardSecrecy.debugWorkerHeld, isTrue);
      // Killed: everything waiting fails over to here, and the next job starts another.
      ForwardSecrecy.debugKillWorker();
      await _tick(100);
      expect(ForwardSecrecy.debugWorkerHeld, isFalse, reason: 'its end was heard, and it was let go');
      final two = await ForwardSecrecy.sealAway(from: from, to: to, pairKey: key, clear: [3], targets: [b.fs.bundle!]);
      expect((await b.fs.openAway(from: from, to: to, pairKey: key, payload: two)).result, FsResult.opened);
      // One that answers nothing: each job gives up after its time and is done here, in order.
      ForwardSecrecy.stopWorker();
      ForwardSecrecy.debugWorkerHangs = true;
      final three = await ForwardSecrecy.sealAway(from: from, to: to, pairKey: key, clear: [4], targets: [b.fs.bundle!]);
      final o = await b.fs.openAway(from: from, to: to, pairKey: key, payload: three);
      expect(o.result, FsResult.opened);
      expect(o.clear, [4]);
    });

    test('through a hung worker, what arrives still arrives, in order', () async {
      ForwardSecrecy.offThread = true;
      ForwardSecrecy.debugWorkerJobFor = const Duration(milliseconds: 200);
      ForwardSecrecy.debugWorkerHangs = true;
      addTearDown(() {
        ForwardSecrecy.offThread = false;
        ForwardSecrecy.debugWorkerHangs = false;
        ForwardSecrecy.debugWorkerJobFor = const Duration(seconds: 5);
        ForwardSecrecy.stopWorker();
      });
      final a = await phone(alice, [bob]);
      final b = await phone(bob, [alice]);
      await a.say(bob, 'warm');
      await _tick();
      for (var i = 0; i < 3; i++) {
        await a.board.send(a.peerOf(bob), Envelope(kind: 'text', body: {'t': '$i'}, ack: false));
      }
      await _until(() => b.words.length == 4);
      expect(b.words, ['warm', '0', '1', '2']);
    });

    test('an old build on the account, before 2026-12-20: once it is heard from, what goes to the account is sealed the old way so it can read it', () async {
      final until = ForwardSecrecy.oldBuildsCopiedUntil;
      ForwardSecrecy.oldBuildsCopiedUntil = DateTime.now().add(const Duration(days: 30));
      addTearDown(() => ForwardSecrecy.oldBuildsCopiedUntil = until);
      final a = await phone(alice, [bob]);
      final phoneB = await phone(bob, [alice]), oldTablet = await phone(bob, [alice], fs: false);
      await phoneB.say(alice, 'from the phone');
      await _tick();
      expect(a.dev.fs.canSealTo(bob.id), isTrue);
      await oldTablet.say(alice, 'from the tablet');
      await _tick();
      expect(a.dev.fs.needsOld(bob.id), isTrue);
      final before = bus.carried.length;
      await a.say(bob, 'to everyone of bob\'s');
      await _tick();
      expect(_isFs(bus.carried[before]), isFalse);
      expect(oldTablet.words, contains('to everyone of bob\'s'));
      expect(phoneB.words, contains('to everyone of bob\'s'));
      // And the phone's copies to its own devices, once the tablet has sent one of its own.
      await oldTablet.board.send(oldTablet.mine, Envelope(kind: 'mine', body: {'t': 'tablet copy'}));
      await _tick();
      final mark = bus.carried.length;
      await phoneB.board.send(phoneB.mine, Envelope(kind: 'mine', body: {'t': 'phone copy'}));
      await _tick();
      expect(_isFs(bus.carried[mark]), isFalse);
      expect(oldTablet.got.map((r) => r.envelope.body['t']), contains('phone copy'));
      // A week without hearing it: forward secret again.
      clock.pass(ForwardSecrecy.oldDeviceFor + const Duration(hours: 1));
      expect(a.dev.fs.needsOld(bob.id), isFalse);
    });

    test('a replayed old packet with no prekey doesn\'t turn forward secrecy off', () async {
      final until = ForwardSecrecy.oldBuildsCopiedUntil;
      ForwardSecrecy.oldBuildsCopiedUntil = DateTime.now().add(const Duration(days: 30));
      addTearDown(() => ForwardSecrecy.oldBuildsCopiedUntil = until);
      final a = await phone(alice, [bob]);
      final phoneB = await phone(bob, [alice]), oldTablet = await phone(bob, [alice], fs: false);
      await phoneB.say(alice, 'p');
      await _tick();
      final mark = bus.carried.length;
      await oldTablet.say(alice, 'from the tablet');
      await _tick();
      final old = bus.carried[mark];
      // Alice starts with a clean slate (as if a week had gone by), and the old packet is played to her again later.
      await a.dev.fs.wipe();
      await a.dev.fs.load();
      await phoneB.say(alice, 'p again');
      await _tick();
      clock.pass(const Duration(minutes: 30));
      await a.restart();
      await a.board.start();
      a.hub.take(old, from: bob.id);
      await _tick();
      expect(a.dev.fs.needsOld(bob.id), isFalse, reason: 'its time is half an hour gone: not fresh');
      // And not fresh in the same run either: the same envelope id twice.
      clock.t = DateTime.now();
      a.hub.take(old, from: bob.id);
      await _tick();
      expect(a.dev.fs.needsOld(bob.id), isFalse, reason: 'seen before');
    });

    // D9 (Matt, 2026-12-06, picked "2026-12-20"): no old-sealed copy for a build from before forward secrecy from then.
    test('an old build on the account, from 2026-12-20: it gets no old copy, the account\'s other devices forward secret only', () async {
      expect(ForwardSecrecy.oldBuildsCopiedUntil, DateTime.utc(2026, 12, 20), reason: 'as it ships');
      final until = ForwardSecrecy.oldBuildsCopiedUntil;
      ForwardSecrecy.oldBuildsCopiedUntil = DateTime.now().subtract(const Duration(days: 1));
      addTearDown(() => ForwardSecrecy.oldBuildsCopiedUntil = until);
      final a = await phone(alice, [bob]);
      final phoneB = await phone(bob, [alice]), oldTablet = await phone(bob, [alice], fs: false);
      await phoneB.say(alice, 'from the phone');
      await _tick();
      await oldTablet.say(alice, 'from the tablet');
      await _tick();
      expect(a.words, contains('from the tablet'), reason: 'what it sends is still read');
      expect(a.dev.fs.needsOld(bob.id), isFalse);
      final before = bus.carried.length;
      await a.say(bob, 'forward secret only');
      await _tick();
      expect(_isFs(bus.carried[before]), isTrue, reason: 'no old-sealed copy first');
      expect(phoneB.words, contains('forward secret only'));
      expect(oldTablet.words, isNot(contains('forward secret only')));
    });

    test('from 2026-12-20, a friend with only a build from before, no device of theirs offering a prekey, is still sent the old way', () async {
      final until = ForwardSecrecy.oldBuildsCopiedUntil;
      ForwardSecrecy.oldBuildsCopiedUntil = DateTime.now().subtract(const Duration(days: 1));
      addTearDown(() => ForwardSecrecy.oldBuildsCopiedUntil = until);
      final a = await phone(alice, [bob]);
      final oldB = await phone(bob, [alice], fs: false);
      await oldB.say(alice, 'old only');
      await _tick();
      expect(a.words, contains('old only'));
      final before = bus.carried.length;
      await a.say(bob, 'still reaches you');
      await _tick();
      expect(_isFs(bus.carried[before]), isFalse);
      expect(oldB.words, contains('still reaches you'));
    });

    test('a device of theirs gone quiet is forgotten past a week; the rest still get forward secrecy', () async {
      final a = await phone(alice, [bob]);
      final phoneB = await phone(bob, [alice]), macB = await phone(bob, [alice]);
      await phoneB.say(alice, 'p');
      await macB.say(alice, 'm');
      await _tick();
      await macB.hub.stop();
      clock.pass(const Duration(days: 4));
      await phoneB.dev.fs.refresh();
      await phoneB.say(alice, 'still here');
      await _tick();
      clock.pass(const Duration(days: 4));
      expect(a.dev.fs.targets(bob.id).map((t) => t.device), [phoneB.dev.device], reason: 'the mac, silent eight days, is forgotten');
      expect(a.dev.fs.needsOld(bob.id), isFalse);
      final before = bus.carried.length;
      await a.say(bob, 'forward secret still');
      expect(_isFs(bus.carried[before]), isTrue);
    });

    test('in order: what comes is handled one after another, even opened on the worker isolate', () async {
      ForwardSecrecy.offThread = true;
      addTearDown(() {
        ForwardSecrecy.offThread = false;
        ForwardSecrecy.stopWorker();
      });
      final a = await phone(alice, [bob]);
      final b = await phone(bob, [alice]);
      await a.say(bob, 'warm');
      await _tick();
      // A forward-secret packet (opened on the worker) then one sealed the old way (opened at once): handled in the
      // order they came, not the quicker first.
      final key = a.peerOf(bob).key!;
      Uint8List fsText(String t) => Packet.wrap(from: alice.id, sealed: true, fs: true, payload: ForwardSecrecy.seal(from: alice.id, to: bob.id, pairKey: key, clear: Envelope(kind: 'text', body: {'t': t}, ack: false).encode(), targets: [b.dev.fs.bundle!]));
      Uint8List oldText(String t) => Packet.wrap(from: alice.id, sealed: true, payload: NetCrypto.seal(key, Envelope(kind: 'text', body: {'t': t}, ack: false).encode()));
      for (var i = 0; i < 10; i++) {
        b.hub.take(i.isEven ? fsText('$i') : oldText('$i'), from: alice.id);
      }
      await _until(() => b.words.length == 11);
      expect(b.words.skip(1), [for (var i = 0; i < 10; i++) '$i']);
    });

    test('a ring that has stopped ringing, or was called off, is not sent again', () async {
      final a = await phone(alice, [bob]);
      final phoneB = await phone(bob, [alice]);
      await phoneB.say(alice, 'p');
      await _tick();
      await phoneB.hub.stop();
      final macB = await phone(bob, [alice]);
      a.hub.lose = true;
      await a.board.send(a.peerOf(bob), Envelope(kind: 'voice', body: {'t': 'call', 'i': 'old'}, at: DateTime.now().millisecondsSinceEpoch - 60000));
      await a.board.send(a.peerOf(bob), Envelope(kind: 'voice', body: {'t': 'call', 'i': 'off'}));
      await a.board.send(a.peerOf(bob), Envelope(kind: 'voice', body: {'t': 'cancel', 'i': 'off'}));
      a.hub.lose = false;
      // The mac asks: only the cancel goes again.
      await macB.board.send(macB.peerOf(alice), Envelope(kind: Switchboard.fsAsk, ack: false));
      await _tick(100);
      expect([for (final r in macB.got) if (r.envelope.kind == 'voice') r.envelope.body['t']], ['cancel']);
    });

    test('a new prekey is never offered before the secret store has it', () async {
      final store = FlakyStore();
      final d = Dev(clock, secrets: store);
      await d.fs.load();
      final first = d.fs.bundle!.prekey;
      store.failWrites = true;
      clock.pass(const Duration(days: 2));
      await expectLater(d.fs.refresh(), throwsA(isA<StateError>()));
      expect(d.fs.bundle!.prekey, first, reason: 'the one that could not be kept is not offered');
      store.failWrites = false;
      await d.fs.refresh();
      expect(d.fs.bundle!.prekey, isNot(first));
      expect(store.kept[ForwardSecrecy.secretsName], contains(d.fs.bundle!.prekey));
    });

    test('sealing and opening on an isolate of their own give the same bytes back', () async {
      ForwardSecrecy.offThread = true;
      addTearDown(() => ForwardSecrecy.offThread = false);
      final b = Dev(clock);
      await b.fs.load();
      final key = NetCrypto.randomBytes(32), from = _device(), to = _device();
      final sealed = await ForwardSecrecy.sealAway(from: from, to: to, pairKey: key, clear: utf8.encode('away'), targets: [b.fs.bundle!]);
      final o = await b.fs.openAway(from: from, to: to, pairKey: key, payload: sealed);
      expect(o.result, FsResult.opened);
      expect(utf8.decode(o.clear!), 'away');
      expect((await b.fs.openAway(from: from, to: to, pairKey: key, payload: sealed)).result, FsResult.replay);
    });
  });

  // ML-KEM-768 beside P-256 (docs/POST_QUANTUM.md; Matt, 2026-12-05: "Design it and offer it in settings as an
  // encryption method explain the extra cost").
  group('post-quantum', () {
    late Clock clock;
    late Bus bus;
    late Account alice, bob;
    final aliceId = _device(), bobId = _device();

    setUp(() {
      clock = Clock();
      bus = Bus();
      alice = Account('Alice');
      bob = Account('Bob');
    });

    Future<Phone> phone(Account who, List<Account> friends, {bool pq = false}) async {
      final p = Phone(who, bus, clock);
      p.dev.fs.wantsPq = pq;
      for (final f in friends) {
        p.befriend(f);
      }
      return p.up();
    }

    Future<Dev> dev({bool pq = false}) async {
      final d = Dev(clock);
      d.fs.wantsPq = pq;
      await d.fs.load();
      return d;
    }

    bool isPq(Uint8List packet) {
      final p = Packet.parse(packet)!;
      return p.fs && p.payload.first == 0;
    }

    test('sealed post-quantum it opens on each device it was sealed for and nowhere else, 1,088 bytes a device bigger, and starts with a zero a build from before reads as no devices', () async {
      final a = await dev(), b1 = await dev(), b2 = await dev();
      final key = NetCrypto.randomBytes(32), from = _device(), to = _device();
      final targets = [b1.fs.bundle!, b2.fs.bundle!];
      final sealed = ForwardSecrecy.seal(from: from, to: to, pairKey: key, clear: utf8.encode('see you at 7'), targets: targets, pq: true);
      expect(sealed.sublist(0, 3), [0, ForwardSecrecy.pqScheme, 2]);
      expect(ForwardSecrecy.devicesIn(sealed), [b1.device, b2.device]);
      for (final d in [b1, b2]) {
        final o = d.fs.open(from: from, to: to, pairKey: key, payload: sealed);
        expect(o.result, FsResult.opened);
        expect(utf8.decode(o.clear!), 'see you at 7');
      }
      expect(a.fs.open(from: from, to: to, pairKey: key, payload: sealed).result, FsResult.notForThisDevice);
      final classic = ForwardSecrecy.seal(from: from, to: to, pairKey: key, clear: utf8.encode('see you at 7'), targets: targets);
      expect(sealed.length - classic.length, 2 + 2 * MlKem768.ciphertextBytes);
      expect(ForwardSecrecy.pqSize(2, utf8.encode('see you at 7').length), sealed.length);
    });

    test('both halves are needed: the right P-256 prekey with another ML-KEM key opens nothing, nor the right ML-KEM key with another P-256 prekey', () async {
      final b = await dev();
      final key = NetCrypto.randomBytes(32), from = _device(), to = _device();
      final sealed = ForwardSecrecy.seal(from: from, to: to, pairKey: key, clear: utf8.encode('only both'), targets: [b.fs.bundle!], pq: true);
      final kept = [for (final p in jsonDecode(b.secrets.kept[ForwardSecrecy.secretsName]!) as List) Map<String, dynamic>.from(p as Map)];
      Future<FsResult> openWith(List<Map<String, dynamic>> prekeys) async {
        final other = Dev(clock, device: b.device, secrets: MemoryFsStore()..kept[ForwardSecrecy.secretsName] = jsonEncode(prekeys));
        await other.fs.load();
        return other.fs.open(from: from, to: to, pairKey: key, payload: sealed).result;
      }

      // What someone with a quantum computer would have: the P-256 prekey worked out from its public half, not the
      // ML-KEM key.
      expect(await openWith([for (final p in kept) {...p, 'q': NetCrypto.hex(NetCrypto.randomBytes(MlKem768.seedBytes))}]), FsResult.bad);
      // And a flaw in ML-KEM alone: its key, not the P-256 prekey.
      expect(await openWith([for (final p in kept) {...p, 's': NetCrypto.hex(NetKeys.generate().scalar)}]), FsResult.bad);
      expect(await openWith(kept), FsResult.opened);
    });

    test('a changed ciphertext, an unknown scheme or no devices is refused', () async {
      final b = await dev();
      final key = NetCrypto.randomBytes(32), from = _device(), to = _device();
      final sealed = ForwardSecrecy.seal(from: from, to: to, pairKey: key, clear: utf8.encode('x'), targets: [b.fs.bundle!], pq: true);
      Uint8List changed(int at, int to) => Uint8List.fromList(sealed)..[at] = to;
      expect(b.fs.open(from: from, to: to, pairKey: key, payload: changed(36 + 20 + 100, sealed[36 + 20 + 100] ^ 1)).result, FsResult.bad, reason: 'the ML-KEM ciphertext');
      expect(b.fs.open(from: from, to: to, pairKey: key, payload: changed(1, 3)).result, FsResult.bad, reason: 'a scheme this build doesn\'t know');
      expect(b.fs.open(from: from, to: to, pairKey: key, payload: changed(1, 2)).result, FsResult.bad, reason: 'scheme 2 is another key: one sealed as scheme 1 does not open as it');
      expect(b.fs.open(from: from, to: to, pairKey: key, payload: changed(2, 0)).result, FsResult.bad, reason: 'no devices');
      expect(ForwardSecrecy.devicesIn(changed(1, 3)), isEmpty);
      expect(b.fs.open(from: from, to: to, pairKey: key, payload: sealed).result, FsResult.opened);
    });

    test('sealed post-quantum without every device\'s ML-KEM key is refused before anything is sealed', () async {
      final b = await dev();
      final bare = FsBundle(device: b.device, prekey: b.fs.bundle!.prekey, key: b.fs.bundle!.key, made: b.fs.bundle!.made);
      expect(() => ForwardSecrecy.seal(from: _device(), to: _device(), pairKey: NetCrypto.randomBytes(32), clear: [1], targets: [bare], pq: true), throwsArgumentError);
      expect(b.fs.pqReady(aliceId, [bare], me: bobId), isFalse);
    });

    test('an ML-KEM key pair is made with each prekey and kept with it in the secret store, and a prekey from before gets one before it is offered', () async {
      final d = await dev();
      final kept = (jsonDecode(d.secrets.kept[ForwardSecrecy.secretsName]!) as List).single as Map;
      expect((kept['q'] as String).length, MlKem768.seedBytes * 2);
      expect(d.fs.bundle!.kem!.length, MlKem768.encapsulationKeyBytes);
      // A build from before kept a prekey with no ML-KEM seed.
      final old = Map<String, dynamic>.from(kept)..remove('q');
      final again = Dev(clock, device: d.device, secrets: MemoryFsStore()..kept[ForwardSecrecy.secretsName] = jsonEncode([old]));
      await again.fs.load();
      expect(again.fs.bundle!.prekey, kept['i'], reason: 'the same prekey');
      expect(again.fs.bundle!.kem, isNotNull);
      expect(((jsonDecode(again.secrets.kept[ForwardSecrecy.secretsName]!) as List).single as Map)['q'], isA<String>(), reason: 'kept before it is offered');
    });

    test('what is offered: nothing new where it isn\'t used; where it is, the ML-KEM key until every device of theirs holds it, which of theirs are held, and the choice', () async {
      final a = await dev(), b = await dev();
      // And what this build reads (`v`, the audit of 2026-12-11), which is said to everyone.
      expect(a.fs.bundleFor(bobId, me: aliceId)!.toJson().keys, unorderedEquals(['d', 'p', 'k', 'm', 'v']));
      a.fs.wantsPq = true;
      var fromA = a.fs.bundleFor(bobId, me: aliceId)!.toJson();
      expect(fromA.keys, unorderedEquals(['d', 'p', 'k', 'm', 'q', 'w', 'v']), reason: 'nothing of Bob\'s held yet');
      b.fs.heard(aliceId, fromA);
      expect(b.fs.pqWith(aliceId, me: bobId), isTrue, reason: 'Alice is set to it, so Bob does it with her too');
      var fromB = b.fs.bundleFor(aliceId, me: bobId)!.toJson();
      expect(fromB['q'], isNotNull, reason: 'Alice holds none of Bob\'s yet');
      expect(fromB['h'], [a.fs.bundle!.prekey]);
      expect(fromB.containsKey('w'), isFalse, reason: 'Bob\'s own choice is Standard');
      a.fs.heard(bobId, fromB);
      fromA = a.fs.bundleFor(bobId, me: aliceId)!.toJson();
      expect(fromA.containsKey('q'), isFalse, reason: 'Bob\'s only device said it holds it');
      expect(fromA['h'], [b.fs.bundle!.prekey]);
      b.fs.heard(aliceId, fromA);
      fromB = b.fs.bundleFor(aliceId, me: bobId)!.toJson();
      expect(fromB.containsKey('q'), isFalse);
      expect(a.fs.pqReady(bobId, a.fs.targets(bobId), me: aliceId), isTrue);
      expect(b.fs.pqReady(aliceId, b.fs.targets(aliceId), me: bobId), isTrue);
      // A new prekey a day later: its ML-KEM key is offered again, until held again.
      clock.pass(ForwardSecrecy.rotateEvery);
      await a.fs.refresh();
      expect(a.fs.bundleFor(bobId, me: aliceId)!.toJson()['q'], isNotNull);
    });

    test('the same prekey said again keeps its ML-KEM key, and takes what is held and the choice as said last; a key that is no ML-KEM key is left out, never the prekey', () async {
      final a = await dev(pq: true), b = await dev();
      b.fs.heard(aliceId, a.fs.bundleFor(bobId, me: aliceId)!.toJson());
      a.fs.wantsPq = false;
      final plain = a.fs.bundle!.toJson()
        ..remove('q')
        ..remove('w');
      b.fs.heard(aliceId, plain);
      final held = b.fs.targets(aliceId).single;
      expect(held.kem, isNotNull);
      expect(held.wants, isFalse);
      expect(b.fs.pqWith(aliceId, me: bobId), isFalse, reason: 'nobody is set to it now');
      final junk = FsBundle.fromJson({...plain, 'q': base64Encode(List.filled(MlKem768.encapsulationKeyBytes, 0xff)), 'h': ['nothex!!', 7, 'a1b2c3d4']})!;
      expect(junk.kem, isNull, reason: 'its numbers are not below q');
      expect(junk.holds, {'a1b2c3d4'});
      expect(junk.prekey, plain['p']);
    });

    test('one device of an account set to it is enough for its other devices', () async {
      final phoneB = await dev(), macB = await dev(pq: true);
      expect(phoneB.fs.pqWith(aliceId, me: bobId), isFalse);
      phoneB.fs.heard(bobId, macB.fs.bundleFor(bobId, me: bobId)!.toJson());
      expect(phoneB.fs.siblingWantsPq(me: bobId), isTrue);
      expect(phoneB.fs.pqWith(aliceId, me: bobId), isTrue, reason: 'with friends');
      expect(phoneB.fs.pqWith(bobId, me: bobId), isTrue, reason: 'and for copies to its siblings');
    });

    test('one side set to it: after the first exchange, messages both ways go post-quantum and arrive', () async {
      final a = await phone(alice, [bob], pq: true), b = await phone(bob, [alice]);
      expect((await a.say(bob, 'hi bob')).acked, isTrue);
      await _tick();
      expect(bus.carried.any(isPq), isFalse, reason: 'nothing heard of Bob\'s devices before');
      expect(a.dev.fs.targets(bob.id).single.kem, isNotNull, reason: 'Bob\'s answer brought his ML-KEM key: Alice is set to it');
      var before = bus.carried.length;
      expect((await a.say(bob, 'now post-quantum')).acked, isTrue);
      expect(isPq(bus.carried[before]), isTrue);
      before = bus.carried.length;
      expect((await b.say(alice, 'and back')).acked, isTrue);
      expect(isPq(bus.carried[before]), isTrue, reason: 'Bob does it with Alice, whose choice it is');
      await _tick();
      expect(b.words, ['hi bob', 'now post-quantum']);
      expect(a.words, ['and back']);
    });

    test('neither side set to it: no ML-KEM key goes anywhere and nothing is post-quantum', () async {
      final a = await phone(alice, [bob]), b = await phone(bob, [alice]);
      await a.say(bob, 'one');
      await b.say(alice, 'two');
      await a.say(bob, 'three');
      await _tick();
      expect(bus.carried.any(isPq), isFalse);
      expect(a.dev.fs.targets(bob.id).single.kem, isNull);
      expect(b.dev.fs.targets(alice.id).single.kem, isNull);
      expect(b.words, ['one', 'three']);
    });

    test('a device of theirs on a build from before keeps what goes to that account on P-256 alone, and it still arrives', () async {
      final a = await phone(alice, [bob], pq: true), b = await phone(bob, [alice]);
      await a.say(bob, 'hi');
      await _tick();
      // A second device of Bob's, on a build that offers no ML-KEM key.
      a.dev.fs.heard(bob.id, FsBundle(device: _device(), prekey: 'a1b2c3d4', key: NetKeys.generate().public, made: clock.now().millisecondsSinceEpoch).toJson());
      final before = bus.carried.length;
      expect((await a.say(bob, 'for both his devices')).acked, isTrue);
      expect(Packet.parse(bus.carried[before])!.fs, isTrue);
      expect(isPq(bus.carried[before]), isFalse);
      await _tick();
      expect(b.words, contains('for both his devices'));
    });

    test('a message that would no longer fit the relay as post-quantum goes forward secret instead, and arrives', () async {
      final a = await phone(alice, [bob], pq: true), b = await phone(bob, [alice]);
      await a.say(bob, 'hi');
      await b.say(alice, 'hi');
      await _tick();
      // About 64.5 KB: under the stand-in relay's 64 KB as before, over it with 1,090 bytes more.
      final long = 'x' * 64500;
      final before = bus.carried.length;
      expect((await a.say(bob, long)).acked, isTrue);
      expect(Packet.parse(bus.carried[before])!.fs, isTrue);
      expect(isPq(bus.carried[before]), isFalse);
      await _tick();
      expect(b.words.last, long);
    });

    test('sealed and opened on the worker isolate, post-quantum gives the same bytes back', () async {
      ForwardSecrecy.offThread = true;
      addTearDown(() => ForwardSecrecy.offThread = false);
      final b = await dev();
      final key = NetCrypto.randomBytes(32), from = _device(), to = _device();
      final sealed = await ForwardSecrecy.sealAway(from: from, to: to, pairKey: key, clear: utf8.encode('away'), targets: [b.fs.bundle!], pq: true);
      expect(sealed.first, 0);
      final o = await b.fs.openAway(from: from, to: to, pairKey: key, payload: sealed);
      expect(o.result, FsResult.opened);
      expect(utf8.decode(o.clear!), 'away');
    });
  });
}
