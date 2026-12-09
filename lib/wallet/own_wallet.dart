/// The built-in wallet: one made from the person's Uplink account, so nobody needs a wallet app of their own (Matt,
/// 2026-12-08: "we need a way to generate a wallet from our account so we don't have to use an external account"; the
/// key "From the account"; "Only stardust and monad so we can fund transactions skip ETH and USDC if we don't need
/// them").
///
/// **The key.** BIP-32 from the account's seed down m/44'/60'/0'/0/1 ([path]): the account's own key is index 0
/// (AccountCrypto.ethPath), so this is its sibling, and a signature by either can never stand for the other's. The
/// same words make the same wallet on every device signed in to the account, and in any wallet app the words are typed
/// into, as its second account. The key is written nowhere: it is made from the words the device already keeps
/// (lib/account/account.dart) when the wallet is loaded, held in memory while the app runs, and zeroed when the
/// account goes ([forget]). A browser keeps no words, and has no built-in wallet.
///
/// **Monad only.** MON, which pays each transfer's fee, and Stardust once it is on Monad's main network
/// (WalletAsset.stardust). A transfer is an EIP-1559 transaction made and signed here (lib/wallet/eth_tx.dart) and
/// sent through the relay's chain pass (lib/wallet/rpc.dart), only once the person approved the sheet that says to
/// whom, how much and the fee ([OwnSendQuote]; lib/ui/wallet/own_approve.dart).
library;

import 'dart:convert';
import 'dart:typed_data';

import '../account/account_crypto.dart';
import '../aside.dart';
import 'chains.dart';
import 'eth_tx.dart';
import 'rpc.dart';
import 'wallet.dart' show WalletError;

/// A transfer the built-in wallet has worked out and not yet sent: what the approval sheet shows, and what is signed
/// once it is approved.
class OwnSendQuote {
  const OwnSendQuote({required this.asset, required this.to, required this.value, required this.tx, required this.fee, required this.held, this.call});
  final WalletAsset asset;

  /// The person's address it goes to (for a token, not the contract the transaction calls).
  final String to;
  final BigInt value;
  final Eip1559Tx tx;

  /// The fee at today's price: every unit of gas allowed (Monad charges the limit) at the base fee and the tip.
  final BigInt fee;

  /// The most the fee can be ([Eip1559Tx.mostFee]), what the chain checks the wallet's MON against.
  BigInt get mostFee => tx.mostFee;

  /// The MON the wallet held when it was worked out.
  final BigInt held;

  /// What a contract call does, where it is one other than a transfer ([OwnWallet.quoteCall]): 'withdraw' (a Stardust
  /// voucher claimed) or 'deposit' (Stardust sent into the app). Null for a transfer.
  final String? call;
}

class OwnWallet {
  OwnWallet._(this._key) : address = AccountCrypto.addressOf(AccountCrypto.publicOf(_key));

  /// m/44'/60'/0'/0/1: the account's own key's sibling.
  static const path = [0x8000002C, 0x8000003C, 0x80000000, 0, 1];

  final Uint8List _key;

  /// The wallet's address, EIP-55 capitals.
  final String address;

  bool _gone = false;

  /// The wallet [seed] (BIP-39's, 64 bytes) makes.
  static OwnWallet fromSeed(List<int> seed) => OwnWallet._(AccountCrypto.derive(seed, path));

  /// The wallet [words] make, worked out aside (BIP-39's 2048 rounds and BIP-32's steps); null where they are not
  /// recovery words.
  static Future<OwnWallet?> fromWords(List<String> words) async {
    if (!AccountCrypto.validWords(words)) return null;
    final w = List<String>.of(words);
    final key = await runAside(() => AccountCrypto.derive(AccountCrypto.seedOf(w), path));
    return OwnWallet._(key);
  }

  /// Zeroes the key: nothing more can be signed with it.
  void forget() {
    _key.fillRange(0, _key.length, 0);
    _gone = true;
  }

  Uint8List get _live {
    if (_gone) throw const WalletError('Your Uplink wallet was signed out of. Nothing was signed.');
    return _key;
  }

  /// [text] signed as `personal_sign` signs it (EIP-191): "0x" and 65 bytes, r s v with v 27 or 28, as a wallet app
  /// gives it back.
  String signText(String text) => hexOf(AccountCrypto.sign(_live, utf8.encode(text)));

  /// An EIP-712 [digest] signed as it is, with no personal-sign prefix: "0x" and 65 bytes, r, the low s, v 27 or 28.
  /// Only for a Stardust v2 Spend or Transfer the app has checked first (lib/stardust/stardust_typed.dart).
  String signDigestHex(List<int> digest) {
    if (digest.length != 32) throw ArgumentError.value(digest.length, 'digest', 'not 32 bytes');
    return hexOf(AccountCrypto.signHash(_live, digest));
  }

  /// A 32-byte [digest] already made (an EIP-712 one: a paid circle's post receipt, lib/circles/paid_circle.dart)
  /// signed as it is: r, the low s, v of 27 or 28. Signs only what this app hashed itself; never a digest from outside.
  Uint8List signDigest(Uint8List digest) => AccountCrypto.signHash(_live, digest);

