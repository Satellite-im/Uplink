import '../platform_info.dart';
import '../voice/spotify_app.dart' show MacSpotify, SpotifyChannel;
import '../voice/spotify_deck.dart' show SpotifyNow;
import 'game_sense.dart';

/// Which song this computer is playing (GMFB-124, tintin, Windows 0.13.7: "For spotify, deezer, ... add widget (if
/// user enables it) display playing, song name, artist, 00:00 ------- 02:46 (time and progress bar)"; Matt: beside
/// your name, like games). The Music activity plugin's eyes (lib/plugins/music_activity.dart), read by GamePresence
/// (lib/games/game_activity.dart) where no game is found.
///
/// - **Windows**: Windows' own media controls, every player's that says what it plays (windows/runner/spotify.cpp's
///   `players`; its `now` is Spotify's alone, for Spotify in a call), and the first music player's that is playing
///   ([isMusicApp]): Spotify, Deezer, Apple Music, TIDAL, Amazon Music and the like. Never a browser's or a video
///   player's: a page or a film is not music anyone chose to show.
/// - **A Mac**: the Spotify app, by AppleScript (macos/Runner/Spotify.swift), only where it is open; it is never opened.
///   macOS asks once whether Uplink may.
///
/// Nothing is sent from here, and nothing is pressed. A song paused or an advertisement is no song.
class MusicSense {
  MusicSense({this.mac, this.sessions});

  /// A Mac's Spotify as it says what it plays, and Windows' players: the app's own where null; a test gives its own.
  final Future<SpotifyNow> Function()? mac;
  final Future<List<Object?>> Function()? sessions;

  /// Whether this device can look at all: where it can look for a game.
  static bool get supported => GameSense.supported;

  /// What is playing now, or null.
  Future<SpotifyNow?> now() async {
    try {
      if (mac != null || (sessions == null && PlatformInfo.isMacOS)) {
        return songOf(await (mac ?? MacSpotify.instance.now)());
      }
      final list = await (sessions ?? () async => await SpotifyChannel.ask<List<Object?>>('players') ?? const [])();
      return fromSessions(list);
    } catch (_) {
      // Spotify closed, the system refusing, an older Windows: nothing playing.
      return null;
    }
  }

  /// [n] where it is a song playing: not paused, not an advertisement, with a title.
  static SpotifyNow? songOf(SpotifyNow n) => n.playing && n.title.isNotEmpty && !n.ad ? n : null;

  /// The first music player's song among Windows' media sessions ([list], as spotify.cpp's `players` says them).
  static SpotifyNow? fromSessions(List<Object?> list) {
    for (final s in list) {
      if (s is! Map || !isMusicApp(s['app'])) continue;
      final song = songOf(SpotifyNow.from({...s, 'id': null, 'art': null}));
      if (song != null) return song;
    }
    return null;
  }

  /// Parts of a Windows app's id, lower case, that are a music player's: its program's file, or its Store package's.
  static const _players = ['spotify', 'deezer', 'applemusic', 'tidal', 'amazon music', 'amazonmusic', 'zunemusic', 'foobar2000', 'musicbee', 'aimp', 'winamp', 'itunes', 'cider', 'qobuz', 'soundcloud', 'pandora', 'youtubemusic', 'youtube music'];

  /// Whether [id], a media session's app (its program's file or its Store package and app), is a music player's.
  static bool isMusicApp(Object? id) {
    if (id is! String || id.isEmpty || id.length > 200) return false;
    final s = id.toLowerCase();
    return _players.any(s.contains);
  }
}
