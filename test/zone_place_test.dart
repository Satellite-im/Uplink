import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/relay_host/relay_host_io.dart';
import 'package:ghost_messaging/relay_host/zone_place.dart';
import 'package:ghost_relay/place.dart';

import 'support/host_support.dart';

/// A relay hosted on this device says where it is as its time zone's city (lib/relay_host/zone_place.dart; Matt,
/// 2026-12-08: "I don't see my relay on the relay map, figure out how to show that"), from the system's own zone table:
/// nothing looked up, never the home itself. Switched off, it says nothing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => HttpOverrides.global = null);

  const table = '# tzdb timezone descriptions\n'
      '#codes\tcoordinates\tTZ\tcomments\n'
      'US\t+404251-0740023\tAmerica/New_York\tEastern (most areas)\n'
      'JP\t+353916+1394441\tAsia/Tokyo\n'
      'AR\t-3436-05827\tAmerica/Argentina/Buenos_Aires\tBuenos Aires (BA, CF)\n';

  test('the zone a link to the zone file names', () {
    expect(zoneOfLink('/var/db/timezone/zoneinfo/America/New_York'), 'America/New_York');
    expect(zoneOfLink('/usr/share/zoneinfo/Europe/Berlin'), 'Europe/Berlin');
    expect(zoneOfLink('/etc/elsewhere'), isNull);
  });

  test('a zone\'s city and place, by the table, with and without seconds, south and west', () {
    final ny = zonePlaceIn(table, 'America/New_York')!;
    expect([ny.city, ny.lat, ny.lon], ['New York', closeTo(40.714, 0.001), closeTo(-74.006, 0.001)]);
    final ba = zonePlaceIn(table, 'America/Argentina/Buenos_Aires')!;
    expect([ba.city, ba.lat, ba.lon], ['Buenos Aires', closeTo(-34.6, 0.001), closeTo(-58.45, 0.001)]);
    expect(zonePlaceIn(table, 'Etc/UTC'), isNull, reason: 'not a city: no place');
    expect(zoneCoordinates('+40425-0740023'), isNull);
  });

  test('this computer\'s own, where it has a zone table', () {
    final here = thisDeviceZonePlace();
    if (File('/usr/share/zoneinfo/zone.tab').existsSync() && Link('/etc/localtime').existsSync()) {
      expect(here == null || (here.lat.abs() <= 90 && here.lon.abs() <= 180 && here.city.isNotEmpty), isTrue);
    }
  });

  test('the hosted relay says its zone\'s city in its hello, and says none once switched off', () async {
    const ny = RelayPlace(city: 'New York', lat: 40.7142, lon: -74.0064);
    final k = Kept();
    final host = makeHost(k, zonePlace: () => ny);
    addTearDown(host.shutdown);
    expect([host.placeCity, host.placeShown], ['New York', true]);
    await host.setOn(true);
    Future<Object?> said() async {
      final link = await host.dialHere();
      final hello = jsonDecode((await link.said.first) as String) as Map;
      await link.close();
      return hello['place'];
    }

    expect(await said(), {'city': 'New York', 'lat': 40.7142, 'lon': -74.0064});
    await host.setPlaceShown(false);
    expect(k.choices[RelayHost.placeKey], 'off');
    expect(host.hub, isNotNull, reason: 'started again');
    expect(await said(), isNull);
    await host.setPlaceShown(true);
    expect(await said(), isA<Map>());
  });

  test('with no zone it has no city, and its hello says no place', () async {
    final host = makeHost(Kept(), zonePlace: () => null);
    addTearDown(host.shutdown);
    expect(host.placeCity, isNull);
    await host.setOn(true);
    final link = await host.dialHere();
    expect((jsonDecode((await link.said.first) as String) as Map).containsKey('place'), isFalse);
    await link.close();
  });
}
