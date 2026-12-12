// The tests' last results, for Settings › E2E & Unit Tests in developer mode (lib/ui/test_status_pane.dart; Matt,
// 2026-12-11: "as you're writing them I want to maintain a section in the app when developer is enabled that says "E2E &
// Unit Tests" and it shows the status of every test in segmented progress bars"). A phone or a Mac can't run them, so
// the app shows what this wrote last, bundled with the build:
//
//     dart run tool/test_status.dart unit                 the unit tests: every *_test.dart in test/ but the live ones
//     dart run tool/test_status.dart e2e                  the live suite: UPLINK_LIVE=1 flutter test test/live test/live_relays_test.dart -j 1
//     dart run tool/test_status.dart both                 the unit tests, then the live suite
//     dart run tool/test_status.dart unit --from run.jsonl   a saved `flutter test --machine` log read instead of running
//     dart run tool/test_status.dart unit --save run.jsonl   the run's machine log kept as well
//     dart run tool/test_status.dart unit -- test/a_test.dart test/b_test.dart   only these run, put in place of their last
//     dart run tool/test_status.dart unit --shard 2/8 --save a.jsonl   every eighth file from the third: one runner's share
//     dart run tool/test_status.dart unit --from a.jsonl --from b.jsonl   the shares' logs read as one run
//     dart run tool/test_status.dart unit --coverage a.info   the lines the run ran, as lcov has them (tool/coverage.dart)
//     dart run tool/test_status.dart unit --commit 99908a2a   the commit said to be run, where git here can't say it
//     dart run tool/test_status.dart unit --dirty              said to have been run with changes not committed
//
// Each suite's results go into assets/dev/test_status.json (--out for another file); a suite not run keeps its last
// results there, and a run of a few files (`-- paths`, a test just written or put right, or a --shard) keeps the rest
// of the suite's. A test that fails is written down, never a reason to stop: the file is written whatever the run found.
//
// CI runs it too (tool/ci/messaging-tests.yml, in the glyph repository where Uplink's Linux builds run), and publishes
// what it wrote for the app to fetch: the unit suite in shares across runners, each share's log read here as one run.
// The log named last has the last word on a file, so a file that failed and was run again is what its second run found.
//
// tool/ has no tests of the app's (its *_test.dart files draw pictures or reach real servers when told to), so the unit
// suite is test/ alone. test/live/ and the files in test/ that read UPLINK_LIVE (test/live_relays_test.dart,
// test/live_alpha_test.dart) are left out of it: each is skipped there, and is the live suite's, or writes in a real
// circle (live_alpha) and is run by hand. test/perf_live/ is the live suite again, measured (PERF_PROBE), and is left
// out as it is.
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Where the app reads it from (pubspec.yaml's assets).
const defaultOut = 'assets/dev/test_status.json';

/// The live suite's own paths, run one file at a time (`-j 1`) to keep the load on uplink-main's one core small
/// (test/live/README.md).
const e2ePaths = ['test/live', 'test/live_relays_test.dart'];

/// A failing test's first error, as much of it as the page shows: the file ships in every build, so it is kept short.
const _errorChars = 240;

/// One test's result as the file keeps it: `p` passed, `f` failed, `s` skipped.
enum Outcome {
  passed('p'),
  failed('f'),
  skipped('s');

  const Outcome(this.code);
  final String code;
}

/// One test as the run reported it.
class TestResult {
  TestResult(this.name, this.outcome, this.ms, [this.error]);
  final String name;
  final Outcome outcome;
  final int ms;

  /// A failing test's first error, its first line, short.
  final String? error;

  List<Object> toJson() => [name, outcome.code, ms, ?error];
}

/// One test file and its tests, in the order they ran.
class FileResult {
  FileResult(this.path) : area = areaOf(path);
  final String path;
  final String area;
  final tests = <TestResult>[];

  Map<String, Object> toJson() => {'path': path, 'area': area, 'tests': [for (final t in tests) t.toJson()]};
}

/// What a whole run came to.
class RunResult {
  RunResult(this.files, this.ms);
  final List<FileResult> files;

  /// From the run's start to its last event.
  final int ms;

  Iterable<TestResult> get _all => files.expand((f) => f.tests);
  int count(Outcome o) => _all.where((t) => t.outcome == o).length;
}

/// Reads `flutter test --machine`'s events a line at a time (the JSON reporter's protocol: suite, group, testStart,
/// error, testDone, done). Lines that are not an event (pub's output, the runner's `[{"event": …}]` notes) are passed
/// over. A test the run reports as hidden (a file's "loading …", setUpAll and tearDownAll) is left out unless it
/// failed: a file that does not compile fails in its "loading" test alone, and would otherwise look like a file with
/// no tests.
class MachineReader {
  MachineReader({required String root}) : _root = root.endsWith('/') ? root : '$root/';
  final String _root;

  final _suites = <int, String>{};
  final _tests = <int, ({int suite, String name, int start})>{};
  final _errors = <int, String>{};
  final _done = <int, TestResult>{};
  final _order = <int>[];
  int _last = 0;

  /// How many tests have finished, and how many of them failed, so far: for a running count.
  int finished = 0, failing = 0;

  void add(String line) {
    final s = line.trim();
    if (!s.startsWith('{')) return;
    final Object? decoded;
    try {
      decoded = jsonDecode(s);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, Object?>) return;
    final e = decoded;
    final time = (e['time'] as num?)?.toInt();
    if (time != null && time > _last) _last = time;
    switch (e['type']) {
      case 'suite':
        final suite = e['suite']! as Map<String, Object?>;
        _suites[(suite['id']! as num).toInt()] = _relative(suite['path'] as String? ?? '');
      case 'testStart':
        final test = e['test']! as Map<String, Object?>;
        final id = (test['id']! as num).toInt();
        _tests[id] = (suite: (test['suiteID']! as num).toInt(), name: _relative(test['name'] as String? ?? ''), start: time ?? 0);
        _order.add(id);
      case 'error':
        final id = (e['testID'] as num?)?.toInt();
        if (id != null && !_errors.containsKey(id)) _errors[id] = _short(e['error'] as String? ?? '');
      case 'testDone':
        final id = (e['testID']! as num).toInt();
        final test = _tests[id];
        if (test == null) return;
        final result = e['result'] as String? ?? 'error';
        final outcome = e['skipped'] == true ? Outcome.skipped : (result == 'success' ? Outcome.passed : Outcome.failed);
        if (e['hidden'] == true && outcome != Outcome.failed) {
          _order.remove(id);
          return;
        }
        _done[id] = TestResult(test.name, outcome, (time ?? test.start) - test.start, outcome == Outcome.failed ? (_errors[id] ?? result) : null);
        finished++;
        if (outcome == Outcome.failed) failing++;
    }
  }

  /// The run as it stands: each file with its tests, by path. A test that started and never finished (a run killed,
  /// a log cut short) failed.
  RunResult result() {
    final files = <String, FileResult>{};
    for (final id in _order) {
      final test = _tests[id]!;
      final path = _suites[test.suite] ?? '?';
      final done = _done[id] ?? TestResult(test.name, Outcome.failed, _last - test.start, _errors[id] ?? 'did not finish');
      files.putIfAbsent(path, () => FileResult(path)).tests.add(done);
    }
    return RunResult(files.values.toList()..sort((a, b) => a.path.compareTo(b.path)), _last);
  }

  /// [s] with the repository's own place taken off the front of its paths: the file says test/a_test.dart, never
  /// where the checkout happened to be.
  String _relative(String s) => s.replaceAll('file://$_root', '').replaceAll(_root, '');

  String _short(String error) {
    final line = _relative(error).split('\n').map((l) => l.trim()).firstWhere((l) => l.isNotEmpty, orElse: () => '');
    return line.length <= _errorChars ? line : '${line.substring(0, _errorChars - 1)}…';
  }
}

/// [lines] of a machine log read whole.
RunResult parseMachine(Iterable<String> lines, {required String root}) {
  final reader = MachineReader(root: root);
  lines.forEach(reader.add);
  return reader.result();
}

/// Several runs of one suite read as one: the shares of it that runners ran side by side (--shard), each file from
/// whichever run had it (the last named, where two did). As long as the longest of them took.
RunResult combine(List<RunResult> runs) {
  final byPath = {for (final r in runs) for (final f in r.files) f.path: f};
  return RunResult(byPath.values.toList()..sort((a, b) => a.path.compareTo(b.path)), runs.fold(0, (ms, r) => r.ms > ms ? r.ms : ms));
}

/// [paths] shared out [of] ways, and the share numbered [index] from 0: every [of]th path from the [index]th, so that
/// files named alike (a feature's several files) go to different runners.
List<String> shareOf(List<String> paths, int index, int of) => [
      for (var i = index; i < paths.length; i += of) paths[i],
    ];

/// The area a test file is counted under on the page: what it tests, read from its folder (test/plugins/…) or the
/// first words of its name, as the files are named (circle_…, relay_host_…, wallet_…). The live suite's files are
/// read the same way, so its areas line up with the unit tests' (circles_live_test.dart is circles). A name this
/// does not know is "app".
String areaOf(String path) {
  final parts = path.split('/');
  // A folder of its own under test/ (not the live suite's, which is a suite): the folder.
  if (parts.length > 2 && parts.first == 'test' && parts[1] != 'live') return _areaWords[parts[1]] ?? parts[1];
  final name = parts.last.replaceAll(RegExp(r'_test\.dart$'), '').replaceAll(RegExp(r'\.dart$'), '');
  final words = name.split('_');
  // live_relays_test.dart and the like: what follows "live".
  if (words.length > 1 && words.first == 'live') words.removeAt(0);
  if (words.length > 1) {
    final two = _areaWords['${words[0]}_${words[1]}'];
    if (two != null) return two;
  }
  return _areaWords[words.first] ?? 'app';
}

/// A file name's first word (or first two, joined by `_`, which come first) and the area it is counted under.
const _areaWords = <String, String>{
  // Calls: voice and video, in spaces and with friends.
  'call': 'calls', 'video': 'calls', 'voice': 'calls', 'recording': 'calls', 'camera': 'calls', 'flip': 'calls', 'audio': 'calls',
  'headset': 'calls', 'remote_call': 'calls', 'two_windows': 'calls', 'screen_sound': 'calls', 'linux_voice': 'calls',
  'stream': 'calls', 'fx': 'calls', 'auto_leveler': 'calls', 'soundboard': 'calls', 'changer': 'calls', 'stage': 'calls',
  'friend_calls': 'calls',
  // Circles and their spaces.
  'circle': 'circles', 'circles': 'circles', 'space': 'circles', 'hangout': 'circles', 'roster': 'circles', 'role': 'circles',
  'invite': 'circles', 'paid': 'circles', 'big': 'circles', 'rooms': 'circles', 'room': 'circles', 'open_space': 'circles',
  'slow': 'circles', 'blend': 'circles', 'flat_circle': 'circles', 'remote_relay': 'circles', 'alpha': 'circles',
  // Friends: finding, adding and vouching for people.
  'friend': 'friends', 'friends': 'friends', 'buddies': 'friends', 'vouches': 'friends', 'add': 'friends', 'strangers': 'friends',
  'blocking': 'friends', 'contacts': 'friends', 'person': 'friends', 'presence': 'friends', 'typing': 'friends', 'game': 'friends',
  'music': 'friends',
  // Messages: the list, a conversation, what is written in it.
  'inbox': 'messages', 'message': 'messages', 'thread': 'messages', 'composer': 'messages', 'compose': 'messages',
  'reactions': 'messages', 'edits': 'messages', 'mentions': 'messages', 'stickers': 'messages', 'emoji': 'messages',
  'emoticons': 'messages', 'effects': 'messages', 'poof': 'messages', 'bubble': 'messages', 'chat': 'messages',
  'conversation': 'messages', 'conversations': 'messages', 'read': 'messages', 'sent': 'messages', 'scheduled': 'messages',
  'snooze': 'messages', 'catch': 'messages', 'archive': 'messages', 'merged': 'messages', 'context': 'messages', 'dm': 'messages',
  'jump': 'messages', 'linked': 'messages', 'links': 'messages', 'link_opener': 'messages', 'paste': 'messages',
  'text_attachment': 'messages', 'text_select': 'messages', 'quick': 'messages', 'notify': 'messages', 'filter': 'messages',
  'group': 'messages', 'groups': 'messages', 'flat': 'messages', 'who': 'messages', 'ghost': 'messages', 'dock': 'messages',
  // Texts: SMS, MMS, RCS and Google Messages.
  'sms': 'texts', 'mms': 'texts', 'rcs': 'texts', 'texts': 'texts', 'number': 'texts', 'gm': 'texts', 'google': 'texts',
  'business': 'texts',
  // The network: relays, routes, Direct, LAN, LoRa, Tor and the VPN.
  'relay': 'net', 'relays': 'net', 'p2p': 'net', 'net': 'net', 'network': 'net', 'hub': 'net', 'lan': 'net', 'lora': 'net',
  'routes': 'net', 'official': 'net', 'tunnel': 'net', 'auto_relay': 'net', 'added': 'net', 'handover': 'net',
  'history': 'net', 'host': 'net', 'homes': 'net', 'home': 'net', 'shared': 'net', 'curl': 'net', 'link_relay': 'net',
  'fake': 'net', 'push': 'net', 'vpn': 'net', 'zone': 'net', 'ledger': 'net',
  // Files and Files spaces.
  'files': 'files', 'file': 'files', 'folder': 'files', 'deal': 'files', 'my_files': 'files', 'kept': 'files',
  'private': 'files', 'flac': 'files',
  'notes': 'notes',
  // Stardust, souls and the rewards paid in it; the wallet; the chain the live suite reads.
  'stardust': 'stardust', 'souls': 'stardust', 'referral': 'stardust', 'relay_rewards': 'stardust', 'signup_referral': 'stardust',
  'wallet': 'wallet', 'own_wallet': 'wallet', 'chain': 'chain',
  // You: the account, its devices, names and profile.
  'account': 'me', 'profile': 'me', 'me': 'me', 'identity': 'me', 'keys': 'me', 'recovery': 'me', 'sign': 'me', 'signup': 'me',
  'onboarding': 'me', 'username': 'me', 'verified': 'me', 'name': 'me', 'names': 'me', 'own': 'me', 'one': 'me', 'start': 'me',
  'cosmetics': 'me', 'badge': 'me', 'shader': 'me', 'word': 'me', 'words': 'me', 'directory': 'me', 'picture': 'me',
  'ion': 'me', 'move': 'me',
  // Security: sealing, the app's lock, what the relay is kept from.
  'abuse': 'security', 'report': 'security', 'safety': 'security', 'app_lock': 'security', 'argon2': 'security', 'ml': 'security',
  'post_quantum': 'security', 'forward': 'security', 'hide': 'security', 'ip': 'security', 'human': 'security',
  'source': 'security',
  // Plugins, packs, the Marketplace and the bridges.
  'plugin': 'plugins', 'plugins': 'plugins', 'pack': 'plugins', 'market': 'plugins', 'marketplace': 'plugins', 'shop': 'plugins',
  'resource': 'plugins', 'spotify': 'plugins', 'slack': 'plugins', 'discord': 'plugins', 'notion': 'plugins', 'bridged': 'plugins',
  'api': 'plugins', 'dev_plugins': 'plugins',
  // The Claude chat and the AI on the device.
  'claude': 'ai', 'qwen': 'ai', 'tldr': 'ai', 'summaries': 'ai',
  // The Mac, Windows and Linux app; the web.
  'desk': 'desktop', 'window': 'desktop', 'platform': 'desktop', 'launch': 'desktop', 'standalone': 'desktop',
  'web': 'web', 'site': 'web', 'docs': 'web',
  // The screens' own parts, the looks and the words.
  'settings': 'ui', 'screens': 'ui', 'rail': 'ui', 'nav': 'ui', 'look': 'ui', 'themes': 'ui', 'accent': 'ui', 'custom': 'ui',
  'mirrored': 'ui', 'l10n': 'ui', 'loading': 'ui', 'logo': 'ui', 'pixel': 'ui', 'overlay': 'ui', 'split': 'ui', 'aside': 'ui',
  'beside': 'ui', 'list': 'ui', 'swipe': 'ui', 'command': 'ui', 'text_scale': 'ui', 'sounds': 'ui', 'whats': 'ui', 'update': 'ui',
  'android': 'ui', 'perf': 'ui', 'performance': 'ui', 'pane': 'ui',
};

/// The app's version as pubspec.yaml has it, without the build number.
String pubspecVersion(String root) {
  final m = RegExp(r'^version:\s*([^\s+]+)', multiLine: true).firstMatch(File('$root/pubspec.yaml').readAsStringSync());
  return m?.group(1) ?? '';
}

/// What a suite's run is kept as: when it ran, the commit and the app's version it ran on, how long it took and what
/// came of it, then each file. [dirty]: run with changes not yet committed (another session's, often), said so.
Map<String, Object> suiteJson(RunResult run, {required DateTime at, required String commit, required bool dirty, required String version}) => {
      'at': at.toUtc().toIso8601String().replaceFirst(RegExp(r'\.\d+Z$'), 'Z'),
      'commit': commit,
      if (dirty) 'dirty': true,
      'version': version,
      'ms': run.ms,
      'passed': run.count(Outcome.passed),
      'failed': run.count(Outcome.failed),
      'skipped': run.count(Outcome.skipped),
      'files': [for (final f in run.files) f.toJson()],
    };

/// [last] (a suite as the file kept it) with [again]'s files in place of its own of the same path, and any new ones
/// added: a few files run again (`-- paths`) without the rest of the suite (Matt, 2026-12-11: "as you're writing them I
/// want to maintain a section"). When, the commit, the version and how long stay the last whole run's; the counts are
/// the files' as they now stand.
Map<String, Object> mergeFiles(Map<String, Object?> last, Map<String, Object> again) {
  final byPath = <String, Object?>{
    for (final f in (last['files'] as List?) ?? const []) (f as Map)['path'] as String: f,
    for (final f in again['files']! as List) (f as Map)['path'] as String: f,
  };
  final files = [for (final path in byPath.keys.toList()..sort()) byPath[path]!];
  int count(String code) => files.fold(0, (n, f) => n + (((f as Map)['tests'] as List).where((t) => (t as List)[1] == code).length));
  return {
    for (final e in last.entries)
      if (e.value != null && e.key != 'files') e.key: e.value!,
    'passed': count('p'),
    'failed': count('f'),
    'skipped': count('s'),
    'files': files,
  };
}

/// [old] (the file as it was, or null) with [suite]'s results in place of its last: the other suite's are kept.
/// Written a file to a line, so a change in git is the files whose tests changed.
String statusFile(Map<String, Object?>? old, String suite, Map<String, Object> results) {
  final suites = <String, Object?>{
    for (final s in const ['e2e', 'unit'])
      if (s == suite) s: results else if (old?[s] != null) s: old![s],
  };
  final out = StringBuffer('{"v": 1');
  for (final e in suites.entries) {
    final m = e.value! as Map<String, Object?>;
    out.write(',\n${jsonEncode(e.key)}: {');
    var first = true;
    for (final f in m.entries.where((f) => f.key != 'files')) {
      out.write('${first ? '' : ', '}${jsonEncode(f.key)}: ${jsonEncode(f.value)}');
      first = false;
    }
    out.write(', "files": [');
    final files = (m['files'] as List?) ?? const [];
    for (var i = 0; i < files.length; i++) {
      out.write('${i == 0 ? '' : ','}\n${jsonEncode(files[i])}');
    }
    out.write(']}');
  }
  out.write('}\n');
  return out.toString();
}

/// The unit suite's files: every *_test.dart in test/, but the live suite's folder, the one that measures it and the
/// files that read UPLINK_LIVE.
List<String> unitPaths(String root) {
  final out = <String>[];
  for (final f in Directory('$root/test').listSync(recursive: true).whereType<File>()) {
    final path = f.path.substring(root.length + 1);
    if (!path.endsWith('_test.dart') || path.startsWith('test/live/') || path.startsWith('test/perf_live/')) continue;
    if (f.readAsStringSync().contains('UPLINK_LIVE')) continue;
    out.add(path);
  }
  return out..sort();
}

String _git(String root, List<String> args) {
  final r = Process.runSync('git', args, workingDirectory: root);
  return r.exitCode == 0 ? (r.stdout as String).trim() : '';
}

/// Runs [paths] with `flutter test --machine` ([live]: the live suite, one file at a time, UPLINK_LIVE set), reading
/// its events as they come and saying how far it has got; the machine log kept at [save], and the lines of lib/ that
/// ran at [coverage] (lcov), where given.
Future<RunResult> run(String root, List<String> paths, {required bool live, String? save, String? coverage}) async {
  final reader = MachineReader(root: root);
  final args = ['test', '--machine', if (live) ...['-j', '1'], if (coverage != null) ...['--coverage', '--coverage-path=$coverage'], ...paths];
  stderr.writeln('${live ? 'UPLINK_LIVE=1 ' : ''}flutter ${args.take(live ? 4 : 2).join(' ')} (${paths.length} ${paths.length == 1 ? 'path' : 'paths'})');
  final process = await Process.start('flutter', args, workingDirectory: root, environment: live ? {'UPLINK_LIVE': '1'} : null);
  final log = save == null ? null : File(save).openWrite();
  final said = Stopwatch()..start();
  var last = 0;
  unawaited(process.stderr.transform(utf8.decoder).forEach(stderr.write));
  await for (final line in process.stdout.transform(utf8.decoder).transform(const LineSplitter())) {
    log?.writeln(line);
    reader.add(line);
    if (said.elapsedMilliseconds > 5000 && reader.finished != last) {
      said.reset();
      last = reader.finished;
      stderr.writeln('  ${reader.finished} done, ${reader.failing} failing');
    }
  }
  final code = await process.exitCode;
  await log?.close();
  final result = reader.result();
  if (result.files.isEmpty) throw StateError('flutter test ran no tests (exit code $code)');
  return result;
}

Never _usage(String why) {
  stderr.writeln('$why\n\nUsage: dart run tool/test_status.dart unit|e2e|both [--from machine.jsonl]… [--save machine.jsonl] '
      '[--out file.json] [--shard i/n] [--coverage file.info] [--commit sha] [--dirty] [-- paths…]');
  exit(64);
}

Future<void> main(List<String> argv) async {
  final root = Directory.current.path;
  final dash = argv.indexOf('--');
  final own = dash < 0 ? argv : argv.sublist(0, dash);
  final paths = dash < 0 ? <String>[] : argv.sublist(dash + 1);
  final options = <String, List<String>>{};
  final which = <String>[];
  var saidDirty = false;
  for (var i = 0; i < own.length; i++) {
    if (own[i] == '--dirty') {
      saidDirty = true;
    } else if (const ['--from', '--save', '--out', '--shard', '--coverage', '--commit'].contains(own[i])) {
      if (i + 1 >= own.length) _usage('${own[i]} needs a value.');
      (options[own[i]] ??= []).add(own[++i]);
    } else {
      which.add(own[i]);
    }
  }
  String? once(String name) {
    final given = options[name];
    if (given != null && given.length > 1) _usage('$name is said once.');
    return given?.single;
  }

  final from = options['--from'] ?? const <String>[], save = once('--save'), out = once('--out') ?? defaultOut, named = once('--commit'), coverage = once('--coverage');
  final shard = once('--shard') == null ? null : RegExp(r'^(\d+)/(\d+)$').firstMatch(once('--shard')!);
  if (once('--shard') != null && (shard == null || int.parse(shard[2]!) < 1 || int.parse(shard[1]!) >= int.parse(shard[2]!))) {
    _usage('--shard is i/n, i from 0 to n - 1.');
  }
  if (which.length != 1 || !const ['unit', 'e2e', 'both'].contains(which.single)) _usage('Which suite: unit, e2e or both.');
  final suites = which.single == 'both' ? ['unit', 'e2e'] : [which.single];
  if (suites.length > 1 && (from.isNotEmpty || save != null || coverage != null || paths.isNotEmpty || shard != null)) {
    _usage('--from, --save, --coverage, --shard and paths are for one suite at a time.');
  }
  if (!File('$root/pubspec.yaml').existsSync()) _usage('Run it from the repository\'s root.');
  // A run of some of the suite's files, which keeps the rest of its last results.
  final some = paths.isNotEmpty || shard != null;

  for (final suite in suites) {
    // What the run is of: read before it, as the tests run against what is checked out now. Without optional locks, so
    // as not to stand in the way of another session's git while this one reads. CI names the app's commit (--commit):
    // its checkout's own is the glyph repository's, which holds the app in messaging/.
    final commit = named ?? _git(root, ['rev-parse', '--short=8', 'HEAD']);
    final dirty = saidDirty || _git(root, ['--no-optional-locks', 'status', '--porcelain', '--untracked-files=no']).isNotEmpty;
    final RunResult result;
    final DateTime at;
    if (from.isNotEmpty) {
      final logs = [for (final f in from) File(f)];
      result = combine([for (final log in logs) parseMachine(log.readAsLinesSync(), root: root)]);
      // A log says how long from its start, not when: the time it was last written is when its run ended.
      final ended = logs.map((log) => log.lastModifiedSync()).reduce((a, b) => a.isAfter(b) ? a : b);
      at = ended.subtract(Duration(milliseconds: result.ms));
    } else {
      at = DateTime.now();
      final all = paths.isNotEmpty ? paths : (suite == 'e2e' ? e2ePaths : unitPaths(root));
      final mine = shard == null ? all : shareOf(all, int.parse(shard[1]!), int.parse(shard[2]!));
      result = await run(root, mine, live: suite == 'e2e', save: save, coverage: coverage);
    }
    final file = File(out.startsWith('/') ? out : '$root/$out');
    Map<String, Object?>? old;
    if (file.existsSync()) {
      try {
        old = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      } on FormatException {
        old = null;
      }
    }
    var results = suiteJson(result, at: at, commit: commit, dirty: dirty, version: pubspecVersion(root));
    final last = old?[suite];
    if (some && last is Map<String, Object?>) results = mergeFiles(last, results);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(statusFile(old, suite, results));
    final kb = (file.lengthSync() / 1024).toStringAsFixed(0);
    print('$suite: ${result.count(Outcome.passed)} passed, ${result.count(Outcome.failed)} failed, ${result.count(Outcome.skipped)} skipped, '
        'in ${result.files.length} files (${(result.ms / 60000).toStringAsFixed(1)} min); $out is $kb KB'
        '${some ? '; the suite now ${results['passed']} passed, ${results['failed']} failed' : ''}');
    for (final f in result.files) {
      for (final t in f.tests.where((t) => t.outcome == Outcome.failed)) {
        print('  failed: ${f.path}: ${t.name}');
      }
    }
  }
}
