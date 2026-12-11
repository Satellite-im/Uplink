/// How the people in a call are laid out, where there may be a great many of them (Matt, 2026-12-04: "The active call
/// screen could be closer to discord or other apps, right now it's quite limited and gets cramped very fast keep the
/// call controls the same but make the background black on it and come up with a few alternate versions for calls
/// that automaticlaly fits a lot of users").
///
/// One value chooses ([CallLayout], kept under `call_layout`): a grid of tiles, a speaker view and a field of faces,
/// and one that picks among those three by itself, which is what a call is where nobody chose
/// ([CallLayout.fallback]; Matt, 2026-12-04, asked which is the default: "Automatic"). A person chooses among the four
/// in the call itself, with its view button ([CallViewMenu]; Matt, 2026-12-04, asked whether a call gets a view button
/// to switch to Grid, Speaker or Faces: "Add a view button"); the list the call had is the page a press on a layout's
/// count of those who don't fit opens. Each of the three sizes itself to the room it is given and to how many are in
/// the call ([fitCallGrid], [fitSpeaker], [fitCallFaces]): nobody arranges anything, nothing scrolls off unseen
/// without a count that says so, and nothing is drawn smaller than it can be read. They are drawn by [CallPeople],
/// from the same account of the call the page already has ([SpaceCall]), so a space's call
/// (lib/ui/space_designs/telegram.dart) and a friend's or a group's (lib/ui/voice_screen.dart) share them. The call's
/// buttons are not in here and are as they were.
///
/// The ground under a call is black in every look ([CallGround]).
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../analytics/analytics.dart' show UsageName;
import '../app_state.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../custom_theme.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../looks.dart';
import '../voice/roles.dart';
import 'common.dart' show IconTap;
import 'connecting_banner.dart';
import 'flat_line.dart' show pictureOfSpace;
import 'headset_line.dart';
import 'hangout_screen.dart' show SpacePicture, roleInk;
import 'ripple_avatar.dart';
import 'skeleton.dart';
import 'space_designs/space_design.dart';
import 'spotify_panel.dart' show SongCover;
import 'tile_grid.dart';
import 'voice_screen.dart' show LinkBadge, TileTool, TileTools, callFace, ownVideoTools;

/// The ways a call's people are laid out, each with the name, the line and the icon the call's view menu shows for it
/// ([CallViewMenu], which draws the name and the line in the language the app is in).
enum CallLayout {
  /// As it was: everyone a row in a list that scrolls, video tiles above it. Not one of the views a person chooses
  /// between ([offered]), so it has no line: the list is the page a press on a layout's count of those who don't fit
  /// opens.
  list(label: 'List', hint: '', icon: Lucide.layoutList),

  /// Everyone a tile, the grid choosing its own rows, columns and tile size as people come and go.
  grid(label: 'Grid', hint: 'Everyone the same size', icon: Lucide.layoutGrid),

  /// Whoever is talking (or a shared screen) large, the rest in a strip that scrolls.
  speaker(label: 'Speaker', hint: 'Whoever is talking, large', icon: Lucide.userRound),

  /// Faces as circles with a ring on whoever talks: the most people in the least room.
  faces(label: 'Faces', hint: 'Round faces, for a big call', icon: Lucide.users),

  /// Picks among the three by itself: a grid; faces once a call with no video outgrows its tiles; the speaker view on
  /// a phone while a screen is shared.
  auto(label: 'Automatic', hint: 'Picks the layout for you', icon: Lucide.sparkles);

  const CallLayout({required this.label, required this.hint, required this.icon});
  final String label;
  final String hint;
  final LucideIcon icon;

  /// The views a person chooses between in a call, in the order its view menu has them: the one that picks for
  /// itself first, then the three it picks among.
  static const offered = [auto, grid, speaker, faces];

  /// Where the choice is kept: on this device, for every call.
  static const pref = 'call_layout';

  /// What a device that never chose has: the one that picks for itself (Matt, 2026-12-04, shown each of them side by
  /// side and asked which is the default: "Automatic").
  static const fallback = CallLayout.auto;

  /// The one chosen on this device, kept under [pref] by name; [fallback] where none, or a name no longer known.
  static CallLayout of(AppState app) {
    final name = app.choice(pref, '');
    for (final l in values) {
      if (l.name == name) return l;
    }
    return fallback;
  }

  /// [of] the app's choices at [context], which then follows the choice; [fallback] where there are none over it (a
  /// page drawn alone in a test).
  static CallLayout at(BuildContext context) {
    final app = AppState.maybeOf(context);
    return app == null ? fallback : of(app);
  }

  /// Whether what is shown large in the call (a shared screen, whoever was pinned) is placed among the people, the
  /// strip beside it, rather than laid over the whole call: the speaker view's way always, and the automatic one's on
  /// a [phone], where the picture is as large either way and the people and the buttons stay in reach. On a computer
  /// the automatic one leaves it over the call, where it is far larger.
  bool stagesInline({required bool phone}) => this == CallLayout.speaker || (this == CallLayout.auto && phone);

  /// What [auto] is drawn as in [room] (the others are themselves): the speaker view while something is shown large
  /// among the people ([staged]); faces where nobody has video on and a grid of all [n] would not fit, or its tiles
  /// would be narrower than [roomyTile]; else the grid.
  CallLayout resolved({required Size room, required int n, required bool anyVideo, required bool staged, double gap = 8}) {
    if (this != CallLayout.auto) return this;
    if (staged) return CallLayout.speaker;
    if (anyVideo) return CallLayout.grid;
    final grid = fitCallGrid(room, n, gap: gap);
    return grid.more > 0 || grid.tile.width < roomyTile ? CallLayout.faces : CallLayout.grid;
  }

  /// The narrowest a tile with only a face in it is worth being: narrower, the same people read better as faces.
  static const roomyTile = 110.0;
}

// --- the arithmetic --------------------------------------------------------------------------------------------------

/// A grid's answer: [cols] by [rows] cells of [tile], [shown] of them people and, where [more] is over 0, the last
/// cell the count of those who have none. `shown + more` is always everyone asked about. A [tile] of nothing means
/// the room holds no grid at all (smaller than one tile).
typedef CallFit = ({int cols, int rows, Size tile, int shown, int more});

/// The least a tile may be: a face, a name under it, and still something to press.
const Size leastCallTile = Size(88, 66);

