part of 'name_tags.dart';

// Avatar frames in the Galaxy nameplate's style (Matt, 2026-12-03: "spend some time making a few avatar frames that
// match the style of the new galaxy name tag with the wings, do 50 different designs with vastly different approaches
// but use the same asset designs like the nameplate"). Candidates to choose from, drawn on the picker page
// (tool/avatar_frames): every part here is the Galaxy plate's own, the same code drawing it, only placed round a face
// in place of along a plate. The galaxy panel (shaders/plates/plate.frag), Prismatic's hex-netted light wings and their
// chrome hub, Moonfae's fairy wings and their orb, the silver chrome of its rails, the Uplink frame's nebula
// highlights, the Filigree frame's scrollwork and gems, and the stars of its fifth level.
//
// The frame is drawn on a square [AvatarFramePainter.box] times the face's size across (a decoration's art is 512
// square round a face 360 across, DressedFace), the face's middle in its middle; every length below is in face radii.
// Angles are in degrees, as the screen turns: 0 at the right, 90 straight down, 180 at the left, 270 straight up.

/// One candidate frame: its id, its name, the approach it takes (shown on the picker page), and how it is drawn.
class AvatarFrame {
  const AvatarFrame(this.id, this.name, this.approach, this.draw, {this.moonfae = false});
  final String id, name, approach;

  /// Draws the frame with [AvatarFrameKit]'s parts; called twice, once behind the face and once over it.
  final void Function(AvatarFrameKit k) draw;

  /// Its wings and gems are Moonfae's (blue-violet, rose): otherwise Prismatic's.
  final bool moonfae;
}

/// Draws [frame] round a face [face] across, behind it ([behind]) or over it.
class AvatarFramePainter extends CustomPainter {
  AvatarFramePainter(this.frame, {required this.behind, this.t, this.shader, super.repaint});
  final AvatarFrame frame;
  final bool behind;

  /// The moment drawn, in seconds (everything comes round in [plateLoop]); null for a still frame.
  final double? t;

  /// The plates' shader, for the galaxy panel; its colours alone where it hasn't loaded.
  final ui.FragmentShader? shader;

  /// How much wider than the face the frame's square is: a decoration's 512 round 360.
  static const box = 512 / 360;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / box / 2;
    frame.draw(AvatarFrameKit._(canvas, size.center(Offset.zero), r, t, behind, shader, frame));
  }

  @override
  bool shouldRepaint(AvatarFramePainter old) => old.frame != frame || old.t != t || old.behind != behind || old.shader != shader;
}

/// The Galaxy plate's shapes a band can take.
enum AvShape { circle, hex, oct, diamond, square, shield, ellipse, tri }

/// The parts a frame is made of, each drawn in the pass it belongs to: behind the face where `back` is true, over it
/// otherwise.
class AvatarFrameKit {
  AvatarFrameKit._(this.c, this.o, this.r, this.t, this.behind, this.shader, this.frame);
  final Canvas c;

  /// The face's middle and its radius.
  final Offset o;
  final double r;
  final double? t;
  final bool behind;
  final ui.FragmentShader? shader;
  final AvatarFrame frame;

  static const _white = Color(0xFFFFFFFF);

  /// The Galaxy plate's panel colours, and the Uplink frame's nebula highlights.
  static const _space = [Color(0xFF020414), Color(0xFF3A4A80), Color(0xFFE6EBF2)];
  static const violet = Color(0xFF4A1A9E), magenta = Color(0xFFA0206E), rose = Color(0xFFC85A9E);

  bool _here(bool back) => back == behind;

  /// How tall the galaxy's box is, in face radii.
  double galaxyScale = 0.75;

  Color get a => frame.moonfae ? const Color(0xFF9AB8FF) : const Color(0xFFB8C6FF);
  Color get a2 => _white;

  Offset at(double deg, double dist) => o + Offset(math.cos(deg * math.pi / 180), math.sin(deg * math.pi / 180)) * dist * r;

  /// A wave through the loop, -1 to 1.
  double wave(int k, [double phase = 0]) => t == null ? 0 : plateWave(t!, k, phase);

  /// How far round a whole turn [k] times a loop has come, in degrees (0 for a still frame).
  double spin(int k) => t == null ? 0 : (t! / plateLoop * 360 * k) % 360;

  NameplateStyle _style(PlateSig g) => NameplateStyle.inline(
        id: '${frame.id}-${g.name}',
        look: PlateLook.metal,
        sig: g,
        accent: g == PlateSig.fairy ? const Color(0xFF9AB8FF) : (frame.moonfae ? const Color(0xFF9AB8FF) : const Color(0xFFB8C6FF)),
        accent2: _white,
        shade3: g == PlateSig.fairy ? const Color(0xFFD9B3FF) : null,
        panel: _space,
        frame: _silver,
        rim: _silver,
      );

  /// The Galaxy plate's piece drawer at a plate height of [h] face radii, its wings' root at the canvas's origin.
  _Sig _sig(PlateSig g, double h) => _Sig(c, _style(g), h * r, 0, 0, Rect.zero, emblem: (_, _) {}, panelFor: (_) => null, pattern: (_) {}, t: t, root: 0);

  /// The galaxy panel's paint over [box]: the Galaxy plate's own shader in its colours, turning as it does.
  Paint galaxy(Rect box, {int seed = 7}) {
    final sh = shader;
    if (sh == null) {
      return Paint()..shader = RadialGradient(colors: [_space[1], Color.lerp(_space[0], _space[1], 0.3)!, _space[0]], stops: const [0, 0.45, 1]).createShader(box);
    }
    // The panel's galaxy at the plate's own scale, its spiral turning round the face's middle: the plate's height is
    // about a third of a face, so the galaxy's box is that tall, centred on the face.
    box = Rect.fromCenter(center: o, width: r * galaxyScale, height: r * galaxyScale);
    var i = 0;
    void set(double v) => sh.setFloat(i++, v);
    set(box.width);
    set(box.height);
    set(box.left);
    set(box.top);
    set(t ?? 1.5);
    set(PlateShader.galaxy.index.toDouble());
    for (final col in _space) {
      set(col.r);
      set(col.g);
      set(col.b);
    }
    set(seed.toDouble());
    return Paint()..shader = sh;
  }

