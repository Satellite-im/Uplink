import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'kept_log.dart' show ownerOnly;

/// What the hub keeps for people who are away, on disk, so a restart doesn't lose it (GMFB-24: "Waiting packets survive
/// a hub restart (store them on disk, still sealed)"). Only where its keeper switched it on (hub.dart, `keepHeld`;
/// `GHOST_HUB_KEEP_HELD=1`): off, nothing here is made or read and the hub holds everything in memory, as before.
///
/// Two kinds of thing are kept, each exactly as the hub holds it in memory: a packet held for someone away (the sealed
/// bytes as the hub stamped them, with who it is for, when it came, and which of the sender's own devices sent it where
/// it was to their own name), and a packet a room keeps for whoever joins later (the sealed bytes, the room, the hash
/// of its token, when it came). Nothing else: no address, no name, nothing the hub can open.
///
/// **How it is written.** Append-only files (segments, `seg-<n>.log`, at most about [segmentBytes] each) of records,
/// each its length, a CRC-32 of it, then it: a thing kept (`add`, with a number of its own), or a thing gone (`drop`, by
/// that number: handed over, expired, or pushed out by a limit). Records wait in memory and are written together every
/// [flushEvery] (or as the hub stops), so a packet held costs the hot path a copy into a list, and a packet to someone
/// who is here is never written at all. A process killed at any moment leaves at most the last [flushEvery] of records
/// unwritten and at most one record half written, which reading drops: the length and checksum find where a file was
/// torn, and everything before it stands.
///
/// **How it stays small.** The oldest segment is written again into the newest whenever the files hold more than
/// twice what still stands plus [slack] (or the oldest holds nothing that stands): what still stands in it is appended
/// again under the same numbers, made sure of on disk, and only then is the old file deleted. A copy read twice (the
/// relay stopped between the copy and the delete) is the same thing twice, kept once. Always the oldest, so a `drop`
/// never outlives the `add` it takes away.
///
/// A write that fails (a full disk) turns the store off with a line on stderr: the hub goes on holding in memory.
///
/// **What is in memory** (audit of 2026-12-11, M13: every packet kept was in memory as well as on disk, a gigabyte held
/// and two of history allowed where the service may use 300 MB): for each thing that stands, where its record is (its
/// segment, where in it, how long), and nothing of what it carries. The hub keeps its own few words about each (when it
/// came, how long it is) and asks for the packets themselves only as it hands them over ([read], a segment at a time).
/// A packet not yet written (the last [flushEvery]) is still here in memory and is read from there. The files are
/// exactly what they were: a build from before reads these, and this reads those.
class HeldStore {
  HeldStore(this.dir, {this.segmentBytes = 8 << 20, this.flushEvery = const Duration(milliseconds: 200), this.slack = 16 << 20});

  final Directory dir;
  final int segmentBytes;
  final Duration flushEvery;
  final int slack;

  /// The longest record read: a packet as long as the hub takes one ([maxPacket] and what the hub puts in front), and
  /// what is kept with it.
  static const maxPacket = 64 * 1024 + 64;
  static const _maxRecord = maxPacket + 512;
  static const _magic = 'GHHELD01';

  static const _add = 1, _keep = 2, _drop = 3;

  /// What stands, by number: the segment its record is written in, where in it, and how long, as one number ([_at]:
  /// there may be half a million, and a number costs a third of what an object would). And how many stand in each
  /// segment. The packets themselves are on disk alone, but those not yet written ([_unwritten]).
  final Map<int, int> _live = {};

  /// A record's place as one number: its segment (the high bits), where in it (25 bits: a segment is [segmentBytes]
  /// and one record at the most, under 32 MB) and how long it is, its eight bytes of length and checksum too (17 bits).
  static int _at(int seg, int off, int size) => (seg << 42) | (off << 17) | size;
  static const _offMost = 1 << 25, _segMost = 1 << 20;
  static int _segOf(int at) => at >> 42;
  static int _offOf(int at) => (at >> 17) & 0x1ffffff;
  static int _sizeOf(int at) => at & 0x1ffff;
  final SplayTreeMap<int, int> _segBytes = SplayTreeMap();
  final Map<int, int> _segLive = {};

  /// The most that waits to be written before it is written without waiting for the timer: what waits is in memory.
  static const pendingMost = 4 << 20;
  int _pendingBytes = 0;

