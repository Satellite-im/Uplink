// The live suite (test/live and test/live_relays_test.dart, on Uplink's real relays and Monad's testnet) as CI runs it:
// tool/ci/messaging-e2e.yml, on a GitHub runner in the glyph repository.
//
//     dart run tool/ci/live_e2e.dart --out <folder> [--dry] [-- test/live/relays_live_test.dart …]
//
// UPLINK_LIVE_RELAYS=sea,ewr holds the tests that walk every relay to those. --dry asks nothing of any relay: one
// file ([dryPath]) is run without UPLINK_LIVE, so its tests are skipped. It is for trying the workflow itself.
//
// 1. Before anything is asked of the relays, it looks at where it stands: whether the runner has a network, its clock,
//    UDP, every relay's /mesh, and Monad's server. With no network, or with uplink-main out of reach, the suite is not
//    run: a hundred tests waiting out their time say nothing more.
// 2. The suite, one file at a time, so that uplink-main (one core) hears one test at once.
// 3. Each file with a failing test is run once more, a minute later: what the relays count by the minute has started
//    over, and a connection lost on the way is a new one. A test that passes either time has passed, and is named as
//    having needed the second go. One that fails both times has failed.
// 4. For each failure, the relays it was on, and whose it is. It is Uplink's unless what was seen from the runner says
//    otherwise ([judge]): a relay the runner can't reach and the other relays can, the runner's UDP or clock, an
//    allowance counted by address, Monad's own server, Tor's network.
//
// In --out: summary.md (plain words, for the run's page), result.json ({state, says, …}, for tool/ci/ci-status.sh),
// e2e.jsonl (both goes as one machine log, for tool/test_status.dart --from), first.jsonl and again.jsonl as they came.
// It exits 0 whatever the tests came to; 1 only where it could not say.
//
// test/live_e2e_ci_test.dart checks the judging, the merging and the words.
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// What the live suite is (tool/test_status.dart's e2ePaths).
const suitePaths = ['test/live', 'test/live_relays_test.dart'];

/// What a dry run runs: a file whose set-up opens no connection. A set-up runs even where every test after it is
/// skipped, and those of files_live_test.dart and others sign in to a relay.
const dryPath = 'test/live/relays_live_test.dart';

/// How long the suite may take: 14 minutes on the Mac it was written on, and one retry of what failed. Past it the run
/// is stopped, and what had not run says so.
const firstWithin = Duration(minutes: 40), againWithin = Duration(minutes: 20);

/// Between the first go and the second: what a relay counts by the minute (/chain, 120 from one address) starts over.
const pause = Duration(seconds: 65);

// --- the tests -------------------------------------------------------------------------------------------------------

/// One test in one go of the suite.
class Went {
  Went(this.file, this.name, this.outcome, {this.ms = 0, this.line, this.failedAt, this.error = '', this.hidden = false});
  final String file, name;

  /// passed, failed or skipped.
  final String outcome;
  final int ms;

  /// Where in [file] the test is written, from 1.
  final int? line;

  /// The line of [file] that failed, where the failure says: the check that did not hold, not the test's first line.
  final int? failedAt;

  /// What it failed with, all of it.
  final String error;

  /// A file's loading, a setUpAll or a tearDownAll: named only where it failed.
  final bool hidden;

  bool get failed => outcome == 'failed';
  String get key => '$file\n$name';
}

