// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/circles/invite_word.dart';
import 'package:ghost_messaging/invites/invite_relay.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/kept_files_io.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/ui/circles/alpha_invite.dart' show alphaInviteWord;
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

/// The relay check in the real alpha testers' circle (Matt, 2026-12-06: "wire this circle test up the the official
/// alpha testers circle and create users for each relay so i can better ensure it's working in prod"). One user for
/// each of Uplink's relays, "Relay Madrid" and so on with the username relay.mad, each on its own relay, all members of
/// Alpha Testers (found by its invite word, as the app's banner finds it); each says one line in its General chat (a
/// blend with Deep Space Shipping, so its members read the lines too), and
/// every one must hear every other's, in time. Matt and the testers see the lines arrive.
///
/// The users are kept, so they join once: each one's key, and the circle keys it was handed, are in
/// ~/.config/uplink/relay-check/<code>/ (never in the repo). Coming in again with the same key is no news to anyone (the
/// greeting is drawn once for each member). A user is handed the circle's key by one of the circle's owner's or
/// admins' devices that is up, as anyone new is, so on a first run one of them must be.
///
/// It writes in a real circle, so it runs only when asked:
///   UPLINK_LIVE=1 flutter test test/live_alpha_test.dart
void main() {
  final live = Platform.environment['UPLINK_LIVE'] == '1';
  const inTime = Duration(seconds: 10);
  final home = Platform.environment['HOME'] ?? '.';
  final kept = Directory('$home/.config/uplink/relay-check');

  test('Alpha Testers, a user on every relay: every line heard on every relay', () async {
    HttpOverrides.global = null;
    final people = <({OfficialRelay relay, String name, NetKeys keys, HubCarrier hub, Circles circles})>[];
    final rooms = <HangoutRoom>[];
    try {
      // Each user, as kept (or made and kept, the first time), connected to its own relay.
      for (final r in officialRelays) {
        final dir = Directory('${kept.path}/${r.code}')..createSync(recursive: true);
        final idFile = File('${dir.path}/id.json');
        NetKeys keys;
        if (idFile.existsSync()) {
          keys = NetKeys.fromScalar(NetCrypto.unhex((jsonDecode(idFile.readAsStringSync()) as Map)['k'] as String));
        } else {
          keys = NetKeys.generate();
          idFile.writeAsStringSync(jsonEncode({'k': NetCrypto.hex(keys.scalar), 'relay': r.code, 'made': DateTime.now().toUtc().toIso8601String()}));
          await Process.run('chmod', ['600', idFile.path]);
        }
        final circleKeys = CircleKeys(secrets: FilesFsStore(Directory('${dir.path}/keys')..createSync()), device: _deviceOf(dir));
        await circleKeys.load();
        final name = 'Relay ${r.city}';
        final hub = HubCarrier(url: r.hub, signer: KeysSigner(keys));
        unawaited(hub.start());
        people.add((relay: r, name: name, keys: keys, hub: hub, circles: Circles.forTest(signer: KeysSigner(keys), route: HubVoiceRoute(hub), keys: circleKeys, name: name)));
      }
      await _until(() => people.every((p) => p.hub.state.value == CarrierState.up), const Duration(seconds: 30), () => 'not up: ${[for (final p in people) if (p.hub.state.value != CarrierState.up) '${p.relay.code} ${p.hub.problem ?? p.hub.state.value.name}'].join(', ')}');
      print('all ${people.length} connected');

      // Each one's username, relay.<code>: had once, and the same answer after.
      for (final p in people) {
        final want = 'relay.${p.relay.code}';
        final got = await askHub(p.hub, {'dir': 'claim', 'name': want}).catchError((Object e) => <String, dynamic>{'err': '$e'});
        if (got['ok'] != true) print('@$want: ${got['err']}');
      }

      // The circle, by its invite word, joined by everyone.
      final link = await InviteWords(ask: (what) => askHub(people.first.hub, what)).resolve(alphaInviteWord);
      expect(link, isNotNull, reason: 'no circle holds the invite word $alphaInviteWord');
      final seed = Circle.fromLink(link!)!.seed;
      for (final p in people) {
        p.circles.join(Circle.fromLink(link)!);
      }
      // Its General chat: the text space named General, a blend or not (Alpha Testers' is a blend with Deep Space
      // Shipping, which CircleWelcome.generalSpace passes over, since it greets nowhere a blend's other circle reads).
      CircleSpace? generalOf(Circle? c) => c?.spaces.where((s) => s.name.trim().toLowerCase() == 'general' && s.kind == SpaceKind.text).firstOrNull;
      // Its manifest heard, and its key handed to each (by an owner's or admin's device that is up).
      bool holds(Circles c) {
        final k = c.keys;
        return generalOf(c.bySeed(seed)) != null && (k == null || !k.lacking(seed));
      }

      final t0 = DateTime.now();
      await _until(() => people.every((p) => holds(p.circles)), const Duration(seconds: 120),
          () => 'without the circle\'s key or its General chat: ${[for (final p in people) if (!holds(p.circles)) p.relay.code].join(', ')} (is one of the owner\'s or admins\' devices up?)');
      print('all hold the circle\'s key, ${DateTime.now().difference(t0).inMilliseconds} ms');

      // Each opens its General chat.
      final circle = people.first.circles.bySeed(seed)!;
      final general = generalOf(circle)!;
      for (final p in people) {
        final room = HangoutRoom(channel: p.circles.bySeed(seed)!.channelOf(general), route: HubVoiceRoute(p.hub), name: p.name, signer: KeysSigner(p.keys))..circleKeys = p.circles.keys;
        await room.open();
        rooms.add(room);
      }
      await Future<void>.delayed(const Duration(seconds: 2));

      // Each says one line; when each other hears it is noted.
      final at = DateTime.now().toUtc();
      final stamp = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')} UTC';
      String lineOf(int i) => 'Relay check $stamp · from ${people[i].relay.city}';
      final sent = <String, DateTime>{};
      final heard = [for (final _ in rooms) <String, DateTime>{}];
      for (var i = 0; i < rooms.length; i++) {
        final mine = heard[i];
        rooms[i].addListener(() {
          for (final m in rooms[i].messages) {
            if (sent.containsKey(m.text)) mine.putIfAbsent(m.text, DateTime.now);
          }
        });
      }
      for (var i = 0; i < rooms.length; i++) {
        sent[lineOf(i)] = DateTime.now();
        expect(rooms[i].send(lineOf(i)), isTrue, reason: people[i].relay.code);
      }
      bool allHeard() => [for (var i = 0; i < rooms.length; i++) sent.keys.every((w) => w == lineOf(i) || heard[i].containsKey(w))].every((b) => b);
      String missing() => [
            for (var i = 0; i < rooms.length; i++)
              for (var j = 0; j < rooms.length; j++)
                if (i != j && !heard[i].containsKey(lineOf(j))) '${people[j].relay.code}→${people[i].relay.code}',
          ].join(' ');
      await _until(allHeard, const Duration(seconds: 60), missing);

      var worst = Duration.zero;
      for (var j = 0; j < rooms.length; j++) {
        final took = [for (var i = 0; i < rooms.length; i++) if (i != j) heard[i][lineOf(j)]!.difference(sent[lineOf(j)]!)]..sort();
        if (took.last > worst) worst = took.last;
        print('${people[j].relay.code.padRight(4)} median ${took[took.length ~/ 2].inMilliseconds} ms, slowest ${took.last.inMilliseconds} ms');
      }
      print('${sent.length} lines × ${rooms.length - 1} listeners in Alpha Testers, all heard; slowest ${worst.inMilliseconds} ms');
      expect(worst, lessThan(inTime));
    } finally {
      // The rooms closed and the connections ended; nobody leaves the circle.
      for (final r in rooms) {
        await r.close();
      }
      for (final p in people) {
        await p.hub.stop();
      }
    }
  }, skip: live ? false : 'live: set UPLINK_LIVE=1', timeout: const Timeout(Duration(minutes: 6)));
}

/// The device name a kept user's circle keys go by, made once and kept beside them.
String _deviceOf(Directory dir) {
  final f = File('${dir.path}/device');
  if (f.existsSync()) return f.readAsStringSync().trim();
  final d = NetCrypto.hex(NetCrypto.randomBytes(16));
  f.writeAsStringSync(d);
  return d;
}

Future<void> _until(bool Function() done, Duration within, String Function() why) async {
  final end = DateTime.now().add(within);
  while (!done()) {
    if (DateTime.now().isAfter(end)) fail('not in ${within.inSeconds} s: ${why()}');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}
