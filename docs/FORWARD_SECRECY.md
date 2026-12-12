# Forward secrecy and key rotation (GMFB-26)

From the Uplink gap review: "Forward secrecy and key rotation for friends and circles". Approved by Matt on
2026-11-22. This file is the design: what was built, what it protects, what it does not, the wire format, and how it
works with one account on several devices and with builds from before it.

> **Status.** The friends half (friends and an account's own devices) is on; from 2026-12-20 (D9) a build from
> before it beside newer devices is no longer sent old-sealed copies (see "When it falls back to the old sealing"). The
> circle half is in switches, all four on. `CircleKeys.enabled` (taking part) since 2026-11-26: every device holds an inbox and says it, takes a key
> handed to it, asks for one it lacks, and opens and seals under a circle's newest key. `CircleKeys.makes` (making a
> new key at a ban or kick) since 0.13.13 (2026-12-04): banning or kicking someone gives the circle a new key they
> aren't handed. `CircleKeys.renews` (a new key each week where something is said) since 2026-12-06 (Matt: "Turn on
> B5"): circles heal within about a week of a device being copied. The gaps for chat and calls (step 2 of "Switching it
> on") were closed on 2026-11-28. Files spaces
> under epochs, the last step, are on too: `CircleKeys.files` since 2026-12-06 (Matt: "Turn them on"). See "Switching it
> on" below. A device using the account that isn't on its list is
> warned of since 2026-12-05 (see "A device that isn't on your list").

Post-quantum (ML-KEM-768 beside P-256) is in docs/POST_QUANTUM.md: for friends since 0.13.18, and for handing out
circles' keys since 2026-12-06.

Code: `lib/net/forward_secrecy.dart` (friends and an account's own devices), `lib/circles/circle_keys.dart` (circles),
with the switchboard (`lib/net/switchboard.dart`), the circle's room (`CircleRoom` in `lib/circles/circles.dart`) and a
space's chat (`HangoutRoom` in `lib/voice/hangout.dart`) using them. Tests: `test/forward_secrecy_test.dart`,
`test/circle_keys_test.dart`.

Post-quantum (ML-KEM-768 beside P-256 in each friends' packet, a choice in Settings › Security › Encryption method since
0.13.17 and the default from 0.13.18) is designed in docs/POST_QUANTUM.md.

## Where things stood

- **Friends.** A packet between two accounts was sealed with the pair's key (`NetCrypto.netKey`), made by ECDH from
  the two accounts' long-term P-256 keys. Nothing else went into it.
- **An account's own devices.** Copies of conversations between the account's devices (GMFB-21) were sealed with
  `Me.mineKey`, which comes from the account's recovery words.
- **Circles.** A circle's room and its spaces' chat were sealed with keys made from seeds every member holds
  (`Circle.key`, `VoiceChannel.key`). Banning someone stopped their app from joining, but they kept the seeds.

So anyone who kept the packets (the relay, or anyone with a view of its traffic) and later learned an account's
recovery words could open everything that account ever sent or received, back to the first message. And a banned
circle member running a changed app could go on reading the circle silently.

## Threat model

The attacker we design against:

1. **Records traffic** passing through the relay: the operator, someone who breaks into the server, or anyone who can
   see its traffic. Today the relay can already see which ids talk, when, and how much.
2. **Later gets long-term secrets**: the account's recovery words, the account backup and its password, or the
   identity key. Or later **takes a device**, and with it everything stored on it at that moment.
3. **Is an active relay**: it can drop, delay, reorder and replay packets, and stamp any id on a room packet. It
   can't connect as an id without that id's key, because the hub checks a signature at hello.
4. **For circles, is a banned or kicked member**, possibly with a changed app. They keep the circle's seeds and every
   key they were ever given, and they can make new identities.

We do not try to defend against malware running on a device while it is in use, against someone who can read your
screen, or against the network learning who talks to whom. Uplink doesn't hide that today either.

## Friends, and an account's own devices

### Prekeys

Each device makes a P-256 key pair of its own, called a prekey. It is random, it is kept in the device's secret store
(the Keychain, or Android's vault, where the account's words are kept), it never goes into the account backup, and
it can't be worked out from the recovery words. A device:

- makes a new prekey every **6 hours** (`rotateEvery`; it was a day until 2026-12-05), and only as it sends something:
  the switchboard checks `due` before sealing a packet, an ack included, so a device that only receives still moves
  on, and one asleep makes none;
- deletes each prekey's private half **38 days** after making it (`keepFor`). That is 7 days in which others may
  still seal to it, plus the relay's longest hold of 30 days (since 0.13.17; it was 7, and `keepFor` 15), plus 1 day of
  margin. At 6 hours that is at most 153 prekeys kept, each about 240 bytes in the secret store with its ML-KEM seed:
  under 37 KB (it was about 9 KB at a day). What a peer keeps doesn't grow: only each device's newest prekey;
- offers its newest prekey inside every envelope it seals, as `f` in the envelope's JSON:
  `{"d": device, "p": prekey id, "k": public key, "m": made-at}`. A build from before ignores keys it doesn't know.

A prekey is believed because it came inside an envelope sealed by that peer: with the pair's key, or under forward
secrecy. So no signature and no server are needed. A peer holds up to 8 devices per account. It seals to a device's
newest prekey only while that prekey is less than **7 days** old (`useFor`), and it won't take a prekey whose
made-at time is more than a day in the future.

### Sealing a packet

When the other account has at least one device with a prekey this device can use, the packet is sealed like this:

1. Make a fresh P-256 key pair for this one packet. It is never stored and is dropped as soon as sealing finishes.
2. Make a random 32-byte content key, and seal the envelope with AES-256-GCM under it.
3. For each of the other account's devices, wrap the content key:
   `k = HKDF-SHA256(salt = pair's key, ikm = ECDH(one-off, device prekey), info = "ghost fs v1 wrap" | from | to | device | prekey id | one-off public)`,
   then seal the content key with AES-256-GCM under `k`.

The pair's key in the salt is what authenticates the sender, as it did before. The packet's flag byte gets bit 4
(`Packet` flags: 1 sealed, 2 part, 4 forward-secret). The last field is laid out like this:

```
[1: n, the number of devices][33: the one-off public key]
n × [16: device id][4: prekey id][12: nonce][32+16: the content key, sealed]
[12: nonce][the envelope, sealed under the content key][16: tag]
```

The envelope's additional data is `"ghost fs v1" | from | to | everything before it`, so entries can't be swapped,
added or removed. Copies to the account's own devices use the same scheme. There, `from` and `to` are both the
account's id, the salt is the words' key, and the targets are the account's other devices.

The primitives are only ones the app already used: P-256 ECDH (pointycastle), HKDF-SHA256 built from the existing
HMAC, and AES-256-GCM (`FastGcm`). There are no new ciphers. Each EC operation takes about 7 ms in a debug build, so
sealing for three devices takes about 20 ms. The old sealing takes about 0.06 ms. So sealing and opening run on one
long-lived worker isolate, not on the one that draws the screens. Jobs go through it in a queue, in the order asked.
What arrives is handled one packet at a time, in the order it came, so a ring, its cancel, or an edit can't be
reordered by one packet taking longer to open than the next. The worker is supervised:
- each job has 5 seconds;
- if the worker dies or errs, every job waiting is failed and the next job starts a new worker;
- a start that failed is not kept.

A job that fails is done on the main isolate instead, so a packet is never stuck and the queue moves on. A packet
that can't be opened even then is dropped, not acknowledged. Old-sealed packets wait their turn behind forward-secret
ones rather than skip ahead, to keep the order.

Acknowledgements and `fsk` carry nothing worth keeping secret, so they get the old sealing (still with our prekey in
them).

### Opening, replays, deletion

- A device looks for the entry with its own id and opens it with the matching prekey, if it still holds that prekey
  and it is younger than `keepFor`.
- **Replays.** A tag of each one-off key opened is kept with the app's choices: the newest 5,000, each dropped when its
  prekey is deleted. A packet seen before is acknowledged again but not passed on, even after a restart. This matters
  because the switchboard's in-memory duplicate list is lost when the app starts again.
- **A packet this device can't open.** If there is no entry for it (the sender hadn't heard of it yet), its prekey
  is gone, or its own forward secrecy hasn't loaded yet, the device doesn't acknowledge the packet. It does two
  things instead:
  - It sends back an `fsk` envelope carrying its prekey, at most every 10 minutes per peer. The sender's switchboard
    keeps every sealed envelope of every kind that hasn't been acknowledged for 5 minutes (at most 200). On an `fsk`
    it sends them again, sealed anew so the new device is included. That covers calls ringing, group messages, buddy
    messages and copies, not just the texts Friends re-sends itself. A ring older than its ringing time (35 seconds),
    or one whose cancel is also waiting, is not sent again. A device receiving a ring more than 35 seconds old (plus
    30 seconds for clock skew) shows it as missed rather than ringing.
  - It passes the packet on, still sealed, to its own account's id, so a sibling can open it. The relay hands it to
    a sibling, or keeps it for whichever comes first. This is limited:
    - only if the header names any device other than this one. The device needn't know the other device: one back
      after more than a week has forgotten its siblings;
    - this applies whether or not forward secrecy is loaded here;
    - a packet passed on by another device of the account (flag 8) is not passed on again;
    - each packet once, remembered across restarts. One that comes back to the device that passed it on (it was the
      only device online, and the relay handed the held packet back to it) is put back on the account's id, at most 3
      times in all;
    - at most 256 KB per 10 minutes.
    A relay updated with this change no longer hands a device back the own-id packets it sent itself. It keeps them
    for the account's other devices, so that bounce stops happening. The app doesn't depend on that.
    The hub stamps each packet with the sender it authenticated. A packet whose own `from` doesn't match that stamp
    (or, for one passed on, isn't the account's own id) is dropped.
