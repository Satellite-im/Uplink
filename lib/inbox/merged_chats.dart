import 'dart:async';

import 'package:flutter/foundation.dart';

import 'dart:io' show Directory, File;

import '../app_state.dart';
import '../files/files_model.dart' show SpaceFile;
import '../files/files_store.dart';
import '../files/received_file.dart';
import '../friends/file_card.dart';
import '../friends/friend_files.dart';
import '../platform_info.dart';
import '../standalone/chats.dart' show UsernameChats;
import '../voice/voice.dart' show VoiceChannel;
import '../friends/friends.dart';
import '../sms.dart';
import 'chat_links.dart';
import 'inbox.dart';

/// One person's chats on several networks as one chat (Matt, 2026-12-09: "he talks to Kevin on Discord, Telegram, Uplink
/// DMs and Instagram. He wants to mark all of those as the same person, so they show as one DM in the chat list. That DM
/// gets a dropdown ... for choosing which platform the next message goes out on").
///
/// It is a network of its own to the screens ([id] 'linked', a chat for each person, by the person's id from
/// [ChatLinks]), so the list draws its row and lib/ui/inbox_ui.dart its page with the composer every network's chat has.
/// Under that it is its members': a chat on another network, or a conversation with one person kept with the phone's
/// messages (an Uplink friend's, or a number's texts). It is never in [Inbox.networks], so Settings never lists it;
/// [Inbox.named] finds it by its id, so whatever finds a chat's network by its id (marking read, a message kept to send
/// later) finds it too.
///
/// - **History**: every member's messages, oldest first by when each was written, each with [InboxMessage.via] saying
///   where. A message's [InboxMessage.id] is its member's address and its own id, so what is done to it (a reaction, a
///   reply, deleting it) is done on its own network.
/// - **Where the next message goes** ([target]): the member where the conversation was last (the newest message, theirs
///   or yours), unless the person chose another from the dropdown since ([ChatLinks.choose]).
/// - **The list**: one row while two or more of the person's chats are here; a member alone is drawn as itself. Its
///   unread count is its members', summed; its row is pinned where any member is; it is in the Archive once every
///   member is archived, and archiving it archives them all.
class MergedChats extends InboxNetwork {
  MergedChats._();
  static MergedChats instance = MergedChats._();

  @visibleForTesting
  static void reset() => instance = MergedChats._();

  /// Whether [address] is an Uplink friend: their conversation goes over the internet. Replaced in a test.
  static bool Function(String address) isFriend = (address) => Friends.instance.isFriend(address);

  /// Sends [words] to [address]'s conversation: to a friend over the internet, as their own page does, else as a text.
  /// Replaced in a test.
  static Future<void> Function(String address, String words) sendWords = (address, words) async {
    if (isFriend(address) && await Friends.instance.sendText(address, words)) return;
    await Sms.instance.send([address], words);
  };

  static const networkId = 'linked';

  @override
  String get id => networkId;

  /// Where the next message goes, as the composer says it ("Message on Telegram"): the name of [target]'s network.
  @override
  String get name => _chosenName ?? 'Linked chats';
  String? _chosenName;

  @override
  InboxState get state => InboxState.ready;

  @override
  String? get error => null;

  @override
  String? get account => null;

  // --- the conversations with one person kept with the phone's messages, as the list has them ------------------------

  /// Each one-person conversation the list holds, by its person's address: told by the list as it reads them
  /// (lib/ui/conversations.dart), since the phone's store is read there.
  final Map<String, Conversation> _texts = {};

  /// The list read its conversations: those with one person are kept, by address. Says whether any linked one changed.
  bool noteTexts(Iterable<Conversation> conversations) {
    var changed = false;
    final linked = ChatLinks.instance;
    for (final c in conversations) {
      if (c.people.length != 1 || c.groupId != null) continue;
      final address = c.people.first.address;
      final had = _texts[address];
      _texts[address] = c;
      if (linked.personOf(ChatLinks.text(address)) != null && (had == null || had.date != c.date || had.unread != c.unread || had.snippet != c.snippet || had.archived != c.archived)) changed = true;
    }
    if (changed) _changedSoon();
    return changed;
  }

