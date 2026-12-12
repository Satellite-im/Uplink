/// The Ion Thruster name effect (lib/me/cosmetics.dart, the Alpha cosmetic pack; Matt, 2026-11-30: "ion bare looks
/// best", then "add the sparks like plasma has", "the color of the blue flame shines on the tail end of the name fading
/// towards the first", and "make sure they're performant as well since they'll be rendered quite a bit").
///
/// A blue ion plume bursts off the last letter from a white-hot point, with shock diamonds and sparks; its light falls
/// on the name, strongest on the last letters; a heat haze shimmers faintly over the name and strongest by the flame.
///
/// Made to be drawn many times over (a name on every message in a busy chat):
/// - One GPU shader (shaders/ion_name.frag) draws all of it in a single pass: the plume, the sparks and the haze are
///   worked out from the time alone, so nothing is kept from frame to frame and nothing is made per frame.
/// - The name itself, lit, is drawn once into a picture and kept ([_NameRasters]), shared by every place the same name
///   shows at the same size (a person's messages down a chat).
/// - One clock ([IonClock]) for every Ion name on screen, running at [IonClock.fps] and only while one is shown; each
///   name repaints inside its own [RepaintBoundary], so the chat around it is never drawn again for it.
/// - Where motion is turned down it stands still: one frame, no clock.
/// - Where the shader can't run (or before it has loaded), the name, lit, and a plain plume drawn on the canvas.
library;

import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

/// The one clock every Ion name on screen runs by: started as the first is shown, stopped as the last goes, and
/// ticking [fps] times a second, which is smooth for a flicker and half the work of every frame.
///
/// It runs only while the app is in front. Every tick redraws each moving piece into its picture and then the whole
/// window, and one nameplate left on screen kept Uplink at most of a processor core for as long as it was open,
/// behind other windows too (the performance audit of 2026-12-11, finding 4; Matt's 0.13.62). In the background the
/// pieces hold the picture they had, and go on from it when the app is in front again.
class IonClock extends ChangeNotifier {
  IonClock._();
  static final instance = IonClock._();

  static const fps = 30;

  Ticker? _ticker;
  int _users = 0;
  double _offset = 0, _seconds = 0;
  int _lastFrame = -1;

  /// The time, in seconds, that the effects are drawn at.
  double get seconds => _seconds;

  /// How many names are using it, for a test.
  @visibleForTesting
  int get users => _users;

  /// Whether it is ticking, for a test.
  @visibleForTesting
  bool get running => _ticker?.isActive ?? false;

  AppLifecycleListener? _front;

  void attach() {
    _users++;
    if (_users == 1) {
      _front ??= AppLifecycleListener(onStateChange: (_) => _run());
      _run();
    }
  }

  void detach() {
    if (_users == 0) return;
    _users--;
    if (_users == 0) {
      _run();
      _front?.dispose();
      _front = null;
    }
  }

  /// In front: the window has the keyboard. Where the platform has not said (a test, the first moment), it is.
  static bool get _inFront {
    final state = SchedulerBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  /// Ticking while something uses it and the app is in front; stopped otherwise, the time kept for the next start.
  void _run() {
    final on = _users > 0 && _inFront;
    if (on == running) return;
    if (on) {
      (_ticker ??= Ticker(_tick, debugLabel: 'IonClock')).start();
    } else {
      _offset = _seconds;
      _lastFrame = -1;
      _ticker?.stop();
    }
  }

  void _tick(Duration elapsed) {
    final s = _offset + elapsed.inMicroseconds / 1e6;
    final frame = (s * fps).floor();
    if (frame == _lastFrame) return;
    _lastFrame = frame;
    _seconds = s;
    notifyListeners();
  }
}

/// What is under it moves only while [moving], and stands still otherwise, as it does under reduced motion: that is
/// what every piece on [IonClock] reads (the nameplates, the frames, the name effects). For a piece that is always
/// on screen, so that it asks for frames only while someone is looking at it.
class MovesOnlyWhen extends StatelessWidget {
  const MovesOnlyWhen({super.key, required this.moving, required this.child});
  final bool moving;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return MediaQuery(data: mq.copyWith(disableAnimations: mq.disableAnimations || !moving), child: child);
  }
}

/// The shader, loaded once for the whole app.
class _IonProgram {
  static ui.FragmentProgram? program;
  static bool _asked = false;
  static final ready = ValueNotifier<bool>(false);

