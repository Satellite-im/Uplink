import '../ui/username_prompt.dart' show usernamePromptLive;
import 'links.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../ai/qwen.dart';
import '../platform_info.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../games/game_activity.dart';
import '../accent.dart';
import '../account/account.dart';
import '../app_lock/app_lock.dart';
import '../art/logo_loop.dart';
import '../app_state.dart';
import '../kit/settings_css.dart';
import '../looks.dart';
import '../packs/resource_pack.dart';
import '../ui/claude_settings.dart';
import '../ui/text_scale.dart';
import '../main.dart' show InkOverrides, ghostTypography;
import '../sounds.dart';
import '../keys.dart';
import '../net/net.dart';
import '../net/p2p/node_factory.dart';
import '../sms.dart';
import '../ui/app_lock_ui.dart' show AppLockGate;
import '../ui/call_mini.dart' show CallMiniFrame;
import '../ui/call_moved_note.dart';
import '../ui/remote_call_ui.dart';
import '../ui/files_space/share_in.dart';
import '../ui/sign_in_asks.dart';
import '../ui/performance_row.dart';
import '../ui/window_chrome.dart';
import 'ui/desk_title_bar.dart';
import 'ui/launch_splash.dart';
import 'window_size.dart';
import '../ui/settings_panes.dart' show appVersion;
import '../analytics/analytics.dart';
import 'desk.dart';
import 'link/link.dart';
import 'notices.dart';
import 'platform.dart';
import 'remote.dart';
import '../voice/channels.dart';
import '../voice/space_groups.dart';
import 'store.dart';
import 'ui/shell.dart';
import '../ui/update_banner.dart';
import '../ui/required_version_gate.dart';
import 'ui/wizard.dart';
import '../inbox/curl_sync.dart';
import '../inbox/inbox.dart';
import '../ui/inbox_ui.dart';
import '../circles/circles.dart';
import '../files/files_store.dart';
import '../files/folder_sync.dart';
import 'gm_web.dart';
import 'updates.dart';
import '../people.dart';
import '../plugins/pack/pack.dart' show InstalledPlugins;
import '../plugins/plugin_sync.dart' show PluginSync;
import '../plugins/human_check.dart' show startHumanCheck;
import 'desk_texts.dart';
import 'own_calls.dart';
import '../friends/buddies.dart';
import '../friends/friends.dart';
import '../me/me.dart';
import '../standalone/standalone.dart';
import '../standalone/unreadable.dart';
import '../friends/handover.dart' show DeskHandover;
import '../standalone/welcome.dart';
import '../ui/account_screens.dart' show RestartScreen, SignInScreen;
import '../ui/common.dart' show RightClick, push;
import 'ui/link_offer.dart';
import '../l10n/words.dart';
import '../net/tunnel/tunnel.dart' show Tunnel, TunnelHttpOverrides;
import '../voice/space_history.dart';

/// How long a window's size stands still before the theme is worked out for it. Null in a test that sizes a window
/// and looks at once.
Duration? deskResizeSettle = const Duration(milliseconds: 120);

