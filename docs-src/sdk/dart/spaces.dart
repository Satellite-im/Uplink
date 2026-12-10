import 'dart:io';

import 'package:uplink_sdk/uplink_sdk.dart';

void main() {
  final owner = Keys.fromHex(Platform.environment['UPLINK_KEY'] ?? '');
  final link = Platform.environment['UPLINK_SPACE'] ?? '';

  // #region create
  final space = Space.create('Acme Lobby', owner);
  print(space.link); // https://satellite.im/join/#…: save it, and share it
  // #endregion

  // #region kinds
  final voice = Space.create('Acme Voice', owner).withKind(SpaceKind.voice);
  final ours = Space.create('Acme Lobby', owner).onRelay('relay.acme.example');
  // #endregion

  // #region from-link
  final lobby = Space.fromLink(link);
  print('${lobby.name} ${lobby.kind} ${lobby.relay} ${lobby.ownerId}');
  // #endregion

  print('$voice $ours');
}
