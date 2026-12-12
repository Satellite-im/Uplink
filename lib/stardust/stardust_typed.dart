/// What a holder of Stardust v2 signs to spend or send it (contracts/stardust/src/StardustV2.sol; Matt, 2026-12-09: "yes
/// make it the only ledger", gas "Relay pays"): EIP-712 typed data under the token's own domain, `("Stardust", "2",
/// chainId, token)`, signed by the built-in wallet's key and handed to the relay, which alone submits it.
///
/// - `Spend(address from,uint256 amount,bytes32 what,uint256 nonce,uint64 deadline)`: burns `amount` from `from` for
///   `what`, the Keccak-256 of the item's id (a shop piece, VPN data, a send kept for someone with no wallet yet).
/// - `Transfer(address from,address to,uint256 amount,uint256 nonce,uint64 deadline)`: moves it to a friend's wallet.
///
/// The relay asks the app to sign one (`POST /stardust/spend`'s `typed`); nothing it says is signed before
/// [StardustTyped.problemFor] holds: from this device's own wallet, for the token and chain the app knows, for exactly
/// the amount shown, not past its time. The signature is 65 bytes, r‖s‖v with v 27 or 28 and s low, over the digest
/// itself (no personal-sign prefix): test/stardust_typed_test.dart holds it to the vectors the contracts' and the
/// relay's tests share.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../net/crypto.dart';
import '../wallet/chains.dart';
import 'stardust_chain.dart';
import 'stardust_voucher.dart' show Eip712;

/// The token's EIP-712 domain and its two types.
abstract final class StardustTypes {
  /// The domain's name and version, as StardustV2's constructor gives them.
  static const domainName = 'Stardust', domainVersion = '2';

  static const spend = 'Spend(address from,uint256 amount,bytes32 what,uint256 nonce,uint64 deadline)';
  static const transfer = 'Transfer(address from,address to,uint256 amount,uint256 nonce,uint64 deadline)';

  static final Uint8List spendHash = Eip712.typeHash(spend), transferHash = Eip712.typeHash(transfer);

  /// The token's domain separator on [chainId] at [token].
  static Uint8List domain({required int chainId, required String token}) =>
      Eip712.domainSeparator(name: domainName, version: domainVersion, chainId: chainId, verifyingContract: EthAddress.tidy(token) ?? token);

  /// A `what`: the Keccak-256 of [id]'s UTF-8 (`"shop:frame-galaxy"`, `"send:<id>"`).
  static Uint8List what(String id) => keccak256(utf8.encode(id));
}

/// One Spend or Transfer the relay asked to be signed, read from its `typed`:
///
/// ```
/// {"domain":{"name":"Stardust","version":"2","chainId":10143,"verifyingContract":"0x…"}, "primaryType":"Spend",
///  "message":{"from":"0x…","amount":"<units>","what":"0x…","nonce":"<decimal>","deadline":<s>}}
/// ```
@immutable
class StardustTyped {
  const StardustTyped({
    required this.name,
    required this.version,
    required this.chainId,
    required this.token,
    required this.transfer,
    required this.from,
    this.to,
    required this.amount,
    this.what,
    required this.nonce,
    required this.deadline,
  });

  /// The domain as given: [name] and [version] should be the token's ([StardustTypes]).
  final String name, version;
  final int chainId;

  /// The domain's verifying contract, checksummed.
  final String token;

  /// A Transfer (to [to]); a Spend (of [what]) otherwise.
  final bool transfer;

  /// Checksummed.
  final String from;
  final String? to;

  /// In the token's units.
  final BigInt amount;
  final Uint8List? what;
  final BigInt nonce;

  /// Seconds since 1970 (UTC).
  final int deadline;

