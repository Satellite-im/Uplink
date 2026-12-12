/// Uplink's automod (`js/src/automod.ts`, `automod/README.md`): whether a message is fine, held for review, or
/// blocked, and whether a name is one to show, worked out the same way on every device and in every Uplink library
/// from the lexicon in `automod/lexicon.json`. It is no language model: it reads words, after undoing the usual ways of
/// hiding them (look-alike letters, accents, digits for letters, letters spaced out, letters repeated), and weighs what
/// it finds. Swearing on its own is let through; slurs and hate are blocked; threats, targeted abuse and scams are
/// held for a moderator, who may then let them through.
///
/// Plain Dart with nothing but `dart:convert` and the lexicon's copy (`automod_lexicon.dart`), so the app and the relay
/// can carry these two files as they are. Text is read a code point at a time (`runes`), as the JavaScript reads it.
library;

import 'dart:convert';

import 'automod_lexicon.dart';

/// How hard the automod looks: off, only the worst blocked, the default, or more held and blocked. On the wire: its
/// name.
enum AutomodLevel { off, relaxed, standard, strict }

/// What becomes of a message: shown, held for a moderator, or not shown at all.
enum AutomodAction { allow, hold, block }

/// What a local model reviewing held messages may do: nothing, say what it thinks, or let through and take away.
enum AutomodAi { off, suggest, act }

/// A space's own lists hold this many words each, of up to this many characters (code points).
const automodWordsMost = 200, automodWordLength = 64;

/// The kinds an owner may set one by one ([AutomodRules.kinds]), in their order on the wire; a space's own words are
/// set by its own lists.
const automodKinds = ['slur', 'hate', 'threat', 'selfharm', 'harassment', 'sexual', 'profanity', 'spam'];

/// A space's automod as its owner or an admin set it.
class AutomodRules {
  /// On unless an owner says otherwise: the standard level, names looked at, a local model only suggesting.
  const AutomodRules({
    this.level = AutomodLevel.standard,
    this.block = const [],
    this.hold = const [],
    this.names = true,
    this.ai = AutomodAi.suggest,
    this.kinds = const {},
  });

  static const defaults = AutomodRules();

  final AutomodLevel level;

  /// Words or phrases of the space's own that are blocked, and that are held.
  final List<String> block;
  final List<String> hold;

  /// Whether names are looked at too: one that isn't fit is shown as "Member" and a few letters of the id.
  final bool names;
  final AutomodAi ai;

  /// What becomes of each kind of message ([automodKinds]), where the owner chose otherwise than the level does.
  final Map<String, AutomodAction> kinds;

  /// On the wire: `{l, b, h, n, ai}`, in that order, then `cat` (each kind set, in [automodKinds]' order) where any is.
  Map<String, Object> toJson() => {
        'l': level.name,
        'b': [...block],
        'h': [...hold],
        'n': names,
        'ai': ai.name,
        if (automodKinds.any(kinds.containsKey)) 'cat': {for (final k in automodKinds) if (kinds[k] != null) k: kinds[k]!.name},
      };

  /// Rules from the wire; what is missing or not understood is the default's. Words are trimmed, cut to
  /// [automodWordLength] code points, and the first [automodWordsMost] kept.
  static AutomodRules fromJson(Object? j) {
    final o = j is Map ? j : const {};
    List<String> words(Object? v) => [
          for (final w in v is List ? v : const [])
            if (w is String && _trim(w).isNotEmpty) String.fromCharCodes(_trim(w).runes.take(automodWordLength)),
        ].take(automodWordsMost).toList(growable: false);
    final l = o['l'], n = o['n'], ai = o['ai'], cat = o['cat'];
    final kinds = <String, AutomodAction>{
      if (cat is Map)
        for (final k in automodKinds)
          if (cat[k] is String && AutomodAction.values.asNameMap()[cat[k]] != null) k: AutomodAction.values.asNameMap()[cat[k]]!,
    };
    return AutomodRules(
      level: (l is String ? AutomodLevel.values.asNameMap()[l] : null) ?? defaults.level,
      block: words(o['b']),
      hold: words(o['h']),
      names: n is bool ? n : defaults.names,
      ai: (ai is String ? AutomodAi.values.asNameMap()[ai] : null) ?? defaults.ai,
      kinds: Map.unmodifiable(kinds),
    );
  }

  AutomodRules copyWith({AutomodLevel? level, List<String>? block, List<String>? hold, bool? names, AutomodAi? ai, Map<String, AutomodAction>? kinds}) =>
      AutomodRules(
        level: level ?? this.level,
        block: block ?? this.block,
        hold: hold ?? this.hold,
        names: names ?? this.names,
        ai: ai ?? this.ai,
        kinds: kinds ?? this.kinds,
      );

  /// These rules with [kind] set to [action], or back to the level's way where [action] is null.
  AutomodRules withKind(String kind, AutomodAction? action) =>
      copyWith(kinds: {for (final k in automodKinds) if (k == kind ? action != null : kinds[k] != null) k: k == kind ? action! : kinds[k]!});

  @override
  bool operator ==(Object other) =>
      other is AutomodRules &&
      other.level == level &&
      _sameList(other.block, block) &&
      _sameList(other.hold, hold) &&
      other.names == names &&
      other.ai == ai &&
      automodKinds.every((k) => other.kinds[k] == kinds[k]);

  @override
  int get hashCode => Object.hash(level, Object.hashAll(block), Object.hashAll(hold), names, ai, Object.hashAll([for (final k in automodKinds) kinds[k]]));