- **Forward secrecy that can't load** (an iPhone's Keychain can't be read before its first unlock) is tried again
  every 30 seconds and whenever the app comes back. Until it loads, the device sends everything the old way with no
  prekey. To a forward-secret packet it can't open, it does two things:
  - it answers with an `fsk` saying which device it is and that it has no forward secrecy (`{d, nofs: 1}`);
  - it passes the packet on to its siblings.

  The sender then sends that account an old-sealed copy of each envelope besides the forward-secret one, until that
  device offers a prekey. That happens as soon as it loads and sends anything, and the old copies stop. Its other
  devices go on getting the forward-secret packet. Whatever was unacknowledged goes again at once.
- **A new prekey** goes into the secret store before it is used or offered. If the write fails, nothing changes.
- **Deletion.** The one-off private key is never kept anywhere. A prekey's private half is removed from memory and
  from the secret store at `keepFor`, and it isn't used even before the deletion actually runs. Signing out deletes
  everything (`ForwardSecrecy.wipe`).

### When it falls back to the old sealing

- **A peer that has never offered a prekey** (a build from before, or someone not yet heard from since updating):
  the old pair's-key sealing, exactly as before, with our prekey added. Their answer brings theirs.
- **A peer's device gone quiet** past 7 days (`useFor`) is forgotten. Packets are sealed for their other devices only,
  still forward secret. If the quiet device comes back and gets one, it can't open it: it answers with `fsk` and
  passes it on to its siblings, as above.
- **A peer with a device that can't do forward secrecy.** This is known in two ways:
  - an old-sealed envelope with no prekey in it, from an id, over a route that carries prekeys. That means a build
    from before, which can't say which device it is;
  - an `fsk` with `nofs` from a named device.

  For 7 days after a named device's `fsk` (`oldDeviceFor`), every envelope to that id also goes as an old-sealed copy,
  which the device reads. The id's other devices still get the forward-secret packet. The copies stop as soon as it
  offers a prekey. This applies to friends and to the account's own id (copies to a sibling).

  **No copy for a build from before** (the first way) from the start of 2026-12-20, UTC, by the sender's clock (D9;
  Matt, 2026-12-06, picked "2026-12-20"; `ForwardSecrecy.oldBuildsCopiedUntil`, in builds from 0.13.25). Until then it
  gets the copy for 7 days too, and that copy opens with the two accounts' long-term keys, so while an account has such
  a device, a copy taken of either side reads everything sent to it, and never stops. From then a build from before 2026-11-22 on an account whose other devices take forward-secret
  packets **gets nothing sent to that account** by updated friends or by its own updated siblings, until it updates;
  what it sends is still read, and it is still warned of as a device that may be new (see "A friend's new device"). An
  account none of whose devices has offered a prekey (a build from before alone) still gets everything the old way,
  as below: nothing else could reach it.
  - It counts only from an envelope that is new (its id not seen before, checked after the duplicate check) and
    current (its time within 5 minutes of now). So a replayed old packet can't turn forward secrecy off.
  - Duplicates are dropped by envelope id, as before.
