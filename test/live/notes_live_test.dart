// ignore_for_file: avoid_print
/// Notes, the one note on every device of an account (lib/notes/notes_doc.dart, packages/uplink_notes' line merge), over
/// Uplink's real relays: two devices of one new account on two relays, each running the app's own NotesDoc, its saves
/// carried as the app carries them (Net.sendMine: by the relay, and by the account's own room, lib/net/own_room.dart,
/// which is what reaches a device on another relay), and what comes from the other device heard as AppNotesPort hears
/// it (and its saying it is here has the note asked for).
///
///     UPLINK_LIVE=1 flutter test test/live/notes_live_test.dart
///
/// The end to end cases of test/notes_doc_test.dart, on the relays. It leaves nothing but what the account's own room
/// keeps for a month, under a room nobody else can name, of an account made here and never used again.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/hub_link.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/net/own_room.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/net/switchboard.dart';
import 'package:ghost_messaging/notes/notes_doc.dart';

import 'live_kit.dart';

/// A connection that says which of its account's devices it is as it signs in, and asks to be told which device sent
/// what (the hub's `stamp`), as the app does with HubCarrier.device: that name is one for the whole process, and this
/// test holds two devices of one account in one.
class _DeviceLink implements HubLink, HubLinkEnd {
  _DeviceLink(this._link, this._device);
  final HubLink _link;
  final String _device;

  @override
  int? get closeCode => switch (_link) {
    final HubLinkEnd end => end.closeCode,
    _ => null,
  };
  @override
  Stream<Object> get said => _link.said;
  @override
  void say(Object message) {
    if (message is String && message.contains('"sig"')) {
      final hello = jsonDecode(message) as Map<String, dynamic>;
      hello['device'] = _device;
      hello['stamp'] = true;
      return _link.say(jsonEncode(hello));
    }
    _link.say(message);
  }

  @override
  Future<void> close() => _link.close();
}

/// One device of an account on a real relay: the hub's route, the switchboard, the account's own room among its routes
/// (as lib/net/net.dart sets them up), and the note.
class _Device implements PeerBook, NotesPort {
  _Device(this.relay, this.keys, this.mine, this.device);
  final OfficialRelay relay;
  final NetKeys keys;

  /// The key the account's devices share (Me.mineKey).
  final Uint8List mine;
  final String device;

  late final HubCarrier hub;
  late final Switchboard board;
  late final OwnRoom own;
  late final NotesDoc doc;
  final Map<String, String> choices = {};
  final List<StreamSubscription<Object?>> _subs = [];

  /// This device's clock as the note reads it: the real one, moved on where a test says (another device's clock).
  Duration skew = Duration.zero;

  /// What the note has kept on this device, and how many of the other's messages about it came.
  String kept = '';
  int heardNotes = 0;

  Peer get self => Peer(id: keys.id, key: mine);

  @override
  Peer? byId(String id) => id == keys.id ? self : null;

  Future<void> up() async {
    hub = HubCarrier(url: relay.hub, signer: KeysSigner(keys), dial: (url) async => _DeviceLink(await dialHub(url), device));
    board = Switchboard(me: keys.id, peers: this, carriers: [hub]);
    own = OwnRoom(hub: hub, key: mine, device: device, read: (k) => choices[k] ?? '', write: (k, v) => choices[k] = v, handled: () => board.handled);
    board
      ..add(own.kept)
      ..add(own.live);
    own.start();
    doc = NotesDoc(this);
    // As AppNotesPort.listen: the note's messages from the account's own name, and a device saying it is here.
    _subs.add(
      board.received.listen((r) {
        if (!r.sealed || r.peer.id != keys.id) return;
        if (r.envelope.kind == NotesDoc.kind) {
          heardNotes++;
          doc.heard(r.envelope.body);
        } else if (r.envelope.kind == OwnRoom.helloKind) {
          unawaited(doc.ask());
        }
      }),
    );
    unawaited(hub.start());
    await until(() => hub.state.value == CarrierState.up, () => '$device on ${relay.code}: ${hub.problem}');
    await until(() => own.joined, () => '$device never came into the account\'s own room');
    // As the app starts the note (NotesDoc.start): it asks the other devices for it.
    unawaited(doc.ask());
  }

  /// Says it is here, kept in the account's room for the devices away, as lib/net/net.dart does on each join.
  Future<Delivery> sayHere() => sendToOwn(
    board,
    self,
    Envelope(kind: OwnRoom.helloKind, body: {'d': device}, ack: false),
    hubOnly: true,
    room: 'kept',
    own: own,
    relay: false,
  );

  /// The app closed: its connection goes. [back] opens it again, into the room, and says it is here.
  Future<void> away() async {
    await hub.stop();
    await until(() => hub.state.value != CarrierState.up && !own.joined, () => '$device never left');
  }

  Future<void> back() async {
    unawaited(hub.start());
    await until(() => hub.state.value == CarrierState.up && own.joined, () => '$device never came back: ${hub.problem}');
    await sayHere();
  }

  Future<void> stop() async {
    doc.dispose();
    for (final s in _subs) {
      await s.cancel();
    }
    await own.dispose();
    await hub.stop();
    await board.dispose();
  }

  // --- NotesPort: kept in memory, sent as Net.sendMine sends it (by the relay, and by the account's own room) ---------
  @override
  String read() => kept;
  @override
  void write(String json) => kept = json;
  @override
  int now() => DateTime.now().add(skew).millisecondsSinceEpoch;
  @override
  Future<bool> send(Map<String, Object?> body, {required bool keep}) async {
    if (hub.state.value != CarrierState.up) return false;
    try {
      return (await sendToOwn(
        board,
        self,
        Envelope(kind: NotesDoc.kind, body: body),
        hubOnly: true,
        room: keep ? 'kept' : 'live',
        own: own,
      )).sent;
    } catch (_) {
      return false;
    }
  }
}

