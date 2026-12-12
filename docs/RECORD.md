# Uplink: the record

Everything the app does, as it was asked for and built: each feature with its date, Matt's own words and where it lives
in the source, then how the app is built, how to build it and how it is released. This was `README.md` until
2026-11-27; the README is now the front page for someone meeting the app (Matt: "create a user friendly updated
version of the readme"), and this is what a developer reads. **A release's entry is added here**, at the top of
"What it does".

Uplink was Ghost Messaging until 2026-11-27, and began as an SMS and MMS app for Android that replaces the phone's
default messaging app, drawn with **Glacier**, the same UI kit Ghost.md and Ghost Keyboard use.

Started 2026-11-13 at Matt's ask: "Sketch out a project and load it on my phone, use the same glacier UI we use for
other projects like ghost MARKDOWN and ghost KBD include basic functionality so i can replace my current sms today".
It is developed in Ghost.md's repository, in its own folder, and published whole as its own repository
(github.com/InfamousVague/ghost-messaging) with each release (tool/publish-source.mjs).

## Open source, for privacy

Uplink is open source so anyone can check what it does with their messages (Matt, 2026-11-15: "I want to
open source it for the privacy focused nature"). All of it is here: the phone app, the Mac and Windows apps, the
relay server (`relay/`) that carries messages between your own devices and between friends, the call processing
(`native/voicefx`) and the Google Messages helper (`sidecar/gmessages`, also at
github.com/InfamousVague/ghost-gmessages-sidecar).

- **Licence:** the MIT License (`LICENSE`), since 2026-12-10 (Matt: "change them across the board on all repos to MIT
  or whatever is the most open"), where it was the GNU Affero General Public License v3; every part repository went to
  MIT the same day, but for the network helpers built on mautrix's AGPL-3.0 libraries (`sidecar/`, uplink-bridges:
  all but matrix/ and whatsapp/, which went to MIT), which stay under the AGPL-3.0, as separate programs the app starts. The one change by another contributor,
  iltumio's in `linux/runner/my_application.cc` (d9eee7eb, given under the AGPL), is MIT too: he agreed (Matt,
  2026-12-10: "agreed to make iltumios fix MIT as well").
- **What is not here:** the keys releases are signed with (Android's and Apple's), and the server's own credentials
  (Twilio and the like, read from its environment). Builds made from this source are not signed as the releases are,
  so they install as a separate app.
- **Third-party parts** keep their own licences: the emoji fonts (`assets/emoji/LICENSES.md`), Inter and JetBrains
  Mono (`assets/fonts/OFL.txt`), RNNoise (`native/voicefx/rnnoise/COPYING`, BSD), DeepFilterNet (MIT or Apache-2.0)
  and mautrix-gmessages' libgm (AGPL-3.0).

## What it does

- **Uplink 0.13.65** (2026-12-12). Matt: "I want to use the one in the alpha testers circle on the website", and
  "release first". Carries one thing: a circle's texting space can be opened to websites, for the SDK's chat on a page
  (08ab8f45), off by default. A page's words and those written for them go under the space's own key, everything else there
  under the circle's. Not tried before it went out: a phone, a Windows or a Linux computer.

- **Uplink 0.13.64** (2026-12-12). Matt: "Yes to all", of what the second audit left, and "Yes, release it". Carries: a
  device taken off the account letting go of its keys, its wallet and My files at once (c220bd05 to 46fe0b12), the
  sentence for a lost one and starting over that survives being stopped part way (3fada16e, dfb6ae8f, 53f20d56); a video
  or a sound looked into before any player has it (41250566, 00a7ebd4, b2ddbac5); the second audits of the encryption
  (3ad7f364, 1727016f; uplink-crypto 2142aa4), the bridges (15f9b65c, 61f4044d, 73bebab6, 3b3faa15) and the Rust core
  (eecad41f); the account's synced copy not believed lost (8da4c659, b8848d7e); author signatures in spaces (10d789ee,
  74ecd594) and fewer redraws there (4b6549a2); nameplates still until pointed at (9a18e851); Settings › E2E & Unit
  Tests in developer mode (f132fd78); and CI's scripts (f405507e). Each security fix was checked by another session. Not
  tried before it went out: a phone, a Windows or a Linux computer; voice messages on the last two play through changed
  code.

- **Uplink 0.13.63** (2026-12-12). Matt, of what the second audit found: "Fix now, release 0.13.63" and "Add it to
  0.13.63". A program sent in a network's chat is shown in its folder and not opened, and files brought down from a
  network are marked as from the internet (6d2c07dc); a username is put on Monad, or let go there, only where it is this
  install's own (1a8c24b5). It also carries the app's side of device approval (25457596), which does nothing while the
  relays leave it off. Checked by another session each; opening and Show in folder were not tried on a real Windows or
  Linux computer before it went out.

- **Uplink 0.13.62** (2026-12-11). Matt: "organize a deploy order to get all the fixes from all of these sessions live
  on main and deployed", then "release 0.13.62 once the tests pass". Carries what the audits of 2026-12-11 found and
  fixed: the encryption (keys for each direction, replays; cea9f703), the Rust core (644bd4e9), the bridges (sealed
  helper sessions, sign-out off the relay; 15c4cd52, 2007d5ce), the counter on the account's sealed blob (1221d89e) and
  the code around Stardust's contracts (55d71f0b; the app is on the contracts it was on). With them the computer that
  stands on its own (4ab55c10), the command palette (de7af88e), the profile island (550768fa, 58aa37fe, 2989723b), the
  automod (14867e0b, 87cabd82, 18f071f9), the networks' helpers fetched when switched on and Telegram and Signal as
  plugins (2db96984, 9b505c45), six helpers for Linux (db64bd33), My files beside a linked phone (eb2d0b2e) and the
  performance audit's first three (e387a9a5). The relays have run uplink-relay 78dbc9a since the same day. Linking a
  real phone to a computer with an account of its own was not tried before it went out (Matt: "Release, then try it").

- **Uplink 0.13.61** (2026-12-11). Matt: "go through the whole E2E test suite we have so far close any gaps and report
  any real bugs ... on the real relays and monad testent", then "Fix any gaps commit and update the tests after releasing
  the fixed versions". A live suite on all 20 relays and Monad's testnet (test/live/, UPLINK_LIVE=1; 089edf73) found
  them; carries the fixes: friend requests declined and crossed, an account's devices on two relays, a username given
  up, name@satellite.im off the box (80d1f1db); circle keys for invitees, a link opened with nobody online, write-denied
  spaces, let back after a ban, the maker told of joins, and history, votes and reactions taken for their sender's own
  (0aed7901); Files in the browser, Tor's onion, Stardust v2 vouchers' domain (054e0fae); the 2 GB/5 GB sizes in the
  site and books (173bd6bd, docs-src 99a2190). Relay unchanged. Not fixed here: 19 relays name no link helper for Direct
  (GHOST_LINK_HELPERS is a server setting).
- **Uplink 0.13.60** (2026-12-11). Matt: "publish in a release when ready without asking, first revamp the dashboard,
  then the rest and revamp again". Carries usage reports that say where people are and where they fall off (17a6dd8a:
  country by the device's region, failed messages and calls, notification permission and opens, recovery words, firsts
  on the person, start-up time, app_active in front or in a call) and the Privacy page saying so (a9f35b65, docs-src
  b90ab44), with main's 2dd20afd (Verified on Monad), 0f0de0e4 (the comment permission), cdd47379 (SDK cards in
  messages), bb100d55 (the Discord voice bot gone), the parts split into repositories (1823f339, 1b39f987, fd5ede6a,
  ac5c6a8f) and 28dd7945. PostHog: seven "Uplink 2 ·" dashboards (2492078, 2492081, 2492082, 2492084, 2492085,
  2492086, 2492106). Relay unchanged (7e79d33 is a test only).
- **Uplink 0.13.59** (2026-12-10). Matt: "yes" to releasing the fix for his phone stuck on "Putting your username on
  Monad…" as 0.13.59, and "revamp the claude code plugin a bit…" (done here, "Do it here"). Carries the username read
  again until it is on the chain (Me._watchChain), the Claude chat revamped (model and effort over the box, Stop in the
  thread's box, no emoji/stickers/voice there, tasks by where they stand and archived, questions marked "Question:"),
  and main's d290e183 (blend people leave members lists), a28e80dc (the Claude chat reconnects), c39c5a3d (kicked
  members leave the list), c1245510 (the site open to AI crawlers) and 6cc9f8ce (the thread aside resizable).
- **Uplink 0.13.58** (2026-12-10). Matt: "carry it over and merge and deploy claude/onchain-usernames-82620d" and "make
  sure all the other work recently commited to main also goes in this release". Carries usernames as records on Monad
  (docs/onchain_usernames.md: UplinkNames 0x012a…5407 on Monad testnet, the relay side live on uplink-main since
  20:34 UTC), the Wallet on Monad alone (2871acc3) and the docs and book saying so (a605586d), the wallet page without
  its top bar (680c86f1), Settings › Admin gone (a24533a1), the MIT licence (37508411, afc565a9), and on the site the
  Built on Monad section (9508e866). Relay main b12d80b (deployed before the release); docs-src 4c44a08.
- **Uplink 0.13.57** (2026-12-10). Matt, in the Claude chat: "start a release". Carries the wallet page from a ring on
  the rail (44b29950; Matt: "add a wallet icon in the sidebar to open the wallet … make it a full screen experience with
  a sidebar and main content area") and withdrawing from it to any address (64a6a156, Matt: "carry on"), the held chats
  as a line in the filter's menu (04dfef75), a circle's three latest threads (f9760c0b), the window a third larger on
  the Mac and Windows (47dd9888), the title strip and the popups waiting on the recovery words (007bfa10, 762f5116),
  Settings' room on the profile panel (5ed3904d), and on the site the SDK's docs, drop-in chat and dashboard (a5ea2ff4,
  200a0493) and the Provenance section (5492fe35, 374c1e08). No relay or submodule change.
- **Uplink 0.13.56** (2026-12-10). Matt, in the Claude chat: "make a release". Carries pictures, files and the browser
  use tool in the Claude chat (341b53c1, with its guard fix 89e12799; Matt: "Add the ability for the Claude plugin to
  view and send images in chat … in addition to being able to run headless browsers for taking screenshots"), My files
  as a folder on the rail and its + at the bottom (d010386d), only the title on the title strip before the app
  (9e0a351c) and the Stardust sheet in icons (7d5d4545). No relay or submodule change.
- **Uplink 0.13.55** (2026-12-10). Matt, in the Claude chat: "make a new release". Carries the message hover bar kept
  inside the chat's list (123a0ce8), Home scrolling with the rail (eb61ef65), a keyless computer leaving Claude tasks to
  one with a key (1aebea2d), the fade under the profile panel and its quieter hover and round Settings (98cdaec8,
  03c774f6), Settings' sections drawn as cards (00297c63), and Android's status strip in the list's tone with a hairline
  under it (d5ebd34d; Matt, mid-release: "add a hairine border below the android titlebar and make it the middle dark
  color not straight black (same color as the sidebar)"). No relay or submodule change.
- **Uplink 0.13.54** (2026-12-10). Matt: "work through all of these notion tickets i screenshotted then do another
  release with them all", with the profile panel, a muted Discord server, choosing Discord servers and Stardust the same
  on every device added on the way, and "you should have it wait so all these fixes can go in together". Carries the
  profile panel and New/Contacts in the rail's scroll (16541eef, 9db27d9d, 801e839e, e91bf1bf), rail sorting and folders
  (22c4da4f), Discord mutes and servers chosen (15013b41, 30916b5c; sidecar d686feb on uplink-bridges discord-mutes), the
  typing quill (461a1195), TL;DR's summarizing card and 20-message cap (67c6d7d2), the Claude chat pinned (GMFB-154,
  03c82236), friend requests counted (41e3754c), the merged chat's Uplink choice (29a80528), Android's one-colour status
  strip (892acc53), and Stardust from Uplink's relay (07de491c; relay 4adc921, live on uplink-main).
- **Uplink 0.13.53** (2026-12-10). Matt: "please address all these and do a release off main" (the Claude chat's
  typing line, stop and interrupt, its face and online, and tasks dropping off). Carries the Claude chat's working line
  with Stop, words in a thread cutting a step short, Stop ending all a task started (79ef47d6, taken up from the stopped
  tasks' thread-typing and claude-face worktrees), its progress in each thread (4db986dd), Discord servers on the rail
  (5b1eec28, sidecar 40be3fc), Stardust in Settings › Wallet (4cc9bc43), and the relay pointer at 3191c03 with the test
  crowd's cycle (big-rooms, fe885d2c).
- **Uplink 0.13.52** (2026-12-09). Matt: "do all these" (Stardust v2's eight steps). Stardust v2 on Monad's testnet,
  the chain the only ledger: token 0xaeeA20c8B730bE209a62D8D82375662ac8A1D7ab and bridge 0x792F…948D (block
  86764027), v1's bridge paused, CirclePass on v2's token (0x0756…FF05, "deploy it"), the 65,772 v1 Stardust moved to
  its two wallets, relay 3191c03 on every relay (the voucher domain fix). Carries the app's v2 (8a6b877d, dcffe3e0),
  Stardust on the explorer (6a6ecab5), the Claude chat (eec642f2, on the Anthropic API e40510a3, with the person's notes 464a5ec4), a bannerless circle's header (d2fc5225) and rooms
  of hundreds (f6790c34).
- **Uplink 0.13.51** (2026-12-09). Matt: "Release it", after paid circles were reviewed ("Review first"), CirclePass
  deployed on Monad's testnet ("Deploy to testnet", 0xA42dd249d9744c80C6354B27045BBae2b0662Cb5) and merged (9bfff684).
  Carries paid circles (docs/paid_circles.md), a Telegram group's members (1ceddd0f), a friend's invite code at sign-up
  (2a58ccfe), TL;DR's bar clear of the status bar (3cee52ee) and merged chats' attachments (0dc8377a).
- **Uplink 0.13.50** (2026-12-09). Matt: "add a small ollama or qwen llm that summarizes messages on device and gives
  suggested messages this will be used on the TL;DR page, also show the AI's progress for summarizing on a small slim
  topbar on TL;DR", then "Merge into main" and "after merging do a release". Carries ad6cbde4 (lib/ai/qwen.dart,
  Qwen2.5-1.5B through llamadart/llama.cpp; not on iOS, macOS 13.3+), d8a4b546 (merged chats) and 19d59e0e (the Notes
  row's Markdown preview).
- **Uplink 0.13.49** (2026-12-09). Matt: "also make sure that when I'm online in Uplink it shows me as online in
  slack", then "Release it". Carries 273f913f (onlineInUplink, HelperService.sharesPresence) with the Slack helper at
  sidecar 290f000 (Satellite-im/uplink-bridges#3), and b4a2076f (the site's row of the book, Uplink Relay and the Chrome
  extension, deployed before it). Built on ebf084c3 (the Stardust token email), whose site/email pictures were left out
  of this release's site upload.
- **Uplink 0.13.48** (2026-12-09). Matt: "make it so that slack messages render in the slack group in the navigation
  rail not in the normal list of DMs", then "see if we can get bot messages to show the detail cards under messages
  like updates I get from staging alerts in hellotrade", then "Release it". Carries d588a45d (lib/inbox/workspaces.dart
  inAWorkspace) and f7894b7a (lib/ui/inbox_cards.dart, InboxMessage.cards) with the Slack helper at sidecar 7d0fdd5
  (Satellite-im/uplink-bridges#2).
- **Uplink 0.13.47** (2026-12-09). Matt: "make it so slack workspaces show on the navigation rail and replicate a slack
  workspace as a circle layout so we can browse users and channels in a slack community from within the app make sure
  all features of slack are covered and update plugins to be able to support any of the new feature we need", then
  "Release". Carries cbc5e41b (lib/inbox/workspaces.dart, lib/ui/workspace/, five Slots.workspace* places) and the
  Slack helper at sidecar 91b9be3 (Satellite-im/uplink-bridges#1: several workspaces, sessions.json, the new ops).
- **Uplink 0.13.46** (2026-12-08). Matt: "Add a popup for users to walk them through the referral program and give
  them directions on how to earn stardust by referring friends and a second tab to setup a wallet to recieve stardust",
  "also add a wallet settings page to connect wallets" and "also update the VPN to not need to be signed for every
  connection", then "Release it", and during the release "on the friends page show a card for your affiliate code and
  the invite link". Carries 423f15da (lib/ui/stardust_guide.dart, Settings › Wallet, the VPN's wallet signing once) and
  8367bd84 (the Friends page's invite card). Relay 80da2f2 (Satellite-im/uplink-relay#8) deployed to uplink-main before it.
- **Uplink 0.13.45** (2026-12-08). Matt: "Make new accounts have the funds locked but in the account so they can't
  interact with them but can see what they WILL get", and a referral system ("if that friend joins the app they get a
  small bit of stardust if they join and are active for 15 days they get more and if they save their phone number they
  get even more"); his choices: the locked welcome gift unlocks withdrawable, referrals pay 50 / 200 / 500 held until the
  friend's number, in the app only. Then "Yes, ship it". Carries the locked Stardust sheet and chip and Invite friends
  (lib/ui/referral_page.dart). Relay 59afe25 (Satellite-im/uplink-relay#6 and #7) deployed to uplink-main with
  GHOST_STARDUST_LOCKS=1 and GHOST_STARDUST_REFERRALS=1 before it.
- **Uplink 0.13.44** (2026-12-08). Matt: "I'd also like the VPN page to show the wallet connect QR code with a brief
  explanation of why the wallet needs to be enabled to use the VPN explain that it's using testnet funds not real funds"
  (the built-in wallet's code first, he chose), then "Release it". Carries 550b5b23 (Settings › VPN: why it needs a
  wallet, the testnet note, the built-in wallet's QR code or a WalletConnect pairing code where the device has no
  wallet), bad96446 (the VPN's footnote and the Wallet plugin's words put right) and the docs audit with the book
  (7e350dc4, 380a948c) on the site. Relay f2cec12 (the next 1,000 accounts to link a wallet skip the week's wait) was
  deployed to uplink-main before it.
- **Uplink 0.13.43** (2026-12-08). Matt: "publish the new version of the app with the VPN toggle available as a VPN
  icon in the titlebar like the shield …", then "is it possible to have the VPN only tunnel traffic in the app", "we need
  a way to generate a wallet from our account", and "merge the deposit withdraw flow work as well, wrap up everything
  weve done with the VPN and everything into a new release and publish it". Carries 4c25a294 (the VPN on the title
  strip, its city map and flags), 6978c55f and 58e8957a (the VPN for Uplink's own connections alone: WireGuard in the
  core, native/p2p 3088e79, behind a loopback SOCKS5 proxy), 0b278064 and 219d7ce8 (the Uplink wallet made from the
  account, MON and Stardust on Monad's testnet, signing for the VPN), 271f7fd4 and 42261228 (Stardust withdrawn to it
  and deposited back, not on iPhone), Notes as one note (e3457728, new here: it was on a branch beside 0.13.42, not in it) and the TL;DR dashboard's
  line. The Mac app zips to 204 MB with the Notes editor; its limit was raised to 220 MB (Matt). Relay 96e697b (VPN data bought with Stardust capped at 100 GB a wallet in 30 days; the chain pass for the
  built-in wallet) deployed to uplink-main first. A real VPN connection was not tried before release.
- **Uplink 0.13.42** (2026-12-08). Matt: "Also I don't see my relay on the relay map, figure out how to show that and
  also please make it so that you can zoom and pan on the relay map in app", then of Home "the logo is too small cut out
  just the logo and make it fit the width of the allotted space and dont show it inside a circle", then "Release
  0.13.42". Carries 0045b0be and 1e553266 (the relay map zooms and moves; a relay hosted in the app says its time
  zone's city, switchable), 3f7b00d0 (Home the bare logo, the ring's width), and the other session's ef7e4bad (the
  TL;DR dashboard, behind its switch). Not looked at in the running app. No relay deploy.
- **Uplink 0.13.41** (2026-12-08). Matt: "Set the chat bubble icon to the uplink icon and convert it to be a global
  \"home\" button", then "Release 0.13.41". Carries 759fb188: the Messages ring (rail and pill) and the circle dock's Home
  wear Uplink's mark, named Home, and go home from anywhere (Settings, the Archive, a circle and the open pane put away).
  Not looked at in the running app. No relay deploy.
- **Uplink 0.13.40** (2026-12-07). Matt: "The slack messages shown in the sidebar are not updating and also new
  messages from users in uplink are not gettin sorted above old messages from other platforms", then "Fix both" and
  "release when done". Carries ec2f2454: a reply in a Slack thread no longer moves its channel's time or line, and a
  row that takes a message while others are held (the conversation open beside the list) goes above them. Not
  reproduced on the Mac, where the list was in order when looked at; Slack's helper was keeping up. No relay deploy.
- **Uplink 0.13.39** (2026-12-07). Matt: "commit all and release", after DMs went missing between phone and computer
  ("often times when i chat on mobile and then switch to desktop a bunch of the messages are missing"). Carries branch
  dm-sync: every device of an account joins one room of its own on the rooms relay (lib/net/own_room.dart), owner-only,
  and copies, read marks, catching up, vouches, the profile and calls' own-device signals go by it as well as by the
  relay (since 0.13.26 a device sits on its nearest relay, which handed them only to the account's devices on it).
  Also the relay map's diamonds (b8ac0620, 019e75ef) and a Fold's members over the chat (33ecccd4). Needs no relay
  deploy (owner-only rooms and one rooms relay are live). Seen only in tests, not on a phone and a computer.
- **Uplink 0.13.38** (2026-12-07). Matt: "Release 0.13.38", after the title strip's shield ("move ip masking, onion
  router and the relay into one popunder that has a shield icon"; "it should just be a shield icon"; "when clicking it
  can expand the pill"). Carries addb84be and 21daa19d: the relay pill a shield alone, growing to say the relay while
  its popunder is open, which holds Mask my IP address and Route through Tor over the relay map; the IP and Tor
  bubbles off the strip. Widget-tested with masking only (a test build has no Tor); never run in the real window.
- **Uplink 0.13.37** (2026-12-07). Matt: "Release 0.13.37", after the forced update was built ("Is there a way to
  force update all users"; "Yes, build it"). Carries the least version let on (c286a773): each update feed may say
  `minVersion` (tool/require-version.mjs), and a copy older than it covers itself and updates; computers look every
  hour. Unit- and widget-tested; the Android half never built or run before this release. No feed asks for a minimum
  yet: `node tool/require-version.mjs 0.13.37` once this is live everywhere.
- **Uplink 0.13.36** (2026-12-07). Matt: "Release it", of the notifications that say who wrote and what. Carries
  them (92be6a48: a closed Android phone starting the app with no screen to take what the relay held and say it by
  name, a friend's notification with every unread line, a reply sent from a closed app, and the Mac's own
  notifications; seen on two emulators, the Mac's compiled and unit-tested and never run), a business that writes by
  RCS as one conversation under its name (25e4328a; unit-tested, never run on a phone: the phone's Developer log, tag
  "bridge", says whether a doubled chat came together), and relay 943c366 (d5d722c1: a connection's rooms over the
  one link it signed in over), already on uplink-main and the 19 regional relays.
- **Uplink 0.13.35** (2026-12-07). Matt: "Release 0.13.35", of the fix for two stuck notifications on the Mac's dock.
  Carries the dock counting only what the navigation shows, and news that comes by way of Google Messages (or from a
  friend, in Uplink's own chats) bringing an archived conversation back to the list (13c5a4e7; the phone's side
  unit-tested, not tried on a phone). 0.13.34 (starting over with new keys, de2f6265, switched on in b0d703b3) had
  gone out for Android alone, its release stopped midway, so this is its first release for the Mac, Windows, Linux
  and the web app too. Relay unchanged (1c43ee4).
- **Uplink 0.13.27** (2026-12-06). Matt: "Yes, release it", of the fix for chats that went quiet after moving relays.
  Carries a space's chat following the app to another relay (d5295ed8: Channels' chats kept the route over the relay
  left behind, so after a move by hand, or to the fastest relay 8 s after start, nothing went or came in them until a
  restart), a DM's pictures, files, Stardust, calls and circle invites to a friend on another official relay (General's
  c50a01c5), the live relay check in Alpha Testers (test/live_alpha_test.dart), the relay wall (376deca6) and the site's
  relay map with pings (5b5a4a56). Relay unchanged (a04e230).
- **Uplink 0.13.26** (2026-12-06). Matt: "Ship the next update version once the windows session is done it's work".
  Carries the Windows title strip (b5aaac93), the move to the fastest relay (General's e22df545), eleven more official relays (a6b70f5c, 6db09c38), the relay map from map tiles
  (65f0ca91), the Mac title strip's relay map opening, with a Relay settings row (757a77c1), the read side of starting
  over with new keys (ed6a4eb2; nothing makes a move yet) and relay a04e230, already deployed to all 16 relays and
  the box, whose rooms check closed nothing (1012, which dart:io refuses) so circle messages split between relays.
- **Uplink 0.13.25** (2026-12-06). Matt: "Release 0.13.25", then "Wait for the fix" for the lost circle messages.
  Carries the missed circle and space messages fetched once (General's b08cf6ac; its relay half ce103bf not deployed
  yet), safety numbers for friends by username (4c623cd1), post-quantum circle keys (556babfa), a circle's Files spaces
  under its keys (fc7a207c), the old-sealed copies' end on 2026-12-20 (9e60817e, e3e37841), the title bar's relay map
  popunder (53cedcb8, 9d76b9ed, 50d765c1) and what members last wore kept in a circle (562890d7).
- **Uplink 0.13.24** (2026-12-06). Matt: "Once all sessions are done please deploy to all relays and tag a release and
  push it to all devices". Uplink's relays as one network (9af3f905): Files, circle pictures, souls and feedback to the
  box from any official relay (sharedHubFor), sign-in and add-me links treating them all as the box; relay fc3cef8,
  deployed to the box and the eight first, keeping a circle's rooms, who is here, accounts, invites and every username,
  souls and linked-account message on the box (GHOST_ROOM_HOME and General's GHOST_DIR_VIA on the eight, held
  messages on disk there with GHOST_HUB_KEEP_HELD=1).
- **Uplink 0.13.23** (2026-12-06). Matt: "Release 0.13.23" (through Crypto Plugin). Carries the steps of the gap "Keys
  heal after a device is broken into": a friend's new device said in their conversation (bed87bc2), a fresh key for a
  computer's link to its phone each connection (72a76a90), renewing a circle's key by hand (77ae5cb2), circles' Files
  under their keys built and off (13305aae), the relay noticing unlisted devices (13c5f2c3, relay c0d67d1) and a new key
  each week in circles, on (707a0c89), with the site's row saying circles heal within about 2 weeks (2394612c); also the
  hover bar's half-second wait (ac0e596e), smaller status dots on your own face (55f49bb5) and quotes drawn unclipped
  (d51092c5).
- **Notifications that say who wrote and what** (not yet released, 2026-12-07). Matt: "Please rework the
  notifications I don't see stuff like "new message from tintin" with a mesasge preview or anything I'd like to have
  better notifications in the app they're all hid behind "someone has sent you a message"". The line he saw was a
  closed Android phone's look (android HubPeek.kt): "New message. A friend wrote. Open Uplink to read it." The look
  could only count what the relay held, since opening a message is Dart's work and Dart ran only under a screen.
  - **A closed Android phone.** Where the look finds something new held, the app is started with no screen
    (`MainActivity.startScreenless`, Screenless.kt: MainActivity never shown, answering Dart's channels as a screen
    does and refusing what needs one), signs in as it does when opened, takes what was held and says it itself. Two
    things kept such a start from ever reaching the relay: Flutter leaves `flutter/platform` calls unanswered for good
    with no screen, and the start waits on one (`Screenless.answerPlatform` answers them with nothing); and Android
    has the app detached, so no frame is drawn and the first page, which starts the network, was never built
    (lib/main.dart asks for the one frame). The look waits until the app has them (`HubPeek.taken`) and has finished
    saying them (`settle`), and shows the old line only where the app could not be started or did not reach the relay
    in three quarters of a minute. Such a start says it is put away, asks none of Android's questions until a screen
    comes (they are owed, and asked then), looks for no update and counts no opening (`Analytics.start(opened:)`).
  - **A friend's notification** (android `Notifier.chat`, told by lib/standalone/chat_notice.dart `ChatNotice`):
    every line still unread, the newest eight, each with when it was written (a second message took the first one's
    place), their picture or letter, how many are unread, a place among Android's conversations, and a name of its
    own ("chat"): a friend's thread is numbered from 2^40 and a notification by an int, so the fourth friend's
    notification was the fourth text conversation's. What comes in a burst is one notification, 0.3 s after the last
    and 1.2 s at most after the first: Android drops an app's updates past a few a second, the newest among them.
  - **Reply, Mark as read and Mute with the app closed**: the press starts the app with no screen in a job of its
    own (`HubPeek.soon`, `act`), and a reply is offered until a route takes it (`UsernameChats.send(tries:)`, half a
    minute). Offered once, it was kept as not sent a second before the relay was reached.
  - **The Mac** had no notifications at all: a sound and the dock's number. Now Notification Center says them
    (macos/Runner/DeskChannels.swift `DeskNotices`, lib/desktop/notices.dart): a friend's name over their unread
    lines (the newest four) where their conversations are the Mac's own (lib/standalone/standalone.dart,
    lib/desktop/own_calls.dart), and a conversation's name over its newest line for a text on the paired phone
    (lib/desktop/remote.dart `_heard`). Never while the app is in front, "New message" where previews are off or the
    app is locked, pressed it opens its conversation, and it goes once read here, on the phone or on another device,
    and when the app is brought forward. A friend's message plays the message sound on a computer now (only a text
    did), once in two seconds at most; on Windows and Linux that sound is all.
  - **Seen** on two Android 16 emulators against a local relay: the app closed, the look forced, "tintin" over
    every held line with the three buttons three to six seconds later; a reply typed on it delivered with the app
    closed, and with it held back; Mark as read; a press opening the conversation over the app started with no
    screen, Android's questions asked then. **Not seen**: the Mac's notifications (compiled, unit-tested, never run:
    a test copy shares the installed app's data and macOS would ask its question of it), and a real phone.
  - **Not done**: the look is still Android's, a quarter of an hour apart at best (at once only with Settings ›
    Notifications › "Ring when the app is closed"); an iPhone's push while closed still says "New message"
    (relay/lib/pushes.dart: the relay cannot read what it holds, and iOS has no extension to open it); the networks
    and mentions say nothing on a computer; Windows and Linux show no notification of their own.
  - test/overlay_test.dart, desk_notices_test.dart, standalone_test.dart, desk_own_test.dart, desk_link_test.dart,
    analytics_test.dart; android HubPeekTest.kt, ChatNoticeTest.kt.
- **Starting over with new keys, switched on for everyone** (not yet released, 2026-12-07). Matt: "go ahead", then,
  asked whether that meant test accounts first, "On for everyone now". `Recovery.on` is true: Settings › Security offers
  "Start over with new keys" on every device. Friends on builds before 0.13.25 are not sent a friend request from the
  new keys yet.
- **Starting over with new keys, the write side** (not yet released, 2026-12-07). Matt: "start it now" (through
  Crypto Plugin), stage 3 of docs/COMPROMISE_RECOVERY.md, built behind `Recovery.on` and shipped off. Settings ›
  Security › "Start over with new keys" (lib/ui/start_over_screens.dart) says what it does, makes new recovery words
  (shown, three checked) and a new password, then lib/account/recovery.dart does the move as resumable steps kept in
  the keychain: new keys and account made, this device switched to them through the old connection (forward-secrecy
  and circle keys wiped, the hub device name kept so the relay counts the move as listed), the relay told (`dir move`,
  `acct-move`), friends told by a `moved` envelope (in the clear), circles told (a member's `was`; an owner hands each
  circle over with `om` and re-signed grants, then leaves), a phone's paired computers forgotten, My files copied to
  the new words' drive and removed from the old (lib/account/recovery_world.dart), the old secrets deleted last. A
  progress page ticks each off; a contested or beaten move asks friends to check in person. Within 24 h of an
  account-moved line, "This wasn't me" sends the relay `acct-wasnt`. Not done: Files spaces outside circles, Android
  friends by number, vouch re-asks, friends on builds before stage 1. test/recovery_flow_test.dart,
  start_over_ui_test.dart, friends_move_test.dart, circles_move_test.dart; 47 phrases in all 28 languages.
- **Starting over with new keys, the read side** (not yet released, 2026-12-06). Matt: "Start, safety numbers first"
  (through Crypto Plugin), then the stages of docs/COMPROMISE_RECOVERY.md in order; this is stage 1, which every build
  has before anyone can move, and nothing in it makes a move. A move statement (an old identity retired in favour of a
  new one, signed by both: lib/net/move_statement.dart, test/vectors/move_v1.json) is checked and kept by
  lib/net/moves.dart: the first seen for an old id wins, another new id for it makes it contested, a move is final, a
  chain is followed up to 8. Friends: the record moves to the new id and key, history and username kept, vouches and
  A2's devices for the old id dropped; a contested friend is sent nothing until this person compares a safety number
  with each claimant and picks (the other blocked); lines in the conversation. Circles: an owner or admin device bans
  the old id (a new epoch the old inbox doesn't get) and lets the new id in with its roles; a moved admin's role comes
  back only when the owner presses; a circle's owner moves by a manifest field (`om`), taken first seen, the old
  owner's manifests refused at any version, a competing one freezing the circle. The routes seal nothing to an id that
  moved and drop what it sends; a device whose own identity moved sends nothing and says to sign in again. Moves come
  from the relay (stage 2 says them), an envelope of kind `moved`, a home record's `m`, or a circle room's `was`.
  The app also reads what stage 2's relay will say (relay branch `moves`, not deployed): a frozen username finds nobody,
  and a device of an account that moved keeps everything though the account's list is gone. test/move_statement_test.dart,
  friends_move_test.dart, circles_move_test.dart, own_move_test.dart; 11 phrases in all 28 languages.
- **Safety numbers for friends by username** (not yet released, 2026-12-06). Matt: "Start, safety numbers first"
  (through Crypto Plugin; stage 0 of docs/COMPROMISE_RECOVERY.md). A friend's conversation settings have a Safety
  number row: sixty digits from both identity keys (each half 5,200 rounds of SHA-512, as Signal's; the halves in
  order, so both phones show the same), in twelve groups of five read left to right in every language, and a QR code
  ('uplink-safety:1:' and the digits). Compared in person or on a trusted call, or by scanning the other phone's code on
  Android (the camera screen pairing uses). Marked as verified by hand or by a matching scan, kept on the device by
  friend and key, so a friend whose key changes is no longer marked. Not on a computer showing its phone's friends.
  lib/friends/safety_number.dart, lib/ui/safety_number_ui.dart, lib/ui/chat_settings.dart; test/safety_number_test.dart;
  13 phrases in all 28 languages.
- **Post-quantum for circles** (not yet released, 2026-12-06). Matt: "enable post quantum encryption on circles and
  spaces" (through Crypto Plugin). Each device's circle inbox has an ML-KEM-768 key pair beside it, made, kept (38
  days once put away) and renewed weekly with it; the inbox says its ML-KEM key in the room, signed by the identity with
  the inbox. A new key is boxed to such an inbox hybrid, the ECDH and ML-KEM secrets together into the box's key, using
  the Rust core's libcrux where it is built and the Dart one elsewhere; an inbox from a build from before or a device
  set to Standard still gets a P-256 box, and past 2,000 member devices every box is P-256 (the relay's room). Since
  everything else in a circle is symmetric (epoch keys, seeds), its room, spaces' chat, call setup and Files spaces are
  covered under every key handed out that way. A post-quantum box is about 1,700 bytes, so a new key each week now stops
  at 1,000 member devices (14 days up to 10,000): 1,000 devices are about 1.7 MB in 36 kept messages. Boxes go into
  messages by size as well as count. lib/circles/circle_keys.dart, lib/net/net.dart (the setting reaches circles);
  test/circle_keys_test.dart ("post-quantum"); docs/POST_QUANTUM.md ("Circles"), docs/FORWARD_SECRECY.md.
- **No old-sealed copies for builds from before forward secrecy, from 2026-12-20** (not yet released, 2026-12-06).
  Matt: "Turn them on" (D9, through Crypto Plugin), then picked "2026-12-20" (through General).
  `ForwardSecrecy.oldBuildsCopiedUntil`: from the start of 2026-12-20, UTC, an account with a build from before
  2026-11-22 beside newer devices no longer gets an old-sealed copy of everything for a week, a copy the long-term keys
  open, so a copied device's key no longer reads it forever. That old build reads nothing new sent
  to the account until it updates; what it sends is still read. Still old-sealed, as before: everything to a device that
  said `nofs` (an iPhone before its first unlock) until it offers a prekey, everything to an account none of whose
  devices has offered one, acks, `fsk`, and data texts by SMS. lib/net/forward_secrecy.dart; test/forward_secrecy_test.dart;
  docs/FORWARD_SECRECY.md.
- **A circle's Files spaces under its keys, switched on** (not yet released, 2026-12-06). Matt: "Turn them on" (D10
  and D9, through Crypto Plugin). `CircleKeys.files` on: in a circle's Files space each entry (and so each file's own
  key and small picture) is sealed under the circle's newest key, so someone put out, who still holds the seed, can't
  open files added after. Builds from before 0.13.23 stop seeing files added there by updated devices once the circle
  has a key, until they update; files from before stay readable, and what they upload is still read. lib/circles/
  circle_keys.dart; test/files_space_test.dart checks it on as it ships, with off still covered; docs/FORWARD_SECRECY.md.
- **A new key each week in circles, switched on** (not yet released, 2026-12-06). Matt: "Turn on B5". `CircleKeys.renews`
  on: the device of a circle's owner or an admin, online with its room open, makes the circle a new key once the newest
  is a week old (14 days past 2,000 member devices, 30 past 10,000) and something has been said under it, so a copy of
  a member's device reads a circle for at most about two weeks. Builds from before circle keys took part (2026-11-26)
  stop reading every circle where anything is said within about a week, until they update. lib/circles/circle_keys.dart;
  test/circle_keys_test.dart covers it on as it ships and off; docs/FORWARD_SECRECY.md.
- **The relay notices a device not on its account's list, stage 1** (relay c0d67d1, pushed and deployed to the box,
  2026-12-06; Matt: "Push and deploy A3", "Yes, push A3"). Matt, of the gap "Keys heal after a device is broken into", A3 stage 1 ("Start any
  remaining work now"). A copied phone can sign in to the hub as one more device of its identity under a device name
  of its own. The hub now notices a connection sending under a name whose account lists its devices' hub names, from
  a device the list doesn't have: one log line a day each (first 8 hex of the name and device, and a count), the last
  1,000 kept in memory; nothing refused. relay/lib/hub.dart (`unlistedDevices`, `_noteUnlisted`), relay/lib/accounts.dart
  (`listsDevice`, `generation`); relay/test/accounts_test.dart; relay/README.md; docs/FORWARD_SECRECY.md.
- **A circle's Files spaces under its keys, built and switched off** (not yet released, 2026-12-06). Matt, of the gap
  "Keys heal after a device is broken into", D10 ("Start any remaining work now"). Each file's own key and its small
  picture travel in its log entry; with `CircleKeys.files` on, a circle's Files space seals those entries under the
  circle's newest key (purpose `files`), so someone put out, who still holds the seed, can't open what is added after.
  Every build with this reads entries under any of the circle's keys, old ones too, or the old way, so files from
  before a new key stay readable; a device told of a newer key than it holds reads the log no further until the key
  comes, and writes nothing meanwhile ("Waiting for keys…"); an entry under a key no signed manifest names is skipped,
  so nobody can stop the list with one. Ships off because builds from before can't open such entries: Matt's call to
  switch on. lib/circles/circle_keys.dart (`files`), lib/files/files_store.dart (_sealEntry, _openEntry,
  FilesSpace.waitingForKey); tests in files_space_test ("in a circle, under its keys"); docs/FORWARD_SECRECY.md ("Files
  spaces").
- **Renew this circle's key** (not yet released, 2026-12-06). Matt, of the gap "Keys heal after a device is broken
  into", B6 ("Start any remaining work now"). A circle's owner and admins have it on the circle's Overview: pressed, a
  new key is made at once and handed sealed to every member's device that may have it, so a copy of an old key (a
  device that was taken, someone removed) reads nothing said after. Uses B5's machinery but not its switch: a press
  always makes one (`CircleKeys.makes` only). One at a time per circle, shared with the schedule. An admin whose roles
  don't change the circle still sees the Overview for it. Six new phrases in every language. lib/circles/circles.dart
  (mayRenewKey, renewingKey, renewKeyNow), lib/ui/circles/circle_settings.dart (CircleRenewKeySection); tests in
  circle_keys_test and circle_settings_test (right to left in ar, fa, he, ur); docs/FORWARD_SECRECY.md ("Renew this
  circle's key").
- **A new key for the Mac's link to the phone each connection** (not yet released, 2026-12-06). Matt, of the gap
  "Keys heal after a device is broken into", D7 ("Start any remaining work now"). The key a Mac and its phone were
  paired under never changed, so a copy of it passed for the Mac until they were paired again. Each connection with a
  phone that can now makes the key the next one is made under, kept by both: the phone holds it beside the old one
  until the Mac says it kept it (`rekeyed`), and a hello naming no key gets the pairing's own only while the two never
  changed it. The pairing's id, relay channel, code and the Mac's cache stay on the pairing's own key. Old phones and
  old Macs go on as before (`"r": 1` beside `"v": 1`). lib/desktop/link/crypto.dart, session.dart, link.dart,
  lib/desktop/store.dart; android DeskCrypto.kt, DeskSession.kt (DeskLinks), Desk.kt; tool/desk_vectors.mjs and
  test/desk_vectors.json; tests in desk_crypto_test, desk_link_test, DeskCryptoTest.kt, DeskSessionTest.kt;
  docs/desktop.md ("A new key each connection"), docs/FORWARD_SECRECY.md.
- **A friend's new device said in their conversation** (not yet released, 2026-12-06). Matt, of the gap "Keys heal
  after a device is broken into": "Yes, A2 next". Whoever copies a phone can connect as one more device of its account,
  and friends' apps sealed to it without a word. Each app now keeps the device names each friend's account offers
  prekeys under, and when one not seen before appears it says so quietly in that conversation: "Maya's account has a
  new device", folded within a day ("… 2 new devices"), and where the conversation has a safety number, pressed to
  compare it. Nothing is said in the first day an account is heard from (this build's first day included), for a device
  that may be an old build updated, or for one restored from the backup of a device of the account's own, which now
  says which it replaced (`r`) for 30 days; those two are held and said if the device they may be is still in use.
  lib/friends/friend_devices.dart, lib/net/forward_secrecy.dart (onDevice, FsBundle.replaces), lib/net/net.dart,
  lib/people.dart, lib/ui/thread.dart; test/friend_devices_test.dart; docs/FORWARD_SECRECY.md ("A friend's new
  device"). Three phrases in every language.
- **Uplink 0.13.22** (2026-12-06). Matt: "Release a new version to test the fix", then "Updates go direct". Carries
  updates fetched outside Tor or a hop with relay pings through it (47d656be; profiled, 0.13.21 came down through Arti at
  about 500 KB/s), the relay map over the world's land at the top of Routes (6d1648fb), the official relays as one network for names
  with relabelled friends' conversations joined (31727406; Matt, "Fix it, then release"), relays added by hand
  (a452ecef), quotes' bars painted (09b3f390) and smaller dots in the conversation list (06113ff8).
- **Uplink 0.13.21** (2026-12-06). Matt: "after you commit build and tag a new release". Carries prekeys made every 6
  hours (ff9a464c) with the site's comparison saying Partly for keys healing, the backend at deepspaceshipping.co with
  the relay pill on the Mac and the relays' web on Routes (118c6fb5), and status dots twice as big (aa1f43c9).
- **A new one-to-one prekey every 6 hours** (not yet released, 2026-12-05). Matt, of the gap "Keys heal after a device
  is broken into": "Yes, D8 next". A device made a new prekey once a day; it now makes one every 6 hours, as it sends
  something. So someone who copied a device's secrets and then only keeps its packets reads what friends seal to it
  for 6 hours of talking at most, until they hear of the next one, not a day. At most 153 prekeys are kept over the 38
  days, under 37 KB with their ML-KEM seeds (it was about 9 KB), and the ML-KEM key goes to each friend talked with
  four times a day until held, about 6 KB more a day. Nothing else assumed a day: prekeys travel inside envelopes, and
  the relay keeps no announcement of them. lib/net/forward_secrecy.dart (rotateEvery); test/forward_secrecy_test.dart;
  docs/FORWARD_SECRECY.md, docs/POST_QUANTUM.md.
- **A circle's key made anew each week, switched off** (not yet released, 2026-12-05). Matt, of the gap "Keys heal
  after a device is broken into": "Yes, B5 next". Behind `CircleKeys.renews`, which ships off, staged as `makes` was;
  switching it on is Matt's call. With it on, the device of a circle's owner or an admin makes the circle a new key
  once its newest is 7 days old and a message has been said in its spaces since. It is 14 days past 2,000 member
  devices and 30 past 10,000. The owner and admins take turns an hour apart, and two at once settle as any two do. The
  key goes out as a ban's does, so a device that was away asks for it. 1,000 members with 2 devices each cost about
  480 KB on the relay a week, and the boxes are made off the screens' isolate. Builds from before `enabled` stop
  reading every active circle within a week. lib/circles/circle_keys.dart (renewDue, noteSaid),
  lib/circles/circles.dart (lookRenewKeys), lib/voice/hangout.dart; test/circle_keys_test.dart;
  docs/FORWARD_SECRECY.md ("A new key each week").
- **A circle inbox made anew each week** (not yet released, 2026-12-05). Matt, of the gap "Keys heal after a device is
  broken into": "Yes, B4 next". Whoever copies a device holds its circle inbox, and every key a circle made after was
  boxed to it too, until the device signed out. A device now makes a new inbox once its own is 7 days old. It checks
  as circles start and every 6 hours, and says the new inbox in every circle's room at once, where it takes the old
  one's place, so keys made after are boxed to it alone. The old one is kept 38 days for boxes still on their way.
  Nothing changes on the wire. lib/circles/circle_keys.dart (renewInbox), lib/circles/circles.dart;
  test/circle_keys_test.dart; docs/FORWARD_SECRECY.md ("Inboxes").
- **The relay reached again** (0.13.19, 2026-12-05). Matt: "No users are online in the community and sending messages
  to it or to others on the platform are always saying the following error", then "no phones can connect either".
  dart:io's WebSocket hands the app's connection factory (installed since 0.13.15 to hide a device's address) a
  `wss://` relay as port 0, and it was dialled as 0: every app failed at once. `Tunnel.portOf` gives the scheme's port
  (919cb1cc).
- **Uplink 0.13.20** (2026-12-06). Matt: "Can you deploy all of this and commit and release". Carries Settings › Routes
  as one short page (6cce4bd1), ML-KEM-768 about 25 times faster on its own Keccak (4d68c512, fb00552d), the weekly
  circle inbox (4bb26185), smaller status dots (dde58aaa) and the Mac's Tor bubble matching Mask my IP (cabf30ae).
- **A device that isn't on your list** (not yet released, 2026-12-05). Matt, of the gap "Keys heal after a device is
  broken into": "Start with A1". Whoever copies a device holds the account's words and identity key, and can sign in to
  the hub as a device the account's list never shows. Each device that keeps the words now compares the devices it
  hears prekeys from, in the account's own copies, with the list's hub names. It warns of one that isn't listed, isn't
  the computer linked to the phone and wasn't marked as the person's own, if it was first heard from at least 6 hours
  ago and has made a newer prekey since. The warning is a notification on Android, a row in Settings › Me, and a "Not
  on your list" section on the devices page with "It's mine". A copy that never sends its own account a copy isn't
  heard. lib/account/strangers.dart, test/strangers_test.dart; docs/FORWARD_SECRECY.md ("A device that isn't on your
  list", and keepFor of 38 days and circle keys at a ban corrected there).
- **A space's month, on the relay and on the device** (0.13.18, 2026-12-05). Matt: "cache messages for up to 30 days
  on the relay so circles and spaces don't loose messages", then "Deploy, then files". The relay keeps a month of each
  room on its disk and hands a joining device only what came since it last joined (`after`; 8f0d9fa1, deployed); a
  device keeps each space's messages in a file of its own, up to 5,000 and a month, where it kept the newest 300 in its
  choices, and a space it holds nothing of asks the relay for all of it (lib/voice/space_history.dart; ad319914).
- **Post-quantum encryption, Settings › Security, and the site's comparison** (0.13.17, 2026-12-05). Matt: "Design it
  and offer it in settings as an encryption method explain the extra cost", then "add a security section in the app to
  configure all this in settings", "write the dart implementation for native MLKEM" and "update the website to include
  these new ML standards". Settings › Security › Encryption method seals forward-secret packets with ML-KEM-768 beside
  P-256 (`fs_pq`, docs/POST_QUANTUM.md; lib/net/ml_kem.dart, lib/ui/post_quantum.dart; fc53e44f), done in the Rust core
  by libcrux where it is there and in Dart in a browser and on an iPhone (native/p2p/src/mlkem.rs,
  lib/net/ml_kem_native.dart; 82104980). The site's Security section names ML-KEM-768 and ECDSA P-256, says where
  Uplink goes further than Signal and where Signal is ahead, and compares it with six apps (site/index.html #compare;
  01ad93f2). Also from General: nameplates drawn once a moment (c90e43c2), a space's messages kept until the room is
  joined (1c43f028), and keys kept 38 days with a 30-day first catch-up (8bfbac64; the relay's own month is committed
  there but not yet deployed, so the box still holds a week).
- **Claude in threads, and the phone's own messages on the computer** (0.13.16, 2026-12-04). Matt: "Habe Claude reply
  to Claude messages in a thread" and "a lot of messages we send on phone are lost on desktop". Claude answers in the
  question's thread; a computer handed the account by its phone is handed the account's copies key too, and copies no
  route took wait and go again (51f75ac9). Still open: the relay holds a name's frames only while none of its devices is
  connected, so a closed computer misses copies sent while the phone is online.
- **Tor and the relay hop, satellite.im, call views and Mac call sound** (0.13.15, 2026-12-04). Matt: "commit and release
  a new version with tor". Mask my IP address › Hide it from your relay too goes through Tor (Arti, native/p2p/src/tor.rs;
  lib/net/tunnel/) or another relay's /hop (relay/lib/hop.dart); usage and wallet lookups go through the relay (/usage,
  /chain) and no Google STUN is asked (e84afd50). Everything moved to satellite.im, gogho.st still answering old copies
  (f735c694; relay, Caddy and web app deployed before the release, GHOST_HUB_NAMES left unset so v2 stays off). Also:
  call layouts and a view button (call-screen), Mac echo cancelling and 48 kHz (aa65dd22), headset notices (f4161b7e),
  Settings › Plugins and Archive at the foot of Messages (1e5f1ec4), the hover bar by the bubble (c156bcca).
- **Mask my IP address, and link previews through the relay** (0.13.14, 2026-12-04). Matt: "Close the link preview
  gap" and a mask "even to friends through the relay". The relay's `/peek` (relay/lib/peek.dart) fetches a link's page
  and picture for the app, public internet only, so a link in a chat no longer hands its sender the reader's address
  (lib/plugins/embeds.dart). `Net.masked` (lib/ui/ip_mask.dart) is "Only through link helpers" under a plain name:
  Settings › Privacy and a "Not masked" bubble on the Mac's title strip.
- **A circle's new key on a removal, and the rail's round marks** (0.13.13, 2026-12-04). GMFB-26 step 3:
  `CircleKeys.makes` is on (lib/circles/circle_keys.dart; Matt: "switch on next release"), so a ban or kick makes the
  circle a new key boxed to the members' devices; builds from before `enabled` (2026-11-26) are locked out of a circle
  at its first removal. Files spaces under epochs are the step left (docs/FORWARD_SECRECY.md). Uplink's own look draws
  the rail's marks round with a glacier-border ring, and no line round a circle's face (lib/ui/nav_bar.dart,
  lib/ui/nav_rail.dart); the accent bars of quotes and mentions follow the reading direction (lib/ui/flat_line.dart).
- **tintin's second batch, and the day's fixes from every session** (0.13.12, 2026-12-04). GMFB 109, 115, 123, 124,
  127–140 as tintin and Matt reported them and Matt answered each: a message's hover bar with a pencil and Up to edit
  (lib/ui/message_hover_bar.dart, GMFB-127/137); a circle's list arranged by mouse drag, groupings that stand empty in
  the manifest's extra 'gp' (lib/ui/circles/circle_drag.dart, lib/circles/circles.dart, GMFB-139); right-click menus at
  the pointer (lib/ui/common.dart RightClick, showChoices, GMFB-140); one pinned message per space (GMFB-134); thread
  cards (GMFB-135); music activity (GMFB-124); emoticons (GMFB-128); Android notification actions (GMFB-133); held
  profile and receipt pushes no longer counted as messages (relay/lib/hub.dart, GMFB-132); a caller's address kept
  from strangers (GMFB-123). With them, main's own: a Mac lets go of a muted microphone after five seconds
  (lib/voice/rtc.dart), thread replies read with their space (lib/voice/channels.dart), the members aside resizable,
  mirrored drag handles and dividers, larger presence dots, nameplate sizes in the members list, rail edges and the
  conversation list's cards under Graphite.
- **tintin's feedback batch, and two looks fewer** (0.13.11, 2026-12-03). GMFB 96–126 as tintin reported them and
  Matt answered each: downloads read lots of 16 × 256 KB by Range a few at a time (lib/files/files_store.dart,
  GMFB-116); a call no longer ducks other apps (macos/Runner/VoiceFx.swift, windows/runner/ducking.cpp, GMFB-117);
  no "New message" for one's own sends or while a computer is signed in (relay/lib/hub.dart, HubPeek.kt, GMFB-118/119);
  a circle's settings show a member only what they may change (lib/ui/circles/circle_settings.dart, GMFB-120);
  downloads by Uplink's name (tool/deploy-site.mjs rewrites, GMFB-121); a circle opened on a wide window shows its
  Members aside (lib/ui/shell.dart, GMFB-125); reactions outside DMs are pills again (lib/ui/reaction_stickers.dart's
  ReactionChips). Dial-Up and Runestone are taken out (Matt: "Remove dial up and runestone"): lib/looks.dart offers
  Uplink and Sharp, and a kept dialup or runestone opens in Uplink.
- **Graphite: a softer dark theme, the side told apart by its tones** (0.13.10, 2026-12-03). Uplink's own look is
  graphite rather than black (assets/css/ink.css: the page #171717, cards #212121; an off-white #f8f8f8 in the light).
  The rail (#0a0a0a) and the list beside an open page (#101010) are panels of their own tone with a line beside the
  rail (`.app-side`, `.app-rail`, stamped by lib/ui/shell.dart). The conversation list and Settings' list beside its
  page are ruled rows running the side's width, the one open filled and barred in the ink at its start
  (`--app-rows: rule`); the rail's marks have no rings, the page shown a soft fill (`--app-rail-marks: plain`);
  toggles are a grey tone unless a bubble colour is chosen (lib/accent.dart lays it over them); corners at 0.75 where
  no rounding is chosen. Chosen from three options (Matt: "Graphite and green looks great but I'd like to use white
  for the green accents instead", then "Make graphite just a bit darker"). Every other look is unchanged.
- **Deal rooms, Stardust for running a relay, the Wallet on Base and Solana, replies and Notes to self** (0.13.9,
  2026-12-03). A Files space's file or folder is shared as a link anyone opens in a browser at gogho.st/d/
  (lib/files/deal_link.dart, lib/ui/files_space/deal_room.dart, relay/lib/shares.dart, site/d/): sealed with a key
  kept after the #, running out or turned off, with a watermark, downloads on or off and each view recorded, sealed,
  for whoever shared it. A relay of one's own linked with Uplink's can be claimed for Stardust (relay/lib/rewards.dart,
  lib/ui/community_relays.dart); Uplink's relay pays only once GHOST_REWARDS=1 is in its settings, and until then the
  app says it doesn't pay for relays yet. The Wallet sends ETH, SOL and USDC on Base and Solana (lib/wallet/solana.dart).
  Replies in conversations with people (GMFB-93), Notes to self (GMFB-88), and pictures drawn large with Copy and Save
  (GMFB-92). gogho.st reports its visits to PostHog (site/stats.js, the Marketing site dashboard).
- **Share feedback over the compose box, Block in one step, a sidebar toggle, and a Human check fix** (0.13.8,
  2026-12-03). After five messages sent, a strip tucked behind the top of the compose box says Help us improve Uplink,
  with Share feedback and a cross, gone for good once pressed either way. An App Store build for the iPhone and iPad
  (lib/store_build.dart, tool/build-ios-store.sh, docs/app-store.md) leaves out what App Review turns down; on every
  build, Block is one step on an Uplink person's card, in a friend's conversation settings and in Contacts, with
  Unblock in Settings › Blocked. On a computer, a sidebar toggle in the title strip puts the list away beside what is
  open, as Cmd/Ctrl+\ does. The Human check (lib/inbox/human_check.dart) holds a chat whose newest message is a check
  sent from another device, where it was taken for a conversation the person began and let into Messages and its
  notifications (Matt: "check messages are making it through to the sidebar and message notifications yet it's
  counting the messages the bot sends as verified"); chats let in that way are held again. The Star Spine's spine
  starts square at the core's middle from level 3.
- **Profile effects over the whole card, and the Star Spine's spine cut angular** (0.13.7, 2026-12-03; Matt: "the
  profile popup effects don't stretch to fit the full frame, also on the spine profile frame the wings should be behind
  the hexagon not the spine, also make the top and bottom of the spine angular instead of rounded and make it stop
  short of the bottom by 33%"). `showProfile` (lib/ui/profile_card.dart) lays the profile effect over the whole sheet,
  inside its edge and under the frame, where it was over the card alone and stopped above the choices. Star Spine
  (lib/ui/name_tag_profile_frames.dart) draws its spine as `starSpineShape`: straight down the card's left edge from the
  band's top to two thirds of the card's height, both outer corners cut at 45°; its wings are drawn in the front pass
  over the spine and under the core, clipped off the card (`CardKit.outsideCard`) so they still sit behind it.
- **The Orbit set in the shop** (0.13.7, 2026-12-03). The Orbit frame round the picture and the Orbit plate behind the
  name (lib/ui/name_tag_profile_frames.dart, worn as `orbit-<level>-<wings>`, each in its own slot), sold apart for
  2,500 Stardust and then 500, 1,000, 1,500 and 2,500 a level, half the Galaxy plate's; the relay charges the same
  (`d:orbit` and `np:orbit` to their fifth levels, relay/lib/handles.dart): the galaxy ring or plate, its silver rails,
  the core (Prismatic or Moonfae, from level 3), the orbit circling it and the stars. The eight orbit avatar frames,
  each with a plate drawn to match, are on the picker page in tool/orbit_set.
- **One profile editor, and five fixes from the feedback board** (0.13.7, 2026-12-03). Editing your profile opens one
  editor (lib/ui/profile.dart, `openProfileEditor`): a window over the app on a computer and the whole screen on a
  phone, with the look picker beside it when wide enough. The blend strip says "Blend chat with:", your own circle
  first and the rest in a "{n} more" list (GMFB-86, lib/ui/circles/blend_ui.dart); a computer that reads no HEIC asks
  the phone for a JPEG over SMS (GMFB-87, HeicPicture.kt); messages are selectable by dragging on a computer, the
  highlight stronger (GMFB-89); Shift+Enter is a new line in every composer (GMFB-90, lib/ui/composer_box.dart); and
  reactions in groups, circles and spaces are drawn as the stickers direct messages have (GMFB-91).
- **The Star Spine profile frame, and frames drawn from code round the card** (0.13.6, 2026-12-03; Matt: "make profile
  frames based on these designs make 50 different iterations", "mix spine with starfield", then "Let's go with version
  54 and add it to the profile frames" and "commit and release it for the same prices as the others"). Profile frames
  can now be drawn from code (`NameStyle.frame`): `CardKit` (lib/ui/name_tag_profile_frames.dart) lays the avatar
  frames' parts, the Galaxy plate's own, along a card's edges and round its corners, and `CardFrame`
  (lib/ui/cosmetics_ui.dart) draws a coded frame's back behind the card and its front over it (`CodedCardFrame`), out
  past its edges by `CardFrame.reachOf`. Star Spine (the catalog's `star-spine`, worn as `star-spine-<level>-<wings>`)
  is sold for 5,000 Stardust and then 1,000, 2,000, 3,000 and 5,000 a level, as the Galaxy plate and the Lotus, the relay
  charging the same (`fr:star-spine` to `fr:star-spine-5`): the galaxy down the card's left edge, then its band round
  the whole card, the core at the spine's top (the wings chosen from here), the wings rising from it, and the stars. The
  shop has a Profile frames section, each level drawn on a small card. The 56 candidates and their picker page are in
  tool/profile_frames.
- **The Lotus frame: a profile picture border that levels up** (0.13.5, 2026-12-03; Matt: "spend some time making a few
  avatar frames that match the style of the new galaxy name tag with the wings", then, from the candidates, "finish the
  lotus animations for both wing types and deploy with the same pricing as the nametag"). Lotus Bloom, built from the
  Galaxy plate's own parts round the picture (lib/ui/name_tag_avatar_frames.dart: `lotusFrameOf`, `LotusDecoration`),
  is sold as a decoration (the catalog's `lotus`, `NameStyle.frame`) for 5,000 Stardust, then 1,000, 2,000, 3,000 and
  5,000 a level, the relay charging the same (`Handles.itemPrices`, `d:lotus` to `d:lotus-5`, in order). Level 1 is a
  galaxy cradle under the chin, 2 adds its silver rail, 3 the core (Moonfae's orb or Prismatic's hub, the wings chosen
  from here), 4 two pairs of wings opening from under the chin, 5 the stars. It is worn as `lotus-<level>-<wings>`;
  `DressedFace` draws its wings and cradle behind the face and the rest over it, on the app's clock where motion is
  welcome. The shop draws each level round your face (`_Levels`), and a decoration's preview shows it as you wear it.
  The other candidates (141 of them) and their picker page are in tool/avatar_frames.
- **A profile's look: on its card, round all of it, and on every device** (0.13.4, 2026-12-03; Matt: "The nametag doesn't
  show up when looking at a profile also when switching devices I have to re apply cosmetics to the profile it should
  save to the relay, lastly the alpha frame doesn't cover the whole user profile frame", then "also always show avatar
  frames unless disabled in apperance", "bump the size of profile pictures a bit in spaces and the sidebar user list",
  "increase the size of the badges like team uplink next to nametags"). The profile card (lib/ui/profile_card.dart)
  draws the worn nameplate in the name effect's place, and `showChoices(frame:)` (lib/ui/common.dart) puts the card's
  frame round the whole sheet, outside its rounded clip. `Me.syncOwnWords` keeps the profile's words part (what it wears
  among them, and `ch`, what was chosen about a piece) with its time in the account's sealed slot on the relay (the
  `curl-keep` blob, beside the sign-ins and plugins, under `profile`), read and written by Buddies a little after
  starting, every five minutes and after a change; newer there is taken (`takeOwn`), newer here is written. `ChatFace`
  (lib/ui/hangout_screen.dart) draws the decoration always unless `chat_picture_frames` is off (Settings › Appearance ›
  Profile picture borders in chats), then on hover as GMFB-83 had it. The chat's plate is 0.72 of the name's size;
  faces in a space's chat (FlatLine 2.5rem, bubbles 2rem), its members lists and the sidebar's people are a few points
  larger, and the badge by a name 19 in a channel's lines.

- **The chat's nameplate, smaller and nearer the face** (0.13.2, 2026-12-03; Matt: "shrink the nameplate just a bit
  and also add a bit more padding justify it to the left more so the wings can almost cut into the profile picture").
  In `FlatLine` (lib/ui/flat_line.dart) a plate that stands out (`NameTag.standsOutOf`: a signature plate, one with
  effects, or a metal, flat, neon, block or sticker look) is drawn at 0.88 of the name's size with room above and below,
  and the header is moved left by the plate's wing room (`NameTag.leftRoomOf`), kept clear of the face; left to right
  only. Light plates (Brackets, Squiggle) keep the name's size and place. The bubble header in
  lib/ui/hangout_screen.dart gets the same room. test/flat_line_name_test.dart measures the wings against the face.
  0.13.3 drew it at 0.8 in place of 0.88 (Matt, seeing 0.13.2: "This is almost perfect let's draw it a bit smaller
  still").

- **The Galaxy nameplate, with levels** (0.13.1, 2026-12-02; Matt: "Also we should only have the bracket squiggle and
  this new nameplate not 60 of them", "The plate should also show in spaces chats"). Designed in the Nameplate Builder
  artifact (tool/nameplates/site, frames by tool/nameplates/render_test.dart). `galaxyNameplateOf` in
  lib/ui/name_tag_galaxy.dart reads a worn id `galaxy-<level>-<wings>-<frame>`; the panel is shaders/plates/plate.frag.
  A `Cosmetic` may have `levels` (each bought in turn as `np:galaxy-<n>`, the relay's `_before` refusing one out of
  order) and `choices` (wings from level 3, frame), kept per piece by `Me.choicesFor`; `Me.wornIdOf` is the id worn.
  `LevelPanel` in lib/ui/cosmetics_picker.dart and `_Levels` in lib/ui/shop_page.dart show and buy the levels. The
  other sixty plates are `retired`: not in the shop, not priced by the relay's `itemPrices`, still drawn for those who
  hold them. `FlatLine.nameplate` and the bubble header in lib/ui/hangout_screen.dart draw the sender's plate (from
  `room.present`) over their messages. Every plate's motion repeats in `plateLoop` (10 s).

- **Your look, beside the profile** (0.13.0, 2026-12-02; Matt: "update the profile page editing to include an aside
  to change things like the frames and nameplates and other profile decorations without having to go to the store").
  `LookAside` in lib/ui/cosmetics_picker.dart, opened by `ProfileScreen` as it opens (`openLookAside`) in the shell's
  aside where the window is wide (`threadPlaceOf` is `aside`). A section per worn kind in `LookAside.order`, each a
  grid of None, the banner picture of your own, and the pieces `openTo` what you hold; a press wears it (`wear`,
  `wearBanner`). A kind's row on the page scrolls the aside to its section instead of pushing the picker; on a phone
  the rows push `CosmeticPickerScreen` as before. "More in the shop" when any piece is still locked. The aside goes
  with the page, as every shell aside does.

- **Nameplates** (0.13.0, 2026-12-02; Matt's direction: game-signature plates, distinctly Uplink's). A new
  `CosmeticKind.nameplate` (`np` on the wire, priced by the relay): a plate drawn from code behind the name
  (lib/ui/name_tags.dart), so it fits any name. Twenty with a medallion fused to the left end bearing an emblem
  (vector art from tool/name_tags/generate.py), twenty slim ones with a narrow fin, tab or rank chip instead, and
  twenty bare ones; a frame, a glossed panel (carbon fibre, circuit traces, candy stripes among them) and an effect
  round it. 500 Stardust each; worn from Profile › Look and drawn in a circle's members list.

- **Four fixes Claude made from the chat, landed** (0.12.99, 2026-12-02; Matt: "Make sure all sessions work is
  committed and released"). They sat on `claude/fix-…` branches, never on main.
  - **Larger emoji-only messages**: `_Bubble` in lib/ui/thread.dart draws them at 5rem and 4rem.
  - **A friends group's typing line names the person**: `_typistName` there uses the member's own name, not
    `GroupMember.label`, which is "You" for this person's other devices.
  - **In a space you don't see yourself typing**: `TypingLine.me` (lib/typing.dart) leaves out this device's id; given
    once, in the shared `SpaceComposer`, after the thread work moved the composer there.
  - **The contacts button shows a pair of people**: lib/ui/shell.dart.
  - **Not landed**: `claude/fix-4546ec`'s threads in a space. The thread work below covers it, all but its "Also
    send to #channel" toggle.

- **Threads beside the chat, written in the chat's own composer, and Slack's, Google Chat's and Matrix's carried**
  (0.12.99, 2026-12-02; Matt: "I'd like you to look into bettering threads in the app,
  make threads have an aside when clicking on them to view them, and support threads from other app integrations
  like slack", and of the first cut's reply box: "the threads compose should use the same one as the main chat not
  this custom one").
  - **Where a thread opens** (`threadPlaceOf`, lib/ui/thread_aside.dart). In a wide window, the frame's aside at the
    window's end, the whole height of the window, where a circle's members are shown (`AppShellState.openAside`,
    `ShellAside`, lib/ui/shell.dart): one thing at a time, so the members and a thread take each other's place; it
    belongs to the page in the pane and goes with it; beside the page where the pane is 600 wide, in the page's place
    where it is narrower, put away by its cross or Back. On a phone a thread is a page of its own. With no frame
    round the chat (the web's own, a test of one screen), a panel beside the chat (`BesideThread`). The line of the
    thread that is open is drawn held down (`ThreadLine.open`).
  - **A space's thread** (lib/ui/space_thread.dart). Its replies are drawn as the chat draws a message (`SpaceLine`):
    files, reactions, mentions and edits with them, and your own reply changed or deleted there. The message the
    thread hangs from is not changed or deleted from its thread.
  - **One composer for a chat and its threads.** `SpaceComposer` (lib/ui/hangout_screen.dart) is the space chat's
    composer taken out of its page, and what its thread is written in (`thread:`): files, stickers and voice messages
    go into the thread (`HangoutRoom.sendFiles(thread:)`, `OutgoingMessage.thread`; one on its way is drawn in its
    thread, `SpaceGoing`), with emoji, mentions, editing and slow mode as in the chat. A poll and a message for later
    stay the chat's own. `InboxComposer` (lib/ui/inbox_ui.dart) is a network chat's and its thread's: a network's
    thread takes words alone from here, so +, stickers and the microphone are greyed out there.
  - **Other networks' threads** (`InboxThreads`, lib/inbox/threads.dart; `InboxMessage.thread`, and on
    `InboxNetwork`: `hasThreads`, `threadsIn`, `replyInThread`, `replyIsThread`). A thread's replies are kept off the
    chat, under an "N replies" line that opens the same aside (lib/ui/inbox_thread.dart), and Reply in thread sends
    into the thread on the network. A reply whose first message is not held stays in the chat; a reply to a reply
    joins the thread above it; no message is shown twice or lost. **Slack:** its helper says a thread's reply as a
    quote of the thread's first message, read back here as the thread (`HelperService.threads`); a reply also sent to
    the channel shows in its thread alone. **Google Chat:** threads in spaces and groups. **Matrix:** m.thread,
    through its helper (sidecar/matrix: `thread` on a message and on `send`, the thread's newest message going with
    it for clients that show no threads); a reply and a thread are two things there, and both are offered.
  - **Not yet:** Discord's threads (channels of their own) and Telegram's topics; files into a network's thread;
    Dial-Up's transcript, which shows a thread's replies in line. Nothing was tried against a real Slack workspace
    or Matrix server: the tests are against stand-ins.
  - Tests: inbox_threads_test, inbox_thread_ui_test, space_thread_test, inbox_matrix_test, inbox_account_helper_test,
    inbox_google_chat_test, hangout_test; sidecar/matrix/main_test.go (`go test -tags goolm`).

- **Back and Forward in the window** (0.12.98, 2026-12-02; Matt: "add forward and back arrows to the titlebar
  section on the app and fully wire the navigation functionality"). `NavHistory` (lib/ui/nav_history.dart) keeps the
  places the frame has shown, the newest 100, as a browser keeps its pages: the list's place (the conversations, the
  Archive, a circle, Settings or the Marketplace at a section) with the page open in the pane, and going somewhere
  new from the middle forgets what was ahead. The frame (lib/ui/shell.dart) writes it as its two Navigators change
  and goes where it says. Back first closes whatever is open over the place (a drawer, a page over the whole
  window: `DeskTitleBar.watch`). The arrows are in the Mac's title strip after the window's three buttons
  (lib/desktop/ui/desk_title_bar.dart), each lit only while it has somewhere to go; on every computer the same is
  on Cmd or Ctrl with [ and ] (`KeyCommand.back`, `forward`, in Settings › Keyboard shortcuts) and a mouse's side
  buttons. Test: nav_history_test.

- **Usage events, reworked: nothing lost, new installs known, every page named** (0.12.98, 2026-12-02; Matt: "revamp
  the posthog analytics to be more detailed and reliable right now it's hard to tell which page people are going to
  and it seems flakey with it picking up new users, do a deep audit of what we have and try to have way more detailed
  tracking and also update the dashboards"). All of it is lib/analytics/analytics.dart; what is sent and what never
  is, is at its top and on the docs' Privacy page. The switch is still Settings › Share usage. What the audit found,
  each fixed:
  - **Events were held only in memory**, for up to fifteen seconds: an app closed sooner, or offline, sent nothing,
    and a lost `$identify` left an install and its username two people for good. They are kept on the device now
    (`analytics_queue`, the newest 500) until PostHog has them, each with an id of its own so one sent twice counts
    once, and with when the batch left so a device's wrong clock is corrected. A batch PostHog refuses is dropped
    (it was sent again for ever, with everything behind it); any other failure is tried again, 15 seconds doubling
    to ten minutes. Who someone is and that they came go within two seconds, and the tie from an install to its
    username is sent again at the next start until it has gone once.
  - **A new install says so** (`app_installed`, once, with its first version and platform), and an update
    (`app_updated`). Before, a new person was only ever inferred.
  - **Every page opened in the frame's pane was `_PanePage`**, since 0.12.51 wrapped them in one: a conversation, a
    circle's space and each section of Settings alike (1,041 of the 4,476 page views PostHog had). Pages name
    themselves (`UsagePage`: `conversation/friend`, `circle/space/voice`, `settings/privacy`; 87 of them), the
    frame's two Navigators are layers of their own (`UsageLayer`), and what stands in the app's place with no route
    coming or going names itself too (`UsageScreen`: the welcome, each step of the walkthrough and of making an
    account, the list's tabs). A browser's build keeps no class names, so nothing leans on them any more.
  - **A menu or sheet was a page**, and once it closed every press was filed under the frame. It is its own event
    (`sheet_opened`), the page under it stays the page, and a press says which sheet it was in.
  - **A press says which control**, not only which widget held it: the control's own name where that is one of the
    app's own words (`control: "_ComposerBar: Send"`), in English whatever language the app is in
    (`Words.englishOf`), checked against the app's phrase list so nothing anyone wrote can be sent. Wrappers that
    said nothing (`IconTap`, scrollbars) are passed by.
  - **Sign-up is a funnel**: `signup_tried`, `signup_stopped` (where and why), `username_refused` (taken, refused,
    unreachable), `account_created`, `signup_done`, `onboarding_done`, the username prompt shown and put off.
  - **More of what is done**: a call's length, screens shared, recordings finished, spaces made, invites, a folder
    synced, a phone paired, a search begun, messages on other networks by network, restart to update; sessions (a
    new one after half an hour), time on a page, the app put away and brought back; and errors on every platform as
    their kind and the line of the app's code, never their words (only the phone watched for them).
  - **A browser has never sent anything**: gogho.st/app's own content policy did not allow PostHog's address. The
    policy in tool/lib/web_site.mjs has it; the site's server takes it with its next deploy.
  - Tests: analytics_test (20), analytics_pages_test (the real frame). PostHog: two new dashboards (New users &
    sign-up, Health & sessions) and 21 insights added to the others.
- **Who reacted, on hover** (0.12.97, 2026-12-02; Matt: "hovering reactions for a half second should open a popover
  that shows who reacted"). `ReactionWhoHover` (lib/ui/reaction_stickers.dart) opens an `OverlayPortal` card above
  the reaction once the pointer has rested on it for 500 ms, and closes it when the pointer leaves. A bubble's stickers
  list every kind on the message; a channel's pill lists only its own. "You" comes first. Space chats name people with
  `_nameOf` (hangout_screen.dart), and texts with `_reactorName` (thread.dart: the contact, else the number). Another
  app's chat and the reactions Google Messages keeps don't say who, so nothing opens there. Test:
  space_reactions_test.

- **The list of conversations and what is read, reworked** (0.12.96, 2026-12-02; Matt: "Please rework the
  sidebar with recent messages and how messages are marked as read and sorted in the sidebar, on some devices read
  messages that were sent days ago remain on the top among other issues, do deep testing on this and get it enterprise
  ready"). The order is as it was (pinned, then unread, then newest: lib/ui/list_order.dart); what kept read
  conversations at the top is gone. Builds from before pass the marks over, so what is read is shared once every
  device has this one; Android's own store of texts and the other networks' own read state are as they were.
  - **A row is held only where it was read by pressing it in the list**, and let go two minutes after the list was
    last touched, never under a finger (`ListHold.readHere`, `due`, `down`). Every conversation that went from unread
    to read was held, one read on another device too, for as long as the app stayed in front: a Mac left open held
    them for days. The conversation open in front of the person is ordered as read, as it is drawn. Tests:
    list_order_test (with 2,300 rounds of made-up lists), list_stays_put_test.
  - **Read on one device is read on all**, for friends by username and for spaces. A conversation has a read mark,
    the time of the newest message read, that only moves forward (`ChatThread.readAt`, lib/standalone/chats.dart;
    `Voice.readUpTo`, lib/voice/channels.dart): marks in any order, any number of times, end the same on every device,
    and a conversation is unread exactly where something from the friend is newer than its mark. Devices tell each
    other as a mark moves (`Friends.readKind`, `mine-read`, gathered for 400 ms so Mark all read is one envelope),
    again when a route is back, and after the app was closed with one untold (`read_out`); a device catching up is
    told every mark, and each part of what it is handed says its conversation's (`ra`), so what was read nowhere is
    unread on it too. An answer sent from any device reads what came before it. A copy passed on between devices is
    unread only past the mark; what has just come from the friend is news, kept just after the mark where their clock
    runs behind (`_newsAt`). Tests: read_marks_test, read_sync_test.
  - **A device back within ten minutes of its last catching up asks again when its time comes** (`_askSince`,
    lib/friends/friends.dart). The asking was passed over, and a computer that slept for a moment and then stayed open
    never asked for what it had missed.
  - **A paired computer marks read with its phone away** (`LinkCalls`, lib/desktop/remote.dart): read at once, still
    read when the app opens again (`read_waiting`), and the phone told when it is back unless something newer came
    there meanwhile. It dropped the reading, and the conversation stood unread at the top. Test: desk_link_test.
  - **What is open is read only in front of the person** (`AppSeen.inFront`, lib/app_seen.dart): a conversation, a
    network's chat or a space left open behind another window, or on a phone put away, no longer marks what comes
    read, on this device and now every other; it is read on coming back. Test: read_in_front_test.

- **Security fixes from the Stage 1 baseline** (0.12.96, 2026-12-02; Matt, of the baseline's findings: "address
  any of these that you think are real or ugent"). Each was checked against this source first (the baseline read
  commit 4e2ade56, 154 commits back).
  - **Windows and Linux updates are signed.** They took any installer or .deb whose SHA-256 matched windows.json or
    linux.json from the same server, so whoever could change gogho.st's files could have every copy run their program,
    the .deb's as root. Now each file's version, build, SHA-256 and size are signed on the Mac that publishes them,
    with a release key that never leaves it (`~/.config/uplink/update-signing-key.pem`, made once by
    `node tool/update-key.mjs`), and the app believes only the public halves in `lib/desktop/update_keys.dart`
    (`UpdateSignature`, lib/desktop/updates.dart). An unsigned update is never brought down: the copy says to download
    it from the site. tool/release-windows.mjs and release-linux.mjs sign, and stop before building where the key is
    missing, open to other accounts, or not one the app lists. The Mac's Developer ID check and Android's own are
    unchanged. Tests: desk_update_signature_test (a signature made by the release scripts' Node code, checked by the
    app), desk_updates_linux_test.
  - **The extension keeps no sign-in on disk** (keys 0.2.3, `extension/src/ghost/held.ts`). Discord's and Slack's
    tokens were kept in chrome.storage.local for good, read even while signed out, and neither Sign out nor Forget let
    go of them; and to notice a change it wrote every synced service's cookie values to disk as they were. Now tokens
    are read only while signed in and kept in chrome.storage.session (memory), Sign out and Forget let go of them, a
    SHA-256 of the cookies stands in for them, and what 0.2.2 left is removed as the worker starts. Forget also stops
    the automatic re-sync, which used to sync a forgotten service again at its next cookie change. Test: held.test.ts.
  - **Secrets a computer keeps in files are its account's alone.** Where the Keychain doesn't hold them (Linux,
    Windows, a build for one Mac), the identity's key, the account's secrets and the app lock's record are written
    `0600` (`PrivateFiles.writeSync`, lib/desktop/private_files.dart), and the app's folder is closed (`chmod 700`)
    as the app opens (`DeskStore.closeFolder`), not at the first pairing or choice written. Test: private_files_test.
  - **Three helpers built by mistake are out of git**: Mac builds of the Discord, Slack and X helpers, committed in
    0.12.51 and shipped in nothing (releases build them from source); `.gitignore` names them.

- **Claude lands and releases its fixes** (0.12.95, 2026-12-02; Matt: "he doesn't ever commit the code to main so also
  have a command for him to go through all the worktrees and commit them to main"). In lib/circles/claude_fix.dart,
  "@Claude land" (`landAll`) commits what each `claude/fix-…` worktree left uncommitted, cherry-picks each branch's
  new changes (`git cherry`) onto main in a landing worktree of its own, and moves main with `merge --ff-only` where it
  is checked out, so the shared checkout's uncommitted files are never touched. Then it removes what landed; a branch
  that no longer applies is left alone and named. "@Claude release [version]" lands first, then runs Claude Code in a
  clean copy of main through the release recipe (`releasePromptFor`). It may run the release scripts and GitHub runs,
  but not push from the checkout; it has at least $50 and 3 hours. Tests: claude_circle_test (landing in a real git
  repository).

- **Three from the feedback board** (0.12.94, 2026-12-02; Matt: "work through any user feedback messages").
  - **GMFB-83, rings only on hover in a chat**: `ChatFace` (lib/ui/hangout_screen.dart) lays the sender's decoration
    over the face only while the pointer is over it; none on a phone in a chat. Test: shader_cosmetics_test.
  - **GMFB-84, a blend's circle joining and leaving over and over**: two host devices (one account's two Macs) each
    said the blend's list from the manifest they held, stamped with their own clock, and one behind the other left a
    circle out. `BlendRoster.version` (lib/circles/blend.dart) says the host manifest's version, which orders lists
    before their time; a device behind a held list says none (`_sayRoster`); a circle is noted gone only when the epoch
    rises (`_hold`). Test: blend_test.
  - **GMFB-85, unread on the app icon**: the Mac's dock badge came in 0.12.92; on Android each conversation's
    notification carries its unread count (`setNumber`, Notifier.kt), which numbering launchers add up.

- **Claude answers from one device, not one account** (0.12.93, 2026-12-01; Matt, of both his Macs answering every
  question after he moved the key: "I did that and it still didn't work"). An account is one identity on all its
  devices, so the answerer the circle named (`h`) was both Macs. `ClaudeHost.deviceId` (lib/circles/claude.dart) is
  an id each device makes and keeps in its own keychain; Answer from this device writes it as `hd`, Take Claude out
  clears it, and only the device it names answers, fixes and writes Claude's id (`isAnswerer`). A circle set up
  before names no device and answers from any of the account's devices, as before. Tests: claude_circle_test.

- **The Mac's dock badge, and Claude as Claude alone** (0.12.92, 2026-12-01; Matt asked in Uplink's general chat
  "@claude fix the notifications pill not showing up on the dock icon in mac showing the total amount of notifications
  in the app", then "Merge and release").
  - **The dock badge** (0301c01a, made by Claude from chat on branch claude/fix-53a2b9 and reviewed before merging):
    `MacPlatform.setBadge` (lib/desktop/platform.dart, `badge` on ghost_desktop/system in DeskChannels.swift) puts
    unread messages, circles and the archive on NSApp.dockTile, kept up from the shell (`_updateBadge`), sent only when
    the number changes.
  - **Claude as Claude alone** (d8723a3a): its own room is `bare` (lib/voice/hangout.dart), greeting with its name and
    no picture, look, status or game of the device owner's; and only the install the circle names to answer writes
    its Claude id (`ci`) into the manifest, so an install holding an older copy no longer takes Claude back and both
    answer. Tests: hangout_test, claude_circle_test.

- **Claude's fixes paid with the circle's key first, and Claude's own mark** (0.12.91, 2026-12-01; Matt, of a fix from
  chat stopped by "OAuth access token is invalid": "I have the anthropic key set and plenty of credits", then "Also
  make Claude use the right icon"). `ClaudeFixer` (lib/circles/claude_fix.dart) runs Claude Code on the circle's key
  where it has one, and on Claude Code's own sign-in only with no key or a refused key; a refused sign-in (expired,
  revoked, a key turned down) counts as not being signed in. Claude's face (lib/ui/claude_ui.dart, `ClaudeMark`) is
  its spark from Simple Icons, clay on ivory, also in Circle settings › Plugins and wherever a plugin's symbol is drawn.
  Tests: claude_circle_test, claude_circle_screens_test.

- **Claude as its own user, and fixes from any space** (0.12.90, 2026-12-01; Matt: "the claude plugin is not talking as
  it's own user it's talking as me, secondly it doesn't have an understanding of Uplink as a project so if I tell it to
  fix a bug in general chat it doesn't actually clone the repo and fix the bug and commit").
  - **Claude's identity** (`lib/circles/claude_voice.dart`): the answering device makes Claude a key pair of its own,
    kept in its keychain, names its id in the circle's manifest (`ci`), connects to the relay a second time as Claude
    and joins a space's chat as Claude to answer. A message is Claude's where it is from that id (or, from before, an
    answer's note from the install `h` names). Where Claude's connection can't be had in 15 s, the answer goes the old
    way.
  - **Fixes** (`lib/circles/claude_fix.dart`): on by default for the circle's owner on a computer, in any space; the
    code is the folder set, else a checkout found in the usual places (`ClaudeFixer.places`), else
    github.com/Satellite-im/Uplink fetched to `~/.uplink/claude/Uplink`. Every "@Claude fix" is answered: the fix, or
    why not (a phone answering, fixes off, another space, a device not allowed; refused devices are offered on the
    settings page to be allowed). Claude knows Uplink as the app it is in (`ClaudeHost.uplinkAbout`), and Claude Code is
    told the project's layout, tests and translations (`ClaudeFixer.project`).
  - Tests: claude_circle_test (Claude's own id, fixes from any space, a device allowed, the code found or fetched).

- **Settings › Routes on a computer of its own** (0.12.89, 2026-12-01; Matt: "routes doesn't show up on desktop").
  The section was `SettingsWhere.phone`, so a computer that runs its own network could neither see nor switch its
  routes (Direct on by default since 0.12.87, LoRa by USB since 0.12.88). Now shown wherever `Sms.ownNetwork`, never in
  a browser, and still not on a computer that only follows its phone (`lib/ui/settings_panes.dart`; settings_test).

- **LoRa radio by USB, taken by itself on a phone** (0.12.88, 2026-12-01; Matt: "Provision it to work on my network, then
  set up sending Uplink messages over LoRa", "would it be possible to hook up the lora device to my phone and communicate
  over usb", "when i plugin a LoRa32 device into the phone with uplink open it detects this and automatically enables the
  plugin and looks for friends who are also connected to the lora network").
  - **Links** under one `MeshLink` (`lib/net/lora/`): TCP to a board on Wi-Fi; `SerialMeshLink` on a Mac or Linux port
    through a shell that holds it raw (Dart's file reads don't stream a tty); `AndroidUsbMeshLink` through
    `LoraUsb.kt`, the CP2102's vendor requests over Android's USB host, no package. `lora_host` names the board (an
    address, a port, or `usb`), set under Settings › Routes › LoRa board, which lists the ports and boards found.
  - **Plugged in** (Android): the manifest's USB_DEVICE_ATTACHED filter (`res/xml/lora_usb_boards.xml`) and the attach
    broadcast reach `Net.loraPlugged`, which switches the route on and points it at `usb` unless another board was named.
    Each time the route comes up, a sealed `loraHi` goes by LoRa alone to the 12 friends most recently in touch; their
    answers teach the route which board each is on, and Settings lists them.
  - A direct packet the mesh refuses (`PKI_SEND_FAIL_PUBLIC_KEY`) goes again to every board.
  - Checked over the air with two Heltec V3 boards on this Mac: a text in 2 s, its answer in 4 s, a long reply in pieces
    in 5 s. Not yet run on a phone. docs/LORA.md; the docs' Routes page, section LoRa radio.
  - Tests: lora_test (15).

- **Claude in circles, Claude and Notion, fixes from chat, and Direct on computers** (0.12.87, 2026-12-01; Matt: "add the
  ability to add claude to a Circle so users in that circle (if they have permission) can mention @claude and then ask a
  question and claude will reply the admin of the server should be able to set the anthropic api key", "Claude should
  also have context of the messages sent earlier in chat history", "and be able to connect to our notion board with the
  feedback requests", then "Yes, build it" of fixing bugs from chat; and "ship direct on computers so more people use
  iroh").
  - **Claude** (`lib/circles/claude.dart`, `lib/ui/claude_ui.dart`): a circle plugin. An owner or admin gives it an
    Anthropic API key on their own device, kept in its keychain and never in the manifest (which says only `h`, the
    install that answers, `hn`, `m` the model, `fb` the feedback board). That install answers "@Claude" (a mention of
    id `claude`, or typed) from anyone whose roles give Ask Claude (`CirclePerm.claude`, letter `a`, everyone's by
    default), 15 a person an hour, with the chat's held history (`ClaudeHost.historyFor`, up to 60,000 characters,
    dated), by the Messages API (Opus 5.5 by default, effort low, server-side fallbacks). Answers carry a `pn`
    `claude`/`answer` note and are drawn as Claude's (its face, an AI tag) only from the install the manifest names.
  - **Notion** (`lib/circles/claude_notion.dart`): where the circle has Notion with a token, Claude's tools search and
    read it, and list and file on the feedback board its admins name, a filed request saying who asked by name and
    Uplink id.
  - **Fixes from chat** (`lib/circles/claude_fix.dart`): on the answering computer, its owner names Uplink's code, a
    space and a budget; "@Claude fix …" from the owner runs Claude Code headless (`claude -p`, `dontAsk`, an allow list
    of edits, flutter, dart and local git, no push) in a new worktree on `claude/fix-…`, and its commits and summary come
    back to the chat. "@Claude stop" stops it.
  - **Direct** on by default on Mac, Windows and Linux (`lib/net/net.dart`), off on phones until chosen.
  - **LoRa** as a route (`lib/net/lora/`, docs/LORA.md) is in, dormant: it runs only where `lora_host` is set, which
    nothing in the app sets yet.
  - Tests: claude_circle_test, claude_circle_screens_test (pictures `test/shots/claude-*.png`), lora_test.

- **A space's own settings** (0.12.86, 2026-12-01; Matt: "how do i make a voice chat private? add a small settings page
  available for each kind of space make it accessable via the press and hold / right click menu").
  `SpaceSettingsPage` (lib/ui/circles/circle_settings.dart), opened by Settings in a space's menu
  (`showCircleSpaceMenu`, press and hold or right click) for whoever may manage spaces: the space and its kind, then
  Space (name, kind, heading), Call for a voice or open space (Admins only: the call private), Chat (slow mode,
  read-only but in Files), its permissions by role on a page of their own (`_SpacePermissions(full: false)`), and
  Delete. The rows are shared with the circle settings' space page (`_spaceRows`). Tests: circle_admins_only_test.
- **Updates told once they are down** (0.12.86; Matt: "also download the update automatically so the banner just says
  \"relaunch now\""). Both apps already fetched updates by themselves where automatic updates are on; `updateWords`
  (lib/ui/update_banner.dart) now says nothing while they do, then "is ready" with Relaunch now (the list's card too);
  "is out" with Update now only where it won't fetch itself. Android: an update found before a restart and not yet
  whole is fetched again as the app starts (Updater.restore). Tests: update_tab_test, screens_test, desk_screens_test.
- **Remote control of a call** (GMFB-67) and **the update tab over the compose box** (0.12.86; the Android session's,
  its own record).

- **The shop as a marketplace, decorations for good and in chats, and a Linux fix from iltumio** (0.12.85, 2026-12-01;
  Matt: "the profile picture effect should remain indefinitely, also show it on chats. Lastly please rework the store to
  be more like a marketplace", then "merge the pull request from iltumio and roll it into this release and give him 170
  stardust for it").
  - **The shop** (`lib/ui/shop_page.dart`): your Stardust, a featured piece (a decoration or effect, a different one a
    day, one not yet yours where there is), chips for All, each kind and Yours, and each kind a lazily built grid of
    cards (`_ShopCard`: the piece playing on your name, picture or a small card, its price or Yours/Worn, Buy or Put
    on); a press opens it large in a sheet (`_open`) with Buy for its price.
  - **Decorations play on for good** (`ShaderCosmetic`: a decoration is drawn at its fullest, `uC` below 0, never
    winding down); profile effects keep their cycle. **In chats**: `ChatFace` (lib/ui/hangout_screen.dart) wears the
    sender's decoration by their messages in a space, lines and bubbles alike, from their greeting.
  - **iltumio's pull request** ([Satellite-im/Uplink#1999](https://github.com/Satellite-im/Uplink/pull/1999), merged
    on GitHub and cherry-picked with his authorship): on Wayland, under a tiling compositor (Hyprland, Sway, niri,
    river, dwl, qtile), the window has no GTK header bar and no client-side decorations
    (`linux/runner/my_application.cc`).
  - Tests: shop_test (the marketplace), shader_cosmetics_test (chat faces, decorations at their fullest).

- **Shader decorations and profile effects in the shop** (0.12.84, 2026-12-01; Matt chose them from the "Decorations
  and Profile Effects" preview pages, then: "please upload these to the store, the effects should play and then fade out
  when looking at a profile picture then after some time fade back in and animate again, make the fade dynamic to the
  animations instead of making them simply opacity filters in and out").
  - Eight decorations round the picture (Aurora Ring, Fire Crown, Galaxy Swirl, Glitch, Corona, Saturn, Nebula Ring,
    Diamond Ring) and nine profile effects over the card (Aurora, Nebula, Thunderstorm, God Rays, Meteor Shower, Ink
    Drift, Solar Wind, Fireworks, Love), each its own GPU shader (`shaders/decorations/`, `shaders/effects/`,
    `lib/ui/shader_cosmetics.dart`, `NameStyle.shader`), 500 Stardust each (the relay's `shopPrices` now `d` and `pe`
    too). The shop and the admin page list both kinds; the profile effect is worn again (the five art-less ones gone).
  - The cycle (`ShaderCycle`: 7 s played, 2.2 s down, 7 s at rest, 1.8 s up) is told to each shader as `uC`; each winds
    down in its own way in `life()`: flames die to the rim, Saturn's rings tip edge-on, the glitch ring tears away by
    rows, meteors, fireworks and hearts stop setting out while those already going finish (life at their start). A
    decoration wholly at rest isn't drawn; still at its fullest where motion is turned down.
  - Tests: shader_cosmetics_test (the cycle, every shader loads, the moments of a wind-down drawn), shop_test, cosmetics_test,
    relay handles_test.
- **Admins-only voice spaces** (0.12.84; the General (fork) session's, its own record): set in a circle's settings,
  listed for everyone with a lock, its call shut to all but the owner and admins in the app.

- **The shop and the gift name effects** (0.12.83, 2026-11-30; Matt: "work on a shop area in the app that can be
  accessed from the profile page via a CTA button, include the upcoming name effects ... for sale via stardust names
  should be about 500 stardust", "also show the CTA for the shop where stardust is rendered", and of the effects "all
  for 500 stardust for now each").
  - **The shop** (`lib/ui/shop_page.dart`): a button (`ShopCta`) on the profile page above Look and in the Stardust
    sheet (which the top bar's count and the profile card's Stardust open); a page of every piece with a price
    (`Cosmetic.price`), each drawn on your own name, Buy (asked first) or Put on or Worn. The relay sells
    (`Handles.buy`, `shop-buy`): its own price by kind (`shopPrices`, `ne` 500), each item once, kept in handles.json
    (`owned`), said with souls (`owned`). Me.owned and Me.held (packs and owned) unlock pieces (`Cosmetic.openTo`);
    Profile › Look lists unbought ones locked, In the shop, a press opening the shop.
  - **Gifting from the admin page**: `admin-own` gives an item for nothing or takes it back; a Name effects switch per
    piece for each person.
  - **Twenty-three gift name effects**, chosen by Matt from preview pages in the General (fork) session (its own
    record): each its own GPU shader (`shaders/names/`, `lib/ui/shader_name.dart`, `NameStyle.shader`), full
    precision and small time values like the Ion Thruster's, on its clock, still where motion is turned down.
  - Tests: shop_test, shader_name_test, relay handles_test (selling, admin-own), souls_test (the admin switch, the
    sheet's button).
  - 0.12.82 went out on Android and the web only; Mac, Windows and Linux went from 0.12.81 to 0.12.83 (Matt: "skip
    0.12.82 go straight to .83").

- **The Alpha cosmetic pack and the Ion Thruster** (0.12.80, 2026-11-30; Matt: "build ion bare into the app it will be
  given to the users that have the alpha cosmetic pack make sure they're performant as well since they'll be rendered
  quite a bit", then "users ... see a popup when they update if they're an alpha user that states that they've been
  gifted the alpha cosmetic pack ... with a "customize" button", and "make sure all the customization options are
  available ... and name effects can be extended with gift packs").
  - **Packs** (`lib/me/cosmetics.dart`, `CosmeticPack`): a piece may belong to a pack, given by a special badge
    (`alpha`: the Alpha tester badge). `CosmeticCatalog.offered` is what someone may put on (their packs' pieces first);
    `listed` adds the pieces of packs they lack, shown locked in the picker with the pack's name. Profile › Look always
    shows every worn kind: Profile picture border (the decoration, renamed), Profile frame, Banner, Name effect. A piece
    worn is drawn for everyone, pack or not; the gate is the picker's. A new pack is a new `CosmeticPack` value and
    pieces naming it.
  - **The Alpha pack**: the Space Station profile picture border and profile frame, and the Ion Thruster name effect.
  - **The gift** (`lib/ui/pack_gift.dart`): once per pack per device (`pack_gift_<badge>`), after what's new or as the
    badge arrives later (`AppShell._packGifts`, on Me's changes), a sheet with the pack's picture
    (`assets/cosmetics/packs/alpha.jpg`, from ~/Desktop/Alpha Cosmetic Pack · 宣传图 v4.png), what it holds, Customize
    (Profile) and Later.
  - **Ion Thruster** (`lib/ui/ion_name.dart`, `shaders/ion_name.frag`, `NameStyle.thruster`): a blue ion plume off the
    last letter from a white-hot point, shock diamonds, pale blue sparks, the name lit from ink to the flame's blue
    towards its end, and a heat haze faint over the name and strongest by the flame. Prototyped on a preview page
    (claude.ai artifact "Station Name Effects") among fourteen effects and six thruster versions; Matt chose the bare
    one. For speed: the app's first GPU shader draws all of it in one pass from the time alone (nothing kept between
    frames, plume and sparks skipped left of the flame); the lit name is drawn once into a picture and kept (96 most
    recent, shared by every place a name shows at a size); one `IonClock` at 30 frames a second runs only while a name
    is shown; each name repaints in its own RepaintBoundary; still where motion is turned down; a plain canvas plume
    where the shader can't load. The name keeps 1.4 font sizes of room for a plume that reaches 3.3, so its tail runs a
    little under what follows (a message's time).
  - Tests: ion_name_test (the pack's offer and listing, the name's room and pictures shared, the clock, reduced motion,
    the gift once with its picture and Customize).
  - **0.12.82, given by the relay, without an update** (Matt: "Distribute the alpha gift to every user we have so far
    and all new users until we turn it off", then "make it so gifts can be given async without updating too"): the
    relay says each person's packs with their souls and badges (`packs`: `HandlesConfig.giftPacks`, from
    GHOST_GIFT_PACKS, default `alpha`, then their own from the admin page's `admin-pack`, kept in handles.json). The
    app keeps every pack it is told (Me.packs: badges and `me_packs`), never dropping one, so emptying
    GHOST_GIFT_PACKS stops giving it to anyone new and takes it from nobody; the gift popup shows as a pack arrives.
    Admin page: a Cosmetic packs switch per person. A new pack still needs an app release to define its pieces; giving
    it out never does.
  - **0.12.81, on phones**: 0.12.80 drew a white block over the end of the name and no plume on a Galaxy Fold. Its
    GPU takes the shader's `mediump` as real half precision, where the sparks' `fract(sin(n) * 43758.5)` hash
    overflowed into an invalid number. The shader is now `highp`, with a hash that stays in small numbers (Dave
    Hoskins' hash11), a guarded division, and the time wrapped every 1000 s. Desktops, the web, the test renderer and
    the Android emulator treat `mediump` as full precision, which hid it; the emulator confirmed the fix draws, but
    could not reproduce the fault. The name is white (the page's ink on a light look) turning to the flame's blue,
    never a role's colour (Matt: "The ion thruster should make the name white and ignore the role color").

- **Typing indicators** (0.12.79, 2026-11-30; Matt: "Add typing indicators next for all chats that show above the
  compose bar (if people are typing scoot the "writing as" over to the right then release").
  - **Where** (`lib/typing.dart`): a friend's chat and a group of friends' (`lib/ui/thread.dart`), a space's chat and
    its threads (`hangout_screen.dart`, `space_thread.dart`). SMS and the other networks say nothing of typing, so
    nothing shows there. The line sits just above the compose bar: three dots that rise in turn and "Maya is typing…",
    "Maya and Sam are typing…" or "Several people are typing…"; in a blend, "Writing as" slides from the line's start
    to its end while someone types and back once they stop (`TypingLine`'s `trailing`). Nothing while editing a sent
    message.
  - **How it travels**: `TypingOut` says on as words come into the box, again every 3 s while they stay, off as it
    empties (sending empties it). A friend: an envelope `typing` asking no answer, sent only while they are using the
    app (`Friends.hereNow`, the hub's presence), so the relay never holds one or wakes a phone with it, and never by
    text. A group of friends: `group` with `do: typing` to each member using the app. A space: the room's signal
    `t: typing`, which the relay passes on and never keeps; a person's typing ends as their message comes. Whoever hears
    it forgets it after 6 s without another, and an `on` stamped more than 30 s off is passed over.
  - Tests: typing_test (the model, the sender's pace, the line and its slide), friends_test, hangout_test.

- **Stardust's mark, from the icon pack** (0.12.79, 2026-11-30; Matt: "use an icon from the icon pack we're using
  instead of the emoji and do some effects to the icon subtly"): `SoulFlame` draws Lucide's sparkles in star-gold
  (`stardustGold`), washed paler at the top, over a soft radial glow; three seconds after it is shown, then every 5 to
  9 s at random, and at once as the count goes up, it twinkles for 0.9 s (a lift of 15%, a small turn, the glow
  brighter, a white glint across). Still where motion is turned down.

- **Stardust, and 1,000 of it to start** (0.12.77, 2026-11-30; Matt: "give new users 1k souls", then "Rename "Souls"
  to Stardust and update the icon to be a twinkling star emoji in app"; the alpha invitation promises 1,000 free).
  - **The welcome** (`relay/lib/handles.dart` `_welcome`, `Handles.welcomeSouls`): the relay gives 1,000 as an
    install claims its first username, once per install and once per account (`accountOf`), logged as a grant
    `by: welcome` and told as a gift "Welcome to Uplink". Who has had it is kept as `welcomed`; a file from before it
    seeds that with everyone already there, so people who joined before 2026-11-30 were not given it (Matt: "Deploy,
    new only"). Only `bin/relay.dart` turns it on (`welcome:`); a Handles made elsewhere gives none. Live on the relay
    since 2026-11-30, ahead of this build.
  - **The name**: every word a person reads says stardust (one word for any number: "1 stardust", "20 stardust"),
    in all 28 languages, and the relay's refusals. Stored keys, routes and code names stay `souls`, so no balance
    moved. A chat card is sent as "I sent you 20 stardust." and "Stardust receipt:"; cards sent as souls by older
    builds are still read (`SoulsCard._words`).
  - **The mark** (`SoulFlame`, `lib/ui/souls.dart`): the sparkles emoji ✨, drawn by the emoji set chosen in Settings ›
    Look; where only a line icon fits (menus, buttons), Lucide's sparkles; release notes about it, the wand with
    sparkles (plain sparkles there means a note with no subject).
  - Tests: handles_test (once per install and account, kept across a restart, none for those already there),
    souls_send_test (old cards read), souls_test (the mark).

- **The Satellite HUD sounds** (0.12.76, 2026-11-30; Matt: "I'd like you to generate sounds with elevenlabs ... I want
  the sounds to have a similar prompt so they all maintain the same kind of themes and general vibe", then "Wire all
  these new sounds into the codebase and do a release make sure all the sounds are wired and remove sounds that we
  don't have listed if they exist in the app (like the local network connection and disconnection)").
  - **The set** (`lib/sounds.dart` `UiSound`, `assets/sounds/`): 17, one for each thing he listed. Ten styles were
    tried on six sounds and he chose Satellite HUD; every prompt then began "Minimal UI sound for a futuristic
    messaging app called Uplink. Sleek sci-fi interface, a spacecraft heads-up display, clean digital tones with a
    subtle shimmering data texture, precise and cool." (ElevenLabs sound effects v3, 3 to 20 takes each, picked by
    him). Some were cut from his picks: unmute is mute's two notes swapped at twice the speed, undeafen and stream
    ended are deafen and stream started turned round (their notes re-pitched, the fade kept), push to talk on and off
    are the two tones of one take (the higher on), and a notification is one of the new-message takes. The files are
    his picks as he heard them, all raised 3.5 dB together (so their loudness next to each other is unchanged),
    silence cut except the two rings; the takes, prompts and picks are in ~/Desktop/Uplink sounds - Satellite HUD.
  - **Where each plays**: incoming call (ringing, full loudness) and outgoing call (ringing out); mute, unmute,
    deafen, undeafen; user joined (someone else comes into the call); connected and disconnected (this device comes
    into or leaves a call, and disconnected as the last of the others goes, said once in 5 s); user moved (straight
    from one call into another, in place of disconnected and connected: `Voice._join` sets the old session's
    `quietLeave` and the new one's `joinSound`); push to talk on and off (its key, `lib/ui/shell.dart`); stream
    started and ended (this device's screen share, and anyone else's `screen` turning on or off); new message (full
    loudness, and Android's notification channel `messages-sound-hud`, `notify_message_hud.ogg`); error (a message
    that would not send); notification (a friend request, a friend accepting, being added to a group).
  - **Gone**: the message and ring choices (Settings › Sounds now has the switch, the two loud sounds to hear and the
    loudness of the rest), message out, reaction, code copied, someone left, call ended, reconnecting, hangout join and
    leave, and the computer's sounds for its phone connecting and going (`lib/desktop/remote.dart`). Android's old
    channels `messages-sound-1` to `-4` are removed as the new one is made.
  - Tests: sounds_test (every `UiSound` has its file and assets/sounds holds nothing else; one notification sound on
    Android). Not tried on a device: the screen-share, push-to-talk and user-moved sounds were checked by reading only.

- **Two steps in: a username, then the recovery words** (0.12.75, 2026-11-30; Matt: "revamp the onboarding flow to be
  much simpler, the setting the app as the default SMS app step should be removed the signup flow should literally just
  be asking them for their username they want to use after setting up their account (display name should be set to
  whatever they set their username to, to simplify) then the seed phrase should have a button to skip and do this
  later, that's it there should only be two setups to entry").
  - **Step one** (`lib/standalone/welcome.dart`): the username alone. It is claimed, the name shown is set to it
    (`Me.setProfile`, where none is set; changed in Settings › Me), and the account is made with no password typed
    (`Account.createWithoutPassword`: sealed with a long random one, which no device keeps, only the key it makes, as
    any). A page in a browser still asks for a password (`askPassword`): it keeps no recovery words, so the password is
    what opens its account again.
  - **Step two** (`CreateAccountScreen`, made at sign-up): the words, with I've written them down, which closes it with
    no check after, and Skip, do this later (the list reminds until they are seen). The check is still there for an
    account made from Settings › Me.
  - **Later** (`Account.noPasswordYet`): Settings › Me says Set a password, with nothing to type before it
    (`Account.setPassword`, from the words this device keeps), and Show recovery words shows them without one
    (`wordsWithoutPassword`). Until a password is set the account signs in elsewhere with its words.
  - **Nothing else before the app**: no texts page (0.12.73), and a computer of its own no longer offers to link a phone
    after the username (Settings › Your phone does).
  - Tests: `test/account_flow_test.dart` (made without a password, words shown, password set, signed in elsewhere),
    `test/desk_alone_test.dart`, the first-run pictures `flow-NN-…` in `test/screens_test.dart`. Not seen in the
    running app.
- **A circle's members open in an aside, and the app no longer starts on the texts page** (0.12.73, 2026-11-29).
  - **The aside** (Matt: "make sure the users list opens in an aside instead of a modal drawer";
    `CircleMembersAside` in `lib/ui/circles/members_drawer.dart`, held by the shell: `AppShellState.toggleCircleMembers`,
    `circleMembersOpen`). A panel at the window's end with Members, Add people (the circle's invite drawer) and a close
    button over the list of 0.12.72. On a wide window it stands beside the pane, which gives it its width
    (`CircleMembersAside.widthOf`, 17rem), a line between them, and stays while the circle is used; on a phone it is
    over the page's end, the rest dimmed, and a touch there or back puts it away. It goes when the circle is left.
  - **Every Members button is that one aside** (Matt: "the members list and the members buttons are also not aligned
    they both open different UIs when they should toggle the aside"): the dock's Members, the circle's menu, and
    Members in a space's header and on a profile card (`showSpaceMembers`, where the space is a circle's and the app's
    frame is there) all open it and close it. A space of no circle keeps its own drawer, and so does a page drawn
    outside the frame.
  - **The texts page is not shown as the app starts** (Matt: "i don't want to show the text messaging section in the
    onboarding"; `passTextsBy`, `startedFresh` in `lib/onboarding/onboarding.dart`, asked by `_check` in
    `lib/main.dart`). A phone that can't send texts is taken to have passed them by, as Skip on that page did, is
    marked as a new install is (its username and password next, the alpha invite due) and opens with texts off;
    Settings › Texts turns them on. The page is still shown part way through setting up RCS from Settings
    (`rcs_setup`), whose steps carry on on it. "Watch the walkthrough again" is gone from Settings › About: that page
    was all it showed.
  - Tests: `test/circle_dock_test.dart` (the aside on a phone and a wide window; the buttons),
    `test/texts_passed_by_test.dart`; pictures `test/shots/circle-members-aside-*.png`. Not seen in the running app.
- **A circle's members, listed as Discord lists a server's** (0.12.72, 2026-11-29; Matt: "refresh the users list on
  circles to be more like discord"; `lib/ui/circles/members_drawer.dart`). Still the drawer Members opens, with Add
  people at its top; the list in it is new.
  - **Groups** (`circleMemberGroups`): whoever is on now under what they are in the circle, Owner, Admins, then each
    of the circle's own roles in its order (a person's highest: `CirclePerson.roleName`), then Online for everyone
    else; everyone away in one group at the foot, Offline, an admin among them. Each heading has its count ("Testers —
    2"); a role's name is written as the circle wrote it, the four built-in headings in the person's language.
  - **Rows** (`CircleMemberRow`): no boxed settings rows. A face with a dot at its corner (filled in the online colour
    while on, a ring while away), the name in the role's colour with the verified badge, and under it what they say of
    themselves (`CirclePerson.status`: their status, else "Playing …", as a space they are in heard it). Someone away
    is drawn fainter. A press, a hold or a right click opens their card with what may be changed about them.
  - Not done: the list as a panel docked beside the chat on a wide window, and profile pictures for the faces.
  - Tests: `test/circle_members_list_test.dart`; pictures `test/shots/circle-members-list-*.png`. Not seen in the
    running app.
- **Out of sight, the app asks the networks far less often** (0.12.71, 2026-11-29; Matt: "Uplink is using 2x more
  battery than reddit, are there any obvious performance improvements we can make?", then "Yes, make them"). Read
  from the source, not measured on a phone. Kept running past the screen by its foreground service (Signal, Telegram,
  a paired computer, or Ring when the app is closed), the app went on at its on-screen pace with the phone in a
  pocket, and only four files asked `AppSeen` whether anyone could see it.
  - **`PacedTimer`** (`lib/app_seen.dart`): a repeating timer with one pace while the app is seen and another, or
    none, while it is not; brought back, the work is done at once. It follows the app's state itself.
  - **Where it is used**: Bluesky, Mastodon, Teams and Google Chat ask for their conversations every 3 minutes away
    (`_away`; every 20 to 30 seconds on the screen) and the open chat not at all; Discord's linked servers every 2
    minutes (15 seconds); a Files space's list not at all (45 seconds). So with the app put away a new message on one
    of those four networks is told of within three minutes, where it was half a minute.
  - **Looks that ran for ever**: scheduled messages were looked for every 15 seconds and snoozes every 30, on every
    phone, with nothing waiting. Each timer now runs only while its list has something in it (`Scheduled._watch`,
    `Snoozes._watch`).
  - **Tried and taken back**: the local network's reader without its tenth-of-a-second timer. Its flood tests
    (`test/lan_sockets_test.dart`, finding 6) failed with it, and a phone's route already closes with the app put away
    (`LanPolicy.sleepsAway`), so the saving was small. `lib/net/lan` is as it was.
  - Not done: moving cosmetics that repeat for as long as they are on the screen, and waking by push in place of
    staying connected. The Performance plugin's log from a phone is still the measurement this lacks
    (docs/performance-audit.md, "Reading a real phone"). Test: `test/paced_timer_test.dart`.
- **Someone with no username is asked to pick one** (0.12.69, 2026-11-29; Matt: "make it so that if a user hasn't
  picked a username they get a prompt to set a username in a drawer with iconography and whatnot";
  `lib/ui/username_prompt.dart`). A drawer from the foot of the window: an @ mark, "Pick your username", three things
  it is for with an icon each (friends can add you, circles and their spaces, only the username is shared), a field
  that says "You'll be @name" as it is typed, Save (`Me.claimUsername`, as Settings › Me › Profile) and Not now.
  - **Who and when** (`usernamePromptDue`, asked by the shell at its first frame): `Me` is loaded and has no username,
    the name is this install's to choose (not a paired computer that follows its phone, `Sms.followsPhone`), and it was
    not put off in the last seven days (`username_prompt_at`). Closing it without a username puts it off. New phones,
    computers on their own and the browser already start by choosing one (lib/standalone/welcome.dart), so this reaches
    a phone set up before usernames were asked for, or one that gave its name up.
  - **Only in the app itself** (`usernamePromptLive`, set by lib/main.dart, lib/desktop/main.dart and lib/web/app.dart):
    the first build opened the drawer over every test that draws the list with no username, twelve of them.
  - Tests: `test/username_prompt_test.dart`; pictures `test/shots/username-prompt-*.png`. Not seen in the running app.
- **Someone new is asked into the alpha testers' circle** (0.12.68, 2026-11-29; Matt: "add a full width banner that
  pops up for new users inviting them to join the alpha circle"; `lib/ui/circles/alpha_invite.dart`). A strip across
  the whole top of the window (`AlphaInviteBanner` in the shell's stack, under a call ringing and a friend's invite):
  the circle's face, "Join Alpha Testers", a line, Join and a close button.
  - **Who is new** (`alpha_invite` in the install's choices): an install that finishes the walkthrough for the first
    time (`alphaInviteForNewInstall`, lib/onboarding/onboarding.dart), or one with no walkthrough that has never been
    told what's new (`alphaInviteIsDue`: `changelog_seen` empty). Anyone who ran a build before this one is never asked.
    It waits for a username, and is asked once: Join or the close button ends it, as does holding the circle already.
  - **Which circle**: whichever holds the invite word `alphatesters` (`alphaInviteWord`; lib/circles/invite_word.dart),
    asked of the relay at each start while the banner is due, so no build carries a circle's key. **No circle had the
    word when this was released**: the banner shows nothing until the Alpha Testers circle's owner sets it in Circle
    settings › Invite word. A circle on another relay than the app's is not offered.
  - Tests: `test/alpha_invite_test.dart` (who is new, Join, close, no username, no circle); pictures
    `test/shots/alpha-invite-phone-*.png`. Not seen in the running app.
- **A circle's general chat says who joined** (0.12.67, 2026-11-29; Matt: "I would like the general chat to show
  a system message when a user joins"). The greeting space came out an hour before, in 0.12.65 (`gr` in the circle's
  manifest, `lib/circles/welcome.dart`; Matt: "sends a message in general chat on alpha testers when a new user joins
  inviting others to welcome them"): each member's app draws "{name} just joined. Say hello!" with Wave in the space
  the circle's admins chose, for each join it has heard since it came in. But it greeted nowhere until someone chose a
  space in the circle's settings (Welcome › Greet new members), so no general chat said anything. Now a circle that
  has chosen nothing greets in its space named General (`CircleWelcome.generalSpace`: however it is capitalised, with
  a chat everyone may write in, so not a Files space, a read-only one or a blend); its admins can still choose another
  space, or None, which is written as `gr: none` (`greetNowhere`) so that it is not taken for nothing chosen. That is
  no space's seed, so 0.12.65 greets nowhere for it too. A circle with no space called General greets nowhere until
  one is chosen. Wave is offered for three days after someone joins (`Circles.joinNews`), since the lines now go back
  to everyone who came in since the device did. Tests: circle_welcome_test (the default, a chosen space, None, a
  General that won't do), circle_welcome_screens_test (the general chat with nothing chosen;
  `test/shots/circle-welcome-greet-default-light.png`).
- **Blends: one space shared by several circles** (0.12.63, 2026-11-29; Matt: "add a new feature called blends, blends
  will allow us to habe spaces that transcend multiple circles ... it should allow users to connect to a voice chat
  from multiple circles as well mark blends with a three overlapping circles icon like a color blend of rgb ... each
  message should habe a tag with the circle name they're chatting from", then ten choices: the host invites circles,
  the guest's admins accept, the blend is listed among each circle's own spaces, at most eight circles, each circle
  moderates its own and the host everyone, a new key when a circle leaves with what it saw kept, every kind of space,
  a hue chip with the circle's name, the circle someone came in by, and the RGB mark the same everywhere).
  - **What each circle keeps** (`lib/circles/blend.dart`): the host's manifest has the blend's key, its epoch and a
    secret made for each guest circle invited (`bl` on the space); a guest's has its secret and the host's owner key,
    name and colour (`bg`). No circle's seed, spaces or members go to another. `Circle.channelOf` makes a blend's space
    `VoiceChannel.blend`, owned by the host's owner in every circle so everyone believes the same roster.
  - **The key**: a blend's chat and call are sealed under its own key (`BlendKeys`, `GB1` packets, HKDF from the
    blend's key and the space's room key), never a circle's. A host admin's device says a signed list in the blend's
    room (`BlendRoster`: the circles, who moderates each, the key in a box for each circle under its secret), signed by
    the host's owner or an admin with the owner's grant. Taking a circle out (or it leaving, `blend-bye`) raises the
    epoch: what is sealed under an older key is dropped after two minutes, and history is said again under the new one.
    Only the blend's own words (`blend`, `blend?`, `blend-hi`, `blend-bye`) are taken sealed with the seed's key, and
    never under the blend's (`HangoutRoom.blendWords`). Files in a blend's chat are still kept under the space's seed,
    as every space's are, so a circle taken out could fetch a file whose message it can no longer read.
  - **What it does** (`lib/circles/blends.dart`, `Circles.blends`): turning it on and off, invites (`BlendInvite`,
    gogho.st/join/#b.…), accepting, leaving, taking a circle out, the guest's `blend-hi` (its name, colour and
    moderators, signed), the tag (`BlendTag`, `cb` on a message and a greeting) and `mayModerate` (the host's owner and
    admins anyone, a guest's its own people by their tag). A blend is never read-only.
  - **What it looks like** (`lib/ui/circles/blend_ui.dart`): `BlendMark`, three circles added as light is, on a dark
    round (`BlendBadge`) in the circle's list, the arrange list, the settings list and the space's header; `CircleTagChip`
    beside each name in the chat (bubbles and lines) and in the call; the Blend section of a space's settings (turn on,
    invite a circle, show or call back an invite, take a circle out, leave); Join a blend under New space; Invite a
    circle in a blend's menu. Its words are in all 27 other languages. Tests: `test/blend_test.dart`,
    `test/blend_ui_test.dart`.
  - **Easier to follow, and invites that send cleanly** (0.12.64, 2026-11-29; Matt: "Look over the blends and
    find ways to make it more intuitive to use and ways to send blend invites cleanly", then "Build all 14"). Three
    things misled people and are put right: an invite's link opened nothing (a phone sent it to a browser, where the
    page said it was no space; now Android, the computers and an iPhone hand `#b.…` to the app, `site/join` says what
    it is, and Join a circle by link takes one); Invite people inside a blend gave out the space's own link, which
    reads nothing there (it now offers adding people to one's own circle, or inviting a circle: `showBlendAdd`); and a
    circle taken out kept writing to nobody (`HangoutRoom.outOfBlend`: nothing is said, the composer's place and the
    list say the circle is out, and its admins take the space off the list).
    - **Invites** (`lib/ui/circles/blend_invite.dart`, `CircleBlends.sendInvites`, `bringIn`, `offers`): Invite a
      circle is a drawer: another circle of one's own at a press with no code, a friend in the app (it reaches them as a
      `BlendOffer`, with a banner, a card in the Circles tab and a sheet to choose which circle to bring), or a link, its
      QR code or the share sheet. Each makes its own invite as it is used; the host's record says who each went to
      (`BlendCircle.to`) and when, and one nobody took up in a week is taken back with a new key (`sweepLapsed`). The
      link is packed bytes now, about 200 characters where it was 380 (the JSON of 0.12.63 is still read), and says
      when it was made. In any chat an invite's link reads "Invite into …" with a card under it (`BlendLinkCard`, in
      `LinkedText`), and a press on it asks in the app.
    - **In the chat** (`lib/ui/circles/blend_ui.dart`): a strip of the circles' tags under the header that is always
      there (`BlendStrip`), which opens the blend's drawer (`showBlendDrawer`: what a blend is, the circles and who is
      here from each, invite, leave, which circle one writes as); lines for circles coming and going
      (`CircleBlends.notesIn`, from when the list says each came in, `BlendMember.joined`), a toast to the host's
      admins, and a line in a guest circle's system space when a blend is added or left; members listed by circle;
      "Writing as" beside the composer for someone in more than one of the blend's circles (`speakFrom`; the room is
      held as that circle has it, `channelAs`, so a list drawn behind no longer changes the tag).
    - **One name**: Open to blend, in the space's menu and its settings, each going straight on to the invite drawer. A
      space only opened to blend, with no other circle in it yet, keeps its kind's mark (`isBlended`).
    - Someone still on 0.12.63 cannot read the new links or a friend's invite until they update. The site's page
      changes with the next deploy of the site.
- **The wallet opens as a drawer, and the coins have faces** (0.12.62, 2026-11-28; Matt: "Add icons for all the
  currencies and make the wallet open in a drawer with better iconography and colors"). `lib/ui/wallet/coin_icon.dart`
  draws ETH, MON and USDC (USDC with its network's badge); the panel rises as a drawer (`showWalletPanel`) with coloured
  actions, coins under their networks and totals as tiles.
- **A wallet in a chat's message bar, and payment requests** (0.12.61, 2026-11-28; Matt: "I'd like to have a physical
  wallet icon in the chatbar that shows stats like balances send request etc"). In a chat with a friend, with Wallet
  added, a wallet beside Stickers opens its panel (`lib/ui/wallet/wallet_panel.dart`): balances network by network,
  what went each way with the friend, their requests to pay, and Send, Request and Share my address. Requests are a
  new card (`WalletRequest`, `lib/ui/wallet/wallet_request.dart`) the friend pays with a press; the payment names it.
  The wallet's words are in all 27 other languages. Tests: `test/wallet_panel_test.dart`.
- **Wallet connects, and sends USDC on Ethereum and on Monad** (0.12.60, 2026-11-28; Matt: "Make sure we support USDC on
  Ethereum and Monad USDC with clear distinctions about how to deposit each so we dont get confused"). Built with the
  app's WalletConnect project id, so wallets connect; checked against WalletConnect's real relay, which refuses an
  `origin` a project hasn't listed, so computers name none. USDC on Ethereum and USDC on Monad are two assets
  (`WalletAsset`, `lib/wallet/chains.dart`), each always said with its network; the send page groups by network and
  the wallet's page has How to receive. docs/wallet.md, "USDC, and keeping the two apart". Tests:
  `test/wallet_usdc_test.dart`.
- **Wallet: coins sent to a friend from a chat, from your own wallet** (0.12.59, 2026-11-28, built without a
  WalletConnect project id, so connecting says it isn't set up yet; Matt: "Is it
  possible to make a plugin to enable a crypto wallet in app through wallet connect or metamask or something with the
  ability to send crypto between friends within the app?", then "Support Monad and Ethereum sends, go ahead with this
  and call the plugin whatever wallet provider we use or just Wallet"). A plugin of the app's own, off until added
  (`lib/plugins/wallet.dart`). It connects a wallet the person already has over WalletConnect and holds no keys and no
  coins: a transfer is asked of that wallet, which shows it and signs it (`lib/wallet/wallet.dart`; the protocol is
  written here on what the app already had, `lib/wallet/wc/`). In a chat with a friend by username the + offers **Send
  coins** (Ether on Ethereum, MON on Monad) and **Share my wallet address**; a friend's address is only ever the one
  they sent in that chat. Three messages are drawn as cards (`lib/wallet/pay_card.dart`, `lib/ui/wallet/`): an ask, an
  address, and a payment, which says coins were sent only once its chain shows that transfer
  (`lib/wallet/payments.dart`). A build needs a WalletConnect project id (`tool/telegram-defines.mjs`), and it has not
  yet been run against the real relay or a real wallet: docs/wallet.md says what is left before it ships. Tests:
  `test/wallet_curve25519_test.dart`, `test/wallet_connect_test.dart`, `test/wallet_cards_test.dart`,
  `test/wallet_ui_test.dart`.
- **The empty pane has the turning logo; a picture fills its face in a call** (0.12.58, 2026-11-28).
  - **The pane with nothing open has the logo that turns** (Matt: "Make the uplink logo on the "choose a conversation"
    the animated version and make it the same size as it is on the loading page", then of the computer's pane: "this
    screen should show the uplink logo from the boot screen animated"). `PaneLogo` (`lib/ui/shell.dart`) draws
    `LoadingLogo` in the page's ink at the loading page's width: `PhoneSplash.logoWidth` on a phone, tablet or browser,
    `LaunchSplash.logoWidth` (248) on a computer (`lib/desktop/ui/shell.dart`), where the still mark on its tile (56) and
    the computer's ghost (40) stood; as large as fits in a smaller pane, and turning only while it is seen. Two logos
    can be up at once (a phone's splash over an app whose pane has one), so the film is let go of with the last
    (`lib/art/loading_logo.dart`). Tests: `test/pane_logo_test.dart`, `test/desk_screens_test.dart`,
    `test/loading_logo_test.dart`.
  - **A picture fills its round face in a call, under the talking ring** (Matt: his picture was a square cut flat inside
    the ring in voice spaces). `lib/ui/ripple_avatar.dart` draws the ring over the picture, which fills the round.
    Tests: `test/voice_face_test.dart`.
- **The launch splash plays the logo's film through once** (0.12.57, 2026-11-28; Matt: "make it so that the splash
  screen loading plays at least once on loading all the way through"). The phone's splash went 0.9 s after the logo
  was seen and at most 3 s after the app was ready, and the computer's as soon as the app had loaded, so the film (97
  frames at 24 a second, about 4.1 s) was usually cut off part way round. `LogoLoop` (`lib/art/logo_loop.dart`)
  listens to the film from its first frame and is whole once all 97 frames have been shown and the first has come
  round again: counted in frames shown, not seconds, so a busy device that plays it late still shows all of it. The
  phone's splash (`lib/ui/launch_gate.dart`) goes only once it is whole, even when the app was opened to show
  something, and after `LaunchGate.longest` (8 s) whatever; the computer's (`lib/desktop/main.dart`) waits for it, 8 s
  more at most, before the window gives way to the app. Done at once where the device asks for less motion or the film
  can't be read. Tests: `test/logo_loop_test.dart`, `test/launch_gate_test.dart`.
  - **What's New comes up again.** `appVersion` (`lib/ui/settings_panes.dart`) is what What's New compares with the
    last version seen, and what Settings › About and feedback report; 0.12.55 and 0.12.56 went out still saying 0.12.54,
    so neither showed its notes. A release now refuses an `appVersion` that isn't its version (`tool/lib/notes.mjs`,
    `requireAppVersion`).
- **A sign-in kept for the account reaches a device that was off or failed once** (0.12.56, 2026-11-28; GMFB-69,
  Matt: his second Mac had Discord switched on and stuck at "Sign in" while his phone was signed in). A device settles
  every network it finds no session of as off at its first start, and the sign-in sync (`lib/inbox/curl_sync.dart`)
  took that for the person's own switch, so a computer never signed in with what the phone had. A network is now left
  off only where the person switched it off (`inbox_off_<id>` = `hand`, set by `Inbox.disable` and cleared by
  `Inbox.enable`, `lib/inbox/inbox.dart`; or an off line in the plugins' sync, `lib/plugins/plugin_sync.dart`). And a
  synced sign-in was marked tried before it was asked for, so one failure was its only try on that device: a failure is
  now tried again after 5 minutes, 30 minutes, 3 hours and 20 hours (`curl_failed_<id>`), while one that worked and was
  signed out of is still not signed in again (`curl_done_<id>`). Tests: `test/curl_relay_test.dart`.
- **Fixes from the feedback board, and chat files downloaded once** (0.12.55, 2026-11-28).
  - **A chat's file is downloaded once** (Matt, Mac: "rename …/discord/files/330240540.png.part …: no such file or
    directory"). A picture asks for its file every time it is drawn (`lib/ui/inbox_ui.dart`), so a second download of
    one file started while the first was still coming; both wrote through the helper's one `.part` path, and the
    second's rename found it gone, or the first moved a file the second was still writing. The account helpers
    (`lib/inbox/account_helper.dart`: Discord, Slack, X, Messenger, Instagram, LinkedIn), WhatsApp and Matrix now wait
    on the download already under way, as Signal did (`lib/inbox/signal.dart`); and the Discord helper gives each fetch
    a `.part` file of its own (`sidecar/discord/main.go`, `fetchTo`). Tests: `test/inbox_account_helper_test.dart`
    ("downloaded once": five asks, one download, where the old code sent five) and `sidecar/discord/main_test.go`
    (`TestDownloadTwiceAtOnce`, which failed with the reported error on the old code).
  - **Souls open over the whole app** (GMFB-76, Matt, Android 0.12.48): `showSouls` (`lib/ui/souls.dart`) goes on the
    root navigator, as Share feedback's drawer does, where from the sidebar it stopped at the rail.
  - **A synced folder follows its drive as it changes** (GMFB-74, @kevin, Android 0.12.47: a file added to the server
    reached the desktop folder only once the space was opened). `FolderSync` (`lib/files/folder_sync.dart`) listens to
    its drive's log and runs a pass a moment after it grows, where it ran on choosing, on opening the page and every
    four minutes.
  - **A picture keeps its room while it is read again** (GMFB-73, @kevin, Android 0.12.47: scrolling past an image
    looped or jittered). A picture scrolled back to keeps the shape it was last drawn in until it is decoded
    (`lib/ui/thread.dart`), where it went from a grey square to nothing to its own shape and moved what was above it.
  - **Releases log in to the box themselves** (`tool/lib/box.mjs`): the login is read from
    `~/.config/uplink/release.env` (`UPLINK_DEPLOY_HOST`, `UPLINK_DEPLOY_USER`, `UPLINK_DEPLOY_PASS`), where the scripts
    borrowed a Ghost.md checkout's box code and `tauri/.env`.
- **The logo turns while the app loads: larger on a computer's splash, and a splash on the phone** (0.12.54;
  Matt, 2026-11-27: "update the update screen to use the loading_logo.mp4 and make it larger so it is visible, also
  on the phone add a loading splash screen using the same logo"). His film (`art/loading_logo.mp4`: the white logo
  turning on black, four seconds that come back to where they began) is carried as a picture that moves
  (`assets/art/loading-logo.webp`, 0.95 MB, made by `tool/loading_logo.sh`: a film takes a player, and black is the
  page only in the dark) and drawn by `LoadingLogo` (`lib/art/loading_logo.dart`) in the page's ink, taking how
  bright each dot of the picture is for how much of the ink it gets. What packing the film small leaves in its black
  (a part or two in 255, a speckle on a black page) is cut to nothing. A device asked to move less gets the film's
  first frame and no more (`loading-logo-still.webp`), drawn the same way: the tinted still mark it replaces left a
  faint line round its place on the emulator. **On a computer** (`lib/desktop/ui/launch_splash.dart`) it is 248
  across in the splash's 300 where the still mark was 128, and the logo in it about 217 where it was 115; nothing
  breathes it larger and smaller any more. **On a phone** (`lib/ui/launch_gate.dart`, put up first thing in
  `lib/main.dart`) the logo turns on a black or a white page, by the phone's own setting as Android's launch window
  is, from the app's first frame. The app goes under it the moment it has read what it starts with and draws its
  first page there, and the splash fades away over it once the logo has been seen for 0.9 s. That is counted from
  the frame the logo is first in, on a screen that has drawn: Android starts the app's Dart while it is still making
  the screen, so on the emulator the reading took 0.33 s and the first frame came 0.31 s in, and a splash timed from
  the app's start was seen for a blink. Opened to show something (a notification pressed, something shared in, a
  link), the app says so and the splash goes as soon as the app has settled under it: gone 0.55 s in on the
  emulator, against 1.5 s. It is never up more than 3 s after the app is under it. **What it costs:** about a
  second on a start from nothing (a process Android had closed); an app still in memory opens as it did.
  **Tried** in tests (`test/loading_logo_test.dart`, `test/launch_gate_test.dart`, `test/launch_splash_test.dart`,
  with pictures in `build/themes`) and, for the phone, on the Android emulator, light, dark and with animations
  off; not on a real phone, not on an iPhone, and not in a computer's own window.
- **The launch splash: the logo by itself** (0.12.53; Matt, 2026-11-27: "remove the uplink logo from the squircle on
  the loading page. and make it twice as large"). The small window a computer's app opens with while it looks for an
  update (`lib/desktop/ui/launch_splash.dart`) drew `GhostLogo`, the mark at 4rem inside a black tile of 5rem. It
  draws the mark alone now, 8rem across, in the page's ink (the mark's picture is white on nothing, and a light page
  is white too), with less room under it. `test/launch_splash_test.dart` holds it to that and reads the picture
  before it looks, where the first page of a run was drawn without it. Released the same day as the site's previews
  of the app lost the app's notice about RCS chats (Matt: "Update the rcs message to not show up on the website app
  previews"; `site/index.html`, the phone's list and the computer's window): the app still shows that notice to
  whoever it is for.
- **Becomes the default SMS app**: the first screen asks Android for the SMS role. Every existing conversation is
  there straight away, because messages live in Android's own SMS/MMS database (the Telephony provider), not the
  app. Switching back to another SMS app loses nothing.
- **A removed device stops being the account, on the account's own word; the app in a browser** (not released; the
  `web` branch, with its three reviews). A device removed from Settings › Me › Signed in on these devices is handed the
  account's signed removal by the relay (`relay/lib/accounts.dart`, kept through every backup brought up to date) and,
  having checked it, deletes everything of the account if it is an iPhone, a computer of its own or a browser
  (`lib/account/account.dart` `check`); an Android phone, or a computer linked to one, forgets the account's words and
  keys as before. **Release order: deploy the relay first** (`node tool/deploy-relay.mjs`, with
  `GHOST_APP_ORIGIN=https://app.gogho.st` in its env), then the apps: a relay from before keeps no removals, and under it
  a removed iPhone or computer only forgets the words and keys, as the release before did. app.gogho.st then needs its
  DNS record and `node tool/deploy-site.mjs --caddy --app build/web-app` (`docs/OPEN_NETWORK.md`, part 6).
- **A saved recording opens in the mixer** (0.11.8, not released; Matt, 2026-11-21: "I'd like to be able to open
  recordings saved from calls in the multi track view with the mixer"). Recordings › a recording › Open in the mixer:
  lib/voice/recording_playback.dart decodes each person's track to 48 kHz mono on the device (ghost/scribe `decode`,
  beside Scribe's own decoders: android Scribe.kt, macos/ios Scribe.swift, windows/runner/speech.cpp), kept under
  recordings/opened/<id>, and the timeline and mixer draw from it through RecordingDesk, which CallRecorder also is. A
  player per voice (media_kit; video_player on the iPhone, which can't go past 0 dB) plays them together, the others
  kept within 50 ms of the first; the meters are read from the samples at the playhead. Save mix makes a new recording
  (CallRecorder.makeMp4, `from` in recordings.json): everyone mixed as the faders stand, each voice as it was.
  integration_test/recording_playback_test.dart on an emulator: opened in 0.6 s, each voice's loudness as made,
  played 2.5 s in step, and the saved mix right with one voice muted and another halved.
- **Calls: the other side's video, relay first, Windows' microphone** (0.11.6; Matt, 2026-11-21: "Video
  is not working on both ends it only shows our local video also the audio device selector doesn't seem to be working,
  connecting over the relay also doesn't seem to be working or the device picker is not working in windows", then
  "Try to negotiate over the relay first"). A received picture arrives in no stream (its sender names none) and was
  added to the sound's received stream, which flutter_webrtc refuses natively ("stream is null" on Android, the Mac
  and Windows) while its Dart list says it took it: every remote tile drew nothing. Received tracks now go into a
  stream made on the device (`_RtcPeer._took`, one at a time), sounds kept apart for their volume
  (integration_test/call_video_test.dart: two calls on one device draw each other at 960x540). The hub's TURN
  server is tried first, alone (`r`), and every path second (`a`), by the side that offered; 15 s without
  connecting counts as failed. Windows' WebRTC takes the microphone from `optional: [{sourceId}]` and reads
  `deviceId` as the speaker, so it was always the first microphone.
- **Unfinished uploads are listed, and can be removed to free their room** (0.11.5, not released; Matt, 2026-11-21:
  "I need a way to see partially uploaded files, the oddysey uploaded partially but then disconnected when I
  restarted the app it stopped uploading but kept the space reserved"). The relay's space info names each blob not
  finished yet (`parts`: id, who started it, size, how much is there, when it last moved; relay/lib/files.dart
  `_info`), and FilesStore.unfinished lists those no transfer on this device holds: another device's, one sent from a
  space's chat (never on the queue on disk), or one from before a reinstall. The Files screen shows each as
  "Unfinished upload" with its bar and Remove for whoever started it, the owner, or a role that may remove it
  (removeUnfinished: DELETE on the blob, the roster shown where needed). An upload the queue does pick up shows what
  the relay has at once and says "Checking it before going on · n%" while a big file is hashed again before more of
  it goes (minutes for a film), where before it sat at nothing and looked stopped.
- **Calls fall back on the relay where no direct way through is found** (0.11.4, not released; Matt, 2026-11-21:
  "Sometimes calls are not negotiating in voice chats and I can't connect to another person, if p2p fails please
  connect over voice through the relay"). Calls had public STUN servers only, so two devices behind strict routers
  (mobile networks, office and hotel Wi-Fi) never connected, and a failed connection was dropped for good. The hub
  now hands whoever joins a room a day's username and password for a TURN server (coturn) beside it
  (relay/lib/turn.dart: coturn's use-auth-secret credentials, `GHOST_TURN_SECRET` and `GHOST_TURN_URLS` in the
  relay's environment; HubCarrier.callRelay). Each connection tries direct and relayed paths at once and takes the
  best; where one still fails, the side that offered starts over once through the relay alone, its offer marked
  `r` (VoiceSession._failed, FallbackMedia in lib/voice/voice.dart; RtcMedia; site/join/voice.js the same). What
  the relay passes is WebRTC's own DTLS-SRTP, keyed between the devices. Off until coturn runs on the box and the
  relay has the secret; with neither, calls are as before.
- **The voice changer, live in space calls** (0.11.1; Matt, 2026-11-20: "I'd like the voice changer to
  work in spaces calles in real time", and ElevenLabs chosen over effects on the device, with its delay). ElevenLabs
  changes whole recordings, so a call goes a phrase at a time: the microphone engine's live mode (native/voicefx,
  `voicefx_live`, `voicefx_take`, `voicefx_feed`, in the capture hook on the phone, Mac and Windows) keeps what is said
  at 16 kHz instead of sending it and plays into the call only what it is fed; `LiveChanger` (lib/voice/live_changer.dart)
  takes it every 100 ms, `PhraseCutter` cuts it at pauses of 550 ms (4 s at most, 250 ms of lead-in, nothing under
  250 ms of speech), each phrase goes as WAV to `VoiceChanger.convertPhrase` (`/v1/voice-changer/<voice>`,
  `output_format=pcm_24000`) and the PCM back is fed in; behind by more than three phrases, the oldest is dropped.
  Nothing is sent while muted; refused, nothing of the voice goes out and `LiveChangerLine` over the call says why,
  with My own voice. Settings › Voice changer › Change my voice in calls, live (off by default). Not heard in a real
  call yet. Tests: live_changer_test, native/voicefx/test/run.sh.
- **The recording's mixer is a full-screen drawer from the banner, not a floating pill** (0.11.1;
  Matt, 2026-11-20: "make the recording plugin banner have a button for "mixer" and have it open a drawer full screen
  with the audio tracks and whatnot instead of the floating pill"). The recording line over the call
  (`RecordingBanner`) has Mixer beside Stop; `showRecordingMixer` opens `RecordingMixerDrawer`, the same timeline and
  mixer (`RecordingTimeline`, `fullScreen`) filling the window, sliding up. Its arrow closes it, and it closes itself a
  moment after the recording ends, so the saved toast shows over the app. `RecordingFloat` and its pill are gone from
  both apps' frames. Tests: recording_float_test.
- **Auto leveler, a plugin that brings everyone in a call to the same loudness** (0.10.8, not released; Matt,
  2026-11-20: "build the auto leveler plugin that levels everyone's voice levels"). `lib/voice/leveler.dart`
  (`LevelerCore`, `AutoLeveler`) and `lib/plugins/auto_leveler.dart` (id `autoleveler`, device or circle). It reads
  how loud each person arrives from WebRTC's own audio level, which is measured before this device's volume, learns
  each voice's speaking level over a few seconds, and turns them toward -22 dB, at most about 9 dB either way. The gain
  multiplies each person's own volume and the output volume in `RtcMedia._apply`; nothing is sent. A person's sheet in
  a call says what it is doing to them. Not heard in a real call yet. Tests: auto_leveler_test.
- **Stickers in Telegram, Signal, WhatsApp and Matrix chats stand on their own** (0.10.7, not released; Matt,
  2026-11-20: "stickers in telegram chat and others render inside chat bubbles instead of transparent backgrounds when
  sent and when recieved"). A sticker is its own kind of picture (`InboxMedia` kind `sticker`), drawn at most 9rem a
  side with nothing behind its see-through parts and no bubble round it (`InboxSticker`, `isStickerAlone`); a sticker
  with words or a quote keeps its bubble. Each network says which are stickers: Telegram's `messageSticker`,
  WhatsApp's pointer kind, Matrix's `m.sticker`, and Signal's helper marks its sticker attachment (`"sticker": true`,
  sidecar/signal). One of Uplink's own stickers goes to Telegram as a Telegram sticker where it is WEBP (a PNG one goes
  as a picture), and to the others as a picture shown here as a sticker.
- **Reactions in spaces and circles** (0.10.6, not released; Matt, 2026-11-20: "add reactions after done to spaces and
  circles"). Press and hold (or right-click) a message in a space's or a circle's chat: the reaction row from texts
  (`reactionChoices`, `ReactionPickRow`) sits over its menu. A space's bubbles wear them as stickers, as texts do
  (`ReactionStickers`); a circle channel's lines have pills under them, each emoji with how many gave it, yours ringed,
  pressed to put yours on or take it off, and a + for another (`ReactionChips`). Each person's each emoji on a message
  is on or off with when it was said, the newest word winning (`lib/voice/space_reactions.dart`), so it ends the same
  on every device whatever order the words come in; one person's phone and computer count once. Said in the room as
  `react`, kept by the hub for devices that were away, and handed over with the history (`reacts`); kept on the device
  beside the polls' votes.
  - **In read-only spaces everyone may react**: only posting is the admins'. The relay takes reactions as a packet
    kind of their own (`toRoomReaction`, 4: kept, to everyone, at most 512 bytes), which a reader in a read-only room
    may send, and passes them on with that first byte, so the apps take nothing but a reaction from one: the hub still
    refuses a reader's words and an app still drops them. A relay from before (until this one is deployed) doesn't say
    `react` in its hello; the apps then send reactions as ordinary kept packets, which work everywhere but a read-only
    space, where that relay refuses a reader's.
  - Tests: space_reactions_test (pictures `test/shots/space-reactions-*`), relay read_only_rooms_test.
- **Welcome messages, a welcome space and read-only spaces** (0.10.6, not released; Matt, 2026-11-20: "add - Welcome
  messages for new members and allow setting a "welcome" channel as well as read only channels for system messages
  and admin / moderation announcements"). Circle settings › Welcome, for whoever may change the circle
  (`lib/ui/circles/circle_welcome.dart`, `lib/circles/welcome.dart`):
  - **Welcome message and welcome space**, kept in the circle's signed manifest (`wl`: the words, and the space's seed).
    A newcomer's app opens the circle on the welcome space (on a phone too, as soon as a link's circle has its
    manifest: `AppShell.openCircle(land: true)`), and that space's chat starts with the welcome as a card, "{name}"
    in it being whoever reads it. Nothing is sent: every app draws it from the manifest, so it is there for someone
    who joined while the admins were away. A wide window opens a circle on its welcome space too.
  - **Read-only spaces**: Space settings › Read-only (`rdo` in the space's entry). Only the owner and the admins (whom
    the owner granted, as every role that can change the circle, its spaces or its roles makes its holder) post
    there; everyone else sees "Only admins can post in # …" in the box's place, and an admin sees a line saying
    everyone else reads. Held three ways: the box isn't offered; every member's app drops anyone else's words, edits,
    votes and passed-on history there (`HangoutRoom.mayPost`); and the relay itself holds them to it. A read-only
    space's chat is a room of its own on the relay whose name is made from 16 bytes of the space's seed and the
    circle owner's public key (`readOnlyRoomOf`, relay `Hub.anchoredName`), joined with what makes the name and the
    circle's owner-signed admin list (`ro` in the join, `anchor` when the list changes), so the hub can check whose
    room it is: it refuses to keep anything from anyone else (`{"ro": "refused"}`) and passes what else they say
    (who they are, asking for history) to the owner and admins alone, so a changed app can't put words in front of
    the other members. Read-only rooms are apart from ordinary rooms of the same name, and messages stay on the device
    under the space's own room, so a space made read-only (or opened again) keeps what was said in it; what the hub
    kept for the old room for others' closed phones is not carried over. An older app sees the space as an ordinary
    one in the old room, which current apps have left.
  - **System space**: a read-only space where each member's app writes, for that member, the circle's comings and
    goings as they are heard: who joined (from the joins the circle's room carries), who was kicked or banned, who became or
    stopped being an admin (from the manifest's changes), as small lines among the admins' announcements
    (`CircleSystemNote`, kept on the device as `circles_system`, 200 to a circle). Chosen in Circle settings ›
    Welcome; it becomes read-only as it is chosen, and stops being the system space if opened again.
  - Not drawn in the Dial-Up look's transcript, whose chat is its own. Needs the relay deployed for the hub's half; a
    relay from before takes `ro` as an ordinary join (everything still works, held by the apps alone).
  - Tests: circle_welcome_test, circle_welcome_screens_test (pictures `test/shots/circle-welcome-*`), relay
    read_only_rooms_test.
- **The Marketplace, and plugins from other developers** (not released; `lib/plugins/pack/`, `lib/market/`,
  `lib/ui/market/`, `relay/lib/market.dart`; Matt, 2026-11-20: "This is a lengthly feature request, I would like users
  to be able to develop and submit their own plugins to our plugin marketplace and I'd like to be able to verify them for
  the store through a review process. Please include documents on how users can develop plugins, please add a developer
  setting for users to be able to manually upload plugins for development testing and a listing process. Move plugins
  out of settings into a marketplace button on the navigation rail with a marketplace icon. Add a submission area with a
  form to accept an icon, description, plugin tags, etc"). A plugin from another developer is a pack: one
  `<id>.ghostplugin` file of JSON in the format `ghost-plugin/1`, its manifest, rules and icon and nothing that runs,
  compiled into the extension points the built-ins use (`lib/plugins/pack/`: `manifest.dart` checks it, `phrases.dart`
  finds words with phrases and bounded tokens in place of regular expressions, `pack_plugin.dart` runs it through
  `gated_host.dart`, `installed.dart` keeps what is installed in the app's `plugins` folder and checks it again at every
  start). A pack sees only one-to-one texts from numbers not in the contacts, not encrypted, and never acts on one with a
  sign-in code. Its switch is `plugin_x<id>`, and the indexes `plugins_store`, `plugins_dev`, `plugins_floor` (the
  highest version ever installed, so no older one comes back) and `plugins_paused` (a pack too slow five times in ten
  minutes). The store is `/market` on the relay (`relay/lib/market.dart`, `market_pack.dart`, `market_store.dart`):
  requests signed with the hub key over `ghost-market v1` words, every check made before a body is read, submissions,
  the review queue, reports, a daily sweep and `GHOST_MARKET_*` limits. Matt reviews in Settings › Admin › Plugin review:
  an approval is his key's signature over `ghost-market approve v1`, the id, the version and the package's SHA-256,
  checked against `marketReviewKeys` (empty until he gives his key) when a plugin is added and at every start;
  `ghost-market revoke v1` withdraws a version, with its reason signed, and `ghost-market retire v1` retires a key.
  Plugins left Settings for a Marketplace ring (`Lucide.store`) between Archive and Settings on the rail, the dock and
  Dial-Up's taskbar ("Market"): Discover, Added, Updates, Submit a plugin (the plugin, its icon, description, category,
  colour, tags, screenshots and notes; `lib/ui/market/submit_screen.dart`), My submissions and the review queue.
  Settings › Developer › Plugins in development loads one from a file, the clipboard or a link, with Reload and Try it,
  and the API has `plugins.devInstall` and `plugins.devRemove`. Nothing from other developers on iPhone. Docs: "Build a
  plugin" on gogho.st/docs (`docs-src/pages/build-a-plugin.html` and eight more), `docs/marketplace.md` for whoever
  maintains it, and two example packs in `examples/plugins/`. Tests: pack_canonical_test, pack_phrases_test,
  pack_format_test, pack_plugin_test, pack_registry_test, pack_review_test, pack_words_test, pack_installed_test,
  pack_examples_test, api_plugins_dev_test, marketplace_test, market_discover_test, market_submit_test,
  market_mine_test, market_review_test, market_state_test, dev_plugins_settings_test, docs_slugs_test, and the relay's
  market_pack_test, market_test, market_config_test and handles_test.
- **Souls, special badges and the admin page** (0.9.36, not released; Matt, 2026-11-19: "Build a new points system into
  the app called souls ... display the points in the top bar next to the feedback button with a flame icon ... a simple
  admin page for me to login to ... only my matt account ... see all users who signed up on the relay and issue special
  badges and souls"). The relay keeps each install's souls, its special badges and a log of what was given
  (relay/lib/handles.dart: `souls?`, `admin-*`, `specialBadges`), and now the usernames themselves for the admin list
  (`_shown`, from each claim and each hello; before, only their hashes). The count with its flame is beside Share
  feedback (`lib/ui/souls.dart`, `SoulsChip`; on the Mac in the title strip), told as souls are given. Badges show
  beside names where the verified badge does and by name on profile cards (`lib/ui/special_badges.dart`), told with the
  verified answer. Settings › Admin (`lib/ui/admin_page.dart`), in developer mode for @matt only: signed in with a
  username and password made by `tool/admin-password.mjs` (the relay keeps the password's salted, 100 000-times SHA-256
  hash: GHOST_ADMIN_USER, GHOST_ADMIN_HASH; GHOST_ADMIN_NAMES says which accounts may try, `matt`), five tries an
  hour, signed in only while connected. Tests: souls_test, relay handles_test.
- **An emoji picker of the app's own; Blocked beside Add** (not released; Matt, 2026-11-19: "roll an in house emoji
  picker we should be able to pull the code out from other apps we've built", "move blocked to the right of the add
  friend button"). Ghost Keyboard's emoji data and search ported (`lib/emoji_data.dart`, `assets/emoji/emoji.tsv`,
  emojibase MIT; Emoji 15.0 and older, so nothing draws as a box), in a sheet like the sticker sheet
  (`lib/ui/emoji_picker.dart`): search by name, keyword or shortcode, a skin tone, a tab per group with Recent first.
  It stays up while emoji are picked into the box at the cursor; every composer's Emoji opens it in place of the
  computer's own panel. Contacts' Blocked is a round button beside Add, not a row. Tests: emoji_picker_test.
- **Plugins' messages as cards** (0.9.33, not released; Matt, 2026-11-19: "use icons for starting and stopping
  recording and allow plugins to render messages like these as cards with iconography and details"). A space's
  message may carry a plugin's note (`lib/voice/plugin_note.dart`, `pn`: plugin id, kind, short details) beside its
  words, which older builds, the browser page and previews show. `GhostPlugin.card` makes a `PluginChatCard` of it
  (icon on the plugin's hue or on red, title, line, facts with icons), drawn by `lib/ui/plugin_note_card.dart` in
  place of the words in every chat look. Record call's started and stopped are the first. Tests: plugin_cards_test.
- **Sign up with Discord, Telegram or Signal** (0.9.31, not released; Matt, 2026-11-19: "add a sign up with discord
  sign up with telegram or signal option where it pre populates your connection, loads your picture and username and
  status"). `lib/ui/sign_up_from.dart`, on the welcome and on Settings › Me › Profile until a username is claimed.
  Discord: the relay's OAuth sign-in (relay/lib/handles.dart), which links it as Settings › Me does and hands the
  install `about` (name, picture address) as it signs in, never kept. Telegram and Signal: connected as Settings ›
  Networks connects them, then `InboxNetwork.ownProfile`. The form is filled; nothing is claimed or sent until
  Continue. Signal's own profile is read with the sidecar's `who` for this account's ACI (not yet tried on a real
  account). Tests: sign_up_from_test, relay handles_test.
- **Joins told of; a circle's link that brings the app with it** (0.9.27, not released; Matt, 2026-11-19: "add join
  notifications for memebers in circles", and "make a route to allow people to click a link on their phone or desktop
  to join a circle, have it prompt them to download the app if it's not downloaded already and then have it redirect to
  the circle after they sign up for their account").
  - Coming into a circle, a device says so once in its room (`joined`, with its name and when), kept by the hub for
    whoever is away. Every other member is told of a join after their own, once per person whichever of their devices
    said it (`circles_joins`), unless it is days old: a notification on a phone in the background (`circle:<seed>`,
    which opens the circle), a toast with Open in the app. Settings › Notifications › Joins in circles turns it off.
    Joins also name people in the members list.
  - site/join, for a circle's link: the download for the device it is opened on (Android, Mac, Windows; the home page
    otherwise) and three steps. Get the app copies the invite; the app reads the clipboard once, on a new install's
    first setup with no circles yet, and joins and opens the circle (`lib/circles/pending_link.dart`). Open in Uplink
    opens `ghostmsg://join/#c.…`, which the Android app (MainActivity), the Mac's (CFBundleURLTypes,
    AppDelegate) and Windows' (`windows/runner/links.cpp`: the scheme registered for the user at each start; a second
    copy hands the link to the running one by WM_COPYDATA) take, on "ghost_desktop/links" (`lib/desktop/links.dart`).
    A link opened while the app is still being set up is held and opened once it is.
  - Tests: circle_joins_test.
- **Voice changer, a plugin: voice messages in another voice, by ElevenLabs** (0.10.8, not released; Matt, 2026-11-20:
  "I want it to have the same vocal queues as the speaker not just transcribe and re speak what they say"; "build it as
  a plugin"). `lib/voice/voice_changer.dart` sends a finished recording to ElevenLabs' Voice Changer
  (`POST /v1/voice-changer/{voice}`, `eleven_multilingual_sts_v2`, back as `mp3_44100_64`), which is speech to speech:
  the delivery is kept, the voice swapped. The person's own key and a voice from their own account's list
  (`GET /v2/voices`), kept in one 0600 file (`voicechanger/elevenlabs.json`), never among the app's choices and never
  shown again. Hooked where a space's chat and a network's chat finish a voice message (`VoiceChanger.forSending`); a
  recording that could not be changed is never sent as it was. Signal, WhatsApp, Matrix and the account helpers say an
  MP3 is one. Pages: `lib/ui/voice_changer_ui.dart`; plugin `voicechanger` (`lib/plugins/voice_changer.dart`), device
  only, with a section of its own in Settings.
  - Tests: voice_changer_test, against a server standing in for ElevenLabs (pictures voice-changer-*).
  - Not yet: tried with a real ElevenLabs key (the paths and fields are from their reference, read 2026-11-20). Not
    in ordinary texts (the phone sends those itself, `voiceSend`), not in calls (ElevenLabs wants the whole recording),
    and only where voice messages are recorded: an Android phone.
- **Soundboard, a plugin for calls and whole circles** (0.10.8, not released; Matt, 2026-11-20: "build a soundboards
  plugin for circles"). Pads in a call (`lib/ui/soundboard_screen.dart`, from the call's menu and the space's header)
  that play a short sound on every device in it (`lib/voice/soundboard.dart`, `lib/plugins/soundboard.dart`). No sound
  is sent: the pad's id is said in the call's room (`sb`), and each device plays its own copy through the app's player
  (`VideoEngine`), at a loudness of its own or not at all (`soundboard_volume`, `soundboard_quiet`); nothing while
  deafened; no more than six from one person in ten seconds; ten seconds at most. Twelve sounds of the app's own
  (`assets/soundboard/`, synthesized by `tool/soundboard_sounds.py`, nothing recorded). A circle's own, up to 16 clips
  of 1 MB, added by whoever may change it: each sealed where the circle's banner is kept (`Circle.bannerChannel`) and
  named with its key in the signed manifest (`pl.soundboard.snd`), so a device plays only what its own list has, never
  a file someone names in a call. A line over the call says who played what.
  - Tests: soundboard_test (pictures soundboard-*).
  - Not yet: heard on a device. The app's sounds have not been listened to by anyone, and nothing has been played in a
    real call (in particular an Android phone in a call, whose sound goes through the call's own audio mode). A removed
    clip's sealed file stays on the relay.
- **Plugins for whole circles: Record call, Scribe, Live captions, Watch together, and SMS spaces** (0.9.21, not
  released; Matt, 2026-11-19: "Start with the recording plugin, then scribe, then a special space in the circle called a
  "SMS Space" to text members, Live captions, and watch together"; "Some plugins should be serverside / cirlce side as
  well"). A plugin says where it may be on (`PluginScope`: this device, a whole circle, the server); a circle's owner or
  an admin turns one on for everyone in Circle settings › Plugins, kept in the circle's signed manifest (`pl`). Calls
  have places for plugins: the call's menu in every design (`Slots.callControls`) and lines over the call
  (`Slots.callBanner`). Server plugins are a scope only so far: nothing runs on the relay yet.
  - **Record call** (`lib/voice/recorder.dart`, android `CallRecorder.kt`, macos/ios `CallRecorder.swift`,
    `lib/voice/mp4_names.dart`): one MP4, track 1 everyone mixed (the default), then one AAC track per voice, named
    (`udta/name`, `udta/©nam`, the handler's name). Each other person's decoded sound is tapped natively
    (`AudioTrack.addSink`, `RTCAudioTrack.addRenderer`), this device's own after VoiceFx, each to its own file held to
    the clock, encoded and joined at the end. Everyone is told by a red line over the call whatever their plugins, and
    asked; only voices whose own device said yes (`ry` in the call's `me`) are in it. Recordings stay on the device
    (Recordings: play with a track per voice, share, save, send to the space). Not on Windows.
  - **Scribe** (`lib/voice/scribe.dart`, android `Scribe.kt`, macos/ios `Scribe.swift`): a recording written out by
    the device's own speech recognition, each voice's track on its own, cut at pauses, lines named and timed; a line
    summing it up on a phone with its model; kept as `.txt` and as `.srt` subtitles the player shows. Android 13+.
  - **Live captions** (`lib/voice/captions.dart`, android `LiveCaptions.kt`, macos/ios `LiveCaptions.swift`): each
    device writes out its own voice while anyone in the call wants captions (`cw`), and says the words in the call's
    room (`cap`); others' lines are translated where Translate is added.
  - **Watch together** (`lib/voice/watch_together.dart`): a Files-space video or song played on everyone's device in a
    call from its own sealed copy; play, pause and where it is said in the call (`wt`), a player more than 1.5 s out
    moved.
  - **SMS spaces** (`lib/circles/sms_space.dart`, `lib/ui/sms_space_ui.dart`): a circle's texting space whose people
    without the app are in it by text from one member's phone (`CircleSpace.extra.sms.by`); their numbers kept on that
    phone alone; messages out as "Name: words", replies in marked 📱, STOP takes someone out.
  - Checked: two-member protocol tests for each; on an emulator, a four-track MP4 read by ffprobe and Scribe writing out a
    two-voice recording; the Mac's encoder on its own. Not yet: a real call between two devices recording, captions or
    watching; real texts through an SMS space.
- **Signal: group names, and sends that say why they stall** (0.7.42, not released; `sidecar/signal/main.go`,
  `lib/inbox/signal.dart`; Matt, 2026-11-16: "Sending signal messages get stuck on sending... and the group titles
  are not coming through", then "It says bad state signal took too long to answer").
  - Group names: the app asked for groups once, on linking, when the helper's store has none (a group is known only
    from its first message, which carries its key), so every group stayed "Signal group". The helper now looks a
    group up the first time a message from it arrives and says a `group` event (title, members, picture); the app
    also asks for groups again when the connection comes back, at most once a minute.
  - Sends: the app waited 30 s for a send while the helper allowed itself 90, so the app gave up first and the
    message sat on sending with "took too long". The helper now gives a send 60 s and the app waits 75, so the
    helper's own error arrives and the message is marked failed with it. The helper logs each request and each send's
    stages with their times to `signal.log` beside its store and to standard error, which the app now passes to the
    Developer log (its own lines and signalmeow's warnings only; no message's words). Why Signal itself is slow to
    take a message is not known yet: the next stuck send says where in that log.
- **Files-space videos stream as they play** (0.9.10; `lib/files/file_stream.dart`; Matt, 2026-11-18: "do we need to
  download the whole file to play? would it be possible to setup streaming and buffering of the file?", then "yes build
  it"). A video or audio file in a Files space plays from a server on the device (127.0.0.1, a random port, a 128-bit
  token in the address) that answers byte ranges by fetching only the sealed chunks needed, decrypting and checking each
  on the device, and reading 8 MB ahead. Chunks are kept as they come; once all are in, they become the normal download,
  checked by SHA-256. Other partial caches are held to 1 GiB and 14 days. The scrubber shows what is loaded; a spinner only
  while stalled; nothing spins past 20 s (it says why, with Open with another app, which downloads the rest with its
  progress). Android allows cleartext to 127.0.0.1 alone. Tests: files_stream_test, video_stream_screen_test.
- **MKV and MP4 in the app's own player, everywhere** (0.9.8; `lib/ui/video_engine.dart`, `lib/ui/video_screen.dart`;
  Matt, 2026-11-18: "add support for playing mkv video files and mp4's within the app in a player themed by glacier UI").
  A computer plays videos inside the app now, in the same Glacier player as the phone, by media_kit (libmpv: MKV, WebM,
  HEVC, AV1 ...; LGPL builds on the Mac), in place of the window of its own it had (DeskVideo.swift keeps only the poster and
  the temp folder). The phone stays on ExoPlayer, which reads Matroska. An iPhone plays MP4 and MOV but not MKV (it says
  so). On a computer: space, arrows, M, F for full screen, Esc, a volume slider, a mouse scrubber; a file nothing here can
  play says so, with Open with another app. The Mac and iPhone builds use CocoaPods now (media_kit has no Swift Package
  Manager support): `pod install` is part of a build. About 23 MB more on the Mac. Tests: video_controls_test.
- **Uplink accounts: recovery words, an Ethereum-style address, a password and the number** (0.9.4–0.9.5; `lib/account/`,
  `lib/ui/account_screens.dart`, `relay/lib/accounts.dart`; Matt, 2026-11-17: "We need to have a way to login to existing
  accounts. We might need to add password based authentication as well as SMS verification for verified numbers", and
  "i also want accounts to be generated based on ethereum type addresses with a recovery seed we can back up"). Creating
  an account makes 12 BIP-39 words; from them a secp256k1 key at m/44'/60'/0'/0/0 and its EIP-55 address (the account's
  id), and the Uplink identity (HKDF). An install that already had an identity keeps it, bound to the address. A backup
  sealed twice (Argon2id of the password, 64 MiB/3; and a key from the words; AES-256-GCM, the address bound in) is kept
  on the relay, which never sees either. Signing in: username + password (the relay hands the copy over only on a proof
  from the password, 10 tries an hour per account, plus a texted code where the account has a verified number), or the
  recovery words alone. Every device signed in is the same identity at once (below). Tests: account_crypto_test
  (BIP-39/32, EIP-55, HKDF, Argon2id vectors), account_flow_test, relay accounts_test.
- **Profiles: a picture, a status, and a card behind every "@"** (0.9.21, not released; Matt, 2026-11-19: "build a
  profile section in the app that allows us to set profile pictures and status messages, when clicking on a @mention
  anywhere including signal and telegram chats show this profile popup with actions available for the user in context
  of where it's placed when using telegram and other outside apps we should proxy through any profile information their
  APIs make available and in app it should have a small input to send a DM to a user").
  - Settings › Me › Profile has a picture (square and small, made as a circle's is: `pickCirclePicture`) and a status
    line (80 characters). Both go to friends with the name and line (`p`, `st` in the profile; a build from before
    passes over them). In a space the greeting says the status and a mark of the picture (`ph`); the picture itself is
    asked of its owner when someone opens their card (`pic?` / `pic`), so greetings stay small (lib/me/pictures.dart).
  - Pressing an "@" opens the person's card (lib/ui/profile_card.dart, `showProfile`): picture, name, username, status
    and line, then what can be done from there. In a space: mention them back and the members. On Uplink: open the chat,
    add them as a friend or answer their request, copy the username, and for a friend a field to write to them without
    leaving the page. In a text or an Uplink chat an "@username" written in the words is pressable too (`handleMentions`).
  - Telegram and Signal: mentions come through (Telegram's text entities; Signal's mention ranges, whose placeholder
    becomes "@Name"), and the card shows what their APIs give (`InboxNetwork.profileOf`): Telegram's name, username,
    bio, photo, emoji status and last seen; Signal's name, number, avatar and about line. Message them there, copy the
    username. The Signal helper (sidecar/signal) sends the mentions and the about line; the next release builds it.
  - Tests: profile_card_test, inbox_mentions_telegram_test, inbox_mentions_signal_test, sidecar main_test.
- **Pictures full screen** (0.9.25, not released; Matt, 2026-11-19: "when clicking a picture in a chat, like in a circle
  make it a full screen overlay"): a picture or GIF in a space's or circle's chat, and a Telegram or Signal photo, opens
  over everything on a dark ground (lib/ui/picture_overlay.dart): its small picture at once and the file as it comes,
  pinched or scrolled to zoom, a tap, Escape or the cross to go back, and … for the file's own page (Save, Share).
  Tests: space_chat_files_test.
- **Removing someone from a circle; every member's card** (0.9.24, not released; Matt, 2026-11-19: "add the ability to
  remove members from a circle as an admin", then "clicking on a member in the member list should also show the users
  profile popup with linked numbers, and other details in addition to things like changing the role").
  - The owner removes anyone but themselves, an admin anyone but the owner and admins (`CircleManifest.mayRemove`); an
    admin removed stops being one. It is said in the circle's signed manifest (`rm`), so every member's app leaves them
    out: not listed, not heard in its spaces or calls. Their own app leaves the circle, says "You were removed from …",
    and leaves again if they come back by its link. Let back from the same card. A build from before knows nothing of
    it, and anyone keeping the circle's link and an older app could still read it: a removal is not a new key.
  - Pressing a member opens their profile card, with their roles and whether they are on, then the circle's actions as
    this device may take them: give or take away each role, make or stop an admin (the owner), remove.
  - A profile can show friends its number and linked accounts (Settings › Me › Profile, off until switched on); the card
    lists them, with Text and Message on the network where it is linked here.
  - A circle's banner (Matt, 2026-11-19: "make circles have a background image for the header like discord does and make
    the circle profile picture larger"): a wide picture, three by one, chosen in Circle settings › Overview, across the
    top of its sidebar (`bn` in the manifest, at most 26,000 characters so it still goes in one packet with the
    picture); a circle without one shows a wash of its colour there. The picture beside its name is larger, and its
    spaces a step smaller again ("make the spaces slightly smaller still in the sidebar on circles").
  - Tests: circle_remove_test.
- **One identity on every device, in circles and spaces too** (0.9.20, not released; Matt, 2026-11-19: "when i join a
  server on my other logged in machines it's joining as a new matt every time instead of reusing my existing keys and
  owner account, when I login on ghost i should have the same identity across all devices"). Every computer paired with
  a phone was in each circle and space under a key made for it alone (`voice_key`), even after taking on the phone's
  identity or signing in, so each was another Matt and never the owner.
  - Spaces, circles and Files spaces ride the install's own hub connection under its identity wherever it has one
    (`Voice.separateKey`: only a paired computer that has not yet taken on the phone's identity keeps a key of its own).
  - A call moves to the device that comes in last, as Discord does: it says `moved` on joining, another device of the
    same identity leaves, and everyone else lets go of the connection they had and takes the new one's offer.
  - A space's chat no longer counts one's other device as someone here, and greets a person's second device (`hi`
    with `q`), which the relay announces to nobody.
  - What an old key made or was is carried over once (`Voice.carryOver`): a paired computer's `voice_key`, and the
    identity an install had before signing in (`was_key`, kept beside the account's words). That key makes the identity
    an admin of every circle and space it owns, and says in each circle's room, signed, that its id is the identity's
    (`was`, kept by the hub); every device then lists the two as one person (`Circles.sameAs`).
  - A circle known only by its link is never signed over. Choices are written before the app starts again (a paired
    computer's sign-in came back signed out, its last choices lost as it closed), and a sign-in cut short that way is
    taken up again at the next start from the words in the vault (`Account.resume`). The start-of-day check with the
    relay waits for the hub, which it never reached before, and sealing the backup again keeps what another device put
    in it. A paired computer takes the phone's username and name where it has none.
  - Tests: one_identity_test (a stand-in relay with several devices of one identity). Not seen on real devices yet.
- **Circles grown up: invites, a circle's dock, members, inviting contacts by text** (0.9.4–0.9.5; Matt, 2026-11-17:
  "Finish the missing pieces", then a run of asks the same evening). Circle invites wait for Join (a banner, a card on
  the Circles tab, Not now / Invites); gogho.st/join opens in the Android app (App Links, site/.well-known/assetlinks.json).
  The Circles tab lists only circles. A circle's dock while it is open: Home, Spaces, Members, New space, Settings;
  the main dock's places close a circle first; leaving a circle's call lands back in the circle. Members is a drawer
  with Add people at its top; circle settings sit beside Add people. Add people suggests friends first, then contacts,
  and texts those not on Uplink (after a confirm showing the words); the invite waits on the relay (`/invites`, sealed by
  a key from their number, 30 days) until they verify that number. A space's header has its kind, name and a signed
  description (`about`). Contacts have a Friends filter. The gap under the composer matches the dock's. Dial-Up's
  sidebar is wrapped in its bevel (no teal strip). Files: entries signed by their author and chained, moderator
  deletes free the blob (owner-signed roster), uploads checked before the body, every relay limit set by env. The Mac
  has its own title bar back for now (MacChrome.own). Plugins head Settings. A call's minimise is a back arrow.
  Tests: circles_invites, circle_dock, circle_call_leave, circles_tab, contacts_friends, invite_people, space_about,
  files_space_signed, files_space_share_in, relay invites_test and files_hardening_test.
- **Circles, and Files spaces** (0.9.2; `lib/circles/`, `lib/ui/circles/`, `lib/files/`, `lib/ui/files_space/`,
  `lib/net/file_seal.dart`, `relay/lib/files.dart`; Matt, 2026-11-17: "remove all of the code related to the server UIs and
  make a new design ... with it's own sidebar full of spaces each space should be able to act as a chat and a voice chat,
  or just a texting space. Additionally add full functionality for filesharing in a space when the space is designated
  a Files Space", then "Lets remove the other views and focus on the list view"). The server preview and the Servers tab
  are gone; the Circles tab is in their place, with spaces outside circles, space groups and linked Discord servers
  under the circles. A circle has a name, colour, icon and picture, and a list of spaces under headings, each one of
  three kinds (`k`: chat and voice, text, Files). The list is an owner-signed manifest (admins the owner grants may sign;
  an owner-signed generation makes removing an admin final) gossiped sealed in the circle's own hub room; links are
  `gogho.st/join/#c.<seed>...`. A Files space keeps its files on the relay (`/files/`), each sealed end to end in 256 KiB
  AES-GCM chunks with a key of its own and described in a sealed op log, so the relay sees only blobs and sizes: upload
  with progress and resume, list and grid, folders, search and sort, previews (pictures, video, audio, text, PDF by the
  system), save, share, rename, move, delete; drag and drop on the Mac, share into it from Android. Programs are never
  opened from the app. Relay limits: a file 2 GB, a space and the store by quota, per-address limits, reservations
  released after 10 minutes. Tests: circles_test, circles_trust_test, circle_list_test, circles_screens_test,
  files_space_test, files_space_screen_test, relay files_test and files_limits_test.
  - **A Files store that is let go writes no list after** (0.12.70, 2026-11-29; found making a test steady that failed now and
    then when every test ran at once: "Directory not empty", as it deleted its own folder). A space's list is written
    a moment after it changes, by another isolate (`lib/inbox/kept_writer.dart`, 300 ms after the last change).
    `FilesStore.clear` stopped the polling and the listening and left that be, and `wipe` (signed out with everything
    deleted, or removed from the account) deletes the folder straight after it: a list that waited, or one a reading
    still under way brought, was written back into the folder just deleted, the names and keys of the space's files
    in it. Now a space that is let go lets go of what waited and has nothing written by a reading that ends after
    (`FilesSpace._dispose`, `_gone`), and `clear` answers once a list that was already being written has landed. The
    tests' own temp folder showed how often: 1,752 of their folders left behind, nearly all holding nothing but such
    a list, and 28 where it was written as the folder was being deleted. Not covered: an upload's or a download's
    last steps (its copy kept beside what came down, the queue written once more), where the store is let go in the
    instant they run. Tests: files_space_test (a store let go: a list that waited, and one a reading under way brings).
- **A down arrow to the newest message, and each chat keeps its place** (0.9.2; `lib/ui/jump_to_latest.dart`;
  Matt, 2026-11-17: "add a down arrow that pops up when we enter a chat and we're not scrolled to the bottom or after we
  scroll up a certain amount, remember the scroll position when switching between chats"). In texts, Telegram and
  Signal chats and a space's chat, a round arrow (a bevelled square in Dial-Up) shows above the composer once you are
  more than a screen (at least 400 px) up, or when a chat opens at a kept spot, with a red count of messages written
  since; pressing it goes to the newest. Each chat keeps where it was for the session (`sms:`, `inbox:<network>:`,
  `space:` keys) and opens there again; a spot kept at another width, look or text size is dropped and the chat opens
  at the newest. Tests: jump_to_latest_test (11), themes_test screens.
- **Translate, and a Plugins page like a market** (0.8.10; `lib/plugins/translate.dart`, `translate_host.dart`,
  `shown_store.dart`, `lib/ui/translated_card.dart`, android `Translate.kt`, `lib/ui/plugins_page/`; Matt, 2026-11-17: "add a
  translate plugin which can automatically translate texts when detected from another language and show the original
  text dimmed in a card with the translated text for the actual message bubble also redo how the plugins look with their
  own dedicated plugins page with a marketplace like look how ghostmd has"). Translate (off until added) tells a text's
  language and translates it on the phone with Google's on-device ML Kit (language-id 17.0.6, translate 17.0.3): the
  bubble holds the translation and a dimmed card above it the words as sent, "Translated from Spanish · Show original";
  in Dial-Up the original is a dim line under the translated one. Never your own messages, codes, links or a word or two.
  Each language's model (about 30 MB) is downloaded once, on Wi-Fi unless chosen otherwise ("Getting Portuguese
  ready..."). Texts, Telegram, Signal and spaces; a paired computer asks the phone over the desk link (`translate`); an
  iPhone says it is unavailable. Its choices: your language, automatic or from the message menu, Wi-Fi only, downloaded
  languages. A fifth extension point in the plugin contract carries it (`TextRule`, `ShownText`, `TextHost`). The Plugins
  page replaces Settings › Plugins, after Ghost.md's Market: a band in colour with the plugins' tiles, search, chips,
  Featured, a card each with Add or Added, and a page for each plugin (what it does, what it reads, its settings).
  Translations are kept in memory only, not on disk. Tests: plugins/translate_test, plugins_page_test, themes_test
  screens. Not tried on a phone; the whole suite was not run.
- **The app is Uplink** (0.12.51; Matt, 2026-11-27: "Update all the language in the app to replace ghost and ghost
  messaging with Uplink we're going to push it to the Satellite-im/uplink repo", then "when you're done also update the
  logo to the uplink logo on the desktop and deploy to all platforms"). Every word someone reads says Uplink: the
  app's strings and its 27 translations, each platform's own half (the name under the icon, window titles,
  notifications, what the system asks permission with), the relay's and the Discord bot's messages, the browser
  extension, the site and the docs, and the comments. The Mac app is `Uplink.app` and the Start menu's entry is
  Uplink. **What keeps its old name**, because a program or an install depends on it and nobody reads it:
  identifiers and file names in the source (`GhostLogo`, `ghost_messaging`, `ghost-mark.png`), the package and
  bundle ids, gogho.st, the `ghostmsg:` scheme, `.ghostplugin` and `.ghostlook`, every wire constant, the files
  server's `Authorization: Ghost <token>`, a file card's `Ghost file: ` mark, the relay's greeting
  `Ghost Messaging relay` (an app of any version looks for it), Windows' install folder and `ghost_messaging.exe`
  (an install is found there by its own update), Linux's `ghost-messaging` command and package, and every platform's
  data folder, so nobody's messages move. A Mac copy installed before keeps its file's name, and so its name in
  Finder and the Dock, until it is renamed: the updater swaps the new app into wherever the running one is
  (`macos/Runner/UpdatesChannel.swift`). Still saying Ghost on purpose: the walkthrough's recorded voice
  (`lib/onboarding/narration.dart`), the sticker pack of ghosts and the Ghost Ring decoration, and other products
  (Ghost.md, Ghost Keyboard). **The icon** is `art/app-icon.png`, Matt's `UplinkLogo.png`, and
  `python3 tool/app_icon.py` writes every platform's from it, Windows', Linux's, the iPhone's and the extension's
  now too; the picture is cleaned first, and the tool refuses one a round home-screen mask would cut.
- **A circle's picture and banner: positioned, sharp, and sent whole** (0.12.52; `lib/ui/circles/circle_picture.dart`,
  `lib/me/picture_make.dart`, `lib/ui/circles/circle_face.dart`, `lib/circles/circle.dart`; Matt, 2026-11-27: "uploading
  the banner from my desktop to AlphaTesters circle says 'cannot use image'", then "uploading the pictures for banners
  and the circle profile picture should use a cropping / zooming tool and upload at full resolution, right now they're
  super low resolution"). Both are chosen, then positioned under the window a profile picture has
  (`lib/ui/picture_crop.dart`: round for the picture, three to one for the banner), and kept as two things. The
  stand-in in the circle's manifest is a JPEG now (a PNG where the part chosen can be seen through, so a logo keeps its
  ground): 256 pixels across for a picture and 480 for a banner, where a PNG in the same room came out 72 to 128 and 150
  to 192 for anything with detail in it. The part chosen is cut at the picture's own resolution (up to 2048 across for a
  picture, 3840 for a banner; never made larger than it is), goes up sealed under the circle's own seed, and is named in
  the manifest: `bf` as before, and `pf` for the picture, which says which stand-in it is the whole of, so one passed on
  by an older build after it changed the picture is not drawn for the new one. A face drawn with more than 160 pixels
  uses the full picture once it is on the device (`CircleFulls`); the banner already did. **What goes up is a copy the
  app makes**: until now a banner set from a computer sent the chosen file itself as one of the app's own, and the
  upload moved the person's picture out of its folder into the app's cache. **Each failure has its own words**, with
  what the device or the relay said: a file that is no picture (named), a full copy that didn't go up (the stand-in is
  still set), a circle this device can't change or that has no room left (tried again with a lighter stand-in first),
  and an upload still waiting after two minutes is let go. Tests: circle_picture_test (the makers on pictures full of
  detail, the part chosen, a logo's ground, the cut's size; `pf` through edits and an older build; the whole of
  choosing a banner and a picture on a computer with the chosen file left as it was; each refusal's words). The
  refusal Matt met was not found: both pictures on his Desktop pass the old maker and the new, and his circle's
  manifest had room, so it failed at a later step the old message did not name. Run for real on the emulator against
  a relay on this machine: a new circle's picture positioned and drawn, then its banner and its picture set from the
  circle's settings, each with its cut on the relay and in the app's cache at the picture's own size (3000 by 1000,
  2000 by 2000) and no temporary file left behind; and with the relay stopped, a banner set from its stand-in once
  the two minutes were up. Not tried on a Mac, which is where he met the refusal, nor on an iPhone.
  - **A round logo's picture was still soft** (0.12.66, 2026-11-29; Matt, with a circle's settings on a computer:
    "the space logos are uploading at a low resolution"). Two things together. A logo saved round has clear corners,
    and any clear pixel made its stand-in a PNG, which for a logo with grain in it fits the manifest at 128 pixels
    across, or 72 in the lighter one a full circle takes, against a JPEG's 256. And a face was drawn from the stand-in
    whenever it was 160 pixels or fewer, whatever the stand-in's own size: a circle's settings draw it 76 points
    across, which is 152 pixels on a computer. Now what is clear outside a face's round is not counted
    (`pictureStandIn(round:)`, `_seeThrough`: a face is round wherever it is drawn, so the corners are never seen; clear
    inside the round still keeps the PNG, and a banner is as before), and a face is drawn from the full picture
    whenever it has more pixels than its stand-in does (`CircleFace.sharpTo`, `pictureWidthOf`, read from the
    stand-in's first bytes), so a circle whose picture was set before is sharp without choosing it again, wherever its
    full copy is. In a browser, which keeps no files, such a picture is soft until it is chosen again. Tests:
    circle_picture_test (a round badge with clear corners, and one clear inside the round; the width read from a PNG
    and a JPEG; 152 pixels from a stand-in of 256 and from a smaller one).
- **Looks and their packs** (0.12.50; `lib/looks.dart`, `lib/app_state.dart`, `lib/packs/resource_pack.dart`,
  `lib/ui/resource_packs_ui.dart`, `lib/ui/look_picker.dart`, the look blocks in `assets/css/app.css`; Matt, 2026-11-27, of
  0.12.48 on his phone: "I see the runestone theme but I wanted it to use the duckscape look", then "I think we should
  add texture packs to all themes, but remove the phosphor entirely and remove the dark dial uptheme, also remove
  lamplight and mist and make them texture packs for the Ghost theme"). Four looks are offered: Uplink, Sharp, Dial-Up and
  Runestone. Settings › Appearance has **Textures** under every look: the look as it comes, then its packs, the one in use
  ticked. A pack is one of two kinds. Mist and Lamplight are Uplink's: each is still a value of `Look` with its own preset
  in the stylesheet (`Look.family`, `isPack`, `packs`), so everything that goes by the look in use draws them exactly as
  it did; they are only chosen under Uplink, whose tile is ringed and drawn in the pack. A look keeps the pack it was
  last in (`look_pack_<look>`), so Uplink is still in Lamplight after a while in Sharp. Runestone's are resource packs'
  pictures, and it has a usual one, Duckscape (`ResourcePacks.usual`): the pack chosen until another is, or plain stone,
  and fetched by itself the first time Runestone is the look, as the app starts in it or as it is chosen, and never
  before. Its row says Fetching while it is on its way and Try again where it couldn't be fetched, and the look is flat
  stone until it is here. Plain stone is kept as a choice (`resource_pack` empty), and nothing is fetched behind it.
  Sharp and Dial-Up have no pack yet, and say so. Phosphor is gone (its rules, and `Look.retired`: a device kept in it
  opens in Uplink with the bubbles it had before), and so is Dial-Up's dark half, After Hours: Dial-Up is always light.
  Tests: themes_test (looks and their packs), look_packs_test (the picker, and Textures under each look),
  resource_pack_test (the usual pack against a stand-in hub: fetched once, not before Runestone is the look, failing
  quietly, plain stone kept). Run for real on the emulator: Runestone chosen, and the app started in it with no pack on
  the device, each fetched Duckscape from the hub (539 KB) and drew with it. Not tried on the Mac app or an iPhone, and
  the section's new words are in English only.
- **Look: Runestone, and resource packs** (0.12.48; `lib/looks.dart`, `lib/packs/`, `lib/ui/resource_packs_ui.dart`,
  `lib/art/pixel_emoji.dart`, `lib/art/pixel_icons.g.dart`, Runestone's block in `assets/css/app.css`; Matt, 2026-11-27: "make a
  theme in Ghost that fits this with the runescape font and everything", of the Dark Vanilla resource pack for an old
  adventure game's interface, then "let's try the duckscape theme instead and bring in the pixelated looks"). A dark look
  drawn by Dial-Up's chrome (`lib/ui/dialup/`): stone windows, the game's lettering colours (yellow words, orange
  headings, white on what is pressed, each over a hard black shadow, through the kit's new `--glacier-text-shadow`), and
  chats and every text field on parchment (`.parchment`: dark inks, what you say in blue and what is said to you in dark
  red, six dark inks for a room). Its face is Runestone, the game's own letters as RuneStar/fonts traced them (CC0;
  `tool/runestone_font.py`, `assets/fonts/CC0-Runestone.txt`), with the curly quotes, "…" and "›" the app writes added.
  Every icon is in square pixels: Pixelarticons (MIT, `lib/art/PIXELARTICONS_LICENSE`) where it has the icon and the app's
  own redrawn in pixels where not (`tool/pixel_icons.py`, `tool/pixel-map.json`); emoji that are read (messages,
  reactions, the list's last line, buttons) are drawn sixteen pixels to the em. **Resource packs**: the look draws its
  buttons, windows, wells, headings, close button, parchment and the round frames of profile pictures from a pack of
  the game's players' own hub (github.com/melkypie/resource-packs), nine-patched with hard pixels. A pack is its
  artist's work and is never in the app or its source: Settings › Appearance › Textures lists the hub and fetches the
  one chosen to the device, at the commit the hub lists, kept as its archive and read as pictures only (not in a
  browser). With none, the look is flat stone. The look's flat colours are read off the pack's pictures and laid over the
  stylesheet (`ResourcePack.css`). Also for both bevelled looks: the rail of circles is drawn there now (it laid
  nothing out under Dial-Up), each ring and each circle a square push button; the list beside a pane has no border of
  its own under Runestone, so two panels' headings line up; the wide action button of the account pages and a reply to
  choose are push buttons. Tests: resource_pack_test (a pack made in the test and a stand-in hub on this machine),
  pixel_emoji_test, themes_test (Runestone's contrast on stone and on parchment, and every screen in it;
  `THEME_NAV=rail THEME_PACK=<a pack's archive> THEME_SHOTS=1` draws them with a pack). Looked at in the tests' pictures
  with Duckscape, Dark Vanilla and no pack; not tried on a phone, and fetching from the real hub was not run.
- **Looks: Dial-Up, Mist, Lamplight, Sharp and Phosphor** (0.8.4; `lib/looks.dart`, `lib/ui/look_picker.dart`,
  `lib/ui/dialup/`, `lib/ui/message_line.dart`, the look blocks at the end of `assets/css/app.css`; Matt, 2026-11-16: "spend
  some time making a few themes for ghost, base one of them heavily on the old AOL chatrooms"). As it was then: since
  "Looks and their packs", above, Phosphor and Dial-Up's dark half are gone and Mist and Lamplight are Uplink's packs.
  Settings › Appearance has
  a Look picker above Theme. Uplink is the app as it was. Mist is a pale aqua page with deep teal ink (light only),
  Lamplight a warm amber dark for late reading, Sharp high contrast in either brightness (its dark half true black), and
  Phosphor a green-screen terminal in JetBrains Mono with square corners. Dial-Up is a late-90s online chat room: silver
  bevelled windows, navy title bars (purple in its dark half, After Hours, after the era's high-contrast black scheme),
  Arimo (Arial's measures, OFL, bundled), each message a line of "Name: words" with your own in red and each other person
  in a colour of their own, Host lines ("*** You are in ... ***", who entered and left a space), People Here in a space,
  a "Send" button and a taskbar of buttons along the foot. No other company's name, marks or sounds are used. Each look
  brings its own bubble colour (the Theme swatch, `--app-bubble-mine`) and going back to Uplink puts back the colour you had;
  Ghost Keyboard is told the nearest of its colours. Red, indigo and the other fixed colours across the app became tokens
  (`lib/kit/semantic_colors.dart`) with their old values, so a look can change them. Tests: themes_test (tokens resolve
  and pass 4.5:1 in every look; `THEME_SHOTS=1` renders each look's screens to build/themes). The whole suite was not run
  at the end (Matt: "skip running the test suites for now"), and the six Appearance goldens in test/shots predate the
  Look section.
- **Telegram on a computer, approved by the phone** (0.7.46; `lib/inbox/telegram.dart`,
  `lib/ui/inbox_ui.dart`, the desk link's `telegram` request; Matt, 2026-11-16: "It seems i have to setup signal and
  telegram on each device is it possible to proxy through thr phone", then "Build the Telegram phone sign-in approval").
  On a computer paired with a phone that is signed in to Telegram, Telegram's sign-in starts with "Sign in with your
  phone": the computer asks TDLib for a login link (requestQrCodeAuthentication, the same link Telegram's QR code
  holds), sends it over the sealed desk link, and the phone approves it with confirmQrCodeAuthentication. The computer
  gets a Telegram session of its own, so no number and no code; it is listed in Telegram's Devices like any other. The
  phone approves only a `tg://login?token=` link and only when it is signed in; anything else is refused before
  Telegram is asked. A phone without this (older than 0.7.46) answers "Update Uplink on your phone"; the
  number sign-in stays beneath. Signal is not proxied yet. Tests: inbox_telegram_test, DeskSessionTest.
- **Telegram's and Signal's contacts in Contacts, and which way to write** (0.7.42, not released; `lib/inbox/people.dart`,
  `lib/ui/contacts.dart`; Matt, 2026-11-16: "Show telegram and signal contacts when linked with icons to show which
  each is and filters, where contacts can be messages on multiple platforms as which you like to use when stating a
  conversation"). Once linked, Telegram's contacts (TDLib's getContacts, kept in step by updateUser, their photos
  brought down) and Signal's (its contact sync, without the person themself) are in Contacts with the phone's. One row
  is one person: matched by number (its last ten digits), or, where one side has none, by the same full name of two
  words or more that names nobody else; two different numbers are two people. Each row ends with a mark for each way
  to write: text (or Uplink's tick for a friend), Telegram, Signal. Filters: All, Phone, and each linked network. A
  press on someone with one way goes straight there; with more, "Message … with" asks, each with its mark and who on
  that network (handle or number). A Telegram chat is made with createPrivateChat; a Signal one is the person's ACI
  and is in the list from its first message; either opens with the person's name and face (InboxChatScreen's
  fallback). A number known from Telegram or Signal can be texted too. Tests: inbox_people_test, inbox_screens_test
  (16-inbox-contacts), inbox_telegram_test, inbox_signal_test.
- **Set up RCS, and Uplink's notifications in place of Google Messages'** (0.7.29; `lib/ui/rcs_setup.dart`,
  GmBridge.kt; Matt, 2026-11-15: "add a button under messages settings to setup RCS if on an android phone and walk
  the user through how to enable the rcs sidecar"; "we should have a way to make the app work without needing to be
  the default sms app so it can work in tandem and I can turn off notifications from google messages or hide them and
  proxy everything through ghost"). Settings › Messages › Set up RCS walks through six steps, each ticked as Android
  says: Google Messages installed, made the default, RCS chats on in it, Uplink allowed texts, notification access,
  Google Messages' notifications set to Silent; then how to pair a computer (Settings › Google Messages there). When
  Google Messages becomes the default, Android takes Uplink's SMS permissions back and the walkthrough opens at its
  texts page, carrying on with the same steps (`rcs_setup`). Beside Google Messages, each of its message
  notifications is hidden as it comes and Uplink's own shown (Settings › Notifications, `gm_proxy`, on by default);
  replying from Uplink's goes back through Google Messages. Never hidden where Uplink may not post notifications.
  Google Messages' own must stay allowed (Silent): they are what Uplink reads. Checked on an emulator: Google
  Messages' notification gone, Uplink's shown, a reply from it sent through Google Messages.
- **Google Messages set up by Google account, in one place** (0.7.33; `lib/gm/google_signin.dart`,
  `lib/gm/google_signin_flow.dart`, sidecar `pair_google`; Matt, 2026-11-15: "it seems they removed the ability to do
  it with the QR code"; "Please make setting up google messages a onboarding flow that is all in one place. It should
  also needs to if possible prompt to open the link incognito"). Google has replaced Device pairing's QR scanner with
  Google-account pairing where Google Messages is signed in to an account (mautrix-gmessages: "it appears Google has
  killed it"). Settings › Google Messages on a computer, and Settings › Messages › Google Messages connection on the
  phone, walk through it: sign in at Google's account chooser (coming back to messages.google.com/web/config) in a
  private window (the computer opens one: Firefox first, since Chrome may bind the sign-in to itself, then Chrome,
  Edge, Brave, Vivaldi; Safari has no switch, so the link is copied), copy the "config" request as cURL from the
  developer tools, paste it, tap the emoji Uplink shows when Google Messages on the phone asks. The helper keeps the
  cookies in its session (saved every few minutes, as Google changes them); the private window is closed after, not
  signed out. The QR way stays as Pair with a QR code instead. The phone's browser has no developer tools, so on the
  phone steps 1 and 2 are done on a computer. Checked: Google refuses fake cookies with a readable reason, a paste
  missing cookies is caught first; real pairing not yet.
- **A guide to the Google Messages helper on a Mac or PC** (0.7.30; `lib/ui/gm_guide_screen.dart`; Matt,
  2026-11-15: "Tell me how to setup the sidecar on mac and PC in a guide found in settings I'll habe it run on my PC
  always"). Settings › Messages › On a Mac or PC on the phone, and Settings › Google Messages on a computer: get the
  app, pair it with the phone, pair Google Messages by its QR code, keep it running (the desktop apps quit when their
  window closes and don't start at login yet, so: minimise; Windows' shell:startup shortcut; the Mac's Login Items;
  stay awake), and the one-session rule with the phone's own connection.
- **Google Messages' web connection on the phone** (0.7.30; `GmWeb.kt`, `lib/ui/gm_web_screen.dart`,
  `site/pair`; Matt, 2026-11-15: "Can you build the on phone google messages connection too?"). The sidecar built for
  Android (`tool/build-gmsidecar.sh android`, libgmsidecar.so, run from the app's native library folder) runs in the
  app's process, started by the notification listener (which Android keeps) and the app. What it hears goes into the
  bridge's database, so the list, conversations, Uplink's notifications, replies and a paired computer all have it:
  RCS and texts, pictures (brought down on demand), reactions, and delivered and read marks (blue double check).
  Sending, pictures included, and marking read go through it when connected; else the notification bridge as before.
  Google Messages' notifications can then be off altogether. Pairing: the phone cannot scan its own screen, so
  Settings › Messages › Google Messages connection shares a link (gogho.st/pair/#secret) to open on another screen;
  the secret gives a room on the relay and its key, the phone says each new QR code there sealed, and the page draws
  it (the relay sees ciphertext; the secret never leaves the link). Google Messages keeps one web session: the phone's
  takes it back (`--takeover`) and a computer whose sidecar is pushed off shows the phone's conversations through
  the phone. Also: pictures sent beside Google Messages without the connection go to its compose with the words.
  Checked on the arm64 emulator: the helper runs, gets a pairing code from Google, and the page (served locally,
  against the live relay) drew it. Not checked: pairing with a real phone, and everything after it.
- **Which of Google Messages' notifications still make a sound** (0.7.29; GmBridge.kt `noteChannel`; Matt,
  2026-11-15: "investigate silencing google messages notifications so we only see thr ones coming through ghost
  instead"; "Let's do our best given these options and push out an update"). Android lets no ordinary app change
  another's notification settings, and a notification is heard before Uplink can take it away, so the person silences
  Google Messages. Uplink records the channel each of its message notifications comes on (a listener is shown each
  one's settings): its "Incoming messages", and any conversation given a sound of its own, which overrides that one.
  The RCS guide's last step lists the ones still loud, each with a button to its own page in Android's settings, and
  ticks itself once all are quiet (as of each channel's last message). Your read receipts already go out through
  Google Messages' Mark as read; their delivered and read marks are not in notifications, so they need the on-phone
  Google Messages connection (not built).
- **Google Messages on the computer** (0.7.29, the sidecar in the Mac and Windows apps; `lib/desktop/gm_web.dart`, `sidecar/gmessages`; Matt,
  2026-11-15: "Yes, mautrix sidecar"). Settings › Google Messages on the Mac or Windows pairs the computer with Google
  Messages by a QR code, as messages.google.com is, and every conversation there joins the desktop's list: RCS and
  texts, history, pictures, reactions (shown under the words). A phone conversation with the same people is shown
  once, from Google Messages. Sending text and marking read go to Google Messages; pictures to its conversations are
  sent from the phone for now. It is done by a separate program, the sidecar (Go, built on mautrix-gmessages' libgm,
  AGPL-3.0, `tool/build-gmsidecar.sh`), which the app starts and talks to over its standard input and output; nothing
  of it is linked into Uplink. Its session is kept in the app's folder. Releases carry it only once its source is
  public: `sidecar/gmessages/SOURCE_URL` names where, and release-mac.mjs and messaging-windows.yml leave it out until
  that file exists. Checked: the sidecar asks Google for a pairing code; pairing with a phone not yet.
- **Or works beside Google Messages, keeping RCS** (0.7.25; `GmBridge.kt`; Matt, 2026-11-15: "I'd like
  to see if there is a way we can proxy messages from google messages to ghost so we can support RCS and other
  features ... I'd like to have a way that people can reliably get text in and out of ghost without needing to switch
  the default messaging app"; then "Both, notifications first"). Google Messages stays the default. Uplink reads texts
  from Android's database (READ_SMS, asked for) and RCS chats from Google Messages' notifications (notification
  access; only Google Messages' are read), into `gm_bridge.db`, joined to Android's thread where the people are known.
  A message Android already has (the same words within three minutes) is shown once. Replies go through the
  notification's own Reply (RCS where the chat is RCS), else as SMS to one number, else Google Messages opens with the
  words filled in. Not seen: chats muted in Google Messages or open there when a message comes, RCS from before, RCS
  pictures; Android 15's hidden one-time codes are skipped (they are texts, read in full from Android). Delete and
  mark read touch only Uplink's copy and Google Messages' Mark as read. Checked on an emulator with SMS; a real RCS
  chat not yet. Next: the Messages for Web protocol on the computers, for history, pictures and reactions.
- **Conversations**: newest first, with contact names and photos, unread dots, a "Not sent" mark, search over
  names, numbers and the last message, long press to mark as read, archive (this app's own list) or delete.
- **A conversation**: bubbles grouped by sender and minute, day headings, sender names and faces in a group,
  Sending / Sent / Delivered / Not sent (tap to try again), pictures inline (tap to zoom), links underlined, long press
  to copy, delete or send again, a call button, and a counter once a text runs to more than one SMS.
- **Sending**: one person gets an SMS (split into parts when it's long). Several people, or a picture (up to five,
  scaled to the carrier's MMS size limit), get an MMS.
- **Receiving**: SMS, and MMS downloaded through Android's MMS service, decoded and stored, including group MMS. Group
  MMS leaves this phone's own number out of the list of people; when Android won't say what the number is, it can be
  typed in Settings.
- **Notifications**: one per conversation with its unread messages (MessagingStyle), with Reply and Mark as read.
- **Other apps**: `sms:` / `smsto:` / `mms:` links, shared text, and "respond via message" from the call screen.
- **Reactions** (0.2.0): texts like `❤️ to "See you at 7"` (Google Messages) or `Loved “See you at 7”` (iPhone)
  are folded onto the message they name, as a chip on its corner, instead of a bubble of their own: hearts, likes,
  laughs, `Reacted 🎉 to …`, reactions to a picture (`Loved an image`), and `Removed … from …` taking one off. A press
  on the chip lists who reacted with what. A quote cut short with "…" still finds its message; a reaction that names
  no message in the conversation stays an ordinary bubble. It works on old messages too, because it is read as the
  conversation is drawn (`lib/reactions.dart`, tested by `test/reactions_test.dart`).
- **Editing** (0.2.0): long press one of your messages, Edit. SMS can't change a text on the other person's phone, so
  saving asks whether to send the change as a follow-up text ("Correction: …") or change it on this phone only. The
  bubble says "Edited" (or "Edited · correction sent", with the correction's own bubble folded away), and a press on
  that shows what it first said. Editing a message that failed sends it again with the new words. The first text is
  kept in the app's own record (`Store.editMessage`, `lib/edits.dart`).
- **Sending reactions** (0.3.0): long press a message and pick ❤️ 👍 👎 😂 ‼️ ❓ or more. It goes as the iPhone's
  wording ("Loved “…”"), which Google Messages and Samsung Messages turn back into a reaction on the other phone and
  this app folds too. A press on one that is already yours takes it off ("Removed a heart from “…”").
- **Effects** (0.3.0; [docs/effects.md](effects.md)): twenty screen effects set off by a phrase or by a message of
  key emoji: the iPhone's eight (echo, spotlight, balloons, confetti, love, lasers, fireworks, celebration), the ones
  Google Messages plays on a phrase (snow, kisses, wow, thank you, good night, good morning, get well soon, bye bye,
  hungry, sorry, party time), and ghosts for "Boo". An iPhone's "(sent with Lasers)" is read, played and not shown,
  and so are its bubble effects (slam, loud, gentle, invisible ink). One to three emoji alone are drawn large. Since
  0.6.0 each effect moves pictures drawn for it (below). Settings › Effects turns
  them off, and lists every one with what sets it off; a tap plays it there.
- **Emoji sets** (0.3.0; `lib/emoji_sets.dart`, `assets/emoji/LICENSES.md`): the phone's own, Noto, Twemoji, OpenMoji
  or Noto's outline face, chosen in Settings and drawn everywhere in the app. `test/emoji_sets_test.dart` holds each
  set to drawing joined emoji (families, skin tones, flags, keycaps) as one glyph.
- **Ticks** (0.3.0): one for sent, two for delivered, two in colour for read, on every message of yours. Delivered is
  the carrier's delivery report (SMS and MMS). Read is an MMS read report, which is asked for on picture and group
  messages (Settings › Receipts) and which only some phones send; a plain text has no way to say it was read.
- **Pin, mute, block** (0.3.0): from a conversation's long press. Pinned ones stay on top; muted ones arrive without a
  notification; a blocked number goes on Android's own blocked list, which stops its texts and calls for every app.
- **Drafts** (0.3.0): what is typed and not sent is kept for its conversation and shown in the list.
- **Sign-in codes** (0.3.0): a notification for a text with a code in it has a "Copy 482913" button.
- **Updates** (0.3.0): the app looks at https://ghost-sms.com/apk.json as it opens (at most twice a day), downloads a
  newer release, checks its size, hash and signing certificate, and installs it (`Updater.kt`, Ghost Keyboard's).
  Settings › Updates has the switch, "Check for updates" and "Update now". It is the only connection the app opens.
- **Your bubbles** (0.3.1): Ghost Keyboard's primary by default (its accent: #51FCFB under dark teal on the dark
  page, #008B8A under white on the light), or the page's ink, or (0.4.0) the accent Android takes from the phone's
  wallpaper, in Settings › Appearance.
- **Encryption** (0.4.0; Matt, 2026-11-13: "enable an option for an additional level of E2E encryption by allowing
  users to exchange keys somehow and then encrypt all messages so only others with the app can read them"). With one
  person who also has Uplink, texts go sealed so only the two phones can read them. It is turned on from a
  conversation's header (tap the name, Encryption): that sends one text with this phone's key, and the other person
  gets a bar over their composer, "Maya wants to encrypt this conversation", with Turn on, which sends theirs back.
  From then the header says "Encrypted" with a lock, the composer "Encrypted message", each sealed message has a small
  lock by its time, the conversation has one after its name in the list, and the two key texts are drawn as lines
  ("You sent your encryption key"), not bubbles. The header's Encryption also shows the safety number, thirty digits
  that are the same on both phones when nobody swapped a key on the way, with "They match: mark as verified". A
  DIFFERENT key from someone already exchanged with turns encryption off until it is looked at and accepted. A sealed
  text whose key is gone (a reinstall, a new key) says "Encrypted message that can't be opened on this phone".
  What it is and is not, as Settings › Encryption says it: one person at a time (groups and pictures are MMS and go
  as they always have, and attaching a picture says so); the keys travel by SMS, so the safety number is what rules
  out a swapped key; no forward secrecy (no ratchet: it is not Signal's protocol); a sealed text is longer, so the
  composer counts the texts it will cost; to any other app a sealed text is a line of letters. The cryptography is
  `E2eCrypto.kt` (P-256, ECDH, HKDF-SHA256, AES-256-GCM; `E2eCryptoTest`), what the phone keeps is `E2e.kt`, and the
  screens are `lib/ui/thread.dart` and `lib/ui/encryption.dart`.
- **Chat backgrounds** (0.4.0; Matt, 2026-11-13: "allow changing the backgrounds for chats, there should be a standard
  way to have the backgrounds sync between apps as my google background syncs with samsung messenger"). One for every
  chat (Settings › Chat background) and one a conversation may have of its own (its header › Chat background): none,
  eight washes made for the app (pale in light, deep in dark), a colour (twelve offered, or mixed), a picture from
  the phone (a copy the app keeps, drawn under a veil, with the small words on pills), or **Match my wallpaper**.
  There is no standard by which texting apps share a background: Google Messages keeps its own on the phone that set
  it, for RCS chats only, where no other app can read it. What every app can share is the palette Android takes from
  the wallpaper (Material You, Android 12 on), and that is what Match my wallpaper wears, so it follows the phone as
  Google's and Samsung's apps do (`lib/backgrounds.dart`, `MainActivity.systemPalette`).
- **Synced backgrounds** (0.5.0; Matt, 2026-11-13: "I want the background to sync for everyone in a chat if they're
  all using ghost messaging"). A conversation's own background (its header › Chat background) has a switch, "Sync
  with Maya" ("with everyone here" in a group). On, what the conversation wears is sent to its people as the page is
  left, once, and their Uplink wears it too; what they choose comes back the same way, so the newest choice
  is everyone's. There is no server, so it goes as a text in the conversation (`BackgroundWire.kt`:
  `ghost:bg1:preset:dusk`, `color:#RRGGBB`, `none`, a wash's four colours for Match my wallpaper, since the other
  phone's wallpaper is its own, or `image` with the picture in the same message as an MMS, at the size the carrier
  allows). Both phones draw that text as a line, "Maya changed the chat background", not a bubble. It is sealed with
  the rest where encryption is on. The switch is on by itself only where everyone is known to have the app, which is
  once a text only the app writes has come from them (a key, a sealed text, a background: `Backgrounds.kt`); to
  anyone else it would arrive as a line of letters, and the page says so before it is switched on by hand. Settings ›
  Chat background › Wear backgrounds shared with you turns the receiving off. Every chat's background (the one in
  Settings) is this phone's alone.
- **Sign-in codes for Ghost Keyboard** (0.5.0; Matt, 2026-11-13: "The messaging app should also work with ghost kbd to
  proxy verification codes"). Ghost Keyboard shows a one-time code above its keys to tap in, but reading texts itself
  needs a permission Android 15 refuses apps from outside a store, and Android 17 holds code texts back from every
  app but the default SMS app. This app is the default SMS app, so it answers the keyboard instead (`Codes.kt`):
  a content provider, `content://com.infamousvague.ghostmessaging.codes/latest`, which looks through the texts of
  the last ten minutes with the finder the notification's Copy button uses and answers with the codes and when they
  arrived: three at most, never the words or who sent them, and nothing is kept for it. It answers Ghost Keyboard
  alone, known by its package and the SHA-256 of its release certificate; the keyboard pins this app's in turn (its
  `GhostMessagingCodes.kt`, docs/ghost-messaging-codes.md there). When a text with a code arrives, a keyboard that is
  watching is told to ask. Settings › Ghost Keyboard has the switch (on to start) and says whether the keyboard is on
  the phone. Needs Ghost Keyboard 0.18.0 or later.
- **Coming from Google Messages or Samsung Messages** (0.6.0; `Arriving.kt`; Matt, 2026-11-13, of a friend whose
  chats "didn't load into ghost messaging" and whose texts stopped arriving: "can you detect this somehow and then
  instruct the user how to fix it?"). Two things catch people, and neither is this app's doing. RCS chats are kept
  inside the app that made them, where Android lets no other app read them: they do not appear here, and they are not
  deleted (the app deletes only on Delete conversation, Delete message, and resending a failed one). And while RCS
  chats are on, the number stays registered for RCS, so people whose phones use RCS go on sending chats that never
  arrive as texts. Android tells no app whether RCS is on for a number, so that is never claimed; what is seen is the
  default SMS app before this one, whether it is still on the phone, how many texts Android's store holds and how few
  are recent, and whether this copy came from a file. The setup screen names the app being left and has "Open Google
  Messages settings" (its General settings, RCS chats first) before the switch; after it, a dismissible notice heads
  the list ("Texts from some people not arriving?") and Settings › Android has the two ways out: Google's page that
  turns RCS off with a code it texts (`messages.google.com/disable-chat`; the text arrives here), or handing the role
  back for a moment. The list's empty state says where RCS chats are, and Settings › Android says what Android's store
  holds, so "nothing was read" can be told from "there was little to read". **This app does SMS and MMS only: no app
  but Google's can do RCS on Android.**
- **Allow restricted settings** (0.6.0; Matt: "until we get on the play store add a link to open the app in settings
  to allow elevated access"). Android 13 and later may refuse a copy installed from a file the SMS role or a
  permission. Where the switch is refused, the setup screen leads to Android's page for the app (⋮ › Allow restricted
  settings), and Settings › Android has the same link while the copy is one from a file.
- **Loading, and reading that fails** (0.6.0; Matt: "Show a loading indicator when messages are syncing"). The list
  says "Loading your conversations…" under an arc the first time, shows a thin bar under the search when a later
  read takes a moment, and a conversation says "Loading messages…". A read that fails is said, with Try again, never
  shown as an empty list; a store that will not list its conversations is read from the texts themselves
  (`Store.conversationsFromTexts`), and a conversation whose count the store says is nothing is checked before it is
  left out.
- **Several conversations at once** (0.6.0; Matt: "allow selecting multiple convos to delete them"). A conversation's
  long press has Select; then a tap adds or takes away, the bar counts them, and they are deleted (asked first, with
  how many) or archived together. Android's Back leaves choosing first.
- **Finding each other, and the encryption banner** (0.6.0; `GhostMark.kt`; Matt: "detect if both users are using
  ghost messaging", "it should show a banner that can be dismissed asking the user to enable encryption for better
  security"). With no server to ask, a copy of the app says it is there in its texts: three invisible characters at
  the end of one, at most once a day to a person, only while nothing has been exchanged with them, only where the
  text stays the same number of SMS, and never on a reaction or one of the app's own `ghost:` texts. Every other app
  draws them as nothing; another copy remembers the person has the app. Their conversation then shows a banner over
  the composer, "Maya has Uplink too. Encrypt this conversation for better security?", with Turn on (which
  sends this phone's key; the other person's bar then has Turn on too) and a cross that puts it away for that
  conversation. Nothing is sent because of the hello. Settings › Encryption › Find people who have Uplink
  turns the hello off.
- **Bubble colours** (0.6.0; Matt: "a suite of colors to pick for the chat bubbles including white and gray"):
  Uplink, Ink, Wallpaper, White, Silver, Gray, Graphite, Blue, Indigo, Purple, Pink, Red, Orange, Yellow, Green and
  Mint, the words on each black or white, whichever reads, and a line round a bubble the page would swallow.
  Settings › Appearance for every conversation, and a conversation's own in its settings.
- **Each conversation's own settings** (0.6.0; `lib/ui/chat_settings.dart`; Matt: "each chat should get it's own
  settings cog"): a cog at the conversation's top (and a tap on the name) opens its people, its background, your
  bubbles in it, its encryption, and mute, pin and archive.
- **The keyboard comes back** (0.6.0; Matt: "tabbing in and out of the app again makes it so the keyboard dissapears
  but the input stays selected so there is no way to re open the keyboard"). A tap on a field that already has the
  cursor where it was tapped changes nothing, so Flutter asked for no keyboard. Any tap on the message field asks
  for it now, and coming back to the app with the cursor in the field brings the keys back.
- **The icon** (0.6.0; Matt: "update the icon to use the one from the desktop"): the white ghost that is a speech
  bubble, on black (`art/app-icon.png`; `python3 tool/app_icon.py` makes the adaptive icon, the themed layer, the
  notification's icon, the setup screen's mark and the site's icons from it).
- **Speed** (0.6.0; Matt: "work on improving speed and performance"). Who a number is is kept until Android says the
  contacts changed, where it was asked again for every conversation on every text that came or went; Android's
  blocked list is read once for the whole list; a conversation's picture messages are read in one question, and who
  sent each is remembered; pictures are read apart from everything else and only the last forty are kept in memory;
  typing no longer redraws the messages; the app's start asks for its stylesheets, choices and wallpaper colours
  together. On an emulator with 161 conversations the list's first read took 697 ms and each one after 7 to 9 ms
  (before, every read was a first read). `adb shell setprop log.tag.GhostPerf VERBOSE` before the app starts writes
  each call's time and the frames' to Android's log.
- **The effects' characters move** (0.6.2; Matt, 2026-11-13: "i'm going to include 6 frame animations for each
  asset in a sprite sheet", then "Push an update and release after you've sliced all the animated pictures sprites
  and the sticker pack from the desktop"). Seventy-eight of the eighty characters came drawn six times each, three
  across and two down, in files named for the effect and the character's place on its sheet
  (`bye_r1c2 · wave right hand.png`). `python3 tool/effect_anims.py ~/Desktop/Animated` finds each drawing by its
  shape (`effect_sprites.cut_grid`) and lays the six side by side as they stood in their places, so what moves
  between drawings moves and what keeps still keeps still: `assets/effects/<effect>-a<N>.webp`, 5.5 MB in all, with
  a picture of each strip in `build/effect-anims/`. The app plays a character's strip at eight drawings a second
  where it has one, each character starting on a drawing of its own, and shows the still where it has none
  (`EffectSprite`; balloons' first and confetti's second character are not drawn yet). The drawings themselves, a
  quarter of a gigabyte, are not in the repository: they are in the folder Matt keeps them in.
- **Mischief, a fifth sticker pack** (0.6.2): the dark-cute one, drawn for itself: our ghost with little horns and a
  heart-tipped tail in black, purple and hot pink. Its sheet of sixteen (`art/stickers/mischief.webp`) is cut by the
  same tool as the other packs (`python3 tool/sticker_packs.py mischief="<the sheet>"`). With five packs the
  sheet's tabs slide, and the pack it opens on is brought into view.
- **Swiping a conversation** (0.7.3; Matt, 2026-11-14: "add swiping to archive, further drag to delete, drag the
  other direction to pin, add haptic detents for each"). A row of the list dragged to the left uncovers Archive,
  dragged further Delete, and dragged to the right Pin (`lib/ui/swipe_actions.dart`). Each is a detent: the phone
  ticks as the row passes into Archive or Pin, knocks harder into Delete, and ticks lightly on the way back out, so
  the hand knows what letting go will do. Letting go does it and the row slides back; deleting still asks first.
  Archive, pin and delete change the list at once, before Android has answered.
- **Deleting that says when it has not** (0.7.3; Matt: "deleting messages isn't working"). On an emulator a text, a
  picture message and a whole conversation all delete, so what he met could not be made to happen here. What was
  wrong either way: a delete Android refused left no word (the screen said "deleted"), and a deleted conversation
  stayed in the list until every conversation had been read again. `Store.deleteMessage` and `deleteThread` now ask
  a second way where the first deletes nothing, check that the thing is gone, and tell the screen if it is not
  (with a line in Settings › Developer); the row or message goes from the screen at once and comes back with the
  reason if Android would not delete it.
- **The update banner, redone** (0.7.3; Matt: "Redo the update banner to show over the content but not over the
  header, make it have an x button and be more colorful"). A card in indigo, violet and pink that hangs under the
  page's header (`HeaderEnd` marks where each page's header ends; on the list that is under the search field) and
  over its content, with Update now and a cross that is always there. It was a bar across the very top that pushed
  every page down.
- **White bubbles** (0.7.3; Matt: "change the default chat bubble to be white"): your own bubbles are white where
  no colour has been chosen, with the line a white bubble needs on the light page. Anyone who chose a colour keeps
  it; Settings › Appearance has the others, the old teal ("Uplink") among them.
- **The logo where there is nothing** (0.7.2; Matt, 2026-11-14: "I also want the ghost image used when there are no
  messages to use the logo"). The empty list, an empty archive and a search that finds nothing show the app's own
  mark, the white ghost on black as it is on the home screen (`GhostLogo` in `lib/ui/common.dart`), where an
  outline of a ghost stood.
- **Reactions, plainer** (0.7.2; Matt, 2026-11-14: "The reactions should show up under the context menu not a second
  row under emoji, don't shwo the border on the emoji reaction just show the emoji's with no background pinned under
  it a bit larger"). Holding a message shows the reactions, then what can be done with the message, then the screen
  effects in their row under that menu, where the effects sat between the two (`lib/ui/message_popover.dart`). A
  message's reactions are the emoji alone, a little larger, pinned under the bubble: no chip, line or shadow round
  them, and a count only where there are more reactions than emoji shown (`_ReactionChip`).
- **Updates while the app is in front** (0.7.2; Matt, 2026-11-14: "it should auto check for updates when the app is
  in focus"). The app looks at ghost-sms.com each time it comes forward and every ten minutes while it stays there
  (`Updater.focusCheck`, from `MainActivity.onResume`; no oftener than once a minute), where it looked as it opened
  at most twice a day and as a page opened. What it finds is on the banner over every page; with automatic updates
  on it downloads, and installs by itself where Android allows that without asking.
- **Mischief moves** (0.7.1; Matt, 2026-11-14: "Update the sticker pack to use the animated sprites from the
  desktop"). `~/Desktop/AnimatedStickers` held each of the pack's sixteen stickers drawn six times;
  `python3 tool/sticker_packs.py mischief=~/Desktop/AnimatedStickers` cuts each into its drawings, lays them in one
  frame as they stood, gives each the white edge and writes an animated PNG (`assets/stickers/mischief/07.png`,
  320 pixels, 130 ms a drawing, 157 to 217 KB): one file that is the sticker in the app and what is sent. An
  animated PNG moves on an iPhone and in this app and is an ordinary still picture, its first drawing, to an app
  that does not know the kind, with its clear edge kept either way; a GIF would move everywhere but has no soft edge
  and few colours. The colours are chosen for it (`few_colours`: median cut and dithering for what is solid, a few
  greys at a few strengths for the soft edge), since the first attempt banded. `Sender.sendSticker` sends one that
  moves as it is (`Stickers.moves` looks for the animation's mark). The other four packs are stills as before; the
  drawings themselves (44 MB) are not in the repository.
- **Picture messages that keep trying** (0.7.0; Matt, 2026-11-14: "let's focus on reliability of sending pictures
  and whatnot"). A picture message that fails for want of a connection, or because the carrier's server is in
  trouble, is sent again by the app itself after twenty seconds and again after ninety (`MmsWhy.worthAnotherTry`,
  an alarm to `MmsResultReceiver.RETRY`), standing as Sending meanwhile; the person is told only if the third try
  fails too. Not where they have to do something first (mobile data off) or the carrier said no to the message. A
  picture message that was fetched and could not be read used to be gone, since a carrier lets go of a message once
  it is fetched: its bytes are now kept (`files/mms-kept/`) and read again each time the app comes forward, which
  is after every update, when the reading may have been mended; the Developer log says why it could not be read and
  how it begins. And a message left on Sending for a quarter of an hour (the phone switched off, the app stopped
  before Android answered) is marked not sent, so it can be tried again (`Store.failStale`). Tried against the
  stand-in carrier: with its server refusing the first four attempts, the first try failed, the app tried again
  unasked and the sticker went; a message it could not read was put by and logged.
- **Picture messages that say why** (0.6.2; Matt, 2026-11-13: "It seems like picture sending is also not working at
  all almost like MMS isn't working"). Picture messages had never run anywhere, so they were run: on an emulator
  with a stand-in for a carrier ([tool/mms/](../tool/mms/README.md)) a sticker and a 4000×3000 photo went out, both
  read back whole by Android's own parser (`PduParser`), and a picture message announced to the phone was fetched,
  stored and shown. So what stops one on a real phone is the phone's or the carrier's, and the app now says which.
  A picture message that fails says why under it ("Not sent: mobile data is off. Picture messages need it, even on
  Wi-Fi."; `MmsWhy.kt`, from Android's result code and the carrier's HTTP answer). A carrier that takes a message and
  refuses it in its answer (X-Mms-Response-Status), which Android reports as sent and the app used to show as Sent,
  is shown as not sent with the carrier's own words. The message field says what would stop one before it is tried
  (mobile data off, the carrier's settings disallowing it, no SIM). A picture message announced and not fetched used
  to be lost; now it waits and is asked for again each time the app comes forward, for five days (`MmsDiag.kt`).
  Settings › Android › Picture messages shows all of it, how the last one sent and the last one received went, and
  copies a report with no messages, names or numbers in it.
- **Photographs** (0.6.2; Matt: "Stickers seem to work fine its specifically media messages like pictures"). What a
  photograph goes through and a sticker does not was read again and tried, and four things were wrong. Trying a
  failed picture message again sent its words alone as a text and deleted it, so the picture was gone: it now goes
  again with its own pictures, read back from Android's store (`Sender.resendMms`). On a message that was a picture
  and no words, "Tap to try again" did nothing, because the picture's own tap (open it) won and the red line took
  none: both send it again now. A picture that could not be read was left out without a word and the message went
  with nothing in it: now nothing goes, and the screen says why, with the pictures put back in the field. And the
  JPEG made from a phone's HDR photograph carried a second picture inside it (a gain map), which a carrier's server
  is not known to take: a plain eight-bit JPEG is made (`shrink`). A message is never made larger than 1 MB whatever
  the carrier's settings say, and one the carrier refused goes again with its pictures under 300 KB in all.
- **Settings › Developer** (0.6.2; Matt: "Maybe it would be good to include a developer setting with copying errors
  and reporting"): the app's own log (`DevLog.kt`, the last 300 lines, kept in the app's files): every call that
  failed, every error on the screens' side, and each picture message as it went (what the picture was, what it was
  made into, the carrier's limit, Android's result, the carrier's HTTP answer and status). Copy the report, Share
  the report (Android's share sheet: an email, a note), Clear the log. No message's words go in it and what looks
  like a phone number is struck out.
- **A phone with a great many messages** (0.6.1; Matt, 2026-11-13: "Users with a ton of messages stored on their
  phone are taking forever to load, see if we can load by most recent first so that things are faster"). Measured on
  an emulator filled by `python3 tool/seed_store.py emulator-5586` with 3,000 conversations, 126,000 texts and 19,600
  picture messages: 0.6.0 showed nothing for 21 seconds, read the whole list again for 5 seconds every time a text
  came or went, and held a conversation's messages behind that read. Now the list is read the newest first
  (`Store.conversationsPage`, `_load` in `lib/ui/conversations.dart`): the newest forty and the pinned ones at once,
  which is the screen, in about a tenth of a second, then the rest 250 at a time behind them (4.6 seconds for all
  3,000 the first time, under a tenth after), with "Loading older conversations…" at the list's foot. A text that
  comes or goes reads only the newest again (13 ms). What made it slow was a question to Android for each
  conversation where one does for all: every conversation's address (`readCanonical`), every contact's numbers
  (`knownNumbers`, found by `ContactKey` and then compared whole as before), and the summary of a conversation whose
  newest message is a picture, which is now read once and kept until the conversation changes (`latestSnippet`). The
  list is read on a thread of its own, so nothing waits behind it. A conversation opens on its newest 120 messages
  and reads 300 more each time the reader nears the oldest held; before, the newest 300 were all it could show.
  Settings and a conversation's own settings no longer read the whole list to learn one thing.
- **The effects' own pictures** (0.6.0; Matt: "the ghost messages assets are on the desktop, please wire them all and
  slice them up"). Each of the twenty effects has a sheet of about twelve sprites drawn for it
  ([docs/effect-sprites-prompt.md](effect-sprites-prompt.md)): four ghost characters and eight props.
  `python3 tool/effect_sprites.py <folder>` keeps the sheets in `art/effects/` (lossless, the background remover's
  halo cleared) and cuts each into its sprites by shape, not by a grid, into `assets/effects/<effect>-h1.webp…` (the
  characters) and `-p1.webp…` (the props), with a picture of every sheet's cuts in `build/effect-sprites/` to look
  over. The app moves them (`EffectSprites` and `_spritePlans` in `lib/effects.dart`): props many and small,
  characters few and large, rising, falling or bursting as the effect does. What only the app can draw stays under
  them: the fireworks' and lasers' light, the spotlight, Echo's copies of the message's words. An effect with no
  pictures is drawn as before. 240 sprites, 2.6 MB.
- **Reactions under the message, and effects as reactions** (released by 0.7.4; Matt: "I want the message reactions to
  pop up under the message like imessage does", "I'd like to be able to react with full screen effects by pressing
  and holding on a message as well"). A long press on a bubble dims the page round it and brings up, beside it, the
  reactions, then the twenty screen effects, then Copy, Edit and Delete (`lib/ui/message_popover.dart`). An effect
  chosen there goes as a reaction with the effect's own emoji (`Reacted 🎈 to “…”`), which every phone can read; this
  app hangs it on the message and plays the effect over the conversation, on both phones, once.
- **A picture that could not be downloaded** (released by 0.7.4; Matt: "the message app said that a photo could not be
  downloaded… when I tap it I'd like it to take me to the associated chat and show the failed image with a retry if
  needed"). A picture message is announced by the carrier first and fetched after. The announcement is now kept in
  the sender's conversation until the picture is here (`Store.insertMmsNotice`): "Downloading picture…" while it
  comes, and where it cannot be fetched, "This picture couldn't be downloaded" with Try again, which asks the
  carrier for it once more (`MmsPushReceiver.retry`). The notification opens that conversation. Before this the
  notification led nowhere and nothing was kept to try again from.
- **The update banner** (released by 0.7.4; Matt: "the app should auto check for updates on load of any page so it pops
  the banner"). Every page that opens asks for a look for a newer version, made no oftener than every five minutes,
  and while one is waiting a banner over every page says which, with Update now (`lib/ui/update_banner.dart`).
- **Voice messages** (released by 0.7.4; `Voice.kt`, `lib/ui/voice.dart`; Matt: "I also want to have the ability to send
  audio messages"). With nothing written, a microphone stands where Send would. Tap it and the composer becomes the
  recording: a clock, how loud it hears you, how long one may run, a bin to throw it away, Send. It goes as a
  picture message does, an MMS with one sound in it (AAC in an `.m4a`, about three kilobytes a second), so any phone
  can play it and it is not encrypted, which an encrypted conversation says before it goes. How long one may run is
  what the carrier lets a message weigh: about a minute and a half at 300 KB, about five minutes at 1 MB; the
  recorder stops itself there. One that comes or goes is drawn as a player: play and pause, how far through, how
  long. Android gives the default SMS app the microphone along with the role, so it is asked for only where that was
  taken back; it is open only while a recording is under way with the app in front, and leaving the app throws the
  recording away. One that did not go is sent again whole by 0.6.2's `Sender.resendMms`, as a picture is. On a Mac a
  voice message is named and not played.
- **Stickers** (0.6.0; Matt: "generate 4 sticker packs using our ghost mascot we've developed including a sanrio
  one"). Four packs of sixteen, made by `python3 tool/sticker_packs.py` from the ghost's poses on the effects' sheets,
  each with a sticker's white edge: **Uplink** (hello, boo, wow, sorry, coffee, asleep), **Love**, **Party**, and
  **Sweet**, the pastel one: the ghost in soft pink, lilac, mint, butter and sky with little hearts, flowers and
  sparkles. Sweet is our own ghost in that cute pastel manner; none of Sanrio's characters, names or drawings are in
  it, since those are Sanrio's. The sticker button is in the message field while it is empty; the sheet
  (`lib/ui/sticker_picker.dart`) has a tab for each pack and opens on the one last used, and a tap sends. A sticker
  goes as a picture message (`Sender.sendSticker`: a PNG of 55 to 130 KB, so its clear background survives and any
  phone can show it), which means it is never encrypted, and the sheet says so in an encrypted conversation. Its
  file's name (`ghost-sticker-love-03.png`, `Stickers.kt`) is all that makes this app draw it small on the page with
  no bubble, and call it "Sticker" in the list; any other app shows a picture. 64 stickers, 1.3 MB.
- **Their texts are coming without encryption** (0.7.4; `E2e.arrived`; Matt, 2026-11-14: "we need to be able
  to detect if a user is sending us unencrypted messages and let us know so we can disable it"). Encryption on with
  someone seals what goes to them; if they have turned it off, changed phones or left the app, they cannot read it,
  and until now nothing said so. A text that comes from them plain while encryption is on is counted: the first one
  raises a notification, and the conversation says "Sam's last 2 texts came without encryption…" over its message
  field with Turn off beside it and a cross to put it away (it comes back with their next plain text). A text that
  comes sealed again clears it. The app's own texts (a key, a chat background) count as neither. A conversation's
  settings say the same under Encryption, and so does the Mac, where it is said and turned off from the phone.
- **Videos** (0.7.4; `Video.kt`, `lib/ui/video.dart`, `macos/Runner/DeskVideo.swift`; Matt, 2026-11-14: "mp4
  files are not loading it just shows up as a string of text for the filename"). A video in a message is drawn as a
  picture of where it starts, with Play over it and how long it runs, where it was its file's name and no more. A
  tap plays it: the whole screen on the phone (Android's own player and controls), a window of its own on the Mac
  (the Mac's). The phone makes the picture from the message's own part; the Mac brings the video's bytes over the
  link as it does a picture's, and keeps them in a file only while the picture is made or the window is open (its
  folder in the temporary directory is removed as the app opens and quits). One no picture can be made of (a kind
  the device cannot read) is still named, and can still be tried. Sending a video is not part of this.
  - **Uplink's own player on the phone** (0.7.36; `lib/ui/video_screen.dart`, `videoFile` in `Video.kt`; Matt,
    2026-11-15: "id like a video player built with glacier UI right now it looks like a very old android core system
    player"). On black, a round frosted back button with who sent it, and a frosted dock: play/pause, where it has got
    to, a scrubber, its length, mute. A tap shows or hides the controls (they go by themselves after 3 s while it
    plays); a double tap either side skips 10 s. Played by `video_player` (ExoPlayer) from a file: the MMS part copied
    into the cache, or the one Google Messages' helper brought down. The Mac keeps its own window.
- **What a computer may ask of the phone** (0.7.4; Matt, 2026-11-14: "the desktop app should get all featues
  its missing from mobile", and of the Mac's message field "an emoji picker, file upload, voice memo and sticker
  selector"). The link carries what the phone's screens do: deleting, editing, sending a picture message again,
  blocking, encryption on and off, and pictures, a voice recording and a sticker sent from the Mac, handed to the
  phone in pieces and sent by it once ([docs/desktop.md](desktop.md), "What they say to each other"). The Mac
  has its own panel for choosing pictures, its own emoji, a recorder and a player. A phone with an older app says
  it does none of it, and the Mac offers none (`Sms.can`). The screens do not offer these yet: that is the shared
  shell's to switch on.
- **The Mac app updates itself** (built 2026-11-14; Matt: "install the app on my mac and make sure it has OTA
  updates so we don't need to reinstall again"). It reads `https://ghost-sms.com/mac.json` as it opens and every six
  hours, brings the newer app down, takes it only if it is whole and signed by its own team (Matt's Developer ID),
  puts it beside itself and swaps the two on Restart to update or on quitting. Ghost.md's Mac updater, carried
  over. `node tool/release-mac.mjs` makes a release (`--install`, `--notarize`, `--publish`). Nothing is published
  yet ([docs/desktop.md](desktop.md), "Updating itself").
- **A link in a message opens** (0.7.6; `lib/links.dart`; Matt, 2026-11-14: "I can't click to open links in
  the desktop app"). A link was underlined and nothing more, on the phone as on a computer. Now a press on one
  opens it in the browser: the phone's (`Arriving.openLink`), or the computer's own (`open`, in
  `lib/desktop/remote.dart`). `MessageLink.find` says what a link is (http, https or www up to the next space,
  less the full stop, comma or stray bracket that ends the sentence), and only a web address is ever opened:
  nothing in a text can start another app. A long press is still the message's menu. On a Mac the pointer turns to
  a hand over one. The Mac has it from its first release (0.7.6, 2026-11-14); a press there has not been watched.
- **Pictures that never arrived, on Verizon** (0.7.4; Matt, 2026-11-14, with his phone's report: "Im getting this
  error on freshly sent photos": `not fetched: the carrier no longer has it … (result 4, HTTP 404)`). Verizon
  announces a picture at an address that stops at "=" and serves it only with the announcement's transaction id
  after it; its settings say so (`enabledTransID`), Android's own texting apps add it, and this app did not, so
  every picture sent to a Verizon phone was "not found". Now the id is added where the carrier's settings ask
  (`MmsWhy.fetchAddress`), and where they do not say and the bare address is answered "not found", it is asked for
  once more with the id before anyone is told (`MmsWhy.worthAskingWithId`). Each fetch writes which server was
  asked and how to the Developer log. Reproduced and mended on an emulator against a stand-in carrier that behaves
  that way (`tool/mms/README.md`); not yet seen on Verizon itself. Pictures that failed before can be asked for
  again with Try again, for as long as the carrier keeps them. An error of the app's own in the report
  ("Null check operator used on a null value") said nothing of where: such a line now names where it was thrown.
- **Routes: a relay system that can be swapped** (0.7.4; [docs/network.md](network.md); Matt,
  2026-11-14: "implement a full relay system for the app that's replacable and swappable ... The goal will be to
  have multiple sources to feed data to eachother from wifi locally, p2p, internet, sms, etc"). `lib/net/`: a route
  is one interface (`Carrier`), the switchboard chooses between routes, falls back and seals, and two routes exist:
  the relay server's hub (`relay/lib/hub.dart`: names made from keys, packets held for someone away, who is here,
  rooms to join and leave) and SMS data texts, which no texting app shows and which reach a closed app. The people
  the routes reach are the people encryption is on with. Settings › Network shows each route with a switch, the
  relay server's address, and a test to each person that says which route carried it. Nothing in the app is carried
  by them yet but that test: calls, receipts and the local-network and peer-to-peer routes come next. The hub is
  on our server since 2026-11-14 (`wss://ghost-sms.com/hub`; `tool/deploy-relay.mjs`, `relay/README.md`), tried
  from outside with two made-up installs (`tool/net/live_hub_test.dart`); two real phones through it are not
  yet seen.
- **Invite someone by text** (0.7.4; Matt, 2026-11-14: "Id like to also be able to invite people to join
  ghost messaging over text which would prompt them to install the app"). Settings › Network › Invite someone by
  text opens a new chat with the invitation written (`inviteText` in `lib/ui/network.dart`: what the app is for and
  ghost-sms.com, where it is downloaded); the person chooses who, may change the words, and sends it as any text.
  Once the other has the app and the two text each other, the app's own finding of the other (`GhostMark.kt`)
  offers to turn encryption on, which is what makes them someone the routes reach. Not done: an invitation that
  carries this phone's key, so that the first text from the other phone is all it takes.
- **One frame, phone and computer** (0.7.4; `lib/ui/shell.dart`; Matt, 2026-11-14: "Unify the UI experience
  to match on desktop and mac as well the desktop app should get all featues its missing from mobile and thr mobile
  app should gain the nav from desktop"). `AppShell` is the list of conversations and a pane for what is opened from
  it. In a window 640 wide or wider (a folding phone opened out, a tablet, a computer) the list is down the side,
  as the Mac's first had it, with what is open beside it, its row marked, and no way back drawn; narrower (a phone,
  a folding phone's cover) the list is the screen and what is opened slides over it. Both are kept in place as the
  window changes, so a conversation open on the cover, and what is half written in it, is still open when the phone
  is opened out. The way round is the Mac's pill floating at the list's foot (`lib/ui/nav_bar.dart`: a new chat, the
  messages, the contacts, the archive with its number, Settings), where the phone had a round "New message" button,
  Settings in the header and Archived as a row at the list's end. Android's back closes what is in the pane, then
  leaves the archive, then leaves the app. What a notification
  or another app's "text this number" asks for opens in the pane too. The Mac's window is this same frame
  (`lib/desktop/ui/shell.dart` is a few lines now): `AppShell` takes what the Mac keeps
  under its search field (`status`), what its pane says when empty (`nothing`) and its own Settings (`settings`).
  What a screen offers on a computer is what the phone it is paired with says it does for one (`Sms.can`):
  pictures, stickers, voice messages, editing, deleting, blocking, encryption's choices; a phone that is behind is
  offered none of them.
  A held message's effects are behind an item of its menu, Effects, which opens them by name in the menu's place
  (Matt: "Message effects should be under a literal effects item on thr message context that opens a sub context
  to the effects not a row of effect icons").
- **The list's tabs** (0.7.10; Matt, 2026-11-14: "add a right click menu for the codes and messages tabs as
  well as a button to mark all read and change the messages and codes to a segmented toggle"). Messages and each
  section a plugin makes (Codes, Spam) are one segmented toggle under the search field (`SectionTabs` in
  `lib/plugins/ui.dart`), where they were chips in a row. Beside it, Mark all read marks every unread conversation
  of the tab shown (`MarkAllRead`; quiet while nothing there is unread, and standing alone where there is no
  section to make a tab of). A press with the other button on a tab, or a long press, brings up that tab's menu:
  Mark all as read, and Select all, which chooses every conversation of the tab for the bar at the top to archive
  or delete. Since 0.7.11 (Matt, 2026-11-14: "change mark all as read to just be the icon in a
  circle button", "the segmented toggle for messages vs codes can be a size larger") the button is its picture
  alone in a circle as tall as the toggle, with its words in a tip under a resting pointer (`HoverTip` in
  `lib/ui/nav_bar.dart`, the pill's own tip made public), and the toggle is the kit's middle size.
- **The Archive and Settings rings' menus** (0.7.11, small since 0.7.12; `lib/ui/nav_bar.dart`
  `NavItem.menu`, `_archiveRows` / `_settingsRows` in `lib/ui/shell.dart`; Matt, 2026-11-14: "add a right click
  context menu to archive as well and settings to quick jump to settings sections", then of the sheet across the
  window's foot it first was: "too large and way too wide", with a picture of a small list hung by its button).
  A press with the other button on either ring, or a long press, hangs the kit's menu (`GlacierMenu`) over the
  ring: twelve to fifteen rems across, its right edge on the ring's, no taller than the window has room for, with
  more rows than that scrolling inside it. Archive's: how many are archived, Mark all as read (every archived
  conversation that is unread, with the archive left closed) and Select all (the archive opens with everything in
  it chosen, for the bar at the top to take back out or delete: `ConversationsScreen(archived: true, selectAll:
  true)`). Settings': its sections by name, as they stand for this device and these choices, in their groups
  under the groups' names (`settingsGroupLabel`; a section alone in its group has none), each opening Settings at
  that section; its row in Settings' list is brought into view where it was out of sight. The list's tabs' menus
  are still the sheet.
- **Calls as a list, ripples, a dock, three list layouts and a call capsule** (0.7.22; Matt, 2026-11-15:
  "make the voice chats a list of participants don't show the squares unless someone turns on video and make the
  profile picture habe wobbly ripples going out when talking ... voice controls at the bottom in a dock ... an icon
  only segmented toggle ... add voice chats to the list as well, try a few different layouts ... including a mixed
  view ... rework the active call indicator").
  - A call is everyone as a list (`CallPanel`), a picture only for whoever has video on, and the buttons in a dock
    at the foot (`CallDock`). Faces ripple with wobbly rings while their owner talks (`lib/ui/ripple_avatar.dart`),
    from WebRTC's audio levels read several times a second (`RtcMedia.levels`). The browser page does the same.
  - The list's toggle is three icons: Messages, Codes and Voice, the channels (`VoiceRow`, live in green), always
    there ("use the segmented toggle with the three icons instead of intertwining them remove the other options for
    now"). The pill has five rings again: calls are the Voice tab ("lets remove the calls icon in the dock").
  - While in a call your face floats over the list's corner, rippling as you talk, ringed green, marked red when
    muted (`CallBubble`; "the active call floating in a single avatar with our speech wobbles coming out"); a press
    opens the call.
  - Press and hold someone in a call (or press with the other button) for: Mute for me (silenced here only), their
    volume here from nothing to 200%, Add as a friend where they have a username (members now say theirs), and Copy
    name; for yourself, mute and deafen. Each person's volume and mute are kept and applied in every call
    (`Voice.setVolume`/`setSilenced`, `RtcMedia` with WebRTC's per-track volume).
  - A paired computer's voice channels are the phone's (`Voice.answerDesk` on the phone through android DartAsk
    "voice"; `Voice.syncNow` on the computer, at once and every eight seconds): the phone's groups' channels and its
    own, its name and username to go by; a channel made or removed on the computer is made or removed on the phone.
  - The new ring asks: a new chat, a new group, or a voice call, which names the channel, shares it with friends you
    pick and puts you in it ("The new button should also ask for new chat, group or voice call").
  - In a call the Voice page is the call alone: who is in it as plain rows, not in a card, and the dock ("I want the
    call screen to be super simple too just a list of chatters and the call controls", "Make the lists of people not
    in a card"); a picture only appears for someone who turns video on.
- **Hangouts by link, in a browser** (0.7.22; site/join; Matt, 2026-11-14: "Make the voice hangouts
  possible to share via a link so people can join to talk anonymously or sign up through the browser similar to a
  zoom meeting"). A hangout's options (and the call, for one that is not a group's) copy
  `https://ghost-sms.com/join/#<seed>.<name>`: the seed is after the #, which a browser sends to no server. The page is
  a member of the channel in the browser, the app's protocol written again in JavaScript (`site/join/voice.js`):
  who is there before joining, a name or "Guest", microphone and camera, then the call with its tiles, mute, video
  and leave. Sign up claims a username on the relay for a key kept in the browser (IndexedDB, not readable even by the
  page). Guests are marked in the app's call. `tool/voicebench/join_test.mjs` runs two browsers through it against a
  local relay (sound and video both ways, the same room and token as the app). Not yet: a TURN server, so two people
  on strict networks may not connect; friends and messages in the browser.
- **Bigger count badges** on the pill's rings and the filter (24 px, 13 pt; "make the notification count badges a bit
  bigger on the filter and other places where they're listed").
- **Uplink for Windows, and Mac and Windows downloads on ghost-sms.com** (2026-11-15; Matt, 2026-11-14: "Add a
  mac and windows build to ghost-sms.com"). The desktop app builds for Windows (`windows/`, built on GitHub's Windows
  runners by .github/workflows/messaging-windows.yml, which also installs it silently and checks it opens a window)
  into an Inno Setup installer (`windows/installer.iss`: per person, no administrator, Start menu, uninstaller).
  `tool/release-windows.mjs` starts that build and puts `ghost-messaging-setup.exe` and `windows.json` on the site;
  0.7.21 (35 MB) was the first, unsigned, so Windows asks once before running it. On Windows the pairing is kept in
  %APPDATA%, the phone is found by its address or the relay (no Bonjour), the Mac's updater is off, and the screens say
  PC. The site has Download for Mac and Download for Windows under Android's, each shown once its feed exists.
  Not yet: Windows updating itself, a signed installer, voice messages recorded on Windows.
- **gogho.st** (0.7.26, not released; site live 2026-11-15; Matt: "I got the domain gogho.st hooked up the box,
  please update all the links in app and everything to point through that domain instead of the ghost-sms one also
  point that domain to the website"). The site is at gogho.st (www redirects to it), and the app's updates (phone,
  Mac, Windows), the hub, the computer link's relay, hangout links and the invite all point there.
  ghost-sms.com still serves what copies installed before the move ask of it (their update feeds, /hub, /relay)
  and the sign-in pages at /link/*; every other address there redirects to gogho.st (tool/deploy-site.mjs).
  Kept on purpose: `@group.ghost-sms.com` in a group's address (a name phones store and send, not a link), and the
  relay's sign-in callbacks (`GHOST_PUBLIC_URL`), until gogho.st's callback addresses are added at Discord, X and
  Telegram. The folders on the box keep their names (/opt/ghost-sms-*).
- **Add a friend from a drawer beside Contacts' search** (0.8.1, not released; Matt, 2026-11-16: "move the Add button
  to the side of search and have it open a drawer to search and add users as well as setup username if hasn't been
  done already"). A round Add beside the search opens it: without a username of your own it asks for one first; with
  one it looks up an @username as it is typed (whole names only, never listed by their start) and offers Add, or
  Accept where they asked you (lib/ui/add_friend_drawer.dart). The requests and friends stay at the top of Contacts.
- **Mark all read covers Telegram and Signal** (0.8.0; Matt, 2026-11-16: "The mark read button should
  work for telegram and signal as well as standard messages"). The button counts the tab's unread chats from every
  network with its unread texts, so it is no longer grey when only chats are unread, and reads them all; a network's
  own tab and its menu read that network's chats (`_unreadTexts`, `_unreadChats` in lib/ui/conversations.dart).
- **Mentions in spaces and circles** (0.9.20, not released; Matt, 2026-11-19: "Add mentions support to spaces and
  circles with the @user prefix"). "@" at the start of a word in a space's chat opens a list over the composer of the
  space's people (its members list, whoever wrote there, and in a circle everyone seen in it), narrowed as the name is
  written and best first: a name that begins with it, then a later word or a username, people here now, then whoever
  wrote last. A press, or Enter or Tab on a keyboard, puts in "@Name"; the arrows choose, Escape closes it. The
  message carries who each "@Name" means beside its words (`mn`: `[start, length, id]`, counted in the words), so a
  build from before reads the words as they are and two people of one name are told apart; a mention is believed
  only where the words show it at an "@" (`Mention.checked`), so nobody is called by one hidden from the reader.
  Typing into a mention makes it plain words; a backspace into one takes all of it (`MentionEdit`). A mention is drawn
  in the accent and pressed for who it is, with Mention them back; a message that mentions you has the accent's bar
  (a circle's channel) or rim (bubbles); an unread mark reads "@" where something unread mentions you; and on the
  phone a mention is notified, opening its space (Settings › Notifications › Mentions in spaces; a space's other
  messages still don't notify). Someone's phone and paired computer are one person: a mention of either reaches both,
  known by their username (`HangoutRoom.mentionsMe`). lib/mentions.dart, lib/ui/mention_field.dart,
  lib/voice/mention_alerts.dart. Not done: @everyone and roles; a notification while the app is closed (the relay
  holds a space's messages for nobody in particular); a computer's or iPhone's own notification.
- **Spaces in Messages; a group's space is its conversation** (0.8.10, not released; Matt, 2026-11-17: "each group
  should come with a space but I'd also like spaces to show up in the main chats list with a preview of the last
  message sent in the space"; he chose one chat per group, staying connected for previews, and side by side when wide).
  Each space is a row among the conversations, newest message first ("Riley: Yes! Bring your notes"), with its unread
  mark and, while anyone is in its call, a green headphones count where the time goes; Mark all read reads spaces too.
  The app stays in every space's chat room while it runs (`Voice._listenAll`, `unreadIn`, `markRead`), and a room the
  relay dropped asks again for what it missed once back (`HangoutRoom._event`). A space opens as a chat with Join voice
  at its top; on a phone, with people already talking in it, it opens on who is in the call, tapped to join, with the
  chat a switch away. A group of friends is its own space: its conversation's row shows its call's count, a pill with
  who is in voice and Join floats at the top of the conversation (`SpaceLiveBar`), and the group in the Spaces tab
  opens the conversation.
- **Invite people into a space from the app; the chat bar above the keyboard** (0.8.2, not released; Matt,
  2026-11-16: "also make a way to invite friends from the app into spaces and invite people into spaces through the
  app"; "the chatbar doesn't move up when in the chat section of a space"). Every Invite (each call design, the space's
  page, its menu's "Invite people", its settings) opens one sheet, `showSpaceInvite` (`lib/ui/space_invite.dart`):
  friends on Uplink to tick and send (`Voice.share`), and for anyone else "Text an invite" (a new text with
  the link written in), "Copy invite link" and "Share link…". A friend sent a space sees "<name> invited you to
  <space>" with Join and Not now (the ring card). Only roles that may invite see it, and a group's call is never
  offered. In the Voice chat design's chat on a phone the message bar now stands just above the keyboard.
- **Voice chat is the default space call, in the app's own look** (0.7.49, not released; Matt, 2026-11-16: "Change
  the telegram one to be our colors without the gradients and our voice effects make the chat window 33% of the screen
  as well then deploy this as the default version"; "Make a few other small tweaks to make it ours and less like
  telegram"). `SpaceDesign.fallback` is the Voice chat design (`lib/ui/space_designs/telegram.dart`); Standard, the
  earlier layout, and the other five stay in Settings › Developer. It now follows the app's light and dark colours,
  flat with no gradients (a test reads the file to keep it so), the app's wobbly ripples on every face and round the big
  mic button, the chat docked at exactly a third of a computer's window (a sheet on a phone), and the app's words and
  pieces: the space's name with "N in voice" as its title, "talking", "Mic on" / "Muted", "Invite to space", the app's
  RoleTag, no Telegram drag handle. Built, reviewed adversarially, fixed and checked again in two passes.
- **Six other designs for a space's call, behind a developer switch; your own voice activity alone** (0.7.49, not
  released; the switch and all but one of the designs **removed 2026-11-24**, Matt: "remove the other video call
  layouts from the codebase we only use the default one now": Voice chat, the default since 2026-11-16, is how a
  space's call is drawn, and `lib/ui/space_designs/` holds it, the call's model and the plugins' places alone; Matt,
  2026-11-16: "give me 6 alternate designs for the calling chat and video screens for spaces,
  Additionally make it so that even when we're in the call alone we see the voice activity of ourselves release all 6
  versions under a developer setting flag so I can toggle them on and off. Use iconography and good labeling and base
  the designs off popular voice and video chat apps that exist today").
  - **The switch:** Settings › Developer › Space call design: Standard (the app's own) or one of six. With one chosen,
    a space's call opens as a page over the whole window (`openSpaceCall`, `SpaceCallPage`); Minimise puts it away to
    the call banner, which brings it back.
  - **The six** (`lib/ui/space_designs/`): Voice channel like Discord (dark tiles, green outline on whoever talks,
    Text in voice panel), Meeting like Zoom (speaker and gallery views, labelled toolbar, Participants and Chat
    panels), Full screen like FaceTime (whoever talks fills it, you in a corner, glass controls), Rounded tiles like
    Google Meet (audio bars, pill toolbar, People and In-call messages), Audio stage like Clubhouse and X Spaces (big
    rippling faces on stage, listeners below, chat as Comments), Voice chat like Telegram (a dark sheet of people with
    waves, one big microphone button). Each works on a phone and a computer window, light and dark, with an icon and
    words on every control (`SpaceWords`, the same words in all six), and draws from one model, `SpaceCall`.
  - **Built** by six agents in parallel, each design then reviewed adversarially against its brief, fixed and
    checked again (tests: `space_design_<name>_test.dart` for each, `space_designs_test.dart` over all, pictures
    `test/shots/space-*`).
  - **Your own activity alone:** the level meter (`RtcMedia`) is now connected to a silent partner on the device, so
    the microphone really sends and is measured with nobody else in the call; what arrives at the partner is never
    played. Not yet heard on a phone or the Mac.
- **Hangouts get a chat, and roles and permissions as Discord has them** (0.7.25; Matt, 2026-11-15:
  "Implement a permissions system similar to discord for hangouts and add a chat to hangouts so the whole group can
  send messages to the hangout as well as voice and video, make default roles such as admin, moderator, member").
  - **Owner.** A hangout made now carries its maker's public key (`VoiceChannel.owner`, in its link as a third part
    after the name, in the phone ⇄ computer sync and when shared with friends). The owner can do everything and can't
    be acted on. Hangouts made before this have no owner: everyone in them is a member and nothing can be changed.
  - **Roles** (`lib/voice/roles.dart`): Admin, Moderator and Member to start, each a set of permissions (Speak,
    Video, Send messages, Invite, Mute others, Remove people, Ban, Manage messages) and a rank; a role acts only on
    those below it. Admins edit what each role may do, add roles (above, between or below Moderator and Member),
    assign every role but admin, and choose the role new people join as. Only the owner makes admins.
  - **How everyone agrees without a server.** One `Roster` per hangout: numbered and signed by whoever changed it.
    A device keeps the highest-numbered roster it can check: signed by the owner, or by an admin whose being one the
    owner signed (`adminGrants`). Anyone in the hangout can hand it to a newcomer; no one else can forge one
    (hangout_test: a member's self-promotion, an altered roster, a copied grant, all refused).
  - **The chat** (`lib/voice/hangout.dart`): a second hub room beside the call's (`VoiceChannel.chatRoom`), sealed
    with the same key, joined while the hangout's page is open or you are in its call, so people out of voice can
    write too. The hub keeps nothing: each device keeps the last 300 messages, and someone coming in gets what they
    missed from the lowest id there (one copy, not one from everyone). Delete your own; Manage messages deletes
    those of roles below.
  - **Enforcement, on every device.** A message from a role that may not write is not shown. Someone muted for
    everyone (in the roster by an admin, or by a moderator while they are there) is silenced on every device and
    their own microphone is locked; a role without Video can't turn the camera on. Remove puts someone out now (they
    can come back); Ban is in the roster, so they are refused in the call and in the chat for good.
  - **Pages** (`lib/ui/hangout_screen.dart`): a hangout opens its page: who is here, Join voice, and the chat. In the
    call a toggle switches between people and chat. Roles show beside names; press and hold someone for their role,
    Mute for everyone, Remove and Ban, as your role allows. The shield opens Roles and permissions.
  - **Layout** (Matt, 2026-11-15: "When opening a hangout the left side should show the chat with some space below
    reserved for the navbar controls, the voice on desktop should show up on the left side with the right side reserved
    for chat, when a video starts split the right side 50/50 showing the videos above the chat"). A hangout opened from
    the list is in the list's place, its composer and dock standing above the pill (`HangoutScreen.inSidebar`). Beside
    the list (a computer, the Fold open) the call is the people and the dock there, and the pane is the chat
    (`HangoutStage`), whose top half becomes the videos (`CallVideos`) once anyone turns one on.
    Then (Matt: "clicking on a voice chat should show me the chat in the normal spot and connected participants with a
    "join" button ... hide the default navbar when in a hangout and show the call controls where it was"): a hangout
    pressed in the list opens where a conversation opens (`Voice.view`, VoiceScreen), with who is connected and Join
    voice at its top. In its call beside the pane, the people take the list's place (`HangoutPeople`) and the call's
    dock stands where the pill was; the pill comes back on leaving.
  - **Called "spaces" now** (Matt, 2026-11-15, picking from suggested names: "Space"). Everything people read says
    space: the Spaces tab and page, New space on the new button, Space settings, Delete space, Remove from space,
    a group's Group space, the walkthrough's calls page (re-voiced), the landing page and the join page ("Join a
    space"). Code names (`VoiceChannel`, `HangoutRoom`, `hangout_screen.dart`) and what goes over the wire ("hangout
    room", the roster's signed "ghost-hangout" text, link format) stay as they were, so links and rosters keep working.
  - **Menu and settings** (Matt: "a context menu to open settings for hangouts and manage permissions and such as well
    as delete the hangouts"): hold or right-click a hangout's row for Open, Settings and permissions, Copy invite link,
    Share with friends and Delete hangout (asked first; `showHangoutMenu`). Its settings page
    (`HangoutSettingsScreen`) is the link, sharing, the owner, the roles and permissions, and Delete.
  - **The browser** (site/join): the same chat beside the call, role tags, and the same rules. It checks rosters
    itself (P-256 by WebCrypto; tool/voicebench/roster_check.mjs checks rosters the app signed) and leaves when
    removed or banned. tool/voicebench/join_test.mjs covers the chat both ways and history for a latecomer.
  - **Not yet:** a moderator's mute is held only while they are in the hangout; the site's join page needs
    `tool/deploy-site.mjs` to go live. (A phone and its computer are one person in a hangout since 0.9.20.)
- **Delivery to friends: sent again until answered; the relay connection made again on coming back** (not
  released; Matt, 2026-11-16: "Yes, fix delivery"). A message the relay server had handed to a connection of the
  friend's that had just died (the app in the background) was lost with nothing to say so.
  - `Friends` keeps what went out and has had no answer (`friends_out`, so a closed app goes on after) and sends it
    again with the same envelope id: twenty seconds after, then twice as long each time up to five minutes, and at
    once whenever the routes change; after three days it is marked failed. The friend's app keeps the ids it has
    stored (`friends_in`, the newest 500), so a message whose answer was lost is not kept twice.
  - Back on the screen after 45 seconds or more away, the app makes the relay connection again rather than trust one
    the phone may have let die, and one that is down is tried at once rather than at the end of its wait
    (`HubCarrier.nudge`, `Net.resume`, main.dart's lifecycle).
  - Checked by tests (a route that swallows a message, a restart in between, a local relay dropped and back); the
    iOS Simulator keeps a backgrounded app's connection alive, so the dead connection itself was not reproduced live.
  - Not yet: groups of friends are not sent again (Groups.sendText). A closed app is woken by the entry above.
- **Matrix, WhatsApp, Microsoft Teams and Google Chat** (not released; Matt, 2026-11-17: "Let's add support for
  matrix, microsoft teams and google chat, enable whatsapp but warn the user that it's unsupported by whatsapp").
  Each is an `InboxNetwork`: its chats among the texts with its mark, read and answered here, between the device and
  that network only.
  - **Matrix** (`lib/inbox/matrix.dart`, helper `sidecar/matrix` on mautrix-go v0.33 with goolm's encryption, pure Go;
    `tool/build-matrixsidecar.sh mac|android|windows`): any homeserver or user id (`.well-known`), sign in with the
    browser (SSO to a 127.0.0.1 listener, which matrix.org's authentication service allows) or a password; encrypted
    rooms decrypt and sends are encrypted; the recovery key, optional, verifies this device and restores the key
    backup so older messages open. DMs and groups, replies, reactions, deletes, files both ways, invites. Blocking is
    Uplink's own list.
  - **WhatsApp** (`lib/inbox/whatsapp.dart`, helper `sidecar/whatsapp` on whatsmeow, MPL-2.0;
    `tool/build-whatsappsidecar.sh`): linked as a device the way WhatsApp Web is, by QR code or WhatsApp's 8-character
    phone-number code; WhatsApp's history sync brings recent chats. **The warning** (`whatsAppWarning`): WhatsApp
    doesn't allow other apps and may suspend or ban accounts it finds on unofficial ones. The link screen opens on it
    and asks for nothing until "I understand, link WhatsApp" is pressed; WhatsApp's Settings section shows it too.
  - **Microsoft Teams** (`lib/inbox/teams.dart`, Microsoft Graph, pure Dart): device code sign-in, work and school
    accounts only (Graph's chats don't serve personal accounts); chats polled every 30 s (the open one 6 s, 429s
    honoured), send, reply, react, mark read, delete own, inline pictures. "Not in this build" until built with
    `--dart-define=GHOST_TEAMS_CLIENT_ID=…`: an Entra app registration (multitenant organisations, public client flows
    on, delegated `offline_access User.Read Chat.ReadWrite ChatMessage.Send`, no secret).
  - **Google Chat** (`lib/inbox/google_chat.dart`, the Chat API, pure Dart): Google's consent page with PKCE and a
    127.0.0.1 redirect; Google Workspace accounts only; DMs, group chats and spaces, thread replies inline, send, reply
    into a thread, react, mark read, delete own; names through the People API. "Not in this build" until built with
    `GHOST_GCHAT_CLIENT_ID` and `_SECRET` (a Google Cloud project with the Chat and People APIs, a configured Chat app,
    the consent screen and a Desktop OAuth client). `chat.messages` is a restricted scope: offering it to everyone
    needs Google's verification; until then, up to 100 test users.
  - Releases pack the Matrix and WhatsApp helpers into the Mac app (Contents/Helpers, signed) and the phone's jniLibs,
    beside Signal's (about 12 and 15 MB on a Mac, 11 and 17 MB on the phone). Windows carries neither yet, as it
    carries no Signal helper.
  - Checked: each against stand-ins (Matrix 8 tests, WhatsApp 4, Teams 5, Google Chat 4) and the helpers' own `go
    test`; the Matrix helper found matrix.org's server and its sign-in ways live, the WhatsApp helper got a real QR
    code from WhatsApp. Not yet tried with a real account on any of the four.
- **A closed app woken when a friend writes** (not released; Matt, 2026-11-16: "Yes, wake-ups", "Check every ~15
  min"). What friends by username write waits on the relay server while the app is closed; now the app hears of it.
  - **iPhone**: after the welcome the app asks once whether it may show notifications, and says Apple's push token
    over its hub connection on every sign-in (`lib/standalone/wake.dart`, `HubCarrier.push`, `Net.setPush`,
    ios/Runner `pushRegister`, `Runner.entitlements` with `aps-environment`). When a packet is held for it the relay
    server asks Apple to show "New message", at most once a minute (relay/lib/pushes.dart: `pushes.json`, an ES256
    token signed with the relay's own P-256, sent by `curl --http2`; a token Apple no longer knows is forgotten).
    The notification says only that something came.
  - **Android**: Android's own JobScheduler, about every fifteen minutes (no Google services, no library): signs in to
    the hub only to look (`HubPeek.kt`; the hub's `peek`, which says how much is held and hands over and takes
    nothing) and shows "New message" when more is held than it last said. Not while the app is open or with no
    friend by username. The hub's greeting says `peek: true`; a hub that does not is not signed in to, since an
    older one would hand everything over to the look.
  - **Needs, to go live**: the relay deployed (`tool/deploy-relay.mjs`), and for iPhone an APNs key from the Apple
    Developer account (Keys › +, Apple Push Notifications service: the .p8 file and its key id; Push Notifications
    on the App ID) set on the box as `GHOST_APNS_KEY_FILE`, `GHOST_APNS_KEY_ID`, `GHOST_APNS_TEAM_ID=F6ZAL7ANAD`.
    Without the key the relay keeps tokens and sends nothing.
  - Checked: relay tests (a look counts without handing over, a look leaves the app's own connection be, a token
    kept, forgotten and rate-limited, the JWT checked with the key's public half, a real openssl-made .p8 read), app
    tests against a local hub (`push_wake_test.dart`), Android's look against a written-out hub and a real local
    relay (`HubPeekTest`), and the iPhone Simulator asking and getting an 80-byte token from Apple. Not yet seen: a
    real notification arriving (needs the key and the deploy).
- **Friends by username on Android: iPhones and Android phones text each other** (not released; Matt, 2026-11-15:
  "Yes, Android next").
  - Android's store of texts has no room for someone with no number, so a friend by username's conversation is kept
    in Dart (`lib/standalone/chats.dart`, `UsernameChats`, the same store the iPhone uses) and `OverlayCalls`
    (`lib/standalone/overlay.dart`) stands in front of the phone's channel: what is about an `@username`, or a
    conversation or row it keeps (ids from 2^40), is answered there; the list, contacts search and encryption states
    are the phone's with these added; everything else goes to the phone. `Sms.remote` stays false behind it
    (`PhoneSide`).
  - android Buddies.peers gives a friend who said yes the address `@username`, so `Friends` carries their words.
    A message from them is notified by `Notifier.chat` (Android's own notifications see only its store). No phone
    call button for them, and no wake text (they have no number).
  - Checked live, Android emulator and iPhone Simulator over the relay: a request each way, a message each way,
    delivered, shown in the open conversation and in the list beside texts.
  - Not yet: a paired computer does not see these conversations (it asks the phone's Android side); a message the
    relay passes to a connection that has just died is lost, as for any friend (nothing is sent again without an
    answer); a closed or backgrounded app hears them only when it connects again.
- **Friends by username on Contacts, and friend requests** (0.7.49; Matt, 2026-11-16: "We need a way
  to add friends on the network by username on the contacts page and see friend requests"). At the top of Contacts
  on the phone (`UsernameFriends`, lib/ui/username_friends.dart): a field to ask someone by @username, each request
  with Decline and Accept on it, friends by username, and the requests you sent (a press takes one back); without a
  username of your own, a row to choose one. The dock's Contacts ring counts the requests waiting. The relay is now
  kept for friends by username from the moment you have a username (lib/main.dart), not only once you have a friend,
  so a first request reaches you. Not yet: a chat with a friend by username on Android. Tests: buddies_test's
  "on Contacts" group; screens_test's `15-contacts-friends` picture.
- **Uplink on iPhone, without SMS** (not released; Matt, 2026-11-15: "port the app to work on iOS as well,
  investigate if we can within apples rules make a bridge for messaging through RCS like we're doing with mautrix on
  android and if not we'll want to roll a version of the app that works without sms"; "it's unlikely the user will
  ever have two phones").
  - **What Apple allows**: no app may read or send texts on an iPhone, except in the EU, where iOS 26's
    TelephonyMessagingKit lets the person's chosen default messaging app do so (with an entitlement Apple grants).
    The Google Messages bridge (mautrix-gmessages, as Beeper uses it) works only by pairing with Google Messages on
    an Android phone. So an iPhone of its own has no texts: friends by username, groups and calls over the relay.
  - **The iPhone app** (`lib/standalone`): `StandaloneCalls` answers the phone's calls by the same names from a store
    of its own (Application Support, `standalone.json`), so the phone's screens and start-up run unchanged
    (`Sms.standalone`). Its identity is a P-256 key made on the iPhone (Keychain in a release build), the same
    arithmetic as the phone's (`NetKeys`), so an iPhone and an Android phone seal to each other. Each friend by
    username is a conversation addressed `@username`, carried by `Friends` as a phone-number friend's is.
  - **First screen** (`StandaloneWelcome`): a username, claimed on the relay's directory, and a name for friends.
    No pairing step. An iPhone already paired with an Android phone as a computer stays its companion.
  - **`Sms.remote` split**: `Sms.paired` (asks a paired phone: computers, a paired iPhone) and `Sms.computer`
    (a window's sizes) beside it; `remote` still means no texts here.
  - **Native half** (`ios/Runner`): DeskChannels, DeskSound, DeskVideo and VoiceFx from the Mac, for UIKit (Keychain,
    Bonjour, the photo picker, the audio session, iOS's video player, voicefx in WebRTC's capture hook).
  - Checked in two iOS Simulators against the live relay: usernames claimed, a friend request sent and accepted
    (sealed), a message sent, delivered and shown unread on the other. Not yet: groups and pictures from an iPhone, a
    friend by username on Android (Android has no username chats yet), push notifications, TestFlight.
- **The walkthrough, as Ghost Keyboard's and Ghost.md's** (0.7.26; Matt, 2026-11-15: "Look at how we do onboarding
  on Ghost KBD and Ghost Markdown with the optional voice guide through the elevenlabs key and the vibrant colors and
  iconography for each step, mimick this on the setup of Ghost Messaging"). `lib/onboarding`: each page a band of
  vivid colour with its sign and four drifting glass tiles (band.dart, Ghost.md's `HueBand` by way of Uplink
  Keyboard), a title, its words, and its step; dots and the Next button take the page's colour.
  - **Six pages, Uplink as one messenger** (0.7.27; Matt, 2026-11-15: "Rework the onboarding to be a bit
    shorter and have it focus on the fact that ghost is an all in one messenger look at branding from things like
    discord telegram etc and find our own voice amoung those"): Everyone, in one place · Start with your texts ·
    Texts and chats, side by side · Drop in, out loud · On every screen · You're in (a look, then "Say hi"). The
    voice: where Discord is a loud hangout, Telegram fast and powerful, Signal principled and WhatsApp plain, Uplink
    is calm and sure of itself, in short sentences with a little wit; "all your people, one quiet app". Contacts and
    notifications are asked for as the app opens, as before the walkthrough.
  - **Start with your texts** is the old setup screen as a step (`TextsStep`, lib/ui/setup.dart): the default SMS
    app, or beside Google Messages, and RCS first where it is coming from another app. Next waits there, and Skip
    appears, only once Uplink can send texts.
  - **The voice** is ElevenLabs' (Jessica, Eleven v4), made once at build time with the key in ~/.elevenlabs-key by
    `tool/onboarding_voice.py` from narration.dart, kept as assets/onboarding/*.mp3 (420 KB, 52 seconds); only a
    page whose words changed is spoken again. Played on the phone by GuideVoice.kt; Voice on and off at the top, kept.
  - Shown on first launch until finished; Settings › About › Watch the walkthrough again. Tests: onboarding_test
    (the voice per page, Skip, words matching their voice), screens_test's `0-guide-*` pictures.
- **Calls: 4K, Music mode, volume to 200%, RNNoise and DeepFilterNet** (0.7.25; Matt, 2026-11-15:
  "can we support 4k? and flac audio? also build in like krisp noise supression or other fancy noise suppression
  tools, add a volume slider for input and output volume with overboosting", then "RNNoise + DeepFilterNet").
  - Settings › Voice and video (`lib/ui/voice_pane.dart`, `VoiceSettings`): microphone and output volume, 0 to 200%;
    noise suppression Off, Standard (WebRTC's), RNNoise, or DeepFilterNet (computers); Music mode; 4K among the
    video choices.
  - **4K**: the whole picture at up to 25 Mb/s to one other; to more, each copy the size 1080p would send
    (`VoiceSettings.sendTo`). It needs a camera that films 4K.
  - **FLAC** is not something WebRTC carries. **Music mode** sends the microphone as it is instead: no echo
    cancellation, noise suppression, gain control or high-pass filter, 510 kb/s stereo at a constant rate.
  - **Noise and the microphone's boost** are `native/voicefx`, one C library in flutter_webrtc's capture hook on
    every platform (its README has the table): RNNoise 0.2 everywhere, DeepFilterNet 3 on the Mac and Windows
    (`native/voicefx/deepfilter`, a Rust crate with the model built in). On this Mac DeepFilterNet takes steady noise
    down 43 dB at 3% of one core, RNNoise 79 dB at under 1%. Where a choice cannot run, WebRTC's own stands in.
  - **Output volume** multiplies each person's own volume (`RtcMedia._apply`).
  - Volume and noise suppression change in a call at once (`Voice.settingsChanged`); the rest from the next call.
  - Not yet heard in a real call on a phone or a computer: the hooks are built and the engine is tested on its own.
- **The active call is a banner again, just above the dock; the call controls are the dock's size** (0.7.25; Matt, 2026-11-15: "switch the active call to be a banner again in the sidebar just above the navigation
  bar"; "the call controls are also too large they should match the size of the sidebar control dock").
  `CallBanner`; `CallDock` uses the dock's ring size, frosted pill and gap, at 0.8 on a computer as the dock is.
- **"Tell friends I'm here" works from a computer** (0.7.24; Matt, 2026-11-15: "tell friends i'm here
  toggle isn't working on mac and windows only on mobile"). It was turned off on a computer; now it is the phone's
  setting changed through the phone (`Me.setListed` asks `Me.forComputer` "listed", and "state" says it), moving
  at once and going back, with the phone's reason, if the phone refuses or cannot be reached. The phone needs 0.7.24
  too.
- **Uplink for Windows updates itself** (0.7.24; Matt, 2026-11-15: "also we need an auto
  updated for windows"). The Mac's updater (`lib/desktop/updates.dart`) with Windows' own half,
  `WindowsUpdateHost`, in Dart alone: it reads `ghost-sms.com/windows.json` as the app opens and every six hours,
  brings the installer down, holds it to the size and SHA-256 given there, and Restart to update runs it with
  `/VERYSILENT` and quits; installer.iss reopens the app after a silent install. Only a copy in
  `%LOCALAPPDATA%\Programs\Ghost Messaging` built with a build number (`--dart-define=GHOST_BUILD`, set by
  messaging-windows.yml) looks. The installer is unsigned, so it is believed for coming over HTTPS from ghost-sms.com
  and matching its description, not for a signature. Copies of 0.7.23 and before have no updater: 0.7.24 is installed
  by hand once.
- **Voice settings, and device pills on the mic and deafen buttons** (0.7.24; Matt, 2026-11-15:
  "update the UI on phone and desktop to be able to have voice settings to change all kinds of things like bitrates
  and sound input devices etc etc, on the microphone icon and the deafen icon make them pill shaped with a little
  chevron facing up that opens a popover to select input and output devices respectively"). Settings › Voice and
  video (`lib/ui/voice_pane.dart`, `VoiceSettings` in `lib/voice/voice_settings.dart`): microphone and speaker,
  audio bitrate (510, 256, 128, 64, 32 kb/s), stereo, echo cancellation, noise suppression, automatic gain, and the
  largest video sent (1080p, 720p, 480p). In a call the mute and deafen buttons are pills with an upward chevron
  (`DevicePill`); the chevron opens a menu above it of input or output devices and "Voice settings…". A new input
  replaces the track in every connection at once (`RtcMedia.setInput`). Suggested replies have a gap below them
  over the composer (Matt: "there needs to be a gap below the suggested responses").
- **The pill shrinks as Ghost.md's dock does; your own ripples; larger faces on a computer** (0.7.23;
  Matt, 2026-11-15: "Make the dock slightly larger when scrolled to the top of the page and make it get smaller when
  we scroll down just like ghost markdown does match the sizes"; "on desktop it doesn't seem like when i'm talking i
  see the wobbles coming from my voice chat, also make the voice chat avatars a little larger on desktop"). The pill
  is its whole size at the list's top and 0.8 once the person scrolls down, whole again only back at the top, in the
  kit's fast and normal durations, at once under reduced motion; on a computer it rests at 0.8 (Ghost.md's
  `DockShrink`, the same `app-ring` rings). Your own level is read from a connection holding only your microphone, so
  your face ripples alone in a call too, from the media source's level or, where only that is kept, its energy over
  time. A call's faces are 52 (the floating one 64) on a computer, 40 and 56 on a phone.
- **Usernames, friends by username, and voice and video channels** (0.7.20; relay deployed 2026-11-15 01:51 UTC;
  deployed; Matt, 2026-11-14: "work on the friend system so we can create a profile and username under "me" ...
  always open voice channels that you can jump in and out at any time and you can see who's connected and also
  toggle video on and off, also allow for group chat video and voice calls ... with the option to call the group ...
  please make sure we stream at lossless quality").
  - **Profile** (Settings › Me › Profile, `lib/ui/profile.dart`): a username claimed on the relay's directory
    (`claim`/`whois`/`release` in relay/handles.dart, kept as hashes with the install's key), and a name and a line
    that go to friends only.
  - **Friends by username** (`lib/friends/buddies.dart`, android `Buddies.kt`): a request goes in the clear as a
    greeting carrying the asker's key, checked against the name the hub says sent it; yes, no, end and profile
    changes go sealed. The phone makes each pair's sealing key, so the routes reach them like anyone encrypted.
  - **Voice channels** (`lib/voice`, `lib/ui/voice_screen.dart`, a Voice ring in the pill): every group has one, and
    you can make your own and share it with friends. Who is in each shows without joining (the hub's new `look`).
    Hop in and out any time; mute, deafen, video on and off. WebRTC (`flutter_webrtc` 1.6.3), each to each, signalling
    sealed with the channel's key through the hub's rooms. Opus at 510 kb/s stereo 48 kHz with no DTX, noise
    suppression and gain control off; video up to 1080p and 12 Mb/s, holding resolution.
  - **Call the group** (a group's conversation header): rings every member; their app shows the call with Join.
  - **Sorting by what they last sent**: a conversation from an unknown number is sorted by its newest incoming words
    (android Store `heard`), so a pitch you answered is still a pitch ("Health insurance sales people are not getting
    caught by the sales filter"); Sales also takes insulation, gutter service, HVAC and "free ... quote".
  - Not yet: a TURN server (calls between two phones on strict carrier networks may not connect with STUN alone),
    ringing a closed app, voice on the Mac beyond channels made there, messages between username friends.
- **Cleaner, two more kinds, and a calmer frame** (0.7.19; Matt, 2026-11-14).
  - **Cleaner** (`cleaner.dart`, on): "add a "Cleaner" plugin that allows us to bulk delete messages by category and
    shows deletion progress in real time". The brush in the list's header opens a sheet of the list's groups (Codes,
    Spam, each kind, Personal & other) with their counts; nothing is ticked to begin with. Delete asks again, then
    deletes one conversation at a time with a moving bar, "Deleting 3 of 10", and a Stop that leaves the rest. The
    list's host can now `present` a page, `deleteThread` and `reload`; `ListPlace.groups` carries the groups.
  - **Each plugin's page has its switch at the top** ("Plugins should be able to be toggled on and off from the top
    of each plugin setting page"). Its row in Settings stays while it is off, saying Off, and its page then holds the
    switch alone.
  - **The list's toggle is words alone**, and a tab counts only its unread conversations, nothing where all are read
    ("remove the icons from messages and codes and the badge count for codes that are already read").
  - **Your day is not shipped** for now ("remove the plugin that gives you the digest for now"); `day.dart` stays.
  - **Notifications & receipts** (shown) and **Likely scams** (hidden), from a second sample of the phone ("there is
    still a lot of messages that are unsorted that are spam or confirmation based things that land in personal
    messages"): unsubscribed and opt-in confirmations, receipts, surveys, sign-in and security alerts, balances and
    documents; wrong-number openers, single strangers, job offers out of nowhere. Sales takes health plans, loans,
    PR, websites and brands' pushes; Debt takes debt relief. Of 283 unknown conversations, those left in Personal went
    from 113 to 25, nearly all people.
  - **The update card is at the top of the list**, above its title ("move the update banner on desktop and mobile to
    show at the top of the sidebar above where it says messages"), not over every page.
  - **Beside a pane the pill floats over the list**, the list is 320 to 380 wide, and **Mark all read is at the end
    of the title row** ("there is a reserved spot for the navbar instead of the nav floating over the left sidebar
    ... make the mark all read aligned to the right of the messages title row").
- **Personal & other in the filter** (0.7.18; Matt, 2026-11-14: "when only selecting political
  messages I still see personal messages"). The filter's menu has a row for every conversation no kind has
  (`filter_other`, `ListPlugins.othersShown`), so ticking one kind alone shows that kind alone; All ticks it too.
  Before, a conversation of no kind was always in Messages whatever was ticked. Food delivery (a kind), the
  filter's count in the accent colour and the Messages icon on the toggle came out in 0.7.17.
- **Six more plugins** (0.7.17; Matt, 2026-11-14: "let's add all of the additional ones to a plugins,
  some can be grouped into the same plugin I also want smart embeds added to expand spotify links, youtube, etc").
  Each has its switch in Settings › Plugins.
  - **Link previews** (`embeds.dart`, on): a card under a text with a link. YouTube, YouTube Music, Spotify,
    SoundCloud, Vimeo, TikTok, X and Reddit through their oEmbed addresses; Apple Music and, if "Other sites" is
    on, any page through its Open Graph tags. Logos from Simple Icons (`embed_marks.g.dart`).
  - **Quick actions** (`actions.dart`, on): chips under a received text for a time ("Today 7 PM" → a calendar
    event), an address (→ the map), a tracking number and a phone number.
  - **Replies** (`replies.dart`, on): suggested replies above the composer when the last text asks something, a
    "Needs a reply" section, and Remind me (in an hour, tonight, tomorrow) in a message's menu and for a promise
    you made ("I'll call you later"); android `Reminders.kt`.
  - **Your day** (`day.dart`, not shipped since 0.7.19): a card at the top of the list: greeting, date, and what needs a reply, deliveries,
    reminders and appointments; × puts it away until something changes.
  - **Quiet hours** (`quiet.dart`, off): sales, political and reminder texts arrive silently; optionally everything
    from 10 PM to 7 AM, contacts' urgent words still sounding (android `Notifier.quietNow`).
  - **Unknown numbers** (`strangers.dart`, on): above the composer of a conversation with a number not in
    contacts, a guess (likely spam, a business, a person) with Save, Block and Not now.
- **Summaries of unread conversations** (0.7.16; `lib/summaries.dart`, android `Summaries.kt`; Matt, 2026-11-14:
  "Use a local AI to summarize unread message conversations like apple does"). Several unread texts in a row (since
  you last wrote), or one long one, are summed up in a line in the list, marked with a sparkle, in place of the last
  words; reading the conversation puts them back. Made on the phone by Android's own model (Gemini Nano, kept by
  AICore) through ML Kit's GenAI Summarization API (`com.google.mlkit:genai-summarization` 1.0.0-beta1, conversation
  in, one bullet out, English); nothing leaves the phone. Where the model can be had and is not here, AICore is asked
  for it; a phone without it, or a computer, shows the texts as before. A summary is made once for a conversation's
  newest text (kept as `summary_<thread>`). Settings › Messages › Summaries turns it off and says where the model
  stands.
- **Kinds of text and the list's filter** (0.7.16; `lib/plugins/kinds.dart`, `FilterButton` in
  `lib/plugins/ui.dart`; Matt, 2026-11-14: "I'd like to have tabs for messages with a intelligent spam filter, debt
  collectors, political messages, payment reminders, tracking information, etc ... I'm thinking a filter dropdown
  where showing spam, political messages, and debt collectors are filtered out by default", and "also add in
  blocking of door to door sales and other sales messages like tree trimming, gutter cleaning, buying the house,
  etc"). Texts from numbers that are not contacts are sorted on the phone into kinds: Debt collectors, Political,
  Sales & solicitors and Spam (hidden from Messages as the app ships), Payment reminders, Deliveries & tracking and
  Appointments (shown). A kind is a filter, not a tab (`ListSection.filter`, `hidden`): a round funnel button
  beside Mark all read, wearing how many it hides, opens a small menu to tick each kind shown or hidden (kept as
  `filter_<id>`; All at the top ticks every kind), each with its icon; "N hidden · Show" at the list's foot shows what
  is hidden.
  Each kind is a few patterns, said in Settings › Kinds of text: one strong sign or two weaker ones. Contacts and
  your own words are never sorted; a shown kind leaves a text that looks like spam to Spam, so a fake delivery fee
  is not shown as a delivery. "Not political" (and the like) on a conversation puts it back in Messages for good.
  The Spam filter is on from the start now, its section one of the kinds rather than a tab.
- **The bubble colour is the app's accent** (0.7.15; `lib/accent.dart`; Matt, 2026-11-14: "make the bubble
  color the accent color for the app so the send button, segmented toggles, etc all get the same color as the
  bubbles if set globally and only settings inside a chat soley change the bubble color"). Two app tokens,
  `--app-accent` and `--app-on-accent` (the page's ink and paper by default, in assets/css/app.css), are worn by
  Send (a filled `IconTap`), a toggle's chosen tab (`--glacier-segment-thumb`), a switch that is on and the kit's
  solid accent (`--glacier-accent-solid`), and the page shown in the navigation pill. `AccentSheets` keeps the
  stylesheets as read and parses them again with a rule setting the two tokens to the bubble colour chosen
  everywhere, per theme; a colour that would not be seen on a theme's page (white, silver on the light page) leaves
  that page's accent the ink. A conversation's own colour (`bubble_<thread>`) is its bubbles' alone.
- **"Tell friends I'm here" turns itself on** (0.7.16; `lib/me/me.dart`; Matt, 2026-11-14: "once an account is
  linked or the phone number verified, automatically tick tell friends I'm here"): when an account is newly linked
  or the number verified, unless the person switched it off themselves (`me_listed_chosen`).
- **One Settings, on the phone and the Mac** (0.7.10; `lib/ui/settings.dart`, `lib/ui/shell.dart`,
  `lib/desktop/ui/desk_settings.dart`; Matt, 2026-11-14: "update the desktop app to have a full features settings
  page like the ghost markdown app with the plugins and all being able to make their own setting sections instead
  of the one small settings panel we have now", "desktop and mobile should also share the same settings pages",
  "when the settings is open on desktop replace the normal sidebar so it's only a two pane layout not a three
  pane"). The Mac's one small panel is gone: a computer has the phone's Settings and its pages.
  - **Where it opens.** Settings' list of sections (`SettingsScreen`) takes the list's place in the frame, and the
    page of the section chosen (`SettingsSectionScreen`) is the pane's. In a wide window (the Mac, a folding phone
    opened out) that is two panes: sections where the conversations were, with the bar still at their foot, and the
    chosen section's page beside them, the first one open from the start and its row marked. On a phone the list
    is a page over the conversations with its own way back and no bar, and a section's page slides over it, as
    before. The Messages ring, or anything that opens a conversation, a new chat or the contacts, puts Settings
    away. The pages of Settings that are open share one `SettingsModel` (`SettingsModel.take` / `give`).
  - **Which sections.** A section says which kind of device it is for (`SettingsSection.where`: everywhere, the
    phone, a computer) and may say when it is there at all (`when`). Receipts, Notifications, Your number, Android,
    Ghost Keyboard, Computers, Network, Updates, Developer and About are the phone's; a computer leaves the key and
    finding people (Encryption) to the phone and says so.
  - **Sections from outside** (`SettingsSources.add(source, first:, watch:)`): whatever has something to set hands
    Settings its sections, before or after the app's own, and Settings is drawn again when what they are read from
    changes. The Mac's frame hands over its four while a phone is paired (`DeskSettings`): **Your phone** (the
    pairing, how the two connect, the phone's address by hand, unpairing), **Kept on this Mac** (how many
    conversations and how much space, and clearing them), **Updates** (this version, look for one, restart to
    update) and **About**.
  - **A plugin's own section** (`GhostPlugin.settingsPage`, a `PluginSettingsPage`: its colour, a line of
    introduction, a summary for its row). A plugin that asks for one has a row under Plugins while it is on, opening
    a page of its own settings (`PluginSetting`s, then what it puts in `Slots.settings`); Settings › Plugins keeps
    its switch and leaves its settings there. One that does not ask keeps its card on Settings › Plugins. Codes and
    Spam filter each have one.
- **Plugins** (0.7.4; `lib/plugins/`; Matt, 2026-11-14: "prime the whole app to have plugin support for
  placing UI elements and doing things like filtering out spam messages separating OTPs into their own section and
  more"). A plugin is a name, a line saying what it does and a switch in Settings › Plugins, kept with the person's
  other choices (`plugin_<id>`). Switched off it adds nothing and is never asked. Switched on it adds through four
  kinds of extension point (`plugin.dart` is the contract, `registry.dart` is what the screens ask):
  - **Classifiers** say which tags a conversation or a message deserves (`code`, `spam`) from who sent it, what it
    says and whether the sender is a contact. The list has each conversation classified once and keeps the answer
    until its last words change (`tag_store.dart`): the first 64 handed over, which is the first screen, at once;
    after those for no longer than two milliseconds at a time, the rest between frames. So the list opens as fast
    with thousands of conversations as it does with no plugin.
  - **Sections** of the list: a chip under the search field, beside "Messages", for each section that has
    conversations in it, and a list of its own when the chip is chosen, the newest first. A section takes the
    conversations it wants out of the main list and says how its rows look in words the list draws: a value drawn
    large, a quiet line, a button at the row's end, a word to press, what a tap does. A search from the main list
    looks through the sections too. A conversation can be filed by hand, in a section or in the main list, and
    stays there whatever the classifiers say of it afterwards (`plugins_filed`).
  - **Slots** are named places on the screens for a plugin's buttons, menu lines or widgets (`Slots`). Drawn now:
    the list's header, between the search field and the list, a conversation's long-press menu in the list, and a
    plugin's own card on Settings › Plugins, and in a conversation (0.7.17): its header, a message's menu, under a
    message (`Slots.underMessage`) and above the composer (`Slots.aboveComposer`), through `ConversationPlugins`
    and `PluginThread` (which lets a plugin write into the composer).
  - **Rules for a message that has just come**: mute the conversation, mark it as read, file it in a section. They
    are decided in Dart, by the list, for each unread conversation as it is first seen: while the app is open, and
    catching up the next time it is opened. Android's side has posted the notification by then (`Messaging.kt`
    calls `Notifier.incoming` as the text is stored), so the text that lands a conversation in a rule still
    notifies. For a rule to hold while the app is closed the receiver would have to decide before it notifies:
    the classifier it needs written in Kotlin (the code finder already is, `Notifier.otp`) or run in a Dart
    isolate the receiver starts, reading the same choices (they are in the `ui` preferences, under `plugin…`).

  The plugins the app ships with are compiled in (`shippedPlugins` in `registry.dart`): Codes and the Spam filter, below. A screen asks the
  registry what there is for a place and draws it; a plugin is handed facts and a host to ask things of (say
  something, copy, open a conversation, mark it read, file it), never a screen. One that throws is left out and
  said in Settings › Developer's log. All of the contract but the widget slots is data in and data out
  (`MessageFacts.toJson` is what a plugin is shown), so a plugin from outside the app could meet it. What that
  would still need: something to run it (an interpreter for a script; a package would have to be built in, since a
  release build cannot load Dart that was not compiled with it), a way to install and list one, a time limit on a
  classifier, a say for the person in what a plugin that reads their messages may ask of the host (none of the
  host's verbs reaches the network, and that is the whole of what a plugin can do), and a way to describe widgets
  in words for the widget slots. Tests: `test/plugins_test.dart` (the contract, the registry, the tags; 5,000
  conversations are handed over in about 4 ms and sorted into sections in about 3) and
  `test/plugins_list_test.dart` (the list and Settings › Plugins, with a plugin made up for the tests).
- **How large a video came** (0.7.10; `lib/ui/video.dart`; Matt, 2026-11-14: "the videos sent from iphone are
  extremely low quality", and, asked whether the app should say so, "Yes, add it"). Under a video in a conversation
  is its own size and its file's ("320 × 240 · 913 KB"), and, where it came from someone else under 480 pixels the
  short way, "Shrunk by the sender's phone to send as a picture message." The app does nothing to a video: it is
  fetched by Android's own picture-message service with the carrier's settings, kept as it came and played from
  there (no code here re-encodes one). A phone that sends a video as a picture message shrinks it to what its
  carrier takes, about a megabyte, and what was taken out cannot be put back by the phone it reaches. The phone
  reads the size from the video itself (`Video.preview`: `videoWidth`, `videoHeight`, `bytes`), the Mac from the
  copy it fetched (`DeskVideo.preview`).
- **Who a code is from** (0.7.9; `lib/plugins/companies.dart`; Matt, 2026-11-14: "have the codes section try
  to parse the company that's sending the code and show their company logo as the code profile picture like
  coinbase discover etc"). A code comes from a short number that says nothing; the company is in its words. A row
  in Codes is called by it, and wears its face: for one of about 120 companies the app knows by name (or by another
  it goes by, "BofA", "Amex", or by its web address in the text), a disc of the company's colour with its mark on
  it; for any other, the name its text gives itself ("Acme: your code is…", "Your Acme verification code is…") and
  that name's letters; for a text that names nobody, its number as before. All of it is read on the phone from the
  text alone, and nothing is looked up for a name out of a text. **The marks** are built into the app from an open
  pack of brand icons (Matt, asked where logos should come from: "download in the app look for brand icon packs
  that might exist"): Simple Icons, CC0 1.0, each one path, made into `lib/plugins/company_marks.g.dart` by
  `tool/company_marks.py` (its head says how to fetch the pack and run it). 86 companies have one. The 36 the pack
  does not have (most banks and shops) get their letter on their colour. 14 of the 86 the pack has since taken out
  at their owners' wish and still carries for old uses (Amazon, Microsoft, LinkedIn, Walmart, Slack, Yahoo,
  Nintendo, Hulu, Grubhub, Adobe, Salesforce, OpenAI, Twilio, DocuSign): they were first left as letters, and are
  drawn as the pack last had them since Matt, asked, said "Use older logos" (`OLDER` in the tool). The marks are
  trademarks of their owners, drawn only to say who a text is from. A switch in
  the plugin's settings, "Show who a code is from". Tests: `test/plugin_companies_test.dart`. Pictures:
  `test/shots/12-plugins-codes-*`, and every face in `12-plugins-company-faces-*`. Found on the way and not
  changed: "G-482913 is your Google verification code" is not taken for a code at all (the "-" before its digits),
  by `signInCode` and `Notifier.otp` alike.
- **Codes** (0.7.4; `lib/plugins/codes.dart`; Matt, 2026-11-14: "separating OTPs into their own section").
  The first plugin, on until it is switched off in Settings › Plugins. A conversation whose newest text is a sign-in
  code, from one number that is not in the phone's contacts, leaves the main list for a Codes section: a chip under
  the search field that counts them, and in it the newest first, each code drawn large over the words it came in.
  A tap on the row, or the button at its end, copies the code and marks the conversation as read (its own setting,
  "Mark as read when copied"). Its long press opens the conversation, copies, or keeps it in Messages, which
  sticks. A contact's "the door code is 4417" stays in the main list, where its long press has "Copy 4417" and
  "Move to Codes". What reads as a code is what the notification's Copy button says is one: `signInCode` is
  `Notifier.otp` written again in Dart, and the two are held to the same examples (`test/code_vectors.json`, read
  by `test/plugin_codes_test.dart` and by `CodesTest.kt`), so they cannot drift apart. In both, the word that
  speaks of a code is now a word of its own: "pin" is in "shipping", "shopping" and "opinion", so "Your order
  482913 is shipping today" was taken for a code, which a Copy button could bear and a section cannot. The list knows a
  conversation by its last words: it is in Codes while its newest text is a code and back in the main list once a
  later text is not, and since the list does not know whose the last words are, a code the person texts to a
  number themselves is sorted too. The plugin also has "Copy 482913" for a message's menu inside a conversation,
  which waits for that slot to be drawn. Pictures: `test/shots/12-plugins-*`.
- **Groups of friends** (0.7.6; [docs/groups.md](groups.md); Matt, 2026-11-14: "expand on the ability
  to create, name and manage groups like telegram"). New group, in the address book, makes one out of friends: a
  name every member sees, members, and admins, who rename it, add a friend, take someone out and make another
  admin; anyone can leave. What is written in it goes to each member over the internet by the app's routes, sealed,
  never as an MMS, and its conversation is its own, with lines for what happened to the group ("Ann added Dan").
  Members need not be friends of each other: the group gives each the others' keys. Words only for now, and written
  from the phone. Like friends, nothing of it is offered until a relay server answers.
- **A group's name** (0.7.5; Matt, 2026-11-14: "expand on the ability to create, name and manage groups like
  telegram"). A group conversation's settings have a Group name field; named, the group goes by it in the list, in
  its conversation and on a paired computer, and emptied it goes by its people's first names again. The name is the
  phone's own (`Store.threadName`, sixty letters at most): a group text has nowhere to carry one, so the others in
  the group do not see it. A computer sets it through the phone (`threadName` over the link). This is a group text's name; a group of
  friends (above) has one every member sees.
- **Me, and friends joining** (0.7.9; [docs/me.md](me.md); Matt, 2026-11-14: "Add a 'me' section to settings
  and allow linking popular social like telegram, discord, x, etc to be notified when one of your friends or
  followers joins ghost messaging"). Settings › Me links an account by proving it is yours: Discord, X and Telegram
  by signing in there, Bluesky, Mastodon and GitHub by a code in the public profile. Settings › Friends joining is a
  watch list of handles (typed or pasted; brought in from who you follow on Bluesky, Mastodon and GitHub, the three
  that publish it) and who of them is here, with the number of new ones on the Settings ring. Someone is told only
  of a person who linked that account AND switched on "Tell friends I'm here". The relay server's keeper of handles
  (`relay/lib/handles.dart`) holds hashes of handles, never a handle or a name, and is told nothing until an
  account is linked, a handle added or the page opened. Each network's sign-in is off until its app is registered
  and its values put on the box (docs/me.md says how); the three proved by code need nothing. Held by
  `relay/test/handles_test.dart` and `test/me_test.dart` (two installs through the real relay) with the networks
  stood in for. **On the server since 2026-11-14 18:04 UTC** (the relay put up again with the keeper of handles in
  it, and ghost-sms.com's block passing `/link/*` to it; Matt: "deploy both yes"), so the three proved by a code
  can be tried; Discord's, X's and Telegram's sign-ins are still off, their apps not registered. **Not run against
  a real network yet.**
- **Your number, verified by a text** (0.7.12; on the Mac, through the phone, 0.7.13; [docs/me.md](me.md); Matt, 2026-11-14: "I'd
  like to use a third party service that allows us to send the text code to a number to verify so it can't be
  spoofed"). Settings › Me › Number says Not verified and opens a page that has a code texted to the number; the
  page reads the code out of the text as it arrives and the row then says Verified. The code is made, sent and
  checked by a texting service (Twilio Verify, `relay/lib/texts.dart`), so a phone cannot simply claim a number.
  Only the install a code was sent for may try it; three codes an hour and six a day for an install and for a
  number, 200 texts a day in all, North American numbers only unless the server is told otherwise. A verified
  number is told to nobody, and nothing watches for one: today it is a mark on your own page. The relay keeps the
  number's hash, which unlike a handle's can be worked back, so the server is to be thought of as knowing it.
  **Off until** a Twilio account and Verify service exist, their three values are on the box, and the relay is put
  up again (docs/me.md says how; all Matt's to do or say). Held by `relay/test/handles_test.dart` (nine, the
  service stood in for), `test/me_test.dart` (through the real relay) and `test/number_screen_test.dart` (which
  text the page reads a code from). On the Mac the number is the phone's and is verified through the phone (Matt:
  "on desktop the phone number reads as unknown and is not proxying the verification process"; `DartAsk.kt`,
  `Me.followPhone`/`forComputer`; the phone's app must be open). **Verified against the real service on
  2026-11-14** (relay deployed with the values at 20:06 UTC; a code to Matt's number checked at 20:14).
- **Friends** (0.7.5; [docs/friends.md](friends.md); Matt, 2026-11-14: "Add a friend system that allows
  users to talk without using SMS or MMS but still validate accounts by telephone numbers for now. If both users
  chatting are on ghost messenger show an 'add friend' button"). Where both phones have the app the conversation
  offers Add friend; once each has said yes, words between the two go over the internet by the app's routes, sealed,
  and are kept in the same conversation with a globe beside them. A friend is someone keys were exchanged with by
  text, which is what proves the number: no account. With no relay server reached they go as the encrypted texts
  they would have been; a friend whose app is closed is sent one silent data text and their phone says a message
  is waiting. Nothing of it is offered until a relay server answers; ours does, at wss://ghost-sms.com/hub, since
  2026-11-14.
- **Spam filter** (0.7.4; `lib/plugins/spam.dart`; Matt, 2026-11-14: "filtering out spam messages"). The
  second plugin, off until it is switched on in Settings › Plugins: a filter that takes messages out of the list is
  chosen, not given. On, a conversation whose newest text looks like spam, with nobody in it a contact, leaves the
  main list for a Spam section beside Codes. Its row says which signs the text showed ("Looks like spam: a link,
  prize wording") and has "Not spam", which puts it back in the main list for good, whatever comes in it later. A
  conversation the rules missed is moved there by hand from its long press ("Move to Spam"), unless it is a
  contact's. The rules are six signs, each a line in the plugin's card in Settings: a link, sent from an email
  address, prize wording, pressure to act, a money offer, a delivery problem. A text is spam when it shows two of
  them, or three where it also holds a sign-in code (which often comes with a link and "if this wasn't you"); a
  contact's text is never looked at. They are a list of plain values (`spamRules`: a pattern for the words, or for
  the address a text came from), so another list can stand in for them (`SpamPlugin(rules: …)`). All of it is
  decided on the phone: nothing is sent anywhere, deleted or blocked. "Mute conversations in Spam" (on) mutes a
  conversation in Spam as its text is seen, so what comes in it next arrives without a notification; "Not spam", or
  switching the filter off, takes that mute off again, and a mute the person made is left alone. The text that
  first puts a conversation in Spam has already notified (Plugins, above, says what Android's side would have to
  do). A text that is both a sign-in code and spam is in Codes, which is asked first. Tests:
  `test/plugin_spam_test.dart`. Pictures: `test/shots/12-plugins-spam-*`, `12-plugins-settings-spam-*`.
- **On a Mac** (built 2026-11-13, not released; [docs/desktop.md](desktop.md); Matt: "a companion desktop app
  that can proxy messages encrypted from my phone to my desktop and then send back to the phone to send again", and
  "I'd like to support both a relay server and local networking, it should attempt to use local networking by
  default and show the option for both in the setup wizard"). Uplink for the Mac shows the phone's
  conversations beside the one open, shows a new text as it arrives, and sends what is typed there through the
  phone, which stays the only thing that texts. The two are paired by a QR code the Mac shows: the phone's own
  camera opens it in the app, which asks first ("Pair with Matt's MacBook Pro?"), or Settings › Computers › Pair a
  computer scans it or takes it pasted; both then show six digits to compare. Everything
  between them is sealed with a key made in the pairing (the phone-to-phone encryption's construction, with a key
  for each connection and a counter on every frame, so nothing can be replayed). They reach each other on the local
  network (the phone announces itself, the Mac finds it) or through a relay that passes the sealed frames and keeps
  none: both wizards offer local network then relay (the default), local only, or relay only. Settings › Computers
  lists the paired computers, how each is connected, and Unpair; the Mac unpairs too. While a computer is paired the
  phone shows a quiet permanent notification, which is what lets Android keep it reachable. What is typed on the Mac
  while the phone cannot be reached waits there, "Waiting for your phone". The Mac keeps what it has read (the
  list and each conversation's messages) sealed on its disk with a key made from the pairing's, answers the
  screens from that at once, and fetches only what is new from the phone behind them (0.7.10; docs/desktop.md,
  "What the Mac keeps"; Matt, 2026-11-14: "cache messages on the desktop app so that we don't need to fetch them
  all from the phone every time, just fetching updates in the background"). A
  computer can read, send text, mark read, pin, mute and archive; it cannot delete, block, change encryption or
  send pictures. The relay is on our server since 2026-11-14 (`wss://ghost-sms.com/relay`).
  - **A text that waited stays in the conversation as it is sent** (0.12.70, 2026-11-29; found making a test steady that failed
    now and then on a busy machine). What was typed while the phone was away is sent as it comes back
    (`LinkCalls._flush`, `lib/desktop/remote.dart`). The phone's answer took the text out of those waiting, and the
    conversation was then read from what the computer keeps, which has not got it until the phone has been read again:
    for that moment (a round trip to the phone, longer for a long conversation or through the relay) the text was gone
    from the screen, then back as sent. Now the conversation's next reading waits for the phone, as it does after a
    picture, a sticker or a voice message is sent (`_went`), so the waiting text stays drawn until the phone's own
    copy takes its place. Tests: desk_link_test (the phone slow to hand the conversation over once it is back,
    `FakePhone.slow`; and the Mac's goodbye to the relay is waited for, where the test looked for it at once).
- **Settings** (0.4.0; Matt, 2026-11-13: "make the settings page more like ghost kbd where it's nested sections and
  expand on the settings available"): a home of sections in groups with a search over every setting, each opening its
  own page, as Ghost Keyboard's does (`lib/ui/settings.dart` is the frame, `lib/ui/settings_panes.dart` the pages).
  Appearance (theme, your bubbles, text size), Chat background, Emoji (the sets, large emoji), Effects; Messages
  (Enter sends, attach reactions to messages), Receipts (delivery reports, read receipts, the ticks explained),
  Notifications (Android's permission, message previews, the copy-code button, sound and vibration); Encryption (what
  it is, the people, this phone's key, a new key), Blocked numbers (tap to unblock), Archived; Your number, Android
  (default SMS app, contacts, phone number), Ghost Keyboard (0.5.0); Updates, About. Settings › Updates says "ghost-sms.com isn't serving
  updates yet" where the site has no certificate, no such name, nothing answering or no release, and "This phone is
  offline" where that is why, in place of Java's own error.

Not yet: RCS and iMessage (no API exists for apps other than Google's and Apple's own, so no typing indicators and
no read receipts for plain texts), sending video or audio, scheduled messages, search inside messages, dual-SIM
choice (the phone's default SMS SIM is used), and a backup.

## How it is built

| Part | Where | What |
| --- | --- | --- |
| The screens | `lib/` | Flutter, drawn with Glacier (`packages/glacier`, copied from Ghost Keyboard's copy of Ghost.md's kit: `packages/glacier/VENDORED.md`), Ghost.md's stylesheets (`assets/css`), Ghost Keyboard's settings kit (`lib/kit`) and Lucide icons drawn as Ghost.md draws them (`lib/art`). |
| The bridge | `lib/sms.dart` and `MainActivity.kt` | `ghost_messaging/sms` (calls) and `ghost_messaging/events` (a conversation changed; a notification asked for one). |
| The messages | `Store.kt` | Android's SMS/MMS provider: conversations, messages, parts, contacts, and writing what arrives or is sent. |
| Sending and receiving | `Messaging.kt` | `SmsManager` for SMS and MMS, and the receivers Android requires of a default SMS app (`SMS_DELIVER`, `WAP_PUSH_DELIVER`). |
| MMS bytes | `Pdu.kt` | The MMS wire format, reading m-notification-ind and m-retrieve-conf and writing m-send-req and m-notifyresp-ind. Android does the radio and the carrier's HTTP but leaves the bytes to the app. Tests: `android/app/src/test/.../PduTest.kt`. |
| Notifications | `Notifier.kt` | Notifications with Reply and Mark as read, the "respond via message" service, and the file provider Android's MMS service reads and writes through. |
| Paired computers, on the phone | `Desk.kt`, `DeskService.kt`, `DeskSession.kt`, `DeskCrypto.kt`, `WsClient.kt`, `ScanActivity.kt` | Who is paired and each one's key (under an Android Keystore key), the foreground service that listens on the local network (NSD) and dials the relay, one connection as the phone answers it, the sealing, a WebSocket client written out, and the QR scanner (Camera2 and ZXing). Tests: `DeskCryptoTest`, `DeskSessionTest`, `WsClientTest`, `ScanTest`. |
| The Mac app | `macos/`, `lib/desktop/` | The same Flutter project with a macOS runner: `lib/main.dart` goes to `lib/desktop/main.dart` on a computer. `link/` is the sealing (pointycastle), a connection, the relay's socket and `PhoneLink` (pairing, local first, the relay when it fails); `remote.dart` answers the phone's screens' calls from the phone; `ui/` is the wizard, the two panes and Settings; `macos/Runner/DeskChannels.swift` is Bonjour, the Keychain and the Mac's name. |
| Plugins | `lib/plugins/` | The contract (`plugin.dart`), the registry and the plugins the app ships with (`registry.dart`), the conversations' tags (`tag_store.dart`), what the list of conversations keeps of them (`list.dart`), what a conversation would ask (`conversation.dart`), what is drawn of them (`ui.dart`), their settings for the Marketplace's pages and Settings' search (`settings.dart`), the plugins themselves (`codes.dart`, `kinds.dart`, `spam.dart`, `embeds.dart`, `actions.dart`, `replies.dart`, `day.dart`, `quiet.dart`, `strangers.dart`), and plugins from other developers (`pack/`: the `ghost-plugin/1` format, its phrases, running a pack, review and what is installed). |
| The Marketplace | `lib/ui/market/`, `lib/market/`, `relay/lib/market.dart` | The ring's place on the rail and its sections: Discover, Added, Updates, Submit a plugin, My submissions, Plugins in development and the review queue (`lib/ui/market`); the client and the catalog's checked state (`lib/market`); the store and its review on the relay (`relay/lib/market.dart`, `market_pack.dart`, `market_store.dart`). `docs/marketplace.md` says how it fits together. |
| The docs | `docs-src/`, `tool/build-docs.mjs` | satellite.im/docs: each page's body, with mock tags drawn as the app draws itself, built into `site/docs` with the example plugins (`examples/plugins`) copied in (`node tool/build-docs.mjs`; `--check` fails where they differ), and shipped by `tool/deploy-site.mjs`. |
| The relay | `relay/` | A WebSocket server in Dart's own library alone (`relay/README.md`). Not on a server. |

## Building

```sh
flutter pub get
flutter build apk --release --target-platform android-arm64   # build/app/outputs/flutter-apk/app-release.apk
flutter test                                                  # reactions, edits, effects, emoji sets, settings and backgrounds; builds every screen;
                                                              # the Mac's sealing and its link to a stand-in phone through the real relay
flutter test --update-goldens test/screens_test.dart          # every screen, light and dark, written to test/shots/
flutter test --update-goldens test/desk_screens_test.dart     # the Mac's screens, written to test/shots/mac-*
cd android && ./gradlew :app:testDebugUnitTest                # the MMS encoder and decoder, the encryption, a background as a text, the codes offered,
                                                              # the sealing with a computer, a computer's connection, the WebSocket client, a QR code read
flutter build macos                                           # the Mac app: build/macos/Build/Products/Release/Uplink.app
(cd relay && dart test && dart run bin/relay.dart)            # the relay: its tests, then ws://127.0.0.1:8787
flutter test integration_test/desk_live_test.dart -d macos    # the real Mac app against the phone app on an emulator (the file says how)
```

`flutter build apk` builds the phone app exactly as before: the Mac app is the same project's other platform, and
nothing of it is in the APK but the Settings page and the phone's half (`Desk*.kt`).

The emoji sets' picture (`test/shots/7-emoji-sets.png`) is compared on Linux only: a Mac's test engine draws fonts
with Core Text, which leaves Twemoji's row blank, where Linux's and Android's draw it with FreeType.

## Releasing (ghost-sms.com)

Each release publishes the source by itself: tool/release.mjs, release-mac.mjs and release-windows.mjs end by running
`node tool/publish-source.mjs` (github.com/InfamousVague/ghost-messaging, one commit a release, messaging/ as
committed at HEAD; and the sidecar's own repository where it changed). `--no-source` skips it; a failure there is said
and leaves the release live. A release that carries the Google Messages sidecar must have its source public.
Since 2026-11-27 the same snapshot also goes to github.com/Satellite-im/Uplink's `main`, the app's home under its new
name (Matt, asked whether every release should update it: "Yes, every release"), last of the three. That
repository's `main` is its default branch; the Rust app it held before is on `dev` and in the 1.0.x tags.

**The helpers of the other networks are published apart from the app** (Matt, 2026-12-11: "I wonder if we can make
it so plugins get loaded from external sources so they don't bloat the app?"; "go ahead and break out plugins and
integrations as well and make them download into the app like you had planned, app store versions will just not have
plugins for now"). The nine helpers were 164 MB of a 523 MB Mac app, TDLib 28 MB more. `node tool/release-helpers.mjs
--notarize --publish` builds each helper for the computers it runs on, signs the Mac's with the app's Developer ID,
puts each on the box under its own SHA-256 with its licence and its source's address beside it
(`deepspaceshipping.co/helpers/<name>/<sha256>/`, the backend's name, which is where a copy asks), checks it is served, and only then pins it in
`lib/inbox/helper_pins.g.dart`. A copy of the app believes that pin and nothing else (`lib/inbox/helper_store.dart`,
as the on-device model is believed): it fetches a helper when its network is first switched on, keeps it in its own
folder, and removes it when the network is switched off. A helper with no pin is carried in the app as before, so
nothing changes until helpers are first published this way; once one is pinned, `tool/release-mac.mjs` and the
Windows workflow leave it out. `flutter test test/helper_release_test.dart` fetches and runs what the tool built,
and `--publish --built` then sends those very files (building again would make other files, which nothing has run).
The box serves `/helpers/*` and the Mac's two downloads from the release's folder since 2026-12-11:
`node tool/deploy-release-paths.mjs` added them to the end of the `@release` line in each of the five blocks there
that serve the app's release, and to nothing else (the blocks hold routes `tool/deploy-site.mjs`'s template doesn't,
so `--caddy` was not used). Windows' helpers are signed only by its workflow, which keeps them as an artifact for
`--take windows-x64=<folder>`; `.github/workflows/helpers-check.yml` then tries them on Windows itself before their
pins are committed: each is taken from the backend as a copy takes it, held to its SHA-256, found signed, and started.
The Mac's eleven files (ten for Apple silicon, Google Messages' for Intel too) and Windows' six (Google Messages,
Messenger, Instagram, Discord, X, Slack) were published and pinned on 2026-12-11 (Matt: "merge it into main and publish
the helpers", then "Yes, Windows next"). Windows' came from a check build on a branch of glyph, `helpers-windows`
(run 48902983895, the bridges at 672537d), and its check ran there too (run 48905469651). Both workflow changes are
on glyph's main since the same day (167ad03, workflows only: `messaging-windows.yml`'s "Set the fetched helpers aside"
step, and `messaging-helpers-check.yml`; Matt, asked whether to put them there: "Yes, port it"), so the next Windows
installer leaves the six out.
Linux has six since 2026-12-11 (Matt: "do the linux helpers next"), the same six as Windows: its releases never
carried a helper, so a network there said its helper wasn't in the build, and now fetches it. Built here (Go alone, no
C), and run on Linux itself by the check's second job before their pins were committed (glyph run 48908745568: each
fetched from the backend, held to its SHA-256, started; five said they were ready, Google Messages' stayed up).
WhatsApp's, Signal's and Matrix's helpers and TDLib are not built for Linux: the first two need C built on Linux.
**A pin is for one version of a helper's source**, and a release holds it to that: the version is what git calls the
helper's folder (its tree, `tool/lib/helper_pins.mjs`), the same in uplink-bridges and in a copy of it, and
`tool/release-mac.mjs` and the Windows workflow leave a pinned helper out only where the source they build from is
that version. Otherwise the helper is carried in the app, where the app finds it first, and the release says which.
Before this a pin named the last commit to the folder and nothing compared it: the bridges' audit of 2026-12-11
(uplink-bridges 3e486dd, d30b0f2: sealed session files, Go 1.26.12, the guards) landed hours after the helpers were
first published from 672537d, and the next release would have fetched those. The app's pointer is at d30b0f2 since
(2007d5ce, where the audit's session published and pinned the Mac's ten from it; Matt: "Yes, publish them"), and the
rest were built from it, published and pinned the same day: Linux's six, and Windows' six from a second check build on
glyph's `helpers-windows` (run 48908134424, whose step named the same versions this Mac's tool does), all tried where
they run (the Mac's by `UPLINK_HELPERS_LIVE=1 flutter test test/helper_release_test.dart`, the others by glyph run
48910852674). A second set of the Mac's, built here from the same source before 2007d5ce was seen, is on the box too
and pinned by nothing. The first
ones stay on the box: no released copy of the app asks for them, but a published file is never removed.
glyph's main has the step that holds a pin to its source and the check's Linux job since the same day (9ae9325,
workflows only, as "Yes, port it" put the first ones there), and a check build with the new pins made an installer
with the six left out: 89 MB, where the one before it, carrying them, was 114 MB (glyph runs 48911266426 and
48908134424, branch `helpers-windows`, not releases).
The phone keeps its helpers in the APK (Android runs no program from an app's own
folder), and the store builds have none. Telegram and Signal are plugins like the rest since the same day (Matt: "I'd
like to move telegram and signal to bridge plugins as well instead of baking them in by default"): neither starts
until it is switched on, or a session of it is already on the device. What each runs on is with the bridges
(`sidecar/`, uplink-bridges): Signal's helper as it was, and how Telegram's library is built
(`sidecar/telegram/build-tdlib.sh`, which `tool/build-tdlib.sh` runs). The packs have a repository of their own too
(`plugins/`, uplink-plugins; Matt: "make sure the plugins and bridges are all in their own respective monorepos",
"Packs only"): the two example packs that were `examples/plugins`. The plugins built into the app stay in
`lib/plugins`, compiled in.

**The Mac app is two downloads** where `tool/release-mac.mjs` is given `--thin` (Matt, 2026-12-11: "Two downloads"):
the app built for both kinds of Mac is thinned to one for Apple silicon and one for Intel, each signed, notarised and
zipped as the whole is, and described in mac.json under `arm64` and `x64`. A copy takes its own kind's
(`MacRelease.parse`, `own`); the top of mac.json stays the app for both, which copies from before the two update
through. The site's download lists (its pages each have one since 2026-12-11) still offer the one Mac download, the
top of mac.json: showing the two is still to do, and wanted only once a release has made both.

**The runners are to be that repository's** (Matt, asked "Move the Windows, Linux and relay builds onto
Satellite-im/Uplink?": "Yes, move them"), and everything for it is in place but the two things that are Matt's.
The build workflows are the app's own files now, `.github/workflows/windows.yml`, `linux.yml`, `relay.yml`,
`p2p-core.yml` and `windows-video-check.yml` in this folder, which is that repository's root, so they are published
with the source and build what was published beside them. `tool/release-linux.mjs` and `tool/release-windows.mjs`
can build there (`--on uplink`; `tool/lib/runners.mjs`): they bring that repository's `main` up to the release
(`tool/publish-source.mjs`), ask for the build, and refuse one that was of any other commit.

What holds it, as of 2026-11-27:
1. **Satellite-im's GitHub account is locked for billing.** The first time the workflows were asked to run there,
   every job ended before it began: "The job was not started because your account is locked due to a billing
   issue". Nothing runs there until the organization's owner settles it. So `RUNS_IN` in `tool/lib/runners.mjs` is
   still `'glyph'`: a release builds Windows and Linux where it always did (the developing repository's
   `messaging-windows.yml` and `messaging-linux.yml`, at its `main`, into which the release is merged first). Once
   the account is settled, a trial of each (`gh workflow run linux.yml --repo Satellite-im/Uplink --ref main -f
   version=<v> -f build=<n>`), and when they pass `RUNS_IN` becomes `'uplink'`; the two old workflows are deleted
   after a release of each has gone out from the new place.
2. **The signing secrets are not there.** Windows' installer is signed with `AZURE_TENANT_ID`, `AZURE_CLIENT_ID`,
   `AZURE_CLIENT_SECRET`, `AZURE_SIGNING_ENDPOINT`, `AZURE_SIGNING_ACCOUNT` and `AZURE_SIGNING_PROFILE`, which the
   developing repository has and Satellite-im/Uplink has not been given (a secret's value cannot be read back out of
   GitHub, so they are Matt's to add). Whatever `RUNS_IN` says, the Windows script builds there only when they are
   present, and says which it chose: an unsigned installer never takes a signed one's place.

The relay's workflow runs in both repositories the source is published to; its release in Satellite-im/Uplink is
never marked the latest, which is the app's, and its container there (`ghcr.io/satellite-im/ghost-relay`) starts
private until someone makes the package public by hand, so the docs still name `ghcr.io/infamousvague/ghost-relay`.
While the account is locked it fails there like the rest, on each release that changes the relay.

And each release is a release on GitHub there too (`node tool/release-github.mjs`, run by the same four scripts
after the source; Matt, asked whether every release should publish one: "Yes, every release"). It is tagged `v` and
the version and carries the installers the site's feeds say are out at that version, the very files the site serves
(checked against each feed's size and SHA-256), under names that say Uplink, with `SHA256SUMS.txt`. It is a draft,
seen by the repository's own people alone, until every platform is out at that version: the Mac's script makes it,
the others add to it, and the one that finds all four out publishes it as the latest. `--publish` publishes one of
fewer platforms; `--no-github` on a release script leaves the step out; run again, it adds only what is missing.

Matt, 2026-11-13: "add auto update and serve it over ghost-sms.com I'll point the domain to the same server ghost kbd
uses". Both scripts are Ghost Keyboard's, for this app, and use Ghost.md's box account (`tauri/.env`) through
Ghost.md's own `box.mjs`, so they run where that file is: on the Mac, not in a cloud session.

```sh
node tool/deploy-site.mjs --caddy   # once: site/ into /opt/ghost-sms-site, and ghost-sms.com's block in the Caddyfile
node tool/release.mjs               # each release: build, sign, check, upload to /opt/ghost-sms-release, verify it is served
node tool/deploy-site.mjs           # when site/ changes
python3 tool/app_icon.py            # every icon from art/app-icon.png, when the icon changes
```

Both ran for the first time on 2026-11-13 (one box login, 19:56:05 UTC, held for both: `--keep-connection` on each
after Ghost.md's `build/diag/hold-box.mjs`): the Caddy block went in with every other site answering as before
(backup `/etc/caddy/Caddyfile.bak-20261113-195607`), and 0.3.1 (code 6) was the first release. From a worktree of
this repository the scripts need `--glyph ~/Development/Apps/glyph`: the box's `.env` is only in the main checkout.
`www.ghost-sms.com` has no DNS record yet, so its redirect has no certificate (ghostkbd.com's www is the same).

- **The release key** is made by the first `tool/release.mjs` in `~/.config/ghostmessaging/` (back it up) and its
  certificate is pinned there; `android/app/build.gradle.kts` signs release builds with it when it is present.
- **The update-signing key** (Windows and Linux): `node tool/update-key.mjs` makes it once, in
  `~/.config/uplink/update-signing-key.pem` (readable by this account only), and lists its public half in
  `lib/desktop/update_keys.dart`, to be committed and released. `tool/release-windows.mjs` and
  `tool/release-linux.mjs` sign windows.json and linux.json with it and refuse to start without it. Back it up: an
  installed copy updates itself only to what it signed. To replace it, list the new key beside the old, release, and
  then take the old one out. `--show` says the key and whether the app lists it.
- **A build made without the key** (every APK so far: they were built in a cloud session and are signed with that
  machine's debug key) can't be updated to the release, since Android wants the same certificate. Such a copy says so
  in Settings › Updates. It is uninstalled and the release installed from ghost-sms.com once; no messages are lost,
  because they are Android's. Its settings, archive, pins and drafts are the app's own and start again.
- The domain must point at the box before `--caddy`, or Caddy can't get its certificate.

## What hasn't been tried on a phone

Every version so far was built in a cloud container with no phone and no emulator (no KVM). The screens and a frame
of each effect are drawn in Flutter's test harness with made-up conversations (`test/shots/`), the MMS format, its
reports and the sign-in code finder are checked by `PduTest`, reactions, effects and emoji sets by the Dart tests, and
the manifest was checked for every component Android looks for before it offers an app as the default SMS app.
Sending, receiving, MMS download and reports through a real carrier, notifications, blocking and the updater's
install have not run on a device; nor has 0.4.0's encryption between two phones, a picture as a chat background, or
Match my wallpaper, nor 0.5.0's synced background between two phones (a picture one above all: it is an MMS), nor a
0.6.0 sticker through a carrier (it is an MMS too). Since 0.6.2 picture messages have run both ways on an emulator
against a stand-in carrier (tool/mms/), which is not a carrier: a real one may still refuse what a stand-in takes. A
voice message was recorded on an emulator (whose microphone hears nothing), kept, played back, sent again after it
failed, and thrown away on leaving the app mid-recording; it has not gone through a carrier, been heard, or been
played on another phone. The frame (`lib/ui/shell.dart`) was run on an emulator narrow and widened to a folding
phone's opened size, with Android's back and another app's "text this number"; a real fold being opened and closed
with a conversation open, and the keyboard beside the list, have not been seen. `docs/HANDOFF.md` section 3 is the
list to go through on a phone.

The Mac app and the phone's half of it were tried against each other on an emulator, by each way of connecting
([docs/desktop.md](desktop.md), "Trying it"). Not on the Fold: the two finding each other on a real network
(Bonjour and NSD), the camera reading the Mac's QR code, the Keychain in a signed build, and the phone staying
reachable through deep sleep.