/// [n] tiles in [room], [gap] between them, every one the same size and as large as fits: every number across is
/// tried and the one giving the biggest tiles kept. A tile is no wider for its height than [widest] (4:3, as a
/// computer's video tiles are) and no narrower than [tallest] (3:4, an upright phone's), and never smaller than
/// [least]. A phone's grid asks for its pictures' own shapes, which may be far narrower: where no number across
/// gives tiles of the shapes asked for that are as large as the least, the shapes give way as far as the grid's own
/// (4:3 and 3:4). Where [n] at the least size are more than the room holds, the room is filled with as many cells as
/// fit: the last is the count ([CallFit.more]) and the others people, and there the least size comes before the shape.
CallFit fitCallGrid(Size room, int n, {double gap = 8, Size least = leastCallTile, double widest = tileAspect, double tallest = 3 / 4}) {
  if (n <= 0) return (cols: 0, rows: 0, tile: Size.zero, shown: 0, more: 0);
  if (room.width < least.width || room.height < least.height) return (cols: 0, rows: 0, tile: Size.zero, shown: 0, more: n);
  Size shaped(double w, double h, double widest, double tallest) => w > h * widest ? Size(h * widest, h) : (w < h * tallest ? Size(w, w / tallest) : Size(w, h));
  bool under(Size tile) => tile.width < least.width - 1e-9 || tile.height < least.height - 1e-9;
  ({int cols, int rows, Size tile})? fit(double widest, double tallest) {
    ({int cols, int rows, Size tile})? best;
    for (var cols = 1; cols <= n; cols++) {
      final rows = (n / cols).ceil();
      final w = (room.width - gap * (cols - 1)) / cols, h = (room.height - gap * (rows - 1)) / rows;
      if (w < least.width || h < least.height) continue;
      final tile = shaped(w, h, widest, tallest);
      if (under(tile)) continue;
      if (best == null || tile.width * tile.height > best.tile.width * best.tile.height * 1.0001) best = (cols: cols, rows: rows, tile: tile);
    }
    return best;
  }

  final best = fit(widest, tallest) ?? fit(math.max(widest, tileAspect), math.min(tallest, 3 / 4));
  if (best != null) return (cols: best.cols, rows: best.rows, tile: best.tile, shown: n, more: 0);
  final cols = ((room.width + gap) / (least.width + gap)).floor(), rows = ((room.height + gap) / (least.height + gap)).floor();
  // One cell could only be the count, with nobody beside it: no grid.
  if (cols * rows < 2) return (cols: 0, rows: 0, tile: Size.zero, shown: 0, more: n);
  final shown = cols * rows - 1;
  final cell = Size((room.width - gap * (cols - 1)) / cols, (room.height - gap * (rows - 1)) / rows), tile = shaped(cell.width, cell.height, widest, tallest);
  return (cols: cols, rows: rows, tile: under(tile) ? cell : tile, shown: shown, more: n - shown);
}

/// The tile of a picture shaped [shape] (its width over its height) in the [cell] a phone's layout gives it. A
/// phone's tile is the shape of the picture in it, so all of what the camera films shows and nothing stands beside
/// it (GMFB-71, Matt: "Videos are still rectangular on mobile and don't show the whole camera resolution"): the
/// largest of that shape the cell holds. Null where that would be smaller than a tile may be ([least]: an upright
/// picture in a cell far wider than tall, in a big call or a strip): there the tile is its cell and the picture fills
/// it, cut to it, as a thumbnail is.
Size? fitPictureTile(Size cell, double shape, {Size least = leastCallTile}) {
  if (!shape.isFinite || shape <= 0 || cell.isEmpty) return null;
  final size = cell.width > cell.height * shape ? Size(cell.height * shape, cell.height) : Size(cell.width, cell.width / shape);
  return size.width < least.width - 1e-9 || size.height < least.height - 1e-9 ? null : size;
}

/// The widest and the tallest a phone's grid tries its cells at, from the shapes of the pictures in it ([shapes],
/// each a width over a height): no cell wider than the widest picture nor narrower than the narrowest, so two upright
/// phones' pictures stand side by side at their own shape rather than one over the other in cells twice as wide as
/// they are. Kept between 9:16 and 16:9. Null where no picture's shape is known yet.
({double widest, double tallest})? pictureShapes(Iterable<double> shapes) {
  final known = [for (final s in shapes) if (s.isFinite && s > 0) s.clamp(9 / 16, 16 / 9).toDouble()];
  if (known.isEmpty) return null;
  return (widest: known.reduce(math.max), tallest: known.reduce(math.min));
}

/// A phone's grid of [n], [shapes] the shapes of the pictures among them (each a width over a height; everyone else
/// is a face). Two grids are tried, the one the room gives as ever ([fitCallGrid] at its own shapes) and the one
/// whose cells are the pictures' shapes ([pictureShapes]), and the one kept is the one that fills more of the room
/// with what is looked at: a face's tile fills its cell, a picture's is the largest of its own shape its cell holds
/// ([fitPictureTile]), and a picture that would be cut to its cell counts for nothing. So one camera among many
/// faces leaves everyone's tile as it was, its own tile upright in the middle of its cell, rather than making every
/// tile in the call the shape of one picture; and where most have a camera on, the cells are the pictures' shape
/// (two upright phones side by side, not one over the other in cells twice as wide as they are). Where the two fill
/// as much, the pictures' shape: tiles standing together rather than each in the middle of a larger cell. A grid
/// that holds everyone comes before one that counts some of them.
CallFit fitPicturedGrid(Size room, int n, Iterable<double> shapes, {double gap = 8, Size least = leastCallTile}) {
  final plain = fitCallGrid(room, n, gap: gap, least: least);
  final known = [for (final s in shapes) if (s.isFinite && s > 0) s];
  final range = pictureShapes(known);
  if (range == null) return plain;
  final pictured = fitCallGrid(room, n, gap: gap, least: least, widest: range.widest, tallest: range.tallest);
  if (pictured.more > 0 || pictured.tile == Size.zero) return plain;
  if (plain.more > 0 || plain.tile == Size.zero) return pictured;
  double filled(CallFit fit) {
    var sum = math.max(0, n - known.length) * fit.tile.width * fit.tile.height;
    for (final shape in known) {
      final tile = fitPictureTile(fit.tile, shape, least: least);
      if (tile != null) sum += tile.width * tile.height;
    }
    return sum;
  }

  return filled(pictured) >= filled(plain) * 0.9999 ? pictured : plain;
}

/// The faces' answer: [cols] by [rows] cells of [cell], a face [face] across at the top of each and a name under it;
/// [shown] and [more] as a grid's ([CallFit]). A [face] of 0 means the room holds none.
typedef FacesFit = ({int cols, int rows, double face, Size cell, int shown, int more});

/// The smallest and the largest a face in the field of faces is.
const double leastCallFace = 44, mostCallFace = 112;

/// What a face's cell has beyond the face: room either side for a name wider than it, and the name's line under it
/// at the app's own text size.
const double _faceSide = 20, _faceName = 20;

/// How much taller a line of words [size] high is drawn than at the app's own text size, where a larger one was chosen
/// (lib/ui/text_scale.dart) or the device asks for one: nothing at 100%. What is laid out round a name allows for it,
/// so larger words make the faces smaller or fewer and are never cut.
double _grown(BuildContext context, double size) => math.max(0.0, MediaQuery.textScalerOf(context).scale(size) - size) * 1.3;

/// [n] faces in [room]: the largest face, from [most] down to [least], at which everyone fits, the rows as even as
/// they come. Where not everyone fits at the least, as many cells as the room holds, the last of them the count.
/// [name]: what a cell has under its face for the name's line, more where the words are drawn larger.
FacesFit fitCallFaces(Size room, int n, {double gapX = 8, double gapY = 10, double least = leastCallFace, double most = mostCallFace, double name = _faceName}) {
  if (n <= 0) return (cols: 0, rows: 0, face: 0, cell: Size.zero, shown: 0, more: 0);
  Size cell(double d) => Size(d + _faceSide, d + name);
  int across(double d) => ((room.width + gapX) / (cell(d).width + gapX)).floor();
  int down(double d) => ((room.height + gapY) / (cell(d).height + gapY)).floor();
  // Room for nobody, or for the count alone with nobody beside it: no faces.
  if (across(least) * down(least) < math.min(n, 2)) return (cols: 0, rows: 0, face: 0, cell: Size.zero, shown: 0, more: n);
  for (var d = most; d >= least; d -= 1) {
    final cols = across(d), rows = down(d);
    if (cols * rows < n) continue;
    // No more rows than are needed, and no more across than fills them evenly: seven are four and three, not six and one.
    final used = (n / cols).ceil();
    return (cols: (n / used).ceil(), rows: used, face: d, cell: cell(d), shown: n, more: 0);
  }
  final cols = across(least), rows = down(least), shown = cols * rows - 1;
  return (cols: cols, rows: rows, face: least, cell: cell(least), shown: shown, more: n - shown);
}