  /// The packets of the records that wait to be written, by number: read from here until they are on disk. After a
  /// write that failed they stay (nothing else has them).
  final Map<int, Uint8List> _unwritten = {};
  int _liveBytes = 0;
  int _next = 1;
  int _cur = 0;

  final List<({int seg, Uint8List bytes})> _pending = [];
  RandomAccessFile? _raf;
  int _rafSeg = -1;
  Timer? _timer;
  bool _compacting = false;
  bool _closed = false;
  bool _broken = false;
  bool _loaded = false;

  /// When the hub that last stopped cleanly had started, where it said so as it stopped ([close]); null after a crash,
  /// or where the store is new. Read once, by [load].
  int? cleanSince;

  /// How many things stand, their bytes as written, and the bytes of every segment on disk: for a test, and for what
  /// the store says it uses.
  int get live => _live.length;
  int get liveBytes => _liveBytes;
  int get diskBytes => _segBytes.values.fold(0, (n, b) => n + b);
  int get segments => _segBytes.length;

  /// Whether writes have stopped for a failure ([HeldStore] above); the hub then holds in memory alone.
  bool get broken => _broken;

  /// Whether nothing waits to be written and no old segment is being written again, for a test to wait on.
  bool get idle => _pending.isEmpty && _timer == null && !_compacting;

  /// Whether an old segment is being written again and deleted ([_maybeCompact]), for a test to wait on.
  bool get compacting => _compacting;

  File _segFile(int n) => File('${dir.path}/seg-${n.toString().padLeft(8, '0')}.log');
  File get _cleanFile => File('${dir.path}/clean.json');

  /// Reads everything kept, in the order it was kept, and starts a segment of its own to write to. A torn or unreadable
  /// end of a segment is passed over, never fatal. Without [frames] what is given back says everything of each thing
  /// but its packet ([StoredHeld.frame] is empty; [StoredHeld.length] and [StoredHeld.first] say how long it is and
  /// its first byte): the hub's way, so a start never has every packet in memory at once (a segment is read, looked
  /// through and let go before the next). Without [items] nothing is given back at all, only where each thing is
  /// is learnt: [each] then says them one at a time, so not even a list of them all stands in memory.
  List<StoredHeld> load({bool frames = true, bool items = true}) => _load(frames, items);

  List<StoredHeld> _load(bool frames, bool wanted) {
    _loaded = true;
    try {
      dir.createSync(recursive: true);
    } catch (e) {
      _fail('could not make ${dir.path}: $e');
      return const [];
    }
    try {
      final clean = _cleanFile;
      if (clean.existsSync()) {
        final m = jsonDecode(clean.readAsStringSync());
        if (m is Map && m['since'] is int) cleanSince = m['since'] as int;
        clean.deleteSync();
      }
    } catch (_) {
      cleanSince = null;
    }
    final found = <int>[];
    final items = <int, StoredHeld>{};
    for (final f in dir.listSync()) {
      final name = f.uri.pathSegments.last;
      final m = RegExp(r'^seg-(\d{8})\.log$').firstMatch(name);
      if (f is File && m != null) found.add(int.parse(m.group(1)!));
    }
    found.sort();
    for (final seg in found) {
      Uint8List bytes;
      try {
        bytes = _segFile(seg).readAsBytesSync();
      } catch (_) {
        bytes = Uint8List(0);
      }
      _segBytes[seg] = bytes.length;
      _segLive[seg] = 0;
      _replay(bytes, frames, (seq, item, off, size) {
        if (seq >= _next) _next = seq + 1;
        _forget(seq);
        items.remove(seq);
        if (item != null) {
          _stand(seq, seg, off, size);
          if (wanted) items[seq] = item;
        }
      });
    }
    _cur = (found.isEmpty ? 0 : found.last) + 1;
    _startSegment();
    final out = items.values.toList()..sort((a, b) => a.seq.compareTo(b.seq));
    return out;
  }

  /// Everything that stands and is written, one at a time, without its packet ([StoredHeld.frame] is empty): a segment
  /// is read, what still stands in it is said, and it is let go before the next. In the order of the files, which is
  /// not always the order things were kept in (what an old segment still held is written again at the end): whoever
  /// asks puts them in order by [StoredHeld.seq].
  void each(void Function(StoredHeld item) f) {
    for (final seg in _segBytes.keys.toList()) {
      if ((_segLive[seg] ?? 0) == 0) continue;
      final Uint8List bytes;
      try {
        bytes = _segFile(seg).readAsBytesSync();
      } catch (_) {
        continue;
      }
      _replay(bytes, false, (seq, item, off, size) {
        final at = _live[seq];
        if (item != null && at != null && _segOf(at) == seg && _offOf(at) == off) f(item);
      }, check: false);
    }
  }

