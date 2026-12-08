// GMFB-88, @fluffyvee, Android 0.13.1: "On other platforms people would use either the dms of a alt account or create
// the platform equivalent of a circle to store notes". Notes to self: a conversation with yourself at the top of
// Messages (lib/notes_to_self.dart), kept and copied to the account's other devices, sent to nobody.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/friends.dart';
import 'package:ghost_messaging/notes_to_self.dart';
import 'package:ghost_messaging/standalone/chats.dart';

import 'support/fake_friends.dart';

Future<void> until(bool Function() done) async {
  for (var i = 0; i < 400 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    Friends.historyPace = Duration.zero;
    Friends.sinceSettle = Duration.zero;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
  });

  group('the list', () {
    test('a device with an account has Notes, pinned at the top, empty or not; one without has none', () {
      var account = true;
      final chats = UsernameChats(save: () {}, buddies: () => const [], notes: () => account);
      final shown = chats.sorted();
      expect(shown.map((t) => t.address), [notesAddress]);
      expect(shown.single.pinned, isTrue, reason: 'pinned to the top when first made');
      expect(chats.person(notesAddress)['name'], 'Notes');
      expect(chats.conversation(shown.single)['snippet'], '');
      // Unpinned by the person, it stays unpinned.
      shown.single.pinned = false;
      expect(chats.sorted().single.pinned, isFalse);
      account = false;
      expect(chats.sorted(), isEmpty);
      expect(UsernameChats(save: () {}, buddies: () => const []).sorted(), isEmpty, reason: 'a store told nothing keeps none');
    });

    test('notes are listed by their words, never "You:"', () {
      final chats = UsernameChats(save: () {}, buddies: () => const [], notes: () => true);
      final t = chats.threadWith(notesAddress);
      chats.textOut(notesAddress, 'Buy oat milk', at: 1000);
      expect(chats.conversation(t)['snippet'], 'Buy oat milk');
    });

    test('no username can be the notes\' address', () {
      expect(RegExp(r'^[a-z0-9][a-z0-9._]{2,19}$').hasMatch(notesAddress.substring(1)), isFalse);
      expect(isNotes('@notes'), isFalse);
    });
  });

  test('a note is kept here as yours, goes to nobody, and is on the account\'s other device', () async {
    final phone = FakePort('@matt'), mac = FakePort('@matt'), ben = FakePort('@ben');
    for (final p in [phone, mac]) {
      p.other = ben;
      p.stand('@ben', friend: 'yes');
    }
    ben.other = phone;
    phone.twin = mac;
    mac.twin = phone;
    final onPhone = Friends(phone), onMac = Friends(mac);
    addTearDown(onPhone.shutdown);
    addTearDown(onMac.shutdown);
    await onPhone.start(AppState());
    await onMac.start(AppState()..setFlag('history_done', true));
    final sentBefore = phone.sent.length;

    expect(await onPhone.sendText(notesAddress, 'Buy oat milk'), isTrue);
    expect(phone.rows.values.where((r) => r.address == notesAddress).map((r) => (r.words, r.state)), [('Buy oat milk', 'delivered')]);
    expect(phone.sent.length, sentBefore, reason: 'sent to nobody');
    await until(() => mac.rows.values.any((r) => r.address == notesAddress));
    expect(mac.rows.values.where((r) => r.address == notesAddress).map((r) => r.words), ['Buy oat milk']);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(phone.rows.values.where((r) => r.address == notesAddress), hasLength(1), reason: 'its copy passed back is not kept twice');
  });
}
