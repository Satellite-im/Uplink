// Matt, 2026-12-07: "often times when i chat on mobile and then switch to desktop a bunch of the messages are missing
// and the sidebar of chats don't match up 1 to 1".
//
// What an account sends its own name stays on the relay it was sent from (relay/lib/hub.dart: `to != from.id`), and
// each device is on the relay nearest to it. A room is on one relay for all of Uplink's (the rooms' relay), kept for a
// month, and handed to whoever joins it. So the account's devices meet in a room of their own, made from the key they
// share (lib/net/own_room.dart): here, what the switchboard does with a route that carries only what is sent by its
// name, and the room itself on relays held in memory (test/support/relay_net.dart).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/buddies.dart' show Buddies;
import 'package:ghost_messaging/me/me.dart' show Me;
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/forward_secrecy.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/hub_link.dart';
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/net/own_room.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/net/switchboard.dart';
import 'package:ghost_messaging/voice/channels.dart' show VoiceRing;
import 'package:ghost_messaging/voice/friend_calls.dart';
import 'package:ghost_messaging/voice/remote_call.dart';
import 'package:ghost_messaging/voice/voice.dart' show VoiceChannel;
import 'package:ghost_relay/federation.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/hub.dart';

import 'support/hub_pair.dart';
import 'support/relay_app.dart';
import 'support/relay_net.dart';

