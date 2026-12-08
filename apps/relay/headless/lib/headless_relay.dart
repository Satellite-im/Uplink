import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/relay_host/handover.dart';
import 'package:ghost_messaging/relay_host/manage.dart';
import 'package:ghost_messaging/relay_host/relay_stats.dart';
import 'package:ghost_relay/circle_relays.dart' show CircleStore;
import 'package:ghost_relay/federation.dart';
import 'package:ghost_relay/files.dart';
import 'package:ghost_relay/home_record.dart' show HomeBook;
import 'package:ghost_relay/host_limits.dart';
import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/place.dart';
import 'package:ghost_relay/traffic.dart';
import 'package:ghost_relay/ws_door.dart' show WireBudget;

import 'prefs.dart';

/// The relay with a window of its own, without the window (docs/CIRCLE_RELAYS.md, section 9, "A home server"): for a
/// server with no screen, Linux or a Mac, run as a service (apps/relay/bin/uplink_relay.dart).
///
/// - **The same relay** Uplink and Uplink Relay host: the same hub, the same key and folder (`relay/` in Uplink's folder,
///   or the folder given), the same `limits.json`, handed between them by lib/relay_host/handover.dart as Uplink Relay's
///   window is (it is Uplink Relay: the `window` side, and the same one-copy lock).
/// - **Nothing listens.** No local network door and no Direct: it dials out to its official relay and asks to stay, and
///   everything it serves comes over that link (sections 4 and 8), so a home connection behind CGNAT, with no public
///   address and no port opened, works as well as any.
/// - **Managed from another device** ([ManageServer]): paired by the code it prints, then `manage` requests over the
///   link, given by stage 3's link as a [ManageLink] ([linkOf]).
///
/// Pure Dart: no Flutter, so `dart compile exe` makes one file of it.
class HeadlessRelay extends ManagedRelay {
  HeadlessRelay({
    required this.relayDir,
    required this.prefs,
    String? via,
    this.linkOf,
    this.viaDial,
    this.viaPorts = const {},
    this.viaPlain = false,
    void Function(String line)? log,
    DateTime Function()? now,
    Map<String, String>? environment,
  })  : _via = via,
        _env = environment ?? Platform.environment,
        _log = log ?? print,
        _now = now ?? DateTime.now,
        handover = RelayHandover(folder: () async => relayDir, side: RelaySide.window, now: now);

  /// The relay's folder, Uplink's own (`relay/` in the folder Uplink keeps everything in).
  final Directory relayDir;
  final RelayPrefs prefs;
  final RelayHandover handover;

  /// The official relay it stays linked to, where neither the choices nor the command line name one.
  static const defaultVia = 'wss://deepspaceshipping.co/hub';

  /// How stage 3's link gives the managing half its frames, once the federation is up; null: no managing over the link
  /// in this build (a test hands requests to [manage] itself).
  final ManageLink? Function(Federation fed)? linkOf;

  final FedDial? viaDial;
  final Set<int> viaPorts;
  final bool viaPlain;
  final String? _via;

  /// Where GHOST_PLACE and GHOST_PLACE_AT are read: where its keeper says it is, said in its greeting for the relay maps
  /// of the circles that took it in (relay/lib/place.dart; Matt, 2026-12-07).
  final Map<String, String> _env;

  /// Where it says it is, as it last started; null where its keeper says nowhere.
  RelayPlace? get place => _place;
  RelayPlace? _place;
  final void Function(String line) _log;
  final DateTime Function() _now;

  /// The choices it shares with the window (lib/relay_host/relay_host_io.dart's keys): on, the public relay, its pass
  /// phrase, and its name once known.
  static const onKey = 'relay_host_on', viaKey = 'relay_host_via', idKey = 'relay_host_id', passKey = 'relay_host_pass';
  static const movedKeys = ['relay_host_lan', 'relay_host_port', viaKey, 'relay_host_helpers', idKey];

  /// Limits for a relay with no limits.json: the app's small ones.
  static const maxConnections = 200, heldBytes = 24 << 20, roomKeepBytes = 8 << 20, wireMost = 16 << 20, wireEach = 4 << 20;
  static const viaQueue = 8 << 20, maxSignsV2 = 2000, newV2AnHourAll = 200, homesOwn = 1000, homesOthers = 1000;

  /// How often it looks at where the person wants it run, while it waits for Uplink or runs it.
  static const lookEvery = Duration(seconds: 2);

  Hub? _hub;
  Federation? _fed;
  Files? _files;
  Traffic? _traffic;
  ManageServer? _server;
  ManageOverLink? _overLink;
  Timer? _look;
  bool _busy = false, _closed = false;
  String? _waitingSaid;

