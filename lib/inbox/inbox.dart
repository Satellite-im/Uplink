import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../claude/claude_network.dart';
import '../kept_lists.dart';
import '../store_build.dart';
import 'account_helper.dart';
import 'bluesky.dart';
import 'google_chat.dart';
import 'helper_store.dart';
import 'helper_watch.dart';
import 'mastodon.dart';
import 'merged_chats.dart';
import 'matrix.dart';
import 'signal.dart';
import 'teams.dart';
import 'whatsapp.dart';
import 'telegram.dart';

/// Direct messages from other networks, read and answered in Uplink (Matt, 2026-11-15: "Let's build in telegram and
/// bluesky for now, since we can't send outbound messages anything without the ability to back and forth is
/// useless"). docs/other-apps-dms.md says why these two: each offers a real client API, read and write, that a
/// third-party app may use. Every network runs on this device and talks to its own servers: nothing about it goes
/// through ghost-sms.com.
///
/// A network is one of [InboxNetwork]; the list shows each signed-in one as a tab of its own (lib/ui/conversations.dart)
/// and its chats open in lib/ui/inbox_ui.dart.

/// Where a network stands.
enum InboxState {
  /// This build cannot run it (Telegram without its app id, or without its library on this computer).
  unavailable,

  /// Not signed in.
  signedOut,

  /// Partway through signing in: [InboxNetwork.step] says what it waits for.
  signingIn,

  /// Signed in, and its chats arriving.
  ready,
}

/// What a sign-in waits for next.
/// [elsewhere]: waiting for another device signed in to the account to approve this one (Telegram's login link).
enum InboxStep { none, phone, code, password, credentials, elsewhere }

/// A conversation on another network.
@immutable
class InboxChat {
  const InboxChat({
    required this.network,
    required this.id,
    required this.title,
    required this.date,
    this.snippet = '',
    this.unread = 0,
    this.group = false,
    this.avatar,
    this.lastFromMe = false,
    this.pinned = false,
    this.service = false,
    this.stranger = false,
    this.cold = false,
    this.flag,
    this.muted = false,
  });

  /// [InboxNetwork.id] of the network it is on.
  final String network;

  /// The network's own name for it.
  final String id;
  final String title;
  final DateTime date;
  final String snippet;
  final int unread;
  final bool group;

  /// The address of its picture, where the network gives one.
  final String? avatar;

  /// The last message was this account's.
  final bool lastFromMe;

  /// Pinned at the top of the network's own list.
  final bool pinned;

  /// The network's own account or a bot, not a person: where sign-in codes come from (Telegram's 777000).
  final bool service;

  /// Someone not in this account's contacts wrote first (Telegram's "Report spam" bar): spam is looked for (scams.dart).
  final bool stranger;

  /// A stranger wrote and this account never answered: Telegram still offers to report them (its action bar).
  final bool cold;

  /// What the network itself says of the account, where it marks it ("Telegram marks this account as a scam").
  final String? flag;

  /// Muted on the network itself (Telegram's own mute): no notification from Uplink either (lib/inbox/alerts.dart).
  final bool muted;

  /// With what a new message or a read changes; the rest (pinned, muted, the stranger marks) as it is.
  InboxChat copyWith({String? title, DateTime? date, String? snippet, int? unread, String? avatar, bool? lastFromMe}) => InboxChat(
        network: network,
        id: id,
        title: title ?? this.title,
        date: date ?? this.date,
        snippet: snippet ?? this.snippet,
        unread: unread ?? this.unread,
        group: group,
        avatar: avatar ?? this.avatar,
        lastFromMe: lastFromMe ?? this.lastFromMe,
        pinned: pinned,
        service: service,
        stranger: stranger,
        cold: cold,
        flag: flag,
        muted: muted,
      );
}

/// A picture, video, sound or file in an [InboxMessage] (Matt, 2026-11-15: "Is it possible to send and receive
/// attachments through telegram too?"). [path] is the file on this device once the network has brought it down
/// ([InboxNetwork.fileOf]); [thumbPath] a small picture of a video, where it has one.
@immutable
class InboxMedia {
  const InboxMedia({required this.kind, required this.fileId, this.path, this.name, this.size = 0, this.width = 0, this.height = 0, this.duration = 0, this.thumbId, this.thumbPath});

  /// "photo", "sticker", "video", "audio" or "file". A sticker is a picture drawn on its own, with no bubble round it
  /// (Matt, 2026-11-20: "stickers in telegram chat and others render inside chat bubbles instead of transparent
  /// backgrounds when sent and when recieved").
  final String kind;

  /// The kind a file of [mime] is shown as; [sticker] where the network said it is one.
  static String kindOf(String mime, {bool sticker = false}) => mime.startsWith('image/')
      ? (sticker ? 'sticker' : 'photo')
      : mime.startsWith('video/')
          ? 'video'
          : mime.startsWith('audio/')
              ? 'audio'
              : 'file';
  final int fileId;
  final String? path;
  final String? name;
  final int size, width, height;

  /// Seconds, for a video or a sound.
  final int duration;
  final int? thumbId;
  final String? thumbPath;

  /// With [path] as where the file [file] is on this device: the media itself or its small picture, whichever has
  /// that id; unchanged where neither does.
  InboxMedia withPath(int file, String path) => InboxMedia(
        kind: kind, fileId: fileId, path: file == fileId ? path : this.path, name: name, size: size, width: width, height: height,
        duration: duration, thumbId: thumbId, thumbPath: file == thumbId ? path : thumbPath);
}

/// One kind of reaction on a message: the emoji, how many gave it, and whether you are one of them.
@immutable
class InboxReaction {
  const InboxReaction({required this.emoji, this.count = 1, this.mine = false});
  final String emoji;
  final int count;
  final bool mine;
}

/// One "@…" in a message's words that names a person on the network (Matt, 2026-11-19: "when clicking on a @mention
/// anywhere including signal and telegram chats show this profile popup with actions available for the user in context
/// of where it's placed"). [start] and [length] are UTF-16 offsets into [InboxMessage.text], as Dart's string indices
/// are; [user] is the network's own id for the person ('' where only a username is known), [username] their username
/// without the '@' ('' where only an id is known).
@immutable
class InboxMention {
  const InboxMention({required this.start, required this.length, this.user = '', this.username = ''});
  final int start;
  final int length;
  final String user;
  final String username;

  @override
  bool operator ==(Object other) => other is InboxMention && other.start == start && other.length == length && other.user == user && other.username == username;

