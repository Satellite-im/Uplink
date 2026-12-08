import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ghost_relay/place.dart';
import 'package:ghost_relay/hop.dart';
import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/relay.dart';
import 'package:test/test.dart';

/// A hop (lib/hop.dart; Matt, 2026-12-04: "also enable both the relay hop AND an option for Tor"): an app's
/// connection carried on to another relay, byte for byte, only to the relays on the keeper's list, on the public
/// internet, on their own port.
void main() {
  late ServerSocket far;
  late Relay relay;
  late int port;
  final heard = <List<int>>[];

  Future<void> startRelay(Hop hop) async {
    relay = Relay(hop: hop);
    port = await relay.start(port: 0);
  }

  setUp(() async {
    heard.clear();
    // The relay a hop goes to: here, something that says back what it hears, upper-cased.
    far = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    far.listen((s) {
      s.listen((b) {
        heard.add(b);
        s.add(utf8.encode(utf8.decode(b).toUpperCase()));
      }, onDone: () => s.close());
    });
    await startRelay(Hop(to: {'relay.test'}, lookup: (_) async => [InternetAddress.loopbackIPv4], port: far.port, allowPrivate: true));
  });

  tearDown(() async {
    await relay.stop();
    await far.close();
  });

  Future<WebSocket> open(String to) => WebSocket.connect('ws://127.0.0.1:$port/hop?to=$to');

  /// The status a WebSocket's request for a hop to [to] is answered with: 101 where it is opened.
  Future<int> refusal(String to) async {
    final c = HttpClient();
    try {
      final req = await c.getUrl(Uri.parse('http://127.0.0.1:$port/hop?to=$to'));
      req.headers
        ..set('connection', 'Upgrade')
        ..set('upgrade', 'websocket')
        ..set('sec-websocket-version', '13')
        ..set('sec-websocket-key', base64Encode(List.filled(16, 7)));
      final res = await req.close();
      return res.statusCode;
    } finally {
      c.close(force: true);
    }
  }

  test('what it goes to, asked plainly', () async {
    final c = HttpClient();
    final res = await (await c.getUrl(Uri.parse('http://127.0.0.1:$port/hop'))).close();
    expect(res.statusCode, 200);
    expect(jsonDecode(await utf8.decodeStream(res)), {'hop': true, 'to': ['relay.test']});
    c.close();
  });

  test('bytes go on to the relay named and its bytes come back, as they are', () async {
    final ws = await open('relay.test');
    final back = StreamIterator(ws);
    ws.add(utf8.encode('hello'));
    expect(await back.moveNext(), isTrue);
    expect(utf8.decode(back.current as List<int>), 'HELLO');
    ws.add(utf8.encode('again'));
    expect(await back.moveNext(), isTrue);
    expect(utf8.decode(back.current as List<int>), 'AGAIN');
    expect(heard.map(utf8.decode), ['hello', 'again']);
    await ws.close();
  });

  test('two hops: refused unless a second can be had, never made a single one; carried by the second where it can', () async {
    expect(await refusal('relay.test&hops=2'), 503);
    expect(await refusal('relay.test&hops=3'), 400);
    expect(heard, isEmpty);
    final asked = <String>[];
    relay.hop!.secondHop = (host, ws) async {
      asked.add(host);
      ws.add(utf8.encode('second'));
      await ws.close();
      return true;
    };
    final ws = await open('relay.test&hops=2');
    expect(utf8.decode(await ws.first as List<int>), 'second');
    expect(asked, ['relay.test']);
    expect(heard, isEmpty, reason: 'nothing went straight to the relay');
  });

  test('only to a relay on the list', () async {
    expect(await refusal('elsewhere.example'), 403);
    expect(await refusal(''), 403);
    expect(heard, isEmpty);
  });

  test('never into a private network, whatever the name says', () async {
    await relay.stop();
    await startRelay(Hop(to: {'relay.test'}, lookup: (_) async => [InternetAddress.loopbackIPv4], port: far.port));
    expect(await refusal('relay.test'), 502);
    await relay.stop();
    await startRelay(Hop(to: {'relay.test'}, lookup: (_) async => [InternetAddress('8.8.8.8'), InternetAddress('10.0.0.1')], port: far.port));
    expect(await refusal('relay.test'), 502);
  });

  test('text has no place on a hop: it ends it', () async {
    final ws = await open('relay.test');
    ws.add('not bytes');
    await ws.drain<void>().timeout(const Duration(seconds: 5));
    expect(heard, isEmpty);
  });

  test('one place may have so many open at once', () async {
    final open16 = [for (var i = 0; i < Hop.mostEach; i++) await open('relay.test')];
    expect(await refusal('relay.test'), 429);
    await open16.first.close();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final again = await open('relay.test');
    for (final ws in [...open16.skip(1), again]) {
      await ws.close();
    }
  });

  test('one that carries nothing for a while is closed', () async {
    await relay.stop();
    await startRelay(Hop(to: {'relay.test'}, lookup: (_) async => [InternetAddress.loopbackIPv4], port: far.port, allowPrivate: true, idle: const Duration(seconds: 1)));
    final ws = await open('relay.test');
    await ws.drain<void>().timeout(const Duration(seconds: 5));
  });

  test('from the environment: off unless switched on, Uplink\'s own relay by both its names unless told where', () {
    expect(Hop.fromEnvironment({}), isNull);
    expect(Hop.fromEnvironment({'GHOST_HOP': 'on'})!.to, {'satellite.im', 'gogho.st'});
    expect(Hop.fromEnvironment({'GHOST_HOP': 'on', 'GHOST_HOP_TO': 'Gogho.st, relay.example'})!.to, {'gogho.st', 'relay.example'});
  });

  test('a relay that carries hops, or has an onion address, says so as it greets', () async {
    await relay.stop();
    final onion = '${'a' * 56}.onion';
    relay = Relay(hub: Hub(hops: true, onion: onion), hop: Hop());
    port = await relay.start(port: 0);
    final ws = await WebSocket.connect('ws://127.0.0.1:$port/hub');
    final hello = jsonDecode(await ws.first as String) as Map;
    expect(hello['hop'], isTrue);
    expect(hello['onion'], onion);
    expect(hello.containsKey('place'), isFalse, reason: 'no place said where its keeper says none');
    await ws.close();
  });

  test('a relay whose keeper says where it is says so as it greets', () async {
    await relay.stop();
    final place = RelayPlace.fromEnvironment({'GHOST_PLACE': ' Bend, Oregon ', 'GHOST_PLACE_AT': '44.06, -121.31'});
    expect(place?.city, 'Bend, Oregon');
    relay = Relay(hub: Hub(place: place), hop: Hop());
    port = await relay.start(port: 0);
    final ws = await WebSocket.connect('ws://127.0.0.1:$port/hub');
    final hello = jsonDecode(await ws.first as String) as Map;
    expect(hello['place'], {'city': 'Bend, Oregon', 'lat': 44.06, 'lon': -121.31});
    await ws.close();
    // Half a place, or one off the Earth, is none.
    expect(RelayPlace.fromEnvironment({'GHOST_PLACE': 'Bend'}), isNull);
    expect(RelayPlace.fromEnvironment({'GHOST_PLACE': 'Bend', 'GHOST_PLACE_AT': '44.06'}), isNull);
    expect(RelayPlace.fromEnvironment({'GHOST_PLACE': 'Bend', 'GHOST_PLACE_AT': '95,10'}), isNull);
    expect(RelayPlace.fromEnvironment({'GHOST_PLACE_AT': '44.06,-121.31'}), isNull);
  });
}
