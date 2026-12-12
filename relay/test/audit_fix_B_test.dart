// What the audit of 2026-12-11 found in accounts, usernames, texts, invites and moves, fixed: each test fails without
// its fix. Nothing here speaks to any network.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/move.dart';
import 'package:ghost_relay/moves.dart';
import 'package:ghost_relay/invite_rewards.dart';
import 'package:ghost_relay/keccak.dart';
import 'package:ghost_relay/kept_whole.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:ghost_relay/texts.dart';
import 'package:test/test.dart';

final _rnd = Random(11);
List<int> _bytes(int n) => [for (var i = 0; i < n; i++) _rnd.nextInt(256)];
String _hexId() => hexOf(_bytes(16));

String pwBlob(String c, {int salt = 1}) => jsonEncode({'v': 1, 'k': 'argon2id', 'm': 65536, 't': 3, 'p': 1, 's': base64Encode(List.filled(16, salt)), 'c': c});
List<int> _proof(String password) => sha256(utf8.encode('proof|$password'));
final right = hexOf(_proof('right'));

class Who {
  Who() : identity = _bytes(32), account = _bytes(32);
  final List<int> identity;
  final List<int> account;
  late final List<int> key = P256.publicOf(identity);
  late final String id = hexOf(sha256(key).sublist(0, 16));
  late final String address = Secp256k1.addressOfScalar(account);

  Map<String, Object?> signed(String dir, String op, String by, Map<String, Object?> more, {DateTime? at}) {
    final body = jsonEncode({'op': op, 'a': address, 'by': by, 'at': (at ?? DateTime.now()).millisecondsSinceEpoch, ...more});
    return {'dir': dir, 'body': body, 'sig': hexOf(Secp256k1.sign(account, utf8.encode(body), _bytes(32)))};
  }

  Map<String, Object?> put(String by, {String? pw, String seed = 'SEED-BLOB', DateTime? at}) => signed('acct-put', 'put', by, {
        'id': id,
        'key': base64Encode(key),
        'bind': base64Encode(P256.sign(identity, utf8.encode('ghost-account bind v1|${address.toLowerCase()}'), _bytes(32))),
        'pw': pw ?? pwBlob('PW'),
        'pwv': hexOf(sha256(_proof('right'))),
        'seed': seed,
      }, at: at);
}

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

