part of 'name_tags.dart';

/// Inline nameplates (Matt, 2026-12-02: "more simplistic, some more advanced and everywhere in between they should be
/// able to slot into where names go in the app right now with minimal padding changes"): a plate on the name's own
/// line. The name is laid out as the app lays it out (its size, its weight, its baseline), so a row it is in keeps
/// its height; the plate is painted round it, a little taller than the line, and takes only a little room at each
/// side of the name (and room for its medallion or its trail, where it has one).
///
/// The simple ones are a wash, a line, an underline, a pair of brackets; the ones between are solid panels with a
/// pattern or a mark inside; the advanced ones are the framed metal plates of the large nameplates, small, with a
/// medallion and an effect.

/// How an inline plate is drawn.
enum PlateLook {
  /// A metal frame round a glossed panel, as the large plates are.
  metal,

  /// The plate's shape filled (its panel, and or a wash of its accent) with a line round it where it has one.
  flat,

  /// A dark panel in a glowing tube.
  neon,

  /// No plate: a line under the name (two for [NameplateStyle.pips] of 2, dotted where dashed), or a wavy one.
  underline,
  wave,

  /// A highlighter's stroke behind the name.
  marker,

  /// Square brackets round the name; a tick at each corner; a rule above and below.
  brackets,
  corners,
  rails,

  /// A flat block with a hard shadow down and to the right; a sticker, cut out with a white edge.
  block,
  sticker,

  /// A bar at the name's left and a wash fading away from it; a soft glow behind the name; a dot at each end.
  bar,
  glow,
  dots,
}

/// The path of [g] centred on [c] in a square of side [k] ([pips] bars for a rank's, each [tall]); null for the emblem.
Path? glyphPath(PlateGlyph g, Offset c, double k, {int pips = 1, double? tall}) {
  Path poly(List<(double, double)> pts) {
    final p = Path()..moveTo(c.dx + pts.first.$1 * k, c.dy + pts.first.$2 * k);
    for (final (x, y) in pts.skip(1)) {
      p.lineTo(c.dx + x * k, c.dy + y * k);
    }
    return p..close();
  }

  switch (g) {
    case PlateGlyph.emblem:
      return null;
    case PlateGlyph.pips:
      // Upright bars, as a rank's: one, two or three.
      final n = pips.clamp(1, 3), w = k * 0.17, gap = k * 0.1, t = tall ?? k * 0.7;
      final total = n * w + (n - 1) * gap;
      final mark = Path();
      for (var i = 0; i < n; i++) {
        mark.addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(c.dx - total / 2 + i * (w + gap), c.dy - t / 2, w, t), Radius.circular(w * 0.25)));
      }
      return mark;
    case PlateGlyph.star:
      final mark = Path();
      for (var i = 0; i < 10; i++) {
        final r = (i.isEven ? 0.44 : 0.19) * k, t = -math.pi / 2 + i * math.pi / 5;
        final pt = Offset(c.dx + r * math.cos(t), c.dy + r * math.sin(t));
        i == 0 ? mark.moveTo(pt.dx, pt.dy) : mark.lineTo(pt.dx, pt.dy);
      }
      return mark..close();
    case PlateGlyph.chevron:
      final mark = Path();
      for (final dx in [-0.16, 0.12]) {
        final x = c.dx + dx * k;
        mark
          ..moveTo(x - k * 0.12, c.dy - k * 0.3)
          ..lineTo(x + k * 0.1, c.dy - k * 0.3)
          ..lineTo(x + k * 0.3, c.dy)
          ..lineTo(x + k * 0.1, c.dy + k * 0.3)
          ..lineTo(x - k * 0.12, c.dy + k * 0.3)
          ..lineTo(x + k * 0.08, c.dy)
          ..close();
      }
      return mark;
    case PlateGlyph.plus:
      final a = k * 0.13, b = k * 0.38;
      return Path.combine(PathOperation.union, Path()..addRect(Rect.fromLTRB(c.dx - a, c.dy - b, c.dx + a, c.dy + b)), Path()..addRect(Rect.fromLTRB(c.dx - b, c.dy - a, c.dx + b, c.dy + a)));
    case PlateGlyph.dot:
      return Path()..addOval(Rect.fromCircle(center: c, radius: k * 0.24));
    case PlateGlyph.heart:
      return _heart(c.translate(0, -k * 0.06), k * 0.38);
    case PlateGlyph.bolt:
      return poly(const [(0.12, -0.46), (-0.3, 0.06), (-0.02, 0.06), (-0.14, 0.46), (0.3, -0.1), (0.02, -0.1)]);
    case PlateGlyph.diamond:
      return poly(const [(0, -0.44), (0.34, 0), (0, 0.44), (-0.34, 0)]);
    case PlateGlyph.ring:
      return Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: c, radius: k * 0.38)), Path()..addOval(Rect.fromCircle(center: c, radius: k * 0.22)));
    case PlateGlyph.sparkle:
      return _sparkle(c, k * 0.48);
    case PlateGlyph.crown:
      return poly(const [(-0.4, 0.3), (-0.46, -0.24), (-0.2, 0.02), (0, -0.36), (0.2, 0.02), (0.46, -0.24), (0.4, 0.3)]);
    case PlateGlyph.moon:
      return Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: c, radius: k * 0.4)), Path()..addOval(Rect.fromCircle(center: c.translate(k * 0.2, -k * 0.1), radius: k * 0.34)));
    case PlateGlyph.drop:
      return Path()
        ..moveTo(c.dx, c.dy - k * 0.46)
        ..cubicTo(c.dx + k * 0.1, c.dy - k * 0.2, c.dx + k * 0.34, c.dy, c.dx + k * 0.34, c.dy + k * 0.16)
        ..cubicTo(c.dx + k * 0.34, c.dy + k * 0.54, c.dx - k * 0.34, c.dy + k * 0.54, c.dx - k * 0.34, c.dy + k * 0.16)
        ..cubicTo(c.dx - k * 0.34, c.dy, c.dx - k * 0.1, c.dy - k * 0.2, c.dx, c.dy - k * 0.46)
        ..close();
    case PlateGlyph.leaf:
      return Path()
        ..moveTo(c.dx - k * 0.38, c.dy + k * 0.38)
        ..quadraticBezierTo(c.dx - k * 0.42, c.dy - k * 0.38, c.dx + k * 0.4, c.dy - k * 0.4)
        ..quadraticBezierTo(c.dx + k * 0.42, c.dy + k * 0.42, c.dx - k * 0.38, c.dy + k * 0.38)
        ..close();
    case PlateGlyph.tri:
      return poly(const [(-0.26, -0.38), (0.4, 0), (-0.26, 0.38)]);
    case PlateGlyph.vee:
      // A bold V, as a letter set in a medallion.
      return poly(const [(-0.42, -0.36), (-0.17, -0.36), (0, 0.1), (0.17, -0.36), (0.42, -0.36), (0.1, 0.4), (-0.1, 0.4)]);
  }
}

