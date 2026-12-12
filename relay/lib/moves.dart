import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'kept_whole.dart';
import 'move.dart';

/// Retired identities: who moved to new keys (the app's docs/COMPROMISE_RECOVERY.md, sections 3 and 4; stage 2). Kept
/// in `moves.json` beside `handles.json`, the same way (the whole file written to one beside and renamed over), and
/// kept for good: a few hundred bytes each.
///
/// - **One move per old id**, the first valid one this relay takes ([take]), and at most one other that contests it.
///   A repeat changes nothing. A move to another new id within [window] of the first contests it; after that it is
///   refused (`late`): out of the window a later claim is contested only by readers who saw it, never here.
/// - **Listed or not**: a move whose `d` is on the old account's device list, said from that device's listed hub name
///   (the hub works it out: accounts.dart, listedMove), is listed. Within the window a listed move ranks ahead of an
///   unlisted one: it becomes the first, the other the contest.
/// - **"This wasn't me"** ([wasnt]): within the window another device on the old account's list marks the move
///   contested.
/// - **Contested**: the username is frozen until one claimant gives it up ([release]); nothing kept per id moves.
/// - **Settled** ([settle]): once the window has closed with no contest (or a contest one claimant gave up), the things
///   kept per hub id (souls, badges, what was bought, rewards) move to the new id. Run every ten minutes and as the
///   relay starts, so a restart loses nothing of it.
/// - **Chains**: a new id may move later; followed at most [maxHops].
///
/// What follows from each change (closing the old id's connections, the username, spreading it to other relays) is the
/// hub's, told through [listen].
class Moves {
  Moves({this.dataDir, DateTime Function()? now, this.farMost = maxFar, this.farADay = farADayFromOne, this.freshADay = freshADayAPlace}) : _now = now ?? DateTime.now;

  /// [maxFar], [farADayFromOne] and [freshADayAPlace], or what a test gives in their place.
  final int farMost, farADay, freshADay;

  final Directory? dataDir;
  final DateTime Function() _now;

  /// How long after a move is taken another device can say "This wasn't me", a listed move ranks ahead of an unlisted
  /// one, and a second move contests the first (Matt, 2026-12-05, "Decided" 1).
  static const window = Duration(hours: 24);

  /// The longest chain followed (a new id that moved again, and again).
  static const maxHops = 8;

  /// Every move by old id.
  final Map<String, MoveEntry> _by = {};

  /// The moves to each new id, by new id: whose name it came by.
  final Map<String, List<String>> _toNew = {};

  final List<void Function(MoveEntry entry, MoveChange change)> _listeners = [];

  /// Told of every change: a move taken, contested, given up, settled.
  void listen(void Function(MoveEntry entry, MoveChange change) f) => _listeners.add(f);

  void _tell(MoveEntry e, MoveChange c) {
    e.far ? _farChanged() : _changed();
    for (final f in List.of(_listeners)) {
      f(e, c);
    }
  }

  int get count => _by.length;

  /// Whether [id] has moved: it is never taken as anyone again.
  bool retired(String id) => _by.containsKey(id);

  /// [old]'s move, or null.
  MoveEntry? of(String old) => _by[old];

  /// The first move for [old] as it is said: in a refused hello, to a sender, in a home record.
  Map<String, Object>? statementOf(String old) => _by[old]?.move.json;

  /// Every move, for federation to say to a relay as it links: those taken in the last [within], and never one that
  /// is [MoveEntry.far] (heard only from a relay this one doesn't keep: it is for that relay to say).
  Iterable<MoveEntry> since(Duration within) {
    final cutoff = _now().millisecondsSinceEpoch - within.inMilliseconds;
    return _by.values.where((e) => !e.far && (e.at >= cutoff || (e.contestAt ?? 0) >= cutoff || (e.wasntAt ?? 0) >= cutoff));
  }

  // --- moves that cost their sender nothing (audit of 2026-12-11, M5 and M19) ----------------------------------------
  //
  // A move is signed by keys anyone makes in a moment, so a relay that links (GHOST_FED=open lets any) could say as
  // many as its count of records allows, for ids nobody has: each was kept for good, written with the whole file as
  // it came, and said on to every other relay linked. And an install could say them for made-up old ids to itself.

