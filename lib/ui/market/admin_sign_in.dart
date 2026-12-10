/// The Marketplace's admin sign-in: the review queue, the reports and a submission ask for it where the relay has signed
/// the admin out. Settings › Admin, where it began (Matt, 2026-11-19), was taken out on 2026-12-10 with Stardust on the
/// chain; plugin review stays in Marketplace › Review queue.
library;

import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../app_state.dart';
import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../kit/semantic_colors.dart';
import '../../kit/settings_kit.dart';
import '../../l10n/words.dart';
import '../../me/me.dart';

/// Whether Marketplace › Review queue is offered: developer mode on, and this is Matt's account.
bool adminOfferedFor(AppState app) => app.flag('dev_mode', fallback: false) && adminNames.contains(Me.instance.username);

/// The Uplink usernames the review queue is offered to (the relay's GHOST_ADMIN_NAMES says who it answers).
const adminNames = {'matt'};

/// The admin sign-in (the admin username and password over this device's hub, only for @matt's account): the review
/// queue's and a submission's when the relay has signed the admin out (it restarted, or the sign-in is older than the
/// half hour an approval needs), so the reviewer signs in where they are and loses nothing.
class AdminSignIn extends StatefulWidget {
  const AdminSignIn({super.key, required this.onDone, this.ask});

  /// Signed in: what follows (the queue read again, a decision sent again). What it throws is said under the fields.
  final Future<void> Function() onDone;

  /// For a test: the relay's answers, in place of Me.admin.
  final Future<Map<String, dynamic>> Function(Map<String, Object?> what)? ask;

  @override
  State<AdminSignIn> createState() => _AdminSignInState();
}

class _AdminSignInState extends State<AdminSignIn> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  String? _problem;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  /// Sends the admin username and password; once the relay says yes the password is cleared and [onDone] runs.
  Future<void> _signIn() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final got = await (widget.ask ?? Me.instance.admin)({'dir': 'admin-login', 'user': _user.text.trim(), 'pass': _pass.text});
      if (got['ok'] != true) throw MeError('${got['err'] ?? 'That isn\'t right.'}');
      _pass.clear();
      await widget.onDone();
    } catch (e) {
      if (mounted) setState(() => _problem = e is MeError ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PaneSection(
      title: 'Admin sign-in',
      description: const Tr('The admin username and password. Only your account (@matt) can sign in, and only while this device is connected.'),
      footer: _problem == null ? null : Text(_problem!, style: TextStyle(color: t.danger)),
      children: [
        SettingRowBox(
          child: GlacierInput(key: const ValueKey('admin-user'), controller: _user, placeholder: 'Admin username'.t, ariaLabel: 'Admin username', autoCorrect: false, autoCapitalize: TextCapitalization.none, size: GlacierFieldSize.md),
        ),
        SettingRowBox(
          child: GlacierInput(
            key: const ValueKey('admin-pass'),
            controller: _pass,
            placeholder: 'Password'.t,
            ariaLabel: 'Admin password',
            type: GlacierInputType.password,
            autoCorrect: false,
            size: GlacierFieldSize.md,
            onSubmitted: (_) => _signIn(),
          ),
        ),
        SettingRow(key: const ValueKey('admin-sign-in'), icon: AppIcon(Lucide.keyRound, size: 18), label: _busy ? 'Signing in…' : 'Sign in', disabled: _busy, onPress: _signIn),
      ],
    );
  }
}