  /// Every one-person conversation the list has told of.
  Iterable<Conversation> get texts => _texts.values;

  /// The one-person conversation with [address], where the list has it.
  Conversation? textOf(String address) => _texts[address];

  /// Told after the frame being built: the list tells of its conversations while it is built.
  bool _due = false;
  void _changedSoon() {
    if (_due) return;
    _due = true;
    scheduleMicrotask(() {
      _due = false;
      notifyListeners();
    });
  }

  // --- members ---------------------------------------------------------------------------------------------------------

  /// One of a person's chats, as it stands here now.
  ({String address, InboxNetwork? network, String chatId, InboxChat? chat, Conversation? text})? _member(String address) {
    if (address.startsWith('text:')) {
      final c = _texts[address.substring(5)];
      return c == null ? null : (address: address, network: null, chatId: address.substring(5), chat: null, text: c);
    }
    final colon = address.indexOf(':');
    if (colon <= 0) return null;
    final n = Inbox.instance.named(address.substring(0, colon));
    if (n == null || n is MergedChats || n.state != InboxState.ready) return null;
    final chatId = address.substring(colon + 1);
    // Listed or archived; one deleted, blocked or held back here (lib/inbox/human_check.dart) is not one of theirs now.
    final c = n.shownChats.where((c) => c.id == chatId).firstOrNull ?? n.archivedChats.where((c) => c.id == chatId).firstOrNull;
    return c == null ? null : (address: address, network: n, chatId: chatId, chat: c, text: null);
  }

  /// [person]'s chats that are here now, in the order they were linked.
  List<({String address, InboxNetwork? network, String chatId, InboxChat? chat, Conversation? text})> membersOf(String person) =>
      [for (final a in ChatLinks.instance.membersOf(person)) ?_member(a)];

  /// The person [address] is drawn as, where it is linked to one with another chat here: then the list draws that
  /// person's row and not this chat's own.
  String? foldedInto(String address) {
    final person = ChatLinks.instance.personOf(address);
    if (person == null) return null;
    return membersOf(person).length >= 2 ? person : null;
  }

  /// Whether the list leaves out [c]'s own row, it being drawn in a person's.
  bool folds(InboxChat c) => c.network != networkId && foldedInto(ChatLinks.chat(c.network, c.id)) != null;

  /// Whether the list leaves out the conversation [c], it being drawn in a person's.
  bool foldsText(Conversation c) => c.people.length == 1 && c.groupId == null && foldedInto(ChatLinks.text(c.people.first.address)) != null;

  /// Where a member is: the network's id, 'uplink' for a friend's conversation, 'sms' for texts.
  static String viaOf(String address) {
    if (!address.startsWith('text:')) return address.substring(0, address.indexOf(':'));
    return isFriend(address.substring(5)) ? 'uplink' : 'sms';
  }

  /// What a member's place is called: its network's name, "Uplink", or "Text message".
  static String placeName(String address) {
    final via = viaOf(address);
    return via == 'uplink' ? 'Uplink' : via == 'sms' ? 'Text message' : (Inbox.instance.named(via)?.name ?? via);
  }

  static bool _archived(({String address, InboxNetwork? network, String chatId, InboxChat? chat, Conversation? text}) m) =>
      m.text != null ? m.text!.archived : !m.network!.shownChats.any((c) => c.id == m.chatId);

  /// Whether any of [person]'s chats is called something [query] finds: a search for the name they have on one network
  /// finds the chat they are drawn in.
  bool answers(String person, String query) {
    final q = query.toLowerCase();
    return membersOf(person).any((m) => (m.text?.title ?? m.chat!.title).toLowerCase().contains(q));
  }

  static DateTime _dateOf(({String address, InboxNetwork? network, String chatId, InboxChat? chat, Conversation? text}) m) => m.text?.date ?? m.chat!.date;

