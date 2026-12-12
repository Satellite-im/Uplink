import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../account/account.dart';
import '../app_state.dart';
import '../me/me.dart';
import '../plugins/plugin_sync.dart';
import '../sms.dart';
import '../store_build.dart';
import 'account_helper.dart';
import 'inbox.dart';

/// The third-party sign-in cookies ("cURL entries") a Chrome extension captures on one device, synced to the rest
/// through the Uplink account so a service signed in once is signed in everywhere (Matt, 2026-11-21: "make a chrome
/// plugin that works with ghost messaging to handle getting all the curl keys ... sync the cURL entries across all
/// devices so we don't need to login to things like instagram on every device if we're already logged into a ghost
/// account").
///
/// The extension (messaging/extension) logs into the account, captures the cookies of a signed-in browser for each
/// cookie-login service (Messenger, Instagram, LinkedIn, and any added later), seals them with a key only the
/// account's devices have (the backup's kept_key, Me.curlKeep), and keeps them on the relay. Every device reads them
/// back as it reaches the relay ([pull]) and, for each service it is not already signed in to, switches that plugin
/// on and signs it in with the cookies — the same path a pasted sign-in takes (AccountHelper.signIn).
///
/// The relay holds only the sealed blob; it cannot read the cookies. One blob per account (keyed by the shared Uplink
/// identity), last writer wins, so the extension reads-modifies-writes it, and so does [share] (a sign-in made in the
/// app, for the account's other devices).
class CurlSync {
  CurlSync._() {
    AccountHelper.onShare = (id, cookies) => unawaited(share(id, cookies));
    AccountHelper.onUnshare = (id) => unawaited(unshare(id));
  }
  static final CurlSync instance = CurlSync._();

  /// One of its own, with its own networks and Me (a test).
  @visibleForTesting
  CurlSync.forTest({required Iterable<InboxNetwork> Function() networks, required Me Function() me, bool Function(String pluginId)? saidOff})
      : _networks = networks,
        _me = me,
        _saidOff = saidOff ?? ((_) => false);

  Iterable<InboxNetwork> Function() _networks = _allNetworks;

  /// Whether the person switched a plugin off, as the plugins' own sync knows it (lib/plugins/plugin_sync.dart).
  bool Function(String pluginId) _saidOff = PluginSync.instance.saidOff;
  Me Function() _me = _theMe;
  static Iterable<InboxNetwork> _allNetworks() => Inbox.instance.networks;
  static Me _theMe() => Me.instance;

  /// The app's choices, set as the app starts: nothing is read or shared before then.
  AppState? _app;
  AppState? get app => _app;
  set app(AppState? a) {
    _app = a;
    // Read again every few minutes while the app runs, not only as the relay says hello or the app comes to the front:
    // a computer's window stays open for days (Matt, 2026-11-21: "Plugins should sync across devices also").
    _every?.cancel();
    if (a != null) _every = Timer.periodic(const Duration(minutes: 2), (_) => unawaited(pull()));
  }

  Timer? _every;

  /// A [pull] is running: another asked for meanwhile is passed over.
  bool _busy = false;

  /// What the account keeps: `{v:1, entries:{<serviceId>:{cookies:{name:value}, at:ms, from:'<label>'}}}`. A service
  /// signed out of leaves `{gone:ms}` in its entry's place ([unshare]): when that was, and nothing of the sign-in.
  static const _version = 1;

