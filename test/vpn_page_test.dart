import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/desktop/ui/qr.dart';
import 'package:ghost_messaging/kit/settings_kit.dart' show Pick;
import 'package:ghost_messaging/kit/usage_meter.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/ui/vpn_page.dart';
import 'package:ghost_messaging/vpn/tunnel.dart';
import 'package:ghost_messaging/vpn/vpn.dart';
import 'package:ghost_messaging/wallet/wallet.dart';
import 'package:glacier/glacier.dart';

import 'support/list_harness.dart';
import 'support/vpn_harness.dart';
import 'support/wallet_harness.dart';

/// Settings › VPN (lib/ui/vpn_page.dart): the hero and its switch, the relays with their pings and a full one marked,
/// this month's ring, the wallet that signs; right to left too; and "coming soon" where there is no tunnel.
void main() {
  late FakeWcRelay relay;
  late FakeWallet theirs;
  late FakeAuthority authority;
  late FakeVpnTunnel tunnel;
  late OfficialRelays relays;
  final wallets = <Wallet>[];

  setUp(() {
    relay = FakeWcRelay();
    theirs = FakeWallet(relay)..onRequest = (chain, method, params) => '0x${'ab' * 65}';
    authority = FakeAuthority();
    authority.nodes.last['full'] = true;
    tunnel = FakeVpnTunnel();
    Future<({int ms, Map<String, Object?>? mesh})?> ask(OfficialRelay r) async => (ms: r.code == 'ewr' ? 42 : 120, mesh: null);
    relays = OfficialRelays(ask: ask);
  });

  tearDown(() async {
    for (final w in wallets) {
      await w.shut();
    }
    wallets.clear();
  });

  Future<Vpn> vpn(WidgetTester tester, {bool connect = false, bool offered = true, bool builtIn = false}) async {
    final w = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial, open: (_) async => true, rpc: (c) => FakeChain(c).rpc, write: (_, _) async => true, words: builtIn ? () async => 'test test test test test test test test test test test junk'.split(' ') : null);
    wallets.add(w);
    final signer = KeysSigner(NetKeys.generate());
    final v = Vpn(authority: Uri.parse('https://auth.test/vpn'), tunnel: tunnel, wallet: w, signer: () => signer, vault: MemoryVpnVault(), transport: authority.transport, offered: offered, usageEvery: const Duration(hours: 1));
    addTearDown(v.dispose);
    await tester.runAsync(() async {
      await w.load();
      if (connect) {
        await w.startConnecting();
        theirs.pair(w.connectUri!);
        for (var i = 0; i < 12; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }
    });
    return v;
  }

  Future<void> show(WidgetTester tester, Vpn v, {TextDirection? direction}) async {
    final sheet = await loadSheet(tester);
    await pumpScreen(
      tester,
      sheet,
      SingleChildScrollView(child: Builder(builder: (context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: vpnPage(context, vpn: v, relays: relays)))),
      AppState(),
      size: const Size(412, 1400),
      direction: direction,
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
  }

  /// Presses [key] and lets what it starts run to its end.
  Future<void> press(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
  }

  testWidgets('off: the relays with their pings, a full one marked and not to be picked, an empty ring, no wallet yet', (tester) async {
    final v = await vpn(tester);
    await show(tester, v);
    expect(find.byKey(const ValueKey('vpn-hero')), findsOneWidget);
    expect(find.text('VPN off'), findsOneWidget);
    expect(find.text('Turn on to leave through New Jersey'), findsOneWidget);
    expect(find.byKey(const ValueKey('vpn-node-ewr')), findsOneWidget);
    expect(find.text('42 ms'), findsOneWidget);
    expect(find.byKey(const ValueKey('vpn-full')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('vpn-node-lhr')), matching: find.byKey(const ValueKey('vpn-full'))), findsOneWidget);
    expect(find.byKey(const ValueKey('vpn-meter')), findsOneWidget);
    expect(find.text('0 KB'), findsOneWidget);
    expect(find.text('of 5 GB'), findsOneWidget);
    expect(find.text('5 GB free each month'), findsOneWidget);
    expect(find.text('Buying more is coming later.'), findsNothing, reason: 'Stardust buys more');
    expect(find.byKey(const ValueKey('vpn-buy-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('vpn-reset')), findsOneWidget);
    expect(find.text('Connect a wallet to sign for the VPN once.'), findsOneWidget);
    expect(find.byKey(const ValueKey('vpn-footnote')), findsOneWidget);

    // The full relay can't be picked.
    await tester.tap(find.byKey(const ValueKey('vpn-node-lhr')));
    await settle(tester);
    expect(v.chosen, isNull);

    // On with no wallet: it says why, and stays off.
    await press(tester, 'vpn-switch');
    expect(find.text('Connect a wallet to turn on the VPN.'), findsOneWidget);
    expect(find.text('VPN off'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('on: through the relay picked, the month on the ring, the wallet that signed', (tester) async {
    final v = await vpn(tester, connect: true);
    await show(tester, v);
    await press(tester, 'vpn-switch');
    expect(v.phase, VpnPhase.on, reason: '${v.problem}');
    expect(find.text('VPN on'), findsOneWidget);
    expect(find.text('Uplink\'s connections leave through New Jersey'), findsOneWidget);
    expect(find.text('Test Wallet · 0xfB69…d359'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(vpnSummary(vpn: v), 'On · New Jersey');
    // A connected wallet signs: no code to show, and no pairing offered.
    expect(find.byKey(const ValueKey('vpn-wallet-qr')), findsNothing);
    expect(find.byKey(const ValueKey('vpn-connect')), findsNothing);
    expect(find.byKey(const ValueKey('vpn-wallet-why')), findsOneWidget);

    authority.used = 1200 * 1000 * 1000;
    await tester.runAsync(v.pollUsage);
    await settle(tester);
    expect(find.text('1.2 GB'), findsOneWidget);
    // Off again: its lease ended, and nothing left asking.
    await press(tester, 'vpn-switch');
    expect(find.text('VPN off'), findsOneWidget);
    expect(authority.ended, hasLength(1));
    await unmount(tester);
  });

  testWidgets('the built-in wallet: why the VPN needs a wallet, that it is testnet money, and its address as a QR code', (tester) async {
    final v = await vpn(tester, builtIn: true);
    expect(v.wallet.usingOwn, isTrue);
    await show(tester, v);
    expect(find.byKey(const ValueKey('vpn-wallet-why')), findsOneWidget);
    expect(find.textContaining('your wallet signs once to link it to your account, and your month of data is counted against it'), findsOneWidget);
    expect(find.byKey(const ValueKey('vpn-testnet')), findsOneWidget);
    expect(find.textContaining('test coins worth nothing'), findsOneWidget);
    expect(find.text('Built in'), findsOneWidget);
    final qr = find.descendant(of: find.byKey(const ValueKey('vpn-wallet-qr')), matching: find.byType(QrView));
    expect(qr, findsOneWidget);
    expect(tester.widget<QrView>(qr).data, v.wallet.own!.address);
    expect(find.byKey(const ValueKey('vpn-connect')), findsNothing, reason: 'the built-in wallet signs: nothing to pair');
    await unmount(tester);
  });

  testWidgets('no wallet on this device: the WalletConnect code here once asked for, given up on Cancel and as the page goes', (tester) async {
    final v = await vpn(tester);
    await show(tester, v);
    expect(find.byKey(const ValueKey('vpn-wallet-why')), findsOneWidget);
    expect(find.byKey(const ValueKey('vpn-testnet')), findsOneWidget);
    expect(find.byKey(const ValueKey('vpn-wallet-qr')), findsNothing);
    expect(find.byKey(const ValueKey('vpn-connect-qr')), findsNothing, reason: 'a pairing isn\'t started by opening the page');
    expect(v.wallet.connectUri, isNull);

    await press(tester, 'vpn-connect');
    final uri = v.wallet.connectUri;
    expect(uri, isNotNull);
    final qr = find.descendant(of: find.byKey(const ValueKey('vpn-connect-qr')), matching: find.byType(QrView));
    expect(qr, findsOneWidget);
    expect(tester.widget<QrView>(qr).data, uri);
    expect(find.byKey(const ValueKey('vpn-connect-copy')), findsOneWidget);
    expect(find.byKey(const ValueKey('vpn-connect')), findsNothing);

    await press(tester, 'vpn-connect-cancel');
    expect(v.wallet.connectUri, isNull);
    expect(find.byKey(const ValueKey('vpn-connect-qr')), findsNothing);
    expect(find.byKey(const ValueKey('vpn-connect')), findsOneWidget);

    // Asked again, then the page goes: the pairing goes with it, and the wallet's line a little later.
    await press(tester, 'vpn-connect');
    expect(v.wallet.connectUri, isNotNull);
    await unmount(tester);
    expect(v.wallet.connectUri, isNull);
    await tester.pump(const Duration(seconds: 46));
  });

  testWidgets('a wallet approved from the code: it signs, and the code goes', (tester) async {
    final v = await vpn(tester);
    await show(tester, v);
    await press(tester, 'vpn-connect');
    theirs.pair(v.wallet.connectUri!);
    for (var i = 0; i < 20 && v.wallet.session == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(v.wallet.session, isNotNull);
    expect(find.byKey(const ValueKey('vpn-connect-qr')), findsNothing);
    expect(find.text('Connected'), findsOneWidget);
    await unmount(tester);
    await tester.pump(const Duration(seconds: 46));
  });

  testWidgets('right to left: the ring, the rows and their picks are mirrored', (tester) async {
    final v = await vpn(tester);
    await show(tester, v, direction: TextDirection.rtl);
    final row = find.byKey(const ValueKey('vpn-node-ewr'));
    final pick = tester.getCenter(find.descendant(of: row, matching: find.byType(Pick)));
    final city = tester.getCenter(find.descendant(of: row, matching: find.text('New Jersey')));
    expect(pick.dx, lessThan(city.dx), reason: 'the pick at the row\'s end, on the left');
    final meter = tester.getCenter(find.byType(UsageMeter));
    final words = tester.getCenter(find.text('5 GB free each month'));
    expect(meter.dx, greaterThan(words.dx), reason: 'the ring first, on the right');
    await unmount(tester);
  });

  testWidgets('a device without the tunnel: coming soon, and no switch', (tester) async {
    final v = await vpn(tester, offered: false);
    await show(tester, v);
    expect(find.text('Coming soon'), findsOneWidget);
    expect(find.text('The VPN is coming soon on this device.'), findsOneWidget);
    expect(find.byType(GlacierSwitch), findsNothing);
    expect(find.byKey(const ValueKey('vpn-node-ewr')), findsNothing);
    expect(vpnSummary(vpn: v), 'Coming soon');
    await unmount(tester);
  });

  testWidgets('buy more: each pack with its price in Stardust, asked first, then added to the ring', (tester) async {
    Me.instance.soulsNow(1000);
    addTearDown(() => Me.instance.soulsNow(0));
    final v = await vpn(tester, connect: true);
    await show(tester, v);
    await press(tester, 'vpn-switch');
    expect(find.byKey(const ValueKey('vpn-buy-1')), findsOneWidget);
    expect(find.text('200 stardust'), findsOneWidget);
    expect(find.text('1000 stardust'), findsOneWidget, reason: '20 GB, at 4000, is out of reach');
    expect(find.byKey(const ValueKey('vpn-stardust')), findsOneWidget);
    expect(find.text('Buying more is coming later.'), findsNothing);
    await press(tester, 'vpn-buy-5');
    expect(find.text('Buy 5 GB of VPN data for 1000 stardust?'), findsOneWidget);
    await tester.tap(find.text('Used after your free data, and kept from month to month.'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(authority.buys.values, [5]);
    expect(Me.instance.souls, 0);
    expect(find.byKey(const ValueKey('vpn-bought')), findsOneWidget);
    expect(find.text('of 10 GB'), findsOneWidget);
    await press(tester, 'vpn-switch');
    await unmount(tester);
  });

  testWidgets('bought data: its part after the free one, and what is left of it', (tester) async {
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const Center(child: UsageMeter(key: ValueKey('m'), used: 6, free: 5, extra: 5, center: UsageMeterWords(big: '6 GB', small: 'of 10 GB'))), AppState());
    final m = tester.widget<UsageMeter>(find.byKey(const ValueKey('m')));
    expect((m.usedFree, m.usedBought, m.limit), (5, 1, 10));
    expect(find.text('6 GB'), findsOneWidget);
    expect(meterBytes(1200 * 1000 * 1000), '1.2 GB');
    expect(meterBytes(340 * 1000 * 1000), '340 MB');
    expect(meterBytes(5 * 1000 * 1000 * 1000), '5 GB');
  });
}
