/// A network's workspace laid out as a circle is (Matt, 2026-12-08: "replicate a slack workspace as a circle layout so we
/// can browse users and channels in a slack community from within the app"; lib/inbox/workspaces.dart): its face and name
/// over a banner of its colour, then its channels and direct messages under their headings, each row as a circle's space
/// is (lib/ui/circles/circle_list.dart CircleSpaceTile), with what plugins put under them (Slots.workspaceSidebar). A
/// press opens the chat in the pane, as a circle's space opens; the name's menu has the rest: browse and join channels,
/// make one, the people, search, sign the workspace out.
library;

import 'dart:async';
import 'dart:io';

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
import '../circles/new_circle.dart' show circleHueInk;
import '../common.dart';
import '../dialup/bevel.dart' show isBevelChrome;
import '../inbox_ui.dart' show inboxMark, openInboxChat, openInboxSignIn;
import '../shell.dart';
import 'workspace_pages.dart';

/// A workspace's own colour: its network's, as the network's rows have it (inbox_ui.dart): Slack's purple, Discord's
/// indigo.
String workspaceHue(String network) => network == 'discord' ? 'indigo' : 'purple';

/// [workspaceHue] as a colour in the look shown (a circle's hue is turned into one the same way).
Color workspaceInk(Tokens t, [String network = 'slack']) => circleHueInk(t, workspaceHue(network));

/// Opens [ws]'s chat [chatId] in the pane beside the list, or over it on a phone: the network's own chat page, with the
/// workspace's bar over it (lib/ui/workspace/workspace_pages.dart WorkspaceChatBar).
void openWorkspaceChat(BuildContext context, InboxNetwork n, String chatId, {String? title}) {
  final chat = n.chats.where((c) => c.id == chatId).firstOrNull ??
      InboxChat(network: n.id, id: chatId, title: title ?? chatId, date: DateTime.fromMillisecondsSinceEpoch(0), group: workspacesOf(n)?.kindOf(chatId) != WorkspaceChatKind.dm);
  openInboxChat(context, n, chat);
}

/// A workspace's face: its picture where it has one, else its first letters on its colour, in a square with round
/// corners as Slack draws a workspace (a circle's face is round, so the two are told apart on the rail).
class WorkspaceFace extends StatelessWidget {
  const WorkspaceFace({super.key, required this.workspace, required this.size});
  final InboxWorkspace workspace;
  final double size;

  /// "AC" of "Acme Corp", "A" of "acme".
  static String initials(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    return (words.length == 1 ? words.first.characters.first : '${words[0].characters.first}${words[1].characters.first}').toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final icon = workspace.icon;
    final radius = BorderRadius.circular(size * 0.26);
    Widget letters() => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [workspaceInk(t, workspace.network), Color.lerp(workspaceInk(t, workspace.network), const Color(0xFF000000), 0.25)!]),
          ),
          child: Center(child: Text(initials(workspace.name), style: t.textAt(size * 0.38, weight: 'bold', color: const Color(0xFFFFFFFF), height: 1))),
        );
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: radius,
        child: icon != null && !Sms.browser && File(icon).existsSync()
            ? Image.file(File(icon), fit: BoxFit.cover, width: size, height: size, cacheWidth: (size * 3).round(), errorBuilder: (_, _, _) => letters())
            : letters(),
      ),
    );
  }
}

/// The workspace's page in the list's place: its header, then its channels and direct messages.
class WorkspaceScreen extends StatefulWidget implements UsagePage {
  const WorkspaceScreen({super.key, required this.network, required this.workspace, this.onBack});
  final InboxNetwork network;

  /// The workspace's id on [network].
  final String workspace;
  final VoidCallback? onBack;

  @override
  String get usagePage => 'workspace/${network.id}';

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  InboxNetwork get _n => widget.network;
  InboxWorkspaces get _w => workspacesOf(_n)!;

