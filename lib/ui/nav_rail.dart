/// The rail (NavStyle.rail; Matt, 2026-11-19: "a navigation rail version of the app. It should include the circles
/// icons like discord and slack does for the different spaces"): a column down the window's left on every page.
/// Home at its head (the conversations), then each circle as its face, as Discord's servers and Slack's workspaces
/// are, ringed in their own colour for the one open and dotted for one with something unread, and a way to start or join
/// one; the app's own places at its foot, the pill's rings with their counts and their menus, all but Archive (Matt,
/// 2026-12-04: "remove archived from the navigation rail"), which is a row at the foot of Messages. lib/ui/shell.dart
/// puts it at the window's left and answers it.
library;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/lucide_more.dart';
import '../circles/circles.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_kit.dart' show settingsHue;
import '../inbox/inbox.dart' show InboxNetwork;
import '../inbox/workspaces.dart';
import 'circles/circle_face.dart';
import 'dialup/dialup.dart';
import 'nav_bar.dart';
import 'profile_bubble.dart';
import 'workspace/workspace_screen.dart' show WorkspaceFace, workspaceInk;

/// The rail's column itself; what a press on any of it does is the shell's, handed in.
class NavRail extends StatelessWidget {
  const NavRail({
    super.key,
    required this.circles,
    required this.openCircle,
    required this.home,
    required this.items,
    required this.active,
    required this.onSelect,
    required this.onCircle,
    required this.onCircleMenu,
    required this.onAddCircle,
    this.onFeedback,
    this.onProfile,
    this.workspaces = const [],
    this.openWorkspace,
    this.onWorkspace,
    this.onWorkspaceMenu,
  });

  /// The networks' workspaces (Slack's; lib/inbox/workspaces.dart), each a face after the circles (Matt, 2026-12-08:
  /// "make it so slack workspaces show on the navigation rail"), with how many of its chats are unread and how many
  /// of those name this account.
  final List<RailWorkspace> workspaces;

  /// The key of the workspace open ("slack:T0123"), or null.
  final String? openWorkspace;
  final ValueChanged<RailWorkspace>? onWorkspace;
  final ValueChanged<RailWorkspace>? onWorkspaceMenu;

  /// The circles, in the order the list has them.
  final List<Circle> circles;

  /// The seed of the circle open, or null.
  final String? openCircle;

  /// The ring at its head: Home, the conversations.
  final NavItem home;

  /// The rings at its foot.
  final List<NavItem> items;

  /// The ring shown now ('messages' for Home); none while a circle is open.
  final String active;
  final ValueChanged<String> onSelect;
  final ValueChanged<Circle> onCircle;
  final ValueChanged<Circle> onCircleMenu;
  final VoidCallback onAddCircle;

  /// Share feedback, as a ring just above Settings (Matt, 2026-11-20: "on mobile move the share feedback button just
  /// above the settings cog in the navigation rail"); none where it is somewhere else (the Mac's title strip).
  final VoidCallback? onFeedback;

  /// Opens the whole profile, from the card of the profile bubble just above Settings (lib/ui/profile_bubble.dart; Matt,
  /// 2026-11-25); no bubble where there is no profile to show (a computer that only follows its phone).
  final VoidCallback? onProfile;

