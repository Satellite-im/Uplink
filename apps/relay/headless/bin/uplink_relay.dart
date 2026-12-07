import 'dart:async';
import 'dart:io';

import 'package:ghost_messaging/relay_host/handover.dart';
import 'package:ghost_messaging/relay_host/manage.dart';
import 'package:qr/qr.dart';
import 'package:uplink_relay_headless/headless_relay.dart';
import 'package:uplink_relay_headless/service.dart';
import 'package:uplink_relay_headless/one_copy.dart';
import 'package:uplink_relay_headless/prefs.dart';

/// `uplink-relay`: Uplink Relay with no window (docs/CIRCLE_RELAYS.md, section 9), for a server with no screen.
/// Made into one file by `dart compile exe apps/relay/bin/uplink_relay.dart -o uplink-relay` (apps/relay/README.md).
const usage = '''
Uplink Relay, headless: a circle relay for a computer with no screen.

  uplink-relay run            run the relay here (what the service runs)
  uplink-relay pair           a new code to pair Uplink on another device with this relay
  uplink-relay managers       the devices paired with it
  uplink-relay unpair <id>    unpair a device (the first 6 or more letters of its id)
  uplink-relay status         whether it runs here, its name and its limits
  uplink-relay take           run it here, where Uplink on this computer ran it
  uplink-relay install        start it with the computer (systemd on Linux, launchd on the Mac)
  uplink-relay uninstall      stop starting it with the computer

  --store <folder>   the folder Uplink keeps everything in (the relay is its relay/ folder)
  --own <folder>     Uplink Relay's own folder (its choices, its one-copy lock)
  --via <address>    the official relay it stays linked to
  --system           install for the whole computer, run as this user (needs root), not only this user
  --print            install: print the unit and the commands, change nothing
''';

Future<void> main(List<String> argv) async {
  final args = _Args(argv);
  final store = args.option('store') ?? Platform.environment['GHOST_DESK_DIR'] ?? defaultStore();
  final own = args.option('own') ?? Platform.environment['UPLINK_RELAY_DIR'] ?? '${Directory(store).parent.path}${Platform.pathSeparator}Uplink Relay';
  final relayDir = Directory('$store${Platform.pathSeparator}relay');
  switch (args.command) {
    case 'run':
      exit(await _run(relayDir, Directory(own), args.option('via')));
    case 'pair':
      final relayName = _name(relayDir);
      if (relayName == null) return _fail('The relay hasn\'t run here yet: start it first (uplink-relay run, or the service).');
      final prefs = await RelayPrefs.open(Directory(own));
      _showPairing(relayName, await PairingSlot(relayDir).open(), via: prefs.read(HeadlessRelay.viaKey).isNotEmpty ? prefs.read(HeadlessRelay.viaKey) : HeadlessRelay.defaultVia);
    case 'managers':
      final all = await ManagersBook(relayDir).all();
      if (all.isEmpty) print('No device is paired. uplink-relay pair makes a code.');
      for (final m in all) {
        print('${m.id}  ${m.name.isEmpty ? '(no name)' : m.name}  since ${m.since.toLocal()}');
      }
    case 'unpair':
      final id = args.rest.isEmpty ? '' : args.rest.first;
      final n = await ManagersBook(relayDir).remove(id);
      print(n == 0 ? 'No paired device\'s id starts with "$id" (give 6 letters or more).' : 'Unpaired.');
    case 'status':
      final h = RelayHandover(folder: () async => relayDir, side: RelaySide.window);
      final runner = await h.runner();
      print('Relay: ${_name(relayDir) ?? '(not run yet)'}');
      print('Folder: ${relayDir.path}');
      print('Runs in: ${runner == null ? 'nothing now' : runner == RelaySide.window ? 'Uplink Relay' : 'Uplink'}; chosen: ${(await h.home()).words}');
      final limits = File('${relayDir.path}${Platform.pathSeparator}limits.json');
      print('Limits: ${limits.existsSync() ? limits.readAsStringSync() : 'none (the small limits Uplink starts with)'}');
      print('Paired devices: ${(await ManagersBook(relayDir).all()).length}');
    case 'take':
      await RelayHandover(folder: () async => relayDir, side: RelaySide.window).setHome(RelaySide.window);
      print('Uplink Relay runs it from now on: Uplink, if it runs it, hands it over within a few seconds.');
    case 'install' || 'uninstall':
      await _install(args, store: store, own: own, remove: args.command == 'uninstall');
    default:
      stdout.write(usage);
      if (args.command != 'help' && args.command.isNotEmpty) exit(64);
  }
}

/// The folder Uplink keeps everything in, as lib/desktop/store.dart's DeskStore.defaultDir makes it.
String defaultStore() {
  final env = Platform.environment;
  if (Platform.isWindows && env['APPDATA'] != null) return '${env['APPDATA']}\\Ghost Messaging';
  return '${env['HOME'] ?? Directory.systemTemp.path}/Library/Application Support/Ghost Messaging';
}

Future<int> _run(Directory relayDir, Directory own, String? via) async {
  await _closeFolder(relayDir.parent);
  await _closeFolder(own);
  final one = OneCopy(own);
  if (!await one.claim()) {
    stderr.writeln('Uplink Relay is already running on this computer (its window, or the service).');
    return 1;
  }
  final prefs = await RelayPrefs.open(own);
  final relay = HeadlessRelay(relayDir: relayDir, prefs: prefs, via: via, log: (l) => print('${DateTime.now().toIso8601String().substring(0, 19)}  $l'));
  await relay.start();
  // Nobody paired yet: a code to pair with, in the log (journalctl -u uplink-relay, or the launchd log).
  final name = relay.relayId;
  if (name != null && (await ManagersBook(relayDir).all()).isEmpty) _showPairing(name, await PairingSlot(relayDir).open(), via: relay.via);
  final done = Completer<void>();
  for (final s in [ProcessSignal.sigint, if (!Platform.isWindows) ProcessSignal.sigterm]) {
    s.watch().listen((_) {
      if (!done.isCompleted) done.complete();
    });
  }
  await done.future;
  print('Stopping.');
  await relay.shutdown();
  await one.release();
  return 0;
}

