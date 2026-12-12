import 'dart:collection';
import 'dart:io';

/// Signed requests already taken, so none is taken twice, for the files store, a deal room's links and feedback
/// (audit of 2026-12-11, L27). Each was a plain map that, once full, refused every signed request from everyone until
/// it emptied: whoever could fill it (keys cost nothing) kept every honest write out. Here each entry is remembered
/// with the place it came from (`Files.addressOf`), and a full list forgets the oldest entry of the place holding the
/// most: strangers push out their own first, and one place can never hold more than [most] ~/ [shares] of it. A
/// request forgotten early could be sent again by someone who captured it, within the time its signature allows; only
/// requests from a place that is flooding are ever forgotten early.
class Replays {
  Replays({this.most = 100000, this.shares = 5, required this.keep});

  /// How many are remembered in all, and how many places it takes to fill it.
  final int most, shares;

  /// How long one is remembered: as long as its signature could still be taken (twice the allowed skew).
  final Duration keep;

  // What was signed -> when it came (ms) and where from; in the order they came, so the oldest is first.
  final LinkedHashMap<String, ({int at, String place})> _all = LinkedHashMap();
  final Map<String, ListQueue<String>> _byPlace = {};

  int get length => _all.length;

  bool has(String said) => _all.containsKey(said);

  /// Remembers [said], which came from [place] at [now] (ms).
  void add(String said, String place, int now) {
    if (_all.containsKey(said)) return;
    prune(now);
    final mine = _byPlace[place] ??= ListQueue();
    if (mine.length >= most ~/ shares) {
      _all.remove(mine.removeFirst());
    } else if (_all.length >= most) {
      var fullest = mine;
      for (final q in _byPlace.values) {
        if (q.length > fullest.length) fullest = q;
      }
      if (fullest.isNotEmpty) _all.remove(fullest.removeFirst());
    }
    _all[said] = (at: now, place: place);
    mine.add(said);
  }

  /// Forgets those older than [keep].
  void prune(int now) {
    final oldest = now - keep.inMilliseconds;
    while (_all.isNotEmpty) {
      final first = _all.keys.first, e = _all[first]!;
      if (e.at >= oldest) break;
      _all.remove(first);
      final q = _byPlace[e.place];
      if (q != null && q.isNotEmpty && q.first == first) {
        q.removeFirst();
      } else {
        q?.remove(first);
      }
      if (q != null && q.isEmpty) _byPlace.remove(e.place);
    }
  }
}

/// Signature checks that failed, by the place they came from (audit of 2026-12-11, L26): a signature costs
/// milliseconds of the relay's one thread to check and nothing to make up, and the files store, links and feedback
/// checked one for anybody, without count. An honest app's signature does not fail, so a place whose signatures keep
/// failing is refused unchecked for the rest of the minute, and everyone else notices nothing. A place that isn't
/// known (`Files.addressOf` empty, or ending `|`) shares one count, ten times as large.
class BadSignatures {
  BadSignatures({this.aMinute = 30});

  final int aMinute;
  final Map<String, int> _by = {};
  int _minute = 0;

  static bool _unknown(String place) => place.isEmpty || place.endsWith('|');

  void _turn(int now) {
    final minute = now ~/ 60000;
    if (minute != _minute) {
      _minute = minute;
      _by.clear();
    }
  }

  /// Whether a signature from [place] is still checked this minute.
  bool mayCheck(String place, int now) {
    _turn(now);
    final unknown = _unknown(place);
    return (_by[unknown ? '' : place] ?? 0) < (unknown ? aMinute * 10 : aMinute);
  }

  /// One from [place] did not check out.
  void failed(String place, int now) {
    _turn(now);
    final k = _unknown(place) ? '' : place;
    _by[k] = (_by[k] ?? 0) + 1;
  }
}

/// Keeps what is under [dir] to the user the relay runs as (mode 700 on the folder, so nothing in it can be reached by
/// another user of the machine whatever each file's own mode): the files store, links, feedback and the market were
/// written with the default mode, readable by every user of the box (audit of 2026-12-11, L23). Once, as each starts;
/// nothing on Windows, and nothing lost where it can't be done.
void ownerOnlyDir(Directory dir) {
  if (Platform.isWindows) return;
  try {
    if (!dir.existsSync()) dir.createSync(recursive: true);
    if (dir.statSync().mode & 0x1ff == 0x1c0) return;
    Process.runSync('chmod', ['700', dir.path]);
  } catch (_) {}
}