  @override
  int get hashCode => Object.hash(start, length, user, username);

  @override
  String toString() => 'InboxMention($start+$length, user: $user, username: $username)';
}

/// What a network's API says of a person, for the profile card a tapped @mention opens (Matt, 2026-11-19: "when using
/// telegram and other outside apps we should proxy through any profile information their APIs make available").
@immutable
class InboxProfile {
  const InboxProfile({
    required this.network,
    required this.id,
    this.name = '',
    this.username = '',
    this.bio = '',
    this.status = '',
    this.avatar,
    this.number = '',
    this.bot = false,
    this.seen = '',
  });

  /// [InboxNetwork.id] of the network they are on, and the network's own id for them.
  final String network;
  final String id;
  final String name;

  /// Without the '@'.
  final String username;
  final String bio;

  /// A line of their own beside the name: Signal's about-emoji and about, or a Telegram emoji status; '' where none.
  final String status;

  /// Their picture on this device, as [InboxContact.avatar].
  final String? avatar;
  final String number;
  final bool bot;

  /// Their presence in words where known ("online", "last seen recently"), else ''.
  final String seen;
}

/// Whether the person is online in Uplink: the app in use and their status Online or Busy (lib/net/net.dart sets it
/// with setAway and setMode). Networks that can show them online too follow it (Slack: HelperService.sharesPresence;
/// Matt, 2026-12-09: "make sure that when I'm online in Uplink it shows me as online in slack").
final ValueNotifier<bool> onlineInUplink = ValueNotifier<bool>(true);

/// One message in an [InboxChat], as every network's messages are shown: its words, who and when, and what the
/// network says besides (files, reactions, the message it answers, edits).
@immutable
class InboxMessage {
  const InboxMessage({
    required this.id,
    required this.text,
    required this.date,
    required this.mine,
    this.sender = '',
    this.state = 'sent',
    this.media = const [],
    this.reactions = const [],
    this.replyTo,
    this.replyText,
    this.replySender,
    this.event = false,
    this.edited = false,
    this.versions = const [],
    this.mentions = const [],
    this.senderId = '',
    this.thread,
    this.cards = const [],
    this.cardsOnly = false,
    this.via,
  });
  final String id;

  /// In a chat of one person's chats put together (lib/inbox/merged_chats.dart), where it came or went: the network's
  /// id ('telegram'), 'uplink' for an Uplink friend's, 'sms' for a text. Null in a network's own chat.
  final String? via;

  /// What an app lays out beside its words (Slack's attachments and blocks: an alert's colour, title, fields and
  /// links), drawn under them as cards (lib/ui/inbox_cards.dart; Matt, 2026-12-09: "get bot messages to show the
  /// detail cards under messages like updates I get from staging alerts"). [cardsOnly] where [text] is only the
  /// cards' own summary, for a list's preview: the cards are shown and not the words again.
  final List<InboxCard> cards;
  final bool cardsOnly;

  /// The words drawn in its bubble: none where the cards say them.
  String get shownText => cardsOnly && cards.isNotEmpty ? '' : text;

  /// The message whose thread this is in, by its [id], where the network keeps a thread's replies apart from the chat
  /// (Slack, Google Chat; Matt, 2026-12-02: "support threads from other app integrations like slack"); null for one in
  /// the chat itself, the message a thread hangs from among them. Shown in that thread, with a line under the message
  /// it hangs from saying how many (lib/inbox/threads.dart).
  final String? thread;

  /// The people its words @mention, in order ([InboxMention]).
  final List<InboxMention> mentions;

  /// Who wrote it, as the network's own id for them (Telegram's user id, Signal's ACI), where known; '' else.
  final String senderId;

  /// Changed by whoever wrote it since it was sent (Matt, 2026-11-17: "Add support for edited messages on telegram and
  /// signal and the ability to see the original message"), and what it said before, the first first: [original] is
  /// what was sent. Empty where it was edited before this device saw it: the network keeps no earlier words.
  final bool edited;
  final List<String> versions;
  String? get original => versions.isEmpty ? null : versions.first;

  /// Something that happened in the chat rather than something someone said ("Esther joined the group", a pin, a new
  /// name): drawn as a small line across the middle, not a bubble, as the network's own app does.
  final bool event;

  /// Its reactions, a kind each (Matt, 2026-11-17: "Id like to be able to reply to messages as well as react to
  /// telegram and signal messages").
  final List<InboxReaction> reactions;

  /// The message it answers, by [id], and what that one said and who said it, where the network tells.
  final String? replyTo;
  final String? replyText;
  final String? replySender;
  final String text;
  final DateTime date;
  final bool mine;

  /// Its pictures, videos, sounds and files, where it has any.
  final List<InboxMedia> media;

  /// Who wrote it, where that is someone else in a group.
  final String sender;

  /// "sending", "sent" or "failed", for this account's own.
  final String state;
}

/// One of an app's cards under a message ([InboxMessage.cards]), as Slack's attachments and Block Kit lay one out:
/// a colour down its edge, a line above it, who it is from, a title (a link where [link] is given), words, labelled
/// fields (two to a row where [InboxCardField.short]), a footer and its time, and buttons that open an address.
@immutable
class InboxCard {
  const InboxCard({this.color, this.pretext = '', this.author = '', this.title = '', this.link, this.text = '', this.fields = const [], this.footer = '', this.date, this.buttons = const []});

  /// As a helper gives one: `{"color": "#rrggbb", "pretext", "author", "title", "link", "text", "fields": [{"title",
  /// "value", "short"}], "footer", "ts" (ms), "buttons": [{"text", "url"}]}`.
  factory InboxCard.of(Map m) {
    final hex = '${m['color'] ?? ''}'.replaceFirst('#', '');
    final rgb = hex.length == 6 ? int.tryParse(hex, radix: 16) : null;
    final ts = (m['ts'] as num?)?.toInt();
    String s(String k) => '${m[k] ?? ''}'.trim();
    return InboxCard(
      color: rgb == null ? null : 0xFF000000 | rgb,
      pretext: s('pretext'),
      author: s('author'),
      title: s('title'),
      link: s('link').isEmpty ? null : s('link'),
      text: s('text'),
      fields: [
        for (final f in (m['fields'] as List? ?? const []))
          if (f is Map) InboxCardField('${f['title'] ?? ''}'.trim(), '${f['value'] ?? ''}'.trim(), short: f['short'] == true),
      ],
      footer: s('footer'),
      date: ts == null || ts <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(ts),
      buttons: [
        for (final b in (m['buttons'] as List? ?? const []))
          if (b is Map && '${b['url'] ?? ''}'.isNotEmpty) (text: '${b['text'] ?? b['url']}', url: '${b['url']}'),
      ],
    );
  }

