import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account_crypto.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/vpn/vpn.dart' show vpnWalletWords;
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/eth_tx.dart';
import 'package:ghost_messaging/wallet/own_wallet.dart';
import 'package:ghost_messaging/wallet/rpc.dart';
import 'package:ghost_messaging/wallet/wallet.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/vpn_lease.dart' as relay_lease;

import 'support/wallet_harness.dart';

/// The built-in wallet (lib/wallet/own_wallet.dart, eth_tx.dart): its key from the account's words, its signatures as
/// the VPN's authority checks them, RLP and EIP-1559 transactions against ones Foundry signed, a transfer against a
/// stand-in Monad, and the [Wallet] choosing it or a connected wallet.
///
/// The words are Hardhat's and Anvil's well-known test mnemonic, whose accounts every Ethereum developer has seen:
/// index 0 is 0xf39F…2266 and index 1 0x7099…79C8 (`cast wallet address --mnemonic "test … junk" --mnemonic-index 1`,
/// Foundry 1.10.1). The transactions were made with `cast mktx` (Foundry 1.10.1) and index 1's key.
const _words = 'test test test test test test test test test test test junk';
const _index0 = '0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266';
const _index1 = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8';
const _key1 = '59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d';
const _payee = '0x3535353535353535353535353535353535353535';

/// `cast mktx --private-key KEY1 --nonce 7 --gas-limit 21000 --gas-price 102000000000 --priority-gas-price
/// 2000000000 --chain 143 0x3535…3535 --value 1234567890000000000`.
const _castPlain =
    '0x02f874818f0784773594008517bfac7c0082520894353535353535353535353535353535353535353588112210f4768db40080c080a0ba62711b6446469ac8b155d18fddc1cd90759cff9e206a37da00f3c8f703f506a06b52e959d7d5eab288b6484af3fd7429bf0bf87130c39ab8400ad3ac2fa79ec4';

/// `cast mktx … --nonce 8 --gas-limit 60000 … 0xe91003a0DB71E25B705B2f97fDD03739B4C30ee6 "transfer(address,uint256)"
/// 0x3535…3535 25000000000000000000`: an ERC-20 transfer (the Stardust token's testnet address).
const _castToken =
    '0x02f8b1818f0884773594008517bfac7c0082ea6094e91003a0db71e25b705b2f97fdd03739b4c30ee680b844a9059cbb00000000000000000000000035353535353535353535353535353535353535350000000000000000000000000000000000000000000000015af1d78b58c40000c001a09e4e5405122fd6061160e182b5e7153edefc83c2a6df38e1e62957bc4b8d06dba0253940f86e391a45c7cd9c94285fcc3b556dcac914615c37921db7b16a1e3930';

/// A stand-in Monad: answers what the built-in wallet asks, and keeps what was sent.
class _Monad {
  BigInt nonce = BigInt.from(7);
  BigInt base = BigInt.from(50000000000);
  BigInt tip = BigInt.from(2000000000);
  BigInt held = BigInt.parse('5000000000000000000');
  BigInt tokens = BigInt.zero;
  BigInt estimate = BigInt.from(50000);
  final Set<String> code = {};
  final List<String> asked = [];
  final List<String> sent = [];
  bool refuse = false;

  ChainRpc get rpc => ChainRpc(WalletChain.monad, post: (url, body) async {
        final j = jsonDecode(body) as Map;
        final method = j['method'] as String, params = j['params'] as List;
        asked.add(method);
        Object? result;
        switch (method) {
          case 'eth_getTransactionCount':
            result = hexQuantity(nonce);
          case 'eth_getBlockByNumber':
            result = {'baseFeePerGas': hexQuantity(base)};
          case 'eth_maxPriorityFeePerGas':
            result = hexQuantity(tip);
          case 'eth_getBalance':
            result = hexQuantity(held);
          case 'eth_call':
            result = hexQuantity(tokens);
          case 'eth_getCode':
            result = code.contains((params[0] as String).toLowerCase()) ? '0x6000' : '0x';
          case 'eth_estimateGas':
            result = hexQuantity(estimate);
          case 'eth_getTransactionByHash':
            result = null;
          case 'eth_sendRawTransaction':
            if (refuse) return (status: 200, body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'error': {'code': -32000, 'message': 'nonce too low'}}));
            sent.add(params[0] as String);
            result = txHashOf(hexBytes(params[0] as String));
        }
        return (status: 200, body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': result}));
      });
}

