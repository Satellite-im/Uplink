import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../me/me.dart' show MeStore;
import 'account.dart' show AccountDevice;

/// A device using this account that isn't on its list (Matt, 2026-12-05, of the gap "Keys heal after a device is broken
/// into": "Start with A1"; docs/FORWARD_SECRECY.md, "A device that isn't on your list").
///
/// **Why.** Every device of an account holds its recovery words and identity key. Someone who copies a device once can
/// sign in to the relay's hub as one more device of the identity, with a name of their own making, and offer prekeys of
/// their own, so friends seal to it too; the account's list of devices (Settings › Me › Signed in on these devices)
/// never shows it, as only an app that lists itself is on it. What the account's own devices can see is the prekeys
/// offered to them, in the copies of conversations its devices send each other (ForwardSecrecy.targets of the account's
/// own id): each comes with the name of the device that offered it, the name it has on the hub, and the list says each
/// listed device's hub name too (AccountDevice.hub, GMFB-53).
///
/// **When it warns.** A device of the identity heard from, by its hub name, that:
/// - isn't on the list as it was asked for in the last hour ([StrangerWatch.listEvery]), nor the computer linked to
///   this phone ([linkedName]: a computer that took on the phone's identity and isn't signed in to the account sends
///   copies as it does), nor one marked as the person's own ([mine]);
/// - was first heard from unlisted at least [settle] ago, so a device signing in, which lists itself as it does,
///   isn't taken for one; and
/// - has offered a newer prekey since then (each device makes one every 6 hours as it talks,
///   ForwardSecrecy.rotateEvery): it is still in use. A reinstall, or a device signed out, makes no more, and its old name is let go after [dropAfter].
/// Listed devices without a hub name (listed by a build from before GMFB-53; each lists itself again with it as it
/// starts, Account.check) may be any of them: as many of these as there are cover as many devices heard from, and
/// nothing is said for those.
///
/// **What it can't see.** A copied device that never sends a copy to its own account offers it no prekey, and is never
/// heard from here. Only the relay's hub knows every device signed in under an identity (relay/lib/hub.dart, `_here`).
class StrangerDevices extends ChangeNotifier {
  StrangerDevices(this.store, {DateTime Function()? now}) : _now = now ?? DateTime.now {
    _read();
  }

  final MeStore store;
  final DateTime Function() _now;

  /// Where what was noticed is kept, in the app's choices: each hub name heard from unlisted, as JSON.
  static const keptName = 'acct_strangers';

  /// The hub names of the computers linked to this phone, as each said in its handover ([linked]), as JSON.
  static const linkedName = 'linked_hubs';

  /// How long a device is heard from unlisted before it is warned of: a device signing in lists itself well before.
  static const settle = Duration(hours: 6);

  /// A name not heard from for this long is let go: its warning too, and that it was marked as the person's own.
  static const dropAfter = Duration(days: 30);

  /// The most names kept: an account has room for 20 devices (relay/lib/accounts.dart), forward secrecy for 8 of each.
  static const mostKept = 32;

  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');

  final Map<String, Stranger> _kept = {};

  /// The devices warned of and not marked as the person's own, the longest heard from first.
  List<Stranger> get warned => [for (final s in _kept.values) if (s.warnedAt > 0 && !s.mine) s]..sort((a, b) => a.first.compareTo(b.first));

  void _read() {
    _kept.clear();
    try {
      final j = jsonDecode(store.choice(keptName, '{}'));
      if (j is Map) {
        for (final e in j.entries) {
          final s = Stranger.fromJson('${e.key}', e.value);
          if (s != null) _kept[s.hub] = s;
        }
      }
    } catch (_) {}
  }

  void _write() => store.set(keptName, _kept.isEmpty ? '' : jsonEncode({for (final s in _kept.values) s.hub: s.toJson()}));

  /// The hub names of the computers linked to this phone ([linked]).
  Set<String> get linkedNames {
    try {
      final j = jsonDecode(store.choice(linkedName, '{}'));
      if (j is Map) return {for (final k in j.keys) '$k'};
    } catch (_) {}
    return const {};
  }

