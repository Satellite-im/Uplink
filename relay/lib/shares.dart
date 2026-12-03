import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math';

import 'files.dart';
import 'p256.dart';
import 'sha256.dart';

/// A deal room's links (Matt, 2026-12-03: features to bring investors in, "a private deal room": files from a Files
/// space shared as a link anyone can open in a browser, which can run out or be taken back, with a list of who opened
/// what). A link names files already in a Files space ([Files]): nothing is uploaded twice.
///
/// - **What the relay sees.** Which space and which of its blobs a link may read, when it runs out, whether it was
///   taken back, and the key of the device that made it. What the files are called, their keys and whoever opens them
///   are sealed with the link's own key ([Share.manifest], each view's record), which is in the link after its `#` and
///   so never reaches here.
/// - **Who makes one.** Someone who has the space: the request carries the space's token, as every request under
///   `/files/<space>` does, and is signed with their hub key ([Files.signedWords]). Only that key may take the link
///   back, change when it runs out, or read its views.
/// - **Who opens one.** Anyone with it, from any page (the viewer is the site's `/d/`): `GET /share/<id>` and its
///   blobs need nothing, and answer 410 once the link has run out or was taken back. A view is written by whoever
///   opens it, sealed, and the relay keeps the newest [mostViews].
///
/// Routes, under `/share`:
///
/// - `POST /share`, token and signed, body `{space, blobs, manifest, expires}` (expires: ms, 0 for never): `{id}`.
/// - `GET /share`, signed: this key's links, `{shares: [...]}`, each as [Share.mine].
/// - `GET /share/<id>`: `{manifest, expires}`, or 410 `{err, gone}` (`gone`: "expired" or "revoked").
/// - `GET` or `HEAD /share/<id>/blob/<blob>`: one of the link's blobs, with Range.
/// - `POST /share/<id>/view`, body `{v}` (a sealed record, base64): `{ok}`.
/// - `GET /share/<id>/views`, signed by its maker: `{views: [{at, v}]}`.
/// - `PATCH /share/<id>`, signed by its maker, body `{revoked?, expires?}`: [Share.mine]. `DELETE`: removes it.
class Shares {
  Shares({required this.dir, required this.files, DateTime Function()? now, Random? random}) : _now = now ?? DateTime.now, _random = random ?? Random.secure();

  final Directory dir;
  final Files files;
  final DateTime Function() _now;
  final Random _random;

  /// What one link may hold: its sealed description, how many files, how many views kept, a view's size.
  static const mostManifest = 64 << 10, mostBlobs = 200, mostViews = 2000, mostView = 4 << 10;

  /// How many links one key may have, and views one address may write a minute.
  static const mostPerKey = 500, viewsPerMinute = 30;

  /// What the browser may send from any page: links have no cookies, and every write that matters is signed.
  static const corsHeaders = 'authorization, range, content-type, x-ghost-key, x-ghost-time, x-ghost-sig';

  final Map<String, Share> _shares = {};
  final Map<String, int> _replays = {};
  final Map<String, int> _viewsBy = {};
  int _minute = 0;

  int get count => _shares.length;

