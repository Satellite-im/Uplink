import 'dart:convert';
import 'dart:math' show min;

import 'sha256.dart';

/// A circle relay's limits (docs/CIRCLE_RELAYS.md, "Contracts between the stages", Limits): what its host chose in
/// the app's wizard, kept as `limits.json` in the relay's folder and read by the relay as it starts. Every limit is a
/// ceiling the relay never passes. Pure Dart, so the app's screens can read and show it in any build.
///
/// `{"v":1,"disk":…,"up":…|0,"down":…|0,"month":…|0,"resetDay":1-28,"wifiOnly":bool,"drive":"<path>","directWhenDown":bool,"public":bool,"shares":{"public":w,"<roomHash>":w,…}}`: sizes in
/// bytes, rates in bytes a second, 0 meaning no cap.
class HostLimits {
  const HostLimits({required this.disk, this.up = 0, this.down = 0, this.month = 0, this.resetDay = 1, this.wifiOnly = false, this.drive = '', this.directWhenDown = false, this.public = false, this.shares = const {}});

  /// The version written.
  static const version = 1;

  /// The least disk a relay may be given: 1 GB, as the app shows sizes.
  static const leastDisk = 1000000000;

  /// What the relay may keep on disk, in all.
  final int disk;

  /// Upload (out of the host's machine) and download (into it), in bytes a second; 0 for no cap.
  final int up, down;

  /// What may pass in a month, both ways together; 0 for no cap.
  final int month;

  /// The day of the month the month's count starts again, 1 to 28.
  final int resetDay;

  /// Only on Wi-Fi or Ethernet, never a phone's mobile data.
  final bool wifiOnly;

  /// The folder on the chosen drive where history and Files are kept; empty for the relay's own folder.
  final String drive;

  /// Whether the host lets its circles reach this device directly, seeing its IP address, while Uplink's relays are
  /// down (docs/CIRCLE_RELAYS.md, `direct`); off unless chosen. Offers carry the device's Direct node id only when on.
  final bool directWhenDown;

  /// Whether the host shares the relay with everyone on Uplink besides its circles (docs/CIRCLE_RELAYS.md, section 8,
  /// stage 7); off unless chosen.
  final bool public;

  /// How [disk] is divided (docs/CIRCLE_RELAYS.md, section 9): a weight for "Everyone on Uplink" ([publicShare]) and for
  /// each circle that accepted it, by its room hash; one missing counts 1, so evenly by default. Each share is a
  /// ceiling for what its circle (or the public) keeps, lent to the others while it isn't used.
  final Map<String, int> shares;

  /// The key of the public's share.
  static const publicShare = 'public';

  /// The weight of [key]'s share.
  int weightOf(String key) => shares[key] ?? 1;

  /// What each of [keys] (the public, where shared, and each circle that accepted it) may keep: [disk] divided by
  /// their weights, whatever is left over by rounding going to the first.
  Map<String, int> shareBytes(Iterable<String> keys) {
    final all = keys.toList();
    final weights = [for (final k in all) weightOf(k)];
    final sum = weights.fold<int>(0, (a, b) => a + b);
    if (all.isEmpty) return const {};
    if (sum == 0) return {for (final k in all) k: 0};
    final out = <String, int>{for (final (i, k) in all.indexed) k: disk ~/ sum * weights[i] + disk % sum * weights[i] ~/ sum};
    final left = disk - out.values.fold<int>(0, (a, b) => a + b);
    final first = all.indexWhere((k) => weightOf(k) > 0);
    out[all[first]] = out[all[first]]! + left;
    return out;
  }

  /// [j]'s weights: each a whole number, 0 or more, keyed by a string; anything else left out.
  static Map<String, int> sharesOf(Object? j) => j is Map ? {for (final e in j.entries) if (e.key is String && e.value is num && (e.value as num).isFinite && (e.value as num) >= 0) e.key as String: (e.value as num).toInt()} : const {};

  /// Its split of [disk]: history 20% and held DMs 10%, at most [historyMost] and [heldMost], and Files the rest, so a
  /// big drive goes to its circles' files (Matt, 2026-12-07: "I want you to carry over any work that's needed to get the
  /// full 8tb drive available on the Uplink Alpha Testers"; 8 TB kept 2.4 TB back for chats a month of which is a
  /// few GB).
  int get historyBytes => min(disk * 20 ~/ 100, historyMost);
  int get heldBytes => min(disk * 10 ~/ 100, heldMost);
  int get filesBytes => disk - historyBytes - heldBytes;

  /// The most kept for history and for held DMs, however big the disk.
  static const historyMost = 100000000000, heldMost = 50000000000;

  Map<String, Object?> toJson() => {'v': version, 'disk': disk, 'up': up, 'down': down, 'month': month, 'resetDay': resetDay, 'wifiOnly': wifiOnly, 'drive': drive, 'directWhenDown': directWhenDown, 'public': public, 'shares': {for (final k in shares.keys.toList()..sort()) k: shares[k]}};

