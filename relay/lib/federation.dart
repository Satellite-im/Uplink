import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'circle_link.dart';
import 'circle_relays.dart';
import 'fed_dial.dart';
import 'handles.dart';
import 'home_record.dart';
import 'hop_link.dart';
import 'hub.dart';
import 'manage_link.dart';
import 'moves.dart';
import 'p256.dart';
import 'public_relays.dart';
import 'rewards.dart';
import 'sha256.dart';

/// Whether this relay links with other relays: its keeper's choice (`GHOST_FED`).
enum FedMode {
  /// With none: it is an island, as every relay was before. Nothing is dialled, no link is taken, no packet passed on,
  /// no key made, no record kept: the hub is exactly the one it was before any of it.
  off,

  /// With any relay that proves its key, but those blocked.
  open,

  /// Only with the relays its keeper listed (`GHOST_FED_ALLOW`).
  list,
}

/// What federation reads from the server's environment (bin/relay.dart); every one has a default, and the default is
/// off.
class FedConfig {
  const FedConfig({this.mode = FedMode.off, this.allow = const {}, this.block = const {}, this.publicHub = '', this.via = '', this.packetsAMinute = 1200, this.bytesADay = 512 << 20, this.lookupsAnHour = 600, this.ports = const {}, this.plain = false, this.standingOpen = false, this.standing = const {}, this.keep = const [], this.dirVia = '', this.dirFor = const [], this.roomHome = '', this.circles = false, this.circleLimits = const CircleLimits(), this.grantsFile = '', this.public = const PublicConfig(), this.problems = const []});

  /// Reads `GHOST_FED`, the other `GHOST_FED_*` settings and `GHOST_PUBLIC_HUB` from [env]. Nothing typed wrong stops
  /// the relay: it is read as its default or passed over, and said in [problems].
  factory FedConfig.fromEnvironment(Map<String, String> env) {
    final problems = <String>[];
    String said(String name) => (env[name] ?? '').trim();
    final mode = switch (said('GHOST_FED').toLowerCase()) {
      'open' => FedMode.open,
      'list' => FedMode.list,
      '' || 'off' => FedMode.off,
      _ => () {
          problems.add('GHOST_FED is off, open or list: read as off');
          return FedMode.off;
        }(),
    };
    Set<String> names(String name) {
      final out = <String>{};
      for (final part in said(name).toLowerCase().split(',').map((p) => p.trim()).where((p) => p.isNotEmpty)) {
        if (_relayName.hasMatch(part) || _hostAndPort.hasMatch(part)) {
          out.add(part);
        } else {
          problems.add('$name: "$part" is neither a host nor a relay\'s name, and is passed over');
        }
      }
      return out;
    }

    String hub(String name) {
      final typed = said(name);
      if (typed.isEmpty) return '';
      final url = canonicalHub(typed);
      if (url == null || !url.endsWith('/hub')) {
        problems.add('$name is a hub\'s address, like wss://relay.example.com/hub: passed over');
        return '';
      }
      return url;
    }

    int number(String name, int fallback, int most) {
      final typed = said(name);
      if (typed.isEmpty) return fallback;
      final n = RegExp(r'^[0-9]{1,15}$').hasMatch(typed) ? int.parse(typed) : -1;
      if (n < 1) {
        problems.add('$name is a whole number above nothing: its default is used');
        return fallback;
      }
      return n > most ? most : n;
    }

    final ports = <int>{};
    for (final part in said('GHOST_FED_PORTS').split(',').map((p) => p.trim()).where((p) => p.isNotEmpty)) {
      final n = RegExp(r'^[0-9]{1,5}$').hasMatch(part) ? int.parse(part) : 0;
      if (n >= 1 && n <= 65535) {
        ports.add(n);
      } else {
        problems.add('GHOST_FED_PORTS: "$part" is not a port, and is passed over');
      }
    }
    // Standing links (a relay with no address that stays linked, and has its people's packets passed on by this one):
    // off unless the keeper says `open`, or names the relays that may.
    final standingSaid = said('GHOST_FED_STANDING').toLowerCase();
    final standing = <String>{};
    var standingOpen = false;
    if (standingSaid == 'open') {
      standingOpen = true;
    } else if (standingSaid.isNotEmpty && standingSaid != 'off') {
      for (final part in standingSaid.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty)) {
        if (_relayName.hasMatch(part)) {
          standing.add(part);
        } else {
          problems.add('GHOST_FED_STANDING: "$part" is not a relay\'s name (32 hex), and is passed over');
        }
      }
    }
    // Relays kept linked all the time (Matt, 2026-12-05: "all relays should talk to each other"): hubs' addresses or
    // hosts, commas between, each dialled as this relay starts and again whenever its link is down, never let go for
    // being idle, and pinged, so /mesh says how far each is.
    final keep = <String>[];
    for (final part in said('GHOST_FED_KEEP').split(',').map((p) => p.trim()).where((p) => p.isNotEmpty)) {
      final url = canonicalHub(part.contains('://') ? part : 'wss://$part/hub');
      if (url != null && url.endsWith('/hub')) {
        if (!keep.contains(url)) keep.add(url);
      } else {
        problems.add('GHOST_FED_KEEP: "$part" is not a hub\'s address or a host, and is passed over');
      }
    }
    // The one username directory (see [dirVia]).
    final dirFor = <String>[];
    for (final part in said('GHOST_DIR_FOR').split(',').map((p) => p.trim()).where((p) => p.isNotEmpty)) {
      final url = canonicalHub(part.contains('://') ? part : 'wss://$part/hub');
      if (url != null && url.endsWith('/hub')) {
        if (!dirFor.contains(url)) dirFor.add(url);
      } else {
        problems.add('GHOST_DIR_FOR: "$part" is not a hub\'s address or a host, and is passed over');
      }
    }
    var dirVia = '';
    final via = said('GHOST_DIR_VIA');
    if (via.isNotEmpty) {
      final url = canonicalHub(via.contains('://') ? via : 'wss://$via/hub');
      if (url != null && url.endsWith('/hub')) {
        dirVia = url;
      } else {
        problems.add('GHOST_DIR_VIA: "$via" is not a hub\'s address or a host, and is passed over');
      }
    }
    // Where this relay's people's rooms are (see [roomHome]): one of the relays kept linked, or none.
    var roomHome = '';
    final home = said('GHOST_ROOM_HOME');
    if (home.isNotEmpty) {
      final url = canonicalHub(home.contains('://') ? home : 'wss://$home/hub');
      if (url == null || !url.endsWith('/hub')) {
        problems.add('GHOST_ROOM_HOME: "$home" is not a hub\'s address or a host, and is passed over');
      } else if (!keep.contains(url)) {
        problems.add('GHOST_ROOM_HOME: $url is not one of the relays in GHOST_FED_KEEP, and is passed over');
      } else {
        roomHome = url;
      }
    }
    // Circle relays (docs/CIRCLE_RELAYS.md in the app, section 3): GHOST_FED_CIRCLES=on lets a relay with no address
    // stay while it shows a good grant from one of its circles, so many for one circle and in all. Off unless set.
    final circlesSaid = said('GHOST_FED_CIRCLES').toLowerCase();
    if (circlesSaid.isNotEmpty && circlesSaid != 'on' && circlesSaid != 'off') problems.add('GHOST_FED_CIRCLES is on or off: read as off');
    const c = CircleLimits();
    final circleLimits = CircleLimits(each: number('GHOST_FED_CIRCLES_EACH', c.each, 1000), all: number('GHOST_FED_CIRCLES_ALL', c.all, 100000));
    return FedConfig(
      mode: mode,
      allow: names('GHOST_FED_ALLOW'),
      block: names('GHOST_FED_BLOCK'),
      publicHub: hub('GHOST_PUBLIC_HUB'),
      via: hub('GHOST_FED_VIA'),
      packetsAMinute: number('GHOST_FED_PACKETS_A_MINUTE', 1200, 1000000),
      // (2^40, written out: a shift keeps 32 bits where an integer is a browser's number.)
      bytesADay: number('GHOST_FED_BYTES_A_DAY', 512 << 20, 1099511627776),
      lookupsAnHour: number('GHOST_FED_LOOKUPS_AN_HOUR', 600, 1000000),
      ports: ports,
      plain: said('GHOST_FED_PLAIN') == '1',
      standingOpen: standingOpen,
      standing: standing,
      keep: keep,
      dirVia: dirVia,
      dirFor: dirFor,
      roomHome: roomHome,
      circles: circlesSaid == 'on',
      circleLimits: circleLimits,
      // A circle relay's own grants (the keeper's app writes them): shown to the relays it stays linked to.
      grantsFile: said('GHOST_FED_GRANTS'),
      public: PublicConfig.fromEnvironment(env, problems),
      problems: problems,
    );
  }

  /// A relay's name (32 hex digits), and a host with or without its port, as the keeper's lists and `whois` take them.
  static final _relayName = RegExp(r'^[0-9a-f]{32}$');
  static final _hostAndPort = RegExp(r'^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)*(:[0-9]{1,5})?$');

  /// Whether it links at all, and with whom (`GHOST_FED`).
  final FedMode mode;

  /// With [FedMode.list], the only relays linked with: each a host (`relay.example.com`, or with its port) or a
  /// relay's name (32 hex digits). With [FedMode.open] it changes nothing.
  final Set<String> allow;

  /// Never linked with, whatever the mode: hosts or relays' names.
  final Set<String> block;

  /// This relay's own hub address as the world reaches it (`GHOST_PUBLIC_HUB`), as [canonicalHub] writes it. Empty,
  /// it claims none: it can dial out, and takes no other relay's hello (one dialled by another relay is dialled at
  /// this address, and says so in what it signs).
  final String publicHub;

  /// The public relay this one stays linked to (`GHOST_FED_VIA`): for a relay with no address of its own, as one
  /// hosted from an app is. Its people are reached through that link, and reach everyone else through it.
  final String via;

  /// What one linked relay may send here: packets a minute, bytes a day, and how many names it may ask after an hour.
  /// One relay is one address this relay has checked; every relay with no address shares one allowance.
  final int packetsAMinute;
  final int bytesADay;
  final int lookupsAnHour;

  /// Ports dialled besides 443, and whether `ws://` is (fed_dial.dart).
  final Set<int> ports;
  final bool plain;

  /// Which relays with no address may stay linked to this one and have their people's packets passed on to other
  /// relays under this one's name (`GHOST_FED_STANDING`): any where [standingOpen], else those named. Off by default:
  /// it is for relays hosted from the app, and switched on deliberately.
  final bool standingOpen;
  final Set<String> standing;

  /// The relays this one stays linked to all the time (`GHOST_FED_KEEP`), by their hubs' addresses: dialled whenever
  /// the link is down, never closed for being idle, and pinged ([Federation.mesh]). This relay's own address among
  /// them is passed over.
  final List<String> keep;

  /// One username directory for Uplink's official relays (docs/USERNAME_DIRECTORY.md in the app; Matt, 2026-12-06:
  /// "All official relays should work together in a mesh so usernames are not suffixed"). [dirVia]
  /// (`GHOST_DIR_VIA`), a hub's address: the relay that holds this one's usernames; `claim`, `release`, `name` and
  /// `whois` are passed on to it over the link this one keeps with it, and its answers passed back. [dirFor]
  /// (`GHOST_DIR_FOR`): the relays whose people's usernames this one holds, by their hubs' addresses; only these may
  /// pass them on. Both empty: this relay keeps its own usernames, as every relay did before.
  final String dirVia;
  final List<String> dirFor;

  /// The relay whose hub holds this relay's people's rooms (`GHOST_ROOM_HOME`, a host or hub address; '' for none): a
  /// circle, a space and a voice room are rooms on one relay, so Uplink's relays keep them all on one (Matt, 2026-12-06:
  /// circles showed everyone offline to someone on another of Uplink's relays). Only a relay this one keeps linked
  /// ([keep]) can be it, and that relay serves them only for the relays it keeps linked itself.
  final String roomHome;

  /// Whether circle relays may stay linked to this one while they show a good grant (`GHOST_FED_CIRCLES=on`), and how
  /// many ([circleLimits]: `GHOST_FED_CIRCLES_EACH` for one circle, `GHOST_FED_CIRCLES_ALL` for all). Off by default.
  final bool circles;
  final CircleLimits circleLimits;

  /// On a circle relay: the file of its grants (`GHOST_FED_GRANTS`), shown to the relays it stays linked to ([via] and
  /// [keep]). Empty for any other relay.
  final String grantsFile;

  /// Public relays (public_relays.dart): on an official relay, whether relays may share with everyone through it
  /// (`GHOST_FED_PUBLIC`); on a relay hosted from an app, whether it shares (`GHOST_FED_SHARE_PUBLIC`). Off by default.
  final PublicConfig public;

  /// What in the environment could not be read, in words, for the keeper to see as the relay starts.
  final List<String> problems;
}

/// Dials the hub at [url], which has passed [DialGuard.shape]: the default looks the name up, checks every answer and
/// connects to an address that passed ([DialGuard.dial]); a test hands back a connection held in memory. Whether a
/// dial may be made at all this minute is asked of the guard first ([DialGuard.take]).
typedef FedDial = Future<HubSocket> Function(Uri url);

/// A link another relay opened, as the hub hands it what that relay says ([Federation.incoming]).
abstract class FedEnd {
  /// Something that relay said on the link: a text frame or a binary one.
  void heard(Object? data);

  /// Its connection closed.
  void gone();
}

/// Relays that talk to each other (docs/OPEN_NETWORK.md, section 4; Matt, 2026-11-22: "I'd like the relays to be able
/// to talk to each other"): two people whose apps use different relays can be friends and talk, each through their
/// own relay, and the relays pass their sealed packets to each other.
///
/// - **Off does nothing.** With [FedMode.off] (the default) no key is made or read, no record kept or answered, and
///   the hub says and does exactly what it did before any of this (bin/relay.dart makes none at all).
/// - **A key of its own.** `relay-key.json` in the data folder, made on first start (in memory where there is no
///   folder). The relay's name is made from it as an install's is ([Hub.nameOf]), and the hub's hello to anything that
///   connects says so (`"relay": {"id", "key"}`, [card]).
/// - **Home records** ([HomeRecord], [HomeBook]). The one thing believed about where someone lives: their own
///   signature, good for thirty days. An app gives its own as it signs in and its friends' so this relay can route
///   to them (`{"dir":"home","rec":…}`), and may ask for its own back (`{"dir":"home?"}`); nobody is told anyone
///   else's but over a link, or with the username they chose to be found by.
/// - **Links.** One relay dials another's hub and, in place of an app's hello, says who it is ([dialBytes],
///   [answerBytes]): both prove their keys, each over a number the other made up, over **both** names, and over the
///   address that was dialled, which the answerer takes only where it is its own ([FedConfig.publicHub]); so what one
///   signs for this link is no use on another, nor passed on word for word by a relay in the middle. A relay that
///   claims an address is believed once this relay has dialled that address itself and seen the same key there
///   ([_keyAt], remembered for an hour). What is for an address goes only over a link this relay dialled there itself
///   ([_linkFor]). Whether it links at all is [FedConfig.mode], off unless its keeper says otherwise. A link is opened
///   when first needed, kept while used, closed after [idleFor], tried again with [backoff]; [maxLinks] at most.
/// - **Passing packets on** ([pass]). A packet from someone whose record this relay holds, for someone not connected
///   here whose record names another relay, goes over a link (`[5]`), and its sender is told it was taken. With that
///   relay unreachable it waits here ([queuePackets], [queueBytes], [queueFor]; for an address never once linked with,
///   a minute or two) and the sender is told it is kept.
/// - **A relay speaks only for its own people** ([_speaksFor]): what a relay passes on as from someone is taken only
///   where that someone's record names that relay. Refused for want of a record (`nak` `home`), the sender gives the
///   record and tries once more.
/// - **One hop.** What another relay passed here is handed to someone here or kept for them (only someone who has
///   signed in here), never passed to a third relay. The one exception is `via`, and only where this relay's keeper
///   lets relays stay ([FedConfig.standing]): a relay with no address of its own (hosted from an app) dials a public
///   relay and stays linked; its people's records say `ghost-relay://<its name>?…&via=<that relay>`, they are reached
///   over the standing link, and another relay reaches them by sending that relay a `[6]` naming the hosted one.
/// - **Names** ([_whoisFromApp]). `@maya@relay.example` is asked of that relay over a link.
/// - **Limits.** Everything someone else can grow is counted and capped, and every shared allowance is held so no one
///   party can use it up: records ([HomeBook]) and their checks (the shape first, then the giver's own count, then
///   everyone's), hellos (checked before they are counted; relays at an address seen already apart from strangers),
///   dials (each kind its own), relays waited on ([maxPeers]; each install may make this one dial only so many new
///   ones), what waits (each sender and each recipient a mailbox's worth at most; [queuedBytes] in all), what each
///   install sends across relays, and per linked relay [FedConfig.packetsAMinute], [FedConfig.bytesADay],
///   [FedConfig.lookupsAnHour] and record checks (generous only for a relay at an address this relay has checked:
///   keys are free).
///
/// What it adds to what a relay can see: which of its people talk to people on which other relay. Still never what.
class Federation {
  Federation({
    this.dataDir,
    this.config = const FedConfig(),
    FedDial? dial,
    DialGuard? guard,
    DateTime Function()? now,
    Random? random,
    this.verbose = false,
    this.maxLinks = 64,
    this.maxPeers = 256,
    this.queuePackets = 2000,
    this.queueBytes = 16 << 20,
    this.queuedBytes = 32 << 20,
    this.checksAnHour = 600,
    this.checksASecond = 20,
    this.hellosAMinute = 30,
    this.recordsAMinute = 240,
    this.newRelaysAnHour = 8,
    HomeBook? homes,
    GrantCheck? grantCheck,
    WithdrawCheck? withdrawCheck,
    this.ownerOfRoom,
  })  : _now = now ?? DateTime.now,
        grantCheck = grantCheck ?? refuseGrants,
        withdrawCheck = withdrawCheck ?? refuseWithdraws,
        _random = random ?? Random.secure(),
        guard = guard ?? DialGuard(plain: config.plain, ports: config.ports, now: now),
        homes = homes ?? HomeBook(file: dataDir == null || config.mode == FedMode.off ? null : File('${dataDir.path}/homes.json'), now: now) {
    _dial = dial ?? this.guard.dial;
    hops = HopLinks(now: _now);
    // Off, nothing at all: no key is made or read, and no file is touched.
    if (!on) return;
    _loadKey();
    this.homes.load();
    if (config.grantsFile.isNotEmpty) _grantsFile = CircleGrantsFile(File(config.grantsFile))..reload(most: config.circleLimits.grantsEach);
  }

  /// On a relay with no address: requests from its paired devices, over the official relays (manage_link.dart). Its
  /// managers are `managers.json` in the data folder.
  late final ManageDoor manage = ManageDoor(managersFile: dataDir == null ? null : File('${dataDir!.path}/managers.json'), now: _now);

  /// On an official relay: requests passed to relays with no address and not answered yet, by their number.
  final Map<int, ({_Link link, void Function(Map<String, Object?>) tell, DateTime at})> _managing = {};
  int _manageSeq = 0;

  /// How long an app waits for a managed relay's answer, and how many wait at once.
  static const manageWithin = Duration(seconds: 15);
  static const manageMost = 256;

  /// How many of those one connection may have waiting, and how many may wait on one relay.
  static const manageEach = 8;
  static const manageEachRelay = 32;

  /// How many times a minute a circle relay may say its grants again on its link.
  static const grantsAMinute = 12;

  /// How a circle relay's grant is checked, and a withdraw of one (circle_link.dart): stage 2's verifier once it is
  /// wired in; until then every one is refused, so circles turned on link none.
  final GrantCheck grantCheck;
  final WithdrawCheck withdrawCheck;

  /// The hops carried over this relay's links (hop_link.dart).
  late final HopLinks hops;

  /// On a circle relay: a connection to its own hub, for a hop that reaches it over a link (bin/relay.dart dials its
  /// own port; the app's hosted relay its own door). None, and hops for it are refused.
  Future<HopPipe> Function()? hopHere;

  /// Where `relay-key.json` and `homes.json` are kept; null keeps the key in memory and nothing across restarts.
  final Directory? dataDir;
  final FedConfig config;
  final bool verbose;
  final DateTime Function() _now;
  final Random _random;

  /// What every address is held to before it is dialled, and the dials a minute of each kind (fed_dial.dart).
  final DialGuard guard;
  late final FedDial _dial;

  /// The home records held.
  final HomeBook homes;

  /// The most links open at once, to and from other relays together.
  final int maxLinks;

  /// The most other relays anything waits for at once.
  final int maxPeers;

  /// What waits here for one relay: so many packets, so many bytes, for so long (an address never once linked with,
  /// [neverLinkedFor]).
  final int queuePackets;
  final int queueBytes;
  static const queueFor = Duration(days: 7);

  /// What waits here for all of them together, in bytes: packets for relays not linked right now. A quarter of it at
  /// most is what other relays had this one keep (whether their relay is linked or not), so no other relay can use up
  /// the room this relay's own people's packets wait in. What is on its way over an open link is counted with it, held
  /// to twice this for everything together, so nothing that waits can stop what can go now. One sender, and one
  /// recipient, have [waitingFrames] and [waitingBytes] of it at most.
  final int queuedBytes;

  /// What one packet costs held here besides its bytes, counted with them: the packet's own object, its sender's and
  /// recipient's names, when it came, the answer it carries, its place in the queue. About 290 bytes for a packet of
  /// one byte, measured in the review (146 MB for 512,000, when each was counted as 65); counted with room to spare.
  static const perPacket = 384;

  /// What may wait here for one recipient on another relay, or from one sender: 200 packets or 1 MB, the hub's mailbox
  /// as it was before it grew to a month (Hub.mailboxFrames). What waits to cross goes in moments once linked, and the
  /// queue it waits in is everyone's: one recipient's month must not fill it.
  static const waitingFrames = 200;
  static const waitingBytes = 1 << 20;

  /// How many records one signed-in install may have checked in an hour (a check is several milliseconds of
  /// arithmetic), and how many this relay checks in any one second for everyone together. A linked relay at an address
  /// this relay has checked has ten times an install's; all the relays with none share one install's.
  final int checksAnHour;
  final int checksASecond;

  /// How many relays not yet seen at their address may say hello in a minute, together: each costs a look at that
  /// address. A relay whose address this relay has seen its key at has this many of its own.
  final int hellosAMinute;

  /// How many records one linked relay may give in a minute.
  final int recordsAMinute;

  /// How many relays an install may make this one dial for the first time in an hour: with a packet, or a name asked.
  final int newRelaysAnHour;

  /// A link nothing has crossed for this long is closed; it is opened again when next needed.
  static const idleFor = Duration(minutes: 10);

  /// How long a sender waits to hear what the other relay said before it is told its packet is kept.
  static const answerWithin = Duration(seconds: 4);

  /// How long a hello, a look at an address, or a name asked after may take.
  static const helloWithin = Duration(seconds: 10);
  static const whoisWithin = Duration(seconds: 8);

  /// A link whose relay has not answered a packet for this long is closed and made again.
  static const stuckAfter = Duration(seconds: 30);

  /// How long the key seen at an address is believed without looking again: a relay given a new key there is seen
  /// with it within the hour (sooner, where it dials this one: a key seen five minutes ago is looked at again).
  static const believedFor = Duration(hours: 1);