void main() {
  setUpAll(openNetwork);

  // Since 0.13.26 each device is on the relay nearest to it: a phone and its computer on two relays, where only the
  // account's own room reaches across; or, in one city, on the same one, where the relay hands it over as well.
  for (final (phoneAt, deskAt) in [('ewr', 'fra'), ('ewr', 'ewr')]) {
    group(phoneAt == deskAt ? 'phone and computer both on ${relay(phoneAt).city}\'s relay' : 'phone on ${relay(phoneAt).city}\'s relay, computer on ${relay(deskAt).city}\'s', () {
      late _Device phone, desk;

      /// A new account's phone and computer, each in the account's own room and having heard the other say it is here.
      setUp(() async {
        final keys = NetKeys.generate(), mine = NetCrypto.randomBytes(32);
        phone = _Device(relay(phoneAt), keys, mine, 'phone');
        desk = _Device(relay(deskAt), keys, mine, 'desk');
        addTearDown(() async {
          await phone.stop();
          await desk.stop();
        });
        await Future.wait([phone.up(), desk.up()]);
        await Future.wait([phone.sayHere(), desk.sayHere()]);
        await until(() => phone.own.siblings && desk.own.siblings, () => 'the two devices never heard of each other (phone ${phone.own.heard}, desk ${desk.own.heard})');
      });

      test(
        'what the phone writes reaches the computer',
        () async {
          final t0 = DateTime.now();
          phone.doc.edited('Shopping\nmilk\neggs\nbread');
          phone.doc.flush();
          await until(() => desk.doc.text == 'Shopping\nmilk\neggs\nbread', () => 'the desk has "${desk.doc.text}" (${desk.heardNotes} heard)');
          print('phone to desk: ${DateTime.now().difference(t0).inMilliseconds} ms');
          // And back: an edit on the computer reaches the phone.
          final t1 = DateTime.now();
          desk.doc.edited('Shopping\nmilk\neggs\nbread\nbutter');
          desk.doc.flush();
          await until(() => phone.doc.text == 'Shopping\nmilk\neggs\nbread\nbutter', () => 'the phone has "${phone.doc.text}"');
          print('desk to phone: ${DateTime.now().difference(t1).inMilliseconds} ms');
          expect(desk.doc.history.head?.id, phone.doc.history.head?.id, reason: 'one version on both');
        },
        skip: unlessLive,
        timeout: const Timeout(Duration(minutes: 2)),
      );

      test(
        'both save at once, different lines: each ends with both edits, one merge on both',
        () async {
          phone.doc.edited('milk\neggs\nbread');
          phone.doc.flush();
          await until(() => desk.doc.text == 'milk\neggs\nbread', () => 'the desk has "${desk.doc.text}"');
          // Each saves before it can have heard the other's save.
          phone.doc.edited('milk\neggs\nbread\nbutter');
          desk.skew = const Duration(seconds: 1);
          desk.doc.edited('MILK\neggs\nbread');
          phone.doc.flush();
          desk.doc.flush();
          const both = 'MILK\neggs\nbread\nbutter';
          await until(() => phone.doc.text == both && desk.doc.text == both, () => 'phone "${phone.doc.text}", desk "${desk.doc.text}"');
          await until(() => phone.doc.history.head?.id == desk.doc.history.head?.id, () => 'two versions: ${phone.doc.history.head?.id} and ${desk.doc.history.head?.id}');
        },
        skip: unlessLive,
        timeout: const Timeout(Duration(minutes: 2)),
      );

      test(
        'both change the same line at once: the newer edit is kept on both',
        () async {
          phone.doc.edited('milk\neggs\nbread');
          phone.doc.flush();
          await until(() => desk.doc.text == 'milk\neggs\nbread', () => 'the desk has "${desk.doc.text}"');
          phone.doc.edited('milk\neggs (6)\nbread');
          // The computer's clock is a second on: its edit is the newer.
          desk.skew = const Duration(seconds: 1);
          desk.doc.edited('milk\neggs (12)\nbread');
          phone.doc.flush();
          desk.doc.flush();
          await until(() => phone.doc.text == desk.doc.text && phone.doc.text.contains('eggs ('), () => 'phone "${phone.doc.text}", desk "${desk.doc.text}"');
          expect(phone.doc.text, 'milk\neggs (12)\nbread');
        },
        skip: unlessLive,
        timeout: const Timeout(Duration(minutes: 2)),
      );

      test(
        'the computer away: what each wrote meanwhile is in the note on both once it is back',
        () async {
          phone.doc.edited('milk\neggs\nbread');
          phone.doc.flush();
          await until(() => desk.doc.text == 'milk\neggs\nbread', () => 'the desk has "${desk.doc.text}"');
          await desk.away();
          // The phone saves, kept in the account's room for the computer.
          phone.doc.edited('milk\neggs\nbread\nbutter');
          phone.doc.flush();
          // The computer saves while away: nothing goes.
          desk.skew = const Duration(seconds: 1);
          desk.doc.edited('MILK\neggs\nbread');
          desk.doc.flush();
          expect(desk.doc.text, 'MILK\neggs\nbread');
          final t0 = DateTime.now();
          await desk.back();
          const both = 'MILK\neggs\nbread\nbutter';
          await until(() => phone.doc.text == both && desk.doc.text == both, () => 'phone "${phone.doc.text}", desk "${desk.doc.text}"', within: const Duration(seconds: 75));
          print('in step after coming back: ${DateTime.now().difference(t0).inMilliseconds} ms');
        },
        skip: unlessLive,
        timeout: const Timeout(Duration(minutes: 3)),
      );
    });
  }
}
