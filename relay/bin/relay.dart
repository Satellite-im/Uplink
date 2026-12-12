import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:ghost_relay/referrals.dart';
import 'package:ghost_relay/stardust_locks.dart';
import 'package:ghost_relay/circle_grants.dart';
import 'package:ghost_relay/circle_relays.dart';
import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/bounty.dart';
import 'package:ghost_relay/federation.dart';
import 'package:ghost_relay/public_relays.dart';
import 'package:ghost_relay/feedback.dart';
import 'package:ghost_relay/files.dart';
import 'package:ghost_relay/rewards.dart';
import 'package:ghost_relay/shares.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/pushes.dart';
import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/kept_log.dart' show ownerOnly;
import 'package:ghost_relay/invites.dart';
import 'package:ghost_relay/invite_rewards.dart';
import 'package:ghost_relay/invite_words.dart';
import 'package:ghost_relay/market.dart';
import 'package:ghost_relay/moves.dart';
import 'package:ghost_relay/names_chain.dart';
import 'package:ghost_relay/chain_pass.dart';
import 'package:ghost_relay/hop.dart';
import 'package:ghost_relay/hop_link.dart';
import 'package:ghost_relay/place.dart';
import 'package:ghost_relay/peek.dart';
import 'package:ghost_relay/usage_pass.dart';
import 'package:ghost_relay/relay.dart';
import 'package:ghost_relay/souls_send.dart';
import 'package:ghost_relay/eth_tx.dart';
import 'package:ghost_relay/stardust_bridge.dart';
import 'package:ghost_relay/stardust_buckets.dart';
import 'package:ghost_relay/stardust_v2.dart';
import 'package:ghost_relay/turn.dart';
import 'package:ghost_relay/vpn_authority.dart';
import 'package:ghost_relay/settings_file.dart';
import 'package:ghost_relay/web_app.dart';
import 'package:ghost_relay/ws_door.dart';

/// `dart run bin/relay.dart [--host 127.0.0.1] [--port 8787] [--data relay-data] [--web <folder>] [--config relay.env] [--verbose]`,
/// or `relay init [--public relay.example.com] [--port 8787] [--config relay.env] [--force]` to write the settings file
/// with Uplink's standard settings (lib/settings_file.dart).
///
/// Listens on this machine alone unless told otherwise: on a server it sits behind the web server that holds the
/// certificate (README.md). An error nothing else caught is a line on stderr, never the end of the relay: one request's
/// mistake once ended it, and every hub connection with it (review, 2026-11-20). Each module still guards its own.
void main(List<String> args) {
  var started = false;
  runZonedGuarded(() async {
    await _main(args);
    started = true;
  }, (e, stack) {
    stderr.writeln('relay: unhandled ${'$e'.split('\n').first} at ${'$stack'.split('\n').first}');
    // Before it listens, a mistake in how it was started (a port in use, a bad --port) still ends it, as ever.
    if (!started) exit(1);
  });
}

