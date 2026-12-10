import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../ai/qwen.dart';
import '../app_state.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../backgrounds.dart' show lookCorner;
import '../composer_handoff.dart';
import '../inbox/inbox.dart' show InboxChat;
import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../sms.dart' show Conversation;
import '../summaries.dart';
import '../tldr.dart';
import '../voice/voice.dart' show VoiceChannel;
import 'circles/circle_face.dart' show spaceKindIcon;
import 'circles/circle_screen.dart' show CircleRowFace;
import 'common.dart' show Avatar, UnreadBadge, listWhen;
import 'inbox_ui.dart' show inboxMark, openInboxChat;
import 'shell.dart' show AppShell;

/// The TL;DR dashboard (Matt, 2026-12-08: "I'd like the screen that shows the uplink logo and says "start a
/// conversation" to have a switch on it that says "Enable TL;DR Dashboard" and create a dashboard with cards that
/// summarize the last 24 hours of messages with anything missed in circles dms and chats highlighted first").
///
/// The pane beside the list, while nothing is open in it, shows the logo and a switch under its words ([TldrSwitch]);
/// turned on, the pane is the dashboard instead ([TldrPane]), with the same switch at its top to turn it off. A phone
/// held upright has no pane beside its list, so no dashboard either. What the dashboard reads, and from where, is
/// lib/tldr.dart's.
///
/// - At its top, a tile for each kind, Circles, DMs and Chats: how many of their messages were missed, and how many
///   came in the day.
/// - Then a card for each conversation, and for each circle with all its spaces together: the missed first, each
///   ringed in the page's ink (Uplink's accent is its ink) with how many are unread on it, an "@" where one of them
///   mentions the person; then the rest of the day. A card sums up what was said in a sentence by the device's own
///   model where it has one, or else shows its newest lines, and says how many messages came and who wrote them.
///   Pressed, it opens the conversation, the chat or the space, which is where it is read.
/// - Where someone else wrote last, three replies the device's model suggests stand at a card's foot; one pressed
///   opens the conversation with its words written in, to send or change (lib/composer_handoff.dart).
/// - Over it all, a slim bar while the device's model is at work ([TldrAiBar]; Matt, 2026-12-09: "show the AI's
///   progress for summarizing on a small slim topbar on TL;DR"): how far it has got through the cards, or how much of
///   the model has come while it is fetched, or where it can be fetched. Gone while there is nothing to say.
const tldrChoice = 'tldr_dashboard';

/// Whether the person turned the dashboard on: off until they do.
bool tldrChosen(AppState app) => app.flag(tldrChoice, fallback: false);

/// The pane while nothing is open in it: the dashboard where it is turned on, else [nothing], the logo and its words.
class TldrPane extends StatelessWidget {
  const TldrPane({super.key, required this.nothing});
  final Widget nothing;

  @override
  Widget build(BuildContext context) {
    final app = AppState.maybeOf(context);
    return app != null && tldrChosen(app) ? const TldrDashboard(key: ValueKey('tldr-dashboard')) : nothing;
  }
}

/// "Enable TL;DR Dashboard", under the logo's words and at the dashboard's top. [ink]: its words' colour where the
/// page has its own (Dial-Up's window ink).
class TldrSwitch extends StatelessWidget {
  const TldrSwitch({super.key, this.ink});
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final app = AppState.maybeOf(context);
    if (app == null) return const SizedBox.shrink();
    final t = context.tokens;
    return GlacierSwitch(
      key: const ValueKey('tldr-switch'),
      checked: tldrChosen(app),
      onCheckedChange: (on) => app.setFlag(tldrChoice, on),
      label: Tr('Enable TL;DR Dashboard', style: pageText(t, t.fontSize('sm'), weight: 'medium', color: ink ?? t.color('app-ink-2'))),
    );
  }
}

/// The dashboard itself: the day read ([TldrDay]) while it is shown, and let go with it.
class TldrDashboard extends StatefulWidget {
  const TldrDashboard({super.key, this.clock});

  /// Now, for a test; the device's clock where null.
  final DateTime Function()? clock;

  @override
  State<TldrDashboard> createState() => _TldrDashboardState();
}