/// The speaker view's answer: the strip of everyone else [side] the large picture (at the end) or under it; [large]
/// the room the large picture has; [strip] the strip's own box, [tile] each tile in it and [lanes] how many of them
/// stand across it (columns beside the picture; one row under it). A [tile] of nothing means the room is too small
/// for the view.
typedef SpeakerFit = ({bool side, Size large, Size strip, Size tile, int lanes});

/// The speaker view in [room] with [others] in the strip: the strip goes where it leaves a picture shaped [aspect]
/// (4:3 for a face or a camera, 16:9 for a shared screen) the larger, beside it in a wide room and under it in a tall
/// one. Its tiles are 4:3, comfortable while they all fit and shrinking towards the least a tile may be
/// ([leastCallTile]) as there come to be more than fit. More than fit at the least: beside the picture they stand in
/// as many columns as the room has to spare beyond the picture at its [widest], and what still does not fit scrolls,
/// the tiles sized so that part of the next one shows where the strip ends ([peekingTile]) and says so.
SpeakerFit fitSpeaker(Size room, int others, {double gap = 8, double aspect = tileAspect, double widest = 16 / 9}) {
  const none = (side: false, large: Size.zero, strip: Size.zero, tile: Size.zero, lanes: 0);
  if (room.width < 200 || room.height < 150) return none;
  double held(Size box) {
    final w = math.min(box.width, box.height * aspect);
    return w <= 0 ? 0 : w * (w / aspect);
  }

  const least = leastCallTile;
  final many = math.max(1, others);
  // Beside it: 4:3 tiles in a column, from 184 wide down to the least a tile may be.
  var sideW = (room.width * 0.18).clamp(104.0, 184.0);
  var lanes = 1;
  final fitsDown = ((room.height + gap) / many - gap) * tileAspect;
  if (fitsDown >= least.width) {
    sideW = math.min(sideW, fitsDown);
  } else {
    // What the room has beyond the picture at its widest, in columns.
    int across(double w) => math.max(1, ((room.width - room.height * widest) / (w + gap)).floor());
    final down = ((room.height + gap) / (least.height + gap)).floor();
    lanes = math.min((many / down).ceil(), across(least.width));
    sideW = least.width;
    if (lanes * down < many) {
      sideW = peekingTile(room.height, least.height, gap) * tileAspect;
      lanes = across(sideW);
    }
  }
  final stripW = lanes * sideW + (lanes - 1) * gap;
  final side = (side: true, large: Size(room.width - stripW - gap, room.height), strip: Size(stripW, room.height), tile: Size(sideW, sideW / tileAspect), lanes: lanes);
  // Under it: 4:3 tiles in a row, from 104 high down to the least a tile may be.
  var underH = (room.height * 0.2).clamp(least.height, 104.0);
  final fitsAcross = ((room.width + gap) / many - gap) / tileAspect;
  if (fitsAcross < underH) underH = fitsAcross >= least.height ? fitsAcross : peekingTile(room.width, least.width, gap) / tileAspect;
  final under = (side: false, large: Size(room.width, room.height - underH - gap), strip: Size(room.width, underH), tile: Size(underH * tileAspect, underH), lanes: 1);
  return held(side.large) > held(under.large) ? side : under;
}

/// How long a tile is along a strip [extent] long that scrolls, where it would be [least]: [least] itself where
/// between a third and four fifths of the next tile then shows at the strip's end, and otherwise the next size up
/// at which a whole number of tiles and half of another show. A strip that ends exactly on a tile's edge looks as if
/// there were no more.
double peekingTile(double extent, double least, double gap) {
  final whole = ((extent + gap) / (least + gap)).floor();
  final next = extent - whole * (least + gap);
  if (next >= least * 0.3 && next <= least * 0.8) return least;
  for (var k = whole; k >= 1; k--) {
    final size = (extent - k * gap) / (k + 0.5);
    if (size >= least) return size;
  }
  return least;
}

/// How many small faces in a row [room] holds where it holds no layout at all (a pane dragged almost shut): faces
/// [face] across, [shown] of them, then the count of the [more] who have none, [count] wide at the most. A [face] of
/// 0: not even that.
({double face, int shown, int more}) fitCallRow(Size room, int n, {double gap = 6, double count = 44}) {
  final face = math.min(40.0, room.height);
  if (n <= 0 || face < 20) return (face: 0, shown: 0, more: math.max(0, n));
  final all = ((room.width + gap) / (face + gap)).floor();
  if (all >= n) return (face: face, shown: n, more: 0);
  // Not even the count's width: nothing.
  if (room.width < count) return (face: 0, shown: 0, more: n);
  final shown = ((room.width - count) / (face + gap)).floor();
  return (face: face, shown: shown, more: n - shown);
}

/// Who the speaker view shows large: whoever is loudest now, this device aside, once the one shown ([showing], since
/// [since]) has been there for [hold], so two people talking over each other do not flick the picture back and forth.
/// It stays on whoever spoke last through a silence. Someone who has left gives way at once; before anyone has spoken
/// it is the first of the others, and alone it is this device.
String speakerNow({required List<SpacePerson> people, required Map<String, double> levels, required DateTime now, String? showing, DateTime? since, Duration hold = const Duration(milliseconds: 1200)}) {
  final others = [for (final p in people) if (!p.me && !p.music) p];
  if (others.isEmpty) return people.isEmpty ? 'me' : people.first.id;
  SpacePerson? loudest;
  var most = SpaceCall.talking;
  for (final p in others) {
    final l = p.muted ? 0.0 : (levels[p.id] ?? 0);
    if (l > most) {
      loudest = p;
      most = l;
    }
  }
  final here = showing != null && others.any((p) => p.id == showing);
  if (!here) return (loudest ?? others.first).id;
  if (loudest == null || loudest.id == showing) return showing;
  return since == null || now.difference(since) >= hold ? loudest.id : showing;
}

/// Who has a place where there are fewer [places] than [people]: this device, then whoever has video on, then whoever
/// spoke last ([heard]), then as they came. Whoever had a place ([before], in the order drawn) and still merits one
/// keeps it where it was, and a newcomer takes the place of whoever lost theirs, so the tiles stay put while people
/// talk. With places for all, everyone, as they came.
List<String> seatCall({required List<SpacePerson> people, required int places, List<String> before = const [], Map<String, DateTime> heard = const {}}) {
  if (places >= people.length) return [for (final p in people) p.id];
  if (places <= 0) return const [];
  final came = {for (var i = 0; i < people.length; i++) people[i].id: i};
  final ranked = [...people]..sort((a, b) {
      if (a.me != b.me) return a.me ? -1 : 1;
      if (a.video != b.video) return a.video ? -1 : 1;
      final ha = heard[a.id], hb = heard[b.id];
      if (ha != hb) {
        if (ha == null) return 1;
        if (hb == null) return -1;
        final c = hb.compareTo(ha);
        if (c != 0) return c;
      }
      return came[a.id]!.compareTo(came[b.id]!);
    });
  final keep = {for (final p in ranked.take(places)) p.id};
  final out = <String?>[for (final id in before.take(places)) keep.contains(id) ? id : null];
  while (out.length < places) {
    out.add(null);
  }
  final had = out.whereType<String>().toSet();
  final fresh = [for (final p in people) if (keep.contains(p.id) && !had.contains(p.id)) p.id];
  for (var i = 0, f = 0; i < out.length && f < fresh.length; i++) {
    if (out[i] == null) out[i] = fresh[f++];
  }
  return out.whereType<String>().toList();
}

