/// Claude working on a task, straight from the Anthropic API (Matt, 2026-12-09: "I want this all to be driven from the
/// anthropic API not from claude-code or claude desktop"): the Messages API asked in a loop with two tools that run
/// here, on the computer, in the folder of the person's code: Anthropic's bash tool (one shell, kept between commands,
/// so a `cd` holds) and its text editor tool (view, create, str_replace, insert), confined to that folder.
///
/// **What it may do.** Whatever the shell can, less what Settings › Claude turns off: a command that pushes, opens or
/// merges a pull request, or releases, is refused here when its switch is off ([ClaudeDeskSetup.refusal]), and Claude
/// is told so.
///
/// **The conversation** (every turn as Anthropic sent it, thinking and compaction included, and every tool's answer)
/// is the task's, kept by [ClaudeRunner] on this computer, so a reply in the task's thread carries on with all of it.
/// Long ones are compacted by Anthropic (compact-2026-01-12); what is sent stays append-only, as its thinking needs.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../platform_info.dart';
import 'claude_runner.dart' show ClaudeDeskSetup;

/// Anthropic asked: the status and the body. The same shape as the circles' Claude ([ClaudeHost.send]).
typedef ClaudeApiSend = Future<({int status, String body})> Function(String method, Uri url, Map<String, String> headers, String? body);

/// What one turn of work came to.
class ClaudeOutcome {
  ClaudeOutcome({required this.text, required this.cost, this.error = false, this.overBudget = false, this.refused = false});

  /// What Claude said at the end, for the thread; or why it couldn't go on, in the person's words.
  final String text;

  /// What this turn cost, in US dollars, from Anthropic's count of the tokens.
  final double cost;

  /// It failed: the key refused, Anthropic not reached, out of credit.
  final bool error;

  /// It stopped at Settings › Claude's limit for one reply.
  final bool overBudget;

  /// Anthropic declined it.
  final bool refused;
}

/// Asks Anthropic and runs Claude's tools, until Claude has nothing more to do.
class ClaudeAgent {
  ClaudeAgent({required this.send, required this.key, required this.setup, required this.root, required this.shell, this.maxRounds = 250});

  static const api = 'https://api.anthropic.com';
  static const version = '2026-10-21';

  final ClaudeApiSend send;
  final String key;
  final ClaudeDeskSetup setup;

  /// The folder of the person's code: where the shell starts, and the only place the editor reaches.
  final String root;

  /// The task's shell.
  final ClaudeShell shell;

  /// The most rounds of asking in one turn, whatever the budget.
  final int maxRounds;

  /// The model's id, from Settings › Claude's word for it.
  static String modelOf(String word) => switch (word) {
        'sonnet' => 'claude-sonnet-5-5',
        'haiku' => 'claude-haiku-5-5',
        _ => 'claude-opus-5-5',
      };

  /// US dollars a million tokens: input, output, cache read, cache write (5 minutes).
  static ({double input, double output, double read, double write}) priceOf(String model) => switch (model) {
        'claude-sonnet-5-5' => (input: 2.0, output: 10.0, read: 0.10, write: 2.5),
        'claude-haiku-5-5' => (input: 0.10, output: 0.50, read: 0.01, write: 0.125),
        _ => (input: 4.0, output: 20.0, read: 0.20, write: 5.0),
      };

  /// What one answer's usage cost.
  static double costOf(String model, Object? usage) {
    if (usage is! Map) return 0;
    double n(String k) => usage[k] is num ? (usage[k] as num).toDouble() : 0;
    final p = priceOf(model);
    return (n('input_tokens') * p.input + n('output_tokens') * p.output + n('cache_read_input_tokens') * p.read + n('cache_creation_input_tokens') * p.write) / 1e6;
  }

  static const tools = [
    {'type': 'bash_20250124', 'name': 'bash'},
    {'type': 'text_editor_20250728', 'name': 'str_replace_based_edit_tool'},
  ];