  /// The channels this account is in, as the service last listed them: those not yet a chat here are rows too.
  List<WorkspaceChannel> _joined = const [];
  String? _error;

  /// Groupings folded away, by heading.
  final Set<String> _folded = {};

  @override
  void initState() {
    super.initState();
    unawaited(_list());
  }

  @override
  void didUpdateWidget(WorkspaceScreen old) {
    super.didUpdateWidget(old);
    if (old.workspace != widget.workspace) {
      _joined = const [];
      unawaited(_list());
    }
  }

  Future<void> _list() async {
    try {
      final list = await _w.channels(widget.workspace);
      if (mounted) setState(() => _joined = list);
    } catch (e) {
      if (mounted) setState(() => _error = '$e'.replaceFirst(RegExp(r'^(Bad state|StateError): '), ''));
    }
  }

  InboxWorkspace? get _ws => _w.workspaces.where((w) => w.id == widget.workspace).firstOrNull;

  /// The workspace's chats the network lists.
  List<InboxChat> _chats() => [for (final c in _n.shownChats) if (_w.workspaceOf(c.id)?.id == widget.workspace) c];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_n, Inbox.instance.changes, AppShell.paneShown]),
      builder: (context, _) {
        final ws = _ws;
        if (ws == null) {
          return GhostPage(title: _n.name, onBack: widget.onBack, body: Center(child: Text('Not signed in to this workspace'.t, style: pageText(context.tokens, context.tokens.fontSize('sm'), color: context.tokens.color('app-ink-3')))));
        }
        return _page(context, ws);
      },
    );
  }

  Widget _page(BuildContext context, InboxWorkspace ws) {
    final t = context.tokens;
    final chats = _chats();
    final shown = AppShell.maybeOf(context)?.paneShowing;
    bool selected(String chatId) => shown == 'inbox:${_n.id}:$chatId';

    // Channels: those listed as chats, and those the service says this account is in that are not yet (no message has
    // come since signing in). By name, as Slack's own sidebar has them; Discord's under their categories, in its order.
    final channelIds = <String>{};
    final channels = <({String id, String name, bool private, int unread, int mentions, bool muted, WorkspaceChannel? ch})>[];
    for (final c in chats) {
      final kind = _w.kindOf(c.id);
      if (kind != WorkspaceChatKind.channel && kind != WorkspaceChatKind.private) continue;
      final ch = _w.channelOf(c.id);
      if (ch != null && !ch.member) continue;
      channelIds.add(c.id);
      channels.add((id: c.id, name: ch?.name ?? c.title.replaceFirst('#', ''), private: kind == WorkspaceChatKind.private, unread: c.unread, mentions: ch?.mentions ?? 0, muted: c.muted || (ch?.muted ?? false), ch: ch));
    }
    for (final ch in _joined) {
      if (channelIds.contains(ch.chatId) || ch.archived) continue;
      // Whether it is muted as the network last listed it: muted or unmuted in the service since this list was taken,
      // it is listed again there (Matt, 2026-12-09: "a muted server on discord isn't muted on uplink").
      final muted = (_w.channelOf(ch.chatId) ?? ch).muted || ws.mutedNow;
      channels.add((id: ch.chatId, name: ch.name, private: ch.private, unread: ch.unread, mentions: ch.mentions, muted: muted, ch: ch));
    }
    final categorised = WorkspaceChannel.categorised([for (final c in channels) if (c.ch != null) c.ch!]);
    if (categorised) {
      // A chat said before the server's list came has no place yet: it goes after those that have.
      const none = WorkspaceChannel(chatId: '', name: '', categoryPosition: 1 << 30);
      channels.sort((a, b) => WorkspaceChannel.channelOrder(a.ch ?? none, b.ch ?? none));
    } else {
      channels.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    final listed = {for (final c in channels) c.id};
    final dms = [
      for (final c in chats)
        if (_w.kindOf(c.id) == WorkspaceChatKind.dm || _w.kindOf(c.id) == WorkspaceChatKind.group) c,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final place = WorkspacePlace(network: _n.id, workspace: ws.id, name: ws.name, url: ws.url, me: ws.me);
    final app = AppState.of(context);
    final plugins = PluginRegistry.instance.widgetsIn(Slots.workspaceSidebar, context, place, AppStore(app));
    final foot = AppShell.pillRoom(context) + MediaQuery.paddingOf(context).bottom;
    final line = [
      if (ws.domain.isNotEmpty && _n.id == 'slack') '${ws.domain}.slack.com' else _n.name,
      '${channels.length} ${channels.length == 1 ? 'channel' : 'channels'}',
      // Muted as a whole in the service (a Discord server muted there).
      if (ws.mutedNow) 'Muted'.t,
    ].join(' · ');
    void menu() => showWorkspaceMenu(context, _n, ws);
    return GhostPage(
      title: ws.name,
      subtitle: line,
      onTitle: menu,
      onBack: widget.onBack,
      titleLeading: WorkspaceFace(workspace: ws, size: 18),
      titleWidget: GlacierPressable(
        key: const ValueKey('workspace-title'),
        onPressed: menu,
        semanticLabel: '${ws.name}, $line, options',
        builder: (context, _) => Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            WorkspaceFace(workspace: ws, size: t.lenOf('2.75rem')),
            PositionedDirectional(end: -4, bottom: -4, child: inboxMark(_n, size: 16, badge: true)),
          ]),
          SizedBox(width: t.space(3)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Flexible(child: Text(ws.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('lg'), weight: 'bold', color: t.color('app-ink')))),
                SizedBox(width: t.space(1) + 2),
                AppIcon(Lucide.chevronDown, size: 16, color: t.color('app-ink-2')),
              ]),
              Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
            ]),
          ),
        ]),
      ),
      headerBackground: isBevelChrome(t) ? null : _WorkspaceBanner(network: _n.id),
      headerExtra: t.space(2) * 2,
      body: ListView(
          key: PageStorageKey('workspace-${ws.key}'),
          padding: EdgeInsets.only(bottom: foot + t.space(4)),
          children: [
            SizedBox(height: t.space(1)),
            if (_w.offers(WorkspaceFeature.search))
              WorkspaceQuickRow(key: const ValueKey('workspace-search'), icon: Lucide.search, label: 'Search'.t, onPress: () => openWorkspacePage(context, WorkspaceSearchPage(network: _n, workspace: ws.id), 'search:${ws.key}')),
            if (_w.offers(WorkspaceFeature.browse))
              WorkspaceQuickRow(key: const ValueKey('workspace-browse'), icon: Lucide.hash, label: 'Browse channels'.t, onPress: () => openWorkspacePage(context, WorkspaceChannelsPage(network: _n, workspace: ws.id), 'channels:${ws.key}')),
            if (_w.offers(WorkspaceFeature.people))
              WorkspaceQuickRow(key: const ValueKey('workspace-people'), icon: Lucide.users, label: 'People'.t, onPress: () => openWorkspacePage(context, WorkspaceMembersPage(network: _n, workspace: ws.id), 'people:${ws.key}')),
            ...plugins,
            if (_error != null)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
                child: Text(_error!, style: pageText(t, t.fontSize('xs'), color: t.danger)),
              ),
            _Heading(
              key: const ValueKey('workspace-heading-channels'),
              name: 'Channels'.t,
              folded: _folded.contains('channels'),
              onFold: () => setState(() => _folded.contains('channels') ? _folded.remove('channels') : _folded.add('channels')),
              onAdd: _w.offers(WorkspaceFeature.newChannel) ? () => askNewChannel(context, _n, ws.id) : null,
              addLabel: 'New channel'.t,
            ),
            if (!_folded.contains('channels'))
              for (final (i, c) in channels.indexed) ...[
                // Discord's categories: a heading where one begins, folding its channels (but those unread or open).
                if (categorised && (c.ch?.categoryId ?? '').isNotEmpty && (i == 0 || channels[i - 1].ch?.categoryId != c.ch?.categoryId))
                  _Heading(
                    key: ValueKey('workspace-category-${c.ch!.categoryId}'),
                    name: c.ch!.category,
                    small: true,
                    folded: _folded.contains('category:${c.ch!.categoryId}'),
                    onFold: () => setState(() {
                      final k = 'category:${c.ch!.categoryId}';
                      _folded.contains(k) ? _folded.remove(k) : _folded.add(k);
                    }),
                  ),
                if (!_folded.contains('category:${c.ch?.categoryId ?? ''}') || (c.unread > 0 && !c.muted) || selected(c.id))
                  WorkspaceChatTile(
                    key: ValueKey('workspace-chat-${c.id}'),
                    network: _n.id,
                    // A thread is set in under its channel; a forum's post (its forum is not listed) says which forum.
                    icon: c.ch?.thread == true ? Lucide.messageSquare : (c.private ? Lucide.lock : (c.ch?.announce == true ? Lucide.megaphone : Lucide.hash)),
                    name: c.name,
                    line: c.ch?.thread == true && c.ch!.parentName.isNotEmpty && !listed.contains(c.ch!.parent) ? '#${c.ch!.parentName}' : '',
                    inset: c.ch?.thread == true && listed.contains(c.ch!.parent),
                    unread: c.unread,
                    mentions: c.mentions,
                    muted: c.muted,
                    selected: selected(c.id),
                    onPress: () => openWorkspaceChat(context, _n, c.id, title: c.ch?.thread == true ? c.name : '#${c.name}'),
                    onMenu: () => showWorkspaceChannelMenu(context, _n, c.id),
                  ),
              ],
            if (!_folded.contains('channels') && channels.isEmpty && _joined.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
                child: Text(_w.offers(WorkspaceFeature.browse) ? 'Not in any channels yet. Browse them to join one.'.t : 'No channels you can read here.'.t, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
              ),
            if (_w.offers(WorkspaceFeature.dms)) ...[
            _Heading(
              key: const ValueKey('workspace-heading-dms'),
              name: 'Direct messages'.t,
              folded: _folded.contains('dms'),
              onFold: () => setState(() => _folded.contains('dms') ? _folded.remove('dms') : _folded.add('dms')),
              onAdd: () => openWorkspacePage(context, WorkspaceMembersPage(network: _n, workspace: ws.id, toWrite: true), 'people:${ws.key}'),
              addLabel: 'New message'.t,
            ),
            if (!_folded.contains('dms'))
              for (final c in dms)
                WorkspaceChatTile(
                  key: ValueKey('workspace-chat-${c.id}'),
                  face: Avatar(people: [Person(address: '${_n.id}:${c.id}', name: c.title, photo: c.avatar)], size: t.lenOf('1.875rem'), presence: false),
                  name: c.title,
                  line: c.snippet,
                  unread: c.unread,
                  mentions: c.unread,
                  muted: c.muted,
                  selected: selected(c.id),
                  onPress: () => openWorkspaceChat(context, _n, c.id, title: c.title),
                ),
            ],
          ],
        ),
    );
  }
}

