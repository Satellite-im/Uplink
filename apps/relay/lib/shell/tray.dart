// tray_manager 0.8's API from before nativeapi, kept as its legacy library: the one this menu needs.
// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';

import 'package:tray_manager/legacy.dart';

import 'relay_shell.dart';

/// The menu bar's icon on the Mac, the tray's on Windows and Linux: where the state is, Pause or Resume, Open
/// dashboard and Quit, there with the window closed.
class RelayTray with TrayListener {
  RelayTray({required this.shell, required this.open, required this.quit});

  final RelayShell shell;
  final Future<void> Function() open;
  final Future<void> Function() quit;
  String _shown = '';

  Future<void> start() async {
    trayManager.addListener(this);
    // The Mac's is a template, drawn in the menu bar's own ink, light or dark; Windows wants an .ico.
    await trayManager.setIcon(
      Platform.isMacOS
          ? 'assets/tray_mac.png'
          : Platform.isWindows
              ? 'assets/tray.ico'
              : 'assets/tray.png',
      isTemplate: Platform.isMacOS,
    );
    shell.addListener(_changed);
    await _menu();
  }

  void _changed() => unawaited(_menu());

  Future<void> _menu() async {
    final s = shell.state;
    final key = '${s.name} ${shell.here}';
    if (key == _shown) return;
    _shown = key;
    await trayManager.setToolTip('Uplink Relay: ${shellStateWords(s)}');
    await trayManager.setContextMenu(Menu(items: [
      MenuItem(key: 'state', label: shellStateWords(s), disabled: true),
      MenuItem.separator(),
      if (s == ShellState.running) MenuItem(key: 'pause', label: 'Pause', onClick: (_) => unawaited(shell.pause())),
      if (s == ShellState.paused || s == ShellState.failed) MenuItem(key: 'resume', label: 'Resume', onClick: (_) => unawaited(shell.resume())),
      if (s == ShellState.inUplink || s == ShellState.nowhere) MenuItem(key: 'here', label: 'Run it here', onClick: (_) => unawaited(shell.moveHere())),
      MenuItem(key: 'open', label: 'Open dashboard', onClick: (_) => unawaited(open())),
      MenuItem.separator(),
      MenuItem(key: 'quit', label: 'Quit Uplink Relay', onClick: (_) => unawaited(quit())),
    ]));
  }

  /// The Mac and Linux open the menu on a click; Windows opens the window on a click and the menu on a right click, as
  /// its tray's icons do.
  @override
  void onTrayIconMouseDown() {
    if (Platform.isWindows) {
      unawaited(open());
    } else {
      unawaited(trayManager.popUpContextMenu());
    }
  }

  @override
  void onTrayIconRightMouseDown() => unawaited(trayManager.popUpContextMenu());

  Future<void> stop() async {
    shell.removeListener(_changed);
    trayManager.removeListener(this);
    await trayManager.destroy();
  }
}