  /// The chat [person] is drawn as, made from [members]: the name of the first linked, the newest member's last words.
  InboxChat? _chatOf(String person, List<({String address, InboxNetwork? network, String chatId, InboxChat? chat, Conversation? text})> members) {
    if (members.length < 2) return null;
    final newest = members.reduce((a, b) => _dateOf(b).isAfter(_dateOf(a)) ? b : a);
    final first = members.first;
    final title = first.text?.title ?? first.chat!.title;
    var unread = 0;
    var pinned = false, muted = true;
    String? avatar;
    for (final m in members) {
      unread += m.text != null ? (m.text!.unread ? 1 : 0) : m.chat!.unread;
      pinned = pinned || (m.text?.pinned ?? m.network!.isPinned(m.chat!));
      muted = muted && (m.text?.muted ?? m.chat!.muted);
      avatar ??= m.text?.people.first.photo ?? m.chat?.avatar;
    }
    final n = newest.text;
    return InboxChat(
      network: networkId,
      id: person,
      title: title,
      date: _dateOf(newest),
      snippet: n != null ? n.snippet.replaceFirst(RegExp(r'^You: '), '') : newest.chat!.snippet,
      unread: unread,
      avatar: avatar,
      lastFromMe: n != null ? n.snippet.startsWith('You: ') : newest.chat!.lastFromMe,
      pinned: pinned,
      muted: muted,
    );
  }

  /// Each person with two or more chats here, as a chat: those with any member not archived ([archived] false), or
  /// those with every member archived.
  List<InboxChat> _people({required bool archived}) {
    final out = <InboxChat>[];
    for (final person in ChatLinks.instance.people.keys) {
      final members = membersOf(person);
      if (members.length < 2) continue;
      final all = members.every(_archived);
      if (all != archived) continue;
      final c = _chatOf(person, archived ? members : [for (final m in members) if (!_archived(m)) m].ifEmpty(members));
      if (c != null) out.add(c);
    }
    out.sort((a, b) => b.date.compareTo(a.date));
    return out;
  }

  @override
  List<InboxChat> get chats => _people(archived: false);

  @override
  List<InboxChat> get shownChats => chats;

  @override
  List<InboxChat> get archivedChats => _people(archived: true);

  /// [person] drawn as one chat, archived or not; null where fewer than two of their chats are here.
  InboxChat? chatOf(String person) => _chatOf(person, membersOf(person));

  @override
  int get unreadChats => chats.where((c) => c.unread > 0).length;

  // --- where the next message goes -------------------------------------------------------------------------------------

  /// The member [person]'s next message goes to: the one chosen from the dropdown, unless something newer has happened
  /// in another since; else the one with the newest message.
  String? target(String person) {
    final members = membersOf(person);
    if (members.isEmpty) return null;
    final newest = members.reduce((a, b) => _dateOf(b).isAfter(_dateOf(a)) ? b : a);
    final chosen = ChatLinks.instance.chosen(person);
    if (chosen != null) {
      final m = members.where((m) => m.address == chosen.address).firstOrNull;
      if (m != null && (newest.address == m.address || !_dateOf(newest).isAfter(chosen.at))) return m.address;
    }
    return newest.address;
  }

  /// Sends [person]'s next messages on [address], from the dropdown. Kept as a choice even where it is the one already
  /// kept, since a newer message elsewhere may have outdone it ([target]); nothing is written where it is where the next
  /// goes already.
  void choose(String person, String address) {
    if (target(person) == address) return;
    ChatLinks.instance.choose(person, address);
    notifyListeners();
  }

  /// The member the composer of [person]'s chat writes to, as [name] and the abilities ask it: set by the page.
  String? _writing;
  set writing(String? person) {
    _writing = person;
    final t = person == null ? null : target(person);
    _chosenName = t == null ? null : placeName(t);
  }

  ({String address, InboxNetwork? network, String chatId, InboxChat? chat, Conversation? text})? get _writer {
    final p = _writing;
    if (p == null) return null;
    final t = target(p);
    return t == null ? null : _member(t);
  }

  @override
  void notifyListeners() {
    // The name the composer says follows the target, which follows what is newest.
    if (_writing != null) writing = _writing;
    super.notifyListeners();
  }

