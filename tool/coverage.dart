// Which lines of lib/ the unit tests run, for CI (tool/ci/messaging-tests.yml; Matt, 2026-12-11: "code quality reports,
// unit tests, e2e tests, and more"): the lcov file each share of the suite wrote (tool/test_status.dart --coverage)
// read as one, and what it came to written as a small JSON file and as the run's summary.
//
//     dart run tool/coverage.dart report a.info b.info --out coverage.json    the shares' files as one report
//         --was last.json       the last report, to say what changed since
//         --summary page.md     the report as a page, added to the end of that file (GITHUB_STEP_SUMMARY)
//         --outputs file        state=… and says=…, for the status file (GITHUB_OUTPUT)
//         --commit, --run       what was run, and the run's page
//     dart run tool/coverage.dart every test/ci_every_file_test.dart
//
// `every` writes a test that does nothing but import each file of lib/. Coverage knows only the files some test loaded,
// so a file no test goes near would be left out of the total instead of counting as none of it run; run with
// --coverage and given to `report` with the rest, it has every file in. The files only a browser can load (dart:js_interop
// and package:web) are in no run on a computer and are not counted; nor are the generated ones (*.g.dart), which are
// tables.
//
// On a Mac the same, for one file's tests:
//     flutter test --coverage --coverage-path=/tmp/a.info test/circle_keys_test.dart
//     dart run tool/coverage.dart report /tmp/a.info --out /tmp/a.json --summary /tmp/a.md
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

/// How many percentage points of the total the suite may lose between two runs before the check fails. Less than this
/// is a file moved, or a feature that came with a little less tested than the rest.
const mostLost = 1.0;

/// The fewest lines a file has to be named among the least covered.
const _fewest = 50;

/// How many files the page names in a list.
const _named = 25;

/// Lines run of lines that could be.
class Lines {
  const Lines(this.run, this.all);
  final int run, all;
  double get percent => all == 0 ? 100 : run * 100 / all;
  Lines operator +(Lines o) => Lines(run + o.run, all + o.all);
}

