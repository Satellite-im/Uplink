part of 'name_tags.dart';

/// Signature nameplates (Matt, 2026-12-02, after a set of plates drawn as things: "These all look incredibly childish
/// and miss the point, please go back to the original inspiration images"; those were a game's competitive
/// signatures). The plate's left end is a sculpted piece of its own, polished metal and glass with a mark set in it
/// (rank bars, a chevron, a V), and the plate runs out of it framed, glossed and leaning; the higher ones have speed
/// lines, pixels breaking off or lightning round them. Every piece is drawn from code, so it is sharp at any size and
/// the plate fits any name.
enum PlateSig {
  /// A chrome sleeve round the plate's left end, pointed at its left, its dark recess holding rank bars or a mark.
  sleeve,

  /// A chrome ring medallion on a fork that grips the plate's top and foot, see-through hex-patterned wings fanned
  /// behind it.
  yoke,

  /// A metal drum capping the plate's left end, ridged at its edge, its mark engraved, streaks trailing behind it.
  drum,

  /// Swept chrome feathers above and below a jewel.
  wings,

  /// Two chrome chevrons pointing on, the plate's left end notched to follow them.
  chevrons,

  /// Crystal shards bursting from behind the plate's pointed left end.
  shards,

  /// A lit planet with a thin ring tilted round it, the ring passing over the plate.
  orbit,

  /// A glowing core in a chrome hexagon.
  core,

  /// A dark disc in a blazing corona, a point of light on its rim.
  eclipse,

  /// The showcase, Uplink's own (Matt, 2026-12-02: "one really high quality one ... for now just use placeholder
  /// parts", then "make the one that's like overwatch distinctly ours ... it's too literal of a clone"): Uplink's mark
  /// in a chrome hexagon, signal arcs broadcasting from it, rails clamping the plate with a signal meter lit on the top
  /// one, and a recording's waveform running behind the name in Uplink's indigo to pink. The mark stands in for art of
  /// its own once the style is settled.
  herald,

  /// Wings (Matt, 2026-12-02: "make some that are detailed cyber angel wings ... a few different iterations with
  /// different wings and things like solar panels"), fanned up and down from a glowing hub at the plate's left end:
  /// chrome feathers with lit leading edges, circuit traces and see-through tips; solar arrays of cells in gold frames;
  /// a mech's blades, vented; wings of light, hex-patterned.
  angel,
  solar,
  blades,
  holo,

  /// Fairy wings (Matt, 2026-12-02: "I really like the one with the fairy wings"): rounded lobes of iridescent light,
  /// veined, with dust about them; and a dragonfly's, long and slim, netted, a dark spot near each tip.
  fairy,
  dragonfly,

  /// Left-hand artifacts (Matt, 2026-12-02: "Generate 40 more uniquely different high detail left hand objects"), each
  /// a thing of its own at the plate's left (name_tag_artifacts.dart). Fantasy: a sigil, a seer's orb, a dragon's eye,
  /// ram's horns, a skull, a rose, an hourglass, a lantern, a grail, a phoenix quill, an oni mask, a lotus, a crescent.
  rune,
  orb,
  dragoneye,
  horns,
  skull,
  rose,
  hourglass,
  lantern,
  chalice,
  quill,
  oni,
  lotus,
  crescent,

  /// Cybernetic: a helmet's visor, a chip, a bionic eye, a targeting reticle, a hazard tag, a power cell, a drone, DNA,
  /// a glitching cube, a radar scope, gears.
  visor,
  chip,
  optic,
  reticle,
  hazard,
  cell,
  drone,
  helix,
  cube,
  radar,
  gears,

  /// Space: a comet, an engine firing, a ring station, a constellation, a wormhole, an armillary sphere, a pulsar, an
  /// asteroid, a galaxy, a radio dish, a star gate.
  comet,
  thruster,
  station,
  constellation,
  wormhole,
  astrolabe,
  pulsar,
  asteroid,
  galaxy,
  dish,
  gate,

  /// A game's loot: a gem in its beam, a twenty-sided die, a potion, a coin, a trophy.
  loot,
  d20,
  potion,
  coin,
  trophy,
}

/// How much of a signature plate's frame is drawn (Matt, 2026-12-02: "make some of the actual plates not contain full
/// borders and be more angular"): all round it; rails along its top and foot only, its ends open; one bright line
/// along its top and a bar under its end; a frame broken into segments, as a display's; none.
///
/// The later ones (2026-12-02, round the Moonfae, Glasswing and Prismatic pieces), drawn by name_tag_frames.dart:
/// brackets at its corners and round its right end; a fine line inset inside a hairline edge; scrollwork along its top
/// and foot curling at its end; a glass slab, the panel see-through, a lit rim and its thickness under it; a gauge's
/// ticks along its top and its end framed; an edge in a spectrum's colours; no frame, a sweeping stroke under it; a
/// frame along its top and round its end only. And the Uplink frame (Matt, 2026-12-02: "the frame decorations from the
/// original uplink frame"), the showcase's (Uplink Signal) round any piece: a line along the plate's top and a bar
/// under its end in a nebula's deep violet and magenta, see-through and fading in parts, and silver rails clamping the
/// plate from the piece.
enum PlateTrim { full, rails, line, segments, bare, corners, inset, filigree, glass, ticks, spectrum, swoosh, half, uplink }

/// How much room a signature piece takes at the plate's left, where the plate's body begins under it, and where the
/// name begins, in plate heights; for a plate that levels up ([NameplateStyle.level]), its level's ([levelGeometry]).
({double room, double body, double text}) sigGeometry(PlateSig g, {int level = 0}) {
  if (level > 0) {
    final l = levelGeometry(level);
    return (room: l.room, body: l.body, text: l.text);
  }
  return _sigGeometry(g);
}

({double room, double body, double text}) _sigGeometry(PlateSig g) => switch (g) {
      PlateSig.sleeve => (room: 1.1, body: 0.75, text: 1.22),
      PlateSig.yoke => (room: 2.3, body: 1.3, text: 2.4),
      PlateSig.drum => (room: 1.02, body: 0.7, text: 1.16),
      PlateSig.wings => (room: 1.42, body: 1.0, text: 1.52),
      PlateSig.chevrons => (room: 0.95, body: 0.61, text: 1.2),
      PlateSig.shards => (room: 1.1, body: 0.95, text: 1.36),
      PlateSig.orbit => (room: 1.62, body: 0.95, text: 1.74),
      PlateSig.core => (room: 1.28, body: 0.85, text: 1.4),
      PlateSig.eclipse => (room: 1.22, body: 0.8, text: 1.34),
      PlateSig.herald => (room: 2.2, body: 1.4, text: 2.5),
      PlateSig.angel || PlateSig.solar || PlateSig.blades || PlateSig.holo || PlateSig.fairy || PlateSig.dragonfly => (room: 2.3, body: 1.85, text: 2.42),
      _ => (room: 1.42, body: 1.0, text: 1.52),
    };

/// A signature plate's outline over [r]: its body's own, its left end notched (behind chevrons) or pointed (shards).
Path sigOutline(NameplateStyle s, Rect r) {
  final base = bodyOutline(s.body, r);
  final h = r.height, l = r.left, cy = r.center.dy;
  switch (s.sig) {
    case PlateSig.chevrons:
      return Path.combine(PathOperation.difference, base, Path()
        ..moveTo(l - 1, r.top - 1)
        ..lineTo(l + h * 0.36, cy)
        ..lineTo(l - 1, r.bottom + 1)
        ..close());
    case PlateSig.shards:
      return Path.combine(PathOperation.difference, base, Path()
        ..moveTo(l - 1, r.top - 1)
        ..lineTo(l + h * 0.34, r.top - 1)
        ..lineTo(l, cy)
        ..lineTo(l + h * 0.34, r.bottom + 1)
        ..lineTo(l - 1, r.bottom + 1)
        ..close());
    default:
      return base;
  }
}

