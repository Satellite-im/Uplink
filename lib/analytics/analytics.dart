import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart' show GlacierPressable;

import '../app_state.dart';
import '../me/me.dart';
import '../platform_info.dart';
import '../web/http.dart' show pageHttp;

/// Usage events, to PostHog (Matt, 2026-11-29: "implement posthog analytics for all actions in the app and track
/// usernames to actions"): every press of a control, every page opened and the app's own actions named in
/// [UsageEvent], each under this install's username once it has one, else an id made for this install.
///
/// On unless the person turns it off (Settings › Privacy › Share usage, [shareKey]), and nothing at all in a build
/// made without a project key (`--dart-define=POSTHOG_KEY=phc_…`), which tests and development builds are. What is
/// sent is the action, where it was (a page's and a control's widget, never what they show), the platform and the
/// version: never what anyone writes, a file, a contact, a number or anyone else's username. PostHog is told not to
/// look the address up for a place (`$geoip_disable`).
class Analytics {
  Analytics._();
  static final Analytics instance = Analytics._();

  /// The PostHog project's key and its address (US cloud), from the build.
  static const projectKey = String.fromEnvironment('POSTHOG_KEY');
  static const host = String.fromEnvironment('POSTHOG_HOST', defaultValue: 'https://us.i.posthog.com');

  /// The person's switch: on unless switched off.
  static const shareKey = 'analytics_share';

  /// The id this install goes by until it has a username, made once and kept.
  static const _installKey = 'analytics_install_id';

  /// Sent once [_most] are waiting, or every [_every]; never more than [_keep] held while sending fails.
  static const _most = 20, _keep = 500;
  static const _every = Duration(seconds: 15);

  AppState? _app;
  String _version = '';
  String? _named;
  final List<Map<String, Object?>> _queue = [];
  Timer? _timer;
  bool _sending = false;

  /// What sends a batch: PostHog's `/batch/` by default; a test's own in its place.
  @visibleForTesting
  Future<void> Function(Uri url, String body)? sendWith;

  /// The page on top, as [screenOf] names it: what a press happened on.
  String screen = '';

  /// A test's [AppState] and version, with nothing listened to.
  @visibleForTesting
  void useForTest(AppState app, {String version = '0.0.0'}) {
    _app = app;
    _version = version;
    _named = null;
    _queue.clear();
    screen = '';
  }

  /// Whether events go anywhere: a key in the build, the person's switch on, and not a CI machine's launch check.
  bool get enabled => !_ci && (projectKey.isNotEmpty || sendWith != null) && (_app?.flag(shareKey) ?? false);

  /// Set where the app was started by a GitHub Actions job: glyph's Linux and Windows workflows launch each build to
  /// check it starts, and each launch came to PostHog as a new install that opened the app and left (found
  /// 2026-11-30, when sign-ups seemed missing among them).
  bool _ci = false;

  /// Starts listening: every press ([GlacierPressable.onAnyPress]), the username as it comes and goes, and the app
  /// going to the background (which sends what waits).
  void start(AppState app, {required String appVersion}) {
    _app = app;
    _version = appVersion;
    _ci = PlatformInfo.environment['GITHUB_ACTIONS'] == 'true';
    GlacierPressable.onAnyPress = _pressed;
    Me.instance.addListener(_meChanged);
    _named = Me.instance.username;
    WidgetsBinding.instance.addObserver(_Lifecycle(this));
    app.addListener(_switchChanged);
    capture(UsageEvent.appOpened);
  }

  /// The id events go under: the username, else this install's own.
  String get distinctId => _named ?? _installId;

  String get _installId {
    final app = _app;
    if (app == null) return 'unstarted';
    var id = app.choice(_installKey, '');
    if (id.isEmpty) {
      final r = Random.secure();
      id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      app.set(_installKey, id);
    }
    return id;
  }

  /// Records [event], with [props] beside it: kept to send with the next batch.
  void capture(String event, [Map<String, Object?> props = const {}]) {
    if (!enabled) return;
    _queue.add({
      'event': event,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'properties': {
        'distinct_id': distinctId,
        if (screen.isNotEmpty) r'$screen_name': screen,
        'platform': _platform,
        'app_version': _version,
        r'$lib': 'uplink',
        r'$geoip_disable': true,
        if (_named != null) r'$set': {'username': _named},
        ...props,
      },
    });
    if (_queue.length > _keep) _queue.removeRange(0, _queue.length - _keep);
    if (_queue.length >= _most) {
      unawaited(flush());
    } else {
      _timer ??= Timer(_every, () => unawaited(flush()));
    }
  }

