/// A message's reactions as stickers slapped on its bubble (Matt, 2026-11-17: "Make reactions pin at randomish places
/// slightly askue so multiple reactions look like stickers plastered on and around the message without overlapping
/// text much"): each reaction its own emoji, tilted a little and set along the bubble's lower edge and its
/// lower corners, half on the bubble and half off, so the words above stay clear. Where each goes and how far it leans
/// comes from the message and the emoji, so a sticker stays where it landed however often the list is drawn.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerEnterEvent, PointerExitEvent;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart' show pageText;

/// One kind of reaction: its emoji and how many gave it.
typedef StickerKind = ({String emoji, int count});

/// Where sticker [index] of [total] on the message [seed] goes: across the bubble ([x], -1 its left edge to 1 its right),
/// down it ([y], 1 its foot), how far it hangs past the side ([out], a share of its own width), how much lower than the
/// foot ([down], a share of its own height), its lean ([turn], radians) and its size ([scale], about 0.85 to 1.2: no two
/// stickers quite the same, Matt, 2026-11-17: "make them slightly vary in side and rotation as well").
///
/// They go along the foot, spread evenly; from five on, the fourth and fifth sit on the lower corners, outside the
/// bubble and under its words; past five along the foot, every other one sits a little lower, so they stagger rather
/// than pile up.
({double x, double y, double out, double down, double turn, double scale}) stickerPlace(String seed, String emoji, int index, int total) {
  final r = math.Random(Object.hash(seed, emoji, index) & 0x7fffffff);
  double jitter(double by) => (r.nextDouble() * 2 - 1) * by;
  final turn = jitter(0.3); // about 17 degrees either way
  final scale = 1.02 + jitter(0.17);
  final sides = total >= 5 ? 2 : 0;
  if (sides > 0 && (index == 3 || index == 4)) {
    final right = index == 4;
    return (x: right ? 1.0 : -1.0, y: 1.0, out: right ? 0.5 : -0.5, down: -0.15 + jitter(0.1), turn: turn, scale: scale);
  }
  final feet = total - sides;
  final k = sides > 0 && index > 4 ? index - 2 : index;
  final base = feet == 1 ? 0.55 : -0.8 + 1.6 * k / (feet - 1);
  final down = feet > 5 && k.isOdd ? 0.45 : 0.0;
  return (x: (base + jitter(0.06)).clamp(-0.9, 0.9), y: 1.0, out: 0.0, down: down + jitter(0.06), turn: turn, scale: scale);
}

/// [bubble] with [kinds] stuck on it. [seed] names the message (its key), so each sticker keeps its place; [onTap] is a
/// press on any of them.
class ReactionStickers extends StatelessWidget {
  const ReactionStickers({super.key, required this.bubble, required this.kinds, required this.seed, this.onTap, this.who = const {}});
  final Widget bubble;
  final List<StickerKind> kinds;
  final String seed;
  final VoidCallback? onTap;

  /// Who gave each emoji, by name, for [ReactionWhoHover]; nothing opens where it is empty (another app's chat, which
  /// doesn't say).
  final Map<String, List<String>> who;

