import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/off_the_mac.dart';

/// The comparer of the tests' pictures off a Mac (test/support/off_the_mac.dart): what it forgives, an edge drawn
/// another way, and what it doesn't, anything moved, gone or come.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// A white screen of 200 by 100 with a small dark button, its edge of one pixel [edge] grey, its left side at [x];
  /// none where that is null.
  Future<double> apart(int? x, int? x2, {int edge = 20, int edge2 = 20, int width = 200}) {
    img.Image screen(int? x, int edge, int w) {
      final out = img.Image(width: w, height: 100, numChannels: 4)..clear(img.ColorRgba8(255, 255, 255, 255));
      if (x == null) return out;
      img.fillRect(out, x1: x, y1: 40, x2: x + 11, y2: 51, color: img.ColorRgba8(edge, edge, edge, 255));
      return img.fillRect(out, x1: x + 1, y1: 41, x2: x + 10, y2: 50, color: img.ColorRgba8(20, 20, 20, 255));
    }

    return OffTheMac.apart(img.encodePng(screen(x, edge, 200)), img.encodePng(screen(x2, edge2, width)));
  }

  test('the same picture, and one whose edges are drawn lighter or bolder, are not apart', () async {
    expect(await apart(50, 50), 0);
    expect(await apart(50, 50, edge: 120, edge2: 200), 0);
    expect(await apart(50, 50, edge: 20, edge2: 235), 0);
  });

  test('a button of 12 pixels moved by three, gone or come is; and two sizes are wholly', () async {
    for (final (a, b) in const <(int?, int?)>[(50, 53), (50, null), (null, 50)]) {
      expect(await apart(a, b), greaterThan(OffTheMac.most), reason: '$a, $b');
    }
    expect(await apart(50, 50, width: 201), 1);
  });
}
