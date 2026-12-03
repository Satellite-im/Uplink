part of 'name_tags.dart';

// The later effects round a plate ([PlateFx], Matt, 2026-12-02: "expand on the different plates shapes and frames for
// the plates themselves as well as the effects"), first for the Moonfae, Glasswing and Prismatic pieces.

extension _LaterFx on NameplatePainter {
  /// Where a piece's light comes from: a signature piece's wing root, else the medallion's middle.
  Offset _source(Rect b, Rect cap) => s.sig != null ? Offset(cap.right - b.height * 0.3, b.center.dy) : cap.center;

  /// The plate's outline, for an effect that lies on it.
  Path _shape(Rect b) => s.sig != null ? sigOutline(s, b) : bodyOutline(s.body, b, closed: !s.cap.fused);

  /// Whether an effect is in a spectrum's colours (a prismatic piece's) rather than the plate's own.
  bool get _rainbow => s.sig == PlateSig.holo;

  Color get _a3 => s.shade3 ?? Color.lerp(s.accent, const Color(0xFFFFFFFF), 0.3)!;

  /// A wedge from [o] [len] long, pointing at [turn] and [spread] wide either side of it.
  Path _wedge(Offset o, double turn, double len, double spread) => Path()
    ..moveTo(o.dx, o.dy)
    ..lineTo(o.dx + len * math.cos(turn - spread), o.dy + len * math.sin(turn - spread))
    ..lineTo(o.dx + len * math.cos(turn + spread), o.dy + len * math.sin(turn + spread))
    ..close();

  /// A regular polygon of [sides] round [o], [r] to its corners.
  Path _ngon(Offset o, double r, int sides, {double turn = 0}) {
    final p = Path();
    for (var i = 0; i < sides; i++) {
      final t = turn + i / sides * math.pi * 2;
      final pt = Offset(o.dx + r * math.cos(t), o.dy + r * math.sin(t));
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    return p..close();
  }

  void _laterBehind(Canvas canvas, PlateFx f, Rect b, Rect cap, math.Random rnd) {
    final h = b.height, cy = b.center.dy, a = s.accent, a2 = s.accent2 ?? const Color(0xFFFFFFFF);
    switch (f) {
      case PlateFx.rays:
        // Rays of light fanning out from behind the piece, long and short in turn, fading as they go; squat, so they
        // keep close to the name's line.
        final o = _source(b, cap);
        canvas.save();
        canvas.translate(o.dx, o.dy);
        canvas.scale(1, 0.62);
        for (var i = 0; i < 16; i++) {
          final len = h * (i.isEven ? 1.8 : 1.25) * (0.9 + rnd.nextDouble() * 0.2);
          final col = _rainbow ? _spectrum[i % _spectrum.length] : (i.isEven ? a : a2);
          canvas.drawPath(_wedge(Offset.zero, i / 16 * math.pi * 2 + 0.12, len, 0.09), Paint()
            ..shader = RadialGradient(colors: [col, col.withValues(alpha: 0.8), col.withValues(alpha: 0)], stops: const [0, 0.45, 1]).createShader(Rect.fromCircle(center: Offset.zero, radius: len))
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.025));
        }
        canvas.restore();
      case PlateFx.wisps:
        // Ribbons of light trailing off the plate's end, each bending its own way, tapering and fading out.
        final cols = _rainbow ? [_spectrum[0], _spectrum[4], _spectrum[6]] : [a, a2, _a3];
        final x0 = b.right - h * 0.8;
        var k = 0;
        for (final (dy, len, thick, bend) in [(-0.24, 1.3, 0.16, -0.22), (0.02, 1.55, 0.2, 0.16), (0.27, 1.15, 0.13, 0.3)]) {
          final y = cy + dy * h, x1 = b.right + h * len, l = x1 - x0, t = thick * h, e = bend * h;
          final ribbon = Path()
            ..moveTo(x0, y - t / 2)
            ..cubicTo(x0 + l * 0.4, y - t / 2 - e * 0.8, x0 + l * 0.7, y + e * 1.3, x1, y + e)
            ..cubicTo(x0 + l * 0.7, y + e * 1.3 + t * 0.35, x0 + l * 0.4, y + t / 2 - e * 0.8, x0, y + t / 2)
            ..close();
          final col = cols[k++ % cols.length];
          canvas.drawPath(ribbon, _glow(col.withValues(alpha: 0.55), h * 0.1));
          canvas.drawPath(ribbon, Paint()
            ..shader = LinearGradient(colors: [Color.lerp(col, const Color(0xFFFFFFFF), 0.5)!, col, col.withValues(alpha: 0)], stops: const [0, 0.45, 1])
                .createShader(Rect.fromLTRB(x0, y - h, x1, y + h)));
        }
      case PlateFx.prism:
        // The light leaving the plate's end split into a spectrum, each colour a beam fanning out and fading.
        final o = Offset(b.right - h * 0.4, cy), len = h * 1.6;
        for (var i = 0; i < _spectrum.length; i++) {
          final col = _spectrum[i];
          final beam = _wedge(o, (i / (_spectrum.length - 1) * 2 - 1) * 0.3, len, 0.045);
          canvas.drawPath(beam, _glow(col.withValues(alpha: 0.5), h * 0.06));
          canvas.drawPath(beam, Paint()
            ..shader = LinearGradient(colors: [col.withValues(alpha: 0.95), col.withValues(alpha: 0.75), col.withValues(alpha: 0)], stops: const [0, 0.5, 1])
                .createShader(Rect.fromLTRB(o.dx, o.dy - len, o.dx + len, o.dy + len)));
        }
      default:
        break;
    }
  }

