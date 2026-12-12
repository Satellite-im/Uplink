import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account_crypto.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/curl_sync.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/plugins/plugin_sync.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/relay.dart';

/// The counter `n` in the account's sealed blob (the extension's audit, 2026-12-11, finding L4): the blob said nothing
/// of which copy it was, so a relay could hand back an older one, and a service the person stopped syncing came back.
/// Against a real relay over a real socket, as test/curl_relay_test.dart is; the relay here is honest, so an older
/// copy is put there by a device that has seen nothing (which writes a low `n`), or raw, past Me.

Future<void> _until(bool Function() done, {String? reason}) async {
  for (var i = 0; i < 300 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue, reason: reason);
}

/// Plugin sync's device, with one plugin switched on by hand (so it has a list to write) and the account's blob read
/// and written through [me], as the app's own host does (AppPluginSyncHost).
class _Host implements PluginSyncHost {
  _Host(this.me);
  final Me me;
  int read_ = 0, kept_ = 0;
  final prefs = <String, String>{};
  @override
  Future<bool> ready() async => true;
  @override
  Future<Map<String, Object?>?> kept() {
    read_++;
    return me.curlKept(strict: true);
  }

  @override
  Future<void> keep(Map<String, Object?> whole) {
    kept_++;
    return me.curlKeep(whole);
  }

