// Uplink's code quality report (Matt, 2026-12-11: "code quality reports, unit tests, e2e tests, and more"): reads what
// each language's own tools said, adds what can be read straight from the source, and says how it all stands beside
// the last run. Run by CI, tool/ci/messaging-quality.yml; docs/QUALITY.md says what each measure is and why.
//
//     dart tool/ci/quality_report.dart files js            the files of ours a tool is given (js, sh, c, code), or the
//                                                          folders (dart, and dart-code without the tests)
//     dart tool/ci/quality_report.dart cppcheck said.xml   what cppcheck said, its memory errors as counts alone
//     dart tool/ci/quality_report.dart report --raw raw --before latest.json --out out --summary summary.md
//     dart tool/ci/quality_report.dart gate --report out/quality/latest.json      ends with 1 where something got worse
//
// It needs nothing but the Dart SDK (no package of the app's), so it runs before any `pub get`. --root says where the
// code is (here, unsaid).
//
// WHAT A TOOL DIDN'T SAY IS NOT ZERO. A tool that failed to run leaves no file in --raw, or a file named like it with
// `.failed` after it: what it measures is then "not measured", a repository it covers is "unknown", and what it found
// last time is still what the next run is held to.
//
// MEMORY ERRORS IN THE C CODE ARE COUNTS ALONE ([isMemory]). The runs' pages, artifacts, logs and results can be read by
// anyone, and a read or a write out of bounds may be a way in to people's apps until a release has the fix. How many a
// repository has is said; not the file, the line, the rule or the words.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

/// Moved on by one when a measure is counted in another way (a threshold, a list below, a parser), so that the next run
/// starts its comparisons afresh instead of calling the difference better or worse. The pinned tools are part of it
/// too: [recipeOf].
const recipe = 3;

/// A function is tangled over this many ways through it (cyclomatic complexity), and long over this many lines.
const tangledOver = 40, longOver = 150;

/// A file is big over this many lines.
const bigOver = 1500;

/// A thing that is counted for each repository. Lower is better for all of them.
class Measure {
  const Measure(this.key, this.title, this.one, this.many, {this.gate = false, required this.says});

  final String key, title;

  /// What one and several are called: "1 warning", "12 warnings".
  final String one, many;

  /// Whether more of it than the bar turns a run red.
  final bool gate;

  final String says;

  String count(int n) => '${grouped(n)} ${n == 1 ? one : many}';
}

const measures = [
  Measure('warnings', 'Warnings', 'warning', 'warnings', gate: true, says: "What each language's own analyzer says: `dart analyze`, clippy, `go vet` and staticcheck, oxlint for JavaScript and TypeScript, cppcheck, shellcheck."),
  Measure('format', 'Unformatted', 'unformatted file', 'unformatted files', gate: true, says: 'Go and Rust files that gofmt and rustfmt would change. Dart is left out: it is laid out by hand here.'),
  Measure('words', 'Untranslated', 'translation missing', 'translations missing', gate: true, says: 'Phrases of `assets/l10n/app_en.arb` a language has no translation of, counted for each language. They are drawn in English.'),
  Measure('unused_files', 'Unused files', 'unused file', 'unused files', gate: true, says: 'Dart files nothing imports, or only tests.'),
  Measure('unused_names', 'Unused names', 'unused name', 'unused names', says: 'Public Dart names nothing refers to, tests included. The Glacier kit and the icons are left out: they are for other apps too.'),
  Measure('test_names', 'Only tests use', 'name only tests use', 'names only tests use', says: 'Public Dart names that only tests refer to.'),
  Measure('copied', 'Copied lines', 'copied line', 'copied lines', says: 'Lines in a block of eight or more that is somewhere else too, tests and generated code aside.'),
  Measure('tangled', 'Tangled', 'tangled function', 'tangled functions', says: 'Functions with more than $tangledOver ways through them (cyclomatic complexity).'),
  Measure('long', 'Long', 'long function', 'long functions', says: 'Functions of more than $longOver lines.'),
  Measure('big', 'Big files', 'big file', 'big files', says: 'Files of more than ${bigOver ~/ 1000},${bigOver % 1000} lines.'),
  Measure('silenced', 'Silenced', 'silenced warning', 'silenced warnings', says: 'Comments that turn an analyzer off for a line or a file, outside the tests.'),
  Measure('todos', 'TODOs', 'TODO', 'TODOs', says: 'TODO, FIXME, HACK and XXX in comments.'),
];

Measure measureOf(String key) => measures.firstWhere((m) => m.key == key);

/// Code in the repository that someone else wrote, or that a tool made: nothing here measures it.
final _notOurs = RegExp(
  r'(^|/)(third_party|vendor|node_modules|build|\.dart_tool)/'
  r'|^native/voicefx/(rnnoise|signalsmith)/'
  r'|^native/wireguardkit/'
  // The site's built bundles, and the libraries it serves as they come (tool/build-hero3d.mjs, tool/map-tiles.mjs, …).
  r'|^site/(calls3d|hero3d)\.js$|^site/map/(maplibre|pmtiles)|^site/(pair|sdk|docs)/'
  r'|(^|/)web/(argon2id|flutter_bootstrap)\.js$'
  r'|\.(g|freezed)\.dart$|\.d\.ts$'
  r'|(^|/)generated_plugin_registrant\.|GeneratedPluginRegistrant\.',
);

/// Flutter's own runners for the desk apps, as `flutter create` wrote them: their warnings are Flutter's, and the app
/// and its two small apps have the same ones.
final _flutterRunner = RegExp(r'(^|/)(windows|linux|macos|ios)/(runner|Runner|flutter|Flutter)/(win32_window|flutter_window|utils|my_application|resource|main)\.(cpp|cc|h)$');

final _test = RegExp(r'(^|/)(test|tests|integration_test|test_driver)/|_test\.(dart|go)$|\.test\.tsx?$|(^|/)tests\.rs$');

/// Documentation's examples and one-off artwork: read by people, or run once.
final _aside = RegExp(r'^(docs-src/(sdk|api|book-tech)|email|dataroom)/');

bool isOurs(String path) => !_notOurs.hasMatch(path);
bool isTest(String path) => _test.hasMatch(path);

/// Whether [path] is code that how long, how tangled and how copied are said of.
bool isMeasured(String path) => isOurs(path) && !isTest(path) && !_aside.hasMatch(path) && !_flutterRunner.hasMatch(path);

/// Files that are meant to be the same, and what holds them so: not counted as copied.
final keptTheSame = {
  RegExp(r'^sidecar/[a-z]+/(guard|seal)\.go$'): 'sidecar/tool/same.sh',
  RegExp(r'^(lib|relay/lib)/automod/automod(_lexicon)?\.dart$'): 'test/automod_test.dart',
};

/// Kits made for other apps as well: a name of theirs nothing here uses is not a name nothing uses.
final _kits = RegExp(r'^packages/(glacier|uplink_icons)/');

const _codeExtensions = {'dart', 'go', 'rs', 'js', 'mjs', 'cjs', 'ts', 'tsx', 'c', 'cc', 'cpp', 'h', 'swift', 'kt', 'java', 'sh', 'py'};
const _jsExtensions = {'js', 'mjs', 'cjs', 'ts', 'tsx'};
const _cExtensions = {'c', 'cc', 'cpp'};

String extensionOf(String path) {
  final name = path.split('/').last, dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1);
}

