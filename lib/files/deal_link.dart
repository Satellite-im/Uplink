/// A deal room's links (Matt, 2026-12-03: "a private deal room"): files of a Files space shared as a link anyone can
/// open in a browser (satellite.im/d/), which can run out or be turned off, with a list of who opened what.
///
/// - **The link** is `https://satellite.im/d/#<id>.<key>` (with `@<host>` for a relay other than satellite.im's). `<key>`, 32
///   random bytes in base64url, is after the `#`, which a browser never sends: the relay (relay/lib/shares.dart) keeps
///   what the link names and when it runs out, and can open none of it.
/// - **What it says** ([DealManifest]) is sealed with that key: a title, who shared it, whether a viewer is asked who
///   they are and has that drawn across every file (watermark), whether downloads are offered, and each file's name,
///   size, kind, blob and the key and nonce prefix it was sealed with in the space (lib/net/file_seal.dart). The files
///   themselves are the space's own sealed bytes: nothing is sealed or uploaded again.
/// - **Each view** is written by the viewer's browser, sealed with the same key ([DealView]): their name and email
///   where asked, which file, and their browser.
/// - **The keys** are kept on this device ([DealRooms], in the install's vault), so its links can be copied again and
///   their views read. The relay knows a link's maker by this install's hub key, which alone may turn it off.
///
/// The viewer (site/d/deal.js) opens what this seals: the words each seal is bound to, and the file's chunks, must stay
/// the same on both sides.
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';

import '../net/crypto.dart' show NetCrypto;
import '../net/fast_gcm.dart';
import '../net/hub_carrier.dart' show NetSigner;
import 'files_api.dart' show FilesError;
import 'files_http.dart';
import 'files_model.dart';
import '../site.dart';

/// What every seal of a link is bound to: its description, and each view.
final _manifestAad = Uint8List.fromList(utf8.encode('uplink-share v1'));
final _viewAad = Uint8List.fromList(utf8.encode('uplink-share view v1'));

/// [plain] sealed with [key]: twelve random bytes, then AES-256-GCM's output and tag, in base64.
String dealSeal(List<int> key, List<int> plain, {bool view = false}) {
  final nonce = NetCrypto.randomBytes(12);
  return base64Encode([...nonce, ...FastGcm(Uint8List.fromList(key)).seal(nonce, view ? _viewAad : _manifestAad, Uint8List.fromList(plain))]);
}

/// What [dealSeal] sealed, or null where it doesn't open under [key].
Uint8List? dealOpen(List<int> key, String sealed, {bool view = false}) {
  try {
    final all = base64Decode(sealed);
    if (all.length < 28) return null;
    return FastGcm(Uint8List.fromList(key)).open(Uint8List.sublistView(all, 0, 12), view ? _viewAad : _manifestAad, Uint8List.sublistView(all, 12));
  } catch (_) {
    return null;
  }
}

/// How long a link stays open: [never] has no end.
enum DealLife {
  day(Duration(days: 1), 'A day'),
  week(Duration(days: 7), 'A week'),
  month(Duration(days: 30), 'A month'),
  never(null, 'Until I turn it off');

  const DealLife(this.length, this.words);
  final Duration? length;
  final String words;
}

/// A link's sealed description: see the library's words.
@immutable
class DealManifest {
  const DealManifest({required this.title, required this.from, required this.files, this.watermark = true, this.downloads = false});
  final String title, from;
  final List<SpaceFile> files;

  /// Whether a viewer is asked their name and email, which is drawn across every file and shown to whoever shared it.
  final bool watermark;

  /// Whether the viewer offers each file to download.
  final bool downloads;

  Map<String, Object?> toJson() => {
        'v': 1,
        't': title,
        'from': from,
        'wm': watermark,
        'dl': downloads,
        'f': [
          for (final f in files) {'n': f.name, 'm': f.mime, 'z': f.size, 'b': f.id, 'k': base64Encode(f.key), 'p': base64Encode(f.prefix), 'c': f.chunk, 'h': f.sha},
        ],
      };

  /// What a link said, read back for the list of links: the files by name and size alone (no file's key is needed here).
  static ({String title, List<({String name, int size})> files, bool watermark, bool downloads})? read(Map j) {
    if (j['f'] is! List) return null;
    return (
      title: '${j['t'] ?? ''}',
      files: [for (final f in j['f'] as List) if (f is Map) (name: '${f['n'] ?? ''}', size: (f['z'] as num?)?.toInt() ?? 0)],
      watermark: j['wm'] == true,
      downloads: j['dl'] == true,
    );
  }
}

/// One opening of a link, as its viewer's browser wrote it: who (where asked), which file (null: the link itself),
/// what browser, and when the relay took it.
@immutable
class DealView {
  const DealView({required this.at, this.name = '', this.email = '', this.file, this.browser = ''});
  final DateTime at;
  final String name, email, browser;
  final int? file;