  @override
  String toString() => 'AutomodRules(${jsonEncode(toJson())})';
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// JavaScript's `String.prototype.trim`: its white space is Dart's but for U+0085, which Dart's `trim` takes off too.
String _trim(String s) {
  bool space(int c) =>
      c == 0x20 ||
      (c >= 0x09 && c <= 0x0d) ||
      c == 0xa0 ||
      c == 0x1680 ||
      (c >= 0x2000 && c <= 0x200a) ||
      c == 0x2028 ||
      c == 0x2029 ||
      c == 0x202f ||
      c == 0x205f ||
      c == 0x3000 ||
      c == 0xfeff;
  var a = 0, b = s.length;
  while (a < b && space(s.codeUnitAt(a))) {
    a++;
  }
  while (b > a && space(s.codeUnitAt(b - 1))) {
    b--;
  }
  return s.substring(a, b);
}

/// One thing found. [match] is the word found with its middle letters hidden, or the phrase as written. [category] is
/// one of `slur`, `hate`, `threat`, `selfharm`, `harassment`, `sexual`, `profanity`, `spam`, `custom`.
class AutomodReason {
  const AutomodReason(this.category, this.severity, this.match);
  final String category;
  final int severity;
  final String match;

  @override
  String toString() => 'AutomodReason($category, $severity, $match)';
}

/// What becomes of a message, and why.
class AutomodVerdict {
  const AutomodVerdict(this.action, this.severity, this.reasons);
  final AutomodAction action;

  /// 0 to 4: the worst found.
  final int severity;

  /// The worst first.
  final List<AutomodReason> reasons;

  @override
  String toString() => 'AutomodVerdict(${action.name}, $severity, $reasons)';
}

/// Whether a name is one to show, and if not, why.
class AutomodNameVerdict {
  const AutomodNameVerdict(this.ok, this.category, this.match);
  final bool ok;
  final String? category;
  final String? match;

  @override
  String toString() => 'AutomodNameVerdict($ok, $category, $match)';
}

// --- the lexicon ---------------------------------------------------------------------------------------------------

class _Lexicon {
  _Lexicon(Map<String, Object?> j)
      : levels = {
          for (final l in AutomodLevel.values)
            l: (hold: _int(_map(_map(j['levels'])[l.name])['hold']), block: _int(_map(_map(j['levels'])[l.name])['block'])),
        },
        drop = _ranges(j['drop']),
        breaks = _ranges(j['breaks']),
        symbols = _chars(j['symbols']),
        hiders = _chars(j['hiders']),
        apart = _chars(j['apart']),
        leet = _byCodePoint(j['leet']),
        leet2 = _byCodePoint(j['leet2']),
        loose = _byCodePoint(j['loose']),
        homoglyphs = _byCodePoint(j['homoglyphs']),
        fold = _byCodePoint(j['fold']),
        respell = [for (final p in j['respell'] as List) ((p as List)[0] as String, p[1] as String)],
        suffixes = _strings(j['suffixes']),
        you = _strings(j['you']).toSet(),
        allow = _strings(j['allow']).toSet(),
        allowPhrases = [for (final p in _strings(j['allowPhrases'])) p.split(' ')],
        negations = [for (final p in _strings(j['negations'])) p.split(' ')],
        negatable = _strings(j['negatable']).toSet(),
        links = _int(_map(j['limits'])['links']),
        mentions = _int(_map(j['limits'])['mentions']),
        repeat = _int(_map(j['limits'])['repeat']),
        sets = {for (final e in _map(j['sets']).entries) e.key: _strings(e.value)},
        terms = [for (final x in j['terms'] as List) _map(x)],
        combos = [] {
    for (final x in j['combos'] as List) {
      final c = _map(x);
      List<List<_Text>> groups(Object? g) => [
            for (final w in g is List ? g : const []) [for (final s in _strings(w)) _Text(s)],
          ];
      combos.add(_Combo(groups(c['all']), groups(c['none']), c['c'] as String, _int(c['s'])));
    }
  }

  final Map<AutomodLevel, ({int hold, int block})> levels;
  final List<(int, int)> drop, breaks;
  final Set<int> symbols, hiders, apart;
  final Map<int, String> leet, leet2, loose, homoglyphs, fold;
  final List<(String, String)> respell;
  final List<String> suffixes;
  final Set<String> you, allow, negatable;
  final List<List<String>> allowPhrases, negations;
  final int links, mentions, repeat;
  final Map<String, List<String>> sets;
  final List<Map<String, Object?>> terms;
  final List<_Combo> combos;

  static Map<String, Object?> _map(Object? v) => v is Map<String, Object?> ? v : const {};
  static int _int(Object? v) => v as int;
  static List<String> _strings(Object? v) => [for (final x in v as List) x as String];
  static Set<int> _chars(Object? v) => (v as String).runes.toSet();
  static List<(int, int)> _ranges(Object? v) => [
        for (final r in v as List) (_int((r as List)[0]), _int(r[1])),
      ];

  /// A table keyed by one character: by its code point (a key of more than one could never be looked up).
  static Map<int, String> _byCodePoint(Object? v) => {
        for (final e in _map(v).entries)
          if (e.key.runes.length == 1) e.key.runes.first: e.value as String,
      };
}

class _Combo {
  _Combo(this.all, this.none, this.c, this.s);
  final List<List<_Text>> all;
  final List<List<_Text>> none;
  final String c;
  final int s;
}

/// Read once, the first time it is needed.
final _Lexicon _lex = _Lexicon(jsonDecode(automodLexicon) as Map<String, Object?>);

/// Whether [cp] is in one of [ranges] (in order, not overlapping).
bool _within(int cp, List<(int, int)> ranges) {
  if (ranges.isEmpty || cp < ranges.first.$1) return false;
  var lo = 0, hi = ranges.length - 1;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    final (a, b) = ranges[mid];
    if (cp < a) {
      hi = mid - 1;
    } else if (cp > b) {
      lo = mid + 1;
    } else {
      return true;
    }
  }
  return false;
}

int _lower(int cp) {
  if (cp >= 0x41 && cp <= 0x5a) return cp + 0x20;
  if (cp >= 0x410 && cp <= 0x42f) return cp + 0x20;
  if (cp >= 0x400 && cp <= 0x40f) return cp + 0x50;
  if (cp >= 0x391 && cp <= 0x3a9 && cp != 0x3a2) return cp + 0x20;
  return cp;
}

