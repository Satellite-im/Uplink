part of 'name_tags.dart';

// Profile frames in the Galaxy plate's style (Matt, 2026-12-03: "make profile frames based on these designs make 50
// different iterations", after the avatar frames and the Lotus): candidates for a frame round a whole profile card,
// drawn on the picker page (tool/profile_frames). Every part is the Galaxy plate's own, the avatar frames' kit
// (AvatarFrameKit) drawing it: the galaxy panel, Prismatic's light wings and chrome hub, Moonfae's fairy wings and orb,
// the silver rails, the Uplink frame's nebula, the Filigree frame's scrollwork and gems, the stars of its fifth level;
// laid along a card's edges and round its corners in place of round a face.
//
// A frame is drawn on the card's size and [ProfileFramePainter.reach] of its width more on each side, the card in the
// middle. Lengths are in the kit's unit, [CardKit.r]: about a third of the card's width. A card's points are given as
// fractions of it, 0 to 1 across and down ([CardKit.pt]).

/// One candidate profile frame: its id, its name, the approach it takes, and how it is drawn.
class ProfileFrame {
  const ProfileFrame(this.id, this.name, this.approach, this.draw, {this.moonfae = false});
  final String id, name, approach;

  /// Draws the frame with [CardKit]'s parts; called twice, once behind the card and once over it.
  final void Function(CardKit k) draw;

  /// Its wings and gems are Moonfae's: otherwise Prismatic's.
  final bool moonfae;
}

/// Draws [frame] round a card, behind it ([behind]) or over it.
class ProfileFramePainter extends CustomPainter {
  ProfileFramePainter(this.frame, {required this.behind, this.t, this.shader, super.repaint});
  final ProfileFrame frame;
  final bool behind;
  final double? t;
  final ui.FragmentShader? shader;

  /// How far past the card the frame may reach on each side, as a share of the card's width.
  static const reach = 0.26;

  /// The card's rect in a canvas of [size].
  static Rect cardIn(Size size) {
    final w = size.width / (1 + 2 * reach), m = w * reach;
    return Rect.fromLTRB(m, m, size.width - m, size.height - m);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final card = cardIn(size);
    final shim = AvatarFrame(frame.id, frame.name, frame.approach, (_) {}, moonfae: frame.moonfae);
    frame.draw(CardKit._(canvas, card, card.width * 0.32, t, behind, shader, shim, corner: card.width * 0.07));
  }

  @override
  bool shouldRepaint(ProfileFramePainter old) => old.frame != frame || old.t != t || old.behind != behind || old.shader != shader;
}

/// The avatar frames' parts laid along a card: its edges, its corners and the band round it.
class CardKit extends AvatarFrameKit {
  CardKit._(Canvas c, this.card, double r, double? t, bool behind, ui.FragmentShader? shader, AvatarFrame f, {required this.corner}) : super._(c, card.center, r, t, behind, shader, f);

  /// The card, and the radius of its corners, in pixels.
  final Rect card;
  final double corner;

  /// The point [fx] across and [fy] down the card (0 to 1; outside it below 0 and past 1).
  Offset pt(double fx, double fy) => Offset(card.left + fx * card.width, card.top + fy * card.height);

  /// The card's outline [d] units out from its edge (in where [d] is below 0).
  Path rr([double d = 0]) => Path()..addRRect(RRect.fromRectAndRadius(card.inflate(d * r), Radius.circular(math.max(0, corner + d * r))));

  /// The band round the card from [inner] to [outer] units out.
  Path edge2(double inner, double outer) => ring(rr(outer), rr(inner));

  /// [p] where it lies within the card's share [x0]..[x1] across and [y0]..[y1] down (unbounded where not given).
  Path only(Path p, {double x0 = -9, double x1 = 9, double y0 = -9, double y1 = 9}) => Path.combine(PathOperation.intersect, p, Path()..addRect(Rect.fromPoints(pt(x0, y0), pt(x1, y1))));

  /// Draws [draw] as it is and mirrored left to right across the card.
  void pairX(void Function() draw) {
    draw();
    mirrored(draw);
  }

  /// Draws [draw] clipped to the card's share [x0]..[x1] across and [y0]..[y1] down: for lines, which a path
  /// intersection would close.
  void clipTo(void Function() draw, {double x0 = -9, double x1 = 9, double y0 = -9, double y1 = 9}) {
    c.save();
    c.clipRect(Rect.fromPoints(pt(x0, y0), pt(x1, y1)));
    draw();
    c.restore();
  }

  /// Draws [draw] everywhere but over the card: for what lies over the frame's parts yet behind the card.
  void outsideCard(void Function() draw) {
    c.save();
    c.clipPath(Path.combine(PathOperation.difference, Path()..addRect(card.inflate(card.width * 4)), rr()));
    draw();
    c.restore();
  }

  /// Draws [draw] as it is and mirrored top to bottom across the card.
  void pairY(void Function() draw) {
    draw();
    c.save();
    c.translate(0, o.dy);
    c.scale(1, -1);
    c.translate(0, -o.dy);
    draw();
    c.restore();
  }

  /// Draws [draw] at all four corners: as it is (the top left) and mirrored across and down.
  void four(void Function() draw) => pairY(() => pairX(draw));

  /// Silver over [p]: chrome with its dark edge, a shadow under it and light along its top.
  void metal(Path p, {bool back = false}) {
    if (!_here(back)) return;
    final box = p.getBounds();
    _shadow(p);
    _part(p, chrome(box));
    _catch(p, box, share: 0.45);
  }

  /// A silver rail round the card from [inner] to [outer] units out, where [clip] lets it.
  void frameRail(double inner, double outer, {bool back = false, Path? clip}) {
    var p = edge2(inner, outer);
    if (clip != null) p = Path.combine(PathOperation.intersect, p, clip);
    metal(p, back: back);
  }

  /// The galaxy panel round the card from [inner] to [outer] units out, where [clip] lets it.
  void galaxyBand(double inner, double outer, {bool back = false, Path? clip, bool gloss = true}) {
    var p = edge2(inner, outer);
    if (clip != null) p = Path.combine(PathOperation.intersect, p, clip);
    panel(p, back: back, gloss: gloss);
  }

