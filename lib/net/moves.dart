import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'move_statement.dart';

/// What taking a move statement did ([Moves.take]).
enum MoveTake {
  /// The first valid move heard for its old identity: from now on the old id is the new one here.
  first,

  /// The same old id to the same new id, heard again (the same statement, or another one the person made again).
  repeat,

  /// A valid move for an old id already moved here to a different new id: the old id is contested, and neither new id
  /// is taken as the old one's until this device's person picks one.
  contested,

  /// Not a move, or one that can't be taken: not valid, or naming as new an identity that has itself moved here.
  refused,
}

/// The moves this device has heard (docs/COMPROMISE_RECOVERY.md, section 2, the rules every reader applies; stage 1,
/// the read side, which every build has before anyone can move):
///
/// - **first seen wins**: the first valid move for an old id is kept, by old id, for good;
/// - a later one to the same new id is a repeat, one to another new id makes the old id **contested**: the first is
///   kept, but nothing is taken from either new id as the old one's until the person picks one ([choose]);
/// - **a move is final**: an old id that moved is never anyone again, whatever it signs afterwards, and no move may name
///   it as new;
/// - a new id can move later itself; [current] follows the chain, at most [maxHops] moves.
///
/// What follows (friends folded, circles' bans, this device's own identity moved) is for those who listen.
class Moves extends ChangeNotifier {
  Moves({this.keep, DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// The one the app uses; a test makes its own.
  static Moves instance = Moves();

  /// Where what was heard is written, as [toJson]; null keeps it in memory only (a test).
  void Function(String json)? keep;

  final DateTime Function() _now;

  /// The most moves [current] follows from one id: more is a loop someone made on purpose, or an absurd history.
  static const maxHops = 8;

  // Old id to the first move taken for it, and when this device heard it.
  final Map<String, MoveStatement> _first = {};
  final Map<String, int> _heard = {};
  // Old id to the other new ids claimed for it after the first, each by its statement.
  final Map<String, List<MoveStatement>> _others = {};
  // Old id to when the last other claim for it was heard, in ms.
  final Map<String, int> _contestedAt = {};
  // Old id, once contested, to the new id this device's person picked.
  final Map<String, String> _chosen = {};

  /// Takes [json], a move statement heard from anywhere (the relay, a friend's `moved` envelope, a circle room, a home
  /// record). [forOld] holds it to one old identity, where whoever passed it on said whose it is.
  MoveTake take(Object? json, {String? forOld}) {
    final m = json is MoveStatement ? json : MoveStatement.check(json, now: _now(), forOld: forOld);
    if (m == null || (forOld != null && m.o != forOld)) return MoveTake.refused;
    if (_first.containsKey(m.n)) return MoveTake.refused;
    final had = _first[m.o];
    if (had == null) {
      _first[m.o] = m;
      _heard[m.o] = _now().millisecondsSinceEpoch;
      _changed();
      return MoveTake.first;
    }
    if (had.n == m.n) return MoveTake.repeat;
    final others = _others.putIfAbsent(m.o, () => []);
    if (others.any((x) => x.n == m.n)) return MoveTake.contested;
    others.add(m);
    _contestedAt[m.o] = _now().millisecondsSinceEpoch;
    _changed();
    return MoveTake.contested;
  }

  /// The first move taken for [old], or null where it hasn't moved here.
  MoveStatement? of(String old) => _first[old];

  /// When this device took [old]'s first move, or null.
  DateTime? heardAt(String old) {
    final at = _heard[old];
    return at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
  }

  /// Whether [id] has moved here: it is no one now, whatever it signs.
  bool retired(String id) => _first.containsKey(id);

  /// When another new id was last claimed for [old], or null where none was.
  DateTime? contestedAt(String old) {
    final at = _contestedAt[old];
    return at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
  }

  /// Whether [old] has two or more new ids claimed and its person hasn't picked one.
  bool contested(String old) => (_others[old]?.isNotEmpty ?? false) && !_chosen.containsKey(old);

  /// Every move claimed for [old]: the first, then the others in the order heard.
  List<MoveStatement> claims(String old) => [if (_first[old] != null) _first[old]!, ...?_others[old]];

  /// The new id [old] went to, one move on: the first's, or the one picked once contested; null where it hasn't moved,
  /// or is contested and unpicked.
  String? next(String old) {
    if (!_first.containsKey(old)) return null;
    if (contested(old)) return null;
    return _chosen[old] ?? _first[old]!.n;
  }

  /// The move that took [old] one step on ([next]'s), or null.
  MoveStatement? nextMove(String old) {
    final n = next(old);
    if (n == null) return null;
    return claims(old).where((m) => m.n == n).firstOrNull;
  }

  /// Who [id] is now: itself where it hasn't moved, else the end of its chain of moves. Null where the chain stops at a
  /// contested id (nobody may be taken as it until its person picks), loops, or runs past [maxHops].
  String? current(String id) {
    var at = id;
    final seen = <String>{id};
    for (var hop = 0; hop <= maxHops; hop++) {
      if (!_first.containsKey(at)) return at;
      final n = next(at);
      if (n == null || !seen.add(n)) return null;
      at = n;
    }
    return null;
  }

  /// The key [current] ends at, where [id] has moved and the chain ends cleanly; null otherwise.
  String? currentKey(String id) {
    var at = id;
    MoveStatement? last;
    for (var hop = 0; hop <= maxHops; hop++) {
      final m = nextMove(at);
      if (m == null) break;
      last = m;
      at = m.n;
    }
    return last == null || current(id) != at ? null : last.newKeyHex;
  }

  /// Every old id whose chain ends at [id] (itself not included): the ids folded into it.
  List<String> foldedInto(String id) => [for (final old in _first.keys) if (old != id && current(old) == id) old];

  /// Records that this device's person, having compared a safety number, says [newId] is the one [old] really moved to.
  /// The other claimant is for the friends layer to block.
  void choose(String old, String newId) {
    if (!claims(old).any((m) => m.n == newId)) throw ArgumentError('no move from $old to $newId was heard');
    _chosen[old] = newId;
    _changed();
  }

  /// The id [old]'s person picked, or null.
  String? chosen(String old) => _chosen[old];

  void _changed() {
    keep?.call(jsonEncode(toJson()));
    notifyListeners();
  }

  Map<String, Object> toJson() => {
        'first': [for (final e in _first.entries) {'m': e.value.toJson(), 'at': _heard[e.key] ?? 0}],
        'others': [for (final l in _others.values) for (final m in l) {'m': m.toJson(), 'at': _contestedAt[m.o] ?? 0}],
        'chosen': Map<String, String>.of(_chosen),
      };

  /// Puts back what [toJson] wrote, checking every statement again. What doesn't parse is dropped.
  void restore(String json) {
    _first.clear();
    _heard.clear();
    _others.clear();
    _contestedAt.clear();
    _chosen.clear();
    Object? j;
    try {
      j = jsonDecode(json);
    } catch (_) {
      return;
    }
    if (j is! Map) return;
    // Kept statements are checked with no clock limit: one made ahead of a clock then is fine now.
    final far = DateTime.utc(9999);
    for (final e in (j['first'] as List? ?? const [])) {
      if (e is! Map) continue;
      final m = MoveStatement.check(e['m'], now: far);
      if (m == null || _first.containsKey(m.o)) continue;
      _first[m.o] = m;
      _heard[m.o] = e['at'] is int ? e['at'] as int : 0;
    }
    for (final e in (j['others'] as List? ?? const [])) {
      if (e is! Map) continue;
      final m = MoveStatement.check(e['m'], now: far);
      if (m == null || _first[m.o] == null || _first[m.o]!.n == m.n) continue;
      final l = _others.putIfAbsent(m.o, () => []);
      if (!l.any((x) => x.n == m.n)) l.add(m);
      if (e['at'] is int) _contestedAt[m.o] = e['at'] as int;
    }
    final chosen = j['chosen'];
    if (chosen is Map) {
      for (final e in chosen.entries) {
        if (e.key is String && e.value is String && claims(e.key as String).any((m) => m.n == e.value)) _chosen[e.key as String] = e.value as String;
      }
    }
    notifyListeners();
  }

  /// Forgets everything, for a test or an account signed out.
  void clear() {
    _first.clear();
    _heard.clear();
    _others.clear();
    _contestedAt.clear();
    _chosen.clear();
    notifyListeners();
  }
}