/// What a `flutter test --machine` log says, in the order the tests ran (the protocol tool/test_status.dart reads, with
/// each error kept whole and each test's line). A test that never finished failed.
List<Went> readLog(Iterable<String> lines, {required String root}) {
  final at = root.endsWith('/') ? root : '$root/';
  String here(String s) => s.replaceAll('file://$at', '').replaceAll(at, '');
  final suites = <int, String>{}, started = <int, ({String file, String name, int time, int? line})>{}, errors = <int, String>{}, failedAt = <int, int>{};
  final done = <int, Went>{};
  final order = <int>[];
  var last = 0;
  for (final raw in lines) {
    if (!raw.startsWith('{')) continue;
    final Map<String, Object?> e;
    try {
      e = jsonDecode(raw) as Map<String, Object?>;
    } catch (_) {
      continue;
    }
    final time = (e['time'] as num?)?.toInt() ?? last;
    if (time > last) last = time;
    switch (e['type']) {
      case 'suite':
        final s = e['suite']! as Map;
        suites[s['id'] as int] = here(s['path'] as String? ?? '?');
      case 'testStart':
        final t = e['test']! as Map;
        final id = t['id'] as int;
        started[id] = (file: suites[t['suiteID']] ?? '?', name: here(t['name'] as String? ?? ''), time: time, line: (t['root_line'] ?? t['line']) as int?);
        order.add(id);
      case 'error':
        final id = e['testID'] as int;
        errors[id] = '${errors[id] == null ? '' : '${errors[id]}\n'}${here('${e['error']}')}';
        final t = started[id];
        if (t == null) continue;
        // The line in the test itself, where it failed in one of the file's helpers, which are written above it.
        final frames = [for (final m in RegExp('(?:^|\\s)${RegExp.escape(t.file)} (\\d+):', multiLine: true).allMatches(here('${e['stackTrace'] ?? ''}'))) int.parse(m.group(1)!)];
        if (frames.isNotEmpty) failedAt[id] ??= frames.firstWhere((l) => l >= (t.line ?? 0), orElse: () => frames.first);
      case 'testDone':
        final id = e['testID'] as int;
        final t = started[id];
        if (t == null) continue;
        final outcome = e['skipped'] == true ? 'skipped' : (e['result'] == 'success' ? 'passed' : 'failed');
        final hidden = e['hidden'] == true;
        if (hidden && outcome != 'failed') {
          order.remove(id);
          continue;
        }
        done[id] = Went(t.file, t.name, outcome, ms: time - t.time, line: t.line, failedAt: failedAt[id], error: errors[id] ?? '', hidden: hidden);
    }
  }
  return [
    for (final id in order)
      done[id] ?? Went(started[id]!.file, started[id]!.name, 'failed', ms: last - started[id]!.time, line: started[id]!.line, failedAt: failedAt[id], error: errors[id] ?? 'It had not finished when the run was stopped.'),
  ];
}

/// What a test came to over both goes.
class Verdict {
  Verdict(this.test, {this.secondGo = false, this.firstError = ''});

  /// The go that counts: the one that passed, or else the last.
  final Went test;

  /// It failed the first time and passed the second, [firstError] being what it failed with.
  final bool secondGo;
  final String firstError;
}

/// Each test's verdict: passed where either go passed, else failed, else skipped. [again] holds whole files run a
/// second time. [expected] are the files that were to run: one that never started, the run having been stopped, failed.
List<Verdict> verdicts(List<Went> first, List<Went> again, {Iterable<String> expected = const []}) {
  final second = {for (final w in again) w.key: w}, redone = {for (final w in again) w.file};
  final out = <Verdict>[], seen = <String>{};
  for (final w in first) {
    if (!seen.add(w.key)) continue;
    final s = second[w.key];
    if (!w.failed) {
      out.add(Verdict(w));
    } else if (s != null) {
      out.add(s.outcome == 'passed' ? Verdict(s, secondGo: true, firstError: w.error) : Verdict(s.failed ? s : w));
    } else if (w.hidden && redone.contains(w.file)) {
      // A file that didn't load, or a setUpAll that threw, and did better the second time: said of the file.
      out.add(Verdict(Went(w.file, w.name, 'passed', ms: w.ms), secondGo: true, firstError: w.error));
    } else {
      out.add(Verdict(w));
    }
  }
  for (final w in again) {
    if (seen.add(w.key)) out.add(Verdict(w));
  }
  final ran = {for (final v in out) v.test.file};
  for (final f in expected) {
    if (!ran.contains(f)) out.add(Verdict(Went(f, 'the whole file', 'failed', error: 'It had not started when the run was stopped.')));
  }
  return out;
}

/// [all] written as a `flutter test --machine` log, for tool/test_status.dart --from: one go, of [ms].
String machineLog(List<Verdict> all, {required int ms}) {
  final out = StringBuffer();
  void say(Map<String, Object?> e) => out.writeln(jsonEncode(e));
  say({'protocolVersion': '0.1.1', 'type': 'start', 'time': 0});
  final files = <String, int>{};
  var id = 0, time = 0;
  for (final v in all) {
    final w = v.test;
    final suite = files[w.file] ??= () {
      final n = files.length;
      say({'suite': {'id': n, 'platform': 'vm', 'path': w.file}, 'type': 'suite', 'time': time});
      return n;
    }();
    say({'test': {'id': ++id, 'name': w.name, 'suiteID': suite, 'line': w.line}, 'type': 'testStart', 'time': time});
    time += w.ms;
    if (w.failed) say({'testID': id, 'error': w.error, 'stackTrace': '', 'isFailure': true, 'type': 'error', 'time': time});
    say({'testID': id, 'result': w.failed ? 'failure' : 'success', 'skipped': w.outcome == 'skipped', 'hidden': false, 'type': 'testDone', 'time': time});
  }
  say({'success': !all.any((v) => v.test.failed), 'type': 'done', 'time': ms > time ? ms : time});
  return '$out';
}