  /// The relay's name, once it has started once.
  /// What the official relay this one dialled passes over the link is answered by (the tests ask it directly).
  Future<Map<String, Object?>> Function(Map request)? get overLink => _fed?.manage.whole;

  String? get relayId => _fed?.id ?? (prefs.read(idKey).length == 32 ? prefs.read(idKey) : null);
  bool get running => _hub != null;
  String get via => prefs.read(viaKey).isNotEmpty ? prefs.read(viaKey) : (_via ?? defaultVia);

  @override
  bool get paused => prefs.read(onKey) != 'on';

  /// Opens: on unless paused before, run here unless Uplink on this computer has it (then it waits, looking every
  /// [lookEvery], until the person moves it here: `uplink-relay take`).
  Future<void> start() async {
    await relayDir.create(recursive: true);
    if (!prefs.has(onKey)) prefs.write(onKey, 'on');
    // A server with no Uplink on it: nobody has chosen, so it is this one's.
    if (!await File('${relayDir.path}${Platform.pathSeparator}${RelayHandover.homeName}').exists()) await handover.setHome(RelaySide.window);
    await _lookNow();
    _look = Timer.periodic(lookEvery, (_) => unawaited(_lookNow()));
  }

  Future<void> _lookNow() async {
    if (_busy || _closed) return;
    _busy = true;
    try {
      final home = await handover.home();
      if (home != RelaySide.window) {
        if (running) {
          // Moved to Uplink: handed over and stopped.
          await handover.give(_moved(), await prefs.secretRead(passKey));
          await _stop();
          _log('Moved to Uplink on this computer; this relay stopped. `uplink-relay take` moves it back.');
        } else if (_waitingSaid != 'app') {
          _waitingSaid = 'app';
          _log('Uplink on this computer runs the relay. `uplink-relay take` moves it here.');
        }
        return;
      }
      _waitingSaid = null;
      // Paused, it runs still, linked for its paired devices only ([pause]).
      if (!running) await _start();
    } finally {
      _busy = false;
    }
  }

  Map<String, String> _moved() => {for (final k in movedKeys) k: prefs.read(k)};

  Future<void> _start() async {
    if (!await handover.takeWithin(const Duration(seconds: 15))) {
      _log('Uplink still runs the relay; trying again.');
      return;
    }
    final handed = await handover.receive();
    if (handed != null) {
      for (final k in movedKeys) {
        final v = handed.settings[k];
        if (v != null) prefs.write(k, v);
      }
      await prefs.secretKeep(passKey, (handed.pass ?? '').trim());
      _log('Took the relay over from ${handed.from.words}, with its choices.');
    }
    try {
      final paused = this.paused;
      final limits = paused ? null : _limits();
      _place = RelayPlace.fromEnvironment(_env);
      final data = limits == null ? null : (limits.drive.isEmpty ? relayDir : Directory(limits.drive));
      if (data != null) await data.create(recursive: true);
      final traffic = limits == null ? null : Traffic(limits: limits, usageFile: _at('usage.json'), drivePath: data?.path);
      final pass = await prefs.secretRead(passKey);
      final fed = Federation(
        dataDir: relayDir,
        // Its circles' grants, as a paired device sends them ([setGrants]) or Uplink on the same computer writes them.
        config: FedConfig(mode: FedMode.list, via: via, plain: viaPlain, ports: viaPorts, grantsFile: _at(grantsFileName).path),
        dial: viaDial,
        queueBytes: viaQueue,
        queuedBytes: viaQueue,
        maxLinks: 4,
        maxPeers: 16,
        homes: HomeBook(file: _at('homes.json'), maxOwn: homesOwn, maxOthers: homesOthers),
      );
      final hub = Hub(
        federation: fed,
        dataDir: relayDir,
        // Paused: nobody's connection taken, so nothing carried; the link stays, for its paired devices.
        maxConnections: paused ? 0 : maxConnections,
        heldBytes: limits?.heldBytes ?? heldBytes,
        roomKeepBytes: limits?.historyBytes ?? roomKeepBytes,
        keepHeld: limits != null && data != null,
        heldDir: data == null ? null : Directory('${data.path}${Platform.pathSeparator}held'),
        maxSignsV2: maxSignsV2,
        newV2AnHourAll: newV2AnHourAll,
        wire: WireBudget(most: wireMost, eachOut: wireEach, traffic: traffic),
        pass: (pass ?? '').isEmpty ? null : pass,
        passSalt: fed.id,
        hosted: true,
        trustsProxy: false,
        names: [fed.id],
        place: _place,
      );
      hub.start();
      // Its circles' Files chunks, placed here by the official relays (stage 4): in circles/ on its drive, within the
      // disk given to files, divided by limits.json's shares.
      if (limits != null && data != null) {
        fed.circleStore = CircleStore(
          dir: Directory('${data.path}${Platform.pathSeparator}circles'),
          disk: () => _limits()?.filesBytes ?? 0,
          circles: () => fed.ownGrantRooms,
          shares: () => _limits()?.shares ?? const {},
        );
      }
      Files? files;
      if (limits != null && data != null) {
        final share = limits.filesBytes;
        files = Files(dir: Directory('${data.path}${Platform.pathSeparator}files'), config: FilesConfig(maxFile: min(const FilesConfig().maxFile, share), spaceQuota: share, total: share, roomy: const {}), traffic: traffic);
        // A drive that has kept files a long while is read through before it starts: said, so a wait here is seen.
        _log('Reading its files on ${data.path}…');
        await files.start();
      }
      traffic?.start();
      _fed = fed;
      _hub = hub;
      _files = files;
      _traffic = traffic;
      if (prefs.read(idKey) != fed.id) prefs.write(idKey, fed.id);
      final server = _server ??= ManageServer(dir: relayDir, keys: _relayKeys(), relay: this, now: _now);
      // What a paired device asks through the official relay this one dialled comes over its link (stage 3,
      // relay/lib/manage_link.dart) and is answered here.
      fed.manage.whole = (m) => server.handle(m.cast<String, Object?>());
      final link = linkOf?.call(fed);
      if (link != null) {
        _overLink = ManageOverLink(link, server)..start();
      }
      _log(paused
          ? 'Relay ${fed.id} paused: linked to $via for its paired devices, carrying nothing.'
          : 'Relay ${fed.id} running, linked to $via${limits == null ? ' (no limits.json: the small limits Uplink starts with)' : ''}'
              '${_place == null ? '' : ', saying it is in ${_place!.city}'}.');
    } catch (e) {
      await _stop();
      _log('The relay couldn\'t start: ${'$e'.split('\n').first}');
    }
  }