void main() {
  final words = _words.split(' ');

  group('the key', () {
    test('m/44\'/60\'/0\'/0/1 of the account\'s words: the account\'s own key\'s sibling, as any wallet makes it', () async {
      final seed = AccountCrypto.seedOf(words);
      expect(AccountCrypto.addressOf(AccountCrypto.publicOf(AccountCrypto.derive(seed, AccountCrypto.ethPath))), _index0);
      final own = OwnWallet.fromSeed(seed);
      expect(own.address, _index1);
      expect(NetCrypto.hex(AccountCrypto.derive(seed, OwnWallet.path)), _key1);
      expect((await OwnWallet.fromWords(words))!.address, _index1);
      expect(await OwnWallet.fromWords(['not', 'words']), isNull);
    });

    test('forgotten, it signs nothing', () {
      final own = OwnWallet.fromSeed(AccountCrypto.seedOf(words))..forget();
      expect(() => own.signText('hi'), throwsA(isA<WalletError>()));
    });
  });

  group('signing words', () {
    test('personal_sign as cast wallet sign makes it, and recovered by the app and by the relay', () {
      final own = OwnWallet.fromSeed(AccountCrypto.seedOf(words));
      final sig = own.signText('hello uplink');
      // `cast wallet sign --private-key KEY1 "hello uplink"` (Foundry 1.10.1).
      expect(sig, '0x2f096d93197ad01f4da6d132537b954ae950436be25aecf2be1b17fbd2aa828e5c6c4a180f19e306d458e7b68257a9393c7284357fcc7ba2aadc8bcf038cffbd1b');
      expect(AccountCrypto.signer(utf8.encode('hello uplink'), hexBytes(sig)), _index1);
      expect(Secp256k1.signer(utf8.encode('hello uplink'), hexBytes(sig)), _index1.toLowerCase());
    });

    test('the VPN\'s words, checked the way relay/lib/vpn_authority.dart checks them', () {
      final own = OwnWallet.fromSeed(AccountCrypto.seedOf(words));
      final wallet = own.address.toLowerCase();
      final app = vpnWalletWords(wallet: wallet, node: 'nj', device: 'k' * 43 + '=', hubId: 'hub1', nonce: 'n1');
      final relay = relay_lease.vpnWalletWords(wallet: wallet, node: 'nj', device: 'k' * 43 + '=', hubId: 'hub1', nonce: 'n1');
      expect(app, relay);
      final sig = own.signText(app);
      expect(RegExp(r'^0x[0-9a-f]{130}$').hasMatch(sig), isTrue);
      expect(hexBytes(sig)[64], anyOf(27, 28));
      expect(Secp256k1.signer(utf8.encode(relay), hexBytes(sig)), wallet);
      // Never the account's own signature: the account's key is another.
      expect(AccountCrypto.signer(utf8.encode(app), AccountCrypto.sign(AccountCrypto.derive(AccountCrypto.seedOf(words), AccountCrypto.ethPath), utf8.encode(app))), isNot(own.address));
    });
  });

  group('RLP', () {
    // The Ethereum wiki's examples (ethereum.org, Recursive-length prefix).
    test('the spec\'s examples', () {
      String h(List<int> b) => hexOf(b);
      expect(h(rlp(utf8Bytes('dog'))), '0x83646f67');
      expect(h(rlp([utf8Bytes('cat'), utf8Bytes('dog')])), '0xc88363617483646f67');
      expect(h(rlp(utf8Bytes(''))), '0x80');
      expect(h(rlp(const <Object>[])), '0xc0');
      expect(h(rlp(0)), '0x80');
      expect(h(rlp(utf8Bytes('\x00'))), '0x00');
      expect(h(rlp(utf8Bytes('\x0f'))), '0x0f');
      expect(h(rlp(15)), '0x0f');
      expect(h(rlp(1024)), '0x820400');
      expect(h(rlp([const <Object>[], [const <Object>[]], [const <Object>[], [const <Object>[]]]])), '0xc7c0c1c0c3c0c1c0');
      final lorem = rlp(utf8Bytes('Lorem ipsum dolor sit amet, consectetur adipisicing elit'));
      expect(hexOf(lorem.sublist(0, 2)), '0xb838');
      expect(lorem.length, 58);
    });
  });

  group('EIP-1559 transactions, as Foundry signs them', () {
    final key = hexBytes(_key1);
    test('MON to an address', () {
      final tx = Eip1559Tx(chainId: 143, nonce: BigInt.from(7), maxPriorityFeePerGas: BigInt.from(2000000000), maxFeePerGas: BigInt.from(102000000000), gasLimit: BigInt.from(21000), to: _payee, value: BigInt.parse('1234567890000000000'));
      expect(hexOf(tx.signedWith(key)), _castPlain);
      expect(tx.mostFee, BigInt.from(21000) * BigInt.from(102000000000));
    });

    test('an ERC-20 transfer', () {
      final tx = Eip1559Tx(chainId: 143, nonce: BigInt.from(8), maxPriorityFeePerGas: BigInt.from(2000000000), maxFeePerGas: BigInt.from(102000000000), gasLimit: BigInt.from(60000), to: '0xe91003a0DB71E25B705B2f97fDD03739B4C30ee6', value: BigInt.zero, data: hexBytes(erc20Transfer(_payee, BigInt.parse('25000000000000000000'))));
      expect(hexOf(tx.signedWith(key)), _castToken);
    });

    test('approve\'s call data', () {
      expect(erc20Approve(_payee, BigInt.one), '0x095ea7b3${'0' * 24}${'35' * 20}${'0' * 63}1');
    });
  });

  group('sending', () {
    test('MON to a person: nonce, fees and 21,000 gas from Monad, signed, sent, and its hash', () async {
      final m = _Monad();
      final own = OwnWallet.fromSeed(AccountCrypto.seedOf(words));
      final q = await own.quote(m.rpc, WalletAsset.mon, to: _payee, value: BigInt.parse('1234567890000000000'));
      expect(q.tx.nonce, BigInt.from(7));
      expect(q.tx.gasLimit, BigInt.from(21000));
      expect(q.tx.maxFeePerGas, BigInt.from(102000000000));
      expect(q.tx.maxPriorityFeePerGas, BigInt.from(2000000000));
      expect(q.fee, BigInt.from(21000) * BigInt.from(52000000000));
      expect(q.mostFee, BigInt.from(21000) * BigInt.from(102000000000));
      final hash = await own.send(m.rpc, q);
      expect(m.sent, [_castPlain]);
      expect(hash, txHashOf(hexBytes(_castPlain)));
    });

    test('too little MON for the amount and the fee: nothing is signed', () async {
      final m = _Monad()..held = BigInt.from(1000);
      final own = OwnWallet.fromSeed(AccountCrypto.seedOf(words));
      await expectLater(own.quote(m.rpc, WalletAsset.mon, to: _payee, value: BigInt.one), throwsA(isA<WalletError>().having((e) => e.message, 'message', contains('not enough'))));
      expect(m.sent, isEmpty);
    });

    test('to a contract: the gas is asked, with a tenth more', () async {
      final m = _Monad()..code.add(_payee);
      final own = OwnWallet.fromSeed(AccountCrypto.seedOf(words));
      final q = await own.quote(m.rpc, WalletAsset.mon, to: _payee, value: BigInt.one);
      expect(q.tx.gasLimit, BigInt.from(55000));
      expect(m.asked, contains('eth_estimateGas'));
    });

    test('refused by Monad and not there by its hash: said, and not unsure', () async {
      final m = _Monad()..refuse = true;
      final own = OwnWallet.fromSeed(AccountCrypto.seedOf(words));
      final q = await own.quote(m.rpc, WalletAsset.mon, to: _payee, value: BigInt.one);
      await expectLater(own.send(m.rpc, q), throwsA(isA<WalletError>().having((e) => e.unsure, 'unsure', isFalse)));
    });
  });

  group('the Wallet', () {
    late FakeWcRelay relay;
    late _Monad monad;
    final made = <Wallet>[];
    setUp(() {
      relay = FakeWcRelay();
      monad = _Monad();
    });
    tearDown(() async {
      for (final w in made) {
        await w.shut();
      }
      made.clear();
    });

    Wallet make({List<String>? kept}) {
      final w = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial, open: (_) async => true, rpc: (c) => c == OwnChain.chain ? monad.rpc : FakeChain(c).rpc, write: (_, _) async => true, words: () async => kept);
      made.add(w);
      return w;
    }

    test('Stardust\'s chain, set in one place: Monad\'s testnet for now, with the token deployed there', () {
      expect(OwnChain.chain, WalletChain.monadTestnet);
      expect(OwnChain.chain.id, 10143);
      expect(OwnChain.chain.rpc, ['https://testnet-rpc.monad.xyz']);
      expect(WalletAsset.stardust!.contract, '0x8df96Ad3F991B50A23D94b5ab51ed87a266b5adB');
      expect(WalletAsset.stardust!.chain, OwnChain.chain);
      expect(WalletAsset.builtIn, [WalletAsset.monTestnet, WalletAsset.stardust]);
      // Not asked of a connected wallet, but a card naming it is read.
      expect(WalletChain.all, isNot(contains(WalletChain.monadTestnet)));
      expect(WalletChain.of(10143), WalletChain.monadTestnet);
      expect(WalletAsset.ofId(WalletAsset.stardust!.id), WalletAsset.stardust);
    });

    test('with the account\'s words and no wallet connected: the built-in wallet, on its chain alone, MON and Stardust', () async {
      final w = make(kept: words);
      await w.load();
      expect(w.usingOwn, isTrue);
      expect(w.ready, isTrue);
      expect(w.chains, [OwnChain.chain]);
      expect(w.addressOn(OwnChain.chain), _index1);
      expect(w.addressOn(WalletChain.ethereum), isNull);
      expect(w.addressOn(WalletChain.solana), isNull);
      expect(w.assetsOn(OwnChain.chain), WalletAsset.builtIn);
      expect(w.assetsOn(OwnChain.chain), isNot(contains(WalletAsset.usdcMonad)));
      expect(w.shareable!.chains, [OwnChain.chain.id]);
      expect(await w.balance(OwnChain.chain), monad.held);
      final sig = await w.signMessage('hello uplink');
      expect((sig.chain, sig.address), (OwnChain.chain, _index1));
      expect(Secp256k1.signer(utf8.encode('hello uplink'), hexBytes(sig.signature)), _index1.toLowerCase());
      await expectLater(w.signMessage('x', solana: true), throwsA(isA<WalletError>()));
    });

    test('no words (a browser, or no account): none, as before', () async {
      final w = make();
      await w.load();
      expect((w.own, w.usingOwn, w.ready, w.chains.length), (null, false, false, 0));
      await expectLater(w.signMessage('x'), throwsA(isA<WalletError>()));
    });

    test('a send goes only once approved, and the approval is shown to whom, how much and the fee', () async {
      final w = make(kept: words);
      await w.load();
      final mon = WalletAsset.builtIn.first;
      await expectLater(w.send(asset: mon, to: _payee, value: BigInt.one, address: '@maya'), throwsA(isA<WalletError>()));
      OwnSendQuote? shown;
      await expectLater(
          w.send(asset: mon, to: _payee, value: BigInt.one, address: '@maya', approve: (q) async {
            shown = q;
            return false;
          }),
          throwsA(isA<WalletError>().having((e) => e.message, 'message', contains('Nothing was sent'))));
      expect((shown!.to, shown!.value, shown!.fee > BigInt.zero), (_payee, BigInt.one, true));
      expect(monad.sent, isEmpty);
      final hash = await w.send(asset: mon, to: _payee, value: BigInt.one, address: '@maya', approve: (_) async => true);
      expect(monad.sent, hasLength(1));
      expect(hash, txHashOf(hexBytes(monad.sent.single)));
      expect(monad.sent.single, startsWith('0x02f8${''}'), reason: 'type 2');
      // Stardust: a call to its token, transfer(to, amount), carrying no MON.
      monad.tokens = BigInt.from(10);
      await w.send(asset: WalletAsset.stardust, to: _payee, value: BigInt.from(3), address: '@maya', approve: (_) async => true);
      expect(monad.sent.last, contains(erc20Transfer(_payee, BigInt.from(3)).substring(2)));
      expect(monad.sent.last, contains(WalletAsset.stardust!.contract!.substring(2).toLowerCase()));
      await expectLater(w.send(asset: WalletAsset.stardust, to: _payee, value: BigInt.from(30), address: '@maya', approve: (_) async => true), throwsA(isA<WalletError>()));
      // USDC is not the built-in wallet's.
      await expectLater(w.send(asset: WalletAsset.usdcMonad, to: _payee, value: BigInt.one, address: '@maya', approve: (_) async => true), throwsA(isA<WalletError>()));
    });

    test('a connected wallet takes over, and the person can switch back to the built-in one', () async {
      final w = make(kept: words);
      final theirs = FakeWallet(relay);
      await w.startConnecting();
      theirs.pair(w.connectUri!);
      for (var i = 0; i < 50 && w.session == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(w.session, isNotNull);
      expect(w.usingOwn, isFalse);
      expect(w.addressOn(OwnChain.chain), isNot(_index1));
      await w.useOwn(true);
      expect(w.usingOwn, isTrue);
      expect(w.addressOn(OwnChain.chain), _index1);
      await w.useOwn(false);
      expect(w.usingOwn, isFalse);
    });

    test('the account signed out of: the key is zeroed and the wallet gone', () async {
      List<String>? kept = words;
      final w = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial, rpc: (c) => monad.rpc, write: (_, _) async => true, words: () async => kept);
      made.add(w);
      await w.load();
      final own = w.own!;
      kept = null;
      await w.refreshOwn();
      expect(w.own, isNull);
      expect(() => own.signText('x'), throwsA(isA<WalletError>()));
    });
  });
}

Uint8List utf8Bytes(String s) => utf8.encode(s);