// --- the relays ------------------------------------------------------------------------------------------------------

/// Uplink's relays, code to city, west to east, read from lib/net/official_relays.dart (which needs Flutter, so can't
/// be imported here). The first is uplink-main.
Map<String, String> relaysIn(String dart) => {for (final m in RegExp(r"OfficialRelay\('([a-z]+)', '([^']+)'").allMatches(dart)) m[1]!: m[2]!};

/// Where each relay answers: uplink-main at the name itself, the others by their code.
String hostOf(String code, Map<String, String> relays) => code == relays.keys.first ? 'deepspaceshipping.co' : '$code.deepspaceshipping.co';

/// The relays [words] name: by code ("fra: …", "syd → lhr"), host or city, or uplink-main as "the box".
Set<String> relaysNamed(String words, Map<String, String> relays) => {
      for (final MapEntry(key: code, value: city) in relays.entries)
        if (RegExp('(?<![\\w-])$code(?![\\w-])').hasMatch(words) || words.contains(city) || (code == relays.keys.first && RegExp(r'\bthe box\b|uplink-main|(?<![\w.])deepspaceshipping\.co').hasMatch(words))) code,
    };

/// The relays the test at [line] of [source] dials: the codes quoted between its line and the next test's. Null where
/// it goes to every relay there is.
Set<String>? relaysWritten(String source, int? line, Map<String, String> relays) {
  if (line == null) return const {};
  final lines = const LineSplitter().convert(source);
  if (line > lines.length) return const {};
  final rest = lines.skip(line - 1).toList();
  final next = rest.indexWhere((l) => RegExp(r'^\s*(test|testWidgets|group)\(').hasMatch(l), 1);
  final body = (next < 0 ? rest : rest.take(next)).join('\n');
  if (RegExp(r'\b(liveRelays|officialRelays|_signIns)\b').hasMatch(body)) return null;
  return {
    for (final code in relays.keys)
      if (body.contains("'$code'")) code,
    if (RegExp(r'\bbox\b').hasMatch(body)) relays.keys.first,
  };
}

// --- what the runner sees --------------------------------------------------------------------------------------------

/// How one relay answered the runner: [problem] where it didn't, and which other relays it says it is linked to.
class RelaySeen {
  const RelaySeen({this.ms, this.problem, this.links = const {}});
  final int? ms;
  final String? problem;
  final Map<String, bool> links;
  bool get up => problem == null;
}

/// What can be reached from where this runs, at one moment.
class Seen {
  const Seen({this.network = true, this.udp = true, this.clockOff = 0, this.relays = const {}, this.monad, this.monadThroughRelay});

  /// Whether anything but Uplink answers: GitHub's own API.
  final bool network;

  /// Whether a UDP packet comes back: a name asked of a public name server.
  final bool udp;

  /// How far this machine's clock is from the relays', in seconds.
  final int clockOff;
  final Map<String, RelaySeen> relays;

  /// What went wrong asking Monad's testnet server straight, and through uplink-main; null where it answered.
  final String? monad, monadThroughRelay;

  /// How many of the relays that answered say they are linked to [code], of how many.
  ({int up, int of}) linked(String code) {
    final said = [for (final e in relays.entries) if (e.key != code && e.value.up) ?e.value.links[code]];
    return (up: said.where((x) => x).length, of: said.length);
  }

  /// Whether [code] is there, though this machine can't reach it: most of the others are linked to it.
  bool onlyFromHere(String code) {
    final l = linked(code);
    return l.of > 0 && l.up * 2 > l.of;
  }

  Map<String, Object?> toJson() => {
        'network': network,
        'udp': udp,
        'clockOff': clockOff,
        'monad': monad,
        'monadThroughRelay': monadThroughRelay,
        'relays': {for (final e in relays.entries) e.key: {'ms': e.value.ms, 'problem': e.value.problem, 'links': e.value.links.values.where((x) => x).length}},
      };
}