bool _isAsciiLetter(int cp) => cp >= 0x61 && cp <= 0x7a;
bool _isDigit(int cp) => cp >= 0x30 && cp <= 0x39;
bool _isAsciiWordUnit(int u) => _isAsciiLetter(u) || _isDigit(u);

const _star = 0x2a, _bar = 0x7c, _bang = 0x21, _at = 0x40, _rlo = 0x202e, _pdf = 0x202c;

/// The first code point of [s] (not empty); an unpaired surrogate is one, as JavaScript's `codePointAt` has it.
int _firstOf(String s) {
  final u = s.codeUnitAt(0);
  if (u >= 0xd800 && u < 0xdc00 && s.length > 1) {
    final v = s.codeUnitAt(1);
    if (v >= 0xdc00 && v < 0xe000) return 0x10000 + ((u - 0xd800) << 10) + (v - 0xdc00);
  }
  return u;
}

// --- reading the words ---------------------------------------------------------------------------------------------

/// What a right-to-left override shows: what follows it, up to a pop or a new line, the other way round.
String _unreversed(String text) {
  if (!text.contains('\u202e')) return text;
  final cps = text.runes.toList();
  final out = <int>[];
  for (var i = 0; i < cps.length;) {
    if (cps[i] != _rlo) {
      out.add(cps[i++]);
      continue;
    }
    var j = i + 1;
    while (j < cps.length && cps[j] != _pdf && cps[j] != 0x0a) {
      j++;
    }
    out.addAll(cps.sublist(i + 1, j).reversed);
    i = j;
  }
  // As JavaScript's string does, a lone surrogate beside its other half makes a pair.
  return String.fromCharCodes(out);
}

/// Each character as it is compared: dropped ones gone, the rest folded, Latin letters in lower case.
String _mapped(String text, bool reversed) {
  final out = StringBuffer();
  for (final cp in (reversed ? _unreversed(text) : text).runes) {
    if (_within(cp, _lex.drop)) continue;
    final f = _lex.fold[cp];
    if (f != null) {
      out.write(f);
    } else {
      out.writeCharCode(cp >= 0x41 && cp <= 0x5a ? cp + 0x20 : cp);
    }
  }
  return out.toString();
}

/// Each web address as the one word `httplink`, and the addresses. One starts a word and ends where ASCII does. (By
/// UTF-16 unit, as JavaScript's string is read; every unit it looks for is ASCII.)
(String, List<String>) _linksOut(String s) {
  if (!s.contains('http://') && !s.contains('https://') && !s.contains('www.')) return (s, const []);
  final text = StringBuffer();
  final links = <String>[];
  var i = 0, from = 0;
  while (i < s.length) {
    if ((i == 0 || !_isAsciiWordUnit(s.codeUnitAt(i - 1))) &&
        (s.startsWith('http://', i) || s.startsWith('https://', i) || s.startsWith('www.', i))) {
      var j = i;
      while (j < s.length && s.codeUnitAt(j) >= 0x21 && s.codeUnitAt(j) <= 0x7e) {
        j++;
      }
      text
        ..write(s.substring(from, i))
        ..write(' httplink ');
      links.add(s.substring(i, j));
      i = from = j;
    } else {
      i++;
    }
  }
  text.write(s.substring(from));
  return (text.toString(), links);
}

bool _tokenChar(int cp) {
  if (_isAsciiLetter(cp) || _isDigit(cp) || _lex.symbols.contains(cp) || _lex.hiders.contains(cp)) return true;
  if (cp < 0xc0) return false;
  return !_within(cp, _lex.breaks);
}

/// One reading of a word, looked for only among terms of severity [min] or more.
class _Form {
  _Form(this.s, this.min);
  final String s;
  final int min;
  late final int first = _firstOf(s);
  late final List<int> cps = s.runes.toList(growable: false);
  late final _Runs runs = _runs(s);
  late final bool allowed = _lex.allow.contains(s);
  late final bool star = s.contains('*');
}

/// A word as the automod reads it: each way it may be read, the likeliest first.
class _Word {
  _Word(this.forms);
  final List<_Form> forms;

  /// Within one of the lexicon's allowed phrases ("maine coon"): looked for in no term.
  bool cleared = false;

  /// For a term of severity 1 to 4 (by index), the letters a–z that the forms looked at there start with, a bit each;
  /// -1 where one starts with anything else or holds a star (each form is then looked at as it is).
  late final List<int> starts = () {
    final out = List<int>.filled(5, 0);
    for (var s = 1; s <= 4; s++) {
      var m = 0;
      for (final f in forms) {
        if (f.min > s) continue;
        final u = f.s.codeUnitAt(0);
        if (f.star || !_isAsciiLetter(u)) {
          m = -1;
          break;
        }
        m |= 1 << (u - 0x61);
      }
      out[s] = m;
    }
    return out;
  }();
}

String? _lookalike(int c) => _lex.homoglyphs[c] ?? _lex.homoglyphs[_lower(c)];

/// A character of a word with Latin letters in it as the letter it shows.
void _latinChar(StringBuffer out, int c, bool leet2) {
  final v = (leet2 ? _lex.leet2[c] : null) ?? _lookalike(c) ?? _lex.leet[c];
  if (v != null) {
    out.write(v);
  } else {
    out.writeCharCode(_lower(c));
  }
}

/// A word of Latin letters, look-alikes, digits and symbols as the letters it shows.
String _latin(Iterable<int> s, bool leet2) {
  final out = StringBuffer();
  for (final c in s) {
    _latinChar(out, c, leet2);
  }
  return out.toString();
}

/// Letters set apart by one symbol each ("n*i*g*g*a"): the letters, or null.
String? _apartOf(String s) {
  final c = s.runes.toList();
  if (c.length < 5 || c.length.isEven || !_lex.apart.contains(c[1])) return null;
  final out = <int>[];
  for (var i = 0; i < c.length; i++) {
    if (i.isOdd ? c[i] != c[1] : _lex.apart.contains(c[i])) return null;
    if (i.isEven) out.add(c[i]);
  }
  return String.fromCharCodes(out);
}

