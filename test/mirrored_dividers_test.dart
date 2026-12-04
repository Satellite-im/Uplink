import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/plugins/codes.dart';
import 'package:ghost_messaging/plugins/embeds.dart';
import 'package:ghost_messaging/plugins/plugin.dart';
import 'package:ghost_messaging/plugins/quiet.dart';
import 'package:ghost_messaging/plugins/registry.dart';
import 'package:ghost_messaging/plugins/settings.dart';
import 'package:ghost_messaging/plugins/spam.dart';
import 'package:ghost_messaging/ui/space_designs/telegram.dart';

import 'support/drawn_ink.dart';
import 'support/list_harness.dart';
import 'support/space_call_harness.dart';

/// The line between two panes side by side is drawn where they meet, whichever way round the app is drawn. Arabic,
/// Hebrew, Persian and Urdu draw it mirrored (lib/l10n/words.dart), and two panes kept their line on their left
/// whatever the way round: a call's docked chat and a plugin's page, each at the window's left there, had it at the
/// window's edge, with nothing between the pane and what is beside it (Matt, 2026-12-04, asked whether to fix the
/// divider lines that sit on the wrong edge when the app is mirrored: "Yes, fix them"). Each is drawn here both ways
/// round and looked at dot by dot: a line on the pane's side toward the other pane, none on its side at the
/// window's edge.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen')]).install());

  Finder key(String k) => find.byKey(ValueKey(k));

  /// Whether [pane] has a line down its left edge and down its right, as drawn: a dot at the edge that is not the
  /// colour of the dots a little way in, at [y] (a height where the pane is bare near its edges).
  Future<({bool left, bool right})> lines(WidgetTester tester, Finder pane, double y) async {
    final box = tester.getRect(pane);
    final drawn = await Drawn.of(tester, find.byType(WidgetsApp).evaluate().single);
    bool lined(double edge, double inward) => drawn.at(Offset(edge + inward * 0.25, y)) != drawn.at(Offset(edge + inward * 4, y));
    return (left: lined(box.left, 1), right: lined(box.right, -1));
  }

  /// [pane], which is at the window's end, has its line on its side toward the start, where it meets what is beside
  /// it, and none at the window's edge.
  Future<void> meets(WidgetTester tester, Finder pane, TextDirection direction, {required double y}) async {
    final got = await lines(tester, pane, y);
    // The side of the pane the other pane is on: its left, or its right where the app is drawn right to left.
    final otherOnLeft = direction == TextDirection.ltr;
    expect(got.left, otherOnLeft, reason: '$direction: ${otherOnLeft ? 'a line where the panes meet, on its left' : 'no line at the window\'s left edge'}');
    expect(got.right, !otherOnLeft, reason: '$direction: ${otherOnLeft ? 'no line at the window\'s right edge' : 'a line where the panes meet, on its right'}');
  }

  testWidgets('a call\'s docked chat has its line toward the call, mirrored too', (tester) async {
    final h = await SpaceHarness.load(tester);
    for (final direction in TextDirection.values) {
      await pumpScreen(tester, h.sheet, Directionality(key: ValueKey(direction), textDirection: direction, child: TelegramCall(call: h.call())), AppState(), size: SpaceHarness.computer, platform: 'desktop');
      final chat = key('tg-chat-panel');
      // At the window's end: its right, or its left mirrored.
      expect(direction == TextDirection.ltr ? tester.getRect(chat).right : tester.getRect(chat).left, direction == TextDirection.ltr ? 1280 : 0);
      // Above what was said, clear of the grip at the line's middle: bare from edge to edge.
      await meets(tester, chat, direction, y: tester.getRect(chat).top + 200);
      expect(tester.takeException(), isNull, reason: '$direction');
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a plugin\'s page beside the shelves has its line toward the shelves, mirrored too', (tester) async {
    final sheet = await loadSheet(tester);
    final registry = PluginRegistry(const <GhostPlugin>[CodesPlugin(), SpamPlugin(), EmbedsPlugin(), QuietPlugin()]);
    for (final direction in TextDirection.values) {
      final app = AppState()
        ..setFlag('plugin_embeds', false)
        ..setFlag('plugin_quiet', false);
      await pumpScreen(tester, sheet, Directionality(key: ValueKey(direction), textDirection: direction, child: pluginsScreen(registry, 'quiet')), app, size: const Size(1180, 860), platform: 'desktop');
      final pane = key('plugins-pane');
      expect(direction == TextDirection.ltr ? tester.getRect(pane).right : tester.getRect(pane).left, direction == TextDirection.ltr ? 1180 : 0);
      // Near its foot, under what the page says: bare from edge to edge.
      await meets(tester, pane, direction, y: tester.getRect(pane).bottom - 12);
      expect(tester.takeException(), isNull, reason: '$direction');
    }
  });
}