  Paint glow(Color col, double blur) => Paint()
    ..color = col
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);

  double get edge => math.max(1.1, r * 0.035);

  /// Polished silver over [box], bright above its horizon, as the plate's rails are.
  Paint chrome(Rect box, {bool diagonal = false}) => Paint()
    ..shader = LinearGradient(
      begin: diagonal ? Alignment.topLeft : Alignment.topCenter,
      end: diagonal ? Alignment.bottomRight : Alignment.bottomCenter,
      colors: [_white, _silver.first, _silver[1], _silver.last, _silver[1]],
      stops: const [0, 0.3, 0.5, 0.54, 1],
    ).createShader(box);

  void _part(Path p, Paint fill, {double? stroke}) {
    c.drawPath(p, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke ?? edge
      ..strokeJoin = StrokeJoin.round
      ..color = _sigEdge);
    c.drawPath(p, fill);
  }

  void _shadow(Path p) => c.drawPath(p.shift(Offset(0, r * 0.05)), Paint()
    ..color = const Color(0x80000000)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.05));

  void _catch(Path p, Rect box, {double share = 0.4}) {
    c.save();
    c.clipRect(Rect.fromLTRB(box.left - r, box.top - r, box.right + r, box.top + box.height * share));
    c.drawPath(p, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, r * 0.018)
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xD9FFFFFF));
    c.restore();
  }

  // ---- Shapes.

  /// [shape] [rad] face radii out from the middle, turned [turn] degrees; an ellipse squashed to [squash] of its height.
  Path shape(AvShape shape, double rad, {double turn = 0, double squash = 0.45}) {
    final k = rad * r;
    Path poly(int n, double start) {
      final p = Path();
      for (var i = 0; i < n; i++) {
        final a = (start + turn + i * 360 / n) * math.pi / 180;
        final pt = o + Offset(math.cos(a), math.sin(a)) * k;
        i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      return p..close();
    }

    switch (shape) {
      case AvShape.circle:
        return Path()..addOval(Rect.fromCircle(center: o, radius: k));
      case AvShape.hex:
        return poly(6, 0);
      case AvShape.oct:
        return poly(8, 22.5);
      case AvShape.diamond:
        return poly(4, 270);
      case AvShape.tri:
        return poly(3, 270);
      case AvShape.square:
        final p = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCircle(center: o, radius: k * 0.92), Radius.circular(k * 0.3)));
        return turn == 0 ? p : p.transform((Matrix4.identity()
              ..translateByDouble(o.dx, o.dy, 0, 1)
              ..rotateZ(turn * math.pi / 180)
              ..translateByDouble(-o.dx, -o.dy, 0, 1))
            .storage);
      case AvShape.shield:
        return Path()
          ..moveTo(o.dx - k * 0.95, o.dy - k * 0.8)
          ..quadraticBezierTo(o.dx, o.dy - k * 1.05, o.dx + k * 0.95, o.dy - k * 0.8)
          ..lineTo(o.dx + k * 0.95, o.dy + k * 0.1)
          ..quadraticBezierTo(o.dx + k * 0.8, o.dy + k * 0.75, o.dx, o.dy + k * 1.12)
          ..quadraticBezierTo(o.dx - k * 0.8, o.dy + k * 0.75, o.dx - k * 0.95, o.dy + k * 0.1)
          ..close();
      case AvShape.ellipse:
        final p = Path()..addOval(Rect.fromCenter(center: o, width: k * 2, height: k * 2 * squash));
        return p.transform((Matrix4.identity()
              ..translateByDouble(o.dx, o.dy, 0, 1)
              ..rotateZ(turn * math.pi / 180)
              ..translateByDouble(-o.dx, -o.dy, 0, 1))
            .storage);
    }
  }

  /// A wedge out from the middle, from [from] degrees round [sweep].
  Path sector(double from, double sweep) {
    final big = r * 3;
    return Path()
      ..moveTo(o.dx, o.dy)
      ..arcTo(Rect.fromCircle(center: o, radius: big), from * math.pi / 180, sweep * math.pi / 180, false)
      ..close();
  }

  /// The ring between [inner] and [outer] face radii, from [from] round [sweep] degrees, its ends cut square to the
  /// middle; with [bevel], the inner edge shorter than the outer by that many degrees at each end, as the rails' ends.
  Path arcBand(double inner, double outer, double from, double sweep, {double bevel = 0}) {
    final ri = inner * r, ro = outer * r;
    final rad = math.pi / 180;
    final p = Path()..arcTo(Rect.fromCircle(center: o, radius: ro), from * rad, sweep * rad, true);
    p.arcTo(Rect.fromCircle(center: o, radius: ri), (from + sweep - bevel) * rad, -(sweep - bevel * 2) * rad, false);
    return p..close();
  }

  // ---- The galaxy panel.

  /// A band of the galaxy panel: [outerPath] less [innerPath], cut to [clip] where given; framed as the plate's panel
  /// is (its drop shadow, a dark edge, a gloss over its top, its foot darker, light caught along its top), and faded
  /// round its length where [fade] gives a sweep of strengths.
  void panel(Path band, {bool back = false, Path? clip, List<double>? fade, double fadeFrom = 0, bool gloss = true, double strength = 1}) {
    if (!_here(back)) return;
    if (clip != null) band = Path.combine(PathOperation.intersect, band, clip);
    final box = band.getBounds();
    final all = Rect.fromCircle(center: o, radius: r * AvatarFramePainter.box);
    final layered = fade != null || strength < 1;
    if (layered) c.saveLayer(all.inflate(r), Paint()..color = Color.fromRGBO(255, 255, 255, strength));
    _shadow(band);
    c.drawPath(band, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = edge * 2
      ..strokeJoin = StrokeJoin.round
      ..color = _sigEdge);
    c.drawPath(band, galaxy(all));
    if (gloss) {
      c.save();
      c.clipPath(band);
      c.drawRect(Rect.fromLTRB(box.left, box.top, box.right, box.center.dy), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x38FFFFFF), Color(0x05FFFFFF)]).createShader(Rect.fromLTRB(box.left, box.top, box.right, box.center.dy)));
      c.drawRect(Rect.fromLTRB(box.left, box.bottom - box.height * 0.18, box.right, box.bottom), Paint()..color = const Color(0x30000000));
      c.restore();
      _catch(band, box, share: 0.3);
    }
    if (fade != null) {
      c.drawRect(all.inflate(r), Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = SweepGradient(center: Alignment.center, colors: [for (final f in fade) Color.fromRGBO(255, 255, 255, f)], transform: GradientRotation(fadeFrom * math.pi / 180)).createShader(all));
    }
    if (layered) c.restore();
  }

  /// A ring of the galaxy panel, [shape], from [inner] to [outer] face radii.
  void band(AvShape s, double inner, double outer, {bool back = false, double turn = 0, double squash = 0.45, Path? clip, List<double>? fade, double fadeFrom = 0, double strength = 1}) =>
      panel(Path.combine(PathOperation.difference, shape(s, outer, turn: turn, squash: squash), shape(s, inner, turn: turn, squash: squash)), back: back, clip: clip, fade: fade, fadeFrom: fadeFrom, strength: strength);

  /// An arc of the galaxy panel.
  void arc(double inner, double outer, double from, double sweep, {bool back = false, double bevel = 0, List<double>? fade, double fadeFrom = 0}) =>
      panel(arcBand(inner, outer, from, sweep, bevel: bevel), back: back, fade: fade, fadeFrom: fadeFrom);

  /// A disc of the galaxy behind the face, [rad] across, faded at its rim.
  void disc(double rad, {bool soft = true}) {
    if (!_here(true)) return;
    final box = Rect.fromCircle(center: o, radius: rad * r);
    c.saveLayer(box.inflate(r * 0.2), Paint());
    c.drawCircle(o, rad * r, galaxy(Rect.fromCircle(center: o, radius: r * AvatarFramePainter.box)));
    if (soft) {
      c.drawCircle(o, rad * r, Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = RadialGradient(colors: const [_white, _white, Color(0x00FFFFFF)], stops: const [0, 0.72, 1]).createShader(box));
    }
    c.restore();
  }

  // ---- The frame's metal.

  /// A silver rail round the face from [inner] to [outer] face radii, from [from] round [sweep] degrees, its ends cut
  /// as the plate's rails' are: chrome with its dark edge, a shadow under it, light along its top and a dark line at its
  /// inner edge.
  void rail(double inner, double outer, double from, double sweep, {bool back = false, double bevel = 4}) {
    if (!_here(back)) return;
    final p = arcBand(inner, outer, from, sweep, bevel: bevel);
    final box = p.getBounds();
    _shadow(p);
    _part(p, chrome(box));
    _catch(p, box, share: 0.45);
    c.save();
    c.clipPath(p);
    c.drawCircle(o, inner * r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.7, r * 0.02)
      ..color = const Color(0x8C000000));
    c.restore();
  }

  /// The Galaxy plate's two rails as a face's: one over the top and one under the foot, [sweep] degrees each.
  void rails(double inner, double outer, {double sweep = 110, bool back = false, double turn = 0}) {
    rail(inner, outer, 270 - sweep / 2 + turn, sweep, back: back);
    rail(inner, outer, 90 - sweep / 2 + turn, sweep, back: back);
  }

  /// A straight silver bar from [p0] to [p1], [w] face radii thick.
  void bar(Offset p0, Offset p1, double w, {bool back = false}) {
    if (!_here(back)) return;
    final d = p1 - p0, n = Offset(-d.dy, d.dx) / d.distance * w * r / 2;
    final p = Path()
      ..moveTo(p0.dx + n.dx, p0.dy + n.dy)
      ..lineTo(p1.dx + n.dx, p1.dy + n.dy)
      ..lineTo(p1.dx - n.dx, p1.dy - n.dy)
      ..lineTo(p0.dx - n.dx, p0.dy - n.dy)
      ..close();
    final box = p.getBounds();
    _shadow(p);
    _part(p, chrome(box.inflate(r * 0.02)));
    _catch(p, box);
  }

  /// [p] stroked in silver [w] face radii wide over a dark edge.
  void silverLine(Path p, double w, {bool back = false}) {
    if (!_here(back)) return;
    final box = p.getBounds().inflate(r * 0.1);
    c.drawPath(p, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * r + edge * 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = _sigEdge);
    c.drawPath(p, chrome(box)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * r
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round);
  }

  /// The Uplink frame's highlights round the face at [rad] face radii, [w] wide, from [from] round [sweep] degrees:
  /// deep violet coming in, thinning, magenta, thinning, a last rose glint, see-through, as along the plate's top.
  void nebula(double rad, double w, double from, double sweep, {bool back = false, Path? clip}) {
    if (!_here(back)) return;
    if (clip != null) {
      c.save();
      c.clipPath(clip);
    }
    final p = arcBand(rad - w / 2, rad + w / 2, from, sweep);
    final fade = [
      violet.withValues(alpha: 0.15),
      violet.withValues(alpha: 0.85),
      violet.withValues(alpha: 0.1),
      magenta.withValues(alpha: 0.8),
      magenta.withValues(alpha: 0.12),
      rose.withValues(alpha: 0.65),
      rose.withValues(alpha: 0.2),
    ];
    final rad0 = from * math.pi / 180, rad1 = (from + sweep) * math.pi / 180;
    c.drawPath(p, Paint()..shader = SweepGradient(center: Alignment.center, startAngle: 0, endAngle: rad1 - rad0, colors: fade, stops: const [0, 0.18, 0.36, 0.55, 0.72, 0.88, 1], transform: GradientRotation(rad0)).createShader(Rect.fromCircle(center: o, radius: rad * r)));
    if (clip != null) c.restore();
  }

  /// The Filigree frame's scrollwork round the face at [rad] face radii from [from] round [sweep] degrees: a fine
  /// silver line curling away from the face at each end, a gem in each curl, a small diamond at its middle.
  void filigree(double rad, double from, double sweep, {bool back = false, bool leaf = true, double curl = 0.12, bool inward = false, bool bothEnds = true}) {
    if (!_here(back)) return;
    final p = Path();
    final rr0 = rad * r, deg = math.pi / 180;
    final gems = <Offset>[];
    void scroll(double endDeg, double dir) {
      // dir is +1 for the end the line runs round to, -1 for its start.
      final e = o + Offset(math.cos(endDeg * deg), math.sin(endDeg * deg)) * rr0;
      final out = Offset(math.cos(endDeg * deg), math.sin(endDeg * deg)) * (inward ? -1.0 : 1.0);
      final tan = Offset(-math.sin(endDeg * deg), math.cos(endDeg * deg)) * dir;
      final rc = curl * r;
      final centre = e + out * rc;
      p.moveTo(e.dx, e.dy);
      for (var i = 1; i <= 40; i++) {
        final u = i / 40;
        final turn = math.pi / 2 - u * math.pi * 2.3;
        final rr = rc * (1 - 0.72 * u);
        final pt = centre + tan * (rr * math.cos(turn)) - out * (rr * math.sin(turn));
        p.lineTo(pt.dx, pt.dy);
      }
      gems.add(centre);
    }

    p.addArc(Rect.fromCircle(center: o, radius: rr0), from * deg, sweep * deg);
    scroll(from + sweep, 1);
    if (bothEnds) scroll(from, -1);
    final box = Rect.fromCircle(center: o, radius: rr0 * 1.2);
    c.drawPath(p, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, r * 0.026) * 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = _sigEdge);
    c.drawPath(p, chrome(box)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, r * 0.026)
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round);
    for (final g in gems) {
      gem(g, 0.035);
    }
    if (leaf) diamond(from + sweep / 2, rad, 0.06);
  }

  /// A gem [k] face radii across at [p]: glowing, in the accent, a glint on it.
  void gem(Offset p, double k, {Color? col}) {
    final g = col ?? a;
    c.drawCircle(p, k * r * 1.6, glow(g.withValues(alpha: 0.8), k * r * 1.2));
    c.drawCircle(p, k * r, Paint()..color = g);
    c.drawCircle(p.translate(-k * r * 0.3, -k * r * 0.3), k * r * 0.36, Paint()..color = const Color(0xE6FFFFFF));
  }

  /// Gems round the face: [n] of them at [rad] face radii, the first at [from] degrees.
  void gems(int n, double rad, {double from = 270, double k = 0.035, bool back = false, double sweep = 360}) {
    if (!_here(back)) return;
    for (var i = 0; i < n; i++) {
      gem(at(from + (sweep == 360 ? i * 360 / n : (n == 1 ? 0 : i * sweep / (n - 1))), rad), k);
    }
  }

  /// The Filigree frame's small silver diamond at [deg] on [rad], [k] face radii long, lying along the ring.
  void diamond(double deg, double rad, double k, {bool back = false}) {
    if (!_here(back)) return;
    final m = at(deg, rad);
    c.save();
    c.translate(m.dx, m.dy);
    c.rotate((deg + 90) * math.pi / 180);
    final kk = k * r;
    final leaf = Path()
      ..moveTo(-kk * 1.6, 0)
      ..lineTo(0, -kk)
      ..lineTo(kk * 1.6, 0)
      ..lineTo(0, kk)
      ..close();
    _part(leaf, chrome(Rect.fromCenter(center: Offset.zero, width: kk * 3.2, height: kk * 2)), stroke: math.max(0.8, r * 0.022));
    c.drawCircle(Offset.zero, kk * 0.3, Paint()..color = a);
    c.restore();
  }

  /// Silver spikes out from the ring: [n] of them from [inner] to [outer] face radii, [w] degrees wide at their foot,
  /// the first at [from]; every other one shorter by [alt].
  void rays(int n, double inner, double outer, double w, {double from = 270, double alt = 0, bool back = true, double sweep = 360}) {
    if (!_here(back)) return;
    for (var i = 0; i < n; i++) {
      final deg = from + (sweep == 360 ? i * 360 / n : (n == 1 ? 0 : i * sweep / (n - 1) - sweep / 2));
      final len = i.isOdd ? outer - alt : outer;
      final p0 = at(deg - w / 2, inner), p1 = at(deg + w / 2, inner), tip = at(deg, len);
      final p = Path()
        ..moveTo(p0.dx, p0.dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(p1.dx, p1.dy)
        ..close();
      final box = p.getBounds();
      _part(p, chrome(box, diagonal: true));
      c.drawLine(at(deg, inner), tip, Paint()
        ..strokeWidth = math.max(0.5, r * 0.012)
        ..color = const Color(0x66000000));
    }
  }

  // ---- The plate's pieces.

  /// A pair of the Galaxy plate's wings ([g]: [PlateSig.holo] Prismatic's, [PlateSig.fairy] Moonfae's) springing from
  /// [dist] face radii out at [deg], reaching outward, at a plate height of [h] face radii; [tilt] turns them round
  /// their root. Mirrored across the face's upright middle where [mirror], across its level middle where [flip].
  void wings(PlateSig g, {double deg = 180, double dist = 0.9, double h = 0.3, double tilt = 0, bool mirror = true, bool flip = false, bool back = true, bool turnUp = false}) {
    if (!_here(back)) return;
    void one() {
      final p = at(deg, dist);
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate((deg - 180 + tilt) * math.pi / 180);
      if (turnUp) c.scale(1, -1);
      _sig(g, h).behind();
      c.restore();
    }

    one();
    if (mirror) {
      c.save();
      c.translate(o.dx, 0);
      c.scale(-1, 1);
      c.translate(-o.dx, 0);
      one();
      c.restore();
    }
    if (flip) {
      c.save();
      c.translate(0, o.dy);
      c.scale(1, -1);
      c.translate(0, -o.dy);
      one();
      if (mirror) {
        c.translate(o.dx, 0);
        c.scale(-1, 1);
        c.translate(-o.dx, 0);
        one();
      }
      c.restore();
    }
  }

  /// One of the Galaxy plate's wings alone at its pair's place, the upper ([up]) or the lower.
  void wing(PlateSig g, {double deg = 180, double dist = 0.9, double h = 0.3, double tilt = 0, bool up = true, bool back = true, bool mirror = false}) {
    if (!_here(back)) return;
    void one() {
      final p = at(deg, dist);
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate((deg - 180 + tilt) * math.pi / 180);
      final k = _sig(g, h);
      if (g == PlateSig.holo) {
        c.drawOval(Rect.fromCenter(center: Offset(-h * r * 0.9, (up ? -0.4 : 0.4) * h * r), width: h * r * 2, height: h * r * 0.9), glow(a.withValues(alpha: 0.35), h * r * 0.3));
        k._holoWing(up: up);
      } else {
        // A Moonfae wing alone: its pair drawn, one side clipped away.
        c.save();
        c.clipRect(up ? Rect.fromLTRB(-r * 4, -r * 4, r * 4, 0) : Rect.fromLTRB(-r * 4, 0, r * 4, r * 4));
        k._fairy();
        c.restore();
      }
      c.restore();
    }

    one();
    if (mirror) {
      c.save();
      c.translate(o.dx, 0);
      c.scale(-1, 1);
      c.translate(-o.dx, 0);
      one();
      c.restore();
    }
  }

  /// Prismatic's chrome hub with its glowing core, at [deg] on [dist] face radii, at a plate height of [h].
  void hub({double deg = 90, double dist = 1.0, double h = 0.3, bool back = false}) {
    if (!_here(back)) return;
    final p = at(deg, dist);
    c.save();
    c.translate(p.dx, p.dy);
    _sig(PlateSig.holo, h)._hub();
    c.restore();
  }

  /// Moonfae's small glowing orb, at [deg] on [dist] face radii, at a plate height of [h].
  void orb({double deg = 90, double dist = 1.0, double h = 0.3, bool back = false}) {
    if (!_here(back)) return;
    final p = at(deg, dist);
    c.save();
    c.translate(p.dx, p.dy);
    _sig(PlateSig.fairy, h)._orb();
    c.restore();
  }

  /// The core at [p] that matches the frame's wings: Moonfae's orb or Prismatic's hub.
  void core({double deg = 90, double dist = 1.0, double h = 0.3, bool back = false}) =>
      frame.moonfae ? orb(deg: deg, dist: dist, h: h * 1.1, back: back) : hub(deg: deg, dist: dist, h: h, back: back);

  /// The wings that match the frame.
  PlateSig get wingKind => frame.moonfae ? PlateSig.fairy : PlateSig.holo;

  /// The Galaxy plate's fifth level: [n] stars twinkling round the face between [inner] and [outer] face radii, in an
  /// arc from [from] round [sweep] degrees; each at a pace of its own, turning a little as it does.
  void stars(int n, double inner, double outer, {double from = 0, double sweep = 360, double size = 0.07, int salt = 1, bool back = false}) {
    if (!_here(back)) return;
    final rnd = math.Random(frame.id.hashCode ^ salt);
    for (var i = 0; i < n; i++) {
      final deg = from + rnd.nextDouble() * sweep;
      final p = at(deg, inner + rnd.nextDouble() * (outer - inner));
      var k = r * size * (0.55 + rnd.nextDouble() * 0.6);
      var shine = 0.6;
      final own = math.Random(frame.id.hashCode ^ (i * 7919) ^ salt);
      final beat = 0.5 + 0.5 * wave(2 + own.nextInt(4), own.nextDouble() * math.pi * 2);
      if (t != null) {
        k *= 0.55 + 0.6 * beat;
        shine = 0.25 + 0.55 * beat;
      }
      c.save();
      c.translate(p.dx, p.dy);
      if (t != null) c.rotate(0.3 * wave(1, own.nextDouble() * math.pi * 2));
      c.drawPath(_sparkle(Offset.zero, k * 1.6), glow(a.withValues(alpha: shine), k));
      c.drawPath(_sparkle(Offset.zero, k), Paint()..color = i.isEven ? a : _white);
      c.restore();
    }
  }

  /// Little points of light, twinkling and bobbing, as round Moonfae's wings.
  void specks(int n, double inner, double outer, {double from = 0, double sweep = 360, int salt = 3, bool back = false}) {
    if (!_here(back)) return;
    final rnd = math.Random(frame.id.hashCode ^ salt);
    for (var i = 0; i < n; i++) {
      var p = at(from + rnd.nextDouble() * sweep, inner + rnd.nextDouble() * (outer - inner));
      var k = r * (0.012 + rnd.nextDouble() * 0.014);
      var shine = 0.55;
      if (t != null) {
        final own = math.Random(salt * 31 + i);
        final beat = 0.5 + 0.5 * wave(2 + own.nextInt(4), own.nextDouble() * math.pi * 2);
        k *= 0.6 + 0.5 * beat;
        shine = 0.2 + 0.5 * beat;
        p = p.translate(0, r * 0.025 * wave(1 + own.nextInt(2), own.nextDouble() * math.pi * 2));
      }
      c.drawCircle(p, k * 2.4, glow(a.withValues(alpha: shine), k * 1.6));
      c.drawCircle(p, k, Paint()..color = Color.lerp(a2, _white, 0.5)!);
    }
  }

  /// A ring of light round the face at [rad], a glow in the accent.
  void halo(double rad, {double w = 0.05, bool back = true, double strength = 0.6}) {
    if (!_here(back)) return;
    c.drawCircle(o, rad * r, glow(a.withValues(alpha: strength), w * r)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * r);
  }

  /// A tilted orbit round the face: a fine silver ellipse [rx] by [ry] face radii turned [turn] degrees, its far half
  /// drawn behind the face and its near half over it, with [orbs] of Moonfae's orbs (or Prismatic's hubs) riding it, all
  /// round once a loop ([speed] times).
  void orbit(double rx, double ry, {double turn = -18, int orbs = 1, double h = 0.16, int speed = 1, bool nebulaLine = true, double phase = 0}) {
    final rad = turn * math.pi / 180;
    Offset pt(double th) {
      final x = rx * r * math.cos(th), y = ry * r * math.sin(th);
      return o + Offset(x * math.cos(rad) - y * math.sin(rad), x * math.sin(rad) + y * math.cos(rad));
    }

    // The far half (th from pi to 2 pi, above in its own frame) behind, the near half over.
    final half = Path();
    final from = behind ? math.pi : 0.0;
    for (var i = 0; i <= 60; i++) {
      final p = pt(from + math.pi * i / 60);
      i == 0 ? half.moveTo(p.dx, p.dy) : half.lineTo(p.dx, p.dy);
    }
    if (nebulaLine) {
      c.drawPath(half, glow(magenta.withValues(alpha: 0.45), r * 0.05)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.07);
    }
    silverLine(half, 0.035, back: behind);
    for (var i = 0; i < orbs; i++) {
      final th = (phase + spin(speed) + i * 360 / orbs) * math.pi / 180;
      final near = math.sin(th) >= 0;
      if (near == behind) continue;
      final p = pt(th);
      c.save();
      c.translate(p.dx, p.dy);
      final k = h * (0.85 + 0.15 * math.sin(th));
      frame.moonfae ? _sig(PlateSig.fairy, k * 1.1)._orb() : _sig(PlateSig.holo, k)._hub();
      c.restore();
    }
  }

  /// Signal arcs out from [deg] on [dist] face radii: [n] of them, spread [spread] degrees, pulsing outward twice a
  /// loop; silver, the nebula's colours glowing between.
  void signal({double deg = 315, double dist = 1.0, int n = 3, double spread = 70, double step = 0.13, bool back = false}) {
    if (!_here(back)) return;
    final p = at(deg, dist);
    for (var i = 0; i < n; i++) {
      final rad = (i + 1) * step * r;
      final box = Rect.fromCircle(center: p, radius: rad);
      final arcPath = Path()..addArc(box, (deg - spread / 2) * math.pi / 180, spread * math.pi / 180);
      final pulse = t == null ? 0.7 : 0.35 + 0.65 * (0.5 + 0.5 * math.cos(2 * math.pi * (2 * t! / plateLoop - i / n)));
      c.drawPath(arcPath, glow([violet, magenta, rose][i % 3].withValues(alpha: 0.8 * pulse), r * 0.05)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.07);
      silverLine(arcPath, 0.032, back: back);
    }
    core(deg: deg, dist: dist, h: 0.2, back: back);
  }

  /// Bars round the face as a level meter's: [n] of them from [inner] face radii, rising and falling with the loop,
  /// filled with the galaxy, tipped with silver; over [sweep] degrees from [from].
  void meter(int n, double inner, double most, {double from = 0, double sweep = 360, double w = 4, bool back = false}) {
    if (!_here(back)) return;
    final bars = Path();
    final tips = <Path>[];
    for (var i = 0; i < n; i++) {
      final deg = from + (sweep == 360 ? i * 360 / n : i * sweep / (n - 1));
      final lvl = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(i * 1.7 + (t == null ? 0 : 2 * math.pi * 2 * t! / plateLoop) + math.sin(i * 0.6) * 2));
      final len = most * lvl;
      bars.addPath(arcBand(inner, inner + len, deg - w / 2, w), Offset.zero);
      tips.add(arcBand(inner + len, inner + len + 0.035, deg - w / 2, w));
    }
    panel(bars, back: back, gloss: false);
    for (final tip in tips) {
      _part(tip, chrome(tip.getBounds().inflate(r * 0.05)), stroke: edge * 0.8);
    }
  }

  /// A small Galaxy plate under the face, as a banner it stands on: the plate's blade in [rect] (face radii from the
  /// middle), the galaxy in it, the silver rails along its top and foot, the nebula's line along its top and bar under
  /// its end.
  void plate(Rect rect, {PlateBody body = PlateBody.blade, bool back = false, bool rails = true}) {
    if (!_here(back)) return;
    final b = Rect.fromLTRB(o.dx + rect.left * r, o.dy + rect.top * r, o.dx + rect.right * r, o.dy + rect.bottom * r);
    final h = b.height;
    final outline = bodyOutline(body, b, closed: true);
    c.drawPath(outline.shift(Offset(0, h * 0.07)), Paint()
      ..color = const Color(0x73000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.08));
    c.drawPath(outline, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = edge * 2
      ..color = _sigEdge);
    c.drawPath(outline, galaxy(b.inflate(h)));
    c.save();
    c.clipPath(outline);
    c.drawRect(Rect.fromLTRB(b.left, b.top, b.right, b.center.dy), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x38FFFFFF), Color(0x05FFFFFF)]).createShader(Rect.fromLTRB(b.left, b.top, b.right, b.center.dy)));
    c.drawRect(Rect.fromLTRB(b.left, b.top, b.right, b.top + h * 0.07), Paint()
      ..shader = LinearGradient(colors: [violet.withValues(alpha: 0.15), violet.withValues(alpha: 0.8), violet.withValues(alpha: 0.1), magenta.withValues(alpha: 0.75), magenta.withValues(alpha: 0.12), rose.withValues(alpha: 0.6), rose.withValues(alpha: 0.2)], stops: const [0, 0.18, 0.36, 0.55, 0.72, 0.88, 1]).createShader(b));
    c.drawRect(Rect.fromLTRB(b.right - h * 2.2, b.bottom - h * 0.13, b.right, b.bottom), Paint()..shader = LinearGradient(colors: [violet.withValues(alpha: 0), violet.withValues(alpha: 0.7), magenta.withValues(alpha: 0.75), rose.withValues(alpha: 0.35)]).createShader(Rect.fromLTRB(b.right - h * 2.2, b.top, b.right, b.bottom)));
    c.restore();
    if (rails) {
      for (final d in [-1.0, 1.0]) {
        final y = d < 0 ? b.top : b.bottom;
        final rail = Path()
          ..moveTo(b.left + h * 0.2, y + d * h * 0.08)
          ..lineTo(b.right - h * 0.2, y + d * h * 0.08)
          ..lineTo(b.right - h * 0.34, y - d * h * 0.08)
          ..lineTo(b.left + h * 0.34, y - d * h * 0.08)
          ..close();
        final rr = Rect.fromLTRB(b.left, y - h * 0.1, b.right, y + h * 0.1);
        _shadow(rail);
        _part(rail, chrome(rr));
        _catch(rail, rr);
      }
    }
  }

  /// A star of silver lines behind the face, its points [rad] face radii out: [points] of them, joined every [skip]th.
  void sigil(int points, double rad, {int skip = 2, double turn = -90, bool back = true, double w = 0.03, bool fill = true}) {
    if (!_here(back)) return;
    final p = Path();
    final pts = [for (var i = 0; i < points; i++) at(turn + i * 360 / points, rad)];
    // Each loop of the star (a six-pointed one is two triangles).
    final done = <int>{};
    for (var start = 0; start < points; start++) {
      if (done.contains(start)) continue;
      var i = start;
      p.moveTo(pts[i].dx, pts[i].dy);
      do {
        done.add(i);
        i = (i + skip) % points;
        p.lineTo(pts[i].dx, pts[i].dy);
      } while (i != start);
      p.close();
    }
    if (fill) {
      final points = Path.combine(PathOperation.difference, Path.from(p)..fillType = PathFillType.nonZero, Path()..addOval(Rect.fromCircle(center: o, radius: r * 0.98)));
      panel(points, back: back, gloss: false, strength: 0.95);
    }
    silverLine(p, w, back: back);
  }

  /// A chain of small silver links from [p0] to [p1].
  void chain(Offset p0, Offset p1, {double k = 0.035, bool back = false}) {
    if (!_here(back)) return;
    final d = p1 - p0;
    final n = (d.distance / (k * r * 2.2)).floor();
    for (var i = 0; i <= n; i++) {
      final p = p0 + d * (i / math.max(1, n));
      final box = Rect.fromCenter(center: p, width: k * r * (i.isEven ? 1.6 : 0.9), height: k * r * (i.isEven ? 1.0 : 1.7));
      c.drawOval(box, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, r * 0.022) + edge
        ..color = _sigEdge);
      c.drawOval(box, chrome(box)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, r * 0.022));
    }
  }

  /// Hexes of light, as Prismatic's wings are netted with, filling [p]: a visor, a field.
  void hexField(Path p, {double k = 0.07, bool back = false, double strength = 0.5}) {
    if (!_here(back)) return;
    final box = p.getBounds();
    c.drawPath(p, glow(a.withValues(alpha: 0.35 * strength), r * 0.08));
    c.drawPath(p, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [a.withValues(alpha: 0.55 * strength), a2.withValues(alpha: 0.15 * strength)]).createShader(box));
    c.save();
    c.clipPath(p);
    _sig(PlateSig.holo, 1.0).hexes(box.inflate(r * 0.1), k * r, a2.withValues(alpha: 0.4 * strength + 0.1));
    _sig(PlateSig.holo, 1.0).glint(Offset(box.left, box.top), Offset(box.right, box.bottom), 2, spectrum: true);
    c.restore();
    c.drawPath(p, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.7, r * 0.018)
      ..color = Color.lerp(a2, _white, 0.5)!);
  }

  /// A comet's tail of the galaxy round the face at [rad]: [w] thick at its head at [head] degrees, thinning and fading
  /// back round [sweep] degrees; the head goes round [speed] times a loop, the core at it.
  void comet(double rad, double w, {double head = 300, double sweep = 220, int speed = 1, bool back = false, bool clockwise = true}) {
    if (!_here(back)) return;
    final h0 = head + (clockwise ? spin(speed) : -spin(speed));
    final p = Path();
    const n = 48;
    final dir = clockwise ? -1.0 : 1.0;
    for (var i = 0; i <= n; i++) {
      final u = i / n;
      final p0 = at(h0 + dir * sweep * u, rad + w / 2 * (1 - u));
      i == 0 ? p.moveTo(p0.dx, p0.dy) : p.lineTo(p0.dx, p0.dy);
    }
    for (var i = n; i >= 0; i--) {
      final u = i / n;
      final p0 = at(h0 + dir * sweep * u, rad - w / 2 * (1 - u));
      p.lineTo(p0.dx, p0.dy);
    }
    p.close();
    final rot = clockwise ? h0 - sweep : h0;
    final sweepFade = <double>[];
    for (var i = 0; i <= 12; i++) {
      final u = i / 12 * 360;
      sweepFade.add(u <= sweep ? (clockwise ? u / sweep : 1 - u / sweep) : 0);
    }
    panel(p, back: back, fade: sweepFade, fadeFrom: rot, gloss: false);
    core(deg: h0, dist: rad, h: w * 1.1, back: back);
  }

  // ---- More shapes, for the second set.

  /// How far through the loop it is, 0 to 1 (0.7 for a still frame).
  double get loopAt => t == null ? 0.7 : (t! / plateLoop) % 1;

  /// A circle [rad] face radii across round [p] (the face's middle where not given).
  Path circle(double rad, [Offset? p]) => Path()..addOval(Rect.fromCircle(center: p ?? o, radius: rad * r));

  /// [outer] less [inner].
  Path ring(Path outer, Path inner) => Path.combine(PathOperation.difference, outer, inner);

  /// A regular polygon of [n] sides round [p], its corners [rad] face radii out, the first at [turn] degrees.
  Path polyAt(Offset p, int n, double rad, {double turn = -90}) {
    final path = Path();
    for (var i = 0; i < n; i++) {
      final a = (turn + i * 360 / n) * math.pi / 180;
      final pt = p + Offset(math.cos(a), math.sin(a)) * rad * r;
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    return path..close();
  }

  Path poly(int n, double rad, {double turn = -90}) => polyAt(o, n, rad, turn: turn);

  /// A band winding round the face from [from] round [sweep] degrees (backward where negative), its middle going from
  /// [r0] to [r1] face radii out and its width from [w0] to [w1].
  Path spiral(double from, double sweep, double r0, double r1, double w0, double w1) {
    const n = 48;
    final p = Path();
    for (var i = 0; i <= n; i++) {
      final u = i / n;
      final pt = at(from + sweep * u, r0 + (r1 - r0) * u + (w0 + (w1 - w0) * u) / 2);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    for (var i = n; i >= 0; i--) {
      final u = i / n;
      final pt = at(from + sweep * u, r0 + (r1 - r0) * u - (w0 + (w1 - w0) * u) / 2);
      p.lineTo(pt.dx, pt.dy);
    }
    return p..close();
  }

  /// [draw] mirrored across the face's upright middle.
  void mirrored(void Function() draw) {
    c.save();
    c.translate(o.dx, 0);
    c.scale(-1, 1);
    c.translate(-o.dx, 0);
    draw();
    c.restore();
  }

  /// A fine silver circle round the face at [rad].
  void silverRing(double rad, double w, {bool back = false}) => silverLine(circle(rad), w, back: back);

  // ---- Wings bent round the ring, and hex light run over it.

  /// Angles [from] to [from] + [sweep] (either way round) as a sweep gradient's span.
  Shader _along(double from, double sweep, List<Color> colors, {List<double>? stops}) {
    final lo = math.min(from, from + sweep), hi = math.max(from, from + sweep);
    return SweepGradient(
      center: Alignment.center,
      startAngle: 0,
      endAngle: (hi - lo) * math.pi / 180,
      colors: sweep >= 0 ? colors : colors.reversed.toList(),
      stops: stops == null ? null : (sweep >= 0 ? stops : stops.reversed.map((s) => 1 - s).toList()),
      transform: GradientRotation(lo * math.pi / 180),
    ).createShader(Rect.fromCircle(center: o, radius: r * 2));
  }

  /// One of Prismatic's wings bent to lie along the ring: rooted at [from] degrees, reaching round [sweep] degrees
  /// (backward where negative), its trailing edge hugging the ring at [rIn] face radii and its leading edge swelling
  /// out to [rOut]. Netted with hexes, layered with feather lines that follow the curve, rimmed with light, beating
  /// a little round its root and a spectrum glint running out along it twice a loop.
  void bentWing({required double from, required double sweep, double rIn = 1.03, double rOut = 1.36, bool back = false, double phase = 0}) {
    if (!_here(back)) return;
    final sw = sweep * (1 + 0.04 * wave(5, phase));
    final depth = rOut - rIn;
    // Narrow at the root, widest a fifth of the way along, tapering to a fine tip, as the plate's wing.
    double outer(double u) => rIn + depth * math.pow(math.sin(math.pi * math.pow(u, 0.45)), 0.9).toDouble();
    const n = 48;
    final wing = Path();
    for (var i = 0; i <= n; i++) {
      final u = i / n;
      final p = at(from + sw * u, outer(u));
      i == 0 ? wing.moveTo(p.dx, p.dy) : wing.lineTo(p.dx, p.dy);
    }
    // The trailing edge in scallops back along the ring to the root.
    const scallops = 6;
    for (var s = scallops; s > 0; s--) {
      final u0 = s / scallops, u1 = (s - 1) / scallops;
      for (var j = 1; j <= 8; j++) {
        final u = u0 + (u1 - u0) * j / 8;
        final bump = math.sin(math.pi * j / 8) * (outer(u) - rIn) * 0.2;
        final p = at(from + sw * u, rIn + bump);
        wing.lineTo(p.dx, p.dy);
      }
    }
    wing.close();
    final box = wing.getBounds();
    c.drawPath(wing, glow(a.withValues(alpha: 0.4), r * 0.05));
    c.drawPath(wing, Paint()..shader = _along(from, sw, [a.withValues(alpha: 0.75), a.withValues(alpha: 0.4), a2.withValues(alpha: 0.1)]));
    c.save();
    c.clipPath(wing);
    _sig(PlateSig.holo, 1.0).hexes(box.inflate(r * 0.1), r * 0.06, a2.withValues(alpha: 0.35));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.5, r * 0.012)
      ..color = a2.withValues(alpha: 0.7);
    for (final f in [0.3, 0.55, 0.8]) {
      final q = Path();
      for (var i = 0; i <= n; i++) {
        final u = i / n;
        final p = at(from + sw * u, rIn + (outer(u) - rIn) * f);
        i == 0 ? q.moveTo(p.dx, p.dy) : q.lineTo(p.dx, p.dy);
      }
      c.drawPath(q, line);
    }
    for (var s = 1; s < scallops; s++) {
      final u = s / scallops;
      c.drawLine(at(from + sw * u, rIn), at(from + sw * (u - 0.08), outer(u - 0.08)), line);
    }
    if (t != null) {
      final u = ((t! / plateLoop * 2 + phase) % 1) * 1.4 - 0.2;
      final head = from + sw * u;
      c.drawCircle(o, r * 2, Paint()
        ..shader = _along(head - 16, 32, const [Color(0x00FFFFFF), Color(0x665FE3FF), Color(0x80FFFFFF), Color(0x66FF6AD5), Color(0x55FFE94D), Color(0x00FFFFFF)]));
    }
    c.restore();
    c.drawPath(wing, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.7, r * 0.02)
      ..strokeJoin = StrokeJoin.round
      ..color = Color.lerp(a2, _white, 0.5)!);
  }

  /// One of Moonfae's lobes bent along the ring: rooted at [from], reaching round [sweep] degrees, [width] face radii
  /// at its widest, mostly outward of [rIn]. Iridescent, veined along its length, rimmed with light, fluttering.
  void bentLobe({required double from, required double sweep, double rIn = 1.04, double width = 0.3, bool back = false, double phase = 0}) {
    if (!_here(back)) return;
    final w = width * (1 - 0.1 * (0.5 - 0.5 * wave(5, phase)));
    final sw = sweep * (1 + 0.03 * wave(5, phase));
    double bulge(double u) => math.pow(math.sin(math.pi * math.pow(u, 0.7)), 0.8).toDouble();
    const n = 48;
    final lobe = Path();
    for (var i = 0; i <= n; i++) {
      final u = i / n;
      final p = at(from + sw * u, rIn + w * bulge(u));
      i == 0 ? lobe.moveTo(p.dx, p.dy) : lobe.lineTo(p.dx, p.dy);
    }
    for (var i = n; i >= 0; i--) {
      final u = i / n;
      final p = at(from + sw * u, rIn - w * 0.18 * bulge(u));
      lobe.lineTo(p.dx, p.dy);
    }
    lobe.close();
    const lilac = Color(0xFFD9B3FF);
    c.drawPath(lobe, glow(a.withValues(alpha: 0.5), r * 0.06));
    c.drawPath(lobe, Paint()..shader = _along(from, sw, [a.withValues(alpha: 0.85), a2.withValues(alpha: 0.6), lilac.withValues(alpha: 0.45)], stops: const [0, 0.55, 1]));
    c.save();
    c.clipPath(lobe);
    for (final f in [0.2, 0.5, 0.8]) {
      final q = Path();
      for (var i = 0; i <= n; i++) {
        final u = i / n;
        final p = at(from + sw * u * (0.6 + f * 0.4), rIn + w * bulge(u) * f);
        i == 0 ? q.moveTo(p.dx, p.dy) : q.lineTo(p.dx, p.dy);
      }
      c.drawPath(q, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.5, r * 0.012)
        ..color = const Color(0x8CFFFFFF));
    }
    if (t != null) {
      final u = ((t! / plateLoop + phase) % 1) * 1.4 - 0.2;
      c.drawCircle(o, r * 2, Paint()..shader = _along(from + sw * u - 14, 28, const [Color(0x00FFFFFF), Color(0x70FFFFFF), Color(0x00FFFFFF)]));
    }
    c.restore();
    c.drawPath(lobe, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.7, r * 0.018)
      ..strokeJoin = StrokeJoin.round
      ..color = Color.lerp(a, _white, 0.6)!);
  }

  /// Prismatic's hex net laid over [band] and lit by a sweep going round [speed] times a loop: bright at its leading
  /// edge, [width] degrees of it fading behind, a spectrum glint at its head; the net faintly there all round.
  void hexSweep(Path band, {int speed = 1, double width = 90, double phase = 0, bool back = false, double faint = 0.12, double k = 0.065}) {
    if (!_here(back)) return;
    final head = 270 + phase + spin(speed);
    final box = band.getBounds().inflate(r * 0.1);
    final all = Rect.fromCircle(center: o, radius: r * 2);
    final hex = _sig(PlateSig.holo, 1.0);
    c.save();
    c.clipPath(band);
    if (faint > 0) hex.hexes(box, k * r, a2.withValues(alpha: faint));
    c.saveLayer(all, Paint());
    c.drawRect(all, Paint()..color = a.withValues(alpha: 0.45));
    hex.hexes(box, k * r, a2.withValues(alpha: 0.95));
    hex.hexes(box, k * r, a.withValues(alpha: 0.6));
    c.drawRect(all, Paint()
      ..blendMode = BlendMode.dstIn
      ..shader = _along(head - width, width + 6, const [Color(0x00FFFFFF), Color(0x40FFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)], stops: const [0, 0.55, 0.94, 1]));
    c.restore();
    c.drawCircle(o, r * 2, Paint()
      ..blendMode = BlendMode.plus
      ..shader = _along(head - 12, 16, const [Color(0x00FFFFFF), Color(0x405FE3FF), Color(0x55FFFFFF), Color(0x40FF6AD5), Color(0x00FFFFFF)]));
    c.restore();
  }

  /// Prismatic's hex net over [band] lit by a ring of light washing outward through it twice a loop.
  void hexWave(Path band, {bool back = false, double k = 0.065, int beats = 2}) {
    if (!_here(back)) return;
    final u = t == null ? 0.5 : (t! / plateLoop * beats) % 1;
    final box = band.getBounds().inflate(r * 0.1);
    final reach = r * 1.6;
    final all = Rect.fromCircle(center: o, radius: reach);
    final hex = _sig(PlateSig.holo, 1.0);
    c.save();
    c.clipPath(band);
    hex.hexes(box, k * r, a2.withValues(alpha: 0.12));
    c.saveLayer(all, Paint());
    c.drawRect(all, Paint()..color = a.withValues(alpha: 0.4));
    hex.hexes(box, k * r, a2.withValues(alpha: 0.95));
    final p = (0.85 + 0.6 * u) / 1.6;
    c.drawRect(all, Paint()
      ..blendMode = BlendMode.dstIn
      ..shader = RadialGradient(colors: const [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)], stops: [math.max(0, p - 0.09), p, math.min(1, p + 0.05)]).createShader(all));
    c.restore();
    c.restore();
  }

  /// A fade round a whole turn for [panel]: full at the end of a [sweep] degree run, nothing before it.
  static List<double> trail(double sweep, {bool rising = true}) => [
        for (var i = 0; i <= 24; i++) (i * 15.0) <= sweep ? (rising ? i * 15.0 / sweep : 1 - i * 15.0 / sweep) : 0,
      ];
}

