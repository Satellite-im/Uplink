// Notes' row in Messages draws the note itself as Markdown, a few lines of it, as Ghost.md's note card does (Matt,
// 2026-12-09: "show a markdown preview on the notes pill, it can be a bit larger like the ghost notes preview").
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/notes/notes_doc.dart';
import 'package:ghost_messaging/notes_to_self.dart';
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/ui/conversations.dart';
import 'package:glacier/glacier.dart';
import 'package:uplink_notes/uplink_notes.dart' show MarkdownView;

import 'support/list_harness.dart';

class _Port implements NotesPort {
  String kept = '';
  @override
  String read() => kept;
  @override
  void write(String json) => kept = json;
  @override
  Future<bool> send(Map<String, Object?> body, {required bool keep}) async => true;
  @override
  int now() => 1000;
}

Conversation _notesRow({String snippet = 'an old thought'}) => Conversation(
  id: 7,
  date: DateTime(2026, 12, 9, 9),
  people: const [Person(address: notesAddress, name: 'Notes')],
  snippet: snippet,
  unread: false,
  error: false,
  archived: false,
  pinned: true,
  encrypted: true,
);

Conversation _samRow() => Conversation(
  id: 8,
  date: DateTime(2026, 12, 9, 8),
  people: const [Person(address: '@sam', name: 'Sam')],
  snippet: '# not a heading here',
  unread: true,
  error: false,
  archived: false,
  encrypted: true,
);

const _sample = '''# Trip to Lisbon

Flights **booked** for the 14th. Ask *Sam* about the hotel.

## To pack
- [x] passport
- [ ] charger
- [ ] the good camera

> Pastéis de nata at Manteigaria.
''';

/// The two rows in a list, as Messages has them, on a [size] window.
Future<void> _pump(
  WidgetTester tester,
  TokenSheet sheet, {
  required NotesDoc? doc,
  VoidCallback? onNotes,
  Size size = const Size(412, 892),
  bool dark = false,
  bool wide = false,
  TextDirection direction = TextDirection.ltr,
}) async {
  final state = AppState()..setTheme(dark ? 'dark' : 'light');
  tester.view.physicalSize = size * 2.0;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AppScope(
    state: state,
    child: WidgetsApp(
      color: const Color(0xFF4F5BD5),
      debugShowCheckedModeBanner: false,
      pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
      builder: (context, child) => Directionality(
        textDirection: direction,
        child: GlacierTheme(
          sheet: sheet,
          attrs: ghostAttrs(state, wide ? 'desktop' : 'mobile'),
          typography: ghostTypography('noto'),
          child: InkOverrides(child: GlacierToastProvider(child: child!)),
        ),
      ),
      home: Builder(
        builder: (context) => ColoredBox(
          color: context.tokens.color('glacier-bg'),
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              // A computer's sidebar is this wide; a phone's list is the screen.
              width: wide ? 340 : size.width,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(height: 24),
                ConversationRow(key: const ValueKey('notes'), conversation: _notesRow(), notes: doc, onPress: onNotes ?? () {}, onLongPress: () {}),
                ConversationRow(key: const ValueKey('sam'), conversation: _samRow(), notes: doc, onPress: () {}, onLongPress: () {}),
              ]),
            ),
          ),
        ),
      ),
    ),
  ));
  await settle(tester);
}

/// What a screen reader is told of the row's preview.
String _said(WidgetTester tester, Finder row) => tester
    .widget<Semantics>(find.descendant(of: row, matching: find.ancestor(of: find.byType(MarkdownView), matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.label != null))).first)
    .properties
    .label!;