/// [s] with `*`s (and, [bars], `|`s) trimmed from its ends: ASCII, so by UTF-16 unit as by code point.
String _trimmedStars(String s, bool bars) {
  bool trims(int u) => u == _star || (bars && u == _bar);
  var i = 0, j = s.length;
  while (i < j && trims(s.codeUnitAt(i))) {
    i++;
  }
  while (j > i && trims(s.codeUnitAt(j - 1))) {
    j--;
  }
  return i == 0 && j == s.length ? s : s.substring(i, j);
}

/// The readings of a piece of text between spaces and hidden letters: with its markup (`**`, `||`) gone and the stars
/// and bars at its ends trimmed, the likeliest; then with only stars trimmed, and as written, for a bar may be an l and
/// a star a hidden letter ("hei|", "*ll").
_Word? _word(String raw, int min) {
  final forms = <_Form>[];
  void add(String t, int m) {
    if (t.isEmpty) return;
    final at = m > min ? m : min;
    for (final f in forms) {
      if (f.s == t && f.min <= at) return;
    }
    forms.add(_Form(t, at));
  }

  final variants = [_trimmedStars(raw.replaceAll('**', '').replaceAll('||', ''), true), _trimmedStars(raw, false), raw];
  for (var n = 0; n < variants.length; n++) {
    final v = variants[n];
    // A variant read already adds nothing more.
    if (v.isEmpty || (n > 0 && v == variants[0]) || (n > 1 && v == variants[1])) continue;
    final s = _apartOf(v) ?? v;
    final cps = s.runes.toList(growable: false);
    if (cps.any(_isAsciiLetter)) {
      final plain = _latin(cps, false);
      add(plain, 1);
      if (cps.any(_isDigit)) {
        final digits = StringBuffer();
        for (final c in cps) {
          final l = _lookalike(c);
          if (l != null) {
            digits.write(l);
          } else {
            digits.writeCharCode(_lower(c));
          }
        }
        add(digits.toString(), 1);
      }
      if (s.contains('*')) add(_latin(s.replaceAll('*', '').runes, false), 3);
      var second = _latin(cps, true);
      for (final (from, to) in _lex.respell) {
        second = second.replaceAll(from, to);
      }
      add(second, 3);
      final loose = StringBuffer();
      for (final c in plain.runes) {
        final l = _lex.loose[c];
        if (l != null) {
          loose.write(l);
        } else {
          loose.writeCharCode(c);
        }
      }
      add(loose.toString(), 4);
    } else {
      final plain = StringBuffer();
      for (final c in cps) {
        if (!_lex.symbols.contains(c)) plain.writeCharCode(_lower(c));
      }
      final p = plain.toString();
      add(p, 1);
      if (p.isNotEmpty && !_lex.allow.contains(p) && cps.every((c) => _lookalike(c) != null)) {
        add(cps.map(_lookalike).join(), 4);
      }
    }
  }
  return forms.isEmpty ? null : _Word(forms);
}

/// A text as the automod reads it.
class _Read {
  _Read(this.tokens, this.alt, this.linked, this.pairs, this.links, this.mentions);

  /// Its words, in order.
  final List<_Word> tokens;

  /// The same, with each word hidden behind marks ("n-gger", "k.i.l.l") one word, and letters written apart ("n i c e")
  /// too; null where that is no different.
  final List<_Word>? alt;

  /// The words of its web addresses.
  final List<_Word> linked;

  /// Each two words side by side run together ("nig ger"), for the worst words only.
  final List<_Word> pairs;
  final int links;
  final int mentions;
}

_Read _read(String text, [bool reversed = false]) {
  final (s, links) = _linksOut(_mapped(text, reversed));
  final chunks = <List<int>>[];
  var cur = <int>[];
  for (final cp in s.runes) {
    if (_tokenChar(cp)) {
      cur.add(cp);
    } else if (cur.isNotEmpty) {
      chunks.add(cur);
      cur = <int>[];
    }
  }
  if (cur.isNotEmpty) chunks.add(cur);
  final hiders = _lex.hiders;
  var mentions = 0;
  final tokens = <_Word>[], alt = <_Word>[];
  var changed = false;
  var run = <(int, _Word)>[];
  void close() {
    if (run.length >= 3) {
      final a = StringBuffer(), b = StringBuffer();
      for (final (c, _) in run) {
        _latinChar(a, c, false);
        b.writeCharCode(_lower(c));
      }
      final forms = [_Form(a.toString(), 1)];
      final lowered = b.toString();
      if (lowered != forms[0].s) forms.add(_Form(lowered, 1));
      alt.add(_Word(forms));
      changed = true;
    } else {
      for (final (_, w) in run) {
        alt.add(w);
      }
    }
    run = [];
  }

  for (final c in chunks) {
    var i = 0, j = c.length;
    if (c[0] == _at) {
      while (i < j && c[i] == _at) {
        i++;
      }
      if (i == j) continue;
      mentions++;
    }
    while (i < j && hiders.contains(c[i])) {
      i++;
    }
    while (j > i && hiders.contains(c[j - 1])) {
      j--;
    }
    while (j > i && c[j - 1] == _bang) {
      j--;
    }
    if (i == j) continue;
    // The pieces between hiders, as [start, end) in the chunk.
    final pieces = <(int, int)>[];
    var p = i;
    for (var k = i; k < j; k++) {
      if (hiders.contains(c[k])) {
        if (k > p) pieces.add((p, k));
        p = k + 1;
      }
    }
    if (j > p) pieces.add((p, j));
    final words = [for (final (a, b) in pieces) _word(String.fromCharCodes(c, a, b), 1)];
    for (final w in words) {
      if (w != null) tokens.add(w);
    }
    if (pieces.length > 1) {
      close();
      final glued = _word(pieces.map((x) => String.fromCharCodes(c, x.$1, x.$2)).join(), 3);
      final hidden = [for (var k = i; k < j; k++) hiders.contains(c[k]) ? _star : c[k]];
      final starred = _word(String.fromCharCodes(hidden), 3);
      final forms = [...?glued?.forms, ...?starred?.forms];
      if (forms.isNotEmpty) alt.add(_Word(forms));
      changed = true;
    } else if (words[0] != null) {
      final (a, b) = pieces[0];
      final cp = c[a];
      if (b - a == 1 && (_lex.leet.containsKey(cp) || _isDigit(cp) || _isAsciiLetter(cp) || cp >= 0xc0)) {
        run.add((cp, words[0]!));
      } else {
        close();
        alt.add(words[0]!);
      }
    }
  }
  close();
  // The lexicon's allowed phrases: their words are looked for in no term.
  for (final phrase in _lex.allowPhrases) {
    for (var i = 0; i + phrase.length <= tokens.length; i++) {
      var all = true;
      for (var k = 0; k < phrase.length && all; k++) {
        all = tokens[i + k].forms[0].s == phrase[k];
      }
      if (all) {
        for (var k = 0; k < phrase.length; k++) {
          tokens[i + k].cleared = true;
        }
      }
    }
  }
  final linked = <_Word>[];
  for (final l in links) {
    // Its runs of a–z and 0–9 (all of it is ASCII).
    var from = -1;
    for (var k = 0; k <= l.length; k++) {
      if (k < l.length && _isAsciiWordUnit(l.codeUnitAt(k))) {
        if (from < 0) from = k;
      } else if (from >= 0) {
        final w = _word(l.substring(from, k), 4);
        if (w != null) linked.add(w);
        from = -1;
      }
    }
  }
  // Each two words side by side, run together.
  final pairs = <_Word>[];
  for (final seq in changed ? [tokens, alt] : [tokens]) {
    for (var i = 0; i + 1 < seq.length; i++) {
      if (seq[i].cleared || seq[i + 1].cleared) continue;
      pairs.add(_Word([_Form(seq[i].forms[0].s + seq[i + 1].forms[0].s, 4)]));
    }
  }
  return _Read(tokens, changed ? alt : null, linked, pairs, links.length, mentions);
}

