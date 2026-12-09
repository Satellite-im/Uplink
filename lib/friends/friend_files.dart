import 'dart:io' show File;

import '../analytics/analytics.dart';
import '../files/file_kinds.dart';
import '../files/files_model.dart';
import '../files/files_store.dart';
import '../me/me.dart' show Me;
import '../platform_info.dart';
import '../sms.dart';
import '../voice/hangout.dart' show OutgoingFile;
import 'buddies.dart';
import 'file_card.dart';
import 'friends.dart';

/// Why pictures or files to a friend did not go, in words to show: "… is on another relay …".
class FriendFilesRefused implements Exception {
  const FriendFilesRefused(this.why);
  final String why;
  @override
  String toString() => why;
}

/// Sends the files at [picks] to the friend by username [address] ("@name"), as a conversation with them sends them
/// (lib/ui/thread.dart; lib/friends/file_card.dart): put up sealed in the account's space of files sent to friends, and
/// a card sent that says where they are. One person's chats put together send the same way (lib/inbox/merged_chats.dart).
/// Throws [FriendFilesRefused] with the reason where nothing could go.
Future<void> sendFilesToFriend(String address, List<String> picks) async {
  Analytics.instance.capture(UsageEvent.fileShared, {'chat': 'friend', 'count': picks.length});
  // The files are kept on the box for every one of Uplink's relays (FilesStore, sharedHubFor), so a friend on any of
  // them fetches them there; one on a relay beyond Uplink's would ask their own, which doesn't have them.
  final name = address.startsWith('@') ? address.substring(1).toLowerCase() : address.toLowerCase();
  final friend = Buddies.instance.shownFriends.where((b) => b.state == 'yes' && b.username.toLowerCase() == name).firstOrNull;
  if (friend != null && Buddies.instance.beyond(friend)) throw FriendFilesRefused('${friend.shown} is on another relay. Pictures and files can only be sent to friends on yours for now');
  final mineKey = await Me.instance.mineKey();
  if (mineKey == null) throw const FriendFilesRefused('pictures and files to a friend need an Uplink account on this device');
  final seed = FileCard.seedOf(mineKey);
  final channel = FileCard.channelOf(seed);
  final out = <OutgoingFile>[];
  for (final pick in picks.take(FileCard.mostFiles)) {
    if (pick.startsWith('content:')) {
      final kept = await Sms.instance.keepFile(pick);
      out.add(OutgoingFile(path: kept.path, name: kept.name, size: kept.size, mime: FileKind.mimeOf(kept.name), owned: true));
    } else {
      final cleaned = SpaceFile.cleanName(pick.split(PlatformInfo.pathSeparator).last.split('/').last);
      final name = cleaned.isEmpty ? 'File' : cleaned;
      out.add(OutgoingFile(path: pick, name: name, size: await File(pick).length(), mime: FileKind.mimeOf(name)));
    }
  }
  if (out.isEmpty) throw const FriendFilesRefused('there was nothing to send');
  final files = <SpaceFile>[];
  for (final f in out) {
    files.add(await FilesStore.instance.uploadForChat(channel, f, byName: Me.instance.username ?? '', thumbMost: FileCard.thumbMost(out.length), moved: () {}));
  }
  final card = FileCard(seed: seed, files: files);
  if (!await Friends.instance.sendText(address, card.words)) {
    throw FriendFilesRefused(Friends.instance.lastRefusal ?? 'no connection. A friend by username is reached over the internet, through the relay');
  }
}
