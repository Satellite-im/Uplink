import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../voice/space_groups.dart';
import '../voice/voice.dart';
import 'common.dart';
import '../l10n/words.dart';

/// The Spaces tab's groups (Matt, 2026-11-16: "add grouping options to spaces so we can group all of a servers spaces
/// under one group and show members that are in a space proxied from discord"): spaces in no group first, then each
/// group the person made under its heading (lib/voice/space_groups.dart). Discord servers are in the rail as workspaces
/// of their own, through the Discord plugin (Matt, 2026-12-10: "remove the discord server voice bot in favor of not
/// having voice and just relying on the discord plugin for everything").

/// A group's heading in the Spaces tab: one the person made.
@immutable
class SpaceGroupHeading {
  const SpaceGroupHeading({required this.id, required this.name, required this.count});
  final String id;
  final String name;

  /// How many spaces are in it.
  final int count;
}

/// What the Spaces tab lists, in order: [VoiceChannel]s and [SpaceGroupHeading]s.
List<Object> spaceRows(List<VoiceChannel> voices) {
  final groups = SpaceGroups.instance;
  final known = {for (final g in groups.groups) g.id};
  final out = <Object>[for (final c in voices) if (!known.contains(groups.groupOf(c.seed))) c];
  for (final g in groups.groups) {
    final inIt = [for (final c in voices) if (groups.groupOf(c.seed) == g.id) c];
    out.add(SpaceGroupHeading(id: g.id, name: g.name, count: inIt.length));
    if (!groups.folded(g.id)) out.addAll(inIt);
  }
  return out;
}

/// A group's heading: its name and count, a chevron that folds it, and its menu.
class SpaceGroupRow extends StatelessWidget {
  const SpaceGroupRow({super.key, required this.heading});
  final SpaceGroupHeading heading;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final groups = SpaceGroups.instance;
    final folded = groups.folded(heading.id);
    void menu() => _groupMenu(context, heading);
    return GlacierPressable(
      onPressed: () => groups.fold(heading.id, !folded),
      // Its menu from the heading itself, held or pressed with a mouse's other button, as well as from its dots.
      onLongPress: menu,
      semanticLabel: '${heading.name}, ${heading.count} ${heading.count == 1 ? 'space' : 'spaces'}, ${folded ? 'folded' : 'open'}',
      builder: (context, state) => Padding(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(4), t.space(2), t.space(1)),
        child: Row(children: [
          AnimatedRotation(turns: folded ? -0.25 : 0, duration: const Duration(milliseconds: 160), child: AppIcon(Lucide.chevronDown, size: 16, color: t.color('app-ink-3'))),
          SizedBox(width: t.space(2)),
          Flexible(
            child: Text(
              heading.name.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: pageText(t, t.fontSize('xs'), weight: 'bold', color: t.color('app-ink-2'), tracking: 0.6),
            ),
          ),
          SizedBox(width: t.space(2)),
          Text(
            '${heading.count}',
            style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
          ),
          const Spacer(),
          IconTap(icon: Lucide.ellipsis, label: '${heading.name} options', size: 18, onPressed: menu),
        ]),
      ),
    );
  }
}

/// The menu of a group the person made: rename it, or delete it.
void _groupMenu(BuildContext context, SpaceGroupHeading heading) {
  showChoices(context, title: heading.name, choices: [
    Choice('Rename group', Lucide.pencil, () => askGroupName(context, title: 'Rename group', initial: heading.name, then: (name) => SpaceGroups.instance.rename(heading.id, name))),
    Choice('Delete group', Lucide.trash2, () => SpaceGroups.instance.delete(heading.id), danger: true),
  ]);
}

/// Asks for a group's name, then gives it to [then].
void askGroupName(BuildContext context, {required String title, String initial = '', required void Function(String name) then}) {
  push(context, (_) => _GroupNamePage(title: title, initial: initial, then: then));
}

/// The page [askGroupName] opens: one field for the name.
class _GroupNamePage extends StatefulWidget {
  const _GroupNamePage({required this.title, required this.initial, required this.then});
  final String title;
  final String initial;
  final void Function(String name) then;

  @override
  State<_GroupNamePage> createState() => _GroupNamePageState();
}

class _GroupNamePageState extends State<_GroupNamePage> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    if (_name.text.trim().isEmpty) return;
    widget.then(_name.text.trim());
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GhostPage(
      title: widget.title,
      body: ListView(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(8)),
        children: [
          PaneSection(title: 'Name', children: [
            SettingRowBox(
              child: GlacierInput(controller: _name, placeholder: 'Group name'.t, ariaLabel: 'Group name', autoFocus: true, autoCapitalize: TextCapitalization.words, size: GlacierFieldSize.md, onSubmitted: (_) => _done()),
            ),
          ]),
          SizedBox(height: t.space(4)),
          PaneSection(title: '', children: [SettingRow(icon: AppIcon(Lucide.check, size: 18), label: 'Save', onPress: _done)]),
        ],
      ),
    );
  }
}

/// Moves [c] into one of the groups, a new one, or out of any.
void pickSpaceGroup(BuildContext context, VoiceChannel c) {
  final groups = SpaceGroups.instance;
  final now = groups.groupOf(c.seed);
  showChoices(context, title: 'Move ${c.name} to', choices: [
    for (final g in groups.groups) Choice('${g.id == now ? '✓  ' : ''}${g.name}', Lucide.folder, () => groups.move(c.seed, g.id)),
    Choice('New group…', Lucide.folderPlus, () => askGroupName(context, title: 'New group', then: (name) => groups.move(c.seed, groups.make(name)))),
    if (now != null) Choice('No group', Lucide.x, () => groups.move(c.seed, null)),
  ]);
}
