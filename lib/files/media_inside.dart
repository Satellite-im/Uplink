/// What a file said to be a video or a sound really is, read from the file itself before any player is given it
/// (Matt, 2026-12-12). The sender writes the name and the type, and players go by neither: each looks at the contents,
/// and a list of addresses named "holiday.mp4" was taken for a playlist and every address in it asked for, which told
/// the sender where the reader is, and could reach what is on the reader's own network. So only a true container of
/// pictures or sound goes on ([MediaInside.playable]); lib/files/held_player.dart holds the player itself as well.
library;

import 'dart:io';
import 'dart:typed_data';

import 'file_sink.dart' show HeldFiles;

/// What [mediaInside] found.
enum MediaInside {
  /// MKV and WebM, which libmpv has a reader of its own for.
  matroska,

  /// Any other container or plain stream of pictures or sound.
  media,

  /// Nothing known here: not played, though another app may know it.
  unknown,

  /// Words (a playlist, a list of addresses), or a film's header that says its pictures are in another file or at an
  /// address. Not played, and not offered to another app, which might go and fetch them.
  elsewhere;

  bool get playable => this == matroska || this == media;
}

/// A file no player was given, for what is inside it.
class NotPlayable implements Exception {
  const NotPlayable(this.inside);
  final MediaInside inside;

  /// What it says of one that is [MediaInside.elsewhere]: a screen goes by it (lib/ui/video_screen.dart).
  static const leads = 'it leads to other files or addresses';

  @override
  String toString() => inside == MediaInside.elsewhere ? leads : 'nothing known is inside it';
}

/// Reads [length] bytes of a file from [from]: fewer at its end, none past it.
typedef BytesAt = Future<List<int>> Function(int from, int length);

/// Goes on where the file at [path] ([mediaAt]) is a video or a sound inside, and says which; throws [NotPlayable]
/// where it isn't.
Future<MediaInside> playableAt(String path) async {
  final inside = await mediaAt(path);
  return inside.playable ? inside : throw NotPlayable(inside);
}

/// What the file at [path] is inside: a file on this device, one held in a browser's tab (`blob:`), or an http address
/// that answers for a part of a file, as the app's own does (lib/files/file_stream.dart). Throws where it can't be read.
Future<MediaInside> mediaAt(String path) async {
  if (path.startsWith('blob:')) {
    return mediaInside((from, length) async => await HeldFiles.part(path, from, length) ?? const <int>[]);
  }
  if (path.startsWith('http://') || path.startsWith('https://')) {
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    try {
      return await mediaInside((from, length) => _partOf(client, Uri.parse(path), from, length));
    } finally {
      client.close(force: true);
    }
  }
  // Read at once, as lib/files/received_file.dart reads one's beginning: a few pieces of a file on this device.
  final file = File(path).openSync();
  try {
    return await mediaInside((from, length) async => (file..setPositionSync(from)).readSync(length));
  } finally {
    file.closeSync();
  }
}

/// [mediaAt], for a file whose bytes are here already.
Future<MediaInside> mediaInBytes(Uint8List bytes) =>
    mediaInside((from, length) async => from >= bytes.length ? const <int>[] : Uint8List.sublistView(bytes, from, from + length > bytes.length ? bytes.length : from + length));

/// A part of what is at [address], asked for as a player asks. One that gives the whole instead of the part has only
/// its beginning read.
Future<List<int>> _partOf(HttpClient client, Uri address, int from, int length) async {
  final ask = await client.getUrl(address);
  ask.followRedirects = false;
  ask.headers.set(HttpHeaders.rangeHeader, 'bytes=$from-${from + length - 1}');
  final answer = await ask.close();
  final whole = answer.statusCode == HttpStatus.ok;
  if (answer.statusCode == HttpStatus.requestedRangeNotSatisfiable || (whole && from > 0)) return const [];
  if (!whole && answer.statusCode != HttpStatus.partialContent) throw HttpException('answered ${answer.statusCode}');
  final got = BytesBuilder(copy: false);
  await for (final piece in answer) {
    got.add(piece);
    if (got.length >= length) break;
  }
  final bytes = got.takeBytes();
  return bytes.length > length ? Uint8List.sublistView(bytes, 0, length) : bytes;
}

