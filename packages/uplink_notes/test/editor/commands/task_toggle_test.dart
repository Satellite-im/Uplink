// Tapping a to-do's box (lib/editor/commands/task_toggle.dart): `src/app/editor/taskToggle.test.ts`, case for case,
// but for a box that is also a board's card, and one that joins its list's board: boards were not brought to
// Uplink's notes (UPSTREAM.md), and the tick no longer settles their fences.
import 'package:flutter_test/flutter_test.dart';
import 'package:uplink_notes/src/editor/commands/task_toggle.dart';
import 'package:uplink_notes/src/editor/state/state.dart';

void main() {
  group('tapping a to-do box', () {
    test('finds the box on a to-do line, bulleted, numbered or indented, and nothing on other lines', () {
      final state = EditorState.create(doc: '- [ ] milk\n  * [x] eggs\n3. [X] bread\n- plain\n[ ] not a list');
      int line(int n) => state.doc.line(n).from;
      expect(boxAt(state, line(1)), (from: 2, to: 5, done: false));
      expect(boxAt(state, line(2) + 4)!.from, line(2) + 4);
      expect(boxAt(state, line(2) + 4)!.done, isTrue);
      expect(boxAt(state, line(3))!.from, line(3) + 3);
      expect(boxAt(state, line(3))!.done, isTrue);
      expect(boxAt(state, line(4)), isNull);
      expect(boxAt(state, line(5)), isNull);
    });

    test('finds no box where the editor draws none: brackets glued to the words, or a link whose words are "x"', () {
      // A tap on either used to write into the brackets, turning `[x](…)`'s words into a space.
      final state = EditorState.create(doc: '- [ ]milk\n- [x](https://example.com/x)\n- [ ]');
      int line(int n) => state.doc.line(n).from;
      expect(boxAt(state, line(1)), isNull);
      expect(boxAt(state, line(2)), isNull);
      // An empty to-do is still one, while its words are being typed.
      expect(boxAt(state, line(3))!.from, line(3) + 2);
      expect(boxAt(state, line(3))!.done, isFalse);
    });

    test('ticks an empty box and clears a ticked one, touching nothing else, as one edit', () {
      var state = EditorState.create(doc: '- [ ] milk [notion](https://notion.so/x) ^milk');
      final tr = toggleBox(state, boxAt(state, 0)!);
      expect(tr.isUserEvent('input'), isTrue);
      state = tr.state;
      expect(state.doc.toString(), '- [x] milk [notion](https://notion.so/x) ^milk');
      state = toggleBox(state, boxAt(state, 0)!).state;
      expect(state.doc.toString(), '- [ ] milk [notion](https://notion.so/x) ^milk');
      final upper = EditorState.create(doc: '- [X] done');
      expect(toggleBox(upper, boxAt(upper, 0)!).state.doc.toString(), '- [ ] done');
    });
  });
}
