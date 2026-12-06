import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/standalone/chats.dart';

import 'support/hub_pair.dart';
import 'support/relay_app.dart';
import 'support/relay_net.dart';

/// Uplink's official relays as one network (Matt, 2026-12-06: "All official relays should work together in a mesh so
/// usernames are not suffixed and all users can be on different relays and still part of the same overall network";
/// then, of a Mac on New Jersey whose friends on the box had become `kevin@deepspaceshipping.co` and that could send to
/// nobody, "Fix it, then release", "also make sure all old messages and stuff still load and history and whatnot").
/// Real hubs with real federation in memory (test/support/relay_net.dart), named as the box and New Jersey are.
void main() {
  late RelayNet net;
  late MemoryHub box, ewr;
  final apps = <RelayApp>[];

  Future<RelayApp> app(String name, MemoryHub relay, {RelayApp? again}) async {
    final x = RelayApp(net, name, relay, keys: again?.keys, kept: again == null ? null : Map.of(again.choices));
    if (again != null) x.list = again.list;
    apps.add(x);
    await x.start();
    return x;
  }

  setUp(() {
    net = RelayNet();
    box = net.relay('deepspaceshipping.co');
    ewr = net.relay('ewr.deepspaceshipping.co');
  });
  tearDown(() async {
    for (final x in apps) {
      await x.stop();
    }
    apps.clear();
  });

  /// Kevin on the box and Matt on New Jersey, friends: Matt added him by his plain username.
  Future<(RelayApp, RelayApp)> friends() async {
    final kevin = await app('kevin', box), matt = await app('matt', ewr);
    await matt.buddies.add('kevin');
    await until(() => kevin.buddies.requests.isNotEmpty, 'the request never reached Kevin');
    await kevin.buddies.accept(kevin.buddies.requests.single);
    await until(() => matt.buddies.friends.isNotEmpty, 'his yes never reached Matt');
    await until(() => kevin.buddies.friends.single.home != null && matt.buddies.friends.single.homeCount > 0, 'they never heard where each other lives');
    return (kevin, matt);
  }

  test('on two official relays, a plain username is found on the box, friends are named plainly, and write both ways', () async {
    final (kevin, matt) = await friends();
    final k = matt.buddies.friends.single, m = kevin.buddies.friends.single;
    expect([k.username, m.username], ['kevin', 'matt'], reason: 'no relay after either name: one network');
    expect([matt.buddies.elsewhere(k), matt.buddies.sameNetwork(k)], [true, true], reason: 'still on another relay underneath, for what only goes within one');
    // What the box keeps for every one of Uplink's relays reaches him as if he were here (Matt, 2026-12-06, of a picture
    // sent in a DM: "it said that i'm on a different relay"): pictures and files, Stardust, calls, who is here, and he
    // is in the lists a circle's invite is sent from.
    expect([matt.buddies.beyond(k), matt.buddies.apart(k), kevin.buddies.beyond(m), kevin.buddies.apart(m)], [false, false, false, false]);
    expect(matt.buddies.roomFriends.map((b) => b.id), [kevin.id]);
    expect([matt.homes.onOfficial, matt.homes.directoryHost, kevin.homes.directoryHost], [true, 'deepspaceshipping.co', null]);

    final there = await matt.write(kevin, 'hello from New Jersey');
    expect(there.sent, isTrue);
    await until(() => matt.acked.contains(there.id) || there.acked, 'his answer never came back');
    final back = await kevin.write(matt, 'hello from Seattle');
    expect(back.sent, isTrue);
    await until(() => kevin.acked.contains(back.id) || back.acked, 'the answer never came back');
    expect(kevin.texts, [(from: matt.id, text: 'hello from New Jersey')]);
    expect(matt.texts, [(from: kevin.id, text: 'hello from Seattle')]);
  });

  test('a friend kept as name@relay for another official relay is plain again when the app starts, and still reached', () async {
    final (kevin, matt) = await friends();
    // As 0.13.21 left it: Kevin labelled by the box's name.
    final list = (jsonDecode(matt.list) as List).cast<Map<String, Object?>>();
    for (final b in list) {
      if (b['i'] == kevin.id) b['u'] = 'kevin@deepspaceshipping.co';
    }
    matt.list = jsonEncode(list);
    await matt.stop();
    apps.remove(matt);
    final again = await app('matt', ewr, again: matt);
    await until(() => again.buddies.friends.isNotEmpty && again.buddies.friends.single.username == 'kevin', 'Kevin was never named plainly again: ${again.buddies.friends.map((b) => b.username)}');
    expect((jsonDecode(again.list) as List).single['u'], 'kevin', reason: 'and kept so');
    final d = await again.write(kevin, 'still here');
    expect(d.sent, isTrue);
    await until(() => kevin.texts.any((t) => t.text == 'still here'), 'what was written never reached Kevin');
  });

  test('off the official relays, a friend on one is still named by their relay', () async {
    final own = net.relay('relay.example');
    final kevin = await app('kevin', box), sam = await app('sam', own);
    await sam.buddies.add('kevin@deepspaceshipping.co');
    await until(() => kevin.buddies.requests.isNotEmpty, 'the request never reached Kevin');
    expect([sam.homes.onOfficial, sam.homes.directoryHost], [false, null]);
    expect(kevin.buddies.requests.single.username, 'sam@relay.example');
    // Beyond Uplink's network: pictures, Stardust and circle invites can't reach him from the box.
    await kevin.buddies.accept(kevin.buddies.requests.single);
    await until(() => kevin.buddies.friends.isNotEmpty && kevin.buddies.friends.single.home != null, 'never heard where Sam lives');
    final s = kevin.buddies.friends.single;
    expect([kevin.buddies.elsewhere(s), kevin.buddies.beyond(s)], [true, true]);
    expect(kevin.buddies.roomFriends, isEmpty);
  });

  group('conversations of a friend once labelled by their relay', () {
    Buddy friend(String username) => Buddy(username: username, id: 'id-$username', key: 'k');

    test('join their own, every message kept in the order written, unread and read marks kept', () {
      var friends = [friend('kevin')];
      final chats = UsernameChats(save: () {}, buddies: () => friends);
      final plain = chats.threadWith('@kevin'), labelled = chats.threadWith('@kevin@deepspaceshipping.co');
      plain.rows.addAll([ChatRow(id: 1, body: 'old one', out: false, at: 100, state: 'received'), ChatRow(id: 3, body: 'older reply', out: true, at: 300, state: 'delivered')]);
      labelled.rows.add(ChatRow(id: 2, body: 'while labelled', out: false, at: 200, state: 'received'));
      labelled
        ..unread = true
        ..readAt = 150;
      expect(chats.joinRelabelled(), isTrue);
      expect(chats.threads.values.map((t) => t.address), ['@kevin']);
      final t = chats.threads.values.single;
      expect(t.rows.map((r) => r.body), ['old one', 'while labelled', 'older reply']);
      expect([t.unread, t.readAt], [true, 150]);
      // Nothing more to join, and a friend still kept by their relay keeps their conversation apart.
      expect(chats.joinRelabelled(), isFalse);
      friends = [friend('kevin'), friend('sam@relay.example')];
      chats.threadWith('@sam@relay.example');
      expect(chats.joinRelabelled(), isFalse);
      expect(chats.threads.values.map((t) => t.address), containsAll(['@kevin', '@sam@relay.example']));
    });
  });

  test('the routes are up for both, so nothing written waits on a route', () async {
    final (kevin, matt) = await friends();
    expect([kevin.hub.state.value, matt.hub.state.value], [CarrierState.up, CarrierState.up]);
  });
}
