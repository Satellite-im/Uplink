import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'kept_whole.dart';
import 'stardust_locks.dart';

/// Referring a friend (Matt, 2026-12-08: "build a refferal system into the app so people can refer a friend and if
/// that friend joins the app they get a small bit of stardust if they join and are active for 15 days they get more
/// and if they save their phone number they get even more to prevent gaming the system"; his choices: 50 / 200 / 500,
/// held until the friend's number, spent in the app only).
///
/// Each person with a verified number has a code ([codeOf]). A friend whose account is at most [claimWithin] old types
/// it in ([claim]), once. The one who referred them then gets:
///
/// - [forJoin] when the friend enters the code,
/// - [forActive] when the friend has written to someone on [activeDays] different days within [window],
/// - [forPhone] when the friend verifies a number never verified here before.
///
/// **Nothing is real until the friend's number is**: [forJoin] and [forActive] are locked (stardust_locks.dart),
/// shown to the one who referred but not theirs to use, until the friend verifies a new number; then all of it is
/// given at once, with [forPhone]. A friend who doesn't within [window], or whose number was verified here before, is
/// dropped and what was locked for them goes with them. So a thousand sign-ups with no numbers earn nothing, and one
/// number earns once, ever.
///
/// The one who referred must have a verified number (they get no code without one), a different one from the friend's,
/// and is paid for at most [most30Days] friends in 30 days and [mostInAYear] in a year, counted by their number.
/// Everything is given **bound**: it spends in the app and is never withdrawn.
///
/// Kept in `referrals.json`.
class Referrals {
  Referrals({
    required this.locks,
    required this.giveBound,
    required this.whoOf,
    required this.phoneKeyOf,
    required this.sinceOf,
    required this.nameOf,
    this.dataDir,
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  final StardustLocks locks;
  final int Function(String to, int n, String why) giveBound;

  /// handles.dart's whoOf ('phone|<hash>' for one with a number), phoneKeyOf, sinceOf (the day the account's username
  /// was first held) and usernameOf.
  final String? Function(String id) whoOf;
  final String? Function(String id) phoneKeyOf;
  final DateTime? Function(String id) sinceOf;
  final String? Function(String id) nameOf;
  final Directory? dataDir;
  final DateTime Function() _now;
  final Random _random;

  static const forJoin = 50, forActive = 200, forPhone = 500;
  static const activeDays = 15;
  static const claimWithin = Duration(days: 7);
  static const window = Duration(days: 90);
  static const most30Days = 10, mostInAYear = 50;

  static const whyJoin = 'A friend joined Uplink', whyActive = 'A friend was active for 15 days', whyPhone = 'A friend verified their number';

  /// A code's letters: no 0/O, 1/I/L, so one read aloud or copied by hand is the same.
  static const _letters = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  final Map<String, String> _codeOf = {};
  final Map<String, String> _idOf = {};
  final Map<String, Friend> _friends = {};

  /// Every number's hash verified here, with the id that verified it first ('' for one verified before this was on).
  final Map<String, String> _seen = {};

  /// When each one who referred was paid for a friend (ms), by their number, for the caps.
  final Map<String, List<int>> _paid = {};

  File? get _file => dataDir == null ? null : File('${dataDir!.path}/referrals.json');
  late final PhoneKept? _phones = _file == null ? null : PhoneKept(dataDir!, _file!);

  void load() {
    final file = _file;
    if (file == null || !file.existsSync()) return;
    try {
      final j = jsonDecode(file.readAsStringSync()) as Map;
      (j['codes'] as Map? ?? const {}).forEach((id, code) {
        _codeOf[id as String] = code as String;
        _idOf[code] = id;
      });
      (j['friends'] as Map? ?? const {}).forEach((id, f) => _friends[id as String] = Friend.fromJson(f as Map));
      // Numbers' hashes, and the someones made of them, are kept under the phone key (kept_whole.dart; audit of
      // 2026-12-11, L23), and read back as they are everywhere else.
      final pk = _phones!.reading(j);
      (j['seen'] as Map? ?? const {}).forEach((h, id) => _seen[pk?.open(h as String) ?? h as String] = id as String);
      (j['paid'] as Map? ?? const {}).forEach((who, list) => _paid[pk?.openWho(who as String) ?? who as String] = [for (final t in list as List) (t as num).toInt()]);
      if (_phones.rewrite) save();
    } catch (e) {
      stderr.writeln('referrals: referrals.json could not be read ($e)');
    }
  }

  void save() {
    final file = _file;
    if (file == null || _phones!.lost) return;
    try {
      final pk = _phones.writing();
      KeptWhole.writeOwnerOnly(file, jsonEncode({
        'v': 1,
        if (pk != null) 'pk': 1,
        'codes': _codeOf,
        'friends': {for (final e in _friends.entries) e.key: e.value.toJson()},
        'seen': {for (final e in _seen.entries) pk?.seal(e.key) ?? e.key: e.value},
        'paid': {for (final e in _paid.entries) pk?.sealWho(e.key) ?? e.key: e.value},
      }));
    } catch (e) {
      stderr.writeln('referrals: referrals.json could not be written ($e)');
    }
  }

  /// Numbers verified before referrals were on: none of them is a new person's.
  void seen(Iterable<String> hashes) {
    var changed = false;
    for (final h in hashes) {
      if (!_seen.containsKey(h)) {
        _seen[h] = '';
        changed = true;
      }
    }
    if (changed) save();
  }

  /// [id]'s code, made the first time it is asked for; null where [id] has no verified number.
  String? codeOf(String id) {
    if (!(whoOf(id)?.startsWith('phone|') ?? false)) return null;
    final had = _codeOf[id];
    if (had != null) return had;
    String code;
    do {
      code = String.fromCharCodes([for (var i = 0; i < 8; i++) _letters.codeUnitAt(_random.nextInt(_letters.length))]);
    } while (_idOf.containsKey(code));
    _codeOf[id] = code;
    _idOf[code] = id;
    save();
    return code;
  }

  /// A code as typed, or a link with one in it (…/r/CODE or ?ref=CODE), tidied: upper case, letters only.
  static String tidyCode(String typed) {
    var t = typed.trim();
    final link = RegExp(r'(?:/r/|[?&]ref=)([A-Za-z0-9]+)').firstMatch(t);
    if (link != null) t = link.group(1)!;
    return t.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  }

  /// Whether [id] may still enter a code: its account no more than [claimWithin] old, and none entered yet.
  bool canClaim(String id) {
    if (_friends.containsKey(id)) return false;
    final since = sinceOf(id);
    return since != null && _now().difference(since) <= claimWithin + const Duration(days: 1);
  }

  /// [id] says [typed] is the code of the one who referred it: the code of a refusal, or null.
  String? claim(String id, String typed) {
    final by = _idOf[tidyCode(typed)];
    if (by == null) return 'code';
    if (by == id) return 'self';
    if (_friends.containsKey(id)) return 'already';
    if (sinceOf(id) == null) return 'no_name';
    if (!canClaim(id)) return 'late';
    final mine = whoOf(id), theirs = whoOf(by);
    if (theirs == null || mine == theirs) return 'self';
    final f = Friend(by: by, at: _now().millisecondsSinceEpoch);
    _friends[id] = f;
    locks.lock(by, forJoin, whyJoin, friend: id);
    // A number verified already, first here by this very account: as good as verifying it now.
    final phone = phoneKeyOf(id);
    if (phone != null) {
      if (_seen[phone] == id) {
        _confirm(id, f);
      } else {
        _drop(id, f);
      }
    }
    save();
    return null;
  }

  /// [from] wrote to [to] (hub.dart): a day active for [from], where it is a referred friend still in its window.
  void talked(String from, String to) {
    final f = _friends[from];
    if (f == null || to == from || f.active || f.state == 'dropped') return;
    final now = _now();
    if (now.millisecondsSinceEpoch - f.at > window.inMilliseconds) return;
    if (!f.days.add(now.toUtc().toIso8601String().substring(0, 10))) return;
    if (f.days.length >= activeDays) {
      f.active = true;
      f.days.clear();
      if (f.state == 'confirmed') {
        giveBound(f.by, forActive, whyActive);
      } else {
        locks.lock(f.by, forActive, whyActive, friend: from);
      }
    }
    save();
  }

  /// [id] verified the number whose hash is [hash] (handles.dart).
  void verified(String id, String hash) {
    final first = !_seen.containsKey(hash);
    if (first) _seen[hash] = id;
    final f = _friends[id];
    if (f != null && f.state == 'waiting') {
      if (first) {
        _confirm(id, f);
      } else {
        _drop(id, f);
      }
    }
    save();
  }

  void _confirm(String id, Friend f) {
    final someone = whoOf(f.by);
    if (someone == null || someone == whoOf(id) || _capped(someone)) return _drop(id, f);
    f.state = 'confirmed';
    (_paid[someone] ??= []).add(_now().millisecondsSinceEpoch);
    locks.release(id);
    giveBound(f.by, forPhone, whyPhone);
  }

  void _drop(String id, Friend f) {
    f.state = 'dropped';
    f.days.clear();
    locks.drop(id);
  }

  bool _capped(String someone) {
    final now = _now().millisecondsSinceEpoch;
    final list = _paid[someone] ?? const <int>[];
    final month = list.where((t) => now - t < const Duration(days: 30).inMilliseconds).length;
    final year = list.where((t) => now - t < const Duration(days: 365).inMilliseconds).length;
    return month >= most30Days || year >= mostInAYear;
  }

  /// Drops friends whose window closed with no number, and forgets what is a year old: run once an hour or so.
  void tick() {
    final now = _now().millisecondsSinceEpoch;
    var changed = false;
    for (final e in _friends.entries) {
      if (e.value.state == 'waiting' && now - e.value.at > window.inMilliseconds) {
        _drop(e.key, e.value);
        changed = true;
      }
    }
    final before = _friends.length;
    _friends.removeWhere((_, f) => now - f.at > const Duration(days: 365).inMilliseconds);
    for (final list in _paid.values) {
      list.removeWhere((t) => now - t > const Duration(days: 365).inMilliseconds);
    }
    _paid.removeWhere((_, list) => list.isEmpty);
    if (changed || before != _friends.length) save();
  }

  /// Where [id] stands, for the app (`{"dir":"referral"}`): its code (or that it needs a number for one), whether it
  /// may still enter one, who referred it, and each friend it referred with what that friend brought.
  Map<String, Object?> standing(String id) {
    final mine = _friends[id];
    final friends = [for (final e in _friends.entries) if (e.value.by == id) (id: e.key, f: e.value)]..sort((a, b) => b.f.at.compareTo(a.f.at));
    var earned = 0, locked = 0;
    final list = <Map<String, Object?>>[];
    for (final (:id, :f) in friends) {
      final sum = forJoin + (f.active ? forActive : 0);
      final got = f.state == 'confirmed' ? sum + forPhone : 0;
      final held = f.state == 'waiting' ? sum : 0;
      earned += got;
      locked += held;
      list.add({
        'name': ?nameOf(id),
        'at': f.at,
        'days': f.active ? activeDays : f.days.length,
        'active': f.active,
        'state': f.state,
        'earned': got,
        'locked': held,
      });
    }
    return {
      'dir': 'referral',
      'code': ?codeOf(id),
      'needPhone': !(whoOf(id)?.startsWith('phone|') ?? false),
      'canClaim': canClaim(id),
      if (mine != null) 'by': nameOf(mine.by) ?? '',
      'friends': list,
      'earned': earned,
      'locked': locked,
      'amounts': {'join': forJoin, 'active': forActive, 'phone': forPhone, 'days': activeDays, 'within': window.inDays, 'claimDays': claimWithin.inDays},
    };
  }

  /// [old] moved to new keys as [next] (moves.dart): its code, its friends, and its place as someone's friend.
  void moved(String old, String next) {
    final code = _codeOf.remove(old);
    if (code != null) {
      _codeOf[next] = code;
      _idOf[code] = next;
    }
    final f = _friends.remove(old);
    if (f != null) _friends[next] = f;
    for (final x in _friends.values) {
      if (x.by == old) x.by = next;
    }
    for (final e in _seen.entries.toList()) {
      if (e.value == old) _seen[e.key] = next;
    }
    save();
  }
}

class Friend {
  Friend({required this.by, required this.at, this.state = 'waiting', this.active = false, Set<String>? days}) : days = days ?? {};

  factory Friend.fromJson(Map j) => Friend(
    by: j['by'] as String,
    at: (j['at'] as num).toInt(),
    state: j['state'] as String? ?? 'waiting',
    active: j['active'] == true,
    days: {for (final d in (j['days'] as List? ?? const [])) d as String},
  );

  /// Who referred them.
  String by;
  final int at;

  /// waiting (no new number yet), confirmed (one verified: everything given), dropped (none in time, one seen before,
  /// or the one who referred was over their limit).
  String state;

  /// Whether [Referrals.activeDays] were reached (and [Referrals.forActive] locked or given); the days counted so far.
  bool active;
  final Set<String> days;

  Map<String, Object?> toJson() => {'by': by, 'at': at, 'state': state, if (active) 'active': true, if (days.isNotEmpty) 'days': days.toList()};
}
