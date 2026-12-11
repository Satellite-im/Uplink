/// A withdrawal of Stardust as the relay hands it over, and what the app needs to put it on the chain
/// (docs/stardust_token.md, "Withdraw" and "Deposit").
///
/// **A voucher** is the relay's promise to the bridge (contracts/stardust/src/StardustBridgeV2.sol; v1's was
/// StardustBridge.sol): "mint this many tokens to this address, once, before this time", signed by the bridge's signer
/// as EIP-712 typed data, under the domain of the bridge it names: v1's version "1", v2's "2" ([StardustBridgeAt]). The relay
/// takes the Stardust from the account's free bucket when it signs, so a voucher is already paid for; the app only
/// checks it and asks the person's wallet to send `claim(voucher, sig)`. Anyone may send that call, since the voucher
/// names who receives.
///
/// **The hashing is EIP-712's**, written out here rather than taken from a wallet, so the app can say who signed a
/// voucher before a wallet is asked anything: test/stardust_voucher_test.dart holds it to the EIP's own "Mail" example
/// and to the vector the relay's own encoder (uplink-relay, lib/eip712.dart) is held to.
///
/// **The call data is the ABI's**: the selector (the first four bytes of the Keccak-256 of the function's signature),
/// then each argument as 32-byte words. `claim`'s voucher is a tuple of fixed-size fields, so it sits inline; the
/// signature is `bytes`, so its place holds an offset to where its length and its padded bytes follow.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../account/account_crypto.dart';
import '../net/crypto.dart';
import '../wallet/chains.dart';
import 'stardust_chain.dart';

/// EIP-712's typed hashing (eips.ethereum.org/EIPS/eip-712), as much of it as a voucher and the EIP's own example need:
/// each value made a 32-byte word, a struct hashed with its type, the domain, and the digest a key signs.
abstract final class Eip712 {
  /// The domain's type, as OpenZeppelin's EIP712 hashes it: the name, the version, the chain and the contract.
  static const domainType = 'EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)';

  static final Uint8List domainTypeHash = typeHash(domainType);

  /// Keccak-256 of a type's encoding, "Mail(Person from,Person to,string contents)Person(string name,address wallet)":
  /// the struct's own fields, then every struct it names, in alphabetical order.
  static Uint8List typeHash(String encodedType) => keccak256(utf8.encode(encodedType));

  /// A `string` field: the Keccak-256 of its UTF-8.
  static Uint8List string(String text) => keccak256(utf8.encode(text));

  /// A `uint256` (or any shorter uint) field: big-endian in 32 bytes. Throws where [v] is negative or past 2^256.
  static Uint8List uint(BigInt v) {
    if (v.isNegative || v.bitLength > 256) throw ArgumentError.value(v, 'v', 'not a uint256');
    return _fixed(v);
  }

  /// An `address` field: its 20 bytes at the end of a word of zeros. Throws where [address] is not one, or its
  /// capitals are not its checksum.
  static Uint8List address(String address) {
    if (EthAddress.tidy(address) == null) throw ArgumentError.value(address, 'address', 'not an address');
    return Uint8List.fromList([...Uint8List(12), ...NetCrypto.unhex(address.substring(2))]);
  }

  /// A `bytes32` field: as it is.
  static Uint8List bytes32(List<int> bytes) {
    if (bytes.length != 32) throw ArgumentError.value(bytes.length, 'bytes', 'not 32 bytes');
    return Uint8List.fromList(bytes);
  }

  /// hashStruct: Keccak-256 of the type's hash and each field's word, in the type's order. A field that is itself a
  /// struct is given as that struct's own hashStruct.
  static Uint8List hashStruct(List<int> typeHash, List<List<int>> words) => keccak256([...typeHash, for (final w in words) ...w]);

  /// The domain separator for a contract's [name] and [version] on chain [chainId] at [verifyingContract]: what makes
  /// a signature good for that one contract on that one chain and nowhere else.
  static Uint8List domainSeparator({required String name, required String version, required int chainId, required String verifyingContract}) =>
      hashStruct(domainTypeHash, [string(name), string(version), uint(BigInt.from(chainId)), address(verifyingContract)]);

  /// What is signed: Keccak-256 of 0x19 0x01, the domain separator and the struct's hash.
  static Uint8List digest(List<int> domainSeparator, List<int> structHash) => keccak256([0x19, 0x01, ...domainSeparator, ...structHash]);

  /// Half the curve's order: an s above it is the other of a signature's two forms, which Ethereum since Homestead,
  /// and OpenZeppelin's ECDSA, refuse.
  static final BigInt _halfN = AccountCrypto.k1.n >> 1;

