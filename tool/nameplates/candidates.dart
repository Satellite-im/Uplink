// The inline nameplates on offer (Matt, 2026-12-02: "Generate 100 different nameplates that are more simplistic, some
// more advanced and everywhere in between"): candidates, drawn by tool/nameplates/render_test.dart for the picker page
// (tool/nameplates/site), where Matt ticks the ones to keep. Only those picked go into the app's catalog.
//
// Tier 1 is simple (a wash, a line: the name as the app draws it), 3 is advanced (a framed plate, a medallion, an
// effect), 2 is between. This round (2026-12-02) is plates put together from parts, to mix and match.
import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/ui/name_tags.dart';

class Candidate {
  const Candidate(this.name, this.tier, this.plate, {this.group = '', this.parts = const {}, this.still = false});
  final String name;
  final int tier;
  final NameplateStyle plate;

  /// The picked piece it is a variant of ('moonfae', 'glasswing', 'prismatic'), shown together on the page; 'mix' for
  /// a plate put together from parts.
  final String group;

  /// A put-together plate's parts, each by its key: 'wings', 'background', 'frame', and 'level' for a levelled one.
  final Map<String, String> parts;

  /// Drawn still though it moves: one of a levelled plate's lower levels, shown beside its moving top level.
  final bool still;
}

typedef C = Candidate;
typedef N = NameplateStyle;

const _white = Color(0xFFFFFFFF);
const _steel = [Color(0xFFE6EBF2), Color(0xFF8A93A6), Color(0xFF4A5266)];
const _silver = [Color(0xFFFFFFFF), Color(0xFFB8C2D6), Color(0xFF5E6880)];
const _black3 = [Color(0xFF5A6070), Color(0xFF1E2028), Color(0xFF0A0B0F)];

/// An advanced plate: a framed panel moving with [shader] in [panel]'s three colours, a medallion at its left ([cap])
/// holding its picture (a stand-in until it is made, in [art] and [sky]), the name heavy and leaning in capitals.
NameplateStyle adv(
  String id,
  PlateShader shader,
  List<Color> panel, {
  PlateCap cap = PlateCap.disc,
  PlateBody body = PlateBody.chevron,
  PlateLook look = PlateLook.metal,
  List<Color> frame = _steel,
  List<Color> rim = _silver,
  required Color art,
  Color? sky,
  Color ink = _white,
  Color inkEdge = const Color(0xB3120A1E),
  List<PlateFx> fx = const [],
  bool caps = true,
  bool mono = false,
  Color? border,
}) =>
    NameplateStyle.inline(
      id: id,
      look: look,
      body: body,
      cap: cap,
      badgeArt: true,
      shader: shader,
      panel: panel,
      frame: frame,
      rim: rim,
      accent: art,
      accent2: sky,
      ink: ink,
      inkEdge: inkEdge,
      caps: caps,
      italic: !mono,
      heavy: true,
      mono: mono,
      fx: fx,
      border: border,
      borderA: look == PlateLook.neon ? 1 : 0,
    );
const _gold = [Color(0xFFFFF3C4), Color(0xFFE8B84A), Color(0xFF8A5A12)];
const _dark = [Color(0xFF5A6070), Color(0xFF2A2E3A), Color(0xFF14161E)];

