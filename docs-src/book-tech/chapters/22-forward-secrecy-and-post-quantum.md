# 6. Forward secrecy and post-quantum

Sealing a message is the easy part. The hard question is what happens later: when a device is stolen, when recovery words leak, when a computer that can break today's curves is finally built. This chapter is about time. It explains how Uplink makes recorded traffic useless to someone who gets the long-term keys afterwards, and how it adds a second, quantum-resistant key beside the first so the same holds against a future machine.

## The shape of it

The forward-secret seal has three layers of key, each shorter-lived than the one above:

```
  pair key (from both identities, lasts as long as the friendship)
     |  used only as a salt: proves who sent it
     v
  prekey of each recipient device (random, 6 hours current, deleted at 38 days)
     |  ECDH with ...
     v
  one-off key pair (made for this packet, forgotten as soon as it is sealed)
     |  HKDF -> wrapping key, one per recipient device
     v
  content key (random 32 bytes) --AES-256-GCM--> the envelope
```

To open a packet you need either the one-off private key, which was never stored, or the recipient device's prekey, which is deleted after 38 days. The recovery words and the identity key give neither.

> **Key idea.** Forward secrecy here means: keys that open messages are random, live on one device, are never backed up, and are deleted on a schedule. Nothing that can be recovered from your words can open a recorded packet.

## Why it was needed

Before forward secrecy shipped in November 2026, a packet to a friend was sealed with the pair key alone, which comes from the two accounts' long-term keys, and copies between your own devices with a key from your recovery words. So anyone who kept the packets (a relay operator, someone who broke into a relay, anyone watching its traffic) and later learned an account's words could open everything that account had ever sent or received, back to the first message.

The design was written against four attackers:[^1]

1. One who **records traffic** through the relay.
2. One who **later gets long-term secrets**: the words, the backup and its password, the identity key, or a device and everything on it at that moment.
3. One who **is an active relay**: it can drop, delay, reorder and replay packets, but can't connect as an identity without its key.
4. For circles, **a removed member** with a changed app, who keeps every key they were ever given.

It does not try to stop malware running on a device while it is in use, someone reading your screen, or the network learning who talks to whom.

## Prekeys

Each device makes its own P-256 key pair, called a **prekey**. It is random, kept in the device's secret store (the Keychain on Apple devices, Android's protected vault), never put in the account backup, and can't be worked out from the recovery words.

| Rule | Value | Why |
|---|---|---|
| A new prekey | every **6 hours**, and only as the device sends something | a copied device's secrets stop working within hours; a sleeping device makes none |
| Others seal to a prekey | while it is less than **7 days** old | a quiet device is not sealed to forever |
| A prekey's private half is deleted | **38 days** after it was made | 7 days of use, plus the relay's longest hold of 30 days, plus a day of margin |
| A prekey dated in the future | refused if more than a day ahead | a bad clock can't pin a key in place |
| Devices remembered per account | up to 8 | the ones heard from longest ago go first |

At one prekey every 6 hours kept for 38 days, a device holds at most about 153 prekeys, around 240 bytes each with its post-quantum seed: under 37 KB in the secret store.[^2]

### How a prekey is offered

No server hands out prekeys. Each device puts its newest one inside every envelope it seals: its device name, the prekey's id, the public key and the time it was made. Because the offer arrives inside an envelope only that friend could have sealed, it needs no signature and no directory. A relay that knows nothing of forward secrecy carries it unchanged.

A new prekey is written to the secret store before it is used or offered. If the write fails, nothing changes.

> **Why it's built this way.** A server that hands out keys is a server that can hand out the wrong ones. Carrying prekeys inside messages the friend already authenticates means the relay never has a say in which key you seal to.

## Sealing for every device

One Uplink account is one identity on several devices, and the relay hands a packet for that identity to every device connected under it, or keeps it for whichever comes first. That rules out a classic per-device ratchet such as Signal's Double Ratchet: the packet must open on whichever device of the account gets it. So each packet carries one wrapped key per recipient device.

1. Make a fresh P-256 key pair for this one packet.
2. Make a random 32-byte content key and seal the envelope with AES-256-GCM under it.
3. For each of the recipient's devices with a usable prekey, compute ECDH between the one-off key and that prekey, then derive a wrapping key with HKDF-SHA256, salted with the pair key, over a label naming the sender, the recipient, the device, the prekey and the one-off public key. Seal the content key under it.
4. Forget the one-off private key.

```
  [1: number of devices, n][33: one-off public key]
  n x [16: device name][4: prekey id][60: content key sealed (12 nonce, 32, 16 tag)]
  [the envelope sealed under the content key: 12 nonce, bytes, 16 tag]
```