  /// Works on [messages] (the task's conversation, its newest a message from the person) until Claude is done, the
  /// budget is spent or [stopped] says so. [messages] grows as it goes: every answer and every tool's result, in order;
  /// [saved] is told after each round, so the conversation is kept as it grows. [doing] hears what it is doing now.
  ///
  /// [said] hears what Claude says on the way, with its steps (its word on how it is going, for the thread); the
  /// outcome is then only its last words, not said again. [heard] is asked after each step for what the person has
  /// written since, which goes to Claude with the step's results.
  Future<ClaudeOutcome> work(
    List<Map<String, Object?>> messages, {
    required String system,
    required bool Function() stopped,
    void Function(String doing)? doing,
    void Function()? saved,
    void Function(String text)? said,
    List<String> Function()? heard,
    Future<void> Function()? poked,
  }) async {
    final model = modelOf(setup.model);
    final fallback = model != 'claude-haiku-5-5';
    final headers = {
      'x-api-key': key,
      'anthropic-version': version,
      'content-type': 'application/json',
      // Long conversations compacted by Anthropic; a refusal on the newest models answered by an older one.
      'anthropic-beta': ['compact-2026-01-12', if (fallback) 'server-side-fallback-2026-07-01'].join(','),
    };
    var cost = 0.0;
    // Its newest words not yet in the thread: kept for the end, where it ends without any.
    var lastText = '';
    for (var round = 0; round < maxRounds; round++) {
      if (stopped()) return ClaudeOutcome(text: '', cost: cost);
      if (cost >= setup.budget) {
        return ClaudeOutcome(
          text: '${lastText.isEmpty ? '' : '$lastText\n\n'}I stopped at the \$${setup.budget.toStringAsFixed(0)} limit for one reply (Settings › Claude). Carry on?',
          cost: cost,
          overBudget: true,
        );
      }
      final body = <String, Object?>{
        'model': model,
        'max_tokens': 16000,
        'system': [
          {'type': 'text', 'text': system, 'cache_control': {'type': 'ephemeral'}},
        ],
        'tools': tools,
        'messages': messages,
        'thinking': {'type': 'adaptive'},
        'output_config': {'effort': 'high'},
        'context_management': {
          'edits': [
            {'type': 'compact_20260112'},
          ],
        },
        // The conversation so far cached as it grows: each round reads what the last one wrote.
        'cache_control': {'type': 'ephemeral'},
        if (fallback) 'fallbacks': 'default',
      };
      // Between its steps it thinks, Anthropic answering: said, so the line isn't left on a step that is over.
      doing?.call('Thinking');
      ({int status, String body}) r;
      try {
        final call = send('POST', Uri.parse('$api/v1/messages'), headers, jsonEncode(body));
        final poke = poked?.call();
        final got = poke == null
            ? await call
            // The person writing in the thread, or Stop, ends the wait (Matt, 2026-12-10: "have the ability to stop or
            // send messages in a thread to interrupt"): the answer, when it comes, is let go.
            : await Future.any<({int status, String body})?>([call, poke.then((_) => null)]);
        if (got == null) {
          unawaited(call.then((_) {}, onError: (_) {}));
          if (stopped()) return ClaudeOutcome(text: '', cost: cost);
          final more = heard?.call() ?? const <String>[];
          if (more.isNotEmpty) {
            _addToLast(messages, 'The person wrote in the thread, and your step was cut short so you read it now:\n\n${more.join('\n\n')}');
            saved?.call();
          }
          continue;
        }
        r = got;
      } catch (_) {
        return ClaudeOutcome(text: 'I couldn\'t reach Anthropic from this computer. Reply to try again.', cost: cost, error: true);
      }
      if (r.status == 401 || r.status == 403) {
        return ClaudeOutcome(text: 'Anthropic refused the API key on this computer. Give it a new one in Settings › Claude, then reply here to try again.', cost: cost, error: true);
      }
      if (r.status == 400 && r.body.contains('credit')) {
        return ClaudeOutcome(text: 'The Anthropic account is out of credit. Top it up at console.anthropic.com, then reply here to try again.', cost: cost, error: true);
      }
      if (r.status == 429 || r.status == 529 || r.status >= 500) {
        // Busy: wait and ask again, a few times.
        await Future<void>.delayed(Duration(seconds: math.min(60, 5 * (round + 1))));
        if (round < maxRounds - 1) continue;
      }
      if (r.status != 200) {
        return ClaudeOutcome(text: 'Anthropic answered ${r.status}: ${_errorOf(r.body)}. Reply to try again.', cost: cost, error: true);
      }
      final Map<String, Object?> j;
      try {
        j = (jsonDecode(r.body) as Map).cast<String, Object?>();
      } catch (_) {
        return ClaudeOutcome(text: 'I couldn\'t read Anthropic\'s answer. Reply to try again.', cost: cost, error: true);
      }
      cost += costOf('${j['model'] ?? model}', j['usage']);
      final content = j['content'] is List ? (j['content'] as List).whereType<Map>().map((b) => b.cast<String, Object?>()).toList() : <Map<String, Object?>>[];
      // Its turn exactly as it came: thinking, compaction and fallback blocks are read again next time.
      messages.add({'role': 'assistant', 'content': content});
      saved?.call();
      final text = [for (final b in content) if (b['type'] == 'text' && b['text'] is String) b['text'] as String].join('\n').trim();
      if (text.isNotEmpty) lastText = text;
      final stop = j['stop_reason'];
      if (stop == 'refusal') {
        return ClaudeOutcome(text: 'Anthropic declined to carry on with this task.', cost: cost, refused: true);
      }
      final uses = [for (final b in content) if (b['type'] == 'tool_use') b];
      // Words with its steps: said in the thread now, as how it is going.
      if (uses.isNotEmpty && text.isNotEmpty && said != null) {
        said(text);
        lastText = '';
      }
      if (uses.isEmpty) {
        if (stop == 'max_tokens') {
          messages.add({'role': 'user', 'content': 'Your last reply was cut off at the length limit. Carry on from where it stopped.'});
          saved?.call();
          continue;
        }
        return ClaudeOutcome(text: lastText, cost: cost);
      }
      final results = <Map<String, Object?>>[];
      var cut = false;
      for (final u in uses) {
        final input = u['input'] is Map ? (u['input'] as Map).cast<String, Object?>() : const <String, Object?>{};
        doing?.call(doingOf('${u['name']}', input, root));
        ({String out, bool error}) res;
        if (stopped()) {
          res = (out: 'Stopped by the person.', error: true);
        } else if (cut) {
          res = (out: 'Not run: the person wrote in the thread first.', error: true);
        } else {
          // The person writing meanwhile stops the command (and what it started), so their words come to you now, not
          // after a long build or test run.
          var over = false, hit = false;
          unawaited(poked?.call().then((_) {
            if (over) return;
            hit = true;
            unawaited(shell.interrupt());
          }));
          res = await _use('${u['name']}', input);
          over = true;
          if (hit && !stopped()) {
            cut = true;
            res = (out: '${res.out}\n(Interrupted: the person wrote in the thread.)', error: true);
          }
        }
        results.add({'type': 'tool_result', 'tool_use_id': u['id'], 'content': res.out, if (res.error) 'is_error': true});
      }
      // What the person wrote meanwhile, with the results: Claude reads it before its next step.
      final more = stopped() ? const <String>[] : heard?.call() ?? const <String>[];
      messages.add({
        'role': 'user',
        'content': [
          ...results,
          if (more.isNotEmpty) {'type': 'text', 'text': 'The person wrote in the thread while you worked:\n\n${more.join('\n\n')}'},
        ],
      });
      saved?.call();
    }
    return ClaudeOutcome(text: '${lastText.isEmpty ? '' : '$lastText\n\n'}I stopped after $maxRounds steps. Carry on?', cost: cost, overBudget: true);
  }