/// A signature plate (Matt, 2026-12-02: "please go back to the original inspiration images", a game's competitive
/// signatures): a sculpted piece at the plate's left ([piece], in the metal [metal], its mark [glyph], [pips] bars for
/// a rank's), the plate framed in [frame] round a panel of [panel] (moving with [shader]), the name heavy and leaning in
/// capitals.
NameplateStyle sig(
  String id,
  PlateSig piece,
  List<Color> panel, {
  required Color accent,
  Color? accent2,
  List<Color> frame = _steel,
  List<Color> metal = _silver,
  List<Color> face = const [Color(0xFF1B2140), Color(0xFF0B0E1E)],
  PlateGlyph glyph = PlateGlyph.pips,
  int pips = 1,
  PlateBody body = PlateBody.blade,
  PlateShader? shader,
  PanelPattern pattern = PanelPattern.none,
  Color? patternTone,
  PlateTrim trim = PlateTrim.full,
  Color? third,
  Color ink = _white,
  Color inkEdge = const Color(0xB3120A1E),
  List<PlateFx> fx = const [],
  bool mono = false,
}) =>
    NameplateStyle.inline(
      id: id,
      look: PlateLook.metal,
      sig: piece,
      trim: trim,
      shade3: third,
      body: body,
      panel: panel,
      frame: frame,
      rim: metal,
      face: face,
      accent: accent,
      accent2: accent2,
      glyph: glyph,
      pips: pips,
      shader: shader,
      pattern: pattern,
      patternTone: patternTone,
      ink: ink,
      inkEdge: inkEdge,
      caps: true,
      italic: !mono,
      heavy: true,
      mono: mono,
      fx: fx,
    );

/// A variant of a picked piece (Matt, 2026-12-02): [piece] at the left in its own colours, the plate shaped as [body],
/// framed as [trim], on [panel] (moving with [shader], or with [pattern] on it), and [fx] round it; its id the name's.
Candidate variant(String group, PlateSig piece, String name, List<Color> panel, PlateBody body, PlateTrim trim, List<PlateFx> fx,
        {required Color accent,
        Color accent2 = _white,
        Color? third,
        List<Color> frame = _silver,
        PlateShader? shader,
        PanelPattern pattern = PanelPattern.none,
        Color? patternTone,
        Color ink = _white,
        Color inkEdge = const Color(0xB3120A1E)}) =>
    C(name, 3, sig(name.toLowerCase().replaceAll(' ', '-'), piece, panel, frame: frame, accent: accent, accent2: accent2, third: third, body: body, trim: trim, shader: shader, pattern: pattern, patternTone: patternTone, ink: ink, inkEdge: inkEdge, fx: fx),
        group: group);

/// A Moonfae: the fairy's moonlit wings.
Candidate fae(String name, List<Color> panel, PlateBody body, PlateTrim trim, List<PlateFx> fx,
        {Color accent = const Color(0xFF9AB8FF), Color accent2 = _white, Color third = const Color(0xFFD9B3FF), PlateShader? shader, PanelPattern pattern = PanelPattern.none, Color? patternTone}) =>
    variant('moonfae', PlateSig.fairy, name, panel, body, trim, fx, accent: accent, accent2: accent2, third: third, shader: shader, pattern: pattern, patternTone: patternTone);

/// A Glasswing: the dragonfly's clear wings.
Candidate glass(String name, List<Color> panel, PlateBody body, PlateTrim trim, List<PlateFx> fx, {Color accent = const Color(0xFFCFE0FF), List<Color> frame = _silver, PlateShader? shader}) =>
    variant('glasswing', PlateSig.dragonfly, name, panel, body, trim, fx, accent: accent, frame: frame, shader: shader);

/// A Prismatic: the holographic wings.
Candidate prism(String name, List<Color> panel, PlateBody body, PlateTrim trim, List<PlateFx> fx,
        {List<Color> frame = _dark, PlateShader? shader, PanelPattern pattern = PanelPattern.none, Color? patternTone, Color ink = _white, Color inkEdge = const Color(0xB3120A1E)}) =>
    variant('prismatic', PlateSig.holo, name, panel, body, trim, fx, accent: const Color(0xFFB8C6FF), frame: frame, shader: shader, pattern: pattern, patternTone: patternTone, ink: ink, inkEdge: inkEdge);

