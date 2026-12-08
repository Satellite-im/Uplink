// Matt, 2026-12-07: "often times when i chat on mobile and then switch to desktop a bunch of the messages are missing
// and the sidebar of chats don't match up 1 to 1".
//
// The two halves of what keeps an account's devices in step, run together: lib/friends/friends.dart, which sends the
// copies and asks and answers a catching up, on lib/standalone/chats.dart, which keeps the conversations. Each was
// tested against a stand-in for the other (test/dm_sync_devices_test.dart, test/chat_rows_sync_test.dart), and what
// one took for granted of the other showed in neither: an answer to a catching up is cut into rounds by when each
// message was kept, and the store handed over a conversation's newest three hundred by when they were written, so a
// round said it reached past messages it never held.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/friends/friends.dart';
import 'package:ghost_messaging/net/packet.dart';

import 'support/fake_friends.dart';
import 'support/store_port.dart';

/// Waits for [done], and fails where it never comes: a test that waited in vain would otherwise go on to look at
/// whatever is there.
Future<void> until(bool Function() done, String what, {int tries = 500}) async {
  for (var i = 0; i < tries && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue, reason: 'never came: $what');
}

Future<void> settle([int ms = 300]) => Future<void>.delayed(Duration(milliseconds: ms));

typedef World = ({StorePort phone, StorePort mac, Friends onPhone, Friends onMac, AppState phoneApp, AppState macApp});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    Friends.historyPace = Duration.zero;
    Friends.sinceSettle = Duration.zero;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
  });
  tearDown(() {
    Friends.sinceEvery = const Duration(minutes: 10);
    Friends.sinceAnswerEvery = const Duration(minutes: 2);
  });

  final now = DateTime.now().millisecondsSinceEpoch;
  const minute = 60 * 1000, hour = 60 * minute;

  Buddy friend(String username) => Buddy.fromJson({'u': username, 'i': FakePort.idAt('@$username'), 'k': base64Encode(List.filled(65, 4)), 's': 'yes'})!;

  /// The phone and the Mac of one account, friends with [names], each keeping its conversations in a store of its own.
  /// Neither is started: a test fills the stores first, then opens them ([open]).
  World world([List<String> names = const ['ben']]) {
    final friends = [for (final n in names) friend(n)];
    final phone = StorePort('@matt', friends), mac = StorePort('@matt', friends), ben = FakePort('@ben');
    for (final p in [phone, mac]) {
      p.other = ben;
      for (final n in names) {
        p.stand('@$n', friend: 'yes');
      }
    }
    ben.other = phone;
    phone.twin = mac;
    mac.twin = phone;
    final phoneApp = AppState()..setFlag('history_done', true), macApp = AppState()..setFlag('history_done', true);
    final onPhone = Friends(phone), onMac = Friends(mac);
    addTearDown(onPhone.shutdown);
    addTearDown(onMac.shutdown);
    return (phone: phone, mac: mac, onPhone: onPhone, onMac: onMac, phoneApp: phoneApp, macApp: macApp);
  }

  /// Opens both as devices come to a relay: the phone first, while the Mac's app is still closed, so the relay keeps
  /// what the phone sends the account's own name and hands it over once the Mac is there.
  Future<void> open(World w) async {
    w.phone.twinAway = true;
    await w.onPhone.start(w.phoneApp);
    await w.onMac.start(w.macApp);
    w.phone.twinBack();
  }

  /// Each conversation's messages as a device holds them, in the order it shows them.
  Map<String, List<(String, bool)>> said(StorePort p) => {
        for (final t in p.chats.threads.values)
          if (t.rows.isNotEmpty) t.address: [for (final r in t.rows) (r.body, r.out)],
      };

  /// The list of conversations as a device shows it: each with its last line, the newest first.
  List<(String, String)> sidebar(StorePort p) => [
        for (final t in p.chats.sorted()) (t.address, '${p.chats.conversation(t)['snippet']}'),
      ];

  int ends(StorePort p) => p.mineSent.where((e) => e.kind == Friends.sinceEnd).length;

  test('a long conversation the computer never had: every message of it, once, though it is far more than a device takes of one handover', () async {
    final w = world();
    // Two days of talk on the phone, none of which the Mac has: eight hundred lines, kept as they came.
    for (var i = 0; i < 800; i++) {
      final at = now - 2 * 24 * hour + i * minute;
      if (i.isEven) {
        w.phone.chats.textIn('@ben', 'ben says $i', at, fresh: false, mid: 'f$i');
      } else {
        w.phone.chats.textOut('@ben', 'matt says $i', at: at, mid: 'e$i', state: 'sent');
      }
    }
    await open(w);
    await until(() => (w.mac.chats.threads.values.firstOrNull?.rows.length ?? 0) >= 800 && w.macApp.choice('since_by', '').isNotEmpty, 'the Mac in step with the phone');
    expect(said(w.mac)['@ben'], said(w.phone)['@ben'], reason: 'cut at three hundred by when they were written, five hundred were said to be handed over and were not');
    expect(w.macApp.choice('since_by', ''), contains(w.phone.device), reason: 'in step with the phone from here');
    expect(sidebar(w.mac), sidebar(w.phone));
    // And the phone, which asks the Mac in its turn, is handed its own back and keeps nothing twice.
    await until(() => ends(w.mac) >= 1 && w.phoneApp.choice('since_by', '').isNotEmpty, 'the phone in step with the Mac');
    await settle();
    expect(w.phone.chats.threads.values.single.rows, hasLength(800));
    expect(w.mac.chats.threads.values.single.rows, hasLength(800));
  });

  // Found in review, 2026-12-07: a round took them newest kept first, and the computer kept the three the other way
  // round, its list ending on another line.
  test('messages of one time come to the computer in the order the phone shows them, and its list ends on the same line', () async {
    final w = world();
    final at = now - hour;
    w.phone.chats.textOut('@ben', 'see you there', at: at - minute, mid: 'e0', state: 'sent');
    // A friend whose clock is behind: three of Ben's messages kept at one time, in the order they came.
    for (final (i, words) in ['wait', 'what?', 'ok'].indexed) {
      w.phone.chats.textIn('@ben', words, at, fresh: false, mid: 'f$i');
    }
    await open(w);
    await until(() => (said(w.mac)['@ben']?.length ?? 0) == 4 && w.macApp.choice('since_by', '').isNotEmpty, 'the Mac in step with the phone');
    await settle();
    expect(said(w.mac), said(w.phone));
    expect(sidebar(w.mac), sidebar(w.phone));
  });

  test('fifty conversations going at once, a month of them: every message reaches the computer, and the lists match one to one', () async {
    final names = [for (var i = 0; i < 50; i++) 'friend$i'];
    final w = world(names);
    // Twelve messages in each, the conversations taking turns: newest first, every message is in another conversation
    // from the one before it. A round of an answer ended at its thirteenth conversation, so each carried twelve
    // messages, and forty rounds, the most one asking is carried on for, did not reach the oldest; the Mac then took
    // itself to be in step and never asked for them (found in review, 2026-12-07).
    for (var k = 0; k < 12; k++) {
      for (var i = 0; i < names.length; i++) {
        final at = now - 20 * hour + (k * names.length + i) * minute;
        if (k.isEven) {
          w.phone.chats.textIn('@${names[i]}', 'hello $k from ${names[i]}', at, fresh: false, mid: 'f$i-$k');
        } else {
          w.phone.chats.textOut('@${names[i]}', 'hello back $k', at: at, mid: 'e$i-$k', state: 'sent');
        }
      }
    }
    await open(w);
    await until(() => w.mac.chats.threads.length >= 50 && w.macApp.choice('since_by', '').isNotEmpty, 'the Mac in step with the phone');
    expect(said(w.mac), said(w.phone));
    expect(sidebar(w.mac), sidebar(w.phone), reason: 'the same conversations, each with the same last line, in the same order');
  });

  test('two devices that each held part of a conversation before messages had names end with all of it, once', () async {
    final w = world();
    Map<String, Object?> file(List<List<Object>> rows) => {
          'next': 100,
          'threads': [
            {
              'id': 3,
              'a': '@ben',
              'm': 1,
              'u': false,
              'ra': 1,
              'rows': [
                for (var i = 0; i < rows.length; i++) {'i': i + 1, 'b': rows[i][0], 't': rows[i][1], 'o': rows[i][2], 's': rows[i][2] == true ? 'sent' : 'received'},
              ],
            },
          ],
        };
    final t0 = now - 5 * hour;
    // As builds from before kept them: no names, and no time kept. Ben's "ok" and his "ok" again five minutes on are
    // two messages. His "are you there?" came to the phone late, after Matt had written "running late" there, and was
    // kept just after it; the Mac was handed it as Ben's phone stamped it, three minutes earlier.
    w.phone.chats.load(file([
      ['see you at 8', t0, true],
      ['ok', t0 + minute, false],
      ['ok', t0 + 6 * minute, false],
      ['running late', t0 + 20 * minute, true],
      ['are you there?', t0 + 20 * minute + 1, false],
      ['only on the phone', t0 + 30 * minute, false],
    ]));
    w.mac.chats.load(file([
      ['see you at 8', t0, true],
      ['ok', t0 + minute, false],
      ['are you there?', t0 + 17 * minute, false],
      ['running late', t0 + 20 * minute, true],
      ['only on the mac', t0 + 40 * minute, true],
    ]));
    await open(w);
    await until(() => w.macApp.choice('since_by', '').isNotEmpty && w.phoneApp.choice('since_by', '').isNotEmpty, 'each in step with the other');
    await settle(600);
    for (final p in [w.phone, w.mac]) {
      final lines = [for (final r in said(p)['@ben']!) r.$1]..sort();
      expect(lines, ['are you there?', 'ok', 'ok', 'only on the mac', 'only on the phone', 'running late', 'see you at 8'], reason: 'on ${identical(p, w.phone) ? 'the phone' : 'the Mac'}');
    }
    expect(sidebar(w.mac), sidebar(w.phone));
  });

  test('what is said while the computer is closed, and what its copies bring too, is on both once it is back', () async {
    // A device is answered again at once here: the app spaces its answers to one device two minutes apart.
    Friends.sinceAnswerEvery = Duration.zero;
    final w = world();
    await open(w);
    await until(() => w.macApp.choice('since_by', '').isNotEmpty && w.phoneApp.choice('since_by', '').isNotEmpty, 'each in step with the other');
    // Both there: a message from Ben to the phone, and Matt's answer from the Mac, each copied to the other as it goes.
    w.phone.arriveAgain('@ben', Envelope(kind: 'text', body: {'t': 'are you coming?'}));
    await until(() => said(w.mac)['@ben']?.length == 1, 'the copy of what Ben wrote');
    expect(await w.onMac.sendText('@ben', 'on my way'), isTrue);
    await until(() => said(w.phone)['@ben']?.length == 2, 'the copy of what the Mac sent');
    // The Mac's lid shuts: the relay writes the next copies into a connection that has died, then keeps the rest.
    w.phone.mineLost = true;
    w.phone.arriveAgain('@ben', Envelope(kind: 'text', body: {'t': 'bring the keys'}));
    expect(await w.onPhone.sendText('@ben', 'will do'), isTrue);
    await settle();
    w.phone.mineLost = false;
    w.phone.twinAway = true;
    w.phone.arriveAgain('@ben', Envelope(kind: 'text', body: {'t': 'and milk'}));
    await settle();
    expect(said(w.mac)['@ben'], hasLength(2), reason: 'none of it reached the Mac');
    // Opened again: the relay hands over what it kept, the copies nobody answered go again, and the Mac asks for what
    // it missed. All three bring the same messages.
    await w.onMac.shutdown();
    final endsBefore = ends(w.phone);
    await w.onMac.start(w.macApp);
    w.phone.twinBack();
    w.phone.bump();
    await until(() => said(w.mac)['@ben']?.length == 5 && ends(w.phone) > endsBefore, 'the Mac caught up');
    await settle(600);
    expect([for (final r in said(w.mac)['@ben']!) r.$1]..sort(), ['and milk', 'are you coming?', 'bring the keys', 'on my way', 'will do']);
    expect(said(w.phone)['@ben'], hasLength(5));
    expect([for (final r in said(w.phone)['@ben']!) r.$1]..sort(), [for (final r in said(w.mac)['@ben']!) r.$1]..sort());
    expect(sidebar(w.mac).map((c) => c.$1), sidebar(w.phone).map((c) => c.$1));
  });
}
