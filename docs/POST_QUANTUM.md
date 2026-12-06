# Post-quantum encryption: ML-KEM-768 beside P-256

Matt, 2026-12-05: "Design it and offer it in settings as an encryption method explain the extra cost", after a review
of modern standards ranked post-quantum key exchange first (the Website session, 2026-12-04). This file is the design:
what is added to forward secrecy (docs/FORWARD_SECRECY.md), what it protects, what it costs, the wire format, and how
it works with builds from before.

Code: `lib/net/ml_kem.dart` (ML-KEM-768, FIPS 203, in Dart), `native/p2p/src/mlkem.rs` and `lib/net/ml_kem_native.dart`
(the same in the app's Rust core, Cryspen's libcrux, used wherever the core is there), `lib/net/forward_secrecy.dart` (the hybrid sealing, the offers),
`lib/net/switchboard.dart` (when a packet is sealed which way), `lib/net/net.dart` (the kept choice),
`lib/ui/post_quantum.dart` (Settings › Security › Encryption method). Tests: `test/ml_kem_test.dart` (against Go's crypto/mlkem,
with vectors `tool/ml_kem_vectors.go` writes to `test/vectors/ml_kem_768.json`, and OpenSSL run live),
`test/forward_secrecy_test.dart` (its "post-quantum" group), `test/post_quantum_test.dart` (the setting),
`test/ml_kem_native_test.dart` (the core held to the Dart one byte for byte, run with `GHOST_P2P_LIB` naming a built core).

## Why

Every key Uplink agrees today comes from P-256 (ECDH). A quantum computer large enough to run Shor's algorithm would
work out a P-256 private key from its public half, and so open anything sealed under a key agreed that way. None
exists, but traffic can be **recorded now and opened later** ("harvest now, decrypt later"). The relay's operator,
someone who breaks into it, or anyone who can see its traffic could keep today's packets for that day. Forward
secrecy doesn't help: the one-off key and the prekey are both P-256, and both public halves are in the packet or were
offered in one.

ML-KEM (FIPS 203, NIST's standard since August 2024, from CRYSTALS-Kyber) is a key encapsulation mechanism built on
module lattices, which no known quantum algorithm breaks. ML-KEM-768 is the parameter set Signal (PQXDH, SPQR),
Apple (iMessage PQ3), Chrome and Cloudflare (X25519MLKEM768 in TLS) chose: about AES-192's strength.

**Hybrid, not instead.** ML-KEM is new, and new schemes and their implementations have broken before. So it goes
beside P-256, never in its place: each message key comes from both secrets together, and opening it needs both. A
flaw in ML-KEM leaves today's protection as it is; a quantum computer breaking P-256 still faces ML-KEM.

## What changes

Forward secrecy already seals each packet under a key made for it alone: for each of the recipient's devices, ECDH of
a one-off key with that device's prekey, through HKDF, wraps a random content key (docs/FORWARD_SECRECY.md, "Sealing
a packet"). Post-quantum adds one thing to each device's entry:

- **Each prekey has an ML-KEM-768 key pair beside it**, made with it from a 64-byte seed kept in the secret store with
  the prekey's private half, and deleted with it (`ForwardSecrecy.keepFor` after it was made). It is never in the
  account's backup. A prekey from a build before this gets one the first time this build loads, kept before it is ever
  offered.
- **Sealing a packet**, for each device: ML-KEM.Encaps to that device's ML-KEM key gives a 1,088-byte ciphertext and a
  32-byte secret. The entry's wrapping key is HKDF-SHA256 of the ECDH secret and the ML-KEM secret together:

      HKDF-SHA256(salt: the pair's key,
                  ikm:  ECDH(one-off, prekey) || ML-KEM secret,
                  info: "ghost fs pq1 wrap" | from | to | device | prekey | one-off public | SHA-256(ML-KEM ciphertext))

  The ciphertext's hash is in `info`, and the whole header (ciphertexts included) is the body's additional data, so
  no ciphertext can be swapped without the entry failing. A fresh encapsulation for every packet: nothing is
  reused, so each packet is as strong as the first, and nothing extra is kept.
- **Opening**: ML-KEM.Decaps with the prekey's ML-KEM key (implicit rejection: a changed ciphertext gives a wrong
  secret, never an error that could be told apart), then the same unwrapping as before.

The ML-KEM key goes nowhere a P-256 prekey doesn't: it travels inside sealed envelopes (`Envelope.fs`), so the relay
needs nothing new, and a relay that knows nothing of this carries it.

## When it is used