/// A short "why" for something that went wrong, on one line.
String _why(Object e) => '$e'.split('\n').first.replaceAll(RegExp(r'\s+'), ' ');

Future<({int status, String body, DateTime? date, int ms})> _ask(Uri url, {Object? post}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final t0 = DateTime.now();
    final req = await client.openUrl(post == null ? 'GET' : 'POST', url);
    if (post != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(post));
    }
    final res = await req.close().timeout(const Duration(seconds: 15));
    final body = await res.transform(const Utf8Codec(allowMalformed: true).decoder).join().timeout(const Duration(seconds: 15));
    final date = res.headers.value('date');
    return (status: res.statusCode, body: body, date: date == null ? null : HttpDate.parse(date), ms: DateTime.now().difference(t0).inMilliseconds);
  } finally {
    client.close(force: true);
  }
}

/// What is wrong with Monad's testnet server asked at [url], or null: its newest block, which a relay's /chain passes on
/// too (its chain's number it doesn't: relay/lib/chain_pass.dart's methods).
Future<String?> _monad(Uri url) async {
  try {
    final r = await _ask(url, post: {'jsonrpc': '2.0', 'id': 1, 'method': 'eth_blockNumber', 'params': <Object>[]});
    if (r.status != 200) return 'it answered ${r.status}';
    final said = jsonDecode(r.body) as Map;
    return '${said['result']}'.startsWith('0x') ? null : 'it answered ${said['error'] ?? 'no block'}';
  } catch (e) {
    return _why(e);
  }
}

/// Whether a UDP packet goes out and one comes back: github.com asked of two public name servers (one is enough).
Future<bool> _udpWorks() async {
  final ask = Uint8List.fromList([0x55, 0x4c, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 6, ...'github'.codeUnits, 3, ...'com'.codeUnits, 0, 0, 1, 0, 1]);
  RawDatagramSocket? s;
  try {
    final sock = s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    final back = Completer<bool>();
    sock.listen((_) {
      final d = sock.receive();
      if (d != null && d.data.length > 2 && d.data[0] == 0x55 && d.data[1] == 0x4c && !back.isCompleted) back.complete(true);
    }, onError: (_) {});
    for (var i = 0; i < 3 && !back.isCompleted; i++) {
      for (final at in const ['1.1.1.1', '8.8.8.8']) {
        sock.send(ask, InternetAddress(at), 53);
      }
      await Future.any([back.future, Future<void>.delayed(const Duration(seconds: 2))]);
    }
    return back.isCompleted;
  } catch (_) {
    return false;
  } finally {
    s?.close();
  }
}

/// What [codes] of [relays] and everything else look like from here, now. Each relay is asked twice before it counts
/// as out of reach.
Future<Seen> look(Map<String, String> relays, Iterable<String> codes) async {
  var network = false;
  for (var i = 0; i < 2 && !network; i++) {
    try {
      network = (await _ask(Uri.https('api.github.com', '/zen'))).status > 0;
    } catch (_) {}
  }
  final byHost = {for (final c in relays.keys) hostOf(c, relays): c};
  final seen = <String, RelaySeen>{};
  final off = <int>[];
  Future<void> one(String code) async {
    String? problem;
    for (var i = 0; i < 2; i++) {
      try {
        final r = await _ask(Uri.https(hostOf(code, relays), '/mesh'));
        if (r.status != 200) {
          problem = '/mesh answered ${r.status}';
          continue;
        }
        if (r.date != null) off.add(DateTime.now().toUtc().difference(r.date!).inSeconds);
        final links = <String, bool>{};
        for (final l in ((jsonDecode(r.body) as Map)['links'] as List? ?? const []).whereType<Map>()) {
          final at = byHost[Uri.tryParse('${l['url']}')?.host];
          if (at != null) links[at] = l['up'] == true;
        }
        seen[code] = RelaySeen(ms: r.ms, links: links);
        return;
      } catch (e) {
        problem = _why(e);
      }
    }
    seen[code] = RelaySeen(problem: problem);
  }

  await Future.wait(codes.map(one));
  off.sort();
  final rpc = Uri.https('testnet-rpc.monad.xyz');
  return Seen(
    network: network,
    udp: await _udpWorks(),
    clockOff: off.isEmpty ? 0 : off[off.length ~/ 2],
    relays: {for (final c in relays.keys) if (seen[c] != null) c: seen[c]!},
    monad: await _monad(rpc),
    monadThroughRelay: await _monad(Uri.https(hostOf(relays.keys.first, relays), '/chain', {'u': '$rpc'})),
  );
}

