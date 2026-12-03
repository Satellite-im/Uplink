import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/desktop/ui/desk_title_bar.dart';
import 'package:ghost_messaging/keys.dart';
import 'package:ghost_messaging/platform_info.dart';
import 'package:ghost_messaging/ui/circles/circle_screen.dart';
import 'package:ghost_messaging/ui/contacts.dart';
import 'package:ghost_messaging/ui/nav_history.dart';
import 'package:ghost_messaging/ui/settings.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/ui/thread.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'support/list_harness.dart';

// Matt, 2026-12-02: "add forward and back arrows to the titlebar section on the app and fully wire the navigation
// functionality". The window keeps the places it has shown (lib/ui/nav_history.dart); the title strip's arrows, the
// keys and a mouse's side buttons step through them.

final _one = Circle(
  seed: '7' * 64,
  owner: '',
  manifest: CircleManifest(owner: '', version: 1, name: 'OnlyGhosts', hue: 'indigo', icon: 'sparkles', spaces: [
    CircleSpace(seed: '7a' * 32, name: 'General', kind: SpaceKind.text),
    CircleSpace(seed: '7b' * 32, name: 'Plans', kind: SpaceKind.text),
  ]),
);

NavPlace _p(String side, [String? page]) => NavPlace(side: side, page: page == null ? null : SizedBox(key: ValueKey(page)));

