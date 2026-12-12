/// Who is in a space or a circle, in a drawer that slides up as the Add people drawer does (Matt, 2026-11-17: "the
/// member list should show up as a drawer like the add user, it should include a button to switch to add user at the
/// top"). It had been a list put in the chat's place by a button in the space's header.
///
/// The drawer is the invite drawer's own presentation (lib/ui/space_invite.dart `showSpaceInvite`,
/// lib/ui/circles/circle_invite.dart `showCircleInvite`): raised over everything on the outermost navigator, the
/// page dimmed behind it, sliding up from the foot, a round-cornered card no wider than 30rem (Dial-Up's square raised
/// window). Add people at its top closes it and opens that drawer in its place.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../analytics/analytics.dart';
import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../circles/circles.dart';
import '../../friends/buddies.dart';
import '../../me/me.dart';
import '../../me/pictures.dart' show ProfilePictures;
import '../../kit/semantic_colors.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../../voice/channels.dart' show Voice;
import '../common.dart' show Avatar;
import '../dialup/bevel.dart';
import '../verified_badge.dart';
import '../drawer_head.dart';
import '../name_tags.dart' show NameTag, nameplateStyle;
import '../flat_line.dart' show pictureOfSpace;
import '../hangout_screen.dart' show SpacePicture;
import '../ripple_avatar.dart';
import 'circle_face.dart';
import 'circle_invite.dart';
import 'circle_relays_ui.dart';
import 'new_circle.dart';

/// Raises the members drawer over everything: [title] and [subtitle] at its top, then Add people, then [list] (a
/// scrollable that shrinks to what it holds, so a short list makes a short drawer). [onAddPeople] is what Add people
/// opens once the drawer has gone; null leaves the button out (a group's space, which nobody is invited into).
/// [mayAdd] false shows it greyed, for someone the space does not let invite.
Future<void> showMembersDrawer(
  BuildContext context, {
  required String title,
  String? subtitle,
  Widget? face,
  required WidgetBuilder list,
  VoidCallback? onAddPeople,
  bool mayAdd = true,
}) {
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: true,
    barrierColor: context.tokens.sheetScrim,
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (context, _, _) => MembersDrawer(title: title, subtitle: subtitle, face: face, list: list, onAddPeople: onAddPeople, mayAdd: mayAdd),
    transitionsBuilder: (context, a, _, child) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: child,
    ),
  ));
}

/// A circle's members in the drawer: its owner, its admins and everyone seen in it, Add people opening the circle's
/// invite drawer.
Future<void> showCircleMembers(BuildContext context, Circle c) => showMembersDrawer(
      context,
      title: 'Members',
      subtitle: c.name,
      face: CircleFace.of(c, size: 40),
      list: (_) => CircleMembersList(seed: c.seed),
      onAddPeople: () => showCircleInvite(context, c),
    );

/// The drawer itself.
class MembersDrawer extends StatelessWidget implements UsagePage {
  const MembersDrawer({super.key, required this.title, this.subtitle, this.face, required this.list, this.onAddPeople, this.mayAdd = true});
  final String title;
  final String? subtitle;

