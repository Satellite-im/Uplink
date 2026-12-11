import 'package:flutter_test/flutter_test.dart';

import 'support/hub_pair.dart';
import 'support/relay_app.dart';
import 'support/relay_net.dart';

/// Friend requests answered, and crossing, over the app's own switchboard and real relays in memory
/// (test/support/relay_app.dart), as test/buddies_test.dart's stand-in routes can't show: a key is held for someone
/// asked, and the switchboard takes nothing in the clear from a name a key is held for but a greeting the hub vouches
/// for. Both found on Uplink's own relays (test/live/friends_dm_live_test.dart, 2026-12-11).
void main() {
  late RelayNet net;
  late MemoryHub a, b;
  final apps = <RelayApp>[];

  Future<RelayApp> app(String name, MemoryHub relay) async {
    final x = RelayApp(net, name, relay);
    apps.add(x);
    await x.start();
    return x;
  }

  setUp(() {
    net = RelayNet();
    a = net.relay('a.test');
    b = net.relay('b.test');
  });
  tearDown(() async {
    for (final x in apps) {
      await x.stop();
    }
    apps.clear();
  });

  test('a request declined on another relay: the asker is told, and asks no more', () async {
    final alex = await app('alex', a), maya = await app('maya', b);
    await alex.buddies.add('maya@b.test');
    await until(() => maya.buddies.requests.isNotEmpty, 'the request never reached Maya');
    await maya.buddies.decline(maya.buddies.requests.single);
    expect(maya.buddies.all, isEmpty);
    await until(() => alex.buddies.all.isEmpty, 'the no never reached Alex: ${alex.buddies.all.map((x) => x.state)}');
    expect(await alex.buddies.askAgain(), 0);
  });

  test('two on two relays who ask each other at once are friends, once each', () async {
    final alex = await app('alex', a), maya = await app('maya', b);
    await Future.wait([alex.buddies.add('maya@b.test'), maya.buddies.add('alex@a.test')]);
    await until(() => alex.buddies.friends.length == 1 && maya.buddies.friends.length == 1,
        'states: ${alex.buddies.all.map((x) => x.state)} / ${maya.buddies.all.map((x) => x.state)}');
    expect([alex.buddies.all.length, maya.buddies.all.length], [1, 1]);
    expect([alex.buddies.friends.single.id, maya.buddies.friends.single.id], [maya.id, alex.id]);
  });

  test('two on one relay who ask each other at once are friends, once each', () async {
    final alex = await app('alex', a), maya = await app('maya', a);
    await Future.wait([alex.buddies.add('maya'), maya.buddies.add('alex')]);
    await until(() => alex.buddies.friends.length == 1 && maya.buddies.friends.length == 1,
        'states: ${alex.buddies.all.map((x) => x.state)} / ${maya.buddies.all.map((x) => x.state)}');
    expect([alex.buddies.all.length, maya.buddies.all.length], [1, 1]);
  });
}