/// Uplink on a computer (Matt, 2026-11-13: "a companion desktop app that can proxy messages encrypted from
/// my phone to my desktop and then send back to the phone to send again"; docs/desktop.md). The phone's screens,
/// with the link to the phone where the phone has Android: paired by a QR code, sealed between the two, over the
/// local network first and a relay when that fails.
///
/// Started with `GHOST_DESK_PEERS=host:port[,host:port]` it tries those addresses for the phone before any it finds
/// (an emulator's forwarded port; a network that hides the two from each other), `GHOST_DESK_DIR` keeps what it
/// keeps in another folder, and `GHOST_DESK_BONJOUR=off` leaves the local network unsearched.
///
/// [peers], [folder] and [bonjour] are the same three, for a test that starts the app itself
/// (integration_test/desk_live_test.dart). The app looks for a newer version of itself (updates.dart) unless
/// `GHOST_DESK_UPDATES=off` or [updates] is false, as it is for a test.
Future<void> desktopMain({List<Peer>? peers, String? folder, bool? bonjour, bool updates = true}) async {
  WidgetsFlutterBinding.ensureInitialized();
  // A right click remembered, so the menu it asks for opens beside the pointer (GMFB-140).
  RightClick.watch();
  // Every connection the app makes asks the tunnel first (lib/net/tunnel/tunnel.dart): through Tor or another relay
  // where the person chose one, straight otherwise. Installed before anything connects; what was chosen is read below.
  HttpOverrides.global = TunnelHttpOverrides();
  // The direct network's core, where this platform's builds carry it (the Mac's, Windows', Linux's; not an iPhone
  // paired as a computer): Direct is offered in Settings › Routes where this computer runs its own routes, and nothing
  // of the core is opened until it is switched on.
  if (p2pCoreHere) Net.p2pNode = makeP2pNode;
  final env = PlatformInfo.environment;
  final dir = folder ?? env['GHOST_DESK_DIR'];
  // The Keychain holds the key in a release build. A build signed to run on this Mac alone loses its Keychain
  // items' trust each time it is rebuilt, so those keep the key in the app's own folder.
  final store = DeskStore(dir == null || dir.isEmpty ? DeskStore.defaultDir() : Directory(dir), keychain: const bool.fromEnvironment('GHOST_DESK_KEYCHAIN', defaultValue: kReleaseMode));
  // Closed to every other account on the computer before anything is written in it (DeskStore.closeFolder).
  await store.closeFolder();
  // What a computer of its own deletes everything of the person's under, when it does (lib/account/account.dart).
  AppAccountProfiles.appFolder = store.dir.path;
  // The device's own model is kept beside everything else (lib/ai/qwen.dart).
  Qwen.folder = store.dir.path;
  final envPeers = peers ?? [for (final p in (env['GHOST_DESK_PEERS'] ?? '').split(',')) ?Peer.parse(p)];
  final prefs = await store.prefs();
  final link = PhoneLink(
    store: store,
    name: await MacPlatform.computerName(),
    app: appVersion,
    // Bonjour is the Mac's and the iPhone's (DeskChannels.swift); on Windows the phone is found by its address or the relay.
    finder: !(bonjour ?? (env['GHOST_DESK_BONJOUR'] != 'off' && (PlatformInfo.isMacOS || PlatformInfo.isIOS))) ? null : BonjourFinder(),
    given: [...envPeers, ?Peer.parse(prefs['peer'] ?? '')],
  );
  final calls = LinkCalls(link, store);
  await calls.init();
  // With no phone linked, the computer is Uplink of its own, as an iPhone is (lib/standalone; Matt, 2026-11-18:
  // "a user can use the app without linking the phone since some people may be joining just to enter circles or use
  // telegram and signal but not SMS"): friends by username, circles, Telegram and Signal, answered here. Linking a
  // phone later is a step of its own, and the app opens again on its link (restartApp).
  //
  // Linked or not, a computer with an account of its own stays itself (Matt, 2026-12-11: "Rework the app so that desktop
  // stands on it's own by default linking a phone should be a secondary optional step that you can do just to sync
  // things over the network and sync SMS"): the phone's texts are laid beside its own conversations (DeskTexts), and
  // nothing of the phone's takes its place. Only a computer linked before this, the old way, is the phone's: one that
  // has taken on the phone's identity keeps it as its own (DeskOwnCalls, below), and one linked before it had a
  // username of its own takes the phone's identity once, as it always did.
  final paired = await store.load() != null;
  final ownDir = Directory('${store.dir.path}/own');
  final adopted = paired && DeskOwnCalls.adoptedIn(ownDir);
  var alone = !paired;
  if (!adopted) {
    final mine = StandaloneCalls(Directory('${store.dir.path}/standalone'), keychain: const bool.fromEnvironment('GHOST_DESK_KEYCHAIN', defaultValue: kReleaseMode));
    try {
      await mine.loadAgain();
    } catch (_) {
      // What it keeps couldn't be read: said, and nothing started, so nothing is written over it.
      return runApp(const StoreUnreadableNotice(device: 'computer'));
    }
    final named = '${(await mine.invokeMethod<Map>('prefs'))?['me_username'] ?? ''}'.isNotEmpty;
    if (!paired || named) {
      alone = true;
      Sms.calls = paired ? DeskTexts(mine, calls) : mine;
      Sms.standalone = true;
      Sms.phoneTexts = paired;
    }
  }
  // Where a voice message the Mac is playing has got to, told to the screens as the phone tells its own.
  MacPlatform.listenToVoice((m) => Sms.instance.voice.add(VoicePlayback.from(m)));
  // Paired, and the phone has handed over its identity (lib/desktop/own_calls.dart; Matt, 2026-11-18: "I want desktop
  // to be able to run standalone for internal friends and circles please fix that even if the desktop is linked"):
  // friends by username and the routes are this computer's own, texts the phone's.
  const ownKeychain = bool.fromEnvironment('GHOST_DESK_KEYCHAIN', defaultValue: kReleaseMode);
  DeskOwnCalls? own;
  if (adopted) {
    own = DeskOwnCalls(calls, ownDir, keychain: ownKeychain);
    await own.load();
  }
  if (!alone) Sms.calls = own ?? calls;
  // The look, for the launch splash (lib/desktop/ui/launch_splash.dart; Matt, 2026-11-20: "add a checking for updates
  // splash window that shows before the app launches and load the app on this screen too similar to how discord does on
  // launch"): it shows while the app looks for an update and loads, in the window the Mac's and Windows' halves have
  // made small for it. Read only now that what answers the screens is chosen (Sms.calls, above): read before, as 0.10.0
  // did, the choices came from nowhere and every launch started with none, a computer of its own back at the welcome
  // (Matt, 2026-11-20: "when signing in the app re launches and I have to login twice").
  final state = AppState();
  // Where each space's messages are kept, found before any space is read (lib/voice/space_history.dart).
  final loaded = await Future.wait<Object?>([AccentSheets.load(), state.load(), SpaceHistory.instance.ready()]);
  // The language chosen, loaded before the first page is drawn (lib/l10n/words.dart, GMFB-32).
  await Words.instance.follow(state);
  // How the app's connections leave this device, where the person chose a way (Settings › Privacy): started before
  // anything connects to the relay. Connections asked for before this wait for it.
  await Tunnel.instance.useForApp(state, install: false);
  final accents = loaded[0]! as AccentSheets;
  final sheet = accents.base;
  installSettingsStyles(sheet);
  // The resource packs (lib/packs/resource_pack.dart): no look draws with one since Runestone went; read as the app
  // goes on, for what is kept of them.
  unawaited(ResourcePacks.instance.start(state));
  // The app's lock (GMFB-46, lib/app_lock), read before the app is drawn: with a PIN set it opens locked, once the
  // splash is done. Its record is kept as the pairing's key is: the Keychain in a release build, else the app's folder.
  await AppLock.start(state, folder: store.dir, keychain: store.keychain);
  final step = ValueNotifier<SplashStep>((words: 'Starting Uplink', progress: null));
  runApp(_SplashApp(sheet: accents.of(state), state: state, step: step));
  // The logo's film, listened to from its first frame: the splash goes only once it has played through once
  // (lib/art/logo_loop.dart; Matt, 2026-11-28: "make it so that the splash screen loading plays at least once on loading
  // all the way through"), however quick the loading. Still where the computer asks for less motion.
  final logoLoop = LogoLoop.start(moving: !WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations);
  // The app's own updates, looked for before anything else, as Discord does: a version found is brought down and
  // restarted into from the splash. Offline, or with nothing new, the app opens as it is and goes on looking every few
  // hours. A Mac swaps in the Mac's zip; Windows runs the new installer from satellite.im, silently; Linux swaps in the
  // folder's new archive, or for the .deb says the command that installs it (GMFB-32).
  final macUpdates = updates && (PlatformInfo.isMacOS || PlatformInfo.isWindows || PlatformInfo.isLinux) ? MacUpdates.fromEnvironment(env, windows: PlatformInfo.isWindows, linux: PlatformInfo.isLinux) : null;
  if (macUpdates != null) await checkAtLaunch(macUpdates, step);
  step.value = (words: 'Starting Uplink', progress: null);
  // Google Messages on this computer (gm_web.dart): its helper started where this copy carries it, and what changes
  // there told to the screens as the phone's changes are.
  GmWeb.instance.changed.stream.listen(Sms.instance.changes.add);
  unawaited(GmWeb.instance.start(store.dir));
  await link.start();
  // Circles' invite links opened into the app (lib/desktop/links.dart).
  unawaited(DeskLinks.start());
  // Voice channels (lib/voice): the computer's own connection to the hub, made once it has a channel.
  // The interface sounds (lib/sounds.dart) read the person's choices from here.
  Sounds.instance.start(state);
  // A Mac's own notifications (lib/desktop/notices.dart; Matt, 2026-12-07: "I'd like to have better notifications in
  // the app"): who wrote and what, said by Notification Center while the app is out of sight. Before anything that
  // brings messages in is started, below.
  DeskNotices.start(state);
  // The keyboard's commands and push to talk (lib/keys.dart).
  Keys.instance.start(state);
  // What game runs on this computer, told to friends and spaces while Game activity is added (lib/games).
  GamePresence.instance.start(state);
  // And the circles, whose rooms ride Voice's connection (lib/circles/circles.dart).
  // On its own it runs the app's network itself, as the phone does: the routes, friends, groups, then voice and circles
  // (lib/people.dart). Paired, those are the phone's, asked across the link.
  if (alone) {
    startPeople(state);
    // A phone linked for its texts: which account it is on, for Settings › Your phone to set beside this computer's.
    if (Sms.phoneTexts) DeskPhoneAccount.watch(link, calls);
  } else {
    unawaited(Voice.instance.start(state).then((_) => Circles.instance.start(state)));
    if (own != null) {
      // Friends by username here, on this computer's own connection, phone or no phone.
      startOwnFriends(state);
    } else {
      // Until the phone hands over its identity: the phone's friends, listed and added through it (buddies.dart).
      unawaited(Buddies.instance.start());
    }
    _handover(link, calls, own, ownDir, ownKeychain, state);
  }
  // Files spaces' files (lib/files/files_store.dart): what was going up when the app closed goes on. And files dropped
  // on the window with no Files space showing are offered to one (lib/ui/files_space/share_in.dart; Matt, 2026-11-17:
  // "Finish the missing pieces that went unfinished").
  unawaited(FilesStore.instance.start());
  // The folder this computer keeps in step with My files, looked at every few minutes (lib/files/folder_sync.dart;
  // GMFB-38). Nothing where none is chosen.
  FolderSync.instance.start();
  FilesShareIn.attach();
  // A new device asking to sign in to this account with its password: Approve or Refuse (lib/ui/sign_in_asks.dart).
  SignInAsks.attach();
  SpaceGroups.instance.start(state);
  // Telegram's and Bluesky's chats (lib/inbox): the computer signs in to them itself, as their own apps do.
  addInboxSettings();
  // Settings › Claude, while the Claude plugin is on (lib/ui/claude_settings.dart).
  addClaudeSettings();
  final networksUp = Inbox.instance.start(state);
  unawaited(networksUp);
  // First messages from someone new on the networks the Human check guards, held until they answer its question, as
  // on the phone (lib/inbox/human_check.dart; GMFB-23).
  startHumanCheck(state);
  // The updates looked for at the splash, told to the phone's screens too, so its banner and its words are the
  // computer's (remote.dart).
  if (macUpdates != null) calls.attachUpdates(macUpdates);
  // Plugins from the Marketplace and in development (lib/plugins/pack; Matt, 2026-11-20: "I would like users to be able
  // to develop and submit their own plugins to our plugin marketplace"), read while the splash shows, from a plugins
  // folder beside everything else this computer keeps: GHOST_DESK_DIR's when it is set, as the store's is.
  InstalledPlugins.instance = InstalledPlugins(root: Directory('${store.dir.path}${PlatformInfo.pathSeparator}plugins'));
  await InstalledPlugins.instance.load(state, appVersion: appVersion);
  // Usage events to PostHog, under the username (lib/analytics), as the phone's start does (lib/main.dart).
  Analytics.instance.start(state, appVersion: appVersion);
  // Which plugins are on, synced across the Uplink account's devices (GMFB-9: lib/plugins/plugin_sync.dart): the
  // person's switches heard from here on; the account's list is met once the relay is reached.
  PluginSync.instance.start(state);
  // Sign-ins synced across the account (the browser extension's, and those made on another device): never set up on a
  // computer before, so none reached one (Matt, 2026-11-21: "the curl should automatically be applied to all devices").
  CurlSync.instance.app = state;
  // And at once, as the computer starts (the relay's hello may have come before, or never, on a computer paired but
  // without the account), once its networks are up; and whenever the link to its phone comes up.
  unawaited(networksUp.then((_) => CurlSync.instance.pull()));
  var linkUp = link.online;
  link.addListener(() {
    if (link.online && !linkUp) unawaited(CurlSync.instance.pull());
    linkUp = link.online;
  });
  // Loaded: the window its own size again, and the app in it; on its own with no username yet, the small window for
  // signing up or in (lib/desktop/window_size.dart; Matt, 2026-11-20: "make the sign up / sign in window smaller").
  // The film through once first, or [LogoLoop.longest] more at most where it stalled.
  await logoLoop.whole.timeout(LogoLoop.longest, onTimeout: () {});
  logoLoop.cancel();
  await leaveSplashWindow(compact: alone && state.choice('me_username', '').isEmpty);
  usernamePromptLive = true;
  // The title strip bare from the first frame where the app opens on signing up, or on linking a phone again (DeskHome
  // says so for itself after each frame).
  DeskTitleBar.setup.value = alone ? state.choice('me_username', '').isEmpty : link.phone == null;
  runApp(DesktopApp(sheet: sheet, state: state, link: link, calls: calls, store: store, envPeers: envPeers, updates: macUpdates, accents: accents));
}

