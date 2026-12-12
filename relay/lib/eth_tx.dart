import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'eip712.dart';
import 'keccak.dart';
import 'secp256k1.dart';

/// A transaction this relay sends itself, for one thing only: pausing the Stardust bridge with its guardian key when a
/// voucher it never signed is claimed (stardust_bridge.dart's alarm; 2026-12-08 audit: "the alarm is a stderr line
/// only"). Everything else on the chain is sent by people's own wallets.
///
/// An EIP-1559 transaction (type 2): `0x02 ‖ rlp([chainId, nonce, maxPriorityFeePerGas, maxFeePerGas, gas, to, value,
/// data, accessList, yParity, r, s])`, signed over `keccak256(0x02 ‖ rlp([... accessList]))` with secp256k1.dart's
/// [Secp256k1.signDigest] (RFC 6979, as Foundry's `cast` signs: test/eth_tx_test.dart holds it to cast's bytes).
class Eip1559Tx {
  Eip1559Tx({
    required this.chainId,
    required this.nonce,
    required this.maxPriorityFee,
    required this.maxFee,
    required this.gas,
    required this.to,
    BigInt? value,
    this.data = const [],
  }) : value = value ?? BigInt.zero;

  final int chainId, nonce, gas;
  final BigInt maxPriorityFee, maxFee, value;

  /// The contract called (0x and 40 hex digits), and the call.
  final String to;
  final List<int> data;

  List<List<int>> get _fields => [
    Rlp.uint(BigInt.from(chainId)),
    Rlp.uint(BigInt.from(nonce)),
    Rlp.uint(maxPriorityFee),
    Rlp.uint(maxFee),
    Rlp.uint(BigInt.from(gas)),
    Rlp.bytes(Eip712.unhex(to)),
    Rlp.uint(value),
    Rlp.bytes(data),
    Rlp.list(const []),
  ];

  /// What is signed.
  List<int> signingHash() => keccak256([2, ...Rlp.list(_fields)]);

  /// The transaction signed with [key], as `eth_sendRawTransaction` takes it.
  List<int> signed(List<int> key) {
    final sig = Secp256k1.signDigest(key, signingHash());
    BigInt word(List<int> b) => BigInt.parse(Eip712.hex0x(b).substring(2), radix: 16);
    return [
      2,
      ...Rlp.list([..._fields, Rlp.uint(BigInt.from(sig[64] - 27)), Rlp.uint(word(sig.sublist(0, 32))), Rlp.uint(word(sig.sublist(32, 64)))]),
    ];
  }
}

/// Recursive-length prefix encoding (Ethereum's yellow paper, appendix B): byte strings and lists of them. Numbers are
/// their big-endian bytes with no leading zeros, zero being no bytes at all.
class Rlp {
  static List<int> bytes(List<int> b) => b.length == 1 && b[0] < 0x80 ? [b[0]] : [..._length(b.length, 0x80), ...b];

  /// [items], each encoded already.
  static List<int> list(List<List<int>> items) {
    final body = [for (final i in items) ...i];
    return [..._length(body.length, 0xc0), ...body];
  }

  static List<int> uint(BigInt v) {
    if (v.isNegative) throw ArgumentError('no negative numbers');
    return bytes(_bigEndian(v));
  }

  static List<int> _length(int n, int offset) {
    if (n < 56) return [offset + n];
    final b = _bigEndian(BigInt.from(n));
    return [offset + 55 + b.length, ...b];
  }

  static List<int> _bigEndian(BigInt v) {
    if (v == BigInt.zero) return const [];
    final hex = v.toRadixString(16);
    return Eip712.unhex(hex.length.isOdd ? '0$hex' : hex);
  }
}

/// What can pause the bridge contract.
abstract class StardustPause {
  /// Sends `pause()`: the transaction's hash where an RPC took it, or null.
  Future<String?> pause();
}

