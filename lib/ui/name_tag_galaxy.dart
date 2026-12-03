part of 'name_tags.dart';

// The Galaxy nameplate (Matt, 2026-12-02: "add them into the app for 5,000 stardust", then "have them start at level 1
// where it's just the galaxy frame, then level 2 gets the top and bottom silver bits, level 3 gets the dot and level 4
// gets the wings, level 5 gets the additional star sparkles, have the badge cost additional stardust to level up"):
// the galaxy panel in the Uplink frame or the filigree, Prismatic's light wings or Moonfae's fairy wings, as its
// wearer chooses (lib/me/cosmetics.dart, the catalog's `galaxy`, and Profile › Look). It is worn as
// 'galaxy-<level>-<wings>-<frame>', so everyone draws it at the level its wearer bought and as they chose it.

/// The Galaxy plate's wings: Prismatic's hex-netted light wings round a chrome hub, Moonfae's fairy wings round an orb.
enum GalaxyWings { prismatic, moonfae }

/// The Galaxy plate's frame: the Uplink frame (nebula highlights along its top and end, on a blade) or the filigree
/// (scrollwork along its top and foot, on a crescent).
enum GalaxyFrame { uplink, filigree }

/// How many levels the Galaxy plate has.
const galaxyTop = 5;

/// The id the Galaxy plate is worn as at [level], with [wings] and [frame].
String galaxyId(int level, GalaxyWings wings, GalaxyFrame frame) => 'galaxy-$level-${wings.name}-${frame.name}';

final _galaxyShape = RegExp(r'^galaxy-([1-5])-(prismatic|moonfae)-(uplink|filigree)$');
final _galaxyMade = <String, NameplateStyle>{};

/// The Galaxy plate [id] is worn as; null where [id] is no Galaxy plate.
NameplateStyle? galaxyNameplateOf(String id) {
  final m = _galaxyShape.firstMatch(id);
  if (m == null) return null;
  return galaxyNameplate(int.parse(m.group(1)!), GalaxyWings.values.byName(m.group(2)!), GalaxyFrame.values.byName(m.group(3)!));
}

/// The Galaxy plate at [level] (1 to [galaxyTop]) with [wings] and [frame], made once and kept.
NameplateStyle galaxyNameplate(int level, GalaxyWings wings, GalaxyFrame frame) {
  final id = galaxyId(level.clamp(1, galaxyTop), wings, frame);
  return _galaxyMade[id] ??= NameplateStyle.inline(
    id: id,
    look: PlateLook.metal,
    sig: wings == GalaxyWings.prismatic ? PlateSig.holo : PlateSig.fairy,
    level: level.clamp(1, galaxyTop),
    body: frame == GalaxyFrame.uplink ? PlateBody.blade : PlateBody.crescent,
    trim: frame == GalaxyFrame.uplink ? PlateTrim.uplink : PlateTrim.filigree,
    shader: PlateShader.galaxy,
    panel: const [Color(0xFF020414), Color(0xFF3A4A80), Color(0xFFE6EBF2)],
    frame: _silver,
    rim: _silver,
    accent: wings == GalaxyWings.prismatic ? const Color(0xFFB8C6FF) : const Color(0xFF9AB8FF),
    accent2: const Color(0xFFFFFFFF),
    shade3: wings == GalaxyWings.moonfae ? const Color(0xFFD9B3FF) : null,
    glyph: PlateGlyph.pips,
    pips: 1,
    ink: const Color(0xFFFFFFFF),
    inkEdge: const Color(0xB3120A1E),
    caps: true,
    italic: true,
    heavy: true,
    fx: level >= 5 ? const [PlateFx.stars] : const [],
  );
}

/// Where a levelled plate's parts sit, in plate heights: the room its piece takes at the left, where its body begins,
/// where the name begins, and the middle of its piece (what its rails and wings are drawn from). Levels 1 and 2 have no
/// piece, the plate's left end its own; level 3 has the piece's core at the plate's left end; 4 and 5 the piece whole.
({double room, double body, double text, double root}) levelGeometry(int level) => switch (level) {
      1 || 2 => (room: 0.1, body: 0.1, text: 0.92, root: 0.22),
      3 => (room: 0.8, body: 0.35, text: 0.92, root: 0.5),
      _ => (room: 2.3, body: 1.85, text: 2.42, root: 2.0),
    };
