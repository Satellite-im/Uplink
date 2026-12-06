# One username directory for Uplink's official relays

A design, not built yet (2026-12-06). Matt: "All official relays should work together in a mesh so usernames are not
suffixed and all users can be on different relays and still part of the same overall network."

## Where it stands

Each relay keeps its own usernames (relay/lib/handles.dart: `_names`, hash of the name → install id, key and the day
it was claimed). So today:

- `claim` on New Jersey takes `matt` on New Jersey only. Someone else can hold `matt` on the box, Frankfurt and the
  rest. A username is not one name across the network.
- `whois matt` answers only from the relay you are on.
- 0.13.22 works around it in the app: names are shown plainly between official relays, and from any official relay
  other than the box, a plain name is asked of the box (`{'dir':'whois','at':'deepspaceshipping.co'}`, through the
  federation link). That finds everyone who claimed on the box, which is nearly everyone. It doesn't stop a second
  `matt` being claimed on a satellite, and someone who claims on a satellite can't be found from elsewhere.

## The design: the box holds the one directory

The box (deepspaceshipping.co) is the one place usernames are kept for the official network. The eight satellites
keep none of their own. They pass every username message on to the box over the link they already hold to it
(GHOST_FED_KEEP), and pass the answer back.

**What is passed on.** The four username messages an app sends: `claim`, `release`, `name` (which name do I hold) and
`whois` (who holds this name). Nothing else in handles.dart moves. Linked accounts, souls, badges and the admin page
stay as they are (see "Not in this" below).

**Who may pass one on.** Federation already holds to "a relay speaks only for its own people": the box takes what a
relay says on someone's behalf only where that person's home record, signed with their own key, names that relay.
The same rule covers a claim: the box takes `claim matt` from New Jersey for install X only where X's record names
New Jersey and carries the key that claim gives. So a satellite can't claim a name for someone who isn't its own, or
with a key that isn't theirs. On top of that, the box takes forwarded username messages only from the relays named in
a new setting, so community relays never write to the directory.

**Settings** (relay env, nothing in the app):

- On each satellite: `GHOST_DIR_VIA=deepspaceshipping.co`. It passes username messages on rather than answering them.
- On the box: `GHOST_DIR_FOR=` the eight official relays' names. Only these may pass them on.
- Unset on both, a relay keeps its own usernames as today. So community relays (the downloadable one's relay.env)
  carry on as they are, and their people stay `name@their.relay` to everyone else, by design.

**Limits.** The box counts lookups per person, not per link, so one busy satellite can't use up everyone's allowance:
each passed-on `whois` carries the asker's id, already proved to the satellite and checked against their record.

**When the box can't be reached.**

- `whois`: the satellite answers from a short-lived copy of what it was told lately (the holder's id and key, an
  hour). Otherwise it says "can't reach the directory", and the app keeps what it already knows of friends. Friends
  you already have go on working, because writing to someone needs their id and key, not the directory.
- `claim` / `release`: refused with "try again in a moment". Never taken locally, so two people can't end up holding
  one name.
- The box is already the one place for updates, the backend and the site, so this adds no new single place to fail.
  Later: a standby copy on one satellite, fed every change.

## Moving the names the satellites already hold

The satellites came up on 2026-12-05, so few people will have claimed there. Before switching on:

1. Count the names on each satellite, and any that match a name on the box (by hash: handles.json keeps no names).
2. A name only on a satellite moves to the box as it is: same holder, same day claimed.
3. Where two people hold one name, the box's holder keeps it (the box is where nearly everyone claimed, earlier). The
   other is told they no longer hold it the next time their app asks `name`, and is asked to pick another. Check what
   the app shows when its relay says it holds no name (it asks `name` since GMFB-25); if it says nothing, it needs a
   line saying the name went to someone else. Write to each such person too, if there are few.
4. Then set `GHOST_DIR_VIA` on the satellites one at a time, checking `whois` and `claim` from each.

## What changes where

- **relay**: handles.dart answers through the box when `GHOST_DIR_VIA` is set; federation.dart carries `fed: dir`
  (the four messages, the asker's id, a question number) and its answer, with the record check, the `GHOST_DIR_FOR`
  check, per-person limits and the satellite's short-lived copy; a one-off move of a satellite's names to the box.
  Tests with two in-memory relays, as test/official_network_test.dart in the app has.
- **app**: nothing needed. Apps on any version keep sending `claim`, `whois` and `name` to their own relay. 0.13.22's
  "ask the box" for plain names still works, and can be taken out later.
- **deploy**: build the relay once, then deploy the box first (it only gains `GHOST_DIR_FOR`), then the satellites. The
  box's env is edited in place with a backup, never through `deploy-relay --env`.

## Not in this

- **Souls, badges and the Marketplace** are kept per relay too, by install id. Someone who moves from the box to New
  Jersey has none of their souls there. Same shape of fix (pass on to the box), but separate, and worth deciding on
  its own.
- **Linked accounts** (Discord, Telegram, phone) and who watches for whom stay per relay.
- **Community relays** joining the shared names: that would mean trusting a relay we don't run to vouch for its
  people, which the record check partly covers, but not against a relay that hands out fake records for keys it makes
  up. Left out on purpose.

## Questions for Matt

1. The box as the one directory (simple, one place to fail), rather than every official relay holding a full copy
   kept in step (no single place, but two relays can take the same name at once and one must lose afterwards).
2. Where two people hold one name, the box's holder keeps it.
3. Souls and badges: follow the same way next, or leave them per relay.
