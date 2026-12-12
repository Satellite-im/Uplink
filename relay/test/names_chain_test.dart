import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ghost_relay/eip712.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/keccak.dart';
import 'package:ghost_relay/move.dart';
import 'package:ghost_relay/names_chain.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:ghost_relay/stardust_v2.dart';
import 'package:test/test.dart';

/// UplinkNames as the contract is (the app's contracts/stardust/src/UplinkNames.sol), written again here from the
/// contract and not from names_chain.dart: its calldata read back field by field, every signature checked over bytes
/// laid out here, the registrar alone claiming and moving, a moved id retired. A call that would revert says so and
/// changes nothing; a transaction sent that reverts is counted ([reverted]), as it would burn gas.
class FakeNames implements NamesChainRpc, StardustSend {
  FakeNames({required this.chainId, required this.contract, required this.registrar, required this.now});

  final int chainId;
  final String contract, registrar;
  final int Function() now;

  final Map<String, ({List<int> key, String id})> records = {};
  final Map<String, String> nameOf = {};
  final Map<String, int> nonceOf = {};
  final Set<String> retired = {};
  final Map<String, int> receipts = {};
  bool paused = false;
  int sent = 0, reverted = 0;

  @override
  String get address => registrar;

  static String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  static List<int> _sel(String s) => keccak256(utf8.encode(s)).sublist(0, 4);
  static int _int(List<int> w) => w.fold(0, (v, b) => v * 256 + b);
  static List<int> _w(int v) => Eip712.uintWord(BigInt.from(v));

  /// The compressed key (x, y) make, where they are a point; else null.
  static List<int>? _key(List<int> x, List<int> y) {
    final c = [y.last.isOdd ? 3 : 2, ...x];
    final back = P256.uncompressed(c);
    return back != null && _hex(back) == _hex([...x, ...y]) ? c : null;
  }

  List<int> _claimBytes(int op, List<int> nameKey, List<int> key, int nonce, int deadline) => [
    ...utf8.encode('ghost-name-chain v1\n'),
    ..._w(chainId),
    ...Eip712.unhex(contract),
    op,
    ...nameKey,
    ...key,
    ...(ByteData(8)..setUint64(0, nonce)).buffer.asUint8List(),
    ...(ByteData(8)..setUint64(0, deadline)).buffer.asUint8List(),
  ];

