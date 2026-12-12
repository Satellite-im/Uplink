import 'dart:convert';

import '../net/crypto.dart';
import '../net/hub_carrier.dart' show NetSigner;
import 'roles.dart';

/// What a circle says of one of its spaces open to websites, for the pages there: its admins, its moderators and whoever
/// it put out, as a space's roster in form 2 (uplink-sdk, PROTOCOL.md, "Rosters"; Matt, 2026-12-12). The app itself goes
/// by the circle's signed list and never by this; a page holds the space's link alone and has nothing else to go by.
///
/// Form 2 names its space, its grants too, so an admin made here is one nowhere else. The owner's signature starts a new
/// epoch, over anything signed before; an admin's keeps the epoch and may only change who is banned.
class WebRoster {
  const WebRoster(this.json);

  /// As said and kept.
  final Map<String, Object?> json;

  static const most = 0x1fffffffffffff;
  int get epoch => json['e'] as int;
  int get version => json['v'] as int;
  String get by => json['by'] as String;
  Map<String, String> get assigned => (json['a'] as Map).cast<String, String>();
  Map<String, String> get grants => (json['g'] as Map).cast<String, String>();
  Set<String> get banned => {...(json['b'] as List).cast<String>()};

  static List<int> grantBytes(String owner, String room, String id) => utf8.encode('ghost-hangout admin v2|$owner|$room|$id');
  static List<int> epochBytes(String owner, String room, int epoch) => utf8.encode('ghost-hangout epoch v2|$owner|$room|$epoch');

  static const _order = ['o', 'v', 'roles', 'a', 'g', 'b', 'm', 'n', 'rm', 'sv', 'e', 'es', 'by', 'k'];
  static List<int> _signed(Map<String, Object?> j) => utf8.encode('ghost-hangout roster v2|${jsonEncode({for (final k in _order) if (k != 'es' || j['es'] != null) k: j[k]})}');

  static bool isId(String id) => _id.hasMatch(id);
  static final _id = RegExp(r'^[0-9a-f]{32}$'), _sig = RegExp(r'^[0-9a-f]{128}$');

  /// [j] where it is a roster of the space [room] of [owner]'s, as the circle would sign one: by the owner, or by an admin
  /// the owner named in it. Null for anything else.
  static WebRoster? read(Object? j, {required String owner, required String room}) {
    try {
      if (j is! Map || j['sv'] != 2 || j['o'] != owner || j['rm'] != room) return null;
      final e = j['e'], v = j['v'], a = j['a'], g = j['g'], b = j['b'], key = j['k'], sig = j['s'];
      if (e is! int || e < 1 || e > most || v is! int || v < 0 || v > most || a is! Map || g is! Map || b is! List || key is! String || sig is! String || !_sig.hasMatch(sig)) return null;
      if (![...a.keys, ...g.keys, ...b].every((x) => x is String && _id.hasMatch(x)) || ![...a.values, ...g.values].every((x) => x is String)) return null;
      final out = WebRoster(j.cast<String, Object?>());
      final k = NetCrypto.unhex(key), o = NetCrypto.unhex(owner), ownerId = NetCrypto.idOf(o);
      if (NetCrypto.idOf(k) != j['by'] || out.banned.contains(ownerId)) return null;
      if (!NetCrypto.verifyOnce(o, epochBytes(owner, room, e), NetCrypto.unhex('${j['es']}'))) return null;
      for (final x in out.assigned.entries) {
        if (x.value == Role.admin && !NetCrypto.verifyOnce(o, grantBytes(owner, room, x.key), NetCrypto.unhex(out.grants[x.key] ?? ''))) return null;
      }
      if (j['by'] != ownerId && !out.manages('${j['by']}')) return null;
      return NetCrypto.verify(k, _signed(out.json), NetCrypto.unhex(sig)) ? out : null;
    } catch (_) {
      return null;
    }
  }

  /// Whether [id] is an admin here who may sign the next one (the owner aside).
  bool manages(String id) => assigned[id] == Role.admin && !banned.contains(id);

  /// Whether this takes [held]'s place: of a later epoch, or a later version of the same signed by someone [held] lets,
  /// who names no admin it doesn't.
  bool replaces(WebRoster? held, {required String owner}) {
    if (held == null || epoch > held.epoch) return true;
    if (epoch < held.epoch || version <= held.version) return false;
    if (by == NetCrypto.idOf(NetCrypto.unhex(owner))) return true;
    return held.manages(by) && assigned.keys.where(manages).every(held.manages);
  }

  /// Whether this says [admins], [moderators] and [removed] already.
  bool says({required Set<String> admins, required Set<String> moderators, required Set<String> removed}) {
    final want = _assigned(admins, moderators, removed);
    return want.length == assigned.length && want.entries.every((e) => assigned[e.key] == e.value) && removed.length == banned.length && removed.containsAll(banned);
  }

  static Map<String, String> _assigned(Set<String> admins, Set<String> moderators, Set<String> removed) => {
        for (final id in {...admins, ...moderators}.difference(removed).toList()..sort()) id: admins.contains(id) ? Role.admin : Role.moderator,
      };

  /// The owner's next one: a new epoch.
  static Future<WebRoster> byOwner(NetSigner s, {required String owner, required String room, required WebRoster? held, required Set<String> admins, required Set<String> moderators, required Set<String> removed, required List<Role> roles}) async {
    final a = _assigned(admins, moderators, removed), e = (held?.epoch ?? 0) + 1;
    return _sign(s, {
      'o': owner,
      'v': held == null || held.version >= most ? 1 : held.version + 1,
      'roles': [for (final r in roles) r.toJson()],
      'a': a,
      'g': {
        for (final x in a.entries)
          if (x.value == Role.admin) x.key: held?.grants[x.key] ?? NetCrypto.hex(await s.sign(grantBytes(owner, room, x.key))),
      },
      'b': removed.toList()..sort(),
      'm': const <String>[],
      'n': Role.member,
      'rm': room,
      'sv': 2,
      'e': e,
      'es': NetCrypto.hex(await s.sign(epochBytes(owner, room, e))),
    });
  }

  /// An admin's next one, with who is banned changed; null where they may not sign it.
  Future<WebRoster?> withBans(NetSigner s, Set<String> removed) async {
    if (!manages(s.id) || removed.contains(s.id) || version >= most) return null;
    return _sign(s, {
      ...json,
      'v': version + 1,
      'a': {for (final x in assigned.entries) if (!removed.contains(x.key)) x.key: x.value},
      'g': {for (final x in grants.entries) if (!removed.contains(x.key)) x.key: x.value},
      'b': removed.toList()..sort(),
    });
  }

  static Future<WebRoster> _sign(NetSigner s, Map<String, Object?> j) async {
    final body = {...j, 'by': s.id, 'k': NetCrypto.hex(s.publicKey)};
    return WebRoster({for (final k in _order) k: body[k], 's': NetCrypto.hex(await s.sign(_signed(body)))});
  }
}
