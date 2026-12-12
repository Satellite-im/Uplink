# Performance audit 2: the running Mac app (2026-12-11)

Matt, 2026-12-11: "performance test the actual flutter app itself to check for duplicate renders, memory leaks etc".
Nothing is fixed here: this is what was found, ranked, for him to choose from. The November audit is
`docs/performance-audit.md`.

## How it was measured

- **The app itself, driven and counted.** `integration_test/perf_app_test.dart` starts the Mac app as `main` does
  (branch `perf-audit`, cut from main `aa870b07`, debug build) on a relay run on this Mac, with a test account, and
  takes commands from a file (`tool/perf/drive.py`): tap, type, scroll, wait. For each step it counts every widget
  built and rebuilt, which rebuilds *began* a wave (dirty themselves: a `setState` or a listener) and which were only
  carried along, every repaint, anything built twice in one frame, frame times, the heap by class after a forced
  collection, the widget tree's size, and which tickers run.
- **Live traffic.** `test/perf_live/load_peer_test.dart` puts eight people in a circle on that relay with 300 to 600
  messages of history, and has them talk at four messages a second on request.
- **The leak detector over the widget tests.** `PERF_LEAKS=1` turns on Flutter's leak tracker for 2,273 tests of the
  271 widget test files (stopped there; `test/flutter_test_config.dart` holds the switch, on this branch only).
- **Matt's installed 0.13.61**, watched from outside only (`lsof`, `nettop`, `sample`, `ps`).
- **Small compiled programs** for one question each: `tool/perf/stalled_handshake_leak.dart`,
  `tool/perf/aside_socket_leak.dart`, `tool/perf/crypto_bench.dart`.

**What the numbers are worth.** Counts (rebuilds, leaks, connections) are exact. Times are from a debug build on a
Mac whose load stood between 35 and 80 on ten cores all day from other sessions' builds, so they rank things and do
no more; release times are several times lower and are still to be taken (see "Not done").

Two things said earlier in the day were wrong and are corrected here: "45 to 60 frames a second while idle" was the
test harness asking for frames, not the app; and "60 rebuilds a second in an open space" was a voice call the script
had joined by tapping Lounge.

## Ranked findings

### 1. The relay status check leaves connections open for good when a relay is slow to answer (proven)

**Fixed 2026-12-11** (Matt: "Fix 1 to 3"; `test/official_relays_io_test.dart`, on branch `perf-audit`): the check
speaks to each relay over a socket it holds itself (`askMeshDirect`, no `HttpClient`), so the TCP socket is closed
whatever became of the TLS over it; one isolate a round where there were twenty; and the relays are asked every two
minutes, every 20 seconds only while the web of relays is open (`OfficialRelays.closely`), and not while the window
is hidden. Through Tor or a hop it goes as before, by the tunnel's own client. In the app at rest: the pill
refreshed once in a minute and no connection to a relay was left open. Finished askings no longer leave their objects
in the heap: none more of `_HttpClient`, `_RawSecureSocket` or `_NativeSocket` alive after five minutes, where
each round left twenty of each. The same fault was
in every HTTPS request the app makes that times out mid-handshake (`Tunnel.connect`, `SecureSocket.startConnect`),
and in those through Tor, a hop or the VPN, whose cancelling did nothing at all: **fixed too** on branch `e2e-suite`
(`lib/net/tunnel/give_up.dart`, `test/tunnel_test.dart`), where giving up closes the connection however far it has
come. The app's own updates go by dart:io's plain client (`directClient`), a request now and then, and are as before.


`lib/net/official_relays.dart` asks all 20 relays how they stand every 20 seconds for as long as the title bar's relay
pill is shown, which is always. Each asking (`lib/net/official_relays_io.dart`, `_ask`) is a new isolate, a new
`HttpClient` with a five-second `connectionTimeout`, a new TLS connection and four requests: 60 isolates, 60 TLS
handshakes and 240 requests a minute, for ever.

