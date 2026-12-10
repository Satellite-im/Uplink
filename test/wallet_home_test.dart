import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/ui/wallet/wallet_home.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/eth_tx.dart';
import 'package:ghost_messaging/wallet/rpc.dart';
import 'package:ghost_messaging/wallet/wallet.dart';

import 'support/list_harness.dart';
import 'support/space_call_harness.dart';
import 'support/wallet_harness.dart';

/// The wallet's own page from the rail (lib/ui/wallet/wallet_home.dart; Matt, 2026-12-10: "add a wallet icon in the
/// sidebar to open the wallet ... make it a full screen experience with a sidebar and main content area"): its
/// sidebar of places on a computer, chips on a phone, the numbers large and grouped, and each place's way in and out.
const _words = 'test test test test test test test test test test test junk';
const _address = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8';

/// Monad holding 12,345.678 MON and 42 SDUST for the address.
/// Transactions it is handed go into [sent].
ChainRpc _monad([List<String>? sent]) => ChainRpc(OwnChain.chain, post: (url, body) async {
      final j = jsonDecode(body) as Map;
      final params = (j['params'] as List?) ?? const [];
      final result = switch (j['method']) {
        'eth_getBalance' => hexQuantity(BigInt.parse('12345678000000000000000')),
        'eth_call' => hexQuantity(BigInt.parse('42000000000000000000')),
        'eth_getBlockByNumber' => {'baseFeePerGas': hexQuantity(BigInt.from(50000000000))},
        'eth_maxPriorityFeePerGas' => hexQuantity(BigInt.from(2000000000)),
        'eth_estimateGas' => hexQuantity(BigInt.from(21000)),
        'eth_getCode' => '0x',
        'eth_getTransactionByHash' => null,
        'eth_sendRawTransaction' => () {
            sent?.add(params[0] as String);
            return txHashOf(hexBytes(params[0] as String));
          }(),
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

  Future<Wallet> built(WidgetTester tester, {List<String>? sent}) async {
    final w = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial, open: (_) async => true, rpc: (c) => _monad(sent), write: (_, _) async => true, words: () async => _words.split(' '));
    wallets.add(w);
    await tester.runAsync(w.load);
    return w;
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  }

  test('numbers are grouped by thousands, their decimals cut to four', () {
    expect(groupedCoins(BigInt.parse('12345678000000000000000'), places: 18), '12,345.678');
    expect(groupedCoins(BigInt.parse('1234567891'), places: 6), '1,234.5678');
    expect(groupedCoins(BigInt.from(999), places: 0), '999');
    expect(groupedCoins(BigInt.from(1000000), places: 0), '1,000,000');
  });

  for (final dark in [false, true]) {
    testWidgets('on a computer: the sidebar of places, the wallet at its head, and every place drawn (${dark ? 'dark' : 'light'})', (tester) async {
      final w = await built(tester);
      final h = await SpaceHarness.load(tester);
      final opened = <String>[];
      Future<bool> open(String url) async {
        opened.add(url);
        return true;
      }

      await h.shoot(tester, WalletHome(wallet: w, open: open), 'wallet-home', size: const Size(1280, 800), dark: dark, dir: '../build/shots');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await settle(tester);
      await h.again(tester, 'wallet-home', dark: dark, dir: '../build/shots');
      expect(find.byKey(const ValueKey('wallet-home-side')), findsOneWidget);
      expect(find.byKey(const ValueKey('wallet-home-chips')), findsNothing);
      for (final p in WalletPlace.values) {
        expect(find.byKey(ValueKey('wallet-home-place-${p.name}')), findsOneWidget, reason: p.name);
      }
      expect(find.text('Uplink wallet'), findsOneWidget);
      expect(find.text('12,345.678'), findsWidgets, reason: 'the MON held, whole and grouped');
      // Each place, from the sidebar.
      for (final p in WalletPlace.values) {
        await tester.tap(find.byKey(ValueKey('wallet-home-place-${p.name}')));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await settle(tester);
        expect(tester.state<WalletHomeState>(find.byType(WalletHome)).place, p);
        expect(tester.takeException(), isNull, reason: p.name);
        await h.again(tester, 'wallet-home-${p.name}', dark: dark, dir: '../build/shots');
      }
      await done(tester);
    });
  }

  testWidgets('Deposit: the address in full with its QR code, and Copy', (tester) async {
    final w = await built(tester);
    final h = await SpaceHarness.load(tester);
    await h.shoot(tester, WalletHome(wallet: w, place: WalletPlace.deposit, open: (_) async => true), 'wallet-home-deposit-open', size: const Size(1280, 800), dir: '../build/shots');
    await settle(tester);
    expect(find.byKey(const ValueKey('wallet-home-qr')), findsOneWidget);
    expect(find.text(_address), findsOneWidget);
    expect(find.byKey(const ValueKey('wallet-home-deposit-copy')), findsOneWidget);
    await done(tester);
  });

  testWidgets('Withdraw and Activity lead out: a friend, and the explorer', (tester) async {
    final w = await built(tester);
    final h = await SpaceHarness.load(tester);
    final opened = <String>[];
    await h.shoot(tester, WalletHome(wallet: w, place: WalletPlace.activity, open: (u) async {
      opened.add(u);
      return true;
    }), 'wallet-home-activity-open', size: const Size(1280, 800), dir: '../build/shots');
    await settle(tester);
    await tester.tap(find.byKey(ValueKey('wallet-home-activity-${OwnChain.chain.id}')));
    await settle(tester);
    expect(opened, [OwnChain.chain.addressPage(_address)]);
    await tester.tap(find.byKey(const ValueKey('wallet-home-place-withdraw')));
    await settle(tester);
    expect(find.byKey(const ValueKey('wallet-home-withdraw-friend')), findsOneWidget);
    await done(tester);
  });

  Future<void> typeIn(WidgetTester tester, String key, String text) async {
    await tester.enterText(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)), text);
    await settle(tester);
  }

  // Matt, 2026-12-10, asked whether to add withdrawing to any outside address: "carry on".
  testWidgets('Withdraw to an address: a wrong one, your own and the token contract are refused; a right one is asked about, then sent', (tester) async {
    final sent = <String>[];
    final w = await built(tester, sent: sent);
    final h = await SpaceHarness.load(tester);
    final opened = <String>[];
    await h.shoot(
      tester,
      WalletHome(
        wallet: w,
        place: WalletPlace.withdraw,
        open: (u) async {
          opened.add(u);
          return true;
        }
      ),
      'wallet-home-withdraw-open',
      size: const Size(1280, 800),
      dir: '../build/shots'
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    expect(find.byKey(const ValueKey('wallet-home-out')), findsOneWidget);
    expect(find.byKey(const ValueKey('wallet-home-out-bad')), findsNothing, reason: 'nothing typed yet');

    await typeIn(tester, 'wallet-home-out-to', '0x1234');
    expect(find.byKey(const ValueKey('wallet-home-out-bad')), findsOneWidget);
    expect(find.text('That isn\'t an address on ${OwnChain.chain.name}.'), findsWidgets);
    await typeIn(tester, 'wallet-home-out-to', _address.toLowerCase());
    expect(find.text('That is your own address.'), findsWidgets);
    await typeIn(tester, 'wallet-home-out-to', OwnChain.stardustToken!);
    expect(find.byKey(const ValueKey('wallet-home-out-bad')), findsNothing, reason: 'MON is chosen, so the token contract is an address like any');

    const to = '0x3535353535353535353535353535353535353535';
    await typeIn(tester, 'wallet-home-out-to', to);
    expect(find.byKey(const ValueKey('wallet-home-out-good')), findsOneWidget);
    expect(find.text('Say how much to send.'), findsWidgets);
    await typeIn(tester, 'wallet-home-out-amount', '99999');
    expect(find.textContaining('Your wallet holds'), findsWidgets);
    await typeIn(tester, 'wallet-home-out-amount', '1.5');
    await h.again(tester, 'wallet-home-withdraw-filled', dir: '../build/shots');
    expect(find.textContaining('Review and send 1.5 MON'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('wallet-home-out-send')));
    for (var i = 0; i < 20 && find.text('Approve and send').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await settle(tester);
    expect(find.text(to), findsWidgets, reason: 'the whole address, on the approval sheet');
    await tester.tap(find.text('Approve and send'));
    for (var i = 0; i < 20 && find.byKey(const ValueKey('wallet-home-out-sent')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await settle(tester);
    expect(sent, hasLength(1));
    expect(find.byKey(const ValueKey('wallet-home-out-sent')), findsOneWidget);
    expect(find.textContaining('Sent 1.5 MON'), findsWidgets);
    await h.again(tester, 'wallet-home-withdraw-sent', dir: '../build/shots');
    await tester.tap(find.byKey(const ValueKey('wallet-home-out-tx')));
    await settle(tester);
    expect(opened, [OwnChain.chain.txPage(txHashOf(hexBytes(sent.single)))]);
    await done(tester);
  });

  testWidgets('Withdraw to an address: Stardust refuses its own contract', (tester) async {
    final w = await built(tester);
    final h = await SpaceHarness.load(tester);
    await h.shoot(
      tester,
      WalletHome(wallet: w, place: WalletPlace.withdraw, open: (_) async => true),
      'wallet-home-withdraw-sdust',
      size: const Size(1280, 800),
      dir: '../build/shots'
    );
    await settle(tester);
    final chips = find.descendant(
      of: find.byKey(const ValueKey('wallet-home-out-assets')),
      matching: find.byWidgetPredicate((x) => x.key is ValueKey<String> && (x.key! as ValueKey<String>).value.startsWith('wallet-home-out-asset-'))
    );
    expect(chips, findsAtLeastNWidgets(2));
    await tester.tap(chips.at(1));
    await settle(tester);
    await typeIn(tester, 'wallet-home-out-to', OwnChain.stardustToken!);
    expect(find.byKey(const ValueKey('wallet-home-out-bad')), findsOneWidget);
    expect(find.textContaining('contract itself'), findsWidgets);
    await done(tester);
  });

  testWidgets('on a phone: the places are chips over the page', (tester) async {
    final w = await built(tester);
    final h = await SpaceHarness.load(tester);
    await h.shoot(tester, WalletHome(wallet: w, open: (_) async => true), 'wallet-home-phone', dir: '../build/shots');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    await h.again(tester, 'wallet-home-phone', dir: '../build/shots');
    expect(find.byKey(const ValueKey('wallet-home-chips')), findsOneWidget);
    expect(find.byKey(const ValueKey('wallet-home-side')), findsNothing);
    expect(tester.takeException(), isNull);
    await done(tester);
  });
}
