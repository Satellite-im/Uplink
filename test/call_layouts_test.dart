// How a call's people are laid out where there are a great many (lib/ui/call_layouts.dart; Matt, 2026-12-04: "keep the
// call controls the same but make the background black on it and come up with a few alternate versions for calls that
// automaticlaly fits a lot of users").
//
// The arithmetic first, for 1 to 60 people in rooms from a wide window's to one too small for anything: nothing
// spills, nobody is dropped without a count that says so, and nothing is drawn under its least size. Then the pages
// themselves, a space's call and a friend's or a group's, on a phone, in a computer's pane and in a window: everyone
// is drawn or counted in every layout, the ground is black in every look, and the call's buttons are the same
// buttons in the same places whatever the layout.
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/ui/call_layouts.dart';
import 'package:ghost_messaging/ui/screen_share.dart';
import 'package:ghost_messaging/ui/space_designs/space_design.dart';
import 'package:ghost_messaging/ui/space_designs/telegram.dart';
import 'package:ghost_messaging/ui/text_scale.dart';
import 'package:ghost_messaging/ui/tile_grid.dart' show tileAspect;
import 'package:ghost_messaging/ui/voice_screen.dart';
import 'package:ghost_messaging/voice/channels.dart';
import 'package:ghost_messaging/voice/voice.dart';
import 'package:glacier/glacier.dart';

import 'support/call_crowd.dart';
import 'support/drawn_ink.dart';
import 'support/space_call_harness.dart';

/// The rooms the arithmetic is tried in: a phone's, a phone's with the keyboard up, a pane's over its chat, a tall
/// pane's, a window's, a large screen's, and ones too small for most things or for anything.
const rooms = [Size(388, 596), Size(388, 300), Size(296, 420), Size(876, 250), Size(876, 560), Size(1256, 640), Size(1890, 960), Size(380, 240), Size(300, 40), Size(240, 120), Size(100, 70), Size(60, 40)];
const eps = 1e-6;
const black = Color(0xFF000000);

SpacePerson person(String id, {bool me = false, bool video = false, bool muted = false, bool music = false}) => SpacePerson(id: id, name: id, me: me, video: video, muted: muted, doing: music ? 'A song' : null);

