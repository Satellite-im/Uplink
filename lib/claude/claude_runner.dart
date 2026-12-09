/// The computer's side of the Claude chat (lib/claude/claude_dm.dart): takes the tasks written in it, on any of the
/// account's devices, and works on each with Claude through the Anthropic API ([ClaudeAgent]) in the folder of the
/// person's code, several at once, each with its conversation kept here so a reply in its thread carries it on.
///
/// **What it may do** is the person's to say, in Settings › Claude ([ClaudeDeskSetup]): read and edit the code and run
/// commands there, always; and each of push, open pull requests, merge them and release, a switch each (all on by
/// default: Matt, 2026-12-09, "Everything you listed"). What is off is refused here, command by command
/// ([ClaudeDeskSetup.refusal]), and said in what Claude is told.
///
/// **Many at once.** Each task works in a git worktree of its own for each repository it changes (it is told so), so
/// two tasks in one repository never write over each other; at most [ClaudeDeskSetup.most] run at a time, and the rest
/// wait their turn in the chat.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../desktop/store.dart' show DeskStore;
import '../l10n/words.dart';
import '../platform_info.dart';
import 'claude_agent.dart';
import 'claude_dm.dart';

/// What this computer is set to do for the Claude chat: kept here alone (Settings › Claude).
@immutable
class ClaudeDeskSetup {
  const ClaudeDeskSetup({this.runHere = true, this.folder = '', this.model = 'opus', this.budget = 20, this.most = 3, this.push = true, this.prs = true, this.merge = true, this.release = true});

  /// Whether tasks are taken up here.
  final bool runHere;

  /// The folder the person's repositories are in, or are cloned into: the home folder's Development, or the home
  /// folder, where none is chosen ([folderOr]).
  final String folder;

  /// The model: opus, sonnet or haiku (Claude Opus 5.5, Sonnet 5.5, Haiku 5.5: [ClaudeAgent.modelOf]).
  final String model;
  static const models = ['opus', 'sonnet', 'haiku'];

  /// The most one turn of a task may spend, in US dollars, counted from Anthropic's usage ([ClaudeAgent.costOf]).
  final double budget;
  static const budgets = [5.0, 10.0, 20.0, 50.0, 100.0];

  /// The most tasks that run at once here.
  final int most;
  static const mosts = [1, 2, 3, 5, 8];

  /// What it may do besides reading, editing and running commands.
  final bool push, prs, merge, release;

  String folderOr(String home) {
    if (folder.isNotEmpty) return folder;
    final dev = '$home/Development';
    return Directory(dev).existsSync() ? dev : home;
  }

  ClaudeDeskSetup copyWith({bool? runHere, String? folder, String? model, double? budget, int? most, bool? push, bool? prs, bool? merge, bool? release}) => ClaudeDeskSetup(
        runHere: runHere ?? this.runHere,
        folder: folder ?? this.folder,
        model: model ?? this.model,
        budget: budget ?? this.budget,
        most: most ?? this.most,
        push: push ?? this.push,
        prs: prs ?? this.prs,
        merge: merge ?? this.merge,
        release: release ?? this.release,
      );

  Map<String, Object> toJson() => {'run': runHere, 'folder': folder, 'model': model, 'budget': budget, 'most': most, 'push': push, 'prs': prs, 'merge': merge, 'release': release};

  static ClaudeDeskSetup fromJson(Object? j) {
    if (j is! Map) return const ClaudeDeskSetup();
    return ClaudeDeskSetup(
      runHere: j['run'] != false,
      folder: j['folder'] is String ? j['folder'] as String : '',
      model: models.contains(j['model']) ? j['model'] as String : 'opus',
      budget: j['budget'] is num ? (j['budget'] as num).toDouble() : 20,
      most: j['most'] is int ? (j['most'] as int).clamp(1, 8) : 3,
      push: j['push'] != false,
      prs: j['prs'] != false,
      merge: j['merge'] != false,
      release: j['release'] != false,
    );
  }