- **Small routes.** Data texts (the SMS route, 133 bytes a part) always get the old sealing, with no prekey added, so
  a ringing call still fits in one text.
- **Receiving.** Packets sealed the old way are always accepted. Otherwise one old device of an account, or a stale
  prekey, would lose messages.

### One identity on several devices

An account is one identity with one id on every device. The relay hands a packet for an id to every connected device
of that id, or holds it for whichever device connects first. That rules out a classic per-device Double Ratchet:
the packet has to open on any device of the account that gets it. So a packet carries one wrapped key for each
device of the account that has offered a prekey. Every device in that list can open it on its own. Out-of-order and
lost packets need no special handling, because each packet stands alone and there is no chain state to fall out of
step.

- A new device, or one the sender hasn't heard of, answers with `fsk` and passes the packet on to the siblings it
  knows, as described above. The sender sends again, sealed for it too, whatever it hasn't had acknowledged.
- A build from before on one of the account's devices never offers a prekey. What it gets sealed for its siblings it
  can't open, and it can't pass on or ask, so that is lost to that old device; the siblings still get it. Until
  2026-12-20 everything to the account also goes as an old-sealed copy for a week once it has sent anything; from then
  no longer (D9, above), so it reads nothing new until it updates.
- Device sync of history (GMFB-21) keeps working. Copies go to the account's own id, sealed to the siblings'
  prekeys, or also the old way while a sibling whose forward secrecy hasn't loaded has said so.

## Circles: a new key when someone is put out

Taking part (`CircleKeys.enabled`) and making a new key (`CircleKeys.makes`, checked in `Circles.rotateKey`) are both
on, `makes` since 0.13.13 (2026-12-04).

### Switching it on

Making a key locks every build from before taking part out of that circle at its first removal, and that can't be
undone for a circle. So, in steps:

1. **Every device takes part, none makes a key** (2026-11-26, `enabled` on, `makes` off). Devices that update hold
   inboxes and can take and read a key the day one is made. Nothing changes for anyone meanwhile. Tested:
   `test/circle_keys_test.dart`, "a device that doesn't make keys changes nothing at a ban, and still takes and reads a
   key a device that does made".
2. **Close the gaps for chat and calls** (2026-11-28, done):
   - *A brand-new device sealing with the seed's key.* Every new key is named in the manifest too (`ke`, signed by the
     owner or an admin, published right after the boxes; `CircleManifest.keyEpoch`). A device can't see a circle's
     spaces without its manifest, so one that has heard no header yet (no kept `rk`, nobody to answer a sync) still
     knows a key exists that it lacks (`CircleKeys.hint`), seals nothing, and asks. A key made on a device that knows
     only the manifest's number goes past it.
   - *Call setup.* A circle voice space's call signalling (`VoiceSession`: who is in the call, offers, answers, ways to
     connect) is sealed like its chat, under the newest key with the purpose `call`. While this device lacks the key it
     says nothing in the call and asks; when the key comes it says who it is again and offers every member a new
     connection, as on coming back to the room.
   - *Packets under an old key taken forever.* See "Nothing under an older key is taken" below.

   Tested in `test/circle_keys_test.dart` (the tests after "GMFB-26, step 2").
3. **Switch `makes` on** once nearly every device has updated past step 1 (Matt's call: it is the moment older builds
   stop reading a circle that bans someone). Done in 0.13.13 (2026-12-04; Matt: "switch on next release").
4. **Files spaces** under epochs (D10, 2026-12-06): built behind `CircleKeys.files`, off at first, **on** since
   2026-12-06 (Matt: "Turn them on"). See "Files spaces" below.

### Epochs

When the owner or an admin **bans** (`removeMember`) or **kicks** (`kickMember`) someone, their device does this:

1. Publishes the manifest saying so, sealed under the current key, so the person's own app still sees it and leaves.
2. Makes a random 32-byte key for epoch `e + 1` and signs a header:
   `"ghost-circle epoch v1|seed|epoch|commit|by|byKey|at"`, where `commit = HMAC(key, "ghost-circle commit v1|seed|epoch")`.
   Members believe a header only if it is signed by the owner or an admin of the circle (`CircleManifest.canSign`).
