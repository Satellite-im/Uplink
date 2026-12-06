import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../friends/buddies.dart';
import '../friends/groups.dart';
import '../kit/settings_kit.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../net/carrier.dart';
import '../net/hub_link.dart';
import '../net/lan/lan_carrier.dart';
import '../net/lan/lan_ground.dart' show lanGroundMissing;
import '../net/lora/lora_carrier.dart' show LoraCarrier;
import '../net/lora/mesh_link.dart' show boardPlaces;
import '../net/ledger.dart';
import '../net/name_watch.dart';
import '../net/net.dart';
import '../net/hub_carrier.dart' show HubRelay;
import '../net/p2p/node.dart';
import 'name_watch_words.dart';
import '../net/p2p/p2p.dart';
import '../net/p2p/p2p_carrier.dart' show P2pCarrier;
import '../net/switchboard.dart' show RouteUse, Switchboard;
import '../net/relay_choice.dart';
import 'added_relays_section.dart';
import 'common.dart';
import 'community_relays.dart';
import 'compose.dart';
import 'relay_host_section.dart';
import 'relay_pill.dart' show officialRelayWords, relayPillKey, relayPillShown;
import 'relay_web.dart';
import '../net/auto_relay.dart';
import '../net/circle_fallback.dart';
import 'circle_fallback_ui.dart';
import '../net/official_relays.dart';
import '../platform_info.dart';
import '../relay_host/words.dart' show joinHostedWords;
import 'settings.dart';
import 'settings_panes.dart' show settingsSections;
import 'shell.dart';
import 'window_chrome.dart' show MacChrome;
import '../l10n/words.dart';

/// What one of the people the routes reach is called in Settings › Network: their name, else their address, else (no
/// address of theirs being known here: a member of a group, say, or someone who asked to be a friend) the group they are
/// in, else the start of their install's name. An address that is empty is none (found in review, 2026-11-23: their
/// row was blank).
String peerLabel(Peer p, {Iterable<Group>? groups}) {
  final name = p.name?.trim() ?? '', address = p.address?.trim() ?? '';
  if (name.isNotEmpty) return name;
  if (address.isNotEmpty) return address;
  final group = (groups ?? Groups.instance.all).where((g) => !g.gone && g.member(p.id) != null).firstOrNull;
  if (group != null) return 'A member of ${group.title}';
  return p.id.length > 8 ? p.id.substring(0, 8) : p.id;
}

/// How the network stands, in a line: Settings' row for it.
String networkSummary() {
  final net = Net.instance;
  if (net.error != null) return 'Not set up';
  if (!net.on) return 'Off';
  final people = net.people.length;
  if (people == 0) return 'Nobody to reach yet';
  final up = net.board?.carriers.where((c) => c.state.value == CarrierState.up).length ?? 0;
  return '${people == 1 ? '1 person' : '$people people'} · ${up == 1 ? '1 route' : '$up routes'} ready';
}

/// What an invitation says: where to get the app, in words a person would send. When they have it and the two
/// phones text each other, the app offers to exchange keys, and that is what makes them reachable by the routes.
const inviteText = 'Join me on Uplink: calls and private chats straight between our phones. Get it at https://satellite.im';

/// Each route's icon in Settings › Routes.
LucideIcon _routeIcon(String id) => switch (id) { 'hub' => Lucide.globe, 'sms' => Lucide.messageSquare, 'lan' => Lucide.wifi, P2pCarrier.routeId => Lucide.link2, LoraCarrier.routeId => Lucide.waves, _ => Lucide.network };

/// How one route stands, for under its name: [on] is the network's own switch, [off] the route's switched off, and
/// [anyone] whether there is somebody to reach yet.
String _routeLine(Carrier c, {required bool on, required bool anyone, required bool off}) {
  if (off || !on) return 'Off';
  if (!anyone) return 'Waiting until there is someone to reach';
  return switch (c.state.value) {
    CarrierState.up => 'Ready',
    CarrierState.connecting => 'Connecting…',
    CarrierState.down => c.problem ?? 'Not working now',
    CarrierState.off => 'Off',
  };
}

/// How many devices the direct route knows of, in words (Settings › Routes › Direct).
String directKnownWords(int friends) => switch (friends) {
      0 => 'No friend\'s device known yet',
      1 => 'Knows 1 friend\'s device',
      _ => 'Knows $friends friends\' devices',
    };

/// Under [directKnownWords]: this account's own other devices, and how a device comes to be known.
String directKnownHint(int own) =>
    '${own == 0 ? '' : own == 1 ? 'And 1 other device of your own. ' : 'And $own other devices of your own. '}A device is known once it and this one have told each other they are here, which they do through the relay server.';

/// How many devices are linked now, in words, and under it whether each link is straight or through a link helper.
String directLinkedWords(int linked) => switch (linked) {
      0 => 'Not linked to any now',
      1 => 'Linked to 1 device now',
      _ => 'Linked to $linked devices now',
    };

/// The line under [directLinkedWords]: how many of the links are straight and how many go through a link helper; with
/// none, when a link is made at all.
String directLinkedHint(Iterable<P2pPathKind> links) {
  final straight = links.where((k) => k == P2pPathKind.direct).length, helped = links.where((k) => k == P2pPathKind.helper).length;
  if (links.isEmpty) return 'A link is made when the relay server can\'t carry something, and let go when nothing has been said on it for a while.';
  final parts = [if (straight > 0) '$straight straight', if (helped > 0) '$helped through a link helper'];
  return parts.isEmpty ? 'Finding the way.' : '${parts.join(', ')}.';
}

/// What "Only through link helpers" means, under its switch.
const directHelpersOnlyHint = 'Friends\' devices then see the link helper\'s address and not this device\'s, and calls go through the relay server alone. It is slower.';

/// What switching Direct on means, said before it is on (Settings › Routes › Direct, under its title).
const directOffWords =
    'Switched on, this device links straight with your own devices and your friends\' when the relay server can\'t carry something, and checks what the relay says against what they say; a call can go straight to a friend\'s device too. Only those devices are told where this one is, and they learn its network address. Switched off, everything goes through the relay server, calls included, and nobody in a call learns it.';

/// What Direct does, said while it is on.
const directOnWords = 'Straight between devices when the relay server can\'t carry something, and in a call with a friend. This device links only with your own devices and your friends\', and only they are told where it is: they learn its network address. Anyone else in a call reaches it through the relay server alone.';

/// What a link helper is, and what it sees, under the Direct section either way.
const directHelperWords =
    'A link helper is a server that helps two devices find each other and passes their sealed packets along where no straight path can be made. It sees which devices link and how much they send, never who they are or what is said.';

/// The relay in use names no link helper (a relay of one's own, or one that hasn't been given any): what that costs,
/// rather than a helper made up in its place. The row's label, and the line under it.
const directNoHelperLabel = 'The relay server names no link helper';
String directNoHelperHint({required bool helpersOnly}) => helpersOnly
    ? 'So nothing links while "Only through link helpers" is on.'
    : 'So only devices that can reach each other as they are link up, such as two on the same network: devices behind most home routers can\'t link.';

/// Settings › Routes › Direct (docs/OPEN_NETWORK.md, section 2; Matt, 2026-11-22: "p2p delivery with the relay as a
/// primary source but have p2p as a secondary back up"): what the direct route knows and holds now, and its one
/// choice. The route's own row, with its switch, is with the other routes above.
PaneSection directSection(BuildContext context, P2p p2p) {
  Widget icon(LucideIcon i) => AppIcon(i, size: 18);
  final links = p2p.carrier.links;
  // One device, however many streams or names it is linked under.
  final kinds = {for (final l in links) l.nodeId: l.kind}.values;
  return PaneSection(
    title: 'Direct',
    description: const Text(directOnWords),
    footer: const Text(directHelperWords),
    children: [
      SettingRow(
        key: const ValueKey('direct-known'),
        icon: icon(Lucide.users),
        label: directKnownWords(p2p.friendsDevices),
        hint: Text(directKnownHint(p2p.ownDevices)),
      ),
      SettingRow(
        key: const ValueKey('direct-linked'),
        icon: icon(Lucide.link),
        label: directLinkedWords(kinds.length),
        hint: Text(directLinkedHint(kinds)),
      ),
      SettingRow(
        key: const ValueKey('direct-helpers-only'),
        icon: icon(Lucide.eyeOff),
        label: 'Only through link helpers',
        hint: const Text(directHelpersOnlyHint),
        control: GlacierSwitch(checked: p2p.helpersOnly, onCheckedChange: p2p.setHelpersOnly, ariaLabel: 'Only through link helpers'),
      ),
      if (p2p.helpers.isEmpty)
        SettingRow(
          key: const ValueKey('direct-no-helpers'),
          icon: icon(Lucide.info),
          label: directNoHelperLabel,
          hint: Text(directNoHelperHint(helpersOnly: p2p.helpersOnly)),
        ),
    ],
  );
}

