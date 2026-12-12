import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/kit/settings_type.dart' show pageText;
import 'package:glacier/glacier.dart';

import 'blueprint.dart';

/// The admin's colours for its places, on the blueprint sheet (blueprint.dart): the steel blue for what is looked
/// after, and green, red and amber only where they mean something.
abstract final class AdminHues {
  static const overview = Ink.accent;
  static const people = Ink.accent;
  static const circle = Ink.violet;
  static const space = Ink.accent;
  static const sdk = Ink.sdk;
  static const danger = Ink.danger;
  static const online = Ink.online;
}

/// Corners are square on the sheet.
double adminRadius(Tokens t, [String size = 'lg']) => 0;

/// Small mono capitals, as a panel's or a column's caption.
TextStyle adminCaption(Tokens t, {Color? color}) => pageText(t, t.fontSize('xs'), weight: 'semibold', color: color ?? t.color('app-ink-3'), tracking: 1.1, mono: true, height: 1.3);

/// Figures that line up in a column.
TextStyle adminFigures(Tokens t, {String size = 'sm', String weight = 'medium', Color? color}) =>
    pageText(t, t.fontSize(size), weight: weight, color: color, height: 1.25).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

/// [icon] in a small square of [hue]'s hairline, as a part on a drawing is boxed.
class AdminDisc extends StatelessWidget {
  const AdminDisc(this.icon, this.hue, {super.key, this.size = 26, this.iconSize});
  final LucideIcon icon;
  final Color hue;
  final double size;
  final double? iconSize;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: hue.withValues(alpha: 0.08), border: Border.all(color: hue.withValues(alpha: 0.45), width: context.tokens.len('glacier-hairline'))),
        child: AppIcon(icon, size: iconSize ?? size * 0.56, color: hue),
      );
}

/// A panel on the sheet: a touch lighter than the ground, framed by a hairline with registration marks on its
/// corners. Pressable where [onPressed] is given: its frame takes [hue] (or the accent) under the pointer.
class AdminCard extends StatelessWidget {
  const AdminCard({super.key, required this.child, this.hue, this.padding, this.onPressed, this.semanticLabel, this.chosen = false});
  final Widget child;
  final Color? hue;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onPressed;
  final String? semanticLabel;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final lit = hue ?? Ink.accent;
    Widget card(bool hovered) => BlueprintCorners(
          color: hovered || chosen ? lit : null,
          child: Container(
            padding: padding ?? EdgeInsets.all(t.space(3)),
            decoration: BoxDecoration(
              color: hovered ? Color.alphaBlend(t.color('glacier-hover'), t.color('glacier-surface')) : t.color('glacier-surface'),
              border: Border.all(color: hovered || chosen ? lit.withValues(alpha: 0.55) : t.color('glacier-border-subtle'), width: t.len('glacier-hairline')),
            ),
            child: child,
          ),
        );
    final press = onPressed;
    if (press == null) return card(false);
    return GlacierPressable(
      onPressed: press,
      semanticLabel: semanticLabel,
      builder: (context, state) => GlacierFocusRing(visible: state.focused, radius: 0, child: card(state.hovered)),
    );
  }
}

/// A panel with a caption across its top, as bluebulls' are ("BOT", "MARKETS"): small mono capitals, a count or
/// anything else at the end, a hairline under them, and [child] below.
class AdminPanel extends StatelessWidget {
  const AdminPanel({super.key, required this.title, required this.child, this.end, this.padding});
  final String title;
  final Widget child;
  final Widget? end;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AdminCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(2), t.space(3), t.space(2)),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.color('glacier-border-subtle'), width: t.len('glacier-hairline')))),
          child: Row(children: [
            Expanded(child: Text(title.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: adminCaption(t))),
            if (end != null) DefaultTextStyle.merge(style: adminCaption(t), child: end!),
          ]),
        ),
        Padding(padding: padding ?? EdgeInsets.all(t.space(3)), child: child),
      ]),
    );
  }
}

/// A card's heading: its boxed icon (or [lead]), its title, and anything at its end.
class AdminCardHead extends StatelessWidget {
  const AdminCardHead({super.key, required this.icon, required this.hue, required this.title, this.end, this.lead, this.subtitle});
  final LucideIcon icon;
  final Color hue;
  final String title;
  final String? subtitle;
  final Widget? end, lead;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: t.space(2)),
      child: Row(children: [
        lead ?? AdminDisc(icon, hue),
        SizedBox(width: t.space(2)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: 'semibold', height: 1.25)),
            if (subtitle != null) Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), height: 1.3)),
          ]),
        ),
        ?end,
      ]),
    );
  }
}

/// A place's heading, one line high: its boxed icon (or [lead]), its name, what it is for under it, and anything at
/// its end.
class AdminPlaceHead extends StatelessWidget {
  const AdminPlaceHead({super.key, required this.icon, required this.hue, required this.title, required this.hint, this.lead, this.end});
  final LucideIcon icon;
  final Color hue;
  final String title, hint;
  final Widget? lead, end;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    // In a card of its own, as everything here is (Matt, 2026-12-11: "make sure all content is inside a container as
    // well nothing should be \"floating\" in the admin UI").
    return Padding(
      padding: EdgeInsets.only(bottom: t.space(3)),
      child: AdminCard(
        padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2) + 2),
        child: AdminHeadRow(lead: lead ?? AdminDisc(icon, hue, size: 30), title: title, hint: hint, end: end),
      ),
    );
  }
}