  /// How wide it is: a ring and room round it.
  static double width(Tokens t) => t.len('app-rail-ring') + t.space(3) * 2;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pad = MediaQuery.paddingOf(context);
    final gap = t.space(2);
    // No word under a ring (Matt, 2026-12-04: "remove the labels under navigation rail items, instead show tooltips when
    // hovered"; they had been there since GMFB-131): each ring's name is its tip, beside it (NavRing's HoverTip, as a
    // circle's face and the profile bubble have theirs).
    final rule = Container(width: t.len('app-rail-ring') * 0.6, height: t.len('app-line'), margin: EdgeInsets.symmetric(vertical: gap), color: t.color('app-rule'));
    return Semantics(
      container: true,
      label: 'Navigation',
      explicitChildNodes: true,
      child: ColoredBox(
        // The window's own face under the bevelled chrome, as every strip of buttons stands on there.
        color: isBevelChrome(t) ? DialupColors.of(t).chrome : t.color('glacier-bg'),
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: pad.left, top: pad.top + t.space(3), bottom: pad.bottom + t.space(3)),
          child: Column(children: [
            NavRing(key: const ValueKey('rail-home'), item: home, shown: active == home.id, onPressed: () => onSelect(home.id)),
            rule,
            Expanded(
              child: ListView(
                key: const PageStorageKey('rail-circles'),
                padding: EdgeInsets.zero,
                children: [
                  for (final c in circles)
                    Padding(
                      // Each a little apart: the halo's room round each face is most of the gap already.
                      padding: EdgeInsets.only(bottom: t.space(1)),
                      child: _CircleRing(key: ValueKey('rail-circle-${c.seed}'), circle: c, open: c.seed == openCircle, onPress: () => onCircle(c), onMenu: () => onCircleMenu(c)),
                    ),
                  for (final w in workspaces)
                    Padding(
                      padding: EdgeInsets.only(bottom: t.space(1)),
                      child: _WorkspaceRing(
                        key: ValueKey('rail-workspace-${w.workspace.key}'),
                        rail: w,
                        open: w.workspace.key == openWorkspace,
                        onPress: () => onWorkspace?.call(w),
                        onMenu: () => onWorkspaceMenu?.call(w),
                      ),
                    ),
                  Center(
                    child: NavRing(key: const ValueKey('rail-add-circle'), item: _addCircle, shown: false, onPressed: onAddCircle),
                  ),
                ],
              ),
            ),
            rule,
            Column(mainAxisSize: MainAxisSize.min, spacing: gap, children: [
              for (final item in items) ...[
                if (item.id == 'settings' && onFeedback != null) NavRing(key: const ValueKey('share-feedback'), item: _feedback, shown: false, onPressed: onFeedback!),
                if (item.id == 'settings' && onProfile != null) ProfileBubble(key: const ValueKey('rail-profile'), onOpenProfile: onProfile!),
                NavRing(key: ValueKey('rail-${item.id}'), item: item, shown: item.id == active, onPressed: () => onSelect(item.id)),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}

const _addCircle = NavItem(id: 'add-circle', icon: LucideMore.circlePlus, label: 'New or join a circle', short: 'New circle');
const _feedback = NavItem(id: 'feedback', icon: LucideMore.messageSquareWarning, label: 'Share feedback', short: 'Feedback');

/// A circle in the rail: its face, ringed in its own colour (Matt, 2026-11-20: "the hover and click indicator on the
/// rail is too similar to discords, tweak it a bit to make it our own"). Not Discord's bar at the rail's edge: a halo
/// round the face itself, a little apart from it, in the circle's colour. Under the pointer the face lifts and a faint
/// halo comes; the circle open has it whole, an orbit round its face; one with something unread wears a dot at its
/// shoulder; and a red count where someone mentioned you.
class _CircleRing extends StatelessWidget {
  const _CircleRing({super.key, required this.circle, required this.open, required this.onPress, required this.onMenu});
  final Circle circle;
  final bool open;
  final VoidCallback onPress;
  final VoidCallback onMenu;

  /// The gap between the face and its halo, and the halo's width.
  static const gap = 3.0, halo = 2.0;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ring = t.len('app-rail-ring');
    final circles = Circles.instance;
    final unread = circles.unread(circle);
    final mentions = circles.mentions(circle);
    final fast = t.duration('glacier-duration-fast');
    final ease = t.curve('glacier-ease-out');
    // Under the bevelled chrome (Dial-Up, Runestone; Matt, 2026-11-27: "make sure all parts of the app are themed
    // including the circles in the navigation rail"): a square push button with the circle's face on it, as the
    // rail's own rings are there (lib/ui/nav_bar.dart), held in while it is the one open, its count a small square.
    if (isBevelChrome(t)) {
      final c = DialupColors.of(t);
      final n = mentions > 0 ? mentions : (open ? 0 : unread);
      final tab = RetroButton(
        onPressed: onPress,
        onLongPress: onMenu,
        semanticLabel: '${circle.name}${unread > 0 ? ', $unread unread' : ''}${open ? ', open' : ''}',
        toggled: open,
        face: open && !c.night ? c.lo : null,
        faceHeight: ring,
        minFaceWidth: ring,
        padding: EdgeInsets.zero,
        child: CircleFace.of(circle, size: ring * 0.62, ringed: false),
      );
      return HoverTip(
        message: circle.name,
        beside: true,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onSecondaryTapUp: (_) => onMenu(),
          child: SizedBox(
            width: NavRail.width(t),
            child: Center(
              child: n <= 0
                  ? tab
                  : Stack(clipBehavior: Clip.none, children: [
                      tab,
                      PositionedDirectional(end: -2, top: -2, child: IgnorePointer(child: ExcludeSemantics(child: DialupCount(key: ValueKey(mentions > 0 ? 'rail-mentions-${circle.seed}' : 'rail-unread-${circle.seed}'), count: n)))),
                    ]),
            ),
          ),
        ),
      );
    }
    return HoverTip(
      message: circle.name,
      beside: true,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapUp: (_) => onMenu(),
        onLongPress: onMenu,
        child: GlacierPressable(
          onPressed: onPress,
          semanticLabel: '${circle.name}${unread > 0 ? ', $unread unread' : ''}${open ? ', open' : ''}',
          builder: (context, state) {
            final lit = open || state.hovered;
            return SizedBox(
              width: NavRail.width(t),
              height: ring + (gap + halo) * 2,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                // The halo, in the circle's own colour: whole round the one open, faint under the pointer.
                GlacierScope(
                  attrs: {'hue': circle.hue},
                  child: Builder(builder: (context) {
                    final hue = settingsHue(context.tokens);
                    return AnimatedContainer(
                      key: ValueKey('rail-halo-${circle.seed}'),
                      duration: fast,
                      curve: ease,
                      width: ring + (gap + halo) * 2,
                      height: ring + (gap + halo) * 2,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: hue.withValues(alpha: open ? 1 : (state.hovered ? 0.35 : 0)), width: halo),
                      ),
                    );
                  }),
                ),
                GlacierFocusRing(
                  visible: state.focused,
                  offset: gap + halo + 2,
                  color: t.color('app-ink'),
                  child: AnimatedScale(
                    scale: state.pressed ? 0.94 : (lit && !open ? 1.05 : 1),
                    duration: fast,
                    curve: ease,
                    // No line round a circle's face (Matt, 2026-12-04: "don't show the hairline border on the space
                    // icons"); its picture is its edge, its hue's halo marking the one open.
                    child: CircleFace.of(circle, size: ring, selected: open, ringed: false),
                  ),
                ),
                // How many are unread there, in a badge as the rings' counts are (GMFB-17, Matt: "the message bubble
                // icon in the sidebar should show the count in a unread badge same with circles"); red where someone
                // mentioned you, and then it is the mentions it counts.
                if (mentions > 0 || (unread > 0 && !open))
                  PositionedDirectional(
                    end: t.space(3) - 6,
                    bottom: 0,
                    child: ExcludeSemantics(
                      child: Container(
                        key: ValueKey(mentions > 0 ? 'rail-mentions-${circle.seed}' : 'rail-unread-${circle.seed}'),
                        constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: mentions > 0 ? t.danger : t.color('app-ink'), borderRadius: BorderRadius.circular(11), border: Border.all(color: t.color('glacier-bg'), width: 2)),
                        child: Text(
                          () {
                            final n = mentions > 0 ? mentions : unread;
                            return n > 99 ? '99+' : '$n';
                          }(),
                          style: t.textAt(12, weight: 'bold', height: 1.15, color: mentions > 0 ? const Color(0xFFFFFFFF) : t.color('app-paper')),
                        ),
                      ),
                    ),
                  ),
              ]),
            );
          },
        ),
      ),
    );
  }
}

