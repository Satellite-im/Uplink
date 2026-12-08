/// One note kept the same on every device of an account, merged line by line (Matt, 2026-12-08: "Merge by line": "edits
/// to different lines made on two devices offline both survive, same-line clashes keep the newer one").
///
/// Each device keeps the note's versions: each is named, says the versions it came from (one, or two for a merge),
/// how far down the line it is ([NoteVersion.depth]) and when it was made. A device that saves sends the new version
/// as the lines it changed from the one before ([NoteMessage.version]); one that hears of it applies the changes. Where
/// the two had gone their own ways (each saved something the other had not heard of), the one that hears merges them
/// ([mergeLines]) from the newest version both had, and makes the merge a version of its own. Its name is made of the
/// two it merges, so two devices that merge the same two at once make the same version, with the same words, and agree
/// without another word between them.
///
/// A device that hears a version made from one it does not have (it was away while more were made than were kept for
/// it, or it is new) asks for the note whole ([NoteMessage.ask]); the answer ([NoteMessage.whole]) is the note's
/// words and the names of the versions behind them, which is what a merge needs to find where the two parted. So does
/// one that hears a version made from another it does not know at all (a merge with a parent never heard of here): what
/// the version holds is not known here until the whole says.
///
/// Where the two parted at a version this device knows only by name (its words were let go, [NoteHistory.wordsKept]),
/// it does not merge: without the words both changed it cannot tell a line one took out from a line the other wrote.
/// It sends its note whole to the other side, asking it to merge ([NoteWholeMessage.youMerge]), and takes that merge
/// when it comes (it holds this device's version). The other merges even if it has not those words either, keeping
/// every line of both, so the two never hand it back and forth.
///
/// Nothing here sends, keeps or reads a clock: whoever holds a [NoteHistory] does (the app's note, lib/notes).
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'line_merge.dart';

/// One version of the note.
class NoteVersion {
  NoteVersion({required this.id, required this.parents, required this.depth, required this.at, this.text});

  final String id;

  /// What it was made from: none for the first, one for a save, two for a merge.
  final List<String> parents;

  /// One more than the deepest of its parents; 0 for a first version.
  final int depth;

  /// When it was made, in milliseconds since the epoch: a later save's lines win a clash.
  final int at;

  /// Its words, where they are kept: only for the newest few ([NoteHistory.wordsKept]).
  String? text;

  Map<String, Object?> toJson() => {'i': id, 'p': parents, 'g': depth, 'at': at, if (text != null) 't': text};

  static NoteVersion? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['i'], parents = json['p'], depth = json['g'], at = json['at'], text = json['t'];
    if (id is! String || parents is! List || parents.any((p) => p is! String) || depth is! int || at is! int) return null;
    if (depth < 0 || parents.contains(id)) return null;
    if (text != null && text is! String) return null;
    return NoteVersion(id: id, parents: parents.cast<String>(), depth: depth, at: at, text: text as String?);
  }
}

/// What goes between devices about the note.
sealed class NoteMessage {
  const NoteMessage();

  Map<String, Object?> toJson();

  /// What [toJson] wrote, or null for anything else.
  static NoteMessage? fromJson(Object? json) {
    if (json is! Map) return null;
    switch (json['k']) {
      case 'v':
        final version = NoteVersion.fromJson(json);
        final changes = changesFromJson(json['d']);
        if (version == null || changes == null || version.parents.isEmpty && version.text == null) return null;
        if (version.parents.isNotEmpty) version.text = null;
        return NoteVersionMessage(version, changes);
      case 'w':
        final version = NoteVersion.fromJson(json);
        final behind = json['h'];
        if (version == null || version.text == null || behind is! List) return null;
        final known = <NoteVersion>[];
        for (final entry in behind) {
          final v = NoteVersion.fromJson(entry);
          if (v != null) known.add(v);
        }
        return NoteWholeMessage(version, known, youMerge: json['n'] == true);
      case 'q':
        final head = json['h'];
        return NoteAskMessage(head is String ? head : null);
    }
    return null;
  }
}