  static String _errorOf(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map && j['error'] is Map && (j['error'] as Map)['message'] is String) return (j['error'] as Map)['message'] as String;
    } catch (_) {}
    return body.length > 200 ? body.substring(0, 200) : body;
  }

  Future<({String out, bool error})> _use(String name, Map<String, Object?> input) async {
    try {
      if (name == 'bash') return await _bash(input);
      if (name == 'str_replace_based_edit_tool') return await _edit(input);
      return (out: 'There is no tool called $name here.', error: true);
    } catch (e) {
      return (out: 'Error: $e', error: true);
    }
  }

  Future<({String out, bool error})> _bash(Map<String, Object?> input) async {
    if (input['restart'] == true) {
      await shell.restart();
      return (out: 'The shell was restarted.', error: false);
    }
    final command = '${input['command'] ?? ''}';
    if (command.trim().isEmpty) return (out: 'No command was given.', error: true);
    final no = setup.refusal(command);
    if (no != null) return (out: no, error: true);
    final r = await shell.run(command);
    final out = cut(r.out.isEmpty ? '(no output)' : r.out);
    return (out: r.code == 0 ? out : '$out\n(exit code ${r.code})', error: false);
  }

  /// [text] added to the person's last message (tool results, or their words), so turns still alternate.
  static void _addToLast(List<Map<String, Object?>> messages, String text) {
    final block = {'type': 'text', 'text': text};
    final last = messages.lastOrNull;
    if (last == null || last['role'] != 'user') {
      messages.add({'role': 'user', 'content': [block]});
      return;
    }
    final c = last['content'];
    last['content'] = [
      if (c is String) {'type': 'text', 'text': c} else if (c is List) ...c,
      block,
    ];
  }

  /// Output too long for the conversation: its start and its end, the middle said to be left out.
  static String cut(String s, [int most = 30000]) {
    if (s.length <= most) return s;
    final half = most ~/ 2;
    return '${s.substring(0, half)}\n\n… ${s.length - most} characters left out …\n\n${s.substring(s.length - half)}';
  }

  /// [path] made whole and checked to be in [root], following links; null where it isn't.
  String? inside(String path) {
    if (path.isEmpty || path.contains('\u0000')) return null;
    final whole = path.startsWith('/') ? path : '$root/$path';
    final parts = <String>[];
    for (final p in whole.split('/')) {
      if (p.isEmpty || p == '.') continue;
      if (p == '..') {
        if (parts.isEmpty) return null;
        parts.removeLast();
      } else {
        parts.add(p);
      }
    }
    final clean = '/${parts.join('/')}';
    // Where it really is, through links, as far as it exists.
    var real = clean;
    var probe = clean;
    var rest = '';
    while (probe.isNotEmpty && probe != '/') {
      final type = FileSystemEntity.typeSync(probe, followLinks: false);
      if (type != FileSystemEntityType.notFound) {
        try {
          real = '${File(probe).resolveSymbolicLinksSync()}$rest';
        } catch (_) {
          return null;
        }
        break;
      }
      final at = probe.lastIndexOf('/');
      rest = '${probe.substring(at)}$rest';
      probe = probe.substring(0, at);
    }
    String rootReal;
    try {
      rootReal = Directory(root).resolveSymbolicLinksSync();
    } catch (_) {
      rootReal = root;
    }
    return real == rootReal || real.startsWith('$rootReal/') ? clean : null;
  }

  Future<({String out, bool error})> _edit(Map<String, Object?> input) async {
    final command = '${input['command'] ?? ''}';
    final path = inside('${input['path'] ?? ''}');
    if (path == null) return (out: 'That path is outside $root, the folder of the code. Only files in it can be read or changed here.', error: true);
    switch (command) {
      case 'view':
        if (await Directory(path).exists()) {
          final names = <String>[];
          await for (final e in Directory(path).list()) {
            final n = e.path.substring(path.length + 1);
            if (n.startsWith('.')) continue;
            names.add(e is Directory ? '$n/' : n);
            if (names.length >= 500) break;
          }
          names.sort();
          return (out: names.isEmpty ? '(empty folder)' : names.join('\n'), error: false);
        }
        final f = File(path);
        if (!await f.exists()) return (out: 'There is no file at $path.', error: true);
        final lines = const LineSplitter().convert(await f.readAsString());
        var from = 1, to = lines.length;
        final range = input['view_range'];
        if (range is List && range.length == 2 && range[0] is int && range[1] is int) {
          from = math.max(1, range[0] as int);
          to = (range[1] as int) == -1 ? lines.length : math.min(lines.length, range[1] as int);
        }
        final shown = [for (var i = from; i <= to; i++) '$i\t${lines[i - 1]}'].join('\n');
        return (out: cut(shown.isEmpty ? '(empty file)' : shown), error: false);
      case 'create':
        final text = '${input['file_text'] ?? ''}';
        final f = File(path);
        await f.parent.create(recursive: true);
        await f.writeAsString(text);
        return (out: 'Wrote $path.', error: false);
      case 'str_replace':
        final f = File(path);
        if (!await f.exists()) return (out: 'There is no file at $path.', error: true);
        final s = await f.readAsString();
        final old = '${input['old_str'] ?? ''}';
        if (old.isEmpty) return (out: 'old_str is empty.', error: true);
        final first = s.indexOf(old);
        if (first < 0) return (out: 'old_str was not found in $path.', error: true);
        if (s.indexOf(old, first + 1) >= 0) return (out: 'old_str is in $path more than once; give more of the text around it.', error: true);
        await f.writeAsString(s.replaceRange(first, first + old.length, '${input['new_str'] ?? ''}'));
        return (out: 'Changed $path.', error: false);
      case 'insert':
        final f = File(path);
        if (!await f.exists()) return (out: 'There is no file at $path.', error: true);
        final lines = const LineSplitter().convert(await f.readAsString());
        final at = input['insert_line'] is int ? input['insert_line'] as int : -1;
        if (at < 0 || at > lines.length) return (out: 'insert_line must be from 0 to ${lines.length}.', error: true);
        lines.insertAll(at, const LineSplitter().convert('${input['insert_text'] ?? ''}'));
        await f.writeAsString('${lines.join('\n')}\n');
        return (out: 'Inserted into $path.', error: false);
    }
    return (out: 'The editor has no command "$command".', error: true);
  }

  /// A tool's use in a few words: "Running flutter test", "Editing ui/tldr.dart".
  static String doingOf(String tool, Map<String, Object?> input, [String root = '']) {
    String short(Object? s, [int most = 60]) {
      final t = '${s ?? ''}'.split('\n').first.trim();
      return t.length > most ? '${t.substring(0, most - 1)}…' : t;
    }

    String file(Object? p) {
      final parts = '${p ?? ''}'.split('/').where((x) => x.isNotEmpty).toList();
      return parts.length <= 2 ? parts.join('/') : parts.sublist(parts.length - 2).join('/');
    }

    if (tool == 'bash') return input['restart'] == true ? 'Restarting the shell' : 'Running ${short(input['command'])}';
    if (tool == 'str_replace_based_edit_tool') {
      return switch (input['command']) {
        'view' => 'Reading ${file(input['path'])}',
        'create' => 'Writing ${file(input['path'])}',
        _ => 'Editing ${file(input['path'])}',
      };
    }
    return 'Using $tool';
  }

  /// Anthropic asked over HTTP, waiting as long as a long answer takes.
  static Future<({int status, String body})> http(String method, Uri url, Map<String, String> headers, String? body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.openUrl(method, url);
      headers.forEach(req.headers.set);
      if (body != null) {
        final bytes = utf8.encode(body);
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      final res = await req.close().timeout(const Duration(minutes: 10));
      final text = await res.transform(utf8.decoder).join().timeout(const Duration(minutes: 10));
      return (status: res.statusCode, body: text);
    } finally {
      client.close(force: true);
    }
  }
}

