/// Nameplates (Matt, 2026-12-02: "create 20 name tags we can use with some needing custom graphics where the left side is
/// a graphic and the background is a scalable shape that can fit multiple usernames", then, with three of a game's
/// signatures: "make nameplates like these examples"): a sculpted plate behind someone's name, with a medallion fused to
/// its left end and an effect round it.
///
/// Every part is drawn from code, so a plate fits any name at any size and nothing is a picture that could blur:
/// - the plate's body ([PlateBody]): a metal frame, a coloured panel inside it with a gloss and a bevel, and a pattern on
///   the panel ([PanelPattern]); its ends keep their look and its middle is as long as the name;
/// - the medallion ([PlateCap]) over its left end: a metal rim and a face, and on the face the plate's emblem, layers
///   of vector art on a 64 grid (name_tag_emblems.g.dart, made by tool/name_tags/generate.py from
///   tool/name_tags/emblems.py);
/// - the effect ([PlateFx]): wings behind the medallion, speed streaks, a trail of pixels off its end, lightning along
///   its edges, flames, and the rest;
/// - the name, heavy and leaning, in capitals, in the plate's own ink with a dark edge so it reads on the panel.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../art/svg_path.dart';

part 'name_tag_emblems.g.dart';

/// One layer of an emblem: a path on the 64 grid, filled (one colour, or [fill] to [fill2] from [begin] to [end] over
/// the path's bounds) and or stroked, at [opacity], moved by [matrix] (a, b, c, d, e, f) where given.
@immutable
class TagLayer {
  const TagLayer(this.d, {this.fill, this.fill2, this.begin = Alignment.topCenter, this.end = Alignment.bottomCenter, this.stroke, this.width = 0, this.round = false, this.opacity = 1, this.matrix});
  final String d;
  final Color? fill, fill2, stroke;
  final Alignment begin, end;
  final double width, opacity;
  final bool round;
  final List<double>? matrix;
}

/// The plate's body.
enum PlateBody {
  /// Its right end a point, as an arrow.
  chevron,

  /// Leaning: both ends cut on a slant.
  blade,

  /// Its right end round.
  capsule,

  /// Its corners cut off.
  notch,

  /// Its right end cut into a swallowtail.
  banner,

  /// Its right end cut back on a slant, the top longer.
  wedge,
}

/// The medallion over the plate's left end.
enum PlateCap {
  disc,
  hex,
  shield,
  diamond,
  badge,

  /// The slim ones, a narrow piece at the plate's left, holding a [PlateGlyph] or a small emblem: a fin leaning
  /// forward, an upright tab, a rank chip (its bars [NameplateStyle.pips]), a chip with its corners cut, a spike.
  fin,
  tab,
  pips,
  chip,
  spike,

  /// None: the plate alone, both its ends shaped.
  none;

  bool get slim => this == fin || this == tab || this == pips || this == chip || this == spike;
}

/// What a slim piece holds: the plate's emblem, small, or a mark drawn from code.
enum PlateGlyph { emblem, pips, star, chevron, plus, dot }

/// What lies on the plate's panel.
enum PanelPattern { none, streaks, stars, dots, hex, scan, grid, chevrons, carbon, circuit, candy }

/// The effect round the plate.
enum PlateFx { none, wings, streaks, pixels, arcs, flames, smoke, hearts, sparkles, stars, petals, orbit, glow, bubbles, eq, signal, glitch, snow, confetti, shine }

/// One nameplate: its body, medallion and effect, and their colours. What it is called is the catalog's
/// (CosmeticCatalog, lib/me/cosmetics.dart).
@immutable
class NameplateStyle {
  const NameplateStyle({
    required this.id,
    required this.body,
    required this.cap,
    required this.panel,
    required this.accent,
    this.fx = const [],
    this.pattern = PanelPattern.none,
    this.frame = _steel,
    this.rim = _silver,
    this.face = const [Color(0xFF1B2140), Color(0xFF0B0E1E)],
    this.ink = const Color(0xFFFFFFFF),
    this.inkEdge = const Color(0xCC12081F),
    this.accent2,
    this.mono = false,
    this.emblem,
    this.glyph = PlateGlyph.emblem,
    this.pips = 0,
  });

  /// Its id, which is also its emblem's (nameTagEmblems).
  final String id;
  final PlateBody body;
  final PlateCap cap;

  /// The panel's colours, left to right.
  final List<Color> panel;

  /// The frame's colours, top to bottom (a metal, lit from above).
  final List<Color> frame;

  /// The medallion's rim, light to dark, and its face, top to bottom.
  final List<Color> rim, face;

  /// The name's colour, and the edge round its letters (transparent for none).
  final Color ink, inkEdge;

  /// What the effect is drawn in, and a second colour for it.
  final Color accent;
  final Color? accent2;
  final List<PlateFx> fx;
  final PanelPattern pattern;

  /// The name in the app's monospaced face, upright (a terminal's).
  final bool mono;

  /// The emblem it wears, where it isn't its own id's (a slim piece's small one); a slim piece's mark otherwise
  /// ([glyph]), and for a rank chip how many bars ([pips]).
  final String? emblem;
  final PlateGlyph glyph;
  final int pips;

  /// The emblem's id in nameTagEmblems.
  String get art => emblem ?? id;
}

const _steel = [Color(0xFFE6EBF2), Color(0xFF8A93A6), Color(0xFF4A5266)];
const _silver = [Color(0xFFFFFFFF), Color(0xFFB8C2D6), Color(0xFF5E6880)];
const _gold = [Color(0xFFFFF3C4), Color(0xFFE8B84A), Color(0xFF8A5A12)];
const _dark = [Color(0xFF5A6070), Color(0xFF2A2E3A), Color(0xFF14161E)];
const _copper = [Color(0xFFFFE0C2), Color(0xFFC8783C), Color(0xFF6E3412)];

