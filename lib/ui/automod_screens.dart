// The automod's screens (lib/automod/; Matt, 2026-12-11: "messages held in review should show up for circle owners and
// in the SDK's admin panel"): its settings, for a circle (its signed list) or a space of no circle (the space's signed
// rules); what it held, to let through or take away, with a local model's second look where the moderator chose one;
// the line a moderator sees over a space's chat while something there waits; and why a message didn't go.
//
// [AutomodReview] is the one review list: in a circle's settings, a space's, and the admin app (apps/admin).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../automod/automod.dart';
import '../automod/automod_ai.dart';
import '../circles/circles.dart';
import '../kit/settings_kit.dart';
import '../l10n/words.dart';
import '../voice/channels.dart';
import '../voice/hangout.dart';
import '../voice/voice.dart' show SpaceKind;
import 'circles/new_circle.dart' show askCircleWords;
import 'common.dart';

/// Each level as a person reads it, and what it does.
String automodLevelLabel(AutomodLevel l) => switch (l) {
      AutomodLevel.off => 'Off'.t,
      AutomodLevel.relaxed => 'Relaxed'.t,
      AutomodLevel.standard => 'Standard'.t,
      AutomodLevel.strict => 'Strict'.t,
    };

String automodLevelHint(AutomodLevel l) => switch (l) {
      AutomodLevel.off => 'Nothing is looked at.'.t,
      AutomodLevel.relaxed => 'Only slurs, hate and urging self-harm are blocked. Nothing is held.'.t,
      AutomodLevel.standard => 'Slurs, hate and urging self-harm are blocked; threats, targeted abuse and scams are held for a moderator. Swearing is fine.'.t,
      AutomodLevel.strict => 'As Standard, and insults and swearing are held too.'.t,
    };

/// What a moderator's model may do, as a person reads it.
String automodAiLabel(AutomodAi a) => switch (a) {
      AutomodAi.off => 'Off'.t,
      AutomodAi.suggest => 'Suggests'.t,
      AutomodAi.act => 'Lets through'.t,
    };

/// A category as a person reads it: "Slur", "Threat".
String automodCategoryLabel(String c) => switch (c) {
      'slur' => 'Slur'.t,
      'hate' => 'Hate'.t,
      'threat' => 'Threat'.t,
      'selfharm' => 'Self-harm'.t,
      'harassment' => 'Abuse'.t,
      'sexual' => 'Sexual'.t,
      'profanity' => 'Swearing'.t,
      'spam' => 'Spam or scam'.t,
      'custom' => 'Your own word'.t,
      _ => c,
    };

/// What becomes of a kind of message as a person reads it; null is the level's way.
String automodKindWords(AutomodAction? a) => switch (a) {
      null => 'Default'.t,
      AutomodAction.allow => 'Allowed'.t,
      AutomodAction.hold => 'Held'.t,
      AutomodAction.block => 'Blocked'.t,
    };

/// Why a message wasn't sent, for the composer's toast.
String automodRefusalWords(AutomodVerdict v) => 'Not sent: the automod blocks this here ({why}). Change it and send again.'.tf({'why': automodCategoryLabel(v.reasons.first.category)});