  /// The address that signed [digest] with [signature] (65 bytes: r, s, v), checksummed; null where it is not a
  /// signature the bridge would take: not 65 bytes, r or s out of range, s in its high form, or v other than 27 or 28
  /// (0 and 1, which some signers write, are read as 27 and 28).
  static String? signer(List<int> digest, List<int> signature) {
    if (digest.length != 32 || signature.length != 65) return null;
    final r = _int(signature.sublist(0, 32)), s = _int(signature.sublist(32, 64));
    final v = signature[64] >= 27 ? signature[64] - 27 : signature[64];
    if (v != 0 && v != 1) return null;
    if (s > _halfN) return null;
    final public = AccountCrypto.recover(digest, r, s, v);
    return public == null ? null : AccountCrypto.addressOf(public);
  }

  static BigInt _int(List<int> b) => b.fold(BigInt.zero, (v, x) => (v << 8) | BigInt.from(x & 0xff));
  static Uint8List _fixed(BigInt v) => Uint8List.fromList([for (var i = 31; i >= 0; i--) ((v >> (8 * i)) & BigInt.from(0xff)).toInt()]);
}

/// A voucher for Stardust withdrawn as tokens: `Voucher(address to, uint256 amount, bytes32 id, uint64 deadline)`, the
/// bridge's signer's signature over it, and the chain and bridge it is for. As the relay sends it:
///
/// `{"to":"0x…","amount":"1000000000000000000000","id":"0x…","deadline":1767225600,"sig":"0x…","chain":10143,"bridge":"0x…"}`
///
/// with [amount] a decimal string of the token's units (whole Stardust × 10^18; JSON's numbers can't carry 2^256),
/// [id] 32 random bytes (never an Uplink id, so the chain can't tie two withdrawals together), [deadline] in seconds
/// since 1970 (UTC), and [sig] 65 bytes.
///
/// It is hashed under the domain of the bridge it names, whose version [StardustChain.bridges] keeps: a voucher naming
/// a bridge the app doesn't know has no [domainVersion], so no [digest] and no [signer], and is never claimed.
@immutable
class StardustVoucher {
  /// Throws an [ArgumentError] where a field is not what the bridge would take: [to] or [bridge] not an address (or
  /// [to] the zero address), [amount] nothing or past 2^256, [id] not 32 bytes, [deadline] or [chain] out of range,
  /// [sig] given and not 65 bytes, or [version] given for a bridge the app knows, and not its own.
  ///
  /// [version] is the domain's version for a [bridge] the app doesn't know: a test's own, as the vector shared with the
  /// relay's signer. A voucher from the relay never carries one; its version is the bridge's, as [StardustChain] keeps it.
  StardustVoucher({required String to, required this.amount, required String id, required this.deadline, required this.chain, required String bridge, String sig = '', String? version})
      : to = _address(to, 'to'),
        bridge = _address(bridge, 'bridge'),
        id = _hex(id, 32, 'id'),
        sig = sig.isEmpty ? '' : _hex(sig, 65, 'sig'),
        domainVersion = _versionOf(chain, bridge, version) {
    if (EthAddress.same(this.to, EthAddress.zero)) throw ArgumentError.value(to, 'to', 'the zero address receives nothing');
    if (amount <= BigInt.zero || amount.bitLength > 256) throw ArgumentError.value(amount, 'amount', 'not an amount');
    if (deadline < 0) throw ArgumentError.value(deadline, 'deadline');
    if (chain <= 0) throw ArgumentError.value(chain, 'chain');
  }

  static String? _versionOf(int chain, String bridge, String? given) {
    final known = StardustChain.of(chain)?.bridgeVersion(bridge);
    if (given != null && known != null && given != known) throw ArgumentError.value(given, 'version', 'the bridge at $bridge is version $known');
    return known ?? given;
  }

  /// The EIP-712 domain's name, as both bridges' constructors give it.
  static const domainName = 'Stardust Bridge';

  /// The version of the domain of [bridge], as its constructor gives it: [StardustBridgeAt.v1] or [StardustBridgeAt.v2],
  /// by which bridge it is ([StardustChain.bridgeVersion]); null for a bridge the app doesn't know.
  final String? domainVersion;

  /// The voucher's type, exactly as the bridge's VOUCHER_TYPEHASH and the relay's signer write it.
  static const type = 'Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)';

  static final Uint8List typeHash = Eip712.typeHash(type);

  /// Who receives the tokens, checksummed: the wallet the account linked.
  final String to;

  /// How many of the token's units: whole Stardust × 10^18.
  final BigInt amount;

  /// The voucher's own 32 random bytes, "0x" and 64 lower-case hex digits: what the bridge marks used.
  final String id;