/// The task's shell: one, kept between commands, so what one does (a `cd`, a variable) holds for the next; started as
/// a login shell in [dir], so the PATH is the person's own (flutter, gh, node).
class ClaudeShell {
  ClaudeShell(this.dir, {this.timeout = const Duration(minutes: 20)});
  final String dir;
  final Duration timeout;

  Process? _p;
  final _out = StringBuffer();
  Completer<void>? _wake;

  /// Counted up each time the shell is ended ([restart]): a command waiting on one that was ended stops waiting.
  int _ended = 0;

  Future<void> _start() async {
    final sh = PlatformInfo.isWindows ? 'bash' : (PlatformInfo.environment['SHELL'] ?? '/bin/zsh');
    final p = await Process.start(sh, ['-l'], workingDirectory: dir, environment: {'TERM': 'dumb', 'GIT_TERMINAL_PROMPT': '0', 'GIT_PAGER': 'cat', 'PAGER': 'cat'});
    void heard(String s) {
      _out.write(s);
      _wake?.complete();
      _wake = null;
    }

    p.stdout.transform(utf8.decoder).listen(heard);
    p.stderr.transform(utf8.decoder).listen(heard);
    _p = p;
  }

  /// Runs [command]; its output and exit code. A command that runs past [timeout] is stopped with the shell.
  Future<({int code, String out})> run(String command) async {
    _inRun = true;
    try {
      return await _run(command);
    } finally {
      _inRun = false;
    }
  }

