/// The rail (NavStyle.rail; Matt, 2026-11-19: "a navigation rail version of the app. It should include the circles
/// icons like discord and slack does for the different spaces"): a column down the window's left on every page.
/// Home at its head (the conversations), scrolled with the rest, then each circle as its face, as Discord's servers
/// and Slack's workspaces are, ringed in their own colour for the one open and dotted for one with something unread, and a way to start or join
/// one; the app's own places at its foot, the pill's rings with their counts and their menus, all but Archive (Matt,
/// 2026-12-04: "remove archived from the navigation rail"), which is a row at the foot of Messages. lib/ui/shell.dart
/// puts it at the window's left and answers it.
///
/// The circles and workspaces are in the order the person put them, some in folders, as Discord's servers are (Matt,
/// 2026-12-10; lib/ui/rail_order.dart, and lib/ui/rail_folders.dart for the moving and the folders).
///
/// Contacts, My files, the wallet and New are under them, the plus last, scrolling with them, and your face and Settings are a panel
/// laid over the foot of the rail and the list together, as Discord's are (Matt, 2026-12-10: "also justify the +,
/// friends buttons under the circles in the same sliding part of the navigation rail, make the profile render over the
/// bottom of the sidebar like discord does ... but replace the notification bell with the settings button";
/// lib/ui/profile_bubble.dart's ProfilePanel, laid there by lib/ui/shell.dart). Where the panel is not there (the list put away), the face and
/// Settings stand at the rail's foot as they did.
library;

import 'dart:async';

import 'package:flutter/gestures.dart' show GestureMultiDragStartCallback, ImmediateMultiDragGestureRecognizer, DelayedMultiDragGestureRecognizer, MultiDragGestureRecognizer, PointerDeviceKind;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show HapticFeedback, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../art/lucide_more.dart';
import '../circles/circles.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_kit.dart' show settingsHue;
import '../inbox/inbox.dart' show InboxNetwork;
import '../inbox/workspaces.dart';
import '../l10n/words.dart';
import 'circles/circle_face.dart';
import 'circles/new_circle.dart' show CircleHuePicker, askCircleWords;
import 'common.dart' show Choice, showChoices;
import 'dialup/dialup.dart';
import 'nav_bar.dart';
import 'profile_bubble.dart';
import 'rail_order.dart';
import '../voice/channels.dart' show Voice;
import 'watched.dart';
import 'workspace/workspace_screen.dart' show WorkspaceFace, workspaceInk;

export 'rail_order.dart' show RailOrder;