void main() {
  group('the places kept', () {
    test('a new place follows the one shown, and going somewhere new forgets what was ahead', () {
      final h = NavHistory();
      expect(h.canBack, isFalse);
      expect(h.canForward, isFalse);
      h.visit(_p('messages'));
      h.visit(_p('messages', 'a'));
      h.visit(_p('messages', 'b'));
      expect(h.canBack, isTrue);
      expect(h.canForward, isFalse);
      expect(h.step(-1)!.page!.key, const ValueKey('a'));
      expect(h.canForward, isTrue);
      expect(h.step(1)!.page!.key, const ValueKey('b'));
      expect(h.step(1), isNull, reason: 'nothing ahead of the newest');
      h.step(-1);
      h.step(-1);
      expect(h.step(-1), isNull, reason: 'nothing before the first');
      h.visit(_p('archive'));
      expect(h.canForward, isFalse, reason: 'a and b are forgotten');
      expect(h.places.length, 2);
    });

    test('the place already shown is not written twice, and only so many are kept', () {
      final h = NavHistory();
      h.visit(_p('messages', 'a'));
      h.visit(_p('messages', 'a'));
      expect(h.places.length, 1);
      for (var i = 0; i < NavHistory.most + 20; i++) {
        h.visit(_p('messages', 'p$i'));
      }
      expect(h.places.length, NavHistory.most);
      expect(h.at, NavHistory.most - 1);
    });

    test('a place that is gone is dropped, and the step goes on to the next', () {
      final h = NavHistory();
      for (final n in ['a', 'gone', 'c']) {
        h.visit(_p('messages', n));
      }
      expect(h.step(-1)!.page!.key, const ValueKey('gone'));
      h.drop(by: -1);
      expect(h.step(-1)!.page!.key, const ValueKey('a'));
      expect(h.step(1)!.page!.key, const ValueKey('c'));
      h.visit(_p('messages', 'gone2'));
      h.visit(_p('messages', 'e'));
      h.step(-1);
      h.step(-1);
      expect(h.step(1)!.page!.key, const ValueKey('gone2'));
      h.drop(by: 1);
      expect(h.step(1)!.page!.key, const ValueKey('e'));
    });

    test('with something open over the place, Back closes it and Forward waits', () {
      final h = NavHistory();
      h.visit(_p('messages'));
      h.over = true;
      expect(h.canBack, isTrue);
      expect(h.canForward, isFalse);
    });
  });

  group('the window', () {
    tearDown(() async {
      await Circles.instance.clear();
      // Left as the last test had it, the next one's press on the same space would change nothing and draw no frame.
      openCircleSpaceSeed.value = null;
    });

    Future<AppShellState> open(WidgetTester tester, {Size size = const Size(1100, 760), bool strip = false}) async {
      ListPhone([
        ListPhone.conversation(1, '+15550100', 'Call me when you land', name: 'Dad'),
        ListPhone.conversation(2, '+15550101', 'See you at eight', name: 'Mina'),
      ]).install();
      Circles.instance.join(_one);
      final sheet = await loadSheet(tester);
      final nav = GlobalKey<NavigatorState>();
      await pumpScreen(
        tester,
        sheet,
        strip ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [DeskTitleBar(navigator: nav), const Expanded(child: AppShell())]) : const AppShell(),
        AppState(),
        size: size,
        platform: size.width > 700 ? 'desktop' : 'android',
      );
      await settle(tester);
      return AppShellState.live!;
    }

    testWidgets('back and forward through conversations, a circle, Settings and the contacts', (tester) async {
      final shell = await open(tester);
      final h = shell.history;
      expect(h.places.length, 1, reason: 'the conversations it opened on');
      expect(h.canBack, isFalse);

      shell.openThread(1, const []);
      await settle(tester);
      shell.openThread(2, const []);
      await settle(tester);
      shell.openCircle(_one);
      await settle(tester);
      expect(h.now!.side, 'circle:${_one.seed}');
      expect(h.now!.space, _one.channels.first.seed, reason: 'beside its list, its first space');
      expect(h.places.length, 4, reason: 'the circle and its first space are one place: ${h.places}');

      shell.settings('appearance');
      await settle(tester);
      shell.contacts();
      await settle(tester);
      expect(h.places.length, 6, reason: '${h.places}');
      expect(shell.settingsOpen, isFalse);

      // Back: Settings at Appearance.
      expect(shell.back(), isTrue);
      await settle(tester);
      expect(shell.settingsOpen, isTrue);
      expect(shell.settingsSection.value, 'appearance');
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(h.places.length, 6, reason: 'a step writes nothing new');
      expect(h.canForward, isTrue);

      // Back: the circle at its first space.
      shell.back();
      await settle(tester);
      expect(shell.settingsOpen, isFalse);
      expect(shell.openCircleSeed, _one.seed);
      expect(openCircleSpaceSeed.value, _one.channels.first.seed);
      expect(find.byKey(ValueKey('circle-space-page-${_one.channels.first.seed}')), findsOneWidget);

      // Back: Mina, then Dad, with the circle put away.
      shell.back();
      await settle(tester);
      expect(shell.circleOpen, isFalse);
      expect(shell.thread, 2);
      shell.back();
      await settle(tester);
      expect(shell.thread, 1);
      expect(find.byType(ThreadScreen), findsOneWidget);
      shell.back();
      await settle(tester);
      expect(shell.thread, isNull);
      expect(shell.back(), isFalse, reason: 'that was the first place');
      expect(h.canBack, isFalse);

      // Forward all the way: the contacts again.
      for (var i = 0; i < 5; i++) {
        expect(shell.forward(), isTrue);
        await settle(tester);
      }
      expect(find.byType(ContactsScreen), findsOneWidget);
      expect(shell.forward(), isFalse);
      expect(h.places.length, 6);

      // Somewhere new from the middle forgets what was ahead.
      shell.back();
      await settle(tester);
      shell.back();
      await settle(tester);
      shell.openThread(1, const []);
      await settle(tester);
      expect(h.canForward, isFalse);
      expect(shell.thread, 1);
    });

    testWidgets('a circle left since is passed over', (tester) async {
      final shell = await open(tester);
      shell.openCircle(_one);
      await settle(tester);
      shell.leaveCircle();
      await settle(tester);
      shell.openThread(1, const []);
      await settle(tester);
      await Circles.instance.clear();
      shell.back();
      await settle(tester);
      expect(shell.circleOpen, isFalse);
      expect(shell.thread, isNull, reason: 'the conversations, before the thread');
      shell.back();
      await settle(tester);
      expect(shell.history.canBack, isFalse, reason: 'the circle\'s place is gone: ${shell.history.places}');
    });

    testWidgets('on a phone, back from a circle\'s space is its list, then the conversations', (tester) async {
      final shell = await open(tester, size: const Size(390, 800));
      shell.openCircle(_one);
      await settle(tester);
      shell.openSpace(_one.channels.first);
      await settle(tester);
      expect(shell.history.places.length, 3, reason: '${shell.history.places}');
      shell.back();
      await settle(tester);
      expect(shell.circleOpen, isTrue);
      expect(find.byKey(ValueKey('circle-space-page-${_one.channels.first.seed}')), findsNothing);
      shell.back();
      await settle(tester);
      expect(shell.circleOpen, isFalse);
      shell.forward();
      await settle(tester);
      shell.forward();
      await settle(tester);
      expect(find.byKey(ValueKey('circle-space-page-${_one.channels.first.seed}')), findsOneWidget);
    });

    testWidgets('the keys and a mouse\'s side buttons go back and forward', (tester) async {
      final shell = await open(tester);
      shell.openThread(1, const []);
      await settle(tester);
      shell.openThread(2, const []);
      await settle(tester);
      final primary = PlatformInfo.isMacOS ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft;
      expect(Keys.defaults[KeyCommand.back], const KeyBinding(LogicalKeyboardKey.bracketLeft, primary: true));
      expect(Keys.defaults[KeyCommand.forward], const KeyBinding(LogicalKeyboardKey.bracketRight, primary: true));
      await tester.sendKeyDownEvent(primary);
      await tester.sendKeyEvent(LogicalKeyboardKey.bracketLeft);
      await tester.sendKeyUpEvent(primary);
      await settle(tester);
      expect(shell.thread, 1);
      await tester.sendKeyDownEvent(primary);
      await tester.sendKeyEvent(LogicalKeyboardKey.bracketRight);
      await tester.sendKeyUpEvent(primary);
      await settle(tester);
      expect(shell.thread, 2);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse, buttons: kBackMouseButton);
      await mouse.down(const Offset(700, 400));
      await mouse.up();
      await settle(tester);
      expect(shell.thread, 1);
      final ahead = await tester.createGesture(kind: PointerDeviceKind.mouse, buttons: kForwardMouseButton);
      await ahead.down(const Offset(700, 400));
      await ahead.up();
      await settle(tester);
      expect(shell.thread, 2);
    });

    testWidgets('the title strip\'s arrows are lit only with somewhere to go, and go there', (tester) async {
      final shell = await open(tester, strip: true);
      GlacierPressableProbe arrow(String key) => GlacierPressableProbe(tester, find.byKey(ValueKey(key)));
      expect(arrow('desk-back').enabled, isFalse);
      expect(arrow('desk-forward').enabled, isFalse);
      final back = tester.getRect(find.byKey(const ValueKey('desk-back')));
      final forward = tester.getRect(find.byKey(const ValueKey('desk-forward')));
      expect(back.left, greaterThanOrEqualTo(84), reason: 'after the window\'s three buttons');
      expect(forward.left, back.right);
      expect(back.center.dy, closeTo(DeskTitleBar.height / 2, 1));

      shell.openThread(1, const []);
      await settle(tester);
      shell.openThread(2, const []);
      await settle(tester);
      expect(arrow('desk-back').enabled, isTrue);
      expect(arrow('desk-forward').enabled, isFalse);

      if (Platform.environment['KEEP_SHOT'] == '1') {
        await tester.runAsync(() async {
          final image = await captureImage(find.byType(Column).first.evaluate().single);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('build/desk-title-arrows.png').writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      await tester.tap(find.byKey(const ValueKey('desk-back')));
      await settle(tester);
      expect(shell.thread, 1);
      expect(arrow('desk-forward').enabled, isTrue);
      await tester.tap(find.byKey(const ValueKey('desk-forward')));
      await settle(tester);
      expect(shell.thread, 2);
      expect(arrow('desk-forward').enabled, isFalse);
    });

    // Matt, 2026-12-03: "add a sidebar toggle in the titlebar to the right of the arrows".
    testWidgets('the list\'s toggle stands right of the arrows, and puts the list away beside something open and brings it back', (tester) async {
      final shell = await open(tester, strip: true);
      final toggle = GlacierPressableProbe(tester, find.byKey(const ValueKey('desk-sidebar')));
      final forward = tester.getRect(find.byKey(const ValueKey('desk-forward')));
      final at = tester.getRect(find.byKey(const ValueKey('desk-sidebar')));
      expect(at.left, greaterThanOrEqualTo(forward.right), reason: 'to the arrows\' right');
      expect(at.center.dy, closeTo(DeskTitleBar.height / 2, 1));
      expect(toggle.enabled, isFalse, reason: 'nothing open beside the list');

      shell.openThread(1, const []);
      await settle(tester);
      expect(toggle.enabled, isTrue);
      final paneAt = tester.getRect(find.byType(ThreadScreen)).left;
      await tester.tap(find.byKey(const ValueKey('desk-sidebar')));
      await settle(tester);
      expect(shell.history.sideHidden, isTrue);
      expect(tester.getRect(find.byType(ThreadScreen)).left, lessThan(paneAt), reason: 'the conversation takes the list\'s room');

      if (Platform.environment['KEEP_SHOT'] == '1') {
        await tester.runAsync(() async {
          final image = await captureImage(find.byType(Column).first.evaluate().single);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('build/desk-title-sidebar.png').writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      await tester.tap(find.byKey(const ValueKey('desk-sidebar')));
      await settle(tester);
      expect(shell.history.sideHidden, isFalse);
      expect(tester.getRect(find.byType(ThreadScreen)).left, paneAt);
    });
  });
}

/// Whether one of the strip's arrows answers a press.
class GlacierPressableProbe {
  GlacierPressableProbe(this.tester, this.finder);
  final WidgetTester tester;
  final Finder finder;

  bool get enabled => (tester.widget(finder) as dynamic).onPressed != null;
}