class _TldrDashboardState extends State<TldrDashboard> {
  TldrDay? _day;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _day ??= TldrDay(app: AppState.of(context), clock: widget.clock)..start();
    if (Qwen.deviceRunsIt) unawaited(Qwen.instance.look());
  }

  @override
  void dispose() {
    _day?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final day = _day!;
    return ColoredBox(
      color: t.color('glacier-bg'),
      child: ListenableBuilder(
        listenable: day,
        builder: (context, _) => LayoutBuilder(builder: (context, box) {
          final cards = day.cards;
          final missed = [for (final c in cards) if (c.missed) c];
          final rest = [for (final c in cards) if (!c.missed) c];
          final pad = box.maxWidth < 520 ? t.space(4) : t.space(6);
          final across = box.maxWidth - 2 * pad;
          final gap = t.space(3);
          // As many cards side by side as are each at least about 300 across, up to three.
          final columns = ((across + gap) ~/ (t.lenOf('18.75rem') + gap)).clamp(1, 3);
          // The slim bar over the cards, staying put while they scroll. The top of the screen is one safe area (Matt,
          // 2026-12-09: "make sure the top titlebar on android is saved as a unified safe area the summaries and
          // replies on this device banner goes behind the android wifi and battery"): the bar takes the phone's
          // status bar into its own ground, its words under it, or with no bar the page's ground keeps that height;
          // the cards are not told of it again.
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TldrAiBar(day: day, top: MediaQuery.paddingOf(context).top, pad: pad),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: SingleChildScrollView(
            key: const ValueKey('tldr-scroll'),
            padding: EdgeInsets.all(pad),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const _Head(),
              SizedBox(height: t.space(5)),
              _Tiles(cards: cards),
              SizedBox(height: t.space(6)),
              if (cards.isEmpty)
                _Empty(reading: day.reading)
              else ...[
                if (missed.isNotEmpty) ...[
                  _Heading(words: 'Missed'.t),
                  SizedBox(height: t.space(3)),
                  _Cards(cards: missed, day: day, columns: columns, gap: gap),
                  SizedBox(height: t.space(6)),
                ],
                if (rest.isNotEmpty) ...[
                  _Heading(words: 'Also in the last 24 hours'.t),
                  SizedBox(height: t.space(3)),
                  _Cards(cards: rest, day: day, columns: columns, gap: gap),
                ],
                if (day.reading) ...[
                  SizedBox(height: t.space(4)),
                  Tr('Reading the last day…', key: const ValueKey('tldr-reading'), style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                ],
              ],
            ]),
                ),
              ),
            ),
          ]);
        }),
      ),
    );
  }
}

/// The dashboard's name, what it covers, and the switch that turns it off.
class _Head extends StatelessWidget {
  const _Head();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: t.space(4),
      runSpacing: t.space(3),
      children: [
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Text('TL;DR', style: pageText(t, t.fontSize('2xl'), weight: 'bold', color: t.color('app-ink'), height: 1.15))),
          SizedBox(height: t.space(1)),
          Tr('The last 24 hours', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
        ]),
        const TldrSwitch(),
      ],
    );
  }
}

/// A tile for each kind, side by side: Circles, DMs and Chats.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.cards});
  final List<TldrCard> cards;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget tile(TldrKind kind) {
      final mine = [for (final c in cards) if (c.kind == kind) c];
      return Expanded(
        child: _Tile(
          kind: kind,
          missed: mine.fold(0, (n, c) => n + (c.missed ? c.unread : 0)),
          messages: mine.fold(0, (n, c) => n + c.count),
        ),
      );
    }

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      tile(TldrKind.circle),
      SizedBox(width: t.space(3)),
      tile(TldrKind.dm),
      SizedBox(width: t.space(3)),
      tile(TldrKind.chat),
    ]);
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.kind, required this.missed, required this.messages});
  final TldrKind kind;
  final int missed;
  final int messages;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (icon, name) = switch (kind) {
      TldrKind.circle => (Lucide.circleDot, 'Circles'.t),
      TldrKind.dm => (Lucide.circleUser, 'DMs'.t),
      TldrKind.chat => (Lucide.users, 'Chats'.t),
    };
    final said = missed > 0 ? '{n} missed'.tf({'n': missed}) : 'Nothing missed'.t;
    final count = messages == 1 ? '1 message'.t : '{n} messages'.tf({'n': messages});
    return Semantics(
      container: true,
      label: '$name, $said, $count',
      child: ExcludeSemantics(
        child: Container(
          key: ValueKey('tldr-tile-${kind.name}'),
          padding: EdgeInsets.all(t.space(3)),
          decoration: BoxDecoration(
            color: t.color('app-paper-2'),
            borderRadius: BorderRadius.circular(lookCorner(t, '0.9rem')),
            border: Border.all(color: t.color('app-rule')),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              AppIcon(icon, size: 15, strokeWidth: 2.2, wash: false, color: t.color('app-ink-2')),
              SizedBox(width: t.space(2)),
              Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color('app-ink-2')))),
            ]),
            SizedBox(height: t.space(2)),
            Text(
              said,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: pageText(t, t.fontSize('lg'), weight: missed > 0 ? 'bold' : 'medium', color: t.color(missed > 0 ? 'app-ink' : 'app-ink-3'), height: 1.3),
            ),
            Text(count, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
          ]),
        ),
      ),
    );
  }
}

