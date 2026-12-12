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
/// **To a circle relay** (docs/CIRCLE_RELAYS.md in the app, section 4). A WebSocket at `/hop?relay=<relay name>`: the
/// same, to the hub of a circle relay that has no address, over the link it keeps with this relay ([toRelay],
/// hop_link.dart). The circle relay sees this relay in place of the device, and the device never learns where the
/// circle relay is; this relay never learns which circle it is for.
///
/// **How much.** Each place ([Hub.clientOf], [Hub.placeOf]) may have [mostEach] hops open at once and open
/// [mostAMinute] a minute; [mostAtOnce] run in all. One that carries nothing either way for [idle] is closed. A circle
/// relay's link carries only so many hops (hop_link.dart), and nobody signs in to open one: where it carries no more,
/// a place holding more than [fairEach] of them gives up its oldest to a place holding fewer, so a few addresses can't
/// keep a circle's members from their relay by holding every hop to it (audit of 2026-12-11, L7).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'hop_link.dart';
import 'hub.dart';
import 'peek.dart';
import 'traffic.dart';
import 'ws_door.dart';

/// Looks a host up: the addresses it names (a test gives its own).
typedef HopLookup = Future<List<InternetAddress>> Function(String host);

class Hop {
  Hop({Set<String>? to, HopLookup? lookup, this.port = 443, this.allowPrivate = false, DateTime Function()? now, this.idle = const Duration(minutes: 5), this.traffic})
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

  /// A circle relay's caps and counts (traffic.dart): each byte a hop carries comes in and goes out, so it waits its turn
  /// under both caps and counts both ways; hops are counted, never who or where to, and none is opened at the month's
  /// cap. None on the official relays.
  final Traffic? traffic;

  final HopLookup _lookup;
  final DateTime Function() _now;

  /// Two hops, for someone who asked for them (`/hop?to=<host>&hops=2`; docs/CIRCLE_RELAYS.md in the app, section 8):
  /// carries [ws] on to [host] through a public relay and the official relay at [host] (federation.dart,
  /// [Federation.secondHopVia]), the public relay seeing neither this device's address nor where it goes in the end.
  /// True where it was carried; false where no public relay could be had now. Set where stage 3's hops over links are
  /// wired in; until then a second hop is refused (503), never quietly made a single one.
  Future<bool> Function(String host, WebSocket ws)? secondHop;

  static const mostEach = 16, mostAMinute = 60, mostAtOnce = 2000;

  /// What one place may hold of a circle relay's hops and never be made to give one up for another place.
  static const fairEach = 4;

  /// The hops open to each circle relay now, by its name, the oldest first: whose each is, and how it is ended.
  final Map<String, List<({String place, void Function() end})>> _toRelays = {};

  /// How many hops are open to the circle relay named [relay] now, and how many of them are [place]'s.
  int toRelayOpen(String relay, {String? place}) => (_toRelays[relay] ?? const []).where((h) => place == null || h.place == place).length;

  /// The longest WebSocket message taken from an app: a TCP read's worth, with room.
  static const messageMost = 256 * 1024;

