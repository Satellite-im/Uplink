// tool/ci/quality_report.dart: reading what each language's tools said, whose file is whose, what nothing uses, and
// holding a repository to the fewest it has had. CI runs it (tool/ci/messaging-quality.yml); docs/QUALITY.md.
@TestOn('vm')
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../tool/ci/quality_report.dart';

const _modules = '''
[submodule "relay"]
	path = relay
	url = https://github.com/UplinkMessenger/uplink-relay.git
[submodule "packages/uplink_icons"]
	path = packages/uplink_icons
	url = https://github.com/UplinkMessenger/uplink-icons
''';

final _repos = Repos.read(_modules);

Report _report(Map<String, Map<String, int>> numbers, {List<Finding> findings = const [], List<({String what, Set<String> measures, Set<String> repos})> notMeasured = const [], Map<String, int>? lines, Map<String, int> memory = const {}}) => Report(
      at: '2026-12-11T00:00:00Z',
      run: 'https://example.com/1',
      version: '0.13.62',
      recipe: 'a',
      commits: const {},
      numbers: numbers,
      lines: lines ?? {for (final r in numbers.keys) r: 1200},
      findings: findings,
      functions: const [],
      files: const [],
      copies: const [],
      notMeasured: notMeasured,
      memory: memory,
    );

