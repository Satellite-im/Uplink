/// A workspace's pages beside its list (lib/ui/workspace/workspace_screen.dart; lib/inbox/workspaces.dart): every
/// channel to browse and join, a new one, its people and each one's profile, search across it, a channel's pins and
/// members, its own emoji; and what a workspace's chat has over the network's chat page: its topic, who is in it, its
/// pins, Join where this account is not in it, who is typing, and plugins' buttons and lines (Slots.workspaceHeader,
/// Slots.workspaceAboveComposer, Slots.workspaceMessage).
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../app_state.dart';
import '../../art/app_icon.dart';
import '../../analytics/analytics.dart' show UsagePage;
import '../../art/lucide.g.dart';
import '../../art/lucide_more.dart';
import '../../kit/semantic_colors.dart';
import '../../inbox/inbox.dart';
import '../../inbox/workspaces.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../../plugins/plugin.dart';
import '../../plugins/registry.dart';
import '../../sms.dart' show Person, Sms;
import '../circles/new_circle.dart' show askCircleWords;
import '../common.dart';
import '../shell.dart';
import 'workspace_screen.dart';

/// Copies [text] and says [said].
void copyText(BuildContext context, String text, String said) {
  Clipboard.setData(ClipboardData(text: text));
  toast(context, said);
}

String _plain(Object e) => '$e'.replaceFirst(RegExp(r'^(Bad state|StateError|Unsupported operation|Exception): '), '');

/// Opens one of a workspace's pages in the pane beside the list, or over it on a phone.
void openWorkspacePage(BuildContext context, Widget page, String key) {
  final shell = AppShell.maybeOf(context);
  if (shell != null) {
    shell.show(page, showing: 'workspace:$key');
  } else {
    push<void>(context, (_) => page);
  }
}

/// Asks for a new channel's name (Slack's rules: lower case, no spaces, 80 at most), makes it, and opens it.
void askNewChannel(BuildContext context, InboxNetwork n, String workspace, {bool private = false}) {
  final w = workspacesOf(n);
  if (w == null) return;
  askCircleWords(context, title: private ? 'New private channel'.t : 'New channel'.t, then: (words) async {
    final name = slackChannelName(words);
    if (name.isEmpty) return;
    try {
      final id = await w.createChannel(workspace, name, private: private);
      if (context.mounted) openWorkspaceChat(context, n, id, title: '#$name');
    } catch (e) {
      if (context.mounted) toast(context, 'Couldn\'t make #$name: ${_plain(e)}', tone: GlacierToastTone.danger);
    }
  });
}

/// [words] as Slack takes a channel's name: lower case, words joined by dashes, nothing but letters, digits, - and _.
String slackChannelName(String words) {
  final s = words.trim().toLowerCase().replaceFirst(RegExp(r'^#'), '').replaceAll(RegExp(r'\s+'), '-').replaceAll(RegExp(r'[^a-z0-9_\-À-￿]'), '');
  return s.length > 80 ? s.substring(0, 80) : s;
}

/// A channel's menu, from its row or its name: its details, members and pins, its topic and purpose, leaving it.
void showWorkspaceChannelMenu(BuildContext context, InboxNetwork n, String chatId) {
  final w = workspacesOf(n);
  final ch = w?.channelOf(chatId);
  if (w == null || ch == null) return;
  final ws = w.workspaceOf(chatId);
  showChoices(context, title: '#${ch.name}', choices: [
    if (w.offers(WorkspaceFeature.people)) Choice('Members', Lucide.users, () => openWorkspacePage(context, WorkspaceMembersPage(network: n, workspace: ws?.id ?? '', channel: chatId), 'members:$chatId')),
    if (w.offers(WorkspaceFeature.pins)) Choice('Pinned messages', Lucide.pin, () => openWorkspacePage(context, WorkspacePinsPage(network: n, chatId: chatId), 'pins:$chatId')),
    if (w.offers(WorkspaceFeature.topic) && !ch.thread) Choice('Change the topic', Lucide.pencil, () => askCircleWords(context, title: 'Topic of #${ch.name}', initial: ch.topic, hint: 'No topic', then: (topic) => w.setTopic(chatId, topic).catchError((Object e) {
          if (context.mounted) toast(context, _plain(e), tone: GlacierToastTone.danger);
        }))),
    if (w.offers(WorkspaceFeature.purpose)) Choice('Change what it\'s for', Lucide.info, () => askCircleWords(context, title: 'What #${ch.name} is for', initial: ch.purpose, hint: 'Nothing said', then: (purpose) => w.setPurpose(chatId, purpose).catchError((Object e) {
          if (context.mounted) toast(context, _plain(e), tone: GlacierToastTone.danger);
        }))),
    // Discord's channels have no joining: a channel is the server's, there to read where it may be seen.
    if (ws != null && ws.url.isNotEmpty && n.id == 'discord') Choice('Open in Discord', Lucide.externalLink, () => Sms.instance.openLink('${ws.url}/${chatId.split(':').last}')),
    if (w.offers(WorkspaceFeature.browse) && ch.member)
      Choice('Leave #${ch.name}', Lucide.logOut, () async {
        try {
          await w.leave(chatId);
        } catch (e) {
          if (context.mounted) toast(context, _plain(e), tone: GlacierToastTone.danger);
        }
      }, danger: true)
    else if (w.offers(WorkspaceFeature.browse))
      Choice('Join #${ch.name}', Lucide.doorOpen, () => _join(context, n, chatId)),
  ]);
}

Future<void> _join(BuildContext context, InboxNetwork n, String chatId) async {
  try {
    await workspacesOf(n)!.join(chatId);
  } catch (e) {
    if (context.mounted) toast(context, 'Couldn\'t join: ${_plain(e)}', tone: GlacierToastTone.danger);
  }
}

