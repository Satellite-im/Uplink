import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import '../aside.dart';
import 'dart:typed_data';

import '../net/crypto.dart';
import '../net/fast_gcm.dart';
import '../net/forward_secrecy.dart' show FsStore, MemoryFsStore;
import '../net/ml_kem.dart';
import '../net/hub_carrier.dart' show NetSigner;
import 'circle.dart';

/// A circle's key, changed when someone is put out of it (GMFB-26, from the Uplink gap review: "rotate the circle's
/// key when a member is removed"). docs/FORWARD_SECRECY.md is the whole design.
///
/// **Before this** a circle's room, and each of its spaces' chat, were sealed with keys made from seeds every member
/// holds (Circle.key, VoiceChannel.key). Someone banned kept the seeds, so a changed app could go on reading
/// everything said after, silently.
///
/// **Epochs.** When the owner or an admin bans or kicks someone, their device makes a new random key for the circle
/// (epoch 1, 2, …) and signs a header naming it: the circle, the number, a commitment to the key (an HMAC under it),
/// who signed and when. The key itself goes to each member's device sealed to that device alone: every device of a
/// member says a key pair of its own for this (an "inbox", random, kept on the device, never made from the account's
/// words), signed by its identity, in the circle's room. Whoever was put out gets no box.
///
/// From then on what is said in the circle's room (its manifest, joins) and in its spaces' chat is sealed under a key
/// made from both the epoch's key and the seed's own (HKDF), with the epoch and a piece of the commitment in front:
///
///     [3: "GE1"][4: the epoch, big-endian][4: the commitment's first 4 bytes][12: nonce][AES-256-GCM, 16 tag]
///
/// So the seed alone, which the banned person still has, opens nothing sealed after, and a key from an earlier epoch
/// opens nothing of a later one. What is sealed the old way, or under an older epoch, opens but is [stale] once a
/// newer epoch is known, past a moment's grace: whoever was put out holds those keys, so it is dropped where the
/// newest key covers it (a space's chat, a call). The newest epoch is named in the manifest too ([hint]), so a device
/// that hasn't heard its header yet still seals nothing under the seed's key.
///
/// **Coming later.** A member's device that hasn't got the newest key (away when it changed, a new device, a member let
/// back) asks for it (`k?`, with its inbox); a member's device that has it answers with a box for that inbox and the
/// signed header. The key in a box is taken only where it matches the commitment in a header signed by the owner or an
/// admin, so nobody can hand out a key of their own making.
class CircleKeys {
  CircleKeys({required FsStore secrets, String? device})
      : _secrets = secrets,
        device = device != null && RegExp(r'^[0-9a-f]{32}$').hasMatch(device) ? device : NetCrypto.hex(NetCrypto.randomBytes(16));

  /// Ready at once, kept in memory: for a test.
  factory CircleKeys.fresh({String? device}) => CircleKeys(secrets: MemoryFsStore(), device: device)
    .._inbox = NetKeys.generate()
    .._inboxKem = MlKem768.generate().seed
    .._inboxMade = DateTime.now().millisecondsSinceEpoch
    .._loaded = true;

  /// The app's own, set by Circles as it starts; HangoutRoom seals a circle space's chat with it.
  static CircleKeys? app;

  /// Whether this device takes part in circle keys at all: holds an inbox and says it, takes a key handed to it, asks
  /// for one it lacks, and opens and seals what a circle's newest key covers. On since 2026-11-26 (GMFB-26, step 1 of
  /// docs/FORWARD_SECRECY.md's "Switching it on"), so that by the time keys are made every device that has updated can
  /// read them. Off, every circle is sealed with its seed's keys and nothing of this is said in its rooms, as before.
  static bool enabled = true;

  /// Whether this device makes a circle a new key when someone is put out of it ([Circles.rotateKey]). Off: while
  /// builds from before [enabled] are about, a new key would lock them out of the circle at its first removal, and
  /// that can't be undone for a circle. On since 0.13.13 (GMFB-26 step 3; Matt, 2026-12-04: "switch on next
  /// release"): a build from before [enabled] came on (2026-11-26) is locked out of a circle at its first removal.
  static bool makes = true;

  /// Whether this device, as a circle's owner or an admin, makes the circle a new key when its newest is
  /// [renewEveryFor] old and something has been said under it since ([renewDue], [Circles.lookRenewKeys]; Matt,
  /// 2026-12-05, of "Keys heal after a device is broken into": "Yes, B5 next"). With it, a copy of a member's device
  /// reads what is said in the circle only until the next new key after its inbox was made anew ([renewInbox]), at
  /// most a week or so, where until now it read until someone was put out. On since 2026-12-06 (Matt: "Turn on B5");
  /// built off and staged as [makes] was, since the first new key a circle has locks out of it every build from before
  /// [enabled] (2026-11-26), and with this every circle where anything is said gets one within a week.
  static bool renews = true;

  /// Whether this device seals what it writes to a circle's Files space's log under the circle's newest key, as its
  /// chat is (D10, Matt, 2026-12-06, of "Keys heal after a device is broken into"; step 4 of docs/FORWARD_SECRECY.md's
  /// "Switching it on"). Each file's own key and its small picture travel in its log entry, so someone put out, who
  /// still holds the seed, can't open the entries written after and so neither the files added after. Every build
  /// with this opens entries either way, under any key of the circle it holds, old ones too, so files from before
  /// stay readable. Built off and staged as [makes] was, since builds from before this (before 0.13.23) can't open an
  /// entry under an epoch's key and so don't see files added to a circle's Files space after its first key. On since
  /// 2026-12-06 (Matt: "Turn them on").
  static bool files = true;

  final FsStore _secrets;

  /// Which of its identity's devices this is (HubCarrier.device): boxes are sealed per device.
  String device;

  /// This device's key pair for boxes: new keys are sealed to its public half. A new one every [inboxRenewEvery]
  /// ([renewInbox]), said in every circle's room.
  late NetKeys _inbox;

