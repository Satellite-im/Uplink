/// Claude as a chat of your own (Matt, 2026-12-09: "a "Claude" bot we can DM and work with just like the claude UI
/// we're using now where we can give it tasks and it will open processes in threads and can concurrently work on
/// multiple tasks, as well as open PRs merge them and make commits to the repos it has access to on the users computer
/// ... push and release when done and make the user show up in the sidebar when the claude plugin is enabled", then
/// "it should be smart enough to make releases straight from my phone by me feeding requests and be able to ask
/// questions and get my feedback too").
///
/// **The chat.** One conversation, Claude, in Messages while the Claude plugin is on (lib/claude/claude_network.dart
/// draws it as a network's chat, with threads). Each message written in the chat itself is a task: it becomes the root
/// of a thread, and everything Claude says about that task, and everything said back, is in that thread. A reply in a
/// task's thread carries on the same task: Claude Code's session for it is taken up again, with what came before.
///
/// **Where it runs.** On a computer of the account's with Claude Code on it, where Settings › Claude has "Run tasks on
/// this computer" on (lib/claude/claude_runner.dart). The phone, and any other device, only writes and reads: the chat
/// is the same on all of them, carried to the account's own devices by its own room ([kind], kept there so a device
/// that was away catches up; [ClaudeDm.liveKind] for the line saying what a task is doing now, which is not kept).
///
/// **Asking back.** Claude ends a turn with a question where it needs a decision ("Push to main, or open a PR?"); the
/// task is then [ClaudeTaskState.asking] until the person answers in its thread.
///
/// **Progress in the thread** (Matt, 2026-12-10: "Each claude session should reply to my message in a thread and post
/// progress as messages in that thread"). What Claude says while it works, between its steps, is put in the task's
/// thread as it goes ([ClaudeMessage.progress]); its last words for a turn are the answer. What the person writes in
/// the thread meanwhile reaches Claude at its next step ([ClaudeTaskState.heard]).
///
/// **Working, in the thread** (Matt, 2026-12-10: "Have a typing indicator / thinking indicator in threads when claude
/// is working on a reply to a thread so we can track it. Right now it feels like claude drops off replying to multiple
/// threads"). A task's thread says, over its box, that Claude is working and what on, or that it waits its turn behind
/// others. The computer working on a task says so again every beat while it does (ClaudeRunner.beat), so a task whose
/// computer went quiet for [quietAfter] says so ([quietFor]) instead of looking at work; a reply in its thread then
/// has it waiting for a computer again, and a computer that ran it takes back on starting what it had left running.
///
/// **Who is ready.** A computer that can take tasks (running them on, with an Anthropic API key) says so to the
/// account's other devices every [readyEvery], and when asked ([ready], [here]); Claude shows online while one has
/// said so within [readyFor] (Matt, 2026-12-10: "it doesn't show as online when the computer is available and ready
/// to work").
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Who wrote a message in the Claude chat.
enum ClaudeBy { me, claude }

/// One message in the chat: a task (no [root]), or a message in a task's thread ([root] the task's id).
@immutable
class ClaudeMessage {
  const ClaudeMessage({required this.id, required this.by, required this.text, required this.at, this.root, this.progress = false, this.files, this.model = '', this.effort = ''});

  final String id;
  final ClaudeBy by;
  final String text;
  final int at;

  /// The task this is in the thread of; null for a task itself.
  final String? root;

  /// Claude's word on how a task is going, said while it works: not its answer, so not counted as unread.
  final bool progress;

  /// Pictures and files with it (Matt, 2026-12-10: "Add the ability for the Claude plugin to view and send images in
  /// chat"): a card of where they are and their keys (lib/friends/file_card.dart's FileCard.toJson), the files put up
  /// sealed as a friend's are; null where it has none.
  final Map<String, Object?>? files;

  /// The model and effort the person chose over the box as they wrote it (Matt, 2026-12-10: "I want to have ability to
  /// change the model and effort from the chatbar"): words of ClaudeDeskSetup.models and .efforts; '' for the
  /// computer's own choice in Settings › Claude. The newest a task has, of the person's, is the one it works with.
  final String model, effort;

  bool get isTask => root == null;

  Map<String, Object?> toJson() => {'i': id, 'b': by.name, 't': text, 'at': at, if (root != null) 'r': root, if (progress) 'p': 1, 'f': ?files, if (model.isNotEmpty) 'mo': model, if (effort.isNotEmpty) 'ef': effort};

