import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../platform_info.dart';

/// Which of the two runs a relay hosted on this computer: Uplink itself (Settings › Host Relay), or Uplink Relay, the
/// relay with a window of its own (apps/relay; docs/CIRCLE_RELAYS.md, section 7).
enum RelaySide {
  app,
  window;

  /// The program's name, as the person is told which one runs it.
  String get words => this == app ? 'Uplink' : 'Uplink Relay';

  RelaySide get other => this == app ? window : app;

  static RelaySide? parse(Object? s) => switch (s) {
        'app' => app,
        'window' => window,
        _ => null,
      };
}

/// What one side hands the other as the relay moves: the relay's choices (the local network's door, its port, the
/// public relay it stays linked to, the link helpers, its name) and its pass phrase. Its key and what it keeps are in
/// the folder both use, so nothing else moves.
class Handed {
  const Handed({required this.from, required this.settings, this.pass, required this.at});

  final RelaySide from;
  final Map<String, String> settings;
  final String? pass;
  final DateTime at;
}

/// How Uplink and Uplink Relay share one relay (docs/CIRCLE_RELAYS.md, section 7): the same key and folder, so moving
/// it from one to the other changes nothing for its circles, and only one of them runs it at a time.
///
/// Four files in the relay's folder (`relay/` in the folder Uplink keeps everything in, DeskStore.defaultDir), closed
/// to every other account on the computer with it:
///
/// - `run.lock`: held, with the system's own lock, by whichever runs the relay now. The system lets it go when that
///   program ends, however it ends, so a crash never leaves it held. Taken before the hub starts, let go after it has
///   stopped and written what it keeps.
/// - `runner.json`: `{"v":1,"by":"app"|"window","pid":…,"at":…}`, who holds the lock, written by the holder; only
///   believed while the lock is held.
/// - `home.json`: `{"v":1,"home":"app"|"window","at":…}`, which of the two the person wants it run by. Uplink when
///   there is none. Only the home side starts the relay; the other, holding it, hands it over at its next look.
/// - `handover.json`: `{"v":1,"from":…,"to":…,"at":…,"settings":{…},"pass":…}`, what the side giving the relay up
///   hands the other, written after its relay has stopped and before it lets the lock go. The side it is for reads it
///   and deletes it before its relay starts. A side that isn't running the relay when it sees home has moved hands its
///   choices over too, once for each move.
///
/// A move, from either window: the person chooses where it runs (setHome). The side giving it up sees it at its next
/// look (RelayHost.lookEvery), stops its relay, writes handover.json and lets the lock go. The side taking it waits for
/// the lock ([takeWithin]), reads handover.json and starts the relay with the same key, folder and choices.
///
/// The system's lock is a process's own on the Mac and Linux (fcntl): two holders in one program would both be let in,
/// and closing either file lets go of both. So locks held in this program are also kept here ([_held]), and a lock this
/// program holds is never opened a second time.
class RelayHandover {
  RelayHandover({required this.folder, required this.side, DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// The relay's folder; null where it keeps nothing on disk (under a test, or where the app has no folder): then
  /// there is nothing to share, and this side may always run it.
  final Future<Directory?> Function() folder;
  final RelaySide side;
  final DateTime Function() _now;

  /// Locks held in this program, by the lock file's path.
  static final Map<String, RandomAccessFile> _held = {};

  static const lockName = 'run.lock', runnerName = 'runner.json', homeName = 'home.json', handedName = 'handover.json';

  Directory? _dir;

  /// The folder, asked until there is one (Uplink knows its own only once it has opened), then kept: a lock is let go
  /// in the folder it was taken in.
  Future<Directory?> _folder() async => _dir ??= await folder();

  Future<File?> _file(String name) async {
    final d = await _folder();
    return d == null ? null : File('${d.path}${PlatformInfo.pathSeparator}$name');
  }

  /// Whether this side holds the lock now.
  bool holding = false;

  /// Takes the lock where nobody holds it, without waiting: true where this side holds it now. Where there is no
  /// folder, always true.
  Future<bool> take() async {
    if (holding) return true;
    final f = await _file(lockName);
    if (f == null) return holding = true;
    await f.parent.create(recursive: true);
    if (_held.containsKey(f.absolute.path)) return false;
    RandomAccessFile? raf;
    try {
      raf = await f.open(mode: FileMode.append);
      await raf.lock(FileLock.exclusive);
    } catch (_) {
      await _close(raf);
      return false;
    }
    _held[f.absolute.path] = raf;
    holding = true;
    await _writeJson(runnerName, {'v': 1, 'by': side.name, 'pid': pid, 'at': _now().millisecondsSinceEpoch});
    return true;
  }

  /// Takes the lock, waiting up to [wait] for the side that holds it to let it go.
  Future<bool> takeWithin(Duration wait, {Duration every = const Duration(milliseconds: 250)}) async {
    final end = _now().add(wait);
    while (true) {
      if (await take()) return true;
      if (!_now().isBefore(end)) return false;
      await Future<void>.delayed(every);
    }
  }

  /// Lets the lock go, where this side holds it: runner.json first, so nobody reads it as this side's a moment after.
  Future<void> release() async {
    if (!holding) return;
    holding = false;
    final f = await _file(lockName);
    if (f == null) return;
    await _delete(runnerName);
    final raf = _held.remove(f.absolute.path);
    if (raf == null) return;
    try {
      await raf.unlock();
    } catch (_) {}
    await _close(raf);
  }

  /// Whether nobody holds the lock (this side included).
  Future<bool> free() async {
    if (holding) return false;
    final f = await _file(lockName);
    if (f == null) return true;
    if (_held.containsKey(f.absolute.path)) return false;
    if (!await f.exists()) return true;
    RandomAccessFile? raf;
    try {
      raf = await f.open(mode: FileMode.append);
      await raf.lock(FileLock.exclusive);
      await raf.unlock();
      return true;
    } catch (_) {
      return false;
    } finally {
      await _close(raf);
    }
  }

  /// Which side runs the relay now: null where nobody holds the lock. A holder that wrote no runner.json yet (it is
  /// a moment from it) is the other side.
  Future<RelaySide?> runner() async {
    if (holding) return side;
    if (await free()) return null;
    return RelaySide.parse((await _readJson(runnerName))?['by']) ?? side.other;
  }

  /// Which side the person wants the relay run by: Uplink, until they choose.
  Future<RelaySide> home() async => RelaySide.parse((await _readJson(homeName))?['home']) ?? RelaySide.app;

  /// When the person last chose where it runs: what a side that has handed its choices over remembers, so it hands
  /// them over once for each move.
  Future<int> homeAt() async => ((await _readJson(homeName))?['at'] as num?)?.toInt() ?? 0;

  Future<void> setHome(RelaySide home) => _writeJson(homeName, {'v': 1, 'home': home.name, 'at': _now().millisecondsSinceEpoch});

  /// Whether this side may start the relay now: it is home, and it holds the lock or takes it within [wait].
  Future<bool> mayRun({Duration wait = Duration.zero}) async {
    if (await home() != side) return false;
    return wait == Duration.zero ? take() : takeWithin(wait);
  }

  /// Hands [settings] and [pass] to the other side (handover.json), replacing anything handed before that it hasn't
  /// read.
  Future<void> give(Map<String, String> settings, String? pass) => _writeJson(handedName, {
        'v': 1,
        'from': side.name,
        'to': side.other.name,
        'at': _now().millisecondsSinceEpoch,
        'settings': settings,
        if (pass != null && pass.isNotEmpty) 'pass': pass,
      });

  /// What the other side handed this one, read and deleted: null where nothing waits for this side.
  Future<Handed?> receive() async {
    final j = await _readJson(handedName);
    if (j == null || RelaySide.parse(j['to']) != side) return null;
    final from = RelaySide.parse(j['from']);
    await _delete(handedName);
    if (from == null) return null;
    final s = j['settings'];
    return Handed(
      from: from,
      settings: {if (s is Map) for (final e in s.entries) if (e.key is String && e.value is String) e.key as String: e.value as String},
      pass: j['pass'] is String ? j['pass'] as String : null,
      at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num?)?.toInt() ?? 0),
    );
  }

  static Future<void> _close(RandomAccessFile? raf) async {
    try {
      await raf?.close();
    } catch (_) {}
  }

  // --- files -------------------------------------------------------------------------------------------------------

  Future<Map<String, dynamic>?> _readJson(String name) async {
    final f = await _file(name);
    if (f == null) return null;
    try {
      final j = jsonDecode(await f.readAsString());
      return j is Map<String, dynamic> && j['v'] == 1 ? j : null;
    } catch (_) {
      return null;
    }
  }

  int _writes = 0;

  /// Written whole beside it and moved into place: the other side never reads half of one.
  Future<void> _writeJson(String name, Map<String, Object?> value) async {
    final f = await _file(name);
    if (f == null) return;
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.$pid.${_writes++}.tmp');
    await tmp.writeAsString(jsonEncode(value), flush: true);
    await tmp.rename(f.path);
  }

  Future<void> _delete(String name) async {
    final f = await _file(name);
    try {
      await f?.delete();
    } catch (_) {}
  }
}
