/// Where this relay is, as its keeper says it (Matt, 2026-12-07: "Add our custom relays to the relay map but show them
/// up as a different icon than a dot"): `GHOST_PLACE` names the city, `GHOST_PLACE_AT` gives its latitude and longitude
/// (`44.06,-121.31`). Said in the hub's hello as `"place": {"city": …, "lat": …, "lon": …}`, so an app that has added this
/// relay by hand draws it on its relay map. Nothing is looked up anywhere: a relay whose keeper says nothing has no
/// place, and the app lists it under the map as before.
library;

class RelayPlace {
  const RelayPlace({required this.city, required this.lat, required this.lon});
  final String city;
  final double lat, lon;

  /// From the environment; null where either is missing or not a place on Earth.
  static RelayPlace? fromEnvironment(Map<String, String> env) {
    final city = (env['GHOST_PLACE'] ?? '').trim();
    final at = (env['GHOST_PLACE_AT'] ?? '').split(',').map((p) => double.tryParse(p.trim())).toList();
    if (city.isEmpty || city.length > 60 || at.length != 2 || at[0] == null || at[1] == null) return null;
    final lat = at[0]!, lon = at[1]!;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return null;
    return RelayPlace(city: city, lat: lat, lon: lon);
  }

  Map<String, Object> toJson() => {'city': city, 'lat': lat, 'lon': lon};
}