  // --- messages --------------------------------------------------------------------------------------------------------

  /// The parts of a message's id here: its member's address, then its own id.
  static const _sep = '\u001e';
  static (String, String)? split(String id) {
    final i = id.indexOf(_sep);
    return i < 0 ? null : (id.substring(0, i), id.substring(i + 1));
  }

  /// Each conversation of texts' messages once read, by address, the oldest first: as the phone gave them, and as
  /// they are drawn here (made again as a picture of theirs is brought down).
  final Map<String, List<Message>> _textRaw = {};
  final Map<String, List<InboxMessage>> _textMessages = {};

  /// Where each file of a conversation of texts is to be had, by its number here: a part of a text the phone keeps
  /// (its id), or a file on a card a friend sent ([FileCard]: its space and the file). And where each is on this
  /// device once brought down.
  final Map<int, Object> _textFiles = {};
  final Map<int, String> _textPaths = {};
  final Set<int> _textFetching = {};

  /// Reads a part of a text from the phone. Replaced in a test.
  static Future<Uint8List?> Function(int id) readPart = (id) => Sms.instance.part(id);

  /// Brings down a file a friend's card names. Replaced in a test.
  static Future<String> Function(VoiceChannel space, SpaceFile file) fetchCardFile = (space, file) => FilesStore.instance.fetch(space, file);

  /// Sends files to a friend by username, as their conversation does. Replaced in a test.
  static Future<void> Function(String address, List<String> paths) sendFriendFiles = sendFilesToFriend;

  /// Sends files to a number as a picture message, [caption] with them. Replaced in a test.
  static Future<void> Function(String address, String caption, List<String> paths) sendTextFiles =
      (address, caption, paths) => Sms.instance.send([address], caption, attachments: paths);

  /// The files of every member's messages by a number of their own here, and back: two networks may each have a file 7.
  final Map<(String, int), int> _fileIds = {};
  final Map<int, (String, int)> _files = {};
  int _nextFile = 1;
  int _fileOf(String address, int id) => _fileIds[(address, id)] ??= () {
        final n = _nextFile++;
        _files[n] = (address, id);
        return n;
      }();

  /// The messages as last put together, and what they were put together from.
  final Map<String, (String, List<InboxMessage>)> _made = {};
  final Map<String, InboxMessage> _originals = {};

  @override
  List<InboxMessage> messagesOf(String chatId) {
    final members = membersOf(chatId);
    final key = [for (final m in members) '${m.address}@${m.network?.stamp ?? identityHashCode(_textMessages[m.address])}'].join('|');
    final had = _made[chatId];
    if (had != null && had.$1 == key) return had.$2;
    final all = <InboxMessage>[];
    for (final m in members) {
      final via = viaOf(m.address);
      final own = m.network != null ? m.network!.shownMessages(m.chatId) : (_textMessages[m.address] ?? const <InboxMessage>[]);
      for (final x in own) {
        final id = '${m.address}$_sep${x.id}';
        _originals[id] = x;
        // A text's files are numbered here already (fromText); a network's are numbered here now.
        all.add(_as(x, id: id, via: via, address: m.address, renumber: m.network != null));
      }
    }
    // Oldest first, by when each was written; one network's own order kept where two share a moment.
    final order = {for (final (i, x) in all.indexed) x.id: i};
    all.sort((a, b) {
      final c = a.date.compareTo(b.date);
      return c != 0 ? c : order[a.id]!.compareTo(order[b.id]!);
    });
    _made[chatId] = (key, all);
    return all;
  }

  @override
  List<InboxMessage> shownMessages(String chatId) => messagesOf(chatId);