  /// The circle's face beside the title, as the circle's invite drawer has it.
  final Widget? face;
  final WidgetBuilder list;
  final VoidCallback? onAddPeople;
  final bool mayAdd;

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => Analytics.instance.named('drawer', title);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pad = MediaQuery.paddingOf(context);
    // Above the keyboard while one is up, so a field in the drawer (Share feedback's) isn't under it.
    final foot = math.max(pad.bottom, MediaQuery.viewInsetsOf(context).bottom);
    final add = onAddPeople;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(3), 0, t.space(3), foot + t.space(3)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: t.lenOf('30rem'), maxHeight: math.max(t.lenOf('12rem'), MediaQuery.sizeOf(context).height - pad.top - foot - t.space(8))),
          child: _Frame(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // The invite drawer's own head (lib/ui/drawer_head.dart): the same words in the same places.
              DrawerHead(title: title, subtitle: subtitle, face: face, closeKey: const ValueKey('members-close')),
              // Add people at the top: the drawer gives way to the invite drawer, raised from where this one was.
              if (add != null)
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(DrawerHead.gutter(t), t.space(2), DrawerHead.gutter(t), t.space(2)),
                  child: _AddPeopleButton(
                    onPressed: mayAdd
                        ? () {
                            Navigator.of(context).pop();
                            add();
                          }
                        : null,
                  ),
                ),
              Container(height: t.len('glacier-hairline'), color: t.color('app-rule')),
              Flexible(child: list(context)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Add people, as the invite drawer's Send button is drawn: the page's ink, round; Dial-Up's raised button that sinks
/// while pressed. Greyed where this device may not invite.
class _AddPeopleButton extends StatelessWidget {
  const _AddPeopleButton({required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bevel = isBevelChrome(t);
    final off = onPressed == null;
    return GlacierPressable(
      key: const ValueKey('members-add-people'),
      onPressed: onPressed,
      semanticLabel: 'Add people',
      builder: (context, state) {
        final ink = bevel ? (off ? DialupColors.of(t).disabled : DialupColors.of(t).onChrome) : t.color(off ? 'app-ink-3' : 'app-paper');
        final words = Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          AppIcon(Lucide.userPlus, size: 16, wash: false, color: ink),
          SizedBox(width: t.space(2)),
          Text('Add people', style: pageText(t, t.fontSize('md'), weight: 'bold', color: ink)),
        ]);
        if (bevel) return Bevel(style: state.pressed && !off ? BevelStyle.sunken : BevelStyle.raised, padding: EdgeInsets.symmetric(vertical: t.space(3) - 2), child: words);
        return Container(
          padding: EdgeInsets.symmetric(vertical: t.space(3) - 2),
          decoration: BoxDecoration(color: t.color(off ? 'app-paper-3' : (state.pressed ? 'app-ink-2' : 'app-ink')), borderRadius: BorderRadius.circular(t.radius('full'))),
          child: words,
        );
      },
    );
  }
}

/// The drawer's card: the page's raised paper, round-cornered; Dial-Up's square raised window, its list in the
/// window's white well as its other lists are.
class _Frame extends StatelessWidget {
  const _Frame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (isBevelChrome(t)) return Bevel(child: child);
    return ClipRRect(borderRadius: BorderRadius.circular(t.radius('xl')), child: ColoredBox(color: t.color('app-paper-2'), child: child));
  }
}

/// One group of the members list: its heading, who is in it, whether it is the people who are away, and whether its
/// heading is one of the circle's own roles' names (written as the circle wrote it, in no other language).
typedef MemberGroup = ({String title, List<CirclePerson> people, bool away, bool role});

/// [people] as the members list groups them, as Discord's does (Matt, 2026-11-29: "refresh the users list on circles
/// to be more like discord"): whoever is on now under what they are in the circle (Owner, Admins, then each of the
/// circle's own roles in its order, then Online for everyone else), and everyone who is away in one group at the foot,
/// Offline. [people] comes in the roles' order already (circlePeople), which each group keeps.
List<MemberGroup> circleMemberGroups(List<CirclePerson> people) {
  final on = [for (final p in people) if (p.here) p];
  final groups = <MemberGroup>[];
  void add(String title, List<CirclePerson> who, {bool away = false, bool role = false}) {
    if (who.isNotEmpty) groups.add((title: title, people: who, away: away, role: role));
  }

  add('Owner', [for (final p in on) if (p.owner) p]);
  add('Admins', [for (final p in on) if (p.admin) p]);
  final rest = [for (final p in on) if (!p.owner && !p.admin) p];
  final roles = <String>[];
  for (final p in rest) {
    final r = p.roleName;
    if (r != null && !roles.contains(r)) roles.add(r);
  }
  for (final r in roles) {
    add(r, [for (final p in rest) if (p.roleName == r) p], role: true);
  }
  add('Online', [for (final p in rest) if (p.roleName == null) p]);
  add('Offline', [for (final p in people) if (!p.here) p], away: true);
  return groups;
}

