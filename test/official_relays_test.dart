import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/net/relay_choice.dart';
import 'package:ghost_messaging/site.dart';
import 'package:ghost_messaging/ui/relay_pill.dart';
import 'package:ghost_messaging/ui/relay_web.dart';
import 'package:glacier/glacier.dart';

import 'support/space_call_harness.dart';

/// Uplink's official relays (lib/net/official_relays.dart), the title bar's pill that shows them with their pings
/// (lib/ui/relay_pill.dart), and the web of them on Settings › Routes › Relay server (lib/ui/relay_web.dart).
void main() {
  /// Every relay answering, a ping by its place in the list, linked with every other but Sydney with São Paulo.
  Future<({int ms, Map<String, Object?>? mesh})?> ask(OfficialRelay r) async => (
        ms: 20 + 30 * officialRelays.indexOf(r),
        mesh: {
          'id': r.code,
          'url': r.hub,
          'links': [
            for (final o in officialRelays)
              if (o != r) {'url': o.hub, 'up': !({r.code, o.code}.containsAll(['syd', 'sao'])), 'ms': 100},
          ],
        },
      );

  test('the box is Seattle, at deepspaceshipping.co and every name Uplink had for it; the others under it by code', () {
    final sea = officialRelayAt(Net.defaultHub)!;
    expect([sea.code, sea.home, Net.defaultHub], ['sea', true, 'wss://$backendHost/hub']);
    for (final u in ['wss://satellite.im/hub', 'wss://gogho.st/hub', 'wss://sea.deepspaceshipping.co/hub']) {
      expect(officialRelayAt(u)?.code, 'sea', reason: u);
    }
    expect(officialRelayAt('wss://fra.deepspaceshipping.co/hub')?.city, 'Frankfurt');
    expect(officialRelayAt('wss://relay.example.com/hub'), isNull);
    expect(officialRelays.map((r) => r.host).toSet(), hasLength(9));
    expect(relayInUseWords('wss://fra.deepspaceshipping.co/hub'), 'Uplink\'s relay in Frankfurt');
    expect(Net.isFormerDefaultHub('wss://satellite.im/hub'), isTrue, reason: 'kept as a choice from before the move, it is ours at its name now');
    expect(Net.isFormerDefaultHub('wss://fra.deepspaceshipping.co/hub'), isFalse, reason: 'another relay, chosen');
  });

  test('a relay\'s /mesh read by code, links to relays not official passed over; each pair once', () async {
    final links = OfficialRelays.linksFrom({
      'links': [
        {'url': 'wss://fra.deepspaceshipping.co/hub', 'up': true, 'ms': 88},
        {'url': 'wss://relay.example.com/hub', 'up': true},
        {'url': 'wss://nrt.deepspaceshipping.co/hub', 'up': false},
      ],
    });
    expect(links.keys, ['fra', 'nrt']);
    expect([links['fra']!.ms, links['nrt']!.up], [88, false]);
    final relays = OfficialRelays(ask: ask);
    await relays.refresh();
    expect(relays.statusOf(officialRelays.first)!.ms, 20);
    expect(relays.links, hasLength(36));
    expect(relays.links.where((l) => !l.up).map((l) => '${l.a}-${l.b}'), ['sao-syd']);
    final quiet = OfficialRelays(ask: (r) async => r.code == 'jnb' ? null : (ms: 50, mesh: null));
    await quiet.refresh();
    expect(quiet.statusOf(officialRelays.firstWhere((r) => r.code == 'jnb'))!.up, isFalse);
    expect(quiet.links, isEmpty, reason: 'relays from before say no links');
  });

  testWidgets('the pill says the relay in use and its ping; pressed, a popunder with the map, and a switch to hide it', (tester) async {
    final h = await SpaceHarness.load(tester);
    final relays = OfficialRelays(ask: ask);
    await tester.runAsync(relays.refresh);
    final app = AppState();
    final strip = Align(
      alignment: Alignment.topRight,
      child: Padding(padding: const EdgeInsets.all(12), child: RelayPill(under: () => null, relays: relays, app: app)),
    );
    await h.shoot(tester, strip, 'relay-pill', size: const Size(700, 520), dir: '../build/relays');
    expect(find.text('Seattle · 20 ms'), findsOneWidget);
    // A mouse resting on it opens nothing: a press does.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('relay-pill'))));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('relay-card')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('relay-pill')));
    await tester.pump();
    await h.again(tester, 'relay-pill-card', dir: '../build/relays');
    expect(find.byKey(const ValueKey('relay-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('relay-card-map')), findsOneWidget);
    for (final r in officialRelays) {
      expect(find.byKey(ValueKey('relay-web-${r.code}')), findsOneWidget, reason: r.code);
    }
    expect(find.text('Sydney'), findsOneWidget);
    expect(find.text('260 ms'), findsOneWidget, reason: 'Sydney\'s, the ninth');
    // A press away from it puts it away; pressed again, it is back.
    await tester.tapAt(const Offset(4, 4));
    await tester.pump();
    expect(find.byKey(const ValueKey('relay-card')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('relay-pill')));
    await tester.pump();
    expect(find.byKey(const ValueKey('relay-card')), findsOneWidget);
    // Escape puts it away too.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const ValueKey('relay-card')), findsNothing);
    // Its switch takes the pill off the title strip.
    expect(relayPillShown(app), isTrue);
    await tester.tap(find.byKey(const ValueKey('relay-pill')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('relay-card-show')));
    await tester.pump(const Duration(seconds: 4));
    expect(relayPillShown(app), isFalse);
    expect(find.byKey(const ValueKey('relay-card')), findsNothing);
  });

  testWidgets('the web: every relay where it is, the links between them, the one in use said', (tester) async {
    final h = await SpaceHarness.load(tester);
    final relays = OfficialRelays(ask: ask);
    await tester.runAsync(relays.refresh);
    for (final (name, size) in [('phone', SpaceHarness.phone), ('mac', const Size(720, 500))]) {
      await h.shoot(tester, Padding(padding: const EdgeInsets.all(16), child: Align(alignment: Alignment.topCenter, child: RelayWeb(relays: relays))), 'relay-web-$name', size: size, dir: '../build/relays');
      for (final r in officialRelays) {
        expect(find.byKey(ValueKey('relay-web-${r.code}')), findsOneWidget, reason: r.code);
      }
      expect(find.text('Using Seattle · 35 of 36 links between the relays up'), findsOneWidget);
      // Each relay's name inside the picture.
      final box = tester.getRect(find.byType(RelayWeb));
      for (final r in officialRelays) {
        final at = tester.getRect(find.byKey(ValueKey('relay-web-${r.code}')));
        expect(at.left >= box.left - 30 && at.right <= box.right + 30, isTrue, reason: '$name ${r.code}');
      }
    }
    await h.shoot(tester, Padding(padding: const EdgeInsets.all(16), child: Align(alignment: Alignment.topCenter, child: RelayWeb(relays: relays))), 'relay-web-mac', size: const Size(720, 500), dark: true, dir: '../build/relays');
    expect(find.byType(GlacierPressable), findsNWidgets(officialRelays.length));
  });
}
