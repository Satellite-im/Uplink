import { Hub, Keys, Space, SpaceChat } from '@satellite-im/uplink-sdk';

// #region make
// Once, on your own computer: a key for your platform and a space it owns.
const owner = Keys.generate();
const lobby = Space.create('Acme Lobby', owner);
console.log(`UPLINK_KEY=${owner.scalarHex}`); // into your secrets, never into your code
console.log(`UPLINK_SPACE=${lobby.link}`); // into your site, your app, your config
// #endregion

// #region bot
const keys = Keys.fromHex(process.env.UPLINK_KEY!);
const space = Space.fromLink(process.env.UPLINK_SPACE!);
const hub = await Hub.connect('wss://satellite.im/hub', keys, 'lobby-bot');
const chat = await SpaceChat.open(hub, space, 'Acme');

const greeted = new Set<string>(); // everyone there says hello to whoever comes, the bot too
chat.on(async (e) => {
  if (e.type === 'hello' && !greeted.has(e.person.id)) {
    greeted.add(e.person.id);
    await chat.send(`Welcome, ${e.person.name}!`);
  }
  if (e.type === 'message' && e.message.text === '!rules') {
    await chat.send('Be kind. No spam.', { replyTo: e.message.id });
  }
});
// #endregion

// #region bot-admin
// With the owner's key: make the bot's own key an admin, so the owner's can stay offline.
chat.grantAdmin(process.env.BOT_ID!);
// #endregion