  bool _inRun = false;

  Future<({int code, String out})> _run(String command) async {
    if (_p == null) await _start();
    final mark = '__uplink_${DateTime.now().microsecondsSinceEpoch}_${math.Random().nextInt(1 << 30)}__';
    final ended = _ended;
    _out.clear();
    // stdin from nowhere, so nothing waits for a keyboard; the end marked with the exit code.
    _p!.stdin.writeln('{\n$command\n} < /dev/null 2>&1; echo "$mark \$?"');
    final until = DateTime.now().add(timeout);
    while (true) {
      final s = _out.toString();
      final at = s.indexOf(mark);
      if (at >= 0) {
        final code = int.tryParse(s.substring(at + mark.length).trim().split(RegExp(r'\s')).first) ?? 0;
        return (code: code, out: s.substring(0, at).trimRight());
      }
      // The shell was ended meanwhile (the task stopped, or an interrupt that its command outlived): over now, not at
      // the timeout, so the task gives back its place at once (Matt, 2026-12-10: "it also feels like claude drops off
      // after multiple sessions are started").
      if (_ended != ended) return (code: 130, out: '${_out.toString().trimRight()}\n(stopped)'.trimLeft());
      final left = until.difference(DateTime.now());
      if (left.isNegative) {
        final had = _out.toString();
        await restart();
        return (code: 124, out: '$had\n(stopped after ${timeout.inMinutes} minutes; the shell was restarted)');
      }
      _wake = Completer<void>();
      await _wake!.future.timeout(left < const Duration(seconds: 1) ? left : const Duration(seconds: 1), onTimeout: () {});
    }
  }

