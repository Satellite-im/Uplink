/// A message as a channel's line: everyone on the left, yourself too, a run's first message with the face, the name and
/// the time over it, the words on the page with no bubble (Matt, 2026-11-18: "Id like the chats in circles to be more
/// like discord or slack and keep the bubbles for dms and small groups").
///
/// A circle's text space draws its chat so (lib/ui/hangout_screen.dart), and so does every group on another network
/// (lib/ui/inbox_ui.dart; Matt, 2026-11-25: "For channels on slack and other groups please use the same chat UI without
/// the bubbles we use with text channels on circles"): the one widget, [FlatLine], for both, so they cannot come to look
/// apart. What is said in it (words, files, a poll, a sticker) is the chat's own to draw, as its `body`.
///
/// Dial-Up draws neither: it writes every chat as a transcript (lib/ui/message_line.dart).
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../kit/picture_decode.dart';
import '../kit/settings_type.dart';
import 'common.dart' show messageWhen;
import 'cosmetics_ui.dart' show NameEffectText;
import 'dialup/bevel.dart' show isBevelChrome;
import 'dialup/parts.dart' show DialupFace;
import 'name_tags.dart' show NameTag, nameplateStyle;
import 'plugin_note_card.dart' show NoteWords;
import 'reaction_stickers.dart' show ReactionChips;
import '../l10n/words.dart';

/// One message as a channel's line: the face in a gutter by a run's first message, the name and the time beside it, and
/// what was said under them on the page.
class FlatLine extends StatelessWidget {
  const FlatLine({
    super.key,
    required this.name,
    required this.at,
    required this.first,
    required this.face,
    required this.body,
    this.nameInk,
    this.nameEffect = '',
    this.nameplate = '',
    this.badge,
    this.mentionsMe = false,
    this.onMenu,
    this.onPerson,
    this.reactions = const [],
    this.reactionsKey,
    this.reactionWho = const {},
    this.onReact,
    this.onAddReaction,
    this.foot,
  });

  /// Who wrote it: "You" for yourself.
  final String name;
  final DateTime at;

  /// The first of a run from one person: the face, the name and the time are drawn with it alone.
  final bool first;

  /// Their face at the size the line has for it.
  final Widget Function(double size) face;

  /// What was said, in at most the width it is given.
  final Widget Function(BuildContext context, double maxWidth) body;

  /// The name's colour (a role's in a circle); the page's own ink where null.
  final Color? nameInk;

  /// The name effect its sender wears (lib/me/cosmetics.dart), drawn in the name's letters; none where empty.
  final String nameEffect;

  /// The nameplate its sender wears (lib/ui/name_tags.dart), drawn behind the name in place of its name effect, as in
  /// the members list (Matt, 2026-12-02: "The plate should also show in spaces chats"); none where empty or unknown.
  final String nameplate;

  /// A mark after the name, at a size that stands on the name's line.
  final Widget Function(double size)? badge;

  /// Someone else's message that mentions you: on a wash of the accent with a bar of it at its edge, as Slack and Discord
  /// mark one.
  final bool mentionsMe;

  /// Pressed and held, or pressed with a mouse's other button.
  final VoidCallback? onMenu;

  /// Their face or name pressed: their profile card.
  final VoidCallback? onPerson;

  /// Its reactions, as pills under what was said, as Discord and Slack show them ([ReactionChips]): pressed, yours goes
  /// on or off ([onReact], else the message's menu, [onMenu]); [onAddReaction] the pill with a plus. They were stickers
  /// for a while (GMFB-91), and are pills again (Matt, 2026-12-03: "emoji reactions when not in DMs to be back in pill
  /// shape").
  final List<({String emoji, int count, bool mine})> reactions;
  final Key? reactionsKey;

  /// Who gave each emoji, by name, shown as a pill is rested on.
  final Map<String, List<String>> reactionWho;
  final ValueChanged<String>? onReact;
  final VoidCallback? onAddReaction;

  /// Under all of it: how its sending went, where that is to be said.
  final Widget? foot;

  /// A pause this long starts a new run, its name and time shown again, as Slack and Discord do.
  static const pause = Duration(minutes: 5);

  /// Whether two messages are too far apart in time to be of one run.
  static bool apart(DateTime a, DateTime b) => a.difference(b).abs() > pause;

  // A little larger than it was at 2.25rem (Matt, 2026-12-03: "bump the size of profile pictures a bit in spaces").
  static double faceSize(Tokens t) => t.lenOf('2.5rem');

  /// Where the words start, from the line's left edge.
  static double wordsLeft(Tokens t) => faceSize(t) + t.space(4);

