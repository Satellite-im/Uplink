import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/kit/settings_type.dart' show pageText;
import 'package:ghost_messaging/ui/circles/circle_face.dart' show CircleFace, spaceKindIcon, spaceKindTitle;
import 'package:ghost_messaging/ui/circles/new_circle.dart' show circlePeople;
import 'package:ghost_messaging/voice/voice.dart' show VoiceChannel;
import 'package:glacier/glacier.dart';

import '../admin_model.dart';
import '../sdk_spaces.dart';
import 'admin_home.dart';
import 'admin_kit.dart';
import 'blueprint.dart';
import 'people_pane.dart' show PersonDot;

/// Everything looked after here on one screen, as bluebulls' dashboard puts a market on one: a strip of figures, the
/// circles and the spaces as tables a row each, and beside them who is here now and who is banned. A row opens what
/// it names.
class OverviewPane extends StatelessWidget {
  const OverviewPane({super.key, required this.circles, required this.spaces, required this.onChoose});
  final List<Circle> circles;
  final List<VoiceChannel> spaces;
  final ValueChanged<AdminPlace> onChoose;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final people = peopleOf(circles);
    final here = [for (final p in people) if (p.here) p];
    final banned = [for (final p in people) if (p.bannedFrom.isNotEmpty) p];
    final bans = circles.fold(0, (n, c) => n + c.manifest.removed.length);
    final sdk = SdkSpaces.instance.all;
    final spaceCount = circles.fold(0, (n, c) => n + c.spaces.length) + spaces.length + sdk.length;
    final gap = t.space(3);
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth > 960;
      final main = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _CirclesTable(circles: circles, onChoose: onChoose),
        SizedBox(height: gap),
        _SpacesTable(circles: circles, spaces: spaces, sdk: sdk, onChoose: onChoose),
      ]);
      final side = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _PeopleList(key: const ValueKey('admin-here-now'), title: 'Here now', people: here, empty: 'Nobody from your circles is here just now.', onChoose: onChoose),
        SizedBox(height: gap),
        _PeopleList(key: const ValueKey('admin-banned-list'), title: 'Banned', people: banned, empty: 'Nobody is banned from your circles.', banned: true, onChoose: onChoose),
      ]);
      return ListView(
        key: const ValueKey('admin-overview'),
        padding: EdgeInsets.all(t.space(3)),
        children: [
          const AdminPlaceHead(icon: Lucide.layoutGrid, hue: AdminHues.overview, title: 'Overview', hint: 'The circles and spaces you look after, and who is in them. Every change is signed with your account\'s keys.'),
          AdminCard(
            padding: EdgeInsets.zero,
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, s) in [
                  AdminStat(key: const ValueKey('admin-stat-circles'), icon: Lucide.circle, hue: AdminHues.circle, value: '${circles.length}', label: circles.length == 1 ? 'circle' : 'circles'),
                  AdminStat(key: const ValueKey('admin-stat-spaces'), icon: Lucide.hash, hue: AdminHues.space, value: '$spaceCount', label: spaceCount == 1 ? 'space' : 'spaces', note: sdk.isEmpty ? null : '${sdk.length} SDK'),
                  AdminStat(key: const ValueKey('admin-stat-people'), icon: Lucide.users, hue: AdminHues.people, value: '${people.length}', label: 'people'),
                  AdminStat(key: const ValueKey('admin-stat-here'), icon: Lucide.activity, hue: AdminHues.online, value: '${here.length}', label: 'here now'),
                  AdminStat(key: const ValueKey('admin-stat-banned'), icon: Lucide.ban, hue: AdminHues.danger, value: '$bans', label: 'banned'),
                ].indexed) ...[
                  if (i > 0) Container(width: t.len('glacier-hairline'), color: t.color('glacier-border-subtle')),
                  Expanded(child: s),
                ],
              ]),
            ),
          ),
          SizedBox(height: gap),
          if (wide)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 13, child: main), SizedBox(width: gap), Expanded(flex: 6, child: side)])
          else ...[main, SizedBox(height: gap), side],
        ],
      );
    });
  }
}