/// The parts a plate is put together from (Matt, 2026-12-02: "I want them to be customizable so keep all three wing
/// designs we'll let the user pick options for these to mix and match"), each by its key. The wings, each in its own
/// colours; Glasswing's dragonfly wings dropped (Matt, 2026-12-02: "drop the dragonfly wings from the customization
/// option and just keep the other two wings"), its variants still in [later]:
const mixWings = {
  'prismatic': (label: 'Prismatic', piece: PlateSig.holo, accent: Color(0xFFB8C6FF), third: null),
  'moonfae': (label: 'Moonfae', piece: PlateSig.fairy, accent: Color(0xFF9AB8FF), third: Color(0xFFD9B3FF)),
};

/// The backgrounds: a moving panel each, in its own colours. Galaxy is Moonfae's.
const mixBackgrounds = {
  'galaxy': (label: 'Galaxy', shader: PlateShader.galaxy, panel: [Color(0xFF020414), Color(0xFF3A4A80), Color(0xFFE6EBF2)]),
  'nebula': (label: 'Nebula', shader: PlateShader.nebula, panel: [Color(0xFF07041A), Color(0xFF6A0DAD), Color(0xFFFF4DD2)]),
  'aurora': (label: 'Aurora', shader: PlateShader.aurora, panel: [Color(0xFF07041A), Color(0xFF4DB3FF), Color(0xFFB45CFF)]),
  'rainbow': (label: 'Rainbow', shader: PlateShader.rainbow, panel: [Color(0xFFFF4D4D), Color(0xFF4D7BFF), Color(0xFFFFFFFF)]),
};

/// The frames, each with the plate's shape it is drawn round: the Uplink frame (Uplink Signal's, on its leaning plate),
/// Moonfae's broken frame on its arrow, and scrollwork on a crescent.
const mixFrames = {
  'uplink': (label: 'Uplink', body: PlateBody.blade, trim: PlateTrim.uplink),
  'segments': (label: 'Segments', body: PlateBody.chevron, trim: PlateTrim.segments),
  'filigree': (label: 'Filigree', body: PlateBody.crescent, trim: PlateTrim.filigree),
};

/// The plate of [wings], [background] and [frame], stars round it; its id the three keys'.
Candidate mix(String wings, String background, String frame) {
  final w = mixWings[wings]!, b = mixBackgrounds[background]!, f = mixFrames[frame]!;
  return C('${w.label} · ${b.label} · ${f.label}', 3,
      sig('mix-$wings-$background-$frame', w.piece, b.panel, frame: _silver, accent: w.accent, accent2: _white, third: w.third, body: f.body, trim: f.trim, shader: b.shader, fx: const [PlateFx.stars]),
      group: 'mix', parts: {'wings': wings, 'background': background, 'frame': frame});
}

/// The plate as Matt locked it (2026-12-02: "lock the nameplate down minus the different wings to that variation"): the
/// galaxy, the wings still to choose; and the frames on offer, the Uplink frame and the filigree again (Matt,
/// 2026-12-02: "bring back the filigree or whatever border style as a customization option as well"). The other
/// backgrounds and frames above stay for later.
const lockedBackground = 'galaxy', offeredFrames = ['uplink', 'filigree'];

/// This round: the app's own Galaxy plate (lib/ui/name_tag_galaxy.dart), each of the wings in each frame on offer, the
/// first Matt's own (Prismatic, Uplink): its top level moving, and its levels below it still (Matt, 2026-12-02: "have
/// them start at level 1 where it's just the galaxy frame ... level 5 gets the additional star sparkles").
final candidates = <Candidate>[
  for (final f in GalaxyFrame.values)
    for (final w in GalaxyWings.values)
      for (var level = galaxyTop; level >= 1; level--)
        C('${mixWings[w.name]!.label} · Galaxy · ${mixFrames[f.name]!.label}${level < galaxyTop ? ' · Level $level' : ''}', 3, galaxyNameplate(level, w, f),
            group: 'galaxy', parts: {'wings': w.name, 'background': lockedBackground, 'frame': f.name, 'level': '$level'}, still: level < galaxyTop),
];

