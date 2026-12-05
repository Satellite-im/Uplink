/// A hop: this relay carrying an app's connection on to another relay, so that relay sees this one's address and not
/// the device's (Matt, 2026-12-04: "also enable both the relay hop AND an option for Tor"). Apple's Private Relay and
/// a two-hop VPN work the same way: this relay sees who connected (their address) and to which relay, never what they
/// say, which is sealed end to end inside TLS to the relay they reach; that relay sees what an app may show it, and
/// this relay's address in place of the device's. It hides something only where the two are kept by different people.
///
/// - `GET /hop`: whether this relay carries hops, and to where: `{"hop": true, "to": ["satellite.im", ...]}`.
/// - A WebSocket at `/hop?to=<relay>`: once open, its binary messages are the bytes of a TCP connection to `<relay>`
///   on port 443, both ways, until either end closes. Nothing is read, kept or logged; the app speaks TLS to the relay
///   reached through it.
///
/// **Only to relays.** A hop goes only to a host on its keeper's list ([to], `GHOST_HOP_TO`; satellite.im and gogho.st
/// unless set), only on port 443, and only where every address the name gives is on the public internet (peek.dart's
/// [Peek.isPublic]) and the connection is made to the address looked at: a hop is never a way into this relay's own
/// network, nor a general proxy for the internet.
///
/// **How much.** Each place ([Hub.clientOf]) may have [mostEach] hops open at once and open [mostAMinute] a minute;
/// [mostAtOnce] run in all. One that carries nothing either way for [idle] is closed.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'hub.dart';
import 'peek.dart';
import 'ws_door.dart';

/// Looks a host up: the addresses it names (a test gives its own).
typedef HopLookup = Future<List<InternetAddress>> Function(String host);

class Hop {
  Hop({Set<String>? to, HopLookup? lookup, this.port = 443, this.allowPrivate = false, DateTime Function()? now, this.idle = const Duration(minutes: 5)})
      : to = to ?? const {'satellite.im', 'gogho.st'},
        _lookup = lookup ?? InternetAddress.lookup,
        _now = now ?? DateTime.now;

  /// The relays a hop goes to, by host name.
  final Set<String> to;

  /// The port connected to: 443, the relays' own (a test's server is on another).
  final int port;

  /// Lets private addresses through (a test's server on this machine); never set by the relay itself.
  final bool allowPrivate;

  /// How long a hop that carries nothing either way stays open.
  final Duration idle;

  final HopLookup _lookup;
  final DateTime Function() _now;

  static const mostEach = 16, mostAMinute = 60, mostAtOnce = 2000;

  /// The longest WebSocket message taken from an app: a TCP read's worth, with room.
  static const messageMost = 256 * 1024;

  final Map<String, int> _open = {};
  final Map<String, ({int minute, int count})> _opened = {};
  int _running = 0;

  /// How many hops are open now, in all.
  int get running => _running;

  /// From the relay's environment: null unless `GHOST_HOP=on`; `GHOST_HOP_TO`, host names with commas between, is
  /// where hops go (Uplink's own relay, at satellite.im or at gogho.st as builds from before dial it, unless set).
  static Hop? fromEnvironment(Map<String, String> env) {
    if ((env['GHOST_HOP'] ?? '').trim().toLowerCase() != 'on') return null;
    final named = {for (final h in (env['GHOST_HOP_TO'] ?? '').split(',')) if (h.trim().isNotEmpty) h.trim().toLowerCase()};
    return Hop(to: named.isEmpty ? null : named);
  }

  /// Serves [request], whose path is `/hop`: what this hop goes to, or a hop itself.
  Future<void> handle(HttpRequest request) async {
    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      final res = request.response;
      if (request.method != 'GET' && request.method != 'HEAD') {
        res.statusCode = HttpStatus.methodNotAllowed;
        return res.close();
      }
      res.headers.contentType = ContentType.json;
      res.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      res.write(jsonEncode({'hop': true, 'to': to.toList()..sort()}));
      return res.close();
    }
    Future<void> refuse(int status) async {
      request.response.statusCode = status;
      await request.response.close();
    }

