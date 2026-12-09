import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/kit/settings_kit.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/packet.dart' show Envelope;
import 'package:ghost_messaging/plugins/registry.dart';
import 'package:ghost_messaging/plugins/wallet.dart';
import 'package:ghost_messaging/sms.dart' show Person;
import 'package:ghost_messaging/ui/common.dart' show IconTap;
import 'package:ghost_messaging/ui/thread.dart';
import 'package:ghost_messaging/ui/wallet/wallet_cards.dart';
import 'package:ghost_messaging/ui/wallet/wallet_panel.dart';
import 'package:ghost_messaging/ui/wallet/wallet_screen.dart';
import 'package:ghost_messaging/ui/wallet/wallet_send.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/pay_card.dart';
import 'package:ghost_messaging/wallet/payments.dart';
import 'package:ghost_messaging/wallet/rpc.dart';
import 'package:ghost_messaging/wallet/wallet.dart';
import 'package:ghost_messaging/wallet/wc/wc_relay.dart';

import 'support/list_harness.dart';
import 'support/space_call_harness.dart';
import 'support/wallet_harness.dart';

/// The Wallet plugin as it is drawn (lib/ui/wallet/, lib/plugins/wallet.dart): its place in Settings › Plugins, the page
/// a wallet is connected from, the page coins are sent from, the three cards in a chat, and where a conversation with
/// a friend offers them. The wallet and the relay between are stand-ins (test/support/wallet_harness.dart).
class _NoBuddies implements BuddiesPort {
  @override
  Future<({String id, String key})> me() async => (id: 'me', key: '');
  @override
  String? get username => 'me';
  @override
  String get displayName => 'Me';
  @override
  String get bio => '';
  @override
  Future<({String id, String key})?> whois(String username) async => null;
  @override
  Future<void> keep(String json) async {}
  @override
  Future<String> kept() async => '[]';
  @override
  Future<bool> send(String id, Envelope envelope, {bool sealed = true}) async => false;
  @override
  Stream<({String from, Envelope envelope})> get received => const Stream.empty();
  @override
  Stream<({String from, Envelope envelope})> get greetings => const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeWcRelay relay;
  late FakeWallet theirs;
  late FakeChain chain;
  late List<String> written;
  late List<String> opened;
  final wallets = <Wallet>[];

  Wallet make({bool phone = false}) {
    final w = Wallet(
      config: testConfig,
      vault: MemoryVault(),
      dial: relay.dial,
      phone: phone,
      open: (url) async {
        opened.add(url);
        return true;
      },
      rpc: (_) => chain.rpc,
      write: (address, words) async {
        written.add(words);
        return true;
      },
    );
    wallets.add(w);
    return w;
  }

  /// A wallet connected to the stand-in, the pairing made and settled.
  Future<Wallet> connected(WidgetTester tester, {bool phone = false}) async {
    final w = make(phone: phone);
    await w.startConnecting();
    theirs.pair(w.connectUri!);
    await tester.pump();
    // The pairing asks once more for what waits, three seconds on: let that pass.
    await tester.pump(const Duration(seconds: 4));
    expect(w.session, isNotNull, reason: w.connectProblem);
    return w;
  }

