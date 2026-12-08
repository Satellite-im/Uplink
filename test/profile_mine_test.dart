import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/me/own_links.dart';
import 'package:ghost_messaging/me/picture_make.dart';
import 'package:ghost_messaging/net/own_room.dart' show OwnRoom;
import 'package:ghost_messaging/net/packet.dart';

import 'support/vouch_world.dart';

/// Matt, 2026-11-25: "Photos are still not syncing for profile and banner pictures between mobile and desktop on my mac
/// i updated my profile picture and the banner but it didn't sync to my phone". The profile was put in place once, as a
/// device signed in; a change on one device was told to friends and never to the account's others. Now each part
/// changed is told to them (Buddies.profileKind) and taken where it is newer (Me.takeOwn).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Me> device() async {
    final me = Me.forTest();
    await me.start(MemoryMeStore(), ValueNotifier(0), () => null);
    return me;
  }

  Map<String, Object> joined(List<Map<String, Object>> pieces) => {for (final p in pieces) ...p};

  test('a picture, banner and status changed on the Mac are taken on the phone, and an older telling is not', () async {
    final mac = await device(), phone = await device();
    final changed = <String>[];
    mac.ownChanged.listen(changed.add);
    mac.setPicture(const ProfilePicture(sharp: 'c2hhcnA=', small: 'c21hbGw=', full: 'ZnVsbA=='));
    mac.setBanner('YmFubmVy');
    mac.setProfile(displayName: 'Sam', bio: 'hi', status: 'Out walking');
    mac.setOwnLinks([const OwnLink('Site', 'https://example.com')]);
    await pumpEventQueue();
    expect(changed, containsAll(['picture', 'banner', 'words']));

    // The picture goes in two pieces: the small one and the sharp one apart.
    expect(mac.ownPieces('picture'), hasLength(2));
    for (final part in Me.ownParts) {
      expect(phone.takeOwn(part, mac.ownAt(part), joined(mac.ownPieces(part))), isTrue, reason: part);
    }
    expect((phone.picture, phone.pictureSharp), ('c21hbGw=', 'c2hhcnA='));
    expect(phone.pictureOwn, 'c2hhcnA=', reason: 'the larger one stays the Mac\'s own');
    expect(phone.banner, 'YmFubmVy');
    expect((phone.displayName, phone.bio, phone.status), ('Sam', 'hi', 'Out walking'));
    expect(phone.ownLinks.single.address, 'https://example.com');

    // Told again: nothing new.
    expect(phone.takeOwn('picture', mac.ownAt('picture'), joined(mac.ownPieces('picture'))), isFalse);
    // The phone changes its status after: the Mac's older words don't take it back.
    final before = mac.ownAt('words');
    await Future<void>.delayed(const Duration(milliseconds: 2));
    phone.setProfile(status: 'Home');
    expect(phone.ownAt('words'), greaterThan(before));
    expect(phone.takeOwn('words', before, joined(mac.ownPieces('words'))), isFalse);
    expect(phone.status, 'Home');
    // And the picture taken away on the Mac is taken away on the phone.
    mac.setPicture(null);
    expect(mac.ownPieces('picture'), [
      {'p': ''},
    ]);
    expect(phone.takeOwn('picture', mac.ownAt('picture'), joined(mac.ownPieces('picture'))), isTrue);
    expect(phone.pictureOwn, isEmpty);
    expect(phone.picturesPast, contains('c2hhcnA='), reason: 'still there to go back to');
  });

  test('saving the profile page with nothing changed tells nobody', () async {
    final me = await device();
    me.setProfile(displayName: 'Sam', bio: '', status: '');
    final changed = <String>[];
    me.ownChanged.listen(changed.add);
    me.setProfile(displayName: 'Sam', bio: '', status: '');
    me.setBanner(me.banner);
    await pumpEventQueue();
    expect(changed, isEmpty);
  });

  test('what cannot be one is passed over', () async {
    final me = await device();
    expect(me.takeOwn('banner', 5, {'bp': 'not base64!'}), isFalse);
    expect(me.takeOwn('picture', 5, {'p': 42}), isFalse);
    expect(me.takeOwn('nothing', 5, {}), isFalse);
    expect(me.ownAt('banner'), 0);
  });

  group('between devices', () {
    late Me me;
    setUp(() async {
      me = Me.instance;
      await me.start(MemoryMeStore(), ValueNotifier(0), () => null);
    });

    test('pieces from the account\'s own devices are taken once all are here; a friend\'s are not', () async {
      final w = VouchWorld();
      final maya = VouchPort(w, 'maya');
      final phone = _Device(w, 'sam');
      final b = await makeFriends([(maya, phone)]);
      final at = DateTime.now().millisecondsSinceEpoch + 1000;
      Envelope piece(int i, Map<String, Object> body) => Envelope(kind: Buddies.profileKind, body: {'m': 'picture', 't': at, 'i': i, 'of': 2, ...body});

      // A friend sends the kind: not this account's.
      maya.deliver(phone, piece(0, {'p': 'bWF5YQ=='}));
      maya.deliver(phone, piece(1, {'pp': 'bWF5YQ=='}));
      await pumpEventQueue();
      expect(me.picture, isNot('bWF5YQ=='));

      // From the Mac: the first piece alone is held, both are taken.
      phone.deliver(phone, piece(0, {'p': 'c21hbGw='}));
      await pumpEventQueue();
      expect(me.picture, isNot('c21hbGw='));
      phone.deliver(phone, piece(1, {'pp': 'c2hhcnA='}));
      await pumpEventQueue();
      expect((me.picture, me.pictureSharp), ('c21hbGw=', 'c2hhcnA='));
      expect(me.ownAt('picture'), at);
      for (final x in b.values) {
        x.dispose();
      }
    });

    // On a device's first run with the account's own room, what it asked as it started went by the relay alone, before
    // either device had heard of the other, and waited in a mailbox a device on another relay never opens (found as
    // the room was made, 2026-12-07). Asked as the word came, it asked with what it had before the room handed it what
    // was told after the word, and was told all of that again, kept again (found in review, 2026-12-07).
    test('another device of the account saying it is here is asked again, kept, once what the room hands after the word is in; at most once a minute; a friend saying so asks nothing', () async {
      final wait = Buddies.hereWait;
      addTearDown(() => Buddies.hereWait = wait);
      Buddies.hereWait = const Duration(milliseconds: 600);
      final w = VouchWorld();
      final maya = VouchPort(w, 'maya');
      final phone = _Device(w, 'sam');
      final b = await makeFriends([(maya, phone)]);
      await pumpEventQueue();
      phone.mine.clear();
      Envelope here() => Envelope(kind: OwnRoom.helloKind, body: const {'d': 'desk'}, ack: false);
      maya.deliver(phone, here());
      await Future<void>.delayed(Buddies.hereWait + const Duration(milliseconds: 300));
      expect(phone.mine, isEmpty, reason: 'a friend saying so asks nothing');

      // The room hands the phone what it kept, oldest first: the Mac's word that it is here, then a picture told after it.
      final at = DateTime.now().millisecondsSinceEpoch + 1000;
      Envelope piece(int i, Map<String, Object> body) => Envelope(kind: Buddies.profileKind, body: {'m': 'picture', 't': at, 'i': i, 'of': 2, ...body});
      phone.deliver(phone, here());
      phone.deliver(phone, piece(0, {'p': 'c21hbGw='}));
      phone.deliver(phone, piece(1, {'pp': 'c2hhcnA='}));
      // And a vouch list a little later, while the asking waits: it waits on (timed before the asking, so it comes
      // first however slow the machine is).
      late DateTime pushed;
      final later = Completer<void>();
      Timer(Buddies.hereWait ~/ 3, () {
        pushed = DateTime.now();
        phone.deliver(phone, Envelope(kind: Buddies.ownKind, body: const {'v': []}));
        later.complete();
      });
      await pumpEventQueue();
      expect(me.ownAt('picture'), at);
      expect(phone.mine, isEmpty, reason: 'not asked as the word came');
      await later.future;
      for (var i = 0; i < 400 && phone.mine.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(phone.mine, hasLength(2));
      final gave = phone.mine.singleWhere((e) => e.kind == Buddies.ownKind), asked = phone.mine.singleWhere((e) => e.kind == Buddies.profileKind);
      expect(gave.body['q'], 1, reason: 'asked what it gave, and told what this one gave');
      expect((asked.body['q'] as Map)['picture'], at, reason: 'asked with the picture handed after the word, not the one before it');
      expect(phone.toKeep, containsAll([gave.id, asked.id]), reason: 'kept for the Mac where it is away again');
      for (final e in [gave, asked]) {
        expect(phone.sentAt[e.id]!.difference(pushed), greaterThanOrEqualTo(Buddies.hereWait - const Duration(milliseconds: 20)), reason: 'put off by the vouch list');
      }
      // A device coming into the room is handed every word of the others' that they are here, at once: asked once.
      phone.deliver(phone, here());
      await Future<void>.delayed(Buddies.hereWait + const Duration(milliseconds: 300));
      expect(phone.mine, hasLength(2));
      for (final x in b.values) {
        x.dispose();
      }
    });

    test('a device that asks is told the parts it is behind on, and one that is ahead is asked back', () async {
      final w = VouchWorld();
      final maya = VouchPort(w, 'maya');
      final phone = _Device(w, 'sam');
      final b = await makeFriends([(maya, phone)]);
      me.setBanner('YmFubmVy');
      // The phone is told it is behind on the banner only.
      phone.deliver(phone, Envelope(kind: Buddies.profileKind, body: {'q': {'words': me.ownAt('words'), 'picture': me.ownAt('picture') + 99999999, 'banner': 0}}));
      await pumpEventQueue();
      final told = phone.mine.where((e) => e.kind == Buddies.profileKind).map((e) => e.body).toList();
      expect(told.where((t) => t['m'] == 'banner').single['bp'], 'YmFubmVy');
      expect(told.where((t) => t['m'] == 'words'), isEmpty);
      expect(told.where((t) => t['q'] is Map), hasLength(1), reason: 'the asker has a newer picture: asked for it');
      // What it is told is kept for the devices that are away; the asking back goes to those in the room now.
      final sent = phone.mine.where((e) => e.kind == Buddies.profileKind);
      // Asked as the Mac started (no 'k'): it is in the room now, and nothing of it is kept.
      expect([for (final e in sent) (e.body['m'] ?? 'asked', phone.toKeep.contains(e.id))], unorderedEquals([('banner', false), ('asked', false)]));

      for (final x in b.values) {
        x.dispose();
      }
    });

    test('a device asked by one that heard it is here, kept for it, answers kept; asked as the other started, it answers live', () async {
      final w = VouchWorld();
      final maya = VouchPort(w, 'maya');
      final phone = _Device(w, 'sam');
      final b = await makeFriends([(maya, phone)]);
      me.setBanner('YmFubmVy');
      phone.deliver(phone, Envelope(kind: Buddies.profileKind, body: {'q': {'words': me.ownAt('words'), 'picture': me.ownAt('picture'), 'banner': 0}, 'k': 1}));
      phone.deliver(phone, Envelope(kind: Buddies.ownKind, body: const {'v': [], 'q': 1, 'k': 1}));
      await pumpEventQueue();
      final banner = phone.mine.singleWhere((e) => e.body['m'] == 'banner');
      expect(phone.toKeep, contains(banner.id));
      for (final x in b.values) {
        x.dispose();
      }
    });

    test('the asking another device\'s word that it is here calls for waits while the room is still handing over, and is not made for what that device asked first', () async {
      final wait = Buddies.hereWait;
      addTearDown(() => Buddies.hereWait = wait);
      Buddies.hereWait = const Duration(milliseconds: 150);
      final w = VouchWorld();
      final maya = VouchPort(w, 'maya');
      final phone = _Device(w, 'sam');
      final b = await makeFriends([(maya, phone)]);
      await pumpEventQueue();
      phone.mine.clear();
      bool asking(Envelope e) => (e.kind == Buddies.ownKind && e.body['q'] == 1) || (e.kind == Buddies.profileKind && e.body['q'] is Map);
      phone.handingOver = true;
      phone.deliver(phone, Envelope(kind: OwnRoom.helloKind, body: const {'d': 'desk'}, ack: false));
      await Future<void>.delayed(Buddies.hereWait * 4);
      expect(phone.mine.where(asking), isEmpty, reason: 'the room is still handing over');
      // The desk asks what the phone holds of the profile before the phone asks it: only the vouches are asked.
      phone.deliver(phone, Envelope(kind: Buddies.profileKind, body: {'q': {for (final p in Me.ownParts) p: me.ownAt(p)}}));
      phone.handingOver = false;
      for (var i = 0; i < 200 && phone.mine.where(asking).isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(Buddies.hereWait);
      expect([for (final e in phone.mine.where(asking)) e.kind], [Buddies.ownKind]);
      for (final x in b.values) {
        x.dispose();
      }
    });

    test('what the app asks as it starts goes live, not kept; and not where another device\'s word that it is here has it asking already', () async {
      final start = Buddies.startWait, wait = Buddies.hereWait;
      addTearDown(() {
        Buddies.startWait = start;
        Buddies.hereWait = wait;
      });
      Buddies.startWait = const Duration(milliseconds: 200);
      Buddies.hereWait = const Duration(milliseconds: 600);
      bool asking(Envelope e) => (e.kind == Buddies.ownKind && e.body['q'] == 1) || (e.kind == Buddies.profileKind && e.body['q'] is Map);
      final w = VouchWorld();
      final maya = VouchPort(w, 'maya');
      final phone = _Device(w, 'sam');
      final b = await makeFriends([(maya, phone)]);
      for (var i = 0; i < 200 && phone.mine.where(asking).length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final asked = phone.mine.where(asking).toList();
      expect([for (final e in asked) e.kind], unorderedEquals([Buddies.ownKind, Buddies.profileKind]));
      expect(asked.where((e) => phone.toKeep.contains(e.id) || e.body['k'] != null), isEmpty);
      for (final x in b.values) {
        x.dispose();
      }

      // Started again, with another device's word that it is here heard before the asking was due.
      final again = _Device(VouchWorld(), 'sam');
      final c = await makeFriends([(VouchPort(again.world, 'maya'), again)]);
      again.deliver(again, Envelope(kind: OwnRoom.helloKind, body: const {'d': 'desk'}, ack: false));
      for (var i = 0; i < 300 && again.mine.where(asking).length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final kept = again.mine.where(asking).toList();
      expect(kept, hasLength(2), reason: 'asked once, by the word, not again as it started');
      expect(kept.every((e) => again.toKeep.contains(e.id) && e.body['k'] == 1), isTrue);
      for (final x in c.values) {
        x.dispose();
      }
    });
  });
}

/// One device of an account that has others: what it tells them is written down, with whether it was to be kept for
/// the devices that are away ([toKeep], by id) and when it went.
class _Device extends VouchPort implements BuddiesMine {
  _Device(super.world, super.name);
  final mine = <Envelope>[];
  final toKeep = <String>{};
  final sentAt = <String, DateTime>{};

  /// Whether the account's own room is still handing this device what it kept.
  @override
  bool handingOver = false;

  @override
  Future<bool> sendMine(Envelope envelope, {bool keep = true}) async {
    mine.add(envelope);
    sentAt[envelope.id] = DateTime.now();
    if (keep) toKeep.add(envelope.id);
    return true;
  }
}
