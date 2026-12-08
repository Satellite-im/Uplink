/// A ring that fills as an allowance is used (Matt, 2026-12-08: "in app show a meter with the usage and plan for us to
/// be able to bill users at some point for additional usage"): the free part in the section's hue, a bought part after
/// it in a second colour, and the rest of the ring the track. With bought data a small mark on the ring shows where the
/// free part ends. It fills clockwise from the top, and the other way where the page reads right to left.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import 'semantic_colors.dart';
import 'settings_kit.dart' show settingsHue;
import 'settings_type.dart';

/// [bytes] as a meter says them, in the decimal units a data plan is sold in: "1.2 GB", "340 MB", "12 KB".
String meterBytes(int bytes) {
  const k = 1000, m = k * k, g = m * k;
  String one(double v) => v >= 100 || v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
  if (bytes >= g) return '${one(bytes / g)} GB';
  if (bytes >= m) return '${one(bytes / m)} MB';
  return '${(bytes / k).ceil()} KB';
}

class UsageMeter extends StatelessWidget {
  const UsageMeter({super.key, required this.used, required this.free, this.extra = 0, this.size, this.center, this.semanticLabel});

  /// What is used, both parts together.
  final int used;

  /// The free allowance, used first.
  final int free;

  /// The bought allowance on top of [free].
  final int extra;

  /// The ring's side; 9rem where not given.
  final double? size;

  /// What stands inside the ring.
  final Widget? center;
  final String? semanticLabel;

  int get limit => free + extra;
  int get usedFree => math.min(used, free);
  int get usedBought => math.max(0, math.min(used - free, extra));

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final side = size ?? t.lenOf('9rem');
    final full = limit > 0 && used >= limit;
    final ring = CustomPaint(
      size: Size.square(side),
      painter: _RingPainter(
        free: limit <= 0 ? 0 : usedFree / limit,
        bought: limit <= 0 ? 0 : usedBought / limit,
        boundary: extra > 0 && limit > 0 ? free / limit : null,
        width: side * 0.09,
        track: t.color('app-paper-3'),
        freeInk: full ? t.danger : settingsHue(t),
        boughtInk: full ? t.danger : t.info,
        mark: t.color('app-ink-3'),
        mirrored: Directionality.of(context) == TextDirection.rtl,
      ),
      child: SizedBox.square(dimension: side, child: center == null ? null : Center(child: Padding(padding: EdgeInsets.all(side * 0.16), child: center))),
    );
    return Semantics(
      container: true,
      label: semanticLabel,
      child: semanticLabel == null ? ring : ExcludeSemantics(child: ring),
    );
  }
}

/// The words a meter's middle usually holds: what is used, large, and of how much under it.
class UsageMeterWords extends StatelessWidget {
  const UsageMeterWords({super.key, required this.big, required this.small});
  final String big, small;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(big, textAlign: TextAlign.center, style: pageText(t, t.fontSize('xl'), weight: 'semibold', color: t.color('app-ink')).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        Text(small, textAlign: TextAlign.center, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.free, required this.bought, required this.boundary, required this.width, required this.track, required this.freeInk, required this.boughtInk, required this.mark, required this.mirrored});

  /// Shares of the whole ring, 0 to 1.
  final double free, bought;
  final double? boundary;
  final double width;
  final Color track, freeInk, boughtInk, mark;
  final bool mirrored;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: (size.shortestSide - width) / 2);
    final dir = mirrored ? -1.0 : 1.0;
    const top = -math.pi / 2;
    Paint stroke(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = c;
    canvas.drawArc(rect, 0, math.pi * 2, false, stroke(track)..strokeCap = StrokeCap.butt);
    final f = free.clamp(0.0, 1.0), b = bought.clamp(0.0, 1.0 - f);
    if (b > 0) canvas.drawArc(rect, top + dir * f * math.pi * 2, dir * b * math.pi * 2, false, stroke(boughtInk));
    if (f > 0) canvas.drawArc(rect, top, dir * f * math.pi * 2, false, stroke(freeInk));
    final edge = boundary;
    if (edge != null && edge > 0 && edge < 1) {
      final a = top + dir * edge * math.pi * 2;
      final c = rect.center, r = rect.width / 2;
      final inner = c + Offset(math.cos(a), math.sin(a)) * (r - width * 0.9), outer = c + Offset(math.cos(a), math.sin(a)) * (r + width * 0.9);
      canvas.drawLine(inner, outer, Paint()
        ..color = mark
        ..strokeWidth = math.max(1.5, width * 0.18)
        ..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.free != free || old.bought != bought || old.boundary != boundary || old.width != width || old.track != track || old.freeInk != freeInk || old.boughtInk != boughtInk || old.mark != mark || old.mirrored != mirrored;
}
