import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'host_limits.dart';

/// A circle relay's traffic and disk limits, as the hub, its doors, Files and hops see them (docs/CIRCLE_RELAYS.md,
/// section 2). Made only for a relay its host gave limits ([HostLimits]); every part of the relay takes a null one and
/// is then exactly as it was, so the official relays (bin/relay.dart) never make one.
///
/// - **Bandwidth.** A token bucket for each direction ([TokenBucket]), across every connection: WebSocket
///   (ws_door.dart, through the [WireBudget] that carries it), Files (files.dart) and hops (hop.dart). Over the cap a
///   read or a write waits; nothing is refused for it. Up is what leaves the host's machine, down what comes in.
/// - **The month.** Both ways together are counted, kept in `usage.json` beside the limits ([HostUsage]), and by room
///   (the hash of each room, [roomHashOf]: never a name). At the month's cap ([capped]) every bucket drops to
///   [trickle], hops are refused, and Files takes no new file; history and files already kept are still served, slowly.
/// - **The drive.** Its free space looked at every [lookEvery] ([DriveSpace]); within [lowAt] of full ([diskLow]), no
///   new file is taken and nothing more is written to the held store: the hub keeps what comes in memory alone.
/// - **What the dashboard draws.** Bytes each second for the last minute, each minute for the last hour and each 15
///   minutes for the last day ([series]), what kind they were ([kinds]), and how many hops are open and have been
///   ([hopsNow], [hopsAll]). Counts only: no address, no name.
class Traffic {
  Traffic({required HostLimits limits, this.usageFile, this.drivePath, Future<DriveSpace?> Function(String path)? spaceOf, DateTime Function()? now, this.trickle = 16 << 10})
      : _limits = limits,
        _now = now ?? DateTime.now,
        _spaceOf = spaceOf ?? DriveSpace.of {
    final t = _now();
    _up = TokenBucket(0, now: _now);
    _down = TokenBucket(0, now: _now);
    usage = _read() ?? HostUsage(month: HostUsage.monthOf(t, limits.resetDay));
    _second = t.millisecondsSinceEpoch ~/ 1000;
    _rates();
  }

  final File? usageFile;

  /// The folder whose drive is watched for room; none where null.
  final String? drivePath;
  final Future<DriveSpace?> Function(String path) _spaceOf;
  final DateTime Function() _now;

  /// What every bucket gives once the month's cap is reached: 16 KB a second, enough for a circle's history to trickle.
  final int trickle;

  /// How close to full the drive may come: 5% of it.
  static const lowAt = 0.05;

  /// How often the drive is looked at, and how often the month's count is written.
  static const lookEvery = Duration(seconds: 30), saveEvery = Duration(seconds: 10);

  HostLimits _limits;
  HostLimits get limits => _limits;
  late final TokenBucket _up, _down;
  late HostUsage usage;
  Timer? _ticker;
  bool _dirty = false, _closed = false;

  /// Changes the limits in place: the buckets take the new rates at once, and a new reset day moves the month.
  void setLimits(HostLimits limits) {
    _limits = limits;
    _rollMonth();
    _rates();
  }