  @override
  String get account => 'acct-1';
  @override
  PluginHere? here(String id) => const PluginHere(on: true);
  @override
  Future<void> turn(String id, bool on) async {}
  @override
  Future<PackFetch> fetch(String packId, String? version) async => PackFetch.never;
  @override
  Map<String, ({bool on, String? version})> chosen() => {'weather': (on: true, version: null)};
  @override
  String read(String key) => prefs[key] ?? '';
  @override
  void write(String key, String value) => prefs[key] = value;
  @override
  int now() => 1000;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Relay relay;
  late int port;
  late Directory dir;
  final words = AccountCrypto.wordsOf(List.filled(16, 3));
  final key = Me.curlKeyOf(words);
  const wait = Duration(seconds: 5);

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('ghost_messaging/sms'),
      (call) async => call.method == 'secretRead' && (call.arguments as Map)['name'] == 'account_words' ? words.join(' ') : null,
    );
    dir = Directory.systemTemp.createTempSync('curln');
    relay = Relay(hub: Hub(handles: Handles(dataDir: dir, config: const HandlesConfig(publicUrl: 'http://127.0.0.1'))));
    port = await relay.start(port: 0);
  });
  tearDown(() async {
    await relay.stop();
    dir.deleteSync(recursive: true);
  });

  // Every device is the one identity, one after the other: the relay takes each for the last come back, so only the
  // newest is connected. [back] connects one again.
  final keys = NetKeys.generate();
  HubCarrier? live;
  tearDown(() async {
    await live?.stop();
    live = null;
  });
  Future<(Me, MemoryMeStore, Future<void> Function() back, HubCarrier Function() hub)> device() async {
    late HubCarrier hub;
    Future<void> connect() async {
      // The one before lets go first: left connected, it would come back by itself and put this one off in turn.
      await live?.stop();
      live = hub = HubCarrier(url: 'ws://127.0.0.1:$port/hub', signer: KeysSigner(keys));
      await hub.start();
      await _until(() => hub.state.value == CarrierState.up, reason: hub.problem);
    }

    await connect();
    final routes = ValueNotifier(0);
    final store = MemoryMeStore();
    final me = Me.forTest();
    await me.start(store, routes, () => hub);
    return (
      me,
      store,
      () async {
        await connect();
        routes.value++;
        await _until(() => me.reachable);
      },
      () => hub,
    );
  }

  /// [whole] put on the relay as it is, with no counter added: what an Uplink before this one, or a relay handing
  /// back an old copy, leaves there.
  Future<void> raw(Me by, HubCarrier hub, Object whole) async {
    expect(hub.sayHandles({'dir': 'curl-keep', 'blob': base64Encode(NetCrypto.seal(key, utf8.encode(whole is String ? whole : jsonEncode(whole))))}), isTrue);
    // The relay answers in order: once the reading after it is answered, the write is in.
    await by.curlKept().timeout(wait);
  }

  int seen(MemoryMeStore store) => int.tryParse(store.choice(Me.curlSeenName(key), '')) ?? 0;

  final discord = {
    'discord': {'cookies': {'token': 'x' * 40}, 'at': 1, 'from': 'Chrome'},
  };

  test('every writer raises the counter, and the sign-ins, the plugin list and the profile\'s words are all still there', () async {
    final (me, store, _, _) = await device();
    // A map made afresh, with no counter of its own.
    await me.curlKeep({'v': 1, 'entries': discord}).timeout(wait);
    var kept = (await me.curlKept(strict: true).timeout(wait))!;
    expect(kept['n'], 1);
    expect(seen(store), 1);

    // The plugin list, as PluginSync keeps it (AppPluginSyncHost.keep is Me.curlKeep).
    final list = {'weather': const SyncedPlugin(on: true, at: 5, version: '1.2.0')};
    await me.curlKeep(PluginSyncList.blobWith(kept, list)).timeout(wait);
    kept = (await me.curlKept(strict: true).timeout(wait))!;
    expect(kept['n'], 2);

    // The profile's words.
    me.setProfile(bio: 'hello');
    await me.syncOwnWords().timeout(const Duration(seconds: 10));
    kept = (await me.curlKept(strict: true).timeout(wait))!;
    expect(kept['n'], 3);

    // A sign-in made on this device.
    final sync = CurlSync.forTest(networks: () => const [], me: () => me)..app = AppState();
    addTearDown(() => sync.app = null);
    await sync.share('slack', {'d': 'dee'}).timeout(const Duration(seconds: 10));
    kept = (await me.curlKept(strict: true).timeout(wait))!;
    expect(kept['n'], 4);
    expect(seen(store), 4);

    expect((kept['entries'] as Map)['discord'], discord['discord']);
    expect(((kept['entries'] as Map)['slack'] as Map)['cookies'], {'d': 'dee'});
    expect(PluginSyncList.parse(kept['plugins']), list);
    expect((((kept['profile'] as Map)['words']) as Map)['t'], isA<int>());

    // A device that comes later takes the counter from what it reads, and writes above it.
    final (later, laterStore, _, _) = await device();
    expect(seen(laterStore), 0);
    kept = (await later.curlKept(strict: true).timeout(wait))!;
    expect(seen(laterStore), 4);
    await later.curlKeep({...kept, 'entries': const <String, Object?>{}}).timeout(wait);
    expect((await later.curlKept(strict: true).timeout(wait))!['n'], 5);
  });

  test('a copy older than one this device has seen is refused, not taken for none, and nothing is written over it', () async {
    final (phone, phoneStore, phoneBack, _) = await device();
    await phone.curlKeep({'v': 1, 'entries': const <String, Object?>{}}).timeout(wait);
    await phone.curlKeep({'v': 1, 'entries': const <String, Object?>{}}).timeout(wait);
    // The person stopped syncing Discord: the newest copy holds no sign-ins.
    await phone.curlKeep({'v': 1, 'entries': const <String, Object?>{}}).timeout(wait);
    expect(seen(phoneStore), 3);

    // The copy from before, with Discord in it, is what the relay holds again (n: 1, from a writer that saw nothing).
    final (other, _, _, _) = await device();
    await other.curlKeep({'v': 1, 'entries': discord}).timeout(wait);
    expect((await other.curlKept(strict: true).timeout(wait))!['n'], 1);

    await phoneBack();
    expect(await phone.curlKept().timeout(wait), isNull, reason: 'nothing is applied from it');
    await expectLater(phone.curlKept(strict: true).timeout(wait), throwsA(isA<MeError>()));
    expect(seen(phoneStore), 3);

    // None of the writers puts anything over what it couldn't read.
    final sync = CurlSync.forTest(networks: () => const [], me: () => phone)..app = AppState();
    addTearDown(() => sync.app = null);
    await sync.share('slack', {'d': 'dee'}).timeout(const Duration(seconds: 10));
    phone.setProfile(bio: 'hello');
    await phone.syncOwnWords().timeout(const Duration(seconds: 10));
    final host = _Host(phone);
    await PluginSync(host: host).sync();
    expect(host.read_, 1, reason: 'the plugin sync did read');
    expect(host.kept_, 0, reason: 'and did not write its list');
    final (reader, _, _, _) = await device();
    final there = (await reader.curlKept(strict: true).timeout(wait))!;
    expect(there, {'v': 1, 'entries': discord, 'n': 1});

    // A copy at least as new as the newest seen is read again.
    await reader.curlKeep({...there, 'n': 2, 'entries': const <String, Object?>{}}).timeout(wait);
    await phoneBack();
    expect((await phone.curlKept(strict: true).timeout(wait))!['n'], 3);
  });

  test('a copy with no counter is read for now; from the day it is needed, only by a device that has never seen one', () async {
    final (me, store, _, hub) = await device();
    await raw(me, hub(), {'v': 1, 'entries': discord});
    expect(await me.curlKept(strict: true).timeout(wait), {'v': 1, 'entries': discord});
    expect(seen(store), 0);
    // Written back, it has one.
    await me.curlKeep({'v': 1, 'entries': discord}).timeout(wait);
    expect(seen(store), 1);

    // Without one again (an Uplink before this one made the blob anew): still read, and the next write is above
    // what this device saw.
    await raw(me, hub(), {'v': 1, 'entries': discord});
    expect(await me.curlKept(strict: true).timeout(wait), {'v': 1, 'entries': discord});
    await me.curlKeep({'v': 1, 'entries': discord}).timeout(wait);
    expect((await me.curlKept(strict: true).timeout(wait))!['n'], 2);

    // From the day: refused here, read by a device that has seen none.
    await raw(me, hub(), {'v': 1, 'entries': discord});
    me.curlNow = () => Me.curlCounterNeededFrom;
    expect(await me.curlKept().timeout(wait), isNull);
    await expectLater(me.curlKept(strict: true).timeout(wait), throwsA(isA<MeError>()));
    me.curlNow = () => Me.curlCounterNeededFrom.subtract(const Duration(seconds: 1));
    expect(await me.curlKept(strict: true).timeout(wait), isNotNull);
    final (fresh, _, _, _) = await device();
    fresh.curlNow = () => Me.curlCounterNeededFrom;
    expect(await fresh.curlKept(strict: true).timeout(wait), {'v': 1, 'entries': discord});
  });

  test('"nothing is kept", from the relay a numbered copy was seen at, is not believed, and nothing is written over it', () async {
    final (me, store, _, hub) = await device();
    await me.curlKeep({'v': 1, 'entries': discord, 'plugins': {'kept': true}}).timeout(wait);
    expect(seen(store), 1);
    expect(store.choice(Me.curlSeenAtName(key), ''), 'ws://127.0.0.1:$port/hub');

    // The relay's slot emptied, past Me: what a relay answering "none" looks like.
    expect(hub().sayHandles({'dir': 'curl-keep', 'blob': ''}), isTrue);
    expect(me.curlLost.value, isFalse);
    expect(await me.curlKept().timeout(wait), isNull);
    expect(me.curlLost.value, isTrue, reason: 'what Settings › Plugins says, since the writers fail quietly');
    await expectLater(me.curlKept(strict: true).timeout(wait), throwsA(isA<MeError>()));

    // None of the writers makes a blob anew in its place.
    final sync = CurlSync.forTest(networks: () => const [], me: () => me)..app = AppState();
    addTearDown(() => sync.app = null);
    await sync.share('slack', {'d': 'dee'}).timeout(const Duration(seconds: 10));
    me.setProfile(bio: 'hello');
    await me.syncOwnWords().timeout(const Duration(seconds: 10));
    final host = _Host(me);
    await PluginSync(host: host).sync();
    expect(host.kept_, 0);
    final (reader, _, _, _) = await device();
    expect(await reader.curlKept(strict: true).timeout(wait), isNull, reason: 'a device that has seen nothing reads none, and nothing was written');
  });

  test('on a relay moved to, where this device has seen no copy, nothing kept is nothing kept', () async {
    // This relay keeps nothing; the copy this device saw was at another.
    final (again, againStore, _, _) = await device();
    againStore.set(Me.curlSeenName(key), '1');
    againStore.set(Me.curlSeenAtName(key), 'wss://elsewhere.example/hub');
    expect(await again.curlKept(strict: true).timeout(wait), isNull);
    expect(again.curlLost.value, isFalse);
    await again.curlKeep({'v': 1, 'entries': discord}).timeout(wait);
    // Written above what it saw, and this relay is now the one.
    expect((await again.curlKept(strict: true).timeout(wait))!['n'], 2);
    expect(againStore.choice(Me.curlSeenAtName(key), ''), 'ws://127.0.0.1:$port/hub');
  });

  test('two devices that write one after the other from the same reading leave the same counter, and both read what is left', () async {
    final (a, aStore, aBack, _) = await device();
    await a.curlKeep({'v': 1, 'entries': const <String, Object?>{}}).timeout(wait);
    final aRead = (await a.curlKept(strict: true).timeout(wait))!;
    final (b, bStore, _, _) = await device();
    final bRead = (await b.curlKept(strict: true).timeout(wait))!;
    await b.curlKeep({...bRead, 'entries': discord}).timeout(wait);
    await aBack();
    await a.curlKeep({...aRead, 'entries': {'slack': 1}}).timeout(wait);
    expect((seen(aStore), seen(bStore)), (2, 2));
    final left = (await a.curlKept(strict: true).timeout(wait))!;
    expect(left, {'v': 1, 'entries': {'slack': 1}, 'n': 2}, reason: 'the last writer\'s, as before');
    final (bAgain, _, _, _) = await device();
    expect((await bAgain.curlKept(strict: true).timeout(wait))!['n'], 2);
  });

  test('a blob that does not open is never taken for none by a writer', () async {
    final (me, _, _, hub) = await device();
    expect(hub().sayHandles({'dir': 'curl-keep', 'blob': base64Encode(utf8.encode('not sealed with the account\'s key at all'))}), isTrue);
    expect(await me.curlKept().timeout(wait), isNull);
    await expectLater(me.curlKept(strict: true).timeout(wait), throwsA(isA<MeError>()));
    final sync = CurlSync.forTest(networks: () => const [], me: () => me)..app = AppState();
    addTearDown(() => sync.app = null);
    await sync.share('slack', {'d': 'dee'}).timeout(const Duration(seconds: 10));
    me.setProfile(bio: 'hello');
    await me.syncOwnWords().timeout(const Duration(seconds: 10));
    await expectLater(me.curlKept(strict: true).timeout(wait), throwsA(isA<MeError>()), reason: 'still the one that does not open');
  });
}