3. Seals the key separately to each eligible member's devices (see "Inboxes" below):
   `HKDF(salt = Circle.key, ikm = ECDH(one-off, inbox), info = "ghost-circle box v1|seed|epoch|commit|id|device")`, then AES-GCM.
   Since 2026-12-06, to an inbox that says an ML-KEM key, an ML-KEM secret joins the ECDH one ("ghost-circle box
   pq1", docs/POST_QUANTUM.md, "Circles"). The person put out gets no box.
4. Says it in the circle's room (`rk`, then `kb` for every 200 boxes or about 50 KB of them). The relay keeps these
   messages for devices that come in later.

From then on, the circle's spaces' chat and reactions (and the room's `was`) are sealed under
`HKDF(salt = epoch key, ikm = the seed's own key for that room, info = "ghost-circle epoch v1|purpose|epoch")`, laid
out like this:

```
[3: "GE1"][4: epoch, big-endian][4: commit's first 4 bytes][12: nonce][AES-256-GCM output][16: tag]
```

The additional data is the 11-byte head plus `|purpose` ("circle" for the room, "space" for a space's chat). The seed
alone opens nothing sealed after a change. A key from one epoch opens nothing from a later one. Members keep every
epoch key they've held, so earlier messages still open.

- **The circle's own business stays under the seed's key:** its manifest, `sync?`, joins, inboxes, boxes and asks.
  A member who is behind on the key must still hear the circle change, be told they were put out, and say they came
  back. Otherwise they would wait on a key nobody gives them. So someone put out can still read the manifest: the
  circle's name, its spaces and roles. They can't read what is said in its spaces.
- **Never under an older key.** A device that knows of a newer epoch than it holds a key for (or knows the circle
  has epochs but holds none) seals nothing in the circle's spaces. It doesn't use an older key, and it doesn't use the
  seed's. It keeps what it would have said, at most 100 items, saved with the space so a restart doesn't lose them,
  and asks for the key. Reactions wait as reactions. Everything goes as soon as nothing newer is lacking, whatever
  caused that. Meanwhile the space shows "Waiting for the circle's new key".
- **Nothing under an older key is taken** (`CircleKeys.stale`). Once a device knows of an epoch, what comes under the
  seed's key or an older epoch's is dropped in a space's chat and a call, and in the circle's room for what the newest
  key covers (`was`). Whoever was put out holds the seed and every key before the change, and could otherwise go on
  writing into the circle's spaces and setting up its calls with a changed app. The room still takes what it keeps
  under the seed's key on purpose (its manifest, inboxes, boxes, asking, joins, `out`), each signed or saying nothing
  secret. For **2 minutes** after a device learns of a newer epoch (`graceAfterChange`, on its own clock, in memory only)
  older packets are still taken: what members said before they heard of the change was on its way. The relay doesn't
  stamp room packets with a time, so "said before the change" can't be told from the packet itself; what members said
  before it comes back under the newest key when a device asks for what it missed.
- **Unreadable packets wait.** A packet under an epoch this device doesn't hold is kept (the newest 200 per room). The
  circle's room asks for the key, and the packet is opened when the key comes.
- **Headers are judged as they're taken.** A header carries the admin list generation (`gv`) its signer could sign
  under, signed in. A device takes a new header only if its signer may change the circle now. Once taken, a header
  stays believed until a newer epoch supersedes it, even if its signer later stops being an admin. Dropping it would
  make the device fall back to an older key, or the seed's, which the person put out holds. When the owner demotes an
  admin who made the newest key, the owner makes a new one, so members who come later (and won't take the demoted
  admin's header) aren't stuck. Any epoch up to `0xffff0000` is recorded as known, so a device far behind knows it
  lacks the newest and seals nothing. Higher epochs are refused, because the field is 32 bits.
- **Two admins at once.** If two believed headers name the newest epoch with different keys, the lower commitment
  wins. Only the device that made the losing header changes the key again, after a random wait of 0.3 to 2.3 seconds,
  if it's still split then, and once per epoch. Another device of the same identity didn't make it, so it doesn't.

### Inboxes, and coming in later

- Every member's device has a random inbox key pair for circle keys. It is kept in the secret store and isn't made
  from the recovery words. The device announces it in each circle's room as `ik`, signed by its identity, with
  `idOf(key) == from`.
- **A new inbox every week** (`CircleKeys.renewInbox`, `inboxRenewEvery`; Matt, 2026-12-05, "Yes, B4 next"). Whoever
  copies a device holds its inbox, so every key a circle makes afterwards would be boxed to them too, for as long as
  the device keeps that inbox. Until 2026-12-05 that meant until it signed out. Now a device makes a new inbox once
  the one it holds is 7 days old. It checks as circles start (before any room is joined) and every 6 hours, and says
  the new inbox in every circle's room at once, to be kept by the relay whenever it last was. Members keep inboxes by
  `id:device`, so the new one takes the old one's place, and a key made after they hear it is boxed only to the new
  one. The inbox put away is kept for 38 days (`inboxKeepFor`: as long as a prekey, the relay's month of a room and a
  week's margin), so a box sealed to it by an admin who hadn't heard yet, or kept by the relay, still opens. A box is
  tried with the inbox held first, then those put away, newest first. An inbox kept by a build from before has no
  time with it and is counted from the update, so devices don't all make a new one the same day. Signing out drops
  every inbox. Nothing changes on the wire, so builds from before seal to whatever inbox they last heard, which is
  kept long enough.
- The inbox is said to be kept by the relay at most once a day per circle, and again as soon as it is new. Otherwise it is said live, so the room's
  300 kept packets don't fill with inboxes. At most 8 inboxes are kept for one id.
- A device that knows of a newer epoch than it holds a key for asks with `k?`, its inbox and `ke` (the newest epoch it
  holds). It learns of newer epochs from kept `rk` and `kb` messages, from a packet it can't open, or from a header
  hint (below). A device that holds the keys answers with a `kb` box for **every** epoch after `ke`, oldest first, so
  a device that was away through several changes reads each. Answers are timed the same way as manifest answers: the
  lowest id goes first, and the others wait a step and drop out if they hear the answer. A device that was asked while
  it lacked the key too answers once it has it, staggered the same way. Each device's `k?` is answered at most every
  10 seconds.
- **A kicked member who comes back** is handed only epochs whose header was made after they said they came back. If
  there are none, the owner or an admin makes a new key, which they're in. So nothing said while they were out opens
  for them. Their return is visible to everyone, and a `joined` prompts a header hint, so they know to ask.
- `sync?` now carries `ke`, the newest epoch the asker holds. A device holding a newer one replies with just the
  signed header. That tells the asker to ask, even after the relay's kept messages have expired.
- **Who may be given the key** (`Circles.mayHaveKey`): the owner, admins, the identity's own devices, and anyone the
  circle has seen openly: anyone noted in its members list, or whose join was heard. They must also not be banned,
  and not kicked since they last said they came in. When each member last came in is kept on the device
  (`circles_last_join`), so this survives a restart. Someone who slips into the room with its token and is never
  seen (a banned member under a new key, for instance) is not given the key. To get it, they have to come in the way
  anyone does, and every member is told about that.
- A box is believed only if its key matches the commitment in a header the owner or an admin signed. So a removed
  member can't hand out a key of their own to people who'd then post under it. They can still replay real headers.
  Cancelling pending answers needs a header signed by the owner or an admin, from someone who may hold the key.
- **A banned member who comes back through the link** can't read the manifest that names them, because it is sealed
  under a key they aren't given. So the owner's or an admin's device answers their `sync?` with `out`: a statement,
  signed by that device and valid for 10 minutes, that this id is banned. Their app leaves, as it did before.
- `inbox`, `rk`, `kb`, `k?` and `out` are sealed with the seed's key, because a device without the newest key has to be able
  to read them. They contain only public keys, signatures and boxes.

### A new key each week

Matt, 2026-12-05, of the gap "Keys heal after a device is broken into": "Yes, B5 next". Behind
`CircleKeys.renews`, built off and staged as `makes` was, and **on** since 2026-12-06 (Matt: "Turn on B5"). It needs
`makes` on too, and an owner's or admin's device online with the circle's room open: a circle whose owner and admins
are all away gets its new key when one of them next comes. Code: `CircleKeys.renewDue`, `CircleKeys.noteSaid`,
`Circles.lookRenewKeys`, with HangoutRoom noting messages. Tests: `test/circle_keys_test.dart`, "a new key each week".

Every 30 minutes, the device of a circle's owner or an admin, with the circle's room open, looks whether the circle is
due a new key:

- **Something has been said under the newest key since it was made.** That means a message sent from this device, or
  heard as it came, in one of the circle's spaces (`noteSaid`). It doesn't mean what a space says of itself (catching
  up, presence, typing) or a message read again from what the relay kept. Nobody gains from a new key in a quiet
  circle, and without this every circle would cost a new key a week. When a message was last said is kept with the
  keys, written at most once an hour.
- **The newest key is old enough** (`renewEveryFor`, by the number of member devices whose inboxes it has heard):
  7 days up to 1,000 devices, 14 days up to 10,000, and 30 days past that (until post-quantum boxes, 2026-12-06, it
  was 7 days up to 2,000). A circle that has never had a key of its own gets its first once something is said.
- **It is this device's turn.** The owner and admins in the room are taken in order of their ids, an hour apart
  (`renewTurn`). Each device of one identity is a further part of half an hour behind, by its device name. So
  usually one makes the key and the others hear it before their turn. Two who make one at once settle it as any two
  do: the lower commitment wins, and the device that made the other changes it again (`shouldChangeAgain`,
  `onSplit`). Nothing is made while two keys of one epoch are being settled.

The new key goes out exactly as a ban's does (`Circles.rotateKey`): boxes for every member device it may hand the key
to, in `rk` and `kb` messages the relay keeps, and the new epoch named in the manifest (`ke`). So everything about
coming in later applies unchanged:

- a device that was away asks with `k?` as it comes, and is handed every epoch after its own;
- a brand-new device learns of the key from the manifest and asks;
- what a member writes while it lacks the key waits for it.

**Cost.** One box for each member device: about 1,700 bytes as JSON where it is post-quantum (an inbox that says an
ML-KEM key, up to 2,000 devices; docs/POST_QUANTUM.md, "Circles"), about 250 on P-256 alone (a build from before, a
device set to Standard, or past 2,000 devices). Measured on 2026-12-06:

- **On the relay:** 1,000 member devices post-quantum are about 1.7 MB in 35 kept messages a week (250 KB in 6 on
  P-256 alone). 2,000 are about 3.4 MB in 70 every two weeks; 10,000, on P-256, about 2.4 MB in 50 every two weeks.
  All of it fits a room's month of 5,000 packets or 32 MB. Circles past 1,000 devices get a new key less often, as
  above: weekly for them would be some 7 MB a month.
- **On the admin's device:** each box is an EC key made and multiplied, and an ML-KEM encapsulation where it is
  post-quantum (the app's Rust core where it is there, about 10 µs; Dart elsewhere, 1 to 3 ms). They are made on an
  isolate of their own (`runAside`), not the screens', so 2,000 boxes take a few seconds in the background.
- **On members' devices:** one box opened each, and a new manifest.

**Builds from before `enabled`** (2026-11-26) can't read anything under an epoch's key. With `renews` on, they stop
reading every circle where anything is said within about a week, not only the circles that ban someone: what is said
there after the first new key reaches them as nothing, and what they write, sealed with the seed's key alone, is
dropped by everyone else from two minutes after the change (see "Nothing under an older key is taken"). Once they update, they ask and are given the keys
and read on from there; what was said under keys from while they were behind is read only as far as the relay still
keeps it (a month). This is why it shipped off, and why switching it on was Matt's call. A build from after `enabled`
without `renews` (0.13.x before this was switched on) takes the new keys like any other and never makes one on the
schedule.

### Renew this circle's key

Matt, 2026-12-06, of the gap "Keys heal after a device is broken into" (B6, "Start any remaining work now"). A circle's
owner and its admins have **Renew this circle's key** on the circle's Overview (`CircleRenewKeySection`,
lib/ui/circles/circle_settings.dart; an admin whose roles don't let them change the circle sees the Overview for it).
Pressed, it makes a new key at once with the schedule's own machinery (`Circles.renewKeyNow`, which runs `rotateKey`):
handed sealed to each member's device that may have it (`mayHaveKey`), named in the manifest, and one at a time per
circle, shared with the schedule (`renewingKey`). It is **not** behind `CircleKeys.renews`: a press always makes one,
on any build that makes keys (`CircleKeys.makes`). Use it after a member's device was lost or taken, or whenever the
owner wants a copy of an old key to stop reading. Messages from before stay readable to members, who keep every epoch
key they held. Builds from before `enabled` stop reading the circle until they update, as at a ban. Tests:
`test/circle_keys_test.dart` ("the owner renews the key with a press"), `test/circle_settings_test.dart` ("renew this
circle's key", right to left in ar, fa, he and ur).

### Files spaces

Matt, 2026-12-06, of the gap "Keys heal after a device is broken into" (D10, "Start any remaining work now"). A Files
space's log holds an entry for each file, sealed, and each file's own key (32 random bytes, with the eight bytes of its
nonces) and its small picture travel in that entry; the file's chunks are sealed under its own key (lib/net/file_seal.dart).
So whoever opens the entries opens the files. Until now the entries were sealed with the space's files key alone, made
from the seed, which someone put out still holds.

- **Writing** (`FilesStore._sealEntry`): in a circle's Files space with `CircleKeys.files` on, an entry (an add, a
  rename, a move, a removal, a roster) is sealed like the space's chat, under the circle's newest key held, for the
  purpose `files`, from the space's files key (`CircleKeys.seal`). A circle with no key yet, or the switch off: the old
  way. Where a newer key is known than this device holds, nothing is sealed under an older one: it asks for the key and
  the write waits as for a relay away ("Waiting for keys…"), then goes by itself.
- **Reading** (`FilesStore._openEntry`), on every build with this, switch on or off: under whichever of the circle's
  keys the entry names, old ones too, or the old way. Members keep every epoch key they held, and are handed all of
  them when they ask, from the first after the newest they hold (unless they were kicked and came back), so files
  from before a new key stay readable, thumbnails with them. A device that was boxed a new key before it ever asked
  holds that one and not the ones before it, and reads the entries under those only once it is handed them. An entry under a key this device doesn't hold, where the circle's signed manifest names a newer
  key than it holds, stops the reading there (`FilesSpace.waitingForKey`): the list kept is shown, and the log is read on
  from that entry once the key comes (`CircleKeys.taken`). An entry under a key no signed manifest names is skipped as
  one that doesn't open, so nobody who holds the seed can stop every device's list with one.
- **Not changed:** the relay's room and token for the files are still made from the seed, so someone put out still
  reaches the log and the sealed chunks, sees how many files and how big, and can download what they can't open. What
  they can't do is open an entry written after a key they weren't handed, so they learn neither the names nor the keys of
  files added after. Writing is judged by the roster, as before. Chat files (a file sent in a space's chat) carry their
  key in the chat message, already under the epoch key. A space not in a circle, a blend's, and your own drive are as
  before.

**On since 2026-12-06** (Matt: "Turn them on"), built off first. **What builds from before lose:** a build from
before 0.13.23 can't open an entry under an epoch's key, so in a circle's Files space it stops seeing files added (and
renames, moves and removals made) by updated devices once the circle has a key; files from before stay listed and
open, and it sees the rest once it updates. What it uploads itself is still sealed the old way and still read by every
build. Tests: `test/files_space_test.dart`, "in a circle, under its keys".

### History from devices, signed by each writer

Matt, 2026-12-11: "start on the per-message author signatures". What a space's chat says under a key since changed
reaches a device that comes in after the change only from another device: the relay's kept packets under the old key
are dropped as stale, and a history answer (`hist`, then `votes`, `reacts` and `dels`) is sealed under the newest.
The relay says who sent the answer, not who wrote what is in it, so since 0.13.61 (0aed7901, after the live suite's
forgery of the owner's words) an answer was taken only for its sender's own entries. Everyone else's, and so
everything said before a change that the relay no longer kept, was lost to a newcomer, and in a blend the catch-up
after a split key (`_keySettled`) brought only the answerer's own.

Since then every message, edit, deletion, vote and reaction is signed by whoever said it, with their device's net key
(`NetSigner`), and the signature (`sl`: their 33-byte key, then the 64-byte signature, in base64) goes with it and is
kept with it (lib/voice/space_seals.dart). The SDK signs the same packets in another form
under `sg` (uplink-sdk, PROTOCOL.md); its `sg` is passed over here, and a deletion goes with that signature as well as its
seal, since the SDK's chat takes what was written with it away for nothing less. What is signed starts with words naming it and its version, then the
space's chat room (`VoiceChannel.chatRoom`, the same under every key), then who:

| What | Signed bytes after `uplink-space <kind> v1\n`, the room and who said it |
| --- | --- |
| A message (`msg`) | The SHA-256 of its fields but its words, in canonical JSON (id, time, name, thread, files, sticker, voice, poll, note, reply, blend circle, receipt, cards); then the SHA-256 of its words and mentions |
| An edit (`edit`) | The message's id, the edit's time, the SHA-256 of the new words and mentions |
| A deletion (`del`) | The message's id |
| A vote (`vote`) | The poll's id, the time, the answers chosen |
| A reaction (`react`) | The message's id, the emoji, on or off, the time |

Strings go as two bytes of length and their UTF-8, times as eight bytes. `test/space_seals_vectors.json` pins every
layout. An edited message carries the hash of the words its own signature covers (`sh`) and the edit's signature
(`se`), so a device can hand it on as it now reads.

Each is signed as it goes rather than as it is said: what waits for the relay or for the circle's key waits as before,
and is signed when it goes. A key held in Dart (a computer's) signs at once; a phone's, in its keystore, is waited
for, and what is being signed is kept with the space's other things until it has gone, so that a restart meanwhile
signs it again.

- **A history answer** (`HangoutRoom._heardHistory`): the sender's own person's entries are taken on its word, as
  ever. Anyone else's only where its signature holds for the writer it names (`NetCrypto.idOf` of the key in it is
  that writer), and where edited, the edit's signature too, by the same person; then the checks a live one gets (their
  role may write there, not banned, not put out of the circle, may post in a read-only space). A deletion is taken
  only where whoever signed it may delete that message: its writer, the owner, or a role above it with Manage
  messages. Unsigned entries of anyone else's are passed over as before. A device hands on only what it can: its own
  person's, and anyone else's signed whole. A message taken away is not taken again when it comes again, from a device
  that hadn't had the deletion yet or from the relay's kept copy.
- **Live**, what comes is still taken on the relay's word who sent it, since a build from before signs nothing. A
  signature that is there and doesn't hold drops it: a message is taken out once its signature is checked, and an
  edit, a deletion, a vote or a reaction is taken only once it is.
- **Why it can't be moved.** The room is in every signature, so nothing signed in one space passes in another; a
  message's thread, time and id are in its own, so it can't be moved or dated again; an edit's id and time are in its,
  so an older edit can't be passed off as newer or put on another message.
- **Checking** is P-256 in Dart, about 3 ms a signature (`P256`, lib/voice/p256_check.dart, against pointycastle's 12),
  more than a few at once on an isolate of their own; in a browser, the browser's own WebCrypto
  (lib/voice/seal_check_web.dart), as Dart compiled to JavaScript takes hundreds of milliseconds a signature.
  Signing is the device's own net key (`netSign`), and in a browser the browser's own too: pointycastle compiled to
  JavaScript held the page still for some 190 ms at each thing said, WebCrypto takes about one. The check was run over
  Wycheproof's 260 cases for P-256 with SHA-256 (none differed) and is held to pointycastle's in
  `test/space_seals_test.dart`.
- **Builds from before** read none of it: the fields are ones they pass over, a vote's and a reaction's signatures go
  in maps of their own beside them (`vs`, `rs`), and `dels` is a kind they have no case for.
- **What it costs:** a signature is proof anyone can check. A member who shows someone a message with its signature shows
  that its writer's key signed it, where before there was only the member's word for it. One-to-one messages carry no
  such signature.
- **Not covered:** messages kept from before (no signature) stay shown where they are and are handed on by nobody but
  their writer. A deletion from a build before has no signature: it is kept by whoever took it, so that the message
  isn't taken again, but not handed on. A signed one reaches a device that was away only from a device that took it
  signed, and only where the answer names it: a member who leaves one out can't be caught at it. The SDK doesn't speak
  in a circle's spaces yet; when it does, the vectors are what it signs by. Tests: `test/space_seals_test.dart`,
  `test/hangout_test.dart` ("signed history"), `test/circle_keys_test.dart` ("what was said under an older key"),
  `test/live/circles_messages_live_test.dart`.

### Mixed versions in circles

- A build from before keeps sealing with the seed's keys. Newer builds open what it sends until the circle's key first
  changes; after that (past the 2 minutes) they **drop** it in spaces and calls, as they would anything under the seed.
- After a change, a build from before **can't read** what newer builds post in the circle's room or its spaces'
  chat, can't be heard in them, and can't set up a call with newer builds. Once it updates, it asks and is given the key. Messages the relay kept (7 days, 300 per room) then open when
  it next joins the room.
- Browser guests in a circle space (`site/join`) don't know about epochs, so after a change they can't read the
  space's chat.

## What is protected, and what is NOT

**Protected:**

- **Messages between friends, and copies between an account's own devices, sealed with forward secrecy,** against
  someone who recorded them and later gets the account's recovery words, its backup and password, or its identity
  key. Those are not enough to open them, ever. This holds for every envelope kind that goes through the switchboard,
  including friend requests, texts, calls being set up and groups of friends.
- **The same messages against someone who later takes the device,** once the prekey they were sealed to has been
  deleted. That happens at most 38 days after the prekey was made, and the prekey was made at most 6 hours before the
  message in an ongoing conversation.
- **Passive healing, for friends only.** Someone who copied a device's secrets, and then only records traffic (the
  relay, or someone who has broken into it), loses the ability to read new messages between friends once the device
  has made a new prekey (within 6 hours of talking) and its friends have heard of it. This doesn't hold for circles, or for anyone
  who uses what they copied to sign in as a device: see "Not protected".
- **Circles: someone put out.** A ban or kick gives the circle a new key the person put out isn't handed, so with a
  changed app they read nothing said in its spaces after it (see "Circles: a new key when someone is put out").
- **Replays** of forward-secret packets are acknowledged but not delivered again, even across restarts, while the
  packet is among the newest 5,000 opened or its prekey still exists. After that its prekey is gone, so it can't be
  opened at all.

**Not protected:**

- **Anything stored on a device.** Your message history is kept on your devices. Whoever takes a device reads what's
  stored there, forward secrecy or not. Forward secrecy protects traffic that was recorded, not your history.
- **Traffic recorded before this release,** and anything sealed the old way. That includes:
  - the old-sealed copy sent for up to a week to an account (yours included) with a device whose Keychain wasn't
    unlocked yet (it said so with `nofs`); copies stop once it offers a prekey. Anyone who recorded the old copy can
    open it with the long-term key. Until 2026-12-20 a build from before on the account gets such a copy too (D9);
  - everything to and from an account whose only devices are builds from before, and what those builds send;
  - acknowledgements and `fsk` (which hold no content);
  - data texts (SMS route).
- **Active attacks after long-term secrets leak.** With an account's identity key, an attacker can seal messages as
  that account and offer their own prekeys, which makes them a man in the middle from then on. Forward secrecy is
  about the past. It doesn't stop impersonation in the future. Safety numbers are still how you check.
- **Who talks to whom, when, and how much.** A forward-secret packet also shows how many devices it was sealed for,
  and their device ids. The relay already knows those from the hello.
- **Encrypted texts with a phone number** (`E2e.kt`, the "Send my key" encryption for SMS) are a separate system and
  are unchanged.
- **Someone who copied a device and signs in as one.** Every device holds the account's recovery words and identity
  key. With them, someone can sign in to the relay's hub as one more device of the identity and offer prekeys of their
  own, which friends then seal to, and nothing heals. Since 2026-12-05 the account's other devices warn of a device
  that offers them prekeys and isn't on the account's list (see "A device that isn't on your list"). Only a new
  identity shuts such a device out.
- **Circles heal only partly after a device is copied.** A copy holds every key the circle had, and the device's
  inbox as it was then. A new inbox is made each week (see "Inboxes"), so a key made after the members hear the new
  one is closed to the copy. With `CircleKeys.renews` on (since 2026-12-06), a new key comes within about a week of
  talk while an owner or admin is online (see "A new key each week"), so a copy reads a circle for at most about two
  weeks: until its inbox is made anew, then the next key after that. A quiet circle, or one whose owner and admins
  are away, gets no new key until talk resumes and one of them comes, and an owner or admin can make one at once
  (Renew this circle's key). Before it was on, a new key was made only when someone was put out or that button was
  pressed. And someone who uses the copied identity to say an inbox of their
  own is handed keys like any device of the member's.
- **Circles are not forward secret.** Members keep every epoch key they held, and a stolen member's device opens
  every epoch it held. A new key keeps a copy out of what comes after it, not out of what came before.
- **Leaving a circle doesn't change its key.** Leaving can't be told apart from going offline, and anyone who keeps
  the link can come back.
- **A banned member can still see the circle's traffic:** who is in its rooms, and when and how much is said. They can
  also come back openly under a new identity through the link, if they still have it. Members see them join, and
  can ban them again. Links themselves can't be revoked yet.
- **Not covered in a circle:** files in its Files spaces until the circle has its first key, and those a build from
  before 0.13.23 uploads (see "Files spaces"). Spaces that aren't in a circle are also not covered. For these, the seed is still the key. (Its voice spaces' call signalling is covered since 2026-11-28; call audio and video
  were already sealed per call by WebRTC.)
- **The 2 minutes after a change:** someone put out can still write under the old key in that window, to devices that
  learned of the change within it.
- **A member the circle has never seen** come in or write is not given the key until they do.
- **The manifest** (name, spaces, roles) is readable by someone put out, as above.
- **A device holding a manifest from before the change** (and no kept `rk`, and nobody answering its sync) seals with
  the seed's key, because it can't know better. A device gets the newest manifest as it comes into the circle, so this
  is a device that was away through the change with nobody else online when it came back.

## A computer paired with a phone

The Mac's link to an Android phone has its own sealing (docs/desktop.md, "Sealing"). Each connection was already
forward secret, but the pairing's key never changed, so a copy of it let someone pass for the Mac until the two were
paired again. Since D7 (Matt, 2026-12-06) each connection makes the key the next one is made under, and both keep it:
a copy taken before stops working once the real Mac has connected again (docs/desktop.md, "A new key each
connection"; `DeskLinks`, `lib/desktop/link/session.dart`).

## A device that isn't on your list

Matt, 2026-12-05, of the gap "Keys heal after a device is broken into": "Start with A1". Code:
`lib/account/strangers.dart`; tests: `test/strangers_test.dart`.

Every device of an account holds its recovery words and identity key, so whoever copies one can sign in to the hub as
another device of the identity, under a device name they make up. The hub checks only the identity's signature, and
friends believe a prekey that came in an envelope sealed with the pair's key, so they seal to it too. The account's list
(Settings › Me › Signed in on these devices) never shows such a device: only an app that lists itself is on it.

The account's own devices can see some of this. Copies of conversations between them carry the sending device's
prekey, by its name on the hub (`ForwardSecrecy.targets` of the account's own id). Since GMFB-53 the list says each
device's hub name too (`h`, `AccountDevice.hub`). So each device that keeps the words (not a browser) compares the two,
every 30 minutes. It asks the relay for the list only when a device it has heard from isn't on the list it already
has, and at most once an hour. It warns of a device that:

- isn't on the list, isn't the computer linked to this phone, and wasn't marked as the person's own. A linked computer
  that took on the phone's identity and isn't signed in to the account sends copies like any device, so it says its hub
  name in each handover (`hd`, lib/friends/handover.dart);
- was first heard from at least 6 hours ago. A device signing in lists itself well before then;
- has offered a newer prekey since (each device makes one every 6 hours as it talks). It is still in use, where a reinstalled device's old
  name makes no more. Names unheard for 30 days are let go.

Listed devices without a hub name (listed by a build from before GMFB-53) could be any of those heard from. As many of
them as there are cover as many devices heard from, and nothing is said of those. Each device lists itself again with
its hub name as it starts (`Account.check`), so these go away.

What the person sees: a notification on Android ("A device that isn't on your list is using your account"); in
Settings › Me, a row saying it, above "Signed in on these devices"; and on that page, a "Not on your list" section,
where each device can be marked "It's mine". The page says that removing a device doesn't shut out someone who holds
the keys.

What it can't see: a copied device that never sends a copy to its own account offers the account's devices no prekey,
so it is never heard from here. Only the relay's hub knows every device signed in under an identity
(`relay/lib/hub.dart`, `_here`). Having the hub tell an identity's devices which devices are signed in under it would
close that, but it needs a relay change.

**On the relay, stage 1** (A3, 2026-12-06; relay c0d67d1, pushed and deployed to the box on Matt's word: "Push and
deploy A3", "Yes, push A3"; the other eight official relays still run the build before it). The hub notices a connection sending packets under a name whose account here lists its
devices' hub names, from a device name the list doesn't have, and writes it to its log once a day (the first 8 hex
digits of the name and device, and a count), keeping the last 1,000 in memory (`Hub.unlistedDevices`). It refuses
nothing. It sees what the app can't: a copy that never writes to its own account. Later stages, each a relay deploy:
tell the account's devices, then refuse a device not on the list, for names with an account only, once builds that
don't say their hub name are gone (relay/README.md, "Devices not on their account's list").

## A friend's new device

Matt, 2026-12-06, of the gap "Keys heal after a device is broken into": "Yes, A2 next". Code:
`lib/friends/friend_devices.dart`, `ForwardSecrecy.onDevice` and `onUnnamedOld`, the line in `lib/ui/thread.dart`
(`_withDeviceLines`, `_deviceLine`); tests: `test/friend_devices_test.dart`.

The list check above sees a copied device only where it sends copies to its own account. Its friends see it however
it is used: to read anything they send, it has to offer them a prekey under its own device name. So each app keeps the
device names every friend's account has offered prekeys under (up to 24 an account, the first seen longest ago going
first), and when one not seen before appears it puts a quiet line in that friend's conversation: "Maya's account has a
new device", as WhatsApp says a security code changed. Lines for one account within a day are folded into one ("… has
2 new devices"). Where the conversation has a safety number (a friend by number, whose phones exchanged keys by text),
the line also says "Press to compare the safety number" and opens it. The safety number covers the phones' keys, which
a copied device holds too, so comparing shows who is on the other end, not which devices they use.

It says nothing:

- in the first day after an account is first heard from here. That includes the first day of this build: every device
  a friend uses is taken as theirs then. A friend just added, or just updated to forward secrecy, has all their devices
  seen in that day;
- for a device that may be one of a build from before forward secrecy, updated. Where the account had, within 7 days,
  a device sending the old way that couldn't say its name (`sawOld` with no device), the new name is held, and said
  only if a device still sends the old way with no name after it. A device that said its name while it couldn't yet
  (`nofs`) is the same name later, so it isn't new;
- for a device restored from the backup of one of the account's own. Such a device makes a new name (`Net.start`,
  `_restoredHere`) and, for 30 days, says in every prekey which device it took the place of (`r`, `FsBundle.replaces`,
  kept as `hub_device_was`). A copy could claim the same, so it is held too, and said if the device it names offers a
  newer prekey after (still in use, so the new one was added beside it).

Held devices are let go unsaid after 7 days. A reinstall without a backup has a new name and nothing to say it replaces
another, so it is said: to the app it is a new device. The line is kept on this device (`friend_devices` in the app's
choices), not in the conversation's messages, and drawn where it falls among them.

What it can't see: a copied device that its friends never hear from (it only reads what the relay holds for the
account, or talks to nobody) offers them no prekey. A thief who keeps the victim's own device name instead of a new one
is that device to everyone, and nothing here tells the two apart.

## Compatibility rules (summary)

| Sender | Receiver | What happens |
| --- | --- | --- |
| New | Old build | Old sealing. Our prekey goes in `f`, which the old build ignores |
| Old build | New | Old sealing, accepted as always |
| New | New, prekey heard within 7 days | Forward-secret sealing for every device of theirs heard from |
| New | New, one of their devices quiet 7 to 38 days | Sealed for their other devices; it answers with `fsk` and a fresh prekey if it comes back, and is forgotten at 7 days by the sender |
| New | An account with a device that said `nofs` in the last 7 days | Forward-secret packet plus an old-sealed copy for that device |
| New | An account with a build from before beside newer devices | Forward-secret packet only; the old build reads nothing new until it updates (from 2026-12-20, D9) |
| Any | Acknowledgements and `fsk` | Old sealing, with the prekey |
| Any | Over data texts (SMS) | Old sealing, nothing added |
| Circle, new, epoch held | Circle, old build | Old build can't read it until it updates and is given the key |
| Circle, old build | Circle, new, no epoch known | Seed's key, accepted |
| Circle, old build | Circle, new, epoch known | Dropped in spaces and calls, 2 minutes after the device learned of it |

**Relay:** nothing is needed. Prekeys travel inside sealed envelopes, and circle keys travel in the circle's room as
kept packets. A relay that knows nothing about this carries all of it. One optional relay change is written and
tested (`relay/lib/hub.dart`, `relay/test/devices_test.dart`) but not deployed: a packet a device sends to its own
name while nobody else of it is online is kept for the account's other devices, not handed back to that device. It
saves passed-on packets from bouncing back. The app works without it.

## Not built yet

- One-time prekeys (per-message deletion on the receiving side), or a ratchet per pair of devices. Both would shorten
  the 38-day window for a stolen device. The multi-device hand-off would need to change for either one.
- Rotating a circle's seed and links, so a banned member can't come back through an old link.
- Epochs for browser guests.
- Scheduled circle rotation (`CircleKeys.renews`, on) doesn't count calls with no messages in a space as talk, and
  needs an owner or admin online.
- A way to see, in Settings, which friends' devices get forward-secret messages.
