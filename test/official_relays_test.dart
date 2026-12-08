import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/looks.dart' show ghostAttrs;
import 'package:ghost_messaging/main.dart' show ghostTypography;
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
    expect(officialRelays.map((r) => r.host).toSet(), hasLength(20));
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
    expect(relays.links, hasLength(190));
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
    await h.shoot(tester, strip, 'relay-pill', size: const Size(700, 680), dir: '../build/relays');
    // Closed, the shield alone (Matt, 2026-12-07: "remove the relay name from the topbar, it should just be a shield
    // icon"); the relay is said once it is pressed ("when clicking it can expand the pill").
    expect(find.text('Seattle · 20 ms'), findsNothing);
    // The shield leads it (Matt, 2026-12-07: "move ip masking, onion router and the relay into one popunder that has a
    // shield icon"): open, not masked here.
    expect(find.byKey(const ValueKey('relay-pill-shield-off')), findsOneWidget);
    // A mouse resting on it opens nothing: a press does.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('relay-pill'))));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('relay-card')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('relay-pill')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await h.again(tester, 'relay-pill-card', dir: '../build/relays');
    expect(find.byKey(const ValueKey('relay-card')), findsOneWidget);
    expect(find.text('Seattle · 20 ms'), findsOneWidget, reason: 'open, the pill says the relay');
    expect(find.byKey(const ValueKey('relay-card-map')), findsOneWidget);
    // Privacy's switches over the relays: masking, unmasked here.
    expect(find.text('Privacy'), findsOneWidget);
    expect(find.byKey(const ValueKey('privacy-mask')), findsOneWidget);
    expect(find.text('Not masked'), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const ValueKey('privacy-mask'))).dy, lessThan(tester.getTopLeft(find.byKey(const ValueKey('relay-card-map'))).dy), reason: 'above the map');
    for (final r in officialRelays) {
      expect(find.byKey(ValueKey('relay-web-${r.code}')), findsOneWidget, reason: r.code);
    }
    expect(find.text('Sydney'), findsOneWidget);
    expect(find.text('${20 + 30 * officialRelays.indexWhere((r) => r.code == "syd")} ms'), findsOneWidget, reason: 'Sydney\'s, from its place in the list');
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

  testWidgets('on the Mac\'s title strip, above the app\'s navigator, a press opens the map; its row opens relay settings', (tester) async {
    // The window as lib/desktop/main.dart makes it on a Mac: the strip in a column above the app's navigator, so the
    // navigator's overlay is under the pill, not over it (0.13.25: a press opened nothing in the real window, though
    // the test above, with the pill inside a page, passed). The window's own overlay over both is what it opens in.
    final h = await SpaceHarness.load(tester);
    final relays = OfficialRelays(ask: ask);
    await tester.runAsync(relays.refresh);
    final nav = GlobalKey<NavigatorState>();
    Widget window({required bool overlay}) {
      final state = AppState()..setTheme('light');
      return AppScope(
        state: state,
        child: WidgetsApp(
          navigatorKey: nav,
          color: const Color(0xFF4F5BD5),
          pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
          builder: (context, child) {
            final strip = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(alignment: Alignment.centerRight, child: RelayPill(under: () => nav.currentContext, relays: relays, app: state)),
              Expanded(child: child!),
            ]);
            return GlacierTheme(
              sheet: h.sheet,
              attrs: ghostAttrs(state, 'desktop'),
              typography: ghostTypography('noto'),
              child: GlacierToastProvider(child: overlay ? Overlay.wrap(child: strip) : strip),
            );
          },
          home: const SizedBox.expand(),
        ),
      );
    }

    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // Without the window's overlay, as 0.13.25 shipped: nothing to open in.
    await tester.pumpWidget(window(overlay: false));
    await tester.tap(find.byKey(const ValueKey('relay-pill')));
    await tester.pump();
    expect(find.byKey(const ValueKey('relay-card')), findsNothing);
    // With it, as the window is made now: the map, over the pages.
    await tester.pumpWidget(window(overlay: true));
    await tester.tap(find.byKey(const ValueKey('relay-pill')));
    await tester.pump();
    expect(find.byKey(const ValueKey('relay-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('relay-card-map')), findsOneWidget);
    expect(find.byKey(const ValueKey('relay-card-settings')), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const ValueKey('relay-card'))).dy, greaterThan(tester.getBottomLeft(find.byKey(const ValueKey('relay-pill'))).dy), reason: 'under the pill');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const ValueKey('relay-card')), findsNothing);

    // The card's row: pressed, it says so and the card can go.
    var opened = 0;
    await h.shoot(tester, Align(alignment: Alignment.topCenter, child: RelayCard(relays: relays, hubUrl: Net.defaultHub, onPick: (_) {}, onSettings: () => opened++, onTurnOff: () {})), 'relay-card-settings', size: const Size(700, 640), dir: '../build/relays');
    expect(find.text('Relay settings'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('relay-card-settings')));
    await tester.pump();
    expect(opened, 1);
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
      expect(find.text('Using Seattle · 189 of 190 links between the relays up'), findsOneWidget);
      // Each relay's name inside the picture.
      final box = tester.getRect(find.byType(RelayWeb));
      for (final r in officialRelays) {
        final at = tester.getRect(find.byKey(ValueKey('relay-web-${r.code}')));
        expect(at.left >= box.left - 30 && at.right <= box.right + 30, isTrue, reason: '$name ${r.code}');
      }
    }
    await h.shoot(tester, Padding(padding: const EdgeInsets.all(16), child: Align(alignment: Alignment.topCenter, child: RelayWeb(relays: relays))), 'relay-web-mac', size: const Size(720, 500), dark: true, dir: '../build/relays');
    expect(find.byWidgetPredicate((w) => w is GlacierPressable && '${w.key}'.contains('relay-web-')), findsNWidgets(officialRelays.length));

    // Zoomed and moved (Matt, 2026-12-08: "make it so that you can zoom and pan on the relay map in app"): its buttons
    // bring the relays apart, a drag moves them all together, and Whole map puts it back.
    // Across, between two whose names stand over or under them, centred: more names show as it nears.
    double apart() => tester.getCenter(find.byKey(const ValueKey('relay-web-fra'))).dx - tester.getCenter(find.byKey(const ValueKey('relay-web-sea'))).dx;
    Offset fra() => tester.getCenter(find.byKey(const ValueKey('relay-web-fra')));
    final whole = apart();
    expect(find.byKey(const ValueKey('world-map-whole')), findsNothing, reason: 'it shows the whole map already');
    await tester.tap(find.byKey(const ValueKey('world-map-nearer')));
    await tester.pump(const Duration(seconds: 1));
    expect(apart(), closeTo(whole * 2, 2), reason: 'one step in is twice as near');
    final before = fra();
    await tester.drag(find.byType(RelayWeb), const Offset(80, 30));
    await tester.pump(const Duration(seconds: 2));
    expect(fra().dx, greaterThan(before.dx + 20), reason: 'dragged east');
    expect(apart(), closeTo(whole * 2, 2), reason: 'moved, not zoomed');
    await tester.tap(find.byKey(const ValueKey('world-map-whole')));
    await tester.pump(const Duration(seconds: 1));
    expect(apart(), closeTo(whole, 1));
    expect(find.byKey(const ValueKey('world-map-whole')), findsNothing);
    // Not farther out than the whole of it.
    await tester.tap(find.byKey(const ValueKey('world-map-farther')));
    await tester.pump(const Duration(seconds: 1));
    expect(apart(), closeTo(whole, 1));
  });
}