/// Settings › Routes › Direct before Direct is switched on: what switching it on means, "Only through link helpers",
/// which can be chosen first, and where the relay in use names no link helper, what that costs. Nothing of the direct
/// network is made to draw it.
PaneSection directOffSection(BuildContext context, Net net) {
  Widget icon(LucideIcon i) => AppIcon(i, size: 18);
  final helpers = net.relayHelpers;
  return PaneSection(
    title: 'Direct',
    description: const Text(directOffWords),
    footer: const Text(directHelperWords),
    children: [
      SettingRow(
        key: const ValueKey('direct-helpers-only'),
        icon: icon(Lucide.eyeOff),
        label: 'Only through link helpers',
        hint: const Text(directHelpersOnlyHint),
        control: GlacierSwitch(checked: net.helpersOnly, onCheckedChange: net.setHelpersOnly, ariaLabel: 'Only through link helpers'),
      ),
      if (helpers != null && helpers.isEmpty)
        SettingRow(
          key: const ValueKey('direct-no-helpers'),
          icon: icon(Lucide.info),
          label: directNoHelperLabel,
          hint: Text(directNoHelperHint(helpersOnly: net.helpersOnly)),
        ),
    ],
  );
}

/// Settings › Routes' row for Direct while its route is not made (switched off; switched on a moment ago; or on, and it
/// could not be made): the same name, words and switch as the route's own row, drawn from no route at all.
Widget _directOffRow(Net net, {required Widget icon, VoidCallback? onPress, String keyed = 'route-'}) {
  final on = net.directOn;
  return SettingRow(
    key: ValueKey('$keyed${P2pCarrier.routeId}'),
    icon: icon,
    label: P2pCarrier.label,
    hint: Text(!net.on || !on ? 'Off'.t : net.directProblem != null ? 'Not working on this device'.t : 'Starting…'.t),
    control: GlacierSwitch(checked: on, onCheckedChange: (v) => net.setRoute(P2pCarrier.routeId, v), ariaLabel: P2pCarrier.label),
    onPress: onPress,
  );
}

/// The routes' ids as Settings › Routes lists them, in the switchboard's order: those on [board], and Direct where it
/// is offered and its route is not made ([standIn]), in its place after the relay's.
List<String> _routeIds(Switchboard board, {required bool standIn}) {
  final ids = [for (final c in board.carriers) c.id];
  if (!standIn || ids.contains(P2pCarrier.routeId)) return ids;
  int at(String id) {
    final i = board.order.indexOf(id);
    return i < 0 ? board.order.length : i;
  }

  final mine = at(P2pCarrier.routeId);
  final i = ids.indexWhere((id) => at(id) > mine);
  return ids..insert(i < 0 ? ids.length : i, P2pCarrier.routeId);
}

String _ago(DateTime at) {
  final s = DateTime.now().difference(at).inSeconds;
  if (s < 60) return 'just now';
  if (s < 3600) return '${s ~/ 60} min ago';
  return '${s ~/ 3600} h ago';
}

// --- The local network route (GMFB-24; lib/net/lan) -----------------------------------------------------------------

/// Under the list of routes: what this build has no route for, and why; null where there is nothing to say.
String? routesFooter({required bool directOffered, required bool lanOffered, String? lanMissing}) {
  final parts = [
    if (!directOffered) 'A direct route between devices, with no server, isn\'t in this build yet.',
    if (!lanOffered) 'No local network route here: ${lanMissing ?? 'this build has none.'}',
  ];
  return parts.isEmpty ? null : parts.join(' ');
}

/// How many of the people's devices are heard on this network, and how many are linked, in words.
String lanFoundWords(int seen) => switch (seen) {
      0 => 'Nobody\'s device found on this network yet',
      1 => 'Found 1 device on this network',
      _ => 'Found $seen devices on this network',
    };
String lanLinkedWords(int linked) => switch (linked) {
      0 => 'Not linked to any now',
      1 => 'Linked to 1 device now',
      _ => 'Linked to $linked devices now',
    };

/// Under the Local network section: what the device says to the network, who can tell whose it is, and what Invisible
/// changes and doesn't (found in review, 2026-11-26: it said "Nothing is said while you are shown as Invisible", and
/// the device went on saying it was here under the same name, from the same address).
const lanSaysWords =
    'Every few seconds this device says it is here in a way only your own devices and your friends\' can recognise. Anyone else on the network sees that a copy of the app is at this address, never who you are. While you are shown as Invisible only your own devices can tell it is yours: it starts over under a new name, so your friends\' devices lose the one they knew, but a copy of the app is still seen at this address.';

/// Under [lanFoundWords]: whose devices are looked for, and when they are found.
const lanFoundHint =
    'Your own devices and your friends\', while they have Uplink open on the same Wi-Fi or wired network with this route switched on. A device is found within a few seconds of joining the network.';

/// Settings › Routes › Local network (GMFB-24): what the route finds and holds on this network now. Its own row, with
/// its switch, is with the other routes above. [nameOf] names a person by their install's name.
PaneSection lanSection(BuildContext context, LanCarrier lan, {required String Function(String id) nameOf}) {
  Widget icon(LucideIcon i) => AppIcon(i, size: 18);
  final links = lan.links;
  return PaneSection(
    title: 'Local network',
    description: const Tr('Straight between devices on the network this one is on, with no server and no internet. Used when the relay server can\'t carry something, and by itself where there is no internet at all.'),
    footer: const Text(lanSaysWords),
    children: [
      SettingRow(key: const ValueKey('lan-seen'), icon: icon(Lucide.wifi), label: lanFoundWords(lan.seen), hint: const Text(lanFoundHint)),
      SettingRow(
        key: const ValueKey('lan-linked'),
        icon: icon(Lucide.link2),
        label: lanLinkedWords(links.length),
        hint: links.isEmpty ? null : Text([for (final l in links) '${nameOf(l.peer)} at ${l.address}'].join('\n')),
      ),
    ],
  );
}

// --- Which route each conversation is on (GMFB-24) -------------------------------------------------------------------

/// A route's name as Settings › Routes says which one carried something: the names the routes go by, whether or not
/// the route is still there (Direct switched off since, say).
String routeName(String id) => switch (id) { 'hub' => 'Relay server', P2pCarrier.routeId => P2pCarrier.label, 'sms' => 'SMS', 'lan' => 'Local network', _ => id };

/// What went to someone and came from them, and by which route, as the line under their name says it.
String routeUseWords(RouteUse u, {required int now}) {
  final sent = u.sentBy == null ? 'Nothing sent lately' : 'Last sent by ${routeName(u.sentBy!)}, ${agoWords(u.sentAt!.millisecondsSinceEpoch, now)}';
  final came = u.cameBy == null ? 'nothing has come lately' : 'last came by ${routeName(u.cameBy!)}, ${agoWords(u.cameAt!.millisecondsSinceEpoch, now)}';
  return '$sent; $came.';
}

/// The route [u] was on last, whichever way: the one that brought something where that was later than what was sent.
String routeLastOf(RouteUse u) => u.cameBy != null && (u.sentAt == null || u.cameAt!.isAfter(u.sentAt!)) ? u.cameBy! : u.sentBy ?? '';

/// A group's line: each of its people who has been sent to or heard from with the route they were last on, in the
/// group's own order, then how many of the rest there are. [members] is each one's name with what is known of them.
String groupRouteWords(List<(String name, RouteUse? use)> members) {
  final known = [for (final (name, use) in members) if (use != null) '$name by ${routeName(routeLastOf(use))}'];
  final rest = members.length - known.length;
  final others = rest == 0 ? '' : known.isEmpty ? '' : '; nothing lately to or from ${rest == 1 ? '1 other' : '$rest others'}';
  return '${known.join(', ')}$others.';
}