  /// The last second (since 1970, UTC) it can be claimed in; the bridge refuses it after.
  final int deadline;

  /// The bridge's signer's signature, "0x" and 130 lower-case hex digits; '' for one not yet signed.
  final String sig;

  /// The chain it is for (EIP-155), which the signature covers.
  final int chain;

  /// The bridge it is for, checksummed, which the signature covers.
  final String bridge;

  /// The voucher [j] is, as the relay sends it; null where it is not one, or a field is not what the bridge would take.
  static StardustVoucher? fromJson(Object? j) {
    if (j is! Map) return null;
    final to = j['to'], amount = j['amount'], id = j['id'], deadline = j['deadline'], sig = j['sig'], chain = j['chain'], bridge = j['bridge'];
    if (to is! String || amount is! String || id is! String || deadline is! int || sig is! String || chain is! int || bridge is! String) return null;
    if (!_digits.hasMatch(amount)) return null;
    try {
      final v = StardustVoucher(to: to, amount: BigInt.parse(amount), id: id, deadline: deadline, chain: chain, bridge: bridge, sig: sig);
      return v.signed ? v : null;
    } on ArgumentError {
      return null;
    }
  }

  Map<String, Object?> toJson() => {'to': to, 'amount': amount.toString(), 'id': id, 'deadline': deadline, 'sig': sig, 'chain': chain, 'bridge': bridge};

  /// The same voucher with [signature] (65 bytes) as its [sig].
  StardustVoucher withSignature(List<int> signature) => StardustVoucher(to: to, amount: amount, id: id, deadline: deadline, chain: chain, bridge: bridge, sig: '0x${NetCrypto.hex(signature)}', version: domainVersion);

  bool get signed => sig.isNotEmpty;

  /// [id] and [sig] as bytes.
  Uint8List get idBytes => NetCrypto.unhex(id.substring(2));
  Uint8List get sigBytes => NetCrypto.unhex(sig.isEmpty ? '' : sig.substring(2));

  /// [amount] as whole Stardust; null where it carries a part of one, which the relay never signs.
  BigInt? get whole => StardustUnits.wholeOf(amount);

  /// When it stops being good, in UTC.
  DateTime get expires => DateTime.fromMillisecondsSinceEpoch(deadline * 1000, isUtc: true);

  /// Whether the bridge would refuse it as late at [now]: past the deadline's second, as `block.timestamp > deadline`.
  bool expiredAt(DateTime now) => now.millisecondsSinceEpoch ~/ 1000 > deadline;

  /// Whether it is for [where]: that chain, and the bridge deployed there now. A voucher for one before it (v1's) is
  /// still read and checked against its own bridge's domain, but is not for this one.
  bool isFor(StardustChain where) => where.id == chain && where.bridge != null && EthAddress.same(where.bridge!, bridge);

  /// The struct's hash: the type's hash, then `to`, `amount`, `id` and `deadline`, each a word.
  Uint8List get structHash => Eip712.hashStruct(typeHash, [Eip712.address(to), Eip712.uint(amount), Eip712.bytes32(idBytes), Eip712.uint(BigInt.from(deadline))]);

  /// The bridge's domain: ("Stardust Bridge", [domainVersion], [chain], [bridge]), what its `domainSeparator()` returns;
  /// null for a bridge the app doesn't know.
  Uint8List? get domainSeparator {
    final version = domainVersion;
    return version == null ? null : Eip712.domainSeparator(name: domainName, version: version, chainId: chain, verifyingContract: bridge);
  }

  /// What the bridge's signer signed, and what the bridge's `digest(voucher)` returns; null for a bridge the app
  /// doesn't know.
  Uint8List? get digest {
    final domain = domainSeparator;
    return domain == null ? null : Eip712.digest(domain, structHash);
  }

  /// The address that signed it, checksummed; null where it is unsigned, names a bridge the app doesn't know, or its
  /// signature is not one the bridge takes ([Eip712.signer]).
  String? signer() {
    final d = digest;
    return signed && d != null ? Eip712.signer(d, sigBytes) : null;
  }

  /// Whether [address] signed it: the bridge's signer, as the chain says it is, before a wallet is asked to claim it.
  bool signedBy(String address) {
    final who = signer();
    return who != null && EthAddress.same(who, address);
  }

