/// The banner that asks someone new to Uplink into the alpha testers' circle (Matt, 2026-11-29: "add a full width
/// banner that pops up for new users inviting them to join the alpha circle").
///
/// - **Whom it is for** ([alphaInviteKey]): an install that finished the walkthrough for the first time on a build
///   with this in it (lib/onboarding/onboarding.dart), or one with no walkthrough that has never been told what's new
///   (a computer's first run). An install that was here before is not new, and is never asked.
/// - **Which circle**: the one that holds the invite word [alphaInviteWord] (lib/circles/invite_word.dart), looked up
///   on the relay each time the app starts while the banner is due. So the circle is whichever its owner gives the word
///   to in Circle settings › Invite word, and no build carries a circle's key. No circle with the word, or no relay:
///   no banner.
/// - **When it goes**: on Join (the circle is joined and opened), on its close button, or once the circle is held some
///   other way. It is asked once; it gives way to a call ringing and to an invite from a friend.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../app_state.dart';
import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../circles/circles.dart';
import '../../circles/invite_word.dart';
import '../../l10n/words.dart';
import '../../me/me.dart';
import '../../kit/settings_type.dart';
import '../../voice/channels.dart';
import '../common.dart';
import '../shell.dart';
import '../whats_new.dart' show changelogSeenKey;
import 'circle_invite_card.dart' show CircleInviteButton, circleLinkElsewhere;
import 'circle_screen.dart' show CircleRowFace, CircleScreen;

/// The invite word of the circle the banner asks into: satellite.im/c/alphatesters.
const alphaInviteWord = 'alphatesters';

/// Where an install keeps whether it is to be asked: '' not yet decided, [alphaInviteDue], or [alphaInviteDone].
const alphaInviteKey = 'alpha_invite';
const alphaInviteDue = 'due';
const alphaInviteDone = 'done';

/// Marks [app]'s install as new, to be asked into the alpha circle: said by the walkthrough as it is finished for the
/// first time. One already asked, or already decided, stays as it is.
void alphaInviteForNewInstall(AppState app) {
  if (app.choice(alphaInviteKey, '').isEmpty) app.set(alphaInviteKey, alphaInviteDue);
}

/// Whether [app]'s install is still to be asked. An install not yet decided is decided here: new where it has never
/// been told what's new (it has run no build before this one), else not.
bool alphaInviteIsDue(AppState app) {
  final said = app.choice(alphaInviteKey, '');
  if (said.isNotEmpty) return said == alphaInviteDue;
  final fresh = app.choice(changelogSeenKey, '').isEmpty;
  app.set(alphaInviteKey, fresh ? alphaInviteDue : alphaInviteDone);
  return fresh;
}

/// The banner, over the top of the window from edge to edge. [resolve] finds the circle's link for a word (the
/// relay's, unless a test gives another), and [circles] the circles (the app's own).
class AlphaInviteBanner extends StatefulWidget {
  const AlphaInviteBanner({super.key, this.resolve, this.circles, this.named});
  final Future<String?> Function(String word)? resolve;
  final Circles? circles;

  /// For a test: whether this person has a username yet; the app's own answer otherwise.
  final bool Function()? named;

  @override
  State<AlphaInviteBanner> createState() => _AlphaInviteBannerState();
}

class _AlphaInviteBannerState extends State<AlphaInviteBanner> {
  /// The circle the word is, once the relay has said; null until then, and where it is nobody's.
  Circle? _circle;
  String? _link;
  bool _asked = false;
  Timer? _again;

  Circles get _circles => widget.circles ?? Circles.instance;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    final app = AppState.of(context);
    // After this frame: deciding writes the install's answer down, which tells whoever listens to its choices.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && alphaInviteIsDue(app)) unawaited(_find());
    });
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  /// Asks the relay which circle has the word; where it can't be reached, once more a minute on.
  Future<void> _find({bool last = false}) async {
    String? link;
    try {
      link = await (widget.resolve ?? InviteWords().resolve)(alphaInviteWord);
    } catch (_) {
      if (!last && mounted) _again = Timer(const Duration(minutes: 1), () => unawaited(_find(last: true)));
      return;
    }
    if (!mounted || link == null) return;
    final c = Circle.fromLink(link);
    // A circle on another relay than this app's can't be joined from here (lib/invites/link_relay.dart).
    if (c == null || circleLinkElsewhere(link) != null) return;
    setState(() {
      _circle = c;
      _link = link;
    });
  }

  void _done() {
    AppState.of(context).set(alphaInviteKey, alphaInviteDone);
    if (mounted) setState(() => _circle = null);
  }

  void _join() {
    final link = _link;
    if (link == null) return;
    final shell = AppShell.maybeOf(context) ?? AppShellState.live;
    final c = _circles.joinLink(link);
    _done();
    if (c == null) return;
    if (shell != null) {
      shell.openCircle(c, land: true);
    } else {
      push<void>(context, (_) => CircleScreen(seed: c.seed));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _circle;
    if (c == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([_circles, Voice.instance, Me.instance]),
      builder: (context, _) {
        // In it already, by a link or a friend's invite: nothing to ask.
        if (_circles.bySeed(c.seed) != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _done();
          });
          return const SizedBox.shrink();
        }
        // A call ringing and a friend's invite are the more pressing; and nobody is asked before they have a name here.
        if (Voice.instance.ringing != null || _circles.invite != null || !(widget.named?.call() ?? Me.instance.username != null)) return const SizedBox.shrink();
        return AlphaInviteStrip(circle: c, onJoin: _join, onClose: _done);
      },
    );
  }
}

/// The strip itself: the circle's face, what it is, Join, and a close button, across the whole width of the window.
class AlphaInviteStrip extends StatelessWidget {
  const AlphaInviteStrip({super.key, required this.circle, required this.onJoin, required this.onClose});
  final Circle circle;
  final VoidCallback onJoin, onClose;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final name = circle.name.trim().isEmpty ? 'Alpha Testers' : circle.name.trim();
    final title = 'Join {circle}'.tf({'circle': name});
    final line = 'Meet the people testing Uplink and see what is coming.'.t;
    return Container(
      key: const ValueKey('alpha-invite-banner'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: t.color('app-paper-2'),
        border: Border(bottom: BorderSide(color: t.color('app-rule')), top: BorderSide(color: t.color('app-accent'), width: 3)),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 6))],
      ),
      padding: EdgeInsetsDirectional.fromSTEB(t.space(4), MediaQuery.paddingOf(context).top + t.space(3), t.space(2), t.space(3)),
      child: Semantics(
        container: true,
        label: '$title. $line',
        child: Row(children: [
          ExcludeSemantics(child: CircleRowFace(circle: circle, size: 40)),
          SizedBox(width: t.space(3)),
          Expanded(
            child: ExcludeSemantics(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'bold', color: t.color('app-ink'))),
                Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
              ]),
            ),
          ),
          SizedBox(width: t.space(3)),
          CircleInviteButton(key: const ValueKey('alpha-invite-join'), label: 'Join'.t, primary: true, onPress: onJoin),
          GlacierPressable(
            key: const ValueKey('alpha-invite-close'),
            onPressed: onClose,
            semanticLabel: 'Not now'.t,
            builder: (context, state) => Padding(
              padding: EdgeInsets.all(t.space(2)),
              child: AppIcon(Lucide.x, size: 18, color: t.color(state.hovered || state.pressed ? 'app-ink' : 'app-ink-3')),
            ),
          ),
        ]),
      ),
    );
  }
}
