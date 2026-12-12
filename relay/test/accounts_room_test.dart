import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/kept_whole.dart';
import 'package:ghost_relay/move.dart';
import 'package:ghost_relay/moves.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:test/test.dart';

/// The relay's second audit, 2026-12-12, H2: a share of the accounts for each place held nobody (one address is a place
/// of its own through each relay), what all of them might be was near the whole of what the relay may have, and
/// writing them took ten times that again.

final _rnd = Random(3);
List<int> _bytes(int n) => [for (var i = 0; i < n; i++) _rnd.nextInt(256)];

class _Who {
  final identity = _bytes(32), account = _bytes(32);
  late final key = P256.publicOf(identity);
  late final id = hexOf(sha256(key).sublist(0, 16));
  late final address = Secp256k1.addressOfScalar(account);

  Map<String, Object?> put(int size, DateTime at, {String? by}) {
    final pw = jsonEncode({'v': 1, 'k': 'argon2id', 'm': 65536, 't': 3, 'p': 1, 's': 'AA==', 'c': 'x' * min(size ~/ 2, 60000)});
    final body = jsonEncode({
      'op': 'put', 'a': address, 'by': by ?? id, 'at': at.millisecondsSinceEpoch, 'id': id, 'key': base64Encode(key), //
      'bind': base64Encode(P256.sign(identity, utf8.encode('ghost-account bind v1|${address.toLowerCase()}'), _bytes(32))),
      'pw': pw, 'pwv': 'ab' * 32, 'seed': 's' * (size - pw.length), 'n': _rnd.nextInt(1 << 30),
    });
    return {'dir': 'acct-put', 'body': body, 'sig': _sign(body)};
  }

  String _sign(String body) => hexOf(Secp256k1.sign(account, utf8.encode(body), _bytes(32)));

  Map<String, Object?> devices(DateTime at, Map<String, Object?> more) {
    final body = jsonEncode({'op': 'devices', 'a': address, 'by': id, 'at': at.millisecondsSinceEpoch, 'n': _rnd.nextInt(1 << 30), ...more});
    return {'dir': 'acct-devices', 'body': body, 'sig': _sign(body)};
  }

  /// This account moving to [next]'s, said by [next]'s install.
  Map<String, Object?> moveTo(_Who next, DateTime at) {
    final move = MoveStatement.make(identity, next.identity, t: at.millisecondsSinceEpoch, nonce: () => _bytes(32));
    final body = jsonEncode({'op': 'move', 'a': address, 'to': next.address, 'by': next.id, 'at': at.millisecondsSinceEpoch, 'move': move});
    return {'dir': 'acct-move', 'body': body, 'sig': _sign(body), 'sig2': next._sign(body)};
  }
}