/// A workspace as the rail has it: the network it is on, the workspace, and its counts.
@immutable
class RailWorkspace {
  const RailWorkspace({required this.network, required this.workspace, this.unread = 0, this.mentions = 0});
  final InboxNetwork network;
  final InboxWorkspace workspace;
  final int unread;
  final int mentions;
}

/// A workspace in the rail: its face (a rounded square, as Slack draws one, where a circle's is round), with the
/// network's mark at its corner, a halo round it while it is open as a circle's has, and its count: red for those that
/// name this account, else how many chats are unread.
class _WorkspaceRing extends StatelessWidget {
  const _WorkspaceRing({super.key, required this.rail, required this.open, required this.onPress, required this.onMenu});
  final RailWorkspace rail;
  final bool open;
  final VoidCallback onPress;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ring = t.len('app-rail-ring');
    final ws = rail.workspace;
    final unread = rail.unread, mentions = rail.mentions;
    final fast = t.duration('glacier-duration-fast');
    final ease = t.curve('glacier-ease-out');
    const gap = _CircleRing.gap, halo = _CircleRing.halo;
    final label = '${ws.name}, ${rail.network.name}${unread > 0 ? ', $unread unread' : ''}${open ? ', open' : ''}';
    if (isBevelChrome(t)) {
      final n = mentions > 0 ? mentions : (open ? 0 : unread);
      final c = DialupColors.of(t);
      final tab = RetroButton(
        onPressed: onPress,
        onLongPress: onMenu,
        semanticLabel: label,
        toggled: open,
        face: open && !c.night ? c.lo : null,
        faceHeight: ring,
        minFaceWidth: ring,
        padding: EdgeInsets.zero,
        child: WorkspaceFace(workspace: ws, size: ring * 0.62),
      );
      return HoverTip(
        message: ws.name,
        beside: true,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onSecondaryTapUp: (_) => onMenu(),
          child: SizedBox(
            width: NavRail.width(t),
            child: Center(
              child: n <= 0
                  ? tab
                  : Stack(clipBehavior: Clip.none, children: [
                      tab,
                      PositionedDirectional(end: -2, top: -2, child: IgnorePointer(child: ExcludeSemantics(child: DialupCount(key: ValueKey(mentions > 0 ? 'rail-workspace-mentions-${ws.key}' : 'rail-workspace-unread-${ws.key}'), count: n)))),
                    ]),
            ),
          ),
        ),
      );
    }
    return HoverTip(
      message: ws.name,
      beside: true,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapUp: (_) => onMenu(),
        onLongPress: onMenu,
        child: GlacierPressable(
          onPressed: onPress,
          semanticLabel: label,
          builder: (context, state) {
            final lit = open || state.hovered;
            final hue = workspaceInk(t, ws.network);
            final side = ring + (gap + halo) * 2;
            return SizedBox(
              width: NavRail.width(t),
              height: side,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                AnimatedContainer(
                  key: ValueKey('rail-workspace-halo-${ws.key}'),
                  duration: fast,
                  curve: ease,
                  width: side,
                  height: side,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(side * 0.3),
                    border: Border.all(color: hue.withValues(alpha: open ? 1 : (state.hovered ? 0.35 : 0)), width: halo),
                  ),
                ),
                GlacierFocusRing(
                  visible: state.focused,
                  offset: gap + halo + 2,
                  color: t.color('app-ink'),
                  child: AnimatedScale(
                    scale: state.pressed ? 0.94 : (lit && !open ? 1.05 : 1),
                    duration: fast,
                    curve: ease,
                    child: WorkspaceFace(workspace: ws, size: ring),
                  ),
                ),
                if (mentions > 0 || (unread > 0 && !open))
                  PositionedDirectional(
                    end: t.space(3) - 6,
                    bottom: 0,
                    child: ExcludeSemantics(
                      child: Container(
                        key: ValueKey(mentions > 0 ? 'rail-workspace-mentions-${ws.key}' : 'rail-workspace-unread-${ws.key}'),
                        constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: mentions > 0 ? t.danger : t.color('app-ink'), borderRadius: BorderRadius.circular(11), border: Border.all(color: t.color('glacier-bg'), width: 2)),
                        child: Text(
                          () {
                            final n = mentions > 0 ? mentions : unread;
                            return n > 99 ? '99+' : '$n';
                          }(),
                          style: t.textAt(12, weight: 'bold', height: 1.15, color: mentions > 0 ? const Color(0xFFFFFFFF) : t.color('app-paper')),
                        ),
                      ),
                    ),
                  ),
              ]),
            );
          },
        ),
      ),
    );
  }
}
