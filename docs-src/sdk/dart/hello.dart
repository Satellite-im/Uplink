import 'package:uplink_sdk/uplink_sdk.dart';

Future<void> main() async {
  final keys = Keys.generate(); // your platform's key: keep keys.scalarHex somewhere safe
  final space = Space.create('Lobby', keys); // a space that key owns
  final hub = await Hub.connect('wss://satellite.im/hub', keys, 'lobby-bot');
  final chat = await SpaceChat.open(hub, space, 'Lobby');

  chat.events.listen((e) {
    if (e is MessageEvent) print('${e.message.name}: ${e.message.text}');
  });
  await chat.send('Welcome to the lobby!');
  print('Anyone can join at ${space.link}');
}