  /// Plays the records of one segment's [bytes]: [each] is told every number, with what it keeps (null for a drop) and
  /// the bytes its record took. Stops at the first record that is torn or doesn't check out, and says how far it read.
  static int replay(Uint8List bytes, void Function(int seq, StoredHeld? item, int size) each) => _replay(bytes, true, (seq, item, off, size) => each(seq, item, size));

  /// As [replay], and [each] is told where in [bytes] each record begins too; without [frames] nothing of a packet is
  /// copied out.
  /// Without [check] the checksums are not worked out again (a segment already read through once, at the start).
  static int _replay(Uint8List bytes, bool frames, void Function(int seq, StoredHeld? item, int off, int size) each, {bool check = true}) {
    if (bytes.length < _magic.length || ascii.decode(bytes.sublist(0, _magic.length), allowInvalid: true) != _magic) return 0;
    final view = ByteData.sublistView(bytes);
    var off = _magic.length;
    while (off + 8 <= bytes.length) {
      final len = view.getUint32(off), crc = view.getUint32(off + 4);
      if (len < 9 || len > _maxRecord || off + 8 + len > bytes.length) break;
      final payload = Uint8List.sublistView(bytes, off + 8, off + 8 + len);
      if (check && crc32(payload) != crc) break;
      final decoded = _decode(payload, frames: frames);
      if (decoded == null) break;
      each(decoded.seq, decoded.item, off, 8 + len);
      off += 8 + len;
    }
    return off;
  }

  static ({int seq, StoredHeld? item})? _decode(Uint8List p, {bool frames = true}) {
    final v = ByteData.sublistView(p);
    final kind = p[0], seq = v.getInt64(1);
    if (seq <= 0) return null;
    if (kind == _drop) return p.length == 9 ? (seq: seq, item: null) : null;
    if (p.length < 17) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(v.getInt64(9));
    if (kind == _add) {
      if (p.length < 17 + 16 + 2) return null;
      final to = _hexOf(p, 17, 16);
      final devLen = v.getUint16(33);
      if (p.length < 35 + devLen) return null;
      final dev = devLen == 0 ? null : utf8.decode(p.sublist(35, 35 + devLen), allowMalformed: true);
      final from = 35 + devLen;
      return (seq: seq, item: StoredHeld.mail(seq, at, to, dev, frames ? Uint8List.fromList(p.sublist(from)) : _nothing, length: p.length - from, first: p.length > from ? p[from] : 0, from: frames ? 0 : StoredHeld.senderOf(p, from)));
    }
    if (kind == _keep) {
      if (p.length < 17 + 1 + 16 + 32) return null;
      final room = '${p[17] == 1 ? 'ro:' : ''}${_hexOf(p, 18, 16)}';
      final hash = _hexOf(p, 34, 32);
      return (seq: seq, item: StoredHeld.kept(seq, at, room, hash, frames ? Uint8List.fromList(p.sublist(66)) : _nothing, length: p.length - 66, first: p.length > 66 ? p[66] : 0));
    }
    return null;
  }

  static final Uint8List _nothing = Uint8List(0);

  static const _digits = '0123456789abcdef';

  static String _hexOf(Uint8List b, int from, int n) {
    final out = Uint8List(2 * n);
    for (var i = 0; i < n; i++) {
      out[2 * i] = _digits.codeUnitAt(b[from + i] >> 4);
      out[2 * i + 1] = _digits.codeUnitAt(b[from + i] & 15);
    }
    return String.fromCharCodes(out);
  }

  static int _nibble(int c) => c <= 0x39 ? c - 0x30 : (c | 0x20) - 0x57;

  static void _putHex(Uint8List into, int at, String hex) {
    for (var i = 0; i + 1 < hex.length; i += 2) {
      into[at + i ~/ 2] = (_nibble(hex.codeUnitAt(i)) << 4) | _nibble(hex.codeUnitAt(i + 1));
    }
  }

