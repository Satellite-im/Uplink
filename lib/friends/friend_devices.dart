import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../me/me.dart' show MeStore;

/// A quiet line in a friend's conversation: their account began using a device not seen before (Matt, 2026-12-06, of
/// "Keys heal after a device is broken into": "Yes, A2 next"). When it was first seen, and how many new devices it
/// stands for (repeats within [FriendDevices.foldWithin] are folded into one line).
@immutable
class NewDeviceNote {
  const NewDeviceNote({required this.peer, required this.at, this.count = 1});
  final String peer;
  final int at;
  final int count;

  List<int> toJson() => [at, count];
}

/// The devices each friend's account has used, as their prekeys show them (ForwardSecrecy.onDevice), and the lines
/// "a new device" said in their conversations.
///
/// **Why.** Whoever copies a phone holds its account's identity, and can connect as one more device of it: the
/// friends' apps then seal to that device too, and nothing said so. Now a friend's app says, in the conversation, that
/// the account has a new device, as WhatsApp says a security code changed.
///
/// **When it says nothing.**
/// - For the first [knownFor] after an account is first heard from here (this build included: everything a friend's
///   devices offer on the first day is taken as theirs). A friend just added, or just updated to forward secrecy, has
///   all their devices seen in that day.
/// - For a device of a build from before forward secrecy turning into one with it: where the account had, freshly, a
///   device sending the old way with no name ([unnamedOld]), the new name may be that device updated. It is held, and
///   said only if a device still sends the old way with no name after it ([sawUnnamedOld]).
/// - For a device restored from the backup of one of the account's own ([FsBundle.replaces] naming a device seen here
///   before). Only a claim, which a copy could make too: held, and said if the device it names offers a newer prekey
///   after (it is still in use, so this one was added beside it).
/// - Held ones are let go after [holdFor] unsaid.
/// A reinstall made without a backup has a new name and nothing to say it replaces another: it is said, and its line
/// reads "a new device", which a reinstall is to the app.
///
/// **Folding.** A line within [foldWithin] of the one before for the same account counts one more device instead of
/// adding a line.
class FriendDevices extends ChangeNotifier {
  FriendDevices(this.store, {DateTime Function()? now}) : _now = now ?? DateTime.now {
    _read();
  }

  static FriendDevices? instance;

  final MeStore store;
  final DateTime Function() _now;

  /// Where it is kept, in the app's choices, as JSON.
  static const keptName = 'friend_devices';

  /// How long after an account is first heard from its new devices are taken as its own without a word.
  static const knownFor = Duration(days: 1);

  /// How long a device that may be another updated, or restored, is held before it is let go unsaid.
  static const holdFor = Duration(days: 7);

  /// Lines for one account this close together are one.
  static const foldWithin = Duration(days: 1);

  /// The most device names kept for an account (forward secrecy keeps 8; reinstalls add more over time), the first
  /// seen longest ago going first; the most lines kept for one; the most accounts kept.
  static const mostDevices = 24;
  static const mostNotes = 10;
  static const mostPeers = 2000;

  final Map<String, _Peer> _peers = {};

  void _read() {
    _peers.clear();
    try {
      final j = jsonDecode(store.choice(keptName, '{}'));
      if (j is Map) {
        for (final e in j.entries) {
          final p = _Peer.fromJson(e.value);
          if (p != null) _peers['${e.key}'] = p;
        }
      }
    } catch (_) {}
  }

  void _write() {
    while (_peers.length > mostPeers) {
      _peers.remove(_peers.entries.reduce((a, b) => b.value.first < a.value.first ? b : a).key);
    }
    store.set(keptName, _peers.isEmpty ? '' : jsonEncode({for (final e in _peers.entries) e.key: e.value.toJson()}));
  }

  /// The lines said in [peer]'s conversation, the oldest first.
  List<NewDeviceNote> notesFor(String peer) => [for (final n in _peers[peer]?.notes ?? const <List<int>>[]) NewDeviceNote(peer: peer, at: n[0], count: n[1])];

  /// The device names known for [peer], for a test.
  Set<String> devicesOf(String peer) => {...?_peers[peer]?.devices.keys};

