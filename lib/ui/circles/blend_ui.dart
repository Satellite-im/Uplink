/// What a blend looks like (lib/circles/blend.dart): its mark, three circles overlapping as red, green and blue light
/// do (cyan, magenta and yellow where two meet, white where all three do), the same in every look; the tag beside a
/// name saying which circle someone speaks from; the blend's part of a space's settings; and taking an invite up.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../circles/circles.dart';
import '../../kit/semantic_colors.dart';
import '../../kit/settings_kit.dart';
import '../../kit/settings_type.dart';
import '../../voice/channels.dart' show Voice;
import '../../voice/hangout.dart' show HangoutRoom;
import '../../voice/voice.dart' show SpaceKind, VoiceChannel;
import '../common.dart';
import '../dialup/bevel.dart';
import '../drawer_head.dart';
import '../shell.dart';
import '../../l10n/words.dart';
import 'blend_invite.dart';
import 'circle_invite.dart' show showCircleInvite;
import 'members_drawer.dart' show showMembersDrawer;

/// Three circles, red, green and blue, overlapping as light does: added together where they meet. Each is ringed
/// thinly in [ring] (the page's ink, faint, by default), so the white middle still reads on a white page.
class BlendMark extends StatelessWidget {
  const BlendMark({super.key, this.size = 18, this.ring});
  final double size;
  final Color? ring;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: BlendMarkPainter(ring: ring ?? context.tokens.color('app-ink').withValues(alpha: 0.18))),
      );
}

/// Paints [BlendMark]: the three circles added together in a layer of their own, then their rings.
class BlendMarkPainter extends CustomPainter {
  const BlendMarkPainter({required this.ring});
  final Color ring;

  static const red = Color(0xFFFF2D2D), green = Color(0xFF2DFF5A), blue = Color(0xFF2D6BFF);

  /// The middle of each circle and the radius, in a box [s] across: three round a centre, each reaching it.
  static List<Offset> centres(double s) {
    final r = s * 0.29, d = r * 0.62;
    final c = Offset(s / 2, s / 2 + s * 0.02);
    return [for (final a in [-90.0, 150.0, 30.0]) c + Offset(math.cos(a * math.pi / 180) * d, math.sin(a * math.pi / 180) * d)];
  }

  static double radius(double s) => s * 0.29;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final r = radius(s);
    final at = centres(s);
    canvas.saveLayer(Offset.zero & size, Paint());
    for (final (i, colour) in [red, green, blue].indexed) {
      canvas.drawCircle(at[i], r, Paint()
        ..color = colour
        ..blendMode = BlendMode.plus
        ..isAntiAlias = true);
    }
    canvas.restore();
    final rim = Paint()
      ..color = ring
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.75, s * 0.035);
    for (final c in at) {
      canvas.drawCircle(c, r, rim);
    }
  }

  @override
  bool shouldRepaint(BlendMarkPainter old) => old.ring != ring;
}

/// A blend's mark in its round, as a space's kind mark is in its own (SpaceKindBadge): on the dark of a screen, where
/// light adds up, in every look; ringed in the online green while someone is in its call.
class BlendBadge extends StatelessWidget {
  const BlendBadge({super.key, this.size = 28, this.live = false});
  final double size;
  final bool live;

  static const ground = Color(0xFF14141A);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bevel = isBevelChrome(t);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ground,
        borderRadius: BorderRadius.circular(bevel ? 0 : size * 0.32),
        border: live ? Border.all(color: t.online, width: math.max(1.5, size * 0.07)) : null,
      ),
      child: BlendMark(size: size * 0.78, ring: const Color(0x33FFFFFF)),
    );
  }
}

/// The circle someone speaks from in a blend, beside their name: a pill in the circle's own colour with its name.
class CircleTagChip extends StatelessWidget {
  const CircleTagChip({super.key, required this.tag, this.small = false});
  final BlendTag tag;
  final bool small;

  @override
  Widget build(BuildContext context) => GlacierScope(
        attrs: {'hue': tag.hue},
        child: Builder(builder: (context) {
          final t = context.tokens;
          final bevel = isBevelChrome(t);
          final hue = settingsHue(t);
          final dot = small ? 5.0 : 6.0;
          return Container(
            key: ValueKey('circle-tag-${tag.id}'),
            padding: EdgeInsets.symmetric(horizontal: small ? 5 : 7, vertical: 1),
            decoration: BoxDecoration(
              color: bevel ? null : hue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(bevel ? 0 : 999),
              border: bevel ? Border.all(color: hue) : null,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: dot, height: dot, decoration: BoxDecoration(color: hue, shape: bevel ? BoxShape.rectangle : BoxShape.circle)),
              SizedBox(width: small ? 3 : 4),
              Flexible(child: Text(tag.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize(small ? 'xs' : 'xs'), weight: 'semibold', color: hue))),
            ]),
          );
        }),
      );
}

