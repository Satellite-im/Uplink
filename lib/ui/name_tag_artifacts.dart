part of 'name_tags.dart';

// Left-hand artifacts (Matt, 2026-12-02: "Generate 40 more uniquely different high detail left hand objects dont put
// too much effort into the actual plates yet as we will flesh that out when we pick the left hand artifacts"; before
// that, "they dont all need to be wings some can be other fun fantasy items and space themed items ... also include
// other game like styles like cybernetics and more"). Each is a [PlateSig] drawn in the room at the plate's left,
// about 1.4 plate heights wide and 1.25 high, round [_Art._o]: fantasy pieces (name_tag_art_fantasy.dart), cybernetic
// ones (name_tag_art_cyber.dart), space (name_tag_art_space.dart) and a game's loot (name_tag_art_game.dart). They are
// in the plate's accents, its metal ([NameplateStyle.rim]) and face, and its third shade where one is given.

/// What the artifacts draw with.
extension _Art on _Sig {
  /// The middle of the room at the plate's left.
  Offset get _o => Offset(h * 0.7, cy);

  /// The plate's third shade, between its accents where it has none.
  Color get _a3 => s.shade3 ?? Color.lerp(a, a2, 0.5)!;

  Color _dk(Color x, [double t = 0.5]) => Color.lerp(x, _Sig._black, t)!;
  Color _lt(Color x, [double t = 0.5]) => Color.lerp(x, _Sig._white, t)!;

  Paint _fl(Color col) => Paint()..color = col;

  Paint _ln(Color col, double w, {StrokeCap cap = StrokeCap.round}) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(0.4, w)
    ..strokeCap = cap
    ..strokeJoin = StrokeJoin.round
    ..color = col;

  Paint _lin(Rect r, List<Color> cols, {Alignment begin = Alignment.topCenter, Alignment end = Alignment.bottomCenter, List<double>? stops}) =>
      Paint()..shader = LinearGradient(begin: begin, end: end, colors: cols, stops: stops).createShader(r);

  Paint _rad(Rect r, List<Color> cols, {Alignment center = Alignment.center, double radius = 0.5, List<double>? stops}) =>
      Paint()..shader = RadialGradient(center: center, radius: radius, colors: cols, stops: stops).createShader(r);

  /// The point [d] from [from] toward [ang] (radians, 0 to the right, growing clockwise).
  Offset _at(Offset from, double ang, double d) => from + Offset(math.cos(ang), math.sin(ang)) * d;

  /// [v] turned by [t].
  Offset _turned(Offset v, double t) => Offset(v.dx * math.cos(t) - v.dy * math.sin(t), v.dx * math.sin(t) + v.dy * math.cos(t));