  Future<void> start() async {
    if (!dir.existsSync()) return;
    for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
      try {
        final s = Share.fromJson(jsonDecode(f.readAsStringSync()) as Map);
        _shares[s.id] = s;
      } catch (_) {}
    }
  }

  void _save(Share s) {
    dir.createSync(recursive: true);
    final tmp = File('${dir.path}/${s.id}.json.tmp')..writeAsStringSync(jsonEncode(s.toJson()));
    tmp.renameSync('${dir.path}/${s.id}.json');
  }

  void _drop(Share s) {
    _shares.remove(s.id);
    final f = File('${dir.path}/${s.id}.json');
    if (f.existsSync()) f.deleteSync();
  }

  static final _hexOnly = RegExp(r'^[0-9a-f]+$');
  static bool _hex(Object? t, int n) => t is String && t.length == n && _hexOnly.hasMatch(t);

  Future<void> _answer(HttpRequest r, int status, Map<String, Object?> body) async {
    final res = r.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..headers.set('cache-control', 'no-store');
    res.write(jsonEncode(body));
    await res.close();
  }

  Future<void> _refuse(HttpRequest r, int status, String why, [Map<String, Object?> more = const {}]) => _answer(r, status, {'err': why, ...more});

  Future<List<int>?> _body(HttpRequest r, int most) async {
    final out = BytesBuilder(copy: false);
    await for (final piece in r.timeout(const Duration(seconds: 30))) {
      out.add(piece);
      if (out.length > most) return null;
    }
    return out.takeBytes();
  }

  /// The hex key that signed [r] over [body], or null.
  String? _signer(HttpRequest r, List<int> body) {
    try {
      final key = base64Decode(r.headers.value('x-ghost-key') ?? '');
      final sig = base64Decode(r.headers.value('x-ghost-sig') ?? '');
      final time = int.parse(r.headers.value('x-ghost-time') ?? '');
      final now = _now().millisecondsSinceEpoch;
      if ((now - time).abs() > Files.skew.inMilliseconds) return null;
      final words = Files.signedWords(r.method, r.uri.toString(), time, hexOf(sha256(body)));
      final said = hexOf(sha256([...key, ...utf8.encode(words)]));
      _replays.removeWhere((_, at) => (now - at).abs() > Files.skew.inMilliseconds);
      if (_replays.containsKey(said) || _replays.length >= 100000) return null;
      if (!P256.verify(key, utf8.encode(words), sig)) return null;
      _replays[said] = time;
      return hexOf(key);
    } catch (_) {
      return null;
    }
  }

  /// Why [s] can't be opened now ("expired", "revoked"), or null.
  String? _gone(Share s) => s.revoked ? 'revoked' : (s.expires > 0 && _now().millisecondsSinceEpoch >= s.expires ? 'expired' : null);

  /// Takes a request whose first part is `share`. Every answer may be read by any page.
  Future<void> handle(HttpRequest r, List<String> parts) async {
    r.response.headers
      ..set('access-control-allow-origin', '*')
      ..set('access-control-expose-headers', 'content-range, content-length, accept-ranges');
    if (r.method == 'OPTIONS') {
      r.response
        ..statusCode = HttpStatus.noContent
        ..headers.set('access-control-allow-methods', 'GET, HEAD, POST, PATCH, DELETE')
        ..headers.set('access-control-allow-headers', corsHeaders)
        ..headers.set('access-control-max-age', '600');
      return r.response.close();
    }
    try {
      await _handle(r, parts.skip(1).toList());
    } catch (_) {
      try {
        await _refuse(r, HttpStatus.internalServerError, 'Something went wrong.');
      } catch (_) {}
    }
  }

  Future<void> _handle(HttpRequest r, List<String> p) async {
    final m = r.method;
    if (p.isEmpty && m == 'POST') return _make(r);
    if (p.isEmpty && m == 'GET') {
      final key = _signer(r, const []);
      if (key == null) return _refuse(r, HttpStatus.unauthorized, 'Bad signature.');
      final mine = _shares.values.where((s) => s.by == key).toList()..sort((a, b) => b.created.compareTo(a.created));
      return _answer(r, HttpStatus.ok, {'shares': [for (final s in mine) s.mine(_gone(s))]});
    }
    if (p.isEmpty || !_hex(p[0], 32)) return _refuse(r, HttpStatus.notFound, 'No such link.');
    final s = _shares[p[0]];
    if (s == null) return _refuse(r, HttpStatus.notFound, 'No such link.');
    final gone = _gone(s);
    if (p.length == 1 && m == 'GET') {
      if (gone != null) return _refuse(r, HttpStatus.gone, gone == 'revoked' ? 'This link was turned off by whoever shared it.' : 'This link has run out.', {'gone': gone});
      return _answer(r, HttpStatus.ok, {'manifest': s.manifest, 'expires': s.expires});
    }
    if (p.length == 3 && p[1] == 'blob' && (m == 'GET' || m == 'HEAD')) {
      if (gone != null) return _refuse(r, HttpStatus.gone, 'This link is no longer open.', {'gone': gone});
      if (!s.blobs.contains(p[2])) return _refuse(r, HttpStatus.notFound, 'Not part of this link.');
      return files.readShared(r, s.space, p[2]);
    }
    if (p.length == 2 && p[1] == 'view' && m == 'POST') {
      if (gone != null) return _refuse(r, HttpStatus.gone, 'This link is no longer open.', {'gone': gone});
      final minute = _now().millisecondsSinceEpoch ~/ 60000;
      if (minute != _minute) {
        _minute = minute;
        _viewsBy.clear();
      }
      final ip = Files.addressOf(r);
      final n = _viewsBy[ip] = (_viewsBy[ip] ?? 0) + 1;
      if (n > viewsPerMinute) return _refuse(r, HttpStatus.tooManyRequests, 'Too many at once.');
      final body = await _body(r, mostView + 256);
      if (body == null) return _refuse(r, HttpStatus.requestEntityTooLarge, 'Too long.');
      final v = (jsonDecode(utf8.decode(body)) as Map)['v'];
      if (v is! String || v.isEmpty || v.length > mostView) return _refuse(r, HttpStatus.badRequest, 'No view.');
      base64Decode(v);
      s.views.add((at: _now().millisecondsSinceEpoch, v: v));
      if (s.views.length > mostViews) s.views.removeRange(0, s.views.length - mostViews);
      _save(s);
      return _answer(r, HttpStatus.ok, {'ok': true});
    }
    // What only its maker may do.
    final body = m == 'PATCH' ? await _body(r, 1024) : const <int>[];
    if (body == null) return _refuse(r, HttpStatus.requestEntityTooLarge, 'Too long.');
    final key = _signer(r, body);
    if (key == null || key != s.by) return _refuse(r, HttpStatus.forbidden, 'Only whoever shared it.');
    if (p.length == 2 && p[1] == 'views' && m == 'GET') {
      return _answer(r, HttpStatus.ok, {'views': [for (final v in s.views) {'at': v.at, 'v': v.v}]});
    }
    if (p.length == 1 && m == 'PATCH') {
      final j = jsonDecode(utf8.decode(body)) as Map;
      if (j['revoked'] is bool) s.revoked = j['revoked'] as bool;
      if (j['expires'] is num) s.expires = max(0, (j['expires'] as num).toInt());
      _save(s);
      return _answer(r, HttpStatus.ok, s.mine(_gone(s)));
    }
    if (p.length == 1 && m == 'DELETE') {
      _drop(s);
      return _answer(r, HttpStatus.ok, {'ok': true});
    }
    return _refuse(r, HttpStatus.methodNotAllowed, 'No.');
  }

  Future<void> _make(HttpRequest r) async {
    final body = await _body(r, mostManifest * 2 + (16 << 10));
    if (body == null) return _refuse(r, HttpStatus.requestEntityTooLarge, 'Too long.');
    final key = _signer(r, body);
    if (key == null) return _refuse(r, HttpStatus.unauthorized, 'Bad signature.');
    final Map j;
    try {
      j = jsonDecode(utf8.decode(body)) as Map;
    } catch (_) {
      return _refuse(r, HttpStatus.badRequest, 'Not JSON.');
    }
    final space = j['space'], manifest = j['manifest'], blobs = j['blobs'], expires = j['expires'];
    final auth = r.headers.value(HttpHeaders.authorizationHeader) ?? '';
    final token = auth.startsWith('Ghost ') ? auth.substring(6).trim() : '';
    if (!_hex(space, 32) || !files.tokenOpens(space as String, token)) return _refuse(r, HttpStatus.forbidden, 'No such space.');
    if (manifest is! String || manifest.isEmpty || manifest.length > mostManifest) return _refuse(r, HttpStatus.badRequest, 'The description is missing or too long.');
    if (blobs is! List || blobs.isEmpty || blobs.length > mostBlobs) return _refuse(r, HttpStatus.badRequest, 'Name one to $mostBlobs files.');
    final named = <String>{};
    for (final b in blobs) {
      if (!_hex(b, 32) || !files.blobReady(space, b as String)) return _refuse(r, HttpStatus.badRequest, 'A file isn\'t in the space, or isn\'t finished.');
      named.add(b);
    }
    if (_shares.values.where((s) => s.by == key).length >= mostPerKey) return _refuse(r, HttpStatus.tooManyRequests, 'Too many links. Remove some first.');
    final id = hexOf(List.generate(16, (_) => _random.nextInt(256)));
    final s = Share(id: id, space: space, by: key, blobs: named, manifest: manifest, expires: expires is num ? max(0, expires.toInt()) : 0, created: _now().millisecondsSinceEpoch);
    _shares[id] = s;
    _save(s);
    return _answer(r, HttpStatus.created, {'id': id});
  }
}

