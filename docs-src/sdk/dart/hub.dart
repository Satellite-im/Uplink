import 'dart:io';

import 'package:uplink_sdk/uplink_sdk.dart';

Future<void> main() async {
  final keys = Keys.fromHex(Platform.environment['UPLINK_KEY'] ?? '');
  final space = Space.fromLink(Platform.environment['UPLINK_SPACE'] ?? '');

  // #region connect
  final hub = await Hub.connect('wss://satellite.im/hub', keys, 'acme-server');
  print(hub.id == keys.id); // true: signed in as the key's name
  // #endregion

  // #region relay
  final url = space.relay != null ? 'wss://${space.relay}/hub' : 'wss://satellite.im/hub';
  // #endregion

  // #region close
  await hub.close();
  // #endregion

  await stay(url, keys, space, 'Acme');
}

// #region stay
Future<void> stay(String url, Keys keys, Space space, String name) async {
  var wait = const Duration(seconds: 1);
  while (true) {
    try {
      final hub = await Hub.connect(url, keys, 'acme-server');
      final chat = await SpaceChat.open(hub, space, name);
      wait = const Duration(seconds: 1);
      await chat.events.firstWhere((e) => e is ChatClosed);
    } catch (e) {
      stderr.writeln('no relay: $e');
    }
    await Future<void>.delayed(wait);
    wait = wait * 2 > const Duration(minutes: 1) ? const Duration(minutes: 1) : wait * 2;
  }
}
// #endregion
