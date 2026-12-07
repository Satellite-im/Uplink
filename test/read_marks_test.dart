// Matt, 2026-12-02: "Please rework the sidebar with recent messages and how messages are marked as read and sorted in
// the sidebar, on some devices read messages that were sent days ago remain on the top among other issues, do deep
// testing on this and get it enterprise ready".
//
// Read was each device's own. A friend's message came to the phone and the computer; read (and answered) on the
// phone, it stayed unread on the computer and stood at the top of its list. Now a conversation has a read mark that
// only moves forward (lib/standalone/chats.dart, ChatThread.readAt), every device of the account is told when it
// moves (Friends.readKind), and a device coming back is told every mark (test/read_sync_test.dart). Here: the marks
// themselves, as the conversations keep them.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/friends/friends.dart' show PastRow;
import 'package:ghost_messaging/standalone/chats.dart';

Buddy friend(String username) => Buddy.fromJson({'u': username, 'i': 'id-$username', 'k': base64Encode(List.filled(65, 4)), 's': 'yes'})!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null));

  final friends = [friend('ben'), friend('amy')];

  /// A device's conversations, with every mark it told the account's other devices in [told].
  ({UsernameChats chats, List<({String address, int at})> told}) device() {
    final told = <({String address, int at})>[];
    return (chats: UsernameChats(save: () {}, buddies: () => friends, onRead: (a, at) => told.add((address: a, at: at))), told: told);
  }

  bool unread(UsernameChats c, String address) => c.conversation(c.threadWith(address))['unread'] == true;

  group('on one device', () {
    test('what a friend writes is unread; read, the mark is its time and the other devices are told once', () {
      final d = device();
      d.chats.textIn('@ben', 'are you coming?', 1000);
      d.chats.textIn('@ben', 'hello?', 2000);
      expect(unread(d.chats, '@ben'), isTrue);
      final t = d.chats.threadWith('@ben');
      d.chats.markRead(t.id);
      expect(unread(d.chats, '@ben'), isFalse);
      expect(t.readAt, 2000);
      expect(d.told, [(address: '@ben', at: 2000)]);
      // Read again with nothing new (the conversation's page asks at every change): nothing is said twice.
      d.chats.markRead(t.id);
      d.chats.markRead(t.id);
      expect(d.told.length, 1);
    });

    test('answered, what came before the answer is read', () {
      final d = device();
      d.chats.textIn('@ben', 'are you coming?', 1000);
      expect(unread(d.chats, '@ben'), isTrue);
      d.chats.textOut('@ben', 'on my way', at: 3000);
      expect(unread(d.chats, '@ben'), isFalse);
      expect(d.chats.threadWith('@ben').readAt, 3000);
    });

    test('open in front of the person, what comes is read as it comes and the other devices are told', () {
      final d = device();
      final t = d.chats.threadWith('@ben');
      d.chats.open = t.id;
      d.chats.textIn('@ben', 'look at this', 5000);
      expect(unread(d.chats, '@ben'), isFalse);
      expect(d.told, [(address: '@ben', at: 5000)]);
      // No longer in front (the conversation's page says so as the app is left): what comes now is unread.
      d.chats.open = -1;
      d.chats.textIn('@ben', 'did you see it?', 6000);
      expect(unread(d.chats, '@ben'), isTrue);
      expect(d.told.length, 1);
    });

    test('a friend whose clock runs behind is still news: what has just come is kept just after what was read', () {
      final d = device();
      d.chats.textOut('@ben', 'ping', at: 10000);
      final t = d.chats.threadWith('@ben');
      expect(t.readAt, 10000);
      // Their phone says it is a minute and a half ago.
      d.chats.textIn('@ben', 'pong', 8500);
      expect(unread(d.chats, '@ben'), isTrue);
      expect(t.rows.map((r) => r.body), ['ping', 'pong'], reason: 'under the message it answers, not over it');
      expect(t.rows.last.at, 10001);
      // The mark that read "ping" comes again from another device (it passes on what moved it, and a device coming
      // back is told every mark): it read nothing of "pong" the first time, and reads nothing of it now.
      expect(d.chats.readUpTo('@ben', 10000), isFalse);
      expect(d.chats.readUpTo('@ben', 9000), isFalse);
      expect(unread(d.chats, '@ben'), isTrue);
      // Read here: the mark moves past it, and the other devices are told a mark that reads it there too.
      d.chats.markRead(t.id);
      expect(unread(d.chats, '@ben'), isFalse);
      expect(t.readAt, 10001);
      expect(d.told, [(address: '@ben', at: 10001)]);
      // The same on the device that was told: its copy of "pong" is kept at the same moment, and the mark reads it.
      final other = device();
      other.chats.textOut('@ben', 'ping', at: 10000);
      other.chats.textIn('@ben', 'pong', 8500);
      expect(unread(other.chats, '@ben'), isTrue);
      expect(other.chats.readUpTo('@ben', 10001), isTrue);
      expect(unread(other.chats, '@ben'), isFalse);
    });

    test('unread is exactly: something from the friend is newer than the mark, whatever came in whatever order', () {
      final rnd = Random(11);
      for (var round = 0; round < 300; round++) {
        final d = device();
        final t = d.chats.threadWith('@ben');
        for (var step = 0; step < 30; step++) {
          final at = 1000 + rnd.nextInt(5000);
          switch (rnd.nextInt(6)) {
            case 0:
              d.chats.textIn('@ben', 'live $step', at);
            case 1:
              d.chats.textIn('@ben', 'copy $step', at, fresh: false);
            case 2:
              d.chats.textOut('@ben', 'mine $step', at: at);
            case 3:
              d.chats.readUpTo('@ben', at);
            case 4:
              d.chats.markRead(t.id);
            case 5:
              d.chats.keepHistory('@ben', [(t: 'past $step', at: at, o: rnd.nextBool())], readAt: rnd.nextBool() ? 1000 + rnd.nextInt(5000) : 0);
          }
          expect(t.unread, t.newestIn > t.readAt, reason: 'round $round step $step: newest from them ${t.newestIn}, read to ${t.readAt}');
        }
      }
    });

    test('a missed call is unread; a call one made is not', () {
      final d = device();
      d.chats.callNote('@amy', 'Missed call', 4000, out: false);
      expect(unread(d.chats, '@amy'), isTrue);
      d.chats.markRead(d.chats.threadWith('@amy').id);
      d.chats.callNote('@amy', 'No answer', 5000, out: true);
      expect(unread(d.chats, '@amy'), isFalse);
    });

    test('a friend whose clock runs ahead does not stand over everything until then', () {
      final d = device();
      final tomorrow = DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch;
      d.chats.textIn('@ben', 'from the future', tomorrow);
      final date = d.chats.conversation(d.chats.threadWith('@ben'))['date'] as int;
      expect(date <= DateTime.now().millisecondsSinceEpoch, isTrue);
      // Kept as it was written all the same: the account's other devices know the message by its time.
      expect(d.chats.threadWith('@ben').rows.single.at, tomorrow);
    });
  });

  group('from another device of the account', () {
    test('a mark moves the one here forward, never back, and reads what it covers', () {
      final d = device();
      d.chats.textIn('@ben', 'one', 1000);
      d.chats.textIn('@ben', 'two', 2000);
      expect(d.chats.readUpTo('@ben', 1000), isTrue);
      expect(unread(d.chats, '@ben'), isTrue, reason: 'the second has not been read anywhere');
      expect(d.chats.readUpTo('@ben', 2000), isTrue);
      expect(unread(d.chats, '@ben'), isFalse);
      // An older mark, late: nothing.
      expect(d.chats.readUpTo('@ben', 1500), isFalse);
      expect(d.chats.threadWith('@ben').readAt, 2000);
      // The same one again: nothing.
      expect(d.chats.readUpTo('@ben', 2000), isFalse);
      // What came from another device is never told back as this device's own reading.
      expect(d.told, isEmpty);
    });

    test('a copy of something the account has read arrives read; one that is newer arrives unread', () {
      final d = device();
      d.chats.readUpTo('@ben', 5000);
      // Passed on by another device, days late: it was read there long ago.
      d.chats.textIn('@ben', 'read on the phone on Monday', 4000, fresh: false);
      expect(unread(d.chats, '@ben'), isFalse);
      d.chats.textIn('@ben', 'and this came after', 6000, fresh: false);
      expect(unread(d.chats, '@ben'), isTrue);
    });

    test('the answer written on another device reads the conversation here', () {
      final d = device();
      d.chats.textIn('@ben', 'are you coming?', 1000);
      expect(unread(d.chats, '@ben'), isTrue);
      // The copy of what was answered on the phone.
      d.chats.textOut('@ben', 'on my way', at: 1500);
      expect(unread(d.chats, '@ben'), isFalse);
    });

    test('a mark for someone who is no friend of this account makes no conversation', () {
      final d = device();
      expect(d.chats.readUpTo('@stranger', 5000), isFalse);
      expect(d.chats.readUpTo('+15551230000', 5000), isFalse);
      expect(d.chats.readUpTo('@ben', 0), isFalse);
      expect(d.chats.threads, isEmpty);
      // A friend with nothing said yet: the mark is kept for when the messages come.
      expect(d.chats.readUpTo('@ben', 5000), isTrue);
      d.chats.textIn('@ben', 'read on the phone', 4000, fresh: false);
      expect(unread(d.chats, '@ben'), isFalse);
      expect(d.chats.sorted().map((t) => t.address), ['@ben']);
    });

    test('marks in any order, any number of times, end at the same one on every device', () {
      final rnd = Random(7);
      for (var round = 0; round < 200; round++) {
        final marks = [for (var i = 0; i < 12; i++) 1000 + rnd.nextInt(9000)];
        final messages = [for (var i = 0; i < 8; i++) 1000 + rnd.nextInt(9000)];
        final ends = <(int, bool)>{};
        for (var deviceNo = 0; deviceNo < 4; deviceNo++) {
          final d = device();
          final work = <void Function()>[
            for (final m in marks) () => d.chats.readUpTo('@ben', m),
            for (final m in marks.take(4)) () => d.chats.readUpTo('@ben', m),
            for (final m in messages) () => d.chats.textIn('@ben', 'm$m', m, fresh: false),
          ]..shuffle(rnd);
          for (final w in work) {
            w();
          }
          // Every mark that was sent has been heard by now: one more hearing of the newest settles what came after it.
          d.chats.readUpTo('@ben', marks.reduce(max));
          ends.add((d.chats.threadWith('@ben').readAt, unread(d.chats, '@ben')));
        }
        expect(ends.length, 1, reason: 'every device ends the same: $ends');
        expect(ends.single.$1, marks.reduce(max));
        expect(ends.single.$2, messages.reduce(max) > marks.reduce(max));
      }
    });
  });

  group('handed over to a device coming back', () {
    test('with marks: what was read there is read here, and what was read nowhere is unread here too', () {
      final d = device();
      final past = <PastRow>[(t: 'read on the phone', at: 1000, o: false), (t: 'my answer there', at: 2000, o: true), (t: 'came after, read nowhere', at: 3000, o: false)];
      expect(d.chats.keepHistory('@ben', past, readAt: 2000), 3);
      expect(unread(d.chats, '@ben'), isTrue);
      expect(d.chats.threadWith('@ben').readAt, 2000);
      // Read there since: its mark comes.
      d.chats.readUpTo('@ben', 3000);
      expect(unread(d.chats, '@ben'), isFalse);

      final e = device();
      expect(e.chats.keepHistory('@amy', [(t: 'all read there', at: 1000, o: false)], readAt: 1000), 1);
      expect(unread(e.chats, '@amy'), isFalse);
    });

    test('never read on the device that hands it over (its mark is 0): unread here too', () {
      final d = device();
      expect(d.chats.keepHistory('@ben', [(t: 'hello?', at: 1000, o: false)], readAt: 0), 1);
      expect(unread(d.chats, '@ben'), isTrue);
      expect(d.chats.threadWith('@ben').readAt, 0);
    });

    test('read here further than the device that hands it over knows: what it hands over is read', () {
      final d = device();
      d.chats.readUpTo('@ben', 5000);
      expect(d.chats.keepHistory('@ben', [(t: 'read on a third device', at: 4000, o: false)], readAt: 1000), 1);
      expect(unread(d.chats, '@ben'), isFalse);
      expect(d.chats.threadWith('@ben').readAt, 5000);
    });

    test('a mark alone, with nothing new: the conversation read on the other device is read here', () {
      final d = device();
      d.chats.textIn('@ben', 'came to both', 1000);
      expect(unread(d.chats, '@ben'), isTrue);
      expect(d.chats.keepHistory('@ben', [(t: 'came to both', at: 1000, o: false)], readAt: 1000), 0);
      expect(unread(d.chats, '@ben'), isFalse);
    });

    test('from a build that says no mark, nothing is made unread and nothing is read, as before', () {
      final d = device();
      expect(d.chats.keepHistory('@ben', [(t: 'old', at: 1000, o: false)]), 1);
      expect(unread(d.chats, '@ben'), isFalse);
      d.chats.textIn('@ben', 'new', 5000);
      expect(d.chats.keepHistory('@ben', [(t: 'older still', at: 500, o: false)]), 1);
      expect(unread(d.chats, '@ben'), isTrue);
    });

    test('open in front of the person as it arrives: read, and the other devices told', () {
      final d = device();
      d.chats.open = d.chats.threadWith('@ben').id;
      d.chats.keepHistory('@ben', [(t: 'while you were away', at: 3000, o: false)], readAt: 1000);
      expect(unread(d.chats, '@ben'), isFalse);
      expect(d.told, [(address: '@ben', at: 3000)]);
    });
  });

  // Matt, 2026-12-07: "all is marked as read but i still see two notifications": two archived conversations with
  // something new in them that nothing had brought back to the list. On a phone a text brings its conversation back
  // (Store.setArchived in Messaging.kt, Store.backFromArchive beside Google Messages); here nothing did.
  group('news brings an archived conversation back', () {
    bool archived(UsernameChats c, String address) => c.conversation(c.threadWith(address))['archived'] == true;

    /// A conversation with [address] that has been read up to 2000 and put in the archive.
    ({UsernameChats chats, List<({String address, int at})> told}) put(String address) {
      final d = device();
      d.chats.textIn(address, 'see you there', 1000);
      d.chats.textOut(address, 'see you', at: 2000);
      d.chats.archive(d.chats.threadWith(address).id, true);
      expect(archived(d.chats, address), isTrue);
      expect(d.chats.sorted().map((t) => t.address), isNot(contains(address)));
      expect(d.chats.sorted(archived: true).map((t) => t.address), contains(address));
      return d;
    }

    test('what the friend writes next: back in the list, unread', () {
      final d = put('@ben');
      d.chats.textIn('@ben', 'running late', 3000);
      expect(archived(d.chats, '@ben'), isFalse);
      expect(unread(d.chats, '@ben'), isTrue);
      expect(d.chats.sorted().map((t) => t.address), contains('@ben'));
      expect(d.chats.sorted(archived: true), isEmpty);
    });

    test('whatever their clock says: what has just come is news', () {
      final d = put('@ben');
      // Stamped before what was read here (their clock runs behind): kept just after it, and news all the same.
      d.chats.textIn('@ben', 'running late', 1500);
      expect(archived(d.chats, '@ben'), isFalse);
      expect(unread(d.chats, '@ben'), isTrue);
    });

    test('a call missed from them: back in the list; a call one made leaves it put away', () {
      final d = put('@ben');
      d.chats.callNote('@ben', 'Called', 2500, out: true);
      expect(archived(d.chats, '@ben'), isTrue);
      d.chats.callNote('@ben', 'Missed call', 3000, out: false);
      expect(archived(d.chats, '@ben'), isFalse);
      expect(unread(d.chats, '@ben'), isTrue);
    });

    test('open in front of the person as it comes: read, and back in the list', () {
      final d = put('@ben');
      d.chats.open = d.chats.threadWith('@ben').id;
      d.chats.textIn('@ben', 'running late', 3000);
      expect(archived(d.chats, '@ben'), isFalse);
      expect(unread(d.chats, '@ben'), isFalse);
    });

    test('a copy of what the account has read already leaves it put away', () {
      final d = put('@ben');
      d.chats.textIn('@ben', 'from last week', 500, fresh: false);
      d.chats.textIn('@ben', 'see you there', 2000, fresh: false);
      expect(archived(d.chats, '@ben'), isTrue);
      expect(unread(d.chats, '@ben'), isFalse);
      // A copy of something newer than anything read is news here too.
      d.chats.textIn('@ben', 'running late', 3000, fresh: false);
      expect(archived(d.chats, '@ben'), isFalse);
      expect(unread(d.chats, '@ben'), isTrue);
    });

    test('what one writes oneself, here or on another device, leaves it put away', () {
      final d = put('@ben');
      d.chats.textOut('@ben', 'on my way');
      d.chats.textOut('@ben', 'nearly there', at: 4000);
      expect(archived(d.chats, '@ben'), isTrue);
    });

    test('handed over by a device coming back: what was read nowhere brings it back, what was read does not', () {
      final read = put('@ben');
      read.chats.keepHistory('@ben', [(t: 'an old one', at: 1500, o: false)], readAt: 2000);
      expect(archived(read.chats, '@ben'), isTrue, reason: 'older than what the account has read');
      read.chats.keepHistory('@ben', [(t: 'running late', at: 3000, o: false)], readAt: 3000);
      expect(archived(read.chats, '@ben'), isTrue, reason: 'read on the device that hands it over');
      expect(unread(read.chats, '@ben'), isFalse);

      final news = put('@amy');
      news.chats.keepHistory('@amy', [(t: 'running late', at: 3000, o: false)], readAt: 2000);
      expect(archived(news.chats, '@amy'), isFalse, reason: 'read nowhere');
      expect(unread(news.chats, '@amy'), isTrue);
    });

    test('a mark from another device moves nothing out of the archive', () {
      final d = put('@ben');
      d.chats.readUpTo('@ben', 5000);
      expect(archived(d.chats, '@ben'), isTrue);
    });

    test('kept: back in the list after the app is opened again', () {
      final d = put('@ben');
      d.chats.textIn('@ben', 'running late', 3000);
      final again = device()..chats.load(jsonDecode(jsonEncode(d.chats.toJson())) as Map);
      expect(archived(again.chats, '@ben'), isFalse);
      expect(unread(again.chats, '@ben'), isTrue);
    });
  });

  group('kept', () {
    test('a mark is written with the conversation and read back', () {
      final d = device();
      d.chats.textIn('@ben', 'one', 1000);
      d.chats.markRead(d.chats.threadWith('@ben').id);
      d.chats.textIn('@amy', 'two', 2000);
      final again = device()..chats.load(jsonDecode(jsonEncode(d.chats.toJson())) as Map);
      expect(again.chats.threadWith('@ben').readAt, 1000);
      expect(unread(again.chats, '@ben'), isFalse);
      expect(unread(again.chats, '@amy'), isTrue);
      expect(again.chats.readMarks(), {'@ben': 1000}, reason: 'one never read has no mark to tell');
    });

    test('what a build from before read marks kept: read conversations are read up to their newest, unread ones stay unread', () {
      final old = {
        'next': 9,
        'threads': [
          {'id': 3, 'a': '@ben', 'm': 100, 'u': false, 'rows': [{'i': 1, 'b': 'hi', 't': 1000, 'o': false, 's': 'received'}, {'i': 2, 'b': 'yo', 't': 2000, 'o': true, 's': 'sent'}]},
          {'id': 5, 'a': '@amy', 'm': 100, 'u': true, 'rows': [{'i': 3, 'b': 'hello?', 't': 3000, 'o': false, 's': 'received'}]},
        ],
      };
      final d = device()..chats.load(old);
      expect(d.chats.threads[3]!.readAt, 2000);
      expect(d.chats.threads[5]!.readAt, 0);
      expect(unread(d.chats, '@amy'), isTrue);
      // A copy of something old that the phone passes on is not news in the conversation that was read.
      d.chats.textIn('@ben', 'from last week', 500, fresh: false);
      expect(unread(d.chats, '@ben'), isFalse);
    });
  });
}
