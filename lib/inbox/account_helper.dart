import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../platform_info.dart';
import '../files/received_file.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;

import '../app_state.dart';
import '../desktop/store.dart';
import '../sms.dart';
import 'cookie_paste.dart';
import 'helper_start.dart';
import 'helper_store.dart';
import 'helper_watch.dart';
import 'inbox.dart';
import 'kept_writer.dart';
import 'signal.dart' show signalReactions;
import 'workspaces.dart';

/// What an account helper is to the app: lines out, lines in. A process in the app; a stand-in in a test.
abstract class HelperLink {
  /// What the helper says: answers (with the `id` of what was asked) and events (`ev`), one JSON object each.
  Stream<Map<String, Object?>> get heard;
  void say(Map<String, Object?> line);
  Future<void> close();
}

/// One of the services reached by an account helper (sidecar/ACCOUNT_HELPERS.md): what it is called, which helper
/// runs it, and how the person signs in (the cookies of a browser signed in to it).
@immutable
class HelperService {
  const HelperService({
    required this.id,
    required this.name,
    required this.helper,
    required this.library,
    required this.signInUrl,
    required this.cookieSite,
    required this.needed,
    this.optional = const [],
    this.onlyNeeded = false,
    required this.copyFrom,
    this.also = '',
    this.passcode = false,
    this.people = false,
    this.threads = false,
    this.workspaces = false,
    this.workspaceFeatures = WorkspaceFeature.values,
    this.sharesPresence = false,
  });

  /// What its workspaces offer beyond their channels (lib/inbox/workspaces.dart): Slack's everything; Discord's servers
  /// their channels alone for now (sidecar/discord/PROTOCOL.md, Servers).
  final List<WorkspaceFeature> workspaceFeatures;

  /// Its helper can show the person online in the service while they are online in Uplink ([onlineInUplink];
  /// sidecar/slack `active`): Slack's.
  final bool sharesPresence;

  /// Its helper keeps several workspaces at once, and says each chat's (sidecar/slack/PROTOCOL.md, Workspaces): Slack's.
  /// Each is a face on the navigation rail, opened as a circle is (lib/inbox/workspaces.dart).
  final bool workspaces;

  /// The service keeps threads, and its helper says a reply in one as a message that quotes the thread's first message
  /// and nothing else as a quote (Slack's: sidecar/slack/README.md, Threads). So here a message's quote is the thread
  /// it is in ([InboxMessage.thread]), and a reply that quotes a message goes into that message's thread.
  final bool threads;

  /// Its helper lists the service's people (`people`) and opens a chat with one where there is none (`open`;
  /// sidecar/ACCOUNT_HELPERS.md): Slack's, a workspace's members (GMFB-61). Elsewhere the people to start a chat with
  /// are those there is a chat with already.
  final bool people;

  /// Its sign-in asks for a passcode beside the cookies: X's, which opens the keys of its encrypted chats (X Chat;
  /// sidecar/twitter/README.md). Never kept: the helper keeps the keys it opens.
  final bool passcode;

  /// The network's id in the app ("messenger"), and its name as people know it.
  final String id;
  final String name;

  /// The helper's name: `<helper>-sidecar` beside the app on a computer, `lib<helper>sidecar.so` on the phone.
  final String helper;

  /// The open-source library the helper is built on, for the warning.
  final String library;

  /// Where the person signs in, in a private window, and the site whose cookies are copied.
  final String signInUrl;
  final String cookieSite;

  /// The cookies the helper cannot do without, and those it takes too where they are there.
  final List<String> needed;
  final List<String> optional;

  /// The helper uses none of the site's cookies but the [needed] ones (Discord's, whose sign-in is its token alone:
  /// sidecar/discord/session.go), so no other is taken though [optional] names none.
  final bool onlyNeeded;

  /// The names of the cookies taken from a sign-in, pasted or held, and so shared with the account's devices: the
  /// needed and the optional ones; null for every cookie of the site, where the service names no optional ones and
  /// its helper is given the whole site's (LinkedIn's). The browser extension's audit of 2026-12-11 (L5): what a
  /// sign-in does not need is not synced.
  Set<String>? get taken => optional.isEmpty && !onlyNeeded ? null : {...needed, ...optional};

  /// Which request to copy in the browser's developer tools, in words.
  final String copyFrom;

  /// Something more this service's sign-in does that the person should know first, added to the warning.
  final String also;

  /// What the person is told before signing in, and in its Settings. None of these services allows other apps.
  String get warning =>
      '$name doesn\'t support or allow other apps. Uplink signs in as you, with the session of a browser signed in to your account, through the open-source $library library, and behaves as the website does. $name may ask you to confirm it\'s you, sign that session out, or restrict accounts it finds using unofficial apps.${also.isEmpty ? '' : ' $also'}';
}

/// Facebook Messenger, Instagram and LinkedIn (Matt, 2026-11-20: "Let's do the feasible ones but skip X and google
/// voice").
const messengerService = HelperService(
  id: 'messenger',
  name: 'Messenger',
  helper: 'messenger',
  library: 'mautrix-meta',
  signInUrl: 'https://www.messenger.com/',
  cookieSite: 'messenger.com or facebook.com',
  needed: ['xs', 'c_user', 'datr'],
  optional: ['sb', 'fr', 'wd', 'presence', 'oo', 'dpr'],
  copyFrom: 'any request to www.messenger.com (or www.facebook.com)',
  // sidecar/messenger: encrypted chats need a device of their own on the account (README, "End-to-end encrypted chats").
  also: 'To read end-to-end encrypted chats Uplink is added to your account as another device, which Messenger lists among your devices; encrypted messages from before you sign in stay in Messenger.',
);
const instagramService = HelperService(
  id: 'instagram',
  name: 'Instagram',
  helper: 'instagram',
  library: 'mautrix-meta',
  signInUrl: 'https://www.instagram.com/direct/inbox/',
  cookieSite: 'instagram.com',
  needed: ['sessionid', 'csrftoken', 'ds_user_id'],
  optional: ['mid', 'ig_did', 'rur', 'shbid', 'shbts', 'datr', 'dpr'],
  copyFrom: 'any request to www.instagram.com',
);
const linkedInService = HelperService(
  id: 'linkedin',
  name: 'LinkedIn',
  helper: 'linkedin',
  library: 'mautrix-linkedin',
  signInUrl: 'https://www.linkedin.com/messaging/',
  cookieSite: 'linkedin.com',
  needed: ['li_at', 'JSESSIONID'],
  // The helper takes every cookie of the site it is given: LinkedIn checks more than the two that sign it in.
  optional: [],
  copyFrom: 'any request to www.linkedin.com/voyager',
);

/// Discord, X and Slack (Matt, 2026-11-21: "Implement the discord one Twitter and slack"): helpers on mautrix-discord's
/// discordgo, mautrix-twitter's twittermeow and mautrix-slack's Slack client (sidecar/discord, sidecar/twitter,
/// sidecar/slack). Discord's and Slack's sign-in is a token, not only cookies: it rides in the cookies as `token`, read
/// from a pasted request by [tokenIn] (Discord's authorization header, Slack's xoxc- token) or synced by the extension.
const discordService = HelperService(
  id: 'discord',
  name: 'Discord',
  helper: 'discord',
  library: 'mautrix-discord (discordgo)',
  signInUrl: 'https://discord.com/channels/@me',
  cookieSite: 'discord.com',
  needed: ['token'],
  // The helper takes the token and uses no cookie (sidecar/discord/session.go).
  onlyNeeded: true,
  copyFrom: 'any request to discord.com/api (the one with an authorization header)',
  also: 'Discord\'s terms forbid automating a user account, and Discord can disable an account it finds doing so.',
  // Each server the account is in is a workspace on the rail, its text channels under their categories (Matt,
  // 2026-12-09). Its direct messages are the account's, so they stay among the conversations. The rest of what a Slack
  // workspace offers is there (sidecar/discord/PROTOCOL.md, Servers), but browsing channels to join (Discord has none)
  // and signing in to each server on its own (one token is every server).
  workspaces: true,
  // Which servers are in Uplink is chosen on its settings page (Matt, 2026-12-10).
  workspaceFeatures: [WorkspaceFeature.search, WorkspaceFeature.people, WorkspaceFeature.newChannel, WorkspaceFeature.topic, WorkspaceFeature.pins, WorkspaceFeature.emoji, WorkspaceFeature.chooseSynced],
);
const xService = HelperService(
  id: 'twitter',
  name: 'X',
  helper: 'twitter',
  library: 'mautrix-twitter',
  signInUrl: 'https://x.com/messages',
  cookieSite: 'x.com',
  needed: ['auth_token', 'ct0'],
  // What the helper names (sidecar/twitter/session.go): twid names the account, wanted but not needed. Not tried
  // against x.com with the rest of the site's cookies left out (the extension's audit, 2026-12-11, L5).
  optional: ['twid'],
  copyFrom: 'any request to x.com/i/api',
  passcode: true,
  also: 'X\'s messages are end-to-end encrypted (X Chat): Uplink asks for your 4-digit X Chat passcode once, to open their keys. X locks X Chat after a few wrong passcodes.',
);
const slackService = HelperService(
  id: 'slack',
  name: 'Slack',
  helper: 'slack',
  library: 'mautrix-slack',
  signInUrl: 'https://app.slack.com/client',
  cookieSite: 'slack.com',
  needed: ['d', 'token'],
  // What the helper names beside them (sidecar/slack/session.go). Not tried against slack.com with the rest of the
  // site's cookies left out (the extension's audit, 2026-12-11, L5).
  optional: ['d-s', 'b'],
  copyFrom: 'any request to your workspace\'s slack.com/api (one with a token in it)',
  also: 'Each workspace is signed in with its own token, and its admins may sign the session out.',
  people: true,
  threads: true,
  workspaces: true,
  // Everything a workspace offers but choosing which are in Uplink: a Slack workspace is signed in to, or out of, alone.
  workspaceFeatures: [
    WorkspaceFeature.search, WorkspaceFeature.people, WorkspaceFeature.browse, WorkspaceFeature.newChannel, WorkspaceFeature.topic, WorkspaceFeature.purpose, //
    WorkspaceFeature.pins, WorkspaceFeature.emoji, WorkspaceFeature.dms, WorkspaceFeature.signInEach,
  ],
  sharesPresence: true,
);

/// A network reached by an account helper: Messenger, Instagram or LinkedIn. The helper (sidecar/messenger,
/// sidecar/instagram, sidecar/linkedin) runs as a child process and speaks sidecar/ACCOUNT_HELPERS.md; this class is
/// the same for all three, told apart by [service].
///
/// Signing in is the cookies of a browser signed in to the account, pasted as a copied request ([signIn]), after the
/// warning ([HelperService.warning]) is agreed to. The service lists the chats (`chat` events) and sends what is said
/// from then on; older messages of a chat are asked for as it is opened and scrolled ([load]). What has come is kept
/// here ([_file]), the newest [_mostKept] of a chat, so the list is there before the helper has connected.
class AccountHelper extends InboxNetwork with HelperWatch implements InboxWorkspaces, WorkspaceSwitch {
  AccountHelper(this.service, {this.soon = false, this.link, this.folder}) {
    if (service.sharesPresence) onlineInUplink.addListener(_sayOnline);
  }

  /// Tells the helper whether the person is online in Uplink, while signed in ([HelperService.sharesPresence]).
  void _sayOnline() {
    if (_disposed || _state != InboxState.ready || !service.sharesPresence) return;
    unawaited(_ask('active', {'on': onlineInUplink.value}).then((_) {}, onError: (Object e) => debugPrint('${service.id} active: $e')));
  }

