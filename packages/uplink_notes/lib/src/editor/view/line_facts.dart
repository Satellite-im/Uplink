/// What the editor's extensions read from a note's lines, each kept once for every line of a document (`LineFact`,
/// lib/editor/state/text.dart) and shared by whoever asks: the films' cards and the pictures both ask whether a
/// line is a film's, and it is read once.
///
/// The web app's extensions read the whole note again for each of these on every keystroke, which a browser's
/// compiled regular expressions carry and a phone's interpreted ones do not: typing in a note of twelve thousand
/// letters was a late frame for every letter. Kept with the tree, a keystroke reads the lines of the leaf it made.
///
/// Each reader asks something cheap first (whether the line has the few letters the thing is written with), so a
/// note's first reading is a search of each line and not a pattern put to it.
library;

import '../state/text.dart';
import '../syntax/language.dart' show InlineFormatSyntax, markdownLanguage;

// Uplink: Ghost.md's facts for films, places, pictures, board items and fences are left out with the pieces that
// read them; what the marks read is kept as it was.

final Map<String, LineFact<bool>> _delimited = <String, LineFact<bool>>{};

/// The lines with one of these formats' delimiters in them: the only lines a node of one of the formats can start
/// on, so a walk of the tree for such nodes need go only into what touches one of them ([touching]). One keeping
/// for each set of delimiters. Null where a format is named as one of Markdown's own nodes, which are written in
/// other ways: nothing can then be said from the delimiters.
LineFact<bool>? delimitedLines(Iterable<InlineFormatSyntax> formats) {
  final delimiters = <String>{};
  for (final format in formats) {
    if (format.delimiter.isEmpty || markdownLanguage.nodeTypes.any((type) => type.name == format.name)) return null;
    delimiters.add(format.delimiter);
  }
  if (delimiters.isEmpty) return null;
  final all = delimiters.toList()..sort();
  return _delimited[all.join('\u0000')] ??= LineFact<bool>((text) {
    for (final delimiter in all) {
      if (text.contains(delimiter)) return true;
    }
    return null;
  });
}

/// Whether a stretch of the document touches one of `lines`, which are in order: for a walk of the tree that need
/// only go into the nodes that do.
bool Function(int from, int to) touching<T>(List<FactLine<T>> lines) => (from, to) {
  var low = 0, high = lines.length;
  while (low < high) {
    final mid = (low + high) >> 1;
    if (lines[mid].to < from) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  return low < lines.length && lines[low].from <= to;
};