/// The candidates, ninety approaches built from the Galaxy plate's parts.
final List<AvatarFrame> avatarFrames = _avatarFrames();

List<AvatarFrame> _avatarFrames() {
  const holo = PlateSig.holo, fairy = PlateSig.fairy;
  return [
    // ---- Rings.
    AvatarFrame('orbit', 'Orbit', 'The Galaxy plate bent into a ring: its panel all round, its two silver rails over the top and under the foot, the hub at the chin.', (k) {
      k.band(AvShape.circle, 0.98, 1.16);
      k.nebula(1.13, 0.05, 200, 140);
      k.rails(1.1, 1.22, sweep: 96);
      k.hub(deg: 90, dist: 1.1, h: 0.3);
      k.stars(7, 1.2, 1.4, from: 200, sweep: 140, salt: 2);
    }),
    AvatarFrame('moonfae-ring', 'Moonfae Ring', 'The same ring with Moonfae\'s fairy wings lifting off its upper shoulders and the orb set at its crown.', (k) {
      k.wings(fairy, deg: 200, dist: 0.88, h: 0.36, tilt: 8);
      k.band(AvShape.circle, 0.98, 1.14);
      k.nebula(1.11, 0.05, 20, 140);
      k.rails(1.08, 1.2, sweep: 80, turn: 0);
      k.orb(deg: 270, dist: 1.1, h: 0.36);
      k.specks(14, 1.15, 1.4, from: 180, sweep: 180);
    }, moonfae: true),
    AvatarFrame('thin-rails', 'Rails Only', 'Level two as a ring: no panel at all, only the plate\'s silver rails over and under the face and the nebula line between them.', (k) {
      k.nebula(1.05, 0.06, 0, 360);
      k.rail(1.0, 1.13, 200, 140);
      k.rail(1.0, 1.13, 20, 140);
    }),
    AvatarFrame('double-ring', 'Twin Orbit', 'Two fine galaxy rings with stars caught between them, held together by four short rails.', (k) {
      k.band(AvShape.circle, 0.99, 1.06);
      k.band(AvShape.circle, 1.22, 1.29);
      k.stars(14, 1.08, 1.2, salt: 4, size: 0.06);
      for (final d in [270.0, 0.0, 90.0, 180.0]) {
        k.rail(1.0, 1.29, d - 9, 18, bevel: 2);
      }
    }),
    AvatarFrame('thick-portal', 'Portal', 'A deep band of the galaxy, a silver rim inside and out, the nebula burning along its inner edge: a gate the face looks out of.', (k) {
      k.band(AvShape.circle, 0.98, 1.3);
      k.nebula(1.02, 0.07, 0, 360);
      k.silverLine(Path()..addOval(Rect.fromCircle(center: k.o, radius: k.r * 0.99)), 0.03);
      k.silverLine(Path()..addOval(Rect.fromCircle(center: k.o, radius: k.r * 1.3)), 0.035);
      k.stars(5, 1.08, 1.22, salt: 9, size: 0.05);
    }),
    AvatarFrame('segments', 'Segments', 'The ring broken into eight panels of galaxy, each with its own bevelled rail on top, orbs in the gaps.', (k) {
      for (var i = 0; i < 8; i++) {
        k.arc(0.99, 1.15, i * 45 + 5, 35, bevel: 3);
        k.rail(1.15, 1.2, i * 45 + 8, 29, bevel: 2);
      }
      for (var i = 0; i < 8; i++) {
        k.gem(k.at(i * 45 + 2.5, 1.08), 0.03);
      }
    }, moonfae: true),
    AvatarFrame('comet', 'Comet', 'A comet of the galaxy chasing round the face, its tail thinning and fading behind it, the hub at its head.', (k) {
      k.comet(1.12, 0.2, head: 300, sweep: 250);
      k.specks(10, 1.0, 1.35);
    }),
    AvatarFrame('nebula-veil', 'Nebula Veil', 'The galaxy gathering at the foot and thinning away up both sides, no metal at all, stars rising off it.', (k) {
      k.band(AvShape.circle, 0.98, 1.24, fade: const [0.9, 1, 0.9, 0.4, 0, 0, 0, 0.4, 0.9], fadeFrom: 0);
      k.stars(9, 1.0, 1.38, from: 200, sweep: 140, salt: 5);
    }, moonfae: true),
    AvatarFrame('gem-crown-ring', 'Jewelled', 'A slim galaxy ring set with twelve gems, the Filigree frame\'s, a diamond at the top.', (k) {
      k.band(AvShape.circle, 0.99, 1.1);
      k.gems(12, 1.045, k: 0.032);
      k.diamond(270, 1.16, 0.08);
    }, moonfae: true),
    // ---- Wings.
    AvatarFrame('seraph', 'Seraph', 'Three pairs of Prismatic\'s wings fanned behind the face, high, level and low, round a thin silver ring.', (k) {
      k.wings(holo, deg: 222, dist: 0.8, h: 0.3, tilt: 26);
      k.wings(holo, deg: 180, dist: 0.84, h: 0.34);
      k.wings(holo, deg: 140, dist: 0.8, h: 0.27, tilt: -26);
      k.silverLine(Path()..addOval(Rect.fromCircle(center: k.o, radius: k.r * 1.01)), 0.04);
      k.hub(deg: 270, dist: 1.02, h: 0.24);
    }),
    AvatarFrame('guardian', 'Guardian', 'Prismatic\'s wings raised over the head and curving down round it, as wings fold over a shoulder.', (k) {
      k.wings(holo, deg: 200, dist: 0.78, h: 0.38, tilt: 38);
      k.band(AvShape.circle, 0.98, 1.08, clip: k.sector(10, 160));
      k.rails(1.04, 1.13, sweep: 70);
      k.hub(deg: 270, dist: 1.04, h: 0.28);
    }),
    AvatarFrame('collar', 'Collar', 'The wings turned down from the chin, as a collar, the hub at its clasp and a crescent of galaxy above.', (k) {
      k.wings(holo, deg: 140, dist: 0.8, h: 0.37, tilt: -24);
      k.arc(0.99, 1.12, 190, 160, bevel: 6);
      k.rail(1.12, 1.18, 200, 140);
      k.hub(deg: 90, dist: 1.04, h: 0.32);
    }),
    AvatarFrame('butterfly', 'Butterfly', 'Moonfae\'s four lobes opened wide behind the face, only an orb at the brow and a dusting of light: the wings are the frame.', (k) {
      k.wings(fairy, deg: 180, dist: 0.7, h: 0.42, tilt: 0);
      k.orb(deg: 270, dist: 1.0, h: 0.34);
      k.specks(16, 1.0, 1.4);
    }, moonfae: true),
    AvatarFrame('quad', 'Crosswing', 'Four of Prismatic\'s wings in an X, two up and two down, the hub at each meeting point with the ring.', (k) {
      k.wings(holo, deg: 225, dist: 0.82, h: 0.31, tilt: 0, flip: true);
      k.band(AvShape.circle, 0.98, 1.08);
      for (final d in [225.0, 315.0, 45.0, 135.0]) {
        k.hub(deg: d, dist: 1.03, h: 0.18);
      }
    }),
    AvatarFrame('lone-wing', 'Lone Wing', 'One side only: a single great Prismatic wing at the left, the plate\'s ring broken to let it through, the right side bare but for its rail.', (k) {
      k.wings(holo, deg: 180, dist: 0.95, h: 0.4, mirror: false);
      k.arc(0.99, 1.13, 220, 280, bevel: 4);
      k.rail(1.13, 1.2, 290, 140);
      k.hub(deg: 180, dist: 1.0, h: 0.3);
    }),
    AvatarFrame('fae-crown', 'Fae Crown', 'Moonfae\'s small wings rising from the top of the head as a crown, a crescent of galaxy under them, filigree curling off its ends.', (k) {
      k.wings(fairy, deg: 245, dist: 1.06, h: 0.25, tilt: 22);
      k.arc(0.99, 1.11, 200, 140, bevel: 4);
      k.filigree(1.16, 200, 140, leaf: false);
      k.orb(deg: 270, dist: 1.08, h: 0.3);
    }, moonfae: true),
    AvatarFrame('angel-low', 'Ascend', 'Wings springing from low at the sides and sweeping up past the ears, a galaxy cradle under the chin.', (k) {
      k.wings(holo, deg: 160, dist: 0.82, h: 0.36, tilt: 58);
      k.arc(0.99, 1.14, 30, 120, bevel: 5);
      k.rail(1.14, 1.2, 40, 100);
      k.hub(deg: 90, dist: 1.07, h: 0.26);
    }),
    AvatarFrame('aurora-wings', 'Great Fae', 'Moonfae\'s wings at their largest, reaching to the frame\'s edge from a thin silver ring, stars all round.', (k) {
      k.wings(fairy, deg: 185, dist: 0.95, h: 0.36, tilt: 0);
      k.silverLine(Path()..addOval(Rect.fromCircle(center: k.o, radius: k.r * 1.01)), 0.03);
      k.orb(deg: 185, dist: 1.0, h: 0.2);
      k.orb(deg: 355, dist: 1.0, h: 0.2);
      k.stars(8, 1.1, 1.4, salt: 6);
    }, moonfae: true),
    AvatarFrame('heart-wings', 'Embrace', 'Moonfae\'s wings rising up both sides and arching in over the head, the face held between them, filigree under the chin.', (k) {
      k.wings(fairy, deg: 172, dist: 0.96, h: 0.36, tilt: 74);
      k.filigree(1.08, 40, 100, leaf: true, inward: false);
      k.orb(deg: 270, dist: 1.2, h: 0.26);
      k.specks(12, 1.0, 1.4, from: 180, sweep: 180);
    }, moonfae: true),
    // ---- Shapes.
    AvatarFrame('hex-gate', 'Hex Gate', 'The ring made a hexagon, as Prismatic\'s hub is: galaxy panels on its six sides, silver rails on the top and foot, a hub at its left and right points.', (k) {
      k.band(AvShape.hex, 1.12, 1.3);
      k.rail(1.24, 1.35, 240, 60, bevel: 6);
      k.rail(1.24, 1.35, 60, 60, bevel: 6);
      k.hub(deg: 0, dist: 1.22, h: 0.22);
      k.hub(deg: 180, dist: 1.22, h: 0.22);
    }),
    AvatarFrame('diamond', 'Diamond', 'An angular diamond of galaxy round the face, the nebula along its edges, Prismatic\'s wings out of its side points.', (k) {
      k.wings(holo, deg: 180, dist: 1.22, h: 0.22);
      k.band(AvShape.diamond, 1.2, 1.38);
      k.nebula(1.12, 0.05, 0, 360, clip: Path.combine(PathOperation.difference, k.shape(AvShape.diamond, 1.38), k.shape(AvShape.diamond, 1.2)));
      k.hub(deg: 270, dist: 1.28, h: 0.2);
      k.hub(deg: 90, dist: 1.28, h: 0.2);
    }),
    AvatarFrame('octagon', 'Octagon', 'A hard-edged octagon in the plate\'s blade angles, rails on four of its sides and a gem at each corner.', (k) {
      k.band(AvShape.oct, 1.06, 1.24);
      for (final d in [270.0, 0.0, 90.0, 180.0]) {
        k.rail(1.17, 1.3, d - 14, 28, bevel: 3);
      }
      k.gems(8, 1.17, from: 0, k: 0.028);
    }),
    AvatarFrame('shield', 'Crest', 'A heraldic shield of galaxy with the face set high in it, the Filigree frame\'s scroll over its top and a gem at its point.', (k) {
      final shield = Path.combine(PathOperation.difference, k.shape(AvShape.shield, 1.3), Path()..addOval(Rect.fromCircle(center: k.o, radius: k.r * 0.98)));
      k.panel(shield, back: true);
      k.filigree(1.08, 210, 120, leaf: true);
      k.gem(k.at(90, 1.32), 0.045);
    }, moonfae: true),
    AvatarFrame('square', 'Card', 'A rounded square of galaxy as a player card, rails top and bottom, the nebula\'s bar under its right end.', (k) {
      k.band(AvShape.square, 1.1, 1.3);
      k.bar(k.o + Offset(-k.r * 0.7, -k.r * 1.26), k.o + Offset(k.r * 0.7, -k.r * 1.26), 0.07);
      k.bar(k.o + Offset(-k.r * 0.7, k.r * 1.26), k.o + Offset(k.r * 0.7, k.r * 1.26), 0.07);
      k.nebula(1.15, 0.08, 20, 50, clip: Path.combine(PathOperation.difference, k.shape(AvShape.square, 1.3), k.shape(AvShape.square, 1.1)));
    }),
    AvatarFrame('chevrons', 'Chevrons', 'Two angular galaxy chevrons pointing in at the face from either side, silver edged: the plate\'s blade ends, facing.', (k) {
      for (final side in [-1.0, 1.0]) {
        final x = side * k.r;
        final p = Path()
          ..moveTo(k.o.dx + x * 1.42, k.o.dy - k.r * 0.95)
          ..lineTo(k.o.dx + x * 1.02, k.o.dy)
          ..lineTo(k.o.dx + x * 1.42, k.o.dy + k.r * 0.95)
          ..lineTo(k.o.dx + x * 1.22, k.o.dy + k.r * 0.95)
          ..lineTo(k.o.dx + x * 0.84, k.o.dy)
          ..lineTo(k.o.dx + x * 1.22, k.o.dy - k.r * 0.95)
          ..close();
        k.panel(Path.combine(PathOperation.difference, p, Path()..addOval(Rect.fromCircle(center: k.o, radius: k.r * 0.98))), back: false);
      }
      k.rails(1.0, 1.08, sweep: 70);
    }),
    AvatarFrame('corners', 'Brackets', 'No ring at all: four silver corner brackets as the Brackets plate\'s, the galaxy filling only their angles.', (k) {
      for (final (sx, sy) in [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)]) {
        final cx = k.o.dx + sx * k.r * 1.2, cy = k.o.dy + sy * k.r * 1.2;
        final l = k.r * 0.5;
        final p = Path()
          ..moveTo(cx, cy - sy * l)
          ..lineTo(cx, cy)
          ..lineTo(cx - sx * l, cy);
        final fill = Path()
          ..moveTo(cx, cy - sy * l)
          ..lineTo(cx, cy)
          ..lineTo(cx - sx * l, cy)
          ..close();
        k.panel(fill, gloss: false);
        k.silverLine(p, 0.07);
      }
      k.stars(4, 1.25, 1.4, salt: 7);
    }),
    // ---- Crescents and arcs.
    AvatarFrame('crescent-moon', 'Crescent', 'A moon\'s crescent of galaxy at the left, thick at its middle and thinning to points, filigree along it, Moonfae\'s wing out of its back.', (k) {
      k.wing(fairy, deg: 180, dist: 1.15, h: 0.36, up: true);
      k.wing(fairy, deg: 180, dist: 1.15, h: 0.36, up: false);
      final outer = Path()..addOval(Rect.fromCircle(center: k.o.translate(-k.r * 0.2, 0), radius: k.r * 1.2));
      final inner = Path()..addOval(Rect.fromCircle(center: k.o, radius: k.r * 0.98));
      k.panel(Path.combine(PathOperation.difference, outer, inner));
      k.filigree(1.27, 140, 80, leaf: true);
    }, moonfae: true),
    AvatarFrame('parentheses', 'Parentheses', 'Two galaxy arcs at the left and right as brackets, scroll curling from each end, nothing over or under the face.', (k) {
      k.arc(0.99, 1.13, 130, 100, bevel: 6);
      k.arc(0.99, 1.13, 310, 100, bevel: 6);
      k.filigree(1.18, 130, 100, leaf: false);
      k.filigree(1.18, 310, 100, leaf: false);
    }, moonfae: true),
    AvatarFrame('top-arc', 'Arch', 'One wide arch of the plate over the head, its rails and nebula line, the hub on its keystone; the face open below.', (k) {
      k.arc(0.99, 1.18, 190, 160, bevel: 8);
      k.nebula(1.14, 0.05, 190, 160);
      k.rail(1.14, 1.25, 205, 130);
      k.hub(deg: 270, dist: 1.12, h: 0.3);
    }),
    AvatarFrame('cradle', 'Cradle', 'The plate as a cradle under the face, its rails and nebula line, Prismatic\'s wings spreading from its ends.', (k) {
      k.wings(holo, deg: 160, dist: 0.92, h: 0.33, tilt: -12);
      k.arc(0.99, 1.18, 10, 160, bevel: 8);
      k.nebula(1.14, 0.05, 10, 160);
      k.rail(1.14, 1.25, 25, 130);
      k.hub(deg: 90, dist: 1.12, h: 0.28);
    }),
    AvatarFrame('split', 'Split', 'Half and half: the left side a galaxy band, the right side two silver rails with the nebula between, meeting at hubs top and bottom.', (k) {
      k.arc(0.99, 1.16, 90, 180, bevel: 0);
      k.rail(0.99, 1.05, 272, 176, bevel: 0);
      k.rail(1.1, 1.16, 272, 176, bevel: 0);
      k.nebula(1.075, 0.04, 272, 176);
      k.hub(deg: 270, dist: 1.08, h: 0.22);
      k.hub(deg: 90, dist: 1.08, h: 0.22);
    }),
    AvatarFrame('eclipse', 'Eclipse', 'Two crescents offset, galaxy and silver, as a moon passing over a star: light round the face only where they part.', (k) {
      k.halo(1.08, w: 0.1, strength: 0.7);
      final g = Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: k.o.translate(-k.r * 0.12, -k.r * 0.06), radius: k.r * 1.2)), Path()..addOval(Rect.fromCircle(center: k.o, radius: k.r * 0.98)));
      k.panel(g);
      k.silverLine(Path()..addArc(Rect.fromCircle(center: k.o.translate(k.r * 0.1, k.r * 0.05), radius: k.r * 1.14), -0.6, 2.4), 0.05);
      k.stars(5, 1.2, 1.4, from: 280, sweep: 140, salt: 8);
    }),
    // ---- Space.
    AvatarFrame('halo-disc', 'Galaxy Halo', 'A whole disc of the galaxy behind the head, softening at its rim, a fine silver ring and the stars of level five.', (k) {
      k.disc(1.4);
      k.silverLine(Path()..addOval(Rect.fromCircle(center: k.o, radius: k.r * 1.0)), 0.035);
      k.stars(9, 1.05, 1.38, salt: 10);
    }, moonfae: true),
    AvatarFrame('planet-ring', 'Planet', 'A tilted planet\'s ring round the face, behind it at the far side and over it at the near, an orb riding it.', (k) {
      k.orbit(1.38, 0.42, turn: -16, orbs: 1, h: 0.16);
      k.stars(6, 1.1, 1.38, salt: 11, size: 0.05);
    }, moonfae: true),
    AvatarFrame('gyroscope', 'Gyroscope', 'Two orbits crossing round the face, each with a hub riding it in opposite directions.', (k) {
      k.orbit(1.36, 0.36, turn: 28, orbs: 1, h: 0.14);
      k.orbit(1.36, 0.36, turn: -28, orbs: 1, h: 0.14, phase: 180);
    }),
    AvatarFrame('orrery', 'Orrery', 'Three orbits of rising size round the face, an orb on each going round at its own pace, as an orrery\'s planets.', (k) {
      k.orbit(1.12, 1.12, turn: 0, orbs: 1, h: 0.12, speed: 3, nebulaLine: false);
      k.orbit(1.28, 1.28, turn: 0, orbs: 1, h: 0.14, speed: 2, phase: 120, nebulaLine: false);
      k.orbit(1.4, 1.4, turn: 0, orbs: 1, h: 0.16, speed: 1, phase: 240, nebulaLine: true);
    }, moonfae: true),
    AvatarFrame('starfield', 'Starfield', 'Only the fifth level\'s stars, many of them, twinkling in a ring round the face, and the nebula glowing faint beneath.', (k) {
      k.nebula(1.12, 0.22, 0, 360, back: true);
      k.stars(22, 1.04, 1.4, salt: 12, size: 0.06);
      k.specks(16, 1.0, 1.4);
    }),
    AvatarFrame('sun', 'Starburst', 'Silver rays bursting from behind a galaxy ring, long and short by turns, as the plate\'s chrome catching light.', (k) {
      k.rays(16, 1.05, 1.42, 9, alt: 0.15);
      k.band(AvShape.circle, 0.98, 1.1);
      k.nebula(1.07, 0.04, 0, 360);
    }),
    // ---- Uplink.
    AvatarFrame('signal', 'Broadcast', 'Uplink\'s signal: arcs pulsing out from the hub at the upper right, silver with the nebula glowing between, a galaxy band under them.', (k) {
      k.band(AvShape.circle, 0.98, 1.1);
      k.signal(deg: 315, dist: 1.04, n: 3, spread: 84, step: 0.12);
      k.stars(4, 1.15, 1.38, from: 100, sweep: 140, salt: 15);
    }),
    AvatarFrame('meter', 'Wavelength', 'A level meter of galaxy bars round the face, rising and falling, silver-tipped: Uplink\'s waveform as a ring.', (k) {
      k.band(AvShape.circle, 0.98, 1.04);
      k.meter(40, 1.06, 0.3, w: 4.5);
    }),
    AvatarFrame('uplink-bar', 'Signature', 'The Galaxy plate itself, small, set under the face as a banner: blade, rails, the nebula line and bar, a hub on its left end.', (k) {
      k.band(AvShape.circle, 0.98, 1.06);
      k.plate(const Rect.fromLTRB(-0.95, 0.88, 1.05, 1.24));
      k.hub(deg: 125, dist: 1.22, h: 0.26);
    }),
    AvatarFrame('banner-wings', 'Herald', 'The plate under the face with Prismatic\'s wings opening from both of its ends, the hub at its middle.', (k) {
      k.wings(holo, deg: 150, dist: 1.02, h: 0.32, tilt: -18);
      k.plate(const Rect.fromLTRB(-0.95, 0.9, 0.95, 1.22), body: PlateBody.facet);
      k.hub(deg: 90, dist: 1.06, h: 0.26);
    }),
    AvatarFrame('visor', 'Hexfield', 'A ring of Prismatic\'s hex-netted light in place of the galaxy, a spectrum glint running round it, silver rails over it.', (k) {
      k.hexField(Path.combine(PathOperation.difference, k.shape(AvShape.circle, 1.22), k.shape(AvShape.circle, 0.99)), k: 0.06);
      k.rails(1.18, 1.27, sweep: 90);
    }),
    // ---- Ornament.
    AvatarFrame('filigree-wreath', 'Filigree', 'The Filigree frame all round: scrollwork in four arcs, each curling at its ends round a gem, diamonds at the four points, a thin galaxy band beneath.', (k) {
      k.band(AvShape.circle, 0.99, 1.06);
      for (var i = 0; i < 4; i++) {
        k.filigree(1.12, i * 90 + 8, 74, leaf: false, curl: 0.1);
      }
      for (var i = 0; i < 4; i++) {
        k.diamond(i * 90 + 45, 1.12, 0.06);
      }
    }, moonfae: true),
    AvatarFrame('sigil', 'Sigil', 'A six-pointed star of silver behind the face, its points filled with the galaxy, a gem where each meets the ring.', (k) {
      k.sigil(6, 1.42, skip: 2, w: 0.03);
      k.silverLine(Path()..addOval(Rect.fromCircle(center: k.o, radius: k.r * 1.0)), 0.035);
      k.gems(6, 1.0, from: 300, k: 0.03);
    }, moonfae: true),
    AvatarFrame('pendant', 'Pendant', 'The face worn as a pendant: a chain over the top meeting at a clasp, an orb hanging under the chin from a short drop.', (k) {
      k.band(AvShape.circle, 0.98, 1.08);
      k.chain(k.at(225, 1.08), k.at(250, 1.3), k: 0.04);
      k.chain(k.at(315, 1.08), k.at(290, 1.3), k: 0.04);
      k.chain(k.at(250, 1.3), k.at(290, 1.3), k: 0.04);
      k.diamond(270, 1.32, 0.07);
      k.chain(k.at(90, 1.08), k.at(90, 1.22), k: 0.035);
      k.orb(deg: 90, dist: 1.3, h: 0.32);
    }, moonfae: true),
    AvatarFrame('crown', 'Crown', 'A crown of the plate\'s silver: five spikes up from a galaxy band, a hub at the tallest, gems at the others.', (k) {
      k.rays(5, 1.04, 1.42, 18, from: 270, sweep: 120, alt: 0.12, back: true);
      k.band(AvShape.circle, 0.98, 1.1);
      k.rails(1.06, 1.14, sweep: 60);
      k.hub(deg: 270, dist: 1.34, h: 0.18);
      for (final d in [240.0, 300.0]) {
        k.gem(k.at(d, 1.27), 0.04);
      }
    }),
    AvatarFrame('throne', 'Dais', 'An angular base under the face, the plate\'s chevron cut, with its rails, and Prismatic\'s wings lifting from behind it.', (k) {
      k.wings(holo, deg: 196, dist: 0.76, h: 0.39, tilt: 22);
      k.plate(const Rect.fromLTRB(-1.0, 0.78, 1.0, 1.2), body: PlateBody.chevron);
      k.stars(5, 1.1, 1.38, from: 200, sweep: 140, salt: 13);
    }),
    AvatarFrame('blades', 'Shards', 'The ring cut into angular galaxy shards, each a different length, leaning like blades round the face, silver edged.', (k) {
      for (var i = 0; i < 9; i++) {
        final d = i * 40.0 + 10;
        final out = 1.18 + (i % 3) * 0.08;
        final p = Path()
          ..moveTo(k.at(d, 0.99).dx, k.at(d, 0.99).dy)
          ..lineTo(k.at(d + 6, out).dx, k.at(d + 6, out).dy)
          ..lineTo(k.at(d + 30, out - 0.06).dx, k.at(d + 30, out - 0.06).dy)
          ..lineTo(k.at(d + 26, 0.99).dx, k.at(d + 26, 0.99).dy)
          ..close();
        k.panel(p);
        k.silverLine(Path()
          ..moveTo(k.at(d + 6, out).dx, k.at(d + 6, out).dy)
          ..lineTo(k.at(d + 30, out - 0.06).dx, k.at(d + 30, out - 0.06).dy), 0.03);
      }
    }),
    AvatarFrame('level-five', 'Ascension', 'All five of the plate\'s levels round one face: galaxy, rails, hub, Prismatic\'s wings and stars, each a ring further out.', (k) {
      k.wings(holo, deg: 180, dist: 0.88, h: 0.33, tilt: 0);
      k.band(AvShape.circle, 0.98, 1.06);
      k.rails(1.08, 1.15, sweep: 120);
      k.hub(deg: 90, dist: 1.1, h: 0.22);
      k.halo(1.25, w: 0.03, strength: 0.4, back: false);
      k.stars(12, 1.2, 1.4, salt: 14);
    }),
    ..._secondSet(),
  ];
}

