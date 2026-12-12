/// The tests' last results, for Settings › E2E & Unit Tests in developer mode (lib/ui/test_status_pane.dart; Matt,
/// 2026-12-11: "as you're writing them I want to maintain a section in the app when developer is enabled that says "E2E &
/// Unit Tests" and it shows the status of every test in segmented progress bars"). A phone or a Mac can't run the tests,
/// so what is shown is the last run of each suite: the unit tests (test/) and the live end-to-end suite (test/live, on
/// Uplink's own relays and Monad's testnet), as tool/test_status.dart wrote them.
///
/// Two places have them: the file the build bundled (assets/dev/test_status.json), and CI's newest, which it publishes
/// on a branch of the glyph repository after each release and each day (tool/ci/messaging-tests.yml and messaging-e2e.yml; Matt, 2026-12-11:
/// "wire this to a CI so it keeps itself current and deploy when done"). Each suite is shown from whichever ran it last,
/// and says which.
///
/// What CI's file holds is read as anyone's: no bigger than [TestStatusStore.maxBytes], plain text, every field of the
/// shape the tool writes and within bounds, its words stripped of anything that isn't plain text, or none of it is
/// shown. Test names, file paths and areas are data, never translated.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../platform_info.dart';

/// What came of one test.
enum TestOutcome { passed, failed, skipped }

/// How many tests passed, failed and were skipped, and each one's outcome in the order they ran: what a bar draws.
class TestTally {
  TestTally(this.outcomes)
      : passed = outcomes.where((o) => o == TestOutcome.passed).length,
        failed = outcomes.where((o) => o == TestOutcome.failed).length,
        skipped = outcomes.where((o) => o == TestOutcome.skipped).length;

  final List<TestOutcome> outcomes;
  final int passed, failed, skipped;
  int get total => outcomes.length;
}

/// One test: its name (with its groups' names before it, as the runner gives it), what came of it, how long it took,
/// and a failing one's first error.
class TestCase {
  const TestCase(this.name, this.outcome, this.ms, [this.error]);
  final String name;
  final TestOutcome outcome;
  final int ms;
  final String? error;
}

/// One test file and its tests, in the order they ran.
class TestFile {
  TestFile(this.path, this.area, this.tests) : tally = TestTally([for (final t in tests) t.outcome]);
  final String path;
  final String area;
  final List<TestCase> tests;
  final TestTally tally;

  /// The file's own name, without its folders.
  String get name => path.split('/').last;
}

/// The files of one area (net, circles, files…), what is failing first; its bar runs through them in that order.
class TestArea {
  TestArea(this.name, List<TestFile> files) : files = _failingFirst(files, (f) => f.tally.failed, (f) => f.path) {
    tally = TestTally([for (final f in this.files) ...f.tally.outcomes]);
  }
  final String name;
  final List<TestFile> files;
  late final TestTally tally;
}

/// [items] with those that have failures first, each lot in [key]'s order.
List<T> _failingFirst<T>(List<T> items, int Function(T) failed, String Function(T) key) =>
    [...items]..sort((a, b) => (failed(a) > 0) != (failed(b) > 0) ? (failed(a) > 0 ? -1 : 1) : key(a).compareTo(key(b)));

/// Where a suite's results came from: CI's newest, fetched, or the file shipped with this build.
enum TestSource { ci, build }

/// Bounds on a results file, far past what tool/test_status.dart writes (its 5,146 tests came to 572 KB), past which it
/// is not read at all.
const _maxFiles = 10000, _maxTests = 100000, _maxWords = 1000, _maxPath = 300, _maxShort = 64;

/// Control characters, which aren't text to draw.
final _controls = RegExp(r'[\u0000-\u001f\u007f-\u009f]');

/// The marks that turn text's direction round: a test's name can't run backwards over what is beside it.
final _turns = RegExp(r'[\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]');

/// [value] as plain words to draw, where it is a string no longer than [max]; otherwise the file is not the tool's.
String _words(Object? value, int max) {
  if (value is! String || value.length > max) throw const FormatException('A field is not words, or is too long');
  return value.replaceAll(_controls, ' ').replaceAll(_turns, '');
}

/// [value] where it is a whole number from 0 to [max].
int _count(Object? value, int max) {
  if (value is! int || value < 0 || value > max) throw const FormatException('A count is not one');
  return value;
}

/// One suite's last run: when, on which commit and version of the app, how long it took, and every file's tests.
class TestSuite {
  TestSuite({
    required this.id,
    required this.at,
    required this.commit,
    required this.dirty,
    required this.version,
    required this.ms,
    required this.files,
    this.source = TestSource.build,
  }) {
    final byArea = <String, List<TestFile>>{};
    for (final f in files) {
      byArea.putIfAbsent(f.area, () => []).add(f);
    }
    areas = _failingFirst([for (final e in byArea.entries) TestArea(e.key, e.value)], (a) => a.tally.failed, (a) => a.name);
    // The suite's bar runs through its areas as they are listed under it.
    tally = TestTally([for (final a in areas) ...a.tally.outcomes]);
  }