part 'rail_folders.dart';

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
    this.order,
    this.foot = true,
    this.footRoom = 0,
  });

  /// Whether your face and Settings stand at the rail's foot; not where the shell lays the profile panel over it
  /// (lib/ui/profile_bubble.dart's ProfilePanel), which holds the two.
  final bool foot;

  /// How much of the rail's foot is left clear for what the shell lays over it (the profile panel): the circles scroll
  /// under it, and the last of them, and the places under them, scroll clear of it.
  final double footRoom;

  /// The places that scroll with the circles, under them: Contacts, My files and New (Matt, 2026-12-10: "justify the +,
  /// friends buttons under the circles in the same sliding part of the navigation rail"; then "Move the \"your files\"
  /// to a file folder under the friends icon in the navigation rail instead of in the sidebar, also move the + button to
  /// the very bottom of the list of items in the navigation rail"), and the wallet under them (Matt, 2026-12-10: "add a
  /// wallet icon in the sidebar to open the wallet"; lib/ui/wallet/wallet_home.dart).
  static const scrolled = {'new', 'contacts', 'files', 'wallet'};

  /// The order the person put the circles and workspaces in, and their folders (lib/ui/rail_order.dart): each is taken
  /// and moved by a held finger or the mouse, and dropped onto another to make a folder of the two. Where it is null,
  /// the circles and then the workspaces, as they come.
  final RailOrder? order;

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

  /// The app's own rings: Contacts, My files, the wallet and New under the circles ([scrolled]), the rest at its foot (unless
  /// [foot] is false).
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

  /// What is on the rail, by its key (lib/ui/rail_order.dart): the circles, then the workspaces.
  List<String> get _present => [
        for (final c in circles) RailOrder.circleKey(c.seed),
        for (final w in workspaces) RailOrder.workspaceKey(w.workspace.key),
      ];

  /// The circles and workspaces in the person's order with the folders among them, then the places under them; each one taken and
  /// dropped by [_RailEntry].
  List<Widget> _arranged(BuildContext context, RailOrder order) {
    final t = context.tokens;
    final ring = t.len('app-rail-ring');
    final present = _present;
    final byKey = <String, _Thing>{
      for (final c in circles)
        RailOrder.circleKey(c.seed): _Thing(
          name: c.name,
          open: c.seed == openCircle,
          circle: c,
          menu: () => onCircleMenu(c),
        ),
      for (final w in workspaces)
        RailOrder.workspaceKey(w.workspace.key): _Thing(
          name: w.workspace.name,
          open: w.workspace.key == openWorkspace,
          workspace: w,
          menu: () => onWorkspaceMenu?.call(w),
        ),
    };

    void drop(RailDrag d, _Zone z, {required String target, String? inFolder, bool folder = false}) {
      if (folder) {
        final f = order.folder(target);
        switch (z) {
          case _Zone.before:
            order.place(present, d.id, before: target);
          case _Zone.after when f != null && f.open && !d.folder:
            // Just under an open folder's head: the first in it.
            order.place(present, d.id, folder: target, before: f.items.firstOrNull);
          case _Zone.after:
            order.place(present, d.id, after: target);
          case _Zone.onto:
            order.place(present, d.id, folder: target);
        }
      } else if (inFolder != null) {
        order.place(present, d.id, folder: inFolder, before: z == _Zone.before ? target : null, after: z == _Zone.before ? null : target);
      } else {
        switch (z) {
          case _Zone.before:
            order.place(present, d.id, before: target);
          case _Zone.after:
            order.place(present, d.id, after: target);
          case _Zone.onto:
            order.combine(present, d.id, target);
        }
      }
    }

    Widget thing(String key, {String? inFolder}) {
      final th = byKey[key]!;
      final c = th.circle, w = th.workspace;
      final face = c != null
          ? _CircleRing(key: ValueKey('rail-circle-${c.seed}'), circle: c, open: th.open, onPress: () => onCircle(c), onMenu: th.menu, holdMenu: false)
          : _WorkspaceRing(
              key: ValueKey('rail-workspace-${w!.workspace.key}'),
              rail: w,
              open: th.open,
              onPress: () => onWorkspace?.call(w),
              onMenu: th.menu,
              holdMenu: false,
            );
      return _RailEntry(
        key: ValueKey('rail-entry-$key'),
        id: key,
        inFolder: inFolder,
        feedback: _ThingFace(thing: th, size: ring),
        onDrop: (d, z) => drop(d, z, target: key, inFolder: inFolder),
        onMove: (by) => order.move(present, key, by),
        onMenu: th.menu,
        onTakeOut: inFolder == null ? null : () => order.takeOut(present, key),
        child: Padding(padding: EdgeInsets.only(bottom: t.space(1)), child: face),
      );
    }

    final out = <Widget>[];
    for (final slot in order.arrange(present)) {
      switch (slot) {
        case RailItemSlot(:final key):
          out.add(thing(key));
        case RailFolderSlot(:final folder, :final items):
          final things = [for (final k in items) byKey[k]!];
          void menu() => _showRailFolderMenu(context, order, folder, things);
          final head = _RailEntry(
            key: ValueKey('rail-entry-${folder.id}'),
            id: folder.id,
            isFolder: true,
            feedback: _FolderFace(folder: folder, things: things, open: false),
            onDrop: (d, z) => drop(d, z, target: folder.id, folder: true),
            onMove: (by) => order.move(present, folder.id, by),
            onMenu: menu,
            child: Padding(
              padding: EdgeInsets.only(bottom: t.space(1)),
              child: _FolderRing(key: ValueKey('rail-folder-${folder.id}'), folder: folder, things: things, onPress: () => order.toggle(folder.id), onMenu: menu),
            ),
          );
          if (!folder.open) {
            out.add(head);
            break;
          }
          // Open: its head and its things on a column in the folder's own tint, as Discord's open folders are.
          final side = ring + (_CircleRing.gap + _CircleRing.halo) * 2;
          final bevel = isBevelChrome(t);
          out.add(Padding(
            padding: EdgeInsets.only(bottom: t.space(1)),
            child: Stack(alignment: Alignment.topCenter, children: [
              Positioned.fill(
                child: Center(
                  child: Container(
                    key: ValueKey('rail-folder-column-${folder.id}'),
                    width: side + t.space(1) * 2,
                    decoration: BoxDecoration(
                      color: bevel ? null : _folderInk(t, folder.hue).withValues(alpha: 0.14),
                      border: bevel ? Border.all(color: DialupColors.of(t).dark) : null,
                      borderRadius: BorderRadius.circular(bevel ? 0 : side * 0.3 + t.space(1)),
                    ),
                  ),
                ),
              ),
              Column(mainAxisSize: MainAxisSize.min, children: [head, for (final k in items) thing(k, inFolder: folder.id)]),
            ]),
          ));
      }
    }
    // Then the places under them, the plus last; something dropped on any of them goes to the rail's end, after the
    // last circle or workspace.
    out.add(_RailEntry(
      key: const ValueKey('rail-entry-end'),
      id: '',
      end: true,
      feedback: const SizedBox.shrink(),
      onDrop: (d, _) => order.place(present, d.id),
      onMove: (_) {},
      onMenu: () {},
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: _places(context)),
    ));
    return out;
  }

  /// What scrolls under the circles ([scrolled]), each a little apart: Contacts, My files and the wallet under it, and the plus at the
  /// very bottom. New's plus is the one plus there: it starts a chat, a group, a space, a circle or joins one by its
  /// link, so the circle's own plus (New or join a circle) would only have said part of that again. Where New is not
  /// among the rings (a rail made with none), the circle's plus.
  List<Widget> _places(BuildContext context) {
    final t = context.tokens;
    final mine = [for (final item in items) if (scrolled.contains(item.id)) item];
    Widget ring(NavItem item) => NavRing(key: ValueKey('rail-${item.id}'), item: item, shown: item.id == active, onPressed: () => onSelect(item.id));
    final plus = mine.where((i) => i.id == 'new').firstOrNull;
    final rest = [for (final item in mine) if (item.id != 'new') item];
    return [
      for (final (i, item) in rest.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : t.space(2)), child: Center(child: ring(item))),
      Padding(
        padding: EdgeInsets.only(top: rest.isEmpty ? 0 : t.space(2)),
        child: Center(child: plus != null ? ring(plus) : NavRing(key: const ValueKey('rail-add-circle'), item: _addCircle, shown: false, onPressed: onAddCircle)),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pad = MediaQuery.paddingOf(context);
    final gap = t.space(2);
    // No word under a ring (Matt, 2026-12-04: "remove the labels under navigation rail items, instead show tooltips when
    // hovered"; they had been there since GMFB-131): each ring's name is its tip, beside it (NavRing's HoverTip, as a
    // circle's face and the profile bubble have theirs).
    // What stands at the foot: the rest of the places, unless the profile panel over the foot holds them ([foot]).
    final footed = [for (final item in items) if (foot && !scrolled.contains(item.id)) item];
    final rule = Container(width: t.len('app-rail-ring') * 0.6, height: t.len('app-line'), margin: EdgeInsets.symmetric(vertical: gap), color: t.color('app-rule'));
    // Home and the rule under it scroll with the circles, at the list's head (Matt, 2026-12-10: "Scroll the uplink home
    // button in the navigation rail with the rest of the items in the navigation rail"), where they had stood still
    // above it.
    final head = [
      Center(child: NavRing(key: const ValueKey('rail-home'), item: home, shown: active == home.id, onPressed: () => onSelect(home.id))),
      Center(child: rule),
    ];
    // Painted on its own: a face dragged along it repaints the rail, not the page beside it.
    return RepaintBoundary(
        child: Semantics(
      container: true,
      label: 'Navigation',
      explicitChildNodes: true,
      child: ColoredBox(
        // The window's own face under the bevelled chrome, as every strip of buttons stands on there.
        color: isBevelChrome(t) ? DialupColors.of(t).chrome : t.color('glacier-bg'),
        child: Padding(
          // With nothing at its foot, the circles run down under the panel laid there, and keep clear of it ([footRoom]).
          padding: EdgeInsetsDirectional.only(start: pad.left, top: pad.top + t.space(3), bottom: footed.isEmpty && footRoom > 0 ? 0 : pad.bottom + t.space(3)),
          child: Column(children: [
            Expanded(
              child: order == null
                  ? ListView(
                      key: const PageStorageKey('rail-circles'),
                      padding: EdgeInsets.only(bottom: footRoom),
                      children: [
                        ...head,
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
                        ..._places(context),
                      ],
                    )
                  // In the person's own order, with their folders.
                  : ListenableBuilder(
                      listenable: order!,
                      builder: (context, _) =>
                          ListView(key: const PageStorageKey('rail-circles'), padding: EdgeInsets.only(bottom: footRoom), children: [...head, ..._arranged(context, order!)]),
                    ),
            ),
            if (footed.isNotEmpty) ...[
              rule,
              Column(mainAxisSize: MainAxisSize.min, spacing: gap, children: [
                for (final item in footed) ...[
                  if (item.id == 'settings' && onFeedback != null) NavRing(key: const ValueKey('share-feedback'), item: _feedback, shown: false, onPressed: onFeedback!),
                  if (item.id == 'settings' && onProfile != null) ProfileBubble(key: const ValueKey('rail-profile'), onOpenProfile: onProfile!),
                  NavRing(key: ValueKey('rail-${item.id}'), item: item, shown: item.id == active, onPressed: () => onSelect(item.id)),
                ],
              ]),
            ],
          ]),
        ),
      ),
    ));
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
  const _CircleRing({super.key, required this.circle, required this.open, required this.onPress, required this.onMenu, this.holdMenu = true});
  final Circle circle;
  final bool open;
  final VoidCallback onPress;
  final VoidCallback onMenu;

  /// Whether a long press brings up the menu; not where a held finger takes it to move it (_RailEntry), which brings
  /// up the menu itself where the finger is lifted without moving.
  final bool holdMenu;

  /// The gap between the face and its halo, and the halo's width.
  static const gap = 3.0, halo = 2.0;

  /// Its counts are its own to follow: a message in one circle draws that circle's ring again, where its count is
  /// another, and no more of the rail.
  @override
  Widget build(BuildContext context) =>
      Watched(listenable: Voice.instance, of: () => [Circles.instance.unread(circle), Circles.instance.mentions(circle)], builder: _ring);

  Widget _ring(BuildContext context) {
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
        onLongPress: holdMenu ? onMenu : null,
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
        onLongPress: holdMenu ? onMenu : null,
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
  const _WorkspaceRing({super.key, required this.rail, required this.open, required this.onPress, required this.onMenu, this.holdMenu = true});
  final RailWorkspace rail;
  final bool open;
  final VoidCallback onPress;
  final VoidCallback onMenu;
  final bool holdMenu;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ring = t.len('app-rail-ring');
    final ws = rail.workspace;
    final unread = rail.unread, mentions = rail.mentions;
    final fast = t.duration('glacier-duration-fast');
    final ease = t.curve('glacier-ease-out');
    const gap = _CircleRing.gap, halo = _CircleRing.halo;
    // Muted as a whole in the service (a Discord server muted there): its face stands back, as a muted channel's name
    // does in it (Matt, 2026-12-09: "a muted server on discord isn't muted on uplink").
    final quiet = ws.mutedNow;
    final label = '${ws.name}, ${rail.network.name}${quiet ? ', muted' : ''}${unread > 0 ? ', $unread unread' : ''}${open ? ', open' : ''}';
    if (isBevelChrome(t)) {
      final n = mentions > 0 ? mentions : (open ? 0 : unread);
      final c = DialupColors.of(t);
      final tab = RetroButton(
        onPressed: onPress,
        onLongPress: holdMenu ? onMenu : null,
        semanticLabel: label,
        toggled: open,
        face: open && !c.night ? c.lo : null,
        faceHeight: ring,
        minFaceWidth: ring,
        padding: EdgeInsets.zero,
        child: Opacity(opacity: quiet && !open ? 0.5 : 1, child: WorkspaceFace(workspace: ws, size: ring * 0.62)),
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
        onLongPress: holdMenu ? onMenu : null,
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
                    child: Opacity(key: ValueKey('rail-workspace-face-${ws.key}'), opacity: quiet && !lit ? 0.5 : 1, child: WorkspaceFace(workspace: ws, size: ring)),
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
