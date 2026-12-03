part of 'name_tags.dart';

/// A game's loot: a gem dropped in its beam of light, a twenty-sided die, a potion, a coin and a trophy.
extension _Game on _Sig {
  /// A cut gem where loot dropped: a pillar of light rising from it, its facets lit, glinting.
  void _loot() {
    final o = Offset(h * 0.7, cy + h * 0.06);
    final pillar = Rect.fromLTRB(o.dx - h * 0.2, cy - h * 0.95, o.dx + h * 0.2, o.dy);
    c.drawRect(pillar.inflate(h * 0.06), glow(a2.withValues(alpha: 0.3), h * 0.1));
    c.drawRect(pillar, _lin(pillar, [a2.withValues(alpha: 0), a2.withValues(alpha: 0.6)]));
    c.drawRect(Rect.fromLTRB(o.dx - h * 0.05, pillar.top, o.dx + h * 0.05, o.dy), _lin(pillar, [_Sig._white.withValues(alpha: 0), _Sig._white.withValues(alpha: 0.7)]));
    for (var i = 0; i < 10; i++) {
      final t = -math.pi / 2 + (i - 4.5) * 0.32;
      c.drawLine(_at(o, t, h * 0.3), _at(o, t, h * (i.isEven ? 0.62 : 0.5)), _ln(a2.withValues(alpha: 0.35), h * 0.014));
    }
    c.drawOval(Rect.fromCenter(center: Offset(o.dx, cy + h * 0.5), width: h * 0.9, height: h * 0.16), glow(a.withValues(alpha: 0.75), h * 0.06));
    // The gem.
    final gy = o.dy - h * 0.12, ty = o.dy - h * 0.34, cul = Offset(o.dx, o.dy + h * 0.44);
    final girdle = [for (final x in [-0.44, -0.22, 0.0, 0.22, 0.44]) Offset(o.dx + x * h, gy)];
    final table = [for (final x in [-0.2, 0.0, 0.2]) Offset(o.dx + x * h, ty)];
    c.drawPath(_poly([girdle.first, table.first, table.last, girdle.last, cul]), glow(a.withValues(alpha: 0.85), h * 0.1));
    final facets = <(Path, double)>[
      (_poly([girdle[0], table[0], girdle[1]]), 0.45),
      (_poly([girdle[1], table[0], table[1], girdle[2]]), 0.6),
      (_poly([girdle[2], table[1], table[2], girdle[3]]), 0.3),
      (_poly([girdle[3], table[2], girdle[4]]), 0.05),
      (_poly([girdle[0], girdle[1], cul]), -0.05),
      (_poly([girdle[1], girdle[2], cul]), 0.15),
      (_poly([girdle[2], girdle[3], cul]), -0.25),
      (_poly([girdle[3], girdle[4], cul]), -0.5),
    ];
    for (final (f, light) in facets) {
      c.drawPath(f, _lin(f.getBounds(), light >= 0 ? [_lt(a, light + 0.15), _lt(a, light * 0.5)] : [_dk(a, -light * 0.5), _dk(a, -light)]));
      c.drawPath(f, _ln(_lt(a2, 0.5).withValues(alpha: 0.7), h * 0.012));
    }
    final whole = _poly([girdle.first, table.first, table.last, girdle.last, cul]);
    c.drawPath(whole, _ln(_sigEdge, h * 0.03));
    c.drawLine(girdle.first, girdle.last, _ln(_lt(a2, 0.6), h * 0.016));
    _glint(table.first.translate(h * 0.04, h * 0.04), h * 0.12, _Sig._white);
    _glint(Offset(o.dx + h * 0.42, o.dy - h * 0.42), h * 0.08);
    _glint(Offset(o.dx - h * 0.46, o.dy + h * 0.18), h * 0.06);
  }

