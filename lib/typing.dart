/// Who is typing, in every chat of Uplink's own (Matt, 2026-11-30: "Add typing indicators next for all chats that show
/// above the compose bar (if people are typing scoot the "writing as" over to the right then release").
///
/// Said, never kept: a friend's chat and a group of friends by a `typing` envelope that asks no answer
/// (lib/friends/friends.dart, groups.dart), sent only while the other person is online so a relay never holds one for
/// later or wakes a phone with it; a space's chat by the room's own signal, which the relay passes on and never keeps
/// (lib/voice/hangout.dart, `t: typing`). Each says `on` while there are words in the box, again every [Typing.every]
/// while there still are, and off as the box empties (sending empties it). Whoever heard it forgets it after
/// [Typing.life] without another, so someone whose app went away stops showing as typing on their own.
///
/// SMS and the other networks' chats say nothing of typing, so nothing is shown in them.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import 'kit/settings_type.dart';
import 'l10n/words.dart';

/// Who is typing where: each chat by its key ([friendChat], [groupChat], [roomChat]), and in it each person by id.
class Typing extends ChangeNotifier {
  Typing({DateTime Function()? now}) : _now = now ?? DateTime.now;
  static final instance = Typing();
  final DateTime Function() _now;

  /// How long one `on` is believed without another, and how often a box with words in it says so again.
  static const life = Duration(seconds: 6);
  static const every = Duration(seconds: 3);

  /// How old (by the sender's clock) an `on` may be and still be taken: a relay that held one, or a clock far out,
  /// shows nobody typing who stopped long ago.
  static const stale = Duration(seconds: 30);

  static String friendChat(String address) => 'friend:$address';
  static String groupChat(String id) => 'group:$id';
  static String roomChat(String room) => 'room:$room';

  final Map<String, Map<String, DateTime>> _until = {};
  Timer? _sweep;

  /// [id] said, in [chat], that they are typing ([on]) or stopped; [at] is when by their clock (ms), where known.
  void heard(String chat, String id, {required bool on, int? at}) {
    final now = _now();
    if (on && at != null && (now.millisecondsSinceEpoch - at).abs() > stale.inMilliseconds) return;
    final people = _until[chat] ??= {};
    final had = people.containsKey(id);
    if (on) {
      people[id] = now.add(life);
    } else {
      people.remove(id);
    }
    if (people.isEmpty) _until.remove(chat);
    if (on != had || !on) _changed();
    _plan();
  }

  /// Who is typing in [chat] now, in the order they began.
  List<String> inChat(String chat) {
    final now = _now();
    return [for (final e in (_until[chat] ?? const <String, DateTime>{}).entries) if (e.value.isAfter(now)) e.key];
  }

  /// Forgets everyone, for a test.
  @visibleForTesting
  void clear() {
    _until.clear();
    _sweep?.cancel();
    _sweep = null;
    notifyListeners();
  }

  void _changed() => notifyListeners();

  // One timer, for whoever runs out first.
  void _plan() {
    _sweep?.cancel();
    _sweep = null;
    DateTime? first;
    for (final people in _until.values) {
      for (final u in people.values) {
        if (first == null || u.isBefore(first)) first = u;
      }
    }
    if (first == null) return;
    final wait = first.difference(_now());
    _sweep = Timer(wait.isNegative ? Duration.zero : wait + const Duration(milliseconds: 20), _expire);
  }

  void _expire() {
    _sweep = null;
    final now = _now();
    var gone = false;
    _until.removeWhere((_, people) {
      final n = people.length;
      people.removeWhere((_, u) => !u.isAfter(now));
      gone |= people.length != n;
      return people.isEmpty;
    });
    if (gone) _changed();
    _plan();
  }
}

/// Says this device's typing in one chat, by [say]: `on` as words come into the box and again every [Typing.every]
/// while they are there, `off` once as it empties, and off as it is put away ([dispose]) where it was on.
class TypingOut {
  TypingOut(this.say, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final void Function(bool on) say;
  final DateTime Function() _now;
  bool _on = false;
  DateTime? _last;

  /// The box's words are now [text].
  void changed(String text) {
    final has = text.trim().isNotEmpty;
    if (has) {
      final now = _now();
      if (!_on || _last == null || now.difference(_last!) >= Typing.every) {
        _on = true;
        _last = now;
        say(true);
      }
    } else if (_on) {
      _on = false;
      _last = null;
      say(false);
    }
  }

  void dispose() {
    if (_on) say(false);
    _on = false;
  }
}

/// "Maya is typing…" in words.
String typingWords(List<String> names) => switch (names.length) {
      0 => '',
      1 => '{name} is typing…'.tf({'name': names[0]}),
      2 => '{a} and {b} are typing…'.tf({'a': names[0], 'b': names[1]}),
      _ => 'Several people are typing…'.t,
    };

/// The line above a chat's compose bar: who is typing in [chat], with a quill writing ([TypingQuill]) at its start;
/// and [trailing] (a space's "Writing as") at its start while nobody is, sliding to its end while someone is and back
/// once they stop. Takes no room where there is neither. [me], where given, is left out: seeing oneself typing is not.
class TypingLine extends StatelessWidget {
  const TypingLine({super.key, required this.chat, required this.nameOf, this.trailing, this.typing, this.me});