/// [source] broken into stitches, each [on] long with [off] between.
Path _dashed(Path source, double on, double off) {
  final out = Path();
  for (final m in source.computeMetrics()) {
    for (var d = 0.0; d < m.length; d += on + off) {
      out.addPath(m.extractPath(d, math.min(d + on, m.length)), Offset.zero);
    }
  }
  return out;
}

/// Where an inline plate's parts are for a name of size [f]: room at its left (wings) and right (a trail), how wide its
/// medallion is, and how far the name stands in from each end.
({double h, double left, double right, double capW, double start, double end}) inlinePlateGeometry(NameplateStyle s, double f) {
  final h = f * 1.5;
  var left = 0.0, right = 0.0;
  for (final x in s.fx) {
    switch (x) {
      case PlateFx.wings:
        left = math.max(left, h * 0.95);
      case PlateFx.orbit:
        left = math.max(left, h * 0.3);
      case PlateFx.streaks || PlateFx.pixels || PlateFx.flames || PlateFx.eq || PlateFx.signal || PlateFx.smoke || PlateFx.wisps || PlateFx.prism || PlateFx.shards:
        right = math.max(right, h * 1.2);
      default:
        break;
    }
  }
  // How far the name stands in from the plate's own ends: more where an end is a point or a slant, none where there is
  // no plate at all.
  final edge = f *
      switch (s.look) {
        PlateLook.underline || PlateLook.wave => 0.0,
        PlateLook.marker => 0.22,
        PlateLook.glow => 0.3,
        PlateLook.rails => 0.35,
        PlateLook.brackets || PlateLook.corners => 0.5,
        PlateLook.dots => 0.85,
        _ => switch (s.body) {
            PlateBody.chevron || PlateBody.banner || PlateBody.sweep || PlateBody.step => 0.85,
            PlateBody.crescent => 0.72,
            PlateBody.facet || PlateBody.fin => 0.62,
            PlateBody.blade || PlateBody.wedge || PlateBody.ticket => 0.75,
            PlateBody.capsule || PlateBody.bubble || PlateBody.leaf => 0.62,
            _ => 0.5,
          },
      };
  final fused = s.cap.fused;
  final capW = !fused ? 0.0 : (s.cap.slim ? h * 0.62 : h * 1.24);
  final double start;
  if (fused) {
    start = left + capW + f * (s.cap.slim ? 0.36 : 0.3);
  } else if (s.cap == PlateCap.icon) {
    start = left + edge * 0.8 + f * 1.1 + f * 0.28;
  } else if (s.look == PlateLook.bar) {
    start = left + f * 0.7;
  } else {
    start = left + edge;
  }
  // A tag's point is past its body, and a fused plate's right end is still its own shape.
  final end = right + edge + (s.body == PlateBody.tag ? f * 0.35 : 0);
  final sig = s.sig;
  if (sig != null) {
    final g = sigGeometry(sig, level: s.level);
    return (h: h, left: g.room * h, right: right, capW: 0.0, start: g.text * h, end: end);
  }
  return (h: h, left: left, right: right, capW: capW, start: start, end: end);
}