/// While linked: the phone's identity asked for once (then the app opens again on it, with friends of its own), and
/// after that each side's friends by username taken in by the other each time the two connect (lib/friends/
/// handover.dart). A phone from before handovers is left as it is: the computer asks it for friends as before.
void _handover(PhoneLink link, LinkCalls calls, DeskOwnCalls? own, Directory ownDir, bool keychain, AppState state) {
  var busy = false;
  // When friends were last exchanged: not again within five minutes, unless the person asks.
  DateTime? synced;
  // Where the handover stands, for Settings › Me: waiting, old, asking, failed (with why), done.
  void say(String phase, [String? problem]) => DeskHandover.state.value = (phase: phase, problem: problem);
  Future<void> go({bool asked = false}) async {
    if (busy) return;
    if (!link.online) {
      if (own == null) say('waiting');
      return;
    }
    // A phone from before handovers: said, so Settings › Me can ask for it to be updated rather than wait silently.
    if (!calls.caps.contains('handover')) {
      if (own == null) say('old');
      return;
    }
    if (own != null && !asked && synced != null && DateTime.now().difference(synced!) < const Duration(minutes: 5)) return;
    busy = true;
    try {
      if (own == null) {
        say('asking');
        final h = await Sms.instance.handover(const {});
        if ('${h['scalar'] ?? ''}'.length != 64) {
          say('failed', 'Your phone didn\'t hand over who you are.');
          return;
        }
        await DeskOwnCalls.adopt(ownDir, h, keychain: keychain);
        // Who this is goes with the identity: the same username, name and line as the phone.
        _takeMe(state, h['me']);
        say('done');
        // Written before the app closes: they were lost with it, and this computer came back with no username.
        await Sms.instance.prefsWritten();
        await restartApp();
        return;
      }
      // What this computer stood at before: the friends it knew, and whether it held the account's key for copies.
      final knew = _friendIds(own.buddyJson), keyed = _holdsMine();
      // With this computer's name on the hub, so the phone doesn't take it for a device using the account that isn't on its
      // list (lib/account/strangers.dart): it sends the account copies as any device of it does.
      final r = await Sms.instance.handover({'only': 'buddies', 'buddies': own.buddyJson, if (Net.instance.deviceName.isNotEmpty) 'hd': Net.instance.deviceName});
      final theirs = '${r['buddies'] ?? ''}';
      if (theirs.isNotEmpty) {
        own.takeBuddies(theirs);
        await Buddies.instance.takeAll(own.buddyJson);
      }
      // The phone's account, as it is now (a phone from before says nothing, and what was known stays).
      if (r.containsKey('account')) own.takePhoneAccount(r['account']);
      // The account's key for copies, where the phone handed it and this computer is still the phone's identity: what
      // is sent on either then shows on the other. Taken back where the phone is in no account now.
      final acct = r['account'], who = r['me'];
      if (acct is Map && who is Map && who['id'] != null && who['id'] == Net.instance.id) {
        final m = '${acct['m'] ?? ''}';
        if (m.length == 64) {
          await Sms.instance.secretKeep(Me.mineSecret, m);
          await Net.instance.rereadMine();
        } else if ('${acct['a'] ?? ''}'.isEmpty) {
          await Sms.instance.secretKeep(Me.mineSecret, '');
          await Net.instance.rereadMine();
        }
      }
      // And who this is, as the phone says it, where this computer has none: one lost here comes back, and a username
      // taken on the phone after the handover is this computer's too. One changed here is left as it is.
      // Only while this computer is still the phone's identity (not one signed in to another account here).
      final me = r['me'];
      if (me is Map && me['id'] != null && me['id'] == Net.instance.id) _takeMe(state, me, onlyMissing: true);
      // What was said while this computer could keep none of it is asked for now (lib/friends/friends.dart): with the
      // account's key newly here it is one of the account's devices from this moment, and asks for what they hold and
      // what it missed; with friends it had not heard of, what they said was passed over while they were nobody here.
      if (_holdsMine()) {
        if (!keyed) {
          Friends.instance.nowOfAccount();
        } else if (_friendIds(own.buddyJson).difference(knew).isNotEmpty) {
          Friends.instance.catchUpAgain();
        }
      }
      synced = DateTime.now();
    } catch (e) {
      // Asked again as the link comes and goes, and every little while; why it failed is shown in Settings › Me
      // (DartAsk's words: most often "Open Uplink on your phone, then try again.").
      if (own == null) say('failed', '$e'.replaceFirst(RegExp(r'^[A-Za-z]*(Exception|Error)(\([^)]*\))?: ?'), ''));
    } finally {
      busy = false;
    }
  }

  if (own != null) say('done');
  DeskHandover.retry = () => unawaited(go(asked: true));
  link.addListener(() => unawaited(go()));
  Timer.periodic(const Duration(minutes: 1), (_) => unawaited(go()));
}