Future<void> _closeFolder(Directory d) async {
  await d.create(recursive: true);
  if (!Platform.isWindows) await Process.run('/bin/chmod', ['700', d.path]);
}

String? _name(Directory relayDir) {
  final f = File('${relayDir.path}${Platform.pathSeparator}relay-key.json');
  if (!f.existsSync()) return null;
  final m = RegExp(r'"id"\s*:\s*"([0-9a-f]{32})"').firstMatch(f.readAsStringSync());
  return m?.group(1);
}

void _showPairing(String relay, String code, {String via = ''}) {
  final link = RelayPairing.link(relay, code, via: via);
  print('');
  print('To manage this relay from Uplink on another device: Settings › Host Relay › Manage a relay on another device,');
  print('then scan this, or paste the Link line below (or type the Relay and Code lines, with a space between).');
  print('Good for 30 minutes and once; uplink-relay pair makes another.');
  print('');
  print(_qr(link));
  print('  Relay  $relay');
  print('  Code   $code');
  print('  Link   $link');
  print('');
}

/// [text] as a QR code in the terminal: two rows to a line, in half blocks, with a quiet margin.
String _qr(String text) {
  final qr = QrImage(QrCode(payload: QrPayload.fromString(text), errorCorrectLevel: QrErrorCorrectLevel.low));
  final n = qr.moduleCount;
  bool dark(int x, int y) => x >= 0 && y >= 0 && x < n && y < n && qr.isDark(y, x);
  final out = StringBuffer();
  for (var y = -2; y < n + 2; y += 2) {
    out.write('  ');
    for (var x = -2; x < n + 2; x++) {
      final top = dark(x, y), bottom = dark(x, y + 1);
      // Light on dark terminals and dark on light ones alike: the code's dark modules drawn as spaces on a white ground.
      out.write(top && bottom ? ' ' : top ? '▄' : bottom ? '▀' : '█');
    }
    out.writeln();
  }
  return out.toString();
}

Future<void> _install(_Args args, {required String store, required String own, required bool remove}) async {
  final exe = Platform.resolvedExecutable;
  if (!remove && RegExp(r'(^|/)dart(\.exe)?$').hasMatch(exe)) {
    return _fail('Install the compiled program, not dart: dart compile exe apps/relay/bin/uplink_relay.dart -o uplink-relay, then ./uplink-relay install.');
  }
  if (Platform.isWindows) return _fail('On Windows, Uplink Relay\'s window starts with the computer (its "Start with this computer" switch).');
  final env = Platform.environment;
  final service = RelayService(
    exe: exe,
    args: [if (args.option('store') != null) ...['--store', store], if (args.option('own') != null) ...['--own', own], if (args.option('via') != null) ...['--via', args.option('via')!]],
    user: env['USER'] ?? env['LOGNAME'] ?? '',
    home: env['HOME'] ?? '',
    system: args.flag('system'),
  );
  final commands = remove ? service.stopCommands : service.startCommands;
  if (args.flag('print')) {
    if (!remove) {
      print('# ${service.path}');
      print(service.text);
    }
    for (final c in commands) {
      print(c.join(' '));
    }
    if (remove) print('rm ${service.path}');
    return;
  }
  final file = File(service.path);
  if (remove) {
    for (final c in commands) {
      await Process.run(c.first, c.skip(1).toList());
    }
    if (await file.exists()) await file.delete();
    print('Uplink Relay no longer starts with this computer.');
    return;
  }
  try {
    await file.parent.create(recursive: true);
    await file.writeAsString(service.text);
  } on FileSystemException {
    return _fail('Couldn\'t write ${service.path}${service.system ? ': run it with sudo, or leave out --system to install for this user' : ''}.');
  }
  for (final c in commands) {
    final r = await Process.run(c.first, c.skip(1).toList());
    // launchctl bootout of a job not loaded says so and fails: nothing to stop.
    if (r.exitCode != 0 && !c.contains('bootout')) return _fail('${c.join(' ')}: ${'${r.stderr}'.trim()}');
  }
  print('Uplink Relay starts with this computer, and is running (${service.path}).');
  final note = service.note;
  if (note != null) print(note);
  print('Its log: ${Platform.isMacOS ? '~/Library/Logs/Uplink Relay.log' : 'journalctl ${service.system ? '' : '--user '}-u ${RelayService.name}'}; the pairing code is in it.');
}

void _fail(String said) {
  stderr.writeln(said);
  exit(1);
}

class _Args {
  _Args(List<String> argv) {
    for (var i = 0; i < argv.length; i++) {
      final a = argv[i];
      if (a.startsWith('--')) {
        final k = a.substring(2);
        if (const {'system', 'print'}.contains(k)) {
          _flags.add(k);
        } else if (i + 1 < argv.length) {
          _options[k] = argv[++i];
        }
      } else if (command.isEmpty) {
        command = a;
      } else {
        rest.add(a);
      }
    }
  }

  String command = '';
  final rest = <String>[];
  final _options = <String, String>{};
  final _flags = <String>{};

  String? option(String k) => _options[k];
  bool flag(String k) => _flags.contains(k);
}
