# 10. The relay connection, and delivery when you're away

Every online Uplink device keeps one connection open to its relay, and nearly everything social goes over it: messages, copies to the account's own devices, presence, the rooms that circles, spaces and calls are made of, and whatever was kept while the device was away. This chapter describes that connection from the app's side, what happens to traffic for someone not connected, and how one person's devices stay in step across relays.

## The shape of it

```
   device                                            relay
  ---------                                        ---------
  dial  wss://<relay>/hub  ------------------------>  TLS, WebSocket
                         <------------------------  hello: a random number, what it supports
  sign the number with the
  device's key           ------------------------>  who I am, my key, my signature
                         <------------------------  ok: how much is kept, its clock, its start
  first words (home record)  -------------------->
  watch, away, push, joins, looks  --------------->  (said again at every sign-in)
                         <------------------------  kept packets, then live traffic
       ... binary frames and JSON words, both ways, for as long as it lasts ...
```

Two kinds of message share the socket:

- **Binary frames** carry packets. Their first byte says what kind.
- **Text frames** are small JSON objects: the relay's own words and the app's instructions to it.

The connection is a standard WebSocket over TLS, with compression off (sealed bytes do not shrink, and a relay reads a message whole before checking its length). The app gives a dial ten seconds to connect, and pings the socket every 25 seconds once it is open, so a connection that died without closing is eventually noticed by the socket layer too.

> **Architecture.** The app does not care what carries the connection. A WebSocket from a phone or computer, the browser's own WebSocket, a relay running inside this very app, or a stream over the Direct network to a relay someone hosts at home: each is just "a link that says strings and bytes". The protocol above is the same on all of them.

## Signing in

The relay never takes a device's word for who it is. It asks the device to sign.

1. **The relay says hello**, with 32 random bytes (as 64 hex digits) and flags for what it supports.
2. **The device signs** those bytes with its identity key (ECDSA on P-256) and answers with its install name, its 33-byte public key and the 64-byte signature.
3. **The relay checks** that the name is the hash of that key and that the signature is good, then answers `ok`.

The hello also lists what the relay supports, which decides what the app may use: host-bound signing (below), packets marked *nobody wrote this*, reactions and one-member sends in rooms, admins-only rooms, a closed app's look, an onion address for Tor, a pass phrase (with its salt), and the relay's own identity card, signed for the address dialled.

### Binding the signature to the host

A plain signature over a random number says nothing about *where* it was made. A relay the app was pointed at, or asked a question of, could forward its own random number from the app's real relay, collect the app's signature, and sign in there as the app. So a relay that knows the names it is reached at offers a second version: the app signs a fixed prefix, then the length of the host it dialled, then the host itself (lower case, with a port only if it is not the default), then the random number.

The relay accepts that signature only for a host in its own list. And once it has seen an account sign in this way, it never accepts the older form from that account again, so a signature this app gives to any other relay is worthless at its own.[^1]

### What the device says about itself