/// The installs named in a list of friends by username, as it is kept ([DeskOwnCalls.buddyJson]).
Set<String> _friendIds(String json) {
  try {
    return {
      for (final b in jsonDecode(json) as List)
        if (b is Map && b['i'] is String) b['i'] as String,
    };
  } catch (_) {
    return {};
  }
}

/// Whether the key the account's devices seal copies to each other with is held here (Net.mine).
bool _holdsMine() {
  final id = Net.instance.id;
  return id != null && Net.instance.byId(id) != null;
}

/// The phone's username, name and line ([answerHandover]'s `me`) taken on here: each the phone has and this computer has
/// not the same, or with [onlyMissing] each this computer has none of.
///
/// What was taken is kept (`me_from_phone`): a field emptied here on purpose (a username given up) is not filled again
/// with the same the phone still says, only with something new from it.
void _takeMe(AppState state, Object? me, {bool onlyMissing = false}) {
  if (me is! Map) return;
  Map<String, dynamic> taken;
  try {
    taken = (jsonDecode(state.choice('me_from_phone', '{}')) as Map).cast<String, dynamic>();
  } catch (_) {
    taken = {};
  }
  var changed = false;
  for (final (key, said) in [('me_username', me['u']), ('me_display', me['n']), ('me_bio', me['b'])]) {
    final value = '${said ?? ''}';
    final have = state.choice(key, '');
    if (value.isEmpty || have == value) continue;
    if (onlyMissing && (have.isNotEmpty || taken[key] == value)) continue;
    state.set(key, value);
    taken[key] = value;
    changed = true;
  }
  if (changed) state.set('me_from_phone', jsonEncode(taken));
}