  /// One record as the relay keeps it, opened with the link's [key]; null where it doesn't open.
  static DealView? open(List<int> key, Map j) {
    final plain = j['v'] is String ? dealOpen(key, j['v'] as String, view: true) : null;
    if (plain == null) return null;
    try {
      final m = jsonDecode(utf8.decode(plain)) as Map;
      final f = (m['f'] as num?)?.toInt();
      return DealView(at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()), name: '${m['n'] ?? ''}'.trim(), email: '${m['e'] ?? ''}'.trim(), file: f == null || f < 0 ? null : f, browser: _browser('${m['ua'] ?? ''}'));
    } catch (_) {
      return null;
    }
  }

  /// A browser's long name made short: "Safari on iPhone".
  static String _browser(String ua) {
    final what = ua.contains('Edg/') ? 'Edge' : ua.contains('Firefox/') ? 'Firefox' : ua.contains('Chrome/') ? 'Chrome' : ua.contains('Safari/') ? 'Safari' : '';
    final on = ua.contains('iPhone') ? 'iPhone' : ua.contains('iPad') ? 'iPad' : ua.contains('Android') ? 'Android' : ua.contains('Mac OS X') ? 'Mac' : ua.contains('Windows') ? 'Windows' : ua.contains('Linux') ? 'Linux' : '';
    return [if (what.isNotEmpty) what, if (on.isNotEmpty) 'on $on'].join(' ');
  }

  /// Who, in words: their name and email, or "Someone" where the link didn't ask.
  String get who => [if (name.isNotEmpty) name, if (email.isNotEmpty) email].join(' · ').ifEmptyThen('Someone');
}

extension on String {
  String ifEmptyThen(String other) => isEmpty ? other : this;
}

/// One of this device's links, as the relay says it is and with its key from this device.
@immutable
class DealLink {
  const DealLink({required this.id, required this.key, required this.host, required this.created, this.expires, this.revoked = false, this.views = 0, this.last, this.title = '', this.files = const [], this.watermark = false, this.downloads = false, this.gone});
  final String id;
  final Uint8List key;

  /// The relay's host where it isn't satellite.im's ('' for satellite.im).
  final String host;
  final DateTime created;
  final DateTime? expires, last;
  final bool revoked, watermark, downloads;
  final int views;
  final String title;
  final List<({String name, int size})> files;

  /// Why it can't be opened now, as the relay says: 'expired', 'revoked', or null.
  final String? gone;

  bool get open => gone == null;

  /// The link to send: the viewer on satellite.im, the link's id and key after the `#`.
  String get url => dealUrl(id, key, host);
}

/// The link for [id] and [key] on the relay at [host] ('' for satellite.im's).
String dealUrl(String id, List<int> key, String host) => '$siteUrl/d/#$id.${base64Url.encode(key).replaceAll('=', '')}${host.isEmpty ? '' : '@$host'}';

/// The relay's links routes for [filesBase] (`https://satellite.im/files` → `https://satellite.im/share`).
Uri dealBase(Uri filesBase) {
  final segments = [...filesBase.pathSegments.where((s) => s.isNotEmpty)];
  if (segments.isNotEmpty && segments.last == 'files') segments.removeLast();
  return filesBase.replace(pathSegments: [...segments, 'share']);
}

/// The relay's host as a link names it: '' for satellite.im's own (and its old name).
String dealHost(Uri base) => isSiteHost(base.host) ? '' : '${base.host}${base.hasPort && base.port != 443 ? ':${base.port}' : ''}';

/// Where this device keeps its links' keys: the install's vault (the Keychain, Android's), as one line of JSON.
abstract interface class DealKeyVault {
  Future<String?> read();
  Future<void> write(String value);
}

/// This device's links: made, listed, their views read, turned off and on, removed.
class DealRooms extends ChangeNotifier {
  DealRooms({required this.vault, FilesHttp Function()? http, DateTime Function()? now}) : _httpOf = http ?? defaultFilesHttp, _now = now ?? DateTime.now;

  final DealKeyVault vault;
  final FilesHttp Function() _httpOf;
  final DateTime Function() _now;
  FilesHttp? _http;
  FilesHttp get _client => _http ??= _httpOf();

  /// Each link's key by its id, from the vault.
  Map<String, String>? _keys;

  Future<Map<String, String>> _loadKeys() async {
    if (_keys != null) return _keys!;
    try {
      final j = jsonDecode(await vault.read() ?? '{}') as Map;
      return _keys = {for (final e in j.entries) '${e.key}': '${e.value}'};
    } catch (_) {
      return _keys = {};
    }
  }

  Future<void> _keep() => vault.write(jsonEncode(_keys ?? const {}));

  Future<Map<String, String>> _signed(NetSigner signer, String method, String path, List<int> body, {String? token}) async {
    final time = _now().millisecondsSinceEpoch;
    final words = 'ghost-files v1\n$method\n$path\n$time\n${crypto.sha256.convert(body)}';
    final sig = await signer.sign(utf8.encode(words));
    return {
      'x-ghost-key': base64Encode(signer.publicKey),
      'x-ghost-time': '$time',
      'x-ghost-sig': base64Encode(sig),
      'content-type': 'application/json',
      if (token != null) 'authorization': 'Ghost $token',
    };
  }