/// The twenty nameplates, in the order the picker and the shop show them.
const nameplateStyles = <NameplateStyle>[
  NameplateStyle(id: 'uplink', body: PlateBody.capsule, cap: PlateCap.disc, panel: [Color(0xFF3B47C9), Color(0xFF8B5CF6), Color(0xFFEC4899)], accent: Color(0xFF5FE3FF), accent2: Color(0xFFFF6AD5), fx: [PlateFx.wings, PlateFx.sparkles], pattern: PanelPattern.streaks),
  NameplateStyle(id: 'rocket', body: PlateBody.blade, cap: PlateCap.hex, panel: [Color(0xFF142060), Color(0xFF3A2A9C), Color(0xFF5B3DD6)], accent: Color(0xFFFFA23D), accent2: Color(0xFFFFE066), fx: [PlateFx.streaks], pattern: PanelPattern.stars),
  NameplateStyle(id: 'crown', body: PlateBody.banner, cap: PlateCap.shield, panel: [Color(0xFF4A0F66), Color(0xFF8E2BA8)], frame: _gold, rim: _gold, face: [Color(0xFF3A0B52), Color(0xFF1E0630)], ink: Color(0xFFFFE89A), accent: Color(0xFFFFE08A), fx: [PlateFx.sparkles], pattern: PanelPattern.dots),
  NameplateStyle(id: 'flame', body: PlateBody.chevron, cap: PlateCap.hex, panel: [Color(0xFFB3120A), Color(0xFFFF4A12), Color(0xFFFF9A1F)], frame: _dark, rim: _dark, accent: Color(0xFFFF7A1A), accent2: Color(0xFFFFE066), fx: [PlateFx.flames], pattern: PanelPattern.chevrons),
  NameplateStyle(id: 'ghost', body: PlateBody.capsule, cap: PlateCap.disc, panel: [Color(0xFF9AA6E8), Color(0xFFD6DCFF), Color(0xFFF2EFFF)], face: [Color(0xFF2A2F55), Color(0xFF14172E)], ink: Color(0xFF1E2246), inkEdge: Color(0x99FFFFFF), accent: Color(0xFFE6ECFF), fx: [PlateFx.smoke], pattern: PanelPattern.streaks),
  NameplateStyle(id: 'heart', body: PlateBody.capsule, cap: PlateCap.disc, panel: [Color(0xFFE0245E), Color(0xFFFF6B9D), Color(0xFFFFA3C4)], rim: [Color(0xFFFFFFFF), Color(0xFFFFC2D6), Color(0xFFB8486E)], face: [Color(0xFF5A0F2E), Color(0xFF2E0617)], accent: Color(0xFFFF8FB3), fx: [PlateFx.hearts], pattern: PanelPattern.dots),
  NameplateStyle(id: 'bolt', body: PlateBody.chevron, cap: PlateCap.hex, panel: [Color(0xFF8C0F2E), Color(0xFFE0245E), Color(0xFFFF4D6D)], accent: Color(0xFFFF6AD5), accent2: Color(0xFFFFFFFF), fx: [PlateFx.arcs], pattern: PanelPattern.chevrons),
  NameplateStyle(id: 'moon', body: PlateBody.notch, cap: PlateCap.disc, panel: [Color(0xFF0B1433), Color(0xFF1C2E66), Color(0xFF2E4A99)], rim: _gold, ink: Color(0xFFFFF1C4), accent: Color(0xFFFFF1C4), fx: [PlateFx.stars], pattern: PanelPattern.stars),
  NameplateStyle(id: 'sakura', body: PlateBody.banner, cap: PlateCap.disc, panel: [Color(0xFFE85A8E), Color(0xFFFF9CBF), Color(0xFFFFD6E5)], rim: [Color(0xFFFFFFFF), Color(0xFFFFD6E5), Color(0xFFB8486E)], face: [Color(0xFFFFF4F8), Color(0xFFFFD6E5)], accent: Color(0xFFFF8CB3), accent2: Color(0xFFFFE0EC), fx: [PlateFx.petals], pattern: PanelPattern.none),
  NameplateStyle(id: 'gem', body: PlateBody.notch, cap: PlateCap.diamond, panel: [Color(0xFF0E5C99), Color(0xFF1E9CE0), Color(0xFF6AE3FF)], face: [Color(0xFF0B2A4A), Color(0xFF061526)], accent: Color(0xFFE0F7FF), fx: [PlateFx.sparkles, PlateFx.glow], pattern: PanelPattern.hex),
  NameplateStyle(id: 'controller', body: PlateBody.blade, cap: PlateCap.badge, panel: [Color(0xFF2B1650), Color(0xFF5A2BA8), Color(0xFF8A4DFF)], ink: Color(0xFFFFE34D), accent: Color(0xFFFF9A1F), accent2: Color(0xFFFFE34D), fx: [PlateFx.pixels], pattern: PanelPattern.scan),
  NameplateStyle(id: 'planet', body: PlateBody.capsule, cap: PlateCap.disc, panel: [Color(0xFFFF7A3D), Color(0xFFC94BFF), Color(0xFF3A2A8C)], rim: _copper, accent: Color(0xFFFFE3B0), fx: [PlateFx.orbit, PlateFx.stars], pattern: PanelPattern.stars),
  NameplateStyle(id: 'ufo', body: PlateBody.capsule, cap: PlateCap.disc, panel: [Color(0xFF06200F), Color(0xFF0E4A22), Color(0xFF15702F)], frame: [Color(0xFFD6FFC9), Color(0xFF5CC93A), Color(0xFF1E5E12)], rim: [Color(0xFFD6FFC9), Color(0xFF5CC93A), Color(0xFF1E5E12)], ink: Color(0xFFC9FFB0), accent: Color(0xFF7DFF5A), fx: [PlateFx.glow, PlateFx.bubbles], pattern: PanelPattern.grid),
  NameplateStyle(id: 'mushroom', body: PlateBody.notch, cap: PlateCap.shield, panel: [Color(0xFF1E4A22), Color(0xFF3A7A33), Color(0xFF6BA34A)], frame: _copper, rim: _copper, face: [Color(0xFFFFF3DE), Color(0xFFE8D2AE)], ink: Color(0xFFFFF4D6), accent: Color(0xFFFFF4D6), fx: [PlateFx.bubbles], pattern: PanelPattern.dots),
  NameplateStyle(id: 'wave', body: PlateBody.wedge, cap: PlateCap.disc, panel: [Color(0xFF0B3FA8), Color(0xFF1E7CFF), Color(0xFF2EE0F0)], face: [Color(0xFFE6F9FF), Color(0xFFB8ECFF)], accent: Color(0xFFB8F4FF), fx: [PlateFx.bubbles, PlateFx.streaks], pattern: PanelPattern.streaks),
  NameplateStyle(id: 'skull', body: PlateBody.chevron, cap: PlateCap.shield, panel: [Color(0xFF0A0A0E), Color(0xFF1E1E26), Color(0xFF2E2E3A)], frame: _dark, rim: _dark, face: [Color(0xFF26262E), Color(0xFF0A0A0E)], ink: Color(0xFFF2EEE6), inkEdge: Color(0xFF000000), accent: Color(0xFF7DFF5A), accent2: Color(0xFFD6FFC9), fx: [PlateFx.flames], pattern: PanelPattern.dots),
  NameplateStyle(id: 'note', body: PlateBody.blade, cap: PlateCap.disc, panel: [Color(0xFF2A0B5E), Color(0xFF8A1C9E), Color(0xFFE0247A)], accent: Color(0xFF2FE3FF), accent2: Color(0xFFFF4FD8), fx: [PlateFx.eq, PlateFx.glow], pattern: PanelPattern.grid),
  NameplateStyle(id: 'coffee', body: PlateBody.capsule, cap: PlateCap.disc, panel: [Color(0xFF4A2A12), Color(0xFF8C5A2E), Color(0xFFC89060)], frame: _copper, rim: [Color(0xFFFFFFFF), Color(0xFFF3E6CF), Color(0xFF9C8462)], face: [Color(0xFF6B3E1F), Color(0xFF3A1E0C)], ink: Color(0xFFFFF0D9), accent: Color(0xFFFFFFFF), fx: [PlateFx.smoke], pattern: PanelPattern.none),
  NameplateStyle(id: 'satellite', body: PlateBody.notch, cap: PlateCap.hex, panel: [Color(0xFF1B2A44), Color(0xFF34507E), Color(0xFF5276B0)], face: [Color(0xFF0E1626), Color(0xFF060A12)], accent: Color(0xFFFF4D6D), accent2: Color(0xFF9EC2FF), fx: [PlateFx.signal], pattern: PanelPattern.scan),
  NameplateStyle(id: 'terminal', body: PlateBody.notch, cap: PlateCap.badge, panel: [Color(0xFF030806), Color(0xFF0A1A10), Color(0xFF0F2A18)], frame: _dark, rim: _dark, face: [Color(0xFF1A2026), Color(0xFF0A0E12)], ink: Color(0xFF39FF88), inkEdge: Color(0xFF000000), accent: Color(0xFF39FF88), accent2: Color(0xFFFF3DCB), fx: [PlateFx.glitch], pattern: PanelPattern.scan, mono: true),
  // The slim ones (Matt, 2026-12-02: "make some that have slimmer emblems on the left"): a narrow piece holding a mark
  // or a small emblem.
  NameplateStyle(id: 'rank-bronze', body: PlateBody.chevron, cap: PlateCap.pips, glyph: PlateGlyph.pips, pips: 1, panel: [Color(0xFF5A2E12), Color(0xFF9C5A2A), Color(0xFFC8783C)], frame: _copper, rim: _copper, face: [Color(0xFF3A1E0C), Color(0xFF1E0E04)], accent: Color(0xFFFFC28A)),
  NameplateStyle(id: 'rank-silver', body: PlateBody.chevron, cap: PlateCap.pips, glyph: PlateGlyph.pips, pips: 2, panel: [Color(0xFF4A5266), Color(0xFF8A93A6), Color(0xFFC9D2E3)], face: [Color(0xFF2A2E3A), Color(0xFF14161E)], ink: Color(0xFFFFFFFF), accent: Color(0xFFFFFFFF)),
  NameplateStyle(id: 'rank-gold', body: PlateBody.chevron, cap: PlateCap.pips, glyph: PlateGlyph.pips, pips: 3, panel: [Color(0xFF8A5A12), Color(0xFFD9952A), Color(0xFFFFD36B)], frame: _gold, rim: _gold, face: [Color(0xFF4A2E06), Color(0xFF241602)], accent: Color(0xFFFFF3C4), fx: [PlateFx.sparkles]),
  NameplateStyle(id: 'rank-diamond', body: PlateBody.chevron, cap: PlateCap.pips, glyph: PlateGlyph.pips, pips: 3, panel: [Color(0xFF0E4A8C), Color(0xFF2EA8F0), Color(0xFF9AEBFF)], face: [Color(0xFF0B2A4A), Color(0xFF061526)], accent: Color(0xFFCFF6FF), fx: [PlateFx.glow, PlateFx.sparkles], pattern: PanelPattern.hex),
  NameplateStyle(id: 'rank-master', body: PlateBody.chevron, cap: PlateCap.pips, glyph: PlateGlyph.pips, pips: 3, panel: [Color(0xFF1A0B33), Color(0xFF4A1E8C), Color(0xFF8A3DFF)], frame: _dark, rim: _gold, face: [Color(0xFF14082A), Color(0xFF07030F)], ink: Color(0xFFF3E6FF), accent: Color(0xFFD9B3FF), accent2: Color(0xFFFFFFFF), fx: [PlateFx.arcs], pattern: PanelPattern.chevrons),
  NameplateStyle(id: 'neon-fin', body: PlateBody.blade, cap: PlateCap.fin, glyph: PlateGlyph.star, panel: [Color(0xFF1A0633), Color(0xFF6A0F8C), Color(0xFFFF2EA6)], frame: _dark, rim: [Color(0xFFFFB3E6), Color(0xFFFF2EA6), Color(0xFF6A0F8C)], face: [Color(0xFF14052A), Color(0xFF07020F)], accent: Color(0xFF2FF3FF), fx: [PlateFx.glow], pattern: PanelPattern.grid),
  NameplateStyle(id: 'racer', body: PlateBody.blade, cap: PlateCap.spike, glyph: PlateGlyph.chevron, panel: [Color(0xFF9C0A14), Color(0xFFE0242E), Color(0xFFFF5A3D)], face: [Color(0xFF1A1A1E), Color(0xFF0A0A0E)], accent: Color(0xFFFFFFFF), accent2: Color(0xFFFFD23F), fx: [PlateFx.streaks], pattern: PanelPattern.streaks),
  NameplateStyle(id: 'tidepool', emblem: 'wave', body: PlateBody.capsule, cap: PlateCap.tab, panel: [Color(0xFF0B5C6E), Color(0xFF13A3A8), Color(0xFF5FE3D6)], face: [Color(0xFFE6FBFF), Color(0xFFB8ECF0)], accent: Color(0xFFCFFFF8), fx: [PlateFx.bubbles], pattern: PanelPattern.streaks),
  NameplateStyle(id: 'campfire', emblem: 'flame', body: PlateBody.notch, cap: PlateCap.tab, panel: [Color(0xFF2A0E04), Color(0xFF7A2A08), Color(0xFFD9541A)], frame: _dark, rim: _copper, face: [Color(0xFF1E0A02), Color(0xFF0E0400)], ink: Color(0xFFFFE6C2), accent: Color(0xFFFF7A1A), accent2: Color(0xFFFFE066), fx: [PlateFx.flames]),
  NameplateStyle(id: 'medic', body: PlateBody.notch, cap: PlateCap.chip, glyph: PlateGlyph.plus, panel: [Color(0xFFD9DEE6), Color(0xFFFFFFFF), Color(0xFFE6EBF2)], rim: [Color(0xFFFFFFFF), Color(0xFFFF8A8A), Color(0xFFB81E2E)], face: [Color(0xFFFFFFFF), Color(0xFFE6EBF2)], ink: Color(0xFFB81E2E), inkEdge: Color(0xCCFFFFFF), accent: Color(0xFFE0242E), pattern: PanelPattern.dots),
  NameplateStyle(id: 'sweetheart', emblem: 'heart', body: PlateBody.capsule, cap: PlateCap.chip, panel: [Color(0xFFB8126A), Color(0xFFFF4D9A), Color(0xFFFF9CC8)], rim: [Color(0xFFFFFFFF), Color(0xFFFFC2D6), Color(0xFFB8486E)], face: [Color(0xFFFFF0F6), Color(0xFFFFD6E5)], accent: Color(0xFFFFB3D1), fx: [PlateFx.hearts]),
  NameplateStyle(id: 'voltage', emblem: 'bolt', body: PlateBody.chevron, cap: PlateCap.fin, panel: [Color(0xFF14141A), Color(0xFF2E2E3A)], frame: [Color(0xFFFFF27A), Color(0xFFFFC400), Color(0xFF8A6200)], rim: [Color(0xFFFFF27A), Color(0xFFFFC400), Color(0xFF8A6200)], face: [Color(0xFF1C1C22), Color(0xFF0A0A0E)], ink: Color(0xFFFFE34D), inkEdge: Color(0xFF000000), accent: Color(0xFFFFE34D), accent2: Color(0xFFFFFFFF), fx: [PlateFx.arcs], pattern: PanelPattern.chevrons),
  NameplateStyle(id: 'reaper', emblem: 'skull', body: PlateBody.blade, cap: PlateCap.spike, panel: [Color(0xFF0A0A0E), Color(0xFF3A0A12), Color(0xFF8C0F1E)], frame: _dark, rim: _dark, face: [Color(0xFF26262E), Color(0xFF0A0A0E)], ink: Color(0xFFF2EEE6), inkEdge: Color(0xFF000000), accent: Color(0xFFFF2E4D), accent2: Color(0xFFFF9A6B), fx: [PlateFx.flames]),
  NameplateStyle(id: 'moonlit', emblem: 'moon', body: PlateBody.capsule, cap: PlateCap.tab, panel: [Color(0xFF2A3A66), Color(0xFF6A7FB8), Color(0xFFB8C6EC)], face: [Color(0xFF0E1A3A), Color(0xFF060D1E)], accent: Color(0xFFFFF6D6), fx: [PlateFx.stars], pattern: PanelPattern.stars),
  NameplateStyle(id: 'superstar', body: PlateBody.banner, cap: PlateCap.chip, glyph: PlateGlyph.star, panel: [Color(0xFF8A5A12), Color(0xFFE8B84A), Color(0xFFFFE89A)], frame: _gold, rim: _gold, face: [Color(0xFF4A0F66), Color(0xFF240633)], ink: Color(0xFFFFFFFF), inkEdge: Color(0xCC4A2E06), accent: Color(0xFFFFE34D), fx: [PlateFx.sparkles]),
  NameplateStyle(id: 'evergreen', body: PlateBody.wedge, cap: PlateCap.fin, glyph: PlateGlyph.dot, panel: [Color(0xFF0E3A1E), Color(0xFF1E6B33), Color(0xFF4CA35A)], frame: _copper, rim: _copper, face: [Color(0xFF0A1E10), Color(0xFF040E06)], ink: Color(0xFFE6FFE0), accent: Color(0xFF9DFF7A), accent2: Color(0xFFCFFFB0), fx: [PlateFx.petals], pattern: PanelPattern.dots),
  NameplateStyle(id: 'carbon', body: PlateBody.notch, cap: PlateCap.pips, glyph: PlateGlyph.pips, pips: 2, panel: [Color(0xFF14161C), Color(0xFF262A33), Color(0xFF14161C)], frame: _dark, rim: _steel, face: [Color(0xFF0A0B0F), Color(0xFF000000)], accent: Color(0xFFFF3D3D), pattern: PanelPattern.carbon),
  NameplateStyle(id: 'encore', emblem: 'note', body: PlateBody.blade, cap: PlateCap.tab, panel: [Color(0xFF3A0B5E), Color(0xFFB0156E), Color(0xFFFF5A8C)], face: [Color(0xFF14052A), Color(0xFF07020F)], accent: Color(0xFF2FE3FF), accent2: Color(0xFFFFE066), fx: [PlateFx.eq]),
  NameplateStyle(id: 'afterburner', emblem: 'rocket', body: PlateBody.chevron, cap: PlateCap.spike, panel: [Color(0xFF0B1030), Color(0xFF1E2E73), Color(0xFF3D5BD6)], face: [Color(0xFF0B1030), Color(0xFF05081A)], accent: Color(0xFFFF7A1A), accent2: Color(0xFFFFE066), fx: [PlateFx.streaks], pattern: PanelPattern.stars),
  NameplateStyle(id: 'mainframe', emblem: 'terminal', body: PlateBody.notch, cap: PlateCap.chip, panel: [Color(0xFF031A12), Color(0xFF07332A), Color(0xFF0E4A3A)], frame: _dark, rim: _dark, face: [Color(0xFF0A0E12), Color(0xFF000000)], ink: Color(0xFF7DFFD6), inkEdge: Color(0xFF000000), accent: Color(0xFF39FFD6), accent2: Color(0xFFFF3DCB), fx: [PlateFx.glitch], pattern: PanelPattern.circuit, mono: true),
  // The bare ones (Matt, 2026-12-02: "some that are just shapes without emblems"): the plate alone, both ends shaped.
  NameplateStyle(id: 'ink', body: PlateBody.capsule, cap: PlateCap.none, panel: [Color(0xFF0A0A0E), Color(0xFF2A2A33)], frame: _dark, accent: Color(0xFFFFFFFF), fx: [PlateFx.shine]),
  NameplateStyle(id: 'snowdrift', body: PlateBody.capsule, cap: PlateCap.none, panel: [Color(0xFFCFE6FF), Color(0xFFF4FAFF), Color(0xFFCFE6FF)], ink: Color(0xFF1E3A66), inkEdge: Color(0x99FFFFFF), accent: Color(0xFFFFFFFF), fx: [PlateFx.snow]),
  NameplateStyle(id: 'sunset-strip', body: PlateBody.blade, cap: PlateCap.none, panel: [Color(0xFFFF8A3D), Color(0xFFFF3D7A), Color(0xFF7A2AD6)], accent: Color(0xFFFF7A9C), fx: [PlateFx.glow], pattern: PanelPattern.streaks),
  NameplateStyle(id: 'vaporwave', body: PlateBody.notch, cap: PlateCap.none, panel: [Color(0xFFFF6AD5), Color(0xFFC774E8), Color(0xFF94D0FF)], frame: [Color(0xFFFFFFFF), Color(0xFFFFB3E6), Color(0xFF8A4DFF)], accent: Color(0xFFFFFFFF), fx: [PlateFx.sparkles], pattern: PanelPattern.grid),
  NameplateStyle(id: 'laurel', body: PlateBody.banner, cap: PlateCap.none, panel: [Color(0xFF0B3A22), Color(0xFF16663A)], frame: _gold, ink: Color(0xFFFFE89A), accent: Color(0xFFFFE08A), fx: [PlateFx.sparkles], pattern: PanelPattern.dots),
  NameplateStyle(id: 'arcade', body: PlateBody.notch, cap: PlateCap.none, panel: [Color(0xFF0E0B33), Color(0xFF2B1B8C)], frame: _dark, ink: Color(0xFFFFE34D), accent: Color(0xFFFF4FD8), accent2: Color(0xFF2FE3FF), fx: [PlateFx.pixels], pattern: PanelPattern.scan, mono: true),
  NameplateStyle(id: 'party-time', body: PlateBody.capsule, cap: PlateCap.none, panel: [Color(0xFF5A2BA8), Color(0xFF8A4DFF), Color(0xFFB45CFF)], accent: Color(0xFFFFFFFF), fx: [PlateFx.confetti]),
  NameplateStyle(id: 'thunderhead', body: PlateBody.chevron, cap: PlateCap.none, panel: [Color(0xFF2A3040), Color(0xFF4A5470), Color(0xFF6B7890)], accent: Color(0xFF7FB8FF), accent2: Color(0xFFFFFFFF), fx: [PlateFx.arcs]),
  NameplateStyle(id: 'magma', body: PlateBody.wedge, cap: PlateCap.none, panel: [Color(0xFF14060A), Color(0xFF5A0E0A), Color(0xFFD93A12)], frame: _dark, ink: Color(0xFFFFE6C2), accent: Color(0xFFFF5A1A), accent2: Color(0xFFFFD23F), fx: [PlateFx.flames], pattern: PanelPattern.chevrons),
  NameplateStyle(id: 'permafrost', body: PlateBody.chevron, cap: PlateCap.none, panel: [Color(0xFF7FC8FF), Color(0xFFCFEFFF), Color(0xFF7FC8FF)], frame: _silver, ink: Color(0xFF0E2E5A), inkEdge: Color(0x99FFFFFF), accent: Color(0xFFFFFFFF), fx: [PlateFx.sparkles], pattern: PanelPattern.hex),
  NameplateStyle(id: 'canopy', body: PlateBody.capsule, cap: PlateCap.none, panel: [Color(0xFF0E3A1E), Color(0xFF2E7A33), Color(0xFF7AB83A)], frame: _copper, ink: Color(0xFFF0FFE0), accent: Color(0xFF9DFF7A), accent2: Color(0xFF3A7A1E), fx: [PlateFx.petals]),
  NameplateStyle(id: 'chrome', body: PlateBody.notch, cap: PlateCap.none, panel: [Color(0xFF8A93A6), Color(0xFFF2F5FA), Color(0xFF8A93A6), Color(0xFFD5DBE5)], frame: _silver, ink: Color(0xFF14161E), inkEdge: Color(0x99FFFFFF), accent: Color(0xFFFFFFFF), fx: [PlateFx.shine]),
  NameplateStyle(id: 'bullion', body: PlateBody.notch, cap: PlateCap.none, panel: [Color(0xFF8A5A12), Color(0xFFFFE08A), Color(0xFFB8781A), Color(0xFFFFD36B)], frame: _gold, ink: Color(0xFF3A2204), inkEdge: Color(0x99FFF3C4), accent: Color(0xFFFFF3C4), fx: [PlateFx.shine, PlateFx.sparkles]),
  NameplateStyle(id: 'starfield', body: PlateBody.capsule, cap: PlateCap.none, panel: [Color(0xFF07041A), Color(0xFF1E0E4A), Color(0xFF3A1E7A)], accent: Color(0xFFFFFFFF), fx: [PlateFx.stars], pattern: PanelPattern.stars),
  NameplateStyle(id: 'candy-stripe', body: PlateBody.capsule, cap: PlateCap.none, panel: [Color(0xFFFF3D7A), Color(0xFFFF7AA8)], frame: [Color(0xFFFFFFFF), Color(0xFFFFD6E5), Color(0xFFB8486E)], accent: Color(0xFFFFFFFF), pattern: PanelPattern.candy),
  NameplateStyle(id: 'stealth', body: PlateBody.blade, cap: PlateCap.none, panel: [Color(0xFF0A0B0F), Color(0xFF1E2028), Color(0xFF0A0B0F)], frame: _dark, ink: Color(0xFFC9D2E3), inkEdge: Color(0xFF000000), accent: Color(0xFF5A6070), pattern: PanelPattern.carbon),
  NameplateStyle(id: 'northern-lights', body: PlateBody.capsule, cap: PlateCap.none, panel: [Color(0xFF062A22), Color(0xFF0E6B5A), Color(0xFF5A2E99)], accent: Color(0xFF3DFFB0), accent2: Color(0xFFB45CFF), fx: [PlateFx.glow, PlateFx.stars], pattern: PanelPattern.streaks),
  NameplateStyle(id: 'blood-moon', body: PlateBody.chevron, cap: PlateCap.none, panel: [Color(0xFF1A0306), Color(0xFF5A0A12), Color(0xFFA81E2E)], frame: _dark, ink: Color(0xFFFFD6D6), accent: Color(0xFFFF2E4D), fx: [PlateFx.glow, PlateFx.stars]),
  NameplateStyle(id: 'hanami', body: PlateBody.banner, cap: PlateCap.none, panel: [Color(0xFFFFD6E5), Color(0xFFFFEEF4), Color(0xFFFFD6E5)], frame: [Color(0xFFFFFFFF), Color(0xFFFFB3CC), Color(0xFFB8486E)], ink: Color(0xFF9C2457), inkEdge: Color(0x99FFFFFF), accent: Color(0xFFFF8CB3), accent2: Color(0xFFFFFFFF), fx: [PlateFx.petals]),
  NameplateStyle(id: 'overclock', body: PlateBody.notch, cap: PlateCap.none, panel: [Color(0xFF031A1E), Color(0xFF07333A), Color(0xFF0E4A55)], frame: _dark, ink: Color(0xFF7DF7FF), inkEdge: Color(0xFF000000), accent: Color(0xFF2FE3FF), accent2: Color(0xFFFF3DCB), fx: [PlateFx.glitch], pattern: PanelPattern.circuit),
];

