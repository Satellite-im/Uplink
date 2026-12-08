import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/friends/friends.dart';
import 'package:ghost_messaging/standalone/chats.dart';

import 'fake_friends.dart';

/// A device whose conversations are kept by the app's own store, reached as the app reaches it: what the store's
/// calls answer (lib/standalone/standalone.dart), read as lib/friends/friends.dart reads it.
class StorePort extends FakePort {
  StorePort(super.me, List<Buddy> friends) {
    chats = UsernameChats(save: () {}, buddies: () => friends);
  }
  late final UsernameChats chats;

  @override
  Future<int> storeOut(String address, String words, {int? at, String? id, String? state}) async => chats.textOut(address, words, at: at, mid: id, state: state);
  @override
  Future<void> rowState(int id, String state) async => chats.textState(id, state);
  @override
  Future<void> dropRow(int id) async => chats.dropRow(id);
  @override
  Future<int?> storeIn(String address, String words, int at, {bool fresh = true, String? id}) async => chats.textIn(address, words, at, fresh: fresh, mid: id).at;
  @override
  Future<List<Held>> history({int? keptSince, int? keptBefore}) async => Friends.heldIn(chats.historyAnswer(keptSince: keptSince, keptBefore: keptBefore));
  @override
  Future<int> keepHistory(String address, List<PastRow> rows, {int? readAt, List<String?>? ids}) async {
    final j = Friends.rowsOf(rows, ids);
    return chats.keepHistory(address, UsernameChats.pastRows(j), readAt: readAt, ids: UsernameChats.pastIds(j));
  }

  @override
  Future<Map<String, int>?> readMarks() async => chats.readMarks();
  @override
  Future<bool> keepRead(String address, int at) async => chats.readUpTo(address, at);
}

