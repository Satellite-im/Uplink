/// The Claude chat as Messages shows it (lib/claude/claude_dm.dart): a network's chat, pinned near the top until
/// unpinned, while the Claude plugin is on, with its tasks as threads, drawn by lib/ui/inbox_ui.dart as every network's
/// chat is, with the composer every chat has.
///
/// - **A task** is a message written in the chat itself; Claude's words about it are in its thread, as replies: its word
///   on how it is going as it works, then its answer. Only answers count as unread.
/// - **Where it stands** is a card on the task's own message: waiting, running (and what it is doing now), waiting for
///   your answer, done, failed or stopped, with what it has cost, and Stop while it runs ([stopLink]).
/// - **Stop** is that card's button, or "stop" written in the task's thread.
/// - **Working** is said over a task's thread's box while Claude works on it, with what it is doing now, or that it
///   waits its turn, or that its computer has gone quiet ([busyIn]); over the chat's box, how many it works on.
/// - **Pictures and files** go with a task or a reply in its thread from the box's + (or pasted), and come back from
///   Claude in the thread (lib/claude/claude_files.dart; Matt, 2026-12-10: "Add the ability for the Claude plugin to
///   view and send images in chat").
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory;

import 'package:flutter/foundation.dart';

import '../analytics/analytics.dart';
import '../app_state.dart';
import '../circles/claude.dart' show ClaudeHost, ClaudePlugin;
import '../friends/buddies.dart';
import '../friends/file_card.dart';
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
import 'claude_browser.dart' show ClaudeBrowsing;
import 'claude_dm.dart';
import 'claude_files.dart';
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
      // A computer's word that it is ready for tasks (`here`, every ClaudeDm.readyEvery) goes by the account's own room
      // alone, to the devices in it now: by the relay it would be kept for a phone that is closed, filling its mailbox
      // and waking it (relay/lib/hub.dart's push) every beat. A phone that opens asks, and is told then.
      final here = body.containsKey('here');
      return (await Net.instance.sendMine(Envelope(kind: kind, body: body, ack: !here), room: keep ? 'kept' : 'live', relay: !here)).sent;
    } catch (_) {
      return false;
    }
  }

  void listen(ClaudeDm dm) {
    Net.instance.listen((r) {
      if (!r.sealed || !Sms.ownNetwork) return;
      final me = Buddies.instance.me?.id;
      if (me == null || r.peer.id != me) return;
      // Heard from the account's own devices: the connection is up, so what could not be sent goes now.
      unawaited(dm.retryOwed());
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
    dm.addListener(_readyChanged);
  }

  /// Told when Claude goes online or offline (a computer ready for tasks, or none): with the networks' presence
  /// (Inbox.presenceChanges), so every face of Claude's shows it, whichever instance is the app's.
  static final presence = PresenceChanges();

  bool? _wasReady;
  void _readyChanged() {
    final now = dm.ready;
    if (now == _wasReady) return;
    _wasReady = now;
    presenceChanges.changed();
    presence.changed();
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

  /// Claude's address, as a face is drawn for it: the chat's and Claude's in it (lib/ui/common.dart draws its mark).
  static const address = '$networkId:$chatId';

  /// What the card's Stop button opens: the app takes it ([act]), nothing is opened.
  static String stopLink(String task) => 'uplink-claude:stop/$task';

  /// What a card's Archive and Unarchive buttons open.
  static String archiveLink(String task, {bool on = true}) => 'uplink-claude:${on ? 'archive' : 'unarchive'}/$task';

  /// Whether [url] is one of the chat's own buttons.
  static bool owns(String url) => url.startsWith('uplink-claude:');

  /// Does what one of the chat's own buttons says.
  void act(String url) {
    if (url.startsWith('uplink-claude:stop/')) stopTask(url.substring('uplink-claude:stop/'.length));
    if (url.startsWith('uplink-claude:archive/')) dm.archive(url.substring('uplink-claude:archive/'.length));
    if (url.startsWith('uplink-claude:unarchive/')) dm.archive(url.substring('uplink-claude:unarchive/'.length), on: false);
  }

  // --- the model and effort, chosen over the box (Matt, 2026-12-10: "I want to have ability to change the model and
  // effort from the chatbar") -------------------------------------------------------------------------------------------

  static const _modelKey = 'claude_pick_model', _effortKey = 'claude_pick_effort';

  /// What this device's box writes with: a word of ClaudeDeskSetup.models and .efforts, or '' for the computer's own
  /// choice in Settings › Claude.
  String get pickedModel => _app?.choice(_modelKey, '') ?? '';
  String get pickedEffort => _app?.choice(_effortKey, '') ?? '';

  static String modelName(String m) => switch (m) {
        'fable' => 'Fable 5.2',
        'opus' => 'Opus 5.5',
        'sonnet' => 'Sonnet 5.5',
        'haiku' => 'Haiku 5.5',
        _ => 'Default model'.t,
      };

  static String effortName(String e) => switch (e) {
        'low' => 'Low effort'.t,
        'medium' => 'Medium effort'.t,
        'high' => 'High effort'.t,
        'xhigh' => 'Extra high effort'.t,
        'max' => 'Max effort'.t,
        _ => 'Default effort'.t,
      };

  /// The few letters Settings › Claude's effort control has room for.
  static String effortShort(String e) => switch (e) {
        'low' => 'Low'.t,
        'medium' => 'Medium'.t,
        'high' => 'High'.t,
        'xhigh' => 'Extra'.t,
        _ => 'Max'.t,
      };

  @override
  List<InboxPick> picksIn(String chatId, {String? thread}) {
    if (chatId != ClaudeNetwork.chatId) return const [];
    return [
      InboxPick(
        id: 'model',
        title: 'Model'.t,
        value: pickedModel,
        options: [for (final m in ['', ...ClaudeDeskSetup.models]) (m, modelName(m))],
        pick: (v) {
          _app?.keep(_modelKey, v);
          notifyListeners();
        },
      ),
      InboxPick(
        id: 'effort',
        title: 'Effort'.t,
        value: pickedEffort,
        options: [for (final e in ['', ...ClaudeDeskSetup.efforts]) (e, effortName(e))],
        pick: (v) {
          _app?.keep(_effortKey, v);
          notifyListeners();
        },
      ),
    ];
  }

  // --- the tasks by where they stand, and those put away (Matt, 2026-12-10: "I want to have better organization for
  // sessions and the ability to archive messages") ----------------------------------------------------------------------

  static const _filterKey = 'claude_filter';

  @override
  String filterIn(String chatId) => chatId == ClaudeNetwork.chatId ? _filter : '';
  String get _filter {
    final f = _app?.choice(_filterKey, '') ?? '';
    return const ['you', 'working', 'done', 'archived'].contains(f) ? f : 'all';
  }

  @override
  void setFilterIn(String chatId, String id) {
    if (chatId != ClaudeNetwork.chatId) return;
    _app?.keep(_filterKey, id);
    notifyListeners();
  }

  /// Whether [task] is in the view [filter].
  bool _inView(String task, String filter) {
    final a = dm.archived(task);
    if (filter == 'archived') return a;
    if (a) return false;
    final s = dm.stateOf(task).status;
    return switch (filter) {
      'you' => s == ClaudeTaskStatus.asking,
      'working' => s.open,
      'done' => s == ClaudeTaskStatus.done || s == ClaudeTaskStatus.failed || s == ClaudeTaskStatus.stopped,
      _ => true,
    };
  }

  @override
  List<InboxFilter> filtersIn(String chatId) {
    if (chatId != ClaudeNetwork.chatId) return const [];
    final tasks = dm.tasks;
    int n(String f) => tasks.where((t) => _inView(t.id, f)).length;
    return [
      InboxFilter('all', 'All'.t),
      InboxFilter('you', 'Needs you'.t, count: n('you')),
      InboxFilter('working', 'Working'.t, count: n('working')),
      InboxFilter('done', 'Done'.t),
      InboxFilter('archived', 'Archived'.t, count: n('archived')),
    ];
  }

  @override
  bool get canSendEmoji => false;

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
        readyEvery: t == null ? ClaudeDm.readyEvery : null,
        fetchFile: (card, i) => ClaudeFiles.fetch(card, i),
        putFiles: (paths) => ClaudeFiles.put(paths),
        browserFor: t == null ? null : browserForTest,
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

  /// The browser a test's tasks use, with [forTest].
  @visibleForTesting
  static ClaudeBrowsing Function(Directory saveDir)? browserForTest;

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
    // Online, or not, on the account's other devices at once, not at the next beat.
    await runner?.sayReady();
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

  /// Claude's presence: online while a computer of the account's is ready for tasks (Matt, 2026-12-10: "it doesn't
  /// show as online when the computer is available and ready to work"), else when one last was.
  @override
  InboxPresence? presenceOf(String id) {
    if (id != chatId) return null;
    if (dm.ready) return const InboxPresence(network: 'Claude', online: true);
    final seen = dm.lastReady;
    return seen == null ? null : InboxPresence(network: 'Claude', lastSeen: seen);
  }

  static const _readKey = 'claude_dm_read';
  int get _readAt => int.tryParse(_app?.choice(_readKey, '') ?? '') ?? 0;

  @override
  List<InboxChat> get chats {
    final all = dm.messages;
    final last = all.lastOrNull;
    final unread = all.where((m) => m.by == ClaudeBy.claude && !m.progress && m.at > _readAt).length;
    final asking = dm.askingTasks.length, open = dm.openTasks.length;
    final snippet = asking > 0
        ? (asking == 1 ? 'Waiting for your answer'.t : 'Waiting for your answers: {n}'.tf({'n': '$asking'}))
        : open > 0
            ? (open == 1 ? 'Working on 1 task'.t : 'Working on {n} tasks'.tf({'n': '$open'}))
            : last == null
                ? 'Give Claude a task'.t
                : last.text.trim().isEmpty
                    ? FileCard.fromJson(last.files)?.line ?? ''
                    : last.text.split('\n').first;
    return [
      InboxChat(network: networkId, id: chatId, title: 'Claude', date: DateTime.fromMillisecondsSinceEpoch(last?.at ?? 0), snippet: snippet, unread: _watched ? 0 : unread, lastFromMe: last?.by == ClaudeBy.me, pinned: pinned),
    ];
  }

  static const _pinKey = 'claude_dm_pinned';

  /// Whether the chat is pinned at the top of Messages: it is until unpinned, and what was chosen is kept with the
  /// app's choices (GMFB-154: "Claude DM cannot be pinned or unpinned."). Unpinned, it stands among the other chats by
  /// the date of its newest message.
  bool get pinned => _app?.choice(_pinKey, '') != '0';

  /// Pins the chat or unpins it, from the same menu and slide as any other chat's.
  @override
  Future<void> pin(String chatId, bool pinned) async {
    if (chatId != ClaudeNetwork.chatId) return;
    _app?.keep(_pinKey, pinned ? '1' : '0');
    // Uplink's own pinned list, where the chat was put before its pin was its own, would hold it pinned.
    if (localList('pinned').contains(chatId)) setLocal('pinned', chatId, false);
    notifyListeners();
  }

  @override
  List<InboxMessage> messagesOf(String chatId) {
    final f = _filter;
    return [for (final m in dm.messages) if (_inView(m.root ?? m.id, f)) messageOf(m)];
  }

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
        media: _mediaOf(m),
      );

  // --- pictures and files ---------------------------------------------------------------------------------------------

  /// Each message's files by a number of their own here, and back; where each is on this device once there.
  final Map<(String, int), int> _fileIds = {};
  final Map<int, (String, int)> _files = {};
  final Map<int, String> _paths = {};
  final Set<int> _fetching = {};
  int _nextFile = 1;
  int _fileOf(String message, int i) => _fileIds[(message, i)] ??= () {
        final n = _nextFile++;
        _files[n] = (message, i);
        return n;
      }();

  List<InboxMedia> _mediaOf(ClaudeMessage m) {
    final card = FileCard.fromJson(m.files);
    if (card == null) return const [];
    return [
      for (final (i, f) in card.files.indexed)
        InboxMedia(
          kind: InboxMedia.kindOf(f.mime),
          fileId: _fileOf(m.id, i),
          path: _paths[_fileOf(m.id, i)] ?? ClaudeFiles.cached(m.files!, i),
          name: f.name,
          size: f.size,
          width: f.width,
          height: f.height,
        ),
    ];
  }

  /// Whether pictures and files can be sent: in the app, with its account (a test says so itself).
  @visibleForTesting
  bool? filesOn;

  @override
  bool get canSendFiles => filesOn ?? _app != null;

  @override
  bool get canSendFilesInThreads => canSendFiles;

  /// Words and pictures are what Claude reads: no voice messages or stickers.
  @override
  bool get canSendVoice => false;

  @override
  bool get canSendStickers => false;

  /// A task with pictures and files, [caption] its words.
  @override
  Future<void> sendFiles(String chatId, List<String> paths, {String caption = '', bool voice = false, bool sticker = false}) => _sendFiles(paths, caption);

  /// Pictures and files into a task's thread, [caption] with them.
  @override
  Future<void> sendFilesInThread(String chatId, String rootId, List<String> paths, {String caption = ''}) =>
      _sendFiles(paths, caption, root: dm.message(rootId)?.root ?? rootId);

  /// Puts the files up, then writes them: a card carries five, so more go on in the task's thread, the words with the
  /// first so Claude reads them together.
  Future<void> _sendFiles(List<String> paths, String caption, {String? root}) async {
    if (paths.isEmpty) return;
    final groups = [for (var i = 0; i < paths.length; i += FileCard.mostFiles) paths.sublist(i, (i + FileCard.mostFiles).clamp(0, paths.length))];
    final cards = [for (final g in groups) await ClaudeFiles.put(g)];
    String? task = root;
    for (final (n, card) in cards.indexed) {
      final id = dm.write(n == 0 ? caption.trim() : '', root: task, files: card, model: pickedModel, effort: pickedEffort);
      task ??= id;
      // Drawn from where they are here at once, not brought back down.
      for (final (i, p) in groups[n].indexed) {
        if (!p.startsWith('content:')) _paths[_fileOf(id, i)] = p;
      }
    }
    if (root != null && caption.trim().toLowerCase() == 'stop') stopTask(root);
  }

  @override
  Future<String?> fileOf(int fileId) async {
    final had = _paths[fileId];
    if (had != null) return had;
    final at = _files[fileId];
    final card = at == null ? null : dm.message(at.$1)?.files;
    if (at == null || card == null) return null;
    try {
      final p = await ClaudeFiles.fetch(card, at.$2);
      _paths[fileId] = p;
      notifyListeners();
      return p;
    } catch (_) {
      return null;
    }
  }

  /// Brings [fileId] down as its bubble is first drawn: tried once a run of the app.
  @override
  void wantFile(int fileId) {
    if (_paths.containsKey(fileId) || !_fetching.add(fileId)) return;
    unawaited(fileOf(fileId));
  }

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
      buttons: s.status.open
          ? [(text: 'Stop'.t, url: stopLink(s.task))]
          : dm.archived(s.task)
              ? [(text: 'Unarchive'.t, url: archiveLink(s.task, on: false))]
              : [(text: 'Archive'.t, url: archiveLink(s.task))],
    );
  }

  /// What Claude is doing on [thread]'s task, over its thread's box; over the chat's, how many tasks it works on.
  @override
  ({String words, bool live})? busyIn(String chatId, {String? thread}) {
    if (chatId != ClaudeNetwork.chatId) return null;
    if (thread == null) {
      final n = dm.runningCount;
      return n == 0 ? null : (words: n == 1 ? 'Working on 1 task'.t : 'Working on {n} tasks'.tf({'n': '$n'}), live: true);
    }
    final task = dm.message(thread)?.root ?? thread;
    final s = dm.stateOf(task);
    switch (s.status) {
      case ClaudeTaskStatus.running:
        final quiet = dm.quietFor(task);
        if (quiet != null) {
          return (words: 'No word from {computer} for {n} min · reply to carry it on'.tf({'computer': s.runner.isEmpty ? 'Claude' : s.runner, 'n': '${quiet.inMinutes.clamp(1, 9999)}'}), live: false);
        }
        final doing = s.doing.trim();
        return (
          words: doing.isEmpty
              ? 'Claude is working…'.t
              : doing == 'Thinking' || doing == 'Starting'
                  ? 'Claude is thinking…'.t
                  : 'Claude is working · {doing}'.tf({'doing': doing}),
          live: true,
        );
      case ClaudeTaskStatus.waiting:
        // Its turn comes after those written before it that wait too, and those that run now.
        final ahead = dm.aheadOf(task) + dm.runningCount;
        return (
          words: ahead == 0
              ? 'Waiting for a computer'.t
              : ahead == 1
                  ? 'In line behind 1 other task'.t
                  : 'In line behind {n} other tasks'.tf({'n': '$ahead'}),
          live: false,
        );
      case ClaudeTaskStatus.asking || ClaudeTaskStatus.done || ClaudeTaskStatus.failed || ClaudeTaskStatus.stopped:
        return null;
    }
  }

  @override
  bool canStopIn(String chatId, {String? thread}) {
    if (chatId != ClaudeNetwork.chatId || thread == null) return false;
    return dm.stateOf(dm.message(thread)?.root ?? thread).status.open;
  }

  /// Stop, on the line over a task's thread's box (Matt, 2026-12-10: "have the ability to stop").
  @override
  void stopIn(String chatId, {String? thread}) {
    if (canStopIn(chatId, thread: thread)) stopTask(dm.message(thread!)?.root ?? thread);
  }

  @override
  Future<void> load(String chatId, {bool older = false}) async {}

  @override
  Future<void> send(String chatId, String text) async {
    if (text.trim().isEmpty) return;
    dm.write(text.trim(), model: pickedModel, effort: pickedEffort);
    Analytics.instance.capture(UsageEvent.claudeTask, {'model': pickedModel, 'effort': pickedEffort, 'reply': false});
    // A new task is seen where it is written: not under a view that leaves it out.
    if (_filter == 'archived' || _filter == 'done' || _filter == 'you') setFilterIn(ClaudeNetwork.chatId, 'all');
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
    dm.write(words, root: root, model: pickedModel, effort: pickedEffort);
    Analytics.instance.capture(UsageEvent.claudeTask, {'model': pickedModel, 'effort': pickedEffort, 'reply': true});
    // Words in a task put away bring it back.
    if (dm.archived(root)) dm.archive(root, on: false);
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
