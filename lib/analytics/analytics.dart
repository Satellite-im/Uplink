import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart' show GlacierPressable;

import '../app_state.dart';
import '../l10n/words.dart';
import '../me/me.dart';
import '../net/net.dart' show Net;
import '../net/relay_web.dart';
import '../platform_info.dart';
import '../sms.dart';
import '../voice/channels.dart' show Voice;
import '../web/http.dart' show pageHttp;

/// Usage events, to PostHog (Matt, 2026-11-29: "implement posthog analytics for all actions in the app and track
/// usernames to actions"): every press of a control, every page opened and the app's own actions named in
/// [UsageEvent], each under this install's username once it has one, else an id made for this install.
///
/// On unless the person turns it off (Settings › Privacy › Share usage, [shareKey]), and nothing at all in a build
/// made without a project key (`--dart-define=POSTHOG_KEY=phc_…`), which tests and development builds are. What is
/// sent is the action, where it was (a page's name and a control's widget, and the control's own name where that is
/// one of the app's own words, [labelOf]), the platform, the version and the app's language: never what anyone
/// writes, a file, a contact, a number or anyone else's username. PostHog is told not to look the address up for a
/// place (`$geoip_disable`).
///
/// **Reworked 2026-12-02** (Matt: "revamp the posthog analytics to be more detailed and reliable right now it's hard
/// to tell which page people are going to and it seems flakey with it picking up new users"). What the audit found,
/// and what answers each:
/// - Events waited in memory alone, for up to fifteen seconds: an app closed sooner, or offline until it closed, sent
///   nothing, a first launch's events with it, and a username's `$identify` lost that way was never sent again. Now
///   what waits is kept ([_queueKey]) and goes with the next launch, the first events go within seconds ([_soon]), and
///   an install not yet tied to its username is tied at the next start ([_identifiedKey]).
/// - A batch PostHog refused was sent again for ever, with everything after it stuck behind. Now a refusal that
///   sending again can't mend drops that batch ([_Refused]); anything else is tried again, each wait longer than the
///   last ([_retryIn]).
/// - Nothing said an install was new: there is [UsageEvent.appInstalled] once for each, and
///   [UsageEvent.appUpdated] with the version left.
/// - A page was named by its widget's class, so every section of Settings was one page, and in a browser the names
///   were the compiler's short ones. A page names itself ([UsagePage]: `settings/privacy`, `conversation/friend`).
/// - Once a menu or a sheet closed, every press was counted on the frame, not the page under it. The three
///   Navigators are layers now ([UsageLayer]), and a sheet is its own event ([UsageEvent.sheetOpened]), the page
///   under it still the page.
/// - No sessions: each event carries `$session_id`, a new one after half an hour with nothing pressed.
class Analytics {
  Analytics._();
  static final Analytics instance = Analytics._();

  /// The PostHog project's key, from the build.
  static const projectKey = String.fromEnvironment('POSTHOG_KEY');

  /// The relay whose `/usage` the events go through: the one in use, by its hub's address. A test sets its own.
  ///
  /// **Through the relay, never to PostHog straight** (Matt, 2026-12-04: "Close the three leaks"): sent by the device
  /// itself, each batch told PostHog this device's network address beside its username. The relay passes a batch on
  /// as it came, with nothing of the device's (relay/lib/usage_pass.dart), so PostHog sees the relay's address. A relay
  /// that passes none on (one from before, one whose keeper switched it off, one hosted in an app) gets the events
  /// kept here and tried again later, never sent anywhere else.
  static String Function() relayHub = () => Net.instance.hubUrl;

  /// Where a batch goes: [relayHub]'s `/usage`; null where that relay isn't reached the way a page is.
  static Uri? get usageUrl => relayHttpAt(relayHub(), '/usage');

  /// The person's switch: on unless switched off.
  static const shareKey = 'analytics_share';

  /// The id this install goes by until it has a username, made once and kept.
  static const _installKey = 'analytics_install_id';

  /// What waits to be sent, kept so an app closed (or offline until it closed) sends it at its next launch.
  static const _queueKey = 'analytics_queue';

  /// The version this install last ran, for [UsageEvent.appInstalled] and [UsageEvent.appUpdated].
  static const _versionKey = 'analytics_version';

  /// `<username>|<install id>` once that install id has been merged into that username (`$identify`).
  static const _identifiedKey = 'analytics_identified';

  /// Sent once [_most] are waiting, or every [_every]; a batch is [_most] at most. Never more than [_keep] held while
  /// sending fails, the newest [_keepKept] of them kept across a launch.
  static const _most = 40, _keep = 500, _keepKept = 200;
  static const _every = Duration(seconds: 10);

  /// How soon what matters most goes: a launch's first events, a username claimed, a sign-in.
  static const _soon = Duration(seconds: 2);

  /// A session ends after this long with no event; the next event starts another.
  static const _sessionGap = Duration(minutes: 30);

  /// When this process began (main.dart sets it first thing): app_opened says how long it took to be ready.
  static DateTime? launchedAt;
  bool _launchSaid = false;

  /// How often an app in use says it still is ([beat]): under five minutes, so a count of who was seen in the last
  /// five finds everyone sitting in a call or reading (Matt, 2026-12-09: "three of us are online in a voice chat but
  /// the posthog is only reporting 1 user online"; branch posthog-online's design, carried here 2026-12-11).
  static const activeEvery = Duration(minutes: 4);
  Timer? _activeTimer;

  /// Whether this device is in a call: a phone's call goes on with the app in the background, and is someone online.
  static bool Function() inCall = () => Voice.instance.session != null;

  AppState? _app;
  String _version = '';
  String? _named;
  final List<Map<String, Object?>> _queue = [];
  Timer? _timer;
  Timer? _keepTimer;
  bool _sending = false;
  int _failures = 0;

