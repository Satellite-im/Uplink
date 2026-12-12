import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/accent.dart' show AccentSheets;
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/emoji_sets.dart' show emojiFamilyOf, ensureEmojiFont;
import 'package:ghost_messaging/kit/settings_css.dart' show installSettingsStyles;
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/plugins/pack/pack.dart' show InstalledPlugins;
import 'package:ghost_messaging/plugins/registry.dart' show PluginRegistry, logPluginError;
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/standalone/standalone.dart';
import 'package:ghost_messaging/standalone/store.dart' show StoreLost;
import 'package:ghost_messaging/web/app.dart' show builtHub;
import 'package:ghost_messaging/web/browser.dart';
import 'package:ghost_messaging/web/emoji.dart' show loadEmojiFont;
import 'package:ghost_messaging/web/store.dart' show WebStandaloneStore;

import 'boot.dart';
import 'sdk_keep_web.dart';
import 'sdk_spaces.dart';
import 'ui/admin_app.dart';
import 'ui/admin_notice.dart';

/// The relay a build that names none speaks to: Uplink's own, as the SDK's dashboard did (sdk_spaces.dart).
const _defaultHub = 'wss://satellite.im/hub';

/// Uplink Admin in a page (main.dart; satellite.im/sdk/admin): a device of the account as Uplink's own web app is
/// (lib/web/app.dart webMain), keeping what it keeps in a store of its own, `uplink-admin`, never Uplink's web app's
/// on the same address, so signing in here never takes that one's place.
Future<void> adminMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  browserKeptName = 'uplink-admin';
  final b = Browser.instance;
  final unfit = b.unfit;
  if (unfit != null) return runApp(AdminNotice(words: unfit.replaceAll('Uplink', 'Uplink Admin')));
  final hold = await b.holdTab(onAsked: _letGo, onTaken: _taken);
  if (hold == null) {
    return runApp(AdminNotice(
      words: 'Uplink Admin is open in another tab.',
      more: 'It runs in one tab at a time, as Uplink does.',
      action: 'Use it here',
      onAction: () async {
        await b.takeTab(onAsked: _letGo, onTaken: _taken);
        await _start(b);
      },
    ));
  }
  await _start(b);
}

Future<void> _letGo() async {
  try {
    await Net.instance.shutdown();
  } catch (_) {}
  await Sms.instance.prefsWritten();
  final calls = Sms.calls;
  if (calls is StandaloneCalls) {
    await calls.flushed();
    calls.close();
  }
}

void _taken() {
  final calls = Sms.calls;
  if (calls is StandaloneCalls) calls.close();
}

Future<void> _start(Browser b) async {
  final note = b.takeNote();
  final BrowserStore kept;
  try {
    kept = await b.openStore();
  } catch (_) {
    return runApp(const AdminNotice(
      words: 'This browser won\'t keep anything for this page.',
      more: 'Uplink Admin keeps your account\'s keys in the browser. A private window, or a browser set to keep nothing, has nowhere for them.',
    ));
  }
  unawaited(b.keep());
  final calls = StandaloneCalls.on(WebStandaloneStore(kept));
  calls.restart = () async {
    await calls.flushed();
    b.reload(note: calls.endNote);
    return true;
  };
  calls.openLink = (url) async => b.openTab(url);
  try {
    await calls.loadAgain();
  } on StoreLost {
    calls.close();
    await kept.wipe();
    return b.reload(note: 'lost');
  } catch (_) {
    kept.close();
    return runApp(AdminNotice(
      words: 'Uplink Admin couldn\'t read what this browser keeps for it just now.',
      more: 'Nothing was changed. Try again in a moment.',
      action: 'Try again',
      onAction: () async => b.reload(),
    ));
  }
  if (note != null) await calls.invokeMethod('setPref', {'key': StandaloneCalls.noteKey, 'value': note});
  Sms.calls = calls;
  Sms.standalone = true;
  Sms.browser = true;
  Sms.browserName = b.name.replaceFirst('Browser', 'Uplink Admin');
  Sms.browserCalls = false;
  Sms.browserFiles = false;
  Net.homeHub = builtHub.isNotEmpty ? builtHub : _defaultHub;
  PluginRegistry.instance = PluginRegistry(const [], onError: logPluginError);
  InstalledPlugins.instance = InstalledPlugins(storeAllowed: false, devAllowed: false);

  final state = AppState();
  final loaded = await Future.wait<Object?>([AccentSheets.load(), state.load()]);
  await Words.instance.follow(state);
  final accents = loaded[0]! as AccentSheets;
  installSettingsStyles(accents.base);
  ensureEmojiFont = loadEmojiFont;
  String? family() => emojiFamilyOf(state.emoji);
  await loadEmojiFont(family()!).timeout(const Duration(seconds: 3), onTimeout: () {});
  state.addListener(() => loadEmojiFont(family()!));
  await SdkSpaces.instance.load(BrowserSdkKeep(kept));
  startAdmin(state);
  runApp(AdminApp(state: state, accents: accents));
}
