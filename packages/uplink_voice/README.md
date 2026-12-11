# uplink_voice

The voice and video engine of [Uplink](https://uplinkmessenger.com): its calls' WebRTC, the microphone's own
processing, a shared screen's sound, and what a call's recording is made of. Split out of the app on 2026-12-10, as its
book's first chapter says it was designed to be.

| File | What it is |
|---|---|
| `media.dart` | What a call's media is to the call that uses it: the connection to each other person (`VoicePeer`), the microphone, camera and screen (`VoiceMedia`, `ScreenMedia`, `CameraMedia`), a share's sound (`ShareSoundSource`), how each sound and picture arrives (`SoundMedia`, `PictureMedia`); `highestOpus` (Opus at 48 kHz, stereo, 510 kb/s, constant rate) and `videoFor` (each copy of the picture by how many are in the call) |
| `rtc.dart` | `RtcMedia`: the microphone, the camera, the screen and a WebRTC connection to each other person, through the relay's TURN server first and directly after; how loud each voice is, read only while the app can be seen (`CallSeen`, handed over by the app) |
| `voice_settings.dart` | `VoiceSettings`: devices, volumes, Opus's rate and stereo, Music mode, noise suppression (`NoiseMode`: WebRTC's, RNNoise, DeepFilterNet), the picture's quality; read from the app's choices through `VoiceChoices` |
| `voice_fx.dart` | `VoiceFx`: the native microphone processing inside WebRTC's capture (gain, RNNoise, DeepFilterNet, voice effects, the live changer's keep-and-feed, voice levels), on `ghost/voicefx` |
| `ducking.dart` | Whether other sounds are turned down in a call: a Mac's voice processing, Windows' Communications setting, on `ghost/ducking` |
| `call_sound.dart` | Where the app plays a call itself (a browser), what plays each voice; nothing on a phone or a computer, where WebRTC plays it |
| `share_sound.dart` | The sound of a shared screen: a PC's track from flutter_webrtc (`TrackShareSound`), a Mac's Core Audio tap (`MacShareSound`, on `ghost/screen_sound`), sent to each viewer who asks on a connection of its own |
| `leveler.dart` | `LevelerCore`: the auto leveler's arithmetic, each voice brought towards one loudness from the levels WebRTC reads |
| `phrase_cutter.dart` | `PhraseCutter`: the microphone's sound cut into phrases at the pauses, for a voice changed a phrase at a time |
| `recording.dart` | A call's recording: `Recording` (one kept on the device), `RecordingMeter` (each voice's waveform and level as it is written), `RecordingMix` (faders, mutes, solos and every move made to them), `RecordingDesk`, and `mixPcm` |
| `recording_video.dart` | A recording's picture: who is drawn (`RecordedMember`'s yes to voice and video), where (`VideoLayout`), and the plate of tiles and names the native half draws over |
| `mp4_names.dart`, `mp4_merge.dart` | Naming an MP4's tracks, and putting voices and video into one MP4 where the platform can't (Windows) |
| `flac.dart` | Reading a circle's music packed without loss (native/voicefx/music_pack.c): one FLAC frame of 48 kHz stereo, and only that, anything else refused |

What is the app's stays there: the call itself (who is in it, what is said in its room, recordings asked for and agreed
to), the recorder that taps a call, captions and transcripts, the plugins, the voice changer's ElevenLabs side, and
Spotify. The native halves (Kotlin, Swift, C++ and native/voicefx) are the app's too, reached over the channels named
above. A package can't ask the app, so the two things this one needs of it are handed in: `VoiceChoices` (the app's
choices) and `CallSeen` (whether the app can be seen).

```
flutter pub get
flutter test
```

The tests: the level meter's partner never switching the microphone off, and a muted microphone let go of on a Mac
so a Bluetooth headset leaves call mode (stand-ins for flutter_webrtc's channel), and MP4s merged and named (with
ffmpeg, where it is installed). The rest of the engine is tested in the app, against its calls.

How calls, the relay's TURN server and recordings fit together is in
[Uplink: Under the Hood](https://uplinkmessenger.com/docs/under_the_hood/).

MIT licence.
