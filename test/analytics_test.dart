import 'dart:convert';

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/analytics/analytics.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides;
import 'package:glacier/glacier.dart';

/// Usage events to PostHog (lib/analytics; Matt, 2026-11-29: "implement posthog analytics for all actions in the app
/// and track usernames to actions"): what a batch carries, the switch that stops it, and how a press and a page are
/// named, never by what they show.
///
/// And what the rework of 2026-12-02 is held to (Matt: "revamp the posthog analytics to be more detailed and
/// reliable right now it's hard to tell which page people are going to and it seems flakey with it picking up new
/// users"): nothing lost with an app closed or offline, a new install said once, a username tied to its install
/// even where the first try was lost, a page named by itself, and a sheet that is not a page.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sent = <Map<String, Object?>>[];
  Object? refuse;
  setUp(() {
    sent.clear();
    refuse = null;
    Analytics.instance.sendWith = (url, body) async {
      // Through the relay in use, never to PostHog straight (relay/lib/usage_pass.dart; Matt, 2026-12-04: "Close the
      // three leaks").
      expect(url.toString(), 'https://deepspaceshipping.co/usage');
      if (refuse != null) throw refuse!;
      sent.add((jsonDecode(body) as Map).cast<String, Object?>());
    };
  });
  tearDown(() {
    Analytics.instance.useForTest(AppState());
    Analytics.instance.sendWith = null;
    Analytics.instance.ownWordsForTest = const {};
    Words.instance.setForTest('en', const {});
  });

  List<Map<String, Object?>> events() => [for (final b in sent) for (final e in b['batch']! as List) (e as Map).cast<String, Object?>()];
  Map<String, Object?> props(Map<String, Object?> e) => (e['properties']! as Map).cast<String, Object?>();
  List<String> names() => [for (final e in events()) e['event']! as String];

  test('an event goes under this install\'s own id, with the screen, the session, the platform and the version', () async {
    final app = AppState();
    Analytics.instance.useForTest(app, version: '1.2.3');
    Analytics.instance.screen = 'conversation/friend';
    Analytics.instance.capture(UsageEvent.messageSent, {'kind': 'friend'});
    await Analytics.instance.flush();
    final e = events().single;
    expect(e['event'], 'message_sent');
    expect(e['uuid'], matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')), reason: 'PostHog tells an event sent twice by its id');
    final p = props(e);
    expect(p['distinct_id'], hasLength(32));
    expect(p['distinct_id'], app.choice('analytics_install_id', ''), reason: 'the same id every time, kept');
    expect(e['distinct_id'], p['distinct_id']);
    expect(p[r'$screen_name'], 'conversation/friend');
    expect(p['screen_group'], 'conversation');
    expect(p[r'$session_id'], matches(RegExp(r'^[0-9a-f-]{36}$')));
    expect(p['app_version'], '1.2.3');
    expect(p[r'$app_version'], '1.2.3');
    expect(p[r'$os'], isNotEmpty);
    expect(p['kind'], 'friend');
    expect(p[r'$geoip_disable'], true);
    expect(p.containsKey(r'$set'), isFalse, reason: 'no username claimed, none sent');
    expect(sent.single['sent_at'], isNotNull, reason: 'so PostHog can right a device whose clock is wrong');
  });

  // Matt, 2026-12-11: "revamp our dashboards to be more detailed … give things like geolocation and more … see where
  // data is falling off".
  group('where people are and where they fall off', () {
    test('every event says the device\'s country by its region and its offset from UTC, never an address', () async {
      final app = AppState();
      Analytics.instance.useForTest(app, version: '1.0.0');
      Analytics.instance.capture(UsageEvent.tap);
      await Analytics.instance.flush();
      final p = props(events().single);
      expect(p['utc_offset'], DateTime.now().timeZoneOffset.inMinutes / 60);
      final c = Analytics.country;
      if (c == null) {
        expect(p.containsKey('country'), isFalse);
      } else {
        expect(p['country'], matches(RegExp(r'^[A-Z]{2}$')));
      }
      expect(p[r'$geoip_disable'], true, reason: 'the address PostHog sees is the relay\'s, and is not looked up');
    });

    test('a first message, friend, call and circle are set once on the person, and only the first time', () async {
      final app = AppState();
      Analytics.instance.useForTest(app, version: '1.0.0');
      Analytics.instance.capture(UsageEvent.messageSent, {'chat': 'thread'});
      Analytics.instance.capture(UsageEvent.messageSent, {'chat': 'thread'});
      Analytics.instance.capture(UsageEvent.friendAccepted);
      Analytics.instance.capture(UsageEvent.callJoined, {'video': false});
      Analytics.instance.capture(UsageEvent.circleJoined, {'via': 'link'});
      Analytics.instance.capture(UsageEvent.tap);
      await Analytics.instance.flush();
      final once = [for (final e in events()) (props(e)[r'$set_once'] as Map?)?.keys.single];
      expect(once, ['first_message_at', null, 'first_friend_at', 'first_call_at', 'first_circle_at', null]);
      expect(props(events().first)['chat'], 'thread', reason: 'what the event said is kept beside it');
      // The next launch does not say them again.
      sent.clear();
      Analytics.instance.useForTest(app, version: '1.0.0');
      Analytics.instance.capture(UsageEvent.messageSent, {'chat': 'thread'});
      await Analytics.instance.flush();
      expect(props(events().single).containsKey(r'$set_once'), isFalse);
    });

    test('app_opened says how long the launch took, once a process; app_active beats while in front or in a call', () {
      fakeAsync((clock) {
        final app = AppState();
        var call = false;
        Analytics.inCall = () => call;
        Analytics.launchedAt = DateTime.now().subtract(const Duration(milliseconds: 900));
        Analytics.instance.useForTest(app, version: '1.0.0');
        Analytics.instance.begin();
        clock.elapse(Analytics.activeEvery * 2 + const Duration(seconds: 1));
        Analytics.instance.wentAway();
        clock.elapse(Analytics.activeEvery * 3);
        Analytics.instance.cameBack();
        Analytics.instance.begin();
        clock.flushMicrotasks();
        unawaited(Analytics.instance.flush());
        clock.flushMicrotasks();
        final opened = [for (final e in events()) if (e['event'] == 'app_opened') props(e)];
        expect(opened.first['startup_ms'], greaterThanOrEqualTo(900));
        expect(opened.last.containsKey('startup_ms'), isFalse, reason: 'only the process\'s first opening was a launch');
        expect(names().where((n) => n == 'app_active'), hasLength(2), reason: 'none while away and not in a call');
        // Away, in a call: still online.
        sent.clear();
        Analytics.instance.wentAway();
        call = true;
        clock.elapse(Analytics.activeEvery + const Duration(seconds: 1));
        unawaited(Analytics.instance.flush());
        clock.flushMicrotasks();
        final beat = [for (final e in events()) if (e['event'] == 'app_active') props(e)].single;
        expect(beat['in_call'], true);
        expect(beat['in_front'], false);
        Analytics.launchedAt = null;
        Analytics.inCall = () => false;
        Analytics.instance.useForTest(AppState());
      });
    });
  });

  test('switched off in Settings, nothing is kept or sent, and what waited from before is let go', () async {
    final app = AppState()..setFlag(Analytics.shareKey, false);
    app.keep('analytics_queue', jsonEncode([{'event': 'tap', 'uuid': 'x', 'properties': {'distinct_id': 'a'}}]));
    Analytics.instance.useForTest(app);
    Analytics.instance.begin();
    Analytics.instance.capture(UsageEvent.tap, {'where': 'X'});
    await Analytics.instance.flush();
    expect(sent, isEmpty);
    expect(Analytics.instance.enabled, isFalse);
    expect(app.choice('analytics_queue', ''), '');
  });

  // Matt, 2026-12-07 ("I'd like to have better notifications in the app"): a closed phone that finds something held
  // for it starts the app with no screen to say who wrote (android MainActivity.startScreenless). That is nobody
  // opening the app.
  test('an app started with no screen says nothing until someone opens it, and then that it opened', () async {
    final app = AppState()..keep('analytics_version', '1.0.0');
    Analytics.instance.useForTest(app, version: '1.0.0', opened: false);
    Analytics.instance.capture(UsageEvent.messageSent, {'kind': 'friend'});
    Analytics.instance.wentAway();
    await Analytics.instance.flush();
    expect(sent, isEmpty, reason: 'no opening, no session, nothing of what it did in the background');
    expect(app.choice('analytics_queue', ''), '');
    // A screen at last.
    Analytics.instance.cameBack();
    await Analytics.instance.flush();
    expect(names(), ['app_opened']);
    // From here on it is an app in use, as any.
    Analytics.instance.capture(UsageEvent.messageSent, {'kind': 'friend'});
    Analytics.instance.wentAway();
    Analytics.instance.cameBack();
    await Analytics.instance.flush();
    expect(names().where((n) => n == 'app_opened'), hasLength(1), reason: 'opened once');
    expect(names(), contains('message_sent'));
  });

  group('nothing is lost', () {
    test('what could not be sent before the app closed goes at the next launch, once', () async {
      final app = AppState();
      Analytics.instance.useForTest(app, version: '1.0.0');
      refuse = const FormatException('offline');
      Analytics.instance.capture(UsageEvent.usernameClaimed);
      Analytics.instance.capture(UsageEvent.messageSent);
      await Analytics.instance.flush();
      expect(sent, isEmpty);
      final kept = jsonDecode(app.choice('analytics_queue', '[]')) as List;
      expect([for (final e in kept) (e as Map)['event']], ['username_claimed', 'message_sent'], reason: 'kept as soon as a send fails');

      // The app closed, and opens again with the network back.
      refuse = null;
      Analytics.instance.useForTest(app, version: '1.0.0');
      Analytics.instance.begin();
      await Analytics.instance.flush();
      expect(names().take(2), ['username_claimed', 'message_sent'], reason: 'the oldest first');
      expect(names().where((n) => n == 'username_claimed'), hasLength(1));
      expect(app.choice('analytics_queue', ''), '', reason: 'sent, so kept no longer');
    });

    test('a launch\'s first events are kept at once: an app closed a second later still says it opened', () {
      final app = AppState();
      Analytics.instance.useForTest(app, version: '1.0.0');
      Analytics.instance.begin();
      final kept = jsonDecode(app.choice('analytics_queue', '[]')) as List;
      expect([for (final e in kept) (e as Map)['event']], containsAll(['app_installed', 'app_opened']));
    });

    test('a batch PostHog refuses as it is is dropped, and what comes after it still goes', () async {
      // It was sent again for ever, with everything after it stuck behind it (found 2026-12-02).
      final app = AppState();
      Analytics.instance.useForTest(app);
      int? answer = 400;
      Analytics.instance.sendWith = (url, body) async {
        final said = answer;
        if (said != null) Analytics.judge(said);
        sent.add((jsonDecode(body) as Map).cast<String, Object?>());
      };
      Analytics.instance.capture(UsageEvent.tap, {'where': 'A'});
      await Analytics.instance.flush();
      expect(app.choice('analytics_queue', ''), '', reason: 'refused as it is: not kept to be refused again');

      // PostHog busy, or too many at once: kept, and sent when it answers.
      answer = 503;
      Analytics.instance.capture(UsageEvent.tap, {'where': 'B'});
      await Analytics.instance.flush();
      answer = 429;
      await Analytics.instance.flush();
      expect(sent, isEmpty);
      expect(app.choice('analytics_queue', ''), contains('"where":"B"'));
      answer = null;
      await Analytics.instance.flush();
      expect([for (final e in events()) props(e)['where']], ['B']);
    });

    test('a failed send waits longer each time, ten minutes at most', () {
      expect(Analytics.retryIn(1), const Duration(seconds: 15));
      expect(Analytics.retryIn(2), const Duration(seconds: 30));
      expect(Analytics.retryIn(4), const Duration(minutes: 2));
      expect(Analytics.retryIn(30), const Duration(minutes: 10));
    });

    test('more than a batch\'s worth goes as several batches, in order', () async {
      final app = AppState();
      Analytics.instance.useForTest(app);
      refuse = const FormatException('offline');
      for (var i = 0; i < 90; i++) {
        Analytics.instance.capture(UsageEvent.tap, {'n': i});
      }
      await Analytics.instance.flush();
      refuse = null;
      await Analytics.instance.flush();
      expect(sent.length, 3);
      expect([for (final e in events()) props(e)['n']], [for (var i = 0; i < 90; i++) i]);
    });
  });

  group('who is new', () {
    test('an install says it is new once, and that it was updated when its version changes', () async {
      final app = AppState();
      Analytics.instance.useForTest(app, version: '1.0.0');
      Analytics.instance.begin();
      await Analytics.instance.flush();
      expect(names(), ['app_installed', 'app_opened']);
      final first = props(events().first)[r'$set_once']! as Map;
      expect(first['first_app_version'], '1.0.0');

      sent.clear();
      Analytics.instance.useForTest(app, version: '1.0.0');
      Analytics.instance.begin();
      await Analytics.instance.flush();
      expect(names(), ['app_opened'], reason: 'not new the second time');

      sent.clear();
      Analytics.instance.useForTest(app, version: '1.1.0');
      Analytics.instance.begin();
      await Analytics.instance.flush();
      expect(names(), ['app_updated', 'app_opened']);
      expect(props(events().first)['previous_version'], '1.0.0');
    });

    test('an install from before this was kept is updated, never new', () async {
      final app = AppState()..keep('analytics_install_id', 'a' * 32);
      Analytics.instance.useForTest(app, version: '2.0.0');
      Analytics.instance.begin();
      await Analytics.instance.flush();
      expect(names(), ['app_updated', 'app_opened']);
    });

    test('a username claimed is tied to what the install did before, and the claim is the username\'s', () async {
      final app = AppState();
      Analytics.instance.useForTest(app, version: '1.0.0');
      Analytics.instance.begin();
      final install = app.choice('analytics_install_id', '');
      expect(install, hasLength(32));

      // lib/me/me.dart: the username is kept, then the claim is said.
      app.keep('me_username', 'maya');
      Analytics.instance.usernameChanged();
      Analytics.instance.capture(UsageEvent.usernameClaimed);
      await Analytics.instance.flush();

      expect(names(), ['app_installed', 'app_opened', r'$identify', 'username_claimed']);
      final identify = props(events()[2]);
      expect(identify['distinct_id'], 'maya');
      expect(identify[r'$anon_distinct_id'], install);
      expect((identify[r'$set']! as Map)['username'], 'maya');
      expect(props(events()[3])['distinct_id'], 'maya');
      expect(props(events()[0])['distinct_id'], install);
    });

    test('an install whose tie to its username was never sent sends it at the next launch, and only once', () async {
      // What a build before this left: a username, the id the install went by before it, and no word that they were
      // tied (the `$identify` waited in memory and the app closed).
      final app = AppState()
        ..keep('me_username', 'maya')
        ..keep('analytics_install_id', 'b' * 32)
        ..keep('analytics_version', '1.0.0');
      Analytics.instance.useForTest(app, version: '1.0.0');
      Analytics.instance.begin();
      await Analytics.instance.flush();
      expect(names(), ['app_opened', r'$identify']);
      expect(props(events().last)[r'$anon_distinct_id'], 'b' * 32);
      expect(props(events().first)['distinct_id'], 'maya', reason: 'the username is known from the first event of a launch');

      sent.clear();
      Analytics.instance.useForTest(app, version: '1.0.0');
      Analytics.instance.begin();
      await Analytics.instance.flush();
      expect(names(), ['app_opened']);
    });

    test('another account on the same install is never tied to the one before, and signing out starts a new id', () async {
      final app = AppState()..keep('me_username', 'maya');
      Analytics.instance.useForTest(app, version: '1.0.0');
      Analytics.instance.begin();
      app.keep('me_username', 'noor');
      Analytics.instance.usernameChanged();
      await Analytics.instance.flush();
      final identify = events().lastWhere((e) => e['event'] == r'$identify');
      expect(props(identify)['distinct_id'], 'noor');
      expect(props(identify).containsKey(r'$anon_distinct_id'), isFalse, reason: 'two people are not one');

      app.keep('me_username', '');
      Analytics.instance.usernameChanged();
      await Analytics.instance.flush();
      expect(names().last, 'signed_out');
      expect(props(events().last)['distinct_id'], 'noor');
      Analytics.instance.capture(UsageEvent.tap);
      await Analytics.instance.flush();
      expect(props(events().last)['distinct_id'], hasLength(32));
    });
  });

  test('a session lasts until half an hour passes with nothing, then another starts', () async {
    final app = AppState();
    Analytics.instance.useForTest(app);
    var t = DateTime(2026, 12, 2, 10);
    Analytics.instance.now = () => t;
    Analytics.instance.capture(UsageEvent.tap);
    t = t.add(const Duration(minutes: 29));
    Analytics.instance.capture(UsageEvent.tap);
    t = t.add(const Duration(minutes: 31));
    Analytics.instance.capture(UsageEvent.tap);
    await Analytics.instance.flush();
    final ids = [for (final e in events()) props(e)[r'$session_id']];
    expect(ids[0], ids[1]);
    expect(ids[2], isNot(ids[0]));
  });

  test('a page is said with the one before it and how long that was open', () async {
    final app = AppState();
    Analytics.instance.useForTest(app);
    var t = DateTime(2026, 12, 2, 10);
    Analytics.instance.now = () => t;
    Analytics.instance.layerShows(UsageLayer.list, 'home');
    t = t.add(const Duration(seconds: 42));
    Analytics.instance.layerShows(UsageLayer.pane, 'settings/privacy');
    Analytics.instance.layerShows(UsageLayer.pane, null);
    await Analytics.instance.flush();
    final screens = [for (final e in events()) if (e['event'] == r'$screen') props(e)];
    expect([for (final p in screens) p[r'$screen_name']], ['home', 'settings/privacy', 'home'], reason: 'the pane empty again is the list under it');
    expect(screens[1]['previous_screen'], 'home');
    expect(screens[1]['previous_screen_s'], 42);
    expect(screens[1]['screen_group'], 'settings');
  });

  test('an error is said by its kind and the line of the app\'s code, never its words, and once', () async {
    final app = AppState();
    Analytics.instance.useForTest(app);
    final stack = StackTrace.fromString('#0      _Row.build (package:ghost_messaging/ui/thread.dart:120:9)\n#1      StatelessElement.build (package:flutter/src/widgets/framework.dart:5781:49)');
    Analytics.instance.failed(StateError('Maya Example has no number'), stack);
    Analytics.instance.failed(StateError('again'), stack);
    await Analytics.instance.flush();
    final p = props(events().single);
    expect(p['error'], 'StateError');
    expect(p['at'], 'lib/ui/thread.dart:120');
    expect(jsonEncode(sent), isNot(contains('Maya')));
  });

  testWidgets('a press is named by the app\'s widget around it and by its own name where that is the app\'s own word', (tester) async {
    final app = AppState();
    Analytics.instance.useForTest(app);
    Analytics.instance.ownWordsForTest = {'Send', 'Share usage'};
    final sheet = (await tester.runAsync(() => loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css'])))!;
    installSettingsStyles(sheet);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(AppScope(
      state: app,
      child: WidgetsApp(
        navigatorKey: nav,
        color: const Color(0xFF000000),
        navigatorObservers: [AnalyticsWatch()],
        pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
        builder: (context, child) => GlacierTheme(sheet: sheet, attrs: ghostAttrs(app, 'mobile'), child: InkOverrides(child: child!)),
        home: const _Home(),
      ),
    ));
    await tester.pump();
    final was = GlacierPressable.onAnyPress;
    GlacierPressable.onAnyPress = (context, {required long}) {
      final label = Analytics.instance.labelOf(context);
      Analytics.instance.capture(long ? UsageEvent.longPress : UsageEvent.tap, {'where': Analytics.controlOf(context), 'label': ?label});
    };
    addTearDown(() => GlacierPressable.onAnyPress = was);

    nav.currentState!.push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => const _SecretPage(name: 'Alice Example')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Say hi to Alice Example'));
    await tester.tap(find.text('send'));
    await tester.tap(find.text('row'));
    await tester.pump();
    await Analytics.instance.flush();

    final got = events();
    final screen = got.lastWhere((e) => e['event'] == r'$screen');
    expect(props(screen)[r'$screen_name'], 'secret/page', reason: 'a page names itself');
    final taps = [for (final e in got) if (e['event'] == 'tap') props(e)];
    expect(taps[0]['where'], '_HelloBar');
    expect(taps[0][r'$screen_name'], 'secret/page');
    expect(taps[0].containsKey('label'), isFalse, reason: 'named for a person: never said');
    expect(taps[1]['label'], 'Send', reason: 'its own name, one of the app\'s own words');
    expect(taps[2]['label'], 'Share usage', reason: 'the row it was drawn in says what it is');
    expect(jsonEncode(sent), isNot(contains('Alice')), reason: 'what a page shows is never sent');
  });

  testWidgets('a control drawn in another language is named in English', (tester) async {
    final app = AppState();
    Analytics.instance.useForTest(app);
    Analytics.instance.ownWordsForTest = {'Send'};
    Words.instance.setForTest('de', const {'Send': 'Senden'});
    expect(Analytics.instance.ownWord('Senden'), 'Send');
    expect(Analytics.instance.ownWord('Maya'), isNull);
    expect(Analytics.instance.ownWord(null), isNull);
  });

  testWidgets('a menu or a sheet over a page is its own event, and the page under it is still the page once it closes', (tester) async {
    // Every press after a menu closed was counted on the frame, not on the conversation under it (found 2026-12-02).
    final app = AppState();
    Analytics.instance.useForTest(app);
    final root = GlobalKey<NavigatorState>(), pane = GlobalKey<NavigatorState>();
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Navigator(
        key: root,
        observers: [AnalyticsWatch()],
        onGenerateRoute: (_) => PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => Navigator(key: pane, observers: [AnalyticsWatch(layer: UsageLayer.pane)], onGenerateRoute: (_) => PageRouteBuilder<void>(opaque: false, pageBuilder: (_, _, _) => const _Home())),
        ),
      ),
    ));
    await tester.pump();
    pane.currentState!.push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => const _ThreadPage()));
    await tester.pumpAndSettle();
    expect(Analytics.instance.screen, 'conversation/friend');

    root.currentState!.push(PageRouteBuilder<void>(opaque: false, pageBuilder: (_, _, _) => const _Menu()));
    await tester.pumpAndSettle();
    expect(Analytics.instance.screen, 'conversation/friend', reason: 'a menu is not a page');
    Analytics.instance.capture(UsageEvent.tap);

    root.currentState!.pop();
    await tester.pumpAndSettle();
    expect(Analytics.instance.screen, 'conversation/friend');
    Analytics.instance.capture(UsageEvent.tap);
    await Analytics.instance.flush();

    final got = events();
    final opened = got.singleWhere((e) => e['event'] == 'sheet_opened');
    expect(props(opened)['sheet'], 'menu/message');
    expect(props(opened)[r'$screen_name'], 'conversation/friend');
    final taps = [for (final e in got) if (e['event'] == 'tap') props(e)];
    expect(taps[0]['sheet'], 'menu/message', reason: 'a press in a sheet says which');
    expect(taps[1].containsKey('sheet'), isFalse);
    expect(taps[1][r'$screen_name'], 'conversation/friend');
    expect([for (final e in got) if (e['event'] == r'$screen') props(e)[r'$screen_name']], ['conversation/friend'], reason: 'no page was opened but the conversation');
  });

  testWidgets('a page opened in a frame\'s own pane is named, and the list once the pane is empty again', (tester) async {
    // The phone's and the computer's frame (lib/ui/shell.dart) opens pages on Navigators of its own: every page on a
    // phone came to PostHog as `_Home` until these were watched (2026-11-30). The list is its Navigator's floor and
    // names itself, tab by tab (lib/ui/conversations.dart).
    final app = AppState();
    Analytics.instance.useForTest(app);
    final side = GlobalKey<NavigatorState>(), pane = GlobalKey<NavigatorState>();
    final list = GlobalKey<_ListPageState>();
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Row(children: [
        Expanded(child: Navigator(key: side, observers: [AnalyticsWatch(layer: UsageLayer.list)], onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, _, _) => _ListPage(key: list)))),
        Expanded(child: Navigator(key: pane, observers: [AnalyticsWatch(layer: UsageLayer.pane)], onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, _, _) => const _Home()))),
      ]),
    ));
    await tester.pump();
    String named() => Analytics.instance.screen;
    expect(named(), 'home', reason: 'the empty pane is the list under it');

    list.currentState!.show('home/circles');
    await tester.pump();
    expect(named(), 'home/circles', reason: 'a tab of the list is a page of its own');

    pane.currentState!.push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => const _ThreadPage()));
    await tester.pumpAndSettle();
    expect(named(), 'conversation/friend');

    // Beside an open conversation (a computer's window) the list changes its tab: the page is still the conversation.
    list.currentState!.show('home/telegram');
    await tester.pump();
    expect(named(), 'conversation/friend');

    pane.currentState!.pop();
    await tester.pumpAndSettle();
    expect(named(), 'home/telegram');
    await Analytics.instance.flush();
    expect([for (final e in events()) if (e['event'] == r'$screen') props(e)[r'$screen_name']], ['home', 'home/circles', 'conversation/friend', 'home/telegram']);
    expect([for (final e in events()) if (e['event'] == UsageEvent.listShown) props(e)['list']], ['home/telegram'], reason: 'which tab was opened beside a page is said on its own');
  });

  testWidgets('what is drawn in place of the app (the welcome, a walkthrough\'s steps) is a page, and the app once it is gone', (tester) async {
    // These swap where the app stands with no route coming or going, and were not seen at all: a new install's
    // first minutes were one `_Home` (2026-12-02).
    final app = AppState();
    Analytics.instance.useForTest(app);
    final nav = GlobalKey<NavigatorState>();
    final home = GlobalKey<_GateState>();
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Navigator(key: nav, observers: [AnalyticsWatch()], onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, _, _) => _Gate(key: home))),
    ));
    await tester.pump();
    String named() => Analytics.instance.screen;
    expect(named(), 'onboarding/texts');

    home.currentState!.show('welcome');
    await tester.pump();
    expect(named(), 'welcome');

    // A page opened over it, whose steps are pages of their own (the account's words, then checking them).
    final steps = GlobalKey<_ListPageState>();
    nav.currentState!.push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => _ListPage(key: steps, first: 'account/create/words')));
    await tester.pumpAndSettle();
    expect(named(), 'account/create/words');
    steps.currentState!.show('account/create/confirm');
    await tester.pump();
    expect(named(), 'account/create/confirm');

    // The welcome done under it meanwhile: back at the app itself, whose list names itself.
    home.currentState!.show(null);
    await tester.pump();
    expect(named(), 'account/create/confirm', reason: 'the page in front is still the one opened over the app');
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(named(), 'home');
    await Analytics.instance.flush();
    expect([for (final e in events()) if (e['event'] == r'$screen') props(e)[r'$screen_name']], ['onboarding/texts', 'welcome', 'account/create/words', 'account/create/confirm', 'home']);
  });
}

