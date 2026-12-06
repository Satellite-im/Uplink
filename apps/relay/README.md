# Uplink Relay

The relay Uplink hosts, with a window of its own, that runs without Uplink open (docs/CIRCLE_RELAYS.md, section 7). It
lives in the menu bar on the Mac and the tray on Windows and Linux, keeps running with its window closed, and starts
with the computer where the person chooses.

```
cd apps/relay
flutter run -d macos
flutter test
```

## Where it sits

`apps/relay/` is a Flutter app of its own, with its own pubspec, depending on the app (`ghost_messaging`) and the relay
(`relay/`) by path. It runs the same `RelayHost` Uplink does (lib/relay_host/relay_host_io.dart), and shows the same
Host Relay wizard and dashboard, from the same code rather than a copy.

The cost: depending on the whole app brings the app's plugins (WebRTC, media_kit and the rest) and its 34 MB of assets
into this build, though it uses none of them. When the stages are merged, moving lib/relay_host and the Host Relay
screens into a package of their own (`packages/relay_host`, say) that both the app and this depend on drops them. That
is a move of files the other stages are editing now, so it waits.

## One relay, two programs

Uplink and Uplink Relay run the same relay: the same key (`relay-key.json`) and folder (`relay/` in the folder Uplink
keeps everything in, `~/Library/Application Support/Ghost Messaging/relay` on the Mac), so moving it from one to the
other changes nothing for its circles. Only one runs it at a time. lib/relay_host/handover.dart has the whole of it:

- `run.lock`, held with the system's lock by whichever runs the hub; a crash lets it go.
- `home.json`, which of the two the person chose (Uplink until they choose). Only that one starts it.
- `handover.json`, the choices (door, port, public relay, link helpers) and pass phrase handed to the other as it
  moves, read once.

Moving it to the window: Uplink Relay writes `home.json`, waits up to 15 s for the lock; Uplink, at its next look (2 s),
hands over and stops. Moving it back is the same the other way; Uplink, open with its relay on, starts it by itself.
Pausing in the window lets the lock go but keeps the window as home, so Uplink doesn't take it.

## Its own

- Bundle id `com.infamousvague.uplinkrelay` (Uplink's is `com.infamousvague.ghostmessaging.mac`), so its Keychain
  items and its one copy are its own.
- Its choices in `Uplink Relay/choices.json` beside Uplink's folder (`UPLINK_RELAY_DIR` to move it), its pass phrase
  in `secrets.json` there for now (the folder is closed to other accounts, and the relay's key is beside it in plain
  text already); the Keychain and its kin with the release build.
- One copy at a time: `app.lock` in its own folder; a second copy asks the first to open its window and ends.
- Not sandboxed on the Mac, as Uplink is not: it shares Uplink's folder. `LSUIElement`: no Dock icon.

## The wizard and the dashboard

lib/ui/relay_window.dart, `RelayHome.body`: the relay's own controls, then Settings › Host Relay's wizard until the
relay is set up and its dashboard after (`HostRelayPane`, given `shell.host`), from the same code as Uplink's. While
Uplink runs it, the window says its set-up is in Uplink. The window has no account, so it knows no circle by name:
Uplink leaves the chosen circles, named, in the relay's folder (`circles.json`, `RelayHost.noteCircles`) as its own
Settings › Host Relay draws, and the window lists those (`notedCircles`).

## Moving it from Uplink

Settings › Host Relay › Uplink Relay in Uplink on a Mac (lib/ui/uplink_relay_section.dart): Download Uplink Relay
where it isn't in Applications; Run it in Uplink Relay where it is (Uplink sets `home.json`, hands over and stops,
then opens Uplink Relay, which takes it); and Run it in Uplink instead while Uplink Relay has it.

## Building it for people

`node tool/release-relay-apps.mjs` builds the Mac's disk image (signed, notarised and stapled) and the server program
for a Mac and for Linux x64 and arm64 into build/relay-apps/; `--publish` puts them beside the app's downloads on the
box, served at satellite.im/uplink-relay-mac.dmg and so on once `node tool/deploy-site.mjs --caddy` has named them.
The site offers them from its header and satellite.im/docs/host-relay/.

## Windows and Linux

The Dart is the same; what they still need is building and trying on each:

- Windows: the tray's `.ico` is in assets; the Run key is launch_at_startup's; the window and file are named Uplink
  Relay, the binary still `uplink_relay.exe`. Not built yet: built in glyph like Uplink's, or on a Windows machine.
  An installer, and the Windows firewall's question the first time the local network's door opens, are still to do.
