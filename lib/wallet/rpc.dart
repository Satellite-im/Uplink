/// Reading a chain, to see whether a transfer a card speaks of is real (lib/wallet/payments.dart) and what an address
/// holds: JSON-RPC over https to the chain's public servers ([WalletChain.rpc]), the next where one fails.
///
/// **Who is asked, and what they learn.** Those servers are other people's (publicnode, dRPC and Tenderly for
/// Ethereum; Monad's own). Each sees this device's internet address and what was asked: a transfer's hash, or an
/// address. Nothing is asked unless the Wallet plugin is added, and never from a browser.
///
/// **What their answer is worth.** A chain's answer is believed as it comes: the app runs no node and checks no
/// proofs. A server that lied could show a transfer as confirmed that never happened, so a card always offers the
/// transfer's own page on the chain's explorer, where anyone can look again.
///
/// Nothing is ever sent through here: transfers are sent by the person's wallet.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'chains.dart';

/// One request to a chain's server: the status it answered with and what it said.
typedef RpcPost = Future<({int status, String body})> Function(Uri url, String body);

/// A chain's servers could not be asked, or refused.
class RpcError implements Exception {
  const RpcError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A transfer as the chain holds it: from whom, to whom (null where it made a contract), and how many coins.
class ChainTx {
  const ChainTx({required this.from, required this.to, required this.value});
  final String from;
  final String? to;
  final BigInt value;
}

/// One event a transfer left: which contract said it, its topics and its data, each in lower-case hex.
typedef ChainLog = ({String address, List<String> topics, String data});

/// What became of a transfer once it was in a block: whether it went through, the block's number, and the events it
/// left (a token transfer's is how it is known: lib/wallet/payments.dart).
class ChainReceipt {
  const ChainReceipt({required this.ok, required this.block, this.logs = const []});
  final bool ok;
  final int block;
  final List<ChainLog> logs;
}

class ChainRpc {
  ChainRpc(this.chain, {RpcPost? post}) : _post = post;

  final WalletChain chain;
  final RpcPost? _post;

  /// How every chain is asked unless one is given its own: dart:io's client. A test puts its own here.
  static RpcPost post = _http;

  /// One reader a chain, so the server that last answered is asked first next time.
  static final Map<int, ChainRpc> _readers = {};
  static ChainRpc of(WalletChain chain) => _readers.putIfAbsent(chain.id, () => ChainRpc(chain));

  /// Forgets the readers (a test's).
  static void forget() => _readers.clear();

  int _first = 0;