/// The files of ours each tool is given, so that what is ours is said once, here.
List<String> filesFor(String kind, List<String> all) => switch (kind) {
      'js' => [for (final f in all) if (_jsExtensions.contains(extensionOf(f)) && isOurs(f)) f],
      'sh' => [for (final f in all) if (extensionOf(f) == 'sh' && isOurs(f) && !_aside.hasMatch(f)) f],
      // The checks under tool/ are of one file with stand-ins for what it is built with.
      'c' => [for (final f in all) if (_cExtensions.contains(extensionOf(f)) && isOurs(f) && !f.startsWith('tool/') && !_flutterRunner.hasMatch(f)) f],
      'code' => [for (final f in all) if (_codeExtensions.contains(extensionOf(f)) && isMeasured(f)) f],
      // dart_code_linter is given folders. The parts of one are told apart by the packages in it.
      'dart' => {for (final f in all) if (extensionOf(f) == 'dart' && isOurs(f) && !_aside.hasMatch(f)) f.split('/').first}.toList(),
      'dart-code' => {for (final f in all) if (extensionOf(f) == 'dart' && isMeasured(f)) ?RegExp(r'^(?:.*?/)??(?:lib|bin|tool)(?=/)').stringMatch(f)}.toList(),
      _ => throw ArgumentError('No such files: $kind (js, sh, c, code, dart or dart-code)'),
    };

/// Which repository a file belongs to: the submodule whose folder holds it, else Uplink itself.
class Repos {
  Repos(this.folders);

  /// Read from [gitmodules], the file that says where each part is (docs/REPOS.md). Its name is the last of its URL.
  factory Repos.read(String gitmodules) {
    final folders = <String, String>{};
    String? path;
    for (final line in gitmodules.split('\n')) {
      final m = RegExp(r'^\s*(path|url)\s*=\s*(\S+)').firstMatch(line);
      if (m == null) continue;
      if (m[1] == 'path') {
        path = m[2];
      } else if (path != null) {
        folders[path] = m[2]!.split('/').last.replaceFirst(RegExp(r'\.git$'), '');
        path = null;
      }
    }
    return Repos(folders);
  }

  static const app = 'Uplink';

  final Map<String, String> folders;

  List<String> get names => [app, ...folders.values];

  String of(String file) {
    for (final e in folders.entries) {
      if (file.startsWith('${e.key}/')) return e.value;
    }
    return app;
  }
}

/// One thing a measure counted.
class Finding {
  Finding(this.measure, this.repo, this.file, {this.line = 0, this.rule = '', this.says = '', this.level = '', this.tool = '', this.count = 1});

  factory Finding.fromJson(Map<String, dynamic> j) => Finding(j['measure'] as String, j['repo'] as String, j['file'] as String,
      line: j['line'] as int? ?? 0, rule: j['rule'] as String? ?? '', says: j['says'] as String? ?? '', level: j['level'] as String? ?? '', tool: j['tool'] as String? ?? '', count: j['count'] as int? ?? 1);

  final String measure, repo, file, rule, says, level, tool;
  final int line;

  /// How many of the measure it stands for: a phrase missing in 27 languages is 27 translations.
  final int count;

  /// The same thing in another run, wherever in the file it has moved to.
  String get same => '$measure|$file|$rule|$says';

  Map<String, dynamic> toJson() => {
        'measure': measure,
        'repo': repo,
        'file': file,
        if (line > 0) 'line': line,
        if (rule.isNotEmpty) 'rule': rule,
        if (says.isNotEmpty) 'says': says,
        if (level.isNotEmpty) 'level': level,
        if (tool.isNotEmpty) 'tool': tool,
        if (count != 1) 'count': count,
      };
}

/// How long a function is and how many ways there are through it.
class Fn {
  Fn(this.repo, this.file, this.name, this.line, this.lines, this.ways);

  final String repo, file, name;
  final int line, lines, ways;

  Map<String, dynamic> toJson() => {'repo': repo, 'file': file, 'name': name, 'line': line, 'lines': lines, 'ways': ways};
}

/// The same lines in two places.
class Copy {
  Copy(this.lines, this.a, this.aFrom, this.aTo, this.b, this.bFrom, this.bTo);

  final int lines, aFrom, aTo, bFrom, bTo;
  final String a, b;

  Map<String, dynamic> toJson() => {'lines': lines, 'a': a, 'aFrom': aFrom, 'aTo': aTo, 'b': b, 'bFrom': bFrom, 'bTo': bTo};
}

// ---- What each tool said --------------------------------------------------------------------------------------------

/// [file] as it is in the repository, where a tool gave the whole path on the machine it ran on.
String relative(String file, String root) {
  var f = file.replaceAll('\\', '/');
  final whole = '${root.replaceAll('\\', '/')}/';
  if (f.startsWith(whole)) return f.substring(whole.length);
  // Another job's checkout, at the same place under its own folder.
  final at = f.indexOf('/messaging/');
  if (f.startsWith('/') && at >= 0) return f.substring(at + '/messaging/'.length);
  while (f.startsWith('./')) {
    f = f.substring(2);
  }
  return f;
}

/// `dart analyze --format=json`. [unresolved] are the packages whose `pub get` failed, and why: everything the analyzer
/// says inside one follows from that, so the package itself is the one warning.
List<Finding> readDartAnalyze(String text, Repos repos, String root, {Map<String, String> unresolved = const {}}) {
  final found = <Finding>[
    for (final e in unresolved.entries) Finding('warnings', repos.of('${e.key}/pubspec.yaml'), '${e.key}/pubspec.yaml', line: 1, rule: 'pub_get_fails', level: 'error', tool: 'dart', says: e.value),
  ];
  final said = jsonDecode(text) as Map<String, dynamic>;
  for (final d in (said['diagnostics'] as List).cast<Map<String, dynamic>>()) {
    final at = d['location'] as Map<String, dynamic>;
    final file = relative(at['file'] as String, root);
    if (!isOurs(file) || _aside.hasMatch(file)) continue;
    if (unresolved.keys.any((p) => file.startsWith('$p/'))) continue;
    found.add(Finding('warnings', repos.of(file), file,
        line: ((at['range'] as Map)['start'] as Map)['line'] as int, rule: d['code'] as String, level: (d['severity'] as String).toLowerCase(), tool: 'dart', says: d['problemMessage'] as String));
  }
  return found;
}

/// `cargo clippy --message-format=json`, of the crate in [folder]. The library is built for itself and for its tests,
/// and says everything twice.
List<Finding> readClippy(String text, String folder, Repos repos) {
  final found = <String, Finding>{};
  for (final line in const LineSplitter().convert(text)) {
    if (!line.startsWith('{')) continue;
    final j = jsonDecode(line) as Map<String, dynamic>;
    if (j['reason'] != 'compiler-message') continue;
    final m = j['message'] as Map<String, dynamic>;
    final code = (m['code'] as Map?)?['code'] as String?;
    final spans = [for (final s in m['spans'] as List) if ((s as Map)['is_primary'] == true) s];
    if (code == null || spans.isEmpty) continue;
    final file = '$folder/${spans.first['file_name']}';
    if (!isOurs(file)) continue;
    final f = Finding('warnings', repos.of(file), file, line: spans.first['line_start'] as int, rule: code, level: m['level'] as String, tool: 'clippy', says: m['message'] as String);
    found['${f.same}|${f.line}'] = f;
  }
  return [...found.values];
}

/// `cargo fmt -- --check -l` and `gofmt -l`: a file a line.
List<Finding> readUnformatted(String text, String tool, Repos repos, String root) => [
      for (final line in {...const LineSplitter().convert(text).map((l) => l.trim())})
        if (line.isNotEmpty && isOurs(relative(line, root)) && !_aside.hasMatch(relative(line, root)))
          Finding('format', repos.of(relative(line, root)), relative(line, root), rule: tool, tool: tool),
    ];

/// `go vet -json`: an object for each package, with the analyzers that found something, among lines that are neither.
List<Finding> readGoVet(String text, String folder, Repos repos, String root) {
  final found = <Finding>[];
  final objects = const LineSplitter().convert(text).where((l) => !l.startsWith('#') && !l.startsWith('go: ')).join('\n');
  for (final object in _objects(objects)) {
    for (final package in (jsonDecode(object) as Map<String, dynamic>).values) {
      for (final analyzer in (package as Map<String, dynamic>).entries) {
        if (analyzer.value is! List) throw FormatException('go vet could not read $folder: ${analyzer.value}');
        for (final d in (analyzer.value as List).cast<Map<String, dynamic>>()) {
          final at = RegExp(r'^(.*):(\d+):\d+$').firstMatch(d['posn'] as String);
          final file = relative(at?[1] ?? folder, root);
          found.add(Finding('warnings', repos.of(file), file, line: int.parse(at?[2] ?? '0'), rule: analyzer.key, level: 'warning', tool: 'go vet', says: d['message'] as String));
        }
      }
    }
  }
  return found;
}

