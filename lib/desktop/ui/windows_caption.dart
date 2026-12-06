/// Windows' title bar, as the app's title strip has it there (lib/desktop/ui/desk_title_bar.dart; Matt, 2026-12-06:
/// "ideally just shift windows buttons down over the titlebar and adjust the content accordingly"): Windows draws no
/// title bar of its own under the strip (windows/runner/title_strip.cpp), so the strip draws minimise, maximise (or
/// restore) and close at its right as Windows does, in Windows' own icon font, the full height of the strip, close
/// turning red under the pointer; and a thin edge along its top that resizes the window, as the title bar's did.
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/words.dart';
import '../../ui/window_chrome.dart';

/// Minimise, maximise or restore, and close, side by side, each [WindowsCaptionButton.width] wide and [height] tall.
class WindowsCaptionButtons extends StatelessWidget {
  const WindowsCaptionButtons({super.key, required this.height, required this.ink});
  final double height;

  /// The colour of the signs on the strip's ground.
  final Color ink;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<WindowFrame>(
        valueListenable: MacChrome.frame,
        builder: (context, frame, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          WindowsCaptionButton(key: const ValueKey('win-minimize'), glyph: WindowsCaptionButton.minimizeGlyph, label: 'Minimize', height: height, ink: ink, active: frame.active, onPressed: MacChrome.minimize),
          // Not while the window can't be made larger (signing in, a small window of its own).
          if (frame.maximizable)
            WindowsCaptionButton(
              key: const ValueKey('win-maximize'),
              glyph: frame.maximized ? WindowsCaptionButton.restoreGlyph : WindowsCaptionButton.maximizeGlyph,
              label: frame.maximized ? 'Restore'.t : 'Maximize'.t,
              height: height,
              ink: ink,
              active: frame.active,
              onPressed: MacChrome.zoom,
            ),
          WindowsCaptionButton(key: const ValueKey('win-close'), glyph: WindowsCaptionButton.closeGlyph, label: 'Close', height: height, ink: ink, active: frame.active, close: true, onPressed: MacChrome.close),
        ]),
      );
}

/// One of the three: its sign in Windows' own icon font (Segoe Fluent Icons on Windows 11, Segoe MDL2 Assets on 10),
/// a tint under it while pointed at or pressed, red for close; the signs faint while the window isn't the active one.
class WindowsCaptionButton extends StatefulWidget {
  const WindowsCaptionButton({super.key, required this.glyph, required this.label, required this.height, required this.ink, required this.onPressed, this.active = true, this.close = false});
  final String glyph;
  final String label;
  final double height;
  final Color ink;
  final VoidCallback onPressed;
  final bool active;
  final bool close;

  /// As wide as Windows' own.
  static const double width = 46;

  static const minimizeGlyph = '';
  static const maximizeGlyph = '';
  static const restoreGlyph = '';
  static const closeGlyph = '';

  /// Windows' close red, and its pressed shade.
  static const closeRed = Color(0xFFC42B1C);
  static const closeRedPressed = Color(0xFFC83C30);

  @override
  State<WindowsCaptionButton> createState() => _WindowsCaptionButtonState();
}

class _WindowsCaptionButtonState extends State<WindowsCaptionButton> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final ink = widget.ink;
    final Color ground;
    Color sign = widget.active ? ink : ink.withValues(alpha: ink.a * 0.45);
    if (widget.close && (_hover || _down)) {
      ground = _down ? WindowsCaptionButton.closeRedPressed : WindowsCaptionButton.closeRed;
      sign = const Color(0xFFFFFFFF);
    } else if (_down) {
      ground = ink.withValues(alpha: 0.06);
    } else if (_hover) {
      ground = ink.withValues(alpha: 0.09);
    } else {
      ground = const Color(0x00000000);
    }
    return Semantics(
      button: true,
      label: widget.label.t,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() {
          _hover = false;
          _down = false;
        }),
        child: Listener(
          onPointerDown: (e) {
            if (e.buttons == kPrimaryMouseButton) setState(() => _down = true);
          },
          onPointerUp: (_) {
            final pressed = _down;
            setState(() => _down = false);
            if (pressed) widget.onPressed();
          },
          onPointerCancel: (_) => setState(() => _down = false),
          child: Container(
            width: WindowsCaptionButton.width,
            height: widget.height,
            color: ground,
            alignment: Alignment.center,
            child: Text(
              widget.glyph,
              textDirection: TextDirection.ltr,
              style: TextStyle(fontFamily: 'Segoe Fluent Icons', fontFamilyFallback: const ['Segoe MDL2 Assets'], fontSize: 10, color: sign, height: 1),
            ),
          ),
        ),
      ),
    );
  }
}

/// The thin edge along the strip's top that resizes the window from it, the corners included, while the window can be
/// resized and isn't maximised: Windows' title bar had it, and the client area now covers where it was.
class WindowsTopEdge extends StatelessWidget {
  const WindowsTopEdge({super.key});

  /// How thick the edge is, and how far from each end its corners reach.
  static const double thickness = 5;
  static const double corner = 12;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<WindowFrame>(
        valueListenable: MacChrome.frame,
        builder: (context, frame, _) {
          if (!frame.resizable || frame.maximized) return const SizedBox.shrink();
          Widget part(String edge, MouseCursor cursor) => MouseRegion(
                cursor: cursor,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) {
                    if (e.buttons == kPrimaryMouseButton) MacChrome.resize(edge);
                  },
                  child: const SizedBox.expand(),
                ),
              );
          return SizedBox(
            height: thickness,
            // Always as the screen is: the left corner is the left whatever the reading direction.
            child: Row(textDirection: TextDirection.ltr, children: [
              SizedBox(width: corner, child: part('topLeft', SystemMouseCursors.resizeUpLeftDownRight)),
              Expanded(child: part('top', SystemMouseCursors.resizeUpDown)),
              SizedBox(width: corner, child: part('topRight', SystemMouseCursors.resizeUpRightDownLeft)),
            ]),
          );
        },
      );
}

