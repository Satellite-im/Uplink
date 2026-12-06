import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/move_statement.dart';
import 'package:ghost_messaging/net/moves.dart';

/// Move statements and the rules every reader applies (docs/COMPROMISE_RECOVERY.md, sections 2 and 12; stage 1, the
/// read side). test/vectors/move_v1.json holds the signed bytes and statements, good and bad with why; this test writes
/// it (UPDATE_MOVE_VECTORS=1, or where it is missing) and holds the app to it. The relay's tests read the same file
/// once it checks moves (stage 2).

const _vectors = 'test/vectors/move_v1.json';
final _now = DateTime.utc(2026, 12, 6, 12);
final _made = _now.subtract(const Duration(hours: 1));

KeysSigner _signer(int fill) => KeysSigner(NetKeys.fromScalar(List.filled(32, fill)));

Future<Map<String, Object?>> _build() async {
  final maya = _signer(0x21), mayaNew = _signer(0x22), thief = _signer(0x23);
  final listed = await MoveStatement.make(maya, mayaNew, device: 'ab' * 16, now: _made);
  final unlisted = await MoveStatement.make(maya, mayaNew, now: _made);
  final raced = await MoveStatement.make(maya, thief, now: _made.add(const Duration(minutes: 1)));
  final base = listed.toJson();
  Map<String, Object?> but(Map<String, Object?> changes) => {...base, ...changes};
  String flip(String b64) {
    final b = base64Decode(b64);
    b[10] ^= 1;
    return base64Encode(b);
  }

  // A statement whose new key signed something other than the old key's exact signature: the old signature of the
  // unlisted one, the new one of the listed one.
  final mixed = but({'sn': unlisted.toJson()['sn']});
  return {
    'now': _now.millisecondsSinceEpoch,
    'signed': {
      'fields': {'o': listed.o, 'ok': base['ok'], 'n': listed.n, 'nk': base['nk'], 't': listed.t, 'd': listed.d},
      'hex': NetCrypto.hex(MoveStatement.signedBytes(o: listed.o, ok: listed.ok, n: listed.n, nk: listed.nk, t: listed.t, d: listed.d)),
    },
    'good': [
      {'name': 'made on a listed device', 'move': base},
      {'name': 'made on a device not on the list', 'move': unlisted.toJson()},
      {'name': 'the same old keys moved to someone else\'s (a race; valid on its own)', 'move': raced.toJson()},
    ],
    'bad': [
      {'name': 'another version', 'why': 'shape', 'move': but({'v': 2})},
      {'name': 'no new signature', 'why': 'shape', 'move': Map.of(base)..remove('sn')},
      {'name': 'a device id that isn\'t one', 'why': 'shape', 'move': but({'d': 'phone'})},
      {'name': 'moved to itself', 'why': 'shape', 'move': but({'n': base['o'], 'nk': base['ok']})},
      {'name': 'the old name not its key\'s', 'why': 'name', 'move': but({'o': thief.id})},
      {'name': 'the new name not its key\'s', 'why': 'name', 'move': but({'n': thief.id})},
      {'name': 'made eleven minutes ahead of the clock', 'why': 'future', 'move': (await MoveStatement.make(maya, mayaNew, now: _now.add(const Duration(minutes: 11)))).toJson()},
      {'name': 'the time changed after it was signed', 'why': 'signature', 'move': but({'t': listed.t + 1})},
      {'name': 'the device changed after it was signed', 'why': 'signature', 'move': but({'d': ''})},
      {'name': 'the new key swapped for another', 'why': 'signature', 'move': but({'n': thief.id, 'nk': base64Encode(thief.publicKey)})},
      {'name': 'the old signature broken', 'why': 'signature', 'move': but({'so': flip(base['so']! as String)})},
      {'name': 'the new signature broken', 'why': 'signature', 'move': but({'sn': flip(base['sn']! as String)})},
      {'name': 'the new key countersigned another old signature', 'why': 'signature', 'move': mixed},
    ],
  };
}