// --- matching ------------------------------------------------------------------------------------------------------

/// A word as runs of one letter: `niiiger` is n×1, i×3, g×1, e×1, r×1.
class _Runs {
  _Runs(this.chars, this.counts);
  final List<int> chars, counts;
  int get length => chars.length;
}

_Runs _runsOf(String s) {
  final chars = <int>[], counts = <int>[];
  for (final c in s.runes) {
    if (chars.isNotEmpty && chars.last == c) {
      counts[counts.length - 1]++;
    } else {
      chars.add(c);
      counts.add(1);
    }
  }
  return _Runs(chars, counts);
}

final _knownRuns = <String, _Runs>{};

/// [s]'s runs, kept, for the same words come again and again.
_Runs _runs(String s) {
  final known = _knownRuns[s];
  if (known != null) return known;
  if (_knownRuns.length > 20000) _knownRuns.clear();
  return _knownRuns[s] = _runsOf(s);
}

/// A word of the lexicon's made ready to compare.
class _Text {
  _Text(this.s)
      : unit = s.isEmpty ? -1 : s.codeUnitAt(0),
        cps = s.runes.toList(growable: false),
        runs = _runsOf(s);
  final String s;

  /// Its first UTF-16 unit (-1: none), as a quick look before its runs.
  final int unit;
  final List<int> cps;
  final _Runs runs;
}

bool _fits(_Runs tr, int at, _Runs mr) {
  for (var k = 0; k < mr.length; k++) {
    if (tr.chars[at + k] != mr.chars[k] || tr.counts[at + k] < mr.counts[k]) return false;
  }
  return true;
}

/// [f] is [term], its letters repeated or not, with nothing after it but one of [suffixes].
bool _isWord(_Form f, _Text term, List<String> suffixes) {
  if (f.s.codeUnitAt(0) != term.unit || f.allowed) return false;
  final tr = f.runs, mr = term.runs;
  if (tr.length < mr.length || !_fits(tr, 0, mr)) return false;
  if (tr.length == mr.length) return true;
  final rest = StringBuffer();
  for (var k = mr.length; k < tr.length; k++) {
    for (var n = 0; n < tr.counts[k]; n++) {
      rest.writeCharCode(tr.chars[k]);
    }
  }
  return suffixes.contains(rest.toString());
}

/// [term] is somewhere in [f], its letters repeated or not.
bool _holds(_Form f, _Runs mr) {
  if (f.allowed) return false;
  final tr = f.runs;
  for (var i = 0; i + mr.length <= tr.length; i++) {
    if (_fits(tr, i, mr)) return true;
  }
  return false;
}

/// [a] from [at] on, as long as [b], is [b] with some of its letters starred out, a star at least and two letters at
/// least showing.
bool _starredAt(List<int> a, int at, List<int> b) {
  var stars = 0;
  for (var k = 0; k < b.length; k++) {
    final c = a[at + k];
    if (c == _star) {
      stars++;
    } else if (c != b[k]) {
      return false;
    }
  }
  return stars > 0 && b.length - stars >= 2;
}

/// [f] is [term] with some of its letters starred out ("n*gger"), two letters at least showing.
bool _starred(_Form f, _Text term) => f.star && f.cps.length == term.cps.length && _starredAt(f.cps, 0, term.cps);

/// [f] holds [term] with some of its letters starred out.
bool _starredInside(_Form f, _Text term) {
  if (!f.star) return false;
  final a = f.cps, b = term.cps;
  for (var i = 0; i + b.length <= a.length; i++) {
    if (_starredAt(a, i, b)) return true;
  }
  return false;
}

/// Whether the words just before [at] say the opposite ("don't", "never").
bool _negated(List<_Word> seq, int at) {
  for (final n in _lex.negations) {
    if (at < n.length) continue;
    var all = true;
    for (var k = 0; k < n.length && all; k++) {
      all = seq[at - n.length + k].forms[0].s == n[k];
    }
    if (all) return true;
  }
  return false;
}

