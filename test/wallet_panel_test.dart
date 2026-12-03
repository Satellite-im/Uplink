import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_kit.dart';
import 'package:ghost_messaging/ui/wallet/coin_icon.dart';
import 'package:ghost_messaging/ui/wallet/wallet_cards.dart';
import 'package:ghost_messaging/ui/wallet/wallet_panel.dart';
import 'package:ghost_messaging/ui/wallet/wallet_request.dart';
import 'package:ghost_messaging/ui/wallet/wallet_send.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/pay_card.dart';
import 'package:ghost_messaging/wallet/payments.dart';
import 'package:ghost_messaging/wallet/solana.dart';
import 'package:ghost_messaging/wallet/wallet.dart';

import 'support/list_harness.dart';
import 'support/space_call_harness.dart';
import 'support/wallet_harness.dart';

/// The wallet in a chat's message bar (Matt, 2026-11-28: "I'd like to have a physical wallet icon in the chatbar that
/// shows stats like balances send request etc"): its panel, and asking a friend for an amount.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a request, as words', () {
    final request = WalletRequest(asset: WalletAsset.usdcMonad, value: BigInt.from(25000000), to: myAddress, id: 'a1b2c3d4e5f60718', note: 'concert tickets');

    test('says what, how much and on which network, and reads back whole', () {
      expect(request.words.split('\n'), [
        'I\'m asking for 25 USDC on Monad.',
        'concert tickets',
        'Wallet request: {"c":143,"id":"a1b2c3d4e5f60718","t":"${WalletAsset.usdcMonad.contract}","to":"$myAddress","v":"25000000"}',
      ]);
      final back = WalletRequest.of(request.words)!;
      expect((back.asset, back.value, back.to, back.id, back.note), (WalletAsset.usdcMonad, BigInt.from(25000000), myAddress, 'a1b2c3d4e5f60718', 'concert tickets'));
      expect(walletPreview(request.words), 'I\'m asking for 25 USDC on Monad.\nconcert tickets');
      expect(walletCardLike(request.words), isTrue);
      final eth = WalletRequest(asset: WalletAsset.eth, value: parseCoins('0.1')!, to: myAddress, id: WalletRequest.newId());
      expect(WalletRequest.of(eth.words)!.label, '0.1 ETH on Ethereum');
      expect(WalletRequest.goodId(eth.id), isTrue);
    });

    test('words that don\'t agree with themselves are words', () {
      final lines = request.words.split('\n');
      expect(WalletRequest.of('I\'m asking for 25 USDC on Ethereum.\n${lines.last}'), isNull);
      expect(WalletRequest.of('I\'m asking for 250 USDC on Monad.\n${lines.last}'), isNull);
      expect(WalletRequest.of(lines.last), isNull);
      expect(WalletRequest.of('${lines.first}\n${lines.last.replaceFirst('a1b2c3d4e5f60718', 'xyz')}'), isNull);
      expect(WalletRequest.of('${lines.first}\n${lines.last.replaceFirst(myAddress, EthAddress.zero)}'), isNull);
    });

    test('a payment can name the request it pays', () {
      final paid = WalletPayment(chain: WalletChain.monad, value: BigInt.from(25000000), to: myAddress, tx: txHash(3), asset: WalletAsset.usdcMonad, request: request.id);
      final back = WalletPayment.of(paid.words)!;
      expect(back.request, request.id);
      expect(back.asset, WalletAsset.usdcMonad);
      expect(WalletPayment.of(paid.words.replaceFirst('"r":"a1b2c3d4e5f60718"', '"r":"no"')), isNull);
    });
  });

  test('what has gone each way counts confirmed transfers once each, and says how many are on their way', () {
    final a = WalletPayment(chain: WalletChain.monad, value: BigInt.from(25000000), to: mayaAddress, tx: txHash(1), asset: WalletAsset.usdcMonad);
    final b = WalletPayment(chain: WalletChain.ethereum, value: parseCoins('0.05')!, to: mayaAddress, tx: txHash(2));
    final c = WalletPayment(chain: WalletChain.monad, value: BigInt.from(5000000), to: myAddress, tx: txHash(3), asset: WalletAsset.usdcMonad);
    final d = WalletPayment(chain: WalletChain.monad, value: BigInt.from(1000000), to: myAddress, tx: txHash(4), asset: WalletAsset.usdcMonad);
    final states = {a.claim: PaymentState.confirmed, b.claim: PaymentState.confirmed, c.claim: PaymentState.confirmed, d.claim: PaymentState.pending};
    final totals = chatTotals([(card: a, mine: true), (card: a, mine: true), (card: b, mine: true), (card: c, mine: false), (card: d, mine: false)], (p) => states[p.claim] ?? PaymentState.unknown);
    expect(totalsWords(totals.sent), '0.05 ETH on Ethereum · 25 USDC on Monad');
    expect(totalsWords(totals.received), '5 USDC on Monad');
    expect(totals.waiting, 1);
    expect(totalsWords(const {}), 'Nothing yet');
  });

  group('drawn', () {
    late FakeWcRelay relay;
    late FakeWallet theirs;
    late FakeChain chain;
    late List<String> written;
    final wallets = <Wallet>[];

    WalletFriend maya() => (
          id: 'maya-id',
          name: 'Maya',
          address: '@maya',
          write: (words) async {
            written.add(words);
            return true;
          },
        );

    Future<Wallet> connected(WidgetTester tester) async {
      final w = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial, rpc: (_) => chain.rpc, write: (a, words) async {
        written.add(words);
        return true;
      });
      wallets.add(w);
      await w.startConnecting();
      theirs.pair(w.connectUri!);
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      return w;
    }

    Future<void> done(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 6));
    }

    setUp(() {
      relay = FakeWcRelay();
      theirs = FakeWallet(relay);
      chain = FakeChain(WalletChain.monad);
      written = [];
    });
    tearDown(() async {
      for (final w in wallets) {
        await w.shut();
      }
      wallets.clear();
    });

    testWidgets('the panel: what the wallet holds on each network, what went each way with Maya, her request to pay, and the actions', (tester) async {
      final h = await SpaceHarness.load(tester);
      final w = await connected(tester);
      chain.balances[myAddress.toLowerCase()] = parseCoins('12.5')!;
      chain.tokens[WalletAsset.usdcMonad.contract!.toLowerCase()] = {myAddress.toLowerCase(): BigInt.from(80250000)};
      final ledger = Payments(app: AppState(), rpc: (_) => chain.rpc);
      final sent = WalletPayment(chain: WalletChain.monad, value: BigInt.from(25000000), to: mayaAddress, tx: txHash(1), asset: WalletAsset.usdcMonad);
      final got = WalletPayment(chain: WalletChain.monad, value: parseCoins('3')!, to: myAddress, tx: txHash(2));
      chain.putToken(sent.tx, contract: WalletAsset.usdcMonad.contract!, to: mayaAddress, value: sent.value, block: 900);
      chain.put(got.tx, to: myAddress, value: got.value, from: mayaAddress, block: 900);
      final hers = WalletRequest(asset: WalletAsset.usdcMonad, value: BigInt.from(10000000), to: mayaAddress, id: '0011223344556677', note: 'pizza');
      await h.shoot(
        tester,
        WalletPanelScreen(friend: maya(), wallet: w, ledger: ledger, payments: [(card: sent, mine: true), (card: got, mine: false)], requests: [(card: hers, mine: false, paid: false)]),
        'wallet-panel',
      );
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.text('Ethereum'), findsOneWidget, reason: 'a heading a network, with its icon');
      expect(find.text('Monad'), findsOneWidget);
      expect(find.byType(CoinIcon), findsAtLeastNWidgets(4));
      expect(tester.widget<Text>(find.byKey(const ValueKey('wallet-panel-held-143'))).data, '12.5');
      expect(tester.widget<Text>(find.byKey(const ValueKey('wallet-panel-held-143:usdc'))).data, '80.25');
      expect(find.text('USDC on Monad'), findsOneWidget);
      expect(find.text('USDC on Ethereum'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('wallet-panel-sent')), matching: find.text('25 USDC')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('wallet-panel-received')), matching: find.text('3 MON')), findsOneWidget);
      expect(tester.getSemantics(find.byKey(const ValueKey('wallet-panel-sent'))).label, contains('You sent: 25 USDC on Monad'));
      expect(find.text('Maya asks for 10 USDC on Monad'), findsOneWidget);
      await h.again(tester, 'wallet-panel');
      // Her request opens the send page, filled in.
      await tester.scrollUntilVisible(find.byKey(const ValueKey('wallet-panel-request-0011223344556677')), 300, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
      await tester.tap(find.byKey(const ValueKey('wallet-panel-pay-0011223344556677')));
      await settle(tester);
      final pay = tester.widget<SendCoinsScreen>(find.byType(SendCoinsScreen));
      expect(pay.paying!.id, '0011223344556677');
      expect(find.text('Pay Maya'), findsOneWidget);
      await done(tester);
    });

    testWidgets('the panel with Solana: SOL and USDC on Solana beside Ethereum\'s, and what went each way in each', (tester) async {
      final h = await SpaceHarness.load(tester);
      theirs.accounts = ['eip155:1:$myAddress', 'solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp:$mySol'];
      final sol = FakeSolana();
      final w = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial, rpc: (c) => c.isSolana ? sol.rpc : chain.rpc, write: (a, words) async => true);
      wallets.add(w);
      await w.startConnecting();
      theirs.pair(w.connectUri!);
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      chain.balances[myAddress.toLowerCase()] = parseCoins('0.42')!;
      chain.tokens[WalletAsset.usdcEthereum.contract!.toLowerCase()] = {myAddress.toLowerCase(): BigInt.from(150000000)};
      sol.lamports[mySol] = parseCoins('3.75', places: 9)!.toInt();
      sol.tokenAccounts[SolAddress.associatedTokenAddress(mySol, WalletAsset.usdcSolana.contract!)] = '240500000';
      final ledger = Payments(app: AppState(), rpc: (c) => c.isSolana ? sol.rpc : chain.rpc);
      final sent = WalletPayment(chain: WalletChain.solana, value: BigInt.from(25000000), to: mayaSol, tx: sig(1), asset: WalletAsset.usdcSolana);
      final got = WalletPayment(chain: WalletChain.solana, value: parseCoins('0.5', places: 9)!, to: mySol, tx: sig(2));
      sol.put(sent.tx, owner: mayaSol, mint: WalletAsset.usdcSolana.contract, tokens: sent.value);
      sol.put(got.tx, from: mayaSol, to: mySol, lamportsTo: got.value);
      sol.finalized.addAll([sent.tx, got.tx]);
      final hers = WalletRequest(asset: WalletAsset.usdcSolana, value: BigInt.from(10000000), to: mayaSol, id: '8899aabbccddeeff', note: 'pizza');
      await h.shoot(
        tester,
        WalletPanelScreen(friend: maya(), wallet: w, ledger: ledger, payments: [(card: sent, mine: true), (card: got, mine: false)], requests: [(card: hers, mine: false, paid: false)]),
        'wallet-panel-solana',
      );
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.text('Solana'), findsOneWidget);
      expect(find.text('USDC on Solana'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const ValueKey('wallet-panel-held-101'))).data, '3.75');
      expect(tester.widget<Text>(find.byKey(const ValueKey('wallet-panel-held-101:usdc'))).data, '240.5');
      expect(find.text('Maya asks for 10 USDC on Solana'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('wallet-panel-received')), matching: find.text('0.5 SOL')), findsOneWidget);
      await h.again(tester, 'wallet-panel-solana');
      await done(tester);
    });

    testWidgets('a request: chosen by network, sent as a card naming this wallet\'s address there', (tester) async {
      final sheet = await loadSheet(tester);
      final w = await connected(tester);
      await pumpScreen(tester, sheet, RequestCoinsScreen(name: 'Maya', write: maya().write, wallet: w), AppState());
      await settle(tester);
      tester.widget<Pick>(find.descendant(of: find.byKey(const ValueKey('request-coins-asset-143:usdc')), matching: find.byType(Pick))).onPress();
      await tester.enterText(find.byKey(const ValueKey('request-coins-amount')), '25');
      await tester.enterText(find.byKey(const ValueKey('request-coins-note')), 'concert tickets');
      await settle(tester);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('request-coins-send')), 300, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
      final send = tester.widget<SettingRow>(find.byKey(const ValueKey('request-coins-send')));
      expect(send.label, 'Ask Maya for 25 USDC on Monad');
      send.onPress!();
      await settle(tester);
      final r = WalletRequest.of(written.single)!;
      expect((r.asset, r.value, r.to, r.note), (WalletAsset.usdcMonad, BigInt.from(25000000), myAddress, 'concert tickets'));
      expect(theirs.requests, isEmpty, reason: 'a request is a message: nothing is asked of the wallet');
      await done(tester);
    });

    testWidgets('paying a request: its coin, amount and address are its own, and the payment names it', (tester) async {
      final sheet = await loadSheet(tester);
      final w = await connected(tester);
      chain.tokens[WalletAsset.usdcMonad.contract!.toLowerCase()] = {myAddress.toLowerCase(): BigInt.from(100000000)};
      final hers = WalletRequest(asset: WalletAsset.usdcMonad, value: BigInt.from(10000000), to: mayaAddress, id: '0011223344556677');
      await pumpScreen(tester, sheet, SendCoinsScreen(friend: 'maya-id', name: 'Maya', address: '@maya', write: maya().write, wallet: w, book: WalletBook(app: AppState()), paying: hers), AppState());
      await settle(tester);
      expect(find.byKey(const ValueKey('send-coins-asset-143:usdc')), findsOneWidget);
      expect(find.byKey(const ValueKey('send-coins-asset-143')), findsNothing, reason: 'only what was asked for');
      expect(find.byKey(const ValueKey('send-coins-asset-1:usdc')), findsNothing);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('send-coins-send')), 300, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
      final send = tester.widget<SettingRow>(find.byKey(const ValueKey('send-coins-send')));
      expect(send.label, 'Send 10 USDC on Monad to Maya');
      send.onPress!();
      await settle(tester);
      await tester.tap(find.text('Send 10 USDC on Monad'));
      await settle(tester);
      final asked = theirs.requests.single;
      expect(((asked.params as List).single as Map)['data'], erc20Transfer(mayaAddress, BigInt.from(10000000)));
      theirs.answer(asked.id, txHash(6));
      await settle(tester);
      final card = WalletPayment.of(written.single)!;
      expect((card.request, card.asset, card.to), ('0011223344556677', WalletAsset.usdcMonad, mayaAddress));
      await done(tester);
    });
  });
}
