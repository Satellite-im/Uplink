/// Asking an official relay how it stands, off the web (official_relays.dart): `/mesh` twice on one connection, the
/// second timed, so the time is the way there and back and not the connection's making.
library;

import 'dart:convert';
import 'dart:io';

import 'official_relays.dart';

Future<({int ms, Map<String, Object?>? mesh})?> askRelay(OfficialRelay relay) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5)
    ..idleTimeout = const Duration(seconds: 5)
    ..userAgent = 'Uplink';
  try {
    Future<(int, String)> get() async {
      final req = await client.getUrl(relay.meshUrl);
      final res = await req.close();
      final body = await res.transform(utf8.decoder).join();
      return (res.statusCode, body);
    }

    await get();
    final watch = Stopwatch()..start();
    final (status, body) = await get();
    watch.stop();
    return (ms: watch.elapsedMilliseconds, mesh: status == 200 ? OfficialRelays.meshFrom(body) : null);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}
