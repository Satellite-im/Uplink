// editor/links.test.ts, case for case. Not ported: "reading the tasks on a board" (two cases), which is
// editor/markReads.ts and the boards, stages 9 and 5.
//
// Left out in Uplink's notes, which were not brought from Ghost.md (UPSTREAM.md): the item marks (`[notion](address)`
// at an item's end, drawn as a pill) and editor/linkCards.test.ts, the cards under a line that is only a link.
import 'package:flutter/gestures.dart' show PointerDeviceKind, PointerDownEvent;
import 'package:flutter/widgets.dart' hide Decoration;
import 'package:flutter_test/flutter_test.dart';
import 'package:uplink_notes/src/editor/editor.dart';
import 'package:uplink_notes/src/editor/media/inline_box.dart';
import 'package:uplink_notes/src/editor/media/links.dart';
import 'package:uplink_notes/src/editor/syntax/language.dart';
import 'package:uplink_notes/src/editor/view/base.dart';
import 'package:uplink_notes/src/editor/view/editor_view.dart';

import 'package:uplink_notes/src/editor/view/column.dart';
import '../../support/render.dart';
import 'support.dart';

const Key short = ValueKey<String>('cm-shortLink');

List<String> said(WidgetTester tester, Key key) => tester.widgetList<InlineWords>(find.byKey(key)).map((w) => w.text).toList();

void main() {
  setUpAll(loadAppFonts);

  group('an address under a look that hides its words', () {
    testWidgets('stays as it is, under the bar, where one outside it is shortened beside its words', (tester) async {
      // The short address is a widget, which sits beside a mark's span rather than in it, so under a redaction's
      // bar it showed in plain ink between two pieces of bar. The looks that hide their words are named through
      // `coveringLooks`, and an address under one is left whole.
      const bar = InlineFormat('Bar', '@@');
      const doc = '@@see [the plan](https://example.com/the/plan)@@ and [the rest](https://example.org/the/rest)';
      Future<void> draw(List<Extension> more) async {
        final view = EditorView(wholeDocument: true, state: EditorState.create(doc: doc, extensions: noteExtensions(formats: const <InlineFormatSyntax>[bar], more: more)));
        addTearDown(view.destroy);
        await pumpApp(tester, home: SingleChildScrollView(child: EditorColumn(view: view)));
        debugDisableShadows = true;
        await tester.pump();
      }

      await draw(<Extension>[shortLinks(), coveringLooks.of('Bar')]);
      expect(said(tester, short), <String>['example.org/the/rest']);
      expect(shownOf(tester, 0), contains('(https://example.com/the/plan)'));
      // With no look that hides its words, every address is shortened, as before.
      await tester.pumpWidget(const SizedBox.shrink());
      await draw(<Extension>[shortLinks()]);
      expect(find.byKey(short), findsNWidgets(2));
    });
  });

  group('a tap on an address (added here: the page opens no link from the words)', () {
    testWidgets('is handed to the caller, in a view that cannot be edited and in one that can, but not with the caret in it', (tester) async {
      final opened = <String>[];
      const doc = 'see https://example.com/a/long/path/here now';
      bool press(EditorView view, int pos) => view.eventHandlers.any((h) => h.mouseDown?.call(PointerDownEvent(position: view.coordsAtPos(pos)!.center, kind: PointerDeviceKind.touch), view) ?? false);
      var view = await pumpNote(tester, doc, more: <Extension>[shortLinks(onOpen: opened.add)], readOnly: true);
      expect(press(view, 1), isFalse);
      expect(press(view, 10), isTrue);
      expect(opened, <String>['https://example.com/a/long/path/here']);
      view = await pumpNote(tester, doc, more: <Extension>[shortLinks(onOpen: opened.add)]);
      expect(press(view, 10), isTrue);
      expect(opened, hasLength(2));
      // The caret elsewhere on its line, in a note that has the keyboard: the address is written out, and opens.
      view = await pumpNote(tester, doc, more: <Extension>[shortLinks(onOpen: opened.add)], caret: 1);
      expect(press(view, 10), isTrue);
      expect(opened, hasLength(3));
      // The caret in the address: it is being edited, and a press is the caret's.
      view = await pumpNote(tester, doc, more: <Extension>[shortLinks(onOpen: opened.add)], caret: 20);
      expect(press(view, 10), isFalse);
      expect(opened, hasLength(3));
    });
  });
}