  static Uint8List _encode(int kind, int seq, StoredHeld? item) {
    Uint8List p;
    if (item == null) {
      p = Uint8List(9);
    } else if (item.isMail) {
      final dev = item.byDevice == null ? const <int>[] : utf8.encode(item.byDevice!);
      p = Uint8List(35 + dev.length + item.frame.length);
      _putHex(p, 17, item.to!);
      ByteData.sublistView(p).setUint16(33, dev.length);
      p.setRange(35, 35 + dev.length, dev);
      p.setRange(35 + dev.length, p.length, item.frame);
    } else {
      p = Uint8List(66 + item.frame.length);
      final room = item.room!;
      p[17] = room.startsWith('ro:') ? 1 : 0;
      _putHex(p, 18, room.startsWith('ro:') ? room.substring(3) : room);
      _putHex(p, 34, item.hash!);
      p.setRange(66, p.length, item.frame);
    }
    p[0] = kind;
    final v = ByteData.sublistView(p)..setInt64(1, seq);
    if (item != null) v.setInt64(9, item.at.millisecondsSinceEpoch);
    final out = Uint8List(8 + p.length);
    ByteData.sublistView(out)
      ..setUint32(0, p.length)
      ..setUint32(4, crc32(p));
    out.setRange(8, out.length, p);
    return out;
  }

  void _stand(int seq, int seg, int off, int size) {
    // What has no number is not kept (a file longer, or numbered higher, than any build writes).
    if (off >= _offMost || size > 0x1ffff || seg >= _segMost) return;
    _live[seq] = _at(seg, off, size);
    _segLive[seg] = (_segLive[seg] ?? 0) + 1;
    _liveBytes += size;
  }

  void _forget(int seq) {
    final was = _live.remove(seq);
    if (was == null) return;
    final n = _segLive[_segOf(was)];
    if (n != null) _segLive[_segOf(was)] = n - 1;
    _liveBytes -= _sizeOf(was);
  }

  /// Whether the store is writing: read, not closed, and no write has failed.
  bool get writing => _writing;

  /// The packets of the things numbered [seqs], by number; one that is gone (dropped, or its record unreadable) is left
  /// out. Read from the files a segment at a time: one opening for each segment, and one read for records that lie
  /// together, so a room's history handed over is a few reads and not thousands (the relay has one thread, and these
  /// are made on it).
  Map<int, Uint8List> read(Iterable<int> seqs) {
    final out = <int, Uint8List>{};
    final bySeg = <int, List<({int seq, int off, int size})>>{};
    for (final seq in seqs) {
      final waiting = _unwritten[seq];
      if (waiting != null) {
        out[seq] = waiting;
        continue;
      }
      final at = _live[seq];
      if (at != null) (bySeg[_segOf(at)] ??= []).add((seq: seq, off: _offOf(at), size: _sizeOf(at)));
    }
    for (final e in bySeg.entries) {
      RandomAccessFile? f;
      try {
        f = _segFile(e.key).openSync();
        final list = e.value..sort((a, b) => a.off.compareTo(b.off));
        var i = 0;
        while (i < list.length) {
          // Records that lie together (little between them) are one read, of [_readMost] at most.
          var j = i, end = list[i].off + list[i].size;
          while (j + 1 < list.length && list[j + 1].off - end <= _readGap && list[j + 1].off + list[j + 1].size - list[i].off <= _readMost) {
            j++;
            end = list[j].off + list[j].size;
          }
          final start = list[i].off;
          f.setPositionSync(start);
          final bytes = f.readSync(end - start);
          for (var k = i; k <= j; k++) {
            final size = list[k].size, off = list[k].off - start;
            if (off + size > bytes.length || size < 17) continue;
            final view = ByteData.sublistView(bytes, off, off + size);
            final len = view.getUint32(0);
            if (len != size - 8) continue;
            final payload = Uint8List.sublistView(bytes, off + 8, off + size);
            if (crc32(payload) != view.getUint32(4)) continue;
            final item = _decode(payload)?.item;
            if (item != null && item.seq == list[k].seq) out[item.seq] = item.frame;
          }
          i = j + 1;
        }
      } catch (_) {
        // A segment that can't be read: what it held is left out, as a torn end is at the start.
      } finally {
        try {
          f?.closeSync();
        } catch (_) {}
      }
    }
    return out;
  }

  /// Records closer together than this are read in one go, and one read is at most this long.
  static const _readGap = 64 << 10, _readMost = 1 << 20;

  bool get _writing => _loaded && !_closed && !_broken;

  /// Keeps a packet held for [to] (32 hex digits) since [at]; [byDevice] for one an identity sent to its own name.
  /// Its number, for [drop]; 0 where the store isn't writing.
  int addMail(String to, DateTime at, String? byDevice, Uint8List frame) => _add_(StoredHeld.mail(0, at, to, byDevice, frame), _add);