/// The most conversations "Which route each conversation is on" lists: those used last.
const routesUsedShown = 20;

/// Settings › Routes › Which route each conversation is on (GMFB-24: "Settings › Network shows which route each
/// conversation is using"): each conversation with someone the routes reach, newest first, with the route that last
/// carried something each way and when. A person's own conversation is their row; a group of friends goes person by
/// person, since each of its people is reached by a route of their own ([groups], those this phone is in). From what
/// the switchboard saw ([Switchboard.used]), which the app keeps on this device from one run to the next
/// (lib/net/routes_kept.dart). [nameOf] names a person by their install's name.
PaneSection routesUsedSection(BuildContext context, Map<String, RouteUse> used, {required String Function(String id) nameOf, Iterable<Group> groups = const [], int? now}) {
  Widget icon(LucideIcon i) => AppIcon(i, size: 18);
  final at = now ?? DateTime.now().millisecondsSinceEpoch;
  // Each row with when anything last went or came in it, to put the newest first.
  final rows = <(DateTime, Widget)>[
    for (final e in used.entries)
      (
        e.value.last,
        SettingRow(
          key: ValueKey('used-${e.key}'),
          icon: icon(_routeIcon(routeLastOf(e.value))),
          label: nameOf(e.key),
          hint: Text(routeUseWords(e.value, now: at)),
        ),
      ),
  ];
  for (final g in groups) {
    if (g.gone) continue;
    final members = [for (final m in g.others) (m.label, used[m.id])];
    final uses = [for (final (_, u) in members) ?u];
    if (uses.isEmpty) continue;
    final last = uses.reduce((a, b) => a.last.isAfter(b.last) ? a : b);
    rows.add((
      last.last,
      SettingRow(
        key: ValueKey('used-group-${g.id}'),
        icon: icon(Lucide.users),
        label: g.title,
        hint: Text(groupRouteWords(members)),
      ),
    ));
  }
  rows.sort((a, b) => b.$1.compareTo(a.$1));
  return PaneSection(
    title: 'Which route each conversation is on',
    description: const Tr('The route that last carried something to each person, and the one that last brought something from them. A group goes person by person: each of its people is reached by a route of their own.'),
    footer: Text(
        '${rows.length > routesUsedShown ? 'The $routesUsedShown used last. ' : ''}Circles and spaces always go by the relay server they were made on, and texts by the phone\'s carrier. Kept on this device only, out of any backup, for a week, and deleted when you sign out.'),
    children: [for (final (_, row) in rows.take(routesUsedShown)) row],
  );
}

/// Whom Settings › Routes names by [id], an install's name: this account's own other devices, else as the routes know
/// them ([peerLabel]), else the start of the name.
String _usedName(String id) {
  final net = Net.instance;
  if (id == net.id) return 'Your other devices';
  final p = net.byId(id);
  if (p != null) return peerLabel(p);
  return id.length > 8 ? id.substring(0, 8) : id;
}

// --- Checking the relay (docs/OPEN_NETWORK.md, section 3) -----------------------------------------------------------

/// How long ago [at] was from [now] (both ms), in words.
String agoWords(int at, int now) {
  final s = (now - at) ~/ 1000;
  if (s < 60) return 'just now';
  if (s < 3600) return '${s ~/ 60} min ago';
  if (s < 2 * 86400) return '${s ~/ 3600} h ago';
  return '${s ~/ 86400} days ago';
}

/// The day [ms] fell on, as a row says it: "21 Nov".
String dayWords(int ms) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day} ${months[d.month - 1]}';
}

/// When the relay was last checked over direct links, and with how many friends' devices.
String relayCheckedWords(int at, int devices, {required int now}) =>
    at <= 0 ? 'Not checked yet' : 'Last checked ${agoWords(at, now)}, with ${devices == 1 ? '1 device' : '$devices devices'}';

/// How many messages both ends agreed on this week.
String relayMatchedWords(int matched) => '${matched == 1 ? '1 message' : '$matched messages'} matched this week';

/// How many had to come straight with the relay not at fault.
/// How many came straight after the relay didn't bring them, and of those how many were lost when it started again: only
/// what did come straight is counted (the review, D7).
String relayMadeUpWords(int madeUp, {int restarts = 0}) => madeUp == 0
    ? 'None had to come straight.'
    : '${madeUp == 1 ? '1 came' : '$madeUp came'} straight after the relay didn\'t bring ${madeUp == 1 ? 'it' : 'them'}${restarts == 0 ? '' : restarts == madeUp ? ', lost when it started again' : ' ($restarts lost when it started again)'}.';

/// One thing the relay got wrong, said as whose word it is (the review, D5): what the relay told the friend [who]'s
/// device, held to what happened here, put down only once the message came straight.
String relayWrongWords(LedgerWrong w, String who) => switch (w.kind) {
      LedgerWrongKind.passed => '$who\'s device says the relay passed on a message to you, and it never came by the relay',
      LedgerWrongKind.kept => '$who\'s device says the relay kept a message for you, and it never handed it over',
      LedgerWrongKind.away => '$who\'s device says the relay told it you were away while you were connected',
      LedgerWrongKind.gone => 'The relay said $who was gone while their device said it was connected',
    };

/// What the name watch does, in a line, and when it last asked.
String nameWatchWords(int friends) => friends == 0 ? 'No friends added by username yet' : 'Asks the relay about ${friends == 1 ? '1 friend\'s username' : '$friends friends\' usernames'} each day';

/// The line under [nameWatchWords]; [lastAsked] is 0 or less where nothing was asked yet.
String nameWatchHint(int lastAsked, {required int now}) => lastAsked <= 0
    ? 'Each is asked at a time of its own through the day, and the answer held against the key you added.'
    : 'Last asked ${agoWords(lastAsked, now)}. Each answer is held against the key you added; nothing the relay says changes who your friends are.';