Where the TLS handshake has not finished when the five seconds are up (a relay that is slow, a network that changed,
a laptop woken from sleep, or a Mac too busy to run the handshake), dart:io gives up on the connection **without
closing its socket**, and `client.close(force: true)` does not reach it. `tool/perf/stalled_handshake_leak.dart`
shows it against a local server that accepts and never answers: 20 askings, 20 sockets left open; 60 after three
rounds; none closed 30 seconds later, with or without garbage made, on an isolate of its own or on the main one.

Matt's installed app, an hour and a half after it started, held **176 connections to the relays** (about nine to
each) that never close. `nettop` shows what they are: 150 sent 517 bytes (a TLS hello), were sent about 3.9 KB (the
relay's certificate) and have carried nothing since; 22 more never sent a byte. The count went from 85 to 176 in ten
minutes while this Mac was at its busiest, then stood still. The checks that do finish open and close cleanly (8 to
19 connections every round, gone two seconds later).

Besides the sockets: in the test app each finished asking leaves its `_HttpClient`, `_RawSecureSocket`,
`_NativeSocket` and their buffers alive after a forced collection (held for a finaliser): 260 of each after five
minutes, 760 after thirteen, never seen to fall.

What would fix it: one long-lived client for the checks, on one helper isolate kept for the purpose (or the main
one, timing the answer's first byte as now); a timeout round the whole asking that destroys the socket itself; a
check far less often than every 20 seconds once the pill has its answer, and none while the window is hidden.

### 2. Every message that arrives rebuilds every screen that listens to voice (proven)

**Fixed 2026-12-12** (`test/perf_rooms_test.dart`). A room tells its words (messages, edits, deletions,
reactions, votes, files on their way) apart from the rest of it: `HangoutRoom.shape` is told of everything else, and
`Voice.people` of every room's. Anything not known to be only words still tells both, so a screen that follows the
shape can miss nothing but words. Each part of the window now listens to what it shows: the members' list, the
composer, the space's page and the shell to the shapes; a ring on the rail, the conversation list and the circle's
list to Voice, drawing again only where a count or a last line of theirs is another (`lib/ui/watched.dart`). In the
chat and in the circle's list a row is kept while what it draws is the same (`DrawnFor`). What arrives in the chat
on the screen is marked read at once, not a frame later, which had drawn all of it twice.

Widgets built again for each message, in a test of the app's own window (1400 by 900, three circles, twelve people
in the space, sixty messages held), the same test on the code before and after:

| | Before | After |
|---|---|---|
| In the space | 4,701 | 265 |
| On Home, the space not shown | 742 | 42 |

In the space the chat is 187 of those (the message, and the one before it, whose place in its run changes) and the
circle's list 76 (its space's row, for the last line); the rail, the members, the composer, the page and the shell
are none. On Home it is the circle's ring. Not measured again: the installed app's frame times with these in it. The
figures below and the first fix's are as they were measured then.

**Partly fixed 2026-12-11** (`test/space_history_test.dart`): `Voice.shape` says everything Voice says but a
room's own news and what is read, and what follows a call and reads nothing of a room listens there (the call's
cards, its floating picture and picture-in-picture, the island, the shell, the remote control and its timer, the
invite banner, the headset line): four of the thirteen places that began a rebuild at each message no longer do.
A space's history is made into JSON once for each save (`SpaceHistory.writeLater`), not once for each message.

**What it did not change is how much is rebuilt**, because the four were small. Measured again on a quieter Mac,
where each message has a frame to itself: about 1,250 widgets a message in the space and about 500 on Home, as
before. (The first figures after the fix, 18,660 on Home against 37,856, were the loaded Mac drawing two messages
in one frame, and are withdrawn.) What is rebuilt for each message in the space: the members' list 449 widgets,
the rail 390, the conversation list 227, the circle's list of spaces 174, the composer 156, the chat 74, the
space's page 53. On Home: the rail 372 and the conversation list 211. Each listens to the room or to Voice whole
because it shows something of a room (who is here, what is unread, the last line), and a room says "something
changed" without saying what. Cutting them needs `HangoutRoom` to tell its messages from its people and its
settings (`lib/voice/hangout.dart`, the E2E session's until its signatures work is merged), and then each of
those to listen to its own part and rebuild only the rows that changed. A debug frame with a message in it took
about 120 ms on the quieter Mac (p90); what it takes in a release build is still to be measured.

`lib/voice/channels.dart:1019`: `room.addListener(notifyListeners)`. Any change in any space's room (a message, a
reaction, typing) makes `Voice.instance` tell all its listeners, and thirteen parts of the window listen to it whole.

