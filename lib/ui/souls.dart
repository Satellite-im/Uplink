/// Souls, the app's points (Matt, 2026-11-19: "Build a new points system into the app called souls, right now they will
/// not have any use but I want to be able to give them out as rewards to people who submit bugs, display the points in
/// the top bar next to the feedback button with a flame icon next to them").
///
/// The relay keeps each person's souls (relay/lib/handles.dart); they are given from the admin page
/// (lib/ui/admin_page.dart) and told to the person as they are given (Me.souls, Me.gifts). Here: the count with its
/// flame in the list's top bar, and a sheet about them under it.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../analytics/analytics.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../me/locked_souls.dart';
import '../me/me.dart';
import '../net/net.dart' show Net;
import '../net/official_relays.dart' show officialRelayAt;
import 'common.dart';
import 'dialup/bevel.dart' show isBevelChrome;
import 'market/market_forms.dart' show openSettingsMe;
import 'nav_bar.dart' show HoverTip;
import 'referral_page.dart' show ReferralPage;
import 'shop_page.dart' show ShopCta, ShopPage;
import 'special_badges.dart';
import 'stardust_guide.dart' show showStardustGuide;
import 'stardust_onchain.dart';

/// Stardust's colour: a warm star-gold, pale and glowing on a dark look, deeper on a light one so it reads on white.
Color stardustGold(Tokens t) => t.isDark ? const Color(0xFFFFD978) : const Color(0xFFD69A1E);

/// Stardust's mark (Matt, 2026-11-30: "Rename "Souls" to Stardust and update the icon to be a twinkling star", then
/// "use an icon from the icon pack we're using instead of the emoji and do some effects to the icon subtly"): the
/// icon pack's sparkles in [stardustGold], washed from a paler gold at the top, with a soft glow behind it on a dark
/// look. Now and then it twinkles: a little lift and turn, the glow brightening for a moment and a glint of white
/// passing over it. Once three seconds after it is first shown (after any picture of the page is taken), then every
/// [_rest] or so, at random, and at once when the count goes up ([twinkleOn]). Never where motion is turned down, and never while it is off screen.
class SoulFlame extends StatefulWidget {
  const SoulFlame({super.key, this.size = 16, this.twinkleOn});
  final double size;

  /// Twinkles when this changes to a larger number (the count it stands beside).
  final int? twinkleOn;

  @override
  State<SoulFlame> createState() => _SoulFlameState();
}

class _SoulFlameState extends State<SoulFlame> with SingleTickerProviderStateMixin {
  late final AnimationController _twinkle = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  Timer? _next;
  bool _still = false;
  static final _random = math.Random();

  /// How long it rests between twinkles: about this, a little more or less.
  static const _rest = Duration(seconds: 7);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context) || context.tokens.reducedMotion;
    if (still == _still && (_next != null || _twinkle.isAnimating)) return;
    _still = still;
    if (still) {
      _next?.cancel();
      _next = null;
      _twinkle
        ..stop()
        ..value = 0;
    } else {
      _wait(const Duration(seconds: 3));
    }
  }

  @override
  void didUpdateWidget(SoulFlame old) {
    super.didUpdateWidget(old);
    final was = old.twinkleOn, now = widget.twinkleOn;
    if (!_still && was != null && now != null && now > was) _play();
  }

  void _wait(Duration d) {
    _next?.cancel();
    _next = Timer(d, _play);
  }

  void _play() {
    if (!mounted || _still) return;
    _twinkle.forward(from: 0).whenComplete(() {
      if (mounted && !_still) _wait(_rest + Duration(milliseconds: _random.nextInt(4000) - 2000));
    });
  }

  @override
  void dispose() {
    _next?.cancel();
    _twinkle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final gold = stardustGold(t);
    final size = widget.size;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _twinkle,
        builder: (context, child) {
          // 0 at rest, up to 1 and back in the middle of a twinkle.
          final v = math.sin(Curves.easeInOut.transform(_twinkle.value) * math.pi);
          final glow = (t.isDark ? 0.32 : 0.18) + v * (t.isDark ? 0.4 : 0.3);
          return SizedBox(
            width: size,
            height: size,
            child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
              // A soft glow round the big star (the icon's lower left), fading to nothing: drawn as a gradient, not a
              // shadow, so it is as soft on every renderer.
              Positioned(
                left: size * (0.44 - 0.6 - v * 0.1),
                top: size * (0.56 - 0.6 - v * 0.1),
                width: size * (1.2 + v * 0.2),
                height: size * (1.2 + v * 0.2),
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [gold.withValues(alpha: glow), gold.withValues(alpha: glow * 0.35), gold.withValues(alpha: 0)], stops: const [0, 0.45, 1]),
                    ),
                  ),
                ),
              ),
              Transform.rotate(
                angle: v * 0.22,
                child: Transform.scale(
                  scale: 1 + v * 0.15,
                  child: ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: (r) {
                      // A glint of white crossing from the top left as it twinkles, over a gold paler at the top.
                      final at = -0.4 + _twinkle.value * 1.8;
                      final top = Color.lerp(gold, const Color(0xFFFFF6D8), t.isDark ? 0.55 : 0.35)!;
                      return LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [top, gold, Color.lerp(gold, const Color(0xFFFFFFFF), v * 0.8)!, gold],
                        stops: [0, (at - 0.12).clamp(0.01, 0.97), at.clamp(0.02, 0.98), (at + 0.12).clamp(0.03, 0.99)],
                      ).createShader(r);
                    },
                    child: AppIcon(Lucide.sparkles, size: size, color: gold),
                  ),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }
}

