/// The profile picture decorations and profile effects drawn by GPU shaders (`shaders/decorations/<id>.frag`,
/// `shaders/effects/<id>.frag`; Matt, 2026-12-01, chosen from the "Decorations and Profile Effects" preview page and sold in
/// the shop).
///
/// Each one plays when a profile is looked at, then winds down, rests, and comes back (Matt: "the effects should play
/// and then fade out when looking at a profile picture then after some time fade back in and animate again, make the
/// fade dynamic to the animations instead of making them simply opacity filters in and out"). The wind-down is the
/// effect's own, in its shader: flames die down to the rim, Saturn's rings tip edge-on, meteors stop setting out while
/// those already falling finish. The widget only says how far into its [ShaderCycle] it is (`uC`).
///
/// Made to be cheap, as the name effects are (lib/ui/shader_name.dart): one shader per piece, loaded once and kept;
/// every one on the Ion Thruster's one clock ([IonClock], 30 frames a second, only while one shows), each in its own
/// [RepaintBoundary]; a decoration at rest isn't drawn at all. Where motion is turned down it stands still at its
/// fullest; where the shader can't run (or before it has loaded), nothing.
library;

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../me/cosmetics.dart';
import 'ion_name.dart' show IonClock;

/// The cycle every piece runs, in seconds, as the shaders have it (life() in each): played at its fullest, wound down,
/// at rest, wound back up.
class ShaderCycle {
  ShaderCycle._();
  static const play = 7.0, down = 2.2, rest = 7.0, up = 1.8;
  static const period = play + down + rest + up;

  /// Where a piece begins when it first shows: just into its play, so it is seen whole at once.
  static const start = 0.5;

  /// Whether a decoration is fully at rest [c] seconds into its cycle, with nothing of it drawn (a little after its
  /// wind-down ends, since its parts go down one after another, and before its wind-up begins).
  static bool quiet(double c) {
    final k = c % period;
    return k > play + down + 1.2 && k < play + down + rest - 0.05;
  }
}

/// The shaders, loaded once each, by asset.
class _Programs {
  static final _loaded = <String, ui.FragmentProgram>{};
  static final _asked = <String>{};
  static final changed = ValueNotifier<int>(0);

  static ui.FragmentProgram? of(String asset) {
    final p = _loaded[asset];
    if (p != null || _asked.contains(asset)) return p;
    _asked.add(asset);
    ui.FragmentProgram.fromAsset(asset).then((p) {
      _loaded[asset] = p;
      changed.value++;
    }, onError: (Object _) {
      // No shader here: nothing drawn.
    });
    return null;
  }
}

/// The piece [id] of [kind] (a decoration or a profile effect) drawn by its shader: a decoration round a picture
/// [face] across, reaching past it on every side ([reachOf]); an effect over all of what holds it. Never takes a touch.
class ShaderCosmetic extends StatefulWidget {
  const ShaderCosmetic({super.key, required this.kind, required this.id, this.face = 0});
  final CosmeticKind kind;
  final String id;

  /// For a decoration: how wide the picture is.
  final double face;

  /// Where piece [id] of [kind]'s shader is among the app's assets.
  static String assetOf(CosmeticKind kind, String id) => 'shaders/${kind.folder}/$id.frag';

  /// How wide a decoration's box is for a picture [face] across: the picture is .6 of it, as on the preview page.
  static double boxOf(double face) => face / 0.6;

  /// How far a decoration reaches past a picture [face] across, on each side.
  static double reachOf(double face) => (boxOf(face) - face) / 2;

  /// For a test: every piece held this many seconds into its cycle, to see a moment of its winding down or up.
  @visibleForTesting
  static double? holdAt;

  @override
  State<ShaderCosmetic> createState() => _ShaderCosmeticState();
}

class _ShaderCosmeticState extends State<ShaderCosmetic> {
  ui.FragmentShader? _shader;
  String? _for;
  bool _moving = false, _attached = false;

  /// The clock's time when this began showing: its cycle is counted from it.
  double _began = 0;

  String get _asset => ShaderCosmetic.assetOf(widget.kind, widget.id);

  @override
  void initState() {
    super.initState();
    _Programs.changed.addListener(_programs);
    _programs();
  }

  void _programs() {
    if (_for == _asset && _shader != null) return;
    final p = _Programs.of(_asset);
    if (p == null) return;
    _shader?.dispose();
    _shader = p.fragmentShader();
    _for = _asset;
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(ShaderCosmetic old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id || old.kind != widget.kind) {
      _shader?.dispose();
      _shader = null;
      _for = null;
      _began = IonClock.instance.seconds;
      _programs();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _moving = !(MediaQuery.disableAnimationsOf(context) || context.tokens.reducedMotion);
    if (_moving && !_attached) {
      IonClock.instance.attach();
      _attached = true;
      _began = IonClock.instance.seconds;
    } else if (!_moving && _attached) {
      IonClock.instance.detach();
      _attached = false;
    }
  }

  @override
  void dispose() {
    _Programs.changed.removeListener(_programs);
    if (_attached) IonClock.instance.detach();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final decoration = widget.kind == CosmeticKind.decoration;
    final paint = RepaintBoundary(
      child: CustomPaint(
        size: decoration ? Size.square(ShaderCosmetic.boxOf(widget.face)) : Size.infinite,
        painter: _ShaderCosmeticPainter(shader: _for == _asset ? _shader : null, moving: _moving, began: _began, decoration: decoration),
      ),
    );
    return IgnorePointer(child: paint);
  }
}

class _ShaderCosmeticPainter extends CustomPainter {
  _ShaderCosmeticPainter({required this.shader, required this.moving, required this.began, required this.decoration})
      : super(repaint: moving ? IonClock.instance : null);

  final ui.FragmentShader? shader;
  final bool moving;
  final double began;
  final bool decoration;

  @override
  void paint(Canvas canvas, Size size) {
    final s = shader;
    if (s == null || size.isEmpty) return;
    final now = IonClock.instance.seconds;
    // Seconds into its cycle (below 0: held at its fullest, where motion is turned down).
    final c = ShaderCosmetic.holdAt ?? (moving ? (now - began + ShaderCycle.start) % ShaderCycle.period : -1.0);
    if (moving && decoration && ShaderCycle.quiet(c)) return;
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, 0)
      ..setFloat(3, 0)
      // Kept small: a GPU's floats lose digits on big numbers (lib/ui/ion_name.dart).
      ..setFloat(4, moving ? now % 1000 : 1.5)
      ..setFloat(5, c);
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(_ShaderCosmeticPainter old) => old.shader != shader || old.moving != moving || old.began != began || old.decoration != decoration;
}
