// ignore_for_file: avoid_print
/// The directory and "me" on Uplink's real relays, as the app's own code meets them (lib/me, lib/souls, lib/invites,
/// lib/feedback, lib/net/homes.dart): usernames, the profile kept on the relay, souls and badges, the phone number's
/// side that sends nothing, add-me links and invite words, where someone lives, and what the feedback route refuses.
///
///     UPLINK_LIVE=1 flutter test test/live/me_directory_live_test.dart
///
/// Uplink's twenty relays are one directory (lib/net/official_relays.dart, sharedHubFor): every `{"dir": …}` an app
/// says on one of the nineteen is answered by the box over the link that relay keeps with it (relay/lib/hub.dart,
/// _sharedWithRooms), and a plain username asked from one of them goes to the box as a lookup on another relay
/// (Buddies._whoisPlain, Homes.whois with Homes.directoryHost).
///
/// What it leaves behind: nothing it can take back. Every username it claims is a random `e2e_` one, given up again
/// at the end whether the test passed or not; every kept blob is emptied; the invite word is dropped. It never sends a
/// text, never files a feedback ticket, never moves Stardust, and never says a real person's name. Each claim leaves
/// the box a locked welcome entry for that throwaway identity (relay/lib/handles.dart _welcome: locked until a number
/// is a month old, which a test identity never has).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/invite_word.dart';
import 'package:ghost_messaging/feedback/feedback_api.dart';
import 'package:ghost_messaging/friends/add_link.dart';
import 'package:ghost_messaging/friends/buddies.dart' show Buddies, BuddiesAcross, BuddiesPort;
import 'package:ghost_messaging/invites/invite_relay.dart';
import 'package:ghost_messaging/invites/invite_seal.dart' show numberHash;
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/me/pictures.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/home_record.dart' show HomeRecord;
import 'package:ghost_messaging/net/homes.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/hub_link.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/net/packet.dart' show Envelope;
import 'package:ghost_messaging/net/relay_choice.dart' show relayHostForLinks;
import 'package:ghost_messaging/site.dart';
import 'package:ghost_messaging/souls/souls_send.dart';
import 'package:ghost_messaging/stardust/stardust_bridge_api.dart';
import 'package:image/image.dart' as img;

import 'live_kit.dart';

// --- this file's own helpers ---------------------------------------------------------------------------------------

final _random = Random.secure();

/// A throwaway username: `e2e_` and eight random letters and digits, nobody's.
String _testName() => 'e2e_${List.generate(8, (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[_random.nextInt(36)]).join()}';

/// A fictional number (555-0100 to 555-0199 are kept for fiction): nothing is ever texted to it here.
const _fictional = '+15550100199';

/// A connection that says which device it is as it signs in, as an app with a device name does: the hub replaces a
/// connection of the same identity and device with a newer one (relay/lib/hub.dart, 4409), so two devices of one
/// identity in this one process each need their own name (HubCarrier.device is one for the whole process).
class _DeviceLink implements HubLink, HubLinkEnd {
  _DeviceLink(this._link, this._device);
  final HubLink _link;
  final String _device;

  @override
  int? get closeCode => switch (_link) { final HubLinkEnd end => end.closeCode, _ => null };

  @override
  Stream<Object> get said => _link.said;

  @override
  void say(Object message) {
    if (message is String && message.contains('"sig"')) {
      final hello = jsonDecode(message) as Map<String, dynamic>;
      hello['device'] = _device;
      return _link.say(jsonEncode(hello));
    }
    _link.say(message);
  }

  @override
  Future<void> close() => _link.close();
}

/// One device of a test identity on one relay: its hub connection, and where asked the app's own Me and Homes on it.
class _Dev {
  _Dev._(this.relay, this.keys, this.hub, this.device);
  final OfficialRelay relay;
  final NetKeys keys;
  final HubCarrier hub;
  final String device;
  final store = MemoryMeStore();
  final Map<String, String> choices = {};
  Me? _me;
  Homes? _homes;
  Me get me => _me!;
  Homes get homes => _homes!;
  String get id => keys.id;
  String get key => base64Encode(keys.public);

  bool _stopped = false;
  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    _homes?.dispose();
    await hub.stop();
  }
}

