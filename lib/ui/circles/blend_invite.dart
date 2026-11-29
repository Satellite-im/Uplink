/// Getting another circle into a blend, and taking an invite up (Matt, 2026-11-29: "find ways to make it more intuitive
/// to use and ways to send blend invites cleanly"; lib/circles/blends.dart).
///
/// - [showInviteCircle] is the host's drawer, built as the Invite people drawer is: another circle of one's own brought
///   in at a press (no code), a friend in the app sent an invite of their own, and for anyone else a link, its QR code
///   or the share sheet. Each of these makes its own invite as it is used, so nobody keeps count of one per circle; the
///   invites still waiting are listed with who each went to, when, and when it lapses.
/// - [showBlendOffer] is the other side: the blend, who hosts it and who invited, and this device's circles to choose
///   which to bring in. [openBlendInvite] raises it for an invite's link, wherever the link was opened or pasted.
/// - [BlendLinkCard] is an invite's link in a chat: a card with that button, in place of a long line of letters.
library;

import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../art/lucide_more.dart';
import '../../circles/circles.dart';
import '../../desktop/ui/qr.dart';
import '../../friends/buddies.dart';
import '../../kit/settings_kit.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../../sms.dart' show Sms;
import '../../voice/voice.dart' show VoiceChannel;
import '../common.dart';
import '../dialup/bevel.dart';
import '../drawer_head.dart';
import '../ripple_avatar.dart';
import '../shell.dart';
import 'blend_ui.dart';
import 'circle_face.dart';
import 'circle_invite_card.dart' show circleLinkElsewhere;
import 'circle_screen.dart' show openCircleSpace;
import 'members_drawer.dart' show showMembersDrawer;

/// When an invite was made, as its row says: "Today", "Yesterday", "3 days ago".
String blendInviteAge(BlendCircle g, {int? now}) {
  if (g.made <= 0) return '';
  final days = ((now ?? DateTime.now().millisecondsSinceEpoch) - g.made) ~/ Duration.millisecondsPerDay;
  return days <= 0 ? 'Today'.t : (days == 1 ? 'Yesterday'.t : '{n} days ago'.tf({'n': days}));
}

/// When an invite nobody has taken up lapses: "lapses in 6 days".
String blendInviteLapse(BlendCircle g, {int? now}) {
  final left = g.daysLeft(now ?? DateTime.now().millisecondsSinceEpoch);
  return left <= 0 ? 'lapses today'.t : (left == 1 ? 'lapses tomorrow'.t : 'lapses in {n} days'.tf({'n': left}));
}

/// The line under an invite that waits: "Today · lapses in 7 days".
String blendInviteLine(BlendCircle g, {int? now}) => [blendInviteAge(g, now: now), blendInviteLapse(g, now: now)].where((w) => w.isNotEmpty).join(' · ');

/// Who an invite that waits is for, as its row is named: the friend or circle it went to, or "A link".
String blendInviteFor(BlendCircle g) => g.to.isEmpty ? 'A link'.t : g.to;

/// Raises the Invite a circle drawer for the blend [seed] that [circle] hosts, over everything.
Future<void> showInviteCircle(BuildContext context, Circle circle, String seed, {Buddies? buddies, Circles? circles}) => showMembersDrawer(
      context,
      title: 'Invite a circle',
      subtitle: circle.space(seed)?.name,
      face: const BlendBadge(size: 40),
      list: (_) => InviteCircleList(circle: circle.seed, seed: seed, buddies: buddies, circles: circles),
    );

/// One invite's link to hand over again: copied, shared, or shown as a QR code for a camera across the table.
void showBlendInviteLink(BuildContext context, BlendInvite inv) {
  showChoices(
    context,
    title: 'An invite into {blend}'.tf({'blend': inv.name}),
    header: Builder(builder: (context) {
      final t = context.tokens;
      return Padding(
        padding: EdgeInsets.only(bottom: t.space(3)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Semantics(label: 'The invite link, as a QR code'.t, child: ExcludeSemantics(child: QrView(data: inv.link, size: 184, radius: isBevelChrome(t) ? 0 : 14))),
          SizedBox(height: t.space(3)),
          Tr('A link brings in one circle, and lapses after a week if nobody takes it up.', textAlign: TextAlign.center, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
        ]),
      );
    }),
    choices: [
      Choice('Copy an invite link', Lucide.copy, () {
        unawaited(Clipboard.setData(ClipboardData(text: inv.link)));
        toast(context, 'Invite link copied'.t);
      }),
      if (!Sms.browser) Choice('Share…', Lucide.share2, () => unawaited(Sms.instance.shareText(inv.name, inv.words).catchError((_) {}))),
    ],
  );
}