  /// 0xAARRGGBB, where the app gave one.
  final int? color;
  final String pretext, author, title, text, footer;
  final String? link;
  final List<InboxCardField> fields;
  final DateTime? date;
  final List<({String text, String url})> buttons;

  /// Every card in [list], a helper's `cards`.
  static List<InboxCard> listOf(Object? list) => [for (final c in (list as List? ?? const [])) if (c is Map) InboxCard.of(c)];
}

/// One labelled value on an [InboxCard].
@immutable
class InboxCardField {
  const InboxCardField(this.title, this.value, {this.short = false});
  final String title, value;
  final bool short;
}

/// Someone in a network's own contacts (Matt, 2026-11-16: "Show telegram and signal contacts when linked with icons to
/// show which each is and filters, where contacts can be messages on multiple platforms as which you like to use when
/// stating a conversation"). lib/inbox/people.dart puts them together with the phone's contacts, by number or name.
@immutable
class InboxContact {
  const InboxContact({required this.network, required this.id, required this.name, this.number, this.avatar, this.handle});

  /// [InboxNetwork.id] of the network they are on.
  final String network;

  /// The network's own name for them: Telegram's user id, Signal's ACI.
  final String id;
  final String name;

  /// Their phone number as the network has it (+1…), where it shares one.
  final String? number;

  /// Their picture on this device, once brought down.
  final String? avatar;

  /// A username, where they have one (Telegram's @name).
  final String? handle;
}

// --- a group's details, and changing them (Matt, 2026-11-16: "Add them to a drawer when pressing and holding on the
// group name add support for all supported featues") ----------------------------------------------------------------

/// What a network lets a group's details be changed in, at all. Whether this person may, in this group, is
/// [GroupDetails]'s to say.
enum GroupFeature { title, description, photo, timer, addPeople, removePeople, admins, announcementsOnly, editInfoRule, addPeopleRule, inviteLink, leave }

/// Someone in a group, or invited to it, or asking to join.
@immutable
class GroupPerson {
  const GroupPerson({required this.id, required this.name, this.number, this.admin = false, this.me = false, this.owner = false});

  /// The network's own name for them (Signal's ACI, Telegram's user id).
  final String id;
  final String name;
  final String? number;
  final bool admin;

  /// Who made the group, where the network says (Telegram's creator): no one can take their admin away.
  final bool owner;
  final bool me;
}

/// A group as its drawer shows it: what it is, who is in it, its rules, and what this person may change.
@immutable
class GroupDetails {
  const GroupDetails({
    required this.title,
    this.description = '',
    this.photo,
    this.timer = 0,
    this.people = const [],
    this.pending = const [],
    this.requesting = const [],
    this.admin = false,
    this.editInfoAdminsOnly = false,
    this.addPeopleAdminsOnly = false,
    this.announcementsOnly = false,
    this.inviteLink,
    required this.supports,
    this.canEditInfo = false,
    this.canAddPeople = false,
    this.canRemovePeople = false,
    this.canSetAdmins = false,
    this.canChangeRules = false,
    this.memberCount,
  });

  final String title;
  final String description;

  /// The group's picture on this device, where there is one.
  final String? photo;

  /// Messages disappear after this many seconds; 0, never.
  final int timer;
  final List<GroupPerson> people;

  /// Invited, not yet joined; and asking to join.
  final List<GroupPerson> pending, requesting;

  /// This person is an admin.
  final bool admin;

  /// Only admins may change its name, picture, description and timer; only admins may add people; only admins may
  /// write.
  final bool editInfoAdminsOnly, addPeopleAdminsOnly, announcementsOnly;
  final String? inviteLink;
  final Set<GroupFeature> supports;

  /// What this person may do here, by the group's rules and their role.
  final bool canEditInfo, canAddPeople, canRemovePeople, canSetAdmins, canChangeRules;

  /// How many are in the group in all, where the network lists only some of them in [people] (a Telegram supergroup's
  /// 200 most recent); null where [people] is everyone.
  final int? memberCount;

  /// Whether the network has [f] for groups at all; whether this person may use it is the `can…` fields'.
  bool can(GroupFeature f) => supports.contains(f);
}

/// A change to a group: each field left null is left as it is.
@immutable
class GroupChange {
  const GroupChange({
    this.title,
    this.description,
    this.photo,
    this.timer,
    this.add = const [],
    this.remove = const [],
    this.admin = const [],
    this.unadmin = const [],
    this.announcementsOnly,
    this.editInfoAdminsOnly,
    this.addPeopleAdminsOnly,
    this.leave = false,
  });
  final String? title;
  final String? description;

  /// A picture's path for the group's new one; '' takes it away.
  final String? photo;

  /// Seconds; 0 turns disappearing messages off.
  final int? timer;
  final List<String> add, remove, admin, unadmin;
  final bool? announcementsOnly, editInfoAdminsOnly, addPeopleAdminsOnly;
  final bool leave;

  /// Whether it changes nothing.
  bool get isEmpty =>
      title == null && description == null && photo == null && timer == null && add.isEmpty && remove.isEmpty && admin.isEmpty && unadmin.isEmpty && announcementsOnly == null && editInfoAdminsOnly == null && addPeopleAdminsOnly == null && !leave;
}

/// The timers disappearing messages offer, as Signal's and Telegram's apps do: seconds and their words.
const disappearingTimers = <(int, String)>[(0, 'Off'), (30, '30 seconds'), (300, '5 minutes'), (3600, '1 hour'), (28800, '8 hours'), (86400, '1 day'), (604800, '1 week'), (2419200, '4 weeks')];

/// Whether someone is on a network now, or when they last were (Matt, 2026-11-17: "activity presence sensing for friends
/// and conacts on telegram and signal to be able to tell if a friend is online on a given plaform anywhere the users
/// avatar is shown"). Telegram says so; Signal keeps no such thing.
@immutable
class InboxPresence {
  const InboxPresence({required this.network, this.online = false, this.lastSeen, this.rough, this.away = false, this.busy = false});

  /// What the network calls itself: "Telegram".
  final String network;
  final bool online;

  /// Here but away (the app put away, or they chose Away), and here but Busy (GMFB-34): Uplink's own.
  final bool away;
  final bool busy;

  /// When they were last on, where the network says.
  final DateTime? lastSeen;