/// A section's name over its cards.
class _Heading extends StatelessWidget {
  const _Heading({required this.words});
  final String words;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(header: true, child: Text(words, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color('app-ink-2'))));
  }
}

/// Nothing in the day, or nothing read yet.
class _Empty extends StatelessWidget {
  const _Empty({required this.reading});
  final bool reading;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.space(8)),
      child: Column(children: [
        AppIcon(reading ? Lucide.sparkles : Lucide.checkCheck, size: 28, strokeWidth: 2, wash: false, color: t.color('app-ink-3')),
        SizedBox(height: t.space(3)),
        Text(reading ? 'Reading the last day…'.t : 'Nothing in the last 24 hours'.t, textAlign: TextAlign.center, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink-2'))),
        if (!reading) ...[
          SizedBox(height: t.space(1)),
          Tr('What your circles, DMs and chats say will be summed up here.', textAlign: TextAlign.center, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
        ],
      ]),
    );
  }
}

/// [cards] in rows of [columns], each row as tall as its tallest card, so a row's cards line up and their counts
/// stand on one line.
class _Cards extends StatelessWidget {
  const _Cards({required this.cards, required this.day, required this.columns, required this.gap});
  final List<TldrCard> cards;
  final TldrDay day;
  final int columns;
  final double gap;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < cards.length; i += columns) ...[
          if (i > 0) SizedBox(height: gap),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) SizedBox(width: gap),
                Expanded(child: i + j < cards.length ? TldrCardView(card: cards[i + j], summary: day.summaryOf(cards[i + j]), replies: day.repliesOf(cards[i + j])) : const SizedBox()),
              ],
            ]),
          ),
        ],
      ]);
}

/// One card: its face, name and kind, when, how many are unread; what was said; how many messages and who wrote them.
class TldrCardView extends StatelessWidget {
  const TldrCardView({super.key, required this.card, this.summary, this.replies});
  final TldrCard card;

  /// The device's model's sentence on it, where it made one: shown in place of its newest lines.
  final String? summary;

  /// Replies the device's model suggests, where someone else wrote last: at its foot, each opening the conversation
  /// with its words written in.
  final List<String>? replies;