/// The nameplate [id]; null for none this build has.
NameplateStyle? nameplateStyle(String id) {
  for (final s in nameplateStyles) {
    if (s.id == id) return s;
  }
  return null;
}

/// The room a plate leaves round itself for its effect, in plate heights: at its left (wings), its right (trails) and
/// above and below it (arcs, orbits, flames).
({double left, double right, double above}) _room(NameplateStyle s) {
  var left = 0.12, right = 0.2, above = 0.3;
  for (final f in s.fx) {
    switch (f) {
      case PlateFx.wings:
        left = math.max(left, 0.95);
      case PlateFx.streaks || PlateFx.pixels || PlateFx.flames || PlateFx.eq || PlateFx.signal || PlateFx.smoke:
        right = math.max(right, 1.25);
      case PlateFx.arcs:
        above = math.max(above, 0.42);
      case PlateFx.orbit:
        left = math.max(left, 0.4);
      default:
        break;
    }
  }
  return (left: left, right: right, above: above);
}

/// [name] on the nameplate [id]: the medallion at its left, the plate as long as the name, the effect round it. Where
/// [id] is no plate this build has, the name alone, in [style].
class NameTag extends StatelessWidget {
  const NameTag(this.name, {super.key, required this.id, required this.style});
  final String name;
  final String id;