The envelope's additional data covers everything before it, plus the sender and recipient, so entries can't be added, removed or swapped. Copies to your own other devices use exactly the same scheme, with the account's own name on both ends and the words' key as the salt.

Each packet stands alone. There is no chain of state to fall out of step, so lost and out-of-order packets need no special handling.

### What it costs in time

Each elliptic-curve operation takes a few milliseconds in the app's Dart code; sealing for three devices takes about 20 ms, against about 0.06 ms for the pair seal. So sealing and opening run on one long-lived background worker, not on the thread that draws the screens. Jobs go through it in order. Each has 5 seconds; if the worker dies, waiting jobs are failed, the next one starts a new worker, and a failed job is retried on the main thread so the queue never sticks.

## When a device can't open a packet

Devices come and go, so a packet will sometimes reach a device it wasn't sealed for: a new device, one back after a week away, or one whose prekey is gone. The device doesn't acknowledge it. It does two things instead:

1. **Asks for a resend.** It sends back a small key-request envelope carrying its prekey, at most every 10 minutes per peer. The sender keeps every sealed envelope that hasn't been acknowledged for 5 minutes (up to 200) and, on such a request, seals them again for the new set of devices. A call ring older than its 35-second ringing time is not resent.
2. **Passes it to a sibling.** It forwards the packet, still sealed, to its own account's name, so another device of the account can open it. This is tightly limited: only if the packet names some other device, each packet once (remembered across restarts), never a packet already passed on, at most 3 bounces, and at most 256 KB per 10 minutes.

### Falling back to the older seal

Some devices can't take part, and the rules make sure they are reached without weakening everyone else:

| Situation | What is sent |
|---|---|
| The friend has never offered a prekey | the pair seal, with our prekey inside so their answer brings theirs |
| One of their devices is quiet past 7 days | sealed for their other devices only; the quiet one asks when it returns |
| A device's secret store can't be read yet (an iPhone before its first unlock) | it says so; for 7 days, or until it offers a prekey, an extra pair-sealed copy goes beside the forward-secret packet |
| A device on a build from before forward secrecy, beside newer devices | from 20 December 2026 (UTC), nothing new; until then a pair-sealed copy |
| Data texts over SMS | always the pair seal, with nothing added, so a ring fits one text |

Pair-sealed packets are always accepted on receipt, so one old device or a stale prekey never loses messages.

> **Careful.** While an account has a device that receives pair-sealed copies, anyone who later takes either side's long-term keys can read those copies. The cut-off on 20 December 2026 exists to end that: a device that old must update to read anything new.

## What forward secrecy protects

| Protected | Not protected |
|---|---|
| Recorded messages, friend requests, call setup and groups of friends, against someone who later gets the words, backup, password or identity key | Your message history on the device: whoever has your unlocked phone can scroll it |
| The same against someone who later takes the device, once the prekey is deleted (at most 38 days after it was made, and it was current for at most 6 hours) | Anything sealed the old way: acknowledgements, key requests, data texts, copies for devices that can't do forward secrecy |
| Passive healing: a copier who only records loses new messages once the device has rotated its prekey and friends have heard | Someone who uses a copied identity to sign in as a device: they can offer their own prekeys (chapter after next) |
| Replays, across restarts | Who talks to whom, when, how much, and how many devices each packet was sealed for |

> **Not yet.** One-time prekeys (deleted on first use) or a ratchet per pair of devices would shorten the 38-day window for a stolen device. Both would need the multi-device design to change, and neither is built.

## Post-quantum: the threat

Every key Uplink agrees comes from P-256. A large enough quantum computer running Shor's algorithm could work out a P-256 private key from its public half. None exists, but traffic can be recorded now and opened later. Forward secrecy doesn't help here: both the one-off key and the prekey are P-256, and both public halves are in the packet or were offered in one.