/// Forty more, from the same parts.
List<AvatarFrame> _secondSet() {
  const holo = PlateSig.holo, fairy = PlateSig.fairy;
  return [
    // ---- Rings, again.
    AvatarFrame('trinity', 'Trinity', 'A slim galaxy ring held by three silver rails a third of a turn apart, a hub in each gap between them.', (k) {
      k.band(AvShape.circle, 0.98, 1.07);
      for (final d in [270.0, 30.0, 150.0]) {
        k.rail(1.06, 1.17, d - 26, 52, bevel: 4);
      }
      for (final d in [90.0, 210.0, 330.0]) {
        k.hub(deg: d, dist: 1.12, h: 0.2);
      }
    }),
    AvatarFrame('rosette', 'Rosette', 'Twelve round petals of galaxy overlapping round the face as a rosette, a gem at the heart of each, a silver ring inside.', (k) {
      final petals = Path();
      for (var i = 0; i < 12; i++) {
        petals.addOval(Rect.fromCircle(center: k.at(i * 30.0, 1.16), radius: k.r * 0.17));
      }
      k.panel(k.ring(Path.combine(PathOperation.union, petals, k.circle(1.16)), k.circle(0.98)));
      k.silverRing(1.0, 0.03);
      k.gems(12, 1.2, from: 0, k: 0.026);
    }, moonfae: true),
    AvatarFrame('rotor', 'Rotor', 'Three galaxy blades with silver backs wheeling round the face, a hub riding the middle of each.', (k) {
      final s = k.spin(1);
      k.silverRing(0.99, 0.025);
      for (var i = 0; i < 3; i++) {
        final d = s + i * 120;
        k.arc(0.99, 1.16, d, 72, bevel: 7);
        k.rail(1.16, 1.22, d + 10, 52, bevel: 3);
        k.hub(deg: d + 36, dist: 1.075, h: 0.15);
      }
    }),
    AvatarFrame('dial', 'Dial', 'A watch dial: thirty-six galaxy ticks round the face, every third one long, a silver bezel inside and a gem sweeping round as its hand.', (k) {
      final ticks = Path();
      for (var i = 0; i < 36; i++) {
        ticks.addPath(k.arcBand(1.05, i % 3 == 0 ? 1.24 : 1.14, i * 10.0 - 1.6, 3.2), Offset.zero);
      }
      k.panel(ticks, gloss: false);
      k.silverRing(1.0, 0.04);
      if (!k.behind) k.gem(k.at(270 + k.spin(1), 1.3), 0.04);
    }),
    AvatarFrame('compass', 'Compass', 'A compass rose: four long silver points north, south, east and west, four short between, gems where they meet a fine galaxy ring.', (k) {
      k.rays(4, 1.0, 1.42, 16, from: 270);
      k.rays(4, 1.0, 1.24, 12, from: 315);
      k.band(AvShape.circle, 0.98, 1.05);
      k.gems(4, 1.02, from: 315, k: 0.03);
      k.stars(4, 1.25, 1.38, from: 300, sweep: 30, salt: 21, size: 0.05);
    }, moonfae: true),
    AvatarFrame('tide', 'Tide', 'The galaxy pooled low round the face, deep at the chin and thinning to a hairline over the head, light rising off it.', (k) {
      k.panel(k.ring(k.circle(1.2, k.o.translate(0, k.r * 0.15)), k.circle(0.98)));
      k.nebula(1.22, 0.05, 40, 100);
      k.orb(deg: 90, dist: 1.22, h: 0.3);
      k.specks(14, 1.05, 1.4, from: 200, sweep: 140);
    }, moonfae: true),
    AvatarFrame('ripple', 'Ripple', 'Three silver rings, finer as they go out, the nebula between, and a ring of light washing outward through them.', (k) {
      final u = (k.loopAt * 2) % 1;
      if (!k.behind) {
        k.c.drawCircle(k.o, k.r * (1.0 + 0.42 * u), k.glow(k.a.withValues(alpha: 0.7 * (1 - u)), k.r * 0.04)
          ..style = PaintingStyle.stroke
          ..strokeWidth = k.r * 0.05);
      }
      k.nebula(1.09, 0.08, 0, 360, back: true);
      k.silverRing(1.02, 0.04);
      k.silverRing(1.17, 0.028);
      k.silverRing(1.32, 0.018);
    }),
    // ---- Wings, again.
    AvatarFrame('mantle', 'Mantle', 'Prismatic\'s wings rooted over the head and sweeping down the sides, a cloak about the face, an arch of galaxy at their root.', (k) {
      k.wings(holo, deg: 228, dist: 0.9, h: 0.4, tilt: -72, turnUp: true);
      k.arc(0.99, 1.12, 215, 110, bevel: 6);
      k.hub(deg: 270, dist: 1.08, h: 0.26);
    }),
    AvatarFrame('moth', 'Moth', 'Moonfae\'s wings twice over, a pair above and a pair below, as a moth\'s four, an orb at the brow and the chin.', (k) {
      k.wings(fairy, deg: 200, dist: 0.86, h: 0.3, tilt: 6, flip: true);
      k.orb(deg: 270, dist: 1.05, h: 0.26);
      k.orb(deg: 90, dist: 1.05, h: 0.22);
      k.specks(12, 1.05, 1.4);
    }, moonfae: true),
    AvatarFrame('saint', 'Saint', 'A halo of galaxy floating level over the head, silver at its rim, small Prismatic wings at the temples.', (k) {
      k.wings(holo, deg: 195, dist: 0.95, h: 0.24, tilt: 10);
      if (!k.behind) {
        final c0 = k.o.translate(0, -k.r * 1.12);
        final out = Path()..addOval(Rect.fromCenter(center: c0, width: k.r * 1.3, height: k.r * 0.36));
        final inn = Path()..addOval(Rect.fromCenter(center: c0, width: k.r * 0.98, height: k.r * 0.2));
        k.c.drawPath(out, k.glow(k.a.withValues(alpha: 0.45), k.r * 0.08));
        k.panel(k.ring(out, inn));
        k.silverLine(out, 0.022);
      }
      k.specks(10, 1.1, 1.4, from: 200, sweep: 140);
    }),
    AvatarFrame('mercury', 'Messenger', 'A hub at the crown with small Prismatic wings springing from it, as a messenger\'s helm, a rail cradling the chin.', (k) {
      k.wings(holo, deg: 258, dist: 1.17, h: 0.2, tilt: -66);
      k.hub(deg: 270, dist: 1.17, h: 0.24);
      k.band(AvShape.circle, 0.98, 1.05);
      k.rail(1.04, 1.14, 40, 100);
    }),
    AvatarFrame('lotus', 'Lotus', 'Moonfae\'s wings opening from under the chin like petals, the face rising out of them, an orb at their heart.', (k) {
      k.wings(fairy, deg: 115, dist: 0.95, h: 0.32, tilt: 45);
      k.arc(0.99, 1.08, 30, 120, bevel: 6);
      k.orb(deg: 90, dist: 1.14, h: 0.3);
      k.specks(12, 1.05, 1.4, from: 190, sweep: 160);
    }, moonfae: true),
    AvatarFrame('twin-natures', 'Two Natures', 'Prismatic\'s wing on the left and Moonfae\'s on the right, one ring between them, the hub over and the orb under.', (k) {
      k.wings(holo, deg: 180, dist: 0.88, h: 0.34, mirror: false);
      k.mirrored(() => k.wings(fairy, deg: 180, dist: 0.88, h: 0.36, mirror: false));
      k.band(AvShape.circle, 0.98, 1.07);
      k.hub(deg: 270, dist: 1.05, h: 0.24);
      k.orb(deg: 90, dist: 1.06, h: 0.26);
    }),
    AvatarFrame('feather-ring', 'Feather Ring', 'Eight small Prismatic wings standing out all round the face like a ruff of feathers, a galaxy ring at their roots.', (k) {
      for (var i = 0; i < 8; i++) {
        k.wings(holo, deg: i * 45.0 + 22.5, dist: 1.0, h: 0.17, mirror: false);
      }
      k.band(AvShape.circle, 0.98, 1.07);
      k.gems(8, 1.025, from: 22.5, k: 0.025);
    }),
    // ---- Shapes, again.
    AvatarFrame('pentagon', 'Pentagon', 'A five-sided frame of galaxy, point up, a gem at each corner and the nebula along its top edges.', (k) {
      final band = k.ring(k.poly(5, 1.4), k.poly(5, 1.24));
      k.panel(band);
      k.nebula(1.2, 0.3, 198, 144, clip: band);
      k.gems(5, 1.32, from: 270, k: 0.032);
    }),
    AvatarFrame('pentacle', 'Pentacle', 'A five-pointed star of silver drawn behind the face, its points galaxy, inside a fine silver circle.', (k) {
      k.sigil(5, 1.38, skip: 2, w: 0.026);
      k.silverRing(1.36, 0.02, back: true);
      k.silverRing(1.0, 0.032);
      k.gems(5, 1.0, from: 306, k: 0.028);
    }, moonfae: true),
    AvatarFrame('honeycomb', 'Honeycomb', 'A ring of hexagons round the face, galaxy and Prismatic\'s hex-netted light by turns, silver edged.', (k) {
      for (var i = 0; i < 16; i++) {
        final h = k.polyAt(k.at(i * 22.5, 1.18), 6, 0.155, turn: i * 22.5);
        if (i.isEven) {
          k.panel(h, gloss: false);
        } else {
          k.hexField(h, k: 0.05, strength: 0.8);
        }
      }
      k.silverRing(1.0, 0.025);
    }),
    AvatarFrame('octastar', 'Octastar', 'Two rounded squares of galaxy laid over each other, one turned, making an eight-pointed star round the face.', (k) {
      k.band(AvShape.square, 1.06, 1.18, turn: 45);
      k.band(AvShape.square, 1.06, 1.18);
      k.gems(4, 1.36, from: 225, k: 0.03);
      k.gems(4, 1.36, from: 270, k: 0.03);
    }),
    AvatarFrame('flame', 'Flame', 'A teardrop of galaxy drawn up to a point over the head, as a flame round a wick, the hub at its tip and light rising off it.', (k) {
      Path drop(double w, double tip, double low) => Path()
        ..moveTo(k.o.dx, k.o.dy - tip * k.r)
        ..cubicTo(k.o.dx + 0.15 * w * k.r, k.o.dy - tip * 0.85 * k.r, k.o.dx + w * k.r, k.o.dy - 0.75 * w * k.r, k.o.dx + w * k.r, k.o.dy)
        ..arcToPoint(Offset(k.o.dx - w * k.r, k.o.dy), radius: Radius.elliptical(w * k.r, low * k.r))
        ..cubicTo(k.o.dx - w * k.r, k.o.dy - 0.75 * w * k.r, k.o.dx - 0.15 * w * k.r, k.o.dy - tip * 0.85 * k.r, k.o.dx, k.o.dy - tip * k.r);
      final band = k.ring(drop(1.2, 1.42, 1.2), k.circle(0.98));
      k.panel(band);
      k.nebula(1.1, 0.12, 200, 140, clip: band);
      k.hub(deg: 270, dist: 1.3, h: 0.18);
      k.specks(10, 1.1, 1.4, from: 210, sweep: 120);
    }),
    AvatarFrame('window', 'Chapel', 'A pointed arch of galaxy, as a chapel window, the face looking out of it, a silver sill under it and a gem at its peak.', (k) {
      Path arch(double w, double top, double low) => Path()
        ..moveTo(k.o.dx - w * k.r, k.o.dy + low * k.r)
        ..lineTo(k.o.dx - w * k.r, k.o.dy - 0.1 * k.r)
        ..quadraticBezierTo(k.o.dx - w * 0.96 * k.r, k.o.dy - top * 0.7 * k.r, k.o.dx, k.o.dy - top * k.r)
        ..quadraticBezierTo(k.o.dx + w * 0.96 * k.r, k.o.dy - top * 0.7 * k.r, k.o.dx + w * k.r, k.o.dy - 0.1 * k.r)
        ..lineTo(k.o.dx + w * k.r, k.o.dy + low * k.r)
        ..close();
      k.panel(k.ring(arch(1.25, 1.42, 1.18), arch(1.06, 1.2, 1.04)), back: true);
      k.bar(k.o + Offset(-k.r * 1.3, k.r * 1.2), k.o + Offset(k.r * 1.3, k.r * 1.2), 0.08);
      if (!k.behind) k.gem(k.o.translate(0, -k.r * 1.3), 0.04);
    }, moonfae: true),
    // ---- Arcs, again.
    AvatarFrame('horns', 'Horns', 'Two crescents of galaxy sweeping up from the sides of the head and tapering to points, silver along their backs.', (k) {
      for (final side in [false, true]) {
        void one() {
          final p = k.spiral(165, 92, 1.1, 1.36, 0.24, 0.01);
          k.panel(p);
          k.nebula(1.2, 0.3, 165, 92, clip: p);
        }
        side ? k.mirrored(one) : one();
      }
      k.hub(deg: 270, dist: 1.04, h: 0.22);
    }),
    AvatarFrame('laurel', 'Laurel', 'A victor\'s laurel: two silver stems rising from the chin up either side, silver leaves along them, a gem where they meet.', (k) {
      if (!k.behind) {
        for (final (from, dir) in [(100.0, 1.0), (80.0, -1.0)]) {
          k.silverLine(Path()..addArc(Rect.fromCircle(center: k.o, radius: k.r * 1.12), from * math.pi / 180, dir * 130 * math.pi / 180), 0.022);
          for (var i = 0; i < 9; i++) {
            final d = from + dir * (8 + i * 14.0);
            k.diamond(d, i.isEven ? 1.05 : 1.19, 0.045 - i * 0.002);
          }
        }
        k.gem(k.at(90, 1.12), 0.045);
      }
      k.halo(1.12, w: 0.06, strength: 0.3);
    }, moonfae: true),
    AvatarFrame('tiara', 'Tiara', 'Fine filigree over the brow with seven slim silver spires rising from it, a gem on the tallest, a thin galaxy arch beneath.', (k) {
      k.rays(7, 1.05, 1.38, 7, from: 270, sweep: 90, alt: 0.12);
      k.arc(0.99, 1.07, 205, 130, bevel: 5);
      k.filigree(1.1, 212, 116, leaf: false, curl: 0.09);
      if (!k.behind) k.gem(k.at(270, 1.38), 0.04);
    }, moonfae: true),
    // ---- Space, again.
    AvatarFrame('binary', 'Binary', 'Two stars circling each other round the face, the hub and its twin, the nebula streaming between them.', (k) {
      final d = 225 + k.spin(1);
      k.nebula(1.22, 0.1, d, 180, back: true);
      k.nebula(1.22, 0.1, d + 180, 180, back: true);
      k.silverRing(1.22, 0.012, back: true);
      k.band(AvShape.circle, 0.98, 1.04);
      for (final e in [d, d + 180]) {
        if (!k.behind) k.c.drawCircle(k.at(e, 1.22), k.r * 0.16, k.glow(k.a.withValues(alpha: 0.6), k.r * 0.1));
        k.hub(deg: e, dist: 1.22, h: 0.2);
      }
    }),
    AvatarFrame('event-horizon', 'Event Horizon', 'A disc of galaxy round the face as round a black hole, tilted, its near side passing in front, a ring of light hugging the face.', (k) {
      k.halo(1.02, w: 0.06, strength: 0.8);
      k.band(AvShape.ellipse, 1.04, 1.42, squash: 0.3, turn: -12, back: true);
      k.band(AvShape.ellipse, 1.04, 1.42, squash: 0.3, turn: -12, clip: k.sector(-12, 180));
    }),
    AvatarFrame('constellation', 'Constellation', 'Stars over the head and at the shoulder joined by fine silver lines into a constellation, the nebula faint behind.', (k) {
      k.nebula(1.2, 0.3, 0, 360, back: true);
      if (!k.behind) {
        final pts = [(195.0, 1.22), (222.0, 1.36), (250.0, 1.18), (280.0, 1.3), (308.0, 1.17), (336.0, 1.34)];
        final lower = [(15.0, 1.22), (40.0, 1.36), (62.0, 1.2)];
        for (final set in [pts, lower]) {
          final line = Path();
          for (var i = 0; i < set.length; i++) {
            final p = k.at(set[i].$1, set[i].$2);
            i == 0 ? line.moveTo(p.dx, p.dy) : line.lineTo(p.dx, p.dy);
          }
          k.silverLine(line, 0.012);
          for (final (d, dist) in set) {
            k.gem(k.at(d, dist), 0.028);
          }
        }
      }
      k.stars(5, 1.1, 1.4, salt: 22, size: 0.05);
    }),
    AvatarFrame('meteors', 'Meteors', 'Three comets of galaxy on three rings round the face, each at its own pace, one going the other way.', (k) {
      k.silverRing(1.0, 0.025);
      for (final (rad, w, head, sweep, speed, dir) in [(1.1, 0.15, 0.0, 110.0, 2, 1.0), (1.24, 0.12, 130.0, 90.0, 1, -1.0), (1.36, 0.09, 250.0, 80.0, 3, 1.0)]) {
        final h0 = head + dir * k.spin(speed);
        final tail = k.spiral(h0, -dir * sweep, rad, rad, w, 0.005);
        k.panel(tail, gloss: false);
        k.nebula(rad, w * 2, dir > 0 ? h0 - sweep : h0, sweep, clip: tail);
        k.core(deg: h0, dist: rad, h: w * 1.2);
      }
    }),
    AvatarFrame('phases', 'Phases', 'Eight small moons of galaxy round the face, waxing from a sliver to full, on a fine silver ring.', (k) {
      k.silverRing(1.22, 0.015);
      for (var i = 0; i < 8; i++) {
        final d = i * 45.0 - 90;
        final p = k.at(d, 1.22);
        final tan = Offset(-math.sin(d * math.pi / 180), math.cos(d * math.pi / 180));
        final lit = i == 7 ? k.circle(0.12, p) : k.ring(k.circle(0.12, p), k.circle(0.12, p - tan * k.r * (0.04 + i * 0.03)));
        if (!k.behind) k.c.drawPath(k.circle(0.12, p), Paint()..color = const Color(0x40000000));
        k.panel(lit, gloss: false);
      }
      k.band(AvShape.circle, 0.98, 1.04);
    }, moonfae: true),
    AvatarFrame('aurora', 'Aurora', 'Curtains of the nebula hanging over the head, four of them, swaying, over a thin galaxy ring and rising light.', (k) {
      for (var i = 0; i < 4; i++) {
        final sweep = 160.0 - i * 26;
        k.nebula(1.08 + i * 0.1, 0.1 - i * 0.015, 270 - sweep / 2 + 8 * k.wave(1, i * 1.3), sweep, back: true);
      }
      k.band(AvShape.circle, 0.98, 1.03);
      k.specks(14, 1.05, 1.4, from: 190, sweep: 160);
    }, moonfae: true),
    AvatarFrame('spiral-galaxy', 'Spiral', 'The galaxy itself: two spiral arms wheeling out from behind the face, thinning as they go, stars caught in them.', (k) {
      final s = k.spin(1);
      for (final d in [0.0, 180.0]) {
        k.panel(k.spiral(s + d, 200, 1.06, 1.36, 0.28, 0.02), back: true);
        k.nebula(1.2, 0.36, s + d, 200, back: true, clip: k.spiral(s + d, 200, 1.06, 1.36, 0.28, 0.02));
      }
      k.halo(1.0, w: 0.05, strength: 0.5);
      k.stars(8, 1.05, 1.4, salt: 23, size: 0.05);
    }),
    // ---- Uplink, again.
    AvatarFrame('radar', 'Radar', 'A radar sweep of galaxy going round the face, fading behind its leading edge, over three fine silver range rings.', (k) {
      final head = k.spin(1) + 270;
      k.nebula(1.2, 0.38, head - 100, 100);
      k.panel(k.arcBand(1.02, 1.38, head - 10, 10), gloss: false);
      k.silverRing(1.02, 0.03);
      k.silverRing(1.2, 0.015);
      k.silverRing(1.38, 0.012);
      if (!k.behind) k.silverLine(Path()..moveTo(k.at(head, 1.02).dx, k.at(head, 1.02).dy)..lineTo(k.at(head, 1.4).dx, k.at(head, 1.4).dy), 0.02);
    }),
    AvatarFrame('equalizer', 'Equalizer', 'Galaxy bars leaping under the chin as an equalizer\'s, silver tipped, and the plate\'s rail over the head.', (k) {
      k.meter(22, 1.02, 0.36, from: 25, sweep: 130, w: 4.4);
      k.rail(1.0, 1.12, 215, 110);
      k.hub(deg: 270, dist: 1.06, h: 0.2);
    }),
    AvatarFrame('lock-on', 'Lock-On', 'A targeting reticle: four silver ticks at the quarters, four rails turning round them, gems in the gaps.', (k) {
      k.band(AvShape.circle, 0.98, 1.04);
      for (final d in [270.0, 0.0, 90.0, 180.0]) {
        k.bar(k.at(d, 1.06), k.at(d, 1.38), 0.06);
      }
      for (var i = 0; i < 4; i++) {
        k.rail(1.17, 1.25, k.spin(1) + i * 90 + 18, 54, bevel: 4);
      }
      k.gems(4, 1.1, from: 315, k: 0.026);
    }),
    AvatarFrame('data-ring', 'Data Ring', 'Packets of light streaming round the face between two silver rings, the nebula glowing in the channel.', (k) {
      k.nebula(1.16, 0.12, 0, 360, back: true);
      k.silverRing(1.02, 0.03);
      k.silverRing(1.3, 0.02);
      if (!k.behind) {
        for (var i = 0; i < 30; i++) {
          if (i % 5 == 4) continue;
          k.gem(k.at(k.spin(1) + i * 12.0, 1.16), 0.018 + (i % 5) * 0.004);
        }
      }
    }),
    AvatarFrame('antenna', 'Antenna', 'A silver mast rising from the ring at the upper right, its tip a hub sending out signal; the ring a slim galaxy band.', (k) {
      k.band(AvShape.circle, 0.98, 1.06);
      k.bar(k.at(300, 1.04), k.at(300, 1.22), 0.05);
      k.signal(deg: 300, dist: 1.22, n: 2, spread: 90, step: 0.08);
      k.rail(1.05, 1.13, 120, 100);
    }),
    AvatarFrame('progress', 'Progress', 'A progress ring: the galaxy filling round the face over the loop, the hub at its head, the empty track faint.', (k) {
      k.band(AvShape.circle, 0.99, 1.13, strength: 0.25);
      final s = 20 + 330 * k.loopAt;
      k.arc(0.99, 1.13, 270, s);
      k.nebula(1.11, 0.04, 270, s);
      k.hub(deg: 270 + s, dist: 1.06, h: 0.2);
    }),
    AvatarFrame('bookends', 'Bookends', 'Two small Galaxy plates over the head and under the chin, the face held between them like a name between two tags.', (k) {
      k.band(AvShape.circle, 0.98, 1.04);
      k.plate(const Rect.fromLTRB(-0.75, -1.3, 0.75, -1.02), body: PlateBody.facet);
      k.plate(const Rect.fromLTRB(-0.75, 1.02, 0.75, 1.3), body: PlateBody.facet);
    }),
    // ---- Ornament, again.
    AvatarFrame('interlace', 'Interlace', 'Two long loops of galaxy crossing behind and in front of the face, as a knot, woven at the corners.', (k) {
      k.band(AvShape.ellipse, 1.2, 1.42, squash: 0.55, turn: 40, back: true);
      k.band(AvShape.ellipse, 1.2, 1.42, squash: 0.55, turn: -40, clip: k.ring(k.circle(3), k.circle(0.98)));
      k.silverRing(1.0, 0.025);
    }, moonfae: true),
    AvatarFrame('crossed', 'Crossed', 'Two silver blades crossed behind the head, a gem at each end, a galaxy ring over their crossing.', (k) {
      k.bar(k.at(225, 1.4), k.at(45, 1.4), 0.09, back: true);
      k.bar(k.at(315, 1.4), k.at(135, 1.4), 0.09, back: true);
      k.band(AvShape.circle, 0.98, 1.1);
      k.nebula(1.07, 0.05, 0, 360);
      if (!k.behind) {
        for (final d in [45.0, 135.0, 225.0, 315.0]) {
          k.gem(k.at(d, 1.32), 0.035);
        }
      }
    }),
    AvatarFrame('medallion', 'Medallion', 'A heavy medal\'s rim: a deep galaxy band between two silver rings, scrollwork curling in on it at the quarters, gems round it.', (k) {
      k.band(AvShape.circle, 1.0, 1.3);
      k.silverRing(1.0, 0.035);
      k.silverRing(1.3, 0.04);
      for (var i = 0; i < 4; i++) {
        k.filigree(1.24, i * 90.0 + 20, 50, leaf: false, curl: 0.07, inward: true);
      }
      k.gems(4, 1.15, from: 270, k: 0.04);
    }, moonfae: true),
    ..._wrapSet(),
    ..._variantSet(),
    ..._lotusLevels(),
  ];
}