  /// The Uplink frame's nebula stroked along [p], [w] units wide: violet, magenta, rose, see-through between, its
  /// colours drifting along it once a loop.
  void nebulaLine(Path p, double w, {bool back = false, double phase = 0}) {
    if (!_here(back)) return;
    final box = p.getBounds().inflate(w * r);
    final shift = loopAt + phase;
    final cols = [
      AvatarFrameKit.violet.withValues(alpha: 0.15),
      AvatarFrameKit.violet.withValues(alpha: 0.85),
      AvatarFrameKit.violet.withValues(alpha: 0.1),
      AvatarFrameKit.magenta.withValues(alpha: 0.8),
      AvatarFrameKit.magenta.withValues(alpha: 0.12),
      AvatarFrameKit.rose.withValues(alpha: 0.65),
      AvatarFrameKit.rose.withValues(alpha: 0.15),
    ];
    final dx = box.width * (t == null ? 0 : shift % 1);
    c.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * r
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(colors: [...cols, ...cols.reversed], tileMode: TileMode.repeated).createShader(Rect.fromLTWH(box.left - dx, box.top, box.width, box.height)),
    );
  }

  /// [p] as a fine glowing line in the accent.
  void glowLine(Path p, double w, {bool back = false, double strength = 0.7}) {
    if (!_here(back)) return;
    c.drawPath(
      p,
      glow(a.withValues(alpha: strength), w * r * 1.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * r,
    );
    c.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, w * r * 0.35)
        ..color = Color.lerp(a, AvatarFrameKit._white, 0.6)!.withValues(alpha: strength),
    );
  }

  /// The Galaxy plate's wings at [p], spreading toward [deg] (180 to the left) tilted [tilt], at a plate height of [h];
  /// mirrored across the card where [mirror].
  void wingsAt(PlateSig g, Offset p, {double deg = 180, double h = 0.4, double tilt = 0, bool mirror = true, bool back = true, bool turnUp = false}) {
    if (!_here(back)) return;
    void one() {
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
  }

  /// Prismatic's hub at [p].
  void hubAt(Offset p, {double h = 0.3, bool back = false}) {
    if (!_here(back)) return;
    c.save();
    c.translate(p.dx, p.dy);
    _sig(PlateSig.holo, h)._hub();
    c.restore();
  }

  /// Moonfae's orb at [p].
  void orbAt(Offset p, {double h = 0.3, bool back = false}) {
    if (!_here(back)) return;
    c.save();
    c.translate(p.dx, p.dy);
    _sig(PlateSig.fairy, h)._orb();
    c.restore();
  }

  /// The core that matches the frame's wings, at [p].
  void coreAt(Offset p, {double h = 0.3, bool back = false}) => frame.moonfae ? orbAt(p, h: h * 1.1, back: back) : hubAt(p, h: h, back: back);

  Iterable<Offset> _scatter(int n, int salt, bool Function(Offset) keep, Rect within) sync* {
    final rnd = math.Random(frame.id.hashCode ^ salt);
    var made = 0, tries = 0;
    while (made < n && tries++ < n * 60) {
      final p = Offset(within.left + rnd.nextDouble() * within.width, within.top + rnd.nextDouble() * within.height);
      if (!keep(p)) continue;
      made++;
      yield p;
    }
  }

  /// [n] of the fifth level's stars twinkling in [area] (round the card, from [inner] to [outer] units out, where none
  /// is given), each at a pace of its own.
  void starsAbout(int n, {double inner = 0.12, double outer = 0.7, Path? area, double size = 0.075, int salt = 1, bool back = false}) {
    if (!_here(back)) return;
    final zone = area ?? edge2(inner, outer);
    final pts = _scatter(n, salt, zone.contains, zone.getBounds()).toList();
    for (final (i, p) in pts.indexed) {
      final own = math.Random(frame.id.hashCode ^ (i * 7919) ^ salt);
      var k = r * size * (0.55 + own.nextDouble() * 0.6);
      var shine = 0.6;
      final beat = 0.5 + 0.5 * wave(2 + own.nextInt(4), own.nextDouble() * math.pi * 2);
      if (t != null) {
        k *= 0.55 + 0.6 * beat;
        shine = 0.25 + 0.55 * beat;
      }
      c.save();
      c.translate(p.dx, p.dy);
      if (t != null) c.rotate(0.3 * wave(1, own.nextDouble() * math.pi * 2));
      c.drawPath(_sparkle(Offset.zero, k * 1.6), glow(a.withValues(alpha: shine), k));
      c.drawPath(_sparkle(Offset.zero, k), Paint()..color = i.isEven ? a : AvatarFrameKit._white);
      c.restore();
    }
  }

  /// Moonfae's little points of light in [area] (round the card where none is given), twinkling and bobbing.
  void specksAbout(int n, {double inner = 0.05, double outer = 0.6, Path? area, int salt = 3, bool back = false}) {
    if (!_here(back)) return;
    final zone = area ?? edge2(inner, outer);
    final pts = _scatter(n, salt, zone.contains, zone.getBounds()).toList();
    for (final (i, p0) in pts.indexed) {
      var p = p0;
      var k = r * (0.014 + (i * 37 % 10) / 10 * 0.016);
      var shine = 0.55;
      if (t != null) {
        final own = math.Random(salt * 31 + i);
        final beat = 0.5 + 0.5 * wave(2 + own.nextInt(4), own.nextDouble() * math.pi * 2);
        k *= 0.6 + 0.5 * beat;
        shine = 0.2 + 0.5 * beat;
        p = p.translate(0, r * 0.04 * wave(1 + own.nextInt(2), own.nextDouble() * math.pi * 2));
      }
      c.drawCircle(p, k * 2.4, glow(a.withValues(alpha: shine), k * 1.6));
      c.drawCircle(p, k, Paint()..color = Color.lerp(a2, AvatarFrameKit._white, 0.5)!);
    }
  }

  /// A light running along [p] [speed] times a loop: a glowing head with a tail [tail] of the path long fading behind
  /// it, the core at its head where [withCore].
  void runner(Path p, {int speed = 1, double tail = 0.2, double phase = 0, double w = 0.06, bool withCore = false, bool back = false, bool reverse = false, bool nebula = false}) {
    if (!_here(back)) return;
    final metrics = p.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final m = metrics.first;
    var u = (loopAt * speed + phase) % 1;
    if (reverse) u = 1 - u;
    final len = m.length, head = u * len;
    const steps = 22;
    for (var i = steps; i >= 1; i--) {
      final a0 = head - (reverse ? -1 : 1) * tail * len * (i / steps);
      final a1 = head - (reverse ? -1 : 1) * tail * len * ((i - 1) / steps);
      final lo = math.min(a0, a1), hi = math.max(a0, a1);
      final seg = Path();
      for (final (s, e) in [(lo, hi)]) {
        if (s < 0) {
          seg.addPath(m.extractPath(len + s, len), Offset.zero);
          seg.addPath(m.extractPath(0, e), Offset.zero);
        } else if (e > len) {
          seg.addPath(m.extractPath(s, len), Offset.zero);
          seg.addPath(m.extractPath(0, e - len), Offset.zero);
        } else {
          seg.addPath(m.extractPath(s, e), Offset.zero);
        }
      }
      final f = 1 - i / steps;
      final col = nebula ? Color.lerp(AvatarFrameKit.violet, AvatarFrameKit.rose, f)! : a;
      c.drawPath(
        seg,
        glow(col.withValues(alpha: 0.5 * f), w * r)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * r * (0.4 + f),
      );
      c.drawPath(
        seg,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * r * 0.35 * (0.3 + f)
          ..strokeCap = StrokeCap.round
          ..color = Color.lerp(col, AvatarFrameKit._white, 0.5)!.withValues(alpha: f),
      );
    }
    final tan = m.getTangentForOffset(head.clamp(0, len));
    if (tan == null) return;
    if (withCore) {
      coreAt(tan.position, h: w * 3.4, back: back);
    } else {
      c.drawCircle(tan.position, w * r * 1.6, glow(a.withValues(alpha: 0.9), w * r * 1.2));
      c.drawCircle(tan.position, w * r * 0.45, Paint()..color = AvatarFrameKit._white);
    }
  }

  /// Prismatic's hex net over [band], lit by a bar of light going down the card [beats] times a loop (across it where
  /// [across]); the net faintly there throughout.
  void hexScan(Path band, {int beats = 1, bool across = false, bool back = false, double k = 0.07, double faint = 0.14}) {
    if (!_here(back)) return;
    final box = band.getBounds().inflate(r * 0.1);
    final hex = _sig(PlateSig.holo, 1.0);
    final u = t == null ? 0.35 : (t! / plateLoop * beats) % 1;
    c.save();
    c.clipPath(band);
    if (faint > 0) hex.hexes(box, k * r, a2.withValues(alpha: faint));
    c.saveLayer(box, Paint());
    c.drawRect(box, Paint()..color = a.withValues(alpha: 0.45));
    hex.hexes(box, k * r, a2.withValues(alpha: 0.95));
    final p = -0.2 + 1.4 * u;
    c.drawRect(
      box,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = LinearGradient(
          begin: across ? Alignment.centerLeft : Alignment.topCenter,
          end: across ? Alignment.centerRight : Alignment.bottomCenter,
          colors: const [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
          stops: [(p - 0.12).clamp(0.0, 1.0), p.clamp(0.0, 1.0), (p + 0.05).clamp(0.0, 1.0)],
        ).createShader(box),
    );
    c.restore();
    c.restore();
    c.drawPath(
      band,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.7, r * 0.016)
        ..color = Color.lerp(a2, AvatarFrameKit._white, 0.5)!.withValues(alpha: 0.7),
    );
  }

  /// A glint of white sweeping across [band] once a loop, as light catches polished metal.
  void sheen(Path band, {bool back = false, double phase = 0}) {
    if (!_here(back)) return;
    final box = band.getBounds();
    final u = t == null ? 0.3 : ((t! / plateLoop) + phase) % 1;
    final x = box.left - box.width * 0.4 + box.width * 1.8 * u;
    c.save();
    c.clipPath(band);
    c.drawRect(
      box,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = LinearGradient(
          colors: const [Color(0x00FFFFFF), Color(0x66FFFFFF), Color(0x00FFFFFF)],
          stops: const [0, 0.5, 1],
          transform: GradientRotation(0.5),
        ).createShader(Rect.fromLTWH(x - box.width * 0.15, box.top, box.width * 0.3, box.height)),
    );
    c.restore();
  }

  /// A Filigree scroll at [p]: a fine silver line run in from [from] and curling round [turns] times, [size] units
  /// across, a gem in its eye.
  void curl(Offset from, Offset p, double size, {double turns = 1.2, bool cw = true, bool back = false, bool gemmed = true}) {
    if (!_here(back)) return;
    final path = Path()..moveTo(from.dx, from.dy);
    final start = math.atan2(from.dy - p.dy, from.dx - p.dx);
    final r0 = (from - p).distance.clamp(0.0, size * r);
    final n = 48;
    for (var i = 0; i <= n; i++) {
      final u = i / n;
      final ang = start + (cw ? 1 : -1) * u * turns * math.pi * 2;
      final rr = r0 * (1 - 0.75 * u);
      final q = p + Offset(math.cos(ang), math.sin(ang)) * rr;
      path.lineTo(q.dx, q.dy);
    }
    silverLine(path, 0.028, back: back);
    if (gemmed) gem(p, 0.035);
  }

  /// A small Galaxy plate filling [b] (in pixels): its panel, its nebula along its top and its rails.
  void plateIn(Rect b, {PlateBody body = PlateBody.blade, bool back = false, bool rails = true}) =>
      plate(Rect.fromLTRB((b.left - o.dx) / r, (b.top - o.dy) / r, (b.right - o.dx) / r, (b.bottom - o.dy) / r), body: body, back: back, rails: rails);

  /// A silver bar from [p0] to [p1] [w] units thick.
  void barAt(Offset p0, Offset p1, double w, {bool back = false}) => bar(p0, p1, w, back: back);

  /// A line of [n] gems from [p0] to [p1].
  void gemLine(int n, Offset p0, Offset p1, {double k = 0.035, bool back = false}) {
    if (!_here(back)) return;
    for (var i = 0; i < n; i++) {
      gem(Offset.lerp(p0, p1, n == 1 ? 0.5 : i / (n - 1))!, k);
    }
  }

  /// Silver spikes from [base] toward [deg]: [n] fanned across [spread] degrees, the middle one longest.
  void spikes(Offset base, int n, double len, {double deg = 270, double spread = 60, double w = 0.09, bool back = true}) {
    if (!_here(back)) return;
    for (var i = 0; i < n; i++) {
      final f = n == 1 ? 0.5 : i / (n - 1);
      final d = (deg - spread / 2 + spread * f) * math.pi / 180;
      final l = len * (1 - 0.45 * (2 * (f - 0.5)).abs()) * r;
      final dir = Offset(math.cos(d), math.sin(d)), nrm = Offset(-dir.dy, dir.dx) * w * r / 2;
      final p = Path()
        ..moveTo(base.dx + nrm.dx, base.dy + nrm.dy)
        ..lineTo(base.dx + dir.dx * l, base.dy + dir.dy * l)
        ..lineTo(base.dx - nrm.dx, base.dy - nrm.dy)
        ..close();
      metal(p, back: back);
    }
  }

  /// An ellipse round the card's middle, [rx] by [ry] units, turned [turn] degrees.
  Path ellipse(double rx, double ry, {double turn = 0}) {
    final p = Path()..addOval(Rect.fromCenter(center: Offset.zero, width: rx * 2 * r, height: ry * 2 * r));
    final m = Matrix4.identity()
      ..translateByDouble(o.dx, o.dy, 0, 1)
      ..rotateZ(turn * math.pi / 180);
    return p.transform(m.storage);
  }

  /// A soft glow of the accent behind the card's edge, breathing in and out [beats] times a loop.
  void aura(double w, {int beats = 1, double strength = 0.55}) {
    if (!_here(true)) return;
    final s = strength * (t == null ? 1 : 0.7 + 0.3 * (0.5 + 0.5 * wave(beats)));
    c.drawPath(
      rr(0.02),
      glow(a.withValues(alpha: s), w * r)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * r,
    );
  }
}