  static ClaudeMessage? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['i'], t = j['t'], at = j['at'];
    if (id is! String || t is! String || at is! int) return null;
    final f = j['f'];
    return ClaudeMessage(
      id: id,
      by: j['b'] == 'claude' ? ClaudeBy.claude : ClaudeBy.me,
      text: t,
      at: at,
      root: j['r'] is String ? j['r'] as String : null,
      progress: j['p'] == 1,
      files: f is Map ? f.cast<String, Object?>() : null,
      model: j['mo'] is String ? j['mo'] as String : '',
      effort: j['ef'] is String ? j['ef'] as String : '',
    );
  }
}

/// Where a task stands.
enum ClaudeTaskStatus {
  /// Written, and no computer has taken it yet (none is running tasks, or they are all busy).
  waiting,

  /// A computer is working on it.
  running,

  /// Claude asked something and waits for the person's answer in the thread.
  asking,
  done,
  failed,
  stopped;

  bool get open => this == waiting || this == running;
}

/// What is known of one task: its status, the computer working on it, Claude Code's session for it, what it has cost.
@immutable
class ClaudeTaskState {
  const ClaudeTaskState({required this.task, required this.status, required this.at, this.runner = '', this.session = '', this.cost = 0, this.doing = '', this.heard = 0});

  /// The task's id: its message's.
  final String task;
  final ClaudeTaskStatus status;

  /// When this was said: the newest saying wins.
  final int at;

  /// The name of the device working on it (HubCarrier.device), and what it calls itself to people.
  final String runner;

  /// Claude Code's session id, to carry the task on (claude --resume).
  final String session;

  /// US dollars spent on it so far.
  final double cost;

  /// What it is doing now, in a few words ("Running flutter test"), while [ClaudeTaskStatus.running].
  final String doing;

  /// When the newest of the person's messages Claude has been handed was written ([ClaudeMessage.at]): those after it
  /// are what it hasn't heard yet. 0 where none was counted (a task from before this was kept).
  final int heard;

  ClaudeTaskState copyWith({ClaudeTaskStatus? status, int? at, String? runner, String? session, double? cost, String? doing, int? heard}) => ClaudeTaskState(
        task: task,
        status: status ?? this.status,
        at: at ?? this.at,
        runner: runner ?? this.runner,
        session: session ?? this.session,
        cost: cost ?? this.cost,
        doing: doing ?? this.doing,
        heard: heard ?? this.heard,
      );

  Map<String, Object?> toJson() => {'k': task, 's': status.name, 'at': at, if (runner.isNotEmpty) 'w': runner, if (session.isNotEmpty) 'x': session, if (cost > 0) 'c': cost, if (doing.isNotEmpty) 'd': doing, if (heard > 0) 'h': heard};

  static ClaudeTaskState? fromJson(Object? j) {
    if (j is! Map) return null;
    final k = j['k'], at = j['at'];
    if (k is! String || at is! int) return null;
    final s = ClaudeTaskStatus.values.where((v) => v.name == j['s']).firstOrNull ?? ClaudeTaskStatus.waiting;
    return ClaudeTaskState(task: k, status: s, at: at, runner: j['w'] is String ? j['w'] as String : '', session: j['x'] is String ? j['x'] as String : '', cost: j['c'] is num ? (j['c'] as num).toDouble() : 0, doing: j['d'] is String ? j['d'] as String : '', heard: j['h'] is int ? j['h'] as int : 0);
  }
}

/// How the chat reaches the account's other devices and is kept here. The app's is lib/claude/claude_network.dart's;
/// tests hand their own.
abstract class ClaudeDmPort {
  /// What was kept ([write]), or empty.
  String read();
  void write(String json);

  /// Sends [body] to the account's other devices, kept in the account's room for those away where [keep].
  Future<bool> send(Map<String, Object?> body, {required bool keep});
  int now();
}

/// The chat: its messages and its tasks' states, the same on each of the account's devices.
class ClaudeDm extends ChangeNotifier {
  ClaudeDm(this._port) {
    _load();
  }

  final ClaudeDmPort _port;

  /// What a message, or a task's state, is sent to the account's other devices as (kept in its room).
  static const kind = 'claude-dm';

  /// What a task's line of what it is doing now is sent as: to the devices that are there, kept nowhere.
  static const liveKind = 'claude-dm-live';

  /// The most messages kept here; the oldest tasks' go first.
  static const mostMessages = 600;

  /// The longest message kept and sent: the routes' packets have room for a little under 64 KB, sealed.
  static const mostText = 24000;

  /// The longest words with files: their card takes up to about 40 KB (its small pictures, FileCard.thumbsMost).
  static const mostTextWithFiles = 8000;

