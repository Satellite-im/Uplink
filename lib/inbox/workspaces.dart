/// A network's workspaces (Matt, 2026-12-08: "make it so slack workspaces show on the navigation rail and replicate a
/// slack workspace as a circle layout so we can browse users and channels in a slack community from within the app
/// make sure all features of slack are covered and update plugins to be able to support any of the new feature we
/// need").
///
/// A workspace is a community of its own on a network: Slack's workspaces (sidecar/slack/PROTOCOL.md, Workspaces) and
/// Discord's servers (sidecar/discord/PROTOCOL.md, Servers; Matt, 2026-12-09: "have discord servers render the same way
/// slack communities do where it's a clone of the actual server in Uplink so messages can go through the discord
/// server when not DMs leaving out voice chats for now"). Each is a face on the navigation rail (lib/ui/nav_rail.dart)
/// and opens as a circle does (lib/ui/workspace/workspace_screen.dart): its channels, its direct messages, its people.
/// Its chats are the network's own chats ([InboxNetwork.chats]); what is here is what a chat list cannot say: which
/// workspace a chat is of, the channels not joined, who is in one, its topic, pins, search, profiles, presence and who
/// is typing.
///
/// A network offers this by implementing [InboxWorkspaces]; [workspacesOf] finds it. Plugins see a workspace through
/// `Slots.workspaceMenu` and `Slots.workspaceHeader` (lib/plugins/plugin.dart).
library;

import 'package:flutter/foundation.dart';

import 'inbox.dart';

/// One workspace: the network it is on, its id there, and what it is called.
@immutable
class InboxWorkspace {
  const InboxWorkspace({required this.network, required this.id, required this.name, this.domain = '', this.url = '', this.icon, this.me = '', this.myName = '', this.connected = true, this.muted = false, this.mutedUntil});

  /// The network's id ("slack") and the workspace's id on it (Slack's team id, "T0123ABCD").
  final String network;
  final String id;
  final String name;

  /// Its address's own part ("acme", of acme.slack.com) and its address.
  final String domain;
  final String url;

  /// Its picture, a file on this device; null where it has none.
  final String? icon;

  /// This account's id in it and its name there.
  final String me;
  final String myName;

  /// Whether its live connection is up.
  final bool connected;

  /// Muted as a whole in the service (a Discord server muted there), and until when (null: for as long as it is left
  /// so). Its chats then count nothing on the rail and make no notification (Matt, 2026-12-09: "a muted server on
  /// discord isn't muted on uplink").
  final bool muted;
  final DateTime? mutedUntil;

  /// Whether it is muted now: a mute for a while that has run out is none.
  bool get mutedNow => muted && (mutedUntil == null || mutedUntil!.isAfter(DateTime.now()));

  /// The key it is known by across networks: "slack:T0123ABCD".
  String get key => '$network:$id';

  @override
  bool operator ==(Object other) => other is InboxWorkspace && other.key == key && other.name == name && other.icon == icon && other.connected == connected && other.muted == muted && other.mutedUntil == mutedUntil;

  @override
  int get hashCode => Object.hash(key, name, icon, connected, muted, mutedUntil);
}

/// Whether a mute's end as a helper says it (`muted_until`: milliseconds since 1970, 0 or none for no end) has passed:
/// then the mute is over, though the helper has not yet said so.
bool mutedRanOut(Object? until) {
  final ms = until is num ? until.toInt() : 0;
  return ms > 0 && !DateTime.fromMillisecondsSinceEpoch(ms).isAfter(DateTime.now());
}

/// What kind of chat of a workspace a chat is.
enum WorkspaceChatKind {
  /// A channel anyone in the workspace can find.
  channel,

  /// A channel only those in it can see.
  private,

  /// Two people.
  dm,

  /// A few people, with no name of its own.
  group,
}

/// A channel of a workspace, as its list says it: joined or not.
@immutable
class WorkspaceChannel {
  const WorkspaceChannel({
    required this.chatId,
    required this.name,
    this.topic = '',
    this.purpose = '',
    this.private = false,
    this.archived = false,
    this.member = false,
    this.members = 0,
    this.unread = 0,
    this.mentions = 0,
    this.last,
    this.category = '',
    this.categoryId = '',
    this.categoryPosition = -1,
    this.position = 0,
    this.canSend = true,
    this.slowmode = 0,
    this.nsfw = false,
    this.announce = false,
    this.muted = false,
    this.thread = false,
    this.parent = '',
    this.parentName = '',
  });

