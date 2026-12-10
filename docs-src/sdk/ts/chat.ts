import { Hub, Keys, Space, SpaceChat } from '@satellite-im/uplink-sdk';

const keys = Keys.fromHex(process.env.UPLINK_KEY ?? '');
const space = Space.fromLink(process.env.UPLINK_SPACE ?? '');
const hub = await Hub.connect('wss://satellite.im/hub', keys, 'acme-server');

// #region open
const chat = await SpaceChat.open(hub, space, 'Acme');
// #endregion

// #region history
for (const m of chat.messages) console.log(m.name, m.text, new Date(m.at));
// #endregion

// #region events
const stop = chat.on((e) => {
  switch (e.type) {
    case 'message': console.log(`${e.message.name}: ${e.message.text}`); break;
    case 'edited': console.log(`${e.id} now says ${e.text}`); break;
    case 'deleted': console.log(`${e.id} was taken away`); break;
    case 'hello': console.log(`${e.person.name} is here`); break;
    case 'left': console.log(`${e.id} left`); break;
    case 'removed': console.log(e.banned ? 'banned' : 'removed'); break;
    case 'closed': console.log('the connection closed'); break;
  }
});
// #endregion

// #region send
const hi = await chat.send('Hello, everyone');
await chat.send('Hello to you', { replyTo: hi.id });
await chat.send('A thread under it', { thread: hi.id });
// #endregion

// #region edit
chat.edit(hi.id, 'Hello, everyone!');
chat.delete(hi.id);
// #endregion

// #region typing
chat.typing(true);
// #endregion

// #region people
for (const p of chat.people) console.log(p.id, p.name, p.username ?? '');
// #endregion

// #region close
stop();
chat.close();
hub.close();
// #endregion