/// The drawer's list: this device's other circles, friends in the app, the link, and the invites still waiting.
class InviteCircleList extends StatefulWidget {
  const InviteCircleList({super.key, required this.circle, required this.seed, this.buddies, this.circles});

  /// The host circle's seed, and the space's.
  final String circle;
  final String seed;

  /// For a test: the friends to offer and the circles to act on; the app's own otherwise.
  final Buddies? buddies;
  final Circles? circles;

  @override
  State<InviteCircleList> createState() => _InviteCircleListState();
}

class _InviteCircleListState extends State<InviteCircleList> {
  /// What is being done now, by its row: the row waits, and a second press does nothing.
  final Set<String> _busy = {};

  /// The friends sent an invite while the drawer has been open.
  final Set<String> _sent = {};

  /// The invite the link, the QR code and the share sheet hand out: made the first time one of them is asked for, and
  /// the same for all three while nobody has taken it up.
  BlendInvite? _link;
  bool _qr = false;

  Circles get _circles => widget.circles ?? Circles.instance;
  Buddies get _buddies => widget.buddies ?? Buddies.instance;

  Future<void> _do(String key, Future<void> Function() what) async {
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));
    try {
      await what();
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<BlendInvite?> _linkInvite(Circle host) async {
    final had = _link;
    if (had != null && (_circles.blends.hostOf(widget.seed)?.host.byId(had.id)?.pending ?? false)) return had;
    final inv = await _circles.blends.invite(_circles.bySeed(host.seed) ?? host, widget.seed);
    if (!mounted) return inv;
    if (inv == null) toast(context, 'Couldn\'t make an invite'.t, tone: GlacierToastTone.danger);
    setState(() => _link = inv);
    return inv;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Listenable.merge([_circles, _buddies]),
      builder: (context, _) {
        final blends = _circles.blends;
        final h = blends.hostOf(widget.seed);
        final pad = EdgeInsetsDirectional.fromSTEB(DrawerHead.gutter(t), t.space(3), DrawerHead.gutter(t), t.space(4));
        final soft = pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'));
        if (h == null || h.circle.seed != widget.circle) {
          return Padding(padding: pad, child: Tr('This space is no longer open to blend.', style: soft));
        }
        final host = h.circle;
        final edit = _circles.can(host, CirclePerm.spaces);
        final full = h.host.room <= 0;
        final off = full || !edit;
        final others = [for (final c in _circles.all) if (c.seed != host.seed) c];
        final friends = _buddies.roomFriends;
        final waiting = h.host.waiting;
        final link = _link;
        final gap = SizedBox(height: t.space(5));
        return ListView(
          shrinkWrap: true,
          padding: pad,
          children: [
            Text(
              !edit
                  ? 'Only people who can manage {circle}\'s spaces can invite a circle.'.tf({'circle': host.name})
                  : full
                      ? 'The blend is full: {n} circles, yours among them.'.tf({'n': blendCirclesMax})
                      : 'Each invite brings in one circle, with its people. Everyone\'s messages show the circle they\'re from.'.t,
              key: const ValueKey('invite-circle-intro'),
              style: soft,
            ),
            gap,
            if (others.isNotEmpty) ...[
              PaneSection(
                title: 'Your circles',
                children: [
                  for (final c in others)
                    _ownRow(context, host: host, guest: c, blend: h.space.name, off: off),
                ],
              ),
              gap,
            ],
            PaneSection(
              title: 'Friends on Uplink',
              description: const Tr('They choose which of their circles to bring.'),
              children: [
                if (friends.isEmpty) SettingRowBox(child: Tr('No friends in the app yet. Send a link instead.', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3')))),
                for (final f in friends)
                  SettingRow(
                    key: ValueKey('invite-circle-friend-${f.id}'),
                    icon: RippleAvatar(name: f.shown, level: 0, size: 30),
                    label: f.shown,
                    hint: _sent.contains(f.id) ? const Tr('Invite sent') : null,
                    value: _busy.contains('f:${f.id}') ? const Tr('Sending…') : null,
                    disabled: off,
                    onPress: off || _sent.contains(f.id)
                        ? null
                        : () => _do('f:${f.id}', () async {
                              final missed = await blends.sendInvites(_circles.bySeed(host.seed) ?? host, widget.seed, [f]);
                              if (!context.mounted) return;
                              if (missed.isEmpty) {
                                setState(() => _sent.add(f.id));
                                toast(context, 'Invite sent'.t);
                              } else {
                                toast(context, 'Couldn\'t reach {name}. Try again in a moment, or send a link.'.tf({'name': f.shown}), tone: GlacierToastTone.danger);
                              }
                            }),
                  ),
              ],
            ),
            gap,
            PaneSection(
              title: 'Anyone else',
              footer: const Tr('A link brings in one circle, and lapses after a week if nobody takes it up.'),
              children: [
                SettingRow(
                  key: const ValueKey('invite-circle-copy'),
                  icon: AppIcon(Lucide.copy, size: 18),
                  label: 'Copy an invite link',
                  disabled: off,
                  onPress: off
                      ? null
                      : () => _do('copy', () async {
                            final inv = await _linkInvite(host);
                            if (inv == null) return;
                            await Clipboard.setData(ClipboardData(text: inv.link));
                            if (context.mounted) toast(context, 'Invite link copied'.t);
                          }),
                ),
                SettingRow(
                  key: const ValueKey('invite-circle-qr'),
                  icon: AppIcon(LucideMore.qrCode, size: 18),
                  label: _qr ? 'Hide the QR code'.t : 'Show a QR code'.t,
                  disabled: off && !_qr,
                  onPress: off && !_qr
                      ? null
                      : () => _do('qr', () async {
                            if (_qr) return setState(() => _qr = false);
                            final inv = await _linkInvite(host);
                            if (inv != null && mounted) setState(() => _qr = true);
                          }),
                ),
                if (!Sms.browser)
                  SettingRow(
                    key: const ValueKey('invite-circle-share'),
                    icon: AppIcon(Lucide.share2, size: 18),
                    label: 'Share…',
                    disabled: off,
                    onPress: off
                        ? null
                        : () => _do('share', () async {
                              final inv = await _linkInvite(host);
                              if (inv != null) await Sms.instance.shareText(inv.name, inv.words).catchError((_) {});
                            }),
                  ),
                if (_qr && link != null)
                  SettingRowBox(
                    child: Center(
                      child: Semantics(
                        label: 'The invite link, as a QR code'.t,
                        child: ExcludeSemantics(child: QrView(key: const ValueKey('invite-circle-qr-code'), data: link.link, size: 184, radius: isBevelChrome(t) ? 0 : 14)),
                      ),
                    ),
                  ),
              ],
            ),
            if (waiting.isNotEmpty) ...[
              gap,
              DrawerHeading('Waiting · {n}'.tf({'n': waiting.length})),
              PaneSection(
                children: [
                  for (final g in waiting)
                    SettingRow(
                      key: ValueKey('invite-circle-waiting-${g.id}'),
                      icon: AppIcon(g.to.isEmpty ? Lucide.link : Lucide.send, size: 18),
                      label: blendInviteFor(g),
                      hint: Text(blendInviteLine(g)),
                      pressIsMenu: true,
                      onPress: !edit
                          ? null
                          : () => showChoices(context, title: 'An invite into {blend}'.tf({'blend': h.space.name}), choices: [
                                if (blends.inviteOf(widget.seed, g.id) case final inv?) Choice('Show the link', Lucide.link, () => showBlendInviteLink(context, inv)),
                                Choice('Call it back', Lucide.x, () async {
                                  final ok = await blends.removeCircle(_circles.bySeed(host.seed) ?? host, widget.seed, g.id);
                                  if (!ok && context.mounted) toast(context, 'Couldn\'t change the blend'.t, tone: GlacierToastTone.danger);
                                }, danger: true, hint: 'Nobody can use it after'),
                              ]),
                    ),
                ],
              ),
            ],
            if (edit && !full) ...[
              SizedBox(height: t.space(3)),
              Text(
                h.host.room == 1 ? 'Room for one more circle.'.t : 'Room for {n} more circles.'.tf({'n': h.host.room}),
                key: const ValueKey('invite-circle-room'),
                style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
              ),
            ],
          ],
        );
      },
    );
  }

  /// Another circle of this device's: brought in at a press where its spaces may be managed from here.
  Widget _ownRow(BuildContext context, {required Circle host, required Circle guest, required String blend, required bool off}) {
    final inIt = guest.space(widget.seed) != null;
    final can = _circles.can(guest, CirclePerm.spaces);
    final key = 'c:${guest.seed}';
    final may = !inIt && can && !off;
    return SettingRow(
      key: ValueKey('invite-circle-own-${guest.seed}'),
      icon: CircleFace.of(guest, size: 30),
      label: guest.name,
      hint: inIt ? const Tr('In the blend') : (can ? const Tr('Bring it in now') : const Tr('Its admins bring it in: send one of them an invite')),
      value: _busy.contains(key) ? const Tr('Adding…') : null,
      disabled: !may,
      onPress: !may
          ? null
          : () => _do(key, () async {
                final ok = await _circles.blends.bringIn(_circles.bySeed(host.seed) ?? host, widget.seed, _circles.bySeed(guest.seed) ?? guest);
                if (!context.mounted) return;
                toast(
                  context,
                  ok ? '{circle} is in {blend}'.tf({'circle': guest.name, 'blend': blend}) : 'Couldn\'t change the blend'.t,
                  tone: ok ? GlacierToastTone.neutral : GlacierToastTone.danger,
                );
              }),
    );
  }
}

// --- taking an invite up -------------------------------------------------------------------------------------------------

/// The invite in [text] (its link alone or among other words) opened: the blend itself where a circle of this device's
/// took this very invite up already, else the sheet to choose which circle to bring in. False where [text] holds none.
bool openBlendInvite(BuildContext context, String text, {String from = '', Circles? circles}) {
  final inv = BlendInvite.parse(text);
  if (inv == null) return false;
  final cs = circles ?? Circles.instance;
  final blends = cs.blends;
  final mine = blends.guestsOf(inv.seed).where((g) => g.guest.id == inv.id).firstOrNull;
  if (mine != null) {
    _openBlend(context, mine.circle.channelOf(mine.space));
    return true;
  }
  final o = blends.offer(text, from: from);
  if (o == null) return false;
  // Shown now: no banner for it as well.
  blends.seenOffer(o.id);
  unawaited(showBlendOffer(context, blends.offerOf(o.id) ?? o, circles: cs));
  return true;
}

void _openBlend(BuildContext context, VoiceChannel channel) {
  final shell = AppShell.maybeOf(context) ?? AppShellState.live;
  if (shell != null) {
    shell.openSpace(channel);
  } else {
    openCircleSpace(context, channel);
  }
}

/// Raises the sheet for [offer]: which circle to bring into the blend.
Future<void> showBlendOffer(BuildContext context, BlendOffer offer, {Circles? circles}) => showMembersDrawer(
      context,
      title: 'Bring a circle in',
      subtitle: offer.invite.name,
      face: const BlendBadge(size: 40),
      list: (drawer) => BlendOfferList(offer: offer, circles: circles, from: context),
    );

/// The sheet's list: what the blend is, then this device's circles, each to bring in or with why it can't be.
class BlendOfferList extends StatefulWidget {
  const BlendOfferList({super.key, required this.offer, this.circles, this.from});
  final BlendOffer offer;
  final Circles? circles;

  /// Where the sheet was raised from: the blend is opened from there once a circle is in it.
  final BuildContext? from;

  @override
  State<BlendOfferList> createState() => _BlendOfferListState();
}

class _BlendOfferListState extends State<BlendOfferList> {
  String? _adding;

  Circles get _circles => widget.circles ?? Circles.instance;

  Future<void> _bring(Circle c) async {
    if (_adding != null) return;
    setState(() => _adding = c.seed);
    final inv = widget.offer.invite;
    final ok = await _circles.blends.accept(_circles.bySeed(c.seed) ?? c, inv);
    if (!mounted) return;
    setState(() => _adding = null);
    if (!ok) return toast(context, 'Couldn\'t add the blend'.t, tone: GlacierToastTone.danger);
    toast(context, '{circle} is in {blend}'.tf({'circle': c.name, 'blend': inv.name}));
    Navigator.of(context).pop();
    final from = widget.from;
    final now = _circles.bySeed(c.seed);
    final space = now?.space(inv.seed);
    if (from != null && from.mounted && now != null && space != null) _openBlend(from, now.channelOf(space));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final o = widget.offer;
    final inv = o.invite;
    return ListenableBuilder(
      listenable: _circles,
      builder: (context, _) {
        final blends = _circles.blends;
        final pad = EdgeInsetsDirectional.fromSTEB(DrawerHead.gutter(t), t.space(3), DrawerHead.gutter(t), t.space(4));
        final soft = pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'));
        final away = circleLinkElsewhere(o.link, space: true);
        final lapsed = inv.lapsed(DateTime.now().millisecondsSinceEpoch);
        final circles = _circles.all;
        final any = circles.any((c) => blends.whyNot(c, inv) == null);
        return ListView(
          shrinkWrap: true,
          padding: pad,
          children: [
            Row(children: [
              CircleTagChip(tag: BlendTag(id: blendHostId, name: inv.hostName, hue: inv.hostHue)),
              SizedBox(width: t.space(2)),
              Flexible(child: Text('${spaceKindTitle(inv.kind)} · ${'hosted by {host}'.tf({'host': inv.hostName})}', maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))),
            ]),
            SizedBox(height: t.space(3)),
            if (o.from.isNotEmpty) ...[
              Text('{who} invited your circle into {blend}'.tf({'who': o.from, 'blend': inv.name}), key: const ValueKey('blend-offer-who'), style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color('app-ink'))),
              SizedBox(height: t.space(2)),
            ],
            Tr('A blend is a space several circles share: one chat and one call. Each message shows the circle it\'s from.', key: const ValueKey('blend-offer-what'), style: soft),
            SizedBox(height: t.space(2)),
            Tr('Everyone in the circle you bring in can read and write there.', style: soft),
            SizedBox(height: t.space(5)),
            if (away != null)
              SettingsCallout(child: Text(away))
            else if (lapsed)
              SettingsCallout(child: Text('This invite has lapsed. Ask {host} for a new one.'.tf({'host': inv.hostName}), key: const ValueKey('blend-offer-lapsed')))
            else if (circles.isEmpty)
              SettingsCallout(child: Tr('You\'re not in a circle yet. Make one or join one, then open this invite again: it waits under Circles.', key: const ValueKey('blend-offer-no-circle')))
            else
              PaneSection(
                title: 'Bring in',
                children: [
                  for (final c in circles)
                    () {
                      final why = blends.whyNot(c, inv);
                      return SettingRow(
                        key: ValueKey('blend-offer-circle-${c.seed}'),
                        icon: CircleFace.of(c, size: 30),
                        label: c.name,
                        hint: why == null ? null : Text(why),
                        value: _adding == c.seed ? const Tr('Adding…') : null,
                        disabled: why != null,
                        onPress: why != null || _adding != null ? null : () => _bring(c),
                      );
                    }(),
                ],
              ),
            // Nobody here may bring a circle in: the invite is passed on to someone who may.
            if (away == null && !lapsed && circles.isNotEmpty && !any) ...[
              SizedBox(height: t.space(3)),
              PaneSection(children: [
                SettingRow(
                  key: const ValueKey('blend-offer-pass-on'),
                  icon: AppIcon(Lucide.copy, size: 18),
                  label: 'Copy it for an admin',
                  hint: const Tr('Someone who manages your circle\'s spaces can open it'),
                  onPress: () {
                    unawaited(Clipboard.setData(ClipboardData(text: o.link)));
                    toast(context, 'Invite link copied'.t);
                  },
                ),
              ]),
            ],
            SizedBox(height: t.space(4)),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              BlendOfferButton(
                key: const ValueKey('blend-offer-dismiss'),
                label: 'Dismiss'.t,
                onPress: () {
                  blends.dismissOffer(o.id);
                  Navigator.of(context).pop();
                },
              ),
              SizedBox(width: t.space(2)),
              BlendOfferButton(
                key: const ValueKey('blend-offer-later'),
                label: 'Not now'.t,
                onPress: () {
                  blends.laterOffer(o.id);
                  Navigator.of(context).pop();
                },
              ),
            ]),
          ],
        );
      },
    );
  }
}

