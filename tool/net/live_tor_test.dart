import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/net/tunnel/tor_core.dart';
import 'package:ghost_messaging/net/tunnel/tunnel.dart';

/// "Through Tor" for real (lib/net/tunnel; docs/network.md, "Hiding the address from the relay"): the core's Tor
/// (native/p2p, Arti) started from Dart, and an HttpClient through the tunnel to Tor's own check, which says whether
/// it came from Tor; then Tor stopped. Reaches the Tor network, so it is run by hand, with the core built:
///
///     (cd native/p2p && cargo build --release)
///     GHOST_P2P_LIB=$PWD/native/p2p/target/release/libghost_p2p.dylib flutter test tool/net/live_tor_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('through the core\'s Tor, a site sees Tor and not this device', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      final core = TorCore.open();
      if (core == null) return markTestSkipped('no core with Tor in it: set GHOST_P2P_LIB to one');
      final dir = await Directory.systemTemp.createTemp('live_tor');
      addTearDown(() => dir.delete(recursive: true));
      Tunnel.torStarter = () async => (port: await core.start(into: dir.path), core: core);
      Tunnel.relayHostForTest = () => 'satellite.im';
      addTearDown(() async {
        await Tunnel.instance.choose(TunnelWay.off);
        Tunnel.torStarter = null;
        Tunnel.relayHostForTest = null;
      });

      final started = DateTime.now();
      await Tunnel.instance.useForApp(AppState(), install: false);
      expect(await Tunnel.instance.choose(TunnelWay.tor), isNull);
      var said = -1;
      while (Tunnel.instance.torState != TorState.ready) {
        expect(Tunnel.instance.torState, isNot(TorState.failed), reason: core.problem);
        expect(DateTime.now().difference(started), lessThan(const Duration(minutes: 3)), reason: 'Tor never came up: ${core.problem}');
        if (Tunnel.instance.torProgress != said) debugPrint('finding its way in: ${said = Tunnel.instance.torProgress}%');
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      debugPrint('in after ${DateTime.now().difference(started).inMilliseconds} ms');

      final client = HttpOverrides.runWithHttpOverrides(() => HttpClient(), TunnelHttpOverrides());
      addTearDown(() => client.close(force: true));
      final asked = DateTime.now();
      final res = await (await client.getUrl(Uri.parse('https://check.torproject.org/api/ip'))).close().timeout(const Duration(seconds: 90));
      final answer = jsonDecode(await utf8.decodeStream(res)) as Map;
      debugPrint('check.torproject.org in ${DateTime.now().difference(asked).inMilliseconds} ms: $answer');
      expect(answer['IsTor'], isTrue);

      expect(await Tunnel.instance.choose(TunnelWay.off), isNull);
      expect(core.state, TorState.off);
    }, _Real());
  }, timeout: const Timeout(Duration(minutes: 5)));
}

/// dart:io's own HttpClient, where the test binding would give a stand-in.
class _Real extends HttpOverrides {}
