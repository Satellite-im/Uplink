# Circle relays

Matt, 2026-12-06: "a wizard that pops up in the app that lets us pick the available drive space and also lets us set
the network traffic limits and then allows the client to securely register as a relay on the network that people within
circles they're a part of can use to bolster the network they shouldn't be able to see any sensitive data like IP
addresses", "carry DMs and files for users that are in the circle so if all the uplink relays go offline users a part
of the circle can still share, also should expand the file storage capabilities for circles by allowing the user to
allot drive space for the relay and talk to official relays so users don't need to switch to their relay to utilize the
added space", and "a new section in the settings called "Host Relay" for this with a good UI to follow all traffic
configure circles etc". Later it breaks off into a relay with a window of its own that runs without the app.

This builds on the relay hosted from the app (docs/OPEN_NETWORK.md, section 5; `lib/relay_host/`), which runs the same
hub the official relays run, keeps 32 MB in memory, and is reached on the local network or over Direct. A **circle
relay** is that relay given disk, limits and circles to serve.

Decided (Matt, 2026-12-06):

- **What it does:** keeps its circles' history, carries their members' messages and files (DMs between members
  included), adds storage to its circles' Files spaces, and acts as a hop that hides other members' addresses.
- **Hiding addresses:** member relays hop for each other; an official relay stands in where there aren't enough.
- **Who uses it:** the host picks circles they're in; each circle's owner or an admin accepts it before members' apps
  use it.

## What stays true

- **Nobody sees what is said.** Everything a circle relay carries or keeps is sealed on the sender's device, as it is on
  an official relay: messages under the circle's keys or the DM's, files under keys in their sealed descriptions.
- **Nobody sees a member's address but the first hop.** A member's app never connects straight to a circle relay kept
  by someone else. The host never sees a member's address, and a member never sees the host's.
- **Nothing is public.** A circle relay is named only inside its circles, in messages sealed with each circle's key.
  The official relays know it exists and which circles' grants it holds, by the hash of each circle's room and never
  its name or members.
- **The host's machine is the host's.** Every limit is a ceiling the relay never passes: disk, upload and download per
  second, and a monthly total. Pausing or quitting stops it at once, and the circle carries on without it.
- **Official relays come first.** While they are up, members stay on them. A circle relay adds to them (storage, hops,
  a copy of history) and takes over only when they can't be reached.

## 1. Settings › Host Relay

A section of its own in Settings (on the Mac, Windows, Linux and Android; not an iPhone or a browser), in place of
Settings › Routes › Host a relay on this device. It opens on the wizard until the relay is set up, and on the
dashboard after.

### The wizard

Five steps, each one screen, back and next:

1. **What it is.** What a circle relay does for its circles, what it costs the host (disk, bandwidth, the computer kept
   on), and what the host can and can't see.
