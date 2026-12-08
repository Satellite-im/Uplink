/// A note's words compared and merged line by line: what keeps one note the same on every device of an account
/// (note_history.dart). Lines are what is compared, as a person edits a note: a line changed on the phone and another
/// on the computer are both kept; where both changed the same lines, the newer edit is.
library;

/// A note's lines: its words split at each line break, so that joining them with one gives the words back exactly.
List<String> linesOf(String text) => text.split('\n');

/// The lines of [a] and [b] that are the same and in the same order, as many as there can be: each pair is a line of
/// [a] and the line of [b] it matches, both counting from 0, in order. Myers' diff, after the lines the two start and
/// end with alike, which an edit leaves most of.
List<(int, int)> matchLines(List<String> a, List<String> b) {
  var start = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    start++;
  }
  var endA = a.length, endB = b.length;
  while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
    endA--;
    endB--;
  }
  final pairs = <(int, int)>[for (var i = 0; i < start; i++) (i, i)];
  pairs.addAll(_myers(a, b, start, endA, start, endB));
  for (var k = 0; endA + k < a.length; k++) {
    pairs.add((endA + k, endB + k));
  }
  return pairs;
}

/// Myers' O(ND) diff of `a[aFrom..aTo)` against `b[bFrom..bTo)`: the matched pairs, in order.
List<(int, int)> _myers(List<String> a, List<String> b, int aFrom, int aTo, int bFrom, int bTo) {
  final n = aTo - aFrom, m = bTo - bFrom;
  if (n == 0 || m == 0) return const [];
  final max = n + m;
  final offset = max + 1;
  var v = List<int>.filled(2 * max + 3, 0);
  final trace = <List<int>>[];
  var reached = -1;
  for (var d = 0; d <= max; d++) {
    trace.add(List<int>.of(v));
    for (var k = -d; k <= d; k += 2) {
      int x;
      if (k == -d || (k != d && v[offset + k - 1] < v[offset + k + 1])) {
        x = v[offset + k + 1];
      } else {
        x = v[offset + k - 1] + 1;
      }
      var y = x - k;
      while (x < n && y < m && a[aFrom + x] == b[bFrom + y]) {
        x++;
        y++;
      }
      v[offset + k] = x;
      if (x >= n && y >= m) {
        reached = d;
        break;
      }
    }
    if (reached >= 0) break;
  }
  // Back through the trace from the end, collecting the diagonal runs.
  final pairs = <(int, int)>[];
  var x = n, y = m;
  for (var d = reached; d > 0; d--) {
    final vd = trace[d];
    final k = x - y;
    final prevK = (k == -d || (k != d && vd[offset + k - 1] < vd[offset + k + 1])) ? k + 1 : k - 1;
    final prevX = vd[offset + prevK];
    final prevY = prevX - prevK;
    while (x > prevX && y > prevY) {
      x--;
      y--;
      pairs.add((aFrom + x, bFrom + y));
    }
    x = prevX;
    y = prevY;
  }
  while (x > 0 && y > 0) {
    x--;
    y--;
    pairs.add((aFrom + x, bFrom + y));
  }
  return pairs.reversed.toList();
}

/// What turns one text's lines into another's: each change a run of the first's lines, from [at] and [drop] long,
/// that [put] stands in place of. In order, and none overlapping.
typedef LineChange = ({int at, int drop, List<String> put});

/// The changes from [from] to [to], line by line.
List<LineChange> lineChanges(String from, String to) {
  final a = linesOf(from), b = linesOf(to);
  final pairs = matchLines(a, b);
  final changes = <LineChange>[];
  var i = 0, j = 0;
  for (final (pa, pb) in [...pairs, (a.length, b.length)]) {
    if (pa > i || pb > j) changes.add((at: i, drop: pa - i, put: b.sublist(j, pb)));
    i = pa + 1;
    j = pb + 1;
  }
  return changes;
}

/// [changes] made to [text]: the text they were worked out to. Null where they do not fit it (a run past its end).
String? applyLineChanges(String text, List<LineChange> changes) {
  final lines = linesOf(text);
  final out = <String>[];
  var i = 0;
  for (final change in changes) {
    if (change.at < i || change.drop < 0 || change.at + change.drop > lines.length) return null;
    out.addAll(lines.sublist(i, change.at));
    out.addAll(change.put);
    i = change.at + change.drop;
  }
  out.addAll(lines.sublist(i));
  return out.join('\n');
}

/// [changes] as JSON: each `[at, drop, [lines]]`.
List<Object> changesToJson(List<LineChange> changes) => [for (final c in changes) [c.at, c.drop, c.put]];