  /// A page came to the top.
  void screenOpened(String name) {
    if (name.isEmpty || name == screen) return;
    screen = name;
    capture(r'$screen', {r'$screen_name': name});
  }

  /// Sends what waits, now. A batch that fails is kept for the next.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_sending || _queue.isEmpty) return;
    if (!enabled) {
      _queue.clear();
      return;
    }
    _sending = true;
    final batch = List.of(_queue);
    try {
      // Never waited on for ever: a send that hung would hold [_sending] and nothing after it would go.
      await (sendWith ?? _post)(Uri.parse('$host/batch/'), jsonEncode({'api_key': projectKey, 'batch': batch})).timeout(const Duration(seconds: 30));
      _queue.removeRange(0, min(batch.length, _queue.length));
    } catch (_) {
      // Offline, or PostHog unreachable: tried again with the next batch.
    } finally {
      _sending = false;
    }
  }

  Future<void> _post(Uri url, String body) async {
    final bytes = utf8.encode(body);
    if (PlatformInfo.isWeb) {
      final res = await pageHttp('POST', url, {'content-type': 'application/json'}, bytes, most: 64 * 1024);
      if (res.status >= 300) throw HttpException('PostHog said ${res.status}');
      return;
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(url);
      req.headers.contentType = ContentType.json;
      req.add(bytes);
      final res = await req.close();
      await res.drain<void>();
      if (res.statusCode >= 300) throw HttpException('PostHog said ${res.statusCode}');
    } finally {
      client.close(force: true);
    }
  }

  void _pressed(BuildContext context, {required bool long}) {
    if (!enabled) return;
    capture(long ? UsageEvent.longPress : UsageEvent.tap, {'where': controlOf(context)});
  }

  /// A username claimed: the install's id merged into it, so what came before is theirs too. One let go: events go
  /// under a new install id, never tied to the next account on this device.
  void _meChanged() {
    final now = Me.instance.username;
    if (now == _named) return;
    final was = _named;
    if (now != null) {
      // From an install id, merged; from another username (an account switched), never: two people aren't one.
      final anon = was == null ? _installId : null;
      _named = now;
      capture(r'$identify', {r'$anon_distinct_id': ?anon, r'$set': {'username': now}});
    } else {
      capture(UsageEvent.signedOut);
      unawaited(flush());
      _named = null;
      _app?.set(_installKey, '');
    }
  }

  bool _wasOn = true;
  void _switchChanged() {
    final on = _app?.flag(shareKey) ?? false;
    if (on == _wasOn) return;
    _wasOn = on;
    if (!on) _queue.clear();
  }

  static String get _platform {
    if (PlatformInfo.isWeb) return 'web';
    if (PlatformInfo.isAndroid) return 'android';
    if (PlatformInfo.isIOS) return 'ios';
    if (PlatformInfo.isMacOS) return 'mac';
    if (PlatformInfo.isWindows) return 'windows';
    return 'linux';
  }

  // --- naming where a press was, and which page is open, by widget, never by what they show ---------------------

  /// The kit's own widgets and Flutter's, which say nothing of where in the app a press was.
  static const _plumbing = {
    'Builder', 'StatefulBuilder', 'ListenableBuilder', 'AnimatedBuilder', 'ValueListenableBuilder', 'StreamBuilder',
    'FutureBuilder', 'TweenAnimationBuilder', 'KeyedSubtree', 'Container', 'AnimatedContainer', 'AnimatedSwitcher',
    'AnimatedOpacity', 'AnimatedScale', 'AnimatedPadding', 'AnimatedAlign', 'AnimatedSize', 'Focus', 'FocusScope',
    'FocusableActionDetector', 'Actions', 'Shortcuts', 'GestureDetector', 'RawGestureDetector', 'Listener',
    'MouseRegion', 'Scrollable', 'SingleChildScrollView', 'ListView', 'GridView', 'CustomScrollView', 'PageView',
    'NotificationListener', 'ScrollConfiguration', 'RepaintBoundary', 'Visibility', 'SafeArea', 'Hero', 'Dismissible',
    'Draggable', 'DragTarget', 'LongPressDraggable', 'ReorderableListView', 'Tooltip', 'Text', 'RichText',
    'DefaultTextStyle', 'IconTheme', 'Image', 'HapticTarget', 'HapticsProvider', 'GlassBackdrop', 'FieldSlot',
    'PageStorage', 'Title', 'Semantics', 'ExcludeSemantics', 'MergeSemantics', 'Offstage', 'TickerMode',
    'AnimatedList', 'SliverList', 'Overlay', 'OverlayPortal', 'Directionality',
    // The app's tooltip round a control (lib/ui/common.dart): the control is named by what holds it.
    'HoverTip',
  };

  static bool _isPlumbing(String name) =>
      name.startsWith('Glacier') || name.startsWith('_Glacier') || _plumbing.contains(name) || _flutterPrivate.contains(name) || _kitPrivate.contains(name);

  /// Flutter's own private widgets between a route and its page, and the kit's between a menu and its rows.
  static const _flutterPrivate = {'_ModalScope', '_OverlayEntryWidget', '_ActionsScope', '_FocusScopeWithExternalFocusNode', '_PageStorageScope'};
  static const _kitPrivate = {
    '_EdgeFade', '_Scrollbar', '_DensityPreview', '_ClearButton', '_Presence', '_PopoverEars', '_MenuPanel', '_MenuGlass',
    '_MenuRow', '_Channel', '_ToastItem',
  };

  static String _nameOf(Widget w) => w.runtimeType.toString().split('<').first;

  /// The nearest of the app's own widgets around the control that was pressed: `_ComposerBar`, `CircleSettings`.
  /// A control in a menu or sheet floating over the page is `overlay`.
  static String controlOf(BuildContext context) {
    String? found;
    context.visitAncestorElements((a) {
      final w = a.widget;
      if (w is Overlay || w is Navigator) {
        found = 'overlay';
        return false;
      }
      if (w is StatelessWidget || w is StatefulWidget) {
        final n = _nameOf(w);
        if (!_isPlumbing(n)) {
          found = n;
          return false;
        }
      }
      return true;
    });
    return found ?? 'unknown';
  }

  /// The page a route shows: the first of the app's own widgets inside it.
  static String screenOf(Route<dynamic> route) {
    if (route is! ModalRoute) return '';
    final root = route.subtreeContext;
    if (root == null) return route.settings.name ?? '';
    final queue = <Element>[];
    root.visitChildElements(queue.add);
    for (var i = 0; i < queue.length && i < 200; i++) {
      final w = queue[i].widget;
      if (w is StatelessWidget || w is StatefulWidget) {
        final n = _nameOf(w);
        if (!_isPlumbing(n)) return n;
      }
      queue[i].visitChildElements(queue.add);
    }
    return route.settings.name ?? '';
  }
}

