import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../net/crypto.dart';
import '../platform_info.dart';

/// Managing a relay from another device (docs/CIRCLE_RELAYS.md, section 9, "A home server"): Uplink Relay running
/// headless on a server with no screen is set up and watched from Uplink on a phone or computer, over the official
/// relays, with nothing open on the server. Pure Dart: the headless relay (apps/relay/bin) and the app's "Manage a relay
/// on another device" screens both use it.
///
/// - **Pairing.** The relay prints a code ([PairingSlot.open]) and a link holding its name and the code
///   ([RelayPairing.link]). The device sends a signed `pair` request with the code; the relay keeps the device's hub key
///   in `relay/managers.json` ([ManagersBook]). A code is good for 30 minutes and five tries, and once.
/// - **Requests** ([ManageRequest]): `{"t":"manage","v":1,"relay","op","body","by","key","at","n","sig"}`, signed by the
///   device's hub key as the contracts sign everything (P-256 over the canonical JSON of every field but `sig`, base64),
///   naming the relay it is for, fresh to five minutes, its nonce `n` used once. Ops: `pair`, `get-limits`, `set-limits`,
///   `stats`, `pause`, `resume`.
/// - **Answers** ([ManageAnswer]): `{"t":"manage-said","v":1,"relay","op","n","ok","body","err","at","key","sig"}`, signed by
///   the relay's own key (relay-key.json), whose name is the relay's: the official relays carry both and can change
///   neither. `stats` answers with [RelayStats.toJson], what Settings › Host Relay's dashboard draws; `get-limits` with
///   `limits.json` and whether it is paused.
/// - **Over the link** ([ManageOverLink]): the official relay hands a request on as `{"t":"manage","h":n,"m":<request>}`
///   and takes back `{"t":"manage-said","h":n,"m":<answer>}`, `h` its own handle for the device that asked.
abstract final class ManageOp {
  static const pair = 'pair', getLimits = 'get-limits', setLimits = 'set-limits', stats = 'stats', pause = 'pause', resume = 'resume', setGrants = 'set-grants';
  static const all = {pair, getLimits, setLimits, stats, pause, resume, setGrants};
}

/// How old (or how far ahead) a request may be, and how many nonces are remembered against a replay.
const manageWindow = Duration(minutes: 5);
const manageNonces = 4096;

/// The contracts' canonical JSON as bytes: keys sorted at every depth, no spaces (as lib/plugins/pack/canonical.dart
/// makes it, which brings in the app; this half must not).
List<int> canonicalBytes(Object? value) => utf8.encode(jsonEncode(_sorted(value)));

Object? _sorted(Object? v) {
  if (v is Map) return {for (final k in (v.keys.map((k) => '$k').toList()..sort())) k: _sorted(v[k])};
  if (v is List) return [for (final x in v) _sorted(x)];
  return v;
}

String _sign(NetKeys keys, Map<String, Object?> unsigned) => base64Encode(NetCrypto.sign(keys, canonicalBytes(unsigned)));

/// Whether [m] is signed by the key it names: null where it is, else why not.
String? _signedBy(Map<String, Object?> m) {
  final key = m['key'], sig = m['sig'];
  if (key is! String || sig is! String) return 'unsigned';
  try {
    final k = NetCrypto.unhex(key);
    final unsigned = {...m}..remove('sig');
    if (!NetCrypto.verify(k, canonicalBytes(unsigned), base64Decode(sig))) return 'bad signature';
    return null;
  } catch (_) {
    return 'bad signature';
  }
}

String _nonce() => NetCrypto.hex(NetCrypto.randomBytes(16));

class ManageRequest {
  /// A request to [relay] (its name, 32 hex), signed by [keys] (the device's hub key).
  static Map<String, Object?> make(NetKeys keys, {required String relay, required String op, Map<String, Object?> body = const {}, DateTime? now, String? nonce}) {
    final m = <String, Object?>{
      't': 'manage',
      'v': 1,
      'relay': relay,
      'op': op,
      'body': body,
      'by': keys.id,
      'key': NetCrypto.hex(keys.public),
      'at': (now ?? DateTime.now()).millisecondsSinceEpoch,
      'n': nonce ?? _nonce(),
    };
    return m..['sig'] = _sign(keys, m);
  }