  InboxMessage _as(InboxMessage x, {required String id, required String via, required String address, bool renumber = true}) => InboxMessage(
        id: id,
        text: x.text,
        date: x.date,
        mine: x.mine,
        sender: x.sender,
        state: x.state,
        media: [
          for (final f in x.media)
            InboxMedia(
                kind: f.kind,
                fileId: renumber ? _fileOf(address, f.fileId) : f.fileId,
                path: f.path,
                name: f.name,
                size: f.size,
                width: f.width,
                height: f.height,
                duration: f.duration,
                thumbId: f.thumbId == null || !renumber ? f.thumbId : _fileOf(address, f.thumbId!),
                thumbPath: f.thumbPath),
        ],
        reactions: x.reactions,
        replyTo: x.replyTo == null ? null : '$address$_sep${x.replyTo}',
        replyText: x.replyText,
        replySender: x.replySender,
        event: x.event,
        edited: x.edited,
        versions: x.versions,
        mentions: x.mentions,
        senderId: x.senderId,
        cards: x.cards,
        cardsOnly: x.cardsOnly,
        via: via,
      );

  /// A text of [address]'s conversation as a message of a network's is: its pictures and files as media, a friend's
  /// card of files ([FileCard]) as the files it names.
  InboxMessage fromText(String address, Message m) {
    final card = m.attachments.isEmpty ? FileCard.of(m.body, by: m.outgoing ? 'me' : m.address, at: m.date.millisecondsSinceEpoch) : null;
    InboxMedia media(int key, Object source, {required String kind, String? name, int size = 0, int width = 0, int height = 0}) {
      final id = _fileOf(address, key);
      _textFiles[id] = source;
      return InboxMedia(kind: kind, fileId: id, path: _textPaths[id], name: name, size: size, width: width, height: height);
    }

    return InboxMessage(
      id: '${m.kind}${m.id}',
      // A card's words are where its files are, for an app that can't draw them: its files are drawn instead.
      text: card != null ? '' : m.body,
      date: m.date,
      mine: m.outgoing,
      state: switch (m.state) { 'failed' => 'failed', 'sending' || 'pending' || 'queued' || 'waiting' => 'sending', _ => 'sent' },
      media: card != null
          ? [
              for (final (i, f) in card.files.indexed)
                // Kept apart from the phone's parts, whose ids are never below zero.
                media(-(m.id * FileCard.mostFiles + i) - 1, (FileCard.channelOf(card.seed), f),
                    kind: InboxMedia.kindOf(f.mime), name: f.name, size: f.size, width: f.width, height: f.height),
            ]
          : [
              for (final a in m.attachments)
                media(a.id, a.id, kind: a.isImage ? (a.isSticker ? 'sticker' : 'photo') : a.isVideo ? 'video' : a.isAudio ? 'audio' : 'file', name: a.name),
            ],
    );
  }

  /// Draws [address]'s conversation of texts again from what the phone gave.
  void _remakeText(String address) {
    final raw = _textRaw[address];
    if (raw == null) return;
    _textMessages[address] = [for (final m in raw) if (m.kind != 'pending') fromText(address, m)];
  }

  /// The file of a conversation of texts numbered [id] here, brought to this device: a part read from the phone and
  /// kept where a conversation's own files are (lib/ui/text_attachment.dart), or a card's file brought down.
  Future<String?> _textFile(int id) async {
    final had = _textPaths[id];
    if (had != null) return had;
    final source = _textFiles[id];
    String? path;
    try {
      if (source is (VoiceChannel, SpaceFile)) {
        path = await fetchCardFile(source.$1, source.$2);
      } else if (source is int) {
        final sep = PlatformInfo.pathSeparator;
        final dir = Directory('${Directory.systemTemp.path}${sep}ghost-text-files$sep$source');
        final file = File('${dir.path}${sep}part');
        if (await file.exists() && await file.length() > 0) {
          path = file.path;
        } else {
          final bytes = await readPart(source);
          if (bytes != null && bytes.isNotEmpty) {
            await dir.create(recursive: true);
            await file.writeAsBytes(bytes, flush: true);
            // Drawn at once: a picture doesn't wait for its mark.
            unawaited(markFromInternet(file.path));
            path = file.path;
          }
        }
      }
    } catch (e) {
      debugPrint('linked: a file of a conversation of texts was not brought: $e');
    }
    if (path == null) return null;
    _textPaths[id] = path;
    final address = _files[id]?.$1;
    if (address != null) {
      _remakeText(address);
      notifyListeners();
    }
    return path;
  }

  StreamSubscription<int>? _smsChanges;

