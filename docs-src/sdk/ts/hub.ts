import { Hub, Keys, Space, SpaceChat } from '@satellite-im/uplink-sdk';

const keys = Keys.fromHex(process.env.UPLINK_KEY ?? '');
const space = Space.fromLink(process.env.UPLINK_SPACE ?? '');

// #region connect
const hub = await Hub.connect('wss://satellite.im/hub', keys, 'acme-server');
console.log(hub.id === keys.id); // true: signed in as the key's name
// #endregion

// #region relay
const url = space.relay ? `wss://${space.relay}/hub` : 'wss://satellite.im/hub';
// #endregion

// #region close
hub.close();
// #endregion

// #region stay
async function stay(name: string) {
  for (let wait = 1_000; ; wait = Math.min(wait * 2, 60_000)) {
    try {
      const hub = await Hub.connect(url, keys, 'acme-server');
      const chat = await SpaceChat.open(hub, space, name);
      wait = 1_000;
      await new Promise<void>((closed) => chat.on((e) => e.type === 'closed' && closed()));
    } catch (e) {
      console.error('no relay:', e);
    }
    await new Promise((r) => setTimeout(r, wait));
  }
}
// #endregion

await stay('Acme');
