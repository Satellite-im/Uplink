// ignore_for_file: avoid_print
/// "Through Tor", live (lib/net/tunnel; test/live/live_kit.dart): the core's own Tor (native/p2p, Arti) started from
/// Dart as the app starts it, the app's connections through it (Tunnel's HttpOverrides, which its hub WebSocket goes
/// through too), the box's onion address learnt from its hello and dialled from then on, and a packet between an
/// install through Tor and one that isn't.
///
///     (cd native/p2p && cargo build --release)
///     UPLINK_LIVE=1 GHOST_P2P_LIB=$PWD/native/p2p/target/release/libghost_p2p.dylib flutter test test/live/network_tor_live_test.dart
///
/// Skipped where no core with Tor in it is found.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/hub_link.dart';
import 'package:ghost_messaging/net/hub_link_io.dart' as io;
import 'package:ghost_messaging/net/relay_ask.dart';
import 'package:ghost_messaging/net/relay_choice.dart';
import 'package:ghost_messaging/net/tunnel/tor_core.dart';
import 'package:ghost_messaging/net/tunnel/tunnel.dart';
import 'package:ghost_messaging/site.dart';

import 'live_kit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(openNetwork);

  test('through Tor: the core comes in, the box is signed in to through Tor and then at its onion, and a packet passes', () async {
    final core = TorCore.open();
    if (core == null) return markTestSkipped('no core with Tor in it: set GHOST_P2P_LIB to one');
    final dir = await Directory.systemTemp.createTemp('uplink_live_tor');
    Tunnel.torStarter = () async => (port: await core.start(into: dir.path), core: core);
    Tunnel.relayHostForTest = () => backendHost;
    addTearDown(() async {
      await Tunnel.instance.choose(TunnelWay.off);
      Tunnel.torStarter = null;
      Tunnel.relayHostForTest = null;
      HttpOverrides.global = null;
      await dir.delete(recursive: true);
    });

    // As the app: every HttpClient, the hub's WebSocket among them, through Tunnel.connect (TunnelHttpOverrides), each
    // connection noted on its way so the test can say where it went.
    await Tunnel.instance.useForApp(AppState(), install: false);
    HttpOverrides.global = _Noted();
    final t0 = DateTime.now();
    expect(await Tunnel.instance.choose(TunnelWay.tor), isNull);
    await until(() => Tunnel.instance.torState == TorState.ready || Tunnel.instance.torState == TorState.failed, () => 'Tor at ${Tunnel.instance.torProgress}%', within: const Duration(minutes: 3));
    expect(Tunnel.instance.torState, TorState.ready, reason: core.problem);
    print('Tor in after ${DateTime.now().difference(t0).inMilliseconds} ms');

    // A site sees Tor.
    final client = HttpClient();
    final res = await (await client.getUrl(Uri.parse('https://check.torproject.org/api/ip'))).close().timeout(const Duration(seconds: 90));
    final seen = jsonDecode(await utf8.decodeStream(res)) as Map;
    client.close(force: true);
    expect(seen['IsTor'], isTrue);

    // The box through Tor: its hello says its onion, which the app keeps.
    expect(Tunnel.instance.onionOf(backendHost), isNull, reason: 'an onion known before any hello');
    final first = HubCarrier(url: box.hub, signer: KeysSigner(NetKeys.generate()), dial: _tunnelDial);
    addTearDown(first.stop);
    var t = DateTime.now();
    unawaited(first.start());
    await until(() => first.state.value == CarrierState.up, () => 'through Tor: ${first.problem ?? first.state.value.name}', within: const Duration(seconds: 90));
    print('signed in to the box through Tor (an exit) in ${DateTime.now().difference(t).inMilliseconds} ms, ${_dials.length} dial(s)');
    expect(_connections.where((c) => c.host == backendHost && c.carried && c.onion == null), isNotEmpty, reason: 'the first sign-in did not go through Tor: $_connections');
    final onion = Tunnel.instance.onionOf(backendHost);
    print('the box\'s onion, from its hello: $onion');
    expect(onion, isNotNull, reason: 'the box\'s hello named no onion');
    await first.stop();

    // Signed in again, now at the onion, cold (nothing has gone there yet), with the app's own ten seconds a dial: what
    // an app through Tor does next, after its first hello.
    final tor = HubCarrier(url: box.hub, signer: KeysSigner(NetKeys.generate()), dial: _tunnelDial);
    addTearDown(tor.stop);
    final got = <Arrived>[];
    tor.arrived.listen(got.add);
    final dialsBefore = _dials.length;
    t = DateTime.now();
    unawaited(tor.start());
    await until(() => tor.state.value == CarrierState.up, () => 'at the onion: ${tor.problem ?? tor.state.value.name}; dials ${_dials.skip(dialsBefore).toList()}', within: const Duration(minutes: 3));
    final dials = _dials.skip(dialsBefore).toList();
    print('signed in at the onion in ${DateTime.now().difference(t).inMilliseconds} ms: dials $dials');
    final atOnion = _connections.lastWhere((c) => c.host == backendHost);
    expect(atOnion.onion, onion, reason: 'the second sign-in did not go to the onion: $atOnion');
    // A cold onion often takes more than ten seconds. The app gives a dial through Tor as long as Tor itself is given
    // (Tunnel.dialWithin); cut at ten, as every dial once was, it came to "The relay server could not be reached" and
    // a wait of 3, 6, 12 s before the next (HubCarrier._lost), in four runs of seven on 2026-12-11.
    expect(Tunnel.instance.dialWithin(backendHost), greaterThan(const Duration(seconds: 60)));
    expect(dials.where((d) => d != 'up'), isEmpty, reason: 'a dial at the onion ran out of the app\'s allowance: the app said "could not be reached" and waited before trying again');

    // A packet to it from an install not using Tor.
    final clear = HubCarrier(url: box.hub, signer: KeysSigner(NetKeys.generate()), dial: _direct);
    addTearDown(clear.stop);
    final before = _connections.length;
    unawaited(clear.start());
    await until(() => clear.state.value == CarrierState.up, () => 'straight: ${clear.problem}');
    expect(_connections.length, before, reason: 'the install not using Tor went through the tunnel');
    final packet = NetCrypto.randomBytes(32);
    t = DateTime.now();
    expect(await clear.send(Peer(id: tor.signer.id), packet), Handed.passed);
    await until(() => got.any((a) => listEquals(a.bytes, packet)), () => 'nothing came through the onion', within: const Duration(seconds: 30));
    print('a packet to the install at the onion in ${DateTime.now().difference(t).inMilliseconds} ms');

    // A relay asked something itself, through Tor: checked before the app moves there (Settings › Routes), and a
    // username looked up at a friend's relay. Each is given as long as a dial through Tor is (dialGiven), not its own
    // eight or ten seconds, which a cold onion (17 to 85 s) outran (found with the live suite, 2026-12-11; Matt: "start
    // on … anything else you found").
    expect([dialGiven(box.hub, checkRelayWithin), dialGiven(box.hub, whoisAtWithin)], everyElement(greaterThan(const Duration(seconds: 60))));
    t = DateTime.now();
    final check = await checkRelay(box.hub, connect: _tunnelDial);
    print('the box checked through Tor in ${DateTime.now().difference(t).inMilliseconds} ms: ${check.problem ?? 'answered'}');
    expect(check.problem, isNull);
    expect(check.relay?.fed, isTrue);
    t = DateTime.now();
    final nobody = 'nobody${NetCrypto.hex(NetCrypto.randomBytes(5))}';
    expect(await whoisAt(box.hub, nobody, dial: _tunnelDial), isNull, reason: 'a name nobody holds');
    print('a username looked up at the box through Tor in ${DateTime.now().difference(t).inMilliseconds} ms');
    expect(_connections.where((c) => c.host == backendHost).toList().reversed.take(2).map((c) => c.onion), [onion, onion], reason: 'each asked at the onion: $_connections');
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 8)));
}