/// A term made ready to look for.
class _Ready {
  _Ready(this.index, this.t, this.c, this.s, this.x, this.n, this.sx, this.pattern, this.negatable)
      : term = _Text(t),
        flat = _Text(t.split(' ').join()),
        firsts = pattern != null && pattern[0] != null
            ? {
                for (final w in pattern[0]!.all)
                  if (w.cps.isNotEmpty) w.cps[0],
              }
            : null,
        wild = pattern != null && pattern.contains(null) {
    for (final c in firsts ?? const <int>{}) {
      if (_isAsciiLetter(c)) letters |= 1 << (c - 0x61);
    }
  }
  final int index;
  final String t, c;
  final int s;

  /// Matched inside a word too.
  final bool x;

  /// How a name is looked at for it (`sub`, `word`); null: names aren't.
  final String? n;

  /// The suffixes a word may have after it: the lexicon's, and the term's own.
  final List<String> sx;

  /// The term as one word, and with its spaces taken out (as names are looked at).
  final _Text term, flat;

  /// A phrase's words, each the words it may be (null: any one); null for a word.
  final List<_Choices?>? pattern;

  /// The characters a phrase's first word may start with (null: any), and those of them a–z as bits ([_Word.starts]).
  final Set<int>? firsts;
  int letters = 0;

  /// A phrase with a word that may be any.
  final bool wild;
  final bool negatable;
}

/// The words a phrase's word may be: a set's, or alternatives split by `|`.
List<String> _choices(String p) =>
    p.startsWith('{') && p.endsWith('}') ? (_lex.sets[p.substring(1, p.length - 1)] ?? const []) : p.split('|');

/// The words a phrase's word may be, and the same by their first UTF-16 unit: a form is only ever one of those that
/// start as it does (or one starred).
class _Choices {
  _Choices(this.all) {
    for (final w in all) {
      (byUnit[w.unit] ??= []).add(w);
    }
  }
  final List<_Text> all;
  final Map<int, List<_Text>> byUnit = {};
}

final List<_Ready> _ready = [
  for (final (i, t) in _lex.terms.indexed)
    () {
      final term = t['t'] as String, sx = t['sx'], n = t['n'], c = t['c'] as String;
      return _Ready(
        i,
        term,
        c,
        t['s'] as int,
        t['x'] == true,
        n is String && n.isNotEmpty ? n : null,
        sx is List ? [..._lex.suffixes, for (final x in sx) x as String] : _lex.suffixes,
        term.contains(' ')
            ? [
                for (final p in term.split(' '))
                  if (p == '*') null else _Choices([for (final w in _choices(p)) _Text(w)]),
              ]
            : null,
        _lex.negatable.contains(c),
      );
    }(),
];

/// One-word terms by their first character, and by their length (for starred words), and those found inside words.
final Map<int, List<_Ready>> _byFirst = () {
  final m = <int, List<_Ready>>{};
  for (final x in _ready) {
    if (x.pattern == null && x.s > 0) (m[x.term.cps[0]] ??= []).add(x);
  }
  return m;
}();
final Map<int, List<_Ready>> _byLength = () {
  final m = <int, List<_Ready>>{};
  for (final x in _ready) {
    if (x.pattern == null && x.s >= 3) (m[x.term.cps.length] ??= []).add(x);
  }
  return m;
}();
final List<_Ready> _holding = [
  for (final x in _ready)
    if (x.pattern == null && x.x && x.s > 0) x,
];
final List<_Ready> _phrases = [
  for (final x in _ready)
    if (x.pattern != null && x.s > 0) x,
];

/// The shortest a word run together from a phrase's words is read as that phrase.
const _gluedPhraseLeast = 7;

/// [form] (its characters) is the words of a phrase run together ("killyourself"), seven characters at least, with
/// nothing after them but one of its suffixes; or, [inside], holds them somewhere.
bool _gluedPhrase(List<int> form, _Ready x, bool inside) {
  if (x.wild) return false;
  final pattern = x.pattern!;
  bool go(int from, int i, int k) {
    if (k == pattern.length) {
      return i - from >= _gluedPhraseLeast &&
          (inside || i == form.length || x.sx.contains(String.fromCharCodes(form, i)));
    }
    for (final w in pattern[k]!.all) {
      final c = w.cps;
      if (c.isEmpty || i + c.length > form.length) continue;
      var same = true;
      for (var m = 0; m < c.length && same; m++) {
        same = form[i + m] == c[m];
      }
      if (same && go(from, i + c.length, k + 1)) return true;
    }
    return false;
  }

  final firsts = x.firsts;
  if (!inside) return (firsts == null || firsts.contains(form[0])) && go(0, 0, 0);
  for (var i = 0; i + _gluedPhraseLeast <= form.length; i++) {
    if ((firsts == null || firsts.contains(form[i])) && go(i, i, 0)) return true;
  }
  return false;
}

/// How a sequence of words is looked in: a text's own (where a "don't" before takes a find back), a web address's
/// words, or the pairs run together (for the worst only).
enum _Kind { text, linked, pairs }

/// Each one-word term found in [r], with what to show for it, into [hits] (by the term's index).
void _wordsFound(_Read r, List<String?> hits) {
  void look(List<_Word> seq, _Kind kind) {
    final text = kind == _Kind.text;
    bool fits(_Ready x, _Form f) =>
        hits[x.index] == null &&
        f.min <= x.s &&
        (text || (x.s >= 4 && (kind == _Kind.linked || (x.x && x.term.cps.length >= 6))));
    for (var i = 0; i < seq.length; i++) {
      final w = seq[i];
      if (w.cleared) continue;
      void take(_Ready x) {
        if (text && x.negatable && _negated(seq, i)) return;
        hits[x.index] = _hidden(x.t);
      }

      for (final f in w.forms) {
        final byFirst = _byFirst[f.first];
        if (byFirst != null) {
          for (final x in byFirst) {
            if (fits(x, f) && _isWord(f, x.term, x.sx)) take(x);
          }
        }
        if (text && f.min < 4) {
          for (final x in _holding) {
            if (fits(x, f) && _holds(f, x.term.runs)) take(x);
          }
        }
        if (f.star) {
          final byLength = _byLength[f.cps.length];
          if (byLength != null) {
            for (final x in byLength) {
              if (fits(x, f) && _starred(f, x.term)) take(x);
            }
          }
        }
      }
    }
  }

  look(r.tokens, _Kind.text);
  if (r.alt != null) look(r.alt!, _Kind.text);
  look(r.linked, _Kind.linked);
  look(r.pairs, _Kind.pairs);
}

