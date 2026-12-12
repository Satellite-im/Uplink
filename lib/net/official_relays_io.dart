/// Asking the official relays how they stand, off the web (official_relays.dart). On an isolate of its own, so the
/// time is the network's and not the app's busy main isolate's (Matt, 2026-12-06, of a phone showing Seattle at 2,432
/// ms where the way there and back is under 100: "The relays have insane latency"): one connection to each, `/mesh`
/// asked once to make it, then three more times, each timed to its answer's first line, the least kept.
///
/// One isolate for a round, all the relays asked in it at once (they were an isolate each: sixty a minute), and each
/// over a socket this code holds itself, with no HttpClient between. dart:io's HttpClient, and SecureSocket.connect
/// under it, cannot close a connection whose TLS handshake is not done when the time is up: the socket is out of
/// anyone's reach and stays open for good. A relay slow to answer, a network that changed, a laptop woken or a
/// machine too busy to run the handshake each left one, and Matt's Mac held 176 of them an hour and a half after the
/// app started (docs/performance-audit-2.md, 2026-12-11). Here the TCP socket is kept in hand and closed whatever
/// became of the TLS over it.
///
/// Not while the app hides this device's address ([Tunnel.on], Tor or a hop): an isolate aside (runAside) has none of
/// the main one's [HttpOverrides], so it would go straight out and show every relay this address. Then each is asked
/// here, through the tunnel as everything else is, and the time is the tunnel's way there (seconds through Tor),
/// which is the truth of how far each relay is from the app.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../aside.dart';
import 'official_relays.dart';
import 'tunnel/tunnel.dart' show Tunnel;

Future<({int ms, Map<String, Object?>? mesh})?> askRelay(OfficialRelay relay) async => (await askRelays([relay])).single;

/// Every one of [relays] asked at once; null for one that did not answer.
Future<List<({int ms, Map<String, Object?>? mesh})?>> askRelays(List<OfficialRelay> relays) async {
  final urls = [for (final r in relays) r.meshUrl];
  final got = Tunnel.instance.on ? await Future.wait(urls.map(_askThroughTunnel)) : await runAside(() => Future.wait(urls.map(askMeshDirect)));
  return [for (final r in got) r == null ? null : (ms: r.$1, mesh: r.$2 == null ? null : OfficialRelays.meshFrom(r.$2!))];
}

/// How long a relay is given to be connected to (TCP, then TLS, each), and to answer everything asked of it.
const _connectWithin = Duration(seconds: 5), _allWithin = Duration(seconds: 7);

/// The most a relay's answer may be: `/mesh` is a few kilobytes.
const _most = 1 << 20;

/// `/mesh` at [url] asked four times over one connection held here: the least time to an answer's first line, and the
/// last answer that was a 200. Null where it could not be reached, or said nothing that is HTTP, in time. The socket
/// is closed before this returns, whatever happened.
@visibleForTesting
Future<(int, String?)?> askMeshDirect(Uri url, {Duration connectWithin = _connectWithin, Duration allWithin = _allWithin}) async {
  final secure = url.scheme == 'https';
  RawSocket? tcp;
  _Wire? wire;
  try {
    final sock = tcp = await RawSocket.connect(url.host, url.hasPort ? url.port : (secure ? 443 : 80), timeout: connectWithin);
    final over = secure ? await RawSecureSocket.secure(sock, host: url.host).timeout(connectWithin) : sock;
    final w = wire = _Wire(over);
    return await () async {
      final first = await w.get(url);
      var best = first.$1;
      var said = first.$2 == 200 ? first.$3 : null;
      for (var i = 0; i < 3; i++) {
        final (took, status, body) = await w.get(url);
        if (took < best) best = took;
        if (status == 200) said = body;
      }
      return (best, said);
    }().timeout(allWithin);
  } catch (_) {
    return null;
  } finally {
    wire?.close();
    // The TCP socket itself, last and always: the one thing that lets go of a handshake nobody is waiting for.
    try {
      tcp?.shutdown(SocketDirection.both);
    } catch (_) {}
    try {
      await tcp?.close();
    } catch (_) {}
  }
}

/// HTTP/1.1 GETs over a raw socket, one after another on the one connection: as much of HTTP as a relay's `/mesh`
/// (and the web server in front of it) speaks.
class _Wire {
  _Wire(this._socket) {
    _sub = _socket.listen(_on, onError: (Object e) => _end(), onDone: _end, cancelOnError: true);
  }

  final RawSocket _socket;
  late final StreamSubscription<RawSocketEvent> _sub;
  final List<int> _held = [];
  List<int> _unsent = const [];
  bool _ended = false;
  Completer<void>? _waiting;