/// The automod's settings: level, names, a moderator's model, and the space's own words. [onChanged] sets them for
/// everyone (a circle's list, or a space's signed rules); null where this device may only read them.
class AutomodSettings extends StatelessWidget {
  const AutomodSettings({super.key, required this.rules, required this.onChanged});
  final AutomodRules rules;
  final ValueChanged<AutomodRules>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final set = onChanged;
    final r = rules;
    final gap = SizedBox(height: t.space(6));
    Widget words(String title, String hint, List<String> list, AutomodRules Function(List<String>) put) => PaneSection(
          title: title,
          description: Text(hint),
          children: [
            for (final w in list)
              SettingRow(
                icon: AppIcon(Lucide.textQuote, size: 18),
                label: w,
                value: set == null ? null : RowAction(onPress: () => set(put([...list]..remove(w))), child: const Tr('Remove')),
              ),
            if (set != null && list.length < automodWordsMost)
              SettingRow(
                icon: AppIcon(Lucide.plus, size: 18),
                label: 'Add a word or phrase',
                onPress: () => askCircleWords(context, title: title, then: (w) {
                  final word = w.trim();
                  if (word.isNotEmpty && !list.contains(word)) set(put([...list, String.fromCharCodes(word.runes.take(automodWordLength))]));
                }),
              ),
            if (list.isEmpty && set == null) const SettingRow(label: 'None'),
          ],
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (set == null) ...[SettingsCallout(child: const Tr('Only whoever may change this can change the automod.')), gap],
      PaneSection(
        title: 'Automod',
        description: const Tr('Every message is looked at on each reader\'s device as it comes. What is blocked or held is shown to nobody but its writer until a moderator lets it through.'),
        children: [
          for (final l in AutomodLevel.values)
            SettingRow(
              key: ValueKey('automod-level-${l.name}'),
              icon: AppIcon(r.level == l ? Lucide.circleCheck : Lucide.circle, size: 18),
              label: automodLevelLabel(l),
              hint: Text(automodLevelHint(l)),
              onPress: set == null || r.level == l ? null : () => set(r.copyWith(level: l)),
            ),
        ],
      ),
      if (r.level != AutomodLevel.off) ...[
        gap,
        PaneSection(
          title: 'By kind',
          description: const Tr('Any kind of message can be let through, held or blocked whatever the level does.'),
          children: [
            for (final k in automodKinds)
              SettingRow(
                key: ValueKey('automod-kind-$k'),
                icon: AppIcon(switch (r.kinds[k]) {
                  AutomodAction.allow => Lucide.circleCheck,
                  AutomodAction.hold => Lucide.circleAlert,
                  AutomodAction.block => Lucide.ban,
                  null => Lucide.circle,
                }, size: 18),
                label: automodCategoryLabel(k),
                value: Text(automodKindWords(r.kinds[k])),
                onPress: set == null
                    ? null
                    : () => showChoices(context, title: automodCategoryLabel(k), choices: [
                          for (final a in [null, ...AutomodAction.values])
                            Choice(automodKindWords(a), a == r.kinds[k] ? Lucide.circleCheck : Lucide.circle, () => set(r.withKind(k, a)), hint: a == null ? 'As the level says.'.t : null),
                        ]),
              ),
          ],
        ),
      ],
      gap,
      PaneSection(title: 'Names', children: [
        SettingRow(
          icon: AppIcon(Lucide.userX, size: 18),
          label: 'Hide unfit names',
          hint: const Tr('A name with a slur or hate in it is shown as "Member" and a few letters instead.'),
          control: GlacierSwitch(key: const ValueKey('automod-names'), checked: r.names, onCheckedChange: set == null ? null : (v) => set(r.copyWith(names: v)), ariaLabel: 'Hide unfit names'),
        ),
      ]),
      gap,
      PaneSection(
        title: 'Second look',
        description: const Tr('A moderator\'s own model, on their computer, can look at what is held: the app\'s Qwen, or one served there by Ollama or llama-server. It never removes anything.'),
        children: [
          for (final a in AutomodAi.values)
            SettingRow(
              key: ValueKey('automod-ai-${a.name}'),
              icon: AppIcon(r.ai == a ? Lucide.circleCheck : Lucide.circle, size: 18),
              label: automodAiLabel(a),
              hint: Text(switch (a) {
                AutomodAi.off => 'No model is asked.'.t,
                AutomodAi.suggest => 'Its answer is shown beside each held message.'.t,
                AutomodAi.act => 'What it calls fine is let through by itself.'.t,
              }),
              onPress: set == null || r.ai == a ? null : () => set(r.copyWith(ai: a)),
            ),
        ],
      ),
      gap,
      words('Blocked words'.t, 'This space\'s own: a message with one isn\'t sent.'.t, r.block, (l) => r.copyWith(block: l)),
      gap,
      words('Held words'.t, 'This space\'s own: a message with one waits for a moderator.'.t, r.hold, (l) => r.copyWith(hold: l)),
    ]);
  }
}

/// Which model this device asks for a second look: a row to choose it.
class AutomodModelRow extends StatelessWidget {
  const AutomodModelRow({super.key});