  /// The same as [make], signed by [sign] (the app's signer, whose key may never leave the phone's keystore) for the
  /// key [publicKey] named [id].
  static Future<Map<String, Object?>> makeSigned(Future<List<int>> Function(List<int> message) sign, {required String id, required List<int> publicKey, required String relay, required String op, Map<String, Object?> body = const {}, DateTime? now, String? nonce}) async {
    final m = <String, Object?>{
      't': 'manage',
      'v': 1,
      'relay': relay,
      'op': op,
      'body': body,
      'by': id,
      'key': NetCrypto.hex(publicKey),
      'at': (now ?? DateTime.now()).millisecondsSinceEpoch,
      'n': nonce ?? _nonce(),
    };
    return m..['sig'] = base64Encode(await sign(canonicalBytes(m)));
  }

  /// Null where [m] is a request to [relay], signed by the key it names whose name is `by`, made within [manageWindow]
  /// of [now]; else why not.
  static String? check(Map<String, Object?> m, {required String relay, required DateTime now}) {
    if (m['t'] != 'manage' || m['v'] != 1) return 'not a request';
    if (m['relay'] != relay) return 'for another relay';
    final op = m['op'], by = m['by'], key = m['key'], at = m['at'], n = m['n'];
    if (op is! String || !ManageOp.all.contains(op)) return 'unknown op';
    if (m['body'] is! Map) return 'no body';
    if (by is! String || key is! String || n is! String || n.isEmpty || n.length > 64 || at is! num) return 'not a request';
    try {
      if (NetCrypto.idOf(NetCrypto.unhex(key)) != by) return 'key is not by';
    } catch (_) {
      return 'key is not by';
    }
    if ((now.millisecondsSinceEpoch - at).abs() > manageWindow.inMilliseconds) return 'stale';
    return _signedBy(m);
  }
}

class ManageAnswer {
  /// The answer to [request], signed by [relayKeys] (the relay's own key).
  static Map<String, Object?> make(NetKeys relayKeys, Map<String, Object?> request, {bool ok = true, Map<String, Object?> body = const {}, String? err, DateTime? now}) {
    final m = <String, Object?>{
      't': 'manage-said',
      'v': 1,
      'relay': relayKeys.id,
      'op': request['op'] is String ? request['op'] : '',
      'n': request['n'] is String ? request['n'] : '',
      'ok': ok,
      'body': body,
      'err': ?err,
      'at': (now ?? DateTime.now()).millisecondsSinceEpoch,
      'key': NetCrypto.hex(relayKeys.public),
    };
    return m..['sig'] = _sign(relayKeys, m);
  }

  /// For the device that asked: null where [m] answers its request [nonce], signed by [relay]'s own key; else why not.
  static String? check(Map<String, Object?> m, {required String relay, required String nonce}) {
    if (m['t'] != 'manage-said' || m['v'] != 1) return 'not an answer';
    if (m['relay'] != relay || m['n'] != nonce) return 'not this answer';
    final key = m['key'];
    try {
      if (key is! String || NetCrypto.idOf(NetCrypto.unhex(key)) != relay) return 'not the relay\'s key';
    } catch (_) {
      return 'not the relay\'s key';
    }
    return _signedBy(m);
  }
}

/// The pairing code, and the link that carries it with the relay's name.
abstract final class RelayPairing {
  /// Crockford's base32: no I, L, O or U, so nothing typed is misread.
  static const _letters = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// Twelve letters, 60 bits, shown as `ABCD-EFGH-JKMN`.
  static String newCode([Random? random]) {
    final r = random ?? Random.secure();
    final c = List.generate(12, (_) => _letters[r.nextInt(32)]).join();
    return '${c.substring(0, 4)}-${c.substring(4, 8)}-${c.substring(8)}';
  }

  /// [typed] as the code is compared: upper case, without dashes and spaces, O read as 0 and I and L as 1.
  static String normal(String typed) => typed.toUpperCase().replaceAll(RegExp(r'[\s-]'), '').replaceAll('O', '0').replaceAll(RegExp('[IL]'), '1');

  /// What the app opens: `ghostmsg://relay-pair?r=<relay name>&c=<code>`, and `&v=<official relay>` where the relay
  /// says which one it dialled ([viaOf]): the device's requests go there, the one relay that has its link.
  static String link(String relay, String code, {String via = ''}) => 'ghostmsg://relay-pair?r=$relay&c=${normal(code)}${via.isEmpty ? '' : '&v=${Uri.encodeQueryComponent(via)}'}';