  /// Ends this shell; the next command starts a new one in [dir].
  Future<void> restart() async {
    final p = _p;
    _p = null;
    _ended++;
    _wake?.complete();
    _wake = null;
    if (p == null) return;
    try {
      // Everything the shell started, however deep (a test run's own testers, a build's compilers), then the shell:
      // its children alone left the rest running on after a task was stopped.
      await killTree(p.pid);
      p.kill(ProcessSignal.sigkill);
    } catch (_) {}
  }

  /// Stops the command running now, and all it started, keeping the shell (where it is, what it was told): the
  /// person wrote in the thread meanwhile. Where the command is the shell's own loop and goes on, the shell is ended.
  Future<void> interrupt() async {
    final p = _p;
    if (p == null) return;
    try {
      await killTree(p.pid, self: false);
    } catch (_) {}
    final ended = _ended;
    await Future<void>.delayed(const Duration(seconds: 3));
    if (_ended == ended && identical(_p, p) && _busy) await restart();
  }

  /// Whether a command is running ([run] waits on it).
  bool get _busy => _inRun;

  /// Kills every process under [pid], deepest first, and [pid] too where [self]. Read from one listing of every
  /// process and its parent (`ps`), on macOS and Linux; Windows' processes are left to the shell's own end.
  static Future<void> killTree(int pid, {bool self = true}) async {
    if (PlatformInfo.isWindows) return;
    final r = await Process.run('ps', ['-A', '-o', 'pid=,ppid=']);
    final kids = <int, List<int>>{};
    for (final line in '${r.stdout}'.split('\n')) {
      final f = line.trim().split(RegExp(r'\s+'));
      if (f.length < 2) continue;
      final c = int.tryParse(f[0]), parent = int.tryParse(f[1]);
      if (c != null && parent != null) (kids[parent] ??= []).add(c);
    }
    final order = <int>[];
    void walk(int p) {
      for (final c in kids[p] ?? const <int>[]) {
        walk(c);
        order.add(c);
      }
    }

    walk(pid);
    if (self) order.add(pid);
    for (final p in order) {
      Process.killPid(p, ProcessSignal.sigkill);
    }
  }

  /// The shell and what it runs, ended (a task stopped).
  Future<void> close() => restart();
}

/// Kept for tests: the shell's commands answered by [answer].
@visibleForTesting
class FakeClaudeShell extends ClaudeShell {
  FakeClaudeShell(this.answer) : super('/');
  final Future<({int code, String out})> Function(String command) answer;
  final commands = <String>[];
  @override
  Future<({int code, String out})> run(String command) {
    commands.add(command);
    return answer(command);
  }

  @override
  Future<void> restart() async {}

  @override
  Future<void> interrupt() async {}
}
