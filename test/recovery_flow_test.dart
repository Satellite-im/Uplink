import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account.dart';
import 'package:ghost_messaging/account/recovery_world.dart';
import 'package:ghost_messaging/files/drive.dart';
import 'package:ghost_messaging/me/me.dart' show Me;
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart' show KeysSigner, NetSigner;
import 'package:ghost_messaging/net/move_statement.dart';
import 'package:ghost_messaging/net/moves.dart';
import 'package:ghost_messaging/voice/voice.dart' show VoiceChannel;
import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/moves.dart' as relay;

import 'account_flow_test.dart' show Device, FakeTexts;

/// Starting over with new keys, the write side (docs/COMPROMISE_RECOVERY.md, sections 1 to 4 and 7; stage 3), end to
/// end against the relay's own accounts, handles and moves (relay/lib/accounts.dart, handles.dart, moves.dart) in this
/// process.
void main() {
  late Handles handles;
  late relay.Moves relayMoves;
  late Accounts accounts;
  var clock = DateTime.now();

  setUp(() {
    clock = DateTime.now();
    handles = Handles(texts: FakeTexts())..load();
    relayMoves = relay.Moves(now: () => clock);
    accounts = Accounts(handles: handles, moves: relayMoves, now: () => clock);
    Moves.instance = Moves();
  });
  tearDown(() => Moves.instance = Moves());

  /// A phone signed in to @maya's account, its words kept.
  Future<_Phone> maya() async {
    final phone = _Phone(accounts, handles, relayMoves);
    await phone.claim('maya');
    await phone.account.create(phone.account.draft(), 'correct horse battery');
    return phone;
  }

  test('starting over: a new account on the relay, the app started again as the new identity, then the relay retires the old id and the old account, and every step is told before the old words go', () async {
    final phone = await maya();
    final oldId = phone.keys.id, oldAddress = phone.account.address!, oldDevice = phone.account.device;
    final oldWords = await phone.account.wordsForNewDevice();
    final world = _World(friends: 2, circles: 1);
    final r = Recovery(phone.account, world: world);
    final draft = phone.account.draft();

    expect(await r.begin(draft, 'a new long password'), isTrue);
    // Switched: the app started again as the new identity, signed in to the new account; nothing said to anyone yet.
    expect(phone.restarts, 1);
    expect(phone.keys.id, isNot(oldId));
    expect(phone.account.address, draft.address);
    expect(phone.account.device, isNot(oldDevice), reason: 'a number of the new account\'s own');
    expect(await phone.account.wordsForNewDevice(), draft.words);
    expect(world.wiped, 1, reason: 'forward secrecy\'s prekeys and the circle inbox made anew');
    expect(relayMoves.retired(oldId), isFalse, reason: 'the relay hears the move only from the new identity, after the start');
    expect(r.progress!.switched, isTrue);
    expect(r.progress!.done, isFalse);

    await r.run();
    // The relay: the old id retired, listed (from the old account's listed device), and the old account a tombstone.
    expect(relayMoves.retired(oldId), isTrue);
    expect(relayMoves.of(oldId)!.move.n, phone.keys.id);
    expect(relayMoves.of(oldId)!.listed, isTrue);
    await expectLater(phone.account.signInWithWords(oldWords!), throwsA(isA<AccountError>().having((e) => e.message, 'words', contains('moved to new keys'))));
    final again = await phone.account.signInWithWords(draft.words);
    expect(again.address, draft.address);
    expect(again.backup.username, 'maya');
    // This device keeps the move as every reader does.
    expect(Moves.instance.current(oldId), phone.keys.id);
    // Told, and done: the old words deleted.
    expect(world.friendsTold, 2);
    expect(world.circlesTold, 1);
    final p = r.progress!;
    expect((p.done, p.relay, p.friendsTold, p.friendsOf, p.circlesTold, p.circlesOf, p.computers, p.contested), (true, 'ok', 2, 2, 1, 1, true, false));
    final kept = jsonDecode(phone.secrets[Recovery.secretName]!) as Map;
    for (final k in ['ow', 'oi', 'nw', 'ni', 'pk']) {
      expect(kept.containsKey(k), isFalse, reason: '$k deleted once every step is done');
    }
    expect(oldAddress, isNot(draft.address));
    r.dispose();
  });

  test('every key made from the words changes: the account\'s, the key its devices share, My files\' seed and signer', () async {
    final phone = await maya();
    final oldWords = (await phone.account.wordsForNewDevice())!;
    final draft = phone.account.draft();
    final r = Recovery(phone.account, world: _World());
    await r.begin(draft, 'a new long password');
    final before = Me.mineKeyOf(oldWords), after = Me.mineKeyOf(draft.words);
    expect(NetCrypto.hex(after), isNot(NetCrypto.hex(before)));
    expect(Drive.seedOf(after), isNot(Drive.seedOf(before)));
    expect(NetCrypto.hex(Drive.keysOf(Drive.seedOf(after)).public), isNot(NetCrypto.hex(Drive.keysOf(Drive.seedOf(before)).public)));
    r.dispose();
  });

  test('goes on where it stopped: friends not reached are told on a later turn, and the old words stay until they are', () async {
    final phone = await maya();
    final world = _World(friends: 3)..reach = 1;
    final r = Recovery(phone.account, world: world);
    await r.begin(phone.account.draft(), 'a new long password');
    await r.run();
    expect(r.progress!.friendsTold, 1);
    expect(r.progress!.done, isFalse);
    expect((jsonDecode(phone.secrets[Recovery.secretName]!) as Map).containsKey('ow'), isTrue);
    // Read again as the app starts, as after a restart.
    final next = Recovery(phone.account, world: world..reach = 3);
    await next.start();
    await next.run();
    expect(next.progress!.friendsTold, 3);
    expect(next.progress!.done, isTrue);
    r.dispose();
    next.dispose();
  });

  test('cut short before the new identity was this install\'s: finished as the app starts, with nothing said twice', () async {
    final phone = await maya();
    final oldId = phone.keys.id;
    phone.importFails = true;
    final r = Recovery(phone.account, world: _World());
    final draft = phone.account.draft();
    await expectLater(r.begin(draft, 'a new long password'), throwsA(isA<StateError>()));
    expect(phone.keys.id, oldId);
    expect(r.progress!.switched, isFalse);
    phone.importFails = false;
    final next = Recovery(phone.account, world: _World());
    await next.start();
    await next.run();
    expect(phone.keys.id, isNot(oldId));
    expect(next.progress!.switched, isTrue);
    await next.run();
    expect(relayMoves.retired(oldId), isTrue);
    expect(next.progress!.done, isTrue);
    r.dispose();
    next.dispose();
  });

  test('the old keys moved by someone else first, more than a day ago: the relay says so, and what is left goes on, contested where it is heard', () async {
    final phone = await maya();
    final oldId = phone.keys.id;
    final thief = KeysSigner(NetKeys.generate());
    // Taken by the relay a day and an hour ago.
    final now = clock;
    clock = now.subtract(const Duration(hours: 25));
    relayMoves.take((await MoveStatement.make(KeysSigner(phone.keys), thief, now: clock)).toJson());
    clock = now;
    final r = Recovery(phone.account, world: _World(friends: 1));
    await r.begin(phone.account.draft(), 'a new long password');
    await r.run();
    expect(relayMoves.of(oldId)!.move.n, thief.id, reason: 'first seen wins at the relay');
    final p = r.progress!;
    expect((p.relay, p.contested, p.done, p.friendsTold), ('beaten', true, true, 1));
    r.dispose();
  });

  test('another device of the account, within the day: "This wasn\'t me" contests the move at the relay', () async {
    final phone = await maya();
    final words = (await phone.account.wordsForNewDevice())!;
    final tablet = _Phone(accounts, handles, relayMoves);
    await tablet.account.finish(await tablet.account.signInWithWords(words));
    final oldId = tablet.keys.id;
    final r = Recovery(phone.account, world: _World());
    await r.begin(phone.account.draft(), 'a new long password');
    await r.run();
    expect(relayMoves.of(oldId)!.contested, isFalse);
    await tablet.account.check();
    expect(Moves.instance.retired(oldId), isTrue, reason: 'told by the relay as it asks after itself');
    await tablet.account.wasntMe();
    expect(relayMoves.of(oldId)!.contested, isTrue);
    r.dispose();
  });

  test('not offered where it can\'t be done: signed out, or a browser', () async {
    final phone = _Phone(accounts, handles, relayMoves);
    final r = Recovery(phone.account, world: _World());
    expect(r.whyNot, 'Sign in to your account first.');
    await expectLater(r.begin(phone.account.draft(), 'a new long password'), throwsA(isA<AccountError>()));
    r.dispose();
  });

  group('My files', () {
    final from = VoiceChannel(seed: 'a' * 64, name: 'My files');
    final to = VoiceChannel(seed: 'b' * 64, name: 'My files');

    test('every folder and file copied to the new drive, resumably, and the old one emptied once each is there', () async {
      final files = _Drives({
        from.seed: _Drive(files: [(id: 'f1', name: 'a.jpg', folder: null, size: 10), (id: 'f2', name: 'b.pdf', folder: 'Work/2026', size: 20)], folders: {'Work', 'Work/2026'}),
        to.seed: _Drive(),
      });
      final move = DriveMove(files);
      final kept = <String, Object?>{};
      expect(await move.turn(from, to, kept), isFalse);
      expect(files.drives[to.seed]!.folders, {'Work', 'Work/2026'});
      expect(files.uploaded, [('a.jpg', null), ('b.pdf', 'Work/2026')]);
      expect(kept['of'], 2);
      // A second turn before the uploads finish puts nothing in the queue again.
      expect(await move.turn(from, to, kept), isFalse);
      expect(files.uploaded.length, 2);
      // One upload done: its old file removed; then the other.
      files.finish(to, 0);
      expect(await move.turn(from, to, kept), isFalse);
      expect(files.drives[from.seed]!.files.map((f) => f.id), ['f2']);
      expect(kept['copied'], 1);
      files.finish(to, 1);
      expect(await move.turn(from, to, kept), isTrue);
      expect(files.drives[from.seed]!.files, isEmpty);
      expect((kept['copied'], kept['of'], kept['done']), (2, 2, true));
    });

    test('a drive that can\'t be read is left for the next turn', () async {
      final files = _Drives({to.seed: _Drive()});
      expect(await DriveMove(files).turn(from, to, {}), isFalse);
      expect(files.uploaded, isEmpty);
    });
  });
}