/// The plate shader, loaded the first time a plate with a moving panel is shown and kept for the app's life.
class _PlateProgram {
  static ui.FragmentProgram? _loaded;
  static bool _asked = false;
  static final changed = ValueNotifier<int>(0);

  static ui.FragmentProgram? get program {
    if (_loaded != null || _asked) return _loaded;
    _asked = true;
    ui.FragmentProgram.fromAsset('shaders/plates/plate.frag').then((p) {
      _loaded = p;
      changed.value++;
    }, onError: (Object _) {
      // No shader here: the panel's own colours, still.
    });
    return null;
  }
}

/// [name] on the inline plate [s], in [style].
class _InlineTag extends StatefulWidget {
  const _InlineTag(this.name, this.s, this.style);
  final String name;
  final NameplateStyle s;
  final TextStyle style;

  @override
  State<_InlineTag> createState() => _InlineTagState();
}

class _InlineTagState extends State<_InlineTag> {
  ui.FragmentShader? _shader;
  bool _moving = false, _attached = false;

  @override
  void initState() {
    super.initState();
    if (widget.s.shader != null) {
      _PlateProgram.changed.addListener(_loaded);
      _loaded();
    }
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
    // Moving only where motion is welcome; still otherwise, and while a picture is made of it (NameTag.debugTime).
    _moving = widget.s.moves && NameTag.debugTime == null && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false) && !context.tokens.reducedMotion;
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
    final s = widget.s, style = widget.style, name = widget.name;
    final f = style.fontSize ?? 14;
    final g = inlinePlateGeometry(s, f);
    // The name's own ink where the plate keeps it: what a neutral plate is drawn in too.
    final ink = s.appInk ? (style.color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF808080)) : s.ink;
    final ts = style.copyWith(
      color: ink,
      fontStyle: s.italic ? FontStyle.italic : null,
      fontWeight: s.heavy ? FontWeight.w800 : null,
      fontFamily: s.mono ? 'JetBrains Mono Variable' : null,
      letterSpacing: s.track == 0 ? null : f * s.track,
    );
    final words = s.caps ? name.toUpperCase() : name;
    Widget text = Text(words, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: ts);
    final shade = s.inkGradient;
    if (shade != null) {
      text = ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(colors: shade).createShader(r),
        child: Text(words, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: ts.copyWith(color: const Color(0xFFFFFFFF))),
      );
    }
    if (s.inkEdge.a > 0) {
      final edge = ts.copyWith(
        color: null,
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = f * 0.15
          ..strokeJoin = StrokeJoin.round
          ..color = s.inkEdge,
      );
      text = Stack(children: [Text(words, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: edge), text]);
    }
    return Semantics(
      label: name,
      excludeSemantics: true,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _InlinePainter(s,
              plate: g.h, capCentre: g.left + g.capW / 2, capWidth: g.capW, right: g.right, left: g.left, start: g.start, end: g.end, f: f, ink: ink, shader: _shader, moving: _moving, dpr: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1),
          // Left and right, not start and end: the medallion is at the plate's left in every script.
          child: Padding(padding: EdgeInsets.only(left: g.start, right: g.end), child: text),
        ),
      ),
    );
  }
}

