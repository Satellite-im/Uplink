import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'files.dart';
import 'p256.dart';
import 'sha256.dart';

/// Stardust for running a relay (Matt, 2026-12-03: features to bring investors in, "community-run relays with
/// rewards", paid in Stardust). Two halves, both in this file:
///
/// **On any relay: who its keeper is ([RewardCard]).** A keeper who wants Stardust for their relay sets
/// `GHOST_REWARD_TO` to their Uplink id (32 hex digits, Settings › About this device in the app) and turns on talking to
/// other relays (`GHOST_FED`). The relay then answers `GET /reward` with `{relay, to}`: its name among relays (made from
/// its key, federation.dart) and that id. Saying so is how a keeper shows the relay is theirs: only whoever runs it
/// can make it say it.
///
/// **On the relay that keeps Stardust (satellite.im): the rewards ([Rewards]).**
///
/// - **Claimed** by its keeper, from the app: `POST /rewards/claim` `{hub}`, signed by their own hub key as feedback
///   is ([Files.signedWords]'s words, under `ghost-files v1`). The relay at that hub's address is asked `GET /reward`,
///   and taken only where it names the one who signed.
/// - **Looked at** every [probeEvery]: asked `/reward` again; it is up where it answers, as the same relay, for the
///   same keeper.
/// - **What it carried** is counted here, not taken from what it says: every byte this relay passed to it or took from
///   it over their link (federation.dart, [carried]), which only real people's packets make.
/// - **Paid** once a day (UTC), for the day before, to the keeper's account: [daily] where it was up for at least
///   [upEnough] of the looks, and [perStep] for each [step] of bytes carried, all of it at most [mostADay]. The day's
///   rules are in `GET /rewards`, with every claimed relay's day so far and what it has been paid in all, for the app's
///   list (names of relays and their hosts only, never their keepers).
class Rewards {
  Rewards({required this.dataDir, required this.give, required this.here, Future<Map<String, dynamic>?> Function(Uri url)? fetch, DateTime Function()? now})
      : _fetch = fetch ?? _get,
        _now = now ?? DateTime.now;

  final Directory dataDir;

  /// Gives Stardust as a bounty is given (handles.dart giveBounty): their total after.
  final int Function(String to, int n, String why) give;

  /// Whether a relay of this name is linked to this one now (federation.dart), for the list.
  final bool Function(String relay) here;
  final Future<Map<String, dynamic>?> Function(Uri url) _fetch;
  final DateTime Function() _now;

  static const probeEvery = Duration(minutes: 10);
  static const upEnough = 0.9;
  static const daily = 20, perStep = 1, step = 10 << 20, mostADay = 200;

  /// How many relays one keeper may claim, and claims tried a minute in all.
  static const mostPerKeeper = 5, claimsAMinute = 20;

  final Map<String, _Claimed> _relays = {};
  Timer? _timer;
  int _claimsMinute = 0, _claimsN = 0;
  final Map<String, int> _replays = {};

  File get _file => File('${dataDir.path}/rewards.json');
  String _day(DateTime at) => at.toUtc().toIso8601String().substring(0, 10);

  Future<void> start() async {
    try {
      final j = jsonDecode(_file.readAsStringSync()) as Map;
      for (final r in (j['relays'] as List? ?? const [])) {
        final c = _Claimed.fromJson(r as Map);
        _relays[c.relay] = c;
      }
    } catch (_) {}
    _timer = Timer.periodic(probeEvery, (_) => unawaited(tick()));
  }

  void stop() {
    _timer?.cancel();
    _save();
  }

  void _save() {
    try {
      dataDir.createSync(recursive: true);
      final tmp = File('${_file.path}.tmp')..writeAsStringSync(jsonEncode({'relays': [for (final r in _relays.values) r.toJson()]}));
      tmp.renameSync(_file.path);
    } catch (_) {}
  }

  /// A keeper moved to new keys (moves.dart, once the move's window closed with no contest): the relays they claimed are
  /// theirs under the new id, paid to it from now on. Their relay may go on saying the old id at `/reward` until they set
  /// GHOST_REWARD_TO again, and is still counted up meanwhile. How many moved.
  int moveKeeper(String old, String next) {
    var n = 0;
    for (final r in _relays.values) {
      if (r.to != old) continue;
      r.was = old;
      r.to = next;
      n++;
    }
    if (n > 0) _save();
    return n;
  }

  /// Bytes passed to or taken from the relay named [relay] over a link (federation.dart): counted where it is claimed.
  void carried(String relay, int bytes) {
    final r = _relays[relay];
    if (r == null) return;
    _roll(r);
    r.bytes += bytes;
  }

