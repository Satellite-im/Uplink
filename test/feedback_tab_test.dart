import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/analytics/analytics.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/ui/composer_box.dart';
import 'package:ghost_messaging/ui/feedback_tab.dart';

import 'support/space_call_harness.dart';

/// Share feedback over the compose box (lib/ui/feedback_tab.dart; Matt, 2026-12-03: "add a dismissable share feedback
/// banner that shows up after using the app for a few messages above the chatbar / compose bar"): nothing until a few
/// messages have been sent, then Help us improve Uplink, Share feedback and a cross, and once put away never again.
void main() {
  Future<SpaceHarness> load(WidgetTester tester) async {
    final h = await SpaceHarness.load(tester);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
      return switch (call.method) {
        'update' => <String, Object?>{'phase': 'idle', 'current': '0.13.7'},
        'prefs' => <String, String>{},
        _ => null,
      };
    });
    return h;
  }

  setUp(() => FeedbackNudge.instance.debugReset());

  Widget page() => Column(children: [
        const Spacer(),
        ComposerBox(carriesUpdate: true, field: const Text('Message'), typing: false),
        const SizedBox(height: 16),
      ]);

  final tab = find.byKey(const ValueKey('feedback-tab'));

  Future<void> send(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      Analytics.instance.capture(UsageEvent.messageSent, {'chat': 'thread'});
    }
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('shown after the fifth message sent, over the box, and put away for good by its cross', (tester) async {
    final h = await load(tester);
    addTearDown(tester.view.reset);
    await h.shoot(tester, page(), 'feedback-tab-none', size: SpaceHarness.phone);
    expect(tab, findsNothing);
    await send(tester, FeedbackNudge.after - 1);
    expect(tab, findsNothing, reason: 'four messages: not yet');
    await send(tester, 1);
    expect(tab, findsOneWidget);
    expect(find.text('Help us improve Uplink'), findsOneWidget);
    expect(find.text('Share feedback'), findsOneWidget);
    final strip = tester.getRect(tab), field = tester.getRect(find.text('Message'));
    expect(strip.top, lessThan(field.top - 30), reason: 'its strip stands above the box');
    expect(strip.bottom, greaterThan(field.top - 20), reason: 'and runs on under the box\'s top edge');
    // Each picture is a fresh app with nothing kept: five more messages, and the picture again.
    for (final (name, size, dark) in [('feedback-tab', SpaceHarness.phone, false), ('feedback-tab', SpaceHarness.phone, true), ('feedback-tab-computer', SpaceHarness.computer, false)]) {
      await h.shoot(tester, page(), name, size: size, dark: dark);
      await send(tester, FeedbackNudge.after);
      expect(tab, findsOneWidget, reason: name);
      if (autoUpdateGoldenFiles) await h.again(tester, name, dark: dark);
    }

    await tester.tap(find.byKey(const ValueKey('feedback-tab-close')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(tab, findsNothing);
    expect(AppState.of(tester.element(find.byType(ComposerBox))).choice('feedback_nudge_done', ''), 'on');
    await send(tester, 20);
    expect(tab, findsNothing, reason: 'put away, it stays away');
  });

  testWidgets('counted whether or not usage is shared', (tester) async {
    final h = await load(tester);
    addTearDown(tester.view.reset);
    expect(Analytics.instance.enabled, isFalse, reason: 'no usage sharing in tests');
    await h.shoot(tester, page(), 'feedback-tab-none', size: SpaceHarness.phone);
    await send(tester, FeedbackNudge.after);
    expect(tab, findsOneWidget);
  });
}