  /// Brings this device and the account's others into step, as the app starts (the relay's hello) and every few
  /// minutes after (Matt, 2026-11-27: "have a startup task and a task that runs every once in a while where if a
  /// connection is setup on one device but not another on the same account it gets sent over"):
  ///
  /// - every service kept for the account that this device isn't signed in to is signed in here ([_apply]);
  /// - every service this device is signed in to that the account doesn't keep yet is kept for it ([_push]): a sign-in
  ///   made before sign-ins were shared, made while the relay was away, or whose sharing failed, goes out now, where
  ///   before it was shared only at the moment it was made and never again;
  /// - a paired computer without the account's words (it took the phone's identity but never signed in to the account
  ///   itself, so it cannot open what the account keeps) asks its phone across the link instead ([forComputer]).
  ///
  /// Safe to call on every reconnect: one runs at a time.
  Future<void> pull() async {
    final app = this.app;
    // Never in the App Store build, which has none of the networks these sign-ins are for (lib/store_build.dart): what
    // the account keeps is neither read nor written from there, and is left as it is for the account's other devices.
    if (app == null || _busy || StoreBuild.on) return;
    _busy = true;
    try {
      // Signed out of here while the relay was away: first, so that nothing of it is read back below.
      await _removeGone(app);
      Map<String, Object?>? kept;
      try {
        kept = await _me().curlKept();
      } catch (_) {
        // The relay away, or a blob this build can't open: nothing to apply from it this time.
      }
      final entries = kept != null && kept['v'] == _version ? (kept['entries'] as Map? ?? const {}).cast<String, Object?>() : const <String, Object?>{};
      final found = <String, ({Map<String, String> cookies, int at})>{
        for (final e in entries.entries)
          if (_entry(e.value) case final entry?) e.key: entry,
      };
      // The phone's, on a paired computer: what it holds and what it can read of the account's, newer winning.
      if (Sms.remote) {
        for (final e in (await _ofPhone()).entries) {
          final had = found[e.key];
          if (had == null || e.value.at > had.at) found[e.key] = e.value;
        }
      }
      for (final e in found.entries) {
        await _apply(app, e.key, e.value.cookies, e.value.at);
      }
      // Nothing kept yet reads as null, as no account key does: the strict reading before writing tells them apart.
      if (kept == null || kept['v'] == _version) await _push(app, kept ?? const {'v': _version});
    } catch (_) {
      // Whatever went wrong is tried again at the next pull.
    } finally {
      _busy = false;
    }
  }

  /// A kept entry's cookies and when it was kept; null for one that is not.
  static ({Map<String, String> cookies, int at})? _entry(Object? entry) {
    if (entry is! Map) return null;
    final cookies = (entry['cookies'] as Map?)?.cast<String, Object?>();
    if (cookies == null || cookies.isEmpty) return null;
    return (cookies: {for (final c in cookies.entries) c.key: '${c.value}'}, at: (entry['at'] as num?)?.toInt() ?? 0);
  }

  /// When an entry was signed out of ([unshare]), in milliseconds; 0 for one that was not.
  static int _goneAt(Object? entry) => entry is Map ? (entry['gone'] as num?)?.toInt() ?? 0 : 0;

  /// The services signed out of here that the account may still keep, and when each was: `<service>:<ms>`, comma
  /// between, until the relay has taken the removal.
  static const _goneKey = 'curl_gone';
  static Map<String, int> _goneOf(AppState app) => {
        for (final e in app.choice(_goneKey, '').split(','))
          if (e.split(':') case [final id, final at] when id.isNotEmpty && int.tryParse(at) != null) id: int.parse(at),
      };
  static void _setGone(AppState app, Map<String, int> gone) => app.set(_goneKey, [for (final e in gone.entries) '${e.key}:${e.value}'].join(','));

  /// Signed out of [serviceId] on this device: its sign-in is removed from what the account keeps (Matt, 2026-12-11,
  /// from the audit of the bridges: a working sign-in stayed there for good). The account's other devices stay signed
  /// in, and do not put it back; a sign-in made after this one is kept as any. Where the relay is away it is done at a
  /// later [pull].
  Future<void> unshare(String serviceId) async {
    final app = this.app;
    if (app == null || StoreBuild.on) return;
    _setGone(app, {..._goneOf(app), serviceId: _now()});
    await _removeGone(app);
  }

  Future<void> _removeGone(AppState app) async {
    final gone = _goneOf(app);
    if (gone.isEmpty) return;
    try {
      final kept = await _me().curlKept(strict: true);
      if (kept != null && kept['v'] != _version) return;
      final entries = Map<String, Object?>.from((kept?['entries'] as Map?)?.cast<String, Object?>() ?? const {});
      var changed = false;
      for (final e in gone.entries) {
        final there = _entry(entries[e.key]);
        // Nothing kept, or a sign-in made since: left as it is.
        if (there == null || there.at > e.value) continue;
        entries[e.key] = {'gone': e.value};
        changed = true;
      }
      if (changed) await _me().curlKeep({...kept!, 'entries': entries});
      // Only what was done: another may have been signed out of meanwhile.
      _setGone(app, {for (final e in _goneOf(app).entries) if (gone[e.key] != e.value) e.key: e.value});
    } catch (_) {
      // No account here, the relay away, or the blob unreadable: again at the next pull.
    }
  }