  /// [child], pressed for the writer's profile card, with a hand over it on a computer.
  Widget _toPerson(Widget child) {
    final on = onPerson;
    if (on == null) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: on, child: Semantics(button: true, child: child)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final size = faceSize(t);
    final gutter = size + t.space(3);
    final maxWidth = math.min(MediaQuery.sizeOf(context).width - gutter - t.space(6), t.lenOf('34rem'));
    // A nameplate a little smaller than the name would be, with room round it for what it draws above and below its
    // box, and its wings out in the gap by the face, short of the face itself (Matt, 2026-12-03: "shrink the nameplate
    // just a bit and also add a bit more padding justify it to the left more so the wings can almost cut into the
    // profile picture"; then, seeing 0.88 of the name's size in 0.13.2: "let's draw it a bit smaller still", and 0.8 in
    // 0.13.3: "also make the nameplate in chat just a bit smaller"). The wings are at a plate's left in every script, by
    // the face only where the face is at the left.
    final plated = first && nameplate.isNotEmpty && nameplateStyle(nameplate) != null;
    final roomy = plated && NameTag.standsOutOf(nameplate);
    // The light plates (a line under the name, brackets) at the name's own size, as other names in the chat are.
    final plateSize = t.fontSize('md') * (roomy ? 0.72 : 1);
    final pull = plated && Directionality.of(context) == TextDirection.ltr ? math.min(NameTag.leftRoomOf(nameplate, plateSize), gutter - size - 2) : 0.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onMenu,
      onSecondaryTap: onMenu,
      child: Container(
        // The bar on the side the face and the words are: the right where the app is drawn right to left.
        decoration: mentionsMe ? BoxDecoration(color: t.color('app-accent').withValues(alpha: 0.10), border: BorderDirectional(start: BorderSide(color: t.color('app-accent'), width: 3))) : null,
        // The gap above a run's first message is outside the wash, so a mention's is as tight above as below (Matt,
        // 2026-11-19: "the mention highlight has too much padding on the top").
        margin: EdgeInsets.only(top: first && mentionsMe ? t.space(2) : 0),
        padding: mentionsMe
            ? EdgeInsetsDirectional.fromSTEB(t.space(1), first ? t.space(1) : 2, t.space(1), first ? t.space(1) : 2)
            : EdgeInsetsDirectional.only(top: first ? t.space(3) : 2, start: t.space(1), end: t.space(1)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: gutter,
            child: first ? Align(alignment: AlignmentDirectional.topStart, child: _toPerson(face(size))) : null,
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (first)
                Padding(
                  padding: EdgeInsets.only(top: roomy ? t.space(1) : 0, bottom: roomy ? t.space(2) : 2),
                  child: Transform.translate(
                    key: const ValueKey('flat-line-head'),
                    offset: Offset(-pull, 0),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      Flexible(
                        child: _toPerson(plated
                            ? FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: NameTag(name, key: const ValueKey('flat-line-plate'), id: nameplate, style: pageText(t, plateSize, weight: 'semibold')))
                            : NameEffectText(name, key: const ValueKey('flat-line-name'), id: nameEffect, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: nameInk ?? t.color('app-ink')))),
                      ),
                      // A little larger than the 15 it was (Matt, 2026-12-03: "increase the size of the badges like team
                      // uplink next to nametags"), its middle where it was against the name.
                      if (badge != null) Baseline(baseline: 20, baselineType: TextBaseline.alphabetic, child: badge!(19)),
                      SizedBox(width: t.space(2)),
                      // Cut short rather than past the line's end where the pane is narrow (the members beside it).
                      Flexible(child: Text(messageWhen(at), maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))),
                    ]),
                  ),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: reactions.isEmpty
                      ? body(context, maxWidth)
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          body(context, maxWidth),
                          ReactionChips(
                            key: reactionsKey,
                            kinds: reactions,
                            onToggle: onReact ?? (onMenu == null ? null : (_) => onMenu!()),
                            onAdd: onAddReaction,
                            who: reactionWho,
                          ),
                        ]),
                ),
              ),
              ?foot,
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A day's turn between a chat's messages: its name, small, across the middle.
class DayTurn extends StatelessWidget {
  const DayTurn(this.words, {super.key});
  final String words;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(top: t.space(4), bottom: t.space(1)),
      child: Text(words, textAlign: TextAlign.center, style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink-3'))),
    );
  }
}

/// The message a message answers, quoted at its head: a bar in the accent, the writer ([who], nothing where not known),
/// and the start of their words.
class FlatQuote extends StatelessWidget {
  const FlatQuote({super.key, required this.who, required this.text, required this.ink});
  final String who;
  final String text;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return QuoteGround(
      fill: ink.withValues(alpha: 0.07),
      bar: t.color('app-accent'),
      radius: 4,
      padding: EdgeInsetsDirectional.fromSTEB(t.space(2), 2, t.space(2), 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (who.isNotEmpty) Text(who, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-accent'))),
        // Record call's line with its icon, not its emoji (GMFB-43).
        if (text.isNotEmpty) NoteWords(text, maxLines: 2, style: pageText(t, t.fontSize('sm'), color: ink.withValues(alpha: 0.75))),
      ]),
    );
  }
}