  /// The computer linked to this phone said its hub name [hub] in a handover (lib/friends/handover.dart): it is the
  /// person's own, and a warning of it is taken back. The newest 4 are kept, each let go after [dropAfter] unsaid.
  void linked(String hub) {
    if (!_hex32.hasMatch(hub)) return;
    final now = _now().millisecondsSinceEpoch;
    final m = <String, int>{};
    try {
      final j = jsonDecode(store.choice(linkedName, '{}'));
      if (j is Map) {
        for (final e in j.entries) {
          if (e.value is int && now - (e.value as int) < dropAfter.inMilliseconds) m['${e.key}'] = e.value as int;
        }
      }
    } catch (_) {}
    final was = m[hub];
    m[hub] = now;
    while (m.length > 4) {
      m.remove(m.entries.reduce((a, b) => b.value < a.value ? b : a).key);
    }
    // Written at most once an hour for one already known: it is said each time the two connect.
    if (was == null || now - was > const Duration(hours: 1).inMilliseconds) store.set(linkedName, jsonEncode(m));
    if (_kept.remove(hub) != null) {
      _write();
      notifyListeners();
    }
  }

  /// The device [hub] is the person's own: never warned of again while it is heard from.
  void mine(String hub) {
    final s = _kept[hub];
    if (s == null || s.mine) return;
    s.mine = true;
    _write();
    notifyListeners();
  }

  /// Whether [siblings] (each device of the account heard from, by hub name, with when its newest prekey was made)
  /// holds one this device would ask the list about: one that is neither [here], [linkedNames], marked as the person's
  /// own, warned of already, nor in [listedHubs].
  bool wantsList(Map<String, int> siblings, {required String here, required Set<String> listedHubs}) {
    final linkedNow = linkedNames;
    return siblings.keys.any((h) => h != here && !listedHubs.contains(h) && !linkedNow.contains(h) && !(_kept[h]?.mine ?? false) && (_kept[h]?.warnedAt ?? 0) == 0);
  }

  /// Takes what is known now: the devices of the account heard from ([siblings], as [wantsList]'s), and the account's
  /// list as just asked for ([listed]); this device is [here]. Answers the devices to warn of now, each once.
  List<Stranger> judge(Map<String, int> siblings, List<AccountDevice> listed, {required String here}) {
    final now = _now().millisecondsSinceEpoch;
    final listedHubs = {for (final d in listed) if (d.hub.isNotEmpty) d.hub};
    final unnamed = listed.where((d) => d.hub.isEmpty && !d.here).length;
    final linkedNow = linkedNames;
    var changed = false;
    for (final e in siblings.entries) {
      final hub = e.key;
      if (hub == here || !_hex32.hasMatch(hub)) continue;
      if (listedHubs.contains(hub) || linkedNow.contains(hub)) {
        // Listed now (signed in since), or the linked computer: nothing to say of it, a warning taken back.
        if (_kept.remove(hub) != null) changed = true;
        continue;
      }
      final s = _kept[hub];
      if (s == null) {
        _kept[hub] = Stranger(hub: hub, first: now, last: now, firstMade: e.value, made: e.value);
        changed = true;
      } else if (e.value > s.made || now - s.last > const Duration(hours: 1).inMilliseconds) {
        s
          ..made = e.value > s.made ? e.value : s.made
          ..last = now;
        changed = true;
      }
    }
    // Names not heard from for [dropAfter] are let go; the longest unheard first past [mostKept].
    final before = _kept.length;
    _kept.removeWhere((_, s) => now - s.last >= dropAfter.inMilliseconds);
    while (_kept.length > mostKept) {
      _kept.remove(_kept.values.reduce((a, b) => b.last < a.last ? b : a).hub);
    }
    if (_kept.length != before) changed = true;
    final ready = [
      for (final s in _kept.values)
        if (!s.mine && s.warnedAt == 0 && siblings.containsKey(s.hub) && s.made > s.firstMade && now - s.first >= settle.inMilliseconds) s,
    ]..sort((a, b) => a.first.compareTo(b.first));
    // As many as are listed without a hub name may be those.
    final warn = ready.length <= unnamed ? const <Stranger>[] : ready;
    for (final s in warn) {
      s.warnedAt = now;
    }
    if (warn.isNotEmpty) changed = true;
    if (changed) {
      _write();
      notifyListeners();
    }
    return warn;
  }

