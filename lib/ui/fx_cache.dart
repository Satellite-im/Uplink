import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// The worn pieces drawn once a moment and stamped wherever they are shown (Matt, 2026-12-04: "any chat where my profile
/// nameplate is rendered is laggy same with the profile border we need to significantly improve the performance of
/// them").
///
/// A nameplate or a frame is drawn from code: blurs, layers, the plate shader. The phone's renderer keeps nothing
/// between frames, so a chat scrolling past twenty of one person's messages drew all of that twenty times a frame. Here
/// each look, at each size, is drawn into a picture once per tick of the app's clock (30 a second; once for good where it
/// is still), and every copy on screen draws that picture: one image a frame each, whatever the piece is made of.
abstract final class FxCache {
  /// How many looks are kept, the oldest let go first.
  static const _keep = 48;

  static final _held = <Object, ({Object tick, ui.Image image})>{};

  /// Off, each copy draws itself as before (for a test that compares the two).
  static bool enabled = true;

  /// How many pictures have been drawn, for a test.
  static int drawn = 0;

  /// Draws what [draw] paints across [size] onto [canvas], from the picture held for [look] at [tick] where there is
  /// one, else drawn now at [dpr] pixels a point, [bleed] round the box for what reaches past it.
  static void paint(Canvas canvas, Size size, {required Object look, required Object tick, required double dpr, required EdgeInsets bleed, required void Function(Canvas canvas, Size size) draw}) {
    if (!enabled || size.isEmpty || !dpr.isFinite || dpr <= 0) return draw(canvas, size);
    final key = (look, size, dpr, bleed);
    var held = _held.remove(key);
    if (held == null || held.tick != tick) {
      final out = bleed.inflateRect(Offset.zero & size);
      final w = (out.width * dpr).ceil(), h = (out.height * dpr).ceil();
      if (w <= 0 || h <= 0 || w * h > 4096 * 4096) return draw(canvas, size);
      final recorder = ui.PictureRecorder();
      final c = Canvas(recorder)
        ..scale(dpr)
        ..translate(-out.left, -out.top);
      draw(c, size);
      final picture = recorder.endRecording();
      final image = picture.toImageSync(w, h);
      picture.dispose();
      held?.image.dispose();
      held = (tick: tick, image: image);
      drawn++;
    }
    _held[key] = held;
    while (_held.length > _keep) {
      final first = _held.keys.first;
      _held.remove(first)!.image.dispose();
    }
    final img = held.image;
    final out = bleed.inflateRect(Offset.zero & size);
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(out.left, out.top, img.width / dpr, img.height / dpr),
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  /// Lets every picture go (a test, or memory short).
  static void clear() {
    for (final h in _held.values) {
      h.image.dispose();
    }
    _held.clear();
  }
}