/// The JSON objects of [text], which follow one another with nothing between them.
Iterable<String> _objects(String text) sync* {
  var depth = 0, from = 0, quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == r'\') {
        i++;
      } else if (c == '"') {
        quoted = false;
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == '{') {
      if (depth++ == 0) from = i;
    } else if (c == '}') {
      if (--depth == 0) yield text.substring(from, i + 1);
    }
  }
}

/// `staticcheck -f json`: an object a line.
List<Finding> readStaticcheck(String text, Repos repos, String root) => [
      for (final line in const LineSplitter().convert(text))
        if (line.startsWith('{'))
          if (jsonDecode(line) case final Map<String, dynamic> j)
            if (relative((j['location'] as Map)['file'] as String, root) case final file when isOurs(file))
              Finding('warnings', repos.of(file), file, line: (j['location'] as Map)['line'] as int, rule: j['code'] as String, level: 'warning', tool: 'staticcheck', says: (j['message'] as String).split('\n').first),
    ];

/// `oxlint -f json`.
List<Finding> readOxlint(String text, Repos repos, String root) => [
      for (final d in ((jsonDecode(text) as Map)['diagnostics'] as List).cast<Map<String, dynamic>>())
        if (relative(d['filename'] as String, root) case final file when isOurs(file))
          Finding('warnings', repos.of(file), file,
              line: (((d['labels'] as List?)?.firstOrNull as Map?)?['span'] as Map?)?['line'] as int? ?? 0, rule: d['code'] as String? ?? 'syntax', level: d['severity'] as String, tool: 'oxlint', says: d['message'] as String),
    ];

/// `cppcheck --xml`. What it says it could not read (a macro it doesn't know) is about cppcheck, not the code.
List<Finding> readCppcheck(String text, Repos repos, String root) {
  if (!text.contains('<results')) throw const FormatException('not what cppcheck writes');
  final found = <Finding>[];
  String attribute(String tag, String name) => _unescaped(RegExp(' $name="([^"]*)"').firstMatch(tag)?[1] ?? '');
  for (final m in RegExp(r'<error ([^>]*?)/?>(?:\s*<location ([^>]*)/>)?').allMatches(text)) {
    final id = attribute(' ${m[1]}', 'id'), severity = attribute(' ${m[1]}', 'severity');
    final file = relative(attribute(' ${m[2] ?? ''}', 'file'), root);
    if (file.isEmpty || severity == 'information' || id == 'unknownMacro' || !isOurs(file) || _flutterRunner.hasMatch(file)) continue;
    found.add(Finding('warnings', repos.of(file), file, line: int.parse(attribute(' ${m[2]}', 'line')), rule: id, level: severity, tool: 'cppcheck', says: attribute(' ${m[1]}', 'msg')));
  }
  return found;
}

/// What cppcheck says that has nothing to do with memory, beside all it says of speed: shown like any other warning.
const _notMemory = {'shiftTooManyBitsSigned', 'duplInheritedMember', 'assertWithSideEffect', 'assignmentInAssert', 'identicalConditionAfterEarlyExit', 'identicalInnerCondition', 'oppositeInnerCondition', 'incorrectLogicOperator', 'moduloAlwaysTrueFalse', 'suspiciousSemicolon'};

/// Whether [f] is, or could be, a memory error in C or C++: anything cppcheck says but what is known not to be one. A
/// rule nobody has looked at yet is kept back, not shown.
bool isMemory(Finding f) => f.tool == 'cppcheck' && f.level != 'performance' && !_notMemory.contains(f.rule);

/// What cppcheck said, as it may leave the machine it ran on: the warnings that aren't of memory, whole, and how many
/// that are each repository has.
Map<String, dynamic> cutCppcheck(String xml, Repos repos, String root) {
  final found = readCppcheck(xml, repos, root), memory = <String, int>{};
  for (final f in found.where(isMemory)) {
    memory.update(f.repo, (n) => n + 1, ifAbsent: () => 1);
  }
  return {'findings': [for (final f in found) if (!isMemory(f)) f.toJson()], 'memory': memory};
}

String _unescaped(String s) => s.replaceAll('&apos;', "'").replaceAll('&quot;', '"').replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&amp;', '&');

/// `shellcheck -f json`.
List<Finding> readShellcheck(String text, Repos repos, String root) => [
      for (final d in (jsonDecode(text) as List).cast<Map<String, dynamic>>())
        if (relative(d['file'] as String, root) case final file when isOurs(file))
          Finding('warnings', repos.of(file), file, line: d['line'] as int, rule: 'SC${d['code']}', level: d['level'] as String, tool: 'shellcheck', says: d['message'] as String),
    ];

/// dart_code_linter's functions, as the workflow cuts its report down: `[{path, functions: {name: {line, end, ways}}}]`.
List<Fn> readDartFunctions(String text, Repos repos) => [
      for (final f in (jsonDecode(text) as List).cast<Map<String, dynamic>>())
        if (f['path'] as String case final file when isMeasured(file))
          for (final e in (f['functions'] as Map<String, dynamic>).entries)
            if (e.value case final Map<String, dynamic> m) Fn(repos.of(file), file, e.key, m['line'] as int, (m['end'] as int) - (m['line'] as int) + 1, (m['ways'] as num).toInt()),
    ];

/// lizard's `--csv`: lines of code, ways through, tokens, parameters, length, where, file, name, its whole name, from, to.
List<Fn> readLizard(String text, Repos repos, String root) => [
      for (final line in const LineSplitter().convert(text))
        if (csvRow(line) case final row when row.length >= 11)
          if (relative(row[6], root) case final file when isMeasured(file) && extensionOf(file) != 'dart')
            Fn(repos.of(file), file, row[7], int.parse(row[9]), int.parse(row[10]) - int.parse(row[9]) + 1, int.parse(row[1])),
    ];

