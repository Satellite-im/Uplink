/// A link's page and its picture, fetched by the relay for the app's link previews, so the site a link goes to sees the
/// relay's address and not the reader's (Matt, 2026-12-04: "Close the link preview gap"). Before this the app fetched
/// every link in a message itself, as the message was shown: whoever could put a link in a chat someone read (a stranger
/// in a circle's space) could point it at a server of their own and collect the address of everyone who read it,
/// without a call and without anyone pressing anything.
///
/// - `GET /peek?u=<address>`: the page (or an oEmbed answer), as the site gave it: its status, and at most half a
///   megabyte of it, where it is text, HTML or JSON.
/// - `GET /peek/picture?u=<address>`: a picture, at most eight megabytes, where the site says it is one (not SVG).
///
/// **Only the public internet.** An address is looked up here and refused unless every address it names is a public
/// one (no loopback, private, link-local, shared, documentation or multicast range, in IPv4 or IPv6, nor IPv4 written
/// inside IPv6), on port 80 or 443 only; the connection is made to the address that was looked at, so a name can't
/// look public and then point inward. Redirects are followed here, four at most, each looked at the same way.
///
/// **What it keeps.** Nothing: no log of who asked for what, no copy of a page. Each place ([Hub.clientOf]) may ask
/// [mostAMinute] times a minute, and [mostAtOnce] fetches run at once in all.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'hub.dart';

/// Looks a host up: the addresses it names.
typedef PeekLookup = Future<List<InternetAddress>> Function(String host);

class Peek {
  Peek({PeekLookup? lookup, DateTime Function()? now, this.allowPrivate = false})
      : _lookup = lookup ?? InternetAddress.lookup,
        _now = now ?? DateTime.now;

  final PeekLookup _lookup;
  final DateTime Function() _now;

  /// Lets private addresses through (a test's server on this machine); never set by the relay itself.
  final bool allowPrivate;

  static const mostAMinute = 120, mostAtOnce = 32, mostRedirects = 4;
  static const pageMost = 512 * 1024, pictureMost = 8 << 20;
  static const userAgent = 'Mozilla/5.0 (compatible; UplinkLinkPreview/1.0)';

  final Map<String, ({int minute, int count})> _asked = {};
  int _running = 0;

  /// Serves [request], whose path is `/peek` or `/peek/picture` ([segments]).
  Future<void> handle(HttpRequest request, List<String> segments) async {
    final res = request.response;
    res.headers.set(HttpHeaders.cacheControlHeader, 'private, no-store');
    res.headers.set('x-content-type-options', 'nosniff');
    Future<void> refuse(int status) async {
      res.statusCode = status;
      await res.close();
    }

    final picture = segments.length == 2 && segments[1] == 'picture';
    if (segments.length > 2 || (segments.length == 2 && !picture)) return refuse(HttpStatus.notFound);
    if (request.method != 'GET' && request.method != 'HEAD') return refuse(HttpStatus.methodNotAllowed);
    final url = Uri.tryParse(request.uri.queryParameters['u'] ?? '');
    if (url == null || !_shapeOk(url)) return refuse(HttpStatus.badRequest);
    // The proxy's own line, the last (audit of 2026-12-11: read as one value, a request with two such lines threw and
    // was never answered), and counted by place as the hub counts ([Hub.placeOf]).
    if (!_mayAsk(Hub.placeOf(Hub.clientOf(request.connectionInfo?.remoteAddress, request.headers['x-forwarded-for']?.last)))) return refuse(HttpStatus.tooManyRequests);
    if (_running >= mostAtOnce) return refuse(HttpStatus.serviceUnavailable);
    _running++;
    try {
      final got = await fetch(url, picture: picture).timeout(const Duration(seconds: 20));
      if (got == null) return refuse(HttpStatus.badGateway);
      res.statusCode = got.status;
      res.headers.set(HttpHeaders.contentTypeHeader, got.type);
      if (picture) res.headers.set(HttpHeaders.cacheControlHeader, 'private, max-age=3600');
      res.headers.contentLength = got.body.length;
      if (request.method == 'GET') res.add(got.body);
      await res.close();
    } on TimeoutException {
      await refuse(HttpStatus.gatewayTimeout);
    } catch (_) {
      await refuse(HttpStatus.badGateway);
    } finally {
      _running--;
    }
  }

  /// The port connected to for [u]: its own (a test's server is on another).
  int portFor(Uri u) => u.port;

  /// Whether [place] may ask once more this minute; counts it where it may.
  bool _mayAsk(String place) {
    final minute = _now().millisecondsSinceEpoch ~/ 60000;
    if (_asked.length > 50000) _asked.removeWhere((_, v) => v.minute != minute);
    final had = _asked[place];
    final count = had == null || had.minute != minute ? 0 : had.count;
    if (count >= mostAMinute) return false;
    _asked[place] = (minute: minute, count: count + 1);
    return true;
  }

  /// An address a preview may be fetched from: http or https, a host, port 80 or 443, no name and password.
  static bool _shapeOk(Uri u) =>
      (u.scheme == 'https' || u.scheme == 'http') && u.host.isNotEmpty && u.userInfo.isEmpty && (u.port == 443 || u.port == 80) && u.toString().length <= 4096;

