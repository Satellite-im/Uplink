import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/accent.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/packs/resource_pack.dart';
import 'package:ghost_messaging/ui/dialup/dialup.dart';
import 'package:ghost_messaging/ui/ripple_avatar.dart';
import 'package:glacier/glacier.dart';

import 'resource_pack_test.dart' show madePack;

// A face in a call takes its look's shape, and its talking rings with it (lib/ui/ripple_avatar.dart, lib/ui/dialup/
// parts.dart's VoiceFace; Matt, 2026-11-27: "in voice chat I should have the square icons with the talking wobbles
// being square like they are in the sidebar and make the profile pictures a squircle with the same texture outline we
// use for the user profile pictures"): round where faces are round, square in Dial-Up, and in Runestone with a
// resource pack a squircle in the pack's own frame. It was a circle with round rings in every look.
//
// A picture, with VOICE_FACE_SHOTS=1: build/voice_face/<look>.png; THEME_PACK=<a pack's archive on this disk> draws
// Runestone with that pack in place of the flat one made here.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const entry = PackEntry(id: 'pack-made', name: 'Made', author: '', commit: '0000000000000000000000000000000000000000');

  Future<void> draw(WidgetTester tester, AccentSheets accents, Look look) async {
    final app = AppState()..setLook(look);
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: GlacierTheme(
        sheet: accents.of(app),
        attrs: ghostAttrs(app, 'desktop'),
        child: Builder(
          builder: (context) => ColoredBox(
            color: context.tokens.color('app-paper'),
            child: Center(
              child: RepaintBoundary(
                key: const ValueKey('shot'),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Row(mainAxisSize: MainAxisSize.min, spacing: 28, children: [
                    // Quiet with an initial, in a call and quiet, talking with an initial, talking with a picture, small.
                    const RippleAvatar(key: ValueKey('quiet'), name: 'Kevin', level: 0, size: 38),
                    const RippleAvatar(key: ValueKey('ringed'), name: 'Kevin', level: 0, size: 38, ringed: true),
                    const RippleAvatar(key: ValueKey('talking'), name: 'Maya', level: 0.5, size: 38),
                    RippleAvatar(key: const ValueKey('picture'), name: 'Matt', level: 0.5, size: 52, child: Image.file(File('assets/stickers/party/03.webp'), width: 52, height: 52, fit: BoxFit.cover)),
                    RippleAvatar(key: const ValueKey('small'), name: 'Matt', level: 0.5, size: 28, child: Image.file(File('assets/stickers/party/03.webp'), width: 28, height: 28, fit: BoxFit.cover)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 120));
    }
    expect(tester.takeException(), isNull, reason: look.name);
    if (Platform.environment['VOICE_FACE_SHOTS'] != '1') return;
    final element = find.byKey(const ValueKey('shot')).evaluate().single;
    await tester.runAsync(() async {
      final image = await (element.renderObject! as RenderRepaintBoundary).toImage(pixelRatio: 3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      File('build/voice_face/${look.name}.png')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  double? cornerOf(WidgetTester tester, String key) => tester.widget<VoiceRipples>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(VoiceRipples))).corner;
  Finder inside(String key, Finder what) => find.descendant(of: find.byKey(ValueKey(key)), matching: what);
  final squircle = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is SquirclePainter);
  final green = find.descendant(of: find.byType(TalkingLine), matching: find.byWidgetPredicate((w) => w is DecoratedBox && (w.decoration as BoxDecoration).border != null && w.child == null));

  testWidgets('round where faces are round, square in Dial-Up, a squircle in the pack\'s frame in Runestone', (tester) async {
    final accents = (await tester.runAsync(AccentSheets.load))!;
    addTearDown(() => ResourcePacks.instance.current = null);

    // A look of round faces: as it was.
    await draw(tester, accents, Look.values.firstWhere((l) => l != Look.dialup && l != Look.runestone));
    for (final key in ['quiet', 'talking', 'picture']) {
      expect(cornerOf(tester, key), isNull, reason: key);
      expect(inside(key, find.byType(VoiceFace)), findsNothing, reason: key);
    }

    // Dial-Up: square in the sunken ring, square rings, and the green line square round it while they talk.
    await draw(tester, accents, Look.dialup);
    for (final key in ['quiet', 'ringed', 'talking', 'picture', 'small']) {
      expect(cornerOf(tester, key), 0, reason: key);
      expect(inside(key, find.byType(DialupFace)), findsOneWidget, reason: key);
      expect(inside(key, squircle), findsNothing, reason: key);
    }
    expect(inside('quiet', green), findsNothing);
    for (final key in ['ringed', 'talking', 'picture']) {
      expect(tester.widget<DecoratedBox>(inside(key, green)).decoration, isA<BoxDecoration>().having((d) => d.borderRadius, 'corner', BorderRadius.zero), reason: key);
    }

    // Runestone with no pack fetched: Dial-Up's square, in flat stone.
    await draw(tester, accents, Look.runestone);
    expect(cornerOf(tester, 'talking'), 0);
    expect(inside('talking', squircle), findsNothing);

    // With a pack: each a squircle in the pack's orb, drawn out, the rings and the green line by its corner.
    final real = Platform.environment['THEME_PACK'];
    await tester.runAsync(() => ResourcePacks.instance.debugUse(entry, real == null ? madePack() : File(real).readAsBytesSync()));
    await draw(tester, accents, Look.runestone);
    for (final (key, size) in [('quiet', 38.0), ('ringed', 38.0), ('talking', 38.0), ('picture', 52.0), ('small', 28.0)]) {
      final corner = size * 17 / 44;
      expect(cornerOf(tester, key), corner, reason: key);
      expect(inside(key, squircle), findsOneWidget, reason: key);
      expect(inside(key, find.byWidgetPredicate((w) => w is CustomPaint && w.painter is OrbPainter)), findsNothing, reason: '$key: not the round orb');
      // The picture or the initial is cut to the frame's inner corner, inside its ring.
      final cut = tester.widget<ClipRRect>(inside(key, find.byType(ClipRRect)));
      expect(cut.borderRadius, BorderRadius.circular(13 * (size / 44)), reason: key);
      expect(tester.getSize(inside(key, find.byType(ClipRRect))).width, lessThan(size - 4), reason: '$key: inside the ring');
      expect(tester.getSize(find.byKey(ValueKey(key))), Size.square(size), reason: '$key: takes a face\'s room and no more');
    }
    expect(inside('quiet', green), findsNothing);
    expect(tester.widget<DecoratedBox>(inside('talking', green)).decoration, isA<BoxDecoration>().having((d) => d.borderRadius, 'corner', BorderRadius.circular(38 * 17 / 44 + 2.5)), reason: 'outside the textured frame, not over it');
  });

  // A picture fills a round face to its edge, with the ring drawn over its rim (Matt, 2026-11-28, of his own face
  // while he waited alone in a space: "for some reason my profile is squared and getting cut off"). The ring was a
  // border of the face's own decoration, and a decoration's border holds what is inside it in by its width: so the
  // picture was laid out as a square inside the ring, its corners cut off by the circle and its four sides left flat,
  // short of the edge, with the ring showing only in the four slivers past them.
  testWidgets('a picture fills a round face under its ring, not a square inside it', (tester) async {
    final accents = (await tester.runAsync(AccentSheets.load))!;
    final app = AppState()..setLook(Look.values.firstWhere((l) => l != Look.dialup && l != Look.runestone));
    const size = 56.0, scale = 4.0, picture = Color(0xFFFF00FF);

    // The face as the pixels have it, [level] loud: (red, green, blue) at a point of it.
    Future<(int, int, int) Function(double x, double y)> drawn(double level) async {
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: GlacierTheme(
          sheet: accents.of(app),
          attrs: ghostAttrs(app, 'desktop'),
          child: Center(
            child: RepaintBoundary(
              key: const ValueKey('shot'),
              // As pictureOfSpace hands a picture over: as large as the face, with no shape of its own. All one colour
              // here, so that any point of it can be told from the ring and from the face's own ground.
              child: RippleAvatar(key: const ValueKey('face'), name: 'Matt', level: level, size: size, child: const SizedBox.square(key: ValueKey('picture'), dimension: size, child: ColoredBox(color: picture))),
            ),
          ),
        ),
      ));
      // Long enough for the ring to come up to their voice, or to go once they are quiet.
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      late final ByteData bytes;
      late final int width;
      await tester.runAsync(() async {
        final image = await (find.byKey(const ValueKey('shot')).evaluate().single.renderObject! as RenderRepaintBoundary).toImage(pixelRatio: scale);
        width = image.width;
        bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        image.dispose();
      });
      return (x, y) {
        final i = ((y * scale).round() * width + (x * scale).round()) * 4;
        return (bytes.getUint8(i), bytes.getUint8(i + 1), bytes.getUint8(i + 2));
      };
    }

    bool isPicture((int, int, int) c) => c.$1 > 200 && c.$2 < 60 && c.$3 > 200;
    bool isRing((int, int, int) c) => c.$2 > c.$1 + 40 && c.$2 > c.$3 + 40;
    // A point of the face [r] from its middle, [turn] of the way round (0 to its right, an eighth on a diagonal).
    (double, double) point(double r, double turn) => (size / 2 + r * math.cos(turn * 2 * math.pi), size / 2 - r * math.sin(turn * 2 * math.pi));

    // Talking: the ring is 2.5 wide, all the way round, and the picture is everything inside it.
    var at = await drawn(0.5);
    expect(tester.getSize(find.byKey(const ValueKey('face'))), const Size.square(size), reason: 'takes a face\'s room and no more');
    expect(tester.getSize(find.byKey(const ValueKey('picture'))), const Size.square(size), reason: 'the picture is the face\'s size, not held in by the ring');
    expect(isPicture(at(size / 2, size / 2)), isTrue, reason: 'the middle is the picture');
    for (var eighth = 0; eighth < 8; eighth++) {
      final turn = eighth / 8;
      final (rx, ry) = point(size / 2 - 1.25, turn);
      expect(isRing(at(rx, ry)), isTrue, reason: 'the ring is whole ${eighth * 45} degrees round, not under the picture\'s corner: ${at(rx, ry)}');
      final (px, py) = point(size / 2 - 4.5, turn);
      expect(isPicture(at(px, py)), isTrue, reason: 'the picture reaches the ring ${eighth * 45} degrees round, not cut flat short of it: ${at(px, py)}');
    }

    // Quiet: the picture is the same size (it does not grow and shrink as the ring thins and thickens with their
    // voice), and round to within the face's hairline.
    at = await drawn(0);
    expect(tester.getSize(find.byKey(const ValueKey('picture'))), const Size.square(size));
    for (var eighth = 0; eighth < 8; eighth++) {
      final (px, py) = point(size / 2 - 2.5, eighth / 8);
      expect(isPicture(at(px, py)), isTrue, reason: 'quiet, the picture is round ${eighth * 45} degrees round: ${at(px, py)}');
    }
  });
}