  /// The most of its newest lines shown where it has no sentence.
  static const lines = 3;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = card;
    final missed = c.missed;
    final face = t.lenOf('2.5rem');
    final kind = switch (c.kind) {
      TldrKind.circle => 'Circle'.t,
      TldrKind.dm => 'DM'.t,
      TldrKind.chat => 'Chat'.t,
    };
    final where = [kind, if (c.where != null && c.where!.isNotEmpty) c.where!].join(' · ');
    final count = c.count == 1 ? '1 message'.t : '{n} messages'.tf({'n': c.count});
    final writers = c.writers;
    final who = writers.isEmpty ? '' : ' · ${writers.take(3).join(', ')}${writers.length > 3 ? ' +${writers.length - 3}' : ''}';
    // The missed wear a line round them in the page's ink, as the conversation open beside the list does: the same
    // room is kept round the rest, so every card's words stand where the others' do.
    final rim = missed ? 2.0 : 1.0;
    final newest = c.lines.length > lines ? c.lines.sublist(c.lines.length - lines) : c.lines;
    return GlacierPressable(
      key: ValueKey('tldr-card-${c.key}'),
      onPressed: () => openTldrCard(context, c),
      semanticLabel: [
        c.title,
        where,
        if (c.unread > 0) '{n} unread'.tf({'n': c.unread}),
        summary ?? (newest.isEmpty ? '' : '${newest.last.who}: ${newest.last.text}'),
      ].where((s) => s.isNotEmpty).join(', '),
      builder: (context, state) => Container(
        decoration: BoxDecoration(
          color: t.color(state.pressed ? 'app-paper-3' : 'app-paper-2'),
          borderRadius: BorderRadius.circular(lookCorner(t, '1rem')),
          border: Border.all(color: missed ? t.color('app-ink') : t.color(state.hovered ? 'app-ink-4' : 'app-rule'), width: rim),
        ),
        padding: EdgeInsets.all(t.space(4) - rim),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ExcludeSemantics(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              _Face(card: c, size: face),
              SizedBox(width: t.space(3)),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(ownWords(c.title), maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: missed ? 'bold' : 'semibold', color: t.color('app-ink'))),
                  Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                ]),
              ),
              SizedBox(width: t.space(2)),
              Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                Text(listWhen(c.last), style: pageText(t, t.fontSize('xs'), weight: missed ? 'semibold' : 'regular', color: t.color(missed ? 'app-ink' : 'app-ink-3'))),
                if (c.unread > 0) ...[
                  SizedBox(height: t.space(1)),
                  // A muted one's in the faint ink: counted, not missed.
                  UnreadBadge(key: ValueKey('tldr-unread-${c.key}'), count: c.unread, mentioned: c.mentioned, color: c.muted ? t.color('app-ink-4') : t.unread),
                ],
              ]),
            ]),
            SizedBox(height: t.space(3)),
            if (summary != null)
              Text.rich(
                key: ValueKey('tldr-summary-${c.key}'),
                TextSpan(children: [
                  // A summary, as the list marks one: the model's mark, then its sentence.
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(end: t.space(1)),
                      child: AppIcon(Lucide.sparkles, size: 13, strokeWidth: 2.2, wash: false, color: t.color('app-ink-2')),
                    ),
                  ),
                  TextSpan(text: ownWords(summary!)),
                ]),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: pageText(t, t.fontSize('sm'), color: t.color('app-ink'), height: 1.4),
              )
            else
              for (final l in newest)
                Text.rich(
                  TextSpan(children: [
                    if (l.who.isNotEmpty) TextSpan(text: '${ownWords(l.who)}: ', style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color(l.mine ? 'app-ink-3' : 'app-ink-2'))),
                    TextSpan(text: ownWords(l.text)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: pageText(t, t.fontSize('sm'), color: t.color(l.mine ? 'app-ink-3' : 'app-ink-2'), height: 1.4),
                ),
            ]),
          ),
          // The device's model's replies: each opens the conversation with its words written in.
          if (replies != null && replies!.isNotEmpty) ...[
            SizedBox(height: t.space(3)),
            Wrap(
              key: ValueKey('tldr-replies-${c.key}'),
              spacing: t.space(2),
              runSpacing: t.space(2),
              children: [for (final r in replies!) _ReplyChip(words: r, onPressed: () => openTldrCard(context, c, write: r))],
            ),
          ],
          SizedBox(height: t.space(3)),
          // At the card's foot, level with the counts of the cards beside it.
          const Spacer(),
          ExcludeSemantics(child: Text('$count$who', maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))),
        ]),
      ),
    );
  }
}

/// A card's face: the circle's, the space's with its kind's mark, the chat's with its network's, the people's.
class _Face extends StatelessWidget {
  const _Face({required this.card, required this.size});
  final TldrCard card;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final circle = card.circle;
    if (circle != null) return CircleRowFace(circle: circle, size: size);
    final network = card.network;
    final opens = card.opens;
    final Widget? badge = network != null
        ? inboxMark(network, size: 14, badge: true)
        : opens is VoiceChannel
            ? AppIcon(spaceKindIcon(opens.kind), size: 11, strokeWidth: 2.4, wash: false, color: t.color('app-ink-2'))
            : null;
    return SizedBox.square(dimension: size, child: Avatar(people: card.people, size: size, badge: badge, badgeRing: t.color('app-paper-2')));
  }
}

