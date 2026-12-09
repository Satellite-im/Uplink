# Uplink's parts that are repositories of their own

Matt, 2026-12-05: "audit the whole repo and figure out where we can split things out into more managable repos that
work together like glacier UI, the encryption libraries we use and made, voice and video helpers etc and publish them
all to satellite.im repo", then "Fully split them". Eight parts are public repositories under Satellite-im, each where
that part is written from then on. This repository holds each as a git submodule at the folder it always had, so every
build script, CMake file, Swift package and path dependency reads it where it did:

| Folder | Repository | What it is |
| --- | --- | --- |
| `packages/glacier` | Satellite-im/glacier-flutter | The Glacier UI kit (its home now; it came from Ghost.md, `VENDORED.md`) |
| `packages/uplink_icons` | Satellite-im/uplink-icons | The icon sets and `AppIcon`; `lib/art/*.dart` re-export them so imports stand |
| `relay` | Satellite-im/uplink-relay | The relay (`ghost_relay`) |
| `native/p2p` | Satellite-im/uplink-p2p | Rust: iroh, Arti (Tor), libcrux ML-KEM |
| `native/voicefx` | Satellite-im/uplink-voicefx | C: RNNoise / DeepFilterNet and gain |
| `sidecar` | Satellite-im/uplink-bridges | The Go helpers for other chat networks |
| `extension` | Satellite-im/uplink-keys-extension | The browser extension that syncs sign-ins |
| `discord` | Satellite-im/uplink-discord-bridge | The Discord voice bridge |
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

## Not split yet

- **Encryption** (`lib/net/crypto.dart`, `fast_gcm*`, `file_seal*`, `ml_kem*`, `forward_secrecy.dart`, `packet.dart`,
  `lib/account/account_crypto.dart`): one tie to the app, `ml_kem_native_io.dart` loading the p2p library through
  `lib/net/p2p/node_ffi.dart`; the loader would be passed in.
- **LAN and LoRa routes** (`lib/net/lan`, `lib/net/lora`): need `carrier.dart`, `packet.dart` and the crypto in a small
  wire package of their own, in place of `HubCarrier`.
- **Voice and video helpers** (`lib/voice`): `rtc`, `recorder`, `leveler`, `scribe` and the voice changer reach into
  the channels, plugins, settings and app state; a voice engine has to be drawn out of `lib/voice` first.
- **Plugin SDK** (`lib/plugins/pack`, `examples/plugins`): reaches into `plugin.dart`, the registry and `sms.dart`.
