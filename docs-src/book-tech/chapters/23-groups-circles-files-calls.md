# 7. Groups, circles, files and calls

A message to one friend is sealed once per device. That doesn't scale to a circle of ten thousand members, a large file, or a live video call. Each of these gets a different design, chosen for its size and its shape. This chapter walks through them: groups of friends, which reuse friends' sealing; circles, which share a key that changes; files, which are sealed in chunks; calls, which use the web's own media encryption; and two smaller links, the paired computer and encrypted texts.

## The shape of it

| What | How it is sealed | Who holds the key | Forward secret? | Post-quantum? |
|---|---|---|---|---|
| Groups of friends | once per member, as a friend's message | each pair of members | yes | yes |
| A circle's chat, calls' setup, Files entries | a shared epoch key, renewed weekly and at every removal | every member device still in | no | the key's hand-out, yes |
| A file | its own random key, in 256 KiB chunks | whoever holds its description | as its description | as its description |
| Call sound and video | DTLS-SRTP, keys agreed per call | the devices in the call | per call | no |
| Paired computer link | per-connection keys, a new link key each time | the phone and the computer | yes | no |
| Encrypted texts over SMS | the two phones' SMS keys | the two phones | no | no |

> **Architecture.** Nothing in this table is new cryptography. Every row is the same three building blocks (P-256 agreement, HKDF, AES-256-GCM) arranged for a different size, or a standard protocol (DTLS-SRTP) used as browsers use it.

## Groups of friends

A group of friends is small (fifty members at most) and lives on its members' devices: a name, members and admins. It is not a group text, and nothing in it ever goes as an MMS.

Each message to a group goes as **one envelope to each other member**, sealed exactly as a message to a friend is: forward secret, post-quantum where it is in use. Two members who aren't friends still share a pair key, because each has the other's public key from the group's membership list, which came from an admin.

Membership travels as a "state" envelope from an admin: the name, the members with their keys, the admins, and a counter that goes up with each change. A device takes a state only from an admin of the group as it holds it, and only one with a higher counter. A device not yet in the group takes one only from a friend who is an admin of it, so nobody can be put in a group by a stranger.

> **Note.** The trust model is plain: a member is whoever an admin says they are. Safety numbers between members who aren't friends are not part of groups.

## Circles: a key the members share

A circle can have thousands of members. Sealing every message for every device would be slow and huge, so its members share a key. The interesting part is how that key changes.

### The seed and the epochs

Every circle has a **seed**, a random secret carried in its invite link. From the seed come the relay room's name and the token to join it, and a base key. Before circle keys came in (devices took part from 26 November 2026, and keys have been made at bans since 0.13.13 on 4 December), everything in a circle was sealed with keys from the seed alone, which meant a banned member who kept the seed could go on reading with a changed app.

Now the seed only gets you in the door. What is said in the circle is sealed under an **epoch key**: 32 random bytes, numbered, made by an owner or admin.

```
  seed (in the link) --> room name, room token, base key
                             |
  epoch key n (random) ------+--HKDF(purpose, n)--> key for "space" chat
                                                --> key for "call" setup
                                                --> key for "files" entries
                                                --> key for the room's own chat

  sealed message:  [3: "GE1"][4: epoch number][4: first bytes of commitment]
                   [12: nonce][AES-256-GCM output][16: tag]
```

The additional data is the 11-byte head plus the purpose, so a message for a space can't be replayed as one for a call. A key from one epoch opens nothing from another. Members keep every epoch key they have held, so old messages stay readable.

### Making a new key

