import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide_more.dart';
import '../games/game_activity.dart';
import '../kit/settings_type.dart' show pageText;
import 'spotify_panel.dart' show songClock;

/// What someone is doing, on their profile card: the game they're playing and for how long (Matt, 2026-11-20: "game
/// presence sensing like discord has"), or the song they're listening to, its artist, and where it is in it, the time
/// gone and its length either side of a bar (GMFB-124, tintin: "display playing, song name, artist, 00:00 -------
/// 02:46 (time and progress bar)"). The bar moves on by itself, a second at a time, from when the song was said to begin.
class ActivityCard extends StatefulWidget {
  const ActivityCard({super.key, required this.activity, this.clock});
  final GameActivity activity;

  /// Now, for a test; the device's clock where null.
  final DateTime Function()? clock;

  @override
  State<ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<ActivityCard> {
  Timer? _tick;

  bool get _moving => widget.activity.music && widget.activity.length > Duration.zero;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(ActivityCard old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    if (!_moving) {
      _tick?.cancel();
      _tick = null;
    } else {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final a = widget.activity;
    final now = (widget.clock ?? DateTime.now)();
    final line = pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color('app-ink'));
    final small = pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'));
    final Widget body;
    if (!a.music) {
      body = Row(mainAxisSize: MainAxisSize.min, children: [
        AppIcon(LucideMore.gamepad, size: 16, color: t.colorOf('#2fb35a')),
        SizedBox(width: t.space(2)),
        Flexible(child: Text(a.words(now), maxLines: 1, overflow: TextOverflow.ellipsis, style: line)),
      ]);
    } else {
      final at = a.at(now);
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          AppIcon(LucideMore.music, size: 16, color: t.colorOf('#1db954')),
          SizedBox(width: t.space(2)),
          Flexible(
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Listening to '),
                TextSpan(text: a.name, style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color('app-ink'))),
              ]),
              key: const ValueKey('activity-song'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: line,
            ),
          ),
        ]),
        if (a.artist.isNotEmpty)
          Padding(
            padding: EdgeInsetsDirectional.only(start: 16 + t.space(2)),
            child: Text(a.artist, key: const ValueKey('activity-artist'), maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
          ),
        if (_moving) ...[
          SizedBox(height: t.space(2)),
          Semantics(
            container: true,
            label: '${songClock(at)} of ${songClock(a.length)}',
            child: ExcludeSemantics(
              child: Row(children: [
                Text(songClock(at), key: const ValueKey('activity-at'), style: small),
                SizedBox(width: t.space(2)),
                Expanded(
                  child: SizedBox(
                    height: 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: Stack(fit: StackFit.expand, children: [
                        ColoredBox(color: t.color('app-paper-3')),
                        FractionallySizedBox(
                          key: const ValueKey('activity-bar'),
                          alignment: AlignmentDirectional.centerStart,
                          widthFactor: (at.inMilliseconds / a.length.inMilliseconds).clamp(0.0, 1.0),
                          child: ColoredBox(color: t.color('app-accent')),
                        ),
                      ]),
                    ),
                  ),
                ),
                SizedBox(width: t.space(2)),
                Text(songClock(a.length), key: const ValueKey('activity-length'), style: small),
              ]),
            ),
          ),
        ],
      ]);
    }
    return Container(
      key: ValueKey(a.music ? 'profile-song' : 'profile-game'),
      padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2)),
      decoration: BoxDecoration(color: t.color('app-paper'), borderRadius: BorderRadius.circular(t.radius('lg'))),
      child: body,
    );
  }
}