void main() {
  testWidgets('Notes\' row draws the note as Markdown, clipped to a few lines, and a press on it still opens Notes', (tester) async {
    final sheet = await loadSheet(tester);
    final doc = NotesDoc(_Port())..edited(_sample);
    var opened = 0;
    await _pump(tester, sheet, doc: doc, onNotes: () => opened++);

    final notes = find.byKey(const ValueKey('notes'));
    final peek = find.descendant(of: notes, matching: find.byType(MarkdownView));
    expect(peek, findsOneWidget);
    expect(tester.widget<MarkdownView>(peek).markdown, _sample);
    expect(tester.widget<MarkdownView>(peek).lines, ConversationRow.notePeekLines);
    // Said without its marks; the old last words gone.
    expect(_said(tester, notes), startsWith('Trip to Lisbon Flights booked for the 14th. Ask Sam about the hotel. To pack passport charger'));
    expect(find.descendant(of: notes, matching: find.textContaining('an old thought', findRichText: true)), findsNothing);

    // Taller than a row of words, and held to its cap: the note goes on past it.
    final rowHeight = tester.getSize(notes).height, otherHeight = tester.getSize(find.byKey(const ValueKey('sam'))).height;
    expect(rowHeight, greaterThan(otherHeight + 20));
    final peekHeight = tester.getSize(peek).height;
    expect(peekHeight, lessThan(120));
    expect(peekHeight, greaterThan(50));

    // The preview takes no taps: a press on it is the row's.
    await tester.tap(peek, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(opened, 1);

    // Anyone else's row keeps its last words, as words.
    final sam = find.byKey(const ValueKey('sam'));
    expect(find.descendant(of: sam, matching: find.byType(MarkdownView)), findsNothing);
    expect(find.descendant(of: sam, matching: find.textContaining('# not a heading here', findRichText: true)), findsOneWidget);
    doc.flush();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the preview follows the note as it is written, and an empty note shows the last words', (tester) async {
    final sheet = await loadSheet(tester);
    final doc = NotesDoc(_Port());
    await _pump(tester, sheet, doc: doc);
    final notes = find.byKey(const ValueKey('notes'));
    expect(find.descendant(of: notes, matching: find.byType(MarkdownView)), findsNothing);
    expect(find.descendant(of: notes, matching: find.textContaining('an old thought', findRichText: true)), findsOneWidget);

    doc.edited('## Groceries\n- eggs');
    await settle(tester);
    final peek = find.descendant(of: notes, matching: find.byType(MarkdownView));
    expect(peek, findsOneWidget);
    expect(_said(tester, notes), 'Groceries eggs');
    doc.flush();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('right to left, the row is mirrored and the preview fills the words\' column beside the face', (tester) async {
    final sheet = await loadSheet(tester);
    final doc = NotesDoc(_Port())..edited('# Trip\n\nshort');
    await _pump(tester, sheet, doc: doc, direction: TextDirection.rtl);
    final notes = find.byKey(const ValueKey('notes'));
    final peek = tester.getRect(find.descendant(of: notes, matching: find.byType(MarkdownView)));
    final title = tester.getRect(find.descendant(of: notes, matching: find.text('Notes')));
    final row = tester.getRect(notes);
    // The face at the right edge, the name and the preview to its left, both starting from the same edge. (The
    // note's own lines read left to right, as on the Notes page: the editor draws every line so.)
    expect(row.right - title.right, greaterThan(60));
    expect((peek.right - title.right).abs(), lessThan(2));
    expect(peek.left - row.left, lessThan(40));
    doc.flush();
    await tester.pump(const Duration(seconds: 3));
  });

  test('the spoken words take off the Markdown\'s marks', () {
    expect(notePreviewWords('# Ideas\n\n- [x] **lamp**\n1. shade\n> quiet\n| a | b |\n| --- | --- |\n```dart\nx\n```'), 'Ideas lamp shade quiet | a | b | x');
    expect(notePreviewWords('word ' * 100), endsWith('…'));
    expect(notePreviewWords('word ' * 100).length, lessThanOrEqualTo(201));
  });

  testWidgets('Notes\' row keeps its last words while the note isn\'t kept here (a computer that follows its phone)', (tester) async {
    addTearDown(() => NotesDoc.readyForTest = null);
    NotesDoc.readyForTest = false;
    final sheet = await loadSheet(tester);
    await _pump(tester, sheet, doc: null);
    final notes = find.byKey(const ValueKey('notes'));
    expect(find.descendant(of: notes, matching: find.byType(MarkdownView)), findsNothing);
    expect(find.descendant(of: notes, matching: find.textContaining('an old thought', findRichText: true)), findsOneWidget);
  });

  // Drawn into test/shots/ with `--update-goldens`: a phone and a computer's sidebar, light and dark, and mirrored.
  for (final (wide, size) in [(false, const Size(412, 360)), (true, const Size(520, 360))]) {
    for (final dark in [false, true]) {
      for (final rtl in [false, true]) {
        testWidgets('Notes\' row drawn, ${wide ? 'wide' : 'phone'} ${dark ? 'dark' : 'light'}${rtl ? ' rtl' : ''}', (tester) async {
          if (!autoUpdateGoldenFiles) return;
          await tester.runAsync(_fonts);
          final sheet = await loadSheet(tester);
          final doc = NotesDoc(_Port())..edited(_sample);
          await _pump(tester, sheet, doc: doc, size: size, dark: dark, wide: wide, direction: rtl ? TextDirection.rtl : TextDirection.ltr);
          await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/notes-row-${wide ? 'wide' : 'phone'}-${dark ? 'dark' : 'light'}${rtl ? '-rtl' : ''}.png'));
          doc.flush();
          await tester.pump(const Duration(seconds: 3));
        });
      }
    }
  }
}

Future<void> _fonts() async {
  for (final (name, file) in [('Inter Variable', 'assets/fonts/InterVariable-latin.ttf'), ('JetBrains Mono Variable', 'assets/fonts/JetBrainsMonoVariable-latin.ttf'), ('Arimo', 'assets/fonts/ArimoVariable.ttf'), ('Ghost Emoji Noto', 'assets/emoji/NotoColor.ttf')]) {
    await (FontLoader(name)..addFont(File(file).readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)))).load();
  }
}
