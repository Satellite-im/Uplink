import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/kit/settings_type.dart' show pageText;
import 'package:ghost_messaging/sms.dart' show Sms;
import 'package:ghost_messaging/ui/account_screens.dart' show SignInScreen;
import 'package:ghost_messaging/ui/common.dart' show push;
import 'package:ghost_messaging/ui/computers.dart' show PairButton;
import 'package:glacier/glacier.dart';
import 'package:ghost_messaging/art/lucide.g.dart';

import 'admin_kit.dart';
import 'blueprint.dart';

/// The first page: what Uplink Admin is, and signing in to the account whose circles and spaces it looks after. Only
/// signing in, never a new account: an admin has one already. Uplink's own sign-in page does it, a code for the phone
/// to scan among its ways, so the recovery words need never be typed here.
class AdminWelcome extends StatelessWidget {
  const AdminWelcome({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return BlueprintGround(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: EdgeInsets.all(t.space(6)),
            child: AdminCard(
              padding: EdgeInsets.all(t.space(6)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Image(
                        image: AssetImage('assets/art/ghost-mark.png'),
                        width: 40,
                        height: 40,
                        excludeFromSemantics: true,
                      ),
                      SizedBox(width: t.space(3)),
                      Text('ADMIN', style: adminCaption(t, color: Ink.accent)),
                    ],
                  ),
                  SizedBox(height: t.space(5)),
                  Text('Uplink Admin', style: pageText(t, t.fontSize('3xl'), weight: 'bold', height: 1.15)),
                  SizedBox(height: t.space(2)),
                  Text(
                    'Look after your circles and spaces: members, roles and permissions, bans, invites and the chat, with Uplink\'s own screens.',
                    style: pageText(t, t.fontSize('md'), color: t.color('app-ink-2'), height: 1.5),
                  ),
                  SizedBox(height: t.space(8)),
                  PairButton(
                    key: const ValueKey('admin-sign-in'),
                    label: 'Sign in to your account',
                    icon: Lucide.keyRound,
                    onPressed: () => push(context, (_) => const AdminFramedPage(child: SignInScreen())),
                  ),
                  SizedBox(height: t.space(3)),
                  PairButton(
                    key: const ValueKey('admin-sign-in-phone'),
                    label: 'Sign in with your phone',
                    icon: Lucide.smartphone,
                    quiet: true,
                    onPressed: () => push(context, (_) => const AdminFramedPage(child: SignInScreen(phone: true))),
                  ),
                  SizedBox(height: t.space(6)),
                  Text(
                    Sms.browser
                        ? 'This browser becomes another device of your account, apart from Uplink in a browser, and starts only what looking after circles needs: no messages from friends come here. Sign out when you\'re done on a computer that isn\'t yours.'
                        : 'This computer becomes another device of your account, as Uplink on a second computer does. It keeps its own folder, and starts only what looking after circles needs: no messages from friends come here.',
                    style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'), height: 1.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One of Uplink's own pages opened over the welcome (signing in), in a frame on the sheet and in the admin's look.
class AdminFramedPage extends StatelessWidget {
  const AdminFramedPage({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return BlueprintGround(
      child: Padding(
        padding: EdgeInsets.all(t.space(6)),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
            child: AdminFrame(child: GlacierScope(classes: const {adminUplink}, child: child)),
          ),
        ),
      ),
    );
  }
}
