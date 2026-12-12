/// What the app asks of a service on the internet, passed on by the relay, so the service sees the relay's address and
/// not the device's (Matt, 2026-12-04: "Close the three leaks"). The two that use it: usage events to PostHog
/// (usage_pass.dart, `/usage`) and a wallet's questions to a chain's public servers (chain_pass.dart, `/chain`). Link
/// previews (peek.dart) came first and fetch any public page; these two go only to the services their keeper names.
///
/// Each answer carries `x-relay-pass: <what>` ([passHeader]), so the app tells a relay that passed its request on
/// from one from before these that answered anything else (an older relay answers every plain request it has no
/// route for with 200 and its own name).
///
/// **What they keep.** Nothing: no log of who asked, no copy of what was asked or answered. The request goes on with
/// none of the asker's headers, address included: only its body, as JSON, with the relay's own user agent.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// The header every passed-on answer carries, naming what passed it ([PassOn.what]).
const passHeader = 'x-relay-pass';

/// What one request passed on came back as: the service's status, its kind, and at most [PassOn.mostOut] of its body.
typedef Passed = ({int status, String type, Uint8List body});

/// Sends [body] on to [to] as JSON: what came back, or null where nothing did or it was longer than [most].
typedef PassSend = Future<Passed?> Function(Uri to, Uint8List body, int most);

/// The part both share: how often a place may ask, how many run at once, how long a request and an answer may be.
class PassOn {
  PassOn({required this.what, required this.mostIn, required this.mostOut, this.mostAMinute = 120, this.mostAtOnce = 32, this.mostAtOnceAPlace = 8, PassSend? send, DateTime Function()? now})
      : _send = send ?? sendJson,
        _now = now ?? DateTime.now;

  /// What this passes on (`usage`, `chain`): said in [passHeader].
  final String what;

  /// The longest request taken, and the longest answer given back.
  final int mostIn, mostOut;

  /// How often each place may ask in a minute, and how many requests are passed on at once in all.
  final int mostAMinute, mostAtOnce;

  /// How many of [mostAtOnce] one place may have under way ([pass]'s `place`): a quarter. Before, one address holding
  /// 32 slow requests open (each may take twenty seconds) left everyone else 503 (audit of 2026-12-11, L28). A wallet
  /// asks a few things at once and each is answered in well under a second, so eight at a time is far over what one
  /// household, or an office behind one address, has under way.
  final int mostAtOnceAPlace;
  final Map<String, int> _runningAt = {};

  final PassSend _send;
  final DateTime Function() _now;
  final Map<String, ({int minute, int count})> _asked = {};
  int _running = 0;

  /// The user agent the relay passes requests on with: its own, the same for everyone.
  static const userAgent = 'UplinkRelay/1.0';

  /// Answers [request] with [status] and nothing else, [passHeader] said.
  Future<void> refuse(HttpRequest request, int status) async {
    final res = request.response;
    res.statusCode = status;
    res.headers.set(passHeader, what);
    res.headers.set(HttpHeaders.cacheControlHeader, 'private, no-store');
    await res.close();
  }

  /// Whether [place] may ask once more this minute; counts it where it may.
  bool mayAsk(String place) {
    final minute = _now().millisecondsSinceEpoch ~/ 60000;
    if (_asked.length > 50000) _asked.removeWhere((_, v) => v.minute != minute);
    final had = _asked[place];
    final count = had == null || had.minute != minute ? 0 : had.count;
    if (count >= mostAMinute) return false;
    _asked[place] = (minute: minute, count: count + 1);
    return true;
  }

  /// [request]'s body, at most [mostIn]; null where it is longer, or never finishes coming within fifteen seconds. A
  /// body too long is read to its end and dropped (up to sixteen megabytes, past which the connection is closed), so
  /// the asker hears the refusal rather than a connection cut mid-send.
  Future<Uint8List?> bodyOf(HttpRequest request) async {
    final read = BytesBuilder(copy: false);
    var seen = 0;
    try {
      await for (final piece in request.timeout(const Duration(seconds: 15))) {
        seen += piece.length;
        if (seen <= mostIn) read.add(piece);
        if (seen > 16 << 20) {
          request.response.headers.set(HttpHeaders.connectionHeader, 'close');
          return null;
        }
      }
    } on TimeoutException {
      return null;
    }
    return seen > mostIn ? null : read.takeBytes();
  }

  /// Passes [body] on to [to] and answers [request] with what came back: its status, kind and body, [passHeader]
  /// said. 502 where the service couldn't be reached or answered too much, 504 where it took longer than twenty
  /// seconds, 503 where [mostAtOnce] are already under way, or [mostAtOnceAPlace] of them for [place] (the address the
  /// asker counts as; '' where the caller doesn't say, and then only the whole is counted).
  Future<void> pass(HttpRequest request, Uri to, Uint8List body, {String place = ''}) async {
    if (_running >= mostAtOnce) return refuse(request, HttpStatus.serviceUnavailable);
    if (place.isNotEmpty && (_runningAt[place] ?? 0) >= mostAtOnceAPlace) return refuse(request, HttpStatus.serviceUnavailable);
    _running++;
    if (place.isNotEmpty) _runningAt[place] = (_runningAt[place] ?? 0) + 1;
    try {
      final got = await _send(to, body, mostOut).timeout(const Duration(seconds: 20));
      if (got == null) return refuse(request, HttpStatus.badGateway);
      final res = request.response;
      res.statusCode = got.status;
      res.headers.set(passHeader, what);
      res.headers.set(HttpHeaders.cacheControlHeader, 'private, no-store');
      res.headers.set('x-content-type-options', 'nosniff');
      res.headers.set(HttpHeaders.contentTypeHeader, got.type);
      res.headers.contentLength = got.body.length;
      res.add(got.body);
      await res.close();
    } on TimeoutException {
      await refuse(request, HttpStatus.gatewayTimeout);
    } catch (_) {
      await refuse(request, HttpStatus.badGateway);
    } finally {
      _running--;
      if (place.isNotEmpty) {
        final left = (_runningAt[place] ?? 1) - 1;
        left > 0 ? _runningAt[place] = left : _runningAt.remove(place);
      }
    }
  }

  /// dart:io's POST of [body] as JSON to [to], with nothing of the asker's: what came back, or null where it was
  /// longer than [most] or couldn't be had.
  static Future<Passed?> sendJson(Uri to, Uint8List body, int most) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6)
      ..userAgent = userAgent
      ..autoUncompress = true;
    try {
      final req = await client.postUrl(to).timeout(const Duration(seconds: 8));
      req.followRedirects = false;
      req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      req.contentLength = body.length;
      req.add(body);
      final res = await req.close().timeout(const Duration(seconds: 15));
      final read = BytesBuilder(copy: false);
      await for (final piece in res.timeout(const Duration(seconds: 15))) {
        read.add(piece);
        if (read.length > most) return null;
      }
      final type = res.headers.contentType;
      return (status: res.statusCode, type: type == null ? 'application/json' : type.toString(), body: read.takeBytes());
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