void main() {
  test('the vectors: made the same every time, and every good one checks and every bad one doesn\'t', () async {
    final built = await _build();
    final file = File(_vectors);
    if (!file.existsSync() || Platform.environment['UPDATE_MOVE_VECTORS'] == '1') {
      file.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(built)}\n');
    }
    final v = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    expect(jsonEncode(v), jsonEncode(built), reason: 'the same keys, times and words make the same bytes and signatures');
    final now = DateTime.fromMillisecondsSinceEpoch(v['now'] as int, isUtc: true);
    final f = v['signed']['fields'] as Map;
    expect(
      NetCrypto.hex(MoveStatement.signedBytes(o: f['o'], ok: base64Decode(f['ok']), n: f['n'], nk: base64Decode(f['nk']), t: f['t'], d: f['d'])),
      v['signed']['hex'],
    );
    for (final g in v['good'] as List) {
      final m = MoveStatement.check(g['move'], now: now);
      expect(m, isNotNull, reason: g['name']);
      expect(jsonEncode(m!.toJson()), jsonEncode(g['move']), reason: g['name']);
    }
    for (final b in v['bad'] as List) {
      expect(MoveStatement.check(b['move'], now: now), isNull, reason: b['name']);
    }
  });

  test('held to one old identity where the one passing it on says whose it is', () async {
    final maya = _signer(1), next = _signer(2);
    final m = (await MoveStatement.make(maya, next)).toJson();
    expect(MoveStatement.check(m, forOld: maya.id), isNotNull);
    expect(MoveStatement.check(m, forOld: next.id), isNull);
  });

  group('the rules every reader applies', () {
    late KeysSigner maya, mayaNew, thief, later;
    setUpAll(() {
      maya = _signer(3);
      mayaNew = _signer(4);
      thief = _signer(5);
      later = _signer(6);
    });

    test('first seen wins; the same again is a repeat; another new id contests and neither is taken until one is picked', () async {
      final moves = Moves();
      final hers = await MoveStatement.make(maya, mayaNew);
      expect(moves.take(hers.toJson()), MoveTake.first);
      expect(moves.current(maya.id), mayaNew.id);
      expect(moves.currentKey(maya.id), NetCrypto.hex(mayaNew.publicKey));
      expect(moves.take(hers.toJson()), MoveTake.repeat);
      expect(moves.take((await MoveStatement.make(maya, mayaNew)).toJson()), MoveTake.repeat, reason: 'made again, same new keys');
      expect(moves.retired(maya.id), isTrue);
      expect(moves.retired(mayaNew.id), isFalse);
      // The thief races with a move of their own.
      expect(moves.take((await MoveStatement.make(maya, thief)).toJson()), MoveTake.contested);
      expect(moves.contested(maya.id), isTrue);
      expect(moves.current(maya.id), isNull, reason: 'nobody is taken as Maya while it is contested');
      expect(moves.claims(maya.id).map((m) => m.n), [mayaNew.id, thief.id]);
      expect(moves.of(maya.id)!.n, mayaNew.id, reason: 'the first is still the first');
      // Maya's friend compares a safety number with her and picks hers.
      moves.choose(maya.id, mayaNew.id);
      expect(moves.contested(maya.id), isFalse);
      expect(moves.current(maya.id), mayaNew.id);
      expect(() => moves.choose(maya.id, later.id), throwsArgumentError);
    });

    test('a move is final: the old id can\'t be named as new, and a chain is followed up to eight moves', () async {
      final moves = Moves();
      expect(moves.take((await MoveStatement.make(maya, mayaNew)).toJson()), MoveTake.first);
      expect(moves.take((await MoveStatement.make(thief, maya)).toJson()), MoveTake.refused, reason: 'Maya\'s old id is no one now');
      expect(moves.take((await MoveStatement.make(mayaNew, later)).toJson()), MoveTake.first, reason: 'copied again, moved again');
      expect(moves.current(maya.id), later.id);
      expect(moves.foldedInto(later.id), unorderedEquals([maya.id, mayaNew.id]));
      // Nine moves in a row: past the limit, the chain says nobody.
      final chain = [for (var i = 0; i < 10; i++) _signer(0x40 + i)];
      for (var i = 0; i < 9; i++) {
        moves.take((await MoveStatement.make(chain[i], chain[i + 1])).toJson());
      }
      expect(moves.current(chain[1].id), chain[9].id, reason: 'eight moves on');
      expect(moves.current(chain[0].id), isNull, reason: 'nine');
      expect(moves.take({'v': 1}), MoveTake.refused);
    });

    test('kept and put back, each statement checked again; what was picked is kept', () async {
      String? kept;
      final moves = Moves(keep: (j) => kept = j);
      moves.take((await MoveStatement.make(maya, mayaNew)).toJson());
      moves.take((await MoveStatement.make(maya, thief)).toJson());
      moves.choose(maya.id, thief.id);
      final again = Moves()..restore(kept!);
      expect(again.claims(maya.id).map((m) => m.n), [mayaNew.id, thief.id]);
      expect(again.current(maya.id), thief.id);
      expect(again.heardAt(maya.id), isNotNull);
      // A statement changed on disk is dropped.
      final j = jsonDecode(kept!) as Map;
      ((j['first'] as List).first as Map)['m']['t'] = 5;
      final broken = Moves()..restore(jsonEncode(j));
      expect(broken.retired(maya.id), isFalse);
      expect((Moves()..restore('not json')).retired(maya.id), isFalse);
    });
  });
}
