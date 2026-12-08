// Matt, 2026-12-07: "often times when i chat on mobile and then switch to desktop a bunch of the messages are missing
// and the sidebar of chats don't match up 1 to 1".
//
// The store's part of it (lib/standalone/chats.dart). A row had no name and nothing said when this device kept it. So
// what another device of the account handed over could be told from what was here only by "the same words, the same
// way, within five seconds": a message the two held at different moments was kept twice (news is kept just after what
// has been read, on the device it came to), and two quick messages that said the same were kept once. A device
// catching up was answered by when a message was written, so one that reached the other device late was never handed
// over. Keeping the same thing again kept it again. And Notes to self were in no handover at all.
//
// Now a row carries its message's own name (ChatRow.mid: the envelope's id, the same on every device) and when this
// device kept it (ChatRow.kept, never the same twice in one store). Here: each of those, as the store keeps them and
// as the calls in front of it answer (lib/standalone/standalone.dart, lib/standalone/overlay.dart).
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/friends/friends.dart' show Friends, PastRow;
import 'package:ghost_messaging/notes_to_self.dart';
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/standalone/chat_notice.dart';
import 'package:ghost_messaging/standalone/chats.dart';
import 'package:ghost_messaging/standalone/overlay.dart';
import 'package:ghost_messaging/standalone/standalone.dart';

/// A friend by username, as Buddies keeps one.
Buddy friend(String username) => Buddy.fromJson({'u': username, 'i': 'id-$username', 'k': base64Encode(List.filled(65, 4)), 's': 'yes'})!;

/// The Android phone's own channel under OverlayCalls: every call it was asked, and Bee as a friend by username.
class _Phone implements SmsCalls {
  final asked = <String>[];

  @override
  Future<T?> invokeMethod<T>(String method, [dynamic arguments]) async {
    asked.add(method);
    return (method == 'buddiesKept' ? jsonEncode(_bee) : null) as T?;
  }
}