  @override
  Widget build(BuildContext context) {
    if (kinds.isEmpty) return bubble;
    final t = context.tokens;
    final total = kinds.fold<int>(0, (n, k) => n + k.count);
    // One sticker for each reaction, not one a kind with a number (Matt, 2026-11-17: "show multiple reactions as
    // multiple emoji's pinned on and around the message"): two hearts from two people are two hearts. Eight at most;
    // the last of those says how many more there are.
    const most = 8;
    final each = [for (final k in kinds) for (var c = 0; c < k.count; c++) k.emoji];
    // Taken a kind at a time so every kind shows before any is shown twice.
    final order = <String>[];
    for (var round = 0; order.length < each.length && order.length < most; round++) {
      for (final k in kinds) {
        if (round < k.count && order.length < most) order.add(k.emoji);
      }
    }
    final more = total - order.length;
    final shown = [for (final (i, e) in order.indexed) (emoji: e, count: i == order.length - 1 && more > 0 ? more + 1 : 1)];
    return Semantics(
      label: '$total reaction${total == 1 ? '' : 's'}: ${kinds.map((k) => k.emoji).join(' ')}',
      child: Stack(clipBehavior: Clip.none, children: [
        // Room under the bubble for the half of each sticker that hangs below it, and more where they stagger.
        Padding(padding: EdgeInsets.only(bottom: t.lenOf(shown.length > 7 ? '1.5rem' : '0.95rem')), child: bubble),
        Positioned.fill(
          child: Stack(clipBehavior: Clip.none, children: [
            for (final (i, k) in shown.indexed)
              Builder(builder: (context) {
                final p = stickerPlace(seed, '${k.emoji}#$i', i, shown.length);
                return Align(
                  alignment: Alignment(p.x, p.y),
                  child: FractionalTranslation(
                    translation: Offset(p.out, p.down),
                    child: ReactionWhoHover(
                      who: [for (final k in kinds) (emoji: k.emoji, names: who[k.emoji] ?? const <String>[])],
                      child: GlacierPressable(
                        onPressed: onTap,
                        excludeSemantics: true,
                        builder: (context, state) => AnimatedScale(
                          scale: state.pressed ? 1.15 : 1,
                          duration: const Duration(milliseconds: 120),
                          child: Transform.rotate(
                            angle: p.turn,
                            child: Transform.scale(scale: p.scale, child: _Sticker(emoji: k.emoji, count: k.count)),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
          ]),
        ),
      ]),
    );
  }
}

/// One sticker: the emoji, with a soft shadow under it so it reads as stuck on; on the last, how many more there are
/// past the eight shown ([count] is that one and those).
class _Sticker extends StatelessWidget {
  const _Sticker({required this.emoji, required this.count});
  final String emoji;
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = pageText(t, t.lenOf('1.5rem'), height: 1.1).copyWith(shadows: const [Shadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1))]);
    if (count <= 1) return Text(emoji, style: style);
    return Stack(clipBehavior: Clip.none, children: [
      Text(emoji, style: style),
      PositionedDirectional(
        end: -t.lenOf('0.35rem'),
        bottom: -t.lenOf('0.1rem'),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: t.lenOf('0.25rem')),
          decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(t.lenOf('0.5rem'))),
          child: Text('+${count - 1}', style: pageText(t, t.lenOf('0.65rem'), weight: 'bold', color: t.color('app-ink'))),
        ),
      ),
    ]);
  }
}

/// The emoji to react with in a row, each a round to press, those already given ([mine]) ringed: over a message's menu
/// where there is no room to put the reactions beside the message (a space's chat; Matt, 2026-11-20: "add reactions
/// after done to spaces and circles").
class ReactionPickRow extends StatelessWidget {
  const ReactionPickRow({super.key, required this.emojis, required this.mine, required this.onPick});
  final List<String> emojis;
  final Set<String> mine;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final side = t.lenOf('2.75rem');
    return Padding(
      key: const ValueKey('reaction-pick-row'),
      padding: EdgeInsets.only(top: t.space(3), bottom: t.space(1)),
      child: SizedBox(
        height: side,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: t.space(3)),
          children: [
            for (final emoji in emojis)
              GlacierPressable(
                key: ValueKey('react-$emoji'),
                onPressed: () => onPick(emoji),
                semanticLabel: mine.contains(emoji) ? 'Remove $emoji' : 'React $emoji',
                builder: (context, state) => AnimatedScale(
                  scale: state.pressed ? 1.25 : 1,
                  duration: const Duration(milliseconds: 120),
                  child: Container(
                    width: side,
                    height: side,
                    margin: EdgeInsetsDirectional.only(end: t.space(1)),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: mine.contains(emoji) ? t.chosenWash : t.color('app-paper-3'),
                      border: mine.contains(emoji) ? Border.all(color: t.chosen, width: 2) : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(emoji, style: pageText(t, t.lenOf('1.35rem'), height: 1.15)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A message's reactions as small pills under it, each its emoji and how many gave it, this person's ringed: pressed,
/// this person's is put on or taken off ([onToggle]). How a circle's channel shows them, as Discord and Slack do; back
/// from stickers outside a conversation with one person, a little roomier, with larger emoji (Matt, 2026-12-03: "emoji
/// reactions when not in DMs to be back in pill shape and make the pills have a bit more padding than before and
/// slightly larger emoji").
class ReactionChips extends StatelessWidget {
  const ReactionChips({super.key, required this.kinds, required this.onToggle, this.onAdd, this.who = const {}});
  final List<({String emoji, int count, bool mine})> kinds;
  final ValueChanged<String>? onToggle;

  /// Who gave each emoji, by name: a pill rested on shows its own ([ReactionWhoHover]).
  final Map<String, List<String>> who;

  /// The pill with a plus at the end, for another emoji; none where null.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (kinds.isEmpty) return const SizedBox.shrink();
    final h = t.lenOf('1.9rem');
    Widget pill({required Widget child, required bool mine, VoidCallback? onPressed, String? label, Key? key}) => GlacierPressable(
          key: key,
          onPressed: onPressed,
          semanticLabel: label,
          builder: (context, state) => Container(
            height: h,
            padding: EdgeInsets.symmetric(horizontal: t.space(3)),
            decoration: BoxDecoration(
              color: mine ? t.chosenWash : t.color('app-paper-3'),
              borderRadius: BorderRadius.circular(h),
              border: Border.all(color: mine ? t.chosen : (state.hovered ? t.color('app-ink-4') : const Color(0x00000000)), width: 1.2),
            ),
            // As wide as what it holds: a centred box would take the whole line.
            child: Center(widthFactor: 1, child: child),
          ),
        );
    return Padding(
      padding: EdgeInsets.only(top: t.space(1)),
      child: Wrap(spacing: t.space(1), runSpacing: t.space(1), children: [
        for (final k in kinds)
          ReactionWhoHover(
            who: [(emoji: k.emoji, names: who[k.emoji] ?? const <String>[])],
            child: pill(
              key: ValueKey('reaction-chip-${k.emoji}'),
              mine: k.mine,
              onPressed: onToggle == null ? null : () => onToggle!(k.emoji),
              label: '${k.emoji} ${k.count}${k.mine ? ', yours' : ''}',
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(k.emoji, style: pageText(t, t.fontSize('md'), height: 1.1)),
                SizedBox(width: t.space(1) * 1.5),
                Text('${k.count}', style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: k.mine ? t.chosen : t.color('app-ink-2'))),
              ]),
            ),
          ),
        if (onAdd != null)
          pill(
            key: const ValueKey('reaction-chip-add'),
            mine: false,
            onPressed: onAdd,
            label: 'Add a reaction',
            child: Text('+', style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink-3'))),
          ),
      ]),
    );
  }
}

/// Who reacted, over [child] once the pointer has rested on it for [wait] (Matt, 2026-12-02: "hovering reactions for a
/// half second should open a popover that shows who reacted"): each emoji in [who] and the names of those who gave it,
/// "You" among them where it's yours. Gone as the pointer leaves. A pointer's alone: a touch presses the reaction as
/// before. Nothing where no names are known.
class ReactionWhoHover extends StatefulWidget {
  const ReactionWhoHover({super.key, required this.who, required this.child});
  final List<({String emoji, List<String> names})> who;
  final Widget child;

  /// How long the pointer rests before it opens.
  static const wait = Duration(milliseconds: 500);

  /// The most names shown for one emoji; past it, how many more.
  static const most = 12;

  @override
  State<ReactionWhoHover> createState() => _ReactionWhoHoverState();
}

class _ReactionWhoHoverState extends State<ReactionWhoHover> {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  Timer? _timer;

  bool get _known => widget.who.any((w) => w.names.isNotEmpty);

  void _enter(PointerEnterEvent _) {
    _timer?.cancel();
    if (_known) _timer = Timer(ReactionWhoHover.wait, () => mounted ? _portal.show() : null);
  }

  void _exit(PointerExitEvent _) {
    _timer?.cancel();
    if (_portal.isShowing) _portal.hide();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_known) return widget.child;
    return MouseRegion(
      onEnter: _enter,
      onExit: _exit,
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _portal,
          overlayChildBuilder: (context) => Positioned(
            left: 0,
            top: 0,
            child: CompositedTransformFollower(
              link: _link,
              targetAnchor: Alignment.topCenter,
              followerAnchor: Alignment.bottomCenter,
              offset: Offset(0, -context.tokens.space(1)),
              child: IgnorePointer(
                child: _WhoCard(
                  who: [
                    for (final w in widget.who)
                      if (w.names.isNotEmpty) w,
                  ],
                ),
              ),
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// The popover's card: a line for each emoji, then who gave it.
class _WhoCard extends StatelessWidget {
  const _WhoCard({required this.who});
  final List<({String emoji, List<String> names})> who;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      key: const ValueKey('reaction-who'),
      constraints: BoxConstraints(maxWidth: t.lenOf('16rem')),
      padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2)),
      // As the message's own popover is drawn (lib/ui/message_popover.dart).
      decoration: BoxDecoration(
        color: t.color('app-paper-2'),
        borderRadius: BorderRadius.circular(t.radius('md')),
        border: Border.all(color: t.color('app-rule')),
        boxShadow: t.shadowOf('0 8px 28px rgba(0,0,0,0.22)'),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, w) in who.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : t.space(1)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(w.emoji, style: pageText(t, t.fontSize('md'), height: 1.2)),
                  SizedBox(width: t.space(2)),
                  Flexible(
                    child: Text(
                      [
                        ...w.names.take(ReactionWhoHover.most),
                        if (w.names.length > ReactionWhoHover.most) '+${w.names.length - ReactionWhoHover.most}',
                      ].join(', '),
                      style: pageText(t, t.fontSize('sm'), height: 1.35, color: t.color('app-ink')),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