/// A table's row: pressable, a hairline under it, lit under the pointer.
class AdminRow extends StatelessWidget {
  const AdminRow({super.key, required this.child, this.onPressed, this.semanticLabel, this.last = false, this.dashed = false});
  final Widget child;
  final VoidCallback? onPressed;
  final String? semanticLabel;
  final bool last, dashed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget row(bool hovered) => Container(
          constraints: BoxConstraints(minHeight: t.len('glacier-control-height-md')),
          padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1) + 1),
          decoration: BoxDecoration(
            color: hovered ? t.color('glacier-hover') : null,
            border: last ? null : Border(bottom: BorderSide(color: t.color('glacier-border-subtle'), width: t.len('glacier-hairline'))),
          ),
          alignment: AlignmentDirectional.centerStart,
          child: child,
        );
    if (onPressed == null) return row(false);
    return GlacierPressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      builder: (context, state) => GlacierFocusRing(visible: state.focused, radius: 0, child: row(state.hovered)),
    );
  }
}

/// A table's columns: a caption over each, the first taking what is left.
class _Columns extends StatelessWidget {
  const _Columns(this.cells, this.widths);
  final List<Widget> cells;
  final List<double> widths;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: cells.first),
        for (var i = 1; i < cells.length; i++) SizedBox(width: widths[i - 1], child: cells[i]),
      ]);
}

Widget _figure(Tokens t, int n, {Color? lit}) => Directionality(
      textDirection: TextDirection.ltr,
      child: Text('$n', textAlign: TextAlign.end, style: adminFigures(t, color: n > 0 && lit != null ? lit : (n > 0 ? t.color('app-ink') : t.color('app-ink-3')))),
    );

Widget _caption(Tokens t, String words, {bool end = false}) => Text(words.toUpperCase(), textAlign: end ? TextAlign.end : TextAlign.start, maxLines: 1, style: adminCaption(t));

class _CirclesTable extends StatelessWidget {
  const _CirclesTable({required this.circles, required this.onChoose});
  final List<Circle> circles;
  final ValueChanged<AdminPlace> onChoose;

  static const _widths = [72.0, 64.0, 64.0, 56.0, 64.0, 52.0];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final me = myId();
    return AdminPanel(
      title: 'Circles',
      end: Text('${circles.length}'),
      padding: EdgeInsets.zero,
      child: circles.isEmpty
          ? Padding(padding: EdgeInsets.all(t.space(3)), child: const AdminNote('You don\'t own or help run any circle yet. Make one in Uplink, or ask a circle\'s owner to make you an admin; it shows here as soon as it is.', icon: Lucide.circle))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(2), t.space(3), t.space(1)),
                child: _Columns([_caption(t, 'Name'), _caption(t, 'Role'), _caption(t, 'Spaces', end: true), _caption(t, 'People', end: true), _caption(t, 'Here', end: true), _caption(t, 'Banned', end: true), _caption(t, 'Roles', end: true)], _widths),
              ),
              for (final (i, c) in circles.indexed)
                AdminRow(
                  key: ValueKey('admin-circle-card-${c.seed}'),
                  last: i == circles.length - 1,
                  onPressed: () => onChoose((kind: AdminKind.circle, id: c.seed)),
                  semanticLabel: c.name,
                  child: _Columns([
                    Row(children: [
                      CircleFace.of(c, size: 22, ringed: false),
                      SizedBox(width: t.space(2)),
                      Expanded(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: 'semibold'))),
                    ]),
                    Align(alignment: AlignmentDirectional.centerStart, child: AdminChip(c.manifest.ownerId == me ? 'Owner' : (me != null && c.manifest.granted(me) ? 'Admin' : 'Mod'), hue: AdminHues.circle)),
                    _figure(t, c.spaces.length),
                    _figure(t, circlePeople(c).where((p) => !p.me).length),
                    _figure(t, Circles.instance.onlineIn(c), lit: AdminHues.online),
                    _figure(t, c.manifest.removed.length, lit: AdminHues.danger),
                    _figure(t, c.manifest.roles.length),
                  ], _widths),
                ),
            ]),
    );
  }
}

