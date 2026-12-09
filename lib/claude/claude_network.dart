/// The Claude chat as Messages shows it (lib/claude/claude_dm.dart): a network's chat, pinned near the top while the
/// Claude plugin is on, with its tasks as threads, drawn by lib/ui/inbox_ui.dart as every network's chat is, with the
/// composer every chat has.
///
/// - **A task** is a message written in the chat itself; Claude's words about it are in its thread, as replies.
/// - **Where it stands** is a card on the task's own message: waiting, running (and what it is doing now), waiting for
///   your answer, done, failed or stopped, with what it has cost, and Stop while it runs ([stopLink]).
/// - **Stop** is that card's button, or "stop" written in the task's thread.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../circles/claude.dart' show ClaudeHost, ClaudePlugin;
import '../friends/buddies.dart';
import '../inbox/inbox.dart';
import '../l10n/words.dart';
import '../net/hub_carrier.dart';
import '../net/net.dart';
import '../net/own_room.dart';
import '../net/packet.dart' show Envelope;
import '../platform_info.dart';
import '../plugins/registry.dart';
import '../sms.dart';
import 'claude_agent.dart';
import 'claude_dm.dart';
import 'claude_runner.dart';

/// The app's port for the chat: kept with the app's choices, sent to the account's own devices.
class AppClaudeDmPort implements ClaudeDmPort {
  AppClaudeDmPort(this.app);
  final AppState? app;
  static const _key = 'claude_dm';

  @override
  String read() => app?.choice(_key, '') ?? '';

  @override
  void write(String json) => app?.keep(_key, json);

  @override
  int now() => DateTime.now().millisecondsSinceEpoch;

  @override
  Future<bool> send(Map<String, Object?> body, {required bool keep}) async {
    if (app == null || !Sms.ownNetwork) return false;
    try {
      final kind = body.containsKey('s') && !keep ? ClaudeDm.liveKind : ClaudeDm.kind;
      return (await Net.instance.sendMine(Envelope(kind: kind, body: body), room: keep ? 'kept' : 'live')).sent;
    } catch (_) {
      return false;
    }
  }

  void listen(ClaudeDm dm) {
    Net.instance.listen((r) {
      if (!r.sealed || !Sms.ownNetwork) return;
      final me = Buddies.instance.me?.id;
      if (me == null || r.peer.id != me) return;
      if (r.envelope.kind == ClaudeDm.kind || r.envelope.kind == ClaudeDm.liveKind) {
        dm.heard(r.envelope.body);
      } else if (r.envelope.kind == OwnRoom.helloKind) {
        unawaited(dm.ask());
      }
    });
  }
}

/// The Claude chat, as a network with one chat.
class ClaudeNetwork extends InboxNetwork {
  ClaudeNetwork._(this.dm) {
    dm.addListener(notifyListeners);
  }

  static ClaudeNetwork? _instance;
  static ClaudeNetwork get instance => _instance ??= ClaudeNetwork._(ClaudeDm(AppClaudeDmPort(null)));

  @visibleForTesting
  static set instance(ClaudeNetwork? n) => _instance = n;

  /// One made on [dm], for tests.
  @visibleForTesting
  factory ClaudeNetwork.over(ClaudeDm dm) => ClaudeNetwork._(dm);

  final ClaudeDm dm;
  AppState? _app;
  ClaudeRunner? runner;

  static const networkId = 'claude';
  static const chatId = 'claude';

  /// What the card's Stop button opens: the app takes it ([act]), nothing is opened.
  static String stopLink(String task) => 'uplink-claude:stop/$task';

  /// Whether [url] is one of the chat's own buttons.
  static bool owns(String url) => url.startsWith('uplink-claude:');

  /// Does what one of the chat's own buttons says.
  void act(String url) {
    if (url.startsWith('uplink-claude:stop/')) stopTask(url.substring('uplink-claude:stop/'.length));
  }

  /// Whether the Claude plugin is on here: the chat is in Messages, and Settings › Claude is there, only then.
  static bool on(AppState? app) {
    if (app == null) return false;
    final registry = PluginRegistry.instance;
    final plugin = registry.plugins.whereType<ClaudePlugin>().firstOrNull;
    return plugin != null && registry.isOn(plugin, AppStore(app));
  }

  /// Whether the chat is in Messages now: the app's started it and the plugin is on.
  static bool get shown => on(_instance?._app);

