import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:ghost_messaging/ui/window_chrome.dart' show MacChrome, WindowFrame;
import 'package:ghost_messaging/desktop/ui/desk_title_bar.dart';
import 'package:ghost_messaging/desktop/ui/windows_caption.dart';
import 'package:ghost_messaging/account/account.dart' show AccountDraft;
import 'package:ghost_messaging/ui/account_screens.dart' show CreateAccountScreen, CreateStep;
import 'package:ghost_messaging/ui/feedback_screen.dart';
import 'package:ghost_messaging/ui/relay_pill.dart' show RelayPill;
import 'package:ghost_messaging/ui/vpn_pill.dart' show VpnPill;

import 'support/space_call_harness.dart';

/// The Mac window's own title strip (Matt, 2026-11-19: "I want the top bar where we drag like the window titlebar to
/// house these buttons we can roll a custom titlebar if we need to that's a bit thicker to fit the content"): across
/// the top, a little taller than the Mac's, Share feedback at its right opening the form on the app's navigator under it.
const _words = ['abandon', 'ability', 'able', 'about', 'above', 'absent', 'absorb', 'abstract', 'absurd', 'abuse', 'access', 'accident'];

void main() {
  testWidgets('the strip is across the top with room for the window buttons, and Share feedback opens the form below it', (tester) async {
    final h = await SpaceHarness.load(tester);
    final nav = GlobalKey<NavigatorState>();
    final extra = DeskTitleBar.extras.length;
    DeskTitleBar.extras.add((context, navigator) => const SizedBox(key: ValueKey('strip-extra'), width: 20, height: 20));
    addTearDown(() => DeskTitleBar.extras.removeRange(extra, DeskTitleBar.extras.length));
    await h.shoot(
      tester,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DeskTitleBar(navigator: nav),
        Expanded(child: Navigator(key: nav, onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, _, _) => const Center(child: Text('The app')))))
      ]),
      'desk-title-bar',
      size: const Size(1100, 700),
    );
    final bar = tester.getRect(find.byKey(const ValueKey('desk-title-bar')));
    expect(bar.top, 0);
    expect(bar.width, 1100, reason: 'across the whole window');
    expect(bar.height, DeskTitleBar.height);
    final button = tester.getRect(find.byKey(const ValueKey('share-feedback')));
    expect(button.right, greaterThan(1100 - 40), reason: 'at its right end');
    expect(tester.getRect(find.byKey(const ValueKey('strip-extra'))).right, lessThan(button.left), reason: 'more buttons before it');
    expect(find.text('Uplink'), findsOneWidget);

    // Under a video at full screen there is none of it (Matt, 2026-11-25: "fullscreen videos still incorrectly show
    // the titlebar of the app"), and the page under it has the whole window; after, it is back.
    MacChrome.covered.value = true;
    addTearDown(() => MacChrome.covered.value = false);
    await tester.pump();
    expect(find.byKey(const ValueKey('desk-title-bar')), findsNothing);
    expect(tester.getRect(find.byKey(nav)).top, 0);
    MacChrome.covered.value = false;
    await tester.pump();
    expect(tester.getRect(find.byKey(const ValueKey('desk-title-bar'))).height, DeskTitleBar.height);

    // While signing up or in, or linking a phone, fills the window, the strip holds the title alone (Matt,
    // 2026-12-10: "Don't show the titlebar stardust, share feedback or other controls on the sign up / onboarding
    // flow"): still there to drag the window by, with none of the app's buttons; after, they are back.
    DeskTitleBar.setup.value = true;
    addTearDown(() => DeskTitleBar.setup.value = false);
    await tester.pump();
    expect(tester.getRect(find.byKey(const ValueKey('desk-title-bar'))).height, DeskTitleBar.height);
    expect(find.text('Uplink'), findsOneWidget);
    for (final key in ['share-feedback', 'souls', 'strip-extra', 'desk-back', 'desk-forward', 'desk-sidebar']) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: '$key is the app\'s, not signing up\'s');
    }
    expect(find.byType(VpnPill), findsNothing);
    expect(find.byType(RelayPill), findsNothing);
    DeskTitleBar.setup.value = false;
    await tester.pump();
    for (final key in ['share-feedback', 'souls', 'strip-extra', 'desk-back']) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: '$key back with the app');
    }

    // The recovery words just after the username are signing up too, though the app is open under them: bare while
    // they are up, the app's buttons back once they close. An account made later from Settings keeps them.
    nav.currentState!.push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => const CreateAccountScreen(step: CreateStep.words, draft: AccountDraft(_words, '0x0000000000000000000000000000000000000000'), made: true)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (final key in ['share-feedback', 'souls', 'strip-extra', 'desk-back']) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: '$key is not over the recovery words at sign-up');
    }
    expect(find.text('Uplink'), findsOneWidget);
    // The app's popups after signing up (the Stardust guide among them) wait for the words to close.
    var popups = false;
    unawaited(MacChrome.afterOnboarding().then((_) => popups = true));
    await tester.pump(const Duration(seconds: 2));
    expect(popups, isFalse, reason: 'nothing pops up over the recovery words');
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.pump();
    expect(MacChrome.onboarding.value, 0);
    expect(popups, isTrue, reason: 'the popups come once the words close');
    for (final key in ['share-feedback', 'souls', 'strip-extra', 'desk-back']) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: '$key back once the words close');
    }
    nav.currentState!.push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => const CreateAccountScreen(step: CreateStep.words, draft: AccountDraft(_words, '0x0000000000000000000000000000000000000000'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('share-feedback')), findsOneWidget, reason: 'making an account from Settings is not signing up');
    nav.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    if (Platform.environment['KEEP_SHOT'] == '1') {
      await tester.runAsync(() async {
        final image = await captureImage(find.byType(Column).first.evaluate().single);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('build/desk-title-bar.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    await tester.tap(find.byKey(const ValueKey('share-feedback')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FeedbackScreen), findsOneWidget, reason: 'opened on the app\'s navigator, under the strip');
    expect(tester.getRect(find.byType(FeedbackScreen)).top, greaterThanOrEqualTo(DeskTitleBar.height));
    await tester.pump(const Duration(seconds: 1));
  });

  // On Windows the strip is where Windows' title bar was (Matt, 2026-12-06: "Bring the titlebar Mac has over to the
  // windows app ... ideally just shift windows buttons down over the titlebar"): the window's three buttons at its
  // right end, full height, after the pills; Back at its start with no room left for the Mac's buttons; each button
  // asks the window (windows/runner/title_strip.cpp); maximise turns to restore, and goes while the window can't be.
  testWidgets('on Windows the strip ends with minimise, maximise and close, which ask the window', (tester) async {
    final h = await SpaceHarness.load(tester);
    final nav = GlobalKey<NavigatorState>();
    final was = MacChrome.windowsButtons;
    MacChrome.windowsButtons = true;
    addTearDown(() {
      MacChrome.windowsButtons = was;
      MacChrome.frame.value = const WindowFrame();
    });
    final asked = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_desktop/window'), (call) async {
      asked.add(call.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_desktop/window'), null));
    await h.shoot(
      tester,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DeskTitleBar(navigator: nav),
        Expanded(child: Navigator(key: nav, onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, _, _) => const Center(child: Text('The app')))))
      ]),
      'desk-title-bar-windows',
      size: const Size(1100, 700),
    );
    final close = tester.getRect(find.byKey(const ValueKey('win-close')));
    final max = tester.getRect(find.byKey(const ValueKey('win-maximize')));
    final min = tester.getRect(find.byKey(const ValueKey('win-minimize')));
    expect(close.right, 1100, reason: 'at the very end, as Windows has it');
    expect(close.top, 0);
    expect(close.height, DeskTitleBar.height - 1, reason: 'the strip\'s full height, above its rule');
    expect(max.right, close.left);
    expect(min.right, max.left);
    expect(tester.getRect(find.byKey(const ValueKey('share-feedback'))).right, lessThanOrEqualTo(min.left), reason: 'the pills before the buttons');
    expect(tester.getRect(find.byKey(const ValueKey('desk-back'))).left, lessThan(MacChrome.lightsRoom), reason: 'no room kept for the Mac\'s buttons');

    for (final key in ['win-minimize', 'win-maximize', 'win-close']) {
      await tester.tap(find.byKey(ValueKey(key)));
    }
    expect(asked, containsAllInOrder(['minimize', 'zoom', 'close']));

    MacChrome.frame.value = const WindowFrame(maximized: true);
    await tester.pump();
    expect(find.descendant(of: find.byKey(const ValueKey('win-maximize')), matching: find.text(WindowsCaptionButton.restoreGlyph)), findsOneWidget, reason: 'maximised, it restores');
    MacChrome.frame.value = const WindowFrame(maximizable: false);
    await tester.pump();
    expect(find.byKey(const ValueKey('win-maximize')), findsNothing, reason: 'none while the window can\'t be larger');
    await tester.pump(const Duration(seconds: 1));
  });
}