- Linux: tray_manager (nativeapi) needs `libayatana-appindicator3-dev` to build and a panel with an indicator area to
  show; the autostart file goes in `~/.config/autostart`. Application id `com.infamousvague.uplinkrelay`. Not built
  yet.
- Both: the app's own folder on Linux is under `~/Library/Application Support` as Uplink's is
  (DeskStore.defaultDir); Uplink Relay follows it so the relay's folder is the same.

## Headless, on a server (docs/CIRCLE_RELAYS.md, section 9)

For a computer with no screen, Linux or a Mac, behind CGNAT or not: the same relay, key, folder and `limits.json`,
without the window. Flutter can't run without a display on Linux, so this is a plain Dart program of its own,
`apps/relay/headless` (package `uplink_relay_headless`), which the window app also uses for its choices
(`prefs.dart`) and its one copy (`one_copy.dart`). It doesn't build the tray's plugins.

```
cd apps/relay/headless
dart test
dart build cli -t bin/uplink_relay.dart -o build/cli
build/cli/bundle/bin/uplink_relay help
```

Use Flutter's own `dart` (`flutter/bin/cache/dart-sdk/bin/dart`, 3.13 here): an older one, such as Homebrew's 3.11,
can't build some of the app's packages; and `dart compile exe` refuses packages with build hooks, which `dart build cli` runs. The bundle is `bin/uplink_relay`
and, on the Mac, `lib/objective_c.dylib` beside it; copy the bundle whole.

- `run` runs it here, as the service does; nobody paired yet, it prints a pairing code and its QR first. Ctrl-C or
  the service's stop ends it cleanly.
- `pair` opens a new code (30 minutes, 5 tries; only its salted hash is kept, in `relay/pairing.json`). Uplink on the
  other device types it or scans `ghostmsg://relay-pair?r=<relay>&c=<code>`; its hub key goes in
  `relay/managers.json` (8 at most). `managers` lists them and `unpair <id>` takes one out.
- `status` says whether it runs here, its name and its limits; `take` makes it this program's where Uplink on the same
  computer ran it (the same handover the window uses, as the window side).
- `install` writes a systemd user unit (`~/.config/systemd/user/uplink-relay.service`) or a LaunchAgent
  (`~/Library/LaunchAgents/im.satellite.uplinkrelay.plist`) and starts it; `--system` writes
  `/etc/systemd/system/uplink-relay.service` or a LaunchDaemon run as this user, as root. A user unit on a server
  needs `loginctl enable-linger` to run with nobody logged in; install says so. `--print` shows the unit and the
  commands and changes nothing. `uninstall` undoes it.

Nothing listens: no LAN door and no Direct. The relay keeps its outbound link to an official relay (`--via`,
`wss://deepspaceshipping.co/hub` until chosen) as every hosted relay does, and its circles and its paired devices
reach it through that, so CGNAT changes nothing.

### Managed from another device

lib/relay_host/manage.dart in the app, pure Dart, so the app's "Manage a relay on another device" screens and this
program share it. A paired device sends `manage` requests (`pair`, `get-limits`, `set-limits`, `stats`, `pause`,
`resume`), signed with its hub key over the canonical JSON of the rest, within 5 minutes and never twice; the relay
answers `manage-said`, signed with the relay's own key, with stage 1's `RelayStats` (`toJson`) for `stats` and the
limits as `limits.json` holds them. Paused, the relay keeps its link, carrying nothing (no connections, no limits), so
the device can resume it.

### How stage 3's link plugs in

`HeadlessRelay` takes `linkOf: (Federation fed) => ManageLink?`, called each time the hub starts. A `ManageLink` is a
stream of frames heard and a way to send one. Stage 3's link makes one from the federation link's own frames: hand on
every `{"t":"manage","h":…,"m":{…}}` the official relay sends down it, and send back the `{"t":"manage-said","h":…,
"m":{…}}` that `ManageOverLink` answers with (`h` is the official relay's own handle for the asking device, given
back as it came). bin/uplink_relay.dart passes none: the federation's own link answers the official relay's `manage` frames through `ManageDoor.whole`, handed to the same `ManageServer`.

The official relay's side, which needs a relay deploy: an app's `{"dir":"relay-manage","relay":<id>,"m":{…}}` sent
down the link of the hosted relay named, as `manage` with a handle, and the `manage-said` that comes back returned
to that app.