/// Paints an inline plate across the name's box: the plate is as wide as the box and a little taller than it.
class _InlinePainter extends NameplatePainter {
  _InlinePainter(super.s, {required super.plate, required super.capCentre, super.capWidth, required super.right, required this.left, required this.start, required this.end, required this.f, required this.ink, this.shader, this.moving = false, this.dpr = 1})
      : super(repaint: moving ? IonClock.instance : (s.moves && NameTag.debugTime != null ? NameTag.debugTicks : null));

  /// Room at the left (wings), where the name begins and how far from the right it ends, the name's size and its ink.
  final double left, start, end, f;
  final Color ink;

  /// The panel's moving effect, where the plate has one and its shader has loaded, and whether it moves.
  final ui.FragmentShader? shader;
  final bool moving;

  /// The screen's pixels a point, for the picture the plate is kept as (lib/ui/fx_cache.dart).
  final double dpr;

  @override
  double? get motion => NameTag.debugTime ?? (moving ? IonClock.instance.seconds % 1000 : null);

  /// The panel's paint for [r]: its shader at this moment, in its colours; null for none.
  Paint? _shaderPaint(Rect r) {
    final sh = shader, which = s.shader;
    if (sh == null || which == null) return null;
    final c1 = s.panel.isNotEmpty ? s.panel.first : s.accent;
    final c2 = s.panel.length > 1 ? s.panel[1] : (s.accent2 ?? s.accent);
    final c3 = s.shade3 ?? (s.panel.length > 2 ? s.panel.last : (s.accent2 ?? s.accent));
    final t = NameTag.debugTime ?? (moving ? IonClock.instance.seconds % 1000 : 1.5);
    var i = 0;
    void set(double v) => sh.setFloat(i++, v);
    set(r.width);
    set(r.height);
    set(r.left);
    set(r.top);
    set(t);
    set(which.index.toDouble());
    for (final c in [c1, c2, c3]) {
      set(c.r);
      set(c.g);
      set(c.b);
    }
    set((s.id.hashCode % 997).toDouble());
    return Paint()..shader = sh;
  }

  /// Drawn once a tick for every copy of this plate at this size (lib/ui/fx_cache.dart); the wings, stars and glow
  /// reach past the name's box, by up to about its height.
  @override
  void paint(Canvas canvas, Size size) => FxCache.paint(canvas, size,
      look: (s, plate, capCentre, capWidth, right, left, start, end, f, ink, shader != null),
      tick: NameTag.debugTime ?? (moving ? (IonClock.instance.seconds * IonClock.fps).round() : 'still'),
      dpr: dpr,
      bleed: EdgeInsets.symmetric(horizontal: size.height * 2, vertical: size.height * 1.5),
      draw: _draw);

