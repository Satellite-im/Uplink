import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/pay_card.dart';
import 'package:ghost_messaging/wallet/payments.dart';
import 'package:ghost_messaging/wallet/wallet.dart';

import 'support/wallet_harness.dart';

/// USDC on Ethereum and USDC on Monad (Matt, 2026-11-28: "Make sure we support USDC on Ethereum and Monad USDC with
/// clear distinctions about how to deposit each so we dont get confused"): two assets, each named with its network
/// wherever it is said, each sent as a call to its own contract, and each known by its own Transfer event.
void main() {
  group('the two USDCs', () {
    test('are Circle\'s contracts, 6 places each, and never named without their network', () {
      expect(WalletAsset.usdcEthereum.contract, '0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48');
      expect(WalletAsset.usdcMonad.contract, '0x754704Bc059F8C67012fEd69BC8A327a5aafb603');
      for (final a in [WalletAsset.usdcEthereum, WalletAsset.usdcMonad]) {
        expect(EthAddress.tidy(a.contract!), a.contract, reason: 'its checksum is its own');
        expect(a.places, 6);
        expect(a.symbol, 'USDC');
      }
      expect(WalletAsset.usdcEthereum.label, 'USDC on Ethereum');
      expect(WalletAsset.usdcMonad.label, 'USDC on Monad');
      expect(WalletAsset.usdcBase.label, 'USDC on Base');
      expect(WalletAsset.ethBase.label, 'ETH on Base', reason: 'Ether on Base is named with its network too');
      expect(WalletAsset.token(8453, WalletAsset.usdcEthereum.contract!), isNull);
      expect(WalletAsset.usdcMonad.amount(BigInt.from(25000000)), '25 USDC on Monad');
      expect(WalletAsset.eth.amount(parseCoins('0.05')!), '0.05 ETH on Ethereum');
      expect(WalletAsset.all.map((a) => a.id), ['1', '1:usdc', '143', '143:usdc', '8453', '8453:usdc', '101', '101:usdc']);
      expect(WalletAsset.on(WalletChain.monad), [WalletAsset.mon, WalletAsset.usdcMonad]);
      expect(WalletAsset.token(143, WalletAsset.usdcEthereum.contract!), isNull, reason: 'Ethereum\'s USDC is no token on Monad');
      expect(WalletAsset.token(1, WalletAsset.usdcEthereum.contract!.toLowerCase()), WalletAsset.usdcEthereum);
    });

    test('amounts in USDC have six places at most', () {
      expect(parseCoins('25', places: 6), BigInt.from(25000000));
      expect(parseCoins('2.50', places: 6), BigInt.from(2500000));
      expect(parseCoins('0.000001', places: 6), BigInt.one);
      expect(parseCoins('0.0000001', places: 6), isNull);
    });

    test('the call that moves them is ERC-20\'s transfer, to the friend, of the amount', () {
      expect(
        erc20Transfer(mayaAddress, BigInt.from(25000000)),
        '0xa9059cbb${mayaAddress.substring(2).toLowerCase().padLeft(64, '0')}${'17d7840'.padLeft(64, '0')}',
      );
      expect(addressWord(mayaAddress), '0x${'0' * 24}${mayaAddress.substring(2).toLowerCase()}');
    });
  });

  group('a USDC payment card', () {
    final card = WalletPayment(chain: WalletChain.monad, value: BigInt.from(25000000), to: mayaAddress, tx: txHash(4), note: 'rent', asset: WalletAsset.usdcMonad);

    test('says which USDC in the words anyone reads, and names its contract for the app', () {
      expect(card.words.split('\n').first, 'I sent you 25 USDC on Monad.');
      expect(card.words.split('\n').last, 'Wallet payment: {"c":143,"t":"${WalletAsset.usdcMonad.contract}","to":"$mayaAddress","tx":"${txHash(4)}","v":"25000000"}');
      final back = WalletPayment.of(card.words)!;
      expect((back.asset, back.value, back.to, back.note), (WalletAsset.usdcMonad, BigInt.from(25000000), mayaAddress, 'rent'));
      expect(back.label, '25 USDC on Monad');
      expect(walletPreview(card.words), 'I sent you 25 USDC on Monad.\nrent');
      expect(card.claim, isNot(WalletPayment(chain: WalletChain.monad, value: BigInt.from(25000000), to: mayaAddress, tx: txHash(4)).claim), reason: 'MON and USDC are two claims');
    });

    test('words that mix the two networks up are words', () {
      String mk(String first, Map<String, Object?> j) => '$first\nWallet payment: ${jsonEncode(j)}';
      final j = {'c': 143, 't': WalletAsset.usdcMonad.contract, 'to': mayaAddress, 'tx': txHash(4), 'v': '25000000'};
      expect(WalletPayment.of(mk('I sent you 25 USDC on Monad.', j)), isNotNull);
      expect(WalletPayment.of(mk('I sent you 25 USDC on Ethereum.', j)), isNull, reason: 'the words say Ethereum, the card Monad');
      expect(WalletPayment.of(mk('I sent you 25 USDC on Monad.', {...j, 't': WalletAsset.usdcEthereum.contract})), isNull, reason: 'Ethereum\'s contract on Monad');
      expect(WalletPayment.of(mk('I sent you 25 USDC on Monad.', {...j, 't': WalletAsset.usdcMonad.contract!.toLowerCase()})), isNull);
      expect(WalletPayment.of(mk('I sent you 25 MON on Monad.', j)), isNull);
      expect(WalletPayment.of(mk('I sent you 25000000 USDC on Monad.', j)), isNull, reason: 'six places, not eighteen');
      expect(WalletPayment.of(mk('I sent you 25 USDC on Monad.', {...j, 't': '0x${'1' * 40}'})), isNull, reason: 'a token this app doesn\'t send');
    });
  });

  group('checked against the chain by its Transfer event', () {
    late FakeChain chain;
    late Payments payments;
    late DateTime now;
    final contract = WalletAsset.usdcMonad.contract!;
    WalletPayment usdc(int n, BigInt value) => WalletPayment(chain: WalletChain.monad, value: value, to: mayaAddress, tx: txHash(n), asset: WalletAsset.usdcMonad);

    setUp(() {
      chain = FakeChain(WalletChain.monad);
      now = DateTime(2026, 11, 28, 12);
      payments = Payments(now: () => now, rpc: (_) => chain.rpc);
    });

    test('the contract\'s own event to that address for that amount, deep enough: confirmed', () async {
      final c = usdc(1, BigInt.from(25000000));
      chain.putToken(c.tx, contract: contract, to: mayaAddress, value: c.value, block: 100);
      chain.head = 101;
      expect(await payments.check(c), PaymentState.pending);
      now = now.add(const Duration(seconds: 5));
      chain.head = 103;
      expect(await payments.check(c), PaymentState.confirmed);
    });

    test('a call made by a contract wallet still counts: the event is what is read', () async {
      final c = usdc(2, BigInt.from(5000000));
      chain.putToken(c.tx, contract: contract, to: mayaAddress, value: c.value, block: 100);
      chain.txs[c.tx] = (from: myAddress, to: '0x${'9' * 40}', value: BigInt.zero, block: 100, ok: true);
      expect(await payments.check(c), PaymentState.confirmed);
    });

    test('no event, an event to someone else, for less, or from the other USDC: not confirmed', () async {
      final none = usdc(3, BigInt.from(1000000));
      chain.putToken(none.tx, contract: contract, to: mayaAddress, value: none.value, block: 10, event: false);
      expect(await payments.check(none), PaymentState.unmatched);
      final elsewhere = usdc(4, BigInt.from(1000000));
      chain.putToken(elsewhere.tx, contract: contract, to: mayaAddress, value: elsewhere.value, block: 10, eventTo: myAddress);
      expect(await payments.check(elsewhere), PaymentState.unmatched);
      final less = usdc(5, BigInt.from(1000000));
      chain.putToken(less.tx, contract: contract, to: mayaAddress, value: less.value, block: 10, eventValue: BigInt.one);
      expect(await payments.check(less), PaymentState.unmatched);
      final otherToken = usdc(6, BigInt.from(1000000));
      chain.putToken(otherToken.tx, contract: '0x${'7' * 40}', to: mayaAddress, value: otherToken.value, block: 10);
      expect(await payments.check(otherToken), PaymentState.unmatched);
      final failed = usdc(7, BigInt.from(1000000));
      chain.putToken(failed.tx, contract: contract, to: mayaAddress, value: failed.value, block: 10, ok: false);
      expect(await payments.check(failed), PaymentState.failed);
    });
  });

  group('sent', () {
    late FakeWcRelay relay;
    late FakeWallet theirs;
    late FakeChain chain;
    final wallets = <Wallet>[];

    setUp(() {
      relay = FakeWcRelay();
      theirs = FakeWallet(relay);
      chain = FakeChain(WalletChain.monad);
    });
    tearDown(() async {
      for (final w in wallets) {
        await w.shut();
      }
      wallets.clear();
    });

    Future<Wallet> connected() async {
      final w = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial, rpc: (_) => chain.rpc, write: (a, b) async => true);
      wallets.add(w);
      await w.startConnecting();
      theirs.pair(w.connectUri!);
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      return w;
    }

    test('as a call to that network\'s USDC contract, carrying no coin, the wallet working out the gas', () async {
      final w = await connected();
      theirs.onRequest = (chainId, method, params) => txHash(8);
      expect(await w.send(asset: WalletAsset.usdcMonad, to: mayaAddress, value: BigInt.from(25000000), address: '@maya'), txHash(8));
      expect(theirs.requests.last.chain, 'eip155:143');
      expect((theirs.requests.last.params as List).single, {'from': myAddress, 'to': WalletAsset.usdcMonad.contract, 'value': '0x0', 'data': erc20Transfer(mayaAddress, BigInt.from(25000000))});
      await w.send(asset: WalletAsset.usdcEthereum, to: mayaAddress, value: BigInt.from(7), address: '@maya');
      expect(theirs.requests.last.chain, 'eip155:1');
      expect(((theirs.requests.last.params as List).single as Map)['to'], WalletAsset.usdcEthereum.contract);
    });

    test('never to the contract itself', () async {
      final w = await connected();
      await expectLater(
        w.send(asset: WalletAsset.usdcMonad, to: WalletAsset.usdcMonad.contract!, value: BigInt.one, address: '@maya'),
        throwsA(isA<WalletError>().having((e) => e.message, 'message', contains('USDC on Monad contract itself'))),
      );
      expect(theirs.requests, isEmpty);
    });

    test('what the wallet holds of each is read from that token, on that network', () async {
      final w = await connected();
      chain.tokens[WalletAsset.usdcMonad.contract!.toLowerCase()] = {myAddress.toLowerCase(): BigInt.from(42000000)};
      chain.balances[myAddress.toLowerCase()] = parseCoins('3')!;
      expect(await w.balance(WalletChain.monad, asset: WalletAsset.usdcMonad), BigInt.from(42000000));
      expect(await w.balance(WalletChain.monad), parseCoins('3'));
    });

    test('an approval that comes late writes a card for the USDC that was asked for', () async {
      final written = <String>[];
      final w = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial, rpc: (_) => chain.rpc, write: (a, words) async {
        written.add(words);
        return true;
      });
      wallets.add(w);
      await w.startConnecting();
      theirs.pair(w.connectUri!);
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      final sending = w.send(asset: WalletAsset.usdcMonad, to: mayaAddress, value: BigInt.from(3000000), address: '@maya');
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      w.stopWaiting();
      await expectLater(sending, throwsA(isA<WalletError>()));
      theirs.answer(theirs.requests.single.id, txHash(9));
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      final card = WalletPayment.of(written.single)!;
      expect((card.asset, card.value), (WalletAsset.usdcMonad, BigInt.from(3000000)));
    });
  });

  test('an address card says what it receives on each network', () {
    expect(const WalletAddress(address: mayaAddress, chains: [1, 143]).receiveWords, 'ETH and USDC on Ethereum · MON and USDC on Monad');
    expect(const WalletAddress(address: mayaAddress, chains: [143]).receiveWords, 'MON and USDC on Monad');
  });
}