  /// The most moves kept that were heard only from relays this one doesn't keep linked ([MoveEntry.far]); how many one
  /// such relay may add in a day; and how long one is kept. Past [maxFar] a new one is refused and what is kept stays.
  /// A move said here by its own install, or by one of the relays this one keeps, is none of these and is kept for good.
  static const maxFar = 20000;
  static const farADayFromOne = 1000;
  static const farLife = Duration(days: 180);

  /// New moves one place (an address, as the hub counts it) may say in a day. A person moves once, when a device was
  /// lost or taken; an office or a carrier's address, a few.
  static const freshADayAPlace = 100;

  int _far = 0;
  final Map<String, List<int>> _freshFrom = {};

  /// How many moves kept are [MoveEntry.far].
  int get farCount => _far;

  /// Whether [source] (a relay not kept, by its name, or `place:<where>`) may add one more new move today, of [most].
  bool _mayAdd(String source, int most, int now) {
    final list = _freshFrom[source] ??= [];
    list.removeWhere((t) => now - t > Duration.millisecondsPerDay);
    if (list.length >= most) return false;
    list.add(now);
    if (_freshFrom.length > 4096) _freshFrom.removeWhere((_, l) => l.isEmpty || now - l.last > Duration.millisecondsPerDay);
    return true;
  }

  /// Forgets far moves past [farLife] (the hub's sweep, by way of [save]); how many went.
  int forgetOldFar() {
    if (_far == 0) return 0;
    final cutoff = _now().millisecondsSinceEpoch - farLife.inMilliseconds;
    final old = [for (final e in _by.values) if (e.far && e.at < cutoff && (e.contestAt ?? 0) < cutoff) e.o];
    for (final o in old) {
      final e = _by.remove(o)!;
      for (final s in [e.move, ?e.contest]) {
        final list = _toNew[s.n];
        list?.remove(o);
        if (list != null && list.isEmpty) _toNew.remove(s.n);
      }
    }
    if (old.isNotEmpty) {
      _far -= old.length;
      _farChanged();
    }
    return old.length;
  }

  /// The move [id] came by as a new id: the newest whose one claimant it is (uncontested, or a contest the other gave
  /// up), or null. Its statement is [MoveEntry.claims]' one.
  MoveEntry? cameBy(String id) {
    final olds = _toNew[id];
    if (olds == null) return null;
    for (final o in olds.reversed) {
      final e = _by[o];
      if (e != null && !e.frozen && e.claimants.length == 1 && e.claimants.single == id) return e;
    }
    return null;
  }

  /// [id]'s move where it is contested and not yet given up to one claimant: its username is frozen.
  MoveEntry? frozen(String id) {
    final e = _by[id];
    return e != null && e.frozen ? e : null;
  }

  /// Whether [id] claims an old id whose move is frozen, and has not given it up.
  bool claims(String id) => (_toNew[id] ?? const []).any((o) => _by[o]?.frozen == true && _by[o]!.claimants.contains(id));

  /// Where [id] ends up following moves with one claimant (uncontested, or given up to one), at most [maxHops]: what is
  /// moved to it goes on from there.
  String follow(String id) {
    var at = id;
    for (var i = 0; i < maxHops; i++) {
      final e = _by[at];
      if (e == null || e.frozen || e.claimants.length != 1) return at;
      at = e.claimants.single;
    }
    return at;
  }

  /// The public key (base64) of [id] as a move named it: the new key of a move to it, or null.
  String? keyOf(String id) {
    for (final o in _toNew[id] ?? const <String>[]) {
      final e = _by[o];
      for (final s in [?e?.move, ?e?.contest]) {
        if (s.n == id) return s.newKey;
      }
    }
    return null;
  }

  void _index(MoveEntry e) {
    for (final s in [e.move, ?e.contest]) {
      final list = _toNew[s.n] ??= [];
      if (!list.contains(e.o)) list.add(e.o);
    }
  }

