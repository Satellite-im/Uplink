import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/files/files_model.dart';
import 'package:ghost_messaging/mentions.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:uplink_crypto/signer.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/message_card.dart';
import 'package:ghost_messaging/voice/p256_check.dart';
import 'package:ghost_messaging/voice/space_seals.dart';
import 'package:ghost_relay/p256.dart' as relay;
import 'package:pointycastle/export.dart' show ECDSASigner, ECPublicKey, ECSignature, PublicKeyParameter;

/// The signatures on what is said in a space's chat (lib/voice/space_seals.dart; Matt, 2026-12-11: "start on the
/// per-message author signatures"): the bytes each signs, held to test/space_seals_vectors.json (written with
/// UPDATE_SPACE_SEAL_VECTORS=1, or where it is missing), so that a change to them is seen, and anything else that signs
/// or checks them has them to hand; the canonical JSON a message's frame is hashed in; and the P-256 check the app
/// does them with, held to pointycastle's (NetCrypto.verify).

const _vectors = 'test/space_seals_vectors.json';

/// A private key written out, and a time: nothing here is random, so the file is the same every time it is made.
final _scalar = [for (var i = 1; i <= 32; i++) i];
const _at = 1795345200000;
const _room = '0123456789abcdef0123456789abcdef';

String _hex(List<int> b) => NetCrypto.hex(b);

Map<String, Object?> _build() {
  final key = relay.P256.publicOf(_scalar);
  final author = NetCrypto.idOf(key);
  final words = SpaceSeals.wordsHash('Hi @sam, the 5th? 🎉', [const Mention(3, 4, 'abcdef0123456789abcdef0123456789')]);
  final message = {
    'id': 'a1b2c3d4e5f60718',
    'x': '📎 plan.pdf\nHi @sam, the 5th? 🎉',
    'at': _at,
    'n': 'Maya',
    'w': 'Hi @sam, the 5th? 🎉',
    'a': [
      {'n': 'plan.pdf', 's': 1024, 'm': 'application/pdf', 'h': 'ff' * 32},
    ],
    'mn': [
      [3, 4, 'abcdef0123456789abcdef0123456789'],
    ],
    'th': 'f0e1d2c3b4a59687',
    'rp': {'id': 'f0e1d2c3b4a59687', 'f': 'ab' * 16, 'n': 'Sam', 'x': 'When?'},
  };
  final rows = <Map<String, Object?>>[
    {'kind': 'words', 'text': 'Hi @sam, the 5th? 🎉', 'mentions': [[3, 4, 'abcdef0123456789abcdef0123456789']], 'hex': _hex(words)},
    {'kind': 'msg', 'room': _room, 'author': author, 'message': message, 'canonical': SpaceSeals.canonical(SpaceSeals.frame(message)), 'words': _hex(words), 'hex': _hex(SpaceSeals.messageBytes(_room, author, message, words))},
    {'kind': 'edit', 'room': _room, 'editor': author, 'id': 'a1b2c3d4e5f60718', 'at': _at + 60000, 'words': _hex(words), 'hex': _hex(SpaceSeals.editBytes(_room, author, 'a1b2c3d4e5f60718', _at + 60000, words))},
    {'kind': 'del', 'room': _room, 'by': author, 'id': 'a1b2c3d4e5f60718', 'hex': _hex(SpaceSeals.deleteBytes(_room, author, 'a1b2c3d4e5f60718'))},
    {'kind': 'vote', 'room': _room, 'voter': author, 'poll': 'p0110', 'at': _at, 'choices': [0, 2], 'hex': _hex(SpaceSeals.voteBytes(_room, author, 'p0110', _at, [0, 2]))},
    {'kind': 'vote', 'room': _room, 'voter': author, 'poll': 'p0110', 'at': 9007199254740991, 'choices': <int>[], 'hex': _hex(SpaceSeals.voteBytes(_room, author, 'p0110', 9007199254740991, []))},
    {'kind': 'react', 'room': _room, 'who': author, 'message': 'a1b2c3d4e5f60718', 'emoji': '👍🏽', 'on': true, 'at': _at, 'hex': _hex(SpaceSeals.reactionBytes(_room, author, 'a1b2c3d4e5f60718', '👍🏽', true, _at))},
    {'kind': 'react', 'room': _room, 'who': author, 'message': 'a1b2c3d4e5f60718', 'emoji': '❤️', 'on': false, 'at': 0, 'hex': _hex(SpaceSeals.reactionBytes(_room, author, 'a1b2c3d4e5f60718', '❤️', false, 0))},
  ];
  // A seal made with the relay's own arithmetic over the message's bytes, with a number written out.
  final bytes = SpaceSeals.messageBytes(_room, author, message, words);
  final sig = relay.P256.sign(_scalar, bytes, List.filled(32, 7));
  return {
    'about': 'What each signature on a space\'s chat signs (lib/voice/space_seals.dart). Written by test/space_seals_test.dart (UPDATE_SPACE_SEAL_VECTORS=1); read by it.',
    'key': _hex(key),
    'canonical': [
      {'json': {'b': 1, 'a': [1.0, 2.5, -0.0, 9007199254740993.0], 'c': 'q"\\\n\u0001é😀', 'd': null, 'e': true}, 'is': SpaceSeals.canonical({'b': 1, 'a': [1.0, 2.5, -0.0, 9007199254740993.0], 'c': 'q"\\\n\u0001é😀', 'd': null, 'e': true})},
    ],
    'bytes': rows,
    'seal': {'bytes': _hex(bytes), 'sl': SpaceSeals.pack(key, sig)},
  };
}