  /// Works out sending [value] of [asset] to [to] on Monad: the nonce, the fee, the gas, and whether the wallet holds
  /// enough. Throws a [WalletError] where it can't go, an [RpcError] where Monad couldn't be asked.
  Future<OwnSendQuote> quote(ChainRpc rpc, WalletAsset asset, {required String to, required BigInt value}) async {
    final chain = asset.chain;
    final token = asset.contract;
    final data = token == null ? const <int>[] : hexBytes(erc20Transfer(to, value));
    final callTo = token ?? to;
    final txValue = token == null ? value : BigInt.zero;
    final results = await Future.wait([rpc.nonce(address), rpc.baseFee(), rpc.priorityFee(), rpc.balance(address)]);
    final nonce = results[0], base = results[1], tip = results[2], held = results[3];
    BigInt gas;
    if (token == null && !await rpc.hasCode(to)) {
      gas = BigInt.from(WalletChain.plainGas);
    } else {
      final guess = await rpc.estimateGas({'from': address, 'to': callTo, 'value': hexQuantity(txValue), 'data': hexOf(data)});
      // A tenth more than the guess, since state can move before it lands; on Monad the limit is what is paid.
      gas = guess + guess ~/ BigInt.from(10);
    }
    final tx = Eip1559Tx(chainId: chain.id, nonce: nonce, maxPriorityFeePerGas: tip, maxFeePerGas: base * BigInt.two + tip, gasLimit: gas, to: callTo, value: txValue, data: data);
    final mon = WalletAsset.nativeOf(chain);
    if (held < txValue + tx.mostFee) {
      throw WalletError(token == null
          ? 'Your Uplink wallet holds ${coinsAbout(held)} ${mon.symbol}: not enough for ${coinsWords(value)} ${mon.symbol} and the network\'s fee. Nothing was sent.'
          : 'Your Uplink wallet needs a little ${mon.symbol} for the network\'s fee (up to ${coinsAbout(tx.mostFee, most: 6)}). Nothing was sent.');
    }
    if (token != null && await rpc.tokenBalance(token, address) < value) {
      throw WalletError('Your Uplink wallet doesn\'t hold ${asset.amount(value)}. Nothing was sent.');
    }
    return OwnSendQuote(asset: asset, to: to, value: value, tx: tx, fee: gas * (base + tip), held: held);
  }

  /// Works out calling [contract] with [data] on [OwnChain]'s chain, for a [call] that moves [value] of [asset] to
  /// [to] (what the approval sheet shows): a Stardust voucher claimed on the bridge, or Stardust sent into the app.
  /// Throws a [WalletError] where the wallet hasn't the MON for the fee, or the call would fail.
  Future<OwnSendQuote> quoteCall(ChainRpc rpc, WalletAsset asset, {required String contract, required String data, required String to, required BigInt value, required String call}) async {
    final chain = asset.chain;
    final bytes = hexBytes(data);
    final results = await Future.wait([rpc.nonce(address), rpc.baseFee(), rpc.priorityFee(), rpc.balance(address)]);
    final nonce = results[0], base = results[1], tip = results[2], held = results[3];
    BigInt guess;
    try {
      guess = await rpc.estimateGas({'from': address, 'to': contract, 'value': '0x0', 'data': data});
    } on RpcError catch (e) {
      // The chain ran it and it reverted: a voucher claimed already or past its time, or not the tokens for it.
      throw WalletError('${chain.name} wouldn\'t take it (${e.message}). Nothing was sent.');
    }
    final gas = guess + guess ~/ BigInt.from(10);
    final tx = Eip1559Tx(chainId: chain.id, nonce: nonce, maxPriorityFeePerGas: tip, maxFeePerGas: base * BigInt.two + tip, gasLimit: gas, to: contract, value: BigInt.zero, data: bytes);
    final mon = WalletAsset.nativeOf(chain);
    if (held < tx.mostFee) {
      throw WalletError('Your Uplink wallet needs a little ${mon.symbol} for the network\'s fee (up to ${coinsAbout(tx.mostFee, most: 6)}). Nothing was sent.');
    }
    return OwnSendQuote(asset: asset, to: to, value: value, tx: tx, fee: gas * (base + tip), held: held, call: call);
  }

  /// Signs [q] and sends it: the transfer's hash. Throws a [WalletError], `unsure` where it isn't known whether it
  /// went.
  Future<String> send(ChainRpc rpc, OwnSendQuote q) async {
    final raw = q.tx.signedWith(_live);
    final hash = txHashOf(raw);
    try {
      final said = await rpc.sendRaw(hexOf(raw));
      return said == hash ? hash : said;
    } on RpcError catch (e) {
      // Refused, or the answer was lost: whether Monad has it is asked by its hash.
      try {
        if (await rpc.transaction(hash) != null) return hash;
      } catch (_) {
        throw WalletError('${rpc.chain.name} didn\'t answer (${e.message}). Look up $hash on ${rpc.chain.explorerName} before sending again.', unsure: true);
      }
      throw WalletError('${rpc.chain.name} didn\'t take the transfer (${e.message}). Nothing was sent.');
    }
  }
}