  /// Starts the once-a-second count, the drive's look and the month's save.
  void start() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => tick());
    unawaited(lookAtDrive());
  }

  /// Stops, the month's count written.
  void close() {
    _closed = true;
    _ticker?.cancel();
    _ticker = null;
    save();
  }

  // --- the buckets -------------------------------------------------------------------------------------------------

  /// Whether the month's cap is reached.
  bool get capped => _limits.month > 0 && usage.total >= _limits.month;

  void _rates() {
    int rate(int chosen) => capped ? (chosen == 0 ? trickle : min(chosen, trickle)) : chosen;
    _up.rate = rate(_limits.up);
    _down.rate = rate(_limits.down);
  }

  /// [n] bytes going out: counted, and how long to wait before they go.
  Duration outWait(int n) {
    if (n <= 0) return Duration.zero;
    _count(n, true);
    return _up.reserve(n);
  }

  /// [n] bytes come in: counted, and how long to wait before reading more.
  Duration inWait(int n) {
    if (n <= 0) return Duration.zero;
    _count(n, false);
    return _down.reserve(n);
  }

  /// Waits as [outWait] says.
  Future<void> out(int n) {
    final w = outWait(n);
    return w == Duration.zero ? Future.value() : Future.delayed(w);
  }

  /// Waits as [inWait] says.
  Future<void> into(int n) {
    final w = inWait(n);
    return w == Duration.zero ? Future.value() : Future.delayed(w);
  }

  /// Bytes passing each way this second, and those before ([series]).
  int _secUp = 0, _secDown = 0;
  late int _second;
  final _secs = Queue<(int, int)>(), _mins = Queue<(int, int)>(), _quarters = Queue<(int, int)>();
  int _minUp = 0, _minDown = 0, _minSecs = 0, _qUp = 0, _qDown = 0, _qMins = 0;

  void _count(int n, bool up) {
    _rollMonth();
    final wasCapped = capped;
    if (up) {
      usage.up += n;
      _secUp += n;
    } else {
      usage.down += n;
      _secDown += n;
    }
    _dirty = true;
    if (!wasCapped && capped) _rates();
  }

  // --- by room and by kind -----------------------------------------------------------------------------------------

  /// A room's share: [up] bytes handed out from it, [down] come in to it. Counted only: what waits is the socket's.
  void room(String room, {int up = 0, int down = 0}) {
    if (up <= 0 && down <= 0) return;
    final hash = keyOf(room);
    if (!usage.byRoom.containsKey(hash) && usage.byRoom.length >= HostUsage.mostRooms) return;
    final r = usage.room(hash);
    r.up += up;
    r.down += down;
    _dirty = true;
  }

  /// What rooms keep on disk now, by room id (the hub's kept history, Files' spaces): written with the next save, by
  /// each room's hash.
  void roomsKeep(Map<String, int> byRoom) {
    for (final r in usage.byRoom.values) {
      r.disk = 0;
    }
    for (final e in byRoom.entries) {
      final hash = keyOf(e.key);
      if (!usage.byRoom.containsKey(hash) && usage.byRoom.length >= HostUsage.mostRooms) continue;
      usage.room(hash).disk += e.value;
    }
    _dirty = true;
  }

  // --- shares of the disk (docs/CIRCLE_RELAYS.md, section 9) ------------------------------------------------------

  Map<String, String> _shareOf = const {};
  Set<String> _circles = const {};

  /// Which share each room's data is kept under: [byCircle] gives, for each circle that accepted the relay (by its room
  /// hash), the hashes of its rooms (its own, its spaces', its Files spaces'). A room of none is the public's while
  /// the relay is shared with everyone, and its own otherwise. Counts already kept stay under the keys they had.
  void circles(Map<String, Set<String>> byCircle) {
    _circles = {...byCircle.keys};
    _shareOf = {for (final e in byCircle.entries) for (final r in {e.key, ...e.value}) r: e.key};
  }

  /// The key [room]'s counts are kept by: its circle's room hash, `public`, or its own room hash.
  String keyOf(String room) {
    final hash = roomHashOf(room);
    return _shareOf[hash] ?? (limits.public ? HostLimits.publicShare : hash);
  }

  /// The shares there are: each circle that accepted it, and the public's while it is shared with everyone.
  Set<String> get shareKeys => {..._circles, if (limits.public) HostLimits.publicShare};

  /// What each share may keep, in bytes.
  Map<String, int> get shares => limits.shareBytes(shareKeys);

  /// What everything keeps on disk now, and what [key]'s share keeps.
  int get keptAll => usage.byRoom.values.fold(0, (n, r) => n + r.disk);
  int keptBy(String key) => usage.byRoom[key]?.disk ?? 0;

  /// Whether [bytes] more of [room]'s may be kept: within its share, or past it while the disk given has room (a
  /// share not used lends its room to the others; the official relays move what was borrowed when its owner needs it
  /// back, [borrowed]). A room of no share keeps what the disk given has room for.
  bool mayKeep(String room, int bytes) {
    final key = keyOf(room);
    final share = shares[key];
    if (share != null && keptBy(key) + bytes <= share) return true;
    return keptAll + bytes <= limits.disk;
  }

  /// What each share keeps past its own room, borrowed from shares not used.
  Map<String, int> get borrowed {
    final all = shares;
    return {for (final e in all.entries) if (keptBy(e.key) > e.value) e.key: keptBy(e.key) - e.value};
  }

  final Map<TrafficKind, int> _kinds = {for (final k in TrafficKind.values) k: 0};

  /// [n] bytes of [kind], besides what the buckets counted. Files and hops are counted so by their own doors; history by
  /// the hub as it hands a room's kept packets to a device.
  void kind(TrafficKind kind, int n) {
    if (n > 0) _kinds[kind] = _kinds[kind]! + n;
  }

  /// This month's bytes by kind since the relay started: messages are what the rest leave of the month's count.
  Map<TrafficKind, int> get kinds {
    final rest = _kinds[TrafficKind.files]! + _kinds[TrafficKind.hops]! + _kinds[TrafficKind.history]!;
    return {..._kinds, TrafficKind.messages: max(0, usage.total - rest)};
  }

  int _hopsNow = 0, _hopsAll = 0;

  /// Hops this relay carries for other members now, and in all since it started.
  int get hopsNow => _hopsNow;
  int get hopsAll => _hopsAll;
  void hopOpened() {
    _hopsNow++;
    _hopsAll++;
  }

  void hopClosed() => _hopsNow = max(0, _hopsNow - 1);

  // --- the drive ---------------------------------------------------------------------------------------------------

  DriveSpace? _drive;
  bool _diskLow = false;

  /// The drive as last looked at; null before, or where it can't be.
  DriveSpace? get drive => _drive;

  /// Whether the drive is within [lowAt] of full: no new writes.
  bool get diskLow => _diskLow;

  /// Whether [bytes] more may be written: not while the drive is low, nor where they would bring it within [lowAt].
  bool roomFor(int bytes) {
    if (_diskLow) return false;
    final d = _drive;
    return d == null || d.free - bytes > d.total * lowAt;
  }

  Future<void> lookAtDrive() async {
    final path = drivePath;
    if (path == null) return;
    final d = await _spaceOf(path).catchError((Object _) => null);
    if (d == null || _closed) return;
    _drive = d;
    _diskLow = d.free <= d.total * lowAt;
  }

  // --- the clock ---------------------------------------------------------------------------------------------------

  /// The once-a-second count: this second's bytes into the minute's series, a minute's into the hour's, 15 minutes'
  /// into the day's; the drive looked at every [lookEvery], the month written every [saveEvery].
  void tick() {
    final s = _now().millisecondsSinceEpoch ~/ 1000;
    // A second or more gone by: each one with nothing in it is a nought.
    final gone = (s - _second).clamp(1, 60);
    for (var i = 0; i < gone; i++) {
      final (u, d) = i == gone - 1 ? (_secUp, _secDown) : (0, 0);
      _push(_secs, (u, d), 60);
      _minUp += u;
      _minDown += d;
      if (++_minSecs >= 60) {
        _push(_mins, (_minUp, _minDown), 60);
        _qUp += _minUp;
        _qDown += _minDown;
        _minUp = _minDown = _minSecs = 0;
        if (++_qMins >= 15) {
          _push(_quarters, (_qUp, _qDown), 96);
          _qUp = _qDown = _qMins = 0;
        }
      }
    }
    _secUp = _secDown = 0;
    _second = s;
    _ticks++;
    if (_ticks % lookEvery.inSeconds == 0) unawaited(lookAtDrive());
    if (_ticks % saveEvery.inSeconds == 0) save();
    _rollMonth();
  }

  int _ticks = 0;

  static void _push(Queue<(int, int)> q, (int, int) v, int most) {
    q.addLast(v);
    while (q.length > most) {
      q.removeFirst();
    }
  }

  /// Bytes each step over [span], oldest first: a second's for a minute (60), a minute's for an hour (60), 15 minutes'
  /// for a day (96). Fewer where the relay hasn't run that long.
  List<(int up, int down)> series(TrafficSpan span) => List.unmodifiable(switch (span) {
        TrafficSpan.minute => _secs,
        TrafficSpan.hour => _mins,
        TrafficSpan.day => _quarters,
      });

  /// Bytes a second each way over the last few seconds.
  (int up, int down) get rate {
    final last = _secs.toList().reversed.take(3).toList();
    if (last.isEmpty) return (0, 0);
    return (last.fold(0, (n, v) => n + v.$1) ~/ last.length, last.fold(0, (n, v) => n + v.$2) ~/ last.length);
  }

  // --- the month ---------------------------------------------------------------------------------------------------

  /// A new month by the reset day: the count starts again, written at once, the buckets back at their rates.
  void _rollMonth() {
    final m = HostUsage.monthOf(_now(), _limits.resetDay);
    if (m == usage.month) return;
    usage = HostUsage(month: m);
    for (final k in TrafficKind.values) {
      _kinds[k] = 0;
    }
    _dirty = true;
    save();
    _rates();
  }

  HostUsage? _read() {
    final f = usageFile;
    if (f == null) return null;
    try {
      if (!f.existsSync()) return null;
      return HostUsage.decode(f.readAsStringSync());
    } catch (_) {
      return null;
    }
  }

  /// Writes the month's count where something changed: to a file beside it first, then over it, so a crash never leaves
  /// half of one.
  void save() {
    final f = usageFile;
    if (f == null || !_dirty) return;
    _dirty = false;
    try {
      f.parent.createSync(recursive: true);
      final tmp = File('${f.path}.tmp');
      tmp.writeAsStringSync(jsonEncode(usage.toJson()), flush: true);
      tmp.renameSync(f.path);
    } catch (_) {}
  }
}

