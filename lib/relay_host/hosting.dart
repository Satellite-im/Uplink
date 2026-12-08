import 'dart:ui' show AppLifecycleState;

import 'package:flutter/foundation.dart';

import '../net/hub_link.dart';
import 'limits.dart';
import 'relay_stats.dart';

/// Whether the app is put away, for a phone's relay ([RelayHosting.appAway]): paused, hidden or gone, never only
/// `inactive`, which split screen, the notification shade and a call's screen are (found in the second review,
/// 2026-11-23: those stopped the relay a minute on).
bool hostAwayIn(AppLifecycleState state) => state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached;

/// A relay hosted from this device, as the screens and the routes see it (docs/OPEN_NETWORK.md, section 5; Matt,
/// 2026-11-22: "i'd like everyone to be able to host a relay from their client"). What runs it is
/// lib/relay_host/relay_host_io.dart, the same hub satellite.im runs (relay/lib/hub.dart), on the Mac, Windows, Linux and
/// Android; an iPhone and a browser have none (lib/relay_host/relay_host.dart makes nothing there). Off unless the
/// person switches it on.
/// A circle relay as Settings › Host Relay's wizard and dashboard work on it (docs/CIRCLE_RELAYS.md, sections 1, 2 and
/// 9): the one on this device ([RelayHosting], lib/relay_host/relay_host_io.dart), or one on another device paired with
/// this app (lib/relay_host/remote_relay.dart, a home server's headless relay, managed over the official relays). The
/// screens see only this, so either plugs in the same way.
abstract class ManagedRelay implements Listenable {
  /// The host's choice: run it or not (paused).
  bool get on;

  /// How it stands now.
  HostState get state;

  /// Why it isn't running, in words to show; null where nothing is wrong.
  String? get problem;

  /// How many installs are signed in to it now.
  int get connections;

  /// Whether it runs on a phone, where it runs only while the app is in use and never on mobile data.
  bool get phone;

  /// How its link to Uplink's relays stands.
  ViaLink get viaLink;

  /// Whether it runs on another device, managed from this one.
  bool get remote;

  /// Runs it, or pauses it.
  Future<void> setOn(bool on);

  /// Sets the pass phrase people must give to use it directly, or none.
  Future<void> setPass(String? phrase);

  /// The limits its host chose in Settings › Host Relay's wizard, kept as `limits.json` in its folder; null until it
  /// is set up, when it runs with the small limits it always had.
  HostLimits? get limits;

  /// Reads its limits where they haven't been yet (they are kept in its folder), for Settings › Host Relay to open on
  /// the wizard or the dashboard.
  Future<HostLimits?> loadLimits();

  /// Whether Settings › Host Relay opens on the dashboard: its limits chosen, or it switched on before there were any.
  bool get setUp => limits != null || on;

  /// Keeps [limits] and puts them to work: rates and the month at once, the disk at the next start (running, it starts
  /// again). A problem in words, or null.
  Future<String?> setLimits(HostLimits limits);

  /// Forgets its limits: Settings › Host Relay opens on the wizard again. Stopped first where it runs.
  Future<void> forgetLimits();

  /// The drives it may keep its files on, each with what is free; the app's own first. Android has the app's files
  /// alone.
  Future<List<DriveChoice>> drives();

  /// Its counts, every few seconds while it runs (relay_stats.dart); [RelayStats.none] while it doesn't.
  ValueListenable<RelayStats> get stats;

  /// When it last started, while it runs.
  DateTime? get runningSince;

  /// What happened lately, the newest first: no member's name or address.
  List<RelayActivity> get activity;

  /// The circles the host chose to offer it to, by room hash.
  Set<String> get circlesChosen;

  /// Chooses to offer it to the circle whose room hash is [room] (named [name] in the activity log), or not. For now
  /// the choice is kept on this device; offers are sent from stage 2 on.
  void chooseCircle(String room, bool on, {required String name});

  /// How a circle chosen stands with it.
  HostCircleState circleState(String room);

  /// Which rooms belong to each circle it serves ([byCircle]: each circle's room hash, and its rooms' hashes), so their
  /// data is counted and kept under that circle's share. Known only to the circle's members: the screens give it.
  void circleRooms(Map<String, Set<String>> byCircle);
}

/// The relay on this computer, which Uplink Relay (apps/relay) runs instead where the person chooses, with Uplink closed
/// (lib/relay_host/handover.dart; Matt, 2026-12-06: "make it available to run from in the app via the Relay section in
/// the settings").
abstract class SharedWithUplinkRelay {
  /// Whether this side may hand it over at all: a computer's Uplink, never a phone's.
  bool get mayHandOver;

  /// Uplink Relay runs it now, as the person chose.
  bool get handedAway;

  /// Where it is handed away: whether Uplink Relay is running it now (it holds the relay's lock), looked at every few
  /// seconds. False where Uplink Relay isn't open, when nothing runs the relay.
  bool get otherSideRuns;

  /// Moves it to Uplink Relay ([uplinkRelay]) or back to Uplink: the same key, folder and choices, so its circles notice
  /// nothing. This side hands over and stops, or takes it back, at once.
  Future<void> runIn({required bool uplinkRelay});

  /// Leaves the circles it is offered to, named, in its folder (`circles.json`), for Uplink Relay's window, which has no
  /// account and knows no circle by name. Only the chosen ones, and only what the dashboard shows of them.
  void noteCircles(List<HostCircle> circles);

  /// What [noteCircles] left, as Uplink Relay's window lists them.
  List<HostCircle> notedCircles();
}

abstract class RelayHosting implements ManagedRelay {
  /// The person's choice: host it or not. Kept with the app's choices (`relay_host_on`); off unless switched on.
  @override
  bool get on;

  /// How it stands now.
  @override
  HostState get state;