  Future<void> _stop() async {
    await _overLink?.stop();
    _overLink = null;
    final hub = _hub, files = _files, traffic = _traffic;
    _hub = null;
    _fed = null;
    _files = null;
    _traffic = null;
    hub?.stop();
    files?.stop();
    traffic?.close();
    await handover.release();
  }

  /// Stopped for good, before the program ends: the lock let go.
  Future<void> shutdown() async {
    _closed = true;
    _look?.cancel();
    _look = null;
    await _stop();
    await prefs.flush();
  }

  /// The relay's own key (relay-key.json, written by the federation as it first started), which signs its answers.
  NetKeys _relayKeys() {
    final j = jsonDecode(_at('relay-key.json').readAsStringSync()) as Map;
    return NetKeys.fromScalar(NetCrypto.unhex(j['scalar'] as String));
  }

  File _at(String name) => File('${relayDir.path}${Platform.pathSeparator}$name');

  /// The file its circles' grants are kept in: Uplink's own name for it (lib/relay_host/relay_host_io.dart).
  static const grantsFileName = 'grants.json';

  @override
  Future<void> setGrants(List<Map<String, Object?>> grants) async {
    final text = jsonEncode({'grants': grants});
    final f = _at(grantsFileName);
    try {
      if (f.existsSync() && f.readAsStringSync() == text) return;
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(f.path);
      _log('Holds ${grants.length} circle ${grants.length == 1 ? 'grant' : 'grants'} now.');
    } catch (_) {}
  }

  HostLimits? _limits() {
    try {
      return HostLimits.decode(_at('limits.json').readAsStringSync());
    } catch (_) {
      return null;
    }
  }

  // --- managed from another device ----------------------------------------------------------------------------------

  /// A request handed in by the link (or a test): the signed answer. Null where the relay hasn't started once, so it has
  /// no key to answer with.
  Future<Map<String, Object?>?> manage(Map<String, Object?> request) async {
    if (_server == null && !_at('relay-key.json').existsSync()) return null;
    final server = _server ??= ManageServer(dir: relayDir, keys: _relayKeys(), relay: this, now: _now);
    return server.handle(request);
  }

  @override
  void said(String line) => _log(line);