  /// Asks [method] of the chain's servers in turn, from the one that last answered: the result of the first that
  /// gives one. Throws an [RpcError] where none does.
  Future<Object?> call(String method, List<Object?> params) async {
    final body = jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params});
    Object? last;
    for (var i = 0; i < chain.rpc.length; i++) {
      final at = (_first + i) % chain.rpc.length;
      try {
        final r = await (_post ?? post)(Uri.parse(chain.rpc[at]), body).timeout(const Duration(seconds: 10));
        final Object? j = r.status == 200 ? jsonDecode(r.body) : null;
        if (j is Map && j.containsKey('result') && j['error'] == null) {
          _first = at;
          return j['result'];
        }
        last = j is Map && j['error'] is Map ? (j['error'] as Map)['message'] : 'status ${r.status}';
      } catch (e) {
        last = e;
      }
    }
    throw RpcError('Couldn\'t reach ${chain.name} ($last).');
  }

  /// The transfer [hash], where the chain has it; null where it has none (not sent, or not in a block yet on a chain
  /// that only shows those).
  Future<ChainTx?> transaction(String hash) async {
    final j = await call('eth_getTransactionByHash', [hash]);
    if (j is! Map) return null;
    final from = j['from'], to = j['to'], value = quantityOf(j['value']);
    if (from is! String || value == null) return null;
    return ChainTx(from: from, to: to is String ? to : null, value: value);
  }

  /// What became of the transfer [hash]; null while it is in no block.
  Future<ChainReceipt?> receipt(String hash) async {
    final j = await call('eth_getTransactionReceipt', [hash]);
    if (j is! Map) return null;
    final status = quantityOf(j['status']), block = quantityOf(j['blockNumber']);
    if (status == null || block == null || !block.isValidInt) return null;
    final logs = <ChainLog>[];
    final raw = j['logs'];
    if (raw is List) {
      for (final l in raw.take(500)) {
        if (l is! Map) continue;
        final address = l['address'], topics = l['topics'], data = l['data'];
        if (address is! String || topics is! List || data is! String) continue;
        logs.add((address: address.toLowerCase(), topics: [for (final t in topics) if (t is String) t.toLowerCase()], data: data.toLowerCase()));
      }
    }
    return ChainReceipt(ok: status == BigInt.one, block: block.toInt(), logs: logs);
  }

  /// The number of the chain's newest block.
  Future<int> head() async {
    final n = quantityOf(await call('eth_blockNumber', const []));
    if (n == null || !n.isValidInt) throw RpcError('${chain.name} didn\'t say how far it has got.');
    return n.toInt();
  }

  /// What [address] holds, in the smallest unit.
  Future<BigInt> balance(String address) async {
    final n = quantityOf(await call('eth_getBalance', [address, 'latest']));
    if (n == null) throw RpcError('${chain.name} didn\'t say what that address holds.');
    return n;
  }

  /// How much of the token at [contract] [owner] holds, in its smallest unit.
  Future<BigInt> tokenBalance(String contract, String owner) async {
    final n = quantityOf(await call('eth_call', [
      {'to': contract, 'data': erc20BalanceOf(owner)},
      'latest',
    ]));
    if (n == null) throw RpcError('${chain.name} didn\'t say what that address holds.');
    return n;
  }

  /// The coins the transfer [hash] moved inside its calls, each to whom and how many: the calls that carried coins
  /// and went through, with none above them that failed. A smart account's payment is one of these, not the transfer
  /// itself (MetaMask's on Monad: its Delegation Manager calls the account, which pays). Asked of a server's call
  /// tracer; throws an [RpcError] where no server of the chain offers one.
  Future<List<({String to, BigInt value})>> innerMoves(String hash) async {
    final j = await call('debug_traceTransaction', [
      hash,
      {'tracer': 'callTracer'},
    ]);
    final moves = <({String to, BigInt value})>[];
    var seen = 0;
    void walk(Object? c) {
      if (c is! Map || ++seen > 5000 || c['error'] != null) return;
      final type = c['type'], to = c['to'], value = quantityOf(c['value'] ?? '0x0');
      if (type == 'CALL' && to is String && value != null && value > BigInt.zero) moves.add((to: to, value: value));
      final calls = c['calls'];
      if (calls is List) calls.forEach(walk);
    }

    walk(j);
    return moves;
  }

  /// Whether [address] is a contract (it has code): a transfer to one can use more than a plain transfer's gas.
  Future<bool> hasCode(String address) async {
    final code = await call('eth_getCode', [address, 'latest']);
    return code is String && code != '0x' && code.isNotEmpty;
  }

  /// The app's own way to a chain's server: ten seconds to connect, and no more than 256 KB read of an answer.
  static Future<({int status, String body})> _http(Uri url, String body) async {
    const most = 256 * 1024;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.postUrl(url);
      req.headers.set('content-type', 'application/json');
      final bytes = utf8.encode(body);
      req.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close();
      final read = BytesBuilder(copy: false);
      await for (final piece in res) {
        read.add(piece);
        if (read.length > most) throw const RpcError('an answer too long to read');
      }
      return (status: res.statusCode, body: utf8.decode(read.takeBytes(), allowMalformed: true));
    } finally {
      client.close(force: true);
    }
  }
}
