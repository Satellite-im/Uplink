import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/typing.dart';
import 'package:ghost_messaging/ui/common.dart' show GhostPage;

import 'support/space_call_harness.dart';

// Who is typing (lib/typing.dart; Matt, 2026-11-30: "Add typing indicators next for all chats that show above the
// compose bar (if people are typing scoot the "writing as" over to the right then release"). The routes that carry it
// are tried in friends_test (a friend's chat) and hangout_test (a space's).

void main() {
  test('someone typing is believed for a few seconds without another word, off at once when they stop, and not at all when long held', () {
    var now = DateTime(2026, 11, 30, 12);
    final t = Typing(now: () => now);
    const chat = 'friend:@maya';
    t.heard(chat, 'maya', on: true, at: now.millisecondsSinceEpoch);
    expect(t.inChat(chat), ['maya']);
    now = now.add(Typing.life - const Duration(milliseconds: 1));
    expect(t.inChat(chat), ['maya']);
    now = now.add(const Duration(milliseconds: 2));
    expect(t.inChat(chat), isEmpty, reason: 'their app went away');
    t.heard(chat, 'maya', on: true);
    t.heard(chat, 'sam', on: true);
    expect(t.inChat(chat), ['maya', 'sam']);
    t.heard(chat, 'maya', on: false);
    expect(t.inChat(chat), ['sam']);
    expect(t.inChat('friend:@other'), isEmpty);
    // Said long ago (a relay held it, or their clock is far out): passed over.
    t.heard(chat, 'kai', on: true, at: now.subtract(const Duration(minutes: 2)).millisecondsSinceEpoch);
    expect(t.inChat(chat), ['sam']);
    t.clear();
  });

  test('this device says it is typing as words come, again every few seconds while they stay, and stopped once as the box empties', () {
    var now = DateTime(2026, 11, 30, 12);
    final said = <bool>[];
    final out = TypingOut(said.add, now: () => now);
    out.changed('h');
    out.changed('he');
    out.changed('hel');
    expect(said, [true], reason: 'once, not a word a keystroke');
    now = now.add(Typing.every);
    out.changed('hell');
    expect(said, [true, true]);
    out.changed('   ');
    out.changed('');
    expect(said, [true, true, false]);
    out.changed('again');
    out.dispose();
    expect(said, [true, true, false, true, false], reason: 'put away while typing: stopped');
  });

  test('in words: one, two, or several', () {
    expect(typingWords(['Maya']), 'Maya is typing…');
    expect(typingWords(['Maya', 'Sam']), 'Maya and Sam are typing…');
    expect(typingWords(['Maya', 'Sam', 'Kai']), 'Several people are typing…');
  });

  testWidgets('the line above the compose bar: who is typing at its start, and "Writing as" slid to its end while they do, then back', (tester) async {
    final h = await SpaceHarness.load(tester);
    final typing = Typing();
    const chat = 'room:friday';
    // As "Writing as" is drawn (lib/ui/circles/blend_ui.dart): a row aligned to the start of all the width it is given.
    const writingAs = Align(alignment: AlignmentDirectional.centerStart, child: SizedBox(key: ValueKey('writing-as'), width: 120, height: 20));
    await h.shoot(
      tester,
      GhostPage(
        title: 'Friday',
        body: Align(alignment: Alignment.bottomCenter, child: TypingLine(chat: chat, typing: typing, nameOf: (id) => id == 'm' ? 'Maya' : 'Sam', trailing: writingAs)),
      ),
      'typing-line',
    );
    final line = find.byType(TypingLine);
    double startOf(Finder f) => tester.getTopLeft(f).dx - tester.getTopLeft(line).dx;
    double endGap(Finder f) => tester.getTopRight(line).dx - tester.getTopRight(f).dx;
    expect(find.byKey(const ValueKey('typing-words')), findsNothing);
    expect(startOf(find.byKey(const ValueKey('writing-as'))), lessThan(10), reason: 'at the start while nobody types');

    typing.heard(chat, 'm', on: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Maya is typing…'), findsOneWidget);
    expect(endGap(find.byKey(const ValueKey('writing-as'))), lessThan(10), reason: 'slid to the end');
    // The words and the chip side by side, never over each other.
    expect(tester.getRect(find.byKey(const ValueKey('typing-words'))).right, lessThanOrEqualTo(tester.getRect(find.byKey(const ValueKey('writing-as'))).left));

    typing.heard(chat, 's', on: true);
    await tester.pump();
    expect(find.text('Maya and Sam are typing…'), findsOneWidget);

    typing
      ..heard(chat, 'm', on: false)
      ..heard(chat, 's', on: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('typing-words')), findsNothing);
    expect(startOf(find.byKey(const ValueKey('writing-as'))), lessThan(10), reason: 'and back');
    typing.clear();
  });

  testWidgets('the line leaves out your own id, so you never see yourself typing', (tester) async {
    final h = await SpaceHarness.load(tester);
    final typing = Typing();
    const chat = 'room:dss';
    const me = 'my-id';
    await h.shoot(tester, GhostPage(title: 'Ship', body: Align(alignment: Alignment.bottomCenter, child: TypingLine(chat: chat, typing: typing, me: me, nameOf: (id) => id == me ? 'You' : 'Maya'))), 'typing-me');
    typing.heard(chat, me, on: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('You is typing…'), findsNothing, reason: 'your own typing is not shown');
    expect(tester.getSize(find.byType(TypingLine)).height, 0);
    typing.heard(chat, 'other', on: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Maya is typing…'), findsOneWidget, reason: 'someone else still shows');
    typing.clear();
  });

  testWidgets('with nothing beside it and nobody typing, the line takes no room', (tester) async {
    final h = await SpaceHarness.load(tester);
    // The test's own clock, which its pumps move on.
    final typing = Typing(now: () => tester.binding.clock.now());
    await h.shoot(tester, GhostPage(title: 'Maya', body: Align(alignment: Alignment.bottomCenter, child: TypingLine(chat: 'friend:@maya', typing: typing, nameOf: (_) => 'Maya'))), 'typing-none');
    expect(tester.getSize(find.byType(TypingLine)).height, 0);
    typing.heard('friend:@maya', 'x', on: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getSize(find.byType(TypingLine)).height, greaterThan(10));
    // Gone on its own after a few seconds without another word.
    await tester.pump(Typing.life + const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getSize(find.byType(TypingLine)).height, 0);
  });
}