/// Settings › Routes › Checking the relay (docs/OPEN_NETWORK.md, section 3; Matt, 2026-11-22: "p2p as a secondary back
/// up that validates everything our relay says"). Per relay, plainly: when it was last checked over direct links and
/// with how many devices, how many messages matched and how many were made up for, each thing it got wrong with its
/// day, and "Check now" (once a minute at most). Then the name watch, which needs no direct route. In a build with no
/// direct route ([ledger] null) it says the relay is checked only by the name watch, shows that alone, and dials
/// nothing.
PaneSection relayCheckSection(BuildContext context, {required Ledger? ledger, required LedgerCheck? check, required NameWatch? watch, required String relay, bool directOn = true, bool directOffered = false, String Function(String id)? nameOf, int? now}) {
  Widget icon(LucideIcon i) => AppIcon(i, size: 18);
  final at = now ?? DateTime.now().millisecondsSinceEpoch;
  String who(String id) {
    final n = nameOf?.call(id);
    return n == null || n.isEmpty ? (id.length >= 6 ? id.substring(0, 6) : id) : n;
  }

  final compares = ledger != null && check != null;
  final rows = <Widget>[];
  if (compares) {
    final records = ledger.relays;
    final r = records[relay];
    rows.add(SettingRow(
      key: const ValueKey('relay-checked'),
      icon: icon(Lucide.shieldCheck),
      label: relayCheckedWords(r?.lastChecked ?? 0, r?.devices ?? 0, now: at),
      hint: Text('Of ${relayInUseWords(relay)}, over direct links with your friends\' devices.'),
    ));
    if (r != null && r.lastChecked > 0) {
      rows.add(SettingRow(
        key: const ValueKey('relay-matched'),
        icon: icon(Lucide.check),
        label: relayMatchedWords(r.matched(at)),
        hint: Text(relayMadeUpWords(r.madeUp(at), restarts: r.restarts(at))),
      ));
      final wrong = r.wrong.reversed.toList();
      if (wrong.isEmpty) {
        rows.add(SettingRow(key: const ValueKey('relay-wrong-none'), icon: icon(Lucide.circleCheck), label: 'It got nothing wrong'));
      }
      for (final (i, w) in wrong.indexed) {
        rows.add(SettingRow(key: ValueKey('relay-wrong-$i'), icon: icon(Lucide.circleAlert), label: relayWrongWords(w, who(w.friend)), hint: Text(dayWords(w.at))));
      }
    }
    // Relays this device used before, with what was found of them.
    for (final o in records.values.where((o) => o.url != relay)) {
      rows.add(SettingRow(
        key: ValueKey('relay-before-${o.url}'),
        icon: icon(Lucide.history),
        label: 'Before: ${relayInUseWords(o.url)}',
        hint: Text('${relayCheckedWords(o.lastChecked, o.devices, now: at)}. ${relayMatchedWords(o.matched(at))}; ${o.wrong.length == 1 ? '1 thing' : '${o.wrong.length} things'} wrong.'),
      ));
    }
    final may = directOn && check.canCheckNow;
    rows.add(SettingRow(
      key: const ValueKey('relay-check-now'),
      icon: icon(Lucide.refreshCw),
      label: 'Check now',
      hint: Text(!directOn
          ? 'Switch Direct on above to compare.'
          : may
              ? 'Dials the friends the relay says are here, and compares.'
              : 'Checked a moment ago. Again in a minute.'),
      disabled: !may,
      onPress: may
          ? () async {
              final n = await check.checkNow();
              if (!context.mounted) return;
              toast(context, n == 0 ? 'Nobody the relay says is here can be compared with now' : 'Comparing with ${n == 1 ? '1 friend' : '$n friends'}');
            }
          : null,
    ));
  }
  // The name watch: what needs no direct route.
  if (watch != null) {
    rows.add(SettingRow(
      key: const ValueKey('names-watched'),
      icon: icon(Lucide.atSign),
      label: nameWatchWords(watch.watching),
      hint: Text(nameWatchHint(watch.lastAsked, now: at)),
    ));
    // In the rows' own ink, with what usually causes each said (the review, M1 and M2).
    final own = watch.own;
    if (own != null) rows.add(SettingRow(key: const ValueKey('names-own'), icon: icon(Lucide.info), label: ownNameWords(own), hint: Text('${dayWords(own.at)}. ${ownNameHint(own)}')));
    for (final (i, t) in watch.toldMe.reversed.indexed) {
      rows.add(SettingRow(key: ValueKey('names-told-$i'), icon: icon(Lucide.info), label: toldWords(who(t.by ?? ''), t.username), hint: Text('${dayWords(t.at)}. $toldHint')));
    }
    for (final (i, c) in watch.changes.indexed) {
      rows.add(SettingRow(key: ValueKey('names-changed-$i'), icon: icon(Lucide.info), label: friendNameChangedLabel(c.change.username), hint: Text('${dayWords(c.change.at)}. ${friendNameChangedHint(who(c.friend))}')));
    }
  }
  return PaneSection(
    title: 'Checking the relay',
    description: Text(compares
        ? 'Your devices and your friends\' compare what went between them, over direct links, to find anything the relay dropped or kept back. Friends\' usernames are asked of it again each day.'
        : directOffered
            ? 'Direct is off, so the relay is checked only by the name watch: friends\' usernames are asked of it again each day, and your own each time you connect. Switch Direct on above to compare what went between your devices and your friends\' over direct links too.'
            : 'This device has no direct route, so the relay is checked only by the name watch: friends\' usernames are asked of it again each day, and your own each time you connect. Nothing is dialled.'),
    footer: Text(compares
        ? 'What is compared is which messages went and came, and when: never their words. It goes only to the friend it concerns, sealed, over a direct link.'
        : 'Only the relay you use is asked. A friend whose username it now gives to another account is told, sealed, through the relay.'),
    children: rows,
  );
}

// --- The page (Matt, 2026-12-05: "clean up the routes settings page with better iconography and make it cleaner like
// the security tab it's a lot to scroll through as is") --------------------------------------------------------------

/// The pages Settings › Routes' rows open, each a section of its own inside Routes (settings_panes.dart): unlisted,
/// opened by its id, and searched.
const routesPageIds = ['routes-relay', 'routes-direct', 'routes-lan', 'routes-sms', 'routes-lora', 'routes-check', 'routes-people', 'routes-lately'];

/// The page a route's row opens, by the route's id; null for a route with no page of its own.
String? routePageOf(String id) => switch (id) {
      'hub' => 'routes-relay',
      P2pCarrier.routeId => 'routes-direct',
      LanCarrier.routeId => 'routes-lan',
      'sms' => 'routes-sms',
      LoraCarrier.routeId => 'routes-lora',
      _ => null,
    };

/// Opens one of Routes' own pages by its id, where it is there as things stand.
void _openRoutesPage(BuildContext context, SettingsModel m, String id) {
  final s = settingsSections.where((s) => s.id == id && settingsHere(s, m)).firstOrNull;
  if (s != null) push<void>(context, (context) => SectionPage(section: s, model: m));
}

/// How a route stands as the summary over the routes draws it.
enum RouteMarkState { ready, coming, trouble, off }

/// One route as the summary draws it: its id, name as written, and how it stands.
class RouteMark {
  const RouteMark(this.id, this.label, this.state);
  final String id;
  final String label;
  final RouteMarkState state;
}

/// Each route listed, as it stands: those on the switchboard, and Direct where it is offered and not made.
List<RouteMark> routeMarks({Net? net}) {
  final n = net ?? Net.instance;
  final board = n.board;
  if (board == null) return const [];
  return [
    for (final id in _routeIds(board, standIn: n.directOffered))
      if (board.carrier(id) case final c?)
        RouteMark(
          id,
          c.name,
          !n.on || board.off.contains(id)
              ? RouteMarkState.off
              : switch (c.state.value) {
                  CarrierState.up => RouteMarkState.ready,
                  CarrierState.connecting => RouteMarkState.coming,
                  CarrierState.down => RouteMarkState.trouble,
                  CarrierState.off => RouteMarkState.off,
                },
        )
      else
        RouteMark(id, P2pCarrier.label, !n.on || !n.directOn ? RouteMarkState.off : n.directProblem != null ? RouteMarkState.trouble : RouteMarkState.coming),
  ];
}

/// The summary's title: how the routes stand as a whole.
String routesStateWords({Net? net}) {
  final n = net ?? Net.instance;
  if (n.error != null) return 'Not set up';
  if (!n.on) return 'Off';
  final marks = routeMarks(net: n);
  if (marks.any((r) => r.state == RouteMarkState.ready)) return 'Connected';
  if (marks.any((r) => r.state == RouteMarkState.coming)) return 'Connecting…';
  return 'Not connected';
}

/// The routes' own switch, which the summary holds, and the line under it, as Settings' search finds it.
const routesOnLabel = 'Reach other phones with the app directly';

/// Settings › Routes: a summary of how the routes stand, over the map of Uplink's relays, with the routes' own switch, then a short row with a switch for each route, and rows to
/// what the routes do besides (checking the relay, a relay of this device's own, the people reached, what went lately).
/// Each row opens its own page, where what it is, its finer choices and its details are; nothing more is on this one.
/// The rows are the kit's, so Settings' search finds each.
List<Widget> networkPane(BuildContext context, SettingsModel m) {
  final net = Net.instance;
  final board = net.board;
  Widget icon(LucideIcon i) => AppIcon(i, size: 18);
  void open(String id) => _openRoutesPage(context, m, id);
  // What this build has no route for, under the list of routes.
  final routesNote = routesFooter(directOffered: net.directOffered, lanOffered: net.lan != null, lanMissing: lanGroundMissing());
  final people = net.people;
  final lately = net.recent.isNotEmpty || (board?.used.isNotEmpty ?? false);

  return [
    const RoutesSummary(),
    PaneSection(
      footer: board == null || routesNote == null ? null : Text(routesNote),
      children: [
        if (net.error != null) SettingRow(key: const ValueKey('routes-error'), icon: icon(Lucide.circleAlert), label: 'The routes could not be set up', hint: Text(net.error!)),
        if (board != null) ...[
          // Direct among them wherever the build offers it: its route's own row once it is made, else the same row
          // drawn from nothing, switched off (or on and not working), until the person switches it on.
          for (final id in _routeIds(board, standIn: net.directOffered))
            if (board.carrier(id) case final c?)
              _routeRow(net, c, onPress: routePageOf(id) == null ? null : () => open(routePageOf(id)!))
            else
              _directOffRow(net, icon: icon(_routeIcon(id)), onPress: () => open('routes-direct')),
          // LoRa is a route only once a Meshtastic board is named (docs/LORA.md): until then its row leads to where
          // one is named.
          if (board.carrier(LoraCarrier.routeId) == null) _loraStandIn(net, onPress: () => open('routes-lora')),
        ],
      ],
    ),
    PaneSection(children: [
      if (board != null)
        SettingRow(key: const ValueKey('routes-check'), icon: icon(Lucide.shieldCheck), label: 'Checking the relay', hint: Text(_checkLine(net)), onPress: () => open('routes-check')),
      SettingRow(
        key: const ValueKey('routes-people'),
        icon: icon(Lucide.users),
        label: 'People you can reach',
        hint: Text(people.isEmpty ? 'Nobody to reach yet'.t : people.length <= 2 ? people.map(peerLabel).join(', ') : '{n} people'.tf({'n': people.length})),
        onPress: () => open('routes-people'),
      ),
      if (lately)
        SettingRow(
          key: const ValueKey('routes-lately'),
          icon: icon(Lucide.history),
          label: 'Lately',
          hint: Text(net.recent.isEmpty ? 'Which route each conversation is on'.t : '${net.recent.first.words} · ${_ago(net.recent.first.at)}'),
          onPress: () => open('routes-lately'),
        ),
    ]),
  ];
}