void main() {
  late Directory dir;
  late FakeTexts texts;
  late Handles handles;
  late Accounts accounts;
  late DateTime clock;
  final heard = <String, List<Map<String, Object?>>>{};
  final tells = <String, void Function(Map<String, Object?>)>{};

  void Function(Map<String, Object?>) tellOf(String id) => tells[id] ??= (m) => (heard[id] ??= []).add(m);
  Map<String, Object?> last(String id) => heard[id]!.last;
  void come(String id, [List<int>? key]) {
    heard[id] ??= [];
    handles.came(id, tellOf(id), key: key ?? [2, ...List.filled(32, 7)]);
  }

  Future<Map<String, Object?>> ask(String id, Map<String, Object?> what, {String place = ''}) async {
    heard[id] ??= [];
    await accounts.said(id, what, tellOf(id), place: place);
    return last(id);
  }

  Future<Map<String, Object?>> say(String id, Map<String, Object?> what, {String place = ''}) async {
    heard[id] ??= [];
    await handles.said(id, what, tellOf(id), null, place);
    return last(id);
  }

  Future<void> claim(Who w, String name) async {
    come(w.id, w.key);
    expect(await say(w.id, {'dir': 'claim', 'name': name}), containsPair('ok', true));
  }

  Future<void> verify(Who w, String number) async {
    await say(w.id, {'dir': 'text', 'p': 'phone', 'handle': number});
    await say(w.id, {'dir': 'code', 'p': 'phone', 'handle': number, 'code': texts.sent[Handles.tidyNumber(number)]});
    expect(last(w.id), containsPair('dir', 'linked'));
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('auditFixB');
    texts = FakeTexts();
    heard.clear();
    tells.clear();
    clock = DateTime.now();
    PhoneKey.forgetForTest();
    handles = Handles(dataDir: dir, texts: texts, now: () => clock)..load();
    accounts = Accounts(dataDir: dir, handles: handles, now: () => clock)..load();
  });
  tearDown(() => dir.deleteSync(recursive: true));


  const wrongPw = 'That password isn\'t right.';
  Map<String, Object?> guess(String pw) => {'dir': 'acct-get', 'name': 'maya', 'auth': hexOf(_proof(pw))};
  int modeOf(String name) => File('${dir.path}/$name').statSync().mode & 0x1ff;

  Future<Who> maya({String? number}) async {
    final m = Who();
    await claim(m, 'maya');
    if (number != null) await verify(m, number);
    await ask(m.id, m.put(m.id));
    return m;
  }

  // --- Keccak on typed lists, and L25 ---------------------------------------------------------------------------------

  test('Keccak: the same answers as before at every block edge, and 190 KB in well under half a second (it took over two)', () {
    List<int> d(int n) => [for (var i = 0; i < n; i++) (i * 7 + 3) % 256];
    // From the List<int> version at 0fc90ea, which the app's pointycastle agrees with (accounts_test.dart).
    const was = {
      0: 'c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470',
      3: '7d228cdb40e661b0731cd20c876de675137701233a19b450a36e53a053407a22',
      135: '00ef96af9cf4b24c7f269d922294444a197d0a33638c2e56634c57e892103a8f',
      136: '742061bcad767ed4c4f5883b1dcb1aad11afdcc140dc469d953759b127b9f9ed',
      137: 'e3371f61e770abf254c34239c3b0099ad90594507415bc81dd0a10b9692bbf2a',
      272: 'ac141fd7b0a0ffcd2e967254d508da3ec616596493c36fa304425647d90e6de5',
      4097: '00b0021673b3f4497546cb3d5c369e1dd966be42923b9ded52fe914d2c3daaa6',
    };
    for (final e in was.entries) {
      expect(hexOf(keccak256(d(e.key))), e.value, reason: '${e.key} bytes');
    }
    final big = List<int>.filled(196513, 0x61);
    keccak256(big);
    final w = Stopwatch()..start();
    keccak256(big);
    expect(w.elapsedMilliseconds, lessThan(500));
  });

  test('L25 a signed body that is not a backup may be 4 KB and no more: a longer one is refused before it is hashed', () async {
    final m = await maya();
    final r = await ask(m.id, m.signed('acct-seed', 'seed', m.id, {'pad': 'x' * 5000}));
    expect(r['err'], 'That is not signed.');
    // A backup's own two blobs still go in whole.
    final w = Who();
    final pw = jsonEncode({'v': 1, 'k': 'argon2id', 'm': 65536, 't': 3, 'p': 1, 's': 'AA==', 'c': 'x' * (Accounts.maxBlob - 80)});
    expect(await ask(w.id, w.put(w.id, pw: pw, seed: 'y' * Accounts.maxBlob)), containsPair('ok', true));
  });

  // --- M17, L20: guesses by where they come from ----------------------------------------------------------------------

  test('M17 a stranger\'s wrong guesses from one place wait longer each time and stop at ten an hour; the owner, elsewhere, signs in at once', () async {
    await maya();
    var waited = 0;
    for (var i = 0; i < Accounts.guessesAnHourAPlace; i++) {
      var r = await ask(_hexId(), guess('g$i'), place: '203.0.113.9');
      if (i >= Accounts.guessWaitAfter) {
        expect(r['err'], startsWith('Too many tries for this account. Try again in '), reason: 'guess $i has to wait');
        final wait = Accounts.guessWaitFirst * (1 << (i - Accounts.guessWaitAfter)) + const Duration(seconds: 1);
        waited += wait.inSeconds;
        clock = clock.add(wait);
        r = await ask(_hexId(), guess('g$i'), place: '203.0.113.9');
      }
      expect(r['err'], wrongPw, reason: 'guess $i');
    }
    expect(waited, lessThan(3600));
    // The eleventh in the hour, however long it waits inside it.
    clock = clock.add(Duration(seconds: 3500 - waited));
    expect((await ask(_hexId(), guess('one more'), place: '203.0.113.9'))['err'], startsWith('Too many tries'));
    // Maya's new phone, at home: the right password, and the blob.
    final r = await ask(_hexId(), guess('right'), place: '198.51.100.4');
    expect(r['err'], isNull);
    expect(r['blob'], isNotNull);
  });

  test('M17 an account takes ${Accounts.guessesADay} tries a day from everywhere together, and then even the right password waits for tomorrow', () async {
    await maya();
    for (var i = 0; i < Accounts.guessesADay; i++) {
      expect((await ask(_hexId(), guess('g$i'), place: '203.0.113.${i ~/ 3}'))['err'], wrongPw, reason: 'guess $i');
    }
    expect((await ask(_hexId(), guess('right'), place: '198.51.100.4'))['err'], 'Too many tries for this account. Try again tomorrow.');
    // L20: the count is kept. The relay starts again, the same hour: still tomorrow.
    accounts.save();
    final again = Accounts(dataDir: dir, handles: handles, now: () => clock)..load();
    final phone = _hexId();
    heard[phone] = [];
    await again.said(phone, guess('right'), tellOf(phone), place: '198.51.100.4');
    expect(last(phone)['err'], 'Too many tries for this account. Try again tomorrow.');
    expect(modeOf('account-tries.json'), 0x180);
    expect(File('${dir.path}/account-tries.json').readAsStringSync(), isNot(contains('203.0.113')), reason: 'no address is written down');
    clock = clock.add(const Duration(hours: 25));
    await again.said(phone, guess('right'), tellOf(phone), place: '198.51.100.4');
    expect(last(phone)['blob'], isNotNull);
  });

  test('M17 where the place is not known (an older hub, a linked relay that names none) the account\'s ten an hour stand as before', () async {
    await maya();
    for (var i = 0; i < Accounts.getsForAccountAnHour; i++) {
      expect((await ask(_hexId(), guess('g$i'), place: i.isEven ? '' : 'relay.example|'))['err'], wrongPw);
    }
    expect((await ask(_hexId(), guess('right'), place: 'relay.example|'))['err'], 'Too many tries for this account. Try again in an hour.');
    // And someone whose place is known is not held by those.
    expect((await ask(_hexId(), guess('right'), place: '198.51.100.4'))['blob'], isNotNull);
  });

  test('M17 wrong numbers from a stranger\'s place leave the owner\'s right number, elsewhere, able to ask for its code', () async {
    await maya(number: '+1 415 555 0100');
    for (var i = 0; i < Accounts.numbersAnHourAPlace; i++) {
      // From the fourth on, a wait first, as with passwords.
      if (i >= Accounts.guessWaitAfter) clock = clock.add(const Duration(minutes: 2));
      expect((await ask(_hexId(), {'dir': 'acct-text', 'name': 'maya', 'number': '+1 415 555 02${10 + i}'}, place: '203.0.113.9'))['err'], 'That isn\'t the number verified on this account.');
    }
    expect((await ask(_hexId(), {'dir': 'acct-text', 'name': 'maya', 'number': '+1 415 555 0100'}, place: '203.0.113.9'))['err'], startsWith('Too many tries'));
    final before = texts.count;
    final r = await ask(_hexId(), {'dir': 'acct-text', 'name': 'maya', 'number': '+1 415 555 0100'}, place: '198.51.100.4');
    expect(r['err'], isNull);
    expect(texts.count, before + 1);
  });

  // --- M18: texts ---------------------------------------------------------------------------------------------------

  test('M18 one place has ${Handles.textsADayAPlace} texts a day to new numbers however many identities it makes; and with the relay\'s day spent, an account\'s own number is still texted its sign-in code', () async {
    await maya(number: '+1 415 555 0100');
    var n = 0, sent = 0;
    for (var hour = 0; hour < 6; hour++) {
      // Four identities made a moment ago, three numbers each: more than the place's hour.
      final two = [_hexId(), _hexId(), _hexId(), _hexId()];
      for (var i = 0; i < 4 * Handles.textsAnHour; i++) {
        final r = await say(two[i ~/ Handles.textsAnHour], {'dir': 'text', 'p': 'phone', 'handle': '+1212555${(1000 + n++)}'}, place: '203.0.113.9');
        if (r['err'] == null) sent++;
      }
      clock = clock.add(const Duration(minutes: 61));
    }
    expect(sent, Handles.textsADayAPlace);
    expect(texts.count, sent + 1);
    // Every other text of the day, from places not known (as an older hub would have them all).
    for (var i = 0; texts.count < 200 && i < 100; i++) {
      final s = _hexId();
      for (var j = 0; j < Handles.textsAnHour; j++) {
        await say(s, {'dir': 'text', 'p': 'phone', 'handle': '+1646555${(1000 + n++)}'});
      }
    }
    final sam = _hexId();
    expect((await say(sam, {'dir': 'text', 'p': 'phone', 'handle': '+1 650 555 0101'}, place: '198.51.100.7'))['err'], 'No more codes can be sent today. Try again tomorrow.');
    final before = texts.count;
    expect((await ask(_hexId(), {'dir': 'acct-text', 'name': 'maya', 'number': '+1 415 555 0100'}, place: '198.51.100.4'))['err'], isNull);
    expect(texts.count, before + 1);
  });

  // --- M19: what is kept, by place, and written off the relay's thread -----------------------------------------------

  test('M19 keep and curl-keep: one place adds ${Handles.keptADayAPlace >> 20} MB a day whatever identities it makes; another place is not refused', () async {
    final blob = 'A' * Handles.maxKept;
    var kept = 0;
    String? refused;
    for (var i = 0; i < 60 && refused == null; i++) {
      final r = await say(_hexId(), {'dir': i.isEven ? 'keep' : 'curl-keep', 'blob': i.isEven ? blob : 'B' * Handles.maxCurl}, place: '203.0.113.9');
      r['err'] == null ? kept += i.isEven ? Handles.maxKept : Handles.maxCurl : refused = r['err'] as String;
    }
    expect(refused, 'That is more than can be kept just now. Try again tomorrow.');
    expect(kept, lessThanOrEqualTo(Handles.keptADayAPlace));
    expect(handles.keptBytes, kept);
    expect(await say(_hexId(), {'dir': 'keep', 'blob': blob}, place: '198.51.100.4'), {'dir': 'keep', 'ok': true});
    // Taking one's own away gives the room back to the total.
    final mine = _hexId();
    await say(mine, {'dir': 'keep', 'blob': 'C' * 1000}, place: '198.51.100.4');
    final had = handles.keptBytes;
    await say(mine, {'dir': 'keep', 'blob': ''}, place: '198.51.100.4');
    expect(handles.keptBytes, had - 1000);
  });

  test('M19 accounts: one place adds ${Accounts.putBytesADayAPlace >> 20} MB a day to what every account shares; and the file is written without save(), for the relay\'s user alone', () async {
    final pw = jsonEncode({'v': 1, 'k': 'argon2id', 'm': 65536, 't': 3, 'p': 1, 's': 'AA==', 'c': 'x' * (Accounts.maxBlob - 80)});
    final seed = 'y' * Accounts.maxBlob;
    String? refused;
    var made = 0;
    for (var i = 0; i < 80 && refused == null; i++) {
      final w = Who();
      final r = await ask(w.id, w.put(w.id, pw: pw, seed: seed, at: clock), place: '203.0.113.9');
      r['err'] == null ? made++ : refused = r['err'] as String;
    }
    expect(refused, 'Too many accounts were made or grown from where you are today. Try again tomorrow.');
    expect(accounts.bytesKept, lessThanOrEqualTo(Accounts.putBytesADayAPlace + 4096 * made));
    final other = Who();
    expect(await ask(other.id, other.put(other.id, at: clock), place: '198.51.100.4'), containsPair('ok', true));
    // Nobody called save(): the words are made on another isolate and the file written behind.
    final f = File('${dir.path}/accounts.json');
    for (var i = 0; i < 100 && !(f.existsSync() && f.readAsStringSync().contains(other.address.toLowerCase())); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect((jsonDecode(f.readAsStringSync()) as Map)['accounts'], hasLength(made + 1));
    expect(modeOf('accounts.json'), 0x180);
    // And what stopping writes is the same file, whole.
    accounts.save();
    final again = Accounts(dataDir: dir, handles: handles, now: () => clock)..load();
    expect(again.count, made + 1);
  });

  // --- L21 ------------------------------------------------------------------------------------------------------------

  test('L21 acct-hello and badges are counted by place, far above what a household asks; acct-find still answers', () async {
    await maya();
    Map<String, Object?>? r;
    for (var i = 0; i <= Accounts.hellosAnHourAPlace; i++) {
      r = await ask('s${i % 50}', {'dir': 'acct-hello', 'a': '0x${'ab' * 20}', 'd': 'x'}, place: '203.0.113.9');
      if (i < Accounts.hellosAnHourAPlace) expect(r['err'], isNull);
    }
    expect(r!['err'], 'Too many lookups. Try again in a while.');
    expect((await ask('elsewhere', {'dir': 'acct-hello', 'a': '0x${'ab' * 20}', 'd': 'x'}, place: '198.51.100.4'))['err'], isNull);
    expect((await ask(_hexId(), {'dir': 'acct-find', 'name': 'maya'}, place: '203.0.113.9'))['kdf'], isNotNull);
    for (var i = 0; i <= Handles.badgesAnHourAPlace; i++) {
      r = await say('b${i ~/ 200}', {'dir': 'badges', 'ids': <String>[]}, place: '203.0.113.9');
      if (i < Handles.badgesAnHourAPlace) expect(r['err'], isNull);
    }
    expect(r!['err'], 'Too many lookups. Try again in a while.');
    expect((await say('b-else', {'dir': 'badges', 'ids': <String>[]}, place: '198.51.100.4'))['err'], isNull);
  });

  // --- L23: verified numbers under a key kept apart; files for the relay's user alone ---------------------------------

  test('L23 handles.json keeps a verified number\'s hashes under phone-key, not as a hash anyone can run numbers through; hello still gives the app its own hash', () async {
    final m = Who();
    await claim(m, 'maya');
    await verify(m, '+1 415 555 0100');
    final k = Handles.keyOf('phone', '+14155550100');
    handles.save();
    final text = File('${dir.path}/handles.json').readAsStringSync();
    expect(text, isNot(contains(k)));
    expect(text, isNot(contains(hexOf(sha256(utf8.encode('ghost-account v1|phone|+14155550100'))))));
    expect((jsonDecode(text) as Map)['pk'], 1);
    expect(modeOf('handles.json'), 0x180);
    expect(modeOf('phone-key'), 0x180);
    // Read again: everything as it was, on the wire and inside.
    final again = Handles(dataDir: dir, texts: texts, now: () => clock)..load();
    expect(again.phoneKeyOf(m.id), k);
    final said = <Map<String, Object?>>[];
    again.came(m.id, said.add, key: m.key);
    await again.said(m.id, {'dir': 'hello'}, said.add);
    final links = said.lastWhere((x) => x['dir'] == 'hello')['links'] as List;
    expect(links.single, containsPair('k', k));
  });

  test('L23 a handles.json from before is converted once, with the file as it was set aside; and it can be put back', () async {
    final m = Who();
    await claim(m, 'maya');
    await verify(m, '+1 415 555 0100');
    final k = Handles.keyOf('phone', '+14155550100');
    handles.save();
    // As the build before wrote it: plain hashes, no marker, no key.
    final f = File('${dir.path}/handles.json');
    final pk = PhoneKey.of(dir)!;
    final all = jsonDecode(f.readAsStringSync()) as Map;
    final phone = ((all['links'] as Map)[m.id] as Map)['phone'] as Map;
    phone['k'] = pk.open(phone['k'] as String);
    phone['a'] = pk.open(phone['a'] as String);
    expect(phone['k'], k);
    all.remove('pk');
    f.writeAsStringSync(jsonEncode(all));
    final before = f.readAsStringSync();
    File('${dir.path}/phone-key').deleteSync();
    PhoneKey.forgetForTest();
    final again = Handles(dataDir: dir, texts: texts, now: () => clock)..load();
    expect(again.phoneKeyOf(m.id), k);
    expect(f.readAsStringSync(), isNot(contains(k)), reason: 'written under the key as it is read');
    expect(File('${dir.path}/handles.json.before-phone-key').readAsStringSync(), before);
    expect(modeOf('handles.json.before-phone-key'), 0x180);
    expect(PhoneKey.isIn(dir), isTrue);
  });

  test('L23 with phone-key gone and numbers kept under it: said, nothing verified, the file\'s numbers left exactly as they are, and no new key made', () async {
    final m = Who();
    await claim(m, 'maya');
    await verify(m, '+1 415 555 0100');
    handles.save();
    final f = File('${dir.path}/handles.json');
    final kept = (((jsonDecode(f.readAsStringSync()) as Map)['links'] as Map)[m.id] as Map)['phone'];
    final key = File('${dir.path}/phone-key').readAsStringSync();
    File('${dir.path}/phone-key').deleteSync();
    PhoneKey.forgetForTest();
    final lost = Handles(dataDir: dir, texts: texts, now: () => clock)..load();
    expect(lost.phoneKeyLost, isTrue);
    expect(lost.phoneKeyOf(m.id), isNull);
    expect(lost.holderOf('maya'), m.id, reason: 'everything else is read');
    expect(await lost.sendCode(_hexId(), '+16505550101'), 'Verifying a number by text is not working on this server just now.');
    lost.save();
    expect(PhoneKey.isIn(dir), isFalse);
    expect((((jsonDecode(f.readAsStringSync()) as Map)['links'] as Map)[m.id] as Map)['phone'], kept);
    // The key put back: the number is there again.
    File('${dir.path}/phone-key').writeAsStringSync(key);
    PhoneKey.forgetForTest();
    final back = Handles(dataDir: dir, texts: texts, now: () => clock)..load();
    expect(back.phoneKeyOf(m.id), Handles.keyOf('phone', '+14155550100'));
  });

  test('L23 going back: with phone-key.off in the data folder the numbers are read under the key and written plain again, as the build before reads them', () async {
    final m = Who();
    await claim(m, 'maya');
    await verify(m, '+1 415 555 0100');
    handles.save();
    final k = Handles.keyOf('phone', '+14155550100');
    final f = File('${dir.path}/handles.json');
    expect(f.readAsStringSync(), isNot(contains(k)));
    File('${dir.path}/phone-key.off').writeAsStringSync('');
    final again = Handles(dataDir: dir, texts: texts, now: () => clock)..load();
    expect(again.phoneKeyOf(m.id), k);
    final all = jsonDecode(f.readAsStringSync()) as Map;
    expect(all.containsKey('pk'), isFalse);
    expect((((all['links'] as Map)[m.id] as Map)['phone'] as Map)['k'], k);
  });

  test('L23 the hashes installs watch for (their contacts\' numbers), and those waiting to be told of, are kept under the key too; with the key gone they stay in the file as they are', () async {
    final m = Who();
    await claim(m, 'maya');
    final k = Handles.keyOf('phone', '+14155550100');
    // A friend with Maya's number in their contacts watches for it.
    final friend = _hexId();
    come(friend);
    await say(friend, {'dir': 'watch', 'add': [k]});
    handles.save();
    final f = File('${dir.path}/handles.json');
    final all = jsonDecode(f.readAsStringSync()) as Map;
    expect((all['watch'] as Map)[friend], hasLength(1));
    expect(f.readAsStringSync(), isNot(contains(k)));
    // Read again and written plain (phone-key.off): the same hashes come back.
    File('${dir.path}/phone-key.off').writeAsStringSync('');
    Handles(dataDir: dir, texts: texts, now: () => clock).load();
    final plain = jsonDecode(f.readAsStringSync()) as Map;
    expect((plain['watch'] as Map)[friend], [k]);
    // A hash waiting to be told of (another network's: a number is told to nobody), as a build before kept it.
    final k2 = Handles.keyOf('github', 'maya');
    plain['pending'] = {friend: [k2]};
    f.writeAsStringSync(jsonEncode(plain));
    // Under the key again, and the key gone: the lists are written back as the file had them.
    File('${dir.path}/phone-key.off').deleteSync();
    Handles(dataDir: dir, texts: texts, now: () => clock).load();
    final kept = jsonDecode(f.readAsStringSync()) as Map;
    expect((kept['watch'] as Map)[friend], isNot([k]));
    expect((kept['pending'] as Map)[friend], hasLength(1));
    expect((kept['pending'] as Map)[friend], isNot([k2]));
    final key = File('${dir.path}/phone-key').readAsStringSync();
    File('${dir.path}/phone-key').deleteSync();
    PhoneKey.forgetForTest();
    final lost = Handles(dataDir: dir, texts: texts, now: () => clock)..load();
    final other = _hexId();
    lost.came(other, (_) {}, key: [2, ...List.filled(32, 7)]);
    await lost.said(other, {'dir': 'watch', 'add': ['ab' * 32]}, (_) {});
    lost.save();
    final after = jsonDecode(f.readAsStringSync()) as Map;
    expect(after['watch'], kept['watch']);
    expect(after['pending'], kept['pending']);
    // The key put back: both read as they were.
    File('${dir.path}/phone-key').writeAsStringSync(key);
    File('${dir.path}/phone-key.off').writeAsStringSync('');
    PhoneKey.forgetForTest();
    Handles(dataDir: dir, texts: texts, now: () => clock).load();
    final back = jsonDecode(f.readAsStringSync()) as Map;
    expect((back['watch'] as Map)[friend], [k]);
    expect((back['pending'] as Map)[friend], [k2]);
  });

  test('L23 whoKept: someone by their number, for what keeps it in a file: the number\'s hash under the key, the same every time and after a restart', () async {
    final m = Who();
    await claim(m, 'maya');
    expect(handles.whoKept(m.id), isNull);
    await verify(m, '+1 415 555 0100');
    final k = Handles.keyOf('phone', '+14155550100');
    expect(handles.whoOf(m.id), 'phone|$k');
    final kept = handles.whoKept(m.id)!;
    expect(kept, startsWith('phone|'));
    expect(kept, isNot(contains(k)));
    expect(kept, PhoneKey.of(dir)!.sealWho('phone|$k'));
    expect(handles.whoKept(m.id), kept);
    expect(handles.keptWho('mastodon|abc'), 'mastodon|abc');
    handles.save();
    final again = Handles(dataDir: dir, texts: texts, now: () => clock)..load();
    expect(again.whoKept(m.id), kept);
  });

  test('L23 the files as they were before the key hold bare hashes: each is deleted a fortnight after it was made, as the relay starts and as it sweeps', () {
    final old = File('${dir.path}/handles.json.before-phone-key')..writeAsStringSync('{}');
    final other = File('${dir.path}/invites.json.before-phone-key')..writeAsStringSync('{}');
    old.setLastModifiedSync(clock.subtract(const Duration(days: 13)));
    other.setLastModifiedSync(clock.subtract(const Duration(days: 15)));
    Handles(dataDir: dir, texts: texts, now: () => clock).load();
    expect(other.existsSync(), isFalse);
    expect(old.existsSync(), isTrue);
    clock = clock.add(const Duration(days: 2));
    handles.sweep();
    expect(old.existsSync(), isFalse);
    expect(File('${dir.path}/phone-key').existsSync() || !File('${dir.path}/handles.json').existsSync(), isTrue);
  });

  test('L23 invite_rewards.json keeps numbers\' hashes and the someones made of them under the same key, and reads them back', () {
    final h = Handles.keyOf('phone', '+14155550100');
    InviteRewards make() => InviteRewards(giveBound: (_, n, _) => n, takeBack: (_, n, _) => n, phoneKeyOf: (_) => null, whoOf: (_) => null, sinceOf: (_) => null, established: (_) => false, dataDir: dir, now: () => clock);
    final r = make()..left('inviter', h);
    r.save();
    final text = File('${dir.path}/invite_rewards.json').readAsStringSync();
    expect(text, isNot(contains(h)));
    expect(modeOf('invite_rewards.json'), 0x180);
    final again = make()..load();
    again.save();
    again.left('another', h);
    again.save();
    expect(File('${dir.path}/invite_rewards.json').readAsStringSync(), text, reason: 'the first invite for the number stands: it was read back as the same hash');
  });

  // --- M5, M19: moves -------------------------------------------------------------------------------------------------

  Map<String, Object> move() => MoveStatement.make(_bytes(32), _bytes(32), t: clock.millisecondsSinceEpoch, nonce: () => _bytes(32));

  test('M5 moves from a relay that is not kept: capped for each such relay and in all, kept apart, not said on, and forgotten after ${Moves.farLife.inDays} days', () async {
    final moves = Moves(dataDir: dir, now: () => clock, farMost: 5, farADay: 3);
    final told = <MoveEntry>[];
    moves.listen((e, _) {
      told.add(e);
      moves.save();
    });
    for (var i = 0; i < 3; i++) {
      expect(moves.merge({'move': move()}, from: 'wss://one.example'), isTrue);
    }
    expect(moves.merge({'move': move()}, from: 'wss://one.example'), isFalse, reason: 'its day\'s share');
    expect(moves.merge({'move': move()}, from: 'wss://two.example'), isTrue);
    expect(moves.merge({'move': move()}, from: 'wss://two.example'), isTrue);
    expect(moves.merge({'move': move()}, from: 'wss://two.example'), isFalse, reason: 'as many as are kept from afar');
    expect(moves.farCount, 5);
    expect(told.every((e) => e.far), isTrue);
    expect(moves.since(const Duration(days: 31)), isEmpty, reason: 'not for saying to a relay as it links');
    // Each still retires its old id here.
    expect(moves.retired(told.first.o), isTrue);
    // The hub's save at each change wrote nothing: they are in a file of their own, written behind.
    expect(File('${dir.path}/moves.json').existsSync(), isFalse);
    // One this relay's own person says, and one a kept relay says: neither is far, both are kept for good.
    final own = move();
    expect(moves.take(own, place: '198.51.100.4').take, MoveTake.fresh);
    expect(moves.merge({'move': move(), 'listed': true, 'at': clock.millisecondsSinceEpoch}, trusted: true), isTrue);
    expect(moves.since(const Duration(days: 31)), hasLength(2));
    // A far one said here by its own install is this relay's own from then.
    expect(moves.take(told.first.move.json, place: '198.51.100.4').take, MoveTake.repeat);
    expect(told.first.far, isFalse);
    expect(moves.farCount, 4);
    moves.save(force: true);
    final again = Moves(dataDir: dir, now: () => clock)..load();
    expect(again.count, 7);
    expect(again.farCount, 4);
    expect(modeOf('moves.json'), 0x180);
    expect(modeOf('moves-far.json'), 0x180);
    clock = clock.add(Moves.farLife + const Duration(days: 1));
    again.settle();
    expect(again.farCount, 0);
    expect(again.count, 3);
    expect(again.retired(own['o'] as String), isTrue);
  });

  test('M19 moves: one place may say a few new ones a day; a repeat costs nothing; a place not known is not counted', () {
    final moves = Moves(now: () => clock, freshADay: 4);
    final mine = [for (var i = 0; i < 5; i++) move()];
    for (var i = 0; i < 4; i++) {
      expect(moves.take(mine[i], place: '203.0.113.9').take, MoveTake.fresh);
    }
    final fifth = moves.take(mine[4], place: '203.0.113.9');
    expect(fifth.take, MoveTake.busy);
    expect(fifth.entry, isNull);
    expect(moves.take(mine[0], place: '203.0.113.9').take, MoveTake.repeat);
    expect(moves.take(mine[4], place: '198.51.100.4').take, MoveTake.fresh);
    expect(moves.take(move()).take, MoveTake.fresh);
    expect(moves.take(move(), place: 'relay.example|').take, MoveTake.fresh);
  });
}
