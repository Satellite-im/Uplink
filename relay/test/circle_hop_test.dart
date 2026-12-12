import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ghost_relay/circle_link.dart';
import 'package:ghost_relay/hop.dart';
import 'package:ghost_relay/hop_link.dart';
import 'package:ghost_relay/relay.dart';
import 'package:test/test.dart';

import 'fed_support.dart';

/// Hops that reach a circle relay with no address (lib/hop_link.dart, lib/hop.dart; docs/CIRCLE_RELAYS.md in the app,
/// section 4): an app opens `/hop?relay=<name>` at an official relay, which carries it over the link the circle relay
/// keeps with it; the host opens no port. A circle relay carries hops on to another circle relay of the same circles
/// through the official relay. Neither end sees the other's address, and the hop is never told the circle.
///
/// The relays' links are the made-up internet's (fed_support.dart); the app's connections are real sockets on this
/// machine.
void main() {
  late FakeNet net;
  late Directory dir;
  final started = <Relay>[];
  final bridges = <ServerSocket>[];

  setUp(() {
    net = FakeNet()..anyOwner = 'a' * 32;
    dir = Directory.systemTemp.createTempSync('circle_hop_test');
  });
  tearDown(() async {
    for (final b in bridges) {
      await b.close();
    }
    bridges.clear();
    for (final r in started) {
      await r.stop();
    }
    started.clear();
    dir.deleteSync(recursive: true);
  });

  String room(String c) => c * 64;
  Map<String, Object?> grant(String relay, String roomHash) => {
        't': 'relay-grant',
        'v': 1,
        'relay': relay,
        'room': roomHash,
        'owner': 'a' * 32,
        'disk': 1 << 30,
        'up': 0,
        'down': 0,
        'until': net.clock.add(const Duration(days: 90)).millisecondsSinceEpoch,
        'by': 'a' * 32,
        'key': '02${'b' * 64}',
        'roster': '',
        'addr': 'ghost-relay://$relay?via=${Uri.encodeQueryComponent('wss://o.test/hub')}',
        'sig': 'c2ln',
      };

  /// [relay]'s hub served on this machine, with `/hop` reaching circle relays through its federation; its port.
  Future<int> serve(TestRelay relay) async {
    final hop = Hop(to: const {})..toRelay = relay.fed.hopTo;
    final r = Relay(hub: relay.hub, hop: hop);
    started.add(r);
    final port = await r.start(port: 0);
    // A hop that reaches it over a link is a connection to its own hub (bin/relay.dart does the same).
    relay.fed.hopHere = () async {
      final s = await Socket.connect(InternetAddress.loopbackIPv4, port);
      return StreamPipe(s, s, () async => s.destroy());
    };
    return port;
  }

  /// A circle relay with no address in [rooms], linked through [official].
  Future<TestRelay> circleRelay(String host, TestRelay official, List<String> rooms, {required int seed}) async {
    final c = TestRelay(net, host, seed: seed, public: false, via: official.url, grantsFile: '${dir.path}/$host.json');
    File('${dir.path}/$host.json').writeAsStringSync(jsonEncode({'grants': [for (final r in rooms) grant(c.id, r)]}));
    await net.pass(const Duration(seconds: 11));
    await net.pass(const Duration(seconds: 10));
    return c;
  }

  /// What the app does (lib/net/tunnel/circle_hop.dart): a port on this machine whose every connection is carried as
  /// bytes over a WebSocket to [hop]; the bytes it read from each connection are kept in [sent].
  Future<int> bridge(Uri hop, List<int> sent) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    bridges.add(server);
    server.listen((app) async {
      final WebSocket ws;
      try {
        ws = await WebSocket.connect('$hop');
      } catch (_) {
        app.destroy();
        return;
      }
      app.listen((b) {
        sent.addAll(b);
        ws.add(b);
      }, onDone: () => ws.close());
      ws.listen((m) {
        if (m is List<int>) app.add(m);
      }, onDone: () => app.destroy());
    });
    return server.port;
  }

  /// A hub's hello through [port]: what the hub said first.
  Future<Map> helloThrough(int port) async {
    final ws = await WebSocket.connect('ws://127.0.0.1:$port/hub');
    final first = await ws.first.timeout(const Duration(seconds: 5));
    await ws.close();
    return jsonDecode(first as String) as Map;
  }

  test('an app reaches a circle relay with no address through an official relay, over the link it keeps', () async {
    final o = TestRelay(net, 'o.test', seed: 1, circles: true, grantCheck: shapeOnlyGrants);
    final oPort = await serve(o);
    final c = await circleRelay('c.test', o, [room('1')], seed: 7);
    await serve(c);
    final sent = <int>[];
    final through = await bridge(Uri.parse('ws://127.0.0.1:$oPort/hop?relay=${c.id}'), sent);
    final hello = await helloThrough(through);
    expect((hello['relay'] as Map)['id'], c.id, reason: 'the circle relay\'s own hub answered');
    expect((hello['relay'] as Map).containsKey('url'), isFalse, reason: 'it has no address, and says none');
    expect(o.fed.hops.carried, 1);
  });

  test('neither end sees the other\'s address: the circle relay is told only that a hop opened, and gets the app\'s bytes as they were', () async {
    final o = TestRelay(net, 'o.test', seed: 1, circles: true, grantCheck: shapeOnlyGrants);
    final oPort = await serve(o);
    final c = await circleRelay('c.test', o, [room('1')], seed: 7);
    await serve(c);
    final sent = <int>[];
    final through = await bridge(Uri.parse('ws://127.0.0.1:$oPort/hop?relay=${c.id}'), sent);
    await helloThrough(through);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    // Everything the official relay said to the circle relay over the link since it was made.
    final heard = net.made[o.url]!.last.heard;
    final opens = heard.whereType<Map>().where((m) => m['t'] == 'hop-open').toList();
    expect(opens.single.keys.toSet(), {'t', 'h'}, reason: 'no address, no circle, nobody\'s name');
    final carried = [for (final f in heard.whereType<List<int>>()) if (f[0] == HopLinks.hopData) ...f.sublist(5)];
    expect(carried, sent, reason: 'nothing was added on the way: no X-Forwarded-For, no address');
    expect(utf8.decode(sent, allowMalformed: true), isNot(contains('X-Forwarded-For')));
  });

  test('the link lost and dialled again (behind CGNAT), hops reach the circle relay again', () async {
    final o = TestRelay(net, 'o.test', seed: 1, circles: true, grantCheck: shapeOnlyGrants);
    final oPort = await serve(o);
    final c = await circleRelay('c.test', o, [room('1')], seed: 7);
    await serve(c);
    final through = await bridge(Uri.parse('ws://127.0.0.1:$oPort/hop?relay=${c.id}'), []);
    expect(((await helloThrough(through))['relay'] as Map)['id'], c.id);
    final dials = net.made[o.url]!.length;
    net.made[o.url]!.last.mute();
    for (var i = 0; i < 4; i++) {
      await net.pass(const Duration(seconds: 15));
    }
    expect(net.made[o.url]!.length, dials + 1);
    expect(((await helloThrough(through))['relay'] as Map)['id'], c.id);
  });

  test('a relay that isn\'t linked as a circle relay, or a name that isn\'t a relay\'s, is not hopped to', () async {
    final o = TestRelay(net, 'o.test', seed: 1, circles: true, grantCheck: shapeOnlyGrants);
    final oPort = await serve(o);
    for (final name in ['b' * 32, 'not-a-relay']) {
      await expectLater(WebSocket.connect('ws://127.0.0.1:$oPort/hop?relay=$name'), throwsA(isA<WebSocketException>()));
    }
  });

  test('on a relay with circles off, /hop?relay= is not there', () async {
    final o = TestRelay(net, 'o.test', seed: 1);
    final r = Relay(hub: o.hub, hop: Hop(to: {'relay.test'}));
    started.add(r);
    final port = await r.start(port: 0);
    await expectLater(WebSocket.connect('ws://127.0.0.1:$port/hop?relay=${'b' * 32}'), throwsA(isA<WebSocketException>()));
    final c = HttpClient();
    final res = await (await c.getUrl(Uri.parse('http://127.0.0.1:$port/hop'))).close();
    expect(jsonDecode(await utf8.decodeStream(res)), {'hop': true, 'to': ['relay.test']}, reason: 'as it always said');
    c.close();
  });

  test('a circle relay carries a hop on to another circle relay of the same circle, through the official relay', () async {
    final o = TestRelay(net, 'o.test', seed: 1, circles: true, grantCheck: shapeOnlyGrants);
    await serve(o);
    final a = await circleRelay('a.test', o, [room('1'), room('2')], seed: 7);
    final aPort = await serve(a);
    final b = await circleRelay('b.test', o, [room('2')], seed: 8);
    await serve(b);
    final sent = <int>[];
    // The app reaches a (here, at its port on this machine) and asks for b.
    final through = await bridge(Uri.parse('ws://127.0.0.1:$aPort/hop?relay=${b.id}'), sent);
    final hello = await helloThrough(through);
    expect((hello['relay'] as Map)['id'], b.id);
    // What a asked of the official relay names b alone: never the circle.
    final asked = net.made[o.url]!.firstWhere((s) => s.other.heard.whereType<Map>().any((m) => m['id'] == a.id)).other.heard.whereType<Map>().where((m) => m['t'] == 'hop-open').single;
    expect(asked.keys.toSet(), {'t', 'h', 'to'});
    expect(asked['to'], b.id);
    // b was told only that a hop opened, from the official relay: it never hears of a.
    final toB = net.made[o.url]!.firstWhere((s) => s.other.heard.whereType<Map>().any((m) => m['id'] == b.id)).heard.whereType<Map>().where((m) => m['t'] == 'hop-open').single;
    expect(toB.keys.toSet(), {'t', 'h'});
  });

  test('but not to a circle relay of no circle it shares', () async {
    final o = TestRelay(net, 'o.test', seed: 1, circles: true, grantCheck: shapeOnlyGrants);
    await serve(o);
    final a = await circleRelay('a.test', o, [room('1')], seed: 7);
    final aPort = await serve(a);
    final b = await circleRelay('b.test', o, [room('2')], seed: 8);
    await serve(b);
    final ws = await WebSocket.connect('ws://127.0.0.1:$aPort/hop?relay=${b.id}');
    // The official relay refuses it, and the hop ends.
    await ws.drain<void>().timeout(const Duration(seconds: 5));
    expect(o.fed.hops.running, 0);
  });

  group('hops on a link', () {
    /// A link held in memory: what one end adds the other hears ([pair]).
    late _Wire x, y;
    late HopLinks hx, hy;

    setUp(() {
      (x, y) = _Wire.pair();
      hx = HopLinks(mostEach: 2, mostAll: 3);
      hy = HopLinks(mostEach: 2, mostAll: 3);
      x.to = (d) => d is String ? (jsonDecode(d)['t'] == 'hop-open' ? hy.took(y, jsonDecode(d) as Map) : hy.frame(y, jsonDecode(d) as Map)) : hy.frame(y, d);
      y.to = (d) => d is String ? hx.frame(x, jsonDecode(d) as Map) : hx.frame(x, d);
    });

    test('so many at once on one link, and in all', () {
      expect([hx.open(x), hx.open(x), hx.open(x)].map((p) => p != null), [true, true, false]);
      final (z, _) = _Wire.pair();
      z.to = (_) {};
      expect([hx.open(z), hx.open(z)].map((p) => p != null), [true, false], reason: 'three in all');
    });

    test('the two ends never pick the same number', () {
      final mine = hx.open(x)!;
      final theirs = hy.open(y)!;
      expect(mine.h & 0x80000000, isNot(theirs.h & 0x80000000));
    });

    test('a side that is not answered stops at the window, and goes on when it is', () {
      final a = hx.open(x)!;
      final acks = <List<int>>[];
      // The far end hears it but answers nothing yet.
      x.to = (d) {
        if (d is List<int> && d[0] == HopLinks.hopAck) acks.add(d);
      };
      var room = 0;
      a.onRoom = () => room++;
      a.send(Uint8List(HopLinks.window));
      expect(a.hasRoom, isFalse);
      hx.frame(x, Uint8List.fromList([HopLinks.hopAck, ...[(a.h >> 24) & 255, (a.h >> 16) & 255, (a.h >> 8) & 255, a.h & 255], 0, 4, 0, 0]));
      expect([a.hasRoom, room], [true, 1]);
    });

    test('a side that sends past the window is ended', () {
      x.to = (_) {};
      final a = hx.open(x)!;
      final far = hy.took(y, {'h': a.h})!;
      var ended = false;
      far.onEnd = () => ended = true;
      far.pause();
      for (var i = 0; i < 10; i++) {
        hy.frame(y, Uint8List.fromList([HopLinks.hopData, (a.h >> 24) & 255, (a.h >> 16) & 255, (a.h >> 8) & 255, a.h & 255, ...Uint8List(HopLinks.chunk)]));
      }
      expect(ended, isTrue);
    });

    test('the link gone, every hop on it ends', () {
      final a = hx.open(x)!;
      var ended = false;
      a.onEnd = () => ended = true;
      hx.gone(x);
      expect([ended, hx.running], [true, 0]);
    });
  });
}

class _Wire implements HopWire {
  _Wire(this.dialler);
  @override
  final bool dialler;
  void Function(Object data) to = (_) {};

  static (_Wire, _Wire) pair() => (_Wire(true), _Wire(false));

  @override
  void add(Object data) => to(data);
  @override
  bool get isOpen => true;
}
