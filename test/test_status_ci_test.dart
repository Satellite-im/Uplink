import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/dev/test_status.dart';

/// CI's newest results for Settings › E2E & Unit Tests (lib/dev/test_status.dart; Matt, 2026-12-11: "wire this to a CI
/// so it keeps itself current and deploy when done"): each suite from whichever of CI and this build ran it last; this
/// build's where CI can't be reached; CI's file read as anyone's, so that anything off in it (too big, not plain text,
/// not the tool's shape, words that turn text round) means none of it is shown; and the fetch itself against a server
/// on this machine's loopback. No test here reaches the network.
void main() {
  final store = TestStatusStore.instance;

  /// A results file as tool/test_status.dart writes one: [e2e] and [unit] run at those times, of [commit].
  String file({DateTime? e2e, DateTime? unit, String commit = '99908a2a', Map<String, Object?>? extra}) => jsonEncode({
        'v': 1,
        if (e2e != null)
          'e2e': {
            'at': e2e.toUtc().toIso8601String(),
            'commit': commit,
            'version': '0.13.61',
            'ms': 810000,
            'files': [
              {
                'path': 'test/live/network_live_test.dart',
                'area': 'net',
                'tests': [
                  ['every relay signs in a new identity', 'p', 900],
                  ['Direct: every relay names link helpers', 'f', 1200, 'Expected: 20'],
                ],
              },
            ],
          },
        if (unit != null)
          'unit': {
            'at': unit.toUtc().toIso8601String(),
            'commit': commit,
            'version': '0.13.61',
            'ms': 2400000,
            'files': [
              {
                'path': 'test/accent_test.dart',
                'area': 'ui',
                'tests': [
                  ['a colour is the accent on both themes', 'p', 99],
                ],
              },
            ],
          },
        ...?extra,
      });

  final morning = DateTime.utc(2026, 12, 11, 7, 41), evening = DateTime.utc(2026, 12, 11, 19, 59);
  // The build's: both suites, run in the evening.
  final bundled = TestStatus.parse(file(e2e: evening, unit: evening, commit: 'aa870b07'));

  Future<CiAnswer> ask(FutureOr<List<int>?> Function() answer) async {
    TestStatusStore.fetch = (url, limit) async => answer();
    await store.check();
    return store.lastCheck!.answer;
  }

  setUp(() => store.seed(bundled));
  tearDown(() {
    TestStatusStore.fetch = TestStatusStore.fetchUnlessTesting;
    store.seed(null);
  });

  test('each suite from whichever ran it last, and each says where it came from', () async {
    expect([store.status!.e2e!.source, store.status!.unit!.source], [TestSource.build, TestSource.build]);
    Uri? asked;
    int? most;
    TestStatusStore.fetch = (url, limit) async {
      asked = url;
      most = limit;
      // CI ran the live suite the next morning; its unit tests are older than this build's.
      return utf8.encode(file(e2e: evening.add(const Duration(hours: 12)), unit: morning));
    };
    final told = <bool>[];
    void listen() => told.add(store.checking);
    store.addListener(listen);
    addTearDown(() => store.removeListener(listen));
    await store.check();
    expect(asked.toString(), 'https://raw.githubusercontent.com/InfamousVague/glyph/test-status/test_status.json');
    expect(most, TestStatusStore.maxBytes);
    expect(told, [true, false], reason: 'checking, then done');
    expect(store.lastCheck!.answer, CiAnswer.read);
    final status = store.status!;
    expect([status.e2e!.source, status.e2e!.commit], [TestSource.ci, '99908a2a']);
    expect([status.unit!.source, status.unit!.commit], [TestSource.build, 'aa870b07'], reason: "this build's unit tests ran later");
    expect(status.e2e!.tally.failed, 1);

    // Asked again with nothing to be had: CI's from before stays.
    expect(await ask(() => null), CiAnswer.unreachable);
    expect(store.status!.e2e!.source, TestSource.ci);
    // And with something that isn't a results file: still CI's from before, none of the new.
    expect(await ask(() => utf8.encode('<html>')), CiAnswer.unreadable);
    expect([store.status!.e2e!.source, store.status!.e2e!.commit], [TestSource.ci, '99908a2a']);
  });

  test("CI out of reach: this build's results", () async {
    expect(await ask(() => null), CiAnswer.unreachable);
    expect(await ask(() => throw const SocketException('no route')), CiAnswer.unreachable);
    expect([store.status!.e2e!.source, store.status!.unit!.source], [TestSource.build, TestSource.build]);
  });

  test("anything off in CI's file, and none of it is shown", () async {
    final good = jsonDecode(file(e2e: evening.add(const Duration(days: 1)))) as Map<String, Object?>;
    Map<String, Object?> withSuite(void Function(Map<String, Object?> e2e) change) {
      final copy = jsonDecode(jsonEncode(good)) as Map<String, Object?>;
      change(copy['e2e']! as Map<String, Object?>);
      return copy;
    }

    List<Object?> tests(Map<String, Object?> e2e) => ((e2e['files']! as List).first as Map)['tests']! as List;
    final bad = <String, List<int>>{
      'not JSON': utf8.encode('{"v": 1, "e2e": '),
      'a list': utf8.encode('[]'),
      'another version of the file': utf8.encode(jsonEncode({...good, 'v': 2})),
      'no version': utf8.encode(jsonEncode({...good}..remove('v'))),
      'a suite that is a string': utf8.encode(jsonEncode({...good, 'e2e': 'all passed'})),
      'an outcome the tool never writes': utf8.encode(jsonEncode(withSuite((s) => (tests(s).first! as List)[1] = 'x'))),
      'a time in fractions': utf8.encode(jsonEncode(withSuite((s) => (tests(s).first! as List)[2] = 1.5))),
      'a negative time': utf8.encode(jsonEncode(withSuite((s) => s['ms'] = -1))),
      'a test of five parts': utf8.encode(jsonEncode(withSuite((s) => (tests(s).first! as List).addAll(['e', 'f'])))),
      'a file without its area': utf8.encode(jsonEncode(withSuite((s) => ((s['files']! as List).first as Map).remove('area')))),
      'a name longer than any test has': utf8.encode(jsonEncode(withSuite((s) => (tests(s).first! as List)[0] = 'x' * 1001))),
      'no time': utf8.encode(jsonEncode(withSuite((s) => s['at'] = 'yesterday'))),
      'a flag that is not one': utf8.encode(jsonEncode(withSuite((s) => s['dirty'] = 'yes'))),
      'more tests than any suite has': utf8.encode(jsonEncode(withSuite((s) => (s['files']! as List).add({
            'path': 'test/x_test.dart',
            'area': 'x',
            'tests': [for (var i = 0; i < 100000; i++) ['t', 'p', 0]],
          })))),
      'words that are not UTF-8': [...utf8.encode('{"v": 1, "e2e": {"at": "'), 0xff, 0xfe, ...utf8.encode('"}}')],
      'past the most read': List.filled(TestStatusStore.maxBytes + 1, 0x20),
    };
    for (final e in bad.entries) {
      expect(await ask(() => e.value), CiAnswer.unreadable, reason: e.key);
      expect([store.status!.e2e!.source, store.status!.e2e!.commit], [TestSource.build, 'aa870b07'], reason: e.key);
    }
    // The fetch's own refusals (not plain text, too big) are the same.
    expect(await ask(() => throw const FormatException('Not plain text')), CiAnswer.unreadable);
    // And the good one is read.
    expect(await ask(() => utf8.encode(jsonEncode(good))), CiAnswer.read);
    expect(store.status!.e2e!.source, TestSource.ci);
  });

  test('its words drawn as plain text: no control characters, nothing that turns text round', () async {
    final text = file(e2e: evening.add(const Duration(days: 1))).replaceFirst('every relay signs in a new identity', 'every relay\\u0007 signs\\u202e in\\u2066 a new\\u200f identity');
    expect(await ask(() => utf8.encode(text)), CiAnswer.read);
    final names = [for (final t in store.status!.e2e!.files.single.tests) t.name];
    expect(names.first, 'every relay  signs in a new identity');
  });

  test('asked once as the page first opens; again only when told', () async {
    var asked = 0;
    TestStatusStore.fetch = (url, limit) async {
      asked++;
      return null;
    };
    store.checkOnce();
    store.checkOnce();
    await pumpEventQueue();
    store.checkOnce();
    await pumpEventQueue();
    expect(asked, 1);
    await store.check();
    expect(asked, 2);
    expect(TestStatusStore.asksCi, isTrue, reason: 'a computer or a phone asks; a browser keeps the build\'s');
  });

  test("CI's unit workflow publishes where the app reads, and from a release alone", () {
    final yml = File('tool/ci/messaging-tests.yml').readAsStringSync();
    final [_, _, branch, file] = TestStatusStore.ciUrl.pathSegments;
    expect(file, 'test_status.json', reason: 'as tool/ci/publish-test-status.sh names it');
    expect(yml, contains("RESULTS: \${{ github.ref_name == 'main' && '$branch' || format('$branch-{0}', github.ref_name) }}"));
    // Every share there is gets a runner: one left out would leave its files out of the results.
    final shares = int.parse(RegExp(r'^  SHARES: (\d+)$', multiLine: true).firstMatch(yml)!.group(1)!);
    expect(RegExp(r'^        share: \[(.*)\]$', multiLine: true).firstMatch(yml)!.group(1), [for (var i = 0; i < shares; i++) i].join(', '));
    // The live suite, its hours and its relays are messaging-e2e.yml's.
    expect(yml, isNot(anyOf(contains('schedule:'), contains('test_status.dart e2e'), contains('publish-test-status.sh e2e'))));
  });

  test("under a test, the store's own fetch reaches nothing", () async {
    expect(await TestStatusStore.fetchUnlessTesting(TestStatusStore.ciUrl, 10), isNull);
  });

  group("the fetch, against a server on this machine's loopback", () {
    late HttpServer server;
    late void Function(HttpResponse response) answer;
    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) {
        answer(request.response);
        unawaited(request.response.close());
      });
    });
    tearDown(() => server.close(force: true));
    Uri at() => Uri.parse('http://127.0.0.1:${server.port}/test_status.json');

    test('plain text is read, as GitHub serves it', () async {
      answer = (r) => r
        ..headers.contentType = ContentType('text', 'plain', charset: 'utf-8')
        ..write('{"v": 1}');
      expect(utf8.decode((await fetchCiResults(at(), 1000))!), '{"v": 1}');
    });

    test('a page, a redirect, or an error is not', () async {
      answer = (r) => r
        ..headers.contentType = ContentType.html
        ..write('<html></html>');
      await expectLater(fetchCiResults(at(), 1000), throwsFormatException);
      answer = (r) => r
        ..statusCode = HttpStatus.found
        ..headers.set(HttpHeaders.locationHeader, 'http://127.0.0.1:${server.port}/elsewhere');
      expect(await fetchCiResults(at(), 1000), isNull, reason: 'a redirect is never followed');
      answer = (r) => r.statusCode = HttpStatus.notFound;
      expect(await fetchCiResults(at(), 1000), isNull);
    });

    test('no more than the most is read, said or not', () async {
      answer = (r) => r
        ..headers.contentType = ContentType('text', 'plain')
        ..headers.contentLength = 2000
        ..add(List.filled(2000, 0x20));
      await expectLater(fetchCiResults(at(), 1000), throwsFormatException);
      // Sent in chunks with no length said: stopped once past the most.
      answer = (r) {
        r.headers.contentType = ContentType('text', 'plain');
        for (var i = 0; i < 20; i++) {
          r.add(List.filled(100, 0x20));
        }
      };
      await expectLater(fetchCiResults(at(), 1000), throwsFormatException);
    });

    test('nobody there', () async {
      final port = server.port;
      await server.close(force: true);
      expect(await fetchCiResults(Uri.parse('http://127.0.0.1:$port/test_status.json'), 1000), isNull);
    });
  });
}
