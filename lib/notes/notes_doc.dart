/// Notes (Matt, 2026-12-08: "make the notes screen more than just a chat ... the notes page becomes a single editable
/// markdown note"): one note, written as Markdown in Ghost.md's editor (packages/uplink_notes), the same on every device
/// of the account. It was Notes to self, a conversation with yourself (lib/notes_to_self.dart); what was written there
/// is folded into the note the first time it is opened ([NotesDoc.fold]), and the conversation is kept as it was.
///
/// The note goes between the account's devices as Buddies' own things do (lib/friends/buddies.dart
/// `Buddies.toOwnDevices`): by the relay to the devices on it, and by the account's own room to those on others and
/// those away. What goes is the uplink_notes package's (`NoteHistory`): each save as the lines it changed, kept in the
/// room ('kept'), a merge made here the same way, and the note whole only for a device that asks, live: the room's
/// keeping is shared with the copies of messages, which a whole note at each save would push out.
///
/// A save is made once typing stops for [NotesDoc.saveAfter], and when the note is left ([NotesDoc.flush]). As the app
/// starts, and when another device of the account says it is here, this device asks for the note whole (live): one
/// that has another version answers, and the two are merged here.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uplink_notes/uplink_notes.dart';

import '../app_state.dart';
import '../friends/buddies.dart';
import '../net/crypto.dart';
import '../net/net.dart';
import '../net/own_room.dart';
import '../net/packet.dart';
import '../sms.dart';

/// Where the note is kept and how it reaches the account's other devices. The app's is [AppNotesPort]; a test's is
/// its own.
abstract class NotesPort {
  /// The note's history as it was last kept, or empty.
  String read();
  void write(String json);

  /// Sends [body] to the account's other devices, [keep] for those away too. Whether it went.
  Future<bool> send(Map<String, Object?> body, {required bool keep});

  /// Now, in milliseconds since the epoch.
  int now();
}

class NotesDoc extends ChangeNotifier {
  NotesDoc(NotesPort port) : this._kept(port, _decode(port.read()));

  /// What was kept: the history and how far Notes to self was folded in ({'history', 'folded'}), or the history alone
  /// as it was first kept.
  NotesDoc._kept(this._port, Object? kept)
    : _history = NoteHistory.fromJson(kept is Map && kept.containsKey('history') ? kept['history'] : kept),
      _foldedTo = kept is Map && kept['folded'] is int ? kept['folded'] as int : null;

  static NotesDoc? _instance;
  static NotesDoc get instance => _instance ??= NotesDoc(AppNotesPort._unstarted());

  /// Whether Notes is the note on this install: the app has started it and runs the account's own network. A computer
  /// that follows its phone (before the phone hands it the account, or where the phone cannot) has neither a place to
  /// keep the note nor a way to the other devices, and opens Notes to self as the conversation it is on the phone.
  static bool get ready {
    if (readyForTest != null) return readyForTest!;
    final port = _instance?._port;
    return port is AppNotesPort && port.app != null && Sms.ownNetwork;
  }

  @visibleForTesting
  static bool? readyForTest;

  /// The app's own, once it has an [AppState] to keep the note in.
  static void startApp(AppState app) {
    if (_instance?._port is AppNotesPort && (_instance!._port as AppNotesPort).app != null) return;
    _instance = NotesDoc(AppNotesPort(app))..start();
  }

  /// What a message about the note is sent as.
  static const kind = 'note-mine';

  /// How long after the last letter typed a save is made.
  static const saveAfter = Duration(milliseconds: 1500);

  /// The least time between two answers of the same version, and between two askings.
  static const answerEvery = Duration(seconds: 30);

  /// How soon an asking that could not be sent (the network not up yet, as the app starts) is tried again, and how
  /// many times.
  static const askRetry = Duration(seconds: 5);
  static const askTries = 24;

  final NotesPort _port;
  final NoteHistory _history;

  /// The note's words, as typed or merged.
  String get text => _typed ?? _history.text;

