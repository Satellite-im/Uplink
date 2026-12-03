import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';
import '../analytics/analytics.dart' show Analytics, UsageEvent;
import '../app_state.dart';
import '../art/app_icon.dart';
import '../art/lucide_more.dart';
import '../l10n/words.dart';
import '../art/lucide.g.dart';
import '../kit/settings_type.dart';
import 'common.dart' show IconTap;
import 'feedback_screen.dart' show FeedbackButton;
import 'update_banner.dart' show UpdateNotice, UpdateTab, updateGradient;

// Share feedback over the compose box (Matt, 2026-12-03: "add a dismissable share feedback banner that shows up after
// using the app for a few messages above the chatbar / compose bar"): once someone has sent a few messages, a strip
// tucked behind the top of the box a message is written in, as a computer's update is ([UpdateTab]): Help us improve
// Uplink, Share feedback, and a cross. Pressed either way it goes for good. Where the update is said over the same box,
// the update goes first and this waits.

/// Counts the messages sent from here and says when the strip is due.
class FeedbackNudge extends ChangeNotifier {
  FeedbackNudge._() {
    // Every message sent is told to the usage counts, shared or not (Analytics.heard).
    Analytics.heard = (event) {
      if (event == UsageEvent.messageSent) sent();
    };
  }
  static final FeedbackNudge instance = FeedbackNudge._();

  /// How many messages are sent before it shows.
  static const after = 5;

  static const _countKey = 'feedback_nudge_sent', _doneKey = 'feedback_nudge_done';

  /// The app's choices, where the count is kept: the first strip drawn hands them over.
  AppState? _app;
  void attach(AppState app) => _app = app;

  int get count => int.tryParse(_app?.choice(_countKey, '0') ?? '0') ?? 0;

  /// Whether the strip is shown: enough messages sent, and never put away.
  bool get due => _app != null && _app!.choice(_doneKey, '') != 'on' && count >= after;

  /// A message was sent.
  void sent() {
    final app = _app;
    if (app == null || app.choice(_doneKey, '') == 'on') return;
    final n = count + 1;
    app.keep(_countKey, '$n');
    if (n == after) notifyListeners();
  }

  /// Put away, by its cross or by Share feedback: not shown again.
  void done() {
    _app?.keep(_doneKey, 'on');
    notifyListeners();
  }

  /// A test's: counted from nothing again.
  @visibleForTesting
  void debugReset() {
    _app?.keep(_countKey, '0');
    _app?.keep(_doneKey, '');
    _app = null;
  }
}

/// The strip itself round [child], the compose box; [child] alone until a few messages have been sent, and while the
/// update is said over the same box ([updating]).
class FeedbackTab extends StatefulWidget {
  const FeedbackTab({super.key, required this.child, this.updating = false});
  final Widget child;

  /// Whether this box carries the update's tab, which goes first while it shows.
  final bool updating;

  @override
  State<FeedbackTab> createState() => _FeedbackTabState();
}

class _FeedbackTabState extends State<FeedbackTab> {
  @override
  void initState() {
    super.initState();
    FeedbackNudge.instance.addListener(_changed);
    if (widget.updating) UpdateNotice.instance.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    FeedbackNudge.instance.removeListener(_changed);
    UpdateNotice.instance.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.of(context);
    final nudge = FeedbackNudge.instance..attach(app);
    final t = context.tokens;
    final show = nudge.due && !(widget.updating && UpdateNotice.instance.shownIn(app));
    final overlap = UpdateTab.overlap(t);
    final strip = t.lenOf('2.75rem');
    final radius = BorderRadius.vertical(top: Radius.circular(t.lenOf('1.375rem')));
    // A light wash of the update's indigo, violet and pink over the page: Uplink's own colours, quieter than the update.
    final paper = t.color('app-paper');
    final dark = paper.computeLuminance() < 0.3;
    final wash = [for (final c in updateGradient.colors) Color.alphaBlend(c.withValues(alpha: dark ? 0.26 : 0.16), paper)];
    final accent = dark ? const Color(0xFFC4B5FD) : const Color(0xFF6D4AE0);
    final ink = t.color('app-ink');
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: !show
          ? widget.child
          : Stack(children: [
              // The tab, under the box: its top line is all that shows.
              PositionedDirectional(
                start: t.space(1),
                end: t.space(1),
                top: 0,
                height: strip + overlap,
                child: DecoratedBox(
                  key: const ValueKey('feedback-tab'),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: AlignmentDirectional.centerStart, end: AlignmentDirectional.centerEnd, colors: wash),
                    border: Border.all(color: accent.withValues(alpha: 0.35)),
                    borderRadius: radius,
                  ),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      height: strip,
                      child: Padding(
                        padding: EdgeInsetsDirectional.fromSTEB(t.space(3), 0, t.space(1), 0),
                        child: Row(children: [
                          AppIcon(LucideMore.messageSquareWarning, size: 15, color: accent, wash: false),
                          SizedBox(width: t.space(2)),
                          Expanded(
                            child: Text('Help us improve Uplink'.t, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: 'medium', color: ink)),
                          ),
                          GlacierPressable(
                            key: const ValueKey('feedback-tab-open'),
                            onPressed: () {
                              nudge.done();
                              FeedbackButton.open(context);
                            },
                            semanticLabel: 'Share feedback',
                            builder: (context, state) => Padding(
                              padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: t.space(1)),
                              child: Text(
                                'Share feedback'.t,
                                style: pageText(t, t.fontSize('sm'), weight: 'bold', color: ink.withValues(alpha: state.pressed ? 0.7 : 1))
                                    .copyWith(decoration: TextDecoration.underline, decorationColor: ink, decorationThickness: 1.6),
                              ),
                            ),
                          ),
                          IconTap(key: const ValueKey('feedback-tab-close'), icon: Lucide.x, label: 'Not now', size: 16, box: t.lenOf('2rem'), color: t.color('app-ink-2'), onPressed: nudge.done),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
              // The box itself, over the tab's foot.
              Padding(padding: EdgeInsets.only(top: strip), child: widget.child),
            ]),
    );
  }
}