  void _laterFront(Canvas canvas, PlateFx f, Rect b, Rect cap, math.Random rnd) {
    final h = b.height, cy = b.center.dy, a = s.accent, a2 = s.accent2 ?? const Color(0xFFFFFFFF);
    const white = Color(0xFFFFFFFF);
    switch (f) {
      case PlateFx.prism:
        // Where the beams leave the plate: a bright point.
        final o = Offset(b.right - h * 0.12, cy);
        canvas.drawCircle(o, h * 0.2, _glow(const Color(0xCCFFFFFF), h * 0.12));
        canvas.drawPath(_sparkle(o, h * 0.15), Paint()..color = white);
      case PlateFx.moon:
        // A crescent moon hanging off the plate's top right corner, its horns turned from the name, a star by it.
        final m = Offset(b.right - h * 0.3, b.top - h * 0.04), r = h * 0.27;
        final moon = Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: m, radius: r)), Path()..addOval(Rect.fromCircle(center: m.translate(-r * 0.46, r * 0.3), radius: r * 0.84)));
        canvas.drawCircle(m, r * 1.5, _glow(a.withValues(alpha: 0.45), h * 0.16));
        canvas.drawPath(moon.shift(Offset(0, h * 0.03)), Paint()
          ..color = const Color(0x66000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.03));
        canvas.drawPath(moon, Paint()..shader = LinearGradient(begin: Alignment.bottomLeft, end: Alignment.topRight, colors: [a, a2, white]).createShader(Rect.fromCircle(center: m, radius: r)));
        canvas.drawPath(moon, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.6, h * 0.02)
          ..color = const Color(0x99FFFFFF));
        final star = m.translate(-r * 1.4, -r * 0.55);
        canvas.drawPath(_sparkle(star, h * 0.11), _glow(a.withValues(alpha: 0.7), h * 0.05));
        canvas.drawPath(_sparkle(star, h * 0.075), Paint()..color = white);
      case PlateFx.veins:
        // A wing's veins over the plate's end: long veins along it, cross-veins between them making cells, fading in
        // from the left.
        final x0 = math.max(b.left, b.right - h * 3.0);
        final rows = [0.0, 0.24, 0.5, 0.74, 1.0];
        double yAt(double x, double fy) => b.top + h * fy + math.sin(x / h * 2.1 + fy * 5) * h * 0.035;
        final veins = Path();
        for (final fy in rows.sublist(1, 4)) {
          veins.addPolygon([for (var x = x0; x <= b.right + h * 0.3; x += h * 0.15) Offset(x, yAt(x, fy))], false);
        }
        for (var r = 0; r < rows.length - 1; r++) {
          var x = x0 + rnd.nextDouble() * h * 0.2;
          while (x < b.right) {
            final lean = (rnd.nextDouble() - 0.5) * h * 0.12;
            veins
              ..moveTo(x, yAt(x, rows[r]))
              ..lineTo(x + lean, yAt(x + lean, rows[r + 1]));
            x += h * (0.16 + rnd.nextDouble() * 0.16);
          }
        }
        canvas.save();
        canvas.clipPath(_shape(b));
        canvas.drawPath(veins, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.6, h * 0.022)
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(colors: [a2.withValues(alpha: 0), a2.withValues(alpha: 0.6)]).createShader(Rect.fromLTRB(x0, b.top, b.right, b.bottom)));
        canvas.restore();
      case PlateFx.motes:
        // Fairy dust trailing from the piece up over the plate's top and spilling past its end, glittering.
        final o = _source(b, cap);
        final trail = Path()
          ..moveTo(o.dx + h * 0.2, o.dy - h * 0.25)
          ..cubicTo(b.left + b.width * 0.4, b.top - h * 0.55, b.right - h * 0.5, b.top - h * 0.45, b.right + h * 0.05, cy + h * 0.15);
        final m = trail.computeMetrics().first;
        final cols = [a, a2, _a3];
        for (var i = 0; i < 26; i++) {
          final t = (i + rnd.nextDouble() * 0.6) / 26;
          final at = m.getTangentForOffset(m.length * t)!;
          final p = at.position + Offset(-at.vector.dy, at.vector.dx) * ((rnd.nextDouble() - 0.5) * h * 0.22);
          final col = cols[i % 3];
          if (i % 6 == 3) {
            final k = h * (0.08 + rnd.nextDouble() * 0.05);
            canvas.drawPath(_sparkle(p, k * 1.5), _glow(col.withValues(alpha: 0.7), k * 0.8));
            canvas.drawPath(_sparkle(p, k), Paint()..color = white);
          } else {
            final r = h * (0.018 + rnd.nextDouble() * 0.03) * (1.2 - t * 0.5);
            canvas.drawCircle(p, r * 2.4, _glow(col.withValues(alpha: 0.55), r * 1.6));
            canvas.drawCircle(p, r, Paint()..color = Color.lerp(col, white, 0.6)!);
          }
        }
      case PlateFx.fireflies:
        // Fireflies above and below the plate: a soft halo each round a bright core.
        for (var i = 0; i < 8; i++) {
          final p = Offset(b.left + h * 1.0 + rnd.nextDouble() * (b.width - h * 0.6), i.isEven ? b.top - h * (0.02 + rnd.nextDouble() * 0.24) : b.bottom + h * (0.02 + rnd.nextDouble() * 0.2));
          final k = h * (0.7 + rnd.nextDouble() * 0.6);
          canvas.drawCircle(p, k * 0.2, _glow(a.withValues(alpha: 0.5), k * 0.14));
          canvas.drawCircle(p, k * 0.06, _glow(a2.withValues(alpha: 0.95), k * 0.04));
          canvas.drawCircle(p, k * 0.032, Paint()..color = white);
        }
      case PlateFx.shards:
        // Glass breaking off the plate's end: cracks running into it, shards flying off, smaller as they go.
        canvas.save();
        canvas.clipPath(_shape(b));
        final crack = Path();
        for (var i = 0; i < 3; i++) {
          var p = Offset(b.right, cy + (i - 1) * h * 0.28);
          crack.moveTo(p.dx, p.dy);
          for (var j = 0; j < 4; j++) {
            p = p.translate(-h * (0.1 + rnd.nextDouble() * 0.12), (rnd.nextDouble() - 0.5) * h * 0.18);
            crack.lineTo(p.dx, p.dy);
          }
        }
        canvas.drawPath(crack, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.6, h * 0.02)
          ..color = const Color(0xB3FFFFFF));
        canvas.restore();
        for (var i = 0; i < 7; i++) {
          final t = i / 6;
          final at = Offset(b.right + h * (0.05 + t * 1.0 + rnd.nextDouble() * 0.08), cy + (rnd.nextDouble() - 0.5) * h * (0.5 + t * 0.6));
          final k = h * (0.24 - t * 0.14) * (0.8 + rnd.nextDouble() * 0.4);
          canvas.save();
          canvas.translate(at.dx, at.dy);
          canvas.rotate(rnd.nextDouble() * math.pi * 2);
          final n = 3 + rnd.nextInt(2);
          final shard = Path();
          for (var j = 0; j < n; j++) {
            final turn = j / n * math.pi * 2 + rnd.nextDouble() * 0.6, rr = k * (0.55 + rnd.nextDouble() * 0.45);
            final pt = Offset(rr * math.cos(turn), rr * math.sin(turn) * 0.7);
            j == 0 ? shard.moveTo(pt.dx, pt.dy) : shard.lineTo(pt.dx, pt.dy);
          }
          shard.close();
          canvas.drawPath(shard, _glow(a.withValues(alpha: 0.35), k * 0.3));
          canvas.drawPath(shard, Paint()
            ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a2.withValues(alpha: 0.7), a.withValues(alpha: 0.15), a2.withValues(alpha: 0.45)])
                .createShader(Rect.fromCircle(center: Offset.zero, radius: k)));
          canvas.drawPath(shard, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(0.6, h * 0.022)
            ..strokeJoin = StrokeJoin.round
            ..color = const Color(0xE6FFFFFF));
          canvas.restore();
        }
      case PlateFx.dew:
        // Dewdrops sitting on the plate's top edge and one hanging from its foot: clear, the light through each pooled
        // at its foot, a highlight at its top.
        final n = math.max(3, (b.width / h).round());
        final drops = <(Offset, double)>[
          for (var i = 0; i < n; i++)
            () {
              final r = h * (0.05 + rnd.nextDouble() * 0.06);
              return (Offset(b.left + h * 1.0 + (b.width - h * 1.5) * (i + 0.2 + rnd.nextDouble() * 0.6) / n, b.top - r * 0.45), r);
            }(),
        ];
        final hang = Offset(b.right - h * 0.9, b.bottom + h * 0.1), hr = h * 0.07;
        canvas.drawPath(Path()
          ..moveTo(hang.dx - hr * 0.5, b.bottom - h * 0.02)
          ..lineTo(hang.dx + hr * 0.5, b.bottom - h * 0.02)
          ..lineTo(hang.dx + hr * 0.9, hang.dy)
          ..lineTo(hang.dx - hr * 0.9, hang.dy)
          ..close(), Paint()..color = a.withValues(alpha: 0.35));
        drops.add((hang, hr));
        for (final (p, r) in drops) {
          canvas.drawOval(Rect.fromCenter(center: p.translate(r * 0.15, r * 0.75), width: r * 2, height: r * 0.7), Paint()
            ..color = const Color(0x59000000)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.3));
          canvas.drawCircle(p, r, Paint()
            ..shader = RadialGradient(center: const Alignment(0, 0.45), radius: 0.9, colors: [a2.withValues(alpha: 0.85), a.withValues(alpha: 0.35), a.withValues(alpha: 0.15)], stops: const [0, 0.55, 1])
                .createShader(Rect.fromCircle(center: p, radius: r)));
          canvas.drawCircle(p, r, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(0.5, r * 0.16)
            ..color = const Color(0x80000000));
          canvas.drawCircle(p.translate(-r * 0.32, -r * 0.36), r * 0.26, Paint()..color = const Color(0xF2FFFFFF));
        }
      case PlateFx.flakes:
        // Iridescent flakes round the plate, hexagons and diamonds, each its own slice of a spectrum.
        for (var i = 0; i < 11; i++) {
          final above = rnd.nextBool();
          final p = Offset(b.left + h * 0.9 + rnd.nextDouble() * (b.width - h * 0.3), above ? b.top - h * rnd.nextDouble() * 0.26 : b.bottom + h * rnd.nextDouble() * 0.24);
          final k = h * (0.06 + rnd.nextDouble() * 0.07);
          final flake = i.isEven
              ? _ngon(Offset.zero, k, 6)
              : (Path()
                ..moveTo(k, 0)
                ..lineTo(0, k * 0.55)
                ..lineTo(-k, 0)
                ..lineTo(0, -k * 0.55)
                ..close());
          final j = i % _spectrum.length;
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(rnd.nextDouble() * math.pi);
          canvas.drawPath(flake, _glow(_spectrum[j].withValues(alpha: 0.6), k * 0.6));
          canvas.drawPath(flake, Paint()
            ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_spectrum[j], _spectrum[(j + 2) % 7], _spectrum[(j + 4) % 7]])
                .createShader(Rect.fromCircle(center: Offset.zero, radius: k)));
          canvas.drawPath(flake, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(0.5, h * 0.018)
            ..color = const Color(0xCCFFFFFF));
          canvas.restore();
        }
      case PlateFx.chroma:
        // The plate's edges split into colours, as through a lens: a red ghost of its outline to one side, a cyan to
        // the other, and slices of the two across its end.
        final shape = _shape(b);
        const red = Color(0xCCFF2E63), cyan = Color(0xCC2EF0FF);
        // Only where the plate shows: a signature piece covers its left end.
        canvas.save();
        if (s.sig != null) canvas.clipRect(Rect.fromLTRB(cap.right, b.top - h, b.right + h, b.bottom + h));
        for (final (d, col) in [(-0.07, red), (0.07, cyan)]) {
          canvas.drawPath(shape.shift(Offset(d * h, d * h * 0.3)), Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(0.8, h * 0.045)
            ..strokeJoin = StrokeJoin.miter
            ..color = col);
        }
        canvas.restore();
        for (var i = 0; i < 4; i++) {
          final w = h * (0.25 + rnd.nextDouble() * 0.25);
          canvas.drawRect(Rect.fromLTWH(b.right - h * (0.5 + rnd.nextDouble() * 0.3), b.top + h * (0.12 + rnd.nextDouble() * 0.76), w, h * 0.05), Paint()..color = i.isEven ? red : cyan);
        }
      case PlateFx.flare:
        // A lens flare on the plate's top right corner: a long streak, a star, and the lens's ghosts trailing back.
        final o = Offset(b.right - h * 0.55, b.top + h * 0.03);
        canvas.drawOval(Rect.fromCenter(center: o, width: h * 2.0, height: h * 0.1), _glow(a.withValues(alpha: 0.75), h * 0.05));
        canvas.drawOval(Rect.fromCenter(center: o, width: h * 1.3, height: h * 0.03), Paint()..color = const Color(0xE6FFFFFF));
        canvas.drawCircle(o, h * 0.26, _glow(a.withValues(alpha: 0.55), h * 0.16));
        canvas.drawPath(_sparkle(o, h * 0.24), _glow(a2.withValues(alpha: 0.9), h * 0.04));
        canvas.drawPath(_sparkle(o, h * 0.2), Paint()..color = white);
        canvas.drawCircle(o, h * 0.07, Paint()..color = white);
        final end = Offset(b.left + b.width * 0.35, b.bottom + h * 0.15);
        var k = 0;
        for (final (t, r) in [(0.3, 0.07), (0.48, 0.14), (0.7, 0.05), (0.85, 0.1)]) {
          final col = _rainbow ? _spectrum[(k * 2) % 7] : (k.isEven ? a : _a3);
          k++;
          final ghost = _ngon(Offset.lerp(o, end, t)!, h * r, 6, turn: math.pi / 6);
          canvas.drawPath(ghost, Paint()..color = col.withValues(alpha: 0.2));
          canvas.drawPath(ghost, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(0.5, h * 0.015)
            ..color = col.withValues(alpha: 0.45));
        }
      default:
        break;
    }
  }
}