/// [g]'s heading in the person's language; a role of the circle's own keeps its name.
String memberGroupTitle(MemberGroup g) => g.role
    ? g.title
    : switch (g.title) {
        'Owner' => 'Owner'.t,
        'Admins' => 'Admins'.t,
        'Online' => 'Online'.t,
        _ => 'Offline'.t,
      };

/// A circle's people (circlePeople), listed as Discord lists a server's: those on now grouped under their role with a
/// count, those away dimmed under Offline; each a face with a dot for whether they are on, their name in their role's
/// colour, and under it what they say of themselves. A press or a hold on someone opens their card, with what this
/// device may change about them in the circle.
class CircleMembersList extends StatelessWidget {
  const CircleMembersList({super.key, required this.seed});
  final String seed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final circles = Circles.instance;
    return ListenableBuilder(
      // Who is here, not what they write: a message draws nobody again (Voice.people).
      listenable: Listenable.merge([circles, Voice.instance.people]),
      builder: (context, _) {
        final c = circles.bySeed(seed);
        if (c == null) return Padding(padding: EdgeInsets.all(t.space(6)), child: Text('You left this circle.', textAlign: TextAlign.center, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))));
        final groups = circleMemberGroups(circlePeople(c));
        return ListView(
          shrinkWrap: true,
          padding: EdgeInsetsDirectional.fromSTEB(DrawerHead.gutter(t) - t.space(2), t.space(3), DrawerHead.gutter(t) - t.space(2), t.space(4)),
          children: [
            // A moved admin, asked of the owner (docs/COMPROMISE_RECOVERY.md, section 6): quiet, above the list.
            for (final a in circles.adminAsksIn(c)) _AdminAsk(key: ValueKey('circle-admin-ask-${a.now}'), ask: a),
            // A circle relay offered, waiting for the owner or an admin (lib/ui/circles/circle_relays_ui.dart).
            ...circleRelayOffers(c),
            for (final g in groups) ...[
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(2), t.space(2), 0),
                // "Admins — 2", as Discord heads each group.
                child: DrawerHeading('${memberGroupTitle(g)} — ${g.people.length}'),
              ),
              for (final p in g.people) CircleMemberRow(key: ValueKey('circle-member-${p.id}'), person: p, onPress: () => circlePersonMenu(context, c, p)),
              SizedBox(height: t.space(3)),
            ],
            // The relays serving the circle, by their hosts.
            ...circleRelayRows(context, c),
          ],
        );
      },
    );
  }
}

/// An admin of the circle who started over with new keys, as its owner sees it (Matt chose asking over doing it
/// automatically, 2026-12-05): the new keys are an ordinary member until Give admin role is pressed; Not now puts the
/// question away.
class _AdminAsk extends StatelessWidget {
  const _AdminAsk({super.key, required this.ask});
  final CircleAdminAsk ask;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final circles = Circles.instance;
    final name = circles.adminAskName(ask);
    Widget action(String key, String words, VoidCallback onPressed, {bool strong = false}) => GlacierPressable(
          key: ValueKey(key),
          onPressed: onPressed,
          semanticLabel: words,
          builder: (context, state) => Padding(
            padding: EdgeInsetsDirectional.fromSTEB(0, t.space(1), t.space(4), t.space(1)),
            child: Text(words, style: pageText(t, t.fontSize('sm'), weight: strong ? 'bold' : 'regular', color: t.color(state.pressed ? 'app-ink-3' : (strong ? 'app-ink' : 'app-ink-2')))),
          ),
        );
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(1), t.space(2), t.space(3)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('{name} started over with new keys. Give the new keys their admin role?'.tf({'name': ownWords(name.isEmpty ? 'Someone'.t : name)}), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
        SizedBox(height: t.space(1)),
        Wrap(children: [
          action('circle-admin-ask-give', 'Give admin role'.t, () => unawaited(circles.giveAdminRole(ask)), strong: true),
          action('circle-admin-ask-later', 'Not now'.t, () => circles.dismissAdminAsk(ask)),
        ]),
      ]),
    );
  }
}

/// One person in the members list: their face with a dot at its corner (green while they are on, grey while away),
/// their name in their role's colour, and what they say of themselves under it. Someone away is drawn fainter.
class CircleMemberRow extends StatelessWidget {
  const CircleMemberRow({super.key, required this.person, required this.onPress});
  final CirclePerson person;
  final VoidCallback onPress;

