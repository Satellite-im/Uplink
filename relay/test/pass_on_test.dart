import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ghost_relay/chain_pass.dart';
import 'package:ghost_relay/pass_on.dart';
import 'package:ghost_relay/relay.dart';
import 'package:ghost_relay/usage_pass.dart';
import 'package:test/test.dart';

/// What the app asks of others, passed on by the relay so they see its address and not the device's (Matt,
/// 2026-12-04: "Close the three leaks"): usage events to PostHog (lib/usage_pass.dart) and a wallet's questions to a
/// chain's public servers (lib/chain_pass.dart), each only to the services named, with nothing of the asker's.
void main() {
  late Relay relay;
  late int port;
  final sent = <({Uri to, String body})>[];
  var answer = (status: 200, type: 'application/json', body: Uint8List.fromList(utf8.encode('{"status":1}')));

  Future<Passed?> send(Uri to, Uint8List body, int most) async {
    sent.add((to: to, body: utf8.decode(body)));
    return answer.body.length > most ? null : answer;
  }

  setUp(() async {
    sent.clear();
    answer = (status: 200, type: 'application/json', body: Uint8List.fromList(utf8.encode('{"status":1}')));
    relay = Relay(
      usage: UsagePass(send: send),
      chain: ChainPass(send: send),
      appOrigin: 'https://app.example',
    );
    port = await relay.start(port: 0);
  });

  tearDown(() => relay.stop());

  Future<({int status, String body, String? pass, Map<String, String> headers})> post(String path, String body, {Map<String, String>? query, String? origin, String method = 'POST'}) async {
    final c = HttpClient();
    try {
      final req = await c.openUrl(method, Uri.parse('http://127.0.0.1:$port$path').replace(queryParameters: query));
      req.headers.set('content-type', 'application/json');
      req.headers.set('user-agent', 'Uplink/0.13.14 (a phone of mine)');
      req.headers.set('x-forwarded-for', '203.0.113.7');
      if (origin != null) req.headers.set('origin', origin);
      req.add(utf8.encode(body));
      final res = await req.close();
      final got = await utf8.decodeStream(res);
      final headers = <String, String>{};
      res.headers.forEach((k, v) => headers[k] = v.join(','));
      return (status: res.statusCode, body: got, pass: res.headers.value(passHeader), headers: headers);
    } finally {
      c.close(force: true);
    }
  }

  final batch = jsonEncode({
    'api_key': 'phc_${'a' * 40}',
    'batch': [
      {'event': 'app_opened', 'properties': {'platform': 'macos'}},
    ],
  });

  group('usage events', () {
    test('a batch goes on to PostHog\'s /batch/ as it came, and PostHog\'s answer comes back, said to be passed on', () async {
      final r = await post('/usage', batch);
      expect(r.status, 200);
      expect(r.body, '{"status":1}');
      expect(r.pass, 'usage');
      expect(sent.single.to.toString(), 'https://us.i.posthog.com/batch/');
      expect(sent.single.body, batch);
    });

    test('PostHog\'s refusal comes back as it was', () async {
      answer = (status: 400, type: 'application/json', body: Uint8List.fromList(utf8.encode('{"type":"validation_error"}')));
      final r = await post('/usage', batch);
      expect(r.status, 400);
      expect(r.pass, 'usage');
    });

    test('nothing that isn\'t a batch for a PostHog project goes on', () async {
      for (final body in ['not json', '[]', jsonEncode({'batch': []}), jsonEncode({'api_key': 'phc_short', 'batch': []}), jsonEncode({'api_key': 'phc_${'a' * 40}', 'batch': 'x'})]) {
        final r = await post('/usage', body);
        expect(r.status, 400, reason: body);
        expect(r.pass, 'usage');
      }
      expect(sent, isEmpty);
    });

    test('only a POST, and nothing longer than a megabyte', () async {
      expect((await post('/usage', batch, method: 'PUT')).status, 405);
      final huge = jsonEncode({'api_key': 'phc_${'a' * 40}', 'batch': ['x' * (1 << 20)]});
      expect((await post('/usage', huge)).status, 413);
      expect(sent, isEmpty);
    });

    test('a relay told which projects passes on only theirs', () async {
      await relay.stop();
      relay = Relay(usage: UsagePass(keys: {'phc_${'b' * 40}'}, send: send));
      port = await relay.start(port: 0);
      expect((await post('/usage', batch)).status, 400);
      expect((await post('/usage', batch.replaceAll('a' * 40, 'b' * 40))).status, 200);
      expect(sent, hasLength(1));
    });

    test('the app\'s page may send them from its own address, and read that they were passed on', () async {
      final r = await post('/usage', batch, origin: 'https://app.example');
      expect(r.headers['access-control-allow-origin'], 'https://app.example');
      expect(r.headers['access-control-expose-headers'], passHeader);
      final other = await post('/usage', batch, origin: 'https://elsewhere.example');
      expect(other.headers['access-control-allow-origin'], isNull);
    });

    test('a place asking too often is told to wait', () async {
      for (var i = 0; i < 120; i++) {
        expect((await post('/usage', batch)).status, 200);
      }
      expect((await post('/usage', batch)).status, 429);
    });

    test('from the environment: off, another PostHog, named projects', () {
      expect(UsagePass.fromEnvironment({'GHOST_USAGE': 'off'}), isNull);
      expect(UsagePass.fromEnvironment({})!.host, 'https://us.i.posthog.com');
      expect(UsagePass.fromEnvironment({'GHOST_USAGE_HOST': 'https://eu.i.posthog.com/'})!.host, 'https://eu.i.posthog.com');
      expect(UsagePass.fromEnvironment({'GHOST_USAGE_HOST': 'http://plain.example'}), isNull);
      expect(UsagePass.fromEnvironment({'GHOST_USAGE_KEYS': 'phc_1, phc_2'})!.keys, {'phc_1', 'phc_2'});
    });
  });

  group('a chain\'s servers', () {
    String ask(String method, [List<Object?> params = const []]) => jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params});

    test('a question the app asks goes on to the chain server named, and its answer comes back', () async {
      answer = (status: 200, type: 'application/json', body: Uint8List.fromList(utf8.encode('{"jsonrpc":"2.0","id":1,"result":"0x10"}')));
      final r = await post('/chain', ask('eth_blockNumber'), query: {'u': 'https://ethereum-rpc.publicnode.com'});
      expect(r.status, 200);
      expect(r.pass, 'chain');
      expect(jsonDecode(r.body)['result'], '0x10');
      expect(sent.single.to.toString(), 'https://ethereum-rpc.publicnode.com');
      expect(sent.single.body, ask('eth_blockNumber'));
    });

    test('only to the chains\' own servers: no other host, no plain http, no other port, no query', () async {
      for (final u in [
        'https://evil.example',
        'http://ethereum-rpc.publicnode.com',
        'https://ethereum-rpc.publicnode.com:8443',
        'https://user:pw@ethereum-rpc.publicnode.com',
        'https://ethereum-rpc.publicnode.com/?key=1',
        'https://127.0.0.1',
        '',
      ]) {
        final r = await post('/chain', ask('eth_blockNumber'), query: {'u': u});
        expect(r.status, 400, reason: u);
      }
      expect(sent, isEmpty);
    });

    test('only what the app asks: no other method, no batch, nothing that isn\'t JSON-RPC 2.0', () async {
      const at = {'u': 'https://api.mainnet-beta.solana.com'};
      for (final body in [
        ask('eth_sign', ['0x00', '0x00']),
        ask('admin_peers'),
        jsonEncode([jsonDecode(ask('getBalance'))]),
        jsonEncode({'jsonrpc': '1.0', 'id': 1, 'method': 'getBalance', 'params': []}),
        'nope',
      ]) {
        expect((await post('/chain', body, query: at)).status, 400, reason: body);
      }
      expect(sent, isEmpty);
      expect((await post('/chain', ask('getBalance', ['addr']), query: at)).status, 200);
      expect((await post('/chain', ask('sendTransaction', ['base64']), query: at)).status, 200);
      // The app's built-in wallet signs its own Monad transfers (testnet for now) and sends them signed.
      const testnet = {'u': 'https://testnet-rpc.monad.xyz'};
      for (final m in ['eth_getTransactionCount', 'eth_getBlockByNumber', 'eth_maxPriorityFeePerGas', 'eth_estimateGas', 'eth_sendRawTransaction']) {
        expect((await post('/chain', ask(m, []), query: testnet)).status, 200, reason: m);
      }
    });

    test('a server that can\'t be reached, or answers too much, is a 502 the app moves on from', () async {
      answer = (status: 200, type: 'application/json', body: Uint8List(600 * 1024));
      final r = await post('/chain', ask('getTransaction', ['sig']), query: {'u': 'https://solana-rpc.publicnode.com'});
      expect(r.status, 502);
      expect(r.pass, 'chain');
    });

    test('never from a browser\'s page: no cross-origin answer', () async {
      final r = await post('/chain', ask('eth_blockNumber'), query: {'u': 'https://eth.drpc.org'}, origin: 'https://app.example');
      expect(r.headers['access-control-allow-origin'], isNull);
    });

    test('from the environment: off, or a list of servers of the keeper\'s own', () {
      expect(ChainPass.fromEnvironment({'GHOST_CHAIN': 'off'}), isNull);
      expect(ChainPass.fromEnvironment({})!.hosts, ChainPass.defaultHosts);
      expect(ChainPass.fromEnvironment({'GHOST_CHAIN_HOSTS': 'Rpc.Example.org, other.example'})!.hosts, {'rpc.example.org', 'other.example'});
    });
  });

  test('a relay with neither answers as before: its name, and nothing said to be passed on', () async {
    await relay.stop();
    relay = Relay();
    port = await relay.start(port: 0);
    final r = await post('/usage', batch);
    expect(r.status, 200);
    expect(r.pass, isNull);
  });
}