const _bee = [
  {'u': 'bee', 'i': 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb', 'k': 'x', 'n': 'Bee', 'b': '', 's': 'yes', 'a': 0},
];

const minute = 60 * 1000;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    for (final c in ['ghost_desktop/system', 'ghost_messaging/sms']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(c), (_) async => null);
    }
  });

  final friends = [friend('ben'), friend('amy')];

  /// A device's conversations, with how many times they were saved; [notes] where it keeps Notes to self.
  ({UsernameChats chats, int Function() saves}) device({bool Function()? notes}) {
    var saves = 0;
    return (chats: UsernameChats(save: () => saves++, buddies: () => friends, notes: notes), saves: () => saves);
  }

  /// A conversation with Ben as a file holds it: [rows] as their JSON.
  Map<String, Object?> kept(List<Map<String, Object?>> rows, {int next = 100}) => {
        'next': next,
        'threads': [
          {'id': 3, 'a': '@ben', 'm': 1, 'u': false, 'ra': 1, 'rows': rows},
        ],
      };

  group('a message kept under its own name is kept once', () {
    test('what one wrote: the row it has is the answer, whenever its copy says it was written', () {
      final c = device().chats;
      final row = c.textOut('@ben', 'on my way', at: 1000, mid: 'e1');
      expect(c.textOut('@ben', 'on my way', at: 1000, mid: 'e1'), row);
      expect(c.textOut('@ben', 'on my way', at: 64000, mid: 'e1'), row, reason: 'a minute off on the device that passes it on');
      final t = c.threadWith('@ben');
      expect(t.rows, hasLength(1));
      // Another name is another message, the same words at the same moment or not.
      expect(c.textOut('@ben', 'on my way', at: 1000, mid: 'e2'), isNot(row));
      // With no name (said by a build from before), each is kept as it always was.
      c.textOut('@ben', 'on my way', at: 1000);
      expect(t.rows.map((r) => r.mid), ['e1', 'e2', null]);
      // A name is a message's within its conversation.
      expect(c.textOut('@amy', 'on my way', at: 1000, mid: 'e1'), isNot(row));
    });

    test('what a friend wrote: kept once, said to be here already, and nothing is unread again', () {
      final told = <int>[];
      final c = UsernameChats(save: () {}, buddies: () => friends, onRead: (_, at) => told.add(at));
      expect(c.textIn('@ben', 'are you there?', 5000, mid: 'f1'), (at: 5000, added: true));
      final t = c.threadWith('@ben');
      expect(t.unread, isTrue);
      c.markRead(t.id);
      // The same envelope again: sent again by the friend's app, then its copy from another device of the account.
      expect(c.textIn('@ben', 'are you there?', 5000, mid: 'f1'), (at: 5000, added: false));
      expect(c.textIn('@ben', 'are you there?', 7000, fresh: false, mid: 'f1'), (at: 5000, added: false));
      expect(t.rows, hasLength(1));
      expect(t.unread, isFalse);
      expect(told, [5000]);
      // Another name is another message.
      expect(c.textIn('@ben', 'are you there?', 6000, mid: 'f2'), (at: 6000, added: true));
      expect(t.unread, isTrue);
    });

    test('news kept just after what was read says the time it is kept at, the first time and every time after', () {
      final c = device().chats;
      c.textOut('@ben', 'ping', at: 10000, mid: 'e1');
      // Their phone says it is a minute and a half ago.
      expect(c.textIn('@ben', 'pong', 8500, mid: 'f1'), (at: 10001, added: true));
      expect(c.textIn('@ben', 'pong', 8500, mid: 'f1'), (at: 10001, added: false));
      expect(c.threadWith('@ben').rows.map((r) => (r.body, r.at)), [('ping', 10000), ('pong', 10001)]);
    });

    test('its copy coming back says only that it went: delivered stays delivered, and one given up on stays so', () {
      final c = device().chats;
      final row = c.textOut('@ben', 'on my way', at: 1000, mid: 'e1');
      c.textState(row, 'delivered');
      // Passed back by another device of the account, which knows only that it went (Friends._mine).
      c.textState(c.textOut('@ben', 'on my way', at: 1000, mid: 'e1'), 'sent');
      expect(c.threadWith('@ben').rows.single.state, 'delivered');
      // What is on its way is said to have gone, and then to have failed: nobody answered for it.
      final other = c.textOut('@ben', 'nearly there', at: 2000, mid: 'e2');
      c.textState(other, 'sent');
      c.textState(other, 'failed');
      c.textState(c.textOut('@ben', 'nearly there', at: 2000, mid: 'e2'), 'sent');
      expect(c.threadWith('@ben').rows.last.state, 'failed', reason: 'still to be tried again: its copy knows no more than this device did');
      // The friend's app saying it has it, however late, is news.
      c.textState(other, 'delivered');
      expect(c.threadWith('@ben').rows.last.state, 'delivered');
    });

    test('a copy of what another device of the account sent starts as gone, and is handed on from then; one here already stays as it stands', () {
      final c = device().chats;
      // Not this device's to send (Friends._mine): never on its way here.
      final copy = c.textOut('@ben', 'from the phone', at: 1000, mid: 'e1', state: 'sent');
      final t = c.threadWith('@ben');
      expect(t.rows.single.state, 'sent');
      expect(c.history().single.ids, ['e1'], reason: 'kept, and handed to a device catching up, at once');
      // The friend's app says it has it; the copy comes again: no "delivered" is taken back.
      c.textState(copy, 'delivered');
      expect(c.textOut('@ben', 'from the phone', at: 1000, mid: 'e1', state: 'sent'), copy);
      expect(t.rows.single.state, 'delivered');
      // One this device is sending itself, whose copy another device passes back meanwhile: still on its way here.
      final own = c.textOut('@ben', 'from here', at: 2000, mid: 'e2');
      expect(c.textOut('@ben', 'from here', at: 2000, mid: 'e2', state: 'sent'), own);
      expect(t.rows.last.state, 'sending');
      expect(c.history().single.ids, ['e1']);
      // One kept with no name that never went here, and went from the other device a moment later: gone, and kept
      // from now.
      final failed = c.textOut('@amy', 'ok', at: 100000);
      c.textState(failed, 'failed');
      expect(c.history().map((h) => h.address), ['@ben']);
      expect(c.textOut('@amy', 'ok', at: 102000, mid: 'e3', state: 'sent'), failed);
      expect(c.threadWith('@amy').rows.single.state, 'sent');
      expect(c.history().map((h) => h.address), ['@ben', '@amy']);
    });

    test('taken back only while it is on its way: a row that was here already stays when what was to be it could not go', () {
      final c = device().chats;
      // Kept by a build from before names, and gone.
      final was = c.textOut('@ben', 'ok', at: 100000);
      c.textState(was, 'sent');
      // The same said again a moment later is that row, as its copy would be, and no route takes it
      // (Friends.sendText takes back the row it was given).
      final again = c.textOut('@ben', 'ok', at: 102000, mid: 'e1');
      expect(again, was);
      c.dropRow(again);
      expect(c.threadWith('@ben').rows.single.state, 'sent', reason: 'the message that went is not taken away');
      // One made for words no route took is taken back, as ever.
      c.dropRow(c.textOut('@ben', 'never left', at: 200000, mid: 'e2'));
      expect(c.threadWith('@ben').rows.map((r) => r.body), ['ok']);
      // And the person takes away what they like, whatever became of it.
      c.deleteRow(was);
      expect(c.threadWith('@ben').rows, isEmpty);
    });

    test('an answer that is here already still reads what came before it', () {
      final c = device().chats;
      // Handed over by a device that says no marks: past messages, nothing read by them.
      expect(c.keepHistory('@ben', [(t: 'are you coming?', at: 1000, o: false), (t: 'on my way', at: 2000, o: true)], ids: ['f1', 'e1']), 2);
      final t = c.threadWith('@ben');
      expect(t.readAt, 0);
      // The answer's copy comes after: nothing is added, and the conversation is read up to the answer as ever.
      c.textOut('@ben', 'on my way', at: 2000, mid: 'e1');
      expect(t.rows, hasLength(2));
      expect(t.readAt, 2000);
    });
  });

  group('a row kept without a name', () {
    test('takes the name of its copy, and is that message from then on', () {
      final d = device();
      final c = d.chats;
      // Kept by a build from before names: one of ours, one of theirs.
      final mine = c.textOut('@ben', 'see you at 8', at: 1700000000000);
      c.textIn('@amy', 'ok', 1000);
      final saved = d.saves();
      expect(c.textOut('@ben', 'see you at 8', at: 1700000000004, mid: 'e1'), mine);
      expect(c.threadWith('@ben').rows.single.mid, 'e1');
      expect(d.saves(), greaterThan(saved), reason: 'the name is kept');
      // Theirs, as another device of the account held it: five minutes on, a millisecond after something this account
      // said (it was news there, kept just after what had been read: the friend's phone had stamped it earlier).
      c.textState(c.textOut('@amy', 'are you coming?', at: 1000 + 5 * minute - 1, mid: 'e9'), 'sent');
      expect(c.textIn('@amy', 'ok', 1000 + 5 * minute, fresh: false, mid: 'f1'), (at: 1000, added: false));
      expect(c.threadWith('@amy').rows.first.mid, 'f1');
      // Named, it is that message alone: the same words under another name are another message.
      expect(c.textOut('@ben', 'see you at 8', at: 1700000000004, mid: 'e2'), isNot(mine));
      expect(c.textIn('@amy', 'ok', 1000, mid: 'f2').added, isTrue);
    });

    test('only one near enough in time: five seconds, and for what a friend wrote ten minutes where the later time is one this app made', () {
      final c = device().chats;
      final first = c.textOut('@ben', 'ok', at: 100000);
      expect(c.textOut('@ben', 'ok', at: 108000, mid: 'e1'), isNot(first), reason: 'eight seconds on: said again');
      // "yes", and "yes" again five minutes on: two messages. Taken for one, the second was kept by no device that had
      // the first (Matt, 2026-12-07: "a bunch of the messages are missing").
      c.textIn('@amy', 'yes', 1000);
      expect(c.textIn('@amy', 'yes', 1000 + 5 * minute, mid: 'f1').added, isTrue);
      expect(c.textIn('@amy', 'yes', 1000 + 4000, fresh: false, mid: 'f0').added, isFalse, reason: 'four seconds: the one message');
      expect(c.threadWith('@amy').rows.map((r) => r.mid), ['f0', 'f1']);
      // Eleven minutes on is another message, even one kept just after what was read.
      c.textIn('@amy', 'no', 2000, fresh: false);
      c.textState(c.textOut('@amy', 'right', at: 2000 + 11 * minute - 1, mid: 'e2'), 'sent');
      expect(c.textIn('@amy', 'no', 2000 + 11 * minute, fresh: false, mid: 'f2').added, isTrue);
    });

    test('the nearest in time is the one, and never one said the other way', () {
      final c = device().chats;
      c.keepHistory('@amy', [(t: 'lol', at: 1000, o: false), (t: 'lol', at: 4 * minute, o: false), (t: 'lol', at: 4 * minute, o: true)]);
      expect(c.textIn('@amy', 'lol', 4 * minute + 2000, fresh: false, mid: 'f1'), (at: 4 * minute, added: false));
      expect(c.threadWith('@amy').rows.map((r) => (r.at, r.out, r.mid)), [(1000, false, null), (4 * minute, false, 'f1'), (4 * minute, true, null)]);
    });

    test('one of ours that never went is on its way again as the message whose name it takes', () {
      final c = device().chats;
      // No route took it, and it is kept as failed with no name (UsernameChats.send).
      final failed = c.textOut('@ben', 'ok', at: 100000);
      c.textState(failed, 'failed');
      final r = c.threadWith('@ben').rows.single;
      // Written again within a moment, and this time a route takes it (Friends.sendText): the one row, and it went.
      expect(c.textOut('@ben', 'ok', at: 102000, mid: 'e1'), failed);
      expect(r.state, 'sending');
      c.textState(failed, 'sent');
      expect((r.state, r.mid), ('sent', 'e1'));
      expect(c.history().single.ids, ['e1'], reason: 'handed over from when it went');
      // Taken back where no route took it either: the words are the caller's to keep as failed again.
      final other = c.textOut('@amy', 'ok', at: 100000);
      c.textState(other, 'failed');
      c.dropRow(c.textOut('@amy', 'ok', at: 102000, mid: 'e2'));
      expect(c.threadWith('@amy').rows, isEmpty);
    });

    test('a line about a call is no message: it takes no name', () {
      final c = device().chats;
      c.callNote('@amy', 'Missed call', 1000, out: false);
      expect(c.textIn('@amy', 'Missed call', 1000, fresh: false, mid: 'f1').added, isTrue);
      expect(c.keepHistory('@amy', [(t: 'Missed call', at: 1000, o: false)]), 0, reason: 'the message, not the line');
      expect(c.threadWith('@amy').rows.map((r) => (r.notice, r.mid)), [('call', null), (null, 'f1')]);
    });
  });

  group('when a row was kept here', () {
    test('is never the same twice, however many are kept at one moment', () {
      final c = device().chats;
      // A thousand rows, far more than the milliseconds it takes to keep them.
      c.keepHistory('@amy', [for (var i = 0; i < 300; i++) (t: 'past $i', at: 1000 + i, o: i.isEven)]);
      for (var i = 0; i < 700; i++) {
        if (i.isEven) {
          c.textIn('@ben', 'in $i', 5000 + i, mid: 'f$i');
        } else {
          c.textOut('@ben', 'out $i', at: 5000 + i, mid: 'e$i');
        }
      }
      // In the order they were kept, which is the order of their ids.
      final rows = [...c.threadWith('@amy').rows, ...c.threadWith('@ben').rows]..sort((a, b) => a.id.compareTo(b.id));
      expect(rows, hasLength(1000));
      for (var i = 1; i < rows.length; i++) {
        expect(rows[i].kept!, greaterThan(rows[i - 1].kept!), reason: 'row $i');
      }
      expect(rows.first.kept!, closeTo(DateTime.now().millisecondsSinceEpoch, minute), reason: 'by this device\'s clock');
    });

    test('goes on from the last one when the app opens again, though the clock has gone back', () {
      final ahead = DateTime.now().millisecondsSinceEpoch + 60 * minute;
      final c = device().chats
        ..load(kept([
          {'i': 1, 'b': 'hi', 't': 1000, 'o': false, 's': 'received', 'm': 'f1', 'k': ahead},
          {'i': 2, 'b': 'from before kept times, said tomorrow', 't': ahead + 24 * 60 * minute, 'o': false, 's': 'received'},
        ]));
      c.textIn('@amy', 'again', 2000, mid: 'f2');
      expect(c.threadWith('@amy').rows.single.kept, ahead + 1, reason: 'a moment past the last one given, not past when anything was written');
      // While the clock has not caught up, each is a moment past the one before: a hundred at once, a hundred moments.
      c.keepHistory('@amy', [for (var i = 0; i < 100; i++) (t: 'past $i', at: 3000 + i, o: false)], ids: [for (var i = 0; i < 100; i++) 'p$i']);
      expect(c.threadWith('@amy').rows.skip(1).map((r) => r.kept), [for (var i = 0; i < 100; i++) ahead + 2 + i]);
      // Nothing is held: by the clock again.
      c.load(const {});
      c.textIn('@amy', 'afresh', 2000, mid: 'f3');
      expect(c.threadWith('@amy').rows.single.kept!, lessThan(ahead));
    });

    test('what one wrote is kept from when it went, so an answer made while it was on its way does not pass it over for good', () {
      final c = device().chats;
      final row = c.textOut('@ben', 'on my way', at: 1000, mid: 'e1');
      final r = c.threadWith('@ben').rows.single;
      final stored = r.kept!;
      expect(c.history(keptSince: stored), isEmpty, reason: 'still on its way: handed to nobody');
      c.textState(row, 'sent');
      final went = r.kept!;
      expect(went, greaterThan(stored));
      // A device that had everything kept up to the answer it was given asks from there on: it is in that.
      expect(c.history(keptSince: stored + 1).single.rows.single.t, 'on my way');
      c.textState(row, 'delivered');
      expect(r.kept, went, reason: 'handed over from when it went; delivered is no new keeping');
    });
  });

  group('what is handed to another device', () {
    // Kept at 100, 200, 300 as written; one from before kept times (written at 250); and one written long ago that
    // reached this device last of all (400).
    final rows = <Map<String, Object?>>[
      {'i': 1, 'b': 'written with no signal', 't': 10, 'o': false, 's': 'received', 'm': 'late', 'k': 400},
      {'i': 2, 'b': 'from before kept times', 't': 250, 'o': true, 's': 'sent'},
      {'i': 3, 'b': 'first', 't': 1000, 'o': false, 's': 'received', 'm': 'a', 'k': 100},
      {'i': 4, 'b': 'second', 't': 2000, 'o': true, 's': 'delivered', 'm': 'b', 'k': 200},
      {'i': 5, 'b': 'third', 't': 3000, 'o': false, 's': 'received', 'm': 'c', 'k': 300},
    ];
    Iterable<String> said(List<({String address, List<PastRow> rows, List<String?> ids, List<int> kept})> h) => h.expand((c) => c.rows).map((r) => r.t);

    test('each message with its own name and when it was kept, oldest written first', () {
      final c = device().chats..load(kept(rows));
      final h = c.history().single;
      expect(h.address, '@ben');
      expect(h.rows, [(t: 'written with no signal', at: 10, o: false), (t: 'from before kept times', at: 250, o: true), (t: 'first', at: 1000, o: false), (t: 'second', at: 2000, o: true), (t: 'third', at: 3000, o: false)]);
      expect(h.ids, ['late', null, 'a', 'b', 'c']);
      expect(h.kept, [400, 250, 100, 200, 300], reason: 'one from before kept times: when it was written');
    });

    test('since a time: what was kept at or after it, whenever it was written', () {
      final c = device().chats..load(kept(rows));
      expect(said(c.history(keptSince: 300)), ['written with no signal', 'third']);
      expect(said(c.history(keptSince: 250)), ['written with no signal', 'from before kept times', 'third']);
      expect(c.history(keptSince: 300).single.kept, [400, 300]);
      expect(c.history(keptSince: 401), isEmpty, reason: 'a conversation with nothing in it is left out');
    });

    test('before a time: what was kept before it, and between the two', () {
      final c = device().chats..load(kept(rows));
      expect(said(c.history(keptBefore: 250)), ['first', 'second']);
      expect(said(c.history(keptSince: 200, keptBefore: 300)), ['from before kept times', 'second'], reason: 'from 200, up to and not 300');
      expect(c.history(keptBefore: 100), isEmpty);
    });

    test('the most is counted after what is left out: the newest written of what was kept in that time', () {
      final c = device().chats..load(kept(rows));
      expect(said(c.history(most: 2)), ['second', 'third']);
      // Three were kept since 250, and the two newest written of those are handed over. Counted first, the most were
      // the conversation's two newest ("second" and "third"), and only "third" of them was kept since.
      expect(said(c.history(most: 2, keptSince: 250)), ['from before kept times', 'third']);
      expect(said(c.history(most: 1, keptSince: 250, keptBefore: 400)), ['third']);
      expect(said(c.history(most: 2, keptBefore: 250)), ['first', 'second']);
      // What came late is handed over where there is room for it, however long ago it was written.
      expect(said(c.history(most: 3, keptSince: 250)), ['written with no signal', 'from before kept times', 'third']);
      expect(c.history(most: 3, keptSince: 250).single.kept, [400, 250, 300]);
    });

    test('a line about a call and a message that never went take no place among the most', () {
      final c = device().chats;
      c.keepHistory('@ben', [(t: 'one', at: 1000, o: false), (t: 'two', at: 2000, o: true), (t: 'three', at: 3000, o: false)]);
      c.callNote('@ben', 'Missed call', 4000, out: false);
      c.textState(c.textOut('@ben', 'never went', at: 5000, mid: 'e1'), 'failed');
      c.textOut('@ben', 'on its way', at: 6000, mid: 'e2');
      expect(said(c.history(most: 2)), ['two', 'three']);
      expect(said(c.history(most: 2, keptSince: 0)), ['two', 'three']);
      expect(c.history(most: 0), isEmpty);
    });

    test('a device catching up is answered with all that was kept in that time; a new device with each conversation\'s newest three hundred', () {
      final c = device().chats;
      // A long conversation of short messages, the oldest written kept last (they came late).
      for (var i = 0; i < 800; i++) {
        c.textIn('@ben', 'line $i', 1000000 - i * 1000, fresh: false, mid: 'f$i');
      }
      expect((c.historyAnswer().single['r'] as List), hasLength(UsernameChats.historyMost));
      final all = c.historyAnswer(keptSince: 0).single['r'] as List;
      expect(all, hasLength(800), reason: 'cut at three hundred by when they were written, five hundred were said to be handed over and were not');
      // Each round of an answer asks for what was kept before the last (Friends._roundOf): none is left out there.
      final kept = [for (final r in all) (r as List)[4] as int]..sort();
      expect(c.historyAnswer(keptSince: 0, keptBefore: kept[500]).single['r'] as List, hasLength(500));
      expect(c.historyAnswer(keptBefore: kept[500]).single['r'] as List, hasLength(500));
    });

    test('only conversations with a friend of the account signed in now, as ever', () {
      final c = device().chats;
      c.textIn('@alice_of_account_a', 'my bank pin is 1234', 1000, mid: 'x1');
      c.textIn('@ben', 'hello', 2000, mid: 'f1');
      expect([for (final h in c.history()) h.address], ['@ben']);
      expect([for (final h in c.history(keptSince: 0)) h.address], ['@ben']);
    });
  });

  group('Notes to self', () {
    test('are handed over where this device keeps them, and by no device that keeps none', () {
      var account = true;
      final c = device(notes: () => account).chats;
      c.textState(c.textOut(notesAddress, 'Buy oat milk', at: 1000, mid: 'n1'), 'delivered');
      c.textIn('@ben', 'hello', 2000, mid: 'f1');
      final h = c.history();
      expect(h.map((x) => x.address), [notesAddress, '@ben']);
      expect(h.first.rows, [(t: 'Buy oat milk', at: 1000, o: true)]);
      expect(h.first.ids, ['n1']);
      expect(c.history(keptSince: h.first.kept.single).map((x) => x.address), [notesAddress, '@ben'], reason: 'in a catching up too');
      // Signed out of the account: the notes stay on the device and go to nobody.
      account = false;
      expect(c.history().map((x) => x.address), ['@ben']);
      // A store told nothing of notes keeps none.
      final plain = device().chats;
      plain.textState(plain.textOut(notesAddress, 'Buy oat milk', at: 1000, mid: 'n1'), 'delivered');
      expect(plain.history(), isEmpty);
    });

    test('are taken from another device where this one keeps them: once, yours, pinned as when first made', () {
      final c = device(notes: () => true).chats;
      final past = <PastRow>[(t: 'Buy oat milk', at: 1000, o: true), (t: 'Door code 4471', at: 2000, o: true)];
      expect(c.keepHistory(notesAddress, past, ids: ['n1', 'n2'], readAt: 2000), 2);
      expect(c.keepHistory(notesAddress, past, ids: ['n1', 'n2'], readAt: 2000), 0);
      final t = c.sorted().single;
      expect(t.address, notesAddress);
      expect(t.rows.map((r) => (r.body, r.out, r.mid)), [('Buy oat milk', true, 'n1'), ('Door code 4471', true, 'n2')]);
      expect(t.pinned, isTrue);
      expect(t.unread, isFalse);
      // The note written here meanwhile, as its copy named it: one note.
      c.textOut(notesAddress, 'Door code 4471', at: 2000, mid: 'n2');
      expect(t.rows, hasLength(2));
    });

    test('are taken by no device that keeps none, and made for nobody else who is no friend', () {
      var account = false;
      final c = device(notes: () => account).chats;
      expect(c.keepHistory(notesAddress, [(t: 'Buy oat milk', at: 1000, o: true)], ids: ['n1']), 0);
      expect(device().chats.keepHistory(notesAddress, [(t: 'Buy oat milk', at: 1000, o: true)]), 0);
      expect(c.keepHistory('@:other', [(t: 'x', at: 1, o: true)]), 0);
      expect(c.threads, isEmpty);
      account = true;
      expect(c.keepHistory('@:other', [(t: 'x', at: 1, o: true)]), 0);
      expect(c.keepHistory(notesAddress, [(t: 'Buy oat milk', at: 1000, o: true)], ids: ['n1']), 1);
    });
  });

  group('what another device hands over is kept once', () {
    test('by its own name, whenever the two devices hold it and though one holds it cut short', () {
      final c = device().chats;
      c.textIn('@ben', 'hello', 1000, mid: 'f1');
      c.textState(c.textOut('@ben', 'hi', at: 2000, mid: 'e1'), 'sent');
      // Hours apart, and one cut to fit its part (Friends.cutNote).
      expect(c.keepHistory('@ben', [(t: 'hello', at: 9000000, o: false), (t: 'h${Friends.cutNote}', at: 2000, o: true)], ids: ['f1', 'e1']), 0);
      expect(c.threadWith('@ben').rows.map((r) => (r.body, r.at)), [('hello', 1000), ('hi', 2000)]);
    });

    test('one cut short to fit its part takes no name, so the whole of it is still kept when its copy comes', () {
      final c = device().chats;
      const cut = 'A very long message${Friends.cutNote}';
      expect(c.keepHistory('@ben', [(t: cut, at: 2000, o: true)], ids: ['e1']), 1);
      expect(c.threadWith('@ben').rows.single.mid, isNull);
      // Handed over again, twice in one answer: the one row, and it takes no name then either.
      expect(c.keepHistory('@ben', [(t: cut, at: 2000, o: true), (t: cut, at: 2000, o: true)], ids: ['e1', 'e1']), 0);
      expect(c.threadWith('@ben').rows.single.mid, isNull);
      // The whole message, as its copy brings it: kept, as it was before messages had names.
      c.textState(c.textOut('@ben', 'A very long message, and all the rest of it', at: 2000, mid: 'e1'), 'sent');
      expect(c.threadWith('@ben').rows.map((r) => r.mid), [null, 'e1']);
      // From then on the cut one, handed over, is the whole one that is here.
      expect(c.keepHistory('@ben', [(t: cut, at: 2000, o: true)], ids: ['e1']), 0);
      expect(c.threadWith('@ben').rows, hasLength(2));
    });

    test('a row without a name takes the name it is handed over with', () {
      final d = device();
      final c = d.chats;
      c.textIn('@ben', 'hello', 1000);
      final saved = d.saves();
      expect(c.keepHistory('@ben', [(t: 'hello', at: 1000, o: false)], ids: ['f1']), 0);
      expect(c.threadWith('@ben').rows.single.mid, 'f1');
      expect(d.saves(), greaterThan(saved), reason: 'the name is kept, though nothing is new');
      // Under that name from then on, whenever another device holds it.
      expect(c.keepHistory('@ben', [(t: 'hello', at: 9000000, o: false)], ids: ['f1']), 0);
    });

    test('what a friend wrote, held apart by two devices, is one message where the later time is one this app made, and two where it is not', () {
      // News is kept just after what has been read, where the friend's phone stamped it earlier: a millisecond after
      // another message of the conversation. The other device holds it eight seconds or five minutes before that.
      for (final apart in [8000, 5 * minute]) {
        // Here as the friend stamped it; handed over as the other device kept it, with what it was kept after.
        final c = device().chats;
        c.keepHistory('@ben', [(t: 'are you there?', at: 100 * minute, o: false)]);
        final later = <PastRow>[(t: 'I am out', at: 100 * minute + apart - 1, o: true), (t: 'are you there?', at: 100 * minute + apart, o: false)];
        expect(c.keepHistory('@ben', later, ids: ['e1', 'f1']), 1, reason: '$apart ms apart: only what was said meanwhile is new');
        expect(c.keepHistory('@ben', later), 0, reason: '$apart ms apart, from a build that says no names');
        expect(c.threadWith('@ben').rows.map((r) => (r.body, r.mid)), [('are you there?', 'f1'), ('I am out', 'e1')]);
        // And the other way: here just after what was read, handed over as the friend stamped it.
        final d = device().chats;
        d.keepHistory('@ben', later);
        expect(d.keepHistory('@ben', [(t: 'are you there?', at: 100 * minute, o: false)], ids: ['f1']), 0, reason: '$apart ms apart, the later one here');
        expect(d.threadWith('@ben').rows.map((r) => r.mid), [null, 'f1']);
      }
      // "ok", and "ok" again five minutes on, with nothing to say either time was made here: two messages. A device
      // that had the first and was handed the second alone kept nothing, and the second was on one device for good.
      final c = device().chats;
      c.keepHistory('@ben', [(t: 'ok', at: 100 * minute, o: false)]);
      expect(c.keepHistory('@ben', [(t: 'ok', at: 105 * minute, o: false)], ids: ['f2']), 1);
      expect(c.keepHistory('@ben', [(t: 'ok', at: 110 * minute, o: false)]), 1, reason: 'from a build that says no names, too');
      // Eleven minutes apart is two, whatever the later time is.
      expect(c.keepHistory('@ben', [(t: 'I am out', at: 121 * minute - 1, o: true), (t: 'ok', at: 121 * minute, o: false)]), 2);
      expect(c.threadWith('@ben').rows.where((r) => r.body == 'ok'), hasLength(4));
    });

    test('one cut short, handed back to the device that holds the whole of it, is kept no second time', () {
      final c = device().chats;
      c.textState(c.textOut('@ben', 'A very long message, and all the rest of it', at: 2000, mid: 'e1'), 'sent');
      c.textIn('@ben', 'Their very long answer, to the end', 3000, mid: 'f1');
      const cut = 'A very long message${Friends.cutNote}', theirs = 'Their very long${Friends.cutNote}';
      // By the device it was handed to, which keeps it under no name, as by a build from before names.
      expect(c.keepHistory('@ben', [(t: cut, at: 2000, o: true), (t: theirs, at: 3000, o: false)]), 0);
      expect(c.threadWith('@ben').rows.map((r) => r.mid), ['e1', 'f1']);
      // Cut somewhere else, the same. Said the other way, or at another time, it is another message.
      expect(c.keepHistory('@ben', [(t: 'A very${Friends.cutNote}', at: 2000, o: true)]), 0);
      expect(c.keepHistory('@ben', [(t: cut, at: 2000, o: false)]), 1);
      expect(c.keepHistory('@ben', [(t: cut, at: 60000, o: true)]), 1);
      expect(c.threadWith('@ben').rows, hasLength(4));
      // Where what is here is itself the shorter cut, the longer one handed over is that message still.
      final d = device().chats;
      expect(d.keepHistory('@amy', [(t: 'A very${Friends.cutNote}', at: 2000, o: true)]), 1);
      expect(d.keepHistory('@amy', [(t: cut, at: 2000, o: true)]), 0);
    });

    test('what one wrote, eight seconds apart, is said twice', () {
      final c = device().chats;
      expect(c.keepHistory('@ben', [(t: 'ok', at: 100000, o: true)]), 1);
      expect(c.keepHistory('@ben', [(t: 'ok', at: 104000, o: true)], ids: ['e1']), 0, reason: 'four seconds: the one message');
      expect(c.keepHistory('@ben', [(t: 'ok', at: 108000, o: true)]), 1);
      expect(c.keepHistory('@ben', [(t: 'ok', at: 108000, o: true)], ids: ['e2']), 0);
      expect(c.threadWith('@ben').rows.map((r) => (r.at, r.mid)), [(100000, 'e1'), (108000, 'e2')]);
    });

    test('two that say the same in one handover are two messages: with one here, exactly one more', () {
      final c = device().chats;
      c.textIn('@ben', 'ok', 1000);
      expect(c.keepHistory('@ben', [(t: 'ok', at: 1000, o: false), (t: 'ok', at: 2000, o: false)]), 1);
      expect(c.threadWith('@ben').rows.map((r) => r.at), [1000, 2000]);
      // With none here: both.
      expect(c.keepHistory('@amy', [(t: 'ok', at: 1000, o: false), (t: 'ok', at: 2000, o: false)]), 2);
      // Handed over again, by name or not, nothing is new.
      expect(c.keepHistory('@ben', [(t: 'ok', at: 1000, o: false), (t: 'ok', at: 2000, o: false)]), 0);
      expect(c.keepHistory('@amy', [(t: 'ok', at: 1000, o: false), (t: 'ok', at: 2000, o: false)], ids: ['f1', 'f2']), 0);
      expect(c.threadWith('@amy').rows.map((r) => r.mid), ['f1', 'f2']);
    });

    test('a row under another name is never the same message', () {
      final c = device().chats;
      c.textIn('@ben', 'ok', 1000, mid: 'f1');
      expect(c.keepHistory('@ben', [(t: 'ok', at: 1000, o: false)], ids: ['f2']), 1);
      expect(c.threadWith('@ben').rows.map((r) => r.mid), ['f1', 'f2']);
      // Handed over with no name (a build from before): one of those here.
      expect(c.keepHistory('@ben', [(t: 'ok', at: 1000, o: false)]), 0);
      expect(c.keepHistory('@ben', [(t: 'ok', at: 1000, o: false), (t: 'ok', at: 1000, o: false)]), 0);
      expect(c.keepHistory('@ben', [(t: 'ok', at: 1000, o: false), (t: 'ok', at: 1000, o: false), (t: 'ok', at: 1000, o: false)]), 1, reason: 'a third there is a third here');
    });

    test('one named in the handover and one not are two rows there, and two here', () {
      final c = device().chats;
      c.textIn('@ben', 'ok', 1000, mid: 'f1');
      expect(c.keepHistory('@ben', [(t: 'ok', at: 1000, o: false), (t: 'ok', at: 1500, o: false)], ids: ['f1', null]), 1);
      expect(c.threadWith('@ben').rows.map((r) => (r.at, r.mid)), [(1000, 'f1'), (1500, null)]);
    });

    test('safe to say again: the same handover twice, a name twice in one, names fewer than rows', () {
      final c = device().chats;
      final past = <PastRow>[for (var i = 0; i < 600; i++) (t: i.isEven ? 'ok' : 'line $i', at: 1000 + i * 20000, o: i % 3 == 0)];
      final ids = [for (var i = 0; i < 600; i++) 'm$i'];
      // More than five hundred at once (Friends.keepSeen): in parts, each again.
      expect(c.keepHistory('@amy', past.sublist(0, 300), ids: ids.sublist(0, 300)), 300);
      expect(c.keepHistory('@amy', past.sublist(300), ids: ids.sublist(300)), 300);
      expect(c.keepHistory('@amy', past.sublist(0, 300), ids: ids.sublist(0, 300)), 0);
      expect(c.keepHistory('@amy', past.sublist(300), ids: ids.sublist(300)), 0);
      expect(c.threadWith('@amy').rows, hasLength(600));
      // A name said twice in one handover is one message.
      expect(c.keepHistory('@ben', [(t: 'hi', at: 1000, o: false), (t: 'hi', at: 1000, o: false)], ids: ['f1', 'f1']), 1);
      // Names fewer than rows, and an empty one: those rows have none.
      expect(c.keepHistory('@ben', [(t: 'a', at: 2000, o: false), (t: 'b', at: 3000, o: false), (t: 'c', at: 4000, o: false)], ids: ['f2', '']), 3);
      expect(c.threadWith('@ben').rows.map((r) => r.mid), ['f1', 'f2', null, null]);
    });

    test('each new row is kept under its name at a moment of its own, in its place by when it was written', () {
      final c = device().chats;
      c.textIn('@ben', 'live', 5000, mid: 'f9');
      expect(c.keepHistory('@ben', [(t: 'first', at: 1000, o: true), (t: 'second', at: 2000, o: false)], ids: ['e1', 'f1']), 2);
      final rows = c.threadWith('@ben').rows;
      expect(rows.map((r) => (r.body, r.mid, r.state)), [('first', 'e1', 'sent'), ('second', 'f1', 'received'), ('live', 'f9', 'received')]);
      expect(rows[2].kept!, lessThan(rows[0].kept!));
      expect(rows[0].kept!, lessThan(rows[1].kept!));
      // So a device catching up from this one is handed them, old as they are.
      expect(c.history(keptSince: rows[0].kept).single.ids, ['e1', 'f1']);
    });

    test('the names in step with the rows, as a call gives them', () {
      const j = [
        ['a', 1, 1, 'e1', 77],
        ['b', 2, 0],
        'junk',
        [3, 4, 5, 'not a row'],
        ['c', 3, 0, ''],
        ['d', 4, true, 9],
        ['e', 5, 1, 'e5'],
      ];
      expect(UsernameChats.pastRows(j), [(t: 'a', at: 1, o: true), (t: 'b', at: 2, o: false), (t: 'c', at: 3, o: false), (t: 'd', at: 4, o: true), (t: 'e', at: 5, o: true)]);
      expect(UsernameChats.pastIds(j), ['e1', null, null, null, 'e5']);
      expect(UsernameChats.pastIds('junk'), isEmpty);
      expect(UsernameChats.pastIds(null), isEmpty);
    });
  });

  group('two devices of one account', () {
    /// What [from] answers a catching up with (netHistory since a time), kept by [to] (netHistoryKeep). Says the
    /// newest kept time in the answer: [to] asks from just past it the next time.
    int? hand(UsernameChats from, UsernameChats to, {required int since}) {
      int? newest;
      final marks = from.readMarks();
      for (final c in from.historyAnswer(keptSince: since)) {
        final rows = c['r'] as List;
        to.keepHistory('${c['a']}', UsernameChats.pastRows(rows), ids: UsernameChats.pastIds(rows), readAt: marks['${c['a']}'] ?? 0);
        for (final r in rows) {
          final k = (r as List)[4] as int;
          if (newest == null || k > newest) newest = k;
        }
      }
      return newest;
    }

    /// Each conversation's messages by name, as [c] holds them.
    Map<String, List<String>> names(UsernameChats c) => {
          for (final t in c.threads.values)
            if (t.rows.isNotEmpty) t.address: [for (final r in t.rows) r.mid!]..sort(),
        };

    test('however what they hold crosses between them, both end with every message, once', () {
      final random = Random(20261207);
      for (var round = 0; round < 25; round++) {
        final devices = [device().chats, device().chats];
        // Where each asks the other from: just past the newest kept time it has been handed, by the other's clock.
        final from = [0, 0];
        void catchUp(int d) {
          final newest = hand(devices[1 - d], devices[d], since: from[d]);
          if (newest != null) from[d] = newest + 1;
        }

        final onTheWay = <(int, int)>[];
        var said = 0;
        for (var step = 0; step < 80; step++) {
          final at = 1000000000 + step * 1000, d = random.nextInt(2), address = random.nextBool() ? '@ben' : '@amy';
          final words = random.nextInt(3) == 0 ? 'ok' : 'message $step';
          switch (random.nextInt(5)) {
            case 0:
              // A friend's message, stamped by a clock that may run behind: news on the device it comes to, and on
              // the other where the relay hands it to both. Its copy reaches the other device, or is lost.
              final mid = 'f${said++}';
              final stamped = at - random.nextInt(3) * 5 * minute;
              final kept = devices[d].textIn(address, words, stamped, mid: mid);
              if (random.nextBool()) devices[1 - d].textIn(address, words, stamped, mid: mid);
              if (random.nextBool()) devices[1 - d].textIn(address, words, kept.at, fresh: false, mid: mid);
            case 1:
              // One of ours, on its way for a while. Its copy reaches the other device, or is lost.
              final mid = 'e${said++}';
              onTheWay.add((d, devices[d].textOut(address, words, at: at, mid: mid)));
              if (random.nextBool()) devices[1 - d].textState(devices[1 - d].textOut(address, words, at: at, mid: mid), 'sent');
            case 2:
              // What was on its way has gone.
              for (final (who, row) in onTheWay) {
                devices[who].textState(row, random.nextBool() ? 'sent' : 'delivered');
              }
              onTheWay.clear();
            case 3:
              catchUp(d);
            case 4:
              devices[d].markRead(devices[d].threadWith(address).id);
          }
        }
        for (final (who, row) in onTheWay) {
          devices[who].textState(row, 'sent');
        }
        // Each asks the other once more, from where it had got to: never from the start.
        catchUp(0);
        catchUp(1);
        final held = names(devices[0]);
        expect(names(devices[1]), held, reason: 'round $round');
        expect(held.values.expand((mids) => mids).toSet(), hasLength(said), reason: 'round $round: every message');
        expect(held.values.expand((mids) => mids), hasLength(said), reason: 'round $round: once');
      }
    });
  });

  group('kept in the file', () {
    test('a name and a kept time are written with the row and read back', () {
      final c = device().chats;
      c.textIn('@ben', 'hello', 1000, mid: 'f1');
      c.textState(c.textOut('@ben', 'hi', at: 2000, mid: 'e1'), 'delivered');
      final written = jsonDecode(jsonEncode(c.toJson())) as Map;
      final rows = ((written['threads'] as List).single as Map)['rows'] as List;
      final was = c.threadWith('@ben').rows;
      expect(rows, [
        {'i': was[0].id, 'b': 'hello', 't': 1000, 'o': false, 's': 'received', 'm': 'f1', 'k': was[0].kept},
        {'i': was[1].id, 'b': 'hi', 't': 2000, 'o': true, 's': 'delivered', 'm': 'e1', 'k': was[1].kept},
      ]);
      final again = device().chats..load(written);
      expect(again.threadWith('@ben').rows.map((r) => (r.body, r.mid, r.kept)), was.map((r) => (r.body, r.mid, r.kept)));
      // Known by name there too.
      expect(again.textIn('@ben', 'hello', 1000, mid: 'f1').added, isFalse);
      expect(again.history().single.kept, [was[0].kept, was[1].kept]);
    });

    test('a file from before has neither: read as it was, written as it was, and its rows kept when they were written', () {
      final old = [
        {'i': 1, 'b': 'hi', 't': 1000, 'o': false, 's': 'received'},
        {'i': 2, 'b': 'yo', 't': 2000, 'o': true, 's': 'sent'},
        {'i': 3, 'b': 'Missed call', 't': 3000, 'o': false, 's': 'received', 'n': 'call'},
      ];
      final c = device().chats..load(kept(old));
      final rows = c.threadWith('@ben').rows;
      expect(rows.map((r) => (r.mid, r.kept)), [(null, null), (null, null), (null, null)]);
      expect(((c.toJson()['threads'] as List).single as Map)['rows'], old, reason: 'nothing a build from before would not know');
      final h = c.history().single;
      expect(h.ids, [null, null]);
      expect(h.kept, [1000, 2000]);
      // What is kept from now on has both, and ids go on from where the file left them.
      c.textIn('@ben', 'new', 4000, mid: 'f1');
      expect(rows.last.mid, 'f1');
      expect(rows.last.kept!, closeTo(DateTime.now().millisecondsSinceEpoch, minute));
      expect(rows.last.id, 100);
    });
  });

  group('the calls', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('chat_rows_sync'));
    tearDown(() => root.deleteSync(recursive: true));

    /// An iPhone of its own named [name] with Bee as a friend, as StandaloneCalls answers the app's calls.
    Future<StandaloneCalls> iphone(String name) async {
      final c = StandaloneCalls(Directory('${root.path}/$name'), keychain: false);
      await c.load();
      await c.invokeMethod('buddiesKeep', {'json': jsonEncode(_bee)});
      addTearDown(c.flushed);
      return c;
    }

    /// [c] answering what Sms asks (lib/sms.dart), until the test ends.
    void answering(SmsCalls c) {
      final before = Sms.calls;
      Sms.calls = c;
      addTearDown(() => Sms.calls = before);
    }

    test('netTextOut and netTextIn keep a message under its name once; netTextIn says when it is kept', () async {
      final c = await iphone('a');
      answering(c);
      final out = await Sms.instance.netTextOut('@bee', 'ping', at: 10000, mid: 'e1');
      expect(await Sms.instance.netTextOut('@bee', 'ping', at: 10000, mid: 'e1'), out);
      // Their clock a minute and a half behind: kept just after what has been read here, and said so.
      expect(await Sms.instance.netTextIn('@bee', 'pong', 8500, mid: 'f1'), 10001);
      expect(await Sms.instance.netTextIn('@bee', 'pong', 8500, mid: 'f1'), 10001);
      expect(await c.invokeMethod('netTextIn', {'address': '@bee', 'body': 'no name', 'at': 20000}), 20000);
      expect(c.chats.threadWith('@bee').rows.map((r) => (r.body, r.at, r.mid)), [('ping', 10000, 'e1'), ('pong', 10001, 'f1'), ('no name', 20000, null)]);
      // netTextDrop takes back a row made for words no route took, never one that had gone.
      await Sms.instance.netTextState(out, 'delivered');
      await Sms.instance.netTextDrop(await Sms.instance.netTextOut('@bee', 'ping', at: 10000, mid: 'e1'));
      await Sms.instance.netTextDrop(await Sms.instance.netTextOut('@bee', 'never left', at: 30000, mid: 'e2'));
      expect(c.chats.threadWith('@bee').rows.map((r) => (r.body, r.state)), [('ping', 'delivered'), ('pong', 'received'), ('no name', 'received')]);
      // A copy of what another device of the account sent starts as gone (`state`); here already, it stays as it is.
      final copy = await Sms.instance.netTextOut('@bee', 'from the phone', at: 40000, mid: 'e3', state: 'sent');
      expect(c.chats.threadWith('@bee').rows.last.state, 'sent');
      await Sms.instance.netTextState(copy, 'delivered');
      expect(await Sms.instance.netTextOut('@bee', 'from the phone', at: 40000, mid: 'e3', state: 'sent'), copy);
      expect(c.chats.threadWith('@bee').rows.last.state, 'delivered');
    });

    test('netHistory answers five to a row, all of it or since and before as it is asked', () async {
      final c = await iphone('a');
      answering(c);
      final out = await Sms.instance.netTextOut('@bee', 'ping', at: 10000, mid: 'e1');
      await Sms.instance.netTextIn('@bee', 'pong', 8500, mid: 'f1');
      await Sms.instance.netTextIn('@bee', 'no name', 20000, fresh: false);
      await Sms.instance.netTextState(out, 'delivered');
      final at = {for (final r in c.chats.threadWith('@bee').rows) r.body: r.kept!};
      final all = await Sms.instance.netHistory();
      expect(all, [
        {
          'a': '@bee',
          'r': [
            ['ping', 10000, 1, 'e1', at['ping']],
            ['pong', 10001, 0, 'f1', at['pong']],
            ['no name', 20000, 0, '', at['no name']],
          ],
        },
      ]);
      // Asked with nothing, as a caller from before asks.
      expect(await c.invokeMethod('netHistory'), all);
      expect(await c.invokeMethod('netHistory', const {}), all);
      // "ping" went last of the three (it is kept from when it went).
      expect(at['pong']!, lessThan(at['no name']!));
      expect(at['no name']!, lessThan(at['ping']!));
      List<Object?> said(List<Map> h) => [for (final x in h) ...[for (final r in x['r'] as List) (r as List)[0]]];
      expect(said(await Sms.instance.netHistory(since: at['no name'])), ['ping', 'no name']);
      expect(said(await Sms.instance.netHistory(before: at['no name'])), ['pong']);
      expect(said(await Sms.instance.netHistory(since: at['no name'], before: at['ping'])), ['no name']);
      expect(await Sms.instance.netHistory(since: at['ping']! + 1), isEmpty);
    });

    test('netHistoryKeep takes each row\'s name with it: what one device answers, another keeps once', () async {
      final a = await iphone('a'), b = await iphone('b');
      answering(a);
      await Sms.instance.netTextIn('@bee', 'hello', 1000, mid: 'f1');
      await Sms.instance.netTextState(await Sms.instance.netTextOut('@bee', 'hi', at: 2000, mid: 'e1'), 'sent');
      await Sms.instance.netTextIn('@bee', 'from before names', 3000, fresh: false);
      final held = await Sms.instance.netHistory();
      final rows = [for (final r in held.single['r'] as List) (r as List).cast<Object>()];
      // Handed back to the device that holds them: nothing is new.
      expect(await Sms.instance.netHistoryKeep('@bee', rows), 0);
      // The other device, which had "hello" as news a minute later and under its name.
      answering(b);
      expect(await Sms.instance.netTextIn('@bee', 'hello', 61000, mid: 'f1'), 61000);
      expect(await Sms.instance.netHistoryKeep('@bee', rows, readAt: 2000), 2);
      expect(await Sms.instance.netHistoryKeep('@bee', rows, readAt: 2000), 0);
      expect(b.chats.threadWith('@bee').rows.map((r) => (r.body, r.at, r.mid)), [('hi', 2000, 'e1'), ('from before names', 3000, null), ('hello', 61000, 'f1')]);
      // Three to a row, as a build from before sends them: kept by their words and times.
      expect(await b.invokeMethod('netHistoryKeep', {'address': '@bee', 'rows': [['hi', 2004, 1], ['a new one', 5000, 0]]}), 1);
    });

    test('on the phone: a friend\'s message is told of when it comes, and not again when it comes again', () async {
      // Said at once: a notification otherwise waits a moment for more to come (ChatNotice.soon).
      ChatNotice.after = Duration.zero;
      addTearDown(ChatNotice.resetTiming);
      final phone = _Phone();
      final calls = OverlayCalls(phone, File('${root.path}/chats.json'));
      await calls.load();
      addTearDown(calls.flushed);
      int told() => phone.asked.where((m) => m == 'notifyChat').length;
      expect(await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'are you up', 'at': 9000, 'mid': 'f1'}), 9000);
      expect(told(), 1);
      // Its copy from another device of the account, and the friend's app sending it again: here already.
      expect(await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'are you up', 'at': 9000, 'mid': 'f1', 'fresh': false}), 9000);
      expect(await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'are you up', 'at': 9400, 'mid': 'f1'}), 9000);
      expect(told(), 1, reason: 'still unread, and the person was told when it came');
      expect(calls.chats.threadWith('@bee').rows, hasLength(1));
      expect(await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'hello?', 'at': 9500, 'mid': 'f2'}), 9500);
      expect(told(), 2);
      // Kept here and handed over from here, five to a row; a number's are the phone's own.
      final out = await calls.invokeMethod<int>('netTextOut', {'address': '@bee', 'body': 'yes', 'at': 9600, 'mid': 'e1'});
      expect(await calls.invokeMethod<int>('netTextOut', {'address': '@bee', 'body': 'yes', 'at': 9600, 'mid': 'e1'}), out);
      await calls.invokeMethod('netTextState', {'id': out, 'state': 'sent'});
      final rows = calls.chats.threadWith('@bee').rows;
      expect(await calls.invokeMethod('netHistory'), [
        {
          'a': '@bee',
          'r': [
            ['are you up', 9000, 0, 'f1', rows[0].kept],
            ['hello?', 9500, 0, 'f2', rows[1].kept],
            ['yes', 9600, 1, 'e1', rows[2].kept],
          ],
        },
      ]);
      expect(await calls.invokeMethod('netHistory', {'since': rows[2].kept}), [
        {
          'a': '@bee',
          'r': [
            ['yes', 9600, 1, 'e1', rows[2].kept],
          ],
        },
      ]);
      expect(await calls.invokeMethod('netHistoryKeep', {'address': '@bee', 'rows': [['are you up', 99000, 0, 'f1'], ['older', 100, 0, 'f0']]}), 1);
      // A copy of what the account's computer sent starts as gone.
      await calls.invokeMethod<int>('netTextOut', {'address': '@bee', 'body': 'from the computer', 'at': 9700, 'mid': 'e2', 'state': 'sent'});
      expect(calls.chats.threadWith('@bee').rows.where((r) => r.mid == 'e2').single.state, 'sent');
      expect(phone.asked, isNot(anyOf(contains('netTextIn'), contains('netTextOut'), contains('netHistory'), contains('netHistoryKeep'))));
      await calls.invokeMethod('netTextIn', {'address': '+15551234567', 'body': 'a text', 'at': 1, 'mid': 'x'});
      expect(phone.asked, contains('netTextIn'));
    });
  });
}
