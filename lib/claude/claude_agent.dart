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
///
/// **Pictures, a browser, files to the thread** (Matt, 2026-12-10: "Add the ability for the Claude plugin to view and
/// send images in chat for more robust prompting in addition to being able to run headless browsers for taking
/// screenshots (dont roll out a custom feature for the last just use claudes existing functionality through anthropics
/// API)"). Pictures and PDFs the person sends with a message reach Claude as they are (images and documents in their
/// turn, by ClaudeRunner); the editor's view shows Claude a picture or a PDF in the code's folder; Anthropic's browser
/// use tool (browser_toolset_20260801) has its members run in a headless Chrome here (lib/claude/claude_browser.dart);
/// and [sendFilesTool] puts files (a screenshot, a picture it made) in the task's thread. A task begun before these
/// carries on with the tools it had ([legacyTools]), its conversation naming no others.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../aside.dart';
import '../platform_info.dart';
import 'claude_browser.dart' show ClaudeBrowsing;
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

/// What the person wrote in a task's thread since it was last asked: their words, and what they sent with them as
/// blocks for Claude (pictures, PDFs, and where each file was saved).
typedef ClaudeHeard = ({List<String> words, List<Map<String, Object?>> blocks});

/// Asks Anthropic and runs Claude's tools, until Claude has nothing more to do.
class ClaudeAgent {
  ClaudeAgent({
    required this.send,
    required this.key,
    required this.setup,
    required this.root,
    required this.shell,
    this.browser,
    this.share,
    this.maxRounds = 250,
    this.reachTries = 8,
    this.reachWait = reachWaitOf,
  });

  static const api = 'https://api.anthropic.com';
  static const version = '2026-10-21';

  final ClaudeApiSend send;
  final String key;
  final ClaudeDeskSetup setup;

  /// The folder of the person's code: where the shell starts, and the only place the editor reaches.
  final String root;

  /// The task's shell.
  final ClaudeShell shell;

  /// Where the browser toolset's members are run: the task's headless Chrome; null where there is none.
  final ClaudeBrowsing? browser;

  /// Puts the files at the paths in the task's thread, the words with them; what to tell Claude it did (send_files).
  final Future<String> Function(List<String> paths, String caption)? share;

  /// The most rounds of asking in one turn, whatever the budget.
  final int maxRounds;

  /// How many times in a row Anthropic may not be reached (no network, a connection dropped or timed out, the
  /// computer asleep) before the task gives up; and how long it waits before the [n]th next try. Asked again, a dropped
  /// connection is made anew (Matt, 2026-12-10: "Claude sometimes times out connections to the macbook running it and
  /// doesn't attempt to reconnect so some processes hang forever"): two tasks had failed at once on one blip.
  final int reachTries;
  final Duration Function(int n) reachWait;

  /// 5, 10, 20 and 40 seconds, then a minute each time: about four minutes in all over [reachTries] of 8.
  static Duration reachWaitOf(int n) => Duration(seconds: math.min(60, 5 << math.min(n, 4)));

  /// The model's id, from Settings › Claude's word for it.
  static String modelOf(String word) => switch (word) {
        'fable' => 'claude-fable-5-2',
        'sonnet' => 'claude-sonnet-5-5',
        'haiku' => 'claude-haiku-5-5',
        _ => 'claude-opus-5-5',
      };