  static void load() {
    if (_asked) return;
    _asked = true;
    ui.FragmentProgram.fromAsset('shaders/ion_name.frag').then((p) {
      program = p;
      ready.value = true;
    }, onError: (Object _) {
      // No shader here: the plain plume stands in.
    });
  }
}

/// The names drawn into pictures, kept by what they are (text, style, colours, width, pixel ratio), the most recently
/// used [most]. A picture that falls out is not disposed: a name still on screen may be drawing it, and it is freed
/// once nothing holds it.
class _NameRasters {
  static final _kept = LinkedHashMap<String, ({ui.Image image, Size size})>();
  static const most = 96;

  static ({ui.Image image, Size size}) of({
    required String text,
    required TextStyle style,
    required int maxLines,
    required double maxWidth,
    required Color ink,
    required Color lit,
    required double dpr,
    required TextScaler scaler,
  }) {
    final key = '$text|${style.fontSize}|${style.fontWeight}|${style.fontFamily}|${style.letterSpacing}|${ink.toARGB32()}|${lit.toARGB32()}|${maxWidth.floor()}|$maxLines|$dpr|${scaler.scale(10)}';
    final had = _kept.remove(key);
    if (had != null) return _kept[key] = had;
    final tp = TextPainter(
      text: TextSpan(text: text, style: style.copyWith(color: ink, foreground: null, background: null, shadows: const [])),
      maxLines: maxLines,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: maxWidth.isFinite ? math.max(0, maxWidth) : double.infinity);
    final size = Size(tp.width, tp.height);
    final w = math.max(1, (size.width * dpr).ceil()), h = math.max(1, (size.height * dpr).ceil());
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(dpr);
    // The flame's light on it: its own colour from the first letter to the middle, turning to the flame's blue by the last.
    c.saveLayer(Offset.zero & size, Paint());
    tp.paint(c, Offset.zero);
    c.drawRect(
      Offset.zero & size,
      Paint()
        ..blendMode = BlendMode.srcIn
        ..shader = ui.Gradient.linear(Offset.zero, Offset(size.width, 0), [ink, ink, lit], const [0, 0.4, 1]),
    );
    c.restore();
    final image = rec.endRecording().toImageSync(w, h);
    tp.dispose();
    final made = (image: image, size: size);
    _kept[key] = made;
    while (_kept.length > most) {
      _kept.remove(_kept.keys.first);
    }
    return made;
  }

  /// Forgets every picture, for a test.
  @visibleForTesting
  static void clear() => _kept.clear();

  @visibleForTesting
  static int get count => _kept.length;
}

/// For a test: how many names are kept drawn, and forgetting them.
@visibleForTesting
int ionRastersKept() => _NameRasters.count;
@visibleForTesting
void ionRastersClear() => _NameRasters.clear();

/// [text] in [style] with the Ion Thruster firing off its end. As tall as the text and as wide as it plus the plume
/// ([plumeOf]); the text itself (invisible, for its layout, its baseline and what a screen reader says) sits under the
/// drawing.
class IonNameText extends StatefulWidget {
  const IonNameText(this.text, {super.key, required this.style, this.maxLines = 1});
  final String text;
  final TextStyle style;
  final int maxLines;

  /// How far the plume reaches past a name in [style], at the text size [scaler] asks for.
  static double plumeOf(TextStyle style, TextScaler scaler) => scaler.scale(style.fontSize ?? 14) * 3.3;

  /// How much of that room the name keeps for it: less than it reaches, so its tail runs a little over what follows (a
  /// message's time), as a flame would (Matt, 2026-11-30: "make the flame overlap the content to the right just a bit").
  static double roomOf(TextStyle style, TextScaler scaler) => scaler.scale(style.fontSize ?? 14) * 1.4;

  @override
  State<IonNameText> createState() => _IonNameTextState();
}

class _IonNameTextState extends State<IonNameText> {
  ui.FragmentShader? _shader;
  bool _moving = false, _attached = false;

  @override
  void initState() {
    super.initState();
    _IonProgram.load();
    _IonProgram.ready.addListener(_programReady);
    _programReady();
  }