  final Map<String, ClaudeMessage> _messages = {};
  final Map<String, ClaudeTaskState> _states = {};

  /// Tasks put away (Matt, 2026-12-10: "the ability to archive messages"), and when that was said: the newest saying
  /// wins, on each of the account's devices.
  final Map<String, ({bool on, int at})> _archived = {};

  /// Whether [task] is put away.
  bool archived(String task) => _archived[task]?.on ?? false;

  /// Puts [task] away, with its thread, or (with [on] false) back; here and on the account's other devices.
  void archive(String task, {bool on = true}) {
    if (!_messages.containsKey(task) || archived(task) == on) return;
    final a = (on: on, at: math.max(_port.now(), (_archived[task]?.at ?? 0) + 1));
    _archived[task] = a;
    _save();
    unawaited(_port.send({'a': {'k': task, 'on': on ? 1 : 0, 'at': a.at}}, keep: true));
    notifyListeners();
  }

  /// When (this device's clock) each task's state was last said here or heard from another device.
  final Map<String, int> _seenAt = {};

  /// How long a running task's computer may say nothing before it is taken for gone ([quietFor]): several of its beats.
  static const quietAfter = Duration(seconds: 90);

  /// How long nothing has been heard of a running task, where that is longer than [quietAfter]; null where it is not
  /// running, or its computer is heard from.
  Duration? quietFor(String task) {
    if (stateOf(task).status != ClaudeTaskStatus.running) return null;
    final seen = _seenAt[task];
    if (seen == null) return null;
    final quiet = Duration(milliseconds: _port.now() - seen);
    return quiet > quietAfter ? quiet : null;
  }

  /// How many tasks written before [task] wait for a computer too, or run: those ahead of it, while it waits.
  int aheadOf(String task) {
    final at = _messages[task]?.at ?? 0;
    return tasks.where((t) => t.id != task && t.at <= at && stateOf(t.id).status == ClaudeTaskStatus.waiting).length;
  }

  /// How many tasks run now, anywhere.
  int get runningCount => tasks.where((t) => stateOf(t.id).status == ClaudeTaskStatus.running).length;

  /// How often a computer ready for tasks says so, and how long after it last did it counts as ready still.
  static const readyEvery = Duration(seconds: 30);
  static const readyFor = Duration(seconds: 75);

  /// The account's other computers ready for tasks: each one's name, and when (this device's clock) it last said so.
  final Map<String, int> _readyAt = {};

  /// This computer's name while it is ready for tasks (its runner says so); null while it isn't.
  String? get readyHere => _readyHere;
  String? _readyHere;
  Timer? _readyTimer;

  /// The computers ready for tasks now: this one, where it is, and the others that said so within [readyFor].
  List<String> get readyComputers {
    final since = _port.now() - readyFor.inMilliseconds;
    final here = _readyHere;
    return [?here, for (final e in _readyAt.entries) if (e.value > since && e.key != here) e.key];
  }

  /// Whether a computer is ready for tasks now: Claude is online.
  bool get ready => readyComputers.isNotEmpty;

  /// When a computer last said it was ready, where one ever did and none is now (Claude's "last seen").
  DateTime? get lastReady => _readyAt.isEmpty ? null : DateTime.fromMillisecondsSinceEpoch(_readyAt.values.reduce(math.max));

  /// This computer is ready for tasks, as [device] (or, with null, no longer is): said to the account's other devices
  /// now, and again every [readyEvery] by its runner.
  void here(String? device) {
    final was = _readyHere;
    _readyHere = device;
    if (device != null) {
      _send({'here': {'w': device}});
    } else if (was != null) {
      _send({'here': {'w': was, 'off': 1}});
    }
    if (was != device) notifyListeners();
  }

  /// Every message, oldest first.
  List<ClaudeMessage> get messages => _messages.values.toList()..sort((a, b) => a.at != b.at ? a.at.compareTo(b.at) : a.id.compareTo(b.id));

  /// The tasks, oldest first.
  List<ClaudeMessage> get tasks => messages.where((m) => m.isTask).toList();

  /// The messages in [task]'s thread, oldest first.
  List<ClaudeMessage> threadOf(String task) => messages.where((m) => m.root == task).toList();

  ClaudeMessage? message(String id) => _messages[id];