  /// Takes [json], a move statement, where it checks: [listed] says it was said from the old account's listed device.
  /// What became of it, and the entry for its old id where there is one.
  ///
  /// [place]: where the install that said it is, as the hub counts a connection ('' or ending `|` where not known): a
  /// place may say [freshADayAPlace] new ones a day ([MoveTake.busy] past that). [far]: it comes from a relay this one
  /// doesn't keep linked, named [from] ([merge]).
  ({MoveTake take, MoveEntry? entry}) take(Object? json, {bool listed = false, String place = '', bool far = false, String from = ''}) {
    final now = _now();
    final old = json is Map ? json['o'] : null;
    final had = old is String ? _by[old] : null;
    // A repeat is known without a signature checked.
    if (had != null && (had.move.sameAs(json) || (had.contest?.sameAs(json) ?? false))) {
      // Said here by its own install: no longer one heard only from afar.
      if (!far && had.far) _near(had);
      if (listed && had.move.sameAs(json) && !had.listed && now.millisecondsSinceEpoch - had.at < window.inMilliseconds && had.contest == null) {
        had.listed = true;
        _changed();
      }
      return (take: MoveTake.repeat, entry: had);
    }
    // What it may cost is looked at before its signatures are (fourteen milliseconds of arithmetic each).
    final ms = now.millisecondsSinceEpoch;
    if (had == null) {
      if (far && _far >= farMost) return (take: MoveTake.busy, entry: null);
      if (far && !_mayAdd('far:$from', farADay, ms)) return (take: MoveTake.busy, entry: null);
      if (!far && place.isNotEmpty && !place.endsWith('|') && !_mayAdd('place:$place', freshADay, ms)) return (take: MoveTake.busy, entry: null);
    }
    final m = MoveStatement.check(json, now: now);
    if (m == null) return (take: MoveTake.bad, entry: had);
    if (had != null && !far && had.far) _near(had);
    return _takeChecked(m, listed: listed, at: ms, far: far);
  }

  /// [e] was heard here, or from a relay this one keeps: one of this relay's own from now.
  void _near(MoveEntry e) {
    if (!e.far) return;
    e.far = false;
    _far--;
    _changed();
    _farChanged();
  }

  ({MoveTake take, MoveEntry? entry}) _takeChecked(MoveStatement m, {required bool listed, required int at, bool far = false}) {
    final had = _by[m.o];
    if (had == null) {
      final e = _by[m.o] = MoveEntry(m, listed: listed, at: at)..far = far;
      if (far) _far++;
      _index(e);
      _tell(e, MoveChange.taken);
      return (take: MoveTake.fresh, entry: e);
    }
    // Another statement to a new id already known for it (made again, another time): the same move.
    if (had.move.n == m.n || had.contest?.n == m.n) return (take: MoveTake.repeat, entry: had);
    if (had.contest != null) return (take: MoveTake.taken, entry: had);
    if (at - had.at >= window.inMilliseconds) return (take: MoveTake.late, entry: had);
    // A second move within the window: contested. A listed one ranks ahead of an unlisted one.
    if (listed && !had.listed) {
      had.contest = had.move;
      had.contestListed = had.listed;
      had.move = m;
      had.listed = true;
    } else {
      had.contest = m;
      had.contestListed = listed;
    }
    had.contestAt = at;
    _index(had);
    _tell(had, MoveChange.contested);
    return (take: MoveTake.contested, entry: had);
  }

  /// "This wasn't me", from the old account's listed device [device], for [old]'s move: `ok`, `again` (said already),
  /// `none` (no move for it), `late` (the window closed). The device the move says it was made on may say it too: a
  /// thief who copied a phone makes their move with that phone's device id, and the phone itself is who says it wasn't.
  String wasnt(String old, String device) {
    final e = _by[old];
    if (e == null) return 'none';
    final now = _now().millisecondsSinceEpoch;
    if (e.wasnt != null) return 'again';
    if (now - e.at >= window.inMilliseconds) return 'late';
    e.wasnt = device;
    e.wasntAt = now;
    _tell(e, MoveChange.contested);
    return 'ok';
  }

  /// [id] gives up its claim to every old id whose move it contests: where one claimant is left the username is theirs,
  /// where none is it is no one's. The entries changed.
  List<MoveEntry> release(String id) {
    final out = <MoveEntry>[];
    for (final o in List.of(_toNew[id] ?? const <String>[])) {
      final e = _by[o];
      if (e == null || !e.frozen || !e.claimants.contains(id)) continue;
      e.released.add(id);
      out.add(e);
      _tell(e, MoveChange.released);
    }
    return out;
  }