  final HelperService service;

  @override
  final bool soon;

  /// The helper, in a test. Null: the process, once [start] finds it.
  final Future<HelperLink?> Function()? link;

  /// Where the helper's session and the chats kept here are. Null: this app's own folder.
  final String? folder;

  @override
  String get id => service.id;
  @override
  String get name => service.name;

  static const _mostKept = 400;

  // The running helper and what it is asked: each request goes out under the next number ([_asked]) and its answer
  // completes the one waiting under it.
  HelperLink? _link;
  StreamSubscription<Map<String, Object?>>? _sub;
  AppState? _app;
  InboxState _state = InboxState.unavailable;
  String? _error, _account, _me;
  bool _busy = false;
  int _asked = 0;
  final Map<int, Completer<Object?>> _waiting = {};

  /// The chats, as the service describes each, and each one's messages kept here, oldest first.
  final Map<String, Map<String, Object?>> _chats = {};
  final Map<String, List<Map<String, Object?>>> _messages = {};

  /// Names and pictures by the service's id for a person.
  final Map<String, String> _names = {};
  final Map<String, String> _avatars = {};

  /// The service's people the helper has listed ([findPeople]), by their id: name and handle. For this run only.
  final Map<String, ({String name, String handle})> _listed = {};

  /// Chats whose older messages have all come, and those being asked for now.
  final Set<String> _exhausted = {};
  final Set<String> _loading = {};

  /// Attachments by the number the screens know them by, and their files once brought down.
  final Map<int, Map<String, Object?>> _pointers = {};
  final Map<int, String> _files = {};

  @override
  InboxState get state => _state;
  @override
  InboxStep get step => _state == InboxState.signedOut || _state == InboxState.signingIn ? InboxStep.credentials : InboxStep.none;
  @override
  String? get error => _error;
  @override
  String? get account => _account;

  /// The cookies are with the service, being checked.
  bool get signingIn => _busy;

  /// A service's own folder on this device: under the app's files on the phone, the desktop store's on a computer.
  static String _dirOf(HelperService s) => PlatformInfo.isAndroid ? '${Directory.systemTemp.parent.path}/files/${s.id}' : '${DeskStore.defaultDir().path}/${s.id}';

