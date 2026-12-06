import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/tunnel/hop_bridge.dart';
import 'package:ghost_messaging/net/tunnel/tunnel.dart';
import 'package:ghost_messaging/relay_host/public_share.dart';
import 'package:ghost_messaging/ui/host_relay_public.dart';

import 'support/host_support.dart';
import 'support/list_harness.dart';

/// Sharing a hosted relay with everyone on Uplink (lib/relay_host/public_share.dart, lib/ui/host_relay_public.dart;
/// docs/CIRCLE_RELAYS.md, section 8): off unless chosen, kept as limits.json's "public", the relay asking the official
/// relays when it is on; and two hops for someone who wants them (lib/net/tunnel/hop_bridge.dart).
void main() {
  group('limits.json', () {
    test('the public share: its weight of the disk where shares are said, else half the Files part; 1 GB with none', () {
      expect(publicDiskOf({'disk': 10 << 30}), (10 << 30) * 70 ~/ 100 ~/ 2);
      expect(publicDiskOf({'disk': 900, 'shares': {'public': 1, 'aa': 2}}), 300);
      expect(publicDiskOf({'disk': 900, 'shares': {'aa': 1, 'bb': 1}}), 300, reason: 'missing ones count 1');
      expect(publicDiskOf({}), (1 << 30) * 70 ~/ 100 ~/ 2);
    });

    test('turned on and off: only "public" changes; with none, the least the relay reads', () {
      final kept = {'v': 1, 'disk': 5, 'up': 1, 'down': 2, 'month': 3, 'resetDay': 4, 'wifiOnly': true, 'drive': '/x', 'directWhenDown': true};
      expect(limitsWithPublic(kept, true), {...kept, 'public': true});
      expect(limitsWithPublic({...kept, 'public': true}, false), {...kept, 'public': false});
      expect(limitsWithPublic(null, true), {'v': 1, 'disk': 1 << 30, 'up': 0, 'down': 0, 'month': 0, 'resetDay': 1, 'wifiOnly': false, 'drive': '', 'public': true});
    });
  });

  group('the hosted relay', () {
    test('off by default; on, limits.json says so and the relay asks the official relay for public standing', () async {
      final k = Kept();
      final dir = Directory.systemTemp.createTempSync('relay-host-public-');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/limits.json').writeAsStringSync(jsonEncode({'v': 1, 'disk': 4 << 30, 'up': 0, 'down': 0, 'month': 0, 'resetDay': 1, 'wifiOnly': false, 'drive': ''}));
      final host = makeHost(k, folder: dir);
      addTearDown(host.shutdown);
      await host.setOn(true);
      await waitFor(() => host.federation != null, 'the relay runs');
      expect(host.sharePublic, isFalse);
      expect(host.federation!.config.public.share, isFalse);
      expect(host.federation!.publicStore, isNull);
      expect(host.publicShare.state, 'off');

      await host.setSharePublic(true);
      await waitFor(() => host.federation != null, 'it runs again');
      final kept = jsonDecode(File('${dir.path}/limits.json').readAsStringSync()) as Map;
      expect(kept['public'], isTrue);
      expect(kept['disk'], 4 << 30, reason: 'the rest of limits.json as it was');
      expect(host.sharePublic, isTrue);
      expect(host.federation!.config.public.share, isTrue);
      expect(host.federation!.publicStore!.capacity, (4 << 30) * 70 ~/ 100 ~/ 2);
      // Not linked to an official relay under a test: nothing admitted it, so it says so.
      expect(host.publicShare.state, 'off');

      await host.setSharePublic(false);
      expect(host.federation!.config.public.share, isFalse);
      expect((jsonDecode(File('${dir.path}/limits.json').readAsStringSync()) as Map)['public'], isFalse);
    });
  });

  group('the screens', () {
    testWidgets('the switch and the line say how the share stands', (tester) async {
      var on = false;
      final sheet = await loadSheet(tester);
      await pumpScreen(
        tester,
        sheet,
        StatefulBuilder(builder: (context, set) => Column(children: [
              publicShareRow(on, (v) => set(() => on = v)),
              const PublicShareLine(view: PublicShareView(state: 'waiting', wait: Duration(hours: 20), bytes: 3 << 20)),
            ])),
        AppState(),
      );
      expect(find.text('Share with everyone on Uplink'), findsOneWidget);
      expect(find.text('Everyone on Uplink'), findsOneWidget);
      expect(find.text('Waiting · 20 h left · 3.0 MB kept for everyone'), findsOneWidget);
      expect(publicShareState(const PublicShareView(state: 'public')), 'Sharing');
      expect(publicShareState(const PublicShareView(state: 'full')), 'No room on Uplink\'s relays now');
      expect(publicShareState(const PublicShareView()), 'Not linked yet');
      expect(publicShareState(const PublicShareView(state: 'waiting', wait: Duration(seconds: 20))), 'Waiting · 1 min left');
    });
  });

  group('two hops', () {
    test('the hop is asked for a second, and only when chosen', () async {
      final bridge = await HopBridge.open('hop.example', dial: Tunnel.directDial);
      addTearDown(bridge.close);
      expect(bridge.hopFor('relay.example').queryParameters, {'to': 'relay.example'});
      bridge.twoHops = true;
      expect(bridge.hopFor('relay.example').queryParameters, {'to': 'relay.example', 'hops': '2'});
    });
  });

}
