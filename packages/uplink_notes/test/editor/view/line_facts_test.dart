// What the editor's extensions read from a document through the facts its tree keeps (lib/editor/view/line_facts.dart
// and the readers beside each extension), held to the readers of the note's whole words they stand in for: the
// same items, boards, queries, footnotes, bookmark, noted marks, comments, counts under headings and tables, for
// notes made by chance of every awkward line, and for each of the hundreds of documents changes make of them (a
// document made by a change shares the tree's pieces with the one before, which is where a kept answer could go
// stale).
//
// In Uplink's notes the readers of what was not brought from Ghost.md are left out (UPSTREAM.md): its items and
// boards, queries, bookmark, comments and counts under headings, and the case of a film's line and a place's. The
// lines that make them are still among the awkward ones, as words.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:uplink_notes/src/editor/editor.dart';
import 'package:uplink_notes/src/editor/items/footnotes.dart';
import 'package:uplink_notes/src/editor/marks/mark_notes.dart';
import 'package:uplink_notes/src/editor/syntax/language.dart';
import 'package:uplink_notes/src/editor/tables/tables.dart';
import 'package:uplink_notes/src/editor/view/drawn_block.dart' show trackFocus;
import 'package:uplink_notes/src/editor/view/syntax_tree.dart';
import 'package:uplink_notes/src/plugins/marks.dart' show marks;

import '../../support/sample_note.dart';

/// Lines that are, or nearly are, each thing an extension looks for.
const List<String> awkward = <String>[
  '',
  'Plain words, with a price of \$4 and another of \$5.',
  '# A heading',
  '## Another #tagged',
  '   ### Deep, three spaces in',
  '- [ ] a to-do',
  '- [x] done ^done-one',
  '- [ ] 📅 2026-10-03',
  '* a bullet ^ship-page',
  '1. a step ^step [3/8]',
  '- [ ] linked [notion](https://notion.so/x) ^linked',
  '- an item §§ [github](https://github.com/a/b/issues/1) ^marked',
  'The deposit is four hundred. §§',
  'a§§b and §§',
  'see [[#^ship-page]] and [[#^nowhere]] and [[A note]] and [[Other#part]]',
  '![[A canvas]]',
  '  ![[Indented#frame]]  ',
  '```',
  '~~~',
  '````',
  '  ```dart',
  '```board',
  '```board height=18',
  '~~~~ Board',
  '```query',
  '~~~query height=20',
  '``` query show=board',
  '```query but not one',
  '```comments',
  '~~~comments',
  'To do: ship-page, done-one',
  'Done: step, nowhere',
  'from: notes #bug',
  'c1 @sam 2026-10-01T10:00:00Z',
  '  A comment\'s words.',
  'words[^c1] and ==washed==[^c1] more',
  '[^1]: A footnote said here.',
  '  [^sam]: Sam said so.',
  'marked[^1] and [^sam] and [^none]',
  '??a doubt??(Sam said 400) and ==the key==(green) and **bold**(not a note',
  '[Cais do Sodré, Lisbon](geo:38.7057,-9.1446)',
  '- [Roughly here](GEO:38.71,-9.14)',
  '> [A place](geo:91,0)',
  '[![video 0:12](image/poster.jpg)](video/film-1.mp4)',
  '> - [![video 1:02:03](image/p_2.jpg)](video/f2.mov) §§',
  '[![video](image/p.jpg)](video/film.avi)',
  '![a picture](image/one.png) and ![another](image/two.png)',
  '![voice 0:08](tape:1000-9000)',
  'https://example.com/a/page',
  '- [words](https://example.com/b)',
  '| a | b |',
  '| - | - |',
  '|---|:-:|',
  '| 1 | 2 |',
  'a | b',
  '- | -',
  ': a meaning',
  'Term',
  ':smile: and maths \$x^2\$ and H~2~O',
  '> [!NOTE] A callout',
  '> more of it',
  '---',
  'title: "A title"',
];

String chance(Random random, int lines) => <String>[for (var i = 0; i < lines; i++) awkward[random.nextInt(awkward.length)]].join('\n');

/// The tables as lib/editor/tables/tables.dart found them before: the whole tree walked.
List<(int, int)> tablesByWalk(EditorState state) {
  final found = <(int, int)>[];
  syntaxTree(state).iterate(
    enter: (node) {
      if (node.name != 'Table') return null;
      found.add((state.doc.lineAt(node.from).from, state.doc.lineAt(node.to).to));
      return false;
    },
  );
  return found;
}

void main() {
  final pattern = notePattern(marks)!;

  /// Everything read through the tree, against the same thing read from the words.
  void expectSame(EditorState state, String why) {
    final doc = state.doc;
    final text = doc.toString();
    expect(footnotesOf(doc), footnotesIn(text), reason: 'the footnotes ($why)');
    expect(notesOf(doc, pattern).toString(), notesIn(text, pattern).toString(), reason: 'the noted marks ($why)');
    // The tables: with no caret in the view, every table is drawn, each over its own lines.
    final drawn = <(int, int)>[];
    drawnTablesIn(state).between(0, doc.length, (from, to, value) {
      drawn.add((from, to));
      return null;
    });
    expect(drawn, tablesByWalk(state), reason: 'the tables ($why)');
  }

  EditorState stateOf(String text) => EditorState.create(
    doc: text,
    extensions: Extension.list(<Extension>[markdownSyntax(glyphMarkdown(marks)), trackFocus, drawnTables()]),
  );

  test('the sample note and notes made by chance read the same through the tree as from their words', () {
    expectSame(stateOf(sampleNoteBody), 'the sample note');
    expectSame(stateOf(''), 'an empty note');
    final random = Random(3);
    for (var round = 0; round < 120; round++) {
      expectSame(stateOf(chance(random, 1 + random.nextInt(90))), 'made by chance, $round');
    }
  });

  test('and so does every document changes make of one', () {
    final random = Random(5);
    var state = stateOf(chance(random, 300));
    expectSame(state, 'before any change');
    for (var round = 0; round < 200; round++) {
      final doc = state.doc;
      final from = random.nextInt(doc.length + 1);
      final to = min(doc.length, from + (random.nextInt(5) == 0 ? random.nextInt(120) : random.nextInt(3)));
      final insert = switch (random.nextInt(6)) {
        0 => '',
        1 => 'x',
        2 => '\n',
        3 => '`',
        4 => '\n${awkward[random.nextInt(awkward.length)]}\n',
        _ => chance(random, random.nextInt(12)),
      };
      state = state.update(TransactionSpec(changes: ChangeSpec(from: from, to: to, insert: insert))).state;
      expectSame(state, 'change $round: $from to $to, ${insert.length} letters in');
    }
  });
}