/// The candidates: fifty approaches to a profile card's frame, from the Galaxy plate's parts.
final List<ProfileFrame> profileFrames = [..._profileFrames(), ..._spineStars()];

List<ProfileFrame> _profileFrames() {
  const holo = PlateSig.holo, fairy = PlateSig.fairy;
  return [
    ProfileFrame('rail', 'Silver Rail', 'The plate\'s silver rail round the whole card, the galaxy\'s nebula glinting along its inside.', (k) {
      k.frameRail(0.02, 0.09);
      k.nebulaLine(k.rr(0.0), 0.03);
      k.sheen(k.edge2(0.02, 0.09));
    }),
    ProfileFrame('galaxy-border', 'Galaxy Border', 'A band of the galaxy panel all round, fine silver at both its edges.', (k) {
      k.galaxyBand(0.02, 0.16);
      k.silverLine(k.rr(0.02), 0.02);
      k.silverLine(k.rr(0.16), 0.02);
    }),
    ProfileFrame('crest', 'Crest', 'Prismatic\'s wings spreading over the card\'s top from a hub at its middle, the plate\'s rails along top and foot.', (k) {
      k.wingsAt(holo, k.pt(0.5, 0) + Offset(0, -k.r * 0.05), deg: 180, h: 0.5, tilt: 18);
      k.frameRail(0.02, 0.08, clip: k.only(k.rr(1), y1: 0.08));
      k.frameRail(0.02, 0.08, clip: k.only(k.rr(1), y0: 0.92));
      k.hubAt(k.pt(0.5, 0), h: 0.4);
    }),
    ProfileFrame('moon-crest', 'Moon Crest', 'Moonfae\'s fairy wings over the card\'s top round its orb, the galaxy\'s nebula along the edge, specks drifting.', (k) {
      k.wingsAt(fairy, k.pt(0.5, 0), deg: 180, h: 0.55, tilt: 14);
      k.galaxyBand(0.02, 0.09, clip: k.only(k.rr(1), y1: 0.12));
      k.orbAt(k.pt(0.5, 0), h: 0.42);
      k.specksAbout(14, area: k.only(k.edge2(0.05, 0.9), y1: 0.2));
    }, moonfae: true),
    ProfileFrame('footwings', 'Footwings', 'The wings spread under the card from its foot, the core at their root, as if it were lifted.', (k) {
      k.wingsAt(holo, k.pt(0.5, 1) + Offset(0, k.r * 0.04), deg: 180, h: 0.5, tilt: -20, turnUp: true);
      k.galaxyBand(0.02, 0.08, clip: k.only(k.rr(1), y0: 0.86));
      k.hubAt(k.pt(0.5, 1), h: 0.4);
    }),
    ProfileFrame('corner-wings', 'Corner Wings', 'Small fairy wings at all four corners, angled out, a thin silver line between them.', (k) {
      k.silverLine(k.rr(0.03), 0.022);
      k.four(() => k.wingsAt(fairy, k.pt(0, 0), deg: 225, h: 0.3, tilt: 0, mirror: false));
      k.four(() => k.orbAt(k.pt(0, 0) + Offset(k.corner * 0.3, k.corner * 0.3), h: 0.24));
    }, moonfae: true),
    ProfileFrame('angel', 'Angel', 'Great Moonfae wings from behind the card\'s sides at its shoulders, spread wide.', (k) {
      k.wingsAt(fairy, k.pt(0, 0.28), deg: 180, h: 0.75, tilt: 22);
      k.silverLine(k.rr(0.03), 0.024);
      k.specksAbout(16, area: k.only(k.edge2(0.1, 1.2), y1: 0.6));
    }, moonfae: true),
    ProfileFrame('header-plate', 'Header Plate', 'A Galaxy plate across the card\'s top edge, its rails and nebula, a fine silver line round the rest.', (k) {
      k.silverLine(k.rr(0.03), 0.022);
      k.plateIn(Rect.fromCenter(center: k.pt(0.5, 0), width: k.card.width * 0.62, height: k.r * 0.32));
    }),
    ProfileFrame('plates', 'Top and Foot', 'A Galaxy plate across the top and another across the foot, joined by silver down the sides.', (k) {
      k.frameRail(0.02, 0.06, clip: k.only(k.rr(1), y0: 0.05, y1: 0.95));
      k.plateIn(Rect.fromCenter(center: k.pt(0.5, 0), width: k.card.width * 0.7, height: k.r * 0.3));
      k.plateIn(
        Rect.fromCenter(center: k.pt(0.5, 1), width: k.card.width * 0.5, height: k.r * 0.24),
        body: PlateBody.crescent,
      );
    }),
    ProfileFrame('brackets', 'Brackets', 'The galaxy panel in brackets at the four corners, silver edged, the sides between them bare.', (k) {
      final b = k.only(k.edge2(0.02, 0.14), x1: 0.3, y1: 0.22);
      k.four(() {
        k.panel(b);
        k.clipTo(() => k.silverLine(k.rr(0.14), 0.02), x1: 0.3, y1: 0.22);
      });
    }),
    ProfileFrame('runner', 'Runner', 'A fine silver rail with a light running round it, its tail fading behind.', (k) {
      k.frameRail(0.02, 0.06);
      k.runner(k.rr(0.04), w: 0.07, tail: 0.25);
    }),
    ProfileFrame('twin-runners', 'Twin Runners', 'The nebula along the card\'s edge and two lights running round it the opposite ways.', (k) {
      k.nebulaLine(k.rr(0.05), 0.05);
      k.runner(k.rr(0.05), w: 0.06, tail: 0.18, nebula: true);
      k.runner(k.rr(0.05), w: 0.06, tail: 0.18, reverse: true, phase: 0.5, nebula: true);
    }, moonfae: true),
    ProfileFrame('hex-scan', 'Hex Scan', 'Prismatic\'s hex net all round the card, lit by a bar of light going down it.', (k) {
      k.hexScan(k.edge2(0.02, 0.16));
      k.silverLine(k.rr(0.16), 0.018);
    }),
    ProfileFrame('hex-corners', 'Hex Corners', 'Hex-netted light in the four corners, swept down by light, chrome rails on top and foot.', (k) {
      k.four(() => k.hexScan(k.only(k.edge2(0.02, 0.22), x1: 0.35, y1: 0.25), faint: 0.2));
      k.frameRail(0.02, 0.06, clip: k.only(k.rr(1), x0: 0.3, x1: 0.7, y1: 0.1));
      k.frameRail(0.02, 0.06, clip: k.only(k.rr(1), x0: 0.3, x1: 0.7, y0: 0.9));
    }),
    ProfileFrame('filigree', 'Filigree', 'The Filigree frame\'s scrollwork curling out at the four corners, a gem in each curl, a fine silver line round.', (k) {
      k.silverLine(k.rr(0.03), 0.02);
      k.four(() {
        k.curl(k.pt(0.18, 0) + Offset(0, -k.r * 0.03), k.pt(0.08, 0) + Offset(0, -k.r * 0.2), 0.16);
        k.curl(k.pt(0, 0.14) + Offset(-k.r * 0.03, 0), k.pt(0, 0.05) + Offset(-k.r * 0.2, 0), 0.16, cw: false);
      });
    }),
    ProfileFrame('filigree-crown', 'Filigree Crown', 'Scrollwork rising over the card\'s top to a silver diamond and gem, the galaxy along the top edge.', (k) {
      k.galaxyBand(0.02, 0.08, clip: k.only(k.rr(1), x0: 0.2, x1: 0.8, y1: 0.1));
      k.pairX(() {
        k.curl(k.pt(0.5, 0) + Offset(-k.r * 0.12, -k.r * 0.08), k.pt(0.3, 0) + Offset(0, -k.r * 0.3), 0.22);
      });
      k.spikes(k.pt(0.5, 0) + Offset(0, -k.r * 0.05), 1, 0.4, w: 0.12, back: false);
      k.gem(k.pt(0.5, 0) + Offset(0, -k.r * 0.1), 0.05);
    }),
    ProfileFrame('starfield', 'Starfield', 'The galaxy panel round the card and the fifth level\'s stars twinkling all about it.', (k) {
      k.galaxyBand(0.02, 0.1);
      k.starsAbout(22, inner: 0.14, outer: 0.75);
    }),
    ProfileFrame('fairy-dust', 'Fairy Dust', 'A fine silver line, Moonfae\'s orb at the foot and its specks drifting all round.', (k) {
      k.silverLine(k.rr(0.03), 0.02);
      k.specksAbout(40, inner: 0.05, outer: 0.7);
      k.orbAt(k.pt(0.5, 1), h: 0.4);
    }, moonfae: true),
    ProfileFrame('pillars', 'Pillars', 'Silver pillars down both sides, a hub capping each end.', (k) {
      k.pairX(() {
        k.barAt(k.pt(0, 0.04) + Offset(-k.r * 0.08, 0), k.pt(0, 0.96) + Offset(-k.r * 0.08, 0), 0.1);
        k.hubAt(k.pt(0, 0.04) + Offset(-k.r * 0.08, 0), h: 0.3);
        k.hubAt(k.pt(0, 0.96) + Offset(-k.r * 0.08, 0), h: 0.3);
      });
    }),
    ProfileFrame('gate', 'Gate', 'Silver pillars and an arch of the galaxy over the card\'s top, the core at its keystone.', (k) {
      final arch = Path()..addArc(Rect.fromLTRB(k.card.left - k.r * 0.12, k.card.top - k.card.width * 0.32, k.card.right + k.r * 0.12, k.card.top + k.card.width * 0.32), math.pi, math.pi);
      final band = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromLTRB(k.card.left - k.r * 0.2, k.card.top - k.card.width * 0.36, k.card.right + k.r * 0.2, k.card.top + k.card.width * 0.36)),
        Path()..addOval(Rect.fromLTRB(k.card.left - k.r * 0.06, k.card.top - k.card.width * 0.28, k.card.right + k.r * 0.06, k.card.top + k.card.width * 0.28)),
      );
      k.panel(k.only(band, y1: 0.0), back: true);
      k.silverLine(arch, 0.02, back: true);
      k.pairX(() => k.barAt(k.pt(0, 0) + Offset(-k.r * 0.13, 0), k.pt(0, 1) + Offset(-k.r * 0.13, 0), 0.09));
      k.coreAt(Offset(k.o.dx, k.card.top - k.card.width * 0.32), h: 0.36);
    }),
    ProfileFrame('arch-wings', 'Arch', 'An arch of the galaxy over the card, Prismatic\'s wings spreading from its feet.', (k) {
      final band = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromLTRB(k.card.left - k.r * 0.12, k.card.top - k.card.width * 0.3, k.card.right + k.r * 0.12, k.card.top + k.card.width * 0.3)),
        Path()..addOval(Rect.fromLTRB(k.card.left + k.r * 0.0, k.card.top - k.card.width * 0.22, k.card.right - k.r * 0.0, k.card.top + k.card.width * 0.22)),
      );
      k.wingsAt(holo, k.pt(0, 0.04), deg: 180, h: 0.42, tilt: 30);
      k.panel(k.only(band, y1: 0.0), back: true);
      k.hexScan(k.only(band, y1: 0.0), across: true, back: true);
    }),
    ProfileFrame('banner-top', 'Banner', 'The galaxy across the top of the card like a banner, stars over it.', (k) {
      k.galaxyBand(-0.0, 0.14, clip: k.only(k.rr(1), y1: 0.14));
      k.clipTo(() => k.nebulaLine(k.rr(0.14), 0.03), y1: 0.1);
      k.starsAbout(10, area: k.only(k.edge2(0.2, 0.7), y1: 0.1));
    }),
    ProfileFrame('tab', 'Tab', 'A galaxy tab at the middle of the card\'s top holding the core, silver along the rest of the top.', (k) {
      final tab = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: k.pt(0.5, 0), width: k.card.width * 0.34, height: k.r * 0.34), Radius.circular(k.r * 0.17)));
      k.frameRail(0.02, 0.06, clip: k.only(k.rr(1), y1: 0.12));
      k.panel(tab);
      k.silverLine(tab, 0.02);
      k.coreAt(k.pt(0.5, 0), h: 0.3);
    }, moonfae: true),
    ProfileFrame('spine', 'Spine', 'The galaxy down the card\'s left edge, the wings rising from its top.', (k) {
      k.wingsAt(fairy, k.pt(0, 0.02), deg: 210, h: 0.5, tilt: 10, mirror: false);
      k.galaxyBand(0.02, 0.14, clip: k.only(k.rr(1), x1: 0.0));
      k.clipTo(() => k.silverLine(k.rr(0.14), 0.02), x1: 0.0);
      k.orbAt(k.pt(0, 0.02) + Offset(-k.r * 0.08, 0), h: 0.32);
    }, moonfae: true),
    ProfileFrame('diagonal', 'Diagonal', 'The galaxy at the top left and the foot right only, cornered in silver, opposite each other.', (k) {
      final b = k.only(k.edge2(0.02, 0.14), x1: 0.45, y1: 0.35);
      void corner() {
        k.panel(b);
        k.clipTo(() => k.silverLine(k.rr(0.14), 0.02), x1: 0.45, y1: 0.35);
      }

      corner();
      k.c.save();
      k.c.translate(k.o.dx, k.o.dy);
      k.c.rotate(math.pi);
      k.c.translate(-k.o.dx, -k.o.dy);
      corner();
      k.c.restore();
      k.hubAt(k.pt(0, 0), h: 0.3);
      k.hubAt(k.pt(1, 1), h: 0.3);
    }),
    ProfileFrame('orbit', 'Orbit', 'A tilted silver orbit round the whole card, its far half behind it, an orb riding it round.', (k) {
      final e = k.ellipse(k.card.width * 0.68 / k.r, k.card.height * 0.42 / k.r, turn: -22);
      k.silverLine(e, 0.022, back: true);
      k.clipTo(() => k.silverLine(e, 0.022), y0: 0.5);
      k.runner(e, w: 0.07, tail: 0.15, withCore: true, back: k.loopAt > 0.5);
    }, moonfae: true),
    ProfileFrame('double-rail', 'Double Rail', 'Two silver rails with the galaxy between them, gems at the middle of each side.', (k) {
      k.galaxyBand(0.06, 0.13, gloss: false);
      k.frameRail(0.02, 0.06);
      k.frameRail(0.13, 0.17);
      for (final p in [k.pt(0.5, 0), k.pt(0.5, 1), k.pt(0, 0.5), k.pt(1, 0.5)]) {
        final d = (p - k.o);
        k.gem(p + d / d.distance * k.r * 0.095, 0.045);
      }
    }),
    ProfileFrame('chains', 'Chains', 'Silver chains hung across the top between corner hubs, a fine rail round the card.', (k) {
      k.silverLine(k.rr(0.03), 0.02);
      k.chain(k.pt(0, 0), k.pt(0.5, 0.04));
      k.chain(k.pt(0.5, 0.04), k.pt(1, 0));
      k.hubAt(k.pt(0, 0), h: 0.3);
      k.hubAt(k.pt(1, 0), h: 0.3);
      k.hubAt(k.pt(0.5, 0.04), h: 0.24);
    }),
    ProfileFrame('signal', 'Signal', 'Arcs of signal widening from the top right corner, the core sending them, a fine line round.', (k) {
      k.silverLine(k.rr(0.03), 0.02);
      final p = k.pt(1, 0);
      for (var i = 0; i < 4; i++) {
        final u = ((k.loopAt * 2) + i / 4) % 1;
        final rad = k.r * (0.15 + 0.55 * u);
        k.c.drawArc(
          Rect.fromCircle(center: p, radius: rad),
          -math.pi * 0.62,
          math.pi * 0.74,
          false,
          k.glow(k.a.withValues(alpha: 0.9 * (1 - u)), k.r * 0.02)
            ..style = PaintingStyle.stroke
            ..strokeWidth = k.r * 0.035,
        );
      }
      k.coreAt(p, h: 0.34);
    }),
    ProfileFrame('halo', 'Halo', 'A soft glow of the accent all round the card, breathing, a fine silver line at its edge.', (k) {
      k.aura(0.18);
      k.silverLine(k.rr(0.02), 0.018);
    }, moonfae: true),
    ProfileFrame('prism-edge', 'Prism Edge', 'Prismatic\'s hex net in a slim band round the card, a spectrum sheen sweeping over it.', (k) {
      k.hexScan(k.edge2(0.02, 0.09), across: true, beats: 2);
      k.sheen(k.edge2(0.02, 0.09));
      k.frameRail(0.09, 0.12);
    }),
    ProfileFrame('twin-crests', 'Twin Crests', 'The wings at the top and again at the foot, each round its hub, mirror images.', (k) {
      k.pairY(() {
        k.wingsAt(holo, k.pt(0.5, 0), deg: 180, h: 0.4, tilt: 18);
        k.hubAt(k.pt(0.5, 0), h: 0.32);
      });
    }),
    ProfileFrame('butterfly', 'Butterfly', 'Two pairs of fairy wings from the card\'s sides, the upper pair large and the lower small.', (k) {
      k.wingsAt(fairy, k.pt(0, 0.35), deg: 180, h: 0.62, tilt: 26);
      k.wingsAt(fairy, k.pt(0, 0.62), deg: 180, h: 0.4, tilt: -30, turnUp: true);
      k.silverLine(k.rr(0.03), 0.02);
      k.pairX(() => k.orbAt(k.pt(0, 0.48) + Offset(-k.r * 0.03, 0), h: 0.3));
    }, moonfae: true),
    ProfileFrame('lotus-card', 'Lotus', 'The Lotus round a card: a galaxy cradle under its foot and two pairs of wings opening from it.', (k) {
      k.wingsAt(fairy, k.pt(0.5, 1) + Offset(0, -k.r * 0.05), deg: 180, h: 0.55, tilt: 30);
      k.wingsAt(fairy, k.pt(0.5, 1), deg: 180, h: 0.36, tilt: 62);
      k.galaxyBand(0.02, 0.12, clip: k.only(k.rr(1), x0: 0.1, x1: 0.9, y0: 0.9));
      k.frameRail(0.12, 0.16, clip: k.only(k.rr(1), x0: 0.3, x1: 0.7, y0: 0.9));
      k.orbAt(k.pt(0.5, 1) + Offset(0, k.r * 0.1), h: 0.36);
      k.starsAbout(8, area: k.only(k.edge2(0.15, 0.6), y1: 0.15));
    }, moonfae: true),
    ProfileFrame('folded', 'Folded', 'Prismatic\'s wings at the top corners folded in over the card\'s top edge.', (k) {
      k.wingsAt(holo, k.pt(0, 0), deg: 135, h: 0.45, tilt: 70);
      k.frameRail(0.02, 0.06, clip: k.only(k.rr(1), y0: 0.1));
      k.pairX(() => k.hubAt(k.pt(0, 0), h: 0.3));
    }),
    ProfileFrame('comet-top', 'Comet', 'A comet of the galaxy running back and forth along the card\'s top, its trail behind it.', (k) {
      k.frameRail(0.02, 0.05);
      final top = Path()
        ..moveTo(k.card.left + k.corner, k.card.top - k.r * 0.12)
        ..lineTo(k.card.right - k.corner, k.card.top - k.r * 0.12)
        ..lineTo(k.card.left + k.corner, k.card.top - k.r * 0.12);
      k.runner(top, w: 0.08, tail: 0.18, withCore: true, nebula: true);
    }, moonfae: true),
    ProfileFrame('meteors', 'Meteors', 'Meteors falling past the card\'s corners, each with its trail, a fine rail round.', (k) {
      k.silverLine(k.rr(0.03), 0.02);
      for (final (i, (x, y)) in [(-0.15, -0.2), (0.9, -0.25), (1.1, 0.5), (-0.1, 0.7)].indexed) {
        final p0 = k.pt(x, y), p1 = p0 + Offset(k.r * 0.5, k.r * 0.9);
        final line = Path()
          ..moveTo(p0.dx, p0.dy)
          ..lineTo(p1.dx, p1.dy);
        k.runner(line, w: 0.05, tail: 0.6, phase: i * 0.27, speed: 2, nebula: true);
      }
    }),
    ProfileFrame('constellation', 'Constellation', 'Stars at the card\'s corners and middles joined by fine silver lines just outside it.', (k) {
      final pts = [k.pt(-0.06, -0.04), k.pt(0.5, -0.07), k.pt(1.06, -0.04), k.pt(1.09, 0.5), k.pt(1.06, 1.04), k.pt(0.5, 1.07), k.pt(-0.06, 1.04), k.pt(-0.09, 0.5)];
      final path = Path()..addPolygon(pts, true);
      k.silverLine(path, 0.014);
      for (final (i, p) in pts.indexed) {
        k.starsAbout(
          1,
          area: Path()..addOval(Rect.fromCircle(center: p, radius: 2)),
          size: i.isEven ? 0.12 : 0.08,
          salt: i + 5,
        );
      }
    }),
    ProfileFrame('gems', 'Gem Rails', 'Silver rails on top and foot set with gems, the galaxy between the gems.', (k) {
      for (final y in [0.0, 1.0]) {
        final clip = k.only(k.rr(1), x0: 0.08, x1: 0.92, y0: y == 0 ? -1 : 0.95, y1: y == 0 ? 0.05 : 2);
        k.galaxyBand(0.02, 0.12, clip: clip);
        k.frameRail(0.12, 0.15, clip: clip);
        final yy = y == 0 ? k.card.top - k.r * 0.07 : k.card.bottom + k.r * 0.07;
        k.gemLine(7, Offset(k.card.left + k.card.width * 0.15, yy), Offset(k.card.right - k.card.width * 0.15, yy), k: 0.032);
      }
    }, moonfae: true),
    ProfileFrame('crown', 'Crown', 'A crown of silver spikes over the card\'s top round its hub.', (k) {
      k.spikes(k.pt(0.5, 0), 7, 0.62, spread: 100);
      k.frameRail(0.02, 0.07, clip: k.only(k.rr(1), y1: 0.1));
      k.hubAt(k.pt(0.5, 0), h: 0.36);
    }),
    ProfileFrame('sunburst', 'Sunburst', 'Silver rays fanning out from behind both top corners.', (k) {
      k.pairX(() => k.spikes(k.pt(0, 0), 5, 0.6, deg: 225, spread: 80, w: 0.08));
      k.silverLine(k.rr(0.03), 0.02);
      k.pairX(() => k.coreAt(k.pt(0, 0), h: 0.3));
    }, moonfae: true),
    ProfileFrame('nebula-edge', 'Nebula Edge', 'The Uplink frame\'s nebula all round the card, its colours drifting along it.', (k) {
      k.nebulaLine(k.rr(0.06), 0.1);
      k.silverLine(k.rr(0.01), 0.016);
    }),
    ProfileFrame('panel-frame', 'Panel Frame', 'A deep band of the galaxy with silver rails at both its edges and scrolls at its corners.', (k) {
      k.galaxyBand(0.05, 0.22);
      k.frameRail(0.01, 0.05);
      k.frameRail(0.22, 0.26);
      k.four(() => k.curl(k.pt(0.12, 0) + Offset(0, -k.r * 0.26), k.pt(0, 0) + Offset(-k.r * 0.18, -k.r * 0.18), 0.12));
    }, moonfae: true),
    ProfileFrame('minimal', 'Minimal', 'Just a fine silver line round the card, the core small at its top.', (k) {
      k.silverLine(k.rr(0.02), 0.016);
      k.coreAt(k.pt(0.5, 0), h: 0.22);
    }),
    ProfileFrame('mantle', 'Mantle', 'Moonfae\'s wings rising from behind the card\'s shoulders, up and out.', (k) {
      k.wingsAt(fairy, k.pt(0.08, 0.06), deg: 225, h: 0.62, tilt: 0);
      k.galaxyBand(0.02, 0.08, clip: k.only(k.rr(1), y1: 0.1));
      k.specksAbout(12, area: k.only(k.edge2(0.1, 1.1), y1: 0.15));
    }, moonfae: true),
    ProfileFrame('four-cores', 'Four Cores', 'A hub at each corner and the silver rail between, a light running from one to the next.', (k) {
      k.frameRail(0.02, 0.07);
      k.runner(k.rr(0.045), w: 0.05, tail: 0.12, speed: 2);
      k.four(() => k.hubAt(k.pt(0, 0) + Offset(k.corner * 0.3, k.corner * 0.3), h: 0.32));
    }),
    ProfileFrame('low-wings', 'Low Wings', 'Large wings from the card\'s foot corners, sweeping down and out.', (k) {
      k.wingsAt(holo, k.pt(0, 1), deg: 160, h: 0.6, tilt: -10, turnUp: true);
      k.frameRail(0.02, 0.07, clip: k.only(k.rr(1), y0: 0.88));
      k.pairX(() => k.hubAt(k.pt(0, 1), h: 0.32));
    }),
    ProfileFrame('hex-shield', 'Hex Shield', 'Prismatic\'s hex net all the way round, a ring of light washing out through it, chrome at both edges.', (k) {
      k.hexWave(k.edge2(0.03, 0.18), k: 0.07);
      k.frameRail(0.0, 0.03);
      k.frameRail(0.18, 0.21);
    }),
    ProfileFrame('galaxy-window', 'Galaxy Window', 'The galaxy itself behind the card, larger than it and soft at its edge, stars in it.', (k) {
      if (k.behind) {
        final box = k.card.inflate(k.r * 0.35);
        k.c.saveLayer(box.inflate(k.r * 0.2), Paint());
        k.c.drawPath(k.rr(0.35), k.galaxy(box));
        k.c.drawPath(
          k.rr(0.35),
          Paint()
            ..blendMode = BlendMode.dstOut
            ..color = const Color(0xFF000000)
            ..maskFilter = MaskFilter.blur(BlurStyle.inner, k.r * 0.18),
        );
        k.c.restore();
      }
      k.starsAbout(16, inner: 0.05, outer: 0.32, back: true);
      k.silverLine(k.rr(0.02), 0.016);
    }, moonfae: true),
    ProfileFrame('regalia', 'Full Regalia', 'Everything at once: the galaxy band, its rails, wings over the top round the hub, a plate at the foot, stars about.', (k) {
      k.wingsAt(holo, k.pt(0.5, 0), deg: 180, h: 0.5, tilt: 16);
      k.galaxyBand(0.05, 0.13);
      k.frameRail(0.02, 0.05);
      k.frameRail(0.13, 0.16);
      k.hubAt(k.pt(0.5, 0) + Offset(0, -k.r * 0.09), h: 0.4);
      k.plateIn(
        Rect.fromCenter(center: k.pt(0.5, 1) + Offset(0, k.r * 0.09), width: k.card.width * 0.44, height: k.r * 0.24),
        body: PlateBody.crescent,
      );
      k.starsAbout(14, inner: 0.22, outer: 0.7);
    }),
  ];
}