  /// A hop to the circle relay of that name, over its link (federation.dart, [Federation.hopTo]); null where this relay
  /// carries none.
  HopPipe? Function(String relay)? toRelay;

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
      res.write(jsonEncode({'hop': to.isNotEmpty, 'to': to.toList()..sort(), if (toRelay != null) 'relays': true}));
      return res.close();
    }
    Future<void> refuse(int status) async {
      request.response.statusCode = status;
      await request.response.close();
    }

    final relay = request.uri.queryParameters['relay'];
    final host = (request.uri.queryParameters['to'] ?? '').trim().toLowerCase();
    if (relay != null ? (toRelay == null || !RegExp(r'^[0-9a-f]{32}$').hasMatch(relay)) : !to.contains(host)) return refuse(HttpStatus.forbidden);
    // The place it is counted by, as the hub counts a connection: through the proxy in front, the last address in
    // `X-Forwarded-For` (the one that proxy saw), and an IPv6 address by its first 48 bits.
    final place = Hub.placeOf(Hub.clientOf(request.connectionInfo?.remoteAddress, request.headers['x-forwarded-for']?.last));
    if ((_open[place] ?? 0) >= mostEach || !_mayOpen(place)) return refuse(HttpStatus.tooManyRequests);
    if (_running >= mostAtOnce) return refuse(HttpStatus.serviceUnavailable);
    if (traffic?.capped ?? false) return refuse(HttpStatus.serviceUnavailable);
    if (relay != null) return _toRelay(request, relay, place);
    final hops = request.uri.queryParameters['hops'];
    if (hops != null && hops != '1' && hops != '2') return refuse(HttpStatus.badRequest);
    if (hops == '2') return _twoHops(request, host, place);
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
    traffic?.hopOpened();
    try {
      await _carry(ws, out);
    } finally {
      _running--;
      traffic?.hopClosed();
      final left = (_open[place] ?? 1) - 1;
      if (left <= 0) {
        _open.remove(place);
      } else {
        _open[place] = left;
      }
    }
  }

  /// A hop to the circle relay named [relay], over its link: refused where there is none.
  Future<void> _toRelay(HttpRequest request, String relay, String place) async {
    var far = toRelay?.call(relay);
    if (far == null) {
      // Its link carries no more. Where one place holds more of its hops than [fairEach], and more than this place
      // would with one more, that place's oldest is ended for this one (audit of 2026-12-11, L7): its app opens another,
      // and is the one refused while it holds the most.
      final open = _toRelays[relay] ?? const [];
      final each = <String, int>{};
      for (final h in open) {
        each[h.place] = (each[h.place] ?? 0) + 1;
      }
      String? most;
      for (final e in each.entries) {
        if (most == null || e.value > each[most]!) most = e.key;
      }
      if (most != null && most != place && each[most]! > fairEach && each[most]! > (each[place] ?? 0) + 1) {
        open.firstWhere((h) => h.place == most).end();
        far = toRelay?.call(relay);
      }
    }
    if (far == null) {
      request.response.statusCode = HttpStatus.notFound;
      return request.response.close();
    }
    final ws = await upgradeGuarded(request, most: messageMost, first: messageMost);
    if (ws == null) return far.end();
    _open[place] = (_open[place] ?? 0) + 1;
    _running++;
    final done = Completer<void>();
    final near = StreamPipe(ws, ws, () => ws.close());
    final pipe = far;
    late final ({String place, void Function() end}) mine;
    mine = (
      place: place,
      end: () {
        _toRelays[relay]?.remove(mine);
        near.end();
        pipe.end();
        if (!done.isCompleted) done.complete();
      },
    );
    if (far.ended) {
      near.end();
      _running--;
      _open[place] = (_open[place] ?? 1) - 1;
      if ((_open[place] ?? 0) <= 0) _open.remove(place);
      return;
    }
    splice(near, far);
    (_toRelays[relay] ??= []).add(mine);
    // Whichever ends first ends the other ([splice]); either way it is no longer counted.
    for (final p in [near, far]) {
      final then = p.onEnd;
      p.onEnd = () {
        then?.call();
        if (!done.isCompleted) done.complete();
      };
    }
    try {
      await done.future;
    } finally {
      _toRelays[relay]?.remove(mine);
      if (_toRelays[relay]?.isEmpty ?? false) _toRelays.remove(relay);
      _running--;
      final left = (_open[place] ?? 1) - 1;
      if (left <= 0) {
        _open.remove(place);
      } else {
        _open[place] = left;
      }
    }
  }

  /// A hop asked for with a second ([secondHop]): refused where there is none to be had.
  Future<void> _twoHops(HttpRequest request, String host, String place) async {
    final second = secondHop;
    if (second == null) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      return request.response.close();
    }
    final ws = await upgradeGuarded(request, most: messageMost, first: messageMost);
    if (ws == null) return;
    _open[place] = (_open[place] ?? 0) + 1;
    _running++;
    try {
      if (!await second(host, ws)) await ws.close(4503, 'no second hop').catchError((_) {});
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
    final t = traffic;
    Stream<List<int>> paced(Stream<List<int>> s) => t == null
        ? s
        : s.asyncMap((b) async {
            await t.into(b.length);
            await t.out(b.length);
            t.kind(TrafficKind.hops, b.length * 2);
            return b;
          });
    unawaited(out.addStream(paced(fromApp.stream)).catchError((_) {}).whenComplete(finish));
    final toAppDone = ws.addStream(paced(toApp.stream)).catchError((_) {}).whenComplete(() async {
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