  /// Typed and not yet saved.
  String? _typed;
  Timer? _saveTimer, _keepTimer, _askLater;
  int _askFailed = 0;

  /// The newest Notes to self message folded into the note here, in milliseconds; null where none has been looked at
  /// on this device.
  int? _foldedTo;

  /// When each version was last given as an answer, and when the note was last asked for.
  final Map<String, int> _answered = {};
  int _askedAt = -0x10000000000;

  /// Whether nothing has ever been written in the note on this device or heard from another.
  bool get empty => _history.head == null && _typed == null;

  static Object? _decode(String json) {
    if (json.isEmpty) return null;
    try {
      return jsonDecode(json);
    } catch (_) {
      return null;
    }
  }

  void start() {
    final port = _port;
    if (port is AppNotesPort) port.listen(this);
    unawaited(ask());
  }

  /// The note typed in: saved once typing stops.
  void edited(String words) {
    if (words == text) return;
    _typed = words;
    _saveTimer?.cancel();
    _saveTimer = Timer(saveAfter, flush);
    notifyListeners();
  }

  /// Saves what was typed now: as the note is left, the app goes to the background, or typing stops.
  void flush() {
    _saveTimer?.cancel();
    _saveTimer = null;
    final words = _typed;
    _typed = null;
    if (words == null) return;
    final message = _history.save(words, at: _port.now(), id: _newId());
    if (message != null) _tell(message);
    // Kept now, not in a moment: this is called as the app goes to the background or the note is left, after which
    // the app may be stopped before a timer fires.
    keepNow();
  }

  /// What was written in Notes to self (lib/notes_to_self.dart), oldest first, with when each was written. Where the
  /// note has nothing yet, all of it is folded into the note: each message a paragraph, a card of files its first line,
  /// which names them. That version's name is made of its words, so two devices that fold the same messages make the
  /// same version, and whatever is taken out of the note after on one is taken out of it on the other when they meet.
  ///
  /// Messages that come into the conversation after (from a device on a version before Notes was one note, or shared
  /// into it) are put at the note's end the next time it is opened. Where the note was begun on another device, the
  /// conversation as it is now is taken as in it already: that device folded the same conversation.
  void fold(List<({String body, int at})> messages) {
    final newest = messages.fold<int>(_foldedTo ?? 0, (a, m) => m.at > a ? m.at : a);
    if (empty) {
      _foldedTo = newest;
      final words = foldedText([for (final m in messages) m.body]);
      if (words.isEmpty) return keepNow();
      final message = _history.start(words, at: 0, id: 'f${NetCrypto.hex(NetCrypto.sha256(utf8.encode(words))).substring(0, 24)}');
      if (message != null) _tell(message);
      keepNow();
      notifyListeners();
      return;
    }
    final since = _foldedTo;
    _foldedTo = newest;
    if (since == null) return keepNow();
    final later = foldedText([for (final m in messages) if (m.at > since) m.body]);
    if (later.isEmpty) return keepNow();
    final now = text;
    edited(now.trim().isEmpty ? later : '${now.trimRight()}\n\n$later');
    flush();
    notifyListeners();
  }

  /// [messages] as the note's words: each a paragraph, and a card of files its first line.
  static String foldedText(List<String> messages) => [
    for (final m in messages)
      if (m.trim().isNotEmpty) m.trimLeft().startsWith('📎 ') ? m.trim().split('\n').first : m.trim(),
  ].join('\n\n');

  /// Asks the account's other devices for the note whole, at most once in [answerEvery]: one asked for sooner goes at
  /// the end of that time, and one that could not be sent is tried again after [askRetry].
  Future<void> ask() async {
    final now = _port.now();
    final wait = _askedAt + answerEvery.inMilliseconds - now;
    if (wait > 0) {
      _askLater ??= Timer(Duration(milliseconds: wait), _askAgain);
      return;
    }
    _askedAt = now;
    final sent = await _port.send(NoteAskMessage(_history.head?.id).toJson(), keep: false);
    if (sent) {
      _askFailed = 0;
      return;
    }
    // Not sent: it holds back no other asking.
    _askedAt = -0x10000000000;
    if (++_askFailed <= askTries) _askLater ??= Timer(askRetry, _askAgain);
  }

