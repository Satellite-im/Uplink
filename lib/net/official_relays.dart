/// Uplink's official relays (Matt, 2026-12-05: "add a status pill to the titlebar that we can hover to see all the
/// offical relay status with pings and pick which relay we want to use, all relays should talk to each other and a
/// network web should be shown under routes"): the box in Seattle at [backendHost], and one small server in each of
/// nineteen other places at `<code>.deepspaceshipping.co` (eight more on 2026-12-06: Seoul, Singapore, then Toronto,
/// London, Amsterdam, Stockholm, Tel Aviv and Mexico City, Matt: "let's add Canada, UK, Netherlands, and Sweden, and
/// Israel", "and Mexico"; then Santiago, Madrid and Paris, Matt: "add them", Milan having no small server free), all running relay/ with federation on and every other one kept
/// linked (`GHOST_FED_KEEP`). Each says at `/mesh` how its links to the others stand (relay/lib/federation.dart mesh).
///
/// [OfficialRelays] asks every one of them while something listens (the title bar's pill while it is shown, the web on
/// Settings › Routes), each answer timed: how far each relay is from this device, and which relays are linked to which.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../platform_info.dart';
import '../site.dart';
import 'official_relays_io.dart' if (dart.library.js_interop) 'official_relays_web.dart' as io;

/// One official relay: a short code (the airport's), the city it is in, and where it is on the map, as a share of the
/// map's width and height (an equirectangular map, longitude and latitude).
@immutable
class OfficialRelay {
  const OfficialRelay(this.code, this.city, {required this.lon, required this.lat});
  final String code;
  final String city;
  final double lon, lat;

  /// The box itself, which every install from before the other relays uses.
  bool get home => code == homeCode;

  String get host => home ? backendHost : '$code.$backendHost';
  String get hub => 'wss://$host/hub';
  Uri get meshUrl => Uri.parse('https://$host/mesh');

  /// Whether [hubUrl] is this relay: its own address, or for the box any of Uplink's names for it.
  bool isAt(String hubUrl) {
    final u = Uri.tryParse(hubUrl.trim());
    if (u == null) return false;
    final h = u.host.toLowerCase();
    if (home) return h == 'sea.$backendHost' || isSiteHost(h);
    return h == host;
  }

  /// Where it is on a map [width] by [height]: x from the longitude, y from the latitude.
  ({double x, double y}) at(double width, double height) => (x: (lon + 180) / 360 * width, y: (90 - lat) / 180 * height);
}

const homeCode = 'sea';

/// The official relays, west to east.
const officialRelays = [
  OfficialRelay('sea', 'Seattle', lon: -122.3, lat: 47.6),
  OfficialRelay('mex', 'Mexico City', lon: -99.1, lat: 19.4),
  OfficialRelay('yto', 'Toronto', lon: -79.4, lat: 43.7),
  OfficialRelay('ewr', 'New Jersey', lon: -74.2, lat: 40.7),
  OfficialRelay('scl', 'Santiago', lon: -70.7, lat: -33.4),
  OfficialRelay('sao', 'São Paulo', lon: -46.6, lat: -23.5),
  OfficialRelay('mad', 'Madrid', lon: -3.7, lat: 40.4),
  OfficialRelay('lhr', 'London', lon: -0.1, lat: 51.5),
  OfficialRelay('cdg', 'Paris', lon: 2.4, lat: 48.9),
  OfficialRelay('ams', 'Amsterdam', lon: 4.9, lat: 52.4),
  OfficialRelay('fra', 'Frankfurt', lon: 8.7, lat: 50.1),
  OfficialRelay('sto', 'Stockholm', lon: 18.1, lat: 59.3),
  OfficialRelay('waw', 'Warsaw', lon: 21.0, lat: 52.2),
  OfficialRelay('jnb', 'Johannesburg', lon: 28.0, lat: -26.2),
  OfficialRelay('tlv', 'Tel Aviv', lon: 34.8, lat: 32.1),
  OfficialRelay('bom', 'Mumbai', lon: 72.9, lat: 19.1),
  OfficialRelay('sgp', 'Singapore', lon: 103.8, lat: 1.4),
  OfficialRelay('icn', 'Seoul', lon: 126.9, lat: 37.6),
  OfficialRelay('nrt', 'Tokyo', lon: 139.7, lat: 35.7),
  OfficialRelay('syd', 'Sydney', lon: 151.2, lat: -33.9),
];

/// The official relay at [hubUrl], or null where it is none of them (a relay of someone's own).
OfficialRelay? officialRelayAt(String hubUrl) {
  for (final r in officialRelays) {
    if (r.isAt(hubUrl)) return r;
  }
  return null;
}