/// A page of a workspace's: its title, a search field where it has one, and its list.
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.body, this.subtitle, this.field, this.actions = const []});
  final String title;
  final String? subtitle;
  final Widget? field;
  final Widget body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GhostPage(
      title: title,
      subtitle: subtitle,
      actions: actions,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (field != null) Padding(padding: EdgeInsets.fromLTRB(t.space(4), t.space(2), t.space(4), t.space(2)), child: field),
        Expanded(child: body),
      ]),
    );
  }
}

/// Words said in the middle of a page with nothing else on it.
class _Said extends StatelessWidget {
  const _Said(this.words, {this.danger = false});
  final String words;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.space(6)),
        child: Text(words, textAlign: TextAlign.center, style: pageText(t, t.fontSize('sm'), color: danger ? t.danger : t.color('app-ink-3'))),
      ),
    );
  }
}

// --- channels ------------------------------------------------------------------------------------------------------

/// Every channel of the workspace this account can find, joined or not, with how many are in each and what it is for:
/// a press opens one (a channel not joined opens to read, with Join over its box), Join from its row, and New channel.
class WorkspaceChannelsPage extends StatefulWidget implements UsagePage {
  const WorkspaceChannelsPage({super.key, required this.network, required this.workspace});
  final InboxNetwork network;
  final String workspace;

  @override
  String get usagePage => 'workspace/channels';

  @override
  State<WorkspaceChannelsPage> createState() => _WorkspaceChannelsPageState();
}

class _WorkspaceChannelsPageState extends State<WorkspaceChannelsPage> {
  final _query = TextEditingController();
  List<WorkspaceChannel>? _all;
  String? _error;
  bool _archived = false;
  final Set<String> _joining = {};

  InboxWorkspaces get _w => workspacesOf(widget.network)!;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    unawaited(_list());
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _list() async {
    try {
      final all = await _w.channels(widget.workspace, all: true);
      if (mounted) setState(() => _all = all);
    } catch (e) {
      if (mounted) setState(() => _error = _plain(e));
    }
  }

  Future<void> _joinRow(WorkspaceChannel c) async {
    setState(() => _joining.add(c.chatId));
    await _join(context, widget.network, c.chatId);
    if (!mounted) return;
    setState(() => _joining.remove(c.chatId));
    unawaited(_list());
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final q = _query.text.trim().toLowerCase().replaceFirst('#', '');
    final all = _all;
    final shown = all == null
        ? const <WorkspaceChannel>[]
        : ([
            for (final c in all)
              if ((_archived || !c.archived) && (q.isEmpty || c.name.toLowerCase().contains(q) || c.topic.toLowerCase().contains(q) || c.purpose.toLowerCase().contains(q))) c,
          ]..sort((a, b) => b.members.compareTo(a.members)));
    return _Page(
      title: 'Channels'.t,
      subtitle: all == null ? null : '${all.where((c) => !c.archived).length} channels',
      actions: [
        IconTap(key: const ValueKey('channels-archived'), icon: Lucide.archive, label: _archived ? 'Hide archived channels'.t : 'Show archived channels'.t, color: _archived ? t.color('app-accent') : null, onPressed: () => setState(() => _archived = !_archived)),
        IconTap(key: const ValueKey('channels-new'), icon: Lucide.plus, label: 'New channel'.t, onPressed: () => showChoices(context, title: 'New channel'.t, choices: [
              Choice('Public channel', Lucide.hash, () => askNewChannel(context, widget.network, widget.workspace)),
              Choice('Private channel', Lucide.lock, () => askNewChannel(context, widget.network, widget.workspace, private: true)),
            ])),
      ],
      field: GlacierInput(key: const ValueKey('channels-search'), controller: _query, placeholder: 'Find a channel'.t, ariaLabel: 'Find a channel', size: GlacierFieldSize.md),
      body: _error != null && all == null
          ? _Said(_error!, danger: true)
          : all == null
              ? const Center(child: GhostSpinner())
              : shown.isEmpty
                  ? _Said(q.isEmpty ? 'No channels'.t : 'No channel has "$q" in it')
                  : ListView.builder(
                      padding: EdgeInsets.only(bottom: t.space(6) + MediaQuery.paddingOf(context).bottom),
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final c = shown[i];
                        final about = c.topic.isNotEmpty ? c.topic : c.purpose;
                        return GlacierPressable(
                          key: ValueKey('channels-row-${c.chatId}'),
                          onPressed: () => openWorkspaceChat(context, widget.network, c.chatId, title: '#${c.name}'),
                          semanticLabel: '#${c.name}, ${c.members} members${c.member ? ', joined' : ''}',
                          builder: (context, state) => Container(
                            color: state.hovered || state.pressed ? t.color('app-paper-2') : null,
                            padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2) + 2),
                            child: Row(children: [
                              AppIcon(c.private ? Lucide.lock : (c.archived ? Lucide.archive : Lucide.hash), size: 18, color: workspaceInk(t, widget.network.id)),
                              SizedBox(width: t.space(3)),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                                  Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink'))),
                                  Text(
                                    [if (c.member) 'Joined'.t, if (c.archived) 'Archived'.t, '${c.members} ${c.members == 1 ? 'member' : 'members'}', if (about.isNotEmpty) about].join(' · '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
                                  ),
                                ]),
                              ),
                              if (!c.member && !c.archived) ...[
                                SizedBox(width: t.space(2)),
                                WorkspaceButton(
                                  key: ValueKey('channels-join-${c.chatId}'),
                                  small: true,
                                  
                                  onPressed: _joining.contains(c.chatId) ? null : () => _joinRow(c),
                                  child: Text(_joining.contains(c.chatId) ? 'Joining…'.t : 'Join'.t),
                                ),
                              ],
                            ]),
                          ),
                        );
                      },
                    ),
    );
  }
}