/// The app's own actions, as PostHog names them.
abstract final class UsageEvent {
  static const appOpened = 'app_opened';
  static const tap = 'tap';
  static const longPress = 'long_press';
  static const signedOut = 'signed_out';
  static const signedIn = 'signed_in';
  static const messageSent = 'message_sent';
  static const callStarted = 'call_started';
  static const callJoined = 'call_joined';
  static const callLeft = 'call_left';
  static const fileShared = 'file_shared';
  static const circleCreated = 'circle_created';
  static const circleJoined = 'circle_joined';
  static const circleLeft = 'circle_left';
  static const friendRequested = 'friend_requested';
  static const friendAccepted = 'friend_accepted';
  static const usernameClaimed = 'username_claimed';
  static const reactionAdded = 'reaction_added';
  static const pluginAdded = 'plugin_added';
  static const pluginRemoved = 'plugin_removed';
  static const recordingStarted = 'recording_started';
  static const reportSent = 'report_sent';
  static const blocked = 'person_blocked';
  static const feedbackSent = 'feedback_sent';
}

/// Tells [Analytics] which page came to the top, once it has been built. One on each Navigator: the app's own, and
/// the frame's list and pane (lib/ui/shell.dart). [under] is the watch of what shows where this one's first route,
/// an empty pane, is on top: the list beneath it.
class AnalyticsWatch extends NavigatorObserver {
  AnalyticsWatch({this.under});
  final AnalyticsWatch? under;

  /// The route on top of this watch's Navigator.
  Route<dynamic>? top;

  void _top(Route<dynamic>? route) {
    top = route;
    if (route == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shown = route.isFirst && under?.top != null ? under!.top! : route;
      Analytics.instance.screenOpened(Analytics.screenOf(shown));
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _top(route);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _top(previousRoute);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _top(newRoute);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _top(previousRoute);
}

class _Lifecycle with WidgetsBindingObserver {
  _Lifecycle(this.analytics);
  final Analytics analytics;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      unawaited(analytics.flush());
    }
  }
}
