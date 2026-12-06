import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderLeaderLayer, PaintingContext;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart' show LucideIcon;
import '../art/lucide.g.dart';
import '../art/lucide_more.dart';
import '../kit/settings_type.dart' show pageText;
import 'common.dart' show IconTap;

/// A small bar at a message's top corner while the mouse is over it (GMFB-127, tintin, Windows 0.13.7: "mby add
/// actions on the right top corner of the message instead of only being at right click (same actions as when you right
/// click the message)"; Matt: a small bar): a few quick reactions, Reply, Reply in thread, and … for the whole menu the
/// right click opens. Only a pointer that hovers brings it up, so a phone's touch never does; it takes no room of its
/// own and sits over the message's corner, as Discord and Slack put theirs.
///
/// Where the message has a bubble, the screen wraps it in a [MessageHoverAnchor] and the bar goes by the bubble rather
/// than the row's far corner: at the top right of a message received and the top left of one sent, out beside the
/// bubble where the row has room for it, over the bubble's corner where it has not (Matt, 2026-12-04: "hovering over a
/// left aligned message shows the message reaction on the right of the screen it should hover on the top right of
/// messages received and top left of messages sent").
class MessageHoverBar extends StatefulWidget {
  const MessageHoverBar({super.key, required this.child, required this.onMore, this.quick = const [], this.onReact, this.onReply, this.onThread, this.onEdit, this.enabled = true});

  final Widget child;

  /// The whole menu, as a right click opens it.
  final VoidCallback onMore;

  /// The emoji offered at once, and what pressing one does; none where [onReact] is null.
  final List<String> quick;
  final ValueChanged<String>? onReact;

  final VoidCallback? onReply;
  final VoidCallback? onThread;

  /// Its words put in the box to change, on this person's own message (GMFB-137, tintin: "edit message feature?"):
  /// a pencil, where Edit was only in the menu and went unfound.
  final VoidCallback? onEdit;

  /// Off, the message is drawn alone (a message being written, one not sent yet).
  final bool enabled;

  /// How long the mouse rests on a message before its bar comes up (Matt, 2026-12-05: "make it so you have to hover a
  /// message for a half second before the reaction and actions bar shows up"), so a mouse passing over the chat on its
  /// way elsewhere brings up nothing. Once up, the bar stays while the mouse is on the message or on it.
  static const showAfter = Duration(milliseconds: 500);

  @override
  State<MessageHoverBar> createState() => _MessageHoverBarState();
}

class _MessageHoverBarState extends State<MessageHoverBar> {
  /// Drawn over everything, following the message: a bar inside the message's own box could not stand past a short
  /// one's edge and still be pressed there, nor be moved onto without the message counting the mouse as gone.
  final _portal = OverlayPortalController();
  final _link = LayerLink();

  /// The bubble's, where a [MessageHoverAnchor] in the message holds one, and whether it is the person's own.
  final _bubbleLink = LayerLink();
  BuildContext? _bubble;
  bool _mine = false;

  /// Whether the bar is up. The two links' leaders composite only then: a leader is a layer of its own, so one round
  /// every message cut the chat's drawing into a picture per bubble on every frame, a phone's included, where no mouse
  /// ever brings the bar up (Matt, 2026-12-04: "Scrolling on the general chat ... is incredibly laggy").
  final _shown = ValueNotifier(false);

  void _show() {
    if (!_portal.isShowing) _portal.show();
    _shown.value = true;
  }

  void _hideBar() {
    if (_portal.isShowing) _portal.hide();
    _shown.value = false;
  }

  /// Whether the mouse is over the message, and over the bar.
  bool _overMessage = false, _overBar = false;
  Timer? _hide, _wait;

  void _update() {
    _hide?.cancel();
    if (_overMessage || _overBar) {
      if (_shown.value) return;
      _wait ??= Timer(MessageHoverBar.showAfter, () {
        _wait = null;
        if (mounted && (_overMessage || _overBar)) _show();
      });
      return;
    }
    _wait?.cancel();
    _wait = null;
    // A moment's grace, for the mouse on its way from the message to the bar.
    _hide = Timer(const Duration(milliseconds: 120), () {
      if (mounted && !_overMessage && !_overBar) _hideBar();
    });
  }