/// A phone whose relay also answers the hub's `move` as relay/lib/hub.dart does.
class _Phone extends Device {
  _Phone(super.relayAccounts, super.handles, this.moves);
  final relay.Moves moves;
  bool importFails = false;

  @override
  Future<void> identityImport(List<int> scalar, List<int> public) async {
    if (importFails) throw StateError('stopped');
    return super.identityImport(scalar, public);
  }

  @override
  Future<Map<String, dynamic>> ask(Map<String, Object?> what) async {
    if (what['dir'] != 'move') return super.ask(what);
    final m = MoveStatement.check(what['move']);
    if (m == null) return {'dir': 'move', 'ok': false, 'err': 'bad'};
    if (m.n != connection) return {'dir': 'move', 'ok': false, 'err': 'not yours'};
    final took = moves.take(m.toJson(), listed: relayAccounts.listedMove(m.o, m.d, ''));
    final e = took.entry;
    if (e == null || took.take == relay.MoveTake.late || took.take == relay.MoveTake.taken || took.take == relay.MoveTake.bad) {
      return {'dir': 'move', 'ok': false, 'err': took.take == relay.MoveTake.bad ? 'bad' : took.take.name};
    }
    return {'dir': 'move', 'ok': true, 'o': m.o, 'n': m.n, 'listed': e.move.n == m.n ? e.listed : e.contestListed, 'contested': e.contested};
  }
}

