// window_manager 0.6's API from before nativeapi, kept as its legacy library: the one this app's few calls need.
// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/accent.dart' show AccentSheets;
import 'package:ghost_messaging/kit/settings_css.dart' show installSettingsStyles;
import 'package:window_manager/legacy.dart';

import 'shell/autostart.dart';
import 'package:uplink_relay_headless/one_copy.dart';
import 'shell/places.dart';
import 'shell/relay_shell.dart';
import 'shell/tray.dart';
import 'ui/relay_window.dart';

/// Uplink Relay (docs/CIRCLE_RELAYS.md, section 7): the relay Uplink hosts, with a window of its own, that runs without
/// Uplink open. It lives in the menu bar (the Mac) or the tray (Windows, Linux), keeps running with its window closed,
/// and starts with the computer where the person chooses. Its relay is Uplink's, the same key and folder, handed between
/// the two (lib/relay_host/handover.dart) so only one runs it at a time.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final places = RelayPlaces.here();
  final one = OneCopy(places.own);
  if (!await one.claim()) {
    // Already open: its window brought up instead.
    await one.askToShow();
    exit(0);
  }
  final prefs = await RelayPrefs.open(places.own);
  final shell = RelayShell(places: places, prefs: prefs, autostart: SystemAutostart());

  await windowManager.ensureInitialized();
  final hidden = args.contains(SystemAutostart.hiddenArg) || await SystemAutostart.launchedAtLogin();
  await windowManager.waitUntilReadyToShow(const WindowOptions(size: Size(640, 720), minimumSize: Size(480, 520), center: true, title: 'Uplink Relay'), () async {
    if (!hidden) await _open();
  });
  // Closing the window hides it: the relay keeps running, and the menu bar or tray brings the window back.
  await windowManager.setPreventClose(true);
  windowManager.addListener(_Closer());

  late final RelayTray tray;
  Future<void> quit() async {
    await tray.stop();
    await shell.stop();
    await one.release();
    exit(0);
  }

  tray = RelayTray(shell: shell, open: _open, quit: quit);
  one.listen(() => unawaited(_open()));
  await shell.start();
  await tray.start();

  final sheets = await AccentSheets.load(more: const ['packages/ghost_messaging/assets/css/ink.css', 'packages/ghost_messaging/assets/css/app.css']);
  installSettingsStyles(sheets.base);
  await _fonts();
  final dispatcher = PlatformDispatcher.instance;
  runApp(_Themed(shell: shell, sheets: sheets, dispatcher: dispatcher));
}

Future<void> _open() async {
  await windowManager.show();
  await windowManager.focus();
}

class _Closer with WindowListener {
  @override
  void onWindowClose() => unawaited(windowManager.hide());
}

/// The app's fonts, as Uplink names them: a package's own fonts are named `packages/ghost_messaging/…` in another app,
/// and the kit asks for them by their own names.
Future<void> _fonts() async {
  const fonts = {'Inter Variable': 'InterVariable-latin.ttf', 'JetBrains Mono Variable': 'JetBrainsMonoVariable-latin.ttf'};
  for (final f in fonts.entries) {
    try {
      await (FontLoader(f.key)..addFont(rootBundle.load('packages/ghost_messaging/assets/fonts/${f.value}'))).load();
    } catch (_) {}
  }
}

/// Light or dark as the computer is.
class _Themed extends StatefulWidget {
  const _Themed({required this.shell, required this.sheets, required this.dispatcher});

  final RelayShell shell;
  final AccentSheets sheets;
  final PlatformDispatcher dispatcher;

  @override
  State<_Themed> createState() => _ThemedState();
}

class _ThemedState extends State<_Themed> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return RelayApp(shell: widget.shell, sheet: widget.sheets.base, dark: widget.dispatcher.platformBrightness == Brightness.dark);
  }
}
