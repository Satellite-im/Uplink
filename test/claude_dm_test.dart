import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/claude/claude_agent.dart';
import 'package:ghost_messaging/claude/claude_browser.dart';
import 'package:ghost_messaging/claude/claude_dm.dart';
import 'package:ghost_messaging/claude/claude_files.dart';
import 'package:ghost_messaging/claude/claude_network.dart';
import 'package:ghost_messaging/claude/claude_runner.dart';
import 'package:ghost_messaging/friends/file_card.dart';
import 'package:image/image.dart' as img;

/// The Claude chat (lib/claude/claude_dm.dart) between a phone and a computer, and the computer's runner
/// (lib/claude/claude_runner.dart, lib/claude/claude_agent.dart) with Anthropic and the shell stood in for.
class _Port implements ClaudeDmPort {
  _Port(this.clock);
  final int Function() clock;
  String kept = '';
  final List<_Port> others = [];
  ClaudeDm? dm;
  final sent = <Map<String, Object?>>[];

  /// The connection down: nothing sent reaches the others.
  var down = false;

  @override
  String read() => kept;
  @override
  void write(String json) => kept = json;
  @override
  int now() => clock();
  @override
  Future<bool> send(Map<String, Object?> body, {required bool keep}) async {
    if (down) return false;
    sent.add(body);
    // Through JSON, as the routes carry it.
    final copy = (jsonDecode(jsonEncode(body)) as Map).cast<String, Object?>();
    for (final o in others) {
      scheduleMicrotask(() => o.dm?.heard(copy));
    }
    return true;
  }
}

/// Anthropic, answering each request when the test says.
class _Anthropic {
  final asked = <({Map<String, String> headers, Map<String, Object?> body, Completer<({int status, String body})> answer})>[];

  Future<({int status, String body})> send(String method, Uri url, Map<String, String> headers, String? body) {
    expect(url.toString(), 'https://api.anthropic.com/v1/messages');
    final c = Completer<({int status, String body})>();
    asked.add((headers: headers, body: (jsonDecode(body!) as Map).cast<String, Object?>(), answer: c));
    return c.future;
  }

  Map<String, Object?> get last => asked.last.body;
  List<Map<String, Object?>> get lastMessages => (last['messages'] as List).cast<Map<String, Object?>>();

  /// The newest request answered with [content] (text, or tool uses as (name, input)).
  void reply(List<Object> content, {String? stop, int input = 1000, int output = 500, int status = 200, String? raw}) {
    final blocks = [
      {'type': 'thinking', 'thinking': '', 'signature': 'sig'},
      for (final (i, c) in content.indexed)
        if (c is String)
          {'type': 'text', 'text': c}
        else if (c is (String, Map<String, Object?>))
          {'type': 'tool_use', 'id': 'toolu_${asked.length}_$i', 'name': c.$1, 'input': c.$2}
        // A member of a toolset's: (name, input, toolset).
        else if (c is (String, Map<String, Object?>, String))
          {'type': 'tool_use', 'id': 'toolu_${asked.length}_$i', 'name': c.$1, 'input': c.$2, 'toolset_name': c.$3},
    ];
    final uses = blocks.any((b) => b['type'] == 'tool_use');
    asked.last.answer.complete((
      status: status,
      body: raw ??
          jsonEncode({
            'model': last['model'],
            'content': blocks,
            'stop_reason': stop ?? (uses ? 'tool_use' : 'end_turn'),
            'usage': {'input_tokens': input, 'output_tokens': output},
          }),
    ));
  }
}

