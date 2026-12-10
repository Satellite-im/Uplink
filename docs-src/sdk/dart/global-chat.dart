import 'dart:io';

import 'package:uplink_sdk/uplink_sdk.dart';

Future<void> main() async {
  // #region make
  // Once, on your own computer: a key for your platform and a space it owns.
  final owner = Keys.generate();
  final lobby = Space.create('Acme Lobby', owner);
  print('UPLINK_KEY=${owner.scalarHex}'); // into your secrets, never into your code
  print('UPLINK_SPACE=${lobby.link}'); // into your site, your app, your config
  // #endregion

  // #region bot
  final keys = Keys.fromHex(Platform.environment['UPLINK_KEY']!);
  final space = Space.fromLink(Platform.environment['UPLINK_SPACE']!);
  final hub = await Hub.connect('wss://satellite.im/hub', keys, 'lobby-bot');
  final chat = await SpaceChat.open(hub, space, 'Acme');

  final greeted = <String>{}; // everyone there says hello to whoever comes, the bot too
  chat.events.listen((e) async {
    if (e is HelloEvent && greeted.add(e.person.id)) {
      await chat.send('Welcome, ${e.person.name}!');
    }
    if (e is MessageEvent && e.message.text == '!rules') {
      await chat.send('Be kind. No spam.', replyTo: e.message.id);
    }
  });
  // #endregion

  // #region bot-admin
  // With the owner's key: make the bot's own key an admin, so the owner's can stay offline.
  chat.grantAdmin(Platform.environment['BOT_ID']!);
  // #endregion
}