class _ThreadPage extends StatelessWidget implements UsagePage {
  const _ThreadPage();
  @override
  String get usagePage => 'conversation/friend';
  @override
  Widget build(BuildContext context) => const SizedBox();
}

class _Menu extends StatelessWidget implements UsagePage {
  const _Menu();
  @override
  String get usagePage => 'menu/message';
  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// A page that names itself in place, and can be told to show another ([UsageScreen]): the list and its tabs.
class _ListPage extends StatefulWidget {
  const _ListPage({super.key, this.first = 'home'});
  final String first;
  @override
  State<_ListPage> createState() => _ListPageState();
}

class _ListPageState extends State<_ListPage> {
  late String _name = widget.first;
  void show(String name) => setState(() => _name = name);
  @override
  Widget build(BuildContext context) => UsageScreen(_name, child: const SizedBox());
}

/// What stands where the app does: the walkthrough, then the welcome, then the app, whose list is in a Navigator of
/// its own (lib/main.dart).
class _Gate extends StatefulWidget {
  const _Gate({super.key});
  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  String? _name = 'onboarding/texts';
  void show(String? name) => setState(() => _name = name);
  @override
  Widget build(BuildContext context) {
    final name = _name;
    if (name != null) return UsageScreen(name, child: const SizedBox());
    return Navigator(observers: [AnalyticsWatch(layer: UsageLayer.list)], onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, _, _) => const _ListPage()));
  }
}

