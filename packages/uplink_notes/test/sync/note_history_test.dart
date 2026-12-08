import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:uplink_notes/src/sync/line_merge.dart';
import 'package:uplink_notes/src/sync/note_history.dart';

/// A device of the account: its note's history, and what it sent, which the test carries to the others as JSON, as
/// the relay would.
class Device {
  Device(this.name);
  final String name;
  NoteHistory history = NoteHistory.empty();
  var _n = 0;
  final List<String> outbox = [];

  String get text => history.text;

  void save(String text, int at) {
    final m = history.save(text, at: at, id: '$name${_n++}');
    if (m != null) outbox.add(jsonEncode(m.toJson()));
  }

  /// Hears [json]; what it answers or merges goes into its outbox. Whether it asked for the note whole.
  bool hear(String json) {
    final heard = history.hear(NoteMessage.fromJson(jsonDecode(json))!);
    if (heard.send != null) outbox.add(jsonEncode(heard.send!.toJson()));
    if (heard.ask) outbox.add(jsonEncode(NoteAskMessage(history.head?.id).toJson()));
    return heard.ask;
  }

  /// Kept across a restart.
  void restart() => history = NoteHistory.fromJson(jsonDecode(jsonEncode(history.toJson())));
}

/// Every device hears what every other sent, until nobody has anything more to say.
void settle(List<Device> devices) {
  for (var round = 0; round < 20; round++) {
    final sent = [for (final d in devices) for (final m in d.outbox) (d, m)];
    for (final d in devices) {
      d.outbox.clear();
    }
    if (sent.isEmpty) return;
    for (final (from, m) in sent) {
      for (final d in devices) {
        if (!identical(d, from)) d.hear(m);
      }
    }
  }
  fail('the devices never stopped talking');
}