/// What the traffic was: messages (live, and held DMs handed over), files (Files spaces), hops, and history catch-up.
enum TrafficKind { messages, files, hops, history }

/// The spans the dashboard's chart draws.
enum TrafficSpan { minute, hour, day }

/// One direction's cap, as a token bucket: [rate] bytes a second, with a quarter-second of them (16 KB at least) to
/// spend at once. 0 is no cap. A reservation past what is there is taken anyway, and the caller waits for it.
class TokenBucket {
  TokenBucket(int rate, {DateTime Function()? now}) : _now = now ?? DateTime.now {
    _at = _now();
    this.rate = rate;
  }

  final DateTime Function() _now;
  int _rate = 0;
  double _tokens = 0;
  late DateTime _at;

  int get rate => _rate;
  set rate(int r) {
    _refill();
    _rate = max(0, r);
    _tokens = min(_tokens, burst.toDouble());
  }

  /// What may be spent at once.
  int get burst => _rate == 0 ? 0 : max(_rate ~/ 4, 16 << 10);

  void _refill() {
    final now = _now();
    final us = now.difference(_at).inMicroseconds;
    _at = now;
    if (_rate == 0 || us <= 0) return;
    _tokens = min(burst.toDouble(), _tokens + _rate * us / 1e6);
  }