  /// [r]'s day moved on: the day it counted is paid, and a new one begins.
  void _roll(_Claimed r) {
    final today = _day(_now());
    if (r.day == today) return;
    if (r.day.isNotEmpty) {
      final n = due(probes: r.probes, up: r.up, bytes: r.bytes);
      if (n > 0) {
        give(r.to, n, 'Running the relay ${r.host} on ${r.day}');
        r.paid += n;
        r.lastPaid = n;
      } else {
        r.lastPaid = 0;
      }
    }
    r
      ..day = today
      ..probes = 0
      ..up = 0
      ..bytes = 0;
    _save();
  }

  /// What a day of [probes] looks, [up] of them answered, and [bytes] carried earns.
  static int due({required int probes, required int up, required int bytes}) {
    if (probes == 0 || up / probes < upEnough) return 0;
    return min(mostADay, daily + perStep * (bytes ~/ step));
  }

  /// Looks at every claimed relay once, and pays the days that ended.
  Future<void> tick() async {
    for (final r in _relays.values.toList()) {
      _roll(r);
      r.probes++;
      final said = await _ask(r.host);
      if (said != null && said.relay == r.relay && (said.to == r.to || (r.was != null && said.to == r.was))) r.up++;
    }
    _save();
  }

  static Future<Map<String, dynamic>?> _get(Uri url) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await http.getUrl(url).timeout(const Duration(seconds: 10));
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final text = await res.transform(utf8.decoder).take(64).join().timeout(const Duration(seconds: 10));
      if (text.length > 4096) return null;
      return (jsonDecode(text) as Map).cast<String, dynamic>();
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  static final _hostRe = RegExp(r'^[a-z0-9.-]+(:[0-9]{1,5})?$');
  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');

  Future<({String relay, String to})?> _ask(String host) async {
    final local = host.startsWith('127.0.0.1') || host.startsWith('localhost');
    final j = await _fetch(Uri.parse('${local ? 'http' : 'https'}://$host/reward'));
    final relay = j?['relay'], to = j?['to'];
    if (relay is! String || to is! String || relay.isEmpty || relay.length > 64 || !_hex32.hasMatch(to)) return null;
    return (relay: relay, to: to);
  }

  /// The id of whoever signed [r] over [body], or null.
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
      if (_replays.containsKey(said)) return null;
      if (!P256.verify(key, utf8.encode(words), sig)) return null;
      _replays[said] = time;
      return hexOf(sha256(key).sublist(0, 16));
    } catch (_) {
      return null;
    }
  }

  Future<void> _answer(HttpRequest r, int status, Map<String, Object?> body) async {
    r.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..headers.set('cache-control', 'no-store')
      ..headers.set('access-control-allow-origin', '*')
      ..write(jsonEncode(body));
    await r.response.close();
  }

  /// `GET /rewards` and `POST /rewards/claim`.
  Future<void> handle(HttpRequest r, List<String> segments) async {
    try {
      if (r.method == 'OPTIONS') {
        r.response
          ..statusCode = HttpStatus.noContent
          ..headers.set('access-control-allow-origin', '*')
          ..headers.set('access-control-allow-methods', 'GET, POST')
          ..headers.set('access-control-allow-headers', 'content-type, x-ghost-key, x-ghost-time, x-ghost-sig')
          ..headers.set('access-control-max-age', '600');
        return await r.response.close();
      }
      if (segments.length == 1 && r.method == 'GET') return await _answer(r, HttpStatus.ok, list());
      if (segments.length == 2 && segments[1] == 'claim' && r.method == 'POST') return await _claim(r);
      return await _answer(r, HttpStatus.notFound, {'err': 'No.'});
    } catch (_) {
      try {
        await _answer(r, HttpStatus.internalServerError, {'err': 'Something went wrong.'});
      } catch (_) {}
    }
  }

  /// What `GET /rewards` says: the rules, and each claimed relay's day so far, most carried first.
  Map<String, Object?> list() {
    final relays = _relays.values.toList()..forEach(_roll);
    relays.sort((a, b) => b.bytes != a.bytes ? b.bytes.compareTo(a.bytes) : b.paid.compareTo(a.paid));
    return {
      'rules': {'daily': daily, 'perStep': perStep, 'step': step, 'most': mostADay, 'up': upEnough, 'every': probeEvery.inMinutes},
      'relays': [
        for (final r in relays)
          {'relay': r.relay, 'host': r.host, 'linked': here(r.relay), 'probes': r.probes, 'up': r.up, 'bytes': r.bytes, 'paid': r.paid, 'last': r.lastPaid, 'since': r.since},
      ],
    };
  }

  Future<void> _claim(HttpRequest r) async {
    final minute = _now().millisecondsSinceEpoch ~/ 60000;
    if (minute != _claimsMinute) {
      _claimsMinute = minute;
      _claimsN = 0;
    }
    if (++_claimsN > claimsAMinute) return _answer(r, HttpStatus.tooManyRequests, {'err': 'Too many at once. Try again in a minute.'});
    final body = BytesBuilder(copy: false);
    await for (final piece in r.timeout(const Duration(seconds: 30))) {
      body.add(piece);
      if (body.length > 2048) return _answer(r, HttpStatus.requestEntityTooLarge, {'err': 'Too long.'});
    }
    final bytes = body.takeBytes();
    final who = _signer(r, bytes);
    if (who == null) return _answer(r, HttpStatus.unauthorized, {'err': 'Bad signature.'});
    final hub = (jsonDecode(utf8.decode(bytes)) as Map)['hub'];
    final url = hub is String ? Uri.tryParse(hub.trim()) : null;
    final host = url == null ? '' : '${url.host.toLowerCase()}${url.hasPort && url.port != 443 && url.port != 80 ? ':${url.port}' : ''}';
    if (url == null || !{'wss', 'ws', 'https', 'http'}.contains(url.scheme) || !_hostRe.hasMatch(host) || host.isEmpty) {
      return _answer(r, HttpStatus.badRequest, {'err': 'That isn\'t a relay\'s address, like wss://relay.example.com/hub.'});
    }
    final said = await _ask(host);
    if (said == null) {
      return _answer(r, HttpStatus.badRequest, {'err': 'That relay doesn\'t say whose it is. Set GHOST_REWARD_TO to your Uplink id and GHOST_FED to open on it, restart it, and try again.'});
    }
    if (said.to != who) return _answer(r, HttpStatus.forbidden, {'err': 'That relay names another Uplink id as its keeper. Set GHOST_REWARD_TO to yours.'});
    final had = _relays[said.relay];
    if (had != null && had.to != who) return _answer(r, HttpStatus.conflict, {'err': 'That relay is claimed by someone else.'});
    if (had == null && _relays.values.where((c) => c.to == who).length >= mostPerKeeper) return _answer(r, HttpStatus.tooManyRequests, {'err': 'You have claimed $mostPerKeeper relays already.'});
    final c = had ?? _Claimed(relay: said.relay, host: host, to: who, since: _now().millisecondsSinceEpoch, day: _day(_now()));
    c.host = host;
    _relays[c.relay] = c;
    _save();
    return _answer(r, had == null ? HttpStatus.created : HttpStatus.ok, {'ok': true, 'relay': c.relay, 'host': c.host});
  }
}