  void _programReady() {
    final p = _IonProgram.program;
    if (p != null && _shader == null) {
      _shader = p.fragmentShader();
      if (mounted) setState(() {});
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
    _IonProgram.ready.removeListener(_programReady);
    if (_attached) IonClock.instance.detach();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = widget.style;
    final room = IonNameText.roomOf(style, MediaQuery.textScalerOf(context));
    // White, turning to the flame's blue: never a role's colour, which the flame's light would fight (Matt, 2026-11-30:
    // "The ion thruster should make the name white and ignore the role color"). On a light look, the page's ink in its
    // place, since white would not show.
    final ink = t.isDark ? const Color(0xFFFFFFFF) : t.color('app-ink');
    final lit = t.isDark ? const Color(0xFF8CCFFF) : const Color(0xFF1F6FD6);
    return Stack(children: [
      Padding(
        padding: EdgeInsetsDirectional.only(end: room),
        child: Text(widget.text, maxLines: widget.maxLines, overflow: TextOverflow.ellipsis, style: style.copyWith(color: const Color(0x00000000), shadows: const [])),
      ),
      Positioned.fill(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              key: const ValueKey('ion-name'),
              painter: _IonPainter(
                text: widget.text,
                style: style,
                maxLines: widget.maxLines,
                ink: ink,
                lit: lit,
                dpr: MediaQuery.devicePixelRatioOf(context),
                scaler: MediaQuery.textScalerOf(context),
                shader: _shader,
                moving: _moving,
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _IonPainter extends CustomPainter {
  _IonPainter({
    required this.text,
    required this.style,
    required this.maxLines,
    required this.ink,
    required this.lit,
    required this.dpr,
    required this.scaler,
    required this.shader,
    required this.moving,
  }) : super(repaint: moving ? IonClock.instance : null);

  final String text;
  final TextStyle style;
  final int maxLines;
  final Color ink, lit;
  final double dpr;
  final TextScaler scaler;
  final ui.FragmentShader? shader;
  final bool moving;

  @override
  void paint(Canvas canvas, Size size) {
    final fs = scaler.scale(style.fontSize ?? 14);
    final plume = IonNameText.plumeOf(style, scaler), room = IonNameText.roomOf(style, scaler);
    final name = _NameRasters.of(text: text, style: style, maxLines: maxLines, maxWidth: size.width - room, ink: ink, lit: lit, dpr: dpr, scaler: scaler);
    final top = (size.height - name.size.height) / 2;
    final box = Rect.fromLTWH(0, top, name.size.width, name.size.height);
    // Kept small (it wraps every 1000 s, never noticed in a flicker): a GPU's floats lose digits on big numbers.
    final t = moving ? IonClock.instance.seconds % 1000 : 0.0;
    final s = shader;
    if (s != null) {
      // Drawn past the box by what the plume reaches beyond the room kept for it.
      final drawn = Size(size.width + plume - room, size.height);
      s
        ..setFloat(0, drawn.width)
        ..setFloat(1, size.height)
        ..setFloat(2, t)
        ..setFloat(3, box.left)
        ..setFloat(4, box.top)
        ..setFloat(5, box.right)
        ..setFloat(6, box.bottom)
        ..setFloat(7, fs)
        ..setFloat(8, moving ? 1 : 0)
        ..setImageSampler(0, name.image);
      canvas.drawRect(Offset.zero & drawn, Paint()..shader = s);
      return;
    }
    // Without the shader: the name, lit, and a plain plume.
    canvas.drawImageRect(name.image, Offset.zero & Size(name.image.width.toDouble(), name.image.height.toDouble()), box, Paint()..filterQuality = FilterQuality.medium);
    final ex = box.right + fs * 0.1, cy = box.center.dy + fs * 0.04, th = fs * 0.5;
    final flick = moving ? 0.86 + 0.14 * math.sin(t * 23) + 0.07 * math.sin(t * 61) : 0.85;
    final len = fs * 3.2 * flick;
    for (final (frac, wf, color) in const [(1.0, 1.7, Color(0x4D7850FF)), (0.85, 1.15, Color(0x9946AAFF)), (0.6, 0.62, Color(0xF2C8F0FF)), (0.28, 0.3, Color(0xFFFFFFFF))]) {
      final l = len * frac, w = th * wf;
      final path = Path()
        ..moveTo(ex, cy - w * 0.17)
        ..quadraticBezierTo(ex + l * 0.35, cy - w * 0.55, ex + l, cy)
        ..quadraticBezierTo(ex + l * 0.35, cy + w * 0.55, ex, cy + w * 0.17)
        ..close();
      canvas.drawPath(path, Paint()..shader = ui.Gradient.linear(Offset(ex, 0), Offset(ex + l, 0), [color, color.withValues(alpha: 0)]));
    }
  }

  @override
  bool shouldRepaint(_IonPainter old) =>
      old.text != text || old.style != style || old.maxLines != maxLines || old.ink != ink || old.lit != lit || old.dpr != dpr || old.shader != shader || old.moving != moving || old.scaler != scaler;
}
