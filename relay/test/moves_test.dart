import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/move.dart';
import 'package:ghost_relay/moves.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:ghost_relay/texts.dart';
import 'package:test/test.dart';

import 'fed_support.dart';

/// Starting over with new keys, the relay's part (stage 2 of the app's docs/COMPROMISE_RECOVERY.md; Matt, 2026-12-05,
/// "Decided"): an identity that moved is refused and its connections closed, packets to it are not kept and their
/// senders told, its username, claimed day, names before, linked handles and number go to the new id at once, souls and
/// what was bought once the day's window closes uncontested; a contest freezes the username; "This wasn't me" from a
/// listed device within the window; `acct-move` leaves a tombstone; and other relays learn it by federation.
class FakeTexts implements TextCodes {
  final sent = <String, String>{};
  var count = 0;
  @override
  Future<Texted> send(String number) async {
    count++;
    sent[number] = '${100000 + count}';
    return Texted.sent;
  }

  @override
  Future<bool?> check(String number, String code) async {
    final ok = sent[number] == code;
    if (ok) sent.remove(number);
    return ok;
  }
}

/// An Uplink account key (secp256k1, as the address is made), for an identity [who].
class AccountKey {
  AccountKey(this.who) : scalar = someBytes(32);
  final Install who;
  final List<int> scalar;
  String get address => Secp256k1.addressOfScalar(scalar).toLowerCase();

  /// The body of an `acct-` write, signed by this account, said from the connection [by].
  Map<String, Object?> signed(String dir, String op, String by, Map<String, Object?> more, {required DateTime at, List<AccountKey> also = const []}) {
    final body = jsonEncode({'op': op, 'a': address, 'by': by, 'at': at.millisecondsSinceEpoch, ...more});
    return {
      'dir': dir,
      'body': body,
      'sig': hexOf(Secp256k1.sign(scalar, utf8.encode(body), someBytes(32))),
      for (final a in also) 'sig2': hexOf(Secp256k1.sign(a.scalar, utf8.encode(body), someBytes(32))),
    };
  }

  static String pwBlob(String c) => jsonEncode({'v': 1, 'k': 'argon2id', 'm': 65536, 't': 3, 'p': 1, 's': base64Encode(List.filled(16, 1)), 'c': c});
  static List<int> proof(String password) => sha256(utf8.encode('proof|$password'));

  Map<String, Object?> put(String by, {required DateTime at, required String password, required String blobs}) => signed('acct-put', 'put', by, {
        'id': who.id,
        'key': base64Encode(who.key),
        'bind': base64Encode(P256.sign(who.scalar, utf8.encode('ghost-account bind v1|$address'), someBytes(32))),
        'pw': pwBlob('PW-$blobs'),
        'pwv': hexOf(sha256(proof(password))),
        'seed': 'SEED-$blobs',
      }, at: at);
}