**ML-KEM** (FIPS 203, NIST's standard since August 2024, derived from CRYSTALS-Kyber) is a key encapsulation mechanism built on module lattices, which no known quantum algorithm breaks. Uplink uses **ML-KEM-768**, the parameter set Signal, Apple's iMessage, Chrome and Cloudflare chose, at about AES-192's strength.

> **Key idea.** Hybrid, not instead. ML-KEM is new, and new schemes have broken before. So it goes beside P-256: each message key comes from both secrets together, and opening needs both. A flaw in ML-KEM leaves today's protection as it is; a quantum computer breaking P-256 still faces ML-KEM.

## Post-quantum: how it fits

Post-quantum adds one thing to each device's entry in the forward-secret seal.

- **Each prekey has an ML-KEM-768 key pair beside it**, made with it from a 64-byte seed kept beside the prekey's private half, and deleted with it.
- **Sealing**: for each device, ML-KEM encapsulation to that device's key gives a 1,088-byte ciphertext and a 32-byte secret. The wrapping key is HKDF-SHA256 over the ECDH secret and the ML-KEM secret joined together, salted with the pair key, with the ciphertext's SHA-256 in the label.
- **Opening**: decapsulation, then the same unwrapping. A changed ciphertext gives a wrong secret, never an error that could be told apart ("implicit rejection").
- **A fresh encapsulation for every packet.** Nothing is reused, so the hundredth packet is as strong as the first, and nothing extra is kept on the sender's device.

```
  [1: zero][1: scheme = 1, ML-KEM-768 with P-256][1: n][33: one-off public key]
  n x [16: device][4: prekey id][1,088: ML-KEM ciphertext][60: content key sealed]
  [the envelope sealed under the content key]
```

The packet starts with a zero, which no forward-secret packet from before can (it starts with a device count of at least one). An older build reads it as "no devices", drops it, and is never sent one anyway: its devices offer no ML-KEM key.

### When it is used

| Rule | Detail |
|---|---|
| The default | on since 0.13.18; a device that chose Standard in 0.13.17, when it was off by default, stays Standard |
| Either side is enough | used with an account if this device, any device of that account, or any of this device's siblings has it on, in both directions |
| Every device must be able | used only when every recipient device has offered an ML-KEM key with its current prekey |
| It must fit | the packet must still fit the largest route (60 KB) |

The ML-KEM public key (1,184 bytes) is offered with the prekey until every device of the other account says it holds it, then stops until the next prekey.

### Two implementations

The app carries two implementations of ML-KEM-768, held byte for byte to each other and to Go's standard library and OpenSSL:

| Where | Implementation | Time per operation |
|---|---|---|
| Android, Mac, Windows, Linux | Cryspen's **libcrux**, in the app's Rust core; formally verified, constant-time | about 10 microseconds |
| iPhone, browser, older cores | the app's own pure-Dart implementation | about 0.6 to 3 milliseconds |

The Rust side wipes every secret it holds before letting go of it. The Dart side avoids branching on secrets where it can, but makes no constant-time promise; a local attacker timing it closely is outside the design.[^3]

### What it costs

| What | Extra |
|---|---|
| Each message | 1,088 bytes per recipient device, plus 2 |
| A short text to a friend with a phone and a computer | about 0.5 KB grows to 2.7 KB |
| Key offers | about 6 KB a day per friend talked with |
| A hundred messages a day with that friend | about 220 KB a day more |

All of it runs on the background worker, so nothing feels slower.

### What it covers

- **Covered:** messages with friends and groups of friends, friend requests, call setup, the copies your devices send each other, and (since 0.13.25) the handing out of circle keys, which covers a circle's chat, call setup and Files entries.
- **Not covered:** the live sound and picture of calls (DTLS-SRTP's own key exchange), texts over SMS and LoRa, encrypted texts with a phone number, acknowledgements and key requests, and anything stored on a device.
- **Identity** is still proven with P-256 signatures. A future quantum computer could use that only to impersonate someone from then on, not to read what was recorded.

> **Not yet.** A post-quantum identity signature (ML-DSA) for account keys and circle manifests, headers and inboxes is not built. Signal and Apple have made the same choice so far.

## In short

- Each device makes a random prekey every 6 hours and deletes it at 38 days; recovery words can't recreate it.
- Each packet gets a one-off key and a content key wrapped once per recipient device, with the pair key as salt to prove the sender.
- Devices that can't open a packet ask for a resend and pass it to a sibling; old builds lose access after 20 December 2026 rather than weaken everyone.
- Post-quantum adds an ML-KEM-768 secret beside every ECDH secret, on by default, at about 1.1 KB per device per message.
- Neither protects history stored on a device, metadata, or call media.

[^1]: The full design, with its review findings, is in the repository's forward secrecy design note.
[^2]: The rotation was once a day; it was shortened to six hours on 5 December 2026, and the 38-day lifetime was set when the relay's hold grew from 7 to 30 days in 0.13.17.
[^3]: On an Apple M-series Mac, the Dart implementation takes 0.6 to 0.7 ms per operation in the development VM, 1.1 to 1.8 ms in a release build and 2.5 to 3.1 ms in a browser. Sealing a text for two devices went from 7.8 ms to 10.7 ms; P-256 is the slow part.