/// What the file [read] reads is inside.
Future<MediaInside> mediaInside(BytesAt read) async {
  final file = _Pieces(read);
  var at = 0;
  var head = await file.read(0, _look);
  var sound = false;
  // A sound's tag (its title, its cover) comes before the sound, and players look past it: so is it looked past here,
  // or a playlist with a tag before it would be taken for a song.
  for (var tags = 0; tags < 8; tags++) {
    final tag = _tagLength(head);
    if (tag == 0) break;
    sound = true;
    at += tag;
    head = await file.read(at, _look);
  }
  // The room some programs leave after it, or before a sound with no tag.
  if (head.length > 16 && head.take(16).every((b) => b == 0)) sound = true;
  if (sound) {
    for (var more = 0; more < 64 && head.isNotEmpty && head.every((b) => b == 0); more++) {
      at += head.length;
      head = await file.read(at, _look);
    }
    final room = head.indexWhere((b) => b != 0);
    if (room > 0) head = await file.read(at + room, _look);
  }
  if (head.isEmpty) return MediaInside.unknown;
  if (_list(head)) return MediaInside.elsewhere;
  // Before any other kind, and whatever the file begins with: a film's first box may have any name, and a length or
  // an inside that reads as another kind's beginning, a song's tag among them. Apple's player looks past it to the
  // header.
  final film = await _filmInside(file);
  if (film != null) return film;
  if (!sound && _film(head)) return MediaInside.unknown;
  if (_at(head, 0, const [0x1a, 0x45, 0xdf, 0xa3])) return MediaInside.matroska;
  return _known(head) || _soundWithin(head) ? MediaInside.media : MediaInside.unknown;
}

/// How much of the beginning is looked at: past where the third packet of an MPEG stream starts, and the first whole
/// frames of an MP3.
const _look = 4096;

bool _at(List<int> head, int from, List<int> these) {
  if (head.length < from + these.length) return false;
  for (var i = 0; i < these.length; i++) {
    if (head[from + i] != these[i]) return false;
  }
  return true;
}

bool _says(List<int> head, int from, String word) => _at(head, from, word.codeUnits);

int _u32(List<int> b, int i) => b[i] * 0x1000000 + (b[i + 1] << 16 | b[i + 2] << 8 | b[i + 3]);

bool _word(int b) => b >= 32 ? b != 127 : b >= 9 && b <= 13;

/// Whether [head] is words, or begins with a line of them as every list does: the rest may have anything in it, put
/// there so that it isn't taken for one. No container is, however short: each has a length or a mark in it that no words
/// have.
bool _list(List<int> head) {
  final text = _letters(head);
  if (text.take(512).every(_word)) return true;
  // Known by its name: a GIF's size, an AMR's mark and the length of a long film can read as words.
  if (_container(head) || _film(head)) return false;
  final line = text.skipWhile((b) => b >= 9 && b <= 13 || b == 32).take(512).takeWhile((b) => b != 10 && b != 13).toList();
  // Seven, as in "#EXTM3U", and only plain ones: a sound cut from a longer one begins with anything.
  return line.length >= 7 && line.every((b) => _word(b) && b < 127);
}

/// [head] a letter at a time: past the mark some programs begin words with, and as one letter where each is written with
/// two bytes (UTF-16), any but a plain one as 0. That mark (FF FE) is how a frame of sound may begin too.
List<int> _letters(List<int> head) {
  if (_at(head, 0, const [0xef, 0xbb, 0xbf])) return head.sublist(3);
  final low = _at(head, 0, const [0xff, 0xfe]), high = _at(head, 0, const [0xfe, 0xff]);
  final from = low || high ? 2 : 0;
  bool noughts(int side) => head.length >= from + 14 && [0, 2, 4, 6, 8, 10, 12].every((i) => head[from + i + side] == 0 && head[from + i + 1 - side] != 0);
  final int side;
  if (low || (!high && noughts(1))) {
    side = 1;
  } else if (high || noughts(0)) {
    side = 0;
  } else {
    return head;
  }
  return [for (var i = from; i + 1 < head.length; i += 2) head[i + side] == 0 ? head[i + 1 - side] : 0];
}

/// How long the ID3 tag [head] begins with is, its own ten bytes and its footer with it; 0 where there is none.
int _tagLength(List<int> head) {
  if (head.length < 10 || !_says(head, 0, 'ID3') || head[3] == 0xff || head[4] == 0xff || head.skip(6).take(4).any((b) => b > 127)) return 0;
  return 10 + (head[6] << 21 | head[7] << 14 | head[8] << 7 | head[9]) + (head[5] & 0x10 != 0 ? 10 : 0);
}

/// Whether [head] begins a container or a stream this app plays, MP4's family and Matroska's aside.
bool _known(List<int> head) => _container(head) || _soundFrame(head, 0) > 0;