  /// The name's own style; its size sets the plate's (its colour is the plate's ink).
  final TextStyle style;

  /// How tall the plate's body is for a name of [fontSize].
  static double plateFor(double fontSize) => fontSize * 2.15;

  @override
  Widget build(BuildContext context) {
    final s = nameplateStyle(id);
    if (s == null) return Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    final size = style.fontSize ?? 14;
    final h = plateFor(size);
    final room = _room(s);
    // The medallion's width: full, slim, or none at all (the plate's own left end then).
    final cap = s.cap == PlateCap.none ? 0.0 : (s.cap.slim ? h * 0.72 : h * 1.56);
    final capCentre = room.left * h + cap / 2;
    final ends = switch (s.body) {
      PlateBody.chevron || PlateBody.banner => h * 0.75,
      PlateBody.blade || PlateBody.wedge => h * 0.62,
      PlateBody.capsule => h * 0.55,
      PlateBody.notch => h * 0.4,
    };
    final start = s.cap == PlateCap.none ? room.left * h + ends : capCentre + cap / 2 + h * (s.cap.slim ? 0.2 : 0.14);
    final words = s.mono ? name : name.toUpperCase();
    final ink = style.copyWith(
      color: s.ink,
      fontSize: size * 1.16,
      fontWeight: FontWeight.w800,
      fontStyle: s.mono ? FontStyle.normal : FontStyle.italic,
      fontFamily: s.mono ? 'JetBrains Mono Variable' : style.fontFamily,
      letterSpacing: s.mono ? 0 : size * 0.02,
      height: 1.0,
      shadows: [Shadow(color: const Color(0x99000000), blurRadius: size * 0.2, offset: Offset(0, size * 0.08))],
    );
    final edge = ink.copyWith(
      color: null,
      shadows: const [],
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.16
        ..strokeJoin = StrokeJoin.round
        ..color = s.inkEdge,
    );
    final text = Stack(children: [
      if (s.inkEdge.a > 0) Text(words, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: edge),
      Text(words, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: ink),
    ]);
    return Semantics(
      label: name,
      excludeSemantics: true,
      child: SizedBox(
        height: h * (1 + room.above * 2),
        child: CustomPaint(
          painter: NameplatePainter(s, plate: h, capCentre: capCentre, capWidth: cap, right: room.right * h),
          child: Padding(
            padding: EdgeInsetsDirectional.only(start: start, end: ends + room.right * h),
            child: Center(widthFactor: 1, child: text),
          ),
        ),
      ),
    );
  }
}

