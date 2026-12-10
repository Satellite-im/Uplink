import { Keys, Space } from '@satellite-im/uplink-sdk';

const owner = Keys.fromHex(process.env.UPLINK_KEY ?? '');
const link = process.env.UPLINK_SPACE ?? '';

// #region create
const space = Space.create('Acme Lobby', owner);
console.log(space.link); // https://satellite.im/join/#…: save it, and share it
// #endregion

// #region kinds
const voice = Space.create('Acme Voice', owner).withKind('voice');
const ours = Space.create('Acme Lobby', owner).onRelay('relay.acme.example');
// #endregion

// #region from-link
const lobby = Space.fromLink(link);
console.log(lobby.name, lobby.kind, lobby.relay, lobby.ownerId);
// #endregion

console.log(voice, ours);