/// One route's row: its icon, name, how it stands and its switch. [keyed] goes before its id in its key: a route's
/// own page draws the same row as Routes' list.
Widget _routeRow(Net net, Carrier c, {VoidCallback? onPress, String keyed = 'route-'}) {
  final board = net.board!;
  return SettingRow(
    key: ValueKey('$keyed${c.id}'),
    icon: AppIcon(_routeIcon(c.id), size: 18),
    label: c.name,
    hint: Text(_routeLine(c, on: net.on, anyone: net.people.isNotEmpty, off: board.off.contains(c.id))),
    control: GlacierSwitch(checked: !board.off.contains(c.id), onCheckedChange: (v) => net.setRoute(c.id, v), ariaLabel: c.name),
    onPress: onPress,
  );
}

/// LoRa's row before there is a route for it: where its board is, or that none is named; no switch, as there is
/// nothing to switch until a board is named.
Widget _loraStandIn(Net net, {VoidCallback? onPress}) => SettingRow(
      key: const ValueKey('route-lora'),
      icon: AppIcon(_routeIcon(LoraCarrier.routeId), size: 18),
      label: 'LoRa',
      hint: Text(net.loraBoard.isEmpty ? 'No board named yet'.t : net.loraBoard),
      onPress: onPress,
    );

/// The line under "Checking the relay": when it was last compared, else what the name watch does.
String _checkLine(Net net) {
  final r = net.ledger?.relays[net.hubUrl];
  final now = DateTime.now().millisecondsSinceEpoch;
  if (net.check != null && r != null && r.lastChecked > 0) return relayCheckedWords(r.lastChecked, r.devices, now: now);
  final watch = NameWatch.instance;
  return watch == null ? relayCheckedWords(0, 0, now: now) : nameWatchWords(watch.watching);
}

/// The top of a route's own page: what the route is, and its row with its switch, as on Routes' list.
List<Widget> _routeHead(Net net, String id) {
  final board = net.board;
  if (board == null) return const [];
  final c = board.carrier(id);
  if (c != null) return [PaneSection(description: Text(c.about), children: [_routeRow(net, c, keyed: 'route-page-')])];
  if (id == P2pCarrier.routeId && net.directOffered) {
    return [PaneSection(description: const Text(P2pCarrier.aboutWords), children: [_directOffRow(net, icon: AppIcon(_routeIcon(id), size: 18), keyed: 'route-page-')])];
  }
  return const [];
}

/// Settings › Routes › Relay server: the route, the relay in use and moving to another, and Stardust for running one.
List<Widget> routesRelayPage(BuildContext context, SettingsModel m) {
  final net = Net.instance;
  return [
    ..._routeHead(net, 'hub'),
    // On a circle's relays while none of Uplink's answers (lib/net/circle_fallback.dart): which, and what doesn't work.
    const CircleRelaysSection(),
    // Uplink's relays as a web: how this device reaches them, and how they reach each other (lib/ui/relay_web.dart).
    if (!PlatformInfo.isWeb)
      PaneSection(
        title: 'Uplink\'s relays',
        description: const Tr('They pass messages to each other, so friends on any of them reach you. Press one to use it.'),
        children: [
          const SettingRowBox(key: ValueKey('relay-web'), child: RelayWeb()),
          // The fastest relay picked by itself (lib/net/auto_relay.dart): on until someone chooses one.
          SettingRow(
            key: const ValueKey('relay-auto'),
            icon: const AppIcon(Lucide.gauge, size: 18),
            label: 'Use the fastest relay',
            hint: const Tr('Moves to the nearest of Uplink\'s relays by itself. Choosing one turns this off.'),
            control: GlacierSwitch(
              checked: AutoRelay.onIn(m.app),
              onCheckedChange: (v) {
                m.app.set(AutoRelay.choice, v ? 'on' : 'off');
                if (v) unawaited(AutoRelay.instance.look());
              },
              ariaLabel: 'Use the fastest relay',
            ),
          ),
          // The pill on the Mac's title strip, which its popunder can take off (lib/ui/relay_pill.dart).
          if (MacChrome.stripEnabled)
            SettingRow(
              key: const ValueKey('relay-pill-shown'),
              icon: const AppIcon(Lucide.activity, size: 18),
              label: 'Show in the title bar',
              hint: const Tr('The relay in use and its ping, pressed for this map.'),
              control: GlacierSwitch(checked: relayPillShown(m.app), onCheckedChange: (v) => m.app.set(relayPillKey, v ? 'on' : 'off'), ariaLabel: 'Show in the title bar'),
            ),
        ],
      ),
    // Relays added by hand: a community relay someone runs (lib/ui/added_relays_section.dart).
    PaneSection(
      title: 'Your relays',
      description: const Tr('Relays other people run, added by their address. Press one to use it.'),
      children: const [SettingRowBox(key: ValueKey('added-relays'), child: AddedRelaysBox())],
    ),
    if (net.board != null && net.hub != null) relaySection(context, net),
  ];
}

/// The relay in use, and another's address to move to (GMFB-25).
PaneSection relaySection(BuildContext context, Net net) {
  Widget icon(LucideIcon i) => AppIcon(i, size: 18);
  return PaneSection(
    description: const Tr('It sees which installs talk and when, never what they say. You can run your own and use it here instead of ours.'),
    footer: const Text(relayLimitsWords),
    children: [
      SettingRow(
        key: const ValueKey('relay-in-use'),
        icon: icon(Lucide.globe),
        label: relayInUseLabel(net),
        hint: Text('In use · ${_hubLine(net)}'),
      ),
      // A relay that runs in someone else's app (it said so in its hello; lib/relay_host): what its keeper sees, said
      // for as long as this app is on it, not only as it joined.
      if (net.hub!.hosted && !(net.relayHost?.isMine(net.hubUrl) ?? false))
        SettingRow(key: const ValueKey('relay-hosted'), icon: icon(Lucide.info), label: 'It runs in someone\'s app', hint: const Text(joinHostedWords)),
      // Whether this relay passes messages to other relays, as it said itself the last time the app signed in.
      if (net.hub!.state.value == CarrierState.up)
        SettingRow(
          key: const ValueKey('relay-talks'),
          icon: icon(Lucide.network),
          label: relayTalksWords(net.hub!.relay).$1,
          hint: Text(relayTalksWords(net.hub!.relay).$2),
        ),
      // The relay asked for a pass phrase and none was given, or the one given was wrong (a relay hosted from someone's
      // app, lib/relay_host): asked for here, and the relay asked again with it.
      if (net.hub!.passRefused != null) SettingRowBox(child: RelayPassBox(net: net)),
      // A record of where this account lives that couldn't be made, said rather than swallowed (found in the
      // review of relays that talk, 2026-11-23): without one nobody on another relay can reach this account.
      if (net.homes?.problem != null)
        SettingRow(
          key: const ValueKey('relay-home-problem'),
          icon: icon(Lucide.triangleAlert),
          label: 'Friends on other relays can\'t reach you',
          hint: Text(net.homes!.problem!),
        ),
      // Not on another of Uplink's own relays (the fastest, picked by itself or pressed on the map): only away from them.
      if (officialRelayAt(net.hubUrl) == null)
        SettingRow(
          key: const ValueKey('relay-use-default'),
          icon: icon(Lucide.undo2),
          label: 'Go back to Uplink\'s relay',
          hint: const Tr('satellite.im, where everyone else is.'),
          onPress: () async {
            await net.useRelay('');
            if (context.mounted) toast(context, 'Using Uplink\'s relay again');
          },
        ),
      SettingRowBox(child: RelayAddressField(net: net)),
      // Stardust for keeping a relay of one's own linked with Uplink's (lib/ui/community_relays.dart).
      SettingRow(
        key: const ValueKey('relay-earn'),
        icon: icon(Lucide.sparkles),
        label: 'Run a relay, earn Stardust',
        hint: const Tr('Keep a relay of your own on a server, and it\'s paid in Stardust each day for being up and for what it carries.'),
        onPress: () => push<void>(context, (_) => const CommunityRelaysScreen()),
      ),
    ],
  );
}