  @override
  Future<Map<String, Object?>?> limits() async {
    try {
      final j = jsonDecode(await _at('limits.json').readAsString());
      return HostLimits.fromJson(j) == null ? null : (j as Map).cast<String, Object?>();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> setLimits(Map<String, Object?> limits) async {
    final l = HostLimits.fromJson(limits);
    if (l == null) return 'Those aren\'t limits this relay takes.';
    if (l.drive.isNotEmpty && !await Directory(l.drive).exists()) {
      // A drive chosen from those it listed ([drives]) names a folder that isn't made yet: made, where the drive is there.
      if (!await Directory(l.drive).parent.exists()) return 'There is no folder ${l.drive} on the relay\'s computer.';
      try {
        await Directory(l.drive).create();
      } catch (_) {
        return 'The relay can\'t write to ${l.drive}.';
      }
    }
    final was = _limits();
    final f = _at('limits.json'), tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(l.toJson()), flush: true);
    await tmp.rename(f.path);
    _log('Limits changed by a paired device.');
    // As in the app: rates and the month change in place; a new disk or drive (or the first limits) starts it again.
    final traffic = _traffic;
    if (running && !paused && (traffic == null || was == null || was.disk != l.disk || was.drive != l.drive)) {
      await _again();
    } else {
      traffic?.setLimits(l);
    }
    return null;
  }

  /// Stops carrying anything at once (every connection closed, no files, no limits' disk), and the circle carries on
  /// without it; the link to the official relay stays, or the device that paused it could never resume it. Stage 3's
  /// hops and stage 4's chunks over the link are to be refused while [paused] (they aren't in this build).
  @override
  Future<void> pause() async {
    if (paused) return;
    prefs.write(onKey, '');
    _log('Paused by a paired device.');
    await _again();
  }

  @override
  Future<void> resume() async {
    if (!paused) return;
    prefs.write(onKey, 'on');
    _log('Resumed by a paired device.');
    await _again();
  }

  /// Started again as it now is: after the answer to the request that asked has gone (the link goes with the hub).
  Future<void> _again() async {
    if (!running) return;
    Timer(const Duration(milliseconds: 200), () async {
      if (_closed) return;
      await _stop();
      await _lookNow();
    });
  }

  /// What Settings › Host Relay's dashboard draws, as lib/relay_host/relay_host_io.dart makes it (`_lookAtStats`).
  @override
  Future<Map<String, Object?>> stats() async => statsNow().toJson();

  /// The drive its own folder is on, and every other drive mounted where second and removable drives are, each with
  /// the folder it would keep its files in there (`Uplink Relay`, or the one its limits name).
  @override
  Future<List<Map<String, Object?>>> drives() async {
    final l = _limits();
    final used = _files?.used ?? 0;
    final here = await DriveSpace.of(relayDir.path);
    final inUse = l == null || l.drive.isEmpty ? here?.mount : (await DriveSpace.of(l.drive))?.mount;
    final out = <Map<String, Object?>>[
      if (here != null) {'mount': here.mount, 'path': relayDir.path, 'total': here.total, 'free': here.free, 'own': true, 'kept': here.mount == inUse ? used : 0},
    ];
    for (final d in await DriveSpace.all()) {
      if (d.mount == here?.mount || d.total <= 0 || (here != null && d.mount == '/System/Volumes/Data')) continue;
      final sep = Platform.pathSeparator;
      final path = l != null && l.drive.isNotEmpty && l.drive.startsWith(d.mount) ? l.drive : '${d.mount.endsWith(sep) ? d.mount : '${d.mount}$sep'}Uplink Relay';
      out.add({'mount': d.mount, 'path': path, 'total': d.total, 'free': d.free, 'own': false, 'kept': d.mount == inUse ? used : 0});
    }
    return out;
  }

  RelayStats statsNow() {
    final hub = _hub, traffic = _traffic;
    if (hub == null) return RelayStats.none;
    if (traffic == null) return RelayStats(connections: hub.connected);
    final files = _files;
    traffic.roomsKeep({...hub.keptByRoom(), ...?files?.usedBySpace()});
    final u = traffic.usage, l = traffic.limits, k = traffic.kinds, d = traffic.drive;
    final (up, down) = traffic.rate;
    return RelayStats(
      up: up,
      down: down,
      minute: traffic.series(TrafficSpan.minute),
      hour: traffic.series(TrafficSpan.hour),
      day: traffic.series(TrafficSpan.day),
      month: u.month,
      monthUp: u.up,
      monthDown: u.down,
      monthCap: l.month,
      resets: HostUsage.nextReset(u.month, l.resetDay),
      messages: k[TrafficKind.messages] ?? 0,
      files: k[TrafficKind.files] ?? 0,
      hops: k[TrafficKind.hops] ?? 0,
      history: k[TrafficKind.history] ?? 0,
      given: l.disk,
      historyBytes: hub.keptBytes,
      filesBytes: files?.used ?? 0,
      heldBytes: hub.heldNow,
      oldestKept: hub.oldestKept,
      diskByRoom: {for (final e in u.byRoom.entries) if (e.value.disk > 0) e.key: e.value.disk},
      trafficByRoom: {for (final e in u.byRoom.entries) if (e.value.up + e.value.down > 0) e.key: e.value.up + e.value.down},
      hopsNow: traffic.hopsNow,
      hopsAll: traffic.hopsAll,
      driveFree: d?.free,
      driveTotal: d?.total,
      diskLow: traffic.diskLow,
      capped: traffic.capped,
      connections: hub.connected,
    );
  }
}