  /// Where they keep the time to themselves: "recently", "within a week", "within a month".
  final String? rough;

  /// "online", "last seen 5 min ago", "last seen recently"; null where nothing is known.
  String? words({DateTime? now}) {
    if (busy) return 'busy';
    if (online) return 'online';
    if (away) return 'away';
    final seen = lastSeen;
    if (seen != null) {
      final ago = (now ?? DateTime.now()).difference(seen);
      if (ago.inMinutes < 1) return 'last seen just now';
      if (ago.inMinutes < 60) return 'last seen ${ago.inMinutes} min ago';
      if (ago.inHours < 24) return 'last seen ${ago.inHours} h ago';
      if (ago.inDays < 7) return 'last seen ${ago.inDays} d ago';
      return 'last seen a long time ago';
    }
    return rough == null ? null : 'last seen $rough';
  }
}

/// Told when someone's presence changes, apart from a network's other changes: an avatar listens to this alone.
class PresenceChanges extends ChangeNotifier {
  void changed() => notifyListeners();
}

/// One network's client: signing in, its chats, a chat's messages, and sending. Each network extends this and
/// overrides what it can do itself; what it leaves alone falls back to lists Uplink keeps on this device (archived,
/// deleted, blocked, pinned) or to "not supported". Tells its listeners whenever what it shows changes.
/// One choice over a chat's box ([InboxNetwork.picksIn]): what it is ([title]), what is chosen ([label] of [value]),
/// what can be ([options], each a value and its words), and [pick] to choose.
@immutable
class InboxPick {
  const InboxPick({required this.id, required this.title, required this.value, required this.options, required this.pick});
  final String id;
  final String title;
  final String value;
  final List<(String, String)> options;
  final void Function(String value) pick;

  String get label => options.where((o) => o.$1 == value).firstOrNull?.$2 ?? value;
}

/// One way to narrow a chat ([InboxNetwork.filtersIn]): its id, its words, and how many it holds (shown where > 0).
@immutable
class InboxFilter {
  const InboxFilter(this.id, this.label, {this.count = 0});
  final String id;
  final String label;
  final int count;
}

abstract class InboxNetwork extends ChangeNotifier {
  /// Its short name in keys and addresses ("telegram"), and its name as shown ("Telegram").
  String get id;
  String get name;

  InboxState get state;

  /// What a sign-in under way waits for; none for a network that signs in all at once.
  InboxStep get step => InboxStep.none;

  /// Why the last thing asked of it failed, to show; null once something works.
  String? get error;

  /// Who is signed in (a handle or a name), once signed in.
  String? get account;

  /// The chats, the newest first.
  List<InboxChat> get chats;

  /// The messages of [chatId] that are held, the oldest first. [load] fetches them.
  List<InboxMessage> messagesOf(String chatId);

  /// Brings [chatId]'s recent messages (and, with [older], the ones before those held).
  Future<void> load(String chatId, {bool older = false});

  /// Sends [text] to [chatId]. It shows at once as "sending".
  Future<void> send(String chatId, String text);

  /// Marks [chatId] read, there as here.
  Future<void> markRead(String chatId);

  // --- archiving and deleting (Matt, 2026-11-15: "if possible proxy the archive and delete messages too, if we can't
  // actually delete telegram messages add them to a ignore or archive list") -------------------------------------------
  // A network that can do these itself does them there (Telegram's archive, its Delete); one that can't keeps them
  // in a list of Uplink's own on this device, so they are gone from here all the same.

  /// The chats the list shows: [chats] without those in Uplink's own lists (archived, deleted or blocked here).
  ///
  /// Worked out once for each change ([stamp]) and each state of those lists, not at every asking: the list of
  /// conversations asks several times a build, and a network's [chats] may itself be made anew each time
  /// (docs/performance-audit.md, finding 2).
  List<InboxChat> get shownChats {
    final held = heldIds;
    final key = '$stamp|${_raw('archived')}|${_raw('deleted')}|${_raw('blocked')}|${identityHashCode(held)}';
    if (key == _shownKey && _shown != null) return _shown!;
    final gone = {...localList('archived'), ...localList('deleted'), ...localList('blocked'), ...held};
    _shownKey = key;
    return _shown = gone.isEmpty ? chats : [for (final c in chats) if (!gone.contains(c.id)) c];
  }

  /// What holds chats back from the list, its counts and its notifications, from outside the network: the Human check
  /// plugin (lib/inbox/human_check.dart; GMFB-23, Matt, Mac 0.12.6: "have new messages from that platform stay hidden
  /// from notificatoins and my messages until they solve a small challenge"). Asked with a network, it answers the ids
  /// held there, the same set until that changes. Null where nothing holds any.
  static Set<String> Function(InboxNetwork n)? holding;

  /// The ids of this network's chats held back now ([holding]).
  Set<String> get heldIds => holding?.call(this) ?? const {};

  /// Whether the network says by [InboxChat.stranger] who is not a contact, so a chat it does not mark is a contact's
  /// (Telegram's own word). Elsewhere [InboxChat.stranger] says nothing either way.
  bool get marksStrangers => false;

  // The lists last made for [shownChats] and [archivedChats], and what each was made from: made again only when
  // that changes.
  String? _shownKey, _archivedKey;
  List<InboxChat>? _shown, _archivedList;

  /// The chats archived: the network's own archive, or Uplink's list for it.
  List<InboxChat> get archivedChats {
    final key = '$stamp|${_raw('archived')}';
    if (key == _archivedKey && _archivedList != null) return _archivedList!;
    final kept = localList('archived');
    _archivedKey = key;
    return _archivedList = kept.isEmpty ? const [] : [for (final c in chats) if (kept.contains(c.id)) c];
  }