/// The tag for [said] in the blend [seed], as its list names the circle; null where [said] is, and in a space only
/// opened to blend, with no other circle in it yet, where a tag would say nothing.
BlendTag? shownTag(String seed, BlendTag? said) {
  final blends = Circles.instance.blends;
  return said == null || !blends.blended(seed) ? null : blends.shown(seed, said);
}

/// Inviting from inside a blend (its header, its call, its members): people come in with a circle, so the choices are
/// to add people to the circle this device is in it from, and, for whoever manages the host circle's spaces, to invite
/// another circle (Matt, 2026-11-29). The space's own link, which Invite people gives out elsewhere, opens nothing
/// here: everything in a blend is sealed under the blend's key, which the link doesn't hold.
void showBlendAdd(BuildContext context, VoiceChannel channel, {Circles? circles}) {
  final cs = circles ?? Circles.instance;
  final blends = cs.blends;
  final mine = blends.speaksFrom(channel.seed) ?? cs.circleOf(channel);
  final h = blends.hostOf(channel.seed);
  final people = mine != null && cs.can(mine, CirclePerm.invite);
  final circle = h != null && cs.can(h.circle, CirclePerm.spaces) && h.host.roomForMore;
  if (!people && !circle) {
    toast(context, 'People come into a blend with their circle.'.t);
    return;
  }
  showChoices(
    context,
    title: 'Invite into {blend}'.tf({'blend': channel.name}),
    header: Builder(builder: (context) {
      final t = context.tokens;
      return Padding(
        padding: EdgeInsets.only(bottom: t.space(3)),
        child: Tr('People come into a blend with their circle.', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
      );
    }),
    choices: [
      if (people) Choice('Add people to {circle}'.tf({'circle': mine.name}), Lucide.userPlus, () => showCircleInvite(context, mine), hint: 'They join the circle, and the blend with it'),
      if (circle) Choice('Invite a circle', Lucide.plus, () => showInviteCircle(context, h.circle, channel.seed), mark: const BlendMark(size: 18), hint: 'Another circle shares this space'),
    ],
  );
}

/// How many of a blend's people are here now from each of its circles, by the circle's place in the blend: those in
/// the room as their greetings say, and this device.
Map<String, int> blendHereByCircle(HangoutRoom room) {
  final out = <String, int>{};
  void count(BlendTag? tag) {
    if (tag != null) out[tag.id] = (out[tag.id] ?? 0) + 1;
  }

  count(room.blendTag?.call());
  for (final p in room.present.values) {
    count(p.circle ?? room.blendTags[p.id]);
  }
  return out;
}

/// A blend's people by the circle each is in it from: the host's first, then the others as the blend's list has them,
/// then anyone whose circle this device hasn't heard yet (null). [mine] are this device's own circle's members, who are
/// in the blend from it whether or not they have been in the room.
List<({BlendTag? tag, List<String> ids})> blendPeopleByCircle(HangoutRoom room, Iterable<String> ids, {Set<String> mine = const {}, Circles? circles}) {
  final blends = (circles ?? Circles.instance).blends;
  final seed = room.channel.seed;
  final my = room.blendTag?.call();
  final by = <String, List<String>>{};
  final unknown = <String>[];
  for (final id in ids) {
    final tag = id == room.me ? my : (room.present[id]?.circle ?? room.blendTags[id] ?? (mine.contains(id) ? my : null));
    tag == null ? unknown.add(id) : by.putIfAbsent(tag.id, () => []).add(id);
  }
  final members = blends.membersOf(seed);
  return [
    for (final m in members)
      if (by.remove(m.id) case final l?) (tag: m.tag, ids: l),
    // Said by someone, but not in the list this device holds: as they said it.
    for (final e in by.entries) (tag: [my, ...room.blendTags.values, for (final p in room.present.values) p.circle].whereType<BlendTag>().where((t) => t.id == e.key).firstOrNull ?? BlendTag(id: e.key, name: 'Circle'.t), ids: e.value),
    if (unknown.isNotEmpty) (tag: null, ids: unknown),
  ];
}

/// The heading over one circle's people in a blend's members list: the circle's tag and how many.
class BlendCircleHeading extends StatelessWidget {
  const BlendCircleHeading({super.key, required this.tag, required this.count});

  /// Null for those whose circle this device hasn't heard yet.
  final BlendTag? tag;
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final tag = this.tag;
    final ink = pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink-3'));
    return Padding(
      padding: EdgeInsets.only(bottom: t.space(2)),
      child: Semantics(
        label: '${tag?.name ?? 'Other circles'.t}, $count',
        child: ExcludeSemantics(
          child: Row(children: [
            if (tag != null) CircleTagChip(tag: tag) else Tr('Other circles', style: ink),
            SizedBox(width: t.space(2)),
            Text('· $count', style: ink),
          ]),
        ),
      ),
    );
  }
}