/// The computer's app, once the splash is done: the phone's own screens over the link to the phone, with the
/// pairing wizard, the welcome or the frame as things stand ([DeskHome]).
class DesktopApp extends StatefulWidget {
  const DesktopApp({super.key, required this.sheet, required this.state, required this.link, required this.calls, required this.store, this.envPeers = const [], this.updates, this.accents, this.relaunch});
  final TokenSheet sheet;

  /// The stylesheets with the bubble colour chosen everywhere as the accent (lib/accent.dart); [sheet] alone where
  /// not given.
  final AccentSheets? accents;
  final AppState state;
  final PhoneLink link;
  final LinkCalls calls;
  final DeskStore store;

  /// Addresses of the phone given in the environment as the app was started, kept apart from those typed in Settings.
  final List<Peer> envPeers;
  final MacUpdates? updates;

  /// In place of opening the app again (restartApp), for a test.
  final Future<void> Function()? relaunch;

  @override
  State<DesktopApp> createState() => _DesktopAppState();
}

class _DesktopAppState extends State<DesktopApp> {
  /// This copy's navigator, its own: files dropped on the window are asked about on it (FilesShareIn). A key shared by
  /// every copy (a static one) carried one copy's pages, with the link they were made with, into the next mounted.
  final _navigator = GlobalKey<NavigatorState>(debugLabel: 'desk');