  /// `unit` or `e2e`.
  final String id;
  final DateTime at;
  final String commit;

  /// Run with changes not yet committed.
  final bool dirty;
  final String version;
  final int ms;
  final List<TestFile> files;

  /// Where these results were read from.
  final TestSource source;
  late final TestTally tally;
  late final List<TestArea> areas;

  /// [json] as tool/test_status.dart writes a suite; a FormatException where it isn't that.
  static TestSuite read(String id, Object? json, {required TestSource source}) {
    if (json is! Map) throw const FormatException('A suite is not an object');
    final files = json['files'];
    if (files is! List || files.length > _maxFiles) throw const FormatException('No files, or too many');
    var tests = 0;
    final read = <TestFile>[];
    for (final f in files) {
      if (f is! Map) throw const FormatException('A file is not an object');
      final list = f['tests'];
      if (list is! List) throw const FormatException('A file has no tests');
      tests += list.length;
      if (tests > _maxTests) throw const FormatException('Too many tests');
      read.add(TestFile(_words(f['path'], _maxPath), _words(f['area'], _maxShort), [for (final t in list) _test(t)]));
    }
    final at = DateTime.tryParse(_words(json['at'], _maxShort));
    final dirty = json['dirty'] ?? false;
    if (at == null || dirty is! bool) throw const FormatException('No time, or a bad flag');
    return TestSuite(
      id: id,
      at: at.toLocal(),
      commit: _words(json['commit'] ?? '', _maxShort),
      dirty: dirty,
      version: _words(json['version'] ?? '', _maxShort),
      ms: _count(json['ms'], const Duration(days: 7).inMilliseconds),
      files: read,
      source: source,
    );
  }

  /// One test as the tool writes it: `[name, "p" | "f" | "s", ms]`, and a failure's first error after them.
  static TestCase _test(Object? t) {
    if (t is! List || t.length < 3 || t.length > 4) throw const FormatException('A test is not one');
    final outcome = switch (t[1]) {
      'p' => TestOutcome.passed,
      'f' => TestOutcome.failed,
      's' => TestOutcome.skipped,
      _ => throw const FormatException('An outcome is not one'),
    };
    return TestCase(_words(t[0], _maxWords), outcome, _count(t[2], const Duration(days: 1).inMilliseconds), t.length > 3 ? _words(t[3], _maxWords) : null);
  }
}

/// Both suites; either may not have been run yet.
class TestStatus {
  const TestStatus({this.e2e, this.unit});
  final TestSuite? e2e, unit;

  static const none = TestStatus();

  /// The file as tool/test_status.dart writes it, every part of it as the tool writes it; a FormatException where any
  /// part isn't.
  static TestStatus read(String text, {required TestSource source}) {
    final json = jsonDecode(text);
    if (json is! Map || json['v'] != 1) throw const FormatException('Not a results file');
    TestSuite? suite(String id) => json[id] == null ? null : TestSuite.read(id, json[id], source: source);
    return TestStatus(e2e: suite('e2e'), unit: suite('unit'));
  }

  /// The file shipped with this build; anything it can't read is no results.
  static TestStatus parse(String text) {
    try {
      return read(text, source: TestSource.build);
    } on FormatException {
      return none;
    }
  }

  /// Each suite from whichever of [a] and [b] ran it last; [a]'s where both ran it at once.
  static TestStatus newest(TestStatus? a, TestStatus? b) {
    TestSuite? later(TestSuite? x, TestSuite? y) => x == null ? y : (y == null || !y.at.isAfter(x.at) ? x : y);
    return TestStatus(e2e: later(a?.e2e, b?.e2e), unit: later(a?.unit, b?.unit));
  }
}

/// What asking CI for its newest results came to.
enum CiAnswer {
  /// Read: each suite it has is shown where it ran later than this build's.
  read,

  /// No answer: no connection, or not the file.
  unreachable,

  /// An answer that isn't a results file, or is too big: none of it is shown.
  unreadable,
}