/// Who shares a blend, in a strip under its chat's header that is always there: the blend's mark and each circle's tag.
/// The header's own line gives way to the space's description or who is in voice, and people need to see that other
/// circles read here (Matt, 2026-11-29: "find ways to make it more intuitive to use"). A press opens the blend's drawer
/// ([showBlendDrawer]).
///
/// A space opened to blend with no other circle in it yet shows nothing to most, and to whoever may invite one, that and
/// the way to. A circle taken out of the blend is told so here.
class BlendStrip extends StatelessWidget {
  const BlendStrip({super.key, required this.channel, this.circles});
  final VoiceChannel channel;
  final Circles? circles;

  /// Whether there is anything for it to say of [channel]: where not, it takes no room.
  static bool shownFor(VoiceChannel channel, {Circles? circles}) {
    if (!channel.blend) return false;
    final cs = circles ?? Circles.instance;
    final blends = cs.blends;
    if (blends.blended(channel.seed)) return true;
    final h = blends.hostOf(channel.seed);
    return h != null && cs.can(h.circle, CirclePerm.spaces);
  }

  @override
  Widget build(BuildContext context) {
    final cs = circles ?? Circles.instance;
    return ListenableBuilder(
      listenable: cs,
      builder: (context, _) {
        if (!shownFor(channel, circles: cs)) return const SizedBox.shrink();
        final t = context.tokens;
        final blends = cs.blends;
        final seed = channel.seed;
        final out = blends.outOf(seed);
        final blended = blends.blended(seed);
        final members = blends.membersOf(seed);
        final ink3 = pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'));
        final Widget what;
        final String says;
        if (out) {
          says = 'Your circle is no longer in this blend'.t;
          what = Text(says, maxLines: 1, overflow: TextOverflow.ellipsis, style: ink3);
        } else if (!blended) {
          says = 'Open to blend. No other circle yet: invite one'.t;
          what = Text(says, maxLines: 1, overflow: TextOverflow.ellipsis, style: ink3);
        } else {
          // Said in words, your own circle first, one more beside it, the rest behind "more" (GMFB-86, @jerbo, Windows
          // 0.12.97: "Have the blends be more comprehensible ... have it say "Blend chat with: *two options* then have a
          // drop down menu with the rest of the chats its blended with. Ideally the first option in the options shown is
          // the server you are on").
          final mine = blends.tagFor(channel)?.id;
          final ordered = [...members.where((m) => m.id == mine), ...members.where((m) => m.id != mine)];
          final shown = ordered.take(2).toList();
          final rest = ordered.skip(2).toList();
          says = '${'Blend chat with:'.t} ${ordered.map((m) => m.name).join(', ')}';
          what = Row(children: [
            Text('Blend chat with:'.t, key: const ValueKey('blend-strip-says'), style: ink3),
            SizedBox(width: t.space(1) + 2),
            // Each tag given room by its name's length, so a short one leaves none unused while a long one is cut.
            for (final (i, m) in shown.indexed) ...[if (i > 0) SizedBox(width: t.space(1)), Flexible(flex: m.name.length.clamp(1, 40) + 4, child: CircleTagChip(tag: m.tag, small: true))],
            if (rest.isNotEmpty) ...[SizedBox(width: t.space(1)), BlendMoreCircles(circles: [for (final m in rest) m.tag])],
          ]);
        }
        return GlacierPressable(
          key: const ValueKey('blend-strip'),
          onPressed: () {
            final h = blends.hostOf(seed);
            if (!blended && !out && h != null) {
              unawaited(showInviteCircle(context, h.circle, seed, circles: circles));
            } else {
              unawaited(showBlendDrawer(context, channel, circles: circles));
            }
          },
          semanticLabel: says,
          builder: (context, state) => Container(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(1) + 2, t.space(3), t.space(1) + 2),
            decoration: BoxDecoration(
              color: state.pressed || state.hovered ? t.color('app-paper-2') : null,
              border: Border(bottom: BorderSide(color: t.color('app-rule'), width: t.len('glacier-hairline'))),
            ),
            child: Row(children: [
              Opacity(opacity: out ? 0.45 : 1, child: const BlendMark(size: 16)),
              SizedBox(width: t.space(2)),
              Expanded(child: ExcludeSemantics(child: what)),
              SizedBox(width: t.space(2)),
              AppIcon(Lucide.chevronRight, size: 14, color: t.color('app-ink-3')),
            ]),
          ),
        );
      },
    );
  }
}