class _SpacesTable extends StatelessWidget {
  const _SpacesTable({required this.circles, required this.spaces, required this.sdk, required this.onChoose});
  final List<Circle> circles;
  final List<VoiceChannel> spaces;
  final List<SdkSpace> sdk;
  final ValueChanged<AdminPlace> onChoose;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget line(LucideIcon icon, Color hue, String name, String kind, String where) => Row(children: [
          AdminDisc(icon, hue, size: 22),
          SizedBox(width: t.space(2)),
          Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: 'semibold'))),
          SizedBox(width: 120, child: Text(kind, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-2')))),
          SizedBox(width: 180, child: Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), mono: true))),
        ]);
    return AdminPanel(
      title: 'Spaces',
      end: Text('${circles.fold(0, (n, c) => n + c.spaces.length) + spaces.length + sdk.length}'),
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Each circle's spaces, named with their circle: a row opens the circle.
        for (final c in circles)
          for (final s in c.spaces)
            AdminRow(
              key: ValueKey('admin-circle-space-${s.seed}'),
              onPressed: () => onChoose((kind: AdminKind.circle, id: c.seed)),
              semanticLabel: '${s.name} in ${c.name}',
              child: line(spaceKindIcon(s.kind), AdminHues.circle, s.name, spaceKindTitle(s.kind), c.name),
            ),
        for (final s in spaces)
          AdminRow(
            key: ValueKey('admin-space-card-${s.seed}'),
            onPressed: () => onChoose((kind: AdminKind.space, id: s.seed)),
            semanticLabel: s.name,
            child: line(spaceKindIcon(s.kind), AdminHues.space, s.name, spaceKindTitle(s.kind), 'yours'),
          ),
        for (final e in sdk)
          AdminRow(
            key: ValueKey('admin-sdk-card-${e.id}'),
            onPressed: () => onChoose((kind: AdminKind.sdk, id: e.id)),
            semanticLabel: e.space.name,
            child: line(Lucide.code, AdminHues.sdk, e.space.name, 'Made with the SDK', e.relay ?? 'satellite.im'),
          ),
        AdminRow(
          key: const ValueKey('admin-add-sdk-card'),
          last: true,
          onPressed: () => onChoose((kind: AdminKind.addSdk, id: '')),
          semanticLabel: 'Add a space by its link',
          child: Row(children: [
            BlueprintDashed(child: SizedBox(width: 22, height: 22, child: Center(child: AppIcon(Lucide.plus, size: 12, color: t.color('app-ink-3'))))),
            SizedBox(width: t.space(2)),
            Text('Add a space by its link', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
            SizedBox(width: t.space(2)),
            Expanded(child: Text('or make one for a website', maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))),
          ]),
        ),
      ]),
    );
  }
}

/// A short list of people beside the tables: those here now, or those banned and from where. A row opens People.
class _PeopleList extends StatelessWidget {
  const _PeopleList({super.key, required this.title, required this.people, required this.empty, required this.onChoose, this.banned = false});
  final String title, empty;
  final List<AdminPerson> people;
  final bool banned;
  final ValueChanged<AdminPlace> onChoose;

  static const _most = 8;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final shown = people.take(_most).toList();
    return AdminPanel(
      title: title,
      end: Text('${people.length}', style: banned && people.isNotEmpty ? adminCaption(t, color: AdminHues.danger) : null),
      padding: EdgeInsets.zero,
      child: people.isEmpty
          ? Padding(padding: EdgeInsets.all(t.space(3)), child: AdminNote(empty))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, p) in shown.indexed)
                AdminRow(
                  last: i == shown.length - 1 && people.length <= _most,
                  onPressed: () => onChoose((kind: AdminKind.people, id: '')),
                  semanticLabel: p.name,
                  child: Row(children: [
                    PersonDot(id: p.id, name: p.name, size: 22, here: p.here),
                    SizedBox(width: t.space(2)),
                    Expanded(child: Text(p.name.isEmpty ? 'Someone' : p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: 'medium'))),
                    SizedBox(width: t.space(2)),
                    Flexible(
                      child: Text(
                        (banned ? p.bannedFrom : [for (final m in p.memberships) if (m.person.here) m.circle]).map((c) => c.name).join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: pageText(t, t.fontSize('xs'), color: banned ? AdminHues.danger : t.color('app-ink-3')),
                      ),
                    ),
                  ]),
                ),
              if (people.length > _most)
                AdminRow(last: true, onPressed: () => onChoose((kind: AdminKind.people, id: '')), child: Text('${people.length - _most} more in People', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))),
            ]),
    );
  }
}