Beside its proof, the device may say **which device** of the account it is (a phone and a computer share one key, so without this a second connection replaces the first), ask for **stamps** on packets the account sends itself (so one device's history goes only to the device that asked), give its **presence mode** if Busy or Invisible, and show a **pass-phrase proof** made from the phrase, the relay's salt and the random number, good for this one connection. The phrase itself never crosses.

### The `ok`

The acceptance says how many packets wait for this account, the relay's clock, and when it last started (so the app can tell "never sent" from "kept, and lost in a restart"). It may name link helpers for Direct and where this connection's rooms are kept.

The app then says its **first words**, the account's home record and its friends', so a relay that passes messages to others can route from the first packet, and restores everything it had asked before: whom it watches, whether it is away, its push token, every room it is in or looks at. The relay keeps no session; the app rebuilds it every time.

## Binary frames

| First byte | Direction | What it carries |
|---|---|---|
| 1 | to the relay | a packet for one account: sequence number, recipient, packet |
| 8 | to the relay | the same, marked *nobody wrote this* |
| 1 | from the relay | a packet: sender, packet |
| 7 | from the relay | a packet this account sent itself, with the sending device's name |
| 2 | both | a packet in a room: room, (sender, from the relay), packet |
| 3 | to the relay | a room packet the relay also keeps for later joiners |
| 4 | both | a reaction in a room, kept like kind 3 |
| 9 | to the relay | a room packet for one member only |

The app holds a packet to at most **60 KiB**; the relay accepts up to 64 KiB with its own header, so a packet made for any big route fits the others. A relay reads at most 1 MiB in one message and closes a connection whose first message is over 16 KB.

## Text frames

| From the app | From the relay |
|---|---|
| `watch`: tell me when these names come and go | `here`, `came`, `went`: who of those watched is connected, then each change |
| `away`, `mode`: put away or in use; Busy or Invisible | `away`, `busy`: the same about a watched person |
| `push`: how to wake this device (an iPhone's token) | `ack`, `nak`: the answer to a packet (chapter 31) |
| `join`, `leave`, `look`, `unlook`: rooms | room words: members on joining, comings and goings, put out |
| `ping` | `pong` |
| `dir`, `home`: usernames, where accounts live | `moved`: someone you wrote to started over with new keys |

> **Note.** Presence is something the app asks for, name by name, and the relay only ever tells a connection about names it watches. When the connection drops, the app forgets everyone it knew to be here until the relay says again.

## Rooms

A room is a group address on the relay: a 16-byte name and a 32-byte token, derived by the members from a secret only they hold. The first device to name a room sets its token. Spaces, calls and a person's own devices all ride on rooms.

- **Kept packets.** A packet sent as kind 3 is kept by the relay, sealed, for up to **30 days**, the newest **5,000** packets or **32 MB** per room. A device joining is handed what was kept.
- **From when.** Each join names the relay time to start from: the time of the last complete join, less five seconds of grace, so only what is new is handed over. A room never joined asks for everything.
- **Knowing the hand-over is done.** The relay streams kept packets after answering a join, and answers anything else at once, so no reply can mean "that was everything". For rooms where it matters, the app then joins a private second room holding only a one-byte mark. Packets arrive in the order the relay took them up, so when the mark arrives, everything owed has arrived before it, and only then is the new "from when" recorded.[^2]

## Noticing a dead connection

A phone often lets a connection die without telling anyone: the radio sleeps, the network changes, the app is frozen. The relay may keep writing packets into it, and those packets go nowhere.

The app defends against this in three ways:

1. **The socket pings** every 25 seconds.
2. **Coming back to the screen** after 45 seconds or more away, the app sends `ping` and gives the relay **3 seconds** to answer `pong`. If it answers, the connection is kept; if not, it is made again at once.
3. **A connection let go is still read** until it actually closes (up to four of them). The relay had written those packets and told their senders so; dropping them unread would lose them for good.

## Reconnecting

When the connection is lost, packets awaiting an answer fail at once (so the switchboard tries the next route), rooms are told they closed, presence is cleared, and the app dials again:

| Failure in a row | Wait |
|---|---|
| 1st | 3 seconds |
| 2nd | 6 seconds |
| 3rd | 12 seconds |
| 4th | 24 seconds |
| after | every 30 seconds |

Coming back to the screen skips the wait, and changing the way out (chapter 34) redials at once. A relay that refuses the pass phrase is not dialled again until one is given, or after "too many wrong guesses", once the time it names has passed (a minute to an hour).

## Delivery when someone is away

A packet for an account with no connected device goes into that account's mailbox, and the relay answers *kept*. A mailbox holds up to **30 days**, **2,000 packets** or **8 MB**, in memory and on disk where the relay's keeper turned that on (Part Four). The next device of the account to sign in is handed everything.

> **Not yet.** There is one mailbox per account, not per device: whichever device connects first drains it. The account's own room (below) works around this for copies of messages.[^3]

## Waking a closed app

A closed app has no connection, so it cannot be handed anything. Each platform gets a different answer, and none uses a third-party push service on Android.

| Platform | How it learns something is waiting |
|---|---|
| Android | A scheduled check, about every 15 minutes |
| Android, "Ring when the app is closed" | The app is kept running, so it stays connected |
| Android, friend by phone number | A data text can wake it (chapter 34) |
| iPhone | Apple's push service, through the relay |
| Mac, Windows, Linux | Nothing: a computer hears only while Uplink is open, and catches up when it next opens (the Mac app quits with its window) |

### Android's look

Android's job scheduler runs a small check roughly every fifteen minutes, as Android allows. Unless the app is in front or there is no friend by username, it signs in to the relay **only to look**: the relay answers with how many packets are kept and whether another device of the account is connected, and hands nothing over.

- If more is kept than last time, the check starts the app **without a screen**. The app signs in as usual, takes what was kept, opens it, and shows a proper notification with the sender, their words, Reply, Mark as read and Mute.
- If the app cannot be started, or does not reach the relay in time, a plain "New message" is shown instead.
- If a computer of the account is connected, the phone stays quiet: what is kept is said later, if it is still kept.
- Packets marked *nobody wrote this* are not counted, so a profile change does not look like a new message.[^4]

> **Careful.** Recent Android versions cut a background app's network seconds after it leaves the screen. "The process is alive" does not mean "the app is connected", which is why the look starts a fresh, screenless sign-in.

### Ringing a closed Android phone

A call must ring within seconds. With *Ring when the app is closed* on (off by default), Android keeps the app running behind a quiet notification, so its connection stays up and a call rings full screen. It costs battery, and after a phone restart the app must be opened once.

### The iPhone

The app gives Apple's push token to the relay at every sign-in. When a packet is kept for that iPhone, the relay asks Apple to show "New message", at most once a minute per account; opening the app fetches what was kept. The notification carries nothing of the message: the relay has nothing readable to put in it.[^5]

## Keeping a person's devices in step

A person may have a phone, a Mac and a PC under one identity. Every message they send or receive must end up on all of them, along with read marks, profile changes and the state of a call.

### Copies through the account's own name

The first mechanism is simple. Every message to or from a friend by username is also sent, sealed with a key all the account's devices share, to **the account's own name**. The relay hands it to every other connected device of the account (stamped with the sending device, kind 7), and keeps it for the account when none is connected. A device that receives a copy it had not seen stores it and passes it on once, so a device that was closed hears of it from whichever device got the kept copy.

Each copy is written down before it first goes and sent again, under the same name, until another device says it has it: at most 300 kept, each tried for 30 minutes.

### Catching up

Copies reach only devices that are there when a message goes. So each time a device comes back (at most every 10 minutes), it asks its siblings what they kept since it was last in step with each; the first time, for the last 30 days. Each sibling answers in parts and ends with an explicit end marker giving the number of parts and, by its own clock, the time to ask from next, so no two clocks have to agree. Nothing counts as caught up until the end and every part it counts have arrived; a lost answer moves nothing. A long answer comes in rounds, newest first, at most 40.

### The account's own room

Both mechanisms assumed one relay. But each device now picks its nearest relay, and a relay hands what an account sends itself only to that account's connections **on the same relay**, so copies sat in a mailbox the other device never opened.[^6] Rooms are different: Uplink's relays keep all their rooms in one place. So every device of an account joins one room made for it:

```
   phone on relay A                       computer on relay B
        |                                         |
        |-- copy, by its relay (same relay only) -|   (misses)
        |                                         |
        +----------> the account's own room <-----+
                     kept 30 days, on the
                     rooms' relay, shared by A and B
```

- **Its name and token** are derived from the key the devices share and the account's public key. It is an owner-only room: the relay lets in, and keeps packets from, only connections signed in as that account. Someone who learnt the name and token can neither join it, nor write in it, nor push its month of history out.
- **Kept or live.** Copies, read marks, catching up, profile changes, vouches and a call answered elsewhere go **both** by the relay and by the room, kept there for devices that are away or live for those present.
- **A frame in the room** is a marker byte, the sending device's name with its length, and an ordinary packet.
- **Answers go back the way the question came**, and each device says it is here as it joins, so the others know to ask it what it holds.

> **Not yet.** One device's word that it has a copy lets the sender stop resending it, even if the room did not keep it, so a third device gets that message only by catching up. Devices split between Uplink's relays and a self-hosted relay keep their rooms in two places and still do not meet. Both of a person's devices need version 0.13.39 or later for the room to help.

## In short

- One WebSocket to the relay carries binary packet frames (kinds 1, 2, 3, 4, 7, 8, 9) and small JSON words; the app restores all its state at every sign-in.
- Sign-in is a P-256 signature over the relay's random number, bound to the host dialled where the relay supports it.
- The app tests a stale connection with a ping on returning to the screen, keeps reading connections it let go, and redials after 3, 6, 12, 24, then every 30 seconds.
- Packets for an absent account are kept 30 days (2,000 packets, 8 MB); Android looks every 15 minutes, an iPhone is woken through Apple, a computer catches up when opened.
- A person's devices stay in step by copies to the account's own name, an explicit catch-up protocol, and an owner-only room shared across relays.

[^1]: Android's background check signs the same way as the app, so it never falls back to the older form at a relay that has seen the newer one.
[^2]: The mark proves an order, nothing more, so it does not matter who kept it or when. Each room gets one try at a mark per connection; a mark asked for before a later join would arrive ahead of what that join is owed.
[^3]: The 30-day hold was set on 2026-12-04, up from a week and 200 packets. Forward-secrecy keys are kept for about five weeks so that a packet held for the whole month can still be opened.
[^4]: The look's notification wording, and how it was tested on emulators, are in the repository's notes on notifications. Android's job may be delayed further by Doze on a phone left in a pocket.
[^5]: On a relay of your own, closed iPhones cannot be woken unless its keeper sets up Apple's key. The Routes help page says so.
[^6]: This was reported on 2026-12-07 ("a bunch of the messages are missing" between phone and desktop) and fixed in Uplink 0.13.39 the same day. The fix is described as seen in tests; the help page for Routes describes the result.