  /// The sign-ins this device holds now, by service, with when each was made here where this device knows
  /// (`curl_mine_<service>`, set as it shares one; 0 for one made before that was kept).
  Future<Map<String, ({Map<String, String> cookies, int at})>> _held(AppState app) async {
    final out = <String, ({Map<String, String> cookies, int at})>{};
    for (final n in _networks()) {
      if (n is! AccountHelper) continue;
      final cookies = await n.heldSignIn();
      if (cookies == null) continue;
      // A sign-in made here before sign-ins were shared has no time: it is given the moment it is first met, still
      // working. Kept as it is from then on, so two devices settle rather than take turns writing over each other.
      final key = 'curl_mine_${n.service.id}', seen = 'curl_seen_${n.service.id}';
      var at = int.tryParse(app.choice(key, '0')) ?? 0;
      final hash = _hash(cookies);
      if (at == 0 || app.choice(seen, '') != hash) {
        if (at == 0) at = DateTime.now().millisecondsSinceEpoch;
        app.set(key, '$at');
        app.set(seen, hash);
      }
      out[n.service.id] = (cookies: cookies, at: at);
    }
    return out;
  }

  /// Keeps for the account every sign-in this device holds that the account doesn't, and replaces one it keeps where
  /// this device's was made later; written once, and only where something changed ([kept] as just read).
  Future<void> _push(AppState app, Map<String, Object?> kept) async {
    final held = await _held(app);
    if (held.isEmpty) return;
    final entries = Map<String, Object?>.from((kept['entries'] as Map?)?.cast<String, Object?>() ?? const {});
    final from = Account.instance.profiles.deviceName;
    final changed = <String>[];
    for (final e in held.entries) {
      final there = _entry(entries[e.key]);
      final same = there != null && _same(there.cookies, e.value.cookies);
      if (same) continue;
      // Kept already from another device, and this one's is not known to be newer: theirs stands (this device is
      // signed in anyway, and a sign-in made earlier may be the one the service has since turned away).
      if (there != null && e.value.at <= there.at) continue;
      // Signed out of on another device since this one signed in: not kept for the account again by it.
      if (e.value.at <= _goneAt(entries[e.key])) continue;
      entries[e.key] = {'cookies': e.value.cookies, 'at': e.value.at, 'from': from};
      changed.add(e.key);
    }
    if (changed.isEmpty) return;
    // Read again just before writing, as [share] does: what another device kept meanwhile is kept with it.
    final fresh = await _me().curlKept(strict: true) ?? kept;
    if (fresh['v'] != _version) return;
    final merged = Map<String, Object?>.from((fresh['entries'] as Map?)?.cast<String, Object?>() ?? const {});
    for (final id in changed) {
      final there = _entry(merged[id]), was = _entry((kept['entries'] as Map?)?[id]);
      // Another device kept this service between the two readings: theirs is the newer.
      if (there != null && (was == null || there.at > was.at)) continue;
      // Or signed out of it.
      if ((held[id]?.at ?? 0) <= _goneAt(merged[id])) continue;
      merged[id] = entries[id];
    }
    await _me().curlKeep({...fresh, 'entries': merged});
  }

  /// A short fingerprint of a sign-in's cookies, to know them again without keeping them: SHA-256's first 16 hex digits.
  static String _hash(Map<String, String> cookies) {
    final keys = cookies.keys.toList()..sort();
    return sha256.convert(utf8.encode(jsonEncode([for (final k in keys) [k, cookies[k]]]))).toString().substring(0, 16);
  }

  @visibleForTesting
  static String hashForTest(Map<String, String> cookies) => _hash(cookies);

  static bool _same(Map<String, String> a, Map<String, String> b) => a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  /// On the phone, for a paired computer that asks ('signins' across the link): the sign-ins this phone holds, and
  /// those the account keeps where this phone can read them, by service, newer winning. Only a computer paired with
  /// this phone can ask, and the link is sealed end to end (docs/desktop.md).
  Future<Map<String, Object?>> forComputer(Map<String, Object?> args) async {
    final app = this.app;
    if (app == null) return const {'entries': <String, Object?>{}};
    final found = <String, ({Map<String, String> cookies, int at})>{};
    final held = await _held(app);
    try {
      // Bounded well inside the link's own wait: a slow relay costs the account's entries, never this phone's own.
      final kept = await _me().curlKept().timeout(const Duration(seconds: 6));
      if (kept != null && kept['v'] == _version) {
        for (final e in ((kept['entries'] as Map?) ?? const {}).entries) {
          if (_entry(e.value) case final entry?) found['${e.key}'] = entry;
        }
      }
    } catch (_) {}
    // What this phone is signed in with now, where the account keeps nothing for it or keeps something older: it works.
    for (final e in held.entries) {
      final had = found[e.key];
      if (had == null || (!_same(had.cookies, e.value.cookies) && e.value.at >= had.at)) found[e.key] = e.value;
    }
    // X's cookies are no use without its passcode, which the computer asks for itself: not sent.
    found.removeWhere((id, _) => _networks().any((n) => n is AccountHelper && n.service.id == id && n.service.passcode));
    return {
      'entries': {for (final e in found.entries) e.key: {'cookies': e.value.cookies, 'at': e.value.at}},
    };
  }