  /// Whether two lists of chats would draw the same rows: a network that asks its service every so often tells its
  /// listeners only when the answer differs from the last, where every asking drew the whole list of conversations
  /// again for nothing (docs/performance-audit.md, finding 8).
  static bool sameChats(List<InboxChat> a, List<InboxChat> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x.id != y.id || x.title != y.title || x.snippet != y.snippet || x.unread != y.unread || x.date != y.date || x.avatar != y.avatar || x.lastFromMe != y.lastFromMe || x.group != y.group || x.pinned != y.pinned || x.muted != y.muted) return false;
    }
    return true;
  }

  /// Goes up each time this network tells its listeners anything: what was worked out from it is worked out again.
  int stamp = 0;

  @override
  void notifyListeners() {
    stamp++;
    super.notifyListeners();
  }

  /// Moves [chatId] into the archive, or out of it.
  Future<void> archive(String chatId, bool archived) async {
    setLocal('archived', chatId, archived);
    notifyListeners();
  }

  /// Deletes [chatId] for this account: there where the network allows it, else left out of Uplink from now on.
  Future<void> deleteChat(String chatId) async {
    setLocal('deleted', chatId, true);
    notifyListeners();
  }

  // --- blocking (Matt, 2026-11-17: "I'd like to be able to block signal and telegram users"; "add the signal helper
  // and do your recommendation. Make sure the UIs are unified across SMS Telegram and Signal") -------------------------
  // Blocked on the network itself where it can ([canBlock]: Telegram's own block, Signal's through the helper), and
  // always in Uplink's own list too, so they are gone from here at once and stay gone while the network is away.

  /// Whether this network blocks people itself (else Uplink's list is the whole of it).
  bool get canBlock => false;

  /// Whether the one-to-one chat [chatId] is with someone blocked.
  bool isBlocked(String chatId) => localList('blocked').contains(chatId);

  /// Everyone blocked, as Uplink knows them: [chatId] of the chat with them, and their name as it was.
  List<({String id, String name})> get blockedPeople {
    final names = _blockedNames;
    return [for (final id in localList('blocked')) (id: id, name: names[id] ?? id)]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// The name each blocked person had when blocked, by chat id: kept apart, since a blocked chat is no longer listed.
  Map<String, String> get _blockedNames {
    try {
      return (jsonDecode(listStore?.choice('inbox_${id}_blocked_names', '{}') ?? '{}') as Map).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      return {};
    }
  }

  /// Blocks the person [chatId] is with, or unblocks them ([on] false): on the network where it can, then in Uplink's
  /// list. Throws with the network's reason where it refuses; Uplink's list is left as it was then.
  Future<void> block(String chatId, {required String name, bool on = true}) async {
    keepBlocked(chatId, name: name, on: on);
    notifyListeners();
  }

  /// Uplink's list alone: [chatId] in it or out, with the name to show.
  void keepBlocked(String chatId, {String? name, bool on = true}) {
    final names = _blockedNames;
    if (on && name != null && name.isNotEmpty) names[chatId] = name;
    if (!on) names.remove(chatId);
    listStore?.set('inbox_${id}_blocked_names', jsonEncode(names));
    setLocal('blocked', chatId, on);
  }

  /// Brings the network's own blocked list into Uplink's (someone blocked in the network's app shows here too). Nothing
  /// where the network keeps none.
  Future<void> refreshBlocked() async {}

  /// This account's own contacts on the network, once signed in; none where it keeps none.
  List<InboxContact> get contacts => const [];

  /// The chat with [contact], made where there is none yet; its id, or null where it can't be.
  Future<String?> chatWith(InboxContact contact) async => null;

  /// The people here that [query] finds, to start a chat with (GMFB-61, Matt, Android 0.12.25: "I'd like to be able to
  /// lookup contacts from connected platforms to start new chats for example slack or telegram"): those of
  /// [contacts] whose name, handle or number has it. A network whose service can be asked for more asks it too.
  Future<List<InboxContact>> findPeople(String query) async => [for (final c in contacts) if (contactAnswers(c, query)) c];

  /// Whether files can be sent here: pictures, videos, voice messages and other files.
  bool get canSendFiles => false;

  /// Sends the files at [paths] to [chatId], [caption] with the last; [voice] for a recorded voice message.
  /// [sticker]: the one file is one of Uplink's stickers, sent as the network sends stickers where it can, and shown as
  /// one here either way.
  Future<void> sendFiles(String chatId, List<String> paths, {String caption = '', bool voice = false, bool sticker = false}) async =>
      throw UnsupportedError('$name can\'t send files here yet');

  /// Whether files can be sent into a thread too ([sendFilesInThread]); a thread's box takes words alone where not.
  bool get canSendFilesInThreads => false;

  /// Sends the files at [paths] into the thread under [rootId] in [chatId], [caption] with them.
  Future<void> sendFilesInThread(String chatId, String rootId, List<String> paths, {String caption = ''}) async =>
      throw UnsupportedError('$name can\'t send files into a thread yet');

  /// Whether voice messages, and Uplink's stickers, can be sent where files can ([canSendFiles]).
  bool get canSendVoice => canSendFiles;
  bool get canSendStickers => canSendFiles;

  /// The file [fileId] on this device, brought down first where it is not yet; null where it can't be.
  Future<String?> fileOf(int fileId) async => null;

  /// Asks for [fileId] to be brought down without waiting: a picture as its bubble is first drawn.
  void wantFile(int fileId) {}

  /// Pins [chatId] at the top, or unpins it: the network's own pin where it has one, else Uplink's list.
  Future<void> pin(String chatId, bool pinned) async {
    setLocal('pinned', chatId, pinned);
    notifyListeners();
  }

  /// Whether [chat] is pinned, by the network or in Uplink's list.
  bool isPinned(InboxChat chat) => chat.pinned || localList('pinned').contains(chat.id);

  /// Whether [message] can be deleted for everyone in the chat, not only for this account.
  bool canDeleteForEveryone(String chatId, InboxMessage message) => false;

  /// Deletes [messageId] in [chatId]: for this account, or for everyone where [forEveryone] and allowed.
  Future<void> deleteMessage(String chatId, String messageId, {bool forEveryone = false}) async {
    setLocal('deleted_msg_$chatId', messageId, true);
    notifyListeners();
  }

  /// [chatId]'s messages without those Uplink's own list leaves out.
  List<InboxMessage> shownMessages(String chatId) {
    final gone = localList('deleted_msg_$chatId');
    final all = messagesOf(chatId);
    return gone.isEmpty ? all : [for (final m in all) if (!gone.contains(m.id)) m];
  }

  /// Where Uplink's own lists are kept: the app's preferences on this device, given as the network starts.
  AppState? listStore;

  /// One of Uplink's own lists for this network ("archived", "deleted", "deleted_msg_<chat>").
  ///
  /// Read from its kept form once for each form it has had: rows ask for these lists while they are built, a chat a
  /// time, and splitting the same string for every row was most of a build of the list.
  Set<String> localList(String what) {
    final raw = _raw(what);
    final had = _lists[what];
    if (had != null && had.$1 == raw) return had.$2;
    final set = Set<String>.unmodifiable(raw.split('\u001f').where((x) => x.isNotEmpty));
    _lists[what] = (raw, set);
    return set;
  }

  /// The list [what] as it is kept: one string in the app's choices.
  String _raw(String what) => listStore?.choice('inbox_${id}_$what', '') ?? '';

  /// Each list as last split, with the string it was split from: the same set is handed back until the string changes.
  final Map<String, (String, Set<String>)> _lists = {};

  /// Puts [item] in the list [what], or takes it out, and saves. The items are kept as one string, joined by the unit
  /// separator (U+001F), which no id holds.
  void setLocal(String what, String item, bool on) {
    final s = {...localList(what)};
    on ? s.add(item) : s.remove(item);
    listStore?.set('inbox_${id}_$what', s.join('\u001f'));
    KeptLists.instance.changed();
  }

  /// The chat opened in the app: kept fresh more often while it is shown. Null when none is.
  set watching(String? chatId);

  /// Starts what was signed in before, if anything.
  Future<void> start(AppState app);

  /// Signs out and forgets everything kept for it on this device.
  Future<void> signOut();

  /// Shown in Settings as "Coming soon", and never started: not offered yet.
  bool get soon => false;

  /// An official Uplink connection, shown first in Settings › Connections and always started. None is since
  /// 2026-12-11: Telegram and Signal were (Matt, 2026-11-20: "only keep telegram and signal as the official services
  /// ... Setup all these other services as plugins"), and are plugins like the rest now (Matt, 2026-12-11: "I'd like to
  /// move telegram and signal to bridge plugins as well instead of baking them in by default"), opt-in, off until
  /// switched on, and not started until then. What a switch of theirs never set comes to is settled by [Inbox.start].
  bool get official => false;

  /// The helper program or library this network runs on, where a computer fetches it rather than carrying it
  /// (lib/inbox/helper_store.dart): 'signal', 'tdjson'. Null where it needs none.
  String? get helperName => null;

  /// Its helper is not on this computer yet and would be fetched first: switching it on downloads it.
  bool get wanting => helperName != null && state == InboxState.unavailable && HelperStore.instance.wanting(helperName!);

  /// Its helper keeps ending on this device (lib/inbox/helper_watch.dart): [error] says so, signed in or not.
  bool get troubled => false;

  /// The part of its helper in hand while it is being fetched, 0 to 1; null where nothing is.
  double? get fetching => helperName == null ? null : HelperStore.instance.progress(helperName!);

  /// Whether this device keeps anything of it from before (a sign-in, its chats): asked before its helper is fetched
  /// for a switch nobody set, so nothing is downloaded for a network never used here ([Inbox.start]).
  Future<bool> keptHere(AppState app) async => false;

  /// Clears what an earlier sign-out left on this device, as the app starts, where nothing is started to do it: a network
  /// switched off, or one that needs no helper ([Inbox.start]).
  Future<void> clearLeft(AppState app) async {}

  /// Whether this plugin network is switched on (Settings › Connections › Plugins, kept per network). Official ones are
  /// always on. An unset switch reads as off; [Inbox.start] settles it once on upgrade, keeping a network already
  /// signed in. 
  bool get enabled => official || state == InboxState.ready || state == InboxState.signingIn || (listStore?.choice('inbox_on_$id', '') == 'on');

  /// Reactions can be put on its messages ([react]), and which: the first few are offered in a row.
  bool get canReact => false;
  List<String> get reactionChoices => const ['❤️', '👍', '👎', '😂', '😮', '😢', '🙏', '🔥', '🎉'];

  /// Puts [emoji] on the message [messageId] of [chatId], or takes it off ([remove]). Throws with the network's reason.
  Future<void> react(String chatId, String messageId, String emoji, {bool remove = false}) => Future.error(UnsupportedError('$name reactions can\'t be sent from here'));

  /// A message can be answered with a reply that quotes it ([reply]).
  bool get canReply => false;

  /// Sends [text] to [chatId] as a reply to the message [messageId].
  Future<void> reply(String chatId, String messageId, String text) => send(chatId, text);

  /// Whether the network keeps threads: replies to one message apart from the chat ([InboxMessage.thread]).
  bool get hasThreads => false;

  /// Whether a thread can be begun or answered in [chatId]: everywhere the network has threads, unless it says which.
  bool threadsIn(String chatId) => hasThreads;

  /// Whether a reply here is a reply in the message's thread and nothing else (Slack, a Google Chat space): such a chat
  /// offers "Reply in thread" in place of "Reply". False where the two are apart (Matrix: a reply quotes in the room,
  /// a thread is beside it), and both are offered.
  bool get replyIsThread => true;

  /// Sends [text] into the thread of [chatId] that hangs from the message [rootId], begun where it has none yet.
  Future<void> replyInThread(String chatId, String rootId, String text) => reply(chatId, rootId, text);

  /// Who is at work on an answer in [chatId], or in its thread that hangs from [thread], said over its box: [words],
  /// with dots as someone typing has where [live] (the Claude chat's, while Claude works on a task); null where nobody
  /// is.
  ({String words, bool live})? busyIn(String chatId, {String? thread}) => null;

  /// Whether what [busyIn] says of [thread] can be stopped ([stopIn]): a Claude task at work or waiting. Its thread's
  /// box then has Stop where Send stands while nothing is written (Matt, 2026-12-10: "the stop button should be on the
  /// chat in the thread").
  bool canStopIn(String chatId, {String? thread}) => false;
  void stopIn(String chatId, {String? thread}) {}

  /// Choices over a chat's box, or a thread's, each a small button with a menu (the Claude chat's model and effort:
  /// Matt, 2026-12-10, "I want to have ability to change the model and effort from the chatbar"). None by default.
  List<InboxPick> picksIn(String chatId, {String? thread}) => const [];

  /// Ways to narrow what a chat shows, over its messages, each with how many it holds (the Claude chat's tasks by
  /// where they stand: Matt, 2026-12-10, "I want to have better organization for sessions"); none by default. The one
  /// chosen is [filterIn], changed by [setFilterIn]; [messagesOf] answers for it.
  List<InboxFilter> filtersIn(String chatId) => const [];
  String filterIn(String chatId) => '';
  void setFilterIn(String chatId, String id) {}

  /// Whether emoji are offered in a chat's box (its button and the ":joy:" suggestions): not in the Claude chat, which
  /// reads words (Matt, 2026-12-10: "remove emoji and voice messages and stickers from the claude code chat").
  bool get canSendEmoji => true;

  /// Whether this account's own message [m] can be changed from here, and changes it (Slack's: lib/inbox/workspaces.dart).
  bool canEdit(String chatId, InboxMessage m) => false;
  Future<void> editMessage(String chatId, String messageId, String text) => Future.error(UnsupportedError('$name messages can\'t be changed from here'));

  /// Someone's presence on this network, by the network's id for them or for a chat with them alone; null where it
  /// keeps none, or knows none of them.
  InboxPresence? presenceOf(String id) => null;

  /// Someone's presence by their phone number (digits only), for a conversation of texts with them; null as above.
  InboxPresence? presenceOfNumber(String digits) => null;

  /// Told whenever someone's presence changes.
  final PresenceChanges presenceChanges = PresenceChanges();

  /// The group [chatId] in full, for its drawer; null where the network has no such thing or it is not a group.
  Future<GroupDetails?> groupDetails(String chatId) async => null;

  /// Whether a group chat's header has Members, the group's people from [groupDetails] in a drawer (Matt, 2026-12-09:
  /// "add the ability to view a members list on telegram group chats"; lib/ui/group_members.dart).
  bool get listsGroupMembers => false;

  /// Makes [change] to the group [chatId] on the network itself, where everyone in it sees it, and answers with the
  /// group as it then is (null once you have left). Throws with the network's reason where it refuses.
  Future<GroupDetails?> changeGroup(String chatId, GroupChange change) => Future.error(UnsupportedError('$name groups can\'t be changed from here'));

  /// The picture of the person the network calls [user], as [InboxContact.avatar] is, where it is held on this device; null
  /// for none. Asked by every line of a group's chat as it is drawn (lib/ui/flat_line.dart; Matt, 2026-11-25: "For channels
  /// on slack and other groups please use the same chat UI without the bubbles we use with text channels on circles"), so
  /// nothing is worked out here and no one is asked who they are: at most a small picture the network already named is
  /// brought down.
  String? faceOf(String user) => null;

  /// Whether [profileOf] says anything of its people and [chatWith] opens a chat with them, so a face or a name in a
  /// group is pressed for a profile card.
  bool get hasProfiles => false;

  /// What the network says of someone, by its own id for them ([user]) or their username ([username], without '@'),
  /// for the profile card a tapped @mention opens; null where it says nothing or knows no one by that.
  Future<InboxProfile?> profileOf({String user = '', String username = ''}) async => null;

  /// What the network says of the account signed in here: its name, username, picture and about line, for a profile
  /// to be filled in from (Matt, 2026-11-19: "sign up with ... telegram or signal ... loads your picture and username
  /// and status"). Null where it says nothing.
  Future<InboxProfile?> ownProfile() async => null;

  /// Unread chats.
  int get unreadChats {
    final held = heldIds;
    return chats.where((c) => c.unread > 0 && !held.contains(c.id)).length;
  }
}