/// The strip's order in the speaker view: everyone in [ids] but whoever is shown [large]. Whoever was in it
/// ([before]) keeps their place, and whoever comes back from being shown large takes the place of whoever went up, so
/// one tile changes and none moves; anyone new goes at the end.
List<String> stripOrder(List<String> before, List<String> ids, String? large) {
  final want = [for (final id in ids) if (id != large) id];
  final wanted = want.toSet();
  // A place whose person is no longer in the strip is left open (null) where they went up, and closed where they left.
  final out = <String?>[for (final id in before) if (wanted.contains(id)) id else if (id == large) null];
  final had = out.whereType<String>().toSet();
  final fresh = [for (final id in want) if (!had.contains(id)) id];
  var f = 0;
  for (var i = 0; i < out.length && f < fresh.length; i++) {
    if (out[i] == null) out[i] = fresh[f++];
  }
  return [...out.whereType<String>(), ...fresh.skip(f)];
}

// --- the ground ------------------------------------------------------------------------------------------------------

/// The ground under a call: black, in every look, light or dark (Matt, 2026-12-04: "keep the call controls the same but
/// make the background black on it"), as Discord's and FaceTime's are. What stands on it (the header, the people, the
/// call's buttons, untouched) is drawn in the look's dark half so it reads there: the page's attributes are laid again
/// with `theme: dark`, as a look's preview lays a look's (lib/ui/look_picker.dart), and where the look has no dark
/// half (Mist, a light look of one's own) in Uplink's own dark. `.app-call` (assets/css/ink.css) makes the ground
/// itself black: `glacier-bg`, which the page and the buttons' pill are drawn from.
///
/// It paints nothing itself: whatever page is under it paints its own ground, now black.
class CallGround extends StatelessWidget {
  const CallGround({super.key, required this.child, this.bars = false});
  final Widget child;

  /// The call is the whole screen of a phone: the status bar's clock and battery are drawn light, over black, whatever
  /// the app's theme. Not in a pane beside a list, where the bar is over the list too.
  final bool bars;

  /// The page's attributes for what stands on a call's ground, from those in force round it.
  static Map<String, String> attrsOn(Tokens outer) {
    if (outer.isDark) return outer.attrs;
    final preset = outer.attrs['theme-preset'];
    final dark = preset == null || (preset != CustomTheme.preset && Look.named(preset).dark);
    return {
      for (final e in outer.attrs.entries)
        // A look with no dark half is left for Uplink's own, and its corners with it.
        if (dark || (e.key != 'theme-preset' && e.key != 'rounding')) e.key: e.value,
      'theme': 'dark',
    };
  }

  @override
  Widget build(BuildContext context) {
    final outer = context.tokens;
    Widget ground = GlacierScope(classes: const {'app-call'}, child: child);
    if (bars) {
      ground = AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(statusBarColor: const Color(0x00000000), systemNavigationBarColor: const Color(0x00000000)),
        child: ground,
      );
    }
    if (outer.isDark) return ground;
    return GlacierTheme(sheet: outer.sheet, attrs: attrsOn(outer), typography: outer.typography, child: ground);
  }
}

// --- the view button -------------------------------------------------------------------------------------------------

/// What a call's view button opens (Matt, 2026-12-04, asked whether a call gets a view button to switch to Grid,
/// Speaker or Faces: "Add a view button"): the views a person chooses between ([CallLayout.offered]), each with its
/// icon, its name and a line under it, and a check on the one this device has. A press keeps it on this device, for
/// every call ([CallLayout.pref]), which the call's page follows at once, and puts the menu away ([close]).
///
/// Drawn as the menu of a space's call beside it is (lib/ui/space_designs/telegram.dart), which shows it from the
/// view button in its own header; a friend's or a group's call has [CallViewButton] on its bar.
class CallViewMenu extends StatelessWidget {
  const CallViewMenu({super.key, required this.close});
  final VoidCallback close;

