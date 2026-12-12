import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/official_relays.dart';

import '../tool/ci/live_e2e.dart';
import '../tool/test_status.dart' as tool;

/// The live suite in CI (tool/ci/messaging-e2e.yml and tool/ci/live_e2e.dart; Matt, 2026-12-11: "e2e tests, and more"):
/// what two goes of a file come to, whose a failure is and which relay it was on, the words it is told in, and when the
/// workflow runs. No test here reaches the network.
void main() {
  final relays = relaysIn(File('lib/net/official_relays.dart').readAsStringSync());

  Went went(String name, String outcome, {String file = 'test/live/a_live_test.dart', String error = '', int? line, int? failedAt, bool hidden = false}) =>
      Went(file, name, outcome, ms: 100, line: line, failedAt: failedAt, error: error, hidden: hidden);

  /// Every relay up and linked to every other, but [down] (which nobody is linked to) and [unseen] (which only the
  /// runner can't reach).
  Seen seen({Set<String> down = const {}, Set<String> unseen = const {}, bool network = true, bool udp = true, int clockOff = 0, String? monad}) => Seen(
        network: network,
        udp: udp,
        clockOff: clockOff,
        monad: monad,
        relays: {
          for (final c in relays.keys)
            c: down.contains(c) || unseen.contains(c) ? const RelaySeen(problem: 'Connection timed out') : RelaySeen(ms: 80, links: {for (final o in relays.keys) if (o != c) o: !down.contains(o)}),
        },
      );

  ({Whose whose, String why}) whose(String error, {Set<String> named = const {}, Seen? after, Seen? before, String file = 'test/live/a_live_test.dart'}) =>
      judge(went('x', 'failed', file: file, error: error), named: named, relays: relays, before: before ?? seen(), after: after ?? seen());

  test('the relays are the app\'s own, uplink-main first', () {
    expect(relays, {for (final r in officialRelays) r.code: r.city});
    expect([for (final c in relays.keys) hostOf(c, relays)], [for (final r in officialRelays) r.host]);
  });

  test('a machine log read whole: each test, its line, all it failed with', () {
    final log = [
      {'suite': {'id': 0, 'platform': 'vm', 'path': '/work/uplink/test/live/a_live_test.dart'}, 'type': 'suite', 'time': 0},
      {'test': {'id': 1, 'name': 'loading /work/uplink/test/live/a_live_test.dart', 'suiteID': 0, 'line': null}, 'type': 'testStart', 'time': 1},
      {'testID': 1, 'result': 'success', 'skipped': false, 'hidden': true, 'type': 'testDone', 'time': 900},
      {'test': {'id': 2, 'name': 'signs in', 'suiteID': 0, 'line': 13}, 'type': 'testStart', 'time': 1000},
      {'testID': 2, 'error': 'Expected: empty\n  Actual: [\'fra: timed out\']', 'stackTrace': 'package:matcher  expect\ntest/live/a_live_test.dart 5:9  helper\ntest/live/a_live_test.dart 21:7  main.<fn>\ntest/live/a_live_test.dart 13:3  main\n', 'isFailure': true, 'type': 'error', 'time': 1400},
      {'testID': 2, 'result': 'failure', 'skipped': false, 'hidden': false, 'type': 'testDone', 'time': 1500},
      {'test': {'id': 3, 'name': 'cut short', 'suiteID': 0, 'line': 28}, 'type': 'testStart', 'time': 1600},
    ].map(jsonEncode);
    final read = readLog(['not an event', '[{"event":"test.startedProcess"}]', ...log], root: '/work/uplink');
    expect([for (final w in read) (w.file, w.name, w.outcome, w.line, w.ms)], [
      ('test/live/a_live_test.dart', 'signs in', 'failed', 13, 500),
      ('test/live/a_live_test.dart', 'cut short', 'failed', 28, 0),
    ]);
    expect([for (final w in read) w.failedAt], [21, null], reason: 'the check that failed, not the test\'s first line nor a helper\'s');
    expect(read.first.error, contains('fra: timed out'));
    expect(read.last.error, 'It had not finished when the run was stopped.');
  });

  group('two goes', () {
    test('passed either time is passed, and says it needed the second', () {
      final all = verdicts(
        [went('steady', 'passed'), went('late', 'failed', error: 'timed out'), went('broken', 'failed', error: 'first'), went('fell over the second time', 'passed'), went('off', 'skipped')],
        [went('steady', 'passed'), went('late', 'passed'), went('broken', 'failed', error: 'second'), went('fell over the second time', 'failed', error: 'x'), went('off', 'skipped')],
      );
      expect([for (final v in all) (v.test.name, v.test.outcome, v.secondGo)], [
        ('steady', 'passed', false),
        ('late', 'passed', true),
        ('broken', 'failed', false),
        ('fell over the second time', 'passed', false),
        ('off', 'skipped', false),
      ]);
      expect(all[1].firstError, 'timed out');
      expect(all[2].test.error, 'second', reason: 'what it failed with last');
    });

    test('a file that didn\'t load the first time brings its tests the second; one that never ran has failed', () {
      final all = verdicts(
        [went('(setUpAll)', 'failed', hidden: true, error: 'no relay')],
        [went('one', 'passed'), went('two', 'passed')],
        expected: ['test/live/a_live_test.dart', 'test/live/z_live_test.dart'],
      );
      expect([for (final v in all) (v.test.file.split('/').last, v.test.name, v.test.outcome, v.secondGo)], [
        ('a_live_test.dart', '(setUpAll)', 'passed', true),
        ('a_live_test.dart', 'one', 'passed', false),
        ('a_live_test.dart', 'two', 'passed', false),
        ('z_live_test.dart', 'the whole file', 'failed', false),
      ]);
    });

    test('a failure with no second go stands', () {
      expect(verdicts([went('x', 'failed', error: 'e')], const []).single.test.failed, isTrue);
    });

    test('written as one log, the app\'s page reads what both came to', () {
      final all = verdicts([went('late', 'failed', error: 'e'), went('broken', 'failed', error: 'first'), went('off', 'skipped')], [went('late', 'passed'), went('broken', 'failed', error: 'second\nmore')]);
      final run = tool.parseMachine(const LineSplitter().convert(machineLog(all, ms: 5000)), root: '/anywhere');
      expect(run.ms, 5000);
      expect([for (final t in run.files.single.tests) t.toJson()], [
        ['late', 'p', 100],
        ['broken', 'f', 100, 'second'],
        ['off', 's', 100],
      ]);
      expect(run.files.single.path, 'test/live/a_live_test.dart');
    });
  });

  group('which relay', () {
    test('named by code, host or city; uplink-main by its other names; no word that only holds one', () {
      expect(relaysNamed("fra: /mesh 502", relays), {'fra'});
      expect(relaysNamed('held, and handed over as they sign in (syd → lhr)', relays), {'syd', 'lhr'});
      expect(relaysNamed('claimed from Sydney: found from every relay', relays), {'syd'});
      expect(relaysNamed('wss://ewr.deepspaceshipping.co/hub said no', relays), {'ewr'});
      expect(relaysNamed('the box answers 502', relays), {'sea'});
      expect(relaysNamed('https://deepspaceshipping.co/files', relays), {'sea'});
      expect(relaysNamed('a season of madness, the bombast of it', relays), isEmpty);
    });

    test('read from the test itself where neither its failure nor its name says', () {
      const source = '''
void main() {
  test('one', () async {
    final a = await Person.up('ewr', 'A'), b = await Person.up('nrt', 'B');
  });

  test('two', () async {
    for (final r in liveRelays) {}
  });

  test('three', () async {
    await relayGet(box, '/files');
  });

  test('four', () {});
}
''';
      expect(relaysWritten(source, 2, relays), {'ewr', 'nrt'});
      expect(relaysWritten(source, 6, relays), isNull, reason: 'every one of them');
      expect(relaysWritten(source, 10, relays), {'sea'});
      expect(relaysWritten(source, 14, relays), isEmpty);
      final f = failureOf(went('one', 'failed', line: 2, error: 'not in 45 s'), relays: relays, before: seen(), after: seen(), sourceOf: (_) => source);
      expect(f.relays, 'ewr (New Jersey), nrt (Tokyo)');
      expect(f.whose, Whose.uplink);
    });
  });

  group('whose a failure is', () {
    test('Uplink\'s, where nothing says otherwise', () {
      expect(whose('Expected: <true>\n  Actual: <false>').whose, Whose.uplink);
      expect(whose('not in 45 s: B (nrt) never heard "hello"', named: {'nrt'}).whose, Whose.uplink);
    });

    test('a relay the runner can\'t reach: the runner\'s where the others are linked to it, Uplink\'s where they aren\'t', () {
      final here = whose('fra: timed out', named: {'fra'}, after: seen(unseen: {'fra'}));
      expect(here.whose, Whose.runner);
      expect(here.why, contains('19 of 19'));
      final down = whose('fra: timed out', named: {'fra'}, after: seen(down: {'fra'}));
      expect(down.whose, Whose.uplink);
      expect(down.why, startsWith('fra (Frankfurt) is down'));
      expect(whose('ewr: wrong answer', named: {'ewr'}, after: seen(unseen: {'fra'})).whose, Whose.uplink, reason: 'another relay\'s trouble excuses nothing');
      expect(whose('not in 45 s', named: {'nrt'}, after: seen(unseen: {'sea'})).whose, Whose.runner, reason: 'uplink-main is in every test\'s way');
    });

    test('the runner\'s network, clock and one address', () {
      expect(whose('anything', after: seen(network: false)).whose, Whose.runner);
      expect(whose('anything', after: seen(clockOff: 400)).whose, Whose.runner);
      expect(whose('HttpException: 429').whose, Whose.runner);
      expect(whose('Expected: <429>\n  Actual: <200>').whose, Whose.uplink, reason: 'a refusal that was wanted and did not come');
      expect(whose('turn:deepspaceshipping.co:3478: no answer to TURN', after: seen(udp: false), before: seen(udp: false)).whose, Whose.runner);
      expect(whose('turn:deepspaceshipping.co:3478: no answer to TURN').whose, Whose.uplink);
    });

    test('Monad\'s server and Tor\'s network are neither\'s', () {
      expect(whose('eth_call: header not found', after: seen(monad: 'it answered 503')).whose, Whose.elsewhere);
      expect(whose('eth_call: execution reverted').whose, Whose.uplink, reason: 'Monad answers: the contract said no');
      const tor = 'test/live/network_tor_live_test.dart';
      expect(whose('not in 180 s: Tor at 45%', file: tor).whose, Whose.elsewhere);
      expect(whose('not in 180 s: at the onion: timed out; dials [timed out]', file: tor).whose, Whose.uplink);
    });
  });

  group('what it came to', () {
    Failure failure(Whose w) => Failure(went('x', 'failed', error: 'e'), relays: 'fra (Frankfurt)', whose: w, why: '');

    test('failed only where a failure is Uplink\'s; the badge has room for it', () {
      final passed = [for (var i = 0; i < 121; i++) Verdict(went('$i', 'passed'))];
      expect(statusOf(passed, const []), (state: 'passed', says: '121 passed'));
      expect(statusOf(passed, [failure(Whose.uplink), failure(Whose.runner)]), (state: 'failed', says: '121 passed, 1 failed, 1 other'));
      expect(statusOf(passed, [failure(Whose.runner), failure(Whose.elsewhere)]), (state: 'unknown', says: '121 passed, 2 not Uplink\'s'));
      expect(statusOf(const [], const []).state, 'unknown', reason: 'nothing ran');
      expect(statusOf(const [], [failure(Whose.uplink)], notRun: 'uplink-main is down'), (state: 'failed', says: 'uplink-main is down'));
      expect(statusOf(const [], const [], notRun: 'the runner had no network').state, 'unknown');
    });

    test('the page names each failure, its relay and whose it is, and what needed a second go', () {
      final all = verdicts([went('a link opens', 'failed', line: 12, error: 'fra: 502\nmore'), went('late', 'failed', error: 'timed out')], [went('a link opens', 'failed', line: 12, failedAt: 19, error: 'fra: 502\nmore'), went('late', 'passed')]);
      final after = seen();
      final failures = [for (final v in all.where((v) => v.test.failed)) failureOf(v.test, relays: relays, before: seen(), after: after, sourceOf: (_) => '')];
      final page = summary(status: statusOf(all, failures), all: all, failures: failures, before: seen(unseen: {'syd'}), after: after, relays: relays, took: const Duration(minutes: 14));
      expect(page, startsWith('## Failed: 1 passed, 1 failed'));
      expect(page, contains('**a link opens**'));
      expect(page, contains('Relay: fra (Frankfurt), named in the failure. In test/live/a_live_test.dart:19.'));
      expect(page, contains('### Passed on the second go'));
      expect(page, contains('syd (Sydney) before the suite: Connection timed out; 19 of 19 other relays are linked to it.'));
      expect(page, isNot(contains('fault')));
    });
  });

  group('the workflow', () {
    final yml = File('tool/ci/messaging-e2e.yml').readAsStringSync();

    test('one live suite at a time, whatever branch it is of, and none cut off by another', () {
      expect(yml, contains('    concurrency:\n      group: uplink-live-suite\n      cancel-in-progress: false\n'));
      expect('concurrency:'.allMatches(yml), hasLength(1), reason: 'none on the workflow: a wait for a release would hold up the day\'s run');
    });

    test('daily while nobody works, by hand, and once a release is out', () {
      final cron = RegExp(r"cron: '(\d+) (\d+) \* \* \*'").allMatches(yml).single;
      expect(int.parse(cron[2]!), inInclusiveRange(7, 9), reason: 'UTC: after the boxes\' own updates, before anyone\'s day');
      expect(int.parse(cron[1]!), isNot(anyOf(0, 30)), reason: 'GitHub is busiest then, and starts late');
      expect(yml, contains('workflow_dispatch:'));
      expect(yml, contains('tool/ci/release-out.sh'));
    });

    test('the tests\' job can write nothing, holds no secret, and everything from elsewhere is pinned', () {
      expect(yml, isNot(contains('secrets.')));
      final suite = yml.substring(yml.indexOf('\n  suite:'), yml.indexOf('\n  publish:'));
      expect(suite, isNot(contains('contents: write')));
      expect('persist-credentials: false'.allMatches(suite), hasLength('actions/checkout@'.allMatches(suite).length));
      for (final m in RegExp(r'uses: (\S+)').allMatches(yml)) {
        expect(m[1], matches(RegExp(r'@[0-9a-f]{40}$')), reason: m[1]);
      }
    });

    test('its tests are the live ones, every one of them', () {
      final files = filesIn(Directory.current.path, suitePaths);
      expect(files, containsAll(['test/live/relays_live_test.dart', 'test/live/network_tor_live_test.dart', 'test/live_relays_test.dart']));
      expect(suitePaths, tool.e2ePaths);
    });
  });

  test('a release is out once every feed says it, or a later one', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var linux = '0.13.9';
    server.listen((r) {
      r.response.write(jsonEncode({'version': r.uri.path == '/linux.json' ? linux : '0.13.62'}));
      r.response.close();
    });
    Future<(int, String)> ask(String version) async {
      final at = 'http://127.0.0.1:${server.port}';
      final r = await Process.run('bash', ['tool/ci/release-out.sh', version], environment: {'FEEDS': '$at/mac.json $at/linux.json'});
      return (r.exitCode, '${r.stdout}');
    }

    final early = await ask('0.13.62');
    expect(early.$1, 1);
    expect(early.$2, contains('linux.json: 0.13.9, not 0.13.62 yet'));
    linux = '0.13.62';
    expect((await ask('0.13.62')).$1, 0);
    expect((await ask('0.13.61')).$1, 0, reason: 'a later one is out');
    expect((await ask('0.14.0')).$1, 1);
  });
}
