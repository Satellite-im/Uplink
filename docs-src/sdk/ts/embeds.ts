import { Hub, Keys, Space, SpaceChat, checkEmbed, type EmbedInput } from '@satellite-im/uplink-sdk';

const keys = Keys.fromHex(process.env.UPLINK_KEY ?? '');
const space = Space.fromLink(process.env.UPLINK_SPACE ?? '');
const hub = await Hub.connect('wss://satellite.im/hub', keys, 'acme-server');
const chat = await SpaceChat.open(hub, space, 'Acme Desk');

// #region send
await chat.send('New position: long on the retest', {
  embeds: [{
    kind: 'trade',
    title: 'Long BTC-PERP',
    description: 'Entry on the retest of the breakout.',
    link: 'https://trade.example.com/t/42',
    color: '#22aa66',
    fields: [
      { name: 'Entry', value: '64,200' },
      { name: 'Stop', value: '63,100' },
      { name: 'Target', value: '66,500' },
    ],
    actions: [
      { label: 'Open trade', id: 'open' },
      { label: 'Chart', link: 'https://trade.example.com/c/42' },
    ],
    footer: 'Acme Desk',
    data: { trade: 42, symbol: 'BTC-PERP' },
  }],
});
// #endregion

// #region read
chat.on((e) => {
  if (e.type !== 'message') return;
  for (const card of e.message.embeds) {
    if (card.kind === 'trade') console.log('trade', card.data?.trade, card.title, card.actions.map((a) => a.id ?? a.link));
  }
});
// #endregion

// #region check
const card: EmbedInput = { kind: 'trade', title: 'Short ETH', link: 'http://not-https.example' };
try {
  checkEmbed(card);
} catch (e) {
  console.log((e as Error).message); // an embed's link is https:// only…
}
// #endregion