class _Home extends StatelessWidget {
  const _Home();
  @override
  Widget build(BuildContext context) => const SizedBox();
}

class _SecretPage extends StatelessWidget implements UsagePage {
  const _SecretPage({required this.name});
  final String name;
  @override
  String get usagePage => 'secret/page';
  @override
  Widget build(BuildContext context) => Center(
        child: Column(children: [
          _HelloBar(name: name),
          GlacierPressable(onPressed: () {}, semanticLabel: 'Send', builder: (context, _) => const Text('send')),
          _NamedRow(label: 'Share usage', child: GlacierPressable(onPressed: () {}, builder: (context, _) => const Text('row'))),
          _NamedRow(label: name, child: GlacierPressable(onPressed: () {}, builder: (context, _) => const Text('person'))),
        ]),
      );
}

class _NamedRow extends StatelessWidget implements UsageLabeled {
  const _NamedRow({required this.label, required this.child});
  final String label;
  final Widget child;
  @override
  String? get usageLabel => label;
  @override
  Widget build(BuildContext context) => child;
}

class _HelloBar extends StatelessWidget {
  const _HelloBar({required this.name});
  final String name;
  @override
  Widget build(BuildContext context) => GlacierPressable(
        onPressed: () {},
        semanticLabel: 'Say hi to $name',
        builder: (context, _) => Text('Say hi to $name'),
      );
}