  void _askAgain() {
    _askLater = null;
    unawaited(ask());
  }

  /// Something another device of the account said about the note.
  void heard(Map body) {
    final NoteMessage? message;
    try {
      message = NoteMessage.fromJson(body);
    } catch (_) {
      return;
    }
    if (message == null) return;
    // What is typed and not yet saved is saved first, so what comes is merged with it rather than over it.
    if (_typed != null) flush();
    final NoteHeard heard;
    try {
      heard = _history.hear(message);
    } catch (_) {
      // One that cannot be read (from a newer or broken build) is passed over.
      return;
    }
    if (heard.tell != null) _tell(heard.tell!);
    if (heard.answer != null) _answer(heard.answer!);
    if (heard.ask) unawaited(ask());
    if (heard.text != null) {
      _keep();
      notifyListeners();
    }
  }

  void _tell(NoteMessage message) => unawaited(_port.send(message.toJson(), keep: true));

  /// An answer, live: the same version at most once in [answerEvery].
  void _answer(NoteMessage message) {
    final id = switch (message) {
      NoteVersionMessage(:final version) => version.id,
      // A hand-over (the other device to merge, its base being gone here) is not held back by a plain answer.
      NoteWholeMessage(:final version, :final youMerge) => youMerge ? 'n${version.id}' : version.id,
      NoteAskMessage() => '?',
    };
    final now = _port.now();
    if (now - (_answered[id] ?? (-0x10000000000)) < answerEvery.inMilliseconds) return;
    _answered[id] = now;
    unawaited(_port.send(message.toJson(), keep: false));
  }

  /// Kept a moment after a change, so typing and merging write once.
  void _keep() {
    _keepTimer?.cancel();
    _keepTimer = Timer(const Duration(seconds: 2), keepNow);
  }

  @visibleForTesting
  void keepNow() {
    _keepTimer?.cancel();
    _keepTimer = null;
    _port.write(jsonEncode({'history': _history.toJson(), 'folded': ?_foldedTo}));
  }

  /// A save's name: never a merge's ([NoteHistory.isMerge]) or a fold's.
  static String _newId() => 's${NetCrypto.hex(NetCrypto.randomBytes(9))}';

  @visibleForTesting
  NoteHistory get history => _history;

  @override
  void dispose() {
    _saveTimer?.cancel();
    _keepTimer?.cancel();
    _askLater?.cancel();
    super.dispose();
  }
}

/// The app's: the note kept with the app's choices, and sent to the account's own devices as Buddies' own things are.
class AppNotesPort implements NotesPort {
  AppNotesPort(AppState this.app);
  AppNotesPort._unstarted() : app = null;

  final AppState? app;

  static const _key = 'notes_doc';

  @override
  String read() => app?.choice(_key, '') ?? '';

  @override
  void write(String json) => app?.keep(_key, json);

  @override
  int now() => DateTime.now().millisecondsSinceEpoch;

  /// Only where this install runs the account's own network: a computer that follows its phone has none.
  @override
  Future<bool> send(Map<String, Object?> body, {required bool keep}) async {
    if (app == null || !Sms.ownNetwork) return false;
    try {
      return (await Net.instance.sendMine(Envelope(kind: NotesDoc.kind, body: body), room: keep ? 'kept' : 'live')).sent;
    } catch (_) {
      return false;
    }
  }

  /// What the account's other devices say of the note, and their saying they are here, which has the note asked for.
  void listen(NotesDoc doc) {
    Net.instance.listen((r) {
      if (!r.sealed || !Sms.ownNetwork) return;
      final me = Buddies.instance.me?.id;
      if (me == null || r.peer.id != me) return;
      if (r.envelope.kind == NotesDoc.kind) {
        doc.heard(r.envelope.body);
      } else if (r.envelope.kind == OwnRoom.helloKind) {
        unawaited(doc.ask());
      }
    });
  }
}