List<String> csvRow(String line) {
  final row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == '"') {
      if (quoted && i + 1 < line.length && line[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (c == ',' && !quoted) {
      row.add(cell.toString());
      cell.clear();
    } else {
      cell.write(c);
    }
  }
  return row..add(cell.toString());
}

/// jscpd's JSON report. [known] are the files there are: a name that is none of them is a path it has cut short, and the
/// copies would be counted to the wrong repository or to none.
List<Copy> readCopies(String text, String root, Set<String> known) {
  final copies = <Copy>[];
  for (final d in ((jsonDecode(text) as Map)['duplicates'] as List).cast<Map<String, dynamic>>()) {
    final a = d['firstFile'] as Map, b = d['secondFile'] as Map;
    final fileA = relative(a['name'] as String, root), fileB = relative(b['name'] as String, root);
    for (final f in [fileA, fileB]) {
      if (!known.contains(f)) throw FormatException('jscpd names a file that is not here: $f');
    }
    if (!isMeasured(fileA) || !isMeasured(fileB)) continue;
    if (keptTheSame.keys.any((k) => k.hasMatch(fileA) && k.hasMatch(fileB))) continue;
    copies.add(Copy(d['lines'] as int, fileA, a['start'] as int, a['end'] as int, fileB, b['start'] as int, b['end'] as int));
  }
  return copies..sort((x, y) => y.lines.compareTo(x.lines));
}

/// How many lines of each file are in a block that is somewhere else too, each line once however many copies it has.
Map<String, int> copiedLines(List<Copy> copies) {
  final spans = <String, List<(int, int)>>{};
  for (final c in copies) {
    spans.putIfAbsent(c.a, () => []).add((c.aFrom, c.aTo));
    spans.putIfAbsent(c.b, () => []).add((c.bFrom, c.bTo));
  }
  return spans.map((file, list) {
    list.sort((x, y) => x.$1.compareTo(y.$1));
    var lines = 0, done = 0;
    for (final (from, to) in list) {
      lines += math.max<int>(0, to - math.max<int>(from, done + 1) + 1);
      done = math.max(done, to);
    }
    return MapEntry(file, lines);
  });
}

/// dart_code_linter's `check-unused-code`: `file|name` and where it is.
Map<String, ({String file, int line, String kind, String name})> readUnusedNames(String text, String root) {
  final at = text.indexOf('{');
  if (at < 0) return const {};
  return {
    for (final f in (jsonDecode(text.substring(at)) as Map)['unusedCode'] as List)
      for (final i in ((f as Map)['issues'] as List).cast<Map<String, dynamic>>())
        if (relative(f['path'] as String, root) case final file) '$file|${i['declarationType']}|${i['declarationName']}': (file: file, line: i['line'] as int, kind: i['declarationType'] as String, name: i['declarationName'] as String),
  };
}

// ---- What can be read straight from the source -----------------------------------------------------------------------

/// Phrases with no translation, from the language files themselves. test/l10n_test.dart lets a language be up to 5%
/// behind, so that another session's new phrase doesn't hold a build up; here each one shows.
List<Finding> readWords(Map<String, Map<String, String>> byLanguage, {String folder = 'assets/l10n'}) {
  final english = byLanguage['en'] ?? const {};
  final found = <Finding>[];
  for (final e in english.entries) {
    final missing = [for (final l in byLanguage.entries) if (!l.value.containsKey(e.key)) l.key]..sort();
    if (missing.isEmpty) continue;
    final all = missing.length == byLanguage.length - 1;
    found.add(Finding('words', Repos.app, '$folder/app_en.arb', rule: all ? 'every language' : missing.join(' '), count: missing.length, says: e.value));
  }
  return found;
}

final _silences = RegExp(
  r'//\s*ignore(?:_for_file)?:\s*(\S[^\n]*)' // Dart
  r'|//\s*(nolint\S*|lint:ignore\s+\S+)' // Go
  r'|#!?\[(allow\([^)]*\))\]' // Rust
  r'|(?://|/\*)\s*((?:eslint|oxlint)-disable\S*[^\n*]*|@ts-(?:ignore|expect-error|nocheck))' // JavaScript, TypeScript
  r'|//\s*(NOLINT\S*|cppcheck-suppress\s+\S+)' // C, C++
  r'|@(Suppress\([^)]*\))' // Kotlin
  r'|//\s*(swiftlint:disable\S*\s+\S+)' // Swift
  r'|#\s*(shellcheck disable=\S+)', // shell
);
final _todos = RegExp(r'(?:^|[ \t])(?://|/\*|\*|#)[^\n]*?\b(TODO|FIXME|HACK|XXX)\b([^\n]*)', multiLine: true);

/// The comments in [text] that turn an analyzer off, one for each rule they name.
List<Finding> readSilenced(String text, String file, Repos repos) => [
      for (final m in _silences.allMatches(text))
        for (final rule in _rulesIn(List.generate(m.groupCount, (i) => m[i + 1]).nonNulls.first)) Finding('silenced', repos.of(file), file, line: _lineAt(text, m.start), rule: rule),
    ];

Iterable<String> _rulesIn(String said) {
  // Dart's are bare names, with sometimes a reason after them; the others name themselves.
  if (RegExp(r'^[a-z_, ]+($|[^a-z_, :(])').hasMatch(said) && !said.startsWith(RegExp('nolint|eslint|oxlint|allow'))) {
    return said.split(',').map((r) => r.trim().split(RegExp(r'[^a-z_0-9]')).first).where((r) => r.isNotEmpty);
  }
  return [said.trim()];
}

List<Finding> readTodos(String text, String file, Repos repos) => [
      for (final m in _todos.allMatches(text)) Finding('todos', repos.of(file), file, line: _lineAt(text, m.start), rule: m[1]!, says: m[2]!.replaceFirst(RegExp(r'^(\([^)]*\))?[\s:-]*'), '').trim()),
    ];

/// What each Dart file imports, exports or is in parts with. Read from the source rather than asked of
/// dart_code_linter, whose `check-unused-files` calls most of packages/uplink_notes unused (4.4.5, 2026-12-11).
class DartFiles {
  DartFiles._(this.importers, this.halves);

  /// [sources] by path, and the folder of each package by its name.
  factory DartFiles.read(Map<String, String> sources, Map<String, String> packages) {
    final importers = <String, Set<String>>{}, halves = <String>{};
    final directive = RegExp(r"""^\s*(?:import|export|part)\s+(?!of\b)((?:'[^']*'|"[^"]*"|\s|if|\([^)]*\))+)""", multiLine: true);
    final literal = RegExp(r"""['"]([^'"]+)['"]""");
    for (final e in sources.entries) {
      for (final d in directive.allMatches(e.value)) {
        // The conditions hold strings too, in their brackets: not files.
        final named = [for (final u in literal.allMatches(d[1]!.replaceAll(RegExp(r'\([^)]*\)'), ''))) resolve(e.key, u[1]!, packages)];
        for (final file in named.nonNulls) {
          importers.putIfAbsent(file, () => {}).add(e.key);
          if (named.length > 1) halves.add(file);
        }
      }
    }
    return DartFiles._(importers, halves);
  }

  /// The files that name each file.
  final Map<String, Set<String>> importers;

  /// The halves of a file split for the browser (`import 'a_io.dart' if (dart.library.js_interop) 'a_web.dart'`). The
  /// analyzer follows one, so what only the other is asked for looks unused.
  final Set<String> halves;

  /// The file [uri] means in [from], or null for a package from elsewhere or Dart's own.
  static String? resolve(String from, String uri, Map<String, String> packages) {
    if (uri.startsWith('dart:')) return null;
    if (uri.startsWith('package:')) {
      final slash = uri.indexOf('/');
      final folder = packages[uri.substring('package:'.length, slash)];
      return folder == null ? null : '${folder.isEmpty ? '' : '$folder/'}lib/${uri.substring(slash + 1)}';
    }
    return Uri.parse(from).resolve(uri).path;
  }
}

/// Dart files with nothing that imports them, or only tests. One with a `main` is started, not imported.
List<Finding> readUnusedFiles(Map<String, String> sources, DartFiles files, Repos repos) {
  final starts = RegExp(r'^(?:void |Future<void> |Future |FutureOr<void> )?main\(', multiLine: true);
  return [
    for (final e in sources.entries)
      if (isMeasured(e.key) && !_kits.hasMatch(e.key) && !starts.hasMatch(e.value))
        if (files.importers[e.key] ?? const <String>{} case final by when by.every(isTest))
          Finding('unused_files', repos.of(e.key), e.key, rule: by.isEmpty ? 'nothing imports it' : 'only tests import it'),
  ];
}

int _lineAt(String text, int at) => '\n'.allMatches(text.substring(0, at)).length + 1;

// ---- The report ------------------------------------------------------------------------------------------------------

/// What a run measured.
class Report {
  Report({required this.at, required this.run, required this.version, required this.recipe, required this.commits, required this.numbers, required this.lines, required this.findings, required this.functions, required this.files, required this.copies, required this.notMeasured, this.memory = const {}, this.bar = const {}});

  final String at, run, version, recipe;

  /// Each repository's commit, where it is known.
  final Map<String, String> commits;

  /// How many of each measure each repository has. Nothing under a measure that was not made there.
  final Map<String, Map<String, int>> numbers;

  /// Lines of code of ours, tests aside.
  final Map<String, int> lines;
  final List<Finding> findings;

  /// How many memory errors each repository's C code has ([isMemory]): among its warnings in [numbers], and nowhere in
  /// [findings].
  final Map<String, int> memory;
  final List<Fn> functions;
  final List<({String file, int lines})> files;
  final List<Copy> copies;

  /// The tools that did not run to the end, and the measures that are missing for it.
  final List<({String what, Set<String> measures, Set<String> repos})> notMeasured;

  /// What each repository is held to, for the measures that turn a run red: the fewest it has had.
  final Map<String, Map<String, int>> bar;

  Map<String, dynamic> toJson() => {
        'version': 1,
        'at': at,
        'run': run,
        'app': version,
        'recipe': recipe,
        'commits': commits,
        'numbers': numbers,
        'bar': bar,
        'lines': lines,
        'notMeasured': [for (final n in notMeasured) n.what],
        'memory': memory,
        'functions': [for (final f in functions) f.toJson()],
        'files': [for (final f in files) {'file': f.file, 'lines': f.lines}],
        'copies': [for (final c in copies) c.toJson()],
        'findings': [for (final f in findings) f.toJson()],
      };
}

/// What is worse than the bar, and the bar from now on.
class Held {
  Held(this.bar, this.worse);

  final Map<String, Map<String, int>> bar;
  final List<({String repo, Measure measure, int now, int bar})> worse;
}

/// Holds [now] to the bar: the fewest of each measure a repository has had. More than that is worse, and stays so until
/// it is put right, so a number can't creep up by being red once. Fewer moves the bar down. What was not measured
/// keeps its bar. [afresh] takes today's numbers as the bar: the first run, a measure made in another way, or someone
/// saying the new number is all right.
Held hold(Map<String, Map<String, int>> now, Map<String, Map<String, int>> before, {bool afresh = false}) {
  final bar = {for (final e in before.entries) e.key: {...e.value}};
  final worse = <({String repo, Measure measure, int now, int bar})>[];
  for (final repo in now.keys) {
    for (final m in measures.where((m) => m.gate)) {
      final n = now[repo]![m.key];
      if (n == null) continue;
      final was = bar[repo]?[m.key];
      if (was != null && n > was && !afresh) {
        worse.add((repo: repo, measure: m, now: n, bar: was));
      } else {
        bar.putIfAbsent(repo, () => {})[m.key] = n;
      }
    }
  }
  return Held(bar, worse);
}

/// The findings in [now] that were not in [before], and those of [before] that are gone.
({List<Finding> added, List<Finding> gone}) compare(List<Finding> now, List<Finding> before) {
  List<Finding> without(List<Finding> these, List<Finding> those) {
    final left = <String, int>{};
    for (final f in those) {
      left.update(f.same, (n) => n + 1, ifAbsent: () => 1);
    }
    return [
      for (final f in these)
        if ((left[f.same] ?? 0) > 0) ...() {
          left.update(f.same, (n) => n - 1);
          return const <Finding>[];
        }()
        else
          f,
    ];
  }

  return (added: without(now, before), gone: without(before, now));
}

/// What a repository's badge says: `{state, says}` (the state passed, failed or unknown).
({String state, String says}) statusOf(String repo, Report report, Held held) {
  final numbers = report.numbers[repo] ?? const {};
  final missing = report.notMeasured.any((n) => n.repos.contains(repo) && n.measures.any((m) => measureOf(m).gate));
  if (held.worse.where((w) => w.repo == repo).firstOrNull case final w?) return (state: 'failed', says: '${w.now - w.bar} more ${w.now - w.bar == 1 ? w.measure.one : w.measure.many}');
  if (missing) return (state: 'unknown', says: 'not all measured');
  if ((report.lines[repo] ?? 0) == 0) return (state: 'unknown', says: 'no code to check');
  final n = numbers['warnings'] ?? 0;
  return (state: 'passed', says: n == 0 ? 'no warnings' : measureOf('warnings').count(n));
}

/// The rest of what a repository is held to, for the page of results its badge leads to: "7 unformatted files, 29 unused
/// files". Nothing where there are none.
String noteOf(Map<String, int> numbers) => [
      for (final m in measures)
        if (m.gate && m.key != 'warnings' && (numbers[m.key] ?? 0) > 0) m.count(numbers[m.key]!),
    ].join(', ');

String grouped(int n) => n.toString().replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => ',');

