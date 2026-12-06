import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glacier/glacier.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_type.dart' show pageText;
import 'package:ghost_messaging/ui/flat_line.dart';
import 'package:ghost_messaging/ui/inbox_ui.dart' show InboxQuote;

import 'support/drawn_ink.dart';
import 'support/list_harness.dart';

/// The bar down the edge of a message that is quoted, and of one that mentions you, is on the side its words start
/// from, whichever way round the app is drawn. Arabic, Hebrew, Persian and Urdu draw it mirrored (lib/l10n/words.dart),
/// and each bar was kept on the left whatever the way round: there the words start at the right, so the bar stood at
/// the far end of what it marks, and the words began 3 nearer their edge than they do left to right, the bar's room
/// being left on the other side (Matt, 2026-12-04, asked whether to fix the message accent bars that stay on the left
/// when the app is mirrored: "Yes, fix them"). Each is drawn here both ways round and looked at dot by dot: a bar on
/// the side the words start from, none on the other, and the words as far from the bar's edge both ways.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// [child] alone on the page's ground, 300 wide in the middle of a phone's screen, drawn [direction].
  Widget alone(TextDirection direction, WidgetBuilder child) => Directionality(
        key: ValueKey(direction),
        textDirection: direction,
        child: Builder(builder: (context) => ColoredBox(color: context.tokens.color('glacier-bg'), child: Center(child: SizedBox(width: 300, child: child(context))))),
      );

  /// What [widget] draws its wash and its bar on: the box its decoration is painted in.
  /// A quote paints its own (QuoteGround, lib/ui/flat_line.dart): the box is its painter's.
  Rect boxOf(WidgetTester tester, Finder widget) {
    final quote = find.descendant(of: widget, matching: find.byType(QuoteGround), matchRoot: true);
    if (quote.evaluate().isNotEmpty) return tester.getRect(find.descendant(of: quote, matching: find.byType(CustomPaint)).first);
    return tester.getRect(find.descendant(of: widget, matching: find.byType(DecoratedBox)).first);
  }

  /// Whether [box] has a bar down its left edge and down its right, as drawn: a dot in the 3 at the edge that is not
  /// the colour of the dots just past them, half way down (where a corner's curve is not, and the words are further in).
  Future<({bool left, bool right})> bars(WidgetTester tester, Rect box) async {
    final drawn = await Drawn.of(tester, find.byType(WidgetsApp).evaluate().single);
    bool barred(double edge, double inward) => drawn.at(Offset(edge + inward * 1.5, box.center.dy)) != drawn.at(Offset(edge + inward * 4.5, box.center.dy));
    return (left: barred(box.left, 1), right: barred(box.right, -1));
  }

  /// [widget]'s bar is on the side its words start from, the left, or the right where the app is drawn right to left,
  /// with none on the other side; and [words] start [gap] in from that edge, the bar's 3 in it.
  Future<void> barWhereWordsStart(WidgetTester tester, Finder widget, TextDirection direction, {required Finder words, required double gap}) async {
    final box = boxOf(tester, widget);
    expect(box.width, 300, reason: '$direction: as wide as it is given');
    final got = await bars(tester, box);
    final onLeft = direction == TextDirection.ltr;
    expect(got.left, onLeft, reason: '$direction: ${onLeft ? 'a bar on its left, where the words start' : 'no bar on its left, where the words end'}');
    expect(got.right, !onLeft, reason: '$direction: ${onLeft ? 'no bar on its right, where the words end' : 'a bar on its right, where the words start'}');
    final said = tester.getRect(words);
    expect(onLeft ? said.left - box.left : box.right - said.right, moreOrLessEquals(gap, epsilon: 0.01), reason: '$direction: the words start as far from the bar\'s edge');
    expect(tester.takeException(), isNull, reason: '$direction');
  }

  testWidgets('a quoted message over a channel\'s line has its bar where its words start, mirrored too', (tester) async {
    final sheet = await loadSheet(tester);
    for (final direction in TextDirection.values) {
      await pumpScreen(tester, sheet, alone(direction, (context) => FlatQuote(who: 'Maya Chen', text: 'See you at 7', ink: context.tokens.color('app-ink'))), AppState());
      final t = tester.element(find.byType(FlatQuote)).tokens;
      await barWhereWordsStart(tester, find.byType(FlatQuote), direction, words: find.text('Maya Chen'), gap: 3 + t.space(2));
    }
  });

  testWidgets('a quoted message in a bubble has its bar where its words start, mirrored too', (tester) async {
    final sheet = await loadSheet(tester);
    for (final direction in TextDirection.values) {
      await pumpScreen(tester, sheet, alone(direction, (context) => InboxQuote(sender: 'Maya Chen', text: 'See you at 7', ink: context.tokens.color('app-ink'))), AppState());
      final t = tester.element(find.byType(InboxQuote)).tokens;
      await barWhereWordsStart(tester, find.byType(InboxQuote), direction, words: find.text('Maya Chen'), gap: 3 + t.space(2));
    }
  });

  testWidgets('a message that mentions you has its bar where its words start, mirrored too', (tester) async {
    final sheet = await loadSheet(tester);
    for (final direction in TextDirection.values) {
      await pumpScreen(
        tester,
        sheet,
        alone(
          direction,
          // A run's second message: no face, so the wash is bare by both its edges.
          (context) => FlatLine(
            name: 'Maya Chen',
            at: DateTime(2026, 12, 4, 14, 30),
            first: false,
            mentionsMe: true,
            face: (size) => SizedBox.square(dimension: size),
            body: (context, maxWidth) => Text('@matt are you in?', style: pageText(context.tokens, context.tokens.fontSize('md'), color: context.tokens.color('app-ink'))),
          ),
        ),
        AppState(),
      );
      final t = tester.element(find.byType(FlatLine)).tokens;
      // The bar, the wash's own room, and the gutter a run's first message has its face in.
      await barWhereWordsStart(tester, find.byType(FlatLine), direction, words: find.text('@matt are you in?'), gap: 3 + t.space(1) + FlatLine.faceSize(t) + t.space(3));
    }
  });
}