/// A version, as the lines it changed from its first parent (none for a first version, which carries its words).
class NoteVersionMessage extends NoteMessage {
  const NoteVersionMessage(this.version, this.changes);
  final NoteVersion version;
  final List<LineChange> changes;

  @override
  Map<String, Object?> toJson() => {
    'k': 'v',
    'i': version.id,
    'p': version.parents,
    'g': version.depth,
    'at': version.at,
    'd': changesToJson(changes),
    // A first version has nothing to be changes from: its words whole.
    if (version.parents.isEmpty) 't': version.text,
  };
}

/// The note whole, as one device has it, with the versions behind it (their names and parents, no words).
///
/// [youMerge] (`'n': true`): sent by a device that could not merge with the one it is sent to, as it no longer has the
/// words of the version where the two parted; the one that hears it merges, with what it has, and tells its merge.
/// Absent, as from a device from before there was such a thing, a whole is only the note as the other has it.
class NoteWholeMessage extends NoteMessage {
  const NoteWholeMessage(this.version, this.behind, {this.youMerge = false});
  final NoteVersion version;
  final List<NoteVersion> behind;
  final bool youMerge;

  @override
  Map<String, Object?> toJson() => {
    'k': 'w',
    ...version.toJson(),
    'h': [for (final v in behind) (NoteVersion(id: v.id, parents: v.parents, depth: v.depth, at: v.at)).toJson()],
    if (youMerge) 'n': true,
  };
}

/// Asked for the note whole: by a device that cannot apply a version it heard, or that has just come and wants what
/// it missed. [head] is the version it has, which a device that has nothing newer need not answer.
class NoteAskMessage extends NoteMessage {
  const NoteAskMessage(this.head);
  final String? head;

  @override
  Map<String, Object?> toJson() => {'k': 'q', if (head != null) 'h': head};
}

/// What came of hearing a message: the note's words where they changed, a message for the other devices, and whether
/// the note should be asked for whole. What is sent is [tell], a version made here (a merge) for every device of the
/// account, those away too (kept for them, as a save is), or [answer], for the devices there now alone: the note
/// whole for one that asked, or this device's version for one that sent one this holds already. An answer is never
/// kept: a device that comes later asks as it comes, and one kept each time an old version was heard again would
/// fill what the account's devices keep for each other. The note whole for the other to merge
/// ([NoteWholeMessage.youMerge]) is an answer too: it is for the device that sent what could not be merged, which is
/// there now, and one away when it goes out asks as it comes back and is handed the merge again.
class NoteHeard {
  const NoteHeard({this.text, this.tell, this.answer, this.ask = false});
  final String? text;
  final NoteMessage? tell;
  final NoteMessage? answer;
  final bool ask;

  /// What is to be sent, whichever it is.
  NoteMessage? get send => tell ?? answer;

  static const nothing = NoteHeard();
}

/// The note's versions on this device, and which is its words now.
class NoteHistory {
  NoteHistory._(this._versions, this._head);

  /// A note with nothing in it yet, and no versions.
  factory NoteHistory.empty() => NoteHistory._(<String, NoteVersion>{}, null);

  /// The versions kept: how many keep their words (enough to merge from after a few saves on each side apart), and
  /// how many are known by name (enough to find where two parted after a long time apart).
  static const wordsKept = 24;
  static const namesKept = 600;

  final Map<String, NoteVersion> _versions;
  String? _head;

  /// The version the note is now; null before anything is written.
  NoteVersion? get head => _head == null ? null : _versions[_head];

  /// The note's words now.
  String get text => head?.text ?? '';

