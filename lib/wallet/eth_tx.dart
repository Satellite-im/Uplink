/// An Ethereum transaction made and signed in the app, for the built-in wallet (lib/wallet/own_wallet.dart): RLP, the
/// EIP-1559 transaction (type 2) Monad takes, and a signature over a 32-byte hash with the account's curve.
///
/// Nothing here talks to anything or keeps anything: a transaction is written out, signed with a key it is handed,
/// and given back as the bytes `eth_sendRawTransaction` takes. test/own_wallet_test.dart holds it to transactions
/// Foundry's `cast mktx` signed with the same key.
library;

import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import '../account/account_crypto.dart';
import 'chains.dart';

// --- RLP (Ethereum's Yellow Paper, appendix B) ---------------------------------------------------------------------

/// [item] in RLP: a [Uint8List] is a string of bytes, a [BigInt] or [int] a number (big-endian, no leading zeros; zero
/// is the empty string), and a [List] a list of items.
Uint8List rlp(Object item) {
  if (item is Uint8List) return _rlpBytes(item);
  if (item is BigInt) return _rlpBytes(bigBytes(item));
  if (item is int) return _rlpBytes(bigBytes(BigInt.from(item)));
  if (item is List) {
    final body = <int>[for (final i in item) ...rlp(i as Object)];
    return Uint8List.fromList([..._length(body.length, 0xc0), ...body]);
  }
  throw ArgumentError.value(item, 'item', 'not bytes, a number or a list');
}

Uint8List _rlpBytes(Uint8List b) {
  if (b.length == 1 && b[0] < 0x80) return b;
  return Uint8List.fromList([..._length(b.length, 0x80), ...b]);
}

List<int> _length(int n, int offset) {
  if (n < 56) return [offset + n];
  final len = bigBytes(BigInt.from(n));
  return [offset + 55 + len.length, ...len];
}

/// [v] big-endian with no leading zeros; nothing for zero.
Uint8List bigBytes(BigInt v) {
  if (v.isNegative) throw ArgumentError.value(v, 'v', 'negative');
  final out = <int>[];
  var x = v;
  while (x > BigInt.zero) {
    out.add((x & BigInt.from(0xff)).toInt());
    x >>= 8;
  }
  return Uint8List.fromList(out.reversed.toList());
}

/// The bytes of a hex string, with or without "0x".
Uint8List hexBytes(String hex) {
  final h = hex.startsWith('0x') ? hex.substring(2) : hex;
  if (h.length.isOdd) throw ArgumentError.value(hex, 'hex', 'odd length');
  return Uint8List.fromList([for (var i = 0; i < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);
}

/// "0x" and [bytes] in lower-case hex.
String hexOf(List<int> bytes) => '0x${[for (final b in bytes) (b & 0xff).toRadixString(16).padLeft(2, '0')].join()}';

// --- the transaction (EIP-1559) ------------------------------------------------------------------------------------

/// An EIP-1559 transaction (type 2), with an empty access list.
class Eip1559Tx {
  const Eip1559Tx({required this.chainId, required this.nonce, required this.maxPriorityFeePerGas, required this.maxFeePerGas, required this.gasLimit, required this.to, required this.value, this.data = const []});
  final int chainId;
  final BigInt nonce;
  final BigInt maxPriorityFeePerGas;
  final BigInt maxFeePerGas;
  final BigInt gasLimit;

  /// The address paid or called, "0x" and 40 hex digits.
  final String to;
  final BigInt value;
  final List<int> data;

  List<Object> get _fields => [BigInt.from(chainId), nonce, maxPriorityFeePerGas, maxFeePerGas, gasLimit, hexBytes(to), value, Uint8List.fromList(data), const <Object>[]];

  /// What is signed: Keccak-256 of 0x02 and the RLP of the fields.
  Uint8List get signingHash => keccak256([2, ...rlp(_fields)]);

  /// The most this can cost in fees: every unit of gas allowed at the most per unit. Monad charges the limit, not the
  /// gas used, so this is near what it costs.
  BigInt get mostFee => gasLimit * maxFeePerGas;

  /// Signed with [scalar]: the bytes `eth_sendRawTransaction` takes, 0x02 and the RLP of the fields, y-parity, r, s.
  Uint8List signedWith(List<int> scalar) {
    final sig = signDigest(scalar, signingHash);
    return Uint8List.fromList([2, ...rlp([..._fields, sig.v, sig.r, sig.s])]);
  }
}

/// The hash a raw transaction is known by: Keccak-256 of its bytes, in lower-case hex.
String txHashOf(List<int> raw) => hexOf(keccak256(raw));

// --- signing a hash ------------------------------------------------------------------------------------------------

/// [scalar]'s ECDSA signature over the 32-byte [hash] on secp256k1: r, the low s, and the recovery id v (0 or 1). k is
/// RFC 6979's, as every Ethereum library's is, so the same hash signs the same.
({BigInt r, BigInt s, int v}) signDigest(List<int> scalar, List<int> hash) {
  final k1 = AccountCrypto.k1;
  final d = _int(scalar);
  final signer = ECDSASigner(null, HMac(SHA256Digest(), 64))..init(true, PrivateKeyParameter<ECPrivateKey>(ECPrivateKey(d, k1)));
  final sig = signer.generateSignature(Uint8List.fromList(hash)) as ECSignature;
  var s = sig.s;
  if (s > k1.n >> 1) s = k1.n - s;
  final own = AccountCrypto.publicOf(scalar);
  for (var v = 0; v < 2; v++) {
    final back = AccountCrypto.recover(hash, sig.r, s, v);
    if (back != null && _same(back, own)) return (r: sig.r, s: s, v: v);
  }
  throw StateError('no recovery id');
}

BigInt _int(List<int> b) => b.fold(BigInt.zero, (v, x) => (v << 8) | BigInt.from(x & 0xff));

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
