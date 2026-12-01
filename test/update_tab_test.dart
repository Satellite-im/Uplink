import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/sms.dart' show UpdateState;
import 'package:ghost_messaging/ui/composer_box.dart';
import 'package:ghost_messaging/ui/update_banner.dart';

import 'support/space_call_harness.dart';

/// On a computer, a newer Uplink is told on a tab over the box a message is written in (lib/ui/update_banner.dart,
/// UpdateTab; Matt, 2026-12-01: "show new updates like the screenshot ... above the compose bar on desktop"): what
/// version and where it stands, Relaunch now once it is in place, a cross that puts it away for that version; and the
/// card at the top of the list stands aside while a tab says it.
void main() {
  final calls = <String>[];
  var update = <String, Object?>{'phase': 'idle', 'current': '0.12.84'};

  setUp(() {
    calls.clear();
    update = {'phase': 'idle', 'current': '0.12.84'};
  });

  // After the harness, which answers the same channel its own way.
  Future<SpaceHarness> load(WidgetTester tester) async {
    final h = await SpaceHarness.load(tester);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'update' => update,
        'prefs' => <String, String>{},
        _ => null,
      };
    });
    return h;
  }

  Widget page({bool card = false}) => Column(children: [
        if (card) const UpdateCard(),
        const Spacer(),
        ComposerBox(carriesUpdate: true, field: const Text('Message'), typing: false),
        const SizedBox(height: 16),
      ]);

  Finder words(String w) => find.descendant(of: find.byKey(const ValueKey('update-tab')), matching: find.text(w));

  testWidgets('nothing over the box while there is no newer version', (tester) async {
    final h = await load(tester);
    addTearDown(tester.view.reset);
    await h.shoot(tester, page(), 'update-tab-none', size: SpaceHarness.computer);
    expect(find.byKey(const ValueKey('update-tab')), findsNothing);
    expect(find.text('Message'), findsOneWidget);
  });

  testWidgets('ready: the version, Relaunch now installs it, and the cross puts it away for that version', (tester) async {
    update = {'phase': 'ready', 'current': '0.12.84', 'available': '0.12.85'};
    final h = await load(tester);
    addTearDown(tester.view.reset);
    for (final dark in [false, true]) {
      await h.shoot(tester, page(), 'update-tab-ready', size: SpaceHarness.computer, dark: dark);
      expect(words(updateWords(UpdateState.from(update))!), findsOneWidget);
      expect(find.text(updateWords(UpdateState.from(update))!), findsOneWidget, reason: 'said in the tab alone');
      expect(words('Relaunch now'), findsOneWidget);
      // The box lies over the tab's foot: the tab starts above it and ends inside it.
      final tab = tester.getRect(find.byKey(const ValueKey('update-tab')));
      final field = tester.getRect(find.text('Message'));
      expect(tab.top, lessThan(field.top - 30), reason: 'its strip stands above the box');
      expect(tab.bottom, greaterThan(field.top - 20), reason: 'and runs on under the box\'s top edge');
    }
    await tester.tap(find.byKey(const ValueKey('update-tab-act')));
    await tester.pump();
    expect(calls, contains('updateInstall'));

    await tester.tap(find.byKey(const ValueKey('update-tab-close')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('update-tab')), findsNothing);
    expect(AppState.of(tester.element(find.byType(ComposerBox))).choice('update_dismissed', ''), '0.12.85');
  });

  // Matt, 2026-12-01: "download the update automatically so the banner just says relaunch now".
  testWidgets('fetched by itself: nothing over the box, nor on the card, while it comes down; then "is ready" and Relaunch now', (tester) async {
    for (final phase in ['available', 'downloading']) {
      update = {'phase': phase, 'current': '0.12.84', 'available': '0.12.88', 'progress': 0.4, 'auto': true, 'canInstall': true};
      expect(updateWords(UpdateState.from(update)), isNull, reason: phase);
      final h = await load(tester);
      addTearDown(tester.view.reset);
      await h.shoot(tester, page(card: true), 'update-tab-fetching', size: SpaceHarness.computer);
      expect(find.byKey(const ValueKey('update-tab')), findsNothing, reason: phase);
      expect(find.textContaining('0.12.88'), findsNothing, reason: phase);
    }
    expect(updateWords(const UpdateState(phase: 'ready', available: '0.12.88')), 'Uplink 0.12.88 is ready');
    expect(updateWords(const UpdateState(phase: 'available', available: '0.12.88', auto: false)), 'Uplink 0.12.88 is out', reason: 'automatic updates off: said, with Update now');
    expect(updateWords(const UpdateState(phase: 'available', available: '0.12.88', canInstall: false)), 'Uplink 0.12.88 is out', reason: 'a copy that can\'t put it in place itself');
  });

  testWidgets('out but not yet down: Update now asks for it', (tester) async {
    update = {'phase': 'available', 'current': '0.12.84', 'available': '0.12.86', 'auto': false};
    final h = await load(tester);
    addTearDown(tester.view.reset);
    await h.shoot(tester, page(), 'update-tab-available', size: SpaceHarness.computer);
    expect(words(updateWords(UpdateState.from(update))!), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('update-tab-act')));
    await tester.pump();
    expect(calls, contains('updateCheck'));
  });

  testWidgets('the list\'s card stands aside while the box carries the tab: said once, not twice', (tester) async {
    update = {'phase': 'ready', 'current': '0.12.84', 'available': '0.12.87'};
    final h = await load(tester);
    addTearDown(tester.view.reset);
    await h.shoot(tester, page(card: true), 'update-tab-and-card', size: SpaceHarness.computer);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('0.12.87'), findsOneWidget);
    expect(words(updateWords(UpdateState.from(update))!), findsOneWidget);
  });
}