// --- whose failure ---------------------------------------------------------------------------------------------------

/// Whose a failure is: Uplink's own (the app, the relays, the site, the contracts), the runner's (its network, its
/// clock, its one address), or someone else's (Monad's server, Tor's network).
enum Whose { uplink, runner, elsewhere }

/// Whose [test]'s failure is, and why that is thought, from what could be reached [before] the suite and [after] it.
/// Uplink's, unless something seen says otherwise: a failure is never put on the runner for want of a better reason.
({Whose whose, String why}) judge(Went test, {required Set<String> named, required Map<String, String> relays, required Seen before, required Seen after}) {
  // A test says what it expected as well as what it got, and what it expected may be a refusal.
  final got = [for (final l in test.error.split('\n')) if (!l.trimLeft().startsWith('Expected:')) l].join('\n');
  if (!after.network) return (whose: Whose.runner, why: 'the runner had no network after the suite: GitHub itself didn\'t answer it');
  if (after.clockOff.abs() > 60) return (whose: Whose.runner, why: 'the runner\'s clock is ${after.clockOff} s off the relays\'');
  if (RegExp('No space left on device|Cannot allocate memory').hasMatch(got)) return (whose: Whose.runner, why: 'the runner ran out of room');
  // Monad's server first: a test of the chain names uplink-main's /chain too, and neither is at fault where it's down.
  if (RegExp(r'testnet-rpc\.monad|\beth_\w+|RpcError|JSON-RPC').hasMatch(got) && after.monad != null) {
    return (whose: Whose.elsewhere, why: 'Monad\'s testnet server didn\'t answer the runner either: ${after.monad}');
  }
  for (final code in {...named, relays.keys.first}) {
    final seen = after.relays[code];
    if (seen == null || seen.up) continue;
    final l = after.linked(code), who = '$code (${relays[code]})';
    if (after.onlyFromHere(code)) return (whose: Whose.runner, why: 'the runner can\'t reach $who, which ${l.up} of ${l.of} other relays are linked to: ${seen.problem}');
    return (whose: Whose.uplink, why: '$who is down: the runner can\'t reach it (${seen.problem}) and ${l.up} of ${l.of} other relays are linked to it');
  }
  if (RegExp(r'\b429\b|rate.?limit|\bToo many\b|Slow down\.', caseSensitive: false).hasMatch(got)) {
    return (whose: Whose.runner, why: 'an allowance counted by address ran out: the whole suite comes from the runner\'s one');
  }
  if (test.file.endsWith('network_tor_live_test.dart') && RegExp(r'Tor at \d+%|check\.torproject\.org|TorState\.').hasMatch(got)) {
    return (whose: Whose.elsewhere, why: 'Tor itself didn\'t come in, before any relay was asked');
  }
  if (!after.udp && !before.udp && RegExp(r'STUN|TURN|udp', caseSensitive: false).hasMatch(got)) {
    return (whose: Whose.runner, why: 'the runner gets no UDP packet back from anywhere');
  }
  return (whose: Whose.uplink, why: '');
}

// --- what it came to -------------------------------------------------------------------------------------------------

/// A failure with everything said about it.
class Failure {
  Failure(this.test, {required this.relays, required this.whose, required this.why});
  final Went test;

  /// The relays the test was on, in words: what its error names, else what its name or its code does.
  final String relays;
  final Whose whose;
  final String why;
}

/// What the suite came to, for the badge (tool/ci/ci-status.sh), which has room for 34 characters: failed where a failure is Uplink's; unknown where
/// each is someone else's, or nothing ran; passed where nothing failed.
({String state, String says}) statusOf(List<Verdict> all, List<Failure> failures, {String? notRun}) {
  if (notRun != null) return (state: failures.any((f) => f.whose == Whose.uplink) ? 'failed' : 'unknown', says: notRun);
  final passed = all.where((v) => v.test.outcome == 'passed').length, ours = failures.where((f) => f.whose == Whose.uplink).length, others = failures.length - ours;
  final says = ['$passed passed', if (ours > 0) '$ours failed', if (others > 0) ours > 0 ? '$others other' : '$others not Uplink\'s'].join(', ');
  return (state: ours > 0 ? 'failed' : (others > 0 || passed == 0 ? 'unknown' : 'passed'), says: says);
}