/// The Lotus frames as the Galaxy plate levels up: level 1 the galaxy panel alone, 2 its silver rail, 3 the core (the
/// orb, or Prismatic's hub), 4 the wings, 5 the fifth level's stars; each line drawn at every level.
List<AvatarFrame> _lotusLevels() {
  const holo = PlateSig.holo, fairy = PlateSig.fairy;
  final lines = <({String id, String name, bool moonfae, bool cupped, void Function(AvatarFrameKit k) wings})>[
    (id: 'lotus', name: 'Lotus', moonfae: true, cupped: false, wings: (k) => k.wings(fairy, deg: 115, dist: 0.95, h: 0.32, tilt: 45)),
    (
      id: 'bloom',
      name: 'Lotus Bloom',
      moonfae: true,
      cupped: false,
      wings: (k) {
        k.wings(fairy, deg: 120, dist: 0.95, h: 0.36, tilt: 26);
        k.wings(fairy, deg: 105, dist: 1.0, h: 0.24, tilt: 62);
      },
    ),
    (
      id: 'bloom-prism',
      name: 'Lotus Bloom Prismatic',
      moonfae: false,
      cupped: false,
      wings: (k) {
        k.wings(holo, deg: 120, dist: 0.95, h: 0.34, tilt: 26);
        k.wings(holo, deg: 105, dist: 1.0, h: 0.22, tilt: 62);
      },
    ),
    (
      id: 'cupped',
      name: 'Lotus Cupped',
      moonfae: true,
      cupped: true,
      wings: (k) {
        for (final m in [false, true]) {
          void one() {
            k.bentLobe(from: 96, sweep: 78, width: 0.3);
            k.bentLobe(from: 100, sweep: 44, rIn: 1.06, width: 0.18, phase: 0.3);
          }
          m ? k.mirrored(one) : one();
        }
      },
    ),
  ];
  const steps = [
    'the galaxy panel alone, a cradle under the chin',
    'the plate\'s silver rail clamped along the cradle',
    'the core set at its middle',
    'the wings opening from under the chin',
    'the fifth level\'s stars twinkling over the head',
  ];
  return [
    for (final l in lines)
      for (var lv = 1; lv <= 5; lv++)
        AvatarFrame('lotus-lv-${l.id}-$lv', '${l.name} · Level $lv', '${l.name} at level $lv of 5: ${lv == 1 ? steps[0] : 'as level ${lv - 1}, with ${steps[lv - 1]}'}.', (k) {
          if (lv >= 4) l.wings(k);
          final outer = l.cupped ? 1.1 : 1.13;
          if (l.cupped) {
            k.arc(0.99, outer, 40, 100, bevel: 6);
          } else {
            k.arc(0.99, outer, 30, 120, bevel: 7);
          }
          k.nebula(outer - 0.03, 0.035, l.cupped ? 45 : 36, l.cupped ? 90 : 108);
          if (lv >= 2) k.rail(outer, outer + 0.05, 56, 68, bevel: 3);
          if (lv >= 3) l.moonfae ? k.orb(deg: 90, dist: 1.1, h: 0.3) : k.hub(deg: 90, dist: 1.09, h: 0.26);
          if (lv >= 5) {
            k.stars(7, 1.12, 1.41, from: 195, sweep: 150, salt: 40 + l.id.length);
            if (l.moonfae) k.specks(10, 1.05, 1.4, from: 190, sweep: 160);
          }
        }, moonfae: l.moonfae),
  ];
}