  /// A note that was written as messages before (Notes to self), folded into a first version: only where there is
  /// nothing yet, on this device or heard from another. Null where there is something.
  NoteVersionMessage? start(String text, {required int at, required String id}) {
    if (_head != null || text.isEmpty) return null;
    final version = NoteVersion(id: id, parents: const [], depth: 0, at: at, text: text);
    _put(version);
    _head = version.id;
    _trim();
    return NoteVersionMessage(version, const []);
  }

  /// [text] saved here: a new version from the one before, and the message that tells the other devices; null where
  /// the words are what they were. [id] is new, and never starts with `+`, which is a merge's ([isMerge]).
  NoteVersionMessage? save(String text, {required int at, required String id}) {
    final was = head;
    if (was != null && was.text == text) return null;
    if (was == null && text.isEmpty) return null;
    final version = NoteVersion(id: id, parents: was == null ? const [] : [was.id], depth: was == null ? 0 : was.depth + 1, at: at, text: text);
    _put(version);
    _head = version.id;
    _trim();
    return NoteVersionMessage(version, was == null ? const [] : lineChanges(was.text ?? '', text));
  }

  /// What another device said. Never throws: what does not fit what is here (changes past a text's end, say) is asked
  /// for whole, and what cannot be read at all is nothing.
  NoteHeard hear(NoteMessage message) {
    NoteHeard heard;
    try {
      heard = switch (message) {
        NoteVersionMessage() => _heardVersion(message),
        NoteWholeMessage() => _heardWhole(message),
        NoteAskMessage(:final head) => _asked(head),
      };
    } on Error {
      // A message made by hand rather than read (fromJson checks what it reads): nothing.
      heard = NoteHeard.nothing;
    }
    _trim();
    return heard;
  }

  NoteHeard _heardVersion(NoteVersionMessage message) {
    final v = message.version;
    // Made from a version not known here even by name (a merge of one never heard of): what it holds is not known, so
    // whether it holds what the note here does cannot be told. Kept as far as it is known, and the note asked for
    // whole, whose names behind it say.
    final unknownParent = v.parents.any((p) => !_versions.containsKey(p));
    // Heard before: settled against the note as it is now, which may have moved past it, or away from it.
    final had = _versions[v.id];
    if (had?.text != null) return unknownParent ? const NoteHeard(ask: true) : _arrived(had!);
    String? words;
    if (v.parents.isEmpty) {
      words = v.text;
    } else {
      final from = _versions[v.parents.first]?.text;
      if (from != null) words = applyLineChanges(from, message.changes);
    }
    // Made from a version this device does not have the words of: the note is asked for whole.
    if (words == null) {
      _known(v);
      return const NoteHeard(ask: true);
    }
    final version = NoteVersion(id: v.id, parents: v.parents, depth: v.depth, at: v.at, text: words);
    if (unknownParent) {
      _put(version);
      return const NoteHeard(ask: true);
    }
    return _arrived(version);
  }

  NoteHeard _heardWhole(NoteWholeMessage message) {
    for (final v in message.behind) {
      _known(v);
    }
    final had = _versions[message.version.id];
    if (had?.text != null) return _arrived(had!, theyCannotMerge: message.youMerge);
    final v = message.version;
    return _arrived(NoteVersion(id: v.id, parents: v.parents, depth: v.depth, at: v.at, text: v.text), theyCannotMerge: message.youMerge);
  }

  /// Asked for the note whole: answered where there is a note and the one asking does not have this version.
  NoteHeard _asked(String? theirs) {
    final mine = head;
    if (mine == null || theirs == mine.id) return NoteHeard.nothing;
    return NoteHeard(answer: whole());
  }

  /// The note whole, with the names of the versions behind it; [youMerge] asks the device it goes to to merge it.
  NoteWholeMessage? whole({bool youMerge = false}) {
    final mine = head;
    if (mine == null) return null;
    final behind = _ancestors(mine.id).where((id) => id != mine.id).map((id) => _versions[id]).whereType<NoteVersion>().toList()
      ..sort((x, y) => y.depth.compareTo(x.depth));
    return NoteWholeMessage(mine, behind.take(namesKept).toList(), youMerge: youMerge);
  }