  /// When [_inbox] was made (ms, by [clock]).
  int _inboxMade = 0;

  /// The seed of the ML-KEM-768 key pair beside [_inbox] (docs/POST_QUANTUM.md, "Circles"): made with it, renewed with
  /// it, kept with it in the secrets store and never in a backup. A key handed to an inbox that says its ML-KEM key is
  /// sealed with both secrets, so a quantum computer that later breaks P-256 still can't open the box it recorded.
  late Uint8List _inboxKem;

  /// The ML-KEM key pairs made from seeds, by the seed's hex: making one is the slow part.
  final Map<String, MlKemKeyPair> _kemPairs = {};
  MlKemKeyPair _kemOf(Uint8List seed) => _kemPairs[NetCrypto.hex(seed)] ??= MlKem768.keyPairFromSeed(seed);

  /// Whether this device says its inbox's ML-KEM key, so keys handed to it are sealed post-quantum: the device's
  /// Encryption method (Settings › Security), Post-quantum by default (Net.postQuantumIn). Set by Net as it starts
  /// and when it is changed. Whatever it is, boxes this device makes for others are post-quantum wherever their inbox
  /// says an ML-KEM key, as one side's choice covers both for friends.
  static bool postQuantum = true;

  /// The inboxes this device had before [_inbox], each with when it was put away (ms) and its ML-KEM seed: a box sealed
  /// to one before its members heard of the new one (an admin who hadn't yet, a box the relay kept) still opens, for
  /// [inboxKeepFor].
  final List<({NetKeys keys, Uint8List? kem, int retired})> _oldInboxes = [];

  /// How often a device makes a new inbox (Matt, 2026-12-05, of "Keys heal after a device is broken into": "Yes, B4
  /// next"). Someone who copied a device holds its inbox, so every key a circle makes afterwards is boxed to them too,
  /// for as long as the device keeps it: until now, until it signed out. Once its members have heard the new one, keys
  /// made after are boxed to that, which the copy doesn't hold.
  static const inboxRenewEvery = Duration(days: 7);

  /// How long an inbox put away is kept, to open boxes still on their way to it: as long as forward secrecy keeps a
  /// prekey (ForwardSecrecy.keepFor), the relay's month of a room and a week of margin.
  static const inboxKeepFor = Duration(days: 38);

  /// Told each time this device makes a new inbox: every circle's room says it ([Circles]).
  final _renewed = StreamController<void>.broadcast();
  Stream<void> get renewed => _renewed.stream;

  bool _loaded = false;
  bool get loaded => _loaded;

  /// The headers heard and believed, by circle seed.
  final Map<String, List<CircleEpoch>> _epochs = {};

  /// The epochs' keys this device holds, by circle seed, then `epoch:tag`.
  final Map<String, Map<String, Uint8List>> _keys = {};

  /// The newest epoch each circle's manifest says it has (`ke`, CircleManifest.keyEpoch), by seed: what a device that
  /// has heard no header yet (a brand-new one, before the room's kept `rk` reaches it) knows from the manifest it has
  /// to have to see the circle's spaces at all. It seals nothing in them until it holds that epoch's key ([lacking]).
  final Map<String, int> _hinted = {};

  /// When this device learned of a newer epoch of each circle than it knew before (ms, by [clock]), by seed: for
  /// [graceAfterChange]. In memory only: after a restart nothing is in its grace.
  final Map<String, int> _learned = {};

  /// How long after this device learns of a newer epoch it still takes what is sealed under an older key, or the
  /// seed's: what members said in the moments before they heard of the change was on its way. Past it, a packet under
  /// a key older than the newest known is [stale]: whoever was put out holds those keys, so it may be theirs.
  static const graceAfterChange = Duration(minutes: 2);

  /// The time, in ms: a test sets its own.
  int Function() clock = () => DateTime.now().millisecondsSinceEpoch;
  Future<void> _writing = Future.value();

  /// When a message was last said in each circle's spaces, as this device sent or heard it ([noteSaid]; ms, by
  /// [clock]), by seed: a key that nothing has been said under since it was made isn't made anew ([renewDue]). Kept,
  /// written at most once an hour for this alone.
  final Map<String, int> _said = {};
  final Map<String, int> _saidKept = {};

  /// When this device last said its inbox in each circle's room to be kept by the relay (ms): once a day at most, else
  /// live, so its 300 kept packets aren't filled with inboxes (review finding 8).
  final Map<String, int> _keptInbox = {};

  /// Told the seed of a circle whose newest key this device lacks and needs (a space's packet it couldn't open), so its
  /// room asks for it.
  void Function(String seed)? onMissing;

  /// The seed of each circle a key was taken for: what waited for it (posts, packets) goes on.
  final _taken = StreamController<String>.broadcast();
  Stream<String> get taken => _taken.stream;

  /// The highest epoch there may be: the header's field is 32 bits.
  static const epochMost = 0xffff0000;

  /// The name all of this is kept under in the secrets store.
  static const secretsName = 'circle_keys';

  // What a packet sealed under an epoch's key starts with, and how long its head is: the mark, the epoch, the tag.
  static final _magic = utf8.encode('GE1');
  static const _head = 3 + 4 + 4;

  /// The most boxes said in one message: each is about 240 bytes as JSON (1,700 post-quantum), and a packet on the hub
  /// at most 64 KB.
  static const boxesPerMessage = 200;

  /// About how many bytes of boxes go in one message: room left in a 64 KB packet for its header and sealing, and 200
  /// P-256 boxes (247 bytes each) as before.
  static const boxBytesPerMessage = 50000;

  /// The most member devices a new key is boxed post-quantum for: past it, every box is P-256 alone, as before. At
  /// 2,000 that is about 3.4 MB in some 70 messages the relay keeps in the circle's room; at 10,000 it would be some 350,
  /// more than the room keeps.
  static const pqBoxesMost = 2000;

