import 'dart:io';

import 'package:uplink_sdk/uplink_sdk.dart';

Future<void> main() async {
  final keys = Keys.fromHex(Platform.environment['UPLINK_KEY'] ?? '');
  final space = Space.fromLink(Platform.environment['UPLINK_SPACE'] ?? '');
  final hub = await Hub.connect('wss://satellite.im/hub', keys, 'acme-server');

  // #region open
  final chat = await SpaceChat.open(hub, space, 'Acme');
  // #endregion

  // #region history
  for (final m in chat.messages) {
    print('${m.name} ${m.text} ${DateTime.fromMillisecondsSinceEpoch(m.at)}');
  }
  // #endregion

  // #region events
  final listening = chat.events.listen((e) {
    switch (e) {
      case MessageEvent(:final message):
        print('${message.name}: ${message.text}');
      case EditedEvent(:final id, :final text):
        print('$id now says $text');
      case DeletedEvent(:final id):
        print('$id was taken away');
      case HelloEvent(:final person):
        print('${person.name} is here');
      case LeftEvent(:final id):
        print('$id left');
      case RemovedEvent(:final banned):
        print(banned ? 'banned' : 'removed');
      case ChatClosed():
        print('the connection closed');
      default:
    }
  });
  // #endregion

  // #region send
  final hi = await chat.send('Hello, everyone');
  await chat.send('Hello to you', replyTo: hi.id);
  await chat.send('A thread under it', thread: hi.id);
  // #endregion

  // #region edit
  chat.edit(hi.id, 'Hello, everyone!');
  chat.delete(hi.id);
  // #endregion

  // #region typing
  chat.typing(true);
  // #endregion

  // #region people
  for (final p in chat.people) {
    print('${p.id} ${p.name} ${p.username ?? ''}');
  }
  // #endregion

  // #region close
  await listening.cancel();
  await chat.close();
  await hub.close();
  // #endregion
}