/// Six takes each on the three kept: Orbit, Lotus and Folded Halo.
List<AvatarFrame> _variantSet() {
  const holo = PlateSig.holo, fairy = PlateSig.fairy;
  Path ringBand(AvatarFrameKit k, double inner, double outer) => k.ring(k.circle(outer), k.circle(inner));
  void folded(AvatarFrameKit k, {double from = 262, double sweep = -140, double rIn = 1.03, double rOut = 1.38}) {
    k.bentWing(from: from, sweep: sweep, rIn: rIn, rOut: rOut);
    k.mirrored(() => k.bentWing(from: from, sweep: sweep, rIn: rIn, rOut: rOut, phase: 0.04));
  }

  return [
    // ---- Orbit.
    AvatarFrame('orbit-crown', 'Orbit · Crown', 'Orbit turned on its side: the rails at the left and right, the hub at the crown, stars rising off it.', (k) {
      k.band(AvShape.circle, 0.98, 1.16);
      k.nebula(1.13, 0.05, 20, 140);
      k.rails(1.1, 1.22, sweep: 96, turn: 90);
      k.hub(deg: 270, dist: 1.1, h: 0.3);
      k.stars(7, 1.2, 1.4, from: 200, sweep: 140, salt: 31);
    }),
    AvatarFrame('orbit-slim', 'Orbit · Slim', 'A finer Orbit: a thin galaxy band, slim rails, a hub at the crown and the chin.', (k) {
      k.band(AvShape.circle, 0.98, 1.07);
      k.nebula(1.05, 0.03, 200, 140);
      k.rails(1.05, 1.12, sweep: 110);
      k.hub(deg: 90, dist: 1.04, h: 0.22);
      k.hub(deg: 270, dist: 1.04, h: 0.22);
    }),
    AvatarFrame('orbit-deep', 'Orbit · Deep', 'Orbit made deep: a wide galaxy band with the nebula burning along its inner edge, long rails and a large hub.', (k) {
      k.band(AvShape.circle, 0.98, 1.28);
      k.nebula(1.03, 0.06, 0, 360);
      k.rails(1.22, 1.34, sweep: 130);
      k.hub(deg: 90, dist: 1.2, h: 0.34);
      k.stars(6, 1.08, 1.24, salt: 32, size: 0.05);
    }),
    AvatarFrame('orbit-quarters', 'Orbit · Quarters', 'Orbit held by four short rails at the quarters, gems between them, the hub at the chin.', (k) {
      k.band(AvShape.circle, 0.98, 1.16);
      k.nebula(1.13, 0.05, 200, 140);
      for (final d in [270.0, 0.0, 90.0, 180.0]) {
        k.rail(1.1, 1.22, d - 22, 44, bevel: 4);
      }
      k.gems(4, 1.16, from: 315, k: 0.03);
      k.hub(deg: 90, dist: 1.1, h: 0.28);
    }),
    AvatarFrame('orbit-turning', 'Orbit · Turning', 'Orbit\'s rails turning slowly round the band, the hub riding with the lower one.', (k) {
      final s = k.spin(1);
      k.band(AvShape.circle, 0.98, 1.16);
      k.nebula(1.13, 0.05, 0, 360);
      k.rails(1.1, 1.22, sweep: 96, turn: s);
      k.hub(deg: 90 + s, dist: 1.1, h: 0.28);
    }),
    AvatarFrame('orbit-five', 'Orbit · Level Five', 'Orbit at the plate\'s fifth level: the nebula all round, the rails and hub, and stars twinkling right round it.', (k) {
      k.halo(1.16, w: 0.06, strength: 0.4);
      k.band(AvShape.circle, 0.98, 1.16);
      k.nebula(1.13, 0.05, 0, 360);
      k.rails(1.1, 1.22, sweep: 96);
      k.hub(deg: 90, dist: 1.1, h: 0.3);
      k.stars(14, 1.2, 1.41, salt: 33);
    }),
    // ---- Lotus.
    AvatarFrame('lotus-ring', 'Lotus · Ring', 'Lotus on a whole slim galaxy ring, the petals under the chin and the nebula over the head.', (k) {
      k.wings(fairy, deg: 115, dist: 0.95, h: 0.32, tilt: 45);
      k.band(AvShape.circle, 0.98, 1.06);
      k.nebula(1.04, 0.04, 200, 140);
      k.orb(deg: 90, dist: 1.12, h: 0.3);
      k.specks(12, 1.08, 1.4, from: 190, sweep: 160);
    }, moonfae: true),
    AvatarFrame('lotus-bloom', 'Lotus · Bloom', 'Lotus in fuller bloom: a large pair of petals spread wide and a small pair standing inside them.', (k) {
      k.wings(fairy, deg: 120, dist: 0.95, h: 0.36, tilt: 26);
      k.wings(fairy, deg: 105, dist: 1.0, h: 0.24, tilt: 62);
      k.arc(0.99, 1.08, 30, 120, bevel: 6);
      k.orb(deg: 90, dist: 1.14, h: 0.3);
      k.specks(14, 1.05, 1.4, from: 190, sweep: 160);
    }, moonfae: true),
    AvatarFrame('lotus-bloom-prism', 'Lotus · Bloom Prismatic', 'Lotus · Bloom with Prismatic\'s hex-netted wings: a large pair spread wide and a small pair standing inside them, the hub at their heart.', (k) {
      k.wings(holo, deg: 120, dist: 0.95, h: 0.34, tilt: 26);
      k.wings(holo, deg: 105, dist: 1.0, h: 0.22, tilt: 62);
      k.arc(0.99, 1.08, 30, 120, bevel: 6);
      k.hub(deg: 90, dist: 1.12, h: 0.26);
      k.stars(6, 1.1, 1.4, from: 200, sweep: 140, salt: 36);
    }),
    AvatarFrame('lotus-rails', 'Lotus · Silver', 'Lotus on silver: the plate\'s rail as the cradle under the chin, the nebula along it, filigree curling off its ends.', (k) {
      k.wings(fairy, deg: 115, dist: 0.95, h: 0.32, tilt: 45);
      k.rail(1.0, 1.1, 35, 110);
      k.nebula(1.13, 0.04, 35, 110);
      k.filigree(1.16, 40, 100, leaf: false, curl: 0.08);
      k.orb(deg: 90, dist: 1.14, h: 0.3);
      k.specks(10, 1.05, 1.4, from: 200, sweep: 140);
    }, moonfae: true),
    AvatarFrame('lotus-crown', 'Lotus · Crown', 'Lotus turned over: the petals opening above the head as a crown, the arc of galaxy over the brow, the orb at its peak.', (k) {
      k.wings(fairy, deg: 242, dist: 0.9, h: 0.29, tilt: -38);
      k.arc(0.99, 1.08, 210, 120, bevel: 6);
      k.orb(deg: 270, dist: 1.14, h: 0.3);
      k.specks(12, 1.05, 1.4, from: 20, sweep: 140);
    }, moonfae: true),
    AvatarFrame('lotus-bent', 'Lotus · Cupped', 'Lotus with its petals bent along the ring, cupping the chin as they rise up the sides, an inner pair under them.', (k) {
      k.arc(0.99, 1.06, 40, 100, bevel: 5);
      for (final m in [false, true]) {
        void one() {
          k.bentLobe(from: 96, sweep: 78, width: 0.3);
          k.bentLobe(from: 100, sweep: 44, rIn: 1.06, width: 0.18, phase: 0.3);
        }
        m ? k.mirrored(one) : one();
      }
      k.orb(deg: 90, dist: 1.1, h: 0.3);
      k.specks(12, 1.05, 1.4, from: 190, sweep: 160);
    }, moonfae: true),
    AvatarFrame('lotus-prism', 'Lotus · Prismatic', 'Lotus in Prismatic\'s colours: its hex-netted wings opening from under the chin, the hub at their heart.', (k) {
      k.wings(holo, deg: 115, dist: 0.95, h: 0.3, tilt: 45);
      k.arc(0.99, 1.08, 30, 120, bevel: 6);
      k.hub(deg: 90, dist: 1.12, h: 0.26);
      k.stars(6, 1.1, 1.4, from: 200, sweep: 140, salt: 34);
    }),
    // ---- Folded Halo.
    AvatarFrame('halo-short', 'Folded Halo · Short', 'Folded Halo with shorter wings ending at the ears, the plate\'s rail cradling the chin under them.', (k) {
      k.band(AvShape.circle, 0.98, 1.06);
      folded(k, sweep: -95, rOut: 1.34);
      k.rail(1.04, 1.14, 45, 90);
      k.hub(deg: 270, dist: 1.07, h: 0.26);
    }),
    AvatarFrame('halo-long', 'Folded Halo · Closed', 'Folded Halo with its wings reaching all the way round to meet under the chin, a hub at the crown and the chin.', (k) {
      k.band(AvShape.circle, 0.98, 1.06);
      folded(k, sweep: -168, rOut: 1.36);
      k.hub(deg: 270, dist: 1.07, h: 0.26);
      k.hub(deg: 90, dist: 1.07, h: 0.2);
    }),
    AvatarFrame('halo-double', 'Folded Halo · Layered', 'Folded Halo twice over: a long pair of wings and a shorter pair laid on them, as feathers on a folded wing.', (k) {
      k.band(AvShape.circle, 0.98, 1.06);
      folded(k, sweep: -145, rOut: 1.4);
      folded(k, from: 264, sweep: -85, rIn: 1.04, rOut: 1.24);
      k.hub(deg: 270, dist: 1.07, h: 0.26);
    }),
    AvatarFrame('halo-hex', 'Folded Halo · Scan', 'Folded Halo with Prismatic\'s hex light sweeping over the wings and the ring together, round and round.', (k) {
      k.band(AvShape.circle, 0.98, 1.08);
      folded(k);
      k.hexSweep(ringBand(k, 0.98, 1.42), width: 80, faint: 0);
      k.hub(deg: 270, dist: 1.07, h: 0.26);
    }),
    AvatarFrame('halo-banded', 'Folded Halo · Banded', 'Folded Halo over a deeper galaxy band with the nebula along it and a rail under the chin.', (k) {
      k.band(AvShape.circle, 0.98, 1.14);
      k.nebula(1.11, 0.05, 30, 120);
      k.rail(1.1, 1.2, 50, 80);
      folded(k, rIn: 1.1, rOut: 1.41, sweep: -130);
      k.hub(deg: 270, dist: 1.1, h: 0.28);
    }),
    AvatarFrame('halo-stars', 'Folded Halo · Starlit', 'A slimmer Folded Halo, its wings close about the face, the fifth level\'s stars over the head and a glow round the ring.', (k) {
      k.halo(1.06, w: 0.06, strength: 0.5);
      k.band(AvShape.circle, 0.98, 1.05);
      folded(k, rIn: 1.02, rOut: 1.26, sweep: -135);
      k.hub(deg: 270, dist: 1.05, h: 0.22);
      k.stars(9, 1.28, 1.41, from: 200, sweep: 140, salt: 35);
    }),
  ];
}

