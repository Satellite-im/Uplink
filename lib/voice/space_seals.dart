import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../mentions.dart';
import '../net/crypto.dart';
import 'p256_check.dart';
import 'seal_check.dart';

export 'seal_check.dart' show SealJob;

/// Each author's signature on what they say in a space's chat: a message, an edit, a deletion, a vote, a reaction
/// (Matt, 2026-12-11: "start on the per-message author signatures").
///
/// **Why.** What is said live comes stamped by the relay with who sent it; what a device hands a newcomer in a history
/// answer (`hist`, `votes`, `reacts`) carries only that device's word. A member's changed app could put words in the
/// owner's mouth for whoever came later, so since 0.13.61 a history answer was taken only for its sender's own entries
/// (0aed7901), and everyone else's came only as the relay kept them: 30 days, 5,000 frames, and none of what was sealed
/// under a circle key changed since. Signed, anyone's entry can be handed on by any member, and checked by whoever gets
/// it: the words are their author's or they are not taken.
///
/// **A seal** (`sl`) is the author's public key (33 bytes, compressed) then their signature (r then s, 64 bytes), in
/// base64: 132 characters. Whoever checks it holds the key to the author's id (NetCrypto.idOf), so it can't be passed
/// off as anyone else's. What is signed starts with words naming the kind and its version and a newline, then:
///
/// - `uplink-space msg v1`: the room, the author, the SHA-256 of the message's [frame] in [canonical] JSON, and its
///   [wordsHash]. The frame is the message as said, but for its words: id, time, name, thread, files, sticker, voice,
///   poll, note, reply, blend circle, receipt and cards; the words (`x`/`w`, `mn`) are hashed apart so that an edit
///   can stand in for them ([HangoutMessage.sealedWords] keeps the hash of the words first signed).
/// - `uplink-space edit v1`: the room, the editor, the message's id, the time of the edit (8 bytes) and the new words'
///   [wordsHash].
/// - `uplink-space del v1`: the room, who deleted it, the message's id.
/// - `uplink-space vote v1`: the room, the voter, the poll's id, the time (8 bytes), how many answers (1 byte) and each
///   (1 byte).
/// - `uplink-space react v1`: the room, who, the message's id, the emoji, on or off (1 byte), the time (8 bytes).
///
/// **Not `sg`.** That is the SDK's signature on the same packets (uplink-sdk, PROTOCOL.md, "Signed packets"), in another
/// form: hex, with its key in `k`, over the packet's own text. Both were called `sg` for a day (2026-12-11), and then
/// each took the other's for a forgery and dropped the message. The SDK's chat drops anything with an `sg` it can't
/// check, so no seal here goes under that name; and its `sg` is passed over here, its messages taken on the relay's word
/// as any that came unsigned. A deletion goes with the SDK's signature too ([sdkPacket]): its chat takes what was
/// written with the SDK away for nothing less, and what a moderator here took away stayed up on a site's page.
///
/// A string goes as its UTF-8 length (2 bytes, big end first) and its bytes; a time as 8 bytes, big end first. The room
/// is the space's chat room ([VoiceChannel.chatRoom]), the same on every device and under every key, so nothing signed
/// in one space can be passed off in another, and a message's thread is in its frame, so it can't be moved into
/// another. test/space_seals_vectors.json holds the bytes, for anything else that signs or checks them.
///
/// **Older apps** read none of it: `sl`, `sh` and `se` are fields they pass over, and a vote's or a reaction's seal
/// goes in a map beside the votes (`vs`, `rs`) rather than in the two-element lists 0.13.61 reads.
class SpaceSeals {
  SpaceSeals._();

  static const msgWords = 'uplink-space msg v1\n';
  static const editWords = 'uplink-space edit v1\n';
  static const delWords = 'uplink-space del v1\n';
  static const voteWords = 'uplink-space vote v1\n';
  static const reactWords = 'uplink-space react v1\n';

  /// What of a message's JSON its seal covers besides its words, by key: whatever else a later build adds goes unsigned
  /// until a version 2 says it, so that an older app's check of a newer app's message still comes out the same.
  static const frameKeys = {'id', 'at', 'n', 'th', 'a', 'st', 'vo', 'pl', 'pn', 'rp', 'cb', 'pr', 'em'};

