/// The prompt to pick a username, for someone who has none (Matt, 2026-11-29: "make it so that if a user hasn't picked
/// a username they get a prompt to set a username in a drawer with iconography and whatnot").
///
/// Most installs never see it: a new phone, a computer on its own and the app in a browser all start by choosing a
/// username (lib/standalone/welcome.dart). It is for whoever reaches the app without one: a phone set up before
/// usernames were asked for, or one that gave its username up. A drawer comes up from the foot of the window with what
/// a username is for, a field, Save and Not now.
///
/// - **When** ([maybePromptUsername], from the shell's first frame): no username, the account is this install's own
///   to name (a paired computer that follows its phone takes the phone's: [Sms.followsPhone]), and it was not put off
///   in the last [usernamePromptRest]. Not now puts it off; closing it any other way does too.
/// - **What Save does**: [Me.claimUsername], as Settings › Me › Profile does. A name that is taken or can't be used is
///   said under the field, and the drawer stays.
library;

import 'dart:async';

import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../analytics/analytics.dart';
import '../app_state.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../me/me.dart';
import '../sms.dart';
import 'common.dart';

/// When the prompt was last put off (ms since 1970, as text), in the install's choices.
const usernamePromptKey = 'username_prompt_at';

/// How long Not now holds before the app asks again.
const usernamePromptRest = Duration(days: 7);

/// Whether [app]'s install is to be asked now: [me] has no username, the name is this install's to choose
/// ([followsPhone] false), and it was not put off within [usernamePromptRest] of [now].
bool usernamePromptDue(AppState app, Me me, {required bool followsPhone, DateTime? now}) {
  if (!me.started || me.username != null || followsPhone) return false;
  final at = int.tryParse(app.choice(usernamePromptKey, '')) ?? 0;
  return (now ?? DateTime.now()).millisecondsSinceEpoch - at >= usernamePromptRest.inMilliseconds;
}

/// Whether the app itself is running: set as it starts (lib/main.dart, lib/desktop/main.dart, lib/web/app.dart). A
/// page drawn by itself, as a test or a picture draws the list, is never interrupted by the drawer.
bool usernamePromptLive = false;

/// Brings the drawer up where the app is running and it is due ([usernamePromptDue]); nothing otherwise.
void maybePromptUsername(BuildContext context) {
  if (!usernamePromptLive) return;
  final app = AppState.of(context);
  if (!usernamePromptDue(app, Me.instance, followsPhone: Sms.followsPhone)) return;
  unawaited(showUsernamePrompt(context));
}

/// The drawer, from the foot of the window. However it is closed without a username, the app waits
/// [usernamePromptRest] before asking again.
Future<void> showUsernamePrompt(BuildContext context, {Me? me}) async {
  final app = AppState.of(context);
  await Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: true,
    barrierColor: context.tokens.sheetScrim,
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (context, _, _) => UsernamePromptDrawer(me: me),
    transitionsBuilder: (context, a, _, child) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: child,
    ),
  ));
  if ((me ?? Me.instance).username == null) app.set(usernamePromptKey, '${DateTime.now().millisecondsSinceEpoch}');
}

/// The drawer itself: a mark, what a username is for in three lines with an icon each, the field, Save and Not now.
class UsernamePromptDrawer extends StatefulWidget implements UsagePage {
  const UsernamePromptDrawer({super.key, this.me});

  /// For a test or a picture; the app's own otherwise.
  final Me? me;

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'drawer/username';

  @override
  State<UsernamePromptDrawer> createState() => _UsernamePromptDrawerState();
}

class _UsernamePromptDrawerState extends State<UsernamePromptDrawer> {
  final _field = TextEditingController();
  String? _problem;
  bool _busy = false;

  Me get _me => widget.me ?? Me.instance;