  /// Told when the chat changes, or whether it is shown ([shown]): the instance may be made after a list began
  /// listening.
  static final changes = ChangeNotifier();

  @override
  void notifyListeners() {
    super.notifyListeners();
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    changes.notifyListeners();
  }

  /// Whether this device can run tasks: a computer, where Claude Code may be.
  static bool get canRun => !kIsWeb && (PlatformInfo.isMacOS || PlatformInfo.isWindows || PlatformInfo.isLinux);

  static const _setupKey = 'claude_desk';

  /// This computer's Settings › Claude.
  ClaudeDeskSetup get setup => ClaudeDeskSetup.fromJson(_decode(_app?.choice(_setupKey, '') ?? ''));
  set setup(ClaudeDeskSetup s) {
    _app?.keep(_setupKey, jsonEncode(s.toJson()));
    notifyListeners();
    _startOrStopRunner();
  }

  static Object? _decode(String s) {
    try {
      return s.isEmpty ? null : jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  /// Starts the chat on the app's own: kept with its choices, carried to the account's devices, and run here where
  /// this is a computer and Settings › Claude says so.
  static void startApp(AppState app) {
    if (_instance?._app != null) return;
    final port = AppClaudeDmPort(app);
    final n = _instance = ClaudeNetwork._(ClaudeDm(port));
    n._app = app;
    n.listStore = app;
    port.listen(n.dm);
    app.addListener(n._appChanged);
    n._startOrStopRunner();
    unawaited(n.dm.ask());
  }

  bool? _wasOn;
  void _appChanged() {
    final now = on(_app);
    if (now != _wasOn) {
      _wasOn = now;
      notifyListeners();
    }
    _startOrStopRunner();
  }

  void _startOrStopRunner() {
    final app = _app;
    final want = app != null && canRun && on(app) && setup.runHere;
    if (want && runner == null) {
      final t = forTest;
      runner = ClaudeRunner(
        dm,
        device: HubCarrier.device.isNotEmpty ? HubCarrier.device : PlatformInfo.localHostname,
        setup: () => setup,
        key: readKey,
        send: t?.send,
        log: t?.log,
        shellFor: t?.shell,
        notes: t == null ? null : (_) async => '',
      )..start();
      notifyListeners();
    } else if (!want && runner != null) {
      unawaited(runner!.stop());
      runner = null;
      notifyListeners();
    }
  }

  /// What a test stands in with: Anthropic, the kept conversations and the shell; nothing real is asked or run.
  @visibleForTesting
  static ({ClaudeApiSend send, ClaudeTaskLog log, ClaudeShell Function(String dir) shell, String? key})? forTest;

  /// The name the Anthropic API key is kept under in this computer's keychain (with the circles' Claude keys).
  static const keyName = 'claude_key_desk';

  /// The Anthropic API key kept on this computer; the environment's ANTHROPIC_API_KEY where none is; null where
  /// neither is.
  static Future<String?> readKey() async {
    final t = forTest;
    if (t != null) return t.key;
    String? k;
    try {
      k = await ClaudeHost.instance.secrets.read(keyName);
    } catch (_) {}
    if (k != null && k.trim().isNotEmpty) return k.trim();
    final env = PlatformInfo.environment['ANTHROPIC_API_KEY'];
    return env == null || env.trim().isEmpty ? null : env.trim();
  }

  /// Keeps [key] on this computer, once Anthropic has said it is good (throws [ClaudeError] where not); '' forgets it.
  Future<void> keepKey(String key) async {
    final k = key.trim();
    if (k.isNotEmpty) await ClaudeHost.instance.check(k);
    await ClaudeHost.instance.secrets.write(keyName, k);
    notifyListeners();
  }

  /// Forgets the app's chat, for the next test.
  @visibleForTesting
  static void debugReset() {
    final n = _instance;
    if (n != null) {
      n._app?.removeListener(n._appChanged);
      unawaited(n.runner?.stop());
    }
    _instance = null;
  }

  /// Stops [task], wherever it runs.
  void stopTask(String task) {
    if (runner != null) {
      runner!.stopTask(task);
    } else {
      final s = dm.stateOf(task);
      if (s.status.open) dm.say(s.copyWith(status: ClaudeTaskStatus.stopped, doing: ''));
    }
  }

  // --- as a network ---------------------------------------------------------------------------------------------------

  @override
  String get id => networkId;

  @override
  String get name => 'Claude';

  @override
  InboxState get state => InboxState.ready;

  @override
  String? get error => null;

  @override
  String? get account => null;

  static const _readKey = 'claude_dm_read';
  int get _readAt => int.tryParse(_app?.choice(_readKey, '') ?? '') ?? 0;

  @override
  List<InboxChat> get chats {
    final all = dm.messages;
    final last = all.lastOrNull;
    final unread = all.where((m) => m.by == ClaudeBy.claude && m.at > _readAt).length;
    final asking = dm.askingTasks.length, open = dm.openTasks.length;
    final snippet = asking > 0
        ? (asking == 1 ? 'Waiting for your answer'.t : 'Waiting for your answers: {n}'.tf({'n': '$asking'}))
        : open > 0
            ? (open == 1 ? 'Working on 1 task'.t : 'Working on {n} tasks'.tf({'n': '$open'}))
            : last == null
                ? 'Give Claude a task'.t
                : last.text.split('\n').first;
    return [
      InboxChat(network: networkId, id: chatId, title: 'Claude', date: DateTime.fromMillisecondsSinceEpoch(last?.at ?? 0), snippet: snippet, unread: _watched ? 0 : unread, lastFromMe: last?.by == ClaudeBy.me, pinned: true),
    ];
  }

  @override
  List<InboxMessage> messagesOf(String chatId) => [for (final m in dm.messages) messageOf(m)];

  /// One message as the chat draws it: a task with a card of where it stands.
  InboxMessage messageOf(ClaudeMessage m) => InboxMessage(
        id: m.id,
        text: m.text,
        date: DateTime.fromMillisecondsSinceEpoch(m.at),
        mine: m.by == ClaudeBy.me,
        sender: m.by == ClaudeBy.me ? '' : 'Claude',
        senderId: m.by == ClaudeBy.me ? '' : 'claude',
        thread: m.root,
        cards: m.isTask ? [cardOf(dm.stateOf(m.id))] : const [],
      );

  /// Where a task stands, as a card under it.
  InboxCard cardOf(ClaudeTaskState s) {
    final cost = s.cost > 0 ? ' · \$${s.cost.toStringAsFixed(2)}' : '';
    final (title, color) = switch (s.status) {
      ClaudeTaskStatus.waiting => ('Waiting for a computer'.t, 0x8A8F98),
      ClaudeTaskStatus.running => ('Working'.t, 0x4F5BD5),
      ClaudeTaskStatus.asking => ('Waiting for your answer'.t, 0xE0A020),
      ClaudeTaskStatus.done => ('Done'.t, 0x2E9E5B),
      ClaudeTaskStatus.failed => ('Failed'.t, 0xD64545),
      ClaudeTaskStatus.stopped => ('Stopped'.t, 0x8A8F98),
    };
    return InboxCard(
      color: color,
      title: '$title$cost',
      text: s.status == ClaudeTaskStatus.running && s.doing.isNotEmpty ? s.doing : '',
      footer: s.runner.isEmpty ? '' : 'On {computer}'.tf({'computer': s.runner}),
      buttons: s.status.open ? [(text: 'Stop'.t, url: stopLink(s.task))] : const [],
    );
  }

  @override
  Future<void> load(String chatId, {bool older = false}) async {}

  @override
  Future<void> send(String chatId, String text) async {
    if (text.trim().isEmpty) return;
    dm.write(text.trim());
  }

  @override
  bool get hasThreads => true;

  @override
  bool get canReply => true;

  @override
  Future<void> reply(String chatId, String messageId, String text) => replyInThread(chatId, messageId, text);

  @override
  Future<void> replyInThread(String chatId, String rootId, String text) async {
    final words = text.trim();
    if (words.isEmpty) return;
    final root = dm.message(rootId)?.root ?? rootId;
    dm.write(words, root: root);
    if (words.toLowerCase() == 'stop') stopTask(root);
  }

  @override
  Future<void> markRead(String chatId) async {
    _app?.keep(_readKey, '${DateTime.now().millisecondsSinceEpoch}');
    notifyListeners();
  }

  bool _watched = false;
  @override
  set watching(String? chatId) {
    _watched = chatId == ClaudeNetwork.chatId;
    if (_watched) unawaited(markRead(ClaudeNetwork.chatId));
  }

  @override
  Future<void> start(AppState app) async => startApp(app);

  @override
  Future<void> signOut() async {}
}