/// Paints a nameplate across its box: the effect behind, the body, the medallion over its left end, the effect over.
class NameplatePainter extends CustomPainter {
  NameplatePainter(this.s, {required this.plate, required this.capCentre, this.capWidth = 0, required this.right});
  final NameplateStyle s;

  /// The body's height, where the medallion's middle is (from the box's left), and the room at the right for a trail.
  final double plate, capCentre, right;

  /// How wide the medallion is: 0 for none.
  final double capWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final h = plate, cy = size.height / 2;
    final bare = s.cap == PlateCap.none;
    final body = Rect.fromLTRB(capCentre, cy - h / 2, size.width - right, cy + h / 2);
    final cap = bare
        ? Rect.fromCenter(center: Offset(body.left, cy), width: 0, height: 0)
        : s.cap.slim
            ? Rect.fromCenter(center: Offset(capCentre, cy), width: capWidth, height: h * 1.24)
            : Rect.fromCircle(center: Offset(capCentre, cy), radius: h * 0.78);
    final outline = bodyOutline(s.body, body, closed: bare);
    final rnd = math.Random(s.id.hashCode);
    // Behind everything: the effects that come from behind the plate.
    for (final f in s.fx) {
      _behind(canvas, f, body, cap, outline, rnd);
    }
    // The drop shadow, the frame, the panel.
    canvas.drawPath(outline.shift(Offset(0, h * 0.07)), Paint()
      ..color = const Color(0x66000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.08));
    // A dark line round the whole plate, then the frame inside it.
    canvas.drawPath(outline, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, h * 0.09)
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xE60A0812));
    canvas.drawPath(outline, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: s.frame).createShader(body));
    final innerRect = body.deflate(h * 0.11);
    final inner = bodyOutline(s.body, innerRect, closed: bare);
    canvas.drawPath(inner, Paint()..shader = LinearGradient(colors: s.panel).createShader(innerRect));
    canvas.save();
    canvas.clipPath(inner);
    _pattern(canvas, innerRect, rnd);
    // A gloss over the top of the panel, and a shade along its foot.
    canvas.drawRect(Rect.fromLTRB(innerRect.left, innerRect.top, innerRect.right, innerRect.center.dy), Paint()
      ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x40FFFFFF), Color(0x08FFFFFF)])
          .createShader(Rect.fromLTRB(innerRect.left, innerRect.top, innerRect.right, innerRect.center.dy)));
    canvas.drawRect(Rect.fromLTRB(innerRect.left, innerRect.bottom - h * 0.16, innerRect.right, innerRect.bottom), Paint()..color = const Color(0x33000000));
    canvas.restore();
    // The bevel: a light line inside the top of the frame, a dark line round the panel.
    canvas.drawPath(inner, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, h * 0.03)
      ..color = const Color(0x80000000));
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(body.left, body.top, body.right, body.top + h * 0.1));
    canvas.drawPath(outline, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, h * 0.04)
      ..color = const Color(0xB3FFFFFF));
    canvas.restore();
    // The medallion.
    if (!bare) _cap(canvas, cap);
    // Over everything: the effects that come in front.
    for (final f in s.fx) {
      _front(canvas, f, body, cap, rnd);
    }
  }

  Paint _glow(Color c, double blur) => Paint()
    ..color = c
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);

  void _behind(Canvas canvas, PlateFx f, Rect b, Rect cap, Path outline, math.Random rnd) {
    final h = b.height, a = s.accent, a2 = s.accent2 ?? Color.lerp(s.accent, const Color(0xFFFFFFFF), 0.6)!;
    switch (f) {
      case PlateFx.glow:
        canvas.drawPath(outline, _glow(a.withValues(alpha: 0.75), h * 0.28));
      case PlateFx.wings:
        // Three feathers fanned out behind the medallion, longest in the middle, each a gradient fading outward.
        final root = cap.center;
        for (final (angle, length, width) in [(-0.55, 1.05, 0.34), (0.0, 1.3, 0.4), (0.55, 1.05, 0.34)]) {
          canvas.save();
          canvas.translate(root.dx, root.dy);
          canvas.rotate(math.pi + angle * 0.8);
          final l = h * length, w = h * width;
          final feather = Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(l * 0.45, -w, l, 0)
            ..quadraticBezierTo(l * 0.45, w * 0.55, 0, 0)
            ..close();
          canvas.drawPath(feather, _glow(a.withValues(alpha: 0.6), h * 0.12));
          canvas.drawPath(feather, Paint()..shader = LinearGradient(colors: [a2.withValues(alpha: 0.95), a.withValues(alpha: 0.85), a.withValues(alpha: 0.0)], stops: const [0.2, 0.55, 1]).createShader(Rect.fromLTWH(0, -w, l, w * 2)));
          canvas.drawLine(Offset(h * 0.2, 0), Offset(l * 0.85, -w * 0.12), Paint()
            ..color = const Color(0x99FFFFFF)
            ..strokeWidth = math.max(0.8, h * 0.025));
          canvas.restore();
        }
        // Motes drifting off the wings' tips.
        for (var i = 0; i < 7; i++) {
          final p = Offset(cap.left - h * (0.2 + rnd.nextDouble() * 0.7), cap.center.dy + (rnd.nextDouble() - 0.5) * h * 1.2);
          canvas.drawCircle(p, h * (0.02 + rnd.nextDouble() * 0.035), Paint()..color = a2.withValues(alpha: 0.5 + rnd.nextDouble() * 0.5));
        }
      case PlateFx.streaks:
        // Speed streaks streaming off the back of the plate, glowing, tapering to nothing.
        for (final (dy, length, thick) in [(-0.3, 1.15, 0.12), (0.0, 1.45, 0.16), (0.28, 1.05, 0.1)]) {
          final y = b.center.dy + dy * h, x0 = b.right - h * 0.6, x1 = b.right + h * length;
          final streak = Path()
            ..moveTo(x0, y - thick * h / 2)
            ..lineTo(x1, y)
            ..lineTo(x0, y + thick * h / 2)
            ..close();
          canvas.drawPath(streak, _glow(a.withValues(alpha: 0.7), h * 0.1));
          canvas.drawPath(streak, Paint()..shader = LinearGradient(colors: [a2, a, a.withValues(alpha: 0)]).createShader(Rect.fromLTRB(x0, y - h, x1, y + h)));
        }
      case PlateFx.flames:
        // Tongues of fire licking back off the plate's end.
        for (var i = 0; i < 5; i++) {
          final y = b.top + h * (0.15 + i * 0.175), length = h * (0.7 + rnd.nextDouble() * 0.7);
          final x0 = b.right - h * 0.55;
          final tongue = Path()
            ..moveTo(x0, y - h * 0.11)
            ..quadraticBezierTo(x0 + length * 0.6, y - h * (0.2 + rnd.nextDouble() * 0.15), x0 + length, y - h * 0.08)
            ..quadraticBezierTo(x0 + length * 0.5, y + h * 0.02, x0, y + h * 0.11)
            ..close();
          canvas.drawPath(tongue, _glow(a.withValues(alpha: 0.6), h * 0.12));
          canvas.drawPath(tongue, Paint()..shader = LinearGradient(colors: [a2, a, a.withValues(alpha: 0)], stops: const [0, 0.45, 1]).createShader(Rect.fromLTRB(x0, y - h * 0.3, x0 + length, y + h * 0.3)));
        }
      case PlateFx.smoke:
        // Soft puffs drifting up and back off the plate's end.
        for (var i = 0; i < 7; i++) {
          final t = i / 6;
          final c = Offset(b.right - h * 0.3 + t * h * 1.2, b.center.dy - t * h * 0.35 + (rnd.nextDouble() - 0.5) * h * 0.3);
          canvas.drawCircle(c, h * (0.2 + t * 0.22), _glow(a.withValues(alpha: 0.75 * (1 - t * 0.6)), h * (0.08 + t * 0.12)));
        }
      case PlateFx.orbit:
        canvas.drawOval(Rect.fromCenter(center: cap.center, width: cap.width * 1.45, height: cap.height * 0.5), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.06
          ..color = a.withValues(alpha: 0.85));
      case PlateFx.eq:
        // An equaliser off the plate's end, its bars rising and falling away.
        final bars = 7, w = h * 0.12;
        for (var i = 0; i < bars; i++) {
          final x = b.right - h * 0.2 + i * w * 1.55;
          final tall = h * (0.25 + rnd.nextDouble() * 0.75) * (1 - i / bars * 0.55);
          final bar = Rect.fromLTRB(x, b.center.dy - tall / 2, x + w, b.center.dy + tall / 2);
          canvas.drawRRect(RRect.fromRectAndRadius(bar, Radius.circular(w / 2)), _glow((i.isEven ? a : a2).withValues(alpha: 0.7), h * 0.08));
          canvas.drawRRect(RRect.fromRectAndRadius(bar, Radius.circular(w / 2)), Paint()..color = i.isEven ? a : a2);
        }
      case PlateFx.signal:
        // Radio waves going out from the plate's end.
        for (var i = 0; i < 3; i++) {
          final r = h * (0.45 + i * 0.32);
          canvas.drawArc(Rect.fromCircle(center: Offset(b.right - h * 0.3, b.center.dy), radius: r), -0.7, 1.4, false, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = h * 0.08
            ..strokeCap = StrokeCap.round
            ..color = (i.isEven ? a : (s.accent2 ?? a)).withValues(alpha: 1 - i * 0.22));
        }
      default:
        break;
    }
  }

  void _front(Canvas canvas, PlateFx f, Rect b, Rect cap, math.Random rnd) {
    final h = b.height, a = s.accent, a2 = s.accent2 ?? const Color(0xFFFFFFFF);
    switch (f) {
      case PlateFx.pixels:
        // Squares breaking away from the plate's end, smaller and fainter as they go; some only outlines.
        for (var col = 0; col < 6; col++) {
          for (var row = 0; row < 4; row++) {
            if (rnd.nextDouble() < 0.12 + col * 0.11) continue;
            final k = h * (0.22 - col * 0.02);
            final x = b.right - h * 0.12 + col * h * 0.26, y = b.top + h * 0.0 + row * h * 0.26;
            final square = Rect.fromLTWH(x, y, k, k);
            final colour = (rnd.nextBool() ? a : a2).withValues(alpha: 1 - col * 0.12);
            if (rnd.nextDouble() < 0.3) {
              canvas.drawRect(square.deflate(k * 0.12), Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = k * 0.18
                ..color = colour);
            } else {
              canvas.drawRect(square, Paint()..color = colour);
            }
          }
        }
      case PlateFx.arcs:
        // Lightning crawling along the plate's top and foot, a hot white core in a coloured glow.
        for (final edge in [b.top, b.bottom]) {
          final path = Path()..moveTo(cap.center.dx + h * 0.3, edge);
          var x = cap.center.dx + h * 0.3;
          while (x < b.right) {
            x += h * (0.12 + rnd.nextDouble() * 0.22);
            // Out from the edge more than in over the name.
            final out = edge == b.top ? -1 : 1;
            path.lineTo(math.min(x, b.right), edge + out * (rnd.nextDouble() * 0.3 - 0.08) * h);
          }
          canvas.drawPath(path, _glow(a.withValues(alpha: 0.9), h * 0.1)
            ..style = PaintingStyle.stroke
            ..strokeWidth = h * 0.12);
          canvas.drawPath(path, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = h * 0.045
            ..strokeJoin = StrokeJoin.round
            ..color = a2);
        }
      case PlateFx.sparkles || PlateFx.stars:
        final n = f == PlateFx.sparkles ? 6 : 8;
        for (var i = 0; i < n; i++) {
          final above = rnd.nextBool();
          final c = Offset(b.left + h * 0.6 + rnd.nextDouble() * (b.width - h * 0.4), above ? b.top - rnd.nextDouble() * h * 0.22 : b.bottom + rnd.nextDouble() * h * 0.22);
          final k = h * (f == PlateFx.sparkles ? 0.09 + rnd.nextDouble() * 0.09 : 0.05 + rnd.nextDouble() * 0.05);
          canvas.drawPath(_sparkle(c, k * 1.6), _glow(a.withValues(alpha: 0.6), k));
          canvas.drawPath(_sparkle(c, k), Paint()..color = f == PlateFx.sparkles ? a2 : a);
        }
      case PlateFx.hearts:
        for (var i = 0; i < 6; i++) {
          final c = Offset(b.right - h * 0.4 + rnd.nextDouble() * h * 0.6, b.top - h * 0.1 + rnd.nextDouble() * h * 1.1);
          final k = h * (0.08 + rnd.nextDouble() * 0.1);
          canvas.drawPath(_heart(c, k * 1.3), _glow(a.withValues(alpha: 0.5), k * 0.8));
          canvas.drawPath(_heart(c, k), Paint()..color = i.isEven ? a : const Color(0xFFFFFFFF));
        }
      case PlateFx.petals:
        for (var i = 0; i < 8; i++) {
          final c = Offset(b.left + h * 0.8 + rnd.nextDouble() * (b.width - h * 0.4), b.top - h * 0.2 + rnd.nextDouble() * h * 1.4);
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.rotate(rnd.nextDouble() * math.pi * 2);
          final k = h * (0.08 + rnd.nextDouble() * 0.06);
          canvas.drawPath(Path()
            ..moveTo(0, -k)
            ..quadraticBezierTo(k * 0.9, 0, 0, k)
            ..quadraticBezierTo(-k * 0.9, 0, 0, -k), Paint()..color = (i.isEven ? a : a2).withValues(alpha: 0.9));
          canvas.restore();
        }
      case PlateFx.bubbles:
        for (var i = 0; i < 7; i++) {
          final c = Offset(b.right - h * 0.5 + rnd.nextDouble() * h * 0.9, b.bottom - rnd.nextDouble() * h * 1.3);
          final r = h * (0.04 + rnd.nextDouble() * 0.08);
          canvas.drawCircle(c, r, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(0.8, h * 0.025)
            ..color = a.withValues(alpha: 0.85));
          canvas.drawCircle(c.translate(-r * 0.35, -r * 0.35), r * 0.25, Paint()..color = const Color(0xCCFFFFFF));
        }
      case PlateFx.orbit:
        // The front half of the ring, over the medallion, and a moon on it.
        final ring = Rect.fromCenter(center: cap.center, width: cap.width * 1.45, height: cap.height * 0.5);
        canvas.drawArc(ring, 0.15, math.pi - 0.3, false, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.06
          ..color = a);
        canvas.drawCircle(Offset(ring.left + ring.width * 0.2, ring.center.dy + ring.height * 0.4), h * 0.09, Paint()..color = const Color(0xFFFFFFFF));
      case PlateFx.snow:
        for (var i = 0; i < 14; i++) {
          final c = Offset(b.left + rnd.nextDouble() * b.width, b.top - h * 0.25 + rnd.nextDouble() * h * 1.5);
          canvas.drawCircle(c, h * (0.025 + rnd.nextDouble() * 0.04), Paint()..color = Color.fromRGBO(255, 255, 255, 0.55 + rnd.nextDouble() * 0.45));
        }
      case PlateFx.confetti:
        const colours = [Color(0xFFFF4D6D), Color(0xFFFFD23F), Color(0xFF33D17A), Color(0xFF2EB8FF), Color(0xFFB45CFF)];
        for (var i = 0; i < 16; i++) {
          final c = Offset(b.left + rnd.nextDouble() * b.width, b.top - h * 0.28 + rnd.nextDouble() * h * 1.56);
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.rotate(rnd.nextDouble() * math.pi);
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: h * 0.13, height: h * 0.06), Paint()..color = colours[i % colours.length]);
          canvas.restore();
        }
      case PlateFx.shine:
        // A bright streak across the plate, leaning, as light catching polished metal.
        canvas.save();
        canvas.clipPath(bodyOutline(s.body, b, closed: s.cap == PlateCap.none));
        for (final (at, w, a) in [(0.32, 0.4, 0.5), (0.42, 0.12, 0.35)]) {
          final x = b.left + b.width * at;
          canvas.drawPath(Path()
            ..moveTo(x, b.bottom)
            ..lineTo(x + h * w, b.bottom)
            ..lineTo(x + h * w + h * 0.6, b.top)
            ..lineTo(x + h * 0.6, b.top)
            ..close(), Paint()..color = Color.fromRGBO(255, 255, 255, a));
        }
        canvas.restore();
      case PlateFx.glitch:
        // Slices of the plate knocked out of line at its end, in two colours.
        for (var i = 0; i < 6; i++) {
          final y = b.top + rnd.nextDouble() * h;
          final w = h * (0.25 + rnd.nextDouble() * 0.7);
          final x = b.right - h * 0.4 + rnd.nextDouble() * h * 0.7;
          canvas.drawRect(Rect.fromLTWH(x, y, w, h * (0.04 + rnd.nextDouble() * 0.07)), Paint()..color = (i.isEven ? a : a2).withValues(alpha: 0.85));
        }
      default:
        break;
    }
  }

  /// The pattern on the panel, the same for the same plate (laid out from its size, not at random).
  void _pattern(Canvas canvas, Rect r, math.Random rnd) {
    final h = r.height;
    final faint = Paint()..color = const Color(0x22FFFFFF);
    switch (s.pattern) {
      case PanelPattern.none:
        break;
      case PanelPattern.streaks:
        // Speed lines rushing back from the medallion.
        for (var i = 0; i < 6; i++) {
          final y = r.top + h * (0.15 + rnd.nextDouble() * 0.7);
          final x0 = r.left + h * (0.4 + rnd.nextDouble() * 0.5), length = h * (0.8 + rnd.nextDouble() * 1.6);
          canvas.drawLine(Offset(x0, y), Offset(x0 + length, y), Paint()
            ..shader = LinearGradient(colors: [const Color(0x66FFFFFF), const Color(0x00FFFFFF)]).createShader(Rect.fromLTWH(x0, y - 1, length, 2))
            ..strokeWidth = math.max(0.8, h * 0.035)
            ..strokeCap = StrokeCap.round);
        }
      case PanelPattern.stars:
        final n = (r.width / (h * 0.32)).round();
        for (var i = 0; i < n; i++) {
          canvas.drawCircle(Offset(r.left + rnd.nextDouble() * r.width, r.top + rnd.nextDouble() * h), h * (0.012 + rnd.nextDouble() * 0.03), Paint()..color = Color.fromRGBO(255, 255, 255, 0.3 + rnd.nextDouble() * 0.5));
        }
      case PanelPattern.dots:
        final step = h * 0.2;
        var row = 0;
        for (var y = r.top + step / 2; y < r.bottom; y += step, row++) {
          for (var x = r.left + step / 2 + (row.isOdd ? step / 2 : 0); x < r.right; x += step) {
            canvas.drawCircle(Offset(x, y), h * 0.022, faint);
          }
        }
      case PanelPattern.hex:
        final k = h * 0.28;
        final line = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.6, h * 0.02)
          ..color = const Color(0x2EFFFFFF);
        var row = 0;
        for (var y = r.top; y < r.bottom + k; y += k * 0.87, row++) {
          for (var x = r.left + (row.isOdd ? k * 0.75 : 0); x < r.right + k; x += k * 1.5) {
            final p = Path();
            for (var i = 0; i < 6; i++) {
              final t = i * math.pi / 3;
              final pt = Offset(x + k / 2 * math.cos(t), y + k / 2 * math.sin(t));
              i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
            }
            canvas.drawPath(p..close(), line);
          }
        }
      case PanelPattern.scan:
        final line = Paint()
          ..color = const Color(0x1AFFFFFF)
          ..strokeWidth = math.max(0.6, h * 0.035);
        for (var y = r.top; y < r.bottom; y += h * 0.11) {
          canvas.drawLine(Offset(r.left, y), Offset(r.right, y), line);
        }
      case PanelPattern.grid:
        final step = h * 0.24;
        final line = Paint()
          ..color = s.accent.withValues(alpha: 0.18)
          ..strokeWidth = math.max(0.6, h * 0.02);
        for (var x = r.left; x < r.right; x += step) {
          canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), line);
        }
        for (var y = r.top; y < r.bottom; y += step) {
          canvas.drawLine(Offset(r.left, y), Offset(r.right, y), line);
        }
      case PanelPattern.carbon:
        // A woven check, as carbon fibre.
        final k = h * 0.14;
        var row = 0;
        for (var y = r.top; y < r.bottom; y += k, row++) {
          for (var x = r.left + (row.isOdd ? k : 0); x < r.right; x += k * 2) {
            canvas.drawRect(Rect.fromLTWH(x, y, k, k), Paint()..color = const Color(0x16FFFFFF));
            canvas.drawLine(Offset(x, y + k), Offset(x + k, y), Paint()
              ..color = const Color(0x0CFFFFFF)
              ..strokeWidth = 0.6);
          }
        }
      case PanelPattern.circuit:
        // Traces running along the panel and turning, ending in pads.
        final trace = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, h * 0.035)
          ..color = s.accent.withValues(alpha: 0.28);
        for (var i = 0; i < 6; i++) {
          final y = r.top + h * (0.18 + rnd.nextDouble() * 0.64);
          final x0 = r.left + rnd.nextDouble() * r.width * 0.8, run = h * (0.5 + rnd.nextDouble());
          final up = rnd.nextBool() ? -1 : 1;
          final path = Path()
            ..moveTo(x0, y)
            ..lineTo(x0 + run, y)
            ..lineTo(x0 + run + h * 0.15, y + up * h * 0.15)
            ..lineTo(x0 + run + h * 0.6, y + up * h * 0.15);
          canvas.drawPath(path, trace);
          canvas.drawCircle(Offset(x0, y), h * 0.04, Paint()..color = s.accent.withValues(alpha: 0.4));
          canvas.drawCircle(Offset(x0 + run + h * 0.6, y + up * h * 0.15), h * 0.045, Paint()..color = s.accent.withValues(alpha: 0.4));
        }
      case PanelPattern.candy:
        // Broad diagonal stripes, as a candy cane's.
        final band = h * 0.32;
        for (var x = r.left - h; x < r.right + h; x += band * 2) {
          canvas.drawPath(Path()
            ..moveTo(x, r.bottom)
            ..lineTo(x + band, r.bottom)
            ..lineTo(x + band + h, r.top)
            ..lineTo(x + h, r.top)
            ..close(), Paint()..color = const Color(0x33FFFFFF));
        }
      case PanelPattern.chevrons:
        // Arrows pointing on, faint, along the panel.
        final line = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.09
          ..color = const Color(0x1AFFFFFF);
        for (var x = r.left + h * 0.6; x < r.right; x += h * 0.55) {
          canvas.drawPath(Path()
            ..moveTo(x, r.top - h * 0.05)
            ..lineTo(x + h * 0.3, r.center.dy)
            ..lineTo(x, r.bottom + h * 0.05), line);
        }
    }
  }

  /// The medallion in [box]: its rim, its face, and the emblem on the face.
  void _cap(Canvas canvas, Rect box) {
    final h = plate;
    final outer = capOutline(s.cap, box);
    canvas.drawPath(outer.shift(Offset(0, h * 0.08)), _glow(const Color(0x80000000), h * 0.1));
    canvas.drawPath(outer, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, h * 0.09)
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xE60A0812));
    canvas.drawPath(outer, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: s.rim).createShader(box));
    final faceBox = box.deflate(math.min(box.width, box.height) * 0.105);
    final face = capOutline(s.cap, faceBox);
    canvas.drawPath(face, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: s.face).createShader(faceBox));
    // A ring of shadow just inside the rim, so the face sits down into it.
    canvas.drawPath(face, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, h * 0.05)
      ..color = const Color(0x66000000));
    // A highlight across the rim's top.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(box.left, box.top, box.right, box.top + box.height * 0.35));
    canvas.drawPath(outer, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, h * 0.04)
      ..color = const Color(0xCCFFFFFF));
    canvas.restore();
    final side = math.min(faceBox.width, faceBox.height) * (s.cap.slim ? 0.92 : 0.86);
    final art = Rect.fromCenter(center: faceBox.center, width: side, height: side);
    canvas.save();
    canvas.clipPath(face);
    if (s.glyph == PlateGlyph.emblem) {
      _emblem(canvas, art);
    } else {
      _glyph(canvas, faceBox);
    }
    // The face's gloss, over the emblem too.
    canvas.drawRect(Rect.fromLTRB(faceBox.left, faceBox.top, faceBox.right, faceBox.center.dy), Paint()
      ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x33FFFFFF), Color(0x00FFFFFF)])
          .createShader(Rect.fromLTRB(faceBox.left, faceBox.top, faceBox.right, faceBox.center.dy)));
    canvas.restore();
  }

  /// A slim piece's mark, drawn in the plate's accent with a dark edge: rank bars, a star, a double chevron, a cross
  /// or a dot.
  void _glyph(Canvas canvas, Rect face) {
    final h = plate, c = face.center, k = math.min(face.width, face.height);
    final fill = Paint()..color = s.accent;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, h * 0.05)
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xCC000000);
    Path mark;
    switch (s.glyph) {
      case PlateGlyph.pips:
        // Upright bars, as a rank's: one, two or three.
        final n = s.pips.clamp(1, 3), w = k * 0.17, gap = k * 0.1, tall = face.height * 0.52;
        final total = n * w + (n - 1) * gap;
        mark = Path();
        for (var i = 0; i < n; i++) {
          mark.addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(c.dx - total / 2 + i * (w + gap), c.dy - tall / 2, w, tall), Radius.circular(w * 0.25)));
        }
      case PlateGlyph.star:
        mark = Path();
        for (var i = 0; i < 10; i++) {
          final r = (i.isEven ? 0.42 : 0.18) * k, t = -math.pi / 2 + i * math.pi / 5;
          final pt = Offset(c.dx + r * math.cos(t), c.dy + r * math.sin(t));
          i == 0 ? mark.moveTo(pt.dx, pt.dy) : mark.lineTo(pt.dx, pt.dy);
        }
        mark.close();
      case PlateGlyph.chevron:
        mark = Path();
        for (final dx in [-0.16, 0.12]) {
          final x = c.dx + dx * k;
          mark
            ..moveTo(x - k * 0.12, c.dy - k * 0.3)
            ..lineTo(x + k * 0.1, c.dy - k * 0.3)
            ..lineTo(x + k * 0.3, c.dy)
            ..lineTo(x + k * 0.1, c.dy + k * 0.3)
            ..lineTo(x - k * 0.12, c.dy + k * 0.3)
            ..lineTo(x + k * 0.08, c.dy)
            ..close();
        }
      case PlateGlyph.plus:
        final a = k * 0.13, b = k * 0.38;
        mark = Path.combine(PathOperation.union, Path()..addRect(Rect.fromLTRB(c.dx - a, c.dy - b, c.dx + a, c.dy + b)), Path()..addRect(Rect.fromLTRB(c.dx - b, c.dy - a, c.dx + b, c.dy + a)));
      case PlateGlyph.dot:
        mark = Path()..addOval(Rect.fromCircle(center: c, radius: k * 0.24));
      case PlateGlyph.emblem:
        return;
    }
    canvas.drawPath(mark, _glow(s.accent.withValues(alpha: 0.7), h * 0.08));
    canvas.drawPath(mark, edge);
    canvas.drawPath(mark, fill);
  }

  /// The emblem, its 64 grid scaled to [box].
  void _emblem(Canvas canvas, Rect box) {
    final layers = nameTagEmblems[s.art];
    if (layers == null) return;
    canvas.save();
    canvas.translate(box.left, box.top);
    canvas.scale(box.width / 64);
    for (final l in layers) {
      _layer(canvas, l);
    }
    canvas.restore();
  }

  static final _paths = <TagLayer, Path>{};

  void _layer(Canvas canvas, TagLayer l) {
    var path = _paths[l];
    if (path == null) {
      path = svgPath(l.d);
      final m = l.matrix;
      if (m != null) path = path.transform(Float64List.fromList([m[0], m[1], 0, 0, m[2], m[3], 0, 0, 0, 0, 1, 0, m[4], m[5], 0, 1]));
      _paths[l] = path;
    }
    if (l.fill != null) {
      final paint = Paint();
      if (l.fill2 != null) {
        paint.shader = LinearGradient(begin: l.begin, end: l.end, colors: [l.fill!.withValues(alpha: l.opacity), l.fill2!.withValues(alpha: l.opacity)]).createShader(path.getBounds());
      } else {
        paint.color = l.fill!.withValues(alpha: l.opacity);
      }
      canvas.drawPath(path, paint);
    }
    if (l.stroke != null && l.width > 0) {
      canvas.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = l.width
        ..strokeCap = l.round ? StrokeCap.round : StrokeCap.butt
        ..strokeJoin = l.round ? StrokeJoin.round : StrokeJoin.miter
        ..color = l.stroke!.withValues(alpha: l.opacity));
    }
  }

  @override
  bool shouldRepaint(NameplatePainter old) => old.s != s || old.plate != plate || old.capCentre != capCentre || old.capWidth != capWidth || old.right != right;
}

