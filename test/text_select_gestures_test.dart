// Words in a message box chosen with the mouse (GMFB-99, tintin, Windows 0.13.7: "if you are typing the message you
// can't select it (only with ctrl and arrows)"): a drag across them, and a double click for a word, in the field every
// circle's and space's composer uses (ComposerField) and in a bare EditableText wrapped as the others are.
import 'package:flutter/gestures.dart' show PointerDeviceKind, kPrimaryMouseButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/ui/composer_box.dart';
import 'package:ghost_messaging/ui/text_select_gestures.dart';

import 'support/list_harness.dart';

Future<void> _drag(WidgetTester tester, Offset from, Offset to) async {
  final g = await tester.startGesture(from, kind: PointerDeviceKind.mouse, buttons: kPrimaryMouseButton);
  await tester.pump();
  await g.moveTo(Offset.lerp(from, to, 0.5)!);
  await tester.pump();
  await g.moveTo(to);
  await tester.pump();
  await g.up();
  await tester.pumpAndSettle();
}

Future<void> _doubleClick(WidgetTester tester, Offset at) async {
  for (var i = 0; i < 2; i++) {
    final g = await tester.startGesture(at, kind: PointerDeviceKind.mouse, buttons: kPrimaryMouseButton);
    await g.up();
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a bare field wrapped in the gestures: a drag chooses the words it crosses, a double click a word', (tester) async {
    final c = TextEditingController(text: 'hello there friend');
    final focus = FocusNode();
    final key = GlobalKey<EditableTextState>();
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 400,
          child: TextSelectGestures(
            editableKey: key,
            child: EditableText(key: key, rendererIgnoresPointer: true, controller: c, focusNode: focus, style: const TextStyle(fontSize: 20), cursorColor: const Color(0xFF000000), backgroundCursorColor: const Color(0xFF888888), maxLines: 3),
          ),
        ),
      ),
    ));
    final box = tester.getRect(find.byType(EditableText));
    await _drag(tester, box.centerLeft + const Offset(2, 0), box.centerLeft + const Offset(150, 0));
    expect(c.selection.isCollapsed, isFalse, reason: 'the drag chose words');
    expect(c.selection.start, 0);
    expect(c.selection.end, greaterThan(3));

    // "there", a word in the middle.
    final there = tester.state<EditableTextState>(find.byType(EditableText)).renderEditable.getLocalRectForCaret(const TextPosition(offset: 8));
    await _doubleClick(tester, box.topLeft + there.center);
    expect(c.selection, const TextSelection(baseOffset: 6, extentOffset: 11));
  });

  testWidgets('the composer every circle and space writes in: a drag chooses its words', (tester) async {
    final c = TextEditingController(text: 'On my way home now');
    final focus = FocusNode();
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, Align(alignment: Alignment.topLeft, child: SizedBox(width: 420, child: ComposerField(controller: c, focusNode: focus, hint: 'Message', onSubmitted: () {}))), AppState(), platform: 'desktop');
    final box = tester.getRect(find.byType(EditableText));
    await _drag(tester, box.centerLeft + const Offset(2, 0), box.centerLeft + const Offset(120, 0));
    expect(c.selection.isCollapsed, isFalse);
    expect(c.selection.start, 0);
  });
}
