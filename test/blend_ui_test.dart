import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/ui/circles/blend_ui.dart';
import 'package:ghost_messaging/ui/circles/circle_list.dart';
import 'package:ghost_messaging/ui/circles/circle_view.dart';
import 'package:ghost_messaging/voice/voice.dart';
import 'package:glacier/glacier.dart';

/// A blend's look (lib/ui/circles/blend_ui.dart): its mark of three circles of light, the circle tag beside a name, and
/// a blend's row in a circle's list, in every look, light and dark. THEME_SHOTS=1 keeps pictures in build/themes/blend.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final shots = Platform.environment['THEME_SHOTS'] == '1';
  late TokenSheet sheet;

  setUpAll(() async {
    Future<void> family(String name, String file) async {
      final loader = FontLoader(name)..addFont(File(file).readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
      await loader.load();
    }

    await family('Inter Variable', 'assets/fonts/InterVariable-latin.ttf');
    await family('Arimo', 'assets/fonts/ArimoVariable.ttf');
    sheet = await loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css']);
    installSettingsStyles(sheet);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
  });

  Future<void> draw(WidgetTester tester, Widget child, {required Look look, required String theme}) async {
    tester.view.physicalSize = const Size(360, 300) * 2.0;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final app = AppState()
      ..setTheme(theme)
      ..setLook(look);
    await tester.pumpWidget(AppScope(
      state: app,
      child: WidgetsApp(
        key: ValueKey('${look.name}-$theme'),
        color: const Color(0xFF4F5BD5),
        debugShowCheckedModeBanner: false,
        builder: (context, _) => GlacierTheme(sheet: sheet, attrs: ghostAttrs(app, 'mobile'), typography: ghostTypography('noto'), child: InkOverrides(child: Builder(builder: (context) => Container(color: context.tokens.color('glacier-bg'), child: child)))),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));
  }

  const seed = '7171717171717171717171717171717171717171717171717171717171717171';
  final space = const CircleSpace(seed: seed, name: 'Owls × Rockets').withBlendHost(BlendHost.fresh());
  Widget sample() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 16),
        const Row(children: [SizedBox(width: 16), BlendBadge(size: 18), SizedBox(width: 12), BlendBadge(size: 30), SizedBox(width: 12), BlendBadge(size: 30, live: true), SizedBox(width: 12), BlendMark(size: 40)]),
        const SizedBox(height: 16),
        const Row(children: [
          SizedBox(width: 16),
          CircleTagChip(tag: BlendTag(id: 'h', name: 'Night Owls', hue: 'purple'), small: true),
          SizedBox(width: 8),
          CircleTagChip(tag: BlendTag(id: 'a1', name: 'Rockets', hue: 'coral'), small: true),
          SizedBox(width: 8),
          CircleTagChip(tag: BlendTag(id: 'b2', name: 'Comets', hue: 'mint')),
        ]),
        const SizedBox(height: 12),
        CircleSpaceTile(
          space: CircleSpaceView(space: space, channel: VoiceChannel(seed: seed, name: space.name, circle: 'c', blend: true), unread: 2, lastMessage: 'Ben: anyone up for a game?'),
          onPress: () {},
        ),
      ]);

  for (final look in Look.values) {
    testWidgets('a blend\'s mark, its tags and its row draw in ${look.name}', (tester) async {
      for (final theme in [if (look.light) 'light', if (look.dark) 'dark']) {
        await draw(tester, sample(), look: look, theme: theme);
        expect(tester.takeException(), isNull, reason: '${look.name} $theme');
        expect(find.byType(BlendMark), findsNWidgets(5));
        expect(find.text('Rockets'), findsOneWidget);
        if (shots) {
          final element = find.byType(WidgetsApp).evaluate().single;
          await tester.runAsync(() async {
            final image = await captureImage(element);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            image.dispose();
            final file = File('build/themes/blend/${look.name}-$theme.png');
            file.parent.createSync(recursive: true);
            file.writeAsBytesSync(png!.buffer.asUint8List());
          });
        }
      }
    });
  }

  test('the three circles meet in the middle, each the same size, the box holding them all', () {
    for (final s in [18.0, 40.0]) {
      final at = BlendMarkPainter.centres(s), r = BlendMarkPainter.radius(s);
      final middle = Offset(at.map((c) => c.dx).reduce((a, b) => a + b) / 3, at.map((c) => c.dy).reduce((a, b) => a + b) / 3);
      for (final c in at) {
        expect((c - middle).distance, lessThan(r), reason: 'every circle covers the middle, where all three add up to white');
        expect(c.dx - r, greaterThanOrEqualTo(0));
        expect(c.dx + r, lessThanOrEqualTo(s));
        expect(c.dy - r, greaterThanOrEqualTo(0));
        expect(c.dy + r, lessThanOrEqualTo(s + 0.01));
      }
    }
  });
}
