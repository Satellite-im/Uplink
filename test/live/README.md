# The live suite

End-to-end tests on Uplink's real relays (the twenty in `lib/net/official_relays.dart`) and Monad's testnet (chain
10143), using the app's own classes from the hub's route up. They are skipped unless asked for:

    UPLINK_LIVE=1 flutter test test/live -j 1

- `UPLINK_LIVE_RELAYS=sea,ewr,fra` narrows the tests that walk every relay.
- The Tor test needs the core built (`(cd native/p2p && cargo build --release)`) and
  `GHOST_P2P_LIB=$PWD/native/p2p/target/release/libghost_p2p.dylib`.
- A whole run takes about 15 minutes. `-j 1` keeps the load on uplink-main (one core) small.
- `dart run tool/test_status.dart e2e` runs it this way, with `test/live_relays_test.dart`, and keeps the results for
  Settings › E2E & Unit Tests in developer mode (assets/dev/test_status.json, bundled with the build); `--from` reads a
  saved `flutter test --machine` log instead.
- CI runs it on Linux (tool/ci/messaging-tests.yml in glyph): after the unit tests on each push of a release, and daily
  at 07:41 UTC; the page reads its results from glyph's `test-status` branch, the bundled file where that can't be read.

A test that found a bug asserts what should happen and fails until the bug is fixed.

## What each file covers

| File | Covers |
|---|---|
| `relays_live_test.dart` | A new identity signs in on every relay; every relay's `/mesh` |
| `network_live_test.dart` | Sign-in and build on all 20, the box's other names, mesh 19/19, held packets across relays, a moved account, rooms syd↔lhr, the nearest-relay pick, moving keeps rooms, the 30 s rooms check, TURN/STUN, Direct's link helpers, VPN nodes, the five update feeds and their files, app links and join pages, the box's HTTP side |
| `network_tor_live_test.dart` | The real Arti core: Tor's own check, sign-in through an exit, then at the box's onion |
| `friends_dm_live_test.dart` | Requests, yes, no, both at once, held while away or closed, lookups, add-me links, removing, blocking, typing, playing, names and vouches, 40 messages crossing, big and odd text, the same id twice |
| `friends_own_devices_live_test.dart` | One account on three relays: copies, read marks, catching up, notes to self, a new device handed the history |
| `circles_live_test.dart` | Made, joined by link and by invite word, the key handed over, history for latecomers and the offline, strangers refused, a link opened while nobody is online |
| `circles_roles_live_test.dart` | Admins granted and taken back, custom roles, space overrides, write-denied spaces, the comment permission, announcement spaces, kicks and bans |
| `circles_messages_live_test.dart` | Replies, threads, reactions, edits, deletes, polls, pins; a changed app's forgeries refused; presence and greetings |
| `circles_paid_live_test.dart` | Owner-signed terms read from the real CirclePass, and who is handed the key |
| `automod_live_test.dart` | A circle's automod across relays: swearing and care let through; slurs, hate, death threats and self-harm refused however they're written; a changed app's forgeries hidden from everyone and shown to the owner as blocked; abuse held until the owner lets it through; an unfit name shown as a stand-in; rules by kind set by the owner and taken by members on other relays |
| `automod_sdk_live_test.dart` | The automod between the app and the SDK in one space: what either lets through the other shows (words, cards, a poll), and the rules either sets hold in both. Needs `UPLINK_SDK=<a checkout of uplink-sdk, npm ci run in js/>`; skipped without it. `UPLINK_TEST_HUB` runs it on a relay of your own, started with `GHOST_HUB_NAMES` (the SDK signs in only to a hub that says its name) |
| `me_directory_live_test.dart` | Usernames from every relay (claim, whois, taken, rename, release, a second device, moving relays, one with a slur or hate in it refused), homes, kept profile blobs, souls, badges, the number's side that sends nothing, add-me links, invite words, feedback's refusals |
| `files_live_test.dart` | A Files space across relays: upload, download, rename, folders, permissions, resuming, chat attachments, limits, deal links, circle keys, folder sync |
| `market_live_test.dart` | The Marketplace from every relay, its rules against the plugin kit, the catalog, a dry run and reports |
| `notes_live_test.dart` | One note on two devices: edits, merges, the same line, offline and back |
| `chain_live_test.dart` | ChainRpc direct and through `/chain` on all 20; Stardust v2, its bridge and their EIP-712 domains; usernames on Monad and the claim's proof; CirclePass; the built-in wallet's signatures; the VPN's leases. Writes are simulated with `eth_call` as the payer, so nothing is spent |

## Last run

Uplink 0.13.61, 2026-12-11, on the release's own code. Results:
- `test/live`: 120 passed, 1 failed, in 13½ minutes.
- The older checks in `tool/net`: hub, badges, souls, words, open space, number (sends nothing), market and files all passed.
- `test/live_relays_test.dart`: 20 messages × 19 listeners, all heard; the slowest took 1.1 s.

The one failure was `network_live_test.dart`, "Direct: every relay names link helpers". Nineteen relays had no
`GHOST_LINK_HELPERS` in their environment, so someone on any relay but Seattle got no helper for Direct through a
router. Matt approved the change later that day: each of the 19 now has `GHOST_LINK_HELPERS=https://satellite.im:7843`
in /etc/ghost-relay/env (backup `env.before-link-helpers-20261211`) and was restarted. After that the network file
passed 16 of 16, every relay showed 19 of 19 links, and the 20-relay sweep heard everything (slowest 672 ms): 121 of 121.

The first run, on 0.13.60's code, had 104 passed and 16 failed. Each of those failures was a real bug. 0.13.61 fixed
all of them except the link helpers:
- friends: a decline lost; two people who added each other at once both left waiting; a phone and a computer on two
  relays;
- usernames: a given-up name claimed back; name@satellite.im off the box;
- circles: an invitee's key; a link opened while nobody is online; write-denied spaces; someone let back after a ban;
  the maker not told of joins; forged history;
- Files in the browser;
- Tor's onion cut off at 10 s;
- Stardust v2 vouchers' domain;
- the 50 GB in the docs.

## What it leaves on the network

Fresh identities only. Each test username (`e2e…`) is released at the end, but each claim adds a locked welcome entry
on the box. Every circle and Files space is cleared. No texts, no Notion tickets, no transactions.

## Not covered live

- Calls' media (WebRTC needs the native plugin: `integration_test/call_*`, on a device).
- Direct between two devices behind different NATs, and LAN.
- The Mac app driven against a phone (`integration_test/desk_live_test.dart`, by hand).
- Real Stardust moves, on-chain username claims and CirclePass purchases: they need the payer's key or an account a
  month old with unlocked Stardust.
- Texts, phone verification, push notifications, the feedback board, and the bridges (Slack, Discord, Telegram,
  WhatsApp, Signal, Matrix, Google Messages): they need real phones or third-party accounts.
- The Claude chat (the Anthropic API with Matt's key).
