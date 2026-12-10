import 'dart:async';

import '../platform_info.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The Mac window's top bar is the app's own (Matt, 2026-11-17: "move the toolbar top bar into our own topbar
/// component so it can match themes on mac make it fold the traffic lights down and shift over the chat list on the
/// sidebar and make the top bars draggable areas"): the window draws edge to edge with no title strip of the Mac's
/// (macos/Runner/MainFlutterWindow.swift), each page's header ([GhostPage]) is drawn in the theme's colours where the
/// strip was, the three buttons sit centred in the header of the page at the window's left, that page's header starts
/// after them ([TopBarLights]), and every header moves the window when dragged and zooms it on a double click
/// ([WindowDragArea]).
class MacChrome {
  /// Something is drawn over the whole window (a video at full screen, lib/ui/video_screen.dart): the title strip,
  /// which stands above the app's pages and so above anything they draw over themselves, is not drawn meanwhile
  /// (Matt, 2026-11-25: "fullscreen videos still incorrectly show the titlebar of the app").
  static final ValueNotifier<bool> covered = ValueNotifier<bool>(false);

  /// How many pages of signing up are open over the app (the recovery words just after the username, lib/ui/
  /// account_screens.dart): the app is there under them, but the title strip holds none of its buttons until they
  /// close, as over the rest of signing up (lib/desktop/ui/desk_title_bar.dart, DeskTitleBar.setup; Matt, 2026-12-10:
  /// "Don't show titlebar stardust and share feedback button on the onboarding flow").
  /// The app's own popups after signing up (What's new, the Stardust guide, a pack given: lib/ui/shell.dart) wait for
  /// them too (Matt, 2026-12-10, of the Stardust guide opening over the words: "yes", hold it until they close).
  static final ValueNotifier<int> onboarding = ValueNotifier<int>(0);

  /// Once no page of signing up is open over the app ([onboarding]): at once where none is.
  static Future<void> afterOnboarding() {
    if (onboarding.value <= 0) return Future<void>.value();
    final done = Completer<void>();
    void check() {
      if (onboarding.value > 0 || done.isCompleted) return;
      onboarding.removeListener(check);
      done.complete();
    }

    onboarding.addListener(check);
    return done.future;
  }

  MacChrome._();

  static const _channel = MethodChannel('ghost_desktop/window');

  /// The Mac's own title bar is back for now, the three buttons in it where the Mac puts them (Matt, 2026-11-17: "let's
  /// bring back the native top bar and remove the thing where we have the traffic lights pushed down until I work on the
  /// UI a bit more"). Set true to bring the app's own top bar back (and [MainFlutterWindow.ownTopBar] in Swift with it).
  static const bool own = false;

  /// Only in the Mac app with its own top bar, and not under `flutter test` (which runs on a Mac but draws no window).
  static bool enabled = own && PlatformInfo.isMacOS && !PlatformInfo.environment.containsKey('FLUTTER_TEST');

  /// The window's own title strip instead (Matt, 2026-11-19: "I want the top bar where we drag like the window titlebar
  /// to house these buttons we can roll a custom titlebar if we need to that's a bit thicker to fit the content"): one
  /// strip across the top of the whole window, above every page, the three buttons centred at its left, the app's
  /// buttons at its right (lib/desktop/ui/desk_title_bar.dart), the window dragged by it. Pages under it keep their own
  /// headers as they are. Not with [own], which folds the buttons into each page's header instead.
  static const bool strip = true;

  /// Only in the Mac app and the Windows app, and not under `flutter test`. On Windows the strip is where Windows' own
  /// title bar was, the window's three buttons drawn at its right (Matt, 2026-12-06: "Bring the titlebar Mac has over
  /// to the windows app where it shows the pills for stardust, ip masking, the relay etc"; windows/runner/title_strip.cpp,
  /// lib/desktop/ui/windows_caption.dart).
  static bool stripEnabled = strip && !own && (PlatformInfo.isMacOS || PlatformInfo.isWindows) && !PlatformInfo.environment.containsKey('FLUTTER_TEST');

  /// Whether the strip draws the window's buttons itself, at its right, as Windows' title bar has them: in the Windows
  /// app. The Mac's own three are left where they are, at its left.
  static bool windowsButtons = PlatformInfo.isWindows;

  /// What the strip leaves at its start before Back: the Mac's three buttons, or nothing where they are drawn at its end.
  static double get stripStart => windowsButtons ? 0 : lightsRoom;

  /// Whether a top bar drags the window: with either kind of the app's own top bar.
  static bool get draggable => enabled || stripEnabled;

  /// Tells the window the title strip's height (the three buttons are centred in it) and whether the look is dark.
  /// On Windows it tells the window the strip is up, and Windows' own title bar goes (windows/runner/title_strip.cpp).
  static void sayStrip({required double height, required bool dark}) {
    if (!stripEnabled) return;
    listenFrame();
    final now = (height: height, dark: dark);
    if (_said == now) return;
    _said = now;
    _channel.invokeMethod('chrome', {'height': height, 'x': lightsX, 'dark': dark}).catchError((_) => null);
  }

  /// Where the first of the three buttons is, from the window's left.
  static const double lightsX = 20;

  /// What the page at the window's left leaves before its header's first word: the three buttons and a gap.
  static const double lightsRoom = 84;

  static ({double height, bool dark})? _said;

  /// Tells the window how tall the header is (the buttons are centred in it) and whether the look is dark (the
  /// buttons are drawn for it). Said again only when either changes.
  static void say({required double height, required bool dark}) {
    if (!enabled) return;
    final now = (height: height, dark: dark);
    if (_said == now) return;
    _said = now;
    _channel.invokeMethod('chrome', {'height': height, 'x': lightsX, 'dark': dark}).catchError((_) => null);
  }