  @override
  Widget build(BuildContext context) {
    final a = AutomodAssistant.instance;
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) => SettingRow(
        key: const ValueKey('automod-model'),
        icon: AppIcon(Lucide.sparkles, size: 18),
        label: 'Your model',
        hint: const Tr('Asked on this computer alone; what it reads goes nowhere else.'),
        value: Text(a.reviewer?.label ?? (a.kind == 'off' ? 'None'.t : 'Not here'.t)),
        onPress: () => showChoices(context, title: 'Which model looks at what is held?'.t, choices: [
          Choice('None'.t, Lucide.circleX, () => a.choose('off')),
          Choice('Qwen on this device'.t, Lucide.laptop, () => a.choose('qwen'), hint: 'Download it in Settings › Messages.'.t),
          Choice('Ollama on this computer'.t, Lucide.hardDrive, () => _askModel(context, LocalServerReviewer.ollama)),
          Choice('llama-server on this computer'.t, Lucide.hardDrive, () => _askModel(context, LocalServerReviewer.llamaServer)),
        ]),
      ),
    );
  }

  /// The server's models, to choose one; asked by name where it lists none.
  Future<void> _askModel(BuildContext context, Uri url) async {
    final models = await LocalServerReviewer(url, '').models();
    if (!context.mounted) return;
    if (models.isEmpty) {
      return askCircleWords(context, title: 'Model name'.t, hint: 'Its server isn\'t answering at {url}. Start it, then name the model.'.tf({'url': '$url'}), then: (m) {
        if (m.trim().isNotEmpty) AutomodAssistant.instance.choose('server', url: url, model: m.trim());
      });
    }
    await showChoices(context, title: 'Model'.t, choices: [
      for (final m in models.take(20)) Choice(m, Lucide.bot, () => AutomodAssistant.instance.choose('server', url: url, model: m)),
    ]);
  }
}

/// What the automod held in [rooms] that this device may review, newest last; each to let through or take away. One
/// room's alone where it is a space's; a circle's spaces each under their name.
class AutomodReview extends StatelessWidget {
  const AutomodReview({super.key, required this.rooms, this.spaceNames = false});
  final List<HangoutRoom> rooms;

  /// Whether each message says which space it is in (a circle's list).
  final bool spaceNames;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([...rooms, AutomodAssistant.instance]),
      builder: (context, _) {
        final held = [
          for (final r in rooms)
            for (final h in r.reviewable) (room: r, held: h),
        ]..sort((a, b) => a.held.message.at.compareTo(b.held.message.at));
        final ai = AutomodAssistant.instance;
        return PaneSection(
          title: held.isEmpty ? 'Held for review'.t : '{n} held for review'.tf({'n': '${held.length}'}),
          description: const Tr('Held and blocked messages wait here. Let one through and everyone sees it; remove it and nobody does.'),
          children: [
            if (held.isEmpty) const SettingRow(key: ValueKey('automod-held-none'), icon: AppIcon(Lucide.circleCheck, size: 18), label: 'Nothing is waiting'),
            for (final x in held) _HeldRow(key: ValueKey('automod-held-${x.held.message.id}'), room: x.room, held: x.held, spaceName: spaceNames ? x.room.channel.name : null),
            const AutomodModelRow(),
            if (ai.reviewer != null && held.any((x) => ai.opinionOf(x.held) == null && !ai.asking(x.held)))
              SettingRow(
                key: const ValueKey('automod-ask-all'),
                icon: AppIcon(Lucide.sparkles, size: 18),
                label: 'Ask your model about each',
                onPress: () {
                  for (final x in held) {
                    unawaited(ai.ask(x.held));
                  }
                },
              ),
          ],
        );
      },
    );
  }
}

class _HeldRow extends StatelessWidget implements PaneRow {
  const _HeldRow({super.key, required this.room, required this.held, this.spaceName});
  final HangoutRoom room;
  final HeldMessage held;
  final String? spaceName;

  @override
  Widget build(BuildContext context) {
    final m = held.message, v = held.verdict;
    final ai = AutomodAssistant.instance;
    final said = ai.opinionOf(held);
    final why = {for (final r in v.reasons) automodCategoryLabel(r.category)}.join(', ');
    final verdict = v.action == AutomodAction.block ? 'Blocked'.t : 'Held'.t;
    final opinion = ai.asking(held)
        ? 'Asking your model…'.t
        : said == null
            ? null
            : '${switch (said.call) {
                AutomodAiCall.fine => 'Your model: fine'.t,
                AutomodAiCall.breaks => 'Your model: breaks the rules'.t,
                AutomodAiCall.unsure => 'Your model: unsure'.t,
              }}${said.why.isEmpty ? '' : ' — ${said.why}'}';
    final text = automodTextOf(m);
    return SettingRow(
      icon: AppIcon(v.action == AutomodAction.block ? Lucide.ban : Lucide.circleAlert, size: 18),
      label: [m.name.isEmpty ? m.from.substring(0, 4) : m.name, ?spaceName].join(' · '),
      labelAfter: Text('$verdict · $why'),
      hint: Text([text.isEmpty ? m.summary : text, ?opinion].join('\n'), maxLines: 6, overflow: TextOverflow.ellipsis),
      onPress: () => showChoices(context, title: text.isEmpty ? m.summary : text, choices: [
        Choice('Let it through'.t, Lucide.check, () async {
          if (!await room.approve(held) && context.mounted) toast(context, 'You can\'t let their messages through.'.t, tone: GlacierToastTone.danger);
        }),
        Choice('Remove it'.t, Lucide.trash2, () => room.dismiss(held), danger: true),
        if (ai.reviewer != null && said == null) Choice('Ask your model'.t, Lucide.sparkles, () => unawaited(ai.ask(held))),
      ]),
    );
  }
}

