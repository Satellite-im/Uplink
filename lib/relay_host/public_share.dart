/// Sharing a hosted relay with everyone on Uplink (docs/CIRCLE_RELAYS.md, section 8; Matt, 2026-12-06: "Would it be
/// possible for relays to join the public network so they can share their connection with all users on the uplink
/// network optionally, without seeing IPs or data by proxying through an official relay first", then "yes").
///
/// A switch in Settings › Host Relay, off by default, kept as `"public": bool` in the relay's `limits.json`. Shared,
/// the relay asks the official relays it links to for public standing (relay/lib/public_relays.dart); they watch its
/// link for a day before they give it any work, and every bit of work comes through them, sealed: nobody's app ever
/// connects to it, and it never sees anyone's address, name or what they say. The dashboard shows the share as one
/// more line, like a circle's.
///
/// Pure: no relay here (only relay_host_io.dart may name it, test/source_guards_test.dart).
library;

/// How the relay's share with everyone stands, for the dashboard's line: as the official relays answered (`public`
/// admitted; `waiting`, watched for [wait] more; `full`, no room for it just now; `off`, not shared or not linked), and
/// what it keeps for everyone.
class PublicShareView {
  const PublicShareView({this.state = 'off', this.wait, this.chunks = 0, this.copies = 0, this.bytes = 0});
  final String state;
  final Duration? wait;
  final int chunks;
  final int copies;
  final int bytes;

  @override
  bool operator ==(Object other) => other is PublicShareView && other.state == state && other.wait == wait && other.chunks == chunks && other.copies == copies && other.bytes == bytes;

  @override
  int get hashCode => Object.hash(state, wait, chunks, copies, bytes);
}

/// What a hosted relay that can share with everyone offers Settings › Host Relay. RelayHost (relay_host_io.dart) is
/// one; the screens look for it with `host is PublicSharing`, so a relay without it shows nothing of it.
abstract class PublicSharing {
  /// Whether it shares with everyone: `limits.json`'s `"public"`.
  bool get sharePublic;

  /// Turns sharing on or off: written to `limits.json`, and the relay started again where it runs, so the official
  /// relays are asked (or told no more).
  Future<void> setSharePublic(bool on);

  /// How the share stands now.
  PublicShareView get publicShare;
}

/// The bytes the public share may keep, out of [limits] (`limits.json`): the `"shares"` weight of `"public"` out of all
/// the weights (section 9; one each where not said), else half of the Files part (70%) of `disk`. 1 GB where there is
/// no `disk`.
int publicDiskOf(Map<String, Object?> limits) {
  final disk = limits['disk'];
  final total = disk is int && disk > 0 ? disk : 1 << 30;
  final shares = limits['shares'];
  if (shares is Map && shares.isNotEmpty) {
    num weight(Object? w) => w is num && w >= 0 ? w : 1;
    final all = shares.values.fold<num>(0, (a, w) => a + weight(w));
    final mine = shares.containsKey('public') ? weight(shares['public']) : 1;
    final sum = shares.containsKey('public') ? all : all + 1;
    if (sum <= 0) return 0;
    return (total * mine / sum).floor();
  }
  return total * 70 ~/ 100 ~/ 2;
}

/// [limits] with sharing turned [on]; where there were none, the least `limits.json` the relay reads (1 GB, no caps).
Map<String, Object?> limitsWithPublic(Map<String, Object?>? limits, bool on) => {
      ...?(limits?.isNotEmpty ?? false
          ? limits
          : const {'v': 1, 'disk': 1 << 30, 'up': 0, 'down': 0, 'month': 0, 'resetDay': 1, 'wifiOnly': false, 'drive': ''}),
      'public': on,
    };