/// Settings › Routes › Direct: the route, then what it knows and holds now and its one choice; before it is on, what
/// switching it on means; where its core could not be started, why there is no Direct.
List<Widget> routesDirectPage(BuildContext context, SettingsModel m) {
  final net = Net.instance;
  final board = net.board;
  if (board == null) return const [];
  return [
    ..._routeHead(net, P2pCarrier.routeId),
    if (net.p2p != null) directSection(context, net.p2p!),
    // Offered and not on: what switching it on means, before it is.
    if (net.p2p == null && net.directOffered && net.directProblem == null) directOffSection(context, net),
    // A build with the direct route whose core could not be started (a library missing, or built for another machine):
    // the other routes go on, and this says why there is no Direct among them.
    if (net.p2p == null && net.directProblem != null)
      PaneSection(children: [
        SettingRow(key: const ValueKey('direct-problem'), icon: AppIcon(Lucide.circleAlert, size: 18), label: 'Direct isn\'t working on this device', hint: Text(net.directProblem!)),
      ]),
  ];
}

/// Settings › Routes › Local network (GMFB-24): the route, and while it is on, who is seen and linked on this network.
List<Widget> routesLanPage(BuildContext context, SettingsModel m) {
  final net = Net.instance;
  return [
    ..._routeHead(net, LanCarrier.routeId),
    if (net.board != null && net.lan != null && net.lanOn) lanSection(context, net.lan!, nameOf: _usedName),
  ];
}

/// Settings › Routes › SMS: the route as it stands, and what it costs.
List<Widget> routesSmsPage(BuildContext context, SettingsModel m) => _routeHead(Net.instance, 'sms');

/// Settings › Routes › LoRa (docs/LORA.md): the route once there is one, and where its Meshtastic board is.
List<Widget> routesLoraPage(BuildContext context, SettingsModel m) {
  final net = Net.instance;
  if (net.board == null) return const [];
  return [
    ..._routeHead(net, LoraCarrier.routeId),
    PaneSection(children: [SettingRowBox(child: LoraBoardBox(key: const ValueKey('lora-board'), net: net))]),
  ];
}

/// Settings › Routes › Host a relay on this device (lib/relay_host).

/// Settings › Routes › Checking the relay: what comparing over direct links found, and the name watch, which needs no
/// direct route.
List<Widget> routesCheckPage(BuildContext context, SettingsModel m) {
  final net = Net.instance;
  if (net.board == null) return const [];
  return [
    relayCheckSection(context, ledger: net.ledger, check: net.check, watch: NameWatch.instance, relay: net.hubUrl, directOn: net.p2p?.on ?? false, directOffered: net.directOffered && net.directProblem == null, nameOf: _friendName),
  ];
}

/// Settings › Routes › People you can reach: an invitation by text, each person with a test of the way to them, and
/// the name this phone goes by.
List<Widget> routesPeoplePage(BuildContext context, SettingsModel m) {
  final net = Net.instance;
  final board = net.board;
  Widget icon(LucideIcon i) => AppIcon(i, size: 18);

  // Sends a test to one person (by the route [only], where named) and says how it went.
  Future<void> test(Peer p, {String? only}) async {
    final r = await net.test(p, only: only);
    if (!context.mounted) return;
    final d = r.delivery;
    final by = board?.carrier(d.via ?? '')?.name ?? d.via;
    toast(
      context,
      !d.sent
          ? 'Couldn\'t send it: ${d.tried.join('; ')}'
          : d.acked
              ? 'Reached them by $by in ${r.took.inMilliseconds} ms'
              : d.handed == Handed.held
                  ? 'They are away: the relay server is keeping it for them'
                  : 'Sent by $by. Their phone shows it under Settings › Routes.',
      tone: d.sent ? GlacierToastTone.neutral : GlacierToastTone.danger,
    );
  }

  return [
    PaneSection(
      description: net.people.isEmpty ? null : const Tr('Press one to send a test and see which route carries it.'),
      footer: const Tr('It works with the people encryption is on with: exchanging keys by text is what introduces two phones. Nothing is sent anywhere until there is one. Everything that crosses is sealed between the two phones.'),
      children: [
        if (net.people.isEmpty) SettingRow(key: const ValueKey('people-none'), icon: icon(Lucide.users), label: 'Nobody to reach yet'),
        for (final p in net.people)
          SettingRow(
            icon: icon(Lucide.userRound),
            label: peerLabel(p),
            hint: Text(board == null ? '' : 'By ${board.routes(p, metered: true).map((c) => c.name).join(', ').ifEmpty('no route now')}'),
            pressIsMenu: true,
            onPress: () => showChoices(context, title: 'Test the way to ${peerLabel(p)}', choices: [
              Choice('Send a test', Lucide.send, () => test(p)),
              if (board?.carrier('hub') != null) Choice('By the relay server only', Lucide.globe, () => test(p, only: 'hub')),
              if (board?.carrier('p2p') != null) Choice('By a direct link only', Lucide.link2, () => test(p, only: 'p2p')),
              if (board?.carrier('lan') != null && net.lanOn) Choice('By the local network only', Lucide.wifi, () => test(p, only: 'lan')),
              if (board?.carrier('sms') != null) Choice('By SMS only (one text on your plan)', Lucide.messageSquare, () => test(p, only: 'sms')),
            ]),
          ),
      ],
    ),
    PaneSection(
      title: 'Invite',
      footer: const Tr('Once they have the app and you text each other, it offers to turn encryption on between you. From then they are someone the routes reach.'),
      children: [
        SettingRow(
          key: const ValueKey('routes-invite'),
          icon: icon(Lucide.userPlus),
          label: 'Invite someone by text',
          hint: const Tr('Opens a new chat with an invitation written. Choose who, change the words if you like, and send it as any text.'),
          onPress: () {
            // In the app's frame a new chat opens in the pane, the invitation already in its message field.
            final shell = AppShell.maybeOf(context);
            if (shell != null) {
              shell.compose(body: inviteText);
            } else {
              push<void>(context, (_) => const ComposeScreen(body: inviteText));
            }
          },
        ),
      ],
    ),
    if (net.id != null)
      PaneSection(
        title: 'This phone',
        footer: const Tr('A name made from this phone\'s encryption key. A relay server and the other phones know this phone by it, and learn no number or name from it.'),
        children: [
          SettingRow(icon: icon(Lucide.keyRound), label: '${net.id!.substring(0, 8)} ${net.id!.substring(8, 16)}'),
        ],
      ),
  ];
}

/// Settings › Routes › Lately: which route each conversation is on (GMFB-24), and what the routes last did.
List<Widget> routesLatelyPage(BuildContext context, SettingsModel m) {
  final net = Net.instance;
  final board = net.board;
  Widget icon(LucideIcon i) => AppIcon(i, size: 18);
  return [
    PaneSection(
      footer: const Tr('The ways this phone reaches another, tried from the top. One that fails or gets no answer gives way to the next.'),
      children: [
        if (net.recent.isEmpty) SettingRow(key: const ValueKey('lately-none'), icon: icon(Lucide.clock), label: 'Nothing sent lately'),
        for (final e in net.recent.take(8))
            SettingRow(
              icon: icon(Lucide.clock),
              label: e.words,
            hint: Text('${e.via == null ? '' : '${board?.carrier(e.via!)?.name ?? e.via} · '}${_ago(e.at)}'),
          ),
      ],
    ),
    // What the switchboard saw, this run and the week before it.
    if (board != null && board.used.isNotEmpty) routesUsedSection(context, board.used, nameOf: _usedName, groups: Groups.instance.all),
  ];
}

