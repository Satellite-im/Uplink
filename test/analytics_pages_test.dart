import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/analytics/analytics.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/voice/channels.dart';

import 'support/list_harness.dart';

/// Which page is open, as the app itself says it to PostHog (lib/analytics): the app's own frame drawn whole, so
/// that what the frame wraps a page in, or where it opens one, cannot make every page one name again (Matt,
/// 2026-12-02: "it's hard to tell which page people are going to": every page opened in the frame's pane had been
/// `_PanePage` since 0.12.51).
Future<void> _fonts() async {
  final loader = FontLoader('Inter Variable')..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);

  final sent = <Map<String, Object?>>[];
  setUp(() {
    ListPhone(const []).install();
    sent.clear();
    Analytics.instance.sendWith = (url, body) async => sent.add((jsonDecode(body) as Map).cast<String, Object?>());
  });
  tearDown(() async {
    await Circles.instance.clear();
    Voice.instance.own = [];
    Analytics.instance.useForTest(AppState());
    Analytics.instance.sendWith = null;
  });

  List<String> pages() => [
        for (final b in sent)
          for (final e in b['batch']! as List)
            if ((e as Map)['event'] == r'$screen') ((e['properties'] as Map)[r'$screen_name'] as String),
      ];

  testWidgets('the frame\'s list is home, its Circles tab a page of its own, and a page opened from it is named for itself', (tester) async {
    final app = AppState()..set(NavStyle.pref, NavStyle.dock.name);
    Analytics.instance.useForTest(app);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const AppShell(), app);
    await settle(tester);
    expect(Analytics.instance.screen, 'home');

    await tester.tap(find.byWidgetPredicate((w) => w is AppIcon && w.icon == Lucide.circleDot).first);
    await settle(tester);
    expect(Analytics.instance.screen, 'home/circles');

    // A page opened by the frame, which wraps it in a box of its own (`_PanePage`): named for what it is.
    final shell = tester.state<AppShellState>(find.byType(AppShell));
    shell.show(const _Named());
    await settle(tester);
    expect(Analytics.instance.screen, 'settings/privacy');

    await Analytics.instance.flush();
    expect(pages(), ['home', 'home/circles', 'settings/privacy']);
    expect(pages(), isNot(contains('_PanePage')));
    expect(tester.takeException(), isNull);
  });
}

class _Named extends StatelessWidget implements UsagePage {
  const _Named();
  @override
  String get usagePage => 'settings/privacy';
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
