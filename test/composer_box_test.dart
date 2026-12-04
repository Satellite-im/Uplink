import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/ui/common.dart';
import 'package:ghost_messaging/ui/composer_box.dart';

import 'support/list_harness.dart';

class _Box extends StatelessWidget {
  const _Box({required this.typing});
  final bool typing;

  @override
  Widget build(BuildContext context) {
    final send = IconTap(icon: Lucide.arrowUp, label: 'Send', filled: true, size: 16, box: 36, onPressed: typing ? () {} : null);
    final mic = IconTap(icon: Lucide.mic, label: 'Mic', size: 19, box: 36, onPressed: () {});
    return Align(
      alignment: Alignment.bottomCenter,
      child: ComposerBox(
        typing: typing,
        plus: IconTap(icon: Lucide.plus, label: 'Plus', size: 19, box: 36, onPressed: () {}),
        ends: [typing ? send : mic],
        below: [mic, send],
        field: SizedBox(height: 36, child: Text(typing ? 'On my way' : '')),
      ),
    );
  }
}

/// The composer's buttons stay on the words' line as typing starts, the box keeping its height (GMFB-108).
void main() {
  // GMFB-90 (Matt, Mac 0.13.4): "Right now shift enter sends a message but it should newline the text".
  testWidgets('Shift+Enter in a composer puts a new line where the caret is, and never sends', (tester) async {
    final c = TextEditingController(text: 'onetwo');
    final focus = FocusNode();
    var sent = 0;
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: ComposerNewLine(
        controller: c,
        child: EditableText(controller: c, focusNode: focus, style: const TextStyle(), cursorColor: const Color(0xFF000000), backgroundCursorColor: const Color(0xFF888888), maxLines: 6, onSubmitted: (_) => sent++),
      ),
    ));
    focus.requestFocus();
    await tester.pump();
    c.selection = const TextSelection.collapsed(offset: 3);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(c.text, 'one\ntwo');
    expect(c.selection, const TextSelection.collapsed(offset: 4));
    expect(sent, 0);
    // Enter alone is left to the field.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(c.text, 'one\ntwo');
    focus.dispose();
  });

  testWidgets('as typing starts the + only goes down: its left edge stays where it was every frame', (tester) async {
    final sheet = await loadSheet(tester);
    Future<void> show(bool typing) => pumpScreen(tester, sheet, _Box(typing: typing), AppState());
    await show(false);
    await tester.pump(const Duration(milliseconds: 400));
    final plus = find.byWidgetPredicate((w) => w is IconTap && w.label == 'Plus');
    final start = tester.getTopLeft(plus);
    final boxTop = tester.getTopLeft(find.byType(ComposerBox)).dy;
    await show(true);
    final path = <Offset>[];
    final sends = <Offset>[];
    final send = find.byWidgetPredicate((w) => w is IconTap && w.label == 'Send');
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 25));
      path.add(tester.getTopLeft(plus));
      // Send, where it is drawn this frame: its right edge stays on the box's right edge as it comes in.
      for (final e in send.evaluate()) {
        final box = e.renderObject as RenderBox;
        sends.add(box.localToGlobal(box.size.bottomRight(Offset.zero)));
      }
    }
    final right = tester.getTopRight(find.byType(ComposerBox)).dx;
    for (final s in sends) {
      expect(s.dx, closeTo(right - 4 - 4, 6), reason: 'Send keeps to the right edge: it never slides in sideways');
    }
    for (final p in path) {
      expect(p.dx, closeTo(start.dx, 0.01), reason: 'sideways it never moves');
      // Held at the page's foot, the box grows upward: the + stays on the bottom line every frame while the words rise
      // above it (the old composer shrank it out of the words' line and faded a new one in from above).
      expect(p.dy, closeTo(start.dy, 0.5), reason: 'it never leaves the bottom line');
      expect(plus, findsOneWidget);
    }
    // GMFB-108 (tintin): "message box scales weirdly when you start typing". The box keeps its height and the
    // buttons stay on the words' line; the words keep their place after the + and stop short of the buttons.
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getTopLeft(find.byType(ComposerBox)).dy, closeTo(boxTop, 0.5), reason: 'the box didn\'t grow');
    expect(path.last.dy, closeTo(start.dy, 0.5), reason: 'held to the bottom corner');
    final words = tester.getRect(find.text('On my way'));
    expect(words.left, greaterThanOrEqualTo(start.dx + 36), reason: 'the words start after the +');
    final mic = tester.getTopLeft(find.byWidgetPredicate((w) => w is IconTap && w.label == 'Mic')).dx;
    expect(words.right, lessThanOrEqualTo(mic + 0.5), reason: 'and leave the buttons their room');
    expect(tester.getCenter(find.byWidgetPredicate((w) => w is IconTap && w.label == 'Mic')).dy, closeTo(tester.getCenter(plus).dy, 0.5), reason: 'all on one line');
    await tester.pumpWidget(const SizedBox());
  });
}
