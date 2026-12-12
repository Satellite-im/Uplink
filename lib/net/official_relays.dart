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
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'dart:ui' show AppLifecycleState;

import '../platform_info.dart';
import '../site.dart';
import 'official_relays_io.dart' if (dart.library.js_interop) 'official_relays_web.dart' as io;

/// One official relay: a short code (the airport's), the city it is in, and where it is on the map, as a share of the
/// map's width and height (an equirectangular map, longitude and latitude).
@immutable
class OfficialRelay {
  const OfficialRelay(this.code, this.city, {required this.lon, required this.lat, this.country = ''});
  final String code;
  final String city;
  final double lon, lat;

  /// The country it is in, as its two-letter ISO code ("FR"), for its flag ([countryFlag]); empty where not known.
  final String country;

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
  OfficialRelay('sea', 'Seattle', lon: -122.3, lat: 47.6, country: 'US'),
  OfficialRelay('mex', 'Mexico City', lon: -99.1, lat: 19.4, country: 'MX'),
  OfficialRelay('yto', 'Toronto', lon: -79.4, lat: 43.7, country: 'CA'),
  OfficialRelay('ewr', 'New Jersey', lon: -74.2, lat: 40.7, country: 'US'),
  OfficialRelay('scl', 'Santiago', lon: -70.7, lat: -33.4, country: 'CL'),
  OfficialRelay('sao', 'São Paulo', lon: -46.6, lat: -23.5, country: 'BR'),
  OfficialRelay('mad', 'Madrid', lon: -3.7, lat: 40.4, country: 'ES'),
  OfficialRelay('lhr', 'London', lon: -0.1, lat: 51.5, country: 'GB'),
  OfficialRelay('cdg', 'Paris', lon: 2.4, lat: 48.9, country: 'FR'),
  OfficialRelay('ams', 'Amsterdam', lon: 4.9, lat: 52.4, country: 'NL'),
  OfficialRelay('fra', 'Frankfurt', lon: 8.7, lat: 50.1, country: 'DE'),
  OfficialRelay('sto', 'Stockholm', lon: 18.1, lat: 59.3, country: 'SE'),
  OfficialRelay('waw', 'Warsaw', lon: 21.0, lat: 52.2, country: 'PL'),
  OfficialRelay('jnb', 'Johannesburg', lon: 28.0, lat: -26.2, country: 'ZA'),
  OfficialRelay('tlv', 'Tel Aviv', lon: 34.8, lat: 32.1, country: 'IL'),
  OfficialRelay('bom', 'Mumbai', lon: 72.9, lat: 19.1, country: 'IN'),
  OfficialRelay('sgp', 'Singapore', lon: 103.8, lat: 1.4, country: 'SG'),
  OfficialRelay('icn', 'Seoul', lon: 126.9, lat: 37.6, country: 'KR'),
  OfficialRelay('nrt', 'Tokyo', lon: 139.7, lat: 35.7, country: 'JP'),
  OfficialRelay('syd', 'Sydney', lon: 151.2, lat: -33.9, country: 'AU'),
];

/// The flag of the country whose two-letter ISO code is [iso] ("FR" → 🇫🇷), as its two regional indicator letters; empty
/// where [iso] isn't two letters.
String countryFlag(String iso) {
  final up = iso.toUpperCase();
  if (!RegExp(r'^[A-Z]{2}$').hasMatch(up)) return '';
  return String.fromCharCodes([for (final c in up.codeUnits) 0x1F1E6 + c - 0x41]);
}

/// The official relay whose code is [code], or null.
OfficialRelay? officialRelayByCode(String code) => officialRelays.where((r) => r.code == code).firstOrNull;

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

/// Where this app sends what the box keeps (Files, souls, Stardust, feedback) from the relay [hubUrl]: [sharedHubFor],
/// except in a browser, where a page may speak only to its own relay at the address it came from (its policy's
/// connect-src; the box at deepspaceshipping.co is not that address for the page at satellite.im/app/, and lets no
/// other page read its answers: test/live/files_live_test.dart).
String sharedHubHere(String hubUrl) => (sharedHubAsPage ?? PlatformInfo.isWeb) ? hubUrl : sharedHubFor(hubUrl);