  Uint8List get inboxKey => _inbox.public;

  /// Reads what is kept: this device's name and inbox, and each circle's headers and keys. A first run makes the
  /// inbox and keeps it.
  Future<void> load() async {
    final kept = await _secrets.read(secretsName);
    _epochs.clear();
    _keys.clear();
    _hinted.clear();
    _said.clear();
    _saidKept.clear();
    NetKeys? inbox;
    Uint8List? kem;
    if (kept != null && kept.isNotEmpty) {
      final j = jsonDecode(kept) as Map;
      if (j['d'] is String && RegExp(r'^[0-9a-f]{32}$').hasMatch(j['d'] as String)) device = j['d'] as String;
      if (j['i'] is String && (j['i'] as String).length == 64) inbox = NetKeys.fromScalar(NetCrypto.unhex(j['i'] as String));
      if (j['iq'] is String && (j['iq'] as String).length == MlKem768.seedBytes * 2) kem = NetCrypto.unhex(j['iq'] as String);
      // Kept by a build from before inboxes were renewed: counted from now, so devices that update don't all make a new
      // one at once.
      _inboxMade = j['im'] is int ? j['im'] as int : clock();
      _oldInboxes.clear();
      for (final o in (j['io'] as List? ?? const [])) {
        if (o is Map && o['s'] is String && (o['s'] as String).length == 64 && o['r'] is int) {
          final q = o['q'] is String && (o['q'] as String).length == MlKem768.seedBytes * 2 ? NetCrypto.unhex(o['q'] as String) : null;
          _oldInboxes.add((keys: NetKeys.fromScalar(NetCrypto.unhex(o['s'] as String)), kem: q, retired: o['r'] as int));
        }
      }
      for (final e in ((j['c'] as Map?) ?? const {}).entries) {
        final seed = '${e.key}', v = e.value;
        if (v is! Map) continue;
        _epochs[seed] = [for (final h in (v['h'] as List? ?? const [])) ?CircleEpoch.fromJson(h)];
        _keys[seed] = {for (final k in ((v['k'] as Map?) ?? const {}).entries) if (k.value is String && (k.value as String).length == 64) '${k.key}': NetCrypto.unhex(k.value as String)};
      }
      for (final e in ((j['ik'] as Map?) ?? const {}).entries) {
        if (e.value is int) _keptInbox['${e.key}'] = e.value as int;
      }
      for (final e in ((j['ss'] as Map?) ?? const {}).entries) {
        if (e.value is int) _said['${e.key}'] = _saidKept['${e.key}'] = e.value as int;
      }
      for (final e in ((j['kh'] as Map?) ?? const {}).entries) {
        if (e.value is int && (e.value as int) >= 1 && (e.value as int) <= epochMost) _hinted['${e.key}'] = e.value as int;
      }
    }
    final made = inbox == null;
    _inbox = inbox ?? NetKeys.generate();
    if (made) _inboxMade = clock();
    // An inbox kept by a build from before post-quantum gets its ML-KEM key now, kept before it is ever said.
    final kemMade = made || kem == null;
    _inboxKem = made ? MlKem768.generate().seed : kem ?? MlKem768.generate().seed;
    _loaded = true;
    if (kemMade || _dropOldInboxes()) await _save();
  }

  /// Keeps everything, as [load] reads it; writes go one after another.
  Future<void> _save() {
    final text = jsonEncode({
      'd': device,
      'i': NetCrypto.hex(_inbox.scalar),
      'iq': NetCrypto.hex(_inboxKem),
      'im': _inboxMade,
      'io': [
        for (final o in _oldInboxes) {'s': NetCrypto.hex(o.keys.scalar), 'r': o.retired, if (o.kem != null) 'q': NetCrypto.hex(o.kem!)},
      ],
      'c': {
        for (final seed in {..._epochs.keys, ..._keys.keys})
          seed: {
            'h': [for (final h in _epochs[seed] ?? const <CircleEpoch>[]) h.toJson()],
            'k': {for (final k in (_keys[seed] ?? const <String, Uint8List>{}).entries) k.key: NetCrypto.hex(k.value)},
          },
      },
      'ik': _keptInbox,
      'kh': _hinted,
      'ss': _said,
    });
    return _writing = _writing.catchError((_) {}).then((_) => _secrets.write(secretsName, text));
  }

  /// Everything written, for a test.
  Future<void> flushed() => _writing;

  // --- where a circle stands ------------------------------------------------------------------------------------------

  /// The headers of [seed]'s circle taken. A header is judged as it is taken (its signer may change the circle then)
  /// and stays believed after, even if its signer stops being an admin (second review, B1): dropping it would have
  /// this device fall back to an older key, or the seed's, which someone put out holds. A newer epoch supersedes it.
  Iterable<CircleEpoch> _trusted(String seed) => _epochs[seed] ?? const <CircleEpoch>[];

  /// The names of headers this device made itself (`seed:epoch:tag`): only their maker changes the key again when two
  /// admins changed it at once (B3).
  final Set<String> _madeHere = {};

  /// The epochs this device has changed the key again for, after two admins changed it at once: once each (B3).
  final Set<String> _againFor = {};

  /// Whether this device should change [seed]'s circle's key again: two believed headers name its newest epoch, one of
  /// them this device's and not the one that wins (the lower commitment), and it hasn't done so for this epoch yet.
  bool shouldChangeAgain(String seed) {
    final n = newest(seed);
    if (n == null || !split(seed)) return false;
    final lost = _trusted(seed).any((h) => h.epoch == n.epoch && h.commit != n.commit && _madeHere.contains('$seed:${h.name}'));
    return lost && !_againFor.contains('$seed:${n.epoch}');
  }

