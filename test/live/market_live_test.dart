// ignore_for_file: avoid_print
/// The plugin Marketplace on Uplink's real relays (relay/lib/market.dart), read as the app reads it (lib/market/): its
/// MarketApi on the relay the app asks (the box, whichever of Uplink's relays the device is on), and its MarketState,
/// which fetches each listed package and lists it only where its SHA-256, its approval under the review key this build
/// pins (marketReviewKeys) and its parse all check out.
///
///     UPLINK_LIVE=1 flutter test test/live/market_live_test.dart
///
/// Folded in from tool/net/live_market_test.dart (which takes a dart-define). It submits nothing for review and
/// reports no plugin that exists: the one signed write is a developer's dry run (`check: true`, which the relay runs
/// every check of and keeps nothing for) and a report of a plugin that isn't there; both are refused, as asked of a
/// throwaway key, and leave nothing but that key's request counts.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/market/market_api.dart';
import 'package:ghost_messaging/market/market_models.dart';
import 'package:ghost_messaging/market/market_state.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart' show KeysSigner;
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/net/official_relays.dart' show OfficialRelay;
import 'package:ghost_messaging/plugins/pack/pack.dart';
import 'package:ghost_messaging/ui/settings_panes.dart' show appVersion;

import 'live_kit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(openNetwork);
  setUp(() {
    // The app's log to the phone's side (MarketState._log), which a test has none of.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
  });

  /// The Marketplace the app asks: Uplink's own relay (MarketApi.live: the device's relay where it is the box, else
  /// Net.defaultHub).
  MarketApi api({KeysSigner? signer}) => MarketApi(hubUrl: Net.defaultHub, signer: signer);

  test('the app asks the box\'s Marketplace from any of Uplink\'s relays, over https', () {
    expect(Net.defaultHub, box.hub);
    expect(marketIsOwn(box.hub), isTrue);
    // A device on another of Uplink's relays is not on "Uplink's own": MarketApi.live falls back to the box.
    for (final r in liveRelays.where((r) => !r.home)) {
      expect(marketIsOwn(r.hub), isFalse, reason: r.code);
    }
    expect(marketUrlFor(Net.defaultHub).toString(), 'https://${box.host}/market');
  }, skip: unlessLive);

  test('what the store takes, as the app reads it, is what this build\'s plugin kit holds packs to', () async {
    final info = await timed('GET /market', () => api().info());
    expect([info.market, info.format, info.open], [1, 'ghost-plugin/1', true]);
    print('limits ${info.limits}');
    // The relay's limits and words are the kit's (packages/uplink_plugin_kit format.dart): a pack the app's form takes
    // is one the store takes, and one it refuses the store refuses.
    expect(info.limits['package'], PackLimits.packageBytes);
    expect(info.limits['icon'], PackLimits.iconChars);
    expect(info.limits['shot'], PackLimits.shotBytes);
    expect(info.limits['shotSide'], PackLimits.shotMax);
    expect(info.limits['shots'], PackLimits.shots);
    expect(info.labels, packLabels.keys.toList());
    expect(info.shelves, packShelves);
    expect(info.hues, packHues);
    expect(info.permissions, [for (final p in PackPermission.values) p.wire]);
  }, skip: unlessLive);

  test('the catalog and the withdrawals read and parse; every listing checks out with this build\'s review key', () async {
    final market = api();
    final catalog = (await timed('GET /market/catalog', () => market.catalog()))!;
    print('${catalog.plugins.length} listed (catalog v${catalog.v}, at ${catalog.at}, etag ${catalog.etag})');
    expect(catalog.v, 1);
    if (catalog.etag != null) {
      expect(await market.catalog(etag: catalog.etag), isNull, reason: 'the same catalog again is a 304, nothing read');
    }
    final revoked = (await market.revoked())!;
    print('${revoked.revoked.length} withdrawn, ${revoked.retired.length} keys retired');
    for (final e in catalog.plugins) {
      // Each entry's package is the one its approval names, and the approval's key is one this build pins.
      final bytes = await market.package(e.sha256);
      expect(sha256Hex(bytes), e.sha256, reason: e.id);
      expect(marketReviewKeys, contains(e.approval.key), reason: '${e.id}: approved by a key this build doesn\'t pin');
    }

    // The app's own reading: each package fetched, checked and parsed; none left out.
    final dir = await Directory.systemTemp.createTemp('uplink-live-market');
    addTearDown(() => dir.delete(recursive: true));
    final app = AppState();
    final installed = InstalledPlugins(root: Directory('${dir.path}/plugins'), storeAllowed: true, devAllowed: false);
    await installed.load(app, appVersion: appVersion);
    expect(installed.reviewKeys, marketReviewKeys);
    final state = MarketState(api: () => market, cache: Directory('${dir.path}/market'), installed: installed, appVersion: appVersion);
    await timed('MarketState.refresh', () => state.refresh(force: true));
    expect(state.problem, isNull, reason: '${state.problem?.code}');
    expect(state.catalog?.plugins.length, catalog.plugins.length);
    final left = {for (final e in catalog.plugins) e.id} ..removeAll({for (final l in state.listings) l.entry.id});
    expect(left, isEmpty, reason: 'listed on the Marketplace but not shown by the app (withdrawn ones aside: ${revoked.revoked.length})');
    for (final l in state.listings) {
      expect([l.pack.id, l.pack.version], [l.entry.id, l.entry.version]);
      print('${l.pack.id} ${l.pack.version} by @${l.pack.developer}: ${l.pack.name}');
    }
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

  test('a throwaway key: nothing of its own, its dry run of the docs\' pack refused, a report of no such plugin refused, nothing kept', () async {
    final key = KeysSigner(NetKeys.generate());
    final market = api(signer: key);
    final mine = await market.mine();
    expect([mine.blocked, mine.submissions, mine.plugins], [false, isEmpty, isEmpty]);
    // The submission form's check before Send (submit_screen.dart). The docs' Bills as it is: its id is the example's.
    final fixture = (jsonDecode(File('test/fixtures/packs/bills.uplinkplugin').readAsStringSync()) as Map).cast<String, Object?>();
    Future<MarketError?> dryRun(Map<String, Object?> pack) async {
      try {
        await market.check(base64Encode(canonicalBytes(pack)));
        return null;
      } on MarketError catch (e) {
        print('dry run of ${pack['id']} by @${pack['developer']}: ${e.code} (${e.status}) ${e.message} ${[for (final i in e.issues) '${i.code} ${i.path}'].join(', ')}');
        return e;
      }
    }

    final example = await dryRun(fixture);
    expect(example?.code, 'invalid_package');
    expect(example!.issues.map((i) => i.code), contains('id_example'));
    // Given an id of its own, it is whole, and refused only because this key is nobody: not the developer it names.
    final own = String.fromCharCodes([for (final b in NetCrypto.randomBytes(10)) 0x61 + b % 26]);
    final renamed = await dryRun({...fixture, 'id': 'live$own'});
    expect(renamed, isNotNull, reason: 'a key that is nobody must not have its package taken');
    expect(renamed!.code, isIn(['needs_verified', 'not_owner', 'too_new']));
    // A report of a plugin the Marketplace doesn't have.
    final none = 'nosuchplugin${DateTime.now().millisecondsSinceEpoch % 100000}';
    await expectLater(market.report(PluginReport(plugin: none, version: '1.0.0', reason: ReportReason.spam, text: 'A live check: there is no such plugin.')), throwsA(isA<MarketError>().having((e) => e.code, 'code', 'not_found').having((e) => e.status, 'status', 404)));
    // A package nobody listed.
    await expectLater(market.package('0' * 64), throwsA(isA<MarketError>().having((e) => e.code, 'code', 'not_found')));
    // Still nothing of its own.
    final after = await market.mine();
    expect([after.submissions, after.plugins], [isEmpty, isEmpty]);
    // Signed asks without an identity are said so before anything is sent.
    await expectLater(api().mine(), throwsA(isA<MarketError>().having((e) => e.code, 'code', 'no_identity')));
  }, skip: unlessLive);

  test('every relay answers its own /market the same way, so an older build pointed at it still reads', () async {
    final problems = <String>[];
    final mine = await relayGet(box, '/market');
    final boxCatalog = await relayGet(box, '/market/catalog');
    // Asked twice before it counts: one blip on the way to one of nineteen servers is the internet, not the relay.
    Future<({int status, Object? body, String text})> ask(OfficialRelay r, String path) async {
      try {
        return await relayGet(r, path);
      } catch (e) {
        print('${r.code} $path: $e, asked again');
        return relayGet(r, path);
      }
    }

    for (final r in liveRelays.where((r) => !r.home)) {
      final ({int status, Object? body, String text}) m, c;
      try {
        m = await ask(r, '/market');
        c = await ask(r, '/market/catalog');
      } catch (e) {
        problems.add('${r.code}: $e');
        continue;
      }
      if (m.status != 200 || c.status != 200) {
        problems.add('${r.code}: /market ${m.status}, catalog ${c.status}');
        continue;
      }
      if (jsonEncode(m.body) != jsonEncode(mine.body)) problems.add('${r.code}: says other limits than the box');
      final ids = [for (final p in ((c.body! as Map)['plugins'] as List)) (p as Map)['id']];
      final boxIds = [for (final p in ((boxCatalog.body! as Map)['plugins'] as List)) (p as Map)['id']];
      if (jsonEncode(ids) != jsonEncode(boxIds)) print('${r.code} lists $ids, the box $boxIds (the app reads the box\'s)');
    }
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));
}
