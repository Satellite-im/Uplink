import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'kept_whole.dart';
import 'sha256.dart';

/// Stardust for bringing people to Uplink (Matt, 2026-12-08: "we should be able to earn them by running relays or
/// inviting users. We want to avoid this being able to be gamified"). The design is the app's docs/stardust_token.md.
///
/// Nothing is paid for a sign-up: anyone can make a sign-up. It is paid for a person who goes on using Uplink with
/// people other than the one who invited them, in two milestones:
///
/// - **A**: the person invited was active on [daysForA] different days within their first [window]. The inviter gets
///   [forInviterA], the person invited [forInvitee].
/// - **B**: [window] after, they have written to at least [peopleForB] established people (a verified number and an
///   account [inviterAge] old: [established]) other than the inviter and the inviter's other keys. The inviter gets
///   [forInviterB].
///
/// **Who invited whom is this relay's to say**, never the app's: it is whoever first left an invite (invites.dart) for
/// the number the person verified, before that number was ever verified here. The number's hash must never have been
/// verified on any account before ([_seen]), so a number is worth one invite, ever; the inviter must be someone (a
/// verified number) [inviterAge] old, not the person themselves (their [whoOf] differs), and is paid for at most
/// [mostIn30Days] people in 30 days and [mostInAYear] in a year.
///
/// **Every reward is bound** (stardust_buckets.dart): it spends in the app (cosmetics, VPN data) and is never withdrawn,
/// so farming invites earns nothing that leaves the app. It is also why the iOS app may show it: Apple's guideline
/// 3.1.5(b) refuses crypto paid for getting others to download an app. And each can be taken back for [takeBackFor]
/// ([fake]) if the person invited turns out not to be a person.
///
/// **What is kept** is as little as answers the question: for each person in their [window], the days they were active
/// and a count of salted hashes of who they wrote to (the salt their own, made here and dropped with them), never who;
/// all of it dropped once milestone B is decided. The numbers' hashes are those handles.dart keeps already.
///
/// Kept in `invite_rewards.json`.
class InviteRewards {
  InviteRewards({
    required this.giveBound,
    required this.takeBack,
    required this.phoneKeyOf,
    required this.whoOf,
    required this.sinceOf,
    required this.established,
    this.dataDir,
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  /// handles.dart's giveBound and takeBack: Stardust given bound, and given back.
  final int Function(String to, int n, String why) giveBound;
  final int Function(String id, int n, String why) takeBack;
  final String? Function(String id) phoneKeyOf;
  final String? Function(String id) whoOf;
  final DateTime? Function(String id) sinceOf;

  /// Whether [id] is an established person: a verified number, and an account [inviterAge] old.
  final bool Function(String id) established;
  final Directory? dataDir;
  final DateTime Function() _now;
  final Random _random;

  static const forInviterA = 250, forInviterB = 250, forInvitee = 250;
  static const daysForA = 7, peopleForB = 3;
  static const window = Duration(days: 30);
  static const inviterAge = Duration(days: 30);
  static const mostIn30Days = 10, mostInAYear = 50;
  static const takeBackFor = Duration(days: 90);

  /// How long an invite left counts toward who invited whom.
  static const leftFor = Duration(days: 45);

  /// The first invite left for each number's hash: who left it, and when (ms).
  final Map<String, ({String by, int at})> _left = {};

  /// Every number's hash verified here since this was on, so a number brings one reward, ever.
  final Set<String> _seen = {};

  /// The people in their window, by id.
  final Map<String, _Invitee> _invitees = {};

  /// What was paid, kept [takeBackFor]: for the caps, and to be taken back.
  final List<_Paid> _paid = [];

  File? get _file => dataDir == null ? null : File('${dataDir!.path}/invite_rewards.json');
  bool _dirty = false;

  void load() {
    final file = _file;
    if (file == null || !file.existsSync()) return;
    try {
      final j = jsonDecode(file.readAsStringSync()) as Map;
      // Numbers' hashes, and the someones made of them, are kept under the phone key (kept_whole.dart; audit of
      // 2026-12-11, L23), and read back as they are everywhere else.
      final pk = _phones!.reading(j);
      String hash(String h) => pk?.open(h) ?? h;
      String who(String w) => pk?.openWho(w) ?? w;
      (j['left'] as Map? ?? const {}).forEach((h, l) => _left[hash(h as String)] = (by: (l as Map)['by'] as String, at: (l['at'] as num).toInt()));
      _seen.addAll((j['seen'] as List? ?? const []).cast<String>().map(hash));
      (j['invitees'] as Map? ?? const {}).forEach((id, i) => _invitees[id as String] = _Invitee.fromJson({...i as Map, 'someone': who(i['someone'] as String)}));
      _paid.addAll([for (final p in (j['paid'] as List? ?? const [])) _Paid.fromJson({...p as Map, 'someone': who(p['someone'] as String)})]);
      (j['yearly'] as Map? ?? const {}).forEach((w, list) => _yearly[who(w as String)] = [for (final at in list as List) (at as num).toInt()]);
      if (_phones.rewrite) _dirty = true;
    } catch (_) {}
  }

  /// Writes invite_rewards.json where anything changed.
  void save() {
    final file = _file;
    if (file == null || !_dirty || _phones!.lost) return;
    _dirty = false;
    try {
      final pk = _phones.writing();
      String hash(String h) => pk?.seal(h) ?? h;
      String who(String w) => pk?.sealWho(w) ?? w;
      KeptWhole.writeOwnerOnly(file, jsonEncode({
        'v': 1,
        if (pk != null) 'pk': 1,
        'left': {for (final e in _left.entries) hash(e.key): {'by': e.value.by, 'at': e.value.at}},
        'seen': [for (final h in _seen) hash(h)],
        'invitees': {for (final e in _invitees.entries) e.key: {...e.value.toJson(), 'someone': who(e.value.someone)}},
        'paid': [for (final p in _paid) {...p.toJson(), 'someone': who(p.someone)}],
        'yearly': {for (final e in _yearly.entries) who(e.key): e.value},
      }));
    } catch (_) {}
  }

  late final PhoneKept? _phones = _file == null ? null : PhoneKept(dataDir!, _file!);

  static String _day(DateTime at) => at.toUtc().toIso8601String().substring(0, 10);

  /// Numbers verified here already ([hashes]: handles.dart's phoneKeys, at start): seen, so none of them is a new
  /// person's (2026-12-08 audit: a number verified before invite rewards were on, moved to a fresh account, counted
  /// as new).
  void seen(Iterable<String> hashes) {
    for (final h in hashes) {
      if (_seen.add(h)) _dirty = true;
    }
    save();
  }

  /// [by] left an invite for the number whose hash is [hash] (invites.dart). The first stands.
  void left(String by, String hash) {
    if (_seen.contains(hash) || _left.containsKey(hash)) return;
    _left[hash] = (by: by, at: _now().millisecondsSinceEpoch);
    _dirty = true;
  }

  /// [id] verified the number whose hash is [hash] (handles.dart). Where an invite for it was left first and the
  /// number was never verified before, [id] is someone's invitee from now on: whether it is.
  bool verified(String id, String hash) {
    final now = _now();
    final first = _seen.add(hash);
    final left = _left.remove(hash);
    _dirty = true;
    if (!first || left == null || now.millisecondsSinceEpoch - left.at > leftFor.inMilliseconds) return false;
    if (left.by == id || _invitees.containsKey(id)) return false;
    final mine = whoOf(id), theirs = whoOf(left.by);
    if (theirs == null || mine == theirs) return false;
    // The account is new: it came to be after the invite was left (a day's grace, since sinceOf is a day).
    final since = sinceOf(id);
    if (since != null && since.isBefore(DateTime.fromMillisecondsSinceEpoch(left.at, isUtc: true).subtract(const Duration(days: 1)))) return false;
    _invitees[id] = _Invitee(by: left.by, someone: theirs, at: now.millisecondsSinceEpoch, salt: hexOf([for (var i = 0; i < 16; i++) _random.nextInt(256)]));
    return true;
  }

  /// [from] wrote to [to] (hub.dart): a day active for [from], and [to] counted toward milestone B, where [from] is in
  /// their window. Cheap where it is not: one lookup.
  void talked(String from, String to) {
    final i = _invitees[from];
    // Writing to oneself (one's own other devices) is no day active (2026-12-08 audit).
    if (i == null || to == from) return;
    final day = _day(_now());
    if (i.days.add(day)) _dirty = true;
    if (to == i.by || i.people.length >= peopleForB) return;
    final someone = whoOf(to);
    if (someone == null || someone == i.someone || !established(to)) return;
    if (i.people.add(hexOf(sha256(utf8.encode('${i.salt}|$someone'))).substring(0, 16))) _dirty = true;
  }

  /// Pays what is due and drops what is decided: run once an hour or so.
  void tick() {
    final now = _now().millisecondsSinceEpoch;
    _paid.removeWhere((p) => now - p.at > takeBackFor.inMilliseconds);
    _left.removeWhere((_, l) => now - l.at > leftFor.inMilliseconds);
    for (final e in _invitees.entries.toList()) {
      final id = e.key, i = e.value;
      final age = now - i.at;
      if (!i.reachedA && i.days.length >= daysForA && age <= window.inMilliseconds) {
        i.reachedA = true;
        // B is paid only where A was: an inviter past the caps for A is past them for B too (2026-12-08 audit: B had
        // none).
        i.paidA = _pay(i.by, i.someone, id, 'A', forInviterA, 'Someone you invited is using Uplink');
        giveBound(id, forInvitee, 'Welcome: you were invited');
        _paid.add(_Paid(to: id, someone: '', invitee: id, which: 'invitee', n: forInvitee, at: now));
      }
      if (age > window.inMilliseconds) {
        if (i.paidA && i.people.length >= peopleForB) {
          _pay(i.by, i.someone, id, 'B', forInviterB, 'Someone you invited made Uplink theirs');
        }
        _invitees.remove(id);
      }
      _dirty = true;
    }
    save();
  }

  /// Pays [inviter] for [invitee]'s milestone [which], within the caps and while they are still someone established:
  /// whether it did.
  bool _pay(String inviter, String someone, String invitee, String which, int n, String why) {
    final now = _now().millisecondsSinceEpoch;
    if (!established(inviter) || whoOf(inviter) != someone) return false;
    final mine = _paid.where((p) => p.someone == someone && p.which == 'A');
    if (which == 'A') {
      if (mine.where((p) => now - p.at <= const Duration(days: 30).inMilliseconds).length >= mostIn30Days) return false;
      if (_year(someone, now) >= mostInAYear) return false;
    }
    giveBound(inviter, n, why);
    _paid.add(_Paid(to: inviter, someone: someone, invitee: invitee, which: which, n: n, at: now));
    if (which == 'A') (_yearly[someone] ??= []).add(now);
    return true;
  }

  /// How many people [someone] was paid for (milestone A) in the last year. [_paid] is kept only [takeBackFor], so the
  /// year has its own list.
  int _year(String someone, int now) {
    final y = _yearly[someone];
    if (y == null) return 0;
    y.removeWhere((at) => now - at > const Duration(days: 365).inMilliseconds);
    return y.length;
  }

  final Map<String, List<int>> _yearly = {};

  /// [invitee] was not a person (found by hand, or by a check of its own): everything paid for them in the last
  /// [takeBackFor] is taken back, from the inviter and from them, and they are dropped. How much was taken.
  int fake(String invitee, String why) {
    _invitees.remove(invitee);
    var taken = 0;
    _paid.removeWhere((p) {
      if (p.invitee != invitee) return false;
      taken += takeBack(p.to, p.n, why);
      return true;
    });
    _dirty = true;
    save();
    return taken;
  }

  /// [old] moved to new keys as [next] (moves.dart): who they invited, and their window, are [next]'s.
  void moved(String old, String next) {
    final i = _invitees.remove(old);
    if (i != null) _invitees[next] = i;
    for (final x in _invitees.values) {
      if (x.by == old) x.by = next;
    }
    for (final p in _paid) {
      if (p.to == old) p.to = next;
      if (p.invitee == old) p.invitee = next;
    }
    _dirty = true;
  }

  /// Where [id] stands, for the app: in its window or not, how many days it has, and whether A was paid.
  Map<String, Object?>? standing(String id) {
    final i = _invitees[id];
    if (i == null) return null;
    return {'days': i.days.length, 'need': daysForA, 'paidA': i.reachedA, 'until': i.at + window.inMilliseconds};
  }
}

class _Invitee {
  _Invitee({required this.by, required this.someone, required this.at, required this.salt});
  String by;
  final String someone, salt;
  final int at;
  final Set<String> days = {}, people = {};

  /// Milestone A was reached (the person invited was paid), and the inviter paid for it.
  bool reachedA = false, paidA = false;

  Map<String, Object?> toJson() => {
    'by': by,
    'someone': someone,
    'at': at,
    'salt': salt,
    'days': days.toList(),
    'people': people.toList(),
    'paidA': paidA,
    'reachedA': reachedA,
  };
  factory _Invitee.fromJson(Map j) => _Invitee(by: j['by'] as String, someone: j['someone'] as String, at: (j['at'] as num).toInt(), salt: j['salt'] as String)
    ..days.addAll((j['days'] as List? ?? const []).cast<String>())
    ..people.addAll((j['people'] as List? ?? const []).cast<String>())
    ..paidA = j['paidA'] == true
    ..reachedA = j['reachedA'] == true || j['paidA'] == true;
}

class _Paid {
  _Paid({required this.to, required this.someone, required this.invitee, required this.which, required this.n, required this.at});
  String to, invitee;
  final String someone, which;
  final int n, at;

  Map<String, Object?> toJson() => {'to': to, 'someone': someone, 'invitee': invitee, 'which': which, 'n': n, 'at': at};
  factory _Paid.fromJson(Map j) => _Paid(to: j['to'] as String, someone: j['someone'] as String, invitee: j['invitee'] as String, which: j['which'] as String, n: (j['n'] as num).toInt(), at: (j['at'] as num).toInt());
}