  /// A move as another relay said it ([json]: [MoveEntry.toJson]). From a relay this one keeps linked ([trusted]: one of
  /// Uplink's own, which saw the account's list and the window) all of it is taken as it says, never undoing anything
  /// this relay knows (a contest, a "wasn't me", a release stay); from any other, only its statements, as unlisted.
  /// Which of two claims is the first is changed only on the word of the rooms' relay ([authority]: the box, which keeps
  /// the accounts and the usernames for all of Uplink's relays), so every relay comes to the box's order and none goes
  /// back and forth with another. Whether anything changed here.
  ///
  /// [from]: the relay that said it, by whatever federation names it by: one that isn't kept may add [farADayFromOne]
  /// new moves a day, all of them together [maxFar], and what it says is [MoveEntry.far]: kept [farLife], in a file of
  /// its own, and not for saying on to other relays (audit of 2026-12-11, M5).
  bool merge(Object? json, {bool trusted = false, bool authority = false, String from = ''}) {
    if (json is! Map) return false;
    if (!trusted) {
      var changed = false;
      for (final s in [json['move'], json['contest']]) {
        if (s == null) continue;
        final t = take(s, far: true, from: from).take;
        if (t == MoveTake.fresh || t == MoveTake.contested) changed = true;
      }
      return changed;
    }
    final now = _now();
    final nowMs = now.millisecondsSinceEpoch;
    final m = json['move'] is Map ? _checkKnown(json['move'], now) : null;
    if (m == null) return false;
    final c = json['contest'] is Map ? _checkKnown(json['contest'], now) : null;
    if (c != null && (c.o != m.o || c.n == m.n)) return false;
    final at = json['at'] is int && (json['at'] as int) < nowMs ? json['at'] as int : nowMs;
    final theirListed = json['listed'] == true, theirContestListed = json['contestListed'] == true;
    var e = _by[m.o];
    if (e != null && e.far) _near(e);
    final created = e == null;
    var change = created ? MoveChange.taken : MoveChange.changed;
    var changed = false;
    if (e == null) {
      e = _by[m.o] = MoveEntry(m, listed: theirListed, at: at);
      changed = true;
    } else {
      // A claim this relay doesn't have: its contest, where it has none.
      void claim(MoveStatement s, bool listed) {
        if (e!.move.n == s.n || e.contest?.n == s.n || e.contest != null) return;
        e.contest = s;
        e.contestListed = listed;
        e.contestAt = json['contestAt'] is int ? json['contestAt'] as int : nowMs;
        change = MoveChange.contested;
        changed = true;
      }

      claim(m, theirListed);
      if (c != null) claim(c, theirContestListed);
      // The first as the rooms' relay has it: where it is this relay's contest, the two change places.
      if (authority && e.move.n != m.n && e.contest?.n == m.n) {
        final was = e.move;
        final wasListed = e.listed;
        e.move = e.contest!;
        e.listed = theirListed || e.contestListed;
        e.contest = was;
        e.contestListed = wasListed;
        changed = true;
      }
      if (e.move.n == m.n && theirListed && !e.listed) {
        e.listed = true;
        changed = true;
      }
      if (at < e.at) {
        e.at = at;
        changed = true;
      }
    }
    if (c != null && e.contest == null) {
      e.contest = c;
      e.contestListed = theirContestListed;
      e.contestAt = json['contestAt'] is int ? json['contestAt'] as int : nowMs;
      change = MoveChange.contested;
      changed = true;
    }
    final w = json['wasnt'];
    if (w is String && e.wasnt == null && (w.isEmpty || RegExp(r'^[0-9a-f]{32}$').hasMatch(w))) {
      e.wasnt = w;
      e.wasntAt = json['wasntAt'] is int ? json['wasntAt'] as int : nowMs;
      change = MoveChange.contested;
      changed = true;
    }
    final r = json['released'];
    if (r is List) {
      for (final id in r) {
        if (id is String && e.claimants.contains(id) && e.released.add(id)) {
          changed = true;
          if (change == MoveChange.changed) change = MoveChange.released;
        }
      }
    }
    if (!changed) return false;
    _index(e);
    // New here: taken (and, where it came contested, frozen from the start: the hub looks at [MoveEntry.contested]).
    _tell(e, change);
    return true;
  }