void main() {
  test('the signed bytes are what test/space_seals_vectors.json says, and its seal holds', () {
    final built = _build();
    final file = File(_vectors);
    if (Platform.environment['UPDATE_SPACE_SEAL_VECTORS'] == '1' || !file.existsSync()) {
      file.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(built)}\n');
    }
    final v = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    expect(v, jsonDecode(jsonEncode(built)), reason: 'run with UPDATE_SPACE_SEAL_VECTORS=1 where the bytes were meant to change');
    // The file's own rows, read back from it, make the same bytes: a message's frame as it came over the wire.
    for (final r in (v['bytes'] as List).cast<Map<String, dynamic>>()) {
      if (r['kind'] != 'msg') continue;
      final rebuilt = SpaceSeals.messageBytes(r['room'], r['author'], (r['message'] as Map).cast<String, Object?>(), NetCrypto.unhex(r['words']));
      expect(_hex(rebuilt), r['hex']);
    }
    final seal = SpaceSeals.unpack(v['seal']['sl'])!;
    expect(_hex(seal.key), v['key']);
    expect(P256.verify(seal.key, NetCrypto.unhex(v['seal']['bytes']), seal.sig), isTrue);
    expect(NetCrypto.verify(seal.key, NetCrypto.unhex(v['seal']['bytes']), seal.sig), isTrue);
  });

  test('canonical JSON is the same however a number came: 1.0 and 1, a key order, an escape', () {
    expect(SpaceSeals.canonical({'b': 1.0, 'a': 2}), '{"a":2,"b":1}');
    expect(SpaceSeals.canonical(jsonDecode('{"b":1.0,"a":2}')), '{"a":2,"b":1}');
    expect(SpaceSeals.canonical([0.5]), '[f3fe0000000000000]');
    expect(SpaceSeals.canonical('a"b\\c\nd\u0000'), r'"a\"b\\c\u000ad\u0000"');
    expect(SpaceSeals.canonical({'é': 'é', 'e': '😀'}), '{"e":"😀","é":"é"}');
    expect(() => SpaceSeals.canonical({'a': Object()}), throwsFormatException);
  });

  test('a seal is a 33-byte key and a 64-byte signature; anything else is none', () {
    final keys = NetKeys.generate();
    final sg = SpaceSeals.pack(keys.public, List.filled(64, 9));
    expect(sg.length, 132);
    expect(SpaceSeals.signer(sg), keys.id);
    expect(SpaceSeals.unpack(sg.substring(4)), isNull);
    expect(SpaceSeals.unpack(base64Encode([4, ...List.filled(96, 1)])), isNull);
    expect(SpaceSeals.unpack(7), isNull);
    // A seal is someone's: one whose key isn't [by]'s is no job at all.
    expect(SpaceSeals.job(sg, keys.id, Uint8List(1)), isNotNull);
    expect(SpaceSeals.job(sg, NetKeys.generate().id, Uint8List(1)), isNull);
  });

  test('the app\'s P-256 check agrees with pointycastle\'s, good signatures and bad', () async {
    final keys = [for (var i = 0; i < 4; i++) KeysSigner(NetKeys.generate())];
    var n = 0;
    for (final k in keys) {
      for (var i = 0; i < 6; i++) {
        final msg = Uint8List.fromList(utf8.encode('message $n of the room ${'x' * i}'));
        final sig = await k.sign(msg);
        final other = keys[(keys.indexOf(k) + 1) % keys.length].publicKey;
        final flipped = Uint8List.fromList(sig)..[i * 7 % 64] ^= 1 << (i % 8);
        final changed = Uint8List.fromList(msg)..[0] ^= 1;
        final parity = Uint8List.fromList(k.publicKey)..[0] ^= 1;
        for (final (key, m, s) in [(k.publicKey, msg, sig), (k.publicKey, msg, flipped), (k.publicKey, changed, sig), (other, msg, sig), (parity, msg, sig)]) {
          expect(P256.verify(key, m, s), NetCrypto.verify(key, m, s), reason: 'case $n');
        }
        expect(P256.verify(k.publicKey, msg, sig), isTrue);
        n++;
      }
    }
    // Numbers out of range: r or s nothing, or the curve's order.
    final k = keys.first;
    final msg = Uint8List.fromList([1, 2, 3]);
    final order = NetCrypto.unhex('ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551');
    expect(P256.verify(k.publicKey, msg, Uint8List(64)), isFalse);
    expect(P256.verify(k.publicKey, msg, Uint8List.fromList([...order, ...order])), isFalse);
    expect(P256.verify(k.publicKey, msg, Uint8List(63)), isFalse);
    // A key whose x is past the field.
    expect(P256.verify(Uint8List.fromList([2, ...List.filled(32, 0xff)]), msg, await k.sign(msg)), isFalse);
  });

  test('a key opened out is the point pointycastle has, as WebCrypto takes it', () {
    for (var i = 0; i < 5; i++) {
      final keys = NetKeys.generate();
      final out = P256.uncompressed(keys.public)!;
      expect(out.length, 65);
      expect(out[0], 4);
      expect(_hex(NetCrypto.curve.curve.decodePoint(keys.public)!.getEncoded(false)), _hex(out));
    }
    expect(P256.uncompressed([2, ...List.filled(32, 0xff)]), isNull);
  });

  test('a message read back and written again is what was signed: every field, so a device handing it on hands what its writer signed', () {
    final me = NetKeys.generate().id;
    final rich = <HangoutMessage>[
      HangoutMessage(id: 'a' * 16, from: me, name: '  Maya 🌸 ', text: '  Hello @sam  ', at: _at, mentions: [const Mention(2, 4, 'abcdef0123456789abcdef0123456789')], thread: 'b' * 16),
      HangoutMessage(id: 'c' * 16, from: me, name: 'Maya', text: 'with files', at: _at, files: [
        SpaceFile(id: '1' * 32, name: 'plan.pdf', size: 1024, mime: 'application/pdf', sha: 'ff' * 32, key: Uint8List(32), prefix: Uint8List(8), by: me, byName: 'Maya', at: _at, thumb: Uint8List.fromList(List.filled(40, 3)), width: 40, height: 30),
      ]),
      HangoutMessage(id: 'd' * 16, from: me, name: 'Maya', text: 'Lunch?', at: _at, poll: const PollSpec(options: ['Tacos', 'Ramen'], multi: true)),
      HangoutMessage(id: 'e' * 16, from: me, name: 'Maya', text: 'Order', at: _at, cards: [
        ?MessageCard.fromJson({'k': 'trade', 'ti': 'Bought 2', 'fl': [{'n': 'Price', 'v': '1.0'}], 'd': {'price': 1.0, 'qty': 2, 'pair': 'ETH/USD', 'ratio': 0.25}}),
      ]),
    ];
    for (final m in rich) {
      final once = HangoutMessage.fromJson(m.toJson(), me) ?? m;
      final said = once.toJson();
      final twice = HangoutMessage.fromJson(jsonDecode(jsonEncode(said)) as Map<String, dynamic>, me)!;
      expect(SpaceSeals.canonical(SpaceSeals.frame(twice.toJson())), SpaceSeals.canonical(SpaceSeals.frame(said)), reason: m.id);
      expect(_hex(SpaceSeals.wordsHash(twice.text, twice.mentions)), _hex(SpaceSeals.wordsHash(once.text, once.mentions)), reason: m.id);
    }
  });

  test('checks are batched, and one seen before is answered as it was', () async {
    SpaceSeals.forget();
    final k = KeysSigner(NetKeys.generate());
    final bytes = Uint8List.fromList([5, 6, 7]);
    final good = (key: k.publicKey, bytes: bytes, sig: await k.sign(bytes));
    final bad = (key: k.publicKey, bytes: Uint8List.fromList([5, 6, 8]), sig: good.sig);
    final before = SpaceSeals.checked;
    final got = await Future.wait([SpaceSeals.check([good, bad]), SpaceSeals.check([good])]);
    expect(got, [
      [true, false],
      [true],
    ]);
    expect(SpaceSeals.checked - before, 2);
    expect(await SpaceSeals.all([good, good]), isTrue);
    expect(await SpaceSeals.all([good, bad]), isFalse);
    expect(SpaceSeals.checked - before, 2);
  });

  // With as many answers kept as are kept, what a lot adds pushes the oldest out: answers the same lot was waiting on
  // among them, which then came back as "doesn't hold", and a genuine message was taken out of the chat.
  test('a seal found to hold is answered so however many others are checked with it, the answers kept being full', () async {
    final was = SpaceSeals.checker;
    addTearDown(() {
      SpaceSeals.checker = was;
      SpaceSeals.forget();
    });
    SpaceSeals.forget();
    SpaceSeals.checker = (jobs) async => List.filled(jobs.length, true);
    final key = Uint8List(33), sig = Uint8List(64);
    SealJob job(int n) => (key: key, bytes: Uint8List.fromList([n >> 8, n & 255]), sig: sig);
    for (var i = 0; i < SpaceSeals.mostKnown; i += 256) {
      await SpaceSeals.check([for (var j = i; j < i + 256; j++) job(j)]);
    }
    // The relay hands the room's kept packets over again, some new among them.
    final got = await SpaceSeals.check([for (var i = 0; i < 100; i++) job(i), for (var i = 0; i < 150; i++) job(SpaceSeals.mostKnown + i)]);
    expect(got.where((ok) => !ok), isEmpty);
  });

  test('where the checking itself fails (no isolate to be had), a seal is checked here, not called broken', () async {
    final was = SpaceSeals.checker;
    addTearDown(() {
      SpaceSeals.checker = was;
      SpaceSeals.forget();
    });
    SpaceSeals.forget();
    SpaceSeals.checker = (jobs) async => throw StateError('out of memory');
    final k = KeysSigner(NetKeys.generate());
    final bytes = Uint8List.fromList([1, 2, 3]), sig = await k.sign(bytes);
    expect(await SpaceSeals.check([(key: k.publicKey, bytes: bytes, sig: sig), (key: k.publicKey, bytes: Uint8List.fromList([1, 2, 4]), sig: sig)]), [true, false]);
  });

  // Where the sums meet themselves: a key that is G, its double or its negative, a digest that is nothing or the curve's
  // order, an r or s at its edges. Wycheproof's 260 cases for P-256 with SHA-256 were run over it as well (2026-12-11:
  // none differed); they aren't in the repo.
  test('the P-256 check agrees with pointycastle\'s at the curve\'s edges', () {
    final n = NetCrypto.curve.n, one = BigInt.one;
    List<int> bytes(BigInt x) => NetCrypto.unhex((x % (one << 256)).toRadixString(16).padLeft(64, '0'));
    bool theirs(List<int> key, List<int> digest, BigInt r, BigInt s) =>
        (ECDSASigner()..init(false, PublicKeyParameter(ECPublicKey(NetCrypto.curve.curve.decodePoint(key), NetCrypto.curve)))).verifySignature(Uint8List.fromList(digest), ECSignature(r, s));
    var good = 0;
    for (final d in [one, BigInt.two, BigInt.from(3), BigInt.from(5), n - one, n - BigInt.two, n ~/ BigInt.two]) {
      final key = NetKeys.fromScalar(bytes(d)).public;
      for (final z in [BigInt.zero, one, n - one, n, (one << 256) - one, n - d, d]) {
        for (final k in [one, BigInt.two, BigInt.from(7), n - one, n - BigInt.two]) {
          final r = (NetCrypto.curve.G * k)!.x!.toBigInteger()! % n;
          final s = (k.modInverse(n) * (z + r * d)) % n;
          for (final (a, b) in [(r, s), (r, n - s), (s, r), (r, one), (one, s)]) {
            if (a == BigInt.zero || b == BigInt.zero || a >= n || b >= n) continue;
            final ok = P256.verifyDigest(key, bytes(z), [...bytes(a), ...bytes(b)]);
            expect(ok, theirs(key, bytes(z), a, b), reason: 'd $d z $z k $k');
            if (ok) good++;
          }
        }
      }
    }
    expect(good, greaterThan(400));
  });
}