/// The circles of a blend past the two its strip names (GMFB-86): "2 more" with a down arrow, pressed for a list of
/// them, each its tag.
class BlendMoreCircles extends StatelessWidget {
  const BlendMoreCircles({super.key, required this.circles});
  final List<BlendTag> circles;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final words = '{n} more'.tf({'n': '${circles.length}'});
    return GlacierPopover(
      placement: Placement.bottomStart,
      ariaLabel: 'The other circles in this blend'.t,
      padding: EdgeInsets.all(t.space(2)),
      trigger: (context, trigger) => GlacierPressable(
        key: const ValueKey('blend-strip-more'),
        onPressed: trigger.toggle,
        semanticLabel: words,
        builder: (context, state) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(
            color: state.hovered || state.pressed ? t.color('app-paper-3') : t.color('app-paper-2'),
            borderRadius: BorderRadius.circular(isBevelChrome(t) ? 0 : 999),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(words, style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink-2'))),
            SizedBox(width: t.space(1)),
            AppIcon(Lucide.chevronDown, size: 12, color: t.color('app-ink-3')),
          ]),
        ),
      ),
      child: Column(key: const ValueKey('blend-strip-more-list'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, c) in circles.indexed) ...[if (i > 0) SizedBox(height: t.space(1)), CircleTagChip(tag: c)],
      ]),
    );
  }
}

/// [body] with a blend's strip over it where [channel] is a blend's, and [body] itself where it isn't: under a space's
/// header, whichever page the space has (its chat, or a Files space's files).
Widget withBlendStrip(VoiceChannel channel, Widget body) =>
    channel.blend ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [BlendStrip(channel: channel), Expanded(child: body)]) : body;

/// Raises a blend's drawer over everything: what a blend is, the circles in it and who is here from each, and what this
/// device may do with it (invite a circle, leave, write as another of its circles). The one place for a blend from
/// inside its chat; before, all of it was only in the circle's settings.
Future<void> showBlendDrawer(BuildContext context, VoiceChannel channel, {Circles? circles}) => showMembersDrawer(
      context,
      title: 'Blend',
      subtitle: channel.name,
      face: const BlendBadge(size: 40),
      list: (_) => BlendDrawerList(channel: channel, circles: circles, from: context),
    );

/// The drawer's list.
class BlendDrawerList extends StatelessWidget {
  const BlendDrawerList({super.key, required this.channel, this.circles, this.from});
  final VoiceChannel channel;
  final Circles? circles;

  /// Where the drawer was raised from: what it opens next is raised from there, once it has gone.
  final BuildContext? from;