  final String chat;
  final String Function(String id) nameOf;
  final Widget? trailing;
  final String? me;

  /// Who is typing, for a test; [Typing.instance] otherwise.
  final Typing? typing;

  static const move = Duration(milliseconds: 260);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final source = typing ?? Typing.instance;
    return ListenableBuilder(
      listenable: source,
      builder: (context, _) {
        final ids = [for (final id in source.inChat(chat)) if (id != me) id];
        final on = ids.isNotEmpty;
        final words = typingWords([for (final id in ids) nameOf(id)]);
        final style = pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'));
        final line = Semantics(
          liveRegion: true,
          label: words,
          child: ExcludeSemantics(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              TypingQuill(color: t.color('app-ink-3')),
              SizedBox(width: t.space(1) + 2),
              Flexible(child: Text(words, key: const ValueKey('typing-words'), maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
            ]),
          ),
        );
        final trailing = this.trailing;
        return AnimatedSize(
          duration: move,
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: !on && trailing == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  key: const ValueKey('typing-line'),
                  // [trailing] brings its own room below it; the words alone, this.
                  padding: EdgeInsetsDirectional.only(start: t.space(1), end: t.space(1), bottom: trailing == null ? t.space(1) : 0),
                  child: Stack(alignment: AlignmentDirectional.centerStart, children: [
                    // Nothing in the words' place while nobody types, so a [trailing] that draws nothing takes no room.
                    AnimatedOpacity(
                      duration: move,
                      opacity: on ? 1 : 0,
                      // Beside [trailing], the words keep to the line's first half or so, so the two never overlap.
                      child: on ? (trailing == null ? line : FractionallySizedBox(widthFactor: 0.55, alignment: AlignmentDirectional.centerStart, child: Align(alignment: AlignmentDirectional.centerStart, child: line))) : const SizedBox.shrink(),
                    ),
                    if (trailing != null)
                      AnimatedAlign(
                        key: const ValueKey('typing-trailing'),
                        duration: move,
                        curve: Curves.easeOutCubic,
                        alignment: on ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                        // As wide as what it draws: a [trailing] that fills the width (a row aligned within it, as
                        // "Writing as" is) would otherwise have nowhere to slide.
                        child: IntrinsicWidth(child: trailing),
                      ),
                  ]),
                ),
        );
      },
    );
  }
}

/// A line over a box saying who is at work on an answer ([words]), with the quill of someone typing where [live]:
/// Claude working on a task, in its thread. Takes no room while [words] is empty, and grows and shrinks as it comes and
/// goes.
class BusyLine extends StatelessWidget {
  const BusyLine({super.key, required this.words, this.live = true, this.onStop});
  final String words;
  final bool live;