  /// On a paired computer: what its phone answers ([forComputer]); nothing where the phone is away or too old to say.
  Future<Map<String, ({Map<String, String> cookies, int at})>> _ofPhone() async {
    try {
      final m = await Sms.instance.signInsOfPhone();
      return {
        for (final e in ((m['entries'] as Map?) ?? const {}).entries)
          if (_entry(e.value) case final entry?) '${e.key}': entry,
      };
    } catch (_) {
      return const {};
    }
  }

  /// Keeps [cookies], a sign-in to [serviceId] just made on this device, for the account's other devices: read, joined
  /// and written back whole (the plugin list and the other entries kept as they are). Marked applied here, so this
  /// device doesn't sign in with it again.
  Future<void> share(String serviceId, Map<String, String> cookies) async {
    final app = this.app;
    if (app == null || cookies.isEmpty || StoreBuild.on) return;
    // When it was made, before the relay is tried: where the relay is away, the next [pull] knows this sign-in from
    // the one the account still keeps, and keeps this one in its place ([_push]). A removal still waiting (signed out,
    // then in again) takes only what was made before it, so it waits until this one is kept.
    final at = _now();
    app.set('curl_mine_$serviceId', '$at');
    app.set('curl_seen_$serviceId', _hash(cookies));
    try {
      final kept = await _me().curlKept(strict: true) ?? {'v': _version};
      if (kept['v'] != _version) return;
      final entries = Map<String, Object?>.from((kept['entries'] as Map?)?.cast<String, Object?>() ?? const {});
      entries[serviceId] = {'cookies': cookies, 'at': at, 'from': Account.instance.profiles.deviceName};
      await _me().curlKeep({...kept, 'entries': entries});
      // Kept in the old one's place: nothing of it is left to remove. Not a sign-out made since.
      _setGone(app, {for (final e in _goneOf(app).entries) if (e.key != serviceId || e.value > at) e.key: e.value});
      app.set('curl_applied_$serviceId', '$at');
    } catch (_) {
      // The relay away, or the blob unreadable: not written over; the next [pull] keeps it.
    }
  }

  /// The synced cookies of [serviceId] as the extension last kept them, and when; null where there are none. Google
  /// Messages' ('gmessages', GMFB-10) are read here rather than applied: pairing makes Google ask for an emoji on the
  /// phone, so it is started by the person, from Google Messages' setup (lib/gm/google_signin_flow.dart).
  Future<({Map<String, String> cookies, int at})?> entryOf(String serviceId) async {
    try {
      final kept = await _me().curlKept();
      if (kept == null || kept['v'] != _version) return null;
      final entry = (kept['entries'] as Map? ?? const {})[serviceId];
      if (entry is! Map) return null;
      final cookies = (entry['cookies'] as Map?)?.cast<String, Object?>();
      if (cookies == null || cookies.isEmpty) return null;
      return (cookies: {for (final c in cookies.entries) c.key: '${c.value}'}, at: (entry['at'] as num?)?.toInt() ?? 0);
    } catch (_) {
      return null;
    }
  }

