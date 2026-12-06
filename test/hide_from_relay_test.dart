import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/net/tunnel/tunnel.dart';
import 'package:ghost_messaging/ui/hide_from_relay.dart';
import 'package:ghost_messaging/ui/ip_mask.dart';
import 'package:ghost_messaging/ui/security_page.dart';
import 'package:ghost_messaging/ui/tor_chip.dart';
import 'package:glacier/glacier.dart';

import 'support/list_harness.dart';

/// Settings' "Hide it from your relay too" (lib/ui/hide_from_relay.dart) and the Mac's bubble while it is on (Matt,
/// 2026-12-04: "also enable both the relay hop AND an option for Tor through Arti").
void main() {
  late ServerSocket proxy;

  setUp(() async {
    // Stands in for Tor's proxy: only its port is needed here.
    proxy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    Tunnel.torStarter = () async => (port: proxy.port, core: null);
    Tunnel.relayHostForTest = () => 'gogho.st';
  });

  tearDown(() async {
    await Tunnel.instance.resetForTest();
    Tunnel.torStarter = null;
    Tunnel.relayHostForTest = null;
    await proxy.close();
  });

  Future<void> show(WidgetTester tester, Widget what) async {
    final app = AppState();
    await tester.runAsync(() => Tunnel.instance.useForApp(app, install: false));
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, SingleChildScrollView(child: what), app);
  }

  Future<void> press(WidgetTester tester, Finder f) async {
    await tester.runAsync(() async {
      await tester.tap(f);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
  }

  testWidgets('off at first; Through Tor pressed, it is chosen and says it is through', (tester) async {
    await show(tester, const HideFromRelaySection());
    expect(find.text('Don\'t hide it'), findsOneWidget);
    expect(find.text('Through another relay'), findsOneWidget);
    expect(find.text('Through Tor'), findsOneWidget);
    expect(Tunnel.instance.on, isFalse);
    await press(tester, find.byKey(const ValueKey('tunnel-tor')));
    expect(Tunnel.instance.way, TunnelWay.tor);
    expect(find.byKey(const ValueKey('tunnel-tor-status')), findsOneWidget);
    expect(find.text('Connected through Tor'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tunnel-off')));
    expect(Tunnel.instance.on, isFalse);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Through another relay opens a field first; an address that isn\'t a relay\'s is said so, and nothing changes', (tester) async {
    await show(tester, const HideFromRelaySection());
    expect(find.byKey(const ValueKey('tunnel-hop-address')), findsNothing);
    await press(tester, find.byKey(const ValueKey('tunnel-hop')));
    expect(find.byKey(const ValueKey('tunnel-hop-address')), findsOneWidget);
    expect(Tunnel.instance.on, isFalse, reason: 'nothing is chosen until a relay is checked');
    await tester.enterText(find.byKey(const ValueKey('tunnel-hop-address')), 'gogho.st');
    await press(tester, find.byKey(const ValueKey('tunnel-hop-use')));
    expect(find.text('That\'s the relay you already use. A hop has to be another one.'), findsOneWidget);
    expect(Tunnel.instance.on, isFalse);
  });

  testWidgets('Tor that can\'t start: still chosen, so nothing goes around it, and why is said once', (tester) async {
    Tunnel.torStarter = () async => throw StateError('Tor couldn\'t be set up');
    await show(tester, const HideFromRelaySection());
    await press(tester, find.byKey(const ValueKey('tunnel-tor')));
    expect(Tunnel.instance.way, TunnelWay.tor);
    expect(Tunnel.instance.ready, isFalse);
    expect(find.text('Tor couldn\'t be set up'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tunnel-off')));
    expect(Tunnel.instance.on, isFalse);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a build with no Tor offers none', (tester) async {
    Tunnel.torStarter = null;
    await show(tester, const HideFromRelaySection());
    if (Tunnel.instance.torOffered) return markTestSkipped('this machine\'s test run found a core with Tor in it');
    expect(find.text('Not in Uplink on this device yet.'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tunnel-tor')));
    expect(Tunnel.instance.on, isFalse);
  });

  testWidgets('the Mac\'s bubble: masked once Tor is through, Not connected where it couldn\'t start', (tester) async {
    await show(tester, Center(child: IpMaskChip(under: () => null)));
    expect(find.text('Not masked'), findsOneWidget);
    await tester.runAsync(() => Tunnel.instance.choose(TunnelWay.tor));
    await tester.pump();
    expect(find.text('Masked'), findsOneWidget);

    Tunnel.torStarter = () async => throw StateError('no Tor here');
    await tester.runAsync(() => Tunnel.instance.choose(TunnelWay.tor));
    await tester.pump();
    expect(Tunnel.instance.on, isTrue);
    expect(find.text('Not connected'), findsOneWidget, reason: 'chosen but not through: nothing goes, and it says so');
    await tester.runAsync(() => Tunnel.instance.choose(TunnelWay.off));
    await tester.pump(const Duration(seconds: 5));
  });

  // Matt, 2026-12-05: "also add the Tor bubble to the titlebar on mac through an icon find a tor icon that fits our
  // pack".
  testWidgets('the Mac\'s Tor bubble: the onion faint while off, pressed it goes through Tor, stuck where it can\'t', (tester) async {
    await show(tester, Center(child: TorChip(under: () => null)));
    expect(find.byKey(const ValueKey('tor-chip-off')), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tor-chip')));
    expect(Tunnel.instance.way, TunnelWay.tor, reason: 'pressed while off, it goes through Tor');
    expect(find.byKey(const ValueKey('tor-chip-through')), findsOneWidget);

    Tunnel.torStarter = () async => throw StateError('no Tor here');
    await tester.runAsync(() => Tunnel.instance.choose(TunnelWay.tor));
    await tester.pump();
    expect(find.byKey(const ValueKey('tor-chip-stuck')), findsOneWidget);
    await tester.runAsync(() => Tunnel.instance.choose(TunnelWay.off));
    await tester.pump();
    expect(find.byKey(const ValueKey('tor-chip-off')), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  // Matt, 2026-12-05: "Make the tor button match the mask ip button it's a bit different right now".
  testWidgets('the Tor bubble is drawn as the IP bubble beside it: the same fill and quiet ring once through, the same warning ring while stuck', (tester) async {
    await show(tester, Center(child: Row(mainAxisSize: MainAxisSize.min, children: [TorChip(under: () => null), IpMaskChip(under: () => null)])));
    BoxDecoration ring(Finder chip) => tester
        .widgetList<Container>(find.descendant(of: chip, matching: find.byType(Container)))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .firstWhere((d) => d.border != null);
    final tor = find.byKey(const ValueKey('tor-chip'));
    final ip = find.byKey(const ValueKey('ip-mask-chip'));
    final rest = ring(tor);

    await tester.runAsync(() => Tunnel.instance.choose(TunnelWay.tor));
    await tester.pump();
    expect(find.text('Masked'), findsOneWidget);
    expect(find.byKey(const ValueKey('tor-chip-through')), findsOneWidget);
    expect(ring(tor).color, ring(ip).color, reason: 'the same fill as "Masked", not a green tint');
    expect((ring(tor).border! as Border).top.color, (ring(ip).border! as Border).top.color, reason: 'the same quiet ring as "Masked"');
    expect((ring(tor).border! as Border).top.color, (rest.border! as Border).top.color, reason: 'through, the ring is the one it has at rest');

    Tunnel.torStarter = () async => throw StateError('no Tor here');
    await tester.runAsync(() => Tunnel.instance.choose(TunnelWay.tor));
    await tester.pump();
    expect(find.text('Not connected'), findsOneWidget);
    expect(find.byKey(const ValueKey('tor-chip-stuck')), findsOneWidget);
    expect((ring(tor).border! as Border).top.color, (ring(ip).border! as Border).top.color, reason: 'stuck, both ringed in the warning colour');
    expect((ring(tor).border! as Border).top.color, isNot((rest.border! as Border).top.color));
    await tester.runAsync(() => Tunnel.instance.choose(TunnelWay.off));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('no Tor in the build, no bubble', (tester) async {
    Tunnel.torStarter = null;
    await show(tester, Center(child: TorChip(under: () => null)));
    if (Tunnel.instance.torOffered) return markTestSkipped('this machine\'s test run found a core with Tor in it');
    expect(find.byKey(const ValueKey('tor-chip')), findsNothing);
  });

  // Matt, 2026-12-05: "rework the security page to be smaller ... on off buttons like a vpn app".
  testWidgets('Security\'s Tor switch goes through Tor and back, and the shield counts it', (tester) async {
    await show(tester, Builder(builder: (context) => Column(children: securityPage(context, open: (id, {seek}) {}))));
    expect(find.byKey(const ValueKey('security-count')), findsOneWidget);
    final before = (tester.widget<Text>(find.byKey(const ValueKey('security-count')))).data;
    await press(tester, find.descendant(of: find.byKey(const ValueKey('security-tor')), matching: find.byType(GlacierSwitch)));
    expect(Tunnel.instance.way, TunnelWay.tor);
    expect(find.text('Connected through Tor'), findsOneWidget, reason: 'the row says how it stands');
    expect(tester.widget<Text>(find.byKey(const ValueKey('security-count'))).data, isNot(before), reason: 'one more on: hidden from the relay, and so masked');
    await press(tester, find.descendant(of: find.byKey(const ValueKey('security-tor')), matching: find.byType(GlacierSwitch)));
    expect(Tunnel.instance.on, isFalse);
    await tester.pump(const Duration(seconds: 5));
  });
}
