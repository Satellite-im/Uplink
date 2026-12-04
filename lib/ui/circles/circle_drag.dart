import 'package:flutter/gestures.dart' show GestureMultiDragStartCallback, ImmediateMultiDragGestureRecognizer, MultiDragGestureRecognizer, PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../kit/settings_type.dart' show pageText;

/// Arranging a circle's list where it is drawn (GMFB-139, Matt: "I'd like to be able to click and drag to reorganize
/// channels"): a space or a grouping taken with the mouse and dropped above or below another. Only a mouse takes one,
/// so a finger still scrolls the list and a held one still brings up the menu; the circle's Arrange spaces page does it
/// by handle for a phone.
sealed class CircleDrag {
  const CircleDrag();
}

/// A space being moved, from the grouping it is in (null: none).
class CircleSpaceDrag extends CircleDrag {
  const CircleSpaceDrag(this.seed, this.grouping);
  final String seed;
  final String? grouping;
}

/// A grouping being moved, its spaces with it.
class CircleGroupingDrag extends CircleDrag {
  const CircleGroupingDrag(this.name);
  final String name;
}

/// [child] taken by a mouse as [data], a small card with [label] following the pointer while it goes; [child] faint
/// where it was. Drawn as it is where [enabled] is false.
class CircleDraggable extends StatelessWidget {
  const CircleDraggable({super.key, required this.data, required this.label, required this.child, this.enabled = true});
  final CircleDrag data;
  final String label;
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final t = context.tokens;
    return _MouseDraggable<CircleDrag>(
      data: data,
      // The card a little off the pointer, which stays the point dropped at.
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Transform.translate(
        offset: const Offset(12, -16),
        child: Container(
          key: const ValueKey('circle-drag-card'),
          padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2)),
          decoration: BoxDecoration(
            color: t.color('app-paper-2'),
            borderRadius: BorderRadius.circular(t.radius('md')),
            border: Border.all(color: t.color('app-rule')),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4))],
          ),
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color('app-ink'))),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: child),
      child: child,
    );
  }
}

/// A [Draggable] only a mouse starts, after it has moved a little, so a click is still a click.
class _MouseDraggable<T extends Object> extends Draggable<T> {
  const _MouseDraggable({super.data, required super.feedback, super.dragAnchorStrategy, super.childWhenDragging, required super.child});

  @override
  MultiDragGestureRecognizer createRecognizer(GestureMultiDragStartCallback onStart) =>
      ImmediateMultiDragGestureRecognizer(supportedDevices: const {PointerDeviceKind.mouse})..onStart = onStart;
}

/// Where something dragged in a circle's list may be dropped: [child], with a line in the ink across its top or its
/// foot while something it takes is over its upper or lower half. [onDrop] is told what came and whether it went in
/// below [child] ([after]); [takes] says which it takes.
class CircleDropZone extends StatefulWidget {
  const CircleDropZone({super.key, required this.child, required this.takes, required this.onDrop, this.halves = true, this.afterFor});
  final Widget child;
  final bool Function(CircleDrag data) takes;
  final void Function(CircleDrag data, {required bool after}) onDrop;

  /// Whether a drop on its lower half goes below it; false, everything dropped goes above (a thin strip at the list's
  /// top).
  final bool halves;

  /// Whether what is over goes below [child], from what it is and whether it is over the lower half; that alone where
  /// null.
  final bool Function(CircleDrag data, bool lower)? afterFor;

  @override
  State<CircleDropZone> createState() => _CircleDropZoneState();
}

class _CircleDropZoneState extends State<CircleDropZone> {
  /// Where the line is drawn while something is over: above, below, or none.
  bool? _below;

  bool _after(CircleDrag data, Offset global) {
    var lower = false;
    final box = context.findRenderObject();
    if (widget.halves && box is RenderBox && box.hasSize) lower = box.globalToLocal(global).dy > box.size.height / 2;
    return widget.afterFor?.call(data, lower) ?? lower;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final line = Container(height: 2, margin: EdgeInsets.symmetric(horizontal: t.space(2)), decoration: BoxDecoration(color: t.color('app-ink'), borderRadius: BorderRadius.circular(1)));
    return DragTarget<CircleDrag>(
      onWillAcceptWithDetails: (d) => widget.takes(d.data),
      onMove: (d) {
        final after = _after(d.data, d.offset);
        if (after != _below) setState(() => _below = after);
      },
      onLeave: (_) => setState(() => _below = null),
      onAcceptWithDetails: (d) {
        final after = _after(d.data, d.offset);
        setState(() => _below = null);
        widget.onDrop(d.data, after: after);
      },
      builder: (context, candidates, _) => Stack(children: [
        widget.child,
        if (candidates.isNotEmpty && _below != null)
          Positioned(left: 0, right: 0, top: _below! ? null : 0, bottom: _below! ? 0 : null, child: IgnorePointer(child: KeyedSubtree(key: const ValueKey('circle-drop-line'), child: line))),
      ]),
    );
  }
}