/// Wings bent round the ring, and Prismatic's hex light run over the frame.
List<AvatarFrame> _wrapSet() {
  Path ringBand(AvatarFrameKit k, double inner, double outer) => k.ring(k.circle(outer), k.circle(inner));
  return [
    // ---- Wings bent round the frame.
    AvatarFrame('wrap-wings', 'Wrapped', 'Prismatic\'s wings rooted at the hub under the chin and bent up round both sides of the face to the crown, hugging a slim galaxy ring.', (k) {
      k.band(AvShape.circle, 0.98, 1.06);
      k.bentWing(from: 102, sweep: 150);
      k.mirrored(() => k.bentWing(from: 102, sweep: 150, phase: 0.04));
      k.hub(deg: 90, dist: 1.06, h: 0.26);
    }),
    AvatarFrame('crown-wrap', 'Folded Halo', 'The wings rooted at the crown and folded down round the face, as a bird\'s round its head, the galaxy ring under them and the hub at their root.', (k) {
      k.band(AvShape.circle, 0.98, 1.06);
      k.bentWing(from: 262, sweep: -140, rOut: 1.38);
      k.mirrored(() => k.bentWing(from: 262, sweep: -140, rOut: 1.38, phase: 0.04));
      k.hub(deg: 270, dist: 1.07, h: 0.26);
    }),
    AvatarFrame('side-wrap', 'Embracing', 'The nameplate\'s pair at each side, bent to the ring: the long wing curving up over the head, the short one down under the chin, a hub at each root.', (k) {
      k.band(AvShape.circle, 0.98, 1.06);
      for (final m in [false, true]) {
        void one() {
          k.bentWing(from: 186, sweep: 76, rOut: 1.38);
          k.bentWing(from: 174, sweep: -56, rOut: 1.27, phase: 0.08);
        }
        m ? k.mirrored(one) : one();
      }
      k.hub(deg: 180, dist: 1.04, h: 0.22);
      k.hub(deg: 0, dist: 1.04, h: 0.22);
    }),
    AvatarFrame('feather-wrap', 'Plumage', 'Three of Prismatic\'s wings a side, each bent along the ring and laid over the last like feathers, rising from the chin to the brow.', (k) {
      k.band(AvShape.circle, 0.98, 1.05);
      for (final m in [false, true]) {
        void one() {
          k.bentWing(from: 96, sweep: 70, rIn: 1.03, rOut: 1.24, phase: 0.0);
          k.bentWing(from: 130, sweep: 76, rIn: 1.04, rOut: 1.32, phase: 0.05);
          k.bentWing(from: 168, sweep: 86, rIn: 1.05, rOut: 1.4, phase: 0.1);
        }
        m ? k.mirrored(one) : one();
      }
      k.hub(deg: 90, dist: 1.05, h: 0.2);
    }),
    AvatarFrame('fae-wrap', 'Fae Wrapped', 'Moonfae\'s lobes bent round the face from the brow, a large one sweeping down each side and a small one under it, the orb at the crown.', (k) {
      k.band(AvShape.circle, 0.98, 1.05);
      for (final m in [false, true]) {
        void one() {
          k.bentLobe(from: 258, sweep: -120, width: 0.34);
          k.bentLobe(from: 250, sweep: -70, rIn: 1.06, width: 0.2, phase: 0.3);
        }
        m ? k.mirrored(one) : one();
      }
      k.orb(deg: 270, dist: 1.07, h: 0.3);
      k.specks(12, 1.05, 1.4);
    }, moonfae: true),
    AvatarFrame('fae-cradle', 'Fae Cradle', 'Moonfae\'s lobes rooted under the chin and curling up round the face, the face cradled in them, the orb at their root.', (k) {
      for (final m in [false, true]) {
        void one() {
          k.bentLobe(from: 98, sweep: 140, width: 0.32);
          k.bentLobe(from: 104, sweep: 80, rIn: 1.06, width: 0.2, phase: 0.3);
        }
        m ? k.mirrored(one) : one();
      }
      k.silverRing(1.0, 0.03);
      k.orb(deg: 90, dist: 1.08, h: 0.3);
      k.specks(12, 1.05, 1.4, from: 180, sweep: 180);
    }, moonfae: true),
    AvatarFrame('wing-chase', 'Chase', 'Two bent Prismatic wings chasing each other round the face, the ring turning under them, a hub at each root.', (k) {
      k.band(AvShape.circle, 0.98, 1.06);
      final s = k.spin(1);
      for (final d in [0.0, 180.0]) {
        k.bentWing(from: s + d, sweep: -130, rOut: 1.36, phase: d / 360);
        k.hub(deg: s + d, dist: 1.05, h: 0.2);
      }
    }),
    // ---- The hex light over the frame.
    AvatarFrame('hex-sweep', 'Hex Scan', 'A galaxy band with Prismatic\'s hex net laid right over it, lit by a sweep going round: bright at its edge, a spectrum glint at its head, the net faint behind.', (k) {
      k.band(AvShape.circle, 0.98, 1.24);
      k.hexSweep(ringBand(k, 0.98, 1.24), width: 110);
      k.silverRing(0.99, 0.03);
      k.silverRing(1.24, 0.03);
    }),
    AvatarFrame('hex-twin-sweep', 'Hex Scan Twin', 'Two sweeps of hex light chasing over a deep galaxy band and on over its rails, opposite each other.', (k) {
      k.band(AvShape.circle, 0.98, 1.22);
      k.rails(1.18, 1.3, sweep: 100);
      k.hexSweep(ringBand(k, 0.98, 1.3), width: 80, speed: 1);
      k.hexSweep(ringBand(k, 0.98, 1.3), width: 80, speed: 1, phase: 180, faint: 0);
    }),
    AvatarFrame('hex-wave', 'Hex Pulse', 'Rings of hex light washing outward over the galaxy band from the face, twice a loop, the silver rims holding it.', (k) {
      k.band(AvShape.circle, 0.98, 1.28);
      k.hexWave(ringBand(k, 0.98, 1.28));
      k.silverRing(0.99, 0.03);
      k.silverRing(1.28, 0.035);
      k.nebula(1.25, 0.04, 200, 140);
    }),
    AvatarFrame('hex-wings', 'Hex Wings', 'Bent Prismatic wings over a galaxy ring, the hex light sweeping over ring and wings alike, as if the whole frame were one wing.', (k) {
      k.band(AvShape.circle, 0.98, 1.1);
      k.bentWing(from: 100, sweep: 150);
      k.mirrored(() => k.bentWing(from: 100, sweep: 150, phase: 0.04));
      k.hexSweep(ringBand(k, 0.98, 1.4), width: 70, faint: 0, speed: 2);
      k.hub(deg: 90, dist: 1.05, h: 0.24);
    }),
    AvatarFrame('hex-gate-sweep', 'Hex Gate Scan', 'The hexagon gate with the hex light running round its panels and over its rails, the hubs at its sides lighting as it passes.', (k) {
      final band = k.ring(k.shape(AvShape.hex, 1.32), k.shape(AvShape.hex, 1.12));
      k.panel(band);
      k.rail(1.24, 1.36, 240, 60, bevel: 6);
      k.rail(1.24, 1.36, 60, 60, bevel: 6);
      k.hexSweep(k.ring(k.shape(AvShape.hex, 1.4), k.shape(AvShape.hex, 1.12)), width: 100);
      k.hub(deg: 0, dist: 1.22, h: 0.22);
      k.hub(deg: 180, dist: 1.22, h: 0.22);
    }),
  ];
}

