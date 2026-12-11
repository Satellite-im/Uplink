import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../account/account.dart';
import '../analytics/analytics.dart';
import '../app_state.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../me/me.dart';
import '../sms.dart' show Sms;
import '../store_build.dart';
import '../ui/account_screens.dart';
import '../ui/common.dart' show openDocs, push, toast;
import '../ui/computers.dart' show PairButton;
import '../ui/referral_page.dart' show referralErrorWords;
import '../kit/semantic_colors.dart';
import 'standalone.dart' show StandaloneCalls;
import '../l10n/words.dart';

/// The first thing a device of its own shows (lib/standalone; Matt, 2026-11-15: "roll a version of the app that works
/// without sms"). Since 2026-11-20 it asks for two things only (Matt: "rework the onboarding flow to be very simple and
/// just ask for a username and password"): the username, which is how anyone reaches someone here, claimed on the
/// relay server's directory (it keeps only the username's hash and this device's public key), and a password, which
/// makes the Uplink account at the same moment (lib/account), so the username can be signed in to on another device.
/// The recovery words come after, to write down and check, and the check can be skipped.
///
/// Since 2026-11-30 a device asks for the username alone (Matt: "the signup flow should literally just be asking them
/// for their username they want to use after setting up their account (display name should be set to whatever they
/// set their username to, to simplify) then the seed phrase should have a button to skip and do this later, that's it
/// there should only be two setups to entry"): the name shown is the username until it is changed in Settings › Me,
/// and the account is made with no password typed (Account.createWithoutPassword), one being set later in Settings ›
/// Me. A page in a browser still asks for a password: it keeps no recovery words, so the password is what brings the
/// account back to it ([askPassword]).
///
/// The username is claimed first, then the account is made with this install's own identity ("bound"): made the
/// other way round, a fresh install would take the words' identity and have to start again before it had a username.
///
/// Where the device has just deleted everything of an account (lib/account/account.dart: signed out with everything,
/// or removed from another device), or a browser found what it kept couldn't be opened, it says so here
/// ([welcomeNote]) until an account is made or signed in to.
class StandaloneWelcome extends StatefulWidget {
  const StandaloneWelcome({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<StandaloneWelcome> createState() => _StandaloneWelcomeState();
}

/// What the welcome says for the note a device started again with (StandaloneCalls.noteKey); null for none.
String? welcomeNote(String note) {
  final here = Sms.browser ? 'browser' : 'device';
  return switch (note) {
    'removed' => 'This $here was removed from your account from another device, so everything of the account on it was deleted. Sign in again, or start afresh.',
    'signed-out' => 'You\'re signed out, and everything of your account was deleted from this $here.',
    // Settings › Me › Delete your account (Account.deleteAccount).
    'deleted' => 'Your account was deleted, from Uplink\'s server and from this $here.',
    'lost' => 'What this browser kept for Uplink couldn\'t be opened, so it was cleared. Sign in again with your username and password.',
    _ => null,
  };
}

/// Whether the first page asks for a password as well as the username: only in a browser, which keeps no recovery
/// words (Account.keepsWords) and so needs one to open the account again.
bool get askPassword => !Account.keepsWords;

/// Sends the friend's invite code typed at sign-up (Matt, 2026-12-09: "on the signup flow there is nowhere to enter a
/// referral code"; relay/lib/referrals.dart takes one from an account with a username, in its first week), once the
/// username is had. Answers what to say: null where nothing was typed, else whether it was taken or why not. Never
/// stops the sign-up: a code refused or not sent can still be entered on the Invite friends page that first week.
Future<({bool ok, String words})?> sendSignupReferral(String typed, Future<Map<String, dynamic>> Function(String code) claim) async {
  final code = typed.trim();
  if (code.isEmpty) return null;
  final later = 'You can enter it on the Invite friends page in your first week.'.t;
  try {
    final s = await claim(code).timeout(const Duration(seconds: 10));
    if (s['claimed'] == true) return (ok: true, words: 'Your friend\'s code is in.'.t);
    return (ok: false, words: '${referralErrorWords(s['err'] as String?)} $later');
  } catch (_) {
    return (ok: false, words: '${'Your friend\'s code couldn\'t be sent just now.'.t} $later');
  }
}

class _StandaloneWelcomeState extends State<StandaloneWelcome> {
  final _username = TextEditingController();
  final _password = TextEditingController();

  /// A friend's invite code, where one sent them here: optional.
  final _referral = TextEditingController();

  /// What is wrong with what was typed, or why the username could not be had; and what is being done now, in
  /// words, while something is.
  String? _problem;
  String? _busy;

  @override
  void initState() {
    super.initState();
    // The directory is the relay server's: dialled now, so it is answering by the time a username is typed.
    Me.instance.wake();
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _referral.dispose();
    super.dispose();
  }

  /// Claims the username, then makes the account and shows its recovery words. A username that cannot be had stops
  /// here; an account that cannot be made does not, and the welcome is done all the same.
  Future<void> _go() async {
    final want = tidyHandle(_username.text);
    final password = _password.text;
    if (!Me.goodUsername(want)) {
      Analytics.instance.capture(UsageEvent.signupStopped, {'at': 'username', 'reason': 'not_a_username'});
      return setState(() => _problem = 'A username is 3 to 20 letters, numbers, dots or underscores.');
    }
    if (askPassword && password.length < minPassword) {
      Analytics.instance.capture(UsageEvent.signupStopped, {'at': 'password', 'reason': 'too_short'});
      return setState(() => _problem = 'A password is at least $minPassword characters.');
    }
    Analytics.instance.capture(UsageEvent.signupTried);
    setState(() {
      _busy = 'Checking…';
      _problem = null;
    });
    // Pushed from here, the words stay over whatever comes next once the username is in (the gate moves on by itself).
    final navigator = Navigator.of(context);
    try {
      await Me.instance.claimUsername(want);
      // The name shown is the username, until it is changed in Settings › Me.
      if (Me.instance.displayName.isEmpty) Me.instance.setProfile(displayName: want);
    } catch (e) {
      Analytics.instance.capture(UsageEvent.signupStopped, {'at': 'username_claim', 'reason': e is MeError ? 'refused' : 'failed'});
      if (mounted) setState(() => _problem = e is MeError ? e.message : '$e');
      if (mounted) setState(() => _busy = null);
      return;
    }
    // The friend's code, now there is a username for it to belong to.
    if (_referral.text.trim().isNotEmpty) {
      if (mounted) setState(() => _busy = 'Adding your friend\'s code…'.t);
      final said = await sendSignupReferral(_referral.text, Me.instance.claimReferral);
      Analytics.instance.capture(UsageEvent.onboardingStep, {'step': 'referral', 'choice': said == null ? 'none' : (said.ok ? 'added' : 'refused')});
      if (said != null && mounted) toast(context, said.words);
    }
    var made = true;
    try {
      if (mounted) setState(() => _busy = 'Creating your account…');
      final draft = Account.instance.draft();
      askPassword ? await Account.instance.create(draft, password) : await Account.instance.createWithoutPassword(draft);
      unawaited(navigator.push(PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) => CreateAccountScreen(step: CreateStep.words, draft: draft, made: true),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      )));
    } catch (e) {
      // The username is this device's already. The account is made from Settings › Me; or, where it was made and this
      // device couldn't be added to it (Account.create says so), signed in to there.
      made = false;
      Analytics.instance.capture(UsageEvent.signupStopped, {'at': 'account', 'reason': e is AccountError ? 'refused' : 'failed'});
      if (mounted) toast(context, e is AccountError ? e.message : 'Your account couldn\'t be made just now. Make it from Settings › Me.');
    }
    Analytics.instance.capture(UsageEvent.signupDone, {'account': made});
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) => UsageScreen('welcome', child: _page(context));