/// Spine mixed with Starfield (Matt, 2026-12-03: "mix spine with starfield"): the galaxy down the card's edge with the
/// wings rising from its top, and the galaxy band and the fifth level's stars round the card.
List<ProfileFrame> _spineStars() {
  const holo = PlateSig.holo, fairy = PlateSig.fairy;
  void spine(CardKit k, {double w = 0.14, PlateSig g = fairy, double h = 0.5}) {
    k.wingsAt(g, k.pt(0, 0.02), deg: 210, h: h, tilt: 10, mirror: false);
    k.galaxyBand(0.02, w, clip: k.only(k.rr(1), x1: 0.0));
    k.clipTo(() => k.silverLine(k.rr(w), 0.02), x1: 0.0);
    k.coreAt(k.pt(0, 0.02) + Offset(-k.r * w * 0.6, 0), h: 0.32);
  }

  return [
    ProfileFrame(
      'spine-starfield',
      'Spine · Starfield',
      'Spine as it was, the galaxy down the left edge and Moonfae\'s wings rising from its top, with Starfield\'s stars twinkling all round the card.',
      (k) {
        spine(k);
        k.starsAbout(20, inner: 0.18, outer: 0.75);
      },
      moonfae: true,
    ),
    ProfileFrame('spine-starfield-band', 'Spine · Starfield Band', 'Starfield\'s galaxy band round the whole card, thickening into Spine down its left edge, the wings at its top and stars about.', (
      k,
    ) {
      k.galaxyBand(0.02, 0.1);
      spine(k, w: 0.2);
      k.starsAbout(18, inner: 0.24, outer: 0.75);
    }, moonfae: true),
    ProfileFrame('spine-star-trail', 'Spine · Star Trail', 'Spine with the stars gathered along it, thick by the wings and thinning toward the foot, as if shed from them.', (k) {
      spine(k);
      k.starsAbout(14, area: k.only(k.edge2(0.18, 0.8), x1: 0.25, y1: 0.55), salt: 7);
      k.starsAbout(5, area: k.only(k.edge2(0.18, 0.6), x1: 0.15, y0: 0.55), size: 0.055, salt: 9);
      k.specksAbout(14, area: k.only(k.edge2(0.1, 0.7), x1: 0.3, y1: 0.6));
    }, moonfae: true),
    ProfileFrame('spine-starfield-prism', 'Spine · Starfield Prismatic', 'Spine with Prismatic\'s light wings and chrome hub, the galaxy band round the card and its stars.', (k) {
      k.galaxyBand(0.02, 0.08);
      spine(k, w: 0.18, g: holo);
      k.starsAbout(18, inner: 0.22, outer: 0.75);
    }),
    ProfileFrame('twin-spine-starfield', 'Twin Spine · Starfield', 'The galaxy down both edges, wings rising from each top corner, stars over the head and round the sides.', (k) {
      k.pairX(() => spine(k, h: 0.45));
      k.galaxyBand(0.02, 0.07, clip: k.only(k.rr(1), y1: 0.0));
      k.starsAbout(20, inner: 0.2, outer: 0.75, salt: 11);
    }, moonfae: true),
    ProfileFrame('spine-starfield-crown', 'Spine · Starfield Crown', 'Spine running down the left edge and along the top, the wings at the corner where they meet, a crown of stars over the card.', (
      k,
    ) {
      spine(k, w: 0.16);
      k.galaxyBand(0.02, 0.16, clip: k.only(k.rr(1), y1: 0.0));
      k.clipTo(() => k.silverLine(k.rr(0.16), 0.02), y1: 0.0);
      k.starsAbout(16, area: k.only(k.edge2(0.22, 0.8), y1: 0.2), salt: 13);
      k.starsAbout(6, inner: 0.2, outer: 0.6, salt: 15, size: 0.05);
    }, moonfae: true),
  ];
}