  /// A twenty-sided die, its faces shaded as light falls on them, 20 on the face toward you.
  void _d20() {
    final o = _o, r = h * 0.54;
    Offset v(int i) => _at(o, -math.pi / 2 + i * math.pi / 3, r);
    final ta = o.translate(0, -r * 0.5), tb = o.translate(-r * 0.6, r * 0.36), tc = o.translate(r * 0.6, r * 0.36);
    c.drawPath(_ngon(o, 6, r), glow(a.withValues(alpha: 0.6), h * 0.14));
    shadow(_ngon(o, 6, r));
    final faces = <(List<Offset>, double)>[
      ([ta, tb, tc], 0.15),
      ([v(0), v(5), ta], 0.55),
      ([v(0), ta, v(1)], 0.35),
      ([v(5), ta, tb], 0.4),
      ([v(1), tc, ta], 0.05),
      ([v(5), tb, v(4)], 0.2),
      ([v(1), v(2), tc], -0.3),
      ([v(4), tb, v(3)], -0.2),
      ([v(2), v(3), tc], -0.55),
      ([tb, v(3), tc], -0.35),
    ];
    for (final (pts, light) in faces) {
      final f = _poly(pts);
      c.drawPath(f, _lin(f.getBounds(), light >= 0 ? [_lt(a, light), _lt(a, light * 0.4)] : [_dk(a, -light * 0.6), _dk(a, -light)], begin: Alignment.topLeft, end: Alignment.bottomRight));
      c.drawPath(f, _ln(_lt(a2, 0.45).withValues(alpha: 0.85), h * 0.016));
    }
    c.drawPath(_ngon(o, 6, r), _ln(_sigEdge, h * 0.035));
    catchLight(_ngon(o, 6, r), Rect.fromCircle(center: o, radius: r), share: 0.3);
    // 20, drawn.
    final k = r * 0.17, at = o.translate(0, r * 0.1);
    final digits = Path()
      ..moveTo(at.dx - k * 1.75, at.dy - k * 0.45)
      ..cubicTo(at.dx - k * 1.7, at.dy - k * 1.05, at.dx - k * 0.35, at.dy - k * 1.1, at.dx - k * 0.35, at.dy - k * 0.4)
      ..cubicTo(at.dx - k * 0.35, at.dy, at.dx - k * 1.1, at.dy + k * 0.4, at.dx - k * 1.75, at.dy + k * 0.95)
      ..lineTo(at.dx - k * 0.25, at.dy + k * 0.95)
      ..addOval(Rect.fromCenter(center: at.translate(k * 0.95, 0), width: k * 1.25, height: k * 1.9));
    c.drawPath(digits.shift(Offset(0, h * 0.015)), _ln(_dk(a, 0.75), k * 0.62));
    c.drawPath(digits, _ln(_sigEdge, k * 0.62));
    c.drawPath(digits, _ln(_Sig._white, k * 0.36));
    for (final (pts, _) in faces.sublist(1, 5)) {
      final ctr = Offset((pts[0].dx + pts[1].dx + pts[2].dx) / 3, (pts[0].dy + pts[1].dy + pts[2].dy) / 3);
      c.drawCircle(ctr, h * 0.016, _fl(_Sig._white.withValues(alpha: 0.6)));
    }
    _glint(v(5).translate(h * 0.08, h * 0.02), h * 0.1, _Sig._white);
  }

