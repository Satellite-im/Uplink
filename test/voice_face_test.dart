import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/accent.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/ui/ripple_avatar.dart';
import 'package:glacier/glacier.dart';

// A face in a call takes its look's shape, and its talking rings with it (lib/ui/ripple_avatar.dart, lib/ui/dialup/
// parts.dart's VoiceFace; Matt, 2026-11-27: "in voice chat I should have the square icons with the talking wobbles
// being square like they are in the sidebar and make the profile pictures a squircle with the same texture outline we
// use for the user profile pictures"): round where faces are round, square in Dial-Up, and in Runestone with a
// resource pack a squircle in the pack's own frame. It was a circle with round rings in every look.
//
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // A picture fills a round face to its edge, with the ring drawn over its rim (Matt, 2026-11-28, of his own face
  // while he waited alone in a space: "for some reason my profile is squared and getting cut off"). The ring was a
  // border of the face's own decoration, and a decoration's border holds what is inside it in by its width: so the
  // picture was laid out as a square inside the ring, its corners cut off by the circle and its four sides left flat,
  // short of the edge, with the ring showing only in the four slivers past them.
  testWidgets('a picture fills a round face under its ring, not a square inside it', (tester) async {
    final accents = (await tester.runAsync(AccentSheets.load))!;
    final app = AppState()..setLook(Look.values.first);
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