/// Opens what [c] is of, where it is read: the conversation, the chat on its network, or the space (a circle's in its
/// circle).
void openTldrCard(BuildContext context, TldrCard c, {String? write}) {
  final shell = AppShell.maybeOf(context);
  switch (c.opens) {
    case final Conversation conversation:
      if (write != null) ComposerHandoff.put('text:${conversation.id}', write);
      shell?.openThread(conversation.id, conversation.people);
    case final InboxChat chat:
      final network = c.network;
      if (network == null) return;
      if (write != null) ComposerHandoff.put('net:${network.id}:${chat.id}', write);
      openInboxChat(context, network, chat);
    case final VoiceChannel space:
      if (write != null) ComposerHandoff.put('space:${space.seed}', write);
      shell?.openSpace(space);
  }
}

/// A reply the device's model suggests, on a TL;DR card: on the card's ground, as the composer's replies are on the
/// page's.
class _ReplyChip extends StatelessWidget {
  const _ReplyChip({required this.words, required this.onPressed});
  final String words;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GlacierPressable(
      onPressed: onPressed,
      semanticLabel: 'Reply: {words}'.tf({'words': words}),
      builder: (context, state) => Container(
        padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1) + 2),
        decoration: BoxDecoration(
          color: t.color(state.pressed ? 'app-paper-3' : 'glacier-bg'),
          borderRadius: BorderRadius.circular(t.radius('full')),
          border: Border.all(color: t.color(state.hovered ? 'app-ink-4' : 'app-rule')),
        ),
        child: Text(
          ownWords(words),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: pageText(t, t.fontSize('xs'), weight: 'medium', color: t.color('app-ink')),
        ),
      ),
    );
  }
}

/// The card over the dashboard while the device's model is summing up the cards (Matt, 2026-12-09: "show the AI's
/// progress for summarizing on a small slim topbar on TL;DR"; Matt, 2026-12-10: "Only show the summarizing bar when the
/// messages are actually being summarized … while it's summarizing show it in a card at the top with an animation like
/// claude's ultracode"). It says how far the model has got, Summarizing on this device, 3 of 12 ([TldrDay.thinking]),
/// with a hairline filled as far, a light sweeping along its rim and over its words in the reading direction, and its
/// sparkle breathing; all still where the system asks for less motion.
///
/// Only while a sentence is being made: not while the model is idle, makes replies, is fetched (Settings › Messages has
/// the model, its Download and its progress), or where the person turned summaries off.
///
/// [top]: the phone's status bar over it (MediaQuery's padding at the top). The card stands under it on the page's own
/// ground, so there is no split under it; with nothing to say, an empty space as tall, so what is under it starts below
/// it too. [pad]: the page's margin at its sides.
class TldrAiBar extends StatelessWidget {
  const TldrAiBar({super.key, required this.day, this.top = 0, this.pad = 16});
  final TldrDay day;
  final double top;
  final double pad;

  @override
  Widget build(BuildContext context) {
    final app = AppState.maybeOf(context);
    final q = Qwen.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([day, q]),
      builder: (context, _) {
        final thinking = day.thinking;
        if (app == null || !Summaries.chosen(app) || thinking == null) return SizedBox(height: top);
        final t = context.tokens;
        return Padding(
          padding: EdgeInsetsDirectional.fromSTEB(pad, top + t.space(3), pad, 0),
          child: TldrSummingCard(
            key: const ValueKey('tldr-ai-thinking'),
            words: thinking.done == 0 && q.state == QwenState.ready
                ? 'Starting the on-device model…'.t
                : 'Summarizing on this device · {done} of {of}'.tf({
                    'done': thinking.done + 1 > thinking.of ? thinking.of : thinking.done + 1,
                    'of': thinking.of,
                  }),
            share: thinking.of == 0 ? 0 : thinking.done / thinking.of,
          ),
        );
      },
    );
  }
}

/// The summarizing card itself: [words] beside a breathing sparkle, a hairline filled to [share], and a light
/// sweeping along its rim and over its words. One controller drives it all; the rim is painted and the sparkle moved
/// without building anything again, and only the words' shade is drawn anew each frame.
class TldrSummingCard extends StatefulWidget {
  const TldrSummingCard({super.key, required this.words, required this.share});
  final String words;
  final double share;

  /// How long the light takes to cross the card once.
  static const sweep = Duration(milliseconds: 2400);

  @override
  State<TldrSummingCard> createState() => _TldrSummingCardState();
}