/// A device of a new identity (of [keys]'s, where given) signed in to [on], up before it returns; stopped as the test
/// ends unless [keep]. [me]: the app's Me started on it, as an install that has spoken to the relay before (greeted at
/// every sign-in), its username settled for this relay before it returns. [homes]: the app's home keeping attached
/// before it signs in, its own record made and taken by the relay before it returns.
Future<_Dev> _up(OfficialRelay on, {NetKeys? keys, String? device, bool me = false, bool homes = false, bool keep = false, Duration within = const Duration(seconds: 20)}) async {
  final k = keys ?? NetKeys.generate();
  final name = device ?? 'e2e-${_random.nextInt(1 << 30).toRadixString(36)}';
  final hub = HubCarrier(url: on.hub, signer: KeysSigner(k), dial: (url) async => _DeviceLink(await dialHub(url), name));
  final d = _Dev._(on, k, hub, name);
  if (!keep) addTearDown(d.stop);
  Completer<Map<String, dynamic>>? ownRecord;
  if (homes) {
    final h = d._homes = Homes(signer: KeysSigner(k), read: (key) => d.choices[key] ?? '', write: (key, v) => d.choices[key] = v);
    ownRecord = Completer();
    hub.homes.listen((m) {
      if (m['dir'] == 'home' && m['a'] == k.id && !ownRecord!.isCompleted) ownRecord.complete(m);
    });
    h.attach(hub);
  }
  unawaited(hub.start());
  await until(() => hub.state.value == CarrierState.up, () => '${on.code}: ${hub.problem ?? hub.state.value.name}', within: within);
  if (me) {
    final m = d._me = Me.forTest();
    d.store.setFlag('me_used', true);
    await m.start(d.store, ChangeNotifier(), () => hub);
    await until(() => d.store.choice(Me.relayName, '') == on.hub, () => '${on.code}: the username was never settled for this relay (ready ${m.ready})');
  }
  if (ownRecord != null) {
    final said = await ownRecord.future.timeout(const Duration(seconds: 20), onTimeout: () => fail('${on.code}: the relay never answered this account\'s own home record'));
    expect(said['ok'], isTrue, reason: '${on.code} refused this account\'s own home record: $said');
  }
  return d;
}

/// Says [what] on [hub] and waits for the answer: the first message whose `dir` is one of [answers] (by default the
/// one asked), or an error about it.
Future<Map<String, dynamic>> _ask(HubCarrier hub, Map<String, Object?> what, {Set<String>? answers, Stream<Map<String, dynamic>>? on, Duration within = const Duration(seconds: 30)}) {
  final want = answers ?? {what['dir']! as String};
  final got = (on ?? hub.handles).firstWhere((m) => want.contains(m['dir']) || (m['dir'] == 'err' && m['about'] == what['dir'])).timeout(within, onTimeout: () => fail('no answer to ${what['dir']} in ${within.inSeconds} s'));
  expect(hub.sayHandles(what), isTrue, reason: 'the hub was not up to say ${what['dir']}');
  return got;
}

/// Who holds [name], asked plainly ({"dir": "whois"}) on [hub].
Future<Map<String, dynamic>> _whois(HubCarrier hub, String name) => _ask(hub, {'dir': 'whois', 'name': name});

/// Gives up whatever username [keys]'s identity holds once the test is over, passed or not: from a connection of its
/// own to the box, and checked.
void _releaseAtEnd(NetKeys keys) => addTearDown(() async {
      final c = await _up(box, keys: keys, device: 'e2e-release', keep: true);
      try {
        final gone = await _ask(c.hub, {'dir': 'release'}, answers: {'released', 'release'});
        final held = await _ask(c.hub, {'dir': 'name'});
        if (gone['dir'] != 'released' || held['k'] != null) print('!! ${keys.id} still holds a username after giving it up: $gone $held');
      } finally {
        await c.stop();
      }
    });

/// How long a relay walked is given to sign a new identity in: the far ones (Johannesburg, once) can take more than 20 s
/// while the walk is about the directory, not about signing in (relays_live_test.dart times that).
const _walkSignIn = Duration(seconds: 45);

/// Runs [each] for every relay of [relays], [atOnce] at a time (each opens its own connection: the network's load kept
/// small), and fails with every relay's problem at once. A relay that fails is tried once more with a new connection,
/// as the app tries again: a far relay's link to the box drops now and then (Johannesburg's did, 2026-12-11: signed in
/// and said nothing for 30 s, or couldn't be reached for 20), and a walk is about what the directory answers. Each
/// such second try is printed.
Future<void> _walk(List<OfficialRelay> relays, Future<void> Function(OfficialRelay r) each, {int atOnce = 4}) async {
  final problems = <String>[];
  for (var i = 0; i < relays.length; i += atOnce) {
    await Future.wait([
      for (final r in relays.skip(i).take(atOnce))
        () async {
          for (var attempt = 1;; attempt++) {
            final t0 = DateTime.now();
            try {
              await each(r);
              print('${r.code}: ok in ${DateTime.now().difference(t0).inMilliseconds} ms${attempt > 1 ? ' (second try)' : ''}');
              return;
            } catch (e) {
              print('${r.code}: FAILED in ${DateTime.now().difference(t0).inMilliseconds} ms (try $attempt): $e');
              if (attempt >= 2) return problems.add('${r.code}: $e');
            }
          }
        }(),
    ]);
  }
  expect(problems, isEmpty);
}

/// A real square JPEG as a profile picture is kept (lib/me/pictures.dart), base64: a 256-pixel gradient.
String _picture() {
  final image = img.Image(width: ProfilePictures.sharpSide, height: ProfilePictures.sharpSide);
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      image.setPixelRgb(x, y, x, y, (x + y) ~/ 2);
    }
  }
  return base64Encode(img.encodeJpg(image, quality: 80));
}