  /// Tells the title strip when a page comes to or goes from this navigator: its Back arrow closes it.
  final _rootWatch = DeskTitleBar.watch();

  /// [pages] as they are: a call being recorded shows in its banner over the call, whose Mixer opens the tracks full
  /// screen (lib/ui/recording_float.dart); nothing floats over the pages but the note that a call moved to another
  /// of the person's devices (lib/ui/call_moved_note.dart, GMFB-50).
  Widget _recorded(Widget pages) => CallMovedNote(child: RemoteCallNote(navigator: _navigator, child: pages));

  @override
  void initState() {
    super.initState();
    FilesShareIn.navigateWith(_navigator);
    SignInAsks.navigateWith(_navigator);
  }

  @override
  Widget build(BuildContext context) {
    final DesktopApp(:relaunch, :link, :calls, :store, :envPeers, :updates, :state, :accents, :sheet) = widget;
    return DeskScope(
      relaunch: relaunch,
      link: link,
      calls: calls,
      store: store,
      envPeers: envPeers,
      updates: updates,
      child: AppScope(
        state: state,
        child: ListenableBuilder(
          listenable: state,
          builder: (context, _) => WidgetsApp(
            title: 'Uplink',
            color: const Color(0xFF4F5BD5),
            debugShowCheckedModeBanner: false,
            navigatorKey: _navigator,
            pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) => PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
            // Each page that opens asks for a look for a newer version, as on the phone.
            navigatorObservers: [UpdateWatch(), AnalyticsWatch(), _rootWatch],
            builder: (context, child) => Directionality(textDirection: Words.instance.direction, child: GlacierTheme(
              sheet: accents?.of(state) ?? sheet,
              attrs: ghostAttrs(state, 'desktop'),
              typography: ghostTypography(state.emoji),
              // A window being dragged larger or smaller keeps its tokens until it has stood still a moment: they,
              // and all that is drawn from them, were made anew at every frame of the drag
              // (docs/performance-audit.md, finding 8).
              resizeSettle: deskResizeSettle,
              // A newer version says so with the card the phone has, at the top of the list (lib/ui/update_banner.dart).
              // On the Mac, the window's own title strip over everything (lib/desktop/ui/desk_title_bar.dart).
              // Over all of it, the title strip and toasts too, the lock screen while the app is locked
              // (lib/ui/app_lock_ui.dart, GMFB-46), with a strip of its own to move the window by.
              // The text size chosen in Settings, over every page, sheet and toast (GMFB-41, lib/ui/text_scale.dart).
              // Over all of that, while this copy is older than the least version let on, the cover that asks for the
              // update (lib/ui/required_version_gate.dart).
              child: AppTextScale(child: InkOverrides(
                child: RequiredVersionGate(desk: updates, dragStrip: true, child: AppLockGate(
                  dragStrip: true,
                  child: GlacierToastProvider(
                    // Under the title bar (the app's own strip on a Mac, the system's elsewhere), the Performance
                    // plugin's row while it is on (lib/ui/performance_row.dart). All of it gives way to the call's mini
                    // window while the window is that (GMFB-41, lib/ui/call_mini.dart), and is kept under it.
                    child: CallMiniFrame(
                      child: MacChrome.stripEnabled
                          // An overlay of the window's own over the strip and the pages, so what the strip's
                          // buttons open under themselves (the relay pill's map, lib/ui/relay_pill.dart) is drawn
                          // over the pages: the strip stands above the app's navigator and its overlay.
                          ? Overlay.wrap(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [DeskTitleBar(navigator: _navigator), Expanded(child: PerformanceUnder(navigator: _navigator, child: _recorded(child!)))]))
                          : PerformanceUnder(navigator: _navigator, child: _recorded(child!)),
                    ),
                  ),
                ),
              ))),
            )),
            home: const DeskHome(),
          ),
        ),
      ),
    );
  }
}