void main() {
  group('the arithmetic', () {
    test('a grid of 1 to 60: everyone has a tile or is counted, nothing spills, no tile under the least or out of shape', () {
      for (final room in rooms) {
        for (final tallest in [3 / 4, 1.0]) {
          var before = double.infinity;
          for (var n = 1; n <= 60; n++) {
            final f = fitCallGrid(room, n, tallest: tallest);
            final why = '$n in $room, no taller than $tallest';
            expect(f.shown + f.more, n, reason: why);
            if (f.tile == Size.zero) {
              expect(f.shown, 0, reason: why);
              continue;
            }
            expect(f.tile.width, greaterThanOrEqualTo(leastCallTile.width - eps), reason: why);
            expect(f.tile.height, greaterThanOrEqualTo(leastCallTile.height - eps), reason: why);
            expect(f.tile.width / f.tile.height, inInclusiveRange(tallest - eps, tileAspect + eps), reason: why);
            expect(f.cols * f.tile.width + 8 * (f.cols - 1), lessThanOrEqualTo(room.width + eps), reason: why);
            expect(f.rows * f.tile.height + 8 * (f.rows - 1), lessThanOrEqualTo(room.height + eps), reason: why);
            final cells = f.shown + (f.more > 0 ? 1 : 0);
            expect(cells, lessThanOrEqualTo(f.cols * f.rows), reason: why);
            expect(cells, greaterThan(f.cols * (f.rows - 1)), reason: 'no empty row: $why');
            if (f.more == 0) {
              // More people never get larger tiles.
              final area = f.tile.width * f.tile.height;
              expect(area, lessThanOrEqualTo(before + eps), reason: why);
              before = area;
              continue;
            }
            expect(f.more, greaterThanOrEqualTo(2), reason: 'a count of one would be that one\'s own tile: $why');
            expect(cells, f.cols * f.rows, reason: 'the room is full before anyone is only counted: $why');
            // And nobody is only counted while the room could hold everyone at the least size, however arranged.
            for (var cols = 1; cols <= n; cols++) {
              final rows = (n / cols).ceil();
              final fits = cols * leastCallTile.width + 8 * (cols - 1) <= room.width && rows * leastCallTile.height + 8 * (rows - 1) <= room.height;
              expect(fits, isFalse, reason: '$cols across would hold them: $why');
            }
          }
        }
      }
      // A phone's room: 4 across for 25, each at the least; at 50 the room is full, the last tile the count.
      final some = fitCallGrid(const Size(388, 510), 25);
      expect((some.cols, some.rows, some.shown, some.more), (4, 7, 25, 0));
      expect(some.tile.width, closeTo(leastCallTile.width, eps));
      final many = fitCallGrid(const Size(388, 510), 50);
      expect((many.cols, many.rows, many.shown, many.more), (4, 7, 27, 23));
      // Nobody, and a room for nothing.
      expect(fitCallGrid(const Size(388, 510), 0).shown, 0);
      expect(fitCallGrid(const Size(60, 40), 7), (cols: 0, rows: 0, tile: Size.zero, shown: 0, more: 7));
    });

    // GMFB-71 (Matt: "Videos are still rectangular on mobile and don't show the whole camera resolution"): a phone's
    // tile is the shape of the picture in it.
    test('a phone\'s tile of a picture: the picture\'s own shape, as large as its place holds, or none where that is too small to be a tile', () {
      const shapes = [9 / 16, 3 / 4, 1.0, 4 / 3, 16 / 9];
      for (final cell in [...rooms, const Size(388, 294), const Size(190, 338), const Size(190, 134), const Size(124, 220), leastCallTile]) {
        for (final shape in shapes) {
          final t = fitPictureTile(cell, shape);
          final why = 'a picture of $shape in $cell';
          final whole = cell.width > cell.height * shape ? Size(cell.height * shape, cell.height) : Size(cell.width, cell.width / shape);
          if (t == null) {
            expect(whole.width < leastCallTile.width || whole.height < leastCallTile.height, isTrue, reason: 'none only where it would be under the least: $why');
            continue;
          }
          expect(t.width / t.height, closeTo(shape, 1e-9), reason: why);
          expect(t.width, lessThanOrEqualTo(cell.width + eps), reason: why);
          expect(t.height, lessThanOrEqualTo(cell.height + eps), reason: why);
          expect((t.width - cell.width).abs() < eps || (t.height - cell.height).abs() < eps, isTrue, reason: 'as large as its place holds: $why');
          expect(t.width, greaterThanOrEqualTo(leastCallTile.width - eps), reason: why);
          expect(t.height, greaterThanOrEqualTo(leastCallTile.height - eps), reason: why);
        }
      }
      // An upright phone's picture in a wide place stands in the middle of it, as tall as it; a computer's across it.
      expect(fitPictureTile(const Size(388, 294), 9 / 16), const Size(294 * 9 / 16, 294));
      expect(fitPictureTile(const Size(388, 294), 16 / 9), const Size(388, 388 * 9 / 16));
      // Too narrow so to be a tile: its place, the picture cut to it.
      expect(fitPictureTile(const Size(190, 134), 9 / 16), isNull);
      expect(fitPictureTile(leastCallTile, 9 / 16), isNull);
      // No shape to speak of, or no place.
      for (final shape in [0.0, -1.0, double.nan, double.infinity]) {
        expect(fitPictureTile(const Size(388, 294), shape), isNull, reason: '$shape');
      }
      expect(fitPictureTile(Size.zero, 9 / 16), isNull);
    });

    test('a phone\'s grid tries its pictures\' own shapes: two upright phones side by side, and never a tile under the least', () {
      expect(pictureShapes(const []), isNull);
      expect(pictureShapes(const [0, double.nan, -2]), isNull);
      expect(pictureShapes(const [9 / 16]), (widest: 9 / 16, tallest: 9 / 16));
      expect(pictureShapes(const [9 / 16, 16 / 9, 4 / 3]), (widest: 16 / 9, tallest: 9 / 16));
      // Kept between an upright phone's and a wide screen's.
      expect(pictureShapes(const [0.3, 3]), (widest: 16 / 9, tallest: 9 / 16));
      const phone = Size(388, 596);
      // Two upright phones' pictures: side by side at their own shape, each larger than one over the other would be.
      final pair = fitCallGrid(phone, 2, tallest: 9 / 16, widest: 9 / 16);
      expect((pair.cols, pair.rows, pair.more), (2, 1, 0));
      expect(pair.tile.width, 190);
      expect(pair.tile.width / pair.tile.height, closeTo(9 / 16, 1e-9));
      final stacked = fitPictureTile(fitCallGrid(phone, 2).tile, 9 / 16)!;
      expect(pair.tile.width * pair.tile.height, greaterThan(stacked.width * stacked.height * 1.25), reason: 'more of the screen is picture: $pair against $stacked');
      // An upright phone's and a computer's: one over the other, each in a place its own picture can be whole in.
      final mixed = fitCallGrid(phone, 2, tallest: 9 / 16, widest: 16 / 9);
      expect((mixed.cols, mixed.rows), (1, 2));
      // Whatever shapes are asked for, in every room: everyone has a tile or is counted (never more than there are),
      // nothing is past the room, and no tile is under the least. Where everyone has one, each is within the shapes
      // asked for, or, where no number across gives such a tile as large as the least, within those and the grid's own.
      for (final room in rooms) {
        for (final (tallest, widest) in [(9 / 16, 9 / 16), (3 / 4, 3 / 4), (9 / 16, 3 / 4), (9 / 16, 16 / 9), (4 / 3, 4 / 3), (16 / 9, 16 / 9)]) {
          for (var n = 1; n <= 60; n++) {
            final f = fitCallGrid(room, n, tallest: tallest, widest: widest);
            final why = '$n in $room, pictures from $tallest to $widest';
            expect(f.shown + f.more, n, reason: why);
            expect(f.shown, inInclusiveRange(0, n), reason: why);
            expect(f.more, greaterThanOrEqualTo(0), reason: why);
            if (f.tile == Size.zero) {
              expect(f.shown, 0, reason: why);
              continue;
            }
            expect(f.tile.width, greaterThanOrEqualTo(leastCallTile.width - eps), reason: why);
            expect(f.tile.height, greaterThanOrEqualTo(leastCallTile.height - eps), reason: why);
            expect(f.cols * f.tile.width + 8 * (f.cols - 1), lessThanOrEqualTo(room.width + eps), reason: why);
            expect(f.rows * f.tile.height + 8 * (f.rows - 1), lessThanOrEqualTo(room.height + eps), reason: why);
            if (f.more > 0) {
              expect(f.more, greaterThanOrEqualTo(2), reason: 'a count of one would be that one\'s own tile: $why');
              continue;
            }
            final shape = f.tile.width / f.tile.height;
            if (shape >= tallest - eps && shape <= widest + eps) continue;
            expect(shape, inInclusiveRange(math.min(tallest, 3 / 4) - eps, math.max(widest, tileAspect) + eps), reason: why);
            // Not of the shapes asked for: then no number across has tiles of them as large as the least.
            for (var cols = 1; cols <= n; cols++) {
              final rows = (n / cols).ceil();
              final w = (room.width - 8 * (cols - 1)) / cols, h = (room.height - 8 * (rows - 1)) / rows;
              if (w < leastCallTile.width || h < leastCallTile.height) continue;
              final asked = w > h * widest ? Size(h * widest, h) : (w < h * tallest ? Size(w, w / tallest) : Size(w, h));
              expect(asked.width < leastCallTile.width - eps || asked.height < leastCallTile.height - eps, isTrue, reason: '$cols across would do: $why');
            }
          }
        }
      }
    });

    // One person's camera is not to make every tile in the call the shape of its picture.
    test('a phone\'s grid keeps whichever of its two grids fills more of the room: one camera among faces changes nobody\'s tile, a call of cameras has cells their shape', () {
      const phone = Size(388, 596), upright = 9 / 16, wide = 16 / 9;
      CallFit of(int n, List<double> shapes) => fitPicturedGrid(phone, n, shapes);
      // What a fit fills: a face's tile its cell, a picture's the largest of its shape there, and nothing where cut.
      double filled(CallFit f, int n, List<double> shapes) {
        var sum = (n - shapes.length) * f.tile.width * f.tile.height;
        for (final s in shapes) {
          final t = fitPictureTile(f.tile, s);
          if (t != null) sum += t.width * t.height;
        }
        return sum;
      }

      // No picture's shape known: the grid as ever.
      for (var n = 1; n <= 30; n++) {
        expect(of(n, const []), fitCallGrid(phone, n), reason: '$n');
        expect(of(n, const [0, double.nan]), fitCallGrid(phone, n), reason: '$n');
      }
      // Two upright phones: side by side, each tile its picture's shape.
      final pair = of(2, const [upright, upright]);
      expect((pair.cols, pair.rows), (2, 1));
      expect(pair.tile.width / pair.tile.height, closeTo(upright, 1e-9));
      // An upright phone's and a computer's: one over the other.
      expect((of(2, const [upright, wide]).cols, of(2, const [upright, wide]).rows), (1, 2));
      // Four upright phones: two by two, upright.
      final four = of(4, const [upright, upright, upright, upright]);
      expect((four.cols, four.rows), (2, 2));
      expect(four.tile.width / four.tile.height, closeTo(upright, 1e-9));
      // Six with one camera on, upright or wide: the grid of six faces, to the pixel, the camera's tile inside its
      // cell. The same with two on.
      for (final shapes in const [[upright], [wide], [4 / 3], [upright, upright], [upright, wide], [wide, wide]]) {
        expect(of(6, shapes), fitCallGrid(phone, 6), reason: '$shapes');
      }
      // Two, one camera on: one over the other as before it came on, the face's tile the whole of its cell.
      expect(of(2, const [upright]), fitCallGrid(phone, 2));
      // Six, five of them upright phones: three across, upright, which a grid of faces is not.
      final five = of(6, const [upright, upright, upright, upright, upright]);
      expect(five.tile.width / five.tile.height, closeTo(upright, 1e-9));
      expect(five, isNot(fitCallGrid(phone, 6)));
      // Six computers' cameras: the wide tiles together, not each in the middle of a cell twice as tall.
      final wides = of(6, const [wide, wide, wide, wide, wide, wide]);
      expect(wides.tile.width / wides.tile.height, closeTo(wide, 1e-9));
      // Twelve, three of them upright: as a grid of faces their pictures would be cut to their cells (too narrow so to
      // be tiles), so the cells are upright and they are whole.
      final twelve = of(12, const [upright, upright, upright]);
      expect(fitPictureTile(fitCallGrid(phone, 12).tile, upright), isNull);
      expect(twelve.tile.width / twelve.tile.height, closeTo(upright, 1e-9));
      expect(twelve.more, 0);
      // In every room, for every mix: it is one of the two grids; everyone has a tile where either gives everyone
      // one; and it fills no less than the other does.
      for (final room in rooms) {
        for (var n = 1; n <= 40; n++) {
          for (final shapes in <List<double>>[
            [upright],
            [wide],
            [for (var i = 0; i < n; i++) upright],
            [for (var i = 0; i < n; i++) wide],
            [for (var i = 0; i < (n / 2).ceil(); i++) i.isEven ? upright : wide],
            [for (var i = 0; i < (n / 3).ceil(); i++) upright],
            [for (var i = 0; i < n; i++) 3 / 4],
          ]) {
            if (shapes.length > n) continue;
            final why = '$n in $room with pictures $shapes';
            final plain = fitCallGrid(room, n), range = pictureShapes(shapes)!;
            final pictured = fitCallGrid(room, n, widest: range.widest, tallest: range.tallest);
            final kept = fitPicturedGrid(room, n, shapes);
            expect(kept == plain || kept == pictured, isTrue, reason: why);
            expect(kept.shown + kept.more, n, reason: why);
            bool holds(CallFit f) => f.more == 0 && f.tile != Size.zero;
            if (holds(plain) || holds(pictured)) expect(holds(kept), isTrue, reason: 'everyone has a tile: $why');
            if (holds(plain) && holds(pictured)) {
              final other = kept == pictured ? plain : pictured;
              expect(filled(kept, n, shapes), greaterThanOrEqualTo(filled(other, n, shapes) * 0.999), reason: why);
            }
            if (kept.tile != Size.zero) {
              expect(kept.tile.width, greaterThanOrEqualTo(leastCallTile.width - eps), reason: why);
              expect(kept.tile.height, greaterThanOrEqualTo(leastCallTile.height - eps), reason: why);
            }
          }
        }
      }
    });

    test('a field of faces for 1 to 60: no face under 44 or over 112, rows as even as they come, never fewer than the grid shows', () {
      for (final room in rooms) {
        for (var n = 1; n <= 60; n++) {
          final f = fitCallFaces(room, n);
          final why = '$n in $room';
          expect(f.shown + f.more, n, reason: why);
          expect(f.shown, greaterThanOrEqualTo(fitCallGrid(room, n).shown), reason: 'faces hold at least what tiles do: $why');
          if (f.face == 0) {
            expect(f.shown, 0, reason: why);
            continue;
          }
          expect(f.face, inInclusiveRange(leastCallFace, mostCallFace), reason: why);
          expect(f.cols * f.cell.width + 8 * (f.cols - 1), lessThanOrEqualTo(room.width + eps), reason: why);
          expect(f.rows * f.cell.height + 10 * (f.rows - 1), lessThanOrEqualTo(room.height + eps), reason: why);
          final cells = f.shown + (f.more > 0 ? 1 : 0);
          expect(cells, lessThanOrEqualTo(f.cols * f.rows), reason: why);
          expect(cells, greaterThan(f.cols * (f.rows - 1)), reason: 'no empty row: $why');
          if (f.more > 0) {
            expect(f.face, leastCallFace, reason: 'faces are at their smallest before anyone is only counted: $why');
            expect(f.more, greaterThanOrEqualTo(2), reason: why);
            expect(cells, f.cols * f.rows, reason: why);
          }
        }
      }
      // A taller line for the names (a larger text size): each cell is that much taller, and still nothing is past
      // the room and everyone is accounted for.
      for (final room in rooms) {
        for (var n = 1; n <= 60; n++) {
          final f = fitCallFaces(room, n, name: 38);
          expect(f.shown + f.more, n, reason: '$n in $room, a taller name');
          if (f.face == 0) continue;
          expect(f.cell.height, f.face + 38, reason: '$n in $room, a taller name');
          expect(f.rows * f.cell.height + 10 * (f.rows - 1), lessThanOrEqualTo(room.height + eps), reason: '$n in $room, a taller name');
          expect(f.shown, lessThanOrEqualTo(fitCallFaces(room, n).shown), reason: 'no more fit with taller names: $n in $room');
        }
      }
      // Seven are four and three, not six and one.
      final seven = fitCallFaces(const Size(876, 250), 7);
      expect((seven.cols, seven.rows, seven.shown), (4, 2, 7), reason: '$seven');
      // Few enough for the largest face: a phone has two across.
      final phone = fitCallFaces(const Size(388, 596), 7);
      expect((phone.cols, phone.rows, phone.face), (2, 4, mostCallFace), reason: '$phone');
    });

    test('the speaker view: the strip beside the picture or under it, its tiles never under the least, the picture the largest thing', () {
      for (final room in rooms) {
        for (final aspect in [tileAspect, 16 / 9]) {
          for (var others = 0; others < 60; others++) {
            final f = fitSpeaker(room, others, aspect: aspect);
            final why = '$others in the strip, $room, a picture of $aspect';
            if (room.width < 200 || room.height < 150) {
              expect(f.tile, Size.zero, reason: why);
              continue;
            }
            expect(f.tile.width, greaterThanOrEqualTo(leastCallTile.width - eps), reason: why);
            expect(f.tile.height, greaterThanOrEqualTo(leastCallTile.height - eps), reason: why);
            expect(f.tile.width / f.tile.height, closeTo(tileAspect, eps), reason: why);
            expect(f.lanes, greaterThanOrEqualTo(1), reason: why);
            if (f.side) {
              expect(f.large.width + 8 + f.strip.width, closeTo(room.width, eps), reason: why);
              expect(f.large.height, room.height, reason: why);
              expect(f.strip.height, room.height, reason: why);
              expect(f.lanes * f.tile.width + 8 * (f.lanes - 1), closeTo(f.strip.width, eps), reason: why);
            } else {
              expect(f.large.height + 8 + f.strip.height, closeTo(room.height, eps), reason: why);
              expect(f.large.width, room.width, reason: why);
              expect(f.strip.width, room.width, reason: why);
              expect(f.lanes, 1, reason: why);
              expect(f.tile.height, closeTo(f.strip.height, eps), reason: why);
            }
            final w = math.min(f.large.width, f.large.height * aspect);
            expect(w, greaterThan(0), reason: why);
            expect(w * w / aspect, greaterThan(f.tile.width * f.tile.height), reason: 'the picture is larger than a tile of the strip: $why');
          }
        }
      }
      // A pane over its chat, wide and short: five others stand in two columns beside the picture, nothing to scroll.
      final five = fitSpeaker(const Size(876, 250), 5);
      expect((five.side, five.lanes), (true, 2));
      expect(five.tile.width, closeTo(leastCallTile.width, eps));
      // Twenty-four are too many: as many columns as the room has beyond the picture at its widest, and it scrolls.
      final crowd = fitSpeaker(const Size(876, 250), 24);
      expect((crowd.side, crowd.lanes), (true, 4));
      expect(crowd.large.width, greaterThanOrEqualTo(250 * 16 / 9), reason: 'the columns take nothing from the picture');
      // A phone: the strip under the picture, and where it scrolls half a tile shows at its end.
      final phone = fitSpeaker(const Size(388, 510), 24);
      expect((phone.side, phone.lanes), (false, 1));
      expect(phone.tile.width, closeTo(104, eps));
      // Four fit across a phone whole, so four are whole.
      expect(fitSpeaker(const Size(388, 510), 4).tile.width * 4 + 8 * 3, closeTo(388, eps));
    });

    test('a strip that scrolls shows part of the next tile where it ends', () {
      expect(peekingTile(388, 88, 8), closeTo(104, eps), reason: 'four of 88 end 4 short of a phone\'s width: three and a half of 104');
      expect(peekingTile(250, 66, 8), 66, reason: 'three of 66 and 28 of the fourth already show');
      expect(peekingTile(280, 88, 8), closeTo(105.6, eps), reason: 'exactly three of 88: two and a half of 105.6');
      for (final (least, from) in [(66.0, 150.0), (88.0, 200.0)]) {
        for (var extent = from; extent < 1400; extent += 7) {
          final size = peekingTile(extent, least, 8);
          expect(size, greaterThanOrEqualTo(least), reason: '$extent');
          final whole = ((extent + 8) / (size + 8)).floor();
          final next = (extent - whole * (size + 8)) / size;
          expect(next, inInclusiveRange(0.3 - eps, 0.8 + eps), reason: 'of the next tile, in a strip $extent long of tiles $size');
        }
      }
    });

    test('a row of small faces where the room holds nothing else', () {
      for (final room in rooms) {
        for (var n = 1; n <= 60; n++) {
          final f = fitCallRow(room, n);
          expect(f.shown + f.more, n, reason: '$n in $room');
          if (f.face == 0) continue;
          expect(f.face, inInclusiveRange(20, 40));
          expect(f.shown * (f.face + 6) - 6 + (f.more > 0 ? 6 + 44 : 0), lessThanOrEqualTo(room.width + eps), reason: '$n in $room');
        }
      }
      expect(fitCallRow(const Size(300, 40), 60), (face: 40.0, shown: 5, more: 55));
      expect(fitCallRow(const Size(300, 12), 3).face, 0, reason: 'too low for a face');
      expect(fitCallRow(const Size(30, 40), 3), (face: 0.0, shown: 0, more: 3), reason: 'too narrow even for the count');
    });

    test('who is shown large: the loudest of the others, held a moment, and through a silence', () {
      final people = [person('me', me: true), person('a'), person('b'), person('c', muted: true), person('song', music: true)];
      final t0 = DateTime(2026, 12, 4, 12);
      String now(Map<String, double> levels, {String? showing, DateTime? since, Duration after = Duration.zero}) => speakerNow(people: people, levels: levels, now: t0.add(after), showing: showing, since: since);
      expect(now(const {}), 'a', reason: 'before anyone has spoken, the first of the others');
      expect(now(const {'b': 0.4}), 'b');
      expect(now(const {'me': 0.9, 'b': 0.1}), 'b', reason: 'never this device, however loud');
      expect(now(const {'c': 0.9}), 'a', reason: 'someone muted is not heard');
      expect(now(const {'song': 0.9}), 'a', reason: 'the music is nobody talking');
      expect(now(const {'b': 0.02}), 'a', reason: 'under what counts as talking');
      // The one shown stays for the hold, then gives way to whoever is louder.
      expect(now(const {'b': 0.5}, showing: 'a', since: t0, after: const Duration(milliseconds: 500)), 'a');
      expect(now(const {'b': 0.5}, showing: 'a', since: t0, after: const Duration(milliseconds: 1200)), 'b');
      expect(now(const {'a': 0.3, 'b': 0.5}, showing: 'a', since: t0, after: const Duration(seconds: 5)), 'b', reason: 'the louder of two');
      // A silence leaves whoever spoke last.
      expect(now(const {}, showing: 'b', since: t0, after: const Duration(minutes: 3)), 'b');
      // Someone who has left gives way at once.
      expect(now(const {'b': 0.5}, showing: 'gone', since: t0), 'b');
      expect(now(const {}, showing: 'gone', since: t0), 'a');
      // Alone, it is this device.
      expect(speakerNow(people: [person('me', me: true)], levels: const {'me': 0.5}, now: t0), 'me');
    });

    test('who has a place where not everyone does: this device, video, whoever spoke last, then as they came; and places are kept', () {
      final people = [person('me', me: true), for (var i = 0; i < 9; i++) person('p$i', video: i == 7)];
      final t0 = DateTime(2026, 12, 4, 12);
      expect(seatCall(people: people, places: 10), ['me', 'p0', 'p1', 'p2', 'p3', 'p4', 'p5', 'p6', 'p7', 'p8'], reason: 'room for all: as they came');
      expect(seatCall(people: people, places: 0), isEmpty);
      // Four places: this device, the one with video, then the first to come.
      expect(seatCall(people: people, places: 4), ['me', 'p0', 'p1', 'p7']);
      // p5 speaks: p1, last of those with no better claim, gives p5 their place, and nobody else moves.
      final spoke = seatCall(people: people, places: 4, before: ['me', 'p0', 'p1', 'p7'], heard: {'p5': t0});
      expect(spoke, ['me', 'p0', 'p5', 'p7']);
      // p6 speaks later: p0 goes, p5 stays where they were.
      final again = seatCall(people: people, places: 4, before: spoke, heard: {'p5': t0, 'p6': t0.add(const Duration(seconds: 3))});
      expect(again, ['me', 'p6', 'p5', 'p7']);
      // Fewer places than before: whoever keeps one keeps their order.
      expect(seatCall(people: people, places: 3, before: again, heard: {'p5': t0, 'p6': t0.add(const Duration(seconds: 3))}), ['me', 'p6', 'p7']);
      // Someone seated leaves: the next takes the place.
      final left = [for (final p in people) if (p.id != 'p7') p];
      expect(seatCall(people: left, places: 4, before: ['me', 'p0', 'p1', 'p7']), ['me', 'p0', 'p1', 'p2']);
      for (var places = 1; places < people.length; places++) {
        final seats = seatCall(people: people, places: places);
        expect(seats.toSet().length, places, reason: 'everyone once');
        expect(seats.first, 'me');
      }
    });

    test('the strip keeps its order: whoever comes back takes the place of whoever went up', () {
      final ids = ['me', 'a', 'b', 'c', 'd'];
      final first = stripOrder(const [], ids, 'a');
      expect(first, ['me', 'b', 'c', 'd']);
      // c is shown large now: a takes c's place, and nobody else moves.
      final turned = stripOrder(first, ids, 'c');
      expect(turned, ['me', 'b', 'a', 'd']);
      // d leaves, e joins: the place closes, the newcomer goes to the end.
      expect(stripOrder(turned, ['me', 'a', 'b', 'c', 'e'], 'c'), ['me', 'b', 'a', 'e']);
      // A shared screen is in the large place: everyone is in the strip.
      expect(stripOrder(turned, ids, null), ['me', 'b', 'a', 'd', 'c']);
    });

    test('Automatic: a grid, faces once a call with no video outgrows its tiles, the speaker view round what is shown large', () {
      const phone = Size(388, 510), pane = Size(876, 250);
      CallLayout auto(Size room, int n, {bool video = false, bool staged = false}) => CallLayout.auto.resolved(room: room, n: n, anyVideo: video, staged: staged);
      expect(auto(phone, 6), CallLayout.grid);
      expect(auto(phone, 12), CallLayout.grid, reason: 'three across, tiles still roomy');
      expect(auto(phone, 25), CallLayout.faces, reason: 'four across are narrower than a tile is worth');
      expect(auto(phone, 50), CallLayout.faces);
      expect(auto(phone, 50, video: true), CallLayout.grid, reason: 'with video on, tiles: a face has no room for a picture');
      expect(auto(pane, 6), CallLayout.grid);
      expect(auto(pane, 25), CallLayout.faces, reason: 'a grid would count two of them');
      expect(auto(phone, 6, staged: true), CallLayout.speaker);
      expect(auto(pane, 50, video: true, staged: true), CallLayout.speaker);
      for (final l in CallLayout.values) {
        if (l != CallLayout.auto) expect(l.resolved(room: phone, n: 50, anyVideo: false, staged: true), l, reason: 'the others are themselves');
      }
      // What is shown large stands among the people in the speaker view, and for Automatic on a phone.
      expect([for (final l in CallLayout.values) if (l.stagesInline(phone: true)) l], [CallLayout.speaker, CallLayout.auto]);
      expect([for (final l in CallLayout.values) if (l.stagesInline(phone: false)) l], [CallLayout.speaker]);
    });
  });

  // --- the pages --------------------------------------------------------------------------------------------------------

  tearDown(() {
    CallPeople.debugPicture = null;
    Voice.instance.session = null;
    CallPin.clear();
  });

  /// The ids of what is drawn under keys that begin with [start] (`call-tile-`, `call-face-`, `call-large-`).
  List<String> drawn(String start) => [
        for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(start)).evaluate()) (e.widget.key! as ValueKey<String>).value.substring(start.length),
      ];

  /// The number the count of those with no place says, or 0 where there is none.
  int counted(WidgetTester tester) {
    final more = find.byKey(const ValueKey('call-more'));
    if (more.evaluate().isEmpty) return 0;
    return int.parse(tester.widget<Text>(find.descendant(of: more, matching: find.byType(Text))).data!.substring(1));
  }

  /// How many of the call's people the page accounts for: those drawn, those a strip that scrolls holds, those still
  /// coming and those counted.
  int accounted(WidgetTester tester) {
    if (find.byKey(const ValueKey('call-alone')).evaluate().isNotEmpty) return 1;
    final n = counted(tester) + drawn('call-large-').length;
    final list = find.descendant(of: find.byKey(const ValueKey('call-strip')), matching: find.byType(GridView));
    if (list.evaluate().isNotEmpty) return n + tester.widget<GridView>(list).childrenDelegate.estimatedChildCount!;
    return n + drawn('call-tile-').length + drawn('call-face-').length + drawn('call-coming-').length;
  }

  Finder keyed(String key) => find.byKey(ValueKey(key));

  /// Where a run with --update-goldens writes these pages: beside the build, not among the pictures kept in test/shots
  /// (the ones to look at are test/call_layouts_shots_test.dart's).
  const shotsDir = '../build/call-layouts-test';

  /// The top of a computer's pane, the space's chat under it.
  const pane = Size(900, 520);
  Widget inPane(Widget page, [Size size = pane]) => Align(alignment: Alignment.topLeft, child: SizedBox(width: size.width, height: size.height, child: page));

  Future<void> show(WidgetTester tester, SpaceHarness h, Widget page, String name, CallLayout layout, {Size size = SpaceHarness.phone, bool dark = true, Map<String, String> choices = const {}}) => h.shoot(tester, page, name, size: size, dark: dark, dir: shotsDir, choices: {CallLayout.pref: layout.name, ...choices});

  Future<void> away(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }

  const alternates = [CallLayout.grid, CallLayout.speaker, CallLayout.faces, CallLayout.auto];
  const sizes = [1, 2, 3, 5, 8, 13, 25, 40, 60];

  /// Every tile and face of a grid or a field of faces is inside the room the people have, and no smaller than its least.
  void inItsRoom(WidgetTester tester, String why) {
    if (keyed('call-grid').evaluate().isEmpty && keyed('call-faces').evaluate().isEmpty) return;
    final room = tester.getRect(find.byType(CallPeople)).inflate(0.5);
    for (final start in ['call-tile-', 'call-face-']) {
      for (final id in drawn(start)) {
        final at = tester.getRect(keyed('$start$id'));
        expect(room.contains(at.topLeft) && room.contains(at.bottomRight), isTrue, reason: '$start$id at $at in $room: $why');
        if (start == 'call-tile-') {
          expect(at.width, greaterThanOrEqualTo(leastCallTile.width), reason: '$id: $why');
          expect(at.height, greaterThanOrEqualTo(leastCallTile.height), reason: '$id: $why');
        } else {
          expect(at.width, greaterThanOrEqualTo(leastCallFace), reason: '$id: $why');
        }
      }
    }
  }

  final spaces = <String, (Size, Widget Function(SpaceHarness h, int n, int video))>{
    'phone': (SpaceHarness.phone, (h, n, v) => TelegramCall(call: crowd(h, n, video: v, myVideo: v > 0))),
    'small phone': (const Size(320, 568), (h, n, v) => TelegramCall(call: crowd(h, n, video: v, myVideo: v > 0))),
    'pane': (pane, (h, n, v) => inPane(TelegramCall(call: crowd(h, n, video: v, myVideo: v > 0, chatBelow: true)))),
    'short pane': (const Size(900, 400), (h, n, v) => inPane(TelegramCall(call: crowd(h, n, video: v, myVideo: v > 0, chatBelow: true)), const Size(900, 400))),
    'window': (SpaceHarness.computer, (h, n, v) => TelegramCall(call: crowd(h, n, video: v, myVideo: v > 0))),
  };

  for (final where in spaces.entries) {
    testWidgets('a space\'s call of 1 to 60 in every layout, ${where.key}: nothing spills and everyone is drawn or counted', (tester) async {
      final h = await SpaceHarness.load(tester);
      addTearDown(tester.view.reset);
      CallPeople.debugPicture = (_) => const ColoredBox(color: Color(0xFF334455));
      final (size, page) = where.value;
      for (final layout in alternates) {
        for (final n in sizes) {
          for (final video in [0, (n / 3).ceil()]) {
            final why = '$n, $video with video, ${layout.name}, ${where.key}';
            await show(tester, h, page(h, n, video), 'sweep-${where.key}-$n-$video-${layout.name}', layout, size: size);
            expect(tester.takeException(), isNull, reason: why);
            expect(accounted(tester), n, reason: why);
            inItsRoom(tester, why);
          }
        }
      }
      await away(tester);
    });
  }

  for (final (name, size) in [('phone', SpaceHarness.phone), ('small phone', const Size(320, 568)), ('pane', const Size(900, 700))]) {
    testWidgets('a friend\'s or a group\'s call of 1 to 60 in every layout, $name: nothing spills and everyone is drawn or counted', (tester) async {
      final h = await SpaceHarness.load(tester);
      addTearDown(tester.view.reset);
      for (final layout in alternates) {
        for (final n in sizes) {
          final why = '$n, ${layout.name}, $name';
          Voice.instance.session = crowdSession(n);
          await show(tester, h, const VoiceScreen(), 'sweep-friend-$name-$n-${layout.name}', layout, size: size);
          expect(tester.takeException(), isNull, reason: why);
          expect(find.byType(CallDock), findsOneWidget, reason: why);
          expect(accounted(tester), n, reason: why);
          inItsRoom(tester, why);
          // The people end above the dock: nothing of theirs is under it.
          expect(tester.getRect(find.byType(CallPeople)).bottom, lessThanOrEqualTo(tester.getRect(find.byType(CallDock)).top + 0.5), reason: why);
        }
      }
      await away(tester);
    });
  }

  testWidgets('those still coming have places in bones, and a room too small for anything else has a row of faces and the count', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    for (final layout in alternates) {
      await show(tester, h, TelegramCall(call: crowd(h, 4, coming: 5)), 'coming-${layout.name}', layout);
      expect(tester.takeException(), isNull, reason: layout.name);
      // A strip that scrolls builds only what it shows; everywhere else all five are drawn.
      final scrolls = find.descendant(of: keyed('call-strip'), matching: find.byType(GridView)).evaluate().isNotEmpty;
      expect(drawn('call-coming-'), scrolls ? isNotEmpty : hasLength(5), reason: layout.name);
      expect(accounted(tester), 9, reason: layout.name);
      // A pane dragged nearly shut: what room is left over the buttons holds one row of small faces.
      await show(tester, h, Align(alignment: Alignment.topLeft, child: SizedBox(width: 900, height: 50, child: CallGround(child: Builder(builder: (context) => ColoredBox(color: context.tokens.color('glacier-bg'), child: CallPeople(call: crowd(h, 30), layout: layout, padding: EdgeInsets.zero)))))), 'low-${layout.name}', layout, size: pane);
      expect(tester.takeException(), isNull, reason: layout.name);
      expect(keyed('call-row'), findsOneWidget, reason: layout.name);
      expect(accounted(tester), 30, reason: layout.name);
      expect(counted(tester), greaterThan(0), reason: layout.name);
    }
    await away(tester);
  });

  testWidgets('the ground under a call is black in every look, light or dark, and what stands on it is drawn for the dark', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    Future<Drawn> picture() async => Drawn.of(tester, find.byType(WidgetsApp).evaluate().single);
    for (final look in Look.values) {
      for (final dark in [false, true]) {
        final why = '${look.name}, ${dark ? 'dark' : 'light'}';
        final choices = {Look.pref: look.name};
        // A space's call on a phone: black from the top of the screen to its foot.
        await show(tester, h, TelegramCall(call: crowd(h, 6)), 'ground-phone-${look.name}', CallLayout.grid, dark: dark, choices: choices);
        expect(tester.takeException(), isNull, reason: why);
        var d = await picture();
        for (final at in const [Offset(3, 3), Offset(3, 446), Offset(3, 889), Offset(409, 889), Offset(409, 3)]) {
          expect(d.at(at), black, reason: '$at: $why');
        }
        final on = tester.element(keyed('tg-ground')).tokens;
        expect(on.isDark, isTrue, reason: why);
        expect(on.color('glacier-bg'), black, reason: why);
        expect(on.color('app-ink').computeLuminance(), greaterThan(0.6), reason: 'words read on black: $why');
        expect(on.color('app-paper-2').computeLuminance(), lessThan(0.2), reason: 'a tile is dark on black: $why');
        // The list it had, too: the ground is black whatever the layout.
        await show(tester, h, TelegramCall(call: crowd(h, 6)), 'ground-list-${look.name}', CallLayout.list, dark: dark, choices: choices);
        d = await picture();
        expect(d.at(const Offset(3, 889)), black, reason: 'the list: $why');
        expect(d.at(const Offset(3, 3)), black, reason: 'the list: $why');
        // In a computer's window: the call black, the chat beside it the app's own.
        await show(tester, h, TelegramCall(call: h.call()), 'ground-window-${look.name}', CallLayout.grid, size: SpaceHarness.computer, dark: dark, choices: choices);
        expect(tester.takeException(), isNull, reason: why);
        d = await picture();
        final call = tester.getRect(keyed('tg-voice-panel'));
        expect(d.at(call.bottomLeft + const Offset(3, -3)), black, reason: why);
        expect(d.at(call.centerLeft + const Offset(3, 0)), black, reason: why);
        expect(tester.element(keyed('tg-chat-panel')).tokens.isDark, tester.element(find.byType(TelegramCall)).tokens.isDark, reason: 'the chat is not on the call\'s ground: $why');
        // A friend's or a group's call.
        Voice.instance.session = crowdSession(6);
        await show(tester, h, const VoiceScreen(), 'ground-friend-${look.name}', CallLayout.grid, dark: dark, choices: choices);
        expect(tester.takeException(), isNull, reason: why);
        d = await picture();
        for (final at in const [Offset(3, 3), Offset(3, 446), Offset(3, 889), Offset(409, 889)]) {
          expect(d.at(at), black, reason: 'a friend\'s call, $at: $why');
        }
        expect(tester.element(find.byType(CallDock)).tokens.isDark, isTrue, reason: why);
        Voice.instance.session = null;
      }
    }
    // A look with no dark half is left for Uplink's own dark on the call, not drawn in its light one.
    expect(Look.mist.dark, isFalse);
    await show(tester, h, TelegramCall(call: crowd(h, 6)), 'ground-mist', CallLayout.grid, dark: false, choices: {Look.pref: Look.mist.name});
    expect(tester.element(keyed('tg-ground')).tokens.attrs.containsKey('theme-preset'), isFalse);
    expect(tester.element(find.byType(TelegramCall)).tokens.attrs['theme-preset'], Look.mist.name);
    await away(tester);
  });

  /// The call's buttons as they are drawn inside [within]: what each says and where it is, in the order drawn.
  List<(String, Rect)> buttons(WidgetTester tester, Finder within) => [
        for (final e in find.descendant(of: within, matching: find.byType(GlacierPressable)).evaluate()) ((e.widget as GlacierPressable).semanticLabel ?? '', tester.getRect(find.byElementPredicate((x) => x == e))),
      ];

  testWidgets('a space\'s call has the same buttons in the same places whatever the layout, and they do what they did', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final controls = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Controls');
    final cases = <String, (Size, Widget Function(int n, List<String> log), List<String>)>{
      'phone': (SpaceHarness.phone, (n, log) => TelegramCall(call: crowd(h, n, log: log)), ['Video', 'Deafen', 'Mute', 'Chat', 'Leave']),
      'pane': (pane, (n, log) => inPane(TelegramCall(call: crowd(h, n, chatBelow: true, log: log))), ['Video', 'Deafen', 'Mute', 'Share screen', 'Leave']),
      'window': (SpaceHarness.computer, (n, log) => TelegramCall(call: crowd(h, n, log: log)), ['Video', 'Deafen', 'Mute', 'Chat', 'Leave']),
    };
    for (final c in cases.entries) {
      final (size, page, says) = c.value;
      for (final n in [2, 25, 60]) {
        await show(tester, h, page(n, []), 'buttons-${c.key}-$n-list', CallLayout.list, size: size);
        final was = buttons(tester, controls);
        expect([for (final b in was) b.$1], says, reason: '${c.key}: the buttons the call has');
        for (final layout in alternates) {
          final log = <String>[];
          await show(tester, h, page(n, log), 'buttons-${c.key}-$n-${layout.name}', layout, size: size);
          expect(buttons(tester, controls), was, reason: '$n, ${layout.name}, ${c.key}: the same buttons where they were');
          for (final label in ['Mute', 'Video', 'Deafen', 'Leave']) {
            await tester.tap(find.bySemanticsLabel(label).first);
            await tester.pump(const Duration(milliseconds: 300));
          }
          expect(log, ['mute', 'video', 'deafen', 'leave'], reason: '$n, ${layout.name}, ${c.key}');
        }
      }
    }
    await away(tester);
    semantics.dispose();
  });

  testWidgets('a friend\'s or a group\'s call has the same dock in the same place whatever the layout', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    for (final (name, size) in [('phone', SpaceHarness.phone), ('pane', const Size(900, 700))]) {
      for (final n in [2, 25, 60]) {
        Voice.instance.session = crowdSession(n);
        await show(tester, h, const VoiceScreen(), 'dock-$name-$n-list', CallLayout.list, size: size);
        final was = buttons(tester, find.byType(CallDock)), at = tester.getRect(find.byType(CallDock));
        expect({for (final b in was) b.$1}, containsAll(['Mute', 'Deafen', 'Turn video on', 'Leave']), reason: name);
        expect(was.last.$1, 'Leave', reason: name);
        for (final layout in alternates) {
          await show(tester, h, const VoiceScreen(), 'dock-$name-$n-${layout.name}', layout, size: size);
          expect(tester.getRect(find.byType(CallDock)), at, reason: '$n, ${layout.name}, $name');
          expect(buttons(tester, find.byType(CallDock)), was, reason: '$n, ${layout.name}, $name');
        }
      }
    }
    await away(tester);
  });

  testWidgets('a press on the count opens everyone as a list, and a press on someone opens them', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    for (final layout in [CallLayout.grid, CallLayout.faces]) {
      final log = <String>[];
      await show(tester, h, TelegramCall(call: crowd(h, 60, log: log)), 'more-${layout.name}', layout);
      expect(counted(tester), greaterThan(0));
      final shown = [...drawn('call-tile-'), ...drawn('call-face-')];
      expect(shown.first, 'me');
      await tester.tap(keyed(layout == CallLayout.grid ? 'call-tile-p2' : 'call-face-p2'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(log, ['person p2']);
      await tester.tap(keyed('call-more'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('People'), findsOneWidget, reason: layout.name);
      expect(find.text('Invite to space'), findsOneWidget, reason: 'the list the call had: ${layout.name}');
      expect(tester.takeException(), isNull);
      // The page opened is put away with the app, so the next is drawn from nothing.
      await away(tester);
    }
    // A friend's call: its own list of who is in it.
    Voice.instance.session = crowdSession(60);
    await show(tester, h, const VoiceScreen(), 'more-friend', CallLayout.grid);
    await tester.tap(keyed('call-more'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('People'), findsOneWidget);
    expect(find.byType(CallPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
    await away(tester);
  });

  testWidgets('someone with no place who talks is given one, and nobody else moves', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    for (final (layout, start) in [(CallLayout.grid, 'call-tile-'), (CallLayout.faces, 'call-face-')]) {
      final levels = ValueNotifier<Map<String, double>>(const {});
      await show(tester, h, TelegramCall(call: crowd(h, 60, levels: levels)), 'seats-${layout.name}', layout);
      final before = drawn(start);
      final more = counted(tester);
      expect(before, isNot(contains('p54')));
      expect(before.length + more, 60);
      Map<String, Rect> places() => {for (final id in drawn(start)) id: tester.getRect(keyed('$start$id'))};
      final was = places();
      levels.value = const {'p54': 0.5};
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final now = places();
      expect(now.keys, contains('p54'), reason: layout.name);
      expect(counted(tester), more, reason: 'as many are counted as were: ${layout.name}');
      final gone = was.keys.toSet().difference(now.keys.toSet());
      expect(gone, {before.last}, reason: 'the last to have come gives their place: ${layout.name}');
      expect(now['p54'], was[before.last], reason: layout.name);
      for (final id in now.keys) {
        if (id != 'p54') expect(now[id], was[id], reason: '$id stays where they were: ${layout.name}');
      }
      // Quiet again, and someone else speaks: the one who spoke before keeps their place.
      levels.value = const {'p58': 0.5};
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final then = places();
      expect(then.keys, containsAll(['p54', 'p58']), reason: layout.name);
      expect(then['p54'], now['p54'], reason: layout.name);
      // A reading that changes nobody's place draws nothing again.
      final built = tester.element(find.byType(CallPeople));
      levels.value = const {'p58': 0.3, 'p54': 0.2};
      expect(built.dirty, isFalse, reason: 'the page is not built again at every reading (GMFB-6): ${layout.name}');
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    await away(tester);
  });

  testWidgets('the speaker view shows whoever talks large, after a moment, and they change places with one tile of the strip', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    var clock = DateTime(2026, 12, 4, 12);
    final levels = ValueNotifier<Map<String, double>>(const {'p0': 0.42});
    final call = crowd(h, 12, levels: levels);
    await show(tester, h, CallGround(child: Builder(builder: (context) => ColoredBox(color: context.tokens.color('glacier-bg'), child: SafeArea(child: CallPeople(call: call, layout: CallLayout.speaker, now: () => clock))))), 'speaker-turns', CallLayout.speaker);
    expect(tester.takeException(), isNull);
    expect(drawn('call-large-'), ['p0']);
    expect(accounted(tester), 12);
    // The strip scrolls, and shows that it does: part of a tile at its end.
    final strip = tester.getRect(keyed('call-strip'));
    expect(find.descendant(of: keyed('call-strip'), matching: find.byType(GridView)), findsOneWidget);
    final cut = [for (final id in drawn('call-tile-')) tester.getRect(keyed('call-tile-$id'))].where((r) => r.left < strip.right && r.right > strip.right + 1);
    expect(cut, hasLength(1), reason: 'one tile is cut by the strip\'s end');
    // The large picture is larger than a tile of the strip, and stands over it.
    final large = tester.getRect(keyed('call-large-p0')), small = tester.getRect(keyed('call-tile-p1'));
    expect(large.width * large.height, greaterThan(small.width * small.height * 6));
    expect(large.bottom, lessThanOrEqualTo(strip.top));
    final third = tester.getRect(keyed('call-tile-p2'));
    // p2 talks: not at once, so two people talking over each other do not flick the picture back and forth.
    clock = clock.add(const Duration(milliseconds: 300));
    levels.value = const {'p2': 0.5};
    await tester.pump();
    expect(drawn('call-large-'), ['p0']);
    clock = clock.add(const Duration(milliseconds: 1000));
    levels.value = const {'p2': 0.51};
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(drawn('call-large-'), ['p2']);
    expect(tester.getRect(keyed('call-large-p2')), large, reason: 'where the large picture was');
    expect(tester.getRect(keyed('call-tile-p0')), third, reason: 'whoever was large takes the place of whoever went up');
    expect(tester.getRect(keyed('call-tile-p1')), small, reason: 'nobody else moves');
    // A silence leaves whoever spoke last.
    clock = clock.add(const Duration(seconds: 30));
    levels.value = const {};
    await tester.pump();
    expect(drawn('call-large-'), ['p2']);
    expect(tester.takeException(), isNull);
    await away(tester);
  });

  testWidgets('a shared screen stands among the people in the speaker view, and for Automatic on a phone; otherwise over the call as it was', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    Widget stage(bool desk) => ScreenStage(name: 'Maya Chen', stream: null, onBack: () {}, onPin: () {}, desk: desk, picture: const ColoredBox(key: ValueKey('picture'), color: Color(0xFF224466), child: SizedBox.expand()));
    for (final layout in CallLayout.values) {
      // A phone.
      await show(tester, h, TelegramCall(call: crowd(h, 12), stage: stage(false)), 'stage-phone-${layout.name}', layout);
      expect(tester.takeException(), isNull, reason: layout.name);
      final among = layout == CallLayout.speaker || layout == CallLayout.auto;
      expect(find.descendant(of: keyed('call-large'), matching: find.byType(ScreenStage)), among ? findsOneWidget : findsNothing, reason: 'a phone, ${layout.name}');
      if (among) {
        expect(accounted(tester), 12, reason: 'everyone is in the strip beside it: ${layout.name}');
        expect(find.bySemanticsLabel('Leave').hitTestable(), findsWidgets, reason: 'the call\'s buttons stay in reach: ${layout.name}');
        expect(tester.getRect(find.byType(ScreenStage)).bottom, lessThanOrEqualTo(tester.getRect(keyed('call-strip')).top), reason: layout.name);
      } else {
        expect(tester.getRect(find.byType(ScreenStage)), Offset.zero & SpaceHarness.phone, reason: 'over the whole call: ${layout.name}');
        expect(find.bySemanticsLabel('Leave').hitTestable(), findsNothing, reason: layout.name);
      }
      // A computer's pane: only the speaker view takes it in, where it is far smaller than over the call.
      await show(tester, h, inPane(TelegramCall(call: crowd(h, 12, chatBelow: true), stage: stage(true))), 'stage-pane-${layout.name}', layout, size: pane);
      expect(tester.takeException(), isNull, reason: layout.name);
      expect(find.descendant(of: keyed('call-large'), matching: find.byType(ScreenStage)), layout == CallLayout.speaker ? findsOneWidget : findsNothing, reason: 'a pane, ${layout.name}');
      if (layout != CallLayout.speaker) expect(tester.getRect(find.byType(ScreenStage)), Offset.zero & pane, reason: layout.name);
    }
    // No room for the view: what is shown large keeps the room there is.
    await show(tester, h, Align(alignment: Alignment.topLeft, child: SizedBox(width: 900, height: 120, child: CallPeople(call: crowd(h, 12), layout: CallLayout.speaker, stage: stage(true), padding: EdgeInsets.zero))), 'stage-low', CallLayout.speaker, size: pane);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(ScreenStage)), const Size(900, 120));
    expect(keyed('call-strip'), findsNothing);
    await away(tester);
    semantics.dispose();
  });

  testWidgets('a friend\'s call: a shared screen among the people in the speaker view, over the call in the others', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    VoiceSession sharing() {
      final s = crowdSession(6);
      s.members['p0'] = const VoiceMember('p0', name: 'Maya Chen', video: true, screen: true);
      return Voice.instance.session = s;
    }

    for (final layout in CallLayout.values) {
      sharing();
      await show(tester, h, const VoiceScreen(), 'stage-friend-${layout.name}', layout);
      expect(tester.takeException(), isNull, reason: layout.name);
      expect(find.byType(ScreenStage), findsOneWidget, reason: layout.name);
      final among = layout == CallLayout.speaker || layout == CallLayout.auto;
      expect(find.descendant(of: keyed('call-large'), matching: find.byType(ScreenStage)), among ? findsOneWidget : findsNothing, reason: layout.name);
      final dock = tester.getRect(find.byType(CallDock)), staged = tester.getRect(find.byType(ScreenStage));
      if (among) {
        expect(staged.bottom, lessThanOrEqualTo(dock.top), reason: 'the dock is clear of it: ${layout.name}');
        expect(accounted(tester), 6, reason: layout.name);
      } else {
        expect(staged.bottom, greaterThan(dock.top), reason: 'over the call, as it was: ${layout.name}');
      }
    }
    await away(tester);
  });

  testWidgets('at the largest text size, and a device\'s own larger text on top of it: nothing spills, no name under a face is cut, and a tile\'s face is clear of its name', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // The people alone, in what room a phone, a small phone with its keyboard up, a pane over its chat and a window
    // leave them.
    const rooms = {'phone': Size(388, 560), 'small phone': Size(296, 300), 'pane': Size(876, 240), 'window': Size(900, 600)};
    final name = find.byWidgetPredicate((w) => w is Text && (w.data?.length ?? 0) >= 3);
    for (final device in [1.0, 1.35]) {
      tester.platformDispatcher.textScaleFactorTestValue = device;
      for (final layout in alternates) {
        for (final n in [1, 2, 6, 13, 25, 60]) {
          for (final room in rooms.entries) {
            final why = '$n, ${layout.name}, ${room.key}, the device\'s text at $device';
            final people = Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: room.value.width,
                height: room.value.height,
                child: AppTextScale(child: CallGround(child: Builder(builder: (context) => ColoredBox(color: context.tokens.color('glacier-bg'), child: CallPeople(call: crowd(h, n), layout: layout, padding: EdgeInsets.zero))))),
              ),
            );
            await show(tester, h, people, 'large-text-$device-${room.key}-$n-${layout.name}', layout, size: SpaceHarness.computer, choices: const {'text_scale': '150'});
            expect(tester.takeException(), isNull, reason: why);
            expect(MediaQuery.textScalerOf(tester.element(find.byType(CallPeople))).scale(10), closeTo(15 * device, 0.001), reason: why);
            expect(accounted(tester), n, reason: why);
            // A name under a face has its whole line: the cell grew with the words, the face gave way.
            for (final id in drawn('call-face-')) {
              for (final e in find.descendant(of: keyed('call-face-$id'), matching: find.descendant(of: name, matching: find.byType(RichText))).evaluate()) {
                final words = e.renderObject! as RenderParagraph;
                expect(words.size.height, greaterThanOrEqualTo(words.textSize.height - 0.5), reason: '$id\'s name is cut at its foot: $why');
              }
            }
            // A tile's face ends where its name's chip begins.
            if (keyed('call-grid').evaluate().isEmpty) continue;
            for (final id in drawn('call-tile-')) {
              final tile = keyed('call-tile-$id');
              final face = tester.getRect(find.descendant(of: tile, matching: find.byType(LinkBadge)));
              final words = tester.getRect(find.descendant(of: tile, matching: name));
              expect(face.bottom, lessThanOrEqualTo(words.top + 1), reason: '$id\'s face is under their name: $why');
              expect(tester.getRect(tile).contains(words.topLeft) && tester.getRect(tile).contains(words.bottomRight), isTrue, reason: '$id\'s name is in their tile: $why');
            }
          }
        }
      }
    }
    await away(tester);
  });

  testWidgets('drawn right to left (Arabic, Hebrew, Persian, Urdu) every layout is the mirror of itself: the first of the people at the right, the strip and the count at the left', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    CallPeople.debugPicture = (_) => const ColoredBox(color: Color(0xFF334455));
    // Where everything of the people is, by its key, and the room they have.
    (Map<String, Rect>, Rect) placed() => (
          {
            for (final start in ['call-tile-', 'call-face-', 'call-large-', 'call-coming-'])
              for (final id in drawn(start)) '$start$id': tester.getRect(keyed('$start$id')),
            for (final k in ['call-more', 'call-strip', 'call-large'])
              if (keyed(k).evaluate().isNotEmpty) k: tester.getRect(keyed(k)),
          },
          tester.getRect(find.byType(CallPeople)),
        );
    final pages = <String, (Size, Widget Function(int n, int video, TextDirection way))>{
      'phone': (SpaceHarness.phone, (n, v, way) => Directionality(textDirection: way, child: TelegramCall(call: crowd(h, n, video: v, myVideo: v > 0, coming: n == 6 ? 2 : 0)))),
      'pane': (pane, (n, v, way) => inPane(Directionality(textDirection: way, child: TelegramCall(call: crowd(h, n, video: v, myVideo: v > 0, chatBelow: true))))),
      'window': (SpaceHarness.computer, (n, v, way) => Directionality(textDirection: way, child: TelegramCall(call: crowd(h, n, video: v, myVideo: v > 0)))),
    };
    for (final where in pages.entries) {
      final (size, page) = where.value;
      for (final layout in alternates) {
        for (final n in [2, 6, 13, 25, 60]) {
          for (final video in [0, (n / 3).ceil()]) {
            final why = '$n, $video with video, ${layout.name}, ${where.key}';
            await show(tester, h, page(n, video, TextDirection.ltr), 'ltr-${where.key}-$n-$video-${layout.name}', layout, size: size);
            expect(tester.takeException(), isNull, reason: why);
            final (ltr, ltrRoom) = placed();
            await show(tester, h, page(n, video, TextDirection.rtl), 'rtl-${where.key}-$n-$video-${layout.name}', layout, size: size);
            expect(tester.takeException(), isNull, reason: 'right to left: $why');
            expect(accounted(tester), n + (where.key == 'phone' && n == 6 ? 2 : 0), reason: 'right to left: $why');
            inItsRoom(tester, 'right to left: $why');
            final (rtl, rtlRoom) = placed();
            expect(rtl.keys.toSet(), ltr.keys.toSet(), reason: why);
            expect(rtlRoom.width, closeTo(ltrRoom.width, 0.5), reason: why);
            expect(rtlRoom.height, closeTo(ltrRoom.height, 0.5), reason: why);
            for (final k in ltr.keys) {
              // As far from the room's right edge as it was from its left, and no higher or lower.
              expect(rtlRoom.right - rtl[k]!.right, closeTo(ltr[k]!.left - ltrRoom.left, 0.5), reason: '$k: $why');
              expect(rtl[k]!.top - rtlRoom.top, closeTo(ltr[k]!.top - ltrRoom.top, 0.5), reason: '$k: $why');
              expect(rtl[k]!.width, closeTo(ltr[k]!.width, 0.5), reason: '$k: $why');
              expect(rtl[k]!.height, closeTo(ltr[k]!.height, 0.5), reason: '$k: $why');
            }
          }
        }
      }
    }
    // And said plainly for one of each: this device first, at the right; the count last, at the left; the strip to
    // the left of whoever is shown large.
    await show(tester, h, Directionality(textDirection: TextDirection.rtl, child: TelegramCall(call: crowd(h, 60))), 'rtl-grid', CallLayout.grid);
    expect(tester.getRect(keyed('call-tile-me')).left, greaterThan(tester.getRect(keyed('call-tile-p0')).left));
    expect(tester.getRect(keyed('call-more')).left, lessThan(tester.getRect(keyed('call-tile-me')).left));
    for (final id in drawn('call-tile-')) {
      final at = tester.getRect(keyed('call-tile-$id'));
      if ((at.top - tester.getRect(keyed('call-more')).top).abs() < 1) expect(at.left, greaterThan(tester.getRect(keyed('call-more')).left), reason: id);
    }
    await show(tester, h, inPane(Directionality(textDirection: TextDirection.rtl, child: TelegramCall(call: crowd(h, 13, chatBelow: true)))), 'rtl-speaker', CallLayout.speaker, size: pane);
    expect(tester.getRect(keyed('call-strip')).right, lessThanOrEqualTo(tester.getRect(keyed('call-large')).left));
    await away(tester);
  });

  // GMFB-71 (Matt: "Videos are still rectangular on mobile and don't show the whole camera resolution"): what the
  // list's video tiles do on a phone, the layouts' tiles do too.
  testWidgets('on a phone a tile is the shape of the picture in it, all of it shown; on a computer it is as the grid has it', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    CallPeople.debugPicture = (_) => const ColoredBox(color: Color(0xFF334455));
    Rect whole(String id) => tester.getRect(keyed('call-whole-$id'));
    Rect place(String id) => tester.getRect(keyed('call-tile-$id'));
    double shape(Rect r) => r.width / r.height;
    void inPlace(String id, String why) {
      final p = place(id).inflate(0.5), w = whole(id);
      expect(p.contains(w.topLeft) && p.contains(w.bottomRight), isTrue, reason: '$id\'s tile $w in its place $p: $why');
      expect(w.center.dx, closeTo(p.center.dx, 1), reason: 'in the middle of its place: $why');
      expect(w.center.dy, closeTo(p.center.dy, 1), reason: 'in the middle of its place: $why');
    }

    const upright = 9 / 16, wide = 16 / 9;
    for (final layout in [CallLayout.auto, CallLayout.grid]) {
      final why = layout.name;
      // Two upright phones: side by side, each its picture's shape and as tall as the list ever had it.
      await show(tester, h, TelegramCall(call: crowd(h, 2, video: 1, myVideo: true, shapes: const {'me': upright, 'p0': upright})), 'whole-pair', layout);
      expect(tester.takeException(), isNull, reason: why);
      var me = whole('me'), other = whole('p0');
      expect(shape(me), closeTo(upright, 0.01), reason: why);
      expect(shape(other), closeTo(upright, 0.01), reason: why);
      expect(me.top, other.top, reason: 'side by side: $why');
      expect(me.right, lessThanOrEqualTo(other.left), reason: why);
      expect(me.height, greaterThan(300), reason: 'not a strip: $why');
      inPlace('me', why);
      inPlace('p0', why);
      inItsRoom(tester, why);
      // An upright phone's and a computer's: one over the other, each its own shape.
      await show(tester, h, TelegramCall(call: crowd(h, 2, video: 1, myVideo: true, shapes: const {'me': upright, 'p0': wide})), 'whole-mixed', layout);
      expect(tester.takeException(), isNull, reason: why);
      me = whole('me');
      other = whole('p0');
      expect(shape(me), closeTo(upright, 0.01), reason: why);
      expect(shape(other), closeTo(wide, 0.02), reason: why);
      expect(me.bottom, lessThanOrEqualTo(other.top), reason: 'one over the other: $why');
      inPlace('me', why);
      inPlace('p0', why);
      // Only the other's camera is on: theirs is its picture's shape, and yours, a face, has a place as large.
      await show(tester, h, TelegramCall(call: crowd(h, 2, video: 1, shapes: const {'p0': upright})), 'whole-one', layout);
      expect(shape(whole('p0')), closeTo(upright, 0.01), reason: why);
      expect(keyed('call-whole-me'), findsNothing, reason: why);
      expect(place('me').width, closeTo(place('p0').width, 0.5), reason: why);
      expect(place('me').height, closeTo(place('p0').height, 0.5), reason: why);
      // Six, one camera on: everyone's place is as it is with no camera on, and the picture's tile upright in the
      // middle of its own; not six tiles the shape of one picture.
      await show(tester, h, TelegramCall(call: crowd(h, 6)), 'whole-six-none', layout);
      final before = {for (final id in ['me', 'p0', 'p1', 'p4']) id: place(id)};
      await show(tester, h, TelegramCall(call: crowd(h, 6, video: 1, shapes: const {'p0': upright})), 'whole-six-one', layout);
      expect(tester.takeException(), isNull, reason: why);
      expect(keyed('call-grid'), findsOneWidget, reason: why);
      for (final id in before.keys) {
        expect(place(id), before[id], reason: '$id\'s place: $why');
      }
      expect(drawn('call-whole-'), ['p0'], reason: why);
      expect(shape(whole('p0')), closeTo(upright, 0.01), reason: why);
      expect(whole('p0').height, closeTo(place('p0').height, 1), reason: 'as tall as its place: $why');
      inPlace('p0', why);
      // Alone with the camera on: your own picture, upright and not a strip.
      await show(tester, h, TelegramCall(call: crowd(h, 1, myVideo: true, shapes: const {'me': upright})), 'whole-alone', layout);
      expect(tester.takeException(), isNull, reason: why);
      expect(shape(whole('me')), closeTo(upright, 0.01), reason: why);
      expect(whole('me').height, greaterThan(300), reason: why);
      // Until a picture's shape is known its tile is its place.
      await show(tester, h, TelegramCall(call: crowd(h, 2, video: 1, myVideo: true)), 'whole-unknown', layout);
      expect(drawn('call-whole-'), isEmpty, reason: why);
      // Twelve, three of them upright: every tile upright, the pictures' the shape of their pictures.
      const three = {'me': upright, 'p0': upright, 'p1': upright};
      await show(tester, h, TelegramCall(call: crowd(h, 12, video: 2, myVideo: true, shapes: three)), 'whole-twelve', layout);
      expect(tester.takeException(), isNull, reason: why);
      expect(drawn('call-whole-').toSet(), {'me', 'p0', 'p1'}, reason: why);
      for (final id in three.keys) {
        expect(shape(whole(id)), closeTo(upright, 0.02), reason: '$id: $why');
        expect(whole(id).width, greaterThanOrEqualTo(leastCallTile.width), reason: '$id: $why');
        inPlace(id, why);
      }
      expect(accounted(tester), 12, reason: why);
      inItsRoom(tester, why);
      // A great many: a tile of its picture's shape would be too small to be one, so each is its place, the picture
      // cut to it, and nothing is narrower than a tile may be.
      await show(tester, h, TelegramCall(call: crowd(h, 16, video: 2, myVideo: true, shapes: three)), 'whole-many', layout);
      expect(tester.takeException(), isNull, reason: why);
      expect(drawn('call-whole-'), isEmpty, reason: why);
      expect(accounted(tester), 16, reason: why);
      inItsRoom(tester, why);
    }
    // The speaker view: whoever is shown large is their picture's shape too.
    await show(tester, h, TelegramCall(call: crowd(h, 5, video: 1, shapes: const {'p0': upright})), 'whole-speaker', CallLayout.speaker);
    expect(tester.takeException(), isNull);
    expect(keyed('call-large-p0'), findsOneWidget);
    expect(shape(whole('p0')), closeTo(upright, 0.01));
    final large = tester.getRect(keyed('call-large')).inflate(0.5);
    expect(large.contains(whole('p0').topLeft) && large.contains(whole('p0').bottomRight), isTrue);
    // A computer's tiles are as the grid has them, the picture filling each, whatever its shape.
    for (final size in [SpaceHarness.computer, pane]) {
      await show(tester, h, TelegramCall(call: crowd(h, 2, video: 1, myVideo: true, shapes: const {'me': upright, 'p0': upright}, chatBelow: size == pane)), 'whole-computer', CallLayout.auto, size: size);
      expect(tester.takeException(), isNull);
      expect(drawn('call-whole-'), isEmpty, reason: '$size');
      expect(shape(place('me')), greaterThanOrEqualTo(1 - 0.01), reason: 'no taller than wide: $size');
    }
    await away(tester);
  });

  // What the list's rows say after a name (lib/ui/space_designs/telegram.dart), a tile says too: a bridged call's
  // people are told from the space's own by it.
  testWidgets('a tile says after a name that someone is a guest and where they are from, where it has the room', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    const guests = {'p0'}, tags = {'p1': 'Discord', 'p2': 'Discord'};
    for (final layout in [CallLayout.auto, CallLayout.grid]) {
      for (final size in [SpaceHarness.phone, const Size(320, 568), SpaceHarness.computer]) {
        final why = '${layout.name}, $size';
        await show(tester, h, TelegramCall(call: crowd(h, 4, guests: guests, tags: tags)), 'said', layout, size: size);
        expect(tester.takeException(), isNull, reason: why);
        expect(find.text('guest'), findsOneWidget, reason: why);
        expect(find.text('Discord'), findsNWidgets(2), reason: why);
        // Each on its own person's tile, after the name, and inside the tile.
        for (final (id, said) in [('p0', find.text('guest')), ('p1', find.text('Discord').first), ('p2', find.text('Discord').last)]) {
          final tile = tester.getRect(keyed('call-tile-$id')), words = tester.getRect(said);
          expect(tile.contains(words.topLeft) && tile.contains(words.bottomRight), isTrue, reason: '$id: $why');
          final name = tester.getRect(find.descendant(of: keyed('call-tile-$id'), matching: find.text(crowdNames[int.parse(id.substring(1))])));
          expect(name.right, lessThanOrEqualTo(words.left), reason: 'after the name: $id, $why');
          expect(name.width, greaterThan(20), reason: 'the name is still there to read: $id, $why');
        }
      }
      // A great many: the tiles are small or faces, and say the name alone.
      await show(tester, h, TelegramCall(call: crowd(h, 25, guests: guests, tags: tags)), 'said-many', layout);
      expect(tester.takeException(), isNull, reason: layout.name);
      expect(find.text('Discord'), findsNothing, reason: layout.name);
      expect(find.text('guest'), findsNothing, reason: layout.name);
    }
    await away(tester);
  });

  testWidgets('one value chooses the layout: kept by name, and the one that picks for itself where nothing was chosen', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    // Matt, 2026-12-04, shown each of them side by side and asked which is the default: "Automatic".
    expect(CallLayout.fallback, CallLayout.auto);
    final app = AppState();
    expect(CallLayout.of(app), CallLayout.auto);
    for (final l in CallLayout.values) {
      app.set(CallLayout.pref, l.name);
      expect(CallLayout.of(app), l);
    }
    app.set(CallLayout.pref, 'a layout since removed');
    expect(CallLayout.of(app), CallLayout.auto);
    // What the page draws follows it.
    final what = {CallLayout.list: 'tg-face-p0', CallLayout.grid: 'call-grid', CallLayout.speaker: 'call-speaker', CallLayout.faces: 'call-faces', CallLayout.auto: 'call-grid'};
    for (final l in CallLayout.values) {
      await show(tester, h, TelegramCall(call: crowd(h, 6)), 'chosen-${l.name}', l);
      expect(keyed(what[l]!), findsOneWidget, reason: l.name);
      for (final other in what.values.toSet().difference({what[l]})) {
        expect(keyed(other), findsNothing, reason: '${l.name} draws no $other');
      }
    }
    // On a device that never chose (nothing kept under the name), a space's call picks for itself: a few people a
    // grid of tiles, a great many with nobody on video faces, and with video on a grid again; the list's rows nowhere.
    for (final (n, video, key) in [(6, 0, 'call-grid'), (25, 0, 'call-faces'), (25, 3, 'call-grid')]) {
      await h.shoot(tester, TelegramCall(call: crowd(h, n, video: video, myVideo: video > 0)), 'never-chose-$n-$video', dark: true, dir: shotsDir);
      expect(keyed(key), findsOneWidget, reason: '$n people, $video on video');
      expect(keyed('tg-face-p0'), findsNothing, reason: '$n people, $video on video: not the list');
      expect(accounted(tester), n, reason: '$n people, $video on video');
      expect(tester.takeException(), isNull, reason: '$n people, $video on video');
    }
    // A friend's or a group's the same: its people over the dock, laid out by themselves.
    for (final (n, key) in [(2, 'call-grid'), (25, 'call-faces')]) {
      Voice.instance.session = crowdSession(n);
      await h.shoot(tester, const VoiceScreen(), 'never-chose-friend-$n', dark: true, dir: shotsDir);
      expect(find.byType(LiveCallPeople), findsOneWidget, reason: '$n in a friend\'s call');
      expect(keyed(key), findsOneWidget, reason: '$n in a friend\'s call');
      expect(tester.takeException(), isNull, reason: '$n in a friend\'s call');
    }
    Voice.instance.session = null;
    // And a page drawn with no choices over it at all.
    await tester.pumpWidget(const SizedBox());
    late CallLayout alone;
    await tester.pumpWidget(Builder(builder: (context) {
      alone = CallLayout.at(context);
      return const SizedBox();
    }));
    expect(alone, CallLayout.auto);
    await away(tester);
  });
}
