import { Hub, Keys, Role, Space, SpaceChat } from '@satellite-im/uplink-sdk';

const keys = Keys.fromHex(process.env.UPLINK_KEY ?? '');
const space = Space.fromLink(process.env.UPLINK_SPACE ?? '');
const hub = await Hub.connect('wss://satellite.im/hub', keys, 'acme-server');
const chat = await SpaceChat.open(hub, space, 'Acme');
const id = process.argv[2] ?? '';
const messageId = process.argv[3] ?? '';

// #region read
const roster = chat.roster;
console.log(roster.roleOf(id).name); // Admin, Moderator, Member, or one of the space's own
console.log(roster.can(id, 'chat')); // may they write?
console.log(roster.version, roster.sig !== null); // signed by the owner or an admin?
// #endregion

// #region roles
chat.setRole(id, 'moderator');
chat.grantAdmin(id); // the owner alone
// #endregion

// #region ban
chat.ban(id); // out now, and kept out
chat.unban(id);
chat.remove(id); // out now; they may come back
chat.mute(id, true); // their microphone, in the space's calls
chat.delete(messageId); // anyone's message, with manageMessages
// #endregion

// #region newcomers
chat.updateRoster((r) => {
  r.roles.push(new Role({ id: 'reader', name: 'Reader', rank: 5, perms: ['speak'] }));
  r.newcomer = 'reader'; // whoever comes reads, and writes once given a role
});
// #endregion

// #region feed
chat.updateRoster((r) => {
  r.roles.push(new Role({ id: 'commenter', name: 'Commenter', rank: 5, perms: ['invite', 'comment'] }));
  r.newcomer = 'commenter'; // whoever comes comments under posts
});
chat.setRole(id, 'member'); // a leader: posts, and comments too
const post = await chat.send('Long BTC into the close.');
await chat.send('Stop under the 4h low.', { thread: post.id }); // a comment, under the post
// #endregion

// #region announce
chat.announceRoster();
// #endregion