/// What a transaction sent from here offers for its gas (audit of 2026-12-11, M21; Matt, 2026-12-11: "Middle answer,
/// 500 gwei"). Before, the payer and the guardian took the highest price and tip any one of the RPCs said, with no
/// ceiling: one RPC that was wrong, or lied, set the bid, and since a tip is paid in full and Monad bills the whole
/// gas limit, one transaction could be the key's whole balance.
///
/// Now the price and the tip are each the middle of what the RPCs answer ([middle]: of two the lower, of one that
/// one), so a single RPC out of three or more can't move them; and the most ever offered for a unit of gas
/// ([Eip1559Tx.maxFee]) is a ceiling, 500 gwei unless `GHOST_STARDUST_MAX_GWEI` says another. Where the chain's price
/// is itself above the ceiling nothing is sent, and the caller tries again later exactly as it does when a send fails.
class ChainFees {
  static final BigInt gwei = BigInt.from(1000000000);

  /// The ceiling where none is set, in gwei, and how many times it the guardian may offer ([StardustGuardian]).
  static const defaultMaxGwei = 500, guardianTimes = 4;

  /// `GHOST_STARDUST_MAX_GWEI` in [env], a whole number of gwei above 0; else [defaultMaxGwei].
  static int maxGweiFrom(Map<String, String> env) {
    final n = int.tryParse((env['GHOST_STARDUST_MAX_GWEI'] ?? '').trim());
    return n != null && n > 0 && n <= 1000000000 ? n : defaultMaxGwei;
  }

  /// The middle of [said]: with an even count the lower of the two in the middle; null of none.
  static BigInt? middle(List<BigInt> said) {
    if (said.isEmpty) return null;
    final sorted = [...said]..sort();
    return sorted[(sorted.length - 1) ~/ 2];
  }

  /// A number an RPC answered (`0x…`), or null.
  static BigInt? number(Object? v) => v is String && v.startsWith('0x') ? BigInt.tryParse(v.substring(2), radix: 16) : null;

  /// The tip and the most to offer, for a chain whose price is [price] and tip [tip]: twice the price and the tip, as
  /// before, but never over [ceiling], and the tip never over that. Null where the price alone is over the ceiling
  /// (the transaction waits), unless [always], which offers the ceiling all the same: the transaction then waits in
  /// the pool for the price to come down rather than not being sent at all.
  static ({BigInt tip, BigInt maxFee})? bid(BigInt price, BigInt tip, BigInt ceiling, {bool always = false}) {
    if (price > ceiling && !always) return null;
    final want = price * BigInt.two + tip;
    final maxFee = want > ceiling ? ceiling : want;
    return (tip: tip > maxFee ? maxFee : tip, maxFee: maxFee);
  }
}

/// The bridge's guardian, where this relay holds its key (`GHOST_STARDUST_GUARDIAN_KEY_FILE`): it may only pause, and
/// pausing stops every claim at once. The key needs a little of the chain's coin for gas; nothing else is ever sent
/// with it.
class StardustGuardian implements StardustPause {
  StardustGuardian({
    required this.chainId,
    required this.bridge,
    required this.rpc,
    required this.key,
    int maxGwei = ChainFees.defaultMaxGwei * ChainFees.guardianTimes,
    Future<Object?> Function(String url, Map<String, Object?> body)? post,
  }) : ceiling = BigInt.from(maxGwei) * ChainFees.gwei,
       _post = post ?? _defaultPost;

  /// The most a pause offers for a unit of gas: four times the payer's ceiling ([ChainFees]), 2000 gwei unless
  /// `GHOST_STARDUST_MAX_GWEI` says another. A pause is sent in an emergency, and gas is dearest just when a chain is
  /// in trouble, so it is given more room than a payment; and where the chain asks even more than that it is still
  /// sent, at the ceiling, to go through when the price comes down, rather than not at all. At the ceiling a pause
  /// costs 100,000 gas x 2000 gwei = 0.2 of the chain's coin, the most this key can ever lose to a wrong RPC.
  final BigInt ceiling;