  /// [j], where it is a Spend or a Transfer whose every field is what the contract takes; null otherwise.
  static StardustTyped? fromJson(Object? j) {
    if (j is! Map) return null;
    final d = j['domain'], m = j['message'], type = j['primaryType'];
    if (d is! Map || m is! Map || (type != 'Spend' && type != 'Transfer')) return null;
    final name = d['name'], version = d['version'], chainId = d['chainId'], token = _address(d['verifyingContract']);
    if (name is! String || version is! String || chainId is! int || chainId <= 0 || token == null) return null;
    final from = _address(m['from']), amount = _uint(m['amount']), nonce = _uint(m['nonce']), deadline = m['deadline'];
    if (from == null || amount == null || nonce == null || deadline is! int || deadline < 0) return null;
    final transfer = type == 'Transfer';
    String? to;
    Uint8List? what;
    if (transfer) {
      to = _address(m['to']);
      if (to == null) return null;
    } else {
      final w = m['what'];
      if (w is! String || !RegExp(r'^0x[0-9a-fA-F]{64}$').hasMatch(w)) return null;
      what = NetCrypto.unhex(w.substring(2).toLowerCase());
    }
    return StardustTyped(name: name, version: version, chainId: chainId, token: token, transfer: transfer, from: from, to: to, amount: amount, what: what, nonce: nonce, deadline: deadline);
  }

  static String? _address(Object? s) => s is String ? EthAddress.tidy(s) : null;

  static BigInt? _uint(Object? s) {
    final text = s is int ? '$s' : s;
    if (text is! String || !RegExp(r'^[0-9]{1,78}$').hasMatch(text)) return null;
    final v = BigInt.parse(text);
    return v.bitLength > 256 ? null : v;
  }

  Uint8List get domainSeparator => Eip712.domainSeparator(name: name, version: version, chainId: chainId, verifyingContract: token);

  Uint8List get structHash => transfer
      ? Eip712.hashStruct(StardustTypes.transferHash, [Eip712.address(from), Eip712.address(to!), Eip712.uint(amount), Eip712.uint(nonce), Eip712.uint(BigInt.from(deadline))])
      : Eip712.hashStruct(StardustTypes.spendHash, [Eip712.address(from), Eip712.uint(amount), Eip712.bytes32(what!), Eip712.uint(nonce), Eip712.uint(BigInt.from(deadline))]);

  /// What the wallet signs, and what `StardustV2.spendDigest`/`transferDigest` return.
  Uint8List get digest => Eip712.digest(domainSeparator, structHash);

  /// What would make signing it a mistake, checked before the key is used: null where nothing does, else a code.
  ///
  /// - `domain`: not the token's domain, or another chain or token than [chain] and [token], the ones the app knows.
  /// - `from`: from another address than [wallet], this device's own.
  /// - `amount`: not [n] whole Stardust, the amount the person was shown.
  /// - `what`: a Spend whose `what` is not the hash of [what], what the relay calls the thing asked for (`shop:<item>`,
  ///   `vpn:<id>`, or `send:<id>` for a send kept for someone with no wallet).
  /// - `to`: a send to another wallet than [to], the one the friend signed as theirs (lib/friends/wallet_word.dart), or
  ///   to none though they have one; not looked at where they signed none.
  /// - `kind`: a Transfer asked where only a Spend can be ([send] false).
  /// - `expired`: past its deadline at [now].
  String? problemFor({required String wallet, required int chain, required String token, required int n, required String what, bool send = false, String? to, required DateTime now}) {
    if (name != StardustTypes.domainName || version != StardustTypes.domainVersion || chainId != chain || !EthAddress.same(this.token, token)) return 'domain';
    if (!EthAddress.same(from, wallet)) return 'from';
    if (n <= 0 || amount != StardustUnits.of(n)) return 'amount';
    if (transfer && !send) return 'kind';
    if (!transfer && !listEquals(this.what, StardustTypes.what(what))) return 'what';
    if (send && to != null && !(transfer && EthAddress.same(this.to!, to))) return 'to';
    if (now.millisecondsSinceEpoch ~/ 1000 > deadline) return 'expired';
    return null;
  }
}

/// The chain Stardust is on now: v1's ([StardustChain.monadTestnet]) until the relay names v2's token and bridge.
StardustChain stardustChainWith({String? token, String? bridge}) {
  final base = StardustChain.monadTestnet;
  if (token == null) return base;
  return StardustChain.withContracts(base, token: token, bridge: bridge);
}
