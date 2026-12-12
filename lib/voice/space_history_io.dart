import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show AppLifecycleListener;

import '../net/kept_files.dart' show keptDir;

/// Where there are files (space_history.dart): a file for each space, `<room>.json`, in the folder [ready] finds. Read
/// when a space is first asked for, as its messages were from the choices; written a moment after it changes (the
/// newest only, where it changes again meanwhile), whole, to a file beside it and then moved over it, so a write cut
/// short leaves the one before.
class SpaceHistory {
  SpaceHistory._();
  static final instance = SpaceHistory._();

  Directory? _dir;
  bool _ready = false;
  // ignore: unused_field
  AppLifecycleListener? _life;

  /// Whether a space's messages go to files here: once [ready] has found the folder.
  bool get on => _dir != null;

  /// Finds the folder, once, before any space is read: started with the app (lib/main.dart, lib/desktop/main.dart,
  /// lib/bubble.dart). Where none can be named, the choices go on holding them.
  Future<void> ready() async {
    if (_ready) return;
    _ready = true;
    try {
      final d = await keptDir('spaces');
      if (d == null) return;
      d.createSync(recursive: true);
      _dir = d;
      // Put away or closed: what waits is written now, not a moment later that may not come.
      _life = AppLifecycleListener(onHide: () => unawaited(flush()), onPause: () => unawaited(flush()), onDetach: () => unawaited(flush()));
    } catch (_) {
      _dir = null;
    }
  }

  /// A test's folder, or none.
  @visibleForTesting
  set dirForTest(Directory? d) {
    _dir = d;
    _ready = true;
    _waiting.clear();
    _unmade.clear();
    _going.clear();
  }

  static final _name = RegExp(r'^[0-9a-f]{1,128}$');

  File? _file(String room) {
    final d = _dir;
    if (d == null || !_name.hasMatch(room)) return null;
    return File('${d.path}/$room.json');
  }

  /// What is waiting to be written, by space: the newest of it.
  final Map<String, String> _waiting = {};

  /// What is being written now, by space: read from here until it is on the disk.
  final Map<String, String> _going = {};
  Timer? _timer;
  Future<void> _writing = Future.value();

  /// How long after a change it is written: one write for a burst of messages.
  static const settle = Duration(milliseconds: 600);

  /// What is waiting to be written and not yet made into JSON, by space ([writeLater]): made when it is written or
  /// read, once, however many messages came meanwhile.
  final Map<String, String Function()> _unmade = {};

  /// Makes [room]'s waiting JSON, where it is still to be made.
  void _make(String room) {
    final make = _unmade.remove(room);
    if (make == null) return;
    try {
      _waiting[room] = make();
    } catch (_) {
      // What could not be made is not written: what was kept before stays.
    }
  }

  /// [room]'s messages as kept, or null where none are in a file yet. What waits to be written is the newest.
  String? read(String room) {
    _make(room);
    final w = _waiting[room] ?? _going[room];
    if (w != null) return w;
    final f = _file(room);
    if (f == null) return null;
    try {
      return f.existsSync() ? f.readAsStringSync() : null;
    } catch (_) {
      return null;
    }
  }

  /// Keeps [json] as [room]'s messages, a moment from now.
  void write(String room, String json) {
    if (_file(room) == null) return;
    _unmade.remove(room);
    _waiting[room] = json;
    _soon();
  }

  /// Keeps what [make] gives as [room]'s messages, a moment from now, and makes it only then: a space's whole
  /// history was turned into JSON again at every message that came, to be thrown away at the next
  /// (docs/performance-audit-2.md, finding 2).
  void writeLater(String room, String Function() make) {
    if (_file(room) == null) return;
    _waiting.remove(room);
    _unmade[room] = make;
    _soon();
  }

  void _soon() {
    _timer ??= Timer(settle, () {
      _timer = null;
      unawaited(flush());
    });
  }

  /// Writes what waits now, and finishes when it is written.
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    for (final room in _unmade.keys.toList()) {
      _make(room);
    }
    final now = Map.of(_waiting);
    _waiting.clear();
    _going.addAll(now);
    return _writing = _writing.then((_) async {
      for (final e in now.entries) {
        final f = _file(e.key);
        if (f != null) {
          try {
            final tmp = File('${f.path}.new');
            await tmp.writeAsString(e.value, flush: true);
            await tmp.rename(f.path);
          } catch (_) {
            // The disk full or gone: what was there before stays, and the relay still keeps the month.
          }
        }
        if (identical(_going[e.key], e.value)) _going.remove(e.key);
      }
    });
  }
}