// The Star Spine profile frame (Matt, 2026-12-03: "Let's go with version 54 and add it to the profile frames", then
// "commit and release it for the same prices as the others"): Spine · Starfield Prismatic round the profile card, sold
// as a frame like the Galaxy plate and the Lotus, 5,000 Stardust and then 1,000, 2,000, 3,000 and 5,000 a level
// (lib/me/cosmetics.dart, the catalog's `star-spine`). It climbs as they do: the galaxy down the card's left edge,
// then the galaxy band round the whole card, then the core at the spine's top (Prismatic's hub or Moonfae's orb, the
// wings chosen from here), then the wings rising from it, then the stars. Worn as 'star-spine-<level>-<wings>'.

/// How many levels the Star Spine frame has.
const starSpineTop = 5;

final _starSpineShape = RegExp(r'^star-spine-([1-5])-(prismatic|moonfae)$');
final _starSpineMade = <String, ProfileFrame>{};

/// The Star Spine frame [worn] names; its top level with Prismatic's wings for plain 'star-spine' or anything else.
ProfileFrame starSpineOf(String worn) {
  final m = _starSpineShape.firstMatch(worn);
  return starSpine(m == null ? starSpineTop : int.parse(m.group(1)!), moonfae: m?.group(2) == 'moonfae');
}

