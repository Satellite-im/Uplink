import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/accent.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/games/game_activity.dart';
import 'package:ghost_messaging/games/game_sense.dart';
import 'package:ghost_messaging/games/music_sense.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/plugins/music_activity.dart';
import 'package:ghost_messaging/plugins/registry.dart';
import 'package:ghost_messaging/ui/activity_card.dart';
import 'package:ghost_messaging/voice/spotify_deck.dart';
import 'package:glacier/glacier.dart';

/// Music activity (GMFB-124, tintin: "For spotify, deezer, ... add widget (if user enables it) display playing, song
/// name, artist, 00:00 ------- 02:46 (time and progress bar)"): the song said on the Game activity's wire
/// (lib/games/game_activity.dart), which player's song is music (lib/games/music_sense.dart), the plugin
/// (lib/plugins/music_activity.dart), and the profile's card (lib/ui/activity_card.dart).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null));

  group('a song on the wire', () {
    test('its title, artist, length and where it is go and come back', () {
      final now = DateTime(2026, 12, 4, 12);
      final song = GameActivity.song('Bohemian Rhapsody', artist: 'Queen', length: const Duration(minutes: 5, seconds: 55), at: const Duration(minutes: 1), now: now);
      final back = GameActivity.fromJson(song.toJson())!;
      expect(back.music, isTrue);
      expect(back.name, 'Bohemian Rhapsody');
      expect(back.artist, 'Queen');
      expect(back.length, const Duration(minutes: 5, seconds: 55));
      expect(song.at(now), const Duration(minutes: 1));
      expect(song.at(now.add(const Duration(hours: 1))), song.length, reason: 'held to its length');
      expect(song.words(), 'Listening to Bohemian Rhapsody · Queen');
    });

    test('a game says nothing of music, and a nonsense length is none', () {
      expect(GameActivity('Hades', _epoch).toJson().keys, ['n', 's']);
      final silly = GameActivity.fromJson({'n': 'x', 's': DateTime.now().millisecondsSinceEpoch, 'k': 'm', 'l': 99999999999})!;
      expect(silly.length, Duration.zero);
      expect(GameActivity.fromJson({'n': 'x', 's': 1, 'a': 'Queen', 'l': 1000})!.artist, '', reason: 'a game has no artist');
    });

    test('the same song a moment later is the same song; another or a replay is not', () {
      final now = DateTime(2026, 12, 4, 12);
      final a = GameActivity.song('Song', artist: 'A', at: const Duration(seconds: 30), now: now);
      expect(GameActivity.song('Song', artist: 'A', at: const Duration(seconds: 60), now: now.add(const Duration(seconds: 31))).sameSong(a), isTrue);
      expect(GameActivity.song('Song', artist: 'A', now: now.add(const Duration(seconds: 31))).sameSong(a), isFalse, reason: 'begun again');
      expect(GameActivity.song('Other', artist: 'A', at: const Duration(seconds: 30), now: now).sameSong(a), isFalse);
    });
  });

  group('which player is music', () {
    test('music players by their program or Store package; never a browser or video player', () {
      for (final id in ['Spotify.exe', 'SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify', 'Deezer.exe', 'AppleInc.AppleMusicWin_nzyj5cx40ttqa!App', 'TIDAL.exe', 'foobar2000.exe', 'MusicBee.exe', 'Microsoft.ZuneMusic_8wekyb3d8bbwe!Microsoft.ZuneMusic']) {
        expect(MusicSense.isMusicApp(id), isTrue, reason: id);
      }
      for (final id in ['chrome.exe', 'msedge.exe', 'firefox.exe', 'vlc.exe', 'Microsoft.ZuneVideo_8wekyb3d8bbwe!Microsoft.ZuneVideo', '', null]) {
        expect(MusicSense.isMusicApp(id), isFalse, reason: '$id');
      }
    });

    test('the first music player playing, past a browser and a paused one', () {
      final song = MusicSense.fromSessions([
        {'app': 'chrome.exe', 'state': 'playing', 'name': 'A video', 'artist': 'Someone'},
        {'app': 'Spotify.exe', 'state': 'paused', 'name': 'Paused', 'artist': 'X'},
        {'app': 'Deezer.exe', 'state': 'playing', 'name': 'Get Lucky', 'artist': 'Daft Punk', 'length': 248000, 'position': 60000},
      ])!;
      expect(song.title, 'Get Lucky');
      expect(song.length, const Duration(seconds: 248));
      expect(MusicSense.fromSessions([
        {'app': 'Spotify.exe', 'state': 'playing', 'name': 'Advertisement', 'artist': ''},
      ]), isNull, reason: 'an advertisement is no song');
      expect(MusicSense.fromSessions(const []), isNull);
    });

    test('a Mac\'s Spotify: only a song playing', () async {
      expect((await MusicSense(mac: () async => const SpotifyNow(state: 'playing', title: 'Song', artist: 'A')).now())?.title, 'Song');
      expect(await MusicSense(mac: () async => const SpotifyNow(state: 'paused', title: 'Song')).now(), isNull);
      expect(await MusicSense(mac: () async => throw Exception('closed')).now(), isNull);
    });
  });

  group('the plugin', () {
    test('ships off, with a switch for friends and one for spaces', () {
      const plugin = MusicActivityPlugin();
      expect(shippedPlugins.whereType<MusicActivityPlugin>(), hasLength(1));
      expect(plugin.onByDefault, isFalse);
      expect([for (final s in plugin.settings) ?s.key], ['friends', 'spaces']);
    });

    test('tells the song where no game is found, only while added; a game outranks it', () async {
      final app = AppState();
      String? game;
      SpotifyNow playing = const SpotifyNow(state: 'playing', title: 'Get Lucky', artist: 'Daft Punk', length: Duration(seconds: 248), position: Duration(seconds: 60));
      final told = <String>[];
      final all = GameActivities();
      final presence = GamePresence(
        sense: GameSense(windows: true, runner: (_, _) async => game == null ? '' : 'C:\\Steam\\steamapps\\common\\$game\\game.exe\n'),
        music: MusicSense(sessions: () async => [
          {'app': 'Deezer.exe', 'state': playing.state, 'name': playing.title, 'artist': playing.artist, 'length': playing.length.inMilliseconds, 'position': playing.position.inMilliseconds},
        ]),
        activities: all,
        every: const Duration(days: 1),
        first: const Duration(days: 1),
        tell: (g, {required friends, required spaces}) => told.add('${g?.words()}|${friends ? 'f' : ''}${spaces ? 's' : ''}'),
      )..app = app;

      await presence.look();
      expect(told, isEmpty, reason: 'not added: nothing is said');

      app.set('plugin_musicactivity', 'on');
      await presence.look();
      expect(told, ['Listening to Get Lucky · Daft Punk|fs']);
      expect(all.mine!.music, isTrue);
      expect(all.mine!.length, const Duration(seconds: 248));
      final began = all.mine!.since;

      // Half a minute on, the same song: nothing new to say, and it goes on from when it began.
      playing = SpotifyNow(state: 'playing', title: playing.title, artist: playing.artist, length: playing.length, position: playing.position + const Duration(milliseconds: 200));
      await presence.look();
      expect(told, hasLength(1));
      expect(all.mine!.since, began);

      // A game is found, with Game activity on: the game is said instead.
      app.set('plugin_gameactivity', 'on');
      game = 'Hades';
      await presence.look();
      expect(told.last, 'Playing Hades|fs');
      game = null;
      await presence.look();
      expect(told.last, 'Listening to Get Lucky · Daft Punk|fs');

      // Paused: it stopped. Spaces switched off and it plays again: only friends.
      playing = const SpotifyNow(state: 'paused', title: 'Get Lucky', artist: 'Daft Punk');
      await presence.look();
      expect(told.last, 'null|fs');
      app.set('plugin_musicactivity_spaces', 'off');
      playing = const SpotifyNow(state: 'playing', title: 'Around the World', artist: 'Daft Punk', length: Duration(minutes: 7));
      await presence.look();
      expect(told.last, 'Listening to Around the World · Daft Punk|f');
      app.set('plugin_musicactivity', 'off');
      await presence.look();
      expect(told.last, 'null|f');
    });
  });

  testWidgets('the profile shows the song, its artist, and where it is in it', (tester) async {
    final accents = (await tester.runAsync(AccentSheets.load))!;
    final app = AppState()..setLook(Look.values.first);
    final now = DateTime(2026, 12, 4, 12);
    final song = GameActivity.song('Get Lucky', artist: 'Daft Punk', length: const Duration(minutes: 4, seconds: 8), at: const Duration(minutes: 1, seconds: 2), now: now);
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: GlacierTheme(sheet: accents.of(app), attrs: ghostAttrs(app, 'desktop'), child: Center(child: SizedBox(width: 320, child: ActivityCard(activity: song, clock: () => now)))),
    ));
    expect(find.byKey(const ValueKey('profile-song')), findsOneWidget);
    expect(find.text('Daft Punk'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('activity-at'))).data, '1:02');
    expect(tester.widget<Text>(find.byKey(const ValueKey('activity-length'))).data, '4:08');
    expect(tester.widget<FractionallySizedBox>(find.byKey(const ValueKey('activity-bar'))).widthFactor, closeTo(62 / 248, 0.001));

    // A game: no bar.
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: GlacierTheme(sheet: accents.of(app), attrs: ghostAttrs(app, 'desktop'), child: Center(child: SizedBox(width: 320, child: ActivityCard(activity: GameActivity('Hades', now), clock: () => now)))),
    ));
    expect(find.byKey(const ValueKey('profile-game')), findsOneWidget);
    expect(find.byKey(const ValueKey('activity-bar')), findsNothing);
    expect(find.text('Playing Hades'), findsOneWidget);
  });
}

final _epoch = DateTime.fromMillisecondsSinceEpoch(0);
