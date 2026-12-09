import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../inbox/inbox.dart';
import '../claude/claude_network.dart';
import '../kit/settings_type.dart';
import '../sms.dart';
import 'common.dart' show messageWhen;
import 'thread.dart' show LinkedText;

/// An app's cards under its message ([InboxMessage.cards]; Matt, 2026-12-09: "get bot messages to show the detail cards
/// under messages like updates I get from staging alerts in hellotrade"), each as Slack draws an attachment: the
/// app's colour down its leading edge, then who, a title, the words, fields two to a row, a footer with its time, and
/// buttons that open their address. Nothing on one answers back to the app; that is Slack's own to do.
List<Widget> inboxCards(BuildContext context, InboxMessage m) => [
      for (final (i, c) in m.cards.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 && m.shownText.isEmpty && m.media.isEmpty ? 0 : context.tokens.space(1)),
          child: InboxCardView(key: ValueKey('card-${m.id}-$i'), card: c),
        ),
    ];

class InboxCardView extends StatelessWidget {
  const InboxCardView({super.key, required this.card, this.maxWidth = 440});
  final InboxCard card;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = card;
    final ink = t.color('app-ink');
    final ink3 = t.color('app-ink-3');
    final small = pageText(t, t.fontSize('sm'), color: ink, height: 1.35);
    final label = pageText(t, t.fontSize('xs'), weight: 'semibold', color: ink3, height: 1.3);
    final radius = BorderRadius.circular(t.lenOf('0.625rem'));
    final gap = SizedBox(height: t.space(1));

    Widget field(InboxCardField f) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (f.title.isNotEmpty) Text(f.title, style: label),
          if (f.value.isNotEmpty) LinkedText(f.value, ink: ink, style: small),
        ]);

    // Short fields two to a row, as Slack lays them; a long one across the card.
    final rows = <Widget>[];
    for (var i = 0; i < c.fields.length; i++) {
      final f = c.fields[i];
      final next = i + 1 < c.fields.length ? c.fields[i + 1] : null;
      if (f.short && next != null && next.short) {
        rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: field(f)),
          SizedBox(width: t.space(3)),
          Expanded(child: field(next)),
        ]));
        i++;
      } else {
        rows.add(field(f));
      }
    }

    final footer = [if (c.footer.isNotEmpty) c.footer, if (c.date != null) messageWhen(c.date!)].join('  ·  ');
    final body = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (c.author.isNotEmpty) ...[Text(c.author, style: label), gap],
      if (c.title.isNotEmpty) ...[
        c.link == null
            ? Text(c.title, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: ink, height: 1.3))
            : GlacierPressable(
                onPressed: () => Sms.instance.openLink(c.link!),
                // Underlined as a link in a message's words is (LinkedText).
                builder: (context, state) => Text(c.title,
                    style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: ink, height: 1.3)
                        .copyWith(decoration: TextDecoration.underline, decorationColor: ink.withValues(alpha: state.hovered ? 1 : 0.5))),
              ),
        if (c.text.isNotEmpty || rows.isNotEmpty) gap,
      ],
      if (c.text.isNotEmpty) LinkedText(c.text, ink: ink, style: small),
      for (final (i, r) in rows.indexed) Padding(padding: EdgeInsets.only(top: i == 0 && c.text.isEmpty ? 0 : t.space(2)), child: r),
      if (c.buttons.isNotEmpty)
        Padding(
          padding: EdgeInsets.only(top: t.space(2)),
          child: Wrap(spacing: t.space(1), runSpacing: t.space(1), children: [
            for (final b in c.buttons)
              Semantics(
                button: true,
                link: true,
                label: b.text,
                child: GlacierPressable(
                  // The Claude chat's own buttons (Stop) are the app's to do, not a page to open.
                  onPressed: () => ClaudeNetwork.owns(b.url) ? ClaudeNetwork.instance.act(b.url) : Sms.instance.openLink(b.url),
                  builder: (context, state) => Container(
                    padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1)),
                    decoration: BoxDecoration(
                      color: state.hovered || state.pressed ? t.color('app-paper-3') : t.color('app-paper'),
                      border: Border.all(color: t.color('app-rule')),
                      borderRadius: BorderRadius.circular(t.lenOf('0.5rem')),
                    ),
                    child: Text(b.text, style: pageText(t, t.fontSize('sm'), weight: 'medium', color: ink)),
                  ),
                ),
              ),
          ]),
        ),
      if (footer.isNotEmpty) Padding(padding: EdgeInsets.only(top: t.space(2)), child: Text(footer, style: pageText(t, t.fontSize('xs'), color: ink3, height: 1.3))),
    ]);

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        // An attachment's line above it, outside its edge, as Slack has it.
        if (c.pretext.isNotEmpty) Padding(padding: EdgeInsets.only(bottom: t.space(1)), child: LinkedText(c.pretext, ink: ink, style: small)),
        ClipRRect(
          borderRadius: radius,
          child: Container(
            decoration: BoxDecoration(color: t.color('app-paper-2'), border: Border.all(color: t.color('app-rule')), borderRadius: radius),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // The app's colour (an alert's red, a resolved one's green), else a quiet one.
                Container(width: 4, color: c.color == null ? t.color('app-ink-4') : Color(c.color!)),
                Expanded(child: Padding(padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(2), t.space(3), t.space(2) + 2), child: body)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
