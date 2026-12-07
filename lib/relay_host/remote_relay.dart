import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../net/net.dart';
import 'hosting.dart';
import 'hub_manage_link.dart' if (dart.library.js_interop) 'hub_manage_link_web.dart';
import 'limits.dart';
import 'relay_stats.dart';

/// A circle relay on another device, managed from this one (docs/CIRCLE_RELAYS.md, section 9; Matt, 2026-12-06: a home
/// server behind CGNAT with an 8 TB drive). The headless relay prints a pairing code; once paired (its `managers.json`
/// keeps this device's hub key), Settings › Host Relay's wizard and dashboard work on it through [RemoteRelay], a
/// [ManagedRelay] like the one on this device, by `manage {op, body}` requests over the official relays, signed by this
/// device's key: nothing is opened on the server.
///
/// What carries the requests is stage 6's ([RelayManageLink], set as [RemoteRelays.link]); until a build has it,
/// pairing says so.
abstract class RelayManageLink {
  /// Pairs with the relay that printed [code]: its name (32 hex) and what to call it. A problem is thrown as a
  /// [RelayManageError], in words to show.
  Future<({String relay, String label})> pair(String code);

  /// Asks [relay] `manage {op, body}` and returns its answer: `get-limits` (`{"limits":{…}}`), `set-limits`
  /// (`{"limits":{…}}` given; `{}` or `{"problem":"…"}` back), `stats` ([RemoteRelay.readAnswer]), `pause`, `resume`.
  /// A relay that can't be reached is thrown as a [RelayManageError].
  ///
  /// [via]: the official relay [relay] dialled, where its pairing link said (RelayPairing.viaOf); the one relay with its
  /// link, so the request goes there.
  Future<Map<String, Object?>> manage(String relay, String op, [Map<String, Object?> body = const {}, String via = '']);
}

class RelayManageError implements Exception {
  const RelayManageError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A relay paired with this device: its name and what it is called.
@immutable
class PairedRelay {
  const PairedRelay({required this.relay, required this.label, this.via = ''});
  final String relay, label;

  /// The official relay it dialled, as its pairing link said; empty where it said none.
  final String via;
  Map<String, Object?> toJson() => {'relay': relay, 'label': label, if (via.isNotEmpty) 'via': via};
}

/// The relays on other devices this one manages, kept with the app's choices (`relay_remote`).
class RemoteRelays extends ChangeNotifier {
  RemoteRelays({String Function(String key)? read, void Function(String key, String value)? write})
      : _read = read ?? Net.instance.recall,
        _write = write ?? Net.instance.remember;

  static RemoteRelays instance = RemoteRelays();

  static const key = 'relay_remote';

  /// Its problems, in English: the screens say them in the person's language (lib/ui/remote_relay_ui.dart).
  static const noCode = 'Type the code your relay printed.', noLink = 'This build can\'t pair with a relay on another device yet.';

  final String Function(String key) _read;
  final void Function(String key, String value) _write;

  /// What carries the requests (lib/relay_host/hub_manage_link.dart): through the official relay the relay dialled.
  RelayManageLink? link = makeManageLink();

