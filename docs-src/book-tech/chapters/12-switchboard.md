# 2. The switchboard, routes and envelopes

Every message, receipt, ring and "typing…" Uplink sends between devices goes through one part of the app: the switchboard. It is the network layer's centre, and it is built around a single interchangeable piece, the **route**. This chapter explains how the two fit together, what crosses between devices, and how a route is chosen for each thing sent.

## The shape of it

```
   Features: friends, groups, calls, notes, own-device sync ...
        |  "send this envelope to them"         ^  "this arrived"
        v                                       |
 +---------------------------------------------------------+
 |                     The switchboard                     |
 |  seal -> wrap as packet -> choose route -> wait for ack |
 |  join parts -> open -> drop copies -> answer -> hand up |
 +----+----------+----------+----------+----------+--------+
      |          |          |          |          |
  +---v---+  +---v----+ +---v----+ +---v---+  +---v---+   +--------+
  | Relay |  | Direct | | Local  | |  SMS  |  | LoRa  |   |Own room|
  | (hub) |  | (p2p)  | |network | |       |  |       |   |(named) |
  +-------+  +--------+ +--------+ +-------+  +-------+   +--------+
   tried in this order, each one skipped if it can't carry it
```

Three ideas carry the whole design:

1. **A route only moves bytes.** It never sees what it carries; everything is sealed before a route is handed it.
2. **The switchboard owns the decisions.** Sealing, choosing, falling back, telling copies apart and answering are done once, above every route.
3. **An envelope is the same whichever route carries it.** So a second copy that arrives by another route is recognised by its name and dropped.

> **Why it's built this way.** The goal from the start was a network whose parts could be swapped: Uplink's own relays today, other transports beside them, and room for a more decentralised network later, without anything above the network knowing. Satellite's Warp, the project Uplink grew out of, was built on the same principle of interfaces first.[^1]

## Routes

A route is one way of getting bytes from this install to another. Every route offers the same small set of abilities: start, stop, say whether it can reach a given person right now, take a packet for them, and report what arrived. And every route describes itself with a few traits, which are what the switchboard chooses by:

| Trait | What it means |
|---|---|
| Largest packet | The most bytes it carries in one piece |
| Parts | How many pieces it will carry of a packet too long for one |
| Metered | It may cost the person money (SMS), so only a few kinds of thing may use it |
| Live | What it passes arrives within moments, so an answer can be waited for |
| Wakes | It reaches a phone whose app is closed |
| Answer wait | How long to wait for the other end's answer before trying the next route (4 seconds unless the route says otherwise) |
| Named | It carries only what is sent to it by name, and is never chosen among the others |

The routes Uplink has:

| Route | Largest packet | Character |
|---|---|---|
| **Relay** (the hub) | 60 KB | The fast path; keeps packets for someone who is away; the default first choice |
| **Direct** | 60 KB | Device to device over QUIC with hole punching; only between a person's own devices and their friends'; off until switched on |
| **Local network** | 60 KB | Device to device on one Wi-Fi or wired network, no internet needed; off until switched on |
| **SMS** | 133 bytes, up to 6 parts | Data texts to a port, on Android; metered; reaches a closed app |
| **LoRa** | 200 bytes, up to 6 parts | Through a Meshtastic radio board, where one is set up; last |
| **Own room** | 60 KB | The account's private room on the relay; named, reaching only the account's own devices |

> **Note.** A data text is an SMS addressed to a port rather than to the inbox. Android hands it to the app listening on that port and to no other; it is never written to the phone's messages, so it works whether or not Uplink is the default texting app.[^2]

How each route works on the wire, with its limits, is Part Three's subject. Here what matters is that they all look the same from above.

### A state for each