/// The hub dialled as the app dials it (hub_link_io.dart: given as long as the way there takes, Tunnel.dialWithin),
/// over an HttpClient made under the HttpOverrides now in force. In the app that is what dart:io's WebSocket uses
/// anyway: its one HttpClient is made at the first WebSocket, after main has put TunnelHttpOverrides in (lib/main.dart,
/// lib/desktop/main.dart). Under `flutter test` the test runner's own WebSocket made it first, with nothing in between,
/// so the hub went straight out whatever the tunnel said; given its own here. Each dial's outcome is noted ([_dials]).
Future<HubLink> _tunnelDial(String url) async {
  try {
    final link = await io.dialHub(url, client: HttpClient());
    _dials.add('up');
    return link;
  } catch (e) {
    _dials.add(e is TimeoutException ? 'timed out' : '$e');
    rethrow;
  }
}

final _dials = <String>[];

/// The hub dialled straight, never through the tunnel: an install of someone not using Tor. dart:io's WebSocket keeps
/// one HttpClient for every connection, made as the first is (through the tunnel here), so this one is given its own.
Future<HubLink> _direct(String url) async => _Ws(await WebSocket.connect(url, customClient: directClient(), compression: CompressionOptions.compressionOff).timeout(const Duration(seconds: 10)));

class _Ws implements HubLink, HubLinkEnd {
  _Ws(this._ws);
  final WebSocket _ws;
  @override
  int? get closeCode => _ws.closeCode;
  @override
  Stream<Object> get said => _ws.cast<Object>();
  @override
  void say(Object message) => _ws.add(message);
  @override
  Future<void> close() => _ws.close();
}

/// Every connection the app's HttpClients make, as Tunnel.connect saw it: the host, whether the tunnel carried it, and
/// the onion it went to for that host where there was one.
final _connections = <({String host, bool carried, String? onion})>[];

/// TunnelHttpOverrides, with each connection noted ([_connections]) before Tunnel.connect makes it.
class _Noted extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.connectionFactory = (uri, proxyHost, proxyPort) {
      final carried = Tunnel.instance.carries(uri.host);
      _connections.add((host: uri.host, carried: carried, onion: carried ? Tunnel.instance.onionOf(uri.host) : null));
      return Tunnel.instance.connect(uri, context: context);
    };
    return client;
  }
}