  /// Notes that this device is changing [seed]'s circle's key again for its newest epoch.
  void changingAgain(String seed) {
    final n = newest(seed);
    if (n != null) _againFor.add('$seed:${n.epoch}');
  }

  /// The newest epoch of [seed]'s circle this device holds the key of; null for none (the seed's own keys).
  CircleEpoch? current(String seed) {
    final held = _keys[seed] ?? const {};
    CircleEpoch? best;
    for (final h in _trusted(seed)) {
      if (!held.containsKey(h.name)) continue;
      if (best == null || h.epoch > best.epoch || (h.epoch == best.epoch && h.commit.compareTo(best.commit) < 0)) best = h;
    }
    return best;
  }

  /// The newest epoch of [seed]'s circle heard of, held or not.
  CircleEpoch? newest(String seed) {
    CircleEpoch? best;
    for (final h in _trusted(seed)) {
      if (best == null || h.epoch > best.epoch || (h.epoch == best.epoch && h.commit.compareTo(best.commit) < 0)) best = h;
    }
    return best;
  }

  /// The number of the newest epoch of [seed]'s circle known: from a header taken, or its manifest ([hint]); 0 for none.
  int known(String seed) => math.max(newest(seed)?.epoch ?? 0, _hinted[seed] ?? 0);

  /// Whether a newer epoch of [seed]'s circle is known than this device holds the key of: it should ask.
  bool lacking(String seed) {
    final k = known(seed);
    if (k == 0) return false;
    final c = current(seed);
    return c == null || k > c.epoch;
  }

  /// [seed]'s circle's manifest says its newest epoch is [epoch] (CircleManifest.keyEpoch, signed by the owner or an
  /// admin): known from now on, so a device that has heard no header yet seals nothing under the seed's key and asks
  /// for the key. True where it is newer than this device knew.
  bool hint(String seed, int epoch) {
    if (epoch < 1 || epoch > epochMost || epoch <= (_hinted[seed] ?? 0)) return false;
    final before = known(seed);
    _hinted[seed] = epoch;
    unawaited(_save());
    if (epoch <= before) return false;
    _learned[seed] = clock();
    return true;
  }

  /// Whether what is sealed under [epoch] (0: the seed's key, the old way) is too old to take in [seed]'s circle now: a
  /// newer epoch is known, and this device learned of it more than [graceAfterChange] ago. Its sender may be someone
  /// put out, who holds the seed and every key before the change. A member on a build from before seals the old way
  /// always, and is not heard after a change until they update.
  bool stale(String seed, int epoch) {
    final k = known(seed);
    if (epoch >= k) return false;
    final learned = _learned[seed];
    return learned == null || clock() - learned > graceAfterChange.inMilliseconds;
  }

  /// Whether two believed headers name the newest epoch of [seed]'s circle with different keys: two admins changed it
  /// at once (finding 7). The owner or an admin changes it again.
  bool split(String seed) {
    final n = newest(seed);
    if (n == null) return false;
    return _trusted(seed).any((h) => h.epoch == n.epoch && h.commit != n.commit);
  }

  /// Whether this device should say its inbox in [seed]'s circle's room to be kept: not in the last day, or not since
  /// it made the one it has.
  bool keepInboxNow(String seed) {
    final last = _keptInbox[seed];
    return last == null || last < _inboxMade || clock() - last > const Duration(days: 1).inMilliseconds;
  }

  /// This device said its inbox in [seed]'s circle's room to be kept, now.
  void keptInbox(String seed) {
    _keptInbox[seed] = clock();
    unawaited(_save());
  }

  /// When this device's inbox was made (ms), for a test.
  int get inboxMade => _inboxMade;

  /// The inboxes put away and still kept, for a test.
  int get oldInboxes => _oldInboxes.length;

  /// Makes a new inbox where the one held is [inboxRenewEvery] old (or made, by its clock, more than a day ahead), the
  /// old one kept for [inboxKeepFor] to open boxes on their way to it; lets go of those past it. True where a new one
  /// was made: it is to be said in every circle's room ([renewed]).
  bool renewInbox() {
    if (!_loaded) return false;
    final now = clock();
    final due = now - _inboxMade >= inboxRenewEvery.inMilliseconds || _inboxMade > now + const Duration(days: 1).inMilliseconds;
    final dropped = _dropOldInboxes();
    if (!due) {
      if (dropped) unawaited(_save());
      return false;
    }
    _oldInboxes.add((keys: _inbox, kem: _inboxKem, retired: now));
    _inbox = NetKeys.generate();
    _inboxKem = MlKem768.generate().seed;
    _inboxMade = now;
    unawaited(_save());
    _renewed.add(null);
    return true;
  }

  /// Lets go of the inboxes put away more than [inboxKeepFor] ago; true where any went.
  bool _dropOldInboxes() {
    final now = clock(), before = _oldInboxes.length;
    _oldInboxes.removeWhere((o) => now - o.retired >= inboxKeepFor.inMilliseconds);
    if (_oldInboxes.length != before) _kemPairs.removeWhere((seed, _) => seed != NetCrypto.hex(_inboxKem) && !_oldInboxes.any((o) => o.kem != null && NetCrypto.hex(o.kem!) == seed));
    return _oldInboxes.length != before;
  }

  /// A packet of [seed]'s circle came under a key this device lacks: its room asks.
  void missing(String seed) => onMissing?.call(seed);

  /// Forgets [seed]'s circle: left.
  Future<void> forget(String seed) async {
    _learned.remove(seed);
    _said.remove(seed);
    _saidKept.remove(seed);
    final had = (_epochs.remove(seed) != null) | (_hinted.remove(seed) != null);
    if (_keys.remove(seed) == null && !had && _keptInbox.remove(seed) == null) return;
    _keptInbox.remove(seed);
    await _save();
  }

