# Uplink's parts that are repositories of their own

Matt, 2026-12-05: "audit the whole repo and figure out where we can split things out into more managable repos that
work together like glacier UI, the encryption libraries we use and made, voice and video helpers etc and publish them
all to satellite.im repo", then "Fully split them". Eight parts became public repositories under Satellite-im (now UplinkMessenger), four more on 2026-12-10, each where
that part is written from then on. This repository holds each as a git submodule at the folder it always had, so every
build script, CMake file, Swift package and path dependency reads it where it did:

| Folder | Repository | What it is |
| --- | --- | --- |
| `packages/glacier` | Satellite-im/glacier-flutter | The Glacier UI kit (its home now; it came from Ghost.md, `VENDORED.md`) |
| `packages/uplink_icons` | Satellite-im/uplink-icons | The icon sets and `AppIcon`; `lib/art/*.dart` re-export them so imports stand |
| `relay` | Satellite-im/uplink-relay | The relay (`ghost_relay`) |
| `native/p2p` | Satellite-im/uplink-p2p | Rust: iroh, Arti (Tor), libcrux ML-KEM |
| `native/voicefx` | Satellite-im/uplink-voicefx | C: RNNoise / DeepFilterNet and gain |
| `sidecar` | Satellite-im/uplink-bridges | The Go helpers for other chat networks, and how Telegram's library is built (`telegram/`, 2026-12-11) |
| `extension` | Satellite-im/uplink-keys-extension | The browser extension that syncs sign-ins |
| `packages/uplink_crypto` | UplinkMessenger/uplink-crypto | The message cryptography in plain Dart: the seal, forward secrecy, ML-KEM-768, AES-GCM, file sealing, packets, the account's keys, `NetSigner` (2026-12-10) |
| `packages/uplink_routes` | UplinkMessenger/uplink-routes | The carrier interface and the routes that need no internet: the local network and LoRa (2026-12-10) |
| `packages/uplink_plugin_kit` | UplinkMessenger/uplink-plugin-kit | The plugin format in plain Dart: reading and checking a file, phrases, lint, canonical bytes, the review signature (2026-12-10) |
| `packages/uplink_voice` | UplinkMessenger/uplink-voice | The voice and video engine: WebRTC, voice settings and effects, a screen's sound, the leveller's arithmetic, recordings' mix and picture (2026-12-10) |
| `plugins` | UplinkMessenger/uplink-plugins | The plugins that are files: packs in the `ghost-plugin/1` format. The two example packs, which were `examples/plugins` (2026-12-11; Matt: "make sure the plugins and bridges are all in their own respective monorepos", and of what it holds, "Packs only"). The plugins built into the app stay in `lib/plugins`: Dart is compiled in and cannot be loaded while the app runs |
| `docs-src` | Satellite-im/uplink-docs | The docs' pages and the book (Matt, 2026-12-08); built by `tool/build-docs.mjs` and `tool/build-book.mjs` here |

## Working on one

1. A fresh checkout or worktree: `git submodule update --init` (a clean release copy too).
2. Change it inside its folder, commit there, and push that repository's main. It is public the moment it is pushed
   (Matt said so for the split).
3. Commit the new pointer here (`git add relay`), with the app's change that needs it, in one commit.

A pointer committed here must name a commit already pushed to the part's repository: a build, a release and glyph
fetch it from there.

## Releasing

`tool/publish-source.mjs` writes each part into the public snapshot as plain files at the commit pinned here, and
leaves `.gitmodules` out, so Satellite-im/Uplink and InfamousVague/ghost-messaging still hold the whole app, buildable
as it is. Anything else that copies the source with `git archive` (the glyph push for Windows and Linux) must add each
part the same way: `git -C <folder> archive <pinned commit>` into its folder.

## Split on 2026-12-10

Matt: "split up the remaining parts designed to be in their own repo and make them their own repo as the book suggests
they are designed to be, secondly remove the discord server voice bot". The four parts above dated 2026-12-10 were cut
free of the app first; each old path in `lib/` is now a one-line export of the package's file, so the app's imports
stand. What each needs of the app is handed in: the voice engine's `VoiceChoices` (AppState) and `CallSeen`
(`AppSeen.lendToCalls`); the plugin kit keeps the shipped plugins' names and the Lucide icon names as lists, held to the
app's by `test/plugin_kit_lists_test.dart`. The app keeps the call, the recorder, captions, the voice changer, installed
plugins and what a plugin may do. The Discord voice bot (`discord`, uplink-discord-bridge) is no longer part of Uplink:
Discord is the Discord plugin's alone.