/// The banner behind the workspace's header: its colour, washed, set in from the edges as a circle's is.
class _WorkspaceBanner extends StatelessWidget {
  const _WorkspaceBanner({required this.network});
  final String network;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hue = workspaceInk(t, network);
    return Padding(
      key: const ValueKey('workspace-banner'),
      padding: EdgeInsets.all(t.space(2)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(t.radius('lg')),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd, colors: [hue.withValues(alpha: 0.42), hue.withValues(alpha: 0.1)]),
          ),
        ),
      ),
    );
  }
}

/// A heading of the workspace's list: a press folds what is under it; a + makes something new there.
class _Heading extends StatelessWidget {
  const _Heading({super.key, required this.name, required this.folded, required this.onFold, this.onAdd, this.addLabel = '', this.small = false});
  final String name;

  /// A category's heading among the channels (Discord's), set closer to them than a section's.
  final bool small;
  final bool folded;
  final VoidCallback onFold;
  final VoidCallback? onAdd;
  final String addLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(small ? t.space(3) : t.space(2), small ? t.space(2) : t.space(3), t.space(2), small ? 0 : t.space(1)),
      child: Row(children: [
        Expanded(
          child: GlacierPressable(
            onPressed: onFold,
            semanticLabel: '$name, ${folded ? 'folded' : 'open'}',
            builder: (context, _) => Padding(
              padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: t.space(1)),
              child: Row(children: [
                AppIcon(folded ? Lucide.chevronRight : Lucide.chevronDown, size: 14, color: t.color('app-ink-3')),
                SizedBox(width: t.space(1)),
                Flexible(child: Text(name.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), weight: 'bold', color: t.color('app-ink-3'), tracking: 0.6))),
              ]),
            ),
          ),
        ),
        if (onAdd != null) IconTap(icon: Lucide.plus, label: addLabel, size: 16, onPressed: onAdd!),
      ]),
    );
  }
}

