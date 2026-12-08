import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/notes/notes_doc.dart';

/// A device's port: what it keeps, and what it sends, carried to the others by the test as the relay would.
class _Port implements NotesPort {
  String kept = '';
  final List<({Map<String, Object?> body, bool keep})> sent = [];
  int clock = 1000;

  /// Whether the network is up: what is sent while it is not does not go.
  bool up = true;

  @override
  String read() => kept;

  @override
  void write(String json) => kept = json;

  @override
  Future<bool> send(Map<String, Object?> body, {required bool keep}) async {
    if (!up) return false;
    // As the relay passes it: JSON, then read back.
    sent.add((body: jsonDecode(jsonEncode(body)) as Map<String, Object?>, keep: keep));
    return true;
  }

  @override
  int now() => clock;
}

/// Every device hears what every other sent, until nobody says anything more.
void _settle(List<(NotesDoc, _Port)> devices) {
  for (var round = 0; round < 20; round++) {
    final going = [for (final (_, p) in devices) for (final m in p.sent) (p, m.body)];
    for (final (_, p) in devices) {
      p.sent.clear();
    }
    if (going.isEmpty) return;
    for (final (from, body) in going) {
      for (final (doc, p) in devices) {
        if (!identical(p, from)) doc.heard(body);
      }
    }
  }
  fail('never settled');
}