// --- people --------------------------------------------------------------------------------------------------------

/// A workspace's people, or a channel's ([channel]): found by name as they are typed, each with whether they are on
/// now and what they say they are doing; a press opens their profile, or ([toWrite]) a direct message with them.
class WorkspaceMembersPage extends StatefulWidget implements UsagePage {
  const WorkspaceMembersPage({super.key, required this.network, required this.workspace, this.channel, this.toWrite = false});
  final InboxNetwork network;
  final String workspace;
  final String? channel;
  final bool toWrite;

  @override
  String get usagePage => channel == null ? 'workspace/people' : 'workspace/channel/members';

  @override
  State<WorkspaceMembersPage> createState() => _WorkspaceMembersPageState();
}

class _WorkspaceMembersPageState extends State<WorkspaceMembersPage> {
  final _query = TextEditingController();
  List<WorkspaceMember>? _people;
  String _next = '';
  String? _error;
  Timer? _typing;
  int _asked = 0;

  InboxWorkspaces get _w => workspacesOf(widget.network)!;

  @override
  void initState() {
    super.initState();
    _query.addListener(_typed);
    unawaited(_find());
  }

  @override
  void dispose() {
    _typing?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _typed() {
    setState(() {});
    if (widget.channel != null) return;
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 300), () => unawaited(_find()));
  }

  Future<void> _find({bool more = false}) async {
    final ask = ++_asked;
    try {
      if (widget.channel != null) {
        final page = await _w.channelMembers(widget.channel!, cursor: more ? _next : '');
        if (!mounted || ask != _asked) return;
        setState(() {
          _people = [...(more ? _people ?? const <WorkspaceMember>[] : const <WorkspaceMember>[]), ...page.members];
          _next = page.next;
        });
      } else {
        final list = await _w.members(widget.workspace, query: _query.text.trim());
        if (!mounted || ask != _asked) return;
        setState(() => _people = list);
      }
      final ids = [for (final p in _people ?? const <WorkspaceMember>[]) if (p.presence.isEmpty && !p.bot) p.id];
      if (ids.isNotEmpty) {
        unawaited(_w.presence(widget.workspace, ids).then((_) {
          if (mounted) setState(() {});
        }, onError: (_) {}));
      }
    } catch (e) {
      if (mounted && ask == _asked) setState(() => _error = _plain(e));
    }
  }

  Future<void> _press(WorkspaceMember p) async {
    if (!widget.toWrite) {
      openWorkspacePage(context, WorkspaceProfilePage(network: widget.network, workspace: widget.workspace, member: p), 'profile:${p.id}');
      return;
    }
    await writeTo(context, widget.network, widget.workspace, p);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final q = _query.text.trim().toLowerCase();
    final people = [
      for (final p in _people ?? const <WorkspaceMember>[])
        if (widget.channel == null || q.isEmpty || p.name.toLowerCase().contains(q) || p.handle.toLowerCase().contains(q)) p,
    ];
    final ch = widget.channel == null ? null : _w.channelOf(widget.channel!);
    return ListenableBuilder(
      listenable: widget.network,
      builder: (context, _) => _Page(
        title: widget.toWrite ? 'New message'.t : (ch != null ? 'Members of #${ch.name}' : 'People'.t),
        subtitle: _people == null ? null : '${people.length}${_next.isNotEmpty ? '+' : ''} ${people.length == 1 ? 'person' : 'people'}',
        field: GlacierInput(key: const ValueKey('people-search'), controller: _query, placeholder: 'Find someone'.t, ariaLabel: 'Find someone', size: GlacierFieldSize.md),
        body: _error != null && _people == null
            ? _Said(_error!, danger: true)
            : _people == null
                ? const Center(child: GhostSpinner())
                : people.isEmpty
                    ? _Said('Nobody found'.t)
                    : ListView.builder(
                        padding: EdgeInsets.only(bottom: t.space(6) + MediaQuery.paddingOf(context).bottom),
                        itemCount: people.length + (_next.isNotEmpty ? 1 : 0),
                        itemBuilder: (context, i) {
                          if (i == people.length) {
                            return Padding(
                              padding: EdgeInsets.all(t.space(3)),
                              child: Center(child: WorkspaceButton(key: const ValueKey('people-more'), small: true, onPressed: () => _find(more: true), child: Text('Show more'.t))),
                            );
                          }
                          final p = people[i];
                          return WorkspacePersonRow(key: ValueKey('people-row-${p.id}'), member: p, presence: _w.memberPresence(p.id), onPress: () => _press(p));
                        },
                      ),
      ),
    );
  }
}

/// Opens the direct message with [p], making it where there is none yet.
Future<void> writeTo(BuildContext context, InboxNetwork n, String workspace, WorkspaceMember p) async {
  try {
    final chat = await workspacesOf(n)!.directWith(workspace, p.id);
    if (!context.mounted) return;
    if (chat == null) {
      toast(context, 'Couldn\'t open a message with ${p.name}', tone: GlacierToastTone.danger);
      return;
    }
    openWorkspaceChat(context, n, chat, title: p.name);
  } catch (e) {
    if (context.mounted) toast(context, _plain(e), tone: GlacierToastTone.danger);
  }
}