  /// The view button's icon, in both kinds of call.
  static const LucideIcon icon = Lucide.layoutGrid;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final app = AppState.maybeOf(context);
    final chosen = CallLayout.at(context);
    return Container(
      key: const ValueKey('call-view-menu'),
      width: 270,
      padding: EdgeInsets.symmetric(vertical: t.space(1)),
      decoration: BoxDecoration(
        color: t.color('app-paper'),
        borderRadius: BorderRadius.circular(t.radius('lg')),
        border: Border.all(color: t.color('app-rule')),
        boxShadow: t.shadowOf('0 8px 28px rgba(0,0,0,0.22)'),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final l in CallLayout.offered)
          UsageName(
            l.label,
            child: GlacierPressable(
              key: ValueKey('call-view-${l.name}'),
              onPressed: () {
                app?.set(CallLayout.pref, l.name);
                close();
              },
              semanticLabel: l.label.t,
              selected: l == chosen,
              builder: (context, state) => Container(
                color: state.hovered || state.pressed ? t.color('app-paper-2') : null,
                padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
                child: Row(children: [
                  AppIcon(l.icon, size: 20, wash: false, color: t.color('app-ink-2')),
                  SizedBox(width: t.space(4)),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.label.t, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink'))),
                        // Two lines where a language's words for it are longer than the English.
                        Text(l.hint.t, maxLines: 2, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                      ]),
                    ),
                  ),
                  if (l == chosen) ...[
                    SizedBox(width: t.space(2)),
                    AppIcon(Lucide.check, key: const ValueKey('call-view-chosen'), size: 18, wash: false, color: t.color('app-ink')),
                  ],
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A call's view button on a page's bar (a friend's or a group's call, lib/ui/voice_screen.dart), with
/// [CallViewMenu] hung under it. The menu is laid over the whole window, as the menu of a space's call is, its far
/// corner under the button's, so it opens toward the middle of the page whichever way the app is drawn; a press
/// anywhere else puts it away.
class CallViewButton extends StatefulWidget {
  const CallViewButton({super.key});

  @override
  State<CallViewButton> createState() => _CallViewButtonState();
}

class _CallViewButtonState extends State<CallViewButton> {
  final _portal = OverlayPortalController();
  final _under = LayerLink();

  void _show(bool open) => setState(() => open ? _portal.show() : _portal.hide());

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final far = rtl ? Alignment.topLeft : Alignment.topRight;
    return OverlayPortal(
      controller: _portal,
      overlayLocation: OverlayChildLocation.rootOverlay,
      overlayChildBuilder: (context) => Stack(children: [
        Positioned.fill(child: GestureDetector(key: const ValueKey('call-view-away'), behavior: HitTestBehavior.opaque, onTap: () => _show(false), child: const ColoredBox(color: Color(0x00000000)))),
        CompositedTransformFollower(
          link: _under,
          showWhenUnlinked: false,
          targetAnchor: rtl ? Alignment.bottomLeft : Alignment.bottomRight,
          followerAnchor: far,
          offset: Offset(0, t.space(1)),
          child: Align(alignment: far, widthFactor: 1, heightFactor: 1, child: CallViewMenu(close: () => _show(false))),
        ),
      ]),
      child: CompositedTransformTarget(
        link: _under,
        child: IconTap(key: const ValueKey('call-view'), icon: CallViewMenu.icon, label: 'Call layout', onPressed: () => _show(!_portal.isShowing)),
      ),
    );
  }
}

// --- the people ------------------------------------------------------------------------------------------------------

/// A call's people, laid out by [layout] in the room this is given: the grid, the speaker view or the field of faces
/// (the list is its page's own to draw). It listens to how loud everyone is only to know who spoke last, and is built
/// again only when that changes who is shown or where (GMFB-6); each tile follows its own person's voice.
class CallPeople extends StatefulWidget {
  const CallPeople({super.key, required this.call, required this.layout, this.whole = false, this.stage, this.onEveryone, this.padding, this.now});
  final SpaceCall call;
  final CallLayout layout;

  /// A phone: a camera's picture is drawn whole, nothing cut off, and its tile is the picture's own shape (GMFB-71);
  /// a computer's fills its tile.
  final bool whole;

  /// What is shown large in the call (a shared screen, or whoever was pinned: lib/ui/screen_share.dart's ScreenStage),
  /// for the speaker view to place where it shows whoever is talking. Given only where [CallLayout.stagesInline].
  final Widget? stage;

  /// Opens everyone in the call as a list: what a press on the count of those who don't fit does.
  final void Function(BuildContext context)? onEveryone;
  final EdgeInsetsGeometry? padding;

  /// The time, for a test; the clock's otherwise.
  final DateTime Function()? now;

  /// Drawn where the picture of someone with video on would be, for a test, which has no stream.
  @visibleForTesting
  static Widget Function(SpacePerson person)? debugPicture;

  @override
  State<CallPeople> createState() => _CallPeopleState();
}

class _CallPeopleState extends State<CallPeople> {
  /// When each was last heard talking.
  final Map<String, DateTime> _heard = {};

  /// Who the speaker view shows large, and since when; and whether it is showing anyone now (not while another layout
  /// is drawn, or a shared screen is in the large picture's place), which is when a change of speaker is watched for.
  String? _speaker;
  DateTime? _since;
  bool _speaking = false;

  /// Who has a place while not everyone does, in the order drawn, and how many places there were at the last layout
  /// (0: everyone has one, and nothing is watched for).
  List<String> _seats = const [];
  int _places = 0;

  /// The strip's order in the speaker view.
  List<String> _strip = const [];

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    widget.call.levels.addListener(_levels);
  }

  @override
  void didUpdateWidget(CallPeople old) {
    super.didUpdateWidget(old);
    if (old.call.levels != widget.call.levels) {
      old.call.levels.removeListener(_levels);
      widget.call.levels.addListener(_levels);
    }
  }

  @override
  void dispose() {
    widget.call.levels.removeListener(_levels);
    super.dispose();
  }

  /// A reading of how loud everyone is: who spoke is noted, and the page is built again only where that changes who
  /// is shown large or who has a place.
  void _levels() {
    if (!mounted) return;
    final call = widget.call, levels = call.levels.value, now = _now;
    for (final p in call.people) {
      if (!p.music && call.isTalking(p, levels)) _heard[p.id] = now;
    }
    final turned = _speaking && speakerNow(people: call.people, levels: levels, now: now, showing: _speaker, since: _since) != _speaker;
    final moved = _places > 0 && _places < call.people.length && !listEquals(seatCall(people: call.people, places: _places, before: _seats, heard: _heard), _seats);
    if (turned || moved) setState(() {});
  }

  /// Whoever is shown large now ([speakerNow]), kept with when they came to be.
  String _speakerOf(SpaceCall call) {
    final now = _now;
    final next = speakerNow(people: call.people, levels: call.levels.value, now: now, showing: _speaker, since: _since);
    if (next != _speaker) {
      _speaker = next;
      _since = now;
    }
    return next;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final call = widget.call;
    final gap = t.space(2);
    final pad = widget.padding ?? EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(1), t.space(3), t.space(3));
    return Padding(
      padding: pad,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // What the call is still waiting for, above its people (lib/ui/connecting_banner.dart); nothing, and no room
        // kept, once it is through.
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: ConnectingBanner(wide: true, padding: EdgeInsets.only(bottom: gap)))),
        // A Bluetooth headset in call mode, with a press to talk through this computer's microphone
        // (lib/ui/headset_line.dart), as the list layout has it.
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: HeadsetLine(padding: EdgeInsets.only(bottom: gap)))),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            final room = box.biggest;
            final n = call.people.length + call.coming;
            // Alone, with nothing shown large: you, and that you wait.
            if (call.others.isEmpty && call.coming == 0 && widget.stage == null) {
              _places = 0;
              _speaking = false;
              return _Alone(call: call, room: room, whole: widget.whole);
            }
            final layout = widget.layout.resolved(room: room, n: n, anyVideo: call.withVideo.isNotEmpty, staged: widget.stage != null, gap: gap);
            _speaking = false;
            Widget? drawn;
            if (layout == CallLayout.speaker) drawn = _speakerView(context, call, room, gap);
            if (layout == CallLayout.faces) drawn = _facesView(context, call, room, n);
            drawn ??= _gridView(context, call, room, n, gap);
            return drawn ?? _rowView(context, call, room, n);
          }),
        ),
      ]),
    );
  }

  /// Who is drawn where there are [places] for people: everyone as they came where that is all of them, else
  /// [seatCall]'s, kept for the next time.
  List<SpacePerson> _seated(SpaceCall call, int places) {
    _places = places >= call.people.length ? 0 : places;
    _seats = seatCall(people: call.people, places: places, before: _seats, heard: _heard);
    final by = {for (final p in call.people) p.id: p};
    return [for (final id in _seats) by[id]!];
  }

  /// The count of those with no place, as the last cell: a press opens everyone.
  Widget _more(int more, {bool round = false, double? face}) => _MoreTile(key: const ValueKey('call-more'), more: more, round: round, face: face, onPressed: widget.onEveryone == null ? null : () => widget.onEveryone!(context));

  /// Rows of [cols] cells, centred, a short last row centred under the rest.
  Widget _rows(List<Widget> cells, int cols, Size cell, double gapX, double gapY) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, spacing: gapY, children: [
          for (var r = 0; r * cols < cells.length; r++)
            Row(mainAxisSize: MainAxisSize.min, spacing: gapX, children: [
              for (var i = r * cols; i < cells.length && i < (r + 1) * cols; i++) SizedBox(width: cell.width, height: cell.height, child: cells[i]),
            ]),
        ]),
      );

  Widget? _gridView(BuildContext context, SpaceCall call, Size room, int n, double gap) {
    // A phone's tile is the shape of the picture in it (GMFB-71): its cells are the pictures' shapes where that
    // fills more of the room ([fitPicturedGrid]), and each picture's tile takes its own shape inside its cell
    // ([_PersonTile], which shapes the same pictures: those that have come, their shape known).
    // A computer's camera is wider than tall and its picture fills its tile: once anyone has video on there, no tile
    // is taller than it is wide, so nobody's picture is cut to a sliver.
    final fit = widget.whole
        ? fitPicturedGrid(room, n, [for (final p in call.withVideo) if (!p.screen && p.shape != null && (p.stream != null || CallPeople.debugPicture != null)) p.shape!], gap: gap)
        : fitCallGrid(room, n, gap: gap, tallest: call.withVideo.isEmpty ? 3 / 4 : 1);
    if (fit.tile == Size.zero) return null;
    final people = _seated(call, fit.shown);
    // Whole pixels, so a row's tiles never add up to a hair more than the room.
    final tile = Size(fit.tile.width.floorToDouble(), fit.tile.height.floorToDouble());
    return KeyedSubtree(
      key: const ValueKey('call-grid'),
      child: _rows([
        for (final p in people) _PersonTile(key: ValueKey('call-tile-${p.id}'), call: call, person: p, whole: widget.whole),
        // Those the relay server says are in the call and are not here yet, in bones (SpaceCall.coming).
        for (var i = people.length; i < fit.shown; i++) _ComingTile(key: ValueKey('call-coming-$i')),
        if (fit.more > 0) _more(fit.more),
      ], fit.cols, tile, gap, gap),
    );
  }

  Widget? _facesView(BuildContext context, SpaceCall call, Size room, int n) {
    final fit = fitCallFaces(room, n, name: _faceName + _grown(context, context.tokens.fontSize('xs')));
    if (fit.face == 0) return null;
    final people = _seated(call, fit.shown);
    return KeyedSubtree(
      key: const ValueKey('call-faces'),
      child: _rows([
        for (final p in people) _FaceCell(key: ValueKey('call-face-${p.id}'), call: call, person: p, face: fit.face),
        for (var i = people.length; i < fit.shown; i++) _ComingFace(key: ValueKey('call-coming-$i'), face: fit.face),
        if (fit.more > 0) _more(fit.more, round: true, face: fit.face),
      ], fit.cols, fit.cell, 8, 10),
    );
  }

  Widget? _speakerView(BuildContext context, SpaceCall call, Size room, double gap) {
    final t = context.tokens;
    final stage = widget.stage;
    final large = stage == null ? _speakerOf(call) : null;
    _places = 0;
    _strip = stripOrder(_strip, [for (final p in call.people) p.id], large);
    final fit = fitSpeaker(room, _strip.length + call.coming, gap: gap, aspect: stage == null ? tileAspect : 16 / 9);
    // No room for the view: what is shown large keeps what room there is, and the people are behind Back to call.
    if (fit.tile == Size.zero) return stage == null ? null : KeyedSubtree(key: const ValueKey('call-large'), child: MediaQuery.removePadding(context: context, removeTop: true, child: stage));
    _speaking = stage == null;
    final by = {for (final p in call.people) p.id: p};
    final shown = large == null ? null : by[large];
    // The large picture: a shared screen has all its room, black round it; a person's tile is no wider than 16:9 and
    // no taller than 3:4, and stands with the strip in the middle of the room, not across the room from it.
    var size = fit.large;
    Widget picture;
    if (stage != null) {
      picture = ClipRRect(borderRadius: BorderRadius.circular(t.radius('xl')), child: MediaQuery.removePadding(context: context, removeTop: true, child: stage));
    } else {
      size = Size(math.min(fit.large.width, fit.large.height * 16 / 9).floorToDouble(), math.min(fit.large.height, fit.large.width * 4 / 3).floorToDouble());
      picture = shown == null ? const SizedBox.shrink() : _PersonTile(key: ValueKey('call-large-${shown.id}'), call: call, person: shown, whole: widget.whole, faceMost: 128);
    }
    final tiles = <Widget>[
      for (final id in _strip) _PersonTile(key: ValueKey('call-tile-$id'), call: call, person: by[id]!, whole: widget.whole),
      for (var i = 0; i < call.coming; i++) _ComingTile(key: ValueKey('call-coming-$i')),
    ];
    // Beside the picture the strip runs down, its tiles in columns; under it, along, in one row.
    final across = fit.side ? fit.lanes : tiles.length;
    final all = fit.side ? (tiles.length / fit.lanes).ceil() * (fit.tile.height + gap) - gap : tiles.length * (fit.tile.width + gap) - gap;
    // While they all fit they stand in the middle of the strip; more than fit, it scrolls from its start.
    final strip = SizedBox(
      key: const ValueKey('call-strip'),
      width: fit.strip.width,
      height: fit.strip.height,
      child: all <= (fit.side ? fit.strip.height : fit.strip.width) + 0.01
          ? _rows(tiles, across, fit.tile, gap, gap)
          : GridView.builder(
              scrollDirection: fit.side ? Axis.vertical : Axis.horizontal,
              padding: EdgeInsets.zero,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: fit.side ? fit.lanes : 1,
                mainAxisSpacing: gap,
                crossAxisSpacing: gap,
                // Of a tile, what lies across the strip over what lies along it.
                childAspectRatio: fit.side ? fit.tile.width / fit.tile.height : fit.tile.height / fit.tile.width,
              ),
              itemCount: tiles.length,
              itemBuilder: (_, i) => tiles[i],
            ),
    );
    return Center(
      key: const ValueKey('call-speaker'),
      child: Flex(direction: fit.side ? Axis.horizontal : Axis.vertical, mainAxisSize: MainAxisSize.min, children: [
        SizedBox(key: const ValueKey('call-large'), width: size.width, height: size.height, child: picture),
        SizedBox(width: gap, height: gap),
        strip,
      ]),
    );
  }

  /// Where the room holds no layout: small faces in a row, and the count of the rest.
  Widget _rowView(BuildContext context, SpaceCall call, Size room, int n) {
    final fit = fitCallRow(room, n);
    _places = 0;
    if (fit.face == 0) return const SizedBox.shrink();
    final people = call.people.take(fit.shown).toList();
    return Center(
      key: const ValueKey('call-row'),
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
        for (final p in people) KeyedSubtree(key: ValueKey('call-face-${p.id}'), child: _Face(call: call, person: p, size: fit.face)),
        if (fit.more > 0) SizedBox.square(dimension: fit.face, child: _more(fit.more, round: true, face: fit.face)),
      ]),
    );
  }
}

