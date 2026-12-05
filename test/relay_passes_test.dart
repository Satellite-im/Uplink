import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/analytics/analytics.dart';
import 'package:ghost_messaging/net/relay_web.dart';
import 'package:ghost_messaging/plugins/embeds.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/rpc.dart';

/// Usage events and a wallet's questions go through the relay in use, never straight to PostHog or a chain's servers,
/// so those see the relay's address and not the device's (Matt, 2026-12-04: "Close the three leaks";
/// lib/analytics/analytics.dart, lib/wallet/rpc.dart, relay/lib/usage_pass.dart and chain_pass.dart).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    Analytics.relayHub = () => 'wss://gogho.st/hub';
    ChainRpc.relayHub = () => 'wss://gogho.st/hub';
    ChainRpc.forget();
  });

  test('the relay\'s own address beside its hub, for plain requests', () {
    expect(relayHttpAt('wss://gogho.st/hub', '/usage').toString(), 'https://gogho.st/usage');
    expect(relayHttpAt('ws://127.0.0.1:8787/hub', '/chain', query: {'u': 'https://eth.drpc.org'}).toString(), 'http://127.0.0.1:8787/chain?u=https%3A%2F%2Feth.drpc.org');
    expect(relayHttpAt('wss://relay.example/ghost/hub', '/peek').toString(), 'https://relay.example/ghost/peek');
    expect(relayHttpAt('lan://hosted', '/usage'), isNull);
    expect(relayHttpAt('', '/usage'), isNull);
    // Link previews find it the same way as before.
    Embeds.relayHub = () => 'wss://gogho.st/hub';
    expect(Embeds.through('https://example.com/a').toString(), 'https://gogho.st/peek?u=https%3A%2F%2Fexample.com%2Fa');
  });

  group('usage events', () {
    test('go to the relay in use, never to PostHog\'s own address', () {
      Analytics.relayHub = () => 'wss://relay.example/hub';
      expect(Analytics.usageUrl.toString(), 'https://relay.example/usage');
      Analytics.relayHub = () => 'lan://hosted';
      expect(Analytics.usageUrl, isNull);
    });

    test('an answer the relay didn\'t say it passed on is kept and tried again, PostHog\'s refusal is dropped', () {
      // A relay from before answers 200 with its own name; a web server in front of one without the route, 404.
      expect(() => Analytics.judge(200, passed: null), throwsA(isA<HttpException>()));
      expect(() => Analytics.judge(404, passed: null), throwsA(isA<HttpException>()));
      Analytics.judge(200);
      expect(() => Analytics.judge(400), throwsA(isNot(isA<HttpException>())));
      expect(() => Analytics.judge(503), throwsA(isA<HttpException>()));
    });
  });

  group('a wallet\'s questions', () {
    test('go to the relay\'s /chain, naming the chain\'s server', () {
      expect(ChainRpc.viaRelay(Uri.parse('https://ethereum-rpc.publicnode.com')).toString(), 'https://gogho.st/chain?u=https%3A%2F%2Fethereum-rpc.publicnode.com');
      ChainRpc.relayHub = () => 'lan://hosted';
      expect(ChainRpc.viaRelay(Uri.parse('https://eth.drpc.org')), isNull);
    });

    test('the app\'s own sender asks the relay, and believes only an answer it says it passed on', () async {
      final asked = <({String path, String? u, String body})>[];
      var pass = true;
      final relay = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      relay.listen((r) async {
        asked.add((path: r.uri.path, u: r.uri.queryParameters['u'], body: await utf8.decodeStream(r)));
        if (pass) r.response.headers.set(relayPassHeader, 'chain');
        r.response.headers.contentType = ContentType.json;
        r.response.write(pass ? '{"jsonrpc":"2.0","id":1,"result":"0x2a"}' : 'Ghost Messaging relay\n');
        await r.response.close();
      });
      addTearDown(() => relay.close(force: true));
      ChainRpc.relayHub = () => 'ws://127.0.0.1:${relay.port}/hub';

      // The test binding answers every HttpClient 400 by itself: this one speaks to the stand-in relay for real.
      await HttpOverrides.runWithHttpOverrides(() async {
        final eth = WalletChain.all.firstWhere((c) => c.name == 'Ethereum');
        expect(await ChainRpc(eth).call('eth_blockNumber', const []), '0x2a');
        expect(asked.single.path, '/chain');
        expect(asked.single.u, eth.rpc.first);
        expect(jsonDecode(asked.single.body)['method'], 'eth_blockNumber');

        // A relay from before: every server "fails", and nothing is asked anywhere else.
        pass = false;
        asked.clear();
        await expectLater(ChainRpc(eth).call('eth_blockNumber', const []), throwsA(isA<RpcError>()));
        expect(asked.map((a) => a.u), eth.rpc);
        expect(asked.every((a) => a.path == '/chain'), isTrue);
      }, _RealHttp());
    });

    test('no relay to ask through: nothing is asked at all', () async {
      ChainRpc.relayHub = () => 'lan://hosted';
      final eth = WalletChain.all.firstWhere((c) => c.name == 'Ethereum');
      await expectLater(ChainRpc(eth).call('eth_blockNumber', const []), throwsA(isA<RpcError>()));
    });
  });
}

/// HttpClient as dart:io makes it, in place of the test binding's.
class _RealHttp extends HttpOverrides {}