/// [_known], of those with a name or a mark of their own.
bool _container(List<int> head) {
  // WAV and AVI, and their long forms.
  if (['RIFF', 'RF64', 'RIFX'].any((w) => _says(head, 0, w)) && (_says(head, 8, 'WAVE') || _says(head, 8, 'AVI '))) return true;
  if (_at(head, 0, const [0x72, 0x69, 0x66, 0x66, 0x2e, 0x91, 0xcf, 0x11])) return true;
  if (_says(head, 0, 'FORM') && (_says(head, 8, 'AIFF') || _says(head, 8, 'AIFC'))) return true;
  // Ogg (Vorbis, Opus, Theora), FLAC, Apple's CAF, Sun's au, Monkey's Audio, WavPack, True Audio, a phone's AMR.
  if (const ['OggS', 'fLaC', 'caff', '.snd', 'MAC ', 'wvpk', 'TTA1', '#!AMR\n', '#!AMR-WB\n'].any((w) => _says(head, 0, w))) return true;
  // Windows Media; Flash; Dolby's.
  if (_at(head, 0, const [0x30, 0x26, 0xb2, 0x75, 0x8e, 0x66, 0xcf, 0x11]) || _at(head, 0, const [0x46, 0x4c, 0x56, 1]) || _at(head, 0, const [0x0b, 0x77])) return true;
  // DTS, in each of the four orders it is written in.
  if (const [[0x7f, 0xfe, 0x80, 1], [0xfe, 0x7f, 1, 0x80], [0x1f, 0xff, 0xe8, 0], [0xff, 0x1f, 0, 0xe8]].any((mark) => _at(head, 0, mark))) return true;
  // MPEG: a disc's, a picture stream alone, and a broadcast's, whose packets each begin with a G (a camera's four bytes
  // further on).
  if (_at(head, 0, const [0, 0, 1, 0xba]) || _at(head, 0, const [0, 0, 1, 0xb3])) return true;
  for (final (first, step) in const [(0, 188), (4, 192)]) {
    if (head.length > first + 2 * step && [0, 1, 2].every((n) => head[first + n * step] == 0x47)) return true;
  }
  // A GIF, which some networks send as a video.
  return _says(head, 0, 'GIF8');
}