  /// A potion: a round flask of something glowing, bubbles rising in it, a cork, a tag on a string.
  void _potion() {
    final o = Offset(h * 0.72, cy + h * 0.16), r = h * 0.36;
    final neck = Rect.fromLTRB(o.dx - h * 0.09, cy - h * 0.4, o.dx + h * 0.09, o.dy - r * 0.7);
    final flask = Path.combine(PathOperation.union, _circ(o, r), Path()..addRect(neck));
    c.drawCircle(o, r * 1.3, glow(a.withValues(alpha: 0.55), h * 0.18));
    // The tag on its string.
    final knot = Offset(o.dx - h * 0.09, cy - h * 0.3);
    final tagAt = Offset(o.dx - h * 0.42, cy - h * 0.16);
    c.drawPath(Path()
      ..moveTo(knot.dx, knot.dy)
      ..quadraticBezierTo(o.dx - h * 0.25, cy - h * 0.34, tagAt.dx + h * 0.06, tagAt.dy - h * 0.06), _ln(const Color(0xFFB89A6A), h * 0.014));
    _local(tagAt, -0.4, () {
      final tag = _poly([Offset(h * 0.07, -h * 0.07), Offset(h * 0.07, h * 0.09), Offset(-h * 0.11, h * 0.09), Offset(-h * 0.15, h * 0.01), Offset(-h * 0.11, -h * 0.07)]);
      _solid(tag, _lin(tag.getBounds(), [const Color(0xFFFFF6E0), const Color(0xFFE6D2A8)]), stroke: h * 0.018);
      c.drawCircle(Offset(h * 0.035, -h * 0.035), h * 0.014, _fl(const Color(0xFF8A6A3A)));
      mark(Offset(-h * 0.04, h * 0.01), h * 0.1, Paint()..color = _dk(a, 0.3));
    });
    // The glass, what is in it, bubbles.
    c.drawPath(flask, _fl(s.face.last.withValues(alpha: 0.35)));
    c.save();
    c.clipPath(flask);
    final surf = o.dy - r * 0.12;
    final liquid = Rect.fromLTRB(o.dx - r, surf, o.dx + r, o.dy + r);
    c.drawRect(liquid, _rad(Rect.fromCircle(center: o, radius: r), [_lt(a2, 0.3), a2, a, _dk(a, 0.5)], center: const Alignment(-0.25, 0.1), stops: const [0, 0.3, 0.7, 1]));
    c.drawOval(Rect.fromCenter(center: Offset(o.dx, surf), width: r * 1.95, height: h * 0.08), _fl(_lt(a2, 0.45).withValues(alpha: 0.85)));
    final rnd = math.Random(s.id.hashCode ^ 103);
    for (var i = 0; i < 8; i++) {
      final at = Offset(o.dx + (rnd.nextDouble() - 0.5) * r * 1.3, surf + h * 0.05 + rnd.nextDouble() * r * 0.9);
      c.drawCircle(at, h * (0.015 + rnd.nextDouble() * 0.03), _ln(_lt(a2, 0.7).withValues(alpha: 0.8), h * 0.01));
    }
    for (final (dx, dy, k) in [(0.02, -0.12, 0.025), (-0.03, -0.24, 0.018), (0.01, -0.36, 0.014)]) {
      c.drawCircle(Offset(o.dx + dx * h, surf + dy * h), h * k, _ln(_lt(a2, 0.6).withValues(alpha: 0.7), h * 0.01));
    }
    c.drawArc(Rect.fromCircle(center: o, radius: r * 0.8), math.pi * 1.05, math.pi * 0.35, false, _ln(const Color(0xB3FFFFFF), h * 0.035));
    c.drawCircle(o.translate(-r * 0.35, -r * 0.62), h * 0.02, _fl(const Color(0xCCFFFFFF)));
    c.drawLine(Offset(neck.left + h * 0.04, neck.top + h * 0.06), Offset(neck.left + h * 0.04, neck.bottom), _ln(const Color(0x80FFFFFF), h * 0.02));
    c.restore();
    c.drawPath(flask, _ln(_sigEdge, h * 0.04));
    c.drawPath(flask, _ln(_lt(a2, 0.6).withValues(alpha: 0.85), h * 0.016));
    // The lip and the cork.
    final cork = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(o.dx - h * 0.075, cy - h * 0.58, o.dx + h * 0.075, cy - h * 0.4), Radius.circular(h * 0.025)));
    _solid(cork, _lin(cork.getBounds(), [const Color(0xFFD8AE76), const Color(0xFFA8783E), const Color(0xFF7A5228)]));
    for (final (x, y) in [(-0.03, -0.53), (0.025, -0.48), (-0.015, -0.44)]) {
      c.drawCircle(Offset(o.dx + x * h, cy + y * h), h * 0.01, _fl(const Color(0x806A4220)));
    }
    final lip = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(o.dx - h * 0.125, cy - h * 0.43, o.dx + h * 0.125, cy - h * 0.36), Radius.circular(h * 0.03)));
    _metal(lip, shade: false);
    _glint(Offset(o.dx + r * 0.85, o.dy - r * 0.85), h * 0.08);
  }

  /// A coin: its edge milled, a ring of beads round its face, the plate's mark struck in it, light sweeping it; a second
  /// coin behind.
  void _coin() {
    final o = Offset(h * 0.76, cy), r = h * 0.48;
    void coin(Offset at, double rr, {bool front = true}) {
      final face = Rect.fromCircle(center: at, radius: rr);
      final edgeAt = at.translate(h * 0.045, h * 0.03);
      shadow(_circ(edgeAt, rr));
      part(_circ(edgeAt, rr), _fl(_dk(s.rim[1], 0.35)));
      c.save();
      c.clipPath(Path.combine(PathOperation.difference, _circ(edgeAt, rr), _circ(at, rr)));
      for (var i = 0; i < 60; i++) {
        final t = i * math.pi / 30;
        c.drawLine(_at(edgeAt, t, rr * 0.9), _at(edgeAt, t, rr * 1.05), _ln(const Color(0x66000000), h * 0.01));
      }
      c.restore();
      part(_circ(at, rr), _rad(face, [_lt(s.rim.first, 0.5), s.rim.first, s.rim[1], s.rim.last], center: const Alignment(-0.4, -0.45), radius: 1.1, stops: const [0, 0.3, 0.7, 1]));
      c.drawCircle(at, rr * 0.86, _ln(_dk(s.rim[1], 0.4).withValues(alpha: 0.8), h * 0.02));
      c.drawCircle(at.translate(h * 0.008, h * 0.01), rr * 0.86, _ln(_lt(s.rim.first, 0.4).withValues(alpha: 0.6), h * 0.01));
      if (!front) return;
      for (var i = 0; i < 30; i++) {
        c.drawCircle(_at(at, i * math.pi / 15, rr * 0.77), h * 0.011, _fl(_lt(s.rim.first, 0.3)));
        c.drawCircle(_at(at, i * math.pi / 15, rr * 0.77).translate(h * 0.004, h * 0.005), h * 0.006, _fl(_dk(s.rim[1], 0.3)));
      }
      c.drawCircle(at, rr * 0.68, _rad(Rect.fromCircle(center: at, radius: rr * 0.68), [s.rim.first, s.rim[1]], center: const Alignment(-0.3, -0.4)));
      mark(at, rr * 0.82, chrome(face), glowIn: null);
      for (final q in [-1.0, 1.0]) {
        c.drawPath(_starP(at.translate(q * rr * 0.5, rr * 0.05), 5, h * 0.035, h * 0.015), _fl(_lt(s.rim.first, 0.4)));
      }
      c.save();
      c.clipPath(_circ(at, rr));
      c.drawPath(_poly([at.translate(-rr * 0.5, -rr * 1.2), at.translate(-rr * 0.2, -rr * 1.2), at.translate(rr * 0.6, rr * 1.2), at.translate(rr * 0.3, rr * 1.2)]), _fl(const Color(0x40FFFFFF)));
      c.restore();
      catchLight(_circ(at, rr), face, share: 0.35);
    }

    c.drawCircle(o, r * 1.2, glow(a.withValues(alpha: 0.45), h * 0.16));
    coin(o.translate(-h * 0.36, h * 0.12), r * 0.78, front: false);
    coin(o, r);
    _glint(o.translate(-r * 0.62, -r * 0.62), h * 0.1, _Sig._white);
    _glint(o.translate(r * 0.7, r * 0.5), h * 0.06);
  }

  /// A trophy: a cup with two handles, a star on it, on a stem and a lacquered plinth with a plaque.
  void _trophy() {
    final o = Offset(h * 0.7, cy);
    c.drawCircle(o.translate(0, -h * 0.2), h * 0.5, glow(a.withValues(alpha: 0.45), h * 0.16));
    // The plinth and its plaque.
    final step = _poly([Offset(o.dx - h * 0.2, cy + h * 0.24), Offset(o.dx + h * 0.2, cy + h * 0.24), Offset(o.dx + h * 0.28, cy + h * 0.36), Offset(o.dx - h * 0.28, cy + h * 0.36)]);
    _metal(step, shade: false);
    final base = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(o.dx - h * 0.36, cy + h * 0.35, o.dx + h * 0.36, cy + h * 0.6), Radius.circular(h * 0.03)));
    _solid(base, _lin(base.getBounds(), [Color.lerp(s.face.first, _Sig._white, 0.15)!, s.face.last]));
    final plaque = Rect.fromLTRB(o.dx - h * 0.2, cy + h * 0.41, o.dx + h * 0.2, cy + h * 0.54);
    part(Path()..addRect(plaque), chrome(plaque), stroke: h * 0.016);
    for (final y in [0.455, 0.495]) {
      c.drawLine(Offset(plaque.left + h * 0.05, cy + y * h), Offset(plaque.right - h * 0.05, cy + y * h), _ln(const Color(0x66000000), h * 0.012));
    }
    // The stem and its knot.
    _metal(Path()..addRect(Rect.fromLTRB(o.dx - h * 0.045, cy + h * 0.04, o.dx + h * 0.045, cy + h * 0.25)), shade: false);
    _metal(Path()..addOval(Rect.fromCenter(center: Offset(o.dx, cy + h * 0.14), width: h * 0.18, height: h * 0.09)), shade: false);
    // Handles.
    for (final q in [-1.0, 1.0]) {
      final handle = Path()
        ..moveTo(o.dx + q * h * 0.3, cy - h * 0.44)
        ..cubicTo(o.dx + q * h * 0.6, cy - h * 0.46, o.dx + q * h * 0.58, cy - h * 0.1, o.dx + q * h * 0.18, cy - h * 0.06);
      c.drawPath(handle, _ln(_sigEdge, h * 0.1));
      c.drawPath(handle, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.06
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_lt(s.rim.first, 0.4), s.rim[1], s.rim.last]).createShader(handle.getBounds().inflate(h * 0.05)));
    }
    // The cup.
    final cup = Path()
      ..moveTo(o.dx - h * 0.34, cy - h * 0.5)
      ..lineTo(o.dx + h * 0.34, cy - h * 0.5)
      ..cubicTo(o.dx + h * 0.34, cy - h * 0.12, o.dx + h * 0.14, cy + h * 0.02, o.dx + h * 0.07, cy + h * 0.05)
      ..lineTo(o.dx - h * 0.07, cy + h * 0.05)
      ..cubicTo(o.dx - h * 0.14, cy + h * 0.02, o.dx - h * 0.34, cy - h * 0.12, o.dx - h * 0.34, cy - h * 0.5)
      ..close();
    _metal(cup, diagonal: true);
    c.save();
    c.clipPath(cup);
    c.drawRect(Rect.fromLTRB(o.dx - h * 0.25, cy - h * 0.5, o.dx - h * 0.17, cy + h * 0.05), _fl(const Color(0x59FFFFFF)));
    c.drawLine(Offset(o.dx - h * 0.4, cy - h * 0.42), Offset(o.dx + h * 0.4, cy - h * 0.42), _ln(const Color(0x59000000), h * 0.014));
    c.restore();
    final rim = Rect.fromCenter(center: Offset(o.dx, cy - h * 0.5), width: h * 0.7, height: h * 0.1);
    c.drawOval(rim, chrome(rim));
    c.drawOval(rim.deflate(h * 0.025), _fl(_dk(s.rim.last, 0.4)));
    c.drawOval(rim, _ln(_sigEdge, h * 0.022));
    final star = _starP(Offset(o.dx, cy - h * 0.24), 5, h * 0.13, h * 0.055);
    c.drawPath(star, glow(a, h * 0.05));
    part(star, _lin(star.getBounds(), [_lt(a2, 0.5), a, _dk(a, 0.3)]), stroke: h * 0.02);
    _glint(Offset(o.dx - h * 0.44, cy - h * 0.6), h * 0.08, _Sig._white);
    _glint(Offset(o.dx + h * 0.48, cy - h * 0.62), h * 0.06);
  }
}