void main() {
  group('lines', () {
    test('the changes from one text to another give the other back', () {
      final random = Random(7);
      final words = ['a', 'b', 'c', '', '- [ ] x', '# h'];
      String text() => [for (var i = random.nextInt(12); i > 0; i--) words[random.nextInt(words.length)]].join('\n');
      for (var i = 0; i < 500; i++) {
        final from = text(), to = text();
        final changes = lineChanges(from, to);
        expect(applyLineChanges(from, changes), to, reason: '$from -> $to');
        expect(applyLineChanges(from, changesFromJson(jsonDecode(jsonEncode(changesToJson(changes))))!), to);
      }
    });

    test('changes to different lines on each side are both kept', () {
      const base = 'one\ntwo\nthree\nfour';
      expect(mergeLines(base, 'ONE\ntwo\nthree\nfour', 'one\ntwo\nthree\nFOUR', oursNewer: false), 'ONE\ntwo\nthree\nFOUR');
      expect(mergeLines(base, 'one\ntwo\nthree\nfour\nfive', 'zero\none\ntwo\nthree\nfour', oursNewer: true), 'zero\none\ntwo\nthree\nfour\nfive');
      // A line taken out on one side and another changed on the other.
      expect(mergeLines(base, 'one\nthree\nfour', 'one\ntwo\nthree\n4', oursNewer: true), 'one\nthree\n4');
    });

    test('the same line changed on both sides keeps the newer', () {
      const base = 'one\ntwo\nthree';
      expect(mergeLines(base, 'one\nmine\nthree', 'one\ntheirs\nthree', oursNewer: true), 'one\nmine\nthree');
      expect(mergeLines(base, 'one\nmine\nthree', 'one\ntheirs\nthree', oursNewer: false), 'one\ntheirs\nthree');
      // Changed alike on both: once.
      expect(mergeLines(base, 'one\nsame\nthree', 'one\nsame\nthree', oursNewer: false), 'one\nsame\nthree');
    });

    test('which side is which changes nothing but the newer', () {
      final random = Random(3);
      String edit(String text) {
        final lines = linesOf(text);
        for (var i = random.nextInt(3); i >= 0; i--) {
          final at = random.nextInt(lines.length + 1);
          switch (random.nextInt(3)) {
            case 0:
              lines.insert(at, 'n${random.nextInt(99)}');
            case 1:
              if (at < lines.length) lines.removeAt(at);
            default:
              if (at < lines.length) lines[at] = 'c${random.nextInt(99)}';
          }
        }
        return lines.join('\n');
      }

      for (var i = 0; i < 300; i++) {
        final base = [for (var j = 0; j < 8; j++) 'l$j'].join('\n');
        final a = edit(base), b = edit(base);
        expect(mergeLines(base, a, b, oursNewer: true), mergeLines(base, b, a, oursNewer: false), reason: '$a | $b');
      }
    });

    test('changes to lines next to each other are both kept', () {
      const base = '1\n2\n3\n4';
      for (final newer in [true, false]) {
        expect(mergeLines(base, '1\n2x\n3\n4', '1\n2\n3y\n4', oursNewer: newer), '1\n2x\n3y\n4');
        // A line taken out next to one changed.
        expect(mergeLines(base, '1\n3\n4', '1\n2\n3y\n4', oursNewer: newer), '1\n3y\n4');
        // Two lines next to each other taken out, one on each side.
        expect(mergeLines(base, '1\n3\n4', '1\n2\n4', oursNewer: newer), '1\n4');
        // A line put in right before a line the other changed, and right after it.
        expect(mergeLines(base, '1\nnew\n2\n3\n4', '1\n2x\n3\n4', oursNewer: newer), '1\nnew\n2x\n3\n4');
        expect(mergeLines(base, '1\n2\nnew\n3\n4', '1\n2x\n3\n4', oursNewer: newer), '1\n2x\nnew\n3\n4');
      }
    });

    test('lines put in at the same place on both sides are both kept, the same way round on either device', () {
      const base = 'a\nb';
      expect(mergeLines(base, 'a\nb\nc', 'a\nb\nd', oursNewer: true), 'a\nb\nc\nd');
      expect(mergeLines(base, 'a\nb\nd', 'a\nb\nc', oursNewer: false), 'a\nb\nc\nd');
      expect(mergeLines(base, 'a\nb\nc', 'a\nb\nd', oursNewer: false), 'a\nb\nd\nc');
      // At the top too.
      expect(mergeLines(base, 'x\na\nb', 'y\na\nb', oursNewer: true), 'x\ny\na\nb');
      // The same line put in on both: once. Begun alike: what is alike once.
      expect(mergeLines(base, 'a\nb\nc', 'a\nb\nc', oursNewer: true), 'a\nb\nc');
      expect(mergeLines(base, 'a\nb\nc\nd', 'a\nb\nc', oursNewer: false), 'a\nb\nc\nd');
      expect(mergeLines(base, 'a\nb\nc', 'a\nb\nc\nd', oursNewer: true), 'a\nb\nc\nd');
    });

    test('lines put in inside what the other side replaced are a clash, which the newer wins', () {
      const base = 'a\nb\nc\nd';
      expect(mergeLines(base, 'a\nX\nd', 'a\nb\nnew\nc\nd', oursNewer: true), 'a\nX\nd');
      expect(mergeLines(base, 'a\nX\nd', 'a\nb\nnew\nc\nd', oursNewer: false), 'a\nb\nnew\nc\nd');
      // Kept both where asked.
      expect(mergeLines(base, 'a\nX\nd', 'a\nb\nnew\nc\nd', oursNewer: true, keepBoth: true), 'a\nX\nb\nnew\nc\nd');
    });

    test('changes that do not fit are not read', () {
      expect(changesFromJson([[-1, 0, <String>[]]]), isNull);
      expect(changesFromJson([[0, -5, <String>[]]]), isNull);
      // Out of order, or starting inside the one before.
      expect(changesFromJson([[3, 0, ['x']], [1, 0, ['y']]]), isNull);
      expect(changesFromJson([[1, 3, <String>[]], [2, 0, ['y']]]), isNull);
      expect(changesFromJson([[1, 1, ['x']], [2, 0, ['y']]]), isNotNull);
      expect(applyLineChanges('a\nb', const [(at: 0, drop: -1, put: <String>[])]), isNull);
      expect(applyLineChanges('a\nb', const [(at: 1, drop: 5, put: <String>[])]), isNull);
    });
  });

  group('one note on every device', () {
    test('a save on one device is the note on the others', () {
      final phone = Device('p'), mac = Device('m');
      phone.save('# Shopping\n- [ ] milk', 1);
      settle([phone, mac]);
      expect(mac.text, '# Shopping\n- [ ] milk');
      mac.save('# Shopping\n- [x] milk\n- [ ] eggs', 2);
      settle([phone, mac]);
      expect(phone.text, '# Shopping\n- [x] milk\n- [ ] eggs');
      expect(phone.history.head!.id, mac.history.head!.id);
    });

    test('edits made apart on different lines both survive, and the devices agree', () {
      final phone = Device('p'), mac = Device('m');
      phone.save('one\ntwo\nthree', 1);
      settle([phone, mac]);
      // Both offline: each saves, neither hears the other.
      phone.save('ONE\ntwo\nthree', 2);
      mac.save('one\ntwo\nthree\nfour', 3);
      settle([phone, mac]);
      expect(phone.text, 'ONE\ntwo\nthree\nfour');
      expect(mac.text, phone.text);
      expect(mac.history.head!.id, phone.history.head!.id);
    });

    test('the same line changed apart keeps the newer edit', () {
      final phone = Device('p'), mac = Device('m');
      phone.save('a\nb\nc', 1);
      settle([phone, mac]);
      phone.save('a\nphone\nc', 5);
      mac.save('a\nmac\nc', 4);
      settle([phone, mac]);
      expect(phone.text, 'a\nphone\nc');
      expect(mac.text, 'a\nphone\nc');
    });

    test('three devices, each saving apart, come to the same note', () {
      final devices = [Device('p'), Device('m'), Device('w')];
      devices[0].save('1\n2\n3\n4\n5', 1);
      settle(devices);
      devices[0].save('1!\n2\n3\n4\n5', 2);
      devices[1].save('1\n2\n3!\n4\n5', 3);
      devices[2].save('1\n2\n3\n4\n5!', 4);
      settle(devices);
      for (final d in devices) {
        expect(d.text, '1!\n2\n3!\n4\n5!', reason: d.name);
      }
      expect(devices.map((d) => d.history.head!.id).toSet(), hasLength(1));
    });

    test('a device that missed the versions in between asks, and merges what it had', () {
      final phone = Device('p'), mac = Device('m');
      phone.save('top\nmiddle\nend', 1);
      settle([phone, mac]);
      // The Mac is away for longer than the phone keeps words for.
      for (var i = 0; i < NoteHistory.wordsKept + 10; i++) {
        phone.save('top\nmiddle $i\nend', 10 + i);
      }
      phone.outbox.clear();
      mac.save('top\nmiddle\nend\nwritten on the Mac', 5);
      mac.outbox.clear();
      // The phone's next save reaches the Mac, which has not the version it was made from.
      phone.save('top\nmiddle last\nend', 100);
      expect(mac.hear(phone.outbox.single), isTrue);
      phone.outbox.clear();
      settle([phone, mac]);
      expect(mac.text, 'top\nmiddle last\nend\nwritten on the Mac');
      expect(phone.text, mac.text);
    });

    test('saves made while away reach a device that is behind when the two next speak', () {
      final phone = Device('p'), mac = Device('m');
      phone.save('a', 1);
      settle([phone, mac]);
      // The phone's saves go nowhere: the relay is out of reach.
      phone.save('a\nb', 2);
      phone.save('a\nb\nc', 3);
      phone.outbox.clear();
      // Back: the phone asks; the Mac, which has nothing newer, answers with what it has, and the phone answers that.
      phone.outbox.add(jsonEncode(NoteAskMessage(phone.history.head!.id).toJson()));
      settle([phone, mac]);
      expect(mac.text, 'a\nb\nc');
    });

    test('two notes begun apart keep every line of both', () {
      final phone = Device('p'), mac = Device('m');
      phone.save('shared\nfrom the phone', 1);
      mac.save('shared\nfrom the Mac', 2);
      settle([phone, mac]);
      expect(phone.text, mac.text);
      expect(phone.text.split('\n'), containsAll(['shared', 'from the phone', 'from the Mac']));
    });

    test('kept across a restart', () {
      final phone = Device('p'), mac = Device('m');
      phone.save('a\nb', 1);
      settle([phone, mac]);
      mac.restart();
      phone.save('a\nb\nc', 2);
      mac.save('z\na\nb', 3);
      mac.restart();
      settle([phone, mac]);
      expect(mac.text, 'z\na\nb\nc');
      expect(phone.text, mac.text);
    });

    test('old notes folded in the same on two devices are one version', () {
      final phone = NoteHistory.empty(), mac = NoteHistory.empty();
      final a = phone.start('one\ntwo', at: 1, id: 'f1')!;
      mac.start('one\ntwo', at: 1, id: 'f1');
      expect(mac.hear(NoteMessage.fromJson(jsonDecode(jsonEncode(a.toJson())))!).text, isNull);
      expect(phone.start('more', at: 2, id: 'f2'), isNull);
    });

    test('what is kept stays small', () {
      final phone = Device('p');
      for (var i = 0; i < NoteHistory.namesKept + 50; i++) {
        phone.save('line $i', i);
      }
      final kept = phone.history.toJson()['versions'] as List;
      expect(kept.length, NoteHistory.namesKept);
      expect(kept.where((v) => (v as Map)['t'] != null).length, NoteHistory.wordsKept + 1);
    });

    test('a device that has let go of the words where the two parted has the other merge, and nothing taken out comes back', () {
      final a = Device('a'), b = Device('b');
      a.save('keep\ndelete me\nx', 1);
      settle([a, b]);
      // Apart: A takes a line out and saves on, past what it keeps words for; B changes another line.
      a.save('keep\nx', 2);
      for (var i = 0; i < NoteHistory.wordsKept + 8; i++) {
        a.save('keep\nx${[for (var j = 0; j <= i; j++) '\na$j'].join()}', 10 + i);
      }
      a.outbox.clear();
      b.save('keep\ndelete me\nX', 5);
      // B's change reaches A, which has not the words it was made from, and asks; B answers with its note whole.
      expect(a.hear(b.outbox.single), isTrue);
      b.outbox.clear();
      b.hear(a.outbox.single);
      a.outbox.clear();
      // A cannot merge it: it hands its note whole to B to merge, and does not change its own.
      final wasA = a.text;
      a.hear(b.outbox.single);
      b.outbox.clear();
      expect(a.text, wasA);
      final handed = jsonDecode(a.outbox.single) as Map;
      expect(handed['k'], 'w');
      expect(handed['n'], isTrue);
      settle([a, b]);
      final appended = [for (var j = 0; j < NoteHistory.wordsKept + 8; j++) 'a$j'].join('\n');
      expect(b.text, 'keep\nX\n$appended');
      expect(a.text, b.text);
      expect(a.history.head!.id, b.history.head!.id);
    });

    test('handed a note to merge without the words where the two parted either, a device merges keeping both', () {
      // This device and the other parted at s0, which both know by name only.
      final s0 = NoteVersion(id: 's0', parents: const [], depth: 0, at: 1);
      final b1 = NoteVersion(id: 'b1', parents: const ['s0'], depth: 1, at: 3, text: 'top\nb side');
      final kept = {'head': 'b1', 'versions': [s0.toJson(), b1.toJson()]};
      final whole = NoteWholeMessage(NoteVersion(id: 'a1', parents: const ['s0'], depth: 1, at: 2, text: 'top\na side'), [s0], youMerge: true);
      // The flag is read back from JSON; a whole without it, as an older device sends, is not a hand-over.
      final read = NoteMessage.fromJson(jsonDecode(jsonEncode(whole.toJson()))) as NoteWholeMessage;
      expect(read.youMerge, isTrue);
      expect((NoteMessage.fromJson({...whole.toJson()}..remove('n')) as NoteWholeMessage).youMerge, isFalse);
      // Handed over: merged here, every line of both kept, and told; not handed back.
      final heard = NoteHistory.fromJson(kept).hear(read);
      expect(heard.answer, isNull);
      expect(heard.text!.split('\n'), containsAll(['top', 'a side', 'b side']));
      expect(heard.tell, isA<NoteVersionMessage>());
      // Not handed over: it is this device that hands it over.
      final back = NoteHistory.fromJson(kept).hear(NoteWholeMessage(read.version, read.behind));
      expect(back.text, isNull);
      expect((back.answer! as NoteWholeMessage).youMerge, isTrue);
    });

    test('a version made from one never heard of here is not settled on until the note whole says what it holds', () {
      final m = NoteHistory.empty();
      m.start('a\nb\nc\nd\ne', at: 1, id: 's0');
      // The phone's change, heard; then one made here apart from it: the two merged here.
      final p1 = NoteVersion(id: 'p1', parents: const ['s0'], depth: 1, at: 2, text: 'a\nb\nc\nd\nE');
      m.hear(NoteVersionMessage(NoteVersion(id: 'p1', parents: const ['s0'], depth: 1, at: 2), lineChanges('a\nb\nc\nd\ne', p1.text!)));
      m.save('a\nb\nC\nd\nE', at: 3, id: 'm1');
      expect(m.head!.id, 'm1');
      // Elsewhere: W changed b, and a merge of it (+zzz, never heard of here) was merged with this one (mk, below).
      final mk = m.head!;
      const v = '+000000000000000000000000';
      expect(v.compareTo(mk.id) < 0, isTrue);
      const vText = 'a\nB\nC\nd\nE';
      final vMessage = NoteVersionMessage(
        NoteVersion(id: v, parents: [mk.id, '+zzz'], depth: 3, at: 4),
        lineChanges(mk.text!, vText),
      );
      final heard = m.hear(NoteMessage.fromJson(jsonDecode(jsonEncode(vMessage.toJson())))!);
      // Asked for whole: neither kept its own and answered with it (which drops W's B), nor took it.
      expect(heard.ask, isTrue);
      expect(heard.send, isNull);
      expect(m.head!.id, mk.id);
      // Heard again before the whole comes: still asked.
      expect(m.hear(vMessage).ask, isTrue);
      // The whole, whose names behind it hold W's save: it holds all this note does, and is the note.
      final wholeHeard = m.hear(NoteWholeMessage(NoteVersion(id: v, parents: [mk.id, '+zzz'], depth: 3, at: 4, text: vText), [
        NoteVersion(id: '+zzz', parents: const ['p1', 'w1'], depth: 2, at: 3),
        NoteVersion(id: 'w1', parents: const ['s0'], depth: 1, at: 2),
        NoteVersion(id: mk.id, parents: mk.parents, depth: mk.depth, at: mk.at),
        NoteVersion(id: 'p1', parents: const ['s0'], depth: 1, at: 2),
        NoteVersion(id: 's0', parents: const [], depth: 0, at: 1),
      ]));
      expect(wholeHeard.text, vText);
      expect(m.head!.id, v);
    });

    test('nothing heard, however it is made, throws', () {
      final random = Random(11);
      final history = NoteHistory.empty()..start('a\nb\nc', at: 1, id: 's0');
      final shapes = <Object?>[
        {'k': 'v', 'i': 'x', 'p': ['s0'], 'g': 1, 'at': 2, 'd': [[-1, 0, <String>[]]]},
        {'k': 'v', 'i': 'x', 'p': ['s0'], 'g': 1, 'at': 2, 'd': [[0, -5, <String>[]]]},
        {'k': 'v', 'i': 'x', 'p': ['s0'], 'g': 1, 'at': 2, 'd': [[9, 2, ['z']]]},
        {'k': 'v', 'i': 'x', 'p': ['x'], 'g': 1, 'at': 2, 'd': <Object>[]},
        {'k': 'v', 'i': 'x', 'p': <String>[], 'g': 0, 'at': 2, 'd': <Object>[]},
        {'k': 'v', 'i': 'x', 'p': [1], 'g': 1, 'at': 2, 'd': <Object>[]},
        {'k': 'v', 'i': 'x', 'p': ['s0'], 'g': -3, 'at': 2, 'd': <Object>[]},
        {'k': 'v', 'i': 7, 'p': ['s0'], 'g': 1, 'at': 2, 'd': <Object>[]},
        {'k': 'v', 'i': 'x', 'p': ['s0'], 'g': 1, 'at': 2, 'd': 'no'},
        {'k': 'v', 'i': 'x', 'p': ['s0'], 'g': 1, 'at': 2, 'd': [[0, 1, [3]]]},
        {'k': 'w', 'i': 'y', 'p': ['s0'], 'g': 1, 'at': 2, 't': 5, 'h': <Object>[]},
        {'k': 'w', 'i': 'y', 'p': ['s0'], 'g': 1, 'at': 2, 't': 'w', 'h': 'no'},
        {'k': 'w', 'i': 'y', 'p': ['q'], 'g': 1, 'at': 2, 't': 'w', 'h': [null, 4, {'i': 'q'}, {'i': 'q', 'p': ['y'], 'g': 0, 'at': 0}]},
        {'k': 'w', 'i': 'y', 'p': ['s0'], 'g': 1, 'at': 2, 't': 'w', 'h': <Object>[], 'n': 'yes'},
        {'k': 'q', 'h': 3},
        {'k': 'z'},
        {1: 2},
        <Object>[],
        'v',
        null,
      ];
      for (final shape in shapes) {
        final message = NoteMessage.fromJson(shape);
        if (message != null) expect(() => history.hear(message), returnsNormally, reason: '$shape');
      }
      expect(NoteMessage.fromJson(shapes[0]), isNull);
      expect(NoteMessage.fromJson(shapes[1]), isNull);
      // Changes made by hand, never read: still nothing thrown.
      expect(
        () => history.hear(NoteVersionMessage(NoteVersion(id: 'h', parents: const ['s0'], depth: 1, at: 3), const [(at: 0, drop: -5, put: <String>[])])),
        returnsNormally,
      );
      // Anything at all, as JSON might bring it.
      Object? junk(int depth) => switch (random.nextInt(depth > 2 ? 4 : 7)) {
        0 => random.nextInt(9) - 4,
        1 => ['s0', 'x', 'k', '+a', ''][random.nextInt(5)],
        2 => null,
        3 => random.nextBool(),
        4 => [for (var i = random.nextInt(4); i > 0; i--) junk(depth + 1)],
        _ => {
          'k': ['v', 'w', 'q'][random.nextInt(3)],
          for (final key in ['i', 'p', 'g', 'at', 'd', 't', 'h', 'n']) if (random.nextInt(4) > 0) key: junk(depth + 1),
        },
      };
      for (var i = 0; i < 3000; i++) {
        final message = NoteMessage.fromJson(junk(0));
        if (message != null) expect(() => history.hear(message), returnsNormally);
      }
    });

    test('edits to different lines on two devices apart, next to each other too, are all in the note they end with', () {
      for (var seed = 0; seed < 150; seed++) {
        final random = Random(seed);
        final a = Device('a'), b = Device('b');
        const count = 12;
        final base = [for (var i = 0; i < count; i++) 'l$i'];
        a.save(base.join('\n'), 1);
        settle([a, b]);
        // Each its own lines; a line of one may be next to a line of the other.
        final owner = [for (var i = 0; i < count; i++) random.nextInt(3)];
        final expected = <String?>[...base];
        var clock = 10;
        void work(Device d, int who, int saves) {
          final mine = [for (var i = 0; i < count; i++) if (owner[i] == who) i];
          if (mine.isEmpty) return;
          final now = <String?>[...base];
          for (var n = 0; n < saves; n++) {
            final i = mine[random.nextInt(mine.length)];
            if (now[i] == null) continue;
            now[i] = random.nextInt(6) == 0 ? null : '${d.name}$i.$n';
            d.save(now.whereType<String>().join('\n'), clock += 1 + random.nextInt(3));
          }
          for (final i in mine) {
            expected[i] = now[i];
          }
        }

        // Sometimes one saves on for longer than the other keeps the words of where they parted.
        final long = random.nextBool();
        work(a, 1, long ? NoteHistory.wordsKept + 7 + random.nextInt(10) : 1 + random.nextInt(6));
        work(b, 2, 1 + random.nextInt(6));
        if (random.nextBool()) {
          // Their saves went nowhere: they meet as each asks for the other's note.
          for (final d in [a, b]) {
            d.outbox
              ..clear()
              ..add(jsonEncode(NoteAskMessage(d.history.head!.id).toJson()));
          }
        }
        settle([a, b]);
        final want = expected.whereType<String>().join('\n');
        expect(a.text, want, reason: 'seed $seed');
        expect(b.text, want, reason: 'seed $seed');
        expect(a.history.head!.id, b.history.head!.id, reason: 'seed $seed');
      }
    });

    test('lines changed next to each other, put in at one place, and long runs of saves apart end in one note', () {
      var handedOver = 0;
      for (var seed = 0; seed < 200; seed++) {
        final random = Random(1000 + seed);
        final devices = [Device('p'), Device('m'), Device('w')];
        var clock = 0;
        String edit(Device d, String text) {
          final lines = text.isEmpty ? <String>[] : linesOf(text);
          final at = random.nextInt(lines.length + 1);
          final tag = '${d.name}${random.nextInt(999)}';
          switch (random.nextInt(6)) {
            case 0:
              lines.insert(at, 'n$tag');
            case 1:
              if (at < lines.length) lines.removeAt(at);
            case 2:
              if (at < lines.length) lines[at] = 'c$tag';
            case 3:
              // Two lines next to each other.
              if (at + 1 < lines.length) {
                lines[at] = 'x$tag';
                lines[at + 1] = 'y$tag';
              }
            default:
              // At the end, where another device may be writing too.
              lines.add('e$tag');
          }
          return lines.join('\n');
        }

        Device? apart;
        var apartFor = 0;
        final held = <String>[];
        final inFlight = <(Device, String)>[];
        void collect() {
          for (final x in devices) {
            if (identical(x, apart)) {
              held.addAll(x.outbox);
            } else {
              inFlight.addAll(x.outbox.map((m) => (x, m)));
            }
            x.outbox.clear();
          }
        }

        for (var step = 0; step < 70; step++) {
          if (apart == null && random.nextInt(12) == 0) {
            apart = devices[random.nextInt(3)];
            apartFor = NoteHistory.wordsKept + 7 + random.nextInt(12);
          }
          final d = apart != null && random.nextInt(3) > 0 ? apart : devices[random.nextInt(3)];
          d.save(edit(d, d.text), clock += 1 + random.nextInt(3));
          if (identical(d, apart) && --apartFor <= 0) {
            // Back: what it said while away goes out, and it asks for what it missed.
            final back = apart!;
            apart = null;
            inFlight.addAll(held.map((m) => (back, m)));
            held.clear();
            back.outbox.add(jsonEncode(NoteAskMessage(back.history.head!.id).toJson()));
          }
          collect();
          inFlight.shuffle(random);
          final arriving = inFlight.take(random.nextInt(inFlight.length + 1)).toList();
          inFlight.removeRange(0, arriving.length);
          for (final (from, m) in arriving) {
            for (final x in devices) {
              if (!identical(x, from) && !identical(x, apart) && random.nextInt(4) > 0) x.hear(m);
            }
          }
          collect();
          handedOver += inFlight.where((f) => (jsonDecode(f.$2) as Map)['n'] == true).length;
        }
        if (apart != null) inFlight.addAll(held.map((m) => (apart!, m)));
        for (final (from, m) in inFlight) {
          for (final x in devices) {
            if (!identical(x, from)) x.hear(m);
          }
        }
        for (final d in devices) {
          final w = d.history.whole();
          if (w != null) d.outbox.add(jsonEncode(w.toJson()));
        }
        settle(devices);
        expect(devices.map((d) => d.text).toSet(), hasLength(1), reason: 'seed $seed');
        expect(devices.map((d) => d.history.head!.id).toSet(), hasLength(1), reason: 'seed $seed');
      }
      // The hand-over to the device that has the words was gone through.
      expect(handedOver, greaterThan(0));
    });

    test('any edits, heard in any order or not at all for a while, end in one note on every device', () {
      for (var seed = 0; seed < 200; seed++) {
        final random = Random(seed);
        final devices = [Device('p'), Device('m'), Device('w')];
        var clock = 0;
        String edit(String text) {
          final lines = text.isEmpty ? <String>[] : linesOf(text);
          final at = random.nextInt(lines.length + 1);
          switch (random.nextInt(3)) {
            case 0:
              lines.insert(at, 'n${random.nextInt(999)}');
            case 1:
              if (at < lines.length) lines.removeAt(at);
            default:
              if (at < lines.length) lines[at] = 'c${random.nextInt(999)}';
          }
          return lines.join('\n');
        }

        final inFlight = <(Device, String)>[];
        for (var step = 0; step < 40; step++) {
          final d = devices[random.nextInt(3)];
          d.save(edit(d.text), clock += 1 + random.nextInt(3));
          for (final x in devices) {
            inFlight.addAll(x.outbox.map((m) => (x, m)));
            x.outbox.clear();
          }
          // Some of what is in flight arrives, in no order; the rest waits.
          inFlight.shuffle(random);
          final arriving = inFlight.take(random.nextInt(inFlight.length + 1)).toList();
          inFlight.removeRange(0, arriving.length);
          for (final (from, m) in arriving) {
            for (final x in devices) {
              if (!identical(x, from) && random.nextInt(4) > 0) x.hear(m);
            }
          }
          for (final x in devices) {
            inFlight.addAll(x.outbox.map((m) => (x, m)));
            x.outbox.clear();
          }
        }
        // Back together: everything still in flight arrives, and each says where it stands.
        for (final (from, m) in inFlight) {
          for (final x in devices) {
            if (!identical(x, from)) x.hear(m);
          }
        }
        for (final d in devices) {
          final w = d.history.whole();
          if (w != null) d.outbox.add(jsonEncode(w.toJson()));
        }
        settle(devices);
        expect(devices.map((d) => d.text).toSet(), hasLength(1), reason: 'seed $seed');
        expect(devices.map((d) => d.history.head!.id).toSet(), hasLength(1), reason: 'seed $seed');
      }
    });
  });
}