/// The report as the run's page shows it. [link] makes a file and a line a link to read it at.
String summary(Report now, Map<String, dynamic>? before, Held held, {required bool afresh, required String Function(String file, int line) link}) {
  final b = StringBuffer();
  final was = (before?['numbers'] as Map?)?.map((k, v) => MapEntry(k as String, (v as Map).cast<String, int>())) ?? const <String, Map<String, int>>{};
  final comparing = before != null && !afresh;
  String cell(String text) => text.replaceAll('|', r'\|').replaceAll('\n', ' ');
  String short(String text, [int most = 140]) => text.length <= most ? text : '${text.substring(0, most - 1)}…';
  String at(String file, int line) => '[`$file${line > 0 ? ':$line' : ''}`](${link(file, line)})';
  String change(int n, int? w) => !comparing || w == null || w == n ? '' : n > w ? ' 🔺${grouped(n - w)}' : ' 🟢${grouped(w - n)}';

  final total = <String, int>{}, totalWas = <String, int>{};
  for (final m in measures) {
    for (final repo in now.numbers.keys) {
      if (now.numbers[repo]![m.key] case final n?) {
        total.update(m.key, (t) => t + n, ifAbsent: () => n);
        if (was[repo]?[m.key] case final w?) totalWas.update(m.key, (t) => t + w, ifAbsent: () => w);
      }
    }
  }

  b.writeln('# Code quality: Uplink ${now.version}\n');
  if (held.worse.isNotEmpty) {
    b.writeln('❌ **Worse than it has been:** ${[for (final w in held.worse) '${w.repo}, ${w.measure.count(w.now)} (${grouped(w.bar)} before)'].join('; ')}.\n');
  } else if (now.notMeasured.isNotEmpty) {
    b.writeln('❔ **Not everything could be measured**; nothing that was is worse.\n');
  } else {
    b.writeln('✅ **Nothing is worse than it has been.**\n');
  }
  if (before == null) {
    b.writeln('The first run: there is nothing to compare with yet. The next one is held to these numbers.\n');
  } else if (afresh) {
    b.writeln('Measured in another way than [the last run](${before['run']}), or told to start again: nothing is compared, and the next run is held to these numbers.\n');
  } else {
    b.writeln('Beside [the last run](${before['run']}), of ${before['app']}: 🔺 more than then, 🟢 fewer. Fewer is better everywhere.\n');
  }
  for (final n in now.notMeasured) {
    b.writeln('- Not measured: ${n.what} (${n.measures.map((m) => measureOf(m).title.toLowerCase()).join(', ')})');
  }
  if (now.notMeasured.isNotEmpty) b.writeln();

  // Only the measures that found something, so a column of noughts doesn't hide the rest.
  final shown = [for (final m in measures) if ((total[m.key] ?? 0) > 0 || (totalWas[m.key] ?? 0) > 0) m];
  b.writeln('| | Lines | ${shown.map((m) => m.gate ? '**${m.title}**' : m.title).join(' | ')} |');
  b.writeln('| --- | ---: | ${shown.map((_) => '---:').join(' | ')} |');
  for (final repo in now.numbers.keys) {
    b.writeln('| $repo | ${grouped(now.lines[repo] ?? 0)} | ${[
      for (final m in shown) switch (now.numbers[repo]![m.key]) { null => '?', 0 when was[repo]?[m.key] == null || was[repo]?[m.key] == 0 || !comparing => '·', final n => '${grouped(n)}${change(n, was[repo]?[m.key])}' },
    ].join(' | ')} |');
  }
  b.writeln('| **All** | **${grouped(now.lines.values.fold(0, (a, n) => a + n))}** | ${[for (final m in shown) '**${grouped(total[m.key] ?? 0)}**${change(total[m.key] ?? 0, totalWas[m.key])}'].join(' | ')} |\n');
  final none = [for (final m in measures) if (total[m.key] == 0 && !shown.contains(m)) m.title];
  if (none.isNotEmpty) b.writeln('None anywhere: ${none.join(', ')}.\n');
  b.writeln('More of a measure in **bold** than a repository has had turns a run red.\n');

  void list(String title, Iterable<String> rows, {int most = 30, String? note, bool open = false}) {
    final all = rows.toList();
    if (all.isEmpty) return;
    b.writeln('<details${open ? ' open' : ''}><summary><b>$title</b></summary>\n');
    if (note != null) b.writeln('$note\n');
    for (final r in all.take(most)) {
      b.writeln(r);
    }
    if (all.length > most) b.writeln('- and ${grouped(all.length - most)} more, in quality.json');
    b.writeln('\n</details>\n');
  }

  void table(String title, String head, Iterable<String> rows, {int most = 15, String? note, bool open = false}) {
    final all = rows.toList();
    if (all.isEmpty) return;
    b.writeln('<details${open ? ' open' : ''}><summary><b>$title</b></summary>\n');
    if (note != null) b.writeln('$note\n');
    b.writeln(head);
    b.writeln(head.replaceAll(RegExp(r'[^|]+'), ' --- '));
    for (final r in all.take(most)) {
      b.writeln(r);
    }
    b.writeln('\n</details>\n');
  }

  String said(Finding f) => '- ${at(f.file, f.line)} ${f.rule.isEmpty ? '' : '`${f.rule}` '}${cell(short(f.says))}';
  if (comparing) {
    final diff = compare(now.findings, [for (final f in (before['findings'] as List? ?? const [])) Finding.fromJson((f as Map).cast<String, dynamic>())]);
    // What a tool that didn't run had said last time isn't gone.
    final made = {for (final m in measures) if (!now.notMeasured.any((n) => n.measures.contains(m.key))) m.key};
    for (final m in measures) {
      final added = [for (final f in diff.added) if (f.measure == m.key) f];
      if (added.isNotEmpty) list('New since the last run: ${m.title.toLowerCase()} (${grouped(added.length)})', added.map(said), open: m.gate);
    }
    final gone = [for (final f in diff.gone) if (made.contains(f.measure)) f];
    if (gone.isNotEmpty) list('Gone since the last run (${grouped(gone.length)})', gone.map((f) => '- `${f.file}` ${f.rule.isEmpty ? '' : '`${f.rule}` '}${cell(short(f.says))}'));
  }

  List<Finding> of(String key) => [for (final f in now.findings) if (f.measure == key) f];

  final errors = [for (final f in of('warnings')) if (f.level == 'error') f];
  list('Errors (${errors.length})', errors.map(said), open: true, note: 'What an analyzer calls an error, not a warning.');

  if (now.memory.isNotEmpty) {
    final had = (before?['memory'] as Map?)?.cast<String, int>() ?? const <String, int>{};
    b.writeln('**Memory errors in the C code: ${grouped(now.memory.values.fold(0, (a, n) => a + n))}** (${[for (final e in now.memory.entries) '${e.key} ${grouped(e.value)}${change(e.value, had[e.key] ?? 0)}'].join(', ')}). Counted among the warnings, and only counted, since anyone can read this page: docs/QUALITY.md says how to see them on your own computer.\n');
  }

  final rules = <String, List<Finding>>{};
  for (final f in of('warnings')) {
    rules.putIfAbsent('${f.tool}|${f.rule}', () => []).add(f);
  }
  final byRule = rules.entries.toList()..sort((x, y) => y.value.length.compareTo(x.value.length));
  table('Warnings by rule (${rules.length} rules)', '| Tool | Rule | How many | The first |', byRule.map((e) => '| ${e.key.split('|').first} | `${e.key.split('|').last}` | ${e.value.length} | ${at(e.value.first.file, e.value.first.line)} ${cell(short(e.value.first.says, 100))} |'), most: 60, open: true);

  list('Unformatted files (${of('format').length})', of('format').map((f) => '- ${at(f.file, 0)} `${f.rule}`'));
  list('Phrases with a translation missing (${of('words').length})', of('words').map((f) => '- ${cell(short(f.says))} · ${f.rule}'), most: 60, note: 'Drawn in English until `assets/l10n` has them.');
  list('Files nothing imports, or only tests (${of('unused_files').length})', of('unused_files').map((f) => '- ${at(f.file, 0)} ${f.rule}'), most: 60);
  list('Public names nothing uses (${grouped(of('unused_names').length)})', of('unused_names').map((f) => '- ${at(f.file, f.line)} ${f.rule} `${f.says}`'), most: 60);
  list('Public names only tests use (${grouped(of('test_names').length)})', of('test_names').map((f) => '- ${at(f.file, f.line)} ${f.rule} `${f.says}`'), most: 60);

  final tangled = [...now.functions]..sort((x, y) => y.ways.compareTo(x.ways));
  final long = [...now.functions]..sort((x, y) => y.lines.compareTo(x.lines));
  String fn(Fn f) => '| ${at(f.file, f.line)} | `${cell(f.name)}` | ${grouped(f.ways)} | ${grouped(f.lines)} |';
  table('The most tangled functions', '| Where | Function | Ways through | Lines |', tangled.map(fn), open: true);
  table('The longest functions', '| Where | Function | Ways through | Lines |', long.map(fn), open: true);
  table('The biggest files', '| File | Lines |', now.files.map((f) => '| ${at(f.file, 0)} | ${grouped(f.lines)} |'));
  table('The same code in two places (${grouped(now.copies.length)} blocks)', '| Lines | Here | And here |', now.copies.map((c) => '| ${c.lines} | ${at(c.a, c.aFrom)} | ${at(c.b, c.bFrom)} |'), most: 25);

  final silenced = <String, List<Finding>>{};
  for (final f in of('silenced')) {
    silenced.putIfAbsent(f.rule, () => []).add(f);
  }
  final bySilenced = silenced.entries.toList()..sort((x, y) => y.value.length.compareTo(x.value.length));
  table('Silenced warnings by rule', '| Rule | How many | The first |', bySilenced.map((e) => '| `${cell(short(e.key, 80))}` | ${e.value.length} | ${at(e.value.first.file, e.value.first.line)} |'), most: 25);
  list('TODOs (${of('todos').length})', of('todos').map(said));

  b.writeln('<details><summary>What each measure is</summary>\n');
  for (final m in measures) {
    b.writeln('- **${m.title}**: ${m.says}');
  }
  b.writeln('\ndocs/QUALITY.md says more. Measured with ${now.recipe}.\n\n</details>');
  return b.toString();
}

