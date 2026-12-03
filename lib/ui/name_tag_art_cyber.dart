part of 'name_tags.dart';

/// The cybernetic artifacts: a helmet's visor, a chip, a bionic eye, a targeting reticle, a hazard tag, a power cell, a
/// drone, a strand of DNA, a glitching cube, a radar scope and gears.
extension _Cyber on _Sig {
  /// A helmet seen from the front: an angular shell, a V-shaped visor lit and scanning, vents, a fin.
  void _visor() {
    final o = Offset(h * 0.7, cy + h * 0.02);
    Offset p(double x, double y) => o.translate(x * h, y * h);
    // The fin.
    final fin = _poly([p(-0.2, -0.46), p(-0.52, -0.66), p(-0.42, -0.62), p(-0.08, -0.46)]);
    _metal(fin, shade: false);
    c.drawCircle(p(-0.5, -0.65), h * 0.03, glow(a2, h * 0.03));
    final shell = _poly([p(-0.5, -0.2), p(-0.3, -0.5), p(0.3, -0.5), p(0.5, -0.2), p(0.46, 0.18), p(0.16, 0.52), p(-0.16, 0.52), p(-0.46, 0.18)]);
    c.drawPath(shell, glow(a.withValues(alpha: 0.35), h * 0.14));
    _metal(shell, diagonal: true);
    // Panel lines.
    for (final (x0, y0, x1, y1) in [(0.0, -0.5, 0.0, -0.2), (-0.38, 0.06, -0.14, 0.34), (0.38, 0.06, 0.14, 0.34), (-0.14, 0.34, 0.14, 0.34), (-0.3, -0.5, -0.4, -0.2), (0.3, -0.5, 0.4, -0.2)]) {
      c.drawLine(p(x0, y0), p(x1, y1), _ln(const Color(0x8C000000), h * 0.016));
      c.drawLine(p(x0, y0).translate(0.6, 0.6), p(x1, y1).translate(0.6, 0.6), _ln(const Color(0x33FFFFFF), h * 0.01));
    }
    // The forehead's strip of light.
    _neon(Path()
      ..moveTo(p(-0.18, -0.38).dx, p(-0.18, -0.38).dy)
      ..lineTo(p(0.18, -0.38).dx, p(0.18, -0.38).dy), a, h * 0.02);
    // The visor.
    final visor = _poly([p(-0.46, -0.16), p(0.46, -0.16), p(0.41, 0.0), p(0.0, 0.1), p(-0.41, 0.0)]);
    final vr = visor.getBounds();
    recess(visor, vr);
    c.save();
    c.clipPath(visor);
    c.drawRect(vr, _lin(vr, [a.withValues(alpha: 0.75), _lt(a2, 0.2), a.withValues(alpha: 0.75)], begin: Alignment.centerLeft, end: Alignment.centerRight));
    for (var y = vr.top; y < vr.bottom; y += h * 0.028) {
      c.drawLine(Offset(vr.left, y), Offset(vr.right, y), _ln(const Color(0x4D000000), h * 0.008));
    }
    c.drawRect(Rect.fromLTRB(o.dx + h * 0.06, vr.top, o.dx + h * 0.2, vr.bottom), glow(const Color(0xCCFFFFFF), h * 0.04));
    c.drawRect(vr.topLeft & Size(vr.width, vr.height * 0.3), _fl(const Color(0x33FFFFFF)));
    c.restore();
    c.drawPath(visor, glow(a.withValues(alpha: 0.8), h * 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.03);
    // Vents in the cheeks, a grille at the chin, bolts.
    for (final q in [-1.0, 1.0]) {
      for (var i = 0; i < 3; i++) {
        final y = 0.14 + i * 0.07;
        final slot = _poly([p(q * 0.24, y), p(q * 0.36, y - 0.05), p(q * 0.36, y - 0.02), p(q * 0.24, y + 0.03)]);
        part(slot, _fl(s.face.last), stroke: h * 0.012);
      }
      c.drawCircle(p(q * 0.4, -0.3), h * 0.03, _fl(_sigEdge));
      c.drawCircle(p(q * 0.4, -0.3), h * 0.018, _fl(s.rim.first));
      c.drawCircle(p(q * 0.33, 0.14), h * 0.022, glow(a2, h * 0.02));
    }
    for (var x = -0.09; x <= 0.091; x += 0.045) {
      c.drawLine(p(x, 0.38), p(x, 0.48), _ln(const Color(0xB3000000), h * 0.02));
    }
  }

  /// A microchip: pins on its four sides, its die lit through a window, traces running off it to vias.
  void _chip() {
    final o = Offset(h * 0.74, cy), k = h * 0.34;
    // Traces off to the left, up and down, each ending in a via.
    final rnd = math.Random(s.id.hashCode ^ 53);
    for (var i = 0; i < 5; i++) {
      final y = o.dy - k * 0.7 + i * k * 0.35;
      final turn = h * (0.04 + rnd.nextDouble() * 0.1) * (i < 2 ? -1 : i > 2 ? 1 : 0);
      final path = Path()
        ..moveTo(o.dx - k - h * 0.1, y)
        ..lineTo(o.dx - k - h * 0.2, y)
        ..lineTo(o.dx - k - h * 0.2 - turn.abs(), y + turn)
        ..lineTo(h * 0.06 + i % 2 * h * 0.08, y + turn);
      _neon(path, a, h * 0.016);
      final end = Offset(h * 0.06 + i % 2 * h * 0.08, y + turn);
      c.drawCircle(end, h * 0.04, _fl(_sigEdge));
      c.drawCircle(end, h * 0.028, _ln(_lt(a, 0.3), h * 0.014));
      c.drawCircle(end, h * 0.012, glow(a2, h * 0.01));
    }
    for (final q in [-1.0, 1.0]) {
      for (var i = 0; i < 2; i++) {
        final x = o.dx - k * 0.5 + i * k * 0.5;
        final path = Path()
          ..moveTo(x, o.dy + q * (k + h * 0.1))
          ..lineTo(x, o.dy + q * (k + h * 0.17))
          ..lineTo(x - h * 0.12, o.dy + q * (k + h * 0.29));
        _neon(path, a, h * 0.014);
        c.drawCircle(Offset(x - h * 0.12, o.dy + q * (k + h * 0.29)), h * 0.022, _fl(_lt(a2, 0.4)));
      }
    }
    // Pins.
    for (var i = 0; i < 5; i++) {
      final f = -k * 0.7 + i * k * 0.35;
      for (final r in [
        Rect.fromCenter(center: Offset(o.dx - k - h * 0.05, o.dy + f), width: h * 0.11, height: h * 0.045),
        Rect.fromCenter(center: Offset(o.dx + k + h * 0.05, o.dy + f), width: h * 0.11, height: h * 0.045),
        Rect.fromCenter(center: Offset(o.dx + f, o.dy - k - h * 0.05), width: h * 0.045, height: h * 0.11),
        Rect.fromCenter(center: Offset(o.dx + f, o.dy + k + h * 0.05), width: h * 0.045, height: h * 0.11),
      ]) {
        part(Path()..addRect(r), chrome(r), stroke: h * 0.018);
      }
    }
    // The package.
    final pkg = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: k * 2, height: k * 2), Radius.circular(h * 0.05)));
    _solid(pkg, _lin(pkg.getBounds(), [Color.lerp(s.face.first, s.rim.last, 0.4)!, s.face.last], begin: Alignment.topLeft, end: Alignment.bottomRight));
    c.drawCircle(o.translate(-k * 0.72, -k * 0.72), h * 0.03, _fl(_lt(s.face.first, 0.3)));
    // The die, through its window.
    final die = Rect.fromCenter(center: o, width: k * 1.12, height: k * 1.12);
    recess(Path()..addRect(die), die);
    c.save();
    c.clipRect(die);
    c.drawRect(die, _rad(die, [a.withValues(alpha: 0.9), _dk(a, 0.5), _dk(a, 0.8)], radius: 0.75));
    for (var x = die.left; x < die.right; x += h * 0.045) {
      c.drawLine(Offset(x, die.top), Offset(x, die.bottom), _ln(a2.withValues(alpha: 0.25), h * 0.006));
      c.drawLine(Offset(die.left, die.top + x - die.left), Offset(die.right, die.top + x - die.left), _ln(a2.withValues(alpha: 0.25), h * 0.006));
    }
    for (final (x, y, w, hh) in [(0.1, 0.12, 0.3, 0.2), (0.55, 0.1, 0.32, 0.12), (0.12, 0.6, 0.22, 0.28), (0.62, 0.62, 0.26, 0.24)]) {
      c.drawRect(Rect.fromLTWH(die.left + die.width * x, die.top + die.height * y, die.width * w, die.height * hh), _ln(a2.withValues(alpha: 0.6), h * 0.008));
    }
    c.restore();
    c.drawCircle(o, k * 0.26, glow(a2, h * 0.06));
    c.drawCircle(o, k * 0.14, _fl(_lt(a2, 0.7)));
  }

  /// A bionic eye: a chrome housing ringed with notches, an iris of blades, a lens glowing in it, cables behind.
  void _optic() {
    final o = Offset(h * 0.7, cy), r = h * 0.5;
    // Cables out of its back.
    for (final (dy, ty) in [(-0.2, -0.3), (0.2, 0.36)]) {
      final pts = _curve(o.translate(-r * 0.5, dy * h), o.translate(-r * 1.1, dy * h * 1.1), Offset(h * 0.2, cy + ty * h * 1.3), Offset(-h * 0.06, cy + ty * h), 16);
      final cable = _tube(pts, h * 0.12, h * 0.1);
      _solid(cable, _lin(cable.getBounds(), [s.rim[1], s.rim.last]), lit: false);
      for (var i = 2; i < pts.length; i += 2) {
        final n = _normal(pts, i);
        c.drawLine(pts[i] + n * h * 0.055, pts[i] - n * h * 0.055, _ln(const Color(0x66000000), h * 0.014));
      }
    }
    // A bracket to its right.
    final bracket = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(o.dx + r * 0.6, cy - h * 0.13, o.dx + r + h * 0.2, cy + h * 0.13), Radius.circular(h * 0.03)));
    _metal(bracket, m: s.frame);
    c.drawCircle(Offset(o.dx + r + h * 0.1, cy), h * 0.035, _fl(_sigEdge));
    final box = Rect.fromCircle(center: o, radius: r);
    _metal(_circ(o, r), diagonal: true);
    for (var i = 0; i < 16; i++) {
      final t = i * math.pi / 8;
      c.drawLine(_at(o, t, r * 0.86), _at(o, t, r * 0.97), _ln(i.isEven ? const Color(0x99000000) : const Color(0x4D000000), h * (i.isEven ? 0.03 : 0.016), cap: StrokeCap.butt));
    }
    for (var i = 0; i < 4; i++) {
      final b = _at(o, math.pi / 4 + i * math.pi / 2, r * 0.91);
      c.drawCircle(b, h * 0.035, _fl(_sigEdge));
      c.drawCircle(b, h * 0.022, _fl(s.rim.first));
    }
    recess(_circ(o, r * 0.78), box.deflate(r * 0.22));
    // The iris: blades turning in to the lens.
    c.drawCircle(o, r * 0.72, Paint()..shader = SweepGradient(colors: [for (var i = 0; i < 15; i++) i.isEven ? Color.lerp(s.face.first, s.rim.last, 0.6)! : s.face.last]).createShader(box));
    for (var i = 0; i < 7; i++) {
      final t = i * math.pi * 2 / 7;
      final blade = Path()
        ..moveTo(_at(o, t, r * 0.3).dx, _at(o, t, r * 0.3).dy)
        ..quadraticBezierTo(_at(o, t + 0.5, r * 0.58).dx, _at(o, t + 0.5, r * 0.58).dy, _at(o, t + 1.25, r * 0.72).dx, _at(o, t + 1.25, r * 0.72).dy);
      c.drawPath(blade, _ln(const Color(0xCC000000), h * 0.02));
      c.drawPath(blade.shift(const Offset(0.6, 0.6)), _ln(s.rim[1].withValues(alpha: 0.5), h * 0.01));
    }
    for (var i = 0; i < 12; i++) {
      c.drawCircle(_at(o, i * math.pi / 6, r * 0.75), h * 0.012, _fl(i % 3 == 0 ? _lt(a2, 0.5) : a.withValues(alpha: 0.6)));
    }
    // The lens.
    c.drawCircle(o, r * 0.4, glow(a, h * 0.08));
    final lens = Rect.fromCircle(center: o, radius: r * 0.3);
    part(_circ(o, r * 0.3), _rad(lens, [_Sig._white, _lt(a2, 0.2), a, _dk(a, 0.7)], stops: const [0, 0.2, 0.6, 1]), stroke: h * 0.025);
    c.drawCircle(o, r * 0.18, _ln(_dk(a, 0.6).withValues(alpha: 0.7), h * 0.012));
    c.drawLine(o.translate(-r * 0.12, 0), o.translate(r * 0.12, 0), _ln(_dk(a, 0.6).withValues(alpha: 0.6), h * 0.008));
    c.drawLine(o.translate(0, -r * 0.12), o.translate(0, r * 0.12), _ln(_dk(a, 0.6).withValues(alpha: 0.6), h * 0.008));
    c.drawArc(lens.deflate(r * 0.04), math.pi * 1.1, math.pi * 0.45, false, _ln(const Color(0xCCFFFFFF), h * 0.02));
    c.drawCircle(o.translate(r * 0.12, r * 0.1), h * 0.014, _fl(const Color(0xB3FFFFFF)));
  }

  /// A targeting reticle: broken rings of light, ticks, a crosshair, brackets at its corners, a target locked.
  void _reticle() {
    final o = _o, r = h * 0.54;
    c.drawCircle(o, r * 1.02, _rad(Rect.fromCircle(center: o, radius: r), [Color.lerp(s.face.first, a, 0.15)!.withValues(alpha: 0.9), s.face.last.withValues(alpha: 0.92)]));
    final box = Rect.fromCircle(center: o, radius: r * 0.98);
    for (var i = 0; i < 4; i++) {
      final arc = Path()..addArc(box, -math.pi / 4 + 0.22 + i * math.pi / 2, math.pi / 2 - 0.44);
      _neon(arc, a, h * 0.03);
    }
    for (var i = 0; i < 36; i++) {
      final t = i * math.pi / 18;
      final long = i % 3 == 0;
      c.drawLine(_at(o, t, r * (long ? 0.8 : 0.84)), _at(o, t, r * 0.9), _ln(a.withValues(alpha: long ? 0.9 : 0.55), h * (long ? 0.016 : 0.01)));
    }
    final mid = Rect.fromCircle(center: o, radius: r * 0.64);
    for (var i = 0; i < 20; i++) {
      c.drawArc(mid, i * math.pi / 10 + 0.05, math.pi / 10 - 0.1, false, _ln(a2.withValues(alpha: 0.7), h * 0.016, cap: StrokeCap.butt));
    }
    for (var i = 0; i < 4; i++) {
      final t = i * math.pi / 2;
      final line = Path()
        ..moveTo(_at(o, t, r * 0.16).dx, _at(o, t, r * 0.16).dy)
        ..lineTo(_at(o, t, r * 0.52).dx, _at(o, t, r * 0.52).dy);
      _neon(line, a2, h * 0.018);
    }
    _neon(_circ(o, r * 0.08), a2, h * 0.014);
    c.drawCircle(o, h * 0.018, _fl(_lt(a2, 0.6)));
    // Brackets at its corners.
    for (final (qx, qy) in [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)]) {
      final at = o.translate(qx * r * 0.95, qy * r * 0.95);
      final l = h * 0.15;
      _neon(_poly([at.translate(-qx * l, 0), at, at.translate(0, -qy * l)], close: false), a, h * 0.022);
    }
    // A target locked, and its readout.
    final lock = o.translate(r * 0.3, -r * 0.26);
    _neon(_ngon(lock, 4, h * 0.07), _lt(a2, 0.2), h * 0.014);
    c.drawCircle(lock, h * 0.016, _fl(_lt(a2, 0.6)));
    for (var i = 0; i < 3; i++) {
      c.drawRect(Rect.fromLTWH(o.dx + r * 0.2, o.dy + r * 0.28 + i * h * 0.05, h * (0.14 - i * 0.03), h * 0.02), _fl(a.withValues(alpha: 0.8 - i * 0.2)));
    }
  }

  /// A hazard tag: a steel plate pointed at its left, striped in warning, a triangle, a barcode, rivets.
  void _hazard() {
    final tag = _poly([Offset(h * 0.04, cy), Offset(h * 0.34, cy - h * 0.52), Offset(h * 1.36, cy - h * 0.52), Offset(h * 1.36, cy + h * 0.52), Offset(h * 0.34, cy + h * 0.52)]);
    _metal(tag, diagonal: true);
    final inner = _poly([Offset(h * 0.15, cy), Offset(h * 0.4, cy - h * 0.43), Offset(h * 1.28, cy - h * 0.43), Offset(h * 1.28, cy + h * 0.43), Offset(h * 0.4, cy + h * 0.43)]);
    recess(inner, inner.getBounds());
    c.save();
    c.clipPath(inner);
    // Stripes across its top.
    final band = Rect.fromLTRB(0, cy - h * 0.43, h * 1.4, cy - h * 0.12);
    c.drawRect(band, _fl(a));
    for (var x = -h * 0.4; x < h * 1.5; x += h * 0.2) {
      c.drawPath(_poly([Offset(x, band.bottom), Offset(x + h * 0.1, band.bottom), Offset(x + h * 0.1 + band.height, band.top), Offset(x + band.height, band.top)]), _fl(const Color(0xFF14120E)));
    }
    c.drawRect(Rect.fromLTRB(0, band.top, h * 1.4, band.top + band.height * 0.35), _fl(const Color(0x33FFFFFF)));
    c.drawLine(Offset(0, band.bottom), Offset(h * 1.4, band.bottom), _ln(const Color(0xCC000000), h * 0.02));
    c.restore();
    // A warning triangle.
    final tri = Path()
      ..moveTo(h * 0.56, cy - h * 0.04)
      ..lineTo(h * 0.76, cy + h * 0.33)
      ..lineTo(h * 0.36, cy + h * 0.33)
      ..close();
    c.drawPath(tri, glow(a.withValues(alpha: 0.6), h * 0.04));
    part(tri, _fl(a), stroke: h * 0.025);
    c.drawLine(Offset(h * 0.56, cy + h * 0.07), Offset(h * 0.56, cy + h * 0.2), _ln(const Color(0xFF14120E), h * 0.04));
    c.drawCircle(Offset(h * 0.56, cy + h * 0.27), h * 0.022, _fl(const Color(0xFF14120E)));
    // A barcode and its number.
    final rnd = math.Random(s.id.hashCode ^ 61);
    for (var x = h * 0.84; x < h * 1.22;) {
      final w = h * (0.008 + rnd.nextInt(3) * 0.008);
      c.drawRect(Rect.fromLTRB(x, cy - h * 0.04, x + w, cy + h * 0.22), _fl(_lt(a2, 0.4)));
      x += w + h * (0.01 + rnd.nextInt(2) * 0.01);
    }
    for (var i = 0; i < 6; i++) {
      c.drawRect(Rect.fromLTWH(h * 0.84 + i * h * 0.065, cy + h * 0.27, h * 0.045, h * 0.05), _fl(a2.withValues(alpha: 0.7)));
    }
    for (final (x, y) in [(0.42, -0.47), (1.31, -0.47), (1.31, 0.47), (0.42, 0.47)]) {
      c.drawCircle(Offset(h * x, cy + y * h), h * 0.03, _fl(_sigEdge));
      c.drawCircle(Offset(h * x, cy + y * h), h * 0.018, _fl(s.rim.first));
    }
  }

  /// A power cell: plasma in a glass tube, an arc running through it, coils round it, ridged caps and conduits.
  void _cell() {
    final o = _o, w = h * 0.2, top = cy - h * 0.4, bot = cy + h * 0.4;
    // Conduits from its caps into the plate.
    for (final q in [-1.0, 1.0]) {
      final pts = _curve(Offset(o.dx + w, cy + q * h * 0.44), Offset(o.dx + h * 0.42, cy + q * h * 0.5), Offset(h * 1.1, cy + q * h * 0.32), Offset(h * 1.42, cy + q * h * 0.3), 14);
      final pipe = _tube(pts, h * 0.1, h * 0.08);
      _solid(pipe, _lin(pipe.getBounds(), [s.rim[1], s.rim.last]), lit: false);
      c.drawPath(_poly(pts, close: false), _ln(a.withValues(alpha: 0.85), h * 0.016));
    }
    c.drawRect(Rect.fromLTRB(o.dx - w, top, o.dx + w, bot), glow(a.withValues(alpha: 0.7), h * 0.14));
    // The plasma.
    final tube = Rect.fromLTRB(o.dx - w, top, o.dx + w, bot);
    c.drawRect(tube, _lin(tube, [_dk(a, 0.55), a, _lt(a2, 0.45), a, _dk(a, 0.55)], begin: Alignment.centerLeft, end: Alignment.centerRight));
    c.save();
    c.clipRect(tube);
    for (final (k, ph) in [(0.7, 0.0), (0.5, 2.0)]) {
      final wave = Path();
      for (var i = 0; i <= 24; i++) {
        final y = top + (bot - top) * i / 24;
        final x = o.dx + math.sin(i / 24 * math.pi * 3 + ph) * w * k;
        i == 0 ? wave.moveTo(x, y) : wave.lineTo(x, y);
      }
      c.drawPath(wave, _ln(_lt(a2, 0.5).withValues(alpha: 0.5), h * 0.03));
    }
    final rnd = math.Random(s.id.hashCode ^ 67);
    final arc = Path()..moveTo(o.dx, top);
    for (var y = top + h * 0.06; y < bot; y += h * 0.06) {
      arc.lineTo(o.dx + (rnd.nextDouble() - 0.5) * w * 1.2, y);
    }
    arc.lineTo(o.dx, bot);
    c.drawPath(arc, glow(_Sig._white, h * 0.03)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.04);
    c.drawPath(arc, _ln(_Sig._white, h * 0.014));
    c.drawRect(Rect.fromLTRB(o.dx - w * 0.75, top, o.dx - w * 0.45, bot), _fl(const Color(0x4DFFFFFF)));
    c.restore();
    // Coils round it.
    for (var i = 0; i < 4; i++) {
      final y = top + h * 0.14 + i * h * 0.17;
      final ring = Rect.fromCenter(center: Offset(o.dx, y), width: w * 2 + h * 0.08, height: h * 0.08);
      c.drawArc(ring, 0, math.pi, false, _ln(_sigEdge, h * 0.05));
      c.drawArc(ring, 0, math.pi, false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.03
        ..shader = LinearGradient(colors: [s.rim[1], s.rim.first, s.rim.last]).createShader(ring));
    }
    // Rails at its sides, a charge meter on one.
    for (final q in [-1.0, 1.0]) {
      final rail = Path()..addRect(Rect.fromLTRB(o.dx + q * (w + h * 0.06) - h * 0.03, top, o.dx + q * (w + h * 0.06) + h * 0.03, bot));
      _metal(rail, m: s.frame, shade: false, lit: false);
    }
    for (var i = 0; i < 5; i++) {
      final lit = i < 4;
      final at = Offset(o.dx - w - h * 0.06, bot - h * 0.12 - i * h * 0.13);
      if (lit) c.drawCircle(at, h * 0.035, glow(a2, h * 0.03));
      c.drawRect(Rect.fromCenter(center: at, width: h * 0.035, height: h * 0.07), _fl(lit ? _lt(a2, 0.4) : s.face.last));
    }
    // Caps.
    for (final q in [-1.0, 1.0]) {
      final y = q < 0 ? top : bot;
      final cap = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(o.dx, y), width: w * 2 + h * 0.24, height: h * 0.16), Radius.circular(h * 0.04)));
      _metal(cap);
      for (var i = -2; i <= 2; i++) {
        c.drawLine(Offset(o.dx + i * h * 0.06, y - h * 0.06), Offset(o.dx + i * h * 0.06, y + h * 0.06), _ln(const Color(0x59000000), h * 0.014));
      }
      final nub = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(o.dx, y + q * h * 0.12), width: h * 0.14, height: h * 0.08), Radius.circular(h * 0.02)));
      _metal(nub, shade: false);
    }
  }

  /// A drone: a chrome sphere with one lit eye, swept fins, an antenna blinking, thrust glowing under it.
  void _drone() {
    final o = Offset(h * 0.7, cy - h * 0.04), r = h * 0.33;
    // Thrust.
    final jet = _poly([Offset(o.dx - h * 0.12, o.dy + r * 0.8), Offset(o.dx + h * 0.12, o.dy + r * 0.8), Offset(o.dx + h * 0.24, cy + h * 0.62), Offset(o.dx - h * 0.24, cy + h * 0.62)]);
    c.drawPath(jet, _lin(jet.getBounds(), [a2.withValues(alpha: 0.8), a2.withValues(alpha: 0)]));
    for (final (y, w) in [(0.46, 0.5), (0.56, 0.36)]) {
      c.drawOval(Rect.fromCenter(center: Offset(o.dx, cy + y * h), width: w * h, height: h * 0.07), _ln(a2.withValues(alpha: 0.7), h * 0.016));
    }
    // Fins.
    for (final q in [-1.0, 1.0]) {
      final fin = _poly([Offset(o.dx + h * 0.02, o.dy + q * r * 0.8), Offset(o.dx - h * 0.44, o.dy + q * r * 1.6), Offset(o.dx - h * 0.36, o.dy + q * r * 1.45), Offset(o.dx - h * 0.2, o.dy + q * r * 0.6)]);
      _metal(fin, m: s.frame, diagonal: true);
      c.drawLine(Offset(o.dx - h * 0.1, o.dy + q * r * 0.95), Offset(o.dx - h * 0.36, o.dy + q * r * 1.42), _ln(a.withValues(alpha: 0.9), h * 0.016));
    }
    final tail = _poly([Offset(o.dx - r * 0.8, o.dy - h * 0.05), Offset(o.dx - r * 1.75, o.dy - h * 0.1), Offset(o.dx - r * 1.65, o.dy + h * 0.06), Offset(o.dx - r * 0.8, o.dy + h * 0.06)]);
    _metal(tail, m: s.frame);
    // The antenna.
    c.drawLine(Offset(o.dx + h * 0.08, o.dy - r * 0.9), Offset(o.dx + h * 0.18, o.dy - r - h * 0.24), _ln(_sigEdge, h * 0.035));
    c.drawLine(Offset(o.dx + h * 0.08, o.dy - r * 0.9), Offset(o.dx + h * 0.18, o.dy - r - h * 0.24), _ln(s.rim[1], h * 0.018));
    c.drawCircle(Offset(o.dx + h * 0.18, o.dy - r - h * 0.24), h * 0.06, glow(a2, h * 0.04));
    c.drawCircle(Offset(o.dx + h * 0.18, o.dy - r - h * 0.24), h * 0.025, _fl(_lt(a2, 0.6)));
    // The sphere.
    final box = Rect.fromCircle(center: o, radius: r);
    _solid(_circ(o, r), _rad(box, [_lt(s.rim.first, 0.6), s.rim.first, s.rim[1], s.rim.last], center: const Alignment(-0.4, -0.5), radius: 1.1, stops: const [0, 0.25, 0.6, 1]));
    c.save();
    c.clipPath(_circ(o, r));
    c.drawOval(Rect.fromCenter(center: o, width: r * 2.1, height: r * 0.5), _ln(const Color(0x8C000000), h * 0.016));
    c.drawOval(Rect.fromCenter(center: o, width: r * 0.8, height: r * 2.1), _ln(const Color(0x66000000), h * 0.014));
    for (var i = 0; i < 5; i++) {
      c.drawCircle(Offset(o.dx - r * 0.75 + i * r * 0.16, o.dy + r * 0.22 + (i - 2).abs() * r * 0.02), h * 0.014, _fl(a.withValues(alpha: 0.9)));
    }
    c.restore();
    // Its eye.
    final eye = o.translate(r * 0.42, -r * 0.05);
    part(_circ(eye, r * 0.44), _fl(s.face.last), stroke: h * 0.03);
    c.drawCircle(eye, r * 0.42, _ln(s.rim[1], h * 0.014));
    c.drawCircle(eye, r * 0.36, glow(a, h * 0.06));
    c.drawCircle(eye, r * 0.26, _rad(Rect.fromCircle(center: eye, radius: r * 0.26), [_Sig._white, _lt(a2, 0.3), a]));
    c.drawCircle(eye.translate(-r * 0.1, -r * 0.1), r * 0.06, _fl(const Color(0xE6FFFFFF)));
  }

  /// A strand of DNA twisting across the room, its rungs lit, bright where they turn toward you.
  void _helix() {
    final p0 = Offset(h * 0.1, cy + h * 0.46), p1 = Offset(h * 1.3, cy - h * 0.46);
    final d = p1 - p0, len = d.distance, ang = math.atan2(d.dy, d.dx);
    specks(Rect.fromLTRB(h * 0.05, cy - h * 0.6, h * 1.3, cy + h * 0.6), 7, 71);
    _local(p0, ang, () {
      final amp = h * 0.22;
      const n = 72;
      final back = Path(), front = Path();
      final pts = <List<(Offset, double)>>[[], []];
      for (var i = 0; i <= n; i++) {
        final x = len * i / n, ph = math.pi * 2 * 2.1 * i / n;
        for (var sIdx = 0; sIdx < 2; sIdx++) {
          final q = sIdx == 0 ? 1.0 : -1.0;
          pts[sIdx].add((Offset(x, q * amp * math.sin(ph)), q * math.cos(ph)));
        }
      }
      for (var sIdx = 0; sIdx < 2; sIdx++) {
        for (var i = 0; i < n; i++) {
          final (p, z) = pts[sIdx][i];
          final (q, _) = pts[sIdx][i + 1];
          final into = z < 0 ? back : front;
          into
            ..moveTo(p.dx, p.dy)
            ..lineTo(q.dx, q.dy);
        }
      }
      c.drawPath(back, _ln(_dk(a, 0.35), h * 0.04));
      for (var i = 2; i < n; i += 4) {
        final p = pts[0][i].$1, q = pts[1][i].$1;
        final col = (i ~/ 4).isEven ? a : a2;
        c.drawLine(p, q, _ln(col.withValues(alpha: 0.85), h * 0.026));
        c.drawLine(p, q, _ln(_lt(col, 0.6).withValues(alpha: 0.7), h * 0.01));
      }
      _neon(front, a, h * 0.045);
      for (var sIdx = 0; sIdx < 2; sIdx++) {
        for (var i = 2; i < n; i += 4) {
          final (p, z) = pts[sIdx][i];
          c.drawCircle(p, h * (z > 0 ? 0.045 : 0.03), _fl(z > 0 ? _lt(a2, 0.5) : _dk(a, 0.3)));
        }
      }
    });
  }

  /// An isometric cube glitching: its colour split, slices of it shifted, pixels breaking off.
  void _cube() {
    final o = _o, r = h * 0.48;
    Offset v(int i) => i < 0 ? o : _at(o, -math.pi / 2 + i * math.pi / 3, r);
    void cube({bool lines = true}) {
      final top = _poly([v(0), v(1), v(-1), v(5)]), right = _poly([v(-1), v(1), v(2), v(3)]), left = _poly([v(5), v(-1), v(3), v(4)]);
      c.drawPath(top, _lin(top.getBounds(), [_lt(a, 0.45), _lt(a, 0.15)]));
      c.drawPath(left, _lin(left.getBounds(), [a, _dk(a, 0.35)]));
      c.drawPath(right, _lin(right.getBounds(), [_dk(a, 0.35), _dk(a, 0.65)]));
      if (!lines) return;
      for (final f in [1 / 3, 2 / 3]) {
        // Thirds across each face.
        for (final (p, q, u, w) in [(v(5), v(0), v(-1), v(1)), (v(0), v(1), v(5), v(-1)), (v(5), v(4), v(-1), v(3)), (v(5), v(-1), v(4), v(3)), (v(-1), v(3), v(1), v(2)), (v(-1), v(1), v(3), v(2))]) {
          c.drawLine(Offset.lerp(p, u, f)!, Offset.lerp(q, w, f)!, _ln(a2.withValues(alpha: 0.35), h * 0.01));
        }
      }
      for (final (i, j) in [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 0), (-1, 1), (-1, 3), (-1, 5)]) {
        c.drawLine(v(i), v(j), _ln(_lt(a2, 0.4), h * 0.018));
      }
    }

    final hex = _ngon(o, 6, r);
    c.drawPath(hex, glow(a.withValues(alpha: 0.6), h * 0.14));
    c.drawPath(hex.shift(Offset(-h * 0.055, 0)), _ln(const Color(0xB3FF2E6A), h * 0.03));
    c.drawPath(hex.shift(Offset(h * 0.055, 0)), _ln(const Color(0xB32EF0FF), h * 0.03));
    part(hex, _fl(_dk(a, 0.5)));
    cube();
    for (final (y0, y1, dx) in [(-0.3, -0.2, 0.09), (0.12, 0.18, -0.12), (0.3, 0.34, 0.07)]) {
      final band = Rect.fromLTRB(0, cy + y0 * h, h * 1.5, cy + y1 * h);
      c.save();
      c.clipRect(band);
      c.clipPath(hex.shift(Offset(dx * h, 0)));
      c.translate(dx * h, 0);
      cube(lines: false);
      c.drawRect(band.translate(-dx * h, 0), _fl(a2.withValues(alpha: 0.22)));
      c.restore();
    }
    final rnd = math.Random(s.id.hashCode ^ 73);
    for (var i = 0; i < 12; i++) {
      final k = h * (0.03 + rnd.nextDouble() * 0.05);
      final at = Offset(o.dx - r * (0.9 + rnd.nextDouble() * 0.6), o.dy + (rnd.nextDouble() - 0.5) * r * 1.6);
      c.drawRect(Rect.fromCenter(center: at, width: k, height: k), _fl((i.isEven ? a : a2).withValues(alpha: 0.4 + rnd.nextDouble() * 0.5)));
    }
  }

  /// A radar scope: a bezel, a dark screen with rings and a cross, the sweep, blips caught by it.
  void _radar() {
    final o = Offset(h * 0.7, cy - h * 0.02), r = h * 0.52;
    final mount = _poly([Offset(o.dx - h * 0.14, o.dy + r * 0.8), Offset(o.dx + h * 0.14, o.dy + r * 0.8), Offset(o.dx + h * 0.24, cy + h * 0.62), Offset(o.dx - h * 0.24, cy + h * 0.62)]);
    _metal(mount, m: s.frame);
    _metal(_circ(o, r), diagonal: true);
    for (var i = 0; i < 24; i++) {
      final t = i * math.pi / 12;
      c.drawLine(_at(o, t, r * 0.88), _at(o, t, r * 0.95), _ln(const Color(0x8C000000), h * 0.012));
    }
    final sr = r * 0.84;
    final screen = _circ(o, sr);
    part(screen, _rad(Rect.fromCircle(center: o, radius: sr), [Color.lerp(s.face.first, a, 0.35)!, Color.lerp(s.face.last, a, 0.1)!]), stroke: h * 0.03);
    c.save();
    c.clipPath(screen);
    for (final f in [0.33, 0.66]) {
      c.drawCircle(o, sr * f, _ln(a.withValues(alpha: 0.4), h * 0.01));
    }
    c.drawLine(o.translate(-sr, 0), o.translate(sr, 0), _ln(a.withValues(alpha: 0.35), h * 0.01));
    c.drawLine(o.translate(0, -sr), o.translate(0, sr), _ln(a.withValues(alpha: 0.35), h * 0.01));
    const sweep = -0.65;
    final wedge = Path()
      ..moveTo(o.dx, o.dy)
      ..arcTo(Rect.fromCircle(center: o, radius: sr), sweep - 1.5, 1.5, false)
      ..close();
    c.drawPath(wedge, Paint()
      ..shader = SweepGradient(startAngle: sweep - 1.5, endAngle: sweep, colors: [a.withValues(alpha: 0), a.withValues(alpha: 0.7)], tileMode: TileMode.clamp).createShader(Rect.fromCircle(center: o, radius: sr)));
    _neon(Path()
      ..moveTo(o.dx, o.dy)
      ..lineTo(_at(o, sweep, sr).dx, _at(o, sweep, sr).dy), _lt(a2, 0.2), h * 0.018);
    for (final (t, f, fresh) in [(-0.95, 0.6, true), (-2.2, 0.4, false), (0.9, 0.7, false), (2.6, 0.25, false)]) {
      final b = _at(o, t, sr * f);
      c.drawCircle(b, h * (fresh ? 0.07 : 0.045), glow(a2.withValues(alpha: fresh ? 1 : 0.5), h * 0.04));
      c.drawCircle(b, h * 0.022, _fl(_lt(a2, fresh ? 0.6 : 0.2)));
      if (fresh) c.drawCircle(b, h * 0.09, _ln(a2.withValues(alpha: 0.6), h * 0.01));
    }
    c.drawArc(Rect.fromCircle(center: o, radius: sr * 0.92), math.pi * 1.05, math.pi * 0.5, false, _ln(const Color(0x40FFFFFF), h * 0.04));
    c.restore();
    c.drawCircle(o, h * 0.03, _fl(_lt(a2, 0.5)));
  }

  /// A gear [r] across at [ctr], [teeth] of them, turned by [rot], its spokes cut through.
  Path _gearAt(Offset ctr, double r, int teeth, {double rot = 0, int holes = 5}) {
    final pts = <Offset>[];
    for (var j = 0; j < teeth; j++) {
      final t0 = rot + j * math.pi * 2 / teeth;
      for (final (f, outer) in [(0.0, false), (0.28, true), (0.55, true), (0.83, false)]) {
        pts.add(_at(ctr, t0 + f * math.pi * 2 / teeth, outer ? r : r * 0.8));
      }
    }
    var g = _poly(pts);
    for (var i = 0; i < holes; i++) {
      g = Path.combine(PathOperation.difference, g, _circ(_at(ctr, rot + i * math.pi * 2 / holes, r * 0.5), r * 0.16));
    }
    return Path.combine(PathOperation.difference, g, _circ(ctr, r * 0.18));
  }

  /// Three gears meshed, the largest with a core glowing at its hub.
  void _gears() {
    final big = Offset(h * 0.6, cy + h * 0.08), small = Offset(h * 1.1, cy - h * 0.3), tiny = Offset(h * 0.24, cy - h * 0.34);
    for (final (ctr, r, n, m, rot, holes) in [(tiny, 0.17, 7, s.frame, 0.2, 0), (small, 0.26, 9, s.frame, 0.1, 4), (big, 0.42, 13, s.rim, 0.0, 5)]) {
      final g = _gearAt(ctr, r * h, n, rot: rot, holes: holes);
      _metal(g, m: m, diagonal: true);
      c.drawCircle(ctr, r * h * 0.68, _ln(const Color(0x4D000000), h * 0.014));
      c.drawCircle(ctr, r * h * 0.3, _ln(const Color(0x8C000000), h * 0.016));
      if (holes == 0) {
        c.drawCircle(ctr, h * 0.035, _fl(_sigEdge));
        c.drawCircle(ctr, h * 0.022, _fl(s.rim.first));
      }
    }
    c.drawCircle(small, h * 0.05, _fl(_sigEdge));
    c.drawCircle(small, h * 0.035, _fl(_lt(a2, 0.2)));
    c.drawCircle(big, h * 0.14, glow(a, h * 0.08));
    c.drawCircle(big, h * 0.075, _rad(Rect.fromCircle(center: big, radius: h * 0.075), [_Sig._white, _lt(a2, 0.2), a]));
    for (var i = 0; i < 3; i++) {
      c.drawArc(Rect.fromCircle(center: big, radius: h * 0.11), i * math.pi * 2 / 3 + 0.3, 1.4, false, _ln(a2, h * 0.016));
    }
  }
}
