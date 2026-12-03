import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/pay_card.dart';
import 'package:ghost_messaging/wallet/payments.dart';
import 'package:ghost_messaging/wallet/solana.dart';
import 'package:ghost_messaging/wallet/wallet.dart';
import 'package:ghost_messaging/wallet/wc/wc_client.dart';

import 'support/wallet_harness.dart';

/// SOL and USDC on Solana (Matt, 2026-12-03: "Solana (SOL + USDC)"): a Solana address beside the Ethereum one on an
/// address card, transfers made here and signed by the wallet, and cards checked by what the transfer left.
void main() {
  group('the chain', () {
    test('Solana is offered last, with SOL (9 places) and Circle\'s USDC by its mint', () {
      expect(WalletChain.all.last, WalletChain.solana);
      expect(WalletChain.solana.caip, 'solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp');
      expect(WalletChain.ofCaip('solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp'), WalletChain.solana);
      expect(WalletChain.ofCaip('solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1'), isNull, reason: 'devnet is not sent on');
      expect(WalletAsset.on(WalletChain.solana), [WalletAsset.sol, WalletAsset.usdcSolana]);
      expect(WalletAsset.sol.places, 9);
      expect(WalletAsset.usdcSolana.label, 'USDC on Solana');
      expect(WalletAsset.token(101, 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v'), WalletAsset.usdcSolana);
      expect(WalletAsset.token(101, 'epjfwdd5aufqssqem2qn1xzybapc8g4wegGkZwyTDt1v'), isNull, reason: 'base58\'s capitals are part of it');
      expect(WalletChain.solana.tidyAddress(myAddress), isNull);
      expect(WalletChain.ethereum.tidyAddress(mySol), isNull);
      expect(shortAddress(mySol), 'Dz9e…B9jq');
    });
  });

  group('cards', () {
    test('an address card with both: each address on its own chains, read back the same', () {
      const card = WalletAddress(address: myAddress, solana: mySol, chains: [1, 8453, 101]);
      expect(card.words.split('\n').first, 'My wallet address is $myAddress, and $mySol on Solana.');
      expect(WalletAddress.of(card.words), card);
      expect(card.addressOn(WalletChain.solana), mySol);
      expect(card.addressOn(WalletChain.base), myAddress);
      expect(card.addressOn(WalletChain.monad), isNull);
      expect(card.receiveWords, 'ETH and USDC on Ethereum · ETH and USDC on Base · SOL and USDC on Solana');
    });

    test('a Solana-only card, and the cards older builds write, still read', () {
      final sol = WalletAddress.on(WalletChain.solana, mayaSol);
      expect(sol.words.split('\n').first, 'My Solana address is $mayaSol.');
      expect(WalletAddress.of(sol.words), sol);
      const old = WalletAddress(address: mayaAddress, chains: [1, 143]);
      expect(old.words, 'My wallet address is $mayaAddress.\nWallet address: {"a":"$mayaAddress","c":[1,143]}', reason: 'unchanged, so builds without Solana read it');
    });

    test('a card naming Solana without a Solana address, or the other way round, is words', () {
      expect(WalletAddress.of('My wallet address is $mayaAddress.\nWallet address: {"a":"$mayaAddress","c":[1,101]}'), isNull);
      expect(WalletAddress.of('My Solana address is $mayaSol.\nWallet address: {"c":[1],"s":"$mayaSol"}'), isNull);
      expect(WalletAddress.of('My Solana address is $mayaAddress.\nWallet address: {"c":[101],"s":"$mayaAddress"}'), isNull);
      expect(WalletAddress.of('My Solana address is ${SolAddress.system}.\nWallet address: {"c":[101],"s":"${SolAddress.system}"}'), isNull);
    });

    test('a payment and a request on Solana carry base58 and read back', () {
      final paid = WalletPayment(chain: WalletChain.solana, value: BigInt.from(2500000), to: mayaSol, tx: sig(3), asset: WalletAsset.usdcSolana, note: 'Lunch');
      expect(paid.words.split('\n').first, 'I sent you 2.5 USDC on Solana.');
      final back = WalletPayment.of(paid.words)!;
      expect((back.to, back.tx, back.asset), (mayaSol, sig(3), WalletAsset.usdcSolana));
      expect(WalletPayment.of(paid.words.replaceFirst(sig(3), txHash(3))), isNull, reason: 'an Ethereum hash is no Solana signature');
      final ask = WalletRequest(asset: WalletAsset.sol, value: parseCoins('0.5', places: 9)!, to: mySol, id: 'a' * 16);
      expect(ask.label, '0.5 SOL on Solana');
      expect(WalletRequest.of(ask.words)!.to, mySol);
    });
  });

  group('checked', () {
    late FakeSolana chain;
    late Payments payments;
    late DateTime now;
    setUp(() {
      chain = FakeSolana();
      now = DateTime(2026, 12, 3, 12);
      payments = Payments(now: () => now, rpc: (_) => chain.rpc);
    });

    test('SOL that reached the address, finalized: confirmed; only confirmed: on its way', () async {
      final c = WalletPayment(chain: WalletChain.solana, value: BigInt.from(1000000), to: mayaSol, tx: sig(1));
      chain.put(c.tx, to: mayaSol, lamportsTo: c.value);
      expect(await payments.check(c), PaymentState.pending);
      chain.finalized.add(c.tx);
      now = now.add(const Duration(seconds: 5));
      expect(await payments.check(c), PaymentState.confirmed);
    });

    test('USDC is known by the owner\'s tokens of that mint, whatever account holds them', () async {
      final c = WalletPayment(chain: WalletChain.solana, value: BigInt.from(2500000), to: mayaSol, tx: sig(2), asset: WalletAsset.usdcSolana);
      chain.put(c.tx, owner: mayaSol, mint: WalletAsset.usdcSolana.contract, tokens: c.value);
      chain.finalized.add(c.tx);
      expect(await payments.check(c), PaymentState.confirmed);
    });

    test('to someone else, for less, another token, or failed: not confirmed', () async {
      final other = WalletPayment(chain: WalletChain.solana, value: BigInt.from(1000), to: mayaSol, tx: sig(3));
      chain.put(other.tx, to: mySol, lamportsTo: other.value);
      expect(await payments.check(other), PaymentState.unmatched);
      final less = WalletPayment(chain: WalletChain.solana, value: BigInt.from(2500000), to: mayaSol, tx: sig(4), asset: WalletAsset.usdcSolana);
      chain.put(less.tx, owner: mayaSol, mint: WalletAsset.usdcSolana.contract, tokens: BigInt.one);
      expect(await payments.check(less), PaymentState.unmatched);
      final token = WalletPayment(chain: WalletChain.solana, value: BigInt.from(5), to: mayaSol, tx: sig(5), asset: WalletAsset.usdcSolana);
      chain.put(token.tx, owner: mayaSol, mint: 'So11111111111111111111111111111111111111112', tokens: token.value);
      expect(await payments.check(token), PaymentState.unmatched);
      final failed = WalletPayment(chain: WalletChain.solana, value: BigInt.from(5), to: mayaSol, tx: sig(6));
      chain.put(failed.tx, to: mayaSol, lamportsTo: failed.value, ok: false);
      expect(await payments.check(failed), PaymentState.failed);
    });
  });

  group('sent', () {
    late FakeWcRelay relay;
    late FakeWallet theirs;
    late FakeSolana chain;
    final wallets = <Wallet>[];

    setUp(() {
      relay = FakeWcRelay();
      theirs = FakeWallet(relay, accounts: ['eip155:1:$myAddress', 'solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp:$mySol']);
      chain = FakeSolana();
    });
    tearDown(() async {
      for (final w in wallets) {
        await w.shut();
      }
      wallets.clear();
    });

    Future<Wallet> connected() async {
      final w = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial, rpc: (c) => c.isSolana ? chain.rpc : FakeChain(c).rpc, write: (a, b) async => true);
      wallets.add(w);
      await w.startConnecting();
      theirs.pair(w.connectUri!);
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      return w;
    }

    test('the wallet is asked for a Solana account beside Ethereum\'s, and shares both on one card', () async {
      final w = await connected();
      final ns = ((theirs.proposal!['params'] as Map)['optionalNamespaces'] as Map);
      expect((ns['solana'] as Map)['chains'], ['solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp']);
      expect((ns['solana'] as Map)['methods'], contains('solana_signAndSendTransaction'));
      expect((ns['eip155'] as Map)['chains'], isNot(contains(startsWith('solana'))));
      expect(w.chains, [WalletChain.ethereum, WalletChain.solana]);
      expect(w.addressOn(WalletChain.solana), mySol);
      expect(w.shareable, const WalletAddress(address: myAddress, solana: mySol, chains: [1, 101]));
      expect(WcSession.accountsOf({'solana': {'accounts': ['solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp:$mySol', 'solana:x:$mySol']}}), ['solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp:$mySol']);
    });

    test('SOL: a transfer made on a recent block, signed and sent by the wallet', () async {
      final w = await connected();
      theirs.onRequest = (c, method, params) => {'signature': sig(8)};
      expect(await w.send(asset: WalletAsset.sol, to: mayaSol, value: BigInt.from(1000000), address: '@maya'), sig(8));
      final r = theirs.requests.single;
      expect((r.chain, r.method), ('solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp', 'solana_signAndSendTransaction'));
      final tx = base64Decode((r.params as Map)['transaction'] as String);
      final message = tx.sublist(65);
      expect(tx.sublist(0, 65), List.filled(65, 0)..[0] = 1, reason: 'one empty signature for the wallet to fill');
      expect(message, solMessage(payer: mySol, blockhash: blockhash, instructions: solTransfer(from: mySol, to: mayaSol, lamports: BigInt.from(1000000))));
    });

    test('USDC: into their token account, made first where missing, checked against the mint\'s places', () async {
      final w = await connected();
      theirs.onRequest = (c, method, params) => {'signature': sig(8)};
      await w.send(asset: WalletAsset.usdcSolana, to: mayaSol, value: BigInt.from(2500000), address: '@maya');
      final message = base64Decode((theirs.requests.single.params as Map)['transaction'] as String).sublist(65);
      expect(message, solMessage(payer: mySol, blockhash: blockhash, instructions: solTokenTransfer(from: mySol, to: mayaSol, mint: WalletAsset.usdcSolana.contract!, decimals: 6, amount: BigInt.from(2500000))));
    });

    test('a wallet that only signs gives the transfer back, and it is sent from here', () async {
      final w = await connected();
      theirs.onRequest = (c, method, params) => method == 'solana_signAndSendTransaction' ? const FakeWalletRefusal(-32601, 'Method not found') : {'signature': sig(7), 'transaction': (params as Map)['transaction']};
      expect(await w.send(asset: WalletAsset.sol, to: mayaSol, value: BigInt.one, address: '@maya'), sig(7));
      expect(theirs.requests.map((r) => r.method), ['solana_signAndSendTransaction', 'solana_signTransaction']);
      expect(chain.sent, hasLength(1));
    });

    test('never to an Ethereum address, the system program, or itself; balances read from Solana', () async {
      final w = await connected();
      for (final to in [mayaAddress, SolAddress.system, mySol]) {
        await expectLater(w.send(asset: WalletAsset.sol, to: to, value: BigInt.one, address: '@maya'), throwsA(isA<WalletError>()));
      }
      expect(theirs.requests, isEmpty);
      chain.lamports[mySol] = 1500000000;
      chain.tokenAccounts[SolAddress.associatedTokenAddress(mySol, WalletAsset.usdcSolana.contract!)] = '42000000';
      expect(await w.balance(WalletChain.solana), BigInt.from(1500000000));
      expect(await w.balance(WalletChain.solana, asset: WalletAsset.usdcSolana), BigInt.from(42000000));
    });
  });
}