  /// The network's chat id for it, which [InboxNetwork.messagesOf] and the rest take.
  final String chatId;

  /// Its bare name ("general", without the #).
  final String name;
  final String topic;
  final String purpose;
  final bool private;
  final bool archived;

  /// Whether this account is in it.
  final bool member;

  /// How many people are in it; 0 where not said.
  final int members;
  final int unread;
  final int mentions;
  final DateTime? last;

  /// The category it is listed under, and that category's place in the list ("" and -1 for none: Slack has none, and
  /// a Discord channel in none is listed before every category); its own place among its category's.
  final String category;
  final String categoryId;
  final int categoryPosition;
  final int position;

  /// Whether this account may write in it (a Discord channel may be read-only to some), and how many seconds one
  /// person waits between messages there (Discord's slowmode; 0 for none).
  final bool canSend;
  final int slowmode;

  /// Discord's: marked for adults; an announcement channel; muted in the service now (the channel, its category or
  /// the server; a mute for a while that has run out is none, [mutedRanOut]).
  final bool nsfw;
  final bool announce;
  final bool muted;

  /// Discord's: a thread (or a forum's post), listed right under [parent], the chat id of its channel, called
  /// [parentName].
  final bool thread;
  final String parent;
  final String parentName;

  factory WorkspaceChannel.of(Map m) {
    final last = (m['last'] as num?)?.toInt() ?? 0;
    return WorkspaceChannel(
      chatId: '${m['id'] ?? ''}',
      name: '${m['name'] ?? ''}',
      topic: '${m['topic'] ?? ''}',
      purpose: '${m['purpose'] ?? ''}',
      private: m['private'] == true,
      archived: m['archived'] == true,
      member: m['member'] == true,
      members: (m['members'] as num?)?.toInt() ?? 0,
      unread: (m['unread'] as num?)?.toInt() ?? 0,
      mentions: (m['mentions'] as num?)?.toInt() ?? 0,
      last: last > 0 ? DateTime.fromMillisecondsSinceEpoch(last) : null,
      category: '${m['category'] ?? ''}',
      categoryId: '${m['category_id'] ?? ''}',
      categoryPosition: (m['category_position'] as num?)?.toInt() ?? -1,
      position: (m['position'] as num?)?.toInt() ?? 0,
      canSend: m['can_send'] != false,
      slowmode: (m['slowmode'] as num?)?.toInt() ?? 0,
      nsfw: m['nsfw'] == true,
      announce: m['announce'] == true,
      muted: m['muted'] == true && !mutedRanOut(m['muted_until']),
      thread: m['thread'] == true,
      parent: '${m['parent'] ?? ''}',
      parentName: '${m['parent_name'] ?? ''}',
    );
  }

  /// Whether a list of channels is in categories (Discord's): then it is laid out as the service lays it out, by
  /// [channelOrder]; else by name, as Slack's sidebar is.
  static bool categorised(Iterable<WorkspaceChannel> list) => list.any((c) => c.categoryId.isNotEmpty);

  /// The service's own order of a list in categories: channels in none first, then each category in its place, a
  /// category's channels in theirs, a channel's threads right after it (a thread is in its channel's place).
  static int channelOrder(WorkspaceChannel a, WorkspaceChannel b) {
    var c = a.categoryPosition.compareTo(b.categoryPosition);
    if (c == 0) c = a.categoryId.compareTo(b.categoryId);
    if (c == 0) c = a.position.compareTo(b.position);
    if (c == 0) c = (a.thread ? a.parent : a.chatId).compareTo(b.thread ? b.parent : b.chatId);
    if (c == 0 && a.thread != b.thread) return a.thread ? 1 : -1;
    return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }
}

/// What a network's workspaces offer beyond their channels, each a row, button or menu line shown only where offered:
/// Slack's offer them all; Discord's servers all but browsing (there are no channels to join), a workspace's own list
/// of direct messages (Discord's are the account's) and signing in to each on its own (one token is every server).
enum WorkspaceFeature {
  /// Search across a workspace.
  search,

  /// Its people, their profiles and presence; who is in a channel.
  people,

  /// Channels this account is not in, to browse and join, and leaving one.
  browse,

  /// Making a channel.
  newChannel,

  /// Changing a channel's topic; what it is for.
  topic,
  purpose,

  /// A channel's pinned messages.
  pins,

