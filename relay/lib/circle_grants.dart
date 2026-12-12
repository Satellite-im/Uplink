import 'dart:convert';

import 'files_roster.dart' show FilesRoster;
import 'p256.dart';

/// A circle's grant to a circle relay, as a relay checks it (the app's docs/CIRCLE_RELAYS.md, section 3 and "Contracts
/// between the stages"; Matt, 2026-12-06). The app's lib/circles/circle_relays.dart makes and checks the same words.
///
/// A grant is the owner's, or an admin's, word that a circle relay serves their circle:
///
///     {"t":"relay-grant","v":1,"relay":"<relay name>","addr":"ghost-relay://<relay name>?via=<official relay>",
///      "direct":"<Direct node id, only where the host allows it>","room":"<room hash>",
///      "owner":"<owner hub id>","disk":…,"up":…,"down":…,"until":…,"roster":"<admin list, where by is an admin>",
///      "by":"<signer hub id>","key":"<signer public key, hex>","sig":"<base64>"}
///
/// The signature is P-256 over the UTF-8 of the canonical JSON (keys sorted, no spaces) of every field but `sig`, by
/// `key`, whose hub id is `by`. It is believed where `by` is `owner`, or an admin the owner's own admin list names:
/// `roster` is base64 of the canonical JSON `{"g":{<admin id>:<grant>},"gs":…,"gv":…,"o":<owner key, hex>}`, the
/// circle manifest's admin list (lib/circles/circle.dart), in which the owner signed each admin's grant
/// (`ghost-circle admin|<owner key>|<id>`) and the list's generation (`ghost-circle grants|<owner key>|<gv>|<g>`); and
/// where `until` is ahead, by no more than [mostDays]. `addr` must name the relay through an official one and no Direct
/// node (members reach a circle relay only through hops); `direct`, where there is one, is a node id.
///
/// Old lists: an admin the owner has since removed still holds a list from when they were one, signed and true then.
/// [CircleGrantBook] keeps the highest generation believed for each room and refuses a grant under an older one, as
/// relay/lib/files.dart does a space's roster. A grant the owner signed needs no list.
///
/// What it sees: the relay's name and address, the hash of the circle's room (never its name, seed or members), the
/// limits, the owner's and admins' hub ids and the owner's key. Nothing said in the circle.
class CircleGrant {
  CircleGrant._(this.relay, this.addr, this.direct, this.room, this.owner, this.by, this.disk, this.up, this.down, this.until, this.generation, this.admins, this.raw);

  /// A grant lasts ninety days; one reaching further than this is refused.
  static const mostDays = 91;

  /// The most admins a list may name for the relay to check their grants (each a signature).
  static const mostAdmins = 64;

  final String relay, addr, room, owner, by;

  /// The relay's Direct node id, where its host lets its circles reach it directly while the official relays are down.
  final String? direct;
  final int disk, up, down, until;

  /// The admin list's generation (0 where the owner signed, or a circle from before generations), and the admins it
  /// names whose grant checked out (empty where the owner signed).
  final int generation;
  final Set<String> admins;

  /// The grant as it came.
  final Map<String, Object?> raw;

  /// The UTF-8 of [m]'s canonical JSON: every field but `sig`, keys sorted, no spaces.
  static List<int> canonical(Map<String, Object?> m) {
    final keys = m.keys.where((k) => k != 'sig').toList()..sort();
    return utf8.encode(jsonEncode({for (final k in keys) k: m[k]}));
  }

  /// Whether [m] is signed by the `key` it names, whose hub id is its `by`.
  static bool signed(Map<String, Object?> m) {
    final by = m['by'], key = m['key'], sig = m['sig'];
    if (by is! String || key is! String || sig is! String || !RegExp(r'^0[23][0-9a-f]{64}$').hasMatch(key)) return false;
    try {
      final k = FilesRoster.unhex(key);
      return FilesRoster.idOf(k) == by && P256.verify(k, canonical(m), base64.decode(sig));
    } catch (_) {
      return false;
    }
  }

