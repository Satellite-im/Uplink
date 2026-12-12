import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/voice/channels.dart' show AppHangoutStore;
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/space_history.dart';

// Matt, 2026-12-05: "cache messages for up to 30 days on the relay so circles and spaces don't loose messages". The relay
// keeps a month of a space, and a device holds it too: in a file a space (lib/voice/space_history.dart), where it held its
// newest 300 in the app's choices, all written again on every message.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const room = 'abcdef0123456789abcdef0123456789';
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('space-history');
    SpaceHistory.instance.dirForTest = dir;
  });
  tearDown(() {
    SpaceHistory.instance.dirForTest = null;
    dir.deleteSync(recursive: true);
  });

  HangoutMessage m(int i, int at) => HangoutMessage(id: 'id${i.toString().padLeft(6, '0')}', from: 'aa', name: 'Ann', text: 'message $i', at: at);

  test('what the choices held is moved into the space\'s file once, and kept there after', () async {
    final app = AppState();
    final old = [m(1, 1000), m(2, 2000)];
    app.keep('hangout_${room}_m', jsonEncode([for (final x in old) x.toStored()]));
    final store = AppHangoutStore(app);
    expect(store.messages(room).map((x) => x.text), ['message 1', 'message 2'], reason: 'read from the choices');
    expect(app.choice('hangout_${room}_m', ''), '', reason: 'the choice emptied, not read again');
    await SpaceHistory.instance.flush();
    expect(File('${dir.path}/$room.json').existsSync(), isTrue);
    expect(store.messages(room).map((x) => x.text), ['message 1', 'message 2'], reason: 'now from the file');
    store.keepMessages(room, [...old, m(3, 3000)]);
    expect(store.messages(room).length, 3, reason: 'what waits to be written is read as it is');
    await SpaceHistory.instance.flush();
    expect(AppHangoutStore(AppState()).messages(room).map((x) => x.text), ['message 1', 'message 2', 'message 3'], reason: 'read back after a restart');
    expect(app.choice('hangout_${room}_m', ''), '');
  });

  test('a burst of messages is made into JSON once, when it is written or read, and the newest of it is what is kept', () async {
    var made = 0;
    for (var i = 1; i <= 50; i++) {
      SpaceHistory.instance.writeLater(room, () {
        made++;
        return jsonEncode([for (var j = 0; j < i; j++) m(j, 1000 + j).toStored()]);
      });
    }
    expect(made, 0, reason: 'nothing is made while messages are still coming');
    expect((jsonDecode(SpaceHistory.instance.read(room)!) as List).length, 50, reason: 'read before it is written, it is the newest');
    expect(made, 1);
    await SpaceHistory.instance.flush();
    expect(made, 1);
    expect((jsonDecode(File('${dir.path}/$room.json').readAsStringSync()) as List).length, 50);

    // The store keeps the list as it stood, whatever becomes of the room's own after.
    final app = AppState();
    final store = AppHangoutStore(app);
    final held = [m(1, 1000), m(2, 2000)];
    store.keepMessages(room, held);
    held.clear();
    await SpaceHistory.instance.flush();
    expect(store.messages(room).map((x) => x.id), ['id000001', 'id000002']);
  });

  test('a month kept where there are files: up to 5,000, none older than 30 days but the newest 300; 300 without files', () {
    final now = DateTime.utc(2026, 12, 5);
    final day = const Duration(days: 1).inMilliseconds;
    final start = now.millisecondsSinceEpoch;
    // 6,000 over the last 20 days: the newest 5,000.
    final busy = [for (var i = 0; i < 6000; i++) m(i, start - 20 * day + i * 200000)];
    final kept = HangoutRoom.kept(busy, now: now);
    expect(kept.length, HangoutRoom.keepMost);
    expect(kept.last.id, busy.last.id);
    // 1,000 from 40 days ago, then 500 this week: the week's, the old ones gone.
    final mixed = [for (var i = 0; i < 1000; i++) m(i, start - 40 * day + i), for (var i = 1000; i < 1500; i++) m(i, start - 5 * day + i)];
    expect(HangoutRoom.kept(mixed, now: now).length, 500);
    // A quiet space, 50 messages two months ago: all still there.
    final quiet = [for (var i = 0; i < 50; i++) m(i, start - 60 * day + i)];
    expect(HangoutRoom.kept(quiet, now: now).length, 50);
    // 400 old ones and nothing newer: the newest 300 stay.
    final old = [for (var i = 0; i < 400; i++) m(i, start - 60 * day + i)];
    expect(HangoutRoom.kept(old, now: now).length, HangoutRoom.keepFew);
    // Without files (a browser): the newest 300, as before.
    SpaceHistory.instance.dirForTest = null;
    expect(HangoutRoom.keep, HangoutRoom.keepFew);
    expect(HangoutRoom.kept(busy, now: now).length, HangoutRoom.keepFew);
  });
}
