import 'dart:io';

import 'package:uplink_sdk/uplink_sdk.dart';

Future<void> main() async {
  final keys = Keys.fromHex(Platform.environment['UPLINK_KEY'] ?? '');
  final space = Space.fromLink(Platform.environment['UPLINK_SPACE'] ?? '');
  final hub = await Hub.connect('wss://satellite.im/hub', keys, 'acme-server');
  final chat = await SpaceChat.open(hub, space, 'Acme Desk');

  // #region send
  await chat.send('New position: long on the retest', embeds: [
    const Embed(
      'trade',
      title: 'Long BTC-PERP',
      description: 'Entry on the retest of the breakout.',
      link: 'https://trade.example.com/t/42',
      color: '#22aa66',
      fields: [
        EmbedField('Entry', '64,200'),
        EmbedField('Stop', '63,100'),
        EmbedField('Target', '66,500'),
      ],
      actions: [
        EmbedAction('Open trade', id: 'open'),
        EmbedAction('Chart', link: 'https://trade.example.com/c/42'),
      ],
      footer: 'Acme Desk',
      data: {'trade': 42, 'symbol': 'BTC-PERP'},
    ),
  ]);
  // #endregion

  // #region read
  chat.events.listen((e) {
    if (e is! MessageEvent) return;
    for (final card in e.message.embeds.where((c) => c.kind == 'trade')) {
      print('trade ${card.data?['trade']} ${card.title}');
    }
  });
  // #endregion

  // #region check
  const bad = Embed('trade', title: 'Short ETH', link: 'http://not-https.example');
  try {
    bad.check();
  } on ArgumentError catch (e) {
    print(e.message); // an embed's link is https:// only…
  }
  // #endregion
}