void main() {
  test("a file is the repository's whose folder holds it", () {
    expect(_repos.names, ['Uplink', 'uplink-relay', 'uplink-icons']);
    expect(_repos.of('relay/lib/server.dart'), 'uplink-relay');
    expect(_repos.of('packages/uplink_icons/lib/icons.dart'), 'uplink-icons');
    // Beginning with the same letters is not being in it.
    expect(_repos.of('relay_notes.md'), 'Uplink');
    expect(_repos.of('lib/main.dart'), 'Uplink');
  });

  test("others' code and what a tool made is not measured, tests and examples only for warnings", () {
    for (final f in ['third_party/x/lib/a.dart', 'native/p2p/vendor/x/src/lib.rs', 'native/voicefx/rnnoise/rnn.c', 'site/hero3d.js', 'lib/a.g.dart', 'macos/Flutter/GeneratedPluginRegistrant.swift']) {
      expect(isOurs(f), isFalse, reason: f);
    }
    for (final f in ['test/a_test.dart', 'relay/test/a.dart', 'sidecar/slack/main_test.go', 'extension/test/a.test.ts', 'native/p2p/src/vpn/tests.rs', 'docs-src/sdk/go/main.go', 'windows/runner/win32_window.cpp']) {
      expect(isOurs(f), isTrue, reason: f);
      expect(isMeasured(f), isFalse, reason: f);
    }
    expect(isMeasured('windows/runner/audio_ducking.cpp'), isTrue);
    expect(isMeasured('lib/latest.dart'), isTrue);
  });

  test('each tool is given its own files', () {
    const all = ['lib/a.dart', 'test/a_test.dart', 'tool/a.mjs', 'relay/bin/r.dart', 'apps/admin/lib/m.dart', 'apps/relay/headless/bin/h.dart', 'native/a.c', 'tool/check/stub.c', 'x.sh', 'third_party/b.js'];
    expect(filesFor('js', all), ['tool/a.mjs']);
    expect(filesFor('c', all), ['native/a.c']);
    expect(filesFor('sh', all), ['x.sh']);
    expect(filesFor('dart', all), ['lib', 'test', 'relay', 'apps']);
    expect(filesFor('dart-code', all), ['lib', 'relay/bin', 'apps/admin/lib', 'apps/relay/headless/bin']);
    expect(filesFor('code', all), isNot(contains('test/a_test.dart')));
    expect(() => filesFor('cobol', all), throwsArgumentError);
  });

  test('a path is the same one whichever machine said it', () {
    expect(relative('/home/runner/work/glyph/glyph/messaging/lib/a.dart', '/home/runner/work/glyph/glyph/messaging'), 'lib/a.dart');
    // Another job's checkout.
    expect(relative('/Users/runner/glyph/messaging/lib/a.dart', '/home/x'), 'lib/a.dart');
    expect(relative('./tool/a.mjs', '/x'), 'tool/a.mjs');
  });

  group('what a tool said', () {
    test('dart analyze: a package whose versions are not solved is one error, not each file of it', () {
      Map<String, dynamic> said(String file, String code) => {
            'code': code,
            'severity': 'WARNING',
            'location': {
              'file': file,
              'range': {
                'start': {'line': 7},
              },
            },
            'problemMessage': 'It is so.',
          };
      final found = readDartAnalyze(
        jsonEncode({
          'version': 1,
          'diagnostics': [said('/w/lib/a.dart', 'unused_import'), said('/w/apps/relay/lib/b.dart', 'uri_does_not_exist'), said('/w/third_party/c.dart', 'x')],
        }),
        _repos,
        '/w',
        unresolved: {'apps/relay': 'no version'},
      );
      expect([for (final f in found) '${f.file}:${f.line} ${f.rule} ${f.level}'], ['apps/relay/pubspec.yaml:1 pub_get_fails error', 'lib/a.dart:7 unused_import warning']);
    });

    test('clippy: once, though the library and its tests both say it', () {
      final line = jsonEncode({
        'reason': 'compiler-message',
        'message': {
          'message': 'needless borrow',
          'level': 'warning',
          'code': {'code': 'clippy::needless_borrow'},
          'spans': [
            {'is_primary': true, 'file_name': 'src/lib.rs', 'line_start': 12},
          ],
        },
      });
      final found = readClippy('$line\n$line\n{"reason":"build-finished"}\n', 'native/p2p', _repos);
      expect(found.single.file, 'native/p2p/src/lib.rs');
      expect(found.single.line, 12);
    });

    test('go vet: the objects among its other lines, and a package it could not read is an error', () {
      const text = '# example/a\n{\n\t"example/a": {\n\t\t"printf": [\n\t\t\t{"posn": "/w/sidecar/a/m.go:3:2", "message": "wrong {verb"}\n\t\t]\n\t}\n}\n# example/b\n{}\n';
      final found = readGoVet(text, 'sidecar/a', _repos, '/w');
      expect('${found.single.file}:${found.single.line} ${found.single.rule} ${found.single.says}', 'sidecar/a/m.go:3 printf wrong {verb');
      expect(() => readGoVet('{"example/a": {"buildtag": {"error": "no"}}}', 'sidecar/a', _repos, '/w'), throwsFormatException);
    });

    test('staticcheck, oxlint and shellcheck', () {
      expect(readStaticcheck('{"code":"U1000","location":{"file":"/w/sidecar/a/m.go","line":9},"message":"func x is unused"}\n', _repos, '/w').single.rule, 'U1000');
      expect(readStaticcheck('', _repos, '/w'), isEmpty);
      final ox = readOxlint('{"diagnostics":[{"message":"unused","code":"eslint(no-unused-vars)","severity":"warning","filename":"tool/a.mjs","labels":[{"span":{"line":4}}]},{"message":"broken","severity":"error","filename":"tool/b.mjs","labels":[]}]}', _repos, '/w');
      expect([for (final f in ox) '${f.file}:${f.line} ${f.rule}'], ['tool/a.mjs:4 eslint(no-unused-vars)', 'tool/b.mjs:0 syntax']);
      expect(readShellcheck('[{"file":"a.sh","line":2,"level":"warning","code":2046,"message":"Quote"}]', _repos, '/w').single.rule, 'SC2046');
    });

    test("cppcheck: not what it couldn't read, and not Flutter's runner", () {
      const text = '<?xml version="1.0"?>\n<results version="2">\n<errors>\n'
          '<error id="uninitvar" severity="error" msg="Uninitialized variable: &apos;x&apos;" verbose="…"><location file="native/a.c" line="5" column="1"/></error>\n'
          '<error id="unknownMacro" severity="error" msg="m"><location file="native/a.c" line="6" column="1"/></error>\n'
          '<error id="x" severity="warning" msg="m"><location file="windows/runner/utils.cpp" line="6" column="1"/></error>\n'
          '<error id="checkersReport" severity="information" msg="m"/>\n</errors></results>';
      final found = readCppcheck(text, _repos, '/w');
      expect('${found.single.file}:${found.single.line} ${found.single.rule} ${found.single.says}', "native/a.c:5 uninitvar Uninitialized variable: 'x'");
      expect(() => readCppcheck('', _repos, '/w'), throwsFormatException);
    });

    test("cppcheck: a memory error leaves the machine as a count, with nothing of what or where", () {
      String error(String id, String severity, String file, int line) => '<error id="$id" severity="$severity" msg="about $id" verbose="more of $id"><location file="$file" line="$line" column="1" info="$id here"/></error>\n';
      final cut = cutCppcheck(
        '<results version="2"><errors>\n'
        '${error('arrayIndexOutOfBounds', 'error', 'relay/buffer.c', 1204)}'
        '${error('negativeIndex', 'warning', 'relay/buffer.c', 1377)}'
        // A rule nobody here has looked at.
        '${error('brandNewRule', 'portability', 'native/new.cpp', 7)}'
        '${error('shiftTooManyBitsSigned', 'portability', 'native/shift.c', 79)}'
        '${error('passedByValue', 'performance', 'native/slow.cpp', 3)}'
        '</errors></results>',
        _repos,
        '/w',
      );
      expect(cut['memory'], {'uplink-relay': 2, 'Uplink': 1});
      expect([for (final f in cut['findings'] as List) (f as Map)['rule']], ['shiftTooManyBitsSigned', 'passedByValue']);
      for (final word in ['buffer', 'new.cpp', 'arrayIndex', 'negativeIndex', 'brandNew', '1204', '1377', 'verbose']) {
        expect(jsonEncode(cut), isNot(contains(word)));
      }
    });

    test('unformatted files, a line each, and once', () {
      expect([for (final f in readUnformatted('/w/native/p2p/src/vpn.rs\n/w/native/p2p/src/vpn.rs\n\n', 'rustfmt', _repos, '/w')) f.file], ['native/p2p/src/vpn.rs']);
    });

    test('functions, from dart_code_linter and lizard', () {
      final dart = readDartFunctions('[{"path":"lib/a.dart","functions":{"A.b":{"line":10,"end":30,"ways":5}}},{"path":"test/a_test.dart","functions":{"main":{"line":1,"end":900,"ways":1}}}]', _repos).single;
      expect((dart.name, dart.line, dart.lines, dart.ways), ('A.b', 10, 21, 5));
      const csv = '20,7,99,2,25,"f( a , b )@10-34@./sidecar/a/m.go","./sidecar/a/m.go","f","f( a , ""b"" )",10,34\n';
      final go = readLizard(csv, _repos, '/w').single;
      expect((go.file, go.name, go.line, go.lines, go.ways), ('sidecar/a/m.go', 'f', 10, 25, 7));
      expect(csvRow('a,"b, ""c""",'), ['a', 'b, "c"', '']);
    });

    test('unused names: nothing at all is an answer', () {
      expect(readUnusedNames('', '/w'), isEmpty);
      final found = readUnusedNames('⠙ Checking…\n{"unusedCode":[{"path":"lib/a.dart","issues":[{"declarationType":"function","declarationName":"old","line":3,"column":1}]}]}', '/w');
      expect(found.keys, ['lib/a.dart|function|old']);
    });
  });

  test('copied lines: each line once however many copies it has, and not the files kept the same', () {
    expect(
      copiedLines([
        Copy(10, 'a.dart', 1, 10, 'b.dart', 5, 14),
        Copy(10, 'a.dart', 6, 15, 'c.dart', 1, 10),
        Copy(3, 'a.dart', 2, 4, 'd.dart', 1, 3),
      ]),
      {'a.dart': 15, 'b.dart': 10, 'c.dart': 10, 'd.dart': 3},
    );
    String copy(String a, String b) => jsonEncode({
          'duplicates': [
            {
              'lines': 40,
              'firstFile': {'name': a, 'start': 1, 'end': 40},
              'secondFile': {'name': b, 'start': 1, 'end': 40},
            },
          ],
        });
    const known = {'sidecar/slack/guard.go', 'sidecar/signal/guard.go', 'sidecar/slack/main.go', 'sidecar/signal/main.go'};
    expect(readCopies(copy('/w/sidecar/slack/guard.go', '/w/sidecar/signal/guard.go'), '/w', known), isEmpty);
    expect(readCopies(copy('/w/sidecar/slack/main.go', '/w/sidecar/signal/main.go'), '/w', known), hasLength(1));
    // Given files one by one, jscpd names them without their folders: not read, rather than counted to the wrong part.
    expect(() => readCopies(copy('main.go', 'main.go'), '/w', known), throwsFormatException);
  });

  test('what only tests import, or nothing, is unused; a program is started and both halves of a split are used', () {
    final sources = {
      'lib/main.dart': "import 'a.dart';\nimport 'package:app/b.dart' show B;\nvoid main() {}\n",
      'lib/a.dart': "import 'net_io.dart' if (dart.library.js_interop) 'net_web.dart';\nexport 'package:kit/kit.dart';\n",
      'lib/b.dart': "part 'b.part.dart';\n",
      'lib/b.part.dart': "part of 'b.dart';\n",
      'lib/net_io.dart': '',
      'lib/net_web.dart': '',
      'lib/lost.dart': "import 'a.dart';\n",
      'lib/tested.dart': '',
      'test/tested_test.dart': "import 'package:app/tested.dart';\nvoid main() {}\n",
      'packages/kit/lib/kit.dart': '',
      'packages/uplink_icons/lib/spare.dart': '',
    };
    final files = DartFiles.read(sources, {'app': '', 'kit': 'packages/kit'});
    expect(files.halves, {'lib/net_io.dart', 'lib/net_web.dart'});
    expect({for (final f in readUnusedFiles(sources, files, _repos)) f.file: f.rule}, {'lib/lost.dart': 'nothing imports it', 'lib/tested.dart': 'only tests import it'});
  });

  test('a phrase missing in two languages is two translations', () {
    final found = readWords({
      'en': {'hi': 'Hi', 'bye': 'Bye'},
      'de': {'hi': 'Hallo'},
      'fr': {'hi': 'Salut'},
      'ja': {'hi': 'こんにちは', 'bye': 'さようなら'},
    });
    expect((found.single.says, found.single.count, found.single.rule), ('Bye', 2, 'de fr'));
  });

  test('silenced warnings, one for each rule, in each language', () {
    List<String> rules(String text, [String file = 'lib/a.dart']) => [for (final f in readSilenced(text, file, _repos)) '${f.line} ${f.rule}'];
    expect(rules('x();\n// ignore: unused_element, avoid_print - a reason\n'), ['2 unused_element', '2 avoid_print']);
    expect(rules('// ignore_for_file: deprecated_member_use\n'), ['1 deprecated_member_use']);
    expect(rules('#[allow(dead_code)]\n', 'native/a.rs'), ['1 allow(dead_code)']);
    expect(rules('// eslint-disable-next-line no-console\n', 'tool/a.mjs'), ['1 eslint-disable-next-line no-console']);
    expect(rules('// we ignore what is old\n'), isEmpty);
  });

  test('TODOs in comments, not in strings of capitals', () {
    expect([for (final f in readTodos('a();\n// TODO(x): mend it\nconst XXXL = 1;\n', 'lib/a.dart', _repos)) '${f.line} ${f.rule} ${f.says}'], ['2 TODO mend it']);
  });

  group('the bar', () {
    test('is the fewest there have been: more is worse until put right, fewer lowers it', () {
      final first = hold({'Uplink': {'warnings': 10, 'long': 5}}, {});
      expect(first.bar, {'Uplink': {'warnings': 10}}, reason: 'the first run sets it, and long functions are not held to one');
      expect(first.worse, isEmpty);

      final more = hold({'Uplink': {'warnings': 12}}, first.bar);
      expect((more.worse.single.now, more.worse.single.bar), (12, 10));
      expect(more.bar, first.bar);
      expect(hold({'Uplink': {'warnings': 12}}, more.bar).worse, hasLength(1), reason: 'still red the next time');

      final fewer = hold({'Uplink': {'warnings': 8}}, more.bar);
      expect(fewer.worse, isEmpty);
      expect(hold({'Uplink': {'warnings': 9}}, fewer.bar).worse, hasLength(1));
    });

    test('stays where it was for what was not measured, and begins again when asked', () {
      const bar = {'Uplink': {'warnings': 3, 'words': 0}};
      final held = hold({'Uplink': {'words': 0}}, bar);
      expect(held.bar, bar);
      expect(held.worse, isEmpty);
      expect(hold({'Uplink': {'warnings': 30}}, bar, afresh: true).bar['Uplink'], {'warnings': 30, 'words': 0});
    });
  });

  test("what is new is told from what has moved", () {
    Finding f(int line, [String says = 'unused']) => Finding('warnings', 'Uplink', 'lib/a.dart', line: line, rule: 'r', says: says);
    final diff = compare([f(90), f(91), f(5, 'new')], [f(10), f(2, 'old')]);
    expect([for (final x in diff.added) '${x.line} ${x.says}'], ['91 unused', '5 new']);
    expect([for (final x in diff.gone) x.says], ['old']);
  });

  test("what a repository's badge says", () {
    final numbers = {
      'Uplink': {'warnings': 1166, 'words': 2},
      'uplink-relay': {'warnings': 1},
      'uplink-icons': <String, int>{'warnings': 0},
    };
    final fine = hold(numbers, {});
    expect(statusOf('Uplink', _report(numbers), fine), (state: 'passed', says: '1,166 warnings'));
    expect(statusOf('uplink-relay', _report(numbers), fine), (state: 'passed', says: '1 warning'));
    expect(noteOf(numbers['Uplink']!), '2 translations missing');
    expect(noteOf(numbers['uplink-relay']!), isEmpty);
    expect(statusOf('uplink-icons', _report(numbers), fine), (state: 'passed', says: 'no warnings'));
    expect(statusOf('uplink-icons', _report(numbers, lines: {'uplink-icons': 0}), fine), (state: 'unknown', says: 'no code to check'));

    final worse = hold(numbers, {'Uplink': {'warnings': 1166, 'words': 1}, 'uplink-relay': {'warnings': 5}});
    expect(statusOf('Uplink', _report(numbers), worse), (state: 'failed', says: '1 more translation missing'));
    expect(statusOf('uplink-relay', _report(numbers), worse).state, 'passed');

    // A tool that didn't run for it: unknown, unless what did run is already worse. What turns nothing red doesn't count.
    final part = _report(numbers, notMeasured: [(what: 'clippy', measures: {'warnings'}, repos: {'uplink-relay'}), (what: 'jscpd', measures: {'copied'}, repos: {'uplink-icons'})]);
    expect(statusOf('uplink-relay', part, fine), (state: 'unknown', says: 'not all measured'));
    expect(statusOf('uplink-icons', part, fine).state, 'passed');
  });

  group('the page', () {
    String page(Report now, {Map<String, dynamic>? before, bool afresh = false}) =>
        summary(now, before, hold(now.numbers, (before?['bar'] as Map?)?.map((k, v) => MapEntry(k as String, (v as Map).cast<String, int>())) ?? const {}, afresh: afresh), afresh: afresh, link: (file, line) => 'https://x/$file#L$line');
    final warning = Finding('warnings', 'Uplink', 'lib/a.dart', line: 4, rule: 'r', says: 'a | b', tool: 'dart');
    final before = {
      'run': 'https://example.com/0',
      'app': '0.13.61',
      'numbers': {
        'Uplink': {'warnings': 1, 'unused_names': 3},
      },
      'bar': {
        'Uplink': {'warnings': 1},
      },
      'findings': [warning.toJson(), Finding('warnings', 'Uplink', 'lib/old.dart', rule: 'r', says: 'mended').toJson()],
    };

    test('the first run has nothing to compare with', () {
      final said = page(_report({'Uplink': {'warnings': 1}}, findings: [warning]));
      expect(said, contains('Nothing is worse'));
      expect(said, contains('The first run'));
      expect(said, isNot(contains('🔺')));
      expect(said, contains(r'a \| b'), reason: 'a bar in what was said would end the cell');
    });

    test('then each number beside the last, and what is new', () {
      final said = page(_report({'Uplink': {'warnings': 2, 'unused_names': 1}}, findings: [warning, Finding('warnings', 'Uplink', 'lib/new.dart', rule: 'r', says: 'fresh', tool: 'dart')]), before: before);
      expect(said, contains('**Worse than it has been:** Uplink, 2 warnings (1 before)'));
      expect(said, contains('2 🔺1'));
      expect(said, contains('1 🟢2'));
      expect(said, contains('New since the last run: warnings (1)'));
      expect(said, contains('Gone since the last run (1)'));
    });

    test('memory errors in C are how many, and how many more', () {
      final now = _report({'Uplink': {'warnings': 3}}, findings: [warning], memory: {'Uplink': 2});
      final said = page(now, before: {...before, 'memory': {'Uplink': 1}});
      expect(said, contains('**Memory errors in the C code: 2** (Uplink 2 🔺1)'));
      expect(now.toJson()['memory'], {'Uplink': 2});
      expect(page(_report({'Uplink': {'warnings': 1}}, findings: [warning])), isNot(contains('Memory errors')));
    });

    test('a run made another way compares nothing', () {
      final said = page(_report({'Uplink': {'warnings': 9}}, findings: [warning]), before: before, afresh: true);
      expect(said, contains('nothing is compared'));
      expect(said, isNot(contains('New since')));
    });

    test('what was not measured is said, and is not zero', () {
      final said = page(_report({'Uplink': {'unused_names': 3}}, notMeasured: [(what: 'clippy in native/p2p', measures: {'warnings'}, repos: {'Uplink'})]), before: before);
      expect(said, contains('Not everything could be measured'));
      expect(said, contains('Not measured: clippy in native/p2p (warnings)'));
      expect(said, isNot(contains('Gone since')));
    });
  });

  test('a changed pin or tool is another recipe', () {
    expect(recipeOf('oxlint 1', ['a']), recipeOf('oxlint 1', ['a']));
    expect(recipeOf('oxlint 1', ['a']), isNot(recipeOf('oxlint 1', ['b'])));
    expect(recipeOf('oxlint 1', ['a']), isNot(recipeOf('oxlint 2', ['a'])));
  });
}
