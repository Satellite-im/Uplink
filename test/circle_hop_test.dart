import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/tunnel/circle_hop.dart';

/// Reaching a circle relay through a hop (lib/net/tunnel/circle_hop.dart; docs/CIRCLE_RELAYS.md, section 4): the hop
/// picked among the circle's other relays, an official relay where there aren't enough or Tor is on, and the bridge
/// that carries the routes' connections through it.
void main() {
  final a = 'a' * 32, b = 'b' * 32, c = 'c' * 32;

  group('which hop', () {
    test('one of the circle\'s other relays at random, never the one it goes to', () {
      final relays = [CircleRelayWay(name: a, address: 'wss://a.example/hub'), CircleRelayWay(name: b, address: 'wss://b.example:8443/hub'), CircleRelayWay(name: c)];
      final hosts = <String>{};
      for (var seed = 0; seed < 40; seed++) {
        final u = CircleHop.pick(target: a, relays: relays, official: 'satellite.im', random: Random(seed));
        expect(u.queryParameters, {'relay': a}, reason: 'the hop is told the relay, never the circle');
        hosts.add(u.authority);
      }
      expect(hosts, {'b.example:8443'}, reason: 'c has no address to dial, and a is where it goes');
    });

    test('an official relay where the circle has fewer than two, none of the others can be dialled, or Tor is on', () {
      final one = [CircleRelayWay(name: a, address: 'wss://a.example/hub')];
      final undialled = [CircleRelayWay(name: a), CircleRelayWay(name: b, address: 'ghost-relay://$b?n=abc')];
      final two = [CircleRelayWay(name: a), CircleRelayWay(name: b, address: 'wss://b.example/hub')];
      expect(CircleHop.pick(target: a, relays: one, official: 'nyc.deepspaceshipping.co').toString(), 'wss://nyc.deepspaceshipping.co/hop?relay=$a');
      expect(CircleHop.pick(target: a, relays: undialled, official: 'satellite.im').host, 'satellite.im');
      expect(CircleHop.pick(target: a, relays: two, official: 'satellite.im', tor: true).host, 'satellite.im');
      expect(CircleHop.pick(target: a, relays: two, official: 'satellite.im').host, 'b.example');
      // The official relay the circle relay stays linked to, where its address says.
      final linked = [CircleRelayWay(name: a, address: 'ghost-relay://$a?via=${Uri.encodeQueryComponent('wss://sea.deepspaceshipping.co/hub')}')];
      expect(CircleHop.pick(target: a, relays: linked, official: 'satellite.im').host, 'sea.deepspaceshipping.co');
    });

    test('until the circle relay list is wired in, a circle has none', () {
      expect(CircleHop.relaysOf(Object()), isEmpty);
    });
  });

  test('the bridge carries each connection to the hop as bytes, both ways', () async {
    // The hop: a WebSocket that says back what it hears, upper-cased, and remembers where it was asked to go.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final asked = <String>[];
    server.listen((req) async {
      asked.add(req.uri.queryParameters['relay'] ?? '');
      final ws = await WebSocketTransformer.upgrade(req);
      ws.listen((m) => ws.add(utf8.encode(utf8.decode(m as List<int>).toUpperCase())));
    });
    final hop = CircleHop.pick(target: a, relays: const [], official: '127.0.0.1:${server.port}');
    final bridge = await CircleHopBridge.open(hop, dial: (u) => WebSocket.connect(u.replace(scheme: 'ws').toString()));
    expect(bridge.hub.host, '127.0.0.1');
    final s = await Socket.connect(InternetAddress.loopbackIPv4, bridge.hub.port);
    final back = StreamIterator(s);
    s.add(utf8.encode('hello'));
    expect(await back.moveNext().timeout(const Duration(seconds: 5)), isTrue);
    expect(utf8.decode(back.current), 'HELLO');
    expect(asked, [a]);
    s.destroy();
    await bridge.close();
    await server.close(force: true);
  });
}