A device's choice: **Settings › Security › Encryption method**, Standard or Post-quantum. Kept on the device (`fs_pq`).
**Post-quantum is the default since 0.13.18** (Matt, 2026-12-05: "Yes make it the default"): nothing kept means
Post-quantum (`Net.postQuantumIn`), `off` means Standard. In 0.13.17 it was off until chosen, and choosing Standard
there kept `off`, so such a device stays Standard; one that never chose moves to Post-quantum. Since one side's choice
covers both directions (below), Standard saves data only with friends who chose Standard too.

- A device set to Post-quantum says so (`w`) in what it offers everyone.
- A device does post-quantum with an account (a friend's, or its own for copies to its siblings) when **it** is set to
  it, **or any device of that account** says it is, **or any of its own sibling devices** does. So one person turning
  it on is enough for messages both ways between them, and one device of an account turning it on is enough for all
  of that account's devices.
- Doing post-quantum with an account, a device offers its ML-KEM key in what it sends there (`q`), until every device
  of that account it knows of has said it holds it (`h`: the prekeys whose ML-KEM keys a device holds). Then it stops
  sending the key: a new prekey (every 6 hours since 2026-12-05; it was each day) is offered once more the same way.
- A packet is sealed post-quantum when the device does post-quantum with that account **and every device of theirs it
  seals for has offered an ML-KEM key with its current prekey**, and the packet still fits the largest route that
  carries forward-secret packets (60 KB). Otherwise it goes forward secret as before. A device of theirs still on a
  build from before keeps everything to that account on P-256 alone, so that it can open it.

## What it costs

Measured against a forward-secret packet as before:

| What | Extra bytes | How often |
| --- | --- | --- |
| A packet sealed post-quantum | 1,088 for each device it is sealed for, and 2 | every message, call setup, and copy to your own devices |
| The ML-KEM key offered | 1,587 (1,184 bytes, base64 in the envelope) | in what a device sends an account until all its devices hold it: about once every 6 hours per friend that is talked with |
| Saying which keys are held, and the choice | about 34 for two devices | in what goes to accounts it is used with |

Measured on 2026-12-05, whole packets as the relay carries them:

| A text of | Devices sealed for | Standard | Post-quantum | With a key offer |
| --- | --- | --- | --- | --- |
| 38 characters | 1 | 392 B | 1,516 B (+1,124) | 3,103 B |
| 38 characters | 2 | 472 B | 2,684 B (+2,212) | 4,271 B |
| 280 characters | 2 | 714 B | 2,926 B (+2,212) | 4,513 B |

So a short text to a friend with a phone and a computer goes from about 0.5 KB to 2.7 KB, and its copy to your own
other device grows by 1.1 KB. Still far below the relay's 60 KB. A hundred messages a day with such a friend come to
about 220 KB a day more, and the key offered with each new prekey about 6 KB (four a day, each until held).
Messages the relay keeps for a device that is away are bigger by the same amount.

Time: one ML-KEM encapsulation for each device sealed for, one decapsulation to open, and one key generation every 6 hours.
On a computer and on Android the app's Rust core does it (libcrux, native/p2p/README.md): about 10 µs each on an
Apple M5, a hundred times as quick as Dart, so the added time is lost beside P-256's. Where the core isn't there (a
browser, an iPhone, whose app carries no core yet) the Dart one does it: on an M-series Mac each takes 0.6 to 0.7 ms
in Dart's VM, 1.1 to 1.8 ms compiled ahead of time as release builds are, and 2.5 to 3.1 ms in a browser; sealing a
text for two devices in Dart went from 7.8 ms (P-256 is the slow part) to 10.7 ms. Either way all of it runs on the
worker isolate, away from the screen, so nothing is slower to the eye.

Texts over SMS and LoRa never carry forward-secret packets (they are sealed the old way, to stay small), so they are
unchanged and not covered.

## What is protected, and what is NOT

**Protected,** once both ends have this build and one has it on:

- Messages between friends, and copies between an account's own devices, against someone who records them now and
  can break P-256 later. Everything that goes forward secret today: texts, friend requests, calls being set up,
  groups of friends.

**Not protected:**

- **Who says they are who** is still P-256: the account's identity key and the pair's key. A quantum computer in
  the future can't use that to read what was recorded; it could only pretend to be someone from then on, which is
  the same "active attacks" limit docs/FORWARD_SECRECY.md lists. (Signal and Apple have made the same choice so far.)
- **Circles.** Their keys are handed out under P-256 (`lib/circles/circle_keys.dart`) and their spaces are sealed with
  seeds' keys. A later step.
- **Calls' sound and video** go by WebRTC's own DTLS-SRTP, whose key exchange is the WebRTC library's.
- **Files spaces and file links** keep their own keys; a file's key sent in a message is covered with that message.
- **Texts over SMS and LoRa**, encrypted texts with a phone number (`E2e.kt`), acknowledgements and `fsk` (old
  sealing, nothing in them to keep secret).
- **Anything stored on a device**, as before.
- **The first message to someone**, before their devices have offered an ML-KEM key, goes as before. So does
  everything to an account with a device on a build from before.
- **Timing, where the Dart one is used.** In the Rust core (a computer, Android) libcrux is formally verified to
  branch on no secret and read memory by none. Dart and JavaScript make no such promise, so in a browser and on an
  iPhone the Dart one avoids branches on secrets where it can (the decapsulation check, its choice of secret) but a
  local attacker timing it closely is outside this design, as for the rest of the app's cryptography there.

## Wire format

The ML-KEM key, held keys and choice go in the prekey offer already in every sealed envelope (`Envelope.fs`), as
optional fields a build from before ignores:

    {"d": device, "p": prekey, "k": P-256 public, "m": made,
     "q": ML-KEM-768 encapsulation key, base64 (1,184 bytes),   only while it is being offered
     "h": [prekey names, 8 hex digits each],                       only to accounts post-quantum is used with
     "w": 1}                                                       only from a device set to Post-quantum

A post-quantum packet keeps Packet flag 4. Its last field starts with a zero, which no forward-secret packet from
before can (it starts with how many devices, at least one):

    [1: 0][1: scheme, 1 = ML-KEM-768 with P-256][1: how many devices, n][33: the one-off public key]
    n × [16: the device's name][4: its prekey's name][1,088: the ML-KEM ciphertext][60: the content key, sealed]
    [the envelope, sealed with the content key: 12 nonce, the bytes, 16 tag]

The wrapping's additional data is "ghost fs pq1 key"; the body's is "ghost fs pq1" | from | to | every byte before it.
A build from before reads the zero as no devices, takes the packet as bad, and drops it without answering. It is
never sent one: its devices offer no ML-KEM key.

## Compatibility

| Sender | Receiver | What happens |
| --- | --- | --- |
| This build, Post-quantum used | This build, every device's ML-KEM key held | Post-quantum packet |
| This build, Post-quantum used | An account with a device on a build from before | Forward secret, P-256 alone, as before |
| This build, Standard everywhere | This build | Forward secret as before; no ML-KEM key offered, nothing added |
| Build from before | This build | As before |
| Any | SMS, LoRa, acknowledgements, `fsk` | Old sealing, as before |

## Choices made, and what was left for later

- **A fresh encapsulation for every packet** rather than one per prekey reused across packets (which would make
  messages after the first about as small as before). Reuse needs each device to confirm it got the first one, or a
  lost packet makes every later one unreadable, and it leaves a secret on the sender's device that a stolen device
  would give up. Fresh each time is stateless and as strong for the hundredth packet as for the first, at 1.1 KB a
  device. If the size matters later, a per-prekey secret with confirmation in `h` is the way, and this format can
  carry it under a new scheme number.
- **On by default from 0.13.18.** Hybrid sealing can't be weaker than P-256 alone, so the default only trades size
  (about 1.1 KB more for each device sealed for) and new code carrying every message, for protection against
  harvest-now-decrypt-later. 0.13.17 shipped it off to be tried first; Matt chose the default the same day. A device
  set to Standard keeps it, and builds from before 0.13.17 are still never sent a post-quantum packet.
- **ML-KEM-768,** not 512 (smaller, the AES-128 level) or 1024 (the AES-256 level, 1,568-byte ciphertexts): what the
  rest of the field chose, and the level NIST recommends for general use.
- **libcrux in the Rust core, our own Dart beside it.** The Dart one was written first, as `fast_gcm.dart` is, so it
  runs the same everywhere, the browser included; checked byte for byte against Go's standard library and OpenSSL 3.6.
  Then (Matt, 2026-12-05: "write the dart implementation for native MLKEM") the work went to the core where it is
  there: formally verified, constant time and a hundred times as quick, at about 115 KB of library. The Dart one stays
  for a browser, an iPhone and a core from before, and as the reference the core is held to.
- **Not yet:** circles (their key hand-out could carry ML-KEM the same way), a post-quantum identity signature
  (ML-DSA) for account keys, and the per-prekey reuse above.