/// Reads the options, makes each part of the relay over one data folder, starts listening, and stops cleanly on
/// Ctrl-C or a service's stop.
Future<void> _main(List<String> args) async {
  // The word after `--name`, or [fallback] where it was not given.
  String option(String name, String fallback) {
    final at = args.indexOf('--$name');
    return at >= 0 && at + 1 < args.length ? args[at + 1] : fallback;
  }

  if (args.contains('--help') || args.contains('-h')) {
    stdout.writeln('Uplink relay\n  init              write relay.env with Uplink\'s standard settings, and stop\n    --public <host>   this relay\'s address as the world reaches it (relay.example.com)\n    --force           write it over one already there\n  --host <address>  where to listen (127.0.0.1)\n  --port <number>   (8787, or \$PORT)\n  --data <folder>   where channels.json is kept (relay-data)\n  --web <folder>    the app built for a browser, served under /app/ (\$GHOST_WEB_DIR; none)\n  --config <file>   the settings file (relay.env); the environment is taken over it\n  --verbose         say when an end joins or leaves (never an address)');
    return;
  }
  final file = settingsFileFor(args);
  if (args.isNotEmpty && args.first == 'init') {
    final typed = option('public', '');
    final publicHub = typed.isEmpty ? null : publicHubFrom(typed);
    if (typed.isNotEmpty && publicHub == null) {
      stderr.writeln('relay: --public is a host, like relay.example.com');
      exit(2);
    }
    if (file.existsSync() && !args.contains('--force')) {
      stderr.writeln('relay: ${file.path} is there already; --force writes it over');
      exit(1);
    }
    ownerOnly(file).writeAsStringSync(standardSettings(publicHub: publicHub, port: int.tryParse(option('port', '8787')) ?? 8787));
    stdout.writeln('Wrote ${file.path}: linked with Uplink\'s relays${publicHub == null ? '. Set GHOST_PUBLIC_HUB in it to your relay\'s address, so people can add it in Uplink.' : ' at $publicHub.'}\nStart the relay in this folder to use it.');
    return;
  }
  // A first start with nothing set: Uplink's standard settings written, so a downloaded relay joins the network as it is.
  // Only for a start with no arguments at all, as a downloaded program is run: a service set up by hand (`--host`,
  // `--port`, `--data`) or a test is never handed a file it didn't ask for.
  if (args.isEmpty && !file.existsSync() && !environmentSaysAnything(Platform.environment)) {
    ownerOnly(file).writeAsStringSync(standardSettings());
    stdout.writeln('relay: first start, so ${file.path} was written with Uplink\'s standard settings (linked with Uplink\'s relays). Set GHOST_PUBLIC_HUB in it to your relay\'s address.');
  }
  final env = mergedSettings(file.existsSync() ? parseSettings(file.readAsStringSync()) : const {}, Platform.environment);
  if (args.contains('--config') && !file.existsSync()) stderr.writeln('relay: ${file.path} isn\'t there; started with the environment alone');
  final host = option('host', '127.0.0.1');
  final port = int.parse(option('port', env['PORT'] ?? '8787'));
  final verbose = args.contains('--verbose');
  // The pairings' relay at /relay/<channel>, and the hub people's apps find each other through at /hub.
  // The handles people linked are kept beside the pairings; the networks' sign-ins come from the environment
  // (GHOST_DISCORD_ID and the rest: handles.dart, docs/me.md in the app), and one that is not set is off.
  final data = Directory(option('data', 'relay-data'));
  final handles = Handles(dataDir: data, config: HandlesConfig.fromEnvironment(env), verbose: verbose, welcome: Handles.welcomeSouls);
  // Waking a closed iPhone (pushes.dart): Apple's key from the environment (GHOST_APNS_KEY_FILE and the rest);
  // without it tokens are kept and nothing is sent.
  final pushes = Pushes(dataDir: data, config: ApnsConfig.fromEnvironment(env));
  // Relays that talk to each other (federation.dart; Matt, 2026-11-22: "I'd like the relays to be able to talk to each
  // other"): this relay's own key (relay-key.json, made the first time) and the home records its people give it
  // (homes.json), both in the data folder. Whether it links with other relays is GHOST_FED: off, unless it is set to
  // open or list; off there is no federation at all (no key made, no record kept, the hub exactly as before).
  final fedConfig = FedConfig.fromEnvironment(env);
  // With circles on (GHOST_FED_CIRCLES), circle relays' grants and withdraws are checked by their signatures
  // (circle_grants.dart); otherwise none is taken.
  final grantChecks = CircleGrantChecks();
  final federation = fedConfig.mode == FedMode.off ? null : Federation(dataDir: data, config: fedConfig, verbose: verbose, grantCheck: fedConfig.circles ? grantChecks.grant : null, withdrawCheck: fedConfig.circles ? grantChecks.withdraw : null);
  // Files spaces' sealed files, under the data folder; their limits from the environment (GHOST_FILES_MAX_FILE and the
  // rest: files.dart), each with a default where it is not set. With circles on (GHOST_FED_CIRCLES), a circle's
  // spaces also have its circle relays' room, their files' chunks placed on them over their links (circle_relays.dart;
  // the app's docs/CIRCLE_RELAYS.md, section 5).
  final files = Files(dir: Directory('${data.path}/files'), config: FilesConfig.fromEnvironment(env), verbose: verbose, circles: federation != null && fedConfig.circles ? federation.circleLink : null);
  // Whose a circle's room is, for a relay's grant to keep it (audit of 2026-12-11, M3): the owner of the circle's Files
  // space here, where it has one.
  federation?.ownerOfRoom = files.ownerOfCircleRoom;
  // Invites waiting for someone not on the app yet, kept by a hash of their number and taken only by the install that
  // verified it (invites.dart; Matt, 2026-11-17: "a link that eventually follows through after they setup their account").
  final invites = Invites(dataDir: data, phoneKeyOf: handles.phoneKeyOf, whoOf: handles.whoOf, verbose: verbose);
  // Uplink accounts' sealed backups, by address (accounts.dart; Matt, 2026-11-17: "We need to have a way to login to
  // existing accounts"): usernames and the texted code for a verified number are handles'.
  // Identities that moved to new keys (moves.dart; the app's docs/COMPROMISE_RECOVERY.md): kept in moves.json, read by
  // the hub (the hello, packets), the usernames (a contested one frozen) and the accounts (acct-move, "This wasn't me").
  final moves = Moves(dataDir: data);
  handles.moves = moves;
  // GHOST_ACCT_APPROVAL=1: a sign-in by password with no texted code waits for a device already signed in to approve it
  // (accounts.dart; the app's docs/DEVICE_APPROVAL.md). Off, sign-ins are answered as before.
  final accounts = Accounts(dataDir: data, handles: handles, moves: moves, verbose: verbose, approval: env['GHOST_ACCT_APPROVAL'] == '1',
      newADay: int.tryParse((env['GHOST_ACCT_NEW_A_DAY'] ?? '').trim()), most: int.tryParse((env['GHOST_ACCT_MOST'] ?? '').trim()), megabytes: int.tryParse((env['GHOST_ACCT_MB'] ?? '').trim()));
  // The account each identity belongs to, on the admin page (handles.dart, accountOf).
  handles.accountOf = accounts.accountOf;
  // The app's Share feedback, filed in a Notion board (feedback.dart): the integration's secret and the board from the
  // environment (GHOST_NOTION_TOKEN, GHOST_NOTION_FEEDBACK); without them it says it isn't set up.
  final feedback = Feedback(config: FeedbackConfig.fromEnvironment(env), ownsName: handles.ownsName, accountOf: accounts.accountOf, verbose: verbose);
  // Circles' invite words (invite_words.dart): satellite.im/c/<word>.
  final words = InviteWords(dataDir: data);
  // The Marketplace (market.dart; Matt, 2026-11-20: "I would like users to be able to develop and submit their own
  // plugins to our plugin marketplace and I'd like to be able to verify them for the store through a review process"):
  // what it keeps under the data folder, its limits from the environment (GHOST_MARKET_*), and who is who from the
  // handles: a username's owner and when it was claimed, the number or account behind a key, and the admin's sign-in.
  final market = Market(dir: Directory('${data.path}/market'), config: MarketConfig.fromEnvironment(env), ownsName: handles.ownsName, whoOf: handles.whoKept, adminSignedIn: handles.adminSignedIn, claimedOn: handles.claimedOn, usernameOf: handles.usernameOf, verbose: verbose);
  // The media relay calls fall back on where two devices can't reach each other (turn.dart): coturn's shared secret
  // and where it is (GHOST_TURN_SECRET, GHOST_TURN_URLS); without them calls are direct only.
  final turn = TurnConfig.fromEnvironment(env);
  // The link helpers the apps' direct links use (hub.dart, helpers): https addresses, commas between
  // (GHOST_LINK_HELPERS); without them devices link only where they are on one network.
  final helpers = (env['GHOST_LINK_HELPERS'] ?? '').split(',');
  // What every connection may hold together, and when one is ended for it (ws_door.dart, WireBudget): every door's.
  final wireProblems = <String>[];
  WireBudget.shared = WireBudget.fromEnvironment(env, problems: wireProblems);
  for (final p in wireProblems) {
    stderr.writeln('relay: $p');
  }
  // Sharing with everyone on Uplink (public_relays.dart; GHOST_FED_SHARE_PUBLIC=on, set by the app from limits.json's
  // "public"): what the official relays give it is kept in public/ in the data folder, within GHOST_FED_PUBLIC_DISK.
  if (federation != null && fedConfig.public.share) federation.publicStore = PublicStore(capacity: fedConfig.public.disk, dir: Directory('${data.path}/public'));
  // A circle relay run as a server (GHOST_FED_GRANTS): its circles' Files chunks in circles/ in the data folder, the
  // disk given them in GHOST_FED_CIRCLE_DISK (bytes; none unless set) divided evenly between the circles it holds a
  // grant for.
  final circleDisk = int.tryParse(env['GHOST_FED_CIRCLE_DISK'] ?? '') ?? 0;
  if (federation != null && fedConfig.grantsFile.isNotEmpty && circleDisk > 0) {
    federation.circleStore = CircleStore(dir: Directory('${data.path}/circles'), disk: () => circleDisk, circles: () => federation.ownGrantRooms);
  }
  if (federation == null) {
    for (final p in fedConfig.problems) {
      stderr.writeln('relay: $p');
    }
  }
  // The hosts the hub is reached at (GHOST_HUB_NAMES, commas between): with them it takes a sign-in bound to the host
  // the app dialled (hub.dart, greetingV2), and from a key that has signed in so, no other; without them, as before.
  final names = (env['GHOST_HUB_NAMES'] ?? '').split(',');
  // What is held for people away, and what rooms keep, kept on disk as well (hub.dart, keepHeld; held_store.dart):
  // GHOST_HUB_KEEP_HELD=1, under the data folder's held/. Off unless set: it puts sealed packets, and who each is for
  // and from, on this machine's disk for up to a month (README.md, "What it keeps").
  final keepHeld = env['GHOST_HUB_KEEP_HELD'] == '1';
  // The most in one room for apps that greet a newcomer alone (hub.dart, roomMost): 500 unless set, never under 64.
  final roomMost = math.max(Hub.maxRoom, int.tryParse(env['GHOST_ROOM_MOST'] ?? '') ?? 500);
  // Hops to other relays (hop.dart): GHOST_HOP=on carries an app's connection on to the relays in GHOST_HOP_TO
  // (satellite.im and gogho.st unless set), so they see this relay's address and not the device's. Off unless set.
  final hostsHop = Hop.fromEnvironment(env);
  // Hops to circle relays over their links (hop.dart, `/hop?relay=`; docs/CIRCLE_RELAYS.md in the app, section 4): on a
  // relay that links circle relays (GHOST_FED_CIRCLES=on) and on a circle relay (GHOST_FED_GRANTS), whether or not it
  // carries hops to hosts. Neither set, nothing changes.
  final circleHops = federation != null && (fedConfig.circles || fedConfig.grantsFile.isNotEmpty);
  final hop = circleHops ? (hostsHop ?? Hop(to: const {})) : hostsHop;
  if (circleHops) hop!.toRelay = federation.hopTo;
  // This relay's onion address, where its keeper runs an onion service for it (GHOST_ONION; README.md, "Through Tor"):
  // said in the hello, so an app going through Tor reaches it there.
  final onion = RegExp(r'^[a-z2-7]{56}\.onion$').hasMatch((env['GHOST_ONION'] ?? '').trim()) ? env['GHOST_ONION']!.trim() : null;
  // Where this relay is, where its keeper says (GHOST_PLACE, GHOST_PLACE_AT; lib/place.dart): said in the hello, for an
  // app's relay map.
  final place = RelayPlace.fromEnvironment(env);
  final hub = Hub(verbose: verbose, handles: handles, pushes: pushes, invites: invites, accounts: accounts, words: words, turn: turn, helpers: helpers, federation: federation, names: names, dataDir: data, keepHeld: keepHeld, roomMost: roomMost, hops: hostsHop != null, onion: onion, place: place, moves: moves);
  // The app in a browser (web_app.dart): the folder `flutter build web` made, where one is named (--web, or
  // GHOST_WEB_DIR); without it there is no /app/. The page and the hub are then one address, as a browser needs.
  final webDir = option('web', env['GHOST_WEB_DIR'] ?? '');
  final web = webDir.isEmpty ? null : WebApp(Directory(webDir));
  // The app in a browser at an address of its own (GHOST_APP_ORIGIN; satellite.im's is app.satellite.im): its page may read the
  // answers to the reports and the feedback it sends here, and nothing else.
  final appOrigin = Relay.appOriginFrom(env);
  // Stardust for running a relay (rewards.dart). GHOST_REWARDS=1 on the relay that keeps Stardust (satellite.im): it pays
  // keepers of relays it links with, counted from what it carries with them. GHOST_REWARD_TO=<Uplink id> on a keeper's
  // own relay, with GHOST_FED on: it says at /reward whose it is, so they can claim it in the app.
  //
  // Stardust's buckets (stardust_buckets.dart; the app's docs/stardust_token.md): GHOST_STARDUST=1 on the relay that
  // keeps Stardust. Gifts (the welcome, bounties, the admin page's, invite rewards) are bound and never leave the app,
  // relay rewards are held 30 days, and only what is free may be withdrawn to the chain. The balances there are when
  // it is first turned on are all bound (once, after handles.json is read: below). Off, everything is as it was.
  final buckets = env['GHOST_STARDUST'] == '1' ? StardustBuckets(dataDir: data) : null;
  // With it, relay rewards (GHOST_REWARDS=1) are held under the relay's name; GHOST_STARDUST_RELAY_POOL=<n> shares n a
  // day among all relays (rewards.dart's pool); GHOST_REWARDS_SIGNED=1 counts a relay up only where it signs its answer;
  // GHOST_REWARDS_UNPAID=<name,…> are relays never paid (the project's own).
  //
  // With the buckets on, the rewards can leave the app, so both are on whatever the environment says: a pool (5,000 a
  // day unless GHOST_STARDUST_RELAY_POOL says otherwise) and signed answers only (2026-12-08 audit: unset, every stub
  // was paid in full). Keepers, and the people a relay carried for, are counted as established people either way.
  final poolSaid = int.tryParse((env['GHOST_STARDUST_RELAY_POOL'] ?? '').trim());
  final rewards = env['GHOST_REWARDS'] == '1'
      ? Rewards(
          dataDir: data,
          give: handles.giveBounty,
          here: (r) => federation?.linkedTo(r) ?? false,
          earn: buckets == null ? null : (to, n, why, ref) => handles.earn(to, n, why, hold: const Duration(days: 30), ref: ref),
          pool: buckets == null ? poolSaid : (poolSaid != null && poolSaid > 0 ? poolSaid : 5000),
          signedOnly: buckets != null || env['GHOST_REWARDS_SIGNED'] == '1',
          unpaid: {for (final n in (env['GHOST_REWARDS_UNPAID'] ?? '').split(',')) if (n.trim().isNotEmpty) n.trim()},
          personOf: handles.establishedKept,
        )
      : null;
  if (rewards != null) federation?.onCarried = rewards.carried;
  // A keeper who moved to new keys: their claimed relays go to the new id once the move's window closes.
  if (rewards != null) hub.onSettled.add(rewards.moveKeeper);
  // A keeper's relay answers /reward signed by its federation key, over the asker's number (rewards.dart).
  final rewardCard = RewardCard.from(env, federation == null ? null : () => federation.id, sign: federation?.signReward, key: federation == null ? null : () => federation.key);
  // Stardust for inviting (invite_rewards.dart): GHOST_STARDUST_INVITES=1, with the buckets on. Paid bound, on
  // milestones of the person invited using Uplink, never for a sign-up.
  // Stardust shown but locked (stardust_locks.dart): GHOST_STARDUST_LOCKS=1, with the buckets on. The welcome gift waits
  // for an account and a number a month old; referrals (referrals.dart, GHOST_STARDUST_REFERRALS=1) lock theirs until
  // the friend verifies a new number. Referrals take the place of invite rewards: the two are never on together.
  final locks = buckets != null && env['GHOST_STARDUST_LOCKS'] == '1'
      ? StardustLocks(
          dataDir: data,
          creditFree: handles.creditFree,
          giveBound: handles.giveBound,
          grown: (id) => handles.establishedPerson(id, age: const Duration(days: 30)) != null,
          told: handles.tellSouls,
        )
      : null;
  final referrals = locks != null && env['GHOST_STARDUST_REFERRALS'] == '1'
      ? Referrals(locks: locks, giveBound: handles.giveBound, whoOf: handles.whoOf, phoneKeyOf: handles.phoneKeyOf, sinceOf: handles.sinceOf, nameOf: handles.usernameOf, dataDir: data)
      : null;
  if (locks != null) {
    locks.load();
    handles.locks = locks;
    hub.onSettled.add(locks.moved);
    Timer.periodic(const Duration(hours: 1), (_) => locks.tick());
  }
  if (referrals != null) {
    referrals.load();
    handles.referral = (id, said) {
      if (said['dir'] == 'referral-claim') {
        final err = referrals.claim(id, '${said['code'] ?? ''}');
        return {...referrals.standing(id), 'claimed': err == null, 'err': ?err};
      }
      return referrals.standing(id);
    };
    handles.onPhone = referrals.verified;
    hub.onPeer = referrals.talked;
    hub.onSettled.add(referrals.moved);
    Timer.periodic(const Duration(hours: 1), (_) => referrals.tick());
  }
  final inviteRewards = referrals == null && buckets != null && env['GHOST_STARDUST_INVITES'] == '1'
      ? InviteRewards(
          dataDir: data,
          giveBound: handles.giveBound,
          takeBack: handles.takeBack,
          phoneKeyOf: handles.phoneKeyOf,
          whoOf: handles.whoOf,
          sinceOf: handles.sinceOf,
          // A username and a number both a month old (2026-12-08 audit: a number verified the day before made anyone
          // established).
          established: (id) => handles.establishedPerson(id, age: InviteRewards.inviterAge) != null,
        )
      : null;
  if (inviteRewards != null) {
    inviteRewards.load();
    invites.onLeft = inviteRewards.left;
    handles.onPhone = (id, phone) => inviteRewards.verified(id, phone);
    handles.fakeInvite = inviteRewards.fake;
    hub.onPeer = inviteRewards.talked;
    hub.onSettled.add(inviteRewards.moved);
    Timer.periodic(const Duration(hours: 1), (_) => inviteRewards.tick());
  }
  // Stardust to the chain and back (stardust_bridge.dart), with the buckets on, where GHOST_STARDUST_TOKEN,
  // GHOST_STARDUST_BRIDGE, GHOST_STARDUST_RPC, GHOST_STARDUST_SIGNER_KEY_FILE and GHOST_STARDUST_FROM_BLOCK are all set
  // (and the limits: StardustConfig.from). A voucher claimed that this relay never signed is said on stderr: pause the bridge.
  final stardustConfig = buckets == null ? null : StardustConfig.from(env);
  final stardust = stardustConfig == null
      ? null
      : StardustBridge(
          config: stardustConfig,
          chain: RpcChain(stardustConfig.rpc),
          dataDir: data,
          soulsOf: handles.soulsOf,
          freeOf: (id) => handles.buckets?.freeOf(id, handles.soulsOf(id)) ?? 0,
          takeFree: handles.takeFree,
          creditFree: handles.creditFree,
          phoneKeyOf: handles.phoneKeyOf,
          whoOf: handles.whoKept,
          sinceOf: handles.sinceOf,
          phoneSinceOf: handles.phoneSinceOf,
          alarm: (words) => stderr.writeln('STARDUST ALARM: $words'),
          // GHOST_STARDUST_GUARDIAN_KEY_FILE: the bridge's guardian key, with a little of the chain's coin for gas. An
          // alarm then pauses the contract itself, not only the bridge here.
          guardian: StardustGuardian.from(env, chainId: stardustConfig.chainId, bridge: stardustConfig.bridge, rpc: stardustConfig.rpc),
        );
  if (stardust != null) {
    hub.onSettled.add(stardust.moved);
    // The wallet's balance read first where none is known yet, as there is no websocket to tell it to later.
    stardust.soulsSaid = (id) async {
      await handles.chainLedger?.fresh(id);
      return handles.soulsSaid(id);
    };
  }
  // What the app asks of others, passed on so they see this relay's address and not the device's: usage events to
  // PostHog (usage_pass.dart; GHOST_USAGE=off for none, GHOST_USAGE_HOST, GHOST_USAGE_KEYS) and a wallet's questions
  // to a chain's public servers (chain_pass.dart; GHOST_CHAIN=off for none, GHOST_CHAIN_HOSTS).
  final usage = UsagePass.fromEnvironment(env);
  final chain = ChainPass.fromEnvironment(env);
  final vpnProblems = <String>[];
  final vpnConfig = VpnConfig.fromEnvironment(env, data, vpnProblems);
  for (final p in vpnProblems) {
    stderr.writeln('relay: $p');
  }
  final vpn = vpnConfig == null ? null : VpnAuthority(config: vpnConfig, madeDayOf: accounts.madeDayOf, spendStardust: handles.spendSouls, dataDir: data);
  // Stardust v2, the chain as the only ledger (stardust_v2.dart), with v1 on and GHOST_STARDUST_V2_TOKEN,
  // GHOST_STARDUST_V2_BRIDGE, GHOST_STARDUST_V2_FROM_BLOCK and GHOST_STARDUST_PAYER_KEY_FILE set (the payer: the token's
  // spender, with the chain's coin for gas). Earnings are minted to wallets, spends and sends are signed by them, and
  // an account's kept Stardust moves to its wallet the moment it links one. Withdrawing and depositing stop.
  final v2Config = StardustV2Config.from(env, stardustConfig);
  final payer = v2Config == null ? null : PayerKey(chainId: v2Config.chainId, rpc: v2Config.rpc, key: v2Config.payerKey);
  final v2 = stardust == null || v2Config == null
      ? null
      : StardustV2(
          config: v2Config,
          chain: RpcChainV2(v2Config.rpc),
          payer: payer!,
          walletOf: stardust.walletOf,
          kinds: StardustKindsOf(
            shop: handles.shopQuote,
            shopDone: handles.shopBought,
            send: handles.sendQuote,
            sendDone: handles.sendDone,
            vpn: vpn?.stardustQuote,
            vpnDone: vpn == null ? null : (id, n, gb, vpnId) => vpn.stardustBought(id, n, gb, vpnId),
          ),
          dataDir: data,
          alarm: (words) => stderr.writeln('STARDUST ALARM: $words'),
          guardians: [
            for (final at in [v2Config.token, v2Config.bridge]) ?StardustGuardian.from(env, chainId: v2Config.chainId, bridge: at, rpc: v2Config.rpc),
          ],
          tell: handles.tellSouls,
          say: handles.sayTo,
        );
  if (stardust != null && v2 != null) {
    handles.chainLedger = v2;
    stardust
      ..onLinked = ((id, wallet) => v2.linked(id, wallet, plan: handles.planMove, clear: handles.clearForMove))
      ..v2Info = v2.info
      ..v2Route = v2.route;
    vpn?.chainOnly = true;
    hub.onSettled.add(v2.moved);
  }
  // Usernames as records on the chain (names_chain.dart; the app's docs/onchain_usernames.md), with v2 on and
  // GHOST_NAMES_CHAIN_CONTRACT set: sent and paid for by the contract's registrar, the key in
  // GHOST_NAMES_REGISTRAR_KEY_FILE, else v2's payer (never on a main network). Only on the relay that
  // keeps the one directory (uplink-main).
  final namesConfig = NamesChainConfig.from(env, v2Config);
  if (v2 != null && namesConfig == null && (env['GHOST_NAMES_CHAIN_CONTRACT'] ?? '').trim().isNotEmpty) {
    stderr.writeln('relay: usernames stay off the chain: the contract isn\'t an address, or its registrar\'s key (GHOST_NAMES_REGISTRAR_KEY_FILE) is missing or does another job');
  }
  final ownRegistrar = namesConfig?.registrarKey;
  final registrar = ownRegistrar == null ? payer : PayerKey(chainId: namesConfig!.chainId, rpc: namesConfig.rpc, key: ownRegistrar, maxGwei: ChainFees.maxGweiFrom(env));
  final namesChain = v2 == null || namesConfig == null ? null : NamesChain(config: namesConfig, rpc: RpcNamesChain(namesConfig.rpc), payer: registrar!, dataDir: data, say: handles.sayTo);
  if (namesChain != null) {
    handles.namesChain = namesChain;
    // A move settled (its 24 hours over, uncontested or given up to one): its statement goes on the chain.
    hub.onSettled.add((old, next) {
      final claims = moves.of(old)?.claims ?? const [];
      if (claims.length == 1) namesChain.settled(claims.single);
    });
  }
  // handles.json is read as the hub starts: the buckets are turned on right after it ([Relay.onLoaded]), before any
  // request is taken, the balances there then bound once.
  void bucketsOn() {
    // Numbers verified before referrals (or invite rewards) were on are seen: each was a person's already. Only here is
    // handles.json read; seen before it, none were (found as referrals went live, 2026-12-08).
    referrals?.seen(handles.phoneKeys);
    inviteRewards?.seen(handles.phoneKeys);
    if (namesChain != null) {
      namesChain
        ..load()
        ..start();
      stdout.writeln('relay: usernames on the chain (contract ${namesConfig!.contract}, registrar ${registrar!.address})');
    }
    if (buckets == null) return;
    buckets
      ..load()
      ..seed(handles.balances);
    handles.buckets = buckets;
    // v2: what accounts with a wallet still keep here (earned before v2 was on) moves to their wallets now.
    if (stardust != null && v2 != null) {
      stardust.load();
      v2.load();
      final moved = v2.sweep(stardust.linkedWallets, plan: handles.planMove, clear: handles.clearForMove);
      stdout.writeln('relay: Stardust v2 on (token ${v2Config!.token}, payer ${v2Config.payer}); $moved accounts moved to their wallets at start');
      v2.start();
    }
  }

  final relay = Relay(onLoaded: bucketsOn, dataDir: data, verbose: verbose, hub: hub, files: files, shares: Shares(dir: Directory('${data.path}/shares'), files: files), rewards: rewards, rewardCard: rewardCard, stardust: stardust, feedback: feedback, market: market, bounty: Bounty(key: Bounty.keyFrom(env), give: handles.giveBounty), souls: SoulsSend(send: handles.sendSouls, receiptOf: handles.soulsReceipt, soulsOf: handles.soulsOf), peek: Peek(), usage: usage, chain: chain, hop: hop, web: web, appOrigin: appOrigin, vpn: vpn);
  final got = await relay.start(host: host, port: port);
  // A circle relay: a hop that reaches it over a link is a connection to its own hub, made here.
  if (federation != null && fedConfig.grantsFile.isNotEmpty) {
    final self = host == '0.0.0.0' || host == '::' ? InternetAddress.loopbackIPv4.address : host;
    federation.hopHere = () async {
      final s = await Socket.connect(self, got, timeout: const Duration(seconds: 5));
      return StreamPipe(s, s, () async => s.destroy());
    };
  }
  stdout.writeln('Uplink relay listening on ws://$host:$got (${relay.channelCount} pairings kept; ${handles.linked} handles linked; ${files.spaces} Files spaces; ${market.listed} plugins listed; call relay: ${turn.on ? turn.urls.join(' ') : 'off'}; link helpers: ${hub.helpers.isEmpty ? 'none' : hub.helpers.join(' ')}; connections hold at most ${WireBudget.shared.most >> 20} MB together; the app in a browser: ${web == null ? 'off' : (web.there ? '/app/' : 'no index.html in $webDir')}${appOrigin == null ? '' : ', and at $appOrigin'}; sign-ins bound to: ${hub.names.isEmpty ? 'none' : hub.names.join(' ')}; held for people away: ${keepHeld ? 'kept on disk too' : 'in memory'}; passed on: usage ${usage == null ? 'off' : 'to ${usage.host}'}, chains ${chain == null ? 'off' : 'to ${chain.hosts.length} servers'}; hops: ${hostsHop == null ? 'off' : 'to ${hostsHop.to.join(' ')}'}${circleHops ? ', and to circle relays' : ''}; onion: ${onion ?? 'none'}; place: ${place == null ? 'not said' : '${place.city} (${place.lat}, ${place.lon})'}; other relays: ${federation == null ? 'off' : '${fedConfig.mode.name}, this one is ${federation.id}'}; sign-ins: ${handles.ways.entries.where((e) => e.value == 'signin').map((e) => e.key).join(', ').padRight(1, '-')})');
  for (final signal in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
    signal.watch().listen((_) async {
      await relay.stop();
      exit(0);
    });
  }
}
