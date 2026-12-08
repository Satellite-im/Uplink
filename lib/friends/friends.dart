import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../notes_to_self.dart';
import '../account/account.dart' show Account;
import '../account/strangers.dart';
import '../app_state.dart';
import '../desktop/own_calls.dart' show DeskOwnCalls;
import '../net/carrier.dart';
import '../net/hub_carrier.dart' show HubCarrier;
import '../net/hub_link.dart';
import '../net/net.dart';
import '../net/own_room.dart' show OwnRoom;
import '../net/packet.dart';
import '../net/switchboard.dart';
import '../sms.dart';
import '../sounds.dart';
import '../typing.dart';
import 'buddies.dart' show Buddies;
import 'own_devices.dart';

/// What [Friends] stands on: the app's routes (lib/net) and the phone. The app's own is [_AppPort]; a test gives two
/// of its own and lets what one sends reach the other.
abstract class FriendsPort {
  /// The routes' peer for the install named [id], or null where they don't reach it. Friends asks by the id the record
  /// for an address names ([Friends.idOf]), never by an address: the routes' list can hold someone under an address
  /// that isn't theirs (on Android, a member of a group under whatever its admin wrote).
  Peer? peer(String id);

  /// Whether a route that costs nothing is up now: the relay server's, later the local network's; the direct route's
  /// only while a link to someone's device is open.
  bool get internet;

  /// Sends [envelope] to [peer] by the routes. [metered] lets it go by a route that costs (a text); [only] names
  /// the routes it may go by.
  Future<Delivery> send(Peer peer, Envelope envelope, {bool metered = false, bool sealed = true, Set<String>? only});

  /// What the routes bring, and the name of each thing sent as the other install says it has it, however late.
  Stream<Received> get received;
  Stream<String> get acked;

  /// Where encryption and friendship stand with everyone something has been exchanged with.
  Future<List<E2eState>> states();

  /// Whether this device keeps the records for numbers and acts on them: the Android phone. Every other device of an
  /// account (a computer paired with the phone, an iPhone or a computer of its own, a browser) carries friends by
  /// username alone, though what is sent to the account reaches it too: the phone's records for numbers, which a paired
  /// computer shows, are the phone's to act on, say nothing there of who an install is ([Friends.whoIs]), and are never
  /// asked again or answered for from there.
  bool get numbers;

  /// Whether the install [id] is in this device's list of friends by username, whatever it stands at (asked, asking,
  /// friends, blocked): Buddies'. Such an install is never told "end" by Friends ([Friends]' answer to words from one no
  /// record names).
  bool knows(String id);
  Future<void> setFriend(String address, String state);

  /// Sends this phone's key to [address] by text: what turns encryption on, or asks for it.
  Future<void> offerKeys(String address);

  /// A friend's words kept with the phone's messages (android Friends.kt): going, what became of them, taken back,
  /// and come. [id] is the message's own name (its envelope's), which every device of the account keeps it under: what
  /// a copy, a catching up and a history each bring is kept once, however its time reads on each
  /// ([Friends.copyKind]). [state] where it is a copy of what another device of the account sent: a new row is kept
  /// at that, and one kept already is left as it stands.
  Future<int> storeOut(String address, String words, {int? at, String? id, String? state});

  /// Sends [envelope] to this account's other devices (the same identity, here under other connections): sealed with
  /// the account's own key, so only they open it. A delivery with nothing sent where there is no account here
  /// (GMFB-21). The relay hands it to the devices connected to it and keeps it only while none is; [room] sends it to
  /// those on another relay too (lib/net/own_room.dart): `kept` has it kept for each device of the account, handed over
  /// once whenever that device is next there, and `live` reaches those there now and is kept for none. [relay] false
  /// sends it by the room alone: an answer to what came by the room goes back that way ([Friends._backBy]).
  Future<Delivery> sendMine(Envelope envelope, {bool hubOnly = false, String? room, bool relay = true});

  /// The relay this device is signed in on now, by its address; '' where that is not known.
  String get relay;

  /// Whether [peer] is this account's own other devices: what [sendMine] reaches, and what it comes from.
  bool isMine(Peer peer);

  /// The conversations with friends by username kept here, for a new device of the account (GMFB-53): each its
  /// address and its newest messages, oldest first, with each message's own name where it has one and when this device
  /// kept it. With [keptSince] or [keptBefore], only what this device kept at or after the one and before the other,
  /// whenever it was written: a message that came late is among what was kept lately ([Friends.sinceAsk]).
  Future<List<Held>> history({int? keptSince, int? keptBefore});

  /// Messages of [address]'s conversation that another device of the account held, kept here once each: how many new.
  /// [readAt] where that device said what it has read the conversation up to (a build with read marks; 0 where it
  /// never has). [ids] are the messages' own names, one for each of [rows], null for one that has none.
  Future<int> keepHistory(String address, List<PastRow> rows, {int? readAt, List<String?>? ids});

  /// What each conversation with a friend by username is read up to here ([Friends.readKind]), one never read not
  /// among them. Null where this device keeps no such marks.
  Future<Map<String, int>?> readMarks();

  /// Another device of the account has read [address]'s conversation up to [at]: true where the mark here moved.
  Future<bool> keepRead(String address, int at);

  /// This device's number on the account's list and its name; null where it is in no account.
  ({String device, String name})? get thisDevice;

  /// The name on the account's list of the device numbered [device], where it is listed now and is [hub] on the hub (the
  /// name the hub vouched for on what it sent); null where not (Account.vouches).
  Future<String?> vouch(String device, String hub);

  /// The numbers of the devices on the account's list, where this device can read it (it holds the account's key: not
  /// a browser); null where it can't.
  Future<List<String>?> listedDevices();
  Future<void> rowState(int id, String state);
  Future<void> dropRow(int id);

  /// [fresh] false for a copy another device of the account passed on: unread only where the account has not read
  /// that far. [id] is the message's own name, as [storeOut]'s. Answers the time the message is kept at here ([at], or
  /// just past what the conversation is read up to where a friend's clock runs behind); null where it was kept already.
  Future<int?> storeIn(String address, String words, int at, {bool fresh = true, String? id});

  /// Tells when the people or the routes change.
  Listenable get changed;

  /// Whether a relay server answers where the app would look for one. Asked before anyone is a friend, when the
  /// routes have had nobody to dial for.
  Future<bool> probe();

  /// Whether what was last sent to the install [id] waits on this app's relay for theirs to be reached (it said so:
  /// `waiting` in its answer): what is unanswered for them is sent again only now and then meanwhile, since every copy
  /// would wait beside the first (found in the review, 2026-11-23).
  bool waitingAtRelay(String id);
}

/// A message as one device of an account hands it to another that has just been signed in on (GMFB-53;
/// [Friends.historyKind]): its words, when it was written, and whether it was this account's own.
typedef PastRow = ({String t, int at, bool o});

/// A conversation as a device holds it ([FriendsPort.history]): its messages, oldest first, and beside each (by its
/// place in [rows]) the message's own name, null where it has none (kept by a build from before), and when this device
/// kept it, by its own clock.
typedef Held = ({String address, List<PastRow> rows, List<String?> ids, List<int> kept});

/// Friends (Matt, 2026-11-14: "Add a friend system that allows users to talk without using SMS or MMS but still
/// validate accounts by telephone numbers for now. If both users chatting are on ghost messenger show an 'add
/// friend' button").
///
/// **Who can be one.** Someone encryption is on with: the two phones exchanged keys by text, which is what proved
/// each number to the other. Add friend on someone who has the app and has not exchanged keys yet sends this
/// phone's key first ('want'), and asks as soon as theirs is here.
///
/// **Becoming friends** is said over the routes (lib/net), sealed, as an envelope of kind `friend`: `ask`, then
/// `yes` from the other, or `no`; `end` when one of them stops. Two who ask each other are friends at once. Where
/// the two stand is kept on the phone's encryption record for them (android E2e.friend): '', 'want', 'asked',
/// 'invited', 'yes'.
///
/// **What friends write** goes as an envelope of kind `text` by a route that costs nothing, and is kept with the
/// phone's own messages on both phones, so the conversation, the list, search and a paired computer show it as
/// they show a text, marked as having come by the internet. Where no such route is up it is not sent this way at
/// all ([sendText] says so) and goes as the encrypted text it would have been. Where the relay server is keeping it
/// for a friend who is away, one data text with nothing in it follows (`wake`, at most every ten minutes a
/// person), so a closed app's phone can say a message is waiting.
///
/// Nothing is offered until a relay server is known to answer ([available]): a build with none to reach offers
/// what it did before.
///
/// **Who someone is** comes from the records that say so, by the name of their key (found in review, 2026-11-23):
/// a number friend is the encryption record for that number, whose key gives an id (android E2e.state); a friend by
/// username is the record their username stands for (UsernameChats.states), by the ids of their installs. What comes
/// is from whoever the record naming the id that sealed it is for ([addressOf]); what goes, goes to the id the record
/// for an address names ([idOf]). The address the routes have for someone is never asked: on Android they reach the
/// members of this phone's groups too, each under whatever address the group's admin wrote, which may be a friend's
/// number or "@friend".
class Friends extends ChangeNotifier {
  Friends(this._port);

  static Friends? _instance;
  static Friends get instance => _instance ??= Friends(_AppPort());

  /// A stand-in for the app's own, for a test of a screen; null puts the app's own back.
  @visibleForTesting
  static set instance(Friends? f) => _instance = f;

  /// The one the app runs, where it has been started; null before then, and where nothing has asked for one (a test
  /// of something else). For what only has something to tell it ([noteRead]) and should not be what makes it.
  static Friends? get ifStarted => (_instance?._started ?? false) ? _instance : null;

  final FriendsPort _port;
  AppState? _app;

  /// Where each person stands, by their number's [digits].
  final Map<String, E2eState> _by = {};

  /// Who each install is: the record that names its id, by that record's address ([digits]), as [whoIs] decides.
  Map<String, String> _byId = {};
  final Map<String, int> _rows = {};

  /// When each friend was last sent a wake, by their id.
  final Map<String, DateTime> _woke = {};

  /// What went out and has had no answer yet, by its envelope's id: sent again until the friend's app says it has
  /// it ([_resend]). Kept with the app's choices (`friends_out`), so an app closed meanwhile goes on after.
  final Map<String, _Out> _out = {};

  /// The ids of what friends wrote that is kept already (`friends_in`, the newest [keepSeen]): what is sent again
  /// because an answer was lost is not kept twice.
  final List<String> _seen = [];
  Timer? _again;

  /// How long something unanswered is sent again for before it is said to have failed.
  static const giveUpAfter = Duration(days: 3);
  static const keepSeen = 1000;

  /// The message named [id] is kept here, or is this device's own: noted, and kept with the choices.
  void _see(String id) {
    _seen.add(id);
    if (_seen.length > keepSeen) _seen.removeRange(0, _seen.length - keepSeen);
    _app?.keep('friends_in', _seen.join(','));
  }

  /// When something unanswered is next sent: twenty seconds after, then twice as long each time, five minutes at most.
  static Duration resendAfter(int tries) => Duration(seconds: (20 * (1 << (tries - 1).clamp(0, 10))).clamp(20, 300));

  /// How long between copies while this app's relay says what was sent waits there for the friend's relay.
  static const waitingResendAfter = Duration(hours: 1);

  /// Why the last words to a friend weren't taken by any route, as the routes said it (their relay refused them, or
  /// can't be reached from this app's): shown in the conversation in place of a reason of its own. Null where nothing
  /// was refused.
  String? lastRefusal;
  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _soon;
  bool _started = false;

  // Whether a relay server has answered since the app started ([available]), and when one was last looked for
  // ([look]).
  bool? _answers;
  DateTime? _asked;

  /// How long before a friend who is away is sent another wake.
  static const wakeEvery = Duration(minutes: 10);

  /// A number as two phones agree on it whatever each wrote before it: its last ten digits. A username (`@name`) is
  /// never read as a number, whatever digits it holds: usernames may (Me.goodUsername), and "@ben.5550002222" was read
  /// as Ben's number and stood in for him (found in review, 2026-11-23).
  static String digits(String address) {
    final t = address.trim();
    if (t.startsWith('@')) return t.toLowerCase();
    final d = address.replaceAll(RegExp(r'[^0-9]'), '');
    return d.length >= 7 ? (d.length > 10 ? d.substring(d.length - 10) : d) : t.toLowerCase();
  }

  /// Starts listening to the routes. Asked for once, as the app opens, after the routes are set up.
  Future<void> start([AppState? app]) async {
    if (_started) return;
    _started = true;
    _app = app;
    _subs.add(_port.received.listen(_take));
    // The account's own room moves the time it is asked from next only once what came from it is kept here.
    if (_port is _AppPort) Net.instance.ownHandled = _ownSettled;
    _subs.add(_port.acked.listen(_acked));
    _port.changed.addListener(_changed);
    _loadOut();
    _loadReadOut();
    _loadCopiesOut();
    _loadSince();
    _relayWas = _port.relay;
    _watchOut();
    await refresh();
    unawaited(_askHistory());
    unawaited(_askSince());
    // What was read and not told before the app closed, or before this started.
    if (_readOut.isNotEmpty) _readSoon = Timer(readSettle, () => unawaited(_sendRead()));
    // And the copies of messages no device of the account had said it has before it closed.
    if (_copiesOut.isNotEmpty) unawaited(_sendCopies(all: true));
    // A request that never got an answer is said again, by a route that costs nothing: either was lost.
    for (final s in _by.values.where((s) => s.on && s.friend == 'asked' && _actsOn(s))) {
      _say(s.address, 'ask');
    }
  }

  /// What the routes brought, handled ([_received]); and what the account's other devices sent, watched until it is
  /// kept here ([_ownSettled]).
  void _take(Received r) {
    final handling = _received(r);
    if (!_port.isMine(r.peer)) return;
    final done = handling.then<void>((_) {}, onError: (Object e, StackTrace s) => Zone.current.handleUncaughtError(e, s));
    _ownWork.add(done);
    unawaited(done.whenComplete(() => _ownWork.remove(done)));
  }

  final Set<Future<void>> _ownWork = {};

  /// Completes once everything the account's other devices sent that has come so far is kept here: until then the
  /// account's own room is asked again from where it was (Net.ownHandled), so what was handed over and not kept yet as
  /// the app was closed is handed over again.
  Future<void> _ownSettled() async {
    while (_ownWork.isNotEmpty) {
      await Future.wait(List.of(_ownWork));
    }
  }

  /// How what answers something another device of the account sent goes: back the way it came. What came by the
  /// account's own room (lib/net/own_room.dart) came from a device on another relay, and goes back by the room alone,
  /// as [room] says: put in this relay's mailbox besides, it would wait there for a device that never signs in to it,
  /// beside the copies the mailbox is for, and say it was kept. What came by the relay or a direct link goes back so,
  /// as it always did.
  static ({String? room, bool relay}) _backBy(String? via, {required String room}) =>
      via == OwnRoom.keptId || via == OwnRoom.liveId ? (room: room, relay: false) : (room: null, relay: true);

  /// Whether this device acts on [s]: every record on the phone; elsewhere friends by username alone ([FriendsPort.numbers]).
  bool _actsOn(E2eState s) => _port.numbers || s.address.startsWith('@');