  /// An address never once linked with is tried this long (and four times) and then given up on, what waits for it
  /// told it can't be reached, and not dialled again for [deadFor].
  static const neverLinkedFor = Duration(minutes: 2);
  static const deadFor = Duration(minutes: 10);

  /// An address where a look at the key it shows came to nothing is not looked at again for this long.
  static const lookedNoFor = Duration(minutes: 10);

  /// How many packets are on a link at once waiting to be answered.
  static const window = 64;

  /// How many names may be waiting on one relay's answer.
  static const asksWaiting = 64;

  /// What a dialling relay signs: these words, the hub's number (32 bytes), its own name, the name of the relay it
  /// dialled (16 bytes each), the number it made up (32 bytes), whether it means to stay linked (a byte, 1 or 0), the
  /// address it dialled, and the address it claims (each a byte of its length, then it; empty for none).
  static const dialWords = 'ghost-fed-dial v2 ';

  /// What the relay dialled signs back: these words, the dialler's number, the dialler's name, its own, and the
  /// address it was dialled at (a byte of its length, then it).
  static const answerWords = 'ghost-fed v2 ';

  /// A packet one relay passes to another for someone there, and one for someone on a relay linked to it.
  static const toRelay = 5;
  static const toRelayVia = 6;

  /// A room's traffic kept on one relay ([FedConfig.roomHome]). From the relay someone is on to the rooms' relay:
  /// `[40][their connection's number here, 4][their name, 16][a byte of their device's length, then it][0 for words, 1
  /// for bytes][what their app said]`; that connection closed: `[42][its number, 4]`. Back, for that connection:
  /// `[41][its number, 4][0 or 1][what to say to it]`.
  static const roomOut = 40;
  static const roomBack = 41;
  static const roomGone = 42;

  /// The longest `[40]` or `[41]` a link takes: what the hub reads from an app (Hub.maxMessage), with the frame's own
  /// bytes before it and a margin.
  static const roomFrameMost = Hub.maxMessage + 1024;

  /// [text] as it is signed: a byte of its length, then its bytes (255 at most).
  static List<int> _sized(String text) {
    final bytes = utf8.encode(text);
    return [bytes.length.clamp(0, 255), ...bytes.take(255)];
  }

  /// The bytes a dialling relay signs ([dialWords]), and those the relay it dialled signs back ([answerWords]). Names
  /// are 32 hex digits; [nonce] and [c] are the 32-byte numbers the hub and the dialler made up.
  static List<int> dialBytes({required List<int> nonce, required String dialler, required String answerer, required List<int> c, required String dialled, required String url, bool stay = false}) =>
      [...utf8.encode(dialWords), ...nonce, ..._unhex(dialler), ..._unhex(answerer), ...c, stay ? 1 : 0, ..._sized(dialled), ..._sized(url)];

  static List<int> answerBytes({required List<int> c, required String dialler, required String answerer, required String dialled}) => [...utf8.encode(answerWords), ...c, ..._unhex(dialler), ..._unhex(answerer), ..._sized(dialled)];

  /// How long before a relay that could not be reached is tried again, after so many failures in a row: five seconds,
  /// then twice as long each time, ten minutes at most.
  static Duration backoff(int failures) => Duration(seconds: (5 * (1 << (failures - 1).clamp(0, 10))).clamp(5, 600));

  /// How long a relay that said this one is over its limit is left alone, after so many such answers in a row: 15
  /// seconds, then twice as long each time, an hour at most; then one packet goes alone, to see.
  static Duration pauseAfter(int limits) => Duration(seconds: (15 * (1 << (limits - 1).clamp(0, 8))).clamp(15, 3600));

  /// A relay that answered no is not asked again for this long.
  static const refusedFor = Duration(minutes: 10);

  /// Whether [text] is exactly [length] lowercase hex digits, and the bytes such text writes.
  static final _hexOnly = RegExp(r'^[0-9a-f]+$');
  static bool _hex(Object? text, int length) => text is String && text.length == length && _hexOnly.hasMatch(text);
  static List<int> _unhex(String text) => [for (var i = 0; i + 1 < text.length; i += 2) int.parse(text.substring(i, i + 2), radix: 16)];

  // --- who this relay is ---------------------------------------------------------------------------------------------

  /// This relay's private key (32 bytes): read from `relay-key.json`, or made and written there.
  late List<int> _scalar;

  /// This relay's public key (33 bytes) and its name. Made only where federation is on.
  late final List<int> key;
  late final String id;

  File? get _keyFile => dataDir == null ? null : File('${dataDir!.path}/relay-key.json');

  /// Thirty-two bytes that are a private key: above nothing, below the curve's order.
  List<int> _freshScalar() {
    while (true) {
      final bytes = [for (var i = 0; i < 32; i++) _random.nextInt(256)];
      final v = bytes.fold(BigInt.zero, (BigInt v, b) => (v << 8) | BigInt.from(b));
      if (v > BigInt.zero && v < P256.n) return bytes;
    }
  }

  /// Reads the key kept in `relay-key.json`, or makes one and writes it there; sets [key] and [id] from it.
  void _loadKey() {
    final file = _keyFile;
    List<int>? scalar;
    if (file != null && file.existsSync()) {
      try {
        final kept = (jsonDecode(file.readAsStringSync()) as Map)['scalar'];
        if (_hex(kept, 64)) {
          final v = BigInt.parse(kept as String, radix: 16);
          if (v > BigInt.zero && v < P256.n) scalar = _unhex(kept);
        }
      } catch (_) {}
      if (scalar == null) {
        // A key file that can't be read is put aside, not written over: the relay gets a new name, and says so.
        final aside = '${file.path}.broken-${_now().millisecondsSinceEpoch}';
        try {
          file.renameSync(aside);
        } catch (_) {}
        stderr.writeln('relay: relay-key.json could not be read; kept as ${aside.split('/').last}, and a new key made (this relay has a new name)');
      }
    }
    final made = scalar == null;
    _scalar = scalar ?? _freshScalar();
    key = P256.publicOf(_scalar);
    id = Hub.nameOf(key);
    if (made && file != null) {
      try {
        file.parent.createSync(recursive: true);
        writePrivately(file, jsonEncode({'v': 1, 'id': id, 'key': base64Encode(key), 'scalar': hexOf(_scalar)}));
      } catch (e) {
        stderr.writeln('relay: relay-key.json could not be written (${'$e'.split('\n').first}); this relay\'s key lasts until it stops');
      }
    }
  }

  /// Writes [text] to [file] so that only the relay's own user can read it (mode 600): the file is made empty, its mode
  /// set, and only then written. Nothing is changed for the rest of the process (inside the app, other threads' files
  /// are made as they always were). Where the mode can't be set it is written anyway and said loudly, for the keeper to
  /// set; on Windows a file has no such mode, and it is an ordinary file (docs/SELF_HOSTING.md says so).
  static void writePrivately(File file, String text) {
    final tmp = File('${file.path}.tmp');
    if (tmp.existsSync()) tmp.deleteSync();
    tmp.createSync();
    if (!Platform.isWindows && !onlyOwner(tmp.path)) {
      stderr.writeln('relay: WARNING: ${file.path} could not be made readable by this user alone (mode 600), and is written anyway: anyone who can read it can speak as this relay. Set its mode yourself (chmod 600).');
    }
    tmp.writeAsStringSync(text, flush: true);
    tmp.renameSync(file.path);
  }

  /// Makes [path] readable and writable by its owner alone (mode 600), with the C library's own chmod or else the
  /// program of that name; whether it is so now, by the file's own mode.
  static bool onlyOwner(String path) {
    bool done() {
      try {
        return FileStat.statSync(path).mode & 0x1ff == 0x180;
      } catch (_) {
        return false;
      }
    }

    try {
      final lib = ffi.DynamicLibrary.process();
      final malloc = lib.lookupFunction<ffi.Pointer<ffi.Uint8> Function(ffi.IntPtr), ffi.Pointer<ffi.Uint8> Function(int)>('malloc');
      final free = lib.lookupFunction<ffi.Void Function(ffi.Pointer<ffi.Uint8>), void Function(ffi.Pointer<ffi.Uint8>)>('free');
      final chmod = lib.lookupFunction<ffi.Int32 Function(ffi.Pointer<ffi.Uint8>, ffi.Uint32), int Function(ffi.Pointer<ffi.Uint8>, int)>('chmod');
      final bytes = utf8.encode(path);
      final p = malloc(bytes.length + 1);
      if (p.address != 0) {
        p.asTypedList(bytes.length + 1)
          ..setAll(0, bytes)
          ..[bytes.length] = 0;
        chmod(p, 0x180);
        free(p);
      }
    } catch (_) {}
    if (done()) return true;
    try {
      Process.runSync('chmod', ['600', path]);
    } catch (_) {}
    return done();
  }

  /// A signature of this relay's over [message], with a number of its own made for it and never used again.
  List<int> _sign(List<int> message) => P256.sign(_scalar, message, _freshScalar());

  /// What this relay's `GET /reward?c=…` signs to show it holds its own key (rewards.dart, [RewardCard]): the words
  /// `ghost-reward v2`, the asker's number [c], this relay's name and its keeper's id [to]. Only words of that shape are
  /// signed here, so nothing else this key signs can be made of it. Null where federation is off.
  List<int>? signReward(String c, String to) => !on ? null : _sign(utf8.encode(RewardCard.words(c, id, to)));

  /// What a hub's hello says to prove this relay holds the key its card names, for the connection with the hub's number
  /// [nonce], reached as [reachedAs] (the node id dialled over Direct, or the relay's name in memory): this relay's
  /// signature over the words `ghost-hub relay v1 `, the number and that ([reachedMessage]). An app dialling `ghost-relay://<name>?n=<node>` checks it
  /// against the key, the name and the node it dialled, so a node that copies another relay's public card is no
  /// better than a node that says nothing (found in the third review, 2026-11-23). Null where federation is off.
  List<int>? signReached(List<int> nonce, String reachedAs) => !on ? null : _sign(reachedMessage(nonce, reachedAs));

  /// What [signReached] signs.
  static List<int> reachedMessage(List<int> nonce, String reachedAs) => [...utf8.encode('ghost-hub relay v1 '), ...nonce, ...utf8.encode(reachedAs.toLowerCase())];

  /// Whether this relay links with others at all.
  bool get on => config.mode != FedMode.off;

  /// This relay has no address of its own and stays linked to a public one: everything not for its own people goes
  /// through that link.
  bool get _hosted => on && config.via.isNotEmpty && config.publicHub.isEmpty;

  /// What the hub's hello says of this relay: its name and key, its own address where it claims one, the relay it
  /// stays linked to where it does, and whether it talks to other relays (`fed`). Nothing where federation is off: the
  /// hello is the one it always was. A relay with no address of its own reaches others only through its link to via,
  /// so it says `fed` only while that link is up and via has said it may stay (found in the second review, 2026-11-23:
  /// it said so whatever via answered, and its people's apps said messages crossed to other relays when none could).
  Map<String, Object?>? get card => !on ? null : {'id': id, 'key': base64Encode(key), if (config.publicHub.isNotEmpty) 'url': config.publicHub, if (config.via.isNotEmpty) 'via': config.via, 'fed': !_hosted || (viaLink?.stays ?? false)};

  /// A line for the keeper's log, written only where the relay was started verbose.
  void _say(String what) {
    // Never an address of a person's, never a whole name.
    if (verbose) stdout.writeln('${_now().toIso8601String()} fed $what');
  }

  // --- what the hub gives it ------------------------------------------------------------------------------------------

  /// What the hub gave in [bind]. Until then nothing is handed over, nobody is here and no number is its own.
  bool? Function(String to, String from, List<int> packet) _deliver = (_, _, _) => null;
  bool Function(String id) _isHere = (_) => false;
  bool Function(String id) _knows = (_) => false;
  bool Function(String hello) _ownNumber = (_) => false;
  Handles? _handles;
  Moves? _moves;

  /// Told by the hub it serves ([Hub]) how a packet is handed to someone here ([Hub.deliver]), who is here, who has
  /// signed in here at all ([knows]: packets from other relays are kept only for them), whether a number is one its own
  /// hub made up for a hello it is still waiting on ([ownNumber]: how this relay knows itself when it dials itself), and
  /// who keeps the usernames.
  /// [moves]: the identities that moved to new keys, said to every linked relay and learnt from them.
  void bind({required bool? Function(String to, String from, List<int> packet) deliver, required bool Function(String id) isHere, bool Function(String id)? knows, bool Function(String hello)? ownNumber, Handles? handles, Moves? moves}) {
    _moves = moves?..near = _strangerMoves.remove;
    _deliver = deliver;
    _isHere = isHere;
    _knows = knows ?? isHere;
    _ownNumber = ownNumber ?? (_) => false;
    _handles = handles;
  }

  /// The once-a-second clock ([tick]), the write of the records that is due ([_changed]), and whether [stop] was called.
  Timer? _ticker;
  Timer? _saver;
  bool _stopped = false;