void main() {
  late FakeNet net;
  int ms() => net.clock.millisecondsSinceEpoch;
  Map<String, Object> moveOf(Install old, Install next, {String d = ''}) => MoveStatement.make(old.scalar, next.scalar, t: ms(), d: d, nonce: () => someBytes(32));

  /// [who], signed in to [r], hands it [move] and is answered.
  Future<Map> handOver(TestRelay r, Install who, Map move) async {
    who.say({'dir': 'move', 'move': move});
    await net.settle();
    return who.said.lastWhere((m) => m['dir'] == 'move');
  }

  Future<Map> lastDir(Install who, String dir) async {
    await net.settle();
    return who.said.lastWhere((m) => m['dir'] == dir || (m['dir'] == 'err' && m['about'] == dir));
  }

  setUp(() => net = FakeNet());

  group('the statement, held to the app\'s vectors', () {
    // The app's test/move_statement_test.dart writes them to ../test/vectors/move_v1.json; read from there where this
    // folder sits in the app's checkout, else from the copy beside this test (test/vectors/move_v1.json).
    final app = File('../test/vectors/move_v1.json');
    final v = jsonDecode((app.existsSync() ? app : File('test/vectors/move_v1.json')).readAsStringSync()) as Map<String, dynamic>;
    final now = DateTime.fromMillisecondsSinceEpoch(v['now'] as int, isUtc: true);
    String hex(List<int> b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

    test('the bytes the old key signs are the ones written down', () {
      final f = (v['signed'] as Map)['fields'] as Map;
      final bytes = MoveStatement.signedBytes(o: f['o'] as String, ok: base64Decode(f['ok'] as String), n: f['n'] as String, nk: base64Decode(f['nk'] as String), t: f['t'] as int, d: f['d'] as String);
      expect(hex(bytes), (v['signed'] as Map)['hex']);
    });

    test('every good statement is taken, and kept as it came', () {
      final good = v['good'] as List;
      expect(good, hasLength(3));
      for (final g in good) {
        final read = MoveStatement.read(g['move'], now: now);
        expect(read.err, isNull, reason: '${g['name']}');
        expect(read.move!.json, g['move'], reason: '${g['name']}');
      }
    });

    test('every statement that is wrong is refused, for the reason written down', () {
      final bad = v['bad'] as List;
      expect(bad, isNotEmpty);
      for (final b in bad) {
        final read = MoveStatement.read(b['move'], now: now);
        expect([read.move, read.err], [isNull, b['why']], reason: '${b['name']}');
      }
    });

    test('one made here checks; ahead of the clock it does not; and the race in the vectors contests the first', () {
      final m = MoveStatement.make(someBytes(32), someBytes(32), t: now.millisecondsSinceEpoch, d: 'cd' * 16, nonce: () => someBytes(32));
      expect(MoveStatement.read(m, now: now).err, isNull);
      expect(MoveStatement.read(m, now: now.subtract(const Duration(minutes: 11))).err, 'future');
      final moves = Moves(now: () => now);
      final good = v['good'] as List;
      expect(moves.take(good[0]['move']).take, MoveTake.fresh);
      expect(moves.take(good[1]['move']).take, MoveTake.repeat, reason: 'the same new id, made unlisted');
      final race = good.firstWhere((g) => '${g['name']}'.contains('race'))['move'];
      expect(moves.take(race).take, MoveTake.contested);
    });
  });

  test('the old id is refused and every connection it has is closed at the moment the move is taken', () async {
    final relay = TestRelay(net, 'box.test');
    final old = Install(), ghost = Install.copyOf(old), next = Install();
    await old.signIn(relay, device: 'phone');
    await ghost.signIn(relay, device: 'made-up');
    await next.signIn(relay, device: 'phone');
    final move = moveOf(old, next);

    final said = await handOver(relay, next, move);
    expect(said, {'dir': 'move', 'ok': true, 'o': old.id, 'n': next.id, 'listed': false, 'contested': false});
    expect([old.socket.isOpen, ghost.socket.isOpen], [false, false], reason: 'the person\'s device and the copy alike');
    expect(old.socket.other.code, Hub.closedMoved);
    expect(relay.moves.retired(old.id), isTrue);

    // Signing in again: refused, with the move.
    final again = await Install.copyOf(old).signIn(relay, device: 'phone');
    expect(again, {'ok': false, 'err': 'moved', 'move': move});

    // Handed again: a repeat. Handed by anyone but the new id: not theirs.
    expect(await handOver(relay, next, move), containsPair('again', true));
    final stranger = Install();
    await stranger.signIn(relay);
    expect(await handOver(relay, stranger, moveOf(Install(), Install())), {'dir': 'move', 'ok': false, 'err': 'not yours'});
    expect(await handOver(relay, stranger, {...move, 't': ms() + 1}), {'dir': 'move', 'ok': false, 'err': 'bad'});
  });

  test('packets to a retired id are not kept, the sender told once a connection, and what was held for it dropped', () async {
    final relay = TestRelay(net, 'box.test');
    final old = Install(), next = Install(), friend = Install();
    await friend.signIn(relay);
    await next.signIn(relay);
    final n1 = friend.send(old.id, [1, 2, 3]);
    await net.settle();
    expect(friend.answerTo(n1), {'ack': n1, 'here': false});
    expect(relay.hub.heldFor(old.id), 1);
    final holding = relay.hub.holding;

    final move = moveOf(old, next);
    await handOver(relay, next, move);
    expect(relay.hub.heldFor(old.id), 0, reason: 'what was held for the old id is dropped as it is retired');
    expect(relay.hub.holding, lessThan(holding));

    final n2 = friend.send(old.id, [4, 5]);
    final n3 = friend.send(old.id, [6]);
    await net.settle();
    expect(friend.answerTo(n2), {'nak': n2, 'err': 'moved'});
    expect(friend.answerTo(n3), {'nak': n3, 'err': 'moved'});
    expect(friend.said.where((m) => m['moved'] == old.id).toList(), [
      {'moved': old.id, 'move': move},
    ], reason: 'told once on this connection');
    expect(relay.hub.heldFor(old.id), 0, reason: 'nothing kept');

    // A new connection is told again.
    await friend.signIn(relay);
    friend.send(old.id, [7]);
    await net.settle();
    expect(friend.said.where((m) => m['moved'] == old.id), hasLength(2), reason: 'once more, on the new connection');
  });

  test('the username, the day it was claimed, the names before it, the linked number move at once', () async {
    final texts = FakeTexts();
    final relay = TestRelay(net, 'box.test', texts: texts);
    final old = Install(), next = Install(), friend = Install();
    await old.signIn(relay);
    await old.claim('maya_first');
    await old.claim('maya');
    old.say({'dir': 'text', 'p': 'phone', 'handle': '+14155550123'});
    await net.settle();
    old.say({'dir': 'code', 'p': 'phone', 'handle': '+14155550123', 'code': texts.sent['+14155550123']});
    await net.settle();
    old.say({'dir': 'listed', 'on': true});
    await net.settle();
    final claimed = net.clock.toIso8601String().substring(0, 10);
    expect(relay.handles.standingOf(old.id), allOf(containsPair('name', 'maya'), containsPair('phone', true)));

    await net.pass(const Duration(days: 3));
    await next.signIn(relay);
    await handOver(relay, next, moveOf(old, next));
    final standing = relay.handles.standingOf(next.id);
    expect(standing['name'], 'maya');
    expect(standing['at'], claimed, reason: 'the day it was first claimed, which the Marketplace\'s week counts from');
    expect(standing['key'], base64Encode(next.key));
    expect(standing['was'], ['maya_first']);
    expect(standing['links'], ['phone']);
    expect(standing['phone'], isTrue);
    expect(standing['listed'], isTrue);
    expect(relay.handles.standingOf(old.id), allOf(containsPair('links', isEmpty), containsPair('phone', false)));
    expect(relay.handles.phoneKeyOf(next.id), Handles.keyOf('phone', '+14155550123'));

    // Looked up: the new id and key, and the move with them.
    await friend.signIn(relay);
    friend.say({'dir': 'whois', 'name': 'maya'});
    final who = await lastDir(friend, 'whois');
    expect(who['id'], next.id);
    expect(who['key'], base64Encode(next.key));
    expect((who['move'] as Map)['o'], old.id);
  });

  test('souls, badges and what was bought move once the window closes uncontested, not before', () async {
    final relay = TestRelay(net, 'box.test');
    final old = Install(), next = Install();
    await old.signIn(relay);
    await old.claim('maya');
    relay.handles.giveBounty(old.id, 700, 'bug bounty');
    expect(relay.handles.buy(old.id, 'ne:sparkle').error, isNull);
    await next.signIn(relay);
    await handOver(relay, next, moveOf(old, next));

    await net.pass(const Duration(hours: 23));
    expect(relay.moves.settle(), isEmpty);
    expect(relay.handles.soulsOf(next.id), 0, reason: 'not before the window has closed');
    expect(relay.handles.soulsOf(old.id), 200);

    await net.pass(const Duration(hours: 2));
    expect(relay.moves.settle(), hasLength(1));
    await net.settle();
    expect(relay.handles.soulsOf(next.id), 200);
    expect(relay.handles.ownedOf(next.id), ['ne:sparkle']);
    expect(relay.handles.soulsOf(old.id), 0);
    expect(next.said.lastWhere((m) => m['dir'] == 'souls'), containsPair('n', 200), reason: 'told where it is connected');
    expect(relay.moves.settle(), isEmpty, reason: 'once');
  });

  test('a chain: a new id that moves again takes the username on, and what settles goes to the last', () async {
    final relay = TestRelay(net, 'box.test');
    final old = Install(), next = Install(), last = Install();
    await old.signIn(relay);
    await old.claim('maya');
    relay.handles.giveBounty(old.id, 50, 'bug bounty');
    await next.signIn(relay);
    await handOver(relay, next, moveOf(old, next));
    await net.pass(const Duration(hours: 1));
    await last.signIn(relay);
    await handOver(relay, last, moveOf(next, last));
    expect(relay.handles.usernameOf(last.id), 'maya');
    expect(relay.handles.standingOf(last.id)['key'], base64Encode(last.key));
    expect(next.socket.isOpen, isFalse, reason: 'the middle id is retired too');
    await net.pass(const Duration(hours: 24));
    expect(relay.moves.settle().map((e) => e.o), [old.id, next.id]);
    expect(relay.handles.soulsOf(last.id), 50);
  });

  test('a settled move survives a restart: kept in moves.json, the window counted from when it was taken', () async {
    final dir = Directory.systemTemp.createTempSync('moves');
    addTearDown(() => dir.deleteSync(recursive: true));
    final old = Install(), next = Install();
    final first = Moves(dataDir: dir, now: net.now);
    expect(first.take(moveOf(old, next)).take, MoveTake.fresh);
    first.save();
    await net.pass(const Duration(hours: 30));
    final again = Moves(dataDir: dir, now: net.now)..load();
    expect(again.retired(old.id), isTrue);
    expect(again.statementOf(old.id)!['n'], next.id);
    expect(again.settle().single.o, old.id);
    again.save();
    final third = Moves(dataDir: dir, now: net.now)..load();
    expect(third.of(old.id)!.settled, isTrue);
    expect(third.settle(), isEmpty);
  });

  test('a second move within the window contests: the username frozen, whois says so with both keys, nothing kept moves; a release gives it to the other', () async {
    final relay = TestRelay(net, 'box.test');
    final old = Install(), next = Install(), thief = Install(), friend = Install();
    await old.signIn(relay);
    await old.claim('maya');
    relay.handles.giveBounty(old.id, 300, 'bug bounty');
    await next.signIn(relay);
    await thief.signIn(relay);
    await friend.signIn(relay);
    await handOver(relay, next, moveOf(old, next));
    await net.pass(const Duration(hours: 2));
    expect(await handOver(relay, thief, moveOf(old, thief)), {'dir': 'move', 'ok': true, 'o': old.id, 'n': thief.id, 'listed': false, 'contested': true});

    expect(relay.handles.holdsAName(next.id), isFalse, reason: 'frozen: neither claimant holds it');
    expect(relay.handles.holdsAName(thief.id), isFalse);
    friend.say({'dir': 'whois', 'name': 'maya'});
    final who = await lastDir(friend, 'whois');
    expect(who['contested'], isTrue);
    expect(who.containsKey('id'), isFalse, reason: 'an app from before finds nobody, and writes to neither');
    expect(who['claims'], [
      {'id': next.id, 'key': base64Encode(next.key)},
      {'id': thief.id, 'key': base64Encode(thief.key)},
    ]);
    expect(who['moves'], hasLength(2));

    // Neither, nor anyone, can claim it while it is frozen.
    for (final i in [next, thief, friend]) {
      i.say({'dir': 'claim', 'name': 'maya'});
      expect(await lastDir(i, 'claim'), containsPair('err', 'taken'));
    }
    // A third claim is refused; a late one too.
    expect(await handOver(relay, friend, moveOf(old, friend)), containsPair('err', 'taken'));

    await net.pass(const Duration(hours: 30));
    relay.moves.settle();
    expect(relay.handles.soulsOf(old.id), 300, reason: 'contested: nothing kept moves');
    expect(relay.handles.soulsOf(next.id), 0);

    // The thief gives it up: the username is the other claimant's, and what was kept follows.
    thief.say({'dir': 'release'});
    expect(await lastDir(thief, 'released'), {'dir': 'released', 'claims': [old.id]});
    expect(relay.handles.usernameOf(next.id), 'maya');
    friend.say({'dir': 'whois', 'name': 'maya'});
    expect(await lastDir(friend, 'whois'), containsPair('id', next.id));
    expect(relay.moves.settle(), hasLength(1));
    expect(relay.handles.soulsOf(next.id), 300);
  });

  test('a move after the window to someone else is refused at the relay; a listed one within it ranks ahead of an unlisted one', () async {
    final relay = TestRelay(net, 'box.test', withAccounts: true);
    final old = Install(), next = Install(), thief = Install(), other = Install();
    final acct = AccountKey(old);
    await old.signIn(relay, device: '1a' * 16);
    old.say(acct.put(old.id, at: net.clock, password: 'right', blobs: 'OLD'));
    final d1 = 'd1' * 16;
    old.say(acct.signed('acct-devices', 'devices', old.id, {'add': {'d': d1, 'n': 'Phone', 'p': 'ios', 'h': '1a' * 16}}, at: net.clock));
    await net.settle();
    expect(relay.accounts!.listsDevice(old.id, '1a' * 16), isTrue);

    // The thief, first, from a device not on the list; then the person, from the listed phone: theirs ranks first.
    await thief.signIn(relay, device: '9f' * 16);
    expect(await handOver(relay, thief, moveOf(old, thief)), containsPair('listed', false));
    await next.signIn(relay, device: '1a' * 16);
    expect(await handOver(relay, next, moveOf(old, next, d: d1)), {'dir': 'move', 'ok': true, 'o': old.id, 'n': next.id, 'listed': true, 'contested': true});
    final e = relay.moves.of(old.id)!;
    expect([e.move.n, e.contest!.n, e.listed], [next.id, thief.id, true]);

    // Another old id, moved a day and more ago: a move to someone else is refused there.
    final old2 = Install(), next2 = Install();
    await next2.signIn(relay);
    await handOver(relay, next2, moveOf(old2, next2));
    await net.pass(const Duration(hours: 25));
    await other.signIn(relay);
    expect(await handOver(relay, other, moveOf(old2, other)), {'dir': 'move', 'ok': false, 'err': 'late'});
    expect(relay.moves.of(old2.id)!.contested, isFalse);
  });

  test('"This wasn\'t me" from another listed device within the window contests the move; unlisted, or after the window, refused', () async {
    final relay = TestRelay(net, 'box.test', withAccounts: true);
    final old = Install(), next = Install(), friend = Install();
    final acct = AccountKey(old);
    await old.signIn(relay, device: '2b' * 16);
    await old.claim('maya');
    old.say(acct.put(old.id, at: net.clock, password: 'right', blobs: 'OLD'));
    final phone = 'a1' * 16, tablet = 'b2' * 16;
    old.say(acct.signed('acct-devices', 'devices', old.id, {'add': {'d': phone, 'n': 'Phone', 'p': 'ios', 'h': '2b' * 16}}, at: net.clock));
    await net.pass(const Duration(seconds: 1));
    old.say(acct.signed('acct-devices', 'devices', old.id, {'add': {'d': tablet, 'n': 'Tablet', 'p': 'ios', 'h': '3c' * 16}}, at: net.clock));
    await net.settle();
    await next.signIn(relay, device: '2b' * 16);
    await handOver(relay, next, moveOf(old, next, d: phone));

    // From a device not on the list, and from the tablet's number said by a connection that isn't the tablet: refused.
    final stranger = Install();
    await stranger.signIn(relay, device: '4d' * 16);
    stranger.say(acct.signed('acct-wasnt', 'wasnt', stranger.id, {'d': 'c3' * 16}, at: net.clock));
    expect(await lastDir(stranger, 'acct-wasnt'), containsPair('err', 'That device isn\'t on this account\'s list.'));
    stranger.say(acct.signed('acct-wasnt', 'wasnt', stranger.id, {'d': tablet}, at: net.clock.add(const Duration(seconds: 1))));
    expect(await lastDir(stranger, 'acct-wasnt'), containsPair('err', 'That device isn\'t on this account\'s list.'));
    expect(relay.moves.of(old.id)!.contested, isFalse);

    // The tablet, signed in under a fresh key (its identity is the old one, refused), says it: contested.
    final tablet1 = Install();
    await tablet1.signIn(relay, device: '3c' * 16);
    tablet1.say(acct.signed('acct-wasnt', 'wasnt', tablet1.id, {'d': tablet}, at: net.clock));
    expect(await lastDir(tablet1, 'acct-wasnt'), {'dir': 'acct-wasnt', 'a': acct.address, 'ok': true, 'o': old.id});
    expect(relay.moves.of(old.id)!.contested, isTrue);
    expect(relay.handles.holdsAName(next.id), isFalse, reason: 'frozen');
    await friend.signIn(relay);
    friend.say({'dir': 'whois', 'name': 'maya'});
    final who = await lastDir(friend, 'whois');
    expect(who, allOf(containsPair('contested', true), containsPair('wasnt', true)));
    expect(who['claims'], [
      {'id': next.id, 'key': base64Encode(next.key)},
    ]);

    // Another account whose identity moved more than a day ago: refused.
    final old2 = Install(), next2 = Install();
    final acct2 = AccountKey(old2);
    await old2.signIn(relay, device: '5e' * 16);
    old2.say(acct2.put(old2.id, at: net.clock, password: 'right', blobs: 'OLD2'));
    old2.say(acct2.signed('acct-devices', 'devices', old2.id, {'add': {'d': tablet, 'n': 'Tablet', 'p': 'ios', 'h': '3c' * 16}}, at: net.clock));
    await net.settle();
    await next2.signIn(relay);
    await handOver(relay, next2, moveOf(old2, next2));
    await net.pass(const Duration(hours: 24, minutes: 1));
    await tablet1.signIn(relay, device: '3c' * 16);
    tablet1.say(acct2.signed('acct-wasnt', 'wasnt', tablet1.id, {'d': tablet}, at: net.clock));
    expect((await lastDir(tablet1, 'acct-wasnt'))['err'], startsWith('It is more than a day since this account moved'));
    expect(relay.moves.of(old2.id)!.contested, isFalse);
  });

  test('acct-move leaves a tombstone: both blobs and the device list gone, and a sign-in to the old account told it moved', () async {
    final dir = Directory.systemTemp.createTempSync('moves-acct');
    addTearDown(() => dir.deleteSync(recursive: true));
    final relay = TestRelay(net, 'box.test', withAccounts: true);
    // The accounts written to a folder, to look at what is kept.
    final accounts = Accounts(dataDir: dir, handles: relay.handles, moves: relay.moves, now: net.now)..load();
    final hub = Hub(now: net.now, handles: relay.handles, accounts: accounts, moves: relay.moves);
    final old = Install(), next = Install(), someone = Install();
    final oldAcct = AccountKey(old), newAcct = AccountKey(next);
    await old.signInTo(hub, device: '2b' * 16);
    await old.claim('maya');
    old.say(oldAcct.put(old.id, at: net.clock, password: 'old-pass', blobs: 'OLDBLOB'));
    final phone = 'a1' * 16;
    old.say(oldAcct.signed('acct-devices', 'devices', old.id, {'add': {'d': phone, 'n': 'Phone', 'p': 'ios', 'h': '2b' * 16}}, at: net.clock));
    await net.settle();
    expect(File('${dir.path}/accounts.json').readAsStringSync(), contains('OLDBLOB'));

    // The new identity: its own account, then the move, made on the listed phone.
    await next.signInTo(hub, device: '2b' * 16);
    next.say(newAcct.put(next.id, at: net.clock, password: 'new-pass', blobs: 'NEWBLOB'));
    final move = moveOf(old, next, d: phone);
    await net.settle();
    next.say(oldAcct.signed('acct-move', 'move', next.id, {'to': newAcct.address, 'move': move}, at: net.clock, also: [newAcct]));
    final moved = await lastDir(next, 'acct-move');
    final day = net.clock.toIso8601String().substring(0, 10);
    final tomb = {'a': oldAcct.address, 'to': newAcct.address, 'day': day, 'move': move};
    expect(moved, {'dir': 'acct-move', 'a': oldAcct.address, 'ok': true, 'moved': tomb});
    expect(relay.moves.of(old.id)!.listed, isTrue, reason: 'the identity\'s move taken with it, listed by the list as it stood');
    expect(relay.handles.usernameOf(next.id), 'maya');
    accounts.save();
    final kept = File('${dir.path}/accounts.json').readAsStringSync();
    expect(kept, isNot(contains('OLDBLOB')), reason: 'both blobs deleted');
    expect(kept, contains('NEWBLOB'));
    final keptTomb = ((jsonDecode(kept) as Map)['tombs'] as Map)[oldAcct.address] as Map;
    expect(keptTomb.containsKey('pw') || keptTomb.containsKey('seed'), isFalse);
    expect(accounts.listsDevice(old.id, '2b' * 16), isNull, reason: 'its device list gone');

    // Signing in by the old words, or asking as a device of the old account: moved.
    await someone.signInTo(hub);
    someone.say(oldAcct.signed('acct-seed', 'seed', someone.id, {}, at: net.clock));
    final seed = await lastDir(someone, 'acct-seed');
    expect(seed, {'dir': 'err', 'about': 'acct-seed', 'err': 'This account moved to new keys on $day. Sign in with your new recovery words or your new password.', 'moved': tomb});
    someone.say({'dir': 'acct-hello', 'a': oldAcct.address, 'd': phone});
    expect(await lastDir(someone, 'acct-hello'), containsPair('moved', tomb));

    // By username and password: the new account's settings, the old one's beside them; the old password says it moved,
    // the new one signs in.
    someone.say({'dir': 'acct-find', 'name': 'maya'});
    final found = await lastDir(someone, 'acct-find');
    expect(found['was'], containsPair('day', day));
    someone.say({'dir': 'acct-get', 'name': 'maya', 'auth': hexOf(AccountKey.proof('old-pass'))});
    expect(await lastDir(someone, 'acct-get'), containsPair('moved', tomb));
    someone.say({'dir': 'acct-get', 'name': 'maya', 'auth': hexOf(AccountKey.proof('new-pass'))});
    expect(await lastDir(someone, 'acct-get'), containsPair('blob', AccountKey.pwBlob('PW-NEWBLOB')));
    // A write to the old account: moved.
    someone.say(oldAcct.signed('acct-devices', 'devices', someone.id, {'add': {'d': 'e5' * 16}}, at: net.clock));
    expect(await lastDir(someone, 'acct-devices'), containsPair('moved', tomb));
  });

  test('a password sign-in where the username came with a move and no acct-move was made: moved, with the day of the move', () async {
    final relay = TestRelay(net, 'box.test', withAccounts: true);
    final old = Install(), next = Install(), someone = Install();
    final acct = AccountKey(old);
    await old.signIn(relay);
    await old.claim('maya');
    old.say(acct.put(old.id, at: net.clock, password: 'right', blobs: 'OLD'));
    await next.signIn(relay);
    await handOver(relay, next, moveOf(old, next));
    await someone.signIn(relay);
    someone.say({'dir': 'acct-find', 'name': 'maya'});
    final found = await lastDir(someone, 'acct-find');
    expect((found['moved'] as Map)['a'], acct.address);
    expect((found['moved'] as Map)['to'], isNull);
    someone.say(acct.signed('acct-seed', 'seed', someone.id, {}, at: net.clock));
    expect((await lastDir(someone, 'acct-seed'))['err'], startsWith('This account moved to new keys on'));
  });

  group('across relays', () {
    Future<(TestRelay, TestRelay)> boxAndNear() async {
      final urls = ['wss://box.test/hub', 'wss://near.test/hub'];
      final box = TestRelay(net, 'box.test', seed: 1, keep: urls);
      final near = TestRelay(net, 'near.test', seed: 2, keep: urls, roomHome: urls.first);
      await net.pass(const Duration(seconds: 1));
      await net.settle();
      expect(near.fed.roomsAway, isTrue);
      return (box, near);
    }

    test('a move taken on the box retires the id on the near relay: its connection there closed, its hello refused, packets refused', () async {
      final (box, near) = await boxAndNear();
      final old = Install(), next = Install(), friend = Install();
      await old.signIn(near, device: 'p');
      await friend.signIn(near);
      await next.signIn(box);
      final move = moveOf(old, next);
      expect(await handOver(box, next, move), containsPair('ok', true));
      await net.settle();
      expect(near.moves.retired(old.id), isTrue, reason: 'learnt by federation');
      expect(old.socket.isOpen, isFalse);
      expect(await Install.copyOf(old).signIn(near), {'ok': false, 'err': 'moved', 'move': move});
      final n = friend.send(old.id, [1]);
      await net.settle();
      expect(friend.answerTo(n), {'nak': n, 'err': 'moved'});
      expect(friend.said, anyElement(equals({'moved': old.id, 'move': move})));
    });

    test('a move handed in on the near relay goes to the box with its rooms, and from there to every relay', () async {
      final (box, near) = await boxAndNear();
      final old = Install(), next = Install();
      await old.signIn(box);
      await next.signIn(near);
      expect(await handOver(near, next, moveOf(old, next)), containsPair('ok', true), reason: 'answered by the box');
      await net.settle();
      expect([box.moves.retired(old.id), near.moves.retired(old.id)], [true, true]);
      expect(old.socket.isOpen, isFalse);
    });

    test('a relay linked later is told the moves of the last month as it links', () async {
      final (box, _) = await boxAndNear();
      final old = Install(), next = Install();
      await next.signIn(box);
      await handOver(box, next, moveOf(old, next));
      final late = TestRelay(net, 'late.test', seed: 3, keep: ['wss://box.test/hub']);
      await net.pass(const Duration(seconds: 1));
      await net.settle();
      expect(late.moves.retired(old.id), isTrue);
    });

    test('a contest, a "wasn\'t me" and a release said by the box are taken by the relays it keeps linked', () async {
      final (box, near) = await boxAndNear();
      final old = Install(), next = Install(), thief = Install();
      await next.signIn(box);
      await thief.signIn(box);
      await handOver(box, next, moveOf(old, next));
      await handOver(box, thief, moveOf(old, thief));
      await net.settle();
      expect(near.moves.of(old.id)!.contested, isTrue);
      expect(near.moves.of(old.id)!.contest!.n, thief.id);
      thief.say({'dir': 'release'});
      await net.settle();
      expect(near.moves.of(old.id)!.released, {thief.id});
      expect(near.moves.of(old.id)!.frozen, isFalse);
    });

    test('a move learnt from a home record retires the id on a relay that had never heard of it, and goes on with the record', () async {
      final far = TestRelay(net, 'far.test', seed: 5);
      final old = Install(), next = Install(), giver = Install();
      final move = moveOf(old, next);
      await giver.signIn(far);
      giver.say({'dir': 'home', 'rec': {...old.record([far.url]), 'm': move}});
      await net.settle();
      expect(far.moves.retired(old.id), isTrue);
      expect(far.moves.of(old.id)!.listed, isFalse);
      // A record carrying a move that isn't the record's own identity's is passed over.
      final other = Install();
      giver.say({'dir': 'home', 'rec': {...other.record([far.url]), 'm': moveOf(Install(), Install())}});
      await net.settle();
      expect(far.moves.count, 1);
    });

    test('a packet passed on to a relay that knows the old id moved is refused, and the sending relay learns the move', () async {
      final net0 = net;
      final a = TestRelay(net0, 'a.test', seed: 6);
      final b = TestRelay(net0, 'b.test', seed: 7);
      final old = Install(), next = Install(), friend = Install();
      // The old id lives on b, and moved there; a hasn't heard.
      await old.signIn(b);
      await old.giveHome(b);
      await next.signIn(b);
      await friend.signIn(a);
      await friend.giveHome(a);
      friend.say({'dir': 'home', 'rec': old.record([b.url], n: 1)});
      await net.settle();
      final move = moveOf(old, next);
      // b alone takes the move: a isn't linked to it yet.
      expect(b.moves.take(move).take, MoveTake.fresh);
      expect(a.moves.retired(old.id), isFalse);
      final n = friend.send(old.id, [1, 2]);
      await net.pass(const Duration(seconds: 1));
      await net.settle();
      expect(a.moves.retired(old.id), isTrue, reason: 'told by b as it refused the packet');
      expect(friend.answerTo(n), {'nak': n, 'err': 'moved'});
      expect(friend.said, anyElement(equals({'moved': old.id, 'move': move})));
    });

    test('rooms: a moved id can\'t be in a circle\'s rooms on the box through a near relay\'s link, even one that hasn\'t heard', () async {
      final (box, near) = await boxAndNear();
      const room = '0123456789abcdef0123456789abcdef';
      final token = 'ab' * 32;
      final old = Install(), next = Install(), member = Install();
      await member.signIn(box);
      member.say({'join': room, 'token': token});
      await old.signIn(near);
      old.say({'join': room, 'token': token});
      await net.settle();
      expect(box.hub.guestsOf(old.id), 1);
      await next.signIn(box);
      await handOver(box, next, moveOf(old, next));
      await net.settle();
      expect(box.hub.guestsOf(old.id), 0, reason: 'its connection held for the near relay let go on the box at once');
      expect(member.said.any((m) => m['room'] == room && m['went'] == old.id), isTrue);
      expect(old.socket.isOpen, isFalse, reason: 'and closed where it is, once the near relay hears');
      // A near relay that hasn't heard (said by hand over its link): nothing is taken from the old id.
      near.fed.roomTo(99, old.id, '', jsonEncode({'join': room, 'token': token}), over: near.fed.homeLinkNumber!);
      near.fed.roomTo(99, old.id, '', Uint8List.fromList([Hub.toRoomKept, ...unhex(room), 5, 5]), over: near.fed.homeLinkNumber!);
      await net.settle();
      expect(box.hub.guestsOf(old.id), 0);
      expect(member.frames.where((f) => f.length > 33 && f.sublist(33).join(',') == '5,5'), isEmpty);
    });
  });
}