/// The pinned tools ([tools], as the workflow names them) and [recipe], and what the pins' own files say: a run made
/// another way is not compared with this one.
String recipeOf(String tools, Iterable<String> pins) {
  var h = 0x811c9dc5;
  for (final byte in utf8.encode(pins.join('\n'))) {
    h = ((h ^ byte) * 0x01000193) & 0xffffffff;
  }
  return '$tools; recipe $recipe, pins ${h.toRadixString(16).padLeft(8, '0')}';
}

// ---- The command line ------------------------------------------------------------------------------------------------

Never _fail(String message) {
  stderr.writeln('x $message');
  exit(64);
}

void main(List<String> args) {
  String? flag(String name) {
    final at = args.indexOf('--$name');
    return at >= 0 && at + 1 < args.length ? args[at + 1] : null;
  }

  final root = Directory(flag('root') ?? '.').absolute.uri.toFilePath().replaceFirst(RegExp(r'[/\\]$'), '').replaceFirst(RegExp(r'/\.$'), '');
  switch (args.firstOrNull) {
    case 'files' when args.length > 1:
      stdout.write(filesFor(args[1], _tracked(root)).map((f) => '$f\n').join());
    case 'cppcheck' when args.length > 1:
      // Nothing of what it read is said where it can't be read: this is printed in a log anyone can open.
      try {
        stdout.writeln(jsonEncode(cutCppcheck(File(args[1]).readAsStringSync(), Repos.read(File('$root/.gitmodules').readAsStringSync()), root)));
      } on Object {
        _fail('cppcheck did not run to the end, or said something that can\'t be read.');
      }
    case 'report':
      _report(root, flag);
    case 'gate':
      final report = jsonDecode(File(flag('report') ?? _fail('--report, the report to read')).readAsStringSync()) as Map<String, dynamic>;
      final worse = (report['worse'] as List).cast<String>();
      if (worse.isEmpty) return stdout.writeln('ok nothing is worse than it has been');
      stderr.writeln('x Worse than it has been: ${worse.join('; ')}. What is new is on the run\'s page. Put it right, or, where the new number is meant, run the workflow by hand with "accept" on.');
      exitCode = 1;
    default:
      _fail('Usage: dart tool/ci/quality_report.dart files <js|sh|c|code|dart|dart-code> | cppcheck <file> | report --raw <folder> --out <folder> [--before <file>] [--summary <file>] [--run <url>] [--accept] | gate --report <file>');
  }
}

