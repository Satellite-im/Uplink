/// Managing a relay from another device, over the official relays (docs/CIRCLE_RELAYS.md in the app, section 9 and the
/// contract "Managing from another device"; Matt, 2026-12-06: "setup my home server as a relay"). The relay is on a
/// home server with nothing open, so the paired device's requests come over the link the relay keeps with an official
/// relay: the device's app gives the official relay `{"dir":"relay-manage","relay":"<name>","m":<request>}`, which it
/// passes to that relay as `{"t":"manage","q":<n>,"m":<request>}`; the answer comes back as
/// `{"t":"manage-back","q":<n>,"a":<answer>,"rkey":…,"rsig":…}` and goes to the app as
/// `{"dir":"relay-manage","relay":…,"a":…,"rkey":…,"rsig":…}`.
///
/// A request: `{"op":"get-limits"|"set-limits"|"stats"|"pause"|"resume","body":{…},"relay":"<relay name>","at":<ms>,
/// "n":"<32 hex, never used twice>","key":"<the device's P-256 key, 33 bytes hex>","sig":…}`, the signature by that key
/// over the canonical JSON of everything but `sig` (as every signature in the contracts). The relay takes it only where
/// the key is one of `managers.json`'s (in its data folder: `{"managers":["<key hex>",…]}`), it names this relay, it is
/// within five minutes of now, and its `n` hasn't been seen. The relay signs its answer: `rsig` over the canonical JSON
/// of `{"a":<answer>,"n":<the request's n>,"relay":<its name>}` by its own key (`rkey`, hex, whose name is the relay's).
/// The official relay in the middle reads nothing it could change unseen.
library;

import 'dart:convert';
import 'dart:io';

import 'p256.dart';

/// [v] as JSON with every map's keys in order and no spaces: what every signature in the contracts is over.
String canonicalJson(Object? v) {
  if (v is Map) {
    final keys = [for (final k in v.keys) '$k']..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:${canonicalJson(v[k])}').join(',')}}';
  }
  if (v is List) return '[${v.map(canonicalJson).join(',')}]';
  return jsonEncode(v);
}

/// What the relay does with a request that checked out: the answer, which stage 1's dashboard reads (stats, limits).
typedef ManageHandler = Future<Map<String, Object?>> Function(String op, Map body);

class ManageDoor {
  ManageDoor({this.managersFile, DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// `managers.json`, the paired devices' keys; none, and nobody manages this relay.
  final File? managersFile;
  final DateTime Function() _now;

  /// What is done with a request that checked out; none, and each is answered that nothing is set up.
  ManageHandler? handler;

  /// Where set, every request is handed to it whole and its answer given back, nothing checked here: the relay apps'
  /// own manager (the app's lib/relay_host/manage.dart, ManageServer) checks, pairs and signs each itself.
  Future<Map<String, Object?>> Function(Map request)? whole;

  static const ops = {'get-limits', 'set-limits', 'stats', 'pause', 'resume'};
  static const within = Duration(minutes: 5);
  final Map<String, int> _seen = {};

  /// The paired devices' keys, read each time (it is small, and pairing changes it).
  Set<String> get managers {
    final f = managersFile;
    if (f == null) return const {};
    try {
      final j = jsonDecode(f.readAsStringSync());
      final list = j is Map ? j['managers'] : j;
      if (list is! List) return const {};
      return {
        for (final k in list)
          if (k is String) k.toLowerCase() else if (k is Map && k['key'] is String) (k['key'] as String).toLowerCase(),
      };
    } catch (_) {
      return const {};
    }
  }

  /// Why [m] isn't taken by the relay named [relay], or null where it is.
  String? refusal(Object? m, String relay) {
    if (m is! Map) return 'bad';
    final op = m['op'], at = m['at'], n = m['n'], key = m['key'], sig = m['sig'];
    if (op is! String || !ops.contains(op) || (m.containsKey('body') && m['body'] is! Map)) return 'bad';
    if (m['relay'] != relay) return 'not this relay';
    if (at is! int || n is! String || !RegExp(r'^[0-9a-f]{32}$').hasMatch(n) || key is! String || !RegExp(r'^0[23][0-9a-f]{64}$').hasMatch(key) || sig is! String) return 'bad';
    final now = _now().millisecondsSinceEpoch;
    if ((now - at).abs() > within.inMilliseconds) return 'old';
    List<int> s;
    try {
      s = base64Decode(sig);
    } catch (_) {
      return 'bad';
    }
    final unsigned = {...m}..remove('sig');
    if (!P256.verify(_unhex(key), utf8.encode(canonicalJson(unsigned)), s)) return 'bad signature';
    if (!managers.contains(key)) return 'not a manager';
    _seen.removeWhere((_, t) => now - t > 2 * within.inMilliseconds);
    if (_seen.containsKey(n) || _seen.length > 100000) return 'seen';
    _seen[n] = now;
    return null;
  }

  /// [m]'s answer, where it checked out ([refusal]); else what was wrong.
  Future<Map<String, Object?>> answer(Object? m, String relay) async {
    final w = whole;
    if (w != null) {
      if (m is! Map) return {'ok': false, 'err': 'bad'};
      try {
        return await w(m);
      } catch (_) {
        return {'ok': false, 'err': 'failed'};
      }
    }
    final why = refusal(m, relay);
    if (why != null) return {'ok': false, 'err': why};
    final h = handler;
    if (h == null) return {'ok': false, 'err': 'not set up'};
    final req = m as Map;
    try {
      return await h(req['op'] as String, req['body'] is Map ? req['body'] as Map : const {});
    } catch (_) {
      return {'ok': false, 'err': 'failed'};
    }
  }

  /// What the relay signs for an answer [a] to the request numbered [n].
  static List<int> answerMessage(Map a, String n, String relay) => utf8.encode(canonicalJson({'a': a, 'n': n, 'relay': relay}));

  static List<int> _unhex(String s) => [for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)];
}
