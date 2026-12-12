import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/kit/settings_type.dart' show pageText;
import 'package:ghost_messaging/ui/common.dart' show PaneRoot, toast;
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:glacier/glacier.dart';
import 'package:ghost_messaging/art/lucide.g.dart';

import 'admin_kit.dart';
import 'blueprint.dart' show adminUplink;

/// A pane's own pages: what Uplink's screens open (a role, a person's role, a space's invite) opens over the pane,
/// not over the admin's sidebar, with its way back; the pane's first page has none, as a page beside Uplink's list
/// of conversations has none (PaneRoot).
class PaneNavigator extends StatelessWidget {
  const PaneNavigator({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Navigator(
        onGenerateInitialRoutes: (_, _) => [PageRouteBuilder<void>(pageBuilder: (context, _, _) => PaneRoot(isBeside: true, child: child))],
      );
}

/// A place's tabs over what it shows: its heading at the start, the tabs at the end, in a card across the top.
class PaneTabs extends StatelessWidget {
  const PaneTabs({super.key, required this.head, required this.tabs, required this.value, required this.onChange});
  final Widget head;
  final List<(String, String)> tabs;
  final String value;
  final ValueChanged<String> onChange;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(3), t.space(3), t.space(2)),
      child: AdminCard(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(2), t.space(2), t.space(2)),
        child: Row(children: [
          Expanded(child: head),
          SizedBox(width: t.space(3)),
          GlacierSegmentedControl(
            key: const ValueKey('admin-pane-tabs'),
            size: GlacierSegmentedSize.sm,
            value: value,
            onValueChange: onChange,
            options: [for (final (v, label) in tabs) GlacierSegmentedOption(value: v, label: Text(label))],
          ),
        ]),
      ),
    );
  }
}

/// What a place's tabs show, in a frame under them: Uplink's own screens among it, drawn in the admin's look
/// ([adminUplink]).
class PaneBody extends StatelessWidget {
  const PaneBody({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(t.space(3), 0, t.space(3), t.space(3)),
      child: AdminFrame(child: GlacierScope(classes: const {adminUplink}, child: child)),
    );
  }
}

/// Who may post in a space: everyone, members with newcomers only commenting under posts (a feed's), or only those
/// given a role, newcomers reading along. As the SDK's dashboard set it (uplink-sdk/web/src/admin.ts setWho): by the
/// role newcomers join as.
enum WhoPosts { all, comment, some }

const _viewer = 'viewer', _commenter = 'commenter';

WhoPosts whoPostsIn(HangoutRoom room) {
  final r = room.roster;
  final newcomers = r.roleById(r.newcomer);
  if (r.newcomer == Role.member || (newcomers?.perms.contains(Perm.chat) ?? false)) return WhoPosts.all;
  if (newcomers?.perms.contains(Perm.comment) ?? false) return WhoPosts.comment;
  return WhoPosts.some;
}

Future<bool> setWhoPosts(HangoutRoom room, WhoPosts who) async {
  final r = room.roster;
  switch (who) {
    case WhoPosts.all:
      return room.setNewcomer(Role.member);
    case WhoPosts.comment:
      if (r.roleById(_commenter) == null && !await room.saveRole(const Role(id: _commenter, name: 'Commenter', rank: 5, perms: {Perm.invite, Perm.comment}))) return false;
      return room.setNewcomer(_commenter);
    case WhoPosts.some:
      if (r.roleById(_viewer) == null && !await room.saveRole(const Role(id: _viewer, name: 'Viewer', rank: 5, perms: {Perm.invite}))) return false;
      return room.setNewcomer(_viewer);
  }
}

/// The card that says who may post in [room], and changes it where this account may.
class WhoPostsCard extends StatelessWidget {
  const WhoPostsCard({super.key, required this.room});
  final HangoutRoom room;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: room,
      builder: (context, _) {
        final who = whoPostsIn(room);
        final manage = room.canManage;
        return AdminCard(
          hue: AdminHues.space,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const AdminCardHead(icon: Lucide.messageSquare, hue: AdminHues.space, title: 'Who may post', subtitle: 'What newcomers can do; anyone given a role keeps that role\'s.'),
            GlacierSegmentedControl(
              key: const ValueKey('admin-who-posts'),
              fullWidth: true,
              disabled: !manage,
              value: who.name,
              onValueChange: (v) async {
                final ok = await setWhoPosts(room, WhoPosts.values.byName(v));
                if (context.mounted && !ok) toast(context, 'Couldn\'t change who may post', tone: GlacierToastTone.danger);
              },
              options: const [
                GlacierSegmentedOption(value: 'all', label: Text('Everyone')),
                GlacierSegmentedOption(value: 'comment', label: Text('Comments only')),
                GlacierSegmentedOption(value: 'some', label: Text('Only roles')),
              ],
            ),
            SizedBox(height: t.space(2)),
            Text(
              switch (who) {
                WhoPosts.all => 'Everyone who comes in writes.',
                WhoPosts.comment => 'Members and up post; newcomers reply under posts, in their threads. A feed.',
                WhoPosts.some => 'Newcomers read along; only people you give a role write.',
              },
              style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'), height: 1.4),
            ),
          ]),
        );
      },
    );
  }
}