/// Friends and circles counted, and told as many as [reach] lets.
class _World implements RecoveryWorld {
  _World({this.friends = 0, this.circles = 0});
  final int friends, circles;
  int reach = 1 << 30;
  int wiped = 0, friendsTold = 0, circlesTold = 0;

  @override
  Future<bool> ready() async => true;
  @override
  Future<void> wipeIdentityKeys() async => wiped++;
  @override
  Future<({int told, int of})> tellFriends(MoveStatement mv, Set<String> done) async {
    for (var i = 0; i < friends && done.length < reach; i++) {
      done.add('f$i');
    }
    friendsTold = done.length;
    return (told: done.length, of: friends);
  }

  @override
  Future<({int told, int of})> tellCircles(NetSigner old, MoveStatement mv, Set<String> done) async {
    expect(old.id, mv.o);
    for (var i = 0; i < circles; i++) {
      done.add('c$i');
    }
    circlesTold = done.length;
    return (told: done.length, of: circles);
  }

  @override
  Future<bool> forgetComputers() async => true;
  @override
  Future<bool> copyDrive(List<int> oldMine, List<int> newMine, Map<String, Object?> kept) async => true;
}

class _Drive {
  _Drive({List<DriveFile>? files, Set<String>? folders}) : files = files ?? [], folders = folders ?? {};
  final List<DriveFile> files;
  final Set<String> folders;
}

class _Drives implements DriveFiles {
  _Drives(this.drives);
  final Map<String, _Drive> drives;
  final uploaded = <(String, String?)>[];
  final _sizes = <String, int>{};

  /// The [i]th upload finished: listed on [c]'s drive.
  void finish(VoiceChannel c, int i) {
    final (name, folder) = uploaded[i];
    drives[c.seed]!.files.add((id: 'n$i', name: name, folder: folder, size: _sizes[name]!));
  }

  @override
  Future<({List<DriveFile> files, Set<String> folders})?> read(VoiceChannel c) async {
    final d = drives[c.seed];
    return d == null ? null : (files: [...d.files], folders: {...d.folders});
  }

  @override
  Future<bool> newFolder(VoiceChannel c, String path) async => drives[c.seed]!.folders.add(path);
  @override
  Future<String?> fetch(VoiceChannel c, String id) async {
    final f = drives[c.seed]!.files.firstWhere((f) => f.id == id);
    _sizes[f.name] = f.size;
    return '/tmp/${f.name}';
  }

  @override
  void upload(VoiceChannel c, String path, String? folder) => uploaded.add((path.split('/').last, folder));
  @override
  Future<bool> delete(VoiceChannel c, String id) async {
    drives[c.seed]!.files.removeWhere((f) => f.id == id);
    return true;
  }
}