/// 1234 as "1,234", 12 500 as "12.5k".
String soulsCount(int n) {
  if (n >= 10000) {
    final k = n / 1000;
    return '${k >= 100 ? k.round() : (k * 10).round() / 10}k'.replaceAll('.0k', 'k');
  }
  final s = '$n';
  return s.length > 3 ? '${s.substring(0, s.length - 3)},${s.substring(s.length - 3)}' : s;
}

/// The count of souls with its flame, round like the top bar's other buttons, beside Share feedback. A press says
/// what souls are. Souls given while the app is open are said as they come.
class SoulsChip extends StatefulWidget {
  const SoulsChip({super.key, this.side, this.onOpen});

  /// How tall it is: the bar's buttons' height, unless a strip says less (the Mac's title strip).
  final double? side;

  /// What a press does, where the sheet must open on a navigator below the chip (the Mac's title strip).
  final VoidCallback? onOpen;

  @override
  State<SoulsChip> createState() => _SoulsChipState();
}

class _SoulsChipState extends State<SoulsChip> {
  @override
  void initState() {
    super.initState();
    Me.instance.gifts.addListener(_gift);
    // Any that came before this was drawn (at the hello, as the app opened).
    WidgetsBinding.instance.addPostFrameCallback((_) => _gift());
  }

  @override
  void dispose() {
    Me.instance.gifts.removeListener(_gift);
    super.dispose();
  }