void main() {
  late Directory dir;
  late DateTime clock;
  late Accounts accounts;
  var place = 0;

  Accounts open({int? newADay}) => Accounts(dataDir: dir, handles: Handles()..load(), moves: Moves(now: () => clock), now: () => clock, newADay: newADay)..load();
  setUp(() {
    dir = Directory.systemTemp.createTempSync('room');
    clock = DateTime.utc(2026, 12, 12, 10);
    accounts = open();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<String?> put(_Who w, int size) async {
    Map? got;
    // Each from a place of its own, so only what everyone together may do is in the way.
    await accounts.said(w.id, w.put(size, clock), (m) => got = m, place: '10.${place >> 16 & 255}.${place >> 8 & 255}.${place++ & 255}');
    return got!['err'] as String?;
  }

  Future<String?> say(String id, Map<String, Object?> m, {String at = '203.0.113.9'}) async {
    Map? got;
    await accounts.said(id, m, (x) => got = x, place: at);
    return got!['err'] as String?;
  }

  const noMore = 'No more accounts can be made on this server just now.';
  const noRoom = 'This server has no room for a bigger backup just now. Try again tomorrow.';

  /// A file of made-up accounts, [each] bytes apiece, made on [day], [total] in all.
  void fill(int total, int each, {String day = '2026-12-01'}) {
    accounts.save();
    final f = File('${dir.path}/accounts.json');
    final had = f.existsSync() ? (KeptWhole.read(f) as Map)['accounts'] as Map : {};
    KeptWhole(f).now({
      'v': 1,
      'accounts': {
        ...had,
        for (var i = 0; i <= total ~/ each; i++) '0x${'$i'.padLeft(40, 'f')}': {'id': '$i'.padLeft(32, 'e'), 'key': '', 'bind': '', 'pw': 'p' * (each ~/ 2), 'pwv': '', 'seed': 's' * (each ~/ 2), 'at': day, 'devices': <Object?>[]},
      },
    });
    accounts = open();
  }

  test('a day\'s new accounts are held for everyone together, across a restart, and who is here already still saves', () async {
    final mine = _Who();
    expect(await put(mine, 2000), isNull);
    var made = 1;
    String? refused;
    while (refused == null) {
      refused = await put(_Who(), 120000);
      if (refused == null) made++;
    }
    expect(refused, noMore);
    expect(made, lessThan(40), reason: '4 MB of the largest');
    expect(accounts.bytesKept, lessThanOrEqualTo(accounts.newBytesADay));
    accounts.save();
    accounts = open();
    expect(await put(_Who(), 120000), noMore, reason: 'a restart gives no more');
    expect(await put(mine, 2000), isNull);
    expect(await put(mine, 50000), isNull, reason: 'what those here may grow is counted apart');
    clock = clock.add(const Duration(days: 1));
    expect(await put(_Who(), 120000), isNull);
  });

  test('a count of new accounts, however small', () async {
    fill(Accounts.newAccountsADay * 1000, 1000, day: '2026-12-12');
    expect(await put(_Who(), 1000), noMore);
    clock = clock.add(const Duration(days: 1));
    expect(await put(_Who(), 1000), isNull);
  });

  test('full for new ones: nobody new, and those here grow on', () async {
    final mine = _Who();
    expect(await put(mine, 2000), isNull);
    fill(accounts.maxBytesForNew, 100000);
    expect(await put(_Who(), 2000), noMore);
    expect(await put(mine, 60000), isNull);
  });

  test('full for everyone: a small backup is saved, a large one that grew a little is too, one that takes no more always', () async {
    final small = _Who(), large = _Who();
    expect(await put(small, 1200), isNull);
    expect(await put(large, 100000), isNull);
    fill(accounts.maxBytes, 100000);
    expect(accounts.bytesKept, greaterThan(accounts.maxBytes));
    expect(await put(small, 4000), isNull);
    expect(await put(small, 6000), noRoom);
    expect(await put(large, 100400), isNull);
    expect(await put(large, 100900), isNull);
    expect(await put(large, 101400), noRoom, reason: 'a kilobyte a day');
    expect(await put(large, 99000), isNull);
    expect(await put(large, 99000), isNull);
    expect(accounts.accountOf(large.id), isNotNull);
  });

  test('past all of it: what takes no more room is still saved', () async {
    final mine = _Who();
    expect(await put(mine, 2000), isNull);
    fill(accounts.maxBytesAtAll, 100000);
    expect(await put(mine, 2100), noRoom);
    expect(await put(mine, 2040), isNull, reason: 'the same kilobyte');
    expect(await put(mine, 2000), isNull);
  });

  test('starting over with new keys goes on when no more accounts are taken: one at a time, until the old one is moved', () async {
    const share = 'Too many accounts were made or grown from where you are today. Try again tomorrow.';
    accounts = open(newADay: 2);
    final me = _Who(), next = _Who(), other = _Who(), third = _Who(), fourth = _Who();
    expect(await put(me, 9000), isNull);
    expect(await put(_Who(), 1200), isNull);
    expect(await put(_Who(), 1200), noMore);
    expect(await say(me.id, next.put(9000, clock, by: me.id)), noMore, reason: 'made today: made-up ones would each make one more');
    clock = clock.add(Accounts.startsOverAfter);
    expect([await put(_Who(), 1200), await put(_Who(), 1200), await put(_Who(), 1200)], [null, null, noMore]);
    // As the app does it: the new account first, over the old identity's connection, and the move after.
    expect(await say(me.id, other.put(11000, clock, by: me.id)), noMore, reason: 'no bigger than the old one, but for a little');
    expect(await say(me.id, next.put(9500, clock, by: me.id)), isNull);
    expect(await say(me.id, other.put(9000, clock, by: me.id)), noMore, reason: 'one is waiting');
    expect(await say(next.id, other.put(9000, clock, by: next.id)), noMore, reason: 'nor one from the one waiting');
    // All of it as it was after a restart, and after the new one saves itself.
    expect(await say(next.id, next.put(9400, clock)), isNull);
    accounts.save();
    accounts = open(newADay: 3);
    expect(await put(_Who(), 1200), isNull, reason: 'the one waiting is none of the day\'s');
    expect(await say(me.id, other.put(9000, clock, by: me.id)), noMore);
    expect(await say(next.id, other.put(9000, clock, by: next.id)), noMore);
    expect(await say(next.id, me.moveTo(next, clock)), isNull);
    expect(accounts.accountOf(me.id), isNull);
    expect(accounts.accountOf(next.id), next.address.toLowerCase());
    // Moved: it is an account like any, and may start over in its turn, a week on; nobody else may.
    expect(await say(next.id, third.put(9000, clock, by: next.id)), noMore);
    clock = clock.add(Accounts.startsOverAfter);
    expect([for (var i = 0; i < 4; i++) await put(_Who(), 1200)], [null, null, null, noMore]);
    expect(await say(next.id, third.put(9000, clock, by: next.id)), isNull);
    expect(await put(fourth, 1200), noMore);

    // And where its place has had its share for the day, as a thief at the same address can see to.
    clock = clock.add(const Duration(days: 1));
    accounts.save();
    accounts = open();
    final own = _Who(), owns = _Who();
    expect(await say(own.id, own.put(5000, clock)), isNull);
    clock = clock.add(Accounts.startsOverAfter);
    String? refused;
    while (refused == null) {
      final w = _Who();
      refused = await say(w.id, w.put(120000, clock));
    }
    expect(refused, share);
    expect(await say(own.id, owns.put(5000, clock, by: own.id)), isNull);
  });

  test('made-up accounts each starting over take no more than their share, and leave those here room to save', () async {
    accounts = Accounts(dataDir: dir, handles: Handles()..load(), now: () => clock, megabytes: 1)..load();
    final mine = _Who(), next = _Who(), made = <_Who>[];
    expect(await put(mine, 9000), isNull);
    for (;;) {
      final w = _Who();
      if (await put(w, 60000) != null) break;
      made.add(w);
    }
    clock = clock.add(Accounts.startsOverAfter);
    final before = accounts.bytesKept;
    for (final w in made) {
      await say(w.id, _Who().put(60000, clock, by: w.id));
    }
    expect(accounts.bytesKept - before, inInclusiveRange(1, accounts.growthADay));
    expect(await put(mine, 12000), isNull);
    expect(await say(mine.id, next.put(9000, clock, by: mine.id)), isNull);
  });

  test('what is kept of devices taken off counts as growth: the day\'s, and the place\'s', () async {
    final w = _Who();
    expect(await put(w, 1200), isNull);
    fill(accounts.maxBytes, 100000);
    // Full: the device still goes, and nothing more is kept of it.
    final before = accounts.bytesKept;
    for (var i = 0; i < 25; i++) {
      final d = hexOf(_bytes(16));
      expect(await say(w.id, w.devices(clock, {'add': {'d': d, 'n': 'n', 'p': 'ios'}})), isNull);
      Map? got;
      await accounts.said(w.id, w.devices(clock, {'remove': d, 'x': 'x' * 1700}), (x) => got = x, place: '203.0.113.9');
      expect(got!['list'], isEmpty);
    }
    expect(accounts.bytesKept, before);
    // And by its place: sixty accounts of twenty removals each are more than what one place may add in a day.
    dir.deleteSync(recursive: true);
    dir.createSync();
    accounts = open();
    final many = [for (var i = 0; i < 60; i++) _Who()];
    for (final x in many) {
      expect(await say(x.id, x.put(1200, clock)), isNull);
    }
    for (final x in many) {
      for (var i = 0; i < 20; i++) {
        final d = hexOf(_bytes(16));
        await say(x.id, x.devices(clock, {'add': {'d': d, 'n': 'n', 'p': 'ios'}}));
        await say(x.id, x.devices(clock, {'remove': d, 'x': 'x' * 1700}));
      }
    }
    // Past its share each may still fill the kilobyte it is in.
    expect(accounts.bytesKept, lessThanOrEqualTo(Accounts.putBytesADayAPlace + 1024 * many.length));
  });

  test('the limits are settings; one that is no number over 0 is the default', () async {
    final as = Accounts(dataDir: dir, newADay: 2, most: 3, megabytes: 24);
    expect((as.newADay, as.most, as.maxBytesForNew, as.maxBytes, as.maxBytesAtAll), (2, 3, 24 << 20, 36 << 20, 60 << 20));
    final wrong = Accounts(dataDir: dir, newADay: 0, most: -1, megabytes: null);
    expect((wrong.newADay, wrong.most, wrong.megabytes), (500, 2000, 16));
    expect((wrong.newBytesADay, wrong.growthADay), (4000 << 10, 4 << 20));
    accounts = Accounts(dataDir: dir, handles: Handles()..load(), now: () => clock, newADay: 2, most: 3)..load();
    expect([await put(_Who(), 1000), await put(_Who(), 1000), await put(_Who(), 1000)], [null, null, noMore]);
    clock = clock.add(const Duration(days: 1));
    expect([await put(_Who(), 1000), await put(_Who(), 1000)], [null, noMore], reason: 'three in all');
  });

  test('a file written and read in pieces is the same file', () async {
    final f = File('${dir.path}/x.json');
    final all = {
      'v': 1,
      'words': [for (var i = 0; i < 3000; i++) 'é😀"\\\n$i ${'z' * (i % 97)}'],
      'long': '→' * 200000,
      'none': null,
      'n': [1, -2.5, true],
    };
    for (final write in [() async => KeptWhole(f).now(all), () => KeptWhole(f).soon(() => all)]) {
      await write();
      expect(f.readAsStringSync(), jsonEncode(all));
      expect(KeptWhole.read(f), all);
      if (!Platform.isWindows) expect(f.statSync().mode & 0x1ff, 0x180);
      f.deleteSync();
    }
    // Cut short, it is not read as if it were whole.
    f.writeAsStringSync(jsonEncode(all).substring(0, 150000));
    expect(() => KeptWhole.read(f), throwsFormatException);
    f.writeAsStringSync('');
    expect(() => KeptWhole.read(f), throwsA(anything));
  });
}
