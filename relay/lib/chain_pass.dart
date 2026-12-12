/// A wallet's questions to a chain's public servers, passed on (Matt, 2026-12-04: "Close the three leaks"), so those
/// servers see the relay's address and not the device's. Before this the app asked them itself (lib/wallet/rpc.dart in
/// the app): each one saw the device's network address beside the wallet address or transfer it asked about, which
/// ties a person's address to their wallet.
///
/// `POST /chain?u=<server>`: one JSON-RPC request (`{"jsonrpc": "2.0", "id", "method", "params"}`), at most 64 KB, sent
/// on to the server named, which must be one of [hosts] (https, port 443, nothing after the path), and only for a
/// method the app asks ([methods]); the server's status and answer (at most 512 KB) come back. Nothing else of the
/// request goes on (pass_on.dart). Never from a browser: the app reads chains only where it runs on a device.
///
/// `GHOST_CHAIN=off` passes none on; `GHOST_CHAIN_HOSTS`, host names with commas between, is the list in place of
/// [defaultHosts].
library;

import 'dart:convert';
import 'dart:io';

import 'hub.dart';
import 'pass_on.dart';

class ChainPass {
  ChainPass({Set<String>? hosts, PassSend? send, DateTime Function()? now})
      : hosts = hosts ?? defaultHosts,
        _on = PassOn(what: 'chain', mostIn: 64 * 1024, mostOut: 512 * 1024, mostAMinute: 120, mostAtOnce: 32, send: send, now: now);

  /// The chains' servers the app asks (lib/wallet/chains.dart in the app, WalletChain.rpc): Ethereum's, Monad's,
  /// Base's and Solana's; and Monad's test network, where the app's built-in wallet and Stardust are for now
  /// (OwnChain in the app's lib/wallet/chains.dart).
  static const defaultHosts = {
    'ethereum-rpc.publicnode.com',
    'eth.drpc.org',
    'mainnet.gateway.tenderly.co',
    'rpc.monad.xyz',
    'rpc1.monad.xyz',
    'rpc3.monad.xyz',
    'testnet-rpc.monad.xyz',
    'mainnet.base.org',
    'base-rpc.publicnode.com',
    'base.drpc.org',
    'api.mainnet-beta.solana.com',
    'solana-rpc.publicnode.com',
  };

  /// What the app asks a chain (lib/wallet/rpc.dart in the app), and nothing else: a transfer, its receipt and trace,
  /// a balance, a contract's code or a read of it, the latest block; and on Solana, a signed transfer sent
  /// (`sendTransaction`, which only the person's own wallet can sign). The app's built-in wallet (Matt, 2026-12-08:
  /// "generate a wallet from our account") signs its own Monad transfers, so it asks for what making one takes: its
  /// next nonce, the latest block's base fee, the tip, the gas, and the signed transfer sent.
  static const methods = {
    'eth_blockNumber',
    'eth_call',
    'eth_getBalance',
    'eth_getCode',
    'eth_getTransactionByHash',
    'eth_getTransactionReceipt',
    'debug_traceTransaction',
    'eth_getTransactionCount',
    'eth_getBlockByNumber',
    'eth_maxPriorityFeePerGas',
    'eth_estimateGas',
    'eth_sendRawTransaction',
    'getAccountInfo',
    'getBalance',
    'getLatestBlockhash',
    'getSignatureStatuses',
    'getTransaction',
    'sendTransaction',
  };

  /// The servers passed on to, by host name.
  final Set<String> hosts;

  final PassOn _on;

  /// From the relay's environment: null where `GHOST_CHAIN=off`.
  static ChainPass? fromEnvironment(Map<String, String> env) {
    if ((env['GHOST_CHAIN'] ?? '').trim().toLowerCase() == 'off') return null;
    final named = {for (final h in (env['GHOST_CHAIN_HOSTS'] ?? '').split(',')) if (h.trim().isNotEmpty) h.trim().toLowerCase()};
    return ChainPass(hosts: named.isEmpty ? null : named);
  }

  /// Serves [request], whose path is `/chain`.
  Future<void> handle(HttpRequest request) async {
    if (request.method != 'POST') return _on.refuse(request, HttpStatus.methodNotAllowed);
    final to = serverOf(request.uri.queryParameters['u']);
    if (to == null) return _on.refuse(request, HttpStatus.badRequest);
    if (!_on.mayAsk(Hub.clientOf(request.connectionInfo?.remoteAddress, request.headers.value('x-forwarded-for')))) return _on.refuse(request, HttpStatus.tooManyRequests);
    final body = await _on.bodyOf(request);
    if (body == null) return _on.refuse(request, HttpStatus.requestEntityTooLarge);
    if (!askOk(body)) return _on.refuse(request, HttpStatus.badRequest);
    return _on.pass(request, to, body, place: Hub.placeOf(Hub.clientOf(request.connectionInfo?.remoteAddress, request.headers.value('x-forwarded-for'))));
  }

  /// The server [u] names, where it is one passed on to: https, one of [hosts], port 443, no name and password, no
  /// query or fragment. Null otherwise.
  Uri? serverOf(String? u) {
    final url = Uri.tryParse(u ?? '');
    if (url == null || url.scheme != 'https' || url.userInfo.isNotEmpty || url.port != 443) return null;
    if (url.hasQuery || url.hasFragment || u!.length > 512) return null;
    return hosts.contains(url.host.toLowerCase()) ? url : null;
  }

  /// Whether [body] is one JSON-RPC 2.0 request for a method passed on ([methods]).
  static bool askOk(List<int> body) {
    Object? j;
    try {
      j = jsonDecode(utf8.decode(body));
    } catch (_) {
      return false;
    }
    return j is Map && j['jsonrpc'] == '2.0' && methods.contains(j['method']) && (j['params'] == null || j['params'] is List || j['params'] is Map);
  }
}