/// The summary over Settings › Routes' switches: how the routes stand as a whole, how many are ready, a mark for each,
/// lit while it is ready, and the routes' own switch, as a VPN app's is.
class RoutesSummary extends StatelessWidget implements PaneFindable {
  const RoutesSummary({super.key});

  @override
  List<(String, String)> get findable => [('Reach other phones with the app directly'.t, 'For calls, and for what a text cannot carry.'.t)];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Net.instance,
      builder: (context, _) {
        final net = Net.instance;
        final marks = routeMarks(net: net);
        final ready = marks.where((r) => r.state == RouteMarkState.ready).length;
        final title = routesStateWords(net: net);
        final count = '{n} of {total} routes ready'.tf({'n': ready, 'total': marks.length});
        final whole = net.on && marks.isNotEmpty && ready > 0;
        final hue = settingsHue(t);
        final side = t.lenOf('3.25rem');
        return SettingsFindableMark(
          name: routesOnLabel.t,
          child: DecoratedBox(
              key: const ValueKey('routes-summary'),
              decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(t.radius('lg'))),
              // Uplink's relays on the world (Matt, 2026-12-06: "show the relay map over a SVG of the world map and show
              // it on the main routes page at the top"): the relay in use ringed and its links, the relay server's page
              // having the whole web. Behind the summary's end where the card is wide (a computer), where the words
              // leave the room; under them on a phone, whose card is too narrow to have them over it. Not in a browser,
              // which can't ask the relays.
              child: LayoutBuilder(builder: (context, box) {
                final wide = box.maxWidth >= 560;
                const map = RelayWeb.behind(key: ValueKey('routes-relay-map'));
                final summary = Padding(
                padding: EdgeInsets.all(t.space(4)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    Expanded(
                      child: Semantics(
                        container: true,
                        label: marks.isEmpty ? title.t : '${title.t}. $count',
                        child: ExcludeSemantics(
                          child: Row(children: [
                    Container(
                      width: side,
                      height: side,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: settingsHueWash(t),
                        border: Border.all(color: hue.withValues(alpha: whole ? 0.9 : 0.35), width: t.lenOf('0.15rem')),
                      ),
                      alignment: Alignment.center,
                      child: AppIcon(Lucide.network, size: side * 0.48, color: whole ? hue : t.color('app-ink-3')),
                    ),
                    SizedBox(width: t.space(3)),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(title.t, key: const ValueKey('routes-state'), style: pageText(t, t.fontSize('xl'), weight: 'semibold', color: t.color('app-ink'))),
                        if (marks.isNotEmpty) ...[
                          SizedBox(height: t.lenOf('0.15rem')),
                          Text(count, key: const ValueKey('routes-count'), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
                        ],
                      ]),
                    ),
                          ]),
                        ),
                      ),
                    ),
                    SizedBox(width: t.space(2)),
                    GlacierSwitch(key: const ValueKey('routes-on'), checked: net.on, onCheckedChange: net.setOn, ariaLabel: routesOnLabel),
                  ]),
                  if (marks.isNotEmpty) ...[
                    SizedBox(height: t.space(3)),
                    ExcludeSemantics(child: Wrap(spacing: t.space(2), runSpacing: t.space(2), children: [for (final r in marks) _RouteMarkChip(r)])),
                  ],
                  SizedBox(height: t.space(2)),
                  Text(routesOnLabel.t, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
                  if (!kIsWeb && !wide) ...[SizedBox(height: t.space(3)), const IgnorePointer(child: SizedBox(height: 112, child: map))],
                ]),
              );
                if (kIsWeb || !wide) return summary;
                return Stack(children: [
                  Positioned.fill(child: Padding(padding: EdgeInsets.all(t.space(2)), child: const IgnorePointer(child: map))),
                  summary,
                ]);
              }),
          ),
        );
      },
    );
  }
}

/// One route's mark in the summary: its icon and name, in the section's hue while ready, the warning colour on its
/// way, the danger colour where it isn't working, faint while off.
class _RouteMarkChip extends StatelessWidget {
  const _RouteMarkChip(this.r);
  final RouteMark r;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final lit = r.state == RouteMarkState.ready;
    final ink = switch (r.state) {
      RouteMarkState.ready => settingsHue(t),
      RouteMarkState.coming => t.warn,
      RouteMarkState.trouble => t.danger,
      RouteMarkState.off => t.color('app-ink-3'),
    };
    return Container(
      key: ValueKey('routes-mark-${r.id}'),
      padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1)),
      decoration: BoxDecoration(color: lit ? settingsHueWash(t) : t.color('app-paper-3'), borderRadius: BorderRadius.circular(t.radius('full'))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        r.state == RouteMarkState.coming ? const GhostSpinner(size: 14) : AppIcon(_routeIcon(r.id), size: 14, color: ink),
        SizedBox(width: t.space(1)),
        Text(r.label.t, style: pageText(t, t.fontSize('sm'), weight: 'medium', color: r.state == RouteMarkState.off ? t.color('app-ink-3') : t.color('app-ink'))),
      ]),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// A friend's name as Settings says it: their name or username as friends by username keep it, else as the routes know
/// them.
String _friendName(String id) {
  final b = Buddies.instance.byId(id);
  if (b != null) return b.shown;
  final p = Net.instance.byId(id);
  return p?.name ?? p?.address ?? '';
}

/// What a relay of one's own does and doesn't reach, in Settings › Routes (GMFB-25; docs/SELF_HOSTING.md). Since
/// relays talk to each other (docs/OPEN_NETWORK.md, section 4; Matt, 2026-11-22), friends cross relays; the rest is
/// still each relay's own.
const relayLimitsWords =
    'Relays can pass messages to each other. Add a friend on another relay as @name@their.relay, and what you write to each other goes through your relay to theirs, where both relays allow it. Everything else is still kept on each relay apart: usernames, your account backup, circles, spaces, calls, who is online and invite words reach only people using the same relay. Texts (SMS) still reach anyone. The Marketplace always comes from satellite.im. How to run one: satellite.im/docs/routes.';

/// What moving away from the relay at [from] cuts off, said before the move (found in the review, 2026-11-23): friends
/// who stay on it reach this account only where the two relays pass messages to each other.
String movingWords(String from) {
  final u = Uri.tryParse(from);
  final host = u == null || u.host.isEmpty ? 'the relay you use now' : u.host;
  return 'Friends who stay on $host reach you there only where it and the new relay pass messages to each other. Circles, spaces, calls and your account stay on the relay they were made on.';
}

/// Whether the relay in use passes messages to other relays, as a row's label and the line under it: by what the
/// relay said of itself in its hello ([relay]; null where it says nothing of itself, as a relay with that switched
/// off says nothing, and one from before relays talked).
(String, String) relayTalksWords(HubRelay? relay) => relay == null
    ? ('Doesn\'t pass messages to other relays', 'It has that switched off, or is from before relays talked to each other. You reach only people who use it.')
    : relay.fed
        ? ('Passes messages to other relays', 'A friend on another relay, added as @name@their.relay, is reached through this one.')
        : ('Doesn\'t pass messages to other relays', 'Whoever runs it hasn\'t switched that on. You reach only people who use this relay.');

/// The relay in use, in a line: as [relayInUseWords] names it, but one on a network that said it runs in someone's app
/// is not "your own".
String relayInUseLabel(Net net) {
  final official = officialRelayAt(net.hubUrl);
  if (official != null && !official.home) return officialRelayWords(official);
  final words = relayInUseWords(net.hubUrl);
  final hub = net.hub;
  if (hub == null || !hub.hosted || !words.startsWith('Your own relay: ')) return words;
  return 'A relay in someone\'s app: ${words.substring('Your own relay: '.length)}';
}

/// How the relay's route stands, in a few words.
String _hubLine(Net net) {
  final hub = net.hub;
  if (hub == null) return 'not set up';
  if (net.board?.off.contains('hub') ?? false) return 'switched off above';
  return switch (hub.state.value) {
    CarrierState.up => 'connected',
    CarrierState.connecting => 'connecting…',
    CarrierState.down => hub.problem ?? 'not reachable now',
    CarrierState.off => 'connects when something needs it',
  };
}

