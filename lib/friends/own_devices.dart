import 'dart:async';

/// Which devices are this account's own, for what its devices hand each other alone: a history ([Friends.historyAsk])
/// and a catching up ([Friends.sinceAsk]).
///
/// A device signed in to the account is on the account's list, and the relay vouches for it there by its number and its
/// name on the hub together (Account.vouchesFor, GMFB-53). A computer paired with a phone is not: it took on the phone's
/// identity and was handed the key the account's devices seal copies with (lib/friends/handover.dart), so it sends and
/// opens copies as any device of the account does, and signs in to nothing. It had no number to ask under and nobody to
/// vouch for it, so it never asked for what it had missed and was never answered, and neither was its phone by it:
/// every copy that failed to reach it once was missing there for good (Matt, 2026-12-07: "often times when i chat on
/// mobile and then switch to desktop a bunch of the messages are missing and the sidebar of chats don't match up 1 to
/// 1").
///
/// So such a computer is a device of the account wherever it holds that key: it asks under the number every install
/// has ([device]), its phone answers it by the name on the hub it said over the pairing's own link ([linked],
/// StrangerDevices.linked), and it answers the devices on its phone's account's list ([phoneAddress], which the phone
/// said in the same handover), the phone among them. Two computers paired with one phone are each in step with the
/// phone, and through it with each other.
class OwnDevices {
  const OwnDevices({
    required this.address,
    required this.device,
    required this.name,
    required this.holdsKey,
    required this.linked,
    required this.phoneAddress,
    required this.listed,
  });

  /// The account signed in to here; null where none is.
  final String? Function() address;

  /// This device's number, as an account's list would name it, and its name.
  final String Function() device;
  final String Function() name;

  /// Whether the key the account's devices seal copies to each other with is held here: every device signed in, and a
  /// computer its phone handed it to.
  final bool Function() holdsKey;

  /// On a phone: the names on the hub of the computers paired with it.
  final Set<String> Function() linked;

  /// On a computer paired with a phone: the account its phone is signed in to, as the phone last said; null elsewhere,
  /// or where the phone is in none.
  final String? Function() phoneAddress;

  /// The name on the list of the account at an address of the device with this number, where it is on that list now
  /// under this name on the hub; null where it is not, or the relay can't say.
  final Future<String?> Function(String address, String device, String hub) listed;

  /// This device among its account's: its number and its name. Null where it is in no account and holds no key of one.
  ({String device, String name})? get here => address() != null || holdsKey() ? (device: device(), name: name()) : null;

  /// The name of the device numbered [device], where it is one of this account's and is [hub] on the hub (the name the
  /// hub says sent what is being answered): its name on the account's list, or '' for a computer paired with this
  /// phone, which is on no list. Null where it is neither.
  Future<String?> vouch(String device, String hub) async {
    if (hub.isEmpty || device.isEmpty) return null;
    final account = address() ?? phoneAddress();
    if (account != null && account.isNotEmpty) {
      try {
        final name = await listed(account, device, hub);
        if (name != null) return name;
      } catch (_) {}
    }
    return linked().contains(hub) ? '' : null;
  }
}
