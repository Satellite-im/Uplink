// window_manager 0.6's API from before nativeapi, kept as its legacy library, as Uplink Relay does (apps/relay).
// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/accent.dart' show AccentSheets;
import 'package:ghost_messaging/account/account.dart' show AppAccountProfiles;
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_css.dart' show installSettingsStyles;
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/net/kept_files.dart' as kept;
import 'package:ghost_messaging/net/tunnel/tunnel.dart';
import 'package:ghost_messaging/plugins/pack/installed.dart' show InstalledPlugins;
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/standalone/standalone.dart';
import 'package:ghost_messaging/voice/space_history.dart';
import 'package:window_manager/legacy.dart';

import 'boot.dart';
import 'places.dart';
import 'sdk_keep_io.dart';
import 'sdk_spaces.dart';
import 'ui/admin_app.dart';

/// Uplink Admin on a computer (main.dart): a window of its own, signed in as Uplink is on another computer, with a
/// folder of its own.
Future<void> adminMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final folder = adminFolder()..createSync(recursive: true);
  // Everything of the app's kept here, never in Uplink's own folders: the account's store, the per-device folders
  // (lib/net/kept_files_io.dart), what signing out deletes, and plugins.
  kept.keptBase = '${folder.path}${Platform.pathSeparator}kept';
  AppAccountProfiles.appFolder = folder.path;
  InstalledPlugins.instance = InstalledPlugins(root: Directory('${folder.path}${Platform.pathSeparator}plugins'), storeAllowed: false, devAllowed: false);
  // The account's keys in a file only this computer's person can read, as Uplink keeps them on Windows and Linux: the
  // Keychain is reached through Uplink's own native code, which this app doesn't carry.
  final calls = StandaloneCalls(Directory('${folder.path}${Platform.pathSeparator}account'), keychain: false);
  await calls.loadAgain();
  // Signing in starts the app again as the account (lib/account Account.restart): this copy relaunched as it was
  // started, on each computer, since Uplink's own way opens Uplink's bundle on a Mac and does nothing elsewhere.
  calls.restart = () async {
    await Process.start(Platform.resolvedExecutable, const [], mode: ProcessStartMode.detached);
    exit(0);
  };
  calls.openLink = openInBrowser;
  Sms.calls = calls;
  Sms.standalone = true;

  await windowManager.ensureInitialized();
  await windowManager.waitUntilReadyToShow(const WindowOptions(size: Size(1320, 860), minimumSize: Size(880, 600), center: true, title: 'Uplink Admin'), () async {
    await windowManager.show();
    await windowManager.focus();
  });

  final state = AppState();
  final loaded = await Future.wait<Object?>([AccentSheets.load(), state.load(), SpaceHistory.instance.ready()]);
  await Words.instance.follow(state);
  await Tunnel.instance.useForApp(state, install: false);
  final accents = loaded[0]! as AccentSheets;
  installSettingsStyles(accents.base);
  await SdkSpaces.instance.load(FileSdkKeep(File('${folder.path}${Platform.pathSeparator}sdk-spaces.json')));
  startAdmin(state);
  runApp(AdminApp(state: state, accents: accents));
}

/// Opens [url] in this computer's browser: Uplink asks its own native code, which this app doesn't carry.
Future<bool> openInBrowser(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !(uri.isScheme('https') || uri.isScheme('http') || uri.isScheme('mailto'))) return false;
  try {
    final r = Platform.isMacOS
        ? await Process.run('/usr/bin/open', [url])
        : Platform.isWindows
            ? await Process.run('rundll32', ['url.dll,FileProtocolHandler', url])
            : await Process.run('xdg-open', [url]);
    return r.exitCode == 0;
  } catch (_) {
    return false;
  }
}
