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
  const ClaudeMessage({required this.id, required this.by, required this.text, required this.at, this.root});

  final String id;
  final ClaudeBy by;
  final String text;
  final int at;

  /// The task this is in the thread of; null for a task itself.
  final String? root;

  bool get isTask => root == null;

  Map<String, Object?> toJson() => {'i': id, 'b': by.name, 't': text, 'at': at, if (root != null) 'r': root};

  static ClaudeMessage? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['i'], t = j['t'], at = j['at'];
    if (id is! String || t is! String || at is! int) return null;
    return ClaudeMessage(id: id, by: j['b'] == 'claude' ? ClaudeBy.claude : ClaudeBy.me, text: t, at: at, root: j['r'] is String ? j['r'] as String : null);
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
  const ClaudeTaskState({required this.task, required this.status, required this.at, this.runner = '', this.session = '', this.cost = 0, this.doing = ''});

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

  ClaudeTaskState copyWith({ClaudeTaskStatus? status, int? at, String? runner, String? session, double? cost, String? doing}) =>
      ClaudeTaskState(task: task, status: status ?? this.status, at: at ?? this.at, runner: runner ?? this.runner, session: session ?? this.session, cost: cost ?? this.cost, doing: doing ?? this.doing);

  Map<String, Object?> toJson() => {'k': task, 's': status.name, 'at': at, if (runner.isNotEmpty) 'w': runner, if (session.isNotEmpty) 'x': session, if (cost > 0) 'c': cost, if (doing.isNotEmpty) 'd': doing};

  static ClaudeTaskState? fromJson(Object? j) {
    if (j is! Map) return null;
    final k = j['k'], at = j['at'];
    if (k is! String || at is! int) return null;
    final s = ClaudeTaskStatus.values.where((v) => v.name == j['s']).firstOrNull ?? ClaudeTaskStatus.waiting;
    return ClaudeTaskState(task: k, status: s, at: at, runner: j['w'] is String ? j['w'] as String : '', session: j['x'] is String ? j['x'] as String : '', cost: j['c'] is num ? (j['c'] as num).toDouble() : 0, doing: j['d'] is String ? j['d'] as String : '');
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

  final Map<String, ClaudeMessage> _messages = {};
  final Map<String, ClaudeTaskState> _states = {};

  /// Every message, oldest first.
  List<ClaudeMessage> get messages => _messages.values.toList()..sort((a, b) => a.at != b.at ? a.at.compareTo(b.at) : a.id.compareTo(b.id));

  /// The tasks, oldest first.
  List<ClaudeMessage> get tasks => messages.where((m) => m.isTask).toList();

  /// The messages in [task]'s thread, oldest first.
  List<ClaudeMessage> threadOf(String task) => messages.where((m) => m.root == task).toList();

  ClaudeMessage? message(String id) => _messages[id];

  /// Where [task] stands: waiting where nothing has been said of it.
  ClaudeTaskState stateOf(String task) => _states[task] ?? ClaudeTaskState(task: task, status: ClaudeTaskStatus.waiting, at: _messages[task]?.at ?? 0);

  /// The tasks a computer is on now, or that wait for one.
  List<ClaudeMessage> get openTasks => tasks.where((t) => stateOf(t.id).status.open).toList();

  /// The tasks that wait for the person's answer.
  List<ClaudeMessage> get askingTasks => tasks.where((t) => stateOf(t.id).status == ClaudeTaskStatus.asking).toList();

  final _rng = math.Random();
  String _newId() => '${_port.now().toRadixString(36)}${List.generate(6, (_) => _rng.nextInt(36).toRadixString(36)).join()}';

  /// Writes a new task, or (with [root]) a message in a task's thread. Its id.
  String write(String text, {String? root, ClaudeBy by = ClaudeBy.me}) {
    final words = text.length > mostText ? '${text.substring(0, mostText - 1)}…' : text;
    final m = ClaudeMessage(id: _newId(), by: by, text: words, at: _port.now(), root: root);
    _take(m);
    _save();
    unawaited(_port.send({'m': m.toJson()}, keep: true));
    // A person's answer to a question, or more words for a task that ended, has it waiting for a computer again.
    if (by == ClaudeBy.me && root != null) {
      final s = stateOf(root);
      if (!s.status.open) say(s.copyWith(status: ClaudeTaskStatus.waiting, doing: ''));
    }
    notifyListeners();
    return m.id;
  }

  /// Says where a task stands, here and to the account's other devices.
  void say(ClaudeTaskState s, {bool live = false}) {
    final next = s.copyWith(at: math.max(_port.now(), (_states[s.task]?.at ?? 0) + 1));
    _states[s.task] = next;
    if (!live) _save();
    unawaited(_port.send({'s': next.toJson()}, keep: !live));
    notifyListeners();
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

  /// Sends what this device has, to a device that asked: the newest messages and every task's state.
  Future<void> _handOver() async {
    for (final m in messages.reversed.take(200).toList().reversed) {
      await _port.send({'m': m.toJson()}, keep: false);
    }
    for (final s in _states.values) {
      await _port.send({'s': s.toJson()}, keep: false);
    }
  }

  void _take(ClaudeMessage m) {
    _messages[m.id] = m;
    if (_messages.length > mostMessages) {
      // The oldest tasks go, with their threads.
      final old = tasks.take((_messages.length - mostMessages) ~/ 4 + 1).map((t) => t.id).toSet();
      _messages.removeWhere((_, x) => old.contains(x.id) || old.contains(x.root));
      _states.removeWhere((k, _) => old.contains(k));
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
    } catch (_) {}
  }

  void _save() => _port.write(jsonEncode({'m': [for (final m in messages) m.toJson()], 's': [for (final s in _states.values) s.toJson()]}));

  /// Forgets everything (Settings › Claude › Clear the chat), here only.
  void clear() {
    _messages.clear();
    _states.clear();
    _save();
    notifyListeners();
  }
}