/// CI's file at [url], no more than [limit] bytes of it: null where it couldn't be had, a FormatException where what
/// came isn't plain text or is too big. Through dart:io's HttpClient, so through the tunnel where the app hides this
/// device's address (lib/net/tunnel, whose HttpOverrides every HttpClient takes), and never on to anywhere else it
/// points (no redirect is followed).
Future<List<int>?> fetchCiResults(Uri url, int limit) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'Uplink';
  try {
    final request = await client.getUrl(url);
    request.followRedirects = false;
    final response = await request.close().timeout(const Duration(seconds: 20));
    if (response.statusCode != HttpStatus.ok) return null;
    final type = response.headers.contentType?.mimeType;
    if (type != 'text/plain' && type != 'application/json') throw const FormatException('Not plain text');
    if (response.contentLength > limit) throw const FormatException('Too big');
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(const Duration(seconds: 30))) {
      bytes.add(chunk);
      if (bytes.length > limit) throw const FormatException('Too big');
    }
    return bytes.takeBytes();
  } on FormatException {
    rethrow;
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// The results the page shows: the bundled file, read once when first asked for, and CI's newest, asked for when the
/// page first opens and again whenever it is told to.
class TestStatusStore extends ChangeNotifier {
  TestStatusStore._();
  static final instance = TestStatusStore._();

  /// Where the build keeps them (pubspec.yaml).
  static const asset = 'assets/dev/test_status.json';

  /// Where CI publishes them: the results branch of the glyph repository, where Uplink's Linux builds and its tests run
  /// (tool/ci/messaging-tests.yml).
  static final ciUrl = Uri.parse('https://raw.githubusercontent.com/InfamousVague/glyph/test-status/test_status.json');

  /// The most of CI's file read: eight times the size of what the tool writes now.
  static const maxBytes = 4 << 20;

  /// Whether CI is asked at all. Not from a browser, whose page fetches only from the addresses its policy names
  /// (tool/lib/web_site.mjs): there, this build's results alone.
  static bool get asksCi => !kIsWeb;

  /// How CI's file is fetched ([fetchCiResults]); under a test, not at all unless the test hands it a fetch of its own,
  /// so no test reaches the network by opening the page.
  @visibleForTesting
  static Future<List<int>?> Function(Uri url, int limit) fetch = fetchUnlessTesting;

  /// [fetchCiResults], where this is not a test.
  static Future<List<int>?> fetchUnlessTesting(Uri url, int limit) async => PlatformInfo.environment['FLUTTER_TEST'] == 'true' ? null : fetchCiResults(url, limit);

  /// Each suite from whichever of CI and this build ran it last; null until either has been read.
  TestStatus? get status => _bundled == null && _ci == null ? null : TestStatus.newest(_ci, _bundled);
  TestStatus? _bundled, _ci;
  Future<void>? _loading;

  /// CI being asked now.
  bool get checking => _checking;
  bool _checking = false;

  /// When CI was last asked and what came of it; null before it has been.
  ({DateTime at, CiAnswer answer})? get lastCheck => _lastCheck;
  ({DateTime at, CiAnswer answer})? _lastCheck;

  /// Reads the results from the app's assets, once; a build without them has none.
  Future<void> load({AssetBundle? bundle}) => _loading ??= (bundle ?? rootBundle).loadString(asset, cache: false).then(TestStatus.parse, onError: (Object _) => TestStatus.none).then((s) {
        _bundled = s;
        notifyListeners();
      });

  /// Asks CI, where it hasn't been asked since the app started: the page's first opening.
  void checkOnce() {
    if (_lastCheck == null) unawaited(check());
  }

  /// Asks CI for its newest results. Where they can't be had, or aren't a results file, what was shown stays: CI's from
  /// an earlier asking, or this build's.
  Future<void> check() async {
    if (!asksCi || _checking) return;
    _checking = true;
    // Said after the frame that asked, never in the middle of drawing it.
    await Future<void>.value();
    notifyListeners();
    CiAnswer answer;
    try {
      final bytes = await fetch(ciUrl, maxBytes);
      answer = bytes == null ? CiAnswer.unreachable : _read(bytes);
    } on FormatException {
      answer = CiAnswer.unreadable;
    } catch (_) {
      answer = CiAnswer.unreachable;
    }
    _checking = false;
    _lastCheck = (at: DateTime.now(), answer: answer);
    notifyListeners();
  }

  /// CI's [bytes] read, as anyone's: too many, words that aren't UTF-8, or anything not of the tool's shape, and none of
  /// it is kept.
  CiAnswer _read(List<int> bytes) {
    try {
      if (bytes.length > maxBytes) return CiAnswer.unreadable;
      _ci = TestStatus.read(utf8.decode(bytes), source: TestSource.ci);
      return CiAnswer.read;
    } catch (_) {
      return CiAnswer.unreadable;
    }
  }

  /// [status] as if read from the build, and CI not yet asked (tests).
  @visibleForTesting
  void seed(TestStatus? status) {
    _bundled = status;
    _ci = null;
    _lastCheck = null;
    _checking = false;
    _loading = status == null ? null : Future<void>.value();
    notifyListeners();
  }
}
