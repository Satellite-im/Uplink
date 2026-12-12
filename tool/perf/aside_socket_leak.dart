// Whether a relay asked how it stands on an isolate of its own (lib/net/official_relays_io.dart: an HttpClient made,
// used and force-closed inside `Isolate.run`) leaves its connection open after the isolate is gone
// (docs/performance-audit-2.md). Asks a few relays' public /mesh, as every running app does every 20 s, a few rounds,
// and counts this process's own open connections to port 443 after each. `how` is `as-app` (the app's code as it is),
// `wait` (the same, with a turn of the event loop after the close before the isolate ends) or `main` (no isolate).
//
//     dart compile exe tool/perf/aside_socket_leak.dart -o /tmp/leak && /tmp/leak as-app
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

Future<(int, String?)?> ask(Uri url, {bool wait = false}) async {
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
    if (wait) await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

int open() {
  final r = Process.runSync('lsof', ['-nP', '-a', '-p', '$pid', '-iTCP']);
  return const LineSplitter().convert('${r.stdout}').where((l) => l.contains(':443')).length;
}

Future<void> main(List<String> args) async {
  final how = args.isEmpty ? 'as-app' : args.first;
  final urls = [for (final c in ['ewr', 'fra', 'lhr', 'nrt', 'syd']) Uri.parse('https://$c.deepspaceshipping.co/mesh')];
  stdout.writeln('$how: open before ${open()}');
  for (var round = 1; round <= 5; round++) {
    final got = await Future.wait(urls.map((u) => switch (how) {
          'main' => ask(u),
          'wait' => Isolate.run(() => ask(u, wait: true)),
          _ => Isolate.run(() => ask(u)),
        }));
    await Future<void>.delayed(const Duration(seconds: 2));
    stdout.writeln('$how: round $round answered ${got.where((g) => g?.$2 != null).length} of ${urls.length} (${got.map((g) => g?.$1).join(' ')} ms); open connections now ${open()}');
  }
  await Future<void>.delayed(const Duration(seconds: 12));
  stdout.writeln('$how: 12 s later, open ${open()}');
}