extension _SigPainting on _InlinePainter {
  /// A signature plate across [size]: what is behind the plate, the plate, then its piece over the plate's left end.
  void _paintSig(Canvas canvas, Size size) {
    final level = s.level;
    final g = sigGeometry(s.sig!, level: level);
    final h = plate, cy = size.height / 2;
    final body = Rect.fromLTRB(g.body * h, cy - h / 2, size.width - right, cy + h / 2);
    // A levelled plate with no piece yet (levels 1 and 2) has its left end shaped as its right is.
    final bare = level == 1 || level == 2;
    final outline = bare ? bodyOutline(s.body, body, closed: true) : sigOutline(s, body);
    final piece = Rect.fromLTRB(0, cy - h * 0.6, g.room * h, cy + h * 0.6);
    final rnd = math.Random(s.id.hashCode);
    final k = _Sig(canvas, s, h, cy, g.room * h, body,
        emblem: _emblem, panelFor: _shaderPaint, pattern: (r) => _pattern(canvas, r, math.Random(s.id.hashCode)), t: motion, root: level > 0 ? levelGeometry(level).root * h : null);
    for (final x in s.fx) {
      _behind(canvas, x, body, piece, outline, rnd);
    }
    // The piece's wings from level 4; its core from level 3; the rails clamping the plate from level 2 (or with the
    // Uplink frame, on a plate that doesn't level).
    if (level == 0 || level >= 4) k.behind();
    if (s.sig == PlateSig.herald) {
      k.heraldBody(outline);
    } else if (s.trim != PlateTrim.full) {
      k.trimmed(outline);
    } else {
      _paintBody(canvas, body, outline, false, rnd, panelFor: _shaderPaint, shape: (r) => sigOutline(s, r));
    }
    if (level == 0 ? s.trim == PlateTrim.uplink : level >= 2) k.rails();
    if (level == 0 || level >= 3) k.front();
    for (final x in s.fx) {
      _front(canvas, x, body, piece, rnd);
    }
  }
}

const _sigEdge = Color(0xF00A0812);

/// Draws a signature piece: [room] wide at the left of a plate [h] high centred on [cy], the plate's body [body].
class _Sig {
  _Sig(this.c, this.s, this.h, this.cy, this.room, this.body, {required this.emblem, required this.panelFor, required this.pattern, this.t, this.root});
  final Canvas c;
  final NameplateStyle s;
  final double h, cy, room;
  final Rect body;

  /// The time a moving plate is drawn at ([NameplatePainter.motion]); null for a still one.
  final double? t;

  /// Where the piece's middle is from the left, where it isn't the wings' own place (a levelled plate's, [levelGeometry]).
  final double? root;

  /// The plate's emblem drawn into a box, its moving panel's paint for a box (null for none), and its pattern over one.
  final void Function(Canvas, Rect) emblem;
  final Paint? Function(Rect) panelFor;
  final void Function(Rect) pattern;

  double get edge => math.max(1.1, h * 0.07);
  Color get a => s.accent;
  Color get a2 => s.accent2 ?? Color.lerp(s.accent, const Color(0xFFFFFFFF), 0.55)!;
  static const _white = Color(0xFFFFFFFF), _black = Color(0xFF000000);

  void behind() {
    switch (s.sig!) {
      case PlateSig.yoke:
        _leaves();
      case PlateSig.drum:
        _streaks();
      case PlateSig.shards:
        _shards();
      case PlateSig.eclipse:
        _corona();
      case PlateSig.herald:
        _heraldBack();
      case PlateSig.angel || PlateSig.solar || PlateSig.blades || PlateSig.holo:
        _wings();
      case PlateSig.fairy:
        _fairy();
      case PlateSig.dragonfly:
        _dragonfly();
      default:
        artifactBehind();
    }
  }

  void front() {
    switch (s.sig!) {
      case PlateSig.sleeve:
        _sleeve();
      case PlateSig.yoke:
        _medallion();
      case PlateSig.drum:
        _drum();
      case PlateSig.wings:
        _feathers();
      case PlateSig.chevrons:
        _chevrons();
      case PlateSig.shards:
        break;
      case PlateSig.orbit:
        _ring(back: true);
        _planet();
        _ring(back: false);
      case PlateSig.core:
        _core();
      case PlateSig.eclipse:
        _disc();
      case PlateSig.herald:
        _heraldFront();
      case PlateSig.angel || PlateSig.solar || PlateSig.blades || PlateSig.holo:
        _hub();
      case PlateSig.fairy || PlateSig.dragonfly:
        _orb();
      default:
        artifact();
    }
  }

  // ---- The materials.

  /// Polished metal in [m] (light, mid, dark), the piece's own ([NameplateStyle.rim]) where null: bright above its
  /// horizon, dark just under it, lifting again to its foot.
  Paint chrome(Rect r, {List<Color>? m, bool diagonal = false}) {
    final x = m ?? s.rim;
    return Paint()
      ..shader = LinearGradient(
        begin: diagonal ? Alignment.topLeft : Alignment.topCenter,
        end: diagonal ? Alignment.bottomRight : Alignment.bottomCenter,
        colors: [Color.lerp(x.first, _white, 0.6)!, x.first, x[1], x.last, x[1]],
        stops: const [0, 0.3, 0.5, 0.54, 1],
      ).createShader(r);
  }

  /// A part: its dark edge, then its fill.
  void part(Path p, Paint fill, {double? stroke}) {
    c.drawPath(p, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke ?? edge
      ..strokeJoin = StrokeJoin.round
      ..color = _sigEdge);
    c.drawPath(p, fill);
  }