/// Someone's row: their face with a dot while they are on, their name, username and what they say they are doing.
class WorkspacePersonRow extends StatelessWidget {
  const WorkspacePersonRow({super.key, required this.member, required this.onPress, this.presence = ''});
  final WorkspaceMember member;
  final String presence;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = member;
    final on = (presence.isNotEmpty ? presence : p.presence) == 'active';
    final status = [if (p.statusEmoji.isNotEmpty) slackEmoji(p.statusEmoji), if (p.statusText.isNotEmpty) p.statusText].join(' ');
    final under = [if (p.handle.isNotEmpty) '@${p.handle}', if (p.title.isNotEmpty) p.title, if (status.isNotEmpty) status].join(' · ');
    return GlacierPressable(
      onPressed: onPress,
      semanticLabel: [p.name, if (on) 'active', if (under.isNotEmpty) under].join(', '),
      builder: (context, state) => Container(
        color: state.hovered || state.pressed ? t.color('app-paper-2') : null,
        padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
        child: Row(children: [
          WorkspacePersonFace(member: p, size: 36, active: on),
          SizedBox(width: t.space(3)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Flexible(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink')))),
                if (p.bot) ...[SizedBox(width: t.space(1) + 2), _Tag('App'.t)],
                if (p.owner || p.admin) ...[SizedBox(width: t.space(1) + 2), _Tag(p.owner ? 'Owner'.t : 'Admin'.t)],
              ]),
              if (under.isNotEmpty) Text(under, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.words);
  final String words;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(4)),
      child: Text(words, style: pageText(t, t.fontSize('xs') - 1, weight: 'semibold', color: t.color('app-ink-2'))),
    );
  }
}

/// Someone's face, with a green dot at its corner while they are on.
class WorkspacePersonFace extends StatelessWidget {
  const WorkspacePersonFace({super.key, required this.member, required this.size, this.active = false});
  final WorkspaceMember member;
  final double size;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final dot = size * 0.3;
    return SizedBox.square(
      dimension: size,
      child: Stack(clipBehavior: Clip.none, children: [
        Avatar(people: [Person(address: 'slack-person:${member.id}', name: member.name, photo: member.avatar)], size: size, presence: false),
        if (active)
          PositionedDirectional(
            end: -1,
            bottom: -1,
            child: Container(width: dot, height: dot, decoration: BoxDecoration(color: t.online, shape: BoxShape.circle, border: Border.all(color: t.color('glacier-bg'), width: 2))),
          ),
      ]),
    );
  }
}

/// A few of Slack's own names for a status's emoji, as the emoji; others as they are written (":palm_tree:").
String slackEmoji(String code) {
  const known = {
    ':palm_tree:': '🌴', ':spiral_calendar_pad:': '🗓️', ':calendar:': '📆', ':house_with_garden:': '🏡', ':house:': '🏠', ':car:': '🚗',
    ':bus:': '🚌', ':face_with_thermometer:': '🤒', ':headphones:': '🎧', ':coffee:': '☕', ':hamburger:': '🍔', ':airplane:': '✈️',
    ':speech_balloon:': '💬', ':no_entry:': '⛔', ':zzz:': '💤', ':computer:': '💻', ':thumbsup:': '👍', ':wave:': '👋',
    ':tada:': '🎉', ':eyes:': '👀', ':white_check_mark:': '✅', ':red_circle:': '🔴', ':large_green_circle:': '🟢',
  };
  return known[code] ?? code;
}

/// Someone's whole profile: their face and name, what they do, what they say they are doing, the time where they are,
/// how to reach them, and Message.
class WorkspaceProfilePage extends StatefulWidget implements UsagePage {
  const WorkspaceProfilePage({super.key, required this.network, required this.workspace, required this.member});
  final InboxNetwork network;
  final String workspace;
  final WorkspaceMember member;

  @override
  String get usagePage => 'workspace/profile';

  @override
  State<WorkspaceProfilePage> createState() => _WorkspaceProfilePageState();
}

class _WorkspaceProfilePageState extends State<WorkspaceProfilePage> {
  late WorkspaceMember _p = widget.member;

  @override
  void initState() {
    super.initState();
    workspacesOf(widget.network)?.profile(widget.workspace, widget.member.id).then((p) {
      if (mounted && p != null) setState(() => _p = p);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = _p;
    final w = workspacesOf(widget.network);
    final presence = w?.memberPresence(p.id) ?? '';
    final on = (presence.isNotEmpty ? presence : p.presence) == 'active';
    Widget fact(LucideIcon icon, String label, String value, {VoidCallback? onPress}) => GlacierPressable(
          onPressed: onPress,
          semanticLabel: '$label, $value',
          builder: (context, state) => Container(
            color: onPress != null && (state.hovered || state.pressed) ? t.color('app-paper-2') : null,
            padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2) + 2),
            child: Row(children: [
              AppIcon(icon, size: 18, color: t.color('app-ink-3')),
              SizedBox(width: t.space(3)),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(label, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                  Text(value, style: pageText(t, t.fontSize('md'), color: t.color('app-ink'))),
                ]),
              ),
            ]),
          ),
        );
    final status = [if (p.statusEmoji.isNotEmpty) slackEmoji(p.statusEmoji), if (p.statusText.isNotEmpty) p.statusText].join(' ');
    final local = localTimeIn(p.tz);
    return GhostPage(
      title: p.name,
      body: ListView(
        padding: EdgeInsets.only(bottom: t.space(8) + MediaQuery.paddingOf(context).bottom),
        children: [
          SizedBox(height: t.space(4)),
          Center(child: WorkspacePersonFace(key: const ValueKey('profile-face'), member: p, size: 96, active: on)),
          SizedBox(height: t.space(3)),
          Center(child: Text(p.name, textAlign: TextAlign.center, style: pageText(t, t.fontSize('xl'), weight: 'bold', color: t.color('app-ink')))),
          if (p.title.isNotEmpty) Center(child: Text(p.title, textAlign: TextAlign.center, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2')))),
          SizedBox(height: t.space(1)),
          Center(
            child: Text(
              [if (p.handle.isNotEmpty) '@${p.handle}', on ? 'Active'.t : 'Away'.t].join(' · '),
              style: pageText(t, t.fontSize('xs'), color: on ? t.online : t.color('app-ink-3')),
            ),
          ),
          SizedBox(height: t.space(4)),
          if (!p.bot)
            Center(
              child: WorkspaceButton(
                key: const ValueKey('profile-message'),
                filled: true,
                onPressed: () => writeTo(context, widget.network, widget.workspace, p),
                leading: const AppIcon(Lucide.messageSquare, size: 16),
                child: Text('Message'.t),
              ),
            ),
          SizedBox(height: t.space(4)),
          if (status.isNotEmpty) fact(LucideMore.smile, 'Status'.t, status),
          if (local != null) fact(Lucide.clock, 'Local time'.t, local),
          if (p.email.isNotEmpty) fact(Lucide.mail, 'Email'.t, p.email, onPress: () => copyText(context, p.email, 'Email copied')),
          if (p.phone.isNotEmpty) fact(Lucide.phone, 'Phone'.t, p.phone, onPress: () => copyText(context, p.phone, 'Number copied')),
        ],
      ),
    );
  }
}