  /// The workspace's own emoji, listed.
  emoji,

  /// Direct messages kept in each workspace (Slack's). Discord's are the account's, not a server's: they stay among
  /// the conversations.
  dms,

  /// Each workspace signed in to on its own, so another can be added and one signed out of alone (Slack's). Discord's
  /// one sign-in is every server.
  signInEach,

  /// Choosing which workspaces are in Uplink, each switched on or off on the network's settings page (Discord's, whose
  /// one sign-in is every server; Matt, 2026-12-10: "allow picking and choosing which discord servers to sync in
  /// uplink from the plugin settings page"). One switched off is left out: not on the rail, nothing of it loaded,
  /// counted or notified. A new one is on.
  chooseSynced,
}

/// Someone in a workspace.
@immutable
class WorkspaceMember {
  const WorkspaceMember({required this.id, required this.name, this.handle = '', this.avatar, this.title = '', this.statusText = '', this.statusEmoji = '', this.tz = '', this.presence = '', this.bot = false, this.admin = false, this.owner = false, this.email = '', this.phone = ''});

  final String id;
  final String name;
  final String handle;

  /// Their picture, a file on this device; null where none was brought down.
  final String? avatar;

  /// What they do ("Designer"), what they say they are up to and its emoji, and their time zone ("Europe/London").
  final String title;
  final String statusText;
  final String statusEmoji;
  final String tz;

  /// "active", "away", or "" where not known.
  final String presence;
  final bool bot;
  final bool admin;
  final bool owner;
  final String email;
  final String phone;

  bool get active => presence == 'active';

  WorkspaceMember withPresence(String p) => WorkspaceMember(id: id, name: name, handle: handle, avatar: avatar, title: title, statusText: statusText, statusEmoji: statusEmoji, tz: tz, presence: p, bot: bot, admin: admin, owner: owner, email: email, phone: phone);

  factory WorkspaceMember.of(Map m) => WorkspaceMember(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}'.trim().isEmpty ? '${m['handle'] ?? ''}' : '${m['name']}'.trim(),
        handle: '${m['handle'] ?? ''}',
        avatar: m['avatar'] is String && (m['avatar'] as String).isNotEmpty ? m['avatar'] as String : null,
        title: '${m['title'] ?? ''}',
        statusText: '${m['status_text'] ?? ''}',
        statusEmoji: '${m['status_emoji'] ?? ''}',
        tz: '${m['tz'] ?? ''}',
        presence: '${m['presence'] ?? ''}',
        bot: m['bot'] == true,
        admin: m['admin'] == true,
        owner: m['owner'] == true,
        email: '${m['email'] ?? ''}',
        phone: '${m['phone'] ?? ''}',
      );
}

/// A message found by [InboxWorkspaces.search], with the chat it is in.
typedef WorkspaceFound = ({String chatId, InboxMessage message});

/// A workspace's own emoji: its name, and where its picture is.
typedef WorkspaceEmoji = ({String name, String url, String alias});

/// What a network with workspaces offers beyond its chats. Each call that asks the service may fail with an error in
/// words ([StateError]'s message), shown as it is.
abstract interface class InboxWorkspaces implements Listenable {
  /// Whether this network's workspaces offer [f].
  bool offers(WorkspaceFeature f);

  /// The workspaces signed in, in the order they were: those switched on ([WorkspaceFeature.chooseSynced]).
  List<InboxWorkspace> get workspaces;

  /// Every workspace signed in, those switched off too, to be switched on again.
  List<InboxWorkspace> get everyWorkspace;

  /// Whether [workspace] is in Uplink (on unless switched off), and switching it on or off.
  bool synced(String workspace);
  void setSynced(String workspace, bool on);

  /// The workspace [chatId] is of; null for a chat of none.
  InboxWorkspace? workspaceOf(String chatId);

  /// What kind of chat [chatId] is, where the network said.
  WorkspaceChatKind? kindOf(String chatId);

  /// The channel [chatId] is, as last listed or said; null for a chat that is not a channel.
  WorkspaceChannel? channelOf(String chatId);

  /// The workspace's channels: those this account is in, and with [all] every one it can find, archived ones too.
  Future<List<WorkspaceChannel>> channels(String workspace, {bool all = false});

  /// Who is in channel [chatId], a page at a time from [cursor]; `next` is empty after the last page.
  Future<({List<WorkspaceMember> members, String next})> channelMembers(String chatId, {String cursor = ''});

