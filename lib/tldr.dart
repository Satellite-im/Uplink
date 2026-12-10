import 'dart:async';

import 'package:flutter/foundation.dart';

import 'ai/qwen.dart';
import 'app_state.dart';
import 'circles/circle.dart' show Circle;
import 'circles/circles.dart' show Circles;
import 'inbox/inbox.dart';
import 'inbox/scams.dart' show scamOf;
import 'l10n/words.dart';
import 'local_ai.dart';
import 'message_format.dart';
import 'sms.dart';
import 'snooze.dart';
import 'standalone/chat_notice.dart' show ChatNotice;
import 'summaries.dart';
import 'voice/channels.dart' show Voice;
import 'voice/voice.dart' show VoiceChannel;

/// What a card of the TL;DR dashboard is of (lib/ui/tldr_dashboard.dart): a circle with all its spaces, a conversation
/// with one other person, or one with several (a group, a space of one's own, another network's group).
enum TldrKind { circle, dm, chat }

/// A line of a card: who wrote it ("You" for the person's own), its words as one line, and when.
typedef TldrLine = ({String who, String text, DateTime at, bool mine});

/// One card of the dashboard: a conversation, or a circle, with what was said in it in the last day, or what is still
/// unread in it where that is older.
@immutable
class TldrCard {
  const TldrCard({
    required this.key,
    required this.kind,
    required this.title,
    required this.lines,
    required this.count,
    required this.last,
    required this.opens,
    this.where,
    this.unread = 0,
    this.mentioned = false,
    this.muted = false,
    this.people = const [],
    this.network,
    this.circle,
  });

  /// What it is known by from one reading to the next: `text:<thread>`, `net:<network>:<chat>`, `space:<seed>` or
  /// `circle:<seed>`.
  final String key;
  final TldrKind kind;
  final String title;

  /// Where it is, said beside its kind: the network a chat is on, the spaces of a circle that were written in.
  final String? where;

  /// Its messages with words to show, the oldest first: the day's, or the unread ones where those are older.
  final List<TldrLine> lines;

  /// How many messages came in the day (or are unread), pictures and files among them.
  final int count;

  /// How many of the others' messages are unread.
  final int unread;

  /// Something unread in it mentions the person (a space's, a circle's "@").
  final bool mentioned;

  /// Muted: told of by no notification, so never missed, though its unread are counted.
  final bool muted;

  /// When its newest message came.
  final DateTime last;

  /// What pressing it opens: a [Conversation], an [InboxChat] (on [network]), or a space ([VoiceChannel]): a circle's
  /// card opens its space with something unread, or else the one written in last.
  final Object opens;

  /// The faces it is drawn with: the conversation's people.
  final List<Person> people;

  /// The network an [InboxChat] is on.
  final InboxNetwork? network;

  /// The circle a circle's card is of.
  final Circle? circle;

  /// Unread and not muted: missed. The dashboard puts these first, each lit (Matt, 2026-12-08: "anything missed in
  /// circles dms and chats highlighted first").
  bool get missed => unread > 0 && !muted;

  /// Who else wrote in it, the newest first, each once.
  List<String> get writers {
    final out = <String>[];
    for (final l in lines.reversed) {
      if (!l.mine && l.who.isNotEmpty && !out.contains(l.who)) out.add(l.who);
    }
    return out;
  }

  /// Its lines as the device's model reads a conversation (lib/local_ai.dart): `<name>: <words>`, a line each, the
  /// oldest first, the newest [most] of them; never more than [Summaries.most] (Matt, 2026-12-10: "don't summarize
  /// messages older than 20 messages in each chat").
  String transcript({int most = Summaries.most}) {
    if (most > Summaries.most) most = Summaries.most;
    final shown = lines.length > most ? lines.sublist(lines.length - most) : lines;
    return [for (final l in shown) l.who.isEmpty ? l.text : '${l.who}: ${l.text}'].join('\n');
  }

  /// Its newest lines as the device's model reads them for replies (lib/local_ai.dart), the oldest first.
  List<AiLine> aiLines({int most = 12}) {
    final shown = lines.length > most ? lines.sublist(lines.length - most) : lines;
    return [for (final l in shown) (mine: l.mine, who: l.who, text: l.text, at: l.at.millisecondsSinceEpoch)];
  }