/// The length of the MP3 or AAC frame that begins at [i] of [head], or 0 where none does.
int _soundFrame(List<int> head, int i) {
  if (i + 6 > head.length || head[i] != 0xff || head[i + 1] & 0xe0 != 0xe0) return 0;
  final second = head[i + 1], third = head[i + 2];
  // AAC's own frames (ADTS): their length is written in them.
  if (second & 0xf6 == 0xf0) {
    final length = (head[i + 3] & 3) << 11 | head[i + 4] << 3 | head[i + 5] >> 5;
    return (third >> 2) & 15 < 13 && length > 7 ? length : 0;
  }
  // An MP3's: worked out from how many bits a second and samples a second it says it has.
  final version = (second >> 3) & 3, layer = 4 - ((second >> 1) & 3), rate = third >> 4, hertz = (third >> 2) & 3;
  if (version == 1 || layer == 4 || rate == 0 || rate == 15 || hertz == 3) return 0;
  const kbits = {
    (1, 1): [0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448],
    (1, 2): [0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384],
    (1, 3): [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
    (2, 1): [0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256],
    (2, 2): [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
    (2, 3): [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
  };
  final one = version == 3;
  final bits = 1000 * kbits[(one ? 1 : 2, layer)]![rate];
  final samples = const [44100, 48000, 32000][hertz] ~/ (one ? 1 : (version == 2 ? 2 : 4));
  final pad = (third >> 1) & 1;
  if (layer == 1) return (12 * bits ~/ samples + pad) * 4;
  return (layer == 3 && !one ? 72 : 144) * bits ~/ samples + pad;
}

/// Whether a sound's frames begin a little way in, as they do in one cut from a longer one: a frame, and another right
/// where it ends.
bool _soundWithin(List<int> head) {
  for (var i = 0; i < head.length; i++) {
    final length = _soundFrame(head, i);
    if (length > 0 && _soundFrame(head, i + length) > 0) return true;
  }
  return false;
}

/// Whether [head] begins an MP4, a MOV or one of their family: a box, its length and then its name.
bool _film(List<int> head) {
  if (head.length < 8) return false;
  final length = _u32(head, 0);
  if (length != 0 && length != 1 && length < 8) return false;
  return const ['ftyp', 'moov', 'mdat', 'wide', 'free', 'skip', 'pnot', 'styp', 'uuid'].any((name) => _says(head, 4, name));
}

/// An MP4's or a MOV's header, read as far as where it says its pictures and sound are. QuickTime's may say they are in
/// another file or at an address (a "reference movie"), and an iPhone's player asks for that address where the file is
/// played as it comes down. Null where there is none. One with more boxes than are looked at isn't played, nor one with a
/// box whose length can't be: what is behind it isn't known.
Future<MediaInside?> _filmInside(_Pieces file) async {
  var at = 0;
  for (var boxes = 0; boxes < 64; boxes++) {
    final box = await _Box.at(file, at, null);
    if (box == null) return null;
    if (box == _Box.senseless) break;
    // Players go by the first.
    if (box.name == 'moov') return await _wrongIn(file, box, _Count(2000)) ?? MediaInside.media;
    final end = box.end;
    if (end == null) return null;
    at = end;
  }
  return MediaInside.unknown;
}

/// Why [box], a film's header or a part of one, can't be gone by: something in it names another file, or it can't be
/// read to its end, so that it might. Null where neither is so. [left] is how many boxes may still be looked into: a
/// header that is nothing but boxes is taken for one that names another.
Future<MediaInside?> _wrongIn(_Pieces file, _Box box, _Count left) async {
  var at = box.inside;
  while (true) {
    final b = await _Box.at(file, at, box.end);
    if (b == null) return null;
    if (b == _Box.senseless) return MediaInside.unknown;
    if (--left.n < 0) return MediaInside.elsewhere;
    switch (b.name) {
      // A list of other films to choose from; and a header packed small, which can't be looked into as it stands (made
      // only by programs of the nineties).
      case 'rmra' || 'cmov':
        return MediaInside.elsewhere;
      case 'trak' || 'mdia' || 'minf' || 'dinf':
        final wrong = await _wrongIn(file, b, left);
        if (wrong != null) return wrong;
      case 'dref':
        final wrong = await _wrongIn(file, _Box(_places, b.inside + 8, b.end), left);
        if (wrong != null) return wrong;
      // Where a track's data is: in this file, where the last of its marks says so, or where the rest of it says.
      case 'url ' || 'urn ' || 'alis' || 'rsrc' when box.name == _places:
        final end = b.end;
        final said = await file.read(b.inside, end == null ? 68 : (end - b.inside).clamp(0, 68));
        if (said.length > 4 && said[3] & 1 == 0 && said.skip(4).any((c) => c != 0)) return MediaInside.elsewhere;
    }
    final end = b.end;
    if (end == null) return null;
    at = end;
  }
}

const _places = 'where a track is';

class _Count {
  _Count(this.n);
  int n;
}

/// One box of an MP4: its name, where what is in it begins, and where it ends (null: where the file does).
class _Box {
  const _Box(this.name, this.inside, this.end);
  final String name;
  final int inside;
  final int? end;

  /// One whose length can't be: what comes after it can't be found, though some player may find it.
  static const senseless = _Box('', 0, 0);

  /// The box at [at], in one that ends at [within]; null where there is none.
  static Future<_Box?> at(_Pieces file, int at, int? within) async {
    if (within != null && at + 8 > within) return null;
    final b = await file.read(at, 16);
    if (b.length < 8) return null;
    var length = _u32(b, 0), head = 8;
    if (length == 1) {
      // A long length, in the eight bytes after the name; none longer than any file is.
      if (b.length < 16 || b[8] != 0 || b[9] != 0) return senseless;
      length = _u32(b, 8) * 0x100000000 + _u32(b, 12);
      head = 16;
    }
    if (length != 0 && length < head) return senseless;
    final end = length == 0 || (within != null && at + length > within) ? within : at + length;
    return _Box(String.fromCharCodes(b, 4, 8), at + head, end);
  }
}

/// A file read a piece at a time, the last few kept, so a header looked at a few bytes at a time is not asked for so.
class _Pieces {
  _Pieces(this._read);
  final BytesAt _read;
  static const _size = 64 * 1024;
  final _kept = <int, List<int>>{};

  Future<List<int>> read(int from, int length) async {
    final out = BytesBuilder();
    while (out.length < length) {
      final at = from + out.length, n = at ~/ _size, skip = at % _size;
      final piece = _kept.remove(n) ?? await _read(n * _size, _size);
      _kept[n] = piece;
      if (_kept.length > 8) _kept.remove(_kept.keys.first);
      if (skip >= piece.length) break;
      final end = skip + length - out.length;
      out.add(piece.sublist(skip, end > piece.length ? piece.length : end));
      if (piece.length < _size) break;
    }
    return out.takeBytes();
  }
}