When it is time (a ban or kick, the weekly schedule, or an admin's press), an owner's or admin's device:

1. Makes a random 32-byte key for the next epoch and a **commitment** to it: an HMAC under the key over the seed and epoch number.
2. Signs a **header** naming the circle, the epoch, the commitment, who made it, when, and which generation of the admin list they signed under. Members believe a header only if the circle's owner or a current admin signed it.
3. Seals the key separately to each eligible member device's **inbox** (below) in a **box**: ECDH between a one-off key and the inbox, HKDF salted with the circle's base key over a label naming the circle, epoch, commitment, member and device, then AES-GCM. Where the inbox offers an ML-KEM key, an ML-KEM secret joins the ECDH one.
4. Posts the header and the boxes in the circle's room, up to 200 boxes or about 50 KB per message. The relay keeps these for devices that come in later.
5. Names the new epoch in the circle's signed manifest, so a brand-new device knows a key exists that it lacks.

A box is believed only if its key matches the commitment in a signed header, so a removed member can't hand out a key of their own.

### Inboxes

Each member device holds a random **inbox** key pair for receiving circle keys, kept in its secret store and not made from the recovery words. It announces the inbox in each circle's room, signed by its identity. Every week the device makes a new inbox and announces it; the old one is kept 38 days so boxes already on their way still open.

> **Why it's built this way.** Whoever copies a device holds its inbox, and every key boxed to that inbox afterwards would open for them too. Renewing the inbox weekly means a copy stops receiving new circle keys soon after, without anyone noticing the theft.

### When a new key is made

| Trigger | When | Who |
|---|---|---|
| Ban or kick | at once | the owner's or admin's device that did it |
| Schedule | once the newest key is old enough **and** something has been said under it | an owner's or admin's device online with the circle open, checked every 30 minutes, taking turns an hour apart |
| Press | at once, from the circle's settings | an owner or admin |

The schedule's age depends on size, because every new key costs one box per member device:

| Member devices | New key every |
|---|---|
| up to 1,000 | 7 days |
| up to 10,000 | 14 days |
| more | 30 days |

A quiet circle gets no new key: nobody gains from one. If two admins make a key for the same epoch at once, the lower commitment wins, and only the device that made the other one makes yet another, after a random wait of 0.3 to 2.3 seconds.

### Rules that keep a removed member out

- **Never seal under an older key.** A device that knows a newer epoch exists than it holds seals nothing in the circle's spaces. It keeps up to 100 items waiting, asks for the key, and sends them once it arrives. The space shows that it is waiting for the circle's new key.
- **Never accept an older key.** Once a device knows of an epoch, chat and call setup under the seed's key or an older epoch are dropped, after a grace of **2 minutes** for messages already on their way. The relay adds no timestamp to room packets, so "said before the change" can't be told from the packet itself.
- **Unreadable packets wait.** A packet under an epoch the device doesn't hold yet is kept (the newest 200 per room) and opened when the key comes.
- **Who may be given the key.** The owner, admins, the identity's own devices, and anyone the circle has openly seen join, who is not banned and not kicked since they last came in. Someone who slips into the room with the token and is never seen is not handed a key. A kicked member who returns gets only keys made after they came back.
- **A banned member who returns through the link** is answered with a statement, signed by an admin's device and valid for 10 minutes, that they are banned, and their app leaves.

The circle's own business (its manifest, joins, inboxes, boxes, requests for keys) stays under the seed's key on purpose, because a device that is behind must still be able to hear that it was removed, or ask for a key. So a removed member can still read the circle's name, spaces and roles, but not what is said in them.

### Post-quantum boxes

Everything in a circle is symmetric except one step: handing an epoch key to each device, which used P-256. Someone who recorded the room could, on the day P-256 falls, open every box and read everything. So since 6 December 2026, each inbox carries an ML-KEM-768 key beside it (signed by the identity, so nobody can attach their own ML-KEM key to someone else's inbox), and boxes to it are hybrid.

| Circle size | Boxes |
|---|---|
| up to 2,000 member devices | hybrid, about 1,700 bytes each |
| more | P-256 alone, about 250 bytes each |

A device on an older build or set to Standard gets a P-256 box in the same change, so nobody loses access; but one such device is enough to expose that epoch's key to a future quantum attacker.[^1]

### What circles don't protect

> **Careful.** Circles are not forward secret. Members keep every epoch key they held, so a stolen member's device opens everything said while it was in. A new key keeps a copy out of what comes *after*, never what came before.

- A copy of a member's device reads the circle for at most about two weeks while talk goes on and an admin is online: until its inbox is renewed, then the next key after that.
- Leaving doesn't change the key: leaving can't be told apart from going offline, and anyone with the link can come back.
- A banned member can still see the circle's traffic (who is in its rooms, when and how much is said) and can rejoin under a new identity through an old link, openly; members see it and can ban again. Links can't be revoked yet.
- Browser guests in a circle space don't know about epochs, so after the first new key they can't read the chat.

## Files

### Sealing a file

Every file, wherever it is shared, is sealed the same way:

1. A random 32-byte key and 8 random bytes of nonce prefix, for this file alone.
2. The file is cut into **256 KiB chunks**, each sealed with AES-256-GCM.
3. Each chunk's nonce is the 8-byte prefix followed by the chunk's 4-byte number: never the same twice under one key.
4. Each chunk's additional data is a fixed label, the file's id, the chunk's number and whether it is the last.

```
  chunk i:  nonce = [8: file prefix][4: i]
            aad   = label | file id | i | last?
            data  = [up to 256 KiB sealed][16: tag]
```

Chunks can't be swapped, reordered or a file cut short without opening failing. Chunks also let a file go up and come down piece by piece, resume after a dropped connection, and be fetched from the middle.

> **Key idea.** The file's key travels in its *description*, not with the file. Whoever can open the description can open the file. So the security of a file is the security of wherever its description is kept.

### Where descriptions live

| Place | Description sealed with |
|---|---|
| A file sent in a chat | the chat message itself: forward secret and post-quantum between friends, the epoch key in a circle |
| A Files space in a circle | the circle's newest epoch key, purpose "files" (since 6 December 2026) |
| A Files space outside a circle | a key from the space's seed |
| My files | keys from the recovery words |

In a circle, a member removed after a new key can't open entries written after it, so they learn neither the names nor the keys of files added later. But the relay room and token for a Files space still come from the seed, so they can still reach the log, see how many files there are and how big, and download sealed chunks they can't open.

> **Not yet.** A Files space outside a circle, and a circle's Files space before its first epoch key, are sealed with the seed alone: anyone who once held the seed reads them for good.

## Calls

A call is a stream, not a message, so it uses WebRTC, the technology browsers use for video calls.

```
  setup (offers, answers, ways to connect)       media (sound, video)
  sealed like any message:                       DTLS-SRTP, keys per call:
    friends: forward secret + post-quantum
    circles: epoch key, purpose "call"
       |                                              |
       v                                              v
     relay (passes sealed envelopes)          relay's TURN server (passes sealed media)
                                              or, friends only: device to device
```

- **Media** is sealed by WebRTC's DTLS-SRTP, with keys agreed fresh for each call between the devices in it. The relay's TURN server passes packets it can't open.
- **Setup** is an ordinary sealed message. In a circle's voice space it is sealed under the epoch key; a device lacking the newest key says nothing in the call until it gets it.
- **Relay first.** Every call starts through the relay's TURN server alone, with short-lived credentials the relay hands out when a room is joined. Such a connection asks no STUN server anything, the relay's own included.
- **Direct only with friends.** Only between friends, with Direct on, and only after the relay path failed, may a call go device to device. Then the friend's device learns your network address. Anyone else, including people in a circle's voice space, only ever reaches you through the relay.
- **No third parties.** The app's built-in list of public STUN servers is empty. To find a direct path it asks only the relay's own call server.

> **Not yet.** Call media is not post-quantum: its key exchange is the WebRTC library's. Calls with no messages also don't count as "talk" for a circle's weekly key renewal.

## The paired computer

A computer paired with an Android phone (to show its texts) has its own link, sealed on the local network as much as through the relay:

1. Each connection starts with a hello each way: which pairing (a name that says nothing of its key), a fresh random number, and a throwaway public key.
2. Two keys, one per direction, come from the link key, both random numbers and the throwaway keys' agreement.
3. Each frame is AES-256-GCM with a counter as its nonce, never sent. A frame repeated, dropped, reordered or changed doesn't open, and the connection ends. (A relay replaying "send this text" would otherwise text someone twice.)
4. The first sealed frame each way is "ready", proving each side holds the key.

Since 6 December 2026 each connection also makes the key the next connection uses, by HKDF over the old key and this connection's secret, and both sides keep it in a careful order so a dropped connection never strands either. A copy of the link key taken earlier stops working the next time the real computer connects.

## Encrypted texts over SMS

On Android, texts with another Uplink user can be sealed whatever carries them. One phone sends its key in a single text; the other person accepts it. From then on, texts between those two phones are sealed. The phone's private key is kept encrypted under a key in the Android Keystore, which never leaves the phone's secure hardware. Sealed texts are stored sealed in Android's SMS database and opened as they are shown.

A different key arriving from someone already exchanged with puts the conversation back to "pending": nothing is sealed to a new key until the person accepts it, since a new key is what someone in the middle would send too. A 30-digit safety number checks it.

| Sealed | Not sealed |
|---|---|
| texts with that one person | group texts, picture and voice messages (MMS), and who you text and when, which the carrier still sees |

## In short

- Groups of friends reuse friends' sealing, one envelope per member, so they are forward secret and post-quantum.
- Circles share an epoch key, made anew at every removal and weekly where people talk, handed out in signed, boxed, post-quantum form; they heal after a copy but are not forward secret.
- Files are sealed in 256 KiB chunks under their own key; the key lives in a description sealed wherever the file was shared.
- Calls are DTLS-SRTP, start through the relay, and go direct only with a friend; their setup is sealed like a message.
- The paired computer's link changes its key every connection; encrypted texts protect words, not who or when.

[^1]: At 1,000 member devices a post-quantum key change is about 1.7 MB in some 35 messages the relay keeps, against about 250 KB on P-256 alone. Past 2,000 devices, post-quantum boxes for 10,000 would be about 17 MB, more than the relay keeps of a room.
