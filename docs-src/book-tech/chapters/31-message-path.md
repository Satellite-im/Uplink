# 9. A message's path, in bytes

This chapter follows one direct message between two friends who added each other by username. It starts with the shape of the machinery, then goes through what each layer adds and why, then what happens when things go wrong: a route that fails, an answer that never comes, a copy that arrives twice.

## The layers

Four layers stand between the composer and the network. Each knows only the one below it.

```
   composer
      |  words
   conversation layer      keeps the row, sends again until answered
      |  envelope
   switchboard             seals, picks a route, waits for an answer
      |  packet
   route                   relay, Direct, local network, SMS, LoRa
      |  frame
   network                 WebSocket to the relay (usually)
```

- The **conversation layer** owns the row in the chat, its tick, and the promise to send again until the friend's app answers.
- The **switchboard** seals, tries the routes in order and waits briefly for an answer; for arrivals it joins, opens, drops copies, answers and passes on.
- A **route** carries already-sealed bytes and nothing else. For the relay, it rides one long-lived WebSocket.

> **Architecture.** The interface between the switchboard and a route is small: start, stop, "do you reach this person", send, and a stream of what arrived, plus a few traits (the longest packet it carries, how many pieces it will take, whether it costs money, whether it wakes a closed app, how long to wait for an answer). Everything above that line is the same whichever route carries the bytes. Part One introduces the idea; this part shows what it buys.

## Step by step

1. **Send is pressed.** An envelope is made first, so the message has a name and a time, and the row is stored under them.
2. **The switchboard seals it** and wraps it as a packet.
3. **The first route that will take it**, normally the relay, is handed the packet.
4. **The relay answers within moments**: passed on, or kept for someone away.
5. **The friend's app opens it**, stores it once, and answers with an acknowledgement.
6. **The acknowledgement comes back**; the tick turns from sent to delivered.
7. **A copy goes to the sender's other devices** (chapter 32).

## The envelope

An envelope is the unit of meaning. It is small JSON with short keys, so a newer build can add fields and an older one skips what it does not know.

```
envelope
  name        16 hex digits, random, made by the sender
  kind        what it is: text, ack, typing, voice, buddy, group, ...
  at          the sender's clock, in milliseconds
  body        the content, its shape set by the kind
  no-answer   present only when no acknowledgement is wanted
  prekey      the sending device's forward-secrecy offer, where it has one
```

For a text, the body is just the words. The name is eight random bytes written as hex, and it is the most important field: it is how every later step tells copies of one message apart. A message sent again after a lost answer keeps its name, so the other side stores it once.

Some kinds ask for no answer: typing marks, acknowledgements themselves, test pings. Some are marked as *nobody wrote this*: a profile change, a vouch, a receipt, a typing mark. That second mark matters later, when a closed phone decides whether to say "new message".[^1]

> **Key idea.** A message's identity is its envelope's name, chosen once by the sender. Routes, retries, relays and devices may duplicate the bytes as often as they like; the name makes the duplicates harmless.

## Sealing

The switchboard seals every envelope unless it is told not to, and the only thing it ever sends in the clear is a first greeting to someone it holds no key for. Part Two describes the cryptography. In bytes, there are three outcomes:

| Sealing | When | What it adds |
|---|---|---|
| The pair's key, AES-256-GCM | Answers, and any friend with a device that cannot do forward secrecy | a 12-byte nonce and a 16-byte tag |
| Forward secrecy | The friend's devices have offered fresh prekeys | a one-off key wrapped for each of their devices |
| Forward secrecy, post-quantum hybrid | Both sides use it and every device has offered its ML-KEM key | about 1,088 bytes more for each device sealed for |

The switchboard chooses per message. The post-quantum form is used only if the result still fits the largest route that carries big packets. And where one of the friend's devices can only open the older sealing, it sends a second, older-sealed copy beside the forward-secret one; whichever arrives second is dropped by its name.[^2]