Eight people talking at four messages a second for 20 seconds:

| Where the app is | Rebuilds | For each message | Build time of a frame (debug) |
|---|---|---|---|
| In the space they talk in (380 messages held) | 52,686 | about 660 | median 286 ms, worst 982 ms |
| On Home, the space not shown | 37,856 | about 470 | under 2 ms |

In the space, each of these began a rebuild at every frame: `ConversationsScreen`, `CircleScreen`, `HangoutChat`,
`SpaceComposer`, `TypingLine`, `WindowTitle`, `CallPageMark`, `CircleMembersList`, `CircleInviteBanner`, `RingCard`,
`RemoteCallNote`, the profile panel's island and the rail's count. The app drew two frames a second and the main
isolate used half a core. On Home the conversation list, the rail and the same call cards are rebuilt for a message
in a space that is not on screen.

`HangoutRoom._add` (`lib/voice/hangout.dart:1144`) also does the whole history's work for each message: a search of
the held messages for each new one, a set of every id, a sort of the whole list, and `store.keepMessages`, which
turns every held message into JSON again (`lib/voice/channels.dart:1497`). At 380 held that is small; at the 5,000 a
room may keep it is thirteen times as much, for every message.

What would fix it: listeners take the part they show (the room's messages, its typing, the call's state) from a
notifier of that part alone, as the November audit did for settings; the list of messages rebuilds only the rows
that changed; the history is saved a moment after the last message, not at each.

### 3. In a call the window rebuilds 60 times a second, alone and silent (proven)

**Fixed 2026-12-11** (`test/perf_rebuilds_test.dart`): the beat (the island's bars, the banner's dot) runs only
while a voice in the call is above talking and settles 0.9 s after the last; the bars are painted from it
(`_CallBarsPainter`), not built. In Lounge alone, 20 seconds: no ticker running once connected, 239 frames where
there were 1,200, and 176 of those the connecting spinner's first three seconds. What a silent call still does:
its page rebuilds whole once a second for the clock (323 widgets).


In Lounge with nobody else, 20 seconds idle: 1,200 frames. What began them: `AnimatedBuilder` in the call island's
`GlacierFocusRing` (1,200, every frame), `VoiceRipples` (630, 30 a second), the call banner. One ticker runs
(`CallBanner`). The November audit stopped the banner's beat outside a call; inside one it and the island's ring
still run at the screen's rate whether or not anyone is speaking.

What would fix it: ripples and the ring move only while a voice is above the floor; the clock ticks once a second.

### 4. Matt's installed app used a quarter to a half of a core, and drew without stopping (seen, not explained)