/// How loud one person is, for what is drawn of them: built again when their own level changes, not at every reading
/// of the call's (GMFB-6: a panel of fifty was otherwise built again several times a second while anyone spoke).
class _LevelOf extends StatefulWidget {
  const _LevelOf({required this.levels, required this.id, required this.builder});
  final ValueListenable<Map<String, double>> levels;
  final String id;
  final Widget Function(BuildContext context, double level) builder;

  @override
  State<_LevelOf> createState() => _LevelOfState();
}

class _LevelOfState extends State<_LevelOf> {
  late double _level = widget.levels.value[widget.id] ?? 0;

  @override
  void initState() {
    super.initState();
    widget.levels.addListener(_read);
  }

  @override
  void didUpdateWidget(_LevelOf old) {
    super.didUpdateWidget(old);
    if (old.levels != widget.levels) {
      old.levels.removeListener(_read);
      widget.levels.addListener(_read);
    }
    _level = widget.levels.value[widget.id] ?? 0;
  }

  @override
  void dispose() {
    widget.levels.removeListener(_read);
    super.dispose();
  }

  void _read() {
    final next = widget.levels.value[widget.id] ?? 0;
    if ((next - _level).abs() < 0.01 && (next > SpaceCall.talking) == (_level > SpaceCall.talking)) return;
    if (mounted) setState(() => _level = next);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _level);
}

/// Someone's face with the app's rings going out from it while they talk: their picture as the space keeps it, or in
/// a friend's call as they sent it (lib/ui/voice_screen.dart's callFace), and the music's cover.
class _Face extends StatelessWidget {
  const _Face({required this.call, required this.person, required this.size});
  final SpaceCall call;
  final SpacePerson person;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = person;
    final name = p.me && p.name.isEmpty ? 'You' : p.name;
    return _LevelOf(
      levels: call.levels,
      id: p.id,
      builder: (context, level) {
        if (p.music) return RippleAvatar(name: p.name, level: level, size: size, child: SongCover(url: p.cover, size: size));
        final loud = p.muted ? 0.0 : level;
        final room = call.room;
        // How this device's connection to them stands, where it isn't simply through (GMFB-4).
        return LinkBadge(
          id: p.id,
          size: size,
          child: room != null
              ? SpacePicture(room: room, id: p.me ? room.me : p.id, builder: (context, picture) => RippleAvatar(name: name, level: loud, muted: p.muted, size: size, child: pictureOfSpace(context, picture, size)))
              : callFace(context, call.channel, p.id, name: name, username: p.username, level: loud, muted: p.muted, size: size),
        );
      },
    );
  }
}

