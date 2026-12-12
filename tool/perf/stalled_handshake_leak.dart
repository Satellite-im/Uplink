// Does a relay status check whose TLS handshake stalls leave its socket open? (perf audit, 2026-12-11)
//
// A local server accepts connections and never answers, so the handshake hangs and HttpClient's connectionTimeout
// fires, as it does where a relay is slow or the machine is starved. The check is official_relays_io.dart's `_ask`,
// run as the app runs it (Isolate.run) or on the main isolate. The server counts the connections the client closed.
//
//   dart run tool/perf/stalled_handshake_leak.dart [aside|main] [rounds] [gc]
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

Future<bool> ask(Uri url) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 2)
    ..idleTimeout = const Duration(seconds: 10)
    ..maxConnectionsPerHost = 1;
  try {
    final req = await client.getUrl(url);
    await (await req.close()).drain<void>();
    return true;
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
}

Future<void> main(List<String> args) async {
  final mode = args.isEmpty ? 'aside' : args[0];
  final rounds = args.length > 1 ? int.parse(args[1]) : 3;
  final gc = args.length > 2 && args[2] == 'gc';
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  var accepted = 0, closed = 0;
  server.listen((s) {
    accepted++;
    s.listen((_) {}, onDone: () { closed++; s.destroy(); }, onError: (_) { closed++; s.destroy(); });
  });
  final url = Uri.parse('https://127.0.0.1:${server.port}/mesh');
  for (var r = 1; r <= rounds; r++) {
    await Future.wait([for (var i = 0; i < 20; i++) mode == 'main' ? ask(url) : Isolate.run(() => ask(url))]);
    await Future<void>.delayed(const Duration(seconds: 1));
    print('round $r ($mode): accepted $accepted, closed by the client $closed, left open ${accepted - closed}');
  }
  for (var w = 5; w <= 30; w += 5) {
    await Future<void>.delayed(const Duration(seconds: 5));
    if (gc) {
      // Churn the heap so old-generation collections run.
      var keep = <List<int>>[];
      for (var i = 0; i < 400; i++) { keep.add(List.filled(100000, i)); if (keep.length > 50) keep = []; }
    }
    print('after ${w}s${gc ? ' (with garbage made)' : ''}: left open ${accepted - closed}');
  }
  await server.close();
  exit(0);
}