/// Another relay's address, typed, checked and only then used (GMFB-25): an Uplink relay has to answer at it
/// ([Net.useRelay]), and the person is told what moving there means before anything changes.
class RelayAddressField extends StatefulWidget {
  const RelayAddressField({super.key, required this.net, this.connect});
  final Net net;

  /// A test's stand-in for dialling the relay.
  final HubDial? connect;

  @override
  State<RelayAddressField> createState() => _RelayAddressFieldState();
}

class _RelayAddressFieldState extends State<RelayAddressField> {
  late final _address = TextEditingController(text: _inUse);
  bool _checking = false;
  String? _problem;

  /// The address the field shows for the relay in use: empty for ours.
  String get _inUse => widget.net.onDefaultHub ? '' : widget.net.hubUrl;
  late String _shown = _inUse;

  @override
  void initState() {
    super.initState();
    widget.net.addListener(_moved);
  }

  /// The relay changed elsewhere (Go back to Uplink's relay): the field follows, unless something else was
  /// typed in it meanwhile.
  void _moved() {
    final now = _inUse;
    if (now == _shown) return;
    if (_address.text.trim() == _shown) _address.text = now;
    _shown = now;
  }

  @override
  void dispose() {
    widget.net.removeListener(_moved);
    _address.dispose();
    super.dispose();
  }

  /// Checks the address typed and moves to it ([Net.useRelay]), asking what moving there means once it has answered
  /// ([decideRelay]). A problem is shown under the field; declining changes nothing.
  Future<void> _use() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _problem = null;
    });
    final r = await widget.net.useRelay(_address.text, connect: widget.connect, decide: (url, check) => decideRelay(context, url, check));
    if (!mounted) return;
    setState(() {
      _checking = false;
      _problem = r.problem;
    });
    if (r.problem != null || r.declined) return;
    _address.text = _shown = _inUse;
    toast(context, widget.net.onDefaultHub ? 'Using Uplink\'s relay' : 'Using ${relayInUseWords(widget.net.hubUrl)}');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      GlacierInput(
        key: const ValueKey('relay-address'),
        controller: _address,
        placeholder: 'relay.example.com'.t,
        ariaLabel: 'Another relay server\'s address',
        inputMode: TextInputType.url,
        size: GlacierFieldSize.md,
        onSubmitted: (_) => _use(),
      ),
      if (_problem != null)
        Padding(
          padding: EdgeInsets.only(top: t.space(2)),
          child: Text(_problem!, key: const ValueKey('relay-problem'), style: pageText(t, t.fontSize('sm'), color: t.color('app-danger'))),
        ),
      SizedBox(height: t.space(2)),
      SettingRow(
        key: const ValueKey('relay-check-and-use'),
        icon: _checking ? const GhostSpinner(size: 18) : const AppIcon(Lucide.check, size: 18),
        label: _checking ? 'Checking it answers…' : 'Check it and use it',
        hint: const Tr('Nothing changes unless an Uplink relay answers there.'),
        onPress: _checking ? null : _use,
      ),
    ]);
  }
}

/// A pass phrase for the relay in use, which asked for one (lib/relay_host): given, the relay is asked again with it.
class RelayPassBox extends StatefulWidget {
  const RelayPassBox({super.key, required this.net});
  final Net net;

  @override
  State<RelayPassBox> createState() => _RelayPassBoxState();
}

class _RelayPassBoxState extends State<RelayPassBox> {
  final _pass = TextEditingController();

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  Future<void> _try() async {
    final p = _pass.text.trim();
    if (p.isEmpty) return;
    await widget.net.setRelayPass(p);
    _pass.clear();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final wrong = widget.net.hub?.passRefused == 'wrong', busy = widget.net.hub?.passRefused == 'busy';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text(
        busy ? 'Too many wrong pass phrases were given to this relay lately. It is asked again in a while.' : wrong ? 'The pass phrase given isn\'t this relay\'s.' : 'This relay asks for a pass phrase: whoever runs it can give it to you.',
        key: const ValueKey('relay-pass-why'),
        style: pageText(t, t.fontSize('sm'), color: t.color(wrong || busy ? 'app-danger' : 'app-ink-2')),
      ),
      SizedBox(height: t.space(2)),
      GlacierInput(key: const ValueKey('relay-pass-field'), controller: _pass, type: GlacierInputType.password, placeholder: 'Its pass phrase'.t, ariaLabel: 'The relay\'s pass phrase', autoCorrect: false, size: GlacierFieldSize.md, onSubmitted: (_) => _try()),
      SizedBox(height: t.space(2)),
      SettingRow(key: const ValueKey('relay-pass-try'), icon: const AppIcon(Lucide.keyRound, size: 18), label: 'Use this pass phrase', onPress: _try),
    ]);
  }
}

/// Where the LoRa route's Meshtastic board is (Net.loraBoard): an address on the network, a computer's serial port, or
/// `usb` for one plugged into this phone, with the ports and boards found here now to pick from. Empty, no LoRa route.
class LoraBoardBox extends StatefulWidget {
  const LoraBoardBox({super.key, required this.net});
  final Net net;

  @override
  State<LoraBoardBox> createState() => _LoraBoardBoxState();
}

class _LoraBoardBoxState extends State<LoraBoardBox> {
  late final _where = TextEditingController(text: widget.net.loraBoard);
  List<String> _found = const [];
  bool _refused = false;
  static const _examples = '192.168.1.20 · /dev/cu.usbserial-0001 · usb';

  @override
  void initState() {
    super.initState();
    boardPlaces().then((found) {
      if (mounted) setState(() => _found = found);
    });
  }

  @override
  void dispose() {
    _where.dispose();
    super.dispose();
  }

  Future<void> _use() async {
    final ok = await widget.net.setLoraBoard(_where.text);
    if (!mounted) return;
    setState(() => _refused = !ok);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final now = widget.net.loraBoard;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      SettingRow(
        icon: const AppIcon(Lucide.network, size: 18),
        label: 'LoRa board',
        hint: Text(now.isEmpty ? 'None. Name where your Meshtastic board is to send by radio when nothing else reaches.'.t : now),
      ),
      // Who is on the mesh: friends heard from since the route came up, each with the board they're on.
      for (final p in widget.net.loraFriends)
        SettingRow(
          key: ValueKey('lora-friend-${p.id}'),
          icon: const AppIcon(Lucide.users, size: 18),
          label: p.name ?? p.id.substring(0, 6),
          hint: Text(LoraCarrier.nodeName(widget.net.lora?.nodeOf(p.id) ?? 0)),
        ),
      for (final place in _found)
        if (place != now)
          SettingRow(key: ValueKey('lora-found-$place'), icon: const AppIcon(Lucide.usb, size: 18), label: place, onPress: () => setState(() => _where.text = place)),
      GlacierInput(key: const ValueKey('lora-board-field'), controller: _where, placeholder: _examples, ariaLabel: 'LoRa board', autoCorrect: false, size: GlacierFieldSize.md, onSubmitted: (_) => _use()),
      if (_refused)
        Padding(
          padding: EdgeInsets.only(top: t.space(2)),
          child: Text('This device can\'t reach a board there.'.t, key: const ValueKey('lora-board-refused'), style: pageText(t, t.fontSize('sm'), color: t.color('app-danger'))),
        ),
      SizedBox(height: t.space(2)),
      SettingRow(key: const ValueKey('lora-board-use'), icon: const AppIcon(Lucide.check, size: 18), label: 'Use this board', onPress: _use),
    ]);
  }
}

/// Settings › Routes › Relay server while on a circle's relays (docs/CIRCLE_RELAYS.md, section 6): "On Book club's
/// relays", and plainly what doesn't work until Uplink's relays answer again. Nothing while on Uplink's.
class CircleRelaysSection extends StatelessWidget {
  const CircleRelaysSection({super.key, this.fallback});

  /// The app's own where null.
  final CircleFallback? fallback;

  @override
  Widget build(BuildContext context) {
    final f = fallback ?? CircleFallback.instance;
    return ListenableBuilder(
      listenable: f,
      builder: (context, _) {
        final on = f.on;
        if (on == null) return const SizedBox.shrink();
        return PaneSection(children: [
          SettingRow(
            key: const ValueKey('relay-circle-fallback'),
            icon: AppIcon(Lucide.users, size: 18, color: context.tokens.warn),
            label: onCircleRelaysWords(on),
            hint: Text(circleRelaysLimits()),
          ),
        ]);
      },
    );
  }
}