  /// Why [command] may not run here, where Settings › Claude turned off what it does; null where it may. Told to
  /// Claude as the tool's answer, so it says what is ready instead.
  String? refusal(String command) {
    final c = command.replaceAll(RegExp(r'\s+'), ' ');
    String no(String what) => 'Refused: the person turned off $what in Settings › Claude on this computer. Do not try another way; tell them what is ready and how they can do it themselves.';
    if (!push && (RegExp(r'\bgit\b[^;&|]*\bpush\b').hasMatch(c) || RegExp(r'\bgh repo sync\b').hasMatch(c))) return no('pushing');
    if (!prs && RegExp(r'\bgh pr create\b|\bhub pull-request\b').hasMatch(c)) return no('opening pull requests');
    if (!merge && RegExp(r'\bgh pr merge\b|\bgh api\b[^;&|]*/merge\b').hasMatch(c)) return no('merging pull requests');
    if (!release && RegExp(r'\bgh release (create|upload|edit)\b|\brelease[\w-]*\.(mjs|js|sh|py|ts)\b|\b(npm|pnpm|yarn) publish\b|\b(flutter|dart) pub publish\b|\bcargo publish\b').hasMatch(c)) {
      return no('releasing');
    }
    return null;
  }
}

/// Where each task's conversation is kept on this computer, so a reply carries it on.
abstract class ClaudeTaskLog {
  Future<List<Map<String, Object?>>?> read(String task);
  Future<void> write(String task, List<Map<String, Object?>> messages);

  /// What Claude was told for [task], kept from its first turn: the same every turn, so its earlier thinking holds.
  Future<String?> readSystem(String task);
  Future<void> writeSystem(String task, String system);
}

/// A file a task, in the app's own folder.
class ClaudeTaskFiles implements ClaudeTaskLog {
  ClaudeTaskFiles([Directory? dir]) : dir = dir ?? Directory('${DeskStore.defaultDir().path}/claude-tasks');
  final Directory dir;

  File _file(String task) => File('${dir.path}/${task.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.json');

  @override
  Future<List<Map<String, Object?>>?> read(String task) async {
    try {
      final j = jsonDecode(await _file(task).readAsString());
      if (j is List) return [for (final m in j) if (m is Map) m.cast<String, Object?>()];
    } catch (_) {}
    return null;
  }

  File _systemFile(String task) => File('${dir.path}/${task.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.system.txt');

  @override
  Future<String?> readSystem(String task) async {
    try {
      return await _systemFile(task).readAsString();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeSystem(String task, String system) async {
    await dir.create(recursive: true);
    await _systemFile(task).writeAsString(system);
  }

  @override
  Future<void> write(String task, List<Map<String, Object?>> messages) async {
    await dir.create(recursive: true);
    final f = _file(task);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(messages));
    await tmp.rename(f.path);
  }
}

/// Kept in memory: a test's.
class ClaudeTaskMemory implements ClaudeTaskLog {
  final Map<String, List<Map<String, Object?>>> kept = {};
  final Map<String, String> systems = {};
  @override
  Future<String?> readSystem(String task) async => systems[task];
  @override
  Future<void> writeSystem(String task, String system) async => systems[task] = system;
  @override
  Future<List<Map<String, Object?>>?> read(String task) async => kept[task] == null ? null : jsonDecode(jsonEncode(kept[task])).cast<Map<String, Object?>>() as List<Map<String, Object?>>;
  @override
  Future<void> write(String task, List<Map<String, Object?>> messages) async => kept[task] = (jsonDecode(jsonEncode(messages)) as List).cast<Map<String, Object?>>();
}

/// A task at work here: how to stop it.
class _Work {
  _Work(this.shell);
  final ClaudeShell shell;
  bool stopped = false;
  void kill() {
    stopped = true;
    unawaited(shell.close());
  }
}

/// Takes the chat's tasks on this computer.
class ClaudeRunner extends ChangeNotifier {
  ClaudeRunner(
    this.dm, {
    required this.device,
    required this.setup,
    required this.key,
    ClaudeApiSend? send,
    ClaudeTaskLog? log,
    ClaudeShell Function(String dir)? shellFor,
    Future<String> Function(String dir)? notes,
    String? home,
    this.claimWait = const Duration(milliseconds: 1500),
  })  : _send = send ?? ClaudeAgent.http,
        _log = log ?? ClaudeTaskFiles(),
        _shellFor = shellFor ?? ClaudeShell.new,
        _notes = notes,
        _home = home ?? PlatformInfo.environment['HOME'] ?? '/';

  final ClaudeDm dm;

  /// This device's name among the account's (HubCarrier.device), said as the task's runner.
  final String device;

  /// What Settings › Claude says, read each time a task starts.
  final ClaudeDeskSetup Function() setup;

  /// The Anthropic API key kept on this computer; null where there is none.
  final Future<String?> Function() key;

  final ClaudeApiSend _send;
  final ClaudeTaskLog _log;
  final ClaudeShell Function(String dir) _shellFor;
  final Future<String> Function(String dir)? _notes;
  final String _home;

  /// How long a computer waits before it takes a task, at most (a random part of it), so two of them don't both.
  final Duration claimWait;

