/// Asking an official relay how it stands, off the web (official_relays.dart). On an isolate of its own, so the time is
/// the network's and not the app's busy main isolate's (Matt, 2026-12-06, of a phone showing Seattle at 2,432 ms where
/// the way there and back is under 100: "The relays have insane latency"): one connection, `/mesh` asked once to make
/// it, then three more times, each timed to its answer's first line, the least kept.
///
/// Not while the app hides this device's address ([Tunnel.on], Tor or a hop): an isolate aside (runAside) has none of the main
/// one's [HttpOverrides], so it would go straight out and show every relay this address. Then it is asked here, through
/// the tunnel as everything else is, and the time is the tunnel's way there (seconds through Tor), which is the truth
/// of how far each relay is from the app.
library;

import 'dart:convert';
import 'dart:io';
import '../aside.dart';

import 'official_relays.dart';
import 'tunnel/tunnel.dart' show Tunnel;

Future<({int ms, Map<String, Object?>? mesh})?> askRelay(OfficialRelay relay) async {
  final url = relay.meshUrl;
  final r = Tunnel.instance.on ? await _ask(url) : await runAside(() => _ask(url));
  if (r == null) return null;
  return (ms: r.$1, mesh: r.$2 == null ? null : OfficialRelays.meshFrom(r.$2!));
}

Future<(int, String?)?> _ask(Uri url) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5)
    ..idleTimeout = const Duration(seconds: 10)
    ..maxConnectionsPerHost = 1
    ..userAgent = 'Uplink';
  try {
    Future<(int, int, String)> get() async {
      final req = await client.getUrl(url);
      final watch = Stopwatch()..start();
      final res = await req.close();
      final took = watch.elapsedMilliseconds;
      final body = await res.transform(utf8.decoder).join();
      return (took, res.statusCode, body);
    }

    final first = await get();
    var best = first.$1;
    var said = first.$2 == 200 ? first.$3 : null;
    for (var i = 0; i < 3; i++) {
      final (took, status, body) = await get();
      if (took < best) best = took;
      if (status == 200) said = body;
    }
    return (best, said);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}