  /// Keeps a packet the room kept under [room] (32 hex digits, `ro:` in front for a read-only room's) with the hash of
  /// its token [hash] (64 hex digits) since [at].
  int addKept(String room, String hash, DateTime at, Uint8List frame) => _add_(StoredHeld.kept(0, at, room, hash, frame), _keep);

  int _add_(StoredHeld item, int kind) {
    if (!_writing || item.frame.length > maxPacket || _cur >= _segMost - 1) return 0;
    final seq = _next++;
    final bytes = _encode(kind, seq, item.withSeq(seq));
    _unwritten[seq] = item.frame;
    final at = _enqueue(bytes);
    _stand(seq, at.seg, at.off, bytes.length);
    return seq;
  }

  /// [seq] is gone: handed over, expired, or pushed out.
  void drop(int seq) {
    if (seq <= 0 || !_live.containsKey(seq)) return;
    _forget(seq);
    _unwritten.remove(seq);
    if (_writing) _enqueue(_encode(_drop, seq, null));
  }

  /// Puts [bytes] (one record) with what waits to be written: the segment it will be in, and where in it.
  ({int seg, int off}) _enqueue(Uint8List bytes) {
    final have = _segBytes[_cur] ?? 0;
    // (And never so long that a place in it does not fit in its number, [_at].)
    if (have > _magic.length && (have + bytes.length > segmentBytes || have + bytes.length >= _offMost)) {
      _cur++;
      _startSegment();
    }
    final seg = _cur, off = _segBytes[seg] ?? 0;
    _pending.add((seg: seg, bytes: bytes));
    _segBytes[seg] = off + bytes.length;
    _pendingBytes += bytes.length;
    // What waits is in memory: written at once past [pendingMost], however long the timer is in coming.
    if (_pendingBytes >= pendingMost) {
      flushNow();
    } else {
      _timer ??= Timer(flushEvery, _tick);
    }
    return (seg: seg, off: off);
  }

  void _startSegment() {
    final head = Uint8List.fromList(ascii.encode(_magic));
    _segLive[_cur] = 0;
    _pending.add((seg: _cur, bytes: head));
    _segBytes[_cur] = head.length;
  }

  void _tick() {
    _timer = null;
    flushNow();
    _maybeCompact();
  }

  /// Writes what waits, now (no fsync: what is written survives the process being killed; [close] makes sure of it
  /// on disk).
  void flushNow() {
    _timer?.cancel();
    _timer = null;
    if (_broken || _pending.isEmpty) return;
    try {
      // Together, a megabyte a write at most: one call for many small records.
      final run = BytesBuilder(copy: true);
      void out() {
        if (run.isEmpty) return;
        _raf!.writeFromSync(run.takeBytes());
      }

      for (final p in _pending) {
        if (p.seg != _rafSeg) {
          out();
          _raf?.closeSync();
          // (A new segment is its owner's alone to read: audit of 2026-12-11, L23.)
          final seg = _segFile(p.seg);
          if (!seg.existsSync()) ownerOnly(seg);
          _raf = seg.openSync(mode: FileMode.append);
          _rafSeg = p.seg;
        }
        run.add(p.bytes);
        if (run.length >= 1 << 20) out();
      }
      out();
      _pending.clear();
      _pendingBytes = 0;
      _unwritten.clear();
    } catch (e) {
      _fail('could not write: $e');
    }
  }

  void _fail(String why) {
    if (_broken) return;
    _broken = true;
    _pending.clear();
    _pendingBytes = 0;
    stderr.writeln('relay: what is held for people away is kept in memory only from now: $why');
  }