class _TldrSummingCardState extends State<TldrSummingCard> with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(vsync: this, duration: TldrSummingCard.sweep);

  /// The sparkle's breath, twice a sweep: 0 at rest, 1 at its fullest.
  late final Animation<double> _breath = _run.drive(_Breath());

  /// Still where the system asks for less motion: the light stands at the card's middle, the sparkle at rest.
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context) || context.tokens.reducedMotion;
    if (_still) {
      _run
        ..stop()
        ..value = 0.5;
    } else if (!_run.isAnimating) {
      _run.repeat();
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = t.color('app-ink');
    final soft = t.color('app-ink-2');
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final corner = lookCorner(t, '0.9rem');
    final words = Text(
      widget.words,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: const Color(0xFFFFFFFF)),
    );
    return RepaintBoundary(
      child: CustomPaint(
        foregroundPainter: _Rim(run: _run, ink: ink, rule: t.color('app-rule'), corner: corner, rtl: rtl),
        child: Container(
          decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(corner)),
          padding: EdgeInsets.fromLTRB(t.space(3) + 2, t.space(3), t.space(3) + 2, t.space(3) - 2),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              FadeTransition(
                opacity: _breath.drive(Tween(begin: 0.55, end: 1.0)),
                child: ScaleTransition(
                  scale: _breath.drive(Tween(begin: 0.86, end: 1.08)),
                  child: AppIcon(Lucide.sparkles, size: 15, strokeWidth: 2.2, wash: false, color: ink),
                ),
              ),
              SizedBox(width: t.space(2)),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  label: widget.words,
                  child: ExcludeSemantics(
                    // The light over the words: the ink, brighter where the light is (the page's paper mixed in).
                    child: AnimatedBuilder(
                      animation: _run,
                      child: words,
                      builder: (context, child) => ShaderMask(
                        blendMode: BlendMode.srcIn,
                        shaderCallback: (box) => _light(box, _run.value, rtl, [soft, ink, t.color('app-ink-4'), ink, soft]),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ]),
            SizedBox(height: t.space(2) + 2),
            // The hairline: the share done, in the page's ink, eased as it moves.
            ClipRRect(
              borderRadius: BorderRadius.circular(t.radius('full')),
              child: SizedBox(
                height: 2,
                child: ColoredBox(
                  color: t.color('app-rule'),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: widget.share.clamp(0.0, 1.0)),
                      duration: const Duration(milliseconds: 300),
                      builder: (context, v, _) => FractionallySizedBox(
                        widthFactor: v,
                        heightFactor: 1,
                        child: ColoredBox(color: ink),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A band of [colors] across [box], at [at] of its way from the reading start to the end (a little before and after,
/// so it comes in and goes out whole).
Shader _light(Rect box, double at, bool rtl, List<Color> colors) {
  final band = box.width * 0.45 + 1;
  final x = -band + (box.width + 2 * band) * at;
  final from = rtl ? box.right - x : box.left + x;
  final to = rtl ? from - band : from + band;
  return LinearGradient(
    colors: [colors.first, ...colors, colors.last],
    stops: const [0, 0, 0.3, 0.5, 0.7, 1, 1],
  ).createShader(Rect.fromPoints(Offset(from < to ? from : to, box.top), Offset(from < to ? to : from, box.bottom)));
}

/// 0 at rest to 1 at its fullest and back, twice a sweep.
class _Breath extends Animatable<double> {
  @override
  double transform(double t) => 0.5 - 0.5 * math.cos(t * 4 * math.pi);
}

/// The card's rim: a hairline in the page's rule, and over it the light, a brighter band in the ink crossing it.
class _Rim extends CustomPainter {
  _Rim({required this.run, required this.ink, required this.rule, required this.corner, required this.rtl}) : super(repaint: run);
  final Animation<double> run;
  final Color ink, rule;
  final double corner;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius((Offset.zero & size).deflate(0.5), Radius.circular(corner));
    canvas.drawRRect(r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = rule);
    final faint = ink.withValues(alpha: 0);
    canvas.drawRRect(
      r.deflate(0.25),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = _light(Offset.zero & size, run.value, rtl, [faint, ink.withValues(alpha: 0.35), ink, ink.withValues(alpha: 0.35), faint]),
    );
  }

  @override
  bool shouldRepaint(_Rim old) => old.ink != ink || old.rule != rule || old.corner != corner || old.rtl != rtl || old.run != run;
}