  /// What would make claiming it a mistake, checked before a wallet is ever asked to send it: null where nothing does,
  /// else a code for the screen to word. Every claim goes through this (the 2026-12-08 audit: a voucher from the relay
  /// is only data until each of these holds).
  ///
  /// - `chain`: it names another chain, or another bridge than [chain]'s, the one the app knows. The claim is sent to
  ///   [StardustChain.bridge], never to the bridge a voucher names.
  /// - `signer`: not signed by [signer], the bridge's signer as the chain says it is (`signer()` read from the bridge).
  /// - `wallet`: it pays another address than [wallet], the one about to send it.
  /// - `part`: it carries a part of a Stardust, which the relay never signs.
  /// - `expired`: its deadline is past at [now].
  String? problemFor({required StardustChain chain, required String signer, required String wallet, required DateTime now}) {
    if (!isFor(chain)) return 'chain';
    if (!signedBy(signer)) return 'signer';
    if (!EthAddress.same(to, wallet)) return 'wallet';
    if (whole == null) return 'part';
    if (expiredAt(now)) return 'expired';
    return null;
  }

  /// The call data of `claim((address,uint256,bytes32,uint64),bytes)` for this voucher: what a wallet sends to the
  /// [bridge]. The signature goes with v as 27 or 28, the only ones OpenZeppelin's ECDSA takes. Throws a [StateError]
  /// for one unsigned, or whose v is neither.
  String claimCall() {
    if (!signed) throw StateError('an unsigned voucher can not be claimed');
    final s = sigBytes;
    final v = s[64] >= 27 ? s[64] - 27 : s[64];
    if (v != 0 && v != 1) throw StateError('a signature\'s v is 27 or 28');
    s[64] = 27 + v;
    return StardustCalls.hexOf([
      ...StardustCalls.claim,
      ...Eip712.address(to),
      ...Eip712.uint(amount),
      ...idBytes,
      ...Eip712.uint(BigInt.from(deadline)),
      // Where the signature's length is, counted from after the selector: past the tuple's four words and this one.
      ...Eip712.uint(BigInt.from(5 * 32)),
      ...Eip712.uint(BigInt.from(s.length)),
      ...s,
      ...Uint8List((32 - s.length % 32) % 32),
    ]);
  }

  static final _digits = RegExp(r'^[0-9]{1,78}$');
  static final _addressShape = RegExp(r'^0x[0-9a-fA-F]{40}$');

  static String _address(String text, String name) {
    final tidy = _addressShape.hasMatch(text) ? EthAddress.tidy(text) : null;
    if (tidy == null) throw ArgumentError.value(text, name, 'not an address');
    return tidy;
  }

  static String _hex(String text, int bytes, String name) {
    if (!RegExp('^0x[0-9a-fA-F]{${bytes * 2}}\$').hasMatch(text)) throw ArgumentError.value(text, name, 'not $bytes bytes of hex');
    return text.toLowerCase();
  }

  @override
  String toString() => 'StardustVoucher(${StardustUnits.words(amount)} to $to, id $id, until $deadline, chain $chain)';
}

/// The call data of the token's and the bridge's other calls, and the selectors of all of them.
abstract final class StardustCalls {
  /// A function's selector: the first four bytes of the Keccak-256 of its signature, "transfer(address,uint256)".
  static Uint8List selector(String signature) => keccak256(ascii.encode(signature)).sublist(0, 4);

  /// `StardustBridge.claim(Voucher calldata v, bytes calldata signature)`, its struct written as the tuple it is.
  static final Uint8List claim = selector('claim((address,uint256,bytes32,uint64),bytes)');

  /// `Stardust.sendToApp(bytes32 code, uint256 amount)`: burns whole tokens from the caller for the app to credit.
  static final Uint8List sendToApp = selector('sendToApp(bytes32,uint256)');

  /// `StardustBridge.isUsed(bytes32 id)`: whether a voucher has been claimed or cancelled.
  static final Uint8List isUsed = selector('isUsed(bytes32)');

  /// `StardustBridge.statusOf(bytes32 id)`: 0 open, 1 claimed, 2 cancelled.
  static final Uint8List statusOf = selector('statusOf(bytes32)');

  /// The call data of `sendToApp(code, amount)`: [code] the 32-byte deposit code the relay gave, [amount] in the
  /// token's units. Throws where [amount] is nothing or not whole Stardust, which the token would refuse.
  static String sendToAppCall(List<int> code, BigInt amount) {
    if (amount <= BigInt.zero || !StardustUnits.isWhole(amount)) throw ArgumentError.value(amount, 'amount', 'not a whole number of Stardust');
    return hexOf([...sendToApp, ...Eip712.bytes32(code), ...Eip712.uint(amount)]);
  }

  /// The call data of `isUsed(id)`, for an `eth_call` to the bridge.
  static String isUsedCall(List<int> id) => hexOf([...isUsed, ...Eip712.bytes32(id)]);

  /// Bytes as JSON-RPC's call data writes them: "0x" and lower-case hex.
  static String hexOf(List<int> bytes) => '0x${NetCrypto.hex(bytes)}';
}