  @override
  Widget build(BuildContext context) {
    final cs = circles ?? Circles.instance;
    final room = Voice.instance.heldHangout(channel);
    return ListenableBuilder(
      listenable: Listenable.merge([cs, ?room]),
      builder: (context, _) {
        final t = context.tokens;
        final blends = cs.blends;
        final seed = channel.seed;
        final members = blends.membersOf(seed);
        final here = room == null ? const <String, int>{} : blendHereByCircle(room);
        final host = blends.hostOf(seed);
        final guests = blends.guestsOf(seed);
        final mine = blends.circlesHere(seed);
        final from = blends.speaksFrom(seed);
        final myTag = room?.blendTag?.call();
        final out = blends.outOf(seed);
        final soft = pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'));
        final raise = this.from ?? context;
        void then(void Function(BuildContext context) what) {
          Navigator.of(context).pop();
          if (raise.mounted) what(raise);
        }

        return ListView(
          shrinkWrap: true,
          padding: EdgeInsetsDirectional.fromSTEB(DrawerHead.gutter(t), t.space(3), DrawerHead.gutter(t), t.space(4)),
          children: [
            if (out)
              SettingsCallout(child: Text(blendOutWords(from?.name), key: const ValueKey('blend-drawer-out')))
            else ...[
              Tr('A blend is a space several circles share: one chat and one call. Each message shows the circle it\'s from.', style: soft),
              SizedBox(height: t.space(2)),
              Tr('The host circle\'s admins can moderate everyone. Each circle\'s admins moderate their own people.', style: soft),
            ],
            SizedBox(height: t.space(5)),
            PaneSection(
              title: 'Circles',
              children: [
                for (final m in members)
                  SettingRowBox(
                    key: ValueKey('blend-drawer-circle-${m.id}'),
                    child: Row(children: [
                      CircleTagChip(tag: m.tag),
                      SizedBox(width: t.space(2)),
                      if (m.id == blendHostId) Tr('Host', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                      if (m.id == myTag?.id) ...[if (m.id == blendHostId) Text(' · ', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))), Tr('Yours', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))],
                      const Spacer(),
                      Text(
                        switch (here[m.id] ?? 0) { 0 => 'Nobody here now'.t, 1 => 'One here now'.t, final n => '{n} here now'.tf({'n': n}) },
                        style: pageText(t, t.fontSize('xs'), color: t.color((here[m.id] ?? 0) > 0 ? 'app-ink-2' : 'app-ink-3')),
                      ),
                    ]),
                  ),
              ],
            ),
            // In more than one of its circles: which this device writes from.
            if (!out && mine.length > 1 && from != null) ...[
              SizedBox(height: t.space(5)),
              PaneSection(children: [
                SettingRow(
                  key: const ValueKey('blend-drawer-as'),
                  icon: AppIcon(Lucide.penLine, size: 18),
                  label: 'Writing as',
                  hint: const Tr('You\'re in more than one of this blend\'s circles'),
                  value: Text(from.name),
                  pressIsMenu: true,
                  onPress: () => then((c) => pickBlendCircle(c, channel, circles: circles)),
                ),
              ]),
            ],
            if (host != null && cs.can(host.circle, CirclePerm.spaces)) ...[
              SizedBox(height: t.space(5)),
              PaneSection(children: [
                SettingRow(
                  key: const ValueKey('blend-drawer-invite'),
                  icon: const BlendMark(size: 18),
                  label: 'Invite a circle',
                  hint: Text(
                    host.host.waiting.isEmpty
                        ? (host.host.roomForMore ? 'Another circle shares this space'.t : 'The blend is full: {n} circles, yours among them.'.tf({'n': blendCirclesMax}))
                        : (host.host.waiting.length == 1 ? 'One invite is waiting'.t : '{n} invites are waiting'.tf({'n': host.host.waiting.length})),
                  ),
                  onPress: () => then((c) => unawaited(showInviteCircle(c, host.circle, seed, circles: circles))),
                ),
              ]),
            ],
            for (final g in guests)
              if (cs.can(g.circle, CirclePerm.spaces)) ...[
                SizedBox(height: t.space(5)),
                PaneSection(children: [
                  SettingRow(
                    key: ValueKey('blend-drawer-leave-${g.circle.seed}'),
                    icon: AppIcon(Lucide.logOut, size: 18),
                    label: out ? 'Remove it from the list'.t : 'Leave the blend'.t,
                    hint: Text(out ? 'It goes from the circle\'s list'.t : 'It goes from the circle\'s list. The others carry on.'.t),
                    value: Text(g.circle.name),
                    pressIsMenu: !out,
                    onPress: () => then((c) => out ? unawaited(leaveBlend(c, g.circle, seed, circles: circles)) : confirmLeaveBlend(c, g.circle, channel.name, seed, circles: circles)),
                  ),
                ]),
              ],
          ],
        );
      },
    );
  }
}

/// What a circle taken out of a blend is told, wherever it is told: in the composer's place, in the blend's drawer and
/// in the space's settings.
String blendOutWords(String? circle) =>
    '{circle} is no longer in this blend. Nothing new reaches you here, and nothing you write would reach the others.'.tf({'circle': circle ?? 'Your circle'.t});

/// Asks first, then takes [circle] out of the blend [seed].
void confirmLeaveBlend(BuildContext context, Circle circle, String name, String seed, {Circles? circles}) {
  showChoices(context, title: 'Take {circle} out of {blend}?'.tf({'circle': circle.name, 'blend': name}), choices: [
    Choice('Leave the blend', Lucide.logOut, () => unawaited(leaveBlend(context, circle, seed, circles: circles)), danger: true),
  ]);
}