  /// [message] (a message's JSON, as said or as kept) cut down to what its seal covers besides its words.
  static Map<String, Object?> frame(Map<String, Object?> message) => {
        for (final k in frameKeys)
          if (message.containsKey(k) && message[k] != null) k: message[k],
      };

  /// The SHA-256 of a message's words as read ([text], and the [mentions] in them): what a message's seal and an
  /// edit's both cover, so an edit's seal vouches for words its message's no longer does.
  static Uint8List wordsHash(String text, List<Mention> mentions) =>
      NetCrypto.sha256(utf8.encode(canonical({'mn': [for (final m in mentions) m.toJson()], 'w': text})));

  /// What an author signs for a message in [room], whose JSON is [message] and whose words hash to [words].
  static Uint8List messageBytes(String room, String author, Map<String, Object?> message, List<int> words) => (_Bytes(msgWords)
        ..string(room)
        ..string(author)
        ..add(NetCrypto.sha256(utf8.encode(canonical(frame(message)))))
        ..add(words))
      .done();

  static Uint8List editBytes(String room, String editor, String id, int at, List<int> words) => (_Bytes(editWords)
        ..string(room)
        ..string(editor)
        ..string(id)
        ..time(at)
        ..add(words))
      .done();

  static Uint8List deleteBytes(String room, String by, String id) => (_Bytes(delWords)
        ..string(room)
        ..string(by)
        ..string(id))
      .done();

  static Uint8List voteBytes(String room, String voter, String poll, int at, List<int> choices) {
    if (choices.length > 255 || choices.any((c) => c < 0 || c > 255)) throw const FormatException('not choices a vote can hold');
    return (_Bytes(voteWords)
          ..string(room)
          ..string(voter)
          ..string(poll)
          ..time(at)
          ..byte(choices.length)
          ..add(choices))
        .done();
  }

  static Uint8List reactionBytes(String room, String who, String message, String emoji, bool on, int at) => (_Bytes(reactWords)
        ..string(room)
        ..string(who)
        ..string(message)
        ..string(emoji)
        ..byte(on ? 1 : 0)
        ..time(at))
      .done();

  /// A packet with the SDK's signature on it (uplink-sdk, PROTOCOL.md, "Signed packets"), beside its seal: [sdkFields]
  /// are [what]'s but for `t`, with the signer's [key] in `k`; [sdkBytes] is what is signed, those as the JSON they go
  /// as; and [sdkPacket] is what goes. The SDK reads the text to the letter (`t`, `sg`, then what was signed), and a
  /// map's order is its text's, so it must go as it is made here.
  static Map<String, Object?> sdkFields(Map<String, Object?> what, List<int> key) =>
      {for (final e in what.entries) if (e.key != 't' && e.key != 'sg' && e.key != 'k') e.key: e.value, 'k': NetCrypto.hex(key)};

  static Uint8List sdkBytes(String room, String kind, Map<String, Object?> fields) => utf8.encode('ghost-hangout signed v1|$room|$kind|${jsonEncode(fields)}');

  static Map<String, Object?> sdkPacket(Map<String, Object?> what, Map<String, Object?> fields, List<int> signature) => {'t': what['t'], 'sg': NetCrypto.hex(signature), ...fields};

  /// What checking the SDK's signature on [said] asks (a packet's own text, read as [m]), by [from] in [room]: what was
  /// signed is the text to the letter, less its `t` and `sg`, which go first. Null where it isn't signed so, or by
  /// anyone but [from].
  static SealJob? sdkJob(String said, Map<String, dynamic> m, {required String room, required String from}) {
    final t = m['t'], sg = m['sg'], k = m['k'];
    if (t is! String || sg is! String || k is! String || !RegExp(r'^[0-9a-f]{128}$').hasMatch(sg) || !RegExp(r'^0[23][0-9a-f]{64}$').hasMatch(k)) return null;
    final head = '{"t":"$t","sg":"$sg",';
    if (!said.startsWith(head) || NetCrypto.idOf(NetCrypto.unhex(k)) != from) return null;
    return (key: NetCrypto.unhex(k), bytes: utf8.encode('ghost-hangout signed v1|$room|$t|{${said.substring(head.length)}'), sig: NetCrypto.unhex(sg));
  }

