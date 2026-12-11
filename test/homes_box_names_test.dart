import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/me/me.dart' show MeError;

import 'support/hub_pair.dart';
import 'support/relay_app.dart';
import 'support/relay_net.dart';

/// The box's every name is it from any of Uplink's relays (found by test/live/me_directory_live_test.dart, 2026-12-11):
/// from Frankfurt `maya@satellite.im`, `maya@gogho.st` and `maya@sea.deepspaceshipping.co` were asked of a relay by that
/// name, which Frankfurt's relay dials as another's and is refused ("doesn't take messages from your relay"), where
/// `maya@deepspaceshipping.co` and plain `maya` found her. Real hubs with real federation in memory
/// (test/support/relay_net.dart), named as the box and New Jersey are; nothing is dialled at those names but the box.
void main() {
  late RelayNet net;
  late MemoryHub box, ewr;
  final apps = <RelayApp>[];

  Future<RelayApp> app(String name, MemoryHub relay) async {
    final x = RelayApp(net, name, relay);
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

  const boxNames = ['deepspaceshipping.co', 'sea.deepspaceshipping.co', 'satellite.im', 'gogho.st'];

  test('from another official relay, a username written with any of the box\'s names is that person, named plainly', () async {
    final kevin = await app('kevin', box), matt = await app('matt', ewr);
    for (final host in boxNames) {
      final got = await matt.buddies.add('kevin@$host');
      expect([got.id, got.username], [kevin.id, 'kevin'], reason: host);
    }
    for (final host in boxNames) {
      expect(await matt.buddies.lookup('kevin@$host'), BuddyLookup.someone, reason: host);
      expect(matt.homes.isHere(host), isTrue, reason: host);
    }
    expect(net.dialled.where((u) => !u.contains('deepspaceshipping.co')), isEmpty, reason: 'no relay dialled by another of the box\'s names');
    await expectLater(matt.buddies.add('nobody_here@satellite.im'), throwsA(isA<MeError>().having((e) => e.message, 'message', 'Nobody has the username @nobody_here.')));
    // Plain usernames are still the box's, asked through New Jersey's link to it; another of Uplink's relays is still
    // asked by its own name.
    expect([matt.homes.directoryHost, matt.homes.isHere('fra.deepspaceshipping.co'), matt.homes.isHere('ewr.deepspaceshipping.co')], ['deepspaceshipping.co', false, true]);
    // On the box it is as it was.
    expect([for (final host in boxNames) kevin.homes.isHere(host)], [true, true, true, true]);
    expect(kevin.homes.directoryHost, isNull);
  });

  test('off the official relays, the box\'s names are another relay', () async {
    final own = net.relay('relay.example');
    final sam = await app('sam', own);
    expect([for (final host in boxNames) sam.homes.isHere(host)], [false, false, false, false]);
    expect([sam.homes.isHere('relay.example'), sam.homes.directoryHost], [true, null]);
  });
}
