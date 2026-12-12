import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/dev/test_status.dart';

import '../tool/test_status.dart' as tool;

/// tool/test_status.dart, which writes the tests' last results for Settings › E2E & Unit Tests (Matt, 2026-12-11: "as
/// you're writing them I want to maintain a section in the app when developer is enabled that says "E2E & Unit Tests"
/// and it shows the status of every test in segmented progress bars"): a small saved `flutter test --machine` log
/// (test/support/test_status_machine.jsonl, its paths under a made-up /work/uplink) read as the tool reads a run, and
/// the file it writes read back as the app reads it.
void main() {
  final log = File('test/support/test_status_machine.jsonl').readAsLinesSync();
  final run = tool.parseMachine(log, root: '/work/uplink');

  List<Object> tests(String path) => [for (final t in run.files.firstWhere((f) => f.path == path).tests) t.toJson()];

  test('each file\'s tests in the order they ran, with what came of each and how long it took', () {
    expect([for (final f in run.files) f.path], ['test/circle_keys_test.dart', 'test/plugins/translate_test.dart', 'test/relay_host_limits_test.dart'], reason: 'by path, the checkout\'s own place taken off');
    expect(tests('test/circle_keys_test.dart'), [
      ['keys a new member is handed the key', 'p', 120],
      // The first error's first line, its path the repository's own; prints and later errors are not kept.
      ['keys a stranger is refused', 'f', 60, 'Expected: <true>'],
      ['keys live: on a real relay', 's', 1],
      // Hidden, but failing: kept.
      ['(tearDownAll)', 'f', 10, 'a tear-down that throws'],
    ]);
    expect(tests('test/plugins/translate_test.dart'), [
      ['a message is translated', 'f', 50, 'error'],
      // Started and never finished: the log ends first.
      ['a run cut short', 'f', 20, 'did not finish'],
    ]);
    // A file that does not compile fails in its "loading" test alone, which is kept so it doesn't look like a file
    // with no tests.
    expect(tests('test/relay_host_limits_test.dart'), [
      ['loading test/relay_host_limits_test.dart', 'f', 1498, 'Failed to load "test/relay_host_limits_test.dart":'],
    ]);
    expect([run.count(tool.Outcome.passed), run.count(tool.Outcome.failed), run.count(tool.Outcome.skipped)], [1, 5, 1]);
    expect(run.ms, 1720, reason: 'to the log\'s last event');
    // The passing "loading", setUpAll and the lines that are not events left out; nothing of /work/uplink kept.
    expect(jsonEncode([for (final f in run.files) f.toJson()]), allOf(isNot(contains('(setUpAll)')), isNot(contains('/work/uplink')), isNot(contains('Resolving'))));
  });

  test('a long error is cut short', () {
    final long = 'x' * 600;
    final cut = tool.parseMachine([
      '{"suite":{"id":0,"path":"/r/test/a_test.dart"},"type":"suite","time":0}',
      '{"test":{"id":1,"name":"t","suiteID":0,"groupIDs":[]},"type":"testStart","time":0}',
      '{"testID":1,"error":"$long","type":"error","time":1}',
      '{"testID":1,"result":"failure","skipped":false,"hidden":false,"type":"testDone","time":2}',
    ], root: '/r');
    final error = cut.files.single.tests.single.error!;
    expect(error.length, 240);
    expect(error, endsWith('…'));
  });

  test('each file is counted under an area, by its folder or the first words of its name', () {
    expect({
      for (final p in [
        'test/circle_keys_test.dart',
        'test/space_polls_test.dart',
        'test/relay_host_limits_test.dart',
        'test/relay_rewards_test.dart',
        'test/own_wallet_page_test.dart',
        'test/own_devices_test.dart',
        'test/friend_calls_test.dart',
        'test/friends_test.dart',
        'test/my_files_screen_test.dart',
        'test/plugins/translate_test.dart',
        'test/live/circles_roles_live_test.dart',
        'test/live/network_live_test.dart',
        'test/live/chain_live_test.dart',
        'test/live_relays_test.dart',
        'test/something_new_test.dart',
      ])
        p: tool.areaOf(p),
    }, {
      'test/circle_keys_test.dart': 'circles',
      'test/space_polls_test.dart': 'circles',
      'test/relay_host_limits_test.dart': 'net',
      'test/relay_rewards_test.dart': 'stardust',
      'test/own_wallet_page_test.dart': 'wallet',
      'test/own_devices_test.dart': 'me',
      'test/friend_calls_test.dart': 'calls',
      'test/friends_test.dart': 'friends',
      'test/my_files_screen_test.dart': 'files',
      'test/plugins/translate_test.dart': 'plugins',
      'test/live/circles_roles_live_test.dart': 'circles',
      'test/live/network_live_test.dart': 'net',
      'test/live/chain_live_test.dart': 'chain',
      'test/live_relays_test.dart': 'net',
      'test/something_new_test.dart': 'app',
    });
  });

  test('the unit suite is test/ but the live suite and the files that reach real servers when told to', () {
    final unit = tool.unitPaths(Directory.current.path);
    expect(unit, contains('test/accent_test.dart'));
    expect(unit, contains('test/plugins/translate_test.dart'), reason: 'folders inside test/ too');
    expect(unit.where((p) => p.startsWith('test/live/') || p.startsWith('test/perf_live/')), isEmpty);
    expect(unit, isNot(anyElement(isIn(['test/live_relays_test.dart', 'test/live_alpha_test.dart']))));
    expect(unit, everyElement(endsWith('_test.dart')));
    expect(tool.e2ePaths, ['test/live', 'test/live_relays_test.dart']);
  });

  test('a suite written keeps the other\'s last results, and the app reads back what was written', () {
    final at = DateTime.utc(2026, 12, 11, 18, 4, 5);
    final e2e = tool.suiteJson(run, at: at, commit: 'aa870b07', dirty: false, version: '0.13.61');
    final first = tool.statusFile(null, 'e2e', e2e);
    // The unit suite's, from the log's first part: a run cut short.
    final part = tool.parseMachine(log.take(28), root: '/work/uplink');
    final unit = tool.suiteJson(part, at: at.add(const Duration(hours: 1)), commit: 'bb981c18', dirty: true, version: '0.13.62');
    final both = tool.statusFile(jsonDecode(first) as Map<String, Object?>, 'unit', unit);
    final json = jsonDecode(both) as Map<String, Object?>;
    expect(json['v'], 1);
    expect(json['e2e'], jsonDecode(jsonEncode(e2e)), reason: 'the end-to-end suite\'s results kept as they were');
    expect((json['unit']! as Map)['commit'], 'bb981c18');
    // A file to a line, so git shows the files whose tests changed.
    expect(both.split('\n').where((l) => l.startsWith('{"path":')).length, run.files.length + part.files.length);

    final status = TestStatus.parse(both);
    final s = status.e2e!;
    expect([s.id, s.commit, s.dirty, s.version, s.ms, s.at.toUtc()], ['e2e', 'aa870b07', false, '0.13.61', 1720, at]);
    expect([s.tally.passed, s.tally.failed, s.tally.skipped], [1, 5, 1]);
    expect(status.unit!.dirty, isTrue);
    // Areas with failures first, then by name; a file's tests as they ran.
    expect([for (final a in s.areas) a.name], ['circles', 'net', 'plugins']);
    final keys = s.files.firstWhere((f) => f.path == 'test/circle_keys_test.dart');
    expect([for (final t in keys.tests) t.outcome], [TestOutcome.passed, TestOutcome.failed, TestOutcome.skipped, TestOutcome.failed]);
    expect(keys.tests[1].error, 'Expected: <true>');
    expect(keys.tests[0].error, isNull);
    expect([keys.area, keys.name], ['circles', 'circle_keys_test.dart']);
  });

  test('a few files run again take the place of their last results, and the rest of the suite is kept', () {
    final at = DateTime.utc(2026, 12, 11, 18, 4, 5);
    final whole = jsonDecode(jsonEncode(tool.suiteJson(run, at: at, commit: 'aa870b07', dirty: false, version: '0.13.61'))) as Map<String, Object?>;
    // circle_keys_test.dart run again, passing now, and a file the last run didn't have.
    final again = {
      ...tool.suiteJson(run, at: at.add(const Duration(hours: 2)), commit: 'cc000000', dirty: true, version: '0.13.62'),
      'files': [
        {'path': 'test/circle_keys_test.dart', 'area': 'circles', 'tests': [['one', 'p', 3], ['two', 'p', 4]]},
        {'path': 'test/aaa_new_test.dart', 'area': 'app', 'tests': [['three', 's', 0]]},
      ],
    };
    final merged = tool.mergeFiles(whole, again);
    final paths = [for (final f in merged['files']! as List) (f as Map)['path']];
    expect(paths, ['test/aaa_new_test.dart', ...run.files.map((f) => f.path)]..sort());
    expect(((merged['files']! as List)[paths.indexOf('test/circle_keys_test.dart')] as Map)['tests'], [['one', 'p', 3], ['two', 'p', 4]]);
    // When and on what stay the last whole run's; the counts are the files' as they now stand.
    expect([merged['at'], merged['commit'], merged['dirty'], merged['version'], merged['ms']], [whole['at'], 'aa870b07', null, '0.13.61', 1720]);
    expect([merged['passed'], merged['failed'], merged['skipped']], [2, 3, 1]);
    final suite = TestStatus.parse(tool.statusFile(null, 'unit', merged)).unit!;
    expect([suite.tally.passed, suite.tally.failed, suite.tally.skipped], [2, 3, 1]);
  });

  test('the file shipped with the app reads, and is kept small', () {
    final file = File(tool.defaultOut);
    expect(file.existsSync(), isTrue, reason: 'pubspec.yaml bundles it');
    TestStatus.parse(file.readAsStringSync());
    // It ships in every build: the unit suite's five thousand tests and the live suite's hundred and twenty, as they
    // are named now, come to under a megabyte.
    expect(file.lengthSync(), lessThan(1024 * 1024));
  });
}
