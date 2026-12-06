import 'dart:io';

/// Uplink Relay as a service (docs/CIRCLE_RELAYS.md, section 9): a systemd unit on Linux, a launchd job on the Mac, each
/// starting `uplink-relay run` with the computer and again if it stops. Per user by default (systemd's user manager,
/// with lingering so it runs with nobody signed in; a LaunchAgent), or for the whole computer ([system]: a system unit
/// or a LaunchDaemon run as [user]).
class RelayService {
  RelayService({required this.exe, required this.args, required this.user, required this.home, this.system = false, bool? mac}) : mac = mac ?? Platform.isMacOS;

  /// The program and what it is given after `run` (the folders, where not the default).
  final String exe;
  final List<String> args;
  final String user, home;
  final bool system;

  /// launchd (the Mac) or systemd (Linux).
  final bool mac;

  static const name = 'uplink-relay', label = 'im.satellite.uplinkrelay';

  static String _quote(String s) => s.contains(RegExp(r'[\s"\\]')) ? '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"' : s;

  /// Where the unit or job goes.
  String get path {
    if (mac) return system ? '/Library/LaunchDaemons/$label.plist' : '$home/Library/LaunchAgents/$label.plist';
    return system ? '/etc/systemd/system/$name.service' : '$home/.config/systemd/user/$name.service';
  }

  String get text => mac ? launchd() : systemd();

  String systemd() => '''
# Uplink Relay (docs/CIRCLE_RELAYS.md, section 9): a circle relay with no screen. It opens no port: it dials out to
# Uplink's relays and serves everything over that link, so it works behind CGNAT. Written by `uplink-relay install`.
[Unit]
Description=Uplink Relay
Wants=network-online.target
After=network-online.target

[Service]
ExecStart=${[exe, 'run', ...args].map(_quote).join(' ')}
Restart=on-failure
RestartSec=5
${system ? 'User=$user\n' : ''}NoNewPrivileges=true

[Install]
WantedBy=${system ? 'multi-user.target' : 'default.target'}
''';

  String launchd() {
    String esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
    final argv = [exe, 'run', ...args].map((a) => '\t\t<string>${esc(a)}</string>').join('\n');
    return '''
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- Uplink Relay (docs/CIRCLE_RELAYS.md, section 9): a circle relay with no screen. It opens no port: it dials out to
     Uplink's relays and serves everything over that link. Written by `uplink-relay install`. -->
<plist version="1.0">
<dict>
\t<key>Label</key>
\t<string>$label</string>
\t<key>ProgramArguments</key>
\t<array>
$argv
\t</array>
${system ? '\t<key>UserName</key>\n\t<string>${esc(user)}</string>\n' : ''}\t<key>RunAtLoad</key>
\t<true/>
\t<key>KeepAlive</key>
\t<true/>
\t<key>StandardOutPath</key>
\t<string>${esc(home)}/Library/Logs/Uplink Relay.log</string>
\t<key>StandardErrorPath</key>
\t<string>${esc(home)}/Library/Logs/Uplink Relay.log</string>
</dict>
</plist>
''';
  }

  /// The commands that start it now and with the computer, once [path] is written.
  List<List<String>> get startCommands {
    if (mac) {
      final domain = system ? 'system' : 'gui/${_uid()}';
      return [
        ['launchctl', 'bootout', domain, path],
        ['launchctl', 'bootstrap', domain, path],
      ];
    }
    final ctl = system ? ['systemctl'] : ['systemctl', '--user'];
    return [
      [...ctl, 'daemon-reload'],
      [...ctl, 'enable', '--now', name],
    ];
  }

  /// The commands that stop it and keep it from starting again, before [path] is deleted.
  List<List<String>> get stopCommands {
    if (mac) return [['launchctl', 'bootout', system ? 'system' : 'gui/${_uid()}', path]];
    final ctl = system ? ['systemctl'] : ['systemctl', '--user'];
    return [
      [...ctl, 'disable', '--now', name],
    ];
  }

  /// What else to do by hand, where anything: a user service on Linux runs with nobody signed in only with lingering.
  String? get note => !mac && !system ? 'So it runs with nobody signed in: loginctl enable-linger $user' : null;

  static String _uid() {
    try {
      return (Process.runSync('id', ['-u']).stdout as String).trim();
    } catch (_) {
      return '501';
    }
  }
}