/// What [changesToJson] wrote, or null where it is not that: each change from 0 on, none taking out fewer than no
/// lines, and in order, none starting inside the one before. (Whether they fit a text is [applyLineChanges]'.)
List<LineChange>? changesFromJson(Object? json) {
  if (json is! List) return null;
  final out = <LineChange>[];
  var end = 0;
  for (final c in json) {
    if (c is! List || c.length != 3 || c[0] is! int || c[1] is! int || c[2] is! List) return null;
    final at = c[0] as int, drop = c[1] as int, put = c[2] as List;
    if (at < end || drop < 0 || put.any((line) => line is! String)) return null;
    end = at + drop;
    out.add((at: at, drop: drop, put: put.cast<String>()));
  }
  return out;
}

/// [ours] and [theirs], each [base] as one device changed it, as one text: diff3, by lines. Each side's changes from
/// the base are runs of its lines ([lineChanges]); a run changed on one side only takes that side's lines, so edits to
/// different lines both survive, next to each other too. Where the two sides' runs meet over the same lines of the base
/// (they overlap, or one puts lines strictly inside what the other replaced), they are one clash: changed alike on both,
/// those lines once; changed differently, the lines of the side that is newer ('ours' where [oursNewer], else
/// 'theirs'). Lines both sides put in at the same place, nothing of the base replaced, are both kept: the lines they
/// start and end with alike once, the newer's between them before the older's. With [keepBoth] a clash keeps both as
/// well. Which side is which changes nothing else, so two devices merging the same two texts, each with its own as
/// 'ours', get the same words.
String mergeLines(String base, String ours, String theirs, {required bool oursNewer, bool keepBoth = false}) {
  final o = linesOf(base);
  final hunks = <_Hunk>[
    for (final c in lineChanges(base, ours)) (s: c.at, e: c.at + c.drop, put: c.put, ours: true),
    for (final c in lineChanges(base, theirs)) (s: c.at, e: c.at + c.drop, put: c.put, ours: false),
  ]..sort((x, y) => x.s != y.s ? x.s.compareTo(y.s) : x.e.compareTo(y.e));
  final out = <String>[];
  var copied = 0;
  var i = 0;
  while (i < hunks.length) {
    // A clash: the runs that meet over the base's lines [from, to). One side's runs never meet each other (a line
    // both texts have stands between any two), so whatever joins a run meets the other side's.
    final from = hunks[i].s;
    var to = hunks[i].e;
    final members = [hunks[i++]];
    while (i < hunks.length) {
      final h = hunks[i];
      final joins = h.s < h.e
          ? h.s < to // overlaps what the clash replaces
          : (from < h.s && h.s < to) || (from == to && h.s == from); // put strictly inside it, or where it puts too
      if (!joins) break;
      members.add(h);
      if (h.e > to) to = h.e;
      i++;
    }
    out.addAll(o.sublist(copied, from));
    out.addAll(_resolve(o, from, to, members, oursNewer: oursNewer, keepBoth: keepBoth));
    copied = to;
  }
  out.addAll(o.sublist(copied));
  return out.join('\n');
}

/// A run of the base's lines `[s, e)` that one side ([ours] or not) put [put] in place of.
typedef _Hunk = ({int s, int e, List<String> put, bool ours});

/// What the base's lines `[from, to)` become, of the runs that meet over them.
List<String> _resolve(List<String> o, int from, int to, List<_Hunk> members, {required bool oursNewer, required bool keepBoth}) {
  List<String>? side(bool ours) {
    final runs = members.where((h) => h.ours == ours).toList();
    if (runs.isEmpty) return null;
    final lines = <String>[];
    var k = from;
    for (final h in runs) {
      lines.addAll(o.sublist(k, h.s));
      lines.addAll(h.put);
      k = h.e;
    }
    lines.addAll(o.sublist(k, to));
    return lines;
  }

  final a = side(true), b = side(false);
  if (a == null) return b!;
  if (b == null) return a;
  if (_same(a, b)) return a;
  final newer = oursNewer ? a : b, older = oursNewer ? b : a;
  // Lines put in at one place on both sides, or a clash where both are to be kept.
  if (from == to || keepBoth) return _both(newer, older);
  return newer;
}

/// [newer] and [older] both: the lines they start and end with alike once, and between them the newer's, then the
/// older's.
List<String> _both(List<String> newer, List<String> older) {
  final shortest = newer.length < older.length ? newer.length : older.length;
  var head = 0;
  while (head < shortest && newer[head] == older[head]) {
    head++;
  }
  var tail = 0;
  while (tail < shortest - head && newer[newer.length - 1 - tail] == older[older.length - 1 - tail]) {
    tail++;
  }
  return [
    ...newer.sublist(0, newer.length - tail),
    ...older.sublist(head, older.length - tail),
    ...newer.sublist(newer.length - tail),
  ];
}

bool _same(List<String> x, List<String> y) {
  if (x.length != y.length) return false;
  for (var i = 0; i < x.length; i++) {
    if (x[i] != y[i]) return false;
  }
  return true;
}