/// Waits for [ok], however long the machine takes (four seconds at most), not for a length of time.
Future<void> _until(bool Function() ok, String what) async {
  for (var i = 0; i < 800 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(ok(), isTrue, reason: what);
}

Future<void> _tick([int ms = 40]) => Future<void>.delayed(Duration(milliseconds: ms));

/// A route of nothing between two devices: what one end is given, its [twin] is handed a moment later.
class _Wire implements Carrier {
  _Wire(this.id, this.owner, {this.traits = const CarrierTraits(maxPacket: 60 * 1024, ackWait: Duration(milliseconds: 1500))});
  @override
  final String id;

  /// Whose it is: what its twin is told sent each packet.
  final String owner;
  @override
  final CarrierTraits traits;
  _Wire? twin;

  /// Every packet it was given, in order; and what it says became of one.
  final List<Uint8List> sent = [];
  Handed says = Handed.passed;

  @override
  String get name => id;
  @override
  String get about => '';
  @override
  final ValueNotifier<CarrierState> state = ValueNotifier(CarrierState.up);
  @override
  String? problem;
  final _arrived = StreamController<Arrived>.broadcast();
  @override
  Stream<Arrived> get arrived => _arrived.stream;

  /// Hands [packet] over as come by this route from this account's own name.
  void take(Uint8List packet) => _arrived.add(Arrived(id, packet, from: owner));

  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  bool reaches(Peer peer) => true;

  @override
  Future<Handed> send(Peer peer, Uint8List packet) async {
    sent.add(packet);
    final t = twin;
    if (t != null) scheduleMicrotask(() => t.take(packet));
    return says;
  }
}

class _Book implements PeerBook {
  _Book(this.me);
  final Peer me;
  @override
  Peer? byId(String id) => id == me.id ? me : null;
}

/// One device of an account, as far as the switchboard goes: the relay's route and one that carries only what is sent
/// by its name, as the account's own room is.
class _Device {
  _Device(this.me, {ForwardSecrecy? fs, Duration ackWait = const Duration(milliseconds: 1500)})
      : hub = _Wire('hub', me.id, traits: CarrierTraits(maxPacket: 60 * 1024, ackWait: ackWait)),
        own = _Wire('own', me.id, traits: const CarrierTraits(maxPacket: 60 * 1024, live: false, named: true)) {
    board = Switchboard(me: me.id, peers: _Book(me), carriers: [hub, own], fs: fs);
    board.received.listen(got.add);
    board.acked.listen(acked.add);
  }
  final Peer me;
  final _Wire hub, own;
  late final Switchboard board;
  final List<Received> got = [];
  final List<String> acked = [];

  /// Joined to [other] by both routes.
  void link(_Device other) {
    hub.twin = other.hub;
    other.hub.twin = hub;
    own.twin = other.own;
    other.own.twin = own;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Sealing and opening inline, for speed (test/forward_secrecy_test.dart holds it to the other isolate).
  ForwardSecrecy.offThread = false;

  group('a route that carries only what is sent by its name', () {
    late Peer me;
    setUp(() => me = Peer(id: NetKeys.generate().id, key: NetCrypto.randomBytes(32)));

    test('it is offered to a send that names it and to no other, and is not among the routes listed', () async {
      final a = _Device(me, ackWait: const Duration(milliseconds: 40));
      expect([for (final c in a.board.routes(me)) c.id], ['hub']);
      expect([for (final c in a.board.routes(me, only: const {'hub', 'p2p', 'lan'})) c.id], ['hub']);
      expect([for (final c in a.board.routes(me, only: const {'own'})) c.id], ['own']);
      expect([for (final c in a.board.carriers) c.id], ['hub'], reason: 'Settings lists the routes, and it is none of them');
      expect(a.board.carrier('own'), same(a.own));

      final plain = await a.board.send(me, Envelope(kind: 'mine', body: const {'t': 'one'}));
      expect([plain.via, a.hub.sent.length, a.own.sent.length], ['hub', 1, 0]);
      final byRelay = await a.board.send(me, Envelope(kind: 'mine', body: const {'t': 'two'}), only: const {'hub', 'p2p', 'lan'});
      expect([byRelay.via, a.hub.sent.length, a.own.sent.length], ['hub', 2, 0]);
      final every = await a.board.sendEveryWay(me, Envelope(kind: 'mine', body: const {'t': 'three'}));
      expect([[for (final d in every) d.via], a.hub.sent.length, a.own.sent.length], [['hub'], 3, 0]);
      final named = await a.board.send(me, Envelope(kind: 'mine', body: const {'t': 'four'}), only: const {'own'});
      expect([named.via, named.handed, a.hub.sent.length, a.own.sent.length], ['own', Handed.passed, 3, 1]);
    });

    test('what comes by it is answered by it, and neither is put down as the route this account is on', () async {
      final a = _Device(me), b = _Device(me);
      a.link(b);
      final e = Envelope(kind: 'mine', body: const {'t': 'hello'});
      final d = await a.board.send(me, e, only: const {'own'});
      expect(d.via, 'own');
      await _until(() => a.acked.contains(e.id), 'the other device never answered');
      expect([for (final r in b.got) r.via], ['own']);
      expect([a.hub.sent, b.hub.sent], [isEmpty, isEmpty], reason: 'the answer went back the way it came');
      expect([a.board.used, b.board.used], [isEmpty, isEmpty]);
      // By the relay's own route it is put down, as ever.
      await a.board.send(me, Envelope(kind: 'mine', body: const {'t': 'again'}), only: const {'hub'});
      await _until(() => b.board.used[me.id]?.cameBy == 'hub', 'what came by the relay was never put down');
      expect(a.board.used[me.id]?.sentBy, 'hub');
    });

    test('a send by it that ends first leaves the send by the relay its answer', () async {
      final a = _Device(me), b = _Device(me);
      a.link(b);
      // Kept in the room: that send is over at once.
      a.own.says = Handed.held;
      final e = Envelope(kind: 'mine', body: const {'t': 'hello'});
      final began = DateTime.now();
      final byRelay = a.board.send(me, e, only: const {'hub'});
      final byRoom = a.board.send(me, e, only: const {'own'});
      expect((await byRoom).handed, Handed.held);
      final d = await byRelay;
      expect([d.via, d.acked], ['hub', isTrue], reason: 'the other device answered, by the relay and by the room');
      expect(DateTime.now().difference(began), lessThan(const Duration(milliseconds: 1000)), reason: 'not waited out');
      expect(b.got, hasLength(1), reason: 'taken once, whichever copy came first');
    });

    test('when their device says its prekey, what is unanswered goes again by each way it went', () async {
      final a = _Device(me, ackWait: const Duration(milliseconds: 50));
      final e = Envelope(kind: 'mine', body: const {'t': 'hello'});
      // By the relay, then by the room; nobody answers.
      await a.board.send(me, e, only: const {'hub', 'p2p', 'lan'});
      await a.board.send(me, e, only: const {'own'});
      expect([a.hub.sent.length, a.own.sent.length], [1, 1]);
      // Another device of the account couldn't open something, and says its prekey by the room.
      a.own.take(Packet.wrap(from: me.id, sealed: true, payload: NetCrypto.seal(me.key!, Envelope(kind: Switchboard.fsAsk, ack: false).encode())));
      for (var i = 0; i < 200 && !(a.hub.sent.length == 2 && a.own.sent.length == 2); i++) {
        await _tick(5);
      }
      await _tick(120);
      expect([a.hub.sent.length, a.own.sent.length], [2, 2], reason: 'once more by the relay, and once more by the room');
    });

    test('a packet this device can\'t open that came by it is not passed on to the account\'s name', () async {
      Future<ForwardSecrecy> fsOf() async {
        final fs = ForwardSecrecy(device: NetCrypto.hex(NetCrypto.randomBytes(16)), secrets: MemoryFsStore(), plain: MemoryFsStore());
        await fs.load();
        return fs;
      }

      final a = _Device(me, fs: await fsOf());
      final other = await fsOf();
      // Sealed for another of the account's devices alone, as one that has not heard of this one seals.
      Uint8List forOther(String words) => Packet.wrap(from: me.id, sealed: true, fs: true, payload: ForwardSecrecy.seal(from: me.id, to: me.id, pairKey: me.key!, clear: Envelope(kind: 'mine', body: {'t': words}).encode(), targets: [other.bundle!]));
      bool passed(Uint8List p) => Packet.parse(p)?.passed ?? false;

      a.own.take(forOther('by the room'));
      await _until(() => a.own.sent.isNotEmpty, 'never asked for with this device\'s prekey, by the room');
      await _tick(80);
      expect(a.hub.sent, isEmpty, reason: 'everyone in the room was handed it already');
      expect(a.own.sent.where(passed), isEmpty);
      // By the relay it is passed on, as ever: the test can tell.
      a.hub.take(forOther('by the relay'));
      await _until(() => a.hub.sent.any(passed), 'what came by the relay was never passed on');
      expect(a.own.sent.where(passed), isEmpty);
      expect(a.got, isEmpty);
    });
  });

  group('the account\'s own room', () {
    const boxUrl = 'wss://home.test/hub', ewrUrl = 'wss://ewr.test/hub', ytoUrl = 'wss://yto.test/hub';
    const all = [boxUrl, ewrUrl, ytoUrl];
    final nets = <RelayNet>[];
    final devices = <OwnDevice>[];
    late Uint8List mine;
    late NetKeys keys;

    /// Uplink's network in small: the box, and two relays near people whose rooms are on the box.
    Future<({RelayNet net, MemoryHub box, MemoryHub ewr, MemoryHub yto})> network() async {
      final net = RelayNet();
      nets.add(net);
      final box = net.relay('home.test', keep: all);
      final ewr = net.relay('ewr.test', keep: all, roomHome: boxUrl);
      final yto = net.relay('yto.test', keep: all, roomHome: boxUrl);
      for (var i = 0; i < 200 && !(net.feds[ewrUrl]!.roomsAway && net.feds[ytoUrl]!.roomsAway); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(net.feds[ewrUrl]!.roomsAway && net.feds[ytoUrl]!.roomsAway, isTrue, reason: 'both near relays linked to the box');
      return (net: net, box: box, ewr: ewr, yto: yto);
    }

    /// One relay by itself, whose clock the test moves: what a room hands over is by the relay's time.
    ({RelayNet net, MemoryHub relay, void Function(Duration) pass}) clocked() {
      var t = DateTime.now();
      final net = RelayNet();
      nets.add(net);
      const url = 'wss://one.test/hub';
      final relay = net.byUrl[url] = MemoryHub(Hub(now: () => t, handles: Handles(random: Random(7))..load(), random: Random(8)), url);
      return (net: net, relay: relay, pass: (d) => t = t.add(d));
    }

    /// A device of the one account these tests hold.
    OwnDevice device(RelayNet net, MemoryHub relay, String name, {Map<String, String>? kept, DateTime Function()? clock}) {
      final d = OwnDevice(net, 'matt', relay, keys: keys, kept: kept, mine: mine, device: name, clock: clock);
      devices.add(d);
      return d;
    }

    /// Which device put a frame in the room, as the frame says.
    String sender(Uint8List frame) => utf8.decode(frame.sublist(2, 2 + frame[1]));

    /// The name an envelope goes by: sixteen hex digits, as the app makes them.
    String envelopeId() => NetCrypto.hex(NetCrypto.randomBytes(8));

    setUp(() {
      mine = NetCrypto.randomBytes(32);
      keys = NetKeys.generate();
      HubCarrier.markWait = const Duration(milliseconds: 120);
      OwnRoom.keptWait = const Duration(milliseconds: 600);
    });
    tearDown(() async {
      for (final d in devices) {
        await d.stop();
      }
      devices.clear();
      for (final net in nets) {
        for (final f in net.feds.values) {
          f.stop();
        }
      }
      nets.clear();
      HubCarrier.markWait = const Duration(seconds: 2);
      OwnRoom.keptWait = const Duration(seconds: 5);
    });

    test('the room is made from the key the account\'s devices share and the account\'s own key, the same on every device, and is the account\'s alone as the relay checks it', () {
      final key = Uint8List.fromList(List.generate(32, (i) => i));
      final owner = NetKeys.generate().public;
      final names = OwnRoom.namesOf(key, owner);
      expect(names.base, NetCrypto.hex(NetCrypto.sha256([...utf8.encode('uplink own devices room v1'), ...key])).substring(0, 32));
      expect(names.token, NetCrypto.hex(NetCrypto.sha256([...utf8.encode('uplink own devices token v1'), ...key])));
      // Its name is the one the relay lets only the owner into (an admins-only room's, made from the base and the
      // owner's key), and as a relay takes them: 32 hex digits, a token of 64. As they were first made, too: a build
      // that made them otherwise would put its device in another room than the account's others.
      expect(names.room, Hub.adminsOnlyName(NetCrypto.unhex(names.base), owner));
      expect([names.room.length, names.token.length], [32, 64]);
      expect([names.base, names.token], ['afbe25bf1b070fdd63e88157d8de7b47', 'eccb91fde09d7832e16566c345b0d54563c515d6df104330a88de1dbe5e3522b']);
      expect(OwnRoom.namesOf(Uint8List.fromList(List.generate(32, (i) => i)), owner), names);
      final other = OwnRoom.namesOf(Uint8List.fromList(List.generate(32, (i) => i + 1)), owner);
      expect([other.room == names.room, other.token == names.token], [isFalse, isFalse]);
      expect(OwnRoom.namesOf(key, NetKeys.generate().public).room == names.room, isFalse, reason: 'another account\'s, whatever key its devices share');
      expect(names.token.startsWith(names.room), isFalse, reason: 'the name, which the relay\'s log shows, says nothing of the token');
    });

    // A relay the account signs in through is told the room and its token as the account joins (found in review,
    // 2026-12-07): whoever comes into an empty room first sets its token, so with them anyone could have taken it while
    // the account's devices were away, and had them refused; or put enough in it to push out the month it keeps.
    test('someone else who has the room\'s name and token can neither take it from the account nor put anything in it', () async {
      final w = await network();
      final names = OwnRoom.namesOf(mine, keys.public);
      final owned = {'base': names.base, 'owner': NetCrypto.hex(keys.public), 'only': true};
      // Signed in as themselves, on one of Uplink's relays, while none of the account's devices is in the room.
      final eve = OwnDevice(w.net, 'eve', w.yto, mine: NetCrypto.randomBytes(32), device: 'eve');
      devices.add(eve);
      await eve.open(hello: false);
      Object? refused;
      try {
        await eve.hub.join(names.room, names.token, ro: owned);
      } catch (e) {
        refused = e;
      }
      expect(refused, isA<CarrierError>(), reason: 'the room is the account\'s alone');
      expect(eve.hub.joins(names.room), isFalse);
      // Under the same name without the account's key it is another room, which reaches nobody of the account's.
      await eve.hub.join(names.room, '${names.token.substring(1)}0');
      eve.hub.sendRoom(names.room, OwnRoom.frame('phone', Uint8List.fromList([1, 2, 3])), keep: true);
      // The account's devices still come into theirs, and hear each other there and nothing of hers.
      final phone = device(w.net, w.ewr, 'phone'), desk = device(w.net, w.yto, 'desk');
      await phone.open();
      await desk.open();
      expect([phone.own.joined, desk.own.joined], [isTrue, isTrue]);
      final d = await phone.copy('only for the account');
      expect([d.sent, phone.own.keeps(d.id)], [isTrue, isTrue], reason: '${d.tried}');
      await until(() => desk.heard.contains('only for the account'), 'the computer never heard its phone');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect([desk.heard, w.box.hub.keptIn('ro:${names.room}')], [['only for the account'], 3], reason: 'the two said they are here, and the copy');
      expect(w.box.hub.membersOfAdminsOnly(names.room), {keys.id});
    });

    test('what a device keeps there while another is away is handed to that one as it comes back, on another relay; and to a third that was never there', () async {
      final w = await network();
      final phone = device(w.net, w.ewr, 'phone'), desk = device(w.net, w.yto, 'desk');
      await phone.open();
      await desk.open();
      await until(() => phone.own.siblings && desk.own.siblings, 'the two never heard of each other');
      await desk.away();
      final id = envelopeId();
      final d = await phone.copy('written while the computer was closed', id: id);
      expect([d.sent, phone.own.keeps(id)], [isTrue, isTrue], reason: '${d.tried}');
      await _tick(60);
      expect(desk.heard, isEmpty);
      await desk.back();
      await until(() => desk.heard.isNotEmpty, 'the computer was never handed what its phone kept for it');
      expect(desk.heard, ['written while the computer was closed']);
      expect([desk.came.last.via, desk.came.last.device], [OwnRoom.liveId, 'phone']);
      // A tablet signed in to the account a while later, on the box itself: the month the room keeps.
      final tablet = device(w.net, w.box, 'tablet');
      await tablet.open();
      await until(() => tablet.heard.isNotEmpty, 'the tablet was never handed what the room keeps');
      expect([tablet.heard, tablet.came.last.device], [['written while the computer was closed'], 'phone']);
      expect(tablet.own.heard.keys, containsAll(['phone', 'desk']), reason: 'and it knows the account\'s other devices by what they kept there');
    });

    test('a device is handed its own kept frames as it comes back, and takes none of them for another device\'s', () async {
      final w = await network();
      final phone = device(w.net, w.ewr, 'phone'), desk = device(w.net, w.yto, 'desk');
      await phone.open();
      await desk.open();
      await until(() => phone.own.siblings, 'the phone never heard of the computer');
      await phone.copy('one');
      await phone.copy('two');
      await until(() => desk.heard.length == 2, 'the computer never heard its phone');
      var ownBack = 0;
      final sub = phone.hub.roomPackets.listen((p) {
        if (p.room == phone.own.room && sender(p.bytes) == 'phone') ownBack++;
      });
      await phone.away();
      await phone.back();
      for (var i = 0; i < 400 && ownBack < 3; i++) {
        await _tick(5);
      }
      expect(ownBack, greaterThanOrEqualTo(3), reason: 'the relay hands the phone its own back: that it is here, and two copies');
      await _tick(60);
      expect([phone.heard, phone.came.where((r) => r.device == 'phone')], [isEmpty, isEmpty]);
      expect(phone.own.heard.keys, ['desk']);
      await sub.cancel();
    });

    test('the time a join asks from moves only once everything the room kept has come: cut before that, the next join is handed it all again', () async {
      final w = clocked();
      final phone = device(w.net, w.relay, 'phone'), desk = device(w.net, w.relay, 'desk');
      await phone.open();
      await desk.open();
      await until(() => phone.own.siblings, 'the phone never heard of the computer');
      // Kept for this device, and for where the rooms are: here, the relay itself.
      final at = 'own_room_at|desk|${w.relay.url}|${desk.own.room}';
      await until(() => (desk.choices[at] ?? '').isNotEmpty, 'the computer\'s first join was never said to have been handed everything');
      final first = int.parse(desk.choices[at]!);
      await desk.away();
      w.pass(const Duration(minutes: 1));
      await phone.copy('one');
      await phone.copy('two');
      w.pass(const Duration(minutes: 1));

      // The computer comes back on a connection that carries the relay's words and none of its packets, as one the
      // phone's radio has let die does: its join is answered, and what the room kept for it never comes. Nor does what
      // the relay kept for the account's name, which the relay has then let go of.
      var handed = 0;
      final sub = desk.hub.roomPackets.listen((p) {
        if (p.room == desk.own.room) handed++;
      });
      desk.onDial = (pair) => pair.dropToApp = (said) => said is List<int>;
      await desk.back();
      // Longer than a mark is waited for: one was kept and asked for, and that never came either.
      await _tick(400);
      expect([desk.heard, handed, desk.pair!.dropped], [isEmpty, 0, greaterThanOrEqualTo(4)]);
      expect(desk.choices[at], '$first', reason: 'a join that was not handed everything is not the one to ask from');

      // That connection goes, and the next carries everything. A minute on: had the time moved, nothing kept before
      // it would be handed over now. The room is all that has it still.
      desk.onDial = null;
      w.pass(const Duration(minutes: 1));
      desk.pair!.cut();
      for (var i = 0; i < 400 && desk.heard.length < 2; i++) {
        await _tick(5);
      }
      expect(desk.heard, ['one', 'two'], reason: 'what the room kept is handed again');
      expect([for (final r in desk.came) if (r.envelope.kind == 'mine') r.via], [OwnRoom.liveId, OwnRoom.liveId]);
      await until(() => desk.choices[at] != '$first', 'the join that was handed everything was never said to have been');
      final second = int.parse(desk.choices[at]!);
      expect(second - first, greaterThanOrEqualTo(const Duration(minutes: 3).inMilliseconds));

      // And from then on that is the time asked from: closed and opened again a minute later, it is handed nothing twice.
      await desk.away();
      w.pass(const Duration(minutes: 1));
      handed = 0;
      await desk.back();
      await until(() => int.parse(desk.choices[at]!) > second, 'the third join never settled');
      expect([handed, desk.heard], [0, ['one', 'two']]);
      await sub.cancel();
    });

    test('what is put there for whoever is in the room now reaches a device in it, and is not kept for one that comes later', () async {
      final w = await network();
      final phone = device(w.net, w.ewr, 'phone'), desk = device(w.net, w.yto, 'desk');
      await phone.open();
      await desk.open();
      await until(() => phone.own.siblings, 'the phone never heard of the computer');
      final kept = w.box.hub.keptIn('ro:${phone.own.room}');
      final id = envelopeId();
      final d = await phone.copy('now, or not at all', room: 'live', id: id);
      expect(d.sent, isTrue);
      await until(() => desk.heard.isNotEmpty, 'the computer, in the room, never heard it');
      expect([desk.heard, desk.came.last.via, desk.came.last.device], [['now, or not at all'], OwnRoom.liveId, 'phone']);
      expect([w.box.hub.keptIn('ro:${phone.own.room}'), phone.own.keeps(id)], [kept, isFalse]);
      // (On the box: what New Jersey keeps for the account's name, as ever, is New Jersey's to hand over.)
      final tablet = device(w.net, w.box, 'tablet');
      await tablet.open(hello: false);
      await _tick(120);
      expect(tablet.heard, isEmpty);
    });

    test('an envelope is kept there once, however often it is sent', () async {
      final w = await network();
      final phone = device(w.net, w.ewr, 'phone'), desk = device(w.net, w.yto, 'desk');
      await phone.open();
      await desk.open();
      await until(() => phone.own.siblings, 'the phone never heard of the computer');
      final room = phone.own.room, kept = w.box.hub.keptIn('ro:$room');
      final once = envelopeId();
      expect((await phone.copy('once', id: once)).sent, isTrue);
      expect([w.box.hub.keptIn('ro:$room'), phone.own.keeps(once)], [kept + 1, isTrue]);
      // Sent again, as what has had no answer is: by the relay again, and the room has it.
      final again = await phone.copy('once', id: once);
      expect(again.sent, isTrue);
      await _tick(60);
      expect(w.box.hub.keptIn('ro:$room'), kept + 1);
      // And sent again while the first is still on its way there.
      final twice = envelopeId();
      await Future.wait([phone.copy('twice', id: twice), phone.copy('twice', id: twice)]);
      await _tick(60);
      expect(w.box.hub.keptIn('ro:$room'), kept + 2);
      await until(() => desk.heard.length == 2, 'the computer never heard both');
      expect(desk.heard, ['once', 'twice']);
    });

    test('what is sent to a friend, or to the account\'s own name by the relay alone, never enters the room', () async {
      final w = await network();
      final phone = device(w.net, w.ewr, 'phone'), desk = device(w.net, w.yto, 'desk');
      await phone.open();
      await desk.open();
      await until(() => phone.own.siblings, 'the phone never heard of the computer');
      final room = phone.own.room, kept = w.box.hub.keptIn('ro:$room');
      var inRoom = 0;
      final sub = desk.hub.roomPackets.listen((p) {
        if (p.room == room) inRoom++;
      });
      final friend = Peer(id: NetKeys.generate().id, key: NetCrypto.randomBytes(32));
      Envelope words(String t) => Envelope(kind: 'mine', body: {'a': '@ben', 't': t, 'i': t, 'at': 1, 'o': true});
      final sent = [
        await phone.board!.send(friend, Envelope(kind: 'text', body: const {'t': 'to a friend'})),
        await phone.board!.send(phone.self, words('by the relay alone'), only: const {'hub'}),
        await phone.board!.send(phone.self, words('by the relay, the direct route and the local network'), only: const {'hub', 'p2p', 'lan'}),
        await phone.board!.send(phone.self, words('by whichever route')),
        await phone.copy('a copy the room is not asked to carry', room: null),
      ];
      expect([for (final d in sent) d.via], List.filled(5, 'hub'));
      // And the room's routes reach nobody but the account itself.
      final toFriend = await phone.board!.send(friend, Envelope(kind: 'text', body: const {'t': 'to a friend, by the room'}), only: const {OwnRoom.keptId, OwnRoom.liveId});
      expect(toFriend.sent, isFalse);
      await _tick(120);
      expect([inRoom, w.box.hub.keptIn('ro:$room'), desk.heard], [0, kept, isEmpty]);
      await sub.cancel();
    });

    test('the answer to what was kept there comes back by the room, and is not kept', () async {
      final w = await network();
      final phone = device(w.net, w.ewr, 'phone'), desk = device(w.net, w.yto, 'desk');
      await phone.open();
      await desk.open();
      await until(() => phone.own.siblings, 'the phone never heard of the computer');
      final room = phone.own.room, kept = w.box.hub.keptIn('ro:$room');
      final id = envelopeId();
      expect((await phone.copy('answer me', id: id)).sent, isTrue);
      await until(() => phone.acked.contains(id), 'the computer\'s answer never came back');
      await _tick(60);
      expect(w.box.hub.keptIn('ro:$room'), kept + 1, reason: 'the copy, and not the answer to it');
    });

    test('a copy is kept there only for an account that has another device, which a device knows by the others saying they are here', () async {
      final w = await network();
      final phone = device(w.net, w.ewr, 'phone');
      await phone.open(hello: false);
      final room = phone.own.room;
      // The account's only device: nobody would ever be handed a copy.
      final alone = envelopeId();
      final d = await phone.copy('to nobody', id: alone);
      expect([d.via, phone.own.siblings, phone.own.keeps(alone), w.box.hub.keptIn('ro:$room')], ['hub', isFalse, isFalse, 0]);
      // That it is here, it says all the same.
      expect((await phone.sayHere()).sent, isTrue);
      expect(w.box.hub.keptIn('ro:$room'), 1);
      // A computer signs in to the account: handed that, it knows of the phone; and the phone hears it say it is here.
      final first = <String>[];
      final sub = phone.own.firstHeard.listen(first.add);
      final desk = device(w.net, w.yto, 'desk');
      await desk.open();
      await until(() => phone.own.siblings && desk.own.siblings, 'the two never heard of each other');
      expect([phone.own.heard.keys, desk.own.heard.keys, first], [['desk'], ['phone'], ['desk']]);
      final id = envelopeId();
      await phone.copy('to the computer', id: id);
      expect([phone.own.keeps(id), w.box.hub.keptIn('ro:$room')], [isTrue, 3]);
      await until(() => desk.heard.isNotEmpty, 'the computer never heard its phone');
      expect([desk.heard, first], [['to the computer'], ['desk']], reason: 'heard for the first time once');
      // The app opened again knows it has another device before it is in the room.
      final again = device(w.net, w.ewr, 'phone', kept: Map.of(phone.choices));
      expect([again.own.joined, again.own.siblings, again.own.heard.keys], [isFalse, isTrue, ['desk']]);
      await sub.cancel();
    });

    test('the latest eight devices heard are remembered, none for longer than sixty days, and nobody but the account is heard', () async {
      final w = await network();
      var t = DateTime.now();
      final phone = device(w.net, w.ewr, 'phone', clock: () => t), other = device(w.net, w.yto, 'other');
      await phone.open(hello: false);
      await other.open(hello: false);
      final room = phone.own.room;
      // Whoever found the room's name and token, and the account's key with them, signed in as someone else: the relay
      // says who sent each frame, and theirs are not this account's.
      final thief = HubCarrier(url: w.ewr.url, signer: KeysSigner(NetKeys.generate()), retry: const Duration(milliseconds: 20), dial: w.ewr.dial);
      await thief.start();
      await until(() => thief.state.value == CarrierState.up, 'the other install never signed in');
      await thief.join(room, phone.own.token);
      thief.sendRoom(room, OwnRoom.frame('desk', Packet.wrap(from: phone.id, sealed: true, payload: NetCrypto.seal(mine, Envelope(kind: 'mine', body: const {'t': 'forged'}).encode()))));
      // The account's own devices, by the names their frames say.
      for (var i = 1; i <= 9; i++) {
        t = t.add(const Duration(minutes: 1));
        other.hub.sendRoom(room, OwnRoom.frame('device-$i', Uint8List.fromList([0])));
        await until(() => phone.own.heard.containsKey('device-$i'), 'device-$i was never heard');
      }
      expect(phone.own.heard.keys, [for (var i = 2; i <= 9; i++) 'device-$i'], reason: 'the first of nine let go');
      expect([phone.heard, phone.came], [isEmpty, isEmpty], reason: 'nothing of the forged frame');
      // One heard again is the latest heard.
      t = t.add(const Duration(minutes: 1));
      other.hub.sendRoom(room, OwnRoom.frame('device-2', Uint8List.fromList([0])));
      await until(() => phone.own.heard.keys.last == 'device-2', 'device-2 was not heard again');
      // Kept with the app's choices, as they stand.
      expect((jsonDecode(phone.choices['own_room_heard|$room']!) as Map).keys, containsAll(phone.own.heard.keys));
      t = t.add(const Duration(days: 59));
      expect(phone.own.siblings, isTrue);
      t = t.add(const Duration(days: 2));
      expect([phone.own.siblings, phone.own.heard], [isFalse, isEmpty]);
      await thief.stop();
    });

    test('what became of it: by the relay where the relay took it, else by the room, else by neither with what each tried', () async {
      final w = await network();
      final phone = device(w.net, w.ewr, 'phone'), desk = device(w.net, w.yto, 'desk');
      await phone.open();
      await desk.open();
      await until(() => phone.own.siblings, 'the phone never heard of the computer');
      // Both took it: the relay's word.
      final both = await phone.copy('one');
      expect([both.via, both.handed], ['hub', Handed.held]);
      // The relay's route switched off: the room's word.
      phone.board!.off.add('hub');
      final id = envelopeId();
      final inRoom = await phone.copy('two', id: id);
      expect([inRoom.via, inRoom.handed, phone.own.keeps(id)], [OwnRoom.keptId, Handed.held, isTrue]);
      final live = await phone.copy('three', room: 'live');
      expect([live.via, live.handed], [OwnRoom.liveId, Handed.passed]);
      // The room has it already and the relay can't take it: it is in the room, and said to be.
      final had = await phone.copy('two', id: id);
      expect([had.via, had.handed], [OwnRoom.keptId, Handed.held]);
      phone.board!.off.remove('hub');
      await until(() => desk.heard.length == 3, 'the computer never heard all three');
      // Whoever keeps the rooms doesn't answer after a packet was put there: the room is not said to keep it, and the
      // relay's word stands.
      phone.pair!.dropToApp = (said) => said is String && said.contains('"look"');
      final lost = envelopeId();
      final unsure = await phone.copy('four', id: lost);
      expect([unsure.via, unsure.sent, phone.own.keeps(lost)], ['hub', isTrue, isFalse]);
      // Kept by New Jersey's relay alone, where the computer, on Toronto's, never looks: passed on, not kept, so the
      // app sends it again.
      expect(unsure.handed, Handed.passed);
      phone.board!.off.add('hub');
      final neither = await phone.copy('five');
      expect(neither.sent, isFalse);
      expect(neither.tried, ['no route reaches them now', 'own: the relay server did not answer']);
      phone.board!.off.remove('hub');
      phone.pair!.dropToApp = null;
      // Not connected at all.
      await phone.away();
      final gone = await phone.copy('six');
      expect([gone.sent, gone.tried], [isFalse, ['no route reaches them now']]);
    });

    test('kept by the relay alone is not said to be kept where the account has a device elsewhere; by the room alone, as asked', () async {
      final w = await network();
      final phone = device(w.net, w.ewr, 'phone');
      await phone.open(hello: false);
      // The account's only device that is known of: what the relay keeps is kept for whoever comes.
      final alone = await phone.copy('to nobody yet');
      expect([alone.via, alone.handed], ['hub', Handed.held]);
      final desk = device(w.net, w.yto, 'desk');
      await desk.open();
      await until(() => phone.own.siblings, 'the phone never heard of the computer');
      // The computer is on Toronto's relay: the rooms' relay doesn't answer, so the room keeps nothing, and New
      // Jersey's mailbox is one the computer never opens.
      phone.pair!.dropToApp = (said) => said is String && said.contains('"look"');
      final unkept = await phone.copy('kept by the relay alone');
      expect([unkept.via, unkept.sent, unkept.handed], ['hub', isTrue, Handed.passed]);
      phone.pair!.dropToApp = null;
      // A live send is no keeping: the relay's word stands.
      final live = await phone.copy('live', room: 'live');
      expect([live.via, live.handed], ['hub', Handed.held]);
      // By the room alone: the relay's mailbox is left out of it.
      final held = w.ewr.hub.heldFor(phone.id);
      final roomOnly = await sendToOwn(phone.board!, phone.self, Envelope(kind: 'mine', body: {'t': 'room only'}), room: 'live', own: phone.own, relay: false);
      expect([roomOnly.via, roomOnly.handed, w.ewr.hub.heldFor(phone.id)], [OwnRoom.liveId, Handed.passed, held]);
      await until(() => desk.came.any((r) => r.envelope.body['t'] == 'room only'), 'the computer never heard what went by the room alone');
      // And with no room asked for, by nothing.
      final nowhere = await sendToOwn(phone.board!, phone.self, Envelope(kind: 'mine', body: {'t': 'nowhere'}), own: phone.own, relay: false);
      expect([nowhere.sent, nowhere.tried], [isFalse, ['not in the account\'s own room']]);
    });

    // What the relay kept for the account comes as the account signs in, and the copy of each message for the account's
    // other devices is sent in that moment: before the relay has answered the join of the room. Those are the copies
    // of everything that came while this device was away.
    test('a copy sent as the relay is signed in to, before it has answered the join, waits for the room and is kept there', () async {
      final w = await network();
      final phone = device(w.net, w.ewr, 'phone'), desk = device(w.net, w.yto, 'desk');
      await phone.open();
      await desk.open();
      await until(() => phone.own.siblings, 'the phone never heard of the computer');
      await desk.away();
      await phone.away();
      final id = envelopeId();
      Future<Delivery>? sending;
      var inRoomThen = true;
      void asUp() {
        if (phone.hub.state.value != CarrierState.up || sending != null) return;
        inRoomThen = phone.own.joined;
        sending = phone.copy('came while the phone was away', id: id);
      }

      phone.hub.state.addListener(asUp);
      await phone.back();
      phone.hub.state.removeListener(asUp);
      expect([sending == null, inRoomThen], [isFalse, isFalse], reason: 'sent before the relay had answered the join');
      final d = await sending!;
      expect([d.sent, phone.own.keeps(id)], [isTrue, isTrue], reason: '${d.tried}');
      await desk.back();
      await until(() => desk.heard.contains('came while the phone was away'), 'the computer, on another relay, was never handed it');
    });

    test('where the relay never answers the join, the room is waited for only so long, and what the relay took stands', () async {
      OwnRoom.joinWait = const Duration(milliseconds: 150);
      addTearDown(() => OwnRoom.joinWait = const Duration(seconds: 5));
      final w = await network();
      final phone = device(w.net, w.ewr, 'phone'), desk = device(w.net, w.yto, 'desk');
      await phone.open();
      await desk.open();
      await until(() => phone.own.siblings, 'the phone never heard of the computer');
      await phone.away();
      final room = phone.own.room;
      // The answer to the join is lost on the way.
      phone.onDial = (pair) => pair.dropToApp = (said) => said is String && said.contains('"room":"$room"') && said.contains('"ok"');
      await phone.hub.start();
      await until(() => phone.hub.state.value == CarrierState.up, 'the phone never signed in again');
      final kept = w.box.hub.keptIn('ro:$room'), id = envelopeId(), began = DateTime.now();
      final d = await phone.copy('by the relay alone', id: id);
      expect([d.via, d.sent, phone.own.joined, phone.own.keeps(id), w.box.hub.keptIn('ro:$room')], ['hub', isTrue, isFalse, isFalse, kept]);
      expect(DateTime.now().difference(began), lessThan(const Duration(seconds: 3)));
      // With no connection at all nothing is waited for.
      await phone.away();
      final at = DateTime.now();
      expect((await phone.copy('nowhere')).sent, isFalse);
      expect(DateTime.now().difference(at), lessThan(const Duration(milliseconds: 100)));
    });

    test('in a relay\'s own copy of the room, kept apart while its link to the rooms\' relay is down, nothing is said to be kept', () async {
      final w = await network();
      const seaUrl = 'wss://sea.test/hub';
      // Seattle's relay starts while the rooms' relay can't be reached: its people's rooms are its own for now.
      w.net.down.add(boxUrl);
      final sea = w.net.relay('sea.test', keep: [...all, seaUrl], roomHome: boxUrl);
      final phone = device(w.net, sea, 'phone');
      await phone.open(hello: false);
      final room = phone.own.room;
      expect([phone.hub.roomsAt, phone.own.joined], [seaUrl, isTrue]);
      // By the relay it goes, as ever; the room does not take it to keep.
      final byRelay = await phone.sayHere(relay: true);
      expect([byRelay.via, sea.hub.keptIn('ro:$room'), w.box.hub.keptIn('ro:$room')], ['hub', 0, 0]);
      // By the room alone, as the app says it is here, nothing is said to have gone (lib/net/net.dart says it again).
      final alone = await phone.sayHere();
      expect([alone.sent, alone.tried, sea.hub.keptIn('ro:$room')], [isFalse, ['own: not in that room'], 0]);
      phone.board!.off.add('hub');
      final d = await phone.sayHere(relay: true);
      expect([d.sent, d.tried], [isFalse, ['no route reaches them now', 'own: not in that room']]);
      // To whoever is in that copy now, it still goes.
      final live = await phone.copy('to whoever is here', room: 'live');
      expect(live.via, OwnRoom.liveId);
      phone.board!.off.remove('hub');
    });
  });

  // The app's own routes (lib/net/net.dart) against relays on this machine, over real WebSockets, as
  // test/net_home_test.dart holds them: only the phone is stood in for (its key, its signing, its secret store).
  group('the app\'s routes and the account\'s own room', () {
    late NetKeys keys;
    late Uint8List mine;
    late Map<String, String> secrets;
    // Where set, a secret is read only once this completes: a read under way.
    Completer<void>? readHeld;
    final relays = <({HttpServer server, Hub hub, String url})>[];
    final stops = <Future<void> Function()>[];

    Future<({HttpServer server, Hub hub, String url})> relay() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final url = 'ws://127.0.0.1:${server.port}/hub';
      final hub = Hub(federation: Federation(config: FedConfig(mode: FedMode.open, publicHub: url)));
      server.listen(hub.accept);
      final r = (server: server, hub: hub, url: url);
      relays.add(r);
      return r;
    }

    /// The app's routes started on the relay at [url], signed in; with [app]'s choices where given, as the app starts
    /// again with what it kept.
    Future<void> startOn(String url, [AppState? app]) async {
      await Net.instance.start((app ?? AppState())..set('net_hub', url));
      await Net.instance.want('test', true);
      await _until(() => Net.instance.hub?.state.value == CarrierState.up, 'never signed in: ${Net.instance.hub?.problem} ${Net.instance.error}');
    }

    /// The account's computer on the relay at [url]: the relay's route, a switchboard and the account's own room, as
    /// test/support/relay_app.dart's OwnDevice holds them, over a real socket. With [roomOnly], the relay's route is
    /// not among its switchboard's: it hears the account only by the room, as a computer on another relay does.
    Future<({Switchboard board, OwnRoom own, List<Received> got, Peer me})> computer(String url, {String device = 'desk', bool roomOnly = false}) async {
      final hub = HubCarrier(url: url, signer: KeysSigner(keys), retry: const Duration(milliseconds: 50), dial: (u) async => DeviceLink(await dialHub(u), device));
      final me = Peer(id: keys.id, key: mine);
      final board = Switchboard(me: keys.id, peers: _Book(me), carriers: [if (!roomOnly) hub]);
      final own = OwnRoom(hub: hub, key: mine, device: device, handled: () => board.handled);
      board
        ..add(own.kept)
        ..add(own.live);
      own.start();
      final got = <Received>[];
      board.received.listen(got.add);
      stops.add(() async {
        await own.dispose();
        await hub.stop();
        await board.dispose();
      });
      await hub.start();
      await _until(() => own.joined, 'the computer never came into the account\'s own room: ${hub.problem}');
      return (board: board, own: own, got: got, me: me);
    }

    setUp(() {
      // Real sockets to the relays above: the test binding answers every HTTP request 400 otherwise.
      HttpOverrides.global = null;
      keys = NetKeys.generate();
      mine = NetCrypto.randomBytes(32);
      // An account signed in to here, as a computer handed the account's key by its phone keeps it (Me.mineKey).
      secrets = {Me.mineSecret: NetCrypto.hex(mine)};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
        final a = call.arguments is Map ? call.arguments as Map : const {};
        switch (call.method) {
          case 'netIdentity':
            return {'id': keys.id, 'key': base64Encode(keys.public)};
          case 'netSign':
            return NetCrypto.sign(keys, (a['message'] as List).cast<int>());
          case 'netPeers' || 'netSmsDrain':
            return const <Object>[];
          case 'secretKeep':
            final value = '${a['value'] ?? ''}';
            value.isEmpty ? secrets.remove('${a['name']}') : secrets['${a['name']}'] = value;
            return null;
          case 'secretRead':
            final was = secrets['${a['name']}'];
            await readHeld?.future;
            return was;
        }
        return null;
      });
    });
    tearDown(() async {
      readHeld = null;
      for (final stop in stops) {
        await stop();
      }
      stops.clear();
      await Net.instance.shutdown();
      for (final r in relays) {
        r.hub.stop();
        await r.server.close(force: true);
      }
      relays.clear();
      HubCarrier.device = '';
    });

    group('out of the account (removed from another device, or signed out: Net.forgetMine)', () {
      test('its own room is left at once, nothing more comes from the account\'s other devices or goes to them, and what was kept to send them again is let go of', () async {
        final r = await relay();
        await startOn(r.url);
        await _until(() => Net.instance.own?.joined ?? false, 'the app never came into the account\'s own room');
        final desk = await computer(r.url);
        final got = <Received>[];
        Net.instance.listen(got.add);
        addTearDown(() => Net.instance.unlisten(got.add));
        // While it is the account's: what the computer says comes, by the relay and by the room.
        await desk.board.send(desk.me, Envelope(kind: 'mine', body: {'t': 'before'}), only: const {OwnRoom.liveId});
        await _until(() => got.any((x) => x.envelope.body['t'] == 'before'), 'the copy never came while it was the account\'s');
        final board = Net.instance.board!;
        // Something to the account that is not answered yet is kept to go again.
        // (By a route there is none of, so nothing of the test's answers it.)
        unawaited(board.send(Peer(id: keys.id, key: mine), Envelope(kind: 'mine', body: {'t': 'unanswered'}), only: const {'none'}).then((_) {}, onError: (_) {}));
        await _until(() => board.unanswered > 0, 'nothing was kept to send again');

        // Out of the account. The secret is still there to be read: the key must go all the same, and stay gone.
        Net.instance.forgetMine();
        expect(Net.instance.own, isNull, reason: 'the room is let go of in the same turn');
        expect([board.carrier(OwnRoom.keptId), board.carrier(OwnRoom.liveId)], [isNull, isNull]);
        expect(Net.instance.byId(keys.id), isNull);
        expect(await Net.instance.mine(), isNull, reason: 'not read again while no account is signed in');
        expect(Net.instance.own, isNull);
        expect(board.unanswered, 0, reason: 'nothing waits to be sent as the account');
        final d = await Net.instance.sendMine(Envelope(kind: 'mine', body: {'t': 'after'}), room: 'kept');
        expect(d.sent, isFalse);

        // What the account's computer says now, by the relay and by the room, reaches no one here.
        final had = got.length;
        await desk.board.send(desk.me, Envelope(kind: 'mine', body: {'t': 'by the relay'}, ack: false), only: {'hub'});
        await desk.board.send(desk.me, Envelope(kind: 'mine', body: {'t': 'by the room'}, ack: false), only: const {OwnRoom.liveId});
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(got.length, had, reason: 'nothing more is received as the account');
        expect(desk.got.where((x) => x.envelope.body['t'] == 'after'), isEmpty);
      });

      test('a read of the key under way as it leaves does not bring it back', () async {
        final r = await relay();
        await startOn(r.url);
        await _until(() => Net.instance.own?.joined ?? false, 'the app never came into the account\'s own room');
        // A read begun while the secret is still there, and not finished.
        final held = readHeld = Completer<void>();
        final reading = Net.instance.rereadMine();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        Net.instance.forgetMine();
        // The read finishes with what was there when it began; only then is the secret itself deleted.
        held.complete();
        readHeld = null;
        await reading;
        secrets.remove(Me.mineSecret);
        expect(await Net.instance.mine(), isNull);
        expect(Net.instance.byId(keys.id), isNull);
        expect(Net.instance.own, isNull);
      });

      test('a key handed over after, or the routes set up again with an account signed in, is read as ever', () async {
        final r = await relay();
        await startOn(r.url);
        await _until(() => Net.instance.own?.joined ?? false, 'the app never came into the account\'s own room');
        Net.instance.forgetMine();
        expect(await Net.instance.mine(), isNull);
        // A computer its phone hands the account's key again (lib/desktop/main.dart): read, and the room joined.
        await Net.instance.rereadMine();
        expect((await Net.instance.mine())?.key, mine);
        await _until(() => Net.instance.own?.joined ?? false, 'the room was not joined again with the key handed over');
        // And an ordinary start.
        Net.instance.forgetMine();
        await Net.instance.shutdown();
        await startOn(r.url);
        expect((await Net.instance.mine())?.key, mine);
        await _until(() => Net.instance.own?.joined ?? false, 'the room was not joined at an ordinary start');
      });
    });

    test('an account signed in to here is in its own room once the relay is reached; what its other device puts there comes to whoever listens, with the device that sent it', () async {
      final r = await relay();
      await startOn(r.url);
      await _until(() => Net.instance.own?.joined ?? false, 'the app never came into the account\'s own room');
      final own = Net.instance.own!, board = Net.instance.board!;
      expect([own.room, own.token], [OwnRoom.namesOf(mine, keys.public).room, OwnRoom.namesOf(mine, keys.public).token]);
      expect([own.device.length, own.device], [32, HubCarrier.device], reason: 'by the name this device says to the relay');
      // Its two routes carry what is sent by their name, and are none of the routes Settings lists, counts or switches.
      expect([board.carrier(OwnRoom.keptId), board.carrier(OwnRoom.liveId)], [same(own.kept), same(own.live)]);
      expect([for (final c in board.carriers) c.id], isNot(anyOf(contains(OwnRoom.keptId), contains(OwnRoom.liveId))));
      expect([for (final c in board.routes(Peer(id: keys.id, key: mine))) c.id], ['hub']);

      final got = <Received>[];
      Net.instance.listen(got.add);
      final desk = await computer(r.url);
      // By the room alone, so nothing but the room brought it.
      await desk.board.send(desk.me, Envelope(kind: 'mine', body: const {'t': 'from the computer'}), only: const {OwnRoom.liveId});
      await _until(() => got.any((x) => x.envelope.kind == 'mine'), 'what the computer put in the room never came');
      final came = got.firstWhere((x) => x.envelope.kind == 'mine');
      expect([came.envelope.body['t'], came.via, came.device, came.peer.id], ['from the computer', OwnRoom.liveId, 'desk', keys.id]);
      expect(board.used[keys.id]?.cameBy, isNot(OwnRoom.liveId), reason: 'nor is it put down as a route this account is on');
      Net.instance.unlisten(got.add);

      // What this device sends its own name goes there too where it is asked to, kept for the devices that are away,
      // now that it knows the account has another.
      await _until(() => own.siblings, 'the app never heard of the account\'s computer');
      expect(own.heard.keys, ['desk']);
      final kept = Envelope(kind: 'mine', body: const {'t': 'from the phone'});
      final d = await Net.instance.sendMine(kept, room: 'kept');
      // Kept there, after what the app said as it came in: that it is here.
      expect([d.sent, own.keeps(kept.id), r.hub.keptIn('ro:${own.room}')], [isTrue, isTrue, 2], reason: '${d.tried}');
      await _until(() => desk.got.any((x) => x.envelope.body['t'] == 'from the phone'), 'the computer never heard its phone');
      // And not where it isn't asked to: by the relay, as ever.
      final plain = Envelope(kind: 'mine', body: const {'t': 'by the relay alone'});
      final byRelay = await Net.instance.sendMine(plain, hubOnly: true);
      expect([byRelay.via, own.keeps(plain.id), r.hub.keptIn('ro:${own.room}')], ['hub', isFalse, 2]);
    });

    // A call answered, how a call stands, the profile and the vouches went to the account's other devices by the relay
    // alone (lib/voice/friend_calls.dart, lib/voice/remote_call.dart, lib/friends/buddies.dart), which hands them to
    // none of its devices on another relay (found as the room was made, 2026-12-07).
    test('what calls, the profile and vouches tell the account\'s other devices goes by its room too: kept, but for an asking made as the app starts and how a call is worked, which go live', () async {
      final r = await relay();
      await startOn(r.url);
      await _until(() => Net.instance.own?.joined ?? false, 'the app never came into the account\'s own room');
      final own = Net.instance.own!;
      // The relay hands what the room kept as the app signs in, and says when it has all been handed (Buddies waits
      // for it before asking the account's other devices again).
      await _until(() => !own.handingOver, 'the room never finished handing over');
      // Looked at as the sign-in is told, not every few milliseconds: on a quick machine the room has handed over a
      // little or nothing between two looks (Linux in CI, 2026-12-11).
      final hub = Net.instance.hub!;
      var handing = false;
      void look() => handing = handing || (hub.state.value == CarrierState.up && own.handingOver);
      hub.state.addListener(look);
      addTearDown(() => hub.state.removeListener(look));
      hub.redial('the way out changed');
      await _until(() => handing, 'signed in again, the room was never said to be handing over');
      await _until(() => own.joined && !own.handingOver, 'the room never finished handing over again');
      // The account's computer hears it by the room alone, as one on another relay does, and says it is here.
      final desk = await computer(r.url, roomOnly: true);
      await desk.board.send(desk.me, Envelope(kind: OwnRoom.helloKind, body: const {'d': 'desk'}, ack: false), only: const {OwnRoom.liveId});
      await _until(() => own.siblings, 'the app never heard of the account\'s computer');

      // What the app asks as it starts goes to the devices in the room now (Buddies.toOwnDevices, keep false); what it
      // tells, an asking a device's saying it is here has it make among it, is kept.
      final asked = Envelope(kind: Buddies.profileKind, body: const {'q': {'picture': 0}});
      final gave = Envelope(kind: Buddies.ownKind, body: const {'v': [], 'q': 1});
      expect([await Buddies.toOwnDevices(asked, keep: false), await Buddies.toOwnDevices(gave)], [isTrue, isTrue]);
      FriendCalls().answered(VoiceRing(VoiceChannel.make('call'), 'Ben', DateTime.now(), call: 'call-1'));
      RemoteCall().ask(RemoteCallState(device: 'desk', deviceName: 'Mac', channel: VoiceChannel.make('call'), heard: DateTime.now()), 'mute', true);
      bool answered(Envelope e) => e.kind == 'voice' && e.body['t'] == 'answered' && e.body['i'] == 'call-1';
      bool muted(Envelope e) => e.kind == 'voice' && e.body['t'] == 'rcc' && e.body['to'] == 'desk' && e.body['c'] == 'mute' && e.body['v'] == true;
      Envelope? came(List<Received> got, bool Function(Envelope e) which) => got.map((x) => x.envelope).where(which).firstOrNull;
      final all = [(Envelope e) => e.id == asked.id, (Envelope e) => e.id == gave.id, answered, muted];
      bool heardAll() => all.every((w) => came(desk.got, w) != null);
      for (var i = 0; i < 800 && !heardAll(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      String said(Envelope e) => e.kind == 'voice' ? 'voice ${e.body['t']}' : e.kind;
      expect(heardAll(), isTrue, reason: 'the computer never heard them all: ${desk.got.map((x) => said(x.envelope)).toList()}');
      // Kept there for a device that comes later, but for the asking, which the devices in the room have been asked,
      // and a call worked from here, which is nothing to one that comes later (it asks how a call stands as it opens).
      final ring = came(desk.got, answered)!, mute = came(desk.got, muted)!;
      await _until(() => own.keeps(gave.id) && own.keeps(ring.id), 'the room never kept them');
      expect([own.keeps(asked.id), own.keeps(mute.id)], [isFalse, isFalse]);
      final laptop = await computer(r.url, device: 'laptop', roomOnly: true);
      await _until(() => [gave.id, ring.id].every((id) => laptop.got.any((x) => x.envelope.id == id)), 'the laptop was never handed what the room kept');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(laptop.got.where((x) => x.envelope.id == mute.id || x.envelope.id == asked.id), isEmpty);
    });

    // A copy is handed to whoever listens and kept by them a moment later (lib/friends/friends.dart): the app closed in
    // that moment would never be handed it again, had the time moved already.
    test('the time the room is asked from next waits for whoever keeps what came to say it is kept, and stays where they can\'t say', () async {
      HubCarrier.markWait = const Duration(milliseconds: 120);
      addTearDown(() => HubCarrier.markWait = const Duration(seconds: 2));
      addTearDown(() => Net.instance.ownHandled = null);
      final r = await relay();
      final kept = Completer<void>();
      var asked = 0;
      Net.instance.ownHandled = () {
        asked++;
        return kept.future;
      };
      await startOn(r.url);
      await _until(() => Net.instance.own?.joined ?? false, 'the app never came into the account\'s own room');
      final own = Net.instance.own!;
      // Kept for this device, and for where the rooms are: here, the relay itself.
      final at = 'own_room_at|${own.device}|${own.hub.url}|${own.room}';
      await _until(() => asked > 0, 'whoever keeps what came was never asked whether it is kept');
      await _tick(100);
      expect(Net.instance.recall(at), '', reason: 'handed everything, and not all of it kept yet');
      kept.complete();
      await _until(() => Net.instance.recall(at).isNotEmpty, 'the join that was handed everything was never the one to ask from');
      final first = Net.instance.recall(at);
      expect(int.parse(first), greaterThan(0));

      // Signed in again, and whoever keeps what came can't say that they have (their store failed).
      var failed = 0;
      Net.instance.ownHandled = () {
        failed++;
        return Future<void>.error(StateError('the store is shut'));
      };
      Net.instance.hub!.redial('the way out changed');
      await _until(() => failed > 0, 'whoever keeps what came was never asked again');
      await _tick(100);
      expect(Net.instance.recall(at), first, reason: 'the next join is handed it all again');
    });

    // How the account's other devices come to know it has this one (Net._sayHere): until one has heard of another,
    // what it sends the account goes by its relay alone (sendToOwn), to a mailbox a device on another relay never opens.
    test('the app says it is here as it comes into the account\'s own room, by the room alone; not again that week, and again to a device heard for the first time', () async {
      Net.ownHelloAgain = const Duration(milliseconds: 50);
      addTearDown(() => Net.ownHelloAgain = const Duration(minutes: 1));
      final r = await relay();
      final app = AppState();
      await startOn(r.url, app);
      await _until(() => Net.instance.own?.joined ?? false, 'the app never came into the account\'s own room');
      final own = Net.instance.own!;
      await _until(() => r.hub.keptIn('ro:${own.room}') == 1, 'the app never said it is here');
      expect(r.hub.heldFor(keys.id), 0, reason: 'and nothing waits in the relay\'s mailbox for the account\'s name');

      // The account's computer comes in, and is handed it: which device, sealed with the key the account's share.
      final desk = await computer(r.url);
      await _until(() => desk.got.any((x) => x.envelope.kind == OwnRoom.helloKind), 'the computer never heard the app');
      final hello = desk.got.firstWhere((x) => x.envelope.kind == OwnRoom.helloKind);
      expect([hello.via, hello.device, hello.envelope.body['d'], hello.sealed, hello.peer.id], [OwnRoom.liveId, own.device, own.device, isTrue, keys.id]);

      // In the room again on a new connection, and started again with what the app kept: nothing more said that week.
      Net.instance.hub!.redial('the way out changed');
      await _until(() => !(Net.instance.own?.joined ?? true), 'the connection was never made again');
      await _until(() => Net.instance.own?.joined ?? false, 'the room was never joined again');
      await Net.instance.shutdown();
      await startOn(r.url, app);
      await _until(() => Net.instance.own?.joined ?? false, 'the room was never joined as the app started again');
      await _tick(300);
      expect(r.hub.keptIn('ro:${own.room}'), 1);

      // A device of the account it has not heard of: it says it is here again, and that one, in the room, hears it.
      final second = await computer(r.url, device: 'laptop');
      await second.board.send(second.me, Envelope(kind: OwnRoom.helloKind, body: const {'d': 'laptop'}, ack: false), only: const {OwnRoom.keptId});
      await _until(() => Net.instance.own!.heard.containsKey('laptop'), 'the app never heard the laptop');
      bool fromApp(Received x) => x.envelope.kind == OwnRoom.helloKind && x.device == own.device;
      await _until(() => second.got.where(fromApp).length == 2, 'the app never said it again: ${second.got.where(fromApp).length}');
      expect([r.hub.keptIn('ro:${own.room}'), r.hub.heldFor(keys.id)], [3, 0]);
      // Past the minute (a moment, here) the next device heard for the first time has it said again; one heard
      // already, not.
      await _tick(100);
      Future<void> deskHere() => desk.board.send(desk.me, Envelope(kind: OwnRoom.helloKind, body: const {'d': 'desk'}, ack: false), only: const {OwnRoom.keptId});
      await deskHere();
      await _until(() => second.got.where(fromApp).length == 3, 'the app never said it again for the computer');
      await _tick(100);
      await deskHere();
      await _tick(300);
      expect(second.got.where(fromApp), hasLength(3), reason: 'and no more for a device it has heard of');
    });

    test('moved to another relay, the room is joined there; with the account\'s key gone it is left, and with another account\'s it is that account\'s', () async {
      final one = await relay(), two = await relay();
      await startOn(one.url);
      await _until(() => Net.instance.own?.joined ?? false, 'the app never came into the account\'s own room');
      final first = Net.instance.own!;
      await Net.instance.setHub(two.url);
      await _until(() => Net.instance.own?.joined ?? false, 'the room was never joined on the relay moved to');
      final second = Net.instance.own!;
      expect([identical(second, first), identical(second.hub, Net.instance.hub), second.room], [isFalse, isTrue, first.room]);
      expect([first.joined, first.state.value], [isFalse, CarrierState.off]);
      expect(Net.instance.board!.carrier(OwnRoom.keptId), same(second.kept));

      // Signed out of the account: no key, no room, and nothing to send its own name with.
      secrets.remove(Me.mineSecret);
      await Net.instance.rereadMine();
      expect([Net.instance.own, Net.instance.board!.carrier(OwnRoom.keptId), Net.instance.board!.carrier(OwnRoom.liveId)], [isNull, isNull, isNull]);
      expect([second.joined, second.state.value], [isFalse, CarrierState.off]);
      final none = await Net.instance.sendMine(Envelope(kind: 'mine'), room: 'kept');
      expect([none.sent, none.tried], [isFalse, ['no account here to send to']]);

      // Another account signed in to: its own room, joined on the relay's route as it stands.
      final next = NetCrypto.randomBytes(32);
      secrets[Me.mineSecret] = NetCrypto.hex(next);
      await Net.instance.rereadMine();
      expect(Net.instance.own?.room, OwnRoom.namesOf(next, keys.public).room);
      await _until(() => Net.instance.own?.joined ?? false, 'the next account\'s room was never joined');
      // The key read again and found the same: the room held is the one kept.
      final held = Net.instance.own;
      await Net.instance.rereadMine();
      expect(Net.instance.own, same(held));

      await Net.instance.shutdown();
      expect([Net.instance.own, held!.joined], [isNull, isFalse]);
    });
  });
}