  /// Forgets every circle's keys and makes a new inbox: signing out.
  Future<void> wipe() async {
    _epochs.clear();
    _keys.clear();
    _keptInbox.clear();
    _hinted.clear();
    _learned.clear();
    _said.clear();
    _saidKept.clear();
    _oldInboxes.clear();
    _kemPairs.clear();
    _inbox = NetKeys.generate();
    _inboxKem = MlKem768.generate().seed;
    _inboxMade = clock();
    await _save();
  }

  // --- a new key on a schedule ---------------------------------------------------------------------------------------

  /// How often a circle with [devices] member devices heard (their inboxes) is given a new key ([renews]): weekly up to
  /// 1,000, every two weeks up to 10,000, monthly past that. Each new key is a box for each device, kept by the relay,
  /// made on the admin's device on an isolate of its own: about 1,700 bytes post-quantum (an EC key and an ML-KEM
  /// encapsulation), about 240 on P-256 alone (an older build, or past [pqBoxesMost] devices). So 1,000 devices are
  /// about 1.7 MB in some 35 kept messages a week; 2,000 about 3.4 MB in 70 every two weeks; 10,000, on P-256, about
  /// 2.4 MB in 50 every two weeks. Before post-quantum (0.13.24) it was weekly up to 2,000, at about 480 KB.
  static Duration renewEveryFor(int devices) => devices <= 1000
      ? const Duration(days: 7)
      : devices <= 10000
          ? const Duration(days: 14)
          : const Duration(days: 30);

  /// Notes that a message was said in one of [seed]'s circle's spaces now, sent from here or heard as it came
  /// (HangoutRoom: a message, not what a space says of itself, its catching up, presence or typing, nor a message read
  /// again from what the relay kept).
  void noteSaid(String seed) {
    final now = clock();
    _said[seed] = now;
    if (now - (_saidKept[seed] ?? 0) > const Duration(hours: 1).inMilliseconds) {
      _saidKept[seed] = now;
      unawaited(_save());
    }
  }

  /// Whether this device should give [seed]'s circle a new key now, on the schedule ([renews]): something has been
  /// said under its newest key since it was made, and that key is [renewEveryFor] old for its [devices], plus [wait]
  /// (this device's turn among the owner and admins here, so they don't all make one at once; two at once settle as
  /// any two do, [shouldChangeAgain]). Not while two keys of one epoch are being settled. The caller checks that this
  /// device may change the circle.
  bool renewDue(String seed, {required int devices, Duration wait = Duration.zero}) {
    if (!renews || !makes || split(seed)) return false;
    final said = _said[seed];
    if (said == null) return false;
    final n = newest(seed);
    // A circle that has never had a key of its own: its first, [wait] after something was said.
    if (n == null) return clock() - said >= wait.inMilliseconds;
    if (said <= n.at) return false;
    return clock() - n.at >= renewEveryFor(devices).inMilliseconds + wait.inMilliseconds;
  }

  // --- inboxes ----------------------------------------------------------------------------------------------------------

  /// What a device's identity signs to say an inbox is its own: the circle, the device and the inbox's key.
  static List<int> inboxMessage(String seed, String device, List<int> inbox) => utf8.encode('ghost-circle inbox v1|$seed|$device|${NetCrypto.hex(inbox)}');

  /// What a device's identity signs to say an inbox's ML-KEM key is its own too: the inbox's message and the
  /// key's SHA-256, so it can't be said beside someone else's inbox.
  static List<int> inboxPqMessage(String seed, String device, List<int> inbox, List<int> kem) =>
      utf8.encode('ghost-circle inbox pq1|$seed|$device|${NetCrypto.hex(inbox)}|${NetCrypto.hex(NetCrypto.sha256(kem))}');

  /// What this device says in [seed]'s circle's room so that a new key can be sealed to it: its inbox, signed by
  /// [signer] (its identity); with [postQuantum], its ML-KEM key (`q`) besides, signed with the inbox (`sq`). A build
  /// from before reads `k`, `d`, `b` and `sig` as ever and passes the rest over.
  Future<Map<String, Object?>> inboxSaid(String seed, NetSigner signer) async {
    final kem = _kemOf(_inboxKem).encapsulationKey;
    return {
      't': 'ik',
      'k': NetCrypto.hex(signer.publicKey),
      'd': device,
      'b': NetCrypto.hex(_inbox.public),
      'sig': NetCrypto.hex(await signer.sign(inboxMessage(seed, device, _inbox.public))),
      if (postQuantum) 'q': base64Encode(kem),
      if (postQuantum) 'sq': NetCrypto.hex(await signer.sign(inboxPqMessage(seed, device, _inbox.public, kem))),
    };
  }

  /// The inbox [said] in [seed]'s circle's room by [from] (as the relay stamped it), where it is theirs; null otherwise.
  /// Its ML-KEM key where one is said, signed with it and fit to seal to (FIPS 203's check); without, an inbox all the
  /// same, boxed on P-256 alone.
  static CircleInbox? inboxOf(String seed, String from, Object? said) {
    if (said is! Map) return null;
    final k = said['k'], d = said['d'], b = said['b'], sig = said['sig'];
    if (k is! String || d is! String || b is! String || sig is! String) return null;
    if (!RegExp(r'^0[23][0-9a-f]{64}$').hasMatch(k) || !RegExp(r'^[0-9a-f]{32}$').hasMatch(d) || !RegExp(r'^0[23][0-9a-f]{64}$').hasMatch(b) || sig.length != 128) return null;
    final key = NetCrypto.unhex(k), inbox = NetCrypto.unhex(b);
    if (NetCrypto.idOf(key) != from) return null;
    if (!NetCrypto.verifyOnce(key, inboxMessage(seed, d, inbox), NetCrypto.unhex(sig))) return null;
    Uint8List? kem;
    final q = said['q'], sq = said['sq'];
    if (q is String && sq is String && sq.length == 128 && RegExp(r'^[0-9a-f]+$').hasMatch(sq)) {
      try {
        final ek = base64Decode(q);
        if (kemFits(ek) && NetCrypto.verifyOnce(key, inboxPqMessage(seed, d, inbox, ek), NetCrypto.unhex(sq))) kem = ek;
      } catch (_) {}
    }
    return CircleInbox(id: from, device: d, key: inbox, kem: kem);
  }