  /// A device of [peer] offered a prekey newer than what was held (ForwardSecrecy.onDevice): [device], [replaces] where
  /// it says it took another's place, and whether the account had, freshly, a device of a build from before that can't
  /// say its name ([unnamedOld]). Answers the line said now, if any.
  NewDeviceNote? heard(String peer, String device, {String? replaces, bool unnamedOld = false}) {
    final now = _now().millisecondsSinceEpoch;
    final p = _peers[peer];
    if (p == null) {
      _peers[peer] = _Peer(first: now, devices: {device: now});
      _write();
      return null;
    }
    var changed = _dropHeld(p, now);
    NewDeviceNote? said;
    if (p.devices.containsKey(device)) {
      // A device another said it replaced is still in use: that other was added beside it.
      final beside = [for (final e in p.held.entries) if (e.value.replaces == device) e.key];
      for (final d in beside) {
        final h = p.held.remove(d)!;
        said = _note(peer, p, h.at);
        changed = true;
      }
      if (changed) _write();
      if (said != null) notifyListeners();
      return said;
    }
    p.devices[device] = now;
    while (p.devices.length > mostDevices) {
      p.devices.remove(p.devices.entries.reduce((a, b) => b.value < a.value ? b : a).key);
    }
    if (now - p.first < knownFor.inMilliseconds) {
      // Its first day here: taken as theirs.
    } else if (replaces != null && p.devices.containsKey(replaces)) {
      p.held[device] = _Held(now, replaces);
    } else if (unnamedOld) {
      p.held[device] = _Held(now, '');
    } else {
      said = _note(peer, p, now);
    }
    _write();
    if (said != null) notifyListeners();
    return said;
  }

  /// A device of [peer] sent the old way with no name (ForwardSecrecy.onUnnamedOld): a device held as possibly that one
  /// updated is not, and is said.
  NewDeviceNote? sawUnnamedOld(String peer) {
    final p = _peers[peer];
    if (p == null) return null;
    final now = _now().millisecondsSinceEpoch;
    var changed = _dropHeld(p, now);
    NewDeviceNote? said;
    for (final d in [for (final e in p.held.entries) if (e.value.replaces.isEmpty) e.key]) {
      final h = p.held.remove(d)!;
      said = _note(peer, p, h.at);
      changed = true;
    }
    if (changed) _write();
    if (said != null) notifyListeners();
    return said;
  }

  bool _dropHeld(_Peer p, int now) {
    final before = p.held.length;
    p.held.removeWhere((_, h) => now - h.at >= holdFor.inMilliseconds);
    return p.held.length != before;
  }

  NewDeviceNote _note(String peer, _Peer p, int at) {
    final last = p.notes.isEmpty ? null : p.notes.last;
    if (last != null && (at - last[0]).abs() < foldWithin.inMilliseconds) {
      last[1]++;
      return NewDeviceNote(peer: peer, at: last[0], count: last[1]);
    }
    p.notes
      ..add([at, 1])
      // One held and said later may be older than the last.
      ..sort((a, b) => a[0].compareTo(b[0]));
    while (p.notes.length > mostNotes) {
      p.notes.removeAt(0);
    }
    return NewDeviceNote(peer: peer, at: at);
  }

  /// [peer] forgotten: they started over with new keys (lib/net/moves.dart), and every device of their new id is new,
  /// so it starts again, silent for its first day.
  void forget(String peer) {
    if (_peers.remove(peer) == null) return;
    _write();
    notifyListeners();
  }

    /// Everything forgotten: signed out.
  void clear() {
    _peers.clear();
    store.set(keptName, '');
    notifyListeners();
  }
}

class _Held {
  _Held(this.at, this.replaces);
  final int at;

  /// The device it said it replaced; '' for one that may be a device of a build from before, updated.
  final String replaces;
}

class _Peer {
  _Peer({required this.first, required this.devices, Map<String, _Held>? held, List<List<int>>? notes}) : held = held ?? {}, notes = notes ?? [];
  final int first;
  final Map<String, int> devices;
  final Map<String, _Held> held;
  final List<List<int>> notes;

  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');

  Map<String, Object?> toJson() => {
    'f': first,
    'd': devices,
    if (held.isNotEmpty) 'h': {for (final e in held.entries) e.key: [e.value.at, e.value.replaces]},
    if (notes.isNotEmpty) 'n': notes,
  };

  static _Peer? fromJson(Object? j) {
    if (j is! Map || j['f'] is! int || j['d'] is! Map) return null;
    final devices = <String, int>{
      for (final e in (j['d'] as Map).entries)
        if (_hex32.hasMatch('${e.key}') && e.value is int) '${e.key}': e.value as int,
    };
    final held = <String, _Held>{};
    final h = j['h'];
    if (h is Map) {
      for (final e in h.entries) {
        final v = e.value;
        if (_hex32.hasMatch('${e.key}') && v is List && v.length == 2 && v[0] is int && v[1] is String) held['${e.key}'] = _Held(v[0] as int, v[1] as String);
      }
    }
    final notes = <List<int>>[];
    final n = j['n'];
    if (n is List) {
      for (final x in n) {
        if (x is List && x.length == 2 && x[0] is int && x[1] is int) notes.add([x[0] as int, x[1] as int]);
      }
    }
    return _Peer(first: j['f'] as int, devices: devices, held: held, notes: notes);
  }
}