  /// Runs [data] as sent by [from]: its answer, or the revert's name. [commit] keeps what it changed.
  ({List<int>? out, String? revert}) run(String from, List<int> data, {bool commit = false}) {
    final sel = _hex(data.sublist(0, 4));
    final args = data.sublist(4);
    List<int> word(int i) => args.sublist(32 * i, 32 * i + 32);
    String? err;
    void Function()? change;
    List<int> out = const [];
    if (sel == _hex(_sel('holderOf(bytes32)'))) {
      final r = records[_hex(word(0))];
      out = r == null
          ? [..._w(96), ...List.filled(64, 0), ..._w(0)]
          : [..._w(96), ...Eip712.unhex(r.id), ...List.filled(16, 0), ..._w(0), ..._w(33), ...r.key, ...List.filled(31, 0)];
    } else if (sel == _hex(_sel('nonceOf(bytes16)'))) {
      out = _w(nonceOf[_hex(word(0).sublist(0, 16))] ?? 0);
    } else if (paused) {
      err = 'EnforcedPause';
    } else if (sel == _hex(_sel('claim(bytes32,bytes32,bytes32,uint64,bytes32,bytes32)'))) {
      final nameKey = word(0), deadline = _int(word(3));
      final key = _key(word(1), word(2));
      if (from.toLowerCase() != registrar.toLowerCase()) {
        err = 'NotRegistrar';
      } else if (now() > deadline) {
        err = 'Expired';
      } else if (key == null) {
        err = 'BadKey';
      } else {
        final id = _hex(sha256(key).sublist(0, 16));
        final holder = records[_hex(nameKey)]?.id;
        if (retired.contains(id)) {
          err = 'Retired';
        } else if (holder == id) {
          err = 'AlreadyHeld';
        } else if (holder != null) {
          err = 'Taken';
        } else if (!P256.verify(key, _claimBytes(1, nameKey, key, nonceOf[id] ?? 0, deadline), [...word(4), ...word(5)])) {
          err = 'BadSignature';
        } else {
          change = () {
            nonceOf[id] = (nonceOf[id] ?? 0) + 1;
            final before = nameOf.remove(id);
            if (before != null) records.remove(before);
            records[_hex(nameKey)] = (key: key, id: id);
            nameOf[id] = _hex(nameKey);
          };
        }
      }
    } else if (sel == _hex(_sel('release(bytes32,bytes32,uint64,bytes32,bytes32)'))) {
      final nameKey = word(0), deadline = _int(word(2));
      final r = records[_hex(nameKey)];
      if (now() > deadline) {
        err = 'Expired';
      } else if (r == null) {
        err = 'NotHeld';
      } else if (_key(r.key.sublist(1), word(1)) == null || _key(r.key.sublist(1), word(1))![0] != r.key[0]) {
        err = 'BadKey';
      } else if (!P256.verify(r.key, _claimBytes(2, nameKey, r.key, nonceOf[r.id] ?? 0, deadline), [...word(3), ...word(4)])) {
        err = 'BadSignature';
      } else {
        change = () {
          nonceOf[r.id] = (nonceOf[r.id] ?? 0) + 1;
          records.remove(_hex(nameKey));
          nameOf.remove(r.id);
        };
      }
    } else if (sel == _hex(_sel('move((bytes16,bytes32,bytes32,bytes16,bytes32,bytes32,uint64,bytes,bytes32,bytes32,bytes32,bytes32))'))) {
      final t0 = _int(word(0)) ~/ 32;
      List<int> f(int i) => word(t0 + i);
      final o = _hex(f(0).sublist(0, 16)), n = _hex(f(3).sublist(0, 16));
      final ok = _key(f(1), f(2)), nk = _key(f(4), f(5));
      final t = _int(f(6));
      final dAt = t0 * 32 + _int(f(7));
      final dLen = _int(args.sublist(dAt, dAt + 32));
      final d = ascii.decode(args.sublist(dAt + 32, dAt + 32 + dLen));
      final so = [...f(8), ...f(9)], sn = [...f(10), ...f(11)];
      if (from.toLowerCase() != registrar.toLowerCase()) {
        err = 'NotRegistrar';
      } else if (ok == null || nk == null) {
        err = 'BadKey';
      } else if (_hex(sha256(ok).sublist(0, 16)) != o || _hex(sha256(nk).sublist(0, 16)) != n) {
        err = 'BadMove(name)';
      } else if (o == n) {
        err = 'BadMove(same)';
      } else if (dLen != 0 && dLen != 32) {
        err = 'BadMove(device)';
      } else if (t > (now() + 600) * 1000) {
        err = 'BadMove(future)';
      } else if (retired.contains(n)) {
        err = 'Retired';
      } else if (nameOf[o] == null) {
        err = 'NotHeld';
      } else {
        final signed = MoveStatement.signedBytes(o: o, ok: ok, n: n, nk: nk, t: t, d: d);
        if (!P256.verify(ok, signed, so) || !P256.verify(nk, MoveStatement.countersignedBytes(signed, so), sn)) {
          err = 'BadSignature';
        } else {
          change = () {
            final k = nameOf.remove(o)!;
            retired.add(o);
            final theirs = nameOf.remove(n);
            if (theirs != null) records.remove(theirs);
            records[k] = (key: nk, id: n);
            nameOf[n] = k;
          };
        }
      }
    } else {
      err = 'NoSuchFunction';
    }
    if (err != null) return (out: null, revert: err);
    if (commit) change?.call();
    return (out: out, revert: null);
  }

  @override
  Future<({String? data, String? revert})> call(String from, String to, List<int> data) async {
    final r = run(from, data);
    return (data: r.out == null ? null : Eip712.hex0x(r.out!), revert: r.revert);
  }