  /// Forgets everything noticed (signing out).
  void clear() {
    if (_kept.isEmpty) return;
    _kept.clear();
    _write();
    notifyListeners();
  }
}

/// A device of the account's identity heard from that isn't on its list ([StrangerDevices]).
class Stranger {
  Stranger({required this.hub, required this.first, required this.last, required this.firstMade, required this.made, this.warnedAt = 0, this.mine = false});

  /// Its name on the hub (32 hex digits).
  final String hub;

  /// When it was first heard from unlisted, and last (ms, this device's clock).
  final int first;
  int last;

  /// When the prekey it offered as it was first heard from was made, and its newest (ms, its own clock).
  final int firstMade;
  int made;

  /// When it was warned of (ms); 0 where it hasn't been.
  int warnedAt;

  /// The person said it is theirs.
  bool mine;

  Map<String, Object?> toJson() => {'f': first, 'l': last, 'm0': firstMade, 'm': made, if (warnedAt > 0) 'w': warnedAt, if (mine) 'y': 1};

  static Stranger? fromJson(String hub, Object? j) {
    if (j is! Map || !StrangerDevices._hex32.hasMatch(hub)) return null;
    int n(String k) => j[k] is int ? j[k] as int : 0;
    if (n('f') <= 0) return null;
    return Stranger(hub: hub, first: n('f'), last: n('l') > 0 ? n('l') : n('f'), firstMade: n('m0'), made: n('m'), warnedAt: n('w'), mine: j['y'] == 1);
  }
}

/// Looks for [StrangerDevices] as the app runs: [checkEvery], and [firstAfter] the routes start. The account's list is
/// asked for only where a device heard from isn't on the one last asked for, and at most every [listEvery]
/// (relay/lib/accounts.dart allows 60 signed asks an hour).
class StrangerWatch {
  StrangerWatch({
    required this.devices,
    required this.siblings,
    required this.here,
    required this.listed,
    required this.warn,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// The app's own, once the routes have started (lib/people.dart); null in a browser, which keeps no words to ask the
  /// list with, and on a computer that speaks through its phone.
  static StrangerWatch? instance;

  final StrangerDevices devices;

  /// The account's other devices heard from, by hub name, with when each one's newest prekey was made; null where
  /// this device is in no account, or its forward secrecy hasn't loaded.
  final Map<String, int>? Function() siblings;

  /// This device's own hub name.
  final String Function() here;

  /// The account's list, asked of the relay.
  final Future<List<AccountDevice>> Function() listed;

  /// Says that [stranger] is using the account: a notification.
  final void Function(Stranger stranger) warn;

  final DateTime Function() _now;

  static const checkEvery = Duration(minutes: 30);
  static const firstAfter = Duration(minutes: 2);
  static const listEvery = Duration(hours: 1);

  Timer? _first, _every;
  Set<String> _listedHubs = const {};
  List<AccountDevice>? _list;
  DateTime? _listedAt;
  bool _busy = false;

  void start() {
    _first ??= Timer(firstAfter, () => unawaited(check()));
    _every ??= Timer.periodic(checkEvery, (_) => unawaited(check()));
  }

  void stop() {
    _first?.cancel();
    _every?.cancel();
    _first = _every = null;
  }

  /// Looks once. The list is asked for again where a device heard from isn't on it and it is [listEvery] old.
  Future<void> check() async {
    if (_busy) return;
    final heard = siblings();
    if (heard == null) return;
    _busy = true;
    try {
      final me = here();
      final at = _listedAt;
      if (devices.wantsList(heard, here: me, listedHubs: _listedHubs) && (at == null || _now().difference(at) >= listEvery)) {
        final list = await listed();
        _list = list;
        _listedAt = _now();
        _listedHubs = {for (final d in list) if (d.hub.isNotEmpty) d.hub};
      }
      final list = _list;
      if (list == null) return;
      for (final s in devices.judge(heard, list, here: me)) {
        warn(s);
      }
    } catch (_) {
      // The relay couldn't be asked: tried again at the next look.
    } finally {
      _busy = false;
    }
  }
}