  void _close() {
    _hide?.cancel();
    _wait?.cancel();
    _wait = null;
    _overMessage = _overBar = false;
    _hideBar();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _wait?.cancel();
    _shown.dispose();
    super.dispose();
  }

  /// Where the bar goes by the bubble: beside its top corner away from the page's middle (its end for one received,
  /// its start for one sent), the bar reaching out from it; turned back over the bubble where that would run past the
  /// row's edge. Null where there is no bubble to go by.
  ({Alignment target, Alignment follower, Offset offset})? _byBubble(BuildContext context, Tokens t) {
    final held = _bubble;
    final bubble = held != null && held.mounted ? held.findRenderObject() as RenderBox? : null;
    if (bubble == null || !bubble.attached || !bubble.hasSize) return null;
    final dir = Directionality.of(context);
    final over = Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    final inset = t.space(3);
    // About as wide as the bar is drawn: its buttons, and the room round them.
    final buttons = (widget.onReact == null ? 0 : widget.quick.length) + (widget.onReply == null ? 0 : 1) + (widget.onThread == null ? 0 : 1) + (widget.onEdit == null ? 0 : 1) + 1;
    final barWidth = buttons * t.lenOf('1.75rem') + t.space(1) + 2;
    // Out beyond the bubble's end for one received, beyond its start for one sent (in a right-to-left page, mirrored).
    final outward = _mine ? AxisDirection.left : AxisDirection.right;
    final toRight = (outward == AxisDirection.right) == (dir == TextDirection.ltr);
    // Kept within the message's own row (the chat's width, not over a thread open beside it) and the overlay.
    var fits = true;
    final row = this.context.findRenderObject() as RenderBox?;
    if (over != null && over.hasSize && row != null && row.hasSize) {
      final at = bubble.localToGlobal(Offset.zero, ancestor: over) & bubble.size;
      final within = (row.localToGlobal(Offset.zero, ancestor: over) & row.size).intersect(Offset.zero & over.size);
      final margin = t.space(2);
      fits = toRight ? at.right - inset + barWidth <= within.right - margin : at.left + inset - barWidth >= within.left + margin;
    }
    final target = toRight ? Alignment.topRight : Alignment.topLeft;
    // Fitting, the bar starts a little in from the corner and reaches out; not, it ends there and reaches back in.
    final follower = (toRight == fits) ? Alignment.centerLeft : Alignment.centerRight;
    return (target: target, follower: follower, offset: Offset(toRight ? -inset : inset, 0));
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final t = context.tokens;
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) {
        final rtl = Directionality.of(context) == TextDirection.rtl;
        final by = _byBubble(context, t);
        return Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: by == null ? _link : _bubbleLink,
          showWhenUnlinked: false,
          targetAnchor: by?.target ?? (rtl ? Alignment.topLeft : Alignment.topRight),
          followerAnchor: by?.follower ?? (rtl ? Alignment.centerLeft : Alignment.centerRight),
          offset: by?.offset ?? Offset(rtl ? t.space(3) : -t.space(3), 0),
          child: MouseRegion(
            onEnter: (_) {
              _overBar = true;
              _update();
            },
            onExit: (_) {
              _overBar = false;
              _update();
            },
            child: _Bar(
              quick: widget.onReact == null ? const [] : widget.quick,
              onReact: (emoji) {
                _close();
                widget.onReact?.call(emoji);
              },
              onReply: widget.onReply == null ? null : () {
                _close();
                widget.onReply!();
              },
              onThread: widget.onThread == null ? null : () {
                _close();
                widget.onThread!();
              },
              onEdit: widget.onEdit == null ? null : () {
                _close();
                widget.onEdit!();
              },
              onMore: () {
                _close();
                widget.onMore();
              },
            ),
          ),
        ),
      );
      },
      child: ValueListenableBuilder<bool>(
        valueListenable: _shown,
        builder: (context, shown, child) => _Leader(link: _link, on: shown, child: child),
        child: MouseRegion(
          onEnter: (e) {
            _overMessage = e.kind == PointerDeviceKind.mouse;
            _update();
          },
          onExit: (_) {
            _overMessage = false;
            _update();
          },
          child: _HoverScope(state: this, child: widget.child),
        ),
      ),
    );
  }
}