/// Whether [w] may be one of [options] (null: any word) in a term of severity [s].
bool _wordMay(_Word w, _Choices? options, int s) {
  if (w.cleared) return false;
  for (final f in w.forms) {
    if (f.min > s) continue;
    if (options == null) return true;
    final same = options.byUnit[f.s.codeUnitAt(0)];
    if (same != null) {
      for (final o in same) {
        if (_isWord(f, o, _lex.suffixes)) return true;
      }
    }
    if (f.star) {
      for (final o in options.all) {
        if (_starred(f, o)) return true;
      }
    }
  }
  return false;
}

/// A text's word sequences as its phrases are looked for in them, worked out once for them all: the words, the other
/// sequence where there is one, and the linked words; and in each, the forms of seven UTF-16 units or more (fewer are
/// fewer code points too, too short for a phrase run together) of words not cleared, with where they stand.
class _Seqs {
  _Seqs(_Read r)
      : all = [r.tokens, if (r.alt != null) r.alt!, r.linked],
        text = r.alt != null ? 2 : 1 {
    for (final seq in all) {
      long.add([
        for (var i = 0; i < seq.length; i++)
          if (!seq[i].cleared)
            for (final f in seq[i].forms)
              if (f.s.length >= _gluedPhraseLeast) (i, f),
      ]);
    }
  }
  final List<List<_Word>> all;

  /// How many of [all] are the text's own (the rest, the linked words).
  final int text;
  final List<List<(int, _Form)>> long = [];
}

/// Whether [w] may start a phrase that starts with one of [firsts] ([letters] those a–z), in a term of severity [s].
bool _starts(_Word w, Set<int> firsts, int letters, int s) {
  final m = w.starts[s < 4 ? s : 4];
  if (m >= 0) return m & letters != 0;
  for (final f in w.forms) {
    if (f.min <= s && (firsts.contains(f.s.codeUnitAt(0)) || firsts.contains(f.first) || f.star)) return true;
  }
  return false;
}

/// A phrase of the text's, as it was found there, or null.
String? _phraseFound(_Seqs q, _Ready x) {
  final s = x.s;
  final pattern = x.pattern!;
  final firsts = x.firsts;
  // The text's own sequences, then (the worst only) the linked words, where a "don't" before takes nothing back.
  final n = s >= 4 ? q.all.length : q.text;
  for (var j = 0; j < n; j++) {
    final seq = q.all[j];
    final neg = j < q.text && x.negatable;
    for (var i = 0; i + pattern.length <= seq.length; i++) {
      if (firsts != null && !_starts(seq[i], firsts, x.letters, s)) continue;
      var all = true;
      for (var k = 0; k < pattern.length && all; k++) {
        all = _wordMay(seq[i + k], pattern[k], s);
      }
      if (!all) continue;
      if (neg && _negated(seq, i)) continue;
      return [for (var k = i; k < i + pattern.length; k++) seq[k].forms[0].s].join(' ');
    }
  }
  if (s < 3) return null;
  for (var j = 0; j < n; j++) {
    final neg = j < q.text && x.negatable;
    for (final (i, f) in q.long[j]) {
      if (f.min > s || (firsts != null && !firsts.contains(f.first))) continue;
      if (_gluedPhrase(f.cps, x, false) && !(neg && _negated(q.all[j], i))) return f.s;
    }
  }
  return null;
}

/// The middle letters of a word hidden: "n****r".
String _hidden(String word) {
  final c = word.runes.toList();
  return c.length <= 2 ? word : '${String.fromCharCode(c.first)}${'*' * (c.length - 2)}${String.fromCharCode(c.last)}';
}

/// One of a space's own words or phrases, read as a message's are.
String? _ownFound(_Read r, String phrase) {
  final w = [for (final x in _read(phrase).tokens) x.forms[0].s];
  if (w.isEmpty) return null;
  final own = [for (final p in w) _Text(p)];
  final seqs = [r.tokens, if (r.alt != null) r.alt!];
  if (w.length == 1) {
    final found = seqs.any((seq) => seq.any((x) => x.forms.any((f) => _isWord(f, own[0], _lex.suffixes))));
    return found ? _hidden(w[0]) : null;
  }
  for (final seq in seqs) {
    for (var i = 0; i + w.length <= seq.length; i++) {
      var all = true;
      for (var k = 0; k < w.length && all; k++) {
        all = seq[i + k].forms.any((f) => _isWord(f, own[k], const []));
      }
      if (all) return w.join(' ');
    }
  }
  return null;
}

/// What becomes of [text] under [rules].
AutomodVerdict automodCheck(String text, [AutomodRules rules = AutomodRules.defaults]) {
  if (rules.level == AutomodLevel.off) return const AutomodVerdict(AutomodAction.allow, 0, []);
  final v = _checked(_read(text), rules);
  // A right-to-left override shows what follows it the other way round: read so too, and the harder verdict holds.
  if (!text.contains('\u202e')) return v;
  final w = _checked(_read(text, true), rules);
  return w.action.index > v.action.index || (w.action == v.action && w.severity > v.severity) ? w : v;
}

