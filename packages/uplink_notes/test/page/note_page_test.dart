import 'package:flutter/widgets.dart' hide Decoration;
import 'package:flutter_test/flutter_test.dart';
import 'package:glacier/glacier.dart';
import 'package:uplink_notes/src/editor/band/style_items.dart' show formatBarTools;
import 'package:uplink_notes/src/editor/editor.dart';
import 'package:uplink_notes/src/editor/view/editor_view.dart';
import 'package:uplink_notes/src/editor/view/text_panel.dart' show textPanels;
import 'package:uplink_notes/src/note/format_bar.dart';
import 'package:uplink_notes/src/page/note_page.dart';

import '../support/ghost_app.dart' show loadAppSheet;
import '../support/render.dart';

/// Uplink's note page (lib/src/page/note_page.dart): words from another device put in without being a step of the
/// undo, at once where the host asks, the placeholder it is given, the host's words for what the page shows, and the
/// look of a root that says nothing of the note's face or the code's colours.
void main() {
  setUpAll(loadAppFonts);

  /// A host that holds the note's words and hands them to the page, as the app's Notes screen does.
  Future<({EditorView view, NotePageState page, void Function(String) set})> pumpPage(WidgetTester tester, {String text = '', String placeholder = 'Write something.', String Function(String)? words, Size size = const Size(390, 844), AppPreferences prefs = const AppPreferences(theme: 'light')}) async {
    final key = GlobalKey<NotePageState>();
    EditorView? view;
    late StateSetter setHost;
    var held = text;
    await pumpApp(
      tester,
      size: size,
      prefs: prefs,
      home: StatefulBuilder(
        builder: (context, setState) {
          setHost = setState;
          return NotePage(key: key, text: held, onChange: (words) => held = words, placeholder: placeholder, words: words, onView: (one) => view = one);
        },
      ),
    );
    await tester.pump();
    return (view: view!, page: key.currentState!, set: (String words) => setHost(() => held = words));
  }

  Future<void> away(WidgetTester tester) async {
    debugDisableShadows = true;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  void type(EditorView view, int at, String words) =>
      view.dispatch(TransactionSpec(changes: ChangeSpec(from: at, insert: words), selection: EditorSelection.single(at + words.length), userEvent: 'input.type'));

  testWidgets("another device's words are not a step of the undo; what was typed here still is", (tester) async {
    final page = await pumpPage(tester, text: 'one\n');
    type(page.view, 4, 'two');
    expect(page.view.state.doc.toString(), 'one\ntwo');
    // Another device's line, handed in by the host after the history's grouping time.
    await tester.pump(const Duration(seconds: 2));
    page.set('zero\none\ntwo');
    await tester.pump();
    expect(page.view.state.doc.toString(), 'zero\none\ntwo');
    // Undo takes back the typing, and leaves the other device's line.
    expect(undo(page.view), isTrue);
    expect(page.view.state.doc.toString(), 'zero\none\n');
    expect(undo(page.view), isFalse);
    expect(page.view.state.doc.toString(), 'zero\none\n');
    await away(tester);
  });

  testWidgets('the words the editor opened with are brought in as no step of the undo', (tester) async {
    final page = await pumpPage(tester, text: 'kept');
    expect(page.view.state.doc.toString(), 'kept');
    expect(undo(page.view), isFalse);
    await away(tester);
  });

  testWidgets('show puts the words in at once, as the least change, keeping the caret, and is no step of the undo', (tester) async {
    final page = await pumpPage(tester, text: 'abc');
    type(page.view, 3, 'd');
    // The caret after "abcd"; another device puts a line in front, and the host hands it in before any build.
    page.page.show('new\nabcd');
    expect(page.view.state.doc.toString(), 'new\nabcd');
    expect(page.view.state.selection.main.head, 8);
    // A key pressed before the next frame is typed into those words, not over them.
    type(page.view, 8, 'e');
    expect(page.view.state.doc.toString(), 'new\nabcde');
    // The same again is nothing; and the build after, with the host's words as they are, changes nothing.
    page.page.show('new\nabcde');
    expect(page.view.state.doc.toString(), 'new\nabcde');
    page.set('new\nabcde');
    await tester.pump();
    expect(page.view.state.doc.toString(), 'new\nabcde');
    // Undo takes back the typing only.
    expect(undo(page.view), isTrue);
    expect(page.view.state.doc.toString(), 'new\nabc');
    await away(tester);
  });

  testWidgets("the editor shows the page's placeholder, and Ghost.md's own where it is given none", (tester) async {
    await pumpPage(tester, placeholder: 'Write anything. It is kept on all your devices.');
    expect(find.text('Write anything. It is kept on all your devices.'), findsOneWidget);
    expect(find.text('Write something.'), findsNothing);
    await away(tester);
    await pumpPage(tester, placeholder: '');
    expect(find.text('Write something.'), findsOneWidget);
    await away(tester);
  });

  testWidgets("the Format bar's words and hints are the host's", (tester) async {
    String words(String english) => '«$english»';
    final page = await pumpPage(tester, text: 'buy milk', words: words, size: const Size(900, 700));
    page.view.focus();
    await tester.pump();
    expect(find.byKey(FormatBar.pillKey), findsOneWidget);
    expect(find.bySemanticsLabel('«Format»'), findsOneWidget);
    for (final tool in formatBarTools()) {
      expect(find.bySemanticsLabel('«${tool.label}»'), findsOneWidget, reason: tool.label);
      expect(tester.getSemantics(find.bySemanticsLabel('«${tool.label}»')).hint, '«${tool.hint}»');
      expect(find.bySemanticsLabel(tool.label), findsNothing);
    }
    await away(tester);
  });

  testWidgets("the editor's own words are the host's too: a footnote's panel", (tester) async {
    String words(String english) => english == r'Footnote $' ? r'Fußnote $' : english == r'Nothing written under [^$] yet.' ? r'Noch nichts unter [^$].' : english;
    final page = await pumpPage(tester, text: 'See[^a].\n', words: words);
    expect(page.view.state.phrase(r'Footnote $', <Object?>['a']), 'Fußnote a');
    expect(page.view.state.phrase(r'Nothing written under [^$] yet.', <Object?>['a']), 'Noch nichts unter [^a].');
    expect(page.view.state.phrase('Formula'), 'Formula');
    expect(textPanels(page.view).value, isEmpty);
    await away(tester);
  });

  test('every phrase that goes through words is listed once', () {
    expect(notePagePhrases.toSet(), hasLength(notePagePhrases.length));
    for (final tool in formatBarTools()) {
      expect(notePagePhrases, containsAll(<String>[tool.label, tool.hint]));
    }
    expect(notePagePhrases, containsAll(<String>['Format', 'Add image', 'Add to this line', 'Selection deleted', r'Footnote $']));
  });

  testWidgets('under a root that names no note face and no code colours, code is coloured and the note face is not a coding face', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final sheet = await tester.runAsync(() => loadAppSheet());
    EditorView? view;
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) => PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
        builder: (context, child) => GlacierTheme(sheet: sheet!, attrs: const <String, String>{'theme': 'light'}, child: child!),
        home: NotePage(text: '```js\nconst a = "b";\n```\n', onChange: (_) {}, onView: (one) => view = one),
      ),
    );
    await tester.pump();
    await tester.pump();
    final env = view!.look!.env;
    expect(env.t.attrs.containsKey('note-font'), isFalse);
    expect(env.t.attrs.containsKey('code-light'), isFalse);
    expect(env.codingFace, isFalse);
    expect(env.code.name, 'pastel');
    // Coloured: a keyword and a string each in a colour of their own, not the words' ink.
    expect(env.code.color('keyword'), isNot(env.code.color('fg')));
    expect(env.code.color('string'), isNot(env.code.color('fg')));
    expect(env.code.color('keyword'), isNot(env.code.color('string')));
    // In a coloured theme a keyword keeps the words' weight (ink's bolds them).
    expect(env.code.keywordWeight, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets("under Ghost.md's root, which names them, they are as it names them", (tester) async {
    final page = await pumpPage(tester, text: '```js\nconst a = 1;\n```\n');
    final env = page.view.look!.env;
    expect(env.t.attrs['note-font'], 'maple');
    expect(env.codingFace, isTrue);
    expect(env.code.name, 'pastel');
    await away(tester);
    final other = await pumpPage(tester, text: '```js\nconst a = 1;\n```\n', prefs: const AppPreferences(theme: 'light', code: 'ink', noteFace: 'inter'));
    expect(other.view.look!.env.codingFace, isFalse);
    expect(other.view.look!.env.code.name, 'ink');
    expect(other.view.look!.env.code.keywordWeight, isNotNull);
    await away(tester);
  });
}