  /// Deletes what a service no longer offered kept on this device: its helper's session and the chats kept here.
  static Future<void> forget(HelperService s, {String? folder}) async {
    try {
      final dir = Directory(folder ?? _dirOf(s));
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  String get _dir => folder ?? (PlatformInfo.isAndroid ? '${Directory.systemTemp.parent.path}/files/${service.id}' : '${DeskStore.defaultDir().path}/${service.id}');
  File get _file => File('$_dir/chats.json');

  /// A start under way: asked again meanwhile (a synced sign-in switching the plugin on while the app's own start is
  /// still finding the helper), it waits for that one rather than start a second helper on the same folder.
  Future<void>? _starting;

  @override
  Future<void> start(AppState app) {
    final going = _starting;
    if (going != null) return going;
    return _starting = _start(app).whenComplete(() => _starting = null);
  }

  Future<void> _start(AppState app) async {
    _app = app;
    if (soon) return;
    helperAsked();
    final link = await (this.link ?? _process)();
    if (link == null) {
      _state = InboxState.unavailable;
      _error = HelperStore.instance.error(service.helper) ?? 'The ${service.name} helper isn\'t in this build.';
      notifyListeners();
      return;
    }
    _read();
    _listen(link);
    _state = InboxState.signedOut;
    notifyListeners();
    await _askWhere();
  }

  /// Hears [link], the helper now running, and knows when it ends.
  void _listen(HelperLink link) {
    helperUp();
    _link = link;
    _sub = link.heard.listen(_heard, onDone: () => _ended(link));
  }

  /// Asks the helper just started whether it is signed in, and to whom; [again] where it was started after an end.
  Future<void> _askWhere({bool again = false}) async {
    // Signed out of while no helper was there to hear it: told first.
    if (signOutWaits && !await _signOutAgain()) return;
    try {
      final s = (await _ask('status') as Map?) ?? const {};
      if (s['linked'] == true) {
        _signedIn(s);
      } else if (again) {
        // Not signed in, though it may have been before it ended.
        if (_state == InboxState.ready) _state = InboxState.signedOut;
        if (_error == keepsStopping) _error = null;
        notifyListeners();
      }
      if (s['linked'] == false) await _clearLeft();
    } catch (_) {}
  }

  /// The helper ended (a crash, or the system let it go): whatever waited on it fails, and it is started again
  /// (lib/inbox/helper_watch.dart). What it was signed in to still shows meanwhile.
  void _ended(HelperLink link) {
    if (!identical(_link, link) || _disposed) return;
    _link = null;
    unawaited(_sub?.cancel());
    _sub = null;
    final waiting = [..._waiting.values];
    _waiting.clear();
    for (final w in waiting) {
      if (!w.isCompleted) w.completeError(StateError('${service.name} isn\'t running'));
    }
    _stopped();
  }

  /// Its next start is asked for, and said where it has ended a few times in a row.
  void _stopped() {
    helperEnded(_startAgain);
    if (troubled) _error = HelperStore.instance.error(service.helper) ?? keepsStopping;
    notifyListeners();
  }

  Future<void> _startAgain(bool Function() wanted) async {
    if (_disposed || _link != null) return;
    final link = await (this.link ?? _process)();
    // Switched off meanwhile, or started by the person.
    if (_disposed || _link != null || !wanted()) return unawaited(link?.close());
    if (link == null) return _stopped();
    _listen(link);
    // Signed out of meanwhile.
    if (_state == InboxState.unavailable) _state = InboxState.signedOut;
    await _askWhere(again: true);
  }

  @override
  String? get helperName => service.helper;

  @override
  Future<bool> keptHere(AppState app) async {
    final dir = Directory(_dir);
    return await dir.exists() && !await dir.list().isEmpty;
  }

  /// The key the helper's session file is sealed with (lib/inbox/helper_start.dart), once it has been started.
  Uint8List? _sealKey;

  /// The helper: beside the app on a computer where this copy carries it (Contents/Helpers on a Mac, the program's
  /// folder on Windows and Linux), else fetched (lib/inbox/helper_store.dart); the phone's native libraries on Android.
  Future<HelperLink?> _process() async {
    String? binary;
    final h = service.helper;
    if (PlatformInfo.isAndroid) {
      try {
        binary = await const MethodChannel('ghost_messaging/sms').invokeMethod<String>('helperPath', {'name': '${h}sidecar'});
      } catch (_) {}
    } else if (PlatformInfo.isMacOS || PlatformInfo.isWindows || PlatformInfo.isLinux) {
      // Beside the app where this copy carries it (and, in a build of one's own, where helperPlace says), else fetched
      // and held to its pin (lib/inbox/helper_store.dart).
      binary = await HelperStore.instance.locate(h, beside: [?helperPlace('$h-sidecar', env: 'GHOST_${h.toUpperCase()}SIDECAR')]);
    }
    if (binary == null || !File(binary).existsSync()) return null;
    await Directory(_dir).create(recursive: true);
    try {
      _sealKey = await HelperSeal.keyFor(service.id, _dir);
      return _ProcessLink(await HelperSeal.start(binary, _dir, key: _sealKey), service.id);
    } catch (_) {
      return null;
    }
  }

  /// The sign-in this device holds now, as the cookies (and Discord's and Slack's token) a synced entry carries: read
  /// back from the helper's own session.json, so a sign-in made before sign-ins were shared, or whose sharing failed,
  /// still reaches the account's other devices (CurlSync.pull; Matt, 2026-11-27: "if a connection is setup on one
  /// device but not another on the same account it gets sent over"). Null where it is not signed in, or what the helper
  /// keeps lacks a cookie the service needs.
  Future<Map<String, String>?> heldSignIn() async {
    if (_state != InboxState.ready) return null;
    try {
      // A helper of several workspaces keeps a list of sign-ins, one each (Slack's sessions.json): the first is the one a
      // synced entry carries, as a service has one entry; the rest are added on each device by hand.
      final name = await File('$_dir/sessions.json').exists() ? 'sessions.json' : 'session.json';
      final f = File('$_dir/$name');
      if (!await f.exists()) return null;
      final text = HelperSeal.open(await f.readAsBytes(), name: name, key: _sealKey);
      if (text == null) return null;
      final read = jsonDecode(text);
      final first = read is List ? read.whereType<Map>().firstOrNull : read;
      if (first is! Map) return null;
      final m = first.cast<String, Object?>();
      // Only the cookies the service takes, as a pasted sign-in shares ([cookiesOf]): a helper may keep more of the site's.
      final named = service.taken;
      final out = <String, String>{
        for (final e in ((m['cookies'] as Map?) ?? const {}).entries)
          if ('${e.value}'.isNotEmpty && (named == null || named.contains('${e.key}'))) '${e.key}': '${e.value}',
      };
      final token = m['token'];
      if (token is String && token.isNotEmpty) out['token'] = token;
      if (out.isEmpty || cookiesMissing(out, service.needed).isNotEmpty) return null;
      return out;
    } catch (_) {
      return null;
    }
  }

  // --- signing in ---------------------------------------------------------------------------------------------------

  /// The cookies in what was pasted that this service's helper takes: the needed and the optional ones, or every
  /// cookie where the service names no optional ones (LinkedIn's helper is given the whole site's).
  Map<String, String> cookiesOf(String pasted) {
    final cookies = cookiesIn(pasted, names: service.taken ?? const {});
    // Discord's and Slack's token is not a cookie: it is in the request itself (or in the synced entry, already there).
    if (service.needed.contains('token') && !cookies.containsKey('token')) {
      final token = tokenIn(pasted);
      if (token != null) cookies['token'] = token;
    }
    return cookies;
  }

  /// Told of a sign-in made on this device by what was pasted (not one that came synced), so every device on the Uplink
  /// account is signed in too (CurlSync.share; Matt, 2026-11-21: "if i login to discord or something the curl should
  /// automatically be applied to all devices using the same ghost messaging account"). Null in a test.
  static void Function(String serviceId, Map<String, String> cookies)? onShare;

  /// Signs in with the cookies in [pasted] (a copied request, a Cookie header, or the pairs; and [passcode], where the
  /// service asks for one): only after the person has agreed to the warning (lib/ui/inbox_signin_helper.dart). False,
  /// with [error] saying why, where it did not. [share] false: a sign-in that came synced from another device, not
  /// told on to [onShare] again.
  Future<bool> signIn(String pasted, {String? passcode, bool share = true}) async {
    if (_link == null) return false;
    final cookies = cookiesOf(pasted);
    final missing = cookiesMissing(cookies, service.needed);
    final code = passcode?.trim() ?? '';
    if (service.passcode && !RegExp(r'^[0-9]{4}$').hasMatch(code)) {
      _error = 'Enter your 4-digit ${service.name} Chat passcode, the one ${service.name} asks for on its messages page.';
      notifyListeners();
      return false;
    }
    if (missing.isNotEmpty) {
      _error = cookies.isEmpty
          ? 'No ${service.name} cookies in that. Copy ${service.copyFrom} as cURL, and paste all of it.'
          : 'That is missing ${missing.join(', ')}. Make sure you\'re signed in, then copy ${service.copyFrom} again.';
      notifyListeners();
      return false;
    }
    _error = null;
    _busy = true;
    // Another workspace added beside those signed in (lib/inbox/workspaces.dart): they stay signed in meanwhile, and
    // after a failure.
    final adding = service.workspaces && _state == InboxState.ready;
    if (!adding) _state = InboxState.signingIn;
    notifyListeners();
    if (!await _signOutAgain()) {
      _busy = false;
      _error = stillSignedIn;
      _state = InboxState.signedOut;
      notifyListeners();
      return false;
    }
    try {
      final s = (await _ask('sign_in', {'cookies': cookies, if (service.passcode) 'passcode': code}) as Map?) ?? const {};
      if (adding) {
        _busy = false;
        if (s['team'] is String) _takeWorkspace({'id': s['team'], 'name': s['team_name'] ?? '', 'domain': s['team_domain'] ?? '', 'me': s['me'] ?? '', 'my_name': s['name'] ?? ''});
        unawaited(_readWorkspaces());
        unawaited(_listChats());
        if (share) onShare?.call(service.id, cookies);
        notifyListeners();
        return true;
      }
      _busy = false;
      if (_state != InboxState.ready) _signedIn(s);
      if (share) onShare?.call(service.id, cookies);
      return true;
    } catch (e) {
      _busy = false;
      _error = _words(e);
      if (!adding) _state = InboxState.signedOut;
      notifyListeners();
      return false;
    }
  }

  /// An error as the person is shown it: the helper's own words where it gave them.
  static String _words(Object e) => e is StateError ? e.message : '$e';

  /// The helper is signed in (its `status` answer, a `sign_in` answer or a `linked` event): takes whose account it is
  /// and asks for the chats.
  void _signedIn(Map s) {
    if (signOutWaits) {
      unawaited(_signOutAgain());
      return;
    }
    final handle = (s['handle'] as String?)?.trim() ?? '';
    final name = (s['name'] as String?)?.trim() ?? '';
    _account = handle.isNotEmpty ? '@$handle' : (name.isNotEmpty ? name : null);
    _me = (s['me'] as String?)?.trim();
    _state = InboxState.ready;
    _error = null;
    if (service.workspaces) {
      for (final w in s['workspaces'] as List? ?? const []) {
        if (w is Map) _takeWorkspace(w);
      }
      unawaited(_readWorkspaces());
    }
    notifyListeners();
    unawaited(_tellOff());
    _sayOnline();
    unawaited(_listChats());
  }

  /// The service's own list of chats, asked for as the helper connects.
  Future<void> _listChats() async {
    try {
      final chats = (await _ask('chats')) as List? ?? const [];
      // One that comes after a sign-out is not taken.
      if (_state != InboxState.ready || signOutWaits) return;
      for (final c in chats) {
        _takeChat((c as Map).cast<String, Object?>());
      }
      _save();
      notifyListeners();
    } catch (_) {}
  }

  /// Told of a service signed out of here, so that the account stops keeping its sign-in (CurlSync.unshare; Matt,
  /// 2026-12-11: signing out removes it from the relay's copy). Null in a test.
  static void Function(String serviceId)? onUnshare;

  /// [shared] false: this device is signed out of the Uplink account, not the person out of the service, so what the
  /// account keeps for its other devices stays.
  /// Tells a helper that came up signed in of a sign-out the one before it did not hear.
  Future<bool> _signOutAgain() => sayOut(() => _ask('unlink'), _letGo);

  @override
  Future<void> signOut({bool shared = true}) async {
    if (shared) onUnshare?.call(service.id);
    // Where the helper doesn't hear it (it ended, or is stuck), the next one is told ([_signOutAgain]).
    signOutWaits = true;
    if (!await _signOutAgain()) await _letGo();
    _state = _link == null && !helperComing ? InboxState.unavailable : InboxState.signedOut;
    _error = null;
    _save();
    notifyListeners();
  }

  /// Lets go of what is kept of the account here, and the files brought down for it.
  Future<void> _letGo() async {
    _forget();
    // At once, and after a write already begun, which would land on top of it: closed before it is written, the app
    // would find it all again.
    await _writing;
    _save();
    flush();
    await forgetHelperFiles(_dir);
  }

  @override
  Future<void> clearLeft(AppState app) async {
    if (app.choice('inbox_on_$id', '') == 'off') await clearLeftBehind(_dir);
  }

  /// The helper says nobody is signed in: what an earlier sign-out left here goes ([leftBehind]).
  Future<void> _clearLeft() async {
    if (await leftBehind(_dir) && _state == InboxState.signedOut) await _letGo();
  }

  /// Drops everything held of the account in memory, on signing out.
  void _forget() {
    _chats.clear();
    _messages.clear();
    _names.clear();
    _avatars.clear();
    _files.clear();
    _pointers.clear();
    _exhausted.clear();
    _listed.clear();
    _workspaces.clear();
    _channelList.clear();
    _presence.clear();
    _typing.clear();
    _account = null;
    _me = null;
  }

  // --- what the helper says ---------------------------------------------------------------------------------------

  /// One line from the helper: the answer to something asked (it has `ok` and the request's `id`), or an event.
  void _heard(Map<String, Object?> m) {
    final id = m['id'];
    if (id is num && m.containsKey('ok')) {
      final w = _waiting.remove(id.toInt());
      if (w == null) return;
      m['ok'] == true ? w.complete(m['result']) : w.completeError(StateError('${m['error'] ?? '${service.name} did not answer'}'));
      return;
    }
    // Signed out of, and this helper not told yet: nothing it says of the account is taken.
    if (signOutWaits) {
      if (m['ev'] == 'linked') unawaited(_signOutAgain());
      return;
    }
    switch (m['ev']) {
      case 'linked':
        _signedIn(m);
      case 'unlinked':
        // One workspace of several ended: that one goes, the others carry on (lib/inbox/workspaces.dart).
        final team = '${m['team'] ?? ''}';
        if (team.isNotEmpty && _workspaces.length > 1 && _workspaces.containsKey(team)) {
          _dropWorkspace(team);
          _error = (m['error'] as String?)?.trim();
          notifyListeners();
          break;
        }
        // The service ended the session: what is kept stays to be read, and signing in again carries on.
        _account = null;
        _state = InboxState.signedOut;
        final why = (m['error'] as String?)?.trim() ?? '';
        _error = why.isNotEmpty ? why : '${service.name} signed this session out. Sign in again to carry on.';
        notifyListeners();
      case 'connected':
        if (_state == InboxState.ready) unawaited(_tellOff());
        if (_state == InboxState.ready) unawaited(_listChats());
        if (_state == InboxState.ready && service.workspaces) unawaited(_readWorkspaces());
      case 'workspaces':
        // Discord's servers changed (one joined, left or renamed; icons fetched).
        if (_state == InboxState.ready) unawaited(_readWorkspaces());
      case 'muted':
        // What is muted in the service changed (a Discord server or channel muted or unmuted there, or a mute for a
        // while ran out): the chats of it were said again first; the workspaces and the channels listed are read again.
        if (_state == InboxState.ready) unawaited(_mutesChanged(m['team'] is String ? m['team'] as String : null));
      case 'chat':
        _takeChat(m);
        _save();
        notifyListeners();
      case 'name':
        _takeName(m);
        _save();
        notifyListeners();
      case 'message':
        if (_take(m)) {
          final chat = '${m['chat']}';
          final c = _chats[chat]!;
          final ts = (m['ts'] as num?)?.toInt();
          if (m['mine'] == true) {
            // Nothing to count.
          } else if (chat == _watching) {
            // On screen: not counted, and the service is still to be told it was read ([markRead]; GMFB-62).
            _arrivedOpen.add(chat);
          } else if (ts == null || ts > ((c['read_at'] as int?) ?? 0)) {
            // One from before what was read here, said again by the service, is not unread again (GMFB-62).
            c['unread'] = ((c['unread'] as int?) ?? 0) + 1;
          }
          _save();
          notifyListeners();
        }
      case 'edited':
        final msg = _find('${m['chat']}', '${m['target']}');
        if (msg != null) {
          msg['text'] = m['text'] ?? '';
          msg['edited'] = true;
          _save();
          notifyListeners();
        }
      case 'cards':
        // An app's cards changed (an alert resolved): the new ones in place of the old.
        final msg = _find('${m['chat']}', '${m['target']}');
        if (msg != null) {
          final cards = m['cards'] as List? ?? const [];
          if (cards.isEmpty) {
            msg.remove('cards');
          } else {
            msg['cards'] = cards;
          }
          if (m['cards_only'] == true) {
            msg['cards_only'] = true;
          } else {
            msg.remove('cards_only');
          }
          _save();
          notifyListeners();
        }
      case 'reaction':
        _reaction(m);
      case 'receipt':
        final chat = '${m['chat']}';
        // This account's own, read in the service's own app: the chat is read here too.
        if (_me != null && '${m['from'] ?? ''}' == _me) {
          final c = _chats[chat];
          if (c != null && (c['unread'] as int? ?? 0) != 0) {
            c['unread'] = 0;
            _readTo(chat, c);
            _save();
            notifyListeners();
          }
          break;
        }
        // Read up to a message (by its id, or where the service gives only a time, `ts`): every one of this account's
        // own up to it, in time.
        final list = _messages[chat] ?? const <Map<String, Object?>>[];
        final upTo = (_find(chat, '${m['id'] ?? ''}')?['ts'] as int?) ?? (m['ts'] as num?)?.toInt();
        final kind = m['kind'] == 'read' ? 'read' : 'delivered';
        for (final x in list) {
          if (x['mine'] != true || x['state'] == 'read' || x['state'] == 'sending' || x['state'] == 'failed') continue;
          if (upTo == null ? x['id'] == '${m['id']}' : (x['ts'] as int) <= upTo) x['state'] = kind;
        }
        _save();
        notifyListeners();
      case 'deleted':
        _messages['${m['chat']}']?.removeWhere((x) => x['id'] == '${m['target']}');
        _save();
        notifyListeners();
      case 'typing':
        _heardTyping('${m['chat'] ?? ''}', '${m['from'] ?? ''}');
      case 'presence':
        final who = '${m['id'] ?? ''}';
        if (who.isNotEmpty) {
          _presence[who] = '${m['presence'] ?? ''}';
          notifyListeners();
        }
      case 'left':
        final chat = '${m['chat'] ?? ''}';
        final c = _chats[chat];
        if (c != null) {
          c['member'] = false;
          _channelList.remove(_teamOf(chat));
          _save();
          notifyListeners();
        }
    }
  }

  /// A chat as the service describes it: its title, who is in it, its picture, what is unread.
  void _takeChat(Map<String, Object?> m) {
    final chat = (m['id'] as String?) ?? '';
    if (chat.isEmpty) return;
    final c = _chats.putIfAbsent(chat, () => {'unread': 0, 'last': 0});
    final title = (m['title'] as String?)?.trim() ?? '';
    if (title.isNotEmpty) c['title'] = title;
    if (m.containsKey('group')) c['group'] = m['group'] == true;
    if (m['avatar'] is String && (m['avatar'] as String).isNotEmpty) c['avatar'] = m['avatar'];
    final last = (m['last'] as num?)?.toInt() ?? 0;
    // The newest activity the service itself has named, apart from `last`, which a message sent from here moves by
    // this device's clock.
    if (last > ((c['listed_at'] as int?) ?? 0)) c['listed_at'] = last;
    if (m['unread'] is num && chat != _watching) {
      var unread = (m['unread'] as num).toInt();
      // Read here, and the service says something waits though nothing in the chat is newer than what was read: it
      // stays read, and the service is told again, once (GMFB-62, Matt, Android 0.12.26: "Every time i tab back into
      // the app Facebook messenger messages are getting marked as unread". Back in front the helper connects again
      // and the service's list is taken; its count stood over what was read here, and Messenger's is partly a guess,
      // sidecar/messenger's unreadOf).
      final readAt = (c['read_at'] as int?) ?? 0;
      if (unread > 0 && last > 0 && last <= readAt) {
        unread = 0;
        if (_retold[chat] != readAt) {
          _retold[chat] = readAt;
          unawaited(_tellRead(chat));
        }
      }
      c['unread'] = unread;
    }
    if (last > ((c['last'] as int?) ?? 0)) c['last'] = last;
    final snippet = (m['snippet'] as String?)?.trim() ?? '';
    if (snippet.isNotEmpty) {
      c['snippet'] = snippet;
      c['snippet_mine'] = m['snippet_mine'] == true;
      c['snippet_at'] = last;
    }
    // What a workspace's chat says of itself (sidecar/slack/PROTOCOL.md, Workspaces): which workspace, what kind of chat,
    // a channel's name, topic and what it is for, whether this account is in it, and how many times it is named.
    // Discord's say more of a channel (sidecar/discord/PROTOCOL.md, Servers): its category and place, whether this
    // account may write in it, its slowmode, whether it is muted there.
    for (final k in const ['team', 'kind', 'name', 'topic', 'purpose', 'category', 'category_id', 'parent', 'parent_name']) {
      if (m[k] is String) c[k] = m[k];
    }
    for (final k in const ['archived', 'member', 'can_send', 'nsfw', 'announce', 'thread']) {
      if (m[k] is bool) c[k] = m[k];
    }
    if (service.workspaces && m['muted'] is bool) {
      c['muted_there'] = m['muted'];
      // Muted for a while: until then (Discord's mute for an hour, say). The helper says the chat again as it ends.
      final until = (m['muted_until'] as num?)?.toInt() ?? 0;
      if (until > 0 && m['muted'] == true) {
        c['muted_until'] = until;
      } else {
        c.remove('muted_until');
      }
    }
    for (final k in const ['category_position', 'position', 'slowmode']) {
      if (m[k] is num) c[k] = (m[k] as num).toInt();
    }
    if (m['mentions'] is num && chat != _watching) c['mentions'] = (m['mentions'] as num).toInt();
    final members = <Map<String, Object?>>[];
    for (final p in (m['members'] as List? ?? const [])) {
      if (p is! Map) continue;
      final who = '${p['id'] ?? ''}';
      if (who.isEmpty) continue;
      final name = (p['name'] as String?)?.trim() ?? '';
      if (name.isNotEmpty) _names[who] = name;
      members.add({'id': who});
    }
    if (members.isNotEmpty) c['members'] = members;
  }

  /// Someone's name, as the helper found it. An empty name never stands in for one.
  void _takeName(Map m) {
    final who = '${m['id'] ?? ''}';
    if (who.isEmpty) return;
    final name = (m['name'] as String?)?.trim() ?? '';
    final handle = (m['handle'] as String?)?.trim() ?? '';
    if (name.isNotEmpty) {
      _names[who] = name;
    } else if (handle.isNotEmpty) {
      _names.putIfAbsent(who, () => '@$handle');
    }
    if (m['avatar'] is String && (m['avatar'] as String).isNotEmpty) _avatars[who] = m['avatar'] as String;
  }

  /// Keeps a message in its chat; false if it was here already.
  bool _take(Map<String, Object?> m) {
    final chat = '${m['chat'] ?? ''}';
    if (chat.isEmpty) return false;
    final from = '${m['from'] ?? ''}';
    final name = (m['name'] as String?)?.trim() ?? '';
    if (name.isNotEmpty && m['mine'] != true && from.isNotEmpty) _names.putIfAbsent(from, () => name);
    final list = _messages.putIfAbsent(chat, () => []);
    final mid = '${m['id'] ?? ''}';
    final ts = (m['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
    if (mid.isNotEmpty) {
      final had = list.where((x) => x['id'] == mid).firstOrNull;
      if (had != null) {
        // Said again with cards this device kept it without (from before the helper sent them): those added.
        if (m['cards'] is List && (m['cards'] as List).isNotEmpty && had['cards'] == null) {
          had['cards'] = m['cards'];
          if (m['cards_only'] == true) had['cards_only'] = true;
          _save();
          notifyListeners();
        }
        return false;
      }
      // This account's own, sent from here a moment ago and now said back by the service: the one bubble, confirmed.
      if (m['mine'] == true) {
        final pending = list.where((x) => x['state'] == 'sending' && x['text'] == (m['text'] ?? '')).firstOrNull;
        if (pending != null) {
          pending['id'] = mid;
          pending['ts'] = ts;
          pending['state'] = 'sent';
          return true;
        }
      }
    }
    list.add({
      'id': mid.isEmpty ? 'in-$ts' : mid,
      'ts': ts,
      'from': from,
      'mine': m['mine'] == true,
      'text': m['text'] ?? '',
      'media': m['media'] ?? const [],
      'state': m['mine'] == true ? 'sent' : 'received',
      if (m['quote'] is Map) 'quote': m['quote'],
      if (m['cards'] is List && (m['cards'] as List).isNotEmpty) 'cards': m['cards'],
      if (m['cards_only'] == true) 'cards_only': true,
      // The reactions it already has: who → which, or a list of `{"from", "emoji"}` as a helper's history gives them.
      if (m['reactions'] is Map) 'reactions': m['reactions'],
      if (m['reactions'] is List)
        'reactions': {for (final r in m['reactions'] as List) if (r is Map && '${r['emoji'] ?? ''}'.isNotEmpty) '${r['from'] ?? ''}': '${r['emoji']}'},
    });
    list.sort((a, b) => (a['ts'] as int).compareTo(b['ts'] as int));
    final c = _chats.putIfAbsent(chat, () => {'unread': 0, 'last': 0});
    if (m.containsKey('group')) c.putIfAbsent('group', () => m['group'] == true);
    // A reply in a thread leaves its channel where it is, as in Slack's own sidebar ([_inThread]).
    if (!_inThread(m) && ts > ((c['last'] as int?) ?? 0)) c['last'] = ts;
    return true;
  }

  Map<String, Object?>? _find(String chatId, String messageId) => (_messages[chatId] ?? const []).where((x) => x['id'] == messageId).firstOrNull;

  /// Sets or takes away one person's reaction to a message kept here: each person has one at most.
  void _reaction(Map<String, Object?> m) {
    final msg = _find('${m['chat']}', '${m['target']}');
    if (msg == null) return;
    final from = '${m['from'] ?? ''}';
    final reactions = Map<String, Object?>.from(msg['reactions'] as Map? ?? const {});
    if (m['remove'] == true || '${m['emoji'] ?? ''}'.isEmpty) {
      reactions.remove(from);
    } else {
      reactions[from] = '${m['emoji']}';
    }
    msg['reactions'] = reactions;
    _save();
    notifyListeners();
  }

  // --- people to start a chat with (GMFB-61) ----------------------------------------------------------------------

  /// The chat between this account and one other person, by that person's id: the chats that are not groups and
  /// name one member. Not those deleted or blocked here, nor those held back (the Human check plugin).
  Map<String, String> get _direct {
    final gone = {...localList('deleted'), ...localList('blocked'), ...heldIds};
    final out = <String, String>{};
    for (final e in _chats.entries) {
      if (e.value['group'] == true || gone.contains(e.key)) continue;
      final members = (e.value['members'] as List? ?? const []);
      if (members.length != 1 || members.first is! Map) continue;
      final who = '${(members.first as Map)['id'] ?? ''}';
      if (who.isNotEmpty && who != _me) out.putIfAbsent(who, () => e.key);
    }
    return out;
  }

  /// Everyone there is a chat with, and whoever the helper has listed besides (Slack's members, once looked for).
  /// Not [contacts]: none of these services has contacts as a phone does, and who is a contact is what says who is a
  /// stranger (lib/inbox/human_check.dart), which someone is not for having written.
  List<InboxContact> get _people {
    if (_state != InboxState.ready) return const [];
    final out = <InboxContact>[];
    final direct = _direct;
    for (final who in direct.keys) {
      final name = (_names[who] ?? '').isNotEmpty ? _names[who]! : _titleOf(direct[who]!, _chats[direct[who]!]!);
      final handle = _listed[who]?.handle ?? '';
      out.add(InboxContact(network: id, id: who, name: name, avatar: _avatars[who] ?? _chats[direct[who]!]!['avatar'] as String?, handle: handle.isEmpty ? null : '@$handle'));
    }
    for (final e in _listed.entries) {
      if (direct.containsKey(e.key) || e.key == _me) continue;
      out.add(InboxContact(network: id, id: e.key, name: e.value.name, avatar: _avatars[e.key], handle: e.value.handle.isEmpty ? null : '@${e.value.handle}'));
    }
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  /// Those of [_people] that [query] finds, after the service itself is asked where its helper can ([HelperService.people]):
  /// what it finds is kept in [_listed] for the run. A helper that cannot say (an older one, the service away) leaves
  /// what is known here.
  @override
  Future<List<InboxContact>> findPeople(String query) async {
    final q = query.trim();
    if (q.isEmpty || _state != InboxState.ready) return const [];
    if (service.people) {
      try {
        for (final p in (await _ask('people', {'query': q})) as List? ?? const []) {
          if (p is! Map) continue;
          final who = '${p['id'] ?? ''}';
          final name = (p['name'] as String?)?.trim() ?? '';
          if (who.isEmpty || name.isEmpty) continue;
          _listed[who] = (name: name, handle: (p['handle'] as String?)?.trim() ?? '');
          _names.putIfAbsent(who, () => name);
        }
      } catch (_) {}
    }
    return [for (final c in _people) if (contactAnswers(c, q)) c];
  }

  /// The chat with [contact]: the one there is, else one the helper opens on the service where it can (`open`: nothing
  /// is sent, and nobody is told). Null where neither.
  @override
  Future<String?> chatWith(InboxContact contact) async {
    if (_state != InboxState.ready) return null;
    final had = _direct[contact.id];
    if (had != null) return had;
    if (!service.people) return null;
    final r = await _ask('open', {'who': contact.id});
    final chat = r is Map ? '${r['id'] ?? ''}' : '';
    if (chat.isEmpty) return null;
    // Named by who it is with until the service lists it (a chat's own title comes with its first `chat` event).
    if (contact.name.isNotEmpty) _names.putIfAbsent(chat, () => contact.name);
    return chat;
  }

  // --- sending ------------------------------------------------------------------------------------------------------

  @override
  bool get canReact => true;

  @override
  Future<void> react(String chatId, String messageId, String emoji, {bool remove = false}) async {
    if (_state != InboxState.ready) throw StateError('${service.name} isn\'t connected');
    await _ask('react', {'to': chatId, 'target': messageId, 'emoji': emoji, 'remove': remove});
    _reaction({'chat': chatId, 'target': messageId, 'from': _me ?? '', 'emoji': emoji, 'remove': remove});
  }

  @override
  bool get canReply => true;

  @override
  Future<void> reply(String chatId, String messageId, String text) {
    final quoted = _find(chatId, messageId);
    // What is quoted, with who wrote it and when: some services (LinkedIn) need those to make the reply.
    return _send(chatId, text, quote: quoted == null ? null : {'id': messageId, 'text': '${quoted['text'] ?? ''}', 'author': quoted['mine'] == true ? (_me ?? '') : '${quoted['from'] ?? ''}', 'ts': quoted['ts']});
  }

  @override
  Future<void> send(String chatId, String text) => _send(chatId, text);

  /// Sends text: its bubble is shown at once as "sending", then takes the service's id and time, or is marked failed.
  Future<void> _send(String chatId, String text, {Map<String, Object?>? quote}) async {
    text = text.trim();
    if (text.isEmpty || _state != InboxState.ready) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final local = <String, Object?>{'id': 'local-$now', 'ts': now, 'from': _me ?? '', 'mine': true, 'text': text, 'media': const [], 'state': 'sending', 'quote': ?quote};
    _messages.putIfAbsent(chatId, () => []).add(local);
    final c = _chats.putIfAbsent(chatId, () => {'unread': 0, 'last': 0});
    if (!_inThread(local)) c['last'] = now;
    notifyListeners();
    try {
      final r = (await _ask('send', {'to': chatId, 'text': text, 'quote': ?quote}) as Map?) ?? const {};
      // Said back by the service already (its `message` event came first): that took this bubble's place.
      if (local['state'] == 'sending') {
        final sent = '${r['id'] ?? ''}';
        // The same message twice, once from here and once said back: the one from here goes.
        if (sent.isNotEmpty && _messages[chatId]!.any((x) => !identical(x, local) && x['id'] == sent)) {
          _messages[chatId]!.remove(local);
        } else {
          if (sent.isNotEmpty) local['id'] = sent;
          local['ts'] = (r['ts'] as num?)?.toInt() ?? local['ts'];
          local['state'] = 'sent';
        }
      }
      _error = null;
    } catch (e) {
      local['state'] = 'failed';
      _error = _words(e);
    }
    _save();
    notifyListeners();
  }

  @override
  bool get canSendFiles => true;

  @override
  Future<void> sendFiles(String chatId, List<String> paths, {String caption = '', bool voice = false, bool sticker = false}) async {
    if (_state != InboxState.ready) return;
    for (final (i, path) in paths.indexed) {
      final ext = path.split('.').last.toLowerCase();
      final mime = const {'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'gif': 'image/gif', 'webp': 'image/webp', 'heic': 'image/heic', 'mp4': 'video/mp4', 'mov': 'video/quicktime', 'm4a': 'audio/mp4', 'mp3': 'audio/mpeg', 'ogg': 'audio/ogg', 'pdf': 'application/pdf'}[ext] ??
          'application/octet-stream';
      final text = i == paths.length - 1 ? caption : '';
      try {
        final name = path.split(PlatformInfo.pathSeparator).last;
        final r = (await _ask('send_media', {'to': chatId, 'path': path, 'mime': mime, 'name': name, 'text': text}) as Map?) ?? const {};
        final ts = (r['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
        final mid = '${r['id'] ?? 'local-$ts-$i'}';
        if (_find(chatId, mid) == null) {
          // What was sent is kept for its bubble: a copy in this network's own folder.
          final kept = await _keepSent(path, ts, i, name);
          final pointer = {'local': kept};
          _messages.putIfAbsent(chatId, () => []).add({
            'id': mid,
            'ts': ts,
            'from': _me ?? '',
            'mine': true,
            'text': text,
            'media': [{'local': kept, 'mime': mime, 'name': name, 'pointer': pointer, if (sticker) 'sticker': true}],
            'state': 'sent',
          });
          _files[jsonEncode(pointer).hashCode & 0x3fffffff] = kept;
        }
        _chats.putIfAbsent(chatId, () => {'unread': 0, 'last': 0})['last'] = ts;
        _error = null;
      } catch (e) {
        // The helper's own words: "Instagram files can't be sent from here yet".
        _error = _words(e);
        notifyListeners();
        rethrow;
      }
    }
    _save();
    notifyListeners();
  }

  /// Copies a file that was sent into this network's folder; the path of the copy, or [path] itself if it could not be.
  Future<String> _keepSent(String path, int ts, int i, String name) async {
    try {
      final ext = keptEnding(name);
      final kept = '$_dir/files/sent-$ts-$i$ext';
      await Directory('$_dir/files').create(recursive: true);
      await File(path).copy(kept);
      return kept;
    } catch (_) {
      return path;
    }
  }

  // --- the chats and their messages, as the screens have them -----------------------------------------------------

  /// What a chat is called: the service's title for it; else the other person's name; else plainly what it is. Never
  /// an id.
  String _titleOf(String chat, Map<String, Object?> c) {
    final title = (c['title'] as String?)?.trim() ?? '';
    if (title.isNotEmpty) return title;
    final others = [
      for (final p in (c['members'] as List? ?? const []))
        if (p is Map && (_names['${p['id']}']?.isNotEmpty ?? false)) _names['${p['id']}']!,
    ];
    if (others.isNotEmpty) return others.join(', ');
    final direct = _names[chat];
    if (direct != null && direct.isNotEmpty) return direct;
    return c['group'] == true ? '${service.name} group' : '${service.name} chat';
  }

  @override
  List<InboxChat> get chats {
    final out = <InboxChat>[];
    // A workspace switched off is left out: none of its chats listed, counted or notified.
    final off = service.workspaces ? _off : const <String>{};
    for (final e in _chats.entries) {
      final c = e.value;
      if (off.isNotEmpty && off.contains(_teamOf(e.key, c))) continue;
      final msgs = _messages[e.key] ?? const <Map<String, Object?>>[];
      // Where the service keeps threads, the chat's row is its own messages: a reply in a thread is neither its newest
      // words nor its time (Matt, 2026-12-07: a Slack channel stood over newer Uplink conversations, its line a reply
      // under an older message). Its time is its newest message of its own, or the newest the service named.
      final own = service.threads ? [for (final x in msgs) if (!_inThread(x)) x] : msgs;
      final last = own.isEmpty ? null : own.last;
      // The newest words: the last message kept, unless the service's own line for the chat is newer.
      final lastAt = (last?['ts'] as int?) ?? 0;
      final fromService = ((c['snippet_at'] as int?) ?? 0) > lastAt && '${c['snippet'] ?? ''}'.isNotEmpty;
      final members = (c['members'] as List? ?? const []);
      final one = members.length == 1 && members.first is Map ? '${(members.first as Map)['id']}' : null;
      out.add(InboxChat(
        network: id,
        id: e.key,
        title: _titleOf(e.key, c),
        date: DateTime.fromMillisecondsSinceEpoch(_rowAt(c, last)),
        snippet: fromService ? '${c['snippet']}' : (last == null ? '${c['snippet'] ?? ''}' : _snippet(last)),
        unread: (c['unread'] as int?) ?? 0,
        group: c['group'] == true,
        avatar: (c['avatar'] as String?) ?? (one == null ? null : _avatars[one]),
        lastFromMe: fromService || last == null ? c['snippet_mine'] == true : last['mine'] == true,
        // Muted in the service (a Discord channel, its category or its server muted there): no notification from
        // Uplink, nothing counted on the rail (Matt, 2026-12-09: "a muted server on discord isn't muted on uplink").
        muted: _mutedThere(e.key, c),
      ));
    }
    out.sort((a, b) => b.date.compareTo(a.date));
    return out;
  }

  @override
  String? faceOf(String user) => _avatars[user];

  /// A message as one line of the chat list: its words, or what kind of thing its first attachment is.
  static String _snippet(Map<String, Object?> m) {
    final text = '${m['text'] ?? ''}'.trim();
    if (text.isNotEmpty) return text;
    final media = (m['media'] as List?) ?? const [];
    if (media.isEmpty) return '';
    final mime = '${(media.first as Map)['mime'] ?? ''}';
    return mime.startsWith('image/') ? 'Photo' : mime.startsWith('video/') ? 'Video' : mime.startsWith('audio/') ? 'Voice message' : 'File';
  }

  @override
  List<InboxMessage> messagesOf(String chatId) => [for (final m in _messages[chatId] ?? const <Map<String, Object?>>[]) _inboxOf(chatId, m)];

  /// A message kept here as the screens have it.
  InboxMessage _inboxOf(String chatId, Map<String, Object?> m) => InboxMessage(
            id: '${m['id']}',
            text: '${m['text'] ?? ''}',
            date: DateTime.fromMillisecondsSinceEpoch(m['ts'] as int),
            mine: m['mine'] == true,
            sender: m['mine'] == true ? '' : (_names['${m['from']}'] ?? ''),
            senderId: '${m['from'] ?? ''}',
            state: switch (m['state']) { 'sending' => 'sending', 'failed' => 'failed', _ => 'sent' },
            media: [for (final a in (m['media'] as List? ?? const [])) _media(a as Map)],
            reactions: signalReactions(m['reactions'] as Map?, me: _me),
            replyTo: (m['quote'] as Map?)?['id']?.toString(),
            replyText: _quoted(chatId, m['quote'])?.text,
            replySender: _quoted(chatId, m['quote'])?.sender,
            edited: m['edited'] == true,
            // Where the service keeps threads, what a message quotes is the thread it is in (HelperService.threads).
            thread: service.threads ? _threadOf(m) : null,
            cards: InboxCard.listOf(m['cards']),
            cardsOnly: m['cards_only'] == true,
          );

  /// A message as a helper's list gives it (`pins`, `search`, `thread`), as the screens have it, kept nowhere.
  InboxMessage _foundOf(String chatId, Map m) {
    final from = '${m['from'] ?? ''}';
    final name = (m['name'] as String?)?.trim() ?? '';
    if (name.isNotEmpty && from.isNotEmpty) _names.putIfAbsent(from, () => name);
    return _inboxOf(chatId, {
      'id': '${m['id'] ?? ''}',
      'ts': (m['ts'] as num?)?.toInt() ?? 0,
      'from': from,
      'mine': m['mine'] == true || (from.isNotEmpty && from == _me),
      'text': m['text'] ?? '',
      'media': m['media'] ?? const [],
      'state': 'received',
      if (m['quote'] is Map) 'quote': m['quote'],
      if (m['edited'] == true) 'edited': true,
      if (m['cards'] is List) 'cards': m['cards'],
      if (m['cards_only'] == true) 'cards_only': true,
      if (m['reactions'] is List)
        'reactions': {for (final r in m['reactions'] as List) if (r is Map && '${r['emoji'] ?? ''}'.isNotEmpty) '${r['from'] ?? ''}': '${r['emoji']}'},
    });
  }

  // --- workspaces (lib/inbox/workspaces.dart) ----------------------------------------------------------------------

  /// The workspaces signed in, by id, in the order they were.
  final Map<String, InboxWorkspace> _workspaces = {};

  /// Each workspace's channels as last listed, and when.
  final Map<String, ({List<WorkspaceChannel> list, DateTime at, bool all})> _channelList = {};

  /// What the service last said of who is active, by person.
  final Map<String, String> _presence = {};

  /// Who is typing where, and since when: by chat, then by person.
  final Map<String, Map<String, DateTime>> _typing = {};
  Timer? _typingSweep;

  @override
  bool get hasWorkspaces => service.workspaces;

  @override
  bool offers(WorkspaceFeature f) => service.workspaceFeatures.contains(f);

  @override
  List<InboxWorkspace> get workspaces {
    if (!service.workspaces || _state != InboxState.ready) return const [];
    final off = _off;
    return List.unmodifiable([for (final w in _workspaces.values) if (!off.contains(w.id)) w]);
  }

  @override
  List<InboxWorkspace> get everyWorkspace => service.workspaces && _state == InboxState.ready ? List.unmodifiable(_workspaces.values) : const [];

  // --- which workspaces are in Uplink (WorkspaceFeature.chooseSynced; Matt, 2026-12-10: "allow picking and choosing
  // which discord servers to sync in uplink from the plugin settings page") ---

  /// The choice the workspaces switched off are kept under, with the app's choices: their ids, by commas. A workspace
  /// not in it is on, so a new one is.
  String get _offKey => '${id}_workspaces_off';

  /// The workspaces switched off.
  Set<String> get _off {
    if (!offers(WorkspaceFeature.chooseSynced)) return const {};
    final kept = _app?.choice(_offKey, '') ?? '';
    return {for (final w in kept.split(',')) if (w.trim().isNotEmpty) w.trim()};
  }

  @override
  bool synced(String workspace) => !_off.contains(workspace);

  @override
  void setSynced(String workspace, bool on) {
    final app = _app;
    if (app == null || !offers(WorkspaceFeature.chooseSynced) || synced(workspace) == on) return;
    final off = {..._off};
    on ? off.remove(workspace) : off.add(workspace);
    app.set(_offKey, (off.toList()..sort()).join(','));
    _channelList.remove(workspace);
    unawaited(_tellOff());
    notifyListeners();
  }

  /// Tells the helper which workspaces are switched off, so nothing of them is passed on (sidecar/discord/PROTOCOL.md,
  /// servers_off). What it passes on all the same (a helper from before) is left out here.
  Future<void> _tellOff() async {
    if (!offers(WorkspaceFeature.chooseSynced) || _state != InboxState.ready) return;
    try {
      await _ask('servers_off', {'teams': _off.toList()..sort()});
    } catch (_) {}
  }

  void _takeWorkspace(Map w) {
    final id = '${w['id'] ?? ''}';
    if (id.isEmpty) return;
    final icon = w['icon'];
    _workspaces[id] = InboxWorkspace(
      network: this.id,
      id: id,
      name: '${w['name'] ?? ''}'.trim().isEmpty ? '${w['domain'] ?? service.name}' : '${w['name']}'.trim(),
      domain: '${w['domain'] ?? ''}',
      url: '${w['url'] ?? ''}',
      icon: icon is String && icon.isNotEmpty ? icon : null,
      me: '${w['me'] ?? ''}',
      myName: '${w['my_name'] ?? ''}',
      connected: w['connected'] != false,
      muted: w['muted'] == true,
      mutedUntil: ((w['muted_until'] as num?)?.toInt() ?? 0) > 0 ? DateTime.fromMillisecondsSinceEpoch((w['muted_until'] as num).toInt()) : null,
    );
  }

  static Map<String, Object?> _workspaceJson(InboxWorkspace w) => {
        'id': w.id,
        'name': w.name,
        'domain': w.domain,
        'url': w.url,
        'icon': w.icon,
        'me': w.me,
        'my_name': w.myName,
        'connected': w.connected,
        if (w.muted) 'muted': true,
        if (w.mutedUntil != null) 'muted_until': w.mutedUntil!.millisecondsSinceEpoch,
      };

  /// Whether chat [chat] is muted in the service now: as the helper last said it (a mute for a while that has run out
  /// is none), or its whole workspace muted.
  bool _mutedThere(String chat, Map<String, Object?> c) {
    if (c['muted_there'] == true && !mutedRanOut(c['muted_until'])) return true;
    final team = service.workspaces ? _teamOf(chat, c) : null;
    return team != null && (_workspaces[team]?.mutedNow ?? false);
  }

  /// What is muted changed in the service, of workspace [team] (null: every one): the workspaces read again, and the
  /// channels listed of it listed again, so those not yet said as chats show it too.
  Future<void> _mutesChanged(String? team) async {
    await _readWorkspaces();
    final teams = [for (final k in _channelList.keys) if (team == null || k == team) k];
    for (final k in teams) {
      final all = _channelList[k]?.all ?? false;
      _channelList.remove(k);
      try {
        await channels(k, all: all);
      } catch (_) {}
    }
    if (teams.isNotEmpty) notifyListeners();
  }

  /// The workspaces as the helper has them now: those it no longer keeps go.
  Future<void> _readWorkspaces() async {
    try {
      final list = await _ask('workspaces') as List? ?? const [];
      final ids = <String>{};
      for (final w in list) {
        if (w is! Map) continue;
        _takeWorkspace(w);
        ids.add('${w['id'] ?? ''}');
      }
      _workspaces.removeWhere((k, _) => !ids.contains(k));
      _save();
      notifyListeners();
    } catch (_) {}
  }

  void _dropWorkspace(String team) {
    _workspaces.remove(team);
    _channelList.remove(team);
    _chats.removeWhere((k, c) => _teamOf(k, c) == team);
    _messages.removeWhere((k, _) => !_chats.containsKey(k));
    _save();
  }

  /// The workspace a chat is of: as the helper said it, else the team its id begins with (Slack's `T…-C…`, Discord's
  /// `guild:<server>:<channel>`). A Discord direct message is of none.
  String? _teamOf(String chatId, [Map<String, Object?>? c]) {
    final said = '${(c ?? _chats[chatId])?['team'] ?? ''}';
    if (said.isNotEmpty) return said;
    if (chatId.startsWith('guild:')) {
      final parts = chatId.split(':');
      return parts.length == 3 && parts[1].isNotEmpty ? parts[1] : null;
    }
    if (service.id == 'discord') return null;
    final dash = chatId.indexOf('-');
    return dash > 0 ? chatId.substring(0, dash) : null;
  }

  @override
  InboxWorkspace? workspaceOf(String chatId) {
    if (!service.workspaces) return null;
    final team = _teamOf(chatId);
    return team == null ? null : _workspaces[team];
  }

  @override
  WorkspaceChatKind? kindOf(String chatId) {
    final c = _chats[chatId];
    return switch (c?['kind']) {
      'channel' => WorkspaceChatKind.channel,
      'private' => WorkspaceChatKind.private,
      'dm' => WorkspaceChatKind.dm,
      'group' => WorkspaceChatKind.group,
      // Said before the helper named kinds: a channel's title is "#name".
      _ => c == null ? null : ('${c['title'] ?? ''}'.startsWith('#') ? WorkspaceChatKind.channel : (c['group'] == true ? WorkspaceChatKind.group : WorkspaceChatKind.dm)),
    };
  }

  @override
  WorkspaceChannel? channelOf(String chatId) {
    final kind = kindOf(chatId);
    if (kind != WorkspaceChatKind.channel && kind != WorkspaceChatKind.private) {
      // One listed but not yet said as a chat (not joined).
      for (final l in _channelList.values) {
        for (final ch in l.list) {
          if (ch.chatId == chatId) return ch;
        }
      }
      return null;
    }
    final c = _chats[chatId]!;
    WorkspaceChannel? listed;
    for (final ch in _channelList[_teamOf(chatId)]?.list ?? const <WorkspaceChannel>[]) {
      if (ch.chatId == chatId) listed = ch;
    }
    final title = '${c['title'] ?? ''}';
    int? number(String k) => (c[k] as num?)?.toInt();
    return WorkspaceChannel(
      category: '${c['category'] ?? listed?.category ?? ''}',
      categoryId: '${c['category_id'] ?? listed?.categoryId ?? ''}',
      categoryPosition: number('category_position') ?? listed?.categoryPosition ?? -1,
      position: number('position') ?? listed?.position ?? 0,
      canSend: c['can_send'] is bool ? c['can_send'] == true : (listed?.canSend ?? true),
      slowmode: number('slowmode') ?? listed?.slowmode ?? 0,
      nsfw: c['nsfw'] is bool ? c['nsfw'] == true : (listed?.nsfw ?? false),
      announce: c['announce'] is bool ? c['announce'] == true : (listed?.announce ?? false),
      muted: c['muted_there'] is bool ? _mutedThere(chatId, c) : (listed?.muted ?? false),
      thread: c['thread'] is bool ? c['thread'] == true : (listed?.thread ?? false),
      parent: '${c['parent'] ?? listed?.parent ?? ''}',
      parentName: '${c['parent_name'] ?? listed?.parentName ?? ''}',
      chatId: chatId,
      name: '${c['name'] ?? ''}'.isNotEmpty ? '${c['name']}' : (title.startsWith('#') ? title.substring(1) : (listed?.name ?? title)),
      topic: '${c['topic'] ?? listed?.topic ?? ''}',
      purpose: '${c['purpose'] ?? listed?.purpose ?? ''}',
      private: kind == WorkspaceChatKind.private,
      archived: c['archived'] == true,
      member: c['member'] != false,
      members: listed?.members ?? 0,
      unread: (c['unread'] as int?) ?? 0,
      mentions: (c['mentions'] as int?) ?? 0,
      last: listed?.last,
    );
  }

  @override
  Future<List<WorkspaceChannel>> channels(String workspace, {bool all = false}) async {
    if (!synced(workspace)) return const [];
    final had = _channelList[workspace];
    if (had != null && (had.all || !all) && DateTime.now().difference(had.at) < const Duration(minutes: 2)) {
      return all ? had.list : [for (final c in had.list) if (c.member) c];
    }
    final list = [
      for (final c in (await _ask('channels', {'team': workspace, 'all': all}) as List? ?? const []))
        if (c is Map) WorkspaceChannel.of(c),
    ];
    _channelList[workspace] = (list: list, at: DateTime.now(), all: all);
    notifyListeners();
    return all ? list : [for (final c in list) if (c.member) c];
  }

  @override
  Future<({List<WorkspaceMember> members, String next})> channelMembers(String chatId, {String cursor = ''}) async {
    final a = await _ask('channel_members', {'to': chatId, if (cursor.isNotEmpty) 'cursor': cursor}) as Map? ?? const {};
    final list = [for (final p in a['members'] as List? ?? const []) if (p is Map) _member(p)];
    return (members: list, next: '${a['next'] ?? ''}');
  }

  @override
  Future<List<WorkspaceMember>> members(String workspace, {String query = ''}) async {
    final list = await _ask('people', {'team': workspace, 'query': query}) as List? ?? const [];
    return [for (final p in list) if (p is Map) _member(p)];
  }

  WorkspaceMember _member(Map p) {
    final m = WorkspaceMember.of(p);
    if (m.name.isNotEmpty) _names[m.id] = m.name;
    if (m.avatar != null) _avatars[m.id] = m.avatar!;
    if (m.presence.isNotEmpty) _presence[m.id] = m.presence;
    final avatar = m.avatar ?? _avatars[m.id];
    return avatar == m.avatar && m.presence.isNotEmpty ? m : WorkspaceMember.of({...p, 'avatar': avatar, 'presence': m.presence.isNotEmpty ? m.presence : (_presence[m.id] ?? '')});
  }

  @override
  Future<WorkspaceMember?> profile(String workspace, String who) async {
    final p = await _ask('profile', {'team': workspace, 'who': who});
    return p is Map ? _member(p) : null;
  }

  @override
  Future<Map<String, String>> presence(String workspace, List<String> who) async {
    if (who.isEmpty) return const {};
    final a = await _ask('presence', {'team': workspace, 'who': who.take(50).toList()}) as Map? ?? const {};
    final out = {for (final e in a.entries) '${e.key}': '${e.value}'};
    _presence.addAll(out);
    notifyListeners();
    return out;
  }

  @override
  String memberPresence(String who) => _presence[who] ?? '';

  @override
  Future<String?> directWith(String workspace, String who) async {
    final r = await _ask('open', {'who': who, 'team': workspace});
    final chat = r is Map ? '${r['id'] ?? ''}' : '';
    if (chat.isEmpty) return null;
    // A workspace's own direct message is listed in it (Slack's); one that is the account's (Discord's) stays among
    // the conversations.
    if (r is Map) _takeChat({...r.cast<String, Object?>(), if (offers(WorkspaceFeature.dms)) 'team': workspace, 'kind': r['kind'] ?? 'dm'});
    final name = _names[who];
    if (name != null) _names.putIfAbsent(chat, () => name);
    notifyListeners();
    return chat;
  }

  @override
  Future<void> join(String chatId) async {
    final c = await _ask('join', {'to': chatId});
    if (c is Map) _takeChat({...c.cast<String, Object?>(), 'member': true});
    _channelList.remove(_teamOf(chatId));
    _save();
    notifyListeners();
  }

  @override
  Future<void> leave(String chatId) async {
    await _ask('leave', {'to': chatId});
    final c = _chats[chatId];
    if (c != null) c['member'] = false;
    _channelList.remove(_teamOf(chatId));
    _save();
    notifyListeners();
  }

  @override
  Future<String> createChannel(String workspace, String name, {bool private = false}) async {
    final c = await _ask('create_channel', {'team': workspace, 'name': name, 'private': private});
    if (c is! Map || '${c['id'] ?? ''}'.isEmpty) throw StateError('${service.name} did not say the channel was made');
    _takeChat({...c.cast<String, Object?>(), 'member': true});
    _channelList.remove(workspace);
    _save();
    notifyListeners();
    return '${c['id']}';
  }

  @override
  Future<void> setTopic(String chatId, String topic) async {
    await _ask('topic', {'to': chatId, 'text': topic});
    _chats[chatId]?['topic'] = topic;
    _channelList.remove(_teamOf(chatId));
    notifyListeners();
  }

  @override
  Future<void> setPurpose(String chatId, String purpose) async {
    await _ask('purpose', {'to': chatId, 'text': purpose});
    _chats[chatId]?['purpose'] = purpose;
    _channelList.remove(_teamOf(chatId));
    notifyListeners();
  }

  @override
  Future<List<InboxMessage>> pins(String chatId) async {
    final a = await _ask('pins', {'to': chatId}) as Map? ?? const {};
    return [for (final m in a['messages'] as List? ?? const []) if (m is Map) _foundOf(chatId, m)];
  }

  @override
  Future<void> pinMessage(String chatId, String messageId, {bool remove = false}) => _ask('pin', {'to': chatId, 'target': messageId, 'remove': remove});

  @override
  Future<List<WorkspaceFound>> search(String workspace, String query) async {
    if (query.trim().isEmpty) return const [];
    final a = await _ask('search', {'team': workspace, 'query': query.trim()}) as Map? ?? const {};
    return [
      for (final m in a['messages'] as List? ?? const [])
        if (m is Map && '${m['chat'] ?? ''}'.isNotEmpty) (chatId: '${m['chat']}', message: _foundOf('${m['chat']}', m)),
    ];
  }

  final Map<String, ({List<WorkspaceEmoji> list, DateTime at})> _emoji = {};

  @override
  Future<List<WorkspaceEmoji>> emoji(String workspace) async {
    final had = _emoji[workspace];
    if (had != null && DateTime.now().difference(had.at) < const Duration(minutes: 10)) return had.list;
    final list = [
      for (final e in await _ask('emoji', {'team': workspace}) as List? ?? const [])
        if (e is Map) (name: '${e['name'] ?? ''}', url: '${e['url'] ?? ''}', alias: '${e['alias'] ?? ''}'),
    ];
    _emoji[workspace] = (list: list, at: DateTime.now());
    return list;
  }

  DateTime? _typedAt;

  @override
  Future<void> typing(String chatId) async {
    // Once in a few seconds at most, as Slack's own app says it.
    final now = DateTime.now();
    if (_typedAt != null && now.difference(_typedAt!) < const Duration(seconds: 3)) return;
    _typedAt = now;
    try {
      await _ask('typing', {'to': chatId});
    } catch (_) {}
  }

  /// Someone typing in [chat]: said for five seconds after the last time the service said so.
  void _heardTyping(String chat, String who) {
    if (chat.isEmpty || who.isEmpty || who == _me) return;
    _typing.putIfAbsent(chat, () => {})[who] = DateTime.now();
    _typingSweep ??= Timer.periodic(const Duration(seconds: 1), (_) => _sweepTyping());
    notifyListeners();
  }

  void _sweepTyping() {
    final now = DateTime.now();
    var changed = false;
    for (final who in _typing.values) {
      final before = who.length;
      who.removeWhere((_, at) => now.difference(at) > const Duration(seconds: 5));
      changed |= who.length != before;
    }
    _typing.removeWhere((_, who) => who.isEmpty);
    if (_typing.isEmpty) {
      _typingSweep?.cancel();
      _typingSweep = null;
    }
    if (changed) notifyListeners();
  }

  @override
  List<String> typingIn(String chatId) => [for (final who in (_typing[chatId] ?? const <String, DateTime>{}).keys) (_names[who] ?? '').isNotEmpty ? _names[who]! : 'Someone'];

  @override
  bool canEdit(String chatId, InboxMessage m) => service.workspaces && m.mine && !m.id.startsWith('local-') && !m.id.startsWith('in-');

  @override
  Future<void> editMessage(String chatId, String messageId, String text) async {
    await _ask('edit', {'to': chatId, 'target': messageId, 'text': text});
    final msg = _find(chatId, messageId);
    if (msg != null) {
      msg['text'] = text;
      msg['edited'] = true;
      _save();
      notifyListeners();
    }
  }

  @override
  Future<bool> addWorkspace(String pasted) => signIn(pasted);

  @override
  Future<void> removeWorkspace(String workspace) async {
    if (_workspaces.length <= 1) return signOut();
    await _ask('unlink', {'team': workspace});
    _dropWorkspace(workspace);
    notifyListeners();
    // The account keeps one sign-in of the service: one still signed in, in place of what may be the one let go.
    final held = await heldSignIn();
    if (held != null) onShare?.call(service.id, held);
  }

  /// Whether [m] is a reply in a thread, where the service keeps threads ([HelperService.threads]): it leaves its chat's
  /// time and line as they were.
  bool _inThread(Map<String, Object?> m) => service.threads && _threadOf(m) != null;

  /// When chat [c] last had something of its own, [last] its newest message of its own. Where the service keeps
  /// threads, the newest of that message and what the service named ([_takeChat]'s `listed_at`), not `last`, which a
  /// reply in a thread moved before 0.13.40; elsewhere `last`.
  int _rowAt(Map<String, Object?> c, Map<String, Object?>? last) {
    final kept = (c['last'] as int?) ?? 0;
    if (!service.threads) return kept;
    final mine = (last?['ts'] as int?) ?? 0, named = (c['listed_at'] as int?) ?? 0;
    final at = mine > named ? mine : named;
    return at > 0 ? at : kept;
  }

  /// The message [m]'s thread hangs from, by its id, where its quote names one other than itself.
  static String? _threadOf(Map<String, Object?> m) {
    final root = (m['quote'] as Map?)?['id']?.toString() ?? '';
    return root.isEmpty || root == '${m['id']}' ? null : root;
  }

  @override
  bool get hasThreads => service.threads;

  /// Into the thread under [rootId]: a reply that quotes it, which is how a helper is told the thread
  /// (HelperService.threads). Its id alone where the message is not held here (the thread began before what has been
  /// brought down): quoting nothing would put the words in the chat, not the thread.
  @override
  Future<void> replyInThread(String chatId, String rootId, String text) =>
      _find(chatId, rootId) != null ? reply(chatId, rootId, text) : _send(chatId, text, quote: {'id': rootId});

  /// What a reply shows of the message it answers ([quote], a message's `quote`): its words and who wrote it
  /// (GMFB-44, "They simply say "a message" and you can't tell what message was actually being replied to": a reply
  /// to a picture had no words to show, and no reply named anyone). Read from the message itself where it is kept
  /// here, as it reads now; else from what the helper sent along (`text`, `from` or `author`, `name`, and `mime` for
  /// one with no words), which is all there is for one older than what is loaded.
  ({String? text, String? sender})? _quoted(String chatId, Object? quote) {
    if (quote is! Map) return null;
    final held = _find(chatId, '${quote['id'] ?? ''}');
    var text = '${quote['text'] ?? ''}'.trim();
    if (text.isEmpty && held != null) text = _snippet(held);
    final mime = '${quote['mime'] ?? ''}';
    if (text.isEmpty && mime.isNotEmpty) {
      text = _snippet({'media': [{'mime': mime}]});
    }
    final who = '${held?['from'] ?? quote['from'] ?? quote['author'] ?? ''}';
    final mine = held != null ? held['mine'] == true : who.isNotEmpty && who == _me;
    final name = (_names[who] ?? '').isNotEmpty ? _names[who]! : '${quote['name'] ?? ''}'.trim();
    return (text: text.isEmpty ? null : text, sender: mine ? 'You' : (name.isEmpty ? null : name));
  }

  /// An attachment as the screens have it. Its number is made from the helper's pointer to it, and the attachment is
  /// remembered under that number for [fileOf] to bring down.
  InboxMedia _media(Map a) {
    final key = jsonEncode(a['pointer']).hashCode & 0x3fffffff;
    _pointers[key] = a.cast<String, Object?>();
    final mime = '${a['mime'] ?? ''}';
    return InboxMedia(
      kind: InboxMedia.kindOf(mime, sticker: a['sticker'] == true),
      fileId: key,
      path: _files[key],
      name: a['name'] as String?,
      size: (a['size'] as num?)?.toInt() ?? 0,
      width: (a['width'] as num?)?.toInt() ?? 0,
      height: (a['height'] as num?)?.toInt() ?? 0,
    );
  }

  /// Whether [chatId] may have messages before the oldest kept here.
  bool hasOlder(String chatId) => !_exhausted.contains(chatId);

  /// Brings [chatId]'s recent messages from the service where few are kept, and with [older] the ones before the
  /// oldest kept.
  @override
  Future<void> load(String chatId, {bool older = false}) async {
    if (_state != InboxState.ready || _loading.contains(chatId)) return;
    final held = _messages[chatId] ?? const <Map<String, Object?>>[];
    if (!older && held.length >= 20) return;
    if (older && _exhausted.contains(chatId)) return;
    // Older than the oldest the service itself named (one sent from here and not yet said back has no id of its).
    final oldest = held.where((m) => !'${m['id']}'.startsWith('local-') && !'${m['id']}'.startsWith('in-')).firstOrNull;
    _loading.add(chatId);
    try {
      // The oldest kept, by its id and by its time: a helper pages by whichever its service does.
      final r = (await _ask('history', {'chat': chatId, if (older && oldest != null) ...{'before': '${oldest['id']}', 'before_ts': oldest['ts']}}) as Map?) ?? const {};
      var took = 0;
      for (final x in (r['messages'] as List? ?? const [])) {
        if (_take({...(x as Map).cast<String, Object?>(), 'chat': chatId})) took++;
      }
      if (r['more'] != true || (older && took == 0)) _exhausted.add(chatId);
      if (took > 0) {
        _save();
        notifyListeners();
      }
    } catch (e) {
      _error = _words(e);
      notifyListeners();
    } finally {
      _loading.remove(chatId);
    }
  }

  /// The chat open on screen: what arrives in it is not counted unread.
  String? _watching;

  @override
  set watching(String? chatId) => _watching = chatId;

  @override
  void wantFile(int fileId) => unawaited(fileOf(fileId));

  /// Files being brought down now, by id: asked for again while one is coming (a picture asks each time it is drawn,
  /// lib/ui/inbox_ui.dart), the one download is waited for. Without it two downloads of one file ran at once into one
  /// path, the helper's `.part` file shared between them: the first renamed it into place and the second's rename found
  /// nothing ("rename …/discord/files/330240540.png.part …: no such file or directory"), as Signal's did before
  /// (lib/inbox/signal.dart).
  final Map<int, Future<String?>> _fetching = {};

  @override
  Future<String?> fileOf(int fileId) async {
    final known = _files[fileId];
    if (known != null) return known;
    // A block, not an arrow: remove's value is this very future, which whenComplete would wait for, forever.
    return _fetching[fileId] ??= _fetch(fileId).whenComplete(() {
      _fetching.remove(fileId);
    });
  }

  /// Brings the file [fileId] down through the helper; its path on this device, or null where it can't be had.
  Future<String?> _fetch(int fileId) async {
    final a = _pointers[fileId];
    if (a == null) return null;
    final local = a['local'] as String?;
    if (local != null && File(local).existsSync()) return _files[fileId] = local;
    final pointer = a['pointer'];
    if (pointer is! Map || pointer.containsKey('local')) return null;
    final ext = switch ('${a['mime'] ?? ''}'.split(';').first) {
      'image/jpeg' => '.jpg',
      'image/png' => '.png',
      'image/webp' => '.webp',
      'image/gif' => '.gif',
      'video/mp4' => '.mp4',
      'audio/ogg' => '.ogg',
      'audio/mp4' => '.m4a',
      'application/pdf' => '.pdf',
      _ => keptEnding('${a['name'] ?? ''}'),
    };
    final path = '$_dir/files/$fileId$ext';
    if (File(path).existsSync()) {
      await markFoundFile(path);
      return _files[fileId] = path;
    }
    try {
      await Directory('$_dir/files').create(recursive: true);
      await _ask('download', {'pointer': pointer, 'path': path});
      await markFetchedFile(path);
      _files[fileId] = path;
      notifyListeners();
      return path;
    } catch (e) {
      _error = _words(e);
      return null;
    }
  }

  @override
  Future<void> markRead(String chatId) async {
    final c = _chats[chatId];
    if (c == null) return;
    // What came while the chat was on screen was never counted, so nothing said it was still to be read on the
    // service: it stayed unread there, and came back unread here with the service's next list (GMFB-62).
    final cameOpen = _arrivedOpen.remove(chatId);
    if ((c['unread'] as int? ?? 0) == 0 && !cameOpen) return;
    c['unread'] = 0;
    _readTo(chatId, c);
    _save();
    notifyListeners();
    await _tellRead(chatId);
  }

  /// Chats a message came in while they were on screen, not yet said to the service as read.
  final Set<String> _arrivedOpen = {};

  /// What each chat was read up to when the service was last told again from [_takeChat]: once for each reading.
  final Map<String, int> _retold = {};

  /// Notes how far [chatId] is read here (`read_at`, kept with the chat): the time of its newest activity known, in
  /// the service's own time. The service's count is not taken over it until something newer comes ([_takeChat]).
  /// Only times the service gave: its own for the chat, and those of messages it named. This device's clock (a
  /// message still being sent) may run ahead of the service's, and what came in between would never be unread.
  void _readTo(String chatId, Map<String, Object?> c) {
    var at = (c['read_at'] as int?) ?? 0;
    final listed = (c['listed_at'] as int?) ?? 0;
    if (listed > at) at = listed;
    for (final m in (_messages[chatId] ?? const <Map<String, Object?>>[]).reversed) {
      final id = '${m['id']}';
      if (id.startsWith('local-') || id.startsWith('in-')) continue;
      final ts = (m['ts'] as int?) ?? 0;
      if (ts > at) at = ts;
      break;
    }
    c['read_at'] = at;
  }

  /// Tells the service [chatId] is read, up to the newest message of someone else's kept here.
  Future<void> _tellRead(String chatId) async {
    final newest = (_messages[chatId] ?? const <Map<String, Object?>>[]).where((m) => m['mine'] != true).lastOrNull;
    try {
      await _ask('read', {'to': chatId, 'upto': ?newest?['id']});
    } catch (_) {}
  }

  /// Your own message can be unsent for everyone; anyone else's is hidden only here.
  @override
  bool canDeleteForEveryone(String chatId, InboxMessage message) => message.mine;

  @override
  Future<void> deleteMessage(String chatId, String messageId, {bool forEveryone = false}) async {
    if (forEveryone) {
      try {
        await _ask('delete', {'to': chatId, 'target': messageId});
      } catch (e) {
        _error = _words(e);
        notifyListeners();
        return;
      }
    }
    _messages[chatId]?.removeWhere((m) => m['id'] == messageId);
    _save();
    notifyListeners();
  }

  /// Gone from here only: the chat stays on the service.
  @override
  Future<void> deleteChat(String chatId) async {
    await super.deleteChat(chatId);
    _messages.remove(chatId);
    _save();
  }

  // --- keeping ------------------------------------------------------------------------------------------------------

  /// Reads what was kept ([_file]) as the helper starts, so the chats are there before it has connected.
  void _read() {
    try {
      if (!_file.existsSync()) return;
      final all = jsonDecode(_file.readAsStringSync()) as Map;
      (all['chats'] as Map? ?? const {}).forEach((k, v) => _chats['$k'] = (v as Map).cast<String, Object?>());
      (all['messages'] as Map? ?? const {}).forEach((k, v) => _messages['$k'] = [for (final m in v as List) (m as Map).cast<String, Object?>()]);
      (all['names'] as Map? ?? const {}).forEach((k, v) {
        if (v is String && v.trim().isNotEmpty) _names['$k'] = v;
      });
      (all['avatars'] as Map? ?? const {}).forEach((k, v) => _avatars['$k'] = '$v');
      for (final w in all['workspaces'] as List? ?? const []) {
        if (w is Map) _takeWorkspace(w);
      }
    } catch (_) {}
  }

  /// What is kept: every chat, and the newest [_mostKept] messages of each (older ones are the service's to give
  /// again), so the file does not grow for ever (docs/performance-audit.md, finding 4).
  String _kept() => jsonEncode({
        'chats': _chats,
        if (_workspaces.isNotEmpty) 'workspaces': [for (final w in _workspaces.values) _workspaceJson(w)],
        'messages': {for (final e in _messages.entries) e.key: e.value.length > _mostKept ? e.value.sublist(e.value.length - _mostKept) : e.value},
        'names': _names,
        'avatars': _avatars,
      });

  Timer? _saving;
  DateTime? _savingSince;
  Future<void> _writing = Future.value();

  /// How long after the last change the file is written, and the longest a first change waits while more keep coming
  /// (a test sets them shorter).
  @visibleForTesting
  static Duration saveAfter = const Duration(seconds: 2);
  @visibleForTesting
  static Duration saveWithin = const Duration(seconds: 10);

  /// Written two seconds after the last change, off the frame: the file is written without waiting on it. And no
  /// later than ten seconds after the first, as KeptWriter does: in a busy account something changes more often than
  /// every two seconds, and a chat read was never written, so the app opened again with it unread.
  void _save() {
    final now = DateTime.now();
    _savingSince ??= now;
    final left = saveWithin - now.difference(_savingSince!);
    _saving?.cancel();
    _saving = Timer(left < saveAfter ? (left.isNegative ? Duration.zero : left) : saveAfter, () {
      _savingSince = null;
      final text = _kept();
      _writing = _writing.then((_) async {
        await KeptWriter.holdForTest?.call();
        try {
          await _file.parent.create(recursive: true);
          final tmp = File('${_file.path}.tmp');
          await tmp.writeAsString(text);
          await tmp.rename(_file.path);
        } catch (_) {}
      });
    });
  }

  /// Writes what is kept now (a test's end, the app going).
  void flush() {
    if (_saving?.isActive ?? false) {
      _saving!.cancel();
      _saving = null;
      _savingSince = null;
      try {
        _file.parent.createSync(recursive: true);
        _file.writeAsStringSync(_kept());
      } catch (_) {}
    }
  }

  /// Asks the helper for [op] and waits for its answer: the result, or a [StateError] with the helper's reason (or
  /// that it took too long).
  Future<Object?> _ask(String op, [Map<String, Object?> args = const {}]) {
    final link = _link;
    if (link == null) return Future.error(StateError('${service.name} isn\'t running'));
    final id = ++_asked;
    final done = Completer<Object?>();
    _waiting[id] = done;
    // The request's own id last: nothing in [args] may take its place (a `read` once named its message `id`).
    link.say({...args, 'id': id, 'op': op});
    // Longer than a helper gives each, so its own reason arrives.
    final wait = switch (op) { 'download' || 'send_media' => 190, 'status' || 'who' => 30, _ => 90 };
    return done.future.timeout(Duration(seconds: wait), onTimeout: () {
      _waiting.remove(id);
      throw StateError('${service.name} took too long to answer');
    });
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    helperDone();
    onlineInUplink.removeListener(_sayOnline);
    flush();
    _sub?.cancel();
    unawaited(_link?.close());
    super.dispose();
  }

  /// The app's preferences, for later use.
  AppState? get app => _app;
}

/// The helper as a child process: a line of JSON to its stdin for each thing said, a line from its stdout for each
/// thing heard, and its stderr as its log.
class _ProcessLink implements HelperLink {
  _ProcessLink(this.p, String network) {
    p.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      try {
        final m = jsonDecode(line);
        if (m is Map) _in.add(m.cast<String, Object?>());
      } catch (_) {}
    }, onDone: () {
      // It says no more, so it has ended or is no use: those hearing it are told by the stream's own end.
      p.kill();
      unawaited(_in.close());
    });
    // What was being written to it as it ended fails here, and is answered for by its end.
    unawaited(p.stdin.done.then((_) {}, onError: (_) {}));
    // The helper's log (also beside its session): warnings and its own lines about requests go to the Developer log.
    // A helper's own lines name an op and a request number, never a message's words.
    p.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      final kept = helperLogLine(line);
      if (kept != null) Sms.instance.devLog(network, kept);
    });
  }

  final Process p;
  final _in = StreamController<Map<String, Object?>>.broadcast();

  @override
  Stream<Map<String, Object?>> get heard => _in.stream;

  @override
  void say(Map<String, Object?> line) {
    try {
      p.stdin.writeln(jsonEncode(line));
    } catch (_) {}
  }

  @override
  Future<void> close() async {
    try {
      await p.stdin.close();
    } catch (_) {}
    p.kill();
  }
}

/// One line of an account helper's log, shortened, where it is worth keeping in the Developer log: its own lines about
/// requests, and anything warned of; null for the rest.
@visibleForTesting
String? helperLogLine(String line) {
  Map? m;
  try {
    final d = jsonDecode(line);
    if (d is Map) m = d;
  } catch (_) {}
  if (m == null) return line.trim().isEmpty ? null : (line.length > 300 ? line.substring(0, 300) : line);
  final level = '${m['level'] ?? ''}';
  final message = '${m['message'] ?? ''}';
  const ours = {'asked', 'answered'};
  if (level != 'warn' && level != 'error' && level != 'fatal' && !ours.contains(message)) return null;
  const fields = ['op', 'req', 'took', 'error', 'component'];
  final out = [level, message, for (final k in fields) if (m[k] != null) '$k=${m[k]}'].join(' ');
  return out.length > 300 ? out.substring(0, 300) : out;
}