/// The Star Spine frame at [level] with Moonfae's wings or Prismatic's, made once and kept.
ProfileFrame starSpine(int level, {required bool moonfae}) {
  final lv = level.clamp(1, starSpineTop);
  final id = 'star-spine-$lv-${moonfae ? 'moonfae' : 'prismatic'}';
  return _starSpineMade[id] ??= ProfileFrame(id, 'Star Spine · Level $lv', 'Spine · Starfield at level $lv of $starSpineTop.', (k) {
    const w = 0.18;
    if (lv >= 2) k.galaxyBand(0.02, 0.08);
    // The spine: straight down the card's left edge from the band's top, its ends cut on a slant, stopping a third of
    // the card short of its foot (Matt, 2026-12-03: "make the top and bottom of the spine angular instead of rounded
    // and make it stop short of the bottom by 33%"); it was the band round the card's corners, ending at its foot.
    // Where the core sits (from level 3, the wings chosen there), the spine starts at its middle, its top end hidden
    // behind the hexagon (Matt, 2026-12-03: "make the … spine end hidden behind the hexagon shape at the top of the
    // spine"); without the core it rises to the band's top, cut on a slant.
    final core = k.pt(0, 0.02) + Offset(-k.r * w * 0.6, 0);
    final spine = starSpineShape(k.card, k.r, w: w, topAt: lv >= 3 ? core.dy : null);
    k.panel(spine.body);
    k.silverLine(spine.edge, 0.02);
    // The wings over the spine and under the core (Matt: "the wings should be behind the hexagon not the spine"); still
    // behind the card itself.
    if (lv >= 4) k.outsideCard(() => k.wingsAt(moonfae ? PlateSig.fairy : PlateSig.holo, k.pt(0, 0.02), deg: 210, h: 0.5, tilt: 10, mirror: false, back: false));
    if (lv >= 3) k.coreAt(core, h: 0.32);
    if (lv >= 5) k.starsAbout(18, inner: 0.22, outer: 0.75);
  }, moonfae: moonfae);
}

