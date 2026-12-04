import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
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

  @override
  State<MessageHoverBar> createState() => _MessageHoverBarState();
}

class _MessageHoverBarState extends State<MessageHoverBar> {
  /// Drawn over everything, following the message: a bar inside the message's own box could not stand past a short
  /// one's edge and still be pressed there, nor be moved onto without the message counting the mouse as gone.
  final _portal = OverlayPortalController();
  final _link = LayerLink();

  /// Whether the mouse is over the message, and over the bar.
  bool _overMessage = false, _overBar = false;
  Timer? _hide;

  void _update() {
    _hide?.cancel();
    if (_overMessage || _overBar) {
      if (!_portal.isShowing && mounted) _portal.show();
      return;
    }
    // A moment's grace, for the mouse on its way from the message to the bar.
    _hide = Timer(const Duration(milliseconds: 120), () {
      if (mounted && !_overMessage && !_overBar && _portal.isShowing) _portal.hide();
    });
  }

  void _close() {
    _hide?.cancel();
    _overMessage = _overBar = false;
    if (_portal.isShowing) _portal.hide();
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final t = context.tokens;
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: Directionality.of(context) == TextDirection.rtl ? Alignment.topLeft : Alignment.topRight,
          followerAnchor: Directionality.of(context) == TextDirection.rtl ? Alignment.centerLeft : Alignment.centerRight,
          offset: Offset(Directionality.of(context) == TextDirection.rtl ? t.space(3) : -t.space(3), 0),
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
      ),
      child: CompositedTransformTarget(
        link: _link,
        child: MouseRegion(
          onEnter: (e) {
            _overMessage = e.kind == PointerDeviceKind.mouse;
            _update();
          },
          onExit: (_) {
            _overMessage = false;
            _update();
          },
          child: widget.child,
        ),
      ),
    );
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