  /// Says a gift that came (souls, souls taken back, or a badge) in a toast, once: the gift is cleared as it is read.
  void _gift() {
    if (!mounted || Me.instance.gifts.value.isEmpty) return;
    final all = Me.instance.takeGifts();
    // Given while the app was away: a card that waits to be read, each with why (Matt, 2026-11-21: "notify a user when
    // they have recieved souls wiht a description for why like "bug bounty" etc it should notify them next time they
    // connect to the app (or immediatly if they're connected in real time)"). Given now: said as it comes.
    if (all.any((g) => g.away)) {
      unawaited(showSoulsGifts(context, all));
      return;
    }
    for (final g in all) {
      // Above the app's pages (the Mac's title strip) there may be nothing to toast on: then the count says it alone.
      try {
        toast(context, giftWords(g));
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Me.instance,
      builder: (context, _) {
        final n = Me.instance.souls;
        // With none of its own yet, a new account's chip shows what is locked for it, with a lock (Matt, 2026-12-08:
        // "so it's still enticing for new users").
        // Stardust on chain (lib/me/chain_stardust.dart): what waits for a wallet to be linked is locked too.
        final locked = n == 0 ? (Me.instance.locked?.n ?? 0) + (Me.instance.chain?.locked ?? 0) : 0;
        final label = locked > 0 ? '{n} stardust locked'.tf({'n': soulsCount(locked)}) : '${soulsCount(n)} stardust';
        void open() => widget.onOpen != null ? widget.onOpen!() : showSouls(context);
        if (isBevelChrome(t)) {
          return IconTap(key: const ValueKey('souls'), icon: Lucide.sparkles, label: label, onPressed: open);
        }
        final side = widget.side ?? t.len('glacier-control-height-md');
        return HoverTip(
          message: label,
          below: true,
          end: true,
          child: GlacierPressable(
            key: const ValueKey('souls'),
            onPressed: open,
            semanticLabel: label,
            builder: (context, state) => GlacierFocusRing(
              visible: state.focused,
              radius: t.radius('full'),
              child: Container(
                height: side,
                constraints: BoxConstraints(minWidth: side),
                padding: EdgeInsets.symmetric(horizontal: t.space(3)),
                decoration: BoxDecoration(
                  color: t.color(state.pressed ? 'app-paper-3' : 'app-paper-2'),
                  borderRadius: BorderRadius.circular(side / 2),
                  border: Border.all(color: t.color('app-rule')),
                ),
                alignment: Alignment.center,
                child: ExcludeSemantics(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    SoulFlame(size: 16, twinkleOn: n),
                    SizedBox(width: t.space(1)),
                    Text(soulsCount(locked > 0 ? locked : n), style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color(locked > 0 ? 'app-ink-3' : 'app-ink'))),
                    if (locked > 0) ...[
                      SizedBox(width: t.space(1)),
                      AppIcon(Lucide.lock, key: const ValueKey('souls-chip-locked'), size: 12, color: t.color('app-ink-3')),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A gift in a sentence: "You got 40 stardust: Bug bounty".
String giftWords(SoulsGift g) {
  final badge = g.badge == null ? null : specialBadge(g.badge!);
  if (badge != null) return 'You were given the ${badge.name} badge';
  if (g.souls > 0) return 'You got ${soulsCount(g.souls)} stardust${g.why.isEmpty ? '' : ': ${g.why}'}';
  return '${soulsCount(-g.souls)} stardust was taken back${g.why.isEmpty ? '' : ': ${g.why}'}';
}

/// A gift as a line of the card: "40 stardust · Bug bounty".
String giftLine(SoulsGift g) {
  final badge = g.badge == null ? null : specialBadge(g.badge!);
  if (badge != null) return 'The ${badge.name} badge';
  final n = g.souls.abs();
  final what = '${g.souls < 0 ? '−' : ''}${soulsCount(n)} stardust${g.souls < 0 ? ' taken back' : ''}';
  return g.why.isEmpty ? what : '$what · ${g.why}';
}

/// What was given while the app was away, each with why, in a card that waits to be read; one press opens the souls.
Future<void> showSoulsGifts(BuildContext context, List<SoulsGift> gifts) {
  final t = context.tokens;
  final got = gifts.fold<int>(0, (a, g) => a + (g.souls > 0 ? g.souls : 0));
  final title = got > 0 ? 'You got ${soulsCount(got)} stardust' : (gifts.length == 1 ? giftWords(gifts.single) : 'Stardust and badges');
  return showChoices(
    context,
    title: title,
    header: Padding(
      key: const ValueKey('souls-gifts'),
      padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final g in gifts)
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.space(1)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SoulFlame(size: 16),
              SizedBox(width: t.space(2)),
              Expanded(child: Text(giftLine(g), style: pageText(t, t.fontSize('md'), color: t.color('app-ink')))),
            ]),
          ),
      ]),
    ),
    choices: [Choice('See your stardust', Lucide.sparkles, () => unawaited(showSouls(context)))],
  );
}

/// What souls are, how many this person has, and their badges. Over the whole app, as Share feedback's drawer is, not
/// in the list's column it was pressed in (GMFB-76, Matt, Android 0.12.48: "Viewing souls from the sidebar on mobile
/// limits the popup to the sidebar instead it should open over the whole app like the share feedback modal does").
Future<void> showSouls(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push<void>(PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: true,
    barrierColor: context.tokens.sheetScrim,
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (context, _, _) => const SoulsSheet(),
    transitionsBuilder: (context, a, _, child) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: child,
    ),
  ));
}

/// The sheet [showSouls] slides up from the foot of the screen.
class SoulsSheet extends StatelessWidget implements UsagePage {
  const SoulsSheet({super.key});

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'drawer/souls';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pad = MediaQuery.paddingOf(context);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(3), 0, t.space(3), pad.bottom + t.space(3)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: t.lenOf('26rem')),
          child: Container(
            key: const ValueKey('souls-sheet'),
            padding: EdgeInsets.all(t.space(5)),
            decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(t.radius('xl'))),
            child: ListenableBuilder(
              listenable: Me.instance,
              builder: (context, _) {
                final n = Me.instance.souls;
                final badges = specialBadgesOf(Me.instance.special);
                return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    SoulFlame(size: 30, twinkleOn: n),
                    SizedBox(width: t.space(2)),
                    Text(soulsCount(n), style: pageText(t, t.fontSize('3xl'), weight: 'bold', color: t.color('app-ink'), height: 1.1)),
                    SizedBox(width: t.space(2)),
                    Text('stardust', style: pageText(t, t.fontSize('lg'), color: t.color('app-ink-2'))),
                  ]),
                  // On chain, where it is the only ledger (Stardust v2): the wallet, what is coming, what waits for a
                  // wallet to be linked.
                  if (Me.instance.chain case final chain?) ...[
                    SizedBox(height: t.space(3)),
                    ChainStardustCard(chain: chain),
                  ],
                  // Shown but not theirs yet (Matt, 2026-12-08: "can see what they WILL get").
                  if (Me.instance.locked case final locked?) ...[
                    SizedBox(height: t.space(3)),
                    LockedSoulsCard(locked: locked, onVerify: () {
                      Navigator.of(context).pop();
                      openSettingsMe(context);
                    }),
                  ],
                  SizedBox(height: t.space(3)),
                  Text(
                    'Stardust is Uplink\'s thank-you for helping make it better. Report a bug with Share feedback and say your username, and you may be given some.',
                    style: pageText(t, t.fontSize('md'), color: t.color('app-ink-2'), height: 1.45),
                  ),
                  SizedBox(height: t.space(2)),
                  // Since GMFB-39 some can be sent to a friend (lib/ui/souls_send.dart).
                  Text('Send some to a friend to say thanks: press + in a chat with them. Or spend it in the shop, on name effects.', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'), height: 1.4)),
                  SizedBox(height: t.space(3)),
                  // The shop, where Stardust is spent (Matt, 2026-11-30: "also show the CTA for the shop where stardust is
                  // rendered"): this sheet is what the top bar's count and the profile card's Stardust open.
                  InviteCta(onOpen: () {
                    final nav = Navigator.of(context);
                    nav.pop();
                    unawaited(pushOn<void>(nav, context, (_) => const ReferralPage()));
                  }),
                  SizedBox(height: t.space(1)),
                  Center(
                    child: GlacierPressable(
                      key: const ValueKey('souls-guide'),
                      onPressed: () {
                        final nav = Navigator.of(context);
                        nav.pop();
                        unawaited(showStardustGuide(nav.context));
                      },
                      semanticLabel: 'How to earn Stardust'.t,
                      builder: (context, state) => Padding(
                        padding: EdgeInsets.symmetric(vertical: t.space(1)),
                        child: Tr('How to earn Stardust', style: pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color(state.pressed ? 'app-ink-3' : 'app-ink-2'))),
                      ),
                    ),
                  ),
                  SizedBox(height: t.space(1)),
                  ShopCta(onOpen: () {
                    final nav = Navigator.of(context);
                    nav.pop();
                    unawaited(pushOn<void>(nav, context, (_) => const ShopPage()));
                  }),
                  // On a relay of one's own: whose count this is (GMFB-25).
                  if (soulsRelayWords(Net.instance.hubUrl) case final words?) ...[
                    SizedBox(height: t.space(2)),
                    Text(words, key: const ValueKey('souls-relay'), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'), height: 1.4)),
                  ],
                  if (badges.isNotEmpty) ...[
                    SizedBox(height: t.space(4)),
                    Text('YOUR BADGES', style: pageText(t, t.fontSize('xs'), weight: 'bold', color: t.color('app-ink-3'))),
                    SizedBox(height: t.space(1)),
                    // One shows beside your name, everywhere: the one pressed (Matt, 2026-11-20: "allow the user to
                    // choose one badge to showcase next to their names don't show them all").
                    Text(badges.length > 1 ? 'Tap one to show it beside your name.' : 'Shown beside your name.', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                    SizedBox(height: t.space(2)),
                    Wrap(spacing: t.space(2), runSpacing: t.space(2), children: [
                      for (final b in badges)
                        Builder(builder: (context) {
                          final shown = SpecialBadges.instance.shownOf('', me: true)?.id == b.id;
                          return GlacierPressable(
                            key: ValueKey('showcase-${b.id}'),
                            onPressed: badges.length > 1 && !shown ? () => unawaited(Me.instance.setShowcase(b.id).catchError((_) {})) : null,
                            semanticLabel: shown ? '${b.name}, shown beside your name' : 'Show ${b.name} beside your name',
                            builder: (context, state) => Row(mainAxisSize: MainAxisSize.min, children: [
                              SpecialBadgeChip(badge: b, on: shown || badges.length == 1),
                              if (shown && badges.length > 1) ...[SizedBox(width: t.space(1)), AppIcon(Lucide.check, size: 14, color: t.color('app-ink-2'))],
                            ]),
                          );
                        }),
                    ]),
                  ],
                ]);
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// On the Souls page while the app uses a relay other than Uplink's own (GMFB-25: "features that only exist on
/// satellite.im (marketplace, souls) fall back cleanly"): souls are counted by each relay apart, so the count shown is that
/// relay's, and the ones given on Uplink's are still there. Null on ours, where there is nothing to say.
String? soulsRelayWords(String hubUrl) {
  // Ours, or another of Uplink's relays, where the count is the box's (Me.soulsFromBox).
  if (hubUrl == Net.defaultHub || officialRelayAt(hubUrl) != null) return null;
  final u = Uri.tryParse(hubUrl);
  final host = u == null || u.host.isEmpty ? 'the relay you chose' : u.host;
  return 'Each relay counts stardust apart. This is your count on $host, and stardust goes only between people on it. The ones you were given on Uplink\'s relay are still yours there, and show again when you go back to it. Bug bounties are given on Uplink\'s relay.';
}

/// What is locked (lib/me/locked_souls.dart), on the Stardust sheet: how much, and what each part waits for, with the
/// days left, so a new account sees what it will have (Matt, 2026-12-08: "so it's still enticing for new users").
class LockedSoulsCard extends StatelessWidget {
  const LockedSoulsCard({super.key, required this.locked, this.onVerify, this.now});
  final LockedSouls locked;

  /// Opens where a phone number is verified.
  final VoidCallback? onVerify;

  /// For a test; the clock otherwise.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final at = now ?? DateTime.now();
    final small = pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.4);
    final faint = pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), height: 1.4);
    final account = locked.accountDaysLeft(at), phone = locked.phoneDaysLeft(at);
    return Container(
      key: const ValueKey('souls-locked'),
      padding: EdgeInsets.all(t.space(4)),
      decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(t.radius('lg'))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          AppIcon(Lucide.lock, size: 18, color: stardustGold(t)),
          SizedBox(width: t.space(2)),
          Text('{n} stardust locked'.tf({'n': soulsCount(locked.n)}), key: const ValueKey('souls-locked-n'), style: pageText(t, t.fontSize('md'), weight: 'bold', color: t.color('app-ink'))),
        ]),
        if (locked.grownN > 0) ...[
          SizedBox(height: t.space(2)),
          Text(
            '{n} from your welcome gift: yours to spend or withdraw once your account is {age} days old and your phone number has been verified for {age} days.'.tf({
              'n': soulsCount(locked.grownN),
              'age': '${locked.age}',
            }),
            style: small,
          ),
          SizedBox(height: t.space(1)),
          Text(
            account == null || account > 0 ? 'Account: {d} days to go'.tf({'d': '${account ?? locked.age}'}) : 'Account: old enough'.t,
            key: const ValueKey('souls-locked-account'),
            style: faint,
          ),
          Text(
            phone == null ? 'Phone number: not verified yet'.t : (phone > 0 ? 'Phone number: {d} days to go'.tf({'d': '$phone'}) : 'Phone number: verified long enough'.t),
            key: const ValueKey('souls-locked-phone'),
            style: faint,
          ),
          if (phone == null && onVerify != null) ...[
            SizedBox(height: t.space(2)),
            GlacierPressable(
              key: const ValueKey('souls-locked-verify'),
              onPressed: onVerify,
              semanticLabel: 'Verify your phone number'.t,
              builder: (context, state) => Row(mainAxisSize: MainAxisSize.min, children: [
                AppIcon(Lucide.phone, size: 14, color: t.color(state.pressed ? 'app-ink-2' : 'app-ink')),
                SizedBox(width: t.space(1)),
                Tr('Verify your phone number', style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color(state.pressed ? 'app-ink-2' : 'app-ink'))),
              ]),
            ),
          ],
        ],
        if (locked.friendsN > 0) ...[
          SizedBox(height: t.space(2)),
          Text('{n} from friends you invited: yours once each of them verifies their phone number.'.tf({'n': soulsCount(locked.friendsN)}), style: small),
        ],
      ]),
    );
  }
}

/// Into Invite friends (lib/ui/referral_page.dart), on the Stardust sheet.
class InviteCta extends StatelessWidget {
  const InviteCta({super.key, required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GlacierPressable(
      key: const ValueKey('souls-invite'),
      onPressed: onOpen,
      semanticLabel: 'Invite friends'.t,
      builder: (context, state) => Container(
        padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(3)),
        decoration: BoxDecoration(
          color: t.color(state.pressed ? 'app-paper-3' : 'app-paper'),
          borderRadius: BorderRadius.circular(t.radius('full')),
        ),
        child: Row(children: [
          AppIcon(Lucide.userPlus, size: 20, color: stardustGold(t)),
          SizedBox(width: t.space(3)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Tr('Invite friends', style: pageText(t, t.fontSize('md'), weight: 'bold', color: t.color('app-ink'))),
              Tr('Get Stardust when they join and stay', maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
            ]),
          ),
          AppIcon(Lucide.chevronRight, size: 18, color: t.color('app-ink-3')),
        ]),
      ),
    );
  }
}
