import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_kit.dart';
import 'package:ghost_messaging/ui/wallet/coin_icon.dart' show NetworkIcon;
import 'package:ghost_messaging/ui/wallet/own_approve.dart';
import 'package:ghost_messaging/ui/wallet/wallet_screen.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/eth_tx.dart';
import 'package:ghost_messaging/wallet/own_wallet.dart';
import 'package:ghost_messaging/wallet/rpc.dart';
import 'package:ghost_messaging/wallet/wallet.dart';

import 'support/list_harness.dart';
import 'support/space_call_harness.dart';
import 'support/wallet_harness.dart';

/// Settings › Wallet with the built-in wallet (lib/ui/wallet/wallet_screen.dart): its address and QR code, MON and
/// Stardust, how to fund it, what its key is, another wallet instead; right to left too; and the approval sheet a
/// transfer from it waits on (lib/ui/wallet/own_approve.dart).
const _words = 'test test test test test test test test test test test junk';
const _address = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8';

/// Monad holding 1.5 MON for the address.
ChainRpc _monad() => ChainRpc(OwnChain.chain, post: (url, body) async {
      final j = jsonDecode(body) as Map;
      final result = switch (j['method']) {
        'eth_getBalance' => hexQuantity(BigInt.parse('1500000000000000000')),
        'eth_call' => hexQuantity(BigInt.parse('42000000000000000000')),
        _ => '0x0',
      };
      return (status: 200, body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': result}));
    });

void main() {
  late FakeWcRelay relay;
  final wallets = <Wallet>[];

  setUp(() => relay = FakeWcRelay());
  tearDown(() async {
    for (final w in wallets) {
      await w.shut();
    }
    wallets.clear();
  });

  Future<Wallet> built(WidgetTester tester) async {
    final w = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial, open: (_) async => true, rpc: (c) => _monad(), write: (_, _) async => true, words: () async => _words.split(' '));
    wallets.add(w);
    await tester.runAsync(w.load);
    return w;
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  }

  testWidgets('the built-in wallet: its address and code, MON and Stardust, how to fund it, and what its key is', (tester) async {
    final w = await built(tester);
    final h = await SpaceHarness.load(tester);
    await h.shoot(tester, WalletScreen(wallet: w), 'wallet-own', dir: '../build/shots');
    await settle(tester);
    expect(find.text('YOUR UPLINK WALLET'), findsOneWidget);
    expect(find.text(_address), findsOneWidget);
    expect(find.byKey(const ValueKey('wallet-own-qr')), findsOneWidget);
    expect(find.text('1.5 MON'), findsOneWidget);
    expect(find.text('42 SDUST'), findsOneWidget);
    expect(find.text('Your address on Monad testnet'), findsOneWidget);
    // Stardust moves between Uplink and the wallet from here (test/stardust_move_test.dart).
    expect(find.text('Withdraw Stardust from Uplink'), findsOneWidget);
    expect(find.text('Deposit Stardust into Uplink'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('wallet-own-fund')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('faucet.monad.xyz'), findsOneWidget);
    expect(find.textContaining('never leaves this device'), findsOneWidget);
    expect(find.textContaining('Anyone with your recovery words has this wallet too'), findsOneWidget);
    expect(find.textContaining('never holds your keys'), findsNothing, reason: 'not so of the built-in wallet');
    expect(find.text('Send MON to your address'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('wallet-connect')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const ValueKey('wallet-connect')), findsOneWidget, reason: 'another wallet can still be connected');
    // Nothing but Monad: no other network's address, no USDC.
    expect(find.textContaining('USDC'), findsNothing);
    expect(find.text('Ethereum'), findsNothing);
    expect(find.byKey(const ValueKey('wallet-own-stardust')), findsOneWidget);
    await done(tester);
  });

  testWidgets('right to left: the row\'s mark at the start, on the right, and the address still left to right', (tester) async {
    final w = await built(tester);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, WalletScreen(wallet: w), AppState(), direction: TextDirection.rtl);
    final row = find.byKey(const ValueKey('wallet-own-address'));
    final icon = tester.getCenter(find.descendant(of: row, matching: find.byType(NetworkIcon)));
    final label = tester.getCenter(find.descendant(of: row, matching: find.text('Your address on Monad testnet')));
    expect(icon.dx, greaterThan(label.dx));
    final address = find.text(_address);
    expect(Directionality.of(tester.element(address)), TextDirection.ltr);
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('Settings\' row says it is built in', (tester) async {
    final w = await built(tester);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, WalletSettingsRow(wallet: w), AppState());
    expect(find.textContaining('Your Uplink wallet · 0x7099…79C8'), findsOneWidget);
    expect(find.text('Built in'), findsOneWidget);
    await done(tester);
  });

  testWidgets('a connected wallet takes over, and the page offers the built-in one back', (tester) async {
    final w = await built(tester);
    final theirs = FakeWallet(relay);
    await tester.runAsync(() async {
      await w.startConnecting();
      theirs.pair(w.connectUri!);
      for (var i = 0; i < 50 && w.session == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect(w.usingOwn, isFalse);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, WalletScreen(wallet: w), AppState());
    expect(find.text('CONNECTED WALLET'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('wallet-use-own')), 200, scrollable: find.byType(Scrollable).first);
    tester.widget<SettingRow>(find.byKey(const ValueKey('wallet-use-own'))).onPress!();
    await settle(tester);
    expect(w.usingOwn, isTrue);
    expect(find.text('YOUR UPLINK WALLET'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('wallet-use-other')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const ValueKey('wallet-use-other')), findsOneWidget);
    await done(tester);
  });

  testWidgets('the approval: to whom, how much and the fee, and nothing goes unless it is pressed', (tester) async {
    final own = OwnWallet.fromSeed(List<int>.filled(64, 7));
    final q = OwnSendQuote(
      asset: WalletAsset.mon,
      to: '0x3535353535353535353535353535353535353535',
      value: BigInt.parse('250000000000000000'),
      tx: Eip1559Tx(chainId: 143, nonce: BigInt.zero, maxPriorityFeePerGas: BigInt.from(2000000000), maxFeePerGas: BigInt.from(102000000000), gasLimit: BigInt.from(21000), to: '0x3535353535353535353535353535353535353535', value: BigInt.parse('250000000000000000')),
      fee: BigInt.from(21000) * BigInt.from(52000000000),
      held: BigInt.parse('1000000000000000000'),
    );
    expect(own.address, startsWith('0x'));
    final sheet = await loadSheet(tester);
    bool? said;
    await pumpScreen(
      tester,
      sheet,
      Builder(builder: (context) => GestureDetector(key: const ValueKey('go'), behavior: HitTestBehavior.opaque, onTap: () async => said = await approveOwnSend(context, q, name: 'Maya'), child: const SizedBox.expand())),
      AppState(),
    );
    await tester.tap(find.byKey(const ValueKey('go')));
    await settle(tester);
    expect(find.text('Send 0.25 MON on Monad to Maya?'), findsOneWidget);
    expect(find.text('0x3535353535353535353535353535353535353535'), findsOneWidget);
    expect(find.text('About 0.001092 MON, at most 0.002142 MON'), findsOneWidget);
    await tester.tap(find.text('Approve and send'));
    await settle(tester);
    expect(said, isTrue);

    // Closed without pressing it: no.
    await tester.tap(find.byKey(const ValueKey('go')));
    await settle(tester);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    expect(said, isFalse);
    await done(tester);
  });
}
