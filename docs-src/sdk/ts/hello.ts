import { Hub, Keys, Space, SpaceChat } from '@satellite-im/uplink-sdk';

const keys = Keys.generate(); // your platform's key: keep keys.scalarHex somewhere safe
const space = Space.create('Lobby', keys); // a space that key owns
const hub = await Hub.connect('wss://satellite.im/hub', keys, 'lobby-bot');
const chat = await SpaceChat.open(hub, space, 'Lobby');

chat.on((e) => {
  if (e.type === 'message') console.log(`${e.message.name}: ${e.message.text}`);
});
await chat.send('Welcome to the lobby!');
console.log('Anyone can join at', space.link);
