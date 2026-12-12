import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/kit/settings_type.dart' show pageText;
import 'package:ghost_messaging/ui/circles/circle_face.dart' show CircleFace;
import 'package:ghost_messaging/ui/common.dart' show Choice, showChoices, toast;
import 'package:glacier/glacier.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/art/lucide.g.dart';

import '../admin_model.dart';
import 'admin_kit.dart';

/// Everyone in the circles looked after here, found by name or id: where each one is and as what, and kicking,
/// banning and unbanning them in one circle or every one at once. A circle keeps no list of members (holding its link
/// is being in it), so these are the people its spaces have seen, as Uplink's Members section lists them.
class PeoplePane extends StatefulWidget {
  const PeoplePane({super.key, required this.circles});
  final List<Circle> circles;

  @override
  State<PeoplePane> createState() => _PeoplePaneState();
}

class _PeoplePaneState extends State<PeoplePane> {
  String _query = '';
  String? _chosen;
  bool _bannedOnly = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final everyone = peopleOf(widget.circles);
    final shown = [
      for (final p in everyone)
        if (personMatches(p, _query) && (!_bannedOnly || p.bannedFrom.isNotEmpty)) p,
    ];
    final chosen = everyone.where((p) => p.id == _chosen).firstOrNull;
    return Padding(
      padding: EdgeInsets.all(t.space(3)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 320,
            child: AdminFrame(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(3), t.space(3), t.space(2)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const AdminDisc(Lucide.users, AdminHues.people, size: 30),
                            SizedBox(width: t.space(2) + 2),
                            Expanded(
                              child: Text('People', style: pageText(t, t.fontSize('lg'), weight: 'bold')),
                            ),
                            AdminChip('${everyone.length}', hue: AdminHues.people),
                          ],
                        ),
                        SizedBox(height: t.space(3)),
                        GlacierInput(
                          key: const ValueKey('admin-people-find'),
                          leadingIcon: AppIcon(Lucide.search, size: 16),
                          placeholder: 'Find by name or id',
                          ariaLabel: 'Find someone',
                          onChange: (v) => setState(() => _query = v),
                        ),
                        SizedBox(height: t.space(2)),
                        GlacierSegmentedControl(
                          key: const ValueKey('admin-people-filter'),
                          fullWidth: true,
                          size: GlacierSegmentedSize.sm,
                          value: _bannedOnly ? 'banned' : 'all',
                          onValueChange: (v) => setState(() => _bannedOnly = v == 'banned'),
                          options: const [
                            GlacierSegmentedOption(value: 'all', label: Text('Everyone')),
                            GlacierSegmentedOption(value: 'banned', label: Text('Banned')),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: shown.isEmpty
                        ? Padding(
                            padding: EdgeInsets.all(t.space(3)),
                            child: AdminNote(
                              _query.isEmpty
                                  ? (_bannedOnly ? 'Nobody is banned from your circles.' : 'Nobody has been seen in your circles yet.')
                                  : 'No one matches "$_query".',
                            ),
                          )
                        : ListView(
                            key: const ValueKey('admin-people-list'),
                            padding: EdgeInsets.only(bottom: t.space(6)),
                            children: [for (final p in shown) _PersonRow(person: p, chosen: p.id == _chosen, onPressed: () => setState(() => _chosen = p.id))],
                          ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(width: t.space(3)),
          Expanded(
            child: chosen == null
                ? const AdminEmpty('Choose someone to see the circles they are in, their roles there, and to kick or ban them.', icon: Lucide.users)
                : _PersonDetail(key: ValueKey('admin-person-${chosen.id}'), person: chosen),
          ),
        ],
      ),
    );
  }
}

/// A person's initial in a square, its hairline coloured by their id, as a stand-in for their picture; a green tick on
/// its corner while they are here.
class PersonDot extends StatelessWidget {
  const PersonDot({super.key, required this.id, required this.name, this.size = 34, this.here = false});
  final String id, name;
  final double size;
  final bool here;