  /// The missed first, those that mention the person first among them; then the rest. The newest first within each.
  static List<TldrCard> order(Iterable<TldrCard> cards) => cards.toList()
    ..sort((a, b) {
      if (a.missed != b.missed) return a.missed ? -1 : 1;
      if (a.missed && a.mentioned != b.mentioned) return a.mentioned ? -1 : 1;
      return b.last.compareTo(a.last);
    });
}

/// The last day of messages, read into the TL;DR dashboard's cards (Matt, 2026-12-08: "create a dashboard with cards
/// that summarize the last 24 hours of messages with anything missed in circles dms and chats highlighted first").
///
/// - Texts and friends' conversations are read from the list's own store ([Sms]): those whose newest message is in
///   the day, and the unread ones the list's first lot brings however old they are (android Store.conversationsPage's
///   `UNREAD_TOO`). Each one's messages are read once, and again when it changes ([Sms.changes]).
/// - Other networks' chats, spaces and circles are what this device already holds of them. Nothing is fetched for the
///   dashboard and nothing is marked read: a card is only read when it is opened.
/// - Archived, blocked and snoozed conversations are left out, and so are chats the spam filter or the Human check
///   hold back ([InboxNetwork.shownChats]) and networks' own accounts and bots (sign-in codes).
/// - Each card is summed up in a sentence by the device's own model where it has one ([LocalAi]: nothing leaves the
///   device), one at a time and the missed first, unless the person turned summaries off (Settings › Messages ›
///   Summaries, [Summaries.chosen]). Without one, a card shows its newest lines.
class TldrDay extends ChangeNotifier {
  TldrDay({required this.app, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  /// The person's choices: whether summaries are wanted.
  final AppState app;
  final DateTime Function() _clock;

  /// How far back the dashboard reads.
  static const span = Duration(hours: 24);

  /// The most conversations of texts read, the newest first, and the most messages read of each.
  static const mostTexts = 40;
  static const mostMessages = 80;

  /// The most unread lines a card shows where they are older than the day.
  static const mostUnread = 20;

  /// The most cards shown, the missed first.
  static const most = 60;

  /// A run of changes is waited out this long before the cards are counted again.
  static const settle = Duration(milliseconds: 600);

  /// How often the day moves on by itself, so what grows older than it goes.
  static const every = Duration(minutes: 1);

  /// The cards, the missed first ([TldrCard.order]); empty until something is found.
  List<TldrCard> get cards => _cards;
  List<TldrCard> _cards = const [];

  /// The conversations of texts are still being read for the first time.
  bool get reading => !_textsRead;
  bool _textsRead = false;

  /// [c]'s sentence by the device's model, for its messages as they stand; null where there is none (yet).
  String? summaryOf(TldrCard c) => _summaries[_summaryKey(c)];

  /// Up to three replies the device's model suggests for [c] where someone else wrote last; null where there are none
  /// (yet).
  List<String>? repliesOf(TldrCard c) => _replies[_summaryKey(c)];

  /// How far the device's model has got through the cards it sums up, while it is making one's sentence; null at any
  /// other time: no model, nothing to sum up, only replies being made, all done or failed (Matt, 2026-12-10: "Only
  /// show the summarizing bar when the messages are actually being summarized"). TL;DR's card draws it.
  ({int done, int of})? get thinking {
    if (_making == null || _model != true) return null;
    final work = [for (final c in _cards) if (_worthSumming(c)) _summaryKey(c)];
    final done = work.where(_summaries.containsKey).length;
    return done >= work.length ? null : (done: done, of: work.length);
  }

  /// The device's model has gone through every card there was something to do for.
  bool get thought => _model == true && _cards.every((c) => !_needsSentence(c) && !_needsReplies(c));

  final Map<int, TldrCard> _texts = {};
  final Map<String, String?> _summaries = {};
  final Map<String, List<String>?> _replies = {};
  final Set<int> _changed = {};
  StreamSubscription<int>? _changes;
  Listenable? _inbox;
  Timer? _soonTimer, _textTimer, _tick;
  Future<void> _textWork = Future.value();
  String? _sign;
  bool? _model;
  bool _summing = false;

  /// The card whose sentence the device's model is making right now; null while it isn't making one.
  String? _making;
  bool _started = false;
  bool _gone = false;

  /// Reads the day, and keeps it up to date until [dispose].
  void start() {
    if (_started) return;
    _started = true;
    _changes = Sms.instance.changes.stream.listen(_textChanged);
    Voice.instance.addListener(_soon);
    Circles.instance.addListener(_soon);
    _inbox = Inbox.instance.changes..addListener(_soon);
    _tick = Timer.periodic(every, (_) => _count());
    // The device's Qwen fetched (lib/ai/qwen.dart): the cards are gone through by it.
    Qwen.instance.addListener(_modelChanged);
    _count();
    _queue(_readTexts);
  }

  @override
  void dispose() {
    _gone = true;
    _changes?.cancel();
    if (_started) {
      Qwen.instance.removeListener(_modelChanged);
      Voice.instance.removeListener(_soon);
      Circles.instance.removeListener(_soon);
    }
    _inbox?.removeListener(_soon);
    _soonTimer?.cancel();
    _textTimer?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  /// [work] after whatever reading of texts is under way: one at a time, in the order asked.
  void _queue(Future<void> Function() work) {
    _textWork = _textWork.then((_) async {
      if (!_gone) await work();
    }).catchError((Object _) {});
  }

  /// The cards are counted again a moment after a run of changes begins: a space's chat, a circle, another network.
  void _soon() {
    if (_gone || (_soonTimer?.isActive ?? false)) return;
    _soonTimer = Timer(settle, _count);
  }

  /// A conversation of texts changed (a negative one: any): it is read again once the run of changes has settled.
  void _textChanged(int thread) {
    if (_gone) return;
    _changed.add(thread);
    _textTimer?.cancel();
    _textTimer = Timer(settle, () => _queue(_readChanged));
  }

  /// The conversations of texts in the day: the newest first, a lot at a time until a lot reaches back past the day.
  Future<void> _readTexts() async {
    final from = _clock().subtract(span);
    final want = <Conversation>[];
    final seen = <int>{};
    try {
      var offset = 0;
      for (var lot = 0; lot < 8 && want.length < mostTexts; lot++) {
        // The first lot brings the pinned and the newest unread too, however old.
        final page = await Sms.instance.conversationsPage(limit: 40, offset: offset, pinned: lot == 0);
        if (_gone) return;
        for (final c in page.items) {
          if (seen.add(c.id) && _wanted(c, from)) want.add(c);
        }
        // Everything newer than the lot's floor is in hand; where it gives none, its oldest row in order says.
        final unpinned = [for (final c in page.items) if (!c.pinned) c.date];
        final floor = page.floor ?? (unpinned.isEmpty ? null : unpinned.reduce((a, b) => a.isBefore(b) ? a : b));
        final next = page.next;
        if (next == null || floor == null || floor.isBefore(from)) break;
        offset = next;
      }
    } catch (_) {
      // No store to read (a computer whose phone is out of reach): the other cards stand alone.
    }
    final keep = <int>{};
    for (final c in want.take(mostTexts)) {
      final card = await _textCard(c, from);
      if (_gone) return;
      if (card != null) {
        _texts[c.id] = card;
        keep.add(c.id);
      }
    }
    _texts.removeWhere((id, _) => !keep.contains(id));
    _textsRead = true;
    _count(force: true);
  }

  /// The conversations said to have changed, each read again by itself; many at once, or any, and all are.
  Future<void> _readChanged() async {
    final ids = {..._changed};
    _changed.clear();
    if (ids.isEmpty) return;
    if (ids.any((id) => id < 0) || ids.length > 12) return _readTexts();
    final from = _clock().subtract(span);
    for (final id in ids) {
      Conversation? c;
      try {
        c = await Sms.instance.conversation(id);
      } catch (_) {
        c = null;
      }
      if (_gone) return;
      final card = c == null || !_wanted(c, from) ? null : await _textCard(c, from);
      if (_gone) return;
      if (card == null) {
        _texts.remove(id);
      } else {
        _texts[id] = card;
      }
    }
    _count();
  }

  /// Whether [c] has a card: something in the day, or something missed however old, and not put away.
  static bool _wanted(Conversation c, DateTime from) =>
      !c.archived && !c.blocked && ((c.unread && !c.muted) || !c.date.isBefore(from)) && !Snoozed.instance.hides(Snoozed.text(c.id));

  /// [c]'s card: its messages of the day, or its unread ones where none came in the day; null where it has none.
  Future<TldrCard?> _textCard(Conversation c, DateTime from) async {
    final List<Message> recent;
    try {
      recent = await Sms.instance.messages(c.id, limit: mostMessages);
    } catch (_) {
      return null;
    }
    // Newest first, as the store gives them; a key or a message that can't be opened is no one's words.
    final shown = [for (final m in recent) if (m.notice == null) m];
    // What is unread: those the store says are, or else everything since the person last wrote.
    final run = <Message>[];
    if (c.unread) {
      for (final m in shown) {
        if (m.outgoing) break;
        run.add(m);
      }
    }
    var unread = c.unread ? shown.where((m) => !m.outgoing && !m.read).length : 0;
    if (c.unread && unread == 0) unread = run.isEmpty ? 1 : run.length;
    var day = [for (final m in shown) if (!m.date.isBefore(from)) m];
    if (day.isEmpty) day = run.take(mostUnread).toList();
    String who(Message m) => m.outgoing ? 'You'.t : _nameIn(m.address, c.people);
    final lines = <TldrLine>[
      for (final m in day.reversed)
        if (_words(m) case final words when words.isNotEmpty) (who: who(m), text: words, at: m.date, mine: m.outgoing),
    ];
    if (lines.isEmpty && c.unread && c.snippet.trim().isNotEmpty) {
      lines.add((who: c.group ? '' : c.title, text: _line(MessageFormat.plain(ChatNotice.words(c.snippet))), at: c.date, mine: false));
    }
    if (lines.isEmpty) return null;
    return TldrCard(
      key: 'text:${c.id}',
      kind: c.group ? TldrKind.chat : TldrKind.dm,
      title: c.title,
      lines: lines,
      count: day.isEmpty ? unread : day.length,
      unread: unread,
      muted: c.muted,
      last: day.isEmpty ? c.date : day.first.date,
      opens: c,
      people: c.people,
    );
  }

  /// The cards of other networks' chats, from what each network holds.
  List<TldrCard> _netCards(DateTime from) => [
        for (final n in Inbox.instance.ready)
          for (final c in n.shownChats)
            if (!c.service && ((c.unread > 0 && !c.muted) || !c.date.isBefore(from)) && scamOf(c) == null) ?_netCard(n, c, from),
      ];

  TldrCard? _netCard(InboxNetwork n, InboxChat c, DateTime from) {
    final held = [for (final m in n.shownMessages(c.id)) if (!m.event) m];
    var day = [for (final m in held) if (!m.date.isBefore(from)) m];
    if (day.isEmpty && c.unread > 0) {
      final theirs = [for (final m in held) if (!m.mine) m];
      final most = c.unread < mostUnread ? c.unread : mostUnread;
      day = theirs.length > most ? theirs.sublist(theirs.length - most) : theirs;
    }
    final lines = <TldrLine>[
      for (final m in day)
        if (_netWords(m) case final words when words.isNotEmpty)
          (who: m.mine ? 'You'.t : (m.sender.isNotEmpty ? m.sender : (c.group ? '' : c.title)), text: words, at: m.date, mine: m.mine),
    ];
    // Nothing held of it yet (a network that brings a chat's messages when it is opened): its last line.
    if (lines.isEmpty && c.snippet.trim().isNotEmpty) {
      lines.add((who: c.lastFromMe ? 'You'.t : (c.group ? '' : c.title), text: _line(MessageFormat.plain(c.snippet)), at: c.date, mine: c.lastFromMe));
    }
    if (lines.isEmpty) return null;
    return TldrCard(
      key: 'net:${n.id}:${c.id}',
      kind: c.group ? TldrKind.chat : TldrKind.dm,
      title: c.title,
      where: n.name,
      lines: lines,
      count: day.isNotEmpty ? day.length : (c.unread > 0 ? c.unread : 1),
      unread: c.unread,
      muted: c.muted,
      last: c.date,
      opens: c,
      network: n,
      people: [Person(address: '${c.network}:${c.id}', name: c.title, photo: c.avatar)],
    );
  }

  /// The cards of the person's own spaces, those in no circle.
  List<TldrCard> _spaceCards(DateTime from) {
    final voice = Voice.instance;
    final out = <TldrCard>[];
    for (final v in voice.channels) {
      if (!v.hangout || v.circle != null || voice.archived(v) || Snoozed.instance.hides(Snoozed.space(v.room))) continue;
      final said = _space(v, from);
      if (said.last == null || said.lines.isEmpty) continue;
      out.add(TldrCard(
        key: 'space:${v.seed}',
        kind: TldrKind.chat,
        title: v.name,
        where: 'Space'.t,
        lines: said.lines,
        count: said.count,
        unread: said.unread,
        mentioned: said.mentioned,
        last: said.last!,
        opens: v,
        people: [Person(address: 'space:${v.seed}', name: v.name)],
      ));
    }
    return out;
  }

  /// The cards of the circles, each with every space of it that was written in.
  List<TldrCard> _circleCards(DateTime from) {
    final out = <TldrCard>[];
    // A space two circles share (a blend) is counted in the first only.
    final seen = <String>{};
    for (final circle in Circles.instance.all) {
      final lines = <TldrLine>[];
      final spoke = <String>[];
      var count = 0, unread = 0;
      var mentioned = false;
      DateTime? last, lastUnread;
      VoiceChannel? newest, newestUnread;
      for (final s in circle.channels) {
        if (!s.hangout || !seen.add(s.seed)) continue;
        final said = _space(s, from);
        if (said.last == null) continue;
        spoke.add('#${s.name}');
        lines.addAll(said.lines);
        count += said.count;
        unread += said.unread;
        mentioned |= said.mentioned;
        if (last == null || said.last!.isAfter(last)) (last, newest) = (said.last, s);
        if (said.unread > 0 && (lastUnread == null || said.last!.isAfter(lastUnread))) (lastUnread, newestUnread) = (said.last, s);
      }
      if (last == null || lines.isEmpty) continue;
      lines.sort((a, b) => a.at.compareTo(b.at));
      out.add(TldrCard(
        key: 'circle:${circle.seed}',
        kind: TldrKind.circle,
        title: circle.name,
        where: spoke.join(', '),
        lines: lines,
        count: count,
        unread: unread,
        mentioned: mentioned,
        last: last,
        opens: newestUnread ?? newest!,
        circle: circle,
      ));
    }
    return out;
  }

  /// What was said in the space [v]: its messages of the day, or its unread ones where none came in the day.
  ({List<TldrLine> lines, int count, int unread, bool mentioned, DateTime? last}) _space(VoiceChannel v, DateTime from) {
    final voice = Voice.instance;
    final all = voice.messagesIn(v);
    final me = voice.heldHangout(v)?.me;
    final unread = voice.unreadIn(v);
    final since = from.millisecondsSinceEpoch;
    var day = [for (final m in all) if (m.at >= since) m];
    if (day.isEmpty && unread > 0) {
      final theirs = [for (final m in all) if (m.from != me) m];
      final most = unread < mostUnread ? unread : mostUnread;
      day = theirs.length > most ? theirs.sublist(theirs.length - most) : theirs;
    }
    if (day.isEmpty) return (lines: const [], count: 0, unread: unread, mentioned: false, last: null);
    final lines = <TldrLine>[
      for (final m in day)
        if (_line(MessageFormat.plain(m.summary)) case final words when words.isNotEmpty)
          (
            who: m.from == me ? 'You'.t : (m.name.isNotEmpty ? m.name : voice.nameOf(m.from)),
            text: words,
            at: DateTime.fromMillisecondsSinceEpoch(m.at),
            mine: m.from == me,
          ),
    ];
    final newest = day.map((m) => m.at).reduce((a, b) => a > b ? a : b);
    return (lines: lines, count: day.length, unread: unread, mentioned: voice.mentionsIn(v) > 0, last: DateTime.fromMillisecondsSinceEpoch(newest));
  }

  /// The cards counted again from what is held; the dashboard is told only where something it shows changed.
  void _count({bool force = false}) {
    if (_gone) return;
    final from = _clock().subtract(span);
    final cards = TldrCard.order([
      for (final c in _texts.values)
        if (c.missed || !c.last.isBefore(from)) c,
      ..._netCards(from),
      ..._spaceCards(from),
      ..._circleCards(from),
    ]).take(most).toList();
    final sign = [for (final c in cards) '${c.key}|${c.last.millisecondsSinceEpoch}|${c.unread}|${c.count}|${c.mentioned}|${c.muted}|${c.lines.length}'].join('\n');
    if (!force && sign == _sign) return;
    _sign = sign;
    _cards = cards;
    // Sentences for cards that are gone, or whose messages have changed since, are let go.
    final keys = {for (final c in cards) _summaryKey(c)};
    _summaries.removeWhere((k, _) => !keys.contains(k));
    _replies.removeWhere((k, _) => !keys.contains(k));
    notifyListeners();
    unawaited(_sum());
  }

  /// A card's sentence is for its messages as they stood: a new one, or one read, and it is made again.
  static String _summaryKey(TldrCard c) => '${c.key}@${c.last.millisecondsSinceEpoch}@${c.lines.length}';

  /// The device's model came or went: asked again whether there is one, and the cards gone through.
  void _modelChanged() {
    if (Qwen.instance.state != QwenState.ready || _model == true) return;
    _model = null;
    unawaited(_sum());
  }

  /// Has the device's model go through the cards, one at a time, the missed first: first a sentence for each where
  /// there is enough to sum up, then replies where someone else wrote last (Matt, 2026-12-09: "gives suggested
  /// messages this will be used on the TL;DR page"). The sentences come first and together, so [thinking] holds from
  /// the first to the last of them and not while replies are made.
  Future<void> _sum() async {
    if (_summing || _gone || !Summaries.chosen(app)) return;
    _summing = true;
    try {
      _model ??= (await LocalAi.instance.status()) == 'available';
      if (_model != true) return;
      while (!_gone) {
        final sentence = _cards.where(_needsSentence).firstOrNull;
        if (sentence != null) {
          final key = _summaryKey(sentence);
          final shown = _making != null;
          _making = key;
          if (!shown) notifyListeners();
          String? said;
          try {
            said = await LocalAi.instance.summarize(sentence.transcript());
          } catch (_) {
            said = null;
          }
          if (_gone) return;
          _summaries[key] = said;
          // Still [_making] while another card waits for its sentence, so the card at the top doesn't blink.
          if (!_cards.any(_needsSentence)) _making = null;
          notifyListeners();
          continue;
        }
        _making = null;
        final reply = _cards.where(_needsReplies).firstOrNull;
        if (reply == null) break;
        final key = _summaryKey(reply);
        List<String>? replies;
        try {
          replies = await LocalAi.instance.replies(reply.aiLines());
        } catch (_) {
          replies = null;
        }
        if (_gone) return;
        _replies[key] = replies;
        notifyListeners();
      }
    } finally {
      _summing = false;
      _making = null;
      if (!_gone) notifyListeners();
    }
  }

  /// [c] is worth a sentence and has none for its messages as they stand.
  bool _needsSentence(TldrCard c) => _worthSumming(c) && !_summaries.containsKey(_summaryKey(c));

  /// [c] wants replies and has none for its messages as they stand.
  bool _needsReplies(TldrCard c) => _wantsReplies(c) && !_replies.containsKey(_summaryKey(c));

  /// Replies are suggested where someone else wrote last, in a conversation the person can write in from the card.
  static bool _wantsReplies(TldrCard c) => c.lines.isNotEmpty && !c.lines.last.mine && !c.muted;

  /// Enough to sum up, as the list has it (lib/summaries.dart): a few lines, or one long one. Less is shown whole.
  static bool _worthSumming(TldrCard c) => c.lines.length >= Summaries.fewest || c.lines.any((l) => l.text.length >= Summaries.long);

  /// [address]'s name among [people]; the one person's where there is one, else the address itself.
  static String _nameIn(String address, List<Person> people) {
    for (final p in people) {
      if (p.address == address) return p.label;
    }
    return people.length == 1 ? people.first.label : address;
  }

  /// [m]'s words as a line, as its notification says them; a picture, a video, a sound or a file by its kind.
  static String _words(Message m) {
    final body = m.body.trim();
    if (body.isNotEmpty) return _line(MessageFormat.plain(ChatNotice.words(body)));
    if (m.missing != null) return m.missing!.t;
    for (final a in m.attachments) {
      if (a.isSticker) return 'Sticker'.t;
      if (a.isImage) return 'Picture'.t;
      if (a.isVideo) return 'Video'.t;
      if (a.isAudio) return 'Audio'.t;
      return 'File'.t;
    }
    return '';
  }

  /// Another network's message's words as a line, or what it carries.
  static String _netWords(InboxMessage m) {
    final text = m.text.trim();
    if (text.isNotEmpty) return _line(MessageFormat.plain(text));
    for (final f in m.media) {
      return switch (f.kind) {
        'photo' => 'Picture'.t,
        'sticker' => 'Sticker'.t,
        'video' => 'Video'.t,
        'audio' => 'Audio'.t,
        _ => 'File'.t,
      };
    }
    return '';
  }

  /// [s] on one line.
  static String _line(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
}
