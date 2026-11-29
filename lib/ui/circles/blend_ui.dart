/// What a blend looks like (lib/circles/blend.dart): its mark, three circles overlapping as red, green and blue light
/// do (cyan, magenta and yellow where two meet, white where all three do), the same in every look; the tag beside a
/// name saying which circle someone speaks from; the blend's part of a space's settings; and taking an invite up.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../circles/circles.dart';
import '../../kit/semantic_colors.dart';
import '../../kit/settings_kit.dart';
import '../../kit/settings_type.dart';
import '../../sms.dart' show Sms;
import '../../voice/voice.dart' show SpaceKind;
import '../common.dart';
import '../dialup/bevel.dart';
import '../../l10n/words.dart';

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

/// The tag for [said] in the blend [seed], as its list names the circle; null where [said] is.
BlendTag? shownTag(String seed, BlendTag? said) => said == null ? null : Circles.instance.blends.shown(seed, said);

/// Shows [inv]'s link to hand to another circle's admin: copied, or shared.
void showBlendInvite(BuildContext context, BlendInvite inv) {
  final words = 'Bring your circle into ${inv.name}, a blend from ${inv.hostName} on Uplink: in your circle, choose New space, then Join a blend, and paste this.\n\n${inv.link}';
  showChoices(
    context,
    title: 'Invite a circle into ${inv.name}',
    header: Builder(builder: (context) {
      final t = context.tokens;
      return Padding(
        padding: EdgeInsets.only(bottom: t.space(3)),
        child: Text('An admin of the other circle pastes this in their circle (New space, then Join a blend). Each circle gets its own invite: make another for the next.', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
      );
    }),
    choices: [
      Choice('Copy the invite', Lucide.copy, () {
        unawaited(Clipboard.setData(ClipboardData(text: inv.link)));
        toast(context, 'Invite copied');
      }),
      if (!Sms.browser) Choice('Share…', Lucide.share2, () => unawaited(Sms.instance.shareText(inv.name, words).catchError((_) {}))),
    ],
  );
}

/// A space's part in a blend, in its settings: for its host, turning it on and off, inviting circles and taking them
/// out; for a guest, the host and the circles in it, and leaving.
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
        description: Text(out ? 'Your circle is no longer in this blend: ${guest.hostName} took it out or ended it. Nothing said there from now on reaches you.' : 'Shared with other circles. ${guest.hostName} hosts it; everyone\'s messages show the circle they write from.'),
        children: [
          SettingRow(key: const ValueKey('blend-host'), icon: const BlendMark(size: 18), label: 'Hosted by', value: Text(guest.hostName)),
          for (final m in members.skip(1)) SettingRowBox(child: Row(children: [CircleTagChip(tag: m.tag), const Spacer()])),
          if (edit)
            SettingRow(
              key: const ValueKey('blend-leave'),
              icon: AppIcon(Lucide.logOut, size: 18),
              label: 'Leave the blend',
              hint: Text('${circle.name} leaves ${space.name}; it goes from your list. The others carry on without you.'),
              onPress: () => showChoices(context, title: 'Take ${circle.name} out of ${space.name}?', choices: [
                Choice('Leave the blend', Lucide.logOut, () => act(() => blends.leave(circles.bySeed(circle.seed) ?? circle, space.seed), 'Couldn\'t leave the blend'), danger: true),
              ]),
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
            label: 'Make it a blend',
            control: GlacierSwitch(
              checked: false,
              disabled: !edit,
              ariaLabel: 'Make it a blend',
              onCheckedChange: (on) => act(() => blends.enable(circles.bySeed(circle.seed) ?? circle, space.seed), 'Couldn\'t make ${space.name} a blend'),
            ),
          ),
        ],
      );
    }

    return PaneSection(
      title: 'Blend',
      description: Text('${space.name} is shared with ${host.joined.isEmpty ? 'no other circle yet' : _count(host.joined.length)}. Up to $blendCirclesMax circles can be in one blend, yours among them.'),
      children: [
        SettingRow(
          key: const ValueKey('blend-on'),
          icon: const BlendMark(size: 18),
          label: 'Blend',
          hint: const Tr('Turning it off takes every other circle out.'),
          control: GlacierSwitch(
            checked: true,
            disabled: !edit,
            ariaLabel: 'Blend',
            onCheckedChange: (on) => showChoices(context, title: 'End the blend? Every other circle is taken out of ${space.name}.', choices: [
              Choice('End the blend', Lucide.x, () => act(() => blends.disable(circles.bySeed(circle.seed) ?? circle, space.seed), 'Couldn\'t end the blend'), danger: true),
            ]),
          ),
        ),
        SettingRowBox(child: Row(children: [CircleTagChip(tag: BlendTag(id: blendHostId, name: circle.name, hue: circle.hue)), SizedBox(width: t.space(2)), Text('Host', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))])),
        for (final g in host.circles)
          SettingRow(
            key: ValueKey('blend-circle-${g.id}'),
            icon: GlacierScope(attrs: {'hue': g.hue}, child: Builder(builder: (context) => Container(width: 10, height: 10, decoration: BoxDecoration(color: g.pending ? null : settingsHue(context.tokens), border: g.pending ? Border.all(color: context.tokens.color('app-ink-3')) : null, shape: BoxShape.circle)))),
            label: g.pending ? 'Invite not taken up yet' : g.name,
            hint: Text(g.pending ? 'Give it again, or call it back.' : 'In the blend'),
            onPress: !edit
                ? null
                : () => showChoices(context, title: g.pending ? 'An invite to ${space.name}' : '${g.name} in ${space.name}', choices: [
                      if (g.pending)
                        if (blends.inviteOf(space.seed, g.id) case final inv?) Choice('Show the invite', Lucide.link, () => showBlendInvite(context, inv)),
                      Choice(g.pending ? 'Call the invite back' : 'Take ${g.name} out', Lucide.userMinus, () => act(() => blends.removeCircle(circles.bySeed(circle.seed) ?? circle, space.seed, g.id), 'Couldn\'t change the blend'), danger: true),
                    ]),
          ),
        if (edit)
          SettingRow(
            key: const ValueKey('blend-invite'),
            icon: AppIcon(Lucide.plus, size: 18),
            label: 'Invite a circle',
            hint: Text(host.roomForMore ? 'An invite for one circle, for one of its admins to take up.' : 'The blend is full: $blendCirclesMax circles.'),
            onPress: !host.roomForMore
                ? null
                : () async {
                    final inv = await blends.invite(circles.bySeed(circle.seed) ?? circle, space.seed);
                    if (!context.mounted) return;
                    if (inv == null) return toast(context, 'Couldn\'t make an invite', tone: GlacierToastTone.danger);
                    showBlendInvite(context, inv);
                  },
          ),
      ],
    );
  }

  static String _count(int n) => n == 1 ? 'one other circle' : '$n other circles';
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
