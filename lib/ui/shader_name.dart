/// The gift name effects drawn by GPU shaders (shaders/names/<id>.frag; Matt, 2026-11-30: "come up with 5 new name
/// effects I can give out to people that show up as locked but can be gifted through the admin panel", chosen from
/// the "Gift Name Effects" preview page: Prism, Embers, Nebula, Quantum, Ghost Trail and eighteen more).
///
/// One widget runs any of them, made to be drawn many times over (a name on every message in a busy chat), as the Ion
/// Thruster is (lib/ui/ion_name.dart):
/// - Each effect is one shader, loaded the first time anyone shows it and kept for the app's life.
/// - The name is drawn once, white, into a picture ([_Masks]), shared by every place the same name shows at the same
///   size; the shader works out everything else from that picture and the time.
/// - Every effect runs on the Ion Thruster's one clock ([IonClock], 30 frames a second, only while one is shown), and
///   each name repaints inside its own [RepaintBoundary].
/// - Where motion is turned down it stands still. Where the shader can't run (or before it has loaded), the name alone.
///
/// The name keeps its own size in the layout; the effect is drawn over a box round it (glows, flames, rays and hearts
/// reach past the letters), a little over what is beside it, as a flame or a glow would be.
library;

import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import 'ion_name.dart' show IonClock;

/// The shaders, loaded once each, by effect id.
class _Programs {
  static final _loaded = <String, ui.FragmentProgram>{};
  static final _asked = <String>{};
  static final changed = ValueNotifier<int>(0);

  static ui.FragmentProgram? of(String id) {
    final p = _loaded[id];
    if (p != null || _asked.contains(id)) return p;
    _asked.add(id);
    ui.FragmentProgram.fromAsset(ShaderNameText.assetOf(id)).then((p) {
      _loaded[id] = p;
      changed.value++;
    }, onError: (Object _) {
      // No shader here: the name alone.
    });
    return null;
  }
}

/// The names drawn white into pictures, kept by text, style, width and pixel ratio, the most recently used [most]. One
/// that falls out is not disposed: a name still on screen may be drawing it, and it is freed once nothing holds it.
class _Masks {
  static final _kept = LinkedHashMap<String, ({ui.Image image, Size size})>();
  static const most = 96;

  static ({ui.Image image, Size size}) of({required String text, required TextStyle style, required int maxLines, required double maxWidth, required double dpr, required TextScaler scaler}) {
    final key = '$text|${style.fontSize}|${style.fontWeight}|${style.fontFamily}|${style.letterSpacing}|${maxWidth.floor()}|$maxLines|$dpr|${scaler.scale(10)}';
    final had = _kept.remove(key);
    if (had != null) return _kept[key] = had;
    final tp = TextPainter(
      text: TextSpan(text: text, style: style.copyWith(color: const Color(0xFFFFFFFF), foreground: null, background: null, shadows: const [])),
      maxLines: maxLines,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: maxWidth.isFinite ? math.max(0, maxWidth) : double.infinity);
    final size = Size(tp.width, tp.height);
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(dpr);
    tp.paint(c, Offset.zero);
    final image = rec.endRecording().toImageSync(math.max(1, (size.width * dpr).ceil()), math.max(1, (size.height * dpr).ceil()));
    tp.dispose();
    final made = (image: image, size: size);
    _kept[key] = made;
    while (_kept.length > most) {
      _kept.remove(_kept.keys.first);
    }
    return made;
  }

  @visibleForTesting
  static int get count => _kept.length;
  @visibleForTesting
  static void clear() => _kept.clear();
}

/// For a test: how many names are kept drawn, and forgetting them.
@visibleForTesting
int shaderMasksKept() => _Masks.count;
@visibleForTesting
void shaderMasksClear() => _Masks.clear();

/// [text] in [style] with the gift name effect [effect] (an id: shaders/names/<effect>.frag). As big as the text in the
/// layout, read as the text by a screen reader; the effect is drawn over it and round it.
class ShaderNameText extends StatefulWidget {
  const ShaderNameText(this.text, {super.key, required this.effect, required this.style, this.maxLines = 1});
  final String text;
  final String effect;
  final TextStyle style;
  final int maxLines;

  /// Where effect [id]'s shader is among the app's assets.
  static String assetOf(String id) => 'shaders/names/$id.frag';

  /// How far the effect is drawn past the name on each side, for a name [fs] tall: its box is the name's proportions on
  /// the preview page (a name 80 pixels tall in a box 220 tall, with room either side).
  static ({double h, double v}) reachOf(double fs) => (h: fs * 1.2, v: fs * .8);