/// The time now where [tz] is ("14:05, Europe/London"), from the zone's name alone: Dart knows only this device's zone,
/// so a handful of the common ones are kept here by their offset in winter; null for one not known.
String? localTimeIn(String tz) {
  if (tz.isEmpty) return null;
  const winter = {
    'Europe/London': 0, 'Europe/Dublin': 0, 'Europe/Lisbon': 0, 'Europe/Paris': 1, 'Europe/Berlin': 1, 'Europe/Madrid': 1, 'Europe/Rome': 1,
    'Europe/Amsterdam': 1, 'Europe/Stockholm': 1, 'Europe/Warsaw': 1, 'Europe/Athens': 2, 'Europe/Kiev': 2, 'Europe/Kyiv': 2, 'Europe/Istanbul': 3,
    'Europe/Moscow': 3, 'Asia/Dubai': 4, 'Asia/Kolkata': 5, 'Asia/Calcutta': 5, 'Asia/Singapore': 8, 'Asia/Shanghai': 8, 'Asia/Hong_Kong': 8,
    'Asia/Tokyo': 9, 'Asia/Seoul': 9, 'Australia/Sydney': 11, 'Pacific/Auckland': 13, 'America/New_York': -5, 'America/Toronto': -5,
    'America/Chicago': -6, 'America/Denver': -7, 'America/Phoenix': -7, 'America/Los_Angeles': -8, 'America/Sao_Paulo': -3,
    'America/Mexico_City': -6, 'UTC': 0,
  };
  final hours = winter[tz];
  if (hours == null) return null;
  final at = DateTime.now().toUtc().add(Duration(hours: hours));
  return '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}, ${tz.split('/').last.replaceAll('_', ' ')}';
}

// --- search, pins, emoji -------------------------------------------------------------------------------------------

/// A message found or pinned: who wrote it, where, when, and what it says; a press opens its chat.
class _FoundRow extends StatelessWidget {
  const _FoundRow({super.key, required this.network, required this.chatId, required this.message, this.onMenu});
  final InboxNetwork network;
  final String chatId;
  final InboxMessage message;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = message;
    final w = workspacesOf(network);
    final ch = w?.channelOf(chatId);
    final where = ch != null ? '#${ch.name}' : (network.chats.where((c) => c.id == chatId).firstOrNull?.title ?? '');
    final when = m.date.millisecondsSinceEpoch > 0 ? shortWhen(m.date) : '';
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTap: onMenu,
      child: GlacierPressable(
        onPressed: () => openWorkspaceChat(context, network, chatId, title: where),
        onLongPress: onMenu,
        semanticLabel: '${m.sender}, $where, ${m.text}',
        builder: (context, state) => Container(
          color: state.hovered || state.pressed ? t.color('app-paper-2') : null,
          padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2) + 2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text([if (m.sender.isNotEmpty) m.sender else (m.mine ? 'You'.t : ''), where, when].where((s) => s.isNotEmpty).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink-3'))),
            SizedBox(height: t.space(1) - 2),
            Text(m.text.isNotEmpty ? m.text : (m.media.isNotEmpty ? 'A picture or file'.t : ''), maxLines: 4, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink'), height: 1.4)),
          ]),
        ),
      ),
    );
  }
}

/// "14:05" today, "3 Dec" this year, "3 Dec 2025" before.
String shortWhen(DateTime d) {
  final now = DateTime.now();
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  if (d.year == now.year && d.month == now.month && d.day == now.day) return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  return '${d.day} ${months[d.month - 1]}${d.year == now.year ? '' : ' ${d.year}'}';
}

/// Messages across the workspace with the words typed in them, as Slack's search finds them (its modifiers too:
/// "in:#general", "from:@maya").
class WorkspaceSearchPage extends StatefulWidget implements UsagePage {
  const WorkspaceSearchPage({super.key, required this.network, required this.workspace, this.initial = ''});
  final InboxNetwork network;
  final String workspace;
  final String initial;

  @override
  String get usagePage => 'workspace/search';

  @override
  State<WorkspaceSearchPage> createState() => _WorkspaceSearchPageState();
}