  /// The grant in [json] (a map, or its JSON text), where it is one to believe at [now]; null where it isn't.
  static CircleGrant? check(Object? json, {DateTime? now}) {
    try {
      final m = (json is String ? jsonDecode(json) : json);
      if (m is! Map) return null;
      final g = m.cast<String, Object?>();
      if (g['t'] != 'relay-grant' || g['v'] != 1) return null;
      final relay = g['relay'], room = g['room'], owner = g['owner'], by = g['by'], until = g['until'];
      if (relay is! String || !RegExp(r'^[0-9a-f]{32}$').hasMatch(relay)) return null;
      if (room is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(room)) return null;
      if (owner is! String || by is! String || until is! int) return null;
      final addr = g['addr'], direct = g['direct'];
      if (addr is! String || !isAddr(addr, relay)) return null;
      if (direct != null && (direct is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(direct))) return null;
      final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
      if (until <= at || until > at + const Duration(days: mostDays).inMilliseconds) return null;
      if (!signed(g)) return null;
      var generation = 0;
      var admins = <String>{};
      if (by != owner) {
        final list = adminList(g['roster'], owner: owner, by: by);
        if (list == null || !list.admins.contains(by)) return null;
        generation = list.generation;
        admins = list.admins;
      }
      return CircleGrant._(relay, addr, direct as String?, room, owner, by, _int(g['disk']), _int(g['up']), _int(g['down']), until, generation, admins, Map.unmodifiable(g));
    } catch (_) {
      return null;
    }
  }