  /// Whether [ek] is an ML-KEM-768 encapsulation key FIPS 203 (section 7.2) lets a sender use: 1,184 bytes, and each of
  /// its 768 twelve-bit numbers below q (3329). One that fails is not taken, so sealing never meets it.
  static bool kemFits(Uint8List ek) {
    if (ek.length != MlKem768.encapsulationKeyBytes) return false;
    for (var i = 0; i < 1152; i += 3) {
      final a = ek[i] | (ek[i + 1] & 0x0f) << 8, b = ek[i + 1] >> 4 | ek[i + 2] << 4;
      if (a >= 3329 || b >= 3329) return false;
    }
    return true;
  }

  // --- a new key --------------------------------------------------------------------------------------------------------

  /// The commitment to an epoch's [key] that its header carries: an HMAC under the key, naming the circle and the
  /// epoch. A key that came in a box is checked against it.
  static String commitOf(String seed, int epoch, List<int> key) => NetCrypto.hex(NetCrypto.hmac(key, utf8.encode('ghost-circle commit v1|$seed|$epoch')));

  /// A new key for [c], one epoch past the newest heard of, signed by [signer] (the owner or an admin), held here, and
  /// the messages that hand it to each of [to] (boxes, [boxesPerMessage] to a message): the first `rk`, any more `kb`.
  /// Null where [signer] may not change [c].
  Future<List<Map<String, Object?>>?> rotate(Circle c, NetSigner signer, Iterable<CircleInbox> to) async {
    if (!c.manifest.canSign(signer.id)) return null;
    // Past any epoch known, its manifest's too: a device that holds no header yet makes none that clashes.
    final epoch = known(c.seed) + 1;
    if (epoch > epochMost) return null;
    final key = NetCrypto.randomBytes(32);
    final unsigned = CircleEpoch(seed: c.seed, epoch: epoch, commit: commitOf(c.seed, epoch, key), by: signer.id, byKey: NetCrypto.hex(signer.publicKey), at: clock(), sig: '', gv: c.manifest.grantsVersion);
    final header = unsigned.withSig(NetCrypto.hex(await signer.sign(unsigned.signed)));
    (_epochs[c.seed] ??= []).add(header);
    (_keys[c.seed] ??= {})[header.name] = key;
    _learned[c.seed] = clock();
    _madeHere.add('${c.seed}:${header.name}');
    unawaited(_save());
    // Each box is an EC key made and multiplied, and an ML-KEM encapsulation where post-quantum: built on an isolate of
    // their own, off the screens' (finding 9). Post-quantum only up to [pqBoxesMost] devices (the relay's room).
    final inboxes = [for (final i in to) if (!(i.id == signer.id && i.device == device)) i];
    final boxes = await _boxesAway(c.key, c.seed, header, key, inboxes, pq: inboxes.length <= pqBoxesMost);
    return messagesOf(header, boxes);
  }

  /// [boxes] put into messages: the first `rk`, any more `kb`, each at most [boxesPerMessage] boxes and about
  /// [boxBytesPerMessage] of them (a post-quantum box is about 1,700 bytes, a P-256 one about 240).
  static List<Map<String, Object?>> messagesOf(CircleEpoch header, List<Map<String, Object?>> boxes) {
    final out = <Map<String, Object?>>[];
    var batch = <Map<String, Object?>>[];
    var bytes = 0;
    void put() {
      out.add({'t': out.isEmpty ? 'rk' : 'kb', 'h': header.toJson(), 'x': batch});
      batch = [];
      bytes = 0;
    }

    for (final b in boxes) {
      final size = jsonEncode(b).length + 1;
      if (batch.isNotEmpty && (batch.length >= boxesPerMessage || bytes + size > boxBytesPerMessage)) put();
      batch.add(b);
      bytes += size;
    }
    if (batch.isNotEmpty || out.isEmpty) put();
    return out;
  }

  /// The newest key held for [c], boxed for [to] alone, with its signed header: an answer to `k?`. Null where none.
  Map<String, Object?>? handOn(Circle c, CircleInbox to) {
    final all = handOnSince(c, to, (current(c.seed)?.epoch ?? 1) - 1);
    return all.isEmpty ? null : all.last;
  }

  /// Every key held for [c] after epoch [since] (the asker's newest), oldest first, each boxed for [to] with its signed
  /// header: so a device away through several changes reads what was said in each (finding 4).
  ///
  /// [after] (ms): only epochs whose header was made after it, for someone kicked who came back, so they read nothing
  /// from while they were out (B9).
  List<Map<String, Object?>> handOnSince(Circle c, CircleInbox to, int since, {int after = 0}) {
    final held = _keys[c.seed] ?? const {};
    final out = <Map<String, Object?>>[];
    final list = _trusted(c.seed).where((h) => h.epoch > since && h.at > after && held.containsKey(h.name)).toList()..sort((a, b) => a.epoch.compareTo(b.epoch));
    for (final h in list) {
      final box = CircleKeys.box(c.key, c.seed, h, held[h.name]!, to);
      if (box != null) out.add({'t': 'kb', 'h': h.toJson(), 'x': [box]});
    }
    return out;
  }

  /// What a box's key is bound to: the circle, the epoch and its commitment, and the one device it is for.
  static List<int> _boxInfo(String seed, CircleEpoch h, String id, String device) => utf8.encode('ghost-circle box v1|$seed|${h.epoch}|${h.commit}|$id|$device');