  /// The official relay [link] says its relay dialled; null where it says none (a code typed with the relay's name).
  static String? viaOf(String link) {
    final u = Uri.tryParse(link.trim());
    if (u == null || u.scheme != 'ghostmsg' || u.host != 'relay-pair') return null;
    final v = u.queryParameters['v'] ?? '';
    return RegExp(r'^wss?://[^\s]+$').hasMatch(v) ? v : null;
  }

  /// The relay's name and the code in [link], or in `<relay name> <code>` as typed; null where it is neither.
  static (String relay, String code)? parse(String link) {
    final t = link.trim();
    final u = Uri.tryParse(t);
    String? relay, code;
    if (u != null && u.scheme == 'ghostmsg' && u.host == 'relay-pair') {
      relay = u.queryParameters['r']?.toLowerCase();
      code = u.queryParameters['c'];
    } else {
      final parts = t.split(RegExp(r'\s+'));
      if (parts.length >= 2) {
        relay = parts.first.toLowerCase();
        code = parts.skip(1).join();
      }
    }
    if (relay == null || code == null || !RegExp(r'^[0-9a-f]{32}$').hasMatch(relay)) return null;
    final c = normal(code);
    if (c.length != 12 || c.split('').any((x) => !_letters.contains(x))) return null;
    return (relay, c);
  }
}

/// The code a pairing waits on, as `relay/pairing.json`: `{"v":1,"salt","hash","until","tries"}`, the code itself never
/// written (its salted SHA-256 is). Opened by the headless relay as it starts with nobody paired, or by
/// `uplink-relay pair` beside a running one: the file is how the two share it.
class PairingSlot {
  PairingSlot(this.dir, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final Directory dir;
  final DateTime Function() _now;

  static const fileName = 'pairing.json', lasts = Duration(minutes: 30), tries = 5;

  File get _file => File('${dir.path}${PlatformInfo.pathSeparator}$fileName');

  static String _hash(String salt, String code) => NetCrypto.hex(NetCrypto.sha256(utf8.encode('$salt|${RelayPairing.normal(code)}')));

  /// A new code, good for [lasts] and [tries] tries, in place of any before it.
  Future<String> open({Random? random}) async {
    final code = RelayPairing.newCode(random);
    final salt = NetCrypto.hex(NetCrypto.randomBytes(16));
    await _write({'v': 1, 'salt': salt, 'hash': _hash(salt, code), 'until': _now().add(lasts).millisecondsSinceEpoch, 'tries': 0});
    return code;
  }

  /// Whether a code is waiting, unspent and in time.
  Future<bool> waiting() async => (await _read()) != null;

  /// Whether [code] is the one waiting: right, it is spent; wrong, one try is; past its tries or its time, gone.
  Future<bool> take(String code) async {
    final j = await _read();
    if (j == null) return false;
    if (_hash(j['salt'] as String, code) == j['hash']) {
      await close();
      return true;
    }
    final used = (j['tries'] as num).toInt() + 1;
    if (used >= tries) {
      await close();
    } else {
      await _write({...j, 'tries': used});
    }
    return false;
  }

  Future<void> close() async {
    try {
      await _file.delete();
    } catch (_) {}
  }

  Future<Map<String, Object?>?> _read() async {
    try {
      final j = jsonDecode(await _file.readAsString());
      if (j is! Map<String, Object?> || j['v'] != 1 || j['salt'] is! String || j['hash'] is! String || j['until'] is! num || j['tries'] is! num) return null;
      if ((j['until'] as num) < _now().millisecondsSinceEpoch || (j['tries'] as num) >= tries) {
        await close();
        return null;
      }
      return j;
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(Map<String, Object?> j) async {
    await dir.create(recursive: true);
    final tmp = File('${_file.path}.$pid.tmp');
    await tmp.writeAsString(jsonEncode(j), flush: true);
    await tmp.rename(_file.path);
  }
}

/// A device that may manage the relay.
class RelayManager {
  const RelayManager({required this.id, required this.key, this.name = '', required this.since});

  /// Its hub id (NetCrypto.idOf of [key]) and key (33 bytes, hex).
  final String id, key;

  /// What it called itself as it paired ("Matt's phone"), at most 60 characters; shown on the relay's console only.
  final String name;
  final DateTime since;

  Map<String, Object?> toJson() => {'id': id, 'key': key, 'name': name, 'at': since.millisecondsSinceEpoch};

  static RelayManager? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['key'] is! String) return null;
    try {
      if (NetCrypto.idOf(NetCrypto.unhex(j['key'] as String)) != j['id']) return null;
    } catch (_) {
      return null;
    }
    return RelayManager(id: j['id'] as String, key: j['key'] as String, name: j['name'] is String ? j['name'] as String : '', since: DateTime.fromMillisecondsSinceEpoch(j['at'] is num ? (j['at'] as num).toInt() : 0));
  }
}

/// `relay/managers.json`: `{"v":1,"managers":[{"id","key","name","at"}]}`, the devices paired with the relay, eight at
/// most. Read again at every request, so `uplink-relay unpair` beside a running relay takes effect at once.
class ManagersBook {
  ManagersBook(this.dir);