  Widget _page(BuildContext context) {
    final t = context.tokens;
    final me = Me.instance;
    final pad = MediaQuery.paddingOf(context);
    final busy = _busy;
    final side = math.max(t.space(6), (MediaQuery.sizeOf(context).width - t.lenOf('36rem')) / 2);
    return ColoredBox(
      color: t.color('glacier-bg'),
      child: SettingsPaneScope(
        finder: SettingsFinder(),
        child: ListenableBuilder(
          listenable: me,
          builder: (context, _) => ListView(
            // A column of a readable width on an iPad or a wide window, centred.
            padding: EdgeInsetsDirectional.fromSTEB(side, pad.top + t.space(8), side, pad.bottom + t.space(8)),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              // The app's mark on black, as the computer's first page has it (lib/desktop/ui/wizard.dart).
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  width: t.lenOf('4rem'),
                  height: t.lenOf('4rem'),
                  decoration: BoxDecoration(color: const Color(0xFF000000), borderRadius: BorderRadius.circular(t.lenOf('1rem')), border: Border.all(color: t.color('app-rule'))),
                  alignment: Alignment.center,
                  child: Image.asset('assets/art/ghost-mark.png', width: t.lenOf('3.2rem'), height: t.lenOf('3.2rem')),
                ),
              ),
              SizedBox(height: t.space(6)),
              Text('Uplink', style: pageText(t, t.fontSize('2xl'), weight: 'bold', color: t.color('app-ink'), height: 1.2)),
              SizedBox(height: t.space(2)),
              Text(askPassword ? 'Pick a username and a password.'.t : 'Pick a username. It is how people find you, and the name they see.'.t, style: pageText(t, t.fontSize('md'), color: t.color('app-ink-2'), height: 1.45)),
              // Why this device starts with nothing, where it was just made to (lib/account/account.dart).
              if (welcomeNote(AppState.maybeOf(context)?.choice(StandaloneCalls.noteKey, '') ?? '') case final note?) ...[
                SizedBox(height: t.space(4)),
                SettingsCallout(key: const ValueKey('welcome-note'), icon: const AppIcon(Lucide.info, size: 18), child: Text(note)),
              ],
              SizedBox(height: t.space(6)),
              PaneSection(
                footer: _problem == null ? null : Text(_problem!, style: TextStyle(color: t.danger)),
                children: [
                  SettingRowBox(
                    child: GlacierInput(
                      key: const ValueKey('welcome-username'),
                      controller: _username,
                      placeholder: 'Username'.t,
                      ariaLabel: 'Username',
                      autoCorrect: false,
                      autoCapitalize: TextCapitalization.none,
                      autoComplete: 'username',
                      size: GlacierFieldSize.md,
                      onSubmitted: (_) => _go(),
                    ),
                  ),
                  if (askPassword) SettingRowBox(
                    child: GlacierInput(
                      key: const ValueKey('welcome-password'),
                      controller: _password,
                      placeholder: 'Password'.t,
                      ariaLabel: 'Password',
                      type: GlacierInputType.password,
                      autoCorrect: false,
                      autoCapitalize: TextCapitalization.none,
                      autoComplete: 'new-password',
                      size: GlacierFieldSize.md,
                      onSubmitted: (_) => _go(),
                    ),
                  ),
                ],
              ),
              SizedBox(height: t.space(4)),
              // A friend's invite code, where one sent them here (lib/ui/referral_page.dart's share words ask for it at
              // sign-up). Optional: left empty, nothing is sent.
              PaneSection(
                footer: const Tr('Optional. If a friend invited you, their code thanks them with Stardust.'),
                children: [
                  SettingRowBox(
                    child: GlacierInput(
                      key: const ValueKey('welcome-referral'),
                      controller: _referral,
                      placeholder: 'Friend\'s invite code'.t,
                      ariaLabel: 'Friend\'s invite code',
                      autoCorrect: false,
                      autoCapitalize: TextCapitalization.characters,
                      size: GlacierFieldSize.md,
                      onSubmitted: (_) => _go(),
                    ),
                  ),
                ],
              ),
              SizedBox(height: t.space(6)),
              PairButton(
                key: const ValueKey('welcome-continue'),
                label: busy ?? (me.ready ? 'Continue' : 'Connecting…'),
                icon: Lucide.arrowRight,
                onPressed: busy != null || !me.ready ? null : _go,
              ),
              // What is agreed to by making an account, in the App Store build (App Review 1.2: an app where people
              // write to each other has terms that allow nothing objectionable and no abuse, agreed to before joining).
              if (StoreBuild.on) ...[
                SizedBox(height: t.space(4)),
                Text('By continuing you agree to Uplink\'s terms of use, which allow no objectionable content and no abuse of anyone, and to its privacy policy.'.t, key: const ValueKey('welcome-terms'), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.45)),
                SizedBox(height: t.space(2)),
                Wrap(spacing: t.space(4), children: [
                  _DocLink('Terms of use', () => openDocs('terms')),
                  _DocLink('Privacy policy', () => openDocs('privacy')),
                ]),
              ],
              // Someone with an account becomes it instead (Matt, 2026-11-17: "We need to have a way to login to
              // existing accounts"), from a section of its own on this same page (Matt, 2026-11-20: "it should have an
              // 'already have an account' section on the first page").
              if (!Account.instance.signedIn) ...[
                SizedBox(height: t.space(8)),
                Container(height: 1, color: t.color('app-rule')),
                SizedBox(height: t.space(6)),
                Text('Already have an account?', style: pageText(t, t.fontSize('lg'), weight: 'semibold', color: t.color('app-ink'), height: 1.3)),
                SizedBox(height: t.space(1)),
                Text('Sign in with your username and password, or your recovery words.', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.45)),
                SizedBox(height: t.space(4)),
                PairButton(
                  key: const ValueKey('welcome-sign-in'),
                  label: 'Sign in',
                  icon: Lucide.keyRound,
                  quiet: true,
                  onPressed: busy != null ? null : () => push(context, (_) => const SignInScreen()),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A page of the docs, opened in the browser: the welcome's terms and privacy policy.
class _DocLink extends StatelessWidget {
  const _DocLink(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      link: true,
      label: label.t,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: t.space(1)),
          child: Text(label.t, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color('app-accent'), height: 1.3)),
        ),
      ),
    );
  }
}