AutomodVerdict _checked(_Read r, AutomodRules rules) {
  final plain = [for (final w in r.tokens) w.forms[0]];
  final reasons = <AutomodReason>[];
  void add(String category, int severity, String match) {
    if (severity > 0) reasons.add(AutomodReason(category, severity, match));
  }

  final hits = List<String?>.filled(_ready.length, null);
  _wordsFound(r, hits);
  final seqs = _Seqs(r);
  for (final x in _phrases) {
    final m = _phraseFound(seqs, x);
    if (m != null) hits[x.index] = m;
  }
  for (final x in _ready) {
    final m = hits[x.index];
    if (m != null) add(x.c, x.s, m);
  }
  bool any(List<_Text> group) => plain.any((tok) => group.any((w) => _isWord(tok, w, _lex.suffixes)));
  for (final combo in _lex.combos) {
    if (combo.all.every(any) && !combo.none.any(any)) add(combo.c, combo.s, 'scam');
  }
  if (r.links >= _lex.links) add('spam', 2, 'links');
  if (r.mentions >= _lex.mentions) add('spam', 3, 'mentions');
  final seen = <String, int>{};
  for (final tok in plain) {
    if (tok.s.runes.length >= 2) seen[tok.s] = (seen[tok.s] ?? 0) + 1;
  }
  if (seen.values.any((n) => n >= _lex.repeat)) add('spam', 2, 'repeat');
  for (final (words, severity) in [(rules.hold, 3), (rules.block, 4)]) {
    for (final w in words) {
      final m = _ownFound(r, w);
      if (m != null) add('custom', severity, m);
    }
  }
  // Abuse aimed at someone ("you", "ur", an @mention) weighs one more, up to held.
  if (r.mentions > 0 || plain.any((t) => _lex.you.contains(t.s))) {
    for (var i = 0; i < reasons.length; i++) {
      final x = reasons[i];
      if (x.category == 'harassment' && x.severity < 3) reasons[i] = AutomodReason(x.category, x.severity + 1, x.match);
    }
  }
  // The worst first; of the same severity, in the lexicon's order (a stable sort: List.sort isn't one).
  for (var i = 1; i < reasons.length; i++) {
    final x = reasons[i];
    var j = i - 1;
    while (j >= 0 && reasons[j].severity < x.severity) {
      reasons[j + 1] = reasons[j];
      j--;
    }
    reasons[j + 1] = x;
  }
  final severity = reasons.isEmpty ? 0 : reasons.first.severity;
  // Each thing found is weighed by its kind's own setting where the owner chose one, else by the level; the message
  // goes the hardest way any of them does.
  final lv = _lex.levels[rules.level]!;
  var action = AutomodAction.allow;
  for (final x in reasons) {
    final a = rules.kinds[x.category] ??
        (x.severity >= lv.block
            ? AutomodAction.block
            : x.severity >= lv.hold
                ? AutomodAction.hold
                : AutomodAction.allow);
    if (a.index > action.index) action = a;
  }
  return AutomodVerdict(action, severity, List.unmodifiable(reasons));
}

/// Whether [name] is one to show under [rules].
AutomodNameVerdict automodCheckName(String name, [AutomodRules rules = AutomodRules.defaults]) {
  const fine = AutomodNameVerdict(true, null, null);
  if (rules.level == AutomodLevel.off || !rules.names) return fine;
  final v = _nameChecked(_read(name), rules);
  return v.ok && name.contains('\u202e') ? _nameChecked(_read(name, true), rules) : v;
}

AutomodNameVerdict _nameChecked(_Read r, AutomodRules rules) {
  const fine = AutomodNameVerdict(true, null, null);
  if (r.tokens.isEmpty) return fine;
  // The name's words each way they read, and all of them run together.
  final forms = <_Form>[];
  void addForm(_Form f) {
    if (f.s.isEmpty) return;
    for (final g in forms) {
      if (g.s == f.s && g.min <= f.min) return;
    }
    forms.add(f);
  }

  // A word an allowed phrase cleared ("maine coon") is left out, as in a message.
  for (final w in [...r.tokens, ...?r.alt, ...r.linked]) {
    if (w.cleared) continue;
    for (final f in w.forms) {
      addForm(f);
    }
  }
  final kept = [for (final w in r.tokens) if (!w.cleared) w];
  _Form firstWhere(_Word w, bool Function(int k, _Form f) test) {
    for (var k = 0; k < w.forms.length; k++) {
      if (test(k, w.forms[k])) return w.forms[k];
    }
    return w.forms[0];
  }

  addForm(_Form(kept.map((w) => w.forms[0].s).join(), 1));
  addForm(_Form(kept.map((w) => firstWhere(w, (k, f) => f.min <= 1 && k > 0).s).join(), 1));
  addForm(_Form(kept.map((w) => firstWhere(w, (k, f) => f.min == 3).s).join(), 3));
  final firsts = {for (final f in forms) f.first};
  final starry = forms.any((f) => f.star);
  bool hit(_Ready x) {
    final s = x.s > 1 ? x.s : 1;
    final flat = x.flat;
    if (x.n == 'sub' && flat.cps.length >= 4) {
      return forms.any((f) =>
          f.min <= s &&
          (f.min < 4 ? _holds(f, flat.runs) || (x.s >= 3 && _starredInside(f, flat)) : _isWord(f, flat, x.sx)));
    }
    if (!firsts.contains(flat.cps[0]) && !starry) return false;
    return forms.any((f) => f.min <= s && (_isWord(f, flat, x.sx) || (x.s >= 3 && _starred(f, flat))));
  }

  for (final x in _ready) {
    if (rules.kinds[x.c] == AutomodAction.allow) continue;
    if (x.n != null && !x.t.contains('{') && hit(x)) return AutomodNameVerdict(false, x.c, _hidden(x.flat.s));
    if (x.s >= 4 && x.pattern != null) {
      for (final f in forms) {
        if (f.min <= x.s && _gluedPhrase(f.cps, x, true)) return AutomodNameVerdict(false, x.c, _hidden(f.s));
      }
    }
  }
  for (final w in rules.block) {
    final flat = _read(w).tokens.map((x) => x.forms[0].s).join();
    if (flat.isEmpty) continue;
    final runs = _runsOf(flat);
    if (forms.any((f) => _holds(f, runs))) return AutomodNameVerdict(false, 'custom', _hidden(flat));
  }
  return fine;
}

/// What a name not fit to show is shown as: "Member" and the first four characters of the id.
String automodStandIn(String id) => 'Member ${String.fromCharCodes(id.runes.take(4))}';