  @override
  State<ShaderNameText> createState() => _ShaderNameTextState();
}

class _ShaderNameTextState extends State<ShaderNameText> {
  ui.FragmentShader? _shader;
  String? _for;
  bool _moving = false, _attached = false;

  @override
  void initState() {
    super.initState();
    _Programs.changed.addListener(_programs);
    _programs();
  }

  void _programs() {
    if (_for == widget.effect && _shader != null) return;
    final p = _Programs.of(widget.effect);
    if (p == null) return;
    _shader?.dispose();
    _shader = p.fragmentShader();
    _for = widget.effect;
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(ShaderNameText old) {
    super.didUpdateWidget(old);
    if (old.effect != widget.effect) {
      _shader?.dispose();
      _shader = null;
      _for = null;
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
    final t = context.tokens;
    final style = widget.style;
    return Stack(clipBehavior: Clip.none, children: [
      // The text itself, clear: its layout, its baseline and what a screen reader says.
      Text(widget.text, maxLines: widget.maxLines, overflow: TextOverflow.ellipsis, style: style.copyWith(color: const Color(0x00000000), shadows: const [])),
      Positioned.fill(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              key: ValueKey('shader-name-${widget.effect}'),
              painter: _ShaderNamePainter(
                text: widget.text,
                style: style,
                maxLines: widget.maxLines,
                light: !t.isDark,
                ink: style.color ?? t.color('app-ink'),
                dpr: MediaQuery.devicePixelRatioOf(context),
                scaler: MediaQuery.textScalerOf(context),
                shader: _for == widget.effect ? _shader : null,
                moving: _moving,
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _ShaderNamePainter extends CustomPainter {
  _ShaderNamePainter({
    required this.text,
    required this.style,
    required this.maxLines,
    required this.light,
    required this.ink,
    required this.dpr,
    required this.scaler,
    required this.shader,
    required this.moving,
  }) : super(repaint: moving ? IonClock.instance : null);

  final String text;
  final TextStyle style;
  final int maxLines;
  final bool light;
  final Color ink;
  final double dpr;
  final TextScaler scaler;
  final ui.FragmentShader? shader;
  final bool moving;

  @override
  void paint(Canvas canvas, Size size) {
    final fs = scaler.scale(style.fontSize ?? 14);
    final name = _Masks.of(text: text, style: style, maxLines: maxLines, maxWidth: size.width, dpr: dpr, scaler: scaler);
    final top = (size.height - name.size.height) / 2;
    final s = shader;
    if (s == null) {
      // Before the shader is here, or where it can't run: the name, in the page's ink.
      canvas.drawImageRect(
        name.image,
        Offset.zero & Size(name.image.width.toDouble(), name.image.height.toDouble()),
        Rect.fromLTWH(0, top, name.size.width, name.size.height),
        Paint()..colorFilter = ColorFilter.mode(ink, BlendMode.srcIn),
      );
      return;
    }
    final reach = ShaderNameText.reachOf(fs);
    final box = Rect.fromLTRB(-reach.h, top - reach.v, name.size.width + reach.h, top + name.size.height + reach.v);
    // A preview pixel: that page drew its names 80 of them tall.
    final unit = fs / 80;
    // The name's picture in the box, in preview pixels with y up.
    final x0 = (0 - box.left) / unit, x1 = (name.size.width - box.left) / unit;
    final yBottom = (box.bottom - (top + name.size.height)) / unit, yTop = (box.bottom - top) / unit;
    // Kept small: a GPU's floats lose digits on big numbers (lib/ui/ion_name.dart).
    final time = moving ? IonClock.instance.seconds % 1000 : 1.5;
    s
      ..setFloat(0, box.width)
      ..setFloat(1, box.height)
      ..setFloat(2, box.left)
      ..setFloat(3, box.top)
      ..setFloat(4, unit)
      ..setFloat(5, x0)
      ..setFloat(6, yBottom)
      ..setFloat(7, x1)
      ..setFloat(8, yTop)
      ..setFloat(9, time)
      ..setFloat(10, light ? 1 : 0)
      ..setImageSampler(0, name.image);
    canvas.drawRect(box, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(_ShaderNamePainter old) =>
      old.text != text || old.style != style || old.maxLines != maxLines || old.light != light || old.ink != ink || old.dpr != dpr || old.shader != shader || old.moving != moving || old.scaler != scaler;
}