  /// How tall a nameplate is drawn in a row, the room round it for its wings and the like included (GMFB-107).
  static const plateLine = 34.0;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = person;
    // A little larger than they were at 34 (Matt, 2026-12-03: "bump the size of profile pictures a bit in spaces and the
    // sidebar user list").
    // The dot a little under the share anyone's face wears it at (Avatar.dotInListOn), at its corner as theirs is (Matt,
    // 2026-12-06: "make them a bit smaller than standard in the member list").
    const face = 38.0;
    final dot = Avatar.dotInListOn(face), dotAt = Avatar.dotAt(face, dot);
    final ground = t.color('app-paper-2');
    final bevel = isBevelChrome(t);
    final ink = circleRoleInk(t, p) ?? (bevel ? DialupColors.of(t).ink : t.color('app-ink'));
    return GlacierPressable(
      onPressed: onPress,
      onLongPress: onPress,
      semanticLabel: '${p.name}, ${p.here ? 'Online'.t : 'Offline'.t}${p.status.isEmpty ? '' : ', ${p.status}'}',
      builder: (context, state) => Container(
        padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: t.space(1) + 2),
        decoration: BoxDecoration(color: state.hovered || state.pressed ? t.color('app-paper-3') : null, borderRadius: BorderRadius.circular(t.radius('md'))),
        child: Opacity(
          opacity: p.here ? 1 : 0.45,
          child: Row(children: [
            SizedBox(
              width: face,
              height: face,
              child: Stack(clipBehavior: Clip.none, children: [
                // Their picture where this device has it or a space they are in can give it, else their initial; your
                // face from your own name, as a space's members list draws it.
                ExcludeSemantics(child: CircleMemberFace(person: p, size: face)),
                PositionedDirectional(
                  end: dotAt,
                  bottom: dotAt,
                  child: Container(
                    key: ValueKey('circle-member-dot-${p.id}'),
                    width: dot,
                    height: dot,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      // A ring of the drawer's own ground round it, so it reads as cut into the face. Away is a grey
                      // disc, no longer a grey outline (Matt, 2026-12-05: "remove the border from the offline
                      // indicator circle").
                      color: p.here ? t.online : t.color('app-ink-3'),
                      border: Border.all(color: ground, width: Avatar.dotEdge(dot)),
                    ),
                  ),
                ),
              ]),
            ),
            SizedBox(width: t.space(3)),
            Expanded(
              child: ExcludeSemantics(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    // On their nameplate where they wear one (lib/ui/name_tags.dart), else in their role's colour.
                    Flexible(
                      // The whole plate, wings and all, made to fit the name's line (GMFB-107, tintin: "nameplate is too far
                      // on the right and goes over text under it"): its box, with the room it keeps for what it draws round
                      // itself, no taller than [plateLine], so nothing of it hangs over what they say under it. Only ever
                      // made smaller to fit, never larger: a plate with nothing round it (brackets, a line under the name)
                      // was blown up to the whole line, twice a name's size (Matt, 2026-12-04: "on some nameplates they're
                      // comically large please unify them all to be small").
                      child: p.nameplate.isNotEmpty && nameplateStyle(p.nameplate) != null
                          ? SizedBox(
                              // The line's full height only for a plate that draws past its box; one that keeps to the
                              // name's line sits as close over what they say as a name alone does.
                              height: NameTag.standsOutOf(p.nameplate) ? plateLine : null,
                              // Wings and the like reach past the plate's own box: half a plate above and below it is
                              // counted in, so they too stay in the line.
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(vertical: NameTag.standsOutOf(p.nameplate) ? NameTag.plateFor(t.fontSize('sm')) * 0.5 : 0),
                                  child: NameTag(p.name, key: ValueKey('circle-member-plate-${p.id}'), id: p.nameplate, style: pageText(t, t.fontSize('sm'), weight: 'semibold')),
                                ),
                              ),
                            )
                          : Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: ink)),
                    ),
                    // The verified-number badge where they verified a number (Matt, 2026-11-19).
                    // A little larger than the 14 it was (Matt, 2026-12-03: "increase the size of the badges like team
                    // uplink next to nametags").
                    VerifiedBadge(id: p.id, me: p.me, size: 17),
                  ]),
                  if (p.status.isNotEmpty) Text(p.status, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: bevel ? DialupColors.of(t).inkSoft : t.color('app-ink-3'))),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A circle's members in an aside: a panel at the window's end, beside the chat on a wide window and over the page's
