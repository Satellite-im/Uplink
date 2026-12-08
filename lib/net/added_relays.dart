/// Relays people add by hand (Matt, 2026-12-06: "i'd like to have a section to add more relays in the settings ... we'll
/// simply have people manually add their relays for now"): a community relay someone runs (relay/, set up with
/// `relay init`), kept beside Uplink's official ones (official_relays.dart) in Settings › Routes › Relay server and the
/// title bar's relay pill, timed while something shows them, and moved to the way any relay is ([Net.useRelay], asked
/// first with what moving means).
///
/// Kept with the app's other choices as `net_relays`: a JSON list of hub addresses as [tidyRelayAddress] writes them.
/// A relay is added only once an Uplink relay answers at the address ([checkRelay]); nothing about this install is sent
/// to it in asking.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../platform_info.dart';
import 'net.dart';
import 'official_relays.dart';
import 'relay_choice.dart';

/// How one added relay answered when last asked: whether it did, and how long its greeting took.
@immutable
class AddedRelayStatus {
  const AddedRelayStatus({required this.up, this.ms, this.talks = false, required this.at, this.place});
  final bool up;
  final int? ms;

  /// Whether it said it passes messages to other relays (`fed` in its greeting): friends on Uplink's relays reach
  /// someone on it only where it does.
  final bool talks;
  final DateTime at;

  /// Where it said it is (lib/net/relay_choice.dart RelayPlace), kept from an earlier answer while it is down; null where
  /// it never said, and then it is listed under the relay map, not on it.
  final RelayPlace? place;
}

/// Asks [url] whether an Uplink relay answers there: [checkRelay] where none is given.
typedef AddedRelayCheck = Future<RelayCheck> Function(String url);

class AddedRelays extends ChangeNotifier {
  AddedRelays({required String Function() read, required void Function(String) write, AddedRelayCheck? check, this.every = const Duration(seconds: 30)})
      : _read = read,
        _write = write,
        _check = check ?? ((url) => checkRelay(url));

  /// The app's own, kept with its choices. Under the tests it asks nothing (a test makes its own): no test dials out.
  static final AddedRelays instance = AddedRelays(
    read: () => Net.instance.app?.choice(choiceKey, '') ?? '',
    write: (v) => Net.instance.app?.set(choiceKey, v),
    check: PlatformInfo.environment.containsKey('FLUTTER_TEST') ? (_) async => const RelayCheck.failed('Not asked under the tests.') : null,
  );

  static const choiceKey = 'net_relays';

  /// The most kept: a list, not a directory.
  static const most = 20;

  final String Function() _read;
  final void Function(String) _write;
  final AddedRelayCheck _check;
  final Duration every;
  Timer? _timer;
  int _listeners = 0;
  bool _asking = false;
  final Map<String, AddedRelayStatus> _status = {};

  /// The relays added, oldest first.
  List<String> get urls {
    try {
      final kept = jsonDecode(_read());
      if (kept is! List) return const [];
      final out = <String>[];
      for (final x in kept) {
        final url = x is String ? tidyRelayAddress(x) : null;
        if (url != null && url.isNotEmpty && !out.contains(url)) out.add(url);
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  void _keep(List<String> list) {
    _write(jsonEncode(list));
    notifyListeners();
  }

  /// How [url] answered last; null before it was asked.
  AddedRelayStatus? statusOf(String url) => _status[url];

  /// The relays added that said where they are, for the relay map, oldest first.
  List<({String url, RelayPlace place})> get placed => [
        for (final u in urls)
          if (_status[u]?.place case final p?) (url: u, place: p),
      ];

  /// As if [url] had answered with [status]: a test's or a picture's.
  @visibleForTesting
  void debugSay(String url, AddedRelayStatus status) {
    _status[url] = status;
    notifyListeners();
  }

  /// Adds the relay at [typed] once an Uplink relay answers there. Says why it wasn't added, or null where it was (or
  /// was already).
  Future<String?> add(String typed) async {
    final url = tidyRelayAddress(typed);
    if (url == null || url.isEmpty) return 'That isn\'t a relay server\'s address. It looks like relay.example.com or wss://relay.example.com/hub.';
    if (isOwnRelay(url) || officialRelayAt(url) != null) return 'That\'s one of Uplink\'s own relays, already listed.';
    final list = urls;
    if (list.contains(url)) return null;
    if (list.length >= most) return 'You can keep $most relays here. Remove one to add another.';
    final check = await _check(url);
    if (!check.ok) return check.problem;
    _status[url] = AddedRelayStatus(up: true, ms: check.took?.inMilliseconds, talks: check.relay?.fed ?? false, at: DateTime.now(), place: check.place);
    _keep([...list, url]);
    return null;
  }

  /// Takes [url] off the list. The relay in use stays in use: moving off it is Routes' "Go back to Uplink's relay".
  void remove(String url) {
    final list = urls;
    if (!list.remove(url)) return;
    _status.remove(url);
    _keep(list);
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

  /// Asks every relay added at once, and says what they answered once all have.
  Future<void> refresh() async {
    if (_asking) return;
    final list = urls;
    if (list.isEmpty) return;
    _asking = true;
    try {
      final now = DateTime.now();
      final answers = await Future.wait(list.map((u) => _check(u).catchError((Object e) => RelayCheck.failed('$e'))));
      for (var i = 0; i < list.length; i++) {
        final a = answers[i];
        _status[list[i]] = AddedRelayStatus(up: a.ok, ms: a.ok ? a.took?.inMilliseconds : null, talks: a.relay?.fed ?? false, at: now, place: a.ok ? a.place : _status[list[i]]?.place);
      }
    } finally {
      _asking = false;
    }
    notifyListeners();
  }

  /// The host an added relay is shown by: `relay.example.com`, with its port where that isn't the scheme's own.
  static String hostOf(String url) {
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty) return url;
    return u.hasPort && u.port != (u.scheme == 'ws' ? 80 : 443) ? '${u.host}:${u.port}' : u.host;
  }
}