    final host = (request.uri.queryParameters['to'] ?? '').trim().toLowerCase();
    if (!to.contains(host)) return refuse(HttpStatus.forbidden);
    final place = Hub.clientOf(request.connectionInfo?.remoteAddress, request.headers.value('x-forwarded-for'));
    if ((_open[place] ?? 0) >= mostEach || !_mayOpen(place)) return refuse(HttpStatus.tooManyRequests);
    if (_running >= mostAtOnce) return refuse(HttpStatus.serviceUnavailable);
    final address = await _publicAddressOf(host);
    if (address == null) return refuse(HttpStatus.badGateway);
    final Socket out;
    try {
      out = await Socket.connect(address, port, timeout: const Duration(seconds: 8));
    } catch (_) {
      return refuse(HttpStatus.badGateway);
    }
    final ws = await upgradeGuarded(request, most: messageMost, first: messageMost);
    if (ws == null) {
      out.destroy();
      return;
    }
    _open[place] = (_open[place] ?? 0) + 1;
    _running++;
    try {
      await _carry(ws, out);
    } finally {
      _running--;
      final left = (_open[place] ?? 1) - 1;
      if (left <= 0) {
        _open.remove(place);
      } else {
        _open[place] = left;
      }
    }
  }

  /// Carries bytes between [ws] and [out] until either closes, or neither says anything for [idle].
  Future<void> _carry(WebSocket ws, Socket out) async {
    final done = Completer<void>();
    var last = _now();
    // Each side's bytes go on as they come; one that can't take them as fast pauses the other (addStream), so nothing
    // piles up here. The WebSocket is closed only once what was going to it has ended (it can't be closed while a
    // stream is being added to it).
    final fromApp = StreamController<List<int>>();
    final toApp = StreamController<List<int>>();
    void finish() {
      if (done.isCompleted) return;
      done.complete();
      out.destroy();
      unawaited(fromApp.close());
      unawaited(toApp.close());
    }

    ws.listen(
      (m) {
        if (m is! List<int>) return finish(); // text has no place on a hop
        last = _now();
        if (!fromApp.isClosed) fromApp.add(m);
      },
      onDone: finish,
      onError: (_) => finish(),
      cancelOnError: true,
    );
    out.listen(
      (b) {
        last = _now();
        if (!toApp.isClosed) toApp.add(b);
      },
      onDone: finish,
      onError: (_) => finish(),
      cancelOnError: true,
    );
    unawaited(out.addStream(fromApp.stream).catchError((_) {}).whenComplete(finish));
    final toAppDone = ws.addStream(toApp.stream).catchError((_) {}).whenComplete(() async {
      finish();
      await ws.close().catchError((_) {});
    });
    final watch = Timer.periodic(idle ~/ 5 < const Duration(seconds: 1) ? const Duration(seconds: 1) : idle ~/ 5, (_) {
      if (_now().difference(last) >= idle) finish();
    });
    await done.future;
    watch.cancel();
    await toAppDone.timeout(const Duration(seconds: 5), onTimeout: () {});
  }

  bool _mayOpen(String place) {
    final minute = _now().millisecondsSinceEpoch ~/ 60000;
    if (_opened.length > 50000) _opened.removeWhere((_, v) => v.minute != minute);
    final had = _opened[place];
    final count = had == null || had.minute != minute ? 0 : had.count;
    if (count >= mostAMinute) return false;
    _opened[place] = (minute: minute, count: count + 1);
    return true;
  }

  /// The address to connect to for [host]: the first it names, where every one it names is public; else null.
  Future<InternetAddress?> _publicAddressOf(String host) async {
    List<InternetAddress> all;
    try {
      all = await _lookup(host).timeout(const Duration(seconds: 5));
    } catch (_) {
      return null;
    }
    if (all.isEmpty) return null;
    if (!allowPrivate && !all.every(Peek.isPublic)) return null;
    return all.first;
  }
}