  Future<Map<String, dynamic>> _call(Uri base, NetSigner signer, String method, String rest, {Object? json, String? token}) async {
    final body = json == null ? const <int>[] : utf8.encode(jsonEncode(json));
    final url = base.replace(path: '${base.path}$rest');
    final res = await _client.send(method, url, await _signed(signer, method, url.path, body, token: token), json == null ? null : body);
    final text = await res.body.transform(utf8.decoder).join();
    Map<String, dynamic> m;
    try {
      m = (jsonDecode(text) as Map).cast<String, dynamic>();
    } catch (_) {
      m = {};
    }
    if (res.status >= 300) throw FilesError(res.status, m['err'] is String ? m['err'] as String : (res.status == 404 ? 'This relay doesn\'t make links yet.' : 'The relay said ${res.status}.'));
    return m;
  }

  /// Makes a link to [files] of the space at [space] (the relay's name for its files) with its [token], signed by
  /// [signer]: the link, its key kept on this device.
  Future<DealLink> make({
    required Uri filesBase,
    required String space,
    required String token,
    required NetSigner signer,
    required DealManifest manifest,
    required DealLife life,
  }) async {
    final key = NetCrypto.randomBytes(32);
    final expires = life.length == null ? 0 : _now().add(life.length!).millisecondsSinceEpoch;
    final base = dealBase(filesBase);
    final m = await _call(base, signer, 'POST', '', token: token, json: {
      'space': space,
      'blobs': [for (final f in manifest.files) f.id],
      'manifest': dealSeal(key, utf8.encode(jsonEncode(manifest.toJson()))),
      'expires': expires,
    });
    final id = m['id'] as String;
    final keys = await _loadKeys();
    keys[id] = base64Encode(key);
    await _keep();
    final link = DealLink(id: id, key: key, host: dealHost(base), created: _now(), expires: expires == 0 ? null : DateTime.fromMillisecondsSinceEpoch(expires), title: manifest.title, files: [for (final f in manifest.files) (name: f.name, size: f.size)], watermark: manifest.watermark, downloads: manifest.downloads);
    _links = [link, ...?_links];
    notifyListeners();
    return link;
  }

  List<DealLink>? _links;

  /// This device's links as last read ([refresh]): newest first; null until read.
  List<DealLink>? get links => _links;

  /// Reads this device's links from the relay: those it has a key for.
  Future<List<DealLink>> refresh({required Uri filesBase, required NetSigner signer}) async {
    final base = dealBase(filesBase);
    final m = await _call(base, signer, 'GET', '');
    final keys = await _loadKeys();
    final out = <DealLink>[];
    for (final s in (m['shares'] as List? ?? const [])) {
      if (s is! Map || s['id'] is! String) continue;
      final k = keys[s['id']];
      if (k == null) continue;
      final key = base64Decode(k);
      final plain = s['manifest'] is String ? dealOpen(key, s['manifest'] as String) : null;
      final said = plain == null ? null : DealManifest.read(jsonDecode(utf8.decode(plain)) as Map);
      final e = (s['expires'] as num?)?.toInt() ?? 0, last = (s['last'] as num?)?.toInt();
      out.add(DealLink(
        id: s['id'] as String,
        key: key,
        host: dealHost(base),
        created: DateTime.fromMillisecondsSinceEpoch((s['created'] as num?)?.toInt() ?? 0),
        expires: e == 0 ? null : DateTime.fromMillisecondsSinceEpoch(e),
        revoked: s['revoked'] == true,
        views: (s['views'] as num?)?.toInt() ?? 0,
        last: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
        title: said?.title ?? '',
        files: said?.files ?? const [],
        watermark: said?.watermark ?? false,
        downloads: said?.downloads ?? false,
        gone: s['gone'] is String ? s['gone'] as String : null,
      ));
    }
    _links = out;
    notifyListeners();
    return out;
  }

  /// Who opened [link], newest first.
  Future<List<DealView>> views(DealLink link, {required Uri filesBase, required NetSigner signer}) async {
    final m = await _call(dealBase(filesBase), signer, 'GET', '/${link.id}/views');
    final out = [for (final v in (m['views'] as List? ?? const [])) if (v is Map) ?DealView.open(link.key, v)];
    return out.reversed.toList();
  }

  /// Turns [link] off ([on] false) or back on; with [life], gives it a new end, counted from now.
  Future<void> change(DealLink link, {required Uri filesBase, required NetSigner signer, bool? on, DealLife? life}) async {
    await _call(dealBase(filesBase), signer, 'PATCH', '/${link.id}', json: {
      'revoked': ?(on == null ? null : !on),
      if (life != null) 'expires': life.length == null ? 0 : _now().add(life.length!).millisecondsSinceEpoch,
    });
    await refresh(filesBase: filesBase, signer: signer);
  }

  /// Removes [link] from the relay and its key from this device.
  Future<void> remove(DealLink link, {required Uri filesBase, required NetSigner signer}) async {
    await _call(dealBase(filesBase), signer, 'DELETE', '/${link.id}');
    (await _loadKeys()).remove(link.id);
    await _keep();
    _links = [...?_links?.where((l) => l.id != link.id)];
    notifyListeners();
  }
}
