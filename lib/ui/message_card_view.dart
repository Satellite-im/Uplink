/// An app's card in a space's message drawn (lib/voice/message_card.dart; Matt, 2026-12-10: "custom embeds users click
/// to open a trade in the trading app"): the app's accent down its start edge, the host it opens, its title and words,
/// its facts in a row, its buttons, and its footer.
///
/// A press on it opens its link, and a button opens the button's; the system hands an https link to the app that claims
/// it (a universal link on an iPhone or a Mac, an App Link on Android), so a trading app's card opens the trade in that
/// app, and its site where it is not installed. A button that has only an id is for the app that made the card (its
/// own page with the SDK's `<uplink-chat>` acts on it), and is not drawn here.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../kit/settings_type.dart';
import '../sms.dart' show Sms;
import '../voice/hangout.dart' show HangoutMessage;
import '../voice/message_card.dart';
import 'circles/blend_invite.dart' show BlendOfferButton;

/// [m]'s cards, one under another, each no wider than [maxWidth]; none where it has none.
List<Widget> messageCardsUnder(BuildContext context, HangoutMessage m, {required double maxWidth, Color? ground, Color? ink}) {
  final t = context.tokens;
  return [
    for (final (i, c) in m.cards.indexed)
      Padding(
        padding: EdgeInsets.only(top: t.space(1)),
        child: MessageCardView(key: ValueKey('message-card-${m.id}-$i'), card: c, maxWidth: maxWidth, ground: ground, ink: ink),
      ),
  ];
}

/// [card] drawn, no wider than [maxWidth].
class MessageCardView extends StatelessWidget {
  const MessageCardView({super.key, required this.card, this.maxWidth = 360, this.ground, this.ink, this.open});
  final MessageCard card;
  final double maxWidth;

  /// The card's ground and words, where the chat's look says (an era's paper); the page's otherwise.
  final Color? ground, ink;

  /// What opens a link: the system's way, unless a test says.
  final void Function(String link)? open;

  void _open(String link) {
    if (open != null) return open!(link);
    unawaited(Sms.instance.openLink(link));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = card;
    final ink = this.ink ?? t.color('app-ink');
    final soft = this.ink?.withValues(alpha: 0.75) ?? t.color('app-ink-2');
    final faint = this.ink?.withValues(alpha: 0.6) ?? t.color('app-ink-3');
    final accent = c.argb != null ? Color(c.argb!) : t.color('app-rule');
    final radius = BorderRadius.circular(t.lenOf('0.9rem'));
    final host = c.host;
    final buttons = c.openable;
    final words = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (host != null) ...[
        Text(host, key: const ValueKey('message-card-host'), maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: faint)),
        SizedBox(height: t.space(1)),
      ],
      if (c.title.isNotEmpty) Text(c.title, key: const ValueKey('message-card-title'), maxLines: 3, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: ink, height: 1.3)),
      if (c.description.isNotEmpty) ...[
        if (c.title.isNotEmpty) const SizedBox(height: 2),
        Text(c.description, key: const ValueKey('message-card-words'), maxLines: 8, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), color: soft, height: 1.35)),
      ],
      if (c.fields.isNotEmpty) ...[
        SizedBox(height: t.space(2)),
        Wrap(spacing: t.space(4), runSpacing: t.space(2), children: [
          for (final f in c.fields)
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (f.name.isNotEmpty) Text(f.name, style: pageText(t, t.fontSize('xs'), color: faint)),
              Text(f.value, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: ink)),
            ]),
        ]),
      ],
      if (buttons.isNotEmpty) ...[
        SizedBox(height: t.space(3)),
        Wrap(spacing: t.space(2), runSpacing: t.space(2), children: [
          for (final (i, b) in buttons.indexed) BlendOfferButton(key: ValueKey('message-card-button-$i'), label: b.label, primary: i == 0, onPress: () => _open(b.link)),
        ]),
      ],
      if (c.footer.isNotEmpty) ...[
        SizedBox(height: t.space(2)),
        Text(c.footer, key: const ValueKey('message-card-footer'), maxLines: 2, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: faint)),
      ],
    ]);
    final box = ClipRRect(
      borderRadius: radius,
      child: Container(
        decoration: BoxDecoration(color: ground ?? t.color('app-paper-2'), borderRadius: radius, border: Border.all(color: t.color('app-rule'))),
        child: Stack(children: [
          Padding(padding: EdgeInsetsDirectional.fromSTEB(t.space(3) + 4, t.space(3), t.space(3), t.space(3)), child: words),
          // The app's accent down the start edge, as a chat app's cards carry theirs.
          PositionedDirectional(start: 0, top: 0, bottom: 0, child: Container(key: const ValueKey('message-card-accent'), width: 4, color: accent)),
        ]),
      ),
    );
    final link = c.link;
    final drawn = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: link == null
          ? box
          : Semantics(
              link: true,
              label: host == null ? c.head : '${c.head}, $host',
              child: GlacierPressable(
                onPressed: () => _open(link),
                builder: (context, state) => AnimatedOpacity(duration: const Duration(milliseconds: 90), opacity: state.pressed ? 0.85 : 1, child: box),
              ),
            ),
    );
    return KeyedSubtree(key: ValueKey('message-card-${c.kind}'), child: drawn);
  }
}