  Future<void> shutdown() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    _soon?.cancel();
    _again?.cancel();
    _readSoon?.cancel();
    _readSoon = null;
    _readOut.clear();
    _readFresh.clear();
    _readUnsure.clear();
    _readTries = 0;
    _copiesOut.clear();
    _copyAgain = _copyAgainAll = false;
    _sinceLater?.cancel();
    _sinceLater = null;
    _wasAway = false;
    for (final a in _askings) {
      a.quiet?.cancel();
    }
    _askings.clear();
    _catchUp = null;
    _catchUpAt = 0;
    _asking = false;
    _sinceRetried = 0;
    _sinceShorts = 0;
    _copyFrom = 0;
    for (final t in _sinceTimers.values) {
      t.cancel();
    }
    _sinceTimers.clear();
    _sinceWaiting.clear();
    _sinceAnswered.clear();
    _sinceDone.clear();
    _sinceCut.clear();
    _marksHeard.clear();
    _vouches.clear();
    if (_started) _port.changed.removeListener(_changed);
    if (_port is _AppPort && Net.instance.ownHandled == _ownSettled) Net.instance.ownHandled = null;
    _ownWork.clear();
    _started = false;
    _by.clear();
    _byId = {};
    _rows.clear();
    _woke.clear();
    _ended.clear();
    _lookedAt = null;
    _looking = null;
    _out.clear();
    _seen.clear();
    _historyAsked = false;
    _answering.clear();
    _takenRows.clear();
    _takenParts = 0;
    _nonce = null;
  }

  /// The people or the routes changed: read again a moment later, so many changes at once are one reading.
  void _changed() {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 120), () async {
      await refresh();
      // A route that has just come up: what is waiting for an answer goes now, not at its next turn.
      if (_port.internet) _resend(all: true);
      // And what was read while no route would take it ([noteRead]).
      if (_port.internet && _readOut.isNotEmpty) unawaited(_sendRead());
      // And the copies of messages for the account's other devices that none of them has said it has.
      // Whether or not the relay is up: a direct link to the device may be (with none, a look ends at two refusals).
      if (_copiesOut.isNotEmpty) unawaited(_sendCopies(all: true));
      // Away from the relay, whatever the account's other devices said or read was handed to them alone
      // ([_askSince] asks for it, even where it has only just asked). On another relay than before, too: what this
      // device asked on the last one is kept there, where the others may never look.
      final relay = _port.relay;
      if (!_port.internet || relay != _relayWas) _wasAway = true;
      _relayWas = relay;
      unawaited(_askHistory());
      unawaited(_askSince());
      // And what was read, and this run's asking where no new one was due, that a route took and no device of the
      // account has said it has: a connection of theirs that had died is the likeliest reason for both.
      _resendOwn(all: true);
    });
  }

  /// Reads where everyone stands again, and asks those it was waiting to ask now that their key is here.
  Future<void> refresh() async {
    List<E2eState> all;
    try {
      all = await _port.states();
    } catch (_) {
      return;
    }
    _by
      ..clear()
      ..addEntries(all.map((s) => MapEntry(digits(s.address), s)));
    // Off the phone, only friends by username say who an install is: what a paired computer's own routes bring is kept
    // with them, as before, never handed to the phone's conversation with the same person's number.
    _byId = whoIs(all.where(_actsOn));
    _failForOthers();
    for (final s in all.where((s) => s.on && s.friend == 'want' && _actsOn(s))) {
      await _ask(s.address);
    }
    if (_port.internet && _answers != true) {
      _answers = true;
      _app?.setFlag('friends_seen', true);
    }
    notifyListeners();
  }

  // --- what the screens ask -------------------------------------------------------------------------------------------

  /// Whether friends can be offered at all: a relay server has answered this phone, now or before.
  bool get available => _port.internet || _answers == true || (_app?.flag('friends_seen', fallback: false) ?? false);

  /// Looks whether a relay server answers, where that is not known: a conversation with someone who has the app
  /// asks as it opens. At most every ten minutes; listeners are told when the answer is yes.
  Future<void> look() async {
    if (available || !(_app?.flag('net_on') ?? true)) return;
    final last = _asked;
    if (last != null && DateTime.now().difference(last) < const Duration(minutes: 10)) return;
    _asked = DateTime.now();
    bool yes;
    try {
      yes = await _port.probe();
    } catch (_) {
      yes = false;
    }
    if (!yes) return;
    _answers = true;
    _app?.setFlag('friends_seen', true);
    notifyListeners();
  }

  /// Where [address] stands, where anything has been exchanged with them; their friend state ('' for none); and
  /// whether they are a friend.
  E2eState? of(String address) => _by[digits(address)];
  String stateOf(String address) => of(address)?.friend ?? '';
  bool isFriend(String address) => of(address)?.isFriend ?? false;

  /// The install the record for [address] names, while encryption is on with it: who that address is to the routes
  /// (a number's key, or the install a username stands for). Null where there is no such record, or it names no key.
  String? idOf(String address) {
    final s = of(address);
    return s != null && s.on ? s.id : null;
  }

  /// The address of the record that names the install [id] ([idOf] the other way): a number, or `@username`. Null
  /// where no record encryption is on with names it: a member of a group, say, is nobody's by an address an admin wrote.
  String? addressOf(String id) => _whose(id)?.address;

  /// Whether the install [id] is a friend, by the record that names it.
  bool isFriendId(String id) => _whose(id)?.isFriend ?? false;

  /// The record that names the install [id], while encryption is on with it; null for anyone else.
  E2eState? _whose(String id) {
    final key = _byId[id];
    final s = key == null ? null : _by[key];
    // The record kept for that address still names it (the two are read together; this holds them to each other).
    return s != null && s.on && (s.id == id || s.otherIds.contains(id)) ? s : null;
  }

  /// Who each install is, from [all] the records: the address ([digits]) of the record that names its id
  /// ([E2eState.id], and a friend by username's other installs). Where two name the same one (a person's number and
  /// username, both with the key of the one install; one person's two numbers on one phone; or a key someone sent from
  /// a number that isn't theirs), the record encryption is on with stands, then the one being friends has gone furthest
  /// with ([progress]), then a number's; two still alike go to the same one of them every time, the lower address. Never
  /// to nobody: a record's id seals for that key's own holder whatever address it is under, so the worst that can come
  /// of two alike is their words under the other of their numbers. Dropping them (as this did first) lost every word of
  /// someone with two SIMs while their phone was told each had arrived (found in review, 2026-11-23).
  @visibleForTesting
  static Map<String, String> whoIs(Iterable<E2eState> all) {
    int rank(E2eState s) => (s.on ? 16 : 0) + progress(s) * 2 + (s.address.startsWith('@') ? 0 : 1);
    final best = <String, E2eState>{};
    for (final s in all) {
      for (final id in {?s.id, ...s.otherIds}) {
        final had = best[id];
        if (had == null || rank(s) > rank(had) || (rank(s) == rank(had) && digits(s.address).compareTo(digits(had.address)) < 0)) best[id] = s;
      }
    }
    return {for (final e in best.entries) e.key: digits(e.value.address)};
  }

  /// How far being friends has gone with [s], encryption on with them: 3 friends, 2 asked or invited, 1 meant to ask
  /// (`want`), 0 nothing yet, or encryption off.
  @visibleForTesting
  static int progress(E2eState s) => !s.on ? 0 : switch (s.friend) { 'yes' => 3, 'asked' || 'invited' => 2, 'want' => 1, _ => 0 };

  /// Whether the record for [address] names the install [id], encryption on with it: their newest install or another.
  bool _names(String address, String id) {
    final s = of(address);
    return s != null && s.on && (s.id == id || s.otherIds.contains(id));
  }

  /// The routes' peer for whoever the record for [address] names ([idOf]), found by that id alone.
  Peer? _peerFor(String address) {
    final id = idOf(address);
    if (id == null) return null;
    final p = _port.peer(id);
    return p != null && p.id == id ? p : null;
  }

  /// Everyone who is a friend.
  List<E2eState> get friends => _by.values.where((s) => s.isFriend).toList();

  /// Whether the conversation with someone who stands at [e] should offer Add friend: both have the app, nothing
  /// has been said about being friends, and friends can be offered.
  bool offers(E2eState e) => available && e.friend.isEmpty && (e.on || e.offerable);

  // --- becoming friends -----------------------------------------------------------------------------------------------

  /// Add friend. With no keys exchanged yet this phone's goes first, by text, and the asking waits for theirs.
  Future<void> add(String address) async {
    final s = of(address);
    if (s == null || !s.on) {
      await _port.offerKeys(address);
      await _port.setFriend(address, 'want');
      await refresh();
      return;
    }
    if (s.friend == 'invited') return accept(address);
    await _ask(address, metered: true);
  }

  /// Notes [address] as asked, and asks them.
  Future<void> _ask(String address, {bool metered = false}) async {
    await _set(address, 'asked');
    await _say(address, 'ask', metered: metered);
  }

  /// Yes to someone who asked.
  Future<void> accept(String address) async {
    await _set(address, 'yes');
    await _say(address, 'yes', metered: true);
  }

  /// No to someone who asked.
  Future<void> decline(String address) async {
    await _set(address, '');
    await _say(address, 'no');
  }

  /// Stops being friends, or takes a request back. What is written to them goes as a text again.
  Future<void> remove(String address) async {
    await _set(address, '');
    await _say(address, 'end');
  }

  /// Keeps [state] as where friendship stands with [address], on the phone and here.
  Future<void> _set(String address, String state) async {
    await _port.setFriend(address, state);
    final s = of(address);
    if (s != null) _by[digits(address)] = s.withFriend(state);
    notifyListeners();
  }

  /// Says [what] about being friends to [address]: to the install its record names. Asking and answering by hand may
  /// cost a text where no other route is up ([metered]); what is said again unasked may not.
  Future<void> _say(String address, String what, {bool metered = false}) async {
    final peer = _peerFor(address);
    if (peer == null) return;
    try {
      await _port.send(peer, Envelope(kind: 'friend', body: {'do': what}), metered: metered);
    } catch (_) {}
  }

  // --- what comes -----------------------------------------------------------------------------------------------------

  /// What the routes bring: a `friend` or `text` envelope, sealed, from someone encryption is on with. Anything
  /// else is not for here.
  Future<void> _received(Received r) async {
    // A copy from another device of this account (GMFB-21).
    if (r.envelope.kind == copyKind && r.sealed && _port.isMine(r.peer)) return _mine(r.envelope);
    // What another device of this account has read ([readKind]).
    if (r.envelope.kind == readKind && r.sealed && _port.isMine(r.peer)) return _takeRead(r.envelope);
    // A new device of this account asking for what is held here, and the answer to this device's own asking (GMFB-53).
    if (r.envelope.kind == historyAsk && r.sealed && _port.isMine(r.peer)) return _answerHistory(r.envelope, r.device, r.via);
    if (r.envelope.kind == historyKind && r.sealed && _port.isMine(r.peer)) return _takeHistory(r.envelope);
    if (r.envelope.kind == historyGot && r.sealed && _port.isMine(r.peer)) return _historyHad(r.envelope, r.device);
    // A device of this account catching up on what it missed while it was away ([sinceAsk]).
    if (r.envelope.kind == sinceAsk && r.sealed && _port.isMine(r.peer)) return _sinceAsked(r.envelope, r.device, via: r.via);
    if (r.envelope.kind == sinceMore && r.sealed && _port.isMine(r.peer)) return _sinceAsked(r.envelope, r.device, via: r.via, more: true);
    if (r.envelope.kind == sinceEnd && r.sealed && _port.isMine(r.peer)) return _takeEnd(r.envelope, r.via);
    // Another of this account's devices saying it is here, in the account's own room (lib/net/own_room.dart): this
    // device's asking goes again where the relay alone kept it, now by the room as well. Sent before this device had
    // heard of any other, it went by the relay alone, into a mailbox a device on another relay never opens.
    if (r.envelope.kind == OwnRoom.helloKind && r.sealed && _port.isMine(r.peer)) {
      _askingAgain(kept: true);
      return;
    }
    if (!r.sealed) return;
    final kind = r.envelope.kind;
    // A friend typing (lib/typing.dart): shown in their chat; from anyone else, passed over without a word.
    if (kind == 'typing') {
      final who = _whose(r.peer.id);
      if (who != null) Typing.instance.heard(Typing.friendChat(who.address), r.peer.id, on: r.envelope.body['on'] == true, at: r.envelope.at);
      return;
    }
    if (kind != 'friend' && kind != 'text') return;
    // Who sent it is the install whose key sealed it ([Received.peer]'s id), and who that is to this phone is the
    // record that names that id, encryption on with it: a number's, whose key it is, or a friend by username's. Never
    // the address the routes have for them: they also reach the members of a group this phone is in (groups.dart),
    // each under whatever address the group's admin wrote, which may be a real friend's number or "@friend" (found in
    // review, 2026-11-23). Anyone no such record names is dropped, and told so ([_notAFriend]).
    var who = _whose(r.peer.id);
    if (who == null) {
      await _lookAgain();
      who = _whose(r.peer.id);
      if (who == null) {
        _notAFriend(r);
        return;
      }
    }
    switch (kind) {
      case 'friend':
        await _friend(who.address, r.envelope.body['do']);
      case 'text':
        await _text(who.address, r.envelope);
    }
  }

  /// When the records were last read again for something from an install none of them named, and that reading while it
  /// runs: once in [lookAgainAfter] at most, however many come. Any member of a group can send them, and each read is
  /// the phone's whole list of encryption records (found in review, 2026-11-23).
  DateTime? _lookedAt;
  Future<void>? _looking;
  static const lookAgainAfter = Duration(seconds: 15);

  /// Reads the records again for an install none of them names (a friend whose keys were just exchanged, before the
  /// change has been read), unless that was done a moment ago or is being done now.
  Future<void> _lookAgain() {
    final running = _looking;
    if (running != null) return running;
    final now = DateTime.now(), last = _lookedAt;
    if (last != null && now.difference(last) < lookAgainAfter) return Future.value();
    _lookedAt = now;
    return _looking = refresh().whenComplete(() => _looking = null);
  }

  /// When each install no record names was last answered `end` ([_notAFriend]).
  final Map<String, DateTime> _ended = {};

  /// Words came sealed from an install none of this phone's records names: a member of a group, or someone whose record
  /// is gone here while theirs still holds this phone a friend. The routes have already answered that they arrived, so
  /// they are answered `end` too, straight to the install that sealed them (by its id, [Received.peer]): their app stops
  /// writing to this phone as a friend's, and their words go as texts again rather than showing delivered (found in
  /// review, 2026-11-23). Only from the phone ([FriendsPort.numbers]): another device of the account doesn't hold the
  /// records for numbers, and would end a friendship that is the phone's. Only for words, never an ask or a yes (an ask
  /// from a member of a group whose key text hasn't come yet was taken back by it), and so never for an end or a no
  /// either (two phones would answer each other for ever); never to an install some record names whatever it stands at,
  /// nor anyone in the phone's list of friends by username in any state ([FriendsPort.knows]: one said yes to on a paired
  /// computer, or whose yes was lost, is only asked or asking here, and an "end" made their app hold this phone no
  /// friend); and at most every [wakeEvery] an install.
  void _notAFriend(Received r) {
    if (!_port.numbers || r.envelope.kind != 'text') return;
    final id = r.peer.id;
    if (_by.values.any((s) => s.id == id || s.otherIds.contains(id)) || _port.knows(id)) return;
    final last = _ended[id];
    if (last != null && DateTime.now().difference(last) < wakeEvery) return;
    _ended[id] = DateTime.now();
    unawaited(_port.send(r.peer, Envelope(kind: 'friend', body: {'do': 'end'})).catchError((_) => Delivery(r.envelope.id)));
  }

  /// What waits for an answer from an install the record for its address no longer names (their key changed, and the
  /// record names the new one, or waits for the person's yes to it): what was sealed for the one it went to can't be read
  /// by another, and is said to have failed now, not three days on (found in review, 2026-11-23).
  void _failForOthers() {
    var changed = false;
    for (final o in _out.values.toList()) {
      final to = o.to, s = of(o.address);
      if (to == null || s == null || s.id == null || s.id == to || s.otherIds.contains(to)) continue;
      _out.remove(o.id);
      changed = true;
      unawaited(_port.rowState(o.row, 'failed').catchError((_) {}));
    }
    if (changed) _saveOut();
  }

  Future<void> _friend(String address, Object? what) async {
    // A friend by username's "end" and "no" are Buddies' to take (its `buddy` messages say where the two stand): taken
    // here they marked a friend not one, in memory, until the records were read again, and nothing written to them went
    // meanwhile (found in review, 2026-11-23).
    if (address.startsWith('@') && (what == 'end' || what == 'no')) return;
    final mine = stateOf(address);
    switch (what) {
      case 'ask':
        if (mine == 'want' || mine == 'asked') {
          // Each asked the other: friends.
          await _set(address, 'yes');
          await _say(address, 'yes');
        } else if (mine == 'yes') {
          await _say(address, 'yes');
        } else {
          if (mine != 'invited') Sounds.instance.play(UiSound.notification);
          await _set(address, 'invited');
        }
      case 'yes':
        if (mine == 'want' || mine == 'asked' || mine == 'invited') {
          if (mine != 'invited') Sounds.instance.play(UiSound.notification);
          await _set(address, 'yes');
        } else if (mine.isEmpty) {
          // They hold this phone to have asked, and it has not (it took the request back, or was reset): theirs
          // stands as a request.
          await _set(address, 'invited');
        }
      case 'no':
        if (mine == 'want' || mine == 'asked') await _set(address, '');
      case 'end':
        if (mine.isNotEmpty) await _set(address, '');
    }
  }

  /// Words [address] wrote as a friend: kept in their conversation, once.
  Future<void> _text(String address, Envelope e) async {
    final words = e.body['t'];
    if (words is! String || words.isEmpty) return;
    // Sent again because the answer to it was lost: it is here already.
    if (_seen.contains(e.id)) return;
    _see(e.id);
    final mine = stateOf(address);
    if (mine == 'want' || mine == 'asked') {
      // They write as a friend to someone who asked them: their yes was lost on the way.
      await _set(address, 'yes');
    } else if (mine != 'yes') {
      // Not a friend here: they are told, so what they write goes as a text again. These words are still kept:
      // they came sealed from someone encryption is on with.
      await _say(address, 'end');
    }
    final kept = await _port.storeIn(address, words, e.at, id: e.id);
    // And for this account's other devices: one closed when it came, or whose copy the relay gave to another. Said to
    // be news (`n`): it has just come, so it is unread there whatever its time says. With the time it is kept at here,
    // so every device holds it at the same moment.
    unawaited(_copy(address, e.id, words, kept ?? e.at, out: false, fresh: true));
  }

  /// Words (or a card of files) written in Notes to self (lib/notes_to_self.dart): kept here as yours, and on to this
  /// account's other devices as every message with a friend by username is ([_copy]), without the internet too, where
  /// they go once it is back (the history and the catching up a device asks for). False before the friends are started.
  Future<bool> _note(String words) async {
    if (!_started) return false;
    final envelope = Envelope(kind: 'text', body: {'t': words});
    final row = await _port.storeOut(notesAddress, words, at: envelope.at, id: envelope.id);
    await _port.rowState(row, 'delivered');
    // Its copy passed back by another device is this one, kept already.
    _see(envelope.id);
    unawaited(_copy(notesAddress, envelope.id, words, envelope.at, out: true));
    return true;
  }

  // --- this account's other devices -------------------------------------------------------------------------------------

  /// What a copy of a conversation with a friend by username is sent as, to this account's other devices (GMFB-21,
  /// Matt, Windows 0.12.5: "I sent a DM on my phone and it didn't sync the chat history across my mac and PC"). Each
  /// device kept only what it sent and what reached it: the relay hands a friend's message to the devices that are
  /// connected, and one kept for them to whichever comes first, and nothing that one device sent reached the others.
  ///
  /// So every message to or from a friend by username is sent on to the account's own name, sealed with the account's
  /// key; the relay gives it to every other device of the account that is connected and keeps it for those that are
  /// not. A device that takes a copy it hasn't seen keeps it and passes it on once, so one that was closed hears of it
  /// from whichever device got the copy the relay kept. The message's own name tells copies of one message apart.
  static const copyKind = 'mine';

  /// Sends a message with [address] (to them where [out], from them otherwise) to this account's other devices. Only
  /// friends by username: a phone-number friend's messages are the phone's, and its computer shows the phone's.
  /// [passedOn] for a copy another device sent, handed on once ([_mine]).
  Future<void> _copy(String address, String id, String words, int at, {required bool out, bool fresh = false, bool passedOn = false}) async {
    if (!address.startsWith('@')) return;
    final c = _holdCopy(<String, Object?>{'a': address, 't': words, 'i': id, 'at': at, 'o': out, if (fresh) 'n': 1, if (passedOn) 'p': 1});
    if (c != null) await _sendCopy(c);
  }

  /// The copies this device has for its account's others that none of them has said it has and the relay has not said
  /// it keeps: written down before each first goes (`copies_out`, with the app's choices), and sent again until one of
  /// those is so, under the same name each time, so a device that has it keeps it once.
  ///
  /// Sent once and forgotten, a message written on the phone with the relay out of reach never showed on the computer
  /// (Matt, 2026-12-04: "a lot of messages we send on phone are lost on desktop"). Kept only until a route took it, one
  /// the relay wrote into a connection that had died without closing was lost the same way, with every route saying
  /// it had gone: a computer whose lid has just shut reads as connected for up to a minute, and so does a phone's app
  /// frozen in the background (Matt, 2026-12-07: "often times when i chat on mobile and then switch to desktop a bunch
  /// of the messages are missing").
  final List<_Copy> _copiesOut = [];

  /// The most copies kept to send again (the oldest go past it); and how long one that routes keep taking and no
  /// device answers is sent again for. A device that is there answers in seconds; one that is away asks for what it
  /// missed when it is back ([sinceAsk]).
  static const copiesMost = 300;
  static const copyGiveUpAfter = Duration(minutes: 30);

  /// The longest a copy may be, written out, to go by the hub or the direct route whole once it is sealed
  /// (HubCarrier.maxPacket, less room for the seal). Longer, it is never sent: no route would take it, and what the
  /// switchboard says then ("no route reaches them now") is what it says when the routes are down, so the copy stayed
  /// in the journal for good (found in review, 2026-12-07).
  static const copyMost = HubCarrier.maxPacket - 2048;

  /// Writes the copy [body] down to be sent; null where the message it is of is waiting already.
  _Copy? _holdCopy(Map<String, Object?> body) {
    if (_copiesOut.any((c) => c.body['i'] == body['i'])) return null;
    final e = Envelope(kind: copyKind, body: body);
    final c = _Copy(id: e.id, body: body, first: e.at);
    _copiesOut.add(c);
    if (_copiesOut.length > copiesMost) _copiesOut.removeRange(0, _copiesOut.length - copiesMost);
    _keepCopiesOut();
    return c;
  }

  void _keepCopiesOut() => _app?.keep('copies_out', _copiesOut.isEmpty ? '' : jsonEncode([for (final c in _copiesOut) c.toJson()]));

  void _loadCopiesOut() {
    try {
      final kept = jsonDecode(_app?.choice('copies_out', '') ?? '');
      if (kept is! List) return;
      for (final j in kept) {
        final c = _Copy.fromJson(j);
        if (c != null && !_copiesOut.any((x) => x.id == c.id || x.body['i'] == c.body['i'])) _copiesOut.add(c);
      }
    } catch (_) {}
  }

  /// Sends [c] to the account's other devices once more, under the name it first went with and at the time it was
  /// first made (a copy that comes long after is news to nobody, [newsFor]). False where no route took it: it waits.
  Future<bool?> _sendCopy(_Copy c, {bool again = false}) async {
    if (c.going) {
      // On its way still: where a route has come up since it went ([again]), it goes once more as soon as this send
      // is over and did not leave it kept. A route that came up while it waited (the room waiting for the rooms' relay
      // to answer) was passed over, and it waited for its next turn.
      if (again) c.again = true;
      return null;
    }
    final envelope = Envelope(id: c.id, kind: copyKind, body: c.body, at: c.first);
    if (envelope.encode().length > copyMost) {
      // Longer than any route carries (the message fitted; its copy, which says more, did not): it never will go, and
      // the other devices are handed the message, cut to fit, when they next catch up ([sinceAsk]).
      _copiesOut.remove(c);
      _keepCopiesOut();
      return null;
    }
    c.going = true;
    Delivery d;
    try {
      // One passed on goes to the devices on this relay alone: the copy it was made from is kept for the rest.
      d = await _port.sendMine(envelope, room: c.body['p'] == 1 ? null : 'kept');
    } catch (_) {
      d = Delivery(c.id);
    } finally {
      c.going = false;
    }
    // Answered while it went (the answer can come before the route says what became of it), or the app is closing.
    if (!_copiesOut.contains(c)) return null;
    if (c.again && !(d.acked || d.handed == Handed.held)) {
      c.again = false;
      if (d.sent) _sentOnce(c);
      unawaited(_sendCopy(c));
      return d.sent;
    }
    c.again = false;
    if (!d.sent) return false;
    if (d.acked || d.handed == Handed.held) {
      _copiesOut.remove(c);
    } else {
      _sentOnce(c);
    }
    _keepCopiesOut();
    _watchOut();
    return true;
  }

  /// [c] was passed on, and no device has said it has it: it may have gone into a connection that had died. Sent
  /// again when its turn comes.
  void _sentOnce(_Copy c) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (c.taken == 0) c.taken = now;
    c.tries++;
    c.next = now + resendAfter(c.tries).inMilliseconds;
  }

  bool _copying = false;

  /// Asked for while a look was going, and whether for every copy ([_sendCopies]'s all): looked again once it is over.
  /// Passed over, a route that came up while a copy was still on its way (the room waiting for the rooms' relay to
  /// answer) was the signal to send the rest, and they waited for their next turn.
  bool _copyAgain = false, _copyAgainAll = false;

  /// Where the next look through the copies starts, after one that stopped early ([_sendCopies]).
  int _copyFrom = 0;

  /// The copies waiting ([_copiesOut]) sent: those no route has taken yet, and of those taken and not answered the
  /// ones that are due ([all]: every one, as the app opens or a route comes up). Two in a row that no route takes, and
  /// the rest wait: no route is up. None is let go for being refused: a route that went down in the middle of a look
  /// refuses every copy after the last that went, and letting those go after three such looks lost copies that had
  /// never left the device (found in review, 2026-12-07). A copy too long for any route is let go by its size
  /// ([copyMost]).
  Future<void> _sendCopies({bool all = false}) async {
    if (_copiesOut.isEmpty || !_started) return;
    if (_copying) {
      _copyAgain = true;
      _copyAgainAll |= all;
      return;
    }
    _copying = true;
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final waiting = List.of(_copiesOut);
      final from = _copyFrom % waiting.length;
      _copyFrom = 0;
      var refused = 0;
      for (var i = 0; i < waiting.length; i++) {
        if (!_started) return;
        final c = waiting[(from + i) % waiting.length];
        if (!_copiesOut.contains(c)) continue;
        // Past [copyGiveUpAfter] since a route first took it, it goes once more and is then let go, whatever became
        // of it: the app may have been asleep or closed for all of that time, and a copy the room never kept was let
        // go without ever going again (found in review, 2026-12-07). One no route takes waits, as any copy does.
        final late = c.taken > 0 && now - c.taken > copyGiveUpAfter.inMilliseconds;
        if (!late && c.taken > 0 && !all && now < c.next) continue;
        final went = await _sendCopy(c, again: all);
        if (late && went == true) _copiesOut.remove(c);
        if (went == true) {
          refused = 0;
        } else if (went == false && _copiesOut.contains(c) && ++refused >= 2) {
          _copyFrom = from + i + 1;
          break;
        }
      }
      if (_started) {
        _keepCopiesOut();
        _watchOut();
      }
    } finally {
      _copying = false;
      if (_copyAgain && _started) {
        final again = _copyAgainAll;
        _copyAgain = _copyAgainAll = false;
        unawaited(_sendCopies(all: again));
      }
    }
  }

  /// A copy from another device of this account: kept with the conversation, once, and passed on once to the devices
  /// on this relay, one that was itself passed on never again.
  Future<void> _mine(Envelope e) async {
    final b = e.body;
    final address = b['a'], words = b['t'], id = b['i'], at = b['at'];
    if (address is! String || !address.startsWith('@') || words is! String || words.isEmpty || id is! String || at is! num) return;
    if (_seen.contains(id)) return;
    _see(id);
    final out = b['o'] == true;
    try {
      if (out) {
        await _port.storeOut(address, words, at: at.toInt(), id: id, state: 'sent');
      } else {
        // News where the device that had it from the friend says so (`n`) and it has only just been sent on. Passed on
        // from there, from a build that says nothing, or kept by the relay for this device until long after, it is
        // unread only where the account has not read that far ([readKind]): read on the other device meanwhile, a
        // copy that came after its mark would be unread here with nothing left to read it.
        // Nor where a mark from another device that covers it came first: a copy that went again (the room could not
        // keep it the first time) came after the mark of the device it was read on, and was put after this device's
        // mark, unread, with a notification, for a message already read (found in review, 2026-12-07).
        final news = b['n'] == 1 && (DateTime.now().millisecondsSinceEpoch - e.at).abs() <= newsFor.inMilliseconds && at.toInt() > (_marksHeard[address] ?? 0);
        await _port.storeIn(address, words, at.toInt(), fresh: news, id: id);
      }
    } catch (_) {
      // Not kept: not said to be, so the copy sent again or the next catching up keeps it.
      if (_seen.remove(id)) _app?.keep('friends_in', _seen.join(','));
      return;
    }
    if (b['p'] != 1) unawaited(_copy(address, id, words, at.toInt(), out: out, passedOn: true));
  }

  // --- what has been read, on every device of the account (Matt, 2026-12-02) ---------------------------------------------

  /// What a device tells its account's other devices when a conversation is read on it (Matt, 2026-12-02: "on some
  /// devices read messages that were sent days ago remain on the top"). Read was each device's own: a friend's
  /// message came to the phone and the computer, was read (and answered) on the phone, and stayed unread on the
  /// computer, at the top of its list, until it was opened there too.
  ///
  /// `{r: {key: read up to, …}}`: for a conversation with a friend by username its address (`@maya`), for a space
  /// `s:` and its seed; each with the time of the newest message read, as the messages are stamped. A mark only ever
  /// moves forward ([FriendsPort.keepRead]), so marks arrive in any order, any number of times, from any device, and
  /// every device ends at the same one. Sealed with the account's key as a copy is; a device that a mark moved passes
  /// it on once, so one that was closed hears of it from whichever device the relay gave it to. A device coming back
  /// is also sent every mark with its catching up ([_answerSince]). Builds from before pass it over.
  static const readKind = 'mine-read';

  /// The most marks in one envelope, and how long marks are gathered before they go: every conversation marked read
  /// at once (Mark all read) is one envelope, not one each.
  static const readMost = 400;
  static const readSettle = Duration(milliseconds: 400);

  /// Spaces' read marks, which Voice keeps (lib/voice/channels.dart): a mark that came for the space with this seed,
  /// answering whether it moved the one here; and every mark held, for a device catching up. Set as Voice starts.
  static bool Function(String seed, int at)? spaceRead;
  static Map<String, int> Function()? spaceMarks;

  final Map<String, int> _readOut = {};
  Timer? _readSoon;

  /// The conversations among [_readOut] that were read on this device, not passed on from another ([_takeRead]): what
  /// is said of them is kept for the account's devices that are away or on another relay, as a copy is.
  final Set<String> _readFresh = {};

  /// Marks a route took and no device has said it has, by the name of the envelope they went in: said again after a
  /// while ([_resendOwn]), as a copy is, since the relay may have written them into a connection that had died. Read
  /// on the phone and lost so, a conversation stayed unread on the computer, at the top of its list.
  final Map<String, ({Map<String, int> marks, int at, bool fresh})> _readUnsure = {};

  /// How many times running marks have gone and no device has said it has them: past [readTriesMost] they are sent
  /// and no longer watched, until a device answers again (every mark goes with a catching up besides, [_answerSince]).
  int _readTries = 0;
  static const readTriesMost = 5;

  /// The conversation [key] (a friend's address, or `s:` and a space's seed) has been read on this device up to [at]:
  /// this account's other devices are told, a moment from now, with whatever else is read meanwhile. [passedOn] where
  /// it is another device's reading, said on once.
  void noteRead(String key, int at, {bool passedOn = false}) {
    if (at <= 0 || !(key.startsWith('@') || key.startsWith('s:'))) return;
    if ((_readOut[key] ?? 0) >= at) return;
    _readOut[key] = at;
    if (!passedOn) _readFresh.add(key);
    _keepReadOut();
    if (!_started) return;
    _readSoon?.cancel();
    _readSoon = Timer(readSettle, () => unawaited(_sendRead()));
  }

  /// The marks not yet told are kept with the app's choices: read with no route (on a train, in a lift) and the app
  /// closed before one came back, a conversation stayed unread on every other device until it was read again there.
  /// Those sent and not yet answered are kept with them.
  void _keepReadOut() {
    final all = Map<String, int>.of(_readOut);
    for (final u in _readUnsure.values) {
      for (final m in u.marks.entries) {
        if ((all[m.key] ?? 0) < m.value) all[m.key] = m.value;
      }
    }
    _app?.keep('read_out', all.isEmpty ? '' : jsonEncode(all));
  }

  /// What was read and never told before the app last closed, with whatever was noted before this started. Said as
  /// this device's own reading ([_readFresh]): which of them were is not kept, and one said so twice does no harm.
  void _loadReadOut() {
    try {
      final kept = jsonDecode(_app?.choice('read_out', '') ?? '');
      if (kept is! Map) return;
      for (final m in kept.entries.take(readMost)) {
        final key = m.key, at = m.value;
        if (key is! String || at is! num) continue;
        if (at > (_readOut[key] ?? 0)) _readOut[key] = at.toInt();
        _readFresh.add(key);
      }
    } catch (_) {}
  }

  /// Sends the marks gathered ([noteRead]) to this account's other devices; what no route took waits for the next.
  Future<void> _sendRead() async {
    _readSoon?.cancel();
    _readSoon = null;
    if (_readOut.isEmpty) return;
    final going = Map<String, int>.of(_readOut);
    final fresh = going.keys.any(_readFresh.contains);
    final wasFresh = Set<String>.of(_readFresh);
    _readOut.clear();
    _readFresh.clear();
    if (!await _sendMarks(going, room: fresh ? 'kept' : null, watched: true)) {
      // Kept for the next mark, or the routes changing ([_changed]); never over a newer one noted meanwhile.
      for (final e in going.entries) {
        if ((_readOut[e.key] ?? 0) < e.value) _readOut[e.key] = e.value;
      }
      _readFresh.addAll(wasFresh.where(_readOut.containsKey));
    }
    // Only now is what went forgotten: closed while it was going, the app says it again the next time.
    if (_started) {
      _keepReadOut();
      _watchOut();
    }
  }

  /// [marks] to this account's other devices, [readMost] an envelope; false where any was not taken. [room] as
  /// [FriendsPort.sendMine]'s. [watched]: what a route took and no device answered is said again later
  /// ([_readUnsure]).
  Future<bool> _sendMarks(Map<String, int> marks, {String? room, bool relay = true, bool watched = false}) async {
    final entries = marks.entries.toList();
    for (var i = 0; i < entries.length; i += readMost) {
      final some = Map<String, int>.fromEntries(entries.skip(i).take(readMost));
      try {
        final e = Envelope(kind: readKind, body: {'r': some});
        final d = await _port.sendMine(e, room: room, relay: relay);
        if (!d.sent) return false;
        if (d.acked || d.handed == Handed.held) {
          _readTries = 0;
        } else if (watched && _started && _readTries < readTriesMost) {
          _readUnsure[e.id] = (marks: some, at: DateTime.now().millisecondsSinceEpoch, fresh: room == 'kept');
        }
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  /// Marks sent and not answered for long enough ([_readUnsure]; [all]: however long) are put back to be said again,
  /// with whatever was read since.
  void _readAgain({bool all = false}) {
    if (_readUnsure.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final due = [for (final u in _readUnsure.entries) if (all || now - u.value.at >= resendAfter(_readTries + 1).inMilliseconds) u.key];
    if (due.isEmpty) return;
    _readTries++;
    for (final id in due) {
      final u = _readUnsure.remove(id)!;
      for (final m in u.marks.entries) {
        if ((_readOut[m.key] ?? 0) < m.value) _readOut[m.key] = m.value;
        if (u.fresh) _readFresh.add(m.key);
      }
    }
    unawaited(_sendRead());
  }

  /// Marks from another device of this account: each moves the mark here forward where it is ahead, and one that did
  /// is passed on once.
  Future<void> _takeRead(Envelope e) async {
    final marks = e.body['r'];
    if (marks is! Map) return;
    var taken = 0;
    for (final m in marks.entries) {
      if (++taken > readMost) break;
      final key = m.key, at = m.value;
      // Never later than now (with a little room for clocks that differ): a mark far ahead would read everything
      // that is said until then.
      if (key is! String || at is! num || at <= 0 || at > DateTime.now().millisecondsSinceEpoch + readAhead.inMilliseconds) continue;
      var moved = false;
      try {
        if (key.startsWith('@')) {
          moved = await _port.keepRead(key, at.toInt());
        } else if (key.startsWith('s:')) {
          moved = spaceRead?.call(key.substring(2), at.toInt()) ?? false;
        }
      } catch (_) {}
      if (moved) noteRead(key, at.toInt(), passedOn: true);
      if (key.startsWith('@')) _marksHeard[key] = max(_marksHeard[key] ?? 0, at.toInt());
    }
  }

  /// How far the account's other devices said each conversation with a friend by username was read, this run: a copy
  /// of a message that comes after a mark that covers it is no news ([_mine]).
  final Map<String, int> _marksHeard = {};

  /// How far ahead of this device's clock a mark from another device may be and still be taken. A mark is the time a
  /// friend's device stamped their message with, and a friend's clock may be hours out (a wrong time zone): dropped
  /// for that, their conversation was never read on any device but the one it was read on. Past this it is no clock.
  static const readAhead = Duration(days: 2);

  /// How long after it was sent on a first-hand copy ([copyKind], `n`) is still news ([_mine]).
  static const newsFor = Duration(minutes: 10);

  /// Every mark held here, the newest first and [readMost] at most: for a device of the account catching up.
  Future<Map<String, int>> _allMarks() async {
    final all = <String, int>{};
    try {
      for (final m in (await _port.readMarks() ?? const <String, int>{}).entries) {
        if (m.value > 0) all[m.key] = m.value;
      }
    } catch (_) {}
    try {
      for (final m in (spaceMarks?.call() ?? const <String, int>{}).entries) {
        if (m.value > 0) all['s:${m.key}'] = m.value;
      }
    } catch (_) {}
    final newest = all.entries.toList()..sort((x, y) => y.value.compareTo(x.value));
    return Map.fromEntries(newest.take(readMost));
  }

  // --- a new device's history (GMFB-53) -----------------------------------------------------------------------------------

  /// What a device asks its account's other devices for until one answers: the conversations with friends by username
  /// they hold (@kevin, GMFB-53: "Upon logging in on web, none of my messages appear in the sidebar and only my circles
  /// appear"). The account's backup carries friends and circles, never conversations, and the copies ([copyKind])
  /// carry only what is said from then on, so a device signed in on (a browser, an iPhone, a computer of its own) had its
  /// friends and an empty list. `{n, d, dn}`: this device's asking, its number on the account's list and its name.
  /// Sealed with the account's key as a copy is, by the relay, which keeps it for the devices that are away. Builds
  /// from before pass all four kinds over.
  static const historyAsk = 'mine-ask';

  /// The answer, for the device whose asking was `n` alone: `{n, a, r: [[words, when, 1 where ours], …]}`, a
  /// conversation (or part of one) each, then `{n, e, c, d}` to say it is all: `e` 1, or 2 where it was cut at
  /// [historyParts] (older conversations stay on the other device), `c` how many parts went, `d` the answering device's
  /// number. Sent even where there is nothing (`c` 0), which ends nothing by itself. Kept there once each
  /// ([FriendsPort.keepHistory]) and never passed on.
  static const historyKind = 'mine-past';

  /// The asker saying it has had an answer's end: `{n, d}`. Taken only from the device it answered, for that asking
  /// ([_historyHad]); the answering device then never answers that device again.
  static const historyGot = 'mine-got';

  /// The most messages of one conversation a device hands over or takes; the most words in one part, counted as the
  /// JSON that goes (a packet on the hub or the direct route is at most 60 KB sealed, HubCarrier.maxPacket, with the
  /// envelope, its sealing and forward secrecy's room besides); the most parts in one answer (the account's mailbox
  /// on the relay holds 200 packets and 1 MB for a device that is away, which the copies need too); and the most
  /// parts one asking takes in.
  static const historyMost = 300;
  static const historyBytes = 40 * 1024;
  static const historyParts = 12;
  static const historyTaken = 120;

  /// The pause between one part and the next, so an answer doesn't fill the relay's mailbox for an away asker at once.
  @visibleForTesting
  static Duration historyPace = const Duration(milliseconds: 150);

  /// Asked already this run ([_askHistory]); askings being answered now; what each asking has taken in, by address.
  bool _historyAsked = false;
  final Set<String> _answering = {};
  final Map<String, int> _takenRows = {};
  int _takenParts = 0;

  /// This device's asking: made once, kept with the choices so an answer kept on the relay while it was closed is
  /// still taken. Let go at sign-out (lib/account/account.dart forget), with the rest of `history_…`.
  String? _nonce;
  String get _myAsking {
    final app = _app;
    // Without the choices (a test): one for this run.
    if (app == null) return _nonce ??= _newNonce();
    final kept = app.choice('history_n', '');
    return kept.isNotEmpty ? kept : _newNonce();
  }

  String _newNonce() {
    final n = base64Url.encode(List<int>.generate(12, (_) => _rand.nextInt(256)));
    _app?.set('history_n', n);
    return n;
  }

  static final _rand = Random.secure();

  /// How long after the last asking the next is due, after [tries] askings with no answer: half a minute, doubling,
  /// twelve hours at most. Asked at each start that is due, until an answer's end comes.
  static Duration historyBackoff(int tries) => Duration(seconds: 30 * (1 << tries.clamp(0, 11))) > const Duration(hours: 12) ? const Duration(hours: 12) : Duration(seconds: 30 * (1 << tries.clamp(0, 11)));

  /// Asks this account's other devices for the conversations they hold, where no answer has ended yet and it is due.
  Future<void> _askHistory() async {
    if (_historyAsked || !_started || !_port.internet) return;
    if (_app?.flag('history_done', fallback: false) ?? false) return;
    final me = _port.thisDevice;
    if (me == null) return;
    final tries = int.tryParse(_app?.choice('history_tries', '') ?? '') ?? 0;
    final last = int.tryParse(_app?.choice('history_last', '') ?? '') ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (last > 0 && now - last < historyBackoff(tries - 1).inMilliseconds) return;
    _historyAsked = true;
    try {
      // By the hub alone, which says which device sent it ([historyAsk]); the direct route can't.
      final d = await _port.sendMine(Envelope(kind: historyAsk, body: {'n': _myAsking, 'd': me.device}), hubOnly: true, room: 'kept');
      if (d.sent) {
        _app?.set('history_tries', '${tries + 1}');
        _app?.set('history_last', '$now');
        return;
      }
    } catch (_) {}
    // Nothing took it (no account here yet, the relay not up): asked again as the routes change.
    _historyAsked = false;
  }

  /// What this device answered each device of the account (by its number on the list): `{n, h, at, got}`, the asking
  /// it answered, that device's name on the hub (which the hub vouched for), when, and whether it said it had it all.
  /// Kept with the choices, so "once per device" holds across a restart.
  Map<String, Map<String, Object?>> get _answered {
    try {
      return {
        for (final e in (jsonDecode(_app?.choice('history_answered', '{}') ?? '{}') as Map).entries)
          if (e.value is Map) '${e.key}': (e.value as Map).cast<String, Object?>(),
      };
    } catch (_) {
      return {};
    }
  }

  void _setAnswered(String device, Map<String, Object?> value) {
    final m = _answered..[device] = value;
    _app?.set('history_answered', jsonEncode(m));
  }

  /// Another device of this account asked: what is held here, for it alone (the review of GMFB-53, B1). The device it
  /// names (`d`, its number on the account's list) must be the one the hub says sent the asking ([Received.device]:
  /// its name on the hub, relay/lib/hub.dart toPeerFromDevice), as the account's list holds the two together
  /// (`acct-hello` with both, [FriendsPort.vouch]); so nobody holding the account's key, a removed device or one that
  /// saw the list can name a listed device and be answered in its place. Answered once per device (again after a day
  /// only where it never said it had the answer, [historyGot]), and said where the person sees their devices, under the
  /// name the list gives it ([historyNote]).
  Future<void> _answerHistory(Envelope e, String? from, [String? via]) async {
    final b = e.body;
    final n = b['n'], device = b['d'];
    final me = _port.thisDevice;
    if (from == null || from.isEmpty || n is! String || n.isEmpty || n == _myAsking || device is! String || device.isEmpty || me == null || device == me.device) return;
    final had = _answered[device];
    if (had?['got'] == true) return;
    final at = had?['at'];
    if (at is num && DateTime.now().millisecondsSinceEpoch - at.toInt() < const Duration(days: 1).inMilliseconds) return;
    if (!_answering.add(device)) return;
    try {
      final name = await _port.vouch(device, from);
      if (name == null) return;
      List<Held> held;
      try {
        held = await _port.history();
      } catch (_) {
        return;
      }
      // The newest conversations first: an answer cut at [historyParts] has what was said last.
      held.sort((x, y) => (y.rows.isEmpty ? 0 : y.rows.last.at).compareTo(x.rows.isEmpty ? 0 : x.rows.last.at));
      // What has been read here goes with it ([readKind]): each part says its conversation's mark, so what was never
      // read is unread on the new device too.
      final marks = await _marksHere();
      final parts = <Map<String, Object?>>[];
      for (final c in held) {
        final skip = c.rows.length > historyMost ? c.rows.length - historyMost : 0;
        var part = <List<Object>>[];
        var size = 0;
        for (var i = skip; i < c.rows.length; i++) {
          final row = _rowFitting(c.rows[i], i < c.ids.length ? c.ids[i] : null);
          final bytes = utf8.encode(jsonEncode(row)).length + 1;
          if (size + bytes > historyBytes - 512 && part.isNotEmpty) {
            parts.add({'n': n, 'a': c.address, 'r': part, ..._markOf(marks, c.address)});
            part = [];
            size = 0;
          }
          part.add(row);
          size += bytes;
        }
        if (part.isNotEmpty) parts.add({'n': n, 'a': c.address, 'r': part, ..._markOf(marks, c.address)});
      }
      final going = parts.take(historyParts).toList();
      final end = {'n': n, 'e': parts.length > historyParts ? 2 : 1, 'c': going.length, 'd': me.device};
      // Back the way the asking came; by the room, kept as a copy is: it is answered once, and may be away by now.
      final back = _backBy(via, room: 'kept');
      for (final body in [...going, end]) {
        if (await _sendPart(body, room: back.room, relay: back.relay) == 0) return;
        if (historyPace > Duration.zero) await Future<void>.delayed(historyPace);
      }
      _setAnswered(device, {'n': n, 'h': from, 'at': DateTime.now().millisecondsSinceEpoch});
      if (going.isNotEmpty) {
        historyNote = 'History sent to ${name.trim().isEmpty ? 'a device' : name.trim()} on ${DateTime.now().toIso8601String().substring(0, 10)}';
        _app?.set('history_note', historyNote!);
      }
    } finally {
      _answering.remove(device);
    }
  }

  /// A message too long for a part of its own, cut on a letter's edge (never in the middle of one written as two code
  /// units) and said to be cut, where it is shown (the review of GMFB-53, D1).
  static const cutNote = '… (cut: the whole message is on your other device)';
  static List<Object> _rowFitting(PastRow r, [String? id]) {
    // With the message's own name where it has one, which a build from before passes over: kept under it, a message a
    // copy brought too is kept once, whatever time each device holds it at.
    List<Object> rowOf(String t) => <Object>[t, r.at, r.o ? 1 : 0, if (id != null && id.isNotEmpty) id];
    int sizeOf(List<Object> row) => utf8.encode(jsonEncode(row)).length + 1;
    var row = rowOf(r.t);
    if (sizeOf(row) <= historyBytes - 512) return row;
    var runes = r.t.runes.toList();
    while (runes.isNotEmpty) {
      runes = runes.sublist(0, runes.length * 3 ~/ 4);
      row = rowOf(String.fromCharCodes(runes) + cutNote);
      if (sizeOf(row) <= historyBytes - 512) return row;
    }
    return rowOf(cutNote);
  }

  /// One part sent, tried three times a moment apart: 0 where none went (too big, the mailbox full, no route), 2 where
  /// the asking device said it has it or the relay keeps it for that device, 1 where a route took it and no more is
  /// known (it may have gone into a connection that had died). [room] as [FriendsPort.sendMine]'s.
  Future<int> _sendPart(Map<String, Object?> body, {String? room, bool relay = true, String kind = historyKind}) async {
    for (var tries = 0; tries < 3; tries++) {
      try {
        final d = await _port.sendMine(Envelope(kind: kind, body: body), room: room, relay: relay);
        if (d.sent) return d.acked || d.handed == Handed.held ? 2 : 1;
      } catch (_) {}
      await Future<void>.delayed(Duration(milliseconds: 300 * (tries + 1)));
    }
    return 0;
  }

  /// What the store answers of the conversations it holds (`netHistory`, lib/sms.dart: `{a: address, r: [[words, when,
  /// 1 where ours, the message's own name or '', when this device kept it], …]}` each), as [FriendsPort.history]
  /// gives it. A message kept by a build from before has no name, and is taken to have been kept when it was written.
  static List<Held> heldIn(Iterable<Map> answer) {
    final all = <Held>[];
    for (final c in answer) {
      final address = c['a'];
      if (address is! String) continue;
      final rows = <PastRow>[];
      final ids = <String?>[];
      final kept = <int>[];
      for (final r in (c['r'] as List? ?? const [])) {
        if (r is! List || r.length < 3 || r[0] is! String || r[1] is! num) continue;
        final at = (r[1] as num).toInt();
        rows.add((t: r[0] as String, at: at, o: r[2] == 1));
        ids.add(r.length > 3 && r[3] is String && (r[3] as String).isNotEmpty ? r[3] as String : null);
        kept.add(r.length > 4 && r[4] is num && (r[4] as num) > 0 ? (r[4] as num).toInt() : at);
      }
      all.add((address: address, rows: rows, ids: ids, kept: kept));
    }
    return all;
  }

  /// Messages another device held, as the store takes them (`netHistoryKeep`): `[words, when, 1 where ours]` each,
  /// with the message's own name after where [ids] has one for it.
  static List<List<Object>> rowsOf(List<PastRow> rows, List<String?>? ids) => [
        for (var i = 0; i < rows.length; i++) [rows[i].t, rows[i].at, rows[i].o ? 1 : 0, if (ids != null && i < ids.length && ids[i] != null) ids[i]!],
      ];

  /// The messages in a part of an answer, as [FriendsPort.keepHistory] takes them: [most] at most, each with its own
  /// name where the part says one.
  static ({List<PastRow> rows, List<String?> ids}) _rowsIn(List rows, int most) {
    final past = <PastRow>[];
    final ids = <String?>[];
    for (final r in rows.take(most)) {
      if (r is! List || r.length < 3 || r[0] is! String || (r[0] as String).isEmpty || r[1] is! num) continue;
      past.add((t: r[0] as String, at: (r[1] as num).toInt(), o: r[2] == 1));
      ids.add(r.length > 3 && r[3] is String && (r[3] as String).isNotEmpty ? r[3] as String : null);
    }
    return (rows: past, ids: ids);
  }

  /// The last answer this device gave another of the account: "History sent to Maya's iPhone on 2026-11-23", for
  /// Settings › Devices (lib/ui/account_screens.dart), so a handover the person didn't make is seen.
  String? historyNote;

  /// What another device held, answering this device's asking: kept in the conversations, once each, within the bounds
  /// one asking may take in. Its end said back; and the asking ends once an answer that carried something has ended
  /// (`c` above 0), or every other device on the account's list has answered with nothing. An answer with nothing (a
  /// fresh browser that had the asking first) ends nothing by itself (the review of GMFB-53, C1). One cut at
  /// [historyParts] says so over the conversations (`history_partial`).
  Future<void> _takeHistory(Envelope e) async {
    final b = e.body;
    final asking = _askingOf(b['n']);
    if (asking != null) return _takeSince(asking, b);
    if (b['n'] != _myAsking) return;
    final end = b['e'];
    if (end == 1 || end == 2) {
      final count = b['c'];
      final carried = (count is num && count > 0) || (count == null && _takenParts > 0);
      final me = _port.thisDevice;
      if (me != null) unawaited(_port.sendMine(Envelope(kind: historyGot, body: {'n': _myAsking, 'd': me.device}), hubOnly: true, room: 'kept').then((_) {}, onError: (_) {}));
      if (end == 2) _app?.setFlag('history_partial', true);
      if (carried) {
        _app?.setFlag('history_done', true);
        return;
      }
      // Nothing in it: noted by who said it, and the asking goes on, unless every other listed device has said so.
      final who = b['d'];
      if (who is String && who.isNotEmpty) {
        final empty = {...(_app?.choice('history_empty', '') ?? '').split(',').where((x) => x.isNotEmpty), who};
        _app?.set('history_empty', empty.join(','));
        try {
          final listed = await _port.listedDevices();
          if (listed != null && me != null && listed.where((d) => d != me.device).every(empty.contains)) _app?.setFlag('history_done', true);
        } catch (_) {}
      }
      return;
    }
    final address = b['a'], rows = b['r'];
    if (address is! String || !address.startsWith('@') || rows is! List) return;
    if (++_takenParts > historyTaken) return;
    final room = historyMost - (_takenRows[address] ?? 0);
    if (room <= 0) return;
    final past = _rowsIn(rows, room);
    if (past.rows.isEmpty) return;
    _takenRows[address] = (_takenRows[address] ?? 0) + past.rows.length;
    try {
      await _port.keepHistory(address, past.rows, readAt: _readAtOf(b), ids: past.ids);
    } catch (_) {}
  }

  // --- catching up on what was missed (Matt, 2026-11-25) -----------------------------------------------------------------

  /// What a device asks its account's other devices each time it comes back: what they have kept of the conversations
  /// with friends since it was last in step with each (Matt, 2026-11-25: "messages are still not kept in sync across
  /// all devices, all my devices have different sidebars"). The copies ([copyKind]) reach the devices that are there as
  /// a message goes, and the relay keeps one for those that are not only while none of the account's devices is
  /// connected at all: with a phone that is always connected, a computer that was closed never heard of anything said
  /// meanwhile, and [historyAsk] is answered once in a device's life.
  ///
  /// `{n, d, s, v, s0, by, g}`: this asking, this device's number on the account's list, and from when. A device that
  /// answers says how far its answer goes by its own clock (`t`, below), and the next asking says that back to it (`by`,
  /// by answering device): no two devices' clocks have to agree, and a message that reached the answering device late,
  /// however long ago it was written, is among what it has kept since. A device that has never answered this one goes
  /// back to `s0`, thirty days; `s` is for a build from before, which answers by when a message was written. `g` asks
  /// from the start again whatever was answered a moment ago ([catchUpAgain]).
  ///
  /// Answered as [historyKind] is, in parts under `n` (each with the answering device `d` and the round `k`), then an
  /// end ([sinceEnd]). Nothing is taken to be had until an end says so and every part it counts has come: an asking
  /// nobody answered, or whose answer was lost on the way, moves nothing, and the next asks from the same place (Matt,
  /// 2026-12-07: "often times when i chat on mobile and then switch to desktop a bunch of the messages are missing").
  /// A build from before sends parts and no end.
  static const sinceAsk = 'mine-since';

  /// The end of a round of an answer to [sinceAsk]: `{n, e, c, d, t, k, u}`, `e` 1 where that is all, `c` how many
  /// parts the round had, `d` the answering device, `t` the time for the next asking to say back to it, `k` the round.
  /// An answer longer than [historyParts] parts ends `e` 2 with `u`: everything kept at or after `u` has gone, and the
  /// asking device asks for the rest ([sinceMore]) until it has it all, the newest first. Sent where there was nothing
  /// to send, too: the asking device is in step. A build from before passes it over.
  static const sinceEnd = 'mine-end';

  /// The rest of an answer that was cut: [sinceAsk]'s `n`, `d`, `s`, `s0` and `by`, with `to` the device it is for
  /// alone, `k` the round, and `u`: what that device kept before then. A build from before passes it over.
  static const sinceMore = 'mine-more';

  /// How far back a device's first catching up goes, how often it asks at most, how much earlier than its last
  /// catching up it asks from (clocks differ a little, and an answer takes a moment), and how soon one device is
  /// answered again.
  static const sinceBack = Duration(days: 30);
  static Duration sinceEvery = const Duration(minutes: 10);
  static const sinceMargin = Duration(minutes: 2);
  @visibleForTesting
  static Duration sinceAnswerEvery = const Duration(minutes: 2);

  /// How long an asking the relay is keeping for the account's other devices stands before this device asks again
  /// (none of them has been there to take it: asked again, another would only lie beside it); how many of this device's
  /// askings may still be answered, and for how long (the relay keeps one a month); the most rounds one is carried on
  /// for; and the most parts, and messages of one conversation, one takes in.
  static const sinceKeptFor = Duration(hours: 6);
  static const sinceOpen = 6;
  static const sinceOpenFor = Duration(days: 35);
  static const sinceRounds = 40;
  static const sinceTaken = sinceRounds * roundParts * 2;
  static const sinceRows = historyMost * sinceRounds * historyParts;

  /// What one round of an answer to a catching up carries at most: as many messages, and as many bytes, as
  /// [historyParts] full parts, in as many parts as the conversations they are in need, up to [roundParts]. A round
  /// ended at its thirteenth conversation: with many conversations going, each round carried a dozen messages, and
  /// forty rounds a few hundred of a month's (found in review, 2026-12-07).
  static const roundRows = historyParts * historyMost;
  static const roundBytes = historyParts * historyBytes;
  static const roundParts = 64;

  /// How long after its last part an answer from a build that says no end is taken to be whole; how long the parts an
  /// end counts may still be on their way; how long after another device took an asking this one asks again where
  /// nothing came of it; and how long after an answer that came short.
  @visibleForTesting
  static Duration sinceQuiet = const Duration(seconds: 60);
  static const sinceGrace = Duration(seconds: 3);
  static const sinceNoEnd = Duration(seconds: 150);
  static const sinceShortAfter = Duration(seconds: 125);

  /// How many times an asking a route took and no device answered is sent again, and how long a device stays vouched
  /// for ([_vouched]).
  static const askTriesMost = 4;
  static const vouchFor = Duration(minutes: 10);

  /// How long an asking waits for others to come before it is answered, counted from the last that came, and how long
  /// at most from the first ([_sinceRun]).
  @visibleForTesting
  static Duration sinceSettle = const Duration(milliseconds: 500);
  static const sinceSettleMost = Duration(seconds: 3);

  /// This device's askings that an answer may still come for, the oldest first (`since_asks`, with the app's choices:
  /// an answer the relay kept while the app was closed, or to an asking made before it was opened again, is taken all
  /// the same). This run's own is [_catchUp], made at [_catchUpAt].
  final List<_Asking> _askings = [];
  _Asking? _catchUp;
  int _catchUpAt = 0;
  bool _asking = false;

  /// Asked for from the start again ([catchUpAgain]) and not yet asked.
  bool _fromStart = false;

  /// How many times this run has asked again because nothing came of an asking, and because an answer came short.
  int _sinceRetried = 0;
  int _sinceShorts = 0;

  /// The relay this device was on when the routes last changed.
  String _relayWas = '';

  /// Whether the routes have been down since this device last asked, and the asking put off for it ([_askSince]).
  bool _wasAway = false;
  Timer? _sinceLater;

  void _loadSince() {
    for (final a in _askings) {
      a.quiet?.cancel();
    }
    _askings.clear();
    try {
      final kept = jsonDecode(_app?.choice('since_asks', '') ?? '');
      final now = DateTime.now().millisecondsSinceEpoch;
      if (kept is List) {
        for (final j in kept) {
          final a = _Asking.fromJson(j);
          if (a != null && now - a.at < sinceOpenFor.inMilliseconds && !_askings.any((x) => x.n == a.n)) _askings.add(a);
        }
      }
    } catch (_) {}
    _sinceDone
      ..clear()
      ..addAll((_app?.choice('since_done', '') ?? '').split(',').where((x) => x.isNotEmpty));
    if (_app?.choice('since_again', '') == '1') _fromStart = true;
  }

  void _keepAskings() => _app?.keep('since_asks', _askings.isEmpty ? '' : jsonEncode([for (final a in _askings) a.toJson()]));

  _Asking? _askingOf(Object? n) {
    if (n is! String) return null;
    for (final a in _askings) {
      if (a.n == n) return a;
    }
    return null;
  }

  /// What each device of the account that has answered said its answer went up to, by its own clock (`since_by`): said
  /// back to it in the next asking.
  Map<String, int> _sinceBy() {
    try {
      final kept = jsonDecode(_app?.choice('since_by', '') ?? '');
      if (kept is Map) return {for (final e in kept.entries) if (e.value is num && (e.value as num) > 0) '${e.key}': (e.value as num).toInt()};
    } catch (_) {}
    return {};
  }

  /// Where an asking stands, each further than the last: `sent` a route took it and no more is known, `kept` the
  /// relay keeps it for the account's other devices, `got` one of them has it, `end` one has answered it whole.
  static const _states = ['sent', 'kept', 'got', 'end'];

  /// Moves [a] on to [state] where that is further than it stands; whether it moved.
  bool _raise(_Asking a, String state) {
    if (_states.indexOf(state) <= _states.indexOf(a.state)) return false;
    a.state = state;
    return true;
  }

  /// Catches up from the start again, now: friends were just taken in from the account's kept copy
  /// (lib/account/account.dart takeIn), and what they said was passed over while they were nobody here. Asked before
  /// the friends are started, or with no route up, it is what the next asking does.
  void catchUpAgain() {
    _againLater();
    if (!_started) return;
    unawaited(_askSince(force: true));
  }

  /// This device has just become one of an account's: a computer its phone handed the key the account's devices seal
  /// copies to each other with (lib/desktop/main.dart). It asks for what the others hold and for what it missed, as it
  /// would have as it started had it been one then.
  void nowOfAccount() {
    _againLater();
    if (!_started) return;
    unawaited(_askHistory());
    unawaited(_askSince(force: true));
  }

  /// Asks from the start again at the next asking, and is kept so (`since_again`): asked for with no route up and the
  /// app closed before one came, the next run asked from where it was, and what was passed over stayed so (found in
  /// review, 2026-12-07).
  void _againLater() {
    _fromStart = true;
    _app?.keep('since_again', '1');
  }

  /// [a] to this account's other devices, under the name it first went with. By the hub, which says which device sent
  /// it (as [historyAsk] is; the direct route can't), and kept for the devices that are away or on another relay.
  Future<Delivery> _sendAsking(_Asking a, String device) => _port.sendMine(
        Envelope(id: a.e, kind: sinceAsk, at: a.at, body: {'n': a.n, 'd': device, 's': a.s, 'v': 2, 's0': a.at - sinceBack.inMilliseconds, if (a.by.isNotEmpty) 'by': a.by, if (a.again) 'g': 1, if (a.turn) 'b': 1}),
        hubOnly: true,
        room: 'kept',
      );

  /// Asks this account's other devices for what they have kept since this device was last in step with each, where
  /// an asking is due ([force]: now, whenever the last was).
  Future<void> _askSince({bool force = false, bool inTurn = false}) async {
    if (!_started || !_port.internet || _asking) return;
    final me = _port.thisDevice;
    if (me == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && !_fromStart && now - _catchUpAt < sinceEvery.inMilliseconds) {
      // Too soon after the last asking. Where the routes have been down since, it is put off and not passed over:
      // what was said or read on another device meanwhile was handed only to the devices connected then, and a
      // computer that slept for five minutes and then stayed open for days never asked again (Matt, 2026-12-02: "on
      // some devices read messages that were sent days ago remain on the top").
      if (_wasAway) {
        _sinceLater ??= Timer(Duration(milliseconds: sinceEvery.inMilliseconds - (now - _catchUpAt) + 1), () {
          _sinceLater = null;
          unawaited(_askSince());
        });
      }
      return;
    }
    // This run's asking is still with the relay, which keeps it for the others: none has been there to take it, and
    // this device has not been away from the relay since. It is answered when one comes.
    final cur = _catchUp;
    if (!force && !_fromStart && !_wasAway && cur != null && cur.state == 'kept' && cur.relay == _port.relay && now - cur.at < sinceKeptFor.inMilliseconds) return;
    final again = _fromStart;
    if (again) {
      _app?.keep('since_last', '');
      _app?.keep('since_by', '');
      // An answer to an asking made before this one, ending after it, moves nothing ([_sinceWhole]).
      _app?.keep('since_reset', '$now');
    }
    final last = int.tryParse(_app?.choice('since_last', '') ?? '') ?? 0;
    final floor = now - sinceBack.inMilliseconds;
    final a = _Asking(
      n: base64Url.encode(List<int>.generate(12, (_) => _rand.nextInt(256))),
      e: Envelope(kind: sinceAsk).id,
      at: now,
      s: last > 0 ? max(last - sinceMargin.inMilliseconds, floor) : floor,
      by: _sinceBy(),
      again: again,
      turn: inTurn,
      relay: _port.relay,
    );
    _catchUpAt = now;
    _asking = true;
    // Open before it goes: an answer can come before the route says what became of the asking.
    _askings.add(a);
    Delivery d;
    try {
      d = await _sendAsking(a, me.device);
    } catch (_) {
      d = Delivery(a.e);
    } finally {
      _asking = false;
    }
    if (!_started) return;
    if (!d.sent) {
      // Nothing took it: asked again as the routes change.
      _askings.remove(a);
      _catchUpAt = 0;
      return;
    }
    _raise(a, d.acked ? 'got' : d.handed == Handed.held ? 'kept' : 'sent');
    a.next = DateTime.now().millisecondsSinceEpoch + resendAfter(a.tries).inMilliseconds;
    _catchUp = a;
    _wasAway = false;
    _sinceLater?.cancel();
    _sinceLater = null;
    while (_askings.length > sinceOpen) {
      _askings.removeAt(0).quiet?.cancel();
    }
    _keepAskings();
    _watchOut();
    if (again) {
      _fromStart = false;
      _app?.keep('since_again', '');
    } else if (_fromStart) {
      // Asked for from the start while this one was going.
      unawaited(_askSince(force: true));
    }
  }

  /// Looked at with what waits for a friend's answer ([_watchOut]): what this device sent its account's own devices
  /// and none has said it has. The copies and the read marks go again; this run's asking goes again, the same one,
  /// where a route took it and no device has said it has it (the relay may have written it into a connection that had
  /// died); and where a device has had it for [sinceNoEnd] and nothing came of it (its answer was lost, or it is a build
  /// from before with nothing to say), this device asks once more.
  /// [all]: whatever its time, as the routes change (the copies go from [_changed] itself then).
  void _resendOwn({bool all = false}) {
    if (!_started || !_port.internet) return;
    if (!all && _copiesOut.any((c) => c.taken > 0)) unawaited(_sendCopies());
    _readAgain(all: all);
    final a = _catchUp;
    if (a == null || _asking) return;
    if (a.state == 'sent') return _askingAgain(all: all);
    if (a.state == 'got' && _sinceRetried < 1 && DateTime.now().millisecondsSinceEpoch - max(a.at, a.lastAt) >= sinceNoEnd.inMilliseconds) {
      _sinceRetried++;
      unawaited(_askSince(force: true));
    }
  }

  /// This run's asking sent once more, the same one, [askTriesMost] times at most: where a route took it and no device
  /// has said it has it, once it is due ([all]: now); and with [kept], where the relay said it keeps it for the others
  /// and one of them has just shown itself. What the relay keeps it hands over once, to a connection that may die as
  /// it does (a phone woken in the background and frozen again); the asking was then gone, and this device waited
  /// hours before it asked anew.
  void _askingAgain({bool all = false, bool kept = false}) {
    final a = _catchUp, me = _port.thisDevice;
    if (a == null || me == null || _asking || !_started || !_port.internet) return;
    // Past [askTriesMost], only where a device of the account has just shown itself: with the tries spent on route
    // changes, an asking the relay kept was never sent again when one came, and none was made for six hours (found in
    // review, 2026-12-07).
    if (a.tries >= askTriesMost && !(kept && a.state == 'kept')) return;
    if (a.state != 'sent' && !(kept && a.state == 'kept')) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    // The first time for one the relay kept, whenever that is: the device that has shown itself may have come at once.
    if (!all && now < a.next && !(kept && a.tries == 1)) return;
    a.tries++;
    a.next = now + resendAfter(a.tries).inMilliseconds;
    _asking = true;
    unawaited(_sendAsking(a, me.device).then((d) {
      if (d.sent) _raise(a, d.acked ? 'got' : d.handed == Handed.held ? 'kept' : 'sent');
    }, onError: (_) {}).whenComplete(() {
      _asking = false;
      if (!_started) return;
      _keepAskings();
      _watchOut();
    }));
  }

  /// Whether anything this device sent its account's own devices still waits for one of them to say it has it
  /// ([_resendOwn]).
  bool get _ownWaits {
    if (_copiesOut.any((c) => c.taken > 0) || _readUnsure.isNotEmpty) return true;
    final a = _catchUp;
    if (a == null) return false;
    return (a.state == 'sent' && a.tries < askTriesMost) || (a.state == 'got' && _sinceRetried < 1);
  }

  /// The end of a round of an answer ([sinceEnd]) to one of this device's askings.
  Future<void> _takeEnd(Envelope e, [String? via]) async {
    final b = e.body;
    final a = _askingOf(b['n']);
    if (a == null || (b['e'] != 1 && b['e'] != 2)) return;
    return _sinceEnded(a, b['d'] is String ? b['d'] as String : '', b['k'] is num ? (b['k'] as num).toInt() : 0, b, via);
  }

  /// A part of an answer to one of this device's askings: its messages are kept in its conversation, each once
  /// ([FriendsPort.keepHistory]), within the bounds one asking may take in. Past messages: nothing is made unread.
  Future<void> _takeSince(_Asking a, Map<String, Object?> b) async {
    final who = b['d'] is String ? b['d'] as String : '';
    final round = b['k'] is num ? (b['k'] as num).toInt() : 0;
    final address = b['a'], rows = b['r'];
    if (address is! String || !address.startsWith('@') || rows is! List) return;
    if (++a.taken > sinceTaken) return;
    // Counted as it comes, whatever of it is kept: an end counts the parts that were sent.
    final key = '$who|$round';
    a.parts[key] = (a.parts[key] ?? 0) + 1;
    a.lastAt = DateTime.now().millisecondsSinceEpoch;
    if (_raise(a, 'got')) _keepAskings();
    // A build from before says no end: its answer is taken to be whole once no part has come for a while.
    if (who.isEmpty) {
      a.quiet?.cancel();
      a.quiet = Timer(sinceQuiet, () {
        if (_started && _askings.contains(a)) _sinceWhole(a);
      });
    }
    final room = sinceRows - (a.rows[address] ?? 0);
    if (room <= 0) return;
    final past = _rowsIn(rows, room);
    if (past.rows.isEmpty) return;
    a.rows[address] = (a.rows[address] ?? 0) + past.rows.length;
    final keeping = _keepPast(address, past.rows, past.ids, _readAtOf(b)).then<void>((_) {}, onError: (_) => a.failed.add(key));
    a.keeping.add(keeping);
    await keeping;
    a.keeping.remove(keeping);
  }

  /// Keeps the messages of one part of an answer, [historyMost] at a time: a device keeps no more than that of one
  /// handover ([FriendsPort.keepHistory]), and a build from before cuts its parts by their size alone, so a
  /// conversation of short messages comes a thousand to a part, of which all but the oldest three hundred were dropped.
  Future<void> _keepPast(String address, List<PastRow> rows, List<String?> ids, int? readAt) async {
    for (var i = 0; i < rows.length; i += historyMost) {
      final to = min(i + historyMost, rows.length);
      await _port.keepHistory(address, rows.sublist(i, to), readAt: readAt, ids: ids.sublist(i, to));
    }
  }

  /// The device [who] says the round [round] of its answer to [a] has ended. Where every part it counts has come (and
  /// been kept), the answer is carried on where it was cut, or is whole; where they have not, nothing moves and this
  /// device asks again in a while.
  Future<void> _sinceEnded(_Asking a, String who, int round, Map<String, Object?> b, [String? via]) async {
    final key = '$who|$round';
    if (who.isEmpty || round != (a.round[who] ?? 0) || a.done.contains(who) || !a.ending.add(key)) return;
    try {
      final count = b['c'] is num ? (b['c'] as num).toInt() : 0;
      final t = b['t'];
      if (round == 0 && t is num && t > 0) a.firstT[who] = t.toInt();
      if (_raise(a, 'got')) _keepAskings();
      a.lastAt = DateTime.now().millisecondsSinceEpoch;
      // The parts it counts may still be on their way (they and the end can come by different routes).
      for (var i = 0; i < 10 && (a.parts[key] ?? 0) < count; i++) {
        await Future<void>.delayed(sinceGrace ~/ 10);
      }
      await Future.wait(List.of(a.keeping));
      if (!_started || !_askings.contains(a)) return;
      if ((a.parts[key] ?? 0) < count) return _sinceShort();
      // A part this device could not keep: taken as kept, what it is in step up to moved past its messages for good.
      if (a.failed.contains(key)) return _sinceShort();
      final u = b['u'], me = _port.thisDevice;
      if (b['e'] == 2) {
        // Cut, and not to be carried on here (the most rounds one asking is carried on for, or no way to say where it
        // was cut): it is not whole. Taken as whole, what this device said it was in step up to moved past everything
        // older than the cut, and that was never asked for again (found in review, 2026-12-07).
        if (u is! num || round + 1 >= sinceRounds || me == null) return _sinceShort();
        a.round[who] = round + 1;
        var went = false;
        try {
          final more = Envelope(kind: sinceMore, body: {'n': a.n, 'd': me.device, 'to': who, 'k': round + 1, 'u': u.toInt(), 'v': 2, 's': a.s, 's0': a.at - sinceBack.inMilliseconds, if (a.by.isNotEmpty) 'by': a.by});
          // Back the way the end came: to the answering device on this relay, or by the room to it on another.
          final back = _backBy(via, room: 'live');
          went = (await _port.sendMine(more, hubOnly: true, room: back.room, relay: back.relay)).sent;
        } catch (_) {}
        if (!went) _sinceShort();
        return;
      }
      a.done.add(who);
      _sinceWhole(a, who);
    } finally {
      a.ending.remove(key);
    }
  }

  /// An answer to [a] is whole: from the device [who], or from a build that names none. What that device said its
  /// answer went up to is what the next asking says back to it, and never earlier than one said before; only where this
  /// asking took up where the device's last answer left off, so one made before everything was asked for again
  /// ([catchUpAgain]) moves nothing. The time builds from before are asked from moves the same way.
  void _sinceWhole(_Asking a, [String? who]) {
    _raise(a, 'end');
    final now = DateTime.now().millisecondsSinceEpoch;
    // Made before everything was asked for again: its answer put back the times that asking cleared, and the asking
    // from the start, answered from them, passed over what it was for (found in review, 2026-12-07).
    if (a.at < (int.tryParse(_app?.choice('since_reset', '') ?? '') ?? 0)) {
      _keepAskings();
      _watchOut();
      return;
    }
    if (who != null) {
      final t = a.firstT[who];
      final by = _sinceBy();
      final asked = a.by[who], has = by[who];
      if (t != null && t > (has ?? 0) && (asked == null || (has != null && asked <= has))) {
        by[who] = t;
        // The devices that answered last, where there are more than an account has room for.
        final newest = by.entries.toList()..sort((x, y) => y.value.compareTo(x.value));
        _app?.keep('since_by', jsonEncode(Map.fromEntries(newest.take(24))));
      }
    }
    final last = int.tryParse(_app?.choice('since_last', '') ?? '') ?? 0;
    final floor = now - sinceBack.inMilliseconds;
    if (a.at > last && a.s <= (last > 0 ? max(last - sinceMargin.inMilliseconds, floor) : floor)) _app?.keep('since_last', '${a.at}');
    _keepAskings();
    _watchOut();
  }

  /// An answer came short of what its end counted, or could not be carried on: nothing was moved by it, and this
  /// device asks again once the answering device will answer anew, three times a run at most.
  void _sinceShort() {
    if (!_started || _sinceShorts >= 3) return;
    _sinceShorts++;
    _sinceLater?.cancel();
    _sinceLater = Timer(sinceShortAfter, () {
      _sinceLater = null;
      unawaited(_askSince(force: true));
    });
  }

  // --- answering a device that is catching up ---------------------------------------------------------------------------

  /// Askings waiting to be answered, by the asking device and its name on the hub: the newest asking with the widest of
  /// their windows, as one is answered at a time and a device that was away may be handed several of another's at once.
  final Map<String, _Ask> _sinceWaiting = {};
  final Map<String, Timer> _sinceTimers = {};

  /// The last answer each device was given: when, what from, whether it has it (every part answered, or kept for it by
  /// the relay), whether it asked as this build does, when it was last answered from the start again, and when the
  /// asking answered was made, by that device's clock.
  final Map<String, ({int at, int from, bool whole, bool v2, int againAt, int asked})> _sinceAnswered = {};

  /// The askings (and rounds of them) answered, the newest 64 (`since_done`): one the relay hands over a second time is
  /// answered once.
  final List<String> _sinceDone = [];

  /// The answers this device cut, by asking: who it was for, the round that carries it on and where that starts, and
  /// when. The rest of an answer ([sinceMore]) is given only where it is one of these: asked for under any name, it
  /// was answered at once, past the two minutes one device waits between answers (found in review, 2026-12-07).
  final Map<String, ({String device, String hub, int k, int u, int at})> _sinceCut = {};
  static const sinceCutFor = Duration(minutes: 30);

  /// The devices vouched for a moment ago, by number and hub name ([_vouched]).
  final Map<String, ({String name, int at})> _vouches = {};

  void _sinceDid(String key) {
    _sinceDone.add(key);
    if (_sinceDone.length > 64) _sinceDone.removeRange(0, _sinceDone.length - 64);
    _app?.keep('since_done', _sinceDone.join(','));
  }

  /// [FriendsPort.vouch], asked of the relay once in [vouchFor] for a device it vouched for: an answer in rounds asks
  /// with each.
  Future<String?> _vouched(String device, String hub) async {
    final key = '$device|$hub', now = DateTime.now().millisecondsSinceEpoch;
    final had = _vouches[key];
    if (had != null && now - had.at < vouchFor.inMilliseconds) return had.name;
    final name = await _port.vouch(device, hub);
    if (name == null) return null;
    if (_vouches.length >= 32) _vouches.clear();
    _vouches[key] = (name: name, at: now);
    return name;
  }

  /// Another device of this account is catching up ([sinceAsk]), or carrying an answer on ([more], [sinceMore]). The
  /// device it names must be the one the hub says sent it and be one of the account's, as for [_answerHistory]
  /// ([_answerSince] asks).
  ///
  /// One device is answered at most every [sinceAnswerEvery]; an asking that comes sooner is not dropped. It is passed
  /// over where the answer just given covers it, was to an asking made no earlier, and that device has it; else it
  /// waits its turn. Of those waiting the newest is answered, with the widest of their windows, and a moment after it
  /// came ([sinceSettle]): the askings a computer made while the phone was away are all handed to the phone at once,
  /// the oldest first. Answered as they came and the rest dropped, the oldest was answered, and its answer passed over
  /// by the computer, which by then took an answer to its newest alone (Matt, 2026-12-07).
  void _sinceAsked(Envelope e, String? from, {String? via, bool more = false}) {
    final b = e.body;
    final n = b['n'], device = b['d'], since = b['s'];
    final me = _port.thisDevice;
    if (from == null || from.isEmpty || n is! String || n.isEmpty || device is! String || device.isEmpty || since is! num || me == null || device == me.device) return;
    // This device's own asking, come back to it.
    if (_askingOf(n) != null) return;
    // That device is there now, and was handed what the relay kept for it, this device's own asking with the rest,
    // unless that went into a connection that died: sent once more, the same one, which it takes once.
    _askingAgain(kept: true);
    // And it was away, so what it holds may be news here too: copies it let go of unsent while it was away, or sent
    // while the room could not keep them, or before either device had heard of the other. Asked for in turn, as often
    // as this device asks at all ([sinceEvery]): a computer that stayed open and in the room asked again only as its
    // own routes changed, and went on without them for hours (found in review, 2026-12-07). Not for an asking that
    // was itself made in turn (`b`): the device that made it has just been asked, and two devices would ask each
    // other back and forth for as long as [sinceEvery] let them.
    if (!more && b['b'] != 1) unawaited(_askSince(inTurn: true));
    final v2 = b['v'] is num && (b['v'] as num) >= 2;
    final now = DateTime.now().millisecondsSinceEpoch;
    // From when, by this device's clock: what it said its last answer to that device went up to, where the asking says
    // it back. A time ahead of this device's clock is none it gave (its clock was put back since): as far back as asked.
    var fromT = since.toInt();
    if (v2) {
      final by = b['by'], s0 = b['s0'];
      final back = s0 is num ? s0.toInt() : fromT;
      final mine = by is Map ? by[me.device] : null;
      fromT = mine is num && mine <= now + sinceMargin.inMilliseconds ? mine.toInt() : back;
    }
    if (more) {
      final k = b['k'], u = b['u'];
      if (!v2 || b['to'] != me.device || u is! num || k is! num || k < 1 || k >= sinceRounds || _sinceDone.contains('$n|${k.toInt()}')) return;
      final cut = _sinceCut[n];
      if (cut == null || cut.device != device || cut.hub != from || cut.k != k.toInt() || cut.u != u.toInt() || now - cut.at > sinceCutFor.inMilliseconds) return;
      unawaited(_answerSince(_Ask(n: n, device: device, hub: from, from: fromT, before: u.toInt(), round: k.toInt(), v2: true, again: false, at: e.at, came: now, last: now, via: via)));
      return;
    }
    if (_sinceDone.contains(n)) return;
    final key = '$device|$from';
    final waiting = _sinceWaiting[key];
    final newest = waiting == null || e.at >= waiting.at;
    _sinceWaiting[key] = _Ask(
      n: newest ? n : waiting.n,
      device: device,
      hub: from,
      from: waiting == null ? fromT : min(fromT, waiting.from),
      v2: newest ? v2 : waiting.v2,
      again: b['g'] == 1 || (waiting?.again ?? false),
      at: newest ? e.at : waiting.at,
      came: waiting?.came ?? now,
      last: now,
      // Answered the way the newest of them came.
      via: newest ? via : waiting.via,
    );
    _sinceRun(key);
  }

  /// Answers what waits for the device and hub name [key] ([_sinceWaiting]) where its turn has come, or sets the time
  /// it will.
  void _sinceRun(String key) {
    final ask = _sinceWaiting[key];
    if (ask == null || !_started || _answering.contains('since $key')) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final every = sinceAnswerEvery.inMilliseconds;
    final had = _sinceAnswered[ask.device];
    var due = 0;
    if (had != null && now - had.at < every) {
      if (ask.again) {
        if (now - had.againAt < every) due = had.againAt + every;
      } else if (ask.v2 && had.whole && ask.from >= had.from && ask.at <= had.asked) {
        // Everything it asks for went to it a moment ago, in answer to an asking it made no earlier than this one (so
        // one it still takes an answer to), and it has that answer.
        _sinceWaiting.remove(key);
        return;
      } else {
        due = had.at + every;
      }
    }
    // A moment for the rest of what the relay kept for this device to come: the newest of them is the one answered.
    final settled = min(ask.last + sinceSettle.inMilliseconds, ask.came + sinceSettleMost.inMilliseconds);
    if (settled > due) due = settled;
    if (due > now) {
      _sinceTimers.remove(key)?.cancel();
      _sinceTimers[key] = Timer(Duration(milliseconds: due - now + 1), () {
        _sinceTimers.remove(key);
        _sinceRun(key);
      });
      return;
    }
    _sinceWaiting.remove(key);
    _sinceTimers.remove(key)?.cancel();
    // A build from before takes parts for its newest asking alone: what went to it a moment ago under an older one
    // goes again with this.
    final from = !ask.v2 && had != null && !had.v2 && now - had.at < every * 2 ? min(ask.from, had.from) : ask.from;
    unawaited(_answerSince(ask.from == from ? ask : ask.since(from)).whenComplete(() => _sinceRun(key)));
  }

  /// Answers [a]: what this device has kept since the time it names (and before the time a round carried on names),
  /// for the device that asked alone, [historyParts] parts a round, then the round's end. With every read mark held
  /// here, first, whatever was said since.
  Future<void> _answerSince(_Ask a) async {
    final me = _port.thisDevice;
    if (me == null) return;
    final lock = a.round > 0 ? 'more ${a.n} ${a.round}' : 'since ${a.device}|${a.hub}';
    if (!_answering.add(lock)) return;
    try {
      if (await _vouched(a.device, a.hub) == null) return;
      // Before the conversations are read: whatever is kept from now on is the next asking's.
      final now = DateTime.now().millisecondsSinceEpoch;
      final had = _sinceAnswered[a.device];
      if (a.round == 0) _sinceAnswered[a.device] = (at: now, from: a.from, whole: false, v2: a.v2, againAt: a.again ? now : had?.againAt ?? 0, asked: a.at);
      List<Held> held;
      try {
        held = await _port.history(keptSince: a.from, keptBefore: a.before);
      } catch (_) {
        return;
      }
      // What has been read here, first and whatever was said since: a conversation read on this device while the
      // other was away has nothing new in it, and was unread there until it was opened ([readKind]).
      final marks = await _marksHere();
      // Back the way the asking came. By the room, the first round is kept there, as a history answer is: an asking
      // the room kept is handed to this device as it comes in, maybe hours after it was made, and the device that made
      // it may be away by now. Put only to whoever was in the room that moment, the answer reached nobody and the
      // asking was done with all the same (found in review, 2026-12-07). The rounds after it are asked for by a
      // device that is there ([sinceMore]), and go to it as it is.
      final back = _backBy(a.via, room: a.round == 0 ? 'kept' : 'live');
      if (a.round == 0) unawaited(_allMarks().then((m) => _sendMarks(m, room: back.room, relay: back.relay)).then((_) {}, onError: (_) {}));
      final round = _roundOf(held, marks, {'n': a.n, 'd': me.device, 'k': a.round});
      final end = <String, Object?>{'n': a.n, 'e': round.cut ? 2 : 1, 'c': round.parts.length, 'd': me.device, 't': now - sinceMargin.inMilliseconds, 'k': a.round, if (round.cut) 'u': round.before};
      var whole = true;
      for (final body in [...round.parts, end]) {
        if (!_started) return;
        final went = await _sendPart(body, room: back.room, relay: back.relay, kind: identical(body, end) ? sinceEnd : historyKind);
        if (went == 0) return;
        if (went == 1) whole = false;
        if (historyPace > Duration.zero) await Future<void>.delayed(historyPace);
      }
      _sinceDid(a.round == 0 ? a.n : '${a.n}|${a.round}');
      if (round.cut) {
        _sinceCut.removeWhere((_, c) => now - c.at > sinceCutFor.inMilliseconds);
        _sinceCut[a.n] = (device: a.device, hub: a.hub, k: a.round + 1, u: round.before, at: now);
      } else {
        _sinceCut.remove(a.n);
      }
      final said = _sinceAnswered[a.device];
      if (a.round == 0 && said != null && said.at == now) _sinceAnswered[a.device] = (at: now, from: said.from, whole: whole, v2: said.v2, againAt: said.againAt, asked: said.asked);
    } finally {
      _answering.remove(lock);
    }
  }

  /// One round of an answer: of [held], the messages this device kept most lately, as many as [roundRows] and
  /// [roundBytes] allow, each conversation's in parts of its own with [head] on each, [roundParts] at most. [cut] where there are more, with [before]:
  /// everything kept at or after it is in the round, and the next round is what was kept before it.
  static ({List<Map<String, Object?>> parts, bool cut, int before}) _roundOf(List<Held> held, Map<String, int>? marks, Map<String, Object?> head) {
    final all = <({String address, List<Object> row, int bytes, int kept, int at})>[];
    for (final c in held) {
      for (var i = 0; i < c.rows.length; i++) {
        final row = _rowFitting(c.rows[i], i < c.ids.length ? c.ids[i] : null);
        all.add((address: c.address, row: row, bytes: utf8.encode(jsonEncode(row)).length + 1, kept: i < c.kept.length ? c.kept[i] : c.rows[i].at, at: c.rows[i].at));
      }
    }
    all.sort((x, y) => y.kept.compareTo(x.kept));
    // The first [most] of them in parts; how many went in before the round was full.
    (int, List<({String address, List<({List<Object> row, int at, int kept})> rows})>) pack(int most) {
      final parts = <({String address, List<({List<Object> row, int at, int kept})> rows})>[];
      final open = <String, int>{}, size = <String, int>{};
      var n = 0, bytes = 0;
      for (; n < most; n++) {
        final m = all[n];
        if (n >= roundRows || bytes + m.bytes > roundBytes) break;
        bytes += m.bytes;
        final at = open[m.address];
        // A part holds no more messages than a device keeps of one ([FriendsPort.keepHistory] takes [historyMost] at
        // a time): past that, short messages went in a part by the thousand and all but the first few hundred of
        // them were dropped where it was kept.
        if (at == null || size[m.address]! + m.bytes > historyBytes - 512 || parts[at].rows.length >= historyMost) {
          if (parts.length >= roundParts) break;
          open[m.address] = parts.length;
          size[m.address] = m.bytes;
          parts.add((address: m.address, rows: [(row: m.row, at: m.at, kept: m.kept)]));
        } else {
          size[m.address] = size[m.address]! + m.bytes;
          parts[at].rows.add((row: m.row, at: m.at, kept: m.kept));
        }
      }
      return (n, parts);
    }

    var (taken, parts) = pack(all.length);
    final cut = taken < all.length;
    var before = 0;
    if (cut) {
      before = all[taken - 1].kept;
      if (all[taken].kept == before) {
        // The first left out was kept in the same moment as the last taken: that whole moment waits for the next
        // round, so "kept before" loses none of it. (All of one moment and too many for a round: as far as they go.)
        var i = taken;
        while (i > 0 && all[i - 1].kept == before) {
          i--;
        }
        if (i > 0) {
          (taken, parts) = pack(i);
          before = all[taken - 1].kept;
        }
      }
    }
    return (
      parts: [
        // By their time, and those of one time in the order they were kept here, as they are shown here: the round
        // took them newest kept first, and a device that keeps a part as it comes put messages of one time (a friend's
        // that came behind this device's mark are all given the one after it) the other way round (found in review,
        // 2026-12-07).
        for (final p in parts) {...head, 'a': p.address, 'r': [for (final r in p.rows..sort((x, y) => x.at != y.at ? x.at.compareTo(y.at) : x.kept.compareTo(y.kept))) r.row], ..._markOf(marks, p.address)},
      ],
      cut: cut,
      before: before,
    );
  }

  /// What is held here of the conversations' read marks, for an answer's parts; null where this device keeps none or
  /// they can't be read.
  Future<Map<String, int>?> _marksHere() async {
    try {
      return await _port.readMarks();
    } catch (_) {
      return null;
    }
  }

  /// What a part of an answer says of its conversation's mark: `ra`, what it is read up to here, 0 where it never has
  /// been (so what is in it is unread on the device taking it, too). Nothing where this device keeps no marks: taken
  /// as from a build before them, which makes nothing unread. Builds from before pass it over.
  static Map<String, Object?> _markOf(Map<String, int>? marks, String address) => marks == null ? const {} : {'ra': marks[address] ?? 0};

  /// The mark a part of an answer carries ([_markOf]); null from a build that says none.
  static int? _readAtOf(Map<String, Object?> b) => b['ra'] is num && (b['ra'] as num) >= 0 ? (b['ra'] as num).toInt() : null;

  /// A device of the account says it had this device's answer whole: taken only for the asking this device answered it
  /// and only from that device, as the hub vouches (the review of GMFB-53, B2); then it is never answered again.
  void _historyHad(Envelope e, String? from) {
    final d = e.body['d'], n = e.body['n'];
    if (d is! String || d.isEmpty || n is! String || from == null || from.isEmpty) return;
    final had = _answered[d];
    if (had == null || had['n'] != n || had['h'] != from) return;
    _setAnswered(d, {...had, 'got': true});
  }

  /// The friend's app says it has the envelope [id]: it is not sent again, and its row is marked delivered. Or one of
  /// this account's own devices says it has a copy, read marks or an asking this device sent: that is not sent again
  /// either ([_copiesOut], [_readUnsure], [_askings]).
  void _acked(String id) {
    final row = _rows.remove(id) ?? _out[id]?.row;
    if (_out.remove(id) != null) _saveOut();
    if (row != null) _port.rowState(row, 'delivered').catchError((_) {});
    var own = false;
    final before = _copiesOut.length;
    _copiesOut.removeWhere((c) => c.id == id);
    if (_copiesOut.length != before) {
      _keepCopiesOut();
      own = true;
    }
    if (_readUnsure.remove(id) != null) {
      _readTries = 0;
      _keepReadOut();
      own = true;
    }
    for (final a in _askings) {
      if (a.e == id && _raise(a, 'got')) {
        _keepAskings();
        own = true;
      }
    }
    if (own) _watchOut();
  }

  /// Reads what was waiting for an answer, and the ids already kept, from the app's choices.
  void _loadOut() {
    _out.clear();
    _seen
      ..clear()
      ..addAll((_app?.choice('friends_in', '') ?? '').split(',').where((x) => x.isNotEmpty));
    try {
      for (final j in jsonDecode(_app?.choice('friends_out', '[]') ?? '[]') as List) {
        final o = _Out.fromJson(j as Map);
        if (o != null) _out[o.id] = o;
      }
    } catch (_) {}
  }

  /// Keeps what is waiting for an answer, and starts or stops the timer that sends it again.
  void _saveOut() {
    _app?.set('friends_out', jsonEncode([for (final o in _out.values) o.toJson()]));
    _watchOut();
  }

  /// Looked at every ten seconds while anything waits for an answer, what is due going again (and at once whenever
  /// the routes change, [_changed]); nothing runs while nothing waits. What waits for one of this account's own devices
  /// is looked at with it ([_resendOwn]).
  void _watchOut() {
    if (!_started || (_out.isEmpty && !_ownWaits)) {
      _again?.cancel();
      _again = null;
    } else {
      _again ??= Timer.periodic(const Duration(seconds: 10), (_) {
        unawaited(_resend());
        _resendOwn();
        _watchOut();
      });
    }
  }

  /// Sends again what is due ([all]: everything waiting), with the id it first went with, so the friend's app keeps
  /// it once and answers. What has waited [giveUpAfter] is said to have failed. Only ever to the install it first
  /// went to, while a record for that address still names it (a friend by username's other install as well): what was
  /// sealed for one key is never sealed again for another (a key changed since, or someone else listed under their
  /// address).
  Future<void> _resend({bool all = false}) async {
    if (!_started || _out.isEmpty || !_port.internet) return;
    final now = DateTime.now();
    var changed = false;
    for (final o in _out.values.toList()) {
      if (now.difference(o.first) > giveUpAfter) {
        _out.remove(o.id);
        changed = true;
        unawaited(_port.rowState(o.row, 'failed').catchError((_) {}));
        continue;
      }
      if (!all && now.isBefore(o.next)) continue;
      // Kept by a build from before the install was remembered with it: the one its record names now, from here on.
      final to = o.to ?? idOf(o.address);
      if (to == null || !_names(o.address, to)) continue;
      final peer = _port.peer(to);
      if (peer == null || peer.id != to) continue;
      o.to = to;
      o.tries++;
      // Waiting on this app's relay for theirs: an hour between copies, not minutes; the one that waits goes when it can.
      o.next = now.add(_port.waitingAtRelay(to) ? waitingResendAfter : resendAfter(o.tries));
      changed = true;
      try {
        final d = await _port.send(peer, Envelope(id: o.id, kind: 'text', body: {'t': o.words}, at: o.first.millisecondsSinceEpoch));
        if (d.acked) _acked(o.id);
      } catch (_) {}
    }
    if (changed) _saveOut();
  }

  /// What a route said when it refused a packet (`hub: their relay can't be reached from yours`), without the route's
  /// name; null where none said anything but that it was down.
  static String? _refusalIn(List<String> tried) {
    for (final t in tried) {
      final colon = t.indexOf(': ');
      if (colon <= 0) continue;
      final why = t.substring(colon + 2);
      if (why.contains('relay') && !why.contains('could not be reached') && !why.contains('not connected')) return why;
    }
    return null;
  }

  /// When what went out as [id] is next sent again, for a test; null where it is not waiting for an answer.
  @visibleForTesting
  DateTime? nextResendOf(String id) => _out[id]?.next;

  /// What is waiting for an answer, for a test.
  @visibleForTesting
  int get unanswered => _out.length;

  /// What went to [peerId] as [id] and is still waiting for an answer, as it went (the same name, words and time): a
  /// device of theirs said over a direct link that it never came, and it goes again straight (lib/net/ledger.dart).
  /// Null where it was answered, given up on, or went to someone else.
  Envelope? heldFor(String peerId, String id) {
    final o = _out[id];
    if (o == null || _port.peer(o.address)?.id != peerId) return null;
    return Envelope(id: o.id, kind: 'text', body: {'t': o.words}, at: o.first.millisecondsSinceEpoch);
  }

  // --- what goes ------------------------------------------------------------------------------------------------------

  /// Whether the install [id] is using the app now, so a typing mark is worth sending it: one sent to someone away
  /// would be held for them by the relay, and wake their phone. A test puts its own here.
  static bool Function(String id) hereNow = (id) => Net.instance.presenceOfId(id)?.online ?? false;

  /// Tells a friend this device is typing to them ([on]) or stopped (lib/typing.dart): no answer asked, nothing kept,
  /// nothing at all where they aren't using the app now or no route that costs nothing is up.
  Future<void> sendTyping(String address, bool on) async {
    if (!_started || !isFriend(address) || !_port.internet) return;
    final peer = _peerFor(address);
    if (peer == null || !hereNow(peer.id)) return;
    try {
      await _port.send(peer, Envelope(kind: 'typing', ack: false, body: {'on': on}));
    } catch (_) {}
  }

  /// Sends [words] to a friend by the routes. True when a route took them: they are kept with the conversation and
  /// nothing more is to be done. False when [address] is not a friend or no route that costs nothing is up: the
  /// caller sends them as a text.
  Future<bool> sendText(String address, String words) async {
    lastRefusal = null;
    // Notes to self (GMFB-88): kept, and copied to this account's other devices; sent to nobody.
    if (isNotes(address)) return _note(words);
    if (!_started || !isFriend(address) || !_port.internet) return false;
    // To the install the friend's record names, by its id: never whoever else the routes hold under that address.
    final peer = _peerFor(address);
    if (peer == null) return false;
    // The envelope first, and the row stamped with its time: the copy to the account's other devices carries that time,
    // so every device holds the message at the same moment (GMFB-53: a history from two devices kept it twice).
    final envelope = Envelope(kind: 'text', body: {'t': words});
    final row = await _port.storeOut(address, words, at: envelope.at, id: envelope.id);
    Delivery d;
    try {
      d = await _port.send(peer, envelope);
    } catch (_) {
      d = Delivery(envelope.id);
    }
    if (!d.sent) {
      // A route that said why (their relay, or this app's, refused it) is what the conversation shows.
      lastRefusal = _refusalIn(d.tried);
      await _port.dropRow(row);
      return false;
    }
    if (d.acked) {
      await _port.rowState(row, 'delivered');
      _sentAs(envelope.id);
      unawaited(_copy(address, envelope.id, words, envelope.at, out: true));
      return true;
    }
    await _port.rowState(row, 'sent');
    _rows[envelope.id] = row;
    _sentAs(envelope.id);
    unawaited(_copy(address, envelope.id, words, envelope.at, out: true));
    // Handed on but not yet answered: it may have gone down a connection that had just died, so it goes again until
    // the friend's app says it has it.
    final first = DateTime.fromMillisecondsSinceEpoch(envelope.at);
    _out[envelope.id] = _Out(id: envelope.id, address: address, to: peer.id, words: words, row: row, first: first, next: DateTime.now().add(resendAfter(1)));
    _saveOut();
    if (d.handed == Handed.held) _wake(peer);
    return true;
  }

  /// What this device sent as [id] is known here, and kept with the choices as what came is: the account's other
  /// device passes its copy on once ([_mine]), and where that came back after the app had been closed (a phone, a
  /// moment after sending) the message was kept a second time.
  void _sentAs(String id) => _see(id);

  /// Whether a route that costs nothing is up now, for groups of friends too (groups.dart).
  bool get online => _port.internet;

  /// The wake, for a member of a group the relay server is keeping something for (groups.dart).
  void wake(Peer peer) => _wake(peer);

  /// One data text, with nothing in it and in the clear, to a friend the relay server is keeping something for:
  /// their phone says a message is waiting (android Friends.woken). It is a text on this phone's plan, so it goes
  /// at most every [wakeEvery] a person.
  ///
  /// Only to the number this phone's own record gives that install: the record encryption is on with at that number,
  /// whose key it is (found in review, 2026-11-23). Someone known only through a group has the number its admin wrote,
  /// and an admin could list made-up members under anyone's numbers for every member's phone to text on its own plan,
  /// telling whoever is at each number this phone's own. They are woken by the members whose records do know them (the
  /// admin who added them does), and have what was written when their app opens. A friend by username has no number to
  /// text (lib/standalone): the relay server keeps it until they come.
  void _wake(Peer peer) {
    final vouched = addressOf(peer.id);
    if (vouched == null || vouched.startsWith('@')) return;
    final last = _woke[peer.id];
    if (last != null && DateTime.now().difference(last) < wakeEvery) return;
    _woke[peer.id] = DateTime.now();
    // To the record's number, whatever address the routes have for them.
    final to = Peer(id: peer.id, key: peer.key, address: vouched, name: peer.name);
    _port.send(to, Envelope(kind: 'wake', ack: false), metered: true, sealed: false, only: {'sms'}).catchError((_) => const Delivery(''));
  }
}

/// The app's own: the routes as the app holds them (lib/net/net.dart) and the phone.
class _AppPort implements FriendsPort {
  _AppPort() {
    Net.instance.listen((r) {
      if (_in.hasListener) {
        _in.add(r);
        return;
      }
      // Before Friends listens ([Friends.start]): kept for it, the newest [earlyMost]. The routes have answered that
      // it arrived, so passed over here it was gone (a copy the relay had kept for this device, handed over as the app
      // opened without a screen).
      _early.add(r);
      if (_early.length > earlyMost) _early.removeAt(0);
    });
  }

  static const earlyMost = 400;
  final List<Received> _early = [];
  late final StreamController<Received> _in = StreamController<Received>.broadcast(onListen: () {
    final early = List.of(_early);
    _early.clear();
    // After the listener is in place: a broadcast stream hands on nothing that came before it.
    scheduleMicrotask(() => early.forEach(_in.add));
  });

  /// Which devices are this account's own (lib/friends/own_devices.dart).
  late final _own = OwnDevices(
    address: () => Account.instance.address,
    device: () => Account.instance.device,
    name: () => Account.instance.profiles.deviceName,
    holdsKey: () {
      final id = Net.instance.id;
      return id != null && Net.instance.byId(id) != null;
    },
    linked: () => (StrangerWatch.instance?.devices ?? StrangerDevices(Account.instance.store)).linkedNames,
    phoneAddress: () {
      final calls = Sms.calls;
      return calls is DeskOwnCalls ? calls.phoneAccount?.address : null;
    },
    listed: (account, device, hub) => Account.instance.vouchesFor(account, device, hub),
  );
  final _acks = StreamController<String>.broadcast();
  StreamSubscription<String>? _boardAcks;
  Switchboard? _board;

  /// The switchboard is made as the routes are set up, and again where they are set up again.
  void _follow() {
    final board = Net.instance.board;
    if (identical(board, _board)) return;
    _boardAcks?.cancel();
    _board = board;
    _boardAcks = board?.acked.listen(_acks.add);
  }

  @override
  Peer? peer(String id) => Net.instance.byId(id);

  /// A route of live links (the direct route) counts only while it reaches someone: a link to a friend's device open
  /// now. Up and ready to dial is not reaching anyone, and a text then waited five seconds on it before going as SMS
  /// (second review, S5).
  @override
  bool get internet {
    _follow();
    final board = Net.instance.board;
    if (board == null || !Net.instance.on) return false;
    return board.carriers.any((c) => !c.traits.metered && c.state.value == CarrierState.up && (c is! LiveLinks || (c as LiveLinks).linkedToSomeone));
  }

  @override
  Future<Delivery> send(Peer peer, Envelope envelope, {bool metered = false, bool sealed = true, Set<String>? only}) {
    final board = Net.instance.board;
    if (board == null) return Future.value(Delivery(envelope.id, tried: const ['the routes are not set up']));
    return board.send(peer, envelope, metered: metered, sealed: sealed, only: only);
  }

  @override
  Stream<Received> get received => _in.stream;

  @override
  Stream<String> get acked {
    _follow();
    return _acks.stream;
  }

  @override
  Future<List<E2eState>> states() => Sms.instance.e2eList();

  /// The Android phone's alone (Sms.remote: a computer, an iPhone, a browser, paired or not).
  @override
  bool get numbers => !Sms.remote;

  @override
  bool knows(String id) => Buddies.instance.byId(id) != null;

  @override
  Future<void> setFriend(String address, String state) => Sms.instance.friendSet(address, state);

  @override
  Future<void> offerKeys(String address) => Sms.instance.e2eOffer(address);

  @override
  Future<int> storeOut(String address, String words, {int? at, String? id, String? state}) => Sms.instance.netTextOut(address, words, at: at, mid: id, state: state);

  @override
  Future<Delivery> sendMine(Envelope envelope, {bool hubOnly = false, String? room, bool relay = true}) =>
      // By the relay, which keeps it for the devices that are away from it; straight to one that is linked, or to all
      // of them where the relay can't be reached (the direct route, lib/net/p2p; the local network route, lib/net/lan);
      // and by the account's own room as [room] says, for the devices on another relay (Net.sendMine, sendToOwn).
      Net.instance.sendMine(envelope, hubOnly: hubOnly, room: room, relay: relay);

  @override
  String get relay => Net.instance.hubUrl;

  @override
  bool isMine(Peer peer) => peer.id == Net.instance.id && peer.key != null;

  @override
  Future<List<Held>> history({int? keptSince, int? keptBefore}) async => Friends.heldIn(await Sms.instance.netHistory(since: keptSince, before: keptBefore));

  @override
  ({String device, String name})? get thisDevice => _own.here;

  @override
  Future<String?> vouch(String device, String hub) => _own.vouch(device, hub);

  @override
  Future<List<String>?> listedDevices() async {
    if (!Account.keepsWords) return null;
    try {
      return [for (final d in await Account.instance.devices()) d.id];
    } catch (_) {
      return null;
    }
  }

  @override
  Future<int> keepHistory(String address, List<PastRow> rows, {int? readAt, List<String?>? ids}) => Sms.instance.netHistoryKeep(address, Friends.rowsOf(rows, ids), readAt: readAt);

  @override
  Future<Map<String, int>?> readMarks() => Sms.instance.netReadMarks();

  @override
  Future<bool> keepRead(String address, int at) => Sms.instance.netReadKeep(address, at);

  @override
  Future<void> rowState(int id, String state) => Sms.instance.netTextState(id, state);

  @override
  Future<void> dropRow(int id) => Sms.instance.netTextDrop(id);

  @override
  Future<int?> storeIn(String address, String words, int at, {bool fresh = true, String? id}) => Sms.instance.netTextIn(address, words, at, fresh: fresh, mid: id);

  @override
  Listenable get changed => Net.instance;

  @override
  bool waitingAtRelay(String id) => Net.instance.hub?.waitingFor.contains(id) ?? false;

  @override
  Future<bool> probe() async {
    HubLink? socket;
    try {
      socket = await dialHub(Net.instance.hubUrl).timeout(const Duration(seconds: 5));
      // A hub says hello first (relay/lib/hub.dart).
      final first = await socket.said.first.timeout(const Duration(seconds: 5));
      return first is String && first.contains('"hello"');
    } catch (_) {
      return false;
    } finally {
      try {
        await socket?.close();
      } catch (_) {}
    }
  }
}

/// Something sent to a friend and not answered yet ([Friends._resend]).
class _Out {
  _Out({required this.id, required this.address, this.to, required this.words, required this.row, required this.first, required this.next, this.tries = 1});
  final String id;
  final String address;

  /// The install it was sent to, by name: sent again only to that one. Null in what was kept by a build from before.
  String? to;
  final String words;

  // The phone's row for it, when it first went, when it goes next, and how many times it has gone.
  final int row;
  final DateTime first;
  DateTime next;
  int tries;

  Map<String, Object> toJson() => {'i': id, 'a': address, 'd': ?to, 'w': words, 'r': row, 'f': first.millisecondsSinceEpoch, 'n': next.millisecondsSinceEpoch, 't': tries};

  static _Out? fromJson(Map j) {
    final id = j['i'], address = j['a'], words = j['w'], row = j['r'], first = j['f'], next = j['n'];
    if (id is! String || address is! String || words is! String || row is! num || first is! num || next is! num) return null;
    return _Out(id: id, address: address, to: j['d'] is String ? j['d'] as String : null, words: words, row: row.toInt(), first: DateTime.fromMillisecondsSinceEpoch(first.toInt()), next: DateTime.fromMillisecondsSinceEpoch(next.toInt()), tries: (j['t'] as num?)?.toInt() ?? 1);
  }
}

/// A copy of a message for this account's other devices that none of them has said it has ([Friends._copiesOut]).
class _Copy {
  _Copy({required this.id, required this.body, required this.first, this.tries = 0, this.next = 0, this.taken = 0});

  /// Its envelope's name, the same each time it goes: a device that has it keeps it once and answers.
  final String id;

  /// What it says ([Friends.copyKind]): the conversation, the words, the message's own name, its time and whose it was.
  final Map<String, Object?> body;

  /// When it was first made; how many times a route has taken it, and when it goes next; when a route first took it
  /// (0 while none has).
  final int first;
  int tries;
  int next;
  int taken;

  /// Being sent now, and to be sent once more as soon as that is over (this run only).
  bool going = false, again = false;

  Map<String, Object?> toJson() => {'e': id, 'b': body, 'f': first, 'n': tries, 'x': next, if (taken > 0) 'h': taken};

  /// As kept; a build from before kept the body alone, with no name for its envelope.
  static _Copy? fromJson(Object? j) {
    if (j is! Map) return null;
    final e = j['e'], b = j['b'];
    if (e is String && b is Map && b['i'] is String) {
      int n(String k) => j[k] is num ? (j[k] as num).toInt() : 0;
      return _Copy(id: e, body: b.cast<String, Object?>(), first: n('f') > 0 ? n('f') : DateTime.now().millisecondsSinceEpoch, tries: n('n'), next: n('x'), taken: n('h'));
    }
    if (j['i'] is! String) return null;
    final made = Envelope(kind: Friends.copyKind);
    return _Copy(id: made.id, body: j.cast<String, Object?>(), first: made.at);
  }
}

/// An asking of this device's that an answer may still come for ([Friends.sinceAsk], [Friends._askings]).
class _Asking {
  _Asking({required this.n, required this.e, required this.at, required this.s, required this.by, this.again = false, this.turn = false, this.relay = '', this.state = 'sent'});

  /// Its name, and its envelope's.
  final String n;
  final String e;

  /// When it was made, by this device's clock; the time it asked builds from before to answer from; what it said back
  /// to each device that had answered before ([Friends._sinceBy], as it stood then); whether it asked from the start
  /// again; whether it was made in turn, for another device's asking (`b`), which is not asked back; and the relay it
  /// went by.
  final int at;
  final int s;
  final Map<String, int> by;
  final bool again;
  final bool turn;
  final String relay;

  /// Where it stands ([Friends._states]).
  String state;

  /// How many times it has gone, and when it goes next while no device has said it has it.
  int tries = 1;
  int next = 0;

  // This run only. The parts taken, by answering device and round ('|0' from a build that names neither); the
  // messages taken, by conversation; what each device said its answer goes up to, the round each is at, the rounds
  // whose end is being looked at, and the devices whose answer has ended whole; parts in all, when the last came, the
  // messages being kept now, and the wait for a build that says no end.
  final Map<String, int> parts = {};
  final Map<String, int> rows = {};
  final Map<String, int> firstT = {};
  final Map<String, int> round = {};
  final Set<String> ending = {};
  final Set<String> done = {};
  int taken = 0;
  int lastAt = 0;
  final List<Future<void>> keeping = [];
  Timer? quiet;

  /// The rounds, by answering device, a part of which this device could not keep: nothing moves for them.
  final Set<String> failed = {};

  Map<String, Object?> toJson() => {'n': n, 'e': e, 'at': at, 's': s, if (by.isNotEmpty) 'by': by, if (again) 'g': 1, if (turn) 'b': 1, if (relay.isNotEmpty) 'r': relay, 'st': state};

  static _Asking? fromJson(Object? j) {
    if (j is! Map) return null;
    final n = j['n'], e = j['e'], at = j['at'], s = j['s'], by = j['by'], st = j['st'];
    if (n is! String || n.isEmpty || e is! String || at is! num || s is! num) return null;
    return _Asking(
      n: n,
      e: e,
      at: at.toInt(),
      s: s.toInt(),
      by: {if (by is Map) for (final x in by.entries) if (x.value is num) '${x.key}': (x.value as num).toInt()},
      again: j['g'] == 1,
      turn: j['b'] == 1,
      relay: j['r'] is String ? j['r'] as String : '',
      state: st is String && Friends._states.contains(st) ? st : 'sent',
    );
  }
}

/// An asking from another device of the account, as it waits to be answered ([Friends._sinceAsked]).
class _Ask {
  const _Ask({required this.n, required this.device, required this.hub, required this.from, this.before, this.round = 0, required this.v2, required this.again, required this.at, required this.came, required this.last, this.via});

  /// The asking's name; the device that asked, by its number on the account's list and by its name on the hub.
  final String n;
  final String device;
  final String hub;

  /// What this device kept at or after [from], and before [before] where a round carried on says so; the round.
  final int from;
  final int? before;
  final int round;

  /// Whether it asks as this build does (an end, rounds, the answering device's own clock); whether it asks from the
  /// start again; and when it was made, by the asking device's clock.
  final bool v2;
  final bool again;
  final int at;

  /// When the first and the last of the askings it stands for came here.
  final int came;
  final int last;

  /// The route it came by ([Received.via]): what answers it goes back that way ([Friends._backBy]).
  final String? via;

  _Ask since(int from) => _Ask(n: n, device: device, hub: hub, from: from, before: before, round: round, v2: v2, again: again, at: at, came: came, last: last, via: via);
}