/// A quote's ground: a rounded fill with a bar [barWidth] wide down the side the words start from (the right where the
/// app is drawn right to left), the bar clipped to the fill's corners. Drawn here rather than as a one-sided border
/// with rounded corners, which Flutter paints as one rounded box cut out of another sharing three of its edges: the Mac
/// app's renderer (Impeller) flashed the whole window white on a redraw while one was on the screen (Matt, 2026-12-05:
/// "it seems to only start flashing after replying to a message then when replies are off the screen it stops").
class QuoteGround extends StatelessWidget {
  const QuoteGround({super.key, required this.fill, required this.bar, required this.radius, required this.padding, required this.child, this.barWidth = 3, this.margin});
  final Color fill;
  final Color bar;
  final double radius;
  final double barWidth;
  final EdgeInsetsDirectional padding;
  final EdgeInsetsGeometry? margin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    Widget ground = CustomPaint(
      painter: _QuoteGroundPainter(fill: fill, bar: bar, radius: radius, barWidth: barWidth, rtl: rtl),
      child: Padding(padding: padding.add(EdgeInsetsDirectional.only(start: barWidth)), child: child),
    );
    if (margin != null) ground = Padding(padding: margin!, child: ground);
    return ground;
  }
}

class _QuoteGroundPainter extends CustomPainter {
  const _QuoteGroundPainter({required this.fill, required this.bar, required this.radius, required this.barWidth, required this.rtl});
  final Color fill;
  final Color bar;
  final double radius;
  final double barWidth;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)), Paint()..color = fill);
    // The bar as a shape of its own, its outer corners following the fill's, with no clip: clipping inside the painter
    // still flashed the Mac's window white on every redraw after a reply (Matt, 2026-12-06: "if you reply to a message
    // every message after flashes the screen at you").
    final w = math.min(barWidth, size.width);
    final corner = Radius.elliptical(w, math.min(radius, size.height / 2));
    final strip = Rect.fromLTWH(rtl ? size.width - w : 0, 0, w, size.height);
    canvas.drawRRect(
      rtl ? RRect.fromRectAndCorners(strip, topRight: corner, bottomRight: corner) : RRect.fromRectAndCorners(strip, topLeft: corner, bottomLeft: corner),
      Paint()..color = bar,
    );
  }

  @override
  bool shouldRepaint(_QuoteGroundPainter old) => old.fill != fill || old.bar != bar || old.radius != radius || old.barWidth != barWidth || old.rtl != rtl;
}

/// "(edited)" after a message's words, small and faint, changed by its writer since (Matt, 2026-11-20: "I'd like to be
/// able to edit messages sent in circles"). [onTap], where what it said before can be shown, makes it a press.
/// After a message of this person's own the automod held as it went (lib/automod/): "(held for review)", as small as
/// [editedMark].
InlineSpan heldMark(TextStyle style, Color ink) =>
    TextSpan(text: '  (${'held for review'.t})', style: style.copyWith(fontSize: (style.fontSize ?? 14) * 0.78, color: ink.withValues(alpha: 0.55), fontWeight: FontWeight.w400));

InlineSpan editedMark(TextStyle style, Color ink, {Key? key, VoidCallback? onTap}) {
  final small = style.copyWith(fontSize: (style.fontSize ?? 14) * 0.78, color: ink.withValues(alpha: 0.55), fontWeight: FontWeight.w400);
  if (onTap == null) return TextSpan(text: '  (edited)', style: small);
  // The gap apart from the press, so a mark that goes to the next line starts at its edge.
  return TextSpan(style: small, children: [
    const TextSpan(text: '  '),
    WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(key: key, behavior: HitTestBehavior.opaque, onTap: onTap, child: Tr('(edited)', style: small)),
      ),
    ),
  ]);
}

/// A face [size] across from a profile picture as Uplink keeps one (base64; lib/me/pictures.dart), or null where [picture]
/// is none that can be read.
Widget? faceOfPicture(BuildContext context, String? picture, double size) {
  if (picture == null || picture.isEmpty) return null;
  // The same bytes each build, unpacked at the face's size (lib/kit/picture_decode.dart): one a message row.
  final bytes = pictureBytes(picture);
  if (bytes == null) return null;
  final image = Image.memory(bytes, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: faceDecodeWidth(context, size));
  // Dial-Up's faces are square in a sunken ring, as Avatar draws them there.
  if (isBevelChrome(context.tokens)) return DialupFace(size: size, child: image);
  return ClipOval(child: SizedBox(width: size, height: size, child: image));
}

/// [picture] (as lib/ui/hangout_screen.dart's SpacePicture gives it) filling [size] square with no frame or shape of its own, or null where there
/// is none: for a face that frames it itself (RippleAvatar's child, VoiceFace's).
Widget? pictureOfSpace(BuildContext context, String? picture, double size) {
  if (picture == null || picture.isEmpty) return null;
  final bytes = pictureBytes(picture);
  if (bytes == null) return null;
  return Image.memory(bytes, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: faceDecodeWidth(context, size));
}