/// The outline of a [body] filling [r]: its right end drawn to its height, its middle as long as [r] is. Its left end
/// is under the medallion, so it is plain; where there is none ([closed]) it is the right end's mirror.
Path bodyOutline(PlateBody body, Rect r, {bool closed = false}) {
  if (closed) return _closedOutline(body, r);
  final h = r.height, l = r.left, t = r.top, rt = r.right, b = r.bottom, cy = r.center.dy;
  switch (body) {
    case PlateBody.chevron:
      return Path()
        ..moveTo(l, t)
        ..lineTo(rt - h * 0.5, t)
        ..lineTo(rt, cy)
        ..lineTo(rt - h * 0.5, b)
        ..lineTo(l, b)
        ..close();
    case PlateBody.blade:
      return Path()
        ..moveTo(l, t)
        ..lineTo(rt, t)
        ..lineTo(rt - h * 0.42, b)
        ..lineTo(l, b)
        ..close();
    case PlateBody.capsule:
      return Path()..addRRect(RRect.fromLTRBAndCorners(l, t, rt, b, topRight: Radius.circular(h / 2), bottomRight: Radius.circular(h / 2)));
    case PlateBody.notch:
      final c = h * 0.28;
      return Path()
        ..moveTo(l, t)
        ..lineTo(rt - c, t)
        ..lineTo(rt, t + c)
        ..lineTo(rt, b - c)
        ..lineTo(rt - c, b)
        ..lineTo(l, b)
        ..close();
    case PlateBody.banner:
      return Path()
        ..moveTo(l, t)
        ..lineTo(rt, t)
        ..lineTo(rt - h * 0.42, cy)
        ..lineTo(rt, b)
        ..lineTo(l, b)
        ..close();
    case PlateBody.wedge:
      return Path()
        ..moveTo(l, t)
        ..lineTo(rt, t)
        ..quadraticBezierTo(rt - h * 0.1, cy, rt - h * 0.5, b)
        ..lineTo(l, b)
        ..close();
  }
}