/// end on a phone, that stays while the circle is used and is closed by its own button or by Members again (Matt,
/// 2026-11-29: "make sure the users list opens in an aside instead of a modal drawer"). The shell holds it
/// (AppShellState.toggleCircleMembers); [onClose] puts it away and [onAddPeople] opens the circle's invite drawer.
class CircleMembersAside extends StatelessWidget {
  const CircleMembersAside({super.key, required this.seed, required this.onClose, this.onAddPeople});
  final String seed;
  final VoidCallback onClose;
  final VoidCallback? onAddPeople;

  /// How wide it is beside the chat.
  static double widthOf(Tokens t) => t.lenOf('17rem');

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bevel = isBevelChrome(t);
    final ink = bevel ? DialupColors.of(t).onChrome : t.color('app-ink');
    Widget tap(Key key, LucideIcon icon, String label, VoidCallback onPressed) => GlacierPressable(
          key: key,
          onPressed: onPressed,
          semanticLabel: label,
          builder: (context, state) => Container(
            width: t.lenOf('2.25rem'),
            height: t.lenOf('2.25rem'),
            decoration: BoxDecoration(shape: BoxShape.circle, color: state.hovered || state.pressed ? t.color('app-paper-3') : null),
            alignment: Alignment.center,
            child: AppIcon(icon, size: 17, color: ink),
          ),
        );
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsetsDirectional.fromSTEB(DrawerHead.gutter(t), MediaQuery.paddingOf(context).top + t.space(2), t.space(2), t.space(2)),
        child: Row(children: [
          Expanded(child: Text('Members'.t, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('lg'), weight: 'bold', color: ink))),
          if (onAddPeople != null) tap(const ValueKey('members-add-people'), Lucide.userPlus, 'Add people'.t, onAddPeople!),
          tap(const ValueKey('members-close'), Lucide.x, 'Close'.t, onClose),
        ]),
      ),
      Container(height: t.len('glacier-hairline'), color: t.color('app-rule')),
      Expanded(child: CircleMembersList(seed: seed)),
    ]);
    return Semantics(
      container: true,
      label: 'Members'.t,
      // On a dark look, the page's own black rather than a grey (Matt, 2026-11-30: "keep the members aside with the black
      // background on dark mode instead of the gray background"); on a light one, the paper a shade off the page.
      child: bevel ? Bevel(child: body) : ColoredBox(key: const ValueKey('circle-members-aside'), color: t.color(t.isDark ? 'glacier-bg' : 'app-paper-2'), child: body),
    );
  }
}

/// A member's face in the list (GMFB-80: everyone was their initial): your own picture for you, a friend's as they
/// sent it, else theirs as this device keeps it, a space they are in now asked for it where they say they have one
/// (SpacePicture, as their messages there draw it); their initial where none is had.
class CircleMemberFace extends StatelessWidget {
  const CircleMemberFace({super.key, required this.person, required this.size});
  final CirclePerson person;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = person;
    Widget face(String? picture) => RippleAvatar(name: p.me ? youFaceName() : p.name, level: 0, size: size, child: pictureOfSpace(context, picture, size));
    return ListenableBuilder(
      listenable: Listenable.merge([Me.instance, ProfilePictures.instance, Buddies.instance]),
      builder: (context, _) {
        if (p.me) return face(Me.instance.pictureSharp);
        final friend = Buddies.instance.byId(p.id)?.picture ?? '';
        if (friend.isNotEmpty) return face(friend);
        final room = p.room;
        if (room != null) return SpacePicture(room: room, id: p.id, builder: (context, picture) => face(picture));
        return face(ProfilePictures.instance.of(p.id));
      },
    );
  }
}