  @override
  void initState() {
    super.initState();
    Analytics.instance.capture(UsageEvent.usernamePrompted);
    // What is typed shows as the username it would be, and takes away what was said of the last one tried.
    _field.addListener(() {
      if (mounted) setState(() => _problem = null);
    });
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final want = tidyHandle(_field.text);
    if (!Me.goodUsername(want)) {
      Analytics.instance.capture(UsageEvent.signupStopped, {'at': 'username_prompt', 'reason': 'not_a_username'});
      setState(() => _problem = '3 to 20 letters, digits or _, starting with a letter.'.t);
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await _me.claimUsername(want);
      if (!mounted) return;
      toast(context, 'You\'re @$want');
      Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) setState(() => _problem = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pad = MediaQuery.paddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final typed = tidyHandle(_field.text);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(3), pad.top + t.space(3), t.space(3), (keyboard > 0 ? keyboard : pad.bottom) + t.space(3)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: t.lenOf('30rem')),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(t.radius('xl')),
            child: ColoredBox(
              key: const ValueKey('username-prompt'),
              color: t.color('app-paper-2'),
              child: SingleChildScrollView(
                padding: EdgeInsets.all(t.space(5)),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      width: t.lenOf('3.5rem'),
                      height: t.lenOf('3.5rem'),
                      decoration: BoxDecoration(shape: BoxShape.circle, color: t.color('app-accent').withValues(alpha: 0.16)),
                      alignment: Alignment.center,
                      child: AppIcon(Lucide.atSign, size: 28, color: t.color('app-accent')),
                    ),
                  ),
                  SizedBox(height: t.space(3)),
                  Text('Pick your username'.t, style: pageText(t, t.fontSize('xl'), weight: 'bold', color: t.color('app-ink'))),
                  SizedBox(height: t.space(1)),
                  Text('It is how people on Uplink find you. It takes a moment, and you can change it later.'.t, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.4)),
                  SizedBox(height: t.space(4)),
                  _Point(icon: Lucide.userPlus, title: 'Friends can add you'.t, line: 'They type your username, and you choose whether to say yes.'.t),
                  _Point(icon: Lucide.users, title: 'Join circles and their spaces'.t, line: 'Chat, calls and files with a group, under a name people know.'.t),
                  _Point(icon: Lucide.shieldCheck, title: 'Only your username is shared'.t, line: 'Nobody needs your phone number to reach you here.'.t),
                  SizedBox(height: t.space(2)),
                  GlacierInput(
                    key: const ValueKey('username-prompt-field'),
                    controller: _field,
                    placeholder: '@yourname'.t,
                    ariaLabel: 'Your username'.t,
                    autoCorrect: false,
                    autoCapitalize: TextCapitalization.none,
                    size: GlacierFieldSize.md,
                    onSubmitted: (_) => _save(),
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: t.space(2)),
                    child: Text(
                      _problem ?? (Me.goodUsername(typed) ? 'You\'ll be @{name}'.tf({'name': typed}) : '3 to 20 letters, digits or _, starting with a letter.'.t),
                      key: const ValueKey('username-prompt-line'),
                      style: pageText(t, t.fontSize('sm'), color: _problem != null ? t.danger : t.color('app-ink-3')),
                    ),
                  ),
                  SizedBox(height: t.space(4)),
                  Row(children: [
                    Expanded(child: _Button(key: const ValueKey('username-prompt-later'), label: 'Not now'.t, onPress: () {
                      Analytics.instance.capture(UsageEvent.usernamePutOff);
                      Navigator.of(context).maybePop();
                    })),
                    SizedBox(width: t.space(2)),
                    Expanded(child: _Button(key: const ValueKey('username-prompt-save'), label: _busy ? 'Saving…'.t : 'Save'.t, icon: Lucide.check, filled: true, onPress: _busy ? null : _save)),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One thing a username is for: its icon in a round tile, a title and a line.
class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.line});
  final LucideIcon icon;
  final String title, line;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: t.space(3)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: t.lenOf('2.25rem'),
          height: t.lenOf('2.25rem'),
          decoration: BoxDecoration(shape: BoxShape.circle, color: t.color('app-paper-3')),
          alignment: Alignment.center,
          child: AppIcon(icon, size: 17, color: t.color('app-ink')),
        ),
        SizedBox(width: t.space(3)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink'))),
            Text(line, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'), height: 1.35)),
          ]),
        ),
      ]),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({super.key, required this.label, this.icon, this.filled = false, this.onPress});
  final String label;
  final LucideIcon? icon;
  final bool filled;
  final VoidCallback? onPress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final off = onPress == null;
    return GlacierPressable(
      onPressed: onPress,
      semanticLabel: label,
      builder: (context, state) {
        final ground = filled ? t.color('app-ink') : t.color('app-paper-3');
        final ink = filled ? t.color('app-paper') : t.color('app-ink');
        return Opacity(
          opacity: off ? 0.5 : (state.pressed ? 0.8 : 1),
          child: Container(
            height: t.lenOf('2.75rem'),
            decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(t.lenOf('2.75rem'))),
            alignment: Alignment.center,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[AppIcon(icon!, size: 16, color: ink), SizedBox(width: t.space(1) + 2)],
              Text(label, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: ink)),
            ]),
          ),
        );
      },
    );
  }
}
