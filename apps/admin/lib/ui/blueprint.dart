/// Uplink Admin's look: the blueprint of bluebulls (Matt, 2026-12-11: "look at the UI of bluebulls on my desktop with
/// the blueprint and square edges and how it tweaks glacier UI. Use this style UI instead of the admin dashboard and
/// try to place more on one screen"). A drafting sheet in the dark: near-black ground under a barely-there grey-blue
/// grid, cool grey linework, a steel blue used sparingly, square corners, flat hard-edged shadows, no frosted glass,
/// compact controls; panels framed by hairlines with registration marks on their corners, headed by small mono
/// capitals.
///
/// The colours are bluebulls' `blueprint` preset (its packages/glacier tokens.css, a local addition there), written as
/// Uplink writes a look (assets/css/app.css, "the looks"): the twelve greys at `:root[data-theme-preset]`, which
/// ink.css copies onto the page's `--app-gray-*`, and everything else at specificity 5, so Uplink's own screens the
/// admin shows (a circle's settings, roles, a space's chat) are drawn in it too. Laid over Uplink's sheet here
/// ([installAdminLook]) rather than in assets/, which are Uplink's own folder.
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_css.dart' show appendTokenRules;
import 'package:ghost_messaging/looks.dart' show ghostAttrs;
import 'package:glacier/glacier.dart';