/// One link: see [Shares].
class Share {
  Share({required this.id, required this.space, required this.by, required this.blobs, required this.manifest, required this.expires, required this.created, this.revoked = false});
  final String id, space, by, manifest;
  final Set<String> blobs;
  final int created;
  int expires;
  bool revoked;
  final List<({int at, String v})> views = [];

  /// What its maker is told of it.
  Map<String, Object?> mine(String? gone) => {'id': id, 'manifest': manifest, 'expires': expires, 'revoked': revoked, 'created': created, 'views': views.length, if (views.isNotEmpty) 'last': views.last.at, 'gone': ?gone};

  Map<String, Object?> toJson() => {'id': id, 's': space, 'by': by, 'b': blobs.toList(), 'm': manifest, 'e': expires, 'c': created, if (revoked) 'r': 1, 'v': [for (final v in views) [v.at, v.v]]};

  factory Share.fromJson(Map j) {
    final s = Share(id: j['id'] as String, space: j['s'] as String, by: j['by'] as String, blobs: {for (final b in j['b'] as List) '$b'}, manifest: j['m'] as String, expires: (j['e'] as num).toInt(), created: (j['c'] as num).toInt(), revoked: j['r'] == 1);
    for (final v in (j['v'] as List? ?? const [])) {
      s.views.add((at: ((v as List)[0] as num).toInt(), v: v[1] as String));
    }
    return s;
  }
}
