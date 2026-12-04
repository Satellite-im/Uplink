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
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/ui/space_designs/telegram.dart';
import 'package:ghost_messaging/ui/split_handle.dart';

import 'support/list_harness.dart';
import 'support/space_call_harness.dart';

/// The handle on the line between two panes (lib/ui/split_handle.dart) where the app is drawn right to left (Arabic,
/// Hebrew, Persian and Urdu: lib/l10n/words.dart). The panes change sides there, and the same pull on the line has to
/// mean what it means the other way round: toward the chat, a wider list. The list's line, the call's chat's and a
/// plugin's page's each went backwards there (Matt, 2026-12-04, asked whether to fix them: "Yes, fix them"). Each is
/// pulled here both ways round; a circle's members' line is in test/circle_dock_test.dart, and the line across a
/// space, between its call and its chat, in test/space_split_test.dart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen')]).install());

  Finder key(String k) => find.byKey(ValueKey(k));

  /// A double tap on [line]: the pane as it is made.
  Future<void> twice(WidgetTester tester, Finder line) async {
    await tester.tap(line);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(line);
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('a handle says how far it was pulled toward the end of the line, whichever side that is; one across the page says how far down', (tester) async {
    final sheet = await loadSheet(tester);
    double sum(List<double> said) => said.fold(0, (a, b) => a + b);
    for (final (direction, toEnd) in [(TextDirection.ltr, 1.0), (TextDirection.rtl, -1.0)]) {
      final said = <double>[];
      await pumpScreen(
        tester,
        sheet,
        Directionality(textDirection: direction, child: Center(child: SizedBox(key: ValueKey('across-$direction'), width: 9, height: 300, child: SplitHandle(onDrag: said.add)))),
        AppState(),
        size: const Size(800, 600),
        platform: 'desktop',
      );
      await tester.drag(find.byType(SplitHandle), const Offset(50, 0));
      await tester.pump();
      expect(sum(said), closeTo(50 * toEnd, 0.5), reason: '$direction, pulled to the right');
      said.clear();
      await tester.drag(find.byType(SplitHandle), const Offset(-30, 0));
      await tester.pump();
      expect(sum(said), closeTo(-30 * toEnd, 0.5), reason: '$direction, pulled to the left');
      // Up and down are the same whichever way the words run.
      final down = <double>[];
      await pumpScreen(
        tester,
        sheet,
        Directionality(textDirection: direction, child: Center(child: SizedBox(key: ValueKey('down-$direction'), width: 300, height: 9, child: SplitHandle(vertical: true, onDrag: down.add)))),
        AppState(),
        size: const Size(800, 600),
        platform: 'desktop',
      );
      await tester.drag(find.byType(SplitHandle), const Offset(0, 40));
      await tester.pump();
      expect(sum(down), closeTo(40, 0.5), reason: '$direction, pulled down');
    }
  });

  testWidgets('mirrored, the list is at the window\'s right and its line pulled toward the chat makes it wider, away from it narrower', (tester) async {
    final sheet = await loadSheet(tester);
    final app = AppState()..set(NavStyle.pref, NavStyle.classic.name);
    await pumpScreen(tester, sheet, const Directionality(textDirection: TextDirection.rtl, child: AppShell()), app, size: const Size(1100, 832), platform: 'desktop');
    final side = key('shell-side');
    final split = key('shell-split');
    final made = tester.getRect(side);
    expect(made.right, 1100);
    expect(tester.getCenter(split).dx, closeTo(made.left, 1));
    // The chat is to the left here.
    await tester.drag(split, const Offset(-40, 0));
    await tester.pump();
    expect(tester.getRect(side).right, 1100);
    expect(tester.getRect(side).width, closeTo(made.width + 40, 1));
    expect(tester.getCenter(split).dx, closeTo(tester.getRect(side).left, 1), reason: 'the line stays under the pointer');
    expect(PaneWidth.of(app, 'list'), closeTo(made.width + 40, 1));
    await tester.drag(split, const Offset(60, 0));
    await tester.pump();
    expect(tester.getRect(side).width, closeTo(made.width - 20, 1));
    expect(PaneWidth.of(app, 'list'), closeTo(made.width - 20, 1));
    await twice(tester, split);
    expect(tester.getRect(side).width, made.width);
    expect(tester.takeException(), isNull);
  });

  // The Telegram-like call on a computer, its chat docked at the window's end (lib/ui/space_designs/telegram.dart).
  testWidgets('the line between a call and its chat pulled toward the call makes the chat wider, away from it narrower, mirrored too', (tester) async {
    final h = await SpaceHarness.load(tester);
    for (final direction in TextDirection.values) {
      final rtl = direction == TextDirection.rtl;
      final app = AppState();
      await pumpScreen(tester, h.sheet, Directionality(key: ValueKey(direction), textDirection: direction, child: TelegramCall(call: h.call())), app, size: SpaceHarness.computer, platform: 'desktop');
      final chat = key('tg-chat-panel');
      final voice = key('tg-voice-panel');
      final split = key('tg-chat-split');
      final made = tester.getRect(chat);
      // A third of the window at its end: its right, or its left mirrored; the line where the chat meets the call.
      expect(made.width, closeTo(1280 / 3, 2), reason: '$direction');
      expect(rtl ? made.left : made.right, rtl ? 0 : 1280, reason: '$direction');
      expect(tester.getCenter(split).dx, closeTo(rtl ? made.right : made.left, 1), reason: '$direction');
      await tester.drag(split, Offset(rtl ? 60 : -60, 0));
      await tester.pump();
      expect(tester.getRect(chat).width, closeTo(made.width + 60, 1), reason: '$direction, toward the call');
      expect(tester.getRect(voice).width, closeTo(1280 - made.width - 60, 1), reason: '$direction: the call gives up the room');
      expect(tester.getCenter(split).dx, closeTo(rtl ? tester.getRect(chat).right : tester.getRect(chat).left, 1), reason: '$direction: the line stays under the pointer');
      expect(PaneWidth.of(app, 'call_chat'), closeTo(made.width + 60, 1));
      await tester.drag(split, Offset(rtl ? -100 : 100, 0));
      await tester.pump();
      expect(tester.getRect(chat).width, closeTo(made.width - 40, 1), reason: '$direction, away from it');
      await twice(tester, split);
      expect(tester.getRect(chat).width, closeTo(made.width, 0.5));
      expect(tester.takeException(), isNull, reason: '$direction');
    }
    await tester.pumpWidget(const SizedBox());
  });

  // A plugin's page beside the Plugins page's shelves, with room (lib/ui/plugins_page/plugins_page.dart).
  testWidgets('the line beside a plugin\'s page pulled toward the shelves makes the page wider, away from them narrower, mirrored too', (tester) async {
    final sheet = await loadSheet(tester);
    final registry = PluginRegistry(const <GhostPlugin>[CodesPlugin(), SpamPlugin(), EmbedsPlugin(), QuietPlugin()]);
    for (final direction in TextDirection.values) {
      final rtl = direction == TextDirection.rtl;
      final app = AppState()
        ..setFlag('plugin_embeds', false)
        ..setFlag('plugin_quiet', false);
      await pumpScreen(tester, sheet, Directionality(key: ValueKey(direction), textDirection: direction, child: pluginsScreen(registry, 'quiet')), app, size: const Size(1180, 860), platform: 'desktop');
      final pane = key('plugins-pane');
      final split = key('plugins-split');
      final made = tester.getRect(pane);
      // At the window's end: its right, or its left mirrored; the line where the page meets the shelves.
      expect(rtl ? made.left : made.right, rtl ? 0 : 1180, reason: '$direction');
      expect(tester.getCenter(split).dx, closeTo(rtl ? made.right : made.left, 1), reason: '$direction');
      await tester.drag(split, Offset(rtl ? 60 : -60, 0));
      await tester.pump();
      expect(tester.getRect(pane).width, closeTo(made.width + 60, 1), reason: '$direction, toward the shelves');
      expect(tester.getCenter(split).dx, closeTo(rtl ? tester.getRect(pane).right : tester.getRect(pane).left, 1), reason: '$direction: the line stays under the pointer');
      expect(PaneWidth.of(app, 'plugins'), closeTo(made.width + 60, 1));
      await tester.drag(split, Offset(rtl ? -100 : 100, 0));
      await tester.pump();
      expect(tester.getRect(pane).width, closeTo(made.width - 40, 1), reason: '$direction, away from them');
      await twice(tester, split);
      expect(tester.getRect(pane).width, made.width);
      expect(PaneWidth.of(app, 'plugins'), isNull);
      expect(tester.takeException(), isNull, reason: '$direction');
    }
  });
}