  Future<void> _loadText(String address) async {
    final c = _texts[address.substring(5)];
    if (c == null) return;
    try {
      final list = await Sms.instance.messages(c.id);
      // The phone gives the newest first.
      _textRaw[address] = list.reversed.toList();
      _remakeText(address);
      notifyListeners();
    } catch (e) {
      debugPrint('linked: $address\'s texts were not read: $e');
    }
    _smsChanges ??= Sms.instance.changes.stream.listen((thread) {
      for (final e in _textMessages.keys.toList()) {
        if (_texts[e.substring(5)]?.id == thread) unawaited(_loadText(e));
      }
    });
  }

  @override
  Future<void> load(String chatId, {bool older = false}) async {
    await Future.wait([
      for (final m in membersOf(chatId))
        if (m.network != null) m.network!.load(m.chatId, older: older) else if (!older) _loadText(m.address),
    ]);
  }

  @override
  Future<void> markRead(String chatId) async {
    await Future.wait([
      for (final m in membersOf(chatId))
        if (m.network != null && m.chat!.unread > 0) m.network!.markRead(m.chatId) else if (m.text != null && m.text!.unread) Sms.instance.markRead(m.text!.id),
    ]);
  }

  /// The person whose chat is open, whose members were told they are watched.
  String? _watched;

  @override
  set watching(String? chatId) {
    final was = _watched;
    _watched = chatId;
    writing = chatId;
    for (final m in membersOf(chatId ?? was ?? '')) {
      if (m.network != null) m.network!.watching = chatId == null ? null : m.chatId;
    }
  }

  @override
  Future<void> send(String chatId, String text) async {
    final t = target(chatId);
    final m = t == null ? null : _member(t);
    if (m == null) throw StateError('None of these chats is signed in');
    if (m.network != null) return m.network!.send(m.chatId, text);
    await sendWords(m.chatId, text);
  }

  /// Files go everywhere a chat's own page sends them: a network's where it can, an Uplink friend's as a card, a number's
  /// as a picture message.
  @override
  bool get canSendFiles {
    final w = _writer;
    if (w == null) return false;
    return w.network?.canSendFiles ?? true;
  }

  @override
  Future<void> sendFiles(String chatId, List<String> paths, {String caption = '', bool voice = false, bool sticker = false}) async {
    final t = target(chatId);
    final m = t == null ? null : _member(t);
    if (m == null) throw StateError('None of these chats is signed in');
    final n = m.network;
    if (n != null) return n.sendFiles(m.chatId, paths, caption: caption, voice: voice, sticker: sticker);
    // A conversation kept with the phone's messages: to a friend by username as a card of files, then the words; to a
    // number as a picture message with the words.
    if (UsernameChats.isUsername(m.chatId)) {
      await sendFriendFiles(m.chatId, paths);
      if (caption.trim().isNotEmpty) await sendWords(m.chatId, caption);
      return;
    }
    await sendTextFiles(m.chatId, caption, paths);
  }

  /// The member a message here is from, and its own id there.
  (InboxNetwork, String, String)? _on(String messageId) {
    final s = split(messageId);
    if (s == null) return null;
    final m = _member(s.$1);
    return m?.network == null ? null : (m!.network!, m.chatId, s.$2);
  }

  @override
  Future<String?> fileOf(int fileId) async {
    if (_textFiles.containsKey(fileId)) return _textFile(fileId);
    final f = _files[fileId];
    if (f == null) return null;
    return _member(f.$1)?.network?.fileOf(f.$2);
  }

  @override
  void wantFile(int fileId) {
    if (_textFiles.containsKey(fileId)) {
      if (_textPaths.containsKey(fileId) || !_textFetching.add(fileId)) return;
      unawaited(_textFile(fileId).whenComplete(() => _textFetching.remove(fileId)));
      return;
    }
    final f = _files[fileId];
    if (f != null) _member(f.$1)?.network?.wantFile(f.$2);
  }

  @override
  bool get canReact => _writer?.network?.canReact ?? false;