  /// [j] as canonical JSON: a map's keys in order (by UTF-16 code units), nothing between the parts, a string with
  /// only `"`, `\` and control characters escaped (`\u00xx`), a whole number below 2^53 in its digits, any other number
  /// as `f` and the 16 hex digits of its IEEE 754 bits. A browser and a computer write the same: `1.0` is `1` on both,
  /// where Dart's own JSON writes it `1.0` on one and `1` on the other.
  static String canonical(Object? j) {
    final out = StringBuffer();
    void write(Object? v) {
      if (v == null) {
        out.write('null');
      } else if (v is bool) {
        out.write(v ? 'true' : 'false');
      } else if (v is num) {
        final d = v.toDouble();
        if (d.isFinite && d == d.truncateToDouble() && d.abs() <= 9007199254740992) {
          out.write(v.toInt());
        } else {
          final b = ByteData(8)..setFloat64(0, d);
          out.write('f');
          for (var i = 0; i < 8; i++) {
            out.write(b.getUint8(i).toRadixString(16).padLeft(2, '0'));
          }
        }
      } else if (v is String) {
        out.write('"');
        for (final c in v.codeUnits) {
          if (c == 0x22) {
            out.write(r'\"');
          } else if (c == 0x5c) {
            out.write(r'\\');
          } else if (c < 0x20) {
            out.write('\\u${c.toRadixString(16).padLeft(4, '0')}');
          } else {
            out.writeCharCode(c);
          }
        }
        out.write('"');
      } else if (v is List) {
        out.write('[');
        for (var i = 0; i < v.length; i++) {
          if (i > 0) out.write(',');
          write(v[i]);
        }
        out.write(']');
      } else if (v is Map) {
        final keys = [for (final k in v.keys) '$k']..sort();
        out.write('{');
        for (var i = 0; i < keys.length; i++) {
          if (i > 0) out.write(',');
          write(keys[i]);
          out.write(':');
          write(v[keys[i]]);
        }
        out.write('}');
      } else {
        throw FormatException('not JSON: ${v.runtimeType}');
      }
    }

    write(j);
    return out.toString();
  }

  // --- a seal as it travels ---------------------------------------------------------------------------------------

  /// [key] (33 bytes) and [signature] (64) as a seal.
  static String pack(List<int> key, List<int> signature) => base64Encode([...key, ...signature]);

  /// The key and signature in [seal]; null where it is not one.
  static ({Uint8List key, Uint8List sig})? unpack(Object? seal) {
    if (seal is! String || seal.length != 132) return null;
    try {
      final b = base64Decode(seal);
      if (b.length != 97 || (b[0] != 2 && b[0] != 3)) return null;
      return (key: Uint8List.sublistView(b, 0, 33), sig: Uint8List.sublistView(b, 33));
    } catch (_) {
      return null;
    }
  }

  /// Whose [seal] is: the id its key makes; null where it is not one.
  static String? signer(Object? seal) {
    final s = unpack(seal);
    return s == null ? null : NetCrypto.idOf(s.key);
  }

  /// A words hash as kept (`sh`), and back; null where it is not one.
  static String packHash(List<int> hash) => base64Encode(hash);
  static Uint8List? unpackHash(Object? h) {
    if (h is! String || h.length != 44) return null;
    try {
      final b = base64Decode(h);
      return b.length == 32 ? b : null;
    } catch (_) {
      return null;
    }
  }

  /// What checking [seal] over [bytes] asks, where [seal] is [by]'s own (its key makes [by]); null where it isn't.
  static SealJob? job(Object? seal, String by, Uint8List bytes) {
    final s = unpack(seal);
    if (s == null || NetCrypto.idOf(s.key) != by) return null;
    return (key: s.key, bytes: bytes, sig: s.sig);
  }

  // --- checking ----------------------------------------------------------------------------------------------------

  /// What checks seals, for a test that counts them or wants them checked some other way; null: the app's own
  /// ([checkSeals]: P-256 in Dart, a batch of them on an isolate of its own, or the browser's own in a browser).
  static Future<List<bool>> Function(List<SealJob> jobs)? checker;

  /// How many seals have been checked (not answered from [_known]), for a test.
  static int checked = 0;