/// [error]'s first lines, for the page: as much as says what went wrong.
String _short(String error, {int most = 600}) {
  final t = error.split('\n').map((l) => l.trimRight()).where((l) => l.trim().isNotEmpty).take(8).join('\n');
  return t.length <= most ? t : '${t.substring(0, most - 1)}…';
}

/// The run's page: what it came to, each failure with its relay and whose it is, what needed a second go, and anything
/// the runner could not reach.
String summary({required ({String state, String says}) status, required List<Verdict> all, required List<Failure> failures, required Seen before, required Seen after, required Map<String, String> relays, required Duration took}) {
  final out = StringBuffer();
  final head = switch (status.state) { 'passed' => 'Passed', 'failed' => 'Failed', _ => 'Can\'t say' };
  out.writeln('## $head: ${status.says}\n');
  if (all.isNotEmpty) {
    final files = {for (final v in all) v.test.file}.length, skipped = all.where((v) => v.test.outcome == 'skipped').toList();
    out.writeln('$files ${files == 1 ? 'file' : 'files'} in ${(took.inSeconds / 60).toStringAsFixed(1)} minutes, one at a time, on Uplink\'s real relays and Monad\'s testnet.\n');
    void list(Whose whose, String title) {
      final these = failures.where((f) => f.whose == whose).toList();
      if (these.isEmpty) return;
      out.writeln('### $title\n');
      for (final f in these) {
        final line = f.test.failedAt ?? f.test.line;
        out.writeln('- **${f.test.name}**  \n  Relay: ${f.relays}. In ${f.test.file}${line == null ? '' : ':$line'}.${f.why.isEmpty ? '' : ' ${f.why[0].toUpperCase()}${f.why.substring(1)}.'}\n');
        out.writeln('  ```\n${_short(f.test.error).split('\n').map((l) => '  $l').join('\n')}\n  ```\n');
      }
    }

    list(Whose.uplink, 'Failed both times');
    list(Whose.runner, 'The runner\'s fault, not Uplink\'s');
    list(Whose.elsewhere, 'Someone else\'s fault, not Uplink\'s');
    final second = all.where((v) => v.secondGo).toList();
    if (second.isNotEmpty) {
      out.writeln('### Passed on the second go\n');
      for (final v in second) {
        out.writeln('- **${v.test.name}** (${v.test.file}). The first time: ${_short(v.firstError, most: 240).replaceAll('\n', ' ')}');
      }
      out.writeln();
    }
    if (skipped.isNotEmpty) {
      out.writeln('### Skipped\n');
      for (final v in skipped) {
        out.writeln('- ${v.test.name} (${v.test.file})');
      }
      out.writeln();
    }
  }
  final odd = <String>[
    if (!after.network) 'GitHub\'s own API didn\'t answer the runner.',
    if (!after.udp) 'No UDP packet came back.',
    if (after.clockOff.abs() > 5) 'Its clock is ${after.clockOff} s off the relays\'.',
    if (after.monad != null) 'Monad\'s testnet server: ${after.monad}.',
    if (after.monadThroughRelay != null) 'Monad\'s testnet server through uplink-main: ${after.monadThroughRelay}.',
    for (final (moment, s) in [('before', before), ('after', after)])
      for (final e in s.relays.entries)
        if (!e.value.up) '${e.key} (${relays[e.key]}) $moment the suite: ${e.value.problem}; ${s.linked(e.key).up} of ${s.linked(e.key).of} other relays are linked to it.',
  ];
  if (odd.isNotEmpty) {
    out.writeln('### What the runner couldn\'t reach\n');
    for (final o in odd) {
      out.writeln('- $o');
    }
    out.writeln();
  }
  return '$out';
}