/// The files git has in [root], a submodule's among them where it is one.
List<String> _tracked(String root) {
  final said = Process.runSync('git', ['-C', root, 'ls-files', '-z', '--recurse-submodules'], stdoutEncoding: utf8);
  if (said.exitCode != 0) _fail('git ls-files: ${said.stderr}');
  return (said.stdout as String).split('\x00').where((f) => f.isNotEmpty).toList();
}

void _report(String root, String? Function(String) flag) {
  final raw = Directory(flag('raw') ?? _fail('--raw, the folder with what each tool said')), out = Directory(flag('out') ?? _fail('--out, the folder to write to'));
  final repos = Repos.read(File('$root/.gitmodules').readAsStringSync());
  final tracked = _tracked(root);
  final findings = <Finding>[], functions = <Fn>[], memory = <String, int>{};
  var copies = <Copy>[];
  final notMeasured = <({String what, Set<String> measures, Set<String> repos})>[];

  // The repositories with code of a kind: those a tool that didn't run leaves unknown.
  Set<String> having(Set<String> extensions, [String under = '']) => {for (final f in tracked) if (f.startsWith(under) && isOurs(f) && extensions.contains(extensionOf(f))) repos.of(f)};

  /// What [name] said, read with [read]. Nothing is taken from a tool that failed.
  void tool(String name, String what, Set<String> made, Set<String> of, void Function(String text) read) {
    final file = File('${raw.path}/$name');
    try {
      if (!file.existsSync() || File('${file.path}.failed').existsSync()) throw const FormatException('it did not run to the end');
      read(file.readAsStringSync());
    } on Object catch (e) {
      stderr.writeln('! $what: $e');
      notMeasured.add((what: what, measures: made, repos: of));
    }
  }

  final dart = having({'dart'});
  final unresolved = <String, String>{};
  if (File('${raw.path}/dart-unresolved.json') case final f when f.existsSync()) {
    for (final p in (jsonDecode(f.readAsStringSync()) as List).cast<Map<String, dynamic>>()) {
      unresolved[p['folder'] as String] = p['why'] as String;
    }
  }
  tool('dart-analyze.json', '`dart analyze`', {'warnings'}, dart, (t) => findings.addAll(readDartAnalyze(t, repos, root, unresolved: unresolved)));
  for (final crate in [for (final f in tracked) if (f.endsWith('Cargo.toml') && isOurs(f)) f.substring(0, f.length - '/Cargo.toml'.length)]) {
    final name = crate.replaceAll('/', '-');
    tool('clippy-$name.jsonl', 'clippy in $crate', {'warnings'}, {repos.of('$crate/Cargo.toml')}, (t) => findings.addAll(readClippy(t, crate, repos)));
    tool('rustfmt-$name.txt', 'rustfmt in $crate', {'format'}, {repos.of('$crate/Cargo.toml')}, (t) => findings.addAll(readUnformatted(t, 'rustfmt', repos, root)));
  }
  for (final module in [for (final f in tracked) if (f.endsWith('go.mod') && isOurs(f)) f.substring(0, f.length - '/go.mod'.length)]) {
    final name = module.replaceAll('/', '-');
    tool('govet-$name.txt', '`go vet` in $module', {'warnings'}, {repos.of('$module/go.mod')}, (t) => findings.addAll(readGoVet(t, module, repos, root)));
    tool('staticcheck-$name.jsonl', 'staticcheck in $module', {'warnings'}, {repos.of('$module/go.mod')}, (t) => findings.addAll(readStaticcheck(t, repos, root)));
  }
  tool('gofmt.txt', 'gofmt', {'format'}, having({'go'}), (t) => findings.addAll(readUnformatted(t, 'gofmt', repos, root)));
  tool('oxlint.json', 'oxlint', {'warnings'}, having(_jsExtensions), (t) => findings.addAll(readOxlint(t, repos, root)));
  tool('cppcheck.json', 'cppcheck', {'warnings'}, having(_cExtensions), (t) {
    final said = jsonDecode(t) as Map<String, dynamic>;
    memory.addAll((said['memory'] as Map).cast<String, int>());
    findings.addAll([for (final f in (said['findings'] as List).cast<Map<String, dynamic>>()) Finding.fromJson(f)]);
  });
  tool('shellcheck.json', 'shellcheck', {'warnings'}, having({'sh'}), (t) => findings.addAll(readShellcheck(t, repos, root)));
  tool('dart-functions.json', "dart_code_linter's metrics", {'tangled', 'long'}, dart, (t) => functions.addAll(readDartFunctions(t, repos)));
  tool('lizard.csv', 'lizard', {'tangled', 'long'}, having(_codeExtensions.difference({'dart', 'sh'})), (t) => functions.addAll(readLizard(t, repos, root)));
  tool('jscpd-report.json', 'jscpd', {'copied'}, having(_codeExtensions), (t) => copies = readCopies(t, root, tracked.toSet()));

  // Dart files and what each imports.
  final sources = {for (final f in tracked) if (extensionOf(f) == 'dart' && isOurs(f)) f: File('$root/$f').readAsStringSync()};
  final dartFiles = DartFiles.read(
    // Generated code imports too.
    {for (final f in tracked) if (extensionOf(f) == 'dart') f: sources[f] ?? File('$root/$f').readAsStringSync()},
    {
      for (final f in tracked)
        if (f.split('/').last == 'pubspec.yaml')
          if (RegExp(r'^name:\s*(\S+)', multiLine: true).firstMatch(File('$root/$f').readAsStringSync()) case final m?) m[1]!: f.contains('/') ? f.substring(0, f.lastIndexOf('/')) : '',
    },
  );
  findings.addAll(readUnusedFiles(sources, dartFiles, repos));

  // Names: what nothing refers to with the tests read too, and what nothing refers to without them. A package that
  // doesn't resolve refers to nothing the tool can see, so a word of its source counts as a use.
  final seen = {for (final e in sources.entries) if (unresolved.keys.any((p) => e.key.startsWith('$p/'))) ...RegExp(r'\w+').allMatches(e.value).map((m) => m[0]!)};
  bool counted(({String file, int line, String kind, String name}) n) => isMeasured(n.file) && !_kits.hasMatch(n.file) && !dartFiles.halves.contains(n.file) && !seen.contains(n.name.split('.').last) && !unresolved.keys.any((p) => n.file.startsWith('$p/'));
  tool('dart-unused-names.json', "dart_code_linter's unused names", {'unused_names', 'test_names'}, dart, (t) {
    final unused = readUnusedNames(t, root);
    for (final n in unused.values.where(counted)) {
      findings.add(Finding('unused_names', repos.of(n.file), n.file, line: n.line, rule: n.kind, says: n.name));
    }
    tool('dart-unused-names-app.json', "dart_code_linter's unused names, the tests aside", {'test_names'}, dart, (t) {
      for (final e in readUnusedNames(t, root).entries.where((e) => counted(e.value) && !unused.containsKey(e.key))) {
        findings.add(Finding('test_names', repos.of(e.value.file), e.value.file, line: e.value.line, rule: e.value.kind, says: e.value.name));
      }
    });
  });

  // The source itself.
  final lines = {for (final r in repos.names) r: 0};
  final files = <({String file, int lines})>[];
  for (final file in tracked) {
    if (!_codeExtensions.contains(extensionOf(file)) || !isMeasured(file)) continue;
    final text = utf8.decode(File('$root/$file').readAsBytesSync(), allowMalformed: true);
    final n = '\n'.allMatches(text).length;
    lines.update(repos.of(file), (t) => t + n);
    files.add((file: file, lines: n));
    if (n > bigOver) findings.add(Finding('big', repos.of(file), file, says: '${grouped(n)} lines'));
    findings
      ..addAll(readSilenced(text, file, repos))
      ..addAll(readTodos(text, file, repos));
  }
  files.sort((a, b) => b.lines.compareTo(a.lines));
  findings.addAll(readWords({
    for (final file in tracked)
      if (RegExp(r'^assets/l10n/app_(\w+)\.arb$').firstMatch(file) case final m?)
        m[1]!: {for (final e in (jsonDecode(File('$root/$file').readAsStringSync()) as Map<String, dynamic>).entries) if (!e.key.startsWith('@')) e.key: e.value as String},
  }));
  for (final f in functions) {
    if (f.ways > tangledOver) findings.add(Finding('tangled', f.repo, f.file, line: f.line, says: f.name));
    if (f.lines > longOver) findings.add(Finding('long', f.repo, f.file, line: f.line, says: f.name));
  }
  final copied = copiedLines(copies);

  final numbers = {
    for (final r in repos.names)
      r: {
        for (final m in measures)
          if (!notMeasured.any((n) => n.measures.contains(m.key) && n.repos.contains(r)))
            m.key: m.key == 'copied'
                ? copied.entries.where((e) => repos.of(e.key) == r).fold(0, (a, e) => a + e.value)
                : findings.where((f) => f.repo == r && f.measure == m.key).fold(m.key == 'warnings' ? memory[r] ?? 0 : 0, (a, f) => a + f.count),
      },
  };

  Map<String, dynamic>? before;
  if (flag('before') case final path? when File(path).existsSync()) before = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  String pin(String name) => File('$root/tool/ci/quality/$name').readAsStringSync();
  // The pinned ones' versions, as their own files say them.
  final pinned = [
    for (final m in [
      ...RegExp(r'(dart_code_linter): (\S+)').allMatches(pin('pubspec.yaml')),
      ...RegExp(r'"(jscpd|oxlint)": "([^"]+)"').allMatches(pin('package.json')),
      ...RegExp(r'^(lizard)==(\S+)', multiLine: true).allMatches(pin('requirements.txt')),
    ])
      '${m[1]} ${m[2]}',
  ];
  final made = recipeOf([?flag('tools'), ...pinned].join(', '), [for (final name in const ['pubspec.lock', 'package-lock.json', 'requirements.txt', 'oxlintrc.json']) pin(name)]);
  final afresh = before != null && (before['recipe'] != made || flag('accept') == 'true');
  final held = hold(numbers, (before?['bar'] as Map?)?.map((k, v) => MapEntry(k as String, (v as Map).cast<String, int>())) ?? const {}, afresh: afresh);

  final version = RegExp(r'^version:\s*([^\s+]+)', multiLine: true).firstMatch(File('$root/pubspec.yaml').readAsStringSync())?[1] ?? '';
  final now = Report(
    at: flag('at') ?? '${DateTime.now().toUtc().toIso8601String().split('.').first}Z',
    run: flag('run') ?? '',
    version: version,
    recipe: made,
    commits: _commits(root, repos, version),
    numbers: numbers,
    lines: lines,
    findings: findings,
    memory: memory,
    functions: ({...([...functions]..sort((x, y) => y.ways.compareTo(x.ways))).take(100), ...([...functions]..sort((x, y) => y.lines.compareTo(x.lines))).take(100)}).toList(),
    files: files.take(60).toList(),
    copies: copies,
    notMeasured: notMeasured,
    bar: held.bar,
  );

  // Where a file can be read at the commit that was measured: glyph's copy, or this repository's own.
  final repository = Platform.environment['GITHUB_REPOSITORY'], sha = Platform.environment['GITHUB_SHA'];
  final prefix = (Process.runSync('git', ['-C', root, 'rev-parse', '--show-prefix']).stdout as String).trim();
  String link(String file, int line) => repository == null || sha == null ? file : 'https://github.com/$repository/blob/$sha/$prefix$file${line > 0 ? '#L$line' : ''}';

  final page = summary(now, before, held, afresh: afresh, link: link);
  if (flag('summary') case final path?) File(path).writeAsStringSync(page, mode: FileMode.append);

  void write(String path, String text) => File('${out.path}/$path')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
  final worse = [for (final w in held.worse) '${w.repo}: ${w.measure.count(w.now)}, ${grouped(w.bar)} before'];
  write('quality/latest.json', '${jsonEncode({...now.toJson(), 'worse': worse})}\n');
  // The page again, where it can be read without signing in to GitHub, as a run's own can't.
  write('quality/README.md', '[The run](${now.run}), ${now.at.replaceFirst('T', ' ').replaceFirst(RegExp(r':\d\dZ$'), ' UTC')}\n\n$page');
  // A line for each run, for how a number has gone over time.
  final history = flag('history');
  final lined = history != null && File(history).existsSync() ? File(history).readAsStringSync() : '';
  write('quality/history.jsonl', '$lined${jsonEncode({'at': now.at, 'app': now.version, 'run': now.run, 'recipe': now.recipe, 'numbers': numbers, 'lines': lines})}\n');
  for (final repo in repos.names) {
    final s = statusOf(repo, now, held), note = noteOf(numbers[repo]!);
    write('status/$repo/quality.json', '${jsonEncode({'repo': repo, 'check': 'quality', 'state': s.state, 'says': s.says, if (note.isNotEmpty) 'note': note, 'commit': now.commits[repo] ?? '', 'at': now.at, 'run': now.run})}\n');
  }
  stdout.writeln('ok ${grouped(findings.length)} findings in ${repos.names.length} repositories${worse.isEmpty ? '' : '; worse: ${worse.join('; ')}'}');
}