  /// Whether [addr] is [relay]'s address through an official relay: `ghost-relay://<relay>?via=<hub>` and nothing else.
  static bool isAddr(String addr, String relay) {
    if (addr.length > 400) return false;
    try {
      final u = Uri.parse(addr);
      final q = u.queryParameters;
      return u.scheme == 'ghost-relay' && u.host == relay && !u.hasPort && u.userInfo.isEmpty && (u.path.isEmpty || u.path == '/') && q.length == 1 && (q['via'] ?? '').isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// The admin list in [roster] (base64 of its canonical JSON) where the owner whose hub id is [owner] signed it: its
  /// generation and the admins whose grant checks out. Null where it isn't the owner's.
  ///
  /// [by], where given, is the admin whose grant must be among them: theirs is checked first, so a list that doesn't
  /// name them, or names them with a signature that isn't the owner's, costs one check and not one for every admin it
  /// lists (audit of 2026-12-11, M3).
  static ({int generation, Set<String> admins})? adminList(Object? roster, {required String owner, String? by}) {
    if (roster is! String || roster.isEmpty) return null;
    try {
      final j = jsonDecode(utf8.decode(base64.decode(roster)));
      if (j is! Map || j['o'] is! String || j['gv'] is! int || j['g'] is! Map) return null;
      final o = j['o'] as String;
      final ownerKey = FilesRoster.unhex(o);
      if (ownerKey.length != 33 || FilesRoster.idOf(ownerKey) != owner) return null;
      final grants = {for (final e in (j['g'] as Map).entries) '${e.key}': '${e.value}'};
      if (grants.length > mostAdmins) return null;
      final gv = j['gv'] as int;
      if (gv < 0) return null;
      if (by != null) {
        final theirs = grants[by];
        if (theirs == null || !P256.verify(ownerKey, utf8.encode('ghost-circle admin|$o|$by'), FilesRoster.unhex(theirs))) return null;
      }
      if (gv > 0) {
        final gs = j['gs'];
        if (gs is! String || !P256.verify(ownerKey, utf8.encode('ghost-circle grants|$o|$gv|${jsonEncode(_sorted(grants))}'), FilesRoster.unhex(gs))) return null;
      }
      final admins = <String>{};
      for (final e in grants.entries) {
        if (e.key == by) {
          admins.add(e.key);
          continue;
        }
        if (P256.verify(ownerKey, utf8.encode('ghost-circle admin|$o|${e.key}'), FilesRoster.unhex(e.value))) admins.add(e.key);
      }
      return (generation: gv, admins: admins);
    } catch (_) {
      return null;
    }
  }

  /// Whether [json] is a withdraw of this grant to believe: signed, for this relay and room, by the owner or an admin
  /// this grant's list names. A withdraw by the relay's own host the relay acts on itself, by no longer showing it.
  bool withdrawnBy(Object? json) {
    try {
      final m = (json is String ? jsonDecode(json) : json);
      if (m is! Map) return false;
      final w = m.cast<String, Object?>();
      if (w['t'] != 'relay-withdraw' || w['v'] != 1 || w['relay'] != relay || w['room'] != room || w['at'] is! int) return false;
      if (!signed(w)) return false;
      final who = w['by'];
      return who == owner || admins.contains(who);
    } catch (_) {
      return false;
    }
  }

  static Map<String, String> _sorted(Map<String, String> m) => Map.fromEntries(m.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
  static int _int(Object? v) => v is int && v >= 0 ? v : 0;
}

/// The grants a relay holds or has been shown, checked as they come: one for each relay and room, the newest, and for
/// each room the highest admin list generation believed, so a removed admin's older list is refused.
class CircleGrantBook {
  CircleGrantBook({this.now});
  final DateTime Function()? now;

  final Map<String, CircleGrant> _grants = {};
  final Map<String, int> _generation = {};

  /// Takes [json] where it checks out ([CircleGrant.check]) and isn't under an older admin list than one believed for
  /// its room, nor older than the grant held for the same relay and room. Answers the grant taken, or null.
  CircleGrant? take(Object? json) {
    final g = CircleGrant.check(json, now: now?.call());
    if (g == null) return null;
    // By the room and the owner the list is signed by: one owner's list says nothing of another's, so a list someone
    // made up under a key of their own can't put a room's real admins' out of date (audit of 2026-12-11, M3).
    final of = '${g.room}|${g.owner}';
    if (g.by != g.owner && g.generation < (_generation[of] ?? 0)) return null;
    final key = '${g.relay}|${g.room}';
    final had = _grants[key];
    if (had != null && had.until >= g.until) return null;
    if (g.by != g.owner) _generation[of] = g.generation;
    return _grants[key] = g;
  }

  /// Ends the grant [json] withdraws, where it is one to believe. Answers whether one ended.
  bool withdraw(Object? json) {
    try {
      final m = json is String ? jsonDecode(json) : json;
      if (m is! Map) return false;
      final key = '${m['relay']}|${m['room']}';
      final g = _grants[key];
      if (g == null || !g.withdrawnBy(m)) return false;
      _grants.remove(key);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The grants still running, for [relay] where given.
  List<CircleGrant> live({String? relay}) {
    final at = (now?.call() ?? DateTime.now()).millisecondsSinceEpoch;
    _grants.removeWhere((_, g) => g.until <= at);
    return [for (final g in _grants.values) if (relay == null || g.relay == relay) g];
  }
}

/// The official relay's checks of what circle relays show it (stage 2's verifier, wired into [Federation] as its
/// `grantCheck` and `withdrawCheck`): a grant is believed where [CircleGrant.check] passes for the relay showing it
/// and its admin list is no older than the newest believed for its room; a withdraw where it ends a grant believed here
/// (signed by the circle's owner, or an admin that grant's list names). The same grant shown again, as a relay dials
/// again, is believed again.
///
/// Whose a circle is is not this class's to say: a grant names its owner itself. [Federation] gives it only grants
/// whose owner is the one the circle's Files space is kept for (`Federation.ownerOfRoom`; audit of 2026-12-11, M3).
class CircleGrantChecks {
  final Map<String, CircleGrant> _held = {};
  final Map<String, int> _generation = {};

  /// The circle's room hash where [grant] is good for [relay] at [now], else null.
  String? grant(Map grant, {required String relay, required DateTime now}) {
    final g = CircleGrant.check(grant, now: now);
    if (g == null || g.relay != relay) return null;
    if (g.by != g.owner) {
      // By the room and the owner the list is signed by (audit of 2026-12-11, M3): a list made up under another key
      // says nothing of the real owner's. The newest 100,000 are kept.
      final of = '${g.room}|${g.owner}';
      final had = _generation.remove(of) ?? 0;
      _generation[of] = had;
      if (g.generation < had) return null;
      _generation[of] = g.generation;
      while (_generation.length > 100000) {
        _generation.remove(_generation.keys.first);
      }
    }
    _held['$relay|${g.room}'] = g;
    while (_held.length > 100000) {
      _held.remove(_held.keys.first);
    }
    return g.room;
  }

  /// The circle's room hash where [withdraw] ends [relay]'s grant believed here, else null.
  String? withdraw(Map withdraw, {required String relay}) {
    final room = withdraw['room'];
    if (room is! String) return null;
    final key = '$relay|$room';
    final g = _held[key];
    if (g == null || !g.withdrawnBy(withdraw)) return null;
    _held.remove(key);
    return room;
  }
}