  /// Ends a test that drew a page: the page goes, and time passes until nothing waits any more (a toast, the line to
  /// the relay let go of once no page holds it, a card's next look at its chain). The wallets themselves are shut once
  /// the test is over, outside its made-up time.
  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 6));
  }

  WalletFriend maya() => (
        id: 'maya-id',
        name: 'Maya',
        address: '@maya',
        write: (words) async {
          written.add(words);
          return true;
        },
      );

  setUp(() {
    relay = FakeWcRelay();
    theirs = FakeWallet(relay);
    chain = FakeChain(WalletChain.ethereum);
    written = [];
    opened = [];
  });

  tearDown(() async {
    for (final w in wallets) {
      await w.shut();
    }
    wallets.clear();
  });

  test('the plugin: in Plugins, off until added, and plain about what it reaches', () {
    const p = WalletPlugin();
    expect(PluginRegistry.shippedIds, contains('wallet'));
    expect((p.id, p.name, p.onByDefault), ('wallet', 'Wallet', false));
    expect(p.description, allOf(contains('Uplink wallet'), contains('recovery words'), contains('never gives Uplink its keys')));
    expect(p.reaches.map((r) => r.label).join(' '), allOf(contains('WalletConnect'), contains('Ethereum, Monad, Base and Solana'), contains('Your keys, kept on your devices')));
    expect(p.adds.join(' '), allOf(contains('Send coins'), contains('Share my wallet address')));
    final store = MemoryStore();
    final registry = PluginRegistry(shippedPlugins);
    final listed = registry.plugins.whereType<WalletPlugin>().single;
    expect(registry.isOn(listed, store), isFalse);
    store.write('plugin_wallet', 'on');
    expect(registry.isOn(listed, store), isTrue);
  });

  test('what a payment card says, by where it stands', () {
    final card = WalletPayment(chain: WalletChain.ethereum, value: parseCoins('0.05')!, to: mayaAddress, tx: txHash(1), note: 'for the pizza');
    final bare = WalletPayment(chain: WalletChain.monad, value: parseCoins('2')!, to: mayaAddress, tx: txHash(2));
    expect(paymentCardWords(card, PaymentState.confirmed, mine: false, name: 'Maya'), (title: 'Maya sent you 0.05 ETH on Ethereum', line: 'for the pizza'));
    expect(paymentCardWords(bare, PaymentState.confirmed, mine: true, name: 'Maya'), (title: 'You sent Maya 2 MON on Monad', line: 'Confirmed on Monad.'));
    expect(paymentCardWords(card, PaymentState.pending, mine: false, name: 'Maya'), (title: '0.05 ETH on Ethereum from Maya', line: 'On its way. Waiting for Ethereum to confirm it.'));
    expect(paymentCardWords(card, PaymentState.unknown, mine: true, name: 'Maya'), (title: '0.05 ETH on Ethereum to Maya', line: 'Not confirmed yet. Checking with Ethereum.'));
    expect(paymentCardWords(card, PaymentState.failed, mine: false, name: 'Maya'), (title: 'Not sent', line: 'This transfer failed on Ethereum. No coins moved.'));
    // Nothing that isn't confirmed ever says coins were sent, except as what the message claims.
    for (final state in [PaymentState.pending, PaymentState.unknown, PaymentState.failed, PaymentState.unmatched, PaymentState.missing]) {
      final w = paymentCardWords(card, state, mine: false, name: 'Maya');
      expect(w.title, isNot(contains('sent you')), reason: '$state');
      if (w.line!.contains('sent you')) expect(w.line, startsWith('This says'), reason: '$state');
    }
    expect(paymentCardWords(card, PaymentState.unmatched, mine: false, name: 'Maya').line, contains('Etherscan'));
    expect(paymentCardWords(card, PaymentState.confirmed, mine: false, name: 'Maya', repeat: true).line, contains('Nothing more was sent'));
    final off = paymentCardWords(card, PaymentState.confirmed, mine: false, name: 'Maya', checks: false);
    expect(off.title, 'Maya says 0.05 ETH on Ethereum was sent to you');
    expect(off.line, contains('Add the Wallet plugin'));
  });

  testWidgets('the cards in a chat: a payment follows the chain, an address is remembered, an ask is answered', (tester) async {
    final h = await SpaceHarness.load(tester);
    final app = AppState();
    // The test's own clock, moved with the test's made-up time.
    var now = DateTime(2026, 11, 28, 12);
    final payments = Payments(app: app, now: () => now, rpc: (_) => chain.rpc);
    final book = WalletBook(app: app);
    final paid = WalletPayment(chain: WalletChain.ethereum, value: parseCoins('0.05')!, to: myAddress, tx: txHash(1), note: 'for the pizza');
    final onItsWay = WalletPayment(chain: WalletChain.ethereum, value: parseCoins('1')!, to: myAddress, tx: txHash(2));
    final wrong = WalletPayment(chain: WalletChain.ethereum, value: parseCoins('9')!, to: myAddress, tx: txHash(3));
    chain.put(paid.tx, to: myAddress, value: paid.value, from: mayaAddress, block: 990);
    chain.put(onItsWay.tx, to: myAddress, value: onItsWay.value, from: mayaAddress);
    chain.put(wrong.tx, to: myAddress, value: BigInt.one, from: mayaAddress, block: 990);
    const theirAddress = WalletAddress(address: mayaAddress, chains: [1, 143]);
    await h.shoot(
      tester,
      SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 60),
          WalletAskCard(mine: false, friend: maya()),
          WalletAddressCard(card: theirAddress, mine: false, friend: maya(), at: 500, book: book),
          WalletPaymentCard(card: paid, mine: false, name: 'Maya', payments: payments, open: (url) async {
            opened.add(url);
            return true;
          }),
          WalletPaymentCard(card: onItsWay, mine: false, name: 'Maya', payments: payments),
          WalletPaymentCard(card: wrong, mine: false, name: 'Maya', payments: payments),
          WalletPaymentCard(card: paid, mine: false, name: 'Maya', payments: payments, repeat: true),
          WalletPaymentCard(card: paid, mine: false, name: 'Maya', payments: payments, checks: false),
        ]),
      ),
      'wallet-cards',
    );
    await settle(tester);
    expect(find.text('Maya asked for your wallet address'), findsOneWidget);
    expect(find.text('Maya\'s wallet address'), findsOneWidget);
    expect(find.textContaining(mayaAddress), findsOneWidget);
    expect(find.textContaining('Receives ETH and USDC on Ethereum · MON and USDC on Monad'), findsOneWidget);
    expect(book.of('maya-id')!.card, theirAddress, reason: 'a friend\'s address is learned as its card is drawn');
    expect(find.text('Maya sent you 0.05 ETH on Ethereum'), findsOneWidget);
    expect(find.text('for the pizza'), findsOneWidget);
    expect(find.text('1 ETH on Ethereum from Maya'), findsOneWidget);
    expect(find.textContaining('On its way'), findsOneWidget);
    expect(find.text('Not confirmed'), findsOneWidget);
    expect(find.textContaining('This says Maya sent you 9 ETH on Ethereum'), findsOneWidget);
    expect(find.text('Payment card, repeated'), findsOneWidget);
    expect(find.text('Maya says 0.05 ETH on Ethereum was sent to you'), findsOneWidget);
    // The transfer that was on its way lands, and its card says so by itself.
    chain.put(onItsWay.tx, to: myAddress, value: onItsWay.value, from: mayaAddress, block: 998);
    now = now.add(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(find.text('Maya sent you 1 ETH on Ethereum'), findsOneWidget);
    expect(find.text('Confirmed on Ethereum.'), findsOneWidget);
    // A press on a payment offers its page on the explorer.
    await tester.tap(find.text('Maya sent you 0.05 ETH on Ethereum'));
    await settle(tester);
    await tester.tap(find.text('Look at it on Etherscan'));
    await settle(tester);
    expect(opened.single, 'https://etherscan.io/tx/${txHash(1)}');
    await done(tester);
  });

  testWidgets('connecting: a code to scan and a link to copy, then what is connected, then letting go', (tester) async {
    final h = await SpaceHarness.load(tester);
    final w = make();
    await h.shoot(tester, WalletScreen(wallet: w), 'wallet-idle');
    await settle(tester);
    expect(find.text('Connect a wallet'), findsOneWidget);
    expect(find.textContaining('never holds your keys or your coins'), findsOneWidget);
    // The wallets known to connect, by name, and that an exchange account doesn't (GMFB-129).
    expect(find.text('Coinbase Wallet'), findsOneWidget);
    expect(find.text('Kraken Wallet'), findsOneWidget);
    expect(find.textContaining('An exchange account, like Binance or Kraken, can\'t connect'), findsOneWidget);

    tester.widget<SettingRow>(find.byKey(const ValueKey('wallet-connect'))).onPress!();
    await settle(tester);
    expect(find.byKey(const ValueKey('wallet-qr')), findsOneWidget);
    expect(find.text('SCAN IT WITH YOUR WALLET'), findsOneWidget);
    expect(find.textContaining('Open MetaMask'), findsNothing, reason: 'on a computer the wallet is on another device');
    await h.again(tester, 'wallet-connecting');
    final clipboard = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard.add((call.arguments as Map)['text'] as String);
      return null;
    });
    tester.widget<SettingRow>(find.byKey(const ValueKey('wallet-copy-link'))).onPress!();
    await settle(tester);
    expect(clipboard.single, w.connectUri);

    theirs.pair(w.connectUri!);
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.byKey(const ValueKey('wallet-qr')), findsNothing);
    expect(find.text('Test Wallet'), findsOneWidget);
    expect(find.text(myAddress), findsNWidgets(2), reason: 'the address on each chain');
    // How to receive each, network by network, and that the two USDCs are apart.
    expect(find.text('HOW TO RECEIVE'), findsOneWidget);
    expect(find.text('On Ethereum: ETH and USDC'), findsOneWidget);
    expect(find.text('On Monad: MON and USDC'), findsOneWidget);
    expect(find.textContaining('the network called Ethereum or ERC-20'), findsOneWidget);
    expect(find.textContaining('the network called Monad'), findsOneWidget);
    expect(find.textContaining('USDC sent on Ethereum stays USDC on Ethereum and never shows up as USDC on Monad'), findsOneWidget);
    await h.again(tester, 'wallet-connected');

    await tester.scrollUntilVisible(find.byKey(const ValueKey('wallet-disconnect')), 300, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    tester.widget<SettingRow>(find.byKey(const ValueKey('wallet-disconnect'))).onPress!();
    await settle(tester);
    await tester.tap(find.text('Disconnect').last);
    await settle(tester);
    expect(w.session, isNull);
    expect(theirs.ended, isTrue);
    expect(find.text('Connect a wallet'), findsOneWidget);
    await done(tester);
  });

  testWidgets('on a phone a wallet is opened by name, and a pairing left on screen is given up as the page goes', (tester) async {
    final sheet = await loadSheet(tester);
    final w = make(phone: true);
    await pumpScreen(tester, sheet, WalletScreen(wallet: w), AppState());
    await settle(tester);
    tester.widget<SettingRow>(find.byKey(const ValueKey('wallet-connect'))).onPress!();
    await settle(tester);
    expect(find.text('OPEN IT IN YOUR WALLET'), findsOneWidget);
    final uri = w.connectUri!;
    tester.widget<SettingRow>(find.byKey(const ValueKey('wallet-open-MetaMask'))).onPress!();
    await settle(tester);
    expect(opened.single, 'https://metamask.app.link/wc?uri=${Uri.encodeComponent(uri)}');
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
    expect(w.connecting, isFalse);
    await done(tester);
  });

  testWidgets('a build with no project id says a wallet can\'t be connected, and offers nothing that would dial', (tester) async {
    final sheet = await loadSheet(tester);
    final w = Wallet(config: const WcRelayConfig(projectId: ''), vault: MemoryVault(), dial: relay.dial);
    wallets.add(w);
    await pumpScreen(tester, sheet, WalletScreen(wallet: w), AppState());
    await settle(tester);
    expect(find.byKey(const ValueKey('wallet-connect')), findsNothing);
    expect(find.text('Not available here'), findsOneWidget);
    expect(find.byKey(const ValueKey('wallet-works-with')), findsNothing);
    expect(relay.dialled, isEmpty);
    await done(tester);
  });

  testWidgets('the relay stays out of reach for a while: it is dialled again until it answers, and what the wallet said meanwhile is heard', (tester) async {
    final w = await connected(tester);
    w.hold();
    final sending = w.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.one, address: '@maya');
    await tester.pump();
    final id = theirs.requests.single.id;
    final dialled = relay.dialled.length;
    relay.down = true;
    relay.dropAll();
    await tester.pump();
    // Tried after a second, and again two seconds on: still out of reach, and nothing gives up.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));
    expect(relay.dialled.length, dialled);
    theirs.answer(id, txHash(3));
    relay.down = false;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(relay.dialled.length, dialled + 1);
    expect(await sending, txHash(3));
    w.release();
    await done(tester);
  });

  group('the page coins are sent from', () {
    late WalletBook book;

    Widget page(Wallet w) => SendCoinsScreen(
          friend: 'maya-id',
          name: 'Maya',
          address: '@maya',
          wallet: w,
          book: book,
          write: (words) async {
            written.add(words);
            return true;
          },
        );
    SettingRow send(WidgetTester tester) => tester.widget<SettingRow>(find.byKey(const ValueKey('send-coins-send')));

    /// Brings Send onto the screen: the page is longer than a phone's, with a section a network.
    Future<void> reveal(WidgetTester tester) async {
      if (find.byKey(const ValueKey('send-coins-amount')).evaluate().isEmpty) return;
      await tester.scrollUntilVisible(find.byKey(const ValueKey('send-coins-send')), 300, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    }

    setUp(() => book = WalletBook(app: AppState()));

    testWidgets('with no wallet connected it offers to connect one', (tester) async {
      final sheet = await loadSheet(tester);
      final w = make();
      await pumpScreen(tester, sheet, page(w), AppState());
      await settle(tester);
      expect(find.text('FIRST, A WALLET'), findsOneWidget);
      expect(find.byKey(const ValueKey('send-coins-amount')), findsNothing);
      tester.widget<SettingRow>(find.byKey(const ValueKey('send-coins-connect'))).onPress!();
      await settle(tester);
      expect(find.byType(WalletScreen), findsOneWidget);
      await done(tester);
    });

    testWidgets('with no address from the friend it asks them for one, in the chat', (tester) async {
      final sheet = await loadSheet(tester);
      final w = await connected(tester);
      await pumpScreen(tester, sheet, page(w), AppState());
      await settle(tester);
      expect(find.textContaining('Maya hasn\'t shared a wallet address with you here'), findsOneWidget);
      expect(find.byKey(const ValueKey('send-coins-amount')), findsNothing);
      tester.widget<SettingRow>(find.byKey(const ValueKey('send-coins-ask'))).onPress!();
      await settle(tester);
      expect(WalletAsk.of(written.single), isNotNull);
      expect(theirs.requests, isEmpty);
      await done(tester);
    });

    testWidgets('an amount within what the wallet holds, asked once more with the whole address, approved in the wallet, and the card written', (tester) async {
      final h = await SpaceHarness.load(tester);
      final w = await connected(tester);
      book.learn('maya-id', const WalletAddress(address: mayaAddress, chains: [1, 143]), 100);
      chain.balances[myAddress.toLowerCase()] = parseCoins('1.5')!;
      await h.shoot(tester, page(w), 'wallet-send');
      await settle(tester);
      expect(find.text('Maya'), findsOneWidget);
      expect(find.text(mayaAddress), findsOneWidget);
      for (final id in ['1', '1:usdc', '143', '143:usdc']) {
        expect(find.byKey(ValueKey('send-coins-asset-$id')), findsOneWidget, reason: id);
      }
      expect(find.textContaining('Your wallet holds about 1.5 ETH on Ethereum'), findsOneWidget);
      await reveal(tester);
      expect(send(tester).onPress, isNull, reason: 'no amount yet');

      await tester.enterText(find.byKey(const ValueKey('send-coins-amount')), '2');
      await settle(tester);
      await reveal(tester);
      expect(send(tester).onPress, isNull, reason: 'more than the wallet holds');
      await tester.enterText(find.byKey(const ValueKey('send-coins-amount')), '0.05');
      await tester.enterText(find.byKey(const ValueKey('send-coins-note')), 'for the pizza');
      await settle(tester);
      await reveal(tester);
      expect(send(tester).label, 'Send 0.05 ETH on Ethereum to Maya');
      await h.again(tester, 'wallet-send-ready');

      await reveal(tester);
      send(tester).onPress!();
      await settle(tester);
      expect(find.textContaining('Send 0.05 ETH on Ethereum to Maya? It goes to $mayaAddress on Ethereum, and can\'t be taken back.'), findsOneWidget);
      expect(theirs.requests, isEmpty, reason: 'nothing is asked of the wallet before the second yes');
      await tester.tap(find.text('Send 0.05 ETH on Ethereum'));
      await settle(tester);

      // The wallet has the request, and the page waits and says where to approve it.
      final asked = theirs.requests.single;
      expect(asked.chain, 'eip155:1');
      expect((asked.params as List).single, {'from': myAddress, 'to': mayaAddress, 'value': '0xb1a2bc2ec50000', 'data': '0x'});
      await reveal(tester);
      expect(send(tester).label, 'Waiting for Test Wallet…');
      expect(find.textContaining('Approve it in Test Wallet on your phone.'), findsOneWidget);
      expect(find.byKey(const ValueKey('send-coins-stop')), findsOneWidget);
      expect(written, isEmpty, reason: 'no card before the wallet says it sent');

      theirs.answer(asked.id, txHash(7));
      await settle(tester);
      final card = WalletPayment.of(written.single)!;
      expect((card.chain, card.value, card.to, card.tx, card.note), (WalletChain.ethereum, parseCoins('0.05'), mayaAddress, txHash(7), 'for the pizza'));
      expect(find.byType(SendCoinsScreen), findsNothing, reason: 'back in the chat');
      await done(tester);
    });

    testWidgets('on Monad, on a phone: the wallet is brought forward once, and a no there sends nothing', (tester) async {
      final sheet = await loadSheet(tester);
      final w = await connected(tester, phone: true);
      chain = FakeChain(WalletChain.monad)..balances[myAddress.toLowerCase()] = parseCoins('100')!;
      book.learn('maya-id', const WalletAddress(address: mayaAddress, chains: [1, 143]), 100);
      await pumpScreen(tester, sheet, page(w), AppState());
      await settle(tester);
      tester.widget<Pick>(find.descendant(of: find.byKey(const ValueKey('send-coins-asset-143')), matching: find.byType(Pick))).onPress();
      await tester.enterText(find.byKey(const ValueKey('send-coins-amount')), '12');
      await settle(tester);
      await reveal(tester);
      expect(send(tester).label, 'Send 12 MON on Monad to Maya');
      await reveal(tester);
      send(tester).onPress!();
      await settle(tester);
      await tester.tap(find.text('Send 12 MON on Monad'));
      await settle(tester);
      final asked = theirs.requests.single;
      expect(asked.chain, 'eip155:143');
      expect(((asked.params as List).single as Map)['gas'], '0x5208');
      expect(opened, ['https://wallet.example/wc?requestId=${asked.id}&sessionTopic=${w.session!.topic}'], reason: 'opened once, with the request in the link');
      expect(find.textContaining('Approve it in Test Wallet, then come back here.'), findsOneWidget);

      theirs.refuse(asked.id);
      await settle(tester);
      expect(find.text('You said no in your wallet. Nothing was sent.'), findsOneWidget);
      expect(written, isEmpty);
      expect(find.byType(SendCoinsScreen), findsOneWidget);
      await reveal(tester);
      expect(send(tester).onPress, isNotNull, reason: 'it can be tried again');
      await done(tester);
    });

    testWidgets('USDC on Monad: chosen under Monad, said with its network every time, the fee in MON', (tester) async {
      final h = await SpaceHarness.load(tester);
      final w = await connected(tester);
      chain = FakeChain(WalletChain.monad);
      chain.tokens[WalletAsset.usdcMonad.contract!.toLowerCase()] = {myAddress.toLowerCase(): BigInt.from(100000000)};
      book.learn('maya-id', const WalletAddress(address: mayaAddress, chains: [1, 143]), 100);
      await h.shoot(tester, page(w), 'wallet-send-usdc');
      await settle(tester);
      expect(find.text('ON ETHEREUM'), findsOneWidget);
      expect(find.text('ON MONAD'), findsOneWidget);
      expect(find.text('USDC on Ethereum'), findsOneWidget);
      expect(find.text('USDC on Monad'), findsOneWidget);
      expect(find.textContaining('Not the same as USDC on Monad'), findsOneWidget);
      expect(find.textContaining('Not the same as USDC on Ethereum'), findsOneWidget);
      tester.widget<Pick>(find.descendant(of: find.byKey(const ValueKey('send-coins-asset-143:usdc')), matching: find.byType(Pick))).onPress();
      await settle(tester);
      expect(find.text('HOW MUCH USDC ON MONAD'), findsOneWidget);
      expect(find.textContaining('Your wallet holds about 100 USDC on Monad'), findsOneWidget);
      expect(find.textContaining('pays the network\'s fee in MON'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('send-coins-amount')), '25');
      await settle(tester);
      await reveal(tester);
      expect(send(tester).label, 'Send 25 USDC on Monad to Maya');
      await h.again(tester, 'wallet-send-usdc-ready');
      await reveal(tester);
      send(tester).onPress!();
      await settle(tester);
      expect(find.textContaining('It goes to $mayaAddress on Monad, as USDC on Monad, not USDC on Ethereum, and can\'t be taken back.'), findsOneWidget);
      await tester.tap(find.text('Send 25 USDC on Monad'));
      await settle(tester);
      final asked = theirs.requests.single;
      expect(asked.chain, 'eip155:143');
      expect(((asked.params as List).single as Map)['to'], WalletAsset.usdcMonad.contract);
      theirs.answer(asked.id, txHash(5));
      await settle(tester);
      final card = WalletPayment.of(written.single)!;
      expect(card.asset, WalletAsset.usdcMonad);
      expect(written.single.split('\n').first, 'I sent you 25 USDC on Monad.');
      await done(tester);
    });

    testWidgets('the friend\'s address is good on one chain only: only that chain is offered', (tester) async {
      final sheet = await loadSheet(tester);
      final w = await connected(tester);
      book.learn('maya-id', const WalletAddress(address: mayaAddress, chains: [143]), 100);
      await pumpScreen(tester, sheet, page(w), AppState());
      await settle(tester);
      expect(find.byKey(const ValueKey('send-coins-asset-143')), findsOneWidget);
      expect(find.byKey(const ValueKey('send-coins-asset-143:usdc')), findsOneWidget);
      expect(find.byKey(const ValueKey('send-coins-asset-1')), findsNothing);
      expect(find.byKey(const ValueKey('send-coins-asset-1:usdc')), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('send-coins-amount')), 'lots');
      await settle(tester);
      await reveal(tester);
      expect(send(tester).onPress, isNull);
      await done(tester);
    });

    testWidgets('stopping the wait says coins may still go, and an approval afterwards still writes the card', (tester) async {
      final sheet = await loadSheet(tester);
      final w = await connected(tester);
      book.learn('maya-id', const WalletAddress(address: mayaAddress, chains: [1]), 100);
      chain.balances[myAddress.toLowerCase()] = parseCoins('3')!;
      await pumpScreen(tester, sheet, page(w), AppState());
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('send-coins-amount')), '0.2');
      await settle(tester);
      await reveal(tester);
      send(tester).onPress!();
      await settle(tester);
      await tester.tap(find.text('Send 0.2 ETH on Ethereum'));
      await settle(tester);
      tester.widget<SettingRow>(find.byKey(const ValueKey('send-coins-stop'))).onPress!();
      await settle(tester);
      expect(find.textContaining('Look in your wallet before sending again'), findsOneWidget);
      expect(written, isEmpty);
      theirs.answer(theirs.requests.single.id, txHash(9));
      await settle(tester);
      // Written by the wallet itself, into the conversation the transfer was for.
      expect(WalletPayment.of(written.single)!.tx, txHash(9));
      await done(tester);
    });
  });

  group('in a conversation', () {
    late List<Map<String, Object?>> messages;
    final mayaKeys = KeysSigner(NetKeys.generate());

    setUp(() {
      messages = [];
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
      messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
        switch (call.method) {
          case 'status':
            return const {'isDefault': true, 'contacts': true, 'notifications': true, 'phone': true};
          case 'messages':
            return messages;
          case 'e2e':
            return {'address': (call.arguments as Map)['address'], 'state': 'none', 'verified': false, 'changed': false};
          case 'prefs':
            return <String, String>{};
          case 'ghostPeers' || 'netSmsAvailable':
            return false;
          default:
            return null;
        }
      });
      Buddies.instance = Buddies(_NoBuddies())..all = [Buddy(username: 'maya', id: mayaKeys.id, key: base64Encode(mayaKeys.publicKey), name: 'Maya')];
      ChainRpc.post = chain.post;
      ChainRpc.forget();
      Payments.instance = Payments();
      WalletBook.instance = WalletBook();
    });
    tearDown(() {
      Buddies.instance = null;
      ChainRpc.forget();
    });

    Map<String, Object?> message(int id, String body, {bool outgoing = false}) =>
        {'id': id, 'kind': 'sms', 'address': '@maya', 'body': body, 'date': DateTime(2026, 11, 28, 12, id).millisecondsSinceEpoch, 'outgoing': outgoing, 'state': outgoing ? 'sent' : 'received', 'read': true};

    final paid = WalletPayment(chain: WalletChain.ethereum, value: parseCoins('0.05')!, to: myAddress, tx: txHash(1));

    testWidgets('with the plugin added: the + offers coins and an address, and the wallet\'s messages are cards checked against the chain', (tester) async {
      final sheet = await loadSheet(tester);
      chain.put(paid.tx, to: myAddress, value: paid.value, from: mayaAddress, block: 900);
      messages = [
        message(4, paid.words),
        message(3, const WalletAddress(address: mayaAddress, chains: [1]).words),
        message(2, const WalletAsk().words, outgoing: true),
        message(1, 'Hello'),
      ];
      final app = AppState()..set('plugin_wallet', 'on');
      await pumpScreen(tester, sheet, const ThreadScreen(thread: 61, people: [Person(address: '@maya', name: 'Maya')]), app);
      await settle(tester);
      expect(find.text('Maya sent you 0.05 ETH on Ethereum'), findsOneWidget, reason: 'looked up, and found');
      expect(find.text('Maya\'s wallet address'), findsOneWidget);
      expect(find.text('You asked Maya for a wallet address'), findsOneWidget);
      expect(find.textContaining('Wallet payment:'), findsNothing, reason: 'the cards, not their words');
      expect(find.textContaining('Wallet address:'), findsNothing);
      expect(find.textContaining('Wallet ask:'), findsNothing);
      expect(WalletBook.instance.of(mayaKeys.id)!.card.address, mayaAddress, reason: 'kept under the friend\'s own id');
      // The wallet in the message bar opens its panel.
      tester.widget<IconTap>(find.byKey(const ValueKey('composer-wallet'))).onPressed!();
      await settle(tester);
      expect(find.byType(WalletPanelScreen), findsOneWidget);
      final panel = tester.widget<WalletPanelScreen>(find.byType(WalletPanelScreen));
      expect(panel.payments.single.card.tx, paid.tx);
      expect(panel.payments.single.mine, isFalse);
      Navigator.of(tester.element(find.byType(WalletPanelScreen))).pop();
      await settle(tester);
      final plus = tester.widget<IconTap>(find.byKey(const ValueKey('composer-plus')));
      plus.onPressed!();
      await settle(tester);
      expect(find.text('Send coins'), findsOneWidget);
      expect(find.text('Request coins'), findsOneWidget);
      expect(find.text('Share my wallet address'), findsOneWidget);
      await tester.tap(find.text('Send coins'));
      await settle(tester);
      expect(find.byType(SendCoinsScreen), findsOneWidget);
      await done(tester);
    });

    testWidgets('with the plugin not added: nothing is offered, nothing is asked of any chain, and a payment is only what the friend says', (tester) async {
      final sheet = await loadSheet(tester);
      chain.put(paid.tx, to: myAddress, value: paid.value, from: mayaAddress, block: 900);
      messages = [message(2, paid.words), message(1, const WalletAsk().words)];
      await pumpScreen(tester, sheet, const ThreadScreen(thread: 62, people: [Person(address: '@maya', name: 'Maya')]), AppState());
      await settle(tester);
      expect(find.text('Maya says 0.05 ETH on Ethereum was sent to you'), findsOneWidget);
      expect(find.text('Maya sent you 0.05 ETH on Ethereum'), findsNothing);
      expect(find.textContaining('Add the Wallet plugin in Settings › Plugins to answer'), findsOneWidget);
      expect(chain.asked, isEmpty);
      expect(find.byKey(const ValueKey('composer-wallet')), findsNothing, reason: 'no wallet in the bar without the plugin');
      final plus = tester.widget<IconTap>(find.byKey(const ValueKey('composer-plus')));
      plus.onPressed!();
      await settle(tester);
      expect(find.text('Send stardust'), findsOneWidget);
      expect(find.text('Send coins'), findsNothing);
      await done(tester);
    });

    testWidgets('someone who is no friend by username: the same words are a message and no card', (tester) async {
      final sheet = await loadSheet(tester);
      messages = [
        {...message(1, paid.words), 'address': '+15551230042'},
      ];
      await pumpScreen(tester, sheet, const ThreadScreen(thread: 63, people: [Person(address: '+15551230042', name: 'Dad')]), AppState()..set('plugin_wallet', 'on'));
      await settle(tester);
      expect(find.text('Dad sent you 0.05 ETH on Ethereum'), findsNothing);
      expect(find.textContaining('Wallet payment:', findRichText: true), findsOneWidget);
      expect(chain.asked, isEmpty);
      await done(tester);
    });
  });
}