// The Lotus frame (Matt, 2026-12-03: "finish the lotus animations for both wing types and deploy with the same pricing
// as the nametag"): Lotus Bloom round the picture, sold as a decoration like the Galaxy plate, 5,000 Stardust and then
// 1,000, 2,000, 3,000 and 5,000 a level (lib/me/cosmetics.dart, the catalog's `lotus`). It climbs as the plate does:
// the galaxy cradle under the chin alone, then its silver rail, then the core at its middle (Moonfae's orb or
// Prismatic's hub, the wings chosen from here), then the two pairs of wings opening from under the chin, then the fifth
// level's stars. It is worn as 'lotus-<level>-<wings>', so everyone draws it at its wearer's level and as they chose.

/// How many levels the Lotus frame has.
const lotusTop = 5;

final _lotusShape = RegExp(r'^lotus-([1-5])-(prismatic|moonfae)$');
final _lotusMade = <String, AvatarFrame>{};

/// The Lotus frame [worn] names: 'lotus-<level>-<wings>'; the top level with Prismatic's wings for plain 'lotus' (what
/// it is shown as before it is bought) or anything else of its.
AvatarFrame lotusFrameOf(String worn) {
  final m = _lotusShape.firstMatch(worn);
  return lotusFrame(m == null ? lotusTop : int.parse(m.group(1)!), moonfae: m?.group(2) == 'moonfae');
}

/// The Lotus frame at [level] (1 to [lotusTop]) with Moonfae's wings or Prismatic's, made once and kept.
AvatarFrame lotusFrame(int level, {required bool moonfae}) {
  final lv = level.clamp(1, lotusTop);
  final id = 'lotus-$lv-${moonfae ? 'moonfae' : 'prismatic'}';
  return _lotusMade[id] ??= AvatarFrame(id, 'Lotus · Level $lv', 'Lotus Bloom at level $lv of $lotusTop.', (k) {
    const outer = 1.13;
    if (lv >= 4) {
      final sig = moonfae ? PlateSig.fairy : PlateSig.holo;
      k.wings(sig, deg: 120, dist: 0.95, h: moonfae ? 0.36 : 0.34, tilt: 26);
      k.wings(sig, deg: 105, dist: 1.0, h: moonfae ? 0.24 : 0.22, tilt: 62);
    }
    k.arc(0.99, outer, 30, 120, bevel: 7);
    k.nebula(outer - 0.03, 0.035, 36, 108);
    if (lv >= 2) k.rail(outer, outer + 0.05, 56, 68, bevel: 3);
    if (lv >= 3) moonfae ? k.orb(deg: 90, dist: 1.1, h: 0.3) : k.hub(deg: 90, dist: 1.09, h: 0.26);
    if (lv >= 5) {
      k.stars(7, 1.12, 1.41, from: 195, sweep: 150, salt: 45);
      if (moonfae) k.specks(10, 1.05, 1.4, from: 190, sweep: 160);
    }
  }, moonfae: moonfae);
}

/// The Lotus frame [id] names (lotusFrameOf), or the Orbit frame (orbitFrameOf), round a face [face] across, drawn [behind] it or over it: a DressedFace
/// lays one of each, the face between them. It plays on the app's clock where motion is welcome, still otherwise.
class LotusDecoration extends StatefulWidget {
  const LotusDecoration({super.key, required this.id, required this.face, required this.behind});
  final String id;
  final double face;
  final bool behind;

  @override
  State<LotusDecoration> createState() => _LotusDecorationState();
}

class _LotusDecorationState extends State<LotusDecoration> {
  ui.FragmentShader? _shader;
  bool _moving = false, _attached = false;

  @override
  void initState() {
    super.initState();
    _PlateProgram.changed.addListener(_loaded);
    _loaded();
  }

  void _loaded() {
    if (_shader != null) return;
    final p = _PlateProgram.program;
    if (p == null) return;
    _shader = p.fragmentShader();
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _moving = NameTag.debugTime == null && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false) && !context.tokens.reducedMotion;
    if (_moving && !_attached) {
      IonClock.instance.attach();
      _attached = true;
    } else if (!_moving && _attached) {
      IonClock.instance.detach();
      _attached = false;
    }
  }

  @override
  void dispose() {
    _PlateProgram.changed.removeListener(_loaded);
    if (_attached) IonClock.instance.detach();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.face * AvatarFramePainter.box;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(side),
        painter: _LotusPainter(isOrbitFrame(widget.id) ? orbitFrameOf(widget.id) : lotusFrameOf(widget.id), id: widget.id, behind: widget.behind, shader: _shader, moving: _moving, dpr: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1),
      ),
    );
  }
}

/// [AvatarFramePainter] on the app's clock: the moment it draws read as it paints.
class _LotusPainter extends CustomPainter {
  _LotusPainter(this.frame, {required this.id, required this.behind, required this.shader, required this.moving, this.dpr = 1})
      : super(repaint: moving ? IonClock.instance : (NameTag.debugTime != null ? NameTag.debugTicks : null));
  final AvatarFrame frame;
  final String id;
  final bool behind, moving;
  final ui.FragmentShader? shader;
  final double dpr;

  /// Drawn once a tick for every face wearing it at this size (lib/ui/fx_cache.dart).
  @override
  void paint(Canvas canvas, Size size) => FxCache.paint(canvas, size,
      look: ('frame', id, behind, shader != null),
      tick: NameTag.debugTime ?? (moving ? (IonClock.instance.seconds * IonClock.fps).round() : 'still'),
      dpr: dpr,
      bleed: EdgeInsets.all(size.shortestSide * 0.15),
      draw: _draw);

  void _draw(Canvas canvas, Size size) {
    final t = NameTag.debugTime ?? (moving ? IonClock.instance.seconds % plateLoop : null);
    AvatarFramePainter(frame, behind: behind, t: t, shader: shader).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_LotusPainter old) => old.frame != frame || old.behind != behind || old.shader != shader || old.moving != moving || NameTag.debugTime != null;
}