  /// Takes [n] bytes: how long the caller waits before they may pass (nothing where there is no cap or room enough).
  Duration reserve(int n) {
    if (_rate == 0) return Duration.zero;
    _refill();
    _tokens -= n;
    if (_tokens >= 0) return Duration.zero;
    return Duration(microseconds: (-_tokens / _rate * 1e6).ceil());
  }
}

/// A drive: where it is mounted, its size and what is free on it, in bytes.
class DriveSpace {
  const DriveSpace({required this.mount, required this.total, required this.free});
  final String mount;
  final int total, free;

  @override
  String toString() => '$mount: $free of $total free';

  /// The drive [path] is on; null where it can't be told.
  static Future<DriveSpace?> of(String path) async {
    try {
      if (Platform.isWindows) {
        final letter = RegExp(r'^([A-Za-z]):').firstMatch(path)?.group(1);
        if (letter == null) return null;
        return (await _windows()).where((d) => d.mount.toUpperCase().startsWith(letter.toUpperCase())).firstOrNull;
      }
      var at = Directory(path);
      while (!at.existsSync() && at.parent.path != at.path) {
        at = at.parent;
      }
      final r = await Process.run('df', ['-Pk', at.path]);
      if (r.exitCode != 0) return null;
      return _df('${r.stdout}').firstOrNull;
    } catch (_) {
      return null;
    }
  }

  /// The drives a relay may keep its files on: the system's and those mounted where removable and second drives are
  /// (/Volumes, /media, /mnt, /run/media); every lettered drive on Windows.
  static Future<List<DriveSpace>> all() async {
    try {
      if (Platform.isWindows) return await _windows();
      final r = await Process.run('df', ['-Pk']);
      if (r.exitCode != 0) return const [];
      return [
        for (final d in _df('${r.stdout}'))
          if (d.mount == '/' || d.mount == '/System/Volumes/Data' || const ['/Volumes/', '/media/', '/mnt/', '/run/media/'].any(d.mount.startsWith)) d,
      ];
    } catch (_) {
      return const [];
    }
  }

  /// `df -Pk`'s lines: name, 1K blocks, used, available, capacity, mounted on (which may have spaces).
  static List<DriveSpace> _df(String out) {
    final found = <DriveSpace>[];
    for (final line in const LineSplitter().convert(out).skip(1)) {
      final m = RegExp(r'^\S.*?\s+(\d+)\s+(\d+)\s+(\d+)\s+\d+%\s+(/.*)$').firstMatch(line.trim());
      if (m == null) continue;
      found.add(DriveSpace(mount: m.group(4)!, total: int.parse(m.group(1)!) * 1024, free: int.parse(m.group(3)!) * 1024));
    }
    return found;
  }

  static Future<List<DriveSpace>> _windows() async {
    final r = await Process.run('powershell', ['-NoProfile', '-Command', r'Get-PSDrive -PSProvider FileSystem | ForEach-Object { "$($_.Root)|$($_.Used)|$($_.Free)" }']);
    if (r.exitCode != 0) return const [];
    return [
      for (final line in const LineSplitter().convert('${r.stdout}'))
        if (line.split('|') case [final root, final used, final free] when int.tryParse(free) != null && int.tryParse(used) != null)
          DriveSpace(mount: root, total: int.parse(used) + int.parse(free), free: int.parse(free)),
    ];
  }
}