/// One of the rows at the list's top: Search, Browse channels, People.
class WorkspaceQuickRow extends StatelessWidget {
  const WorkspaceQuickRow({super.key, required this.icon, required this.label, required this.onPress});
  final LucideIcon icon;
  final String label;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GlacierPressable(
      onPressed: onPress,
      semanticLabel: label,
      builder: (context, state) => Container(
        margin: EdgeInsets.symmetric(horizontal: t.space(2), vertical: 1),
        padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2)),
        decoration: BoxDecoration(color: state.pressed || state.hovered ? t.color('app-paper-2') : null, borderRadius: BorderRadius.circular(t.radius('md'))),
        child: Row(children: [
          AppIcon(icon, size: 18, color: t.color('app-ink-2')),
          SizedBox(width: t.space(3)),
          Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'medium', color: t.color('app-ink-2')))),
        ]),
      ),
    );
  }
}

/// A channel's or a direct message's row: its mark (# or a lock, or the person's face), its name (bold while unread),
/// a line under it for a direct message, then its count.
class WorkspaceChatTile extends StatelessWidget {
  const WorkspaceChatTile({super.key, this.network = 'slack', this.icon, this.face, required this.name, this.line = '', this.unread = 0, this.mentions = 0, this.muted = false, this.selected = false, this.inset = false, required this.onPress, this.onMenu});
  /// The network it is of, whose colour its mark takes.
  final String network;
  /// Set in under the row above it: a Discord thread under its channel.
  final bool inset;
  final LucideIcon? icon;
  final Widget? face;
  final String name;
  final String line;
  final int unread;
  final int mentions;
  final bool muted;
  final bool selected;
  final VoidCallback onPress;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bold = (unread > 0 && !muted) || selected;
    final ink = t.color(bold ? 'app-ink' : (muted ? 'app-ink-3' : 'app-ink-2'));
    final mark = t.lenOf('1.875rem');
    final row = GlacierPressable(
      onPressed: onPress,
      onLongPress: onMenu,
      semanticLabel: [name, if (unread > 0) '$unread unread', if (mentions > 0) '$mentions mentions'].join(', '),
      builder: (context, state) => Container(
        margin: EdgeInsets.fromLTRB(t.space(inset ? 6 : 2), 1, t.space(2), 1),
        padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1) + 3),
        decoration: BoxDecoration(
          color: selected ? t.color('app-paper-3') : (state.pressed || state.hovered ? t.color('app-paper-2') : null),
          borderRadius: BorderRadius.circular(t.radius('md')),
        ),
        child: Row(children: [
          SizedBox.square(
            dimension: mark,
            child: face ??
                DecoratedBox(
                  decoration: BoxDecoration(color: workspaceInk(t, network).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(t.radius('md'))),
                  child: Center(child: AppIcon(icon ?? Lucide.hash, size: mark * 0.5, color: workspaceInk(t, network), wash: false)),
                ),
          ),
          SizedBox(width: t.space(3)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: bold ? 'semibold' : 'medium', color: ink)),
              if (line.isNotEmpty) Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color(unread > 0 ? 'app-ink-2' : 'app-ink-3'))),
            ]),
          ),
          if (unread > 0 && !muted) ...[
            SizedBox(width: t.space(2)),
            UnreadBadge(count: mentions > 0 ? mentions : null, mentioned: mentions > 0, color: mentions > 0 ? t.danger : t.color('app-accent'), ink: mentions > 0 ? const Color(0xFFFFFFFF) : t.color('app-on-accent')),
          ],
        ]),
      ),
    );
    return onMenu == null ? row : GestureDetector(behavior: HitTestBehavior.translucent, onSecondaryTap: onMenu, child: row);
  }
}

