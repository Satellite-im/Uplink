import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/ui/conversations.dart';
import 'package:ghost_messaging/ui/list_order.dart';

// The list's one order (lib/ui/list_order.dart). Matt, 2026-11-24: "also sort unread messages at the top in the app,
// new messages should come first (before unreads)"; and 2026-11-26: "clicking a message to read it shoots it down the
// list if it's old which is un desirable".
void main() {
  final noon = DateTime(2026, 11, 24, 12);
  Conversation text(int id, int minutesAgo, {bool unread = false, bool muted = false, bool pinned = false}) =>
      Conversation(id: id, date: noon.subtract(Duration(minutes: minutesAgo)), people: const [], snippet: 'text $id', unread: unread, error: false, archived: false, muted: muted, pinned: pinned);
  InboxChat chat(String id, int minutesAgo, {int unread = 0, bool muted = false}) =>
      InboxChat(network: 'telegram', id: id, title: id, date: noon.subtract(Duration(minutes: minutesAgo)), unread: unread, muted: muted);
  List<ListEntry> entries(List<Object> rows) => [for (final r in rows) listEntry(r, pinned: r is Conversation && r.pinned)];
  List<Object> ids(Iterable<ListEntry> rows) => [for (final e in rows) e.row is Conversation ? (e.row as Conversation).id : (e.row as InboxChat).id];
  List<Object> order(List<Object> rows, {Set<String> held = const {}}) => ids(arranged(entries(rows), held: held));

  test('unread conversations come first, the newest of them at the very top, and everything read after', () {
    final rows = <Object>[text(1, 1), text(2, 5, unread: true), chat('a', 9), chat('b', 20, unread: 3), text(3, 40), text(4, 90, unread: true)];
    expect(order(rows), [2, 'b', 4, 1, 'a', 3]);
    // A message that has just come is unread and the newest: it is first of all.
    expect(order([...rows, text(9, 0, unread: true)]).first, 9);
  });

  test('however the rows arrive, they stand in the same order', () {
    final rows = <Object>[text(1, 1), text(2, 5, unread: true), chat('a', 9), chat('b', 20, unread: 3), text(3, 40), text(4, 90, unread: true)];
    expect(order(rows.reversed.toList()), order(rows));
    // Two written in the same minute: by their own names, not by which came first.
    expect(order([text(7, 3), text(8, 3), chat('c', 3)]), order([chat('c', 3), text(8, 3), text(7, 3)]));
  });

  test('nothing unread, or everything unread, is the newest first', () {
    expect(order([chat('a', 9), text(3, 40), text(1, 1)]), [1, 'a', 3]);
    expect(order([text(3, 40, unread: true), text(1, 1, unread: true), chat('a', 9, unread: 1)]), [1, 'a', 3]);
    expect(arranged(const []), isEmpty);
  });

  test('a muted conversation is not brought up for what is said in it', () {
    expect(isUnreadRow(text(1, 1, unread: true)), isTrue);
    expect(isUnreadRow(text(1, 1, unread: true, muted: true)), isFalse);
    expect(isUnreadRow(chat('a', 1, unread: 2, muted: true)), isFalse);
    expect(order([text(1, 1), text(2, 5, unread: true, muted: true), text(3, 9, unread: true)]), [3, 1, 2]);
  });

  test('the pinned head the list, unread first among themselves as among the rest', () {
    final rows = <Object>[text(1, 1), text(2, 5, unread: true), text(3, 30, pinned: true), text(4, 600, pinned: true, unread: true)];
    expect(order(rows), [4, 3, 2, 1]);
  });

  group('a conversation read here stays where it is; read anywhere else, it goes to its place', () {
    // An old unread text stands at the top, over newer ones that are read.
    List<Object> rows({bool read = false, int minutesAgo = 9000}) => [text(1, 1), text(2, 5, unread: true), text(3, 40), text(4, minutesAgo, unread: !read)];
    final t0 = DateTime(2026, 12, 2, 9);
    DateTime after(Duration d) => t0.add(d);

    test('pressed and read, it keeps its place; looked away from, it goes to where its date puts it', () {
      final hold = ListHold();
      var e = entries(rows());
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 4, 1, 3]);
      // Pressed (the list says so), then read: nothing moves.
      hold.readHere('t:4', t0);
      e = entries(rows(read: true));
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 4, 1, 3]);
      expect(hold.held, {'t:4'});
      // Drawn again and again (a summary arriving, a call starting): still nothing.
      e = entries(rows(read: true));
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(seconds: 20))))), [2, 4, 1, 3]);
      // The window left: it is put straight.
      expect(hold.settle(), isTrue);
      e = entries(rows(read: true));
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(seconds: 21))))), [2, 1, 3, 4]);
      expect(hold.settle(), isFalse, reason: 'nothing held, nothing to draw again');
    });

    // Matt, 2026-12-07: "new messages from users in uplink are not getting sorted above old messages from other
    // platforms". The conversation open beside the list takes a message and is read as it comes, so it was not brought
    // up: a row held from an hour before stood over it for as long as the pointer stayed on the list.
    test('while a row is held, one that takes a message without being brought up goes above it', () {
      final hold = ListHold();
      // 1 is the conversation open beside the list; 4 an old unread chat.
      List<Object> rowsAt(int newest) => [text(1, newest), text(2, 5, unread: true), text(3, 40), chat('a', 9000, unread: 0)];
      var e = entries([text(1, 30), text(2, 5, unread: true), text(3, 40), chat('a', 9000, unread: 1)]);
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 'a', 1, 3]);
      hold.readHere('n:telegram:a', t0);
      e = entries(rowsAt(30));
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 'a', 1, 3], reason: 'read here: held');
      // A message comes in 1, read at once (it is open): it goes over the held row, by its date.
      e = entries(rowsAt(0));
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(seconds: 5))))), [1, 2, 'a', 3]);
      // Drawn again with nothing new: it stays up while the hold lasts.
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(seconds: 6))))), [1, 2, 'a', 3]);
      // The hold ends: everything by its date.
      hold.settle();
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(seconds: 7))))), [2, 1, 3, 'a']);
    });

    // Matt, 2026-12-02: "on some devices read messages that were sent days ago remain on the top". Every row that
    // went from unread to read was held, whoever read it, for as long as the app was in front.
    test('read on another device with this list in front, it goes straight to its place', () {
      final hold = ListHold();
      var e = entries(rows());
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 4, 1, 3]);
      // Nothing was done to it here: the phone read it.
      e = entries(rows(read: true));
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(seconds: 5))))), [2, 1, 3, 4]);
      expect(hold.held, isEmpty);
      expect(hold.due, isNull);
    });

    test('a hold ends by itself once the list has been left alone, and a touch keeps it', () {
      final hold = ListHold(keepFor: const Duration(minutes: 2));
      var e = entries(rows());
      hold.follow(e, t0);
      hold.readHere('t:4', t0);
      e = entries(rows(read: true));
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 4, 1, 3]);
      expect(hold.due, after(const Duration(minutes: 2)));
      // Still being used a minute on: held for two minutes from then.
      hold.touch(after(const Duration(minutes: 1)));
      expect(hold.due, after(const Duration(minutes: 3)));
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(minutes: 2, seconds: 59))))), [2, 4, 1, 3]);
      // Left alone: at the moment it is due, everything held goes to its place, and nothing is due any more.
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(minutes: 3))))), [2, 1, 3, 4]);
      expect(hold.held, isEmpty);
      expect(hold.due, isNull);
      // And it is not brought back up by being drawn again.
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(minutes: 4))))), [2, 1, 3, 4]);
    });

    test('while a finger is on the list nothing is let go, however long it stays', () {
      final hold = ListHold(keepFor: const Duration(minutes: 2));
      var e = entries(rows());
      hold.follow(e, t0);
      hold.readHere('t:4', t0);
      e = entries(rows(read: true));
      hold.follow(e, t0);
      hold.down(after(const Duration(minutes: 1)));
      expect(hold.touching, isTrue);
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(minutes: 30))))), [2, 4, 1, 3]);
      // Up: two minutes from then.
      hold.up(after(const Duration(minutes: 30)));
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(minutes: 31, seconds: 59))))), [2, 4, 1, 3]);
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(minutes: 32))))), [2, 1, 3, 4]);
      // One more up than down (a finger that came down outside the list) is not counted against the next.
      hold.up();
      expect(hold.touching, isFalse);
    });

    test('a press that never read it is forgotten: read later by something else, it is not held', () {
      final hold = ListHold(noteFor: const Duration(seconds: 30));
      var e = entries(rows());
      hold.follow(e, t0);
      // Pressed, but it stayed unread (the phone would not mark it).
      hold.readHere('t:4', t0);
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(seconds: 10))))), [2, 4, 1, 3]);
      expect(hold.held, isEmpty);
      // Read on the phone an hour later.
      e = entries(rows(read: true));
      expect(ids(arranged(e, held: hold.follow(e, after(const Duration(hours: 1))))), [2, 1, 3, 4]);
      expect(hold.held, isEmpty);
    });

    test('a row said to be read here that was never up is not brought up', () {
      final hold = ListHold();
      final e = entries([text(1, 1), text(2, 5, unread: true), text(3, 40), text(4, 9000)]);
      hold.follow(e, t0);
      hold.readHere('t:4', t0);
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 1, 3, 4]);
      expect(hold.held, isEmpty);
    });

    test('a message that comes or goes takes its conversation to the top, held or not', () {
      final hold = ListHold();
      var e = entries(rows());
      hold.follow(e, t0);
      hold.readHere('t:4', t0);
      e = entries(rows(read: true));
      hold.follow(e, t0);
      // Answered: its newest message is this minute's, and it is still among the ones up, now first of them.
      e = entries(rows(read: true, minutesAgo: 0));
      expect(ids(arranged(e, held: hold.follow(e, t0))), [4, 2, 1, 3]);
      // Something new comes in it: unread again, up by itself, and held no longer.
      e = entries(rows(minutesAgo: 0));
      expect(ids(arranged(e, held: hold.follow(e, t0))), [4, 2, 1, 3]);
      expect(hold.held, isEmpty);
      // Read as it comes by the conversation open beside the list (no press): the newest of what is read.
      e = entries(rows(read: true, minutesAgo: 0));
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 4, 1, 3]);
      expect(hold.held, isEmpty);
    });

    test('pressed with the app put away (a notification), it goes straight to its place', () {
      final hold = ListHold();
      var e = entries(rows());
      hold.follow(e, t0);
      hold.watching = false;
      hold.readHere('t:4', t0);
      e = entries(rows(read: true));
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 1, 3, 4]);
      // Looked at again: nothing is brought back up.
      hold.watching = true;
      e = entries(rows(read: true));
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 1, 3, 4]);
    });

    test('every one marked read at once stays, and one that leaves the list is forgotten', () {
      final hold = ListHold();
      var e = entries(rows());
      hold.follow(e, t0);
      hold.readHere('t:2', t0);
      hold.readHere('t:4', t0);
      e = entries([text(1, 1), text(2, 5), text(3, 40), text(4, 9000)]);
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 4, 1, 3]);
      expect(hold.held, {'t:2', 't:4'});
      // Archived: not in the list, not held; back in it (unarchived), it is where its date puts it.
      e = entries([text(1, 1), text(2, 5), text(3, 40)]);
      hold.follow(e, t0);
      expect(hold.held, {'t:2'});
      e = entries([text(1, 1), text(2, 5), text(3, 40), text(4, 9000)]);
      expect(ids(arranged(e, held: hold.follow(e, t0))), [2, 1, 3, 4]);
    });

    test('another network\'s chat and a pinned conversation are held as a text is', () {
      final hold = ListHold();
      List<Object> made({required bool read}) => [text(1, 1), chat('b', 500, unread: read ? 0 : 2), text(5, 20, pinned: true), text(6, 900, pinned: true, unread: !read)];
      var e = entries(made(read: false));
      expect(ids(arranged(e, held: hold.follow(e, t0))), [6, 5, 'b', 1]);
      hold.readHere('n:telegram:b', t0);
      hold.readHere('t:6', t0);
      e = entries(made(read: true));
      expect(ids(arranged(e, held: hold.follow(e, t0))), [6, 5, 'b', 1]);
      hold.settle();
      e = entries(made(read: true));
      expect(ids(arranged(e, held: hold.follow(e, t0))), [5, 6, 1, 'b']);
    });
  });

  // The order under everything the list can be handed: made up a few thousand times over, each time checked against
  // the rule itself and against the same rows handed over in another order.
  group('whatever the rows and whatever was done to them', () {
    final t0 = DateTime(2026, 12, 2, 9);
    test('the order is the rule\'s, the same however the rows arrive, and no row is lost or doubled', () {
      final rnd = Random(20261202);
      for (var round = 0; round < 2000; round++) {
        final n = rnd.nextInt(40);
        final rows = <Object>[
          for (var i = 0; i < n; i++)
            rnd.nextInt(4) == 0
                ? chat('c$i', rnd.nextInt(6) * rnd.nextInt(5000), unread: rnd.nextBool() ? rnd.nextInt(4) : 0, muted: rnd.nextInt(6) == 0)
                : text(i, rnd.nextInt(6) * rnd.nextInt(5000), unread: rnd.nextBool(), muted: rnd.nextInt(6) == 0, pinned: rnd.nextInt(7) == 0),
        ];
        final e = entries(rows);
        final held = {for (final x in e) if (!x.unread && rnd.nextInt(5) == 0) x.key};
        final got = arranged(e, held: held);
        expect(got.map((x) => x.key).toSet().length, n, reason: 'each row once');
        expect(got.length, n);
        int part(ListEntry x) => (x.pinned ? 0 : 2) + (x.unread || held.contains(x.key) ? 0 : 1);
        for (var i = 1; i < got.length; i++) {
          final a = got[i - 1], b = got[i];
          expect(part(a) <= part(b), isTrue, reason: 'pinned first, and in each part what is up before the rest');
          if (part(a) == part(b)) expect(!a.at.isBefore(b.at), isTrue, reason: 'the newest first');
        }
        final again = arranged((e.toList()..shuffle(rnd)), held: held);
        expect([for (final x in again) x.key], [for (final x in got) x.key], reason: 'the same order however they arrive');
      }
    });

    test('a hold never outlives its time, never holds what was not read here, and never keeps a row twice', () {
      final rnd = Random(4);
      for (var round = 0; round < 300; round++) {
        final hold = ListHold(keepFor: const Duration(minutes: 2), noteFor: const Duration(seconds: 30));
        final unread = <int, bool>{for (var i = 0; i < 12; i++) i: rnd.nextBool()};
        final pressed = <int>{};
        var now = t0;
        var touched = t0;
        hold.touch(now);
        for (var step = 0; step < 60; step++) {
          now = now.add(Duration(seconds: rnd.nextInt(50)));
          final id = rnd.nextInt(12);
          switch (rnd.nextInt(6)) {
            case 0: // pressed here: read
              hold.readHere('t:$id', now);
              touched = now;
              if (unread[id]!) pressed.add(id);
              unread[id] = false;
            case 1: // read somewhere else
              unread[id] = false;
            case 2: // something came
              unread[id] = true;
              pressed.remove(id);
            case 3:
              hold.touch(now);
              touched = now;
            case 4:
              if (rnd.nextInt(8) == 0) {
                hold.settle();
                pressed.clear();
              }
          }
          final e = entries([for (final x in unread.entries) text(x.key, x.key * 7 + 1, unread: x.value)]);
          final held = hold.follow(e, now);
          final got = arranged(e, held: held);
          expect(got.length, 12);
          // Only what was pressed here is ever held, and only while it is read.
          for (final k in held) {
            final id = int.parse(k.substring(2));
            expect(pressed.contains(id), isTrue, reason: 'held without being read here: $k');
            expect(unread[id], isFalse);
          }
          // Left alone for the whole time: nothing is held.
          if (now.difference(touched) >= const Duration(minutes: 2)) {
            expect(held, isEmpty, reason: 'held past its time');
            pressed.clear();
          }
        }
      }
    });
  });
}