  /// The page or picture at [url], redirects followed and every hop looked at: its status, type and body. Null where
  /// it can't be fetched, isn't on the public internet, or isn't what was asked for.
  Future<({int status, String type, Uint8List body})?> fetch(Uri url, {required bool picture}) async {
    var at = url;
    for (var hop = 0; hop <= mostRedirects; hop++) {
      if (!_shapeOk(at)) return null;
      final address = await _publicAddressOf(at.host);
      if (address == null) return null;
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 6)
        ..userAgent = userAgent
        ..autoUncompress = true;
      // To the address looked at, never the name looked up again; TLS still checks the certificate against the name.
      client.connectionFactory = (uri, proxyHost, proxyPort) async {
        final task = await Socket.startConnect(address, portFor(uri));
        if (uri.scheme != 'https') return task;
        return ConnectionTask.fromSocket(task.socket.then((s) => SecureSocket.secure(s, host: uri.host)), task.cancel);
      };
      try {
        final req = await client.getUrl(at).timeout(const Duration(seconds: 8));
        req.followRedirects = false;
        req.headers.set(HttpHeaders.acceptHeader, picture ? 'image/avif,image/webp,image/png,image/jpeg,image/gif,image/*;q=0.8' : 'text/html,application/json;q=0.9,*/*;q=0.5');
        final res = await req.close().timeout(const Duration(seconds: 8));
        if (res.isRedirect || (res.statusCode >= 300 && res.statusCode < 400)) {
          final to = res.headers.value(HttpHeaders.locationHeader);
          await res.drain<void>().catchError((_) {});
          if (to == null) return null;
          at = at.resolve(to);
          continue;
        }
        final type = (res.headers.contentType?.mimeType ?? '').toLowerCase();
        final most = picture ? pictureMost : pageMost;
        if (picture ? (!type.startsWith('image/') || type.contains('svg')) : !(type.startsWith('text/') || type.contains('json') || type.contains('html') || type.isEmpty)) {
          await res.drain<void>().catchError((_) {});
          return picture ? null : (status: HttpStatus.unsupportedMediaType, type: 'text/plain', body: Uint8List(0));
        }
        final read = BytesBuilder(copy: false);
        await for (final piece in res.timeout(const Duration(seconds: 8))) {
          read.add(piece);
          if (read.length > most) {
            // A picture too large is none; a page's head is near its top, so the start of it is enough.
            if (picture) return null;
            break;
          }
        }
        var body = read.takeBytes();
        if (body.length > most) body = Uint8List.sublistView(body, 0, most);
        final charset = res.headers.contentType?.charset;
        return (status: res.statusCode, type: picture ? type : '${type.isEmpty ? 'text/plain' : type}; charset=${charset ?? 'utf-8'}', body: body);
      } finally {
        client.close(force: true);
      }
    }
    return null;
  }

  /// The address to fetch from for [host]: the first it names, where every one it names is public; else null.
  Future<InternetAddress?> _publicAddressOf(String host) async {
    final literal = InternetAddress.tryParse(host.startsWith('[') ? host.substring(1, host.length - 1) : host);
    List<InternetAddress> all;
    if (literal != null) {
      all = [literal];
    } else {
      try {
        all = await _lookup(host).timeout(const Duration(seconds: 5));
      } catch (_) {
        return null;
      }
    }
    if (all.isEmpty) return null;
    if (!allowPrivate && !all.every(isPublic)) return null;
    return all.first;
  }

  /// Whether [a] is on the public internet: not loopback, private, shared (CGNAT), link-local, documentation,
  /// benchmarking, multicast or reserved, nor any of those written inside IPv6.
  static bool isPublic(InternetAddress a) {
    final b = a.rawAddress;
    if (a.type == InternetAddressType.IPv4) return _publicV4(b);
    if (a.type != InternetAddressType.IPv6 || b.length != 16) return false;
    bool zeros(int from, int to) => b.sublist(from, to).every((x) => x == 0);
    // ::, ::1, and IPv4 written inside IPv6 (::ffff:a.b.c.d, ::a.b.c.d, 64:ff9b::a.b.c.d): judged as that IPv4 address.
    if (zeros(0, 15) && (b[15] == 0 || b[15] == 1)) return false;
    if (zeros(0, 10) && b[10] == 0xff && b[11] == 0xff) return _publicV4(b.sublist(12));
    if (zeros(0, 12)) return _publicV4(b.sublist(12));
    if (b[0] == 0x00 && b[1] == 0x64 && b[2] == 0xff && b[3] == 0x9b) return _publicV4(b.sublist(12));
    if ((b[0] & 0xfe) == 0xfc) return false; // fc00::/7, unique local
    if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return false; // fe80::/10, link-local
    if (b[0] == 0xfe && (b[1] & 0xc0) == 0xc0) return false; // fec0::/10, old site-local
    if (b[0] == 0xff) return false; // multicast
    if (b[0] == 0x20 && b[1] == 0x01 && b[2] == 0x0d && b[3] == 0xb8) return false; // 2001:db8::/32, documentation
    if (b[0] == 0x20 && b[1] == 0x02) return false; // 2002::/16, 6to4: an IPv4 address inside
    if (b[0] == 0x20 && b[1] == 0x01 && b[2] == 0x00 && b[3] == 0x00) return false; // 2001::/32, Teredo
    return (b[0] & 0xe0) == 0x20; // 2000::/3, the global unicast range
  }

  static bool _publicV4(List<int> b) {
    if (b.length != 4) return false;
    final x = b[0], y = b[1];
    if (x == 0 || x == 10 || x == 127 || x >= 224) return false;
    if (x == 100 && y >= 64 && y < 128) return false; // shared, CGNAT
    if (x == 169 && y == 254) return false; // link-local
    if (x == 172 && y >= 16 && y < 32) return false;
    if (x == 192 && y == 168) return false;
    if (x == 192 && y == 0 && (b[2] == 0 || b[2] == 2)) return false; // IETF, documentation
    if (x == 198 && (y == 18 || y == 19)) return false; // benchmarking
    if (x == 198 && y == 51 && b[2] == 100) return false; // documentation
    if (x == 203 && y == 0 && b[2] == 113) return false; // documentation
    return true;
  }
}