  List<PairedRelay> get all {
    try {
      return [
        for (final j in jsonDecode(_read(key)) as List)
          if (j is Map && j['relay'] is String && j['label'] is String) PairedRelay(relay: j['relay'] as String, label: j['label'] as String, via: j['via'] is String ? j['via'] as String : ''),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Pairs with the relay that printed [code]: a problem in words, or null once it is in [all].
  Future<String?> pair(String code) async {
    final typed = code.trim();
    if (typed.isEmpty) return noCode;
    final l = link;
    if (l == null) return noLink;
    try {
      final p = await l.pair(typed);
      _write(key, jsonEncode([for (final r in all) if (r.relay != p.relay) r.toJson(), PairedRelay(relay: p.relay, label: p.label, via: pairingVia(typed) ?? '').toJson()]));
      notifyListeners();
      return null;
    } on RelayManageError catch (e) {
      return e.message;
    }
  }

  /// Stops managing [relay] from here (the relay keeps running as it was).
  void forget(String relay) {
    _write(key, jsonEncode([for (final r in all) if (r.relay != relay) r.toJson()]));
    _write('${RemoteRelay.circlesKey}_$relay', '');
    notifyListeners();
  }

  /// [p] to work on, its counts asked for every few seconds until [RemoteRelay.close].
  RemoteRelay open(PairedRelay p) => RemoteRelay(p, link: link, read: _read, write: _write);
}

/// A relay on another device as the screens work on it: everything asked of it over [link]; the circles chosen kept on
/// this device, which sends the offers (stage 2).
class RemoteRelay extends ChangeNotifier implements ManagedRelay {
  RemoteRelay(this.paired, {required this.link, required String Function(String key) read, required void Function(String key, String value) write, Duration every = const Duration(seconds: 3)})
      : _read = read,
        _write = write {
    unawaited(refresh());
    _timer = Timer.periodic(every, (_) => unawaited(refresh()));
  }

  final PairedRelay paired;
  final RelayManageLink? link;
  final String Function(String key) _read;
  final void Function(String key, String value) _write;
  Timer? _timer;

  static const circlesKey = 'relay_remote_circles';

  /// Its problems, in English: the screens say them in the person's language.
  static const noLink = 'This build can\'t manage a relay on another device yet.', unreached = 'It can\'t be reached just now.';

  bool _on = false, _reached = false;
  HostState _state = HostState.starting;
  String? _problem;
  int _connections = 0;
  DateTime? _since;
  ViaKind _via = ViaKind.off;
  HostLimits? _limits;
  bool _limitsRead = false;
  List<RelayActivity> _activity = const [];
  DriveChoice? _drive;
  List<DriveChoice> _drives = const [];
  final _stats = ValueNotifier<RelayStats>(RelayStats.none);

  Future<Map<String, Object?>> _ask(String op, [Map<String, Object?> body = const {}]) {
    final l = link;
    if (l == null) throw const RelayManageError(noLink);
    return l.manage(paired.relay, op, body, paired.via);
  }

  /// Asks it how it stands.
  Future<void> refresh() async {
    try {
      readAnswer(await _ask('stats'));
      _reached = true;
    } on RelayManageError catch (e) {
      _state = HostState.failed;
      _problem = e.message;
    } catch (_) {
      _state = HostState.failed;
      _problem = unreached;
    }
    notifyListeners();
  }

  /// A `stats` answer, its keys: `on` (bool), `state` (off, starting, up or failed), `problem` (words, or none), `since`
  /// (ms), `via` (a [ViaKind]'s name), `stats` ([RelayStats.toJson]), `activity` ([RelayActivity.toJson] each), `drive`
  /// (`mount`, `total`, `free`).
  @visibleForTesting
  void readAnswer(Map<String, Object?> a) {
    _on = a['on'] == true;
    _state = HostState.values.where((s) => s.name == a['state']).firstOrNull ?? (_on ? HostState.up : HostState.off);
    _problem = a['problem'] is String ? a['problem'] as String : null;
    _since = a['since'] is int ? DateTime.fromMillisecondsSinceEpoch(a['since'] as int) : null;
    _via = ViaKind.values.where((v) => v.name == a['via']).firstOrNull ?? ViaKind.off;
    final s = RelayStats.fromJson(a['stats']);
    _connections = s.connections;
    _stats.value = s;
    _activity = a['activity'] is List ? [for (final j in a['activity'] as List) ?RelayActivity.fromJson(j)] : const [];
    // The drives it may keep its files on, as it lists them (ManagedRelay.drives): every one, an 8 TB drive plugged
    // into it too, where it says; else none, and the storage step offers up to 100 GB.
    final ds = a['drives'];
    _drives = ds is List
        ? [
            for (final d in ds)
              if (d is Map && d['mount'] is String && d['path'] is String && d['total'] is num && d['free'] is num)
                DriveChoice(mount: d['mount'] as String, path: d['own'] == true ? '' : d['path'] as String, total: (d['total'] as num).toInt(), free: (d['free'] as num).toInt(), own: d['own'] == true, kept: d['kept'] is num ? (d['kept'] as num).toInt() : 0),
          ]
        : const [];
    final d = a['drive'];
    _drive = d is Map && d['total'] is num && d['free'] is num
        ? DriveChoice(mount: d['mount'] is String ? d['mount'] as String : '', path: _limits?.drive ?? '', total: (d['total'] as num).toInt(), free: (d['free'] as num).toInt(), own: true, kept: s.used)
        : null;
  }

  /// Whether it has answered at all.
  bool get reached => _reached;

  void close() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    close();
    _stats.dispose();
    super.dispose();
  }

  @override
  bool get on => _on;
  @override
  HostState get state => _state;
  @override
  String? get problem => _problem;
  @override
  int get connections => _connections;
  @override
  bool get phone => false;
  @override
  ViaLink get viaLink => ViaLink(_via);
  @override
  bool get remote => true;
  @override
  DateTime? get runningSince => _on ? _since : null;
  @override
  ValueListenable<RelayStats> get stats => _stats;
  @override
  List<RelayActivity> get activity => _activity;

  @override
  Future<void> setOn(bool on) async {
    try {
      await _ask(on ? 'resume' : 'pause');
    } on RelayManageError catch (e) {
      _problem = e.message;
    }
    await refresh();
  }

  /// Its pass phrase is set on the device it runs on.
  @override
  Future<void> setPass(String? phrase) async {}

  @override
  HostLimits? get limits => _limits;

  @override
  bool get setUp => _limits != null || _on;

  @override
  Future<HostLimits?> loadLimits() async {
    if (_limitsRead) return _limits;
    try {
      final a = await _ask('get-limits');
      _limits = HostLimits.fromJson(a['limits']);
      _limitsRead = true;
    } on RelayManageError catch (e) {
      _problem = e.message;
    }
    notifyListeners();
    return _limits;
  }

  /// The grants last sent, as JSON: the same ones aren't sent again.
  String? _grantsSent;

  /// Sends the grants its circles signed for it (each as signed) to keep and show the official relay it stays linked to
  /// (stage 4), where they changed since last sent; tried again next time where it wasn't reached.
  Future<void> setGrants(List<Map<String, Object?>> grants) async {
    final text = jsonEncode(grants);
    if (text == _grantsSent) return;
    try {
      await _ask('set-grants', {'grants': grants});
      _grantsSent = text;
    } catch (_) {}
  }

  @override
  Future<String?> setLimits(HostLimits limits) async {
    try {
      final a = await _ask('set-limits', {'limits': limits.toJson()});
      if (a['problem'] is String) return a['problem'] as String;
      _limits = limits;
      _limitsRead = true;
      notifyListeners();
      return null;
    } on RelayManageError catch (e) {
      return e.message;
    }
  }

  /// Limits are forgotten on the device it runs on; from here they can only be changed.
  @override
  Future<void> forgetLimits() async {}

  @override
  Future<List<DriveChoice>> drives() async {
    if (!_reached) await refresh();
    return _drives.isNotEmpty ? _drives : [?_drive];
  }

  @override
  Set<String> get circlesChosen {
    try {
      return {for (final h in jsonDecode(_read('${circlesKey}_${paired.relay}')) as List) if (h is String) h};
    } catch (_) {
      return const {};
    }
  }

  @override
  void chooseCircle(String room, bool on, {required String name}) {
    // A copy: with none chosen yet, circlesChosen is a constant set, and adding to it threw, so the first circle
    // chosen for a relay on another device was never kept nor offered (Matt, 2026-12-06: "when i try to offer the
    // server to alpha testers nothing happens").
    final now = {...circlesChosen};
    on ? now.add(room) : now.remove(room);
    _write('${circlesKey}_${paired.relay}', jsonEncode(now.toList()));
    notifyListeners();
  }

  @override
  HostCircleState circleState(String room) => HostCircleState.chosen;

  /// Kept here: the relay on the other device learns its circles' rooms from its grants (stage 2).
  @override
  void circleRooms(Map<String, Set<String>> byCircle) {}
}
