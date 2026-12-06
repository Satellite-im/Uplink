/// A circle relay's link to the official relays (docs/CIRCLE_RELAYS.md in the app, section 3, "The link"; Matt,
/// 2026-12-06): a relay a member hosts for their circles dials the official relays and asks to stay, showing the grants
/// its circles' owners or admins signed. An official relay keeps the link while one of them is good and drops it when
/// the last runs out or is withdrawn.
///
/// What is here: the grant as the link reads it ([CircleGrant]), the check a grant is held to ([GrantCheck]: stage 2's
/// verifier in `circle_grants.dart` once it is merged; until then [refuseGrants], so a relay started with circles on
/// links none), and the circle relay's own grants as its keeper's app writes them ([CircleGrantsFile]).
library;

import 'dart:convert';
import 'dart:io';

/// A grant as the link reads it: the relay it is for, the circle's room by its hash, and until when.
class CircleGrant {
  const CircleGrant({required this.relay, required this.room, required this.until, required this.json});

  final String relay;

  /// Hex SHA-256 of the circle's room id: what every grant names a circle by. Never its name or members.
  final String room;

  /// When it runs out, in ms since the epoch.
  final int until;

  /// The grant as it was signed, to pass on.
  final Map<String, Object?> json;

  static final _hex64 = RegExp(r'^[0-9a-f]{64}$');
  static final _key = RegExp(r'^0[23][0-9a-f]{64}$');
  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');

  /// The longest grant taken, written as JSON: the roster of an admin's grant is most of it.
  static const most = 6 << 10;

  /// [m] read as a grant's shape (docs/CIRCLE_RELAYS.md, "Grant"), or null. Nothing is checked but the shape: the
  /// signature and the signer's standing are [GrantCheck]'s.
  static CircleGrant? shape(Object? m) {
    if (m is! Map) return null;
    final relay = m['relay'], room = m['room'], until = m['until'], by = m['by'], owner = m['owner'], sig = m['sig'];
    if (m['t'] != 'relay-grant' || m['v'] != 1) return null;
    if (relay is! String || !_hex32.hasMatch(relay) || room is! String || !_hex64.hasMatch(room)) return null;
    if (until is! int || by is! String || !_hex32.hasMatch(by) || owner is! String || !_hex32.hasMatch(owner) || sig is! String) return null;
    // The signer's key (33 bytes, hex), whose name is `by`: the verifier checks that.
    final key = m['key'];
    if (key is! String || !_key.hasMatch(key)) return null;
    // How members reach it: `ghost-relay://<its name>?via=<official relay>`, never with a Direct node (`n=`). Its
    // `direct`, where the host allowed one, is the fallback's alone (stage 5): hops never use it.
    final addr = m['addr'];
    if (addr != null) {
      final u = addr is String ? Uri.tryParse(addr) : null;
      if (u == null || u.scheme != 'ghost-relay' || u.host != relay || u.queryParameters.containsKey('n')) return null;
    }
    if (m.containsKey('direct') && m['direct'] is! String) return null;
    for (final k in const ['disk', 'up', 'down']) {
      if (m[k] is! int || (m[k] as int) < 0) return null;
    }
    if (m.containsKey('roster') && m['roster'] is! String) return null;
    final json = <String, Object?>{for (final e in m.entries) if (e.key is String) e.key as String: e.value};
    if (jsonEncode(json).length > most) return null;
    return CircleGrant(relay: relay, room: room, until: until, json: json);
  }
}

/// Whether [grant] is good for the relay named [relay] at [now]: its `key`'s name is `by`, it is signed by that key, `by`
/// is the circle's owner or an admin the `roster` names (its owner key's name is `owner`, its generation signed, and no
/// older than the highest seen for the room), for that relay, and not run out. The circle's room hash where it is, else
/// null. Stage 2's verifier (`circle_grants.dart`) keeps the generations it has seen.
typedef GrantCheck = String? Function(Map grant, {required String relay, required DateTime now});

/// Every grant refused: what an official relay checks with until stage 2's verifier is wired in (`circle_grants.dart`,
/// `CircleGrants.verify`), so turning circles on before then links no circle relay at all.
String? refuseGrants(Map grant, {required String relay, required DateTime now}) => null;

/// The shape, the relay and the time alone, no signature: for tests, and for nothing else. A relay that checked grants
/// this way would let anyone stay.
String? shapeOnlyGrants(Map grant, {required String relay, required DateTime now}) {
  final g = CircleGrant.shape(grant);
  if (g == null || g.relay != relay || g.until <= now.millisecondsSinceEpoch) return null;
  return g.room;
}

/// A withdraw (docs/CIRCLE_RELAYS.md, "Withdraw"): the relay, the circle's room by its hash, and who signed it.
/// Checked as a grant is, by a [WithdrawCheck]; the room hash where it is good, else null.
typedef WithdrawCheck = String? Function(Map withdraw, {required String relay});

/// Every withdraw refused (until stage 2's verifier is wired in), and the shape alone (tests).
String? refuseWithdraws(Map withdraw, {required String relay}) => null;
String? shapeOnlyWithdraws(Map withdraw, {required String relay}) {
  final room = withdraw['room'];
  if (withdraw['t'] != 'relay-withdraw' || withdraw['v'] != 1 || withdraw['relay'] != relay) return null;
  final key = withdraw['key'];
  if (key is! String || !CircleGrant._key.hasMatch(key)) return null;
  return room is String && CircleGrant._hex64.hasMatch(room) ? room : null;
}

/// How many circle relays an official relay links: for one circle (by its room hash), and for all of them together.
/// A grant for a circle that has its share is passed over; a relay left with none is refused.
class CircleLimits {
  const CircleLimits({this.each = 8, this.all = 256, this.grantsEach = 32});

  /// Circle relays one circle may have linked here at once.
  final int each;

  /// Circle relays linked here at once, every circle together.
  final int all;

  /// Grants one circle relay may show: more are passed over.
  final int grantsEach;
}

/// The circle relay's own grants, as its keeper's app writes them (`GHOST_FED_GRANTS`, a file of `{"grants":[…]}`):
/// read again whenever it changes, and shown to the official relays as it dials them and again when it changes.
class CircleGrantsFile {
  CircleGrantsFile(this.file);
  final File file;
  DateTime? _seen;
  List<Map<String, Object?>> _grants = const [];

  /// The grants as last read: each the shape of one ([CircleGrant.shape]), at most [most].
  List<Map<String, Object?>> get grants => _grants;

  /// Reads the file where it changed since last read: true where what it holds changed.
  bool reload({int most = 32}) {
    DateTime? at;
    try {
      at = file.existsSync() ? file.lastModifiedSync() : null;
    } catch (_) {}
    if (at == _seen) return false;
    _seen = at;
    final before = jsonEncode(_grants);
    var read = <Map<String, Object?>>[];
    if (at != null) {
      try {
        final j = jsonDecode(file.readAsStringSync());
        final list = j is Map ? j['grants'] : j;
        if (list is List) {
          for (final g in list) {
            final shaped = CircleGrant.shape(g);
            if (shaped != null && read.length < most) read.add(shaped.json);
          }
        }
      } catch (_) {
        read = [];
      }
    }
    _grants = read;
    return jsonEncode(read) != before;
  }
}