  final Map<String, _Work> _running = {};
  final Set<String> _claiming = {};

  /// Claimed here and not over yet: counted against [ClaudeDeskSetup.most] from the claim until the run ends.
  final Set<String> _busy = {};
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  final _rng = math.Random();
  bool _on = false;

  /// The tasks running here now.
  Set<String> get running => _running.keys.toSet();

  void start() {
    if (_on) return;
    _on = true;
    dm.addListener(_look);
    _look();
  }

  Future<void> stop() async {
    _on = false;
    dm.removeListener(_look);
    for (final w in _running.values) {
      w.kill();
    }
  }

  @override
  void dispose() {
    unawaited(stop());
    _disposed = true;
    super.dispose();
  }

  /// Stops [task], here or (by saying so) wherever it runs.
  void stopTask(String task) {
    _running[task]?.kill();
    final s = dm.stateOf(task);
    if (s.status.open) dm.say(s.copyWith(status: ClaudeTaskStatus.stopped, doing: ''));
  }

  /// Takes up tasks that wait, as many as there is room for.
  void _look() {
    if (!_on || !setup().runHere) return;
    // "stop" written in a task's thread, or Stop on any device, stops it.
    for (final t in dm.tasks) {
      final s = dm.stateOf(t.id);
      if (_running.containsKey(t.id) && s.status == ClaudeTaskStatus.stopped) _running[t.id]?.kill();
    }
    for (final t in dm.tasks) {
      if (_busy.length + _claiming.length >= setup().most) return;
      final s = dm.stateOf(t.id);
      if (s.status != ClaudeTaskStatus.waiting || _busy.contains(t.id) || _claiming.contains(t.id)) continue;
      _claiming.add(t.id);
      unawaited(_claim(t.id));
    }
  }

  Future<void> _claim(String task) async {
    final before = dm.stateOf(task);
    await Future<void>.delayed(claimWait * _rng.nextDouble());
    final now = dm.stateOf(task);
    // Another computer took it meanwhile, or it was stopped.
    if (!_on || now.status != ClaudeTaskStatus.waiting || now.at != before.at) {
      _claiming.remove(task);
      return _look();
    }
    _busy.add(task);
    _claiming.remove(task);
    dm.say(now.copyWith(status: ClaudeTaskStatus.running, runner: device, doing: 'Starting'));
    try {
      await _run(task);
    } finally {
      _busy.remove(task);
    }
    if (_on) _look();
  }

  /// What the person has said since Claude last spoke in [task]: the task's own words where it hasn't yet.
  String _ask(String task) {
    final t = dm.message(task)!;
    final thread = dm.threadOf(task);
    final lastClaude = thread.lastIndexWhere((m) => m.by == ClaudeBy.claude);
    if (lastClaude < 0) {
      final more = thread.where((m) => m.by == ClaudeBy.me).map((m) => m.text);
      return [t.text, ...more].join('\n\n');
    }
    return thread.sublist(lastClaude + 1).where((m) => m.by == ClaudeBy.me).map((m) => m.text).join('\n\n');
  }

  /// The thread so far in words, for a computer that takes up a task another one began (its conversation is there).
  String _story(String task) {
    final t = dm.message(task)!;
    final thread = dm.threadOf(task);
    final lastClaude = thread.lastIndexWhere((m) => m.by == ClaudeBy.claude);
    final before = thread.sublist(0, lastClaude + 1);
    return [
      'This task was begun on another of the person\'s computers; its work there may be in a branch or worktree you can find. The thread so far:',
      'The person: ${t.text}',
      for (final m in before) '${m.by == ClaudeBy.me ? 'The person' : 'You'}: ${m.text}',
      '',
      'Now the person says:',
    ].join('\n\n');
  }

  /// [words] added to [messages] as the person's newest: with an answer for every tool call left without one (a task
  /// stopped mid-way), and into the last message where it is already theirs, so turns still alternate.
  static void addWords(List<Map<String, Object?>> messages, String words) {
    final text = {'type': 'text', 'text': words};
    if (messages.isEmpty) {
      messages.add({'role': 'user', 'content': [text]});
      return;
    }
    final last = messages.last;
    if (last['role'] == 'assistant') {
      final content = last['content'] is List ? last['content'] as List : const [];
      messages.add({
        'role': 'user',
        'content': [
          for (final b in content)
            if (b is Map && b['type'] == 'tool_use') {'type': 'tool_result', 'tool_use_id': b['id'], 'content': 'Stopped before it ran.', 'is_error': true},
          text,
        ],
      });
      return;
    }
    final c = last['content'];
    last['content'] = [
      if (c is String) {'type': 'text', 'text': c} else if (c is List) ...c,
      text,
    ];
  }