/// What a computer opens on. With a phone linked as it started: the conversations, or the wizard once it has been
/// unpaired. On its own (Sms.standalone): a username first, then linking a phone offered once and passed by as easily
/// (Matt, 2026-11-18: "make setting up SMS and such and linking to a phone an optional step"), then the conversations;
/// a phone linked later, from here or Settings › Your phone, opens the app again on it.
class DeskHome extends StatefulWidget {
  const DeskHome({super.key});

  @override
  State<DeskHome> createState() => _DeskHomeState();
}

class _DeskHomeState extends State<DeskHome> {
  /// Whether linking a phone has been offered and passed by; null until the choices are read.
  bool? _offered;

  /// The wizard, asked for from the offer.
  bool _linking = false;

  /// The app is about to open again: asked for once, however often the page is built meanwhile.
  bool _restarting = false;

  /// Whether signing in to an account has been offered on this paired computer (AccountOffer); null until read.
  bool? _accountOffered;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_accountOffered == null && Sms.paired && Sms.ownNetwork) {
      DeskScope.of(context).store.prefs().then((p) {
        if (mounted) setState(() => _accountOffered = p['account_offered'] == '1');
      });
    }
    if (_offered != null || !Sms.standalone) return;
    DeskScope.of(context).store.prefs().then((p) {
      if (mounted) setState(() => _offered = p['phone_offered'] == '1');
    });
  }

  /// Linking passed by: the app at once, and the choice kept so it is not offered again (Settings › Your phone has it).
  void _passBy() {
    final store = DeskScope.of(context).store;
    setState(() {
      _offered = true;
      _linking = false;
    });
    unawaited(store.prefs().then((p) => store.savePrefs({...p, 'phone_offered': '1'})));
  }

  /// Signing in passed by, or taken up: not offered again (Settings › Me has it).
  void _accountPassedBy() {
    final store = DeskScope.of(context).store;
    setState(() => _accountOffered = true);
    unawaited(store.prefs().then((p) => store.savePrefs({...p, 'account_offered': '1'})));
  }

  /// Opens the app again on its new footing, once.
  void _restart() {
    if (_restarting) return;
    _restarting = true;
    final relaunch = DeskScope.of(context).relaunch;
    Future.delayed(const Duration(milliseconds: 900), () async {
      await Sms.instance.prefsWritten();
      await restartApp(relaunch: relaunch);
    });
  }

  /// The pairing wizard filling the window, with a strip along its top that the window can be dragged by.
  Widget _wizard({String? skipLabel, VoidCallback? onSkip}) => Stack(children: [
        Positioned.fill(child: PairWizard(skipLabel: skipLabel, onSkip: onSkip)),
        PositionedDirectional(start: 0, end: 0, top: 0, height: 56, child: const WindowDragArea(child: SizedBox.expand())),
      ]);

  /// The window small for signing up or in and the offers around it, its own size for the app and the pairing
  /// wizard (lib/desktop/window_size.dart). Anything but the app itself is [setup]: the title strip holds none of the
  /// app's buttons over it (DeskTitleBar.setup), told after the frame, since the strip is built before this page.
  Widget _sized(bool compact, Widget child, {bool setup = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      DeskTitleBar.setup.value = setup;
      unawaited(DeskWindow.compact(compact));
    });
    return child;
  }

  @override
  Widget build(BuildContext context) {
    final link = DeskScope.of(context).link;
    return ListenableBuilder(
      listenable: Listenable.merge([link, Me.instance, Account.instance]),
      builder: (context, _) {
        final a = link.attempt;
        // Paired a moment ago: the wizard's last step is the conversations themselves.
        if (a != null && a.phase == 'done') WidgetsBinding.instance.addPostFrameCallback((_) => link.pairingShown());
        final linked = link.phone != null && (a == null || a.phase == 'done');
        if (!Sms.standalone) {
          if (linked) {
            // Become the same you as the phone a moment ago, and in no account: signing in offered once.
            if (Sms.ownNetwork && _accountOffered == false && !Account.instance.signedIn) {
              final calls = Sms.calls;
              return _sized(true, Stack(children: [
                Positioned.fill(
                  child: AccountOffer(
                    phoneUsername: calls is DeskOwnCalls ? calls.phoneAccount?.username : null,
                    onSignIn: () {
                      _accountPassedBy();
                      final name = calls is DeskOwnCalls ? calls.phoneAccount?.username ?? '' : '';
                      push(context, (_) => SignInScreen(username: name));
                    },
                    onSkip: _accountPassedBy,
                  ),
                ),
                PositionedDirectional(start: 0, end: 0, top: 0, height: 56, child: const WindowDragArea(child: SizedBox.expand())),
              ]));
            }
            return _sized(false, DeskShell(key: ValueKey(link.phone!.id)), setup: false);
          }
          // Unpaired since it opened: the wizard, or the app of its own again.
          return _sized(false, _wizard(skipLabel: 'Use without a phone', onSkip: _restart));
        }
        // Everything of its account deleted (signed out with everything, or removed from another device) on a computer
        // that can't open itself again (Windows, Linux): only that it is to be opened again, offline.
        if (Account.instance.ended) return _sized(true, const RestartScreen());
        // Its phone unpaired since it opened (Settings › Your phone): the app opens again on its own, its conversations
        // without the texts.
        if (Sms.phoneTexts && link.phone == null && a == null) {
          _restart();
          WidgetsBinding.instance.addPostFrameCallback((_) => DeskTitleBar.setup.value = true);
          return const LinkRestarting(phone: null);
        }
        // Linked from here or from Settings: the app opens again with the phone's texts beside its own.
        if (linked && !Sms.phoneTexts) {
          _restart();
          WidgetsBinding.instance.addPostFrameCallback((_) => DeskTitleBar.setup.value = true);
          return LinkRestarting(phone: link.phone!.name);
        }
        if (_linking) {
          return _sized(false, _wizard(
            skipLabel: 'Not now',
            onSkip: () {
              unawaited(link.cancelPairing());
              _passBy();
            },
          ));
        }
        // The username is how anyone reaches someone here (lib/standalone/welcome.dart).
        if (Me.instance.username == null) {
          return _sized(true, Stack(children: [
            Positioned.fill(child: StandaloneWelcome(onDone: () => setState(() {}))),
            PositionedDirectional(start: 0, end: 0, top: 0, height: 56, child: const WindowDragArea(child: SizedBox.expand())),
          ]));
        }
        // No offer to link a phone after the username (Matt, 2026-11-30: "there should only be two setups to entry"):
        // the username and the recovery words are all a computer of its own asks; a phone is linked from Settings ›
        // Your phone whenever it is wanted.
        return _sized(false, const DeskShell(key: ValueKey('alone')), setup: false);
      },
    );
  }
}

/// The launch splash in the app's look, before the app itself is there (lib/desktop/ui/launch_splash.dart).
class _SplashApp extends StatelessWidget {
  const _SplashApp({required this.sheet, required this.state, required this.step});

  final TokenSheet sheet;
  final AppState state;
  final ValueListenable<SplashStep> step;

  @override
  Widget build(BuildContext context) => WidgetsApp(
        title: 'Uplink',
        color: const Color(0xFF4F5BD5),
        debugShowCheckedModeBanner: false,
        builder: (context, _) => Directionality(textDirection: Words.instance.direction, child: GlacierTheme(
          sheet: sheet,
          attrs: ghostAttrs(state, 'desktop'),
          typography: ghostTypography(state.emoji),
          child: LaunchSplash(step: step),
        )),
      );
}
