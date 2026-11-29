import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/art/loading_logo.dart';
import 'package:ghost_messaging/sms.dart' show Person;
import 'package:ghost_messaging/ui/common.dart' show GhostLogo;
import 'package:ghost_messaging/ui/dialup/dialup.dart';
import 'package:ghost_messaging/ui/launch_gate.dart' show PhoneSplash;
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/ui/thread.dart';
import 'package:glacier/glacier.dart';

import 'support/drawn_ink.dart';
import 'support/list_harness.dart';

/// The logo in the pane before a conversation is chosen (lib/ui/shell.dart, PaneLogo; Matt, 2026-11-28: "Make the
/// uplink logo on the "choose a conversation" the animated version and make it the same size as it is on the loading
/// page"), standing since the same day ("make the logo on this section static"): the film's first frame (lib/art/loading_logo.dart), as wide as a phone's loading page has it on the same
/// screen, by itself in the page's ink, and smaller only where the pane has less room. A computer's pane, which has
/// it as wide as the launch splash does, is in test/desk_screens_test.dart. Pictures in build/themes/pane-logo.
Future<void> _fonts() async {
  final loader = FontLoader('Inter Variable')..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);
  setUp(() => ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen')]).install());

  final pane = find.byKey(const ValueKey('shell-pane'));
  final logo = find.descendant(of: pane, matching: find.byKey(const ValueKey('pane-logo')));
  final film = find.descendant(of: pane, matching: find.byType(RawImage));
  final words = find.text('Choose a conversation');

  /// The app's frame in a window of [size], with the person's [choices].
  Future<void> open(WidgetTester tester, Size size, {Map<String, String> choices = const {}}) async {
    final sheet = await loadSheet(tester);
    final state = AppState()..set(NavStyle.pref, NavStyle.classic.name);
    for (final choice in choices.entries) {
      state.set(choice.key, choice.value);
    }
    await pumpScreen(tester, sheet, const AppShell(), state, size: size);
  }

  for (final (name, choices) in [
    ('light', {'theme': 'light'}),
    ('dark', {'theme': 'dark'}),
    ('dialup', {'look': 'dialup', 'theme': 'light'}),
  ]) {
    testWidgets('beside the list it is the logo standing, as wide as the loading page has it ($name)', (tester) async {
      // A folding phone opened out.
      await open(tester, const Size(750, 832), choices: choices);
      expect(words, findsOneWidget);
      expect(logo, findsOneWidget);
      expect(find.descendant(of: pane, matching: find.byType(GhostLogo)), findsNothing, reason: 'the still mark on its tile is gone from the pane');
      final t = tester.element(logo).tokens;
      final it = tester.widget<LoadingLogo>(logo);
      // The loading page's own width on this screen (lib/ui/launch_gate.dart), and in the page's ink as it is there.
      expect(it.width, PhoneSplash.logoWidth(750));
      expect(it.width, 340);
      final ink = name == 'dialup' ? DialupColors.of(t).onChrome : t.color('app-ink');
      final page = name == 'dialup' ? DialupColors.of(t).chrome : t.color('glacier-bg');
      expect(it.color, ink);
      await filmShown(tester, film);
      // Drawn as wide as that, the pane having the room: in the middle of the pane, with the words close under it.
      final box = tester.getRect(logo), room = tester.getRect(pane), said = tester.getRect(words);
      expect(box.width, closeTo(340, 0.01));
      expect(box.height, closeTo(340 / LoadingLogo.shape, 0.01));
      expect(box.center.dx, closeTo(room.center.dx, 0.01));
      expect(said.top, greaterThanOrEqualTo(box.bottom));
      expect(said.top - box.bottom, lessThan(16), reason: 'as close under it as the splash\'s own words');
      final drawn = await Drawn.of(tester, find.byType(WidgetsApp).evaluate().single);
      drawn.keep('build/themes/pane-logo/$name.png');
      // In the ink on the pane's own page, with no tile behind it.
      final shares = drawn.shares(box, ink: ink, page: page);
      expect(shares.ink, inInclusiveRange(0.15, 0.4), reason: '$shares');
      expect(shares.page, inInclusiveRange(0.5, 0.85), reason: '$shares');
      expect(shares.other, 0, reason: '$shares');
      // It stands (Matt, 2026-11-28: "make the logo on this section static"): the film's first frame, and a moment
      // on still the same picture.
      expect((tester.widget<Image>(find.descendant(of: logo, matching: find.byType(Image))).image as AssetImage).assetName, LoadingLogo.still);
      final first = tester.widget<RawImage>(film).image!.clone();
      addTearDown(first.dispose);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.widget<RawImage>(film).image!.isCloneOf(first), isTrue, reason: 'it does not turn');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('in a window only just wide it is as large as the pane has room for, and whole', (tester) async {
    await open(tester, const Size(640, 832));
    await filmShown(tester, film);
    final t = tester.element(logo).tokens;
    final box = tester.getRect(logo), room = tester.getRect(pane);
    expect(tester.widget<LoadingLogo>(logo).width, 340, reason: 'what the loading page has, and the pane has not');
    expect(room.width, lessThan(340));
    expect(box.width, closeTo(room.width - 2 * t.space(6), 0.01), reason: 'the pane across, less the air at its sides');
    expect(box.width / box.height, closeTo(LoadingLogo.shape, 0.001), reason: 'the same shape, made smaller');
    expect(box.left, greaterThan(room.left));
    expect(box.right, lessThan(room.right));
    expect(tester.getRect(words).top, greaterThanOrEqualTo(box.bottom));
    final drawn = await Drawn.of(tester, find.byType(WidgetsApp).evaluate().single);
    drawn.keep('build/themes/pane-logo/narrow.png');
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a small phone held on its side it is as tall as the words under it leave, and nothing is cut', (tester) async {
    await open(tester, const Size(800, 360));
    await filmShown(tester, film);
    final box = tester.getRect(logo), room = tester.getRect(pane);
    final last = tester.getRect(find.text('Or start a new chat from the bar under the list.'));
    expect(box.height, lessThan(340 / LoadingLogo.shape));
    expect(box.height, greaterThan(160), reason: 'still a logo');
    expect(box.width / box.height, closeTo(LoadingLogo.shape, 0.001), reason: 'the same shape, made smaller');
    expect(box.top, greaterThan(room.top));
    expect(tester.getRect(words).top, greaterThanOrEqualTo(box.bottom));
    expect(last.bottom, lessThan(room.bottom), reason: 'the words under it are all in the pane');
    final drawn = await Drawn.of(tester, find.byType(WidgetsApp).evaluate().single);
    drawn.keep('build/themes/pane-logo/short.png');
    expect(tester.takeException(), isNull);
  });

  testWidgets('it is not read on under a page open in the pane', (tester) async {
    await open(tester, const Size(750, 832));
    await filmShown(tester, film);
    final anywhere = find.byKey(const ValueKey('pane-logo'), skipOffstage: false);
    expect(TickerMode.valuesOf(tester.element(anywhere)).enabled, isTrue);
    AppShellState.live!.openThread(1, const [Person(address: '+15551230001', name: 'Maya Chen')]);
    await settle(tester);
    expect(find.byType(ThreadScreen), findsOneWidget);
    // The pane's first page is off the stage under the conversation, and a picture off the stage is not read on
    // (Image, under a TickerMode that is off): the film costs nothing while it can't be seen.
    expect(logo, findsNothing);
    expect(anywhere, findsOneWidget);
    expect(TickerMode.valuesOf(tester.element(anywhere)).enabled, isFalse);
    // The conversation shut: it is back.
    AppShellState.live!.close();
    await settle(tester);
    expect(logo, findsOneWidget);
    expect(TickerMode.valuesOf(tester.element(anywhere)).enabled, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a device asked to move less it is the film\'s first frame, as large', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester, const Size(750, 832));
    final image = tester.widget<Image>(find.descendant(of: logo, matching: find.byType(Image)));
    expect((image.image as AssetImage).assetName, LoadingLogo.still);
    expect(tester.getRect(logo).width, closeTo(340, 0.01));
    expect(tester.takeException(), isNull);
  });
}