class _HoverScope extends InheritedWidget {
  const _HoverScope({required this.state, required super.child});
  final _MessageHoverBarState state;

  @override
  bool updateShouldNotify(_HoverScope old) => old.state != state;
}

/// The bubble inside a [MessageHoverBar]'s message that its bar goes by, [mine] where it is the person's own: the bar
/// at its top left then, else at its top right. Outside a bar it draws [child] alone.
class MessageHoverAnchor extends StatelessWidget {
  const MessageHoverAnchor({super.key, required this.mine, required this.child});
  final bool mine;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bar = context.getInheritedWidgetOfExactType<_HoverScope>()?.state;
    if (bar == null || !bar.widget.enabled) return child;
    bar
      .._mine = mine
      .._bubble = context;
    return ValueListenableBuilder<bool>(valueListenable: bar._shown, builder: (context, shown, child) => _Leader(link: bar._bubbleLink, on: shown, child: child), child: child);
  }
}

/// A [CompositedTransformTarget] that is a layer of its own only while [on]: off, it draws its child into its parent's
/// picture as any box does, and a follower of [link] shows nothing (the bar's follower is set not to show unlinked).
class _Leader extends SingleChildRenderObjectWidget {
  const _Leader({required this.link, required this.on, super.child});
  final LayerLink link;
  final bool on;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLeader(link: link, on: on);

  @override
  void updateRenderObject(BuildContext context, _RenderLeader renderObject) => renderObject
    ..link = link
    ..on = on;
}

class _RenderLeader extends RenderLeaderLayer {
  _RenderLeader({required super.link, required bool on}) : _on = on;
  bool _on;
  set on(bool value) {
    if (value == _on) return;
    _on = value;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => _on;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_on) return super.paint(context, offset);
    layer = null;
    if (child != null) context.paintChild(child!, offset);
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.quick, required this.onReact, required this.onReply, required this.onThread, required this.onEdit, required this.onMore});
  final List<String> quick;
  final ValueChanged<String> onReact;
  final VoidCallback? onReply;
  final VoidCallback? onThread;
  final VoidCallback? onEdit;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final side = t.lenOf('1.75rem');
    Widget emojiButton(String emoji) => GlacierPressable(
          key: ValueKey('hover-react-$emoji'),
          onPressed: () => onReact(emoji),
          semanticLabel: 'React $emoji',
          builder: (context, state) => Container(
            width: side,
            height: side,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: state.hovered || state.pressed ? t.color('app-paper-3') : null, borderRadius: BorderRadius.circular(t.lenOf('0.375rem'))),
            child: Text(emoji, style: pageText(t, t.lenOf('1rem'), height: 1.15)),
          ),
        );
    Widget iconButton(Key key, LucideIcon icon, String label, VoidCallback onPressed) => IconTap(key: key, icon: icon, label: label, size: 16, box: side, onPressed: onPressed);
    return Container(
      key: const ValueKey('message-hover-bar'),
      padding: EdgeInsets.all(t.space(1) / 2),
      decoration: BoxDecoration(
        color: t.color('app-paper-2'),
        borderRadius: BorderRadius.circular(t.lenOf('0.5rem')),
        border: Border.all(color: t.color('app-rule')),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final emoji in quick) emojiButton(emoji),
        if (onReply != null) iconButton(const ValueKey('hover-reply'), LucideMore.reply, 'Reply', onReply!),
        if (onThread != null) iconButton(const ValueKey('hover-thread'), Lucide.messageSquare, 'Reply in thread', onThread!),
        if (onEdit != null) iconButton(const ValueKey('hover-edit'), Lucide.pencil, 'Edit', onEdit!),
        iconButton(const ValueKey('hover-more'), Lucide.ellipsis, 'More', onMore),
      ]),
    );
  }
}
