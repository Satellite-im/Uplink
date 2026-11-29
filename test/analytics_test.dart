import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/analytics/analytics.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides;
import 'package:glacier/glacier.dart';

/// Usage events to PostHog (lib/analytics; Matt, 2026-11-29: "implement posthog analytics for all actions in the app
/// and track usernames to actions"): what a batch carries, the switch that stops it, and how a press and a page are
/// named, by widget and never by what they show.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sent = <Map<String, Object?>>[];
  setUp(() {
    sent.clear();
    Analytics.instance.sendWith = (url, body) async {
      expect(url.toString(), endsWith('/batch/'));
      sent.add((jsonDecode(body) as Map).cast<String, Object?>());
    };
  });
  tearDown(() => Analytics.instance.sendWith = null);

  List<Map<String, Object?>> events() => [for (final b in sent) for (final e in b['batch']! as List) (e as Map).cast<String, Object?>()];

  test('an event goes under this install\'s own id, with the screen, platform and version and nothing else', () async {
    final app = AppState();
    Analytics.instance.useForTest(app, version: '1.2.3');
    Analytics.instance.screen = 'Thread';
    Analytics.instance.capture(UsageEvent.messageSent, {'kind': 'friend'});
    await Analytics.instance.flush();
    final e = events().single;
    expect(e['event'], 'message_sent');
    final p = (e['properties']! as Map).cast<String, Object?>();
    expect(p['distinct_id'], hasLength(32));
    expect(p['distinct_id'], app.choice('analytics_install_id', ''), reason: 'the same id every time, kept');
    expect(p[r'$screen_name'], 'Thread');
    expect(p['app_version'], '1.2.3');
    expect(p['kind'], 'friend');
    expect(p[r'$geoip_disable'], true);
    expect(p.containsKey(r'$set'), isFalse, reason: 'no username claimed, none sent');
  });

  test('switched off in Settings, nothing is kept or sent', () async {
    final app = AppState()..setFlag(Analytics.shareKey, false);
    Analytics.instance.useForTest(app);
    Analytics.instance.capture(UsageEvent.tap, {'where': 'X'});
    await Analytics.instance.flush();
    expect(sent, isEmpty);
    expect(Analytics.instance.enabled, isFalse);
  });

  testWidgets('a press is named by the app\'s widget around it, and a page by the app\'s widget inside its route', (tester) async {
    final app = AppState();
    Analytics.instance.useForTest(app);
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
    GlacierPressable.onAnyPress = (context, {required long}) => Analytics.instance.capture(long ? UsageEvent.longPress : UsageEvent.tap, {'where': Analytics.controlOf(context)});
    addTearDown(() => GlacierPressable.onAnyPress = was);

    nav.currentState!.push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => const _SecretPage(name: 'Alice Example')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Say hi to Alice Example'));
    await tester.pump();
    await Analytics.instance.flush();

    final got = events();
    final screen = got.lastWhere((e) => e['event'] == r'$screen');
    expect((screen['properties']! as Map)[r'$screen_name'], '_SecretPage');
    final tap = got.firstWhere((e) => e['event'] == 'tap');
    final p = tap['properties']! as Map;
    expect(p['where'], '_HelloBar');
    expect(p[r'$screen_name'], '_SecretPage');
    expect(jsonEncode(sent), isNot(contains('Alice')), reason: 'what a page shows is never sent');
  });
}

class _Home extends StatelessWidget {
  const _Home();
  @override
  Widget build(BuildContext context) => const SizedBox();
}

class _SecretPage extends StatelessWidget {
  const _SecretPage({required this.name});
  final String name;
  @override
  Widget build(BuildContext context) => Center(child: _HelloBar(name: name));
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