const adminLookCss = '''
:root[data-theme-preset='blueprint'] {
  --glacier-gray-1: oklch(0.155 0.006 250);
  --glacier-gray-2: oklch(0.175 0.007 250);
  --glacier-gray-3: oklch(0.205 0.008 250);
  --glacier-gray-4: oklch(0.26 0.011 250);
  --glacier-gray-5: oklch(0.32 0.013 250);
  --glacier-gray-6: oklch(0.45 0.016 250);
  --glacier-gray-7: oklch(0.56 0.017 250);
  --glacier-gray-8: oklch(0.64 0.017 250);
  --glacier-gray-9: oklch(0.72 0.016 250);
  --glacier-gray-10: oklch(0.79 0.014 250);
  --glacier-gray-11: oklch(0.84 0.012 250);
  --glacier-gray-12: oklch(0.95 0.006 250);
}
:root:root:root:root[data-theme-preset='blueprint'] {
  --glacier-accent-1: oklch(0.17 0.015 245);
  --glacier-accent-2: oklch(0.2 0.02 245);
  --glacier-accent-3: oklch(0.24 0.03 245);
  --glacier-accent-4: oklch(0.29 0.04 245);
  --glacier-accent-5: oklch(0.35 0.05 245);
  --glacier-accent-6: oklch(0.44 0.06 243);
  --glacier-accent-7: oklch(0.56 0.07 242);
  --glacier-accent-8: oklch(0.68 0.075 240);
  --glacier-accent-9: oklch(0.78 0.07 238);
  --glacier-accent-10: oklch(0.84 0.06 236);
  --glacier-accent-11: oklch(0.84 0.065 236);
  --glacier-accent-12: oklch(0.95 0.025 236);

  --glacier-bg: var(--glacier-gray-1);
  --glacier-surface: oklch(0.17 0.007 250);
  --glacier-surface-raised: oklch(0.2 0.008 250);
  --glacier-surface-sunken: oklch(0.13 0.005 250);
  --glacier-overlay: oklch(0.06 0.004 250 / 0.72);
  --glacier-hover: oklch(0.85 0.015 250 / 0.09);
  --glacier-active: oklch(0.85 0.015 250 / 0.15);
  --glacier-selection: oklch(0.78 0.07 238 / 0.3);
  --glacier-border-subtle: oklch(0.8 0.018 250 / 0.16);
  --glacier-border: oklch(0.8 0.018 250 / 0.34);
  --glacier-border-strong: oklch(0.85 0.016 250 / 0.55);
  --glacier-text: var(--glacier-gray-12);
  --glacier-text-muted: var(--glacier-gray-11);
  --glacier-text-subtle: var(--glacier-gray-9);
  --glacier-text-disabled: var(--glacier-gray-7);
  --glacier-glass-thin: oklch(0.17 0.007 250 / 0.92);
  --glacier-glass-regular: oklch(0.175 0.007 250 / 0.96);
  --glacier-glass-thick: oklch(0.175 0.007 250 / 0.98);
  --glacier-glass-border: oklch(0.8 0.018 250 / 0.3);
  --glacier-glass-highlight: oklch(1 0 0 / 0);
  --glacier-glass-blur-scale: 0;
  --glacier-glass-saturate: 1;

  --glacier-accent-solid: var(--glacier-accent-9);
  --glacier-accent-solid-hover: var(--glacier-accent-10);
  --glacier-accent-soft: oklch(0.78 0.07 238 / 0.14);
  --glacier-accent-soft-hover: oklch(0.78 0.07 238 / 0.22);
  --glacier-accent-border: oklch(0.78 0.07 238 / 0.6);
  --glacier-accent-text: var(--glacier-accent-11);
  --glacier-accent-contrast: oklch(0.16 0.01 250);
  --glacier-focus-ring: oklch(0.84 0.06 236);
  --glacier-segment-track: oklch(0.13 0.005 250);
  --glacier-segment-thumb: oklch(0.34 0.016 250);
  --glacier-slider-thumb: var(--glacier-gray-12);

  --glacier-danger-solid: oklch(0.68 0.2 27);
  --glacier-danger-soft: oklch(0.68 0.2 27 / 0.2);
  --glacier-danger-border: oklch(0.75 0.17 28 / 0.85);
  --glacier-danger-text: oklch(0.79 0.15 30);
  --glacier-danger-contrast: oklch(0.995 0 0);
  --glacier-success-solid: oklch(0.8 0.19 145);
  --glacier-success-soft: oklch(0.8 0.19 145 / 0.16);
  --glacier-success-text: oklch(0.86 0.17 142);
  --glacier-success-contrast: oklch(0.16 0.01 250);
  --glacier-warning-solid: oklch(0.85 0.165 82);
  --glacier-warning-soft: oklch(0.85 0.165 82 / 0.16);
  --glacier-warning-text: oklch(0.88 0.14 85);
  --glacier-warning-contrast: oklch(0.16 0.01 250);
  --glacier-info-solid: oklch(0.76 0.08 240);
  --glacier-info-text: oklch(0.84 0.065 236);

  --glacier-radius-scale: 0;
  --glacier-control-radius: 0px;
  --glacier-shape-radius: 0px;
  --glacier-shadow-1: 1px 1px 0 oklch(0 0 0 / 0.55);
  --glacier-shadow-2: 2px 2px 0 oklch(0 0 0 / 0.6);
  --glacier-shadow-3: 3px 3px 0 oklch(0 0 0 / 0.62);
  --glacier-shadow-4: 4px 4px 0 oklch(0 0 0 / 0.65);
  --glacier-shadow-5: 6px 6px 0 oklch(0 0 0 / 0.68);

  --glacier-control-height-sm: 1.875rem;
  --glacier-control-height-md: 2.25rem;
  --glacier-control-height-lg: 2.75rem;
  --glacier-density-scale: 0.8;

  --app-ink-level: 1;
  --app-raised: var(--app-gray-3);
  --app-scrim: oklch(0 0 0 / 0.72);
  --app-rule: oklch(0.8 0.018 250 / 0.16);
  --app-accent: oklch(0.78 0.07 238);
  --app-on-accent: oklch(0.16 0.01 250);
  --app-danger: oklch(0.72 0.19 27);
  --app-online: oklch(0.8 0.19 145);
  --app-warn: oklch(0.85 0.165 82);
  --app-unread: var(--app-accent);
  --app-chosen: var(--app-accent);
  --app-info: var(--app-accent);
  --app-bubble-mine: oklch(0.78 0.07 238);
  --app-on-bubble-mine: oklch(0.16 0.01 250);
  --app-bubble-theirs: var(--app-gray-3);
  --app-bubble-rim: oklch(0.8 0.018 250 / 0.34);
  /* Circles' faces square, as everything here is (lib/ui/circles/circle_face.dart). */
  --app-face-shape: square;
  /* Uplink's main button (PairButton: signing in) in the sheet's blue, as the admin's own are. */
  --app-pair-fill: oklch(0.78 0.07 238);
  --app-on-pair-fill: oklch(0.16 0.01 250);

  --admin-grid-minor: oklch(0.75 0.03 250 / 0.035);
  --admin-grid-major: oklch(0.75 0.03 250 / 0.07);
  --admin-grid-step: 12px;
  --admin-mark: oklch(0.85 0.02 250 / 0.6);
  --admin-mark-length: 7px;
  --admin-line: oklch(0.8 0.018 250 / 0.3);
}

/*
 * Uplink's own screens shown here (a circle's settings, a space's roles, a chat) in the admin's look, not Uplink's
 * (Matt, 2026-12-11: "make sure nothing uses the default styling, it should all use the admin styling so it's
 * clear"): every section's colour is the sheet's blue, as a look that draws circles in its own colours does, and a
 * page's big title is the admin's heading size.
 */
:root:root:root:root[data-theme-preset='blueprint'] [data-hue] {
  --hue: oklch(0.78 0.07 238);
}

.admin-uplink {
  --glacier-font-size-2xl: var(--glacier-font-size-lg);
  --glacier-font-size-3xl: var(--glacier-font-size-xl);
}
''';

