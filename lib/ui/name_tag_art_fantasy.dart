part of 'name_tags.dart';

/// The fantasy artifacts: a sigil, a seer's orb, a dragon's eye, ram's horns, a skull, a rose, an hourglass, a lantern,
/// a grail, a phoenix quill, an oni mask, a lotus and a crescent moon.
extension _Fantasy on _Sig {
  /// An arcane sigil: two rings of light with runes between them, a hexagram, an eye at its heart.
  void _rune() {
    final o = _o, r = h * 0.56;
    c.drawCircle(o, r * 1.1, glow(a.withValues(alpha: 0.4), h * 0.22));
    c.drawCircle(o, r, _rad(Rect.fromCircle(center: o, radius: r), [Color.lerp(s.face.first, a, 0.25)!.withValues(alpha: 0.94), s.face.last.withValues(alpha: 0.97)]));
    _neon(_circ(o, r), a, h * 0.035);
    _neon(_circ(o, r * 0.79), a, h * 0.018);
    // Runes round the band between the rings.
    for (var i = 0; i < 12; i++) {
      final t = i * math.pi / 6 + 0.13;
      _local(_at(o, t, r * 0.895), t + math.pi / 2, () {
        final k = h * 0.042;
        final rune = Path()
          ..moveTo(0, -k)
          ..lineTo(0, k);
        switch (i % 4) {
          case 0:
            rune
              ..moveTo(0, -k * 0.2)
              ..lineTo(k * 0.75, -k);
          case 1:
            rune
              ..moveTo(-k * 0.65, -k)
              ..lineTo(0, -k * 0.25)
              ..lineTo(k * 0.65, -k);
          case 2:
            rune
              ..moveTo(0, -k * 0.5)
              ..lineTo(k * 0.65, 0)
              ..lineTo(0, k * 0.5);
          default:
            rune
              ..moveTo(-k * 0.65, k * 0.25)
              ..lineTo(k * 0.65, -k * 0.45);
        }
        c.drawPath(rune, glow(a2.withValues(alpha: 0.7), h * 0.02)
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.04);
        c.drawPath(rune, _ln(_lt(a2, 0.5), h * 0.018));
      });
    }
    // A hexagram inside, its points lit.
    for (final rot in [-math.pi / 2, math.pi / 2]) {
      _neon(_ngon(o, 3, r * 0.77, rot: rot), a2, h * 0.02);
    }
    _neon(_ngon(o, 6, r * 0.445, rot: 0), a, h * 0.012);
    for (var i = 0; i < 6; i++) {
      final p = _at(o, -math.pi / 2 + i * math.pi / 3, r * 0.77);
      c.drawCircle(p, h * 0.065, glow(a2.withValues(alpha: 0.9), h * 0.045));
      c.drawCircle(p, h * 0.028, _fl(_lt(a2, 0.75)));
    }
    // An eye at its heart.
    final eye = Path()
      ..moveTo(o.dx - r * 0.36, o.dy)
      ..quadraticBezierTo(o.dx, o.dy - r * 0.34, o.dx + r * 0.36, o.dy)
      ..quadraticBezierTo(o.dx, o.dy + r * 0.34, o.dx - r * 0.36, o.dy)
      ..close();
    c.drawPath(eye, _fl(s.face.last));
    _neon(eye, a, h * 0.018);
    c.drawCircle(o, r * 0.14, glow(a2, h * 0.07));
    c.drawCircle(o, r * 0.11, _rad(Rect.fromCircle(center: o, radius: r * 0.11), [_Sig._white, _lt(a2, 0.3), a2]));
    c.drawOval(Rect.fromCenter(center: o, width: r * 0.05, height: r * 0.16), _fl(s.face.last));
  }

