import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../tool/coverage.dart' as tool;

/// tool/coverage.dart, which reads the lcov files of CI's shares of the unit suite as one (tool/ci/messaging-tests.yml;
/// Matt, 2026-12-11: "code quality reports, unit tests, e2e tests, and more"): small files of the kind flutter writes,
/// and what is said of them.
void main() {
  String lcov(Map<String, Map<int, int>> files) => [
        for (final f in files.entries) ...['SF:${f.key}', for (final l in f.value.entries) 'DA:${l.key},${l.value}', 'LF:${f.value.length}', 'LH:9', 'end_of_record'],
      ].join('\n');
  Map<int, int> lines(int run, int all) => {for (var i = 1; i <= all; i++) i: i <= run ? 1 : 0};
  tool.Report report(Map<String, Map<int, int>> files) => tool.Report.of(tool.readLcov(const LineSplitter().convert(lcov(files))));

  test('the shares read as one: a line run in any of them has run, however its path is written', () {
    final read = tool.readLcov(const LineSplitter().convert(lcov({
      'lib/a.dart': {1: 0, 2: 3, 3: 0},
      'lib/art/icons.g.dart': {1: 1},
      'packages/glacier/src/x.dart': {1: 1},
    })));
    tool.readLcov(const LineSplitter().convert(lcov({
      r'lib\a.dart': {1: 2, 2: 1, 3: 0, 4: 0},
      '/home/runner/work/glyph/glyph/messaging/lib/net/b.dart': {7: 1},
    })), read);
    expect(read, {
      'lib/a.dart': {1: 2, 2: 4, 3: 0, 4: 0},
      'lib/net/b.dart': {7: 1},
    }, reason: 'generated files and what is not lib/ left out');
    final r = tool.Report.of(read);
    expect([r.total.run, r.total.all], [3, 5]);
  });

  test('a folder under lib/ is one row, and under lib/ui each of its own', () {
    expect([for (final p in ['lib/main.dart', 'lib/net/p2p/node.dart', 'lib/ui/shell.dart', 'lib/ui/market/a.dart', 'lib/ui/market/b/c.dart']) tool.folderOf(p)],
        ['lib', 'lib/net', 'lib/ui', 'lib/ui/market', 'lib/ui/market']);
    final r = report({'lib/net/a.dart': lines(1, 2), 'lib/net/p2p/b.dart': lines(2, 2), 'lib/main.dart': lines(0, 4)});
    expect({for (final f in r.folders.entries) f.key: [f.value.run, f.value.all]}, {'lib': [0, 4], 'lib/net': [3, 4]});
  });

  test('written and read back, with what the last run was', () {
    final was = report({'lib/a.dart': lines(5, 10)})
      ..commit = '99908a2a'
      ..at = '2026-12-11T18:00:00Z';
    final now = report({'lib/a.dart': lines(1234, 2000)})
      ..commit = '6c86c521'
      ..at = '2026-12-12T02:00:00Z'
      ..version = '0.13.62'
      ..run = 'https://github.com/InfamousVague/glyph/actions/runs/1';
    final json = jsonDecode(now.toJson(was)) as Map<String, Object?>;
    expect([json['covered'], json['lines'], json['percent'], json['commit'], json['version']], [1234, 2000, 61.7, '6c86c521', '0.13.62']);
    expect(json['was'], {'at': '2026-12-11T18:00:00Z', 'commit': '99908a2a', 'covered': 5, 'lines': 10, 'percent': 50.0});
    expect(json['folders'], [['lib', 1234, 2000]]);
    final again = tool.Report.parse(now.toJson(was))!;
    expect([again.commit, again.at, again.total.run, again.total.all], ['6c86c521', '2026-12-12T02:00:00Z', 1234, 2000]);
    for (final bad in ['', '[]', '{"v": 2, "files": []}', '{"v": 1}', '<html>']) {
      expect(tool.Report.parse(bad), isNull, reason: bad);
    }
  });

  test('the page: the total and each folder with what changed, the files that fell, and the least covered', () {
    final was = report({'lib/net/a.dart': lines(80, 100), 'lib/ui/b.dart': lines(50, 100), 'lib/gone.dart': lines(9, 9)})..commit = '99908a2a';
    final now = report({'lib/net/a.dart': lines(70, 100), 'lib/ui/b.dart': lines(60, 100), 'lib/ui/market/new.dart': lines(0, 1000), 'lib/ui/small.dart': lines(0, 49)});
    final page = now.page(was);
    expect(page, startsWith('### Coverage: 10.4% of lines\n'));
    expect(page, contains('130 of 1,249 lines of lib/ ran, in 4 files: -56.1 since the last run (99908a2a, 66.5%).'));
    expect(page, contains('| lib/net | 70 | 100 | 70.0% | -10.0 |'));
    expect(page, contains('| lib/ui/market | 0 | 1,000 | 0.0% | new |'));
    expect(page, contains('| lib/net/a.dart | 10 | 70.0% | 80.0% |'));
    expect(page, contains('| lib/ui/market/new.dart | 1,000 | 0.0% | new |'));
    expect(page, isNot(contains('| lib/ui/b.dart | 10 |')), reason: 'it gained');
    expect([for (final f in now.least) f.key], ['lib/ui/market/new.dart', 'lib/ui/b.dart', 'lib/net/a.dart'], reason: 'least run first, and none of a few lines');
    final first = now.page(null);
    expect(first, contains('no earlier run to compare with'));
    expect(first, contains('| lib/net | 70 | 100 | 70.0% |\n'));
    expect(first, isNot(contains('More lines untested')));
  });

  test('the check fails only where the total fell by more than a point', () {
    final was = report({'lib/a.dart': lines(700, 1000)});
    expect(report({'lib/a.dart': lines(690, 1000)}).status(was), (state: 'passed', says: '69.0%'));
    expect(report({'lib/a.dart': lines(689, 1000)}).status(was), (state: 'failed', says: '68.9%, down 1.1'));
    expect(report({'lib/a.dart': lines(10, 1000)}).status(null), (state: 'passed', says: '1.0%'));
  });

  test('every file a computer can load: not the parts, the generated, nor what reaches the browser by any road', () {
    final files = {
      'package:app/main.dart': "import 'net/a.dart';\nimport 'web/browser_none.dart'\n    if (dart.library.js_interop) 'web/browser_web.dart';\n",
      'package:app/net/a.dart': "import 'package:app/net/b.dart';\npart 'a_part.dart';\n",
      'package:app/net/a_part.dart': "part of 'a.dart';\n",
      'package:app/net/b.dart': "import 'dart:io';\nimport 'a.dart';\nimport 'package:crypto/seal.dart' show seal;\n",
      'package:app/net/seal_web.dart': "import 'package:crypto/seal_web.dart';\n",
      'package:app/art/icons.g.dart': 'const x = 1;\n',
      'package:app/web/browser_none.dart': '',
      'package:app/web/browser_web.dart': "import 'dart:js_interop';\n",
      'package:app/web/a_ring.dart': "import 'ring.dart';\n",
      'package:app/web/ring.dart': "import 'a_ring.dart';\nexport 'browser_web.dart';\n",
      // Another package's, which a computer and a browser each take their own half of.
      'package:crypto/seal.dart': "export 'seal_web.dart' if (dart.library.io) 'seal_io.dart';\n",
      'package:crypto/seal_io.dart': "import 'dart:ffi';\n",
      'package:crypto/seal_web.dart': 'import "dart:js_interop_unsafe";\n',
    };
    final mine = [for (final uri in files.keys) if (uri.startsWith('package:app/')) uri.substring('package:app/'.length)];
    final can = tool.loadable(mine, (uri) => files[uri], package: 'app');
    expect(can, ['main.dart', 'net/a.dart', 'net/b.dart', 'web/browser_none.dart']);
    final test = tool.everyFileTest(can, package: 'app');
    expect(test, contains("import 'package:app/net/b.dart' as f2;"));
    expect(test, contains("test('every file of lib/ loads'"));
  });
}
