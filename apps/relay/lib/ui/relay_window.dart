import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/kit/settings_kit.dart';
import 'package:ghost_messaging/kit/settings_type.dart';
import 'package:ghost_messaging/relay_host/words.dart' show viaWords;
import 'package:ghost_messaging/ui/host_relay.dart' show HostRelayPane;
import 'package:glacier/glacier.dart';

import '../shell/relay_shell.dart';

/// Uplink Relay's window: the app's own theme over [RelayHome].
class RelayApp extends StatelessWidget {
  const RelayApp({super.key, required this.shell, required this.sheet, this.dark = false});

  final RelayShell shell;
  final TokenSheet sheet;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      title: 'Uplink Relay',
      color: const Color(0xFF4F5BD5),
      debugShowCheckedModeBanner: false,
      pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) => PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.ltr,
        child: GlacierTheme(sheet: sheet, attrs: {'platform': 'desktop', 'theme': dark ? 'dark' : 'light'}, child: child!),
      ),
      home: RelayHome(shell: shell),
    );
  }
}

/// The window's one page: where the relay is, what the menu bar does, and the Host Relay wizard and dashboard.
class RelayHome extends StatelessWidget {
  const RelayHome({super.key, required this.shell});

  final RelayShell shell;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: shell,
      builder: (context, _) {
        final t = context.tokens;
        return ColoredBox(
          color: t.color('glacier-bg'),
          child: ListView(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(6), t.space(6), t.space(6), t.space(8)),
            children: [PaneBody(children: [_status(context), ...body(context)])],
          ),
        );
      },
    );
  }

  Widget _icon(LucideIcon i) => AppIcon(i, size: 18);

  Widget _status(BuildContext context) {
    final s = shell.state;
    final id = shell.relayId;
    final t = context.tokens;
    final lines = <String>[
      if (id != null) 'Relay ${id.substring(0, 8)}…',
      if (s == ShellState.running) '${shell.host.connections} connected · ${viaWords(shell.host.viaLink, shell.host.via)}',
      if (s == ShellState.failed && shell.problem != null) shell.problem!,
      if (s == ShellState.inUplink) 'Uplink runs it now. Run it here to keep it going with Uplink closed.',
      if (s == ShellState.nowhere) 'Run it here and it keeps going with Uplink closed, from when the computer starts.',
    ];
    return PaneHero(
      glyph: _icon(Lucide.globe),
      title: 'Uplink Relay',
      status: PaneHeroStatus(shellStateWords(s), pulse: s == ShellState.running || s == ShellState.starting),
      meta: lines.isEmpty ? null : Text(lines.join('\n'), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink'))),
    );
  }

  /// What goes under the status: the relay's controls, then its wizard until it is set up and its dashboard after, each
  /// given [RelayShell.host] (a RelayHosting, as Settings › Host Relay is).
  List<Widget> body(BuildContext context) {
    final s = shell.state;
    final busy = s == ShellState.starting;
    return [
      PaneSection(
        title: 'The relay',
        children: [
          if (s == ShellState.running) SettingRow(key: const ValueKey('pause'), icon: _icon(Lucide.pause), label: 'Pause', hint: const Text('Stops it at once; its circles carry on without it.'), onPress: shell.pause),
          if (s == ShellState.paused || s == ShellState.failed) SettingRow(key: const ValueKey('resume'), icon: _icon(Lucide.play), label: 'Resume', disabled: busy, onPress: shell.resume),
          if (s == ShellState.inUplink || s == ShellState.nowhere)
            SettingRow(key: const ValueKey('move-here'), icon: _icon(Lucide.arrowRight), label: 'Run it here', hint: const Text('Same key and folder: nothing changes for its circles.'), disabled: busy, onPress: shell.moveHere),
          if (shell.here) SettingRow(key: const ValueKey('move-back'), icon: _icon(Lucide.undo2), label: 'Run it in Uplink instead', hint: const Text('Uplink takes it over while it is open with its relay switched on.'), disabled: busy, onPress: shell.moveBack),
          SettingRow(
            key: const ValueKey('autostart'),
            icon: _icon(Lucide.sunrise),
            label: 'Start with this computer',
            control: GlacierSwitch(checked: shell.startsWithComputer, onCheckedChange: shell.setStartsWithComputer, ariaLabel: 'Start with this computer'),
          ),
          if (s == ShellState.running && shell.host.lanUrls.isNotEmpty) SettingRowBox(child: Text('On this network: ${shell.host.lanUrls.join(', ')}', style: pageText(context.tokens, context.tokens.fontSize('sm'), mono: true))),
        ],
      ),
      // Stage 1's wizard until the relay is set up and its dashboard after, as Settings › Host Relay shows them in Uplink,
      // given this window's relay. Its circles are the ones Uplink left named in the relay's folder (circles.json): this
      // window has no account. While Uplink runs it, its dashboard is Uplink's.
      if (shell.here || s == ShellState.nowhere)
        HostRelayPane(key: const ValueKey('host-relay-slot'), host: shell.host, circles: shell.host.notedCircles)
      else
        const PaneSection(
          key: ValueKey('host-relay-slot'),
          title: 'Set up and dashboard',
          description: Text('While Uplink runs it, its set-up and dashboard are in Uplink, under Settings › Host Relay.'),
          children: [],
        ),
    ];
  }
}