/// A plate with no medallion: both ends shaped, the left the right's mirror (a capsule a pill, a chevron pointed at
/// both ends, a blade leaning at both, a banner a swallowtail at both).
Path _closedOutline(PlateBody body, Rect r) {
  final h = r.height, l = r.left, t = r.top, rt = r.right, b = r.bottom, cy = r.center.dy;
  switch (body) {
    case PlateBody.capsule:
      return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(h / 2)));
    case PlateBody.chevron:
      return Path()
        ..moveTo(l + h * 0.5, t)
        ..lineTo(rt - h * 0.5, t)
        ..lineTo(rt, cy)
        ..lineTo(rt - h * 0.5, b)
        ..lineTo(l + h * 0.5, b)
        ..lineTo(l, cy)
        ..close();
    case PlateBody.blade:
      return Path()
        ..moveTo(l + h * 0.42, t)
        ..lineTo(rt, t)
        ..lineTo(rt - h * 0.42, b)
        ..lineTo(l, b)
        ..close();
    case PlateBody.notch:
      final c = h * 0.28;
      return Path()
        ..moveTo(l + c, t)
        ..lineTo(rt - c, t)
        ..lineTo(rt, t + c)
        ..lineTo(rt, b - c)
        ..lineTo(rt - c, b)
        ..lineTo(l + c, b)
        ..lineTo(l, b - c)
        ..lineTo(l, t + c)
        ..close();
    case PlateBody.banner:
      return Path()
        ..moveTo(l, t)
        ..lineTo(rt, t)
        ..lineTo(rt - h * 0.42, cy)
        ..lineTo(rt, b)
        ..lineTo(l, b)
        ..lineTo(l + h * 0.42, cy)
        ..close();
    case PlateBody.wedge:
      return Path()
        ..moveTo(l + h * 0.5, t)
        ..lineTo(rt, t)
        ..quadraticBezierTo(rt - h * 0.1, cy, rt - h * 0.5, b)
        ..lineTo(l, b)
        ..quadraticBezierTo(l + h * 0.1, cy, l + h * 0.5, t)
        ..close();
  }
}