/// Where what is kept for everyone goes when the relay in use is [hubUrl] (Matt, 2026-12-06: "circles and everything
/// like files and whatnot should all work as if it's one network"): the box's hub on any of Uplink's relays, since only
/// the box keeps Files spaces, circle pictures and souls, and [hubUrl] itself on a relay of someone's own.
String sharedHubFor(String hubUrl) => officialRelayAt(hubUrl) != null ? officialRelays.first.hub : hubUrl;

/// Where the rooms of a connection to [hubUrl] are, for keeping when each was last joined (lib/net/net.dart): where the
/// relay said they are as it signed in ([roomsAt], HubCarrier.roomsAt), else the box for Uplink's relays, which all keep
/// their rooms there, and [hubUrl] itself for a relay of someone's own.
String roomsKeptAt(String hubUrl, String? roomsAt) => roomsAt ?? sharedHubFor(hubUrl);

/// How one relay answered: whether it did, the time there and back in milliseconds, and its links to the others by
/// code, each with whether it is up and its own last ping where it said one.
@immutable
class RelayStatus {
  const RelayStatus({required this.up, this.ms, this.links = const {}, required this.at});
  final bool up;
  final int? ms;
  final Map<String, ({bool up, int? ms})> links;
  final DateTime at;
}

/// What one ask of a relay brought: the time there and back and what `/mesh` said, or null where nothing answered.
typedef RelayAsk = Future<({int ms, Map<String, Object?>? mesh})?> Function(OfficialRelay relay);

/// How the official relays stand, asked again every [every] while anything listens.
class OfficialRelays extends ChangeNotifier {
  OfficialRelays({RelayAsk? ask, this.every = const Duration(seconds: 20)}) : _ask = ask ?? io.askRelay;

  /// The app's own. Under the tests it asks nothing (a test gives its own [RelayAsk]): no test reaches the relays.
  static final OfficialRelays instance = OfficialRelays(ask: PlatformInfo.environment.containsKey('FLUTTER_TEST') ? (_) async => null : null);

  final RelayAsk _ask;
  final Duration every;
  Timer? _timer;
  int _listeners = 0;
  bool _asking = false;

  final Map<String, RelayStatus> _status = {};

  /// How [relay] answered last; null before it has been asked.
  RelayStatus? statusOf(OfficialRelay relay) => _status[relay.code];

  /// Whether ever asked: the pill says nothing of pings before.
  bool get asked => _status.isNotEmpty;

  /// The links between relays as the relays said them, each pair once (by code, in [officialRelays] order): up where
  /// either end said its link was up, with the ping one of them said.
  List<({String a, String b, bool up, int? ms})> get links {
    final out = <({String a, String b, bool up, int? ms})>[];
    for (var i = 0; i < officialRelays.length; i++) {
      for (var j = i + 1; j < officialRelays.length; j++) {
        final a = officialRelays[i].code, b = officialRelays[j].code;
        final ab = _status[a]?.links[b], ba = _status[b]?.links[a];
        if (ab == null && ba == null) continue;
        out.add((a: a, b: b, up: (ab?.up ?? false) || (ba?.up ?? false), ms: ab?.ms ?? ba?.ms));
      }
    }
    return out;
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_listeners++ == 0) {
      unawaited(refresh());
      _timer = Timer.periodic(every, (_) => unawaited(refresh()));
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (_listeners > 0 && --_listeners == 0) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Asks every relay at once, and says what they answered once all have (or given up).
  Future<void> refresh() async {
    if (_asking) return;
    _asking = true;
    try {
      final now = DateTime.now();
      final answers = await Future.wait(officialRelays.map((r) => _ask(r).timeout(const Duration(seconds: 8), onTimeout: () => null).catchError((Object _) => null)));
      for (var i = 0; i < officialRelays.length; i++) {
        final a = answers[i];
        _status[officialRelays[i].code] = a == null ? RelayStatus(up: false, at: now) : RelayStatus(up: true, ms: a.ms, links: linksFrom(a.mesh), at: now);
      }
    } finally {
      _asking = false;
    }
    notifyListeners();
  }

  /// What a relay's `/mesh` says of its links, by the other relay's code; links to relays that are not official passed
  /// over.
  @visibleForTesting
  static Map<String, ({bool up, int? ms})> linksFrom(Map<String, Object?>? mesh) {
    final out = <String, ({bool up, int? ms})>{};
    final links = mesh?['links'];
    if (links is! List) return out;
    for (final l in links) {
      if (l is! Map || l['url'] is! String) continue;
      final r = officialRelayAt(l['url'] as String);
      if (r == null) continue;
      final ms = l['ms'];
      out[r.code] = (up: l['up'] == true, ms: ms is int && ms >= 0 ? ms : null);
    }
    return out;
  }

  /// [body] read as `/mesh`'s JSON; null where it is not.
  static Map<String, Object?>? meshFrom(String body) {
    try {
      final m = jsonDecode(body);
      return m is Map<String, Object?> ? m : null;
    } catch (_) {
      return null;
    }
  }
}
