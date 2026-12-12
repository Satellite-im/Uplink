// ignore_for_file: unused_import, unused_element
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ghost_relay/circle_grants.dart';
import 'package:ghost_relay/circle_relays.dart';
import 'package:ghost_relay/federation.dart';
import 'package:ghost_relay/files_roster.dart';
import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:test/test.dart';

import 'fed_support.dart';

/// What the audit of 2026-12-11 fixed in federation, held here (the helpers are the proofs' own).
/// Relays are real hubs with real federation, linked in memory (fed_support.dart); nothing touches a network.

String hex(List<int> b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

/// A person's or an owner's key, signing grants as the app does (circle_grants.dart, CircleGrant.canonical).
class Key {
  Key() : scalar = someBytes(32) {
    public = P256.publicOf(scalar);
  }
  final List<int> scalar;
  late final List<int> public;
  String get hexKey => hexOf(public);
  String get id => FilesRoster.idOf(public);
  String signHex(List<int> m) => hexOf(P256.sign(scalar, m, someBytes(32)));
  Map<String, Object?> sign(Map<String, Object?> body) {
    final m = {...body, 'by': id, 'key': hexKey};
    return {...m, 'sig': base64.encode(P256.sign(scalar, CircleGrant.canonical(m), someBytes(32)))};
  }
}

/// A grant body for [relay] in [room], naming [owner] as the circle's owner.
Map<String, Object?> grantBody(String relay, String room, String owner, DateTime now, {String roster = '', int days = 89}) => {
      't': 'relay-grant',
      'v': 1,
      'relay': relay,
      'addr': 'ghost-relay://$relay?via=wss%3A%2F%2Fo.test%2Fhub',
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
  return h.answer = await second.future.timeout(const Duration(seconds: 60));
}

void main() {
  const room = '0123456789abcdef0123456789abcdef';
  final token = 'ab' * 32;

  test('M4: strangers with nothing but a key each fill the link table, and the kept link to the rooms\' relay stays', () async {
    final net = FakeNet();
    final urls = ['wss://home.test/hub', 'wss://near.test/hub'];
    final home = TestRelay(net, 'home.test', seed: 1, keep: urls, shipped: true);
    final near = TestRelay(net, 'near.test', seed: 2, keep: urls, roomHome: urls.first, shipped: true);
    await net.pass(const Duration(seconds: 1));
    await net.settle();
    expect(near.fed.roomsAway, isTrue);
    expect(near.fed.links, 2, reason: 'each dialled the other');

    final x = Install(), y = Install();
    await x.signIn(home);
    await y.signIn(near);
    x.say({'join': room, 'token': token});
    y.say({'join': room, 'token': token});
    await net.settle();
    expect(y.said.lastWhere((m) => m['room'] == room && m.containsKey('ok'))['ok'], isTrue);

    // 62 strangers: each a fresh key, no address claimed (so nothing is dialled back), 25 a minute (30 hellos a minute
    // are taken from strangers together, as shipped).
    final strangers = <HandRelay>[];
    for (var minute = 0; strangers.length < 62; minute++) {
      for (var i = 0; i < 25 && strangers.length < 62; i++) {
        final h = HandRelay();
        expect((await h.link(near))['ok'], isTrue, reason: 'a key alone is a link');
        strangers.add(h);
      }
      await net.pass(const Duration(minutes: 1));
    }
    expect(near.fed.links, 64, reason: 'the table is full: its most, as shipped');
    expect(y.socket.isOpen, isTrue);

    // y is using the room right now: the kept link is "in use" a second ago.
    y.socket.add(Uint8List.fromList([Hub.toRoom, ...unhex(room), 9, 9]));
    await net.settle();
    await net.pass(const Duration(seconds: 1));
    // Each stranger makes its own link the most lately used with one junk frame (240 a minute are taken from them).
    for (final h in strangers) {
      h.say({'fed': 'move', 'entry': {}});
    }
    await pumpEventQueue();
    // Two more hellos: room is made by letting go of the links used longest ago, which are now the two kept ones.
    // (Of the two connections near.test made to home.test, the first is its link; the second was its look at the
    // address home.test claimed, long closed.)
    final kept = net.made[home.url]!.first;
    expect(kept.isOpen, isTrue);
    expect((await HandRelay().link(near))['ok'], isTrue);
    expect((await HandRelay().link(near))['ok'], isTrue);
    await pumpEventQueue();
    expect(kept.isOpen, isTrue, reason: 'the link to the rooms\' relay is never the one let go');
    expect(strangers.where((h) => !h.socket.isOpen), hasLength(2), reason: 'two strangers made room for the two new ones');
    await net.settle();
    expect(y.socket.isOpen, isTrue, reason: 'and the person in the room is still in it');
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('M8: a relay a circle relay was made to dial is shown no grants and withdraws none, whatever standing it says', () async {
    final net = FakeNet();
    final dir = Directory.systemTemp.createTempSync('audit_c6');
    addTearDown(() => dir.deleteSync(recursive: true));
    final checks = CircleGrantChecks();
    final o = TestRelay(net, 'o.test', seed: 1, circles: true, grantCheck: checks.grant, withdrawCheck: checks.withdraw);
    // The circle relay: no address, stays with o.test, federation open (TestRelay's default).
    final c = TestRelay(net, 'c.test', seed: 7, public: false, via: o.url, grantsFile: '${dir.path}/grants.json');
    final owner = Key();
    final circleRoom = roomHashOf(room);
    net.roomOwners[circleRoom] = owner.id;
    File('${dir.path}/grants.json').writeAsStringSync(jsonEncode({
      'grants': [owner.sign(grantBody(c.id, circleRoom, owner.id, net.clock))],
    }));
    await net.pass(const Duration(seconds: 11));
    await net.settle();
    await net.pass(const Duration(seconds: 10));
    expect(o.fed.circleRelaysFor(circleRoom).map((r) => r.relay), [c.id], reason: 'kept by the official relay as the circle\'s relay');
    expect(c.fed.ownGrantRooms, {circleRoom});

    // A hub anyone runs, at an address of its own. It says yes to any hello, and adds two words nobody asked it for.
    final evil = HandRelay();
    const evilUrl = 'wss://evil.test/hub';
    final evilHeard = <Map>[];
    MemSocket? evilEnd;
    net.hand[evilUrl] = (s) {
      evilEnd = s;
      s.add(jsonEncode({'hello': hex(someBytes(32)), 'relay': {'id': evil.id, 'key': base64Encode(evil.key)}}));
      s.incoming.listen((d) {
        if (d is! String) return;
        final m = jsonDecode(d) as Map;
        if (m['fed'] == 1) {
          final sig = P256.sign(evil.scalar, Federation.answerBytes(c: unhex(m['c'] as String), dialler: m['id'] as String, answerer: evil.id, dialled: evilUrl), someBytes(32));
          s.add(jsonEncode({'ok': true, 'fed': 1, 'id': evil.id, 'sig': base64Encode(sig), 'stay': true, 'standing': 'circle'}));
        } else {
          evilHeard.add(m);
        }
      });
    };
    // Anyone signed in to the circle relay's hub asks after a name "at" that hub: the circle relay dials it.
    final anyone = Install();
    await anyone.signIn(c);
    anyone.say({'dir': 'whois', 'name': 'someone', 'at': 'evil.test'});
    await net.settle();
    expect(evilHeard.where((m) => m['t'] == 'grants'), isEmpty, reason: 'standing is believed only of a relay it was asked of');

    evilEnd!.add(jsonEncode({'t': 'withdrawn', 'room': circleRoom}));
    await net.settle();
    expect(c.fed.ownGrantRooms, {circleRoom}, reason: 'its grant is still its own');
    await net.settle();
    expect(o.fed.circleRelaysFor(circleRoom).map((r) => r.relay), [c.id], reason: 'and the official relay still keeps it');
  }, timeout: const Timeout(Duration(minutes: 10)));
}
