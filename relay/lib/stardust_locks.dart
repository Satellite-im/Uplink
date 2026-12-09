import 'dart:convert';
import 'dart:io';

/// Stardust a person can see but not use yet (Matt, 2026-12-08: "Make new accounts have the funds locked but in the
/// account so they can't interact with them but can see what they WILL get when their accounts have the right age and
/// phone number so it's still enticing for new users").
///
/// A locked amount is not part of anyone's total (handles.dart's souls): it can't be spent, sent or withdrawn, and the
/// shop and the bridge never see it. It is kept here with what it waits for, and said to the app with the total
/// ([said]) so the app can show it and what is left to do. When its wait is over it is given for real:
///
/// - **grown** (the welcome gift): the account is [age] old and its number was verified [age] ago, both
///   ([grown], handles.dart's establishedPerson). It is given **free**, so it can be withdrawn (Matt chose
///   "Withdrawable"): a month's wait and a number of one's own are what stop it being farmed.
/// - **friend** (a referral's reward, referrals.dart): the friend it was for verified a number never seen here before.
///   It is given **bound** (Matt: "In the app only"), so referring people never pays out anything that leaves the app
///   (Apple's guideline 3.1.5(b) refuses crypto paid for getting others to download an app). A friend who never does
///   in time is [drop]ped, and what was locked for them with it.
///
/// Kept in `stardust_locks.json`, written whole (a file beside, renamed over) on every change.
class StardustLocks {
  StardustLocks({
    required this.creditFree,
    required this.giveBound,
    required this.grown,
    required this.told,
    this.dataDir,
    this.age = const Duration(days: 30),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// handles.dart's creditFree and giveBound: how a lock is given once its wait is over.
  final int Function(String to, int n, String why, String by) creditFree;
  final int Function(String to, int n, String why) giveBound;

  /// Whether [id] is old enough for a grown lock: its account and its number both [age] old.
  final bool Function(String id) grown;

  /// [id]'s locks changed with nothing given: say its Stardust to it again.
  final void Function(String id) told;
  final Directory? dataDir;

  /// How old an account and its number must be for the welcome gift (the bridge's GHOST_STARDUST_MIN_AGE_DAYS and
  /// GHOST_STARDUST_PHONE_AGE_DAYS, 30 each).
  final Duration age;
  final DateTime Function() _now;

  final Map<String, List<Lock>> _locks = {};

  File? get _file => dataDir == null ? null : File('${dataDir!.path}/stardust_locks.json');

  void load() {
    final file = _file;
    if (file == null || !file.existsSync()) return;
    try {
      final j = jsonDecode(file.readAsStringSync()) as Map;
      final locks = <String, List<Lock>>{};
      (j['locks'] as Map? ?? const {}).forEach((id, list) => locks[id as String] = [for (final l in list as List) Lock.fromJson(l as Map)]);
      _locks.addAll(locks);
    } catch (e) {
      stderr.writeln('stardust: stardust_locks.json could not be read ($e)');
    }
  }

  void _save() {
    final file = _file;
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      final tmp = File('${file.path}.tmp')
        ..writeAsStringSync(jsonEncode({
          'v': 1,
          'locks': {for (final e in _locks.entries) e.key: [for (final l in e.value) l.toJson()]},
        }));
      tmp.renameSync(file.path);
    } catch (e) {
      stderr.writeln('stardust: stardust_locks.json could not be written ($e)');
    }
  }

  /// Locks [n] for [id]: the welcome gift ([friend] null, waiting until [id] is [grown]) or a referral's reward
  /// (waiting on [friend]). Told to [id].
  void lock(String id, int n, String why, {String? friend}) {
    if (n <= 0) return;
    (_locks[id] ??= []).add(Lock(n: n, why: why, friend: friend, at: _now().millisecondsSinceEpoch));
    _save();
    told(id);
  }

  /// All [id] has locked.
  int lockedOf(String id) => (_locks[id] ?? const <Lock>[]).fold(0, (s, l) => s + l.n);

  /// What [id]'s locks are, for the app: each amount, why, and what it waits for ('grown', or 'friend' with the
  /// friend's id). Null where it has none.
  Map<String, Object?>? said(String id, {String? Function(String id)? nameOf}) {
    final list = _locks[id];
    if (list == null || list.isEmpty) return null;
    return {
      'n': lockedOf(id),
      'list': [
        for (final l in list)
          {
            'n': l.n,
            'why': l.why,
            'until': l.friend == null ? 'grown' : 'friend',
            if (l.friend != null) 'friend': ?nameOf?.call(l.friend!),
          },
      ],
    };
  }

  /// Gives [id] every grown lock it has, where it is [grown] now: how much.
  int ripen(String id) {
    final list = _locks[id];
    if (list == null || !list.any((l) => l.friend == null) || !grown(id)) return 0;
    final ripe = [for (final l in list) if (l.friend == null) l];
    list.removeWhere((l) => l.friend == null);
    if (list.isEmpty) _locks.remove(id);
    _save();
    var given = 0;
    for (final l in ripe) {
      creditFree(id, l.n, l.why, 'unlocked');
      given += l.n;
    }
    return given;
  }

  /// [friend] verified a new number: every lock waiting on them is given, bound. How much.
  int release(String friend) {
    var given = 0;
    final due = <(String, Lock)>[];
    for (final e in _locks.entries) {
      for (final l in e.value) {
        if (l.friend == friend) due.add((e.key, l));
      }
      e.value.removeWhere((l) => l.friend == friend);
    }
    if (due.isEmpty) return 0;
    _locks.removeWhere((_, list) => list.isEmpty);
    _save();
    for (final (to, l) in due) {
      giveBound(to, l.n, l.why);
      given += l.n;
    }
    return given;
  }

  /// [friend] won't be counted (never verified a number in time, or one seen before): every lock waiting on them is
  /// dropped and told. How much.
  int drop(String friend) {
    var dropped = 0;
    final who = <String>{};
    for (final e in _locks.entries) {
      for (final l in e.value) {
        if (l.friend == friend) {
          dropped += l.n;
          who.add(e.key);
        }
      }
      e.value.removeWhere((l) => l.friend == friend);
    }
    if (who.isEmpty) return 0;
    _locks.removeWhere((_, list) => list.isEmpty);
    _save();
    who.forEach(told);
    return dropped;
  }

  /// Gives every grown lock that is due: run once an hour or so.
  void tick() {
    for (final id in [for (final e in _locks.entries) if (e.value.any((l) => l.friend == null)) e.key]) {
      ripen(id);
    }
  }

  /// [old] moved to new keys as [next] (moves.dart): its locks are [next]'s, and locks waiting on [old] wait on [next].
  void moved(String old, String next) {
    final mine = _locks.remove(old);
    if (mine != null) (_locks[next] ??= []).addAll(mine);
    for (final list in _locks.values) {
      for (final l in list) {
        if (l.friend == old) l.friend = next;
      }
    }
    _save();
  }
}

class Lock {
  Lock({required this.n, required this.why, required this.at, this.friend});

  factory Lock.fromJson(Map j) => Lock(n: (j['n'] as num).toInt(), why: j['why'] as String? ?? '', at: (j['at'] as num?)?.toInt() ?? 0, friend: j['friend'] as String?);

  final int n, at;
  final String why;

  /// The referred friend it waits on; null for the welcome gift, which waits on its owner being grown.
  String? friend;

  Map<String, Object?> toJson() => {'n': n, 'why': why, 'at': at, 'friend': ?friend};
}