/// A place's face, name and line under it, and anything at the end: a place head's row, and a pane's bar's.
class AdminHeadRow extends StatelessWidget {
  const AdminHeadRow({super.key, required this.lead, required this.title, required this.hint, this.end});
  final Widget lead;
  final String title, hint;
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(children: [
      lead,
      SizedBox(width: t.space(2) + 2),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('lg'), weight: 'bold', height: 1.2)),
          Text(hint, maxLines: 2, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), height: 1.35)),
        ]),
      ),
      if (end != null) ...[SizedBox(width: t.space(3)), end!],
    ]);
  }
}

/// A frame round a whole area: a list, or one of Uplink's own screens shown here. A hairline, the registration marks
/// on its corners, the page's ground inside, and what is in it cut to it.
class AdminFrame extends StatelessWidget {
  const AdminFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return BlueprintCorners(
      child: Container(
        decoration: BoxDecoration(color: t.color('glacier-bg'), border: Border.all(color: t.color('glacier-border-subtle'), width: t.len('glacier-hairline'))),
        padding: EdgeInsets.all(t.len('glacier-hairline')),
        child: ClipRect(child: child),
      ),
    );
  }
}

/// Words where there is nothing to show yet (no one chosen, a chat opening), in a card in the middle of the space.
class AdminEmpty extends StatelessWidget {
  const AdminEmpty(this.text, {super.key, this.icon, this.hue});
  final String text;
  final LucideIcon? icon;
  final Color? hue;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.space(4)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: AdminCard(padding: EdgeInsets.all(t.space(3)), child: AdminNote(text, icon: icon, hue: hue)),
        ),
      ),
    );
  }
}

/// A figure and what it counts: its caption in mono capitals over the figure, as a cell of the overview's strip.
class AdminStat extends StatelessWidget {
  const AdminStat({super.key, required this.icon, required this.hue, required this.value, required this.label, this.note});
  final LucideIcon icon;
  final Color hue;
  final String value, label;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(2), t.space(3), t.space(2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          AppIcon(icon, size: 12, color: hue),
          SizedBox(width: t.space(1) + 2),
          Expanded(child: Text(label.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: adminCaption(t))),
        ]),
        SizedBox(height: t.space(1)),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Directionality(textDirection: TextDirection.ltr, child: Text(value, style: adminFigures(t, size: '2xl', weight: 'semibold'))),
          if (note != null) ...[
            SizedBox(width: t.space(2)),
            Flexible(child: Text(note!, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))),
          ],
        ]),
      ]),
    );
  }
}

/// A small square tag: a count or a word, in mono.
class AdminChip extends StatelessWidget {
  const AdminChip(this.text, {super.key, this.hue});
  final String text;
  final Color? hue;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = hue ?? t.color('app-ink-2');
    return Container(
      padding: EdgeInsets.symmetric(horizontal: t.space(1) + 2, vertical: 1),
      decoration: BoxDecoration(color: (hue ?? t.color('app-ink')).withValues(alpha: 0.07), border: Border.all(color: ink.withValues(alpha: 0.4), width: t.len('glacier-hairline'))),
      child: Directionality(textDirection: TextDirection.ltr, child: Text(text.toUpperCase(), style: pageText(t, t.fontSize('xs') * 0.9, weight: 'semibold', color: ink, tracking: 0.6, mono: true, height: 1.3))),
    );
  }
}

/// A square button: filled with [hue] (the accent) with the sheet's dark ink on it, or a hairline frame on the panel.
class AdminButton extends StatelessWidget {
  const AdminButton({super.key, required this.label, required this.onPressed, this.icon, this.hue, this.filled = false});
  final String label;
  final LucideIcon? icon;
  final Color? hue;
  final bool filled;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final h = hue ?? (filled ? t.color('glacier-accent-solid') : t.color('app-ink'));
    final on = t.color('glacier-accent-contrast');
    final off = onPressed == null;
    return GlacierPressable(
      onPressed: onPressed,
      semanticLabel: label,
      builder: (context, state) => GlacierFocusRing(
        visible: state.focused,
        radius: 0,
        child: Opacity(
          opacity: off ? 0.45 : 1,
          child: Container(
            height: t.len('glacier-control-height-sm'),
            padding: EdgeInsets.symmetric(horizontal: t.space(3)),
            decoration: BoxDecoration(
              color: filled ? (state.hovered ? Color.alphaBlend(const Color(0x22FFFFFF), h) : h) : (state.hovered ? h.withValues(alpha: 0.1) : null),
              border: Border.all(color: filled ? h : h.withValues(alpha: 0.4), width: t.len('glacier-hairline')),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[AppIcon(icon!, size: 14, color: filled ? on : h), SizedBox(width: t.space(2) - 2)],
              Text(label, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: filled ? on : h)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Words on the page's quiet ink, for a note under a panel or an empty list.
class AdminNote extends StatelessWidget {
  const AdminNote(this.text, {super.key, this.icon, this.hue});
  final String text;
  final LucideIcon? icon;
  final Color? hue;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (icon != null) ...[Padding(padding: const EdgeInsets.only(top: 1), child: AppIcon(icon!, size: 13, color: hue ?? t.color('app-ink-3'))), SizedBox(width: t.space(2))],
      Expanded(child: Text(text, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), height: 1.45))),
    ]);
  }
}