  /// Starts its clock: once a second it does what is due ([tick]), and a relay with a `via` dials it.
  void start() {
    for (final p in config.problems) {
      stderr.writeln('relay: $p');
    }
    if (!on) return;
    _stopped = false;
    if (config.publicHub.isEmpty && config.via.isEmpty) {
      stderr.writeln('relay: GHOST_FED is on, but GHOST_PUBLIC_HUB is not set: this relay can ask other relays who someone is, but can\'t pass its people\'s packets to them, and takes no other relay\'s hello');
    }
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => tick());
    tick();
  }

  /// Stops: nothing more is dialled or taken, and every link, hello under way and look at an address is closed. A dial
  /// already under way is let go as soon as it is made.
  void stop() {
    _stopped = true;
    _ticker?.cancel();
    _ticker = null;
    _saver?.cancel();
    _saver = null;
    if (on) homes.saveNow();
    for (final hello in _hellosOut.toList()) {
      hello.done = true;
      hello.socket.close(WebSocketStatus.goingAway);
    }
    _hellosOut.clear();
    for (final look in _looks.toList()) {
      look.socket.close(WebSocketStatus.goingAway);
    }
    _looks.clear();
    for (final l in _links.toList()) {
      l.socket.close(WebSocketStatus.goingAway);
      _lost(l);
    }
    for (final peer in _peers.values) {
      peer.dialling = false;
    }
  }

  /// The records held may have changed: where they have, they are written to their file in two seconds, once for
  /// everything that changes meanwhile.
  void _changed() {
    if (homes.file == null || !homes.dirty) return;
    _saver ??= Timer(const Duration(seconds: 2), () {
      _saver = null;
      unawaited(homes.save());
    });
  }

  // --- who may link ---------------------------------------------------------------------------------------------------

  /// Whether [list] (the keeper's allow or block) names this relay: by its name, by its address's host or host and
  /// port, or by the name of the relay this one saw at that address.
  bool _listed(Set<String> list, {String? relay, Uri? url}) {
    if (relay != null && list.contains(relay)) return true;
    if (url == null) return false;
    final port = url.hasPort ? url.port : (url.scheme == 'wss' ? 443 : 80);
    if (list.contains(url.host) || list.contains('${url.host}:$port')) return true;
    // The relay this relay has seen at that address, by its key, where the list names it.
    final seen = _seenAt['$url'];
    if (seen != null && _now().difference(seen.at) < believedFor) {
      try {
        if (list.contains(Hub.nameOf(base64Decode(seen.key)))) return true;
      } catch (_) {}
    }
    return false;
  }

  /// Whether this relay links with the one named [relay] (where its name is known) at [url] (where it has one).
  /// [toLearn]: an address about to be dialled, whose relay's name is learnt only there; with a list that names
  /// relays by name it is dialled, and left at once where the relay there is not one of them.
  bool _mayLink({String? relay, Uri? url, bool toLearn = false}) {
    if (!on || _listed(config.block, relay: relay, url: url)) return false;
    if (url != null && config.via.isNotEmpty && '$url' == config.via) return true;
    if (config.mode == FedMode.open || _listed(config.allow, relay: relay, url: url)) return true;
    return toLearn && relay == null && config.allow.any(FedConfig._relayName.hasMatch);
  }

  /// Whether [link] carries hops: a circle relay's link to an official relay, seen from either end.
  bool _carriesHops(_Link link) => (link.circle && config.circles) || (link.outbound && link.circleStays);

  /// What a link says besides federation's own (`"t"`): on an official relay, a circle relay's grants as they are now
  /// and a hop it opens; on a circle relay, a hop for it and a grant withdrawn.
  void _circleSaid(_Link link, Map m) {
    // Managing a relay with no address: a request from the official relay it dialled, and the answer back.
    if (m['t'] == 'manage' && link.outbound && config.publicHub.isEmpty && (link.isVia || _kept(link))) {
      final q = m['q'];
      if (q is! int) return;
      final req = m['m'];
      unawaited(manage.answer(req, id).then((a) {
        final n = req is Map && req['n'] is String ? req['n'] as String : '';
        _tell(link, {'t': 'manage-back', 'q': q, 'a': a, 'rkey': hexOf(key), 'rsig': base64Encode(_sign(ManageDoor.answerMessage(a, n, id)))});
      }));
      return;
    }
    if (m['t'] == 'manage-back') {
      final waiting = _managing[m['q']];
      if (waiting == null || !identical(waiting.link, link) || m['a'] is! Map) return;
      _managing.remove(m['q']);
      waiting.tell({'dir': 'relay-manage', 'relay': link.id, 'a': m['a'], 'rkey': m['rkey'], 'rsig': m['rsig']});
      return;
    }
    if (!_carriesHops(link)) return;
    switch (m['t']) {
      case 'grants' when link.circle:
        // Counted: each frame may hold [CircleLimits.grantsEach] grants, an admin's costing a signature for every
        // admin its list names, and nothing held them to any number (audit of 2026-12-11, M3). A circle relay says
        // its grants again when its file changes, looked at every ten seconds, and when one is withdrawn.
        if (!link.grantsSaid.take(_now(), const Duration(minutes: 1), grantsAMinute)) return;
        link.used = _now();
        final shown = m['grants'];
        unawaited(_ownersOf(_grantRooms(link.id, shown)).then((owners) {
          if (link.socket.isOpen && _links.contains(link)) _setGrants(link, _goodGrants(link.id, shown, owners, other: link));
        }));
      case 'withdrawn' when link.circleStays:
        final room = m['room'];
        if (room is String && _ownGrants.any((g) => g['room'] == room)) {
          _ownWithdrawn.add(room);
          // What it kept for that circle goes with it (section 3).
          circleStore?.dropRoom(room);
          _say('a grant was withdrawn: no longer shown');
          // Every relay it stays with is shown what is left, so none keeps it on the one it was withdrawn at.
          for (final l in _links) {
            if (l.outbound && l.circleStays && l.socket.isOpen) _tell(l, {'t': 'grants', 'grants': _ownGrants});
          }
        }
      case 'chunk-ans' when link.circle:
        link.used = _now();
        final id = m['id'];
        if (id is int) link.publicAsks.remove(id)?.complete(m);
      case final String t when link.outbound && link.circleStays && ChunkFrames.asked.contains(t):
        link.used = _now();
        final id = m['id'];
        final answer = circleStore?.answer(m) ?? (id is int ? <String, Object?>{'t': 'chunk-ans', 'id': id, 'a': 'full', 'left': 0} : null);
        if (answer != null) _tell(link, answer);
      case 'hop-open':
        _hopOpened(link, m);
      case 'hop-close':
        hops.frame(link, m);
    }
  }

  /// A hop opened on [link]. On an official relay, from a circle relay with `to`: carried on to that circle relay over
  /// its own link, where the two share a circle. On a circle relay, from the official relay it dialled: to its own
  /// hub ([hopHere]). Anything else is refused.
  void _hopOpened(_Link link, Map m) {
    final to = m['to'];
    if (link.circle && to is String) {
      final pipe = hops.took(link, m);
      if (pipe == null) return;
      _Link? target;
      for (final l in _circleLinks.toList().reversed) {
        if (l.id == to && l.id != link.id && _shareCircle(link, l)) {
          target = l;
          break;
        }
      }
      final onward = target == null ? null : hops.open(target);
      if (onward == null) return pipe.end();
      splice(pipe, onward);
      return;
    }
    final here = hopHere;
    if (link.outbound && link.circleStays && to == null && here != null) {
      final pipe = hops.took(link, m);
      if (pipe == null) return;
      pipe.pause();
      unawaited(here().then((local) {
        if (pipe.ended) return local.end();
        splice(pipe, local);
        pipe.resume();
      }, onError: (_) => pipe.end()));
      return;
    }
    final h = m['h'];
    if (h is int) hops.refuse(link, h);
  }

  /// A hop to the circle relay named [relay], for an app at this relay's `/hop?relay=` (hop.dart): on an official
  /// relay, over that relay's own link, where it stays here as a circle relay; on a circle relay, through the official
  /// relay it stays linked to, which carries it on only where the two share a circle. Null where neither.
  HopPipe? hopTo(String relay) {
    if (!on || relay == id) return null;
    if (config.circles) {
      for (final l in _circleLinks.toList().reversed) {
        if (l.id == relay) return hops.open(l);
      }
    }
    if (_circle) {
      for (final l in _links.reversed) {
        if (l.outbound && l.circleStays && l.socket.isOpen) return hops.open(l, to: relay);
      }
    }
    return null;
  }

  /// Whether the relay named [relay] may stay linked to this one, its people reached and their packets passed on.
  bool _mayStand(String relay) => ((config.standingOpen || config.standing.contains(relay)) || _circleStanding(relay)) && _mayLink(relay: relay);

  // --- circle relays (docs/CIRCLE_RELAYS.md in the app, section 3) ---------------------------------------------------

  /// On an official relay: the circle relays that showed a good grant, by name, with when the last of them runs out,
  /// so what is for their people waits while one is away; and the grants withdrawn, as `relay room`, until the grant
  /// would have run out.
  final Map<String, int> _circleUntil = {};
  final Map<String, int> _withdrawn = {};

  /// On a circle relay: its own grants ([FedConfig.grantsFile]), the rooms withdrawn since they were written, and when
  /// the file was last looked at.
  CircleGrantsFile? _grantsFile;
  final Set<String> _ownWithdrawn = {};
  DateTime? _grantsLooked;

  /// Whether this relay is a circle relay: it has grants to show.
  bool get _circle => _ownGrants.isNotEmpty;

  /// On a circle relay: the room hashes of the circles it shows a grant for now, what its [circleStore] keeps shares
  /// for.
  Iterable<String> get ownGrantRooms => {for (final g in _ownGrants) if (g['room'] is String) g['room'] as String};

  /// The grants this circle relay shows, those withdrawn left out.
  List<Map<String, Object?>> get _ownGrants => [for (final g in _grantsFile?.grants ?? const <Map<String, Object?>>[]) if (!_ownWithdrawn.contains(g['room'])) g];

  bool _circleStanding(String relay) {
    final until = _circleUntil[relay];
    return config.circles && until != null && until > _now().millisecondsSinceEpoch;
  }

  /// The circle links open, the newest last.
  Iterable<_Link> get _circleLinks => _links.where((l) => l.circle && l.socket.isOpen);

  // --- whose a circle is (audit of 2026-12-11, M3) ------------------------------------------------------------------

  /// The owner of the circle whose room's hash is given, as this relay's own Files store knows it (files.dart,
  /// `ownerOfCircleRoom`: the owner of that circle's Files space, by their Uplink id), or '' where no space here says.
  /// Set by bin/relay.dart. A grant names its circle's owner itself, and signs with whatever key it names: before, a
  /// stranger who made a key, called it a room's owner and signed a grant with it stood as a circle relay, took a
  /// room's places here and kept its real owner's relays out (audit of 2026-12-11, M3; Matt: "The circle's Files
  /// space"). Now a grant is believed only where the owner it names is the one the Files space is kept for.
  String Function(String roomHash)? ownerOfRoom;

  /// On a relay whose people's rooms are on another ([FedConfig.roomHome], where the Files spaces are too): the owner
  /// that relay named for each room asked after, and when. Asked again once [roomOwnerFresh] old; where the rooms' relay
  /// can't be asked (down, or from before it answered this), what it said in the last [roomOwnerKept] still stands, so
  /// a circle relay that dials again meanwhile stays, and nothing new is believed.
  final LinkedHashMap<String, ({String owner, DateTime at})> _roomOwners = LinkedHashMap();
  final Map<int, Completer<Map?>> _ownerAsks = {};
  int _ownerSeq = 0;
  static const roomOwnerFresh = Duration(minutes: 10);
  static const roomOwnerKept = Duration(days: 7);
  static const roomOwnerWithin = Duration(seconds: 5);
  static const roomOwnersMost = 4096;

  /// The owner of each of [rooms] (room hashes): their Uplink id; '' where the circle has no Files space that says;
  /// null where nobody can be asked now. On the rooms' relay (or a relay on its own) this relay's Files store says. On
  /// any other, the rooms' relay is asked over the link kept with it (`{"fed": "room-owner", "q", "rooms": [...]}`,
  /// answered `{"fed": "room-owner", "q", "owners": {<room>: <id or "">}}`), and only where it knows of no space does
  /// this relay's own store say.
  Future<Map<String, String?>> _ownersOf(Set<String> rooms) async {
    final out = <String, String?>{};
    if (rooms.isEmpty) return out;
    final here = ownerOfRoom;
    if (config.roomHome.isEmpty || _isSelfUrl(config.roomHome)) {
      for (final r in rooms) {
        out[r] = here?.call(r) ?? '';
      }
      return out;
    }
    final now = _now();
    final ask = <String>[];
    for (final r in rooms) {
      final had = _roomOwners[r];
      if (had != null && now.difference(had.at) < roomOwnerFresh) {
        out[r] = had.owner;
      } else {
        ask.add(r);
      }
    }
    if (ask.isNotEmpty) {
      final link = _homeLink;
      Map? said;
      if (link != null) {
        final q = _ownerSeq = (_ownerSeq + 1) & 0x7fffffff;
        final answer = _ownerAsks[q] = Completer<Map?>();
        _tell(link, {'fed': 'room-owner', 'q': q, 'rooms': ask});
        said = await answer.future.timeout(roomOwnerWithin, onTimeout: () => null);
        _ownerAsks.remove(q);
      }
      final at = _now();
      for (final r in ask) {
        final o = said?[r];
        if (o is String && _hex(o, 32)) {
          _roomOwners.remove(r);
          _roomOwners[r] = (owner: o, at: at);
          out[r] = o;
        } else if (o == '') {
          // No space says: not remembered, so rooms anyone can make up never push out what is known of real ones.
          _roomOwners.remove(r);
          out[r] = '';
        } else {
          // Not said: what it said within the week stands; else nobody knows.
          final had = _roomOwners[r];
          out[r] = had != null && at.difference(had.at) < roomOwnerKept ? had.owner : null;
        }
      }
      while (_roomOwners.length > roomOwnersMost) {
        _roomOwners.remove(_roomOwners.keys.first);
      }
    }
    // A circle whose space the rooms' relay doesn't keep: this relay's own store, where it keeps one.
    if (here != null) {
      for (final r in rooms) {
        if (out[r] == '') out[r] = here(r);
      }
    }
    return out;
  }

  /// A relay this one keeps linked asks whose some rooms are ([_ownersOf]): answered from this relay's Files store, for
  /// as many as one circle relay may show grants for.
  void _ownersAsked(_Link link, Map m) {
    final q = m['q'], rooms = m['rooms'];
    if (q is! int || rooms is! List || !_kept(link)) return;
    final here = ownerOfRoom;
    link.used = _now();
    _tell(link, {
      'fed': 'room-owner',
      'q': q,
      'owners': {
        for (final r in rooms.take(max(32, config.circleLimits.grantsEach)))
          if (r is String && _hex(r, 64)) r: here?.call(r) ?? '',
      },
    });
  }

  /// Whether [named], the owner a grant names, is the circle's whose Files space is kept for [owner]: the same id, or
  /// the id that owner has since moved to (a circle handed to its owner's new keys names the new id in its grants,
  /// while the space is still kept under the old).
  bool _ownerIs(String owner, Object? named) => owner.isNotEmpty && named is String && (named == owner || (_moves != null && _moves!.follow(owner) == named));

  /// The room hashes [said] names grants for, for the relay named [relay]: what [_ownersOf] is asked.
  Set<String> _grantRooms(String relay, Object? said) {
    final out = <String>{};
    if (!config.circles || said is! List) return out;
    for (final g in said.take(config.circleLimits.grantsEach)) {
      final room = g is Map ? g['room'] : null;
      if (room is String && _hex(room, 64)) out.add(room);
    }
    return out;
  }

  /// [said] read as grants for the relay named [relay]: each for a circle whose owner ([owners], from [_ownersOf]) is
  /// the one it names, checked ([grantCheck]), not withdrawn, the latest for each circle, and only for circles that
  /// have room for one more circle relay here ([CircleLimits.each]), [other] (the link being looked at again) not
  /// counted. The owner is looked at before the signature, so nothing a stranger made up costs a check or is remembered
  /// by the verifier (its admin list's generation among it). A grant [other] holds already, the very same, is not
  /// checked again; and where nobody can say whose a circle is just now, what [other] holds for it stays and nothing
  /// new is taken.
  Map<String, CircleGrant> _goodGrants(String relay, Object? said, Map<String, String?> owners, {_Link? other}) {
    final out = <String, CircleGrant>{};
    if (!config.circles || said is! List) return out;
    final now = _now();
    for (final g in said.take(config.circleLimits.grantsEach)) {
      final shaped = CircleGrant.shape(g);
      if (shaped == null || shaped.relay != relay || _withdrawn.containsKey('$relay ${shaped.room}')) continue;
      final owner = owners[shaped.room];
      if (owner != null && !_ownerIs(owner, shaped.json['owner'])) continue;
      final held = other?.grants[shaped.room];
      final same = held != null && held.until > now.millisecondsSinceEpoch && jsonEncode(held.json) == jsonEncode(shaped.json);
      if (owner == null && !same) {
        // Nobody can say whose it is just now: the grant held for that circle stays as it is, the new one is not taken.
        if (held != null && held.until > now.millisecondsSinceEpoch) out[shaped.room] ??= held;
        continue;
      }
      if (!same) {
        final room = grantCheck(g as Map, relay: relay, now: now);
        if (room == null || room != shaped.room) continue;
      }
      final had = out[shaped.room];
      if (had == null || had.until < shaped.until) out[shaped.room] = shaped;
    }
    // Each circle's share: the circle relays linked here for it now, this one and the link looked at again left out.
    out.removeWhere((room, _) {
      final others = {for (final l in _circleLinks) if (!identical(l, other) && l.id != relay && l.grants.containsKey(room)) l.id};
      return others.length >= config.circleLimits.each;
    });
    return out;
  }

  /// [link]'s grants are now [grants]: kept, or, where none is left, the link dropped.
  void _setGrants(_Link link, Map<String, CircleGrant> grants) {
    link.grants
      ..clear()
      ..addAll(grants);
    if (grants.isEmpty) {
      _say('circle relay ${link.id.substring(0, 6)} has no good grant left: link dropped');
      link.socket.close(4403, 'no grant');
      _lost(link);
      return;
    }
    final until = grants.values.map((g) => g.until).reduce(max);
    _circleUntil[link.id] = max(until, _circleUntil[link.id] ?? 0);
  }

  /// The rooms two circle relays share, by their live grants here: what a hop from one to the other needs.
  bool _shareCircle(_Link a, _Link b) => a.grants.keys.any(b.grants.containsKey);

  /// Whether what an app said is a withdraw of a circle relay's grant, for this relay to take: only where circles are
  /// on.
  bool takesWithdraw(Map said) => config.circles && (said['dir'] == 'relay-withdraw' || said['dir'] == 'relay-manage');

  /// A request for the relay named in [said] from a device that manages it (manage_link.dart): passed over that relay's
  /// link, newest first, and its answer given to [tell]; `down` where it isn't linked here or doesn't answer in time.
  void manageFromApp(Map said, void Function(Map<String, Object?>) tell) {
    final relay = said['relay'];
    void no(String why) => tell({'dir': 'relay-manage', 'relay': ?(relay is String ? relay : null), 'ok': false, 'err': why});
    if (relay is! String || said['m'] is! Map) return no('bad');
    // Each connection may have [manageEach] waiting, and each relay asked [manageEachRelay]: before, one app asking a
    // relay that never answers held every place, and everyone else was told `busy` (audit of 2026-12-11, L6). A
    // connection is known by what it is answered through ([tell], the hub's own for it).
    var mine = 0, theirs = 0;
    final each = <void Function(Map<String, Object?>), int>{};
    for (final w in _managing.values) {
      if (identical(w.tell, tell)) mine++;
      if (w.link.id == relay) theirs++;
      each[w.tell] = (each[w.tell] ?? 0) + 1;
    }
    if (mine >= manageEach || theirs >= manageEachRelay) return no('busy');
    if (_managing.length >= manageMost) {
      // Full all the same (many connections, many relays that don't answer): the connection with the most waiting
      // gives up its oldest to one with fewer.
      final most = each.entries.reduce((a, b) => b.value > a.value ? b : a);
      if (most.value <= mine + 1) return no('busy');
      final q = _managing.entries.firstWhere((e) => identical(e.value.tell, most.key));
      _managing.remove(q.key);
      q.value.tell({'dir': 'relay-manage', 'relay': q.value.link.id, 'ok': false, 'err': 'busy'});
    }
    _Link? link;
    for (final l in _links.reversed) {
      if (l.id == relay && !l.outbound && l.wantsStay && l.socket.isOpen) {
        link = l;
        break;
      }
    }
    if (link == null) return no('down');
    final q = _manageSeq = (_manageSeq + 1) & 0x7fffffff;
    _managing[q] = (link: link, tell: tell, at: _now());
    _tell(link, {'t': 'manage', 'q': q, 'm': said['m']});
  }

  /// A withdraw of a circle relay's grant (by its host, the circle's owner or an admin), as an app gives it: where it
  /// checks out, that relay's grant for the circle is let go here, the relay is told, and a link left with none is
  /// dropped. True where it was taken.
  bool withdraw(Map w) {
    final relay = w['relay'];
    if (!config.circles || relay is! String || !FedConfig._relayName.hasMatch(relay)) return false;
    final room = withdrawCheck(w, relay: relay);
    if (room == null) return false;
    // Kept as long as any grant for it could last: 90 days.
    _withdrawn['$relay $room'] = _now().add(const Duration(days: 91)).millisecondsSinceEpoch;
    while (_withdrawn.length > 100000) {
      _withdrawn.remove(_withdrawn.keys.first);
    }
    for (final link in _circleLinks.toList()) {
      if (link.id != relay || !link.grants.containsKey(room)) continue;
      _tell(link, {'t': 'withdrawn', 'room': room});
      _setGrants(link, {...link.grants}..remove(room));
    }
    return true;
  }

  /// On a circle relay: the grants file read again where it changed, and the relays it stays linked to shown what it
  /// holds now.
  void _lookAtGrants(DateTime now) {
    final file = _grantsFile;
    if (file == null) return;
    if (_grantsLooked != null && now.difference(_grantsLooked!) < const Duration(seconds: 10)) return;
    _grantsLooked = now;
    if (!file.reload(most: config.circleLimits.grantsEach)) return;
    for (final link in _links.toList()) {
      if (!link.outbound || !link.socket.isOpen) continue;
      if (link.circleStays) {
        _tell(link, {'t': 'grants', 'grants': _ownGrants});
      } else if (_circle && config.publicHub.isEmpty && (link.isVia || _kept(link))) {
        // Linked before it had a grant: dialled again, now showing them.
        link.socket.close(1000, 'grants');
        _lost(link);
      }
    }
  }

  /// The grants that go in a hello: as many as leave it well inside the first message a hub takes (16 KB); the rest
  /// follow once linked ([_lookAtGrants] sends them all).
  List<Map<String, Object?>> _helloGrants() {
    final out = <Map<String, Object?>>[];
    var size = 0;
    for (final g in _ownGrants) {
      final n = jsonEncode(g).length + 1;
      if (size + n > 12 << 10) break;
      out.add(g);
      size += n;
    }
    return out;
  }

  // --- public relays (public_relays.dart; docs/CIRCLE_RELAYS.md in the app, section 8) ------------------------------

  /// The most a text frame on a public relay's link may be: a chunk of a Files space (1 MB) in base64, and its frame.
  static const publicFrameMost = 2 << 20;

  /// How long a frame asked of a public relay waits for its answer.
  static const publicAnswerWithin = Duration(seconds: 30);

  /// On an official relay: who shares with everyone through it, watched and admitted ([FedConfig.public]).
  late final PublicBook publicBook = PublicBook(config.public, now: _now);

  /// On an official relay: told when a public relay's standing is gone (dropped, or down past the grace), so what it
  /// held is placed again (stage 4's Files store sets it to [Placer.lost]).
  void Function(String relay)? onPublicGone;

  /// On a relay sharing with everyone: what it keeps for them (bin/relay.dart makes it, in `public/` in its folder).
  PublicStore? publicStore;

  /// On a circle relay: its circles' Files chunks (stage 4; docs/CIRCLE_RELAYS.md in the app, section 5), each circle's
  /// within its share of the disk (bin/relay.dart or the app makes it). A chunk frame from an official relay finds
  /// `full` where there is none.
  CircleStore? circleStore;

  /// On a relay sharing with everyone: carries a second hop the official relay at [from] opened on to the official
  /// relay named [to] (stage 3's hop frames; set where they are wired in). Null, and second hops are refused.
  void Function(String from, Map open, String to)? secondHop;

  /// On an official relay: what seals copies of history and held messages before they go to a public relay, with a
  /// key kept in this relay's folder.
  late final CopySeal copySeal = CopySeal.inFolder(dataDir, random: _random);

  bool get _sharesPublic => on && config.public.share && config.publicHub.isEmpty;

  /// Whether [link] is a public relay's: on an official relay, one watched or admitted; on the relay sharing, a link to
  /// an official relay that answered its asking.
  bool _publicLink(_Link link) => link.public || (link.outbound && link.publicState != null);

  /// A circle relay's link, at either end: stage 4's chunk frames go over it, a chunk (1 MB) in base64 in each.
  bool _circleLink(_Link link) => link.circle || (link.outbound && link.circleStays);

  /// Whether [m], said on a link that is a public one, is sharing's to answer ([_publicSaid]) rather than a circle
  /// relay's ([_circleSaid]): a relay that serves circles and shares with everyone has one link to each official relay
  /// for both. A circle relay's words are its grants, a withdrawal, managing it, and the hops a circle relay opens or
  /// closes (a second hop, which names where it goes on an official relay's outbound link, is sharing's).
  bool _publicFrame(_Link link, Map m) {
    final t = m['t'];
    if (!(link.circle || link.circleStays)) return true;
    // Stage 4's frames to a circle relay are marked as such ([askCircle]): one that also shares with everyone keeps
    // its circles' chunks apart from the public's.
    if (m['c'] == 1) return false;
    if (const {'grants', 'withdrawn', 'manage', 'manage-back', 'hop-close'}.contains(t)) return false;
    if (t == 'hop-open') return link.outbound && m['to'] is String;
    return true;
  }

  /// The relays admitted now, with what each last said its public share has left (`chunk-room` with room `"*"`, asked
  /// as it is admitted and every [publicRoomEvery], and the `left` of every answer since): where stage 4's Files store
  /// may place a copy. Only the public share counts: what the keeper gave their circles is never placed on here. One
  /// that hasn't said yet has none.
  List<Holder> get publicHolders => [
        for (final l in _links)
          if (l.public && l.socket.isOpen && publicBook.isPublic(l.id)) Holder(l.id, HolderKind.public, left: l.publicLeft ?? 0),
      ];

  /// How long the relay sharing waits, hearing nothing on a link to an official relay (which pings every [pingEvery]),
  /// before it takes the link for cut and dials again.
  static const silentFor = Duration(seconds: 90);

  /// How often an admitted relay is asked how much room its public share has left.
  static const publicRoomEvery = Duration(minutes: 10);

  /// Asks [link]'s relay how much its public share has left ([publicHolders]).
  void _askPublicRoom(_Link link) {
    link.publicRoomAt = _now();
    unawaited(askPublic(link.id, PublicFrames.room('*')));
  }

  /// On the relay sharing: how it stands with the official relays, for its keeper's dashboard: `public` where one has
  /// admitted it, else `waiting` (with the soonest it may be) where one watches it, `full` where they took none, or
  /// `off` where it doesn't share or isn't linked.
  ({String state, Duration? wait, int admittedBy}) get publicShare {
    if (!_sharesPublic) return (state: 'off', wait: null, admittedBy: 0);
    var admitted = 0;
    DateTime? soonest;
    var full = false;
    for (final l in _links) {
      if (!l.outbound || !l.socket.isOpen) continue;
      switch (l.publicState) {
        case 'public':
          admitted++;
        case 'waiting':
          if (l.publicUntil != null && (soonest == null || l.publicUntil!.isBefore(soonest))) soonest = l.publicUntil;
        case 'full':
          full = true;
      }
    }
    if (admitted > 0) return (state: 'public', wait: null, admittedBy: admitted);
    if (soonest != null) {
      final w = soonest.difference(_now());
      return (state: 'waiting', wait: w.isNegative ? Duration.zero : w, admittedBy: 0);
    }
    return (state: full ? 'full' : 'off', wait: null, admittedBy: 0);
  }

  /// On the relay sharing: what the official relay said of its asking, in its answer to the hello or later
  /// (`{"t":"public",…}`).
  void _heardPublic(_Link link, Map m) {
    final said = m['public'] ?? (m['standing'] == 'public' ? 'public' : null);
    if (said is! String || !const {'public', 'waiting', 'full', 'none'}.contains(said)) return;
    final was = link.publicState;
    link.publicState = said == 'none' ? 'waiting' : said;
    final wait = m['wait'];
    link.publicUntil = wait is int && wait >= 0 ? _now().add(Duration(milliseconds: wait)) : null;
    if (was != link.publicState) _say('${link.id.substring(0, 6)} says this relay\'s share with everyone is ${link.publicState}');
  }

  /// A frame (`"t"`) on a public relay's link: on the relay sharing, work from the official relay and what it says of
  /// its standing; on an official relay, an answer to work it gave.
  void _publicSaid(_Link link, Map m) {
    link.used = _now();
    final t = m['t'];
    if (link.outbound && link.publicState != null) {
      if (t == 'public') return _heardPublic(link, m);
      // Work only from an official relay that admitted it: one still watching gives none.
      if (link.publicState != 'public') return;
      if (t == 'hop-open') {
        final to = m['to'];
        if (to is String && carriesSecondHop(link.id, to)) {
          secondHop?.call(link.id, m, to);
        } else {
          final h = m['h'];
          if (h is int) _tell(link, {'t': 'hop-close', 'h': h});
        }
        return;
      }
      final store = publicStore;
      if (store == null) {
        final id = m['id'];
        if (id is int && PublicFrames.asked.contains(t)) _tell(link, {'t': 'chunk-ans', 'id': id, 'a': Answer.full, 'left': 0});
        return;
      }
      final answer = store.answer(m);
      if (answer != null) _tell(link, answer);
      return;
    }
    if (link.public && t == 'chunk-ans') {
      final id = m['id'];
      if (id is! int) return;
      final left = m['left'];
      if (left is int) link.publicLeft = left;
      link.publicAsks.remove(id)?.complete(m);
    }
  }

  /// Asks the public relay named [relay] [frame] (one of [PublicFrames]) over its link, and gives its answer; null where
  /// it isn't admitted, isn't linked, or doesn't answer in [publicAnswerWithin].
  Future<Map?> askPublic(String relay, Map<String, Object?> frame) {
    _Link? link;
    for (final l in _links.reversed) {
      if (l.id == relay && l.public && l.socket.isOpen) {
        link = l;
        break;
      }
    }
    if (link == null || !publicBook.isPublic(relay)) return Future.value(null);
    final id = ++link.publicSeq;
    final c = Completer<Map?>();
    link.publicAsks[id] = c;
    _tell(link, {...frame, 'id': id});
    final l = link;
    return c.future.timeout(publicAnswerWithin, onTimeout: () {
      l.publicAsks.remove(id);
      return null;
    });
  }

  /// On an official relay: asks the circle relay named [relay] [frame] (one of [ChunkFrames]) over its link, marked as a
  /// circle's (`"c": 1`), and gives its answer; null where it isn't linked here as a circle relay or doesn't answer in
  /// [publicAnswerWithin].
  Future<Map?> askCircle(String relay, Map<String, Object?> frame) {
    _Link? link;
    for (final l in _links.reversed) {
      if (l.id == relay && l.circle && l.socket.isOpen) {
        link = l;
        break;
      }
    }
    if (link == null) return Future.value(null);
    final id = ++link.publicSeq;
    final c = Completer<Map?>();
    link.publicAsks[id] = c;
    _tell(link, {...frame, 'c': 1, 'id': id});
    final l = link;
    return c.future.timeout(publicAnswerWithin, onTimeout: () {
      l.publicAsks.remove(id);
      return null;
    });
  }

  /// On an official relay: the circle relays linked here with a live grant for the circle whose room hash is [room],
  /// each with the grant's owner and disk: what the Files store places a circle's chunks on ([Files.circles]).
  List<CircleRelayOffer> circleRelaysFor(String room) {
    final out = <String, CircleRelayOffer>{};
    for (final l in _circleLinks) {
      final g = l.grants[room];
      if (g == null) continue;
      final owner = g.json['owner'], disk = g.json['disk'];
      if (owner is String && disk is int) out[l.id] = CircleRelayOffer(relay: l.id, owner: owner, disk: disk);
    }
    return out.values.toList();
  }

  /// Stage 4's chunk frames to circle relays, as the official relay's Files store takes them ([Files.circles]).
  late final CircleRelayLink circleLink = FramedCircleRelayLink(send: askCircle, relaysFor: circleRelaysFor);

  /// Stage 4's chunk frames to public relays, as a [ChunkMover] for the official relay's Files store.
  late final ChunkMover publicMover = _PublicMover(this);

  /// The public relay a copy filed under [tag] goes to: the same one each time while the same ones are admitted
  /// (the highest hash of the two names), so one room's copies go together. Null where none is admitted.
  String? _copyHolder(String tag) {
    String? best;
    String? bestScore;
    for (final h in publicHolders) {
      final score = hexOf(sha256(utf8.encode('$tag ${h.relay}')));
      if (bestScore == null || score.compareTo(bestScore) > 0) {
        best = h.relay;
        bestScore = score;
      }
    }
    return best;
  }

  /// On an official relay: a copy of a room's history ([name] the hub's room key) given to a public relay, sealed
  /// with [copySeal] and filed under the room's tag, never its name. A copy, never the only one: the hub keeps its own.
  /// False where no public relay is admitted, or it didn't take it.
  Future<bool> keepCopy(String name, DateTime at, List<int> frame) async {
    final tag = copySeal.tag('room $name');
    final relay = _copyHolder(tag);
    if (relay == null) return false;
    final a = await askPublic(relay, PublicFrames.keep(tag, at.millisecondsSinceEpoch, copySeal.seal(frame, random: _random)));
    return a?['a'] == Answer.ok;
  }

  /// On an official relay: a copy of a message held for [to], who is away, given to a public relay as [keepCopy] gives
  /// history.
  Future<bool> holdCopy(String to, DateTime at, List<int> frame) async {
    final tag = copySeal.tag('held $to');
    final relay = _copyHolder(tag);
    if (relay == null) return false;
    final a = await askPublic(relay, PublicFrames.hold(tag, at.millisecondsSinceEpoch, copySeal.seal(frame, random: _random)));
    return a?['a'] == Answer.ok;
  }

  /// On an official relay that lost its own: the copies of room [name]'s history since [since], opened.
  Future<List<Uint8List>> copiesOf(String name, DateTime since) async {
    final tag = copySeal.tag('room $name');
    final relay = _copyHolder(tag);
    if (relay == null) return const [];
    final a = await askPublic(relay, PublicFrames.copies(tag, since.millisecondsSinceEpoch));
    final list = a?['copies'];
    if (a?['a'] != Answer.ok || list is! List) return const [];
    final out = <Uint8List>[];
    for (final c in list) {
      try {
        final opened = copySeal.open(base64Decode(c as String));
        if (opened != null) out.add(opened);
      } catch (_) {}
    }
    return out;
  }

  /// On an official relay: the public relay to carry a second hop on to the relay named [to], for someone who asked
  /// for two (stage 3's `/hop?relay=…&hops=2`): one admitted and linked now, at random, not one in [tried]. Null where
  /// none is.
  String? secondHopVia(String to, {Set<String> tried = const {}}) {
    final open = [for (final h in publicHolders) if (h.relay != to && !tried.contains(h.relay)) h.relay];
    if (open.isEmpty) return null;
    return open[_random.nextInt(open.length)];
  }

  /// On the relay sharing: whether it carries a second hop the official relay named [from] opened, on to [to]: only
  /// for an official relay that admitted it, and only to another relay that admitted it (so to another official relay
  /// it dialled itself, never to an app, a circle relay or any address).
  bool carriesSecondHop(String from, String to) {
    if (!_sharesPublic || from == to) return false;
    bool admitted(String relay) => _links.any((l) => l.id == relay && l.outbound && l.socket.isOpen && l.publicState == 'public');
    return admitted(from) && admitted(to);
  }

  /// On an official relay: the public relay named [relay] lost or refused what it was given. Its standing is taken
  /// back and it is told so (watched again, for longer), and what it held is placed again ([onPublicGone]).
  void dropPublic(String relay, {String why = 'lost'}) {
    if (!config.public.on) return;
    final was = publicBook.drop(relay);
    for (final l in _links) {
      if (l.id == relay && l.public && l.socket.isOpen) _tell(l, {'t': 'public', 'public': 'none', 'why': why, 'wait': ?publicBook.waitOf(relay)?.inMilliseconds});
    }
    if (was) {
      _say('public relay ${relay.substring(0, 6)} $why what it was given: standing taken back');
      onPublicGone?.call(relay);
    }
  }

  /// What the clock does for public relays: those whose watch has run its course told they are admitted, those gone
  /// past the grace placed again, and every public link pinged, one that stops answering closed (watched means
  /// answering, not only open).
  void _tickPublic(DateTime now) {
    // On the relay sharing, often behind a home router or a carrier's NAT (section 9): nothing reaches in, the links
    // are its own, and the official relays' pings (every [pingEvery], well inside a NAT's idle timeouts) keep them
    // open. A link that has heard nothing for [silentFor] was cut on the way (a mapping dropped, a new address): it is
    // closed, and dialled again as every kept link is.
    if (_sharesPublic) {
      for (final l in _links.toList()) {
        if (l.outbound && l.publicState != null && l.socket.isOpen && now.difference(l.heardAt) >= silentFor) {
          _say('no word from ${l.id.substring(0, 6)} for ${silentFor.inSeconds} s: dialling again');
          l.socket.close(1000, 'silent');
          _lost(l);
        }
      }
    }
    if (!config.public.on) return;
    final due = publicBook.due();
    for (final relay in due.admitted) {
      for (final l in _links) {
        if (l.id == relay && l.public && l.socket.isOpen) {
          _tell(l, {'t': 'public', 'public': 'public'});
          _askPublicRoom(l);
        }
      }
      _say('public relay ${relay.substring(0, 6)} admitted');
    }
    for (final relay in due.gone) {
      onPublicGone?.call(relay);
    }
    for (final l in _links.toList()) {
      if (!l.public || !l.socket.isOpen) continue;
      if (publicBook.isPublic(l.id) && (l.publicRoomAt == null || now.difference(l.publicRoomAt!) >= publicRoomEvery)) _askPublicRoom(l);
      final sent = l.pingSent;
      if (sent != null && now.difference(DateTime.fromMillisecondsSinceEpoch(sent)) >= pingEvery * 3) {
        l.socket.close(1000, 'silent');
        _lost(l);
        continue;
      }
      if (l.pingAt == null || now.difference(l.pingAt!) >= pingEvery) {
        l.pingAt = now;
        l.pingSent = now.millisecondsSinceEpoch;
        _tell(l, {'ping': l.pingSent});
      }
    }
  }

  /// [link] closed: on an official relay, its watch paused (and lost past the grace); either end, what was asked on
  /// it is answered with nothing.
  void _publicLost(_Link link) {
    if (link.public) publicBook.down(link.id);
    for (final c in link.publicAsks.values) {
      if (!c.isCompleted) c.complete(null);
    }
    link.publicAsks.clear();
  }

  // --- limits ---------------------------------------------------------------------------------------------------------

  /// What is counted: for each linked relay (by [_whoOf]), record checks for each giver and for everyone this second,
  /// hellos from relays not yet seen at their address, and for each install signed in here. Each map is kept to so
  /// many, the one used longest ago let go first.
  final Map<String, _Meter> _meters = {};
  final Map<String, _Checks> _checks = {};
  final _Count _checksNow = _Count();
  final _Count _hellos = _Count();
  final Map<String, _Sender> _senders = {};

  /// Who a link's relay is, as allowances are counted: its address where this relay has checked one (`u:`), its name
  /// where its keeper listed it to stay (`r:`), else one of all the relays with no address (`*`), which share one
  /// allowance between them: a key is free to make.
  String _whoOf(_Link link) => link.url != null ? 'u:${link.url}' : (link.standing && (link.circle || config.standing.contains(link.id)) ? 'r:${link.id}' : '*');

  /// The counts for one linked relay, by [_whoOf]; 1024 are kept.
  _Meter _meter(String who) {
    final m = _meters.remove(who) ?? _Meter();
    _meters[who] = m;
    while (_meters.length > 1024) {
      _meters.remove(_meters.keys.first);
    }
    return m;
  }

  /// The counts for one install signed in here; 50,000 are kept.
  _Sender _sender(String id) {
    final s = _senders.remove(id) ?? _Sender();
    _senders[id] = s;
    while (_senders.length > 50000) {
      _senders.remove(_senders.keys.first);
    }
    return s;
  }

  /// What one place has done across relays lately, all its installs together (a place: an IPv4 address, or an IPv6
  /// address's first 48 bits, as the hub counts it: hub.dart, placeOf; through the proxy in front, the address that
  /// proxy saw). Installs cost nothing to make, so a share kept per install alone was a share for however many installs
  /// one person made (found in the second review, 2026-11-23: four new installs a minute asking for names at hosts that
  /// don't exist used up the relay's dials, and eight a day of bytes at another relay). One place has twice one
  /// install's share; a connection made in this program (a test's, or none) has the place ''.
  final Map<String, _Sender> _origins = {};

  /// The counts for one place; null for a connection that has none.
  _Sender? _origin(String place) {
    if (place.isEmpty) return null;
    final o = _origins.remove(place) ?? _Sender();
    _origins[place] = o;
    while (_origins.length > 50000) {
      _origins.remove(_origins.keys.first);
    }
    return o;
  }

  /// What installs not yet established here ([established]) have used together: half at most of the new relays this
  /// relay dials in a minute, and of what may go to each relay in a minute and a day, so the rest is always there for
  /// those who are.
  final _Count _strangerRelays = _Count();

  /// How long an install must have held a username here, or given its own record here, to be established.
  static const establishedAfter = Duration(days: 2);

  /// Whether [id] is established here: it has held a username here, or kept its own record here, for
  /// [establishedAfter] (both as this relay saw them, never as the install says).
  bool established(String id) {
    final now = _now();
    final named = _handles?.nameHeldSince(id);
    if (named != null && now.difference(named) >= establishedAfter) return true;
    final since = homes.ownSince(id);
    return since != null && now.difference(since) >= establishedAfter;
  }

  /// Takes a record someone gave, where it checks out and is newer: `kept`, `held` (nothing newer in it), `busy` (too
  /// many checks just now: give it again later), or why it is not a record at all (`old` for one past its end). What
  /// costs nothing is looked at first: the very record held already, then its shape and time; then the giver's own
  /// count of checks ([perHour] an hour: an install's own, or a linked relay's; and a quarter of [checksASecond] in
  /// any second, half for a relay at a checked address, so no one giver can use up a second), then everyone's
  /// ([checksASecond]), and only then the signature.
  String _takeRecord(Object? json, {required String from, bool byOwner = false, int? perHour, String place = ''}) {
    if (json is! Map) return 'shape';
    final a = json['a'], n = json['n'], s = json['s'];
    // A move (`m`, the app's docs/COMPROMISE_RECOVERY.md, section 2): not part of what the record signs, it checks
    // itself, and is the old identity's, whatever becomes of the record it came with.
    final m = json['m'];
    if (m is Map && a is String && m['o'] == a) _takeMove(m, from: from, perHour: perHour, place: place);
    // The very record held already needs no checking again: what an app says at every sign-in.
    if (a is String && n is int && s is String && s.length <= 128) {
      try {
        if (homes.holds(a, n, base64Decode(s))) {
          final held = homes.of(a)!;
          if (byOwner && a == from) {
            homes.keep(held, byOwner: true);
            _changed();
          }
          return 'held';
        }
      } catch (_) {}
    }
    final shape = HomeRecord.read(json, now: _now(), verify: false);
    if (shape.rec == null) return shape.err!;
    if (shape.rec!.t > _now().add(HomeRecord.ahead).millisecondsSinceEpoch) return 'future';
    final held = homes.of(shape.rec!.a);
    // Not newer than what is held: nothing to check.
    if (held != null && !shape.rec!.newerThan(held) && !(byOwner && shape.rec!.a == from)) return 'held';
    final now = _now();
    final own = _checks.remove(from) ?? _Checks();
    _checks[from] = own;
    while (_checks.length > 50000) {
      _checks.remove(_checks.keys.first);
    }
    // Someone else's record, new to this relay, takes a place among the others' ([HomeBook.maxOthers], the least lately
    // used let go): each giver has a share of those places in [othersEvery], so no one giver's records can push out
    // what the rest gave and is still in use (audit of 2026-12-11, L5). Not a relay this one keeps linked or stays
    // with: Uplink's own give everyone's.
    final share = held == null && !(byOwner && shape.rec!.a == from) ? _othersShare(from) : null;
    if (share != null && !own.others.take(now, othersEvery, share)) return 'busy';
    final hourly = perHour ?? checksAnHour;
    if (!own.hour.take(now, const Duration(hours: 1), hourly)) {
      if (share != null) own.others.back();
      return 'busy';
    }
    if (!own.second.take(now, const Duration(seconds: 1), max(1, hourly > checksAnHour ? checksASecond ~/ 2 : checksASecond ~/ 4))) {
      own.hour.back();
      if (share != null) own.others.back();
      return 'busy';
    }
    if (!_checksNow.take(now, const Duration(seconds: 1), checksASecond)) {
      own.hour.back();
      own.second.back();
      if (share != null) own.others.back();
      return 'busy';
    }
    final read = HomeRecord.read(json, now: now);
    final rec = read.rec;
    if (rec == null) {
      if (share != null) own.others.back();
      return read.err!;
    }
    final kept = homes.keep(rec, byOwner: byOwner && rec.a == from);
    _changed();
    return kept ? 'kept' : 'held';
  }

  /// Moves from relays this one doesn't keep linked (audit of 2026-12-11, M5). Whether one is being taken now, so the
  /// hub's telling of it is not said on ([tellMove]); the old ids of those this relay has from such relays alone, the
  /// newest [strangerMovesMost] (as many as moves.dart keeps of them), never said on; and how many new ones each such
  /// relay ([_whoOf]: every relay with no address shares one count) and all of them together have given today.
  bool _movesQuiet = false;
  final LinkedHashSet<String> _strangerMoves = LinkedHashSet();
  final Map<String, _Count> _movesBy = {};
  final _Count _movesByAll = _Count();
  static const strangerMovesMost = 5000;
  static const movesALinkADay = 50;
  static const movesStrangersADay = 500;

  /// Whether [entry], a move said by [link] (a relay this one doesn't keep), is taken: only one with a statement not
  /// known here already, under that relay's count of records, its share of new moves today and everyone's, and, as a
  /// move in a home record is ([_takeMove]), its count of checks and everyone's this second. Before, such a move
  /// skipped the checks every other signature waits its turn under.
  bool _mayTakeMove(_Link link, String who, Object? entry) {
    final moves = _moves;
    if (moves == null || entry is! Map) return false;
    final now = _now();
    if (!_meter(who).records.take(now, const Duration(minutes: 1), recordsAMinute)) return false;
    return _mayCheckMove(who, entry, link.url != null ? checksAnHour * 10 : checksAnHour);
  }

  /// [_mayTakeMove] past the count of records, which a move that came in a home record was under already: [hourly] is
  /// that relay's count of checks.
  bool _mayCheckMove(String who, Map entry, int hourly) {
    final moves = _moves!;
    final now = _now();
    var fresh = 0;
    for (final s in [entry['move'], entry['contest']]) {
      if (s == null) continue;
      if (s is! Map || s['o'] is! String) return false;
      final had = moves.of(s['o'] as String);
      if (had != null && (had.move.sameAs(s) || (had.contest?.sameAs(s) ?? false))) continue;
      fresh++;
    }
    if (fresh == 0) return false;
    const day = Duration(days: 1);
    final mine = _movesBy[who] ??= _Count();
    if (_movesBy.length > 2048) _movesBy.removeWhere((_, c) => c.over(now, day));
    if (!mine.take(now, day, movesALinkADay, by: fresh)) return false;
    if (!_movesByAll.take(now, day, movesStrangersADay, by: fresh)) {
      mine.back(fresh);
      return false;
    }
    final own = _checks.remove('relay:$who') ?? _Checks();
    _checks['relay:$who'] = own;
    if (!own.hour.take(now, const Duration(hours: 1), hourly, by: fresh)) {
      mine.back(fresh);
      _movesByAll.back(fresh);
      return false;
    }
    if (!_checksNow.take(now, const Duration(seconds: 1), checksASecond, by: fresh)) {
      mine.back(fresh);
      _movesByAll.back(fresh);
      own.hour.back(fresh);
      return false;
    }
    return true;
  }

  /// How many records of other relays' people, new to this relay, the giver [from] may add in [othersEvery]: an eighth
  /// of the places there are for a relay at an address this relay has checked, a sixteenth for anyone else (an install;
  /// a relay with no address that stays; all the relays with no address and no standing together). Null for a relay
  /// this one keeps linked or stays linked to, which has no share to keep to. One giver alone can then let go only what
  /// nobody has used for two days (four, for those with the smaller share).
  /// Never fewer than [othersLeast], however few places a relay is given.
  static const othersEvery = Duration(hours: 6);
  static const othersLeast = 8;
  int? _othersShare(String from) {
    if (from.startsWith('relay:u:')) {
      final url = from.substring(8);
      if (url == config.via || config.keep.contains(url)) return null;
      return max(othersLeast, homes.maxOthers ~/ 8);
    }
    return max(othersLeast, homes.maxOthers ~/ 16);
  }

  /// A move that came in a home record ([_takeRecord]): one known already costs nothing. Any other is held to what it
  /// would be had it come by itself (found by the contracts' second audit, 2026-12-12: none of it was, so moves made up
  /// for nobody were kept for good and said on to every relay): an install's ([place]: where it is) to what one place
  /// may say in a day, and one from a relay this one doesn't keep to what such a relay may ([_takeStranger]).
  void _takeMove(Map m, {required String from, int? perHour, String place = ''}) {
    final moves = _moves;
    if (moves == null) return;
    final had = moves.of(m['o'] as String);
    // Known: nothing to take, but one heard only from afar is this relay's own once someone here, or a relay it keeps,
    // says it.
    if (had != null && (had.move.sameAs(m) || (had.contest?.sameAs(m) ?? false))) {
      if (had.far && (!from.startsWith('relay:') || _keptGiver(from.substring(6)))) moves.take(m, place: place);
      return;
    }
    if (from.startsWith('relay:')) {
      final who = from.substring(6);
      if (!_keptGiver(who)) {
        final entry = {'move': m};
        if (_mayCheckMove(who, entry, perHour ?? checksAnHour)) _takeStranger(entry, who);
        return;
      }
    }
    final now = _now();
    final own = _checks.remove(from) ?? _Checks();
    _checks[from] = own;
    if (!own.hour.take(now, const Duration(hours: 1), perHour ?? checksAnHour)) return;
    if (!_checksNow.take(now, const Duration(seconds: 1), checksASecond)) {
      own.hour.back();
      return;
    }
    moves.take(m, place: place);
  }

  /// Whether the relay [_whoOf] names [who] is one this relay keeps linked ([_kept]).
  bool _keptGiver(String who) => who.startsWith('u:') && config.keep.contains(who.substring(2));

  /// Takes [entry]'s statements from [who], a relay this one doesn't keep, once [_mayTakeMove] or [_mayCheckMove] lets
  /// it. What such a relay says is never said on ([tellMove]): not now, as the hub hears of it, nor later.
  void _takeStranger(Map entry, String who) {
    final old = entry['move'] is Map ? (entry['move'] as Map)['o'] : null;
    final known = old is String && _moves?.of(old) != null;
    _movesQuiet = true;
    try {
      _moves?.merge(entry, from: who);
    } finally {
      _movesQuiet = false;
    }
    if (old is String && !known && _moves?.of(old) != null) {
      _strangerMoves.add(old);
      while (_strangerMoves.length > strangerMovesMost) {
        _strangerMoves.remove(_strangerMoves.first);
      }
    }
  }

  // --- what an app says -------------------------------------------------------------------------------------------------

  /// Whether what an app said is federation's to answer: a home record given or asked for, or a name on another relay.
  /// The hub asks only where federation is on; off, they are answered as a relay from before answers them.
  static bool takes(Map said) => said['dir'] == 'home' || said['dir'] == 'home?' || (said['dir'] == 'whois' && said['at'] is String);

  /// Something the signed-in install [id] said that [takes] is true of; the answer goes to [tell].
  void said(String id, Map said, void Function(Map<String, Object?>) tell, {String place = ''}) {
    switch (said['dir']) {
      case 'home':
        // Its own record, or a friend's so this relay can route to them: kept where it checks out and is newer.
        final rec = said['rec'];
        final a = rec is Map && rec['a'] is String ? rec['a'] as String : null;
        final took = _takeRecord(rec, from: id, byOwner: true, place: place);
        if (took == 'kept' || took == 'held') {
          // Its own, where the box holds this relay's usernames: given there too (_giveToDirectory).
          if (a == id) _giveToDirectory(a!);
          final n = a == null ? null : homes.of(a)?.n;
          tell(n == null ? {'dir': 'home', 'a': ?a, 'ok': false, 'err': 'bad'} : {'dir': 'home', 'a': a, 'ok': true, 'n': n});
        } else {
          tell({'dir': 'home', 'a': ?a, 'ok': false, 'err': took == 'busy' || took == 'old' ? took : 'bad'});
        }
      case 'home?':
        // One's own record, as held here; nobody is told anyone else's (relays ask each other over links, and a
        // username's holder is told with the username).
        final a = said['a'];
        final rec = a == id ? homes.of(id) : null;
        tell({'dir': 'home?', 'a': a, if (rec == null) 'none': true else 'rec': rec.toJson()});
      case 'whois':
        _whoisFromApp(id, said, tell, place);
    }
  }

  /// Gives [a]'s own record, held here, to the relay that holds this one's usernames ([FedConfig.dirVia]) over the link
  /// kept with it, once for each record (an app gives its own at every sign-in). Found in the app's live end-to-end run
  /// (2026-12-10): with the rooms on the box (GHOST_ROOM_HOME) a claim goes there over the guest connection, never with
  /// the record passDir sends, so the box held the username of someone new on Frankfurt and not where they live; New
  /// Jersey, asking the box, got their id and no record, and kept the friend request for someone who never connects
  /// there. Held by the box, it is said with every whois, and the relay asking keeps it and routes by it.
  void _giveToDirectory(String a) {
    final url = config.dirVia;
    if (url.isEmpty || _stopped || _isSelfUrl(url)) return;
    for (final l in _links.reversed) {
      if (l.socket.isOpen && l.url == url) return _give(l, a);
    }
  }

  /// [m], an answer to `whois` for a username here, with the holder's record where one is held: what someone on
  /// another relay needs to be friends with them, and what a linked relay is told already.
  Map<String, Object?> withHome(Map<String, Object?> m) {
    final id = m['id'];
    if (!on || m['dir'] != 'whois' || id is! String || m.containsKey('home')) return m;
    final rec = homes.of(id);
    return rec == null ? m : {...m, 'home': rec.toJson()};
  }

  /// Names asked after by each install, counted here only where there are no handles to count them.
  final Map<String, _Count> _lookups = {};

  /// The existing limit on lookups ([Handles.lookupsAnHour]), kept by the handles where there are any.
  bool _mayLookUp(String id) {
    final h = _handles;
    if (h != null) return h.mayLookUp(id);
    final c = _lookups.remove(id) ?? _Count();
    _lookups[id] = c;
    while (_lookups.length > 50000) {
      _lookups.remove(_lookups.keys.first);
    }
    return c.take(_now(), const Duration(hours: 1), Handles.lookupsAnHour);
  }

  /// Whether [id] (an install signed in here, from [place]) may make this relay dial one more relay for the first time,
  /// and that it has: [newRelaysAnHour] an hour for the install, twice that for its place, and where it is not
  /// established, half of the dials a minute for all such together. Counted only where all of them allow it.
  bool _mayAddRelay(String id, String place) {
    final now = _now(), hour = const Duration(hours: 1);
    final mine = _sender(id).relays, theirs = _origin(place)?.relays;
    if (!mine.take(now, hour, newRelaysAnHour)) return false;
    if (theirs != null && !theirs.take(now, hour, newRelaysAnHour * 2)) {
      mine.back();
      return false;
    }
    if (!established(id) && !_strangerRelays.take(now, const Duration(minutes: 1), max(1, guard.dialsAMinute ~/ 2))) {
      mine.back();
      theirs?.back();
      return false;
    }
    return true;
  }

  /// The hub's address `at` names (`relay.example`, or with a port): `wss://relay.example/hub`. Null where it is not
  /// a host.
  static String? hubAt(String at) {
    final host = at.trim().toLowerCase();
    if (host.isEmpty || host.length > 120 || !FedConfig._hostAndPort.hasMatch(host)) return null;
    return canonicalHub('wss://$host/hub');
  }

  /// The reasons an app is given with `none`; anything else another relay says for a reason is left out.
  static const _whys = {'off', 'refused', 'down', 'busy'};

  /// `{"dir":"whois","name":"maya","at":"relay.example"}`: who has that username on that relay. Asked of it over a
  /// link, and answered with what was asked (`name`, `at`) and `id`, `key`, and `home` where that relay holds their
  /// record; or `none`, with `why` where it is not that nobody has the name: `off` (this relay doesn't talk to that
  /// one), `refused` (that one won't talk to this), `down` (it couldn't be reached), `busy`.
  void _whoisFromApp(String asker, Map said, void Function(Map<String, Object?>) tell, String place) {
    final name = said['name'], at = said['at'];
    Map<String, Object?> none([Object? why]) => {'dir': 'whois', 'name': name is String ? Handles.tidyName(name) : name, 'at': at, 'none': true, if (_whys.contains(why)) 'why': why};
    final url = at is String ? hubAt(at) : null;
    if (name is! String || !Handles.goodName(name) || url == null) return tell(none());
    // This relay itself, whose usernames are held by the one directory: asked of the directory, under this install's
    // limit there, and answered with what was asked.
    if (_isSelfUrl(url) && _dirAway) {
      return passDir(asker, {'dir': 'whois', 'name': name}, (m) => tell(m['dir'] == 'whois' ? {...m, 'at': at, 'here': true} : (m['dir'] == 'err' ? {...m, 'at': at} : m)), place: place);
    }
    // This relay itself: an ordinary lookup, under its own limit, answered with what was asked.
    if (_isSelfUrl(url)) {
      final h = _handles;
      if (h == null) return tell(none());
      unawaited(h.said(asker, {'dir': 'whois', 'name': name}, (m) => tell(m['dir'] == 'whois' ? {...withHome(m), 'at': at, 'here': true} : (m['dir'] == 'err' ? {...m, 'at': at} : m))));
      return;
    }
    if (!_mayLookUp(asker)) return tell({'dir': 'err', 'about': 'whois', 'at': at, 'err': 'Too many lookups. Try again in a while.'});
    final uri = Uri.parse(url);
    if (_stopped || !_mayLink(url: uri, toLearn: true) || guard.shape(uri) != null) return tell(none('off'));
    if (_deadNow(url)) return tell(none('down'));
    var peer = _peers['u:$url'];
    if (peer == null) {
      if (!_mayAddRelay(asker, place)) return tell(none('busy'));
      peer = _peerAt(url);
      if (peer == null) return tell(none('busy'));
    }
    if (_refusedNow(peer)) return tell(none('refused'));
    // Not reachable a moment ago, and not due to be tried again yet: said now, not after a wait.
    if (_linkFor(peer) == null && !peer.dialling && peer.nextTry != null && _now().isBefore(peer.nextTry!)) return tell(none('down'));
    if (peer.asks.length >= asksWaiting) return tell(none('busy'));
    peer.asks.add(_Ask(Handles.tidyName(name), _now(), (m) {
      final id = m['id'], key = m['key'];
      if (m['none'] == true || id is! String || key is! String) return tell(none(m['why']));
      // Nothing is taken on that relay's say-so but which key holds the name: it must be a key, and the name its.
      try {
        final k = base64Decode(key);
        if (!P256.isKey(k) || Hub.nameOf(k) != id) return tell(none());
      } catch (_) {
        return tell(none());
      }
      // Their record, where that relay gave one that is theirs: kept here too, so a packet to them can be routed.
      Map<String, Object>? home;
      final rec = m['home'];
      if (rec is Map && rec['a'] == id && rec['k'] == key) {
        final took = _takeRecord(rec, from: 'relay:u:${peer!.url}', perHour: checksAnHour * 10);
        if (took == 'kept' || took == 'held') home = homes.of(id)?.toJson();
      }
      tell({'dir': 'whois', 'name': Handles.tidyName(name), 'at': at, 'id': id, 'key': key, 'home': ?home});
    }));
    peer.lastUsed = _now();
    _pump(peer);
  }

  // --- passing a packet on ----------------------------------------------------------------------------------------------

  /// The relays something waits for, by `u:<address>` or `r:<name>`; what waits from each sender, over all of them;
  /// and the bytes waiting in all (as counted), and those of them other relays had this one keep.
  final Map<String, _Peer> _peers = {};
  final Map<String, _Share> _waitingFrom = {};
  int _queued = 0;
  int _queuedForOthers = 0;

  /// How much waits here for other relays, in bytes as counted (each packet with [perPacket]), and for how many.
  int get waiting => _queued;
  int waitingFor(String url) => _peers['u:$url']?.queue.length ?? 0;
  int waitingForRelay(String relay) => _peers['r:$relay']?.queue.length ?? 0;

  /// How many links are open, and whether one is with the relay named [relay].
  int get links => _links.length;

  /// How often a link this relay keeps ([FedConfig.keep]) is pinged.
  static const pingEvery = Duration(seconds: 20);

  /// A circle relay's link to an official relay that has said nothing for this long (two pings unanswered, and some)
  /// is closed and dialled again: a home connection's address changed, or CGNAT forgot it.
  static const quietFor = Duration(seconds: 50);

  /// Whether [link] is with one of the relays this one keeps linked ([FedConfig.keep]).
  bool _kept(_Link link) => link.url != null && config.keep.contains(link.url);

  /// How this relay stands with the relays it keeps linked ([FedConfig.keep]), as `/mesh` says it to anyone (the app's
  /// network web, lib/net/official_relays.dart): its own name and address, and for each kept relay its address, its
  /// name once linked, whether the link is up, and the last ping's time there and back in milliseconds. Nothing about
  /// anyone's people. Null where federation is off.
  Map<String, Object?>? get mesh {
    if (!on) return null;
    return {
      'id': id,
      'url': config.publicHub,
      'links': [
        for (final url in config.keep)
          if (!_isSelfUrl(url))
            () {
              final peer = _peers['u:$url'];
              final link = peer == null ? null : _linkFor(peer);
              return {'url': url, 'id': ?(link?.id ?? peer?.relay), 'up': link != null, 'ms': ?link?.ms};
            }(),
      ],
    };
  }
  bool linkedWith(String relay) => _links.any((l) => l.id == relay && l.socket.isOpen);

  /// How it stands with the relay this one stays linked to ([FedConfig.via]), for whoever runs it to see (a relay hosted
  /// from the app shows it: the app's lib/relay_host): whether the link is up, and whether that relay said this one may
  /// stay, its people reached over the link (`stays`); where it is not up, why the last dial came to nothing (`why`:
  /// `down` where nothing answered, else what the relay that answered no said, as one with federation off answers "not a
  /// relay that talks to others") and when it is dialled next. Null where there is no via. Asking changes nothing.
  ({bool linked, bool stays, String? why, DateTime? next})? get viaLink {
    if (!on || config.via.isEmpty) return null;
    final peer = _peers['u:${config.via}'];
    final link = peer == null ? null : _linkFor(peer);
    if (link != null) return (linked: true, stays: peer!.stays, why: null, next: null);
    return (linked: false, stays: false, why: peer?.why, next: peer?.nextTry);
  }

  /// Addresses that turned out to be this relay's own when it dialled them ([_isMe]), and when: remembered for
  /// [believedFor].
  final Map<String, DateTime> _selfUrls = {};

  /// Whether [url], or the place [a] names (an address, or a relay's name where it has none), is this relay.
  bool _isSelfUrl(String url) => url == config.publicHub || _selfUrls.containsKey(url);
  bool _isSelf(HomeAddress a) => a.url != null ? _isSelfUrl(a.url!) : a.relay == id;

  /// The relay waited on at [url], made where there is room for one more.
  _Peer? _peerAt(String url) => _peer('u:$url', url: Uri.parse(url));

  /// A relay with no address, known by its name alone: one that dials this relay and stays linked.
  _Peer? _peerNamed(String relay) => _peer('r:$relay', relay: relay);

  /// The relay waited on under [key], made where there is none yet; null where [maxPeers] are waited on already and
  /// none of them can go.
  _Peer? _peer(String key, {Uri? url, String? relay}) {
    final had = _peers[key];
    if (had != null) return had;
    if (_peers.length >= maxPeers) {
      // Room is made by letting go of one nothing waits for and nothing is linked to.
      final idle = _peers.values.where((p) => p.idle && _linkFor(p) == null && p.key != 'u:${config.via}').toList()..sort((a, b) => a.lastUsed.compareTo(b.lastUsed));
      if (idle.isEmpty) return null;
      _peers.remove(idle.first.key);
    }
    final now = _now();
    return _peers[key] = _Peer(key, url: url, relay: relay, lastUsed: now, made: now, everLinked: url == null || _linkedOnce.containsKey('$url'));
  }

  /// Whether [peer] said no within [refusedFor].
  bool _refusedNow(_Peer peer) => peer.refusedUntil != null && _now().isBefore(peer.refusedUntil!);

  /// Whether [url] was given up on a moment ago: never once linked with, and nothing answered there.
  bool _deadNow(String url) {
    final until = _dead[url];
    return until != null && _now().isBefore(until);
  }

  /// Where a packet for the account [rec] would go: null for "here, as before" (the record names this relay), else the
  /// relay to pass it to (by its address, or by its name for one that stays linked to this one) and how;
  /// [_Target.nowhere] where it names nowhere this relay will pass it. Nothing is made by asking.
  _Target? _targetOf(HomeRecord rec, {bool forStanding = false}) {
    final addresses = rec.addresses;
    if (addresses.any(_isSelf)) return null;
    // A relay with no address of its own: everything else goes through the relay it stays linked to.
    if (_hosted) return _Target(url: config.via, kind: toRelay);
    for (final a in addresses) {
      final url = a.url ?? a.via;
      if (url == null) continue;
      if (a.url == null && _isSelfUrl(url)) {
        // Someone on a relay that stays linked to this one: over that link, or kept for it, where it may stay.
        if (!_mayStand(a.relay!)) continue;
        return _Target(named: a.relay, kind: toRelay);
      }
      // What a relay linked to this one sent is passed to the relay its person lives on, never to a relay linked to
      // that one: two links at most.
      if (a.url == null && forStanding) continue;
      final uri = Uri.parse(url);
      if (!_mayLink(url: uri, toLearn: true) || guard.shape(uri) != null) continue;
      return _Target(url: url, kind: a.url == null ? toRelayVia : toRelay, relay: a.url == null ? a.relay : null);
    }
    return _Target.nowhere;
  }

  /// Takes a packet from [from] (someone signed in here) for [to], whom nobody is connected as here, where [to]'s home
  /// record names another relay: it is passed to that relay, or waits here for it. False where it is not this one's
  /// to pass on (no record, or the record names this relay): the hub keeps it, as it always did.
  ///
  /// [answer] is told once what became of it: taken (`here` false: the other relay took it, and whether they are
  /// there is not said across relays), kept here for that relay (`here` null: it waits until that relay is reached), or
  /// with `err` why not: `home` (no record of
  /// the sender's naming this relay is held: their app gives it, and sends again), `busy` (the sender is past what one
  /// install may send across relays, or may make this relay dial), `full`, `far` (their relay is one this relay
  /// doesn't or can't pass to), `refused`.
  bool pass(String to, String from, List<int> packet, void Function(bool? here, [String? err]) answer, {String place = ''}) {
    if (!on || _stopped) return false;
    final rec = homes.of(to);
    if (rec == null) return false;
    final target = _targetOf(rec);
    if (target == null) return false;
    if (target.far) {
      answer(null, 'far');
      return true;
    }
    // A relay speaks only for its own people: without a record of the sender's that names this one, no other relay
    // would take it. Said now, not after it had waited for nothing.
    final theirs = homes.of(from);
    if (theirs == null || !theirs.addresses.any(_isSelf)) {
      answer(null, 'home');
      return true;
    }
    final now = _now(), minute = const Duration(minutes: 1), day = const Duration(days: 1);
    final size = packet.length + perPacket;
    final mine = _sender(from), origin = _origin(place);
    // The install's share of what this relay may send others, and its place's twice that: counted where both allow.
    if (!mine.packets.take(now, minute, max(1, config.packetsAMinute ~/ 4))) {
      answer(null, 'busy');
      return true;
    }
    if (!mine.bytes.take(now, day, max(1, config.bytesADay ~/ 8), by: size)) {
      mine.packets.back();
      answer(null, 'busy');
      return true;
    }
    if (origin != null) {
      final packetOk = origin.packets.take(now, minute, max(1, config.packetsAMinute ~/ 2));
      if (!packetOk || !origin.bytes.take(now, day, max(1, config.bytesADay ~/ 4), by: size)) {
        if (packetOk) origin.packets.back();
        mine.packets.back();
        mine.bytes.back(size);
        answer(null, 'busy');
        return true;
      }
    }
    return _send(target, to, from, packet, answer, by: from, place: place);
  }

  /// Sends a packet to where [target] says; [by] is the install signed in here it is from, where it is (packets other
  /// relays had this one pass on are [forStanding]).
  bool _send(_Target target, String to, String from, List<int> packet, void Function(bool? here, [String? err]) answer, {String? by, bool forStanding = false, String place = ''}) {
    if (target.far) {
      answer(null, 'far');
      return true;
    }
    final url = target.url;
    if (url != null && _deadNow(url)) {
      answer(null, 'far');
      return true;
    }
    final key = url != null ? 'u:$url' : 'r:${target.named}';
    var peer = _peers[key];
    if (peer == null) {
      if (by != null && url != null && !_mayAddRelay(by, place)) {
        answer(null, 'busy');
        return true;
      }
      peer = url != null ? _peerAt(url) : _peerNamed(target.named!);
      if (peer == null) {
        answer(null, 'full');
        return true;
      }
    }
    if (_refusedNow(peer)) {
      answer(null, 'far');
      return true;
    }
    // Installs not established here have half of what this relay may send that relay in a minute and in a day, all of
    // them together: the rest is there for those who are, whoever else makes installs.
    if (by != null && !established(by)) {
      final now = _now(), size = packet.length + perPacket;
      if (!peer.strangerPackets.take(now, const Duration(minutes: 1), max(1, config.packetsAMinute ~/ 2))) {
        answer(null, 'busy');
        return true;
      }
      if (!peer.strangerBytes.take(now, const Duration(days: 1), max(1, config.bytesADay ~/ 2), by: size)) {
        peer.strangerPackets.back();
        answer(null, 'busy');
        return true;
      }
    }
    final out = _Out(peer, target.kind, to, from, target.relay, Uint8List.fromList(packet), _now(), answer, forOthers: forStanding);
    final why = _enqueue(peer, out);
    if (why != null) {
      answer(null, why);
      return true;
    }
    _pump(peer);
    return true;
  }

  /// Puts [out] in its relay's queue where there is room; else why not (`full`, or `busy` where it is its sender who
  /// has a mailbox's worth waiting already).
  String? _enqueue(_Peer peer, _Out out) {
    final size = out.size;
    if (peer.queue.length >= queuePackets || peer.bytes + size > queueBytes || _queued + size > 2 * queuedBytes) return 'full';
    // What other relays had this one keep is a quarter of the room at most, linked or not.
    if (out.forOthers && _queuedForOthers + size > queuedBytes ~/ 4) return 'full';
    // With no link to its relay it will wait: held to what may wait.
    if (_linkFor(peer) == null && _queued + size > queuedBytes) return 'full';
    // No more for one recipient than their mailbox at the far end holds, and no more from one sender.
    final toThem = peer.byRecipient[out.to];
    if (toThem != null && (toThem.n >= waitingFrames || toThem.bytes + size > waitingBytes + waitingFrames * perPacket)) return 'full';
    final fromThem = _waitingFrom[out.from];
    if (fromThem != null && (fromThem.n >= waitingFrames || fromThem.bytes + size > waitingBytes + waitingFrames * perPacket)) return 'busy';
    peer.queue.add(out);
    peer.bytes += size;
    (peer.byRecipient[out.to] ??= _Share()).add(size);
    (_waitingFrom[out.from] ??= _Share()).add(size);
    _queued += size;
    if (out.forOthers) _queuedForOthers += size;
    peer.lastUsed = _now();
    return null;
  }

  /// Takes [out] from its relay's queue, from every count [_enqueue] put it in, and off the link it was sent on.
  void _dequeue(_Out out) {
    final peer = out.peer;
    if (!peer.queue.remove(out)) return;
    final size = out.size;
    peer.bytes -= size;
    if (peer.byRecipient[out.to]?.take(size) ?? false) peer.byRecipient.remove(out.to);
    if (_waitingFrom[out.from]?.take(size) ?? false) _waitingFrom.remove(out.from);
    _queued -= size;
    if (out.forOthers) _queuedForOthers -= size;
    out.flying?.flying.removeWhere((_, o) => identical(o, out));
    out.flying = null;
  }

  /// The open link to [peer]: for a relay at an address, the newest this relay dialled there itself (never one that
  /// came in claiming it); for one known by its name, the newest standing link it made.
  _Link? _linkFor(_Peer peer) {
    for (final l in _links.reversed) {
      if (!l.socket.isOpen) continue;
      if (peer.url != null ? (l.outbound && l.url == '${peer.url}') : (l.standing && l.id == peer.relay)) return l;
    }
    return null;
  }

  /// Sends what waits for [peer] over its link, as far as the window allows; with no link, one is asked for.
  void _pump(_Peer peer) {
    final now = _now();
    final link = _linkFor(peer);
    if (link == null) {
      _wantLink(peer);
      // A relay that can only dial this one, or one linked with before that could not be reached a moment ago and is
      // not being tried just now: what is for it is kept, and its sender told so at once, not after a wait that can
      // tell them nothing. (For an address never once linked with, nothing is said to be kept: it waits only a minute
      // or two, and then they are told it can't be reached.)
      if (peer.url == null || (peer.everLinked && peer.failures > 0 && !peer.dialling)) {
        for (final out in peer.queue) {
          out.tell(null);
        }
      }
      return;
    }
    for (final ask in peer.asks) {
      if (ask.sent) continue;
      ask.sent = true;
      ask.q = ++link.seq;
      link.asked[ask.q] = ask;
      _tell(link, ask.dir != null ? {'fed': 'dir', 'q': ask.q, 'said': ask.dir} : {'fed': 'whois', 'q': ask.q, 'name': ask.name});
      link.used = now;
    }
    if (peer.pausedUntil != null && now.isBefore(peer.pausedUntil!)) return;
    for (final out in peer.queue) {
      if (link.flying.length >= window) break;
      // Told it is over its limit: one packet goes alone, to see, before the rest.
      if (peer.probing && link.flying.isNotEmpty) break;
      if (out.flying != null) continue;
      _fly(link, out);
      if (peer.probing) break;
    }
  }

  /// Says [a]'s record on [link] where it is held and has not been said there: so the other relay can see whom this
  /// one speaks for, or where someone lives, without having to refuse first.
  void _give(_Link link, String a, {bool again = false}) {
    final rec = homes.of(a);
    if (rec == null) return;
    final tag = '$a:${rec.n}:${rec.t}';
    if (!again && link.gave.contains(tag)) return;
    link.gave.add(tag);
    while (link.gave.length > 4000) {
      link.gave.remove(link.gave.first);
    }
    _tell(link, {'fed': 'home', 'rec': {...rec.toJson(), 'm': ?_moveGiven(a)}});
  }

  // --- identities that moved to new keys (moves.dart; the app's docs/COMPROMISE_RECOVERY.md, sections 4 and 9) -------

  /// How far back the moves said to a relay as it links reach: one down longer than this learns of an older one the
  /// first time anything passes for the old id (its record carries the move, and a packet to it is refused `retired`).
  static const movesSaidBack = Duration(days: 31);

  /// The move that goes with [a]'s record to another relay: none this relay has only from one it doesn't keep, as for
  /// [tellMove] (a relay that keeps this one would take it as this one's own word).
  Map<String, Object>? _moveGiven(String a) {
    final e = _moves?.of(a);
    return e == null || e.far || _strangerMoves.contains(a) ? null : e.move.json;
  }

  /// Says [e] to every relay linked now: `{"fed": "move", "entry": <MoveEntry.toJson>}`. A relay this one keeps linked
  /// takes all of it; any other only its statements, which check themselves.
  ///
  /// A move this relay has only from a relay it doesn't keep is said to nobody (audit of 2026-12-11, M5): any linked
  /// relay could make up identities that never were and "move" them, and each one was said on to every relay, which
  /// kept it for good. A real person's move still reaches the others: their own app says it to the relay their account
  /// is on (`{"dir": "move"}`, hub.dart), which says it on as before; it goes with their home record wherever that is
  /// given ([_takeRecord]); and a relay of theirs says it to each relay as it links with it.
  void tellMove(MoveEntry e) {
    if (_movesQuiet || e.far || _strangerMoves.contains(e.o)) return;
    final said = {'fed': 'move', 'entry': e.toJson()..remove('holder')};
    for (final l in _links) {
      _tell(l, said);
    }
  }

  /// Sends [out] on [link] under the link's next number: `[kind][number, 4 bytes][to][from]` (16 bytes each), the
  /// hosted relay's name for a `[6]`, then the packet. Its sender's record is said first where it has not been.
  void _fly(_Link link, _Out out) {
    _give(link, out.from);
    // To a relay that must itself find where they live (the relay this one stays linked to, or the one theirs does).
    if (out.kind == toRelayVia || link.isVia) _give(link, out.to);
    final n = link.seq = (link.seq + 1) & 0x7fffffff;
    final head = ByteData(5)
      ..setUint8(0, out.kind)
      ..setUint32(1, n);
    link.flying[n] = out;
    out.flying = link;
    out.sentAt = _now();
    link.used = out.sentAt!;
    onCarried?.call(link.id, out.packet.length + perPacket, out.to);
    try {
      link.socket.add(Uint8List.fromList([...head.buffer.asUint8List(), ..._unhex(out.to), ..._unhex(out.from), if (out.kind == toRelayVia) ..._unhex(out.relay!), ...out.packet]));
    } catch (_) {}
  }

  /// Says [what] on [link] as JSON, where it is still open.
  void _tell(_Link link, Map<String, Object?> what) {
    if (!link.socket.isOpen) return;
    try {
      link.socket.add(jsonEncode(what));
    } catch (_) {}
  }

  /// What the other relay said of a packet sent it.
  void _answered(_Link link, Map m) {
    final acked = m.containsKey('ack');
    final n = acked ? m['ack'] : m['nak'];
    final out = link.flying.remove(n);
    if (out == null) return;
    out.flying = null;
    final peer = out.peer;
    final now = _now();
    if (acked) {
      if (peer.probing) {
        // The packet sent to see went: the rest go again.
        peer.probing = false;
        peer.limits = 0;
      }
      // Taken. Whether they are connected there is not said across relays, whatever that relay says.
      _dequeue(out);
      out.tell(false);
      _pump(peer);
      return;
    }
    switch (m['err']) {
      case 'home' || 'to' || 'moved':
        // Refused for want of a record: of the sender's, naming this relay (`home`); of where the other lives
        // (`to`); or the other relay holds one that says they live elsewhere (`moved`, and it has just said which).
        final about = m['err'] == 'home' ? out.from : out.to;
        if (m['err'] == 'moved' && !out.rerouted) {
          // Routed again by what is held now (the other relay has just said where they live), held to what it was
          // held to the first time: what a relay linked to this one sent goes no further than its person's relay.
          out.rerouted = true;
          final rec = homes.of(out.to);
          final target = rec == null ? null : _targetOf(rec, forStanding: out.forOthers);
          if (rec != null && target == null) {
            // Here, by the newer record: handed over or kept as any packet for someone here.
            _dequeue(out);
            final did = _deliver(out.to, out.from, out.packet);
            out.tell(did, did == null ? 'full' : null);
            _pump(peer);
            return;
          }
          if (target != null && !target.far) {
            final key = target.url != null ? 'u:${target.url}' : 'r:${target.named}';
            if (key != peer.key) {
              _dequeue(out);
              final moved = _Out(peer, target.kind, out.to, out.from, target.relay, out.packet, out.at, out.answer, forOthers: out.forOthers)
                ..rerouted = true
                ..answered = out.answered;
              final sent = _send(target, out.to, out.from, out.packet, (here, [err]) => moved.tell(here, err), by: out.forOthers ? null : out.from, forStanding: out.forOthers);
              if (!sent) moved.tell(null, 'refused');
              _pump(peer);
              return;
            }
          }
        }
        if (!out.again) {
          out.again = true;
          if (homes.of(about) != null) {
            _give(link, about, again: true);
            _fly(link, out);
            return;
          }
        }
        _dequeue(out);
        out.tell(null, m['err'] == 'home' && homes.of(out.from) == null ? 'home' : 'refused');
      case 'limit' || 'busy':
        // Over what that relay takes from this one (`limit`), or too busy to check the sender's record (`busy`): it
        // waits here in its place, the relay is left alone a while (longer each time), and then one packet goes alone
        // to see. The sender's record is said again with it.
        if (m['err'] == 'busy') link.gave.removeWhere((tag) => tag.startsWith('${out.from}:'));
        if (peer.pausedUntil == null || !now.isBefore(peer.pausedUntil!)) {
          peer.limits++;
          peer.pausedUntil = now.add(pauseAfter(peer.limits));
        }
        peer.probing = true;
        return;
      case 'retired':
        // They moved to new keys: the other relay said the move just before this, and the sender is told (hub.dart).
        _dequeue(out);
        out.tell(null, 'moved');
      case 'full':
        _dequeue(out);
        out.tell(null, 'full');
      default:
        _dequeue(out);
        out.tell(null, 'refused');
    }
    _pump(peer);
  }

  // --- links ------------------------------------------------------------------------------------------------------------

  /// The links open, the hellos under way with relays this one dialled, and the key last seen at each address (base64)
  /// with when.
  final List<_Link> _links = [];

  /// Told of every packet passed to or taken from another relay over a link: that relay's name, the bytes, and who on
  /// that relay's side it was for or from (rewards.dart counts what each claimed relay carried, and for whom).
  void Function(String relay, int bytes, String who)? onCarried;

  /// Whether a relay of that name is linked to this one now.
  bool linkedTo(String relay) => _links.any((l) => l.id == relay);
  final List<_Hello> _hellosOut = [];
  final LinkedHashMap<String, ({String key, DateTime at})> _seenAt = LinkedHashMap();

  /// The addresses this relay has linked with, and when last: what waits for one of them waits [queueFor]; for any
  /// other, [neverLinkedFor]. Those given up on, until when; and the addresses a look at came to nothing at.
  final LinkedHashMap<String, DateTime> _linkedOnce = LinkedHashMap();
  final LinkedHashMap<String, DateTime> _dead = LinkedHashMap();
  final LinkedHashMap<String, DateTime> _lookedNo = LinkedHashMap();

  /// Puts [key] in [map] as its newest, and lets the oldest go past [most].
  static void _remember(LinkedHashMap<String, DateTime> map, String key, DateTime at, int most) {
    map.remove(key);
    map[key] = at;
    while (map.length > most) {
      map.remove(map.keys.first);
    }
  }

  /// [key] (base64) was seen at [url] just now; 1024 addresses are remembered.
  void _believe(String url, String key) {
    _seenAt.remove(url);
    _seenAt[url] = (key: key, at: _now());
    while (_seenAt.length > 1024) {
      _seenAt.remove(_seenAt.keys.first);
    }
  }

  /// Whether [key] (base64) is the key this relay saw at [url] within [believedFor].
  bool _believed(String url, String key) {
    final seen = _seenAt[url];
    return seen != null && seen.key == key && _now().difference(seen.at) < believedFor;
  }

  /// Makes room for one more link: at the most, the one used longest ago that nothing is waiting on goes. Never one
  /// to a relay this one keeps linked ([FedConfig.keep], the rooms' relay among them): strangers with nothing but a
  /// key each could otherwise fill the table and have those let go, and everyone in a room closed with them (audit of
  /// 2026-12-11, M4).
  bool _room() {
    if (_links.length < maxLinks) return true;
    final idle = _links.where((l) => l.flying.isEmpty && l.asked.isEmpty && !l.isVia && !_kept(l)).toList()..sort((a, b) => a.used.compareTo(b.used));
    if (idle.isEmpty) return false;
    idle.first.socket.close(1000, 'room');
    _lost(idle.first);
    return _links.length < maxLinks;
  }

  /// Asks for a link to [peer]: dialled now where it has an address, is not being dialled, and is due, and the dials
  /// of its kind this minute allow (a first dial, or a try again).
  void _wantLink(_Peer peer) {
    final url = peer.url;
    if (url == null || peer.dialling || _stopped) return;
    final now = _now();
    if (peer.nextTry != null && now.isBefore(peer.nextTry!)) return;
    if (!_mayLink(url: url, toLearn: true) || guard.shape(url) != null) return _failed(peer, 'off', refused: true);
    if (!_room()) return _failed(peer, 'busy');
    if (!guard.take(peer.failures == 0 ? DialKind.own : DialKind.retry)) {
      // No dial left of its kind this minute: not a failure of that relay's, tried again in a few seconds.
      peer.nextTry = now.add(const Duration(seconds: 5));
      for (final ask in peer.asks.toList()) {
        ask.answer({'none': true, 'why': 'busy'});
      }
      peer.asks.clear();
      return;
    }
    peer.dialling = true;
    unawaited(_open(peer, url));
  }

  /// Dials [peer] and listens for its hub's hello ([_helloHeard]); a dial that comes to nothing is [_failed].
  Future<void> _open(_Peer peer, Uri url) async {
    final HubSocket socket;
    try {
      socket = await _dial(url);
    } catch (e) {
      _say('could not dial ${url.host}: ${'$e'.split('\n').first}');
      if (_stopped) return;
      return _failed(peer, 'down');
    }
    if (_stopped) {
      // Stopped while it was being made: let go, and nothing comes of it.
      unawaited(socket.close(WebSocketStatus.goingAway).catchError((_) {}));
      return;
    }
    final hello = _Hello(peer, socket, _now().add(helloWithin));
    _hellosOut.add(hello);
    socket.incoming.listen((data) => _helloHeard(hello, data), onDone: () => _helloGone(hello), onError: (_) => _helloGone(hello), cancelOnError: true);
  }

  /// A dialled connection closed: the link it had become is lost, or the hello it never finished has failed.
  void _helloGone(_Hello hello) {
    _hellosOut.remove(hello);
    final link = hello.link;
    if (link != null) return _lost(link);
    if (!hello.done) {
      hello.done = true;
      if (!_stopped) _failed(hello.peer, 'down');
    }
  }

  /// A dial that came to nothing: tried again later, later each time; what was asked of that relay is answered. An
  /// address never once linked with is given up on after four tries or [neverLinkedFor].
  void _failed(_Peer peer, String why, {bool refused = false}) {
    final now = _now();
    peer.dialling = false;
    peer.why = why;
    peer.failures++;
    peer.nextTry = now.add(backoff(peer.failures));
    if (refused) peer.refusedUntil = now.add(refusedFor);
    for (final ask in peer.asks.toList()) {
      ask.answer({'none': true, 'why': refused ? (why == 'off' ? 'off' : 'refused') : why});
    }
    peer.asks.clear();
    if (!refused && !peer.everLinked && peer.url != null && (peer.failures >= 4 || now.difference(peer.made) >= neverLinkedFor)) return _giveUp(peer);
    for (final out in peer.queue.toList()) {
      if (out.answered && !refused) continue;
      if (refused) {
        // What waits for a relay that said no is not kept as though it were only away.
        _dequeue(out);
        out.tell(null, 'far');
      } else if (peer.everLinked) {
        // Unreachable: it waits here, and its sender is told it is kept.
        out.tell(null);
      }
    }
  }

  /// [peer], an address never once linked with, has not answered: what waits for it is told it can't be reached, and
  /// the address is not dialled again for [deadFor].
  void _giveUp(_Peer peer) {
    for (final out in peer.queue.toList()) {
      _dequeue(out);
      out.tell(null, 'far');
    }
    for (final ask in peer.asks.toList()) {
      ask.answer({'none': true, 'why': 'down'});
    }
    peer.asks.clear();
    _peers.remove(peer.key);
    _remember(_dead, '${peer.url}', _now().add(deadFor), 1024);
    _say('gave up on ${peer.url?.host}');
  }

  /// What the relay dialled says before the link is made: its hub's hello, then its answer to this relay's.
  void _helloHeard(_Hello hello, Object? data) {
    final link = hello.link;
    if (link != null) return _heard(link, data);
    if (hello.done) return;
    void no(String why, {bool refused = true}) {
      hello.done = true;
      _hellosOut.remove(hello);
      hello.socket.close(1000, 'no');
      _failed(hello.peer, why, refused: refused);
    }

    Map? m;
    try {
      if (data is String && data.length <= 4096) m = jsonDecode(data) as Map;
    } catch (_) {}
    if (m == null) return no('not a relay');
    final peer = hello.peer;
    final url = '${peer.url}';
    if (hello.nonce == null) {
      // The hub's hello, as any app is given it: its number, and who the relay is.
      final card = m['relay'];
      final theirs = card is Map ? card['id'] : null, theirKey = card is Map ? card['key'] : null;
      if (!_hex(m['hello'], 64) || !_hex(theirs, 32) || theirKey is! String) return no('not a relay that talks to others');
      final List<int> k;
      try {
        k = base64Decode(theirKey);
      } catch (_) {
        return no('not a relay that talks to others');
      }
      if (k.length != 33 || Hub.nameOf(k) != theirs) return no('not a relay that talks to others');
      if (theirs == id) {
        // This relay's own name: it is this relay only where the number is one its own hub made up for a hello it is
        // waiting on (anyone can say this relay's name and key; only this relay's hub makes its numbers).
        if (!_ownNumber(m['hello'] as String)) return no('not a relay that talks to others');
        hello.done = true;
        _hellosOut.remove(hello);
        hello.socket.close(1000, 'self');
        return _isMe(peer);
      }
      if (!_mayLink(relay: theirs as String, url: peer.url)) return no('off');
      hello
        ..nonce = _unhex(m['hello'] as String)
        ..id = theirs
        ..key = k
        ..c = [for (var i = 0; i < 32; i++) _random.nextInt(256)];
      // A circle relay asks to stay with every relay it keeps linked, showing its grants; any other relay with no
      // address, with the one it is reached through.
      final circle = config.publicHub.isEmpty && _circle && (url == config.via || config.keep.contains(url));
      final stay = url == config.via || circle;
      final sig = _sign(dialBytes(nonce: hello.nonce!, dialler: id, answerer: theirs, c: hello.c!, dialled: url, url: config.publicHub, stay: stay));
      final grants = circle ? _helloGrants() : null;
      hello.grantsSent = grants?.length ?? 0;
      // Sharing with everyone: asked of every relay it stays or keeps linked to (the official relays).
      final public = _sharesPublic && (url == config.via || config.keep.contains(url));
      try {
        hello.socket.add(jsonEncode({'fed': 1, 'id': id, 'key': base64Encode(key), 'sig': base64Encode(sig), if (config.publicHub.isNotEmpty) 'url': config.publicHub, 'c': hexOf(hello.c!), if (stay) 'stay': true, 'grants': ?grants, if (public) 'public': true}));
      } catch (_) {}
      return;
    }
    // Its answer: yes, signed over this relay's number, both names and the address dialled, by the key its hello
    // named; or no.
    if (m['ok'] != true) return no('${m['err'] ?? 'refused'}', refused: m['err'] != 'busy');
    List<int>? sig;
    try {
      sig = base64Decode(m['sig'] as String);
    } catch (_) {}
    if (m['fed'] != 1 || m['id'] != hello.id || sig == null || !P256.verify(hello.key!, answerBytes(c: hello.c!, dialler: id, answerer: hello.id!, dialled: url), sig)) return no('bad answer');
    hello.done = true;
    _hellosOut.remove(hello);
    _believe(url, base64Encode(hello.key!));
    _remember(_linkedOnce, url, _now(), 4096);
    // Standing is believed only of a relay it was asked of (the one it is reached through, or one it keeps linked):
    // any other relay this one happened to dial could say it too, be shown every grant, and withdraw them (audit of
    // 2026-12-11, M8). The same for what it says of sharing with everyone.
    final askedOf = url == config.via || config.keep.contains(url);
    final made = hello.link = _Link(hello.socket, hello.id!, hello.key!, url, _now(), outbound: true, isVia: url == config.via)..circleStays = askedOf && config.publicHub.isEmpty && _circle && m['stay'] == true && m['standing'] == 'circle';
    if (_sharesPublic && askedOf) _heardPublic(made, m);
    _links.add(made);
    // Grants that did not fit in the hello follow it.
    if (made.circleStays && hello.grantsSent < _ownGrants.length) _tell(made, {'t': 'grants', 'grants': _ownGrants});
    peer
      ..dialling = false
      ..failures = 0
      ..nextTry = null
      ..refusedUntil = null
      ..everLinked = true
      ..why = null
      ..stays = m['stay'] == true
      ..relay ??= made.id;
    _say('linked with ${made.id.substring(0, 6)} (dialled)');
    _linked(made);
  }

  /// [peer]'s address turned out to be this relay's own: remembered, and what waited for it is handed over here.
  void _isMe(_Peer peer) {
    final url = '${peer.url}';
    _selfUrls.remove(url);
    _selfUrls[url] = _now();
    while (_selfUrls.length > 256) {
      _selfUrls.remove(_selfUrls.keys.first);
    }
    peer.dialling = false;
    for (final out in peer.queue.toList()) {
      _dequeue(out);
      final did = _deliver(out.to, out.from, out.packet);
      out.tell(did, did == null ? 'full' : null);
    }
    for (final ask in peer.asks.toList()) {
      final found = _handles?.holder(ask.name);
      ask.answer(found == null ? {'none': true} : {'id': found.id, 'key': found.key, 'home': ?homes.of(found.id)?.toJson()});
    }
    peer.asks.clear();
    _peers.remove(peer.key);
  }

  /// A link is made: whatever waits for its relay goes.
  void _linked(_Link link) {
    // The moves of the last month, so a relay that was down meanwhile retires those ids too.
    for (final e in _moves?.since(movesSaidBack) ?? const <MoveEntry>[]) {
      if (_strangerMoves.contains(e.o)) continue;
      _tell(link, {'fed': 'move', 'entry': e.toJson()..remove('holder')});
    }
    if (config.roomHome.isNotEmpty && link.url == config.roomHome) onRoomHome();
    for (final peer in _peers.values.toList()) {
      if (identical(_linkFor(peer), link)) _pump(peer);
    }
  }

  /// [link] is closed: what was on it unanswered waits for the next, and names asked on it are answered `down`.
  void _lost(_Link link) {
    if (!_links.remove(link)) return;
    hops.gone(link);
    _publicLost(link);
    _say('link with ${link.id.substring(0, 6)} closed');
    onGuestsGone(link.n);
    if (config.roomHome.isNotEmpty && link.url == config.roomHome) onRoomHome();
    // What was on it unanswered waits again, and goes by the next link.
    for (final out in link.flying.values) {
      out.flying = null;
    }
    link.flying.clear();
    for (final ask in link.asked.values.toList()) {
      ask.answer({'none': true, 'why': 'down'});
    }
    link.asked.clear();
    for (final peer in _peers.values) {
      peer.asks.removeWhere((a) => a.done);
    }
  }

  /// The key the hub at [url] says is its relay's, as this relay sees it by dialling there itself; null where it
  /// can't be dialled, is not a relay, says none, or was looked at a moment ago and was none of those ([lookedNoFor]).
  /// Believed for [believedFor]. Each look is one of the dials a minute kept for looks ([DialKind.lookBack]); with
  /// none left, [busy] is told so and nothing is dialled.
  Future<String?> _keyAt(String url, {bool again = false, void Function()? busy}) async {
    final seen = _seenAt[url];
    if (!again && seen != null && _now().difference(seen.at) < believedFor) return seen.key;
    final failed = _lookedNo[url];
    if (failed != null && _now().difference(failed) < lookedNoFor) return null;
    final uri = Uri.parse(url);
    if (guard.shape(uri) != null || _stopped) return null;
    if (!guard.take(DialKind.lookBack)) {
      busy?.call();
      return null;
    }
    final HubSocket socket;
    try {
      socket = await _dial(uri);
    } catch (_) {
      _remember(_lookedNo, url, _now(), 1024);
      return null;
    }
    if (_stopped) {
      unawaited(socket.close(WebSocketStatus.goingAway).catchError((_) {}));
      return null;
    }
    final found = Completer<String?>();
    final look = _Look(socket, _now().add(helloWithin));
    _looks.add(look);
    socket.incoming.listen((data) {
      if (found.isCompleted) return;
      String? key;
      try {
        final m = data is String && data.length <= 4096 ? jsonDecode(data) as Map : null;
        final card = m?['relay'];
        if (_hex(m?['hello'], 64) && card is Map && card['key'] is String && base64Decode(card['key'] as String).length == 33) key = card['key'] as String;
      } catch (_) {}
      found.complete(key);
    }, onDone: () => found.isCompleted ? null : found.complete(null), onError: (_) => found.isCompleted ? null : found.complete(null), cancelOnError: true);
    final key = await found.future;
    _looks.remove(look);
    unawaited(socket.close(1000, 'looked').catchError((_) {}));
    if (key != null) {
      _believe(url, key);
      _lookedNo.remove(url);
    } else {
      _remember(_lookedNo, url, _now(), 1024);
    }
    return key;
  }

  /// The looks under way ([_keyAt]), so that [tick] can close a slow one and [stop] all of them.
  final List<_Look> _looks = [];

  /// Another relay's hello, said in place of an app's ([Hub.attach] hands it over): the link is made where it proves
  /// its key over this relay's own address, may link with this relay, and the address it claims is its own.
  FedEnd incoming(HubSocket socket, Map hello, List<int> nonce, {String from = ''}) {
    final end = _In(this, socket, from: from);
    unawaited(_admit(end, hello, nonce));
    return end;
  }

  /// Checks the hello of a relay that dialled this one, what costs least first, and answers yes (signed, and the link
  /// is made) or `{"ok":false,"err":…}` and closes with 4403.
  Future<void> _admit(_In end, Map hello, List<int> nonce) async {
    final socket = end.socket;
    void no(String why) {
      try {
        if (socket.isOpen) socket.add(jsonEncode({'ok': false, 'err': why}));
      } catch (_) {}
      socket.close(4403, why);
    }

    if (!on || _stopped) return no('fed off');
    // A relay is dialled at its own address, which it signs: one with none is dialled by nobody.
    if (config.publicHub.isEmpty) return no('no address');
    // What costs nothing first: the shape of it.
    final theirs = hello['id'], said = hello['url'];
    List<int>? k, sig;
    try {
      k = base64Decode(hello['key'] as String);
      sig = base64Decode(hello['sig'] as String);
    } catch (_) {}
    if (k == null || sig == null || k.length != 33 || sig.length != 64 || !_hex(theirs, 32) || !_hex(hello['c'], 64) || Hub.nameOf(k) != theirs || (said != null && (said is! String || said.length > HomeRecord.maxAddress)) || (hello.containsKey('stay') && hello['stay'] is! bool) || (hello.containsKey('grants') && hello['grants'] is! List) || (hello.containsKey('public') && hello['public'] is! bool)) return no('bad hello');
    if (theirs == id) return no('self');
    // The address it claims, where it claims one: a hub's, written as hubs' addresses are compared.
    final url = said is String ? canonicalHub(said) : null;
    if (said is String && (url == null || url != said)) return no('bad address');
    final uri = url == null ? null : Uri.parse(url);
    if (uri != null && guard.shape(uri) != null) return no('bad address');
    // Its keeper's lists, before anything is checked or dialled for it.
    if (!_mayLink(relay: theirs as String, url: uri)) return no(_listed(config.block, relay: theirs, url: uri) ? 'blocked' : 'not listed');
    final stay = hello['stay'] == true;
    final c = _unhex(hello['c'] as String);
    if (!P256.verify(k, dialBytes(nonce: nonce, dialler: theirs, answerer: id, c: c, dialled: config.publicHub, url: said is String ? said : '', stay: stay), sig)) return no('bad hello');
    // Counted once it is known to be a relay's: at an address this relay has seen its key at already, against that
    // address's own; anyone else's, against what strangers share.
    final now = _now();
    final known = url != null && _believed(url, base64Encode(k));
    if (known ? !_meter('u:$url').hellos.take(now, const Duration(minutes: 1), hellosAMinute) : !_hellos.take(now, const Duration(minutes: 1), hellosAMinute)) return no('busy');
    if (url != null && !known) {
      // Believed only once this relay has dialled that address itself and seen the same key there.
      var busy = false;
      var seen = await _keyAt(url, busy: () => busy = true);
      // Another key was seen there a while ago: looked at once more, since a relay may have been given a new key.
      final at = _seenAt[url]?.at;
      if (seen != null && seen != base64Encode(k) && at != null && _now().difference(at) >= const Duration(minutes: 5)) seen = await _keyAt(url, again: true, busy: () => busy = true);
      if (end.left || !socket.isOpen) return;
      if (_stopped) return no('fed off');
      if (busy) return no('busy');
      if (seen != base64Encode(k)) return no('address');
    }
    // A circle relay: its grants, each checked, where circles are on here ([FedConfig.circles]); it stays while one is
    // good. One already linked here as a circle relay is looked at again in place of the old link, which goes.
    // Whose each circle is is asked first (audit of 2026-12-11, M3): of this relay's Files store, or of the rooms' relay.
    var grants = const <String, CircleGrant>{};
    if (url == null && stay && config.circles && hello['grants'] is List) {
      final owners = await _ownersOf(_grantRooms(theirs, hello['grants']));
      if (end.left || !socket.isOpen) return;
      if (_stopped) return no('fed off');
      grants = _goodGrants(theirs, hello['grants'], owners);
    }
    final circle = grants.isNotEmpty;
    if (circle) {
      final others = {for (final l in _circleLinks) if (l.id != theirs) l.id};
      if (others.length >= config.circleLimits.all) return no('circles full');
    }
    if (!_room()) return no('busy');
    final sign = _sign(answerBytes(c: c, dialler: theirs, answerer: id, dialled: config.publicHub));
    // A relay with no address that asked to stay is told whether it may (`"stay": true`): its people are reached over
    // this link only where it may, and its keeper's app says so either way. Nothing is said to anyone else. A circle
    // relay is told it stays as one (`"standing": "circle"`).
    final standing = url == null && stay && (circle || _mayStand(theirs));
    // A relay with no address that asks to share with everyone (public_relays.dart): watched, admitted or not taken,
    // by what this relay has seen of it, never by what it says. Being public stands for nobody: it is never anyone's
    // home relay, and nobody's packets are passed to it as theirs ([standing] is its own matter). A circle relay that
    // shares too is told it stands as a circle relay, and what its sharing is in the answer's other fields.
    final pub = url == null && hello['public'] == true && config.public.on ? publicBook.hello(theirs, end.from) : null;
    try {
      socket.add(jsonEncode({'ok': true, 'fed': 1, 'id': id, 'key': base64Encode(key), 'sig': base64Encode(sign), if (standing) 'stay': true, if (circle) 'standing': 'circle' else if (pub != null && pub.admitted) 'standing': 'public', ...?pub?.answer}));
    } catch (_) {}
    final link = _Link(socket, theirs, k, url, _now(), outbound: false, standing: standing, circle: circle)
      ..wantsStay = url == null && stay
      ..public = pub?.watched ?? false;
    if (circle) {
      for (final old in _circleLinks.where((l) => l.id == theirs).toList()) {
        old.socket.close(1000, 'again');
        _lost(old);
      }
      _setGrants(link, grants);
    }
    _links.add(link);
    end.link = link;
    _say('linked with ${link.id.substring(0, 6)} (it dialled${link.standing ? ', and stays' : ''}${pub == null ? '' : ', public: ${pub.state}'})');
    _linked(link);
  }

  // --- rooms kept on one relay ([FedConfig.roomHome]) ----------------------------------------------------------------

  /// Told by the hub: on the rooms' relay, what a connection on another relay said about rooms (by that relay's link's
  /// number and the connection's there) and that it closed, and that a link with such a relay closed; on the relay
  /// someone is on, what the rooms' relay says back to one of its connections, and that the link to it came or went.
  void Function(int link, int u, String id, String device, Object data) onGuest = (_, _, _, _, _) {};
  void Function(int link, int u) onGuestGone = (_, _) {};
  void Function(int link) onGuestsGone = (_) {};
  void Function(int u, Object data) onRoomBack = (_, _) {};
  void Function() onRoomHome = () {};

  /// The open link to the rooms' relay, the newest; null where there is none, or none is up.
  _Link? get _homeLink {
    if (config.roomHome.isEmpty) return null;
    for (final l in _links.reversed) {
      if (l.url == config.roomHome && l.socket.isOpen) return l;
    }
    return null;
  }

  /// Whether this relay's people's rooms are on another relay that is linked now: what they say of rooms goes there.
  bool get roomsAway => _homeLink != null;

  /// The number of the link to the rooms' relay a connection signing in now goes there over; null where none is up.
  ///
  /// Two relays that keep each other each dial the other, so there are two links between them, made at different
  /// moments and lost at different moments. The rooms' relay holds a connection under the link it first spoke over
  /// ([onGuest]), so everything a connection says goes over that one link for as long as it is connected ([roomTo]), and
  /// the hub closes it where that link goes ([homeLinkOpen]). Before, each word went over whichever link was newest: a
  /// second link made after someone joined took what they said to the rooms' relay as a stranger in no room, and it
  /// reached nobody, while they went on hearing the room (Matt, 2026-12-07: "sending messages in general on one device
  /// from NJ relay and not seeing it show up on another device on the NJ relay").
  int? get homeLinkNumber => _homeLink?.n;

  /// Whether the link numbered [n] is one to the rooms' relay and up.
  bool homeLinkOpen(int n) => config.roomHome.isNotEmpty && _links.any((l) => l.n == n && l.url == config.roomHome && l.socket.isOpen);

  _Link? _homeLinkNumbered(int n) {
    if (config.roomHome.isEmpty) return null;
    for (final l in _links) {
      if (l.n == n && l.url == config.roomHome && l.socket.isOpen) return l;
    }
    return null;
  }

  /// Whether the link numbered [n] is up, for a connection on it ([onGuest]).
  bool guestLinkOpen(int n) => _links.any((l) => l.n == n && l.socket.isOpen);

  /// How the words that open a connection on the rooms' relay begin (hub.dart writes them, `present` first).
  static const _present = '{"present":true';

  /// What stands for [place] in what this relay says to the rooms' relay: 16 hex digits of the SHA-256 of a secret made
  /// as this relay starts, then the place. The same place gives the same mark until this relay starts again; nobody
  /// without the secret can tell which address it is, or try addresses against it.
  String placeMark(String place) => hexOf(sha256([..._placeSecret, ...utf8.encode(place)]).sublist(0, 8));
  late final List<int> _placeSecret = [for (var i = 0; i < 32; i++) _random.nextInt(256)];

  static List<int> _said(Object data) => data is String ? [0, ...utf8.encode(data)] : [1, ...(data as List<int>)];
  static Object? _unsaid(List<int> bytes) {
    if (bytes.isEmpty) return null;
    if (bytes[0] == 1) return Uint8List.fromList(bytes.sublist(1));
    try {
      return bytes[0] == 0 ? utf8.decode(bytes.sublist(1)) : null;
    } catch (_) {
      return null;
    }
  }

  static List<int> _u(int u) => [(u >> 24) & 255, (u >> 16) & 255, (u >> 8) & 255, u & 255];
  static int _uOf(List<int> b) => (b[1] << 24) | (b[2] << 16) | (b[3] << 8) | b[4];

  /// What the connection numbered [u] here ([id], its [device]) said about rooms, sent to the rooms' relay over the
  /// link numbered [over], the one it signed in over ([homeLinkNumber]). False where that link is gone.
  ///
  /// [place] is the place that connection is counted by here ([Hub.placeOf]). The rooms' relay sees every such
  /// connection as coming from this relay, and so could hold none of them to what one place may do there (audit of
  /// 2026-12-11): what opens the connection there (`{"present": true, ...}`) carries `g`, [placeMark] of the place, so
  /// the rooms' relay can tell this relay's places apart without learning anyone's address. A rooms' relay from before
  /// reads past it.
  bool roomTo(int u, String id, String device, Object data, {required int over, String place = ''}) {
    final link = _homeLinkNumbered(over);
    if (link == null) return false;
    final dev = utf8.encode(device);
    if (dev.length > 255) return false;
    if (place.isNotEmpty && data is String && data.startsWith(_present) && data.length <= 4096) {
      try {
        data = jsonEncode({...(jsonDecode(data) as Map), 'g': placeMark(place)});
      } catch (_) {}
    }
    try {
      link.socket.add(Uint8List.fromList([roomOut, ..._u(u), ..._unhex(id), dev.length, ...dev, ..._said(data)]));
      link.used = _now();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The connection numbered [u] here closed: the rooms' relay lets it go.
  void roomEnded(int u, {required int over}) {
    final link = _homeLinkNumbered(over);
    if (link == null) return;
    try {
      link.socket.add(Uint8List.fromList([roomGone, ..._u(u)]));
    } catch (_) {}
  }

  /// Says [data] to the connection numbered [u] on the relay linked by link [n].
  void roomBackTo(int n, int u, Object data) {
    for (final l in _links) {
      if (l.n != n || !l.socket.isOpen) continue;
      try {
        l.socket.add(Uint8List.fromList([roomBack, ..._u(u), ..._said(data)]));
        l.used = _now();
      } catch (_) {}
      return;
    }
  }

  /// A room frame on [link]: from a relay this one keeps linked (its people's rooms are here), or back from the rooms'
  /// relay. From anyone else it is passed over: a relay that proves only its key could say anyone is anyone.
  void _roomFrame(_Link link, List<int> data) {
    if (data.length < 5) return;
    final u = _uOf(data);
    if (data[0] == roomBack) {
      if (config.roomHome.isEmpty || link.url != config.roomHome) return;
      final said = _unsaid(data.sublist(5));
      if (said != null) onRoomBack(u, said);
      return;
    }
    if (!_kept(link)) return;
    link.used = _now();
    if (data[0] == roomGone) return onGuestGone(link.n, u);
    if (data.length < 22) return;
    final id = hexOf(data.sublist(5, 21));
    final len = data[21];
    if (data.length < 22 + len) return;
    String device;
    try {
      device = utf8.decode(data.sublist(22, 22 + len));
    } catch (_) {
      return;
    }
    final said = _unsaid(data.sublist(22 + len));
    if (said == null) return;
    // Where it is from, for the hub to count it by: the relay it is on, then the mark that relay gave its place
    // (`g`, in the words that open the connection: [roomTo]); nothing after the `|` where it gave none (a relay from
    // before, or words that open nothing), which the hub takes as a place it doesn't know.
    var place = '${link.id}|';
    if (said is String && said.startsWith(_present) && said.length <= 4096) {
      try {
        final g = (jsonDecode(said) as Map)['g'];
        if (_hex(g, 16)) place = '${link.id}|$g';
      } catch (_) {}
    }
    // A hub that takes the place takes it by name (`{String place}`); one from before is told as before.
    final told = onGuest;
    if (told is void Function(int, int, String, String, Object, {String place})) {
      told(link.n, u, id, device, said, place: place);
    } else {
      told(link.n, u, id, device, said);
    }
  }

  // --- what a linked relay says ---------------------------------------------------------------------------------------

  /// Whether [link]'s relay speaks for [from]: their home record names it. A relay's own address ([_Link.url], which
  /// this relay has seen its key at), its name where it is one hosted from an app, or the relay such a one stays
  /// linked to. The relay this one itself stays linked to is believed as an app believes its relay.
  bool _speaksFor(_Link link, String from) {
    if (link.isVia && _hosted) return true;
    final rec = homes.of(from);
    if (rec == null) return false;
    for (final a in rec.addresses) {
      if (a.url != null) {
        if (link.url != null && a.url == link.url) return true;
      } else if (a.relay == link.id || (a.via != null && link.url != null && a.via == link.url)) {
        return true;
      }
    }
    return false;
  }

  /// Something a linked relay said: a packet passed here (binary, [_took]), its answer to one sent it (`ack` or `nak`,
  /// [_answered]), a ping, a record it gives (`fed: home`), or a username asked or answered (`fed: whois`).
  void _heard(_Link link, Object? data) {
    link.heardAt = _now();
    // Far past anything a link carries: not a relay that keeps the rules, and nothing more is read from it. What an app
    // says to its own relay goes over the link whole, and back ([roomTo], `roomBack`): up to what the hub reads from an
    // app (Hub.maxMessage), a megabyte. Held to a packet's 64 KB it closed the link under an app's longer words, its
    // password's backup (Matt, 2026-12-09: "When trying to set a password on a new account it says "The relay server
    // did not answer.""), dropping every room of that relay's people and answering nothing.
    final most = data is List<int> && data.isNotEmpty && (data[0] == roomOut || data[0] == roomBack) ? roomFrameMost : Hub.maxPacket + 256;
    if ((data is List<int> && data.length > most) || (data is String && data.length > (_publicLink(link) || _circleLink(link) ? publicFrameMost : 65536))) {
      link.socket.close(WebSocketStatus.messageTooBig, 'too big');
      return _lost(link);
    }
    if (data is List<int>) {
      if (data.isEmpty) return;
      // Before the packet: the kind (1 byte), its number (4), who it is for and from (16 each), 37 in all; a `[6]`
      // has the name of the relay linked to this one (16) after them.
      if (data[0] == toRelay) return _took(link, data, 37, null);
      if (data[0] == roomOut || data[0] == roomGone || data[0] == roomBack) return _roomFrame(link, data);
      if (data[0] == toRelayVia && data.length > 53) return _took(link, data, 53, hexOf(data.sublist(37, 53)));
      if ((data[0] == HopLinks.hopData || data[0] == HopLinks.hopAck) && _carriesHops(link)) return hops.frame(link, data);
      return;
    }
    Map? m;
    try {
      // A circle relay's grants may be longer than anything else said on a link (an admin's carries the roster).
      if (data is String && (data.length <= 8192 || (link.circle && data.startsWith('{"t":"grants"')) || _publicLink(link) || _circleLink(link))) m = jsonDecode(data) as Map;
    } catch (_) {}
    if (m == null) return;
    if (m['t'] is String) return _publicLink(link) && _publicFrame(link, m) ? _publicSaid(link, m) : _circleSaid(link, m);
    if (m.containsKey('ack') || m.containsKey('nak')) return _answered(link, m);
    if (m.containsKey('pong')) {
      // The answer to a ping this relay sent on a link it keeps ([tick]): how long the way there and back took.
      final p = m['pong'];
      if (p is int && p == link.pingSent) {
        link.ms = _now().difference(DateTime.fromMillisecondsSinceEpoch(p)).inMilliseconds;
        link.pingSent = null;
        link.pongAt = _now();
      }
      return;
    }
    if (m.containsKey('ping')) {
      // A link kept open says so now and then: answered where it is a small number and not too often.
      final p = m['ping'];
      if ((p is int || (p is String && p.length <= 32)) && link.pings.take(_now(), const Duration(minutes: 1), 60)) _tell(link, {'pong': p});
      return;
    }
    final who = _whoOf(link);
    switch (m['fed']) {
      case 'room-owner':
        // Whose a circle's room is (audit of 2026-12-11, M3): asked of the rooms' relay by a relay it keeps, or its
        // answer to what this relay asked it.
        if (m['rooms'] != null) return _ownersAsked(link, m);
        final owners = m['owners'];
        if (config.roomHome.isNotEmpty && link.url == config.roomHome && owners is Map) _ownerAsks.remove(m['q'])?.complete(owners);
      case 'move':
        // A move another relay took. From one this relay keeps linked (Uplink's own), all of it as it says; from any
        // other, its statements alone, under that relay's count of records (each costs two signatures checked).
        final trusted = _kept(link);
        final entry = m['entry'];
        if (!trusted && !_mayTakeMove(link, who, entry)) return;
        link.used = _now();
        if (!trusted) return _takeStranger(entry as Map, who);
        _moves?.merge(entry, trusted: true, authority: config.roomHome.isNotEmpty && link.url == config.roomHome, from: who);
        final old = entry is Map && entry['move'] is Map ? (entry['move'] as Map)['o'] : null;
        if (old is String) _strangerMoves.remove(old);
      case 'home':
        // A record it gives: to show whom it speaks for, or where someone lives. Checked like any other, under that
        // relay's own counts; one too many to check just now is remembered, so a packet from them is answered busy.
        final meter = _meter(who);
        if (!meter.records.take(_now(), const Duration(minutes: 1), recordsAMinute)) return;
        final rec = m['rec'];
        final took = _takeRecord(rec, from: 'relay:$who', perHour: link.url != null ? checksAnHour * 10 : checksAnHour);
        if (took == 'busy' && rec is Map && rec['a'] is String) {
          link.busyFor.add(rec['a'] as String);
          while (link.busyFor.length > 1000) {
            link.busyFor.remove(link.busyFor.first);
          }
        } else if (rec is Map) {
          link.busyFor.remove(rec['a']);
        }
      case 'whois':
        final q = m['q'];
        if (m['name'] is String) {
          // It asks who has a username here.
          if (q is! int) return;
          if (!_meter(who).lookups.take(_now(), const Duration(hours: 1), config.lookupsAnHour)) return _tell(link, {'fed': 'whois', 'q': q, 'none': true, 'why': 'busy'});
          link.used = _now();
          // This relay's usernames are held by the one directory: asked of it, and its answer given as this relay's.
          if (_dirAway) {
            return _askDirectory(m['name'] as String, (a) {
              _tell(link, a['none'] == true ? {'fed': 'whois', 'q': q, 'none': true, if (_whys.contains(a['why'])) 'why': a['why']} : {'fed': 'whois', 'q': q, 'id': a['id'], 'key': a['key'], 'home': ?a['home']});
            });
          }
          final found = _handles?.holder(m['name'] as String);
          _tell(link, found == null ? {'fed': 'whois', 'q': q, 'none': true} : {'fed': 'whois', 'q': q, 'id': found.id, 'key': found.key, 'home': ?homes.of(found.id)?.toJson()});
        } else {
          // It answers one this relay asked: only on a link this relay dialled, as it was asked.
          link.asked.remove(q)?.answer(m);
          for (final peer in _peers.values) {
            peer.asks.removeWhere((a) => a.done);
          }
        }
      case 'dir':
        final q = m['q'];
        if (q is! int) return;
        final asked = m['said'];
        if (asked is Map) return _dirFromRelay(link, q, asked);
        // Its answer to one this relay passed on.
        link.asked.remove(q)?.answer(m);
        for (final peer in _peers.values) {
          peer.asks.removeWhere((a) => a.done);
        }
    }
  }

  // --- the one username directory (FedConfig.dirVia, FedConfig.dirFor) --------------------------------------------

  /// The username messages passed on to the one directory.
  static const dirMessages = {'claim', 'release', 'name', 'whois'};

  /// How long a holder the directory named is remembered here, to answer `whois` with while it can't be reached.
  static const dirRemembered = Duration(hours: 1);
  final Map<String, ({Map<String, Object?> answer, DateTime at})> _dirSeen = {};

  /// Whether this relay's usernames are held by the one directory, elsewhere ([FedConfig.dirVia]).
  bool get _dirAway => on && config.dirVia.isNotEmpty && !_isSelfUrl(config.dirVia);

  /// Asks the one directory, relay to relay, who holds [name] there (found in the app's live end-to-end run,
  /// 2026-12-10: Frankfurt asking New Jersey of a username claimed on New Jersey was told nobody has it, New Jersey's
  /// usernames being held on the box): [done] with `{id, key, home?}` (the record, where the directory gave one that is
  /// theirs, kept here too) or `{none: true, why?}`. A holder the directory named in the last [dirRemembered] answers
  /// while it can't be reached.
  void _askDirectory(String name, void Function(Map<String, Object?>) done) {
    final tidy = Handles.goodName(name) ? Handles.tidyName(name) : null;
    if (tidy == null) return done({'none': true});
    void down() {
      final seen = _dirSeen[tidy];
      if (seen != null && _now().difference(seen.at) < dirRemembered && seen.answer['id'] is String) {
        return done({'id': seen.answer['id'], 'key': seen.answer['key'], 'home': ?homes.of(seen.answer['id'] as String)?.toJson()});
      }
      done({'none': true, 'why': 'down'});
    }

    final url = config.dirVia;
    if (_stopped || _deadNow(url)) return down();
    var peer = _peers['u:$url'];
    if (peer == null) {
      peer = _peerAt(url);
      if (peer == null) return down();
    }
    if (_refusedNow(peer) || peer.asks.length >= asksWaiting) return down();
    peer.asks.add(_Ask(tidy, _now(), (m) {
      final id = m['id'], key = m['key'];
      if (m['none'] == true || id is! String || key is! String) return m['why'] == 'down' ? down() : done({'none': true, 'why': ?m['why']});
      // Nothing is taken on the directory's say-so but which key holds the name: it must be a key, and the name its.
      try {
        final k = base64Decode(key);
        if (!P256.isKey(k) || Hub.nameOf(k) != id) return done({'none': true});
      } catch (_) {
        return done({'none': true});
      }
      Map<String, Object>? home;
      final rec = m['home'];
      if (rec is Map && rec['a'] == id && rec['k'] == key) {
        final took = _takeRecord(rec, from: 'relay:u:$url', perHour: checksAnHour * 10);
        if (took == 'kept' || took == 'held') home = homes.of(id)?.toJson();
      }
      final out = <String, Object?>{'dir': 'whois', 'name': tidy, 'id': id, 'key': key, 'home': ?home};
      _dirSeen[tidy] = (answer: out, at: _now());
      while (_dirSeen.length > 5000) {
        _dirSeen.remove(_dirSeen.keys.first);
      }
      done({'id': id, 'key': key, 'home': ?home});
    }));
    peer.lastUsed = _now();
    _pump(peer);
  }

  /// Whether what an app said goes to the one directory: this relay's usernames are held there, and it is one of
  /// [dirMessages] (a `whois` with `at` asks a relay by name, as before: [takes]).
  bool passes(Map said) => on && config.dirVia.isNotEmpty && !_isSelfUrl(config.dirVia) && dirMessages.contains(said['dir']) && !(said['dir'] == 'whois' && said['at'] is String);

  /// Passes [said], from the install [asker] signed in here, on to the one directory, with the key it proved here
  /// ([key]) and its home record where this relay holds one, and tells it the answer. While the directory can't be
  /// reached: a `whois` is answered with what it said in the last [dirRemembered], else `none` and `why: down`; a
  /// claim, a release or a `name` is refused, never taken here, so no two people come to hold one name.
  void passDir(String asker, Map said, void Function(Map<String, Object?>) tell, {String? key, String place = ''}) {
    final dir = said['dir'] as String;
    final name = said['name'];
    final tidy = name is String && Handles.goodName(name) ? Handles.tidyName(name) : null;
    void down() {
      if (dir == 'whois') {
        final seen = tidy == null ? null : _dirSeen[tidy];
        if (seen != null && _now().difference(seen.at) < dirRemembered) return tell(seen.answer);
        return tell({'dir': 'whois', 'name': tidy ?? name, 'none': true, 'why': 'down'});
      }
      tell({'dir': 'err', 'about': dir, 'err': "Uplink's usernames can't be reached just now. Try again in a moment."});
    }

    if (dir == 'whois' && tidy == null) return tell({'dir': 'whois', 'name': name, 'none': true});
    final url = config.dirVia;
    if (_stopped || _deadNow(url)) return down();
    var peer = _peers['u:$url'];
    if (peer == null) {
      peer = _peerAt(url);
      if (peer == null) return down();
    }
    if (_refusedNow(peer) || peer.asks.length >= asksWaiting) return down();
    final body = <String, Object?>{
      'dir': dir,
      'from': asker,
      'name': ?tidy,
      'key': ?key,
      'home': ?homes.of(asker)?.toJson(),
    };
    peer.asks.add(_Ask(tidy ?? '', _now(), (m) {
      final ans = m['ans'];
      if (ans is! Map) return down();
      final out = Map<String, Object?>.from(ans);
      if (out['dir'] == 'whois' && out['id'] is String && out['key'] is String) {
        // Their record, where the directory gave one that is theirs: kept here too, so a packet to them can be routed.
        final rec = out['home'];
        if (rec is Map && rec['a'] == out['id'] && rec['k'] == out['key']) {
          final took = _takeRecord(rec, from: 'relay:u:$url', perHour: checksAnHour * 10);
          if (took != 'kept' && took != 'held') out.remove('home');
        } else {
          out.remove('home');
        }
        if (tidy != null) {
          _dirSeen[tidy] = (answer: out, at: _now());
          while (_dirSeen.length > 5000) {
            _dirSeen.remove(_dirSeen.keys.first);
          }
        }
      }
      tell(out);
    }, dir: body));
    peer.lastUsed = _now();
    _pump(peer);
  }

  /// A username message one of [FedConfig.dirFor] passed on for one of its people: answered here, as if they had said
  /// it to this relay, and the answer sent back on [link]. Taken only from a relay at an address named in
  /// [FedConfig.dirFor] (seen at that address itself); the key must be the one their name is made from; and where a
  /// home record of theirs is known (given with it, or held here), it must name that relay, as a packet from them
  /// must ([_speaksFor]).
  void _dirFromRelay(_Link link, int q, Map said) {
    void answer(Map<String, Object?> m) => _tell(link, {'fed': 'dir', 'q': q, 'ans': m});
    final dir = said['dir'], from = said['from'];
    if (dir is! String || !dirMessages.contains(dir)) return;
    final h = _handles;
    if (h == null || link.url == null || !config.dirFor.contains(link.url)) {
      return answer({'dir': 'err', 'about': dir, 'err': 'This relay keeps no usernames for yours.'});
    }
    if (from is! String || !FedConfig._relayName.hasMatch(from)) return answer({'dir': 'err', 'about': dir, 'err': 'bad'});
    link.used = _now();
    final key = said['key'];
    String? proved;
    if (key is String) {
      try {
        final k = base64Decode(key);
        if (P256.isKey(k) && Hub.nameOf(k) == from) proved = key;
      } catch (_) {}
    }
    final rec = said['home'];
    if (rec is Map && rec['a'] == from) _takeRecord(rec, from: 'relay:u:${link.url}', perHour: checksAnHour * 10);
    if ((dir == 'claim' || dir == 'release') && homes.of(from) != null && !_speaksFor(link, from)) {
      return answer({'dir': 'err', 'about': dir, 'err': 'Your relay does not speak for you here. Connect again, then try.'});
    }
    final asked = <String, Object?>{'dir': dir, 'name': ?said['name']};
    unawaited(h.said(from, asked, (m) => answer(dir == 'whois' ? withHome(m) : m), dir == 'claim' ? proved : null));
  }

  /// A packet another relay passed here: `[5][number][to][from][packet]`, or `[6]` with the name of a relay linked
  /// to this one before the packet ([relay]).
  void _took(_Link link, List<int> data, int head, String? relay) {
    if (data.length <= head) return;
    final n = ByteData.sublistView(Uint8List.fromList(data.sublist(1, 5))).getUint32(0);
    void nak(String why) => _tell(link, {'nak': n, 'err': why});
    final now = _now();
    final meter = _meter(_whoOf(link));
    if (!meter.packets.take(now, const Duration(minutes: 1), config.packetsAMinute) || !meter.bytes.take(now, const Duration(days: 1), config.bytesADay, by: data.length)) return nak('limit');
    if (data.length - head > Hub.maxPacket + 32) return nak('big');
    final to = hexOf(data.sublist(5, 21)), from = hexOf(data.sublist(21, 37));
    // An identity that moved: nothing is kept for it, and the relay that passed it is told the move first, so it can
    // tell its sender (`retired`). Nothing is taken from it either, whoever passes it on.
    final moves = _moves;
    if (moves != null && moves.retired(to)) {
      // (One this relay has only from a relay it doesn't keep is not said to one it does: [_moveGiven].)
      if (!_kept(link) || _moveGiven(to) != null) _tell(link, {'fed': 'move', 'entry': moves.of(to)!.toJson()..remove('holder')});
      return nak('retired');
    }
    if (moves != null && moves.retired(from)) return nak('refused');
    // A relay speaks only for its own people; where this relay was too busy to check the record it gave a moment ago,
    // it is told to wait and send again.
    if (!_speaksFor(link, from)) return nak(link.busyFor.contains(from) ? 'busy' : 'home');
    link.used = now;
    final packet = data.sublist(head);
    // Taken, or why not: whether they are connected here is not told to another relay (someone may have chosen not to
    // be seen, and a stranger anywhere can send them a packet).
    void answer(bool? here, [String? err]) => err != null ? nak(err) : _tell(link, {'ack': n});
    if (relay != null) {
      // For someone on a relay linked to this one, as their record must say, where that relay may stay: over that
      // link, or kept for it. Never to a relay this one would have to dial.
      if (!_mayStand(relay)) return nak('far');
      final rec = homes.of(to);
      if (rec == null || !rec.addresses.any((a) => a.relay == relay && a.via != null && _isSelfUrl(a.via!))) return nak('to');
      // No more than a quarter of the relays this one waits on are ones another relay named.
      if (!_peers.containsKey('r:$relay') && _peers.keys.where((k) => k.startsWith('r:')).length >= maxPeers ~/ 4) return nak('full');
      final peer = _peerNamed(relay);
      if (peer == null) return nak('full');
      final out = _Out(peer, toRelay, to, from, null, Uint8List.fromList(packet), now, answer, forOthers: true);
      final why = _enqueue(peer, out);
      if (why != null) return nak(why == 'busy' ? 'full' : why);
      return _pump(peer);
    }
    if (!_isHere(to)) {
      final rec = homes.of(to);
      if (rec != null && !rec.addresses.any(_isSelf)) {
        // They live elsewhere, by the record held here. From a relay that stays linked to this one, for its own
        // people who name this relay as their way out: passed on, as for someone signed in here.
        final theirs = homes.of(from);
        if (link.standing && theirs != null && theirs.addresses.any((a) => a.relay == link.id && a.via != null && _isSelfUrl(a.via!))) {
          final target = _targetOf(rec, forStanding: true);
          if (target != null && _send(target, to, from, packet, answer, forStanding: true)) return;
        } else if (!(link.isVia && _hosted)) {
          // From any other relay it goes no further: that relay is told where they live now, and routes it itself.
          _give(link, to, again: true);
          return nak('moved');
        }
      } else if (!_knows(to)) {
        // Nobody of that name has signed in here: nothing is kept for a name a stranger made up.
        return nak('to');
      }
    }
    // Handed to their devices here or kept for them, exactly as one from a connection here.
    onCarried?.call(link.id, packet.length + perPacket, from);
    final did = _deliver(to, from, packet);
    answer(did, did == null ? 'full' : null);
  }

  // --- what is due --------------------------------------------------------------------------------------------------

  /// Does what the clock says is due: tells senders whose packets have waited [answerWithin] that they are kept (for a
  /// relay linked with before), lets go of what waited [queueFor], gives up on an address never linked with after
  /// [neverLinkedFor], closes links nothing has crossed for [idleFor] and hellos that never finished, and dials again
  /// the relays that are due. The relay calls it once a second ([start]); a test calls it itself.
  void tick() {
    final now = _now();
    for (final hello in _hellosOut.toList()) {
      if (!hello.done && !now.isBefore(hello.deadline)) hello.socket.close(1000, 'slow');
    }
    for (final look in _looks.toList()) {
      if (!now.isBefore(look.deadline)) look.socket.close(1000, 'slow');
    }
    for (final link in _links.toList()) {
      if (!link.socket.isOpen) {
        _lost(link);
        continue;
      }
      final stuck = link.flying.values.any((o) => o.sentAt != null && now.difference(o.sentAt!) >= stuckAfter);
      final idle = !link.standing && !link.public && !link.isVia && !_kept(link) && link.flying.isEmpty && link.asked.isEmpty && now.difference(link.used) >= idleFor;
      if (stuck || idle) {
        link.socket.close(1000, stuck ? 'stuck' : 'idle');
        _lost(link);
      }
      for (final ask in link.asked.values.toList()) {
        if (now.difference(ask.at) >= whoisWithin) {
          link.asked.remove(ask.q);
          ask.answer({'none': true, 'why': 'down'});
        }
      }
    }
    for (final peer in _peers.values.toList()) {
      if (!peer.everLinked && peer.url != null && !peer.dialling && _linkFor(peer) == null && (peer.queue.isNotEmpty || peer.asks.isNotEmpty) && now.difference(peer.made) >= neverLinkedFor) {
        _giveUp(peer);
        continue;
      }
      for (final out in peer.queue.toList()) {
        if (now.difference(out.at) >= queueFor) {
          _dequeue(out);
          out.tell(false);
        } else if (!out.answered && peer.everLinked && now.difference(out.at) >= answerWithin) {
          out.tell(null);
        }
      }
      for (final ask in peer.asks.toList()) {
        if (!ask.done && now.difference(ask.at) >= whoisWithin) ask.answer({'none': true, 'why': 'down'});
      }
      peer.asks.removeWhere((a) => a.done);
      if (peer.queue.isNotEmpty || peer.asks.isNotEmpty) {
        _pump(peer);
      } else if (peer.key != 'u:${config.via}' && !peer.dialling && _linkFor(peer) == null && now.difference(peer.lastUsed) >= const Duration(hours: 1)) {
        _peers.remove(peer.key);
      }
    }
    // Circle relays' grants as they run out: a link left with none is dropped. On a circle relay, its own grants read
    // again where they changed.
    if (config.circles) {
      final ms = now.millisecondsSinceEpoch;
      for (final link in _circleLinks.toList()) {
        if (link.grants.values.any((g) => g.until <= ms)) _setGrants(link, {...link.grants}..removeWhere((_, g) => g.until <= ms));
      }
      _circleUntil.removeWhere((_, until) => until <= ms);
      _withdrawn.removeWhere((_, until) => until <= ms);
    }
    if (on) _lookAtGrants(now);
    hops.tick();
    // A circle relay (or one managed from another device) behind CGNAT: its links to the official relays pinged, so
    // CGNAT keeps them, and one gone quiet closed, to be dialled again below (grants shown again in its hello).
    if (on && config.publicHub.isEmpty && (_circle || manage.managers.isNotEmpty) && !_stopped) {
      for (final link in _links.toList()) {
        if (!link.outbound || !(link.isVia || _kept(link))) continue;
        if (now.difference(link.heardAt) >= quietFor) {
          _say('link with ${link.id.substring(0, 6)} went quiet: dialling again');
          link.socket.close(1000, 'quiet');
          _lost(link);
          continue;
        }
        if (link.isVia && !_kept(link) && (link.pingAt == null || now.difference(link.pingAt!) >= pingEvery)) {
          link.pingAt = now;
          link.pingSent = now.millisecondsSinceEpoch;
          _tell(link, {'ping': link.pingSent});
        }
      }
    }
    for (final e in _managing.entries.toList()) {
      if (now.difference(e.value.at) >= manageWithin || !e.value.link.socket.isOpen) {
        _managing.remove(e.key);
        e.value.tell({'dir': 'relay-manage', 'relay': e.value.link.id, 'ok': false, 'err': 'down'});
      }
    }
    // The relay this one stays linked to: dialled whenever the link is not up.
    if (on && config.via.isNotEmpty && !_stopped) {
      final via = _peerAt(config.via);
      if (via != null && _linkFor(via) == null) _wantLink(via);
    }
    // The relays kept linked (GHOST_FED_KEEP): each dialled whenever its link is down, and pinged every pingEvery.
    // A circle relay keeps them too, staying with each, and so does a relay with no address that shares with everyone.
    if (on && (config.publicHub.isNotEmpty || _circle || _sharesPublic) && !_stopped) {
      for (final url in config.keep) {
        if (_isSelfUrl(url)) continue;
        final peer = _peerAt(url);
        if (peer == null) continue;
        peer.lastUsed = now;
        final link = _linkFor(peer);
        if (link == null) {
          _wantLink(peer);
        } else if (link.pingAt == null || now.difference(link.pingAt!) >= pingEvery) {
          link.pingAt = now;
          link.pingSent = now.millisecondsSinceEpoch;
          _tell(link, {'ping': link.pingSent});
        }
      }
    }
    _tickPublic(now);
    _selfUrls.removeWhere((_, at) => now.difference(at) >= believedFor);
    _seenAt.removeWhere((_, seen) => now.difference(seen.at) >= believedFor);
    _dead.removeWhere((_, until) => !now.isBefore(until));
    _lookedNo.removeWhere((_, at) => now.difference(at) >= lookedNoFor);
    _linkedOnce.removeWhere((_, at) => now.difference(at) >= const Duration(days: 30));
    _checks.removeWhere((_, c) => c.hour.over(now, const Duration(hours: 1)));
    _lookups.removeWhere((_, c) => c.over(now, const Duration(hours: 1)));
    _meters.removeWhere((_, m) => m.over(now));
    _senders.removeWhere((_, s) => s.over(now));
  }
}

/// So many in a stretch of time, counted from the first: [take] says whether there is room for one more.
class _Count {
  DateTime? _since;
  int _n = 0;

  /// Counts [by] more where that keeps it to [most] in [every]; a stretch that has ended starts again from [now].
  bool take(DateTime now, Duration every, int most, {int by = 1}) {
    if (over(now, every)) {
      _since = now;
      _n = 0;
    }
    if (_n + by > most) return false;
    _n += by;
    return true;
  }

  /// Gives back the one just taken (it was refused elsewhere, and cost nothing).
  void back([int by = 1]) => _n = max(0, _n - by);

  /// Whether the stretch it was counting in has ended.
  bool over(DateTime now, Duration every) => _since == null || now.difference(_since!) >= every;
}

/// The record checks one giver has had: this hour, and this second.
class _Checks {
  final hour = _Count();
  final second = _Count();

  /// The records of other relays' people, new to this relay, it has given lately ([Federation._othersShare]).
  final others = _Count();
}

/// What one linked relay (by [Federation._whoOf]) has sent lately.
class _Meter {
  final packets = _Count();
  final bytes = _Count();
  final lookups = _Count();
  final records = _Count();
  final hellos = _Count();

  /// Whether nothing is being counted for it any more.
  bool over(DateTime now) => packets.over(now, const Duration(minutes: 1)) && bytes.over(now, const Duration(days: 1)) && lookups.over(now, const Duration(hours: 1)) && records.over(now, const Duration(minutes: 1)) && hellos.over(now, const Duration(minutes: 1));
}

/// What one install signed in here has sent across relays lately, and how many relays it has made this one dial.
class _Sender {
  final packets = _Count();
  final bytes = _Count();
  final relays = _Count();

  /// Whether nothing is being counted for it any more.
  bool over(DateTime now) => packets.over(now, const Duration(minutes: 1)) && bytes.over(now, const Duration(days: 1)) && relays.over(now, const Duration(hours: 1));
}

/// So many packets and bytes of a queue that are one person's.
class _Share {
  int n = 0;
  int bytes = 0;

  void add(int size) {
    n++;
    bytes += size;
  }

  /// Takes one of [size] off; true where nothing is left.
  bool take(int size) {
    n--;
    bytes -= size;
    return n <= 0;
  }
}

/// Where a packet goes ([Federation._targetOf]): a relay's address, or a relay that stays linked to this one by its
/// name; or nowhere this relay passes to ([far]).
class _Target {
  const _Target({this.url, this.named, this.kind = Federation.toRelay, this.relay}) : far = false;
  const _Target._far()
      : url = null,
        named = null,
        kind = 0,
        relay = null,
        far = true;
  static const nowhere = _Target._far();

  /// The address to pass it to, or ([named]) the name of a relay that stays linked here; [kind] is the frame's first
  /// byte, and [relay] the hosted relay a `[6]` names.
  final String? url;
  final String? named;
  final int kind;
  final String? relay;
  final bool far;
}

/// A link with another relay, proven: whichever of the two dialled.
class _Link implements HopWire {
  _Link(this.socket, this.id, this.key, this.url, this.used, {required this.outbound, this.standing = false, this.isVia = false, this.circle = false}) : n = ++_made;
  final HubSocket socket;

  @override
  void add(Object data) => socket.add(data);
  @override
  bool get isOpen => socket.isOpen;
  @override
  bool get dialler => outbound;

  /// A circle relay that stays while it shows a good grant, and those grants by the circle's room hash (on the
  /// official relay it dialled).
  final bool circle;
  final Map<String, CircleGrant> grants = {};

  /// The `grants` frames it has said lately ([Federation.grantsAMinute]).
  final grantsSaid = _Count();

  /// On the circle relay: the relay it dialled said it stays as one (`"standing": "circle"`).
  bool circleStays = false;

  /// It dialled with no address and asked to stay (whether or not it may): requests from its managers go over it.
  bool wantsStay = false;

  /// When it last said anything: a circle relay's link quiet for [Federation.quietFor] is taken for dead (behind
  /// CGNAT a link can go without either end being told) and dialled again.
  late DateTime heardAt = used;

  /// Its number among the links this program made: what the hub knows it by for the rooms it holds for another relay.
  final int n;
  static int _made = 0;

  /// The other relay's name and key, as it proved them.
  final String id;
  final List<int> key;

  /// Its hub's address, where this relay has seen that key there itself; null for a relay with none.
  final String? url;

  /// Whether this relay dialled it: only such a link carries what is for an address ([Federation._linkFor]).
  final bool outbound;

  /// It dialled this relay with no address of its own, to stay, and may: its people are reached over this link.
  final bool standing;

  /// The relay this one stays linked to (`GHOST_FED_VIA`).
  final bool isVia;

  /// When something last crossed it, and the last number given to a packet or a question on it.
  DateTime used;
  int seq = 0;

  /// What was sent on it and is not answered yet, by its number.
  final Map<int, _Out> flying = {};

  /// The names asked on it and not answered yet, by their number.
  final Map<int, _Ask> asked = {};

  /// The records said on it, as `name:count:time`.
  final LinkedHashSet<String> gave = LinkedHashSet();

  /// Those whose record it gave when this relay was too busy to check it: a packet from them is answered `busy`.
  final LinkedHashSet<String> busyFor = LinkedHashSet();

  /// The pings it has had answered lately.
  final pings = _Count();

  /// On a link this relay keeps ([FedConfig.keep]): when it last pinged, the number that ping carried while it is
  /// unanswered, and the last answer's time there and back in milliseconds.
  DateTime? pingAt;
  int? pingSent;

  /// Public relays (public_relays.dart). On an official relay: it asked to share with everyone and is watched or
  /// admitted ([public]), when it last answered a ping, and how much room it said it has left. On the relay sharing:
  /// what the official relay at the other end says of it (`public`, `waiting`, `full`; null where it said nothing),
  /// and until when it is watched. Either end: the frames asked on it and not yet answered, by their `id`.
  bool public = false;
  DateTime? pongAt;
  DateTime? publicRoomAt;
  int? publicLeft;
  String? publicState;
  DateTime? publicUntil;
  int publicSeq = 0;
  final Map<int, Completer<Map?>> publicAsks = {};
  int? ms;
}

/// A relay something waits for: by its hub's address, or for one with no address by its name.
class _Peer {
  _Peer(this.key, {this.url, this.relay, required this.lastUsed, required this.made, this.everLinked = false});
  /// `u:<address>` or `r:<name>`, as [Federation._peers] holds it; its hub's address, and its name once known.
  final String key;
  final Uri? url;
  String? relay;

  /// The packets and the names asked that wait for it, and the queue's bytes as counted ([_Out.size]).
  final Queue<_Out> queue = Queue();
  final List<_Ask> asks = [];
  int bytes = 0;

  /// What waits for it, by whom it is for.
  final Map<String, _Share> byRecipient = {};

  /// A dial is under way; the dials that failed in a row and when it is next tried ([Federation.backoff]); and until
  /// when it is left alone, because it said no or because it said this relay is over its limit.
  bool dialling = false;
  int failures = 0;
  DateTime? nextTry;
  DateTime? refusedUntil;
  DateTime? pausedUntil;

  /// How many times in a row it said this relay was over its limit, and whether one packet goes alone to see.
  int limits = 0;
  bool probing = false;

  /// When something was last sent or asked for it: one nothing has used for an hour is forgotten.
  DateTime lastUsed;

  /// What installs not established here have sent it lately, all together ([Federation.established]).
  final strangerPackets = _Count(), strangerBytes = _Count();

  /// When it was first wanted, and whether this relay has ever linked with that address (lately).
  final DateTime made;
  bool everLinked;

  /// Why the last dial came to nothing, where it did: `down`, or what the relay that answered no said; and whether, at
  /// the last link this relay dialled there to stay, it was told it may ([Federation.viaLink]).
  String? why;
  bool stays = false;

  /// Nothing waits for it and it is not being dialled.
  bool get idle => queue.isEmpty && asks.isEmpty && !dialling;
}

/// A packet on its way to another relay.
class _Out {
  _Out(this.peer, this.kind, this.to, this.from, this.relay, this.packet, this.at, this.answer, {this.forOthers = false});
  final _Peer peer;

  /// Another relay passed it here to be passed on (a `[6]`, or from a relay that stays linked to this one): not from
  /// someone signed in here.
  final bool forOthers;

  /// The frame's first byte ([Federation.toRelay] or [Federation.toRelayVia]), who it is for and from, the hosted
  /// relay a `[6]` names, when it was taken, who is told what became of it, and whether they have been.
  final int kind;
  final String to;
  final String from;
  final String? relay;
  final Uint8List packet;
  final DateTime at;
  final void Function(bool? here, [String? err]) answer;
  bool answered = false;

  /// The link it was sent on, while it waits for that relay's answer, and when.
  _Link? flying;
  DateTime? sentAt;

  /// Refused once for want of a record and sent again with it; and sent to another relay once because the one it went
  /// to said they live elsewhere.
  bool again = false;
  bool rerouted = false;

  /// What it costs held here: its bytes, and what holding any packet costs ([Federation.perPacket]).
  int get size => packet.length + Federation.perPacket;

  /// Tells whoever sent it, once.
  void tell(bool? here, [String? err]) {
    if (answered) return;
    answered = true;
    answer(here, err);
  }
}

/// A username asked of another relay.
class _Ask {
  _Ask(this.name, this.at, this._answer, {this.dir});
  final String name;

  /// A username message passed on to the one directory ([FedConfig.dirVia]): sent as `fed: dir` with it, in place of
  /// a `whois` for [name].
  final Map<String, Object?>? dir;
  final DateTime at;
  final void Function(Map) _answer;

  /// Its number on the link it was sent on, whether it has been sent, and whether it has been answered.
  int q = 0;
  bool sent = false;
  bool done = false;

  /// Answers whoever asked, once.
  void answer(Map m) {
    if (done) return;
    done = true;
    _answer(m);
  }
}

/// A hello under way with a relay this one dialled.
class _Hello {
  /// How many of its grants went in this relay's hello (a circle relay's).
  int grantsSent = 0;

  _Hello(this.peer, this.socket, this.deadline);
  final _Peer peer;
  final HubSocket socket;
  final DateTime deadline;

  /// The number in its hub's hello, the relay's name and key as that hello said them, and the number this relay made
  /// up for it to sign: all null until the hub's hello is heard.
  List<int>? nonce;
  String? id;
  List<int>? key;
  List<int>? c;

  /// It is finished, one way or the other; and the link it became.
  bool done = false;
  _Link? link;
}

/// A look at what key an address shows ([Federation._keyAt]).
class _Look {
  _Look(this.socket, this.deadline);
  final HubSocket socket;
  final DateTime deadline;
}

/// The hub's end of a link another relay dialled. Nothing it says is heard until [Federation._admit] has made the link.
class _In implements FedEnd {
  _In(this._fed, this.socket, {this.from = ''});

  /// Where it dialled from, as the hub counts places (hub.dart, placeOf): what public relays' ranges are counted by.
  final String from;
  final Federation _fed;
  final HubSocket socket;
  _Link? link;
  bool left = false;

  @override
  void heard(Object? data) {
    final l = link;
    if (l != null) _fed._heard(l, data);
  }

  @override
  void gone() {
    left = true;
    final l = link;
    if (l != null) _fed._lost(l);
  }
}

/// Stage 4's chunk frames to the public relays, over [Federation.askPublic].
class _PublicMover implements ChunkMover {
  _PublicMover(this._fed);
  final Federation _fed;

  String _a(Map? m) => switch (m?['a']) {
        Answer.ok => Answer.ok,
        Answer.full => Answer.full,
        _ => Answer.gone,
      };

  @override
  Future<String> put(String relay, String room, String hash, List<int> bytes) async => _a(await _fed.askPublic(relay, PublicFrames.put(room, hash, bytes)));

  @override
  Future<(String, Uint8List?)> get(String relay, String room, String hash) async {
    final m = await _fed.askPublic(relay, PublicFrames.get(room, hash));
    final a = _a(m);
    if (a != Answer.ok || m?['bytes'] is! String) return (a == Answer.ok ? Answer.gone : a, null);
    try {
      return (Answer.ok, base64Decode(m!['bytes'] as String));
    } catch (_) {
      return (Answer.gone, null);
    }
  }

  @override
  Future<String> del(String relay, String room, String hash) async => _a(await _fed.askPublic(relay, PublicFrames.del(room, hash)));
}