/// A signed POST to [r]'s [path], as the app signs feedback (lib/feedback/feedback_api.dart): its status and body.
Future<({int status, Map body})> _signedPost(OfficialRelay r, String path, List<int> body, NetKeys keys, {bool sign = true}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.postUrl(Uri.https(r.host, path));
    req.headers.contentType = ContentType.json;
    if (sign) {
      final time = DateTime.now().millisecondsSinceEpoch;
      final sig = NetCrypto.sign(keys, utf8.encode('ghost-feedback v1\nPOST\n$path\n$time\n${NetCrypto.hex(NetCrypto.sha256(body))}'));
      req.headers
        ..set('x-ghost-key', base64Encode(keys.public))
        ..set('x-ghost-time', '$time')
        ..set('x-ghost-sig', base64Encode(sig));
    }
    req.contentLength = body.length;
    req.add(body);
    final res = await req.close().timeout(const Duration(seconds: 20));
    final text = await res.transform(utf8.decoder).join();
    Map j;
    try {
      j = jsonDecode(text) as Map;
    } catch (_) {
      j = {'text': text};
    }
    return (status: res.statusCode, body: j);
  } finally {
    client.close(force: true);
  }
}

/// GET of [url] with no JSON expected: its status.
Future<int> _status(Uri url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final res = await (await client.getUrl(url)).close().timeout(const Duration(seconds: 20));
    await res.drain<void>();
    return res.statusCode;
  } finally {
    client.close(force: true);
  }
}

/// The relays walked besides Sydney's, where a test asks from a handful and not from all.
List<OfficialRelay> get _some => [for (final c in ['sea', 'ewr', 'lhr', 'fra', 'sgp', 'nrt']) if (liveRelays.any((r) => r.code == c)) relay(c)];

/// One install of the app that moves from relay to relay, as Settings › Routes or the nearest relay (since 0.13.26)
/// moves it (Net.setHub): the route to the relay left stopped, one to the new relay in its place, the routes said to
/// have changed, and Me left to settle the username for the new relay (Me._relayGreeted).
class _Mover {
  _Mover(this.keys, this.device);
  final NetKeys keys;
  final String device;
  final store = MemoryMeStore();
  final routes = ChangeNotifier();
  final me = Me.forTest();
  HubCarrier? hub;
  bool _started = false;

  Future<void> on(OfficialRelay r) async {
    await hub?.stop();
    final next = hub = HubCarrier(url: r.hub, signer: KeysSigner(keys), dial: (url) async => _DeviceLink(await dialHub(url), device));
    unawaited(next.start());
    await until(() => next.state.value == CarrierState.up, () => '${r.code}: ${next.problem}', within: const Duration(seconds: 20));
    if (!_started) {
      _started = true;
      store.setFlag('me_used', true);
      await me.start(store, routes, () => hub);
    } else {
      routes.notifyListeners();
    }
    await until(() => store.choice(Me.relayName, '') == r.hub, () => 'the username was never settled for ${r.code}');
  }

  Future<void> stop() async => hub?.stop();
}

/// Buddies' port with nothing sent: a friend request "sent" is only counted. What Buddies.add finds is the app's own
/// lookup over [homes] (and [dir] where it asks plainly), as on a phone.
class _QuietPort implements BuddiesPort, BuddiesAcross {
  _QuietPort(this.keys, this.homes, this.dir);
  final NetKeys keys;
  @override
  final Homes? homes;
  final Me dir;
  int sent = 0;
  String _list = '[]';
  final Map<String, String> _choices = {};
  @override
  Future<({String id, String key})> me() async => (id: keys.id, key: base64Encode(keys.public));
  @override
  String? get username => 'e2e_asker';
  @override
  String get displayName => 'E2E test';
  @override
  String get bio => '';
  @override
  Future<({String id, String key})?> whois(String username) => dir.whois(username);
  @override
  Future<void> keep(String json) async => _list = json;
  @override
  Future<String> kept() async => _list;
  @override
  Future<bool> send(String id, Envelope envelope, {bool sealed = true}) async {
    sent++;
    return true;
  }

  @override
  Stream<({String from, Envelope envelope})> get received => const Stream.empty();
  @override
  Stream<({String from, Envelope envelope})> get greetings => const Stream.empty();
  @override
  Listenable get homesChanged => ChangeNotifier();
  @override
  bool passedOn(String id) => true;
  @override
  String? refusedWhy(String id) => null;
  @override
  String recall(String key) => _choices[key] ?? '';
  @override
  void remember(String key, String value) => _choices[key] = value;
}