void main() {
  test('typing is saved once it stops, as a version kept for the other devices', () {
    fakeAsync((async) {
      final port = _Port();
      final doc = NotesDoc(port);
      doc.edited('# Ideas');
      doc.edited('# Ideas\n- one');
      async.elapse(const Duration(milliseconds: 1000));
      expect(port.sent, isEmpty);
      expect(doc.text, '# Ideas\n- one');
      async.elapse(NotesDoc.saveAfter);
      expect(port.sent, hasLength(1));
      expect(port.sent.single.keep, isTrue);
      expect(port.sent.single.body['k'], 'v');
      // Kept a moment after, and read back as it was.
      async.elapse(const Duration(seconds: 3));
      expect(NotesDoc(port).text, '# Ideas\n- one');
    });
  });

  test('leaving the note saves what was typed at once', () {
    final port = _Port();
    final doc = NotesDoc(port);
    doc.edited('half a thought');
    doc.flush();
    expect(port.sent, hasLength(1));
    expect(doc.history.text, 'half a thought');
    // Kept at once, not after a timer the app may be stopped before.
    expect(NotesDoc(port).text, 'half a thought');
  });

  test('a phone and a computer that both wrote while apart end with both edits', () {
    final pp = _Port(), mp = _Port();
    final phone = NotesDoc(pp), mac = NotesDoc(mp);
    phone.edited('milk\neggs\nbread');
    phone.flush();
    _settle([(phone, pp), (mac, mp)]);
    expect(mac.text, 'milk\neggs\nbread');
    pp.clock = 2000;
    phone.edited('milk\neggs\nbread\nbutter');
    phone.flush();
    mp.clock = 3000;
    mac.edited('MILK\neggs\nbread');
    mac.flush();
    _settle([(phone, pp), (mac, mp)]);
    expect(phone.text, 'MILK\neggs\nbread\nbutter');
    expect(mac.text, phone.text);
  });

  test('what another device sends while something is being typed is merged with it, not over it', () {
    final pp = _Port(), mp = _Port();
    final phone = NotesDoc(pp), mac = NotesDoc(mp);
    phone.edited('a\nb');
    phone.flush();
    _settle([(phone, pp), (mac, mp)]);
    mac.edited('a\nb\nfrom the Mac');
    mac.flush();
    pp.clock = 5000;
    // Typed on the phone and not yet saved when the Mac's save comes.
    phone.edited('from the phone\na\nb');
    _settle([(phone, pp), (mac, mp)]);
    expect(phone.text, 'from the phone\na\nb\nfrom the Mac');
    expect(mac.text, phone.text);
  });

  test('Notes to self is folded in only where the note has nothing, the same on two devices', () {
    final pp = _Port(), mp = _Port();
    final phone = NotesDoc(pp), mac = NotesDoc(mp);
    const bodies = ['first thought', '📎 plan.pdf (12 KB)\nGhost file: …', '  ', 'second thought'];
    final earlier = [for (final (i, b) in bodies.indexed) (body: b, at: 100 + i)];
    expect(NotesDoc.foldedText(bodies), 'first thought\n\n📎 plan.pdf (12 KB)\n\nsecond thought');
    phone.fold(earlier);
    mac.fold(earlier);
    expect(phone.history.head!.id, mac.history.head!.id);
    // Taken out on the phone: when the two meet the Mac's fold, being the same version, does not bring it back.
    pp.clock = 2000;
    phone.edited('first thought\n\nsecond thought');
    phone.flush();
    _settle([(phone, pp), (mac, mp)]);
    expect(mac.text, 'first thought\n\nsecond thought');
    // Folded again once there is a note: nothing.
    pp.sent.clear();
    phone.fold(earlier);
    expect(phone.text, 'first thought\n\nsecond thought');
    expect(pp.sent, isEmpty);
  });

  test('a message that comes into Notes to self after the fold is put at the note\'s end, once', () {
    final port = _Port();
    final doc = NotesDoc(port);
    doc.fold([(body: 'old', at: 100)]);
    doc.edited('old\nand typed');
    doc.flush();
    // From a device on a version before Notes was one note.
    doc.fold([(body: 'old', at: 100), (body: 'from the old phone', at: 200)]);
    expect(doc.text, 'old\nand typed\n\nfrom the old phone');
    // Read back after a restart, and opened again: not twice.
    final again = NotesDoc(port);
    again.fold([(body: 'old', at: 100), (body: 'from the old phone', at: 200)]);
    expect(again.text, 'old\nand typed\n\nfrom the old phone');
  });

  test('where the note was begun on another device, the conversation here is not folded in again', () {
    final pp = _Port(), mp = _Port();
    final phone = NotesDoc(pp), mac = NotesDoc(mp);
    final written = [(body: 'one', at: 100), (body: 'two', at: 200)];
    phone.fold(written);
    pp.clock = 2000;
    phone.edited('one\n\ntwo\n\nthree');
    phone.flush();
    _settle([(phone, pp), (mac, mp)]);
    mac.fold(written);
    expect(mac.text, 'one\n\ntwo\n\nthree');
    mac.fold([...written, (body: 'four', at: 300)]);
    expect(mac.text, 'one\n\ntwo\n\nthree\n\nfour');
  });

  test('answers go live, and the same one at most once in a while', () {
    final pp = _Port(), mp = _Port();
    final phone = NotesDoc(pp), mac = NotesDoc(mp);
    phone.edited('x');
    phone.flush();
    pp.sent.clear();
    // The Mac asks twice in a row (it started, and the phone said it is here).
    phone.heard({'k': 'q'});
    phone.heard({'k': 'q'});
    expect(pp.sent, hasLength(1));
    expect(pp.sent.single.keep, isFalse);
    expect(pp.sent.single.body['k'], 'w');
    mac.heard(pp.sent.single.body);
    expect(mac.text, 'x');
    pp.clock += NotesDoc.answerEvery.inMilliseconds;
    phone.heard({'k': 'q'});
    expect(pp.sent, hasLength(2));
  });

  test('an asking is sent live, at most once in a while', () async {
    final port = _Port();
    final doc = NotesDoc(port);
    await doc.ask();
    await doc.ask();
    expect(port.sent, hasLength(1));
    expect(port.sent.single.keep, isFalse);
    expect(port.sent.single.body['k'], 'q');
  });

  test('an asking that could not be sent is tried again, and one asked for too soon goes later', () {
    fakeAsync((async) {
      final port = _Port()..up = false;
      final doc = NotesDoc(port);
      doc.ask();
      async.flushMicrotasks();
      expect(port.sent, isEmpty);
      port.up = true;
      async.elapse(NotesDoc.askRetry);
      expect(port.sent, hasLength(1));
      // Asked again at once (another device said it is here): not now, but at the end of the time.
      doc.ask();
      async.flushMicrotasks();
      expect(port.sent, hasLength(1));
      port.clock += NotesDoc.answerEvery.inMilliseconds;
      async.elapse(NotesDoc.answerEvery);
      expect(port.sent, hasLength(2));
      doc.dispose();
    });
  });

  test('what cannot be read is passed over', () {
    final doc = NotesDoc(_Port());
    doc.heard({'k': 'v', 'i': 3});
    doc.heard({'nonsense': true});
    doc.heard({'k': 'v', 'i': 's2', 'p': ['s1'], 'g': 1, 'at': 5, 'd': [[0, -1, []]]});
    doc.heard({'k': 'w', 'v': 'not a version'});
    expect(doc.text, '');
    expect(NotesDoc(_Port()..kept = '{not json').text, '');
  });

  test('a note kept before the fold was kept with it is read back', () {
    final port = _Port();
    final doc = NotesDoc(port)..edited('kept');
    doc.flush();
    final history = (jsonDecode(port.kept) as Map)['history'];
    expect(NotesDoc(_Port()..kept = jsonEncode(history)).text, 'kept');
  });
}