/// Each repository's commit. Where the parts are submodules, git says. Where they are plain files (glyph's messaging/),
/// a folder is the same tree as the commit it was archived from, so the part's own history is asked which that is. The
/// app's is in glyph's message where the push put it there, else the public one its release tag is on. Nothing rather
/// than a guess.
Map<String, String> _commits(String root, Repos repos, String version) {
  String git(List<String> args, {String? at}) {
    final said = Process.runSync('git', ['-C', at ?? root, ...args], stdoutEncoding: utf8);
    return said.exitCode == 0 ? (said.stdout as String).trim() : '';
  }

  final commits = <String, String>{};
  final whole = git(['rev-parse', '--show-prefix']).isEmpty;
  commits[Repos.app] = whole
      ? git(['rev-parse', 'HEAD'])
      : RegExp(r'UplinkMessenger/Uplink@?\s*([0-9a-f]{7,40})').firstMatch(git(['log', '-1', '--format=%B']))?[1] ?? git(['ls-remote', 'https://github.com/UplinkMessenger/Uplink.git', 'refs/tags/v$version']).split(RegExp(r'\s')).first;
  final aside = Directory.systemTemp.createTempSync('parts');
  try {
    for (final e in repos.folders.entries) {
      final entry = git(['ls-tree', 'HEAD', e.key]).split(RegExp(r'\s+'));
      if (entry.length < 3) continue;
      if (entry[1] == 'commit') {
        commits[e.value] = entry[2];
        continue;
      }
      final part = '${aside.path}/${e.value}.git';
      // Its commits alone, no file: under a second.
      Process.runSync('git', ['clone', '-q', '--bare', '--filter=tree:0', 'https://github.com/UplinkMessenger/${e.value}.git', part], environment: {'GIT_TERMINAL_PROMPT': '0'});
      if (!Directory(part).existsSync()) continue;
      commits[e.value] = git(['log', '--format=%H %T'], at: part).split('\n').where((l) => l.endsWith(' ${entry[2]}')).firstOrNull?.split(' ').first ?? '';
    }
  } finally {
    aside.deleteSync(recursive: true);
  }
  return commits;
}