/// A quiet pill at the sheet's foot: Not now, Dismiss. Dial-Up's is a raised button that sinks while pressed.
class BlendOfferButton extends StatelessWidget {
  const BlendOfferButton({super.key, required this.label, required this.onPress, this.primary = false});
  final String label;
  final VoidCallback onPress;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GlacierPressable(
      onPressed: onPress,
      semanticLabel: label,
      builder: (context, state) {
        final pad = EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2));
        if (isBevelChrome(t)) {
          return Bevel(
            style: state.pressed ? BevelStyle.sunken : BevelStyle.raised,
            padding: pad,
            child: Text(label, style: pageText(t, t.fontSize('sm'), weight: primary ? 'bold' : 'regular', color: DialupColors.of(t).onChrome)),
          );
        }
        final fill = primary ? t.color(state.pressed ? 'app-ink-2' : 'app-ink') : t.color(state.pressed || state.hovered ? 'app-rule' : 'app-paper-3');
        return Container(
          padding: pad,
          decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(t.radius('full'))),
          child: Text(label, style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color(primary ? 'app-paper' : 'app-ink'))),
        );
      },
    );
  }
}

// --- an invite's link in a chat ---------------------------------------------------------------------------------------

/// What stands in a message where a blend's invite link is written, in place of its two hundred letters: "Invite into
/// Game Night". Null where [address] is no such link.
String? blendLinkLabel(String address) {
  final link = BlendInvite.linkIn(address);
  final inv = link == null ? null : BlendInvite.parse(link);
  return inv == null ? null : 'Invite into {blend}'.tf({'blend': inv.name});
}