/// The last round's, kept for later (Matt, 2026-12-02: "keep the others for later but we're going to hone in on this
/// one first").
final later = <Candidate>[
  // The three picked to hone in on (Matt, 2026-12-02: "for the moonfae glasswing and prismatic we're going to expand on
  // the different plates shapes and frames for the plates themselves as well as the effects, generate 10 different
  // plates with effects for each"): each as it was, then ten on new shapes, frames and effects. Moonfae:
  C('Moonfae', 3, sig('moonfae', PlateSig.fairy, [Color(0xFF020414), Color(0xFF3A4A80), Color(0xFFE6EBF2)], frame: _silver, accent: Color(0xFF9AB8FF), accent2: Color(0xFFFFFFFF), third: Color(0xFFD9B3FF), body: PlateBody.chevron, trim: PlateTrim.segments, shader: PlateShader.galaxy, fx: [PlateFx.stars]), group: 'moonfae'),
  fae('Moonfae Crescent', [Color(0xFF020414), Color(0xFF3A4A80), Color(0xFFE6EBF2)], PlateBody.crescent, PlateTrim.filigree, [PlateFx.stars], shader: PlateShader.galaxy),
  fae('Moonfae Lunar', [Color(0xFF05081C), Color(0xFF1E2A5E), Color(0xFFB8C6FF)], PlateBody.capsule, PlateTrim.inset, [PlateFx.moon], shader: PlateShader.nebula),
  fae('Moonfae Stardust', [Color(0xFF060A20), Color(0xFF1A2350)], PlateBody.sweep, PlateTrim.swoosh, [PlateFx.motes], pattern: PanelPattern.stars, patternTone: Color(0xFFD9E2FF)),
  fae('Moonfae Glade', [Color(0xFF04141A), Color(0xFF1E4A5A), Color(0xFFB8F0E0)], PlateBody.leaf, PlateTrim.half, [PlateFx.dew], shader: PlateShader.aurora),
  fae('Moonfae Wisp', [Color(0xFF07041A), Color(0xFF3A2A80), Color(0xFF9AB8FF)], PlateBody.banner, PlateTrim.bare, [PlateFx.wisps], shader: PlateShader.aurora),
  fae('Moonfae Frost', [Color(0xFF1A2A4A), Color(0xFF4A6A9A), Color(0xFFE6F0FF)], PlateBody.facet, PlateTrim.glass, [PlateFx.snow], shader: PlateShader.crystal, accent: Color(0xFFB8E0FF)),
  fae('Moonfae Dusk', [Color(0xFF1A0B2E), Color(0xFF5A3A8C), Color(0xFFFFB3D9)], PlateBody.fin, PlateTrim.corners, [PlateFx.rays], third: Color(0xFFFFB3D9)),
  fae('Moonfae Halo', [Color(0xFF020414), Color(0xFF3A4A80), Color(0xFFE6EBF2)], PlateBody.notch, PlateTrim.full, [PlateFx.halo, PlateFx.sparkles], shader: PlateShader.galaxy),
  fae('Moonfae Veil', [Color(0xFF0E0820), Color(0xFF2E1E5A), Color(0xFFD9B3FF)], PlateBody.blade, PlateTrim.rails, [PlateFx.veins], shader: PlateShader.nebula),
  fae('Moonfae Lantern', [Color(0xFF0A0A1E), Color(0xFF2A2450), Color(0xFFFFE0A8)], PlateBody.tag, PlateTrim.line, [PlateFx.glow, PlateFx.fireflies], accent2: Color(0xFFFFE6A8)),
  // Glasswing:
  C('Glasswing', 3, sig('glasswing', PlateSig.dragonfly, [Color(0xFF14161C), Color(0xFF2A2E3A), Color(0xFFCFE0FF)], frame: _silver, accent: Color(0xFFCFE0FF), accent2: Color(0xFFFFFFFF), body: PlateBody.notch, trim: PlateTrim.bare, shader: PlateShader.sheen), group: 'glasswing'),
  glass('Glasswing Shatter', [Color(0xFF1A1E28), Color(0xFF3A4252), Color(0xFFE6F0FF)], PlateBody.facet, PlateTrim.glass, [PlateFx.shards], shader: PlateShader.sheen),
  glass('Glasswing Dewdrop', [Color(0xFF0E1A24), Color(0xFF2A4A5E), Color(0xFFCFF0FF)], PlateBody.capsule, PlateTrim.inset, [PlateFx.dew], accent: Color(0xFFCFF0FF)),
  glass('Glasswing Venation', [Color(0xFF0A0B10), Color(0xFF20232E)], PlateBody.wedge, PlateTrim.half, [PlateFx.veins]),
  glass('Glasswing Jet', [Color(0xFF061A1E), Color(0xFF0E4A52), Color(0xFF9AF0FF)], PlateBody.fin, PlateTrim.line, [PlateFx.streaks], shader: PlateShader.sheen, accent: Color(0xFF9AF0FF)),
  glass('Glasswing Amber', [Color(0xFF2A1404), Color(0xFF8A4A0E), Color(0xFFFFD08A)], PlateBody.blade, PlateTrim.corners, [PlateFx.flare], frame: _gold, accent: Color(0xFFFFE0A8)),
  glass('Glasswing Emerald', [Color(0xFF041A12), Color(0xFF0E5A3A), Color(0xFF7DFFC8)], PlateBody.sweep, PlateTrim.swoosh, [PlateFx.wisps], accent: Color(0xFFB8FFE0)),
  glass('Glasswing Mirror', [Color(0xFF2A2E3A), Color(0xFF8A93A6), Color(0xFFFFFFFF)], PlateBody.step, PlateTrim.ticks, [PlateFx.shine], shader: PlateShader.chrome),
  glass('Glasswing Ripple', [Color(0xFF0A1A2E), Color(0xFF1E4A7A), Color(0xFF9AD8FF)], PlateBody.ticket, PlateTrim.rails, [PlateFx.bubbles], shader: PlateShader.ripples),
  glass('Glasswing Ghost', [Color(0xFF101218), Color(0xFF2E3240), Color(0xFFE6ECFF)], PlateBody.chevron, PlateTrim.bare, [PlateFx.chroma], shader: PlateShader.crystal),
  glass('Glasswing Azure', [Color(0xFF04102A), Color(0xFF1E4AA8), Color(0xFF8AD8FF)], PlateBody.crescent, PlateTrim.filigree, [PlateFx.rays], shader: PlateShader.caustics, accent: Color(0xFFB8E0FF)),
  // Prismatic:
  C('Prismatic', 3, sig('prismatic', PlateSig.holo, [Color(0xFFFF4D4D), Color(0xFF4D7BFF), Color(0xFFFFFFFF)], frame: _dark, accent: Color(0xFFB8C6FF), accent2: Color(0xFFFFFFFF), body: PlateBody.blade, trim: PlateTrim.line, shader: PlateShader.rainbow), group: 'prismatic'),
  prism('Prismatic Beam', [Color(0xFF0A0A14), Color(0xFF1E1E2E), Color(0xFF3A3A55)], PlateBody.chevron, PlateTrim.spectrum, [PlateFx.prism]),
  prism('Prismatic Flake', [Color(0xFFFF4D4D), Color(0xFF4D7BFF), Color(0xFFFFFFFF)], PlateBody.capsule, PlateTrim.glass, [PlateFx.flakes], shader: PlateShader.holo),
  prism('Prismatic Chroma', [Color(0xFF07070E), Color(0xFF14142A)], PlateBody.step, PlateTrim.ticks, [PlateFx.chroma], pattern: PanelPattern.grid, patternTone: Color(0xFFB8C6FF)),
  prism('Prismatic Flare', [Color(0xFFFF6AD5), Color(0xFF4DD2FF), Color(0xFFFFF06A)], PlateBody.facet, PlateTrim.corners, [PlateFx.flare], shader: PlateShader.prism, frame: _silver),
  prism('Prismatic Burst', [Color(0xFFFF8A3D), Color(0xFFFF3D9A), Color(0xFFFFE94D)], PlateBody.fin, PlateTrim.half, [PlateFx.rays], shader: PlateShader.sunburst),
  prism('Prismatic Opal', [Color(0xFFF0E6FF), Color(0xFFCFF6FF), Color(0xFFFFE0F0)], PlateBody.leaf, PlateTrim.inset, [PlateFx.sparkles], shader: PlateShader.crystal, frame: _silver, ink: Color(0xFF1E2246), inkEdge: Color(0x99FFFFFF)),
  prism('Prismatic Storm', [Color(0xFF0A0418), Color(0xFF4D7BFF), Color(0xFFFF4DD2)], PlateBody.notch, PlateTrim.rails, [PlateFx.arcs], shader: PlateShader.lightning),
  prism('Prismatic Glitter', [Color(0xFF1A0E2E), Color(0xFF8B5CFF), Color(0xFFFFD6F8)], PlateBody.crescent, PlateTrim.filigree, [PlateFx.stars], shader: PlateShader.glitter, frame: _silver),
  prism('Prismatic Ribbon', [Color(0xFFFF4D4D), Color(0xFF4D7BFF), Color(0xFFFFFFFF)], PlateBody.sweep, PlateTrim.swoosh, [PlateFx.wisps], shader: PlateShader.rainbow),
  prism('Prismatic Vapor', [Color(0xFFFF6AD5), Color(0xFF8B5CFF), Color(0xFF4DD2FF)], PlateBody.banner, PlateTrim.segments, [PlateFx.shine, PlateFx.glow], shader: PlateShader.aurora),
];