  /// Why it isn't running, or what of it isn't (the local network's door), in words to show; null where nothing is
  /// wrong.
  @override
  String? get problem;

  /// The relay's name (32 hex), made from its own key, which is kept in its folder: known once it has started once.
  String? get relayId;

  /// Writes the grants its circles signed for it (each exactly as signed, lib/circles/circle_relays.dart's
  /// `CircleRelay.grant`) where the relay reads them: it shows them to the official relay it stays linked to, which
  /// then places those circles' Files chunks on it. Unchanged ones aren't written again.
  Future<void> setGrants(List<Map<String, Object?>> grants);

  /// The public relay it stays linked to (`via`): Uplink's own, `wss://satellite.im/hub`, unless the person chose
  /// another ([setVia]).
  String get via;

  /// Chooses the public relay it stays linked to: a public relay's address (`relay.example.com`), or empty for Uplink's
  /// own. A problem in words where it isn't one; running, it starts again linked there.
  Future<String?> setVia(String typed);

  /// The city this device's time zone is named for, where it has one ([thisDeviceZonePlace], lib/relay_host/zone_place.dart),
  /// and whether the relay says it, so relay maps draw it there (Matt, 2026-12-08: "I don't see my relay on the relay
  /// map"). Said unless switched off; never the home itself, only its zone's city.
  String? get placeCity;
  bool get placeShown;

  /// Says the zone's city or stops saying it; running, it starts again saying so.
  Future<void> setPlaceShown(bool on);

  /// How many installs are signed in to it now, this app among them where it uses it.
  @override
  int get connections;

  /// Whether devices on the same network may use it, and the port they reach it at; the addresses they reach it by
  /// (`ws://address:port/hub`), while it listens.
  bool get lan;
  int get port;
  List<String> get lanUrls;

  /// This build has a direct route at all (lib/net/p2p), and Direct is switched on: then anyone given [directUrl] can
  /// reach it from anywhere, Direct on at their end too. The address, while the node is up.
  bool get directBuilt;
  bool get directOn;
  String? get directUrl;

  /// Whether people must give a pass phrase to use it.
  bool get hasPass;

  /// Whether this device's Direct knows a link helper: devices far away find it through one. None is known until a
  /// relay this app signs in to names one, so a relay hosted before any was named is found only by devices nearby.
  bool get directHelped;

  /// Whether this is a phone, where it runs only while the app is in use: not offered for this app there.
  @override
  bool get phone;

  /// How the link to [via] stands, said as [viaWords] says it.
  @override
  ViaLink get viaLink;

  /// The address this app reaches it by, in memory: `ghost-relay://<its name>?via=…`; null until it has a name.
  String? get ownUrl;

  /// Whether this app uses it now (Settings › Routes' relay is [ownUrl]).
  bool get inUse;

  /// The relay this app used before it moved onto this one, which it goes back to when this is switched off: empty for
  /// Uplink's own.
  String get usedBefore;

  /// Switches it on or off: on starts it (and keeps the choice), off stops it, moving this app back to the relay it
  /// used before where it was using this one. What it keeps is said in lib/relay_host/words.dart (keptWords).
  @override
  Future<void> setOn(bool on);

  /// Starts it where the person has it on and it isn't running: as the routes start.
  Future<void> startIfOn();

  /// Devices on the same network: their door opened or closed, and the port it listens at (a problem in words where
  /// the port is not one, or is taken).
  Future<void> setLan(bool on);
  Future<String?> setPort(int port);

  /// Sets the pass phrase (null or empty: none). Everyone signed in is signed out to sign in again with it, this app
  /// too.
  @override
  Future<void> setPass(String? phrase);

  /// Moves this app onto it (Settings › Routes' relay switch, with its home record's move), the relay it used before
  /// kept to go back to; a problem in words, or null where it moved.
  Future<String?> useHere();

  /// Whether [url] is this relay ([ownUrl], or its address over Direct).
  bool isMine(String url);

  /// A hub connection to it in memory, for this app ([HubDials.hosted]).
  Future<HubLink> dialHere();

  /// The pass phrase this app gives it, where it asks one.
  String? get ownPass;

  /// Direct was switched on or off in the routes (Net.setDirect), which made or dropped its P2p: channel 1 is opened on
  /// the new one, or closed. Without it a relay started with Direct off never opened it (found in the fourth review,
  /// 2026-11-23), and one kept across Direct off and on held the dropped one.
  void directChanged();

  /// The app put away, or back (Android stops it a minute after the app is put away, and starts it as it comes back).
  void appAway(bool away);

  /// The person signed out: stopped, switched off, and this app's relay set back to the one before it.
  Future<void> signedOut();

  /// The routes are going: stopped, the choice kept.
  Future<void> shutdown();
}

enum HostState {
  /// Not running: switched off, or stopped (the app put away on Android).
  off,
  starting,
  up,

  /// It could not start: [RelayHosting.problem] says why.
  failed,
}

/// How a hosted relay's link to its public relay stands ([RelayHosting.viaLink]).
@immutable
class ViaLink {
  const ViaLink(this.kind, {this.said, this.next});

  final ViaKind kind;

  /// What the public relay said, where it answered no.
  final String? said;

  /// When it is dialled again, where it isn't linked.
  final DateTime? next;
}

enum ViaKind {
  /// The relay isn't running.
  off,

  /// Dialling it, or about to.
  linking,

  /// Linked, and the public relay lets it stay: its people are reached through it.
  stays,

  /// Linked, and the public relay doesn't let relays hosted from an app stay: friends elsewhere can't reach its people.
  linkedOnly,

  /// It answered, and won't link: its relays-that-talk is off, or its keeper doesn't take this one.
  refused,

  /// Nothing answered.
  down,
}