  /// A seer's orb, mist turning in its glass, held up by gold talons on a stand.
  void _scry() {
    final o = Offset(h * 0.7, cy - h * 0.1), r = h * 0.39;
    final box = Rect.fromCircle(center: o, radius: r);
    c.drawCircle(o, r * 1.3, glow(a.withValues(alpha: 0.55), h * 0.2));
    // The stand: a stem down from the orb to a stepped foot.
    final stem = _poly([Offset(o.dx - h * 0.1, o.dy + r * 0.8), Offset(o.dx + h * 0.1, o.dy + r * 0.8), Offset(o.dx + h * 0.16, cy + h * 0.46), Offset(o.dx - h * 0.16, cy + h * 0.46)]);
    _metal(stem);
    final foot = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(o.dx - h * 0.36, cy + h * 0.45, o.dx + h * 0.36, cy + h * 0.6), Radius.circular(h * 0.05)));
    _metal(foot);
    c.drawLine(Offset(o.dx - h * 0.3, cy + h * 0.525), Offset(o.dx + h * 0.3, cy + h * 0.525), _ln(const Color(0x59000000), h * 0.02));
    // The orb.
    final sphere = _circ(o, r);
    part(sphere, _rad(box, [_lt(a2, 0.25), a, _dk(a, 0.55), _dk(a, 0.85)], center: const Alignment(0.1, 0.2), stops: const [0, 0.38, 0.82, 1]));
    c.save();
    c.clipPath(sphere);
    for (var i = 0; i < 4; i++) {
      final t0 = i * math.pi / 2 + 0.4;
      final swirl = Path();
      for (var j = 0; j <= 18; j++) {
        final p = _at(o, t0 + j * 0.17, r * (0.12 + j * 0.042));
        j == 0 ? swirl.moveTo(p.dx, p.dy) : swirl.lineTo(p.dx, p.dy);
      }
      c.drawPath(swirl, glow(a2.withValues(alpha: 0.5), h * 0.035)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.06);
      c.drawPath(swirl, _ln(_lt(a2, 0.5).withValues(alpha: 0.75), h * 0.014));
    }
    specks(box.deflate(r * 0.3), 6, 23);
    _local(o.translate(-r * 0.38, -r * 0.46), -0.6, () {
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: r * 0.62, height: r * 0.26), _fl(const Color(0x8CFFFFFF)));
    });
    c.drawCircle(o.translate(r * 0.42, -r * 0.2), r * 0.06, _fl(const Color(0xB3FFFFFF)));
    c.drawArc(box.deflate(h * 0.025), math.pi * 0.15, math.pi * 0.7, false, _ln(_lt(a2, 0.3), h * 0.03));
    c.restore();
    // Two talons gripping it from below.
    Path claw(double from, double to) => _tube([for (var i = 0; i <= 14; i++) _at(o, from + (to - from) * i / 14, r * (1.0 + 0.07 * math.sin(i / 14 * math.pi)))], h * 0.14, h * 0.012);
    for (final (from, to) in [(1.95, 3.55), (1.19, -0.41)]) {
      _metal(claw(from, to), diagonal: true);
    }
    // A collar where the talons meet the stem.
    final collar = Path()..addOval(Rect.fromCenter(center: Offset(o.dx, o.dy + r * 0.98), width: h * 0.36, height: h * 0.11));
    _metal(collar, lit: false);
  }

  /// A dragon's eye: scaled lids, horns at its brow, a burning iris round a slit.
  void _dragonEye() {
    final o = Offset(h * 0.72, cy + h * 0.05);
    final w = h * 0.58, t = h * 0.27;
    // Horns along the brow, swept back.
    for (final (dx, dy, len, ang) in [(0.3, -0.26, 0.62, -2.62), (0.02, -0.25, 0.58, -2.78), (-0.26, -0.15, 0.44, -2.95)]) {
      final p0 = o.translate(dx * h, dy * h);
      final pts = [for (var i = 0; i <= 12; i++) _at(p0, ang + 0.3 * i / 12, len * h * i / 12)];
      _metal(_tube(pts, h * 0.14, h * 0.01), diagonal: true);
    }
    // The lids, scaled.
    final lids = Path()
      ..moveTo(o.dx - w * 1.18, o.dy + h * 0.02)
      ..cubicTo(o.dx - w * 0.7, o.dy - t * 2.1, o.dx + w * 0.6, o.dy - t * 2.2, o.dx + w * 1.12, o.dy - h * 0.02)
      ..cubicTo(o.dx + w * 0.6, o.dy + t * 1.9, o.dx - w * 0.7, o.dy + t * 1.9, o.dx - w * 1.18, o.dy + h * 0.02)
      ..close();
    final lr = lids.getBounds();
    c.drawPath(lids, glow(a.withValues(alpha: 0.5), h * 0.14));
    _solid(lids, _lin(lr, [Color.lerp(s.rim[1], s.face.first, 0.4)!, s.face.first, s.face.last]));
    c.save();
    c.clipPath(lids);
    final k = h * 0.07;
    var row = 0;
    for (var y = lr.top; y < lr.bottom + k; y += k * 0.9, row++) {
      for (var x = lr.left + (row.isOdd ? k : 0); x < lr.right + k; x += k * 2) {
        final sc = Rect.fromCircle(center: Offset(x, y), radius: k);
        c.drawArc(sc, 0.15, math.pi - 0.3, false, _ln(const Color(0x8C000000), h * 0.022));
        c.drawArc(sc.translate(0, -h * 0.012), 0.5, math.pi - 1.0, false, _ln(_lt(s.rim.first, 0.2).withValues(alpha: 0.35), h * 0.012));
      }
    }
    c.restore();
    // The eye.
    final eye = Path()
      ..moveTo(o.dx - w, o.dy)
      ..quadraticBezierTo(o.dx - w * 0.1, o.dy - t * 2.1, o.dx + w, o.dy - h * 0.03)
      ..quadraticBezierTo(o.dx - w * 0.1, o.dy + t * 1.9, o.dx - w, o.dy)
      ..close();
    final er = eye.getBounds();
    part(eye, _rad(er, [_lt(a2, 0.4), a, _dk(a, 0.6)], radius: 0.75));
    c.save();
    c.clipPath(eye);
    final ic = o.translate(h * 0.02, -h * 0.01), ir = t * 1.05;
    final iris = Rect.fromCircle(center: ic, radius: ir);
    c.drawCircle(ic, ir, _rad(iris, [_lt(a2, 0.55), a2, a, _dk(a, 0.7)], stops: const [0, 0.3, 0.75, 1]));
    for (var i = 0; i < 28; i++) {
      final ang = i * math.pi * 2 / 28;
      c.drawLine(_at(ic, ang, ir * 0.3), _at(ic, ang + 0.05, ir * 0.95), _ln(i.isEven ? const Color(0x59000000) : _lt(a2, 0.6).withValues(alpha: 0.5), h * 0.012));
    }
    c.drawCircle(ic, ir, _ln(_dk(a, 0.75), h * 0.03));
    final slit = Path()
      ..moveTo(ic.dx, ic.dy - ir * 1.05)
      ..quadraticBezierTo(ic.dx + h * 0.075, ic.dy, ic.dx, ic.dy + ir * 1.05)
      ..quadraticBezierTo(ic.dx - h * 0.075, ic.dy, ic.dx, ic.dy - ir * 1.05)
      ..close();
    c.drawPath(slit, glow(_dk(a, 0.8), h * 0.03));
    c.drawPath(slit, _fl(const Color(0xFF050308)));
    // The lid's shadow over the top of the eye, and a glint.
    c.drawRect(Rect.fromLTRB(er.left, er.top, er.right, er.top + er.height * 0.35), _lin(Rect.fromLTRB(er.left, er.top, er.right, er.top + er.height * 0.35), [const Color(0x99000000), const Color(0x00000000)]));
    c.drawOval(Rect.fromCenter(center: ic.translate(-ir * 0.45, -ir * 0.45), width: h * 0.1, height: h * 0.06), _fl(const Color(0xE6FFFFFF)));
    c.restore();
    c.drawPath(eye, _ln(const Color(0xF0050308), h * 0.045));
    c.drawPath(eye.shift(Offset(0, h * 0.03)), _ln(_lt(a, 0.3).withValues(alpha: 0.35), h * 0.012));
  }

  /// Ram's horns curling up and down from a crest on the plate's end, ribbed, a jewel in the crest.
  void _horns() {
    for (final up in [true, false]) {
      final ctr = Offset(h * 0.57, cy - h * 0.23);
      final pts = <Offset>[];
      for (var i = 0; i <= 44; i++) {
        final f = i / 44;
        final t = 0.35 - f * math.pi * 2 * 0.95;
        final rr = h * (0.36 - 0.24 * f);
        final p = Offset(ctr.dx + rr * math.cos(t), ctr.dy + rr * math.sin(t));
        pts.add(up ? p : Offset(p.dx, 2 * cy - p.dy));
      }
      final w0 = h * 0.24, w1 = h * 0.025;
      final horn = _tube(pts, w0, w1);
      final curl = Offset(ctr.dx, up ? ctr.dy : 2 * cy - ctr.dy);
      shadow(horn);
      part(horn, _rad(Rect.fromCircle(center: curl, radius: h * 0.42), [s.rim.last, s.rim[1], s.rim.first, _lt(s.rim.first, 0.35)], stops: const [0, 0.35, 0.75, 1], radius: 0.5));
      c.save();
      c.clipPath(horn);
      // The inner side of the curl in shadow.
      final inner = Path();
      for (var i = 0; i < pts.length; i++) {
        final n = _normal(pts, i);
        final w = (w0 + (w1 - w0) * i / (pts.length - 1)) / 2;
        final p = pts[i] - n * w;
        i == 0 ? inner.moveTo(p.dx, p.dy) : inner.lineTo(p.dx, p.dy);
      }
      c.drawPath(inner, _ln(const Color(0x8C000000), h * 0.07));
      // Ribs across it, each a ridge: dark, then lit.
      for (var i = 1; i < pts.length - 2; i += 3) {
        final n = _normal(pts, i);
        final w = (w0 + (w1 - w0) * i / (pts.length - 1)) / 2;
        final d = (pts[i + 1] - pts[i]) / (pts[i + 1] - pts[i]).distance * h * 0.012;
        c.drawLine(pts[i] + n * w, pts[i] - n * w, _ln(const Color(0x8C000000), h * 0.02));
        c.drawLine(pts[i] + n * w + d, pts[i] - n * w + d, _ln(const Color(0x40FFFFFF), h * 0.01));
      }
      c.restore();
      final rim = Path();
      for (var i = 0; i < pts.length; i++) {
        final n = _normal(pts, i);
        final w = (w0 + (w1 - w0) * i / (pts.length - 1)) / 2 * 0.8;
        final p = pts[i] + n * w;
        i == 0 ? rim.moveTo(p.dx, p.dy) : rim.lineTo(p.dx, p.dy);
      }
      c.drawPath(rim, _ln(const Color(0x8CFFFFFF), h * 0.018));
      c.drawCircle(pts.last, h * 0.05, glow(a.withValues(alpha: 0.85), h * 0.04));
    }
    // The crest between them.
    final crest = _poly([Offset(h * 0.74, cy), Offset(h * 0.93, cy - h * 0.27), Offset(h * 1.2, cy - h * 0.19), Offset(h * 1.3, cy), Offset(h * 1.2, cy + h * 0.19), Offset(h * 0.93, cy + h * 0.27)]);
    _metal(crest, m: s.frame, diagonal: true);
    final inset = _poly([Offset(h * 0.84, cy), Offset(h * 0.97, cy - h * 0.17), Offset(h * 1.16, cy - h * 0.12), Offset(h * 1.21, cy), Offset(h * 1.16, cy + h * 0.12), Offset(h * 0.97, cy + h * 0.17)]);
    recess(inset, inset.getBounds());
    _jewel(Offset(h * 1.03, cy), h * 0.2, a);
  }

  /// A polished skull, its sockets burning, flame trailing from them.
  void _skull() {
    final o = Offset(h * 0.74, cy + h * 0.01);
    final eyes = [o.translate(-h * 0.17, h * 0.03), o.translate(h * 0.17, h * 0.03)];
    // Flame streaming back from the sockets.
    for (final (i, e) in eyes.indexed) {
      final pts = _curve(e, e.translate(-h * 0.25, -h * 0.05), e.translate(-h * 0.35, -h * (0.3 + i * 0.05)), e.translate(-h * (0.62 + i * 0.12), -h * (0.36 + i * 0.12)), 18);
      final f = _tube(pts, h * 0.16, h * 0.01);
      c.drawPath(f, glow(a.withValues(alpha: 0.85), h * 0.06));
      c.drawPath(f, _lin(f.getBounds(), [_lt(a2, 0.4), a2, a.withValues(alpha: 0.2)], begin: Alignment.centerRight, end: Alignment.centerLeft));
      c.drawPath(_tube(pts.sublist(0, 12), h * 0.06, h * 0.01), _fl(_lt(a2, 0.7).withValues(alpha: 0.8)));
    }
    final cran = Path()..addOval(Rect.fromCenter(center: o.translate(0, -h * 0.11), width: h * 0.84, height: h * 0.78));
    final jaw = Path()..addRRect(RRect.fromRectAndCorners(Rect.fromLTRB(o.dx - h * 0.25, o.dy + h * 0.06, o.dx + h * 0.25, o.dy + h * 0.5), bottomLeft: Radius.circular(h * 0.12), bottomRight: Radius.circular(h * 0.12), topLeft: Radius.circular(h * 0.04), topRight: Radius.circular(h * 0.04)));
    var head = Path.combine(PathOperation.union, cran, jaw);
    for (final q in [-1.0, 1.0]) {
      head = Path.combine(PathOperation.difference, head, Path()..addOval(Rect.fromCenter(center: o.translate(q * h * 0.37, h * 0.22), width: h * 0.2, height: h * 0.26)));
    }
    _metal(head, diagonal: true);
    // Sockets.
    for (final (i, e) in eyes.indexed) {
      final q = i == 0 ? -1.0 : 1.0;
      final sock = _poly([e.translate(q * h * 0.15, -h * 0.11), e.translate(-q * h * 0.11, -h * 0.03), e.translate(-q * h * 0.1, h * 0.09), e.translate(q * h * 0.01, h * 0.14), e.translate(q * h * 0.14, h * 0.08)]);
      recess(sock, sock.getBounds());
      c.drawCircle(e.translate(0, h * 0.02), h * 0.1, glow(a.withValues(alpha: 0.95), h * 0.06));
      c.drawCircle(e.translate(0, h * 0.02), h * 0.04, _fl(_lt(a2, 0.6)));
    }
    // The nose, the teeth, the temples' lines and a crack.
    final nose = Path()
      ..moveTo(o.dx, o.dy + h * 0.14)
      ..lineTo(o.dx - h * 0.06, o.dy + h * 0.26)
      ..quadraticBezierTo(o.dx, o.dy + h * 0.23, o.dx + h * 0.06, o.dy + h * 0.26)
      ..close();
    c.drawPath(nose, _fl(s.face.last));
    final teethTop = o.dy + h * 0.32, teethBot = o.dy + h * 0.45;
    c.drawLine(Offset(o.dx - h * 0.19, o.dy + h * 0.385), Offset(o.dx + h * 0.19, o.dy + h * 0.385), _ln(const Color(0xB3000000), h * 0.02));
    for (var x = -0.15; x <= 0.151; x += 0.06) {
      c.drawLine(Offset(o.dx + x * h, teethTop), Offset(o.dx + x * h, teethBot), _ln(const Color(0x99000000), h * 0.016));
    }
    for (final q in [-1.0, 1.0]) {
      final temple = Path()
        ..moveTo(o.dx + q * h * 0.36, o.dy - h * 0.2)
        ..quadraticBezierTo(o.dx + q * h * 0.3, o.dy - h * 0.02, o.dx + q * h * 0.33, o.dy + h * 0.1);
      c.drawPath(temple, _ln(const Color(0x59000000), h * 0.016));
    }
    final crack = _poly([o.translate(h * 0.1, -h * 0.5), o.translate(h * 0.15, -h * 0.4), o.translate(h * 0.11, -h * 0.33), o.translate(h * 0.19, -h * 0.23)], close: false);
    c.drawPath(crack.shift(const Offset(0.7, 0.7)), _ln(const Color(0x66FFFFFF), h * 0.012));
    c.drawPath(crack, _ln(const Color(0xCC000000), h * 0.018));
    mark(o.translate(0, -h * 0.29), h * 0.15, Paint()..color = s.face.last, engraved: true);
  }

  /// A rose in bloom, leaves under it, a thorned stem running along the plate's top and foot.
  void _rose() {
    final o = Offset(h * 0.72, cy);
    final leaf = s.shade3 ?? const Color(0xFF2E7D4F);
    // Thorned stems along the plate's top and foot.
    for (final q in [-1.0, 1.0]) {
      final y = cy + q * h * 0.5;
      final stem = Path()
        ..moveTo(o.dx + h * 0.2, o.dy + q * h * 0.3)
        ..quadraticBezierTo(o.dx + h * 0.55, y, h * 1.5, y)
        ..lineTo(h * 2.9, y);
      c.drawPath(stem, _ln(const Color(0xF00A0812), h * 0.07));
      c.drawPath(stem, _ln(_dk(leaf, 0.15), h * 0.04));
      for (var x = h * 1.25; x < h * 2.8; x += h * 0.36) {
        final thorn = _poly([Offset(x - h * 0.05, y), Offset(x + h * 0.06, y + q * h * 0.11), Offset(x + h * 0.04, y)]);
        part(thorn, _fl(_dk(leaf, 0.2)), stroke: h * 0.02);
      }
    }
    // Leaves.
    for (final (ang, len) in [(2.55, 0.62), (-2.6, 0.58), (2.95, 0.5)]) {
      _local(o, ang, () {
        final l = len * h, w = h * 0.17;
        final p = Path()
          ..moveTo(h * 0.15, 0)
          ..quadraticBezierTo(l * 0.6, -w * 1.5, l, 0)
          ..quadraticBezierTo(l * 0.6, w * 1.5, h * 0.15, 0)
          ..close();
        _solid(p, _lin(Rect.fromLTRB(0, -w, l, w), [_lt(leaf, 0.25), leaf, _dk(leaf, 0.5)]), lit: false, shade: false);
        c.drawLine(Offset(h * 0.15, 0), Offset(l * 0.95, 0), _ln(_lt(leaf, 0.4).withValues(alpha: 0.8), h * 0.014));
        for (var f = 0.35; f < 0.9; f += 0.17) {
          c.drawLine(Offset(l * f, 0), Offset(l * (f + 0.1), -w * 0.6), _ln(_lt(leaf, 0.3).withValues(alpha: 0.5), h * 0.01));
          c.drawLine(Offset(l * f, 0), Offset(l * (f + 0.1), w * 0.6), _ln(_lt(leaf, 0.3).withValues(alpha: 0.5), h * 0.01));
        }
      });
    }
    c.drawCircle(o, h * 0.5, glow(a.withValues(alpha: 0.4), h * 0.16));
    // The bloom, its petals in rings, darkest at its heart.
    final bloom = Rect.fromCircle(center: o, radius: h * 0.5);
    for (final (n, len, wid, off, shade) in [(5, 0.47, 0.25, 0.3, 0.0), (5, 0.36, 0.2, 0.93, 0.12), (4, 0.25, 0.15, 0.1, 0.25)]) {
      for (var i = 0; i < n; i++) {
        final ang = off + i * math.pi * 2 / n;
        _local(o, ang, () {
          final l = len * h, w = wid * h;
          final p = Path()
            ..moveTo(0, 0)
            ..cubicTo(l * 0.15, -w * 1.15, l * 1.06, -w * 0.95, l, 0)
            ..cubicTo(l * 1.06, w * 0.95, l * 0.15, w * 1.15, 0, 0)
            ..close();
          part(p, _rad(Rect.fromCircle(center: Offset.zero, radius: l), [_dk(a, 0.65 - shade), _dk(a, 0.15), a, _lt(a, 0.25)], stops: const [0, 0.4, 0.8, 1], radius: 1.0), stroke: h * 0.022);
          // The petal's edge curling back, catching light.
          c.drawArc(Rect.fromCenter(center: Offset(l * 0.82, 0), width: l * 0.36, height: w * 1.6), -1.2, 2.4, false, _ln(_lt(a2, 0.45).withValues(alpha: 0.8), h * 0.016));
        });
      }
    }
    // The bud at its heart, a spiral.
    final bud = Path();
    for (var i = 0; i <= 36; i++) {
      final p = _at(o, i * 0.42, h * (0.015 + i * 0.0028));
      i == 0 ? bud.moveTo(p.dx, p.dy) : bud.lineTo(p.dx, p.dy);
    }
    c.drawCircle(o, h * 0.12, _fl(_dk(a, 0.55)));
    c.drawPath(bud, _ln(_lt(a, 0.15), h * 0.02));
    c.drawPath(bud.shift(Offset(h * 0.01, h * 0.01)), _ln(_dk(a, 0.75), h * 0.012));
    c.drawCircle(o.translate(-h * 0.2, -h * 0.22), h * 0.03, _fl(const Color(0xCCFFFFFF)));
    c.drawCircle(bloom.center.translate(h * 0.24, -h * 0.16), h * 0.018, _fl(const Color(0xB3FFFFFF)));
  }

  /// An hourglass, sand glowing as it runs, in a frame of two posts and two caps.
  void _hourglass() {
    final o = _o, top = cy - h * 0.56, bot = cy + h * 0.56, hw = h * 0.33;
    c.drawCircle(o, h * 0.55, glow(a.withValues(alpha: 0.35), h * 0.18));
    for (final x in [o.dx - h * 0.42, o.dx + h * 0.42]) {
      final post = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(x - h * 0.035, top, x + h * 0.035, bot), Radius.circular(h * 0.03)));
      _metal(post, shade: false);
      for (final y in [cy - h * 0.28, cy, cy + h * 0.28]) {
        final bead = Path()..addOval(Rect.fromCenter(center: Offset(x, y), width: h * 0.12, height: h * 0.075));
        part(bead, chrome(bead.getBounds()), stroke: h * 0.025);
      }
    }
    final glass = Path()
      ..moveTo(o.dx - hw, top + h * 0.06)
      ..cubicTo(o.dx - hw, cy - h * 0.24, o.dx - h * 0.05, cy - h * 0.1, o.dx - h * 0.03, cy)
      ..cubicTo(o.dx - h * 0.05, cy + h * 0.1, o.dx - hw, cy + h * 0.24, o.dx - hw, bot - h * 0.06)
      ..lineTo(o.dx + hw, bot - h * 0.06)
      ..cubicTo(o.dx + hw, cy + h * 0.24, o.dx + h * 0.05, cy + h * 0.1, o.dx + h * 0.03, cy)
      ..cubicTo(o.dx + h * 0.05, cy - h * 0.1, o.dx + hw, cy - h * 0.24, o.dx + hw, top + h * 0.06)
      ..close();
    final gr = glass.getBounds();
    c.drawPath(glass, _fl(s.face.last.withValues(alpha: 0.55)));
    c.save();
    c.clipPath(glass);
    final sand = _lin(Rect.fromLTRB(gr.left, cy - h * 0.3, gr.right, bot), [_lt(a2, 0.35), a, _dk(a, 0.35)]);
    final upper = Path()
      ..moveTo(o.dx - hw, cy - h * 0.2)
      ..quadraticBezierTo(o.dx, cy - h * 0.08, o.dx + hw, cy - h * 0.2)
      ..lineTo(o.dx + hw, cy)
      ..lineTo(o.dx - hw, cy)
      ..close();
    final heap = Path()
      ..moveTo(o.dx - hw, bot)
      ..lineTo(o.dx - hw, cy + h * 0.42)
      ..quadraticBezierTo(o.dx, cy + h * 0.12, o.dx + hw, cy + h * 0.42)
      ..lineTo(o.dx + hw, bot)
      ..close();
    for (final p in [upper, heap]) {
      c.drawPath(p, glow(a.withValues(alpha: 0.8), h * 0.05));
      c.drawPath(p, sand);
    }
    c.drawLine(Offset(o.dx, cy - h * 0.1), Offset(o.dx, cy + h * 0.28), glow(a2, h * 0.03)..strokeWidth = h * 0.05);
    c.drawLine(Offset(o.dx, cy - h * 0.1), Offset(o.dx, cy + h * 0.28), _ln(_lt(a2, 0.6), h * 0.02));
    for (final y in [0.33, 0.37, 0.41]) {
      c.drawCircle(Offset(o.dx + (y - 0.37) * h * 0.4, cy + y * h), h * 0.012, _fl(_lt(a2, 0.5)));
    }
    c.drawLine(Offset(o.dx - hw * 0.72, top + h * 0.12), Offset(o.dx - hw * 0.45, cy - h * 0.18), _ln(const Color(0xA6FFFFFF), h * 0.03));
    c.drawLine(Offset(o.dx - hw * 0.45, cy + h * 0.18), Offset(o.dx - hw * 0.72, bot - h * 0.12), _ln(const Color(0x73FFFFFF), h * 0.03));
    c.restore();
    c.drawPath(glass, _ln(_lt(a2, 0.6).withValues(alpha: 0.85), h * 0.022));
    for (final y in [top, bot]) {
      final cap = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(o.dx, y), width: h * 1.04, height: h * 0.13), Radius.circular(h * 0.045)));
      _metal(cap);
      for (final x in [-0.4, 0.4]) {
        c.drawCircle(Offset(o.dx + x * h, y), h * 0.03, _fl(_sigEdge));
        c.drawCircle(Offset(o.dx + x * h, y), h * 0.018, _fl(s.rim.first));
      }
      _jewel(Offset(o.dx, y), h * 0.1, a);
    }
  }

  /// A lantern, a flame inside its latticed panes, a peaked roof and a ring to carry it by.
  void _lantern() {
    final o = Offset(h * 0.7, cy + h * 0.04);
    final w = h * 0.3, top = cy - h * 0.28, bot = cy + h * 0.38;
    c.drawCircle(o, h * 0.62, glow(a.withValues(alpha: 0.5), h * 0.24));
    // The ring.
    final ring = Rect.fromCircle(center: Offset(o.dx, cy - h * 0.55), radius: h * 0.075);
    c.drawOval(ring, _ln(_sigEdge, h * 0.065));
    c.drawOval(ring, _ln(s.rim[1], h * 0.035));
    c.drawArc(ring, math.pi, math.pi * 0.8, false, _ln(s.rim.first, h * 0.015));
    // The panes, lit from within: one facing, two turned away.
    final pane = Rect.fromLTRB(o.dx - w, top, o.dx + w, bot);
    c.drawRect(pane, _rad(pane, [_lt(a2, 0.65), a2, a, _dk(a, 0.45)], stops: const [0, 0.25, 0.65, 1], center: const Alignment(0, 0.1), radius: 0.8));
    c.save();
    c.clipRect(pane);
    for (var x = pane.left - pane.height; x < pane.right; x += h * 0.11) {
      c.drawLine(Offset(x, pane.bottom), Offset(x + pane.height, pane.top), _ln(const Color(0x40000000), h * 0.012));
      c.drawLine(Offset(x, pane.top), Offset(x + pane.height, pane.bottom), _ln(const Color(0x40000000), h * 0.012));
    }
    c.restore();
    // The flame on its candle.
    c.drawRect(Rect.fromLTRB(o.dx - h * 0.05, cy + h * 0.16, o.dx + h * 0.05, bot), _lin(Rect.fromLTRB(o.dx - h * 0.05, 0, o.dx + h * 0.05, 1), [const Color(0xFFE8DCC0), const Color(0xFFFFF6E6), const Color(0xFFC8B898)], begin: Alignment.centerLeft, end: Alignment.centerRight));
    final f = Path()
      ..moveTo(o.dx, cy - h * 0.2)
      ..cubicTo(o.dx + h * 0.13, cy - h * 0.02, o.dx + h * 0.1, cy + h * 0.15, o.dx, cy + h * 0.16)
      ..cubicTo(o.dx - h * 0.1, cy + h * 0.15, o.dx - h * 0.13, cy - h * 0.02, o.dx, cy - h * 0.2)
      ..close();
    c.drawPath(f, glow(_Sig._white, h * 0.06));
    c.drawPath(f, _lin(f.getBounds(), [_Sig._white, _lt(a2, 0.5), a2, a]));
    c.drawPath(f.transform(Float64List.fromList([0.5, 0, 0, 0, 0, 0.55, 0, 0, 0, 0, 1, 0, o.dx * 0.5, (cy + h * 0.16) * 0.45, 0, 1])), _fl(const Color(0xE6FFFFFF)));
    // The frame: bars at the panes' edges, bands at their top and foot.
    for (final x in [o.dx - w, o.dx - w * 0.45, o.dx + w * 0.45, o.dx + w]) {
      final bw = (x - o.dx).abs() > w * 0.9 ? h * 0.07 : h * 0.045;
      _metal(Path()..addRect(Rect.fromLTRB(x - bw / 2, top, x + bw / 2, bot)), shade: false, lit: false);
    }
    for (final (y, hh) in [(top, 0.08), (bot, 0.07)]) {
      _metal(Path()..addRect(Rect.fromCenter(center: Offset(o.dx, y), width: w * 2.2, height: h * hh)), shade: false);
    }
    // The roof and its finial, the foot.
    final roof = Path()
      ..moveTo(o.dx - w * 1.4, top - h * 0.02)
      ..quadraticBezierTo(o.dx - w * 0.5, top - h * 0.08, o.dx - w * 0.22, cy - h * 0.46)
      ..lineTo(o.dx + w * 0.22, cy - h * 0.46)
      ..quadraticBezierTo(o.dx + w * 0.5, top - h * 0.08, o.dx + w * 1.4, top - h * 0.02)
      ..close();
    _metal(roof, diagonal: true);
    for (final q in [-1.0, 1.0]) {
      c.drawLine(Offset(o.dx + q * w * 0.45, top - h * 0.04), Offset(o.dx + q * w * 0.14, cy - h * 0.44), _ln(const Color(0x66000000), h * 0.016));
    }
    _metal(_circ(Offset(o.dx, cy - h * 0.47), h * 0.06), shade: false);
    final foot = _poly([Offset(o.dx - w * 1.15, bot + h * 0.02), Offset(o.dx + w * 1.15, bot + h * 0.02), Offset(o.dx + w * 1.4, bot + h * 0.16), Offset(o.dx - w * 1.4, bot + h * 0.16)]);
    _metal(foot);
    c.drawRect(Rect.fromLTRB(o.dx - w * 0.92, top + h * 0.06, o.dx - w * 0.72, bot - h * 0.06), _fl(const Color(0x40FFFFFF)));
  }

  /// A grail: light rising out of it, a jewel on its bowl, a knot in its stem, a wide foot.
  void _chalice() {
    final o = Offset(h * 0.7, cy);
    // The light rising from it.
    final beam = _poly([Offset(o.dx - h * 0.3, cy - h * 0.34), Offset(o.dx - h * 0.52, cy - h * 0.95), Offset(o.dx + h * 0.52, cy - h * 0.95), Offset(o.dx + h * 0.3, cy - h * 0.34)]);
    c.drawPath(beam, _lin(beam.getBounds(), [a2.withValues(alpha: 0), a2.withValues(alpha: 0.5)]));
    for (var i = -3; i <= 3; i++) {
      c.drawLine(Offset(o.dx + i * h * 0.07, cy - h * 0.38), Offset(o.dx + i * h * 0.15, cy - h * 0.82), _ln(_lt(a2, 0.6).withValues(alpha: 0.35), h * 0.015));
    }
    c.drawCircle(Offset(o.dx, cy - h * 0.34), h * 0.4, glow(a.withValues(alpha: 0.55), h * 0.16));
    // The foot, the stem and its knot.
    final foot = Path()
      ..moveTo(o.dx - h * 0.06, cy + h * 0.38)
      ..quadraticBezierTo(o.dx - h * 0.1, cy + h * 0.5, o.dx - h * 0.34, cy + h * 0.53)
      ..lineTo(o.dx - h * 0.34, cy + h * 0.6)
      ..lineTo(o.dx + h * 0.34, cy + h * 0.6)
      ..lineTo(o.dx + h * 0.34, cy + h * 0.53)
      ..quadraticBezierTo(o.dx + h * 0.1, cy + h * 0.5, o.dx + h * 0.06, cy + h * 0.38)
      ..close();
    _metal(foot);
    c.drawLine(Offset(o.dx - h * 0.32, cy + h * 0.555), Offset(o.dx + h * 0.32, cy + h * 0.555), _ln(const Color(0x4D000000), h * 0.015));
    _metal(Path()..addRect(Rect.fromLTRB(o.dx - h * 0.05, cy + h * 0.1, o.dx + h * 0.05, cy + h * 0.4)), shade: false);
    final knot = Path()..addOval(Rect.fromCenter(center: Offset(o.dx, cy + h * 0.24), width: h * 0.22, height: h * 0.11));
    _metal(knot, shade: false);
    _jewel(Offset(o.dx, cy + h * 0.24), h * 0.07, a2);
    // The bowl.
    final bowl = Path()
      ..moveTo(o.dx - h * 0.38, cy - h * 0.34)
      ..lineTo(o.dx + h * 0.38, cy - h * 0.34)
      ..cubicTo(o.dx + h * 0.38, cy + h * 0.0, o.dx + h * 0.16, cy + h * 0.1, o.dx + h * 0.06, cy + h * 0.12)
      ..lineTo(o.dx - h * 0.06, cy + h * 0.12)
      ..cubicTo(o.dx - h * 0.16, cy + h * 0.1, o.dx - h * 0.38, cy + h * 0.0, o.dx - h * 0.38, cy - h * 0.34)
      ..close();
    _metal(bowl, diagonal: true);
    c.save();
    c.clipPath(bowl);
    for (final y in [cy - h * 0.25, cy - h * 0.2]) {
      c.drawLine(Offset(o.dx - h * 0.4, y), Offset(o.dx + h * 0.4, y), _ln(const Color(0x73000000), h * 0.014));
    }
    for (var x = -0.33; x <= 0.331; x += 0.066) {
      c.drawCircle(Offset(o.dx + x * h, cy - h * 0.225), h * 0.012, _fl(s.rim.first));
    }
    c.drawRect(Rect.fromLTRB(o.dx - h * 0.3, cy - h * 0.34, o.dx - h * 0.22, cy + h * 0.1), _fl(const Color(0x4DFFFFFF)));
    c.restore();
    _jewel(Offset(o.dx, cy - h * 0.06), h * 0.15, a);
    // Its rim, and what it holds, shining.
    final lip = Rect.fromCenter(center: Offset(o.dx, cy - h * 0.34), width: h * 0.78, height: h * 0.14);
    c.drawOval(lip, chrome(lip));
    c.drawOval(lip.deflate(h * 0.03), _rad(lip, [_Sig._white, _lt(a2, 0.3), a]));
    c.drawOval(lip, _ln(_sigEdge, h * 0.025));
    _glint(Offset(o.dx - h * 0.4, cy - h * 0.62), h * 0.08);
    _glint(Offset(o.dx + h * 0.36, cy - h * 0.7), h * 0.06);
  }

  /// A phoenix's feather made a quill: barbed, burning from red to gold, embers rising from its tip, a steel nib.
  void _quill() {
    final p0 = Offset(h * 1.2, cy + h * 0.52), p1 = Offset(h * 0.06, cy - h * 0.5);
    final d = p1 - p0, len = d.distance, ang = math.atan2(d.dy, d.dx);
    specks(Rect.fromLTRB(0, cy - h * 0.66, h * 0.55, cy - h * 0.15), 8, 31);
    _local(p0, ang, () {
      final start = h * 0.36, span = len - start;
      double up(double x) => x < start || x > len ? 0 : h * 0.27 * math.pow(math.sin(math.pi * math.pow((x - start) / span, 0.8)), 0.7).toDouble();
      double down(double x) => up(x) * 0.62;
      final vane = Path()..moveTo(start, 0);
      for (var i = 0; i <= 40; i++) {
        final x = start + span * i / 40;
        vane.lineTo(x, -up(x));
      }
      for (var i = 40; i >= 0; i--) {
        final x = start + span * i / 40;
        vane.lineTo(x, down(x));
      }
      vane.close();
      var cut = vane;
      for (final (x0, side) in [(0.52, -1.0), (0.74, -1.0), (0.62, 1.0)]) {
        final x = start + span * x0;
        final gap = _poly([Offset(x, side * h * 0.02), Offset(x + h * 0.16, side * (up(x + h * 0.16) + h * 0.05)), Offset(x + h * 0.19, side * (up(x + h * 0.16) + h * 0.05)), Offset(x + h * 0.035, side * h * 0.02)]);
        cut = Path.combine(PathOperation.difference, cut, gap);
      }
      final vr = Rect.fromLTRB(start, -h * 0.3, len, h * 0.2);
      c.drawPath(cut, glow(a.withValues(alpha: 0.7), h * 0.1));
      part(cut, _lin(vr, [_dk(a, 0.25), a, a2, _lt(a2, 0.5)], begin: Alignment.centerLeft, end: Alignment.centerRight, stops: const [0, 0.35, 0.75, 1]), stroke: h * 0.03);
      c.save();
      c.clipPath(cut);
      for (var x = start; x < len; x += h * 0.032) {
        final k = (x ~/ (h * 0.032)).isEven;
        c.drawLine(Offset(x, 0), Offset(x + h * 0.13, -up(x + h * 0.13) * 1.05), _ln(k ? const Color(0x40000000) : const Color(0x33FFFFFF), h * 0.01));
        c.drawLine(Offset(x, 0), Offset(x + h * 0.1, down(x + h * 0.1) * 1.05), _ln(k ? const Color(0x40000000) : const Color(0x26FFFFFF), h * 0.01));
      }
      c.drawRect(Rect.fromLTRB(start, -h * 0.3, len, -h * 0.12), _lin(Rect.fromLTRB(start, -h * 0.3, len, -h * 0.12), [const Color(0x33FFFFFF), const Color(0x00FFFFFF)]));
      c.restore();
      // Its burning edge.
      c.drawPath(cut, glow(_lt(a2, 0.3).withValues(alpha: 0.8), h * 0.02)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.025);
      // The shaft and the nib.
      c.drawPath(_tube([for (var i = 0; i <= 8; i++) Offset(h * 0.22 + (len - h * 0.22) * i / 8, 0)], h * 0.05, h * 0.01), _lin(Rect.fromLTRB(0, -h * 0.03, len, h * 0.03), [const Color(0xFFFFF6E6), const Color(0xFFD8C8A8)]));
      final nib = _poly([Offset.zero, Offset(h * 0.2, -h * 0.065), Offset(h * 0.28, -h * 0.06), Offset(h * 0.28, h * 0.06), Offset(h * 0.2, h * 0.065)]);
      _metal(nib, shade: false);
      c.drawLine(Offset(h * 0.03, 0), Offset(h * 0.16, 0), _ln(_sigEdge, h * 0.018));
      c.drawCircle(Offset(h * 0.16, 0), h * 0.018, _fl(_sigEdge));
      c.drawLine(Offset(h * 0.22, -h * 0.06), Offset(h * 0.22, h * 0.06), _ln(const Color(0x66000000), h * 0.014));
    });
  }

  /// An oni's mask: lacquered, horned, its brows drawn down, eyes of gold, fangs bared.
  void _oni() {
    final o = Offset(h * 0.72, cy + h * 0.04);
    // Horns.
    for (final q in [-1.0, 1.0]) {
      final pts = _curve(o.translate(q * h * 0.22, -h * 0.3), o.translate(q * h * 0.26, -h * 0.5), o.translate(q * h * 0.42, -h * 0.56), o.translate(q * h * 0.46, -h * 0.72), 14);
      _metal(_tube(pts, h * 0.15, h * 0.01), diagonal: true);
      for (var i = 2; i < 10; i += 2) {
        final n = _normal(pts, i);
        final w = (h * 0.15 - h * 0.14 * i / 14) / 2;
        c.drawLine(pts[i] + n * w, pts[i] - n * w, _ln(const Color(0x59000000), h * 0.012));
      }
    }
    final face = Path()
      ..moveTo(o.dx, o.dy - h * 0.42)
      ..cubicTo(o.dx + h * 0.34, o.dy - h * 0.42, o.dx + h * 0.45, o.dy - h * 0.12, o.dx + h * 0.41, o.dy + h * 0.14)
      ..cubicTo(o.dx + h * 0.37, o.dy + h * 0.42, o.dx + h * 0.18, o.dy + h * 0.54, o.dx, o.dy + h * 0.54)
      ..cubicTo(o.dx - h * 0.18, o.dy + h * 0.54, o.dx - h * 0.37, o.dy + h * 0.42, o.dx - h * 0.41, o.dy + h * 0.14)
      ..cubicTo(o.dx - h * 0.45, o.dy - h * 0.12, o.dx - h * 0.34, o.dy - h * 0.42, o.dx, o.dy - h * 0.42)
      ..close();
    final fr = face.getBounds();
    _solid(face, _rad(fr, [_lt(a, 0.3), a, _dk(a, 0.55)], center: const Alignment(-0.3, -0.4), radius: 0.85));
    c.drawPath(face.transform(Float64List.fromList([0.9, 0, 0, 0, 0, 0.9, 0, 0, 0, 0, 1, 0, o.dx * 0.1, o.dy * 0.1 + h * 0.01, 0, 1])), _ln(s.rim[1].withValues(alpha: 0.9), h * 0.018));
    // Cheeks' ridges, and the brow knotted.
    for (final q in [-1.0, 1.0]) {
      final ridge = Path()
        ..moveTo(o.dx + q * h * 0.12, o.dy + h * 0.1)
        ..quadraticBezierTo(o.dx + q * h * 0.3, o.dy + h * 0.12, o.dx + q * h * 0.32, o.dy + h * 0.3);
      c.drawPath(ridge, _ln(_dk(a, 0.6), h * 0.03));
      c.drawPath(ridge.shift(Offset(-q * h * 0.012, -h * 0.012)), _ln(_lt(a, 0.4).withValues(alpha: 0.6), h * 0.012));
      final brow = _poly([o.translate(q * h * 0.38, -h * 0.24), o.translate(q * h * 0.05, -h * 0.1), o.translate(q * h * 0.06, -h * 0.02), o.translate(q * h * 0.36, -h * 0.13)]);
      part(brow, _lin(brow.getBounds(), [_dk(a, 0.6), _dk(a, 0.85)]), stroke: h * 0.02);
      c.drawLine(o.translate(q * h * 0.36, -h * 0.235), o.translate(q * h * 0.06, -h * 0.1), _ln(s.rim.first.withValues(alpha: 0.8), h * 0.014));
      // The eyes, gold and glowing.
      final eye = Path()
        ..moveTo(o.dx + q * h * 0.07, o.dy + h * 0.0)
        ..quadraticBezierTo(o.dx + q * h * 0.2, o.dy - h * 0.08, o.dx + q * h * 0.31, o.dy - h * 0.04)
        ..quadraticBezierTo(o.dx + q * h * 0.22, o.dy + h * 0.06, o.dx + q * h * 0.07, o.dy + h * 0.0)
        ..close();
      c.drawPath(eye, glow(a2, h * 0.04));
      part(eye, _fl(_lt(a2, 0.3)), stroke: h * 0.022);
      c.drawCircle(o.translate(q * h * 0.18, -h * 0.015), h * 0.028, _fl(const Color(0xFF0A0408)));
    }
    // The nose's flared nostrils.
    for (final q in [-1.0, 1.0]) {
      c.drawArc(Rect.fromCenter(center: o.translate(q * h * 0.06, h * 0.15), width: h * 0.1, height: h * 0.07), q < 0 ? math.pi * 0.4 : -math.pi * 0.4, math.pi, false, _ln(_dk(a, 0.7), h * 0.022));
    }
    // The mouth: a grimace, teeth along its top, fangs from its corners.
    final mouth = Path()
      ..moveTo(o.dx - h * 0.27, o.dy + h * 0.26)
      ..quadraticBezierTo(o.dx, o.dy + h * 0.2, o.dx + h * 0.27, o.dy + h * 0.26)
      ..quadraticBezierTo(o.dx + h * 0.2, o.dy + h * 0.44, o.dx, o.dy + h * 0.44)
      ..quadraticBezierTo(o.dx - h * 0.2, o.dy + h * 0.44, o.dx - h * 0.27, o.dy + h * 0.26)
      ..close();
    part(mouth, _fl(const Color(0xFF14040A)), stroke: h * 0.025);
    c.save();
    c.clipPath(mouth);
    c.drawRect(Rect.fromLTRB(o.dx - h * 0.3, o.dy + h * 0.2, o.dx + h * 0.3, o.dy + h * 0.29), _fl(const Color(0xFFF6F0E6)));
    for (var x = -0.2; x <= 0.21; x += 0.067) {
      c.drawLine(Offset(o.dx + x * h, o.dy + h * 0.2), Offset(o.dx + x * h, o.dy + h * 0.29), _ln(const Color(0x66000000), h * 0.012));
    }
    c.restore();
    for (final q in [-1.0, 1.0]) {
      final fang = _poly([o.translate(q * h * 0.22, h * 0.4), o.translate(q * h * 0.12, h * 0.4), o.translate(q * h * 0.2, h * 0.16)]);
      part(fang, _lin(fang.getBounds(), [_Sig._white, const Color(0xFFE6DCC8)]), stroke: h * 0.018);
    }
    _local(o.translate(-h * 0.2, -h * 0.28), -0.5, () {
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: h * 0.22, height: h * 0.07), _fl(const Color(0x73FFFFFF)));
    });
  }

  /// A lotus open on still water, its petals in two rings, light at its heart.
  void _lotus() {
    final o = Offset(h * 0.7, cy + h * 0.24);
    // Ripples.
    for (final (i, (w, hh)) in [(1.34, 0.24), (1.02, 0.18), (0.72, 0.13)].indexed) {
      final r = Rect.fromCenter(center: Offset(o.dx, cy + h * 0.4), width: w * h, height: hh * h);
      _neon(Path()..addOval(r), a.withValues(alpha: 0.35 + i * 0.2), h * 0.014);
    }
    c.drawCircle(o.translate(0, -h * 0.2), h * 0.5, glow(a2.withValues(alpha: 0.4), h * 0.18));
    void petal(double ang, double len, double wid, double shade) {
      _local(o, ang, () {
        final l = len * h, w = wid * h;
        final p = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(l * 0.45, -w * 1.7, l, 0)
          ..quadraticBezierTo(l * 0.45, w * 1.7, 0, 0)
          ..close();
        part(p, _lin(Rect.fromLTRB(0, -w, l, w), [_dk(a, 0.25 + shade), a, _lt(a2, 0.35)], begin: Alignment.centerLeft, end: Alignment.centerRight), stroke: h * 0.022);
        c.drawLine(Offset(l * 0.08, 0), Offset(l * 0.85, 0), _ln(_lt(a2, 0.6).withValues(alpha: 0.6), h * 0.012));
        for (final f in [0.3, 0.55]) {
          c.drawLine(Offset(l * 0.1, 0), Offset(l * (f + 0.25), -w * 0.55), _ln(_lt(a2, 0.6).withValues(alpha: 0.35), h * 0.008));
          c.drawLine(Offset(l * 0.1, 0), Offset(l * (f + 0.25), w * 0.55), _ln(_lt(a2, 0.6).withValues(alpha: 0.35), h * 0.008));
        }
        c.drawCircle(Offset(l * 0.92, 0), h * 0.02, _fl(_lt(a2, 0.7).withValues(alpha: 0.8)));
      });
    }

    for (final ang in [-3.05, -0.09]) {
      petal(ang, 0.56, 0.12, 0.3);
    }
    for (var i = 0; i < 7; i++) {
      petal(-math.pi + 0.3 + i * (math.pi - 0.6) / 6, 0.62, 0.14, 0.2);
    }
    for (var i = 0; i < 5; i++) {
      petal(-math.pi + 0.62 + i * (math.pi - 1.24) / 4, 0.44, 0.13, 0.0);
    }
    final pod = Offset(o.dx, o.dy - h * 0.12);
    c.drawCircle(pod, h * 0.14, glow(_lt(a2, 0.3), h * 0.08));
    c.drawOval(Rect.fromCenter(center: pod, width: h * 0.18, height: h * 0.1), _rad(Rect.fromCenter(center: pod, width: h * 0.18, height: h * 0.1), [_Sig._white, _lt(a2, 0.4), _a3]));
    specks(Rect.fromLTRB(h * 0.1, cy - h * 0.66, h * 1.3, cy - h * 0.1), 6, 47);
  }

  /// A crescent moon in polished metal, a star caught in its curve, a jewel set in it.
  void _crescent() {
    final o = Offset(h * 0.6, cy), r = h * 0.55;
    final inner = o.translate(h * 0.27, -h * 0.07);
    final moon = Path.combine(PathOperation.difference, _circ(o, r), _circ(inner, r * 0.84));
    c.drawCircle(o, r * 1.05, glow(a.withValues(alpha: 0.45), h * 0.18));
    _metal(moon, diagonal: true);
    c.save();
    c.clipPath(moon);
    c.drawCircle(inner, r * 0.84, glow(a2.withValues(alpha: 0.9), h * 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.06);
    c.drawCircle(o, r * 0.9, _ln(const Color(0x59000000), h * 0.015));
    c.drawCircle(o.translate(h * 0.006, h * 0.012), r * 0.9, _ln(const Color(0x33FFFFFF), h * 0.01));
    for (var i = 0; i < 18; i++) {
      final t = math.pi * 0.35 + i * math.pi * 1.3 / 17;
      c.drawCircle(_at(o, t, r * 0.9), h * 0.012, _fl(s.rim.first));
    }
    c.restore();
    _jewel(Offset(o.dx - r * 0.73, o.dy + h * 0.04), h * 0.15, a);
    // The star in its curve, and two small ones.
    final star = Offset(o.dx + h * 0.38, cy - h * 0.02);
    c.drawCircle(star, h * 0.2, glow(a2.withValues(alpha: 0.75), h * 0.12));
    c.drawPath(_sparkle(star, h * 0.24), _fl(_lt(a2, 0.6)));
    c.drawPath(_sparkle(star, h * 0.12), _fl(_Sig._white));
    _glint(Offset(o.dx + h * 0.62, cy - h * 0.36), h * 0.08);
    _glint(Offset(o.dx + h * 0.5, cy + h * 0.32), h * 0.06);
  }
}