/// The workspace's own menu, from its name or its face on the rail: its pages, a new channel, its address, plugins'
/// lines (Slots.workspaceMenu), another workspace, and signing this one out.
void showWorkspaceMenu(BuildContext context, InboxNetwork n, InboxWorkspace ws) {
  final w = workspacesOf(n);
  if (w == null) return;
  final app = AppState.of(context);
  final place = WorkspacePlace(network: n.id, workspace: ws.id, name: ws.name, url: ws.url, me: ws.me);
  final reg = PluginRegistry.instance;
  final shell = AppShell.maybeOf(context);
  showChoices(context, title: ws.name, choices: [
    if (w.offers(WorkspaceFeature.browse)) Choice('Browse channels', Lucide.hash, () => openWorkspacePage(context, WorkspaceChannelsPage(network: n, workspace: ws.id), 'channels:${ws.key}')),
    if (w.offers(WorkspaceFeature.newChannel)) Choice('New channel', Lucide.plus, () => askNewChannel(context, n, ws.id)),
    if (w.offers(WorkspaceFeature.people)) Choice('People', Lucide.users, () => openWorkspacePage(context, WorkspaceMembersPage(network: n, workspace: ws.id), 'people:${ws.key}')),
    if (w.offers(WorkspaceFeature.search)) Choice('Search', Lucide.search, () => openWorkspacePage(context, WorkspaceSearchPage(network: n, workspace: ws.id), 'search:${ws.key}')),
    if (w.offers(WorkspaceFeature.emoji)) Choice('Custom emoji', LucideMore.smile, () => openWorkspacePage(context, WorkspaceEmojiPage(network: n, workspace: ws.id), 'emoji:${ws.key}')),
    if (ws.url.isNotEmpty) Choice('Open in the browser', Lucide.externalLink, () => Sms.instance.openLink(ws.url)),
    if (ws.url.isNotEmpty) Choice('Copy its address', Lucide.link, () => copyText(context, ws.url, 'Address copied')),
    for (final b in reg.actionsIn(Slots.workspaceMenu, place, AppStore(app)))
      Choice(b.action.label, b.action.icon, () => b.action.run(WorkspacePluginHost(reg, b.plugin, context)), danger: b.action.danger),
    if (w.offers(WorkspaceFeature.signInEach)) ...[
      Choice('Add another workspace', LucideMore.circlePlus, () => openInboxSignIn(context, n)),
      Choice('Sign out of ${ws.name}', Lucide.logOut, () async {
        try {
          await w.removeWorkspace(ws.id);
          shell?.closeWorkspace(ws.key);
        } catch (e) {
          if (context.mounted) toast(context, '$e', tone: GlacierToastTone.danger);
        }
      }, danger: true),
    ],
  ]);
}
