/// Where a relay hosted on this device says it is on relay maps (Matt, 2026-12-08: "I don't see my relay on the relay
/// map, figure out how to show that"): the city its time zone is named for, at that city's place in the system's own
/// table of zones (`zone1970.tab`, `zone.tab`), so a relay hosted at home stands near home and never at the home itself.
/// Nothing is looked up anywhere and no location is asked for: a device whose zone isn't one of the table's (UTC), or
/// that has no table (Windows, Android), says no place, and its relay is listed under the map as before.
///
/// A place here is a city and where it is ([ZonePlace]); the relay's own kind (ghost_relay's RelayPlace) is made from it
/// by lib/relay_host/relay_host_io.dart, the one half that names the relay package.
library;

import 'dart:convert';
import 'dart:io';

import '../platform_info.dart';

/// A city, and its latitude and longitude.
typedef ZonePlace = ({String city, double lat, double lon});

/// The zone a link to the system's zone file names (`/var/db/timezone/zoneinfo/America/New_York`: `America/New_York`).
String? zoneOfLink(String target) {
  final i = target.indexOf('zoneinfo/');
  if (i < 0) return null;
  final zone = target.substring(i + 'zoneinfo/'.length);
  return zone.isEmpty ? null : zone;
}

/// [zone]'s city and place in [table], a zone table's text; null where it isn't listed.
ZonePlace? zonePlaceIn(String table, String zone) {
  for (final line in const LineSplitter().convert(table)) {
    if (line.startsWith('#')) continue;
    final f = line.split('\t');
    if (f.length < 3 || f[2].trim() != zone) continue;
    final at = zoneCoordinates(f[1].trim());
    if (at == null) return null;
    return (city: zone.split('/').last.replaceAll('_', ' '), lat: at.lat, lon: at.lon);
  }
  return null;
}

/// A zone table's place, ISO 6709 as it writes it (`+404251-0740023`, `+3544+13941`): degrees and minutes, with
/// seconds where given.
({double lat, double lon})? zoneCoordinates(String s) {
  final m = RegExp(r'^([+-])(\d{2})(\d{2})(\d{2})?([+-])(\d{3})(\d{2})(\d{2})?$').firstMatch(s);
  if (m == null) return null;
  double part(String sign, String d, String mm, String? ss) => (sign == '-' ? -1 : 1) * (int.parse(d) + int.parse(mm) / 60 + int.parse(ss ?? '0') / 3600);
  return (lat: part(m[1]!, m[2]!, m[3]!, m[4]), lon: part(m[5]!, m[6]!, m[7]!, m[8]));
}

/// This device's zone's place; null where it can't be had.
ZonePlace? thisDeviceZonePlace() {
  try {
    var zone = PlatformInfo.environment['TZ']?.replaceFirst(':', '');
    if (zone == null || !zone.contains('/')) {
      zone = null;
      final link = Link('/etc/localtime');
      if (link.existsSync()) zone = zoneOfLink(link.targetSync());
      final named = File('/etc/timezone');
      if (zone == null && named.existsSync()) zone = named.readAsStringSync().trim();
    }
    if (zone == null || zone.isEmpty) return null;
    for (final path in const ['/usr/share/zoneinfo/zone1970.tab', '/usr/share/zoneinfo/zone.tab']) {
      final f = File(path);
      if (!f.existsSync()) continue;
      final place = zonePlaceIn(f.readAsStringSync(), zone);
      if (place != null) return place;
    }
  } catch (_) {}
  return null;
}