  /// The model and effort [task] works with: the newest the person chose, in the task or its thread ('' for the
  /// computer's own).
  ({String model, String effort}) picksOf(String task) {
    var model = '', effort = '';
    for (final m in [?_messages[task], ...threadOf(task)]) {
      if (m.by != ClaudeBy.me) continue;
      if (m.model.isNotEmpty) model = m.model;
      if (m.effort.isNotEmpty) effort = m.effort;
    }
    return (model: model, effort: effort);
  }

  /// Where [task] stands: waiting where nothing has been said of it.
  ClaudeTaskState stateOf(String task) => _states[task] ?? ClaudeTaskState(task: task, status: ClaudeTaskStatus.waiting, at: _messages[task]?.at ?? 0);

  /// The tasks a computer is on now, or that wait for one.
  List<ClaudeMessage> get openTasks => tasks.where((t) => stateOf(t.id).status.open).toList();

  /// The tasks that wait for the person's answer.
  List<ClaudeMessage> get askingTasks => tasks.where((t) => stateOf(t.id).status == ClaudeTaskStatus.asking).toList();

  final _rng = math.Random();
  String _newId() => '${_port.now().toRadixString(36)}${List.generate(6, (_) => _rng.nextInt(36).toRadixString(36)).join()}';

  /// Writes a new task, or (with [root]) a message in a task's thread; with [progress], Claude's word on how it is going;
  /// with [files], pictures and files (a card of them). Its id.
  String write(String text, {String? root, ClaudeBy by = ClaudeBy.me, bool progress = false, Map<String, Object?>? files, String model = '', String effort = ''}) {
    final most = files == null ? mostText : mostTextWithFiles;
    final words = text.length > most ? '${text.substring(0, most - 1)}…' : text;
    final m = ClaudeMessage(id: _newId(), by: by, text: words, at: _port.now(), root: root, progress: progress, files: files, model: model, effort: effort);
    _take(m);
    _save();
    _send({'m': m.toJson()}, owe: 'm:${m.id}');
    // A person's answer to a question, or more words for a task that ended, has it waiting for a computer again.
    // So does one in a task whose computer went quiet: it was closed mid-task, and nothing would carry it on.
    if (by == ClaudeBy.me && root != null) {
      final s = stateOf(root);
      if (!s.status.open || quietFor(root) != null) say(s.copyWith(status: ClaudeTaskStatus.waiting, doing: ''));
    }
    notifyListeners();
    return m.id;
  }

  /// Says where a task stands, here and to the account's other devices.
  void say(ClaudeTaskState s, {bool live = false}) {
    final next = s.copyWith(at: math.max(_port.now(), (_states[s.task]?.at ?? 0) + 1));
    _states[s.task] = next;
    _seenAt[s.task] = _port.now();
    if (!live) _save();
    _send({'s': next.toJson()}, owe: live ? null : 's:${s.task}');
    notifyListeners();
  }

  /// What was to be kept for the account's other devices and could not be sent (the connection down, this computer
  /// asleep): the newest of each message and each task's state, by what it is (`m:<id>`, `s:<task>`), oldest first. Sent
  /// again by [retryOwed]: lost, a task done on the computer was left running on the phone for ever, its answer unsaid
  /// (Matt, 2026-12-10: "Claude sometimes times out connections to the macbook running it and doesn't attempt to
  /// reconnect").
  final Map<String, Map<String, Object?>> _owed = {};

  /// The most kept to send again; the oldest go first.
  static const mostOwed = 400;

  /// How many wait to be sent again ([_owed]).
  @visibleForTesting
  int get owed => _owed.length;

  /// Sends [body]: kept for the devices away where it is what [owe] names, and kept here to send again where it could
  /// not be sent; something sent is a sign the connection is back, so what waits is sent then too.
  void _send(Map<String, Object?> body, {String? owe}) {
    unawaited(() async {
      var ok = false;
      try {
        ok = await _port.send(body, keep: owe != null);
      } catch (_) {}
      if (owe != null) {
        if (ok) {
          if (identical(_owed[owe], body)) _owed.remove(owe);
        } else {
          _owed.remove(owe);
          _owed[owe] = body;
          while (_owed.length > mostOwed) {
            _owed.remove(_owed.keys.first);
          }
        }
      }
      if (ok && _owed.isNotEmpty) await retryOwed();
    }());
  }

  bool _retrying = false;

  /// Sends again what could not be sent ([_owed]), oldest first, until one still can't be: run where the connection may
  /// be back (anything heard from the account's devices, something sent, a computer's beat).
  Future<void> retryOwed() async {
    if (_retrying || _owed.isEmpty) return;
    _retrying = true;
    try {
      for (final e in _owed.entries.toList()) {
        var ok = false;
        try {
          ok = await _port.send(e.value, keep: true);
        } catch (_) {}
        if (!ok) break;
        if (identical(_owed[e.key], e.value)) _owed.remove(e.key);
      }
    } finally {
      _retrying = false;
    }
  }