class _WorkspaceSearchPageState extends State<WorkspaceSearchPage> {
  late final _query = TextEditingController(text: widget.initial);
  List<WorkspaceFound>? _found;
  String? _error;
  bool _busy = false;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initial.isNotEmpty) unawaited(_search());
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.isEmpty) return;
    final ask = ++_asked;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final found = await workspacesOf(widget.network)!.search(widget.workspace, q);
      if (mounted && ask == _asked) setState(() => _found = found);
    } catch (e) {
      if (mounted && ask == _asked) setState(() => _error = _plain(e));
    } finally {
      if (mounted && ask == _asked) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final found = _found;
    return _Page(
      title: 'Search'.t,
      field: GlacierInput(key: const ValueKey('workspace-search-field'), controller: _query, placeholder: 'Search messages'.t, ariaLabel: 'Search messages', size: GlacierFieldSize.md, onSubmitted: (_) => _search()),
      body: _busy && found == null
          ? const Center(child: GhostSpinner())
          : _error != null
              ? _Said(_error!, danger: true)
              : found == null
                  ? _Said('Search every channel and message you can see. "in:#channel" and "from:@someone" narrow it.'.t)
                  : found.isEmpty
                      ? _Said('Nothing found'.t)
                      : ListView.builder(
                          padding: EdgeInsets.only(bottom: t.space(6) + MediaQuery.paddingOf(context).bottom),
                          itemCount: found.length,
                          itemBuilder: (context, i) => _FoundRow(key: ValueKey('found-$i'), network: widget.network, chatId: found[i].chatId, message: found[i].message),
                        ),
    );
  }
}

/// A channel's pinned messages; each one's menu takes it off.
class WorkspacePinsPage extends StatefulWidget implements UsagePage {
  const WorkspacePinsPage({super.key, required this.network, required this.chatId});
  final InboxNetwork network;
  final String chatId;

  @override
  String get usagePage => 'workspace/pins';

  @override
  State<WorkspacePinsPage> createState() => _WorkspacePinsPageState();
}

class _WorkspacePinsPageState extends State<WorkspacePinsPage> {
  List<InboxMessage>? _pins;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_list());
  }

  Future<void> _list() async {
    try {
      final pins = await workspacesOf(widget.network)!.pins(widget.chatId);
      if (mounted) setState(() => _pins = pins);
    } catch (e) {
      if (mounted) setState(() => _error = _plain(e));
    }
  }

  void _menu(InboxMessage m) => showChoices(context, choices: [
        if (m.text.isNotEmpty) Choice('Copy', Lucide.copy, () => copyText(context, m.text, 'Copied')),
        Choice('Unpin', Lucide.pinOff, () async {
          try {
            await workspacesOf(widget.network)!.pinMessage(widget.chatId, m.id, remove: true);
            await _list();
          } catch (e) {
            if (mounted) toast(context, _plain(e), tone: GlacierToastTone.danger);
          }
        }, danger: true),
      ]);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ch = workspacesOf(widget.network)?.channelOf(widget.chatId);
    final pins = _pins;
    return _Page(
      title: 'Pinned'.t,
      subtitle: ch == null ? null : '#${ch.name}',
      body: _error != null && pins == null
          ? _Said(_error!, danger: true)
          : pins == null
              ? const Center(child: GhostSpinner())
              : pins.isEmpty
                  ? _Said('Nothing is pinned here. Pin a message from its menu.'.t)
                  : ListView.builder(
                      padding: EdgeInsets.only(bottom: t.space(6) + MediaQuery.paddingOf(context).bottom),
                      itemCount: pins.length,
                      itemBuilder: (context, i) => _FoundRow(key: ValueKey('pin-${pins[i].id}'), network: widget.network, chatId: widget.chatId, message: pins[i], onMenu: () => _menu(pins[i])),
                    ),
    );
  }
}

/// The workspace's own emoji, each with its name to copy and write in a message (":partyparrot:").
class WorkspaceEmojiPage extends StatefulWidget implements UsagePage {
  const WorkspaceEmojiPage({super.key, required this.network, required this.workspace});
  final InboxNetwork network;
  final String workspace;

  @override
  String get usagePage => 'workspace/emoji';

  @override
  State<WorkspaceEmojiPage> createState() => _WorkspaceEmojiPageState();
}

class _WorkspaceEmojiPageState extends State<WorkspaceEmojiPage> {
  final _query = TextEditingController();
  List<WorkspaceEmoji>? _all;
  String? _error;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    workspacesOf(widget.network)!.emoji(widget.workspace).then((all) {
      if (mounted) setState(() => _all = all);
    }, onError: (Object e) {
      if (mounted) setState(() => _error = _plain(e));
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final q = _query.text.trim().toLowerCase().replaceAll(':', '');
    final shown = [for (final e in _all ?? const <WorkspaceEmoji>[]) if (q.isEmpty || e.name.contains(q)) e];
    return _Page(
      title: 'Custom emoji'.t,
      subtitle: _all == null ? null : '${_all!.length}',
      field: GlacierInput(key: const ValueKey('emoji-search'), controller: _query, placeholder: 'Find an emoji'.t, ariaLabel: 'Find an emoji', size: GlacierFieldSize.md),
      body: _error != null && _all == null
          ? _Said(_error!, danger: true)
          : _all == null
              ? const Center(child: GhostSpinner())
              : shown.isEmpty
                  ? _Said('No custom emoji'.t)
                  : GridView.builder(
                      padding: EdgeInsets.all(t.space(3)),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 96, mainAxisExtent: 88),
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final e = shown[i];
                        return GlacierPressable(
                          key: ValueKey('emoji-${e.name}'),
                          onPressed: () => copyText(context, ':${e.name}:', ':${e.name}: copied'),
                          semanticLabel: e.name,
                          builder: (context, state) => Container(
                            decoration: BoxDecoration(color: state.hovered || state.pressed ? t.color('app-paper-2') : null, borderRadius: BorderRadius.circular(t.radius('md'))),
                            padding: EdgeInsets.all(t.space(1)),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              SizedBox.square(
                                dimension: 36,
                                child: e.url.startsWith('http')
                                    ? Image.network(e.url, fit: BoxFit.contain, errorBuilder: (_, _, _) => AppIcon(LucideMore.smile, size: 24, color: t.color('app-ink-3')))
                                    : (e.url.isNotEmpty && !Sms.browser && File(e.url).existsSync() ? Image.file(File(e.url), fit: BoxFit.contain) : AppIcon(LucideMore.smile, size: 24, color: t.color('app-ink-3'))),
                              ),
                              SizedBox(height: t.space(1)),
                              Text(':${e.name}:', maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                            ]),
                          ),
                        );
                      },
                    ),
    );
  }
}