> **Note.** A route that carries only small packets (anything of 512 bytes or less: a data text, a LoRa radio packet) is always given the older sealing, without the prekey. The forward-secret form would not fit.

## The packet

A packet is a sealed envelope as a route carries it: one byte of version and flags, the sender's name, then the sealed bytes.

```
whole packet
  [1 byte]   version (high four bits, now 1) and flags (low four)
  [16 bytes] sender's install name
  [rest]     the sealed envelope

flags   1 sealed    2 a piece    4 forward-secret    8 passed on by a sibling device
```

The sender's name is the first 16 bytes of the SHA-256 of their public key. It is the only identifying thing on the outside of the packet, and it names a key, not a person or a number.

A packet too long for a route crosses in pieces. Each piece repeats the first 17 bytes (with the piece flag set) and adds six more:

```
piece
  [1 byte]   version and flags, with "a piece" set
  [16 bytes] sender's install name
  [4 bytes]  which packet, random
  [1 byte]   piece number
  [1 byte]   how many pieces
  [rest]     a slice of the sealed envelope
```

The receiver holds pieces until the last one arrives, in any order. It keeps at most 64 unfinished packets and drops pieces of one that has not finished in ten minutes. That limit exists because SMS is a route anyone can send to, and pieces must not be a way to fill a phone.

## The relay frame

The relay route adds its own five bytes and the recipient's name, then writes the result as one binary WebSocket message:

```
to the relay                          from the relay
  [1]  kind: 1 (or 8, "quiet")          [1]  kind: 1
  [4]  a sequence number                [16] who it is from
  [16] who it is for                    [..] the packet
  [..] the packet
```

So a short text to a friend crosses the internet as roughly: 21 bytes of relay header, 17 bytes of packet header, 28 bytes of sealing (or more with forward secrecy), and the JSON envelope. The relay removes the sequence number and the recipient, and stamps the sender's name from its own record of who signed in on that connection. The receiving switchboard drops any packet whose stamped sender does not match the name inside it.[^3]

Kind 8 is the same as kind 1 to the relay's routing, with one difference: it marks the packet as *nobody wrote this*, so a closed app's check does not count it and an iPhone is not woken for it. The app uses it only with a relay that says it understands it.

## The relay's answer

Every packet sent to the relay is answered on the same connection, matched by its sequence number:

| Answer | Meaning | What the app does |
|---|---|---|
| `ack`, here | Passed to a connected device | Waits for the friend's own acknowledgement |
| `ack`, not here | Kept for a device that is away | Counts it as kept; nothing more is needed |
| `nak` with a reason | Refused | Shows the reason in the conversation; tries the next route |
| nothing in 8 seconds | The relay did not answer | Treated as a failure; tries the next route |

The refusal reasons the app knows include a mailbox that is full, a friend's relay that cannot be reached from this one, a relay that refused it, one that had not yet learnt where this account lives, and a friend who started over with new keys. Each becomes a plain sentence in the conversation.[^4]

## Waiting for the friend's answer

The relay's `ack` says the relay handed the packet on. It does not say the friend's app opened it. For that, the switchboard waits for an envelope of kind `ack` from the friend, carrying the original message's name.

- On a route whose answers come within moments (the relay, Direct, the local network), the switchboard waits **4 seconds** for it.
- If it comes, the delivery is *acknowledged*, and the tick turns to delivered.
- If the relay said *kept*, the friend is away; that is good enough, and nothing is waited for.
- If the relay said *passed* but no answer came in time, the friend's app is probably slow, not gone. The switchboard does not dial anything new for it, but it will use a direct link that is already open.

The receiving side answers **every** copy it gets, even one it has seen before, because the first answer may be the thing that was lost. It passes the message upward only once.

## Trying the next route

When a route fails, refuses, or cannot hold the packet, the switchboard tries the next in order (relay, Direct, local network, SMS, LoRa). Two cases change that walk: an urgent message such as a ringing call keeps going after the relay only *kept* it, so a route that wakes a closed phone gets its turn; and once a route has only kept a packet, Direct is used only over a link already open. Chapter 34 gives the full rules.

