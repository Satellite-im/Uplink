import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ghost_messaging/relay_host/handover.dart';
import 'package:ghost_messaging/relay_host/hosting.dart';
import 'package:ghost_messaging/relay_host/relay_host_io.dart';

import 'places.dart';

/// Where the relay stands, as the window and the menu bar say it.
enum ShellState {
  /// Uplink Relay runs it.
  running,

  /// Starting here, or waiting for Uplink to let it go.
  starting,

  /// Here, paused by the person.
  paused,

  /// Uplink runs it, as the person chose.
  inUplink,

  /// The person chose Uplink, and Uplink isn't running it (closed, or switched off there).
  nowhere,

  /// It couldn't start here: [RelayShell.problem] says why.
  failed,
}

/// Starting with the computer, where this platform can (lib/shell/autostart.dart).
abstract class Autostart {
  Future<bool> enabled();
  Future<void> set(bool on);
}

/// Uplink Relay's relay (docs/CIRCLE_RELAYS.md, section 7): the relay Uplink hosts (lib/relay_host/relay_host_io.dart),
/// with the same key and folder, run here while the person has it here, handed between the two by
/// lib/relay_host/handover.dart. What the window and the menu bar read and do.
///
/// Uplink Relay is not a messaging app: nothing here signs in to the relay, so "this app's relay" (Settings › Routes in
/// Uplink) is never this one, and moving to it is Uplink's to do.
class RelayShell extends ChangeNotifier {
  RelayShell({required this.places, required this.prefs, required this.autostart, RelayHost? host, RelayHandover? handover}) {
    this.handover = handover ?? RelayHandover(folder: () async => places.relay, side: RelaySide.window);
    this.host = host ?? makeWindowHost(prefs, places, this.handover);
    this.host.addListener(_changed);
  }

  final RelayPlaces places;
  final RelayPrefs prefs;
  final Autostart autostart;
  late final RelayHandover handover;
  late final RelayHost host;

  /// The relay as Uplink Relay runs it: its choices and pass phrase in Uplink Relay's own folder, the relay's key and
  /// what it keeps in the folder both use; no Direct yet (lib/net/p2p's node is Uplink's), and nothing of Uplink's own
  /// routes, which it doesn't have.
  static RelayHost makeWindowHost(RelayPrefs prefs, RelayPlaces places, RelayHandover handover) => RelayHost(
        read: prefs.read,
        write: prefs.write,
        secretRead: prefs.secretRead,
        secretKeep: prefs.secretKeep,
        folder: () async => places.relay,
        p2p: () => null,
        phone: false,
        hubUrl: () => '',
        useRelay: (_) async => 'Uplink Relay runs the relay; Uplink is where you choose the relay you use.',
        moveBack: (_) async {},
        forgetHub: (_) {},
        passChanged: () {},
        routesDirect: () => false,
        handover: handover,
      );

  /// Which side runs it now, and which the person chose, as last looked at.
  RelaySide? runner;
  RelaySide home = RelaySide.app;
  bool startsWithComputer = false;
  bool _busy = false;
  Timer? _look;

  /// How often who runs it is looked at again, for what the window says while Uplink has it.
  static const lookEvery = Duration(seconds: 2);

  ShellState get state {
    if (host.state == HostState.up) return ShellState.running;
    if (host.state == HostState.starting || _busy) return ShellState.starting;
    if (host.state == HostState.failed) return ShellState.failed;
    if (home == RelaySide.window) return ShellState.paused;
    return runner == RelaySide.app ? ShellState.inUplink : ShellState.nowhere;
  }

  String? get problem => host.problem;

  /// Whether it is set up here at all: the person has run it here before (its choice kept), or it is home here.
  bool get here => home == RelaySide.window;

  /// The relay's name: known once it has started once, in either program.
  String? get relayId => host.relayId;

  /// Opens: what was chosen read, and the relay started where it is home here and not paused.
  Future<void> start() async {
    await places.close();
    try {
      startsWithComputer = await autostart.enabled();
    } catch (_) {}
    await _lookNow();
    await host.startIfOn();
    _look = Timer.periodic(lookEvery, (_) => unawaited(_lookNow()));
    notifyListeners();
  }

  Future<void> _lookNow() async {
    final h = await handover.home(), r = await handover.runner();
    if (h == home && r == runner) return;
    home = h;
    runner = r;
    notifyListeners();
  }

  void _changed() => notifyListeners();

  /// Runs it here from now on: Uplink, where it runs it, hands it over at its next look.
  Future<void> moveHere() => _doing(() async {
        await handover.setHome(RelaySide.window);
        home = RelaySide.window;
        notifyListeners();
        await host.setOn(true);
      });

  /// Hands it back to Uplink, which starts it at its next look where it is open and has its relay switched on.
  Future<void> moveBack() => _doing(() async {
        await handover.setHome(RelaySide.app);
        home = RelaySide.app;
        await host.lookAtHandover();
      });

  /// Stops it here, the circle carrying on without it, until [resume]; kept across a restart.
  Future<void> pause() => _doing(() => host.setOn(false));

  Future<void> resume() => _doing(() => host.setOn(true));

  Future<void> setStartsWithComputer(bool on) async {
    try {
      await autostart.set(on);
      startsWithComputer = await autostart.enabled();
    } catch (_) {}
    notifyListeners();
  }

  /// Everything stopped and written, before the program ends: the relay's lock let go with it.
  Future<void> stop() async {
    _look?.cancel();
    host.removeListener(_changed);
    await host.shutdown();
    await prefs.flush();
  }

  Future<void> _doing(Future<void> Function() what) async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    try {
      await what();
    } finally {
      _busy = false;
      await _lookNow();
      notifyListeners();
    }
  }
}

/// What a state is called, in the menu bar's first line and at the top of the window.
String shellStateWords(ShellState s) => switch (s) {
      ShellState.running => 'Running',
      ShellState.starting => 'Starting…',
      ShellState.paused => 'Paused',
      ShellState.inUplink => 'Running in Uplink',
      ShellState.nowhere => 'Not running',
      ShellState.failed => 'Couldn\'t start',
    };