void main() {
  setUpAll(openNetwork);
  const long = Timeout(Duration(minutes: 6));

  group('usernames', () {
    test('claimed from Sydney: found from every relay (capitals or not), nobody else\'s to claim, the second device\'s too, renamed, given up, and free again', () async {
      final name = _testName(), renamed = _testName();
      final a = await timed('Sydney signs in with Me', () => _up(relay('syd'), me: true, device: 'e2e-a'));
      _releaseAtEnd(a.keys);
      await timed('claimed @$name from Sydney', () => a.me.claimUsername(name));
      expect(a.me.username, name);
      final mine = await _ask(a.hub, {'dir': 'name'});
      expect([mine['k'], mine['n']], [Me.nameKeyOf(name), name], reason: 'the relay says which name this key holds, with its letters');

      // Found by it from every relay, by its letters in any case, with the key it was claimed with.
      await timed('looked up from every relay', () => _walk(liveRelays, (r) async {
            final asker = await _up(r, within: _walkSignIn);
            for (final asked in [name, name.toUpperCase()]) {
              final w = await _whois(asker.hub, asked);
              expect([w['dir'], w['name'], w['id'], w['key']], ['whois', name, a.id, a.key], reason: 'whois $asked on ${r.code}: $w');
            }
            await asker.stop();
          }));

      // As the app asks: Me.whois from another relay.
      final b = await _up(relay('fra'), me: true);
      final found = await timed('Me.whois from Frankfurt', () => b.me.whois(name));
      expect([found?.id, found?.key], [a.id, a.key]);
      expect(await b.me.whois(_testName()), isNull, reason: 'a name nobody has is nobody\'s');

      // Nobody else may have it, in any case.
      final d = await _up(relay('ewr'), me: true);
      await expectLater(d.me.claimUsername(name), throwsA(isA<MeError>().having((e) => e.message, 'message', '@$name is taken.')));
      await expectLater(d.me.claimUsername(name.toUpperCase()), throwsA(isA<MeError>()));
      expect(d.me.username, isNull);

      // A second device of the same identity, on London with nothing kept, is told the name its key holds.
      final a2 = await timed('the second device signs in on London', () => _up(relay('lhr'), keys: a.keys, me: true, device: 'e2e-a2'));
      expect(a2.me.username, name, reason: 'the second device shows the name the account holds');

      // Renamed: the old name is nobody's, the new one hers, as both devices and every relay see it.
      await timed('renamed from Sydney', () => a.me.claimUsername(renamed));
      expect((await _whois(b.hub, name))['none'], isTrue, reason: 'the name given up by the rename is free');
      expect((await _whois(b.hub, renamed))['id'], a.id);
      expect((await _ask(a2.hub, {'dir': 'name'}))['n'], renamed, reason: 'the second device is told the new name');

      // Given up from the second device: nobody's from anywhere, and the first device holds none either.
      await timed('given up from London', () => a2.me.releaseUsername());
      expect(a2.me.username, isNull);
      for (final r in _some.take(3)) {
        final asker = await _up(r);
        expect((await _whois(asker.hub, renamed))['none'], isTrue, reason: '${r.code} still finds the name given up');
        await asker.stop();
      }
      expect((await _ask(a.hub, {'dir': 'name'}))['k'], isNull);

      // And free: someone else may claim the first name now, and gives it up again.
      _releaseAtEnd(d.keys);
      await d.me.claimUsername(name);
      expect((await _whois(b.hub, name))['id'], d.id);
      await d.me.releaseUsername();
      expect((await _whois(b.hub, name))['none'], isTrue);
    }, skip: unlessLive, timeout: long);

    // Me settles a username for each relay as if each were its own directory (GMFB-25, lib/me/me.dart _relayGreeted):
    // the name it had on each, by address (`me_names`), and the relays where it was given up (`me_names_none`). On
    // Uplink's relays there is one directory (sharedHubFor), so a name given up while on one relay is given up on all
    // of them. Found 2026-12-11: greeted by another relay it had used, the app found none held, saw no "given up" for
    // that relay's address, and claimed the name it had there again by itself. Now a move between two of them takes
    // what the one directory says (Me.oneDirectory; test/username_relays_test.dart, in memory).
    test('given up while on Frankfurt, a username is not claimed again by itself when the app goes back to Sydney', () async {
      final name = _testName();
      final m = _Mover(NetKeys.generate(), 'e2e-mover');
      addTearDown(m.stop);
      _releaseAtEnd(m.keys);
      await m.on(relay('syd'));
      await m.me.claimUsername(name);
      await m.on(relay('fra'));
      expect(m.me.username, name, reason: 'the same name on Frankfurt: one directory');
      await m.me.releaseUsername();
      expect([m.me.username, (await _ask(m.hub!, {'dir': 'name'}))['k']], [null, null]);
      await timed('back on Sydney', () => m.on(relay('syd')));
      final held = await _ask(m.hub!, {'dir': 'name'});
      print('back on Sydney: the app shows ${m.me.username}, the directory says ${held['n']}; kept: ${m.store.choice(Me.namesName, '')}, given up at ${m.store.choice(Me.givenUpName, '')}');
      expect(m.me.username, isNull, reason: 'the name given up was claimed again by itself');
      expect(held['k'], isNull, reason: 'the directory holds the name given up for this identity again');
    }, skip: unlessLive, timeout: long);

    test('given up by the account\'s other device, a username is not claimed back when this device moves to another relay', () async {
      final name = _testName();
      final phone = _Mover(NetKeys.generate(), 'e2e-phone');
      addTearDown(phone.stop);
      _releaseAtEnd(phone.keys);
      await phone.on(relay('syd'));
      await phone.me.claimUsername(name);
      final mac = await _up(relay('lhr'), keys: phone.keys, me: true, device: 'e2e-mac');
      expect(mac.me.username, name);
      await mac.me.releaseUsername();
      await mac.stop();
      await timed('the phone moves to Frankfurt', () => phone.on(relay('fra')));
      final held = await _ask(phone.hub!, {'dir': 'name'});
      print('the phone on Frankfurt shows ${phone.me.username}; the directory says ${held['n']}');
      expect(held['k'], isNull, reason: 'the name the account gave up was claimed back by its other device');
      expect(phone.me.username, isNull);
    }, skip: unlessLive, timeout: long);

    test('what can\'t be a username is refused before anything is kept', () async {
      final a = await _up(relay('syd'), me: true);
      for (final bad in ['ab', 'e2e_${'x' * 20}', '_e2e', 'e2e!bad', 'e2e..x']) {
        final said = await _ask(a.hub, {'dir': 'claim', 'name': bad});
        expect([said['dir'], said['about']], ['err', 'claim'], reason: '"$bad": $said');
        final w = await _whois(a.hub, bad);
        expect(w['none'], isTrue, reason: 'whois "$bad": $w');
      }
      expect((await _ask(a.hub, {'dir': 'name'}))['k'], isNull);
    }, skip: unlessLive, timeout: long);

    // Asked plainly, as an app from before the automod (or a changed one) asks: the relay itself refuses it.
    test('on every relay: a username with a slur or hate in it, however hidden, is not given', () async {
      await timed('every relay', () => _walk(liveRelays, (r) async {
            final c = await _up(r, within: _walkSignIn);
            for (final bad in ['n1gg3r', 'kill.all.jews']) {
              final said = await _ask(c.hub, {'dir': 'claim', 'name': bad});
              if (said['ok'] == true) await _ask(c.hub, {'dir': 'release'}, answers: {'released', 'release'});
              expect([said['dir'], said['ok'], said['err']], ['claim', false, 'unfit'], reason: '"$bad": $said');
              expect((await _whois(c.hub, bad))['none'], isTrue, reason: 'somebody holds "$bad"');
            }
            expect((await _ask(c.hub, {'dir': 'name'}))['k'], isNull);
            await c.stop();
          }));
    }, skip: unlessLive, timeout: long);

    test('the app refuses a username with hate in it before asking, and says so', () async {
      final a = await _up(relay('syd'), me: true);
      await expectLater(a.me.claimUsername('n1gg3r'), throwsA(isA<MeError>().having((e) => e.message, 'message', 'That username isn\'t allowed. Choose another.')));
      expect(a.me.username, isNull);
    }, skip: unlessLive, timeout: long);
  });

  group('homes', () {
    test('someone on Sydney is found from Frankfurt as the app finds them (through Frankfurt\'s link to the box), and Sydney keeps where they live', () async {
      final name = _testName();
      final a = await timed('Sydney signs in with Me and its home record', () => _up(relay('syd'), me: true, homes: true));
      _releaseAtEnd(a.keys);
      final rec = a.homes.mine!;
      final sydney = HomeRecord.check(rec.toJson(), forId: a.id)!;
      expect(sydney.h, [relay('syd').hub], reason: 'the record names Sydney as Sydney names itself');
      // Sydney keeps it, and says it back to its own holder (and to nobody else).
      final back = await _ask(a.hub, {'dir': 'home?', 'a': a.id}, on: a.hub.homes);
      expect(back['rec'], isA<Map>(), reason: 'Sydney holds no record of this account: $back');
      expect(HomeRecord.check(back['rec'], forId: a.id, forKey: a.key)?.n, rec.n);
      await a.me.claimUsername(name);

      final b = await _up(relay('fra'), homes: true);
      expect(b.homes.onOfficial, isTrue);
      expect(b.homes.directoryHost, backendHost, reason: 'a plain username is asked of the box from another official relay');
      expect(b.hub.relay?.fed, isTrue, reason: 'Frankfurt says it talks to other relays');
      final stranger = await _ask(b.hub, {'dir': 'home?', 'a': a.id}, on: b.hub.homes);
      expect(stranger['none'], isTrue, reason: 'nobody is told another\'s record by asking for it');

      final found = await timed('Homes.whois from Frankfurt', () => b.homes.whois(name, backendHost));
      expect(found, isNotNull, reason: 'Frankfurt found nobody by @$name');
      expect([found!.id, found.key, found.here], [a.id, a.key, false]);
      expect(Buddies.keyMatches((id: found.id, key: found.key), a.id), isTrue);
      expect(found.home?.h, [relay('syd').hub], reason: 'the box tells where @$name lives with the name, as a linked relay is told it');
      expect(await b.homes.whois(_testName(), backendHost), isNull, reason: 'a name nobody has');
      // A name on a relay that is no relay is never dialled.
      await expectLater(b.homes.whois(name, '127.0.0.1'), throwsA(isA<HomeError>()));
    }, skip: unlessLive, timeout: long);

    // Uplink's relays are one directory (Matt, 2026-12-06: "usernames are not suffixed and all users can be on
    // different relays and still part of the same overall network"), and the box goes by several names: its own
    // (deepspaceshipping.co, sea.deepspaceshipping.co), the site's (satellite.im) and the ones from before (gogho.st).
    // On the box every one of them is "here" (Homes.isHere, by _ownRelayByAlias), so `maya@satellite.im` is @maya. Found
    // 2026-12-11: on the nineteen others only deepspaceshipping.co and the relays' own names worked: `maya@satellite.im`
    // was asked of a relay called satellite.im over the relay's links (Buddies.add -> Homes.whois -> federation's
    // _whoisFromApp), which refused, and the person was told "satellite.im doesn't take messages from your relay." The
    // add-me page asks exactly that where a link's plain name finds nobody from a relay other than the box
    // (lib/ui/add_me.dart addPlan: onDefault is false there, so `then` is name@satellite.im). Now every one of the box's
    // names is "here" from any official relay (Homes.isHere; test/homes_box_names_test.dart, in memory).
    test('a username written with any of Uplink\'s own names after it is the same person, from the box and from Frankfurt alike', () async {
      final name = _testName();
      final a = await _up(relay('syd'), me: true, homes: true);
      _releaseAtEnd(a.keys);
      await a.me.claimUsername(name);
      final problems = <String>[];
      for (final on in [box, relay('fra')]) {
        final b = await _up(on, me: true, homes: true);
        for (final host in [backendHost, 'sea.$backendHost', siteHost, 'gogho.st', 'syd.$backendHost']) {
          final buddies = Buddies(_QuietPort(b.keys, b.homes, b.me));
          await buddies.start();
          try {
            final got = await buddies.add('$name@$host');
            if (got.id != a.id) problems.add('from ${on.code}, $name@$host is ${got.id}, not the claimer');
            print('from ${on.code}: $name@$host is the claimer, kept as ${got.username}');
          } on MeError catch (e) {
            problems.add('from ${on.code}, $name@$host: "$e"');
            print('from ${on.code}: $name@$host refused: $e');
          } finally {
            buddies.dispose();
          }
        }
        // A name nobody has, written the way the add-me page writes its second try: nobody, not a refusal.
        final buddies = Buddies(_QuietPort(b.keys, b.homes, b.me));
        await buddies.start();
        final nobody = _testName();
        try {
          await buddies.add('$nobody@$siteHost');
          problems.add('from ${on.code}, $nobody@$siteHost was found');
        } on MeError catch (e) {
          if (!e.message.startsWith('Nobody has the username')) problems.add('from ${on.code}, nobody\'s $nobody@$siteHost: "$e"');
        } finally {
          buddies.dispose();
        }
        await b.stop();
      }
      expect(problems, isEmpty);
    }, skip: unlessLive, timeout: long);
  });

  group('profile kept on the relay', () {
    test('a profile picture kept from Sydney is read back by the account\'s other device on Tokyo; too much is refused, and what was kept stays', () async {
      final picture = _picture();
      expect(picture.length, lessThanOrEqualTo(ProfilePictures.sharpMost), reason: 'a picture as the app sends one');
      final a = await _up(relay('syd'), me: true, device: 'e2e-a');
      // The install's own sealed blob (Me.keep, `keep`/`kept`): its key goes with the account's backup, so the other
      // device has it.
      final profile = {'n': 'E2E test', 'p': picture, 'h': ProfilePictures.hashOf(picture)};
      await timed('kept from Sydney', () => a.me.keep({'profile': profile}));
      addTearDown(() async {
        final c = await _up(box, keys: a.keys, device: 'e2e-clear', keep: true);
        try {
          await _ask(c.hub, {'dir': 'keep', 'blob': ''});
          await _ask(c.hub, {'dir': 'curl-keep', 'blob': ''});
        } finally {
          await c.stop();
        }
      });
      final a2 = await _up(relay('nrt'), keys: a.keys, me: true, device: 'e2e-a2');
      a2.store.set('kept_key', a.store.choice('kept_key', ''));
      final read = await timed('read back on Tokyo', () => a2.me.kept());
      expect((read?['profile'] as Map?)?['p'], picture);
      expect(ProfilePictures.hashOf((read!['profile'] as Map)['p'] as String), profile['h']);

      // More than an install may keep: refused, from any relay, and the blob kept before is still there.
      final tooMuch = await _ask(a2.hub, {'dir': 'keep', 'blob': 'A' * (256 * 1024 + 1)});
      expect([tooMuch['dir'], tooMuch['err']], ['err', 'That is more than can be kept.']);
      expect(((await a.me.kept())?['profile'] as Map?)?['p'], picture);

      // The account's shared slot (`curl-keep`, one for all its devices): the same, with its own limit.
      final slot = base64Encode(NetCrypto.seal(NetCrypto.randomBytes(32), utf8.encode(jsonEncode({'v': 1, 'profile': profile}))));
      expect((await _ask(a.hub, {'dir': 'curl-keep', 'blob': slot}))['ok'], isTrue);
      expect((await _ask(a2.hub, {'dir': 'curl-kept'}))['blob'], slot);
      final slotTooMuch = await _ask(a2.hub, {'dir': 'curl-keep', 'blob': 'A' * (128 * 1024 + 1)});
      expect([slotTooMuch['dir'], slotTooMuch['err']], ['err', 'That is more than can be kept.']);
      expect((await _ask(a.hub, {'dir': 'curl-kept'}))['blob'], slot);

      // Another identity reads none of it.
      final b = await _up(relay('fra'));
      expect((await _ask(b.hub, {'dir': 'kept'}))['blob'], isNull);
      expect((await _ask(b.hub, {'dir': 'curl-kept'}))['blob'], isNull);
      // What the app keeps of a picture itself: too long, or not base64, is not kept.
      ProfilePictures.instance.keep('e2e-test', 'A' * (ProfilePictures.most + 4));
      expect(ProfilePictures.instance.of('e2e-test'), isNull);
    }, skip: unlessLive, timeout: long);
  });

  group('souls, badges and the number', () {
    test('on every relay: hello says no souls and that a code can be texted, souls? says none, no badge for a fresh identity or an unknown username, and the admin page answers nothing', () async {
      final unknown = _testName();
      await timed('every relay', () => _walk(liveRelays, (r) async {
            final c = await _up(r, within: _walkSignIn);
            final hello = await _ask(c.hub, {'dir': 'hello'});
            expect([hello['souls'], hello['special'], hello['listed'], hello['watching']], [0, isEmpty, false, 0], reason: 'hello: $hello');
            expect((hello['ways'] as Map?)?['phone'], 'text', reason: 'the relay can\'t text a code: ${hello['ways']}');
            final souls = await _ask(c.hub, {'dir': 'souls?'}, answers: {'souls'});
            expect([souls['n'], souls['special']], [0, isEmpty], reason: 'souls?: $souls');
            final badges = await _ask(c.hub, {'dir': 'badges', 'ids': [c.id], 'names': [unknown]});
            expect(badges, {'dir': 'badges', 'ids': <Object?>[], 'names': <Object?>[]});
            final admin = await _ask(c.hub, {'dir': 'admin-users'});
            expect([admin['dir'], admin['ok']], ['admin-users', false], reason: 'the admin page answered a stranger: $admin');
            expect(admin.containsKey('users'), isFalse);
            await c.stop();
          }));
    }, skip: unlessLive, timeout: long);

    test('the admin sign-in, a badge not one\'s own, a code never asked for: each refused, nothing texted', () async {
      final a = await _up(relay('syd'), me: true);
      // No password is sent: an identity that isn't the admin's is refused before any is looked at.
      final login = await _ask(a.hub, {'dir': 'admin-login'}, answers: {'admin'});
      expect(login['ok'], isFalse);
      expect((await _ask(a.hub, {'dir': 'admin-log'}))['ok'], isFalse, reason: 'still not signed in');
      final show = await _ask(a.hub, {'dir': 'showcase', 'badge': 'e2e-not-a-badge'}, answers: {'souls'});
      expect([show['dir'], show['err']], ['err', 'That badge isn\'t yours.']);
      // The phone number's side that sends nothing: whether a code can be texted (Me.texts, from hello), and a code
      // for a number never texted one refused before the texting service is asked.
      expect(a.me.texts, isTrue);
      await expectLater(a.me.tryCode(_fictional, '123456'), throwsA(isA<MeError>().having((e) => e.message, 'message', 'Ask for a code first. One lasts ten minutes.')));
      expect(a.me.number, isNull);
      final badges = await a.me.badges([a.id], [_testName()]);
      expect([badges.ids, badges.names], [isEmpty, isEmpty]);
    }, skip: unlessLive, timeout: long);

    test('the box over HTTP: no Stardust for a fresh identity, no receipt for a sending that never was', () async {
      final keys = NetKeys.generate();
      final souls = await timed('POST /stardust/souls', () => StardustBridgeApi(hubUrl: sharedHubFor(relay('syd').hub), signer: KeysSigner(keys)).souls());
      expect([souls['n'], souls['special']], [0, isEmpty], reason: '$souls');
      final receipt = await timed('POST /souls/receipt', () => SoulsApi(hubUrl: sharedHubFor(relay('fra').hub), signer: KeysSigner(keys)).receipt(SoulsCard.newId()));
      expect(receipt, isNull);
    }, skip: unlessLive, timeout: long);
  });

  group('invites', () {
    test('an add-me link made on Sydney names no relay, and is resolved from London to its maker as Buddies.add checks it; the site\'s page is there', () async {
      final name = _testName();
      final a = await _up(relay('syd'), me: true);
      _releaseAtEnd(a.keys);
      await a.me.claimUsername(name);
      expect(relayHostForLinks(relay('syd').hub), isNull, reason: 'an official relay is never named in a link');
      final link = addMeLink(name, id: a.id, relay: relayHostForLinks(relay('syd').hub));
      expect(link, '$siteUrl/add/$name#${a.id}');
      expect([addLinkUsername(link), addLinkKey(link), addLinkRelay(link)], [name, a.id, null]);

      final b = await _up(relay('lhr'), homes: true);
      final found = await timed('resolved from London', () => b.homes.whois(addLinkUsername(link)!, b.homes.directoryHost ?? backendHost));
      expect(found, isNotNull);
      expect(Buddies.keyMatches((id: found!.id, key: found.key), addLinkKey(link)!), isTrue, reason: 'the relay gave @$name to the key the link names');
      // A link whose key is someone else's: the same answer doesn't match it.
      expect(Buddies.keyMatches((id: found.id, key: found.key), NetKeys.generate().id), isFalse);
      expect(await _status(Uri.parse('$siteUrl/add/$name')), 200, reason: 'the add-me page for someone without the app');
    }, skip: unlessLive, timeout: long);

    test('a circle\'s invite word set on Sydney is found from Frankfurt and over HTTP, refused to another, and dropped; an unknown word is nobody\'s everywhere', () async {
      final word = 'e2e-${_testName().substring(4)}';
      final link = '$siteUrl/join/#c.${NetCrypto.hex(NetCrypto.randomBytes(32))}.${base64Url.encode(utf8.encode('E2E test')).replaceAll('=', '')}';
      final a = await _up(relay('syd')), b = await _up(relay('fra'));
      final mine = InviteWords(ask: (w) => askHub(a.hub, w)), theirs = InviteWords(ask: (w) => askHub(b.hub, w));
      await timed('set on Sydney', () => mine.claim(word, link));
      addTearDown(() => mine.drop(word).catchError((Object _) {}));
      expect(await timed('found from Frankfurt', () => theirs.resolve(word)), link);
      await expectLater(theirs.claim(word, link), throwsA(isA<InviteRelayError>()));
      await expectLater(theirs.drop(word), throwsA(isA<InviteRelayError>()));
      // The site's /c/ page asks its own address (site/c/index.html), and the box answers it too.
      for (final host in [siteHost, backendHost]) {
        final got = await _getJson(host, '/word/${inviteWordHash(word)}');
        expect(got.status, 200, reason: 'GET https://$host/word/…');
        expect(openInviteWord(word, (got.body! as Map)['b'] as String), link);
      }
      await mine.drop(word);
      for (final r in _some.take(3)) {
        final c = await _up(r);
        expect(await InviteWords(ask: (w) => askHub(c.hub, w)).resolve(word), isNull, reason: '${r.code} still has the dropped word');
        await c.stop();
      }
      expect((await _getJson(backendHost, '/word/${inviteWordHash(word)}')).status, 404);
    }, skip: unlessLive, timeout: long);

    test('waiting invites: a fresh identity can neither leave one for a number nor read a number\'s', () async {
      final a = await _up(relay('syd'));
      final h = numberHash(_fictional);
      await expectLater(askHub(a.hub, {'dir': 'invite', 'list': [{'h': h, 'b': base64Encode(NetCrypto.randomBytes(64))}]}), throwsA(isA<InviteRelayError>().having((e) => e.message, 'message', 'Verify your number in Settings first.')));
      await expectLater(askHub(a.hub, {'dir': 'invites', 'h': h}), throwsA(isA<InviteRelayError>().having((e) => e.message, 'message', 'Verify this number first.')));
    }, skip: unlessLive, timeout: long);
  });

  group('feedback', () {
    test('a report with nothing said, or that isn\'t one, is refused and files nothing', () async {
      // The app's own check: a blank report is never sent at all.
      var sent = 0;
      await expectLater(
        sendFeedback(
          const FeedbackReport(type: FeedbackType.other, title: 'e2e', text: '   ', platform: 'mac', version: 'test'),
          signer: KeysSigner(NetKeys.generate()),
          hubUrl: box.hub,
          transport: (method, url, headers, body, {required most}) async {
            sent++;
            return (status: 500, headers: const <String, String>{}, body: Uint8List(0));
          },
        ),
        throwsA(isA<FeedbackError>()),
      );
      expect(sent, 0);

      // The box, where the app sends feedback from every official relay (lib/ui/feedback_screen.dart, sharedHubFor).
      final keys = NetKeys.generate();
      expect((await relayGet(box, '/feedback')).status, 405);
      final unsigned = await _signedPost(box, '/feedback', utf8.encode('{}'), keys, sign: false);
      expect(unsigned.status, 401, reason: 'an unsigned report (503 would mean feedback isn\'t set up on the box): ${unsigned.body}');
      final notJson = await _signedPost(box, '/feedback', utf8.encode('this is not a report'), keys);
      expect([notJson.status, notJson.body['error']], [400, 'The feedback couldn\'t be read.']);
      final notAMap = await _signedPost(box, '/feedback', utf8.encode('[]'), keys);
      expect(notAMap.status, 400);
      final blank = await _signedPost(box, '/feedback', utf8.encode(jsonEncode({'type': 'other', 'text': '  ', 'title': 'e2e'})), keys);
      expect([blank.status, blank.body['error']], [400, 'Say what happened, in a few words at least.']);
      final noKind = await _signedPost(box, '/feedback', utf8.encode(jsonEncode({'title': 'e2e'})), keys);
      expect(noKind.status, 400);
    }, skip: unlessLive, timeout: long);
  });

  group('me', () {
    test('the watch list and "tell friends I\'m here" are kept by the relay, and forgotten with everything else', () async {
      final a = await _up(relay('sgp'), me: true);
      expect(a.me.addWatch('discord', ['e2e_watch_${_testName().substring(4)}']), 1);
      final watching = await a.hub.handles.firstWhere((m) => m['dir'] == 'watching').timeout(const Duration(seconds: 20));
      expect(watching['n'], 1);
      a.me.setListed(true);
      await until(() => a.me.listed, () => 'never listed');
      final hello = await _ask(a.hub, {'dir': 'hello'});
      expect([hello['watching'], hello['listed']], [1, true], reason: '$hello');
      await timed('forgetEverything', () => a.me.forgetEverything());
      final after = await _ask(a.hub, {'dir': 'hello'});
      expect([after['watching'], after['listed'], after['links']], [0, false, isEmpty], reason: '$after');
      expect([a.me.watch, a.me.listed], [isEmpty, false]);
    }, skip: unlessLive, timeout: long);
  });
}

/// GET https://[host][path], its status and JSON body.
Future<({int status, Object? body})> _getJson(String host, String path) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final res = await (await client.getUrl(Uri.https(host, path))).close().timeout(const Duration(seconds: 20));
    final text = await res.transform(utf8.decoder).join();
    Object? body;
    try {
      body = jsonDecode(text);
    } catch (_) {}
    return (status: res.statusCode, body: body);
  } finally {
    client.close(force: true);
  }
}