/// The blend's invite link in [address], where it is one (BlendInvite.linkIn).
String? blendLinkIn(String address) => BlendInvite.linkIn(address);

/// A blend's invite in a message, under its words: the blend's mark, its name and who hosts it, and a button that raises
/// the sheet to bring a circle in ([openBlendInvite]), in place of the link's long line of letters.
class BlendLinkCard extends StatelessWidget {
  const BlendLinkCard({super.key, required this.link, this.maxWidth});
  final String link;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final inv = BlendInvite.parse(link);
    if (inv == null) return const SizedBox.shrink();
    final t = context.tokens;
    final bevel = isBevelChrome(t);
    // The button under the name, not beside it: in a narrow bubble, or a look whose letters are wide, the two side by
    // side left the name no room.
    final body = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        const BlendBadge(size: 36),
        SizedBox(width: t.space(3)),
        Flexible(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(inv.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink'))),
            Text('${'Blend'.t} · ${'hosted by {host}'.tf({'host': inv.hostName})}', maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
          ]),
        ),
      ]),
      SizedBox(height: t.space(2)),
      BlendOfferButton(key: const ValueKey('blend-link-card-open'), label: 'Bring a circle in'.t, primary: true, onPress: () => openBlendInvite(context, link)),
    ]);
    return Padding(
      key: ValueKey('blend-link-card-${inv.id}'),
      padding: EdgeInsets.only(top: t.space(1)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth ?? t.lenOf('30rem')),
        child: bevel
            ? Bevel(padding: EdgeInsets.all(t.space(2)), child: body)
            : Container(
                padding: EdgeInsets.all(t.space(3)),
                decoration: BoxDecoration(
                  color: t.color('app-paper-2'),
                  borderRadius: BorderRadius.circular(t.radius('lg')),
                  border: Border.all(color: t.color('app-rule'), width: t.len('glacier-hairline')),
                ),
                child: body,
              ),
      ),
    );
  }
}
