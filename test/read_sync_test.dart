// Matt, 2026-12-02: "Please rework the sidebar with recent messages and how messages are marked as read and sorted in
// the sidebar, on some devices read messages that were sent days ago remain on the top among other issues, do deep
// testing on this and get it enterprise ready".
//
// What is read on one device of an account is read on all of them: a device tells the others its read marks as they
// move (Friends.readKind), tells them again when no route took them, and a device coming back is told every mark
// along with what was said (Friends.sinceAsk). The marks themselves, as a device keeps them: test/read_marks_test.dart.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/friends.dart';
import 'package:ghost_messaging/net/packet.dart';

import 'support/fake_friends.dart';

Future<void> until(bool Function() done) async {
  for (var i = 0; i < 400 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// Long enough for marks to be gathered, sent, taken and passed on.
Future<void> settled() => Future<void>.delayed(Friends.readSettle * 3);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    Friends.historyPace = Duration.zero;
    Friends.sinceSettle = Duration.zero;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
  });
  tearDown(() {
    Friends.spaceRead = null;
    Friends.spaceMarks = null;
    Friends.sinceEvery = const Duration(minutes: 10);
  });

  final now = DateTime.now().millisecondsSinceEpoch;
  const hour = 60 * 60 * 1000;

  List<Envelope> marksFrom(FakePort p) => p.mineSent.where((e) => e.kind == Friends.readKind).toList();
  int asksFrom(FakePort p) => p.mineSent.where((e) => e.kind == Friends.sinceAsk).length;

  /// A phone and a Mac of one account, both open, and their friend Ben. [macStarts] false: the Mac is closed.
  Future<({FakePort phone, FakePort mac, FakePort ben, Friends onPhone, Friends onMac, Friends onBen})> pair({Map<String, List<PastRow>> held = const {}, AppState? phoneApp, AppState? macApp, bool macStarts = true}) async {
    final phone = FakePort('@matt'), mac = FakePort('@matt'), ben = FakePort('@ben');
    for (final p in [phone, mac]) {
      p.other = ben;
      p.stand('@ben', friend: 'yes');
    }
    ben.other = phone;
    ben.stand('@matt', friend: 'yes');
    phone.pastHeld.addAll(held);
    phone.twin = mac;
    mac.twin = phone;
    final onPhone = Friends(phone), onMac = Friends(mac), onBen = Friends(ben);
    for (final f in [onPhone, onMac, onBen]) {
      addTearDown(f.shutdown);
    }
    await onPhone.start(phoneApp);
    await onBen.start();
    // It has had its history long ago: only what is read, and the catching up, are in question.
    macApp?.setFlag('history_done', true);
    if (macStarts) {
      await onMac.start(macApp);
      // Its catching up as it opens is asked and answered (with nothing: the phone holds no mark yet) before anything
      // is read, so what a test counts is what the reading sent.
      await until(() => mac.mineSent.any((e) => e.kind == Friends.sinceAsk));
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    return (phone: phone, mac: mac, ben: ben, onPhone: onPhone, onMac: onMac, onBen: onBen);
  }

  group('as it is read', () {
    test('read on the phone, the Mac is told: once, and it goes round no further', () async {
      final w = await pair();
      // As the phone's own conversations stand once it has read (lib/standalone/chats.dart markRead).
      w.phone.readAt['@ben'] = now - 1000;
      w.onPhone.noteRead('@ben', now - 1000);
      await until(() => w.mac.marksKept.isNotEmpty);
      expect(w.mac.marksKept, [(address: '@ben', at: now - 1000)]);
      await settled();
      // The Mac passed on what moved it, once (a third device may have been given neither); the phone, which it does
      // not move, says nothing more.
      expect(marksFrom(w.phone).length, 1);
      expect(marksFrom(w.mac).length, 1);
      expect(w.phone.marksKept, isEmpty);
    });

    test('everything read at once (Mark all read) is one envelope, each conversation at its newest mark', () async {
      final w = await pair();
      for (var i = 0; i < 40; i++) {
        w.phone.readAt['@friend$i'] = now - i - 1;
        w.onPhone.noteRead('@friend$i', now - 5000 - i);
        w.onPhone.noteRead('@friend$i', now - i - 1);
        // An older one, late (the conversation's page said it as it closed): nothing.
        w.onPhone.noteRead('@friend$i', now - 9000);
      }
      await until(() => w.mac.marksKept.length >= 40);
      expect(marksFrom(w.phone).length, 1);
      expect((marksFrom(w.phone).single.body['r'] as Map).length, 40);
      expect(w.mac.readAt, {for (var i = 0; i < 40; i++) '@friend$i': now - i - 1});
    });

    test('more than one envelope holds goes in as many as it takes, and nothing is left out', () async {
      final w = await pair();
      final many = Friends.readMost + 50;
      for (var i = 0; i < many; i++) {
        w.phone.readAt['@f$i'] = now - i - 1;
        w.onPhone.noteRead('@f$i', now - i - 1);
      }
      await until(() => w.mac.marksKept.length >= many);
      expect(marksFrom(w.phone).length, 2);
      expect(w.mac.readAt.length, many);
    });

    test('with no route, a mark waits and goes when one is back, the newest noted meanwhile', () async {
      final w = await pair();
      w.phone.mineRefused = true;
      w.phone.readAt['@ben'] = now - 500;
      w.onPhone.noteRead('@ben', now - 2000);
      await settled();
      expect(marksFrom(w.phone), isEmpty);
      w.onPhone.noteRead('@ben', now - 500);
      await settled();
      expect(w.mac.marksKept, isEmpty);
      w.phone.mineRefused = false;
      w.phone.bump();
      await until(() => w.mac.marksKept.isNotEmpty);
      expect(w.mac.marksKept, [(address: '@ben', at: now - 500)]);
    });

    test('read with no route and the app closed before one was back: told the next time it opens', () async {
      final app = AppState();
      final w = await pair(phoneApp: app);
      w.phone.mineRefused = true;
      w.phone.readAt['@ben'] = now - 500;
      w.onPhone.noteRead('@ben', now - 500);
      await settled();
      expect(jsonDecode(app.choice('read_out', '')), {'@ben': now - 500});
      await w.onPhone.shutdown();
      // Opened again, with a route.
      w.phone.mineRefused = false;
      final again = Friends(w.phone);
      addTearDown(again.shutdown);
      await again.start(app);
      await until(() => w.mac.marksKept.isNotEmpty);
      expect(w.mac.marksKept, [(address: '@ben', at: now - 500)]);
      await settled();
      expect(app.choice('read_out', ''), '', reason: 'told, it is kept no longer');
    });

    test('noted before Friends has started (a conversation open as the app opens), it goes once it has', () async {
      final w = await pair(macStarts: false);
      await w.onPhone.shutdown();
      final again = Friends(w.phone);
      addTearDown(again.shutdown);
      w.phone.readAt['@ben'] = now - 500;
      again.noteRead('@ben', now - 500);
      await settled();
      expect(marksFrom(w.phone), isEmpty);
      await again.start();
      await until(() => marksFrom(w.phone).isNotEmpty);
      expect(marksFrom(w.phone).single.body['r'], {'@ben': now - 500});
    });

    test('what is no conversation of this account is never told', () async {
      final w = await pair();
      w.onPhone.noteRead('+15551230000', now);
      w.onPhone.noteRead('12', now);
      w.onPhone.noteRead('', now);
      w.onPhone.noteRead('@ben', 0);
      w.onPhone.noteRead('@ben', -4);
      await settled();
      expect(marksFrom(w.phone), isEmpty);
    });
  });

  group('as it is taken', () {
    test('only from this account: a friend who sends a mark reads nothing here', () async {
      final w = await pair();
      w.mac.arriveFrom(FakePort.idAt('@ben'), '@ben', Envelope(kind: Friends.readKind, body: {'r': {'@amy': now - 1000, '@ben': now - 1000}}));
      await settled();
      expect(w.mac.marksKept, isEmpty);
      expect(marksFrom(w.mac), isEmpty);
    });

    test('a mark ahead of the clock, or that is not one, is passed over; the rest of the envelope is taken', () async {
      final w = await pair();
      await w.phone.sendMine(Envelope(kind: Friends.readKind, body: {
        'r': {
          // Next week: no clock is out by that, and taken it would read everything said until then.
          '@amy': now + 7 * 24 * hour,
          '@cat': -5,
          '@dan': 'yesterday',
          '@eve': null,
          '+15551230000': now - 1000,
          'junk': now - 1000,
          // A friend's clock some hours ahead (a wrong time zone) is still a clock: their message is stamped with it,
          // and so is the mark that reads it. Dropped, their conversation was never read on any other device.
          '@fay': now + 5 * hour,
          '@ben': now - 1000,
        },
      }));
      await until(() => w.mac.marksKept.length >= 2);
      await settled();
      expect(w.mac.marksKept.toSet(), {(address: '@fay', at: now + 5 * hour), (address: '@ben', at: now - 1000)});
      // Nonsense where the marks should be: nothing, and nothing thrown.
      for (final body in <Map<String, Object?>>[{'r': 'nonsense'}, {'r': 7}, {}, {'r': []}]) {
        await w.phone.sendMine(Envelope(kind: Friends.readKind, body: body));
      }
      await settled();
      expect(w.mac.marksKept.length, 2);
    });

    test('an envelope with more marks than one holds is taken only as far as one holds', () async {
      final w = await pair();
      await w.phone.sendMine(Envelope(kind: Friends.readKind, body: {'r': {for (var i = 0; i < Friends.readMost + 80; i++) '@f$i': now - i - 1}}));
      await settled();
      expect(w.mac.marksKept.length, Friends.readMost);
    });

    test('the same marks again, and older ones late, change nothing and are not passed on', () async {
      final w = await pair();
      w.mac.readAt['@ben'] = now - 1000;
      await w.phone.sendMine(Envelope(kind: Friends.readKind, body: {'r': {'@ben': now - 1000}}));
      await w.phone.sendMine(Envelope(kind: Friends.readKind, body: {'r': {'@ben': now - 5000}}));
      await settled();
      expect(w.mac.marksKept, isEmpty);
      expect(marksFrom(w.mac), isEmpty);
      expect(w.mac.readAt['@ben'], now - 1000);
    });

    test('a space\'s mark goes to the spaces, and is passed on only where it moved one', () async {
      final w = await pair();
      final spaces = <String, int>{'seedA': now - 9000};
      Friends.spaceRead = (seed, at) {
        if (!spaces.containsKey(seed) || spaces[seed]! >= at) return false;
        spaces[seed] = at;
        return true;
      };
      await w.phone.sendMine(Envelope(kind: Friends.readKind, body: {'r': {'s:seedA': now - 1000, 's:unknown': now - 1000, 's:': now - 1000}}));
      await until(() => marksFrom(w.mac).isNotEmpty);
      expect(spaces, {'seedA': now - 1000});
      expect(marksFrom(w.mac).single.body['r'], {'s:seedA': now - 1000});
      expect(w.mac.marksKept, isEmpty, reason: 'a space is no conversation with a friend');
    });
  });

  group('news and copies', () {
    test('what a friend has just written is news on every device, whatever its time says', () async {
      final w = await pair();
      // The Mac has read this conversation up to a moment ago, and Ben's clock runs behind.
      w.mac.readAt['@ben'] = now;
      expect(await w.onBen.sendText('@matt', 'are you there?'), isTrue);
      await until(() => w.mac.came.isNotEmpty);
      expect(w.phone.cameFresh, [true]);
      expect(w.mac.came.single.words, 'are you there?');
      expect(w.mac.cameFresh, [true], reason: 'the phone had it from Ben himself, and says so');
      // Passed on from the Mac, it is news no longer: a device that gets only that copy goes by its read mark.
      await until(() => w.mac.mineSent.any((e) => e.kind == Friends.copyKind));
      expect(w.mac.mineSent.where((e) => e.kind == Friends.copyKind).single.body.containsKey('n'), isFalse);
    });

    test('a first-hand copy the relay kept until long after is news no longer: the account may have read it since', () async {
      final w = await pair();
      final late = Envelope(kind: Friends.copyKind, at: now - Friends.newsFor.inMilliseconds - 60000, body: {'a': '@ben', 't': 'from this morning', 'i': 'b' * 32, 'at': now - 3 * hour, 'o': false, 'n': 1});
      await w.phone.sendMine(late);
      final live = Envelope(kind: Friends.copyKind, body: {'a': '@ben', 't': 'just now', 'i': 'c' * 32, 'at': now, 'o': false, 'n': 1});
      await w.phone.sendMine(live);
      await until(() => w.mac.came.length >= 2);
      expect(w.mac.came.map((c) => c.words), ['from this morning', 'just now']);
      expect(w.mac.cameFresh, [false, true]);
    });

    // Matt, 2026-12-04: "a lot of messages we send on phone are lost on desktop".
    test('a copy of what the phone sends that no route took waits and goes when one is back', () async {
      final w = await pair();
      w.phone.mineRefused = true;
      expect(await w.onPhone.sendText('@ben', 'sent with no relay'), isTrue);
      await settled();
      bool onMac() => w.mac.rows.values.any((r) => r.words == 'sent with no relay' && r.state == 'sent');
      expect(onMac(), isFalse);
      w.phone.mineRefused = false;
      w.phone.bump();
      await until(onMac);
      expect(w.mac.rows.values.where((r) => r.words == 'sent with no relay'), hasLength(1));
    });

    test('a copy still waiting when the app closes is sent the next time it opens', () async {
      final app = AppState();
      final w = await pair(phoneApp: app);
      w.phone.mineRefused = true;
      expect(await w.onPhone.sendText('@ben', 'before closing'), isTrue);
      await settled();
      expect(app.choice('copies_out', ''), contains('before closing'));
      await w.onPhone.shutdown();
      w.phone.mineRefused = false;
      final again = Friends(w.phone);
      addTearDown(again.shutdown);
      await again.start(app);
      await until(() => w.mac.rows.values.any((r) => r.words == 'before closing'));
      await until(() => app.choice('copies_out', '').isEmpty);
    });

    test('a copy that says nothing (passed on, or from a build before read marks) is not said to be news', () async {
      final w = await pair();
      await w.phone.sendMine(Envelope(kind: Friends.copyKind, body: {'a': '@ben', 't': 'from last week', 'i': 'a' * 32, 'at': now - 7 * 24 * hour, 'o': false}));
      await until(() => w.mac.came.isNotEmpty);
      expect(w.mac.cameFresh, [false]);
    });
  });

  group('a device coming back', () {
    test('is told every mark, also of conversations nothing was said in since, and each part says its conversation\'s', () async {
      final held = {
        '@ben': <PastRow>[(t: 'read on the phone', at: now - hour, o: false)],
        '@amy': <PastRow>[(t: 'nobody has read this', at: now - hour + 1000, o: false)],
        // Said a month ago, read on the phone this morning: no part of the answer, and still its mark is told.
        '@old': <PastRow>[(t: 'from last month', at: now - 30 * 24 * hour, o: false)],
        // Never opened or answered on the phone: it has no mark for it.
        '@new': <PastRow>[(t: 'hello', at: now - hour + 2000, o: false)],
      };
      final w = await pair(held: held, macStarts: false);
      w.phone.readAt.addAll({'@ben': now - hour, '@old': now - 30 * 24 * hour, '@amy': now - 2 * hour});
      Friends.spaceMarks = () => {'seedA': now - 3 * hour};
      final spaces = <String, int>{};
      Friends.spaceRead = (seed, at) {
        spaces[seed] = at;
        return false;
      };
      await w.onMac.start(AppState()..setFlag('history_done', true));
      await until(() => w.mac.pastKept.length >= 3 && w.mac.marksKept.length >= 3 && spaces.isNotEmpty);
      expect(w.mac.pastKept.keys.toSet(), {'@ben', '@amy', '@new'});
      expect(w.mac.pastMarks['@ben'], now - hour);
      expect(w.mac.pastMarks['@amy'], now - 2 * hour);
      expect(w.mac.pastMarks['@new'], 0, reason: 'read up to nothing: what is in it is unread on the Mac too');
      expect(w.mac.readAt, {'@ben': now - hour, '@old': now - 30 * 24 * hour, '@amy': now - 2 * hour});
      expect(spaces, {'seedA': now - 3 * hour});
    });

    test('answered by a device that keeps no marks, what it is handed says none: nothing is made unread by it', () async {
      final w = await pair(held: {'@ben': <PastRow>[(t: 'hello', at: now - hour, o: false)]}, macStarts: false);
      w.phone.keepsMarks = false;
      await w.onMac.start(AppState()..setFlag('history_done', true));
      await until(() => w.mac.pastKept.isNotEmpty);
      expect(w.mac.pastMarks.containsKey('@ben'), isTrue);
      expect(w.mac.pastMarks['@ben'], isNull);
      await settled();
      expect(marksFrom(w.phone), isEmpty);
    });

    test('back within minutes of its last asking, it asks again when its time comes and not never', () async {
      Friends.sinceEvery = const Duration(milliseconds: 1500);
      final w = await pair(macApp: AppState());
      await until(() => asksFrom(w.mac) == 1);
      // The lid is closed, and opened again a moment later: read on the phone in between, a conversation's mark was
      // handed to nobody.
      w.mac.up = false;
      w.mac.bump();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      w.mac.up = true;
      w.mac.bump();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(asksFrom(w.mac), 1, reason: 'not at once: it has only just asked');
      await until(() => asksFrom(w.mac) == 2);
      expect(asksFrom(w.mac), 2);
      // With no time away, the routes changing (someone came online) asks nothing more.
      w.mac.bump();
      await Future<void>.delayed(const Duration(milliseconds: 1900));
      expect(asksFrom(w.mac), 2);
    });
  });

  test('however the marks cross between two devices, both end at the same ones', () async {
    final w = await pair();
    // Each device reads different conversations up to different moments, at the same time.
    for (var i = 0; i < 30; i++) {
      final onPhone = now - 10000 + (i * 37) % 900, onMac = now - 10000 + (i * 53) % 900;
      w.phone.readAt['@f$i'] = onPhone;
      w.mac.readAt['@f$i'] = onMac;
      w.onPhone.noteRead('@f$i', onPhone);
      w.onMac.noteRead('@f$i', onMac);
    }
    await settled();
    await settled();
    expect(w.phone.readAt, w.mac.readAt);
    for (var i = 0; i < 30; i++) {
      final onPhone = now - 10000 + (i * 37) % 900, onMac = now - 10000 + (i * 53) % 900;
      expect(w.phone.readAt['@f$i'], onPhone > onMac ? onPhone : onMac);
    }
    // And it comes to rest: nothing more is said.
    final said = marksFrom(w.phone).length + marksFrom(w.mac).length;
    await settled();
    expect(marksFrom(w.phone).length + marksFrom(w.mac).length, said);
  });
}