  void _on(RawSocketEvent e) {
    if (e == RawSocketEvent.read) {
      final got = _socket.read();
      if (got == null || got.isEmpty) return;
      _held.addAll(got);
      if (_held.length > _most) return _end();
      _wake();
    } else if (e == RawSocketEvent.write) {
      _send();
    } else {
      _end();
    }
  }

  void _end() {
    _ended = true;
    _wake();
  }

  void _wake() {
    final w = _waiting;
    _waiting = null;
    w?.complete();
  }

  void _send() {
    if (_unsent.isEmpty) return;
    final n = _socket.write(_unsent);
    _unsent = n >= _unsent.length ? const [] : _unsent.sublist(n);
    if (_unsent.isNotEmpty) _socket.writeEventsEnabled = true;
  }

  /// Until more has come; thrown out of where the connection ended first.
  Future<void> _more() {
    if (_ended) throw const SocketException('the relay closed the connection');
    return (_waiting ??= Completer<void>()).future;
  }

  /// The line that ends at the first CRLF, taken off what is held.
  Future<String> _line() async {
    while (true) {
      for (var i = 0; i + 1 < _held.length; i++) {
        if (_held[i] == 13 && _held[i + 1] == 10) {
          final line = latin1.decode(_held.sublist(0, i));
          _held.removeRange(0, i + 2);
          return line;
        }
      }
      await _more();
    }
  }

  Future<List<int>> _bytes(int n) async {
    if (n < 0 || n > _most) throw const FormatException('too long an answer');
    while (_held.length < n) {
      await _more();
    }
    final out = _held.sublist(0, n);
    _held.removeRange(0, n);
    return out;
  }

  /// One GET of [url]: the milliseconds to its answer's first line, its status and its body.
  Future<(int, int, String)> get(Uri url) async {
    final path = url.path.isEmpty ? '/' : url.path;
    _unsent = latin1.encode('GET $path${url.hasQuery ? '?${url.query}' : ''} HTTP/1.1\r\nHost: ${url.host}${url.hasPort ? ':${url.port}' : ''}\r\nUser-Agent: Uplink\r\nAccept: application/json\r\n\r\n');
    final watch = Stopwatch()..start();
    _send();
    final first = (await _line()).split(' ');
    final took = watch.elapsedMilliseconds;
    final status = first.length > 1 && first[0].startsWith('HTTP/1.') ? int.tryParse(first[1]) : null;
    if (status == null) throw const FormatException('not an answer in HTTP');
    int? length;
    var chunked = false, toEnd = false;
    while (true) {
      final h = await _line();
      if (h.isEmpty) break;
      final colon = h.indexOf(':');
      if (colon < 0) continue;
      final name = h.substring(0, colon).trim().toLowerCase(), value = h.substring(colon + 1).trim().toLowerCase();
      if (name == 'content-length') length = int.tryParse(value);
      if (name == 'transfer-encoding' && value.contains('chunked')) chunked = true;
      if (name == 'connection' && value.contains('close')) toEnd = true;
    }
    final body = <int>[];
    if (status == 204 || status == 304 || status ~/ 100 == 1) {
      // No body follows these.
    } else if (chunked) {
      while (true) {
        final size = int.tryParse((await _line()).split(';').first.trim(), radix: 16);
        if (size == null) throw const FormatException('a chunk with no length');
        if (size == 0) {
          while ((await _line()).isNotEmpty) {}
          break;
        }
        body.addAll(await _bytes(size));
        if (body.length > _most) throw const FormatException('too long an answer');
        await _line();
      }
    } else if (length != null) {
      body.addAll(await _bytes(length));
    } else {
      // Neither said: the body is everything until the relay closes, and nothing can be asked after it.
      while (!_ended) {
        await _more().catchError((Object _) {});
      }
      body.addAll(_held);
      _held.clear();
      toEnd = true;
    }
    if (toEnd) _ended = true;
    return (took, status, utf8.decode(body, allowMalformed: true));
  }

  void close() {
    _ended = true;
    unawaited(_sub.cancel().catchError((Object _) {}));
    try {
      _socket.shutdown(SocketDirection.both);
    } catch (_) {}
    unawaited(_socket.close().then<void>((_) {}, onError: (Object _) {}));
  }
}

/// The same asking through the tunnel, by the HttpClient the app's overrides make (the tunnel's own connection, to the
/// proxy on this device).
Future<(int, String?)?> _askThroughTunnel(Uri url) async {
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