  /// What sends a batch: PostHog's `/batch/` by default; a test's own in its place.
  @visibleForTesting
  Future<void> Function(Uri url, String body)? sendWith;

  /// The time, for a test to move.
  @visibleForTesting
  DateTime Function() now = DateTime.now;

  /// The page in front, as it names itself ([UsagePage]): what a press happened on.
  String screen = '';

  /// A test's [AppState] and version, with nothing listened to and nothing read from what was kept. [opened] false:
  /// as an app started with no screen ([start]).
  @visibleForTesting
  void useForTest(AppState app, {String version = '0.0.0', bool opened = true}) {
    _app = app;
    _version = version;
    _unopened = !opened;
    _awaySince = null;
    _named = _usernameKept;
    _queue.clear();
    _timer?.cancel();
    _timer = null;
    _keepTimer?.cancel();
    _keepTimer = null;
    _activeTimer?.cancel();
    _activeTimer = null;
    _launchSaid = false;
    _failures = 0;
    _sending = false;
    screen = '';
    _screenAt = null;
    _sheet = null;
    _sheets.clear();
    _layers.clear();
    _floors.clear();
    _session = null;
    _sessionAt = null;
    _errors.clear();
    now = DateTime.now;
  }

  /// Whether events go anywhere: a key in the build, the person's switch on, and not a CI machine's launch check.
  bool get enabled => !_ci && (projectKey.isNotEmpty || sendWith != null) && (_app?.flag(shareKey) ?? false);

  /// Set where the app was started by a GitHub Actions job: glyph's Linux and Windows workflows launch each build to
  /// check it starts, and each launch came to PostHog as a new install that opened the app and left (found
  /// 2026-11-30, when sign-ups seemed missing among them).
  bool _ci = false;

  /// Starts listening: every press ([GlacierPressable.onAnyPress]), the username as it comes and goes, and the app
  /// going to the background (which sends what waits). What an earlier launch left unsent is taken up first.
  ///
  /// [opened] false: the app was started with no screen, to take what the relay held for a closed phone
  /// (Sms.noScreen). Nobody opened it, so what a launch says of itself ([begin]) waits until someone does
  /// ([cameBack]), and nothing is recorded until then ([capture]): a phone that looks every quarter of an hour would
  /// otherwise count as opened, and in use, as often.
  void start(AppState app, {required String appVersion, AssetBundle? bundle, bool opened = true}) {
    _app = app;
    _version = appVersion;
    _ci = PlatformInfo.environment['GITHUB_ACTIONS'] == 'true';
    GlacierPressable.onAnyPress = _pressed;
    Me.instance.addListener(_meChanged);
    WidgetsBinding.instance.addObserver(_Lifecycle(this));
    app.addListener(_appChanged);
    _wasOn = app.flag(shareKey);
    unawaited(_loadWords(bundle ?? rootBundle));
    _watchErrors();
    if (opened) {
      begin();
    } else {
      _unopened = true;
    }
  }

  /// Started with no screen and not opened since ([start]).
  bool _unopened = false;