/// The Star Spine's spine beside [card], in a frame's unit [r]: its galaxy [body] from the band's top (0.08 units over
/// the card) down to two thirds of the card's height, [w] units out from the card's edge, both outer corners cut off
/// at 45°; and its outer [edge], for the silver line. Given [topAt], it starts there instead, square across, for a core
/// drawn over it to hide that end.
({Path body, Path edge}) starSpineShape(Rect card, double r, {double w = 0.18, double? topAt}) {
  final inner = card.left - 0.02 * r, outer = card.left - w * r;
  final top = card.top - 0.08 * r, foot = card.top + card.height * 0.67;
  final cut = inner - outer;
  final body = Path();
  final edge = Path();
  if (topAt != null) {
    body
      ..moveTo(inner, topAt)
      ..lineTo(outer, topAt);
    edge.moveTo(outer, topAt);
  } else {
    body
      ..moveTo(inner, top)
      ..lineTo(outer, top + cut);
    edge
      ..moveTo(inner, top)
      ..lineTo(outer, top + cut);
  }
  body
    ..lineTo(outer, foot - cut)
    ..lineTo(inner, foot)
    ..close();
  edge
    ..lineTo(outer, foot - cut)
    ..lineTo(inner, foot);
  return (body: body, edge: edge);
}

/// The coded profile frame [id] names round a card filling this widget, drawn [behind] it or over it, out past its
/// edges: a CardFrame lays one of each, the card between them. It plays on the app's clock where motion is welcome.
class CodedCardFrame extends StatefulWidget {
  const CodedCardFrame({super.key, required this.id, required this.behind});
  final String id;
  final bool behind;

  @override
  State<CodedCardFrame> createState() => _CodedCardFrameState();
}

class _CodedCardFrameState extends State<CodedCardFrame> {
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
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _CardFramePainter(starSpineOf(widget.id), id: widget.id, behind: widget.behind, shader: _shader, moving: _moving, dpr: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1),
    ),
  );
}

/// [ProfileFramePainter] round a card the canvas's own size, on the app's clock.
class _CardFramePainter extends CustomPainter {
  _CardFramePainter(this.frame, {required this.id, required this.behind, required this.shader, required this.moving, this.dpr = 1})
    : super(repaint: moving ? IonClock.instance : (NameTag.debugTime != null ? NameTag.debugTicks : null));
  final ProfileFrame frame;
  final String id;
  final bool behind, moving;
  final ui.FragmentShader? shader;
  final double dpr;

  /// Drawn once a tick at this card's size (lib/ui/fx_cache.dart).
  @override
  void paint(Canvas canvas, Size size) => FxCache.paint(canvas, size,
      look: ('card', id, behind, shader != null),
      tick: NameTag.debugTime ?? (moving ? (IonClock.instance.seconds * IonClock.fps).round() : 'still'),
      dpr: dpr,
      bleed: EdgeInsets.all(math.min(size.width, 420) * 0.4),
      draw: _draw);

  void _draw(Canvas canvas, Size size) {
    final t = NameTag.debugTime ?? (moving ? IonClock.instance.seconds % plateLoop : null);
    final card = Offset.zero & size;
    final shim = AvatarFrame(frame.id, frame.name, frame.approach, (_) {}, moonfae: frame.moonfae);
    frame.draw(CardKit._(canvas, card, math.min(card.width, 420) * 0.32, t, behind, shader, shim, corner: math.min(card.width * 0.07, 22)));
  }

  @override
  bool shouldRepaint(_CardFramePainter old) => old.frame != frame || old.behind != behind || old.shader != shader || old.moving != moving || NameTag.debugTime != null;
}

// The Orbit set (Matt, 2026-12-03: "In each of the versions we also have an orbit, i'd like you to pull those out into
// a sheet and theorycraft a nameplate to match, i'd like to prepare them for listing at half the price of the current
// galaxy / wing frames"): nameplates to go with the Orbit avatar frames, each the Galaxy plate with no wings, a fine
// silver orbit circling it and its core riding the orbit, and both pieces as five levels, for the tool page
// tool/orbit_set. A plate here is drawn with [CardKit] round the plate's own rect in place of a card's.

/// Nameplates to match each Orbit avatar frame: the frame's id it goes with, and the plate.
final List<(String, ProfileFrame)> orbitPlates = _orbitPlates();

List<(String, ProfileFrame)> _orbitPlates() {
  void plate(CardKit k, {bool rails = true}) => k.plateIn(k.card, rails: rails);
  double rx(CardKit k, [double f = 1.12]) => k.card.width / 2 * f / k.r;
  double ry(CardKit k, [double f = 1.0]) => k.card.height * 0.95 * f / k.r;
  return [
    (
      'orbit',
      ProfileFrame('orbit-plate', 'Orbit Plate', 'The Galaxy plate with its rails, a silver orbit circling it and the hub riding round, the hub again at its end, a few stars over it.', (k) {
        k.orbit(rx(k), ry(k), turn: -6, h: 0.22);
        plate(k);
        k.hubAt(k.pt(1, 0.5), h: 0.3);
        k.starsAbout(5, area: k.only(k.edge2(0.1, 0.6), y1: 0.0), size: 0.06);
      }),
    ),
    (
      'orbit-crown',
      ProfileFrame('orbit-plate-crown', 'Orbit Plate · Crown', 'The hub set at the middle of the plate\'s top, the orbit tipped the other way, stars rising off it.', (k) {
        k.orbit(rx(k), ry(k), turn: 6, h: 0.2, phase: 180);
        plate(k);
        k.hubAt(k.pt(0.5, 0), h: 0.3);
        k.starsAbout(7, area: k.only(k.edge2(0.15, 0.7), x0: 0.25, x1: 0.75, y1: 0.0), size: 0.06, salt: 31);
      }),
    ),
    (
      'orbit-slim',
      ProfileFrame('orbit-plate-slim', 'Orbit Plate · Slim', 'A finer plate and a finer orbit with no glow, a small hub at each end.', (k) {
        k.orbit(rx(k), ry(k, 0.8), turn: -4, h: 0.16, nebulaLine: false);
        k.plateIn(Rect.fromCenter(center: k.o, width: k.card.width, height: k.card.height * 0.72));
        k.hubAt(k.pt(0, 0.5), h: 0.22);
        k.hubAt(k.pt(1, 0.5), h: 0.22);
      }),
    ),
    (
      'orbit-deep',
      ProfileFrame('orbit-plate-deep', 'Orbit Plate · Deep', 'A deep plate with the nebula glowing under it, a wide orbit and a large hub.', (k) {
        k.aura(0.12, strength: 0.4);
        k.orbit(rx(k, 1.2), ry(k, 1.15), turn: -8, h: 0.26);
        plate(k);
        k.hubAt(k.pt(1, 0.5), h: 0.36);
        k.starsAbout(5, inner: 0.1, outer: 0.4, size: 0.05, salt: 32);
      }),
    ),
    (
      'orbit-quarters',
      ProfileFrame('orbit-plate-quarters', 'Orbit Plate · Quarters', 'The orbit set with gems at its quarters, the hub at the plate\'s end.', (k) {
        k.orbit(rx(k), ry(k), turn: -6, h: 0.2, orbs: 0);
        plate(k);
        if (!k.behind) {
          final rad = -6 * math.pi / 180;
          for (final th in [0.0, 0.5, 1.0, 1.5]) {
            final x = rx(k) * k.r * math.cos(th * math.pi), y = ry(k) * k.r * math.sin(th * math.pi);
            k.gem(k.o + Offset(x * math.cos(rad) - y * math.sin(rad), x * math.sin(rad) + y * math.cos(rad)), 0.045);
          }
        }
        k.hubAt(k.pt(1, 0.5), h: 0.28);
      }),
    ),
    (
      'orbit-turning',
      ProfileFrame('orbit-plate-turning', 'Orbit Plate · Turning', 'The orbit itself rocking slowly round the plate as two hubs ride it.', (k) {
        k.orbit(rx(k), ry(k), turn: -10 + 14 * k.wave(1), h: 0.2, orbs: 2, speed: 1);
        plate(k);
      }),
    ),
    (
      'orbit-five',
      ProfileFrame('orbit-plate-five', 'Orbit Plate · Level Five', 'The plate at its fifth level: the glow round it, the orbit and its hub, stars right round.', (k) {
        k.aura(0.1, strength: 0.35);
        k.orbit(rx(k), ry(k), turn: -6, h: 0.22);
        plate(k);
        k.hubAt(k.pt(1, 0.5), h: 0.3);
        k.starsAbout(12, inner: 0.15, outer: 0.65, size: 0.06, salt: 33);
      }),
    ),
    (
      'double-ring',
      ProfileFrame('orbit-plate-twin', 'Twin Orbit Plate', 'Two orbits crossing round the plate, a hub on each, stars caught between.', (k) {
        k.orbit(rx(k), ry(k), turn: -12, h: 0.18, phase: 0);
        k.orbit(rx(k), ry(k), turn: 12, h: 0.18, phase: 180, nebulaLine: false);
        plate(k);
        k.starsAbout(8, inner: 0.05, outer: 0.5, size: 0.05, salt: 4);
      }),
    ),
  ];
}

/// The Orbit frame and the Orbit plate as they would be sold, each at its five levels: the galaxy (a ring or the plate),
/// its silver rails, the core (Prismatic's hub or Moonfae's orb, chosen from here), the orbit with the core riding it,
/// and the stars. Ids are 'lv-<line>-<level>'.
List<AvatarFrame> orbitFrameLadder() => [
  for (final moonfae in [false, true])
    for (var lv = 1; lv <= 5; lv++)
      AvatarFrame(
        'lv-orbit-frame-${moonfae ? 'moonfae' : 'prismatic'}-$lv',
        'Orbit${moonfae ? ' · Moonfae' : ''} · Level $lv',
        'The Orbit frame at level $lv of 5.',
        (k) => _orbitFrameAt(k, lv),
        moonfae: moonfae,
      ),
];