  static const _hues = [Color(0xFF8FC1E3), Color(0xFF7FD8C4), Color(0xFFC9A6F5), Color(0xFFF2A07B), Color(0xFF9FD3F0), Color(0xFFE9CF86), Color(0xFFF0A3CF)];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hue = _hues[id.codeUnits.fold(0, (n, c) => n + c) % _hues.length];
    final letter = name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: hue.withValues(alpha: 0.1),
              border: Border.all(color: hue.withValues(alpha: 0.5), width: t.len('glacier-hairline')),
            ),
            child: Text(
              letter,
              style: pageText(t, size * 0.46, weight: 'bold', color: hue, mono: true),
            ),
          ),
          if (here)
            PositionedDirectional(
              end: -1,
              bottom: -1,
              child: Container(
                width: size * 0.3,
                height: size * 0.3,
                decoration: BoxDecoration(
                  color: AdminHues.online,
                  border: Border.all(color: t.color('glacier-bg'), width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person, required this.chosen, required this.onPressed});
  final AdminPerson person;
  final bool chosen;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = person;
    final where = [for (final m in p.memberships) m.circle.name];
    return GlacierPressable(
      key: ValueKey('admin-person-row-${p.id}'),
      onPressed: onPressed,
      semanticLabel: p.name,
      builder: (context, state) => Container(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(4) - 2, t.space(2) - 1, t.space(3), t.space(2) - 1),
        decoration: BoxDecoration(
          color: chosen ? AdminHues.people.withValues(alpha: 0.1) : (state.hovered ? t.color('glacier-hover') : null),
          border: BorderDirectional(
            start: BorderSide(color: chosen ? AdminHues.people : const Color(0x00000000), width: 2),
            bottom: BorderSide(color: t.color('glacier-border-subtle'), width: t.len('glacier-hairline')),
          ),
        ),
        child: Row(
          children: [
            PersonDot(id: p.id, name: p.name, size: 28, here: p.here),
            SizedBox(width: t.space(2) + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: pageText(t, t.fontSize('sm'), weight: 'semibold'),
                  ),
                  Text(
                    where.isEmpty ? 'Not in any of your circles' : where.join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
                  ),
                ],
              ),
            ),
            if (p.bannedFrom.isNotEmpty) const AdminChip('Banned', hue: AdminHues.danger),
          ],
        ),
      ),
    );
  }
}

class _PersonDetail extends StatefulWidget {
  const _PersonDetail({super.key, required this.person});
  final AdminPerson person;

  @override
  State<_PersonDetail> createState() => _PersonDetailState();
}

class _PersonDetailState extends State<_PersonDetail> {
  bool _busy = false;

  Future<void> _act(Future<bool> Function() go, String done, String failed) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ok = await go();
      if (mounted) toast(context, ok ? done : failed, tone: ok ? GlacierToastTone.neutral : GlacierToastTone.danger);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _sure(String title, String action, VoidCallback go) =>
      unawaited(showChoices(context, title: title, choices: [Choice(action, Lucide.ban, go, danger: true)]));

  void _kick(Circle c) {
    final p = widget.person;
    _sure(
      'Kick ${p.name} out of ${c.name}? They can come back if invited again.',
      'Kick',
      () => _act(() => Circles.instance.kickMember(c, p.id), 'Kicked out of ${c.name}', 'Couldn\'t kick them out of ${c.name}'),
    );
  }

  void _ban(Circle c) {
    final p = widget.person;
    _sure(
      'Ban ${p.name} from ${c.name}? They are kept out, the circle gets a new key, and nobody there hears them.',
      'Ban',
      () => _act(() => Circles.instance.removeMember(c, p.id), 'Banned from ${c.name}', 'Couldn\'t ban them from ${c.name}'),
    );
  }

  void _unban(Circle c) {
    final p = widget.person;
    unawaited(_act(() => Circles.instance.removeMember(c, p.id, back: true), 'Unbanned from ${c.name}', 'Couldn\'t unban them from ${c.name}'));
  }