/// The colour of someone's name: their role's where the space has roles worth showing, as the list draws it.
Color _nameInk(Tokens t, SpaceCall call, SpacePerson p) => (p.roleLabel(call.room?.roster) != null ? roleInk(t, p.role ?? Role.defaults.first) : null) ?? t.color('app-ink');

/// Someone in the call as a tile: their camera's picture where it is on and has come, else their face in the middle,
/// with their name on a chip at the foot (a red mark before it while they are not heard; after it, where there is
/// room, that they are a guest or where they are from) and a green edge while they talk. On a phone ([whole]) a tile
/// with a picture in it is that picture's shape (GMFB-71). A press opens what can be done about them, as a press on
/// their row does.
class _PersonTile extends StatelessWidget {
  const _PersonTile({super.key, required this.call, required this.person, this.whole = false, this.faceMost = 96});
  final SpaceCall call;
  final SpacePerson person;
  final bool whole;

  /// The largest the face in it is drawn: larger for whoever the speaker view shows large.
  final double faceMost;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = person;
    final green = t.online;
    // Over one's own camera's picture: the other camera (GMFB-70), or the choice of cameras (GMFB-68).
    final tools = p.me && p.video && !p.screen ? ownVideoTools(onFlip: call.onFlip, onCamera: call.onCamera == null ? null : () => call.onCamera!(context)) : const <TileTool>[];
    final open = call.onPerson == null ? null : () => call.onPerson!(context, p);
    final stand = p.video ? CallPeople.debugPicture?.call(p) : null;
    final pictured = stand != null || (p.video && p.stream != null);
    // On a phone the tile is the shape of the picture in it, once that is known (GMFB-71): the largest of that shape
    // its place holds, in the middle of it. A shared screen is drawn whole on black as it is, and a picture whose
    // shape is not known yet whole in its place, as before.
    final shape = whole && pictured && !p.screen ? p.shape : null;
    // [whole]: the picture drawn whole in the tile; else it fills the tile, cut to it.
    Widget tile({required bool whole}) => TileTools(
      tools: tools,
      child: GlacierPressable(
        onPressed: open,
        onLongPress: open,
        semanticLabel: p.video ? '${p.shown}, video' : p.shown,
        builder: (context, state) => LayoutBuilder(builder: (context, box) {
          final small = box.maxWidth < 132 || box.maxHeight < 100;
          // What the list says after a name, where the tile has room for it: that they are a guest, and what they
          // are when not a person (the music's "Music").
          final said = small ? const <String>[] : [if (p.guest) 'guest', if (p.tag != null) p.tag!];
          final quiet = said.isEmpty ? null : said.join(' · ');
          final corner = t.radius(small ? 'lg' : 'xl');
          final inset = small ? 4.0 : 8.0;
          // The face in the middle of the part above the name's chip, as large as sits well there; the chip is taller
          // where the words are drawn larger.
          final above = math.max(0.0, box.maxHeight - 26 - _grown(context, t.fontSize('xs')));
          final face = (math.min(box.maxWidth, above) * 0.6).clamp(24.0, faceMost);
          return _LevelOf(
            levels: call.levels,
            id: p.id,
            builder: (context, level) {
              final talking = !p.muted && !p.music && level > SpaceCall.talking;
              final edge = talking ? 2.5 : 1.0;
              // Rings round the whole tile where there is a picture in it and so no face to ring.
              return VoiceRipples(
                level: pictured ? level : 0,
                muted: p.muted,
                color: green,
                reach: small ? 8 : 14,
                corner: corner,
                builder: (context, _) => Container(
                  decoration: BoxDecoration(
                    color: t.color(state.hovered || state.pressed ? 'app-paper-3' : 'app-paper-2'),
                    borderRadius: BorderRadius.circular(corner),
                    border: Border.all(color: talking ? green : t.color('app-rule'), width: edge),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(math.max(0, corner - edge)),
                    child: Stack(fit: StackFit.expand, children: [
                      if (stand != null)
                        stand
                      else if (pictured)
                        SpaceVideo(call: call, person: p, whole: whole)
                      else
                        PositionedDirectional(start: 0, end: 0, top: 0, height: above, child: Center(child: ExcludeSemantics(child: _Face(call: call, person: p, size: face)))),
                      PositionedDirectional(
                        start: inset,
                        end: inset,
                        bottom: inset,
                        child: Row(children: [
                          Flexible(
                            child: Container(
                              padding: EdgeInsetsDirectional.fromSTEB(p.muted ? 5 : 7, 2, 7, 2),
                              decoration: BoxDecoration(color: t.color('glacier-bg').withValues(alpha: 0.82), borderRadius: BorderRadius.circular(t.radius('full'))),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                // Which mute it is (GMFB-49): a moderator's, this device's own of them, or theirs.
                                if (p.muted) ...[AppIcon(SpaceWords.mutedIcon(p), size: 12, wash: false, color: t.danger), const SizedBox(width: 3)],
                                Flexible(child: ExcludeSemantics(child: Text(p.shown, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: _nameInk(t, call, p))))),
                                // The name keeps the larger part of the chip.
                                if (quiet != null) ...[
                                  const SizedBox(width: 5),
                                  ConstrainedBox(
                                    constraints: BoxConstraints(maxWidth: math.max(0.0, (box.maxWidth - inset * 2 - 14) * 0.45)),
                                    child: ExcludeSemantics(child: Text(quiet, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))),
                                  ),
                                ],
                              ]),
                            ),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                ),
              );
            },
          );
        }),
      ),
    );
    if (shape == null) return tile(whole: whole);
    return LayoutBuilder(builder: (context, cell) {
      final size = fitPictureTile(cell.biggest, shape);
      // Too small to be a tile of its picture's shape: its place, the picture cut to it.
      if (size == null) return tile(whole: false);
      return Center(child: SizedBox(key: ValueKey('call-whole-${p.id}'), width: size.width.floorToDouble(), height: size.height.floorToDouble(), child: tile(whole: true)));
    });
  }
}

/// Someone in the field of faces: their face, round, with the app's rings while they talk (their camera's picture in
/// it where it is on), a red mark on it while they are not heard, and their name under it.
class _FaceCell extends StatelessWidget {
  const _FaceCell({super.key, required this.call, required this.person, required this.face});
  final SpaceCall call;
  final SpacePerson person;
  final double face;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = person;
    final open = call.onPerson == null ? null : () => call.onPerson!(context, p);
    final stand = p.video ? CallPeople.debugPicture?.call(p) : null;
    final pictured = stand != null || (p.video && p.stream != null);
    final mark = (face * 0.34).clamp(16.0, 26.0);
    return GlacierPressable(
      onPressed: open,
      onLongPress: open,
      semanticLabel: p.video ? '${p.shown}, video' : p.shown,
      builder: (context, state) => Column(children: [
        SizedBox.square(
          dimension: face,
          child: Stack(clipBehavior: Clip.none, children: [
            if (pictured)
              // Their picture in the face's place, ringed as a face is.
              _LevelOf(
                levels: call.levels,
                id: p.id,
                builder: (context, level) {
                  final talking = !p.muted && level > SpaceCall.talking;
                  return VoiceRipples(
                    level: level,
                    muted: p.muted,
                    color: t.online,
                    reach: face / 2 * 0.85,
                    builder: (context, _) => Container(
                      foregroundDecoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: talking ? t.online : t.color('app-rule'), width: talking ? 2.5 : 1)),
                      child: ClipOval(child: SizedBox.square(dimension: face, child: stand ?? SpaceVideo(call: call, person: p))),
                    ),
                  );
                },
              )
            else
              ExcludeSemantics(child: _Face(call: call, person: p, size: face)),
            if (p.muted)
              PositionedDirectional(
                end: -2,
                bottom: -2,
                child: Container(
                  width: mark,
                  height: mark,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: t.color('glacier-bg'), border: Border.all(color: t.color('app-rule'))),
                  alignment: Alignment.center,
                  child: AppIcon(SpaceWords.mutedIcon(p), size: mark * 0.58, wash: false, color: t.danger),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        // The name in what the cell leaves under the face, so a larger text size never pushes a row out of place.
        Expanded(child: Align(alignment: Alignment.topCenter, child: ExcludeSemantics(child: Text(p.shown, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: state.hovered || state.pressed ? t.color('app-ink') : _nameInk(t, call, p)))))),
      ]),
    );
  }
}

/// The count of those who have no place, where a tile or a face would be: "+12". A press opens everyone.
class _MoreTile extends StatelessWidget {
  const _MoreTile({super.key, required this.more, required this.onPressed, this.round = false, this.face});
  final int more;
  final VoidCallback? onPressed;

  /// In the field of faces: a circle [face] across with the words under it kept clear, as a face's cell is.
  final bool round;
  final double? face;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GlacierPressable(
      onPressed: onPressed,
      semanticLabel: '{n} more'.tf({'n': '$more'}),
      builder: (context, state) {
        final ground = t.color(state.hovered || state.pressed ? 'app-paper-3' : 'app-paper-2');
        final words = ExcludeSemantics(child: FittedBox(fit: BoxFit.scaleDown, child: Text('+$more', maxLines: 1, style: pageText(t, t.fontSize(round && (face ?? 0) < 64 ? 'sm' : 'lg'), weight: 'bold', color: t.color('app-ink')))));
        if (round) {
          return Align(
            alignment: Alignment.topCenter,
            child: Container(
              width: face,
              height: face,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(shape: BoxShape.circle, color: ground, border: Border.all(color: t.color('app-rule'))),
              alignment: Alignment.center,
              child: words,
            ),
          );
        }
        return Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(t.radius('lg')), border: Border.all(color: t.color('app-rule'))),
          alignment: Alignment.center,
          child: words,
        );
      },
    );
  }
}

