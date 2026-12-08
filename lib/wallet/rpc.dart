/// Reading a chain, to see whether a transfer a card speaks of is real (lib/wallet/payments.dart) and what an address
/// holds: JSON-RPC over https to the chain's public servers ([WalletChain.rpc]), the next where one fails.
///
/// **Who is asked, and what they learn.** Those servers are other people's (publicnode, dRPC and Tenderly for
/// Ethereum; Monad's own). Each sees what was asked: a transfer's hash, or an address. Nothing is asked unless the
/// Wallet plugin is added, and never from a browser.
///
/// **Through the relay** (Matt, 2026-12-04: "Close the three leaks"): asked by the device itself, each server saw this
/// device's network address beside the wallet address or transfer it was asked about. Every question goes through the
/// relay in use instead ([viaRelay]; relay/lib/chain_pass.dart), which passes it on with nothing of the device's, so
/// the server sees the relay's address. A relay that passes none on (one from before, or hosted in an app) gives no
/// answer, and nothing is asked straight.
///
/// **What their answer is worth.** A chain's answer is believed as it comes: the app runs no node and checks no
/// proofs. A server that lied could show a transfer as confirmed that never happened, so a card always offers the
/// transfer's own page on the chain's explorer, where anyone can look again.
///
/// Transfers are signed by the person's wallet; a Solana one it signed is sent on through here (`sendTransaction`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import '../net/net.dart' show Net;
import '../net/relay_web.dart';
import 'chains.dart';
import 'solana.dart';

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

