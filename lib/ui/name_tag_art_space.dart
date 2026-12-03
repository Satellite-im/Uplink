part of 'name_tags.dart';

/// The space artifacts: a comet, a rocket's engine firing, a ring station, a constellation on a star chart, a wormhole,
/// an armillary sphere, a pulsar, an asteroid veined with ore, a spiral galaxy, a radio dish and a star gate.
extension _Space on _Sig {
  /// A comet: a blazing head, a curved tail of dust and a straight one of light streaming behind it.
  void _comet() {
    final head = Offset(h * 1.02, cy - h * 0.14);
    // The dust tail, broad and curving.
    final dust = Path()
      ..moveTo(head.dx, head.dy - h * 0.12)
      ..quadraticBezierTo(h * 0.5, cy - h * 0.2, -h * 0.05, cy + h * 0.05)
      ..lineTo(-h * 0.05, cy + h * 0.38)
      ..quadraticBezierTo(h * 0.55, cy + h * 0.3, head.dx, head.dy + h * 0.12)
      ..close();
    final tr = Rect.fromLTRB(-h * 0.05, cy - h * 0.3, head.dx, cy + h * 0.4);
    c.drawPath(dust, glow(a2.withValues(alpha: 0.5), h * 0.08));
    c.drawPath(dust, _lin(tr, [_a3.withValues(alpha: 0), _a3.withValues(alpha: 0.45), a.withValues(alpha: 0.7), _lt(a2, 0.3).withValues(alpha: 0.95)], begin: Alignment.centerLeft, end: Alignment.centerRight, stops: const [0, 0.4, 0.75, 1]));
    // Streaks of the ion tail.
    for (var i = 0; i < 5; i++) {
      final end = Offset(-h * 0.05, cy - h * 0.32 + i * h * 0.07);
      final pts = _curve(head, Offset.lerp(head, end, 0.3)!.translate(0, -h * 0.02), Offset.lerp(head, end, 0.7)!, end, 12);
      final streak = _tube(pts, h * (0.07 - i * 0.008), h * 0.004);
      c.drawPath(streak, _lin(tr, [a.withValues(alpha: 0), a.withValues(alpha: 0.8), _lt(a, 0.6)], begin: Alignment.centerLeft, end: Alignment.centerRight));
    }
    final rnd = math.Random(s.id.hashCode ^ 79);
    for (var i = 0; i < 14; i++) {
      final f = rnd.nextDouble();
      final at = Offset(head.dx - f * h * 1.0, head.dy + f * h * 0.3 + (rnd.nextDouble() - 0.5) * h * 0.4 * f);
      c.drawCircle(at, h * (0.008 + rnd.nextDouble() * 0.02) * (1 - f * 0.5), _fl(_lt(a2, 0.5).withValues(alpha: 1 - f * 0.7)));
    }
    // The coma and the head.
    c.drawCircle(head, h * 0.3, glow(a2.withValues(alpha: 0.65), h * 0.15));
    c.drawCircle(head, h * 0.16, glow(_lt(a2, 0.5), h * 0.08));
    c.drawCircle(head, h * 0.085, _rad(Rect.fromCircle(center: head, radius: h * 0.085), [_Sig._white, _lt(a2, 0.5), a2]));
    c.drawPath(_sparkle(head, h * 0.3), _fl(const Color(0xCCFFFFFF)));
  }

