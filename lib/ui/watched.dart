/// Drawing again only what has changed (docs/performance-audit-2.md, finding 2: every message that arrived in a space
/// drew the members list, the rail, the conversations, the circle's list and every bubble on the screen again, about
/// 1,250 widgets, because a room says "something changed" and not what).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

/// Calls [changed] when [of] gives something else than it last did, however often [listenable] tells. What [of] gives
/// is everything taken from what [listenable] tells of, each compared with `==`: numbers, words, and objects that are
/// made anew when they change.
///
/// Looked at once for a run of news, after the last of it (a microtask, so before the next frame): a message that comes
/// to the chat on the screen is unread and then read in the same breath, and no count of it is drawn.
class Look {
  Look(this.listenable, this.of, this.changed) : _seen = of() {
    listenable.addListener(_told);
  }

  final Listenable listenable;
  final List<Object?> Function() of;
  final VoidCallback changed;
  List<Object?> _seen;
  bool _looking = false, _done = false;

  /// What there is now is what is on the screen: called as it is drawn.
  void drawn() => _seen = of();

  void _told() {
    if (_looking) return;
    _looking = true;
    scheduleMicrotask(() {
      _looking = false;
      if (_done) return;
      final now = of();
      if (listEquals(now, _seen)) return;
      _seen = now;
      changed();
    });
  }

  void dispose() {
    _done = true;
    listenable.removeListener(_told);
  }
}

/// [builder], drawn again only when [of] gives something else than it did when it was drawn, however often [listenable]
/// tells (see [Look]).
class Watched extends StatefulWidget {
  const Watched({super.key, required this.listenable, required this.of, required this.builder});
  final Listenable listenable;
  final List<Object?> Function() of;
  final WidgetBuilder builder;

  @override
  State<Watched> createState() => _WatchedState();
}

class _WatchedState extends State<Watched> {
  late Look _look = _follow();
  Look _follow() => Look(widget.listenable, () => widget.of(), () {
        if (mounted) setState(() {});
      });

  @override
  void didUpdateWidget(Watched old) {
    super.didUpdateWidget(old);
    if (identical(old.listenable, widget.listenable)) return;
    _look.dispose();
    _look = _follow();
  }

  @override
  void dispose() {
    _look.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _look.drawn();
    return widget.builder(context);
  }
}

/// [builder]'s widget kept, and not built again, while [of] is the same: for a row of a list whose other rows change.
/// [of] is everything the row draws or its presses go by that its parent hands it; what the row reads through its own
/// context (the theme, the choices) it is drawn again for as ever.
class DrawnFor extends StatefulWidget {
  const DrawnFor({super.key, required this.of, required this.builder});
  final List<Object?> of;
  final WidgetBuilder builder;

  @override
  State<DrawnFor> createState() => _DrawnForState();
}

class _DrawnForState extends State<DrawnFor> {
  late Widget _row = Builder(builder: widget.builder);

  @override
  void didUpdateWidget(DrawnFor old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.of, widget.of)) _row = Builder(builder: widget.builder);
  }

  @override
  Widget build(BuildContext context) => _row;
}
