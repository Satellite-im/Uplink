/// Where the window has been, for the title strip's Back and Forward arrows (Matt, 2026-12-02: "add forward and back
/// arrows to the titlebar section on the app and fully wire the navigation functionality"): each place the frame
/// showed, in the order it showed them, as a browser keeps its pages. Going somewhere new from the middle of it
/// forgets what was ahead. The frame (lib/ui/shell.dart) writes it and goes where it says; the arrows
/// (lib/desktop/ui/desk_title_bar.dart), the keys (lib/keys.dart) and a mouse's side buttons step through it.
library;

import 'package:flutter/widgets.dart';

/// One place: what stands in the list's place and the page open in the pane.
@immutable
class NavPlace {
  const NavPlace({required this.side, this.page, this.thread, this.showing, this.section, this.space});

  /// The list's place: 'messages', 'archive', 'settings', 'marketplace', or a circle as `circle:<seed>`.
  final String side;

  /// The pane's page as it was opened, and what the frame was told of it (AppShellState.show); null: nothing open.
  final Widget? page;
  final int? thread;
  final String? showing;
  final String? section;

  /// The circle's space the page is, by its seed, where it is one: the row the circle's list marks.
  final String? space;

  static const circlePrefix = 'circle:';

  /// The seed of the circle in the list's place, or null.
  String? get circle => side.startsWith(circlePrefix) ? side.substring(circlePrefix.length) : null;

  /// Whether [other] is this place over again: the same list, and the same page or one of its kind with its key (a
  /// conversation opened twice is one place).
  bool same(NavPlace other) {
    if (side != other.side) return false;
    final a = page, b = other.page;
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    return a.runtimeType == b.runtimeType && a.key != null && a.key == b.key;
  }

  @override
  String toString() => 'NavPlace($side, ${page == null ? 'nothing' : '${page.runtimeType} ${page!.key ?? ''}'})';
}

/// The places been to and which of them is shown. Tells its listeners when what Back or Forward can do changes.
class NavHistory extends ChangeNotifier {
  /// The history of the frame on the screen, for the title strip, which stands above the app's pages; null with no
  /// frame (setting up, signed out).
  static final ValueNotifier<NavHistory?> live = ValueNotifier<NavHistory?>(null);

  /// The most places kept: the oldest are forgotten past it.
  static const most = 100;

  NavHistory({this.goBack, this.goForward, this.toggleSide});

  /// The frame's own Back and Forward (AppShellState.back, forward), for what stands outside it: each false where
  /// there was nowhere to go.
  final bool Function()? goBack;
  final bool Function()? goForward;

  /// The frame's Show or hide the list (KeyCommand.toggleSidebar), for the title strip's toggle beside the arrows
  /// (Matt, 2026-12-03: "add a sidebar toggle in the titlebar to the right of the arrows"); false where it could not.
  final bool Function()? toggleSide;

  /// Whether the list is put away now, and whether it can be: only on a wide window with something open beside it.
  bool get sideHidden => _sideHidden;
  bool get canToggleSide => _canToggleSide;
  bool _sideHidden = false;
  bool _canToggleSide = false;

  /// The frame says how its list stands; listeners are told only when that changes.
  void sideIs({required bool hidden, required bool can}) {
    if (hidden == _sideHidden && can == _canToggleSide) return;
    _sideHidden = hidden;
    _canToggleSide = can;
    notifyListeners();
  }

  final List<NavPlace> _places = [];
  int _at = -1;

  /// The places kept, oldest first, and which is shown (-1 before the first).
  List<NavPlace> get places => List.unmodifiable(_places);
  int get at => _at;
  NavPlace? get now => _at < 0 ? null : _places[_at];

  /// Whether something is open over the place shown (a page opened from a conversation, a drawer): Back closes it
  /// before it goes anywhere.
  bool get over => _over;
  bool _over = false;
  set over(bool v) {
    if (v == _over) return;
    _over = v;
    notifyListeners();
  }

  bool get canBack => _over || _at > 0;
  bool get canForward => !_over && _at < _places.length - 1;

  /// The frame shows [place] now, having been taken there by the person: it follows the one shown, and what was
  /// ahead is forgotten. The place already shown is not written twice.
  void visit(NavPlace place) {
    if (_at >= 0 && _places[_at].same(place)) {
      _places[_at] = place;
      return;
    }
    _places.removeRange(_at + 1, _places.length);
    _places.add(place);
    if (_places.length > most) _places.removeRange(0, _places.length - most);
    _at = _places.length - 1;
    notifyListeners();
  }

  /// The place shown is [place] as the frame made it again after a step: kept in the old one's stead.
  void settle(NavPlace place) {
    if (_at >= 0) _places[_at] = place;
  }

  /// Steps [by] places (-1 back, 1 forward) and gives the place to go to; null at either end.
  NavPlace? step(int by) {
    final to = _at + by;
    if (to < 0 || to >= _places.length) return null;
    _at = to;
    notifyListeners();
    return _places[to];
  }

  /// Forgets the place shown, which can no longer be gone to (its circle was left), staying beside it: the step that
  /// found it tries the next.
  void drop({required int by}) {
    if (_at < 0) return;
    _places.removeAt(_at);
    // Going back, the next to try is the one before; going forward, the one that took its place.
    if (by > 0) _at--;
    _at = _at.clamp(-1, _places.length - 1);
    notifyListeners();
  }
}

/// Tells [changed] whenever a page comes to or goes from the navigator it watches.
class NavTold extends NavigatorObserver {
  NavTold(this.changed);
  final VoidCallback changed;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => changed();
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => changed();
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => changed();
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => changed();
}