/// A claimed relay and its day so far.
class _Claimed {
  _Claimed({required this.relay, required this.host, required this.to, required this.since, this.day = ''});
  final String relay;
  String to;

  /// The keeper's id before they moved to new keys ([Rewards.moveKeeper]): their relay may say it until they set it again.
  String? was;
  String host, day;
  final int since;
  int probes = 0, up = 0, bytes = 0, paid = 0, lastPaid = 0;

  Map<String, Object?> toJson() => {'relay': relay, 'host': host, 'to': to, 'since': since, 'day': day, 'probes': probes, 'up': up, 'bytes': bytes, 'paid': paid, 'last': lastPaid, 'was': ?was};
  factory _Claimed.fromJson(Map j) => _Claimed(relay: j['relay'] as String, host: j['host'] as String, to: j['to'] as String, since: (j['since'] as num).toInt(), day: (j['day'] as String?) ?? '')
    ..was = j['was'] is String ? j['was'] as String : null
    ..probes = (j['probes'] as num?)?.toInt() ?? 0
    ..up = (j['up'] as num?)?.toInt() ?? 0
    ..bytes = (j['bytes'] as num?)?.toInt() ?? 0
    ..paid = (j['paid'] as num?)?.toInt() ?? 0
    ..lastPaid = (j['last'] as num?)?.toInt() ?? 0;
}

/// What any relay says of its keeper at `GET /reward`: see [Rewards]. None where `GHOST_REWARD_TO` isn't an Uplink id
/// or the relay doesn't talk to others.
class RewardCard {
  const RewardCard({required this.relayOf, required this.to});

  /// This relay's name among relays (federation.dart), asked when it is answered (it is known once federation starts).
  final String Function() relayOf;

  /// Its keeper's Uplink id.
  final String to;

  static RewardCard? from(Map<String, String> env, String Function()? relayOf) {
    final to = (env['GHOST_REWARD_TO'] ?? '').trim().toLowerCase();
    if (relayOf == null || !RegExp(r'^[0-9a-f]{32}$').hasMatch(to)) return null;
    return RewardCard(relayOf: relayOf, to: to);
  }

  Future<void> handle(HttpRequest r) async {
    String relay;
    try {
      relay = relayOf();
    } catch (_) {
      relay = '';
    }
    r.response
      ..statusCode = relay.isEmpty ? HttpStatus.serviceUnavailable : HttpStatus.ok
      ..headers.contentType = ContentType.json
      ..headers.set('cache-control', 'no-store')
      ..write(jsonEncode({'relay': relay, 'to': to}));
    await r.response.close();
  }
}