  /// [json] checked as a statement, or known already as one taken here (no signature checked again).
  MoveStatement? _checkKnown(Object? json, DateTime now) {
    final o = json is Map ? json['o'] : null;
    final had = o is String ? _by[o] : null;
    if (had != null && had.move.sameAs(json)) return had.move;
    if (had != null && (had.contest?.sameAs(json) ?? false)) return had.contest;
    return MoveStatement.check(json, now: now);
  }

  /// Settles each move whose window has closed: with no contest, or a contest given up to one claimant, what is kept
  /// per hub id goes to the new id (the hub, told [MoveChange.settled]). The entries settled.
  List<MoveEntry> settle() {
    forgetOldFar();
    final now = _now().millisecondsSinceEpoch;
    final out = <MoveEntry>[];
    for (final e in _by.values.toList()) {
      if (e.settled || now - e.at < window.inMilliseconds) continue;
      if (e.contested && (e.released.isEmpty || e.claimants.length != 1)) continue;
      if (e.claimants.isEmpty) continue;
      e.settled = true;
      out.add(e);
      _tell(e, MoveChange.settled);
    }
    return out;
  }

  // --- what is kept ---------------------------------------------------------------------------------------------------

  File? get _file => dataDir == null ? null : File('${dataDir!.path}/moves.json');
  bool _dirty = false;

  /// A move changed. One that is far is in the far file, and waits for that file's own write: the hub writes this one
  /// at every change, which a relay that isn't kept must not be able to ask for.
  void _changed() => _dirty = true;

  /// Moves heard only from relays not kept, in `moves-far.json`: written soon after one changes, off this thread
  /// ([KeptWhole.soon]), once for a run of them, and before [flush] returns.
  File? get _farFile => dataDir == null ? null : File('${dataDir!.path}/moves-far.json');
  late final KeptWhole? _farKept = _farFile == null ? null : KeptWhole(_farFile as File);
  bool _farDirty = false;
  Timer? _farSoon;

  Map<String, Object?> _farAll() => {'v': 1, 'moves': {for (final e in _by.entries) if (e.value.far) e.key: e.value.toJson()}};

  void _farChanged() {
    _farDirty = true;
    if (_farKept == null) return;
    _farSoon ??= Timer(const Duration(seconds: 5), () {
      _farSoon = null;
      if (!_farDirty) return;
      _farDirty = false;
      _farKept.soon(_farAll);
    });
  }

  /// Reads moves.json and moves-far.json as the relay starts. Each statement was checked when it was taken; read back
  /// for its shape alone (a statement checked again is fourteen milliseconds of arithmetic).
  void load() {
    for (final (f, far) in [(_file, false), (_farFile, true)]) {
      if (f == null || !f.existsSync()) continue;
      try {
        final all = (jsonDecode(f.readAsStringSync()) as Map)['moves'] as Map;
        for (final v in all.values) {
          final e = MoveEntry.fromJson(v);
          if (e == null || _by.containsKey(e.o)) continue;
          e.far = far;
          if (far) _far++;
          _by[e.o] = e;
          _index(e);
        }
      } catch (e) {
        stderr.writeln('${f.path} could not be read ($e): the moves in it are not known until it is put right.');
      }
    }
    forgetOldFar();
  }

  /// Writes moves.json where anything changed (to a file beside, renamed over, the relay's own user's alone to read).
  /// With [force], the far moves' file too, before this returns ([flush]).
  void save({bool force = false}) {
    final f = _file;
    if (f == null) return;
    if (force) flush();
    if (!_dirty && !force) return;
    try {
      KeptWhole.writeOwnerOnly(f, jsonEncode({'v': 1, 'moves': {for (final e in _by.entries) if (!e.value.far) e.key: e.value.toJson()}}));
      _dirty = false;
    } catch (e) {
      stderr.writeln('moves.json could not be written: $e');
    }
  }

  /// The far moves' file written now, where it waits: for the relay as it stops.
  void flush() {
    _farSoon?.cancel();
    _farSoon = null;
    if (!_farDirty || _farKept == null) return;
    _farDirty = false;
    _farKept.now(_farAll());
  }
}

/// What became of a move statement handed to [Moves.take].
enum MoveTake {
  /// The first for its old id: the id is retired from now.
  fresh,