  void _banEverywhere() {
    final p = widget.person;
    final from = p.bannable;
    _sure(
      'Ban ${p.name} from all ${from.length} of your circles they are in?',
      'Ban from ${from.length} circles',
      () => _act(
        () async {
          var all = true;
          for (final c in from) {
            all = await Circles.instance.removeMember(c, p.id) && all;
          }
          return all;
        },
        'Banned from ${from.length} circles',
        'Couldn\'t ban them from every circle',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = widget.person;
    final bannable = p.bannable;
    final banOnly = [
      for (final c in p.bannedFrom)
        if (!p.memberships.any((m) => m.circle == c)) c,
    ];
    final rows = p.memberships.length + banOnly.length;
    Widget role(String words) => SizedBox(
      width: 110,
      child: Text(
        words,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-2')),
      ),
    );
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        AdminPlaceHead(
          icon: Lucide.users,
          hue: AdminHues.people,
          lead: PersonDot(id: p.id, name: p.name, size: 30, here: p.here),
          title: p.name,
          hint:
              '${p.here ? 'Here now' : 'Not here now'} · in ${p.memberships.length} of your circles${p.bannedFrom.isEmpty ? '' : ', banned from ${p.bannedFrom.length}'}',
          end: bannable.length > 1
              ? AdminButton(
                  key: const ValueKey('admin-ban-everywhere'),
                  label: 'Ban from all',
                  icon: Lucide.ban,
                  hue: AdminHues.danger,
                  onPressed: _busy ? null : _banEverywhere,
                )
              : null,
        ),
        AdminCard(
          padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2)),
          child: Row(
            children: [
              Text('ID', style: adminCaption(t)),
              SizedBox(width: t.space(3)),
              Expanded(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    p.id,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: pageText(t, t.fontSize('xs'), mono: true, color: t.color('app-ink-2')),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: t.space(3)),
        AdminPanel(
          title: 'Circles',
          end: Text('$rows'),
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, m) in p.memberships.indexed)
                _Line(
                  key: ValueKey('admin-person-in-${m.circle.seed}'),
                  last: i == rows - 1,
                  children: [
                    CircleFace.of(m.circle, size: 22, ringed: false),
                    SizedBox(width: t.space(2)),
                    Expanded(
                      child: Text(
                        m.circle.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pageText(t, t.fontSize('sm'), weight: 'semibold'),
                      ),
                    ),
                    role(m.person.owner ? 'Owner' : (m.person.admin ? 'Admin' : (m.person.roleName ?? 'Member'))),
                    SizedBox(
                      width: 72,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: p.bannedFrom.contains(m.circle)
                            ? const AdminChip('Banned', hue: AdminHues.danger)
                            : (m.person.here ? const AdminChip('Here', hue: AdminHues.online) : const SizedBox.shrink()),
                      ),
                    ),
                    SizedBox(
                      width: 176,
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: p.mayRemoveFrom(m.circle) && !p.bannedFrom.contains(m.circle)
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AdminButton(
                                    key: ValueKey('admin-kick-${m.circle.seed}'),
                                    label: 'Kick',
                                    icon: Lucide.userMinus,
                                    hue: AdminHues.danger,
                                    onPressed: _busy ? null : () => _kick(m.circle),
                                  ),
                                  SizedBox(width: t.space(2)),
                                  AdminButton(
                                    key: ValueKey('admin-ban-${m.circle.seed}'),
                                    label: 'Ban',
                                    icon: Lucide.ban,
                                    hue: AdminHues.danger,
                                    filled: true,
                                    onPressed: _busy ? null : () => _ban(m.circle),
                                  ),
                                ],
                              )
                            : (p.bannedFrom.contains(m.circle) && Circles.instance.canEdit(m.circle)
                                  ? AdminButton(
                                      key: ValueKey('admin-unban-${m.circle.seed}'),
                                      label: 'Unban',
                                      icon: Lucide.userCheck,
                                      onPressed: _busy ? null : () => _unban(m.circle),
                                    )
                                  : Text(
                                      m.person.owner ? 'Owner: can\'t be put out' : 'Your role can\'t put them out',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
                                    )),
                      ),
                    ),
                  ],
                ),
              for (final (i, c) in banOnly.indexed)
                _Line(
                  key: ValueKey('admin-person-banned-${c.seed}'),
                  last: p.memberships.length + i == rows - 1,
                  children: [
                    CircleFace.of(c, size: 22, ringed: false),
                    SizedBox(width: t.space(2)),
                    Expanded(
                      child: Text(
                        c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pageText(t, t.fontSize('sm'), weight: 'semibold'),
                      ),
                    ),
                    role('Was a member'),
                    const SizedBox(
                      width: 72,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: AdminChip('Banned', hue: AdminHues.danger),
                      ),
                    ),
                    SizedBox(
                      width: 176,
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Circles.instance.canEdit(c)
                            ? AdminButton(
                                key: ValueKey('admin-unban-${c.seed}'),
                                label: 'Unban',
                                icon: Lucide.userCheck,
                                onPressed: _busy ? null : () => _unban(c),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A row of a panel's table: a hairline under it unless it is the last.
class _Line extends StatelessWidget {
  const _Line({super.key, required this.children, this.last = false});
  final List<Widget> children;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      constraints: BoxConstraints(minHeight: t.len('glacier-control-height-md') + t.space(1)),
      padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1)),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(color: t.color('glacier-border-subtle'), width: t.len('glacier-hairline')),
              ),
      ),
      child: Row(children: children),
    );
  }
}