  final int chainId;
  final String bridge;
  final List<String> rpc;
  final List<int> key;
  final Future<Object?> Function(String url, Map<String, Object?> body) _post;
  int _n = 0;

  /// `pause()`'s selector, and the gas a pause is given (it needs about 30,000; Monad bills the whole limit).
  static final List<int> pauseCall = keccak256(utf8.encode('pause()')).sublist(0, 4);
  static const gas = 100000;

  /// The least tip offered, where an RPC doesn't say one: 2 gwei.
  static final BigInt leastTip = BigInt.from(2000000000);

  late final String address = Secp256k1.addressOfScalar(key);

  /// The guardian from the environment: `GHOST_STARDUST_GUARDIAN_KEY_FILE`, a 32-byte key in hex; null without one.
  static StardustGuardian? from(Map<String, String> env, {required int chainId, required String bridge, required List<String> rpc}) {
    final file = (env['GHOST_STARDUST_GUARDIAN_KEY_FILE'] ?? '').trim();
    if (file.isEmpty) return null;
    try {
      final key = Eip712.unhex(File(file).readAsStringSync().trim());
      if (key.length != 32) return null;
      return StardustGuardian(chainId: chainId, bridge: bridge, rpc: rpc, key: key, maxGwei: ChainFees.maxGweiFrom(env) * ChainFees.guardianTimes);
    } catch (_) {
      return null;
    }
  }

  static BigInt? _number(Object? v) {
    if (v is! String || !v.startsWith('0x')) return null;
    return BigInt.tryParse(v.substring(2), radix: 16);
  }

  /// What each RPC that answers says of [method].
  Future<List<BigInt>> _all(String method, List<Object?> params) async {
    final said = <BigInt>[];
    for (final url in rpc) {
      final v = _number(await _post(url, {'jsonrpc': '2.0', 'id': ++_n, 'method': method, 'params': params}));
      if (v != null) said.add(v);
    }
    return said;
  }

  /// The most any RPC says of [method]: the next nonce, which counts what is pending at each.
  Future<BigInt?> _most(String method, List<Object?> params) async => (await _all(method, params)).fold<BigInt?>(null, (most, v) => most == null || v > most ? v : most);

  @override
  Future<String?> pause() async {
    try {
      final nonce = await _most('eth_getTransactionCount', [address, 'pending']);
      final price = ChainFees.middle(await _all('eth_gasPrice', const []));
      if (nonce == null || price == null) return null;
      final fees = ChainFees.bid(price, ChainFees.middle(await _all('eth_maxPriorityFeePerGas', const [])) ?? leastTip, ceiling, always: true)!;
      final tx = Eip1559Tx(
        chainId: chainId,
        nonce: nonce.toInt(),
        maxPriorityFee: fees.tip,
        maxFee: fees.maxFee,
        gas: gas,
        to: bridge,
        data: pauseCall,
      );
      final raw = tx.signed(key);
      final hash = Eip712.hex0x(keccak256(raw));
      var took = false;
      for (final url in rpc) {
        final got = await _post(url, {
          'jsonrpc': '2.0',
          'id': ++_n,
          'method': 'eth_sendRawTransaction',
          'params': [Eip712.hex0x(raw)],
        });
        if (got is String && got.toLowerCase() == hash) took = true;
      }
      return took ? hash : null;
    } catch (_) {
      return null;
    }
  }

  static Future<Object?> _defaultPost(String url, Map<String, Object?> body) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await http.postUrl(Uri.parse(url)).timeout(const Duration(seconds: 10));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
      final res = await req.close().timeout(const Duration(seconds: 20));
      final text = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200 || text.length > 1 << 20) return null;
      final j = jsonDecode(text);
      return j is Map && j['error'] == null ? j['result'] : null;
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }
}
