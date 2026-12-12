import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/me/name_chain.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/move_statement.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/rpc.dart';

/// Usernames as records on Monad (lib/me/name_chain.dart): the bytes this device's key signs, held to the vector the
/// contract and the relay are held to; reading a record; how it compares with the relay; and the chain winning in a
/// lookup, as Matt chose (2026-12-10).
void main() {
  final vector = jsonDecode(File('test/vectors/name_chain_v1.json').readAsStringSync()) as Map<String, dynamic>;
  const contract = '0x5fbdb2315678afecb367f032d93f642f64180aa3';

  /// `holderOf`'s answer for [key] (or nobody), as the contract encodes `(bytes, bytes16, uint64)`.
  String answer(List<int>? key, {int since = 1767225600}) {
    String w(int v) => v.toRadixString(16).padLeft(64, '0');
    if (key == null) return '0x${w(96)}${w(0)}${w(0)}${w(0)}';
    final id = NetCrypto.hex(NetCrypto.sha256(key).sublist(0, 16));
    return '0x${w(96)}${id.padRight(64, '0')}${w(since)}${w(33)}${NetCrypto.hex(key).padRight(128, '0')}';
  }

  /// A Monad reader whose `holderOf` answers what [holder] says now.
  ChainRpc reader(String Function() holder, {List<String>? asked}) => ChainRpc(OwnChain.chain, post: (url, body) async {
    final j = jsonDecode(body) as Map;
    asked?.add((j['params'] as List).first['data'] as String);
    return (status: 200, body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': holder()}));
  });

  /// A Monad reader that says the key asked of holds the name hash [name] (null: none) with [nonce] its next.
  ChainRpc holding(String? name, {int nonce = 0, List<String>? asked}) => ChainRpc(OwnChain.chain, post: (url, body) async {
    final data = ((jsonDecode(body) as Map)['params'] as List).first['data'] as String;
    asked?.add(data);
    final word = data.startsWith(NameChain.nameOfSelector) ? (name ?? '0' * 64) : nonce.toRadixString(16).padLeft(64, '0');
    return (status: 200, body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': '0x$word'}));
  });

  late String? was;
  setUp(() {
    was = OwnChain.names;
    OwnChain.names = contract;
  });
  tearDown(() => OwnChain.names = was);

  test('a claim and a release are laid out as the shared vector, and its signatures check', () {
    final key = base64Decode(vector['key'] as String);
    for (final c in (vector['cases'] as List).cast<Map>()) {
      final bytes = NameChain.signedBytes(chainId: vector['chain'] as int, contract: vector['contract'] as String, op: c['op'] as int, nameKey: NetCrypto.unhex((vector['nameKey'] as String).substring(2)), key: key, nonce: c['nonce'] as int, deadline: c['deadline'] as int);
      expect(NetCrypto.hex(bytes), c['hex']);
      final r = NetCrypto.unhex((c['r'] as String).substring(2));
      expect(NetCrypto.verify(key, bytes, [...r, ...NetCrypto.unhex((c['s'] as String).substring(2))]), isTrue);
    }
    expect(Me.nameKeyOf('matt'), (vector['nameKey'] as String).substring(2));
    expect(NameChain.holderOfCall(Me.nameKeyOf('matt')), '0xfe6a9a8c${Me.nameKeyOf('matt')}');
  });

  test('a record is read back: its key and the id it makes; nobody; and an answer that isn\'t one is refused', () {
    final key = base64Decode(vector['key'] as String);
    final got = NameChain.holderFrom(answer(key))!;
    expect(got.key, vector['key']);
    expect(got.id, vector['id']);
    expect(NameChain.holderFrom(answer(null)), isNull);
    // An id that isn't its key's: a server making one up is caught.
    final bad = answer(key).replaceFirst(vector['id'] as String, 'ff' * 16);
    expect(() => NameChain.holderFrom(bad), throwsFormatException);
    expect(() => NameChain.holderFrom('0x00'), throwsFormatException);
  });

  group('compared with the relay', () {
    final alice = NetKeys.generate(), bob = NetKeys.generate();
    final aliceKey = base64Encode(alice.public), bobKey = base64Encode(bob.public);

    test('the same key, nothing there yet, and a move on its way are all well', () async {
      final nk = Me.nameKeyOf('matt');
      final same = await NameChain.compare(nk, relayId: alice.id, relayKey: aliceKey, via: reader(() => answer(alice.public)));
      expect(same.verdict, NameChainVerdict.same);
      final none = await NameChain.compare(nk, relayId: alice.id, relayKey: aliceKey, via: reader(() => answer(null)));
      expect(none.verdict, NameChainVerdict.notOnChain);
      final move = (await MoveStatement.make(KeysSigner(alice), KeysSigner(bob))).toJson();
      final moving = await NameChain.compare(nk, relayId: bob.id, relayKey: bobKey, move: move, via: reader(() => answer(alice.public)));
      expect(moving.verdict, NameChainVerdict.moving);
      // A move that isn't from the chain's key is no excuse.
      final carol = NetKeys.generate();
      final other = (await MoveStatement.make(KeysSigner(carol), KeysSigner(bob))).toJson();
      final not = await NameChain.compare(nk, relayId: bob.id, relayKey: bobKey, move: other, via: reader(() => answer(alice.public)));
      expect(not.verdict, NameChainVerdict.differs);
    });

    // The contracts' audit, M2 (2026-12-11): read through the relay, a relay that lied about a name could make the chain
    // agree with it. No reading of a name asks the relay now.
    test('a disagreement is said with the chain\'s holder, in one reading', () async {
      final asked = <String>[];
      final differs = await NameChain.compare(Me.nameKeyOf('matt'), relayId: bob.id, relayKey: bobKey, via: reader(() => answer(alice.public), asked: asked));
      expect(differs.verdict, NameChainVerdict.differs);
      expect([differs.chainId, differs.chainKey], [alice.id, aliceKey]);
      expect(asked, hasLength(1));
    });

    test('with no reader given, a name is asked of Monad\'s own server and never of the relay', () async {
      final was = ChainRpc.relayHub;
      addTearDown(() => ChainRpc.relayHub = was);
      var relayAsked = false;
      ChainRpc.relayHub = () {
        relayAsked = true;
        return 'wss://relay.test/hub';
      };
      final urls = <Uri>[];
      await HttpOverrides.runZoned(() async {
        final said = await NameChain.compare(Me.nameKeyOf('matt'), relayId: bob.id, relayKey: bobKey);
        expect(said.verdict, NameChainVerdict.unknown, reason: 'the server didn\'t answer');
        NameChain.forgetProofs();
        await expectLater(NameChain.proof(Me.nameKeyOf('matt')), throwsA(anything));
      }, createHttpClient: (_) => _Refusing(urls));
      expect(relayAsked, isFalse);
      expect(urls, isNotEmpty);
      expect(urls.map((u) => u.host).toSet(), {for (final u in OwnChain.chain.rpc) Uri.parse(u).host});
    });

    test('no contract, nothing read', () async {
      OwnChain.names = null;
      final off = await NameChain.compare(Me.nameKeyOf('matt'), relayId: alice.id, relayKey: aliceKey, via: reader(() => throw StateError('asked')));
      expect(off.verdict, NameChainVerdict.off);
    });
  });

  group('in Me', () {
    final alice = NetKeys.generate(), bob = NetKeys.generate();

    Future<Me> me(Map<String, dynamic> Function(Map<String, Object?> what) relay, {MemoryMeStore? store}) async {
      final m = Me.forTest();
      await m.start(store ?? MemoryMeStore(), ValueNotifier(0), () => null);
      m.asking = (what) async => relay(what);
      m.chainVia = holding(null);
      return m;
    }

    /// The relay's answer to `name`, that this install may put [k] on Monad.
    Map<String, dynamic> ready(String k, {int nonce = 0, bool on = false, String? n}) =>
        {'dir': 'name', 'k': k, 'n': ?n, 'chain': {'chainId': OwnChain.chain.id, 'contract': contract, 'on': on, 'nonce': nonce, 'ready': !on}};
    MemoryMeStore named(String name) => MemoryMeStore()..set('me_username', name);

    test('the chain wins a lookup where Monad names another key; the relay\'s stands where they agree', () async {
      final m = await me((w) => {'dir': 'whois', 'name': 'matt', 'id': bob.id, 'key': base64Encode(bob.public)});
      m.chainVia = reader(() => answer(alice.public));
      final found = await m.whois('matt');
      expect(found?.id, alice.id);
      expect(found?.key, base64Encode(alice.public));
      expect(m.chainSaid('@Matt')?.verdict, NameChainVerdict.differs);

      final agree = await me((w) => {'dir': 'whois', 'name': 'maya', 'id': bob.id, 'key': base64Encode(bob.public)});
      agree.chainVia = reader(() => answer(bob.public));
      expect((await agree.whois('maya'))?.id, bob.id);
      expect(agree.chainSaid('maya')?.verdict, NameChainVerdict.same);
    });

    test('a name the relay has frozen finds nobody, whatever the chain still names', () async {
      final m = await me((w) => {'dir': 'whois', 'name': 'matt', 'contested': true, 'old': alice.id, 'claims': const []});
      m.chainVia = reader(() => answer(alice.public));
      expect(await m.whois('matt'), isNull);
    });

    test('a name held a week is signed for this app\'s own contract, never the one the relay names', () async {
      final k = Me.nameKeyOf('matt');
      final sent = <Map<String, Object?>>[];
      var contractSaid = contract;
      final m = await me((w) {
        sent.add(w);
        if (w['dir'] == 'name') return {'dir': 'name', 'k': k, 'n': 'matt', 'chain': {'chainId': OwnChain.chain.id, 'contract': contractSaid, 'on': false, 'nonce': 4, 'ready': true}};
        return {'dir': 'name-chain', 'op': 'claim', 'ok': true, 'state': 'waiting'};
      }, store: named('matt'));
      m
        ..nameSigner = KeysSigner(alice)
        ..chainVia = holding(null, nonce: 4);
      await m.toChain();
      final claim = sent.lastWhere((w) => w['dir'] == 'name-chain');
      final bytes = NameChain.signedBytes(chainId: OwnChain.chain.id, contract: contract, op: 1, nameKey: NetCrypto.unhex(k), key: alice.public, nonce: 4, deadline: claim['deadline'] as int);
      expect(NetCrypto.verify(alice.public, bytes, base64Decode(claim['sig'] as String)), isTrue);

      sent.clear();
      contractSaid = '0x000000000000000000000000000000000000dead';
      await m.toChain();
      expect(sent.where((w) => w['dir'] == 'name-chain'), isEmpty);
    });

    test('a name on its way is read again until the relay has it on the chain, though the word it is done went elsewhere', () async {
      final k = Me.nameKeyOf('matt');
      var chain = <String, Object?>{'chainId': OwnChain.chain.id, 'contract': contract, 'on': false, 'nonce': 0, 'ready': true};
      final store = MemoryMeStore();
      final m = await me((w) {
        if (w['dir'] == 'name') return {'dir': 'name', 'k': k, 'n': 'matt', 'chain': chain};
        return {'dir': 'name-chain', 'op': 'claim', 'ok': true, 'state': 'waiting'};
      }, store: store);
      store.set('me_username', 'matt');
      m
        ..nameSigner = KeysSigner(alice)
        ..chainLook = const Duration(milliseconds: 20);
      await m.toChain();
      String? state() => m.ownChain;
      expect(state(), 'sending');
      chain = {...chain, 'pending': true, 'ready': false};
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(state(), 'sending');
      chain = {...chain, 'pending': false, 'on': true};
      for (var i = 0; i < 50 && state() != 'on'; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(state(), 'on');
    });

    test('giving up a name on the chain carries its release signature', () async {
      final k = Me.nameKeyOf('matt');
      final sent = <Map<String, Object?>>[];
      final m = await me((w) {
        sent.add(w);
        if (w['dir'] == 'name') return {'dir': 'name', 'k': k, 'chain': {'chainId': OwnChain.chain.id, 'contract': contract, 'on': true, 'nonce': 1, 'ready': false}};
        return {'dir': 'released'};
      }, store: named('matt'));
      m.nameSigner = KeysSigner(alice);
      await m.releaseUsername();
      final release = sent.lastWhere((w) => w['dir'] == 'release');
      final chain = release['chain']! as Map;
      final bytes = NameChain.signedBytes(chainId: OwnChain.chain.id, contract: contract, op: 2, nameKey: NetCrypto.unhex(k), key: alice.public, nonce: 1, deadline: chain['deadline'] as int);
      expect(NetCrypto.verify(alice.public, bytes, base64Decode(chain['sig'] as String)), isTrue);
    });

    // The contracts' second audit (2026-12-12): a claim lets go of the name the key held before, so one signed for a
    // hash the relay made up freed the real username.
    group('the relay names another hash than this install\'s own username', () {
      final junk = NetCrypto.hex(NetCrypto.sha256(utf8.encode('made up')));

      test('no claim is signed for it, nor where this install knows of no username', () async {
        for (final store in [named('matt'), MemoryMeStore()]) {
          final sent = <Map<String, Object?>>[];
          final m = await me((w) {
            sent.add(w);
            return w['dir'] == 'name' ? ready(junk) : {'dir': 'name-chain', 'op': 'claim', 'ok': true, 'state': 'waiting'};
          }, store: store);
          final signer = _Counting(alice);
          m.nameSigner = signer;
          await m.toChain();
          expect(signer.signed, 0);
          expect(sent.where((w) => w['dir'] == 'name-chain'), isEmpty);
          expect(m.ownChain, isNull);
        }
      });

      test('a name it had this install take first is not signed for while Monad gives its key another; nor is one while Monad can\'t be read', () async {
        // Greeted by another relay than the last, the install takes the username that relay says it holds.
        final store = named('matt');
        final m = await me((w) => w['dir'] == 'name' ? ready(Me.nameKeyOf('madeup'), n: 'madeup') : {'dir': 'name-chain', 'op': 'claim', 'ok': true, 'state': 'waiting'}, store: store);
        store.set('me_username', 'madeup');
        final signer = _Counting(alice);
        m
          ..nameSigner = signer
          ..chainVia = holding(Me.nameKeyOf('matt'), nonce: 1);
        await m.toChain();
        expect(signer.signed, 0, reason: 'a claim would let @matt go');
        expect(m.ownChain, 'failed');

        m.chainVia = ChainRpc(OwnChain.chain, post: (url, body) async => throw const SocketException('away'));
        await m.toChain();
        expect(signer.signed, 0);
        // With nothing held there, there is nothing to lose: signed.
        m.chainVia = holding(null);
        await m.toChain();
        expect(signer.signed, 1);
      });

      test('no release is signed for it', () async {
        final sent = <Map<String, Object?>>[];
        final m = await me((w) {
          sent.add(w);
          return w['dir'] == 'name' ? ready(junk, on: true) : {'dir': 'released'};
        }, store: named('matt'));
        final signer = _Counting(alice);
        m.nameSigner = signer;
        await m.releaseUsername();
        expect(signer.signed, 0);
        expect(sent.last.containsKey('chain'), isFalse);
      });
    });

    test('the nonce signed is Monad\'s, not the relay\'s; a name Monad has already under this key is only said to be there', () async {
      final k = Me.nameKeyOf('matt');
      final sent = <Map<String, Object?>>[];
      final m = await me((w) {
        sent.add(w);
        return w['dir'] == 'name' ? ready(k, nonce: 9) : {'dir': 'name-chain', 'op': 'claim', 'ok': true, 'state': 'waiting'};
      }, store: named('matt'));
      final asked = <String>[];
      m
        ..nameSigner = KeysSigner(alice)
        ..chainVia = holding(null, nonce: 2, asked: asked);
      await m.toChain();
      expect(asked, [for (final s in [NameChain.nameOfSelector, NameChain.nonceOfSelector]) '$s${alice.id}${'0' * 32}']);
      final claim = sent.singleWhere((w) => w['dir'] == 'name-chain');
      final bytes = NameChain.signedBytes(chainId: OwnChain.chain.id, contract: contract, op: 1, nameKey: NetCrypto.unhex(k), key: alice.public, nonce: 2, deadline: claim['deadline'] as int);
      expect(NetCrypto.verify(alice.public, bytes, base64Decode(claim['sig'] as String)), isTrue);

      sent.clear();
      m.chainVia = holding(k, nonce: 3);
      await m.toChain();
      expect(sent.where((w) => w['dir'] == 'name-chain'), isEmpty);
      expect(m.ownChain, 'on');
    });

    test('claiming the username it has again signs no release of it; another username carries one', () async {
      final k = Me.nameKeyOf('matt');
      final sent = <Map<String, Object?>>[];
      final m = await me((w) {
        sent.add(w);
        return w['dir'] == 'name' ? ready(k, on: true, nonce: 1) : {'dir': 'claim', 'name': w['name'], 'ok': true};
      }, store: named('matt'));
      final signer = _Counting(alice);
      m.nameSigner = signer;
      await m.claimUsername('@Matt');
      expect(signer.signed, 0);
      expect(sent.last.containsKey('chain'), isFalse);
      await m.claimUsername('matthew');
      expect(signer.signed, 1);
      expect(sent.last['chain'], isA<Map>());
    });
  });
}

/// A signer that counts what it signs.
class _Counting extends KeysSigner {
  _Counting(super.keys);
  int signed = 0;
  @override
  Future<Uint8List> sign(List<int> message) {
    signed++;
    return super.sign(message);
  }
}

/// An HttpClient that notes where it is asked to go and goes nowhere.
class _Refusing implements HttpClient {
  _Refusing(this.urls);
  final List<Uri> urls;
  @override
  Duration? connectionTimeout;
  @override
  Future<HttpClientRequest> postUrl(Uri url) async {
    urls.add(url);
    throw const SocketException('refused');
  }

  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