/// A space's automod, for a space of no circle: its settings (the owner and admins change them) and what it held.
class SpaceAutomodScreen extends StatelessWidget {
  const SpaceAutomodScreen({super.key, required this.room});
  final HangoutRoom room;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: room,
      builder: (context, _) => GhostPage(
        title: 'Automod'.t,
        body: SettingsPaneScope(
          finder: SettingsFinder(),
          child: ListView(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom),
            children: [
              if (room.mayReview) ...[AutomodReview(rooms: [room]), SizedBox(height: t.space(6))],
              AutomodSettings(rules: room.automod, onChanged: room.canManage && room.circleAutomod == null ? (r) => unawaited(room.setAutomod(r)) : null),
            ],
          ),
        ),
      ),
    );
  }
}

/// A circle's automod, for its settings: what it held in each chat space, then its settings, for all its spaces.
/// Each chat space's room is held open while it is shown, so what comes is heard.
class CircleAutomodSection extends StatefulWidget {
  const CircleAutomodSection({super.key, required this.circle});
  final Circle circle;

  @override
  State<CircleAutomodSection> createState() => _CircleAutomodSectionState();
}

class _CircleAutomodSectionState extends State<CircleAutomodSection> {
  final List<HangoutRoom> _rooms = [];
  late final List<dynamic> _held;

  @override
  void initState() {
    super.initState();
    final c = widget.circle;
    _held = [for (final s in c.spaces) if (s.kind == SpaceKind.text || s.kind.hasVoice) c.channelOf(s)];
    for (final ch in _held) {
      unawaited(Voice.instance.hold(ch).then((r) {
        if (r != null && mounted) setState(() => _rooms.add(r));
      }));
    }
  }

  @override
  void dispose() {
    for (final ch in _held) {
      unawaited(Voice.instance.release(ch));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final circles = Circles.instance;
    return ListenableBuilder(
      listenable: circles,
      builder: (context, _) {
        final c = circles.bySeed(widget.circle.seed) ?? widget.circle;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (circles.moderates(c)) ...[AutomodReview(rooms: _rooms, spaceNames: true), SizedBox(height: t.space(6))],
          AutomodSettings(rules: circles.automodOf(c), onChanged: circles.can(c, CirclePerm.circle) ? (r) => unawaited(circles.setAutomod(c, r)) : null),
        ]);
      },
    );
  }
}

/// Over a space's chat, for a moderator, while something there waits: how many, and the way to them.
class AutomodHeldBar extends StatelessWidget {
  const AutomodHeldBar({super.key, required this.room});
  final HangoutRoom room;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: room,
      builder: (context, _) {
        final n = room.reviewable.length;
        if (n == 0) return const SizedBox.shrink();
        return Semantics(
          button: true,
          label: '{n} held for review'.tf({'n': '$n'}),
          child: GlacierPressable(
            key: const ValueKey('automod-held-bar'),
            onPressed: () => push<void>(context, (_) => SpaceAutomodScreen(room: room)),
            builder: (context, _) => Padding(
              padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
              child: Row(children: [
                AppIcon(Lucide.circleAlert, size: 16, color: t.color('app-warn')),
                SizedBox(width: t.space(2)),
                Expanded(child: Text('{n} held for review'.tf({'n': '$n'}), style: TextStyle(fontSize: t.fontSize('sm'), color: t.color('app-ink-2')))),
                AppIcon(Lucide.chevronRight, size: 16, color: t.color('app-ink-3')),
              ]),
            ),
          ),
        );
      },
    );
  }
}