  final Directory dir;

  static const fileName = 'managers.json', most = 8;

  File get _file => File('${dir.path}${PlatformInfo.pathSeparator}$fileName');

  Future<List<RelayManager>> all() async {
    try {
      final j = jsonDecode(await _file.readAsString());
      if (j is! Map || j['v'] != 1 || j['managers'] is! List) return const [];
      return [for (final m in (j['managers'] as List).take(most)) ?RelayManager.fromJson(m)];
    } catch (_) {
      return const [];
    }
  }

  /// Whether the device with hub id [id] and key [key] is paired.
  Future<bool> has(String id, String key) async => (await all()).any((m) => m.id == id && m.key == key);

  /// Pairs a device (again, where it was: its name and time new); false where eight are paired already.
  Future<bool> add(RelayManager m) async {
    final now = [for (final x in await all()) if (x.id != m.id) x];
    if (now.length >= most) return false;
    await _save([...now, m]);
    return true;
  }

  /// Unpairs the device whose id starts with [idPrefix] (at least 6 characters); how many were.
  Future<int> remove(String idPrefix) async {
    if (idPrefix.length < 6) return 0;
    final now = await all();
    final kept = [for (final m in now) if (!m.id.startsWith(idPrefix.toLowerCase())) m];
    if (kept.length != now.length) await _save(kept);
    return now.length - kept.length;
  }

  Future<void> _save(List<RelayManager> all) async {
    await dir.create(recursive: true);
    final tmp = File('${_file.path}.$pid.tmp');
    await tmp.writeAsString(jsonEncode({'v': 1, 'managers': [for (final m in all) m.toJson()]}), flush: true);
    await tmp.rename(_file.path);
  }
}

/// What a managed relay does for a request: the headless relay's (apps/relay/lib/headless/headless_relay.dart).
abstract class ManagedRelay {
  /// `limits.json` as it is (null: none set, the relay as small as an app's), and whether it is paused.
  Future<Map<String, Object?>?> limits();
  bool get paused;

  /// Sets `limits.json` to [limits]: null where it took them, else why not in words.
  Future<String?> setLimits(Map<String, Object?> limits);

  /// The dashboard's stats (RelayStats.toJson).
  Future<Map<String, Object?>> stats();

  /// The drives it may keep its files on, for the device that manages it to choose from (Matt, 2026-12-07: "I want to be
  /// able to set my home relay to allow the full 8tb drive i have connected but it's not working it's only letting me
  /// set up to 100gb"): each `mount`, `path` (the folder it would use there), `total`, `free`, and `own` for the drive
  /// its own folder is on. None where a relay doesn't say.
  Future<List<Map<String, Object?>>> drives() async => const [];

  Future<void> pause();
  Future<void> resume();

  /// Keeps the grants its circles signed for it (each as signed), which it shows the official relay it stays linked to
  /// (stage 4): nothing where a relay doesn't take them.
  Future<void> setGrants(List<Map<String, Object?>> grants) async {}

