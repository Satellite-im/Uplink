import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// A page slid over the list on a phone that a finger can pull back off it: dragged right from anywhere on the page,
/// the page follows the finger, and let go past halfway (or flicked) it goes and the list under it is back — as
/// Discord's channels are left (GMFB-79: "swipe from the left hand side gesture to get out of text channels faster").
///
/// Only where [swipeable] says (the page over the list, not one beside it), only for a touch or a pen, and only when
/// the page could be gone back from anyway ([ModalRoute.popGestureEnabled]: not the first page, nor one that holds back
/// with a PopScope). What scrolls sideways inside the page (a code block, a row of pictures) is under the finger
/// first and keeps its drag.
class SwipeBackRoute<T> extends PageRouteBuilder<T> {
  SwipeBackRoute({
    required super.pageBuilder,
    required this.swipeable,
    super.transitionsBuilder,
    super.transitionDuration,
    super.reverseTransitionDuration,
    super.opaque,
    super.settings,
  });

  /// Whether the page, where it is now, may be swiped away.
  final bool Function(BuildContext context) swipeable;

  /// A drag let go faster than this (logical pixels a second) goes the way it was going, whatever its distance.
  static const flick = 700.0;

  /// The finger is on the page: the transition follows it straight, not on its curve.
  bool get swiping => navigator?.userGestureInProgress ?? false;

  void _start() => navigator?.didStartUserGesture();

  void _move(double dx, double width) {
    if (width <= 0) return;
    controller!.value = (controller!.value - dx / width).clamp(0.0, 1.0);
  }

  void _end(double velocity) {
    final c = controller!;
    final nav = navigator;
    final go = velocity.abs() >= flick ? velocity > 0 : c.value < 0.5;
    if (go) {
      nav?.pop();
    } else {
      c.animateTo(1, duration: transitionDuration * (1 - c.value), curve: Curves.easeOutCubic);
    }
    // The gesture is over once the page has settled, so the rest of the way is straight too.
    if (c.isAnimating) {
      late final AnimationStatusListener done;
      done = (status) {
        if (status == AnimationStatus.forward || status == AnimationStatus.reverse) return;
        c.removeStatusListener(done);
        nav?.didStopUserGesture();
      };
      c.addStatusListener(done);
    } else {
      nav?.didStopUserGesture();
    }
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final moved = super.buildTransitions(context, animation, secondaryAnimation, child);
    if (!swipeable(context)) return moved;
    return _SwipeBack(route: this, child: moved);
  }
}

/// The page's drag, handed to its [SwipeBackRoute].
class _SwipeBack extends StatefulWidget {
  const _SwipeBack({required this.route, required this.child});
  final SwipeBackRoute<dynamic> route;
  final Widget child;

  @override
  State<_SwipeBack> createState() => _SwipeBackState();
}

class _SwipeBackState extends State<_SwipeBack> {
  bool _on = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => RawGestureDetector(
          behavior: HitTestBehavior.translucent,
          // A screen reader goes back by the page's Back button and the system's back, not by a page that scrolls.
          excludeFromSemantics: true,
          gestures: {
            HorizontalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
              () => HorizontalDragGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus}),
              (r) => r
                ..onStart = (_) {
                  if (!widget.route.popGestureEnabled) return;
                  _on = true;
                  widget.route._start();
                }
                ..onUpdate = (d) {
                  if (_on) widget.route._move(d.primaryDelta ?? 0, box.maxWidth);
                }
                ..onEnd = (d) {
                  if (!_on) return;
                  _on = false;
                  widget.route._end(d.primaryVelocity ?? 0);
                }
                ..onCancel = () {
                  if (!_on) return;
                  _on = false;
                  widget.route._end(0);
                },
            ),
          },
          child: widget.child,
        ),
      );
}