/// The outline of a [cap] medallion filling [box].
Path capOutline(PlateCap cap, Rect box) {
  final c = box.center, r = box.width / 2;
  switch (cap) {
    case PlateCap.disc:
      return Path()..addOval(box);
    case PlateCap.hex:
      final p = Path();
      for (var i = 0; i < 6; i++) {
        final t = i * math.pi / 3;
        final pt = Offset(c.dx + r * math.cos(t), c.dy + r * math.sin(t));
        i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      return p..close();
    case PlateCap.shield:
      return Path()
        ..moveTo(c.dx, box.top)
        ..lineTo(box.right, box.top + r * 0.35)
        ..lineTo(box.right - r * 0.08, c.dy + r * 0.25)
        ..quadraticBezierTo(box.right - r * 0.3, box.bottom - r * 0.2, c.dx, box.bottom)
        ..quadraticBezierTo(box.left + r * 0.3, box.bottom - r * 0.2, box.left + r * 0.08, c.dy + r * 0.25)
        ..lineTo(box.left, box.top + r * 0.35)
        ..close();
    case PlateCap.diamond:
      return Path()
        ..moveTo(c.dx, box.top)
        ..lineTo(box.right, c.dy)
        ..lineTo(c.dx, box.bottom)
        ..lineTo(box.left, c.dy)
        ..close();
    case PlateCap.badge:
      return Path()..addRRect(RRect.fromRectAndRadius(box.deflate(r * 0.06), Radius.circular(r * 0.38)));
    case PlateCap.fin:
      final lean = box.width * 0.32;
      return Path()
        ..moveTo(box.left + lean, box.top)
        ..lineTo(box.right, box.top)
        ..lineTo(box.right - lean, box.bottom)
        ..lineTo(box.left, box.bottom)
        ..close();
    case PlateCap.tab:
      return Path()..addRRect(RRect.fromRectAndRadius(box, Radius.circular(box.width / 2)));
    case PlateCap.pips:
      return Path()..addRRect(RRect.fromRectAndRadius(box, Radius.circular(box.width * 0.22)));
    case PlateCap.chip:
      final k = box.width * 0.28;
      return Path()
        ..moveTo(box.left + k, box.top)
        ..lineTo(box.right - k, box.top)
        ..lineTo(box.right, box.top + k)
        ..lineTo(box.right, box.bottom - k)
        ..lineTo(box.right - k, box.bottom)
        ..lineTo(box.left + k, box.bottom)
        ..lineTo(box.left, box.bottom - k)
        ..lineTo(box.left, box.top + k)
        ..close();
    case PlateCap.spike:
      final k = box.width * 0.3;
      return Path()
        ..moveTo(box.left, box.top)
        ..lineTo(box.right - k, box.top)
        ..lineTo(box.right, c.dy)
        ..lineTo(box.right - k, box.bottom)
        ..lineTo(box.left, box.bottom)
        ..lineTo(box.left + k, c.dy)
        ..close();
    case PlateCap.none:
      return Path();
  }
}

Path _sparkle(Offset c, double k) => Path()
  ..moveTo(c.dx, c.dy - k)
  ..quadraticBezierTo(c.dx, c.dy, c.dx + k, c.dy)
  ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + k)
  ..quadraticBezierTo(c.dx, c.dy, c.dx - k, c.dy)
  ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - k)
  ..close();

Path _heart(Offset c, double k) => Path()
  ..moveTo(c.dx, c.dy + k)
  ..cubicTo(c.dx - k * 1.4, c.dy, c.dx - k * 0.9, c.dy - k * 1.1, c.dx, c.dy - k * 0.4)
  ..cubicTo(c.dx + k * 0.9, c.dy - k * 1.1, c.dx + k * 1.4, c.dy, c.dx, c.dy + k)
  ..close();