/// The class Uplink's own screens are drawn under here ([adminLookCss]'s `.admin-uplink`).
const adminUplink = 'admin-uplink';

final _installed = Expando<bool>();

/// [sheet] with the admin's look laid over it, once.
TokenSheet installAdminLook(TokenSheet sheet) {
  if (_installed[sheet] ?? false) return sheet;
  _installed[sheet] = true;
  appendTokenRules(sheet, TokenSheet.parse(adminLookCss).rules);
  return sheet;
}

/// The page attributes the admin is drawn with: Uplink's for this person, always dark and the blueprint, its corners
/// left square whatever Uplink's rounding is set to.
Map<String, String> adminAttrs(AppState state) => {...ghostAttrs(state, 'desktop'), 'theme': 'dark', 'theme-preset': 'blueprint'}..remove('rounding');

/// The admin's colours for what things are, retuned to read on the sheet: blue for what is chosen, and green, red and
/// amber only where they mean something (here, banned, made with the SDK).
abstract final class Ink {
  static const accent = Color(0xFF8FC1E3);
  static const online = Color(0xFF5BD97A);
  static const danger = Color(0xFFF2766B);
  static const sdk = Color(0xFFF2C14E);
  static const violet = Color(0xFFC9A6F5);
}

/// The sheet's grid and marks, read from the tokens.
@immutable
class _Lines {
  const _Lines(this.paper, this.minor, this.major, this.step, this.mark, this.markLength, this.hairline);

  factory _Lines.of(Tokens t) => _Lines(
        t.color('glacier-bg'),
        t.color('admin-grid-minor'),
        t.color('admin-grid-major'),
        t.len('admin-grid-step'),
        t.color('admin-mark'),
        t.len('admin-mark-length'),
        t.len('glacier-hairline'),
      );

  /// The sheet's own values, for what is drawn before any stylesheet is loaded (admin_notice.dart).
  static const fixed = _Lines(Color(0xFF0A0C0F), Color(0x09A0B0C1), Color(0x12A0B0C1), 12, Color(0x99C4CFDB), 7, 1);

  final Color paper, minor, major, mark;
  final double step, markLength, hairline;

  @override
  bool operator ==(Object o) => o is _Lines && o.paper == paper && o.minor == minor && o.major == major && o.mark == mark && o.step == step && o.markLength == markLength && o.hairline == hairline;

  @override
  int get hashCode => Object.hash(paper, minor, major, mark, step, markLength, hairline);
}