  /// A version with its words, heard: the note's head where it is newer down the same line, merged with the head where
  /// the two went their own ways, and nothing where the head already holds it. [theyCannotMerge]: it came from a
  /// device that could not merge it with this one ([NoteWholeMessage.youMerge]), so it is merged here whatever is
  /// missing.
  NoteHeard _arrived(NoteVersion v, {bool theyCannotMerge = false}) {
    _put(v);
    final mine = head;
    if (mine?.id == v.id) return NoteHeard.nothing;
    if (mine == null) {
      _head = v.id;
      return NoteHeard(text: v.text);
    }
    final behindTheirs = _ancestors(v.id);
    if (behindTheirs.contains(mine.id)) {
      _head = v.id;
      return NoteHeard(text: v.text);
    }
    // A version this note was made from: whoever sent it may be behind (a device whose saves went nowhere while it
    // was away has only now asked), and is answered with the note as it is here. (Heard again from a device that has
    // moved on, the answer is nothing to it; the app sends one answer for a version only so often.)
    if (_ancestors(mine.id).contains(v.id)) return NoteHeard(answer: whole());
    // Merges made in another order on another device hold the same saves under other names. Where one side holds
    // every save the other does, it is that side's: and of two that hold the same saves the greater name is kept, so
    // that every device settles on one version without telling the others anything more.
    final hers = _saves(v.id), ours = _saves(mine.id);
    if (ours.containsAll(hers)) {
      if (hers.length == ours.length && v.id.compareTo(mine.id) > 0) {
        _head = v.id;
        return NoteHeard(text: v.text);
      }
      // The device that sent it has its own line to this note: it is told this one, which holds what it has.
      return NoteHeard(answer: _asMessage(mine));
    }
    if (hers.containsAll(ours)) {
      _head = v.id;
      return NoteHeard(text: v.text);
    }
    // Each has what the other does not: merged from the newest version both have. Where none both have keeps its
    // words (two notes begun apart, or parted longer ago than either keeps), nothing says what either took out: the
    // lines both have stand for the base, so every line either wrote is kept, in its place, and where both wrote at
    // the same place, the newer's lines come first and the older's after them.
    final mineNewer = _newer(mine, v);
    final shared = _newestShared(mine.id, v.id)?.text;
    // The two parted at a version known here, its words not: merged where they are, by the other device, whose merge
    // holds this one's version and is taken when it comes.
    if (shared == null && !theyCannotMerge && _ancestors(mine.id).intersection(_ancestors(v.id)).isNotEmpty) {
      return NoteHeard(answer: whole(youMerge: true));
    }
    final merged = mergeLines(shared ?? sharedLines(mine.text!, v.text!), mine.text!, v.text!, oursNewer: mineNewer, keepBoth: shared == null);
    final parents = [mine.id, v.id]..sort();
    final merge = NoteVersion(
      id: mergeId(parents, merged),
      parents: parents,
      depth: (mine.depth > v.depth ? mine.depth : v.depth) + 1,
      at: mine.at > v.at ? mine.at : v.at,
      text: merged,
    );
    final had = _versions[merge.id];
    _put(merge);
    _head = merge.id;
    return NoteHeard(text: merged, tell: had?.text != null ? null : _asMessage(merge));
  }

  /// [v] as it is sent: the lines changed from its first parent, or its words where that parent's are not kept here.
  NoteMessage _asMessage(NoteVersion v) {
    final from = v.parents.isEmpty ? null : _versions[v.parents.first]?.text;
    if (v.parents.isNotEmpty && from == null) return whole()!;
    return NoteVersionMessage(v, from == null ? const [] : lineChanges(from, v.text!));
  }