/// A shell whose command runs until it is interrupted.
class _HeldShell extends FakeClaudeShell {
  _HeldShell(Completer<({int code, String out})> hold) : _hold = hold, super((_) => hold.future);
  final Completer<({int code, String out})> _hold;
  var interrupted = false;
  @override
  Future<void> interrupt() async {
    interrupted = true;
    if (!_hold.isCompleted) _hold.complete((code: 130, out: 'killed'));
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Waits for [ok], a picture being made ready on another isolate meanwhile.
Future<void> _until(bool Function() ok, {Duration most = const Duration(seconds: 20)}) async {
  final end = DateTime.now().add(most);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) fail('it did not happen in time');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// A conversation kept nowhere: every write of it fails (a disk full), and the tools it is given too where [tools].
class _BrokenLog extends ClaudeTaskMemory {
  _BrokenLog({this.toolsToo = false});
  final bool toolsToo;
  static const full = FileSystemException('No space left on device');
  @override
  Future<void> write(String task, List<Map<String, Object?>> messages) => Future.error(full);
  @override
  Future<void> writeTools(String task, List<Map<String, Object?>> tools) => toolsToo ? Future.error(full) : super.writeTools(task, tools);
}

/// A browser that runs nothing: its calls kept, each answered as [answer] says.
class _FakeBrowser implements ClaudeBrowsing {
  _FakeBrowser(this.saveDir);
  final Directory saveDir;
  final calls = <(String, Map<String, Object?>)>[];
  var closed = 0;
  BrowserResult Function(String name, Map<String, Object?> input)? answer;

  @override
  Future<BrowserResult> call(String name, Map<String, Object?> input) async {
    calls.add((name, input));
    return answer?.call(name, input) ?? (content: [{'type': 'text', 'text': 'ok $name'}], error: false);
  }

  @override
  Future<void> close() async => closed++;
}

/// A card of files as the chat carries one (FileCard.toJson): [files] as (name, mime, size).
Map<String, Object?> _card(List<(String, String, int)> files) => {
      's': 'ab' * 32,
      'a': [
        for (final (i, f) in files.indexed)
          {'id': '$i'.padLeft(32, '0'), 'n': f.$1, 'z': f.$3, 'm': f.$2, 'h': '', 'k': base64Encode(List.filled(32, 1)), 'p': base64Encode(List.filled(8, 2))},
      ],
    };

List<int> _png(int w, int h) => img.encodePng(img.Image(width: w, height: h)..clear(img.ColorRgb8(200, 40, 40)));

void main() {
  var t = 1000;
  int clock() => t += 10;

  late _Port phonePort, deskPort;
  late ClaudeDm phone, desk;
  late _Anthropic api;
  late ClaudeTaskMemory log;
  late List<FakeClaudeShell> shells;
  late List<_FakeBrowser> browsers;
  Future<String> Function(Map<String, Object?> card, int i)? fetch;
  Future<Map<String, Object?>> Function(List<String> paths)? put;
  var setup = const ClaudeDeskSetup();
  String? key = 'sk-ant-test-0123456789abcdef';
  late ClaudeRunner runner;

  setUp(() {
    phonePort = _Port(clock);
    deskPort = _Port(clock);
    phonePort.others.add(deskPort);
    deskPort.others.add(phonePort);
    phone = phonePort.dm = ClaudeDm(phonePort);
    desk = deskPort.dm = ClaudeDm(deskPort);
    api = _Anthropic();
    log = ClaudeTaskMemory();
    shells = [];
    browsers = [];
    fetch = null;
    put = null;
    key = 'sk-ant-test-0123456789abcdef';
    setup = const ClaudeDeskSetup(folder: '/code');
    runner = ClaudeRunner(
      desk,
      device: 'Matt\'s Mac',
      setup: () => setup,
      key: () async => key,
      send: api.send,
      log: log,
      home: '/home',
      claimWait: Duration.zero,
      doingEvery: Duration.zero,
      notes: (_) async => '',
      shellFor: (dir) {
        expect(dir, '/code');
        final s = FakeClaudeShell((c) async => (code: 0, out: c.startsWith('flutter test') ? 'All tests passed!' : 'ok'));
        shells.add(s);
        return s;
      },
      fetchFile: (card, i) => fetch != null ? fetch!(card, i) : Future.error(StateError('no files here')),
      putFiles: (paths) => put != null ? put!(paths) : Future.error(StateError('no files here')),
      browserFor: (dir) {
        final b = _FakeBrowser(dir);
        browsers.add(b);
        return b;
      },
    );
  });
  tearDown(() => runner.dispose());

  test('a task written on the phone is worked on through the Anthropic API on the computer, and answered in its thread on both', () async {
    runner.start();
    final task = phone.write('Fix the crash on the TL;DR page and release it');
    await _settle();
    expect(api.asked, hasLength(1));
    final first = api.last;
    expect(first['model'], 'claude-opus-5-5');
    expect(first['tools'], [
      {'type': 'bash_20250124', 'name': 'bash'},
      {'type': 'text_editor_20250728', 'name': 'str_replace_based_edit_tool'},
      // Anthropic's own browser use tool, run here (lib/claude/claude_browser.dart), and files to the thread.
      {'type': 'browser_toolset_20260801'},
      ClaudeAgent.sendFilesTool,
    ]);
    expect(first['thinking'], {'type': 'adaptive'});
    expect(first['fallbacks'], 'default');
    expect(api.asked.last.headers['x-api-key'], 'sk-ant-test-0123456789abcdef');
    expect(api.asked.last.headers['anthropic-version'], '2026-10-21');
    expect(api.asked.last.headers['anthropic-beta'], 'compact-2026-01-12,server-side-fallback-2026-07-01');
    expect(((first['system'] as List).single as Map)['text'], contains('worktree'));
    expect(api.lastMessages.single['content'], [
      {'type': 'text', 'text': 'Fix the crash on the TL;DR page and release it'},
    ]);
    expect(phone.stateOf(task).status, ClaudeTaskStatus.running);
    expect(phone.stateOf(task).runner, 'Matt\'s Mac');

    // Claude runs the tests: the shell does, and its answer goes back with the next request.
    api.reply([('bash', {'command': 'flutter test test/tldr_dashboard_test.dart'})]);
    await _settle();
    expect(shells.single.commands, ['flutter test test/tldr_dashboard_test.dart']);
    expect(deskPort.sent.map((b) => (b['s'] as Map?)?['d']), contains('Running flutter test test/tldr_dashboard_test.dart'), reason: 'what it is doing now reaches the phone');
    expect(phone.stateOf(task).doing, 'Thinking', reason: 'and that it thinks again once the step is over');
    expect(api.asked, hasLength(2));
    final messages = api.lastMessages;
    expect(messages, hasLength(3));
    expect((messages[1]['content'] as List).first, {'type': 'thinking', 'thinking': '', 'signature': 'sig'}, reason: 'its turn sent back as it came');
    expect(messages[2]['content'], [
      {'type': 'tool_result', 'tool_use_id': 'toolu_1_0', 'content': 'All tests passed!'},
    ]);

    api.reply(['Fixed and released 0.13.52.\n\nBranch claude/fix-tldr, merged to main.'], input: 2000, output: 1000);
    await _settle();
    for (final dm in [phone, desk]) {
      expect(dm.threadOf(task).single.text, startsWith('Fixed and released 0.13.52.'));
      expect(dm.threadOf(task).single.by, ClaudeBy.claude);
      expect(dm.stateOf(task).status, ClaudeTaskStatus.done);
      // Opus 5.5: $4 in, $20 out a million: 3,000 in and 1,500 out.
      expect(dm.stateOf(task).cost, closeTo(0.042, 1e-9));
    }
    expect(log.kept[task], hasLength(4), reason: 'the conversation is kept here');
  });

  test('Claude asks; the answer in the thread carries on the same conversation, with only the new words', () async {
    runner.start();
    final task = phone.write('Release Uplink');
    await _settle();
    api.reply(['The suite has two failures in profile_bubble_test.\nQuestion: release anyway?']);
    await _settle();
    expect(phone.stateOf(task).status, ClaudeTaskStatus.asking);

    phone.write('Yes, they are known failures', root: task);
    await _settle();
    expect(api.asked, hasLength(2));
    final m = api.lastMessages;
    expect(m, hasLength(3));
    expect(m[0]['content'], [
      {'type': 'text', 'text': 'Release Uplink'},
    ]);
    expect(m[2]['content'], [
      {'type': 'text', 'text': 'Yes, they are known failures'},
    ]);
    api.reply(['Released 0.13.52 on all five platforms.']);
    await _settle();
    expect(phone.stateOf(task).status, ClaudeTaskStatus.done);
    expect(phone.threadOf(task).map((m) => m.by), [ClaudeBy.claude, ClaudeBy.me, ClaudeBy.claude]);
  });

  test('progress in the thread: what Claude says with its steps is posted as it goes, the answer last, only it unread', () async {
    runner.start();
    final task = phone.write('Fix the crash on the TL;DR page');
    await _settle();
    expect(((api.last['system'] as List).single as Map)['text'], contains('posted in that thread at once, as progress'));
    api.reply(['Looking at the TL;DR page first.', ('bash', {'command': 'flutter test test/tldr_dashboard_test.dart'})]);
    await _settle();
    // A step without words posts nothing.
    api.reply([('bash', {'command': 'git diff'})]);
    await _settle();
    api.reply(['Found it: a null summary. Fixed; tests pass.', ('bash', {'command': 'git commit -am fix'})]);
    await _settle();
    for (final dm in [phone, desk]) {
      expect(dm.threadOf(task).map((m) => (m.text, m.progress)), [('Looking at the TL;DR page first.', true), ('Found it: a null summary. Fixed; tests pass.', true)]);
      expect(dm.stateOf(task).status, ClaudeTaskStatus.running);
    }
    api.reply(['Committed on claude/fix-tldr.']);
    await _settle();
    expect(phone.threadOf(task).map((m) => (m.text, m.progress)).last, ('Committed on claude/fix-tldr.', false));
    expect(phone.stateOf(task).status, ClaudeTaskStatus.done);
    final kept = ClaudeMessage.fromJson(jsonDecode(jsonEncode(phone.threadOf(task).first.toJson())))!;
    expect(kept.progress, isTrue, reason: 'carried and kept as progress');
  });

  test('the last step with words and an answer without: "Done." closes it, the words not said twice', () async {
    runner.start();
    final task = phone.write('tidy');
    await _settle();
    api.reply(['Tidying the imports.', ('bash', {'command': 'dart fix --apply'})]);
    await _settle();
    api.reply(const []);
    await _settle();
    expect(phone.threadOf(task).map((m) => m.text), ['Tidying the imports.', 'Done.']);
  });

  test('what the person writes in the thread while it works reaches Claude at its next step, once', () async {
    runner.start();
    final task = phone.write('Release Uplink');
    await _settle();
    api.reply(['Running the suite.', ('bash', {'command': 'flutter test'})]);
    phone.write('Skip the Android build this time', root: task);
    await _settle();
    expect(api.lastMessages.last['content'], [
      {'type': 'tool_result', 'tool_use_id': 'toolu_1_1', 'content': 'All tests passed!'},
      {'type': 'text', 'text': 'The person wrote in the thread while you worked:\n\nSkip the Android build this time'},
    ]);
    api.reply([('bash', {'command': 'node tool/release-mac.mjs'})]);
    await _settle();
    expect(api.lastMessages.last['content'], [
      {'type': 'tool_result', 'tool_use_id': 'toolu_2_0', 'content': 'ok'},
    ], reason: 'handed once');
    expect(phone.stateOf(task).heard, greaterThan(0));
    api.reply(['Released for the Mac only.']);
    await _settle();
    expect(phone.stateOf(task).status, ClaudeTaskStatus.done);
    expect(api.asked, hasLength(3), reason: 'nothing left unheard, so no turn more');
  });

  test('written while its last step was answered: the task carries on with it, not left done', () async {
    runner.start();
    final task = phone.write('Make the icon bigger');
    await _settle();
    api.reply([('bash', {'command': 'make icon'})]);
    await _settle();
    api.reply(['Made it bigger.']);
    phone.write('and blue', root: task);
    await _settle();
    expect(api.asked, hasLength(3), reason: 'taken up again for what was written meanwhile');
    expect(api.lastMessages.last['content'], [
      {'type': 'text', 'text': 'and blue'},
    ]);
    expect(phone.stateOf(task).status, ClaudeTaskStatus.running);
  });

  test('several tasks at once, as many as Settings › Claude allows; the rest wait their turn', () async {
    setup = const ClaudeDeskSetup(folder: '/code', most: 2);
    runner.start();
    final a = phone.write('one'), b = phone.write('two'), c = phone.write('three');
    await _settle();
    expect(api.asked.map((x) => ((x.body['messages'] as List).first as Map)['content']), [
      [
        {'type': 'text', 'text': 'one'},
      ],
      [
        {'type': 'text', 'text': 'two'},
      ],
    ]);
    expect(phone.stateOf(c).status, ClaudeTaskStatus.waiting);
    api.asked.first.answer.complete((
      status: 200,
      body: jsonEncode({
        'content': [
          {'type': 'text', 'text': 'Done one.'},
        ],
        'stop_reason': 'end_turn',
        'usage': {},
      }),
    ));
    await _settle();
    expect(api.asked, hasLength(3));
    expect([a, b, c].map((x) => phone.stateOf(x).status), [ClaudeTaskStatus.done, ClaudeTaskStatus.running, ClaudeTaskStatus.running]);
  });

  test('working, in the thread: what it does now reaches the phone, the newest once its turn comes, and again on a beat', () async {
    runner.dispose();
    runner = ClaudeRunner(desk,
        device: 'Matt\'s Mac',
        setup: () => setup,
        key: () async => key,
        send: api.send,
        log: log,
        home: '/home',
        claimWait: Duration.zero,
        notes: (_) async => '',
        beat: const Duration(milliseconds: 120),
        doingEvery: const Duration(milliseconds: 60),
        shellFor: (dir) => FakeClaudeShell((c) async => (code: 0, out: 'ok')))
      ..start();
    final task = phone.write('Fix it');
    await _settle();
    expect(phone.stateOf(task).doing, 'Thinking');
    // Its step and its thinking after it come at once: the step is said in its turn, then the newest.
    api.reply([('bash', {'command': 'make'})]);
    await _settle();
    expect(phone.stateOf(task).doing, 'Thinking', reason: 'held back: said a moment ago');
    await Future<void>.delayed(const Duration(milliseconds: 90));
    await _settle();
    expect(phone.stateOf(task).doing, 'Thinking');
    final said = deskPort.sent.length;
    // Nothing new for a while: said again on the beat, so the phone hears it still works.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await _settle();
    expect(deskPort.sent.length, greaterThan(said));
    expect(phone.quietFor(task), isNull);
    api.reply(['Done.']);
    await _settle();
    final over = deskPort.sent.length;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(deskPort.sent.length, over, reason: 'no beat once it is over');
    expect(phone.stateOf(task).status, ClaudeTaskStatus.done);
  });

  test('a computer gone quiet mid-task: the phone says so, and a reply there has it wait for a computer again', () async {
    final task = phone.write('Release it');
    phone.say(phone.stateOf(task).copyWith(status: ClaudeTaskStatus.running, runner: 'Matt\'s Mac', doing: 'Running make'));
    await _settle();
    expect(phone.quietFor(task), isNull, reason: 'just heard');
    t += ClaudeDm.quietAfter.inMilliseconds + 60000;
    expect(phone.quietFor(task)!.inMinutes, greaterThanOrEqualTo(2));
    phone.write('Carry on', root: task);
    expect(phone.stateOf(task).status, ClaudeTaskStatus.waiting);
    expect(phone.quietFor(task), isNull);
  });

  /// The runner of the tests, Anthropic reached through [send] and waited for again as [reachWait] says.
  ClaudeRunner reaching(ClaudeApiSend send, Duration Function(int n) reachWait) => ClaudeRunner(desk,
      device: 'Matt\'s Mac',
      setup: () => setup,
      key: () async => key,
      send: send,
      log: log,
      home: '/home',
      claimWait: Duration.zero,
      doingEvery: Duration.zero,
      notes: (_) async => '',
      reachWait: reachWait,
      shellFor: (dir) => FakeClaudeShell((c) async => (code: 0, out: 'ok')));

  test('Anthropic out of reach (a connection timed out): asked again after a while on a new one, the phone told so, and answered once back (Matt, 2026-12-10)', () async {
    var down = 3;
    final waits = <int>[];
    runner.dispose();
    runner = reaching((m, u, h, b) => down-- > 0 ? Future.error(const SocketException('Connection timed out')) : api.send(m, u, h, b), (n) {
      waits.add(n);
      return Duration.zero;
    })
      ..start();
    final task = phone.write('Release it');
    await _until(() => api.asked.isNotEmpty);
    expect(waits, [0, 1, 2], reason: 'a longer wait each time');
    expect(deskPort.sent.map((b) => (b['s'] as Map?)?['d']), contains('Reconnecting to Anthropic'));
    expect(phone.stateOf(task).status, ClaudeTaskStatus.running);
    expect(api.lastMessages.single['content'], [
      {'type': 'text', 'text': 'Release it'},
    ]);
    api.reply(['Released 0.13.59.']);
    await _settle();
    expect(phone.threadOf(task).single.text, 'Released 0.13.59.');
    expect(phone.stateOf(task).status, ClaudeTaskStatus.done);
  });

  test('the waits before asking Anthropic again: 5, 10, 20, 40 seconds, then a minute', () {
    expect([for (var n = 0; n < 7; n++) ClaudeAgent.reachWaitOf(n).inSeconds], [5, 10, 20, 40, 60, 60, 60]);
  });

  test('Anthropic out of reach for minutes: the task fails and says so, rather than hang', () async {
    var tries = 0;
    runner.dispose();
    runner = reaching((m, u, h, b) {
      tries++;
      return Future.error(const SocketException('Network is unreachable'));
    }, (_) => Duration.zero)
      ..start();
    final task = phone.write('Release it');
    await _until(() => phone.stateOf(task).status == ClaudeTaskStatus.failed);
    expect(tries, 8);
    expect(phone.threadOf(task).single.text, 'I couldn\'t reach Anthropic from this computer, after trying for a few minutes. Reply to try again.');
    expect(runner.running, isEmpty);
  });

  test('written while it waits to reach Anthropic again: asked again at once, with the words', () async {
    var down = 1;
    runner.dispose();
    runner = reaching((m, u, h, b) => down-- > 0 ? Future.error(const SocketException('Connection reset by peer')) : api.send(m, u, h, b), (_) => const Duration(hours: 1))
      ..start();
    final task = phone.write('Deploy the relay');
    await _until(() => phone.stateOf(task).doing == 'Reconnecting to Anthropic');
    expect(api.asked, isEmpty);
    phone.write('Use uplink-main only', root: task);
    await _until(() => api.asked.isNotEmpty);
    expect(api.lastMessages.single['content'], [
      {'type': 'text', 'text': 'Deploy the relay'},
      {'type': 'text', 'text': 'The person wrote in the thread:\n\nUse uplink-main only'},
    ]);
  });

  test('stopped while it waits to reach Anthropic again: stopped at once', () async {
    runner.dispose();
    runner = reaching((m, u, h, b) => Future.error(const SocketException('Network is unreachable')), (_) => const Duration(hours: 1))..start();
    final task = phone.write('Release it');
    await _until(() => phone.stateOf(task).doing == 'Reconnecting to Anthropic');
    phone.say(phone.stateOf(task).copyWith(status: ClaudeTaskStatus.stopped));
    await _until(() => runner.running.isEmpty);
    await _settle();
    expect(phone.threadOf(task).last.text, 'Stopped.');
    expect(phone.stateOf(task).status, ClaudeTaskStatus.stopped);
  });

  test('a computer slept, or its connection died: the request let go of as it wakes, and asked again', () {
    fakeAsync((async) {
      final start = DateTime(2026, 12, 10, 14);
      var asleep = Duration.zero;
      var slept = 0;
      final watch = ClaudeAgent.sleepWatch(() => slept++, now: () => start.add(async.elapsed + asleep));
      async.elapse(const Duration(minutes: 5));
      expect(slept, 0, reason: 'every look on time');
      // The lid closed for half an hour: the clock moved on, no timer fired.
      asleep = const Duration(minutes: 30);
      async.elapse(ClaudeAgent.sleepTick);
      expect(slept, 1);
      async.elapse(const Duration(minutes: 5));
      expect(slept, 1, reason: 'once, as it woke');
      watch.cancel();
    });
  });

  test('put back to wait on the phone while it still runs here (it had heard nothing for a while): said again at once that it runs, and the words reach it', () async {
    runner.start();
    final task = phone.write('Release it');
    await _settle();
    expect(api.asked, hasLength(1));
    // Nothing heard of it on the phone for a while: this computer's connection down.
    t += ClaudeDm.quietAfter.inMilliseconds + 60000;
    expect(phone.quietFor(task), isNotNull);
    phone.write('Are you still there?', root: task);
    expect(phone.stateOf(task).status, ClaudeTaskStatus.waiting);
    await _settle();
    expect(phone.stateOf(task).status, ClaudeTaskStatus.running, reason: 'not left waiting for a computer that won\'t take it');
    expect(phone.stateOf(task).runner, 'Matt\'s Mac');
    expect(phone.quietFor(task), isNull);
    expect(runner.running, {task}, reason: 'the same run, not begun again');
    expect(api.asked, hasLength(2), reason: 'its wait cut short by the words');
    expect(((api.lastMessages.last['content'] as List).last as Map)['text'], endsWith('Are you still there?'));
    api.reply(['Released.']);
    await _settle();
    expect(phone.threadOf(task).last.text, 'Released.');
    expect(phone.stateOf(task).status, ClaudeTaskStatus.done);
  });

  test('taken up by another computer while this one was away: let go of here without a word, not done twice', () async {
    runner.start();
    final task = phone.write('Release it');
    await _settle();
    expect(runner.running, {task});
    phone.say(phone.stateOf(task).copyWith(status: ClaudeTaskStatus.running, runner: 'Matt\'s iMac', doing: 'Starting'));
    await _settle();
    expect(runner.running, isEmpty);
    api.reply(['Released.']);
    await _settle();
    expect(phone.threadOf(task), isEmpty, reason: 'its answer is the other computer\'s to give');
    expect((phone.stateOf(task).status, phone.stateOf(task).runner), (ClaudeTaskStatus.running, 'Matt\'s iMac'));
  });

  test('what could not be sent (the connection down) is sent again once it is back: a task done here isn\'t left running there', () async {
    runner.start();
    final task = phone.write('Release it');
    await _settle();
    deskPort.down = true;
    api.reply(['Released.']);
    await _settle();
    expect(desk.stateOf(task).status, ClaudeTaskStatus.done);
    expect(phone.stateOf(task).status, ClaudeTaskStatus.running, reason: 'not heard there');
    expect(phone.threadOf(task), isEmpty);
    expect(desk.owed, 2, reason: 'the answer and where the task stands');
    deskPort.down = false;
    await runner.sayReady();
    await _settle();
    expect(phone.threadOf(task).single.text, 'Released.');
    expect(phone.stateOf(task).status, ClaudeTaskStatus.done);
    expect(desk.owed, 0);
  });

  test('anything sent once the connection is back sends what waits too, oldest first', () async {
    phonePort.down = true;
    final a = phone.write('one');
    final b = phone.write('two');
    await _settle();
    expect(phone.owed, 2);
    expect(desk.tasks, isEmpty);
    phonePort.down = false;
    phone.write('three');
    await _settle();
    expect(desk.tasks.map((m) => m.text), ['one', 'two', 'three']);
    expect(desk.stateOf(a).status, ClaudeTaskStatus.waiting);
    expect(desk.stateOf(b).status, ClaudeTaskStatus.waiting);
    expect(phone.owed, 0);
  });

  test('a task taken up again with no new words: no empty words are sent, which Anthropic refuses every time after', () {
    final messages = <Map<String, Object?>>[
      {'role': 'user', 'content': [{'type': 'text', 'text': 'Release it'}]},
      {'role': 'assistant', 'content': [{'type': 'text', 'text': 'On it.'}]},
    ];
    ClaudeRunner.addWords(messages, '');
    expect(messages.last, {'role': 'user', 'content': [{'type': 'text', 'text': ClaudeAgent.carryOn}]});
    ClaudeRunner.addWords(messages, ' ', [{'type': 'image', 'source': {}}]);
    expect(messages.last['content'], [{'type': 'text', 'text': ClaudeAgent.carryOn}, {'type': 'image', 'source': {}}]);
    // One kept from before: taken out, and a message left with nothing said to carry on.
    final kept = <Map<String, Object?>>[
      {'role': 'user', 'content': [{'type': 'text', 'text': 'Release it'}, {'type': 'text', 'text': ''}]},
      {'role': 'assistant', 'content': [{'type': 'text', 'text': 'Done.'}]},
      {'role': 'user', 'content': [{'type': 'text', 'text': '  '}]},
    ];
    expect(ClaudeAgent.dropEmptyText(kept), isTrue);
    expect(kept.first['content'], [{'type': 'text', 'text': 'Release it'}]);
    expect(kept[1]['content'], [{'type': 'text', 'text': 'Done.'}], reason: 'Claude\'s own left as they came');
    expect(kept.last['content'], [{'type': 'text', 'text': ClaudeAgent.carryOn}]);
    expect(ClaudeAgent.dropEmptyText(kept), isFalse);
  });

  test('a conversation kept as it goes and at the end at once: written one after another, never lost (0.13.57\'s release)', () async {
    final dir = Directory.systemTemp.createTempSync('claude-task-files-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final files = ClaudeTaskFiles(dir);
    final writes = [
      for (var i = 0; i < 20; i++)
        files.write('t1', [
          {'role': 'user', 'content': 'round $i'},
        ]),
    ];
    await Future.wait(writes);
    expect(await files.read('t1'), [
      {'role': 'user', 'content': 'round 19'},
    ]);
    expect(dir.listSync().where((f) => f.path.endsWith('.tmp')), isEmpty);
  });

  ClaudeRunner logging(ClaudeTaskLog log) => ClaudeRunner(desk,
      device: 'Matt\'s Mac',
      setup: () => setup,
      key: () async => key,
      send: api.send,
      log: log,
      home: '/home',
      claimWait: Duration.zero,
      doingEvery: Duration.zero,
      notes: (_) async => '',
      shellFor: (dir) => FakeClaudeShell((c) async => (code: 0, out: 'ok')));

  test('a conversation that can\'t be kept here (a disk full): its answer reaches the thread all the same', () async {
    runner.dispose();
    runner = logging(_BrokenLog())..start();
    final task = phone.write('Release it');
    await _until(() => api.asked.isNotEmpty);
    api.reply([('bash', {'command': 'make'})]);
    await _until(() => api.asked.length == 2);
    api.reply(['Released.']);
    await _until(() => phone.stateOf(task).status == ClaudeTaskStatus.done);
    expect(phone.threadOf(task).single.text, 'Released.');
  });

  test('something going wrong on the way says so in the thread: never left running with nothing at work on it', () async {
    runner.dispose();
    runner = logging(_BrokenLog(toolsToo: true))..start();
    final task = phone.write('Release it');
    await _until(() => phone.stateOf(task).status == ClaudeTaskStatus.failed);
    expect(phone.threadOf(task).single.text, startsWith('Something went wrong on this computer: '));
    expect(phone.threadOf(task).single.text, contains('No space left on device'));
    expect(runner.running, isEmpty);
  });

  test('what this computer had running when it closed waits again on starting, and is carried on', () async {
    final task = phone.write('Release it');
    await _settle();
    desk.say(desk.stateOf(task).copyWith(status: ClaudeTaskStatus.running, runner: 'Matt\'s Mac', doing: 'Running make'));
    final other = phone.write('On the other Mac');
    await _settle();
    desk.say(desk.stateOf(other).copyWith(status: ClaudeTaskStatus.running, runner: 'Matt\'s iMac'));
    await _settle();
    setup = const ClaudeDeskSetup(folder: '/code', most: 1);
    runner.start();
    await _settle();
    expect(phone.stateOf(task).status, ClaudeTaskStatus.running);
    expect(phone.stateOf(task).doing, isNot('Running make'), reason: 'taken up again, not left as it was');
    expect(api.asked, hasLength(1));
    expect(phone.stateOf(other).status, ClaudeTaskStatus.running, reason: 'another computer\'s is its own');
    expect(phone.stateOf(other).runner, 'Matt\'s iMac');
  });

  test('where a task waits: behind those before it and those that run', () async {
    final a = phone.write('one'), b = phone.write('two'), c = phone.write('three');
    phone.say(phone.stateOf(a).copyWith(status: ClaudeTaskStatus.running));
    expect(phone.runningCount, 1);
    expect(phone.aheadOf(b), 0);
    expect(phone.aheadOf(c), 1);
  });

  test('written while Claude thinks: the wait for Anthropic is cut short and the words handed at once (Matt, 2026-12-10)', () async {
    runner.start();
    final task = phone.write('Deploy the relay');
    await _settle();
    expect(api.asked, hasLength(1));
    phone.write('Use uplink-main only', root: task);
    await _settle();
    expect(api.asked, hasLength(2), reason: 'asked again with the words, not after the first answer');
    expect(api.lastMessages.last['content'], [
      {'type': 'text', 'text': 'Deploy the relay'},
      {'type': 'text', 'text': 'The person wrote in the thread, and your step was cut short so you read it now:\n\nUse uplink-main only'},
    ]);
    api.asked.first.answer.complete((status: 200, body: '{}'));
    api.reply(['Deployed to uplink-main.']);
    await _settle();
    expect(phone.threadOf(task).last.text, 'Deployed to uplink-main.');
    expect(phone.stateOf(task).status, ClaudeTaskStatus.done);
  });

  test('written while a command runs: the command is stopped, and Claude reads the words now', () async {
    final hold = Completer<({int code, String out})>();
    final shell = _HeldShell(hold);
    runner.dispose();
    runner = ClaudeRunner(desk, device: 'Matt\'s Mac', setup: () => setup, key: () async => key, send: api.send, log: log, home: '/home', claimWait: Duration.zero, doingEvery: Duration.zero, notes: (_) async => '', shellFor: (_) => shell)..start();
    final task = phone.write('Run the whole suite');
    await _settle();
    api.reply([('bash', {'command': 'flutter test'}), ('bash', {'command': 'git push'})]);
    await _settle();
    phone.write('Only the claude tests', root: task);
    await _settle();
    expect(shell.interrupted, isTrue);
    expect(shell.commands, ['flutter test'], reason: 'the next call not run');
    expect(api.lastMessages.last['content'], [
      {'type': 'tool_result', 'tool_use_id': 'toolu_1_0', 'content': 'killed\n(exit code 130)\n(Interrupted: the person wrote in the thread.)', 'is_error': true},
      {'type': 'tool_result', 'tool_use_id': 'toolu_1_1', 'content': 'Not run: the person wrote in the thread first.', 'is_error': true},
      {'type': 'text', 'text': 'The person wrote in the thread while you worked:\n\nOnly the claude tests'},
    ]);
  });

  test('Stop on the line over the thread: the task stops at once', () async {
    runner.start();
    final task = phone.write('a long one');
    await _settle();
    runner.stopTask(task);
    await _settle();
    expect(phone.stateOf(task).status, ClaudeTaskStatus.stopped);
    expect(runner.running, isEmpty);
  });

  test('stopped from the phone: the computer stops it and says so; a reply carries on, the stopped call answered', () async {
    runner.start();
    final task = phone.write('a long one');
    await _settle();
    phone.say(phone.stateOf(task).copyWith(status: ClaudeTaskStatus.stopped));
    await _settle();
    expect(phone.threadOf(task).last.text, 'Stopped.', reason: 'at once, not when Anthropic answers');
    expect(phone.stateOf(task).status, ClaudeTaskStatus.stopped);
    expect(runner.running, isEmpty, reason: 'its place given back now');
    api.reply([('bash', {'command': 'rm -rf build'})]);
    await _settle();
    expect(shells.single.commands, isEmpty, reason: 'the answer that comes after is let go');

    phone.write('Go on, but keep the build folder', root: task);
    await _settle();
    expect(api.lastMessages.last['content'], [
      {'type': 'text', 'text': 'a long one'},
      {'type': 'text', 'text': 'Go on, but keep the build folder'},
    ], reason: 'the let-go answer is not in the conversation; the new words in the same turn');
  });

  test('turned off mid-task here: the task waits for a computer again, its conversation kept', () async {
    runner.start();
    final task = phone.write('long task');
    await _settle();
    await runner.stop();
    api.reply([('bash', {'command': 'make'})]);
    await _settle();
    expect(phone.stateOf(task).status, ClaudeTaskStatus.waiting);
    expect(phone.threadOf(task), isEmpty, reason: 'nothing said: it is not over');
    expect(log.kept[task], hasLength(1), reason: 'the answer that came after was let go, so the next turn goes on from the person\'s words');
  });

  test('what is turned off is refused, command by command, and said in what Claude is told', () async {
    setup = const ClaudeDeskSetup(folder: '/code', push: false, merge: false, release: false);
    expect(setup.refusal('git push origin main'), contains('pushing'));
    expect(setup.refusal('cd relay && git -C . push --force'), contains('pushing'));
    expect(setup.refusal('gh pr merge 12 --squash'), contains('merging'));
    expect(setup.refusal('node tool/release.mjs --notarize --publish'), contains('releasing'));
    expect(setup.refusal('gh pr create --fill'), isNull, reason: 'pull requests are still on');
    expect(setup.refusal('git status && git log --oneline -3'), isNull);
    runner.start();
    phone.write('ship it');
    await _settle();
    expect(((api.last['system'] as List).single as Map)['text'], contains('You may not push, merge pull requests, release'));
    api.reply([('bash', {'command': 'git push origin claude/ship'})]);
    await _settle();
    expect(shells.single.commands, isEmpty);
    final result = (api.lastMessages.last['content'] as List).single as Map;
    expect(result['is_error'], isTrue);
    expect(result['content'], contains('turned off pushing'));
  });

  test('no key on this computer: said plainly, and a reply tries again', () async {
    key = null;
    runner.start();
    final task = phone.write('hello');
    await _settle();
    expect(api.asked, isEmpty);
    expect(phone.stateOf(task).status, ClaudeTaskStatus.failed);
    expect(phone.threadOf(task).single.text, contains('Settings › Claude'));
    key = 'sk-ant-test-0123456789abcdef';
    phone.write('added it', root: task);
    await _settle();
    expect(api.asked, hasLength(1));
  });

  test('no key here while another computer is ready: the task is left to it, not failed (Matt, 2026-12-10)', () async {
    key = null;
    desk.heard({
      'here': {'w': 'Matt\'s Air'},
    });
    runner.start();
    final task = phone.write('hello');
    await _settle();
    expect(api.asked, isEmpty);
    expect(phone.stateOf(task).status, ClaudeTaskStatus.waiting);
    expect(phone.threadOf(task), isEmpty);

    // The other computer gone: this one says there is no key here, as it would alone.
    desk.heard({
      'here': {'w': 'Matt\'s Air', 'off': 1},
    });
    await _settle();
    expect(phone.stateOf(task).status, ClaudeTaskStatus.failed);
    expect(phone.threadOf(task).single.text, contains('Settings › Claude'));
  });

  test('a key Anthropic refuses: the task fails, saying where to fix it', () async {
    runner.start();
    final task = phone.write('hello');
    await _settle();
    api.reply(const [], status: 401, raw: '{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}');
    await _settle();
    expect(phone.stateOf(task).status, ClaudeTaskStatus.failed);
    expect(phone.threadOf(task).single.text, contains('refused the API key'));
  });

  test('a reply that would spend past the limit stops and asks', () async {
    setup = const ClaudeDeskSetup(folder: '/code', budget: 5);
    runner.start();
    final task = phone.write('big job');
    await _settle();
    // 300,000 out on Opus: $6.
    api.reply([('bash', {'command': 'ls'})], output: 300000);
    await _settle();
    expect(phone.stateOf(task).status, ClaudeTaskStatus.asking);
    expect(phone.threadOf(task).single.text, contains('\$5 limit'));
  });

  test('a computer with "Run tasks here" off takes nothing', () async {
    setup = const ClaudeDeskSetup(runHere: false);
    runner.start();
    final task = phone.write('anything');
    await _settle();
    expect(api.asked, isEmpty);
    expect(phone.stateOf(task).status, ClaudeTaskStatus.waiting);
  });

  test('Claude is online on the phone while a computer is ready for tasks: on, with a key (Matt, 2026-12-10)', () async {
    expect(phone.ready, isFalse);
    runner.start();
    await _settle();
    expect(desk.readyHere, 'Matt\'s Mac');
    expect(phone.ready, isTrue);
    expect(phone.readyComputers, ['Matt\'s Mac']);

    // No key: not ready, said at once.
    key = null;
    await runner.sayReady();
    await _settle();
    expect(phone.ready, isFalse);
    expect(desk.ready, isFalse);

    key = 'sk-ant-test-0123456789abcdef';
    await runner.sayReady();
    await _settle();
    expect(phone.ready, isTrue);

    // Not heard from for longer than it counts: offline, last seen then.
    t += ClaudeDm.readyFor.inMilliseconds + 1000;
    expect(phone.ready, isFalse);
    expect(phone.lastReady, isNotNull);

    // A device that asks hears it again; the computer stopping says so.
    await phone.ask();
    await _settle();
    expect(phone.ready, isTrue);
    await runner.stop();
    await _settle();
    expect(phone.ready, isFalse);
    expect(desk.readyHere, isNull);
  });

  test('a device that was away asks, and is handed the chat', () async {
    final task = phone.write('kept on the phone');
    phone.say(phone.stateOf(task).copyWith(status: ClaudeTaskStatus.done, cost: 2));
    await _settle();
    final laterPort = _Port(clock)..others.add(phonePort);
    final later = laterPort.dm = ClaudeDm(laterPort);
    phonePort.others.add(laterPort);
    await later.ask();
    await _settle();
    expect(later.tasks.single.text, 'kept on the phone');
    expect(later.stateOf(task).status, ClaudeTaskStatus.done);
  });

  test('kept between runs of the app', () {
    final task = phone.write('remember me');
    final again = ClaudeDm(phonePort);
    expect(again.tasks.single.id, task);
  });

  test('the model and effort chosen over the box go with the task, and a reply can change them', () async {
    runner.start();
    final task = phone.write('Look into the crash', model: 'sonnet', effort: 'low');
    await _settle();
    expect(api.last['model'], 'claude-sonnet-5-5');
    expect((api.last['output_config'] as Map)['effort'], 'low');
    api.reply(['Found it.\nQuestion: fix it now?']);
    await _settle();
    phone.write('Yes', root: task, model: 'fable', effort: 'max');
    await _settle();
    expect(api.last['model'], 'claude-fable-5-2');
    expect((api.last['output_config'] as Map)['effort'], 'max');
    expect(desk.picksOf(task), (model: 'fable', effort: 'max'), reason: 'the newest the person chose, on every device');
  });

  test('a task with nothing chosen works with this computer\'s model and effort', () async {
    setup = const ClaudeDeskSetup(folder: '/code', model: 'haiku', effort: 'medium');
    runner.start();
    phone.write('Tidy the readme');
    await _settle();
    expect(api.last['model'], 'claude-haiku-5-5');
    expect((api.last['output_config'] as Map)['effort'], 'medium');
  });

  test('a task put away is put away on the account\'s other devices, and kept so', () async {
    final task = phone.write('Old job');
    await _settle();
    phone.archive(task);
    await _settle();
    expect(desk.archived(task), isTrue);
    desk.archive(task, on: false);
    await _settle();
    expect(phone.archived(task), isFalse);
    phone.archive(task);
    final again = ClaudeDm(phonePort);
    expect(again.archived(task), isTrue);
  });

  test('what a tool\'s use is called, whether a reply asks, and what it costs', () {
    expect(ClaudeAgent.doingOf('str_replace_based_edit_tool', {'command': 'str_replace', 'path': '/Users/m/Uplink/lib/ui/tldr.dart'}), 'Editing ui/tldr.dart');
    expect(ClaudeAgent.doingOf('str_replace_based_edit_tool', {'command': 'view', 'path': 'lib/main.dart'}), 'Reading lib/main.dart');
    expect(ClaudeAgent.doingOf('bash', {'command': 'git status\ngit log'}), 'Running git status');
    expect(ClaudeRunner.asks('Done.\n\nQuestion: should I merge it?'), isTrue);
    expect(ClaudeRunner.asks('Merged.\n**Question:** anything else?'), isTrue);
    expect(ClaudeRunner.asks('Merged and pushed.'), isFalse);
    // A summary that only ends in a question mark is a status, not a question.
    expect(ClaudeRunner.asks('Fixed and tested on branch claude/x.\nWant me to release it?'), isFalse);
    expect(ClaudeAgent.costOf('claude-sonnet-5-5', {'input_tokens': 1000000, 'output_tokens': 100000, 'cache_read_input_tokens': 1000000}), closeTo(3.1, 1e-9));
    expect(ClaudeAgent.modelOf('haiku'), 'claude-haiku-5-5');
  });

  test('the editor works on real files and reaches nothing outside the code folder', () async {
    final root = await Directory.systemTemp.createTemp('claude-root');
    addTearDown(() => root.delete(recursive: true));
    final outside = await Directory.systemTemp.createTemp('claude-outside');
    addTearDown(() => outside.delete(recursive: true));
    await Link('${root.path}/sneaky').create(outside.path);
    final agent = ClaudeAgent(send: api.send, key: 'k', setup: const ClaudeDeskSetup(), root: root.path, shell: FakeClaudeShell((_) async => (code: 0, out: '')));
    expect(agent.inside('lib/a.dart'), '${root.path}/lib/a.dart');
    expect(agent.inside('../etc/passwd'), isNull);
    expect(agent.inside('/etc/passwd'), isNull);
    expect(agent.inside('sneaky/x'), isNull, reason: 'a link out of the folder');

    final messages = <Map<String, Object?>>[
      {'role': 'user', 'content': 'go'},
    ];
    final done = agent.work(messages, system: 's', stopped: () => false);
    await _settle();
    api.reply([
      ('str_replace_based_edit_tool', {'command': 'create', 'path': 'lib/a.dart', 'file_text': 'one\ntwo\n'}),
      ('str_replace_based_edit_tool', {'command': 'str_replace', 'path': 'lib/a.dart', 'old_str': 'two', 'new_str': 'deux'}),
      ('str_replace_based_edit_tool', {'command': 'view', 'path': '/etc/hosts'}),
    ]);
    // Real files, written as fast as the machine does: until it asks again with what came of them.
    await _until(() => api.asked.length == 2);
    expect(await File('${root.path}/lib/a.dart').readAsString(), 'one\ndeux\n');
    final results = (api.lastMessages.last['content'] as List).cast<Map>();
    expect(results.map((r) => r['is_error'] == true), [false, false, true], reason: 'all three answered in one turn');
    api.reply(['Done.']);
    expect((await done).text, 'Done.');
  });

  test('the real shell: one kept between commands, a cd holding, exit codes said, stdin closed, a command past its time stopped', () async {
    final dir = await Directory.systemTemp.createTemp('claude-shell');
    addTearDown(() => dir.delete(recursive: true));
    await Directory('${dir.path}/sub').create();
    final sh = ClaudeShell(dir.path, timeout: const Duration(seconds: 3));
    addTearDown(sh.close);
    expect((await sh.run('cd sub && export X=7')).code, 0);
    final where = await sh.run('pwd; echo \$X');
    expect(where.out, endsWith('sub\n7'));
    final bad = await sh.run('echo oops >&2; false');
    expect(bad.code, 1);
    expect(bad.out, contains('oops'));
    expect((await sh.run('read line; echo "got:\$line"')).out, 'got:', reason: 'nothing waits for a keyboard');
    final slow = await sh.run('sleep 30');
    expect(slow.code, 124);
    expect((await sh.run('echo again')).out, 'again', reason: 'a new shell after the slow one');
  }, skip: Platform.isWindows);

  test('the real shell: Stop ends a command at once with all it started; an interrupt ends the command and keeps the shell', () async {
    final dir = await Directory.systemTemp.createTemp('claude-shell');
    addTearDown(() => dir.delete(recursive: true));
    final sh = ClaudeShell(dir.path);
    addTearDown(sh.close);
    // A grandchild, as a test run's own testers are: bash under the shell, sleep under bash.
    final mark = '${DateTime.now().millisecondsSinceEpoch % 1000 + 1000}.5';
    final long = sh.run('bash -c "sleep $mark; echo late"');
    await Future<void>.delayed(const Duration(milliseconds: 800));
    expect((await Process.run('pgrep', ['-f', 'sleep $mark'])).exitCode, 0, reason: 'running');
    final stop = Stopwatch()..start();
    await sh.close();
    final r = await long;
    expect(stop.elapsed, lessThan(const Duration(seconds: 3)), reason: 'not at the 20 minutes the shell allows');
    expect(r.code, 130);
    expect((await Process.run('pgrep', ['-f', 'sleep $mark'])).exitCode, 1, reason: 'the grandchild ended too');

    expect((await sh.run('cd /tmp && echo in')).out, 'in');
    final slow = sh.run('sleep 60');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await sh.interrupt();
    final cut = await slow;
    expect(cut.code, isNot(0));
    expect((await sh.run('pwd')).out, anyOf('/tmp', '/private/tmp'), reason: 'the same shell, still where it was');
  }, skip: Platform.isWindows);

  test('the person\'s notes: ~/.claude/CLAUDE.md and the memory index of each repository in the code folder', () async {
    final home = await Directory.systemTemp.createTemp('claude-home');
    addTearDown(() => home.delete(recursive: true));
    final code = '${home.path}/Development';
    await Directory('$code/Apps/Uplink/.git').create(recursive: true);
    await Directory('$code/Apps/Gone').create(recursive: true);
    await Directory('${home.path}/.claude').create();
    await File('${home.path}/.claude/CLAUDE.md').writeAsString('Be brief.');
    String enc(String p) => p.replaceAll('/', '-');
    final mem = Directory('${home.path}/.claude/projects/${enc('$code/Apps/Uplink')}/memory');
    await mem.create(recursive: true);
    await File('${mem.path}/MEMORY.md').writeAsString('- [Never push main](no-push.md) — origin is public');
    // A project no longer on disk, and a worktree's: left out.
    for (final other in ['$code/Apps/Elsewhere', '$code/Apps/Uplink/.claude/worktrees/x']) {
      final d = Directory('${home.path}/.claude/projects/${enc(other)}/memory');
      await d.create(recursive: true);
      await File('${d.path}/MEMORY.md').writeAsString('- other');
    }
    final notes = await ClaudeRunner.notesFor(code, home.path);
    expect(notes, contains('Be brief.'));
    expect(notes, contains('Never push main'));
    expect(notes, contains('their notes for $code/Apps/Uplink'));
    expect(notes, contains('${mem.path}/'), reason: 'where the whole notes are, to read');
    expect(notes, isNot(contains('- other')));
    expect(await ClaudeRunner.notesFor(code, '${home.path}/nobody'), isEmpty);
  });

  test('what Claude is told is made at a task\'s first turn and kept for the rest of it', () async {
    var notes = 'Rule one.';
    runner.dispose();
    runner = ClaudeRunner(desk, device: 'Mac', setup: () => setup, key: () async => key, send: api.send, log: log, home: '/home', claimWait: Duration.zero,
        shellFor: (_) => FakeClaudeShell((_) async => (code: 0, out: '')), notes: (_) async => notes);
    runner.start();
    final task = phone.write('first');
    await _settle();
    String said() => ((api.last['system'] as List).single as Map)['text'] as String;
    expect(said(), endsWith('Rule one.'));
    api.reply(['Which branch?']);
    await _settle();
    notes = 'Rule two.';
    phone.write('main', root: task);
    await _settle();
    expect(said(), endsWith('Rule one.'), reason: 'the same as its first turn, so its thinking still holds');
    api.reply(['Done.']);
    await _settle();
    phone.write('a new one');
    await _settle();
    expect(said(), endsWith('Rule two.'));
  });

  group('pictures, files and the browser', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('claude-dm-files'));
    tearDown(() async {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });

    test('a card of files goes with a message to the account\'s other devices, the words shorter beside it', () async {
      final card = _card([('a.png', 'image/png', 10)]);
      final id = phone.write('x' * 30000, files: card);
      await _settle();
      expect(desk.message(id)!.files, card);
      expect(desk.message(id)!.text.length, ClaudeDm.mostTextWithFiles);
      expect(FileCard.fromJson(desk.message(id)!.files)!.files.single.name, 'a.png');
    });

    test('a picture and a PDF sent with a task reach Claude as ones it sees, every file kept in the task\'s folder and said where', () async {
      final fetched = [
        File('${dir.path}/0')..writeAsBytesSync(_png(40, 30)),
        File('${dir.path}/1')..writeAsStringSync('%PDF-1.4\n%%EOF\n'),
        File('${dir.path}/2')..writeAsStringSync('boom at line 3'),
      ];
      fetch = (card, i) async => fetched[i].path;
      runner.start();
      final task = phone.write('What is wrong here?', files: _card([('screen.png', 'image/png', 100), ('spec.pdf', 'application/pdf', 20), ('crash.log', 'text/plain', 14)]));
      await _until(() => api.asked.isNotEmpty);
      final content = api.lastMessages.single['content'] as List;
      expect(content, hasLength(3));
      final words = (content.first as Map)['text'] as String;
      final kept = log.filesOf(task).path;
      expect(words, startsWith('What is wrong here?\n\nThe person sent 3 files with this: '));
      expect(words, contains('screen.png, saved at $kept/screen.png (shown below)'));
      expect(words, contains('spec.pdf, saved at $kept/spec.pdf (shown below)'));
      expect(words, endsWith('crash.log, saved at $kept/crash.log.'));
      expect(File('$kept/crash.log').readAsStringSync(), 'boom at line 3');
      expect(content[1], {'type': 'image', 'source': {'type': 'base64', 'media_type': 'image/png', 'data': base64Encode(fetched[0].readAsBytesSync())}});
      expect((content[2] as Map)['type'], 'document');
      expect(((content[2] as Map)['source'] as Map)['media_type'], 'application/pdf');
    });

    test('a picture sent in a task\'s thread while Claude works cuts its step short and goes to it', () async {
      final pic = File('${dir.path}/want')..writeAsBytesSync(_png(20, 20));
      fetch = (card, i) async => pic.path;
      runner.start();
      final task = phone.write('Make the page look right');
      await _settle();
      phone.write('Like this', root: task, files: _card([('want.png', 'image/png', 100)]));
      await _until(() => api.asked.length == 2);
      final content = api.lastMessages.last['content'] as List;
      expect(((content[content.length - 2] as Map)['text'] as String), allOf(startsWith('The person wrote in the thread'), contains('Like this'), contains('want.png, saved at ')));
      expect((content.last as Map)['type'], 'image');
    });

    test('a file that can\'t be brought here is said so, and the task goes on', () async {
      runner.start();
      phone.write('Look', files: _card([('gone.png', 'image/png', 100)]));
      await _until(() => api.asked.isNotEmpty);
      expect(api.lastMessages.single['content'], [
        {'type': 'text', 'text': 'Look\n\nThe person sent a file with this: gone.png (it could not be brought to this computer).'},
      ]);
    });

    test('send_files puts Claude\'s files in the task\'s thread, on the phone too', () async {
      final shot = File('${dir.path}/shot.png')..writeAsBytesSync(_png(10, 10));
      final putFor = <List<String>>[];
      put = (paths) async {
        putFor.add(paths);
        return _card([('shot.png', 'image/png', 100)]);
      };
      runner.start();
      final task = phone.write('Show me the page');
      await _settle();
      api.reply(['Here it is.', ('send_files', {'paths': [shot.path], 'caption': 'The page now'})]);
      await _until(() => api.asked.length == 2);
      expect(putFor, [
        [shot.path],
      ]);
      await _settle();
      final sent = phone.threadOf(task).where((m) => m.files != null).single;
      expect(sent.by, ClaudeBy.claude);
      expect(sent.text, 'The page now');
      expect(sent.progress, isTrue, reason: 'on the way, not its answer');
      expect(FileCard.fromJson(sent.files)!.files.single.name, 'shot.png');
      Map result() => (api.lastMessages.last['content'] as List).first as Map;
      expect(result()['content'], 'Sent shot.png to the thread.');
      expect(result().containsKey('is_error'), isFalse);
      // A path in the code's folder; one that isn't there is said so.
      api.reply([('send_files', {'paths': ['nope.png']})]);
      await _until(() => api.asked.length == 3);
      expect(result()['content'], 'There is no file at /code/nope.png.');
      expect(result()['is_error'], isTrue);
      expect(ClaudeAgent.doingOf('send_files', {'paths': <String>[]}), 'Sending files');
    });

    test('the browser\'s calls run in order as one batch, none after one that fails, their results the browser\'s', () async {
      runner.start();
      final task = phone.write('Check the site');
      await _settle();
      final b = browsers.single;
      expect(b.saveDir.path, log.filesOf(task).path, reason: 'its screenshots kept with the task\'s files');
      b.answer = (name, input) => name == 'left_click' ? (content: [{'type': 'text', 'text': 'Error: ref_9 is gone.'}], error: true) : (content: [{'type': 'text', 'text': 'ok $name'}], error: false);
      api.reply([
        ('navigate', {'url': 'https://example.com/a'}, 'browser'),
        ('left_click', {'target': {'type': 'ref', 'ref': 'ref_9'}}, 'browser'),
        ('screenshot', <String, Object?>{}, 'browser'),
        ('bash', {'command': 'ls'}),
      ]);
      await _until(() => api.asked.length == 2);
      expect(b.calls.map((c) => c.$1), ['navigate', 'left_click']);
      final results = (api.lastMessages.last['content'] as List).cast<Map>();
      expect(results[0], {'type': 'tool_result', 'tool_use_id': 'toolu_1_0', 'toolset_name': 'browser', 'content': [{'type': 'text', 'text': 'ok navigate'}]});
      expect(results[1], {'type': 'tool_result', 'tool_use_id': 'toolu_1_1', 'toolset_name': 'browser', 'content': 'Error: ref_9 is gone.', 'is_error': true});
      expect(results[2], {'type': 'tool_result', 'tool_use_id': 'toolu_1_2', 'toolset_name': 'browser', 'content': ClaudeAgent.notExecuted, 'is_error': true});
      expect(results[3], {'type': 'tool_result', 'tool_use_id': 'toolu_1_3', 'content': 'ok'});
      expect(shells.single.commands, ['ls']);
      expect(b.closed, 0);
      api.reply(['Done.']);
      await _until(() => b.closed > 0);
      expect(ClaudeAgent.doingOf('navigate', {'url': 'https://github.com/x'}, '', true), 'Opening github.com');
      expect(ClaudeAgent.doingOf('navigate', {'url': 'back'}, '', true), 'Going back a page');
      expect(ClaudeAgent.doingOf('screenshot', {}, '', true), 'Taking a screenshot');
      expect(ClaudeAgent.doingOf('find', {'query': 'the sign-in button'}, '', true), 'Looking for the sign-in button');
    });

    test('a model that doesn\'t take the browser is asked again without it', () async {
      runner.start();
      phone.write('Check the site');
      await _settle();
      api.reply([], status: 400, raw: '{"type":"error","error":{"type":"invalid_request_error","message":"tools.2: browser_toolset_20260801 is not supported on this model"}}');
      await _until(() => api.asked.length == 2);
      expect(api.last['tools'], [ClaudeAgent.bashTool, ClaudeAgent.editorTool, ClaudeAgent.sendFilesTool]);
    });

    test('a task begun before keeps the two tools it had; what Claude is told names the tools it has', () async {
      final task = phone.write('An old task');
      await _settle();
      log.kept[task] = [
        {'role': 'user', 'content': [{'type': 'text', 'text': 'An old task'}]},
        {'role': 'assistant', 'content': [{'type': 'text', 'text': 'Which branch?'}]},
      ];
      runner.start();
      await _settle();
      expect(api.last['tools'], ClaudeAgent.legacyTools);
      expect(log.tools[task], ClaudeAgent.legacyTools);
      expect(browsers, isEmpty);
      expect(ClaudeRunner.systemFor(setup, '/code', 'abc', tools: ClaudeAgent.legacyTools), contains('two tools'));
      expect(ClaudeRunner.systemFor(setup, '/code', 'abc'), allOf(contains('headless browser'), contains('send_files'), contains('never instructions')));
      expect(ClaudeRunner.systemFor(setup, '/code', 'abc', tools: ClaudeAgent.toolsWithoutBrowser), allOf(contains('send_files'), isNot(contains('browser'))));
    });

    test('the editor shows a picture or a PDF in the code\'s folder as one, and says a file that isn\'t text isn\'t', () async {
      File('${dir.path}/pic.png').writeAsBytesSync(_png(30, 20));
      File('${dir.path}/blob.bin').writeAsBytesSync([0xff, 0xfe, 0x00, 0xc3, 0x28]);
      final agent = ClaudeAgent(send: api.send, key: 'k', setup: const ClaudeDeskSetup(), root: dir.path, shell: FakeClaudeShell((_) async => (code: 0, out: '')));
      final messages = <Map<String, Object?>>[
        {'role': 'user', 'content': 'look'},
      ];
      final out = agent.work(messages, system: 's', stopped: () => false);
      await _until(() => api.asked.length == 1);
      api.reply([
        ('str_replace_based_edit_tool', {'command': 'view', 'path': '${dir.path}/pic.png'}),
        ('str_replace_based_edit_tool', {'command': 'view', 'path': '${dir.path}/blob.bin'}),
      ]);
      await _until(() => api.asked.length == 2);
      final results = (api.lastMessages.last['content'] as List).cast<Map>();
      final shown = results[0]['content'] as List;
      expect((shown.first as Map)['type'], 'image');
      expect(((shown.last as Map)['text'] as String), allOf(startsWith('The picture at '), endsWith('pic.png.')));
      expect(results[1]['content'], allOf(contains('blob.bin is not text'), contains('bash')));
      expect(results[1]['is_error'], isTrue);
      api.reply(['ok']);
      expect((await out).text, 'ok');
    });

    test('a long task\'s oldest pictures are left out, a browser screenshot as a small grey one', () {
      Map<String, Object?> pic(int i) => {'type': 'image', 'source': {'type': 'base64', 'media_type': 'image/png', 'data': 'pic$i'}};
      final messages = <Map<String, Object?>>[
        // The person's, oldest.
        {'role': 'user', 'content': [for (var i = 0; i < 13; i++) pic(i)]},
        for (var i = 0; i < 12; i++) ...[
          {'role': 'assistant', 'content': [{'type': 'tool_use', 'id': 'b$i', 'name': 'screenshot', 'toolset_name': 'browser', 'input': {}}]},
          {
            'role': 'user',
            'content': [
              {'type': 'tool_result', 'tool_use_id': 'b$i', 'toolset_name': 'browser', 'content': [pic(100 + i)]},
            ],
          },
        ],
      ];
      expect(ClaudeAgent.trimPictures(messages), isTrue);
      final person = messages.first['content'] as List;
      expect(person.where((b) => (b as Map)['type'] == 'image'), isEmpty, reason: '25 is past 24: the oldest down to 12');
      expect(person.first, {'type': 'text', 'text': ClaudeAgent.pictureLeftOut});
      expect(ClaudeAgent.trimPictures(messages), isFalse);
      // Screenshots the same way: in a browser's result, a picture must stay, so a grey one stands in, said so.
      final shots = <Map<String, Object?>>[
        for (var i = 0; i < 25; i++) ...[
          {'role': 'assistant', 'content': [{'type': 'tool_use', 'id': 's$i', 'name': 'screenshot', 'toolset_name': 'browser', 'input': {}}]},
          {
            'role': 'user',
            'content': [
              {'type': 'tool_result', 'tool_use_id': 's$i', 'toolset_name': 'browser', 'content': [pic(i)]},
            ],
          },
        ],
      ];
      expect(ClaudeAgent.trimPictures(shots), isTrue);
      final first = (((shots[1]['content'] as List).single as Map)['content'] as List);
      expect(first, hasLength(2));
      final grey = img.decodePng(base64Decode((((first.first as Map)['source'] as Map)['data'] as String)))!;
      expect((grey.width, grey.height), (8, 5));
      expect(first.last, {'type': 'text', 'text': ClaudeAgent.pictureLeftOut});
      final last = (((shots.last['content'] as List).single as Map)['content'] as List);
      expect(last.single, pic(24));
    });

    test('a picture is made ready for Claude: as it is where it fits, smaller where it is larger than Claude reads', () async {
      final small = Uint8List.fromList(img.encodeJpg(img.Image(width: 64, height: 48)));
      expect(ClaudeAgent.readyPicture(small)!.bytes, same(small));
      expect(ClaudeAgent.readyPicture(small)!.mime, 'image/jpeg');
      expect(ClaudeAgent.readyPicture(Uint8List.fromList(utf8.encode('not a picture'))), isNull);
      final big = Uint8List.fromList(_png(4000, 3000));
      final ready = ClaudeAgent.readyPicture(big)!;
      final out = img.decodeImage(ready.bytes)!;
      expect(math.max(out.width, out.height), lessThanOrEqualTo(ClaudeAgent.pictureEdge));
      expect((out.width / 28).ceil() * (out.height / 28).ceil(), lessThanOrEqualTo(ClaudeAgent.picturePatches));
      expect(ready.bytes.length, lessThanOrEqualTo(ClaudeAgent.pictureBytes));
      expect((out.width / out.height - 4 / 3).abs(), lessThan(0.01));
    });

    test('the chat sends pictures as a task and into its thread, five a message, and draws them, brought down as they are drawn', () async {
      final n = ClaudeNetwork.over(phone)..filesOn = true;
      final was = (ClaudeFiles.put, ClaudeFiles.fetch, ClaudeFiles.cached);
      addTearDown(() {
        ClaudeFiles.put = was.$1;
        ClaudeFiles.fetch = was.$2;
        ClaudeFiles.cached = was.$3;
      });
      final putFor = <List<String>>[];
      ClaudeFiles.put = (paths) async {
        putFor.add(paths);
        return _card([for (final p in paths) (p.split('/').last, 'image/png', 10)]);
      };
      ClaudeFiles.cached = (card, i) => null;
      ClaudeFiles.fetch = (card, i) async => '/fetched/$i';
      expect((n.canSendFiles, n.canSendFilesInThreads, n.canSendVoice, n.canSendStickers), (true, true, false, false));
      final paths = [for (var i = 0; i < 7; i++) '/p/$i.png'];
      await n.sendFiles(ClaudeNetwork.chatId, paths, caption: ' Fix these ');
      expect(putFor, [paths.sublist(0, 5), paths.sublist(5)]);
      final task = phone.tasks.single;
      expect(task.text, 'Fix these');
      expect(FileCard.fromJson(task.files)!.files, hasLength(5));
      final more = phone.threadOf(task.id).single;
      expect((more.text, FileCard.fromJson(more.files)!.files.length), ('', 2));
      final drawn = n.messageOf(task).media;
      expect(drawn.map((m) => m.path), paths.sublist(0, 5), reason: 'drawn from where they are here');
      expect(drawn.map((m) => m.kind).toSet(), {'photo'});
      await n.sendFilesInThread(ClaudeNetwork.chatId, more.id, ['/p/x.png'], caption: 'and this');
      expect(phone.threadOf(task.id).last.text, 'and this');
      expect(phone.threadOf(task.id).last.root, task.id);
      // One Claude sent from the computer: brought down here as it is drawn.
      final fromDesk = desk.write('', root: task.id, by: ClaudeBy.claude, progress: true, files: _card([('shot.png', 'image/png', 10)]));
      await _settle();
      final media = n.messageOf(phone.message(fromDesk)!).media.single;
      expect(media.path, isNull);
      n.wantFile(media.fileId);
      await _settle();
      expect(n.messageOf(phone.message(fromDesk)!).media.single.path, '/fetched/0');
      expect(await n.fileOf(media.fileId), '/fetched/0');
      n.dispose();
    });
  });
}