/// [failed] with its relays and whose it is. [sourceOf] reads a test file.
Failure failureOf(Went failed, {required Map<String, String> relays, required Seen before, required Seen after, required String Function(String path) sourceOf}) {
  final inError = relaysNamed(failed.error, relays), inName = relaysNamed(failed.name, relays);
  final written = relaysWritten(sourceOf(failed.file), failed.line, relays);
  String words(Iterable<String> codes) => [for (final c in codes) '$c (${relays[c]})'].join(', ');
  final on = inError.isNotEmpty
      ? '${words(inError)}, named in the failure'
      : inName.isNotEmpty
          ? words(inName)
          : written == null
              ? 'it walks every relay, and the failure names none'
              : written.isNotEmpty
                  ? words(written)
                  : 'none named';
  final j = judge(failed, named: {...inError, if (inError.isEmpty) ...inName, if (inError.isEmpty) ...?written}, relays: relays, before: before, after: after);
  return Failure(failed, relays: on, whose: j.whose, why: j.why);
}

// --- running it ------------------------------------------------------------------------------------------------------

/// The *_test.dart files [paths] come to.
List<String> filesIn(String root, Iterable<String> paths) => [
      for (final p in paths)
        if (p.endsWith('.dart')) p else ...([for (final f in Directory('$root/$p').listSync(recursive: true).whereType<File>()) if (f.path.endsWith('_test.dart')) f.path.substring(root.length + 1)]..sort()),
    ];

/// [files] run one at a time (-j 1), each event kept at [log], and stopped past [within].
Future<({List<Went> went, int ms})> _run(String root, List<String> files, {required File log, required Duration within, bool dry = false}) async {
  stderr.writeln('flutter test -j 1, ${files.length} ${files.length == 1 ? 'file' : 'files'}');
  final t0 = DateTime.now();
  final process = await Process.start('flutter', ['test', '--machine', '-j', '1', ...files], workingDirectory: root, environment: {if (!dry) 'UPLINK_LIVE': '1'});
  final out = log.openWrite();
  final lines = <String>[], names = <int, String>{}, suites = <int, String>{};
  final limit = Timer(within, () {
    stderr.writeln('Stopped after ${within.inMinutes} minutes.');
    process.kill();
    // The tester is a child of flutter's own and outlives it; on a runner there is no other.
    if (Platform.environment['GITHUB_ACTIONS'] == 'true') Process.runSync('pkill', ['-f', 'flutter_tester']);
  });
  final errors = process.stderr.transform(utf8.decoder).forEach(stderr.write);
  await for (final line in process.stdout.transform(const Utf8Codec(allowMalformed: true).decoder).transform(const LineSplitter())) {
    out.writeln(line);
    lines.add(line);
    // Each test as it ends, so the job's log can be followed.
    if (!line.startsWith('{')) continue;
    final Object? e;
    try {
      e = jsonDecode(line);
    } on FormatException {
      continue;
    }
    if (e is! Map) continue;
    if (e['type'] == 'suite') suites[(e['suite'] as Map)['id'] as int] = ((e['suite'] as Map)['path'] as String).split('/').last;
    if (e['type'] == 'testStart') names[(e['test'] as Map)['id'] as int] = '${suites[(e['test'] as Map)['suiteID']]}: ${(e['test'] as Map)['name']}';
    if (e['type'] == 'testDone' && e['hidden'] != true) stderr.writeln('  ${e['skipped'] == true ? 'skipped' : e['result'] == 'success' ? 'passed ' : 'FAILED '} ${names[e['testID']]}');
  }
  await process.exitCode;
  await errors;
  limit.cancel();
  await out.close();
  return (went: readLog(lines, root: root), ms: DateTime.now().difference(t0).inMilliseconds);
}

/// A line GitHub shows on the run's page and in its list ("::error::…").
void _note(String kind, String title, String words) {
  if (Platform.environment['GITHUB_ACTIONS'] != 'true') return;
  String safe(String s) => s.replaceAll('%', '%25').replaceAll('\r', '').replaceAll('\n', '%0A');
  print('::$kind title=${safe(title).replaceAll(':', '%3A').replaceAll(',', '%2C')}::${safe(words)}');
}