  /// What a post-quantum box's key is bound to: the same, and the SHA-256 of its ML-KEM ciphertext, so the ciphertext
  /// can't be swapped.
  static List<int> _boxPqInfo(String seed, CircleEpoch h, String id, String device, List<int> ciphertext) =>
      utf8.encode('ghost-circle box pq1|$seed|${h.epoch}|${h.commit}|$id|$device|${NetCrypto.hex(NetCrypto.sha256(ciphertext))}');

  /// An epoch's [key] sealed to one device's inbox: a key pair made for this box alone agrees a secret with the inbox,
  /// and the box carries its public half (`o`) with the sealed key (`s`). Where the inbox says an ML-KEM key and [pq],
  /// an encapsulation to it gives a second secret, both go into the box's key, and its ciphertext goes too (`c`): such
  /// a box opens only with both of the inbox's private keys. Null where the inbox's key is no key.
  static Map<String, Object?>? box(Uint8List circleKey, String seed, CircleEpoch h, Uint8List key, CircleInbox to, {bool pq = true}) {
    final once = NetKeys.generate();
    final shared = NetCrypto.agree(once, to.key);
    if (shared == null) return null;
    final kem = pq && to.kem != null ? MlKem768.encapsulate(to.kem!) : null;
    final k = kem == null
        ? NetCrypto.hkdf(salt: circleKey, ikm: shared, info: _boxInfo(seed, h, to.id, to.device))
        : NetCrypto.hkdf(salt: circleKey, ikm: [...shared, ...kem.sharedSecret], info: _boxPqInfo(seed, h, to.id, to.device, kem.ciphertext));
    return {
      'i': to.id,
      'd': to.device,
      'o': NetCrypto.hex(once.public),
      if (kem != null) 'c': base64Encode(kem.ciphertext),
      's': base64Encode(NetCrypto.seal(k, key)),
    };
  }

  /// Whether boxes are built on an isolate of their own.
  static bool offThread = true;

  /// A box for each of [to], built off the screens' isolate where there is more than one.
  static Future<List<Map<String, Object?>>> _boxesAway(Uint8List circleKey, String seed, CircleEpoch h, Uint8List key, List<CircleInbox> to, {bool pq = true}) async {
    List<Map<String, Object?>> make() => [for (final i in to) ?box(circleKey, seed, h, key, i, pq: pq)];
    if (!offThread || to.length < 2) return make();
    return runAside(make);
  }

  /// Takes an `rk` or `kb` heard in [c]'s room by this device's identity [me]: the header where the owner or an admin
  /// signed it, and the key in this device's box where it matches the header. True where a key was taken.
  bool take(Circle c, String me, Map said) {
    final h = CircleEpoch.fromJson(said['h']);
    if (h == null || h.seed != c.seed || !h.trusted(c.manifest)) return false;
    // Any epoch up to [epochMost] is taken as known (B4): a device far behind knows it lacks the newest and seals
    // nothing until it has it, rather than refusing the header and sealing with the seed's key.
    final known = _epochs[c.seed] ??= [];
    var changed = false;
    if (!known.any((x) => x.name == h.name && x.commit == h.commit)) {
      if (h.epoch > this.known(c.seed)) _learned[c.seed] = clock();
      known.add(h);
      changed = true;
    }
    var took = false;
    if (!(_keys[c.seed]?.containsKey(h.name) ?? false)) {
      for (final b in (said['x'] is List ? said['x'] as List : const [])) {
        if (b is! Map || b['i'] != me || b['d'] != device || b['o'] is! String || b['s'] is! String) continue;
        // The inbox held, then those put away and still kept, newest first: sealed by a member who hadn't yet heard of
        // the new one, or kept by the relay from before it.
        final now = clock();
        Uint8List? ciphertext;
        try {
          ciphertext = b['c'] is String ? base64Decode(b['c'] as String) : null;
        } catch (_) {
          continue;
        }
        if (ciphertext != null && ciphertext.length != MlKem768.ciphertextBytes) continue;
        for (final (inbox, kemSeed) in [(_inbox, _inboxKem), for (final o in _oldInboxes.reversed) if (now - o.retired < inboxKeepFor.inMilliseconds) (o.keys, o.kem)]) {
          try {
            final shared = NetCrypto.agree(inbox, NetCrypto.unhex(b['o'] as String));
            if (shared == null) continue;
            // Post-quantum: both secrets, the ML-KEM one from the inbox's own key (implicit rejection: a wrong one
            // gives a secret that opens nothing, never an error).
            if (ciphertext != null && kemSeed == null) continue;
            final k = ciphertext == null
                ? NetCrypto.hkdf(salt: c.key, ikm: shared, info: _boxInfo(c.seed, h, me, device))
                : NetCrypto.hkdf(
                    salt: c.key,
                    ikm: [...shared, ...MlKem768.decapsulate(_kemOf(kemSeed!).decapsulationKey, ciphertext)],
                    info: _boxPqInfo(c.seed, h, me, device, ciphertext),
                  );
            final key = NetCrypto.open(k, base64Decode(b['s'] as String));
            // Only the key the header's signer committed to: nobody else's.
            if (key == null || key.length != 32 || commitOf(c.seed, h.epoch, key) != h.commit) continue;
            (_keys[c.seed] ??= {})[h.name] = key;
            took = changed = true;
            break;
          } catch (_) {}
        }
        if (took) break;
      }
    }
    if (changed) unawaited(_save());
    // Told on any change, so what waits for the key goes as soon as nothing newer is lacking (B5).
    if (changed) _taken.add(c.seed);
    return took;
  }

  // --- sealing --------------------------------------------------------------------------------------------------------

  /// The key things are sealed under in an epoch: made from the epoch's key and the seed's own key for the room
  /// ([base]), apart for each purpose and epoch.
  static Uint8List _keyFor(List<int> epochKey, List<int> base, String purpose, int epoch) => NetCrypto.hkdf(salt: epochKey, ikm: base, info: utf8.encode('ghost-circle epoch v1|$purpose|$epoch'));