  /// Signs this device in to [serviceId] with a synced entry's [cookies], kept at [at] (ms), unless it is signed in
  /// already or this entry was tried before (`curl_applied_<service>` holds the time of the last one applied).
  Future<void> _apply(AppState app, String serviceId, Map<String, String> cookies, int at) async {
    final n = _networks().where((n) => n.id == serviceId).firstOrNull;
    if (n is! AccountHelper) return; // only cookie-login helpers can take cURL entries
    // X also needs its passcode, which only the person can give: its sign-in screen offers the synced cookies.
    if (n.service.passcode) return;
    final appliedKey = 'curl_applied_$serviceId', triedKey = 'curl_tried_$serviceId', doneKey = 'curl_done_$serviceId', failedKey = 'curl_failed_$serviceId';
    final already = int.tryParse(app.choice(appliedKey, '0')) ?? 0;
    final hash = _hash(cookies);

    // Already signed in on this device: note we've seen this entry and leave the live session alone. Signed out of it
    // later, these same cookies are not signed in again.
    if (n.state == InboxState.ready || n.state == InboxState.signingIn) {
      if (at > already) app.set(appliedKey, '$at');
      app.set(triedKey, hash);
      app.set(doneKey, hash);
      return;
    }
    // Switched off by the person, here or on another of their devices: left off. Not a switch that is off only because
    // the app settled it so: every network a device finds no session of at its first start is settled off
    // (Inbox._startOne), and that was taken for the person's choice, so a computer never signed in with what the phone
    // had (Matt, 2026-11-28: "I'm logged into discord on my phone and other accounts but it's not logging me in on my
    // desktop account"; GMFB-69).
    if (app.choice('inbox_on_$serviceId', '') == 'off' && (app.choice(Inbox.offByHandKey(serviceId), '') == 'hand' || _saidOff('net$serviceId'))) return;
    // These very cookies signed in with here before, and since signed out of: not again, whatever time they carry. Only
    // another sign-in, made somewhere since, is tried. (`curl_tried` alone, from a build that kept nothing else, was
    // set before the sign-in was asked for and stayed whether it worked or not: it is a sign-in that worked only where
    // the entry was also marked applied, which a failure never was.)
    if (app.choice(doneKey, '') == hash) return;
    if (app.choice(triedKey, '') == hash && at <= already) return;
    // Tried and not signed in (below): again later, a few times, further apart each time.
    final failed = _Failed.read(app.choice(failedKey, ''));
    if (failed.hash == hash && !failed.due(_now())) return;
    // Nothing newer than what we last signed in with, and not currently signed in: the cookies likely expired the
    // same way here; try again only when the extension has captured fresher ones.
    if (at <= already && already > 0) return;

    // Not started yet (a plugin switched off, or never started): switch it on so its helper runs, then sign in.
    if (n.state == InboxState.unavailable) await Inbox.instance.enable(n);
    // A helper just started takes a moment to say it is up: wait for it, rather than give up on this entry until the
    // next pull (the reason a synced Discord never signed in on a phone, 2026-11-21).
    for (var i = 0; i < 40 && n.state == InboxState.unavailable; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    if (n.state != InboxState.signedOut) return; // helper not in this build

    final ok = await n.signIn(jsonEncode(cookies), share: false);
    if (ok) {
      app.set(triedKey, hash);
      app.set(doneKey, hash);
      app.set(appliedKey, '$at');
      app.set(failedKey, '');
      return;
    }
    // Not signed in: the service turned the cookies away, or nothing was wrong with them at all (the helper not up
    // yet, no connection that moment, the service slow to answer). The two can't be told apart from here, and one try
    // used to be the only one these cookies ever got on this device, so a computer that was offline for it stayed at
    // "Sign in" for good (Matt, 2026-11-28: "it's switched on it just says sign in").
    app.set(failedKey, _Failed(hash, failed.hash == hash ? failed.times + 1 : 1, _now()).words);
  }

  /// The time now, in milliseconds; a test's own.
  @visibleForTesting
  int Function() now = () => DateTime.now().millisecondsSinceEpoch;
  int _now() => now();
}

/// A synced sign-in that was tried on this device and did not sign in: which cookies (their fingerprint), how many
/// times, and when last. Kept as `hash:times:at`.
class _Failed {
  const _Failed(this.hash, this.times, this.at);
  final String hash;
  final int times, at;

  static _Failed read(String words) {
    final p = words.split(':');
    if (p.length != 3) return const _Failed('', 0, 0);
    return _Failed(p[0], int.tryParse(p[1]) ?? 0, int.tryParse(p[2]) ?? 0);
  }

  String get words => '$hash:$times:$at';

  /// How long after each failure the next try waits: five tries in all, over about a day.
  static const waits = [Duration(minutes: 5), Duration(minutes: 30), Duration(hours: 3), Duration(hours: 20)];

  /// Whether it is time to try again: never once every wait has been used.
  bool due(int now) => times > 0 && times <= waits.length && now - at >= waits[times - 1].inMilliseconds;
}