  /// Stop, at the line's end, where what it says can be stopped.
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = t.color('app-ink-3');
    return AnimatedSize(
      duration: TypingLine.move,
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: words.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              key: const ValueKey('busy-line'),
              padding: EdgeInsetsDirectional.only(start: t.space(1), end: t.space(1), bottom: t.space(1)),
              child: Semantics(
                liveRegion: true,
                label: words,
                child: ExcludeSemantics(
                  child: Row(children: [
                    if (live) ...[TypingQuill(color: ink), SizedBox(width: t.space(1) + 2)],
                    Expanded(child: Text(words, key: const ValueKey('busy-words'), maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: ink))),
                    if (onStop != null)
                      Semantics(
                        button: true,
                        label: 'Stop'.t,
                        child: GestureDetector(
                          key: const ValueKey('busy-stop'),
                          behavior: HitTestBehavior.opaque,
                          onTap: onStop,
                          child: Padding(
                            padding: EdgeInsetsDirectional.only(start: t.space(2)),
                            child: Text('Stop'.t, style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink-2'))),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
    );
  }
}

/// A small feather quill writing, as someone types (Matt, 2026-12-09: "Add feather quill writing animation while
/// someone is typing like claude has."): its nib runs along a short line, leaving a faint stroke that draws in, then
/// lifts and goes back as the stroke fades, over and over. Written from the line's start, so right to left where the
/// app is mirrored. A quill at rest at the end of a finished stroke where motion is turned down. As wide as the three
/// dots it took the place of, and as tall as the line's words, so nothing beside it moves.
class TypingQuill extends StatefulWidget {
  const TypingQuill({super.key, required this.color});
  final Color color;

  /// The room it takes: the dots' width (three of 4.5 with 2.5 between).
  static const width = 18.5;

  /// One stroke written and taken back.
  static const beat = Duration(milliseconds: 1600);

  @override
  State<TypingQuill> createState() => _TypingQuillState();
}

class _TypingQuillState extends State<TypingQuill> with SingleTickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(vsync: this, duration: TypingQuill.beat);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) || context.tokens.reducedMotion) {
      _beat
        ..stop()
        ..value = QuillPainter.rest;
    } else if (!_beat.isAnimating) {
      _beat.repeat();
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return RepaintBoundary(
      child: SizedBox(
        width: TypingQuill.width,
        height: context.tokens.fontSize('xs'),
        child: AnimatedBuilder(
          animation: _beat,
          builder: (context, _) => CustomPaint(painter: QuillPainter(progress: _beat.value, color: widget.color, rtl: rtl)),
        ),
      ),
    );
  }
}

/// Draws [TypingQuill] at [progress] through its beat: the stroke written as far as the nib has come, the quill leaning
/// back over it toward the line's end, all turned about where [rtl].
class QuillPainter extends CustomPainter {
  const QuillPainter({required this.progress, required this.color, required this.rtl});
  final double progress;
  final Color color;
  final bool rtl;

  /// How much of the beat writes; the rest lifts the quill back to the start while the stroke fades.
  static const writes = 0.68;

  /// Where a still quill rests: the stroke just finished, the nib at its end.
  static const rest = writes;

  /// The written line at [s] (0 at its start, 1 at its end), in a box [size], left to right: a little cursive wave
  /// along the foot.
  static Offset along(double s, Size size) {
    final travel = size.width * 0.5;
    final foot = size.height * 0.9;
    final rise = size.height * 0.22;
    return Offset(size.width * 0.04 + s * travel, foot - rise * (0.5 + 0.5 * math.sin(s * math.pi * 5 - math.pi / 2)));
  }

  /// How far the nib has written at [progress] (0 to 1 along the line), how much of the stroke still shows, and how
  /// high the quill is lifted off the page.
  static ({double s, double fade, double lift}) at(double progress) {
    final p = progress % 1;
    if (p < writes) return (s: Curves.easeInOut.transform(p / writes), fade: 1, lift: 0);
    final back = (p - writes) / (1 - writes);
    return (s: 1 - Curves.easeInOut.transform(back), fade: 1 - Curves.easeOut.transform(back), lift: math.sin(back * math.pi));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (rtl) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final (:s, :fade, :lift) = at(progress);
    final written = progress % 1 < writes ? s : 1.0;
    if (fade > 0.01 && written > 0.01) {
      final start = along(0, size);
      final stroke = Path()..moveTo(start.dx, start.dy);
      const steps = 28;
      for (var i = 1; i <= (written * steps).ceil(); i++) {
        final q = along(math.min(i / steps, written), size);
        stroke.lineTo(q.dx, q.dy);
      }
      canvas.drawPath(
        stroke,
        Paint()
          ..color = color.withValues(alpha: color.a * 0.55 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    _quill(canvas, along(s, size) - Offset(0, lift * size.height * 0.22), size.height * 1.15);
  }

  // The quill with its nib at [tip], [length] long, leaning back toward the line's end.
  void _quill(Canvas canvas, Offset tip, double length) {
    const lean = 0.62; // from upright, toward the line's end
    final d = Offset(math.sin(lean), -math.cos(lean)); // up the shaft
    final n = Offset(math.cos(lean), math.sin(lean)); // across it, toward the line's end
    Offset pt(double up, double across) => tip + d * (length * up) + n * (length * across);
    canvas.saveLayer(Rect.fromCircle(center: tip, radius: length * 1.4), Paint());
    final fill = Paint()..color = color;
    // The vane: wide on the side away from the page, narrow on the other, curling to a point at the top.
    final a = pt(0.3, 0), b = pt(0.82, 0.2), c = pt(1.0, -0.02);
    final vane = Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(pt(0.5, 0.3).dx, pt(0.5, 0.3).dy, b.dx, b.dy)
      ..quadraticBezierTo(pt(0.95, 0.12).dx, pt(0.95, 0.12).dy, c.dx, c.dy)
      ..quadraticBezierTo(pt(0.72, -0.17).dx, pt(0.72, -0.17).dy, a.dx, a.dy)
      ..close();
    canvas.drawPath(vane, fill);
    // The barbs: small notches cut into the vane's edges, slanting down toward the nib; and the shaft down its middle.
    final cut = Paint()
      ..blendMode = BlendMode.dstOut
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(pt(0.6, 0.25), pt(0.5, 0.09), cut)
      ..drawLine(pt(0.75, 0.22), pt(0.66, 0.08), cut)
      ..drawLine(pt(0.68, -0.13), pt(0.6, -0.04), cut)
      ..drawLine(pt(0.38, 0), pt(0.9, 0.02), cut..strokeWidth = 0.5);
    // The nib and the bare shaft above it.
    final nib = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(pt(0.32, 0.045).dx, pt(0.32, 0.045).dy)
      ..lineTo(pt(0.32, -0.045).dx, pt(0.32, -0.045).dy)
      ..close();
    canvas
      ..drawPath(nib, fill)
      ..restore();
  }

  @override
  bool shouldRepaint(QuillPainter old) => old.progress != progress || old.color != color || old.rtl != rtl;
}