// --- a workspace's chat --------------------------------------------------------------------------------------------

/// The buttons a workspace's chat has in its header beside the network's own: Members with how many, Pins, and the
/// plugins' (Slots.workspaceHeader). None for a chat of no workspace.
List<Widget> workspaceChatActions(BuildContext context, InboxNetwork n, String chatId) {
  final w = workspacesOf(n);
  final ws = w?.workspaceOf(chatId);
  if (w == null || ws == null) return const [];
  final kind = w.kindOf(chatId);
  final ch = w.channelOf(chatId);
  final channel = kind == WorkspaceChatKind.channel || kind == WorkspaceChatKind.private || ch != null;
  final place = workspaceChatPlace(n, chatId);
  final reg = PluginRegistry.instance;
  return [
    if (channel && w.offers(WorkspaceFeature.people))
      IconTap(
        key: const ValueKey('workspace-chat-members'),
        icon: Lucide.users,
        label: ch != null && ch.members > 0 ? '${ch.members} members' : 'Members',
        onPressed: () => openWorkspaceAside(context, WorkspaceMembersPage(network: n, workspace: ws.id, channel: chatId), 'members:$chatId'),
      ),
    if (channel && w.offers(WorkspaceFeature.pins)) IconTap(key: const ValueKey('workspace-chat-pins'), icon: Lucide.pin, label: 'Pinned messages', onPressed: () => openWorkspaceAside(context, WorkspacePinsPage(network: n, chatId: chatId), 'pins:$chatId')),
    if (place != null)
      for (final b in reg.actionsIn(Slots.workspaceHeader, place, AppStore(AppState.of(context))))
        IconTap(icon: b.action.icon, label: b.action.label, onPressed: () => b.action.run(WorkspacePluginHost(reg, b.plugin, context))),
  ];
}

/// A workspace's page opened from a chat that is open: over it, so the chat is one step back.
void openWorkspaceAside(BuildContext context, Widget page, String key) => push<void>(context, (_) => page);

/// What plugins are told of a workspace's chat.
WorkspaceChatPlace? workspaceChatPlace(InboxNetwork n, String chatId) {
  final w = workspacesOf(n);
  final ws = w?.workspaceOf(chatId);
  if (w == null || ws == null) return null;
  final ch = w.channelOf(chatId);
  final title = n.chats.where((c) => c.id == chatId).firstOrNull?.title ?? (ch == null ? chatId : '#${ch.name}');
  return WorkspaceChatPlace(
    network: n.id,
    workspace: ws.id,
    chat: chatId,
    name: title,
    kind: (w.kindOf(chatId) ?? (ch?.private == true ? WorkspaceChatKind.private : WorkspaceChatKind.channel)).name,
    topic: ch?.topic ?? '',
    member: ch?.member ?? true,
    members: ch?.members ?? 0,
  );
}

/// What a workspace's chat has under its header and over its box: the channel's topic, Join where this account is not
/// in it, who is typing, and plugins' lines (Slots.workspaceAboveComposer).
class WorkspaceChatBar extends StatelessWidget {
  const WorkspaceChatBar({super.key, required this.network, required this.chatId, this.top = true});
  final InboxNetwork network;
  final String chatId;

  /// The topic's line under the header; else what goes over the composer.
  final bool top;

  @override
  Widget build(BuildContext context) {
    final w = workspacesOf(network);
    if (w == null || w.workspaceOf(chatId) == null) return const SizedBox.shrink();
    return ListenableBuilder(listenable: network, builder: (context, _) => top ? _top(context, w) : _above(context, w));
  }