  @override
  List<String> get reactionChoices => _writer?.network?.reactionChoices ?? super.reactionChoices;

  @override
  Future<void> react(String chatId, String messageId, String emoji, {bool remove = false}) {
    final on = _on(messageId);
    if (on == null) return Future.error(UnsupportedError('Reactions can\'t be put on texts from here'));
    return on.$1.react(on.$2, on.$3, emoji, remove: remove);
  }

  @override
  bool get canReply => _writer?.network?.canReply ?? false;

  @override
  bool get hasThreads => false;

  @override
  bool get replyIsThread => false;

  @override
  Future<void> reply(String chatId, String messageId, String text) async {
    final on = _on(messageId);
    // A reply goes where the message it answers is.
    if (on == null) return send(chatId, text);
    return on.$1.reply(on.$2, on.$3, text);
  }

  @override
  bool canEdit(String chatId, InboxMessage m) {
    final on = _on(m.id);
    final x = _originals[m.id];
    return on != null && x != null && on.$1.canEdit(on.$2, x);
  }

  @override
  Future<void> editMessage(String chatId, String messageId, String text) {
    final on = _on(messageId);
    if (on == null) return Future.error(UnsupportedError('This message can\'t be changed from here'));
    return on.$1.editMessage(on.$2, on.$3, text);
  }

  @override
  bool canDeleteForEveryone(String chatId, InboxMessage message) {
    final on = _on(message.id);
    final x = _originals[message.id];
    return on != null && x != null && on.$1.canDeleteForEveryone(on.$2, x);
  }

  @override
  Future<void> deleteMessage(String chatId, String messageId, {bool forEveryone = false}) async {
    final on = _on(messageId);
    if (on == null) return;
    return on.$1.deleteMessage(on.$2, on.$3, forEveryone: forEveryone);
  }

  @override
  InboxPresence? presenceOf(String id) {
    InboxPresence? best;
    for (final m in membersOf(id)) {
      final p = m.network?.presenceOf(m.chatId);
      if (p == null) continue;
      if (p.online) return p;
      if (best == null || (p.lastSeen != null && (best.lastSeen == null || p.lastSeen!.isAfter(best.lastSeen!)))) best = p;
    }
    return best;
  }

  @override
  Future<void> archive(String chatId, bool archived) async {
    await Future.wait([
      for (final m in membersOf(chatId))
        if (m.network != null) m.network!.archive(m.chatId, archived) else if (m.text != null && m.text!.archived != archived) Sms.instance.archive(m.text!.id, archived),
    ]);
    notifyListeners();
  }

  @override
  Future<void> pin(String chatId, bool pinned) async {
    await Future.wait([
      for (final m in membersOf(chatId))
        if (m.network != null) m.network!.pin(m.chatId, pinned) else if (m.text != null && m.text!.pinned != pinned) Sms.instance.threadFlag('pinned', m.text!.id, pinned).then((_) => Sms.instance.changes.add(m.text!.id)),
    ]);
    notifyListeners();
  }

  @override
  bool isPinned(InboxChat chat) => chat.pinned;

  @override
  Future<void> deleteChat(String chatId) async {
    final members = membersOf(chatId);
    ChatLinks.instance.separate(chatId);
    await Future.wait([
      for (final m in members)
        if (m.network != null) m.network!.deleteChat(m.chatId) else if (m.text != null) Sms.instance.deleteThread(m.text!.id),
    ]);
    notifyListeners();
  }

  // --- kept up to date -------------------------------------------------------------------------------------------------

  /// What it listens to while anyone listens to it: every network, and the links.
  Listenable? _from;
  int _listeners = 0;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_listeners++ == 0) {
      _from = Listenable.merge([Inbox.instance.changes, ChatLinks.instance]);
      _from!.addListener(notifyListeners);
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (_listeners > 0 && --_listeners == 0) {
      _from?.removeListener(notifyListeners);
      _from = null;
    }
  }

  @override
  Future<void> start(AppState app) async {}

  @override
  Future<void> signOut() async {}
}

extension<T> on List<T> {
  List<T> ifEmpty(List<T> other) => isEmpty ? other : this;
}
