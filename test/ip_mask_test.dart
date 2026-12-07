import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/net/tunnel/tunnel.dart';
import 'package:ghost_messaging/ui/ip_mask.dart';
import 'package:ghost_messaging/ui/relay_pill.dart';
import 'package:ghost_messaging/ui/tor_chip.dart' show TorChip;

import 'support/direct_world.dart' show PlainCarrier;
import 'support/list_harness.dart';

/// Masking this device's network address from everyone, friends too (lib/ui/ip_mask.dart; Matt, 2026-12-04).
void main() {
  bool friend(String id) => id == 'friend-id';

  setUp(() {
    Net.debugDirectByDefault = true;
    Net.p2pNode = null;
  });
  tearDown(() => Net.debugDirectByDefault = false);

  test('masked, no call goes straight to anyone, friends included; unmasked, a friend\'s may again', () async {
    await Net.instance.start(AppState(), carriers: [PlainCarrier('hub')]);
    expect(Net.instance.masked, isFalse, reason: 'off until chosen');
    expect(Net.instance.callDirectWith('friend-id', isFriend: friend), isTrue);
    await Net.instance.setMasked(true);
    expect(Net.instance.masked, isTrue);
    expect(Net.instance.helpersOnly, isTrue, reason: 'the same choice as Only through link helpers, for Direct');
    expect([Net.instance.callDirectWith('friend-id', isFriend: friend), Net.instance.callDirectWith('stranger-id', isFriend: friend)], [false, false]);
    await Net.instance.setMasked(false);
    expect(Net.instance.callDirectWith('friend-id', isFriend: friend), isTrue);
    await Net.instance.shutdown();
  });

  testWidgets('the Mac\'s bubble says Not masked, and a press masks', (tester) async {
    final app = AppState();
    await tester.runAsync(() => Net.instance.start(app, carriers: [PlainCarrier('hub')]));
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, Center(child: IpMaskChip(under: () => null)), app);
    expect(find.text('Not masked'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('ip-mask-chip')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(Net.instance.masked, isTrue);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Masked'), findsOneWidget);
    await tester.runAsync(Net.instance.shutdown);
  });

  testWidgets('the relay pill\'s shield: masking is a switch in its popunder, and the shield is checked once masked', (tester) async {
    // Matt, 2026-12-07: "move ip masking, onion router and the relay into one popunder that has a shield icon".
    final app = AppState();
    await tester.runAsync(() => Net.instance.start(app, carriers: [PlainCarrier('hub')]));
    final sheet = await loadSheet(tester);
    await pumpScreen(
      tester,
      sheet,
      Column(children: [
        RelayPill(under: () => null, app: app),
        PrivacyRows(net: Net.instance, tunnel: Tunnel.instance, onMask: (on) => setIpMask(null, on), onTor: (_) {}),
      ]),
      app,
    );
    expect(find.byKey(const ValueKey('relay-pill-shield-off')), findsOneWidget);
    expect(find.text('Not masked'), findsOneWidget);
    // Route through Tor is there exactly where this build carries Tor (a copy with Tor's files built has it).
    expect(find.byKey(const ValueKey('privacy-tor')), TorChip.offered() ? findsOneWidget : findsNothing);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('privacy-mask-switch')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(Net.instance.masked, isTrue);
    expect(find.byKey(const ValueKey('relay-pill-shield-on')), findsOneWidget);
    expect(find.text('Masked'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(Net.instance.shutdown);
  });
}