/// Someone the relay server says is in the call and who is not here yet, as a tile in bones.
class _ComingTile extends StatelessWidget {
  const _ComingTile({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Skeleton(
      label: '1 person in the call',
      child: Container(
        decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(t.radius('lg')), border: Border.all(color: t.color('app-rule'))),
        alignment: Alignment.center,
        child: LayoutBuilder(builder: (context, box) => Bone.face((math.min(box.maxWidth, box.maxHeight) * 0.42).clamp(20.0, 72.0))),
      ),
    );
  }
}

/// The same among faces.
class _ComingFace extends StatelessWidget {
  const _ComingFace({super.key, required this.face});
  final double face;

  @override
  Widget build(BuildContext context) => Skeleton(label: '1 person in the call', child: Align(alignment: Alignment.topCenter, child: Bone.face(face)));
}

/// Alone in the call, whatever the layout: you (your camera's picture where it is on), that you are waiting, and a
/// way to bring people in. As much of that as the room holds, so nothing is cut and nothing scrolls: the picture
/// shrinks first, then the line under the title goes, then the button, then the picture.
class _Alone extends StatelessWidget {
  const _Alone({required this.call, required this.room, required this.whole});
  final SpaceCall call;
  final Size room;
  final bool whole;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final me = call.me;
    final title = onceThrough(call, Text('Waiting for others to join', key: const ValueKey('call-waiting'), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink'))));
    final sub = onceThrough(call, Text('Invite people, and they\'ll show up here as they join.', textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))));
    final invite = call.onInvite == null ? null : _InvitePill(onPressed: () => call.onInvite!(context));
    // The heights as drawn at the text size chosen (a line is about 1.5 times its size), with a little to spare; the
    // line under the title is two where the room is narrow for its words.
    final scaler = MediaQuery.textScalerOf(context);
    final md = scaler.scale(t.fontSize('md')), sm = scaler.scale(t.fontSize('sm'));
    final titleH = md * 1.6, subH = sm * 1.6 * (math.min(room.width, 620) < 360 * sm / t.fontSize('sm') ? 2 : 1), inviteH = invite == null ? 0.0 : 40.0 + t.space(4);
    final step = t.space(4);
    final video = me.video && (me.stream != null || CallPeople.debugPicture != null);
    Widget picture(double h) => video
        ? SizedBox(width: math.min(room.width, h * tileAspect).floorToDouble(), height: h.floorToDouble(), child: _PersonTile(key: const ValueKey('call-tile-me'), call: call, person: me, whole: whole))
        // The rings reach 1.85 times the face's radius: the room round a face is theirs.
        : SizedBox(height: h, child: Center(child: _Face(call: call, person: me, size: (h / 1.85).clamp(24.0, 96.0))));
    final words = [title, SizedBox(height: t.space(1)), sub];
    final wordsH = titleH + t.space(1) + subH;
    List<Widget> body;
    final left = room.height - wordsH - inviteH - step;
    if (left >= 72) {
      body = [picture(math.min(left, video ? 360.0 : 178.0)), SizedBox(height: step), ...words, if (invite != null) ...[SizedBox(height: t.space(4)), invite]];
    } else if (room.height >= wordsH + inviteH) {
      body = [...words, if (invite != null) ...[SizedBox(height: t.space(4)), invite]];
    } else if (room.height >= wordsH) {
      body = words;
    } else if (room.height >= titleH) {
      body = [title];
    } else {
      body = const [];
    }
    return Center(
      key: const ValueKey('call-alone'),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: Column(mainAxisSize: MainAxisSize.min, children: body)),
    );
  }
}

/// "Invite to space", as the list's first row says it, as a button on its own.
class _InvitePill extends StatelessWidget {
  const _InvitePill({required this.onPressed});
  final VoidCallback onPressed;

  static const _words = 'Invite to space';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GlacierPressable(
      onPressed: onPressed,
      semanticLabel: _words,
      builder: (context, state) => Container(
        height: 40,
        padding: EdgeInsets.symmetric(horizontal: t.space(4)),
        decoration: BoxDecoration(color: t.color(state.hovered || state.pressed ? 'app-paper-3' : 'app-paper-2'), borderRadius: BorderRadius.circular(t.radius('full')), border: Border.all(color: t.color('app-rule'))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AppIcon(Lucide.link, size: 18, wash: false, color: t.color('app-accent')),
          SizedBox(width: t.space(2)),
          Flexible(child: ExcludeSemantics(child: Text(_words, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-accent'))))),
        ]),
      ),
    );
  }
}

/// [CallPeople] for the call there is ([SpaceCall.live]), built again as it changes: for a friend's call and a
/// group's (lib/ui/voice_screen.dart), which have no page of the space's kind round them to do that.
class LiveCallPeople extends StatelessWidget {
  const LiveCallPeople({super.key, required this.layout, this.whole = false, this.stage, this.onEveryone, this.padding});
  final CallLayout layout;
  final bool whole;
  final Widget? stage;
  final void Function(BuildContext context)? onEveryone;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final call = SpaceCall.live();
    if (call == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: call.changes,
      builder: (context, _) => CallPeople(call: SpaceCall.live() ?? call, layout: layout, whole: whole, stage: stage, onEveryone: onEveryone, padding: padding),
    );
  }
}