  /// Hears what goes wrong, after whoever heard it before (the phone's own log, lib/main.dart): a computer and a
  /// browser's page had nobody listening.
  void _watchErrors() {
    final shown = FlutterError.onError;
    FlutterError.onError = (details) {
      failed(details.exception, details.stack);
      shown?.call(details);
    };
    final was = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      failed(error, stack);
      return was?.call(error, stack) ?? false;
    };
  }

  /// What a launch says of itself, once [_app] and [_version] are set: what waited from before, whether this install
  /// is new or was updated, that it opened, and its username where it was never tied to this install.
  @visibleForTesting
  void begin() {
    final app = _app;
    if (app == null) return;
    _restore();
    // The username as it is kept, known at once: [Me] reads the same choice, but only once it has started, and a
    // launch's first events went under the install's id until then.
    _named = _usernameKept;
    final ran = app.choice(_versionKey, '');
    // New: never ran, has no install id and no username. An install from before this was kept has one of those.
    final fresh = ran.isEmpty && app.choice(_installKey, '').isEmpty && _named == null;
    if (ran != _version) app.keep(_versionKey, _version);
    if (!enabled) return;
    if (fresh) {
      capture(UsageEvent.appInstalled, {
        r'$set_once': {'first_app_version': _version, 'first_platform': _platform, 'first_seen': now().toUtc().toIso8601String()},
      });
    } else if (ran != _version) {
      capture(UsageEvent.appUpdated, {'previous_version': ran});
    }
    // How long from the process starting to here, once a process: a launch that is slow on some phones shows.
    final began = launchedAt;
    final startup = !_launchSaid && began != null ? now().difference(began).inMilliseconds : null;
    _launchSaid = true;
    capture(UsageEvent.appOpened, {r'$set': _person, if (startup != null && startup >= 0 && startup < 600000) 'startup_ms': startup});
    _beatStart();
    _identify();
    _keepNow();
    _flushIn(_soon);
  }

  /// What PostHog keeps of the person: their latest platform, version and how this install runs.
  Map<String, Object?> get _person => {
        if (_named != null) 'username': _named,
        'platform': _platform,
        'app_version': _version,
        'mode': _mode,
        'language': Words.instance.language,
        'country': ?country,
      };

  /// The country the device is set to (its region, as in "en-US"): where people are, without an address. App events
  /// reach PostHog through the relay, so PostHog's own lookup by address could only ever see the relay's
  /// (Matt, 2026-12-11: "give things like geolocation"). Null where the device names no region.
  static String? get country {
    try {
      for (final l in PlatformDispatcher.instance.locales) {
        final c = (l.countryCode ?? '').toUpperCase();
        if (RegExp(r'^[A-Z]{2}$').hasMatch(c)) return c;
      }
    } catch (_) {}
    return null;
  }

  /// The device's offset from UTC in hours (5.5 in India): with [country], where in a wide country.
  static double get utcOffset => DateTime.now().timeZoneOffset.inMinutes / 60;

  /// Firsts kept on the person once ($set_once): when someone first sent a message, made a friend, was in a call,
  /// joined or made a circle. What activation is measured by.
  static const _firsts = {
    UsageEvent.messageSent: 'first_message_at',
    UsageEvent.friendAccepted: 'first_friend_at',
    UsageEvent.friendRequested: 'first_friend_request_at',
    UsageEvent.callJoined: 'first_call_at',
    UsageEvent.circleJoined: 'first_circle_at',
    UsageEvent.circleCreated: 'first_circle_made_at',
    UsageEvent.fileShared: 'first_file_at',
  };

  /// [props] with the first time of [event] set once on the person, where it is one of [_firsts] not said yet here.
  Map<String, Object?> _withFirst(String event, Map<String, Object?> props) {
    final key = _firsts[event];
    final app = _app;
    if (key == null || app == null || app.choice('analytics_$key', '').isNotEmpty) return props;
    final at = now().toUtc().toIso8601String();
    app.keep('analytics_$key', at);
    final once = props[r'$set_once'];
    return {...props, r'$set_once': {if (once is Map) ...once, key: at}};
  }

  /// The heartbeat started, once: every [activeEvery] it [beat]s.
  void _beatStart() => _activeTimer ??= Timer.periodic(activeEvery, (_) => beat());

  /// Says the app is still in use ([UsageEvent.appActive]): in front, or in a call (in front or not). Nothing from an
  /// app in the background and not in a call, or started with no screen and not opened since ([capture]).
  @visibleForTesting
  void beat() {
    final call = inCall();
    final front = _awaySince == null;
    if (!front && !call) return;
    capture(UsageEvent.appActive, {'in_call': call, 'in_front': front});
  }

  String? get _usernameKept {
    final u = Me.instance.started ? (Me.instance.username ?? '') : (_app?.choice('me_username', '') ?? '');
    return u.isEmpty ? null : u;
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
      app.keep(_installKey, id);
    }
    return id;
  }

  // --- sessions ---------------------------------------------------------------------------------------------------

  String? _session;
  DateTime? _sessionAt;

  /// The session [at] belongs to: the one running, or a new one after [_sessionGap] with nothing.
  String _sessionFor(DateTime at) {
    final last = _sessionAt;
    if (_session == null || last == null || at.difference(last) > _sessionGap) _session = uuid7(at);
    _sessionAt = at;
    return _session!;
  }

  /// A UUID of version 7: its first 48 bits the time in milliseconds, the rest random. What PostHog asks of a
  /// session's id, and what tells it an event sent twice is one event.
  @visibleForTesting
  static String uuid7(DateTime at) {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    // By division, not shifts: in a browser a shift is of 32 bits.
    var ms = at.millisecondsSinceEpoch;
    for (var i = 5; i >= 0; i--) {
      b[i] = ms % 256;
      ms = ms ~/ 256;
    }
    b[6] = (b[6] & 0x0f) | 0x70;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  // --- capturing --------------------------------------------------------------------------------------------------

  /// Records [event], with [props] beside it: kept to send with the next batch.
  /// Told of every event captured, whether or not usage is shared: what the app counts for itself (the feedback strip
  /// over the compose box counts messages sent, lib/ui/feedback_tab.dart). Nothing told here leaves the device.
  static void Function(String event)? heard;

  void capture(String event, [Map<String, Object?> props = const {}]) {
    heard?.call(event);
    // Started with no screen and not opened since ([start]): nobody is using the app, and nothing is said of it.
    if (!enabled || _unopened) return;
    props = _withFirst(event, props);
    final country = Analytics.country;
    final at = now();
    final sheet = _sheet;
    _queue.add({
      'event': event,
      'uuid': uuid7(at),
      'distinct_id': distinctId,
      'timestamp': at.toUtc().toIso8601String(),
      'properties': {
        'distinct_id': distinctId,
        r'$session_id': _sessionFor(at),
        if (screen.isNotEmpty) r'$screen_name': screen,
        if (screen.isNotEmpty) 'screen_group': groupOf(screen),
        'sheet': ?sheet,
        'platform': _platform,
        'mode': _mode,
        'app_version': _version,
        r'$app_version': _version,
        r'$os': _os,
        if (PlatformInfo.operatingSystemVersion.isNotEmpty) r'$os_version': PlatformInfo.operatingSystemVersion,
        r'$device_type': _deviceType,
        'language': Words.instance.language,
        'country': ?country,
        'utc_offset': utcOffset,
        r'$lib': 'uplink',
        r'$lib_version': _version,
        r'$geoip_disable': true,
        ...props,
      },
    });
    if (_queue.length > _keep) _queue.removeRange(0, _queue.length - _keep);
    if (_queue.length >= _most) {
      _keepSoon();
      unawaited(flush());
    } else if (UsageEvent.urgent.contains(event)) {
      // Written down at once: these are the ones that must not be lost with an app closed the next second.
      _keepNow();
      _flushIn(_soon);
    } else {
      _keepSoon();
      _flushIn(_every);
    }
  }

  /// Sends within [wait], sooner where a send is due sooner already. Not while a failed send waits its turn again.
  void _flushIn(Duration wait) {
    if (_failures > 0 && _timer != null) return;
    final due = _due;
    final at = now().add(wait);
    if (_timer != null && due != null && !at.isBefore(due)) return;
    _timer?.cancel();
    _due = at;
    _timer = Timer(wait, () => unawaited(flush()));
  }

  DateTime? _due;

  /// How long until a failed send is tried again: 15 seconds, then double each time, ten minutes at most.
  @visibleForTesting
  static Duration retryIn(int failures) => Duration(seconds: min(600, 15 * pow(2, max(0, failures - 1)).toInt()));

  /// Sends what waits, now, a batch at a time. A batch that fails is kept and tried again later ([retryIn]); one
  /// PostHog refuses as it is (a 4xx: sending it again would be refused again) is dropped, so what comes after it goes.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    _due = null;
    if (_sending || _queue.isEmpty) return;
    if (!enabled) {
      _queue.clear();
      _keepNow();
      return;
    }
    _sending = true;
    try {
      // A few batches at most in one go: what an offline week left goes over the next minutes, not in one burst.
      for (var i = 0; i < 5 && _queue.isNotEmpty; i++) {
        final batch = _queue.take(_most).toList();
        try {
          // Never waited on for ever: a send that hung would hold [_sending] and nothing after it would go.
          final url = usageUrl;
          if (url == null) throw const HttpException('no relay to send usage through');
          await (sendWith ?? _post)(
            url,
            jsonEncode({'api_key': projectKey, 'sent_at': now().toUtc().toIso8601String(), 'batch': batch}),
          ).timeout(const Duration(seconds: 30));
        } on _Refused {
          // Dropped below, as if sent.
        }
        // By what they are, not by where they were: the list may have lost its oldest while this was being sent.
        final sent = {for (final e in batch) e['uuid']};
        _queue.removeWhere((e) => sent.contains(e['uuid']));
        _failures = 0;
      }
    } catch (_) {
      // Offline, PostHog unreachable or busy: kept, and tried again after a while, whether or not anything new comes.
      _failures++;
    } finally {
      _sending = false;
      _keepNow();
    }
    if (_queue.isNotEmpty && _timer == null) {
      final wait = _failures > 0 ? retryIn(_failures) : _every;
      _due = now().add(wait);
      _timer = Timer(wait, () => unawaited(flush()));
    }
  }

  Future<void> _post(Uri url, String body) async {
    final bytes = utf8.encode(body);
    if (PlatformInfo.isWeb) {
      final res = await pageHttp('POST', url, {'content-type': 'application/json'}, bytes, most: 64 * 1024);
      _judge(res.status, passed: res.headers[relayPassHeader]);
      return;
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(url);
      req.headers.contentType = ContentType.json;
      req.add(bytes);
      final res = await req.close();
      await res.drain<void>();
      _judge(res.statusCode, passed: res.headers.value(relayPassHeader));
    } finally {
      client.close(force: true);
    }
  }

  /// A 4xx is a refusal of this batch as it is, but for 408 (too slow) and 429 (too many): those, and a 5xx, are
  /// tried again. So is any answer the relay didn't say it passed on ([passed], its `x-relay-pass`, is not `usage`):
  /// a relay from before answers 200 to anything, and a web server in front of one without the route 404.
  @visibleForTesting
  static void judge(int status, {String? passed = 'usage'}) => _judge(status, passed: passed);

  static void _judge(int status, {required String? passed}) {
    if (passed != 'usage') throw const HttpException('the relay passes no usage events on');
    if (status < 300) return;
    if (status >= 400 && status < 500 && status != 408 && status != 429) throw _Refused(status);
    throw HttpException('PostHog said $status');
  }

  // --- kept across a launch ---------------------------------------------------------------------------------------

  /// Keeps what waits, where it has waited longer than a send takes to come round ([_every]): with PostHog reached,
  /// the list is empty again by then and nothing is written at all. What must not wait that long is kept at once
  /// ([UsageEvent.urgent], the app leaving the front, a send that failed).
  void _keepSoon() => _keepTimer ??= Timer(_every + const Duration(seconds: 2), _keepNow);

  void _keepNow() {
    _keepTimer?.cancel();
    _keepTimer = null;
    final app = _app;
    if (app == null) return;
    final from = max(0, _queue.length - _keepKept);
    app.keep(_queueKey, _queue.isEmpty ? '' : jsonEncode(_queue.sublist(from)));
  }

  /// Takes up what an earlier launch left unsent. Anything unreadable is let go.
  void _restore() {
    final app = _app;
    if (app == null) return;
    final kept = app.choice(_queueKey, '');
    if (kept.isEmpty) return;
    if (!enabled) {
      app.keep(_queueKey, '');
      return;
    }
    try {
      final have = {for (final e in _queue) e['uuid']};
      final was = [
        for (final e in jsonDecode(kept) as List)
          if (e is Map && e['event'] is String && e['properties'] is Map && !have.contains(e['uuid'])) e.cast<String, Object?>(),
      ];
      _queue.insertAll(0, was);
    } catch (_) {
      app.keep(_queueKey, '');
    }
  }

  // --- who --------------------------------------------------------------------------------------------------------

  /// Ties this install's id to the username, once for each pair: what the install did before it had a username is
  /// that person's too. Asked at every start as well as when a username comes, so one that was never sent (the app
  /// closed first, on a build that kept nothing) is sent now.
  void _identify() {
    final app = _app, name = _named;
    if (app == null || name == null || !enabled) return;
    final install = app.choice(_installKey, '');
    if (install.isEmpty) return;
    final pair = '$name|$install';
    if (app.choice(_identifiedKey, '') == pair) return;
    capture(r'$identify', {r'$anon_distinct_id': install, r'$set': _person});
    app.keep(_identifiedKey, pair);
  }

  /// A username claimed: the install's id merged into it, so what came before is theirs too. One let go: events go
  /// under a new install id, never tied to the next account on this device.
  void _meChanged() {
    final next = _usernameKept;
    if (next == _named) return;
    final was = _named;
    if (next != null) {
      _named = next;
      if (was == null) {
        // From an install id: merged.
        _identify();
      } else {
        // From another username (an account switched, a relay changed): never merged, two people aren't one. The
        // install's id is theirs no longer either.
        _app?.keep(_installKey, '');
        capture(r'$identify', {r'$set': _person});
        _session = null;
      }
      _flushIn(_soon);
    } else {
      capture(UsageEvent.signedOut);
      unawaited(flush());
      _named = null;
      _app?.keep(_installKey, '');
      _session = null;
    }
  }

  /// The username came, went or changed (a test's call: the app's is [_appChanged] and [Me]'s own telling).
  @visibleForTesting
  void usernameChanged() => _meChanged();

  bool _wasOn = true;
  void _appChanged() {
    final on = _app?.flag(shareKey) ?? false;
    if (on != _wasOn) {
      _wasOn = on;
      if (!on) {
        _queue.clear();
        _keepNow();
      }
    }
    // The username is one of the app's choices: heard here too, where [Me] has not started (a paired computer).
    _meChanged();
  }

  static String get _platform {
    if (PlatformInfo.isWeb) return 'web';
    if (PlatformInfo.isAndroid) return 'android';
    if (PlatformInfo.isIOS) return 'ios';
    if (PlatformInfo.isMacOS) return 'mac';
    if (PlatformInfo.isWindows) return 'windows';
    return 'linux';
  }

  /// The system, as PostHog's own charts name them.
  static String get _os => switch (_platform) { 'web' => 'Web', 'android' => 'Android', 'ios' => 'iOS', 'mac' => 'Mac OS X', 'windows' => 'Windows', _ => 'Linux' };

  static String get _deviceType => PlatformInfo.isAndroid || PlatformInfo.isIOS || (PlatformInfo.isWeb && !Sms.browserWide) ? 'Mobile' : 'Desktop';

  /// How this install runs: a page in a browser, a computer paired with a phone, a device with its own account, or
  /// the phone the texts are on.
  static String get _mode => Sms.browser ? 'browser' : (Sms.paired ? 'paired' : (Sms.phoneTexts ? 'own+texts' : (Sms.standalone ? 'own' : 'phone')));

  // --- the app coming and going ------------------------------------------------------------------------------------

  DateTime? _awaySince;

  /// The app left the front: said, and what waits is sent and kept, since it may never come back.
  void wentAway() {
    if (_awaySince != null) return;
    _awaySince = now();
    capture(UsageEvent.appBackgrounded, {if (_screenAt != null) 'screen_s': now().difference(_screenAt!).inSeconds});
    _keepNow();
    unawaited(flush());
  }

  /// The app is in front again.
  void cameBack() {
    // In front for the first time, over a start with no screen: this is the launch.
    if (_unopened) {
      _unopened = false;
      _awaySince = null;
      begin();
      return;
    }
    final since = _awaySince;
    if (since == null) return;
    _awaySince = null;
    capture(UsageEvent.appForegrounded, {'away_s': now().difference(since).inSeconds});
    // The page in front is looked at from now.
    if (_screenAt != null) _screenAt = now();
  }

  // --- which page, by what each layer shows -------------------------------------------------------------------------

  /// What each Navigator has on top, by [UsagePage] name; a layer with nothing of its own on top has no entry.
  final Map<UsageLayer, String> _layers = {};
  DateTime? _screenAt;
  String? _sheet;

  /// A layer's top changed: [name] is the page there now, or null where the layer shows nothing of its own (the
  /// pane empty, the app's Navigator back at its frame). The page in front is the app's own where it has one, else
  /// the pane's, else the list's.
  void layerShows(UsageLayer layer, String? name) {
    if (name == null || name.isEmpty) {
      _layers.remove(layer);
    } else {
      _layers[layer] = name;
    }
    _frontChanged();
  }

  /// What a layer's Navigator shows under everything opened on it, where that is a page drawn in place
  /// ([UsageScreen]): the welcome, the walkthrough's step, the list of conversations' tab. It is the layer's page
  /// while nothing is open over it, and may change with no route coming or going.
  final Map<UsageLayer, String> _floors = {};

  /// [name] is drawn as [layer]'s floor now.
  void floorShows(UsageLayer layer, String name) {
    if (name.isEmpty || _floors[layer] == name) return;
    final first = !_floors.containsKey(layer);
    _floors[layer] = name;
    _frontChanged();
    // The list beside a page that is open (a computer's window) changing its tab is no change of page: said on its
    // own, so that which tabs are used is known there too.
    if (!first && layer == UsageLayer.list && screen != name) capture(UsageEvent.listShown, {'list': name});
  }

  /// The page drawn in place as [layer]'s floor left the tree, unless another took its place already.
  void floorLeft(UsageLayer layer, String name) {
    if (_floors[layer] != name) return;
    _floors.remove(layer);
    _frontChanged();
  }

  void _frontChanged() {
    for (final l in const [UsageLayer.app, UsageLayer.pane, UsageLayer.list]) {
      final n = _layers[l] ?? _floors[l];
      if (n != null) return screenOpened(n);
    }
  }

  /// The page [layer] shows: what is open on it, else its floor.
  @visibleForTesting
  String? pageOn(UsageLayer layer) => _layers[layer] ?? _floors[layer];

  /// A page came to the front. Said with how long the one before it was there.
  void screenOpened(String name, [Map<String, Object?> props = const {}]) {
    if (name.isEmpty || name == screen) return;
    final was = screen, since = _screenAt;
    final at = now();
    screen = name;
    _screenAt = at;
    capture(r'$screen', {
      r'$screen_name': name,
      'screen_group': groupOf(name),
      if (was.isNotEmpty) 'previous_screen': was,
      if (was.isNotEmpty && since != null) 'previous_screen_s': at.difference(since).inSeconds,
      ...props,
    });
  }

  /// A menu, a sheet or a dialog opened over the page on [layer]'s Navigator ([name]), or its last one closed
  /// (null). The page under it is still the page; what is pressed meanwhile says which sheet it was in.
  void sheetShows(UsageLayer layer, String? name) {
    if (name == null || name.isEmpty) {
      _sheets.remove(layer);
    } else {
      _sheets[layer] = name;
    }
    final front = _sheets[UsageLayer.app] ?? _sheets[UsageLayer.pane] ?? _sheets[UsageLayer.list];
    if (front == _sheet) return;
    _sheet = front;
    if (front != null) capture(UsageEvent.sheetOpened, {'sheet': front});
  }

  final Map<UsageLayer, String> _sheets = {};

  /// A page's kind: its name up to the first slash (`settings/privacy` is `settings`).
  static String groupOf(String name) => name.split('/').first;

  /// [kind] and [title] as a page's name, where the title is one of the app's own words: a menu titled "Start
  /// something new" is `menu/start-something-new`. [kind] alone where the title is anything else (a person's name,
  /// a circle's), and where [bare] is false nothing at all, for a page that should then be named by what is in it.
  String named(String kind, String? title, {bool bare = true}) {
    final own = ownWord(title);
    if (own == null) return bare ? kind : '';
    final s = slug(own);
    return s.isEmpty ? (bare ? kind : '') : '$kind/$s';
  }

  /// [words] as part of a page's name: small letters and digits, a hyphen where anything else was.
  static String slug(String words) => words.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');

  // --- presses ------------------------------------------------------------------------------------------------------

  void _pressed(BuildContext context, {required bool long}) {
    if (!enabled) return;
    final label = labelOf(context);
    final where = controlOf(context);
    capture(long ? UsageEvent.longPress : UsageEvent.tap, {'where': where, 'label': ?label, 'control': label == null ? where : '$where: $label'});
  }

  /// The app's own English words (assets/l10n/app_en.arb, which tool/l10n.dart makes from the code): a control's
  /// name is sent only where it is one of these.
  Set<String> _ownWords = const {};

  @visibleForTesting
  set ownWordsForTest(Set<String> words) => _ownWords = words;

  Future<void> _loadWords(AssetBundle bundle) async {
    try {
      _ownWords = Words.parseArb(await bundle.loadString('assets/l10n/app_en.arb')).values.toSet();
    } catch (_) {
      // No names then: where a press was is still said.
    }
  }

  /// [shown] where it is one of the app's own words, in English whatever language it is drawn in; null for anything
  /// else, which is what someone wrote or is called.
  String? ownWord(String? shown) {
    if (shown == null || shown.isEmpty || shown.length > 60) return null;
    final english = Words.instance.englishOf(shown);
    return _ownWords.contains(english) ? english : null;
  }

  /// The pressed control's own name, where it is one of the app's own words ("Send", "Share usage", "Mute"): the
  /// control's label, else the name of the row or button the app drew it in ([UsageLabeled]). Null for anything
  /// else: a conversation's row is named for a person, and never said.
  String? labelOf(BuildContext context) {
    final w = context.widget;
    if (w is GlacierPressable) {
      final own = ownWord(w.semanticLabel);
      if (own != null) return own;
    }
    String? found;
    var steps = 0;
    context.visitAncestorElements((a) {
      final Object x = a.widget;
      if (x is Overlay || x is Navigator || ++steps > 40) return false;
      if (x is UsageLabeled) {
        found = ownWord(x.usageLabel);
        return false;
      }
      return true;
    });
    return found;
  }

  // --- naming where a press was, and which page is open, never by what they show --------------------------------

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
    // What PostHog showed presses filed under on 2026-12-02, none of which says where in the app they were:
    // Flutter's scrollbars and overscroll, the window's drag strip, what Settings wraps each row in, and the app's
    // own button and row kinds, which say what they are by their label instead ([labelOf]).
    'RawScrollbar', 'Scrollbar', 'GlowingOverscrollIndicator', 'StretchingOverscrollIndicator', 'ExcludeFocus',
    '_SelectionKeepAlive', 'AutomaticKeepAlive', 'KeepAlive', 'WindowDragArea', 'SettingsFindableMark', 'SettingsRise',
    'IconTap', 'SettingRow', 'SettingRowBox', 'Pick', 'GoWord',
    // What the frame wraps every page of its pane in, and what is under them (lib/ui/shell.dart): every page opened
    // in the pane was named `_PanePage` for it, a conversation, a circle's space and each section of Settings alike
    // (found 2026-12-02).
    '_PanePage', 'PaneRoot', '_Base', 'UsageScreen', 'UsageName',
  };

  static bool _isPlumbing(String name) =>
      name.startsWith('Glacier') || name.startsWith('_Glacier') || _plumbing.contains(name) || _flutterPrivate.contains(name) || _kitPrivate.contains(name);

  /// Flutter's own private widgets between a route and its page, and the kit's between a menu and its rows.
  static const _flutterPrivate = {'_ModalScope', '_OverlayEntryWidget', '_ActionsScope', '_FocusScopeWithExternalFocusNode', '_PageStorageScope'};
  static const _kitPrivate = {
    '_EdgeFade', '_Scrollbar', '_DensityPreview', '_ClearButton', '_Presence', '_PopoverEars', '_MenuPanel', '_MenuGlass',
    '_MenuRow', '_Channel', '_ToastItem',
  };

  /// A widget's class, where the build kept it: a browser's build shortens every class to a letter or two
  /// (`minified:aB`), which names nothing.
  static String? _nameOf(Widget w) {
    final n = w.runtimeType.toString().split('<').first;
    return n.startsWith('minified:') ? null : n;
  }

  /// The nearest of the app's own widgets around the control that was pressed: `_ComposerBar`, `CircleSettings`.
  /// A control in a menu or sheet floating over the page is `overlay`; `unknown` where the build kept no names (a
  /// browser's), and the control's [labelOf] says what it was.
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
        if (n != null && !_isPlumbing(n)) {
          found = n;
          return false;
        }
      }
      return true;
    });
    return found ?? 'unknown';
  }

  /// The page a route shows: what the first widget in it that names itself says ([UsagePage]), else the class of the
  /// first of the app's own widgets inside it, else the route's own name.
  static String screenOf(Route<dynamic> route) => _look(route, classToo: true) ?? '';

  /// What the page in [route] calls itself ([UsagePage]); null where nothing in it names itself.
  static String? pageOf(Route<dynamic> route) => _look(route, classToo: false);

  static String? _look(Route<dynamic> route, {required bool classToo}) {
    if (route is! ModalRoute) return null;
    final root = route.subtreeContext;
    if (root == null) return classToo ? route.settings.name : null;
    String? first;
    var firstAt = 0;
    final queue = <Element>[];
    root.visitChildElements(queue.add);
    for (var i = 0; i < queue.length && i < 240; i++) {
      final w = queue[i].widget;
      final Object page = w;
      // One that has no name of its own to give (a titled page whose title is someone's name) is passed by.
      if (page is UsagePage && page.usagePage.isNotEmpty) return page.usagePage;
      if (w is UsageScreen) return w.name;
      // A Navigator inside the page is another layer, with a watch and pages of its own.
      if (w is Navigator) continue;
      if (first == null && (w is StatelessWidget || w is StatefulWidget)) {
        final n = _nameOf(w);
        if (n != null && !_isPlumbing(n)) {
          first = n;
          firstAt = i;
        }
      }
      // A page names itself at its top: past the first of the app's own widgets, only a little further is looked.
      if (first != null && i > firstAt + 60) break;
      queue[i].visitChildElements(queue.add);
    }
    return classToo ? (first ?? route.settings.name) : null;
  }

  // --- errors -------------------------------------------------------------------------------------------------------

  final Set<String> _errors = {};

  /// Something went wrong in the app's own code: said once for each kind and place in a launch, twenty at most, as
  /// the error's class and the line of the app's code it passed through. Never its words, which may quote what
  /// someone wrote.
  void failed(Object error, StackTrace? stack) {
    if (!enabled || _errors.length >= 20) return;
    final kind = _errorKind(error);
    final at = placeOf(stack);
    if (!_errors.add('$kind@$at')) return;
    capture(UsageEvent.appError, {'error': kind, 'at': at});
  }

  static String _errorKind(Object error) {
    final n = error.runtimeType.toString();
    return n.startsWith('minified:') ? 'Error' : n;
  }

  /// The first line of the app's own code in [stack], as `lib/ui/thread.dart:120`; empty where there is none.
  @visibleForTesting
  static String placeOf(StackTrace? stack) {
    final m = RegExp(r'package:ghost_messaging/([^\s:)]+\.dart):(\d+)').firstMatch(stack?.toString() ?? '');
    return m == null ? '' : 'lib/${m.group(1)}:${m.group(2)}';
  }
}