/// Each file's lines and how often each ran, from lcov files' [lines]: a line two of them have is run as often as both
/// say. Only lib/'s own files, and not the generated ones. Windows' separators read as this computer's.
Map<String, Map<int, int>> readLcov(Iterable<String> lines, [Map<String, Map<int, int>>? into]) {
  final files = into ?? <String, Map<int, int>>{};
  Map<int, int>? file;
  for (final line in lines) {
    if (line.startsWith('SF:')) {
      final said = line.substring(3).replaceAll(r'\', '/');
      final at = said.startsWith('lib/') ? 0 : said.indexOf('/lib/') + 1;
      final path = at == 0 && !said.startsWith('lib/') ? null : said.substring(at);
      file = path == null || path.endsWith('.g.dart') ? null : files.putIfAbsent(path, () => {});
    } else if (line.startsWith('DA:') && file != null) {
      final parts = line.substring(3).split(',');
      final n = int.parse(parts[0]), times = int.parse(parts[1]);
      file[n] = (file[n] ?? 0) + times;
    } else if (line == 'end_of_record') {
      file = null;
    }
  }
  return files;
}

/// The folder a file is counted in: its first under lib/, and under lib/ui, which is most of the app, the next one too.
String folderOf(String path) {
  final parts = path.split('/')..removeLast();
  return parts.take(parts.length > 1 && parts[1] == 'ui' ? 3 : 2).join('/');
}

/// What a run came to: each file's lines, by path.
class Report {
  Report(this.files);
  Report.of(Map<String, Map<int, int>> lcov)
      : files = {
          for (final path in lcov.keys.toList()..sort())
            if (lcov[path]!.isNotEmpty) path: Lines(lcov[path]!.values.where((n) => n > 0).length, lcov[path]!.length),
        };

  /// As [toJson] wrote it; null for anything else, so a last report that can't be read is only one there is none of.
  static Report? parse(String json) {
    try {
      final m = jsonDecode(json) as Map<String, Object?>;
      if (m['v'] != 1) return null;
      return Report({for (final f in m['files']! as List) (f as List)[0] as String: Lines(f[1] as int, f[2] as int)})
        ..commit = m['commit'] as String? ?? ''
        ..at = m['at'] as String? ?? '';
    } catch (_) {
      return null;
    }
  }

  final Map<String, Lines> files;
  String commit = '', at = '', version = '', run = '';

  Lines get total => files.values.fold(const Lines(0, 0), (a, b) => a + b);

  Map<String, Lines> get folders {
    final out = <String, Lines>{};
    for (final e in files.entries) {
      out.update(folderOf(e.key), (l) => l + e.value, ifAbsent: () => e.value);
    }
    return {for (final k in out.keys.toList()..sort()) k: out[k]!};
  }

  /// The files of [_fewest] lines or more, the least of them run first, and the longest of those alike.
  List<MapEntry<String, Lines>> get least => files.entries.where((e) => e.value.all >= _fewest).toList()
    ..sort((a, b) {
      final by = a.value.percent.compareTo(b.value.percent);
      return by != 0 ? by : b.value.all.compareTo(a.value.all);
    });

  /// Written a folder and a file to a line, so a change in git is the files whose lines changed.
  String toJson([Report? was]) {
    String row(MapEntry<String, Lines> e) => jsonEncode([e.key, e.value.run, e.value.all]);
    final head = {
      'v': 1, 'at': at, 'commit': commit, 'version': version, 'run': run, //
      'covered': total.run, 'lines': total.all, 'percent': _round(total.percent),
      if (was != null) 'was': {'at': was.at, 'commit': was.commit, 'covered': was.total.run, 'lines': was.total.all, 'percent': _round(was.total.percent)},
    };
    final words = jsonEncode(head);
    return '${words.substring(0, words.length - 1)},\n"folders": [\n${folders.entries.map(row).join(',\n')}],\n"files": [\n${files.entries.map(row).join(',\n')}]}\n';
  }

  /// `failed` where the total fell by more than [mostLost] since [was], and the few words its badge has.
  ({String state, String says}) status(Report? was) {
    final lost = was == null ? 0.0 : was.total.percent - total.percent;
    return (state: lost > mostLost ? 'failed' : 'passed', says: '${_percent(total.percent)}${lost > mostLost ? ', down ${lost.toStringAsFixed(1)}' : ''}');
  }

  /// The page a run shows: the total, each folder, the least covered files, and what changed since [was].
  String page(Report? was) {
    final out = StringBuffer('### Coverage: ${_percent(total.percent)} of lines\n\n');
    out.writeln('${_many(total.run)} of ${_many(total.all)} lines of lib/ ran, in ${files.length} files${was == null ? '; no earlier run to compare with' : ': ${_change(total, was.total)} since the last run (${was.commit.isEmpty ? was.at : was.commit}, ${_percent(was.total.percent)})'}.\n');

    final before = was?.folders;
    out.writeln('| Folder | Lines run | Of | |${was == null ? '' : ' Since the last |'}\n|---|---:|---:|---:|${was == null ? '' : '---:|'}');
    for (final e in folders.entries) {
      final b = before?[e.key];
      out.writeln('| ${e.key} | ${_many(e.value.run)} | ${_many(e.value.all)} | ${_percent(e.value.percent)} |${was == null ? '' : ' ${b == null ? 'new' : _change(e.value, b)} |'}');
    }

    if (was != null) {
      // Lines that ran and no longer do, or came and never did: what fell, by how many more lines go untested.
      final fell = [
        for (final e in files.entries)
          if (_missed(e.value) - _missed(was.files[e.key] ?? const Lines(0, 0)) case final more when more > 0) (path: e.key, more: more, now: e.value, was: was.files[e.key]),
      ]..sort((a, b) => b.more.compareTo(a.more));
      if (fell.isNotEmpty) {
        out.writeln('\n**More lines untested than the last run** (${fell.length} ${fell.length == 1 ? 'file' : 'files'})\n\n| File | More untested | Now | Before |\n|---|---:|---:|---:|');
        for (final f in fell.take(_named)) {
          out.writeln('| ${f.path} | ${_many(f.more)} | ${_percent(f.now.percent)} | ${f.was == null ? 'new' : _percent(f.was!.percent)} |');
        }
      }
    }

    out.writeln('\n**The least covered files** (of $_fewest lines or more)\n\n| File | Lines run | Of | |\n|---|---:|---:|---:|');
    for (final e in least.take(_named)) {
      out.writeln('| ${e.key} | ${_many(e.value.run)} | ${_many(e.value.all)} | ${_percent(e.value.percent)} |');
    }
    return out.toString();
  }
}

int _missed(Lines l) => l.all - l.run;
double _round(double p) => (p * 100).round() / 100;
String _percent(double p) => '${p.toStringAsFixed(1)}%';
String _many(int n) => '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
String _change(Lines now, Lines was) {
  final by = (now.percent - was.percent).toStringAsFixed(1);
  return by == '0.0' || by == '-0.0' ? 'the same' : (by.startsWith('-') ? by : '+$by');
}

/// The files of [package]'s lib/ a computer can load, of [all] (paths under lib/): every library (no `part of`) but
/// those that import the browser's own, themselves or by any file they import, in lib/ or in another package; and not
/// the generated ones. [read] gives a file's words by its package: address, null where there is none.
List<String> loadable(List<String> all, String? Function(String uri) read, {required String package}) {
  final directive = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]([^;]*);''', multiLine: true);
  final other = RegExp(r'''if\s*\(\s*dart\.library\.(\w+)\s*\)\s*['"]([^'"]+)['"]''');
  final importedBy = <String, Set<String>>{}, parts = <String>{}, browser = <String>{};
  final seen = <String>{}, next = [for (final path in all) 'package:$package/$path'];
  while (next.isNotEmpty) {
    final uri = next.removeLast();
    final words = seen.add(uri) ? read(uri) : null;
    if (words == null) continue;
    if (RegExp(r'^\s*part of\s', multiLine: true).hasMatch(words)) parts.add(uri);
    for (final m in directive.allMatches(words)) {
      // Of a conditional import, the file a computer takes: the first whose library it has, else the one named first.
      final taken = other.allMatches(m.group(2)!).where((o) => !RegExp(r'^(js|html|ui_web|nativewrappers)').hasMatch(o.group(1)!)).firstOrNull;
      final to = Uri.parse(uri).resolve(taken?.group(2) ?? m.group(1)!).toString();
      if (RegExp(r'^dart:(js|html|indexed_db|svg|ui_web|web_)').hasMatch(to)) browser.add(uri);
      if (!to.startsWith('package:')) continue;
      (importedBy[to] ??= {}).add(uri);
      next.add(to);
    }
  }
  // And whatever imports one of those, until there is no more.
  final look = [...browser];
  while (look.isNotEmpty) {
    for (final uri in importedBy[look.removeLast()] ?? const <String>{}) {
      if (browser.add(uri)) look.add(uri);
    }
  }
  return [
    for (final path in [...all]..sort())
      if (!path.endsWith('.g.dart') && !parts.contains('package:$package/$path') && !browser.contains('package:$package/$path')) path,
  ];
}

/// Reads a file by its package: address, from where [config] (.dart_tool/package_config.json, at [at]) says each
/// package is.
String? Function(String uri) packageReader(String config, Uri at) {
  final libs = {
    for (final p in (jsonDecode(config) as Map<String, Object?>)['packages']! as List)
      (p as Map)['name'] as String: at.resolve('${p['rootUri']}/').resolve('${p['packageUri'] ?? 'lib/'}'),
  };
  return (uri) {
    final parts = Uri.parse(uri).pathSegments;
    final lib = libs[parts.first];
    if (lib == null) return null;
    final file = File.fromUri(lib.resolve(parts.skip(1).join('/')));
    return file.existsSync() ? file.readAsStringSync() : null;
  };
}

/// A test that loads each of [files] and does nothing with it.
String everyFileTest(List<String> files, {required String package}) => '''
// Written by tool/coverage.dart in CI, so that coverage counts the files no test loads. Not kept in the repository.
// ignore_for_file: unused_import, library_prefixes
import 'package:flutter_test/flutter_test.dart';
${[for (final (i, f) in files.indexed) "import 'package:$package/$f' as f$i;"].join('\n')}

void main() => test('every file of lib/ loads', () {});
''';

Never _usage(String why) {
  stderr.writeln('$why\n\nUsage: dart run tool/coverage.dart report a.info… --out coverage.json [--was last.json] [--summary page.md] [--outputs file] [--commit sha] [--run url]\n'
      '       dart run tool/coverage.dart every test/ci_every_file_test.dart');
  exit(64);
}

void main(List<String> argv) {
  if (argv.length < 2) _usage('What to do, and to which files.');
  final pubspec = File('pubspec.yaml');
  if (!pubspec.existsSync()) _usage('Run it from the repository\'s root.');
  final about = pubspec.readAsStringSync();
  final package = RegExp(r'^name:\s*(\S+)', multiLine: true).firstMatch(about)!.group(1)!;
  if (argv.first == 'every') {
    final config = File('.dart_tool/package_config.json');
    final files = loadable([
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) f.path.substring('lib/'.length).replaceAll(r'\', '/'),
    ], packageReader(config.readAsStringSync(), config.absolute.uri), package: package);
    File(argv[1]).writeAsStringSync(everyFileTest(files, package: package));
    print('${argv[1]}: ${files.length} files of lib/');
    return;
  }
  if (argv.first != 'report') _usage('report or every.');
  final options = <String, String>{};
  final from = <String>[];
  for (var i = 1; i < argv.length; i++) {
    if (argv[i].startsWith('--')) {
      if (!const ['--out', '--was', '--summary', '--outputs', '--commit', '--run'].contains(argv[i])) _usage('What is ${argv[i]}?');
      if (i + 1 >= argv.length) _usage('${argv[i]} needs a value.');
      options[argv[i]] = argv[++i];
    } else {
      from.add(argv[i]);
    }
  }
  final out = options['--out'];
  if (out == null || from.isEmpty) _usage('report needs --out and the lcov files.');
  final lcov = <String, Map<int, int>>{};
  for (final f in from) {
    readLcov(File(f).readAsLinesSync(), lcov);
  }
  final report = Report.of(lcov)
    ..at = DateTime.now().toUtc().toIso8601String().replaceFirst(RegExp(r'\.\d+Z$'), 'Z')
    ..commit = options['--commit'] ?? ''
    ..run = options['--run'] ?? ''
    ..version = RegExp(r'^version:\s*([^\s+]+)', multiLine: true).firstMatch(about)?.group(1) ?? '';
  if (report.files.isEmpty) throw StateError('No line of lib/ in ${from.join(', ')}');
  final last = options['--was'] == null ? null : File(options['--was']!);
  final was = last != null && last.existsSync() ? Report.parse(last.readAsStringSync()) : null;
  File(out).writeAsStringSync(report.toJson(was));
  final status = report.status(was);
  if (options['--summary'] case final page?) File(page).writeAsStringSync(report.page(was), mode: FileMode.append);
  if (options['--outputs'] case final file?) File(file).writeAsStringSync('state=${status.state}\nsays=${status.says}\n', mode: FileMode.append);
  print('Coverage: ${status.says} of lines (${_many(report.total.run)} of ${_many(report.total.all)}), ${was == null ? 'no earlier run' : '${_change(report.total, was.total)} since ${was.commit}'}');
}