/// What a Solana transfer did: whether it went through, how each account's SOL changed (lamports, by address), and
/// how each owner's tokens changed (by "owner:mint").
class SolMoves {
  const SolMoves({required this.ok, required this.sol, required this.tokens});
  final bool ok;
  final Map<String, BigInt> sol;
  final Map<String, BigInt> tokens;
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
    if (chain.isSolana) {
      final j = await call('getBalance', [address, {'commitment': 'confirmed'}]);
      final v = j is Map ? j['value'] : null;
      if (v is! int) throw RpcError('${chain.name} didn\'t say what that address holds.');
      return BigInt.from(v);
    }
    final n = quantityOf(await call('eth_getBalance', [address, 'latest']));
    if (n == null) throw RpcError('${chain.name} didn\'t say what that address holds.');
    return n;
  }

  /// How much of the token at [contract] [owner] holds, in its smallest unit.
  Future<BigInt> tokenBalance(String contract, String owner) async {
    if (chain.isSolana) {
      // Held in the owner's token account for that mint, which is not there until something was sent to it.
      final j = await call('getAccountInfo', [SolAddress.associatedTokenAddress(owner, contract), {'encoding': 'jsonParsed', 'commitment': 'confirmed'}]);
      final v = j is Map ? j['value'] : null;
      if (v == null) return BigInt.zero;
      final amount = _dig(v, ['data', 'parsed', 'info', 'tokenAmount', 'amount']);
      final n = amount is String ? BigInt.tryParse(amount) : null;
      if (n == null) throw RpcError('${chain.name} didn\'t say what that address holds.');
      return n;
    }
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

  // --- sending from the built-in wallet (lib/wallet/own_wallet.dart) ------------------------------------------------

  /// The number [address]'s next transaction takes: what it has sent, counting what waits to go in a block.
  Future<BigInt> nonce(String address) async {
    final n = quantityOf(await call('eth_getTransactionCount', [address, 'pending']));
    if (n == null) throw RpcError('${chain.name} didn\'t say how many transfers that address has made.');
    return n;
  }

  /// The newest block's base fee per gas.
  Future<BigInt> baseFee() async {
    final b = await call('eth_getBlockByNumber', ['latest', false]);
    final n = b is Map ? quantityOf(b['baseFeePerGas']) : null;
    if (n == null) throw RpcError('${chain.name} didn\'t say what gas costs.');
    return n;
  }

  /// The tip per gas a transaction gives to be taken soon.
  Future<BigInt> priorityFee() async {
    final n = quantityOf(await call('eth_maxPriorityFeePerGas', const []));
    if (n == null) throw RpcError('${chain.name} didn\'t say what gas costs.');
    return n;
  }

  /// The gas [tx] (`from`, `to`, `value`, `data`) would use.
  Future<BigInt> estimateGas(Map<String, Object?> tx) async {
    final n = quantityOf(await call('eth_estimateGas', [tx]));
    if (n == null) throw RpcError('${chain.name} didn\'t say how much gas that takes.');
    return n;
  }

  /// Sends a signed transaction ([raw], "0x…"): its hash as the chain gives it back.
  Future<String> sendRaw(String raw) async {
    final h = await call('eth_sendRawTransaction', [raw]);
    final hash = h is String ? EthAddress.hash(h) : null;
    if (hash == null) throw RpcError('${chain.name} didn\'t take the transfer.');
    return hash;
  }

  // --- Solana ---------------------------------------------------------------------------------------------------------

  /// A recent block's hash, which a Solana transfer is made on (good for about a minute).
  Future<String> latestBlockhash() async {
    final h = _dig(await call('getLatestBlockhash', [{'commitment': 'confirmed'}]), ['value', 'blockhash']);
    if (h is! String || SolAddress.tidy(h) == null) throw RpcError('${chain.name} didn\'t give a block to make the transfer on.');
    return h;
  }

  /// Sends a transaction the wallet signed ([base64]): its signature.
  Future<String> sendSigned(String base64) async {
    final sig = await call('sendTransaction', [base64, {'encoding': 'base64', 'preflightCommitment': 'confirmed'}]);
    if (sig is! String || SolAddress.signature(sig) == null) throw RpcError('${chain.name} didn\'t take the transfer.');
    return sig;
  }

  /// What the Solana transfer [signature] did, once it is in a confirmed block: whether it went through, and how each
  /// account's SOL and each owner's tokens changed. Null while the chain has no confirmed block with it.
  Future<SolMoves?> solMoves(String signature) async {
    final j = await call('getTransaction', [signature, {'encoding': 'jsonParsed', 'commitment': 'confirmed', 'maxSupportedTransactionVersion': 1}]);
    if (j is! Map) return null;
    final meta = j['meta'], keys = _dig(j, ['transaction', 'message', 'accountKeys']);
    if (meta is! Map || keys is! List) return null;
    final pre = meta['preBalances'], post = meta['postBalances'];
    final sol = <String, BigInt>{};
    if (pre is List && post is List && pre.length == keys.length && post.length == keys.length) {
      for (var i = 0; i < keys.length; i++) {
        final k = keys[i] is Map ? (keys[i] as Map)['pubkey'] : keys[i];
        if (k is String && pre[i] is int && post[i] is int) sol[k] = (sol[k] ?? BigInt.zero) + BigInt.from((post[i] as int) - (pre[i] as int));
      }
    }
    final tokens = <String, BigInt>{};
    void add(Object? list, int sign) {
      if (list is! List) return;
      for (final b in list.take(500)) {
        if (b is! Map) continue;
        final owner = b['owner'], mint = b['mint'], amount = _dig(b, ['uiTokenAmount', 'amount']);
        final n = amount is String ? BigInt.tryParse(amount) : null;
        if (owner is! String || mint is! String || n == null) continue;
        tokens['$owner:$mint'] = (tokens['$owner:$mint'] ?? BigInt.zero) + (sign > 0 ? n : -n);
      }
    }

    add(meta['preTokenBalances'], -1);
    add(meta['postTokenBalances'], 1);
    return SolMoves(ok: meta['err'] == null, sol: sol, tokens: tokens);
  }

  /// Whether the Solana transfer [signature] is finalized: past where the network could ever take it back.
  Future<bool> solFinal(String signature) async {
    final v = _dig(await call('getSignatureStatuses', [
      [signature],
    ]), ['value']);
    final first = v is List && v.isNotEmpty ? v.first : null;
    return first is Map && first['confirmationStatus'] == 'finalized';
  }

  static Object? _dig(Object? j, List<String> path) {
    var at = j;
    for (final k in path) {
      if (at is! Map) return null;
      at = at[k];
    }
    return at;
  }

  /// The relay chains are asked through: the one in use, by its hub's address. A test sets its own.
  static String Function() relayHub = () => Net.instance.hubUrl;

  /// Where the relay in use asks [server] for this device: its `/chain?u=<server>`. Null where the relay isn't reached
  /// the way a page is (one hosted in an app).
  static Uri? viaRelay(Uri server) => relayHttpAt(relayHub(), '/chain', query: {'u': server.toString()});

  /// The app's own way to a chain's server: through the relay ([viaRelay]), ten seconds to connect, and no more than
  /// 256 KB read of an answer. An answer the relay didn't say it passed on (`x-relay-pass: chain`) is none.
  static Future<({int status, String body})> _http(Uri url, String body) async {
    const most = 256 * 1024;
    final via = viaRelay(url);
    if (via == null) throw const RpcError('no relay to ask through');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.postUrl(via);
      req.headers.set('content-type', 'application/json');
      final bytes = utf8.encode(body);
      req.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close();
      if (res.headers.value(relayPassHeader) != 'chain') {
        await res.drain<void>().catchError((_) {});
        throw const RpcError('a relay that doesn\'t ask chains');
      }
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