Each route is always in one of four states: **off** (switched off or not started), **connecting** (starting, or trying again after being lost), **up** (ready to carry) or **down** (can't carry, with a reason in words that Settings shows). Only a route that is up is ever offered a packet.

### What a route says back

When a route takes a packet, it says one of two things: **passed** (handed to the other device, or sent with nothing more it can know) or **held** (the other device isn't there; it is kept for them). A route that can't take the packet at all says why by failing. The relay is the route that holds: it keeps sealed packets for a device that is away and hands them over when it next signs in.

## What crosses: envelopes

The unit of everything said between installs is an **envelope**. It is small, structured and encoded as JSON, so a newer build can add fields and an older one passes over what it doesn't know.

```
 Envelope
 +-------------------------------------------------------------+
 | name     16 hex digits, random, made by the sender          |
 | kind     what it is: text, ack, typing, voice, group ...     |
 | time     the sender's clock, in milliseconds                 |
 | body     the kind's own fields (left out when empty)         |
 | no-ack   set when no answer is wanted (typing, an answer)    |
 | prekey   the sending device's forward-secrecy offer, if any  |
 +-------------------------------------------------------------+
```

The name does two jobs. It is how the receiver tells a second copy from a new message (the switchboard remembers the last two thousand it has seen), and it is how an answer names what it answers. A kind the build doesn't know is not an error: it is passed over, because a newer build may say more.

> **Key idea.** Because an envelope carries its own identity, Uplink can send the same thing by two routes at once, or send it again after a failure, without anyone seeing it twice.

### The kinds of envelope

There are many kinds; these are the main families.

| Family | Kinds | What they carry |
|---|---|---|
| Conversation | `text`, `friend`, `typing` | A friend's message; a friendship asked, accepted or ended; typing on or off |
| Delivery | `ack`, `fsk` | "I have it"; "I couldn't open that, here is my current key" |
| Friends by username | `buddy` (with a sub-kind: profile, playing, vouches, an end or a no), `vouch`, `home`, `name`, `moved` | Profiles and their changes; where a friend's account lives; a username that changed hands; an identity that started over with new keys |
| Groups | `group` | A group's messages and changes |
| Calls and spaces | `voice` (sub-kinds such as ring, call, answered, decline, cancel, channel) | A call ringing, answered or declined; a space's call signals |
| Own devices | `mine`, `mine-read`, `mine-ask`, `mine-past`, `mine-got`, `mine-since`, `mine-more`, `mine-end`, `mine-here`, `vouch-mine`, `profile-mine`, `note-mine` | Copies of conversations, read marks and catching up between one account's devices |
| The network itself | `hello`, `ping`, `p2p`, `ldg`, `wake` | A greeting in the clear; a test; where a device is on the Direct network; comparing notes on what the relay delivered; a bare wake-up text |
| Features | `claude-dm`, and others | Features that ride the same switchboard |

Circles and spaces mostly don't travel as envelopes to individuals at all: they are rooms on a relay, and their messages go to the room (Part Three, Part Four).

> **Note.** Some envelopes are "nobody wrote this": a profile update, a vouch, typing, a receipt, a test. A route that keeps packets for closed apps is told so, so that the closed app's check for new messages doesn't wake the person for something that isn't a message.[^3]

## What a route carries: packets

A route doesn't carry envelopes; it carries **packets**. A packet is an envelope sealed and wrapped with just enough for the other end to know who it is from and how to open it.

```
 A whole packet
 +---------+--------------------+---------------------------------+
 | 1 byte  | 16 bytes           | the rest                        |
 | version | sender's name      | the envelope, sealed            |
 | + flags |                    |                                 |
 +---------+--------------------+---------------------------------+

 A part of a packet too long for the route
 +---------+-----------+----------+--------+-------+-------------+
 | version | sender    | which    | part   | of how| a piece of  |
 | + flags | 16 bytes  | packet 4 | number | many  | the above   |
 +---------+-----------+----------+--------+-------+-------------+
```

The first byte holds a version number in its high four bits (version 1 today) and four flags in its low:

| Flag | Meaning |
|---|---|
| Sealed | The envelope is sealed (with the key the two installs share) |
| Part | This is one piece of a longer packet |
| Forward secret | Sealed under a one-off key for the receiving devices, not the shared key alone |
| Passed on | A device of the account it was meant for has passed it, unopened, to the account's other devices |

A packet too long for its route crosses in up to 255 parts, each carrying the sender's name, a random 4-byte packet number, its index and the count. The receiver puts them back together in any order. Because anyone can send a phone a text, the joiner is careful: parts of a packet that never finishes are dropped after ten minutes, and no more than 64 unfinished packets are held at once.

> **Tip.** A call's ring, sealed, fits in one data text. Most other things need the relay or a direct link; SMS and LoRa are fallbacks for small things, not a second internet.

Sealing itself, including forward secrecy and post-quantum keys, is Part Two's subject. All that matters here is that the switchboard does it, and that routes only ever see the result.

## How a route is chosen

### Sending

When a feature asks the switchboard to send an envelope to someone, this happens:

1. **Refuse the impossible.** If the person's identity has been retired (they started over with new keys), or this device's own identity has, nothing is sent. If the envelope is to be sealed and no key is held for them, nothing is sent.
2. **Seal it.** Usually twice over: once as a large packet with forward secrecy for routes that take big packets, and, only if needed, once in the older, smaller form for routes that carry only small ones (any route of 512 bytes or less).
3. **List the routes that could take it now**, in order. The default order is relay, Direct, local network, SMS; a route not named, like LoRa, comes after. A route is skipped if it is switched off, not up, can't reach this person, can't hold the packet even in parts, or is metered and this isn't something allowed to cost money (only a ring, a greeting or a test).
4. **Try the first.** On a live route, wait for the other end's answer, up to that route's answer wait. An answer means done.
5. **No answer? Try the next.** The other end will recognise a second copy by the envelope's name.
6. **Held for someone who is away is good enough**, unless it is urgent, like a call ringing. Then the routes after are tried too, so that one that wakes a closed app (SMS) gets its turn.

```
  send(envelope, to: Maya)
        |
   seal --> [relay] up? reaches? fits? --no--> [Direct] ... --> [LAN] ... --> [SMS] ...
        |        |
        |      passed -> wait up to 4 s for "ack" -> got it: done
        |        |                                  -> none: next route
        |      held   -> good enough (unless urgent: keep going)
```

### Not waking what's away

There is one subtlety, and it matters for privacy and battery. Once the relay has only *held* a packet, the person is away from it. A route after it that holds open links of its own (Direct) is then given the packet only if a link to one of their devices is open *right now*, and by that link alone. Nothing is dialled and nothing is started for someone who is away. The same applies when a route passed something on but no answer came in time: their app is slow, not gone, and no dial is started for that either.

> **Why it's built this way.** Dialling a friend's device directly reveals your network address to it and wakes its radio. Doing that every time the relay is a little slow would cost both. So Direct is used for what it is good at, a link already open, and as a real fallback only when the relay itself is down.

### Answers go back the way they came

An answer (an ack, or a request for keys) goes back by the route the thing it answers came by, and on Direct by the very stream it came on. It is never broadcast to every device of the sender, never sent by a dial, and never by a route that costs money.

### Sent again until answered

Everything sealed that asks for an answer is remembered for five minutes (at most 200 at a time). If the other device answers that it couldn't open something, because it was sealed before the sender knew of its latest key, the switchboard seals it again and resends it. Features that need stronger guarantees, like a friend's message, keep their own list and send again until answered.

## Arriving

What a route brings goes through the same pipeline every time, one arrival after another, in order:

1. **Parse** the packet; drop it if it's another version or cut short.
2. **Check the sender** against what the route vouches for. The relay checks each device's signature when it signs in and stamps every packet with the sender's name, so a packet claiming to be from someone else is dropped.
3. **Join** it with its other parts, if it is one.
4. **Open** it with the key held for that sender. If it was sealed for forward secrecy and this device can't open it (sealed for another of the account's devices, or under a key it has since deleted), answer with this device's current key and pass the packet, unopened, to the account's other devices.
5. **Refuse anything unsealed** from someone a key is held for. From a stranger, only a `hello` in the clear is shown to the app.
6. **Answer** with an ack if one was asked for, every time it comes, because the first ack may be what was lost.
7. **Drop copies** by name, then hand the envelope up to whichever feature listens.

> **Careful.** Arrivals from Direct are queued like everything else, but no more than 128 of them may wait at once. Beyond that they are dropped and counted, so a flood from someone's device can never hold up what the relay brings.

## Which route each conversation is on

The switchboard keeps, for each person, the route that last carried something to them and the one that last brought something from them, with times: up to 200 people, the longest quiet forgotten first. Settings › Routes shows it by conversation. It is kept on the device only, in a small file outside any backup, for a week, and deleted at sign-out.[^4]

## The account's own room: a route by name

One route is unlike the others. The account's **own room** is a private room on the relay that only the account's devices can find and join. It is "named": the switchboard never picks it on its own, only when a send asks for it by name, and only it can carry an answer to what it brought. It exists because each device moves to its nearest relay, and a relay only hands what an account sends its own name to that account's devices on the same relay. The next chapter explains why devices need it.

## In short

- The switchboard seals, chooses a route, falls back, opens, drops copies and answers; routes only move sealed bytes.
- Routes (relay, Direct, local network, SMS, LoRa, and the account's own room) are interchangeable plug-ins described by a few traits.
- An envelope is a small JSON message with a random name; the name is how copies by different routes are recognised.
- A packet is one version-and-flags byte, a 16-byte sender name and the sealed envelope, split into parts where a route needs it.
- Routes are tried in order, relay first; "held for someone away" is enough unless urgent, and nothing is dialled for someone who is away.

[^1]: The design note on routes quotes the request it came from: a relay system "replacable and swappable", with "multiple sources to feed data to eachother from wifi locally, p2p, internet, sms". Until 2026-11-22 the order put the local network first; it was changed to relay first when Direct was built.
[^2]: Data texts use port 16962. A data text that arrives while the app is closed is kept (up to sixty, for a day) and handed over when it opens.
[^3]: This was a reported bug: a phone woke its person with "a new message from a friend" when the friend had only updated the app.
[^4]: A browser has nowhere to keep this file, so a page starts each time knowing none.