/// The plates kept from the earlier rounds and not yet in the app's catalog: not drawn this round, kept so none is lost
/// (Matt, 2026-12-02: "Dont cut any plates I've decided on").
final kept = <Candidate>[
  C('Halftone', 2, N.inline(id: 'halftone', body: PlateBody.blade, panel: [Color(0xFFFF3D7A), Color(0xFFFF8A3D)], ink: _white, italic: true, heavy: true, pattern: PanelPattern.halftone)),
  C('Cat Ears', 3, N.inline(id: 'cat-ears', panel: [Color(0xFF3A3346), Color(0xFF524A63)], accent: Color(0xFFFF9AC2), ink: _white, fx: [PlateFx.ears], gloss: true, lift: true)),
  // The advanced plates (Matt, 2026-12-02: "I want more advanced nameplates and ones with GPU shader effects ... small
  // little badges generated on the left with artwork"): a moving panel and a pictured medallion each.
  C('Stellar Nursery', 3, adv('stellar-nursery', PlateShader.nebula, [Color(0xFF07041A), Color(0xFFFF4DB3), Color(0xFF4DB3FF)], cap: PlateCap.diamond, body: PlateBody.banner, art: Color(0xFF3A0B5E), sky: Color(0xFFFF8AD8))),
  C('Toxic Plasma', 3, adv('toxic-plasma', PlateShader.plasma, [Color(0xFF0A2E06), Color(0xFF7DFF2E), Color(0xFFE6FF3D)], cap: PlateCap.hex, body: PlateBody.blade, frame: _black3, rim: _black3, art: Color(0xFF1E5A0A), sky: Color(0xFFB8FF5A), ink: Color(0xFFF0FFD6), fx: [PlateFx.drip])),
  // The showcase (Matt, 2026-12-02, with a picture of one: "one really high quality one too like the attached ... for
  // now just use placeholder parts").
  C('Uplink Signal', 3, NameplateStyle.inline(id: 'uplink-signal', look: PlateLook.metal, sig: PlateSig.herald, body: PlateBody.blade, emblem: 'uplink', panel: [Color(0xFF3B47C9), Color(0xFF8B5CF6), Color(0xFFEC4899)], rim: [Color(0xFFFFFFFF), Color(0xFFCCD0EE), Color(0xFF6A6EB8)], face: [Color(0xFF2A2E8C), Color(0xFF0A0828)], accent: Color(0xFF5FE3FF), accent2: Color(0xFFFF6AD5), ink: _white, inkEdge: Color(0x660A0640), caps: true, italic: true, heavy: true)),
  // Wings (Matt, 2026-12-02: "detailed cyber angel wings ... different wings and things like solar panels").
  C('Cyber Seraph', 3, sig('cyber-seraph', PlateSig.angel, [Color(0xFF0E2A5A), Color(0xFF1E5AA8), Color(0xFF7FE6FF)], frame: _silver, metal: [Color(0xFFFFFFFF), Color(0xFFC8D2E6), Color(0xFF6A7690)], face: [Color(0xFF5A6A8A), Color(0xFF0A1022)], accent: Color(0xFF3DDCFF), accent2: Color(0xFFE6FBFF), body: PlateBody.capsule, shader: PlateShader.sheen)),
  C('Fallen Protocol', 3, sig('fallen-protocol', PlateSig.angel, [Color(0xFF0A0A0E), Color(0xFF2A0A12), Color(0xFFFF2E4D)], frame: _black3, metal: [Color(0xFF6A6E7A), Color(0xFF2A2C34), Color(0xFF0A0A0E)], face: [Color(0xFF1A1A20), Color(0xFF050506)], accent: Color(0xFFFF2E4D), accent2: Color(0xFFFFB3BE), body: PlateBody.blade, pattern: PanelPattern.carbon)),
  C('Archangel', 3, sig('archangel', PlateSig.angel, [Color(0xFFFFF6DC), Color(0xFFF2D58A)], frame: _gold, metal: [Color(0xFFFFFDF2), Color(0xFFF2E2B0), Color(0xFFA88A3A)], face: [Color(0xFFC8A860), Color(0xFF5A4012)], accent: Color(0xFFFFC94D), accent2: Color(0xFFFFFFFF), ink: Color(0xFF3A2606), inkEdge: Color(0x99FFFFFF), body: PlateBody.banner, fx: [PlateFx.sparkles])),
  C('Solar Array', 3, sig('solar-array', PlateSig.solar, [Color(0xFF0A1A4A), Color(0xFF1E3AA8), Color(0xFF7FB8FF)], frame: _gold, metal: _gold, accent: Color(0xFF2E5BD6), accent2: Color(0xFF9EC2FF), body: PlateBody.notch, shader: PlateShader.warp)),
  C('Lightwing', 3, sig('lightwing', PlateSig.holo, [Color(0xFF07041A), Color(0xFF4DB3FF), Color(0xFFB45CFF)], frame: _dark, accent: Color(0xFF4DD2FF), accent2: Color(0xFFE6FBFF), body: PlateBody.capsule, shader: PlateShader.aurora)),
  C('Seraphim Code', 3, sig('seraphim-code', PlateSig.holo, [Color(0xFF1A0612), Color(0xFFFF4DB3), Color(0xFFFFE6F4)], frame: _dark, accent: Color(0xFFFF4DD2), accent2: Color(0xFFFFE6F8), body: PlateBody.blade, trim: PlateTrim.bare, shader: PlateShader.holo, fx: [PlateFx.sparkles])),
  // Signatures (Matt, 2026-12-02: "please go back to the original inspiration images"): a sculpted piece at the
  // plate's left, the plate framed and glossed.
  C('Solar Flare', 3, sig('solar-flare', PlateSig.yoke, [Color(0xFFFF6A1A), Color(0xFFFF2E8A), Color(0xFFFFE066)], frame: [Color(0xFFFFE0A8), Color(0xFFFF6A3D), Color(0xFF8C1A2A)], metal: _gold, face: [Color(0xFF5A1A0A), Color(0xFF200604)], accent: Color(0xFFFFB13D), accent2: Color(0xFFFFF3C4), glyph: PlateGlyph.sparkle, body: PlateBody.blade, trim: PlateTrim.line, shader: PlateShader.sunburst)),
  C('Starlight', 3, sig('starlight', PlateSig.yoke, [Color(0xFF020414), Color(0xFF4D7BFF), Color(0xFFFFE6F4)], frame: _dark, face: [Color(0xFF14246B), Color(0xFF040820)], accent: Color(0xFF9AB8FF), accent2: Color(0xFFFFFFFF), glyph: PlateGlyph.star, body: PlateBody.chevron, trim: PlateTrim.segments, shader: PlateShader.galaxy, fx: [PlateFx.stars])),
  C('Orbital Station', 3, sig('orbital-station', PlateSig.solar, [Color(0xFF07041A), Color(0xFF2E5BD6), Color(0xFFFFB3E6)], frame: _silver, metal: _silver, accent: Color(0xFF1E3AA8), accent2: Color(0xFF9EC2FF), body: PlateBody.notch, trim: PlateTrim.segments, shader: PlateShader.nebula, fx: [PlateFx.stars])),
  // Fairy and light wings (Matt, 2026-12-02: "I really like the one with the fairy wings"; Lightwing, "So far this is
  // my favorite"), many on angular plates with only part of a frame.
  C('Pixie', 3, sig('pixie', PlateSig.fairy, [Color(0xFF1A0B2E), Color(0xFF8B3DFF), Color(0xFFFF8AD8)], frame: _dark, accent: Color(0xFFFF8AD8), accent2: Color(0xFFFFE6F8), third: Color(0xFF8AD8FF), body: PlateBody.blade, trim: PlateTrim.bare, shader: PlateShader.holo)),
  C('Sprite', 3, sig('sprite', PlateSig.fairy, [Color(0xFF041A1A), Color(0xFF0E6E5A), Color(0xFF7DFFD6)], frame: _dark, accent: Color(0xFF3DFFC8), accent2: Color(0xFFE6FFF6), third: Color(0xFFB8FF5A), body: PlateBody.notch, trim: PlateTrim.line, shader: PlateShader.aurora)),
  C('Midnight Moth', 3, sig('midnight-moth', PlateSig.fairy, [Color(0xFF0E0820), Color(0xFF2A1450), Color(0xFF4A2380)], frame: _dark, accent: Color(0xFFFF8A3D), accent2: Color(0xFFFFE0A8), third: Color(0xFF8B3DFF), body: PlateBody.wedge, trim: PlateTrim.rails)),
  C('Lumen', 3, sig('lumen', PlateSig.fairy, [Color(0xFFF4F0FF), Color(0xFFDCE6FF)], frame: _silver, accent: Color(0xFFB8C6FF), accent2: Color(0xFFFFFFFF), third: Color(0xFFFFD6F0), ink: Color(0xFF1E2246), inkEdge: Color(0x99FFFFFF), body: PlateBody.blade, trim: PlateTrim.line, shader: PlateShader.sheen)),
  C('Neon Dragonfly', 3, sig('neon-dragonfly', PlateSig.dragonfly, [Color(0xFF14062E), Color(0xFFFF2EA6), Color(0xFF2FE3FF)], frame: _dark, accent: Color(0xFFFF4DD2), accent2: Color(0xFF9AF0FF), body: PlateBody.chevron, trim: PlateTrim.segments, shader: PlateShader.plasma)),
  C('Voidwing', 3, sig('voidwing', PlateSig.holo, [Color(0xFF07041A), Color(0xFF6A0DAD), Color(0xFFFF4DD2)], frame: _dark, accent: Color(0xFFB45CFF), accent2: Color(0xFFFFD6F8), body: PlateBody.wedge, trim: PlateTrim.line, shader: PlateShader.nebula, fx: [PlateFx.stars])),
];