Future<void> main(List<String> argv) async {
  final root = Directory.current.path, dash = argv.indexOf('--');
  final own = [...dash < 0 ? argv : argv.sublist(0, dash)], asked = dash < 0 ? const <String>[] : argv.sublist(dash + 1);
  final dry = own.remove('--dry');
  if (own.length != 2 || own.first != '--out' || !File('$root/pubspec.yaml').existsSync()) {
    stderr.writeln('Usage, from the repository\'s root: dart run tool/ci/live_e2e.dart --out <folder> [--dry] [-- files…]');
    exit(64);
  }
  final folder = Directory(own[1])..createSync(recursive: true);
  final relays = relaysIn(File('$root/lib/net/official_relays.dart').readAsStringSync());
  if (relays.length < 2) throw StateError('no relays read from lib/net/official_relays.dart');
  // The relays the suite walks, where only some were asked for; uplink-main is in every test's way.
  final only = (Platform.environment['UPLINK_LIVE_RELAYS'] ?? '').split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet();
  final files = filesIn(root, dry ? const [dryPath] : (asked.isEmpty ? suitePaths : asked));
  final t0 = DateTime.now();

  final before = dry ? const Seen() : await look(relays, relays.keys);
  var after = before;
  final up = before.relays.values.where((r) => r.up).length;
  if (!dry) stderr.writeln('From here: network ${before.network}, UDP ${before.udp}, clock ${before.clockOff} s off, $up of ${relays.length} relays, Monad ${before.monad ?? 'answers'}, through uplink-main ${before.monadThroughRelay ?? 'answers'}.');

  var all = <Verdict>[];
  String? notRun;
  final failures = <Failure>[];
  final main = relays.keys.first, mainSeen = before.relays[main];
  if (!before.network) {
    notRun = 'the runner had no network';
  } else if (mainSeen != null && !mainSeen.up) {
    final l = before.linked(main);
    final here = before.onlyFromHere(main);
    notRun = here ? 'runner can\'t reach uplink-main' : 'uplink-main is down';
    failures.add(Failure(Went('tool/ci/live_e2e.dart', 'uplink-main answers', 'failed', error: mainSeen.problem!), relays: '$main (${relays[main]})', whose: here ? Whose.runner : Whose.uplink, why: '${l.up} of ${l.of} other relays are linked to it'));
  } else {
    final first = await _run(root, files, log: File('${folder.path}/first.jsonl'), within: firstWithin, dry: dry);
    var ms = first.ms;
    if (first.went.isEmpty) throw StateError('flutter test ran no tests');
    final redo = {for (final w in first.went) if (w.failed) w.file}.where(files.contains).toList();
    var again = <Went>[];
    if (redo.isNotEmpty) {
      stderr.writeln('${redo.length} of ${files.length} files have a failing test: once more in ${pause.inSeconds} s.');
      await Future<void>.delayed(pause);
      final second = await _run(root, redo, log: File('${folder.path}/again.jsonl'), within: againWithin, dry: dry);
      again = second.went;
      ms += second.ms;
    }
    all = verdicts(first.went, again, expected: files);
    if (!dry) after = await look(relays, relays.keys);
    for (final v in all.where((v) => v.test.failed)) {
      failures.add(failureOf(v.test, relays: relays, before: before, after: after, sourceOf: (p) => File('$root/$p').existsSync() ? File('$root/$p').readAsStringSync() : ''));
    }
    File('${folder.path}/e2e.jsonl').writeAsStringSync(machineLog(all, ms: ms));
  }

  final status = statusOf(all, failures, notRun: dry && failures.isEmpty ? 'a dry run, every test skipped' : notRun);
  var page = summary(status: status, all: all, failures: failures, before: before, after: after, relays: relays, took: DateTime.now().difference(t0));
  if (only.isNotEmpty || asked.isNotEmpty) page = '$page\nA part of the suite: ${files.join(', ')}${only.isEmpty ? '' : ', the tests that walk every relay held to ${only.join(', ')}'}.\n';
  File('${folder.path}/summary.md').writeAsStringSync(page);
  File('${folder.path}/result.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert({
    'state': status.state,
    'says': status.says,
    'failures': [for (final f in failures) {'file': f.test.file, 'test': f.test.name, 'relays': f.relays, 'whose': f.whose.name, 'why': f.why, 'error': _short(f.test.error)}],
    'secondGo': [for (final v in all.where((v) => v.secondGo)) {'file': v.test.file, 'test': v.test.name, 'error': _short(v.firstError)}],
    'before': before.toJson(),
    'after': after.toJson(),
  }));
  stderr.writeln('\n$page');
  for (final f in failures) {
    _note(f.whose == Whose.uplink ? 'error' : 'warning', f.test.name, '${f.relays}. ${f.why.isEmpty ? '' : '${f.why}. '}${_short(f.test.error, most: 300)}');
  }
  for (final v in all.where((v) => v.secondGo)) {
    _note('notice', 'Passed on the second go', v.test.name);
  }
}
