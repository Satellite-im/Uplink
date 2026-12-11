import 'dart:io';

import 'package:uplink_sdk/uplink_sdk.dart';

Future<void> main(List<String> args) async {
  final keys = Keys.fromHex(Platform.environment['UPLINK_KEY'] ?? '');
  final space = Space.fromLink(Platform.environment['UPLINK_SPACE'] ?? '');
  final hub = await Hub.connect('wss://satellite.im/hub', keys, 'acme-server');
  final chat = await SpaceChat.open(hub, space, 'Acme');
  final [id, messageId] = args;

  // #region read
  final roster = chat.roster;
  print(roster.roleOf(id).name); // Admin, Moderator, Member, or one of the space's own
  print(roster.can(id, Perm.chat)); // may they write?
  print('${roster.version} ${roster.sig != null}'); // signed by the owner or an admin?
  // #endregion

  // #region roles
  chat.setRole(id, Role.moderator);
  chat.grantAdmin(id); // the owner alone
  // #endregion

  // #region ban
  chat.ban(id); // out now, and kept out
  chat.unban(id);
  chat.remove(id); // out now; they may come back
  chat.mute(id, on: true); // their microphone, in the space's calls
  chat.delete(messageId); // anyone's message, with manageMessages
  // #endregion

  // #region newcomers
  chat.updateRoster((r) {
    r.roles.add(Role(id: 'reader', name: 'Reader', rank: 5, perms: {Perm.speak}));
    r.newcomer = 'reader'; // whoever comes reads, and writes once given a role
  });
  // #endregion

  // #region feed
  chat.updateRoster((r) {
    r.roles.add(Role(id: 'commenter', name: 'Commenter', rank: 5, perms: {Perm.invite, Perm.comment}));
    r.newcomer = 'commenter'; // whoever comes comments under posts
  });
  chat.setRole(id, Role.member); // a leader: posts, and comments too
  final post = await chat.send('Long BTC into the close.');
  await chat.send('Stop under the 4h low.', thread: post.id); // a comment, under the post
  // #endregion

  // #region announce
  chat.announceRoster();
  // #endregion
}
