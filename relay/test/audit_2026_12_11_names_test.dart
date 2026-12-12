// ignore_for_file: unused_import, unused_element
/// What the audit of 2026-12-11 fixed in usernames, held here (the helpers are the proofs' own).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/invites.dart';
import 'package:ghost_relay/move.dart';
import 'package:ghost_relay/moves.dart';
import 'package:ghost_relay/names_chain.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:ghost_relay/stardust_v2.dart';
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

/// A chain that answers "nobody holds that name, nonce 0" after [wait]: what an RPC over the network is to the relay.
class SlowChain implements NamesChainRpc, StardustSend {
  SlowChain(this.wait);
  final Duration wait;
  var calls = 0;
  @override
  String get address => '0x00000000000000000000000000000000000000aa';
  @override
  Future<({String? data, String? revert})> call(String from, String to, List<int> data) async {
    calls++;
    await Future<void>.delayed(wait);
    return (data: '0x${'00' * 128}', revert: null);
  }

  @override
  Future<int?> receipt(String tx) async => null;
  @override
  Future<String?> send(String to, List<int> data, int gas) async => null;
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

  Future<Map<String, Object?>> ask(String id, Map<String, Object?> what) async {
    await accounts.said(id, what, tellOf(id));
    return last(id);
  }

  Future<Map<String, Object?>> say(String id, Map<String, Object?> what) async {
    await handles.said(id, what, tellOf(id));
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
    dir = Directory.systemTemp.createTempSync('audit1211');
    texts = FakeTexts();
    heard.clear();
    tells.clear();
    clock = DateTime.now();
    handles = Handles(dataDir: dir, texts: texts, now: () => clock)..load();
    accounts = Accounts(dataDir: dir, handles: handles, now: () => clock)..load();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  for (final chain in [false, true]) {
    test('M16: of two claims of one free name that cross${chain ? ' while the chain is read' : ''}, one is told taken; a name is let go only by its holder', () async {
      if (chain) {
        final slow = SlowChain(const Duration(milliseconds: 30));
        handles.namesChain = NamesChain(config: NamesChainConfig(chainId: 10143, rpc: const [], contract: '0x00000000000000000000000000000000000000bb'), rpc: slow, payer: slow);
      }
      final a1 = Who(), a2 = Who();
      await claim(a1, 'attacker.one');
      await claim(a2, 'attacker.two');
      final f1 = handles.said(a1.id, {'dir': 'claim', 'name': 'victoria'}, tellOf(a1.id));
      final f2 = handles.said(a2.id, {'dir': 'claim', 'name': 'victoria'}, tellOf(a2.id));
      await Future.wait([f1, f2]);
      expect([last(a1.id)['ok'], last(a2.id)['ok']], unorderedEquals([true, false]));
      final won = last(a1.id)['ok'] == true ? a1 : a2, lost = identical(won, a1) ? a2 : a1;
      expect(last(lost.id)['err'], 'taken');
      expect(handles.holderOf('victoria'), won.id);
      // The one refused still holds the name it had, and nothing else.
      expect((await say(lost.id, {'dir': 'name'}))['k'], Handles.nameKey(identical(lost, a1) ? 'attacker.one' : 'attacker.two'));
      // The winner lets it go; Victoria claims it; nothing the other does takes it from her.
      await say(won.id, {'dir': 'release'});
      final victoria = Who();
      await claim(victoria, 'victoria');
      expect(await say(lost.id, {'dir': 'claim', 'name': 'attacker.three'}), containsPair('ok', true));
      await say(lost.id, {'dir': 'release'});
      expect(handles.holderOf('victoria'), victoria.id);
    });
  }

  test('L22: a handles.json that cannot be read is set aside, not written over', () async {
    final w = Who();
    await claim(w, 'maya');
    handles.save();
    final f = File('${dir.path}/handles.json');
    final torn = f.readAsStringSync().substring(0, 40);
    f.writeAsStringSync(torn);
    final again = Handles(dataDir: dir, texts: texts, now: () => clock)..load();
    expect(again.holderOf('maya'), isNull);
    final aside = dir.listSync().whereType<File>().where((x) => x.path.contains('handles.json.unreadable-')).toList();
    expect(aside, hasLength(1));
    expect(aside.single.readAsStringSync(), torn);
  });
}
