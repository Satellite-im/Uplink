/// The one way a file is given to libmpv (Matt, 2026-12-12): looked into first (lib/files/media_inside.dart), and by a
/// player held to it. libmpv opens whatever a file leads to: a playlist's addresses, another file an MKV names, and the
/// subtitles and the cover that lie beside it, each of which may be a playlist too. Every player of media_kit's is made
/// and opened here, for a video, its preview, a voice message and a recording's voices alike
/// (test/media_inside_test.dart looks for one that isn't).
library;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart' as mk;

import '../voice/mpv_property.dart';
import 'media_inside.dart';

/// A player that reads files of this device alone, until [openHeld] gives it an address.
mk.Player heldPlayer({bool muted = false}) {
  mk.MediaKit.ensureInitialized();
  return mk.Player(configuration: mk.PlayerConfiguration(muted: muted, protocolWhitelist: const ['file']));
}

/// Opens [path], a file or an http address of the app's own (lib/files/file_stream.dart), in [player], held to it.
/// Throws [NotPlayable] where it is no video or sound inside, and the player is never given it.
Future<void> openHeld(mk.Player player, String path, {bool play = true}) async {
  final inside = await playableAt(path);
  for (final MapEntry(:key, :value) in heldTo(path, inside).entries) {
    await setMpvProperty(player, key, value);
  }
  await player.open(mk.Media(_address(path) ? path : Uri.file(path).toString()), play: play);
}

bool _address(String path) => path.startsWith('http://') || path.startsWith('https://');

/// The kinds FFmpeg may take a file for, by its own names: containers and streams of pictures and sound, and the
/// subtitles that lie beside a video. None that is a list of other files (hls, dash, concat, sdp).
const _kinds = [
  'mov', 'mp4', 'matroska', 'webm', 'avi', 'flv', 'asf', 'mpeg', 'mpegts', 'mpegvideo', 'gif', //
  'ogg', 'wav', 'w64', 'aiff', 'caf', 'mp3', 'aac', 'flac', 'ac3', 'eac3', 'dts', 'amr', 'au', 'ape', 'wv', 'tta', //
  'srt', 'ass', 'webvtt', 'microdvd', 'subviewer', 'sami', 'sup', 'vobsub',
];

/// libmpv's settings for playing [path], which is [inside], and nothing else:
///
/// - FFmpeg reads only [_kinds], only from a file (or only over http, for an address), and never the other file an
///   MP4 may name;
/// - the file is read as what it is, by FFmpeg or by libmpv's own reader of MKV: never by its readers of playlists, of
///   cue sheets and of edit lists, which fetch what they name;
/// - an MKV doesn't bring in the others it names, and the subtitles beside a video are read by FFmpeg, as above;
/// - no cover is looked for beside a sound.
@visibleForTesting
Map<String, String> heldTo(String path, MediaInside inside) {
  final from = !_address(path) ? 'file' : (path.startsWith('https:') ? 'https,tls,tcp' : 'http,tcp');
  return {
    'demuxer-lavf-o': 'strict=experimental,enable_drefs=0,protocol_whitelist=[$from],format_whitelist=[${_kinds.join(',')}]',
    'demuxer': inside == MediaInside.matroska ? 'mkv' : 'lavf',
    'audio-demuxer': 'lavf',
    'sub-demuxer': 'lavf',
    'ordered-chapters': 'no',
    'cover-art-auto': 'no',
  };
}
