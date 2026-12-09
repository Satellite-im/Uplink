/// Who is in a network's group chat (Telegram's), from the Members button in its header (Matt, 2026-12-09: "add the
/// ability to view a members list on telegram group chats"). It is the circles' members drawer
/// (lib/ui/circles/members_drawer.dart `showMembersDrawer`), raised from the foot: the group's people as the network
/// gives them ([InboxNetwork.groupDetails]), the owner first, then the admins, then everyone else, each with their face,
/// their name and their number where the network shares it. Where the network lists only some (a Telegram
/// supergroup's 200 most recent), the foot says how many of how many.
///
/// What a person's role in the group lets them change (making someone an admin, removing them, adding people) stays in
/// the group's drawer, from a long press on the chat's name (lib/ui/group_drawer.dart); a press on someone here opens
/// that drawer.
library;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../inbox/inbox.dart';
import '../kit/settings_type.dart' show pageText;
import '../l10n/words.dart';
import '../sms.dart';
import 'circles/members_drawer.dart' show showMembersDrawer;
import 'common.dart' show Avatar;
import 'drawer_head.dart';
import 'group_drawer.dart' show showGroupDrawer;
import 'skeleton.dart';

/// Raises the members of the group [chatId] on [network], [title] under the drawer's heading.
Future<void> showGroupMembers(BuildContext context, InboxNetwork network, String chatId, {required String title, String? photo}) {
  final t = context.tokens;
  return showMembersDrawer(
    context,
    title: 'Members',
    subtitle: title,
    face: Avatar(people: [Person(address: '${network.id}:$chatId', name: title, photo: photo)], size: t.lenOf('2.5rem')),
    list: (_) => GroupMembersList(network: network, chatId: chatId),
  );
}

/// [people] as the list heads them: the owner, the admins, everyone else, each group in the network's order.
List<({String title, List<GroupPerson> people})> groupMemberGroups(List<GroupPerson> people) => [
      for (final g in [
        (title: 'Owner', people: [for (final p in people) if (p.owner) p]),
        (title: 'Admins', people: [for (final p in people) if (p.admin && !p.owner) p]),
        (title: 'Members', people: [for (final p in people) if (!p.admin && !p.owner) p]),
      ])
        if (g.people.isNotEmpty) g,
    ];

/// The group's people, read from the network as the drawer opens: bones while they are read, the network's reason
/// where it could not say.
class GroupMembersList extends StatefulWidget {
  const GroupMembersList({super.key, required this.network, required this.chatId});
  final InboxNetwork network;
  final String chatId;

  @override
  State<GroupMembersList> createState() => _GroupMembersListState();
}

class _GroupMembersListState extends State<GroupMembersList> {
  GroupDetails? _g;
  String? _problem;
  bool _read = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final g = await widget.network.groupDetails(widget.chatId);
      if (!mounted) return;
      setState(() {
        _g = g;
        _read = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _problem = '$e'.replaceFirst(RegExp(r'^(Bad state|Exception): '), '');
        _read = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final side = DrawerHead.gutter(t) - t.space(2);
    Widget said(String words) => Padding(
          padding: EdgeInsets.all(t.space(6)),
          child: Text(words, textAlign: TextAlign.center, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
        );
    if (!_read) {
      return SkeletonPeople(label: 'Loading members…'.t, most: 6, face: 34, second: false, shrink: true, padding: EdgeInsets.symmetric(horizontal: side + t.space(2), vertical: t.space(4)));
    }
    final g = _g;
    if (_problem != null) return said(_problem!);
    if (g == null) return said('Couldn\'t read who is in this group.'.t);
    final groups = groupMemberGroups(g.people);
    final total = g.memberCount;
    return ListView(
      key: const ValueKey('group-members-list'),
      shrinkWrap: true,
      padding: EdgeInsetsDirectional.fromSTEB(side, t.space(3), side, t.space(4)),
      children: [
        for (final group in groups) ...[
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(2), t.space(2), 0),
            // "Admins — 2", as the circles' list heads each group.
            child: DrawerHeading('${group.title.t} — ${group.people.length}'),
          ),
          for (final p in group.people)
            GroupMemberRow(
              key: ValueKey('group-member-${p.id}'),
              network: widget.network,
              person: p,
              onPress: () {
                Navigator.of(context).pop();
                showGroupDrawer(context, widget.network, widget.chatId);
              },
            ),
          SizedBox(height: t.space(3)),
        ],
        if (total != null)
          Padding(
            key: const ValueKey('group-members-shown'),
            padding: EdgeInsetsDirectional.fromSTEB(t.space(2), 0, t.space(2), 0),
            child: Text(
              'Showing {shown} of {total} members'.tf({'shown': g.people.length, 'total': total}),
              style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
            ),
          ),
      ],
    );
  }
}

/// Someone in the group: their face, their name with "You" after one's own, and their number where the network
/// shares it.
class GroupMemberRow extends StatelessWidget {
  const GroupMemberRow({super.key, required this.network, required this.person, required this.onPress});
  final InboxNetwork network;
  final GroupPerson person;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = person;
    return GlacierPressable(
      onPressed: onPress,
      semanticLabel: [p.name, if (p.me) 'You'.t, if (p.owner) 'Owner'.t else if (p.admin) 'Admin'.t, if (p.number != null) p.number!].join(', '),
      builder: (context, state) => Container(
        decoration: BoxDecoration(
          color: state.hovered || state.pressed ? t.color('app-paper-3') : null,
          borderRadius: BorderRadius.circular(t.radius('md')),
        ),
        padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: t.space(2) - 2),
        child: Row(children: [
          Avatar(people: [Person(address: '${network.id}:${p.id}', name: p.name)], size: 34, presence: false),
          SizedBox(width: t.space(3)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Flexible(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink')))),
                if (p.me) ...[SizedBox(width: t.space(1) + 2), Text('You'.t, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))],
              ]),
              if (p.number != null)
                Text(p.number!, maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
            ]),
          ),
        ]),
      ),
    );
  }
}