/// A test's word that this is a page in a browser (true), a phone or computer (false), or as it runs (null), for
/// [sharedHubHere].
@visibleForTesting
bool? sharedHubAsPage;

/// Whether the app at [hubUrl] is on one of Uplink's relays other than the box: the one nearest to it, since 0.13.26.
/// Each relay counts Stardust apart, and an account's is kept by the box (its wallet, its badges, the shop): asked of it
/// over HTTP there (`POST /stardust/souls`, lib/me/me.dart), not taken from the relay the app is on (Matt, 2026-12-10:
/// "my desktop account says 50 stardust, while the phone app is reporting 0").
bool soulsKeptElsewhere(String hubUrl) => officialRelayAt(hubUrl)?.home == false;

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

/// How the official relays stand, asked again while anything listens: every [every] while something shows them all
/// as they change (the web of relays, open: [closely]), every [everyQuiet] while only the title bar's pill or a row
/// does, and not at all while the window is out of sight. It was every twenty seconds whatever was shown, for as long
/// as the app ran: sixty connections a minute for a number in the title bar (docs/performance-audit-2.md, 2026-12-11).
class OfficialRelays extends ChangeNotifier {
  OfficialRelays({RelayAsk? ask, this.every = const Duration(seconds: 20), this.everyQuiet = const Duration(minutes: 2), bool Function()? outOfSight})
      : _ask = ask,
        _outOfSight = outOfSight ?? _windowHidden;

  /// The app's own. Under the tests it asks nothing (a test gives its own [RelayAsk]): no test reaches the relays.
  static final OfficialRelays instance = OfficialRelays(ask: PlatformInfo.environment.containsKey('FLUTTER_TEST') ? (_) async => null : null);

  /// How one relay is asked, where a test says; the app's own way asks them all in one go (official_relays_io.dart).
  final RelayAsk? _ask;
  final Duration every, everyQuiet;
  final bool Function() _outOfSight;
  Timer? _timer;
  int _listeners = 0, _close = 0;
  bool _asking = false;
  DateTime? _askedAt;

  /// The same news for what shows every relay as it stands: while anything listens here they are asked every [every].
  late final Listenable closely = _Closely(this);

  /// Whether the app's window is hidden or the app put away: nothing is shown, so nothing is asked.
  static bool _windowHidden() {
    try {
      final s = SchedulerBinding.instance.lifecycleState;
      return s == AppLifecycleState.hidden || s == AppLifecycleState.paused || s == AppLifecycleState.detached;
    } catch (_) {
      return false;
    }
  }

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
      _retime();
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (_listeners > 0 && --_listeners == 0) _retime();
  }

  /// Something began ([by] 1) or stopped (-1) showing every relay: asked now where the last answers are older than
  /// [every], and at that pace while it looks.
  void _looking(int by) {
    final was = _close;
    _close = (_close + by).clamp(0, 1 << 30);
    if ((was == 0) == (_close == 0)) return;
    final at = _askedAt;
    if (_close > 0 && (at == null || DateTime.now().difference(at) >= every)) unawaited(refresh());
    _retime();
  }

  void _retime() {
    _timer?.cancel();
    _timer = _listeners == 0 ? null : Timer.periodic(_close > 0 ? every : everyQuiet, (_) {
      if (!_outOfSight()) unawaited(refresh());
    });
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
      final now = _askedAt = DateTime.now();
      final ask = _ask;
      final answers = ask != null
          ? await Future.wait(officialRelays.map((r) => ask(r).timeout(const Duration(seconds: 8), onTimeout: () => null).catchError((Object _) => null)))
          : await io.askRelays(officialRelays).timeout(const Duration(seconds: 12), onTimeout: () => [for (final _ in officialRelays) null]).catchError((Object _) => [for (final _ in officialRelays) null]);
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

/// [OfficialRelays.closely]: its listeners are the relays' own, counted as looking closely while they listen.
class _Closely implements Listenable {
  _Closely(this._relays);
  final OfficialRelays _relays;

  @override
  void addListener(VoidCallback listener) {
    _relays.addListener(listener);
    _relays._looking(1);
  }

  @override
  void removeListener(VoidCallback listener) {
    _relays._looking(-1);
    _relays.removeListener(listener);
  }
}