  /// Light caught along the top of [p] (the upper [share] of [r]).
  void catchLight(Path p, Rect r, {double share = 0.4}) {
    c.save();
    c.clipRect(Rect.fromLTRB(r.left - h, r.top - h, r.right + h, r.top + r.height * share));
    c.drawPath(p, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, h * 0.035)
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xD9FFFFFF));
    c.restore();
  }

  Paint glow(Color col, double blur) => Paint()
    ..color = col
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);

  void shadow(Path p) => c.drawPath(p.shift(Offset(0, h * 0.07)), Paint()
    ..color = const Color(0x80000000)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.07));

  /// The piece's mark ([NameplateStyle.glyph], [NameplateStyle.pips] bars for a rank's) at [at] in a square of [k]:
  /// in [fill] with a dark edge and a glow in [glowIn], or [engraved], dark with a lit edge under it.
  void mark(Offset at, double k, Paint fill, {bool engraved = false, Color? glowIn}) {
    final m = glyphPath(s.glyph, at, k, pips: s.pips, tall: k * 0.78);
    if (m == null) return;
    if (engraved) {
      c.drawPath(m.shift(Offset(0, h * 0.035)), Paint()..color = const Color(0x99FFFFFF));
      c.drawPath(m, fill);
      return;
    }
    if (glowIn != null) c.drawPath(m, glow(glowIn, h * 0.08));
    c.drawPath(m, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, h * 0.05)
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xD9000000));
    c.drawPath(m, fill);
  }

  /// What a bright mark is filled with: white, warming to the second accent at its foot.
  Paint brightInk(Rect r) => Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_white, Color.lerp(_white, a2, 0.55)!]).createShader(r);

  /// A dark recess set in metal: the face's colours tinted with the accent, its top in shadow, a lit lip at its foot.
  void recess(Path p, Rect r) {
    part(p, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(s.face.first, a, 0.22)!, s.face.last]).createShader(r), stroke: math.max(0.8, h * 0.045));
    c.save();
    c.clipPath(p);
    c.drawPath(p.shift(Offset(0, h * 0.06)), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.07
      ..color = const Color(0x73000000));
    c.restore();
    c.save();
    c.clipRect(Rect.fromLTRB(r.left - h, r.bottom - r.height * 0.3, r.right + h, r.bottom + h));
    c.drawPath(p, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, h * 0.025)
      ..color = a2.withValues(alpha: 0.6));
    c.restore();
  }

  /// A grid of hexagons [k] across their points over [r], in [col].
  void hexes(Rect r, double k, Color col) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.5, h * 0.02)
      ..color = col;
    final w = k * math.sqrt(3);
    var row = 0;
    for (var y = r.top - k; y < r.bottom + k; y += k * 1.5, row++) {
      for (var x = r.left - w + (row.isOdd ? w / 2 : 0); x < r.right + w; x += w) {
        final hex = Path();
        for (var i = 0; i < 6; i++) {
          final t = math.pi / 6 + i * math.pi / 3;
          final pt = Offset(x + k * math.cos(t), y + k * math.sin(t));
          i == 0 ? hex.moveTo(pt.dx, pt.dy) : hex.lineTo(pt.dx, pt.dy);
        }
        c.drawPath(hex..close(), p);
      }
    }
  }

  /// Little points of light scattered over [r]; on a moving plate each twinkles and bobs at a pace of its own.
  void specks(Rect r, int n, int salt) {
    final rnd = math.Random(s.id.hashCode ^ salt);
    final t = this.t;
    for (var i = 0; i < n; i++) {
      var p = Offset(r.left + rnd.nextDouble() * r.width, r.top + rnd.nextDouble() * r.height);
      var k = h * (0.02 + rnd.nextDouble() * 0.03);
      var shine = 0.55;
      if (t != null) {
        final own = math.Random(salt * 31 + i);
        final beat = 0.5 + 0.5 * plateWave(t, 2 + own.nextInt(4), own.nextDouble() * math.pi * 2);
        k *= 0.6 + 0.5 * beat;
        shine = 0.2 + 0.5 * beat;
        p = p.translate(0, h * 0.05 * plateWave(t, 1 + own.nextInt(2), own.nextDouble() * math.pi * 2));
      }
      c.drawCircle(p, k * 2.4, glow(a.withValues(alpha: shine), k * 1.6));
      c.drawCircle(p, k, Paint()..color = Color.lerp(a2, _white, 0.5)!);
    }
  }

  /// A band of light run across what is clipped, out from [from] toward [to] in the first part of each [k]th of a
  /// loop and gone the rest: the glint off a moving wing. In the spectrum's colours where [spectrum], white otherwise.
  void glint(Offset from, Offset to, int k, {bool spectrum = false, double offset = 0}) {
    final t = this.t;
    if (t == null) return;
    final u = ((t / plateLoop * k + offset) % 1.0) * 2.2 - 0.4;
    if (u < -0.2 || u > 1.2) return;
    final at = Offset.lerp(from, to, u)!, dir = to - from;
    final along = dir / dir.distance, w = h * 0.32;
    final band = Rect.fromCenter(center: at, width: w * 2, height: w * 2);
    final colors = spectrum
        ? const [Color(0x00FFFFFF), Color(0x4D5FE3FF), Color(0x59FFFFFF), Color(0x4DFF6AD5), Color(0x40FFE94D), Color(0x00FFFFFF)]
        : const [Color(0x00FFFFFF), Color(0x26FFFFFF), Color(0x66FFFFFF), Color(0x26FFFFFF), Color(0x00FFFFFF)];
    c.drawRect(
      Rect.fromCenter(center: at, width: h * 6, height: h * 6),
      Paint()..shader = LinearGradient(begin: Alignment(-along.dx, -along.dy), end: Alignment(along.dx, along.dy), colors: colors).createShader(band),
    );
  }

  // ---- The pieces.

  void _sleeve() {
    final t = cy - h * 0.6, b = cy + h * 0.6, l = room, lean = h * 0.2, tip = h * 0.36, span = b - t;
    final outer = Path()
      ..moveTo(0, cy)
      ..lineTo(tip, t)
      ..lineTo(l, t)
      ..lineTo(l - lean, b)
      ..lineTo(tip, b)
      ..close();
    final box = Rect.fromLTRB(0, t, l, b);
    shadow(outer);
    part(outer, chrome(box));
    catchLight(outer, box);
    // The recess, its right side leaning with the sleeve's.
    final i = h * 0.15;
    final rightTop = l - lean * (i / span) - i * 0.85, rightFoot = l - lean * ((span - i) / span) - i * 0.85;
    final inner = Path()
      ..moveTo(i * 1.55, cy)
      ..lineTo(tip + i * 0.5, t + i)
      ..lineTo(rightTop, t + i)
      ..lineTo(rightFoot, b - i)
      ..lineTo(tip + i * 0.5, b - i)
      ..close();
    final ir = Rect.fromLTRB(i * 1.55, t + i, rightTop, b - i);
    recess(inner, ir);
    mark(Offset((i * 1.55 + (rightTop + rightFoot) / 2) / 2 + h * 0.02, cy), h * 0.6, brightInk(ir), glowIn: a.withValues(alpha: 0.55));
  }

  // The medallion's centre and radius, for the yoke.
  double get _mx => h * 1.3;
  double get _mr => h * 0.6;

  void _leaves() {
    final base = Offset(_mx - h * 0.15, cy);
    for (final (deg, len, w, bulge) in [(208.0, 1.14, 0.4, 1.0), (152.0, 1.14, 0.4, -1.0), (180.0, 1.0, 0.32, 1.0)]) {
      final l = len * h, ww = w * h;
      final leaf = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(l * 0.42, bulge * ww, l, 0)
        ..quadraticBezierTo(l * 0.5, -bulge * ww * 0.5, 0, 0)
        ..close();
      final lr = Rect.fromLTRB(0, -ww, l, ww);
      c.save();
      c.translate(base.dx, base.dy);
      c.rotate(deg * math.pi / 180);
      c.drawPath(leaf, glow(a.withValues(alpha: 0.5), h * 0.14));
      c.drawPath(leaf, Paint()..shader = LinearGradient(colors: [a.withValues(alpha: 0.95), a2.withValues(alpha: 0.55), a2.withValues(alpha: 0.12)], stops: const [0, 0.6, 1]).createShader(lr));
      c.save();
      c.clipPath(leaf);
      hexes(lr, h * 0.1, const Color(0x47FFFFFF));
      c.restore();
      c.drawPath(leaf, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.7, h * 0.03)
        ..color = a2.withValues(alpha: 0.9));
      c.restore();
    }
    specks(Rect.fromLTRB(0, cy - h * 0.55, h * 0.75, cy + h * 0.55), 6, 7);
  }

  void _medallion() {
    final cx = _mx, r = _mr, ctr = Offset(cx, cy);
    // The fork: two chrome arms out of the ring's right side, gripping the plate's top and foot.
    for (final d in [-1.0, 1.0]) {
      final y = d < 0 ? body.top : body.bottom;
      final arm = Path()
        ..moveTo(cx + r * 0.3, cy + d * r * 0.95)
        ..lineTo(cx + r + h * 0.4, y + d * h * 0.03)
        ..lineTo(cx + r + h * 0.1, y - d * h * 0.19)
        ..lineTo(cx + r * 0.8, cy + d * r * 0.2)
        ..close();
      final ar = Rect.fromLTRB(cx, cy - r * 1.1, cx + r + h * 0.45, cy + r * 1.1);
      shadow(arm);
      part(arm, chrome(ar));
      catchLight(arm, ar, share: 0.3);
    }
    // The ring, a groove in it, the accent's light round the face, and the face.
    final ring = Rect.fromCircle(center: ctr, radius: r);
    final disc = Path()..addOval(ring);
    shadow(disc);
    part(disc, chrome(ring, diagonal: true));
    c.drawCircle(ctr, r * 0.86, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, h * 0.03)
      ..color = const Color(0x59000000));
    c.drawCircle(ctr, r * 0.72, glow(a.withValues(alpha: 0.95), h * 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.08);
    final face = Rect.fromCircle(center: ctr, radius: r * 0.68);
    c.drawOval(face, Paint()..shader = RadialGradient(center: const Alignment(-0.3, -0.4), radius: 1.0, colors: [Color.lerp(s.face.first, a, 0.45)!, s.face.first, s.face.last]).createShader(face));
    c.save();
    c.clipPath(Path()..addOval(face));
    hexes(face, h * 0.09, a.withValues(alpha: 0.18));
    c.restore();
    c.drawOval(face, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, h * 0.035)
      ..color = a2);
    mark(ctr, r * 1.1, brightInk(face), glowIn: a.withValues(alpha: 0.85));
    // Light caught on the rim's upper left.
    c.drawArc(Rect.fromCircle(center: ctr, radius: r * 0.93), math.pi * 1.02, math.pi * 0.5, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, h * 0.04)
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xCCFFFFFF));
  }

  void _streaks() {
    final x0 = h * 0.55, len = math.min(h * 5.5, (body.right - x0) * 0.8);
    for (final (y, w, l, al) in [(body.top - h * 0.03, 0.12, 1.0, 1.0), (body.bottom + h * 0.03, 0.12, 0.82, 1.0), (body.top - h * 0.24, 0.055, 0.55, 0.75), (body.bottom + h * 0.24, 0.055, 0.42, 0.75)]) {
      final x1 = x0 + len * l;
      final p = Path()
        ..moveTo(x0, y - w * h)
        ..quadraticBezierTo((x0 + x1) / 2, y - w * h * 0.4, x1, y)
        ..quadraticBezierTo((x0 + x1) / 2, y + w * h * 0.4, x0, y + w * h)
        ..close();
      final r = Rect.fromLTRB(x0, y - w * h, x1, y + w * h);
      c.drawPath(p, glow(a.withValues(alpha: 0.55 * al), h * 0.1));
      c.drawPath(p, Paint()..shader = LinearGradient(colors: [a2.withValues(alpha: al), a.withValues(alpha: 0.85 * al), a.withValues(alpha: 0)], stops: const [0, 0.4, 1]).createShader(r));
    }
  }

  void _drum() {
    final box = Rect.fromLTRB(h * 0.04, cy - h * 0.54, room, cy + h * 0.54);
    final shape = Path()..addRRect(RRect.fromRectAndRadius(box, Radius.circular(h * 0.24)));
    shadow(shape);
    part(shape, chrome(box));
    // Ridges round its left end, as a dial's edge.
    c.save();
    c.clipPath(shape);
    for (var i = 0; i < 4; i++) {
      final x = box.left + h * (0.1 + i * 0.075);
      c.drawLine(Offset(x, box.top), Offset(x, box.bottom), Paint()
        ..strokeWidth = math.max(0.6, h * 0.03)
        ..color = const Color(0x66000000));
      c.drawLine(Offset(x + h * 0.03, box.top), Offset(x + h * 0.03, box.bottom), Paint()
        ..strokeWidth = math.max(0.5, h * 0.02)
        ..color = const Color(0x80FFFFFF));
    }
    c.restore();
    catchLight(shape, box);
    mark(Offset(box.left + h * 0.68, cy), h * 0.64, Paint()..color = Color.lerp(s.rim.last, _black, 0.55)!, engraved: true);
  }

  void _feathers() {
    final hub = Offset(room - h * 0.38, cy);
    for (final d in [-1.0, 1.0]) {
      for (var i = 0; i < 3; i++) {
        final len = h * (1.0 - i * 0.2), w = h * (0.24 - i * 0.02);
        final deg = 180 - d * (18.0 + i * 16);
        final y = -d;
        final feather = Path()
          ..moveTo(0, -w * 0.5 * y)
          ..lineTo(len * 0.8, -w * 0.5 * y)
          ..lineTo(len, w * 0.1 * y)
          ..lineTo(len * 0.7, w * 0.5 * y)
          ..lineTo(0, w * 0.5 * y)
          ..close();
        final fr = Rect.fromLTRB(0, -w * 0.5, len, w * 0.5);
        c.save();
        c.translate(hub.dx - h * 0.1, hub.dy);
        c.rotate(deg * math.pi / 180);
        shadow(feather);
        part(feather, chrome(fr));
        c.drawLine(Offset(len * 0.12, 0), Offset(len * 0.78, 0), Paint()
          ..strokeWidth = math.max(0.6, h * 0.035)
          ..strokeCap = StrokeCap.round
          ..color = a);
        c.restore();
      }
    }
    // The jewel: a diamond of chrome round a cut stone.
    final gem = Path()
      ..moveTo(hub.dx, cy - h * 0.5)
      ..lineTo(hub.dx + h * 0.36, cy)
      ..lineTo(hub.dx, cy + h * 0.5)
      ..lineTo(hub.dx - h * 0.36, cy)
      ..close();
    final gr = Rect.fromLTRB(hub.dx - h * 0.36, cy - h * 0.5, hub.dx + h * 0.36, cy + h * 0.5);
    shadow(gem);
    part(gem, chrome(gr));
    catchLight(gem, gr);
    final st = Path()
      ..moveTo(hub.dx, cy - h * 0.32)
      ..lineTo(hub.dx + h * 0.22, cy)
      ..lineTo(hub.dx, cy + h * 0.32)
      ..lineTo(hub.dx - h * 0.22, cy)
      ..close();
    c.drawPath(st, glow(a.withValues(alpha: 0.8), h * 0.08));
    part(st, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(a2, _white, 0.5)!, a, Color.lerp(a, _black, 0.5)!]).createShader(gr), stroke: math.max(0.7, h * 0.04));
    c.drawPath(Path()
      ..moveTo(hub.dx, cy - h * 0.32)
      ..lineTo(hub.dx - h * 0.22, cy)
      ..lineTo(hub.dx, cy)
      ..close(), Paint()..color = const Color(0x59FFFFFF));
    c.drawPath(Path()
      ..moveTo(hub.dx, cy + h * 0.32)
      ..lineTo(hub.dx + h * 0.22, cy)
      ..lineTo(hub.dx, cy)
      ..close(), Paint()..color = const Color(0x40000000));
  }

  void _chevrons() {
    final t = cy - h * 0.56, b = cy + h * 0.56, depth = h * 0.4, thick = h * 0.21;
    for (var i = 0; i < 2; i++) {
      final x0 = i * h * 0.3;
      final p = Path()
        ..moveTo(x0, t)
        ..lineTo(x0 + thick, t)
        ..lineTo(x0 + thick + depth, cy)
        ..lineTo(x0 + thick, b)
        ..lineTo(x0, b)
        ..lineTo(x0 + depth, cy)
        ..close();
      final r = Rect.fromLTRB(x0, t, x0 + thick + depth, b);
      shadow(p);
      part(p, chrome(r));
      catchLight(p, r, share: 0.3);
      // A line of the accent's light down its middle.
      final mid = Path()
        ..moveTo(x0 + thick * 0.5, t + h * 0.08)
        ..lineTo(x0 + thick * 0.5 + depth, cy)
        ..lineTo(x0 + thick * 0.5, b - h * 0.08);
      c.drawPath(mid, glow(a.withValues(alpha: 0.8), h * 0.06)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.06);
      c.drawPath(mid, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, h * 0.03)
        ..strokeJoin = StrokeJoin.round
        ..color = a2);
    }
  }

  void _shards() {
    final base = Offset(body.left + h * 0.22, cy);
    c.drawCircle(base.translate(-h * 0.55, 0), h * 0.5, glow(a.withValues(alpha: 0.5), h * 0.24));
    for (final (deg, l) in [(213.0, 0.82), (147.0, 0.78), (195.0, 1.08), (165.0, 1.0), (180.0, 1.16)]) {
      final len = l * h, w = h * 0.3;
      final whole = Path()
        ..moveTo(0, -w / 2)
        ..lineTo(len * 0.72, -w / 2)
        ..lineTo(len, 0)
        ..lineTo(len * 0.72, w / 2)
        ..lineTo(0, w / 2)
        ..close();
      final top = Path()
        ..moveTo(0, 0)
        ..lineTo(0, -w / 2)
        ..lineTo(len * 0.72, -w / 2)
        ..lineTo(len, 0)
        ..close();
      final r = Rect.fromLTRB(0, -w / 2, len, w / 2);
      c.save();
      c.translate(base.dx, base.dy);
      c.rotate(deg * math.pi / 180);
      part(whole, Paint()..shader = LinearGradient(colors: [Color.lerp(a, _black, 0.5)!, a]).createShader(r));
      c.drawPath(top, Paint()..shader = LinearGradient(colors: [a, Color.lerp(a2, _white, 0.45)!]).createShader(r));
      c.drawLine(Offset.zero, Offset(len, 0), Paint()
        ..strokeWidth = math.max(0.6, h * 0.03)
        ..color = const Color(0xB3FFFFFF));
      c.restore();
    }
  }

  // The planet's centre and radius, for the orbit.
  Offset get _pc => Offset(h * 0.8, cy);
  double get _pr => h * 0.55;

  void _ring({required bool back}) {
    c.save();
    c.translate(_pc.dx, _pc.dy);
    c.rotate(-0.24);
    c.clipRect(back ? Rect.fromLTRB(-h * 2, -h * 2, h * 2, 0) : Rect.fromLTRB(-h * 2, 0, h * 2, h * 2));
    final ov = Rect.fromCenter(center: Offset.zero, width: h * 1.62, height: h * 0.44);
    c.drawOval(ov, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.13
      ..color = _sigEdge);
    c.drawOval(ov, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.08
      ..shader = LinearGradient(colors: [s.rim.first, a2, s.rim.first, s.rim[1]]).createShader(ov));
    c.drawOval(ov, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.5, h * 0.015)
      ..color = const Color(0x66000000));
    c.restore();
  }

  void _planet() {
    final ctr = _pc, r = _pr;
    final box = Rect.fromCircle(center: ctr, radius: r);
    specks(Rect.fromLTRB(0, cy - h * 0.62, h * 0.3, cy + h * 0.62), 3, 5);
    c.drawCircle(ctr, r * 1.06, glow(a2.withValues(alpha: 0.55), h * 0.16));
    final sphere = Path()..addOval(box);
    part(sphere, Paint()..shader = RadialGradient(center: const Alignment(-0.45, -0.5), radius: 1.25, colors: [Color.lerp(a, _white, 0.6)!, a, Color.lerp(a, _black, 0.55)!, const Color(0xFF05040C)], stops: const [0, 0.35, 0.78, 1]).createShader(box));
    // Bands of cloud, tilted with the ring.
    c.save();
    c.clipPath(sphere);
    c.translate(ctr.dx, ctr.dy);
    c.rotate(-0.24);
    for (final (y, t, col) in [(-0.46, 0.1, 0x24FFFFFF), (-0.14, 0.16, 0x2E000000), (0.16, 0.08, 0x1FFFFFFF), (0.36, 0.12, 0x26000000)]) {
      c.drawRect(Rect.fromLTRB(-r * 1.2, y * r, r * 1.2, (y + t) * r), Paint()..color = Color(col));
    }
    c.restore();
    // The lit edge of its air.
    c.drawArc(box.deflate(h * 0.02), math.pi * 0.95, math.pi * 0.75, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, h * 0.045)
      ..strokeCap = StrokeCap.round
      ..color = a2.withValues(alpha: 0.9));
  }

  void _core() {
    final ctr = Offset(room / 2, cy), rr = room / 2;
    Path hexagon(double rad) {
      final p = Path();
      for (var i = 0; i < 6; i++) {
        final t = i * math.pi / 3;
        final pt = Offset(ctr.dx + rad * math.cos(t), ctr.dy + rad * math.sin(t) * 0.92);
        i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      return p..close();
    }

    final box = Rect.fromCircle(center: ctr, radius: rr);
    final outer = hexagon(rr);
    shadow(outer);
    part(outer, chrome(box));
    catchLight(outer, box);
    final inner = hexagon(rr * 0.74);
    recess(inner, box.deflate(rr * 0.26));
    // The core, a ring of energy round it broken in three, and bolts at the housing's corners.
    c.drawCircle(ctr, rr * 0.5, glow(a.withValues(alpha: 0.95), h * 0.16));
    c.drawCircle(ctr, rr * 0.34, Paint()..shader = RadialGradient(colors: [_white, a2, a, a.withValues(alpha: 0)], stops: const [0, 0.3, 0.72, 1]).createShader(Rect.fromCircle(center: ctr, radius: rr * 0.34)));
    for (var i = 0; i < 3; i++) {
      c.drawArc(Rect.fromCircle(center: ctr, radius: rr * 0.52), i * math.pi * 2 / 3 + 0.35, 1.45, false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.7, h * 0.04)
        ..strokeCap = StrokeCap.round
        ..color = a2);
    }
    for (var i = 1; i < 6; i += 3) {
      for (final j in [i, i + 1]) {
        final t = j * math.pi / 3;
        final p = Offset(ctr.dx + rr * 0.87 * math.cos(t), ctr.dy + rr * 0.87 * math.sin(t) * 0.92);
        c.drawCircle(p, h * 0.045, Paint()..color = _sigEdge);
        c.drawCircle(p, h * 0.03, Paint()..color = s.rim.first);
      }
    }
  }

  // The eclipse's centre and radius.
  Offset get _ec => Offset(h * 0.72, cy);
  double get _er => h * 0.44;

  void _corona() {
    final ctr = _ec, r = _er;
    c.drawCircle(ctr, r * 1.2, glow(a.withValues(alpha: 0.85), h * 0.2));
    final rnd = math.Random(s.id.hashCode ^ 11);
    for (var i = 0; i < 14; i++) {
      final t = i * math.pi * 2 / 14 + rnd.nextDouble() * 0.2;
      final l = r * (1.3 + rnd.nextDouble() * 0.32);
      Offset at(double d, double ang) => ctr + Offset(math.cos(ang), math.sin(ang)) * d;
      final ray = Path()
        ..moveTo(at(r * 0.9, t - 0.13).dx, at(r * 0.9, t - 0.13).dy)
        ..lineTo(at(l, t).dx, at(l, t).dy)
        ..lineTo(at(r * 0.9, t + 0.13).dx, at(r * 0.9, t + 0.13).dy)
        ..close();
      c.drawPath(ray, glow(a2.withValues(alpha: 0.75), h * 0.03));
    }
  }

  void _disc() {
    final ctr = _ec, r = _er;
    c.drawCircle(ctr, r, glow(a2, h * 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.1);
    c.drawCircle(ctr, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.05
      ..color = Color.lerp(a2, _white, 0.6)!);
    final disc = Rect.fromCircle(center: ctr, radius: r * 0.96);
    c.drawOval(disc, Paint()..shader = RadialGradient(center: const Alignment(0.35, 0.4), colors: [Color.lerp(const Color(0xFF15131F), a, 0.12)!, const Color(0xFF020205)]).createShader(disc));
    // The point of light where the last of the sun shows.
    final d = ctr + Offset(math.cos(-0.8), math.sin(-0.8)) * r;
    c.drawCircle(d, h * 0.14, glow(const Color(0xE6FFFFFF), h * 0.1));
    c.drawPath(_sparkle(d, h * 0.3), Paint()..color = _white);
  }

  // ---- The showcase.

  Offset get _hm => Offset(h * 1.3, cy);
  double get _hr => h * 0.62;

  /// A hexagon about [ctr], [r] to its left and right points, a little flatter than true.
  Path hexAt(Offset ctr, double r, {double squash = 0.9}) {
    final p = Path();
    for (var i = 0; i < 6; i++) {
      final t = i * math.pi / 3;
      final pt = Offset(ctr.dx + r * math.cos(t), ctr.dy + r * math.sin(t) * squash);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    return p..close();
  }

  /// Signal arcs broadcasting from the mark, a packet of light riding each.
  void _heraldBack() {
    final m = _hm;
    for (var i = 0; i < 3; i++) {
      final r = h * (0.84 + i * 0.2), half = 0.88 - i * 0.16;
      final box = Rect.fromCircle(center: m, radius: r);
      final col = Color.lerp(a, a2, i / 2)!;
      c.drawArc(box, math.pi - half, half * 2, false, glow(col.withValues(alpha: 0.55 - i * 0.12), h * 0.1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.14);
      c.drawArc(box, math.pi - half, half * 2, false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * (0.075 - i * 0.015)
        ..strokeCap = StrokeCap.round
        ..color = col.withValues(alpha: 1 - i * 0.18));
      final t = math.pi + (i.isEven ? -half * 0.45 : half * 0.55);
      final p = m + Offset(math.cos(t), math.sin(t)) * r;
      c.drawCircle(p, h * 0.07, glow(_white.withValues(alpha: 0.9), h * 0.05));
      c.drawCircle(p, h * 0.035, Paint()..color = _white);
    }
  }

  /// The plate: angular, open at its ends, in Uplink's colours, a recording's waveform behind the name, a bright line
  /// along its top and a bar under its end.
  void heraldBody(Path outline) {
    final b = body;
    final cols = s.panel.length >= 3 ? s.panel : const [Color(0xFF3B47C9), Color(0xFF8B5CF6), Color(0xFFEC4899)];
    c.drawPath(outline.shift(Offset(0, h * 0.08)), Paint()
      ..color = const Color(0x8C000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.1));
    c.drawPath(outline, panelFor(b) ?? (Paint()..shader = LinearGradient(colors: cols).createShader(Rect.fromLTRB(b.left + h * 0.8, b.top, b.right, b.bottom))));
    c.save();
    c.clipPath(outline);
    // The waveform: bars of a recording, loudest at its start, fading on.
    final rnd = math.Random(s.id.hashCode ^ 31);
    final y = b.center.dy, from = b.left + h * 1.0;
    for (var x = from; x < b.right - h * 0.3; x += h * 0.085) {
      final env = (1 - (x - from) / (b.right - from)).clamp(0.0, 1.0);
      final amp = h * 0.36 * (0.25 + 0.75 * rnd.nextDouble()) * (0.35 + 0.65 * env);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(x, y - amp, x + h * 0.042, y + amp), Radius.circular(h * 0.021)), Paint()..color = a2.withValues(alpha: 0.12 + 0.2 * env));
    }
    c.drawRect(Rect.fromLTRB(b.left, b.top, b.right, b.center.dy), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x33FFFFFF), Color(0x00FFFFFF)]).createShader(Rect.fromLTRB(b.left, b.top, b.right, b.center.dy)));
    c.drawRect(Rect.fromLTRB(b.left, b.bottom - h * 0.14, b.right, b.bottom), Paint()..color = const Color(0x40000000));
    // The bright line along the top, and the bar under the end.
    c.drawRect(Rect.fromLTRB(b.left, b.top, b.right, b.top + h * 0.07), Paint()..shader = LinearGradient(colors: [a, a2, _white]).createShader(b));
    final bar = Path()
      ..moveTo(b.right - h * 2.2, b.bottom - h * 0.13)
      ..lineTo(b.right, b.bottom - h * 0.13)
      ..lineTo(b.right, b.bottom)
      ..lineTo(b.right - h * 2.32, b.bottom)
      ..close();
    c.drawPath(bar, Paint()..shader = LinearGradient(colors: [a2.withValues(alpha: 0), a2]).createShader(Rect.fromLTRB(b.right - h * 2.3, b.top, b.right, b.bottom)));
    c.restore();
  }

  /// The rails clamping the plate, the signal meter on the top one, and the mark in its hexagon.
  void _heraldFront() {
    final m = _hm, r = _hr;
    final tint = s.panel.isNotEmpty ? s.panel.last : const Color(0xFFEC4899);
    final metal = [Color.lerp(s.rim.first, tint, 0.06)!, Color.lerp(s.rim[1], s.panel.first, 0.2)!, Color.lerp(s.rim.last, s.panel.first, 0.35)!];
    for (final d in [-1.0, 1.0]) {
      final y = d < 0 ? body.top : body.bottom;
      final rail = Path()
        ..moveTo(m.dx + r * 0.3, y + d * h * 0.08)
        ..lineTo(m.dx + r + h * 0.78, y + d * h * 0.08)
        ..lineTo(m.dx + r + h * 0.64, y - d * h * 0.08)
        ..lineTo(m.dx + r * 0.55, y - d * h * 0.08)
        ..close();
      final rr = Rect.fromLTRB(m.dx, y - h * 0.1, m.dx + r + h * 0.8, y + h * 0.1);
      shadow(rail);
      part(rail, chrome(rr, m: metal));
      catchLight(rail, rr, share: 0.4);
      if (d < 0) {
        // The signal meter: three bars, rising.
        for (var i = 0; i < 3; i++) {
          final x = m.dx + r + h * (0.12 + i * 0.1), tall = h * (0.05 + i * 0.03);
          final bar = Rect.fromLTRB(x, y + h * 0.06 - tall, x + h * 0.06, y + h * 0.06);
          c.drawRect(bar.inflate(h * 0.02), glow(a.withValues(alpha: 0.8), h * 0.04));
          c.drawRect(bar, Paint()..color = Color.lerp(a, _white, 0.4)!);
        }
      }
    }
    // The hexagon: two-tone chrome, a bevel, a dark recess lit round its edge, and the mark.
    final box = Rect.fromCircle(center: m, radius: r);
    final outer = hexAt(m, r);
    shadow(outer);
    part(outer, Paint()..shader = LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [_white, metal.first, metal[1], Color.lerp(tint, _white, 0.3)!, Color.lerp(s.panel.first, _black, 0.2)!], stops: const [0, 0.28, 0.55, 0.8, 1]).createShader(box));
    c.drawPath(hexAt(m, r * 0.86), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, h * 0.03)
      ..color = const Color(0x66000000));
    final inner = hexAt(m, r * 0.74);
    c.drawPath(inner, Paint()..shader = RadialGradient(center: const Alignment(-0.2, -0.4), radius: 1.0, colors: [Color.lerp(s.face.first, a, 0.25)!, s.face.first, s.face.last]).createShader(box));
    c.drawPath(inner, glow(a.withValues(alpha: 0.9), h * 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.07);
    c.drawPath(inner, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.7, h * 0.035)
      ..color = Color.lerp(a, _white, 0.5)!);
    emblem(c, Rect.fromCenter(center: m, width: r * 1.12, height: r * 1.12));
    catchLight(outer, box, share: 0.3);
  }

  /// A plate whose frame is only partly drawn ([PlateTrim]): the panel over the whole plate, then what there is of a
  /// frame.
  void trimmed(Path outline) {
    final b = body;
    // A glass plate's panel is see-through: drawn into a layer laid down at part strength.
    final glassy = s.trim == PlateTrim.glass;
    c.drawPath(outline.shift(Offset(0, h * 0.07)), Paint()
      ..color = glassy ? const Color(0x40000000) : const Color(0x73000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.08));
    if (glassy) c.saveLayer(b.inflate(h), Paint()..color = const Color(0xA6FFFFFF));
    final cols = s.panel.length == 1 ? [s.panel.first, s.panel.first] : s.panel;
    c.drawPath(outline, panelFor(b) ?? (Paint()..shader = LinearGradient(colors: cols).createShader(b)));
    c.save();
    c.clipPath(outline);
    pattern(b);
    c.drawRect(Rect.fromLTRB(b.left, b.top, b.right, b.center.dy), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x38FFFFFF), Color(0x05FFFFFF)]).createShader(Rect.fromLTRB(b.left, b.top, b.right, b.center.dy)));
    c.drawRect(Rect.fromLTRB(b.left, b.bottom - h * 0.15, b.right, b.bottom), Paint()..color = const Color(0x38000000));
    switch (s.trim) {
      case PlateTrim.rails:
        for (final band in [Rect.fromLTRB(b.left, b.top, b.right, b.top + h * 0.13), Rect.fromLTRB(b.left, b.bottom - h * 0.13, b.right, b.bottom)]) {
          c.drawRect(band, chrome(band, m: s.frame));
          final inner = band.top == b.top ? band.bottom : band.top;
          c.drawLine(Offset(b.left, inner), Offset(b.right, inner), Paint()
            ..strokeWidth = math.max(0.7, h * 0.035)
            ..color = const Color(0xB3000000));
        }
      case PlateTrim.line:
        c.drawRect(Rect.fromLTRB(b.left, b.top, b.right, b.top + h * 0.075), Paint()..shader = LinearGradient(colors: [a, a2, a2.withValues(alpha: 0.2)]).createShader(b));
        final bar = Path()
          ..moveTo(b.right - h * 1.9, b.bottom - h * 0.14)
          ..lineTo(b.right, b.bottom - h * 0.14)
          ..lineTo(b.right, b.bottom)
          ..lineTo(b.right - h * 2.02, b.bottom)
          ..close();
        c.drawPath(bar, Paint()..color = a);
      default:
        break;
    }
    c.restore();
    if (glassy) c.restore();
    switch (s.trim) {
      case PlateTrim.segments:
        // A frame broken into long segments, a display's, its corners whole.
        final seg = _dashed(outline, h * 1.1, h * 0.22);
        c.drawPath(seg, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.13
          ..strokeJoin = StrokeJoin.miter
          ..color = _sigEdge);
        c.drawPath(seg, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.07
          ..strokeJoin = StrokeJoin.miter
          ..color = Color.lerp(s.frame[1], a, 0.35)!);
      case PlateTrim.bare || PlateTrim.line:
        catchLight(outline, b, share: 0.15);
      default:
        laterFrame(outline);
    }
  }

  // ---- Wings.

  Offset get _root => Offset(root ?? h * 2.0, cy);

  /// Two rails of the plate's frame metal clamping its top and foot from the piece's middle (the Uplink frame's; on a
  /// levelled plate from level 2, whatever its frame). The piece is drawn over the rails' roots.
  void rails() {
    final b = body, m = _root, r = h * 0.36;
    for (final d in [-1.0, 1.0]) {
      final y = d < 0 ? b.top : b.bottom;
      final rail = Path()
        ..moveTo(m.dx + r * 0.3, y + d * h * 0.08)
        ..lineTo(m.dx + r + h * 0.78, y + d * h * 0.08)
        ..lineTo(m.dx + r + h * 0.64, y - d * h * 0.08)
        ..lineTo(m.dx + r * 0.55, y - d * h * 0.08)
        ..close();
      final rr = Rect.fromLTRB(m.dx, y - h * 0.1, m.dx + r + h * 0.8, y + h * 0.1);
      shadow(rail);
      part(rail, chrome(rr, m: s.frame));
      catchLight(rail, rr, share: 0.4);
    }
  }

  /// Each wing's feathers: the angle each points (degrees, 180 straight back), how long and how wide, in plate heights;
  /// the upper wing then the lower.
  static const _upper = [(226.0, 1.0, 0.24), (213.0, 1.34, 0.25), (201.0, 1.62, 0.26), (190.0, 1.8, 0.26), (181.5, 1.86, 0.25)];
  static const _lower = [(134.0, 0.8, 0.22), (147.0, 1.08, 0.23), (159.0, 1.34, 0.24), (170.0, 1.54, 0.24), (178.0, 1.66, 0.23)];

  void _wings() {
    final g = s.sig!;
    c.drawOval(Rect.fromCenter(center: _root.translate(-h * 0.9, 0), width: h * 2.0, height: h * 1.3), glow(a.withValues(alpha: g == PlateSig.holo ? 0.45 : 0.28), h * 0.3));
    if (g == PlateSig.solar) {
      _solar();
      return;
    }
    if (g == PlateSig.holo) {
      _holoWing(up: true);
      _holoWing(up: false);
      return;
    }
    for (final wing in [_upper, _lower]) {
      for (var i = 0; i < wing.length; i++) {
        final (deg, len, w) = wing[i];
        final q = deg > 180 ? -1.0 : 1.0;
        c.save();
        c.translate(_root.dx - h * 0.12, _root.dy);
        c.rotate(deg * math.pi / 180);
        if (g == PlateSig.angel) {
          _feather(len * h, w * h, q, holo: i < 2);
        } else {
          _blade(len * h, w * h, q, i);
        }
        c.restore();
      }
    }
    // The wings' shoulders, chrome over the feathers' roots.
    for (final (deg, q) in [(206.0, -1.0), (156.0, 1.0)]) {
      c.save();
      c.translate(_root.dx - h * 0.1, _root.dy);
      c.rotate(deg * math.pi / 180);
      final l = h * 0.95, w = h * 0.34;
      final sh = Path()
        ..moveTo(0, -w * 0.5 * q)
        ..lineTo(l * 0.75, -w * 0.32 * q)
        ..lineTo(l, w * 0.05 * q)
        ..lineTo(l * 0.6, w * 0.5 * q)
        ..lineTo(0, w * 0.4 * q)
        ..close();
      final sr = Rect.fromLTRB(0, -w * 0.5, l, w * 0.5);
      part(sh, chrome(sr));
      c.drawLine(Offset(l * 0.1, -w * 0.2 * q), Offset(l * 0.72, -w * 0.12 * q), Paint()
        ..strokeWidth = math.max(0.6, h * 0.035)
        ..strokeCap = StrokeCap.round
        ..color = a);
      c.restore();
    }
  }

  /// A cyber angel's feather along +x, [len] long and [w] wide, its leading edge on the side [q] points away from:
  /// chrome lit along that edge, a circuit trace down it, its tip cut; the outer ones see-through light.
  void _feather(double len, double w, double q, {required bool holo}) {
    Path poly(List<(double, double)> pts) {
      final p = Path()..moveTo(pts.first.$1 * len, pts.first.$2 * w * q);
      for (final (x, y) in pts.skip(1)) {
        p.lineTo(x * len, y * w * q);
      }
      return p..close();
    }

    final f = poly(const [(0, -0.2), (0.28, -0.5), (0.86, -0.5), (1, -0.08), (0.84, 0.5), (0.22, 0.5), (0, 0.2)]);
    final r = Rect.fromLTRB(0, -w / 2, len, w / 2);
    if (holo) {
      c.drawPath(f, glow(a.withValues(alpha: 0.5), h * 0.06));
      c.drawPath(f, Paint()..shader = LinearGradient(colors: [a.withValues(alpha: 0.9), a2.withValues(alpha: 0.55), a2.withValues(alpha: 0.1)], stops: const [0, 0.55, 1]).createShader(r));
      c.save();
      c.clipPath(f);
      for (var x = len * 0.1; x < len; x += h * 0.07) {
        c.drawLine(Offset(x, -w), Offset(x, w), Paint()
          ..strokeWidth = math.max(0.4, h * 0.012)
          ..color = const Color(0x40FFFFFF));
      }
      c.restore();
      c.drawPath(f, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, h * 0.025)
        ..color = a2);
      return;
    }
    part(f, Paint()..shader = LinearGradient(begin: Alignment(0, -q), end: Alignment(0, q), colors: [Color.lerp(s.rim.first, _white, 0.4)!, s.rim[1], s.face.first]).createShader(r));
    final edgeLine = Path()
      ..moveTo(len * 0.3, -w * 0.36 * q)
      ..lineTo(len * 0.85, -w * 0.36 * q)
      ..lineTo(len * 0.96, -w * 0.06 * q);
    c.drawPath(edgeLine, glow(a.withValues(alpha: 0.85), h * 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.06);
    c.drawPath(edgeLine, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, h * 0.03)
      ..strokeJoin = StrokeJoin.round
      ..color = a2);
    final trace = Path()
      ..moveTo(len * 0.12, w * 0.06 * q)
      ..lineTo(len * 0.5, w * 0.06 * q)
      ..lineTo(len * 0.58, w * 0.22 * q)
      ..lineTo(len * 0.74, w * 0.22 * q);
    c.drawPath(trace, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.5, h * 0.018)
      ..color = a.withValues(alpha: 0.8));
    c.drawCircle(Offset(len * 0.74, w * 0.22 * q), math.max(0.8, h * 0.028), Paint()..color = a2);
  }

  /// A mech's wing blade along +x: gunmetal, sharp, vented, a lit line along it.
  void _blade(double len, double w, double q, int i) {
    final f = Path()
      ..moveTo(0, -w * 0.3 * q)
      ..lineTo(len * 0.7, -w * 0.5 * q)
      ..lineTo(len * 1.05, -w * 0.62 * q)
      ..lineTo(len * 0.78, w * 0.5 * q)
      ..lineTo(0, w * 0.35 * q)
      ..close();
    final r = Rect.fromLTRB(0, -w / 2, len, w / 2);
    part(f, Paint()..shader = LinearGradient(begin: Alignment(0, -q), end: Alignment(0, q), colors: [s.rim.first, s.rim[1], s.rim.last]).createShader(r));
    // Vents near its root, and a lit line along it.
    for (var k = 0; k < 3; k++) {
      final x = len * (0.16 + k * 0.08);
      c.drawLine(Offset(x, -w * 0.18 * q), Offset(x + len * 0.05, w * 0.22 * q), Paint()
        ..strokeWidth = math.max(0.5, h * 0.025)
        ..color = const Color(0x99000000));
    }
    final line = Path()
      ..moveTo(len * 0.42, -w * 0.18 * q)
      ..lineTo(len * 0.96, -w * 0.5 * q);
    c.drawPath(line, glow(a.withValues(alpha: 0.9), h * 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.06);
    c.drawPath(line, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, h * 0.028)
      ..strokeCap = StrokeCap.round
      ..color = a2);
    catchLight(f, r, share: 0.3);
  }

  /// Solar arrays, one up and one down from the hub: cells of glass in a frame of the piece's metal, on a hinged boom.
  void _solar() {
    for (final (deg, len) in [(196.0, 1.95), (164.0, 1.75)]) {
      c.save();
      c.translate(_root.dx - h * 0.1, _root.dy);
      c.rotate(deg * math.pi / 180);
      final l = len * h, w = h * 0.46, boom = h * 0.2;
      // The boom out to the array, and its hinge.
      final bm = Rect.fromLTRB(0, -h * 0.045, boom + h * 0.06, h * 0.045);
      part(Path()..addRect(bm), chrome(bm));
      c.drawCircle(Offset(boom, 0), h * 0.07, Paint()..color = _sigEdge);
      c.drawCircle(Offset(boom, 0), h * 0.05, Paint()..color = s.rim.first);
      // The array in two leaves, a hinge between them.
      for (var leaf = 0; leaf < 2; leaf++) {
        final x0 = boom + h * 0.08 + leaf * (l - boom) / 2, x1 = boom + h * 0.08 + (leaf + 1) * (l - boom) / 2 - h * 0.05;
        final panel = Rect.fromLTRB(x0, -w / 2, x1, w / 2);
        final pp = Path()..addRect(panel);
        part(pp, Paint()..color = s.rim[1]);
        final glass = panel.deflate(h * 0.035);
        c.drawRect(glass, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(a, _white, 0.15)!, a, Color.lerp(a, _black, 0.55)!]).createShader(glass));
        final cols = 4, rows = 4;
        for (var i = 1; i < cols; i++) {
          final x = glass.left + glass.width * i / cols;
          c.drawLine(Offset(x, glass.top), Offset(x, glass.bottom), Paint()
            ..strokeWidth = math.max(0.5, h * 0.02)
            ..color = s.rim.first.withValues(alpha: 0.8));
        }
        for (var j = 1; j < rows; j++) {
          final y = glass.top + glass.height * j / rows;
          c.drawLine(Offset(glass.left, y), Offset(glass.right, y), Paint()
            ..strokeWidth = math.max(0.4, h * 0.012)
            ..color = a2.withValues(alpha: 0.55));
        }
        // Sun on the glass.
        c.save();
        c.clipRect(glass);
        c.drawPath(Path()
          ..moveTo(glass.left + glass.width * 0.15, glass.top)
          ..lineTo(glass.left + glass.width * 0.45, glass.top)
          ..lineTo(glass.left + glass.width * 0.25, glass.bottom)
          ..lineTo(glass.left - glass.width * 0.05, glass.bottom)
          ..close(), Paint()..color = const Color(0x33FFFFFF));
        c.restore();
      }
      c.restore();
    }
  }

  /// A wing of light: a swept outline with a scalloped trailing edge, hex-patterned inside, bright at its edge.
  void _holoWing({required bool up}) {
    final d = up ? -1.0 : 1.0, k = up ? 1.0 : 0.82;
    final x0 = _root.dx - h * 0.1, y0 = cy;
    final t = this.t;
    if (t != null) {
      // Beating: the wing swings a little open and closed round its root, five times a loop, the lower just behind.
      c.save();
      c.translate(x0, y0);
      c.rotate(-d * 0.055 * plateWave(t, 5, up ? 0 : -0.5));
      c.translate(-x0, -y0);
    }
    Offset at(double x, double y) => Offset(x0 - x * h * k * 1.36, y0 + d * y * h * k);
    final tip = at(1.42, 0.8);
    final wing = Path()..moveTo(x0, y0);
    final lead = at(0.55, 0.9);
    wing.quadraticBezierTo(lead.dx, lead.dy, tip.dx, tip.dy);
    // The trailing edge in scallops, back to the root.
    final scallops = [at(1.2, 0.46), at(0.94, 0.32), at(0.68, 0.2), at(0.38, 0.1), Offset(x0, y0)];
    var prev = tip;
    for (final p in scallops) {
      final mid = Offset((prev.dx + p.dx) / 2, (prev.dy + p.dy) / 2);
      final ctl = Offset(mid.dx + h * 0.04, mid.dy - d * h * 0.1 * k);
      wing.quadraticBezierTo(ctl.dx, ctl.dy, p.dx, p.dy);
      prev = p;
    }
    wing.close();
    final r = Rect.fromPoints(Offset(tip.dx, y0), Offset(x0, y0 + d * h * 0.9 * k));
    c.drawPath(wing, glow(a.withValues(alpha: 0.6), h * 0.12));
    c.drawPath(wing, Paint()..shader = LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft, colors: [a.withValues(alpha: 0.9), a.withValues(alpha: 0.55), a2.withValues(alpha: 0.2)]).createShader(r));
    c.save();
    c.clipPath(wing);
    hexes(r.inflate(h * 0.1), h * 0.08, a2.withValues(alpha: 0.35));
    // Feather lines from the root out to each scallop.
    for (final p in [tip, ...scallops.take(4)]) {
      c.drawLine(Offset(x0, y0), p, Paint()
        ..strokeWidth = math.max(0.5, h * 0.02)
        ..color = a2.withValues(alpha: 0.7));
    }
    // Spectrum light running out along the wing, twice a loop.
    glint(Offset(x0, y0), tip, 2, spectrum: true, offset: up ? 0 : 0.04);
    c.restore();
    c.drawPath(wing, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.7, h * 0.035)
      ..strokeJoin = StrokeJoin.round
      ..color = Color.lerp(a2, _white, 0.5)!);
    if (t != null) c.restore();
  }

  /// The hub the wings spring from: a chrome hexagon, a glowing core.
  void _hub() {
    final ctr = _root, rr = h * 0.36;
    final hex = Path();
    for (var i = 0; i < 6; i++) {
      final t = math.pi / 6 + i * math.pi / 3;
      final pt = Offset(ctr.dx + rr * math.cos(t), ctr.dy + rr * math.sin(t));
      i == 0 ? hex.moveTo(pt.dx, pt.dy) : hex.lineTo(pt.dx, pt.dy);
    }
    hex.close();
    final box = Rect.fromCircle(center: ctr, radius: rr);
    shadow(hex);
    part(hex, chrome(box));
    catchLight(hex, box);
    c.drawCircle(ctr, rr * 0.62, Paint()..color = s.face.last);
    c.drawCircle(ctr, rr * 0.55, glow(a.withValues(alpha: 0.95), h * 0.1));
    c.drawCircle(ctr, rr * 0.4, Paint()..shader = RadialGradient(colors: [_white, a2, a]).createShader(Rect.fromCircle(center: ctr, radius: rr * 0.4)));
  }

  /// Fairy wings: on each side a large lobe and a small one behind it, iridescent, veined, rimmed with light.
  void _fairy() {
    final third = s.shade3 ?? Color.lerp(a2, const Color(0xFFFF6AD5), 0.6)!;
    final root = _root.translate(-h * 0.1, 0);
    final t = this.t;
    for (final (deg, len, w, up) in [(196.0, 1.35, 0.42, true), (164.0, 1.2, 0.38, false), (213.0, 1.75, 0.62, true), (148.0, 1.45, 0.52, false)]) {
      final q = up ? -1.0 : 1.0;
      final l = len * h, ww = w * h;
      // Fluttering: each lobe swings a little open and closed and turns edge-on as it closes, five times a loop, the
      // small lobes just behind the large.
      final beat = t == null ? 0.0 : plateWave(t, 5, len < 1.4 ? -0.7 : 0);
      final lobe = Path()
        ..moveTo(0, 0)
        ..cubicTo(l * 0.25, q * ww * 1.05, l * 0.85, q * ww * 1.0, l, q * ww * 0.25)
        ..cubicTo(l * 1.04, -q * ww * 0.15, l * 0.55, -q * ww * 0.28, 0, 0)
        ..close();
      final lr = Rect.fromLTRB(0, -ww, l, ww);
      c.save();
      c.translate(root.dx, root.dy);
      c.rotate(deg * math.pi / 180 - q * 0.07 * beat);
      if (t != null) c.scale(1, 1 - 0.09 * (0.5 - 0.5 * beat));
      c.drawPath(lobe, glow(a.withValues(alpha: 0.5), h * 0.12));
      c.drawPath(lobe, Paint()..shader = LinearGradient(colors: [a.withValues(alpha: 0.85), a2.withValues(alpha: 0.6), third.withValues(alpha: 0.45)], stops: const [0, 0.55, 1]).createShader(lr));
      c.save();
      c.clipPath(lobe);
      // Veins out from the root, branching once.
      for (final f in [0.2, 0.45, 0.7, 0.95]) {
        final end = Offset(l * (0.6 + f * 0.4), q * ww * (0.95 - f * 0.9));
        final vein = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(l * 0.35, q * ww * 0.25 * f, end.dx, end.dy);
        c.drawPath(vein, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.5, h * 0.022)
          ..color = const Color(0x8CFFFFFF));
      }
      // A sheen across the lobe, and on a moving plate a glint running out along it.
      c.drawRect(Rect.fromLTRB(l * 0.2, -ww, l * 0.42, ww), Paint()..shader = const LinearGradient(colors: [Color(0x00FFFFFF), Color(0x40FFFFFF), Color(0x00FFFFFF)]).createShader(Rect.fromLTRB(l * 0.2, -ww, l * 0.42, ww)));
      glint(Offset.zero, Offset(l, 0), 2, offset: up ? 0 : 0.04);
      c.restore();
      c.drawPath(lobe, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.7, h * 0.032)
        ..color = Color.lerp(a2, _white, 0.6)!);
      c.restore();
    }
    specks(Rect.fromLTRB(h * 0.05, cy - h * 0.7, h * 1.3, cy + h * 0.7), 9, 17);
  }

  /// A dragonfly's wings: two up, two down, long and slim, netted, a dark spot near each tip.
  void _dragonfly() {
    final root = _root.translate(-h * 0.15, 0);
    final t = this.t;
    for (final (i, (deg, len)) in [(197.0, 1.62), (163.0, 1.5), (187.0, 1.82), (173.0, 1.7)].indexed) {
      final up = deg > 180, q = up ? -1.0 : 1.0;
      // Buzzing: a quick small swing, ten times a loop, the fore wings against the hind.
      final swing = t == null ? 0.0 : -q * 0.035 * plateWave(t, 10, i < 2 ? 0 : math.pi);
      final l = len * h, w = h * 0.24;
      final wing = Path()
        ..moveTo(0, -w * 0.25 * -q)
        ..cubicTo(l * 0.3, q * w * 0.62, l * 0.85, q * w * 0.6, l, q * w * 0.12)
        ..cubicTo(l * 1.02, -q * w * 0.3, l * 0.6, -q * w * 0.42, 0, w * 0.25 * -q)
        ..close();
      final r = Rect.fromLTRB(0, -w, l, w);
      c.save();
      c.translate(root.dx, root.dy);
      c.rotate(deg * math.pi / 180 + swing);
      c.drawPath(wing, glow(a.withValues(alpha: 0.35), h * 0.08));
      c.drawPath(wing, Paint()..shader = LinearGradient(colors: [a.withValues(alpha: 0.6), a2.withValues(alpha: 0.32), _white.withValues(alpha: 0.18)]).createShader(r));
      c.save();
      c.clipPath(wing);
      hexes(r, h * 0.05, a2.withValues(alpha: 0.4));
      glint(Offset.zero, Offset(l, 0), 2, offset: i * 0.03);
      c.restore();
      // The leading vein, dark, and the spot near the tip.
      c.drawLine(Offset(0, q * w * 0.18), Offset(l * 0.92, q * w * 0.42), Paint()
        ..strokeWidth = math.max(0.7, h * 0.035)
        ..strokeCap = StrokeCap.round
        ..color = Color.lerp(a, _black, 0.55)!);
      c.drawOval(Rect.fromCenter(center: Offset(l * 0.82, q * w * 0.38), width: h * 0.14, height: h * 0.07), Paint()..color = Color.lerp(a, _black, 0.5)!);
      c.drawPath(wing, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, h * 0.025)
        ..color = Color.lerp(a2, _white, 0.5)!.withValues(alpha: 0.85));
      c.restore();
    }
  }

  /// A small glowing orb the wings spring from.
  void _orb() {
    final ctr = _root, r = h * 0.24;
    c.drawCircle(ctr, r * 2, glow(a.withValues(alpha: 0.7), h * 0.18));
    final box = Rect.fromCircle(center: ctr, radius: r);
    part(Path()..addOval(box), Paint()..shader = RadialGradient(center: const Alignment(-0.35, -0.4), colors: [_white, a2, a, Color.lerp(a, _black, 0.4)!], stops: const [0, 0.25, 0.7, 1]).createShader(box), stroke: math.max(0.8, h * 0.04));
    c.drawPath(_sparkle(ctr.translate(-r * 0.3, -r * 0.35), r * 0.7), Paint()..color = const Color(0xE6FFFFFF));
  }
}