  /// What another device said: a message or a task's state.
  void heard(Map<String, Object?> body) {
    var changed = false;
    if (ClaudeMessage.fromJson(body['m']) case final m?) {
      if (!_messages.containsKey(m.id)) {
        _take(m);
        changed = true;
      }
    }
    if (ClaudeTaskState.fromJson(body['s']) case final s?) {
      final had = _states[s.task];
      if (had == null || s.at > had.at) {
        _states[s.task] = s;
        _seenAt[s.task] = _port.now();
        changed = true;
      }
    }
    if (body['here'] case {'w': final String w} && final Map<Object?, Object?> here) {
      final before = ready;
      if (here['off'] == 1) {
        _readyAt.remove(w);
      } else {
        _readyAt[w] = _port.now();
      }
      _armReady();
      if (ready != before) notifyListeners();
    }
    if (body['a'] case {'k': final String k, 'at': final int at} && final Map<Object?, Object?> a) {
      if (at > (_archived[k]?.at ?? 0)) {
        _archived[k] = (on: a['on'] == 1, at: at);
        changed = true;
      }
    }
    if (body['ask'] == 1) unawaited(_handOver());
    if (changed) {
      _save();
      notifyListeners();
    }
  }

  /// Asks the account's other devices for what they have (a device that was away, or new).
  Future<void> ask() => _port.send({'ask': 1}, keep: false);

  /// Told when the newest of the other computers' word that they are ready runs out, so Claude shows offline then.
  void _armReady() {
    _readyTimer?.cancel();
    final since = _port.now() - readyFor.inMilliseconds;
    final live = _readyAt.values.where((at) => at > since);
    if (live.isEmpty) return;
    final wait = live.reduce(math.max) - since;
    _readyTimer = Timer(Duration(milliseconds: wait + 50), () {
      _readyTimer = null;
      notifyListeners();
      _armReady();
    });
  }

  @override
  void dispose() {
    _readyTimer?.cancel();
    super.dispose();
  }

  /// Sends what this device has, to a device that asked: whether it is ready for tasks, the newest messages and every
  /// task's state.
  Future<void> _handOver() async {
    if (_readyHere != null) await _port.send({'here': {'w': _readyHere}}, keep: false);
    for (final m in messages.reversed.take(200).toList().reversed) {
      await _port.send({'m': m.toJson()}, keep: false);
    }
    for (final s in _states.values) {
      await _port.send({'s': s.toJson()}, keep: false);
    }
    for (final e in _archived.entries) {
      await _port.send({'a': {'k': e.key, 'on': e.value.on ? 1 : 0, 'at': e.value.at}}, keep: false);
    }
  }

  void _take(ClaudeMessage m) {
    _messages[m.id] = m;
    if (_messages.length > mostMessages) {
      // The oldest tasks go, with their threads.
      final old = tasks.take((_messages.length - mostMessages) ~/ 4 + 1).map((t) => t.id).toSet();
      _messages.removeWhere((_, x) => old.contains(x.id) || old.contains(x.root));
      _states.removeWhere((k, _) => old.contains(k));
      _archived.removeWhere((k, _) => old.contains(k));
    }
  }

  void _load() {
    try {
      final j = jsonDecode(_port.read());
      if (j is! Map) return;
      for (final x in (j['m'] as List? ?? const [])) {
        if (ClaudeMessage.fromJson(x) case final m?) _messages[m.id] = m;
      }
      for (final x in (j['s'] as List? ?? const [])) {
        if (ClaudeTaskState.fromJson(x) case final s?) _states[s.task] = s;
      }
      for (final x in (j['a'] as List? ?? const [])) {
        if (x case {'k': final String k, 'at': final int at}) _archived[k] = (on: x['on'] == 1, at: at);
      }
    } catch (_) {}
  }

  void _save() => _port.write(jsonEncode({
        'm': [for (final m in messages) m.toJson()],
        's': [for (final s in _states.values) s.toJson()],
        'a': [for (final e in _archived.entries) {'k': e.key, 'on': e.value.on ? 1 : 0, 'at': e.value.at}],
      }));

  /// Forgets everything (Settings › Claude › Clear the chat), here only.
  void clear() {
    _messages.clear();
    _states.clear();
    _archived.clear();
    _save();
    notifyListeners();
  }
}