  Widget _top(BuildContext context, InboxWorkspaces w) {
    final t = context.tokens;
    final ch = w.channelOf(chatId);
    final about = ch == null ? '' : (ch.topic.isNotEmpty ? ch.topic : ch.purpose);
    if (about.isEmpty) return const SizedBox.shrink();
    return GlacierPressable(
      key: const ValueKey('workspace-chat-topic'),
      onPressed: () => showWorkspaceChannelMenu(context, network, chatId),
      semanticLabel: 'Topic: $about',
      builder: (context, _) => Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(1) + 2),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.color('app-rule'), width: t.len('app-line')))),
        child: Text(about, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
      ),
    );
  }

  Widget _above(BuildContext context, InboxWorkspaces w) {
    final t = context.tokens;
    final ch = w.channelOf(chatId);
    final typing = w.typingIn(chatId);
    final place = workspaceChatPlace(network, chatId);
    final plugins = place == null ? const <Widget>[] : PluginRegistry.instance.widgetsIn(Slots.workspaceAboveComposer, context, place, AppStore(AppState.of(context)));
    final words = switch (typing.length) {
      0 => '',
      1 => '${typing[0]} is typing…',
      2 => '${typing[0]} and ${typing[1]} are typing…',
      _ => 'Several people are typing…'.t,
    };
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ...plugins,
      if (words.isNotEmpty)
        Padding(
          padding: EdgeInsets.only(bottom: t.space(1), left: t.space(1)),
          child: Text(words, key: const ValueKey('workspace-typing'), maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
        ),
      if (ch != null && !ch.member && !ch.archived)
        Container(
          key: const ValueKey('workspace-join-bar'),
          margin: EdgeInsets.only(bottom: t.space(2)),
          padding: EdgeInsets.all(t.space(3)),
          decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(t.radius('lg'))),
          child: Row(children: [
            Expanded(child: Text('You\'re reading #${ch.name}. Join it to write here.', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2')))),
            SizedBox(width: t.space(2)),
            WorkspaceButton(key: const ValueKey('workspace-join'), small: true, filled: true, onPressed: () => _join(context, network, chatId), child: Text('Join'.t)),
          ]),
        )
      else if (ch != null && ch.archived)
        Padding(
          padding: EdgeInsets.only(bottom: t.space(2)),
          child: Text('#${ch.name} is archived: nothing more can be written in it.', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
        )
      // A Discord channel this account may read but not write in (an announcement channel, or one its roles keep it out
      // of), and one where each person waits between messages.
      else if (ch != null && !ch.canSend)
        Padding(
          key: const ValueKey('workspace-read-only'),
          padding: EdgeInsets.only(bottom: t.space(2)),
          child: Text('You can read #${ch.name} but not write in it.', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
        )
      else if (ch != null && ch.slowmode > 0)
        Padding(
          key: const ValueKey('workspace-slowmode'),
          padding: EdgeInsets.only(bottom: t.space(1), left: t.space(1)),
          child: Text('Slowmode: one message every ${slowmodeWords(ch.slowmode)}', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
        ),
    ]);
  }
}

/// Whether the composer of [chatId] can be written in: not a channel this account is not in, nor an archived one, nor
/// one it may only read.
bool workspaceCanWrite(InboxNetwork n, String chatId) {
  final ch = workspacesOf(n)?.channelOf(chatId);
  return ch == null || (ch.member && !ch.archived && ch.canSend);
}

/// A slowmode's wait in words: "10 seconds", "5 minutes", "1 hour".
String slowmodeWords(int seconds) {
  String of(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
  if (seconds < 60 || (seconds < 3600 && seconds % 60 != 0)) return of(seconds, 'second');
  if (seconds < 3600) return of(seconds ~/ 60, 'minute');
  return seconds % 3600 == 0 ? of(seconds ~/ 3600, 'hour') : of(seconds ~/ 60, 'minute');
}

/// The lines a workspace's message has in its menu: Pin, and plugins' (Slots.workspaceMessage). None for a message of
/// a chat of no workspace.
List<Choice> workspaceMessageChoices(BuildContext context, InboxNetwork n, String chatId, InboxMessage m) {
  final w = workspacesOf(n);
  final ws = w?.workspaceOf(chatId);
  if (w == null || ws == null || m.state == 'sending') return const [];
  final place = WorkspaceMessagePlace(network: n.id, workspace: ws.id, chat: chatId, message: m.id, text: m.text, from: m.senderId, mine: m.mine, thread: m.thread);
  final reg = PluginRegistry.instance;
  return [
    if (w.offers(WorkspaceFeature.pins))
    Choice('Pin to the channel', Lucide.pin, () async {
      try {
        await w.pinMessage(chatId, m.id);
        if (context.mounted) toast(context, 'Pinned');
      } catch (e) {
        if (context.mounted) toast(context, _plain(e), tone: GlacierToastTone.danger);
      }
    }),
    for (final b in reg.actionsIn(Slots.workspaceMessage, place, AppStore(AppState.of(context))))
      Choice(b.action.label, b.action.icon, () => b.action.run(WorkspacePluginHost(reg, b.plugin, context)), danger: b.action.danger),
  ];
}

/// What a plugin's action in a workspace is handed: it can say, copy and show a page; a workspace has none of the
/// app's own conversations to open.
class WorkspacePluginHost implements PluginHost {
  WorkspacePluginHost(this.registry, this.plugin, this.context);
  final PluginRegistry registry;
  final GhostPlugin plugin;
  final BuildContext context;

  @override
  PluginPrefs get prefs => registry.prefsOf(plugin, AppStore(AppState.of(context)));

  @override
  void say(String words) {
    if (context.mounted) toast(context, words);
  }

  @override
  void copy(String text, {String? say}) {
    Clipboard.setData(ClipboardData(text: text));
    if (say != null) this.say(say);
  }

  @override
  void present(WidgetBuilder page) {
    if (context.mounted) push(context, page);
  }

  @override
  void open(int thread) {}
  @override
  Future<void> markRead(int thread) async {}
  @override
  void move(int thread, String? section) {}
  @override
  void write(String text) {}
  @override
  Future<void> deleteThread(int thread) async {}
  @override
  Future<void> reload() async {}
}

/// A button of a workspace's pages: a pill with its words, filled in the ink for the one main thing (Message, Join).
class WorkspaceButton extends StatelessWidget {
  const WorkspaceButton({super.key, required this.onPressed, required this.child, this.filled = false, this.small = false, this.leading});
  final VoidCallback? onPressed;
  final Widget child;
  final bool filled;
  final bool small;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = filled ? t.color('app-paper') : t.color('app-ink');
    return GlacierPressable(
      onPressed: onPressed,
      builder: (context, state) => Container(
        padding: EdgeInsets.symmetric(horizontal: t.space(small ? 3 : 4), vertical: small ? t.space(1) + 1 : t.space(2)),
        decoration: BoxDecoration(
          color: filled ? t.color('app-ink').withValues(alpha: onPressed == null ? 0.4 : (state.pressed ? 0.85 : 1)) : (state.pressed || state.hovered ? t.color('app-paper-3') : const Color(0x00000000)),
          borderRadius: BorderRadius.circular(t.radius('full')),
          border: filled ? null : Border.all(color: t.color('app-ink-3')),
        ),
        child: IconTheme.merge(
          data: IconThemeData(color: ink),
          child: DefaultTextStyle.merge(
            style: pageText(t, small ? t.fontSize('xs') : t.fontSize('sm'), weight: 'semibold', color: onPressed == null && !filled ? t.color('app-ink-3') : ink),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (leading != null) ...[leading!, SizedBox(width: t.space(2))],
              child,
            ]),
          ),
        ),
      ),
    );
  }
}
