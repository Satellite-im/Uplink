import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glacier/glacier.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_type.dart' show pageText;
import 'package:ghost_messaging/ui/flat_line.dart';
import 'package:ghost_messaging/ui/name_tags.dart' show NameTag;

import 'support/list_harness.dart';
import 'support/space_call_harness.dart';

/// The name over a channel's line wears its sender's name effect (Matt, 2026-11-25: "the "you" should say my username
/// and show my selected text effect").
void main() {
  Widget line(String effect, {String name = 'matt', String plate = '', String says = 'And we need you to QA'}) => FlatLine(
        name: name,
        at: DateTime(2026, 11, 25, 14, 30),
        first: true,
        face: (size) => ClipOval(key: ValueKey('face-$name'), child: ColoredBox(color: const Color(0xFF8A7F96), child: SizedBox.square(dimension: size))),
        nameEffect: effect,
        nameplate: plate,
        body: (context, maxWidth) => Text(says, style: pageText(context.tokens, context.tokens.fontSize('md'), color: context.tokens.color('app-ink'))),
      );

  testWidgets('a name effect is drawn in the name\'s letters; none leaves the name plain', (tester) async {
    final sheet = await loadSheet(tester);
    final state = AppState();
    await pumpScreen(tester, sheet, line('spectral-glow'), state);
    expect(find.text('matt'), findsOneWidget);
    expect(find.byKey(const ValueKey('name-spectral-glow')), findsOneWidget);

    await pumpScreen(tester, sheet, line(''), state);
    expect(find.text('matt'), findsOneWidget);
    expect(find.byKey(const ValueKey('name-spectral-glow')), findsNothing);
  });

  // Matt, 2026-12-02: "The plate should also show in spaces chats".
  testWidgets('a nameplate is drawn behind the name in place of its name effect; one this build hasn\'t got leaves the name effect', (tester) async {
    final h = await SpaceHarness.load(tester);
    for (final dark in [false, true]) {
      await h.shoot(
        tester,
        Builder(
          builder: (context) => ColoredBox(
            color: context.tokens.color('glacier-bg'),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              line('spectral-glow', name: 'Maya Chen', plate: 'galaxy-5-prismatic-uplink', says: 'Anyone up for a round tonight?'),
              line('', name: 'Sam Rivera', plate: 'galaxy-3-moonfae-filigree', says: 'I\'m in after dinner.'),
              line('', name: 'Jo', plate: 'squiggle', says: 'Same'),
              line('', name: 'Kai Wu', plate: 'brackets', says: 'Count me in.'),
              line('spectral-glow', name: 'Ben Ortiz', plate: 'from-a-newer-build', says: 'Late but coming'),
            ]),
          ),
        ),
        'space-chat-nameplates',
        dark: dark,
      );
    }
    expect(find.byType(NameTag), findsNWidgets(4));
    expect(find.byKey(const ValueKey('flat-line-plate')), findsNWidgets(4));
    expect(find.byKey(const ValueKey('name-spectral-glow')), findsOneWidget, reason: 'Ben\'s plate is unknown here: his name effect');

    // Matt, 2026-12-03: "shrink the nameplate just a bit and also add a bit more padding justify it to the left more so
    // the wings can almost cut into the profile picture"; then "let's draw it a bit smaller still").
    Rect plateOf(String name) => tester.getRect(find.descendant(of: find.ancestor(of: find.byKey(ValueKey('face-$name')), matching: find.byType(FlatLine)), matching: find.byKey(const ValueKey('flat-line-plate'))));
    Rect faceOf(String name) => tester.getRect(find.byKey(ValueKey('face-$name')));
    Rect saysOf(String says) => tester.getRect(find.text(says));
    for (final (name, says) in [('Maya Chen', 'Anyone up for a round tonight?'), ('Sam Rivera', 'I\'m in after dinner.')]) {
      final plate = plateOf(name), face = faceOf(name), words = saysOf(says);
      expect(plate.left, lessThan(words.left - 6), reason: '$name\'s wings hang out past the words\' column');
      expect(plate.left - face.right, inInclusiveRange(0, 3), reason: '$name\'s wings stop just short of the face');
      expect(words.top - plate.bottom, greaterThanOrEqualTo(8), reason: 'room under $name\'s plate for what it draws below its box');
    }
    for (final (name, says) in [('Jo', 'Same'), ('Kai Wu', 'Count me in.')]) {
      expect(plateOf(name).left, moreOrLessEquals(saysOf(says).left), reason: '$name\'s plate has no wings: it starts where the words do');
    }
    await tester.pumpWidget(const SizedBox());
  });
}