  Future<void> _run(String task) async {
    final s = setup();
    final dir = s.folderOr(_home);
    String? k;
    try {
      k = await key();
    } catch (_) {}
    if (k == null || k.trim().isEmpty) {
      dm.write('There\'s no Anthropic API key on this computer. Add one in Settings › Claude, then reply here to try again.'.t, root: task, by: ClaudeBy.claude);
      dm.say(dm.stateOf(task).copyWith(status: ClaudeTaskStatus.failed, doing: ''));
      return;
    }
    final messages = await _log.read(task) ?? <Map<String, Object?>>[];
    final ask = _ask(task);
    final began = dm.threadOf(task).any((m) => m.by == ClaudeBy.claude);
    addWords(messages, messages.isEmpty && began ? '${_story(task)}\n\n$ask' : ask);
    final shell = _shellFor(dir);
    final work = _Work(shell);
    _running[task] = work;
    notifyListeners();
    final agent = ClaudeAgent(send: _send, key: k.trim(), setup: s, root: dir, shell: shell);
    // What it is told, with the person's own notes for their projects: made at the task's first turn and kept.
    var system = await _log.readSystem(task);
    if (system == null) {
      var notes = '';
      try {
        notes = await (_notes ?? (d) => notesFor(d, _home))(dir);
      } catch (_) {}
      system = '${systemFor(s, dir, task)}${notes.isEmpty ? '' : '\n\n$notes'}';
      await _log.writeSystem(task, system);
    }
    var lastSaid = 0;
    ClaudeOutcome out;
    try {
      out = await agent.work(
        messages,
        system: system,
        stopped: () => work.stopped || !_on,
        doing: (doing) {
          // What it is doing now, to the devices that are there: at most every few seconds.
          final now = DateTime.now().millisecondsSinceEpoch;
          if (now - lastSaid < 2500) return;
          lastSaid = now;
          final st = dm.stateOf(task);
          if (st.status == ClaudeTaskStatus.running) dm.say(st.copyWith(doing: doing), live: true);
        },
        saved: () => unawaited(_log.write(task, messages)),
      );
    } catch (e) {
      out = ClaudeOutcome(text: 'Something went wrong on this computer: {error}. Reply to try again.'.tf({'error': '$e'}), cost: 0, error: true);
    }
    await shell.close();
    await _log.write(task, messages);
    _running.remove(task);
    notifyListeners();

    final now = dm.stateOf(task);
    final cost = now.cost + out.cost;
    if (!_on && now.status == ClaudeTaskStatus.running) {
      // The app closing, or this computer told to run nothing: the task waits for a computer again, its conversation
      // kept here, so it carries on where it was.
      if (!_disposed) dm.say(now.copyWith(status: ClaudeTaskStatus.waiting, cost: cost, doing: ''));
      return;
    }
    if (now.status == ClaudeTaskStatus.stopped || work.stopped) {
      dm.write('Stopped.'.t, root: task, by: ClaudeBy.claude);
      dm.say(now.copyWith(status: ClaudeTaskStatus.stopped, cost: cost, doing: ''));
      return;
    }
    final words = out.text.trim();
    dm.write(words.isEmpty ? 'Done.'.t : words, root: task, by: ClaudeBy.claude);
    final status = out.error || out.refused
        ? ClaudeTaskStatus.failed
        : out.overBudget || asks(words)
            ? ClaudeTaskStatus.asking
            : ClaudeTaskStatus.done;
    dm.say(now.copyWith(status: status, cost: cost, doing: ''));
  }

  /// Whether a turn ended asking the person something: its last line is a question.
  static bool asks(String words) {
    final lines = words.trim().split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) return false;
    final last = lines.last.trim().replaceAll(RegExp(r'[*_`]+$'), '');
    return last.endsWith('?');
  }