2. **Storage.** The drive (a picker on a computer with more than one; Android uses the app's files) with its free
   space, and a slider for how much the relay may use: from 1 GB up to 80% of what is free, in steps, with what that
   holds ("about a month of history for 3 circles, and 40 GB of their files"). Re-checked while running: if the drive
   gets within 5% of full, the relay stops taking new files and says so.
3. **Traffic.** Upload and download caps (Unlimited, or a rate per second), a monthly total with the day it resets,
   and "Only on Wi-Fi or Ethernet" (always on for Android, where mobile data is never used). A line says what
   the choice carries ("about 40 members chatting, or one 1 GB file in 3 minutes").
4. **Circles.** Every circle the host is in, each with a switch, its member count and its owner. Turned on, a circle is
   offered the relay; its owner or an admin sees "Ana offered a circle relay: 20 GB, up to 5 MB/s" in the circle and
   accepts or declines. The step says which are waiting.
5. **Ready.** The choices in one list, a pass phrase (optional, as now), and **Start relay**. It starts, registers
   (section 3) and opens the dashboard.

### The dashboard

- **At the top:** running or paused, how long, a pause button, and the relay's own health: its link to the official
  relays, NAT reachability, and the disk.
- **Traffic, live:** up and down per second over the last minute, hour and day (a chart), the month's total against
  its cap, and what kind it was: messages, files, hops and history catch-up. By circle, never by person: a circle's
  share is shown, its members' are not.
- **Storage:** used against what was given, by circle and by kind (history, Files, held DMs), with the oldest kept
  item's date.
- **Circles:** each with Accepted, Waiting or Declined; turn one off, see its share of traffic and storage, or offer
  it to a new circle.
- **Hops:** how many members' connections it is carrying for other relays right now and in all. Counts only: never
  who or where to.
- **Limits:** the wizard's steps 2 and 3 again, changed in place.
- **Activity:** a short log of what happened ("Accepted by Book club", "Paused: month's cap reached", "Back on the
  official relays"), with no addresses or names of members.

## 2. Limits in the relay

What the hub needs that it doesn't have today (`relay/lib/hub.dart`, `ws_door.dart`, `files.dart`):

- **Disk:** history (`keepHeld`, `roomKeepBytes`) and Files (`FilesConfig`) on disk under the relay's folder, their
  sizes split from the one figure the host chose (history 20%, Files 70%, held DMs 10%, rebalanced as each fills),
  and a free-space check that stops new writes before the drive is full.
- **Bandwidth:** a token bucket for each direction across every connection (WebSocket, Files, hops), set from the
  host's rates; over the cap, reads and writes wait rather than fail. A month's counter kept on disk; at the cap the
  relay stops carrying live traffic and hops, keeps serving its own history and files to its circles at a trickle, and
  tells the dashboard.
- **Counting by circle:** every room and Files space is matched to the circle whose grant (section 3) it falls
  under, so the dashboard can say each circle's share without knowing who sent what.

## 3. Registering

A circle relay is known only to its circles and to the official relays it links to.

- **The offer.** The host's app posts a signed offer in each chosen circle's own room, sealed with the circle's key:
  the relay's name (its key, `relay/lib/federation.dart`), its limits, and how to reach it (section 4).
- **The grant.** The owner or an admin who accepts signs a grant: the relay's name, the hash of the circle's room, the
  limits accepted, and an expiry (90 days, renewed by itself while both stay). It goes back in the circle's room and
  to the relay. A grant whose signer the circle's roster doesn't vouch for is refused, as a Files delete is
  (`relay/lib/files_roster.dart`).
- **The link.** The relay dials out to the official relays and asks to stay (federation's standing), showing its
  grants. An official relay keeps a link with a relay that holds at least one live grant and drops it when the last
  expires or is withdrawn. This replaces `GHOST_FED_STANDING`'s list for circle relays; the official relays need a
  deploy, so this waits for Matt's word.
- **Taking it back.** The host turning a circle off, or an owner or admin withdrawing the grant, ends it at once: the
  members' apps stop using the relay for that circle, and what it kept for the circle is deleted.

## 4. How members reach it without anyone seeing an address

Every connection to a circle relay goes through a hop kept by someone else, so neither end sees the other's address.

- **Hops between members.** Each circle relay also carries hops (`relay/lib/hop.dart`), for its circles' members, to
  other circle relays of the same circles. A member's app picks a hop at random among the circle's relays other than
  the one it is going to; where the circle has fewer than two, an official relay is the hop.
- **No inbound address needed.** Most home computers can't be dialled. A circle relay keeps outbound links open to the
  official relays and to the circle relays it hops for; a hop reaches it over one of those links, so the host opens no
  port and nobody learns its address. The hop sees the member's address and that they reached that relay; the relay
  sees the hop.
- **What each one sees.** The hop: a member's address and which relay they went to, never what they said, and never
  which circle. The circle relay: which installs connect, when, and how much they send, as an official relay does, and
  the hop's address in place of theirs. The official relays: as today.
- **Mask my IP and Tor.** Where a member has Tor on, their connection goes through Tor instead of a hop, and the relay
  sees a Tor exit.

## 5. What it adds while the official relays are up

- **Storage for Files spaces, through the official relays.** A circle's Files spaces stay where they are; members
  upload and download from the official relay as now. The official relay places a sealed file's chunks on the circle's
  relays with room (each chunk on two, where there are two), keeps the index, and fetches through its link when
  someone downloads. A space's limit grows by what its circle's relays have offered. Members switch nothing.
  As built (2026-12-06, Matt: "my relay is connected offering 30gb to both spaces but they still say they only have
  5gb of storage"): the host's app writes the grants its circles signed into `grants.json` in the relay's folder
  (`RelayOffers.sync` → `RelayHosting.setGrants`; a paired server gets them by the `set-grants` manage request), which
  the relay shows as it dials (`GHOST_FED_GRANTS`). The official relay checks them with `CircleGrantChecks`
  (circle_grants.dart; before this every grant was refused), and with `GHOST_FED_CIRCLES=on` hands its Files store
  `Federation.circleLink`: chunk frames over the circle relay's link, marked `"c":1`, answered by the relay's
  `CircleStore` (`circles/` on its drive, within the disk given to files, divided by `shares`). A space learns its
  circle from its owner's app, which sends the circle's room hash as it opens the space (`FilesApi.ensure`).
- **A second copy of history.** Each circle relay keeps the month of its circles' rooms, written as the official relay
  passes it on. A member who has been away can catch up from either.
- **DMs between members.** Held DMs between two people who share a circle are also held, sealed, on that circle's
  relays (the hub already holds sealed packets for people who are away), so a message reaches them when the official
  relays can't.
- **Hops,** as in section 4.

## 6. When the official relays can't be reached

- **Each app keeps a list** of its circles' relays (from the grants), with a way to reach each: an outbound link from
  another circle relay that can still be reached, or, as a last resort, a direct route.
- **Falling back.** When no official relay answers for 30 seconds, the app moves to a hop and circle relay of one of
  its circles. It says so in the title bar ("On Book club's relays") and moves back once an official relay answers.
- **What works:** circle chats, history, DMs and files between members of a circle that has a relay up. What doesn't:
  people who share no circle with a relay up, new sign-ups, usernames, pushes, calls through TURN, and Files spaces'
  chunks that are only on the official relays.
- **Addresses, while the official relays are down:** circle relays still hop for each other. A circle with only one
  relay up has no second hop, so its members reach it directly, and the app says so first: "Ana's relay will see your
  IP address. Go on?"

## 7. A relay with a window of its own

Once this works in the app, the wizard, the dashboard and the relay are moved into a small app of their own (Flutter,
the same code, the Mac, Windows and Linux) that starts with the computer and runs without Uplink open. The relay keeps
its key and folder, so moving to it changes nothing for its circles.

## 8. Sharing with everyone

Matt, 2026-12-06: "Would it be possible for relays to join the public network so they can share their connection with
all users on the uplink network optionally, without seeing IPs or data by proxying through an official relay first",
then "yes".

- **Optional,** a switch in Host Relay ("Share with everyone on Uplink"), off by default, beside the circles a relay
  serves. Its limits are the same ones; the dashboard shows the public share as one more line, like a circle's.
- **Official relay first, always.** Nobody's app connects to a public relay. Apps stay on the official relays; an
  official relay passes work to public relays over each one's outbound link. A public relay sees an official relay's
  address and sealed bytes, never a user's address, a name or what was said.
- **What it carries:** sealed Files chunks for any space (two copies, never both on public relays where a circle or
  official relay can hold one; the official relay keeps the index and moves what a relay loses), a copy of rooms'
  history and of held messages, and second hops for people who ask for two. Never anyone's home relay; never the only
  copy of anything.
- **Standing:** given and taken back by the official relays, not by circles: a public relay is admitted after it has
  kept its link for a while (watched by the official relays, not claimed), at most a few for each network range and in
  all, and dropped when it loses or refuses what it was given. Saves storage and work on the official relays, not
  bandwidth, since every byte still passes through one.
- **Rewards:** public relays are where relay rewards (uptime pay, GHOST_REWARDS) fit, paid for what the official
  relays saw them hold and serve, once the reward claims can't be farmed.

## 9. Dividing the disk, CGNAT, and a home server

Matt, 2026-12-06: "if someone adds a public relay, i'd like it to divide the storage between public data, and the
circles the relay is partnered with so we can get bigger storage without having to run our own relay I'd like to also
make sure it can work behind a CGNat so I can setup my home server as a relay with it's 8tb drive for our alpha testers
and private circles i'm a part of".

- **Dividing the disk.** The host divides what they gave between "Everyone on Uplink" (when shared) and each circle
  that accepted the relay: a share for each, in the wizard's Circles step and on the dashboard, evenly by default.
  Each share is a ceiling for that circle's (or the public's) Files chunks, history and held messages; a share that
  isn't used lends its room to the others until its owner needs it back, when the borrowed chunks are moved elsewhere
  by the official relays. The official relays place a circle's data on its own relays' shares first, then the official
  relays, and public data on public shares.
- **Behind CGNAT.** Nothing reaches in: a relay keeps outbound links to the official relays (and to the circle relays
  it hops for), and everything it serves comes over those (sections 4 and 8), so a home connection behind CGNAT, with
  no public address and no port opened, works as well as any. The links keep themselves alive (a ping well inside
  CGNAT's idle timeouts, about every 25 seconds) and dial again by themselves when the address changes. Only `direct`
  (section 6's last resort) can't work behind CGNAT, and the wizard says so beside its switch.
- **A home server.** The relay with a window of its own (section 7) also runs headless, for a server with no screen
  (Linux and the Mac): the same relay, key, folder and `limits.json`, started as a service (systemd, launchd). It is
  set up and watched from Uplink on another device: Settings › Host Relay › Manage a relay on another device pairs with
  it by a code it prints, and the wizard and dashboard then work on it over the official relays (signed by the paired
  device's key, nothing open on the server). An 8 TB drive is one more size to the limits: no ceiling of their own
  below the drive.

## Contracts between the stages

The stages are built at the same time, each on its own branch, so these shapes are fixed here and changed only here
(say so to the other stages' sessions). JSON keys as written; times in ms since the epoch; sizes in bytes; rates in
bytes a second; signatures P-256 over the UTF-8 of the canonical JSON (keys sorted, no spaces) of every field but `sig`,
by the signer's hub key (`NetKeys`), base64.

- **Limits** (stage 1; `lib/relay_host/limits.dart`, read by the relay as `relay/limits.json` in its folder):
  `{"v":1,"disk":…,"up":…|0,"down":…|0,"month":…|0,"resetDay":1-28,"wifiOnly":bool,"drive":"<path>"}`, 0 meaning no
  cap. Its split of `disk`: history 20%, Files 70%, held DMs 10%. Usage counters in `relay/usage.json`:
  `{"month":"YYYY-MM","up":…,"down":…,"byRoom":{"<roomHash>":{"up":…,"down":…,"disk":…}}}`.
- **Signer key** (added 2026-12-06, from stage 2): offer, grant and withdraw each carry `"key"`, the signer's P-256
  public key (33 bytes, hex); `idOf(key)` must equal `by`.
- **Grant `roster`** (from stage 2): a circle's admins live in its manifest (`CircleManifest.adminGrants`, `gv`, `gs`),
  so `roster` is base64 of the canonical JSON `{"o":<owner key hex>,"gv":<generation>,"g":{<admin id>:<owner sig hex
  of 'ghost-circle admin|o|id'>},"gs":<owner sig hex of the generation, CircleManifest.grantsMessage>}`, or `""` when
  `by` is the owner. A verifier checks `idOf(o) == owner`, `gs` (or each single grant at `gv` 0), and that `by` is in
  `g`; a relay keeps the highest `gv` seen for each room and refuses an older one, as `files_roster.dart` does.
- **`addr`** (from stage 2): offer and grant carry the relay's `ghost-relay://<name>?via=<official relay>` address,
  with no `n=` (a Direct node id leads to a device's address; members reach a circle relay only through hops, section
  4). Sealed in the circle's room only; never shown.
- **`direct`** (decided 2026-12-06, for stage 5's question): offer and grant may carry `"direct":"<Direct node id>"`,
  only where the host turned on "Let my circles reach me directly if Uplink's relays are down (they'll see my IP
  address)" in the wizard's Circles step and on the dashboard (stage 1; off by default; kept in `limits.json` as
  `"directWhenDown":bool`). A member's app uses it only when the official relays are down, the circle has no second
  relay to hop through, and the member has said yes to "<host>'s relay will see your IP address". Where there is no
  `direct`, the fallback passes that circle over.
- **Room hash:** hex SHA-256 of the circle's room id (`Circle.room`), what every grant and count names a circle by.
- **Offer** (stage 2, posted sealed in the circle's room): `{"t":"relay-offer","v":1,"relay":"<relay name>",
  "room":"<roomHash>","disk":…,"up":…,"down":…,"by":"<host hub id>","at":…,"sig":…}`.
- **Grant** (stage 2): `{"t":"relay-grant","v":1,"relay":"<relay name>","room":"<roomHash>","owner":"<circle owner
  hub id>","disk":…,"up":…,"down":…,"until":…,"by":"<signer hub id>","roster":"<base64 signed roster, where the signer
  is an admin>","sig":…}`. Valid when `by` is `owner`, or an admin the roster's owner-signed chain names
  (`Roster.trustedFor`, `relay/lib/files_roster.dart`), and `until` is ahead. 90 days, renewed by the signer's app
  when under 30 are left while both stay.
- **Withdraw** (stage 2): `{"t":"relay-withdraw","v":1,"relay":…,"room":…,"by":…,"at":…,"sig":…}`, by the host, the
  owner or an admin.
- **Circle relay list** (stage 2, read by stages 4 and 5): `Circles.relaysOf(circle)`, the live grants of a circle with
  each relay's name and how it is reached (`ghost-relay://` address, `relay/lib/federation.dart` name).
- **The link** (stage 3): the circle relay's federation hello to an official relay adds `"grants":[<grant>,…]`; the
  official relay answers `"stay":true` while one is valid, and `"standing":"circle"`. Over the link, besides what
  federation carries: `hop-open`/`hop-data`/`hop-close` frames for hops reaching a relay with no address (section 4).
  As built (stage 3, `relay/lib/hop_link.dart`): `{"t":"hop-open","h":n}` (to the relay at the other end's own hub), with
  `"to":"<relay name>"` from a circle relay to an official one (carry it on to that circle relay, where the two share a
  circle); `[43][h, 4 bytes][bytes]` hop-data; `[44][h, 4][n, 4]` hop-ack (256 KB unanswered per hop at most);
  `{"t":"hop-close","h":n}`. A hop's number has its top bit set where its opener dialled the link. Also on the link:
  `{"t":"grants","grants":[…]}` from the circle relay when its grants change, and `{"t":"withdrawn","room":…}` to it
  when an app gave the official relay a withdraw (`{"dir":"relay-withdraw","w":<withdraw>}`). Apps reach a circle relay
  at an official relay's `/hop?relay=<relay name>`. Managing (`relay/lib/manage_link.dart`): the device's app gives an
  official relay `{"dir":"relay-manage","relay":<name>,"m":<request>}`, passed over the link as
  `{"t":"manage","q":n,"m":…}` and answered `{"t":"manage-back","q":n,"a":…,"rkey":<relay key hex>,"rsig":…}`, to the
  app as `{"dir":"relay-manage","relay":…,"a":…,"rkey":…,"rsig":…}` (`ok:false, err:"down"` after 15 s or where it isn't
  linked). A request is `{op, body, relay, at, n (32 hex), key (33 bytes hex), sig}`, signed as every contract
  signature; the relay takes it only for a key in `managers.json` (`{"managers":["<key hex>",…]}`), naming it, within
  five minutes, `n` unseen; `rsig` is the relay's over the canonical JSON of `{"a","n","relay"}`. Behind CGNAT: a relay
  with no address that has grants or managers pings its links to the official relays every 20 s and dials again any
  that says nothing for 50 s.
- **Chunks** (stage 4, over the link): `chunk-put {room, hash, bytes}`, `chunk-get {room, hash}`, `chunk-del {room,
  hash}`, `chunk-room {room}` (how much it has left for that room), each answered `ok`/`full`/`gone`; the official
  relay's Files store keeps which relays hold each chunk.

- **Public standing** (stage 7): `limits.json` adds `"public":bool`. The relay's federation hello to an official relay
  adds `"public":true`; the official relay answers `"standing":"public"` once admitted (or `"public":"waiting"` with
  how long), and gives it work over the link with stage 4's chunk frames, `room` naming the space (or `"*"` for
  history and held messages), and stage 3's hop frames for second hops.
  As built (stage 7, `relay/lib/public_relays.dart`): the answer carries `"public":"public"|"waiting"|"full"` (with
  `"wait":<ms>` while waiting, `"why":"range"|"all"|"no address"` when full), and `"standing":"public"` too once
  admitted where it isn't a circle relay's link (a circle relay keeps `"standing":"circle"`). Later word goes over the
  link as `{"t":"public","public":"public"|"none","why"?,"wait"?}`. Work is stage 4's frames with an `id`, answered
  `chunk-ans`; for `room:"*"`, `history-put {name, at, frame}` and `held-put {to, at, frame}` carry no `token`, `name`
  and `to` are the official relay's keyed tags of the room and the person (never their ids), and `frame` is sealed
  again with that relay's own key; `copies-get {name, since}` brings copies back (`"copies":[base64,…]`). A second hop
  is `hop-open` with `"to":"<official relay name>"`; the public relay carries it only between two official relays that
  admitted it. Apps ask for two hops at `/hop?to=<host>&hops=2`, refused (503) where no second can be had.
  Public placement goes only by the public share: the official relay asks `chunk-room {room:"*"}` as a relay is
  admitted and every 10 minutes, and keeps the `left` of every answer since; a relay that hasn't said has no room.
  Standing needs no inbound address: everything rides the link the relay dialled, kept open by the official relay's
  pings every 20 s; the relay dials again after 90 s of silence, and a new address within 10 minutes keeps its watch.

- **Shares** (section 9): `limits.json` adds `"shares":{"public":<weight>,"<roomHash>":<weight>,…}`, weights summed
  to divide `disk` (missing ones count 1, so evenly by default); usage counts by the same keys (`byRoom`, with
  `"public"`). The official relays learn each relay's share for a circle or the public from its `chunk-room` answer.
- **Managing from another device** (section 9, stage 6): the headless relay prints a pairing code; the paired device's
  hub key is kept in `relay/managers.json`; requests over the link `manage {op, body}` (`get-limits`, `set-limits`,
  `stats`, `pause`, `resume`) signed by that key, answered with the same stats stage 1's dashboard reads.

## The order of work

Each stage is used and tested before the next:

1. **Settings › Host Relay, the wizard and the dashboard,** over today's hosted relay, with disk-backed history, the
   disk and bandwidth limits, and live traffic counts. Nothing leaves the host's machine yet.
2. **Offers and grants** in circles: the offer, the owner's accept, grants checked against the roster. App only.
3. **The link to the official relays** on grants, and hops between circle relays. Needs a relay deploy (Matt's word).
4. **Files storage through the official relays,** and the second copy of history.
5. **Falling back** when the official relays can't be reached, and DMs held on circle relays.
6. **The relay with a window of its own.**

Tests for each: the hub's limits under load (`relay/test`), the wizard and dashboard in screenshots in light and dark
and the mirrored languages, offers and grants through the in-memory harness (`test/support/relay_net.dart`), and a live
check like `test/live_relays_test.dart` with circle relays added, including one run with the official relays cut off.