  /// The lines [x] and [y] have alike, in order: what two texts with no version in common are merged from.
  static String sharedLines(String x, String y) {
    final lines = linesOf(x);
    return [for (final (i, _) in matchLines(lines, linesOf(y))) lines[i]].join('\n');
  }

  /// The name of the merge of [parents] into [text]: the same on every device that makes the same merge. Two devices
  /// that merged the same two from different versions they had in common (one had kept a nearer one's words) have
  /// different words, so different names, and settle on one as any two versions holding the same saves do.
  static String mergeId(List<String> parents, String text) => '+${sha256.convert(utf8.encode('${parents.join('+')}\u0000$text')).toString().substring(0, 24)}';

  /// Whether [x] is the newer of two versions: later, or of two made in the same millisecond the greater name.
  static bool _newer(NoteVersion x, NoteVersion y) => x.at != y.at ? x.at > y.at : x.id.compareTo(y.id) > 0;

  /// The saves (versions that are not merges) [id] holds: itself and every one it came from. A merge is told by its
  /// name ([mergeId]), so one known only as another's parent is not taken for a save.
  Set<String> _saves(String id) => {for (final at in _ancestors(id)) if (!isMerge(at)) at};

  /// Whether [id] names a merge: a save's name never starts as a merge's does.
  static bool isMerge(String id) => id.startsWith('+');

  /// Every version [id] came from, itself among them, as far as they are known.
  Set<String> _ancestors(String id) {
    final seen = <String>{};
    final stack = <String>[id];
    while (stack.isNotEmpty) {
      final at = stack.removeLast();
      if (!seen.add(at)) continue;
      final v = _versions[at];
      if (v != null) stack.addAll(v.parents);
    }
    return seen;
  }

  /// The deepest version both came from whose words are kept, or null.
  NoteVersion? _newestShared(String x, String y) {
    final both = _ancestors(x).intersection(_ancestors(y));
    NoteVersion? best;
    for (final id in both) {
      final v = _versions[id];
      if (v?.text == null) continue;
      if (best == null || v!.depth > best.depth || v.depth == best.depth && v.id.compareTo(best.id) > 0) best = v;
    }
    return best;
  }

  /// A version known by name, its words not (yet) here.
  void _known(NoteVersion v) {
    if (_versions.containsKey(v.id)) return;
    _versions[v.id] = NoteVersion(id: v.id, parents: v.parents, depth: v.depth, at: v.at);
  }

  void _put(NoteVersion v) {
    final had = _versions[v.id];
    if (had != null && had.text != null) return;
    _versions[v.id] = v;
  }

  /// Only the newest [wordsKept] keep their words, the head always; only the newest [namesKept] are kept at all.
  void _trim() {
    if (_versions.length <= wordsKept) return;
    final byDepth = _versions.values.toList()..sort((x, y) => y.depth != x.depth ? y.depth.compareTo(x.depth) : y.id.compareTo(x.id));
    var worded = 0;
    for (var i = 0; i < byDepth.length; i++) {
      final v = byDepth[i];
      if (i >= namesKept && v.id != _head) {
        _versions.remove(v.id);
        continue;
      }
      if (v.text == null) continue;
      if (v.id == _head) continue;
      worded++;
      if (worded > wordsKept) v.text = null;
    }
  }

  Map<String, Object?> toJson() => {'head': _head, 'versions': [for (final v in _versions.values) v.toJson()]};

  /// What [toJson] wrote; an empty note where it cannot be read.
  factory NoteHistory.fromJson(Object? json) {
    if (json is! Map) return NoteHistory.empty();
    final versions = <String, NoteVersion>{};
    final list = json['versions'];
    if (list is List) {
      for (final entry in list) {
        final v = NoteVersion.fromJson(entry);
        if (v != null) versions[v.id] = v;
      }
    }
    final head = json['head'];
    return NoteHistory._(versions, head is String && versions[head]?.text != null ? head : null);
  }
}