  /// A rocket's engine firing to the left: its housing, a flared bell glowing hot, a plume with shock diamonds.
  void _thruster() {
    // The plume.
    final plume = Path()
      ..moveTo(h * 0.5, cy - h * 0.36)
      ..quadraticBezierTo(h * 0.2, cy - h * 0.3, -h * 0.08, cy - h * 0.1)
      ..lineTo(-h * 0.08, cy + h * 0.1)
      ..quadraticBezierTo(h * 0.2, cy + h * 0.3, h * 0.5, cy + h * 0.36)
      ..close();
    final pr = Rect.fromLTRB(-h * 0.08, cy - h * 0.36, h * 0.5, cy + h * 0.36);
    c.drawPath(plume, glow(a.withValues(alpha: 0.75), h * 0.12));
    c.drawPath(plume, _lin(pr, [a.withValues(alpha: 0), a.withValues(alpha: 0.85), a2], begin: Alignment.centerLeft, end: Alignment.centerRight, stops: const [0, 0.55, 1]));
    final core = Path()
      ..moveTo(h * 0.5, cy - h * 0.2)
      ..quadraticBezierTo(h * 0.25, cy - h * 0.14, h * 0.02, cy)
      ..quadraticBezierTo(h * 0.25, cy + h * 0.14, h * 0.5, cy + h * 0.2)
      ..close();
    c.drawPath(core, _lin(pr, [_lt(a2, 0.3).withValues(alpha: 0), _lt(a2, 0.5), _Sig._white], begin: Alignment.centerLeft, end: Alignment.centerRight));
    for (final (x, k, al) in [(0.37, 0.17, 1.0), (0.22, 0.13, 0.75), (0.09, 0.09, 0.5)]) {
      final dia = _poly([Offset(h * (x - 0.05), cy), Offset(h * x, cy - h * k / 2), Offset(h * (x + 0.05), cy), Offset(h * x, cy + h * k / 2)]);
      c.drawPath(dia, glow(_Sig._white.withValues(alpha: al), h * 0.03));
      c.drawPath(dia, _fl(_Sig._white.withValues(alpha: al)));
    }
    // The bell, hot at its lip.
    final bell = Path()
      ..moveTo(h * 0.88, cy - h * 0.17)
      ..quadraticBezierTo(h * 0.66, cy - h * 0.2, h * 0.48, cy - h * 0.42)
      ..lineTo(h * 0.48, cy + h * 0.42)
      ..quadraticBezierTo(h * 0.66, cy + h * 0.2, h * 0.88, cy + h * 0.17)
      ..close();
    final br = bell.getBounds();
    _solid(bell, _lin(br, [Color.lerp(s.rim.last, a, 0.75)!, s.rim.last, s.rim[1], s.rim.first], begin: Alignment.centerLeft, end: Alignment.centerRight, stops: const [0, 0.3, 0.7, 1]));
    c.save();
    c.clipPath(bell);
    for (var x = 0.54; x < 0.88; x += 0.07) {
      c.drawLine(Offset(h * x, cy - h * 0.5), Offset(h * x, cy + h * 0.5), _ln(const Color(0x40000000), h * 0.012));
    }
    c.drawRect(Rect.fromLTRB(br.left, br.top, br.right, cy - h * 0.12), _lin(Rect.fromLTRB(br.left, br.top, br.right, cy - h * 0.12), [const Color(0x40FFFFFF), const Color(0x00FFFFFF)]));
    c.restore();
    final mouth = Rect.fromCenter(center: Offset(h * 0.48, cy), width: h * 0.12, height: h * 0.84);
    c.drawOval(mouth, _rad(mouth, [_Sig._white, _lt(a2, 0.3), a, _dk(a, 0.3)]));
    c.drawOval(mouth, _ln(Color.lerp(a, const Color(0xFFFFB13D), 0.5)!, h * 0.03));
    // The housing it hangs from.
    final housing = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(h * 0.84, cy - h * 0.34, h * 1.38, cy + h * 0.34), Radius.circular(h * 0.06)));
    _metal(housing);
    for (final x in [0.96, 1.08, 1.2]) {
      c.drawLine(Offset(h * x, cy - h * 0.32), Offset(h * x, cy + h * 0.32), _ln(const Color(0x59000000), h * 0.016));
    }
    for (final q in [-1.0, 1.0]) {
      final fin = _poly([Offset(h * 0.98, cy + q * h * 0.33), Offset(h * 0.8, cy + q * h * 0.6), Offset(h * 0.94, cy + q * h * 0.6), Offset(h * 1.24, cy + q * h * 0.33)]);
      _metal(fin, m: s.frame, diagonal: true);
      c.drawLine(Offset(h * 1.0, cy + q * h * 0.38), Offset(h * 0.88, cy + q * h * 0.56), _ln(a.withValues(alpha: 0.9), h * 0.016));
    }
    for (final y in [-0.24, 0.24]) {
      c.drawCircle(Offset(h * 0.9, cy + y * h), h * 0.03, _fl(_sigEdge));
      c.drawCircle(Offset(h * 0.9, cy + y * h), h * 0.018, _fl(s.rim.first));
    }
    c.drawRect(Rect.fromLTRB(h * 1.0, cy - h * 0.06, h * 1.3, cy + h * 0.06), _fl(s.face.last));
    for (var i = 0; i < 4; i++) {
      c.drawRect(Rect.fromLTWH(h * (1.02 + i * 0.07), cy - h * 0.035, h * 0.05, h * 0.07), _fl(i < 3 ? _lt(a2, 0.3) : a.withValues(alpha: 0.4)));
    }
  }

  /// A ring station: a wheel of lit windows turning on spokes round a hub, a spindle through it with panels and lights.
  void _station() {
    final o = _o;
    const tilt = -0.18;
    void ring(bool back) {
      _local(o, tilt, () {
        c.save();
        c.clipRect(back ? Rect.fromLTRB(-h * 2, -h * 2, h * 2, 0) : Rect.fromLTRB(-h * 2, 0, h * 2, h * 2));
        final ov = Rect.fromCenter(center: Offset.zero, width: h * 1.2, height: h * 0.48);
        c.drawOval(ov, _ln(_sigEdge, h * 0.17));
        c.drawOval(ov, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.12
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: back ? [s.rim.last, s.rim[1]] : [s.rim.first, s.rim[1], s.rim.last]).createShader(ov.inflate(h * 0.06)));
        c.drawOval(ov.inflate(h * 0.035), _ln(const Color(0x59000000), h * 0.01));
        for (var i = 0; i < 28; i++) {
          final t = i * math.pi * 2 / 28;
          final p = Offset(math.cos(t) * ov.width / 2, math.sin(t) * ov.height / 2);
          c.drawCircle(p, h * 0.016, _fl((i % 4 == 0 ? a2 : _lt(a, 0.3)).withValues(alpha: back ? 0.6 : 1)));
        }
        if (!back) c.drawArc(ov.inflate(-h * 0.03), math.pi * 0.15, math.pi * 0.7, false, _ln(const Color(0x59FFFFFF), h * 0.012));
        c.restore();
      });
    }

    c.drawCircle(o, h * 0.55, glow(a.withValues(alpha: 0.3), h * 0.2));
    ring(true);
    _local(o, tilt, () {
      for (var i = 0; i < 4; i++) {
        final t = math.pi / 4 + i * math.pi / 2;
        c.drawLine(Offset.zero, Offset(math.cos(t) * h * 0.6, math.sin(t) * h * 0.24), _ln(_sigEdge, h * 0.045));
        c.drawLine(Offset.zero, Offset(math.cos(t) * h * 0.6, math.sin(t) * h * 0.24), _ln(s.rim[1], h * 0.022));
      }
    });
    // The spindle, its modules, panels at its top, lights at its ends.
    final top = _turned(Offset(0, -h * 0.58), tilt) + o, bot = _turned(Offset(0, h * 0.58), tilt) + o;
    _local(o, tilt, () {
      for (final q in [-1.0, 1.0]) {
        final panel = Rect.fromLTRB(q < 0 ? -h * 0.42 : h * 0.06, -h * 0.5, q < 0 ? -h * 0.06 : h * 0.42, -h * 0.38);
        part(Path()..addRect(panel), _lin(panel, [_lt(s.face.first, 0.15), s.face.last]), stroke: h * 0.018);
        for (var x = panel.left + h * 0.06; x < panel.right; x += h * 0.06) {
          c.drawLine(Offset(x, panel.top), Offset(x, panel.bottom), _ln(a.withValues(alpha: 0.7), h * 0.008));
        }
      }
      final spindle = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(-h * 0.06, -h * 0.58, h * 0.06, h * 0.58), Radius.circular(h * 0.04)));
      part(spindle, _lin(spindle.getBounds(), [s.rim.last, s.rim.first, s.rim[1], s.rim.last], begin: Alignment.centerLeft, end: Alignment.centerRight));
      for (final y in [-0.24, 0.24]) {
        final mod = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, y * h), width: h * 0.2, height: h * 0.14), Radius.circular(h * 0.03)));
        part(mod, _lin(mod.getBounds(), [s.rim.last, s.rim.first, s.rim[1], s.rim.last], begin: Alignment.centerLeft, end: Alignment.centerRight), stroke: h * 0.022);
        c.drawLine(Offset(-h * 0.1, y * h), Offset(h * 0.1, y * h), _ln(a.withValues(alpha: 0.8), h * 0.012));
      }
    });
    for (final (p, col) in [(top, a2), (bot, a)]) {
      c.drawCircle(p, h * 0.05, glow(col, h * 0.04));
      c.drawCircle(p, h * 0.02, _fl(_lt(col, 0.6)));
    }
    // The hub.
    _metal(_circ(o, h * 0.12), shade: false);
    c.drawCircle(o, h * 0.07, glow(a, h * 0.04));
    c.drawCircle(o, h * 0.045, _fl(_lt(a2, 0.5)));
    ring(false);
  }

  /// A constellation drawn on a round star chart: its stars joined, the brightest flaring.
  void _constellation() {
    final o = _o, r = h * 0.56;
    final box = Rect.fromCircle(center: o, radius: r);
    c.drawCircle(o, r, _rad(box, [Color.lerp(s.face.first, a, 0.2)!.withValues(alpha: 0.95), s.face.last.withValues(alpha: 0.97)]));
    c.save();
    c.clipPath(_circ(o, r));
    c.drawCircle(o.translate(-r * 0.3, r * 0.2), r * 0.7, glow(a.withValues(alpha: 0.3), h * 0.2));
    c.drawCircle(o.translate(r * 0.35, -r * 0.3), r * 0.5, glow(_a3.withValues(alpha: 0.25), h * 0.18));
    for (final f in [0.36, 0.7]) {
      c.drawCircle(o, r * f, _ln(a.withValues(alpha: 0.22), h * 0.01));
    }
    for (var i = 0; i < 6; i++) {
      final t = i * math.pi / 6;
      c.drawLine(_at(o, t, r), _at(o, t + math.pi, r), _ln(a.withValues(alpha: 0.14), h * 0.008));
    }
    specks(box.deflate(r * 0.1), 10, 83);
    c.restore();
    c.drawCircle(o, r, _ln(a.withValues(alpha: 0.85), h * 0.025));
    for (var i = 0; i < 48; i++) {
      final t = i * math.pi / 24;
      c.drawLine(_at(o, t, r * (i % 4 == 0 ? 0.88 : 0.93)), _at(o, t, r * 0.98), _ln(a.withValues(alpha: 0.6), h * 0.008));
    }
    final stars = [for (final (x, y) in [(-0.62, 0.2), (-0.3, -0.1), (0.0, 0.12), (0.28, -0.34), (0.58, -0.1), (0.22, 0.44), (-0.16, 0.52)]) o.translate(x * r, y * r)];
    final lines = Path();
    for (final (i, j) in [(0, 1), (1, 2), (2, 3), (3, 4), (2, 5), (5, 6), (6, 2)]) {
      lines
        ..moveTo(stars[i].dx, stars[i].dy)
        ..lineTo(stars[j].dx, stars[j].dy);
    }
    _neon(lines, a2.withValues(alpha: 0.8), h * 0.014);
    for (final (i, st) in stars.indexed) {
      final big = i == 3;
      c.drawCircle(st, h * (big ? 0.12 : 0.06), glow(a2.withValues(alpha: 0.9), h * (big ? 0.07 : 0.04)));
      c.drawCircle(st, h * (big ? 0.035 : 0.022), _fl(_Sig._white));
      if (big) {
        c.drawPath(_sparkle(st, h * 0.2), _fl(_lt(a2, 0.6)));
        c.drawLine(st.translate(-h * 0.28, 0), st.translate(h * 0.28, 0), _ln(_lt(a2, 0.5).withValues(alpha: 0.6), h * 0.008));
        c.drawLine(st.translate(0, -h * 0.28), st.translate(0, h * 0.28), _ln(_lt(a2, 0.5).withValues(alpha: 0.6), h * 0.008));
      }
    }
  }

  /// A wormhole: rings falling away into it, arms of light spiralling in, a black throat with a blazing rim.
  void _wormhole() {
    final o = _o, r = h * 0.56;
    c.drawCircle(o, r, _rad(Rect.fromCircle(center: o, radius: r), [const Color(0xFF000000), s.face.last.withValues(alpha: 0.95), s.face.last.withValues(alpha: 0)], stops: const [0, 0.75, 1]));
    c.drawCircle(o, r * 0.95, glow(a.withValues(alpha: 0.35), h * 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.08);
    for (var i = 0; i < 8; i++) {
      final t = i / 8;
      final ctr = o.translate(h * 0.12 * t, -h * 0.03 * t);
      final rx = r * (0.95 - 0.8 * t);
      c.drawOval(Rect.fromCenter(center: ctr, width: rx * 2, height: rx * 1.84), _ln((i.isEven ? a : a2).withValues(alpha: 0.25 + t * 0.6), h * (0.03 - t * 0.02)));
    }
    final throat = o.translate(h * 0.12, -h * 0.03);
    for (var k = 0; k < 3; k++) {
      final pts = <Offset>[];
      for (var i = 0; i <= 30; i++) {
        final u = i / 30;
        final rr = r * 0.95 * math.pow(1 - u, 1.15) + r * 0.12 * u;
        final ctr = Offset.lerp(o, throat, u)!;
        pts.add(_at(ctr, k * math.pi * 2 / 3 + u * 4.2, rr));
      }
      final arm = _tube(pts, h * 0.08, h * 0.008);
      c.drawPath(arm, glow(a2.withValues(alpha: 0.6), h * 0.04));
      c.drawPath(arm, _fl(_lt(a2, 0.35).withValues(alpha: 0.8)));
    }
    c.drawCircle(throat, r * 0.2, glow(_lt(a2, 0.4), h * 0.06));
    c.drawCircle(throat, r * 0.16, _fl(const Color(0xFF000000)));
    c.drawCircle(throat, r * 0.17, _ln(_lt(a2, 0.6), h * 0.022));
    c.drawCircle(throat.translate(-r * 0.06, -r * 0.06), h * 0.012, _fl(const Color(0xCCFFFFFF)));
  }

  /// An armillary sphere: brass rings round a glowing sun, ticked, a planet bead on the tilted one, a pointer, a stand.
  void _astrolabe() {
    final o = Offset(h * 0.7, cy - h * 0.04), r = h * 0.48;
    // Its stand.
    _metal(Path()..addRect(Rect.fromLTRB(o.dx - h * 0.04, o.dy + r, o.dx + h * 0.04, cy + h * 0.52)), shade: false);
    final foot = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(o.dx - h * 0.26, cy + h * 0.5, o.dx + h * 0.26, cy + h * 0.6), Radius.circular(h * 0.04)));
    _metal(foot);
    c.drawCircle(o, r * 0.4, glow(a.withValues(alpha: 0.7), h * 0.14));
    void band(double w, double hh, double rot, {double thick = 0.05, int ticks = 24}) {
      _local(o, rot, () {
        final ov = Rect.fromCenter(center: Offset.zero, width: w, height: hh);
        c.drawOval(ov, _ln(_sigEdge, h * (thick + 0.03)));
        c.drawOval(ov, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * thick
          ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_lt(s.rim.first, 0.4), s.rim.first, s.rim[1], s.rim.last]).createShader(ov.inflate(h * 0.05)));
        for (var i = 0; i < ticks; i++) {
          final t = i * math.pi * 2 / ticks;
          final p = Offset(math.cos(t) * w / 2, math.sin(t) * hh / 2);
          c.drawCircle(p, h * 0.008, _fl(const Color(0x99000000)));
        }
      });
    }

    band(r * 2 * 0.3, r * 2, 0, thick: 0.04, ticks: 12);
    band(r * 2, r * 2 * 0.3, 0, thick: 0.04, ticks: 18);
    // The sun.
    final sun = Rect.fromCircle(center: o, radius: r * 0.22);
    for (var i = 0; i < 12; i++) {
      final t = i * math.pi / 6;
      c.drawLine(_at(o, t, r * 0.26), _at(o, t, r * (i.isEven ? 0.4 : 0.34)), _ln(a2.withValues(alpha: 0.8), h * 0.014));
    }
    part(_circ(o, r * 0.22), _rad(sun, [_Sig._white, _lt(a2, 0.2), a, _dk(a, 0.3)], center: const Alignment(-0.3, -0.3)), stroke: h * 0.02);
    band(r * 2, r * 2 * 0.36, -0.42, thick: 0.05, ticks: 24);
    // The planet on that ring, and the outer ring and its knobs.
    final pl = o + _turned(Offset(math.cos(0.9) * r, math.sin(0.9) * r * 0.36), -0.42);
    _halo(pl, h * 0.07, a2, 0.8);
    part(_circ(pl, h * 0.045), _rad(Rect.fromCircle(center: pl, radius: h * 0.045), [_lt(a2, 0.6), a2, _dk(a2, 0.4)], center: const Alignment(-0.3, -0.3)), stroke: h * 0.015);
    final outer = Rect.fromCircle(center: o, radius: r);
    c.drawOval(outer, _ln(_sigEdge, h * 0.1));
    c.drawOval(outer, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.07
      ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_lt(s.rim.first, 0.5), s.rim.first, s.rim[1], s.rim.last, s.rim[1]]).createShader(outer.inflate(h * 0.05)));
    for (var i = 0; i < 36; i++) {
      final t = i * math.pi / 18;
      c.drawLine(_at(o, t, r - h * 0.03), _at(o, t, r + h * (i % 3 == 0 ? 0.03 : 0.0)), _ln(const Color(0x8C000000), h * 0.008));
    }
    for (var i = 0; i < 4; i++) {
      _metal(_circ(_at(o, i * math.pi / 2, r), h * 0.045), shade: false, lit: false);
    }
    final tip = _at(o, -0.95, r * 0.9);
    c.drawLine(o, tip, _ln(_sigEdge, h * 0.035));
    c.drawLine(o, tip, _ln(_lt(s.rim.first, 0.3), h * 0.016));
    c.drawPath(_poly([tip, _at(tip, -0.95 + 2.6, h * 0.08), _at(tip, -0.95 - 2.6, h * 0.08)]), _fl(_lt(s.rim.first, 0.3)));
  }

  // The pulsar's star and the line its beams follow.
  Offset get _pz => Offset(h * 0.72, cy - h * 0.02);
  static const _beam = -2.25;

  /// The pulsar's beams, behind the plate: one sweeping up and back, its twin down under the plate.
  void _pulsarBeams() {
    for (final t in [_beam, _beam + math.pi]) {
      final far = _at(_pz, t, h * 1.15);
      final n = Offset(-math.sin(t), math.cos(t));
      final cone = _poly([_pz + n * h * 0.02, far + n * h * 0.2, far - n * h * 0.2, _pz - n * h * 0.02]);
      final paint = Paint()
        ..shader = ui.Gradient.linear(_pz, far, [a2.withValues(alpha: 0.9), a.withValues(alpha: 0.45), a.withValues(alpha: 0)], const [0, 0.5, 1]);
      c.drawPath(cone, glow(a.withValues(alpha: 0.5), h * 0.08));
      c.drawPath(cone, paint);
      c.drawLine(_pz, Offset.lerp(_pz, far, 0.75)!, Paint()
        ..strokeWidth = h * 0.025
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(_pz, Offset.lerp(_pz, far, 0.75)!, [_Sig._white, _Sig._white.withValues(alpha: 0)]));
    }
  }

  /// A pulsar: a white-hot star, the loops of its field, a ring round its middle.
  void _pulsar() {
    final o = _pz;
    for (final k in [0.22, 0.34, 0.46]) {
      for (final q in [-1.0, 1.0]) {
        _local(o, _beam, () {
          final ov = Rect.fromCenter(center: Offset(0, q * k * h * 0.55), width: k * h * 2.1, height: k * h * 1.1);
          c.drawOval(ov, _ln(a.withValues(alpha: 0.55 - k * 0.6), h * 0.014));
        });
      }
    }
    _local(o, _beam + math.pi / 2, () {
      final ov = Rect.fromCenter(center: Offset.zero, width: h * 0.62, height: h * 0.16);
      _neon(Path()..addOval(ov), a2.withValues(alpha: 0.8), h * 0.016);
    });
    c.drawCircle(o, h * 0.3, glow(a.withValues(alpha: 0.8), h * 0.14));
    c.drawCircle(o, h * 0.15, glow(_lt(a2, 0.4), h * 0.07));
    c.drawCircle(o, h * 0.075, _fl(_Sig._white));
    c.drawPath(_sparkle(o, h * 0.34), _fl(const Color(0xD9FFFFFF)));
    for (final t in [0.0, math.pi / 2]) {
      c.drawLine(_at(o, t, -h * 0.5), _at(o, t, h * 0.5), _ln(_lt(a2, 0.6).withValues(alpha: 0.45), h * 0.008));
    }
  }

  /// An asteroid: pitted rock lit from above, veins of glowing ore through it, crystals breaking out, debris round it.
  void _asteroid() {
    final o = Offset(h * 0.68, cy + h * 0.02), r = h * 0.46;
    final rnd = math.Random(s.id.hashCode ^ 89);
    // Debris.
    for (var i = 0; i < 5; i++) {
      final at = _at(o, 2.0 + i * 0.55 + rnd.nextDouble() * 0.3, r * (1.15 + rnd.nextDouble() * 0.3));
      final bit = _ngon(at, 5, h * (0.025 + rnd.nextDouble() * 0.03), rot: rnd.nextDouble() * 3);
      part(bit, _fl(s.rim[1]), stroke: h * 0.012);
    }
    final pts = <Offset>[];
    for (var i = 0; i < 16; i++) {
      pts.add(_at(o, i * math.pi * 2 / 16, r * (0.84 + rnd.nextDouble() * 0.16)));
    }
    final rock = Path()..moveTo((pts[0].dx + pts[1].dx) / 2, (pts[0].dy + pts[1].dy) / 2);
    for (var i = 1; i <= 16; i++) {
      final p = pts[i % 16], q = pts[(i + 1) % 16];
      rock.quadraticBezierTo(p.dx, p.dy, (p.dx + q.dx) / 2, (p.dy + q.dy) / 2);
    }
    rock.close();
    // Crystals breaking out of its top right, behind its edge.
    for (final (ang, len, w) in [(-0.85, 0.42, 0.11), (-0.5, 0.34, 0.09), (-1.2, 0.3, 0.08)]) {
      _local(_at(o, ang, r * 0.6), ang, () {
        final l = len * h, ww = w * h;
        final cr = _poly([Offset(0, -ww), Offset(l * 0.8, -ww), Offset(l, 0), Offset(l * 0.8, ww), Offset(0, ww)]);
        c.drawPath(cr, glow(a.withValues(alpha: 0.7), h * 0.06));
        part(cr, _lin(Rect.fromLTRB(0, -ww, l, ww), [_lt(a2, 0.5), a, _dk(a, 0.4)]), stroke: h * 0.018);
        c.drawLine(Offset(0, 0), Offset(l, 0), _ln(_lt(a2, 0.6).withValues(alpha: 0.7), h * 0.01));
      });
    }
    final rr = Rect.fromCircle(center: o, radius: r);
    _solid(rock, _rad(rr, [_lt(s.rim[1], 0.25), s.rim[1], s.rim.last, Color.lerp(s.rim.last, _Sig._black, 0.5)!], center: const Alignment(-0.45, -0.5), radius: 1.1, stops: const [0, 0.35, 0.75, 1]), lit: false);
    c.save();
    c.clipPath(rock);
    for (var i = 0; i < 6; i++) {
      final at = Offset(o.dx + (rnd.nextDouble() - 0.5) * r * 1.3, o.dy + (rnd.nextDouble() - 0.5) * r * 1.3);
      final k = h * (0.05 + rnd.nextDouble() * 0.07);
      final cr = Rect.fromCenter(center: at, width: k * 2, height: k * 1.6);
      c.drawOval(cr, _fl(const Color(0x40000000)));
      c.drawArc(cr, math.pi * 0.1, math.pi * 0.8, false, _ln(_lt(s.rim[1], 0.35).withValues(alpha: 0.7), h * 0.014));
      c.drawArc(cr, math.pi * 1.1, math.pi * 0.8, false, _ln(const Color(0x8C000000), h * 0.014));
    }
    for (var v = 0; v < 3; v++) {
      final vein = Path();
      var p = _at(o, rnd.nextDouble() * math.pi * 2, r * 0.95);
      vein.moveTo(p.dx, p.dy);
      final to = Offset.lerp(o, _at(o, rnd.nextDouble() * math.pi * 2, r), 0.6)!;
      for (var i = 1; i <= 6; i++) {
        p = Offset.lerp(p, to, i / 6)! + Offset((rnd.nextDouble() - 0.5) * h * 0.1, (rnd.nextDouble() - 0.5) * h * 0.1);
        vein.lineTo(p.dx, p.dy);
      }
      _neon(vein, a, h * 0.02);
    }
    c.restore();
    c.drawPath(rock, glow(a2.withValues(alpha: 0.5), h * 0.02)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.02);
  }

  /// A spiral galaxy, tilted: a bright core, two arms of stars, dust between them.
  void _galaxy() {
    final o = _o;
    const tilt = -0.32, squash = 0.5;
    Offset place(Offset p) => o + _turned(Offset(p.dx, p.dy * squash), tilt);
    _local(o, tilt, () {
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: h * 1.3, height: h * 1.3 * squash), glow(a.withValues(alpha: 0.35), h * 0.18));
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: h * 0.8, height: h * 0.8 * squash), glow(a2.withValues(alpha: 0.35), h * 0.1));
    });
    final rnd = math.Random(s.id.hashCode ^ 97);
    for (final arm in [0.0, math.pi]) {
      final lane = Path();
      for (var i = 0; i <= 30; i++) {
        final u = i / 30;
        final p = place(Offset(math.cos(arm + u * 3.4 + 0.25), math.sin(arm + u * 3.4 + 0.25)) * h * (0.06 + 0.52 * u));
        i == 0 ? lane.moveTo(p.dx, p.dy) : lane.lineTo(p.dx, p.dy);
      }
      c.drawPath(lane, glow(a.withValues(alpha: 0.45), h * 0.06)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.16);
      c.drawPath(lane, glow(a2.withValues(alpha: 0.4), h * 0.03)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.06);
      c.drawPath(lane.shift(Offset(h * 0.025, h * 0.02)), _ln(const Color(0x4D000000), h * 0.025));
      for (var i = 0; i < 110; i++) {
        final u = i / 110;
        final t = arm + u * 3.4 + (rnd.nextDouble() - 0.5) * 0.35;
        final rr = h * (0.06 + 0.56 * u) * (0.9 + rnd.nextDouble() * 0.2);
        final p = place(Offset(math.cos(t), math.sin(t)) * rr);
        final col = u < 0.4 ? Color.lerp(_lt(a2, 0.5), a2, u / 0.4)! : Color.lerp(a2, _a3, (u - 0.4) / 0.6)!;
        final k = h * (0.01 + rnd.nextDouble() * 0.024) * (1.3 - u * 0.6);
        if (i % 5 == 0) c.drawCircle(p, k * 3, glow(col.withValues(alpha: 0.7), k * 2));
        c.drawCircle(p, k, _fl(col));
      }
    }
    c.drawCircle(o, h * 0.16, glow(_lt(a2, 0.4), h * 0.08));
    _local(o, tilt, () {
      final core = Rect.fromCenter(center: Offset.zero, width: h * 0.24, height: h * 0.14);
      c.drawOval(core, _rad(core, [_Sig._white, _lt(a2, 0.3), a2.withValues(alpha: 0)]));
    });
    specks(Rect.fromLTRB(h * 0.05, cy - h * 0.62, h * 1.35, cy + h * 0.62), 5, 101);
  }

  /// A radio dish turned to the sky, its feed on struts, waves going out, on a tower and a base.
  void _dish() {
    final dc = Offset(h * 0.78, cy - h * 0.02);
    const rot = -0.78;
    // The tower and base.
    final tower = _poly([Offset(dc.dx - h * 0.08, dc.dy + h * 0.06), Offset(dc.dx + h * 0.08, dc.dy + h * 0.06), Offset(dc.dx + h * 0.2, cy + h * 0.5), Offset(dc.dx - h * 0.2, cy + h * 0.5)]);
    _metal(tower, m: s.frame);
    for (final y in [0.22, 0.36]) {
      c.drawLine(Offset(dc.dx - h * (0.08 + y * 0.3), cy + y * h), Offset(dc.dx + h * (0.08 + y * 0.3), cy + y * h), _ln(const Color(0x59000000), h * 0.014));
    }
    _metal(Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(dc.dx - h * 0.36, cy + h * 0.48, dc.dx + h * 0.36, cy + h * 0.6), Radius.circular(h * 0.03))));
    // The waves going out from its feed.
    final feed = dc + _turned(Offset(0, -h * 0.44), rot);
    final up = rot - math.pi / 2;
    for (var i = 0; i < 3; i++) {
      final rr = h * (0.12 + i * 0.1);
      final arc = Path()..addArc(Rect.fromCircle(center: feed, radius: rr), up - 0.55, 1.1);
      _neon(arc, a2.withValues(alpha: 0.9 - i * 0.25), h * 0.018);
    }
    _local(dc, rot, () {
      // The back of the dish, then its face.
      final shell = Path()
        ..moveTo(-h * 0.48, -h * 0.1)
        ..quadraticBezierTo(0, h * 0.34, h * 0.48, -h * 0.1)
        ..close();
      _solid(shell, _lin(shell.getBounds(), [s.rim[1], s.rim.last]), lit: false);
      final face = Rect.fromCenter(center: Offset(0, -h * 0.1), width: h * 0.96, height: h * 0.3);
      part(Path()..addOval(face), _rad(face, [_lt(s.rim.first, 0.5), s.rim.first, s.rim[1]], center: const Alignment(0, 0.3), radius: 0.8), stroke: h * 0.025);
      c.save();
      c.clipPath(Path()..addOval(face));
      for (final f in [0.33, 0.66]) {
        c.drawOval(Rect.fromCenter(center: face.center.translate(0, face.height * 0.08 * (1 - f)), width: face.width * f, height: face.height * f), _ln(const Color(0x40000000), h * 0.01));
      }
      for (var i = 0; i < 8; i++) {
        final t = i * math.pi / 4;
        c.drawLine(face.center, face.center + Offset(math.cos(t) * face.width / 2, math.sin(t) * face.height / 2), _ln(const Color(0x33000000), h * 0.008));
      }
      c.restore();
      // Struts to the feed, and the feed.
      for (final x in [-0.4, 0.4]) {
        c.drawLine(Offset(x * h, -h * 0.12), Offset(0, -h * 0.44), _ln(_sigEdge, h * 0.03));
        c.drawLine(Offset(x * h, -h * 0.12), Offset(0, -h * 0.44), _ln(s.rim[1], h * 0.014));
      }
      final horn = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, -h * 0.44), width: h * 0.1, height: h * 0.14), Radius.circular(h * 0.025)));
      _metal(horn, shade: false);
    });
    c.drawCircle(feed, h * 0.05, glow(a2, h * 0.04));
    c.drawCircle(feed, h * 0.022, _fl(_lt(a2, 0.6)));
  }

  /// A star gate: a ring of dark metal glyphed round, its chevrons lit, a rippling horizon of light inside.
  void _gate() {
    final o = _o, r = h * 0.56;
    final inner = r * 0.74;
    c.drawCircle(o, r * 1.05, glow(a.withValues(alpha: 0.45), h * 0.16));
    final hz = Rect.fromCircle(center: o, radius: inner);
    c.drawCircle(o, inner, _rad(hz, [_lt(a2, 0.6), a2, a, _dk(a, 0.45)], center: const Alignment(-0.15, -0.1), stops: const [0, 0.25, 0.7, 1]));
    c.save();
    c.clipPath(_circ(o, inner));
    for (var k = 1; k <= 5; k++) {
      final ripple = Path();
      for (var i = 0; i <= 48; i++) {
        final t = i * math.pi * 2 / 48;
        final p = _at(o, t, inner * (k / 5.5) * (1 + 0.04 * math.sin(t * 5 + k)));
        i == 0 ? ripple.moveTo(p.dx, p.dy) : ripple.lineTo(p.dx, p.dy);
      }
      c.drawPath(ripple..close(), _ln(Color.fromRGBO(255, 255, 255, 0.35 - k * 0.04), h * 0.016));
    }
    c.drawCircle(o.translate(-inner * 0.3, -inner * 0.3), inner * 0.35, glow(const Color(0x66FFFFFF), h * 0.1));
    c.restore();
    final ring = Path.combine(PathOperation.difference, _circ(o, r), _circ(o, inner));
    _metal(ring, diagonal: true);
    c.drawCircle(o, (r + inner) / 2, _ln(const Color(0x8C000000), (r - inner) * 0.4));
    for (var i = 0; i < 36; i++) {
      final t = i * math.pi / 18 + 0.04;
      _local(_at(o, t, (r + inner) / 2), t + math.pi / 2, () {
        final k = h * 0.022;
        switch (i % 3) {
          case 0:
            c.drawRect(Rect.fromCenter(center: Offset.zero, width: k * 1.2, height: k * 1.4), _fl(s.rim[1]));
          case 1:
            c.drawPath(_poly([Offset(0, -k), Offset(k * 0.8, k * 0.7), Offset(-k * 0.8, k * 0.7)]), _fl(s.rim[1]));
          default:
            c.drawCircle(Offset.zero, k * 0.6, _fl(s.rim[1]));
        }
      });
    }
    for (var i = 0; i < 9; i++) {
      final t = -math.pi / 2 + i * math.pi * 2 / 9;
      _local(_at(o, t, r * 0.97), t, () {
        final k = h * 0.09;
        final v = _poly([Offset(-k * 0.7, -k), Offset(k * 0.5, -k * 0.55), Offset(k * 0.5, k * 0.55), Offset(-k * 0.7, k), Offset(-k * 0.2, 0)]);
        part(v, chrome(v.getBounds(), m: s.frame), stroke: h * 0.022);
        final lit = _poly([Offset(-k * 0.15, -k * 0.4), Offset(k * 0.3, -k * 0.3), Offset(k * 0.3, k * 0.3), Offset(-k * 0.15, k * 0.4), Offset(k * 0.05, 0)]);
        c.drawPath(lit, glow(a2, h * 0.03));
        c.drawPath(lit, _fl(_lt(a2, i == 0 ? 0.7 : 0.35)));
      });
    }
  }
}
