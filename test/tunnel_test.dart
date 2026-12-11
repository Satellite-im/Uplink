import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/net/hub_link_io.dart' as io;
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/net/tunnel/hop_bridge.dart';
import 'package:ghost_messaging/net/tunnel/socks.dart';
import 'package:ghost_messaging/net/tunnel/tunnel.dart';

/// Hiding this device's address from the relay too (lib/net/tunnel; Matt, 2026-12-04: "also enable both the relay hop
/// AND an option for Tor through Arti"): every connection the app makes asks the tunnel, which carries it through a
/// SOCKS5 proxy on loopback (Tor's, or the hop's bridge) or lets it go as before, and never lets a host it carries go
/// straight.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ServerSocket echo;
  final echoed = <String>[];

  setUp(() async {
    echoed.clear();
    // What a connection finally reaches: says back what it hears, upper-cased.
    echo = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    echo.listen((s) => s.listen((b) {
          echoed.add(utf8.decode(b));
          s.add(utf8.encode(utf8.decode(b).toUpperCase()));
        }, onDone: () => s.close()));
  });

  tearDown(() async {
    await Tunnel.instance.resetForTest();
    Tunnel.torStarter = null;
    Tunnel.relayHostForTest = null;
    Tunnel.onChanged = null;
    Tunnel.dialDirect = const Duration(seconds: 10);
    await echo.close();
  });

  /// A SOCKS5 proxy standing in for Tor's: what each connection asked for, each then carried to [to] ([echo]'s port
  /// where not named).
  /// [answerAfter]: how long it takes to answer each, as Tor does reaching an onion address cold.
  Future<(ServerSocket, List<SocksAsk>)> standInProxy({int? to, Duration answerAfter = Duration.zero}) async {
    final asked = <SocksAsk>[];
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((app) async {
      final bytes = SocketBytes(app);
      final ask = await readSocksAsk(app, bytes.take);
      asked.add(ask);
      if (answerAfter > Duration.zero) await Future<void>.delayed(answerAfter);
      final out = await Socket.connect(InternetAddress.loopbackIPv4, to ?? echo.port);
      socksAnswer(app, 0);
      bytes.subscription.onData(out.add);
      out.listen(app.add, onDone: app.destroy);
    });
    return (server, asked);
  }

  Future<String> sayThrough(Socket s, String words) async {
    final back = StreamIterator(s);
    s.add(utf8.encode(words));
    expect(await back.moveNext(), isTrue);
    return utf8.decode(back.current);
  }

  group('SOCKS5', () {
    test('a connection through a proxy names the host, never an address looked up here, and then carries bytes', () async {
      final (proxy, asked) = await standInProxy();
      addTearDown(proxy.close);
      final s = await socksConnect(proxy.port, 'relay.example', 443, isolation: 'relay.example');
      expect(await sayThrough(s, 'hello'), 'HELLO');
      expect(asked.single, (host: 'relay.example', port: 443, user: 'relay.example'));
      s.destroy();
    });

    test('a refusal is the proxy\'s reply, in words', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((app) async {
        final bytes = SocketBytes(app);
        await readSocksAsk(app, bytes.take);
        socksAnswer(app, 4);
      });
      await expectLater(socksConnect(server.port, 'gone.example', 443), throwsA(isA<SocksError>().having((e) => e.code, 'code', 4)));
    });
  });

  group('through the VPN (Uplink alone)', () {
    test('while it is up, every connection the app makes goes through its proxy as its user; its own asks and this '
        'device\'s network go straight; down, straight again; Direct is off while it is up', () async {
      final (proxy, asked) = await standInProxy();
      addTearDown(proxy.close);
      var changed = 0;
      Tunnel.onChanged = () async => changed++;
      await Tunnel.instance.useForApp(AppState(), install: false);
      expect(Tunnel.instance.vpnOn, isFalse);

      Tunnel.instance.useVpn(proxy.port, 'only-uplink');
      expect(Tunnel.instance.vpnOn, isTrue);
      expect(changed, 1, reason: 'the relay is dialled again, through it');
      expect(Tunnel.instance.on, isFalse, reason: 'no way of Settings › Security is chosen: the VPN is apart');
      expect(Net.instance.directChosen, isFalse);

      final s = await (await Tunnel.instance.connect(Uri.parse('http://news.example/page'))).socket;
      expect(await sayThrough(s, 'get'), 'GET');
      expect(asked.single, (host: 'news.example', port: 80, user: 'only-uplink'));
      s.destroy();

      // The VPN's own ask (a lease, another node), and this device's network: straight to the echo, not the proxy.
      final own = await (await Tunnel.instance.connect(Uri.parse('http://127.0.0.1:${echo.port}/'), vpn: false)).socket;
      expect(await sayThrough(own, 'lease'), 'LEASE');
      own.destroy();
      final local = await (await Tunnel.instance.connect(Uri.parse('http://127.0.0.1:${echo.port}/'))).socket;
      expect(await sayThrough(local, 'here'), 'HERE');
      local.destroy();
      expect(asked, hasLength(1));

      Tunnel.instance.useVpn(null, null);
      expect(Tunnel.instance.vpnOn, isFalse);
      expect(changed, 2);
    });

    test('with Tor chosen as well, Tor carries what it carries and the VPN nothing', () async {
      final (tor, torAsked) = await standInProxy();
      final (vpn, vpnAsked) = await standInProxy();
      addTearDown(tor.close);
      addTearDown(vpn.close);
      Tunnel.torStarter = () async => (port: tor.port, core: null);
      await Tunnel.instance.useForApp(AppState(), install: false);
      await Tunnel.instance.choose(TunnelWay.tor);
      Tunnel.instance.useVpn(vpn.port, 'only-uplink');
      final s = await (await Tunnel.instance.connect(Uri.parse('http://news.example/page'))).socket;
      expect(await sayThrough(s, 'x'), 'X');
      expect(torAsked, hasLength(1));
      expect(vpnAsked, isEmpty);
      s.destroy();
    });
  });

  group('through Tor', () {
    test('every host but this device\'s own goes through it, each service on circuits of its own', () async {
      final (proxy, asked) = await standInProxy();
      addTearDown(proxy.close);
      Tunnel.torStarter = () async => (port: proxy.port, core: null);
      Tunnel.relayHostForTest = () => 'gogho.st';
      await Tunnel.instance.useForApp(AppState(), install: false);
      expect(await Tunnel.instance.choose(TunnelWay.tor), isNull);
      expect(Tunnel.instance.on, isTrue);
      expect(Tunnel.instance.carries('gogho.st'), isTrue);
      expect(Tunnel.instance.carries('api.notion.com'), isTrue);
      expect(Tunnel.instance.carries('127.0.0.1'), isFalse);
      expect(Tunnel.instance.carries('192.168.1.20'), isFalse);
      expect(Tunnel.instance.carries('printer.local'), isFalse);

      final task = await Tunnel.instance.connect(Uri.parse('http://news.example/page'));
      final s = await task.socket;
      expect(await sayThrough(s, 'get'), 'GET');
      expect(asked.single, (host: 'news.example', port: 80, user: 'news.example'));
      s.destroy();
    });

    test('a relay that gave an onion address is reached there, its own name still spoken to', () async {
      final (proxy, asked) = await standInProxy();
      addTearDown(proxy.close);
      Tunnel.torStarter = () async => (port: proxy.port, core: null);
      await Tunnel.instance.useForApp(AppState(), install: false);
      await Tunnel.instance.choose(TunnelWay.tor);
      final onion = '${'b' * 56}.onion';
      Tunnel.instance.learnOnion('relay.example', 'not-an-onion');
      expect(Tunnel.instance.onionOf('relay.example'), isNull);
      Tunnel.instance.learnOnion('relay.example', onion);
      expect(Tunnel.instance.onionOf('RELAY.example'), onion);
      final s = await (await Tunnel.instance.connect(Uri.parse('http://relay.example/hub'))).socket;
      expect(await sayThrough(s, 'x'), 'X');
      expect(asked.single.host, onion);
      expect(asked.single.user, 'relay.example');
      s.destroy();
    });

    test('an HttpClient and a WebSocket to a relay over https: TLS spoken to the relay itself, inside the tunnel', () async {
      // A certificate for relay.test alone, from an authority made for this test and trusted by its client alone (the
      // Mac's verifier takes no bare self-signed certificate).
      final dir = await Directory.systemTemp.createTemp('tunnel_tls');
      addTearDown(() => dir.delete(recursive: true));
      final d = dir.path;
      await File('$d/leaf.ext').writeAsString('basicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\nsubjectAltName=DNS:relay.test\n');
      for (final args in [
        ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2', '-subj', '/CN=Tunnel test CA', '-addext', 'basicConstraints=critical,CA:TRUE', '-addext', 'keyUsage=critical,keyCertSign,cRLSign', '-keyout', '$d/ca.key', '-out', '$d/ca.pem'],
        ['req', '-newkey', 'rsa:2048', '-nodes', '-subj', '/CN=relay.test', '-keyout', '$d/key.pem', '-out', '$d/leaf.csr'],
        ['x509', '-req', '-in', '$d/leaf.csr', '-CA', '$d/ca.pem', '-CAkey', '$d/ca.key', '-CAcreateserial', '-days', '2', '-extfile', '$d/leaf.ext', '-out', '$d/cert.pem'],
      ]) {
        final made = await Process.run('openssl', args).catchError((Object _) => ProcessResult(0, 1, '', 'no openssl'));
        if (made.exitCode != 0) {
          markTestSkipped('openssl couldn\'t make a certificate: ${made.stderr}');
          return;
        }
      }
      final serverContext = SecurityContext()
        ..useCertificateChain('$d/cert.pem')
        ..usePrivateKey('$d/key.pem');
      final relay = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, serverContext);
      addTearDown(() => relay.close(force: true));
      relay.listen((r) async {
        if (WebSocketTransformer.isUpgradeRequest(r)) {
          final ws = await WebSocketTransformer.upgrade(r);
          ws.listen((m) => ws.add('hub heard $m'));
          return;
        }
        r.response.write('relay at ${r.requestedUri.host}');
        await r.response.close();
      });
      final (proxy, asked) = await standInProxy(to: relay.port);
      addTearDown(proxy.close);
      Tunnel.torStarter = () async => (port: proxy.port, core: null);
      await Tunnel.instance.useForApp(AppState(), install: false);
      await Tunnel.instance.choose(TunnelWay.tor);

      final trusted = SecurityContext(withTrustedRoots: false)..setTrustedCertificates('$d/ca.pem');
      final client = HttpOverrides.runWithHttpOverrides(() => HttpClient(context: trusted), TunnelHttpOverrides());
      addTearDown(() => client.close(force: true));
      final res = await (await client.getUrl(Uri.parse('https://relay.test/'))).close();
      expect(await utf8.decodeStream(res), 'relay at relay.test');

      final hub = await WebSocket.connect('wss://relay.test/hub', customClient: client);
      final heard = StreamIterator(hub);
      hub.add('hello');
      expect(await heard.moveNext(), isTrue);
      expect(heard.current, 'hub heard hello');
      await hub.close();

      expect(asked.map((a) => (a.host, a.port)), everyElement(('relay.test', 443)), reason: 'the name goes to the proxy, never an address looked up here');
      expect(asked, isNotEmpty);
    });

    test('Tor not started: nothing it would carry goes at all, never straight', () async {
      Tunnel.torStarter = () async => throw StateError('Tor isn\'t in this build of Uplink.');
      await Tunnel.instance.useForApp(AppState(), install: false);
      final problem = await Tunnel.instance.choose(TunnelWay.tor);
      expect(problem, 'Tor isn\'t in this build of Uplink.');
      expect(Tunnel.instance.on, isTrue);
      expect(Tunnel.instance.ready, isFalse);
      final own = await (await Tunnel.instance.connect(Uri.parse('http://127.0.0.1:${echo.port}/'))).socket;
      own.destroy();
      await expectLater(Tunnel.instance.connect(Uri.parse('https://gogho.st/hub')), throwsA(isA<SocketException>()));
      expect(echoed, isEmpty);
    });

    test('the app\'s own updates go straight out, never through it (Matt, 2026-12-06: "Updates go direct")', () async {
      Tunnel.torStarter = () async => throw StateError('Tor isn\'t in this build of Uplink.');
      await Tunnel.instance.useForApp(AppState(), install: false);
      await Tunnel.instance.choose(TunnelWay.tor);
      await HttpOverrides.runWithHttpOverrides(() async {
        final url = Uri.parse('https://updates.invalid/mac.json');
        // Any other client is held back by the tunnel that isn't ready…
        final held = HttpClient();
        await expectLater(held.getUrl(url), throwsA(isA<SocketException>().having((e) => e.osError?.message, 'why', 'tunnel not ready')));
        held.close(force: true);
        // …and the updates' goes as dart:io would: here, to a name that is nobody's.
        final direct = directClient();
        await expectLater(direct.getUrl(url), throwsA(isA<SocketException>().having((e) => e.osError?.message, 'why', isNot('tunnel not ready'))));
        direct.close(force: true);
      }, TunnelHttpOverrides());
    });

    test('Direct is off while it is on, as the person chose once it is off again', () async {
      Tunnel.torStarter = () async => (port: 1, core: null);
      await Tunnel.instance.useForApp(AppState(), install: false);
      final before = Net.instance.directChosen;
      await Tunnel.instance.choose(TunnelWay.tor);
      expect(Net.instance.directChosen, isFalse);
      expect(Net.instance.callDirectWith('friend', isFriend: (_) => true), isFalse);
      await Tunnel.instance.choose(TunnelWay.off);
      expect(Net.instance.directChosen, before);
    });
  });

  group('a hub dialled (hub_link_io.dart)', () {
    test('through Tor, it is given as long as Tor itself is and TLS after; any other way, ten seconds', () async {
      const direct = Duration(seconds: 10), throughTor = Duration(seconds: 130);
      final onion = '${'b' * 56}.onion';
      expect(socksWithin, const Duration(seconds: 120));
      await Tunnel.instance.useForApp(AppState(), install: false);
      expect(Tunnel.instance.dialWithin('gogho.st'), direct);
      expect(Tunnel.instance.dialWithin(onion), throughTor, reason: 'an onion address is only ever reached through Tor');

      Tunnel.torStarter = () async => (port: 1, core: null);
      await Tunnel.instance.choose(TunnelWay.tor);
      expect(Tunnel.instance.dialWithin('deepspaceshipping.co'), throughTor);
      expect(Tunnel.instance.dialWithin('JNB.deepspaceshipping.co'), throughTor);
      expect(Tunnel.instance.dialWithin('relay.someone-else.example'), throughTor);
      expect(Tunnel.instance.dialWithin('127.0.0.1'), direct, reason: 'this device is never reached through Tor');
      expect(Tunnel.instance.dialWithin('192.168.1.20'), direct);

      await Tunnel.instance.choose(TunnelWay.off);
      expect(Tunnel.instance.dialWithin('deepspaceshipping.co'), direct);
    });

    test('through Tor, a hub slower to reach than a direct dial is given (an onion, cold) is reached on the first dial',
        () async {
      // The direct allowance made short, so the test needn't wait ten seconds: Tor at the stand-in takes four times it.
      Tunnel.dialDirect = const Duration(milliseconds: 300);
      final relay = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => relay.close(force: true));
      relay.listen((r) async {
        final ws = await WebSocketTransformer.upgrade(r);
        ws.listen((m) => ws.add('hub heard $m'));
      });
      final (proxy, asked) = await standInProxy(to: relay.port, answerAfter: const Duration(milliseconds: 1200));
      addTearDown(proxy.close);
      Tunnel.torStarter = () async => (port: proxy.port, core: null);
      await Tunnel.instance.useForApp(AppState(), install: false);
      await Tunnel.instance.choose(TunnelWay.tor);
      final onion = '${'c' * 56}.onion';
      Tunnel.instance.learnOnion('relay.test', onion);

      // dart:io's own WebSocket client was made before this test could put the tunnel in: one made under it is given.
      final client = HttpOverrides.runWithHttpOverrides(() => HttpClient(), TunnelHttpOverrides());
      addTearDown(() => client.close(force: true));
      final took = Stopwatch()..start();
      final link = await io.dialHub('ws://relay.test/hub', client: client);
      took.stop();
      expect(took.elapsed, greaterThan(Tunnel.dialDirect), reason: 'the stand-in answered sooner than a direct dial is given');
      expect(asked.single, (host: onion, port: 80, user: 'relay.test'), reason: 'reached at its onion, through Tor');
      final heard = StreamIterator(link.said);
      link.say('hello');
      expect(await heard.moveNext(), isTrue);
      expect(heard.current, 'hub heard hello');
      await link.close();
    });

    test('a direct dial keeps its own allowance, and one given up on that connects after all is closed', () async {
      Tunnel.dialDirect = const Duration(milliseconds: 300);
      // Answers the upgrade only after the dial has been given up on.
      final closed = Completer<void>();
      final relay = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => relay.close(force: true));
      relay.listen((r) async {
        await Future<void>.delayed(const Duration(milliseconds: 900));
        final ws = await WebSocketTransformer.upgrade(r);
        ws.listen((_) {}, onDone: closed.complete);
      });
      await Tunnel.instance.useForApp(AppState(), install: false);
      final took = Stopwatch()..start();
      await expectLater(io.dialHub('ws://127.0.0.1:${relay.port}/hub', client: directClient()), throwsA(isA<TimeoutException>()));
      expect(took.elapsed, lessThan(const Duration(milliseconds: 900)));
      await closed.future.timeout(const Duration(seconds: 5), onTimeout: () => fail('the late connection was left open'));
    });
  });

  group('through another relay', () {
    late HttpServer hop;
    final hopAsked = <String>[];

    setUp(() async {
      hopAsked.clear();
      // A relay that carries hops (relay/lib/hop.dart), to relay.test alone, each carried to [echo].
      hop = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      hop.listen((r) async {
        if (!WebSocketTransformer.isUpgradeRequest(r)) {
          r.response.headers.contentType = ContentType.json;
          r.response.write(jsonEncode({'hop': true, 'to': ['relay.test']}));
          return r.response.close();
        }
        final to = r.uri.queryParameters['to'] ?? '';
        hopAsked.add(to);
        if (to != 'relay.test') {
          r.response.statusCode = 403;
          return r.response.close();
        }
        final ws = await WebSocketTransformer.upgrade(r);
        final out = await Socket.connect(InternetAddress.loopbackIPv4, echo.port);
        ws.listen((m) => out.add(m as List<int>), onDone: out.destroy);
        out.listen(ws.add, onDone: ws.close);
      });
    });

    tearDown(() => hop.close(force: true));

    test('the bridge carries a connection to the relay through the hop, byte for byte', () async {
      final bridge = await HopBridge.open('127.0.0.1:${hop.port}', dial: Tunnel.directDial, plain: true);
      addTearDown(bridge.close);
      final s = await socksConnect(bridge.port, 'relay.test', 443);
      expect(await sayThrough(s, 'sealed'), 'SEALED');
      expect(hopAsked, ['relay.test']);
      s.destroy();
    });

    test('a relay the hop doesn\'t go to is refused, and said why', () async {
      final bridge = await HopBridge.open('127.0.0.1:${hop.port}', dial: Tunnel.directDial, plain: true);
      addTearDown(bridge.close);
      await expectLater(socksConnect(bridge.port, 'elsewhere.test', 443), throwsA(isA<SocksError>().having((e) => e.code, 'code', 2)));
      expect(bridge.problem, 'That relay doesn\'t carry hops to yours.');
      await expectLater(socksConnect(bridge.port, 'relay.test', 80), throwsA(isA<SocksError>()));
    });

    test('chosen: the hop is asked where it goes first, and carries the relay in use and only relays', () async {
      Tunnel.relayHostForTest = () => 'relay.test';
      await Tunnel.instance.useForApp(AppState(), install: false);
      expect(await Tunnel.instance.choose(TunnelWay.hop, hop: 'http://127.0.0.1:${hop.port}/'), isNull);
      expect(Tunnel.instance.hop, '127.0.0.1:${hop.port}');
      expect(Tunnel.instance.carries('relay.test'), isTrue);
      expect(Tunnel.instance.carries('api.notion.com'), isFalse);
      expect(Tunnel.instance.ready, isTrue);
      // A hop carries TLS to a relay alone.
      await expectLater(Tunnel.instance.connect(Uri.parse('http://relay.test/hub')), throwsA(isA<SocketException>()));
    });

    test('a hop that doesn\'t go to the relay in use, or the relay itself, isn\'t taken', () async {
      Tunnel.relayHostForTest = () => 'gogho.st';
      await Tunnel.instance.useForApp(AppState(), install: false);
      expect(await Tunnel.instance.choose(TunnelWay.hop, hop: '127.0.0.1:${hop.port}'), 'That relay doesn\'t carry hops to yours.');
      expect(Tunnel.instance.on, isFalse);
      expect(await Tunnel.instance.choose(TunnelWay.hop, hop: 'gogho.st'), 'That\'s the relay you already use. A hop has to be another one.');
      expect(await Tunnel.instance.choose(TunnelWay.hop, hop: ''), 'Type a relay\'s address, like relay.example.com.');
    });
  });

  test('a wss address is dialled on 443, though dart:io hands the factory port 0 (0.13.15 to 0.13.18 reached no relay)', () {
    // dart:io's WebSocket hands a connection factory wss://host/hub as https://host:0/hub (Dart 3.11; seen with a
    // plain dart:io program, since WebSocket's one HttpClient here was made before this test). 0 is the scheme's port.
    expect(Tunnel.portOf(Uri.parse('https://relay.example:0/hub')), 443);
    expect(Tunnel.portOf(Uri.parse('http://relay.example:0/hub')), 80);
    expect(Tunnel.portOf(Uri.parse('wss://relay.example/hub')), 443);
    expect(Tunnel.portOf(Uri.parse('ws://relay.example/hub')), 80);
    expect(Tunnel.portOf(Uri.parse('https://relay.example:8443/hub')), 8443);
    expect(Tunnel.portOf(Uri.parse('http://127.0.0.1:18787/hub')), 18787);
  });

  test('a ws connection goes through the app\'s own connection factory to the port it names, tunnel off', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final ws = await WebSocketTransformer.upgrade(request);
      ws.add('hello');
    });
    final ws = await HttpOverrides.runZoned(() => WebSocket.connect('ws://127.0.0.1:${server.port}/hub'), createHttpClient: (c) => TunnelHttpOverrides().createHttpClient(c));
    expect(await ws.first, 'hello');
    await ws.close();
    await server.close(force: true);
  });

  test('a hop\'s address as typed, made plain', () {
    expect(Tunnel.hopAddress('Relay.Example.com'), 'relay.example.com');
    expect(Tunnel.hopAddress('https://relay.example.com/hub'), 'relay.example.com');
    expect(Tunnel.hopAddress('wss://relay.example.com:8443/hub'), 'relay.example.com:8443');
    expect(Tunnel.hopAddress('  '), isNull);
    expect(Tunnel.hopAddress('bad host!'), isNull);
  });

  test('what is this device\'s own network', () {
    for (final h in ['localhost', '127.0.0.1', '::1', '[::1]', '10.1.2.3', '172.20.0.1', '192.168.0.9', '100.64.0.1', 'fe80::1', 'fd00::1', 'mac.local']) {
      expect(Tunnel.isLocal(h), isTrue, reason: h);
    }
    for (final h in ['gogho.st', '8.8.8.8', '172.32.0.1', '2001:4860::1']) {
      expect(Tunnel.isLocal(h), isFalse, reason: h);
    }
  });
}
