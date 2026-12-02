import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/threads.dart';

/// A chat's messages told from its threads' (lib/inbox/threads.dart; Matt, 2026-12-02: "support threads from other app
/// integrations like slack"): a thread's replies are off the chat and under the message it hangs from, and nothing
/// anyone said is ever in neither place.
final _day = DateTime(2026, 12, 2, 9);
InboxMessage _m(String id, int min, {String? thread, bool mine = false, String sender = 'Ann'}) =>
    InboxMessage(id: id, text: 'words of $id', date: _day.add(Duration(minutes: min)), mine: mine, sender: mine ? '' : sender, thread: thread);

void main() {
  test('a chat with no threads is all its own', () {
    final all = [_m('1', 0), _m('2', 1), _m('3', 2)];
    final t = InboxThreads.of(all);
    expect(t.timeline.map((m) => m.id), ['1', '2', '3']);
    expect(t.any, isFalse);
    expect(t.strays, isEmpty);
    expect(t.roots, isEmpty);
    expect(t.lineOf('1'), isNull);
    expect(t.repliesOf('1'), isEmpty);
    expect(InboxThreads.of(const []).timeline, isEmpty);
  });

  test('a thread\'s replies are off the chat, under the message it hangs from, oldest first', () {
    // As a network hands them: the replies of a thread can come after later messages of the chat.
    final all = [_m('1', 0), _m('2', 10), _m('3', 20), _m('1b', 7, thread: '1', sender: 'Sam'), _m('1a', 5, thread: '1'), _m('3a', 25, thread: '3', mine: true)];
    final t = InboxThreads.of(all);
    expect(t.timeline.map((m) => m.id), ['1', '2', '3']);
    expect(t.repliesOf('1').map((m) => m.id), ['1a', '1b']);
    expect(t.repliesOf('3').map((m) => m.id), ['3a']);
    final line = t.lineOf('1')!;
    expect((line.count, line.last.id, line.last.sender), (2, '1b', 'Sam'), reason: 'how many, and who wrote last');
    expect(t.lineOf('2'), isNull);
    expect(t.lineOf('3')!.count, 1);
    expect(t.any, isTrue);
    expect(t.strays, isEmpty);
    expect(t.roots.toSet(), {'1', '3'});
  });

  test('a reply whose thread\'s first message is not held stays in the chat, in its place by time', () {
    final all = [_m('5', 50), _m('old-a', 40, thread: 'gone'), _m('6', 60), _m('old-b', 55, thread: 'gone')];
    final t = InboxThreads.of(all);
    expect(t.timeline.map((m) => m.id), ['old-a', '5', 'old-b', '6']);
    expect(t.strays, {'old-a', 'old-b'});
    expect(t.any, isFalse);
    expect(t.repliesOf('gone'), isEmpty);
  });

  test('a message that names itself, or nothing, is the chat\'s own', () {
    final t = InboxThreads.of([_m('1', 0, thread: '1'), _m('2', 1, thread: '')]);
    expect(t.timeline.map((m) => m.id), ['1', '2']);
    expect(t.any, isFalse);
    expect(t.strays, isEmpty);
  });

  test('a reply to a reply is in the thread of the message of the chat above them', () {
    final all = [_m('1', 0), _m('a', 1, thread: '1'), _m('b', 2, thread: 'a'), _m('c', 3, thread: 'b'), _m('2', 4)];
    final t = InboxThreads.of(all);
    expect(t.timeline.map((m) => m.id), ['1', '2']);
    expect(t.repliesOf('1').map((m) => m.id), ['a', 'b', 'c']);
    expect(t.roots.toList(), ['1']);
    // Under a stray, its replies hang from it: it is in the chat.
    final s = InboxThreads.of([_m('x', 1, thread: 'gone'), _m('y', 2, thread: 'x')]);
    expect(s.timeline.map((m) => m.id), ['x']);
    expect(s.repliesOf('x').map((m) => m.id), ['y']);
    expect(s.strays, {'x'});
  });

  test('two that name each other are both in the chat: nothing is lost', () {
    final t = InboxThreads.of([_m('a', 0, thread: 'b'), _m('b', 1, thread: 'a'), _m('c', 2, thread: 'a')]);
    expect(t.timeline.map((m) => m.id).toSet(), {'a', 'b', 'c'});
    expect(t.any, isFalse);
  });

  test('whatever names whatever: every message is in the chat or in one thread, once, and a thread hangs from a message of the chat', () {
    final rng = Random(20261202);
    for (var round = 0; round < 400; round++) {
      final n = 1 + rng.nextInt(24);
      final ids = [for (var i = 0; i < n; i++) 'm$i'];
      final all = [
        for (var i = 0; i < n; i++)
          _m(ids[i], rng.nextInt(600), thread: switch (rng.nextInt(5)) {
            0 || 1 => null,
            2 => ids[rng.nextInt(n)],
            3 => 'gone-${rng.nextInt(3)}',
            _ => i == 0 ? null : ids[rng.nextInt(i)],
          }),
      ]..shuffle(rng);
      final t = InboxThreads.of(all);
      final inChat = t.timeline.map((m) => m.id).toList();
      final inThreads = [for (final r in t.roots) ...t.repliesOf(r).map((m) => m.id)];
      expect([...inChat, ...inThreads]..sort(), ids.toList()..sort(), reason: 'round $round: each once');
      expect(inChat.toSet().containsAll(t.roots), isTrue, reason: 'round $round: a thread hangs from a message of the chat');
      expect(inChat.toSet().containsAll(t.strays), isTrue, reason: 'round $round');
      for (final r in t.roots) {
        final dates = t.repliesOf(r).map((m) => m.date).toList();
        expect(dates, [...dates]..sort(), reason: 'round $round: a thread oldest first');
        expect(t.lineOf(r)!.count, dates.length);
      }
    }
  });
}
