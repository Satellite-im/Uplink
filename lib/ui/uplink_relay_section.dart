import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../desktop/platform.dart' show MacPlatform;
import '../kit/settings_kit.dart';
import '../l10n/words.dart';
import '../platform_info.dart';
import '../relay_host/hosting.dart';
import '../sms.dart';

/// Where Uplink Relay is downloaded, and the page saying how to run the relay on a server (docs-src/pages/host-relay.html;
/// tool/release-relay-apps.mjs --publish puts the files there).
const uplinkRelayDownload = 'https://satellite.im/uplink-relay-mac.dmg';
const uplinkRelayServerDocs = 'https://satellite.im/docs/host-relay/#server';

/// Settings › Host Relay › Uplink Relay (Matt, 2026-12-06: "make it available to run from in the app via the Relay
/// section in the settings"): the relay on this computer moved to Uplink Relay, which keeps it running with Uplink
/// closed, and back; Uplink Relay downloaded where it isn't installed; and the server program, for a computer with no
/// screen. On a computer only: a phone keeps its relay in the app.
class UplinkRelaySection extends StatefulWidget {
  const UplinkRelaySection({super.key, required this.host, this.installed, this.open, this.openLink});

  final ManagedRelay host;

  /// Whether Uplink Relay is installed; the Mac's Applications folders unless a test says.
  final bool Function()? installed;

  /// Opens Uplink Relay; `open -a` unless a test gives its own.
  final Future<void> Function()? open;

  /// Opens a web address in the browser; the system's unless a test gives its own.
  final Future<bool> Function(String url)? openLink;

  /// Shown at all: on a computer, for the relay on this device.
  static bool shownFor(ManagedRelay? host) => !Sms.browser && (PlatformInfo.isMacOS || PlatformInfo.isWindows || PlatformInfo.isLinux) && host is SharedWithUplinkRelay && (host as SharedWithUplinkRelay).mayHandOver;

  /// Uplink Relay in one of the Mac's Applications folders.
  static bool installedOnMac() {
    final home = PlatformInfo.environment['HOME'] ?? '';
    return Directory('/Applications/Uplink Relay.app').existsSync() || (home.isNotEmpty && Directory('$home/Applications/Uplink Relay.app').existsSync());
  }

  /// Opens Uplink Relay on a Mac (`open -a`).
  static Future<void> openApp() async {
    try {
      await Process.run('open', ['-a', 'Uplink Relay']);
    } catch (_) {}
  }

  @override
  State<UplinkRelaySection> createState() => _UplinkRelaySectionState();
}

class _UplinkRelaySectionState extends State<UplinkRelaySection> {
  bool _busy = false;

  bool get _installed => (widget.installed ?? UplinkRelaySection.installedOnMac)();

  Future<void> _openRelay() async {
    final open = widget.open;
    if (open != null) return open();
    await UplinkRelaySection.openApp();
  }

  Future<void> _link(String url) async => (widget.openLink ?? MacPlatform.openLink)(url);

  Future<void> _move(bool toUplinkRelay) async {
    final host = widget.host;
    if (host is! SharedWithUplinkRelay || _busy) return;
    setState(() => _busy = true);
    try {
      await (host as SharedWithUplinkRelay).runIn(uplinkRelay: toUplinkRelay);
      // Opened after this side has handed over and stopped, so it takes the relay at once.
      if (toUplinkRelay) await _openRelay();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget icon(LucideIcon i) => AppIcon(i, size: 18);
    return ListenableBuilder(
      listenable: widget.host,
      builder: (context, _) {
        final shared = widget.host as SharedWithUplinkRelay;
        final mac = PlatformInfo.isMacOS;
        final installed = mac && _installed;
        final away = shared.handedAway;
        return PaneSection(
          key: const ValueKey('uplink-relay'),
          title: 'Uplink Relay',
          description: mac ? const Tr('Keeps the relay running with Uplink closed, from the menu bar. Same key, folder and choices: your circles notice nothing.') : const Tr('Uplink Relay isn\'t out for this computer yet. On a computer that stays on, run the server program instead.'),
          children: [
            if (mac && away) ...[
              SettingRow(key: const ValueKey('uplink-relay-runs'), icon: icon(Lucide.check), label: 'Uplink Relay runs it', hint: const Tr('It keeps going with Uplink closed.')),
              if (installed) SettingRow(key: const ValueKey('uplink-relay-open'), icon: icon(Lucide.externalLink), label: 'Open Uplink Relay', onPress: () => unawaited(_openRelay())),
              SettingRow(key: const ValueKey('uplink-relay-back'), icon: icon(Lucide.undo2), label: 'Run it in Uplink instead', hint: const Tr('Uplink takes it back at once.'), disabled: _busy, onPress: () => unawaited(_move(false))),
            ] else if (installed)
              SettingRow(key: const ValueKey('uplink-relay-move'), icon: icon(Lucide.arrowRight), label: 'Run it in Uplink Relay', hint: const Tr('Uplink hands it over and Uplink Relay opens in the menu bar.'), disabled: _busy, onPress: () => unawaited(_move(true)))
            else if (mac)
              SettingRow(key: const ValueKey('uplink-relay-download'), icon: icon(Lucide.download), label: 'Download Uplink Relay', hint: const Tr('For a Mac with Apple silicon. Drag it to Applications, then come back here to move the relay to it.'), onPress: () => unawaited(_link(uplinkRelayDownload))),
            SettingRow(key: const ValueKey('uplink-relay-server'), icon: icon(Lucide.globe), label: 'On a server', hint: const Tr('Linux or a Mac with no screen, behind a home router too: the server program, paired from here.'), onPress: () => unawaited(_link(uplinkRelayServerDocs))),
          ],
        );
      },
    );
  }
}
