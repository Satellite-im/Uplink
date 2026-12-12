import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ghost_relay/circle_grants.dart';
import 'package:ghost_relay/circle_relays.dart';
import 'package:ghost_relay/federation.dart';
import 'package:ghost_relay/files_roster.dart';
import 'package:ghost_relay/hop.dart';
import 'package:ghost_relay/hop_link.dart';
import 'package:ghost_relay/move.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/public_relays.dart';
import 'package:test/test.dart';

import 'fed_support.dart';

/// Audit of 2026-12-11, federation's part (M3, M5, L5, L6, L7, and the place a guest is counted by): each test fails
/// without its fix. Relays are real hubs with real federation, linked in memory (fed_support.dart); the hop test
/// listens on 127.0.0.1 alone.

String hex(List<int> b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

/// A person's or an owner's key, signing grants as the app does (circle_grants.dart, CircleGrant.canonical).
class Key {
  Key() : scalar = someBytes(32) {
    public = P256.publicOf(scalar);
  }
  final List<int> scalar;
  late final List<int> public;
  String get hexKey => hex(public);
  String get id => FilesRoster.idOf(public);
  String signHex(List<int> m) => hex(P256.sign(scalar, m, someBytes(32)));
  Map<String, Object?> sign(Map<String, Object?> body) {
    final m = {...body, 'by': id, 'key': hexKey};
    return {...m, 'sig': base64.encode(P256.sign(scalar, CircleGrant.canonical(m), someBytes(32)))};
  }
}

/// A grant body for [relay] in [room], naming [owner] as the circle's owner, through the official relay at [via].
Map<String, Object?> grantBody(String relay, String room, String owner, DateTime now, {String roster = '', int days = 89, String via = 'o.test'}) => {
      't': 'relay-grant',
      'v': 1,
      'relay': relay,
      'addr': 'ghost-relay://$relay?via=wss%3A%2F%2F$via%2Fhub',
      'room': room,
      'owner': owner,
      'disk': 1 << 30,
      'up': 0,
      'down': 0,
      'until': now.add(Duration(days: days)).millisecondsSinceEpoch,
      'roster': roster,
    };

/// [owner]'s admin list at generation [gv] naming [admins] (circle_grants.dart, adminList).
String rosterOf(Key owner, int gv, List<Key> admins) {
  final g = {for (final a in admins) a.id: owner.signHex(utf8.encode('ghost-circle admin|${owner.hexKey}|${a.id}'))};
  final sorted = Map.fromEntries(g.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
  final gs = owner.signHex(utf8.encode('ghost-circle grants|${owner.hexKey}|$gv|${jsonEncode(sorted)}'));
  return base64.encode(utf8.encode(jsonEncode({'g': sorted, 'gs': gs, 'gv': gv, 'o': owner.hexKey})));
}

/// [h], a relay with no address played by hand, dials [to] asking to stay and showing [grants]: the answer.
Future<Map> linkShowing(HandRelay h, TestRelay to, List<Map<String, Object?>> grants) async {
  final (mine, theirs) = MemSocket.pair();
  h.socket = mine;
  final first = Completer<Map>(), second = Completer<Map>();
  mine.incoming.listen((d) {
    if (d is List<int>) {
      h.frames.add(d);
      return;
    }
    final m = jsonDecode(d as String) as Map;
    if (!first.isCompleted) {
      first.complete(m);
    } else if (!second.isCompleted) {
      second.complete(m);
    } else {
      h.said.add(m);
    }
  }, onDone: () {
    if (!second.isCompleted) second.complete({'closed': true});
  });
  to.hub.attach(theirs);
  final hello = await first.future;
  final c = someBytes(32);
  final sig = P256.sign(h.scalar, Federation.dialBytes(nonce: unhex(hello['hello'] as String), dialler: h.id, answerer: (hello['relay'] as Map)['id'] as String, c: c, dialled: to.url, url: '', stay: true), someBytes(32));
  mine.add(jsonEncode({'fed': 1, 'id': h.id, 'key': base64Encode(h.key), 'sig': base64Encode(sig), 'c': hex(c), 'stay': true, 'grants': grants}));
  return h.answer = await second.future.timeout(const Duration(seconds: 120));
}

/// A hop's far end that goes nowhere: what [Hop.toRelay] gives in the hop test.
class _NowherePipe extends HopPipe {
  bool _ended = false;
  @override
  bool get ended => _ended;
  @override
  bool get hasRoom => true;
  @override
  void send(List<int> bytes) {}
  @override
  void end() => _ended = true;
  @override
  void pause() {}
  @override
  void resume() {}
}

void main() {
  const room = '0123456789abcdef0123456789abcdef';
  const long = Timeout(Duration(minutes: 15));

  // ---------------------------------------------------------------------------------------------------------------
  // M3. A grant is believed only where the owner it names is the one the circle's Files space is kept for.
  group('M3: a circle relay\'s grant is believed only of the circle\'s Files space\'s owner', () {
    late FakeNet net;
    late TestRelay o;
    late CircleGrantChecks checks;
    late int checked;
    final circleRoom = roomHashOf(room);
    setUp(() {
      net = FakeNet();
      checks = CircleGrantChecks();
      checked = 0;
      // As bin/relay.dart wires it with GHOST_FED_CIRCLES=on, counting the grants that reach the verifier.
      o = TestRelay(net, 'o.test', circles: true, withdrawCheck: checks.withdraw, grantCheck: (g, {required relay, required now}) {
        checked++;
        return checks.grant(g, relay: relay, now: now);
      });
    });

    test('a stranger who names itself the owner is no circle relay; the real owner\'s relay is, and the owner can withdraw it', () async {
      final owner = Key();
      net.roomOwners[circleRoom] = owner.id;
      for (var i = 0; i < 3; i++) {
        final mallory = HandRelay(), made = Key();
        final answer = await linkShowing(mallory, o, [made.sign(grantBody(mallory.id, circleRoom, made.id, net.clock))]);
        expect(answer['ok'], isTrue);
        expect(answer.containsKey('standing'), isFalse, reason: 'a key that calls itself the owner is not the owner');
        expect(answer.containsKey('stay'), isFalse);
        expect(o.fed.hopTo(mallory.id), isNull);
      }
      expect(checked, 0, reason: 'and none of it cost a signature check, or reached the verifier');
      expect(o.fed.circleRelaysFor(circleRoom), isEmpty);
      final real = HandRelay();
      final answer = await linkShowing(real, o, [owner.sign(grantBody(real.id, circleRoom, owner.id, net.clock))]);
      expect(answer, allOf(containsPair('ok', true), containsPair('stay', true), containsPair('standing', 'circle')));
      expect(o.fed.circleRelaysFor(circleRoom).map((r) => r.relay), [real.id]);
      final w = owner.sign({'t': 'relay-withdraw', 'v': 1, 'relay': real.id, 'room': circleRoom, 'at': net.clock.millisecondsSinceEpoch});
      expect(o.fed.withdraw(w), isTrue);
    }, timeout: long);

    test('a circle with no Files space has no circle relays', () async {
      final owner = Key(), real = HandRelay();
      final answer = await linkShowing(real, o, [owner.sign(grantBody(real.id, circleRoom, owner.id, net.clock))]);
      expect(answer['ok'], isTrue);
      expect(answer.containsKey('standing'), isFalse);
      expect(checked, 0);
    }, timeout: long);

    test('a circle handed to its owner\'s new keys: the grant names the new id, the space is kept under the old', () async {
      final old = Key(), now = Key(), other = Key();
      net.roomOwners[circleRoom] = old.id;
      expect(o.moves.take(MoveStatement.make(old.scalar, now.scalar, t: net.clock.millisecondsSinceEpoch, nonce: () => someBytes(32))).entry, isNotNull);
      final wrong = HandRelay();
      expect((await linkShowing(wrong, o, [other.sign(grantBody(wrong.id, circleRoom, other.id, net.clock))])).containsKey('standing'), isFalse);
      final real = HandRelay();
      expect((await linkShowing(real, o, [now.sign(grantBody(real.id, circleRoom, now.id, net.clock))]))['standing'], 'circle');
    }, timeout: long);

    test('an admin list is kept by its room and its owner: a made-up owner\'s says nothing of the real one\'s', () {
      final now = net.clock;
      final owner = Key(), admin = Key(), relay = 'ab' * 16;
      final realGrant = admin.sign(grantBody(relay, circleRoom, owner.id, now, roster: rosterOf(owner, 3, [admin])));
      expect(checks.grant(realGrant, relay: relay, now: now), circleRoom);
      final fakeOwner = Key(), fakeAdmin = Key(), fakeRelay = 'cd' * 16;
      final poison = fakeAdmin.sign(grantBody(fakeRelay, circleRoom, fakeOwner.id, now, roster: rosterOf(fakeOwner, 1 << 50, [fakeAdmin])));
      checks.grant(poison, relay: fakeRelay, now: now);
      expect(checks.grant(realGrant, relay: relay, now: now), circleRoom, reason: 'the real admins\' grant is still believed');
      // And an older list of the real owner's is still refused.
      final older = admin.sign(grantBody(relay, circleRoom, owner.id, now, roster: rosterOf(owner, 2, [admin])));
      expect(checks.grant(older, relay: relay, now: now), isNull);
    }, timeout: long);

    test('grants said again on a link are counted, the same one is not checked twice, and a stranger\'s cost nothing', () async {
      final owner = Key(), c = HandRelay();
      net.roomOwners[circleRoom] = owner.id;
      final good = owner.sign(grantBody(c.id, circleRoom, owner.id, net.clock));
      expect((await linkShowing(c, o, [good]))['standing'], 'circle');
      expect(checked, 1);
      // The same grant, and with it eight a made-up owner's admin signed (each a list of twelve admins).
      final made = Key(), admins = [for (var i = 0; i < 12; i++) Key()];
      final roster = rosterOf(made, 1, admins);
      final junk = [for (var i = 0; i < 8; i++) admins.first.sign(grantBody(c.id, hex(someBytes(32)), made.id, net.clock, roster: roster))];
      for (var i = 0; i < 5; i++) {
        c.socket.add(jsonEncode({'t': 'grants', 'grants': [good, ...junk]}));
      }
      await pumpEventQueue();
      expect(checked, 1, reason: 'the one held already is not checked again; the made-up owner\'s never are');
      expect(o.fed.linkedWith(c.id), isTrue);
      // A minute on: a new grant in every frame, thirty frames at once. Only so many frames a minute are read.
      await net.pass(const Duration(seconds: 61));
      for (var i = 0; i < 30; i++) {
        c.socket.add(jsonEncode({'t': 'grants', 'grants': [owner.sign(grantBody(c.id, circleRoom, owner.id, net.clock, days: 60 - i))]}));
      }
      await pumpEventQueue();
      expect(checked, 1 + Federation.grantsAMinute);
      expect(o.fed.linkedWith(c.id), isTrue);
    }, timeout: long);

    test('a relay whose rooms are elsewhere asks the rooms\' relay whose a circle is, and keeps what it knew while that is down', () async {
      final urls = ['wss://main.test/hub', 'wss://edge.test/hub'];
      final main = TestRelay(net, 'main.test', seed: 11, keep: urls);
      // The relay a circle relay dials: its own Files store says nothing of anyone's circle.
      final edge = TestRelay(net, 'edge.test', seed: 12, keep: urls, roomHome: main.url, circles: true, grantCheck: checks.grant, withdrawCheck: checks.withdraw, knowsOwners: false);
      await net.pass(const Duration(seconds: 1));
      await net.settle();
      expect(edge.fed.roomsAway, isTrue);
      final owner = Key(), other = Key();
      final secondRoom = roomHashOf('fedcba9876543210fedcba9876543210');
      net.roomOwners[circleRoom] = owner.id;
      net.roomOwners[secondRoom] = other.id;
      final mallory = HandRelay(), made = Key();
      expect((await linkShowing(mallory, edge, [made.sign(grantBody(mallory.id, circleRoom, made.id, net.clock, via: 'edge.test'))])).containsKey('standing'), isFalse);
      final real = HandRelay();
      final grant = owner.sign(grantBody(real.id, circleRoom, owner.id, net.clock, via: 'edge.test'));
      expect((await linkShowing(real, edge, [grant]))['standing'], 'circle', reason: 'the rooms\' relay named the owner');
      // The rooms' relay goes: the circle relay that was believed dials again and stays; one nobody asked after doesn't.
      net.down.add(main.url);
      net.relays.remove(main.host);
      net.cut(main.url);
      net.cut(edge.url);
      await net.settle();
      expect(edge.fed.roomsAway, isFalse);
      await net.pass(const Duration(minutes: 30));
      expect((await linkShowing(real, edge, [grant]))['standing'], 'circle', reason: 'what the rooms\' relay said still stands');
      final late_ = HandRelay();
      expect((await linkShowing(late_, edge, [other.sign(grantBody(late_.id, secondRoom, other.id, net.clock, via: 'edge.test'))])).containsKey('standing'), isFalse, reason: 'nothing new is believed while nobody can be asked');
    }, timeout: long);
  });

  // ---------------------------------------------------------------------------------------------------------------
  // M5. Moves from a relay that isn't kept: so many a day, under the checks' budget, and never said on.
  test('M5: a stranger relay\'s made-up moves are held to a few, wait their turn to be checked, and are said to nobody', () async {
    final net = FakeNet();
    final urls = ['wss://a.test/hub', 'wss://b.test/hub'];
    final a = TestRelay(net, 'a.test', seed: 1, keep: urls, shipped: true);
    final b = TestRelay(net, 'b.test', seed: 2, keep: urls, shipped: true);
    await net.pass(const Duration(seconds: 1));
    await net.settle();
    final h = HandRelay();
    expect((await h.link(a))['ok'], isTrue);
    final t = net.clock.millisecondsSinceEpoch;
    Map<String, Object?> made() => {'fed': 'move', 'entry': {'move': MoveStatement.make(someBytes(32), someBytes(32), t: t, nonce: () => someBytes(32))}};
    final first = [for (var i = 0; i < 30; i++) made()], second = [for (var i = 0; i < 40; i++) made()];
    first.forEach(h.say);
    await pumpEventQueue();
    await net.settle();
    expect(a.moves.count, 20, reason: 'twenty signature checks a second for everyone, as shipped: the rest were passed over');
    await net.pass(const Duration(seconds: 2));
    second.forEach(h.say);
    await pumpEventQueue();
    await net.pass(const Duration(seconds: 2));
    second.forEach(h.say);
    await pumpEventQueue();
    await net.settle();
    expect(a.moves.count, Federation.movesALinkADay, reason: 'one relay\'s share of new moves in a day');
    expect(b.moves.count, 0, reason: 'none was said on to the relay it keeps linked');
    // Not as their windows close, nor to a relay that links afresh.
    await net.pass(const Duration(days: 8));
    net.cut(a.url);
    net.cut(b.url);
    await net.pass(const Duration(minutes: 2));
    await net.settle();
    expect(a.fed.linkedWith(b.id), isTrue);
    expect(b.moves.count, 0);
    // A move a kept relay took itself is still said to the others.
    final real = MoveStatement.make(someBytes(32), someBytes(32), t: net.clock.millisecondsSinceEpoch, nonce: () => someBytes(32));
    expect(b.moves.take(real).entry, isNotNull);
    await net.settle();
    expect(a.moves.of(real['o'] as String), isNotNull);
  }, timeout: long);

  // ---------------------------------------------------------------------------------------------------------------
  // L5. Others' records: each giver has a share of the places.
  test('L5: records flooded by a stranger relay don\'t push out a friend\'s record', () async {
    final net = FakeNet();
    // The pool is 10,000 as shipped; 40 here, so the test signs 40 records and not 10,000.
    final a = TestRelay(net, 'a.test', seed: 1, maxOthers: 40);
    final b = TestRelay(net, 'b.test', seed: 2);
    final alice = Install(), bob = Install();
    await alice.signIn(a);
    await bob.signIn(b);
    await alice.giveHome(a);
    await bob.giveHome(b);
    alice.say({'dir': 'home', 'rec': bob.record([b.url], n: 5)});
    await net.settle();
    final h = HandRelay();
    expect((await h.link(a))['ok'], isTrue);
    for (var i = 0; i < 40; i++) {
      h.say({'fed': 'home', 'rec': homeRecord(someBytes(32), ['wss://nowhere.test/hub'])});
    }
    await net.settle();
    expect(a.fed.homes.others, lessThanOrEqualTo(1 + Federation.othersLeast), reason: 'a relay with no address has a sixteenth of the places in six hours, eight at least');
    final sent = alice.send(bob.id, [4, 5, 6]);
    await net.settle();
    expect(alice.answerTo(sent), containsPair('fed', true), reason: 'bob\'s record is still held: it crosses to his relay');
    expect(bob.frames, hasLength(1));
  }, timeout: long);

  // ---------------------------------------------------------------------------------------------------------------
  // L6. Manage requests: a share for each connection and each relay asked.
  test('L6: one app asking a relay that never answers holds a few places, and anyone else is still passed on', () async {
    final net = FakeNet();
    final o = TestRelay(net, 'o.test', circles: true);
    final silent = HandRelay();
    expect((await silent.link(o, stay: true))['ok'], isTrue);
    final mallory = Install(), alice = Install();
    await mallory.signIn(o);
    await alice.signIn(o);
    for (var i = 0; i < Federation.manageMost; i++) {
      mallory.say({'dir': 'relay-manage', 'relay': silent.id, 'm': {'n': 'x'}});
    }
    await pumpEventQueue();
    expect(mallory.said.where((m) => m['dir'] == 'relay-manage' && m['err'] == 'busy'), hasLength(Federation.manageMost - Federation.manageEach));
    alice.say({'dir': 'relay-manage', 'relay': silent.id, 'm': {'n': 'y'}});
    await pumpEventQueue();
    expect(alice.said.where((m) => m['dir'] == 'relay-manage'), isEmpty, reason: 'passed to the relay, and waiting for it');
    expect(silent.said.where((m) => m['t'] == 'manage'), hasLength(Federation.manageEach + 1));
    await net.pass(const Duration(seconds: 16));
    expect(alice.said.last, containsPair('err', 'down'));
  }, timeout: long);

  // ---------------------------------------------------------------------------------------------------------------
  // L7. A circle relay's hops: where its link carries no more, the place holding the most gives one up.
  test('L7: one address holding every hop to a circle relay gives its oldest up to another address', () async {
    final relay = 'ab' * 16;
    // The link's places, eight here (64 as shipped).
    final far = <_NowherePipe>[];
    final hop = Hop(to: const {})
      ..toRelay = (r) {
        far.removeWhere((p) => p.ended);
        if (r != relay || far.length >= 8) return null;
        final p = _NowherePipe();
        far.add(p);
        return p;
      };
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen(hop.handle);
    Future<WebSocket> open(String from) => WebSocket.connect('ws://127.0.0.1:${server.port}/hop?relay=$relay', headers: {'x-forwarded-for': from});
    final held = <WebSocket>[];
    addTearDown(() async {
      for (final ws in held) {
        await ws.close().catchError((_) {});
      }
    });
    for (var i = 0; i < 8; i++) {
      held.add(await open('198.51.100.1'));
    }
    expect(hop.toRelayOpen(relay, place: '198.51.100.1'), 8);
    // Another address: carried, each time, until the two hold the same.
    for (var i = 0; i < 4; i++) {
      held.add(await open('203.0.113.7'));
    }
    expect(hop.toRelayOpen(relay, place: '203.0.113.7'), 4);
    expect(hop.toRelayOpen(relay, place: '198.51.100.1'), 4);
    expect(hop.toRelayOpen(relay), 8);
    // Neither is made to give up what is left: a fifth for either is refused, as a full link was before.
    await expectLater(open('203.0.113.7'), throwsA(isA<WebSocketException>()));
    await expectLater(open('198.51.100.1'), throwsA(isA<WebSocketException>()));
    expect(hop.toRelayOpen(relay), 8);
  }, timeout: long);

  test('L7: relays that ask to share with everyone are counted by the wider range too', () {
    final at = DateTime.utc(2026, 12, 11);
    final book = PublicBook(const PublicConfig(on: true), now: () => at);
    String name(int i) => i.toRadixString(16).padLeft(32, '0');
    // A /48 each out of one /32, as a tunnel broker hands them out.
    for (var i = 0; i < 8; i++) {
      expect(book.hello(name(i), '2001:db8:${(i + 1).toRadixString(16)}::1').state, 'waiting');
    }
    expect(book.hello(name(8), '2001:db8:99::1').state, 'full');
    expect(book.hello(name(9), '2001:db9:1::1').state, 'waiting', reason: 'another /32 has its own');
    // And a /24 each out of one /16.
    for (var i = 0; i < 8; i++) {
      expect(book.hello(name(20 + i), '198.18.$i.1').state, 'waiting');
    }
    expect(book.hello(name(28), '198.18.200.1').state, 'full');
    expect(book.hello(name(29), '198.19.0.1').state, 'waiting');
  });

  // ---------------------------------------------------------------------------------------------------------------
  // The place a connection on another relay is counted by on the rooms' relay.
  test('a guest\'s place reaches the rooms\' relay as the relay it is on and a mark, never its address', () async {
    final net = FakeNet();
    final urls = ['wss://main.test/hub', 'wss://edge.test/hub'];
    final main = TestRelay(net, 'main.test', seed: 1, keep: urls);
    final edge = TestRelay(net, 'edge.test', seed: 2, keep: urls, roomHome: main.url);
    await net.pass(const Duration(seconds: 1));
    await net.settle();
    final places = <String>[];
    final hubs = main.fed.onGuest;
    // As a hub that takes the place does: by name.
    main.fed.onGuest = (int link, int u, String id, String device, Object data, {String place = ''}) {
      places.add(place);
      hubs(link, u, id, device, data);
    };
    final over = edge.fed.homeLinkNumber!;
    final someone = Install(), other = Install();
    const present = '{"present":true,"key":"AAAA"}';
    expect(edge.fed.roomTo(7001, someone.id, 'phone', present, over: over, place: '203.0.113.5'), isTrue);
    expect(edge.fed.roomTo(7002, other.id, 'phone', present, over: over, place: '203.0.113.5'), isTrue);
    expect(edge.fed.roomTo(7003, other.id, 'laptop', present, over: over, place: '198.51.100.9'), isTrue);
    // A relay from before says none; and words that open nothing carry none.
    expect(edge.fed.roomTo(7004, other.id, 'tablet', present, over: over), isTrue);
    expect(edge.fed.roomTo(7001, someone.id, 'phone', '{"dir":"rooms"}', over: over, place: '203.0.113.5'), isTrue);
    await pumpEventQueue();
    expect(places, hasLength(5));
    final mark = edge.fed.placeMark('203.0.113.5');
    expect(mark, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(places[0], '${edge.id}|$mark');
    expect(places[1], places[0], reason: 'the same place, the same mark');
    expect(places[2], '${edge.id}|${edge.fed.placeMark('198.51.100.9')}');
    expect(places[2], isNot(places[0]));
    expect(places[3], '${edge.id}|');
    expect(places[4], '${edge.id}|');
    expect(places.join(), isNot(contains('203.0.113')));
    expect(main.fed.placeMark('203.0.113.5'), isNot(mark), reason: 'each relay\'s secret is its own');
  }, timeout: long);
}