List<ProfileFrame> orbitPlateLadder() => [
  for (final moonfae in [false, true])
    for (var lv = 1; lv <= 5; lv++)
      ProfileFrame(
        'lv-orbit-plate-${moonfae ? 'moonfae' : 'prismatic'}-$lv',
        'Orbit Plate${moonfae ? ' · Moonfae' : ''} · Level $lv',
        'The Orbit plate at level $lv of 5.',
        (k) => _orbitPlateAt(k, lv),
        moonfae: moonfae,
      ),
];

void _orbitFrameAt(AvatarFrameKit k, int lv) {
  k.band(AvShape.circle, 0.98, 1.16);
  k.nebula(1.13, 0.05, 200, 140);
  if (lv >= 2) k.rails(1.1, 1.22, sweep: 96);
  if (lv >= 3) k.core(deg: 90, dist: 1.1, h: 0.3);
  if (lv >= 4) k.orbit(1.42, 0.42, turn: -16, h: 0.18, nebulaLine: true);
  if (lv >= 5) k.stars(9, 1.2, 1.41, from: 190, sweep: 160, salt: 2);
}

void _orbitPlateAt(CardKit k, int lv) {
  // The orbit tipped as on the sheet's plate (250 by 54), less on a longer one, so its ends rise and fall as far.
  final tip = -6 * (k.card.height / k.card.width * 250 / 54).clamp(0.25, 1.6);
  if (lv >= 4) k.orbit(k.card.width / 2 * 1.12 / k.r, k.card.height * 0.95 / k.r, turn: tip, h: 0.22);
  k.plateIn(k.card, rails: lv >= 2);
  if (lv >= 3) k.coreAt(k.pt(1, 0.5), h: 0.3);
  if (lv >= 5) k.starsAbout(10, inner: 0.15, outer: 0.65, size: 0.06, salt: 3);
}

// The Orbit set in the shop (Matt, 2026-12-03: "list the orbit set in the next update"): the Orbit frame round the
// picture (a decoration, drawn by LotusDecoration as the Lotus is) and the Orbit plate behind the name (a nameplate,
// [OrbitTag]), each 2,500 Stardust and then 500, 1,000, 1,500 and 2,500 a level, half the Galaxy plate's; the core's
// wings chosen from level 3. Both are worn as 'orbit-<level>-<wings>', each in its own slot.

/// How many levels the Orbit frame and the Orbit plate have.
const orbitTop = 5;

final _orbitShape = RegExp(r'^orbit-([1-5])-(prismatic|moonfae)$');
final _orbitFramesMade = <String, AvatarFrame>{};
final _orbitPlatesMade = <String, ProfileFrame>{};

({int level, bool moonfae}) _orbitWorn(String worn) {
  final m = _orbitShape.firstMatch(worn);
  return (level: m == null ? orbitTop : int.parse(m.group(1)!), moonfae: m?.group(2) == 'moonfae');
}

/// Whether [id] is the Orbit plate as worn ('orbit-<level>-<wings>').
bool isOrbitPlate(String id) => _orbitShape.hasMatch(id);

/// Whether [id] is the Orbit frame, as worn or as it is shown before it is bought ('orbit').
bool isOrbitFrame(String id) => id == 'orbit' || _orbitShape.hasMatch(id);

/// The Orbit frame [worn] names; its top level with Prismatic's core where [worn] says no level.
AvatarFrame orbitFrameOf(String worn) {
  final w = _orbitWorn(worn);
  final id = 'orbit-${w.level}-${w.moonfae ? 'moonfae' : 'prismatic'}';
  return _orbitFramesMade[id] ??= AvatarFrame(id, 'Orbit · Level ${w.level}', 'The Orbit frame at level ${w.level} of $orbitTop.', (k) => _orbitFrameAt(k, w.level), moonfae: w.moonfae);
}

/// The Orbit plate [worn] names; its top level with Prismatic's core where [worn] says no level.
ProfileFrame orbitPlateOf(String worn) {
  final w = _orbitWorn(worn);
  final id = 'orbit-${w.level}-${w.moonfae ? 'moonfae' : 'prismatic'}';
  return _orbitPlatesMade[id] ??= ProfileFrame(id, 'Orbit · Level ${w.level}', 'The Orbit plate at level ${w.level} of $orbitTop.', (k) => _orbitPlateAt(k, w.level), moonfae: w.moonfae);
}

/// The Orbit plate's stand-in among [nameplateStyles]: what says a plate is worn (nameplateStyle) for whoever asks;
/// [NameTag] draws it as an [OrbitTag].
NameplateStyle _orbitStyle(String id) =>
    NameplateStyle.inline(id: id, look: PlateLook.metal, body: PlateBody.blade, frame: _silver, ink: const Color(0xFFFFFFFF), inkEdge: const Color(0xB3120A1E), caps: true, italic: true, heavy: true);

/// Where the Orbit plate's parts are for a name of size [f]: the plate's height, the room at each end the orbit reaches
/// into, and how far the name stands in from each end.
({double h, double side, double start, double end}) orbitTagGeometry(String id, double f) {
  final h = f * 1.5, side = h * 0.18;
  return (h: h, side: side, start: side + h * 0.75, end: side + h * (_orbitWorn(id).level >= 3 ? 0.95 : 0.75));
}

/// [name] on the Orbit plate [id] (orbitPlateOf), in [style]: the galaxy plate as long as the name, the orbit round
/// it, on the app's clock where motion is welcome.
class OrbitTag extends StatefulWidget {
  const OrbitTag(this.name, this.id, this.style, {super.key});
  final String name, id;
  final TextStyle style;

  @override
  State<OrbitTag> createState() => _OrbitTagState();
}

class _OrbitTagState extends State<OrbitTag> {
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
    final style = widget.style;
    final f = style.fontSize ?? 14;
    final g = orbitTagGeometry(widget.id, f);
    final frame = orbitPlateOf(widget.id);
    final ts = style.copyWith(color: const Color(0xFFFFFFFF), fontStyle: FontStyle.italic, fontWeight: FontWeight.w800);
    final edge = ts.copyWith(
      color: null,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = f * 0.15
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xB3120A1E),
    );
    final words = widget.name.toUpperCase();
    return Semantics(
      label: widget.name,
      excludeSemantics: true,
      child: RepaintBoundary(
        // Both of the plate's passes under the name: the plate itself is in the front one.
        child: CustomPaint(
          painter: _OrbitTagPainter(frame, g, id: widget.id, behind: true, shader: _shader, moving: _moving, dpr: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1),
          child: CustomPaint(
            painter: _OrbitTagPainter(frame, g, id: widget.id, behind: false, shader: _shader, moving: _moving, dpr: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1),
            // Left and right, not start and end: the plate's core is at its right in every script.
            child: Padding(
              padding: EdgeInsets.only(left: g.start, right: g.end),
              child: Stack(
                children: [
                  Text(words, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: edge),
                  Text(words, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: ts),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Orbit plate [frame] across the name's box, behind the name or over it: the plate as wide as the box less its
/// ends' room and a little taller than it, the orbit, the core and the stars reaching past it.
class _OrbitTagPainter extends CustomPainter {
  _OrbitTagPainter(this.frame, this.g, {required this.id, required this.behind, required this.shader, required this.moving, this.dpr = 1})
    : super(repaint: moving ? IonClock.instance : (NameTag.debugTime != null ? NameTag.debugTicks : null));
  final ProfileFrame frame;
  final ({double h, double side, double start, double end}) g;
  final String id;
  final bool behind, moving;
  final ui.FragmentShader? shader;
  final double dpr;

  /// Drawn once a tick for every copy at this size (lib/ui/fx_cache.dart); the orbit and stars reach past the box.
  @override
  void paint(Canvas canvas, Size size) => FxCache.paint(canvas, size,
      look: ('orbit-plate', id, g, behind, shader != null),
      tick: NameTag.debugTime ?? (moving ? (IonClock.instance.seconds * IonClock.fps).round() : 'still'),
      dpr: dpr,
      bleed: EdgeInsets.symmetric(horizontal: g.h * 1.5, vertical: g.h * 1.5),
      draw: _draw);

  void _draw(Canvas canvas, Size size) {
    final t = NameTag.debugTime ?? (moving ? IonClock.instance.seconds % plateLoop : null);
    final cy = size.height / 2;
    final plate = Rect.fromLTRB(g.side, cy - g.h / 2, size.width - g.side, cy + g.h / 2);
    final shim = AvatarFrame(frame.id, frame.name, frame.approach, (_) {}, moonfae: frame.moonfae);
    // The parts sized to the plate's height, as on the sheet (a plate 54 high, its card's r 80).
    frame.draw(CardKit._(canvas, plate, g.h * 1.48, t, behind, shader, shim, corner: g.h * 0.2));
  }

  @override
  bool shouldRepaint(_OrbitTagPainter old) => old.frame != frame || old.g != g || old.behind != behind || old.shader != shader || old.moving != moving || NameTag.debugTime != null;
}