  /// US dollars a million tokens: input, output, cache read, cache write (5 minutes).
  static ({double input, double output, double read, double write}) priceOf(String model) => switch (model) {
        'claude-fable-5-2' => (input: 8.0, output: 40.0, read: 0.20, write: 10.0),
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

  static const bashTool = {'type': 'bash_20250124', 'name': 'bash'};
  static const editorTool = {'type': 'text_editor_20250728', 'name': 'str_replace_based_edit_tool'};

  /// Anthropic's browser use tool, all of whose members but the four optional ones are on; run here
  /// (lib/claude/claude_browser.dart).
  static const browserTool = {'type': 'browser_toolset_20260801'};

  /// Files from this computer to the task's thread.
  static const sendFilesTool = {
    'name': 'send_files',
    'description': 'Sends files from this computer to the person: they appear in this task\'s thread of the Claude chat, '
        'on their phone and their other devices, as pictures where they are pictures. Use it for a screenshot (the browser '
        'keeps each one it takes and says where), a picture or chart you made, a PDF, a log or any other file the person '
        'should see or asked for. Up to 5 files at a time.',
    'input_schema': {
      'type': 'object',
      'properties': {
        'paths': {
          'type': 'array',
          'items': {'type': 'string'},
          'minItems': 1,
          'maxItems': 5,
          'description': 'The files: absolute paths, or paths in the code\'s folder.',
        },
        'caption': {'type': 'string', 'description': 'Words to go with them in the thread; may be left out.'},
      },
      'required': ['paths'],
    },
  };

  /// The tools of a task begun before the browser and send_files.
  static const legacyTools = [bashTool, editorTool];

  /// Every tool, the browser too.
  static const tools = [bashTool, editorTool, browserTool, sendFilesTool];

  /// The tools, less the browser: on a computer with no Chrome.
  static const toolsWithoutBrowser = [bashTool, editorTool, sendFilesTool];

  /// The exact words a browser call gets that was not run because one before it in the same turn failed.
  static const notExecuted = 'Not executed: an earlier action in this turn failed.';

  /// Works on [messages] (the task's conversation, its newest a message from the person) until Claude is done, the
  /// budget is spent or [stopped] says so. [messages] grows as it goes: every answer and every tool's result, in order;
  /// [saved] is told after each round, so the conversation is kept as it grows. [doing] hears what it is doing now.
  ///
  /// [said] hears what Claude says on the way, with its steps (its word on how it is going, for the thread); the
  /// outcome is then only its last words, not said again. [heard] is asked after each step for what the person has
  /// written since, which goes to Claude with the step's results. [tools] are the ones the task has ([tools] where
  /// null).
  Future<ClaudeOutcome> work(
    List<Map<String, Object?>> messages, {
    required String system,
    required bool Function() stopped,
    void Function(String doing)? doing,
    void Function()? saved,
    void Function(String text)? said,
    Future<ClaudeHeard> Function()? heard,
    Future<void> Function()? poked,
    List<Map<String, Object?>>? tools,
    String model = '',
    String effort = '',
  }) async {
    var using = tools ?? ClaudeAgent.tools;
    final chosen = model;
    model = modelOf(ClaudeDeskSetup.models.contains(chosen) ? chosen : setup.model);
    final depth = ClaudeDeskSetup.efforts.contains(effort) ? effort : setup.effort;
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
    // How many times in a row Anthropic could not be reached.
    var unreached = 0;
    for (var round = 0; round < maxRounds; round++) {
      if (stopped()) return ClaudeOutcome(text: '', cost: cost);
      if (cost >= setup.budget) {
        return ClaudeOutcome(
          text: '${lastText.isEmpty ? '' : '$lastText\n\n'}I stopped at the \$${setup.budget.toStringAsFixed(0)} limit for one reply (Settings › Claude). Carry on?',
          cost: cost,
          overBudget: true,
        );
      }
      // A long task's pictures: the oldest left out, so what is sent stays small.
      if (trimPictures(messages)) saved?.call();
      // An empty text block, which Anthropic refuses every time after (a task taken up again with no new words).
      if (dropEmptyText(messages)) saved?.call();
      final body = <String, Object?>{
        'model': model,
        'max_tokens': 16000,
        'system': [
          {'type': 'text', 'text': system, 'cache_control': {'type': 'ephemeral'}},
        ],
        'tools': using,
        'messages': messages,
        'thinking': {'type': 'adaptive'},
        'output_config': {'effort': depth},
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
          final more = await heard?.call();
          if (more != null && (more.words.isNotEmpty || more.blocks.isNotEmpty)) {
            _addToLast(messages, 'The person wrote in the thread, and your step was cut short so you read it now:\n\n${more.words.join('\n\n')}', more.blocks);
            saved?.call();
          }
          continue;
        }
        r = got;
      } catch (_) {
        // Not reached, or the connection dropped or timed out on the way: asked again on a new one after a while, the
        // person writing or Stop cutting the wait short.
        if (++unreached >= reachTries) {
          return ClaudeOutcome(text: 'I couldn\'t reach Anthropic from this computer, after trying for a few minutes. Reply to try again.', cost: cost, error: true);
        }
        doing?.call('Reconnecting to Anthropic');
        final wait = Future<void>.delayed(reachWait(unreached - 1));
        final poke = poked?.call();
        await (poke == null ? wait : Future.any<void>([wait, poke]));
        if (stopped()) return ClaudeOutcome(text: '', cost: cost);
        final more = await heard?.call();
        if (more != null && (more.words.isNotEmpty || more.blocks.isNotEmpty)) {
          _addToLast(messages, 'The person wrote in the thread:\n\n${more.words.join('\n\n')}', more.blocks);
          saved?.call();
        }
        continue;
      }
      unreached = 0;
      if (r.status == 401 || r.status == 403) {
        return ClaudeOutcome(text: 'Anthropic refused the API key on this computer. Give it a new one in Settings › Claude, then reply here to try again.', cost: cost, error: true);
      }
      if (r.status == 400 && r.body.contains('credit')) {
        return ClaudeOutcome(text: 'The Anthropic account is out of credit. Top it up at console.anthropic.com, then reply here to try again.', cost: cost, error: true);
      }
      // A model that doesn't take the browser: without it, where the conversation has no browser call yet.
      if (r.status == 400 && r.body.contains('browser_toolset') && using.contains(browserTool) && !_usedBrowser(messages)) {
        using = [for (final t in using) if (t != browserTool) t];
        continue;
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
      // The browser's calls of one turn are a batch: run in order, and none after one fails.
      var browserFailed = false;
      for (final u in uses) {
        final input = u['input'] is Map ? (u['input'] as Map).cast<String, Object?>() : const <String, Object?>{};
        final browsing = u['toolset_name'] == 'browser';
        doing?.call(doingOf('${u['name']}', input, root, browsing));
        ({Object out, bool error}) res;
        if (stopped()) {
          res = (out: 'Stopped by the person.', error: true);
        } else if (cut) {
          res = (out: 'Not run: the person wrote in the thread first.', error: true);
        } else if (browsing && browserFailed) {
          res = (out: notExecuted, error: true);
        } else if (browsing) {
          res = await _browse('${u['name']}', input);
          if (res.error) browserFailed = true;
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
            const note = '(Interrupted: the person wrote in the thread.)';
            final out = res.out;
            res = (out: out is List ? [...out, {'type': 'text', 'text': note}] : '$out\n$note', error: true);
          }
        }
        results.add({'type': 'tool_result', 'tool_use_id': u['id'], if (browsing) 'toolset_name': 'browser', 'content': res.out, if (res.error) 'is_error': true});
      }
      // What the person wrote meanwhile, with the results: Claude reads it before its next step.
      final more = stopped() ? null : await heard?.call();
      final words = more?.words ?? const <String>[];
      messages.add({
        'role': 'user',
        'content': [
          ...results,
          if (words.isNotEmpty || (more?.blocks.isNotEmpty ?? false)) {'type': 'text', 'text': 'The person wrote in the thread while you worked:\n\n${words.join('\n\n')}'},
          ...?more?.blocks,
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

  /// Its answer: words, or blocks (a picture or a PDF the editor showed, with words).
  Future<({Object out, bool error})> _use(String name, Map<String, Object?> input) async {
    try {
      if (name == 'bash') return await _bash(input);
      if (name == 'str_replace_based_edit_tool') return await _edit(input);
      if (name == 'send_files') return await _sendFiles(input);
      return (out: 'There is no tool called $name here.', error: true);
    } catch (e) {
      return (out: 'Error: $e', error: true);
    }
  }

  /// A member of the browser toolset run: its blocks (text, image, browser_state), or an error's words.
  Future<({Object out, bool error})> _browse(String name, Map<String, Object?> input) async {
    final b = browser;
    if (b == null) return (out: 'Error: There is no browser on this computer (Chrome, Chromium, Edge or Brave).', error: true);
    try {
      final r = await b.call(name, input);
      if (r.error) {
        final words = [for (final c in r.content) if (c['type'] == 'text') '${c['text']}'].join('\n');
        return (out: words.isEmpty ? 'Error: $name failed.' : words, error: true);
      }
      return (out: r.content, error: false);
    } catch (e) {
      return (out: 'Error: $e', error: true);
    }
  }

  static bool _usedBrowser(List<Map<String, Object?>> messages) => messages.any((m) {
        final c = m['content'];
        return c is List && c.any((b) => b is Map && b['toolset_name'] == 'browser');
      });

  Future<({Object out, bool error})> _sendFiles(Map<String, Object?> input) async {
    final share = this.share;
    if (share == null) return (out: 'Files can\'t be sent to the thread from here.', error: true);
    final raw = input['paths'];
    final given = raw is List ? [for (final p in raw) '$p'.trim()] : raw is String ? [raw.trim()] : const <String>[];
    final paths = [for (final p in given) if (p.isNotEmpty) p.startsWith('/') || RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p) ? p : '$root/$p'];
    if (paths.isEmpty) return (out: 'paths is empty: give the files to send.', error: true);
    if (paths.length > 5) return (out: 'Up to 5 files go at a time; you gave ${paths.length}.', error: true);
    final missing = [for (final p in paths) if (!await File(p).exists()) p];
    if (missing.isNotEmpty) return (out: 'There is no file at ${missing.join(', ')}.', error: true);
    try {
      return (out: await share(paths, '${input['caption'] ?? ''}'.trim()), error: false);
    } catch (e) {
      return (out: 'The files could not be sent: $e', error: true);
    }
  }

  Future<({Object out, bool error})> _bash(Map<String, Object?> input) async {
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

  /// [text] (and [blocks], pictures the person sent) added to the person's last message (tool results, or their
  /// words), so turns still alternate.
  static void _addToLast(List<Map<String, Object?>> messages, String text, [List<Map<String, Object?>> blocks = const []]) {
    final added = [{'type': 'text', 'text': text}, ...blocks];
    final last = messages.lastOrNull;
    if (last == null || last['role'] != 'user') {
      messages.add({'role': 'user', 'content': added});
      return;
    }
    final c = last['content'];
    last['content'] = [
      if (c is String) {'type': 'text', 'text': c} else if (c is List) ...c,
      ...added,
    ];
  }

  /// What stands in a message of the person's that held only empty words.
  static const carryOn = 'Carry on where you left off.';

  /// Takes empty text blocks out of the person's messages (Anthropic answers 400, "text content blocks must be
  /// non-empty", to every request after one is there), a message left with nothing given [carryOn]; whether it did.
  static bool dropEmptyText(List<Map<String, Object?>> messages) {
    var changed = false;
    for (final m in messages) {
      if (m['role'] != 'user') continue;
      final c = m['content'];
      if (c is String) {
        if (c.trim().isEmpty) {
          m['content'] = carryOn;
          changed = true;
        }
        continue;
      }
      if (c is! List) continue;
      final kept = [for (final b in c) if (!(b is Map && b['type'] == 'text' && '${b['text'] ?? ''}'.trim().isEmpty)) b];
      if (kept.length == c.length) continue;
      m['content'] = kept.isEmpty ? [{'type': 'text', 'text': carryOn}] : kept;
      changed = true;
    }
    return changed;
  }

  /// The most pictures (and PDFs) a conversation sends, and their weight; past either, the oldest are left out until
  /// it holds [keptPictures] and [keptPictureBytes] at most. Left out in batches, not one a round, so what Anthropic has
  /// cached of the conversation stays so between them.
  static const mostPictures = 24, mostPictureBytes = 16 << 20, keptPictures = 12, keptPictureBytes = 8 << 20;

  /// What stands where a picture was left out.
  static const pictureLeftOut = '(A picture shown here earlier was left out to keep the conversation small.)';

  /// A tiny grey picture for a browser screenshot that was left out: the browser's screenshot results must still hold
  /// one.
  static const _blankPng = 'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAFCAIAAAD38zoCAAAAD0lEQVR42mM4gQMw0EECAOUnXcHFfSMJAAAAAElFTkSuQmCC';

  /// Leaves the oldest pictures out of [messages] where it holds too many ([mostPictures], [mostPictureBytes]); whether
  /// it did.
  static bool trimPictures(List<Map<String, Object?>> messages) {
    final found = <({List<Object?> list, int i, int size, bool browser})>[];
    void scan(List<Object?> list, bool browser) {
      for (var i = 0; i < list.length; i++) {
        final b = list[i];
        if (b is! Map) continue;
        final t = b['type'], src = b['source'];
        if ((t == 'image' || t == 'document') && src is Map && src['type'] == 'base64' && src['data'] != _blankPng) {
          found.add((list: list, i: i, size: '${src['data']}'.length, browser: browser));
        } else if (t == 'tool_result' && b['content'] is List) {
          scan(b['content'] as List<Object?>, b['toolset_name'] == 'browser');
        }
      }
    }

    for (final m in messages) {
      final c = m['content'];
      if (m['role'] == 'user' && c is List) scan(c, false);
    }
    var count = found.length, bytes = found.fold(0, (a, f) => a + f.size);
    if (count <= mostPictures && bytes <= mostPictureBytes) return false;
    final noted = <List<Object?>>{};
    for (final f in found) {
      if (count <= keptPictures && bytes <= keptPictureBytes) break;
      try {
        if (f.browser && (f.list[f.i] as Map)['type'] == 'image') {
          f.list[f.i] = {'type': 'image', 'source': {'type': 'base64', 'media_type': 'image/png', 'data': _blankPng}};
          if (noted.add(f.list)) f.list.add({'type': 'text', 'text': pictureLeftOut});
        } else {
          f.list[f.i] = {'type': 'text', 'text': pictureLeftOut};
        }
      } catch (_) {
        continue;
      }
      count--;
      bytes -= f.size;
    }
    return true;
  }

  /// The kinds of picture Claude reads, by their file's ending: as they are, or turned into a JPEG first (HEIC).
  static const pictureEndings = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'heic', 'heif', 'bmp', 'tif', 'tiff'};

  /// The longest side of a picture Claude reads as it is, and the most of its 28-pixel patches.
  static const pictureEdge = 2576, picturePatches = 4784;

  /// The most a picture weighs once made ready (before base64).
  static const pictureBytes = 1100 * 1024;

  /// The picture at [path] as an image block for Claude: made smaller where it is larger than Claude reads
  /// ([pictureEdge], [picturePatches]) or heavier than [pictureBytes], as a JPEG where a PNG would be too heavy; null
  /// where it isn't a picture this can read.
  static Future<Map<String, Object?>?> pictureBlock(String path) async {
    var file = path;
    String? made;
    final lower = path.toLowerCase();
    try {
      if ((lower.endsWith('.heic') || lower.endsWith('.heif') || lower.endsWith('.tif') || lower.endsWith('.tiff')) && PlatformInfo.isMacOS) {
        // The Mac's own converter: the image package reads no HEIC.
        made = '${Directory.systemTemp.path}/uplink-claude-${DateTime.now().microsecondsSinceEpoch}.jpg';
        final r = await Process.run('sips', ['-s', 'format', 'jpeg', path, '--out', made]);
        if (r.exitCode != 0) return null;
        file = made;
      }
      final bytes = await File(file).readAsBytes();
      final out = await runAside(() => readyPicture(bytes));
      if (out == null) return null;
      return {'type': 'image', 'source': {'type': 'base64', 'media_type': out.mime, 'data': base64Encode(out.bytes)}};
    } catch (_) {
      return null;
    } finally {
      if (made != null) {
        try {
          File(made).deleteSync();
        } catch (_) {}
      }
    }
  }

  /// [bytes] as a picture Claude reads: as they are where they fit, else smaller, or a JPEG; null where they aren't a
  /// picture.
  @visibleForTesting
  static ({Uint8List bytes, String mime})? readyPicture(Uint8List bytes) {
    final mime = _mimeOf(bytes);
    final img.Image? image;
    try {
      image = img.decodeImage(bytes, frame: 0);
    } catch (_) {
      return null;
    }
    if (image == null) return null;
    final w = image.width, h = image.height;
    var scale = math.min(1.0, pictureEdge / math.max(w, h));
    while (scale > 0.05 && (w * scale / 28).ceil() * (h * scale / 28).ceil() > picturePatches) {
      scale *= 0.97;
    }
    if (scale >= 1 && mime != null && bytes.length <= pictureBytes) return (bytes: bytes, mime: mime);
    var pic = scale < 1
        ? img.copyResize(image, width: math.max(1, (w * scale).round()), height: math.max(1, (h * scale).round()), interpolation: img.Interpolation.average)
        : image;
    if (mime == 'image/png' || mime == 'image/gif' || pic.hasAlpha) {
      final png = img.encodePng(pic);
      if (png.length <= pictureBytes) return (bytes: png, mime: 'image/png');
    }
    if (pic.hasAlpha) {
      // A JPEG has no see-through: on white, as a page would show it.
      final ground = img.Image(width: pic.width, height: pic.height)..clear(img.ColorRgb8(255, 255, 255));
      pic = img.compositeImage(ground, pic);
    }
    Uint8List jpg = img.encodeJpg(pic, quality: 85);
    for (final q in const [70, 55]) {
      if (jpg.length <= pictureBytes) break;
      jpg = img.encodeJpg(pic, quality: q);
    }
    return (bytes: jpg, mime: 'image/jpeg');
  }

  /// A picture's kind from its first bytes, as Claude takes them; null for any other.
  static String? _mimeOf(Uint8List b) {
    if (b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'image/png';
    if (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'image/jpeg';
    if (b.length > 6 && b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return 'image/gif';
    if (b.length > 12 && b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 && b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) return 'image/webp';
    return null;
  }

  /// The most a PDF weighs that Claude is shown whole.
  static const pdfBytes = 8 * 1024 * 1024;

  /// The PDF at [path] as a document block; null where it is too heavy or isn't one.
  static Future<Map<String, Object?>?> pdfBlock(String path) async {
    try {
      final f = File(path);
      if (await f.length() > pdfBytes) return null;
      final bytes = await f.readAsBytes();
      if (bytes.length < 5 || String.fromCharCodes(bytes.take(5)) != '%PDF-') return null;
      return {'type': 'document', 'source': {'type': 'base64', 'media_type': 'application/pdf', 'data': base64Encode(bytes)}};
    } catch (_) {
      return null;
    }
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

  Future<({Object out, bool error})> _edit(Map<String, Object?> input) async {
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
        // A picture or a PDF: shown to Claude as it is.
        final ending = path.contains('.') ? path.substring(path.lastIndexOf('.') + 1).toLowerCase() : '';
        if (pictureEndings.contains(ending)) {
          final block = await pictureBlock(path);
          if (block == null) return (out: 'The picture at $path could not be read.', error: true);
          return (out: [block, {'type': 'text', 'text': 'The picture at $path.'}], error: false);
        }
        if (ending == 'pdf') {
          final block = await pdfBlock(path);
          if (block == null) return (out: 'The PDF at $path is over ${pdfBytes >> 20} MB, or isn\'t one; read its text with bash (pdftotext) instead.', error: true);
          return (out: [block, {'type': 'text', 'text': 'The PDF at $path.'}], error: false);
        }
        final bytes = await f.readAsBytes();
        final String text;
        try {
          text = utf8.decode(bytes);
        } on FormatException {
          return (out: '$path is not text (${bytes.length} bytes); look into it with bash.', error: true);
        }
        final lines = const LineSplitter().convert(text);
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

  /// A tool's use in a few words: "Running flutter test", "Editing ui/tldr.dart", "Opening github.com"; [browser] for a
  /// member of the browser toolset.
  static String doingOf(String tool, Map<String, Object?> input, [String root = '', bool browser = false]) {
    String short(Object? s, [int most = 60]) {
      final t = '${s ?? ''}'.split('\n').first.trim();
      return t.length > most ? '${t.substring(0, most - 1)}…' : t;
    }

    String file(Object? p) {
      final parts = '${p ?? ''}'.split('/').where((x) => x.isNotEmpty).toList();
      return parts.length <= 2 ? parts.join('/') : parts.sublist(parts.length - 2).join('/');
    }

    if (browser) {
      String host() {
        final raw = '${input['url'] ?? ''}'.trim();
        final u = Uri.tryParse(raw.contains('://') ? raw : 'https://$raw');
        return u != null && u.host.isNotEmpty ? u.host : short(raw, 40);
      }

      return switch (tool) {
        'navigate' => switch ('${input['url'] ?? ''}'.trim().toLowerCase()) {
          'back' => 'Going back a page',
          'forward' => 'Going forward a page',
          'reload' => 'Reloading the page',
          _ => 'Opening ${host()}',
        },
        'screenshot' => 'Taking a screenshot',
        'zoom' => 'Looking closer at the page',
        'read_page' || 'get_page_text' => 'Reading the page',
        'find' => 'Looking for ${short(input['query'], 40)}',
        'type' || 'key' || 'hold_key' || 'form_input' => 'Typing in the browser',
        'scroll' || 'scroll_to' => 'Scrolling the page',
        'new_tab' || 'list_tabs' || 'switch_tab' || 'close_tab' => 'Switching tabs',
        'wait' => 'Waiting for the page',
        'left_click' || 'right_click' || 'middle_click' || 'double_click' || 'triple_click' => 'Clicking in the browser',
        _ => 'Using the browser',
      };
    }
    if (tool == 'send_files') return 'Sending files';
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

  /// Anthropic asked over HTTP, waiting as long as a long answer takes. Where this computer slept meanwhile (a laptop's
  /// lid closed), the connection is let go of as it wakes, so the question is asked again ([work]) rather than waited on
  /// for the ten minutes a connection that died in its sleep would hold.
  static Future<({int status, String body})> http(String method, Uri url, Map<String, String> headers, String? body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    final woke = Completer<({int status, String body})>();
    final sleep = sleepWatch(() {
      client.close(force: true);
      if (!woke.isCompleted) woke.completeError(const SocketException('this computer slept; the connection was let go of'));
    });
    try {
      return await Future.any([_ask(client, method, url, headers, body), woke.future]);
    } finally {
      sleep.cancel();
      client.close(force: true);
    }
  }

  /// How often [sleepWatch] looks, and how far behind a look may come before the computer is taken to have slept.
  static const sleepTick = Duration(seconds: 5), sleptAfter = Duration(seconds: 90);

  /// Calls [slept] where a look every [sleepTick] comes more than [sleptAfter] late: the computer slept (no timer
  /// fires while it does) and has woken.
  static Timer sleepWatch(void Function() slept, {DateTime Function() now = DateTime.now}) {
    var last = now();
    return Timer.periodic(sleepTick, (_) {
      final now_ = now();
      if (now_.difference(last) > sleptAfter + sleepTick) slept();
      last = now_;
    });
  }

  static Future<({int status, String body})> _ask(HttpClient client, String method, Uri url, Map<String, String> headers, String? body) async {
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
    final p = await Process.start(sh, ['-l'], workingDirectory: dir, environment: {
      'TERM': 'dumb',
      'GIT_TERMINAL_PROMPT': '0',
      'GIT_PAGER': 'cat',
      'PAGER': 'cat',
      // A push or fetch whose connection died (the network gone, the computer asleep) given up on after two minutes
      // with next to nothing moving, not left to the shell's twenty.
      'GIT_HTTP_LOW_SPEED_LIMIT': '1000',
      'GIT_HTTP_LOW_SPEED_TIME': '120',
    });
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