  Path _poly(List<Offset> pts, {bool close = true}) {
    final p = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final q in pts.skip(1)) {
      p.lineTo(q.dx, q.dy);
    }
    if (close) p.close();
    return p;
  }

  Path _circ(Offset ctr, double r) => Path()..addOval(Rect.fromCircle(center: ctr, radius: r));

  /// A regular polygon of [n] corners, [r] to each, the first toward [rot], squashed by [squash] up and down.
  Path _ngon(Offset ctr, int n, double r, {double rot = -math.pi / 2, double squash = 1}) =>
      _poly([for (var i = 0; i < n; i++) Offset(ctr.dx + r * math.cos(rot + i * 2 * math.pi / n), ctr.dy + r * squash * math.sin(rot + i * 2 * math.pi / n))]);

  /// A star of [n] points, [ro] to its points and [ri] to the notches between them.
  Path _starP(Offset ctr, int n, double ro, double ri, {double rot = -math.pi / 2}) => _poly([for (var i = 0; i < n * 2; i++) _at(ctr, rot + i * math.pi / n, i.isEven ? ro : ri)]);

  /// A band along [pts], [w0] wide at its start narrowing (or widening) to [w1] at its end.
  Path _tube(List<Offset> pts, double w0, double w1) {
    final left = <Offset>[], right = <Offset>[];
    for (var i = 0; i < pts.length; i++) {
      final n = _normal(pts, i);
      final w = (w0 + (w1 - w0) * i / (pts.length - 1)) / 2;
      left.add(pts[i] + n * w);
      right.add(pts[i] - n * w);
    }
    return _poly([...left, ...right.reversed]);
  }

  /// The unit normal of the line through [pts] at its [i]th point.
  Offset _normal(List<Offset> pts, int i) {
    final d = pts[math.min(pts.length - 1, i + 1)] - pts[math.max(0, i - 1)];
    final len = d.distance == 0 ? 1.0 : d.distance;
    return Offset(-d.dy / len, d.dx / len);
  }

  /// Points along a cubic curve from [p0] to [p3].
  List<Offset> _curve(Offset p0, Offset p1, Offset p2, Offset p3, [int n = 24]) => [
        for (var i = 0; i <= n; i++)
          () {
            final t = i / n, u = 1 - t;
            return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t);
          }()
      ];

  /// A line of light: a soft glow, the line, a bright core.
  void _neon(Path p, Color col, double w) {
    c.drawPath(p, glow(col.withValues(alpha: 0.7), w * 1.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 2.4);
    c.drawPath(p, _ln(col, w));
    c.drawPath(p, _ln(_lt(col, 0.75), w * 0.4));
  }

  /// A solid part: its shadow, its dark edge and fill, light caught along its top.
  void _solid(Path p, Paint fill, {bool lit = true, double? stroke, bool shade = true}) {
    if (shade) shadow(p);
    part(p, fill, stroke: stroke);
    if (lit) catchLight(p, p.getBounds());
  }

  /// A solid part in polished metal, the piece's own where [m] is null.
  void _metal(Path p, {List<Color>? m, bool diagonal = false, bool lit = true, bool shade = true, double? stroke}) =>
      _solid(p, chrome(p.getBounds(), m: m, diagonal: diagonal), lit: lit, shade: shade, stroke: stroke);

  /// A soft round glow.
  void _halo(Offset at, double r, Color col, [double alpha = 0.7]) => c.drawCircle(at, r, glow(col.withValues(alpha: alpha), r * 0.5));

  /// A four-pointed glint, glowing.
  void _glint(Offset at, double k, [Color? col]) {
    c.drawCircle(at, k * 0.6, glow((col ?? a2).withValues(alpha: 0.8), k * 0.5));
    c.drawPath(_sparkle(at, k), _fl(_lt(col ?? a2, 0.75)));
  }

  /// A cut jewel at [at], [k] across, in [col]: its facets lit from above, a glint on it.
  void _jewel(Offset at, double k, Color col) {
    final r = k / 2;
    final outer = _ngon(at, 6, r, rot: 0, squash: 0.85);
    _halo(at, r * 1.6, col, 0.55);
    part(outer, _rad(Rect.fromCircle(center: at, radius: r), [_lt(col, 0.7), col, _dk(col, 0.45)], center: const Alignment(-0.3, -0.4), radius: 0.9), stroke: math.max(0.6, h * 0.03));
    c.drawPath(_ngon(at, 6, r * 0.5, rot: 0, squash: 0.85), _ln(_lt(col, 0.6).withValues(alpha: 0.7), h * 0.012));
    c.drawPath(_sparkle(at.translate(-r * 0.3, -r * 0.3), r * 0.55), _fl(const Color(0xE6FFFFFF)));
  }

  /// Draws [draw] with the canvas moved to [at] and turned by [ang].
  void _local(Offset at, double ang, void Function() draw) {
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(ang);
    draw();
    c.restore();
  }

  /// The artifact behind the plate, where it has a part there.
  void artifactBehind() {
    switch (s.sig!) {
      case PlateSig.pulsar:
        _pulsarBeams();
      default:
        break;
    }
  }

  /// The artifact over the plate's left end.
  void artifact() {
    switch (s.sig!) {
      case PlateSig.rune:
        _rune();
      case PlateSig.orb:
        _scry();
      case PlateSig.dragoneye:
        _dragonEye();
      case PlateSig.horns:
        _horns();
      case PlateSig.skull:
        _skull();
      case PlateSig.rose:
        _rose();
      case PlateSig.hourglass:
        _hourglass();
      case PlateSig.lantern:
        _lantern();
      case PlateSig.chalice:
        _chalice();
      case PlateSig.quill:
        _quill();
      case PlateSig.oni:
        _oni();
      case PlateSig.lotus:
        _lotus();
      case PlateSig.crescent:
        _crescent();
      case PlateSig.visor:
        _visor();
      case PlateSig.chip:
        _chip();
      case PlateSig.optic:
        _optic();
      case PlateSig.reticle:
        _reticle();
      case PlateSig.hazard:
        _hazard();
      case PlateSig.cell:
        _cell();
      case PlateSig.drone:
        _drone();
      case PlateSig.helix:
        _helix();
      case PlateSig.cube:
        _cube();
      case PlateSig.radar:
        _radar();
      case PlateSig.gears:
        _gears();
      case PlateSig.comet:
        _comet();
      case PlateSig.thruster:
        _thruster();
      case PlateSig.station:
        _station();
      case PlateSig.constellation:
        _constellation();
      case PlateSig.wormhole:
        _wormhole();
      case PlateSig.astrolabe:
        _astrolabe();
      case PlateSig.pulsar:
        _pulsar();
      case PlateSig.asteroid:
        _asteroid();
      case PlateSig.galaxy:
        _galaxy();
      case PlateSig.dish:
        _dish();
      case PlateSig.gate:
        _gate();
      case PlateSig.loot:
        _loot();
      case PlateSig.d20:
        _d20();
      case PlateSig.potion:
        _potion();
      case PlateSig.coin:
        _coin();
      case PlateSig.trophy:
        _trophy();
      default:
        break;
    }
  }
}