## Sending again until answered

The switchboard's own memory is short: it holds what was sent and not yet answered for **5 minutes**, at most 200 envelopes, so it can re-seal and resend when a friend's device says it could not open something (for example, it had not yet heard this device's prekey).

The conversation layer's memory is long. Every message that went out but was not acknowledged is written down with the app's settings, so it survives the app being closed, and it is sent again on a schedule:

| Try | Wait before it |
|---|---|
| 1 | 20 seconds |
| 2 | 40 seconds |
| 3 | 80 seconds |
| 4 | 160 seconds |
| 5 and after | 5 minutes |

The queue is looked at every ten seconds while anything waits, and all of it goes at once whenever a route comes up. A message still unanswered after **three days** is marked as failed. While the relay says a message is waiting for the friend's relay to be reached, the gap between copies is an hour instead of minutes.[^5]

Each resend reuses the original name, words and time, and goes only to the install it first went to. It is never sealed again for a different key, even if the friend's key has since changed.

> **Careful.** A connection that died without closing (a laptop lid just shut, a frozen phone app) can read as connected for up to a minute, and what the relay writes into it is lost. Resending until the friend's own app answers is what makes that safe.

## Telling copies apart

A message can arrive more than once: sent again after a lost answer, carried by two routes at once, passed on by a sibling device, handed over again when a device rejoins a room. Three layers of memory catch it:

1. The switchboard remembers the last **2,000** envelope names it passed upward and drops repeats.
2. Forward secrecy remembers what it opened, across restarts. A replayed forward-secret packet is answered but not passed on.
3. The conversation layer keeps the names of the last **1,000** messages it stored, so a message that comes back after a restart is not stored twice.


## Arrival, in order

On the receiving side, everything every route brings goes through one queue, handled one at a time in arrival order, so a ring, its cancellation and an edit are never reordered. For each packet the switchboard checks the route's stamp against the sender's name, joins pieces, opens it, drops anything unsealed from someone a key is held for, answers it, drops it if its name was seen, and passes it up. If it cannot open a forward-secret packet, it asks the sender for a fresh try (at most every ten minutes per friend) and passes the still-sealed packet to its sibling devices, one of which may hold the right prekey. At most 128 arrivals from the Direct route may wait at once, so a flood from someone's device never holds up the relay's.[^6]

## What the person sees

The row shows a clock until a route takes the message, *sent* once one has, *delivered* once the friend's app answers, and *failed* if no route took it or three days passed without an answer. If no free route is up at all, an Android phone can send the message as an ordinary text instead.

## In short

- A message is an envelope with a random 16-hex-digit name; that name is how every layer recognises copies.
- Sealed, it becomes a packet: 1 byte of version and flags, the sender's 16-byte name, then the sealed bytes; long packets cross in pieces with 6 more bytes each.
- The relay adds a 21-byte header, answers every packet within 8 seconds, and says whether it passed it on or kept it.
- Delivered means the friend's app answered, not that the relay took it; the app resends from 20 seconds up to every 5 minutes, for three days.
- The receiver answers every copy and stores one, through three layers of dedupe.

[^1]: The *nobody wrote this* kinds are a friend's profile, what they are playing, a vouch, a home record, typing, an acknowledgement and a test ping. Anything else counts as written.
[^2]: The forward-secrecy design, including the sizes, is in the repository's FORWARD_SECRECY and POST_QUANTUM design notes, and in Part Two.
[^3]: The relay checks a signature when a device signs in (chapter 32), so it can vouch for which key is on each connection. That is what makes its stamp worth checking.
[^4]: Reasons such as "their relay can't be reached from yours" only arise between relays that pass messages to each other. Part Four describes that network.
[^5]: The relay keeps a packet for someone who is away for up to 30 days, so a resend is not what gets a message to a phone that was off for a week. It is what covers the cases where the relay's own word was wrong or lost.
[^6]: A message that matters is sent again until answered, so dropping an arrival under a flood costs time, not the message.