  void _draw(Canvas canvas, Size size) {
    if (s.sig != null) {
      _paintSig(canvas, size);
      return;
    }
    final h = plate, cy = size.height / 2, u = f / 15;
    final fused = s.cap.fused;
    final body = Rect.fromLTRB(fused ? capCentre : left, cy - h / 2, size.width - right, cy + h / 2);
    final cap = !fused
        ? Rect.fromCenter(center: Offset(body.left, cy), width: 0, height: 0)
        : s.cap.slim
            ? Rect.fromCenter(center: Offset(capCentre, cy), width: capWidth, height: h * 1.14)
            : Rect.fromCircle(center: Offset(capCentre, cy), radius: capWidth / 2);
    final outline = bodyOutline(s.body, body, closed: !fused);
    final rnd = math.Random(s.id.hashCode);
    final a = s.neutral ? ink : s.accent;
    final a2 = s.neutral ? ink : (s.accent2 ?? s.accent);
    // The name's own stretch of the box, for the looks drawn round the words alone.
    final x0 = start, x1 = size.width - end;
    for (final x in s.fx) {
      _behind(canvas, x, body, cap, outline, rnd);
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.borderWidth * u
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = a;
    switch (s.look) {
      case PlateLook.metal:
        _paintBody(canvas, body, outline, !fused, rnd, panelFor: _shaderPaint);
      case PlateLook.flat:
        _fill(canvas, body, outline, rnd, a);
        _border(canvas, outline, body, a, u);
      case PlateLook.neon:
        _fill(canvas, body, outline, rnd, a);
        canvas.drawPath(outline, _glow(a.withValues(alpha: 0.95), h * 0.2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4 * u);
        canvas.drawPath(outline, line..strokeWidth = 1.7 * u);
        canvas.drawPath(outline, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6 * u
          ..color = const Color(0xCCFFFFFF));
      case PlateLook.underline:
        final y = cy + f * 0.66;
        line.shader = LinearGradient(colors: [a, a2]).createShader(Rect.fromLTRB(x0, y - 2, x1, y + 2));
        final rule = Path()
          ..moveTo(x0, y)
          ..lineTo(x1, y);
        canvas.drawPath(s.dashed ? _dashed(rule, 0.1 * u, 3.4 * u) : rule, line..strokeWidth = (s.dashed ? 2.2 : 1.9) * s.borderWidth / 1.2 * u);
        if (s.pips == 2) {
          canvas.drawLine(Offset(x0, y + 3.4 * u), Offset(x1, y + 3.4 * u), line..strokeWidth = 1.0 * u);
        }
      case PlateLook.wave:
        final y = cy + f * 0.68;
        final p = Path()..moveTo(x0, y);
        for (var x = x0; x < x1; x += 6 * u) {
          p
            ..quadraticBezierTo(x + 1.5 * u, y - 2.2 * u, x + 3 * u, y)
            ..quadraticBezierTo(x + 4.5 * u, y + 2.2 * u, x + 6 * u, y);
        }
        canvas.save();
        canvas.clipRect(Rect.fromLTRB(x0 - u, y - 4 * u, x1 + u, y + 4 * u));
        canvas.drawPath(p, line
          ..shader = LinearGradient(colors: [a, a2]).createShader(Rect.fromLTRB(x0, y - 2, x1, y + 2))
          ..strokeWidth = 1.6 * u);
        canvas.restore();
      case PlateLook.marker:
        // A highlighter drawn over the name's lower two thirds, leaning, its ends a little rough.
        final top = cy - f * 0.2, bottom = cy + f * 0.6;
        canvas.drawPath(
          Path()
            ..moveTo(x0 - 3 * u, top + 1.5 * u)
            ..lineTo(x1 + 1.5 * u, top)
            ..lineTo(x1 + 3.5 * u, bottom - 1.2 * u)
            ..lineTo(x0 - 1.5 * u, bottom)
            ..close(),
          Paint()
            ..style = PaintingStyle.fill
            ..color = a.withValues(alpha: s.fillA > 0 ? s.fillA : 0.42),
        );
      case PlateLook.brackets:
        final t = body.top + h * 0.04, b = body.bottom - h * 0.04, k = 4.5 * u;
        for (final (x, dir) in [(body.left + u, 1.0), (body.right - u, -1.0)]) {
          canvas.drawPath(
            Path()
              ..moveTo(x + dir * k, t)
              ..lineTo(x, t)
              ..lineTo(x, b)
              ..lineTo(x + dir * k, b),
            line..strokeCap = StrokeCap.square,
          );
        }
      case PlateLook.corners:
        final k = 5 * u, r = body.deflate(u);
        for (final (x, y, dx, dy) in [(r.left, r.top, 1.0, 1.0), (r.right, r.top, -1.0, 1.0), (r.left, r.bottom, 1.0, -1.0), (r.right, r.bottom, -1.0, -1.0)]) {
          canvas.drawPath(
            Path()
              ..moveTo(x + dx * k, y)
              ..lineTo(x, y)
              ..lineTo(x, y + dy * k),
            line,
          );
        }
      case PlateLook.rails:
        // A rule above and below, each fading out toward its ends.
        final fade = LinearGradient(colors: [a.withValues(alpha: 0), a, a2, a2.withValues(alpha: 0)], stops: const [0, 0.18, 0.82, 1]).createShader(body);
        for (final y in [body.top + h * 0.06, body.bottom - h * 0.06]) {
          canvas.drawLine(Offset(body.left, y), Offset(body.right, y), line..shader = fade);
        }
      case PlateLook.block:
        // A hard shadow down and to the right, then the block and its line.
        final edge = s.border ?? (s.neutral ? ink : const Color(0xFF0B0B0F));
        canvas.drawPath(outline.shift(Offset(2.4 * u, 2.4 * u)), Paint()..color = edge);
        _fill(canvas, body, outline, rnd, a);
        canvas.drawPath(outline, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * u
          ..strokeJoin = StrokeJoin.miter
          ..color = edge);
      case PlateLook.sticker:
        canvas.drawPath(outline.shift(Offset(0, 1.6 * u)), _glow(const Color(0x73000000), 2.6 * u));
        canvas.drawPath(outline, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.6 * u
          ..strokeJoin = StrokeJoin.round
          ..color = s.border ?? const Color(0xFFFFFFFF));
        _fill(canvas, body, outline, rnd, a);
      case PlateLook.bar:
        final inner = Rect.fromLTRB(body.left + 1.5 * u, body.top + h * 0.06, body.right, body.bottom - h * 0.06);
        canvas.drawRect(inner, Paint()..shader = LinearGradient(colors: [a.withValues(alpha: s.fillA > 0 ? s.fillA : 0.24), a.withValues(alpha: 0)]).createShader(inner));
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(body.left, inner.top, 3 * u, inner.height), Radius.circular(1.5 * u)), Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [a, a2]).createShader(inner));
      case PlateLook.glow:
        canvas.drawRRect(RRect.fromRectAndRadius(body.deflate(h * 0.14), Radius.circular(h / 2)), _glow(a.withValues(alpha: s.fillA > 0 ? s.fillA : 0.6), h * 0.3));
      case PlateLook.dots:
        canvas.drawCircle(Offset(body.left + f * 0.32, cy), 2.3 * u, Paint()..color = a);
        canvas.drawCircle(Offset(body.right - f * 0.32, cy), 2.3 * u, Paint()..color = a2);
    }
    if (fused) _cap(canvas, cap);
    if (s.cap == PlateCap.icon) {
      final box = Rect.fromCenter(center: Offset(start - f * 0.28 - f * 0.55, cy), width: f * 1.1, height: f * 1.1);
      final mark = glyphPath(s.glyph, box.center, box.width, pips: s.pips);
      if (mark == null) {
        _emblem(canvas, box);
      } else {
        canvas.drawPath(mark, Paint()..color = a);
      }
    }
    for (final x in s.fx) {
      _front(canvas, x, body, cap, rnd);
    }
  }

  /// The plate's shape filled: a soft shadow where it is lifted, its panel, a wash of its accent, its pattern, a gloss.
  void _fill(Canvas canvas, Rect b, Path o, math.Random rnd, Color a) {
    final h = b.height;
    if (s.lift) canvas.drawPath(o.shift(Offset(0, h * 0.07)), _glow(const Color(0x59000000), h * 0.09));
    final moving = _shaderPaint(b);
    if (moving != null) {
      canvas.drawPath(o, moving);
    } else if (s.panel.isNotEmpty) {
      canvas.drawPath(
        o,
        Paint()
          ..shader = LinearGradient(
            begin: s.vertical ? Alignment.topCenter : Alignment.centerLeft,
            end: s.vertical ? Alignment.bottomCenter : Alignment.centerRight,
            colors: s.panel.length == 1 ? [s.panel.first, s.panel.first] : s.panel,
          ).createShader(b),
      );
    }
    if (s.fillA > 0) canvas.drawPath(o, Paint()..color = a.withValues(alpha: s.fillA));
    if (s.pattern == PanelPattern.none && !s.gloss) return;
    canvas.save();
    canvas.clipPath(o);
    _pattern(canvas, b, rnd);
    if (s.gloss) {
      final top = Rect.fromLTRB(b.left, b.top, b.right, b.center.dy);
      canvas.drawRect(top, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x47FFFFFF), Color(0x0AFFFFFF)]).createShader(top));
    }
    canvas.restore();
  }

  /// The line round the plate: a colour of its own, or its accent at [NameplateStyle.borderA]; none where neither.
  void _border(Canvas canvas, Path o, Rect b, Color a, double u) {
    final c = s.border ?? (s.borderA > 0 ? a.withValues(alpha: s.borderA) : null);
    if (c == null) return;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.borderWidth * u
      ..strokeJoin = StrokeJoin.round
      ..color = c;
    if (s.border2 != null) p.shader = LinearGradient(colors: [c, s.border2!]).createShader(b);
    canvas.drawPath(s.dashed ? _dashed(o, 3.4 * u, 2.6 * u) : o, p);
  }

  @override
  bool shouldRepaint(_InlinePainter old) => old.s != s || old.plate != plate || old.left != left || old.start != start || old.end != end || old.ink != ink || old.right != right || old.shader != shader || old.moving != moving || NameTag.debugTime != null;
}
