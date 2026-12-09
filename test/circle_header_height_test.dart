import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/ui/circles/circle_face.dart';
import 'package:ghost_messaging/ui/circles/circle_list.dart';
import 'package:glacier/glacier.dart';

import 'circle_sample.dart';
import 'support/list_harness.dart';

/// A circle with no banner has a header as tall as one with a banner, the face, name and back arrow where they are on
/// a banner, over a plain panel of the page's tinted surface rather than a hole (Matt, 2026-12-09: "make spaces without
/// header banners still have the header banner take up the same space vertically as the ones with banners set").
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('ghost/voicefx'), (call) async => null);
  });

  // Any small PNG does for a banner's size.
  const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
  final m = sampleCircle.manifest;
  final pictured = sampleCircle.copyWith(manifest: m.next(extra: {...m.extra, 'bn': png}));
  final plain = sampleCircle;

  Future<void> draw(WidgetTester tester, TokenSheet sheet, {required bool banner, required bool wide, required bool dark, required bool rtl}) async {
    final size = wide ? const Size(320, 860) : const Size(412, 892);
    tester.view.physicalSize = size * 2.0;
    tester.view.devicePixelRatio = 2.0;
    tester.view.padding = wide ? FakeViewPadding.zero : const FakeViewPadding(top: 48, bottom: 32);
    addTearDown(tester.view.reset);
    final state = AppState()
      ..setTheme(dark ? 'dark' : 'light')
      ..setLook(Look.ghost);
    final c = banner ? pictured : plain;
    await tester.pumpWidget(AppScope(
      state: state,
      child: WidgetsApp(
        key: ValueKey('$banner-$wide-$dark-$rtl'),
        color: const Color(0xFF4F5BD5),
        debugShowCheckedModeBanner: false,
        pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
        builder: (context, child) => Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: GlacierTheme(
            sheet: sheet,
            attrs: ghostAttrs(state, wide ? 'desktop' : 'mobile'),
            typography: ghostTypography('noto'),
            child: InkOverrides(child: child!),
          ),
        ),
        home: CircleList(view: sampleCircleView(circle: c, wide: wide, onBack: () {})),
      ),
    ));
    await settle(tester);
  }

  /// Where the header's parts are: its ground, the circle's face, its name and the back arrow.
  Map<String, Rect> parts(WidgetTester tester) => {
        'ground': tester.getRect(find.byKey(const ValueKey('circle-banner-strip'))),
        'face': tester.getRect(find.descendant(of: find.byType(CirclePage), matching: find.byType(CircleFace)).last),
        'name': tester.getRect(find.text('Night Owls').first),
        'back': tester.getRect(find.byKey(const ValueKey('page-back'))),
        'list': tester.getRect(find.byType(Scrollable).last),
      };

  for (final wide in [false, true]) {
    for (final dark in [false, true]) {
      for (final rtl in [false, true]) {
        final named = '${wide ? 'sidebar' : 'phone'} ${dark ? 'dark' : 'light'}${rtl ? ' mirrored' : ''}';
        testWidgets('with or without a banner the header is as tall, its parts in the same places: $named', (tester) async {
          await tester.runAsync(_fonts);
          final sheet = await loadSheet(tester);
          await draw(tester, sheet, banner: true, wide: wide, dark: dark, rtl: rtl);
          expect(tester.takeException(), isNull);
          final withBanner = parts(tester);
          await draw(tester, sheet, banner: false, wide: wide, dark: dark, rtl: rtl);
          expect(tester.takeException(), isNull);
          final without = parts(tester);
          for (final part in withBanner.keys) {
            expect(without[part], withBanner[part], reason: '$part where it is with a banner');
          }
          expect(withBanner['ground']!.height, greaterThan(110), reason: 'the banner\'s full height, not the old short header');
          // Mirrored, the back arrow and the face start from the right.
          expect(withBanner['back']!.center.dx < withBanner['name']!.center.dx, !rtl, reason: 'the arrow before the name in the reading direction');
          // Not a hole: a plain panel of the page's tinted surface, not the circle's colour.
          final panel = tester.widget<DecoratedBox>(find.byKey(const ValueKey('circle-banner-plain')));
          final deco = panel.decoration as BoxDecoration;
          expect(deco.gradient, isNull, reason: 'no wash of the circle\'s colour');
          final t = tester.element(find.byKey(const ValueKey('circle-banner-plain'))).tokens;
          expect(deco.color, t.color('app-paper-2'));
          expect(deco.color, isNot(t.color('glacier-bg')), reason: 'set apart from the page by tone');

          // Drawn into test/shots/ with `--update-goldens`, both kinds side by side in name.
          if (autoUpdateGoldenFiles && !(wide && rtl)) {
            final shot = 'circle-header-${wide ? 'sidebar' : 'phone'}-${dark ? 'dark' : 'light'}${rtl ? '-rtl' : ''}';
            await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/$shot-plain.png'));
            await draw(tester, sheet, banner: true, wide: wide, dark: dark, rtl: rtl);
            await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/$shot-banner.png'));
          }
          await tester.pump(const Duration(seconds: 1));
        });
      }
    }
  }
}

Future<void> _fonts() async {
  for (final (name, file) in [('Inter Variable', 'assets/fonts/InterVariable-latin.ttf'), ('JetBrains Mono Variable', 'assets/fonts/JetBrainsMonoVariable-latin.ttf'), ('Arimo', 'assets/fonts/ArimoVariable.ttf'), ('Ghost Emoji Noto', 'assets/emoji/NotoColor.ttf')]) {
    await (FontLoader(name)..addFont(File(file).readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)))).load();
  }
}