  String encode() => jsonEncode(toJson());

  /// What [j] says, where it is limits of a version this reads and [disk] is at least [leastDisk]; null otherwise.
  static HostLimits? fromJson(Object? j) {
    if (j is! Map || j['v'] != version) return null;
    int n(String k) {
      final v = j[k];
      return v is num && v >= 0 && v.isFinite ? v.toInt() : -1;
    }

    final disk = n('disk'), up = n('up'), down = n('down'), month = n('month'), day = n('resetDay');
    if (disk < leastDisk || up < 0 || down < 0 || month < 0 || day < 1 || day > 28) return null;
    final drive = j['drive'];
    return HostLimits(disk: disk, up: up, down: down, month: month, resetDay: day, wifiOnly: j['wifiOnly'] == true, drive: drive is String ? drive : '', directWhenDown: j['directWhenDown'] == true, public: j['public'] == true, shares: sharesOf(j['shares']));
  }

  static HostLimits? decode(String text) {
    try {
      return fromJson(jsonDecode(text));
    } catch (_) {
      return null;
    }
  }

  HostLimits copyWith({int? disk, int? up, int? down, int? month, int? resetDay, bool? wifiOnly, String? drive, bool? directWhenDown, bool? public, Map<String, int>? shares}) =>
      HostLimits(disk: disk ?? this.disk, up: up ?? this.up, down: down ?? this.down, month: month ?? this.month, resetDay: resetDay ?? this.resetDay, wifiOnly: wifiOnly ?? this.wifiOnly, drive: drive ?? this.drive, directWhenDown: directWhenDown ?? this.directWhenDown, public: public ?? this.public, shares: shares ?? this.shares);

  @override
  bool operator ==(Object other) => other is HostLimits && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
}

/// What a room is named by in every grant and count (the contract's room hash): the hex SHA-256 of the UTF-8 of the
/// room's id as the hub knows it (32 hex, `Circle.room`, or a space's room, or a Files space's id).
String roomHashOf(String room) => hexOf(sha256(utf8.encode(room)));

/// A relay's counts for one month (`usage.json`, the contract's usage counters):
/// `{"month":"YYYY-MM","up":…,"down":…,"byRoom":{"<roomHash>":{"up":…,"down":…,"disk":…}}}`. [month] is the month the
/// count started in, by the host's reset day.
class HostUsage {
  HostUsage({required this.month, this.up = 0, this.down = 0, Map<String, RoomUsage>? byRoom}) : byRoom = byRoom ?? {};

  final String month;
  int up, down;
  final Map<String, RoomUsage> byRoom;

  int get total => up + down;

  /// The most rooms counted: the rest are added to none (a relay of a few circles has a few hundred rooms at most).
  static const mostRooms = 5000;

  RoomUsage room(String hash) => byRoom[hash] ??= RoomUsage();

  Map<String, Object?> toJson() => {
        'month': month,
        'up': up,
        'down': down,
        'byRoom': {for (final e in byRoom.entries) e.key: e.value.toJson()},
      };

  static HostUsage? fromJson(Object? j) {
    if (j is! Map || j['month'] is! String) return null;
    int n(Object? v) => v is num && v >= 0 && v.isFinite ? v.toInt() : 0;
    final rooms = <String, RoomUsage>{};
    final by = j['byRoom'];
    if (by is Map) {
      for (final e in by.entries) {
        final v = e.value;
        if (e.key is String && v is Map && rooms.length < mostRooms) rooms[e.key as String] = RoomUsage(up: n(v['up']), down: n(v['down']), disk: n(v['disk']));
      }
    }
    return HostUsage(month: j['month'] as String, up: n(j['up']), down: n(j['down']), byRoom: rooms);
  }

  static HostUsage? decode(String text) {
    try {
      return fromJson(jsonDecode(text));
    } catch (_) {
      return null;
    }
  }

  /// The month a count at [now] (the host's local time) belongs to, for a reset on [resetDay]: the month it started in.
  static String monthOf(DateTime now, int resetDay) {
    var y = now.year, m = now.month;
    if (now.day < resetDay) {
      m -= 1;
      if (m == 0) {
        m = 12;
        y -= 1;
      }
    }
    return '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}';
  }

  /// When the count of the month [month] starts again, for a reset on [resetDay].
  static DateTime nextReset(String month, int resetDay) {
    final y = int.parse(month.substring(0, 4)), m = int.parse(month.substring(5, 7));
    return DateTime(m == 12 ? y + 1 : y, m == 12 ? 1 : m + 1, resetDay);
  }
}

/// One room's share of a month: bytes up and down, and what it keeps on disk now.
class RoomUsage {
  RoomUsage({this.up = 0, this.down = 0, this.disk = 0});
  int up, down, disk;
  Map<String, Object?> toJson() => {'up': up, 'down': down, 'disk': disk};
}
