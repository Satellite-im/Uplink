import 'dart:io';

import 'package:ghost_messaging/desktop/store.dart' show DeskStore;

export 'package:uplink_relay_headless/prefs.dart';

/// Where Uplink Relay keeps things: the relay's folder, which Uplink uses too, and a folder of its own.
class RelayPlaces {
  RelayPlaces({required this.store, required this.own});

  /// The folder Uplink keeps everything in (DeskStore.defaultDir, or `GHOST_DESK_DIR` as Uplink reads it). The relay's
  /// own folder is `relay/` in it, as RelayHost.defaultFolder makes it in Uplink: one key, one folder, whichever runs it.
  final Directory store;

  /// Uplink Relay's own, beside Uplink's (`Uplink Relay`, or `UPLINK_RELAY_DIR`): its choices, its pass phrase, and the
  /// lock that keeps it to one copy. Nothing in it is Uplink's, so the two never write each other's choices.
  final Directory own;

  Directory get relay => Directory('${store.path}${Platform.pathSeparator}relay');

  factory RelayPlaces.here() {
    final env = Platform.environment;
    final desk = env['GHOST_DESK_DIR'] ?? '';
    final store = desk.isEmpty ? DeskStore.defaultDir() : Directory(desk);
    final mine = env['UPLINK_RELAY_DIR'] ?? '';
    return RelayPlaces(store: store, own: mine.isEmpty ? Directory('${store.parent.path}${Platform.pathSeparator}Uplink Relay') : Directory(mine));
  }

  /// Both folders made and closed to every other account on the computer (as Uplink closes its own) before anything is
  /// written in them: the relay's key is in one, its pass phrase in the other.
  Future<void> close() async {
    await DeskStore(store, keychain: false).closeFolder();
    await DeskStore(own, keychain: false).closeFolder();
  }
}
