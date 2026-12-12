import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter_test/flutter_test.dart';

/// The pictures in test/shots are taken on a Mac, and another platform draws the edges of text's letters its own way:
/// on Linux (tool/ci/messaging-tests.yml, Ubuntu's runners) up to 2.98% of a screen's pixels differ from the Mac's, all
/// of them in the letters (2026-12-11). So off a Mac a pixel counts as different only where neither picture has anything
/// like it right there or beside it, which an edge drawn bolder or lighter has and something moved, gone or come hasn't;
/// and a picture passes with at most [most] of them. Past that it fails as on the Mac, with the same pictures of the
/// difference in test/failures. On a Mac, as exact as ever.
class OffTheMac extends LocalFileComparator {
  OffTheMac(super.testFile);

  /// The share of a picture's pixels that may have nothing like them in the Mac's.
  static const most = 0.0001;

  /// How far apart two colours are still alike, of 255 in each of red, green, blue and alpha.
  static const _alike = 32;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final mac = await getGoldenBytes(golden);
    final result = await GoldenFileComparator.compareLists(imageBytes, mac);
    if (result.passed || await apart(imageBytes, Uint8List.fromList(mac)) <= most) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }

  /// The share of the pixels of two pictures that are like nothing within a pixel of them in the other; 1 for pictures
  /// of two sizes.
  static Future<double> apart(Uint8List one, Uint8List other) async {
    Future<(int, int, Uint8List)> pixels(Uint8List png) async {
      final codec = await ui.instantiateImageCodec(png);
      final image = (await codec.getNextFrame()).image;
      final bytes = (await image.toByteData())!;
      final out = (image.width, image.height, bytes.buffer.asUint8List());
      image.dispose();
      codec.dispose();
      return out;
    }

    final (w, h, a) = await pixels(one);
    final (w2, h2, b) = await pixels(other);
    if (w != w2 || h != h2) return 1;
    // Whether [p] at (x, y) is between the darkest and the lightest [q] has within a pixel of there, in every channel.
    bool like(Uint8List p, Uint8List q, int x, int y) {
      for (var c = 0; c < 4; c++) {
        var low = 255, high = 0;
        for (var j = math.max(0, y - 1); j <= math.min(h - 1, y + 1); j++) {
          for (var i = math.max(0, x - 1); i <= math.min(w - 1, x + 1); i++) {
            final v = q[(j * w + i) * 4 + c];
            if (v < low) low = v;
            if (v > high) high = v;
          }
        }
        final v = p[(y * w + x) * 4 + c];
        if (v < low - _alike || v > high + _alike) return false;
      }
      return true;
    }

    var count = 0;
    for (var n = 0, at = 0; n < w * h; n++, at += 4) {
      if (a[at] == b[at] && a[at + 1] == b[at + 1] && a[at + 2] == b[at + 2] && a[at + 3] == b[at + 3]) continue;
      if (!like(a, b, n % w, n ~/ w) && !like(b, a, n % w, n ~/ w)) count++;
    }
    return count / (w * h);
  }
}