  /// Whether each of [jobs] holds: checked a batch at a time, apart from whatever asks, so that what a relay hands over
  /// at once (a room's month) goes to an isolate in a few lots rather than one by one on the screen's.
  static Future<List<bool>> check(List<SealJob> jobs) {
    if (jobs.isEmpty) return Future.value(const []);
    final done = Completer<List<bool>>();
    _waiting.add((jobs: jobs, done: done));
    _flush ??= Timer(Duration.zero, _run);
    return done.future;
  }

  /// Whether all of [jobs] hold.
  static Future<bool> all(List<SealJob> jobs) async => (await check(jobs)).every((ok) => ok);

  static final List<({List<SealJob> jobs, Completer<List<bool>> done})> _waiting = [];
  static Timer? _flush;

  /// The most checked in one go.
  static const batch = 256;

  static Future<void> _run() async {
    while (_waiting.isNotEmpty) {
      final asks = <({List<SealJob> jobs, Completer<List<bool>> done})>[];
      var n = 0;
      while (_waiting.isNotEmpty && (asks.isEmpty || n + _waiting.first.jobs.length <= batch)) {
        final a = _waiting.removeAt(0);
        asks.add(a);
        n += a.jobs.length;
      }
      // Each seal once: one seen before is answered as it was. The answers are kept here until they are given, not read
      // back from [_known] after: with that full, what this lot adds to it could push out an answer this same lot was
      // waiting on, and a seal that holds was then answered as one that doesn't (its message taken out).
      final names = [for (final a in asks) [for (final j in a.jobs) _keyOf(j)]];
      final answers = <String, bool>{};
      final todo = <String, SealJob>{};
      for (var i = 0; i < asks.length; i++) {
        for (var j = 0; j < names[i].length; j++) {
          final k = names[i][j], had = _known[k];
          if (had != null) {
            answers[k] = had;
          } else {
            todo[k] = asks[i].jobs[j];
          }
        }
      }
      if (todo.isNotEmpty) {
        final jobs = todo.values.toList();
        List<bool> got;
        try {
          got = await (checker ?? checkSeals)(jobs);
        } catch (_) {
          // Not having been able to look isn't having found anything wrong: looked at here instead.
          got = [for (final j in jobs) P256.verify(j.key, j.bytes, j.sig)];
        }
        checked += jobs.length;
        for (final (i, k) in todo.keys.indexed) {
          if (_known.length >= mostKnown) _known.remove(_known.keys.first);
          answers[k] = _known[k] = got[i];
        }
      }
      for (var i = 0; i < asks.length; i++) {
        asks[i].done.complete([for (final k in names[i]) answers[k] ?? false]);
      }
    }
    _flush = null;
  }

  /// Answers already had, the newest [mostKnown]: the same message comes live and again in a history answer.
  static final Map<String, bool> _known = {};
  static const mostKnown = 4096;

  static String _keyOf(SealJob j) => '${base64Encode(j.sig)}|${base64Encode(NetCrypto.sha256([...j.key, ...j.bytes]))}';

  /// Forgets what was checked: for a test that changes [checker].
  static void forget() => _known.clear();
}

/// Bytes as a signed thing is laid out: its words first.
class _Bytes {
  _Bytes(String words) {
    _out.add(utf8.encode(words));
  }

  final _out = BytesBuilder();

  void string(String s) {
    final b = utf8.encode(s);
    if (b.length > 0xffff) throw const FormatException('too long to sign');
    _out
      ..addByte(b.length >> 8)
      ..addByte(b.length & 0xff)
      ..add(b);
  }

  /// Eight bytes, big end first, without 64-bit arithmetic (a browser has none): a time is below 2^53.
  void time(int t) {
    if (t < 0 || t > 0x1fffffffffffff) throw const FormatException('not a time');
    _out.add([0, (t ~/ 0x1000000000000) & 0xff, (t ~/ 0x10000000000) & 0xff, (t ~/ 0x100000000) & 0xff, (t ~/ 0x1000000) & 0xff, (t ~/ 0x10000) & 0xff, (t ~/ 0x100) & 0xff, t & 0xff]);
  }

  void byte(int b) => _out.addByte(b);
  void add(List<int> b) => _out.add(b);
  Uint8List done() => _out.toBytes();
}