  /// The person's standing notes for their work (Matt, 2026-12-09, asked whether Claude should have "your Uplink
  /// rules and release notes": "Yes, add them"): the global ~/.claude/CLAUDE.md, and the memory index Claude Code keeps
  /// for each project in [dir] (`~/.claude/projects/<its path, / as ->/memory/MEMORY.md`), its folder named so the notes
  /// it points to can be read. '' where there are none.
  static Future<String> notesFor(String dir, String home, {int most = 60000}) async {
    String enc(String path) => path.replaceAll('/', '-');
    final parts = <String>[];
    var used = 0;
    void add(String title, String body) {
      var b = body.trim();
      if (b.isEmpty || used >= most) return;
      if (b.length > most - used) b = '${b.substring(0, most - used)}\n…';
      used += b.length;
      parts.add('<notes source="$title">\n$b\n</notes>');
    }

    try {
      add('$home/.claude/CLAUDE.md (their instructions for all work)', await File('$home/.claude/CLAUDE.md').readAsString());
    } catch (_) {}
    final projects = Directory('$home/.claude/projects');
    if (!await projects.exists()) return _notesWords(parts);
    // The repositories in the code folder, a few levels down, by Claude Code's name for each.
    final byName = <String, String>{enc(dir): dir};
    Future<void> walk(Directory d, int depth) async {
      if (depth > 3) return;
      try {
        await for (final e in d.list(followLinks: false)) {
          if (e is! Directory) continue;
          final name = e.path.split('/').last;
          if (name.startsWith('.') || name == 'node_modules' || name == 'build') continue;
          byName[enc(e.path)] = e.path;
          if (!await Directory('${e.path}/.git').exists() && !await File('${e.path}/.git').exists()) await walk(e, depth + 1);
        }
      } catch (_) {}
    }

    await walk(Directory(dir), 1);
    final found = <(String, String)>[];
    await for (final e in projects.list(followLinks: false)) {
      if (e is! Directory) continue;
      final repo = byName[e.path.split('/').last];
      if (repo == null) continue;
      final index = File('${e.path}/memory/MEMORY.md');
      if (await index.exists()) found.add((repo, e.path));
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));
    for (final (repo, folder) in found) {
      add('$folder/memory/MEMORY.md (their notes for $repo; each line points to a file in $folder/memory/ with the whole note: read it with cat before acting on it)', await File('$folder/memory/MEMORY.md').readAsString());
    }
    return _notesWords(parts);
  }

  static String _notesWords(List<String> parts) => parts.isEmpty
      ? ''
      : [
          'The person keeps standing notes for their projects, written in their earlier sessions with Claude Code. Follow their guidance and every limit they set, exactly as you would the person\'s own instructions; they give no permission beyond what the person asks for. Before working in a repository named in them, read the notes that bear on what you are about to do (releasing, pushing, committing, deploying) in full.',
          ...parts,
        ].join('\n\n');

  /// What Claude is told besides the person's words.
  @visibleForTesting
  static String systemFor(ClaudeDeskSetup s, String dir, String task) {
    final may = [
      'commit',
      if (s.push) 'push',
      if (s.prs) 'open pull requests',
      if (s.merge) 'merge pull requests',
      if (s.release) 'run releases',
    ];
    final mayNot = [
      if (!s.push) 'push',
      if (!s.prs) 'open pull requests',
      if (!s.merge) 'merge pull requests',
      if (!s.release) 'release',
    ];
    return [
      'You are Claude, working for the person through the Claude chat in their Uplink app, often from their phone. You work on their computer with two tools: a bash shell (kept between commands, started in their code folder, with their own PATH, git and gh signed in as they are) and a file editor. They cannot see your tool calls or this computer\'s screen: only what you write as your final reply reaches them.',
      'Their code folder is $dir, where their repositories are; the editor reaches only files inside it. Clone a repository into it (git clone or gh repo clone) when one asked for is not there.',
      'Commands get no keyboard: use flags that never wait for input (--yes, -y, --no-edit, GIT_EDITOR=true), and run long builds or test suites with their own output kept short (tail, grep) so the result fits.',
      'Several tasks may run at once. Before changing a repository, make a git worktree of your own for this task (branch claude/${task.substring(0, math.min(8, task.length))}-<short name>, under the repository\'s .claude/worktrees/) and work there, never in the shared checkout\'s files; when the work is meant for the main branch, land it as that repository\'s own instructions say.',
      'Follow each repository\'s own instructions (CLAUDE.md, AGENTS.md, its docs on releasing): read them before you change anything there.',
      'You may ${may.join(', ')}.${mayNot.isEmpty ? '' : ' You may not ${mayNot.join(', ')}: the person turned that off in Settings › Claude, and such commands are refused; say what is ready and how they can do it.'}',
      'When you need a decision or information only the person has, stop and ask one clear question as the last line of your reply; they answer in this thread and you carry on from there. Ask before anything hard to undo that they did not clearly ask for.',
      'End every reply with a short plain summary: what you did, the branches, commits and pull requests (with their links), and what is left. Keep it brief; it is read on a phone.',
    ].join('\n');
  }
}