/// The sheet: its colour and the drafting grid behind [child], a heavier line every fifth step, anchored top left so
/// it doesn't crawl as the window is resized.
class BlueprintGround extends StatelessWidget {
  const BlueprintGround({super.key, required this.child, this.fixed = false});
  final Widget child;

  /// Drawn with no stylesheet above it.
  final bool fixed;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _GridPainter(fixed ? _Lines.fixed : _Lines.of(context.tokens)), isComplex: true, child: child);
}

class _GridPainter extends CustomPainter {
  const _GridPainter(this.lines);
  final _Lines lines;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = lines.paper);
    if (lines.step < 4) return;
    final minor = Path(), major = Path();
    var i = 0;
    for (var x = 0.0; x <= size.width; x += lines.step, i++) {
      (i % 5 == 0 ? major : minor)
        ..moveTo(x.floorToDouble() + 0.5, 0)
        ..lineTo(x.floorToDouble() + 0.5, size.height);
    }
    i = 0;
    for (var y = 0.0; y <= size.height; y += lines.step, i++) {
      (i % 5 == 0 ? major : minor)
        ..moveTo(0, y.floorToDouble() + 0.5)
        ..lineTo(size.width, y.floorToDouble() + 0.5);
    }
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas
      ..drawPath(minor, pen..color = lines.minor)
      ..drawPath(major, pen..color = lines.major);
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.lines != lines;
}

/// Registration marks on [child]'s four corners: a heavier bracket along each edge, and the frame's lines run a little
/// past the corner, as a draughtsman's do.
class BlueprintCorners extends StatelessWidget {
  const BlueprintCorners({super.key, required this.child, this.color, this.fixed = false});
  final Widget child;

  /// Drawn with no stylesheet above it.
  final bool fixed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final lines = fixed ? _Lines.fixed : _Lines.of(context.tokens);
    if (lines.markLength <= 0) return child;
    return CustomPaint(foregroundPainter: _CornerPainter(lines, color ?? lines.mark), child: child);
  }
}

class _CornerPainter extends CustomPainter {
  const _CornerPainter(this.lines, this.color);
  final _Lines lines;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final arm = lines.markLength;
    if (size.width < arm * 3 || size.height < arm * 3) return;
    final over = arm * 0.5;
    final w = lines.hairline * 1.5;
    final h = w / 2;
    final bracket = Path(), overshoot = Path();
    for (final (cx, cy, dx, dy) in [(h, h, 1.0, 1.0), (size.width - h, h, -1.0, 1.0), (h, size.height - h, 1.0, -1.0), (size.width - h, size.height - h, -1.0, -1.0)]) {
      bracket
        ..moveTo(cx + dx * arm, cy)
        ..lineTo(cx, cy)
        ..lineTo(cx, cy + dy * arm);
      overshoot
        ..moveTo(cx, cy)
        ..lineTo(cx - dx * over, cy)
        ..moveTo(cx, cy)
        ..lineTo(cx, cy - dy * over);
    }
    canvas
      ..drawPath(
        bracket,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.square
          ..color = color,
      )
      ..drawPath(
        overshoot,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = lines.hairline
          ..color = color.withValues(alpha: color.a * 0.6),
      );
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.lines != lines || old.color != color;
}

/// A dashed hairline frame around [child]: the drawing's line for what is pending or to be added.
class BlueprintDashed extends StatelessWidget {
  const BlueprintDashed({super.key, required this.child, this.color});
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return CustomPaint(foregroundPainter: _DashPainter(color ?? t.color('admin-line'), t.len('glacier-hairline')), child: child);
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color, this.hairline);
  final Color color;
  final double hairline;

  @override
  void paint(Canvas canvas, Size size) {
    final h = hairline / 2;
    final outline = Path()..addRect(Rect.fromLTRB(h, h, size.width - h, size.height - h));
    final out = Path();
    for (final ui.PathMetric m in outline.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 8) {
        out.addPath(m.extractPath(d, (d + 4).clamp(0, m.length)), Offset.zero);
      }
    }
    canvas.drawPath(
      out,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = hairline
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color || old.hairline != hairline;
}