/// Takes [circle] out of the blend [seed], and says so where it couldn't.
Future<void> leaveBlend(BuildContext context, Circle circle, String seed, {Circles? circles}) async {
  final cs = circles ?? Circles.instance;
  final ok = await cs.blends.leave(cs.bySeed(circle.seed) ?? circle, seed);
  if (!ok && context.mounted) toast(context, 'Couldn\'t change the blend'.t, tone: GlacierToastTone.danger);
}

/// Which of this device's circles to write from in a blend more than one of them is in: chosen, the blend is opened
/// from that circle, whose roles and tag then hold.
void pickBlendCircle(BuildContext context, VoiceChannel channel, {Circles? circles}) {
  final cs = circles ?? Circles.instance;
  final blends = cs.blends;
  final now = blends.speaksFrom(channel.seed);
  showChoices(context, title: 'Writing as'.t, choices: [
    for (final c in blends.circlesHere(channel.seed))
      Choice(c.name, c.seed == now?.seed ? Lucide.check : Lucide.circle, () {
        final s = c.space(channel.seed);
        if (s == null) return;
        blends.speakFrom(c, channel.seed);
        // The blend as that circle has it: its list beside it, its roles over it.
        final shell = AppShell.maybeOf(context) ?? AppShellState.live;
        if (shell != null && shell.mounted) shell.openSpace(c.channelOf(s));
      }),
  ]);
}

/// Beside the composer in a blend, for someone in more than one of its circles: which circle they write as, and a
/// press to change it. Nothing for anyone in one circle, whose tag can only be that one's.
class BlendWritingAs extends StatelessWidget {
  const BlendWritingAs({super.key, required this.room, this.circles});
  final HangoutRoom room;
  final Circles? circles;