  /// Asks the window to start being dragged, and to zoom as a double click on a title bar does; nothing where the
  /// window has no such half.
  /// Names the window as the app's title strip does (lib/ui/window_title.dart): what the Window menu and Mission
  /// Control call it. Said again only when it changes.
  static void sayTitle(String title) {
    if (!stripEnabled || title == _title) return;
    _title = title;
    _channel.invokeMethod('title', title).catchError((_) => null);
  }

  static String? _title;

  static void drag() => _channel.invokeMethod('drag').catchError((_) => null);
  static void zoom() => _channel.invokeMethod('zoom').catchError((_) => null);

  /// The rest of what the Windows title bar did, which the strip does there (windows/runner/title_strip.cpp): its
  /// buttons, its top edge's resizing ([edge]: top, topLeft or topRight), and the window menu a right click opens.
  static void minimize() => _channel.invokeMethod('minimize').catchError((_) => null);
  static void close() => _channel.invokeMethod('close').catchError((_) => null);
  static void resize(String edge) => _channel.invokeMethod('resize', edge).catchError((_) => null);
  static void menu() => _channel.invokeMethod('menu').catchError((_) => null);

  /// The Windows window's state, as its strip draws its buttons by: maximised or not, whether it can be (not while
  /// signing in), whether its top edge resizes it, and whether it is the active window (its buttons fade when not).
  static final ValueNotifier<WindowFrame> frame = ValueNotifier<WindowFrame>(const WindowFrame());
  static bool _listening = false;

  /// Hears the window's state from the Windows app, from the first strip on: once.
  static void listenFrame() {
    if (_listening || !stripEnabled || !windowsButtons) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'frame') frame.value = WindowFrame.of(call.arguments);
      return null;
    });
    _channel.invokeMethod<Object?>('frame').then((v) => frame.value = WindowFrame.of(v), onError: (_) {});
  }
}

/// The Windows window as its title strip needs it ([MacChrome.frame]).
@immutable
class WindowFrame {
  const WindowFrame({this.maximized = false, this.maximizable = true, this.resizable = true, this.active = true});
  final bool maximized;
  final bool maximizable;
  final bool resizable;
  final bool active;

  /// From the map the Windows app says it with; as it is where a part isn't said.
  static WindowFrame of(Object? said) {
    if (said is! Map) return const WindowFrame();
    bool b(String k, bool or) => said[k] is bool ? said[k] as bool : or;
    return WindowFrame(maximized: b('maximized', false), maximizable: b('maximizable', true), resizable: b('resizable', true), active: b('active', true));
  }

  @override
  bool operator ==(Object other) =>
      other is WindowFrame && other.maximized == maximized && other.maximizable == maximizable && other.resizable == resizable && other.active == active;

  @override
  int get hashCode => Object.hash(maximized, maximizable, resizable, active);
}

/// A top bar's ground: a press that moves on it drags the window, a double click zooms it (or does what the Mac is set
/// to). It listens without taking part in the gestures, so the bar's own buttons answer as before.
class WindowDragArea extends StatefulWidget {
  const WindowDragArea({super.key, required this.child});
  final Widget child;

  @override
  State<WindowDragArea> createState() => _WindowDragAreaState();
}

class _WindowDragAreaState extends State<WindowDragArea> {
  Offset? _down;
  bool _dragged = false;
  Duration? _lastUp;
  Offset? _lastUpAt;

  @override
  Widget build(BuildContext context) {
    if (!MacChrome.draggable) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        // A right click opens the window menu, as on Windows' own title bar.
        if (e.kind == PointerDeviceKind.mouse && e.buttons == kSecondaryMouseButton && MacChrome.windowsButtons && !_onButton(e.position)) {
          MacChrome.menu();
          return;
        }
        if (e.kind != PointerDeviceKind.mouse || e.buttons != kPrimaryMouseButton) return;
        _down = e.position;
        _dragged = false;
      },
      onPointerMove: (e) {
        final down = _down;
        if (down == null || _dragged) return;
        if ((e.position - down).distance > 3) {
          _dragged = true;
          MacChrome.drag();
        }
      },
      onPointerUp: (e) {
        final down = _down;
        _down = null;
        if (down == null || _dragged) return;
        final last = _lastUp;
        final at = _lastUpAt;
        if (last != null && at != null && e.timeStamp - last < const Duration(milliseconds: 450) && (e.position - at).distance < 6) {
          _lastUp = null;
          // Not on one of the bar's buttons: a double click there is two presses of the button.
          if (!_onButton(e.position)) MacChrome.zoom();
          return;
        }
        _lastUp = e.timeStamp;
        _lastUpAt = e.position;
      },
      onPointerCancel: (_) => _down = null,
      child: widget.child,
    );
  }

  /// Whether [global] is over something in the bar that answers a press (a button, the title that opens settings).
  bool _onButton(Offset global) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return false;
    final result = BoxHitTestResult();
    box.hitTest(result, position: box.globalToLocal(global));
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderMouseRegion && target.cursor == SystemMouseCursors.click) return true;
    }
    return false;
  }
}

/// Said over the page at the window's left (the list, or a page over all of a narrow window): its header leaves the
/// three buttons room.
class TopBarLights extends InheritedWidget {
  const TopBarLights({super.key, required super.child});

  static double roomOf(BuildContext context) =>
      MacChrome.enabled && context.dependOnInheritedWidgetOfExactType<TopBarLights>() != null ? MacChrome.lightsRoom : 0;

  @override
  bool updateShouldNotify(TopBarLights oldWidget) => false;
}