  /// Told of a device paired, or a request refused, for the console.
  void said(String line) {}
}

/// Answers requests for one relay: checks each ([ManageRequest.check], a nonce once, a paired key but for `pair`), does
/// it on [relay], and signs the answer with the relay's key.
class ManageServer {
  ManageServer({required this.dir, required this.keys, required this.relay, DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// The relay's folder (managers.json, pairing.json).
  final Directory dir;

  /// The relay's own key, read from relay-key.json once the relay has made it.
  final NetKeys keys;
  final ManagedRelay relay;
  final DateTime Function() _now;

  late final ManagersBook managers = ManagersBook(dir);
  late final PairingSlot pairing = PairingSlot(dir, now: _now);

  final _seen = <String, int>{};

  String get name => keys.id;

  Future<Map<String, Object?>> handle(Map<String, Object?> request) async {
    final now = _now();
    final why = ManageRequest.check(request, relay: name, now: now);
    if (why != null) return _no(request, why);
    final n = request['n'] as String, by = request['by'] as String, key = request['key'] as String, op = request['op'] as String;
    if (_seen.containsKey(n)) return _no(request, 'replayed');
    _remember(n, now);
    final body = (request['body'] as Map).cast<String, Object?>();
    if (op == ManageOp.pair) {
      final code = body['code'];
      if (code is! String || !await pairing.take(code)) {
        relay.said('A pairing was tried with a wrong or spent code.');
        return _no(request, 'wrong code');
      }
      final named = body['name'] is String ? (body['name'] as String).trim() : '';
      final device = named.length > 60 ? named.substring(0, 60) : named;
      if (!await managers.add(RelayManager(id: by, key: key, name: device, since: now))) return _no(request, 'eight devices are paired already');
      relay.said('Paired with ${device.isEmpty ? 'a device' : device} (${by.substring(0, 8)}).');
      return _yes(request, {'relay': name});
    }
    if (!await managers.has(by, key)) return _no(request, 'not paired');
    switch (op) {
      case ManageOp.getLimits:
        return _yes(request, {'limits': await relay.limits(), 'paused': relay.paused});
      case ManageOp.setLimits:
        final l = body['limits'];
        if (l is! Map) return _no(request, 'no limits');
        final problem = await relay.setLimits(l.cast<String, Object?>());
        return problem == null ? _yes(request, {'limits': await relay.limits(), 'paused': relay.paused}) : _no(request, problem);
      case ManageOp.stats:
        // As the dashboard reads a relay on this device: on, and up, unless paused (lib/relay_host/remote_relay.dart).
        return _yes(request, {'stats': await relay.stats(), 'paused': relay.paused, 'on': !relay.paused, 'state': relay.paused ? 'off' : 'up', 'via': 'stays', 'drives': await relay.drives()});
      case ManageOp.pause:
        await relay.pause();
        return _yes(request, {'paused': relay.paused});
      case ManageOp.resume:
        await relay.resume();
        return _yes(request, {'paused': relay.paused});
      case ManageOp.setGrants:
        final g = body['grants'];
        if (g is! List || g.length > 32) return _no(request, 'no grants');
        await relay.setGrants([for (final x in g) if (x is Map) x.cast<String, Object?>()]);
        return _yes(request, const {});
    }
    return _no(request, 'unknown op');
  }

  void _remember(String n, DateTime now) {
    final t = now.millisecondsSinceEpoch;
    _seen.removeWhere((_, at) => (t - at).abs() > 2 * manageWindow.inMilliseconds);
    while (_seen.length >= manageNonces) {
      _seen.remove(_seen.keys.first);
    }
    _seen[n] = t;
  }

  Map<String, Object?> _yes(Map<String, Object?> r, Map<String, Object?> body) => ManageAnswer.make(keys, r, body: body, now: _now());
  Map<String, Object?> _no(Map<String, Object?> r, String err) => ManageAnswer.make(keys, r, ok: false, err: err, now: _now());
}

/// What the relay's outbound link to an official relay gives the managing half (stage 3's link, relay/lib/federation.dart,
/// `_circleSaid`, where `"t"` frames land): the frames it heard addressed to this relay, and a way to send one back.
abstract class ManageLink {
  Stream<Map<String, Object?>> get heard;
  void send(Map<String, Object?> frame);
}

/// [server] on [link]: each `{"t":"manage","h","m"}` answered as `{"t":"manage-said","h","m"}`, other frames left be.
class ManageOverLink {
  ManageOverLink(this.link, this.server);

  final ManageLink link;
  final ManageServer server;
  StreamSubscription<Map<String, Object?>>? _sub;

  void start() {
    _sub ??= link.heard.listen((f) {
      if (f['t'] != 'manage') return;
      final m = f['m'];
      if (m is! Map) return;
      unawaited(server.handle(m.cast<String, Object?>()).then((a) => link.send({'t': 'manage-said', 'h': f['h'], 'm': a})).catchError((Object _) {}));
    });
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }
}