  @override
  Widget build(BuildContext context) {
    final cs = circles ?? Circles.instance;
    return ListenableBuilder(
      listenable: cs,
      builder: (context, _) {
        final blends = cs.blends;
        final seed = room.channel.seed;
        if (!room.channel.blend || blends.circlesHere(seed).length < 2) return const SizedBox.shrink();
        final tag = room.blendTag?.call();
        if (tag == null) return const SizedBox.shrink();
        final t = context.tokens;
        return Padding(
          padding: EdgeInsetsDirectional.only(start: t.space(1), bottom: t.space(1)),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: GlacierPressable(
              key: const ValueKey('blend-writing-as'),
              onPressed: () => pickBlendCircle(context, room.channel, circles: circles),
              semanticLabel: '${'Writing as'.t} ${tag.name}',
              builder: (context, state) => Row(mainAxisSize: MainAxisSize.min, children: [
                Tr('Writing as', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                SizedBox(width: t.space(1) + 2),
                CircleTagChip(tag: tag, small: true),
                SizedBox(width: t.space(1)),
                AppIcon(Lucide.chevronDown, size: 12, color: t.color('app-ink-3')),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// In the composer's place in a blend this device's circle is no longer in: said plainly, since what was written there
/// looked sent and reached nobody. Whoever manages the circle's spaces can take the space off its list from here.
class BlendOutFoot extends StatelessWidget {
  const BlendOutFoot({super.key, required this.channel, this.circles});
  final VoiceChannel channel;
  final Circles? circles;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final cs = circles ?? Circles.instance;
    final blends = cs.blends;
    final circle = blends.speaksFrom(channel.seed) ?? cs.circleOf(channel);
    final may = circle != null && circle.space(channel.seed)?.blendGuest != null && cs.can(circle, CirclePerm.spaces);
    return Column(key: const ValueKey('blend-out-foot'), mainAxisSize: MainAxisSize.min, children: [
      Text(
        blendOutWords(circle?.name),
        textAlign: TextAlign.center,
        style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3')),
      ),
      if (may) ...[
        SizedBox(height: t.space(2)),
        GlacierPressable(
          key: const ValueKey('blend-out-remove'),
          onPressed: () => unawaited(leaveBlend(context, circle, channel.seed, circles: circles)),
          semanticLabel: 'Remove it from the list'.t,
          builder: (context, state) => Container(
            padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
            decoration: BoxDecoration(color: t.color(state.pressed || state.hovered ? 'app-rule' : 'app-paper-3'), borderRadius: BorderRadius.circular(isBevelChrome(t) ? 0 : t.radius('full'))),
            child: Tr('Remove it from the list', style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color('app-ink'))),
          ),
        ),
      ],
    ]);
  }
}

/// A space's part in a blend, in its settings: for its host, opening it to blend and closing it, the circles in it and
/// the invites waiting, and inviting more; for a guest, the host and the circles in it, and leaving.
class BlendSection extends StatelessWidget {
  const BlendSection({super.key, required this.circle, required this.space});
  final Circle circle;
  final CircleSpace space;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final circles = Circles.instance;
    final blends = circles.blends;
    final edit = circles.can(circle, CirclePerm.spaces);
    final host = space.blendHost, guest = space.blendGuest;
    final members = blends.membersOf(space.seed);

    Future<void> act(Future<bool> Function() what, String failed) async {
      final ok = await what();
      if (!ok && context.mounted) toast(context, failed, tone: GlacierToastTone.danger);
    }

    if (guest != null) {
      final out = blends.outOf(space.seed);
      return PaneSection(
        title: 'Blend',
        description: Text(out ? blendOutWords(circle.name) : 'Shared with other circles. {host} hosts it; everyone\'s messages show the circle they write from.'.tf({'host': guest.hostName})),
        children: [
          SettingRow(key: const ValueKey('blend-host'), icon: const BlendMark(size: 18), label: 'Hosted by', value: Text(guest.hostName)),
          for (final m in members.skip(1)) SettingRowBox(child: Row(children: [CircleTagChip(tag: m.tag), const Spacer()])),
          if (edit)
            SettingRow(
              key: const ValueKey('blend-leave'),
              icon: AppIcon(Lucide.logOut, size: 18),
              label: out ? 'Remove it from the list' : 'Leave the blend',
              hint: Text(out ? 'It goes from the circle\'s list'.t : 'It goes from the circle\'s list. The others carry on.'.t),
              pressIsMenu: !out,
              onPress: () => out ? unawaited(leaveBlend(context, circle, space.seed)) : confirmLeaveBlend(context, circle, space.name, space.seed),
            ),
        ],
      );
    }

    if (host == null) {
      return PaneSection(
        title: 'Blend',
        description: const Tr('Share this space with other circles: one chat and one call for all of them, each message tagged with the circle it\'s from.'),
        children: [
          SettingRow(
            key: const ValueKey('blend-on'),
            icon: const BlendMark(size: 18),
            label: 'Open to blend',
            hint: const Tr('Then invite a circle: it shows as a blend once one is in'),
            control: GlacierSwitch(
              checked: false,
              disabled: !edit,
              ariaLabel: 'Open to blend'.t,
              // Opened, and straight on to who to invite: one step, as the space's menu does it.
              onCheckedChange: (on) async {
                final ok = await blends.enable(circles.bySeed(circle.seed) ?? circle, space.seed);
                if (!context.mounted) return;
                if (!ok) return toast(context, 'Couldn\'t open {space} to blend'.tf({'space': space.name}), tone: GlacierToastTone.danger);
                unawaited(showInviteCircle(context, circles.bySeed(circle.seed) ?? circle, space.seed));
              },
            ),
          ),
        ],
      );
    }

    final joined = host.joined, waiting = host.waiting;
    return PaneSection(
      title: 'Blend',
      description: Text('Up to {n} circles can share one blend, yours among them.'.tf({'n': blendCirclesMax})),
      children: [
        SettingRow(
          key: const ValueKey('blend-on'),
          icon: const BlendMark(size: 18),
          label: 'Open to blend',
          hint: const Tr('Turning it off takes every other circle out.'),
          control: GlacierSwitch(
            checked: true,
            disabled: !edit,
            ariaLabel: 'Open to blend'.t,
            onCheckedChange: (on) => showChoices(context, title: 'End the blend? Every other circle is taken out of {space}.'.tf({'space': space.name}), choices: [
              Choice('End the blend', Lucide.x, () => act(() => blends.disable(circles.bySeed(circle.seed) ?? circle, space.seed), 'Couldn\'t change the blend'.t), danger: true),
            ]),
          ),
        ),
        SettingRowBox(child: Row(children: [CircleTagChip(tag: BlendTag(id: blendHostId, name: circle.name, hue: circle.hue)), SizedBox(width: t.space(2)), Tr('Host', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))])),
        for (final g in joined)
          SettingRow(
            key: ValueKey('blend-circle-${g.id}'),
            icon: GlacierScope(attrs: {'hue': g.hue}, child: Builder(builder: (context) => Container(width: 10, height: 10, decoration: BoxDecoration(color: settingsHue(context.tokens), shape: BoxShape.circle)))),
            label: g.name,
            hint: const Tr('In the blend'),
            pressIsMenu: true,
            onPress: !edit
                ? null
                : () => showChoices(context, title: '${g.name} · ${space.name}', choices: [
                      Choice('Take {circle} out'.tf({'circle': g.name}), Lucide.userMinus, () => act(() => blends.removeCircle(circles.bySeed(circle.seed) ?? circle, space.seed, g.id), 'Couldn\'t change the blend'.t), danger: true),
                    ]),
          ),
        // The invites nobody has taken up yet: who each went to, when, and when it lapses.
        for (final g in waiting)
          SettingRow(
            key: ValueKey('blend-circle-${g.id}'),
            icon: AppIcon(g.to.isEmpty ? Lucide.link : Lucide.send, size: 18),
            label: blendInviteFor(g),
            hint: Text(blendInviteLine(g)),
            pressIsMenu: true,
            onPress: !edit
                ? null
                : () => showChoices(context, title: 'An invite into {blend}'.tf({'blend': space.name}), choices: [
                      if (blends.inviteOf(space.seed, g.id) case final inv?) Choice('Show the link', Lucide.link, () => showBlendInviteLink(context, inv)),
                      Choice('Call it back', Lucide.x, () => act(() => blends.removeCircle(circles.bySeed(circle.seed) ?? circle, space.seed, g.id), 'Couldn\'t change the blend'.t), danger: true, hint: 'Nobody can use it after'),
                    ]),
          ),
        if (edit)
          SettingRow(
            key: const ValueKey('blend-invite'),
            icon: AppIcon(Lucide.plus, size: 18),
            label: 'Invite a circle',
            hint: Text(host.roomForMore ? 'One of your circles, a friend, or a link'.t : 'The blend is full: {n} circles, yours among them.'.tf({'n': blendCirclesMax})),
            onPress: !host.roomForMore ? null : () => unawaited(showInviteCircle(context, circles.bySeed(circle.seed) ?? circle, space.seed)),
          ),
      ],
    );
  }
}

/// Taking a blend's invite up in a circle's New space page: the code pasted, what it is said, and the button.
class JoinBlendSection extends StatefulWidget {
  const JoinBlendSection({super.key, required this.circle, this.section, this.onJoined});
  final Circle circle;
  final String? section;
  final VoidCallback? onJoined;

  @override
  State<JoinBlendSection> createState() => _JoinBlendSectionState();
}

class _JoinBlendSectionState extends State<JoinBlendSection> {
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join(BlendInvite inv) async {
    setState(() => _busy = true);
    final c = Circles.instance.bySeed(widget.circle.seed) ?? widget.circle;
    final ok = await Circles.instance.blends.accept(c, inv, section: widget.section?.trim().isEmpty ?? true ? null : widget.section!.trim());
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return toast(context, 'Couldn\'t add the blend', tone: GlacierToastTone.danger);
    toast(context, '${inv.name} added: ${c.name} is in the blend');
    widget.onJoined?.call();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final inv = BlendInvite.parse(_code.text);
    final c = Circles.instance.bySeed(widget.circle.seed) ?? widget.circle;
    final why = inv == null ? null : Circles.instance.blends.whyNot(c, inv);
    return PaneSection(
      title: 'Join a blend',
      description: const Tr('A blend is a space shared by several circles. Paste the invite another circle\'s admin gave you to bring this circle in.'),
      children: [
        SettingRowBox(
          child: Row(children: [
            const BlendBadge(size: 28),
            SizedBox(width: t.space(2)),
            Expanded(child: GlacierInput(key: const ValueKey('join-blend-code'), controller: _code, placeholder: 'Paste a blend invite'.t, ariaLabel: 'Blend invite', size: GlacierFieldSize.md)),
          ]),
        ),
        if (_code.text.trim().isNotEmpty && inv == null) SettingRowBox(child: Text('That isn\'t a blend invite.', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3')))),
        if (inv != null) ...[
          SettingRow(
            key: const ValueKey('join-blend-what'),
            icon: const BlendMark(size: 18),
            label: inv.name,
            hint: Text('${switch (inv.kind) { SpaceKind.voice => 'Chat and voice', SpaceKind.text => 'Texting', SpaceKind.files => 'Files', SpaceKind.open => 'Open space' }}, hosted by ${inv.hostName}'),
          ),
          if (why != null) SettingRowBox(child: Text(why, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3')))),
          SettingRow(
            key: const ValueKey('join-blend-add'),
            icon: AppIcon(Lucide.plus, size: 18),
            label: _busy ? 'Adding…' : 'Add the blend to ${c.name}',
            onPress: _busy || why != null ? null : () => _join(inv),
          ),
        ],
      ],
    );
  }
}