  /// Writes the oldest segment again into the newest while the files hold far more than stands (see [HeldStore]): what
  /// still stands in it is read from the file and appended as it is, and each is known by its new place only once the
  /// copy is written.
  void _maybeCompact() {
    if (_compacting || !_writing) return;
    final sealed = _segBytes.keys.where((s) => s != _cur).toList();
    if (sealed.isEmpty) return;
    final oldest = sealed.first;
    final standing = _segLive[oldest] ?? 0;
    if (standing > 0 && diskBytes <= 2 * _liveBytes + slack) return;
    if (standing > 0) {
      // Everything that waits is written first: the old segment is then whole on disk, and read from there.
      flushNow();
      if (_broken) return;
      final Uint8List bytes;
      try {
        bytes = _segFile(oldest).readAsBytesSync();
      } catch (_) {
        return;
      }
      final moved = <({int seq, int seg, int off, int size})>[];
      _replay(bytes, false, (seq, item, off, size) {
        final at = _live[seq];
        if (item == null || at == null || _segOf(at) != oldest || _offOf(at) != off) return;
        final to = _enqueue(Uint8List.sublistView(bytes, off, off + size));
        moved.add((seq: seq, seg: to.seg, off: to.off, size: size));
      });
      flushNow();
      if (_broken) return;
      for (final m in moved) {
        final at = _live[m.seq];
        if (at == null || _segOf(at) != oldest) continue;
        _segLive[oldest] = (_segLive[oldest] ?? 1) - 1;
        _segLive[m.seg] = (_segLive[m.seg] ?? 0) + 1;
        _live[m.seq] = _at(m.seg, m.off, m.size);
      }
    }
    _compacting = true;
    unawaited(_retire(oldest));
  }

  /// Makes sure of the copies on disk, then deletes the old segment.
  Future<void> _retire(int oldest) async {
    try {
      for (final s in _segBytes.keys.where((s) => s > oldest).toList()) {
        final f = await _segFile(s).open(mode: FileMode.append);
        await f.flush();
        await f.close();
      }
      if (_closed || _broken) return;
      await _segFile(oldest).delete();
      _segBytes.remove(oldest);
      _segLive.remove(oldest);
    } catch (e) {
      // Left for the next look: a delete that failed leaves a segment read again, which is harmless.
    } finally {
      _compacting = false;
    }
    if (!_closed) _maybeCompact();
  }

  /// Writes what waits, makes sure of it on disk, and closes. [since] is when the hub started, said where nothing it
  /// held lived in memory alone: read by the next [load] ([cleanSince]), so a clean restart says it kept everything.
  void close({int? since}) {
    if (_closed || !_loaded) return;
    flushNow();
    _closed = true;
    try {
      _raf?.flushSync();
      _raf?.closeSync();
    } catch (_) {}
    _raf = null;
    if (since != null && !_broken) {
      try {
        final tmp = File('${_cleanFile.path}.tmp');
        ownerOnly(tmp).writeAsStringSync(jsonEncode({'since': since}), flush: true);
        tmp.renameSync(_cleanFile.path);
      } catch (_) {}
    }
  }

  static final Uint32List _table = () {
    final t = Uint32List(256);
    for (var n = 0; n < 256; n++) {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
      }
      t[n] = c;
    }
    return t;
  }();

  /// CRC-32 (the one zip and PNG use) of [bytes].
  static int crc32(List<int> bytes) {
    var c = 0xFFFFFFFF;
    for (final b in bytes) {
      c = _table[(c ^ b) & 0xFF] ^ (c >> 8);
    }
    return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }
}

/// One thing the store keeps, as it is read back: a packet held for someone ([to]) or one a room keeps ([room]).
class StoredHeld {
  StoredHeld.mail(this.seq, this.at, String this.to, this.byDevice, this.frame, {int? length, int? first, this.from = 0})
      : room = null,
        hash = null,
        length = length ?? frame.length,
        first = first ?? (frame.isEmpty ? 0 : frame[0]);
  StoredHeld.kept(this.seq, this.at, String this.room, String this.hash, this.frame, {int? length, int? first})
      : to = null,
        from = 0,
        byDevice = null,
        length = length ?? frame.length,
        first = first ?? (frame.isEmpty ? 0 : frame[0]);

  /// How long its packet is, and the packet's first byte: said also where the packet itself was not read
  /// ([HeldStore.load] without `frames`, where [frame] is empty).
  final int length, first;

  /// For a held packet read without its bytes: the start of its sender's name as a number ([senderOf]); else 0.
  final int from;

  /// The first seven bytes of the sender's name in a packet to one person (`[1 or 8][from, 16 bytes]...`) as one
  /// number, or 0 for a packet too short to have one: enough to tell one sender's packets from another's.
  static int senderOf(List<int> frame, [int at = 0]) {
    if (frame.length < at + 17) return 0;
    var n = 0;
    for (var i = 1; i <= 7; i++) {
      n = (n << 8) | frame[at + i];
    }
    return n;
  }

  final int seq;
  final DateTime at;
  final String? to, byDevice, room, hash;
  final Uint8List frame;
  bool get isMail => to != null;

  StoredHeld withSeq(int n) => isMail ? StoredHeld.mail(n, at, to!, byDevice, frame) : StoredHeld.kept(n, at, room!, hash!, frame);
}
