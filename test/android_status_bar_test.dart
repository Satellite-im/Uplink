import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/ui/nav_rail.dart';
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:glacier/glacier.dart';

import 'support/list_harness.dart';

/// Under Android's status bar the shell lays one solid strip across the whole window, at every width and in light and
/// dark (Matt, 2026-12-09: "make android top bar one solid color across the app (the dark color we use for the
/// navigation rail) right now it is divided into two sections for the sidebar area and the main chat window"), in the
/// list's tone with the list's hairline along its foot (Matt, 2026-12-10: "add a hairine border below the android
/// titlebar and make it the middle dark color not straight black (same color as the sidebar)"), with the bar's icons
/// readable on it. Other platforms keep the strip they had (lib/ui/shell.dart).
Future<void> _fonts() async {
  final loader = FontLoader('Inter Variable')..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
  await loader.load();
}

/// The same colour, but for the last bit of each channel lost in drawing.
bool _near(Color a, Color b) => (a.r - b.r).abs() < 2 / 255 && (a.g - b.g).abs() < 2 / 255 && (a.b - b.b).abs() < 2 / 255;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);
  setUp(() => ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen')]).install());

  const top = 24.0;
  final strip = find.byKey(const ValueKey('shell-status-strip'));

  Future<void> open(WidgetTester tester, Size size, String theme, NavStyle style) async {
    final sheet = await loadSheet(tester);
    final state = AppState()
      ..set(NavStyle.pref, style.name)
      ..set('theme', theme);
    tester.view.padding = const FakeViewPadding(top: top * 2);
    addTearDown(tester.view.resetPadding);
    await pumpScreen(tester, sheet, const AppShell(), state, size: size);
  }

  /// The colours drawn along the middle of the strip, at [xs] (logical pixels).
  Future<List<Color>> drawnAt(WidgetTester tester, List<double> xs) async {
    final image = (await tester.runAsync(() => captureImage(tester.element(find.byType(AppShell)))))!;
    final bytes = (await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
    final ratio = image.width / tester.getSize(find.byType(AppShell)).width;
    return [
      for (final x in xs)
        () {
          final i = (((top / 2) * ratio).round() * image.width + (x * ratio).round()) * 4;
          return Color.fromARGB(bytes.getUint8(i + 3), bytes.getUint8(i), bytes.getUint8(i + 1), bytes.getUint8(i + 2));
        }(),
    ];
  }

  /// The icons asked of the status bar: those of the topmost region at the bar, as the engine finds them.
  SystemUiOverlayStyle? barStyle(WidgetTester tester) {
    final root = tester.binding.renderViews.first.debugLayer!;
    final phys = tester.view.physicalSize;
    return root.find<SystemUiOverlayStyle>(Offset(phys.width / 2, tester.view.padding.top / tester.view.devicePixelRatio));
  }

  for (final theme in ['light', 'dark']) {
    for (final (name, size) in [('phone', Size(412, 892)), ('fold', Size(750, 832)), ('tablet', Size(1280, 800))]) {
      testWidgets('on Android the strip under the status bar is the list\'s tone from edge to edge, a hairline under it ($name, $theme)', (tester) async {
        await open(tester, size, theme, NavStyle.rail);
        expect(strip, findsOneWidget);
        final rect = tester.getRect(find.byKey(const ValueKey('shell-status-bar')));
        expect(rect, Rect.fromLTWH(0, 0, size.width, top), reason: 'the whole width, as tall as the status bar');
        final list = tester.element(find.descendant(of: find.byKey(const ValueKey('shell-side')), matching: find.byType(Offstage)).first).tokens.color('glacier-bg');
        final rail = tester.element(find.byType(NavRail)).tokens.color('glacier-bg');
        final color = tester.widget<ColoredBox>(strip).color;
        expect(color, list, reason: 'the list\'s own tone');
        final page = tester.element(find.byKey(const ValueKey('shell-pane'))).tokens.color('glacier-bg');
        if (theme == 'dark') {
          expect(color.computeLuminance(), lessThan(page.computeLuminance()), reason: 'darker than the page under it');
          expect(color.computeLuminance(), greaterThan(rail.computeLuminance()), reason: 'the middle dark, not the rail\'s near-black');
        }

        // A hairline of the list's rule along the strip's foot, the window's width.
        final rule = find.byKey(const ValueKey('shell-status-rule'));
        expect(tester.getRect(rule), Rect.fromLTWH(0, top - 1, size.width, 1));
        final ruleColor = tester.element(find.descendant(of: find.byKey(const ValueKey('shell-side')), matching: find.byType(Offstage)).first).tokens.color('app-rule');
        expect(tester.widget<ColoredBox>(find.descendant(of: rule, matching: find.byType(ColoredBox))).color, ruleColor);
        expect(ruleColor, isNot(color), reason: 'a line that shows');

        // Drawn so, over the rail, the list and the page alike: one colour, the list's.
        final xs = [4.0, size.width * 0.3, size.width / 2, size.width - 4];
        for (final (i, c) in (await drawnAt(tester, xs)).indexed) {
          expect(_near(c, list), isTrue, reason: 'the strip at x=${xs[i]}: $c, not the list\'s $list');
        }

        // The icons readable on it: light on the dark strip, dark on the light one.
        final style = barStyle(tester);
        expect(style, isNotNull);
        expect(style!.statusBarIconBrightness, theme == 'dark' ? Brightness.light : Brightness.dark);

        // Without the rail (the pill or the dock) the strip is the same tone.
        await open(tester, size, theme, NavStyle.classic);
        expect(tester.widget<ColoredBox>(strip).color, list, reason: 'the list\'s tone without the rail too');
        expect(tester.getRect(find.byKey(const ValueKey('shell-status-bar'))).width, size.width);
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));
    }
  }

  testWidgets('elsewhere the strip is as it was: over the rail and the list only', (tester) async {
    await open(tester, const Size(1280, 800), 'dark', NavStyle.rail);
    expect(strip, findsNothing);
    final rect = tester.getRect(find.byKey(const ValueKey('shell-status-bar')));
    expect(rect.width, lessThan(1280), reason: 'not across the page');
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
