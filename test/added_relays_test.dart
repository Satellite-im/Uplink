import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/added_relays.dart';
import 'package:ghost_messaging/net/circle_relay_places.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/relay_choice.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/ui/added_relays_section.dart';
import 'package:ghost_messaging/ui/relay_web.dart';

import 'support/space_call_harness.dart';

/// Relays added by hand (lib/net/added_relays.dart) and "Your relays" on Settings › Routes › Relay server
/// (lib/ui/added_relays_section.dart).
void main() {
  /// A relay answers at any address but relay-down.example.com; linked with others where its name says so.
  Future<RelayCheck> check(String url) async {
    if (url.contains('relay-down')) return const RelayCheck.failed('No Uplink relay answered there.');
    return RelayCheck.answered(const Duration(milliseconds: 42), relay: HubRelay(id: 'r', key: 'k', url: url, fed: url.contains('linked')));
  }

  AddedRelays make([String kept = '']) {
    var store = kept;
    return AddedRelays(read: () => store, write: (v) => store = v, check: check);
  }

  test('a relay is kept once one answers, tidied; official ones, unanswering ones and nonsense refused', () async {
    var store = '';
    final r = AddedRelays(read: () => store, write: (v) => store = v, check: check);
    expect(await r.add('linked.example.com'), isNull);
    expect(r.urls, ['wss://linked.example.com/hub']);
    expect(store, '["wss://linked.example.com/hub"]', reason: 'kept with the app\'s choices as a JSON list');
    expect([r.statusOf(r.urls.first)!.ms, r.statusOf(r.urls.first)!.talks], [42, true]);
    expect(await r.add('wss://linked.example.com/hub'), isNull, reason: 'already there: not twice');
    expect(r.urls, hasLength(1));
    expect(await r.add('relay-down.example.com'), 'No Uplink relay answered there.');
    expect(await r.add('fra.deepspaceshipping.co'), contains('Uplink\'s own relays'));
    expect(await r.add('satellite.im'), contains('Uplink\'s own relays'));
    expect(await r.add('   '), contains('isn\'t a relay server\'s address'));
    expect(r.urls, ['wss://linked.example.com/hub']);
    r.remove('wss://linked.example.com/hub');
    expect([r.urls, store], [<String>[], '[]']);
  });

  test('no more than the most; what is kept read back as it was, broken choices as none', () async {
    final r = make();
    for (var i = 0; i < AddedRelays.most; i++) {
      expect(await r.add('r$i.example.com'), isNull);
    }
    expect(await r.add('one-more.example.com'), contains('Remove one'));
    expect(make('not json').urls, isEmpty);
    expect(make('{"a":1}').urls, isEmpty);
    expect(make('["relay.example.com", "relay.example.com", 4]').urls, ['wss://relay.example.com/hub']);
    expect(AddedRelays.hostOf('wss://relay.example.com/hub'), 'relay.example.com');
    expect(AddedRelays.hostOf('wss://relay.example.com:8443/hub'), 'relay.example.com:8443');
  });

  test('asked again while shown: one that stopped answering says so', () async {
    var down = false;
    var store = '';
    final r = AddedRelays(read: () => store, write: (v) => store = v, check: (u) async => down ? const RelayCheck.failed('gone') : check(u));
    await r.add('relay.example.com');
    down = true;
    await r.refresh();
    final s = r.statusOf('wss://relay.example.com/hub')!;
    expect([s.up, s.ms], [false, null]);
    expect(addedRelayWords(s, inUse: false), 'Not answering');
    expect(addedRelayWords(null, inUse: true), 'In use · Asking…');
    expect(addedRelayWords(AddedRelayStatus(up: true, ms: 42, talks: false, at: DateTime(2026)), inUse: false), 'Answers in 42 ms · Not linked with other relays');
  });

  testWidgets('Your relays: each with how it answers, removed by its button, another added by its address', (tester) async {
    final h = await SpaceHarness.load(tester);
    final relays = make();
    await tester.runAsync(() => relays.add('linked.example.com'));
    final box = Padding(padding: const EdgeInsets.all(16), child: Align(alignment: Alignment.topCenter, child: AddedRelaysBox(relays: relays)));
    await h.shoot(tester, box, 'added-relays', size: const Size(420, 420), dir: '../build/relays');
    expect(find.text('linked.example.com'), findsOneWidget);
    expect(find.text('Answers in 42 ms · Linked with other relays'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('added-relay-address')), 'relay-down.example.com');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('added-relay-add')));
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('added-relay-problem')), findsOneWidget);
    expect(relays.urls, hasLength(1));

    await tester.enterText(find.byKey(const ValueKey('added-relay-address')), 'second.example.com');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('added-relay-add')));
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    await tester.pump();
    expect(relays.urls, ['wss://linked.example.com/hub', 'wss://second.example.com/hub']);
    expect(find.byKey(const ValueKey('added-relay-problem')), findsNothing);
    await h.again(tester, 'added-relays-two', dir: '../build/relays');

    await tester.tap(find.byKey(const ValueKey('added-relay-remove-wss://linked.example.com/hub')));
    await tester.pump();
    expect(relays.urls, ['wss://second.example.com/hub']);
    expect(find.text('linked.example.com'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  test('a relay says where it is only as a city and a point on the earth', () {
    final p = RelayPlace.from({'city': '  Reykjavík ', 'lat': 64.15, 'lon': -21.94})!;
    expect([p.city, p.lat, p.lon], ['Reykjavík', 64.15, -21.94]);
    expect(RelayPlace.from(null), isNull);
    expect(RelayPlace.from({'city': '', 'lat': 1, 'lon': 1}), isNull);
    expect(RelayPlace.from({'city': 'X', 'lat': 91, 'lon': 1}), isNull);
    expect(RelayPlace.from({'city': 'X', 'lat': 1, 'lon': -181}), isNull);
    expect(RelayPlace.from({'city': 'X', 'lat': '1', 'lon': 1}), isNull);
    expect(RelayPlace.from({'city': 'x' * 61, 'lat': 1, 'lon': 1})!.city, hasLength(60), reason: 'a long name cut short');
  });

  testWidgets('relays added by hand that say where they are: diamonds on the map, pressed to move to them', (tester) async {
    final h = await SpaceHarness.load(tester);
    const reykjavik = RelayPlace(city: 'Reykjavík', lat: 64.15, lon: -21.94);
    var store = '';
    final added = AddedRelays(
      read: () => store,
      write: (v) => store = v,
      check: (u) async => RelayCheck.answered(const Duration(milliseconds: 64), relay: HubRelay(id: 'r', key: 'k', url: u, fed: true), place: u.contains('ice') ? reykjavik : null),
    );
    await tester.runAsync(() async {
      await added.add('ice.example.com');
      await added.add('nowhere.example.com');
    });
    expect(added.statusOf('wss://ice.example.com/hub')!.place?.city, 'Reykjavík', reason: 'kept from its greeting');
    expect(added.placed.map((a) => a.url), ['wss://ice.example.com/hub'], reason: 'one that says no place is not on the map');
    Future<({int ms, Map<String, Object?>? mesh})?> ask(OfficialRelay r) async => (ms: 30, mesh: null);
    final official = OfficialRelays(ask: ask);
    await tester.runAsync(official.refresh);
    // A circle's relay, hosted at home and reached through its official relay, says Charlotte; another says nothing.
    const charlotte = RelayPlace(city: 'Charlotte', lat: 35.2271, lon: -80.8431);
    final circles = CircleRelayPlaces(
      relays: () => [
        (name: 'c' * 32, addr: 'ghost-relay://${'c' * 32}?via=wss%3A%2F%2Fdeepspaceshipping.co%2Fhub', circle: 'Deep Space Shipping Co'),
        (name: 'd' * 32, addr: 'ghost-relay://${'d' * 32}?via=wss%3A%2F%2Fdeepspaceshipping.co%2Fhub', circle: 'Book club'),
      ],
      check: (a) async => RelayCheck.answered(const Duration(milliseconds: 80), hosted: true, place: a.contains('c' * 32) ? charlotte : null),
    );
    await tester.runAsync(circles.refresh);
    expect(circles.placed.map((p) => [p.circle, p.place.city, p.ms]), [['Deep Space Shipping Co', 'Charlotte', 80]]);
    final picked = <String>[];
    Widget map() => Padding(
          padding: const EdgeInsets.all(16),
          child: Align(alignment: Alignment.topCenter, child: RelayWeb(relays: official, added: added, onPickAdded: picked.add, circles: circles)),
        );
    for (final dark in [false, true]) {
      await h.shoot(tester, map(), 'relay-web-added', size: const Size(720, 500), dark: dark, dir: '../build/relays');
      expect(find.byKey(const ValueKey('relay-web-added-wss://ice.example.com/hub')), findsOneWidget);
      expect(find.byKey(const ValueKey('relay-web-added-wss://nowhere.example.com/hub')), findsNothing);
      expect(find.text('Reykjavík'), findsOneWidget);
      // Among New Jersey's and Mexico City's names there is no room for its own: the diamond, read with its name.
      expect(find.byKey(ValueKey('relay-web-added-circle-${'c' * 32}')), findsOneWidget);
      expect(find.text('Charlotte'), findsNothing);
      expect(find.byKey(ValueKey('relay-web-added-circle-${'d' * 32}')), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Charlotte, 80 ms, Deep Space Shipping Co')), findsOneWidget);
      final mark = tester.getRect(find.byKey(const ValueKey('relay-web-added-mark-wss://ice.example.com/hub')));
      final box = tester.getRect(find.byType(RelayWeb));
      expect(box.contains(mark.center), isTrue);
      // North Atlantic: west of Frankfurt, east of New Jersey, north of both.
      final fra = tester.getRect(find.byKey(const ValueKey('relay-web-fra'))).center;
      expect(mark.center.dx < fra.dx && mark.center.dy < fra.dy, isTrue);
    }
    await tester.tap(find.byKey(const ValueKey('relay-web-added-wss://ice.example.com/hub')));
    await tester.pump();
    expect(picked, ['wss://ice.example.com/hub']);
    await tester.tap(find.byKey(ValueKey('relay-web-added-circle-${'c' * 32}')), warnIfMissed: false);
    await tester.pump();
    expect(picked, ['wss://ice.example.com/hub'], reason: 'a circle\'s relay is only shown: the app goes onto it only by falling back');
    // The map waits a moment after a tap for a second one (a double tap zooms it).
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
  });
}