  @override
  Future<String?> send(String to, List<int> data, int gas) async {
    sent++;
    final r = run(registrar, data, commit: true);
    if (r.revert != null) reverted++;
    final tx = Eip712.hex0x(keccak256([...data, ...utf8.encode('$sent')]));
    receipts[tx] = r.revert == null ? 1 : 0;
    return tx;
  }

  @override
  Future<int?> receipt(String tx) async => receipts[tx];
}

void main() {
  final vector = jsonDecode(File('test/vectors/name_chain_v1.json').readAsStringSync()) as Map<String, dynamic>;
  const contract = '0x5fbdb2315678afecb367f032d93f642f64180aa3';
  const registrar = '0x00000000000000000000000000000000000000aa';
  final random = Random(7);
  List<int> someBytes(int n) => [for (var i = 0; i < n; i++) random.nextInt(256)];

  group('the bytes', () {
    test('a claim and a release are laid out as the shared vector', () {
      final key = base64Decode(vector['key'] as String);
      for (final c in (vector['cases'] as List).cast<Map>()) {
        final bytes = NamesChain.signedBytes(chainId: vector['chain'] as int, contract: vector['contract'] as String, op: c['op'] as int, nameKey: Eip712.unhex(vector['nameKey'] as String), key: key, nonce: c['nonce'] as int, deadline: c['deadline'] as int);
        expect(hexOf(bytes), c['hex']);
        expect(hexOf(sha256(bytes)), c['sha256']);
        final r = Eip712.unhex(c['r'] as String);
        expect(P256.verify(key, bytes, [...r, ...Eip712.unhex(c['s'] as String)]), isTrue);
        expect(P256.verify(key, bytes, [...r, ...Eip712.unhex(c['sHigh'] as String)]), isTrue);
      }
      expect(idOfKey(key), vector['id']);
      expect(Eip712.hex0x(P256.uncompressed(key)!), '${vector['x']}${(vector['y'] as String).substring(2)}');
      expect(Handles.nameKey('matt'), (vector['nameKey'] as String).substring(2));
    });
  });

  group('the relay', () {
    late Directory dir;
    late DateTime clock;
    late FakeNames chain;
    late Handles h;
    late NamesChain names;
    late Map<String, List<Map<String, Object?>>> heard;
    final alice = someBytes(32), bob = someBytes(32);
    final aliceKey = P256.publicOf(alice), bobKey = P256.publicOf(bob);
    final aliceId = idOfKey(aliceKey), bobId = idOfKey(bobKey);

    int secs() => clock.millisecondsSinceEpoch ~/ 1000;

    NamesChain open() => NamesChain(
      config: NamesChainConfig(chainId: 10143, rpc: const [], contract: contract),
      rpc: chain,
      payer: chain,
      dataDir: dir,
      now: () => clock,
      say: (id, m) => (heard[id] ??= []).add(m),
    );

    void come(String id, List<int> key) => h.came(id, (m) => (heard[id] ??= []).add(m), key: key);
    Map<String, Object?>? last(String id, String d) {
      final all = (heard[id] ?? const []).where((m) => m['dir'] == d);
      return all.isEmpty ? null : all.last;
    }

    String sign(List<int> scalar, int op, String name, int nonce, int deadline) => base64Encode(P256.sign(
      scalar,
      NamesChain.signedBytes(chainId: 10143, contract: contract, op: op, nameKey: Eip712.unhex(Handles.nameKey(name)), key: P256.publicOf(scalar), nonce: nonce, deadline: deadline),
      someBytes(32),
    ));

    setUp(() {
      dir = Directory.systemTemp.createTempSync('names_chain');
      clock = DateTime.utc(2026, 12, 1, 12);
      chain = FakeNames(chainId: 10143, contract: contract, registrar: registrar, now: secs);
      heard = {};
      h = Handles(dataDir: dir, now: () => clock);
      names = open();
      h.namesChain = names;
      come(aliceId, aliceKey);
      come(bobId, bobKey);
    });

    tearDown(() => dir.deleteSync(recursive: true));

    // Sent in one tick, its receipt read in the next.
    Future<void> mined() async {
      await names.tick();
      await names.tick();
    }

    Future<void> claimOnChain(String id, List<int> scalar, String name) async {
      final deadline = secs() + 3600;
      await h.said(id, {'dir': 'name-chain', 'op': 'claim', 'deadline': deadline, 'sig': sign(scalar, 1, name, chain.nonceOf[idOfKey(P256.publicOf(scalar))] ?? 0, deadline)});
      await mined();
    }

    test('a name goes on the chain once it has been held a week, signed by its own key', () async {
      await h.said(aliceId, {'dir': 'claim', 'name': 'matt'});
      await h.said(aliceId, {'dir': 'name'});
      expect(last(aliceId, 'name')!['chain'], allOf(containsPair('on', false), containsPair('ready', false), containsPair('nonce', 0), containsPair('contract', contract)));
      final deadline = secs() + 3600;
      await h.said(aliceId, {'dir': 'name-chain', 'op': 'claim', 'deadline': deadline, 'sig': sign(alice, 1, 'matt', 0, deadline)});
      expect(last(aliceId, 'name-chain'), containsPair('err', 'too-new'));

      clock = clock.add(const Duration(days: 7));
      await h.said(aliceId, {'dir': 'name'});
      expect(last(aliceId, 'name')!['chain'], containsPair('ready', true));
      await claimOnChain(aliceId, alice, 'matt');
      expect(last(aliceId, 'name-chain'), allOf(containsPair('state', 'done'), containsPair('op', 'claim')));
      expect(chain.records[Handles.nameKey('matt')]?.id, aliceId);
      expect(chain.reverted, 0);

      await h.said(bobId, {'dir': 'whois', 'name': 'matt'});
      expect(last(bobId, 'whois'), containsPair('chain', true));
      await h.said(aliceId, {'dir': 'name'});
      expect(last(aliceId, 'name')!['chain'], allOf(containsPair('on', true), containsPair('ready', false), containsPair('nonce', 1)));
    });

    test('a claim signed by another key, for another name or past its time is refused, and nothing is sent', () async {
      await h.said(aliceId, {'dir': 'claim', 'name': 'matt'});
      clock = clock.add(const Duration(days: 8));
      final deadline = secs() + 3600;
      for (final sig in [sign(bob, 1, 'matt', 0, deadline), sign(alice, 1, 'other', 0, deadline), sign(alice, 2, 'matt', 0, deadline), sign(alice, 1, 'matt', 1, deadline)]) {
        await h.said(aliceId, {'dir': 'name-chain', 'op': 'claim', 'deadline': deadline, 'sig': sig});
        expect(last(aliceId, 'name-chain'), containsPair('err', 'signature'));
      }
      await h.said(aliceId, {'dir': 'name-chain', 'op': 'claim', 'deadline': secs() + 10, 'sig': sign(alice, 1, 'matt', 0, secs() + 10)});
      expect(last(aliceId, 'name-chain'), containsPair('err', 'deadline'));
      await mined();
      expect(chain.sent, 0);
    });

    test('a name the chain gives another is refused here, never sent', () async {
      await h.said(aliceId, {'dir': 'claim', 'name': 'matt'});
      clock = clock.add(const Duration(days: 8));
      chain.records[Handles.nameKey('matt')] = (key: bobKey, id: bobId);
      await h.said(aliceId, {'dir': 'name'});
      expect(last(aliceId, 'name')!['chain'], allOf(containsPair('other', true), containsPair('ready', false)));
      final deadline = secs() + 3600;
      await h.said(aliceId, {'dir': 'name-chain', 'op': 'claim', 'deadline': deadline, 'sig': sign(alice, 1, 'matt', 0, deadline)});
      expect(last(aliceId, 'name-chain'), containsPair('err', 'taken'));
      expect(chain.sent, 0);
    });

    test('a write the contract would refuse is tried first and never sent', () async {
      await h.said(aliceId, {'dir': 'claim', 'name': 'matt'});
      clock = clock.add(const Duration(days: 8));
      final deadline = secs() + 3600;
      chain.paused = true;
      await h.said(aliceId, {'dir': 'name-chain', 'op': 'claim', 'deadline': deadline, 'sig': sign(alice, 1, 'matt', 0, deadline)});
      await mined();
      expect(last(aliceId, 'name-chain'), allOf(containsPair('state', 'failed'), containsPair('err', 'EnforcedPause')));
      expect(chain.sent, 0);
    });

    test('a name on the chain is let go here only with its holder\'s release signature, which goes to the chain', () async {
      await h.said(aliceId, {'dir': 'claim', 'name': 'matt'});
      clock = clock.add(const Duration(days: 8));
      await claimOnChain(aliceId, alice, 'matt');
      await h.said(aliceId, {'dir': 'release'});
      expect(last(aliceId, 'release'), containsPair('err', 'chain-signature'));
      await h.said(aliceId, {'dir': 'claim', 'name': 'someone_else'});
      expect(last(aliceId, 'claim'), containsPair('err', 'chain-signature'));
      expect(h.usernameOf(aliceId), 'matt');

      final deadline = secs() + 3600;
      await h.said(aliceId, {'dir': 'release', 'chain': {'deadline': deadline, 'sig': sign(bob, 2, 'matt', 1, deadline)}});
      expect(last(aliceId, 'release'), containsPair('err', 'signature'));
      heard[aliceId]!.clear();
      await h.said(aliceId, {'dir': 'release', 'chain': {'deadline': deadline, 'sig': sign(alice, 2, 'matt', 1, deadline)}});
      expect(last(aliceId, 'release'), isNull);
      expect(last(aliceId, 'released'), isNotNull);
      expect(h.usernameOf(aliceId), isNull);
      await mined();
      expect(chain.records, isEmpty);
      expect(last(aliceId, 'name-chain'), allOf(containsPair('op', 'release'), containsPair('state', 'done')));
      expect(chain.reverted, 0);
    });

    test('claiming another name lets the one on the chain go with its signature', () async {
      await h.said(aliceId, {'dir': 'claim', 'name': 'matt'});
      clock = clock.add(const Duration(days: 8));
      await claimOnChain(aliceId, alice, 'matt');
      final deadline = secs() + 3600;
      await h.said(aliceId, {'dir': 'claim', 'name': 'matt_w', 'chain': {'deadline': deadline, 'sig': sign(alice, 2, 'matt', 1, deadline)}});
      expect(last(aliceId, 'claim'), containsPair('ok', true));
      await mined();
      expect(chain.records, isEmpty);
    });

    test('a settled move goes on the chain with the app\'s statement; the old key is retired there', () async {
      await h.said(aliceId, {'dir': 'claim', 'name': 'matt'});
      clock = clock.add(const Duration(days: 8));
      await claimOnChain(aliceId, alice, 'matt');
      final m = MoveStatement.check(MoveStatement.make(alice, bob, t: clock.millisecondsSinceEpoch, nonce: () => someBytes(32)), now: clock)!;
      names.settled(m);
      names.settled(m);
      await mined();
      expect(chain.records[Handles.nameKey('matt')]?.id, bobId);
      expect(chain.retired, contains(aliceId));
      expect(last(bobId, 'name-chain'), allOf(containsPair('op', 'move'), containsPair('state', 'done')));
      expect(chain.sent, 2);
      expect(chain.reverted, 0);
    });

    test('a move of an id with nothing on the chain is dropped, not sent', () async {
      final m = MoveStatement.check(MoveStatement.make(alice, bob, t: clock.millisecondsSinceEpoch, nonce: () => someBytes(32)), now: clock)!;
      names.settled(m);
      await mined();
      expect(chain.sent, 0);
      expect(names.writes.single, allOf(containsPair('state', 'failed'), containsPair('err', 'NotHeld')));
    });

    test('a write in the air is kept across a restart and its receipt read after', () async {
      await h.said(aliceId, {'dir': 'claim', 'name': 'matt'});
      clock = clock.add(const Duration(days: 8));
      final deadline = secs() + 3600;
      // Sent, but not yet read back: the relay stops between the two.
      final send = chain.send;
      String? tx;
      names = NamesChain(config: names.config, rpc: chain, payer: _Once(chain, (t) => tx = t), dataDir: dir, now: () => clock);
      h.namesChain = names;
      await h.said(aliceId, {'dir': 'name-chain', 'op': 'claim', 'deadline': deadline, 'sig': sign(alice, 1, 'matt', 0, deadline)});
      await names.tick();
      expect(tx, isNotNull);
      expect(send, isNotNull);
      final again = open()..load();
      expect(again.writes.single, allOf(containsPair('state', 'sent'), containsPair('tx', tx)));
      await again.tick();
      expect(again.writes.single, containsPair('state', 'done'));
      expect(again.knownOn(Handles.nameKey('matt')), isTrue);
      expect(chain.sent, 1);
    });

    test('limits: three writes an identity a day', () async {
      await h.said(aliceId, {'dir': 'claim', 'name': 'matt'});
      clock = clock.add(const Duration(days: 8));
      // A name claimed again here is new again: held no time at all is enough for this test.
      names = NamesChain(config: NamesChainConfig(chainId: 10143, rpc: const [], contract: contract, holdDays: 0), rpc: chain, payer: chain, dataDir: dir, now: () => clock);
      h.namesChain = names;
      for (var i = 0; i < 4; i++) {
        final nonce = chain.nonceOf[aliceId] ?? 0;
        final deadline = secs() + 3600;
        if (i.isEven) {
          await h.said(aliceId, {'dir': 'name-chain', 'op': 'claim', 'deadline': deadline, 'sig': sign(alice, 1, 'matt', nonce, deadline)});
        } else {
          await h.said(aliceId, {'dir': 'release', 'chain': {'deadline': deadline, 'sig': sign(alice, 2, 'matt', nonce, deadline)}});
          await h.said(aliceId, {'dir': 'claim', 'name': 'matt'});
        }
        await mined();
      }
      expect(last(aliceId, 'release'), containsPair('err', 'limit'));
      expect(chain.sent, 3);
    });
  });

  // Matt, 2026-12-11 (the contracts' audit, M3): one relay key for spending and another for names, always on mainnet.
  group('the registrar\'s key', () {
    final token = '0x${'11' * 20}', bridge = '0x${'22' * 20}', names = '0x${'33' * 20}';
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('registrar-key'));
    tearDown(() => dir.deleteSync(recursive: true));
    StardustV2Config v2(int chain) =>
        StardustV2Config(chainId: chain, rpc: const [], token: token, bridge: bridge, signerKey: List.filled(32, 1), payerKey: List.filled(32, 2), fromBlock: 1);
    Map<String, String> env([String? key]) => {
      'GHOST_NAMES_CHAIN_CONTRACT': names,
      if (key != null) 'GHOST_NAMES_REGISTRAR_KEY_FILE': (File('${dir.path}/key')..writeAsStringSync(key)).path,
    };

    test('its own where given; the payer\'s stands in on a testnet alone', () {
      expect(NamesChainConfig.from(env('03' * 32), v2(10143))!.registrarKey, List.filled(32, 3));
      expect(NamesChainConfig.from(env('03' * 32), v2(143))!.registrarKey, List.filled(32, 3));
      expect(NamesChainConfig.from(env(), v2(10143))!.registrarKey, isNull);
      expect(NamesChainConfig.from(env(), v2(143)), isNull);
    });

    test('off where the key asked for can\'t be read, or is the payer\'s or the signer\'s', () {
      expect(NamesChainConfig.from({...env(), 'GHOST_NAMES_REGISTRAR_KEY_FILE': '${dir.path}/none'}, v2(10143)), isNull);
      expect(NamesChainConfig.from(env('not a key'), v2(10143)), isNull);
      expect(NamesChainConfig.from(env('02' * 32), v2(10143)), isNull);
      expect(NamesChainConfig.from(env('01' * 32), v2(10143)), isNull);
    });
  });
}

/// A payer whose one send goes through and is said to [sent], for the restart test.
class _Once implements StardustSend {
  _Once(this.chain, this.sent);
  final FakeNames chain;
  final void Function(String tx) sent;
  @override
  String get address => chain.address;
  @override
  Future<String?> send(String to, List<int> data, int gas) async {
    final tx = await chain.send(to, data, gas);
    if (tx != null) sent(tx);
    return tx;
  }
}
