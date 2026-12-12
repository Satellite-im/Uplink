import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Small true files of each kind the player plays (test/fixtures/media, made with ffmpeg: a second of its test picture
/// and of a tone), and files that say they are one and lead somewhere else.
Uint8List mediaFixture(String name) => File('test/fixtures/media/$name').readAsBytesSync();

const trueMedia = ['true.mp4', 'true.mkv', 'true.webm', 'true.avi', 'true.mov', 'true.mp3', 'bare.mp3', 'true.opus', 'true.aac', 'true.m4a', 'true.ts', 'true.mpg', 'true.flv', 'true.wmv'];

/// A third of a second of DTS, a disc's sound: one frame of it over and over.
Uint8List dtsSound() => _join(List.filled(30, mediaFixture('frame.dts')));

Uint8List _bytes(String s) => Uint8List.fromList(utf8.encode(s));
/// [s] as some programs save words: two bytes a letter, the small one first or last, with the mark that says which.
Uint8List _wide(String s, {bool last = false, bool marked = true}) => Uint8List.fromList([
      for (final c in (marked ? '\ufeff$s' : s).codeUnits) ...last ? [c >> 8, c & 255] : [c & 255, c >> 8],
    ]);
Uint8List _join(List<List<int>> parts) => Uint8List.fromList([for (final p in parts) ...p]);
List<int> _four(int n) => [n >> 24 & 255, n >> 16 & 255, n >> 8 & 255, n & 255];

/// An MP4 box.
Uint8List mediaBox(String name, List<List<int>> inside) => _join([_four(8 + inside.fold(0, (n, p) => n + p.length)), name.codeUnits, ...inside]);

/// An MP3's tag of [length] bytes, before whatever follows.
Uint8List id3Tag([int length = 300]) => _join([
      'ID3'.codeUnits,
      [4, 0, 0, length >> 21 & 127, length >> 14 & 127, length >> 7 & 127, length & 127],
      Uint8List(length),
    ]);

String hlsList(String address) => '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:10\n#EXT-X-MEDIA-SEQUENCE:0\n#EXTINF:10.0,\n$address\n#EXT-X-ENDLIST\n';

/// A QuickTime film's choice of others, one at [address].
Uint8List _choice(String address) => mediaBox('rmra', [
      mediaBox('rmda', [
        mediaBox('rdrf', [_four(0), 'url '.codeUnits, _four(address.length + 1), address.codeUnits, [0]]),
      ]),
    ]);

/// [film], a true MP4, with [change] made to its header (what is in its moov box).
Uint8List _withHeader(Uint8List film, List<int> Function(Uint8List inside) change) {
  final at = latin1.decode(film).indexOf('moov') - 4;
  final end = at + ByteData.sublistView(film).getUint32(at);
  return _join([film.sublist(0, at), mediaBox('moov', [change(film.sublist(at + 8, end))]), film.sublist(end)]);
}

/// [inside], a film's header, where the first track is said to be at [address] instead of in the file itself.
List<int> _elsewhere(Uint8List inside, String address) {
  // The boxes round it, each as much longer as it is.
  List<int> go(Uint8List boxes, List<String> path) {
    final out = <int>[];
    var at = 0, done = false;
    while (at < boxes.length) {
      final length = ByteData.sublistView(boxes).getUint32(at), name = latin1.decode(boxes.sublist(at + 4, at + 8));
      if (!done && name == path.first) {
        done = true;
        out.addAll(path.length == 1
            ? mediaBox('dref', [_four(0), _four(1), mediaBox('url ', [_four(0), address.codeUnits, [0]])])
            : mediaBox(name, [go(boxes.sublist(at + 8, at + length), path.sublist(1))]));
      } else {
        out.addAll(boxes.sublist(at, at + length));
      }
      at += length;
    }
    return out;
  }

  return go(inside, const ['trak', 'mdia', 'minf', 'dinf', 'dref']);
}

/// A film that is nothing but a choice of others, one at [address], with [before] in front of it.
Uint8List choiceAfter(List<List<int>> before, String address) => _join([...before, mediaBox('ftyp', ['qt  '.codeUnits, _four(0), 'qt  '.codeUnits]), mediaBox('moov', [_choice(address)])]);

/// Files whose whole is a way to another: what each is named, and its bytes with the address [at] gives its name.
Map<String, Uint8List> leadingElsewhere(String Function(String name) at) {
  final film = mediaFixture('true.mp4');
  return {
    'hls.mp4': _bytes(hlsList(at('hls'))),
    'marked-hls.mp4': _join([[0xef, 0xbb, 0xbf], _bytes(hlsList(at('marked')))]),
    'tagged-hls.mp3': _join([id3Tag(), _bytes(hlsList(at('tagged')))]),
    'padded-hls.mp3': _join([id3Tag(90000), Uint8List(9000), _bytes(hlsList(at('padded')))]),
    'twice-tagged.mp3': _join([id3Tag(20), id3Tag(20), _bytes(hlsList(at('twice')))]),
    'm3u.mp4': _bytes('#EXTM3U\n#EXTINF:10,\n${at('m3u')}\n'),
    'address.mp4': _bytes('${at('address')}\n'),
    // Saved with two bytes a letter, whose mark is also how a frame of sound may begin.
    'wide-hls.mp4': _wide(hlsList(at('wide-hls'))),
    'wide-m3u.mp4': _wide('#EXTM3U\n#EXTINF:10,\u65e5\u672c\n${at('wide-m3u')}\n'),
    'wide-pls.mp4': _wide('[playlist]\r\nNumberOfEntries=1\r\nFile1=${at('wide-pls')}\r\n'),
    'wide-edits.mp4': _wide('# mpv EDL v0\n${at('wide-edits')}\n'),
    'wide-last.mp4': _wide(hlsList(at('wide-last')), last: true),
    'wide-unmarked.mp4': _wide(hlsList(at('wide-unmarked')), marked: false),
    'tagged-wide.mp3': _join([id3Tag(), _wide(hlsList(at('tagged-wide')))]),
    // With what words never have in it, further on; and two frames of sound. libmpv follows neither, but another app
    // might, so they are told from a file of an unknown kind.
    'm3u-and-noughts.mp4': _join([_bytes('#EXTM3U\n#'), Uint8List(8), _bytes('\n${at('noughts')}\n')]),
    'm3u-and-sound.mp4': _join([_bytes('\v\n#EXTM3U\n#'), mediaFixture('bare.mp3').where((b) => b != 10).toList(), _bytes('\n${at('sound')}\n')]),
    'pls.mp4': _bytes('[playlist]\nNumberOfEntries=1\nFile1=${at('pls')}\n'),
    'reference.wmv': _bytes('[Reference]\nRef1=${at('reference')}\n'),
    'shortcut.mp4': _bytes('[InternetShortcut]\nURL=${at('shortcut')}\n'),
    'edits.mp4': _bytes('# mpv EDL v0\n${at('edits')}\n'),
    'sheet.mp3': _bytes('FILE "${at('sheet')}" MP3\n  TRACK 01 AUDIO\n    INDEX 01 00:00:00\n'),
    'joined.mp4': _bytes('ffconcat version 1.0\nfile ${at('joined')}\n'),
    'dash.mp4': _bytes('<?xml version="1.0"?><MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static" mediaPresentationDuration="PT10S" profiles="urn:mpeg:dash:profile:isoff-on-demand:2011">'
        '<Period><AdaptationSet mimeType="video/mp4"><Representation id="1" bandwidth="1" codecs="avc1"><BaseURL>${at('dash')}</BaseURL></Representation></AdaptationSet></Period></MPD>'),
    'session.mp4': _bytes('v=0\no=- 0 0 IN IP4 127.0.0.1\ns=x\nc=IN IP4 127.0.0.1\nt=0 0\nm=video 5004 RTP/AVP 96\na=rtpmap:96 H264/90000\n'),
    'choice.mov': choiceAfter(const [], at('choice')),
    // Behind a box of any name, which Apple's player looks past: one with a song in it, and two as long as an MPEG
    // stream's first mark reads (the bridges' session, 2026-12-12).
    'choice-after-song.mov': choiceAfter([mediaBox('junk', [mediaFixture('bare.mp3')])], at('after-song')),
    'choice-after-disc.mov': choiceAfter([mediaBox('junk', [Uint8List(0x1ba - 8)])], at('after-disc')),
    'choice-after-stream.mov': choiceAfter([mediaBox('PICT', [Uint8List(0x1b3 - 8)])], at('after-stream')),
    'choice-in-film.mp4': _withHeader(film, (inside) => [..._choice(at('in-film')), ...inside]),
    'other-file.mp4': _withHeader(film, (inside) => _elsewhere(inside, at('other-file'))),
    'packed-header.mov': _join([mediaBox('ftyp', ['qt  '.codeUnits, _four(0)]), mediaBox('moov', [mediaBox('cmov', [mediaBox('dcom', ['zlib'.codeUnits])])])]),
  };
}

/// True files with one beside them that leads elsewhere, the true one first: a player looks for subtitles and a cover.
Map<String, Map<String, Uint8List>> leadingBeside(String Function(String name) at) {
  final film = mediaFixture('true.mp4'), song = mediaFixture('true.mp3');
  return {
    'subtitles, a playlist': {'a.mp4': film, 'a.srt': _bytes(hlsList(at('sub-hls')))},
    'subtitles, an edit list': {'b.mp4': film, 'b.en.srt': _bytes('# mpv EDL v0\n${at('sub-edits')}\n')},
    'a cover, a playlist': {'c.mp3': song, 'cover.jpg': _bytes(hlsList(at('cover-hls')))},
    'a cover by its name': {'d.mp3': song, 'd.jpg': _bytes('# mpv EDL v0\n${at('cover-edits')}\n')},
  };
}
