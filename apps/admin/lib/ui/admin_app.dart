import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/accent.dart' show AccentSheets;
import 'package:ghost_messaging/account/account.dart' show Account;
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/ui/text_scale.dart' show AppTextScale;
import 'package:glacier/glacier.dart';

import 'admin_home.dart';
import 'admin_welcome.dart';
import 'blueprint.dart';

/// Uplink Admin's window: Uplink's stylesheets with the admin's blueprint over them (blueprint.dart), always dark, in
/// Uplink's fonts; and either signing in or the admin home.
class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.state, required this.accents});
  final AppState state;
  final AccentSheets accents;

  @override
  Widget build(BuildContext context) => AppScope(
        state: state,
        child: ListenableBuilder(
          listenable: state,
          builder: (context, _) => WidgetsApp(
            title: 'Uplink Admin',
            color: Ink.accent,
            debugShowCheckedModeBanner: false,
            pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) => PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
            builder: (context, child) => Directionality(
              textDirection: Words.instance.direction,
              child: GlacierTheme(
                sheet: installAdminLook(accents.of(state)),
                attrs: adminAttrs(state),
                typography: ghostTypography(state.emoji),
                child: AppTextScale(child: InkOverrides(child: GlacierToastProvider(child: child!))),
              ),
            ),
            home: const AdminRoot(),
          ),
        ),
      );
}

/// Signing in until this device is in an account with a username, then the admin home.
class AdminRoot extends StatelessWidget {
  const AdminRoot({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Me.instance, Account.instance]),
        builder: (context, _) => Me.instance.username == null || !Account.instance.signedIn ? const AdminWelcome() : const AdminHome(),
      );
}