/// Whether [c] answers [query]: by name, by handle (with its '@' or without), or by three or more digits of a number.
/// Nobody answers nothing.
bool contactAnswers(InboxContact c, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return false;
  if (c.name.toLowerCase().contains(q)) return true;
  final h = c.handle?.toLowerCase();
  final bare = q.startsWith('@') ? q.substring(1) : q;
  if (h != null && bare.isNotEmpty && h.contains(bare)) return true;
  final digits = q.replaceAll(RegExp(r'\D'), '');
  return digits.length >= 3 && (c.number ?? '').replaceAll(RegExp(r'\D'), '').contains(digits);
}

/// The networks, as the app holds them.
class Inbox {
  Inbox._(this.networks);

  static Inbox? _instance;
  // Bluesky is built and tested, and offered later (Matt, 2026-11-15: "I don't have bluesky setup yet, set that to
  // "coming soon"").
  // Mastodon is built and tested, and offered later too (Matt, 2026-11-15: "Wire up mastadon and bluesky and have them
  // set as coming soon until we get the API keys setup").
  // Signal through mautrix-signal (Matt, 2026-11-15: "Lets wire it up for signal through the mautrix"), offered from
  // 0.7.40 (2026-11-16: "Add it to a release it's okay as long as our app bundle stays under 200mb").
  // Matrix through mautrix-go, encryption included (Matt, 2026-11-17: "Let's add support for matrix").
  // WhatsApp through whatsmeow, linked as WhatsApp Web is (Matt, 2026-11-17: "enable whatsapp but warn the user that
  // it's unsupported by whatsapp"): its sign-in and Settings say WhatsApp may ban accounts on unofficial apps.
  // Microsoft Teams over Microsoft Graph (Matt, 2026-11-17: "Let's add support for matrix, microsoft teams and google
  // chat"): "Not in this build" until it is built with a Microsoft app id (GHOST_TEAMS_CLIENT_ID). Google Chat the same, until
  // built with a Google app id (GHOST_GCHAT_CLIENT_ID and _SECRET).
  // Messenger, Instagram and LinkedIn through account helpers (Matt, 2026-11-20: "Let's do the feasible ones but skip
  // X and google voice"; lib/inbox/account_helper.dart, sidecar/ACCOUNT_HELPERS.md): each signed in with a browser's
  // session after a warning, "Not in this build" where its helper is not carried.
  // LinkedIn was a third and is gone (Matt, 2026-11-21: "linked in keeps automatically signing our sessions out remove
  // the plugin"): LinkedIn ended the browser's session whenever the helper used it. Its sign-in is deleted from the
  // device as the networks start ([start]); its source stays in sidecar/linkedin, carried by no build.
  // None in a browser (lib/web): each needs a helper program, a library in C or sockets of its own, which a page
  // hasn't, and four of them could not even be made there (dart:io's HttpClient throws as it is constructed).
  // None in the App Store build either (lib/store_build.dart; docs/app-store.md): most sign in as the network's own
  // website or app does, which those networks forbid, and the rest need a helper program or a library the iPhone
  // build doesn't carry. Uplink's own chats, groups, circles and calls are the App Store app.
  static Inbox get instance => _instance ??= Inbox._(kIsWeb || StoreBuild.on ? const [] : [
        Telegram(),
        Bluesky(soon: true),
        Mastodon(soon: true),
        Signal(),
        WhatsApp(),
        Matrix(),
        Teams(),
        GoogleChat(),
        AccountHelper(messengerService),
        AccountHelper(instagramService),
        AccountHelper(discordService),
        AccountHelper(xService),
        AccountHelper(slackService),
      ]);

