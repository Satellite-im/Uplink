import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/dev/test_status.dart';
import 'package:ghost_messaging/kit/semantic_colors.dart';
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/ui/settings.dart';
import 'package:ghost_messaging/ui/settings_panes.dart';
import 'package:ghost_messaging/ui/test_status_pane.dart';
import 'package:glacier/glacier.dart' show GlacierContext, Tokens;

import 'support/drawn_ink.dart';
import 'support/space_call_harness.dart';

/// Settings › E2E & Unit Tests (lib/ui/test_status_pane.dart; Matt, 2026-12-11: "as you're writing them I want to
/// maintain a section in the app when developer is enabled that says "E2E & Unit Tests" and it shows the status of
/// every test in segmented progress bars"), drawn from made-up results: only in developer mode; each suite's counts;
/// each area a bar with a mark for each test in its outcome's colour, read off the screen dot by dot; an area opened to
/// its files and a file to its tests, the failing ones first; the bars drawn from the right where the app is; and CI's
/// newest results beside this build's, each suite saying which it is (Matt, 2026-12-11: "wire this to a CI so it keeps
/// itself current and deploy when done"). Pictures, with --update-goldens: test/shots/5-settings-tests*.png.

/// Two suites: the live one with a failure at the start of the network's file and a skip among the circles', the unit
/// tests run with changes not committed, a failing settings test, and a file of 400 with one failure, too many to set
/// each mark apart on a phone.
TestStatus _status() => TestStatus.parse(jsonEncode({
      'v': 1,
      'e2e': {
        'at': '2026-12-11T18:04:05Z',
        'commit': 'aa870b07',
        'version': '0.13.61',
        'ms': 810000,
        'files': [
          {
            'path': 'test/live/network_live_test.dart',
            'area': 'net',
            'tests': [
              ['Direct: every relay names link helpers', 'f', 1200, 'Expected: 20 relays Actual: 1'],
              ['every relay signs in a new identity', 'p', 900],
              ['TURN answers on every relay', 'p', 300],
            ],
          },
          {
            'path': 'test/live/circles_live_test.dart',
            'area': 'circles',
            'tests': [
              ['made, and joined by link', 'p', 4000],
              ['a link opened while nobody is online', 's', 0],
              ['history for latecomers', 'p', 2000],
            ],
          },
        ],
      },
      'unit': {
        'at': '2026-12-11T19:30:00Z',
        'commit': 'aa870b07',
        'dirty': true,
        'version': '0.13.61',
        'ms': 2400000,
        'files': [
          {
            'path': 'test/accent_test.dart',
            'area': 'ui',
            'tests': [
              ['a colour is the accent on both themes', 'p', 99],
              ['a colour that would not be seen leaves the ink', 'p', 4],
            ],
          },
          {
            'path': 'test/settings_test.dart',
            'area': 'ui',
            'tests': [
              ['every section has an id of its own', 'p', 5],
              ['a source\'s sections stand before the app\'s own', 'f', 7, 'Expected: \'before\' Actual: \'plugins\''],
              ['Settings is drawn again when a source changes', 'p', 4],
              ['a section for a device not here', 's', 0],
            ],
          },
          {
            'path': 'test/files_space_test.dart',
            'area': 'files',
            'tests': [for (var i = 0; i < 400; i++) ['file $i is kept', i == 123 ? 'f' : 'p', 3]],
          },
        ],
      },
    }));