  /// The workspace's people whose name or username has [query] in it (everyone for none).
  Future<List<WorkspaceMember>> members(String workspace, {String query = ''});

  /// Someone's whole profile.
  Future<WorkspaceMember?> profile(String workspace, String who);

  /// Whether each of [who] is active now, by id.
  Future<Map<String, String>> presence(String workspace, List<String> who);

  /// The presence last said of [who] ("active", "away"), or "".
  String memberPresence(String who);

  /// The direct message with [who] in the workspace: the one there is, else one opened (nothing is sent).
  Future<String?> directWith(String workspace, String who);

  /// Joins channel [chatId]; leaves it.
  Future<void> join(String chatId);
  Future<void> leave(String chatId);

  /// Makes a channel, and gives its chat id.
  Future<String> createChannel(String workspace, String name, {bool private = false});

  /// Changes a channel's topic, or what it is for.
  Future<void> setTopic(String chatId, String topic);
  Future<void> setPurpose(String chatId, String purpose);

  /// The messages pinned in [chatId], newest first; pins one or takes it off.
  Future<List<InboxMessage>> pins(String chatId);
  Future<void> pinMessage(String chatId, String messageId, {bool remove = false});

  /// Messages in the workspace that have [query] in them, newest first.
  Future<List<WorkspaceFound>> search(String workspace, String query);

  /// The workspace's own emoji.
  Future<List<WorkspaceEmoji>> emoji(String workspace);

  /// Says this account is typing in [chatId]; who else is now, by name.
  Future<void> typing(String chatId);
  List<String> typingIn(String chatId);

  /// Signs in another workspace with [pasted] (as the network's sign-in takes it), or out of one.
  Future<bool> addWorkspace(String pasted);
  Future<void> removeWorkspace(String workspace);
}

/// The workspaces [n] offers, where it offers any: null for a network without them.
InboxWorkspaces? workspacesOf(InboxNetwork n) => n is InboxWorkspaces && (n as InboxWorkspaces).supportsWorkspaces ? n as InboxWorkspaces : null;

/// Whether a network that implements [InboxWorkspaces] has them on: a helper whose service keeps workspaces.
extension on InboxWorkspaces {
  bool get supportsWorkspaces => this is WorkspaceSwitch ? (this as WorkspaceSwitch).hasWorkspaces : true;
}

/// For a network that implements [InboxWorkspaces] only for some of its services (an account helper): whether this
/// one does.
abstract interface class WorkspaceSwitch {
  bool get hasWorkspaces;
}

/// Whether [c] is a chat of one of its network's workspaces: such a chat is listed under its workspace on the rail
/// (lib/ui/workspace/workspace_screen.dart), not among the conversations (Matt, 2026-12-09: "make it so that slack
/// messages render in the slack group in the navigation rail not in the normal list of DMs").
bool inAWorkspace(InboxChat c) {
  final n = Inbox.instance.named(c.network);
  return n != null && workspacesOf(n)?.workspaceOf(c.id) != null;
}

/// Every workspace of every network that is on and signed in, in the networks' order.
List<(InboxNetwork, InboxWorkspace)> allWorkspaces() => [
      for (final n in Inbox.instance.networks)
        if (n.enabled && n.state == InboxState.ready)
          if (workspacesOf(n) case final w?)
            for (final ws in w.workspaces) (n, ws),
    ];

/// How many of a workspace's chats wait unread, and how many of those name this account. A chat muted in the service
/// (a Discord channel, its category or its whole server muted there) counts nothing, as its row in the workspace
/// shows no count either (Matt, 2026-12-09: "a muted server on discord isn't muted on uplink").
({int unread, int mentions}) workspaceCounts(InboxNetwork n, InboxWorkspace ws) {
  final w = workspacesOf(n);
  if (w == null || ws.mutedNow) return (unread: 0, mentions: 0);
  var unread = 0, mentions = 0;
  for (final c in n.shownChats) {
    if (c.unread <= 0 || c.muted || w.workspaceOf(c.id)?.id != ws.id) continue;
    unread++;
    final kind = w.kindOf(c.id);
    // A direct message is said to this account: each counts as a mention, as in Slack's own sidebar.
    mentions += kind == WorkspaceChatKind.dm || kind == WorkspaceChatKind.group ? c.unread : (w.channelOf(c.id)?.mentions ?? 0);
  }
  return (unread: unread, mentions: mentions);
}
