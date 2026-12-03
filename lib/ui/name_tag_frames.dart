part of 'name_tags.dart';

// The later frames of a signature plate ([PlateTrim], Matt, 2026-12-02: "for the moonfae glasswing and prismatic we're
// going to expand on the different plates shapes and frames for the plates themselves"), drawn over its panel.

/// A spectrum's colours, red to violet.
const _spectrum = [Color(0xFFFF4D5E), Color(0xFFFF9F3D), Color(0xFFFFE94D), Color(0xFF4DFF8F), Color(0xFF4DD8FF), Color(0xFF6A72FF), Color(0xFFD25CFF)];

extension _LaterFrames on _Sig {
  /// Where the plate shows past the piece at its left.
  double get _open => math.max(body.left + h * 0.1, room + h * 0.06);

  /// [p] stroked [w] wide in [paint] over a dark edge as wide again.
  void _edged(Path p, double w, Paint paint, {StrokeJoin join = StrokeJoin.miter, StrokeCap cap = StrokeCap.butt}) {
    c.drawPath(p, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 2
      ..strokeJoin = join
      ..strokeCap = cap
      ..color = _sigEdge);
    c.drawPath(p, paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeJoin = join
      ..strokeCap = cap);
  }

  void laterFrame(Path outline) {
    switch (s.trim) {
      case PlateTrim.corners:
        _corners(outline);
      case PlateTrim.inset:
        _inset(outline);
      case PlateTrim.filigree:
        _filigree(outline);
      case PlateTrim.glass:
        _glass(outline);
      case PlateTrim.ticks:
        _ticks(outline);
      case PlateTrim.spectrum:
        _spectrumEdge(outline);
      case PlateTrim.swoosh:
        _swoosh();
      case PlateTrim.half:
        _half(outline);
      case PlateTrim.uplink:
        _uplink(outline);
      default:
        break;
    }
  }

  /// Brackets: an L at the top and the foot where the plate shows past the piece, and its right end framed whole.
  void _corners(Path outline) {
    final b = body, x0 = _open, k = h * 0.36, w = h * 0.075;
    final metal = b.inflate(h * 0.3);
    c.save();
    c.clipRect(Rect.fromLTRB(b.right - h * 0.85, b.top - h, b.right + h, b.bottom + h));
    _edged(outline, w, chrome(metal, m: s.frame));
    c.restore();
    final ls = Path()
      ..moveTo(x0 + k * 1.4, b.top)
      ..lineTo(x0, b.top)
      ..lineTo(x0, b.top + k * 0.7)
      ..moveTo(x0 + k * 1.4, b.bottom)
      ..lineTo(x0, b.bottom)
      ..lineTo(x0, b.bottom - k * 0.7);
    _edged(ls, w, chrome(metal, m: s.frame));
    for (final p in [Offset(x0, b.top), Offset(x0, b.bottom)]) {
      c.drawRect(Rect.fromCenter(center: p, width: w * 1.5, height: w * 1.5), Paint()..color = a);
    }
    catchLight(outline, b, share: 0.12);
  }