  /// Stand-ins for a test of a screen; null puts the app's own back.
  @visibleForTesting
  static set instance(Inbox? i) => _instance = i;

  @visibleForTesting
  static Inbox of(List<InboxNetwork> networks) => Inbox._(networks);

  final List<InboxNetwork> networks;

  /// The network whose [InboxNetwork.id] is [id]; null for none.
  InboxNetwork? named(String id) {
    for (final n in networks) {
      if (n.id == id) return n;
    }
    // One person's chats put together (lib/inbox/merged_chats.dart): never listed among the networks, found by its id.
    if (id == MergedChats.networkId) return MergedChats.instance;
    // The Claude chat (lib/claude/claude_network.dart), the same.
    if (id == ClaudeNetwork.networkId) return ClaudeNetwork.instance;
    return null;
  }

  /// Told whenever anyone's presence changes on any network.
  Listenable get presenceChanges => Listenable.merge([for (final n in networks) n.presenceChanges, ClaudeNetwork.presence]);

  /// The presence of whoever [address] names: `<network>:<id>` (a chat or person on that network), or a phone number,
  /// looked for on every network signed in. Online anywhere wins; else the latest seen.
  InboxPresence? presenceOfAddress(String address) {
    final colon = address.indexOf(':');
    if (colon > 0) {
      final n = named(address.substring(0, colon));
      if (n != null) return n.state == InboxState.ready ? n.presenceOf(address.substring(colon + 1)) : null;
    }
    final digits = address.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 7) return null;
    InboxPresence? best;
    for (final n in ready) {
      final p = n.presenceOfNumber(digits);
      if (p == null) continue;
      if (p.online) return p;
      if (best == null || (p.lastSeen != null && (best.lastSeen == null || p.lastSeen!.isAfter(best.lastSeen!)))) best = p;
    }
    return best;
  }

  /// The networks signed in, whose chats the list shows.
  List<InboxNetwork> get ready => [for (final n in networks) if (!n.soon && n.state == InboxState.ready) n];

  /// Told whenever any network changes.
  Listenable get changes => Listenable.merge([...networks, HelperStore.instance]);

  /// Starts every network that is to start. Each has its choices from the first moment and starts on its own: a
  /// network slow to start (no connection, a helper that doesn't answer) once held up every one after it, and until
  /// its turn came a later one had no choices to read its switch from — so it showed as switched off, in Settings and
  /// in the Marketplace, and couldn't be switched on.
  Future<void> start(AppState app) async {
    for (final n in networks) {
      if (!n.soon) n.listStore = app;
    }
    // LinkedIn is no longer a network here: what it kept on this device (the sign-in, its chats) goes.
    if (identical(this, _instance) && app.choice('inbox_on_linkedin', '').isNotEmpty) {
      app.set('inbox_on_linkedin', '');
      unawaited(AccountHelper.forget(linkedInService));
    }
    await Future.wait([for (final n in networks) if (!n.soon) _startOne(n, app)]);
  }

  /// Starts one network where its switch allows, and settles a switch never set.
  Future<void> _startOne(InboxNetwork n, AppState app) async {
    await n.clearLeft(app);
    final key = 'inbox_on_${n.id}';
    // Plugins (every network) are off until switched on. 'off' never starts; 'on' starts; an
    // unset switch is an install from before plugins existed, started once to find a session it was already signed
    // in to — kept on where there was one, settled off where there wasn't.
    final unset = !n.official && app.choice(key, '') != 'on';
    if (unset && app.choice(key, '') == 'off') return;
    // A switch nobody set, on a computer that would have to fetch the network's helper first: nothing is downloaded for
    // a network never used here, and its switch is settled off. Where it kept something from before (Telegram and
    // Signal were built in until 2026-12-11, and always started), it starts, fetching what it runs on.
    if (unset && n.helperName != null && HelperStore.instance.wanting(n.helperName!) && !await n.keptHere(app)) {
      app.set(key, 'off');
      return;
    }
    try {
      await n.start(app);
    } catch (e) {
      debugPrint('inbox: ${n.id} did not start: $e');
    }
    // Only where it is still unset: switched on by hand while this was starting, it stays on.
    if (unset && app.choice(key, '').isEmpty) app.set(key, (n.state == InboxState.ready || n.state == InboxState.signingIn) ? 'on' : 'off');
  }

  /// Where it is kept that the person switched network [id] off ([disable]), apart from the switch itself: the switch
  /// is also settled off by the app, at a device's first start, for every network it finds no session of ([_startOne]),
  /// and a sign-in synced from another device must not take that for the person's choice (lib/inbox/curl_sync.dart).
  static String offByHandKey(String id) => 'inbox_off_$id';

  /// Switches a plugin network on and starts it, so it can be signed in to.
  Future<void> enable(InboxNetwork n) async {
    n.listStore?.set('inbox_on_${n.id}', 'on');
    n.listStore?.set(offByHandKey(n.id), '');
    try {
      await n.start(n.listStore!);
    } catch (e) {
      debugPrint('inbox: ${n.id} did not start: $e');
    }
    notifyChange();
  }

  /// Switches a plugin network off: signed out where it was signed in, and not started again until switched on.
  Future<void> disable(InboxNetwork n) async {
    final store = n.listStore;
    if (n.state == InboxState.ready || n.state == InboxState.signingIn) {
      await n.signOut();
    } else if (n is HelperWatch && store != null && await n.keptHere(store)) {
      // One whose helper wouldn't start shows as signed out, and what it was signed in with is still here. Only this
      // device's: the account's other devices keep theirs.
      await (n is AccountHelper ? n.signOut(shared: false) : n.signOut());
    }
    n.listStore?.set('inbox_on_${n.id}', 'off');
    n.listStore?.set(offByHandKey(n.id), 'hand');
    // What a computer fetched for it goes too: switched on again, it is fetched again.
    if (n.helperName != null) unawaited(HelperStore.instance.forget(n.helperName!));
    notifyChange();
  }

  /// A network was switched on or off: [switches] ticks, and the Marketplace is told.
  void notifyChange() {
    _change.value++;
    // The Marketplace draws these switches too (lib/plugins/networks.dart): a word in the plugins' choices redraws it.
    networks.map((n) => n.listStore).nonNulls.firstOrNull?.set('plugins_switched', '${DateTime.now().microsecondsSinceEpoch}');
  }
  final ValueNotifier<int> _change = ValueNotifier(0);
  ValueListenable<int> get switches => _change;

  /// Official networks, then plugins the person switched on.
  List<InboxNetwork> get official => [for (final n in networks) if (n.official) n];
  List<InboxNetwork> get plugins => [for (final n in networks) if (!n.official) n];
}