void main() {
  setUp(() {
    Words.instance.setForTest('en', const {});
    TestStatusStore.instance.seed(_status());
    // CI out of reach unless a test says otherwise: no test reaches the network.
    TestStatusStore.fetch = (url, limit) async => null;
  });
  tearDown(() {
    Words.instance.setForTest('en', const {});
    TestStatusStore.instance.seed(null);
    TestStatusStore.fetch = TestStatusStore.fetchUnlessTesting;
  });

  Finder row(String key) => find.byKey(ValueKey(key));
  TestBarPainter painterIn(WidgetTester tester, Finder within) =>
      tester.widget<CustomPaint>(find.descendant(of: find.descendant(of: within, matching: find.byType(TestBar)).first, matching: find.byType(CustomPaint))).painter! as TestBarPainter;
  Rect barIn(WidgetTester tester, Finder within) => tester.getRect(find.descendant(of: within, matching: find.byType(TestBar)).first);

  /// Each mark of the bar in [within], where it is on the screen, and the colour drawn at its middle.
  Future<List<(Rect, TestOutcome, Color)>> marksDrawn(WidgetTester tester, Finder within) async {
    final drawn = await Drawn.of(tester, find.byType(WidgetsApp).evaluate().single);
    final bar = barIn(tester, within);
    return [for (final (r, o) in painterIn(tester, within).marks(bar.size)) (r.shift(bar.topLeft), o, drawn.at(r.shift(bar.topLeft).center))];
  }

  /// The tokens the page is drawn with, read under the theme.
  Tokens tokens(WidgetTester tester) => tester.element(find.byType(TestBar).first).tokens;
  bool near(Color a, Color b) => [(a.r - b.r).abs(), (a.g - b.g).abs(), (a.b - b.b).abs()].every((d) => d <= 2 / 255);

  test('a section of its own, shown in developer mode only, on a phone and a computer alike', () {
    final app = AppState();
    for (final here in [SettingsWhere.phone, SettingsWhere.computer]) {
      final tests = settingsSectionsOn(here).firstWhere((s) => s.id == 'tests');
      expect(tests.english, 'E2E & Unit Tests');
      expect(tests.when!(SettingsModel(app)), isFalse, reason: '$here: hidden until developer mode is on');
    }
    app.setFlag('dev_mode', true);
    for (final here in [SettingsWhere.phone, SettingsWhere.computer]) {
      expect(settingsSectionsOn(here).firstWhere((s) => s.id == 'tests').when!(SettingsModel(app)), isTrue, reason: '$here');
    }
    // Its line in Settings' list: what is failing, then what passed, over both suites.
    expect(testStatusSummary(SettingsModel(app)), '3 failed · 407 passed');
    TestStatusStore.instance.seed(TestStatus.none);
    expect(testStatusSummary(SettingsModel(app)), 'Not run yet');
  });

  testWidgets('each suite\'s counts, each area a bar of its tests in their colours, the failing areas first', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    for (final dark in [false, true]) {
      await h.shoot(tester, const SettingsSectionScreen('tests'), '5-settings-tests', size: const Size(412, 1500), dark: dark, choices: const {'dev_mode': 'on'});
    }
    expect(find.text('E2E & Unit Tests'), findsWidgets);
    final t = tokens(tester);

    // The summary: each suite's counts, and the version, commit and length of its run.
    String said(String key) => [
          for (final e in find.descendant(of: row(key), matching: find.byType(RichText)).evaluate()) (e.widget as RichText).text.toPlainText(),
        ].join('\n');
    expect(said('test-suite-e2e'), allOf(contains('4 / 6'), contains('4 passed · 1 failed · 1 skipped'), contains('Shipped with this build · Uplink 0.13.61 · aa870b07 · '), contains('14 min')));
    expect(said('test-suite-unit'), allOf(contains('403 / 406'), contains('403 passed · 2 failed · 1 skipped'), contains('aa870b07 with changes not committed'), contains('40 min')));

    // Areas with a failure first: the network before the circles.
    expect(barIn(tester, row('test-area-e2e-net')).top, lessThan(barIn(tester, row('test-area-e2e-circles')).top));
    expect(said('test-area-e2e-net'), allOf(contains('net'), contains('2 / 3'), contains('1 failed')));
    expect(said('test-area-e2e-circles'), allOf(contains('2 / 3'), contains('1 skipped')));

    // A mark for each test, set apart, in the order they ran, each drawn in its outcome's colour.
    final net = await marksDrawn(tester, row('test-area-e2e-net'));
    expect([for (final m in net) m.$2], [TestOutcome.failed, TestOutcome.passed, TestOutcome.passed]);
    expect(net[0].$1.right, lessThan(net[1].$1.left), reason: 'a hairline of the track between two marks');
    expect([for (final m in net) near(m.$3, m.$2 == TestOutcome.failed ? t.danger : t.online)], everyElement(isTrue), reason: '${[for (final m in net) m.$3]}');
    final circles = await marksDrawn(tester, row('test-area-e2e-circles'));
    expect(near(circles[1].$3, t.warn), isTrue, reason: 'a skipped test in amber');

    // Four hundred and six tests across a phone: runs of one outcome drawn as one, the one failure still 2 wide.
    final files = await marksDrawn(tester, row('test-area-unit-files'));
    expect(barIn(tester, row('test-area-unit-files')).width / 400, lessThan(1.5), reason: 'too many to set apart');
    expect([for (final m in files) m.$2], [TestOutcome.passed, TestOutcome.failed, TestOutcome.passed, TestOutcome.failed]);
    final failure = files.last;
    expect(failure.$1.width, TestBarPainter.minFailure);
    expect(near(failure.$3, t.danger), isTrue);
    // The whole suite's bar, in the summary: every test of it.
    expect(painterIn(tester, row('test-suite-unit')).outcomes.length, 406);
  });

  testWidgets('an area opens to its files, a file to its tests, the failing ones first with their errors', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    await h.shoot(tester, const SettingsSectionScreen('tests'), '5-settings-tests', size: const Size(412, 1500), dark: true, choices: const {'dev_mode': 'on'});
    await tester.ensureVisible(row('test-area-unit-ui'));
    await tester.tap(row('test-area-unit-ui'));
    await h.again(tester, '5-settings-tests-area', dark: true);
    await tester.pump(const Duration(milliseconds: 500));
    // The failing file first, each with its own bar.
    final settings = row('test-file-test/settings_test.dart'), accent = row('test-file-test/accent_test.dart');
    expect(tester.getRect(settings).top, lessThan(tester.getRect(accent).top));
    expect(painterIn(tester, settings).outcomes, [TestOutcome.passed, TestOutcome.failed, TestOutcome.passed, TestOutcome.skipped]);
    expect(find.descendant(of: accent, matching: find.text('2 / 2')), findsOneWidget);

    await tester.tap(settings);
    await h.again(tester, '5-settings-tests-file', dark: true);
    await tester.pump(const Duration(milliseconds: 500));
    // Failed, then skipped, then passed; the failure's first error under its name; the path under the counts.
    final top = [for (final w in ['FAILED', 'SKIPPED', 'PASSED']) tester.getRect(find.text(w)).top];
    expect(top, orderedEquals([...top]..sort()));
    final failed = tester.getRect(find.text('a source\'s sections stand before the app\'s own')).top;
    expect(failed, lessThan(tester.getRect(find.text('every section has an id of its own')).top));
    expect(failed, lessThan(tester.getRect(find.text('a section for a device not here')).top));
    expect(find.text('Expected: \'before\' Actual: \'plugins\''), findsOneWidget);
    expect(find.text('test/settings_test.dart'), findsOneWidget);
    expect(find.text('2 passed · 1 failed · 1 skipped', findRichText: true), findsOneWidget);
  });

  testWidgets('the results bundled with this build draw, each area and its files', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final bundled = TestStatus.parse(File('assets/dev/test_status.json').readAsStringSync());
    TestStatusStore.instance.seed(bundled);
    // Pictures of the real thing, not kept: build/test_status/bundled-*.png.
    await h.shoot(tester, const SettingsSectionScreen('tests'), 'bundled', size: const Size(412, 2400), dark: true, dir: '../build/test_status', choices: const {'dev_mode': 'on'});
    for (final suite in [?bundled.e2e, ?bundled.unit]) {
      expect(row('test-suite-${suite.id}'), findsOneWidget);
      final area = suite.areas.first;
      await tester.ensureVisible(row('test-area-${suite.id}-${area.name}'));
      await tester.tap(row('test-area-${suite.id}-${area.name}'));
      await h.again(tester, 'bundled-${suite.id}-area', dark: true, dir: '../build/test_status');
      await tester.tap(row('test-file-${area.files.first.path}'));
      await h.again(tester, 'bundled-${suite.id}-file', dark: true, dir: '../build/test_status');
      expect(tester.takeException(), isNull);
      // Back to the section, for the other suite.
      for (final page in [TestFilePage, TestAreaPage]) {
        Navigator.of(tester.element(find.byType(page))).pop();
        await tester.pumpAndSettle();
      }
      expect(row('test-suite-${suite.id}'), findsOneWidget);
    }
  });

  testWidgets('CI\'s newest where it ran later, each suite saying where it came from; asked again from its row', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    // CI ran the live suite the next morning, of the release's commit; its unit tests are older than this build's.
    var answer = utf8.encode(jsonEncode({
      'v': 1,
      'e2e': {
        'at': '2026-12-12T07:41:00Z',
        'commit': '99908a2a',
        'version': '0.13.61',
        'ms': 846000,
        'files': [
          {
            'path': 'test/live/network_live_test.dart',
            'area': 'net',
            'tests': [
              ['Direct: every relay names link helpers', 'p', 1100],
              ['every relay signs in a new identity', 'p', 900],
              ['TURN answers on every relay', 'p', 300],
            ],
          },
        ],
      },
      'unit': {'at': '2026-12-11T07:41:00Z', 'commit': '99908a2a', 'version': '0.13.61', 'ms': 1500000, 'files': <Object>[]},
    }));
    var asked = 0;
    TestStatusStore.fetch = (url, limit) async {
      asked++;
      return answer;
    };
    String said(String key) => [
          for (final e in find.descendant(of: row(key), matching: find.byType(RichText)).evaluate()) (e.widget as RichText).text.toPlainText(),
        ].join('\n');

    // Asked as the page opens.
    await h.shoot(tester, const SettingsSectionScreen('tests'), '5-settings-tests-ci', size: const Size(412, 1100), dark: true, choices: const {'dev_mode': 'on'});
    expect(asked, 1);
    expect(said('test-suite-e2e'), allOf(contains('3 / 3'), contains('Run by CI · Uplink 0.13.61 · 99908a2a · '), contains('14 min')));
    expect(said('test-suite-unit'), allOf(contains('403 / 406'), contains('Shipped with this build · Uplink 0.13.61 · aa870b07 with changes not committed')));
    expect(said('test-ci-check'), allOf(contains('Check CI for newer results'), contains('Checked ')));
    // CI's live suite has only the network's file: the circles' area is gone with the build's run.
    expect(row('test-area-e2e-net'), findsOneWidget);
    expect(row('test-area-e2e-circles'), findsNothing);

    // Asked again from its row: an answer that isn't a results file is said, and CI's from before stays.
    answer = utf8.encode('<html><a href="https://example.com">results</a></html>');
    await tester.ensureVisible(row('test-ci-check'));
    await tester.tap(row('test-ci-check'));
    await tester.pumpAndSettle();
    expect(asked, 2);
    expect(said('test-ci-check'), contains('CI\'s results couldn\'t be read'));
    expect(said('test-suite-e2e'), contains('Run by CI'));

    // And out of reach.
    TestStatusStore.fetch = (url, limit) async => null;
    await tester.tap(row('test-ci-check'));
    await tester.pumpAndSettle();
    expect(said('test-ci-check'), contains('Couldn\'t reach CI'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('right to left, a bar starts at the right and a row\'s name stands there', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    // TextDirection.values is [rtl, ltr]: the mirrored case first.
    // Arabic's own words for the page's (the test's fonts have no Arabic letters: the picture is of where things go).
    Map<String, String> arb(String lang) => (jsonDecode(File('assets/l10n/app_$lang.arb').readAsStringSync()) as Map).cast<String, Object?>().map((k, v) => MapEntry(k, '$v'));
    final en = arb('en'), ar = arb('ar');
    final arabic = {for (final e in ar.entries) if (en.containsKey(e.key) && !e.key.startsWith('@')) en[e.key]!: e.value};
    for (final direction in TextDirection.values) {
      Words.instance.setForTest(direction == TextDirection.rtl ? 'ar' : 'en', direction == TextDirection.rtl ? arabic : const {});
      await h.shoot(
        tester,
        Directionality(textDirection: direction, child: const SettingsSectionScreen('tests')),
        'tests-${direction.name}',
        size: const Size(412, 1500),
        dir: '../build/test_status',
        choices: const {'dev_mode': 'on'},
      );
      final net = await marksDrawn(tester, row('test-area-e2e-net'));
      final bar = barIn(tester, row('test-area-e2e-net'));
      final first = net.first, rtl = direction == TextDirection.rtl;
      expect(first.$2, TestOutcome.failed);
      expect(rtl ? first.$1.right : first.$1.left, moreOrLessEquals(rtl ? bar.right : bar.left), reason: '$direction: the first test at the start');
      expect(near(first.$3, tokens(tester).danger), isTrue, reason: '$direction');
      // What passed of how many at the row's end, over the bar's end, written left to right either way.
      final count = tester.getRect(find.descendant(of: row('test-area-e2e-net'), matching: find.text('2 / 3')));
      expect(rtl ? count.left : count.right, moreOrLessEquals(rtl ? bar.left : bar.right, epsilon: 0.5), reason: '$direction: its count where the bar ends');
      expect(tester.widget<Text>(find.descendant(of: row('test-area-e2e-net'), matching: find.text('2 / 3'))).textDirection, TextDirection.ltr, reason: 'not 3 / 2');
      expect(tester.takeException(), isNull);
    }
  });
}