  /// A fine line inset inside a hairline edge, lit in the accent, a small diamond on the edge near the plate's end.
  void _inset(Path outline) {
    final b = body;
    c.drawPath(outline, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, h * 0.06)
      ..color = _sigEdge);
    c.drawPath(outline, chrome(b, m: s.frame)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.7, h * 0.03));
    final inner = sigOutline(s, b.deflate(h * 0.14));
    c.drawPath(inner, glow(a.withValues(alpha: 0.75), h * 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.05);
    c.drawPath(inner, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, h * 0.024)
      ..color = Color.lerp(a, const Color(0xFFFFFFFF), 0.5)!);
    // On the edge, over the name's line, near the plate's end.
    final d = Offset(b.right - h * 0.95, b.top), k = h * 0.1;
    final diamond = Path()
      ..moveTo(d.dx - k * 1.3, d.dy)
      ..lineTo(d.dx, d.dy - k)
      ..lineTo(d.dx + k * 1.3, d.dy)
      ..lineTo(d.dx, d.dy + k)
      ..close();
    part(diamond, Paint()..color = a2, stroke: math.max(0.8, h * 0.04));
  }

  /// Scrollwork: a fine metal line along the plate's top and foot, each curling away from the plate short of its end,
  /// a gem in each curl and a small diamond on the top.
  void _filigree(Path outline) {
    final b = body, x0 = _open - h * 0.1, xr = b.right - h * 0.95, r = h * 0.17;
    final scroll = Path();
    final gems = <Offset>[];
    for (final up in [1.0, -1.0]) {
      final y = up > 0 ? b.top : b.bottom;
      scroll
        ..moveTo(x0, y)
        ..lineTo(xr, y);
      final centre = Offset(xr, y - r * up);
      for (var i = 1; i <= 40; i++) {
        final t = i / 40;
        final turn = math.pi / 2 - t * math.pi * 2.3;
        final rr = r * (1 - 0.72 * t);
        scroll.lineTo(centre.dx + rr * math.cos(turn), centre.dy + rr * math.sin(turn) * up);
      }
      gems.add(centre);
    }
    final metal = chrome(b.inflate(h * 0.5), m: s.frame);
    _edged(scroll, math.max(0.8, h * 0.05), metal, join: StrokeJoin.round, cap: StrokeCap.round);
    for (final g in gems) {
      c.drawCircle(g, h * 0.07, glow(a.withValues(alpha: 0.8), h * 0.05));
      c.drawCircle(g, h * 0.045, Paint()..color = a);
      c.drawCircle(g.translate(-h * 0.012, -h * 0.012), h * 0.016, Paint()..color = const Color(0xE6FFFFFF));
    }
    final m = Offset((x0 + xr) / 2, b.top), k = h * 0.11;
    final leaf = Path()
      ..moveTo(m.dx - k * 1.6, m.dy)
      ..lineTo(m.dx, m.dy - k)
      ..lineTo(m.dx + k * 1.6, m.dy)
      ..lineTo(m.dx, m.dy + k)
      ..close();
    part(leaf, chrome(Rect.fromCenter(center: m, width: k * 3.2, height: k * 2), m: s.frame), stroke: math.max(0.8, h * 0.045));
    c.drawCircle(m, h * 0.03, Paint()..color = a);
    catchLight(outline, b, share: 0.12);
  }

  /// A glass slab (its panel already laid down see-through): its thickness under its foot lit in the accent, a glare
  /// across it, a glowing rim and a fine bright line round it.
  void _glass(Path outline) {
    final b = body;
    final slab = Path.combine(PathOperation.difference, outline.shift(Offset(h * 0.03, h * 0.1)), outline);
    c.drawPath(slab, Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [a.withValues(alpha: 0.8), a.withValues(alpha: 0.2)])
          .createShader(Rect.fromLTRB(b.left, b.bottom - h * 0.2, b.right, b.bottom + h * 0.12)));
    c.save();
    c.clipPath(outline);
    final x = _open + (b.right - _open) * 0.16;
    for (final (at, w, alpha) in [(0.0, 0.55, 0.14), (0.75, 0.14, 0.2)]) {
      final x1 = x + h * at;
      c.drawPath(Path()
        ..moveTo(x1, b.bottom)
        ..lineTo(x1 + h * w, b.bottom)
        ..lineTo(x1 + h * w + h * 0.5, b.top)
        ..lineTo(x1 + h * 0.5, b.top)
        ..close(), Paint()..color = Color.fromRGBO(255, 255, 255, alpha));
    }
    c.restore();
    c.drawPath(outline, glow(a.withValues(alpha: 0.6), h * 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.06);
    c.drawPath(outline, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, h * 0.035)
      ..color = const Color(0xE6FFFFFF));
  }

  /// A gauge: a lit line along the plate's top with ticks hanging from it, its end framed, a readout at its foot.
  void _ticks(Path outline) {
    final b = body, x0 = _open, lit = Color.lerp(a, const Color(0xFFFFFFFF), 0.35)!;
    final top = Path()
      ..moveTo(x0, b.top)
      ..lineTo(b.right - h * 0.7, b.top);
    c.drawPath(top, glow(a.withValues(alpha: 0.8), h * 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.07);
    c.drawPath(top, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, h * 0.045)
      ..color = lit);
    final ticks = Path();
    var i = 0;
    for (var x = x0 + h * 0.1; x < math.min(x0 + h * 2.3, b.right - h); x += h * 0.14, i++) {
      ticks
        ..moveTo(x, b.top)
        ..lineTo(x, b.top + h * (i % 4 == 0 ? 0.2 : 0.1));
    }
    c.drawPath(ticks, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, h * 0.025)
      ..color = lit.withValues(alpha: 0.8));
    c.save();
    c.clipRect(Rect.fromLTRB(b.right - h * 0.7, b.top - h, b.right + h, b.bottom + h));
    c.drawPath(outline, glow(a.withValues(alpha: 0.8), h * 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.08);
    _edged(outline, h * 0.06, Paint()..color = lit);
    c.restore();
    for (var k = 0; k < 3; k++) {
      c.drawRect(Rect.fromLTWH(x0 + h * (0.1 + k * 0.16), b.bottom - h * 0.13, h * 0.11, h * 0.06), Paint()..color = (k == 2 ? a2 : a).withValues(alpha: 0.9));
    }
    c.drawLine(Offset(x0 + h * 0.62, b.bottom - h * 0.1), Offset(b.right - h * 0.7, b.bottom - h * 0.1), Paint()
      ..strokeWidth = math.max(0.6, h * 0.022)
      ..color = lit.withValues(alpha: 0.5));
  }

  /// An edge in a spectrum's colours, red at the plate's left to violet at its end, glowing, over a dark line.
  void _spectrumEdge(Path outline) {
    final b = body;
    final bands = LinearGradient(colors: _spectrum).createShader(Rect.fromLTRB(_open, b.top, b.right, b.bottom));
    c.drawPath(outline, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.14
      ..shader = bands
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.08));
    c.drawPath(outline, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.16
      ..strokeJoin = StrokeJoin.miter
      ..color = _sigEdge);
    c.drawPath(outline, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.085
      ..strokeJoin = StrokeJoin.miter
      ..shader = bands);
    catchLight(outline, body, share: 0.1);
  }

  /// No frame: a stroke sweeping under the plate from the piece and flicking up to its end, as a signature's flourish.
  void _swoosh() {
    final b = body, x0 = _open - h * 0.5, x1 = b.right - h * 0.04, y0 = b.bottom + h * 0.02;
    final tip = Offset(x1, b.top + h * 0.14), thick = h * 0.17, mid = x0 + (x1 - x0) * 0.5;
    final stroke = Path()
      ..moveTo(x0, y0)
      ..cubicTo(mid, y0 + h * 0.02, x1 - h * 0.6, y0 - h * 0.06, tip.dx, tip.dy)
      ..cubicTo(x1 - h * 0.45, y0 + thick, mid, y0 + thick * 1.1, x0, y0)
      ..close();
    final box = Rect.fromLTRB(x0, b.top, x1, y0 + thick);
    c.drawPath(stroke, glow(a.withValues(alpha: 0.55), h * 0.1));
    part(stroke, Paint()..shader = LinearGradient(colors: [a.withValues(alpha: 0.9), a, a2]).createShader(box), stroke: math.max(0.8, h * 0.04));
    final edge = Path()
      ..moveTo(x0 + h * 0.3, y0 + h * 0.02)
      ..cubicTo(mid, y0 + h * 0.04, x1 - h * 0.6, y0 - h * 0.04, tip.dx - h * 0.03, tip.dy + h * 0.04);
    c.drawPath(edge, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, h * 0.025)
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xCCFFFFFF));
  }

  /// A frame along the plate's top and round its end only, its foot open but for a fine line in the accent.
  void _half(Path outline) {
    final b = body, w = h * 0.075;
    final reach = Path()
      ..addRect(Rect.fromLTRB(b.left - h, b.top - h, b.right + h, b.top + h * 0.3))
      ..addPolygon([Offset(b.right - h * 0.55, b.top - h), Offset(b.right + h, b.top - h), Offset(b.right + h, b.bottom + h), Offset(b.right - h * 1.15, b.bottom + h)], true);
    c.save();
    c.clipPath(reach);
    _edged(outline, w, chrome(b.inflate(h * 0.3), m: s.frame));
    c.restore();
    c.drawLine(Offset(_open, b.bottom - h * 0.07), Offset(b.right - h * 1.2, b.bottom - h * 0.07), Paint()
      ..strokeWidth = math.max(0.6, h * 0.028)
      ..color = a.withValues(alpha: 0.75));
    catchLight(outline, b, share: 0.12);
  }

  /// The Uplink frame, Uplink Signal's round any piece (Matt, 2026-12-02: no signal meter; "the top and bottom frame
  /// parts should stay silver I just wanted you to change the purple and blue highlights to be more nebula colored",
  /// then "make the purple and pinks darker make them semi opaque as well so they fade out at parts"): no edge, a line
  /// along the plate's top and a bar under its end in a nebula's deep violet and magenta, see-through, fading out and
  /// back along their length; its two silver rails are [_Sig.rails], drawn over it.
  void _uplink(Path outline) {
    final b = body;
    const violet = Color(0xFF4A1A9E), magenta = Color(0xFFA0206E), rose = Color(0xFFC85A9E);
    c.save();
    c.clipPath(outline);
    // Along the top: violet coming in, thinning to almost nothing, magenta, thinning again, a last rose glint.
    c.drawRect(Rect.fromLTRB(b.left, b.top, b.right, b.top + h * 0.07), Paint()
      ..shader = LinearGradient(colors: [
        violet.withValues(alpha: 0.15),
        violet.withValues(alpha: 0.8),
        violet.withValues(alpha: 0.1),
        magenta.withValues(alpha: 0.75),
        magenta.withValues(alpha: 0.12),
        rose.withValues(alpha: 0.6),
        rose.withValues(alpha: 0.2),
      ], stops: const [0, 0.18, 0.36, 0.55, 0.72, 0.88, 1]).createShader(Rect.fromLTRB(_open, b.top, b.right, b.bottom)));
    final bar = Path()
      ..moveTo(b.right - h * 2.2, b.bottom - h * 0.13)
      ..lineTo(b.right, b.bottom - h * 0.13)
      ..lineTo(b.right, b.bottom)
      ..lineTo(b.right - h * 2.32, b.bottom)
      ..close();
    c.drawPath(bar, Paint()
      ..shader = LinearGradient(colors: [
        violet.withValues(alpha: 0),
        violet.withValues(alpha: 0.7),
        magenta.withValues(alpha: 0.2),
        magenta.withValues(alpha: 0.75),
        rose.withValues(alpha: 0.35),
      ], stops: const [0, 0.3, 0.55, 0.8, 1]).createShader(Rect.fromLTRB(b.right - h * 2.3, b.top, b.right, b.bottom)));
    c.restore();
  }
}