/// PostHog refused a batch as it is: sending it again would be refused again.
class _Refused implements Exception {
  _Refused(this.status);
  final int status;
}

/// A page that names itself for usage events: `settings/privacy`, `conversation/friend`, `circle/space/chat`. Small
/// letters and dashes between slashes, the page's kind first, and never anything the page shows (a person, a
/// circle's name, a conversation's id). A page's widget implements this; a route with none is named by its
/// widget's class, which a browser's build does not keep.
abstract interface class UsagePage {
  String get usagePage;
}

/// A page that is not a route of its own, named while it is drawn: the app's first page swapped for another in
/// place (the welcome, the walkthrough, a computer's pairing), which no Navigator tells of.
class UsageScreen extends StatefulWidget {
  const UsageScreen(this.name, {super.key, required this.child});
  final String name;
  final Widget child;

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  UsageLayer _layer = UsageLayer.app;
  ModalRoute<dynamic>? _route;

  /// What was last said as the floor, and of which layer.
  (UsageLayer, String)? _floor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Which Navigator this is in says which layer it is a page of; the route in it, whether it is that layer's
    // floor or a page opened over it.
    final nav = Navigator.maybeOf(context);
    _layer = nav?.widget.observers.whereType<AnalyticsWatch>().firstOrNull?.layer ?? UsageLayer.app;
    _route = ModalRoute.of(context);
    _say();
  }

  @override
  void didUpdateWidget(UsageScreen old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name) _say(renamed: true);
  }

  void _say({bool renamed = false}) {
    final a = Analytics.instance;
    final route = _route;
    if (route == null || route.isFirst) {
      final was = _floor;
      _floor = (_layer, widget.name);
      a.floorShows(_layer, widget.name);
      if (was != null && was.$1 != _layer) a.floorLeft(was.$1, was.$2);
    } else if (renamed && route.isCurrent) {
      // A page opened over the floor is named by its Navigator's watch as it opens; a new name while it is in
      // front is said here.
      a.layerShows(_layer, widget.name);
    }
  }

  @override
  void dispose() {
    final was = _floor;
    if (was != null) Analytics.instance.floorLeft(was.$1, was.$2);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A row or button drawn with a name of its own (a setting's row, an icon's button): what a press inside it is
/// called, where the name is one of the app's own words ([Analytics.labelOf]). The English as the code wrote it.
abstract interface class UsageLabeled {
  String? get usageLabel;
}

/// Names what is drawn inside it for usage events, where nothing around it has a name to give: a menu's choice.
class UsageName extends StatelessWidget implements UsageLabeled {
  const UsageName(this.usageLabel, {super.key, required this.child});

  @override
  final String? usageLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// The app's three Navigators, front to back: the app's own (a page over everything), the frame's pane, and what
/// stands in the list's place (lib/ui/shell.dart).
enum UsageLayer { app, pane, list }

/// The app's own actions, as PostHog names them.
abstract final class UsageEvent {
  static const appInstalled = 'app_installed';
  static const appUpdated = 'app_updated';
  static const appOpened = 'app_opened';
  static const appBackgrounded = 'app_backgrounded';
  static const appForegrounded = 'app_foregrounded';
  static const appError = 'app_error';
  static const sheetOpened = 'sheet_opened';
  static const listShown = 'list_shown';
  static const tap = 'tap';
  static const longPress = 'long_press';
  static const signedOut = 'signed_out';
  static const signedIn = 'signed_in';
  static const accountCreated = 'account_created';
  static const usernameRefused = 'username_refused';
  static const signupTried = 'signup_tried';
  static const signupStopped = 'signup_stopped';
  static const signupDone = 'signup_done';
  static const onboardingStep = 'onboarding_step';
  static const onboardingDone = 'onboarding_done';
  static const usernamePrompted = 'username_prompted';
  static const usernamePutOff = 'username_put_off';
  static const messageSent = 'message_sent';
  static const callStarted = 'call_started';
  static const callJoined = 'call_joined';
  static const callLeft = 'call_left';
  static const screenShared = 'screen_shared';
  static const fileShared = 'file_shared';
  static const folderSynced = 'folder_synced';
  static const circleCreated = 'circle_created';
  static const circleJoined = 'circle_joined';
  static const circleLeft = 'circle_left';
  static const spaceCreated = 'space_created';
  static const inviteMade = 'invite_made';
  static const friendRequested = 'friend_requested';
  static const friendAccepted = 'friend_accepted';
  static const usernameClaimed = 'username_claimed';
  static const reactionAdded = 'reaction_added';
  static const pluginAdded = 'plugin_added';
  static const pluginRemoved = 'plugin_removed';
  static const recordingStarted = 'recording_started';
  static const recordingStopped = 'recording_stopped';
  static const searched = 'searched';
  static const reportSent = 'report_sent';
  static const blocked = 'person_blocked';
  static const feedbackSent = 'feedback_sent';
  static const updateRestarted = 'update_restarted';
  static const devicePaired = 'device_paired';

  // Added 2026-12-11 (0.13.60), where data fell off (Matt: "audit our current posthog implemetation in app and see if
  // we can capture better metrics and see where data is falling off").
  /// The app still in use, every [Analytics.activeEvery]: in front, or in a call ([Analytics.beat]). What tells who
  /// is online, with `in_call` for who is in a call.
  static const appActive = 'app_active';

  /// A message that did not go: {chat, kind}. message_sent is said as it is tried.
  static const messageFailed = 'message_failed';

  /// A call that could not be joined: {reason}.
  static const callFailed = 'call_failed';

  /// Asked to show notifications: {granted, from}.
  static const notificationPermission = 'notification_permission';

  /// A notification pressed: {kind}.
  static const notificationOpened = 'notification_opened';

  /// The recovery words seen through just after sign-up: {seconds}.
  static const recoveryWordsDone = 'recovery_words_done';

  /// The relay this device keeps its link to, lost or back: {state, after_s}.
  static const relayConnection = 'relay_connection';

  /// A task written to Claude in the Claude chat: {model, effort, files, reply}.
  static const claudeTask = 'claude_task';

  /// A plugin turned on or off: {plugin, on}.
  static const pluginToggled = 'plugin_toggled';

  /// What goes within seconds, not with the next batch: who someone is and that they came, which a launch closed
  /// early would otherwise leave for the next.
  static const urgent = {appInstalled, appUpdated, usernameClaimed, signedIn, signedOut, accountCreated, onboardingDone, signupDone, signupStopped, updateRestarted, r'$identify'};
}

/// Tells [Analytics] what is on top of one Navigator, once it has been built. One on each: the app's own
/// ([AnalyticsWatch.new]), and the frame's pane and list (lib/ui/shell.dart).
///
/// On the app's own Navigator a route that does not cover the page (a menu, a sheet, a dialog) is a sheet over the
/// page, not a page: every press after one closed used to be counted on the frame.
class AnalyticsWatch extends NavigatorObserver {
  AnalyticsWatch({this.layer = UsageLayer.app});
  final UsageLayer layer;

  /// The routes on this watch's Navigator, the top one last.
  final List<Route<dynamic>> _stack = [];

  /// The route on top of this watch's Navigator.
  Route<dynamic>? get top => _stack.lastOrNull;

  static bool _isSheet(Route<dynamic> r) => r is PopupRoute || (r is ModalRoute && !r.opaque);

  void _changed() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final a = Analytics.instance;
      final sheet = _stack.lastWhere((r) => !r.isFirst && _isSheet(r) && r.isActive, orElse: () => _none);
      a.sheetShows(layer, identical(sheet, _none) ? null : _named(sheet, 'sheet'));
      // The page: the topmost route that covers what is under it.
      final page = _stack.lastWhere((r) => r.isActive && (r.isFirst || !_isSheet(r)), orElse: () => _none);
      // A Navigator's first route is its floor: the app's frame, the empty pane, the list of conversations. What is
      // drawn there says so itself ([UsageScreen]), since it changes with no route coming or going.
      if (identical(page, _none) || page.isFirst) return a.layerShows(layer, null);
      a.layerShows(layer, _named(page, 'page'));
    });
  }

  static String _named(Route<dynamic> r, String otherwise) {
    final n = Analytics.screenOf(r);
    return n.isEmpty ? otherwise : n;
  }

  static final Route<dynamic> _none = PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox());

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.add(route);
    _changed();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _changed();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : _stack.indexOf(oldRoute);
    if (newRoute != null) {
      if (i >= 0) {
        _stack[i] = newRoute;
      } else {
        _stack.add(newRoute);
      }
    } else if (i >= 0) {
      _stack.removeAt(i);
    }
    _changed();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _changed();
  }
}

class _Lifecycle with WidgetsBindingObserver {
  _Lifecycle(this.analytics);
  final Analytics analytics;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A window that only lost the keyboard to another (inactive) is still in front of the person.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      analytics.wentAway();
    } else if (state == AppLifecycleState.resumed) {
      analytics.cameBack();
    }
  }
}
