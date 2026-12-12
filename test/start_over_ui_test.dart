import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/ui/common.dart' show push;
import 'package:ghost_messaging/ui/computers.dart' show PairButton;
import 'package:ghost_messaging/ui/start_over_screens.dart';
import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';

import '../tool/l10n.dart' as l10n;
import 'account_flow_test.dart' show Device, FakeTexts;
import 'support/list_harness.dart';

/// Starting over's pages (lib/ui/start_over_screens.dart; docs/COMPROMISE_RECOVERY.md, section 10).
void main() {
  late Device phone;
  late Recovery r;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
    final handles = Handles(texts: FakeTexts())..load();
    phone = Device(Accounts(handles: handles), handles);
  });
  tearDown(() {
    r.dispose();
    Recovery.instance = null;
    Recovery.on = true;
    Words.instance.setForTest('en', const {});
  });

  /// A start over kept on [phone] as [state] says, read in.
  Future<void> kept(WidgetTester tester, Map<String, Object?> state) => tester.runAsync(() async {
        phone.secrets[Recovery.secretName] = jsonEncode({'v': 1, 'at': DateTime.now().millisecondsSinceEpoch, 'friends': [], 'circles': [], 'drive': {}, ...state});
        Recovery.instance = r = Recovery(phone.account);
        await r.start();
      });

  testWidgets('offered in Settings › Security only while the switch is on', (tester) async {
    expect(Recovery.on, isTrue, reason: 'on for everyone (stage 4)');
    Recovery.on = false;
    Recovery.instance = r = Recovery(phone.account);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, Builder(builder: startOverSection), AppState());
    await settle(tester);
    expect(find.text('I think a device of mine was copied'), findsNothing);
    Recovery.on = true;
    await pumpScreen(tester, sheet, Builder(builder: startOverSection), AppState());
    await settle(tester);
    expect(find.text('I think a device of mine was copied'), findsOneWidget);
    expect(find.text('Start over with new keys'), findsOneWidget);
  });

  testWidgets('what it does, said first; not where this device isn\'t signed in', (tester) async {
    Recovery.instance = r = Recovery(phone.account);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const StartOverScreen(), AppState());
    await settle(tester);
    expect(find.textContaining('new keys shut them out of your account'), findsOneWidget);
    expect(find.text('Your computer will need to be paired again.'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('start-over-go')), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('start-over-go')));
    await settle(tester);
    expect(find.text('Sign in to your account first.'), findsOneWidget);
  });

  testWidgets('the new words shown, three of them checked, and a new password required, typed the same twice', (tester) async {
    Recovery.instance = r = Recovery(phone.account);
    final draft = phone.account.draft();
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, StartOverScreen(step: StartOverStep.words, draft: draft), AppState());
    await settle(tester);
    expect(find.text(draft.words.first), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('start-over-written')), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('start-over-written')));
    await settle(tester);
    expect(find.text('Check your words'), findsWidgets);
    await tester.scrollUntilVisible(find.text('Next'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Next'));
    await settle(tester);
    expect(find.text('Those aren\'t the words in those places. Look at what you wrote down.'), findsOneWidget);
    await pumpScreen(tester, sheet, StartOverScreen(key: UniqueKey(), step: StartOverStep.password, draft: draft), AppState());
    await settle(tester);
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'a new long password');
    await tester.enterText(fields.at(1), 'something else entirely');
    await tester.scrollUntilVisible(find.byKey(const ValueKey('start-over-make')), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('start-over-make')));
    await settle(tester);
    expect(find.text('The two passwords are not the same.'), findsOneWidget);
  });

  testWidgets('begun, and the relay out of reach on the way: where it stands is shown, not that nothing has changed', (tester) async {
    late AccountDraft draft;
    await tester.runAsync(() async {
      await phone.claim('maya');
      await phone.account.create(phone.account.draft(), 'correct horse battery');
      draft = phone.account.draft();
    });
    Recovery.instance = r = Recovery(phone.account);
    // The new account put on the relay, and the answer to the device's listing lost.
    phone.answersLost.add('acct-devices');
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, Builder(builder: (context) => PairButton(label: 'Open', icon: Lucide.keyRound, onPressed: () => push<void>(context, (_) => StartOverScreen(step: StartOverStep.password, draft: draft)))), AppState());
    await settle(tester);
    await tester.tap(find.text('Open'));
    await settle(tester);
    await tester.enterText(find.byType(EditableText).at(0), 'a new long password');
    await tester.enterText(find.byType(EditableText).at(1), 'a new long password');
    await tester.scrollUntilVisible(find.byKey(const ValueKey('start-over-make')), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('start-over-make')));
    for (var i = 0; i < 400 && find.byType(StartOverProgressScreen).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await settle(tester);
    expect(find.byType(StartOverProgressScreen), findsOneWidget);
    expect(find.textContaining('it goes on'), findsOneWidget);
    expect(find.textContaining('Nothing has changed'), findsNothing);
    expect(r.underway, isTrue);
    r.dispose();
    Recovery.instance = r = Recovery(phone.account);
  });

  testWidgets('while it goes on: each step ticked off as it is done', (tester) async {
    await kept(tester, {'step': 'switched', 'relay': 'ok', 'friends': ['a', 'b'], 'friendsOf': 3, 'circles': ['c'], 'circlesOf': 1, 'drive': {'copied': 4, 'of': 10}});
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const StartOverProgressScreen(), AppState());
    await settle(tester);
    expect(find.text('Starting over with new keys'), findsWidgets);
    expect(find.text('Friends told: 2 of 3'), findsOneWidget);
    expect(find.text('Circles: 1 of 1'), findsOneWidget);
    expect(find.text('Files copied: 4 of 10'), findsOneWidget);
    expect(find.textContaining('You can leave this page'), findsOneWidget);
  });

  testWidgets('done, and contested: friends are asked to check in person', (tester) async {
    await kept(tester, {'step': 'done', 'relay': 'beaten', 'friendsOf': 0, 'circlesOf': 0, 'computers': true, 'drive': {'done': true}});
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const StartOverProgressScreen(), AppState());
    await settle(tester);
    expect(find.text('You\'ve started over'), findsWidgets);
    expect(find.textContaining('Ask your friends to check in person which keys are yours.'), findsOneWidget);
  });

  for (final lang in ['ar', 'fa', 'he', 'ur']) {
    testWidgets('$lang: drawn right to left, translated, nothing cut off', (tester) async {
      await kept(tester, {'step': 'switched', 'relay': 'ok', 'friends': ['a'], 'friendsOf': 2, 'circlesOf': 0, 'drive': {}});
      final en = l10n.readArb(File('assets/l10n/app_en.arb')), there = l10n.readArb(File('assets/l10n/app_$lang.arb'));
      Words.instance.setForTest(lang, {for (final e in there.entries) if (en[e.key] != null) en[e.key]!: e.value});
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const Directionality(textDirection: TextDirection.rtl, child: StartOverProgressScreen()), AppState());
      await settle(tester);
      final words = 'Friends told: {n} of {total}'.tf({'n': 1, 'total': 2});
      expect(words, isNot(contains('Friends told')));
      final line = find.text(words);
      expect(line, findsOneWidget);
      final row = find.ancestor(of: line, matching: find.byType(Row)).first;
      final icon = find.descendant(of: row, matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == 'AppIcon'));
      expect(tester.getCenter(icon.first).dx, greaterThan(tester.getRect(line).right - 1), reason: 'the tick on the reading side');
      expect(tester.takeException(), isNull);
    });
  }
}