  /// Known already (the same, or another statement to a new id already known for it).
  repeat,

  /// A move to another new id within the window: the old id is contested.
  contested,

  /// A move to another new id after the window: refused here.
  late,

  /// There is a move and a contesting one already.
  taken,

  /// Not a move statement, or one that doesn't check.
  bad,

  /// Not looked at: too many new moves from where it came today, or as many kept from relays not kept as may be.
  busy,
}

/// What changed for an old id, as [Moves.listen] is told.
enum MoveChange {
  /// Taken: the old id retired.
  taken,

  /// A second claim, or "This wasn't me": the username frozen.
  contested,

  /// A claimant gave it up.
  released,

  /// Its window closed: what is kept per hub id moved.
  settled,

  /// Something else about it changed (which claim is first, listed, when it was taken): said on, nothing else follows.
  changed,
}

/// One old id's move, as kept: the first move and whether it was listed, when it was taken here, a contesting move or
/// "This wasn't me", the claimants who gave it up, and whether what is kept per hub id has moved.
class MoveEntry {
  MoveEntry(this.move, {required this.listed, required this.at});

  MoveStatement move;
  bool listed;

  /// When this relay took it (ms): the window counts from it.
  int at;

  MoveStatement? contest;
  bool contestListed = false;
  int? contestAt;

  /// "This wasn't me": the device id it was said from ('' where it came from another relay without one), and when.
  String? wasnt;
  int? wasntAt;

  /// The new ids that gave up their claim (Handles, `release`).
  final Set<String> released = {};

  /// Whether what is kept per hub id has gone to the new id.
  bool settled = false;

  /// Heard only from a relay this one doesn't keep linked (audit of 2026-12-11, M5): it retires the old id here like
  /// any other, but is one of a capped number, kept a while and not for good, and not said on to other relays
  /// ([Moves.since] leaves it out; federation's `tellMove` should). This relay's own: never said to another.
  bool far = false;

  /// Who holds the old id's username, links and number on this relay now (the hub keeps it as it moves them): the new
  /// id, the old one while frozen, null before anything was moved. This relay's own: never said to another.
  String? holder;

  String get o => move.o;
  bool get contested => contest != null || wasnt != null;

  /// The new ids that claim it and have not given it up.
  List<String> get claimants => [for (final s in [move, ?contest]) if (!released.contains(s.n)) s.n];

  /// Contested and not given up to one claimant: its username is frozen.
  bool get frozen => contested && (released.isEmpty || claimants.length > 1);

  /// The statements of those who still claim it, the first first.
  List<MoveStatement> get claims => [for (final s in [move, ?contest]) if (!released.contains(s.n)) s];

  Map<String, Object?> toJson() => {
        'move': move.json,
        'listed': listed,
        'at': at,
        'contest': ?contest?.json,
        if (contest != null) 'contestListed': contestListed,
        'contestAt': ?contestAt,
        'wasnt': ?wasnt,
        'wasntAt': ?wasntAt,
        if (released.isNotEmpty) 'released': released.toList(),
        if (settled) 'settled': true,
        'holder': ?holder,
      };

  /// An entry read back from moves.json: its statements read for their shape (they were checked when taken).
  static MoveEntry? fromJson(Object? j) {
    if (j is! Map || j['at'] is! int) return null;
    final m = _shape(j['move']);
    if (m == null) return null;
    final e = MoveEntry(m, listed: j['listed'] == true, at: j['at'] as int);
    e.contest = _shape(j['contest']);
    e.contestListed = j['contestListed'] == true;
    e.contestAt = j['contestAt'] is int ? j['contestAt'] as int : null;
    e.wasnt = j['wasnt'] is String ? j['wasnt'] as String : null;
    e.wasntAt = j['wasntAt'] is int ? j['wasntAt'] as int : null;
    if (j['released'] is List) e.released.addAll((j['released'] as List).whereType<String>());
    e.settled = j['settled'] == true;
    e.holder = j['holder'] is String ? j['holder'] as String : null;
    return e;
  }

  /// A kept statement read back without its signatures checked: only its shape, and its time as it was.
  static MoveStatement? _shape(Object? j) => j is Map ? MoveStatement.read(j, now: DateTime.now(), verify: false).move : null;
}
