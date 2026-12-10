import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glacier/glacier.dart' show GlacierContext;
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
    expect(find.byType(TypingQuill), findsOneWidget, reason: 'a quill writes beside the words');
    await h.again(tester, 'typing-line-on');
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

  // The quill (Matt, 2026-12-09: "Add feather quill writing animation while someone is typing like claude has.").
  QuillPainter quill(WidgetTester tester) => tester.widget<CustomPaint>(find.descendant(of: find.byType(TypingQuill), matching: find.byType(CustomPaint))).painter! as QuillPainter;

  Future<Widget> typingIn(WidgetTester tester, Typing typing, {TextDirection? direction}) async {
    final line = Align(alignment: Alignment.bottomCenter, child: TypingLine(chat: 'friend:@maya', typing: typing, nameOf: (_) => 'Maya'));
    return GhostPage(title: 'Maya', body: direction == null ? line : Directionality(textDirection: direction, child: line));
  }

  testWidgets('a quill writes where the dots were: it moves on, writes its stroke and starts again, in the dots\' room', (tester) async {
    final h = await SpaceHarness.load(tester);
    final typing = Typing();
    typing.heard('friend:@maya', 'x', on: true);
    await h.shoot(tester, await typingIn(tester, typing), 'typing-quill');
    expect(find.byType(TypingQuill), findsOneWidget);
    final box = tester.getSize(find.byType(TypingQuill));
    expect(box.width, TypingQuill.width, reason: 'as wide as the three dots were, so the words do not move');
    expect(box.height, tester.element(find.byType(TypingQuill)).tokens.fontSize('xs'), reason: 'as tall as the words');
    expect(box.height, lessThanOrEqualTo(tester.getSize(find.text('Maya is typing…')).height), reason: 'and no taller, so the line does not grow');
    final seen = <double>{};
    for (var i = 0; i < 8; i++) {
      seen.add(quill(tester).progress);
      await tester.pump(TypingQuill.beat ~/ 8);
    }
    expect(seen, hasLength(8), reason: 'it animates');
    expect(QuillPainter.at(0.05).s, lessThan(QuillPainter.at(0.4).s), reason: 'the nib runs along the line as it writes');
    expect(QuillPainter.at(QuillPainter.writes).s, closeTo(1, 0.01));
    expect(QuillPainter.at(0.99).s, lessThan(0.05), reason: 'and is back at the start to write again');
    expect(QuillPainter.at(0.99).fade, lessThan(0.05), reason: 'the stroke faded as it went back');
    typing.clear();
  });

  testWidgets('with motion turned down the quill rests at the end of its stroke and does not move', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final h = await SpaceHarness.load(tester);
    final typing = Typing();
    typing.heard('friend:@maya', 'x', on: true);
    await h.shoot(tester, await typingIn(tester, typing), 'typing-quill-still');
    expect(quill(tester).progress, QuillPainter.rest);
    await tester.pump(const Duration(milliseconds: 700));
    expect(quill(tester).progress, QuillPainter.rest, reason: 'still');
    typing.clear();
  });

  testWidgets('mirrored, the quill writes from right to left at the line\'s right', (tester) async {
    final h = await SpaceHarness.load(tester);
    final typing = Typing();
    typing.heard('friend:@maya', 'x', on: true);
    for (final direction in TextDirection.values) {
      await h.shoot(tester, await typingIn(tester, typing, direction: direction), 'typing-quill-${direction.name}');
      final rtl = direction == TextDirection.rtl;
      expect(quill(tester).rtl, rtl);
      final q = tester.getRect(find.byType(TypingQuill)), words = tester.getRect(find.text('Maya is typing…'));
      expect(rtl ? q.left > words.right : q.right < words.left, isTrue, reason: 'at the line\'s start, before the words');
    }
    // As drawn: the mirrored picture is the other one turned about, so its nib starts at the right and runs left.
    const size = Size(TypingQuill.width * 4, 12.0 * 4);
    Future<(ByteData, int)> draw(bool rtl) async {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec)..scale(4);
      QuillPainter(progress: 0.3, color: const Color(0xFF000000), rtl: rtl).paint(canvas, size / 4);
      final image = await rec.endRecording().toImage(size.width.ceil(), size.height.ceil());
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      if (Platform.environment['QUILL_KEEP'] case final dir?) {
        File('$dir/quill-${rtl ? 'rtl' : 'ltr'}.png').writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      }
      return (bytes, image.width);
    }

    late (ByteData, int) ltr, rtl;
    await tester.runAsync(() async {
      ltr = await draw(false);
      rtl = await draw(true);
    });
    final w = ltr.$2, high = size.height.ceil();
    int alpha(ByteData b, int x, int y) => b.getUint8((y * w + x) * 4 + 3);
    var inked = 0, differ = 0;
    for (var y = 0; y < high; y++) {
      for (var x = 0; x < w; x++) {
        final a = alpha(ltr.$1, x, y);
        if (a > 40) inked++;
        if ((a - alpha(rtl.$1, w - 1 - x, y)).abs() > 40) differ++;
      }
    }
    expect(inked, greaterThan(40), reason: 'something is drawn');
    expect(differ, lessThan(inked ~/ 20), reason: 'mirrored, dot for dot');
    // The stroke written so far begins at the line's start: the left read left to right, the right mirrored.
    final begin = QuillPainter.along(0, size / 4) * 4;
    expect(alpha(ltr.$1, begin.dx.round(), begin.dy.round()), greaterThan(0), reason: 'the stroke begins at the left');
    expect(alpha(rtl.$1, w - 1 - begin.dx.round(), begin.dy.round()), greaterThan(0), reason: 'and, mirrored, at the right');
    expect(alpha(ltr.$1, w - 1 - begin.dx.round(), begin.dy.round()), 0, reason: 'nothing written at the far end yet');
    typing.clear();
  });
}
