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

/// The bridge's guardian, where this relay holds its key (`GHOST_STARDUST_GUARDIAN_KEY_FILE`): it may only pause, and
/// pausing stops every claim at once. The key needs a little of the chain's coin for gas; nothing else is ever sent
/// with it.
class StardustGuardian implements StardustPause {
  StardustGuardian({
    required this.chainId,
    required this.bridge,
    required this.rpc,
    required this.key,
    Future<Object?> Function(String url, Map<String, Object?> body)? post,
  }) : _post = post ?? _defaultPost;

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
      return StardustGuardian(chainId: chainId, bridge: bridge, rpc: rpc, key: key);
    } catch (_) {
      return null;
    }
  }

  static BigInt? _number(Object? v) {
    if (v is! String || !v.startsWith('0x')) return null;
    return BigInt.tryParse(v.substring(2), radix: 16);
  }

  /// The most any RPC says of [method]: its next nonce counts what is pending at each, and its fees what the busiest
  /// sees.
  Future<BigInt?> _most(String method, List<Object?> params) async {
    BigInt? most;
    for (final url in rpc) {
      final v = _number(await _post(url, {'jsonrpc': '2.0', 'id': ++_n, 'method': method, 'params': params}));
      if (v != null && (most == null || v > most)) most = v;
    }
    return most;
  }

  @override
  Future<String?> pause() async {
    try {
      final nonce = await _most('eth_getTransactionCount', [address, 'pending']);
      final price = await _most('eth_gasPrice', const []);
      if (nonce == null || price == null) return null;
      final tip = await _most('eth_maxPriorityFeePerGas', const []) ?? leastTip;
      final tx = Eip1559Tx(
        chainId: chainId,
        nonce: nonce.toInt(),
        maxPriorityFee: tip,
        maxFee: price * BigInt.two + tip,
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