  /// What is authenticated beside the sealed bytes: the packet's head and the purpose, so neither can be changed.
  static Uint8List _aad(List<int> head, String purpose) => Uint8List.fromList([...head, ...utf8.encode('|$purpose')]);

  /// [clear] sealed for [seed]'s circle with the newest key held, from [base] (the seed's own key for this room) and
  /// [purpose] ('circle' its room, 'space' a space's chat); the old way, with [base] alone, where no epoch is held.
  /// Null where a newer epoch is known than this device holds: nothing is sealed under a key someone put out may hold
  /// (finding 3). The caller keeps it until the key comes ([taken]).
  Uint8List? seal(String seed, List<int> base, String purpose, List<int> clear) {
    if (lacking(seed)) return null;
    final h = current(seed);
    final epochKey = h == null ? null : _keys[seed]?[h.name];
    if (h == null || epochKey == null) return NetCrypto.seal(base, clear);
    final head = Uint8List(_head)
      ..setAll(0, _magic)
      ..buffer.asByteData().setUint32(3, h.epoch)
      ..setAll(7, NetCrypto.unhex(h.tag));
    final nonce = NetCrypto.randomBytes(12);
    return Uint8List.fromList([...head, ...nonce, ...FastGcm(_keyFor(epochKey, base, purpose, h.epoch)).seal(nonce, _aad(head, purpose), Uint8List.fromList(clear))]);
  }

  /// [bytes] opened for [seed]'s circle: under an epoch's key where it says one and this device holds it, or the old
  /// way with [base]. [unknown] where it was sealed under an epoch this device doesn't hold: it should ask. [stale]
  /// where it opened under a key older than the newest known, past the grace after the change ([stale]): the caller
  /// drops it, but for what the circle's room keeps under the seed's key on purpose (its manifest, inboxes, boxes).
  ({Uint8List? clear, bool unknown, bool stale}) open(String seed, List<int> base, String purpose, List<int> bytes) {
    final b = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    var unknown = false;
    if (b.length > _head + 28 && b[0] == _magic[0] && b[1] == _magic[1] && b[2] == _magic[2]) {
      final epoch = ByteData.sublistView(b, 3, 7).getUint32(0);
      final name = '$epoch:${NetCrypto.hex(b.sublist(7, 11))}';
      final epochKey = _keys[seed]?[name];
      if (epochKey != null) {
        final clear = FastGcm(_keyFor(epochKey, base, purpose, epoch)).open(Uint8List.sublistView(b, _head, _head + 12), _aad(b.sublist(0, _head), purpose), Uint8List.sublistView(b, _head + 12));
        if (clear != null) return (clear: clear, unknown: false, stale: stale(seed, epoch));
      } else {
        unknown = true;
      }
    }
    // The old way: what a build from before says, and the one in sixteen million sealed the old way that starts "GE1".
    final clear = NetCrypto.open(base, b);
    return (clear: clear, unknown: clear == null && unknown, stale: clear != null && stale(seed, 0));
  }
}

/// A member's device's inbox in a circle: who (their id), which device, its public key.
class CircleInbox {
  const CircleInbox({required this.id, required this.device, required this.key, this.kem});
  final String id;
  final String device;
  final Uint8List key;

  /// Its ML-KEM-768 encapsulation key, where it said one: what is handed to it is sealed post-quantum.
  final Uint8List? kem;
}

/// A circle's key epoch, as its owner or an admin signed it: which circle, its number, a commitment to its key, who
/// signed, when.
class CircleEpoch {
  const CircleEpoch({required this.seed, required this.epoch, required this.commit, required this.by, required this.byKey, required this.at, required this.sig, this.gv = 0});

  /// The circle's admin list generation (CircleManifest.grantsVersion) its signer could sign under when they made it
  /// (B1), signed with the rest.
  final int gv;
  final String seed;
  final int epoch;

  /// The commitment to the epoch's key ([CircleKeys.commitOf]), 64 hex characters.
  final String commit;

  /// Who signed it (their id), their public key in hex, when (ms since the epoch), and the signature in hex.
  final String by;
  final String byKey;
  final int at;
  final String sig;

  /// The commitment's first 4 bytes, as a sealed packet names its epoch's key.
  String get tag => commit.substring(0, 8);

  /// How this device keeps the key: `epoch:tag`.
  String get name => '$epoch:$tag';

  /// The bytes its signer signs: every field but the signature.
  List<int> get signed => utf8.encode('ghost-circle epoch v2|$seed|$epoch|$commit|$by|$byKey|$at|$gv');

  CircleEpoch withSig(String s) => CircleEpoch(seed: seed, epoch: epoch, commit: commit, by: by, byKey: byKey, at: at, sig: s, gv: gv);

  /// Whether it is signed by whom it says, and they may change the circle whose manifest is [m]: its owner or an admin.
  bool trusted(CircleManifest m) {
    try {
      final key = NetCrypto.unhex(byKey);
      return NetCrypto.idOf(key) == by && m.canSign(by) && NetCrypto.verifyOnce(key, signed, NetCrypto.unhex(sig));
    } catch (_) {
      return false;
    }
  }

  Map<String, Object> toJson() => {'s': seed, 'e': epoch, 'c': commit, 'by': by, 'k': byKey, 'at': at, 'sig': sig, 'gv': gv};

  static CircleEpoch? fromJson(Object? j) {
    if (j is! Map) return null;
    final s = j['s'], e = j['e'], c = j['c'], by = j['by'], k = j['k'], at = j['at'], sig = j['sig'];
    if (s is! String || e is! int || e < 1 || e > CircleKeys.epochMost || c is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(c) || by is! String || k is! String || at is! int || sig is! String || sig.length != 128) return null;
    return CircleEpoch(seed: s, epoch: e, commit: c, by: by, byKey: k, at: at, sig: sig, gv: j['gv'] is int ? j['gv'] as int : 0);
  }
}