Pid 75210, 0.13.61: 13.5 minutes of CPU in its first hour, 19 in the first hour and eighteen minutes, 25.5 by an
hour and twenty-eight (six minutes of CPU in the last ten). A four-second sample has the UI thread at work a third
of the time and the GPU queue busy throughout. What was on its screen is not known, so this could be finding 3 (a
call left open), finding 2 (the live suite's accounts talking in Break Uplink) or something not yet found. Its
footprint was about 700 MB. The test app shows none of it at rest (below), so the next step is to look at that
window when it happens.

**Very probably explained, and fixed on branch `island-plate-rest` 2026-12-12** (`test/ion_name_test.dart`,
`test/profile_island_test.dart`; Matt: "Still until you point at it"). 0.13.62 (pid 94550) used 81% of a core from
its start, 97% when looked at: the raster thread about 45%, the Dart thread 17%, the Metal queues 25%. A third of
the raster thread's samples are a picture of blurred paths made into an image on every frame
(`DlDeferredImageGPUImpeller::SnapshotDisplayList`), the rest the whole window drawn again; the sample of 0.13.61
above has the same third. Only the worn pieces do that: a nameplate, frame or name effect that moves redraws its
picture at every tick of `IonClock` (`lib/ui/fx_cache.dart`, `lib/ui/ion_name.dart`, 30 a second), and the clock
ran for as long as one was mounted, in front or not. The foot of the sidebar has shown the nameplate you wear on
every screen since 2026-12-09, so for an account whose plate moves it never stopped. Not proven to the widget: the
build's Dart frames have no names (no dSYM of it was kept) and the screen was not seen.

What changed: the clock runs only while the app is in front, and goes on from where it stopped; and the name at the
foot (the island's, and the bevelled look's panel's) stands still unless the pointer or the keyboard is on your face
and name. A phone has no pointer, so there it is still. In the test, pictures of the plate made a second: 0 at rest
and 0 behind another window, 30 pointed at, which is what it was at rest before. Plates in chats, on your card and
in profiles move as before, so a chat with a moving plate in view still draws 30 times a second while Uplink is in
front. Not measured in a built app.

### 5. Opening things rebuilds three times what it builds

Debug times; the ratio is the point.

| Step | Built for the first time | Rebuilt | Worst frame |
|---|---|---|---|
| Open a space with 600 messages | about 1,085 | 3,500 to 4,400 | 196 to 456 ms |
| Open a space with 300 messages | | 3,582 | 740 ms |
| Open a circle | | 222 waves begun | 378 ms |
| Join a circle from a link | 678 | 1,916 | 620 ms |
| Open Wallet | | 2,443 | 705 ms |
| Open Settings | | 2,906 | 285 ms |

Opening a space, the member list's rows, `SpacePicture` and `VerifiedBadge` are rebuilt 27 to 38 times each as the
history, the roster and each member's name and picture arrive one after another. Settings' rows each run their own
rise-in (96 waves from `SettingsRise`).

### 6. Animations and text measurers made and never let go (proven by the leak tracker)

6,628 objects not disposed over 2,273 tests. Those made by the app's own code, by where:

| Count | What | Where |
|---|---|---|
| 1,680 | `TextPainter` | `RelayWeb._named.widthOf`, `lib/ui/relay_web.dart:220` |
| 846 | `TextPainter` | `ScalePainter.paint`, `lib/ui/recording_mixer.dart:265` |
| 284 | `TextPainter` | `TimelinePainter.paint`, `lib/ui/recording_float.dart:726` and `:753` |
| 489 | `CurvedAnimation` | `SettingsRiseState.didChangeDependencies`, `lib/kit/settings_kit.dart:221` |
| 445 | `CurvedAnimation` | `AppShellState._arrive`, `lib/ui/shell.dart:1071` (45 more in `_slid`, `:1059`) |
| 229 | `CurvedAnimation` | `showChoices`, `lib/ui/common.dart:1037` |
| 162 | `CurvedAnimation` | `pushOn`, `lib/ui/common.dart:994` |
| 145 | `CurvedAnimation` | `showInvitePeople` (`invite_people.dart:172`), `showRecordingPlayback` and `showRecordingMixer` (`recording_float.dart:85`, `:62`), `videoRoute` (`video_screen.dart:99`) |
| 60 | `ui.Image` | `FxCache.paint`, `lib/ui/fx_cache.dart:41` |
| 24 | `Picture` | `square`, `lib/me/picture_make.dart:72` (and `pictureStandIn` `:237`, `cutPictureOf` `:287`) |
| 13 | `RTCVideoRenderer` | `StreamViewState._take`, `lib/ui/voice_screen.dart:770` (at the first thousand tests) |

A `CurvedAnimation` made in a route's `transitionsBuilder` or a `build` puts a listener on its parent each time it
is made and is never taken off: a page that stays open gathers one for each rebuild of its transition. The painters
make a `TextPainter` for each label at each paint and never dispose it, so its native paragraph waits for the
collector. The rest of the list (`AppState`, `Net`, `Me`, `Inbox`, `PresenceChanges` and their notifiers) are the
tests' own singletons and mean nothing for the app.

### 7. The crypto is pure Dart and slow where it is used in bulk

`tool/perf/crypto_bench.dart`, compiled, thread time, on the loaded Mac: P-256 sign, verify and agree 8 to 11.5 ms
each; AES-GCM about 5.5 MB a second; SHA-256 about 12 MB a second; ML-KEM 0.15 ms (native); the seed's PBKDF2 319
ms; Argon2id 1.3 s. A 100 MB file is some 18 seconds of AES and 8 of SHA on whichever isolate does it. In the live
run SHA-256 was the largest single thing of the app's own under the message path. How many of each a flow makes,
and on which isolate, is still to be counted.

### 8. Slow flows on the real relays (from the live suite's log of 0.13.61, not measured again here)

A friend request between relays 1.0 to 2.3 s where a circle message takes 0.35 s; a NameChain proof 4.9 s; notes
catching up about 30 s; Tor reached cold 17 to 85 s; `Buddies.add` about 4 s (the E2E session is on that and on
Tor's timeouts).

### 9. Size

`/Applications/Uplink.app` is 523 MB: the bridges' helpers 163, the app's own code and assets 107, the model
runner 36, WebRTC 29, Flutter 29, TDLib 28, the direct network 26. The plan for it is its own session's
(helpers fetched on demand).

### 10. Suspects from reading, not confirmed by a run

`TextEditingController`s not disposed in `_StartOverScreenState`, `_SignInScreenState`,
`_SubmitPluginScreenState`; `AppShellState._notices` and `_RequiredVersionGateState`'s subscriptions perhaps never
cancelled; three `listen()`s thrown away in `update_banner` and `required_version_gate`.

## Looked at and fine

- **At rest.** Home, a text space and Files, 10 to 20 seconds each: about five frames a second, every one of them
  the Stardust flame's twinkle in the title bar, in a `RepaintBoundary`. 25 to 84 tickers held, none ticking.
- **Scrolling** 600 messages, 120 wheel ticks each way: nothing begins a rebuild but the flame, link previews
  coming in and the jump-to-latest button.
- **Typing** 64 letters: 64 rebuilds of the text field and nothing of the chat.
- **Built twice in one frame:** nothing, in any step.
- **Pages left behind:** none. Seventy visits round Settings, Wallet, Files, Contacts, a circle, a space and Home
  left the widget tree the same to the element (1,731) and the heap 3.6 MB larger, most of it finding 1's.
  Switching between two spaces twenty times likewise.
- **The status check's own connections**, where the relay answers: closed every time.

## Not done

- **Release and profile times.** The profile build is made (`build/macos/Build/Products/Profile/Uplink.app`); the
  Mac was never quiet enough for its times to mean anything. Start-up time likewise (7.5 to 16 s seen, debug, loaded).
- **The live suite under the probe** (`test/perf_live/*_perf_test.dart`): it loads the real relays, so it waits for
  the E2E session to say the machine and relays are free.
- **What Matt's app was drawing** (finding 4).
- **Crypto counted by flow.** Phones.

## Running it again

```
dart run relay/bin/relay.dart --port 8799 --data <dir> --config <empty file>
flutter test integration_test/perf_app_test.dart -d macos --dart-define=PERF_DIR=<dir> --dart-define=GHOST_HUB=ws://127.0.0.1:8799/hub
PERF_HUB=ws://127.0.0.1:8799/hub PERF_PEER_DIR=<dir> flutter test test/perf_live/load_peer_test.dart
python3 tool/perf/drive.py <PERF_DIR> "begin idle" "idle 20000" end tickers
PERF_LEAKS=1 flutter test <widget test files>
```

`touch <PERF_PEER_DIR>/talk` starts the eight talking and removing it stops them; `stop` there ends them; `quit`
ends the app. The commands are listed at the top of `integration_test/perf_app_test.dart`.