/// Where the SDK's `<uplink-chat>` is served from.
const uplinkChatScript = 'https://satellite.im/sdk/uplink-chat.js';

/// The HTML that puts [link]'s space on a page, as the SDK's dashboard writes it (uplink-sdk/web/src/model.ts
/// embedSnippet).
String embedSnippet(String link, {String mode = 'chat', String theme = 'auto'}) {
  String attr(String s) => s.replaceAll('&', '&amp;').replaceAll('"', '&quot;').replaceAll('<', '&lt;');
  final attrs = ['space="${attr(link)}"', if (mode != 'chat') 'mode="${attr(mode)}"', if (theme != 'auto') 'theme="${attr(theme)}"'];
  return '<script src="$uplinkChatScript" defer></script>\n<uplink-chat ${attrs.join(' ')}></uplink-chat>';
}

/// The space's link and the HTML that puts it on a website, each to copy.
class EmbedCard extends StatefulWidget {
  const EmbedCard({super.key, required this.link});
  final String link;

  @override
  State<EmbedCard> createState() => _EmbedCardState();
}

class _EmbedCardState extends State<EmbedCard> {
  String _mode = 'chat', _theme = 'auto';

  void _copy(String text, String what) {
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    toast(context, '$what copied');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final code = embedSnippet(widget.link, mode: _mode, theme: _theme);
    Widget mono(String s, {Key? key}) => Container(
          key: key,
          width: double.infinity,
          padding: EdgeInsets.all(t.space(3)),
          decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(adminRadius(t, 'md')), border: Border.all(color: t.color('app-rule'))),
          child: Directionality(textDirection: TextDirection.ltr, child: Text(s, style: pageText(t, t.fontSize('xs'), mono: true, height: 1.5))),
        );
    return AdminCard(
      hue: AdminHues.sdk,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AdminCardHead(icon: Lucide.code, hue: AdminHues.sdk, title: 'On your website', subtitle: 'The link, and the HTML that puts this space on a page', end: AdminButton(label: 'Copy link', icon: Lucide.link, onPressed: () => _copy(widget.link, 'Link'))),
        mono(widget.link, key: const ValueKey('admin-embed-link')),
        SizedBox(height: t.space(3)),
        Row(children: [
          Expanded(
            child: GlacierSegmentedControl(
              key: const ValueKey('admin-embed-mode'),
              fullWidth: true,
              size: GlacierSegmentedSize.sm,
              value: _mode,
              onValueChange: (v) => setState(() => _mode = v),
              options: const [GlacierSegmentedOption(value: 'chat', label: Text('Chat')), GlacierSegmentedOption(value: 'live', label: Text('Live')), GlacierSegmentedOption(value: 'feed', label: Text('Feed'))],
            ),
          ),
          SizedBox(width: t.space(2)),
          Expanded(
            child: GlacierSegmentedControl(
              key: const ValueKey('admin-embed-theme'),
              fullWidth: true,
              size: GlacierSegmentedSize.sm,
              value: _theme,
              onValueChange: (v) => setState(() => _theme = v),
              options: const [GlacierSegmentedOption(value: 'auto', label: Text('Auto')), GlacierSegmentedOption(value: 'light', label: Text('Light')), GlacierSegmentedOption(value: 'dark', label: Text('Dark'))],
            ),
          ),
        ]),
        SizedBox(height: t.space(3)),
        mono(code, key: const ValueKey('admin-embed-code')),
        SizedBox(height: t.space(3)),
        Align(alignment: AlignmentDirectional.centerEnd, child: AdminButton(label: 'Copy HTML', icon: Lucide.copy, filled: true, hue: AdminHues.sdk, onPressed: () => _copy(code, 'HTML'))),
      ]),
    );
  }
}
