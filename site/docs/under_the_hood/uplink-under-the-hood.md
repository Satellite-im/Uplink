# Uplink: Under the Hood

*How Uplink is built: its security, how data travels, the relays, the SDK and the chain.*

By Matt Wisniewski. Written for Uplink 0.13.59. To read on the web: https://uplinkmessenger.com/docs/under_the_hood/ · For a Kindle (EPUB): https://uplinkmessenger.com/docs/under_the_hood/Uplink-Under-the-Hood.epub

## Before you start

This is the second Uplink book. The first, *Uplink: The Complete Guide*, walks through the app as you use it: every screen, every setting, every feature. This one opens the case. It is about how Uplink is built and why: how a message is sealed on your device and opened only on your friend's, how it crosses the world, what the relays in between can and cannot see, how other apps build on the same network, and what lives on a blockchain and what never does.

It is written for engineers, security reviewers, developers who want to build on Uplink, and anyone who read the first book and wanted to know more. It assumes you are comfortable with ideas like public keys, servers and protocols, but not that you have read a line of Uplink's code. Nothing here needs the source open beside it; where a detail is documented elsewhere, a footnote says where.

### How the book is laid out

There are seven parts. Each is meant to be read in a sitting, somewhere between half an hour and an hour.

| Part | What it covers |
|---|---|
| One: The shape of Uplink | The programs that make up Uplink, how they fit together, identities and devices, and what is stored where |
| Two: How security works | The cryptography, how a message is sealed, forward secrecy, the post-quantum layer, groups, calls, recovery, and what each party can see |
| Three: How data travels | A message's path end to end, delivery to a phone that's asleep, devices kept in step, files, calls, and the other routes besides the relays |
| Four: The relays | The servers in the middle: what they keep, how they link into one network, and how to run your own |
| Five: Building on Uplink | The SDK: putting Uplink's chat into your own app, bots, cards in messages, and the dashboard |
| Six: On Monad | The parts that touch a blockchain: usernames anyone can check, Stardust, paid circles and the wallet |
| Seven: Extending Uplink | Plugins and their sandbox, bridges to other chat networks, the browser extension, and AI on your device and beside it |

You can read the parts in any order. Part Two leans on Part One's vocabulary; Part Four leans on Part Three's; everything else stands on its own.

### How each chapter is laid out

Every chapter starts with the shape of the thing it describes, often as a small diagram, before it goes into how it works. It ends with a short **In short** list you can come back to.

Along the way you will see cards set apart from the text:

> **Tip.** Practical advice: something worth doing, or knowing before you try.

> **Key idea.** The one thing to take away from a section.

> **Architecture.** How the piece being described fits into the whole.

> **Why it's built this way.** The reasoning behind a decision, and what it costs.

> **Not yet.** Something unfinished, off by default, or on a test network only.

Small numbers in the text lead to notes at the end of the chapter: exact figures, history, caveats, and where to read more.[^1]

### A word on honesty

Security writing tends to promise too much. This book tries not to. Where Uplink has a gap, it says so. Where something is on a test network, worth nothing, or behind a switch that is off, it says that too. Software changes; this book describes Uplink as it stood when it was written,[^2] and the app's own docs are the place to check anything that matters to you.

### In short

- Seven parts, each a sitting of half an hour to an hour.
- No code needed: the book explains the design, not the source.
- Cards carry tips and key ideas; footnotes carry the detail.
- Gaps and unfinished work are named as such.

[^1]: Like this one. The app's documentation is at uplinkmessenger.com/docs, and every part of Uplink is open source under the MIT licence at github.com/UplinkMessenger.
[^2]: Uplink 0.13.59, December 2026.

## Part One: The shape of Uplink

Before sealing, relays or the chain, it helps to see the whole machine at once. Uplink is one app, written once and run on Android, iPhone, Mac, Windows, Linux and in a browser, with a handful of smaller programs around it: a network core in Rust, a voice library in C, bridges to other chat networks, a browser extension, and the relay that most traffic passes through.

This part is the map. The first chapter names the programs and shows how the app itself is layered, including the one idea that explains most platform differences: the screens never know who answers them. The second follows the network layer, the switchboard, its routes, and the envelopes and packets they carry. The third is about who is who: the account, the identity key, the device, and why "one identity" and "one device" are not the same thing. The last says what each device keeps, where, and what never leaves it, and what each platform can and cannot do.

Keep this part in mind as you read the rest. Each later part zooms into one box on this map.

### 1. The programs and the layers

Uplink looks like one app, and for the person using it, it is one. Underneath, it is a family of programs written in five languages, each where its language does the job best, held together by a small number of clear boundaries. This chapter names them, shows how they connect, and then opens the biggest one, the app, to show how it is layered.

#### The whole system at a glance

```
                       +-----------------------------+
                       |          The app            |   Dart / Flutter
                       |  screens . features . net   |   one codebase, six platforms
                       +--+-----------+-----------+--+
          native calls    |           |           |   child processes
       +------------------+   +-------+------+    +------------------+
       |                      |              |                       |
 +-----v------+        +------v-----+  +-----v------+         +------v------+
 | Network    |        | Voice      |  | Platform   |         | Bridges     |
 | core (Rust)|        | library (C)|  | halves     |         | (Go), one   |
 | Direct,Tor,|        | noise, gain|  | Kotlin,    |         | per network |
 | ML-KEM, VPN|        | voice FX   |  | Swift, C++ |         +-------------+
 +------------+        +------------+  +------------+
                                |
             WebSocket hub      |   HTTPS
       <------------------------+------------------------->
 +-------------+     +----------------------+
 | Browser     |     |      The relay       |
 | extension   |---->|  hub . rooms . files |
 | (sign-ins)  |     |  accounts . names    |
 +-------------+     +----------------------+
```

| Program | Language | What it does |
|---|---|---|
| The app | Dart, on Flutter | Every screen and feature, the network layer, the account, and the cryptography of messages (a part of its own, built into the app) |
| The relay | Dart, with nothing beyond Dart's own library | The hub devices sign in to; keeps sealed packets for devices that are away; rooms for circles and calls; account backups; usernames as hashes |
| The network core | Rust | The Direct route (built on iroh: QUIC with hole punching), Tor (Arti), ML-KEM-768 arithmetic, the VPN's WireGuard tunnel |
| The voice library | C | Noise suppression (RNNoise, or DeepFilterNet where built with it), gain up to 200% with a soft limiter, the voice changer's effects |
| Platform halves | Kotlin, Swift, C++ | What only a platform can do: Android's texts and notifications, the Mac's Keychain and recorder, Windows' audio |
| The bridges | Go | One helper program per outside chat network: Signal, WhatsApp, Matrix, Messenger, Instagram, LinkedIn, Slack, Discord, X, Google Messages |
| The browser extension | TypeScript | Captures sign-ins to outside networks in your browser and syncs them, sealed, to your devices |

> **Architecture.** Only two boundaries matter for security: the app's own process (where keys live and things are sealed) and the network (where only sealed bytes travel). Every other program is either inside the first, like the Rust core and the voice library, which are libraries loaded into the app, or outside the second, like the relay, which never holds a key that opens a message.

##### Libraries inside the app

The Rust core and the C voice library are not separate processes. They are loaded into the app and called directly. The Rust core offers the app a narrow C interface: start a node, open a framed stream to another node, start and stop Tor, do an ML-KEM operation. It carries bytes and decides nothing; who may link, what a frame means and when a phone's node is allowed to run are all decided in Dart, above it.[^1]

The core is optional. A build without it simply has no Direct route, no Tor and the slower Dart fallback for post-quantum arithmetic, and the rest of the app works. If the library fails to load at run time, only those features are lost, and Settings says why.

> **Why it's built this way.** Keeping every rule in Dart, and the Rust core as a dumb byte-mover, means the rules are tested once, the same way on every platform, against a stand-in node. The native code that has to be trusted is small.

The voice library sits inside WebRTC's own capture pipeline. It is handed the microphone ten milliseconds at a time, in place, before the audio is encoded with Opus. It runs on Android, Mac and Windows; each platform hooks it in differently but the C is the same.

##### Helpers beside the app

The bridges are separate programs the app starts beside itself on a computer, one per network, each speaking JSON lines over its standard input and output. That keeps each network's protocol, and its dependencies and licence, out of the app. Most of the bridges are built on the mautrix family of bridges, which is why that repository is under the AGPL while the rest of Uplink is MIT.[^2]

##### The relay

The relay is the one program people don't run on their own device (though they can: anyone may host one, and a computer can host one from inside the app). It is also written in Dart, deliberately with nothing beyond the language's standard library, so it is small to audit and easy to deploy. Its hub is a WebSocket that devices sign into with their key; around it sit plain HTTPS routes for files, invites, the marketplace and the rest. Part Four is about the relay in full.

##### The extension

The extension exists because some networks can only be reached with a browser's sign-in cookies. Signing in once in your browser lets the extension seal those cookies with a key made from your account's recovery seed and keep the sealed blob on the relay, where every device of your account picks it up. The extension re-implements Uplink's account cryptography to do this, and connects to the hub as one more device of your account.[^3]

#### Where the code lives

Uplink is one main repository, with thirteen of its parts split out as public repositories of their own and included in the main one. Each part is developed in its own repository; the main one pins a commit of each.[^4]

| Part | What it holds |
|---|---|
| The UI kit (Glacier) | The components every screen is drawn with |
| The icon sets | Every icon the app draws |
| Notes | The Markdown editor and the line-by-line merge behind the Notes page |
| The message cryptography | Sealing, forward secrecy, hybrid ML-KEM-768 + P-256, AES-GCM, file sealing, packets and the account's keys, in plain Dart |
| The offline routes | The carrier interface every route meets, and the routes that need no internet: the local network, and LoRa through Meshtastic |
| The voice and video engine | Calls' WebRTC, the microphone's processing settings, a shared screen's sound, the leveller's arithmetic, and what a call's recording is made of |
| The plugin kit | The plugin format, reading and checking a plugin file, its phrase language, and the review signature |
| The relay | The server program |
| The Rust core | Direct, Tor, ML-KEM arithmetic, the VPN tunnel |
| The C voice library | Noise suppression, gain, the voice changer's effects |
| The bridges | The Go helpers for outside networks |
| The browser extension | Sign-ins carried, sealed, from the browser |
| The documentation | These docs and both books |

> **Architecture.** What the main repository keeps is the app itself: the screens and the calls object behind them, the features (friends, groups, circles and spaces, the wallet, plugins as the app runs them, the outside networks), the switchboard with the relay's hub route, Direct and SMS, identity and storage, and the platform halves. Each split part was cut free of the app before it moved, so the app depends on it and not the other way round.

#### Inside the app: the layers

The app is the largest program by far, and it has a simple shape once you see it.

```
 +--------------------------------------------------------------+
 |  Screens         conversations, spaces, settings, calls...   |
 +--------------------------------------------------------------+
 |  The calls object   "the conversations", "send this",        |
 |                     "mark read", "who am I"...               |
 +-----------+--------------+--------------+--------------------+
 | Android's | This device  | A paired     | A paired computer  |
 | own side  | on its own   | phone, over  | with its own       |
 | (texts)   | (no texts)   | a sealed link| identity           |
 +-----------+--------------+--------------+--------------------+
 |  Features   friends . groups . circles . spaces . voice .    |
 |             notes . wallet . plugins . bridges               |
 +--------------------------------------------------------------+
 |  Identity   account . keys . device names                    |
 +--------------------------------------------------------------+
 |  Network    switchboard . routes . sealing . own room        |
 +--------------------------------------------------------------+
 |  Storage    choices . secret store . files . databases       |
 +--------------------------------------------------------------+
```

##### The screens ask one object

Every screen asks one object for what it needs: the list of conversations, a thread's messages, sending, marking read, the person's own number, a contact's photo. That object passes each request to whichever "answerer" is in charge on this device. The screens never know which one it is.

| On this device | Who answers the screens |
|---|---|
| An Android phone | Android itself for texts, through the phone's own SMS database, with Uplink's network around it for friends, circles and spaces |
| An iPhone, or a computer with no phone | The app alone: its own network, its own store, no texts |
| A page in a browser | The same as an iPhone, with the browser's own database for storage |
| A computer paired with an Android phone | The phone: each request becomes a sealed message across the pairing |
| A paired computer that took the phone's identity | The computer for friends, circles and its own network; the phone for texts |

> **Key idea.** Changing the answerer changes how the app works while every screen stays the same. That is why a computer paired with a phone shows texts and one on its own doesn't, without a single screen being written twice.

The answerer on an iPhone, a lone computer and a browser is the same code, which speaks the same calls by the same names as Android's side, so the phone's start-up and screens run unchanged on all of them. Only where it keeps things differs: a folder and the Keychain on Apple devices, a folder on Windows and Linux, the browser's IndexedDB in a page (the last chapter of this part).

##### The features

Above the network sit the features, each a self-contained part of the app: friends by username, groups, circles and their spaces, calls, notes, the wallet, plugins, the outside networks. Each feature speaks to the network through one narrow surface: send this envelope to that person, or to my own devices, and tell me what arrives. None of them chooses a route or seals anything itself.

##### The network layer

At the bottom of the stack is the network layer, which the next chapter covers in full. Its central part is the **switchboard**: it seals each outgoing envelope, picks a route for it, falls back to another when the first can't carry it, opens what arrives, tells copies apart and answers. Below it are the **routes** (the code calls them carriers): the relay's hub, Direct, the local network, SMS and LoRa, each a plug-in that knows how to move bytes and nothing else.

##### Storage

Under everything is storage: the app's choices, a secret store for keys, files for larger things, and, on Android, the phone's own databases. The last chapter of this part is a tour of it.

#### One app, started differently

Each platform starts the same app with a few switches set before the first screen is drawn:

1. **Is there a phone's channel behind the calls?** On Android, yes. Everywhere else, no.
2. **Is a phone paired?** On a computer, the start-up checks for a saved pairing. With none, the computer becomes a device of its own, exactly as an iPhone is.
3. **Has the paired phone handed over its identity?** If so, the computer runs its own network under that identity and asks the phone only for texts.
4. **Is this a browser?** If so, there is no folder, no helper programs, nothing native, and storage is the browser's.

Then the network is set up, the routes start, and the screens draw.

> **Tip.** If you are trying to understand why a feature exists on one platform and not another, ask two questions: which answerer is in charge here, and which native piece does the feature need? Almost every difference falls out of those two.

#### In short

- Uplink is one Dart/Flutter app on six platforms, plus a Rust network core, a C voice library, Go bridges, a browser extension and a Dart relay.
- The Rust core and voice library are libraries inside the app; the bridges are helper processes beside it; the relay is a separate server that never holds a key to a message.
- All rules live in Dart. Native code moves bytes and does arithmetic, which keeps the trusted native surface small.
- Every screen asks one object, and which answerer stands behind it (Android, the device alone, a paired phone) is what makes the platforms differ.
- The network layer sits at the bottom: features hand it envelopes; it seals, routes and opens them.

[^1]: The core's own README lists what it never does: no address lookups, no DHT, no talking to servers the app did not name. The Direct route itself is covered in Part Three.
[^2]: All of Uplink's repositories have been MIT-licensed since 2026-12-10, except most of the bridges repository, which is AGPL because it is built on mautrix.
[^3]: By default the extension holds its keys only in the browser's session storage, gone when the browser closes; "Stay signed in" keeps them on disk in the extension's own area. It never keeps your password.
[^4]: The public repositories are under github.com/UplinkMessenger (formerly Satellite-im). The first parts were split out on 2026-12-05; the cryptography, the offline routes, the plugin kit and the voice engine followed on 2026-12-10. The Discord voice bot, which once had a repository here too, was retired the same day.

### 2. The switchboard, routes and envelopes

Every message, receipt, ring and "typing…" Uplink sends between devices goes through one part of the app: the switchboard. It is the network layer's centre, and it is built around a single interchangeable piece, the **route**. This chapter explains how the two fit together, what crosses between devices, and how a route is chosen for each thing sent.

#### The shape of it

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

#### Routes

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

##### A state for each

Each route is always in one of four states: **off** (switched off or not started), **connecting** (starting, or trying again after being lost), **up** (ready to carry) or **down** (can't carry, with a reason in words that Settings shows). Only a route that is up is ever offered a packet.

##### What a route says back

When a route takes a packet, it says one of two things: **passed** (handed to the other device, or sent with nothing more it can know) or **held** (the other device isn't there; it is kept for them). A route that can't take the packet at all says why by failing. The relay is the route that holds: it keeps sealed packets for a device that is away and hands them over when it next signs in.

#### What crosses: envelopes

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

##### The kinds of envelope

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

#### What a route carries: packets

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

#### How a route is chosen

##### Sending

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

##### Not waking what's away

There is one subtlety, and it matters for privacy and battery. Once the relay has only *held* a packet, the person is away from it. A route after it that holds open links of its own (Direct) is then given the packet only if a link to one of their devices is open *right now*, and by that link alone. Nothing is dialled and nothing is started for someone who is away. The same applies when a route passed something on but no answer came in time: their app is slow, not gone, and no dial is started for that either.

> **Why it's built this way.** Dialling a friend's device directly reveals your network address to it and wakes its radio. Doing that every time the relay is a little slow would cost both. So Direct is used for what it is good at, a link already open, and as a real fallback only when the relay itself is down.

##### Answers go back the way they came

An answer (an ack, or a request for keys) goes back by the route the thing it answers came by, and on Direct by the very stream it came on. It is never broadcast to every device of the sender, never sent by a dial, and never by a route that costs money.

##### Sent again until answered

Everything sealed that asks for an answer is remembered for five minutes (at most 200 at a time). If the other device answers that it couldn't open something, because it was sealed before the sender knew of its latest key, the switchboard seals it again and resends it. Features that need stronger guarantees, like a friend's message, keep their own list and send again until answered.

#### Arriving

What a route brings goes through the same pipeline every time, one arrival after another, in order:

1. **Parse** the packet; drop it if it's another version or cut short.
2. **Check the sender** against what the route vouches for. The relay checks each device's signature when it signs in and stamps every packet with the sender's name, so a packet claiming to be from someone else is dropped.
3. **Join** it with its other parts, if it is one.
4. **Open** it with the key held for that sender. If it was sealed for forward secrecy and this device can't open it (sealed for another of the account's devices, or under a key it has since deleted), answer with this device's current key and pass the packet, unopened, to the account's other devices.
5. **Refuse anything unsealed** from someone a key is held for. From a stranger, only a `hello` in the clear is shown to the app.
6. **Answer** with an ack if one was asked for, every time it comes, because the first ack may be what was lost.
7. **Drop copies** by name, then hand the envelope up to whichever feature listens.

> **Careful.** Arrivals from Direct are queued like everything else, but no more than 128 of them may wait at once. Beyond that they are dropped and counted, so a flood from someone's device can never hold up what the relay brings.

#### Which route each conversation is on

The switchboard keeps, for each person, the route that last carried something to them and the one that last brought something from them, with times: up to 200 people, the longest quiet forgotten first. Settings › Routes shows it by conversation. It is kept on the device only, in a small file outside any backup, for a week, and deleted at sign-out.[^4]

#### The account's own room: a route by name

One route is unlike the others. The account's **own room** is a private room on the relay that only the account's devices can find and join. It is "named": the switchboard never picks it on its own, only when a send asks for it by name, and only it can carry an answer to what it brought. It exists because each device moves to its nearest relay, and a relay only hands what an account sends its own name to that account's devices on the same relay. The next chapter explains why devices need it.

#### In short

- The switchboard seals, chooses a route, falls back, opens, drops copies and answers; routes only move sealed bytes.
- Routes (relay, Direct, local network, SMS, LoRa, and the account's own room) are interchangeable plug-ins described by a few traits.
- An envelope is a small JSON message with a random name; the name is how copies by different routes are recognised.
- A packet is one version-and-flags byte, a 16-byte sender name and the sealed envelope, split into parts where a route needs it.
- Routes are tried in order, relay first; "held for someone away" is enough unless urgent, and nothing is dialled for someone who is away.

[^1]: The design note on routes quotes the request it came from: a relay system "replacable and swappable", with "multiple sources to feed data to eachother from wifi locally, p2p, internet, sms". Until 2026-11-22 the order put the local network first; it was changed to relay first when Direct was built.
[^2]: Data texts use port 16962. A data text that arrives while the app is closed is kept (up to sixty, for a day) and handed over when it opens.
[^3]: This was a reported bug: a phone woke its person with "a new message from a friend" when the friend had only updated the app.
[^4]: A browser has nowhere to keep this file, so a page starts each time knowing none.

### 3. Identities, accounts and devices

"Who is this?" has three different answers in Uplink, and keeping them apart explains a great deal of how the app behaves. There is the **account**, which a person owns and can recover. There is the **identity**, the key the network knows them by. And there is the **device**, one copy of the app on one phone, computer or browser. One account has one identity, and that identity runs on several devices at once. This chapter takes each in turn, then follows what happens when a person adds a device.

#### The shape of it

```
               12 recovery words  (the account itself)
                         |
                 BIP-39 seed (64 bytes)
          +--------------+---------------+-------------------+
          |              |               |                   |
   secp256k1 key    P-256 identity   "copies" key       backup seal key
   (BIP-32 path,    (HKDF, its own   (HKDF, its own     (HKDF)
    Ethereum's)      label)           label)
          |              |               |
   account address  identity's name   seals what the account's
   0x... (EIP-55)   32 hex digits,    own devices pass each other
   signs account    did:key:zDn...
   requests              |
                         +-- the same on every device of the account
                                 |
             +-------------------+-------------------+
          phone              computer             browser
       device names       device names         device names
```

| Layer | What it is | Same on every device? |
|---|---|---|
| Account | Twelve recovery words, the address they make, a username, a sealed backup on the relay | Yes |
| Identity | A P-256 key pair; its public half's hash is the name friends, relays and circles know | Yes |
| Device | One install, with names of its own for the relay, the account's device list and jobs that must run once | No |

> **Key idea.** The identity is the account's, not the device's. Two of your devices are, to every friend and every relay, the same person. Anything that must happen on exactly one device has to name that device some other way.

#### The account

##### Twelve words

An account begins as twelve words from the BIP-39 list: 128 bits from the system's secure random generator, with a 4-bit checksum, so a word copied wrong is caught. Twelve and not twenty-four, because 128 bits already matches the strength of the key they make, and every extra word written by hand is another chance to copy one wrong.[^1]

From the words comes a 64-byte seed (the standard BIP-39 stretching), and from the seed everything else:

- **The account's address**: the secp256k1 key at Ethereum's usual derivation path, and the address of that key, written with EIP-55's mixed-case checksum. The same words in any Ethereum wallet show the same address. Uplink doesn't use this address for money; it is the account's one public name, and its key signs requests the relay must treat as the account's own (listing a device, removing one).
- **The Uplink identity**: a P-256 key made from the seed by HKDF-SHA256 with a label of its own.
- **Other keys**, each from the seed by HKDF with a distinct label: the key that seals the backup, the key the account's devices seal copies of conversations to each other with, the key that seals synced sign-ins.

> **Note.** The built-in wallet is the *next* address made from the same words, the second account in any wallet app. It is deliberately a different address from the account's. Part Six covers it.

##### One identity from two sources

The identity is usually the words' own. But an install that already had a key before its person made an account (an Android phone that had been texting friends with encryption, say) keeps that key, so nobody who already knows it has to add it again. The account then carries it in its sealed backup. The two cases are recorded as "seed" and "bound".

##### The backup, and the password

The relay keeps one thing that matters for recovery: a **backup** holding the identity, the words and the profile. It is sealed twice with AES-256-GCM, so that either key opens it:

| Copy | Sealed with | Opens it |
|---|---|---|
| Password copy | A key from the password, stretched by Argon2id (64 MiB, 3 passes, 1 lane, 16-byte salt) | Signing in with username and password |
| Seed copy | A key from the seed by HKDF | Signing in with the twelve words |

The password is stretched on the device. The relay hands over the password's sealed copy only to a sign-in that proves it knows the password, so nobody can take the copy away and guess at it offline. The relay can open neither copy.[^2]

> **Tip.** Since 2026-11-30 sign-up asks only for a username. The account is sealed under a long random password the device makes and doesn't keep; until the person sets a real password in Settings, the only way into the account on another device is the twelve words, or scanning a code with a phone already signed in.

##### Signing in

Signing in, by username and password (with a texted code where the account has a verified number) or by the words, opens the backup. Then the device:

1. Gets a fresh device number for the account and lists itself under it.
2. Keeps the words and the password's key in its secret store.
3. Replaces its own identity with the account's.
4. Puts the profile, friends and circles from the backup in place.
5. Starts the app again from nothing, so nothing continues as the install it was.

> **Careful.** Step 3 is the point of no return: from the moment the new identity is written, the old one is gone. The order is chosen so nothing after it can fail halfway and leave the install between two identities. An iPhone can't restart itself, so there the person is asked to.

#### The identity

The identity is a P-256 key pair. Its public half, 33 bytes compressed, is what friends hold and what the relay checks signatures against. Its **name** is the first 16 bytes of the SHA-256 of that public key, written as 32 hex digits: this is the "hub id", the name a relay and every friend's app know the account by, and the 16 bytes at the start of every packet.

The same key can be written as a W3C `did:key` (every P-256 one starts `did:key:zDn`), which is how Uplink's signed statements name an account: a short text, signed with the identity key, that anyone can paste elsewhere to prove an account is theirs and check with standard tools.[^3]

> **Why it's built this way.** A name made from a key needs no directory to be trusted. A relay can say "this name is @maya", but it can't swap Maya's key for another without her name changing too, and friends hold her key, not her name.

#### Devices

##### Why the hub id is not per device

Every device signed in to an account holds the same identity key, so every device signs in to the relay under the same hub id. The relay therefore allows several connections under one name: each device says which device it is when it signs in, a new connection from the same device replaces the old one, and up to eight devices may be connected under one name at once (a ninth replaces the one connected longest). What is sent to the name goes to each of them.

This was learnt the practical way: a feature once chose "the device that answers" by hub id, and on a person with two Macs, both answered every question.[^4]

##### A device's own names

So a device needs names of its own, and it has three, each for a different job:

| Name | Made | Kept | Used for |
|---|---|---|---|
| **Hub device name** | 16 random bytes, the first time the network starts | With the app's choices | Said to the relay at sign-in so it can tell connections apart and say which device sent a packet to the account's own name; names the device for forward secrecy and the Direct network |
| **Account device number** | 16 random bytes, new at every sign-in to the account | With the app's choices | The account's list of devices ("Signed in on these devices"), and removing one |
| **Secret-store device id** | 16 random bytes, the first time a feature asks | In the device's secret store (Keychain, Android Keystore), which no other device holds and no backup carries | Anything that must run on exactly one device |

> **Careful.** The app's choices can travel: a phone restored from another phone's backup brings them along. So the hub device name has a safeguard. If the choices say a Direct node was made here but the secret store holds no node key (keys never come with a backup), the device knows it was restored, makes itself a new name, and tells friends for a while which device it replaced, so their apps don't take it for a device added.

##### The account's list, and removing a device

Each device lists itself under the account, signed by the account's key. From any device, Settings can remove another. The removal is signed with the account key (an EIP-191 signature over the list, naming the device), so a relay can't invent one. When the removed device next connects, the relay hands it that signed proof, and:

- A device of its own (an iPhone, a computer without a phone, a browser) deletes everything of the account it keeps.
- An Android phone, or a computer paired with one, forgets the account's words and keys but keeps the phone's texts, which were never the account's.

A removal signed before the device last joined is an old one replayed and is ignored, with ten minutes' allowance for clocks. A device the relay simply doesn't know, with nothing signed to say it was removed, deletes nothing: Settings says so and offers to sign in again.

##### A device that isn't on the list

Because every device holds the words and the identity key, someone who copies a device once could sign in as one more device of the identity. The account's own devices watch for this. Each device offers fresh forward-secrecy keys to the others every six hours as it talks, labelled with its hub device name; a device heard offering keys that isn't on the account's list (and isn't the computer linked to this phone, or one the person has marked as theirs) gets a warning.

> **Not yet.** A copied device that never sends anything to the account's own devices offers them no keys and is never seen this way. Only the relay knows every device signed in under an identity. Starting over with new keys, the remedy when a device has been copied, is covered in Part Two.

#### Adding a device

There are four ways a device becomes part of an account, and they differ in what crosses and how.

| Way | From | What crosses | Over |
|---|---|---|---|
| Sign in | Any device | Nothing from another device; the backup comes from the relay | The relay |
| Scan to sign in | A phone already signed in | The recovery words | A one-time room on the relay, sealed |
| Pair a computer | An Android phone | Texts on request; nothing of the account | The local network or the relay, sealed |
| Become the same you | A paired Android phone | The identity key, friends, conversations, the copies key | The pairing's own link |

##### Scan to sign in

A new device shows a code holding a public key made for this one sign-in, 32 random bytes and the address of its relay, and nothing of any account.

1. The phone scans it. Both join a room on the relay whose name and token are made from the secret, so nobody else can find it.
2. The phone makes its own one-time key pair. Both derive a shared key by ECDH and HKDF, salted with the secret and bound to both public keys.
3. Both show six digits made from that key; a different key on either side shows different digits. The new device also proves it holds the key.
4. The phone asks for its own lock, then sends the words, sealed, once. The new device takes one answer and leaves.
5. The new device signs in with the words as if they had been typed.

Each side gives up two minutes after it began. Nothing is logged or kept by the relay; a room's packets are passed on, not stored.

##### Pairing a computer with a phone

Pairing is older than accounts and does a different job: it puts an Android phone's *texts* on a computer. The phone remains the only thing that texts; the computer asks it.

```
   Computer                                   Phone
   shows QR: one-time public key,             scans (camera or paste)
   16-byte secret, its name, how to   ---->   asks "Pair with ...?"
   connect, relay address                     makes its own key pair
        |                                          |
        +----------- connect: LAN first, ----------+
        |            then relay                    |
   P-256 ECDH + HKDF salted with both keys, the secret mixed in
        |                                          |
   six digits on both screens  <-- "They match" -->
        |                                          |
   pairing key kept (Keychain)          pairing key kept (Keystore)
```

After pairing, every connection starts with a hello each way carrying a fresh random number and a throwaway public key. The connection's two keys, one per direction, come from the pairing key, both random numbers and what the throwaway keys agree on. Every frame is AES-256-GCM with a counter as its nonce, never sent: a frame repeated, dropped, reordered or changed doesn't open and the connection ends. Since 2026-12-06 each connection also derives the key the *next* connection will use, so a copy of an old key stops working once the real computer has connected again.[^5]

The computer looks for the phone on the local network first (the phone announces itself; the computer finds it by Bonjour on a Mac, or by an address typed in), and through the relay only when that fails, trying the local network again every fifteen seconds. Through the relay, the two meet on a channel made from the pairing key; the relay keeps only the channel, the token's hash and the day it was last used, keeps no frames, queues nothing and drops a channel unused for ninety days.

> **Architecture.** A paired computer that follows the phone is just another answerer behind the screens (chapter one of this part): each request is a sealed message to the phone. The phone runs a foreground service while paired so Android doesn't stop it, and what the computer has read is cached on it, sealed under a key made from the pairing key.

##### Becoming the same you

A paired computer used to be someone of its own on the network. Now it can take on the phone's identity: the phone hands over, across the pairing's link, its identity key, its friends by username and the conversations with them, its profile, and the key the account's devices seal copies with. From then on the computer is on the relay as one more device of that identity, so friends reach it with the phone switched off; texts are still the phone's. (Signing the computer in to the phone's account does the same, with the account's device list besides.)

#### Keeping devices in step: the account's own room

Several devices of one identity must see the same conversations. Each device sends its account's other devices a **copy** of every message it writes or receives with friends by username, read marks as they are read, and on start-up asks what it has missed. These travel as envelopes to the account's own name, sealed with the copies key, which every device signed in to the account holds and nobody else does.

That worked while all of an account's devices used one relay. Since devices began moving to the relay nearest to them, a phone and its computer are seldom on the same one, and a relay hands what an account sends itself only to that account's devices connected to *that* relay. So the account's devices now also meet in a room of their own.

```
   Phone (relay A)                                 Computer (relay B)
        |  copy, read mark, "what did I miss?"           ^
        +--> to own name on relay A  (B never sees it)    |
        |                                                 |
        +--> own room  ===== rooms are kept in one =====> own room
             (kept a month)      place for all of
                                 Uplink's relays
```

The room's name and token are made from the copies key and the account's public key, so only the account's devices can find it, and the relay lets into it, and keeps what is sent there from, only connections signed in as that account. What is marked to be kept stays a month; a device joining asks for what was kept since the last time it was handed everything. Each frame carries the name of the device that sent it, and a device that comes into the room says so, so the others learn the account has another device.[^6]

> **Not yet.** Devices split between Uplink's relays and a self-hosted relay keep their rooms in two places, and still don't meet. Part Three covers devices in sync in detail.

#### In short

- The account is twelve BIP-39 words; from their seed come the account's Ethereum-style address, the P-256 identity, and every other account key.
- The relay keeps a backup sealed twice (password via Argon2id, and the seed), and can open neither.
- The identity's name, the hub id, is a hash of its public key and is the same on every device: it names the account, not a device.
- A device names itself three ways: a hub device name, an account device number, and an id in its secret store for anything that must run on exactly one device.
- Devices are added by signing in, scanning a code, or (for an Android phone's computer) pairing and then taking on the phone's identity; they stay in step through copies sent to the account's own name and its private room.

[^1]: An attacker's best attack on the secp256k1 key is about 2^128 work either way, so more words would add burden without strength.
[^2]: The how-accounts-work page in the user docs puts it plainly: the server keeps your username and the sealed backup, and never sees your words, your password or your messages.
[^3]: The proof format is documented for outside checkers: ECDSA P-256 with SHA-256 over a fixed header, the DID, the time and the statement, up to 280 characters.
[^4]: The fix, a per-device id kept in each device's own keychain, went out in 0.12.93.
[^5]: This closed a design gap where a pairing key never changed, so a copy of it from either side let someone pass for the computer as long as the two stayed paired.
[^6]: The room design shipped in 0.13.39 (2026-12-07). Each device remembers up to eight of its account's devices heard in the room, as many as a relay holds under one name at once, each for sixty days after it was last heard.

### 4. What is kept where, and on which platform

The last two chapters described what moves. This one describes what stays: what each device keeps, in which of its stores, what is backed up and what deliberately isn't, and what never leaves the device at all. Then it turns to the platforms, because where things are kept, and what a device can do, is exactly where Android, iPhone, computers and browsers differ.

#### The shape of it

Every Uplink device has the same four kinds of storage, though each platform provides them differently.

```
 +-----------------------------------------------------------------+
 |  Device                                                         |
 |                                                                 |
 |  +------------------+   +------------------------------------+  |
 |  | Choices          |   | Secret store                       |  |
 |  | settings, lists, |   | identity key, recovery words,      |  |
 |  | small state      |   | forward-secrecy keys, circle keys, |  |
 |  | (may be backed   |   | Direct node key                    |  |
 |  |  up by the OS)   |   | (never in any backup)              |  |
 |  +------------------+   +------------------------------------+  |
 |                                                                 |
 |  +------------------+   +------------------------------------+  |
 |  | Conversations    |   | Files out of any backup            |  |
 |  | Android: its own |   | each space's messages, the relay   |  |
 |  | SMS database;    |   | ledger, routes used, a paired      |  |
 |  | elsewhere: the   |   | computer's sealed cache            |  |
 |  | app's own file   |   |                                    |  |
 |  +------------------+   +------------------------------------+  |
 +-----------------------------------------------------------------+
            |  sealed only
            v
 +-----------------------------------------------------------------+
 |  Relay: sealed backup . sealed packets held for a while .       |
 |  usernames and handles as hashes . rooms' kept messages, sealed |
 +-----------------------------------------------------------------+
```

> **Key idea.** The line that matters runs between the choices and the secret store. Operating systems copy an app's choices into backups and onto a person's next phone. So nothing that would let someone read a message is ever kept with the choices.

#### The four stores

##### Choices

The app's choices are a flat set of named strings: settings, the look, what was switched on, small lists, the routes switched off, a device's names on the network. On Android they are the platform's own preferences file, which the native side reads too where a choice is its to act on (whether to send delivery reports, what a notification previews). On other platforms they live inside the app's own store.

Writes are batched: several changes made together become one write of the newest values, because writing the whole file for each change once made the app slow.[^1]

##### The secret store

Everything that would open a message lives in the platform's secret store:

| Kept here | Why it never goes in the choices |
|---|---|
| The identity's private key | It is who the account is |
| The recovery words, and the key the password makes | They are the account itself |
| Forward-secrecy keys | Their whole point is to be deleted; a backup copy would defeat them |
| Circles' and spaces' keys | They open those groups' messages |
| The Direct network's node key | It is how a device proves itself on the Direct network |
| The per-device id | It must be one device's alone |

Which secret store depends on the platform:

| Platform | Secret store |
|---|---|
| Android | Android Keystore; the identity's key is held under a Keystore key, as the phone's encryption always held it |
| iPhone, Mac | The Keychain |
| Windows, Linux | Files in the app's own folder, which the app closes to every other account on the computer before writing anything in it |
| Browser | The browser's database, every record sealed (below) |

> **Careful.** A Mac build signed to run on one machine only (a developer's build) loses its Keychain items' trust each time it is rebuilt, so such builds keep keys in the app's folder instead. Release builds use the Keychain.

> **Note.** An iPhone's Keychain can't be read before the phone's first unlock after a restart. If the app wakes before then, it seals the old way, without forward secrecy, and tries again every half minute and whenever the app comes back.

##### Conversations

Where conversations live is the clearest difference between platforms.

- **On Android, texts live only in Android's own SMS and MMS database.** Uplink keeps no copy of them. That is why switching texting apps loses nothing, and why a paired computer has to ask the phone for every text.
- **Friends' chats by username, on every platform, and everything on an iPhone, a lone computer or a browser,** live in the app's own state: one JSON document holding the conversations, the choices, friends and the circles' and spaces' keys. On an iPhone or a computer it is a file in the app's folder, written beside itself and moved into place so it is never half written; in a browser it is a record in the page's database.

If that state is there but can't be read, the app refuses to start rather than write over it, and keeps the unreadable copy aside.

##### Files out of any backup

Some things are too large or too private for the choices, and have no business in a backup. They go in a folder each platform promises not to back up:

| Platform | Folder |
|---|---|
| Android | The app's no-backup folder |
| iPhone | The app's Caches folder, which iOS never backs up |
| Mac | The person's Caches folder, which Time Machine leaves out |
| Windows | The local, non-roaming application data |
| Linux | The cache folder |

What goes there:

- **Each space's messages**, a file per space. The relay keeps a month of each space; a device keeps its own copy too.[^2]
- **The relay ledger**: what went to each friend and came from them, without a word of any message, for comparing over Direct links to see whether the relay dropped anything (Part Three).
- **Which route each conversation is on**, for a week.

A paired computer's cache of what it read from the phone lives in its own folder, every file sealed with AES-256-GCM under a key made from the pairing key, which is in the Keychain. Unpairing deletes it.

#### The browser: a special case

A page in a browser has no folder and no secret store. It keeps everything in its own IndexedDB database, and every record there (the state, the identity's key, every secret) is sealed with AES-256-GCM under a key the browser made for the page as *non-extractable*: the page's own code can use it but can't read its bytes.

That is real protection against some things and not others, and the app says so plainly:

| It protects against | It does not protect against |
|---|---|
| Reading the database's files without the browser | A script slipped into the page, or an extension allowed to read and change pages on that address: either can ask the browser to open every record, just as the app does |
| | A copy of the browser profile, in Chrome, Edge and Firefox, which keep the key among the profile's files (Safari wraps it with a Keychain key) |

So a browser keeps less. It never keeps the recovery words or the password's key; they are opened from the backup with the password each time they are needed and forgotten again. It does keep the password-sealed copy of the backup (so a long password matters there) and the copies key, which opens the copies the account's devices pass each other and never changes. Signing out deletes the whole database and asks the server to clear the site's storage.

> **Tip.** On a shared computer, use a private window for the web app, or clear the browser's data for it afterwards. The browser may keep a deleted database's bytes among its files for a while.

#### What never leaves the device

| Never leaves | Except |
|---|---|
| The identity's private key | Inside the sealed backup on the relay; across a paired computer's sealed link when it takes on the phone's identity |
| The recovery words | Inside the sealed backup; to a new device by scan-to-sign-in, sealed, behind the phone's lock |
| The password | Never: it is stretched on the device and only a proof is sent |
| Forward-secrecy keys | Never, not even in the backup |
| The Direct node key, and where friends' devices are | Never, not even in the backup |
| The ledger and routes used | Never |
| Texts on Android | Only to a paired computer, sealed, on request |

> **Architecture.** The backup on the relay holds the identity, the words, the profile, friends and circles, sealed twice, and is brought up to date at most once a day as the app starts. It deliberately does not hold forward-secrecy keys: a new device restored from it makes its own, which is what forward secrecy requires.

What the relay itself holds, and can see, is Part Four's subject and Part Two's threat model. In short: sealed things it can't open, and usernames and linked handles as one-way hashes.[^3]

#### The platforms

The same app runs everywhere, but each platform allows different things. This is where the answerers from the first chapter of this part, and the routes from the second, meet the real world.

##### At a glance

| | Android | iPhone | Mac | Windows | Linux | Browser |
|---|---|---|---|---|---|---|
| Texts (SMS, MMS, RCS) | Yes | No | Paired with Android | Paired with Android | Paired with Android | No |
| Relay route | Yes | Yes | Yes | Yes | Yes | Yes |
| Direct route | Yes | No | Yes | Yes | Yes | No |
| Local network route | Yes | No | Yes | Yes | Yes | No |
| SMS route | Yes | No | No | No | No | No |
| Tor | Yes | No | Yes | Yes | Yes | No |
| Through another relay (hop) | Yes | Yes | Yes | Yes | Yes | No |
| Woken when closed | Data text, and a background check | Push | Runs open | Runs open | Runs open | No |

##### Android

Android is the only platform where Uplink can be a texting app. It asks to hold Android's **SMS role**, the default texting app, which grants reading and sending texts without further asks; a phone that skipped texts during setup runs without it, with friends, circles and the other networks as usual. It can also sit beside Google Messages, reading the SMS database and Google Messages' notifications with the permissions asked for that.

Android is also the phone that can be woken best. A friend's app can send a bare **wake** data text, unsealed and at most once every ten minutes per person, and a background check can look at the relay for anything held.[^4]

> **Careful.** Android cuts background network access hard, and after a long deep sleep the app may not get its network at all until opened. A paired computer shows what is waiting as "Waiting for your phone". Letting Uplink run in the background, from Settings › Computers › Battery use, is what keeps a paired computer's texts flowing overnight.

A phone's Direct node runs only when there is a reason (a send of its own, a meeting it asked for or answered, the relay gone while the app is in use), and stops two minutes after the last. Its local network route runs only while the app is in use, and has to hold a multicast lock while it listens, because Android's Wi-Fi drops broadcasts otherwise.

##### iPhone

iOS lets no app read or send texts (outside the EU, where iOS 26 gives the default messaging app a way), and the Google Messages bridge needs an Android phone. So an iPhone is always a device of its own: friends by username, circles, spaces, calls, files, all over its own network, and no texts.

| Missing on iPhone | Why |
|---|---|
| Texts | iOS doesn't allow it |
| Direct, Tor | The app carries no Rust core library on iPhone yet |
| Local network route | Saying something to a whole network needs an entitlement Apple grants app by app, not yet asked for |
| Restarting after sign-in | iOS won't let an app restart itself; the person is asked to |
| On-device model summaries | Would need a newer iOS than the app supports |

iOS stops an app's connections soon after it leaves the screen, so an iPhone is woken by **push**: it gives the relay its Apple push token, and when something is held for it the relay asks Apple to show "New message". The notification says only that something came; the relay can't read what.

> **Note.** An iPhone can still hide its address from its relay by going through another relay (the hop), which needs no native library.

##### Computers

A Mac, Windows or Linux computer starts in one of three modes, decided before the first screen:

1. **Of its own**: no phone paired. It is exactly an iPhone's answerer, with friends, circles, calls, files and the outside networks.
2. **Paired, following the phone**: texts, friends and settings are all asked of the phone.
3. **Paired, with the phone's identity**: texts from the phone, everything else its own (the previous chapter).

Computers are where the helpers live: the Go bridges run as child processes, the Direct node stays up whenever the route is on, and the local network route runs whenever it is switched on. Some platform details differ: Signal and WhatsApp are on the Mac; live captions on Windows depend on its speech recognition for the language; Linux records voice messages through whichever recorder the desktop has, and has no title bar of Uplink's own. All three update themselves, checking every hour.

##### The browser

The web app is a full client in a page. It behaves as a device of its own with the storage described above, and leaves out what would need a folder, a helper program, native code, or a loopback proxy: no Direct, no local network route, no Tor or hop, no bridges, and calls only where its build has them. With no Direct route to compare it over, it keeps no ledger either.

> **Why it's built this way.** One codebase on six platforms is only possible because each missing piece fails soft. A route that can't exist here simply isn't made, a feature that needs a native piece asks whether it is there, and every screen leaves out what the device can't do rather than offering it and failing.

#### In short

- Every device has choices, a secret store, its conversations, and files out of any backup; only the choices may be copied by the operating system.
- Keys, recovery words, forward-secrecy keys and the Direct node key live in the secret store: Keystore on Android, Keychain on Apple devices, closed files on Windows and Linux, sealed records in a browser.
- Android's texts live only in Android's own database; everything else lives in the app's own state.
- A browser keeps less (no words, no password key) and says honestly what its sealed storage can't protect against.
- Android texts and wakes by data text; an iPhone has no texts, no Direct, no local network and is woken by push; computers host the bridges and the always-on routes; the browser leaves out anything native.

[^1]: The performance audit found that every write of a choice rewrote the whole file and redrew the whole app. Now a change to a value it already has does nothing, and several changes together are one write.
[^2]: Before 2026-12-05 a device kept a space's newest 300 messages in its choices, thumbnails included, all rewritten on every message. A browser still keeps them in its choices.
[^3]: A verified phone number is the exception the design notes call out: it is kept as a hash too, but phone numbers are few enough that a hash can be worked back, so the server should be thought of as knowing a verified number.
[^4]: The wake text carries nothing: it is not sealed, asks for no answer and goes only by SMS. It exists to get a closed Android app to connect and collect what the relay holds.

## Part Two: How security works

Uplink's promise is short: what you say is opened only on the devices of the people you said it to. This part is how that promise is kept, and where it stops.

It starts with the building blocks: the handful of standard algorithms the app uses, the keys an account holds, and how one message is sealed, authenticated and opened. Then it follows the keys through time: forward secrecy, which makes a key stolen tomorrow useless against what was recorded today, and post-quantum encryption, which does the same against a computer that does not exist yet. Groups, circles, files and calls each need something different, and get a chapter of their own. The last chapter is about the edges: keys kept on a device, the app lock, what to do when a device has been copied, hiding your address with Tor or a second relay, what every party in the system can still see, and a plain threat model with its known gaps.

Nothing here asks you to trust a server. Where something rests on trust, or isn't finished, the text says so.

### 5. Keys, primitives and the seal

Every protection in Uplink is built from a small set of standard algorithms and a short ladder of keys. This chapter sets out both, then follows one message from the moment it is sealed to the moment it is opened, and ends with the ways two people can check that nobody is sitting between them.

#### The shape of it

An account is not one key but a family of them, each made for one job and kept apart from the others. Some last for the life of the account. Some last six hours. Some last for one packet and are never written down.

```
  twelve recovery words (128 bits)
        |
        +--> BIP-39 seed --> secp256k1 key --> account address (0x...)
        |                                      signs account records on the relay
        |
        +--> HKDF "identity" --> P-256 identity key --> install name (16 bytes)
        |                          |                 signs: relay sign-in, vouches,
        |                          |                 circle manifests, move statements
        |                          +--> ECDH with a friend's identity --> pair key
        |
        +--> HKDF "mine" --> key for copies between your own devices
        +--> HKDF --> My files drive, files sent to friends, backup seal

  per device, random, never from the words, never backed up:
        prekeys (P-256 + ML-KEM-768), new every 6 hours, deleted at 38 days
        circle inbox (P-256 + ML-KEM-768), new every 7 days

  per packet, never stored:
        one-off P-256 key pair, random 32-byte content key
```

The top half can be rebuilt from the words on any device. The bottom half can't, on purpose: that is what forward secrecy stands on (next chapter).

> **Key idea.** Long-lived keys say *who* you are. Short-lived keys protect *what* you say. A thief who gets the first can pretend to be you from then on, but cannot open what was recorded before.

#### The primitives

Uplink uses no cipher of its own invention. Everything is a published standard, and the app's own implementations are held byte for byte to reference implementations and published test vectors.

| Job | Algorithm | Where it is used |
|---|---|---|
| Key agreement | ECDH on P-256 | pair keys, forward-secret one-off keys, circle key boxes, the paired computer's link |
| Post-quantum key agreement | ML-KEM-768 (FIPS 203) | beside P-256 for friends' messages and circle key boxes |
| Signatures | ECDSA on P-256 with SHA-256 | relay sign-in, vouches, signed statements, circle headers and manifests, move statements |
| Sealing | AES-256-GCM, 96-bit nonce, 128-bit tag | every message, file chunk and backup |
| Key derivation | HKDF-SHA256, HMAC-SHA256 | every key made from another |
| Hashing | SHA-256; SHA-512 for safety numbers | names, commitments, fingerprints |
| Password stretching | Argon2id | the account password, the app lock's PIN |
| Recovery words | BIP-39, BIP-32, secp256k1, Keccak-256 | the account's Ethereum-style address |
| Randomness | Fortuna, seeded from the system's secure random | every key, nonce and id |

##### Why P-256

P-256 is the curve the platforms themselves support. On an Android phone the app's own key pair is the one its SMS encryption already keeps in Android's protected store, and the phone's native code and the shared Dart code are held to make the same pair key from the same two key pairs.[^1] P-256 signatures can also be checked natively on Monad, which is what lets a username record on the chain be changed only by the identity's own key (Part Six covers it).

##### A faster AES-GCM

The first version of the app used a widely used Dart cryptography library for AES-GCM, and its GHASH (the part of GCM that computes the tag) ran at under 2 MB/s. Every file sent to a Files space went up and came down at that speed, whatever the connection. So the app carries its own GCM: the same bytes, with GHASH done by the 4-bit table method that most C libraries use, on two 64-bit halves. It is about ten times faster.

There is a catch. In a browser, Dart's integers are JavaScript's numbers, and bitwise operations keep only 32 bits of them. The fast code would run there and produce wrong tags with nothing to say so. So a browser build uses the library's own slower GCM instead. Tests hold each version to the other, to the library, and to the answers printed in the GCM paper.

> **Why it's built this way.** Writing your own implementation of a standard is risky; writing your own *algorithm* is reckless. Uplink does the first only where speed made it necessary, and only with a reference to be checked against at every build.

#### Your identity

##### Recovery words

A new account starts with **twelve BIP-39 words**: 128 bits from the system's secure random, with a 4-bit checksum. Twelve, not twenty-four, because 128 bits already matches the strength of the key they make, and every extra word written by hand is another chance to copy one wrong.

From the words come:

- **The account address.** BIP-39's seed, then BIP-32 down Ethereum's first account path, then the secp256k1 key's address in EIP-55 form. The same words in an Ethereum wallet show the same address.
- **The Uplink identity**, a P-256 key made from the same seed by HKDF with its own label, retried with a counter in the one-in-four-billion case that the result is not a valid key. So a device restored from the words alone is the same identity.
- **Keys for the account's own business**: the key your devices seal copies to each other with, the My files drive's seed and signer, the seed for files sent to friends, and the key the backup's second copy is sealed with. Each comes from HKDF with a label of its own, so knowing one says nothing about another.

An install's **name** on the network is the first 16 bytes of the SHA-256 of its compressed public key, written as 32 hex digits. Nothing of the key can be worked back from it.

##### Signing in to a relay

A relay must never let anyone connect as an identity without its key, because the relay hands every packet addressed to a name to whoever is connected under it. So the sign-in is a challenge:

1. The relay sends a fresh random number.
2. The app signs a fixed greeting followed by that number with its identity key. The newer form of the greeting also includes the host name of the relay dialled, so a signature made for one relay is worthless at another.
3. The relay checks the signature against the public key the app presents, and that the key makes the name.

The relay then stamps every packet it passes on with the name it authenticated, and a receiving app drops any packet whose own "from" field disagrees with that stamp.

##### The account backup

So that a new device can sign in with a username and password instead of the words, the relay keeps a backup of the account: the words, the identity key, the key for Uplink's own lists, and the friends and circles, as compressed JSON. It is sealed twice with AES-256-GCM:

| Copy | Key | Opens with |
|---|---|---|
| Password copy | Argon2id of the password: 64 MiB, 3 passes, 1 lane, 16-byte random salt | the password |
| Seed copy | HKDF of the words' seed | the recovery words |

Each sealed copy is bound, through GCM's additional data, to the account's address and to which copy it is, so a blob moved to another account or swapped between the two kinds does not open. The Argon2id settings travel with the blob, so they can be raised later without stranding old backups.

The relay never sees the password. Before it hands over the password copy, it asks for proof that the asker knows it: a value derived from the password's key by HKDF under a label of its own, which opens nothing. The relay keeps only the SHA-256 of that proof.[^2]

> **Careful.** The words open everything. A backup protects against losing a device; it does nothing against someone who has read your words. Write them down, keep them off screens, and never type them into anything but Uplink.

#### Two kinds of seal

Every message between installs travels as an **envelope** inside a **packet**.

The envelope is a small JSON object: an id of eight random bytes, a kind (`text`, `ack`, `call`, `room`, `typing`, `group` and many more), the sender's clock time, a body, whether an answer is wanted, and, in most envelopes, the sending device's newest prekey offer. A kind a build doesn't know is passed over, not treated as an error, so newer builds can say more.

The packet wraps it:

```
  whole packet
  [1 byte: version (high 4 bits) | flags (low 4 bits)]
  [16 bytes: sender's install name]
  [the envelope, sealed]

  flags: 1 sealed   2 a part of a larger packet
         4 sealed for forward secrecy   8 passed on unopened by a sibling device

  a part (for routes that carry little at a time)
  [version | flags | 2][16: sender][4: which packet][1: part number][1: of how many][piece]
```

A packet too big for a route crosses in up to 255 parts. The receiver joins them in any order, but keeps an unfinished packet only 10 minutes and holds at most 64 unfinished ones, so a route anyone can send over (SMS) can't be used to fill the phone.

##### The pair seal

The simpler seal uses the **pair key**, which two installs both arrive at without ever sending it:

1. ECDH between my identity's private key and your identity's public key gives a shared 32-byte secret.
2. HKDF-SHA256, salted with both public keys in a fixed order (the lower first, so both ends agree), makes the conversation key.
3. A further HKDF step with the label "pair" makes the key packets are sealed with.

A packet sealed this way is 12 random bytes of nonce followed by AES-256-GCM's output and tag, with a fixed protocol label as additional data. Only the two of you can make the key, so only the two of you can make a packet that opens: the seal is also the proof of who sent it.

The pair seal is still used for things worth nothing to an eavesdropper (acknowledgements, and a device's request for fresh keys), for packets over routes too small for anything more (data texts over SMS), and for the first contact with someone whose devices have not offered a prekey yet.

##### The forward-secret seal

Everything else between friends, and between your own devices, uses the forward-secret seal: a fresh key pair for the one packet, a random content key wrapped separately for each of the recipient's devices, and optionally a post-quantum secret mixed in. The pair key is still in it, as the salt of every wrapping, so the sender is still authenticated exactly as before. The next chapter takes it apart.

#### Opening a packet

When bytes arrive by any route, the receiving app works through them in a fixed order, and gives up silently at the first thing that is wrong.

1. **Parse.** A packet of another version, or one cut short, is dropped.
2. **Check the stamp.** If the route vouches for a sender (the relay's stamp), the packet's own sender must match it, or for a packet a sibling passed on, the account's own name.
3. **Join parts**, if it came in pieces.
4. **Require a key.** A sealed packet from someone no key is held for is dropped. From a stranger, only a greeting is looked at at all.
5. **Open.** Forward-secret packets go to a worker that opens them off the screen's thread; pair-sealed packets are opened directly. A packet that fails to open is dropped, not answered.
6. **Refuse the unsealed.** From someone a key is held for, only what was sealed with it is believed: anything else could be anyone's.
7. **Answer.** If the sender wants to know it arrived, an acknowledgement goes back, every time, because the first acknowledgement may be what was lost.
8. **Drop duplicates.** The same envelope id from the same sender is handed on once.

Packets are handled one after another in the order they came, so a ring, its cancellation, or a message and its edit can't be reordered by one packet taking longer to open than the next.

##### Replays

A relay can always resend old packets, so replay protection is layered:

| Layer | What it remembers | For how long |
|---|---|---|
| In-memory duplicate list | the last 2,000 envelope ids, by sender | until the app restarts |
| Forward-secret replay list | a tag of each one-off key opened, the newest 5,000 | across restarts, until that prekey is deleted |
| Prekey deletion | nothing at all | after 38 days a packet sealed to that prekey can't be opened by anyone |

A replayed packet is acknowledged again (so the sender stops resending) but never shown twice. Timing is also checked where a replay could change behaviour: an old-sealed packet counts as evidence that a friend has an old device only if its time is within 5 minutes of now, so a recorded packet can't be replayed to switch forward secrecy off.

> **Note.** Messages carry the sender's clock time, sealed inside the envelope. The relay adds no time of its own to room packets, which matters for circles (chapter after next).

#### Checking who is on the other end

Everything above proves a message came from the key you hold for a friend. It can't prove that key is really your friend's. Someone who controlled the relay at the moment you first added a friend could hand you a key of their own. Software alone can't rule that out; people comparing numbers can.

##### Safety numbers

Every pair of friends has a **safety number** of 60 digits, shown in twelve groups of five and as a QR code. It is built as Signal's is:

1. Each side's half is 30 digits, made from that side's identity key and name by 5,200 rounds of SHA-512, so finding another key with the same half costs that many hashes per guess.
2. The two halves are put in order, lower first, so both phones show the same sixty digits.

Compare them in person or on a call you trust, or scan the other phone's code. A match marks the friend as verified; if their key ever changes (they started over, or someone swapped it), the mark goes. Texts sealed with a phone number have their own 30-digit number over the phones' SMS keys.

> **Tip.** You need to compare a safety number only once per friend, and only for people you talk to about things that matter. Do it the first time you meet after adding them.

##### Signed statements and vouches

An account's public key can be shown as a `did:key` (P-256's multicodec prefix, then the compressed key in base58), so anyone can check a statement without looking anything up. A statement signed in the app is a short text block carrying the signer's did:key, the time to the second, and an ECDSA signature over a fixed first line, the account, the time and the tidied statement. It can be checked with nothing but Node's built-in crypto.

A **vouch** is a signed "I have checked this friend's key": it names the voucher, the friend and the friend's exact key, says yes or no (a withdrawal), and carries the time. It is good for 365 days from that time, travels sealed to friends, and is counted by a viewer only when the voucher is the viewer's own friend. The relay sees only sealed envelopes and can forge none of it.

> **Key idea.** Every kind of thing an identity signs starts with words of its own: a sign-in, a statement, a vouch, a circle header, a move. A signature made for one can never be passed off as another.

#### In short

- Uplink uses only standard algorithms: P-256, AES-256-GCM, HKDF-SHA256, Argon2id, ML-KEM-768, SHA-256 and SHA-512.
- Twelve recovery words make the account's address, its identity and every account-wide key; per-device keys are random and never backed up.
- A relay sign-in is a signed challenge, and the relay stamps each packet with the sender it authenticated.
- The pair key both authenticates and seals; forward-secret sealing keeps it as the salt and adds keys that don't last.
- Replays are caught in memory, across restarts, and finally by deleting the keys they would need.
- Safety numbers and vouches are how people, not software, rule out a key swapped at the start.

[^1]: The shared code and the Android code are tested against the same made-up key pair to produce identical bytes.
[^2]: The relay's account records are described in Part Four. What it stores for the password is a SHA-256 of a derived proof, never the password or the key that opens the backup.

### 6. Forward secrecy and post-quantum

Sealing a message is the easy part. The hard question is what happens later: when a device is stolen, when recovery words leak, when a computer that can break today's curves is finally built. This chapter is about time. It explains how Uplink makes recorded traffic useless to someone who gets the long-term keys afterwards, and how it adds a second, quantum-resistant key beside the first so the same holds against a future machine.

#### The shape of it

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

#### Why it was needed

Before forward secrecy shipped in November 2026, a packet to a friend was sealed with the pair key alone, which comes from the two accounts' long-term keys, and copies between your own devices with a key from your recovery words. So anyone who kept the packets (a relay operator, someone who broke into a relay, anyone watching its traffic) and later learned an account's words could open everything that account had ever sent or received, back to the first message.

The design was written against four attackers:[^1]

1. One who **records traffic** through the relay.
2. One who **later gets long-term secrets**: the words, the backup and its password, the identity key, or a device and everything on it at that moment.
3. One who **is an active relay**: it can drop, delay, reorder and replay packets, but can't connect as an identity without its key.
4. For circles, **a removed member** with a changed app, who keeps every key they were ever given.

It does not try to stop malware running on a device while it is in use, someone reading your screen, or the network learning who talks to whom.

#### Prekeys

Each device makes its own P-256 key pair, called a **prekey**. It is random, kept in the device's secret store (the Keychain on Apple devices, Android's protected vault), never put in the account backup, and can't be worked out from the recovery words.

| Rule | Value | Why |
|---|---|---|
| A new prekey | every **6 hours**, and only as the device sends something | a copied device's secrets stop working within hours; a sleeping device makes none |
| Others seal to a prekey | while it is less than **7 days** old | a quiet device is not sealed to forever |
| A prekey's private half is deleted | **38 days** after it was made | 7 days of use, plus the relay's longest hold of 30 days, plus a day of margin |
| A prekey dated in the future | refused if more than a day ahead | a bad clock can't pin a key in place |
| Devices remembered per account | up to 8 | the ones heard from longest ago go first |

At one prekey every 6 hours kept for 38 days, a device holds at most about 153 prekeys, around 240 bytes each with its post-quantum seed: under 37 KB in the secret store.[^2]

##### How a prekey is offered

No server hands out prekeys. Each device puts its newest one inside every envelope it seals: its device name, the prekey's id, the public key and the time it was made. Because the offer arrives inside an envelope only that friend could have sealed, it needs no signature and no directory. A relay that knows nothing of forward secrecy carries it unchanged.

A new prekey is written to the secret store before it is used or offered. If the write fails, nothing changes.

> **Why it's built this way.** A server that hands out keys is a server that can hand out the wrong ones. Carrying prekeys inside messages the friend already authenticates means the relay never has a say in which key you seal to.

#### Sealing for every device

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

##### What it costs in time

Each elliptic-curve operation takes a few milliseconds in the app's Dart code; sealing for three devices takes about 20 ms, against about 0.06 ms for the pair seal. So sealing and opening run on one long-lived background worker, not on the thread that draws the screens. Jobs go through it in order. Each has 5 seconds; if the worker dies, waiting jobs are failed, the next one starts a new worker, and a failed job is retried on the main thread so the queue never sticks.

#### When a device can't open a packet

Devices come and go, so a packet will sometimes reach a device it wasn't sealed for: a new device, one back after a week away, or one whose prekey is gone. The device doesn't acknowledge it. It does two things instead:

1. **Asks for a resend.** It sends back a small key-request envelope carrying its prekey, at most every 10 minutes per peer. The sender keeps every sealed envelope that hasn't been acknowledged for 5 minutes (up to 200) and, on such a request, seals them again for the new set of devices. A call ring older than its 35-second ringing time is not resent.
2. **Passes it to a sibling.** It forwards the packet, still sealed, to its own account's name, so another device of the account can open it. This is tightly limited: only if the packet names some other device, each packet once (remembered across restarts), never a packet already passed on, at most 3 bounces, and at most 256 KB per 10 minutes.

##### Falling back to the older seal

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

#### What forward secrecy protects

| Protected | Not protected |
|---|---|
| Recorded messages, friend requests, call setup and groups of friends, against someone who later gets the words, backup, password or identity key | Your message history on the device: whoever has your unlocked phone can scroll it |
| The same against someone who later takes the device, once the prekey is deleted (at most 38 days after it was made, and it was current for at most 6 hours) | Anything sealed the old way: acknowledgements, key requests, data texts, copies for devices that can't do forward secrecy |
| Passive healing: a copier who only records loses new messages once the device has rotated its prekey and friends have heard | Someone who uses a copied identity to sign in as a device: they can offer their own prekeys (chapter after next) |
| Replays, across restarts | Who talks to whom, when, how much, and how many devices each packet was sealed for |

> **Not yet.** One-time prekeys (deleted on first use) or a ratchet per pair of devices would shorten the 38-day window for a stolen device. Both would need the multi-device design to change, and neither is built.

#### Post-quantum: the threat

Every key Uplink agrees comes from P-256. A large enough quantum computer running Shor's algorithm could work out a P-256 private key from its public half. None exists, but traffic can be recorded now and opened later. Forward secrecy doesn't help here: both the one-off key and the prekey are P-256, and both public halves are in the packet or were offered in one.

**ML-KEM** (FIPS 203, NIST's standard since August 2024, derived from CRYSTALS-Kyber) is a key encapsulation mechanism built on module lattices, which no known quantum algorithm breaks. Uplink uses **ML-KEM-768**, the parameter set Signal, Apple's iMessage, Chrome and Cloudflare chose, at about AES-192's strength.

> **Key idea.** Hybrid, not instead. ML-KEM is new, and new schemes have broken before. So it goes beside P-256: each message key comes from both secrets together, and opening needs both. A flaw in ML-KEM leaves today's protection as it is; a quantum computer breaking P-256 still faces ML-KEM.

#### Post-quantum: how it fits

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

##### When it is used

| Rule | Detail |
|---|---|
| The default | on since 0.13.18; a device that chose Standard in 0.13.17, when it was off by default, stays Standard |
| Either side is enough | used with an account if this device, any device of that account, or any of this device's siblings has it on, in both directions |
| Every device must be able | used only when every recipient device has offered an ML-KEM key with its current prekey |
| It must fit | the packet must still fit the largest route (60 KB) |

The ML-KEM public key (1,184 bytes) is offered with the prekey until every device of the other account says it holds it, then stops until the next prekey.

##### Two implementations

The app carries two implementations of ML-KEM-768, held byte for byte to each other and to Go's standard library and OpenSSL:

| Where | Implementation | Time per operation |
|---|---|---|
| Android, Mac, Windows, Linux | Cryspen's **libcrux**, in the app's Rust core; formally verified, constant-time | about 10 microseconds |
| iPhone, browser, older cores | the app's own pure-Dart implementation | about 0.6 to 3 milliseconds |

The Rust side wipes every secret it holds before letting go of it. The Dart side avoids branching on secrets where it can, but makes no constant-time promise; a local attacker timing it closely is outside the design.[^3]

##### What it costs

| What | Extra |
|---|---|
| Each message | 1,088 bytes per recipient device, plus 2 |
| A short text to a friend with a phone and a computer | about 0.5 KB grows to 2.7 KB |
| Key offers | about 6 KB a day per friend talked with |
| A hundred messages a day with that friend | about 220 KB a day more |

All of it runs on the background worker, so nothing feels slower.

##### What it covers

- **Covered:** messages with friends and groups of friends, friend requests, call setup, the copies your devices send each other, and (since 0.13.25) the handing out of circle keys, which covers a circle's chat, call setup and Files entries.
- **Not covered:** the live sound and picture of calls (DTLS-SRTP's own key exchange), texts over SMS and LoRa, encrypted texts with a phone number, acknowledgements and key requests, and anything stored on a device.
- **Identity** is still proven with P-256 signatures. A future quantum computer could use that only to impersonate someone from then on, not to read what was recorded.

> **Not yet.** A post-quantum identity signature (ML-DSA) for account keys and circle manifests, headers and inboxes is not built. Signal and Apple have made the same choice so far.

#### In short

- Each device makes a random prekey every 6 hours and deletes it at 38 days; recovery words can't recreate it.
- Each packet gets a one-off key and a content key wrapped once per recipient device, with the pair key as salt to prove the sender.
- Devices that can't open a packet ask for a resend and pass it to a sibling; old builds lose access after 20 December 2026 rather than weaken everyone.
- Post-quantum adds an ML-KEM-768 secret beside every ECDH secret, on by default, at about 1.1 KB per device per message.
- Neither protects history stored on a device, metadata, or call media.

[^1]: The full design, with its review findings, is in the repository's forward secrecy design note.
[^2]: The rotation was once a day; it was shortened to six hours on 5 December 2026, and the 38-day lifetime was set when the relay's hold grew from 7 to 30 days in 0.13.17.
[^3]: On an Apple M-series Mac, the Dart implementation takes 0.6 to 0.7 ms per operation in the development VM, 1.1 to 1.8 ms in a release build and 2.5 to 3.1 ms in a browser. Sealing a text for two devices went from 7.8 ms to 10.7 ms; P-256 is the slow part.

### 7. Groups, circles, files and calls

A message to one friend is sealed once per device. That doesn't scale to a circle of ten thousand members, a large file, or a live video call. Each of these gets a different design, chosen for its size and its shape. This chapter walks through them: groups of friends, which reuse friends' sealing; circles, which share a key that changes; files, which are sealed in chunks; calls, which use the web's own media encryption; and two smaller links, the paired computer and encrypted texts.

#### The shape of it

| What | How it is sealed | Who holds the key | Forward secret? | Post-quantum? |
|---|---|---|---|---|
| Groups of friends | once per member, as a friend's message | each pair of members | yes | yes |
| A circle's chat, calls' setup, Files entries | a shared epoch key, renewed weekly and at every removal | every member device still in | no | the key's hand-out, yes |
| A file | its own random key, in 256 KiB chunks | whoever holds its description | as its description | as its description |
| Call sound and video | DTLS-SRTP, keys agreed per call | the devices in the call | per call | no |
| Paired computer link | per-connection keys, a new link key each time | the phone and the computer | yes | no |
| Encrypted texts over SMS | the two phones' SMS keys | the two phones | no | no |

> **Architecture.** Nothing in this table is new cryptography. Every row is the same three building blocks (P-256 agreement, HKDF, AES-256-GCM) arranged for a different size, or a standard protocol (DTLS-SRTP) used as browsers use it.

#### Groups of friends

A group of friends is small (fifty members at most) and lives on its members' devices: a name, members and admins. It is not a group text, and nothing in it ever goes as an MMS.

Each message to a group goes as **one envelope to each other member**, sealed exactly as a message to a friend is: forward secret, post-quantum where it is in use. Two members who aren't friends still share a pair key, because each has the other's public key from the group's membership list, which came from an admin.

Membership travels as a "state" envelope from an admin: the name, the members with their keys, the admins, and a counter that goes up with each change. A device takes a state only from an admin of the group as it holds it, and only one with a higher counter. A device not yet in the group takes one only from a friend who is an admin of it, so nobody can be put in a group by a stranger.

> **Note.** The trust model is plain: a member is whoever an admin says they are. Safety numbers between members who aren't friends are not part of groups.

#### Circles: a key the members share

A circle can have thousands of members. Sealing every message for every device would be slow and huge, so its members share a key. The interesting part is how that key changes.

##### The seed and the epochs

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

##### Making a new key

When it is time (a ban or kick, the weekly schedule, or an admin's press), an owner's or admin's device:

1. Makes a random 32-byte key for the next epoch and a **commitment** to it: an HMAC under the key over the seed and epoch number.
2. Signs a **header** naming the circle, the epoch, the commitment, who made it, when, and which generation of the admin list they signed under. Members believe a header only if the circle's owner or a current admin signed it.
3. Seals the key separately to each eligible member device's **inbox** (below) in a **box**: ECDH between a one-off key and the inbox, HKDF salted with the circle's base key over a label naming the circle, epoch, commitment, member and device, then AES-GCM. Where the inbox offers an ML-KEM key, an ML-KEM secret joins the ECDH one.
4. Posts the header and the boxes in the circle's room, up to 200 boxes or about 50 KB per message. The relay keeps these for devices that come in later.
5. Names the new epoch in the circle's signed manifest, so a brand-new device knows a key exists that it lacks.

A box is believed only if its key matches the commitment in a signed header, so a removed member can't hand out a key of their own.

##### Inboxes

Each member device holds a random **inbox** key pair for receiving circle keys, kept in its secret store and not made from the recovery words. It announces the inbox in each circle's room, signed by its identity. Every week the device makes a new inbox and announces it; the old one is kept 38 days so boxes already on their way still open.

> **Why it's built this way.** Whoever copies a device holds its inbox, and every key boxed to that inbox afterwards would open for them too. Renewing the inbox weekly means a copy stops receiving new circle keys soon after, without anyone noticing the theft.

##### When a new key is made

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

##### Rules that keep a removed member out

- **Never seal under an older key.** A device that knows a newer epoch exists than it holds seals nothing in the circle's spaces. It keeps up to 100 items waiting, asks for the key, and sends them once it arrives. The space shows that it is waiting for the circle's new key.
- **Never accept an older key.** Once a device knows of an epoch, chat and call setup under the seed's key or an older epoch are dropped, after a grace of **2 minutes** for messages already on their way. The relay adds no timestamp to room packets, so "said before the change" can't be told from the packet itself.
- **Unreadable packets wait.** A packet under an epoch the device doesn't hold yet is kept (the newest 200 per room) and opened when the key comes.
- **Who may be given the key.** The owner, admins, the identity's own devices, and anyone the circle has openly seen join, who is not banned and not kicked since they last came in. Someone who slips into the room with the token and is never seen is not handed a key. A kicked member who returns gets only keys made after they came back.
- **A banned member who returns through the link** is answered with a statement, signed by an admin's device and valid for 10 minutes, that they are banned, and their app leaves.

The circle's own business (its manifest, joins, inboxes, boxes, requests for keys) stays under the seed's key on purpose, because a device that is behind must still be able to hear that it was removed, or ask for a key. So a removed member can still read the circle's name, spaces and roles, but not what is said in them.

##### Post-quantum boxes

Everything in a circle is symmetric except one step: handing an epoch key to each device, which used P-256. Someone who recorded the room could, on the day P-256 falls, open every box and read everything. So since 6 December 2026, each inbox carries an ML-KEM-768 key beside it (signed by the identity, so nobody can attach their own ML-KEM key to someone else's inbox), and boxes to it are hybrid.

| Circle size | Boxes |
|---|---|
| up to 2,000 member devices | hybrid, about 1,700 bytes each |
| more | P-256 alone, about 250 bytes each |

A device on an older build or set to Standard gets a P-256 box in the same change, so nobody loses access; but one such device is enough to expose that epoch's key to a future quantum attacker.[^1]

##### What circles don't protect

> **Careful.** Circles are not forward secret. Members keep every epoch key they held, so a stolen member's device opens everything said while it was in. A new key keeps a copy out of what comes *after*, never what came before.

- A copy of a member's device reads the circle for at most about two weeks while talk goes on and an admin is online: until its inbox is renewed, then the next key after that.
- Leaving doesn't change the key: leaving can't be told apart from going offline, and anyone with the link can come back.
- A banned member can still see the circle's traffic (who is in its rooms, when and how much is said) and can rejoin under a new identity through an old link, openly; members see it and can ban again. Links can't be revoked yet.
- Browser guests in a circle space don't know about epochs, so after the first new key they can't read the chat.

#### Files

##### Sealing a file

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

##### Where descriptions live

| Place | Description sealed with |
|---|---|
| A file sent in a chat | the chat message itself: forward secret and post-quantum between friends, the epoch key in a circle |
| A Files space in a circle | the circle's newest epoch key, purpose "files" (since 6 December 2026) |
| A Files space outside a circle | a key from the space's seed |
| My files | keys from the recovery words |

In a circle, a member removed after a new key can't open entries written after it, so they learn neither the names nor the keys of files added later. But the relay room and token for a Files space still come from the seed, so they can still reach the log, see how many files there are and how big, and download sealed chunks they can't open.

> **Not yet.** A Files space outside a circle, and a circle's Files space before its first epoch key, are sealed with the seed alone: anyone who once held the seed reads them for good.

#### Calls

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

#### The paired computer

A computer paired with an Android phone (to show its texts) has its own link, sealed on the local network as much as through the relay:

1. Each connection starts with a hello each way: which pairing (a name that says nothing of its key), a fresh random number, and a throwaway public key.
2. Two keys, one per direction, come from the link key, both random numbers and the throwaway keys' agreement.
3. Each frame is AES-256-GCM with a counter as its nonce, never sent. A frame repeated, dropped, reordered or changed doesn't open, and the connection ends. (A relay replaying "send this text" would otherwise text someone twice.)
4. The first sealed frame each way is "ready", proving each side holds the key.

Since 6 December 2026 each connection also makes the key the next connection uses, by HKDF over the old key and this connection's secret, and both sides keep it in a careful order so a dropped connection never strands either. A copy of the link key taken earlier stops working the next time the real computer connects.

#### Encrypted texts over SMS

On Android, texts with another Uplink user can be sealed whatever carries them. One phone sends its key in a single text; the other person accepts it. From then on, texts between those two phones are sealed. The phone's private key is kept encrypted under a key in the Android Keystore, which never leaves the phone's secure hardware. Sealed texts are stored sealed in Android's SMS database and opened as they are shown.

A different key arriving from someone already exchanged with puts the conversation back to "pending": nothing is sealed to a new key until the person accepts it, since a new key is what someone in the middle would send too. A 30-digit safety number checks it.

| Sealed | Not sealed |
|---|---|
| texts with that one person | group texts, picture and voice messages (MMS), and who you text and when, which the carrier still sees |

#### In short

- Groups of friends reuse friends' sealing, one envelope per member, so they are forward secret and post-quantum.
- Circles share an epoch key, made anew at every removal and weekly where people talk, handed out in signed, boxed, post-quantum form; they heal after a copy but are not forward secret.
- Files are sealed in 256 KiB chunks under their own key; the key lives in a description sealed wherever the file was shared.
- Calls are DTLS-SRTP, start through the relay, and go direct only with a friend; their setup is sealed like a message.
- The paired computer's link changes its key every connection; encrypted texts protect words, not who or when.

[^1]: At 1,000 member devices a post-quantum key change is about 1.7 MB in some 35 messages the relay keeps, against about 250 KB on P-256 alone. Past 2,000 devices, post-quantum boxes for 10,000 would be about 17 MB, more than the relay keeps of a room.

### 8. Devices, recovery, metadata and the threat model

The seal is strong; the edges are where security is usually lost. This chapter is about those edges: keys kept on a device, the app lock, noticing that a device has been copied, starting over with new keys when it has, hiding your network address with Tor or a second relay, what every party in the system can still see, and a plain threat model with the gaps that remain.

#### The shape of it

```
                 +-------------------- your device --------------------+
                 |  secret store: words, identity, prekeys, inboxes    |
                 |  app data: history, choices (readable when unlocked) |
                 |  app lock: a door on the screens, not encryption     |
                 +---------------------------+-------------------------+
                                             |
         optional: Tor (Arti) / another relay / the VPN
                                             |
                 +---------------------------v-------------------------+
                 |  relay: sees who connects, to whom, when, how much;  |
                 |  keeps sealed packets up to 30 days                  |
                 +---------------------------+-------------------------+
                                             |
              friends' devices    circle rooms    other relays    the chain
```

Each layer protects something the one above it can't. None protects everything.

#### Keys at rest

| Platform | Where secrets are kept |
|---|---|
| iPhone, Mac | the Keychain |
| Android | the app's protected vault, backed by the Android Keystore |
| Windows | files in the person's own AppData folder |
| Linux, and a Mac build without Keychain access | files readable by the person's account alone (folder closed to others, each secret file closed too) |

Secrets here means the recovery words, the identity key, the password's derived key (so the backup can be re-sealed without asking for the password again), forward-secrecy prekeys with their ML-KEM seeds, circle inboxes and epoch keys, and the app lock's record. Prekeys and inboxes are never in the account backup.

> **Careful.** On Windows and Linux the secrets are protected by the operating system's file permissions, not by a hardware-backed store. Anyone who can read your account's files can read them. Full-disk encryption and a locked screen matter more there.

Message history is a different matter. It is kept readable on the device, because you need to read it. Forward secrecy protects traffic that was recorded, not what is stored.

#### The app lock

The app lock is a PIN of four to eight digits, with the device's fingerprint or face in its place if the person turns that on.

- **The PIN is never stored.** Only a salted Argon2id hash of it (19 MiB, 2 passes) is kept, in the device's secret store, and compared in constant time.
- **Lock after**: at once, or after 1 minute, 5 minutes or an hour away. On a computer a window merely behind another counts as away, but locks no sooner than 10 seconds, so a file chooser or fingerprint prompt doesn't lock it.
- **Wrong tries**: the first four are free; then waits of 30 seconds, 1 minute, 5 minutes, 15 minutes, and an hour from the ninth. The count survives closing the app, and a clock set back can't make a wait longer than it earned.
- **While locked**, notifications say only "New message", and on Android the app switcher shows nothing and screenshots are off. A friend's call can still be answered.
- **It also guards** signing a new device in from your phone, and starting over with new keys.

> **Key idea.** The lock is a door on the screens, nothing more. Nothing is sealed under the PIN. A four-digit PIN can be guessed by anyone holding its hash and the time to try every one; the hash only makes each guess slow. Against someone who can read the device's files, rely on the device's own lock and disk encryption.

Forgetting the PIN means deleting what the app keeps on that device and signing in again with your words or password. Nobody can reset it.

#### Noticing a copied device

Every device of an account holds the words and the identity key. Whoever copies one can sign in to the relay as one more device of the identity, under a device name they make up, and friends will seal to the prekeys it offers. Two checks make that visible.

##### A device that isn't on your list

The account keeps a list of its devices on the relay, each with its name on the relay. Copies between your own devices carry each sender's prekey under that same name. So every 30 minutes, each device that holds the words compares the two, and warns of a device that:

1. isn't on the list, isn't the computer paired to this phone, and wasn't marked as yours;
2. was first heard from at least 6 hours ago (a device signing in lists itself well before then);
3. has offered a newer prekey since, so it is still in use.

The warning is a notification on Android, a row in Settings › Me, and a "Not on your list" section with "It's mine" to clear it.

##### A friend's new device

To read anything a friend sends, a copied device must offer that friend a prekey under its own device name. So each app remembers the device names every friend's account has used (up to 24 per account), and when a new one appears, puts a quiet line in that friend's conversation: their account has a new device. It stays quiet for the first day after first hearing from an account, folds several new devices in a day into one line, and holds back for devices that look like an old build updating or a restore from backup.

| Check | Sees a copy that | Misses a copy that |
|---|---|---|
| Your own list | sends copies to its own account | never writes to its own account |
| A friend's new device | talks to that friend | only reads what the relay holds, or keeps the victim's own device name |

> **Not yet.** Only the relay knows every device signed in under an identity. Relays now note devices missing from their account's list in their logs, but refuse nothing yet; telling the account's devices, and then refusing unlisted ones, are later relay changes.

#### Starting over with new keys

##### Why only a new identity heals

The words, the identity key and the backups together are the whole account. A copier has all three. Anything the person can sign, the copier can sign too, so nothing done with the same identity shuts them out. The only cure is **new words, a new identity made from them, and a signed statement that the old identity is retired in favour of the new**, carried to everyone who knew the old one. As with Signal's and WhatsApp's re-registration, this heals the future, not the past.

##### The move statement

The heart of it is a statement of about 400 bytes:

```
  version
  old identity's name and public key
  new identity's name and public key
  when (milliseconds)
  which listed device of the old account made it (or none)
  old key's signature over all of the above
  new key's signature over all of the above plus the old signature
```

Neither half alone is a move: the old key says it moved, and the new key agrees to that exact signature. Every reader applies the same rules:

| Rule | Meaning |
|---|---|
| Valid | both signatures check, each key makes its name, old and new differ, time at most 10 minutes ahead |
| First seen wins | a reader keeps the first valid move for an old identity, for good |
| Contested | a later valid move to a *different* new identity freezes both: nothing is sent to either until a person chooses |
| Final | an identity that moved is never taken as anyone again; a new one can itself move later, followed for up to 8 hops |

##### The flow

1. On a device the person trusts, Settings › Security › "I think a device of mine was copied". The device's lock and the current password are asked for.
2. **New words**, shown and confirmed; a **new identity** made from them (never the device's current key), and a new account address.
3. **A new password**, required: the old one may have been read on the copied device.
4. **Every derived key changes** with the words, and every per-device secret is made fresh: prekeys, circle inbox, device id.
5. The move goes to the **relay first**, before any device or friend is told, so the relay hears it before anything the thief could learn it from.
6. The relay links the old account to the new with a record signed by both account keys, keeps only a tombstone of the old account, and deletes its sealed backups and device list.
7. **Friends** get the statement (in the clear, since they can't open anything from the new identity until they learn its key from it). **Circles** get it in each room. A circle the old key owns is first handed to the new owner, then the old identity is banned, which makes a new epoch key boxed to everyone but the copier's inbox.
8. **Paired computers** are forgotten and must be paired again. **My files** are copied to a new drive under the new keys and removed from the old.
9. Once every step is done, the old words and identity are deleted. Each step is retried until it succeeds, and history on the device is kept.

##### What the relay does

- Refuses the old identity's sign-in, with the move, and closes every connection it has. **This is what shuts out a ghost device**: the relay never checked the account's list, but it does check the identity, and the identity is now dead.
- Keeps nothing for the old identity, drops what it held, and tells anyone writing to it that it moved.
- Moves the username, its claimed day, linked handles and verified number at once; souls, badges, items and reward claims only after 24 hours with no contest.
- Passes the move to other relays by federation.

##### Racing the thief

The thief sees the move and can make one of their own. Three things are set against that: the relay keeps the **first** valid move per identity; a move made from a device on the account's list ranks ahead of one from an unlisted device; and for **24 hours** any other listed device can press "This wasn't me", which marks the move contested at the relay. A contest is settled by people: each friend compares a safety number and picks.

> **Careful.** If the thief moves first and the person never contests, the thief keeps the friends' trust going forward, just as with a phone thief re-registering a number. The person's own later move will show to every friend as contested rather than be lost silently.

##### Where it stands

The read side (every build checks and follows moves), the relay side (on every official relay) and the write side are built, and starting over is offered to everyone since 7 December 2026.[^1]

> **Not yet.** Some parts of the design are left for later: no friend request is sent automatically to friends on builds too old to read a move; Files spaces outside circles aren't offered a fresh space and copy; friends by phone number aren't sent a new SMS key; and friends aren't asked to vouch again.

#### Hiding your address

The relay sees your device's network address, as any server you connect to does. "Mask my IP address" keeps it from the people you talk to (every call through the relay, direct links only through helpers). Two further ways hide it from the relay itself.

```
  Through another relay              Through Tor
  device --TLS--> hop relay          device --> Arti (in the app) --> Tor circuits
          (sees your address,                 one circuit per service
           not the content)                    .onion relays reached inside Tor
          ----> your relay
          (sees the hop's address)
```

##### Through another relay

The app's connections to its relay go through a second relay, the **hop**, with TLS to your relay inside, so the hop sees your address and which relay you reached, never what you say. Your relay sees the hop's address. A hop goes only to relays on its keeper's list, only on port 443, only to public addresses, and reads, keeps and logs nothing. A second hop can be added so no single relay sees both your address and your relay.

> **Tip.** A hop hides something only if someone other than your relay's keeper runs it. Choose a hop relay run by a different person or organisation.

##### Through Tor

Every connection the app itself makes goes through Tor, using **Arti**, the Tor Project's own Tor in Rust, built into the app's core. Arti runs behind a SOCKS5 proxy on the device's loopback, started only when chosen. Names are resolved at the far end of Tor, never on the device. Each service gets circuits of its own (isolation by the host being reached), so no exit can tie two services together. A relay with an onion address is reached as an onion service, so the connection never leaves Tor.

Tor is in the Android, Mac, Windows and Linux builds, not an iPhone or a browser.

##### What neither way carries

- **Nothing goes around.** While a way is chosen but not working, nothing it would carry goes straight in its place: the app waits.
- **Call media** still goes to the relay's TURN server, which sees your address for a call it carries; Tor carries TCP streams, not live sound. Direct is off while either way is on.
- **App updates** on a computer download directly, never through Tor or a hop; they are checked against a signature, not trusted on the server's word.
- **Other networks' chats** and **push notifications** go as those networks and the system send them.

#### What each party can see

| Party | Can see | Can't see |
|---|---|---|
| **The relay** | which installs connect and when; your address (unless hidden); who sends to whom, sizes, timing; device names and how many devices a packet was sealed for; usernames (kept in plain form for the admin page as well as hashed for lookup); push tokens of iPhones; for a call it carries, the devices' addresses and how much they send; which rooms are joined and how busy they are | what is written, files, call content, your words, your password |
| **A network observer** | that you connect to a relay (or to Tor or a hop), when, and how much | content; with Tor or a hop, which relay |
| **A hop relay** | your address and which relay you reach | content, who you talk to |
| **A friend** | everything you send them; your address only on a direct call or link | your other conversations |
| **Someone in a circle or space** | what is said there while they are in; your name and picture in calls | your address (they always go through the relay) |
| **A removed circle member** | the circle's name, spaces and roles; its traffic patterns; file counts and sizes | anything said, or files added, after the next key |
| **Your other device** | everything: it is you | nothing is hidden from it |
| **The chain** | a username's hash with its holder's identity key, publicly and forever; on-chain transfers and balances of the account's address | messages, friends, circles |
| **The analytics service** | what you do in the app with your username, unless you turn it off; it goes through the relay, so never your address | what you write, files, contacts, other people's names |

> **Note.** A username is short and guessable, so its hash on the chain is effectively public, linked to your identity key. Part Six covers what is on the chain.

#### The threat model

##### Who it defends against

| Attacker | Defence |
|---|---|
| Records all relay traffic | end-to-end sealing; forward secrecy; post-quantum against later quantum attack |
| Breaks into or runs a relay | the relay holds no keys; it can drop, delay and replay, which acknowledgements, duplicate lists and a ledger that compares, over a direct link, what the relay claimed with what friends' devices saw catch; it can't forge or read |
| Swaps a friend's key at first contact | safety numbers, compared once |
| Steals recovery words or the backup later | forward secrecy for recorded messages; starting over for the future |
| Takes a device later | forward secrecy after 38 days; circles heal within about two weeks; the app lock against a casual look |
| Copies a device and signs in as it | warnings on your devices and your friends'; starting over shuts it out |
| A removed circle member with a changed app | a new epoch key they aren't handed; older keys refused after 2 minutes |
| Watches the network for your address | Tor or a hop; Mask my IP address against the people you talk to |

##### What it doesn't defend against

- **Malware on a device in use**, or someone reading your screen.
- **History on an unlocked device**, or on a computer whose files can be read.
- **Metadata at the relay**: who talks to whom, when and how much.
- **Impersonation after the words leak**, until you start over and friends compare numbers.
- **Call media against a future quantum computer**, and identity signatures against one.
- **A banned member returning** under a new identity through an old link; links can't be revoked.
- **Files under a seed alone**: spaces outside circles and before a circle's first new key.
- **Old builds**: until 20 December 2026, a device from before forward secrecy keeps its account on the old seal.
- **Timing attacks on the Dart cryptography** on an iPhone or in a browser.
- **Other networks** whose chats appear in your inbox: they are sealed, or not, as those networks seal them.

> **Why it's built this way.** Uplink chose not to hide metadata from the relay by default: doing so costs speed, battery and reliability for everyone. Instead it gives the relay as little as it can, keeps everything that matters sealed, and puts the stronger tools (Tor, hops, starting over) one switch away for the people who need them.

#### In short

- Secrets live in the platform's secret store, or behind file permissions on Windows and Linux; history is readable when the device is unlocked.
- The app lock is an Argon2id-checked PIN guarding the screens, not encryption.
- Your devices and your friends' warn of a device that may be a copy; starting over with new keys is the only cure, and it is live.
- Tor (Arti) or a hop relay hides your address from the relay; call media and updates still go directly.
- The relay sees metadata but no content; the chain sees usernames and transfers; known gaps are listed, not hidden.

[^1]: The design is in the repository's compromise recovery note. It was built in stages: safety numbers for friends by username, then reading moves, then the relay's side, then the flow itself.

## Part Three: How data travels

Part One drew the shape of Uplink: an app that speaks to the world through a switchboard, which seals every envelope and hands it to one of several routes. Part Two explained the sealing. This part follows the bytes.

It starts with one message, from the moment Send is pressed to the moment the other screen shows it, and counts what is added at each layer. It then opens the connection every device keeps to its relay: how a device signs in, the frames it sends and receives, how it notices a connection that has quietly died, and what happens to a message for someone who is away, including how a closed phone is told. It shows how one person's phone and computer stay in step when they sit on different relays. It covers files, which travel a different way, and calls, which travel a third. It ends with the routes that need no relay at all (Direct, the local network, SMS and LoRa radio), how the switchboard picks between them, and the VPN that can carry the app's own traffic.

The relay's side of all this belongs to Part Four.

### 9. A message's path, in bytes

This chapter follows one direct message between two friends who added each other by username. It starts with the shape of the machinery, then goes through what each layer adds and why, then what happens when things go wrong: a route that fails, an answer that never comes, a copy that arrives twice.

#### The layers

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

#### Step by step

1. **Send is pressed.** An envelope is made first, so the message has a name and a time, and the row is stored under them.
2. **The switchboard seals it** and wraps it as a packet.
3. **The first route that will take it**, normally the relay, is handed the packet.
4. **The relay answers within moments**: passed on, or kept for someone away.
5. **The friend's app opens it**, stores it once, and answers with an acknowledgement.
6. **The acknowledgement comes back**; the tick turns from sent to delivered.
7. **A copy goes to the sender's other devices** (chapter 32).

#### The envelope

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

#### Sealing

The switchboard seals every envelope unless it is told not to, and the only thing it ever sends in the clear is a first greeting to someone it holds no key for. Part Two describes the cryptography. In bytes, there are three outcomes:

| Sealing | When | What it adds |
|---|---|---|
| The pair's key, AES-256-GCM | Answers, and any friend with a device that cannot do forward secrecy | a 12-byte nonce and a 16-byte tag |
| Forward secrecy | The friend's devices have offered fresh prekeys | a one-off key wrapped for each of their devices |
| Forward secrecy, post-quantum hybrid | Both sides use it and every device has offered its ML-KEM key | about 1,088 bytes more for each device sealed for |

The switchboard chooses per message. The post-quantum form is used only if the result still fits the largest route that carries big packets. And where one of the friend's devices can only open the older sealing, it sends a second, older-sealed copy beside the forward-secret one; whichever arrives second is dropped by its name.[^2]

> **Note.** A route that carries only small packets (anything of 512 bytes or less: a data text, a LoRa radio packet) is always given the older sealing, without the prekey. The forward-secret form would not fit.

#### The packet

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

#### The relay frame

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

#### The relay's answer

Every packet sent to the relay is answered on the same connection, matched by its sequence number:

| Answer | Meaning | What the app does |
|---|---|---|
| `ack`, here | Passed to a connected device | Waits for the friend's own acknowledgement |
| `ack`, not here | Kept for a device that is away | Counts it as kept; nothing more is needed |
| `nak` with a reason | Refused | Shows the reason in the conversation; tries the next route |
| nothing in 8 seconds | The relay did not answer | Treated as a failure; tries the next route |

The refusal reasons the app knows include a mailbox that is full, a friend's relay that cannot be reached from this one, a relay that refused it, one that had not yet learnt where this account lives, and a friend who started over with new keys. Each becomes a plain sentence in the conversation.[^4]

#### Waiting for the friend's answer

The relay's `ack` says the relay handed the packet on. It does not say the friend's app opened it. For that, the switchboard waits for an envelope of kind `ack` from the friend, carrying the original message's name.

- On a route whose answers come within moments (the relay, Direct, the local network), the switchboard waits **4 seconds** for it.
- If it comes, the delivery is *acknowledged*, and the tick turns to delivered.
- If the relay said *kept*, the friend is away; that is good enough, and nothing is waited for.
- If the relay said *passed* but no answer came in time, the friend's app is probably slow, not gone. The switchboard does not dial anything new for it, but it will use a direct link that is already open.

The receiving side answers **every** copy it gets, even one it has seen before, because the first answer may be the thing that was lost. It passes the message upward only once.

#### Trying the next route

When a route fails, refuses, or cannot hold the packet, the switchboard tries the next in order (relay, Direct, local network, SMS, LoRa). Two cases change that walk: an urgent message such as a ringing call keeps going after the relay only *kept* it, so a route that wakes a closed phone gets its turn; and once a route has only kept a packet, Direct is used only over a link already open. Chapter 34 gives the full rules.

#### Sending again until answered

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

#### Telling copies apart

A message can arrive more than once: sent again after a lost answer, carried by two routes at once, passed on by a sibling device, handed over again when a device rejoins a room. Three layers of memory catch it:

1. The switchboard remembers the last **2,000** envelope names it passed upward and drops repeats.
2. Forward secrecy remembers what it opened, across restarts. A replayed forward-secret packet is answered but not passed on.
3. The conversation layer keeps the names of the last **1,000** messages it stored, so a message that comes back after a restart is not stored twice.

#### Arrival, in order

On the receiving side, everything every route brings goes through one queue, handled one at a time in arrival order, so a ring, its cancellation and an edit are never reordered. For each packet the switchboard checks the route's stamp against the sender's name, joins pieces, opens it, drops anything unsealed from someone a key is held for, answers it, drops it if its name was seen, and passes it up. If it cannot open a forward-secret packet, it asks the sender for a fresh try (at most every ten minutes per friend) and passes the still-sealed packet to its sibling devices, one of which may hold the right prekey. At most 128 arrivals from the Direct route may wait at once, so a flood from someone's device never holds up the relay's.[^6]

#### What the person sees

The row shows a clock until a route takes the message, *sent* once one has, *delivered* once the friend's app answers, and *failed* if no route took it or three days passed without an answer. If no free route is up at all, an Android phone can send the message as an ordinary text instead.

#### In short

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

### 10. The relay connection, and delivery when you're away

Every online Uplink device keeps one connection open to its relay, and nearly everything social goes over it: messages, copies to the account's own devices, presence, the rooms that circles, spaces and calls are made of, and whatever was kept while the device was away. This chapter describes that connection from the app's side, what happens to traffic for someone not connected, and how one person's devices stay in step across relays.

#### The shape of it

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

#### Signing in

The relay never takes a device's word for who it is. It asks the device to sign.

1. **The relay says hello**, with 32 random bytes (as 64 hex digits) and flags for what it supports.
2. **The device signs** those bytes with its identity key (ECDSA on P-256) and answers with its install name, its 33-byte public key and the 64-byte signature.
3. **The relay checks** that the name is the hash of that key and that the signature is good, then answers `ok`.

The hello also lists what the relay supports, which decides what the app may use: host-bound signing (below), packets marked *nobody wrote this*, reactions and one-member sends in rooms, admins-only rooms, a closed app's look, an onion address for Tor, a pass phrase (with its salt), and the relay's own identity card, signed for the address dialled.

##### Binding the signature to the host

A plain signature over a random number says nothing about *where* it was made. A relay the app was pointed at, or asked a question of, could forward its own random number from the app's real relay, collect the app's signature, and sign in there as the app. So a relay that knows the names it is reached at offers a second version: the app signs a fixed prefix, then the length of the host it dialled, then the host itself (lower case, with a port only if it is not the default), then the random number.

The relay accepts that signature only for a host in its own list. And once it has seen an account sign in this way, it never accepts the older form from that account again, so a signature this app gives to any other relay is worthless at its own.[^1]

##### What the device says about itself

Beside its proof, the device may say **which device** of the account it is (a phone and a computer share one key, so without this a second connection replaces the first), ask for **stamps** on packets the account sends itself (so one device's history goes only to the device that asked), give its **presence mode** if Busy or Invisible, and show a **pass-phrase proof** made from the phrase, the relay's salt and the random number, good for this one connection. The phrase itself never crosses.

##### The `ok`

The acceptance says how many packets wait for this account, the relay's clock, and when it last started (so the app can tell "never sent" from "kept, and lost in a restart"). It may name link helpers for Direct and where this connection's rooms are kept.

The app then says its **first words**, the account's home record and its friends', so a relay that passes messages to others can route from the first packet, and restores everything it had asked before: whom it watches, whether it is away, its push token, every room it is in or looks at. The relay keeps no session; the app rebuilds it every time.

#### Binary frames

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

#### Text frames

| From the app | From the relay |
|---|---|
| `watch`: tell me when these names come and go | `here`, `came`, `went`: who of those watched is connected, then each change |
| `away`, `mode`: put away or in use; Busy or Invisible | `away`, `busy`: the same about a watched person |
| `push`: how to wake this device (an iPhone's token) | `ack`, `nak`: the answer to a packet (chapter 31) |
| `join`, `leave`, `look`, `unlook`: rooms | room words: members on joining, comings and goings, put out |
| `ping` | `pong` |
| `dir`, `home`: usernames, where accounts live | `moved`: someone you wrote to started over with new keys |

> **Note.** Presence is something the app asks for, name by name, and the relay only ever tells a connection about names it watches. When the connection drops, the app forgets everyone it knew to be here until the relay says again.

#### Rooms

A room is a group address on the relay: a 16-byte name and a 32-byte token, derived by the members from a secret only they hold. The first device to name a room sets its token. Spaces, calls and a person's own devices all ride on rooms.

- **Kept packets.** A packet sent as kind 3 is kept by the relay, sealed, for up to **30 days**, the newest **5,000** packets or **32 MB** per room. A device joining is handed what was kept.
- **From when.** Each join names the relay time to start from: the time of the last complete join, less five seconds of grace, so only what is new is handed over. A room never joined asks for everything.
- **Knowing the hand-over is done.** The relay streams kept packets after answering a join, and answers anything else at once, so no reply can mean "that was everything". For rooms where it matters, the app then joins a private second room holding only a one-byte mark. Packets arrive in the order the relay took them up, so when the mark arrives, everything owed has arrived before it, and only then is the new "from when" recorded.[^2]

#### Noticing a dead connection

A phone often lets a connection die without telling anyone: the radio sleeps, the network changes, the app is frozen. The relay may keep writing packets into it, and those packets go nowhere.

The app defends against this in three ways:

1. **The socket pings** every 25 seconds.
2. **Coming back to the screen** after 45 seconds or more away, the app sends `ping` and gives the relay **3 seconds** to answer `pong`. If it answers, the connection is kept; if not, it is made again at once.
3. **A connection let go is still read** until it actually closes (up to four of them). The relay had written those packets and told their senders so; dropping them unread would lose them for good.

#### Reconnecting

When the connection is lost, packets awaiting an answer fail at once (so the switchboard tries the next route), rooms are told they closed, presence is cleared, and the app dials again:

| Failure in a row | Wait |
|---|---|
| 1st | 3 seconds |
| 2nd | 6 seconds |
| 3rd | 12 seconds |
| 4th | 24 seconds |
| after | every 30 seconds |

Coming back to the screen skips the wait, and changing the way out (chapter 34) redials at once. A relay that refuses the pass phrase is not dialled again until one is given, or after "too many wrong guesses", once the time it names has passed (a minute to an hour).

#### Delivery when someone is away

A packet for an account with no connected device goes into that account's mailbox, and the relay answers *kept*. A mailbox holds up to **30 days**, **2,000 packets** or **8 MB**, in memory and on disk where the relay's keeper turned that on (Part Four). The next device of the account to sign in is handed everything.

> **Not yet.** There is one mailbox per account, not per device: whichever device connects first drains it. The account's own room (below) works around this for copies of messages.[^3]

#### Waking a closed app

A closed app has no connection, so it cannot be handed anything. Each platform gets a different answer, and none uses a third-party push service on Android.

| Platform | How it learns something is waiting |
|---|---|
| Android | A scheduled check, about every 15 minutes |
| Android, "Ring when the app is closed" | The app is kept running, so it stays connected |
| Android, friend by phone number | A data text can wake it (chapter 34) |
| iPhone | Apple's push service, through the relay |
| Mac, Windows, Linux | Nothing: a computer hears only while Uplink is open, and catches up when it next opens (the Mac app quits with its window) |

##### Android's look

Android's job scheduler runs a small check roughly every fifteen minutes, as Android allows. Unless the app is in front or there is no friend by username, it signs in to the relay **only to look**: the relay answers with how many packets are kept and whether another device of the account is connected, and hands nothing over.

- If more is kept than last time, the check starts the app **without a screen**. The app signs in as usual, takes what was kept, opens it, and shows a proper notification with the sender, their words, Reply, Mark as read and Mute.
- If the app cannot be started, or does not reach the relay in time, a plain "New message" is shown instead.
- If a computer of the account is connected, the phone stays quiet: what is kept is said later, if it is still kept.
- Packets marked *nobody wrote this* are not counted, so a profile change does not look like a new message.[^4]

> **Careful.** Recent Android versions cut a background app's network seconds after it leaves the screen. "The process is alive" does not mean "the app is connected", which is why the look starts a fresh, screenless sign-in.

##### Ringing a closed Android phone

A call must ring within seconds. With *Ring when the app is closed* on (off by default), Android keeps the app running behind a quiet notification, so its connection stays up and a call rings full screen. It costs battery, and after a phone restart the app must be opened once.

##### The iPhone

The app gives Apple's push token to the relay at every sign-in. When a packet is kept for that iPhone, the relay asks Apple to show "New message", at most once a minute per account; opening the app fetches what was kept. The notification carries nothing of the message: the relay has nothing readable to put in it.[^5]

#### Keeping a person's devices in step

A person may have a phone, a Mac and a PC under one identity. Every message they send or receive must end up on all of them, along with read marks, profile changes and the state of a call.

##### Copies through the account's own name

The first mechanism is simple. Every message to or from a friend by username is also sent, sealed with a key all the account's devices share, to **the account's own name**. The relay hands it to every other connected device of the account (stamped with the sending device, kind 7), and keeps it for the account when none is connected. A device that receives a copy it had not seen stores it and passes it on once, so a device that was closed hears of it from whichever device got the kept copy.

Each copy is written down before it first goes and sent again, under the same name, until another device says it has it: at most 300 kept, each tried for 30 minutes.

##### Catching up

Copies reach only devices that are there when a message goes. So each time a device comes back (at most every 10 minutes), it asks its siblings what they kept since it was last in step with each; the first time, for the last 30 days. Each sibling answers in parts and ends with an explicit end marker giving the number of parts and, by its own clock, the time to ask from next, so no two clocks have to agree. Nothing counts as caught up until the end and every part it counts have arrived; a lost answer moves nothing. A long answer comes in rounds, newest first, at most 40.

##### The account's own room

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

#### In short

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

### 11. Files, calls and media

Two kinds of traffic do not fit the packet pattern. Files are large and must resume and be read from the middle, so they travel over HTTPS to a file store beside the relay. Calls are live, so their sound and picture travel over WebRTC, with the relay used to set them up and, when needed, to pass the media along.

#### Two more paths

```
                 messages                files                   calls
                 --------                -----                   -----
 app  ->  switchboard -> route    HTTPS file store          WebRTC peer connection
              (packets)           (sealed chunks,           (Opus, video, DTLS-SRTP)
                                   Range requests)               |
                 |                        |              set up through a relay room
              relay hub              relay's file store   media straight, or via TURN
```

All three share the relay's address and its view of the world: it never holds a key, it sees sizes and timing. Part Two covers how files and calls are sealed; here the subject is how the bytes move.

#### Files

##### The parts

| Part | What it is |
|---|---|
| A space's log | An append-only list of sealed operations (add, rename, move, delete) kept by the relay, read from where the device last got to |
| A blob | One file's sealed bytes, written in pieces, read with HTTP Range |
| A description | A log entry: the file's name, size, SHA-256, its own key, and its nonce prefix, all sealed with the space's files key |
| A live notice | A short sealed word in the space's chat room saying the log has grown |

A Files space's name and access token on the file store are derived from the space's secret, under labels of their own, so they reveal nothing about the space's chat or call. Every request carries the token, and every write is signed by the device.

##### Chunks

Each file gets a random 32-byte key and is sealed in chunks of **256 KiB**, each with AES-256-GCM, so each sealed chunk is 16 bytes longer than its plain bytes.

```
sealed file   [chunk 0 + tag][chunk 1 + tag] ... [last chunk + tag]
               256 KiB + 16   256 KiB + 16         up to 256 KiB + 16

chunk nonce   [8 random bytes for this file][chunk number, 4 bytes]
chunk binds   a fixed label, the file's id, the chunk number, "is this the last"
```

Because the chunk number and a last-chunk flag are bound into each chunk, chunks cannot be reordered, swapped between files, or a file cut short without its opening failing. Because every chunk sits at a known offset (its number times 256 KiB plus 16), a player can fetch any part of a video by Range without the rest.

> **Key idea.** Chunking is what makes big files practical: a file never has to be in memory whole, an upload resumes from the last chunk the store has, a download resumes from the last whole chunk on disk, and a video plays while it streams.

##### Going up

1. The file is hashed (SHA-256); on a phone it is first copied into the app's folder, since Android's leave to read it ends with the app. The store is asked for room and gives an id.
2. It sends **16 chunks (4 MB) per request**, under the store's 8 MB limit on one request. The next 16 are sealed while the current ones upload, using several cores, but at most two while a call is running so the call keeps its CPU.
3. If the connection breaks, the app asks the store how far it got and carries on from there, sealing the remaining chunks under the same key and nonces. It first checks the file has not changed, because the same nonce must never seal different bytes.
4. When every byte is there, it finishes the blob, adds a description to the space's log, posts a live notice, and writes a line in the space's chat ("Maya added report.pdf (2.1 MB)") so older builds see something.

The upload queue is kept on disk, so a file half sent when the app closes continues when it reopens. An upload that stopped and can never continue holds its room in the space until it is removed, or for a day after its last piece.

##### Coming down

1. The app reads in lots of 16 chunks (4 MB), several lots at once by Range: between two and four in parallel depending on the device's cores, and two during a call.
2. Each lot is opened on its own core as it arrives, while others are still coming, and written in order.
3. A cut connection is tried again twice per lot.
4. The finished file is checked against the SHA-256 in its description.

The progress bar follows bytes as they arrive, not lots as they are written. A file already on this device (one it uploaded) is kept as if it had come down, so it opens at once.[^1]

##### Sizes

| Limit | Default on a relay | On Uplink's relays (since 2026-12-06) |
|---|---|---|
| One file | 50 GB (plus a few megabytes of sealing room) | 2 GB (plus the same room) |
| One Files space | 50 GB | 5 GB |
| One request | 8 MB | 8 MB |

A relay's keeper can change these. A member who hosts a relay for a circle adds room to its Files spaces.

##### My files and folder sync

**My files** is a personal drive that works exactly like a Files space with one member. Its keys are made on each device from the account's recovery words, so nothing passes between devices. The store lets a drive go when no device of its owner has opened the app for ninety days.

**Folder sync**, on a Mac, Windows or Linux computer, keeps a local folder in two-way step with My files or a Files space. The design rule is to be one-way safe, because this touches people's own folders:

| Situation | What happens |
|---|---|
| New or changed on one side | Copied to the other under the same path |
| Changed on the drive and locally | Both kept; the drive's copy written beside it, "name (from My files)" |
| Removed locally, and the sync had it in step | Removed from the drive |
| Removed from the drive, and the sync had it in step | Moved into a hidden folder inside the synced folder, never erased |
| More than 20 files, or more than half, gone at once | Nothing is done until the person says |
| Hidden files, links, files written in the last few seconds, files too big | Left out, and the folder's line says so |

A state file in the app's own folder records each path's local size and time and the drive's id and SHA-256 when last in step, which is how the sync knows which side changed. Downloads are written under a temporary name and renamed when whole. The home folder, anything above it and a disk's top can never be synced.

> **Why it's built this way.** The drive's log has no "replace" operation. A changed file is uploaded as new and the older entry deleted afterwards, which every build already understands, so an older build sees either the new file alone or, for a moment, both: never a broken list, and no change to the relay.

#### Calls

##### The shape of a call

A call lives in a **room** on the relay. Its name, token and the key its signalling is sealed with all come from the space's (or group's) secret. The relay sees that some devices are in a room; it does not see who they are or anything they say.

```
          relay room (signalling only, sealed)
         /         |          \
      device A  device B   device C          a full mesh:
         \_______/ \________/                each pair has its own
          \___________________/              WebRTC connection
```

- **Signalling** (offers, answers, ways to connect, and each member's name, mute and video state) is sealed with the call's key and sent into the room, naming the member it is for where it is for one.
- **Who offers.** Whoever comes in makes an offer to each member already there; they answer. So two never offer each other at once.
- **Media** goes over one WebRTC connection per pair, each carrying one sound and one picture both ways from the start. Turning video on or off puts the picture in or takes it out with nothing renegotiated.

A **stage** changes the mesh: listeners connect only to speakers, not to each other, so a stage holds far more people than an open call.

##### Finding a way through

Many devices sit behind routers that will not let a stranger's packets in. The relay pairs each hub with a TURN server (coturn), which passes WebRTC packets between two devices that cannot reach each other. What it passes is still encrypted end to end between the devices (DTLS-SRTP).

1. When a device joins a room, the relay hands it **TURN credentials** good for **24 hours**: a username made of an expiry time and an id, and a password that is an HMAC of it under a secret the relay and the TURN server share. Nothing about the room goes into them.
2. **Relay first.** A call's connection is made through TURN alone first. That works wherever the relay itself can be reached.
3. **Then direct, only to friends.** If that fails, the side that offered starts over trying every path at once, direct included. But a connection goes direct only to a friend's device, only while Direct is on and "only through link helpers" is off. Anyone else in a call (a stranger in a circle's voice space) always connects through the relay, so they never learn this device's network address.
4. **Only the relay's own STUN.** For finding its public address, a device asks only the STUN service on the relay's TURN server. Public STUN servers were removed on 2026-12-04, because they told a third party the address of every device in every call that might go direct.[^2]

> **Careful.** The Tor, relay-hop and VPN options (chapter 34) do not carry call media: WebRTC makes its own sockets, and Tor cannot carry live sound well. The relay's TURN server sees the device's address for any call it carries. With any of those options on, Direct is off and calls go through the relay alone.

##### Keeping a call alive

Calls used to be set up once and never again, so a connection that broke left two people unable to hear each other. Now each call mends itself:

| Timer | Value |
|---|---|
| Every connection looked at | every 2 seconds |
| The member with the lower id offers a new connection after | 3 seconds |
| The other member does, if the first never does | 10 seconds |
| A connection still finding its way is let go and made again after | 15 seconds |

When the relay connection comes back, every call connection is made again. Crossed offers are settled by id, and each member's signalling is handled in order, so a way to connect never overtakes its offer.

##### Sound

| Setting | Value |
|---|---|
| Codec | Opus, 48 kHz |
| Bit rate | 510 kb/s by default (the most Opus carries); 256, 128, 64 or 32 to choose |
| Rate control | Constant bit rate |
| Channels | Stereo by default |
| Forward error correction | On |
| Silence suppression | Off |
| Shortest packet time | 10 ms |

The app rewrites each WebRTC offer and answer to ask for these. **Music mode** sends the microphone untouched (no echo cancellation, noise suppression or gain control) at 510 kb/s stereo, for an instrument. Otherwise noise removal can be WebRTC's own, RNNoise, or DeepFilterNet, applied before the sound is sent; a device that cannot run the chosen one falls back to the next best.

> **Note.** There is no lossless audio in a call. WebRTC carries Opus, not FLAC; 510 kb/s Opus is as close as a live call gets, and beyond what people hear as different from the source.

##### Picture

| Quality chosen | Camera asked for | Most sent per copy |
|---|---|---|
| 480p | 854 x 480 | 1.5 Mb/s |
| 720p | 1280 x 720 | 4 Mb/s |
| 1080p | 1920 x 1080 | 12 Mb/s |
| 4K | 3840 x 2160 | 25 Mb/s |

A call with one other person gets the whole picture at up to that rate. With more, each copy is sized as it would be from 1080p, so a 4K camera is scaled down further. Resolution is held over frame rate. A shared screen goes out in place of the camera; on a Mac and a Windows PC its sound goes beside the call, never through the microphone.

##### Calling a friend

A one-to-one call starts with an envelope of kind `voice` saying "call", sent **urgent**, so if the relay only keeps it the switchboard tries later routes too. It rings on every connected device of the friend for **35 seconds**. Answering on one device tells the friend's other devices, by the relay and the account's own room, so they stop ringing. A ring that has stopped, or been called off, is never sent again. A device in a call can be muted, ended or have the call moved to it from the account's other devices, through controls sent live in the account's own room.

#### In short

- Files travel over HTTPS to a store beside the relay, sealed per file in 256 KiB AES-GCM chunks bound to their position, uploaded 4 MB a request and fetched by Range, 2 to 4 lots at once.
- Uploads and downloads resume; a finished download is checked against its SHA-256; one file can be 50 GB by default, 2 GB on Uplink's own relays.
- Folder sync is two-way and one-way safe: nothing it never had in step is removed, and mass disappearances wait for the person.
- Calls are a full mesh of WebRTC connections set up through a sealed relay room, relay (TURN) first, direct only to friends with Direct on.
- Sound is Opus at up to 510 kb/s stereo, constant rate; video up to 4K at 25 Mb/s; connections mend themselves every few seconds.

[^1]: Download speed was reworked after a report that downloads were "way too slow"; the parallel lots are the result. Hashing was reworked for the same reason: the SHA-256 that prepares a file now reads about 100 MB a second in plain software, five times the library before it, and faster than the disk on a Mac or iPhone with hardware SHA instructions. The app's AES-GCM is its own implementation, about ten times faster than the library it replaced.
[^2]: The calls help page ("How a call travels") describes the same policy for users. On an iPhone or in a browser, which have no Direct route, a separate setting under Voice and video makes the same choice for calls with friends.

### 12. The other routes, and the VPN

The relay comes first because it is fast, reaches any network and keeps messages for people who are away. But Uplink was built with more than one way to move a packet, so the app keeps working when the relay is unreachable, when there is a network but no internet, or no network at all. This chapter covers those routes, how the switchboard chooses, and the VPN, which is not a route but changes how the app's own connections leave the device.

#### The routes side by side

| Route | Largest piece | Pieces | Answer waited for | Costs money | Wakes a closed app | Where |
|---|---|---|---|---|---|---|
| Relay | 60 KiB | 1 | 4 s | no | via the platform (ch. 32) | everywhere |
| Direct | 60 KiB | 1 | 4 s | no | no | Android, Mac, Windows, Linux |
| Local network | 60 KiB | 1 | 4 s | no | no | Android, Mac, Windows, Linux |
| SMS | 133 bytes | 6 | no | yes | yes | Android phones |
| LoRa | 200 bytes | 6 | no | no | no | Android (USB), Mac, Linux, any (board on Wi-Fi) |

> **Architecture.** Every route carries the same sealed packets. Nothing above the routes knows which one was used, which is why a route can be added, removed or switched off without the rest of the app changing. The three big routes share one packet size so a packet made for one fits the others.

#### How the switchboard chooses

The routes are tried in order: relay, Direct, local network, SMS, then any route not named (LoRa). For each message:

1. **Skip** a route that is switched off, not up, does not reach this person, cannot carry the packet even in pieces, or costs money when this message may not. Only a ringing call, a first greeting and a test may use a route that costs money.
2. **Hand** the packet to the first route left. If it throws, try the next.
3. **Wait** up to 4 seconds for the friend's acknowledgement on a route that can give one quickly. With none, try the next.
4. **Stop** when a route says it *kept* the packet (the person is away), unless the message is urgent, in which case keep going so a route that wakes a closed app gets its turn.
5. **Answers go back the way they came**: an acknowledgement goes by the route the message came by, on Direct by the very stream it came on, and never by a route that costs money.

Once the relay has only kept a packet, or got no answer in time, Direct is used only if a link to the friend is **already open**: nothing is dialled for someone who is away or slow. Settings shows, per conversation, which route last carried something each way; that list stays on the device for a week, holding route names and times only.

#### Direct

##### What it is

Direct is a peer-to-peer route between this device and the devices of the account's own siblings and its friends, with no relay in between. It runs on a networking core written in Rust on **iroh**, which connects devices by their public keys over QUIC, punches through routers where it can, and falls back to a **link helper** (iroh's relay server) where it cannot.[^1]

```
   my device                                         friend's device
   +--------+   QUIC, hole-punched where possible   +--------+
   | iroh   |<------------------------------------->| iroh   |
   | node   |                                       | node   |
   +--------+          or, failing that             +--------+
        \                                              /
         +------------> link helper <-----------------+
                  (sees node ids, addresses, sizes;
                   never accounts or content)
```

##### Design decisions

- **Nothing public.** The node does no public address lookup at all: no DNS records, no DHT, no local discovery. Where a device is, only its friends' devices and its own siblings hear, in sealed envelopes of their own kind ("here is my device card and where I am"; "tell me yours"; "bring your node up and meet me").
- **Link helpers are the relay's.** iroh's public helpers are for development use only, so the app ships with none. The relay names up to four at sign-in. With none, links work only between devices that can reach each other as they are, such as two on one network.
- **A stream proves whose it is.** Each end sends a 16-byte nonce, then a proof: an HMAC-SHA256, under a key derived from what the two accounts already seal with, over both accounts, both node ids and both nonces. Nothing is sent or taken until the proof checks out. So a packet only ever goes to a device that proved it belongs to the right account.
- **A phone's node runs only for a reason.** A node keeps its paths warm every few seconds, which would cost a phone megabytes a day and a radio that never sleeps. So on a phone it starts for a send of its own, a meeting it asked for or answered, or the relay being down while the app is in use, and stops two minutes after the last. A computer's stays up.
- **On by default** wherever the build carries the core; not in the iPhone app or the browser yet. Only accepted friends (never group members or people who only asked) are linked with.

##### Limits

| Limit | Value |
|---|---|
| Streams with one device | 2 proved, 2 proving; 10 new a minute |
| Frames on one stream | 100 at once, then 10 a second (an account's devices: 150, then 15) |
| Meetings answered | 6 an hour per friend, 12 in all |
| A silent stream | closed after 90 seconds |

Frames beyond those rates are dropped and counted; anything that matters is sent again until answered.

> **Key idea.** Direct also checks the relay. Over an open direct link, two friends' devices compare which messages went between them and when (never what was said); anything one never got by the relay is sent again straight, and only what then arrives straight is held against the relay, as the other device's word.[^2]

##### What a friend learns

A friend's device learns this device's network address, as with any direct connection, and on a phone only while the app is in use. "Only through link helpers" hides it: friends then see the helper's address, at the cost of slower links. While the person is shown as Invisible, no direct links are made with friends at all, because a link would show the device is there.

#### The local network

##### What it is

Two devices on the same Wi-Fi or wired network find each other and exchange sealed packets directly, with no server and no internet: a cabin, a plane's Wi-Fi with nothing behind it, an office whose line is down. It is all in the app (no Rust core needed), on Android, Mac, Windows and Linux. It starts **off**; switching it on is what makes a Mac ask about the local network and Windows about its firewall.[^3]

##### Finding each other without naming anyone

Every five seconds a device broadcasts a beacon over UDP on each private IPv4 network it has an address on:

```
beacon
  "GL", a version byte
  this run's random name          8 bytes
  the TCP port it listens on      2 bytes
  the current ten-minute window   4 bytes
  how many marks follow           1 byte
  marks                           8 bytes each
```

A **mark** is 8 bytes of an HMAC, under a key derived from what two accounts already seal with, over both accounts, the window, the run, the port and the sending address. Only the other account's devices can compute it, and only for that address, so a beacon replayed from elsewhere is recognised by nobody. Noise marks pad the count to 8, 16, 32, 64, 128 or 160, the same whether or not the person is Invisible. The network learns that a copy of Uplink is at an address and roughly how many people it could have, not who.

##### Linking

One device connects to the other's TCP port: the one whose run has the lesser name at once, the other after two seconds if nothing came, so it works even where only one direction hears broadcasts.

1. The one connecting sends its run, a 16-byte nonce, the time window and a **knock**, an HMAC that only one of the listener's people could make.
2. The listener, if the knock is one of its people's, answers with its own nonce and a proof.
3. The one connecting answers with its proof.
4. Every frame after that is sealed again with AES-256-GCM under a key made for this link and this direction, and counted: a frame repeated or out of turn ends the link.

A knock that is nobody's is closed without a word.

##### What it holds itself to

It speaks only at private IPv4 addresses (10/8, 172.16/12, 192.168/16) on a network the device is on, links only with the account's own devices and friends, and on a phone runs only while the app is in use. Every input is rate-limited (datagrams read, beacons from unknown runs, connections per address), and a link that sends more than 400 frames at once or 200 a second is closed.

> **Not yet.** Not on the iPhone (it needs a multicast entitlement Apple grants app by app, not yet asked for). Guest networks that isolate devices find nothing, and a phone on an internet-less Wi-Fi with mobile data on sends everything by mobile data. IPv4 only. Two copies on one Mac were seen linking; two separate devices on a real Wi-Fi had not been seen when the design note was written.

#### SMS

An Android phone can send a packet as a **data text**: an SMS addressed to port 16962, which Android hands to the app listening there and to no other. It never appears in the phone's messages, and works whether or not Uplink is the default texting app.

- **Size**: 133 bytes a text (140, less 7 for the port header), up to six texts for one packet. A sealed call ring is 123 bytes: one text.
- **Sealing**: always the older pair sealing; the forward-secrecy prekey would not fit.
- **Cost**: each text counts on the plan, so only a ringing call, a first greeting or a test goes this way.
- **It wakes a closed app.** A data text that arrives while the app is closed is kept (up to sixty, for a day) and handed over when it opens.
- **A wake-up**: when the relay only *kept* a message for a friend added by phone number, the app may send them an empty, unsealed "wake" data text (at most every ten minutes per friend), so their phone can say a message is waiting without the app running.

> **Note.** Some carriers do not pass data texts at all. One crossing between two real phones had not been confirmed when the network design note was written; it was seen only on emulators.

#### LoRa radio

The slowest route carries Uplink's packets by radio through a **Meshtastic** board: no internet, no phone signal, a few kilometres between boards in the open, further where other boards relay packets.

##### How it fits

```
  app --sealed packet--> board (USB, serial, or TCP 4403 over Wi-Fi)
                           |  Meshtastic: channel encryption on top,
                           v  PRIVATE_APP port, mesh relays it
                         friend's board --> friend's app
```

- A mesh packet holds 233 bytes; Uplink uses **200** per piece and up to **six** pieces, so about 900 characters at most. Pictures, files and calls never go this way.
- Packets are sealed before they reach the board, with the older pair sealing; the board adds its channel's encryption on top. Everyone on the channel hears every packet, but only the friend it was sealed for can open it.
- **Whom to send to.** The first message to a friend goes to every board on the channel. When the route starts, it sends a short sealed hello to recent friends; each answer tells it which board that friend is on, and from then on packets go to that board alone, with Meshtastic's delivery confirmation. Which board someone was heard from is only ever a guess; nothing is trusted from it.
- **Speed**: about two seconds one way on Meshtastic's LongFast setting. Unplugged, the route retries every 15 seconds.

> **Careful.** On Meshtastic's default channel, anyone with a board can see that a packet came from a board, its size, and the sender's 16-byte install name in the packet header. That name is a hash of a key, not a person, but a private channel shared only with friends hides even that.

> **Not yet.** iPhones (which would need Bluetooth), Windows serial ports, and finding boards on the network automatically.

#### The way out: one exit for the app's connections

Separately from the routes, every internet connection the app makes (the relay's WebSocket and the file store's HTTPS included) asks one place how to leave the device: straight, through **Tor**, through **another relay** (a hop that carries connections to relays only), or through the **VPN**. All of them fail closed: with a way chosen but not working yet, nothing goes straight in its place. Local addresses always go straight. While any of them is on, Direct is off, so no friend's device learns the address and calls go through the relay alone. None carries call media, which WebRTC sends from its own sockets. Part Two covers Tor and the hop as privacy tools.[^4]

#### The VPN

##### What it is

Uplink's VPN tunnels **the app's own traffic** through WireGuard to an exit on one of Uplink's relays, and nothing else on the device. It was made app-only on purpose, so the free allowance is spent on Uplink and not on every other program.

```
   Uplink's connections
          |
   SOCKS5 proxy on loopback      (only this app's username accepted)
          |
   WireGuard in the app's core   (boringtun for the protocol,
          |                       a TCP/IP stack in Rust inside)
          |  UDP
   VPN node on a relay  --->  the internet
```

There is no system tunnel and no permission prompt. Each stream the app asks the proxy for becomes a TCP connection inside the tunnel, its name looked up through the tunnel, never on the device. The proxy insists on the app's own username, so no other program can spend the allowance. IPv4 only, as the exits are.

##### Three parties, joined by signed words

| Party | Role |
|---|---|
| The authority | Lists the nodes, checks the account and the wallet, signs a lease |
| A node | Takes a signed lease and lets this device's WireGuard key in |
| The app | Makes a fresh WireGuard key per lease, brings up the tunnel |

Turning it on:

1. The app fetches the nodes and asks the authority for a challenge, signing with the account's identity key.
2. **The first time only**, the built-in wallet signs a plain-text statement naming the relay, wallet, device, account and challenge; after that the wallet is bound, and leases are asked with the account's key alone.
3. The authority signs a **lease** good for a day; the node admits the lease's fresh WireGuard key; the tunnel comes up and the app's connections switch to it.

A dropped tunnel comes back with the same lease while it lasts; usage is reported each minute; turning the VPN off ends the lease. Lease requests and app updates go straight, not through the tunnel.

##### Limits

| Limit | Default |
|---|---|
| Free data | 5 GB a month per wallet |
| Speed | 20 Mbit/s |
| Account age, wallets | at least 7 days; one wallet per account |
| One node | 100 people at once, 1 TB a month |
| More data | 200 Stardust a GB, at most 100 GB bought in 30 days; bought data is spent after the free month and carries over |

> **Not yet.** The core's VPN runs on Android, the Mac, Windows and Linux. An iPhone has no core; its system tunnel is built but switched off until it is signed for one, and the app says "coming soon" there. A browser has none. Stardust is on a test network (Part Six).

#### In short

- Five routes carry the same sealed packets: relay, Direct, local network, SMS and LoRa, tried in that order, with an answer waited for 4 seconds on the fast ones.
- Direct is iroh over QUIC between friends' and siblings' devices, with no public lookup, relay-named link helpers, proved streams, and a phone node that runs only when needed.
- The local network route finds friends by beacons only they can recognise, padded with noise, and seals each link a second time.
- SMS (133 bytes a text, up to six) is the only route that costs money and the only one that wakes a closed phone by itself; LoRa (200 bytes a piece, up to six) reaches where nothing else does.
- The app's own connections leave by one exit, straight, through Tor, a relay hop, or the VPN: app-only WireGuard in the core behind a loopback SOCKS proxy, 5 GB a month free at 20 Mbit/s.

[^1]: The design of the direct network, including what a link helper sees, is in the repository's OPEN_NETWORK design note, section 2. The core uses iroh 1.5 with port mapping on routers and iroh's metrics turned off.
[^2]: The ledger keeps, per friend, what was sent and received (names and times, never words) for seven days and at most 500 of each, in files outside any backup. Without Direct, the relay is checked only by looking up friends' usernames again once a day.
[^3]: The local network route's full design, including every rate limit and the findings of an independent review in November 2026, is in the repository's network design note under "The local network route".
[^4]: Tor runs as Arti inside the same Rust core; the relay hop is a SOCKS proxy whose connections are WebSockets through another relay. An iPhone has no core, so no Tor, but it can use a relay hop.

## Part Four: The relays

Every message in Uplink is sealed on the device that writes it, so a relay is never trusted with what people say. It is trusted with something smaller and still important: being there. It holds packets for people who are away, keeps a month of a circle's history, wakes a closed iPhone, and passes sealed packets to other relays.

This part is about that server. It starts with the program itself: one small process, its services, how a connection signs in, and exactly what it keeps and for how long. Then rooms, the shared places circles, spaces and calls are built on, and the backlog kept for people who are away. Then the network: how relays prove who they are to each other, what crosses between them, and how Uplink's twenty official relays on six continents work as one. Last, running a relay yourself, and the limits that keep a server open to anyone from being worn down by anyone.

How a packet moves on the wire is Part Three's subject. How sealing works is Part Two's.

### 13. The relay program

A relay is one program. It is written in Dart, like the app, and it uses nothing beyond Dart's own standard library: no web framework, no database, no cryptography package. The few primitives it needs (SHA-256, P-256 signature checks, the hashing and signature recovery Ethereum uses, a WebSocket handshake) are written into it and tested against published vectors. Compiled, it is a single executable of a few megabytes that runs anywhere Dart can target.

That choice shapes everything else in this chapter. A relay has a small surface, starts in a moment, and can be audited without first auditing a dependency tree. It also means every limit, every file it writes and every message it answers is in one place.

#### The shape of it

One process listens on one port (8787 unless told otherwise) on the machine's own loopback address. It never holds a TLS certificate itself: a web server in front of it (Caddy or nginx) terminates TLS and passes requests through. Inside, the process is a set of services that share one data folder and one budget for memory on the wire.

```
                     the internet (TLS, port 443)
                               |
                     +-------------------+
                     |  Caddy or nginx   |   certificate, HTTP/2, proxy
                     +-------------------+
                               | plain HTTP / WebSocket, 127.0.0.1:8787
   +-----------------------------------------------------------------+
   |                         relay process                           |
   |                                                                 |
   |  /hub ........ the hub: sign-in, packets, rooms, presence,      |
   |                usernames, accounts, links to other relays       |
   |  /relay/<ch> . a phone and its paired computer                  |
   |  /files ...... Files spaces' sealed blobs on disk               |
   |  /peek /usage /chain ... fetched or passed on for the app       |
   |  /hop ........ a connection carried on to another relay         |
   |  /vpn ........ the VPN's authority (where switched on)          |
   |  /mesh ....... how this relay's links to others stand           |
   |                                                                 |
   |  one memory budget for all connections   one data folder        |
   +-----------------------------------------------------------------+
```

Anything else answers with a line of plain text saying it is a relay, which is the quickest check that one is up.

> **Architecture.** The hub is the heart of the relay and the part the rest of this book means when it says "the relay". The other services are smaller and mostly stand alone: Files keeps sealed blobs, the link-preview fetcher hides readers' addresses from websites, the hop carries a connection on. They share the process because it is cheaper to run one program than six, not because they depend on each other.

##### Everything off unless switched on

A relay started with no settings at all runs the hub, the pairing channels, Files and circle invite words, with their defaults. Everything else is off until its keeper turns it on: talking to other relays, keeping the backlog on disk, push notifications, a TURN server for calls, phone-number checks, the VPN, rewards, the onion address. Each one, switched off, does nothing at all: no key is made, no file written, and the hello the hub sends says nothing about it.

The settings come from a plain file of `NAME=value` lines, with the process environment taking precedence over the file. A relay started with no arguments, no file and nothing in the environment writes that file with Uplink's standard settings, so a downloaded relay joins the network as it is (Chapter 44).

> **Why it's built this way.** A server that is open to anyone who can generate a key pair is attacked by anyone who can generate a key pair. Every feature is a surface, so a feature nobody asked for should not exist on that server. The off switch is complete rather than cosmetic: off really means absent.

##### One mistake never ends it

An error that nothing else caught is written as one line to standard error, and the relay carries on. This was not always so: in its first weeks one request's unexpected input could end the process, and with it every connection to the hub. A review in November 2026 changed it, and each service still guards its own work. Only a mistake in how the relay was started (a port already in use, a malformed option) still stops it, before it has begun listening.

#### The doors

Every WebSocket the relay takes passes through what the code calls a door: a guard placed in front of Dart's own WebSocket parser. Dart's parser holds a whole message in memory before anything can see how long it is, and will keep reading a frame that claims to be a terabyte long. So the relay performs the WebSocket upgrade itself, as the standard (RFC 6455) describes, and reads the header of every frame before the parser sees it. A message that would be longer than the door allows ends the connection before a byte of it is held.

| Door | Longest message |
|---|---|
| The first message at any door (the hello) | 16 KB |
| The hub | 1 MB |
| A phone-and-computer pairing channel | 1 MB and 64 KB |
| A link this relay dialled to another relay | 128 KB |

On top of length, no message may come in more than 1,024 pieces, no control frame may carry more than 125 bytes, and no frame may use the bits an extension would use. Compression is off at every door.[^1]

##### One budget for every connection

A ceiling per message bounds one connection. Twenty thousand connections each holding a megabyte would still be far more memory than a small server has. So everything held on the wire is counted against one budget for the whole process: the part of a message that has arrived but is not finished, and everything waiting to be sent, including the answers to a peer's pings.

| Rule | Default |
|---|---|
| All connections together may hold | 64 MB |
| A connection is ended when more than this waits for it... | 8 MB |
| ...for this long on end | 10 seconds |
| A message coming in that hasn't grown by 16 KB is ended after | 20 seconds |
| A connection whose own answers wait past 1 MB isn't read from until they are under | 256 KB |

Past the shared budget, the connections that have stalled longest go first, then those holding the most. A connection is never ended for a burst it is being given, only for failing to take it: the first version of this rule ended a phone that was being handed a room's history in one go, and a second review caught it.

> **Key idea.** The relay never decides a connection is bad by what it says. It decides by what it costs: bytes held, time stalled. That keeps the rules the same for a friendly app, a broken one and a hostile one.

#### Signing in to the hub

Every identity in Uplink is a P-256 key pair made on a device. Its name, on the hub and everywhere else, is the first 16 bytes of the SHA-256 of the public key, written as 32 hex digits. The hub holds no account, no username and no number for this: proving the name is proving the key.

1. The app opens a WebSocket to the hub's address.
2. The hub sends its **hello**: a fresh 32-byte number, plus flags saying what this hub can do.
3. The app answers with its name, its public key, a signature over the hub's number, and a device name.
4. The hub checks that the name is the key's, and that the signature is good. It has ten seconds to arrive.
5. The connection is that identity from now on. Anything it sends to someone else is stamped by the hub with that name, so nobody can send under another's.

```
hub  -> app   hello: number (32 bytes), and what it offers:
              look, reactions, admins, quiet packets, greet-one,
              v2, relay card, hop, onion, place, pass phrase
app  -> hub   name, public key, signature, version, host dialled,
              device, presence mode
hub  -> app   ok   (or an error, and the connection closes)
```

The flags in the hello are how a relay and an app of different ages get along: an app uses a feature only where the hello offers it, and a relay from before simply doesn't offer it.

##### Bound to the host that was dialled

The first form of the signature covered only a fixed phrase and the hub's number. That left a hole: a relay an app was pointed at, or merely asked a username of, could relay the number from the app's own relay, collect the signature and sign in there as the app. The second form binds the signature to the host the app dialled:

```
signed: "ghost-hub v2 " | length of host (1 byte) | host | the hub's number (32)
```

A hub that knows the names it is reached at says so in its hello, and takes a v2 signature only for one of those names. More importantly, once a key has signed in with v2, that hub takes no older-style signature from it again: a signature made anywhere else is worth nothing there.[^2]

The list of keys that have signed in this way is itself something an attacker could try to flood, so it is bounded: at most 200,000 kept, a key that has held a username for two days kept longest, and at most 30 new keys an hour from one network place (an IPv4 address, or the first 48 bits of an IPv6 one) and 5,000 an hour in all.

> **Careful.** Binding sign-ins is switched on by listing the relay's host names. An app that dialled a name not on the list is refused and does not fall back, and a name must stay registered to its keeper for as long as it is listed. Turning the list on is a one-way door for each account: from its first bound sign-in, older builds of that account are refused and told to update.

##### Up to eight devices, one name

An account's devices all sign in as the same identity. The hub keeps up to eight connections per name; a reconnect from the same device takes its own place, and past eight the longest-connected goes. Packets to that name go to every connected device, except the one that sent them when an account writes to itself.

##### A closed app's look

An app that is closed can sign in just to ask whether anything is waiting. This is a **look**: the hub answers with a count and whether another device of the account is connected, hands nothing over, takes nothing, and closes the connection. Android's background check uses it. A packet marked quiet (a profile change, a status, a read receipt) doesn't count towards the number, so a phone is not told it has a message when nobody wrote one.

#### The pairing channels

Older than the hub is a much simpler service: a channel between a phone and the computer paired with it, for when the two are on different networks. A channel is named by 32 hex digits and guarded by a token of 64, both derived by the two devices from a key only they hold. The first to name a channel sets its token; from then on only holders of it get in, one phone and one computer at a time.

What one end sends goes to the other as it is. Nothing is held: with the other end away, the frame is dropped and its sender told. The relay keeps, for each channel, the SHA-256 of its token and the day it was last used. A channel goes when either end unpairs, or after ninety days unused; one made only for pairing lives ten minutes and is never written to disk.

#### What it keeps, and for how long

The relay's data folder is the whole of its state. Nothing it keeps can be opened without keys only the apps hold, but some of it is metadata, and a keeper should know which.

| What | Where | How long | What it reveals to whoever reads it |
|---|---|---|---|
| Packets held for people who are away | Memory; disk too where switched on | Until handed over, 30 days at most | Who each is for and from, and when |
| What rooms keep for later joiners | Memory; disk too where switched on | 30 days at most | Room names, token hashes, times |
| Pairing channels | Disk | Ninety days unused | That a channel exists |
| Usernames | Disk | Until released | A hash of each name, its holder's id and key, the day claimed |
| Linked handles and phone numbers | Disk | Until unlinked | Hashes only; a number's hash can be worked back |
| Sealed account backups | Disk | Until deleted | Two sealed blobs and the account's devices |
| iPhone push tokens | Disk | Until replaced | That a device has one |
| Moves to new keys | Disk | For good | The signed statements |
| Who was last seen when | Memory | Until restart | Presence |
| Files spaces' blobs | Disk | 90 days idle by default | Sizes |

What it does not keep is as important: no network addresses in any log, no message contents, no usernames in readable form (the admin page excepted, which shows names for the relay's own keeper).

##### The backlog on disk

By default, everything held for people who are away lives in memory, and a restart loses it. Apps fall back on their own retries, but a month-long backlog that a restart can wipe is not much of a month. So a keeper can switch on keeping it on disk too. Uplink's standard settings do.

```
  hold a packet --> in memory --> appended to the newest segment
                                  every fifth of a second
  hand it over  --> marked gone --> "drop" record appended

  segment files:  [len][CRC-32][record] [len][CRC-32][record] ...
  compaction:     when files > 2 x what still stands + 16 MB,
                  copy what stands in the oldest file into the
                  newest, sync, then delete the oldest
```

The design is a write-ahead log and nothing more.

- **Append-only segments** of about 8 MB, each record prefixed by its length and a CRC-32. A file torn half way by a crash is read up to the tear.
- **Written in batches** every fifth of a second, so holding a packet costs the hot path a copy into a list. A packet to someone who is connected is never written at all.
- **Compacted oldest first**: what still stands in the oldest segment is appended again under the same numbers, synced, and only then is the old file deleted. The disk holds roughly twice what is held, at most.
- **A failed write** (a full disk) turns the store off with a line on standard error; the hub goes on holding in memory.

A clean stop writes everything. A crash or a hard kill loses at most the last fifth of a second, and a packet handed over in that moment may be handed over again afterwards; the apps already discard a packet they have seen.[^3]

> **Careful.** With the backlog on disk, anyone who can read the server's disk can see who wrote to whom, and when, for up to a month. That was always visible to anyone who could read the relay's memory; the disk makes it survive a restart. It is still never what was written.

> **Tip.** The hub tells every app the moment it started (its *since*). After a clean stop with the backlog on disk, the hub keeps the previous start, since nothing was lost; after a crash it reports the new one, and apps know to resend.

#### In short

- A relay is one dependency-free Dart program behind a TLS-terminating web server, with every optional feature truly absent until switched on.
- Every connection passes a guard that refuses an over-long message before holding it, and all connections share one memory budget judged by cost, not content.
- Signing in is proving a P-256 key; the newer signature is bound to the host dialled, so it can't be replayed at another relay.
- Packets for people away are kept up to 30 days, in memory or also in a crash-safe append-only log on disk.
- What the relay keeps is sealed or hashed; what it can see is who talks to whom and when.

[^1]: The longest message an app legitimately sends the hub is a watch list of 5,000 keys, about 340 KB; the 1 MB ceiling leaves room for that and for a 256 KB sealed blob.
[^2]: An older app keeps signing the first way and keeps working for any account none of whose devices has yet signed in the newer way. An app refused for this within the hour is answered two minutes late, with at most 1,000 such answers waiting, so old builds retrying every half minute come back only a few times an hour.
[^3]: Measured on the relay's own benchmark: keeping the backlog on disk costs about 5 microseconds more per held packet, and about 2 milliseconds per megabyte written.

### 14. Rooms, presence and the backlog

The hub does three kinds of work for people. It passes a sealed packet from one identity to another, holding it if they are away. It runs **rooms**, shared places that circles, spaces, group chats and calls are built on. And it tracks **presence**, who is here and who is not, for people who asked to be told. This chapter takes each in turn, then the wake-ups the hub sends when something is held for a closed app.

#### The packet kinds

Everything the hub carries between people is a binary WebSocket message whose first byte says what it is. The rest is sealed, and the hub never looks inside.

| First byte | What it is | Kept? |
|---|---|---|
| 1 | A packet to one person | Held if they are away |
| 2 | A packet to a room | No |
| 3 | A packet to a room, kept for later joiners | Yes, 30 days |
| 4 | A reaction in a room (512 bytes at most) | Yes, 30 days |
| 7 | A packet an account sent itself, handed to its own devices with the sending device named | Held if away |
| 8 | A quiet packet to one person: nobody wrote it | Held if away, wakes nothing |
| 9 | A packet to one member of a room alone | No |

A packet is at most 64 KB; bigger things are sent in pieces by the app (Part Three covers how).

```
to a person:   [1] [sender's number, 4 bytes] [to, 16 bytes] [sealed packet]
handed over:   [1] [from, 16 bytes] [sealed packet]
answer:        ack: number, here: true | false     or     nak: number, err
```

The sender's number lets the app match the answer to what it sent. *Here* says whether a device of theirs took it now; a *nak* with *full* says their mailbox had no room.

> **Key idea.** The hub replaces the destination with the sender. The recipient learns who sent a packet from the hub, which checked it at sign-in, not from anything the sender wrote.

#### Holding for people who are away

When none of the recipient's devices is connected, the hub holds the packet in their **mailbox** and answers *here: false*. The next time a device of theirs signs in, what is held is handed over in order.

| Limit | Value |
|---|---|
| Packets in one person's mailbox | 2,000 |
| Bytes in one person's mailbox | 8 MB |
| Held for everyone together | 1 GB, each packet counted with 256 bytes for the cost of holding it |
| Longest a packet is held | 30 days |

These numbers are recent. Until December 2026 a mailbox was 200 packets, a megabyte and a week, and a busy account's own copies (an account's devices sending each other what they sent) filled it. The month-long backlog was raised deliberately, so devices that were off for a while can be brought back into step from the relay alone.[^1]

##### Handing over at the reader's pace

A room's month of history, or a full mailbox, can be megabytes. Written in one go, that would sit in the relay's memory waiting for a slow phone to read it. So the hub hands over a piece at a time, only while less than 256 KB waits for that connection and the shared budget has room. Anything said live meanwhile waits behind the hand-over, in order, so nothing overtakes what is being handed over: a deletion never arrives before the message it deletes.

If the connection closes part way, whatever it wasn't handed is put back in the mailbox at once, before the same device's next connection can ask for it.

#### Waking a closed app

Holding a packet is half the job; the other half is letting the person know.

```
packet held for X
     |
     +-- quiet packet? ------------------------ nothing more
     |
     +-- X has an iPhone that gave a token --- at most once a minute:
     |                                           APNs alert "New message"
     |
     +-- X's Android phone ------------------- looks for itself every
                                                 so often (a "look")
```

- **iPhones** give the hub a push token over their own connection, one per device. When something is held, the hub asks Apple's push service to show a plain "New message" alert, at most once a minute for an identity however much arrives. The notification carries nothing about the sender or the content. The request to Apple is signed with an ES256 provider token, remade every fifty minutes, and sent over HTTP/2.
- **Android phones** don't need the relay to push: a background check signs in with a look (Chapter 41) and is told how many packets are waiting. The app's own wake-ups, including those carried by text message, are Part Three's subject.
- **Quiet packets**, which nobody wrote, never wake anyone.

> **Not yet.** Only Uplink's own relays can wake an iPhone: it takes Apple's push key for the app's bundle identifier, which only the app's publisher holds. On a relay of your own, an iPhone gets what was held for it the next time the app is opened.

#### Rooms

A room is the hub's one shared primitive. A circle's spaces, a group chat, a voice channel and a call are all rooms.

##### What a room is

- **A name** of 32 hex digits and **a token** of 64, both derived by the members from a key only they hold. The hub never learns the key, only these two values.
- **The first to name a room sets its token.** The hub keeps the SHA-256 of the token; anyone who joins with the same token is let in, anyone else is refused.
- **Members** are identities, each with all the devices they joined from. What one member sends to the room goes to every other device in it.
- **A room nobody is in is forgotten**, apart from what it kept.

Joining is one message. The answer lists who is there, says whether the member may write (in a read-only room), carries credentials for the call relay, and gives the hub's time, which the device sends back next time so it is handed only what arrived while it was away.

```
join:    room name, token, [read-only proof], [after: time last joined]
answer:  ok, members, role (writer | reader), call relay credentials, at
then:    whatever the room kept since "after", at the reader's pace
others:  told that someone came (with their first device only)
```

##### What a room keeps

A packet of kind 3 or 4 is kept as well as delivered, sealed exactly as it came. A space's words, deletions, roster, description and reactions are sent this way, so a phone that was closed sees what it missed when it next joins.

| Limit | Value |
|---|---|
| Packets kept per room | 5,000 |
| Bytes kept per room | 32 MB |
| Oldest kept | 30 days |
| All rooms together | 2 GB |
| Rooms at once | 50,000 |

Like the mailbox limits, these were raised in December 2026 from 300 packets and a week, which a busy space's reactions and edits overran in a day.

##### How big a room can be

Until December 2026 a room took at most 64 members. The cap came from the app, not the hub: when someone joined, every member already there introduced themselves to the whole room. Each join cost the room's size squared in packets. A load test with 4,000 accounts in one circle found 64 online in its chat and no more.

The fix changed who an introduction goes to. A new packet kind, 9, carries a packet to one member of the room alone, delivered to them exactly as an ordinary room packet would be, so their app reads it as it always has. A newcomer is now greeted once by each member, directly, rather than everyone telling everyone.

| An app that... | May join a room of up to |
|---|---|
| Greets newcomers to the whole room (every build before the change) | 64 |
| Greets newcomers alone (says so when signing in) | 500 by default |

The higher ceiling is a relay setting, never below 64.[^2]

> **Why it's built this way.** The hub can't see what a greeting is, so it can't throttle greetings. What it can do is offer a cheaper way to send one and admit bigger rooms only to apps that use it. Old apps keep working in rooms below 64, and the cost of a message in a room is still bounded: it is written once for each device present.

##### Read-only and admins-only rooms

A circle's announcement space must not let any member post. The hub enforces this without knowing anything about circles:

1. The room's name is derived from the circle owner's public key. A join must carry that key and what the name was made from, and the hub checks they produce the name. A room of the same name without this proof is a different room.
2. Only the owner and the admins the owner signed may post. The admin list is the circle's own, signed by the owner with a generation number; any member may hand it over, and the hub keeps the highest generation it has seen.
3. Anything anyone else would have kept is refused. Anything else they send goes only to the writers, so a modified app can't put words in front of the other members.
4. Reactions are the exception: anyone may react, since a packet of 512 bytes carries no post the apps would show.

An admins-only room goes one step further: only those on the signed list may join at all.

##### Looking without joining

A device can **look** at a room, with its token, and be told who is in it now and as that changes, without joining. This is how a voice channel shows who is talking before you jump in. A connection may look at up to 200 rooms.

##### The call relay

A call's sound and picture never pass through the hub; WebRTC carries them between devices, end-to-end encrypted with DTLS-SRTP. Where two devices can't reach each other directly, they fall back on a TURN server (coturn) beside the relay. The hub hands each device that joins a room a username and password for it, made with coturn's shared-secret scheme: the username is an expiry time and the identity, the password an HMAC-SHA1 of the username under a secret only the hub and coturn share. They work for 24 hours and say nothing about the room.[^3]

#### Presence

A connection may **watch** up to 500 identities and be told when each comes, goes, puts the app away and comes back, with when they were last seen. A person may also choose how they appear: online, busy or invisible. Invisible is shown to watchers as gone, and their last-seen time doesn't move on while they are.

Presence lives in memory only, for at most 200,000 identities' last-seen times, so a restart forgets when anyone was last seen.

> **Note.** Presence is metadata in its purest form: a watcher learns when someone uses the app. The hub tells it only to connections that know the identity to ask about, and invisible mode is honoured on the relay, not just in the app.

#### In short

- Everything between people is a sealed packet whose first byte says only how to route it; the hub stamps the sender and never reads the rest.
- Mailboxes hold up to 2,000 packets or 8 MB per person for 30 days, and are handed over at the reader's pace, in order.
- Rooms are a name and a token from the members' key; they keep 5,000 packets or 32 MB for 30 days, and admit 500 members for apps that greet newcomers one to one.
- Read-only rooms are enforced by the hub with the owner's key and a signed admin list, without the hub knowing what a circle is.
- An iPhone is woken by a content-free push at most once a minute; an Android phone looks for itself.

[^1]: The relay's own README still says "the last week" in one place; the code holds packets for 30 days, and the code wins.
[^2]: The setting's default is 500, and it is a ceiling, not a target: each message in a room is written once per device present, so a room of 500 makes one message cost 500 writes.
[^3]: Without the shared secret, no credentials are handed out and calls connect only where the devices can reach each other directly.

### 15. The network of relays

A single relay is an island: its people reach only each other. Since November 2026, relays can link and pass sealed packets to one another, so two people whose apps use different relays can be friends and write to each other. Uplink's own twenty relays use the same mechanism to behave as one network, and circle relays and public relays hang off it.

This chapter describes how a relay proves who it is, how it learns where someone lives, what crosses a link, and how the pieces are arranged in Uplink's official network.

#### The shape of it

```
   Ana's app                                            Ben's app
       |  signs in                                  signs in |
       v                                                     v
  +-----------+   link: each proves its key    +-----------+
  | relay A   | <----------------------------> | relay B   |
  | Ana's home|   over the address dialled     | Ben's home|
  +-----------+                                +-----------+
       ^   holds Ana's home record                  ^
       |   (signed by Ana: "I live at A")           |
       |                                            |
   [5] to Ben, from Ana, sealed packet  ----------> handed to Ben,
                                                    or held in his
                                                    mailbox there
```

Three things make this work, and none of them is trust in another relay's word:

1. **Relay keys.** Each relay has a key pair, and proves it holds the key over the very address it was dialled at.
2. **Home records.** Each account signs a small record saying which relay it lives on. That record, not anything a relay says, is what decides where a packet goes and whom a relay may speak for.
3. **One hop.** A packet crosses at most one link. A relay never forwards for a third.

> **Key idea.** A relay is believed about nothing except its own key. Who lives where is signed by the people themselves.

#### Off unless switched on

Linking is the keeper's choice, with three modes.

| Mode | Links with |
|---|---|
| Off (the default) | Nobody. No key is made, no record kept; another relay's hello is refused as a bad hello |
| Open | Any relay that proves its key, except those on a block list |
| List | Only the relays named, by host or by relay name |

Two people on two relays reach each other only where both relays link and neither blocks the other.

#### A relay's identity

A relay that links makes a P-256 key pair on first start and keeps it in its data folder, readable only by the relay's own user. Its **relay name** is the first 16 bytes of the SHA-256 of its public key, in hex, exactly as an account's is. It prints the name as it starts, so another keeper can put it on a list.

> **Careful.** The key file is the relay's identity. Lose it and the relay has a new name, and every other relay's list that named it no longer does. A file that can't be read is set aside, never written over.

##### The link handshake

A link is one relay dialling another's hub and greeting it as a relay instead of as an app.

```
dialler  -> hub    relay hello: its name, key, its own address,
                   a 32-byte number it made up, "stay" or not, signature
                   signed: "ghost-fed-dial v2" | hub's number | both names
                           | dialler's number | stay | address dialled | own address
hub      -> dialler ok: its name, key, stay allowed, signature
                   signed: "ghost-fed v2" | dialler's number | both names
                           | address dialled
```

Each side proves it holds its key, over a number the other made up, over both names, and over **the address that was dialled**. The answering relay accepts a relay hello only if that address is its own public address, and a relay with no public address accepts none. So a signature made for one link is useless on another, a relay in the middle can't pass a hello along word for word, and the *stay* flag can't be added on the way.

A relay that claims an address is believed only once this relay has dialled that address itself and seen the same key there, a check remembered for an hour. And anything meant for an address goes only over a link this relay dialled itself, never over one that came in claiming it. Two relays that talk both ways therefore hold two links.

##### Links come and go

A link is opened when first needed, kept while used, and closed after ten minutes idle. A relay that can't be reached is tried again after 5 seconds, then twice as long each time, up to ten minutes. One that refused isn't asked again for ten minutes. A relay holds at most 64 links, except those it is told to keep.

#### Home records

A home record is where an account lives, signed by the account.

```
version, account name (16 bytes), public key (33 bytes),
1 to 3 addresses, count, time made, signature
```

The signature covers a fixed phrase, the name, the count, the time, and each address with its length. A relay keeps a record only where the name is the key's, the signature is good, each address is at most 200 printable characters, and the time is no more than five minutes ahead. A record is **good for thirty days** from its time; the app makes the next well before. Of two records for one account, every relay believes the same one: the higher count, then the later time, then the greater signature byte by byte.

An address is either a public relay's hub or a relay hosted inside someone's app, reached through the public relay it stays linked to.

> **Why it's built this way.** The thirty-day life means a relay someone left can't speak for them by an old record, however long ago the newer one was forgotten. The count means moving is just signing a record with the next number.

Records are handed over by apps as they sign in (their own, and friends' so the relay can route to them). A relay answers a question about where someone lives only for the asker's own record; nobody is told where anyone else lives, except over a link, or alongside a username they chose to be found by. Records are checked in a deliberate order: shape and time first, then the giver's allowance, then everyone's, and only then the signature, the expensive part.

#### What crosses a link

| Message | What it does |
|---|---|
| Kind 5: to someone, from someone, sealed packet | Pass a packet to a person who lives on the receiving relay |
| Kind 6: the same, naming a relay | Pass a packet to someone on a relay that stays linked to the receiver |
| Home record | Whom the sender speaks for, or where someone lives |
| Who-is | Ask the other relay who holds a username there |
| Ping | Keep a link alive and time it (sixty a minute at most) |

##### How a packet crosses

1. Ana's app sends a packet to Ben. Ben isn't connected to Ana's relay.
2. Ana's relay finds Ben's home record naming relay B, and passes the packet over its link to B, after first giving B Ana's record.
3. B checks that Ana's record names the relay that sent it. **A relay speaks only for its own people**: a packet whose sender has no record naming the sending relay is refused, and the sender's relay gives the record and tries once more.
4. B hands the packet to Ben's connected devices or holds it in his mailbox, exactly as for one of its own, under the same limits. It does this only for someone who has actually signed in there: a made-up name gets a refusal.
5. Ana's app is told the packet was taken by Ben's relay. Whether Ben was connected is not said across relays.

If Ben's record names a third relay, B doesn't forward. It returns the record and says *moved*, and Ana's relay routes the packet there itself, once.

##### When the other relay is down

The packet waits on the sender's relay, and the sender is told it is waiting.

| Waiting for other relays | Limit |
|---|---|
| For one relay | 2,000 packets or 16 MB, seven days |
| For all relays together | 32 MB (a quarter at most for what other relays asked to be kept) |
| For one sender, or one recipient | 200 packets or 1 MB |
| For an address never once reached | A minute or two, then senders are told it can't be reached |

What waits for another relay lives in memory; a restart loses it, and apps resend.

#### Uplink's official network

Uplink runs twenty relays, all the same program with linking on, each kept linked to every other.

| Region | Relays |
|---|---|
| North America | Seattle (the main server), Toronto, New Jersey, Mexico City |
| South America | Santiago, São Paulo |
| Europe | London, Paris, Madrid, Amsterdam, Frankfurt, Stockholm, Warsaw |
| Middle East and Africa | Tel Aviv, Johannesburg |
| Asia | Mumbai, Singapore, Seoul, Tokyo |
| Oceania | Sydney |

Each answers a public status page saying which relays it keeps linked, whether each link is up, and the last ping time in milliseconds. The app reads these to draw its relay map and title-bar status, and connects to the nearest relay by default.[^1]

##### Kept links

A relay can be told to stay linked to certain relays all the time. Each is dialled as the relay starts and whenever its link drops, never closed for being idle, and pinged. The official relays keep each other; a downloaded relay with Uplink's standard settings keeps a link to the Seattle relay, so the link is there before the first message.

##### One network, not twenty islands

Linking alone would make each official relay a separate place with its own usernames, rooms and accounts. Two settings make them one.

```
  any official relay                         the main server (Seattle)
  +--------------------+   kept link   +----------------------------+
  | your connection    |-------------->| usernames: claim, release, |
  | packets, mailbox,  |   username    |   which name, who-is       |
  | files, hops        |   messages    | rooms: circles, spaces,    |
  |                    |   room traffic|   calls; presence          |
  +--------------------+               | accounts, invites          |
                                       +----------------------------+
```

- **One username directory.** Username messages from any official relay are passed to the main server over the kept link, and the answers passed back. The main server takes them only from relays on its own list, and only for someone whose home record names the relay passing them on. While the main server can't be reached, a who-is asked in the last hour is answered from memory and nothing is claimed, so two people can never end up holding one name.
- **One rooms' relay.** A circle, a space and a call are rooms on one hub, so the official relays keep all their people's rooms on the main server. What a connection says about rooms travels over the link it signed in over, and the answers come back the same way. A connection whose link to the rooms' relay drops is closed, so the app reconnects rather than sitting in no room.[^2]

> **Architecture.** The near relay carries what benefits from being near: the connection itself, packets to people, mailboxes, files and hops. The main server holds what must be single: names and rooms. The price is that the main server is one place for those to fail, which the design note accepts since it already serves updates and the website.

> **Not yet.** Community relays don't join the shared directory or the rooms' relay: the main server serves rooms only for relays it keeps linked itself. On a relay of your own, usernames are that relay's (written `@name@your.relay` to everyone else), and circles, spaces and calls are on that relay alone. Presence isn't shared across relays either.

#### Moves to new keys

When someone starts over with a new identity because they fear a device was copied, the old identity signs a move statement countersigned by the new key (Part Two covers why and how). A relay that takes a move tells every linked relay as it changes, and each relay newly linked gets the last month's moves. A packet passed on for the retired identity is refused, and its sender told where they went. Relays that keep each other believe each other's whole view of a contested move; any other relay is believed only in the signed statements themselves.

#### Circle relays and public relays

Two newer kinds of relay attach to the official network without anyone's app connecting to them directly.

| | Circle relay | Public relay |
|---|---|---|
| Run by | A member, from the app, a menu-bar app or a headless server | The same, with sharing switched on |
| Serves | The circles that accepted it | Everyone on Uplink |
| Admitted by | A grant signed by the circle's owner or an admin, good 90 days, renewed while both stay | The official relays, after watching its link stay up a while |
| Holds | A copy of its circles' history, held DMs between members, Files chunks | Files chunks, copies of history and held messages, second hops |
| Reached | Through a hop kept by someone else, over links it dialled out | Only through an official relay |

Both dial out and keep their links open, so they work behind a home router or carrier-grade NAT with no port opened. Both see sealed bytes and sizes, never a person's address or what was said; history copied to a public relay is sealed again with a key only the official relay holds. A public relay never holds the only copy of anything: each Files chunk has two copies, at least one of them not on a public relay.

A host divides the disk they give into shares, one per circle and one for everyone, evenly by default; a share not in use lends its room to the others until it is needed back.[^3] When no official relay answers for 30 seconds, the app moves to one of its circles' relays through a hop, and moves back as soon as an official one answers.

#### Hops and onion addresses

A relay can carry an app's connection on to another relay, so the far relay sees the near relay's address, not the device's. The app speaks TLS to the far relay inside the hop, so the hop sees an address, a destination, timing and volume, never content. A hop goes only to the relays its keeper names, only on port 443, and only to public addresses; it is never a way into the relay's own network or a general proxy. A relay can also announce an onion address, so an app using Tor reaches it without leaving Tor. Part Two covers what each of these protects against.

#### In short

- Relays link only where their keepers allow; each proves its key over the exact address it was dialled at.
- Where someone lives is decided by a home record they signed, good for thirty days; a relay speaks only for its own people, and a packet crosses one link at most.
- Uplink's twenty official relays keep each other linked, carry connections and mailboxes near the person, and keep usernames and rooms on the main server.
- Circle and public relays add storage, history copies and hops from members' own machines, reached only through others, never directly.
- Community relays can befriend people across the network, but their circles, names and presence stay their own.

[^1]: The nearest relay became the default in app version 0.13.26. The status page is at each relay's address under /mesh, readable by anyone.
[^2]: The link rule was added after two devices on the same near relay stopped seeing each other's messages in a circle: two kept links existed between the near relay and the main server, and words went over whichever was newest.
[^3]: On a big drive a circle relay stops keeping history at 100 GB and held DMs at 50 GB, and gives the rest of a share to the circle's files. A circle relay's share is added to the limit each of its circle's Files spaces already has on the official relays.

### 16. Running a relay, and keeping it standing

Anyone can run a relay and point their app at it. This chapter covers what that takes, what a relay of your own reaches and what it doesn't, and then the other side of being open to anyone: the limits that keep one person from wearing a relay down for everyone else, how abuse is handled when the server can't read what it carries, and the relay's small part in rewards, the VPN and the chain.

#### The shape of a deployment

```
                internet
                   |  443 (TLS)          3478 / 5349 (optional, calls)
         +-------------------+          +------------------+
         | Caddy or nginx    |          | coturn (TURN)    |
         | certificate, WS   |          | shares a secret  |
         +-------------------+          | with the relay   |
                   | 127.0.0.1:8787     +------------------+
         +-------------------+
         | relay             |  runs as its own unprivileged user,
         | one executable    |  writes only to its data folder
         +-------------------+
                   |
             data folder: keys, usernames, sealed backups,
             Files, backlog log, home records
```

The relay listens on the machine's loopback address only. The web server in front holds the certificate, passes WebSockets through, allows a 10 MB request body (Files sends pieces of up to 8 MB), and must not cut an open WebSocket after a minute. The relay trusts the forwarding header from a proxy on the same machine or its private network, and counts each person by the address the proxy saw; that is why the proxy belongs beside the relay.

##### Three ways to run it

| Way | What you get |
|---|---|
| A container | An image with nothing but the program, the C library and certificates, running as a non-root user, its state in one volume. Published for x64 and arm64. A Compose file adds Caddy for TLS and, optionally, coturn for calls |
| A service | The executable for Linux on x64 or arm64 with a checksum, installed under its own user with no shell, run by systemd with a strict file-system policy, writing only to its data folder |
| Built yourself | One compile command with Dart 3.11 or later; the build fetches nothing beyond Dart itself |

> **Tip.** Nothing in the settings file is required. With no file at all the relay runs the hub, pairing channels, Files and invite words. The sample file sets three things you should keep: your relay's own public address, an empty list of admin usernames (the built-in default is someone else's), and the Marketplace switched off (apps never read a community relay's Marketplace).

##### Joining the network on first start

A relay started with no arguments, no settings file and nothing in its environment writes a settings file with Uplink's standard values, so a downloaded relay joins the network as it is. The same file can be written deliberately with an *init* command that takes the relay's public host name.

| Standard setting | Effect |
|---|---|
| Linking in list mode, with Uplink's official relays as the list | Friends on any official relay reach your relay's people, and yours reach them; no other relay links |
| A kept link to the Seattle relay | The link exists before the first message |
| The backlog kept on disk | A restart loses no held packets |
| Your public hub address (once given) | Other relays can dial you to check your key, and people add your relay in the app by it |

##### Pointing apps at it

Each person types the relay's address in the app's relay settings. The app connects, waits for the hub's hello, and if an Uplink relay doesn't answer, nothing changes and it says why. If one does, it explains what moving means before switching, and a single row switches back to Uplink's relays.

#### What a relay of your own reaches

The app talks to one relay at a time. Linking lets friends be on different relays, but most of what a relay keeps is still its own.

| Between people on different relays | Works? |
|---|---|
| Friends by username: requests, messages, reactions, edits, read marks | Yes, where both relays link. A friend elsewhere is added as `@name@their.relay` |
| Group chats among friends | Between members who are friends |
| Calls, voice channels | Not yet: a call is a room on one relay |
| Circles and spaces | No: everyone in one must use its relay |
| Presence | Not shown across relays |
| Usernames | Each relay's own; `@maya` on yours may be someone else than `@maya` elsewhere |
| Signing in to an account by username | Only on the relay it was made on, until a device lists itself on another |
| Waking a closed iPhone | Only on Uplink's relays (it needs Apple's key for the app) |
| Number checks and network sign-ins | Off unless you set up your own texting service and your own apps with those networks |
| Texts (SMS) | Unaffected: they don't use a relay |

So a relay of your own suits a group that moves together, a family or a team, whose people can still be friends with anyone on the wider network.[^1]

> **Careful.** Moving to your own relay is a real move. An account, its username and its circles stay where they were made. The app warns before switching, and keeps everything locally so moving back is one press.

##### What the keeper can see

The same as any relay's keeper: which identities talk to which, when and how much, and with linking on, which of its people talk to people on which other relay. Never what. With the backlog on disk, that metadata survives restarts for up to a month.

#### Optional parts

| Part | Setting area | Notes |
|---|---|---|
| Linking with other relays | `GHOST_FED`, `GHOST_PUBLIC_HUB`, allow and block lists | Off by default; needs a public address reachable from outside and outbound port 443 |
| Sign-ins bound to your host names | `GHOST_HUB_NAMES` | Recommended once your people's apps sign the newer way (Chapter 41) |
| The backlog on disk | `GHOST_HUB_KEEP_HELD` | On in the standard settings |
| Calls through your own TURN server | `GHOST_TURN_SECRET`, `GHOST_TURN_URLS` | Without it, calls between two strict networks don't connect |
| Link helpers for direct device links | `GHOST_LINK_HELPERS` | Without them, devices link directly only on one network |
| Room size | `GHOST_ROOM_MOST` | 500 unless set, never under 64 |
| Memory on the wire | `GHOST_WIRE_*` | Defaults suit about 300 MB of memory |
| Hops for other apps | `GHOST_HOP`, `GHOST_HOP_TO` | Off; goes only to the relays named |
| An onion address, a place on the map | `GHOST_ONION`, `GHOST_PLACE` | Said in the hello; nothing is looked up |
| Files limits | `GHOST_FILES_*` | Lower the total to fit your disk |

> **Tip.** A keeper can check a relay three ways: fetch its address and see the one-line answer, read the line it prints on start (what is on, how many pairings and spaces it holds, its relay name), and in the app, where the relay settings say whether the relay passes messages to others.

##### A relay without a server

There is a lighter way to help: a **circle relay**, run from the app, a menu-bar app on a Mac, or a headless service on a Linux box or NAS. It is the same hub with a disk budget, upload and download caps, a monthly total, and a set of circles to serve (Chapter 43). It never takes more than its host chose; within 5% of a full drive it stops taking new files. It needs no open port: a headless one prints a pairing code, and is then managed from the app on another device, with every request signed by a paired device and carried through Uplink's relays.

> **Not yet.** A circle relay with a window of its own exists on the Mac; on Windows and Linux it runs inside the app or headless, not yet as its own windowed app. Hosting isn't offered on an iPhone or in a browser.

#### Limits

A relay accepts connections from anyone who can make a key, and keys are free. Every allowance is therefore built so that no one party can use up a shared one, and so that people who have been around a while always have room.

##### The shape of the rules

- **Counted by place, not just by key.** A place is an IPv4 address, or the first 48 bits of an IPv6 address. Many installs from one place share that place's allowance.
- **Established people are protected.** An install that has held a username here, or given its own home record here, for two days, as the relay saw it, is established. New installs share half of several allowances among all of them; the rest is always there for the established.
- **Cheap checks first.** A message's shape is checked before anything is counted, and a signature (the expensive part) last.
- **Memory is bounded everywhere.** Every table that strangers can grow has a ceiling and an eviction rule.

##### The main numbers

| What | Limit |
|---|---|
| Connections open at once | 20,000 (past it, closed as full) |
| Time to sign in after connecting | 10 seconds |
| Devices per identity | 8 |
| Names watched for presence | 500 per connection |
| Rooms looked at | 200 per connection |
| Username lookups | 120 an hour per identity, shared by its devices |
| Username shape | 3 to 20 letters, digits, dots and underscores; service-like names reserved |
| Codes texted to verify a number | 3 an hour and 6 a day per install, and per number |
| Tries at a code | 10 an hour; a code lasts 10 minutes |
| Account backup lookups and downloads | Capped per connection and per account each hour |
| Proofs and imports from other networks | 40 an hour per install |
| Link previews fetched | 120 a minute per place, 32 at once |
| Hops | 16 open and 60 a minute per place, 2,000 in all; closed after 5 minutes idle |

##### Between relays

| What | Default |
|---|---|
| Packets one linked relay may pass in a minute | 1,200 |
| Bytes one linked relay may pass in a day | 512 MB |
| Usernames one linked relay may ask after in an hour | 600 |
| An install's share across relays | A quarter of the minute's packets, an eighth of the day's bytes |
| New relays one install may make this relay dial | 8 an hour |
| Strangers' relay hellos | 30 a minute shared; a checked relay has its own 30 |

A linked relay's limits are counted by the address this relay checked it at, so a relay can't get more by making new keys. A relay told it is over its limit backs off 15 seconds, doubling each time to an hour, then sends one packet to test before the rest.

##### Dialling out safely

Addresses a relay dials come from other people: a home record, a username typed after an `@`, an address another relay claims. Before anything is dialled, an address must be `wss://` on port 443 with a path ending in the hub, and **every** address its name resolves to must be public: not loopback, private, link-local, carrier NAT, documentation or reserved, nor an IPv4 address of those kinds written as IPv6. The connection goes to the address that was checked, never looked up a second time, with TLS still verifying the name. Only a successful upgrade is accepted, never a redirect, and all of it within ten seconds. The link-preview fetcher and the hop follow the same rule.

> **Why it's built this way.** A server that dials addresses strangers give it is a classic way into the server's own network. Resolving once, checking every answer and connecting to exactly what was checked closes the gap between check and use.

#### Abuse and spam

The relay can't read anything it carries, so it can't moderate content. Its defences are structural, and moderation of what people say lives in the apps and in each circle's own roles.

What the relay does do:

- **Makes impersonation impossible.** Every packet is stamped with the sender's proven identity; host-bound sign-ins stop a sign-in being replayed at another relay; read-only rooms are enforced on the relay with the owner's key.
- **Caps everything a stranger can grow**, as above, by place and by identity, with established people protected.
- **Reserves names** that would read as the service or its staff.
- **Notices copied devices.** Where an account lists its devices, a connection sending from a device not on the list is written to the relay's output once a day. Nothing is refused for it yet; a later stage may warn the account or refuse.
- **Retires moved identities** across every relay, so a copied key can't keep using a name its owner abandoned.
- **Lets keepers block relays** by host or by relay name, whatever the linking mode.
- **Takes reports** for the Marketplace's plugins and their authors, reviewed by people.

> **Note.** A relay's keeper has an admin page, behind a password and a list of usernames allowed to try it (five tries an hour). It manages badges, Stardust gifts and claw-backs; it can't read messages, because nothing on the relay can.

#### Rewards for running a relay

A keeper may earn Stardust, Uplink's points, for a relay that links with the network. The relay names its keeper's identity at a public reward address; the keeper claims it in the app; the relay that keeps Stardust then looks at it every ten minutes and counts what the two relays carry for each other, measured on its own side, never taken from the claimed relay's word.

| Rule | Value |
|---|---|
| A day's pay, when up 90% of the looks | 20, plus 1 per 10 MB carried, at most 200 |
| Pool shared among all relays each day (when Stardust can leave the app) | 5,000 by default |
| Look | A fresh number the relay must sign with its relay key |
| A keeper | A person: a username held a month and a number verified a month ago |
| A day counts | Only where the relay carried for at least 3 established people, 100 MB each at most |
| One keeper's relays | At most 5, counted in full, then a half, a quarter, and so on |
| One network (IPv4 /24, IPv6 /48) | Counts once |
| Paid | Held 30 days, so a relay found faking can be clawed back |
| The project's own relays | Never paid |

> **Careful.** The rules exist because the first version could be farmed. An audit in December 2026 found that unsigned answers were paid in full, a script signing for a thousand keys took most of the pool, and fresh keys dodged the keeper's halving. Signed answers, the pool, and "a keeper is a person" were the fixes. What still stands between a determined farmer and the pool is the cost of month-old accounts with month-old verified numbers.

> **Not yet.** Stardust is on Monad's test network only. How it is kept and moved on the chain is Part Six's subject.

#### The VPN and the chain, briefly

Both are covered elsewhere; here is only the relay's share.

- **The VPN's authority** can run inside a relay. It decides who may connect and how much they have: an account at least a week old, one wallet to an account, 5 GB a month free at 20 Mbit/s, each node at most 100 connections at once and 1 TB a month, and more bought with Stardust, up to 100 GB per wallet in 30 days. The WireGuard nodes are a separate program on separate addresses, meeting the authority only through signed messages, so they can move off the relays. Neither keeps where anyone goes, only bytes per lease. Part Three covers the tunnel.
- **Passed on for the app.** A wallet's questions to a chain's public servers, and the app's usage events, go through the relay so those services see the relay's address, not the device's. Each goes only to the services named, with nothing of the asker's attached, and nothing is kept or logged.
- **The chain features** (on-chain usernames, Stardust's bridge, paid circles) each have a relay side that is off unless configured, and live on Monad's test network. Part Six covers them.

#### In short

- A relay runs behind a TLS proxy as one unprivileged executable, by container, service or a build of your own, and joins the network with standard settings on first start.
- A relay of your own reaches friends across the network, but circles, calls, usernames and accounts stay on it.
- Every allowance is counted by place and identity, protects established people, and checks cheap things before expensive ones.
- Abuse defences are structural, because the relay can't read content: proven senders, bounded tables, retired identities, blocked relays.
- Relay rewards are paid for real carriage for real people, held 30 days, on a test network; their remaining weakness is the cost of aged, verified accounts.

[^1]: The full list of what moves and what doesn't is on the self-hosting page of the docs, which also explains add-me links and invite words across relays.

## Part Five: Building on Uplink: the SDK

Everything so far has been about Uplink the app. This part is about Uplink as a platform: the software development kit that lets another program speak in an Uplink space exactly as the app does. A bot that greets newcomers, a server that posts each trade as it happens, a web page with a community's chat in one tag, a dashboard for whoever runs it.

The SDK is not a gateway or a hosted API. There is no Uplink server holding your messages for you to fetch. Each library carries the protocol itself: it makes keys, signs in to a relay, derives a space's room and key from its link, seals and opens every message on the machine it runs on, and checks every roster it hears. The relay carries bytes it cannot read, for an SDK program as for a phone.

The chapters go from the layers and the identity model, through spaces, rosters and the chat, to the web component, cards in messages and the dashboard, and end with worked examples, how the libraries are held to one another, and what is still to come.

### 17. The SDK's shape: layers, keys and the hub

The Uplink SDK is one public repository holding a protocol, four libraries that speak it, a command line, a web component with a dashboard, and a file of test vectors that binds them all together.[^1] This chapter lays out those layers, then covers the two things every program built on Uplink needs before it can say anything: a key, and a signed-in connection to a relay.

#### The layers

```
                 +-------------------------------------------+
   on a page     |  web component          owner's dashboard |
                 |  (a space's chat in     (make a space, set  |
                 |   one tag)               roles, moderate)   |
                 +---------------------+---------------------+
                                       | built on
   in a program  +----------+----------+----------+----------+
                 |  Rust    | TypeScript|   Go     |  Dart /  |
                 |  core    | (browser, |          |  Flutter |
                 |(reference)| Node...) |          |          |
                 +----+-----+----------+----------+----------+
                      |  held to, byte for byte
                      v
                 +-------------------------------------------+
                 |  test vectors: keys, names, signatures,    |
                 |  sign-in, a space's room/token/key, sealed |
                 |  packets, signed rosters, feeds, cards     |
                 +-------------------------------------------+
   from a shell     command line (built on the Rust core)
```

| Layer | What it is | Built on |
|---|---|---|
| Rust core | The reference implementation of the protocol: identity, the relay's hub, spaces, the chat, rosters, cards | The RustCrypto crates for P-256, SHA-256, HMAC and AES-GCM; Tokio for networking |
| TypeScript library | The same protocol for browsers, Node 22 and later, Deno and Bun | The audited `@noble` cryptography libraries |
| Go library | The same, for Go services | Go's standard library cryptography |
| Dart library | The same, for Dart and Flutter (the web too) | The cryptography library the app itself uses |
| Command line | Make a space, write in it, moderate it and keep it, with no code of your own | The Rust core |
| Web component and dashboard | A space's chat on any web page, and a static page for its owner | The TypeScript library |
| Test vectors | Fixed inputs and the exact bytes every library must produce from them | Written by the Rust core |

> **Why it's built this way.** Each language has a native library rather than a thin wrapper around the Rust core. A Go service gets a Go library with Go's own idioms and no foreign code to ship; a web page gets plain JavaScript with no WebAssembly. The price is four implementations of the same protocol, which is why the vectors exist: they turn "four libraries that agree" from a hope into a test.

> **Architecture.** The SDK talks to the same relays, the same rooms and the same wire format as the app. A message a bot writes with the Go library is opened by a phone running Uplink, and the other way round. There is no separate "developer" network.

##### What it covers today

The SDK does spaces: making them, joining them from a link, their chat (messages, replies, threads, edits, deletions, typing, presence), their signed roles and moderation, and cards in messages. It does not yet do calls, files, direct messages or a whole circle at once; the last chapter of this part lists what is planned.[^2]

#### Keys: identity for an app or a bot

##### There is no account

On Uplink a key *is* an identity. There is nothing to register and no server that knows who you are. Whoever holds a key is that name, on every relay. For a platform this means its identity is something it generates and keeps, not something it is issued.

A key is an ECDSA key pair on the NIST P-256 curve, the same as the app's. Three things come from it:

| What | Size | Where it shows |
|---|---|---|
| The secret (the scalar) | 32 bytes, written as 64 hex digits | Nowhere. It is all there is to the key: save it and the same identity loads anywhere |
| The public key | 33 bytes compressed, 66 hex digits | In a space's link, naming the space's owner |
| The id | The first 16 bytes of the SHA-256 of the public key, 32 hex digits | Everywhere others see you: who wrote a message, who is here, who holds which role, who is banned |

Signatures are ECDSA over SHA-256, written as 64 raw bytes (r then s), and deterministic as RFC 6979 makes them, which is what lets the test vectors pin exact signature bytes.[^3]

> **Key idea.** The id is a hash of the public key, so anyone can check that a public key belongs to an id without asking anyone. This is what lets every reader verify a roster on its own: the space's link carries the owner's public key, and a roster's signer carries theirs.

##### Which key for what

A platform normally holds more than one key, each with a different job and a different home.

| Key | Lives | Does |
|---|---|---|
| The owner's | Offline, or in a secret store few people can reach | Owns the space. Signs rosters and is the only key that can name admins |
| A bot's or a server's | On the server that runs it | Speaks in the space. Made an admin by the owner when it needs to moderate |
| A person's | Their own device or browser | Who they are. Made by the app, or by the web component in their browser. Never on your server |

> **Tip.** Generate the owner's key once, on your own computer, and never put it on a server. Give each bot a key of its own and have the owner make that key an admin. If the bot's key leaks, the owner takes its admin away with one signed roster; if the owner's key leaked, there would be no one above it to undo the damage.

> **Careful.** A lost key is gone. No relay ever sees a secret, so nobody, Uplink included, can reset or recover one. Lose the owner's key and nobody can name admins in its spaces again; leak it and someone else can.

#### The hub: one connection for everything

A relay exposes a single WebSocket endpoint called the hub. A program opens one connection, signs in once with its key, and carries every space it uses over that connection. Part Three covers the relay protocol in full; here is what an SDK program sees of it.

##### Signing in

```
  program                                   relay's hub
     |  ---- open WebSocket ------------------->  |
     |  <--- hello: a fresh random number,        |
     |       and what the hub supports  --------  |
     |                                            |
     |  sign( "ghost-hub v1 " + number )          |   v1
     |  or sign( "ghost-hub v2 " + host + number )|   v2: bound to the host
     |                                            |
     |  ---- id, public key, signature, device -> |
     |  <--- ok, the hub's clock, how many        |
     |       packets were held for this id -----  |
```

1. The hub speaks first, with a random challenge made for this connection.
2. The program signs it. If the hub says it supports the second version, the signed message also carries the host name the program connected to (lower case, with the port only when it is not the scheme's default), so a signature made for one relay cannot be replayed to another.
3. The program sends its id, its public key, the signature and a device name.
4. The hub checks that the public key hashes to the id and that the signature verifies, and answers. The secret never leaves the program.

The device name is a label of the program's choosing, up to 64 characters (`lobby-bot`, a server's name). One id may be signed in from up to eight devices at once, so a bot can run in more than one place.[^4]

##### What travels over it

Everything after sign-in is either a small JSON control frame (join a room, leave it, watch who comes and goes, look up a username) or a binary frame whose first byte says what it is.

| Frame | Carries |
|---|---|
| To one person | A sealed packet for every device of an id; held while they are away |
| To a room | A sealed packet for everyone else in a room |
| To a room, kept | The same, and the relay also keeps it for whoever joins later |
| A reaction | A small packet (512 bytes at most) in a room |
| To one in a room | A packet for one id's devices alone, where the hub supports it |

A packet is at most 64 KB on the relay. The SDK keeps one message, as written, under 48,000 bytes so that it fits sealed in one packet with room to spare.[^5]

> **Architecture.** The relay never decides anything about a space's chat. It routes packets to rooms, keeps the newest kept packets, and says who came and went. Who may write, who is banned, what a message says: all of that is sealed and decided on each reader's own machine. The next chapter shows how.

##### Staying connected

A connection can drop when a network changes or a relay restarts. When it does, the libraries report the close and its code, and the program connects again and reopens its spaces; it is handed what was said meanwhile. The SDK's own long-running tools wait a little longer after each failure (doubling up to a minute in the command line's keeper, up to 30 seconds with jitter in the web component).

One close code matters: **4409** means a newer connection took this one's place, because the same id connected again under the same device name or from a ninth device. Reconnecting would just push the other one out in turn, so the right response is to stop, or to connect under another device name. The web component and the dashboard both treat 4409 as "opened somewhere else" and do not retry.

> **Tip.** Give each running copy of a bot its own device name. Two copies under one name will keep knocking each other off the hub with 4409.

##### Which relay

Uplink's own relays are reached at `wss://satellite.im/hub` and act as one: a space on one is the same space on all. A space whose link names another relay lives there, and the libraries and the command line follow the link to that relay's hub. For testing, a relay runs on a developer's own computer and is reached at a local address; the SDK's live tests run that way.[^6]

#### In short

- The SDK is a Rust reference core, native TypeScript, Go and Dart libraries, a command line, and a web component with a dashboard, all speaking the app's own protocol on the app's own relays.
- Every library is held byte for byte to one file of test vectors written by the core.
- A key is an identity: a P-256 pair whose id is a hash of its public key. There is no account, and no way to recover a lost key.
- Keep the owner's key offline; give each bot its own key and make it an admin.
- A program signs in to a relay's hub by signing a challenge (bound to the host in v2), then carries every space over that one connection. Close code 4409 means "replaced": stop, don't retry.

[^1]: github.com/UplinkMessenger/uplink-sdk, under the MIT licence. The guide and reference, with every example in each language, are in the developer docs under "Uplink SDK" (satellite.im/docs/sdk). The repository calls itself early work, built in the open.
[^2]: The libraries are not yet published to npm, crates.io or pub.dev, and the Go module is not tagged; each is added from the repository. Publishing them with version numbers is on the roadmap.
[^3]: A library need only make signatures that verify and verify the vectors' signatures; deterministic signing is what makes exact bytes reproducible, and the Rust core and the app both sign that way.
[^4]: A connection may also ask to be told when up to 500 ids come and go.
[^5]: A message's words are cut to 4,000 characters, as the app cuts them.
[^6]: The relay is its own public repository, uplink-relay. Part Four covers running one.

### 18. Spaces, rosters and the chat

A space is where everything in the SDK happens. This chapter covers what a space is made of, how its link carries everything needed to join it, how its chat works when there is no server keeping the conversation, and how a signed roster decides who may do what, including the `comment` permission that turns a space into a leader's feed.

#### The shape of a space

```
                  the space's seed: 32 random bytes
                               |
        +----------+-----------+-----------+-----------+
        |          |           |           |           |
   "voice room" "voice token" "voice key" "hangout   "hangout
        |          |           |          room"      token"
        v          v           v           v           v
    call room  call token  sealing key  chat room   chat token
    (16 bytes) (32 bytes)  (32 bytes)   (16 bytes)  (32 bytes)
        \__________/           |          \___________/
     what the relay sees  never leaves   what the relay sees
                          the members'
                            devices
```

A space is a 32-byte random seed, and everything else is derived from it. Each derived value is an HMAC-SHA256 of a fixed label under the seed, so the same seed gives the same room, token and key on every device, and knowing one derived value gives away nothing about another.[^1]

| Derived | Size | Used for |
|---|---|---|
| Chat room | 16 bytes | The room's name on the relay's hub |
| Chat token | 32 bytes | What lets a device into that room; the first to join sets it |
| Sealing key | 32 bytes | AES-256-GCM key for everything said in the space |
| Call room and token | 16 and 32 bytes | The space's call, for the app (the SDK does not join calls yet) |

> **Key idea.** Whoever holds a space's link holds its seed, so they hold the room, the token and the key. The relay holds none of the three until a device tells it the room name and token, and it never learns the key.

##### Owner, kind and relay

Three more things describe a space:

- **The owner**, a public key. Its signature, or that of an admin it named, is what makes a roster believed. A space can have no owner, in which case everyone is a member and nobody can moderate.
- **The kind**: text (a chat; the SDK's default), voice (a call with a chat beside it), files (shared files with a chat beside them) or open (a floor people walk around). With the SDK today, every kind is reached through its chat; a files space's roles also carry the two file permissions.
- **The relay**, only when the space lives on a relay other than Uplink's own.

##### The link

The link is the whole space, written down. Making a space needs no server call: a program generates a seed, writes the link, and the space exists once someone joins it.

```
https://satellite.im/join/#<seed>.<name>.<owner>.<kind>@<relay>

  seed    64 hex digits                       always
  name    the name, base64url                 optional
  owner   the owner's public key, 66 hex      left out when nobody owns it
  kind    text, files or open                 left out for voice
  relay   a host name                         only for another relay
```

Everything sits after the `#`, which a browser never sends to a server. Opening the link on the website tells the website nothing about the space; the page reads the fragment locally and joins in the browser.[^2]

> **Careful.** A link is a key. Anyone who has it can read everything said in the space, and a ban does not change that: it keeps a person's words out, but they still hold the seed. To start again without someone reading, make a new space and share the new link. For anything private, use a space whose link you do not publish.

> **Note.** Every message in a space is sealed with the one key derived from the seed. There is no per-message ratchet in a space, so a seed that leaks opens what the relay still keeps, past as well as future. Part Two compares this with the forward secrecy of direct messages.

#### The chat without a server

There is no Uplink server that stores a space's conversation. The chat is a set of devices in one room on a relay, each sealing what it says with the space's key and each keeping its own copy of what it has heard. The relay helps in two ways: it keeps a room's newest kept packets for latecomers, and it says who came and went.

##### What gets said

Every packet in a space's room is a small JSON document sealed with AES-256-GCM: twelve random bytes of nonce, then the ciphertext and its 16-byte tag, bound to the fixed associated data `ghost-net-v1`, exactly as the app seals.[^3] One field names its kind.

| Kind | Kept by the relay? | What it says |
|---|---|---|
| Hello | No | "I'm here, and this is my name"; may ask the others to say hello back |
| Message | Yes | A new message: its id (16 hex digits), words, time, the writer's chosen name, and optionally a reply, a thread and cards |
| Edit | Yes | New words for one of the writer's own messages |
| Delete | Yes | Take a message away |
| Typing | No | Started or stopped typing |
| Roster | Yes | A new signed roster |
| Kick | No | "You are out", to one id |
| Sync request | No | "I have messages up to this time and roster version this; what did I miss?" |
| History | No | An answer to a sync request, to one asker |

The writer of a message is not written inside it: the relay says which id sent each packet, and that id, which the relay checked at sign-in, is who wrote it.

##### Joining and catching up

```
  newcomer                relay's hub                  devices already there
     | -- join(room, token) -->|                                 |
     | <-- ok, who is here ----|                                 |
     | <-- the room's kept packets (messages, edits, roster) ---|
     | == hello (please answer) =================================> |
     | <================================ hello, to the newcomer == |
     | == sync request: "since T, roster version V" ============> |
     |                         |   the one with the lowest id answers
     | <======== history, in lots under 48,000 bytes, to me ====== |
     | <======== the roster, if theirs is newer, to me ========== |
```

1. The newcomer listens first, then joins the room with its token. The relay answers with who is there and replays the room's kept packets: by default the newest 300, kept for as long as the relay is set to keep them.[^4]
2. It says hello and asks the others to say hello back, each to it alone, so it learns who is present.
3. It sends a sync request naming the newest message it holds and its roster version.
4. Of those present, only the device with the lowest id answers, so one copy of the history comes back instead of one from everyone. The answer lists up to 1,000 missed messages, cut into lots that each fit one packet, sent to the asker alone. If the answerer holds a newer signed roster, it sends that too.

Each library keeps up to 5,000 messages in memory and hands them to a program in time order.

> **Why it's built this way.** With no server holding the conversation, history has to come from somewhere. The relay's kept packets cover a quiet space; members answering each other cover a busy one. Picking the lowest id as the single answerer is a rule every device can apply on its own, with no coordination.

> **Careful.** In the libraries as they stand, messages in a history answer are taken with the writer the answer names for each, and without the roster check a live message gets. The relay vouches for who sent the history packet, not for who wrote each message inside it, so a history answer is only as honest as the member who sent it.[^5]

#### The roster: signed roles, enforced by every reader

The relay checks nothing about who may write. A space's rules live in one document, its **roster**, and every device enforces it on what it hears.

##### What a roster holds

| Part | Meaning |
|---|---|
| Owner | The space's owner's public key, as the link names it |
| Version | A number; only a higher version replaces one held |
| Roles | Each an id, a name, a rank, a set of permissions and an optional colour |
| Assignments | Which id holds which role |
| Admin grants | For each admin, the owner's own signature over "this id is an admin" |
| Banned, muted | Sets of ids |
| Newcomer role | The role of anyone not assigned one |
| Signer | The id and public key that signed it, and the signature |

A new space starts with three roles:

| Role | Rank | Permissions |
|---|---|---|
| Admin | 30 | Everything the space's kind has, and changing the roster. Named by the owner alone |
| Moderator | 20 | Speak, video, send messages, invite, mute others, remove people, manage messages |
| Member | 10 | Speak, video, send messages, invite |

Newcomers are Members unless the roster says otherwise. In a files space, members can add files and moderators can manage them. The owner is above every role and may do everything.

##### When a roster is believed

A device takes a roster only when all of these hold:

1. Its owner is the owner the space's link names.
2. Its version is higher than the one held.
3. The signer's public key hashes to the signer's id, and the signature verifies over the roster's exact bytes.
4. The signer may manage the space: the owner, or an admin whose admin grant carries the owner's valid signature.
5. Every admin it names has such a grant, so nobody can make themselves an admin by writing it in.
6. It does not ban or mute the owner, and its newcomer role exists and is not Admin.

> **Key idea.** Because the owner's public key is in the link and every admin's standing is the owner's own signature, any device can check any roster with nothing but the link. A relay cannot forge one, and neither can a member.

##### How the rules are applied

Each device applies the roster on both ends:

- **Writing.** A library refuses, before sending, anything the roster does not allow its own key, with a clear reason. The call fails and says nothing to the space.
- **Reading.** Every device drops a message from someone the roster says may not write, ignores packets from banned ids, honours a deletion only from the writer or from someone allowed to manage messages who outranks the writer, and obeys a kick only from someone who may remove people and outranks it.

Every moderating action works only on someone ranked below the actor.

| Action | Effect | Who may |
|---|---|---|
| Ban | Written into the roster; the person is put out, and everyone's devices drop what they write | Owner and admins (it signs a roster) |
| Remove | A kick: out now, may come back | Those with "remove people", moderators up |
| Mute | Written into the roster; their microphone is off in the space's calls | Owner and admins |
| Delete | The message is taken away for everyone | Its writer; those with "manage messages", moderators up |
| Give a role | A new roster | Owner and admins; only the owner names admins |

> **Tip.** Change the roster from the newest one you have heard. A change made from an older roster carries a version everyone else is already past, and they will ignore it.

##### Keeping the roster findable

A newcomer learns the roster from the relay's kept packets or from someone present. In a busy space the roster can fall out of the relay's newest 300, and a newcomer alone in the room would not know who the moderators are. A **keeper** fixes this: a program that stays in the space, answers history requests, and says the same signed roster again now and then. Re-sending it changes nothing, since it is the same signed document. The command line's keeper does this after every 150 messages, edits or deletions, or every six hours, whichever comes first. Libraries can also open a space with a roster saved from before, which is believed if the owner's signature checks out.[^6]

#### The `comment` permission and the leader's feed

A **feed** is a space where a few people post and everyone else talks underneath each post, in its thread. It is built entirely from the roster; the relay knows nothing of it.

The `comment` permission means: write in a thread, under a post, and nowhere else. "Send messages" covers it, so anyone who may send messages may also comment. To make a feed:

1. Add a role whose permissions include `comment` but not "send messages" (the dashboard calls it Commenter, rank 5, with invite and comment).
2. Make it the newcomer role.
3. Give the leaders Member or higher.

```
                 post (by a leader: needs "send messages")
                  |
                  +-- comment  (anyone with "comment")
                  +-- comment
                  +-- reply in the comments
                 post
                  +-- ...
```

Every reader holds writers to it: a top-level message from someone who may only comment is dropped, and a library refuses to send one with "this space's roles let you comment, not post".

```
// a commenter role for newcomers, leaders as members
chat.updateRoster((r) => {
  r.roles.push(new Role({ id: 'commenter', name: 'Commenter',
                          rank: 5, perms: ['invite', 'comment'] }));
  r.newcomer = 'commenter';
});
chat.setRole(leaderId, 'member');
await chat.send('In with you.', { thread: post.id });   // a comment
```

> **Why it's built this way.** The new permission was added at the end of the list, and the default roles do not name it. A new space's roster therefore reads exactly as it did before, and an older build that does not know `comment` keeps it as an unknown permission and writes it back unchanged, so the roster's signature still verifies.

> **Not yet.** At the time of writing the Uplink app itself does not know `comment`. It carries the permission through untouched, but it still requires "send messages" to accept a message, so in the app a commenter cannot write and their comments are dropped. Feeds work fully between SDK programs and the web component today.[^7]

A common pattern is two spaces: a feed where leaders post, and a second space where newcomers write as members, as the room anyone can talk in.

#### In short

- A space is a 32-byte seed; its room, token and sealing key are all derived from it, and the link carries the seed after the `#`.
- The link is a key: anyone who has it can read the space, banned or not. Spaces have no per-message forward secrecy.
- The chat has no server: devices keep their own copies, the relay keeps the newest kept packets, and the lowest-id device answers each newcomer's request for history.
- The roster is a signed document every device checks against the owner key in the link; the relay enforces nothing.
- The `comment` permission makes a leader's feed. It works between SDK programs and the web component; the app does not know it yet.

[^1]: Each value is HMAC-SHA256 under the seed of the words "ghost-net" and the label, followed by a byte 1; rooms take the first 16 bytes of the result. The labels are the app's own, which is why a space made with the SDK opens in the app.
[^2]: The link's parts are separated by dots in that order, each optional after the seed.
[^3]: The same associated data binds every sealed packet in Uplink. Part Two covers the sealing in depth.
[^4]: The figure of 300 is the relay's default. Part Four covers how long a relay keeps a room's packets.
[^5]: Messages the relay itself replays from its kept packets do not have this weakness: for those, the relay names the sender.
[^6]: The web component and the dashboard save the newest signed roster in the browser's storage for this reason, as a head start.
[^7]: The app's roles carry permissions it does not know as unknown entries, written back in place; this is the same rule that let file permissions be added without breaking older builds.

### 19. On a page: the web component, cards and the dashboard

The libraries are for programs. Most communities, though, live on web pages and inside other apps. This chapter covers the three pieces built for that: a web component that puts a space's chat on any page with one tag, cards that let an app put its own things (a trade, an order, a match) into messages, and a static dashboard for whoever runs the space.

#### The shape of it

```
   your web page                                         Uplink app
  +--------------------------------------+               (phones, computers)
  |  <uplink-chat space="...link...">     |                      ^
  |  +--------------------------------+  |                      |
  |  | shadow DOM: list, threads,     |  |                      |
  |  | composer, cards                |  |                      |
  |  +--------------------------------+  |                      |
  |  | TypeScript library:            |  |                      |
  |  |  visitor's key (site storage)  |  |                      |
  |  |  seal / open with space key    |  |                      |
  |  |  check the signed roster       |  |                      |
  |  +---------------+----------------+  |                      |
  +------------------|-------------------+                      |
                     | WebSocket: sealed packets only           |
                     v                                          |
              relay's hub  <------- same room, same key --------+
```

> **Architecture.** The web component is the TypeScript library with a face. It is not a client for some Uplink web API: each visitor's browser is a full participant in the space, holding its own key, sealing and opening every message itself, and checking every roster. People in the Uplink app who have the same link are in the same chat.

#### The web component

##### Two lines

```
<script src="https://satellite.im/sdk/uplink-chat.js" defer></script>
<uplink-chat space="https://satellite.im/join/#..."></uplink-chat>
```

The element draws itself inside a shadow DOM, so the page's styles do not leak in, and fills whatever height the page gives it. A bundler can import it as a package instead of using the hosted script.

##### Attributes

| Attribute | Meaning |
|---|---|
| `space` | The space's link. Required |
| `name` | A name to write under, for a page that already knows its visitor. Skips the step where they pick one |
| `hub` | A relay's hub, where it is not the one the link names or Uplink's own |
| `mode` | `chat` (the default); `feed`, each message a post with its comments a click away; `live`, one line a message, as beside a stream |
| `theme` | `auto` (follow the visitor's system, the default), `dark` or `light` |
| `header` | `off` leaves out the bar with the space's name, who is here and "Open in Uplink" |

Every colour, the corner radii and the font are custom properties the page can set, and role colours from the roster show on names, with owners, admins and moderators tagged.

##### Events

| Event | When | Carries |
|---|---|---|
| `uplink-ready` | Signed in and the chat is open | The visitor's id and the space's name |
| `uplink-message` | A message arrives, new or caught up | The message |
| `uplink-error` | Connecting or sending failed | What went wrong |
| `uplink-embed` | A card, or one of its buttons, is clicked | The message, the card, its index, the button (or none) and the link that would open |

From script, a page can also send as the visitor, hand in a key of its own, reach the underlying chat object for anything else the library can do, or reconnect.

##### Where the sealing happens

Everything cryptographic runs in the visitor's browser:

1. **The key.** The first time a visitor comes, their browser generates a P-256 key and keeps its secret in that site's local storage, so they come back as the same person. That is what makes a ban hold on them and keeps their messages theirs to edit.
2. **Signing in.** The browser signs the hub's challenge with that key, under a device name made from the site's host and a short random mark for the tab.
3. **Sealing.** Each message is sealed with the space's key, derived from the link in the page, before it leaves the browser. Messages from others are opened in the browser.
4. **The roster.** The browser checks every roster's signatures against the owner in the link, and saves the newest signed one in local storage as a head start for next time.

> **Tip.** A site with its own accounts can hand the element the key each user should write as, instead of letting the browser make one. Keep those keys per user, on the user's side; a server holding everyone's keys can write as anyone.

> **Careful.** The link is in the page, so anyone who can read the page can read the chat. That is what a public site chat is for. Also remember who you are trusting: the sealing is only as good as the script doing it. A page loading the hosted script trusts whoever serves it; a page that wants to be sure serves its own build. And a key kept in a site's local storage can be read by any script running on that site.

##### What a visitor sees

Before first writing, a visitor picks a name (up to 40 characters), unless the page gave one. Threads open over the list with a way back, in every mode but `live`. In a feed every message is a post and its thread is its comments; someone who may only comment sees "Open a post's comments to join in" in place of the box. Up to 300 messages are drawn at first, with "Show earlier" for more. If the connection drops the element retries, waiting longer each time up to 30 seconds; if it was replaced by the same key elsewhere (close code 4409), it stops and says so; if the visitor is removed or banned, it says that.

#### Cards in messages

A **card** is something an app puts under a message: a trade, an order, a match, a listing. It has a title, a few lines, facts in a row, buttons, an accent colour, a link, and data of the app's own. A trading desk's channel posts a trade as a card, and a tap opens that trade in the trading app; a shop posts an order; a game posts a match.

##### What a card holds

```
  +--- accent -------------------------------------------+
  |  trade.example                (the link's host)       |
  |  Long BTC-PERP                (title)                 |
  |  Swing entry on the 4h retest (words)                 |
  |                                                       |
  |  Entry      Stop       Target (facts: name, value)    |
  |  64,200     63,100     66,000                         |
  |                                                       |
  |  [ Open trade ]  [ Chart ]    (buttons)               |
  |  Pro signals                  (footer)                |
  +-------------------------------------------------------+
     + the app's own data, sealed with it, never shown
```

| Part | Rule |
|---|---|
| Kind | The app's own word for what it is: lowercase letters, digits and `_ . -`, starting with a letter or digit, 32 at most. Anything else reads as `card` |
| Title | 120 characters at most |
| Words | 1,000 characters at most |
| Footer | 120 characters at most |
| Link | `https://` only, 1,024 characters at most, no spaces or control characters |
| Accent | `#rrggbb` |
| Facts | Up to **8**, each a name (40 characters) and a value (200). A fact with no value is left off |
| Buttons | Up to **3**, each a label (40 characters) and an `https://` link, an id the app acts on (letters, digits and `_ . : -`, 64 at most), or both |
| Data | A JSON object of **2,048 bytes** at most, written compactly, read back exactly as sent |
| A message | Up to **4** cards; with cards the words may be empty |

A card needs at least a title, words, a fact or a link to count. Text is trimmed and cut where too long, as a message's is.

> **Key idea.** Nothing on a card can start a program on the reader's device by itself. Links are `https://` only and handed to the system; there are no custom URL schemes, no scripts and no markup. An app's own data rides along sealed, but the reader's app never interprets it.

##### Strict on the way out, forgiving on the way in

Every library and the app read a card by the same rules, and the test vectors pin them. Writers are held to a stricter standard than readers:

- **Sending**, a library refuses anything a reader would silently drop (a link that is not `https://`, a colour that is not `#rrggbb`, a button with neither link nor id, data too large, a bad kind) with a reason, so the developer hears of it rather than readers quietly seeing less. A message too big for one packet is refused too.
- **Reading**, a device keeps what is valid and leaves off the rest: the first 8 facts with values, the first 3 buttons with a label and a link or id, the first 4 cards that read as cards.

There is also a check-only call, for a server that builds cards from what a person typed.

##### Readers that don't know cards

A message with cards carries its words in a separate field, and puts in its ordinary text field one line per card (its title or kind, and its link) followed by the words. An older build of the app, which knows nothing of cards, shows those lines.

```
  message
    id, time, writer's name           as any message
    text      "Long BTC-PERP · https://trade.example/t/42
               New position"          what an older reader shows
    words     "New position"          what a newer reader shows
    cards     [ card, ... ]           up to 4
```

> **Why it's built this way.** Putting cards beside, not instead of, a readable fallback means a space never splits into readers who can and cannot follow it. The cost is a few duplicated bytes per message.

##### Opening the thing in your app

How a click is handled depends on where the card is drawn.

| Where | A click on the card | A click on a button |
|---|---|---|
| Web component, nothing intercepting | Opens the card's link in a new tab | Opens the button's link, if it has one |
| Web component, page calls `preventDefault()` on `uplink-embed` | Nothing opens; the page acts, from the card's kind and data | The same, with the button (and its id) in the event |
| The Uplink app | Hands the link to the system | Hands the button's link to the system. A button with only an id is not drawn |

On the web, a page embedding the chat inside its own app cancels the event and opens the trade in place:

```
chat.addEventListener('uplink-embed', (e) => {
  const { embed, action } = e.detail;      // action: the button, or null
  if (embed.kind === 'trade') {
    e.preventDefault();                    // keep the link shut
    openTrade(embed.data.trade, action?.id);
  }
});
```

A page can also draw cards its own way: a render hook is called for each card and returns something to show in its place, or nothing to leave the card to the chat.

In the Uplink app, the card is drawn under the message's words in a circle's channel, in a space's bubbles and in a chat drawn in an era's look, with the accent down its leading edge and the link's host above the title. A press hands the `https://` link to the operating system, which opens whichever app claims it: a universal link on iPhone and Mac, an App Link on Android. So the way to make a card open your app from inside Uplink is to give it a link your app claims; where your app is not installed, the same link opens your site.

> **Tip.** Use both kinds of button. An id is for your own page, where the web component hands it to you; a link is what works everywhere else, including the Uplink app. A button with both does the right thing in each place.

> **Note.** In the app, a message carries cards only alongside plain words: never with files, a sticker or a poll. The app's reading of cards is held to the SDK's own test vectors, copied into the app's tests.

##### Sending one from the command line

The command line takes a card as JSON with the long field names, up to four times, and writes cards back the same way when it tails a chat:

```
uplink send "New position" \
  --embed '{"kind":"trade","title":"Long BTC-PERP","data":{"trade":42}}'
```

#### The dashboard

The dashboard is a static web page for looking after a space from a browser, hosted at satellite.im/sdk/admin and also buildable to serve from anywhere.[^1]

##### What it does

1. **Make a space.** It generates a new owner key and a space that key owns, and shows both: the link for your pages and the key to keep.
2. **Open a space** with its link and the owner's key or an admin's. Another key opens it too, but can only read and write, and the dashboard says so.
3. **Put it on your site**: the two lines for a page, with the layout and theme chosen.
4. **Who can write**, one of three choices, each a signed roster change:

| Choice | Roster change |
|---|---|
| Everyone | Newcomers are Members |
| Leaders post, everyone comments | A Commenter role (invite, comment) becomes the newcomer role |
| Only people given a role | A Viewer role (invite only) becomes the newcomer role; newcomers read along |

5. **People**: who is here, who holds a role and who wrote lately, with role, remove, ban and (for spaces with calls) mute. Someone absent can be given a role or banned by id. The banned have a list of their own, to unban.
6. **Messages**: write as the team under a chosen name, and delete any of the newest for everyone.

##### Where the key goes

The page has no server. The key is held in the tab's memory while it is open, signs in to the relay and signs rosters in the browser, and is sent nowhere. A key is open in one dashboard at a time: open it in a second tab and the first lets go and says why, because the second connection replaces the first on the hub.[^2]

> **Careful.** Copy the owner's key somewhere safe, such as a password manager, before leaving the page that made it. Whoever holds it owns the space, and nobody can give it back.

#### In short

- The web component is the TypeScript library with a face: each visitor's browser holds its own key, seals and opens every message, and checks the roster.
- Its attributes are `space`, `name`, `hub`, `mode` (chat, feed, live), `theme` and `header`; its events are `uplink-ready`, `uplink-message`, `uplink-error` and `uplink-embed`.
- A card is up to 8 facts, 3 buttons, an `https://` link and 2,048 bytes of the app's data; a message holds up to 4, with a text fallback for older readers.
- On a page, cancel `uplink-embed` to open the thing in place; in the Uplink app, a card opens through a link your app claims.
- The dashboard is a serverless page that makes and runs a space with the owner's or an admin's key, held only in the tab.

[^1]: The dashboard is two static files. The SDK's docs have a page for it ("The dashboard"), though at the time of writing that page lists two of the three choices for who can write; the dashboard itself also offers "Leaders post, everyone comments".
[^2]: The dashboard signs in under its own device name, so it replaces another dashboard tab with the same key, not a bot running elsewhere under that key.

### 20. Worked examples, how it is tested, and what's next

The previous chapters described the pieces. This one puts them together: a bot that posts, a community embedded in another app with cards that open that app, and a keeper that keeps a space healthy. It then covers how four independent libraries are kept in agreement with each other and with the app, and closes with an honest line between what has shipped and what is still planned.

#### The shape of a real deployment

```
    owner's key (offline)
          |  signs, once: "bot is an admin", "leaders are members",
          |                "newcomers comment"
          v
  +----------------+     sealed packets     +-------------------------+
  | your server    | <--------------------> |  relay's hub            |
  |  bot key       |                        |   feed space's room     |
  |  posts cards   |                        |   lobby space's room    |
  |  keeper        |                        +-----^-------------^-----+
  +----------------+                              |             |
                                                  |             |
                         +------------------------+--+   +------+--------+
                         | your app / site           |   | Uplink app    |
                         |  <uplink-chat mode=feed>  |   | (same link,   |
                         |  each visitor's own key   |   |  same spaces) |
                         +---------------------------+   +---------------+
```

> **Architecture.** Your server never sits between your users and their messages. It is one participant among many, with a key whose powers the owner granted, and it can be replaced or revoked by a single signed roster. Users' browsers talk to the relay directly.

#### Example 1: a bot that posts

The simplest useful program: a key, a space, a connection, and messages.

##### With no code at all

The command line makes the space and its owner key, then sends, tails and moderates from a shell.

```
uplink new "Acme Lobby"         # prints UPLINK_KEY and UPLINK_SPACE: keep both
uplink send "Welcome!"
uplink tail                     # the chat as JSON lines, held then live
uplink role <id> moderator      # also ban, unban, remove, mute, delete
```

Because `tail` prints one JSON object per line, anything that reads lines can follow a space: a log shipper, a search index, a script that watches for a product's name.

##### In a program

A bot is the same steps in a library. In outline:

1. Load the bot's key from a secret, and the space from its link.
2. Connect to the hub under a device name of its own.
3. Open the space's chat under the name it writes as. The library joins, greets, and asks for history.
4. Listen for events (messages, hellos, roster changes, a close) and act.

```
const keys  = Keys.fromHex(process.env.UPLINK_KEY);
const space = Space.fromLink(process.env.UPLINK_SPACE);
const hub   = await Hub.connect('wss://satellite.im/hub', keys, 'lobby-bot');
const chat  = await SpaceChat.open(hub, space, 'Acme');
chat.on(async (e) => {
  if (e.type === 'message' && e.message.text === '!rules')
    await chat.send('Be kind. No spam.', { replyTo: e.message.id });
});
```

The same program reads almost line for line in Rust, Go and Dart.[^1]

> **Tip.** Everyone present says hello to each newcomer, and a newcomer says hello again each time it rejoins. If a bot greets people, it should remember whom it has greeted, or it will welcome the same person every time they reload the page.

> **Careful.** Go listeners run on the connection's own goroutine, so a Go bot should send from a goroutine of its own rather than block the listener.

#### Example 2: a community inside your app, with cards

Take a trading desk as the example, though the pattern is general: a shop with order updates, a game with match results, a marketplace with listings. The desk wants paid channels where its analysts post trades and members discuss each one underneath, inside its own app, with each trade one tap away from the trade screen.

##### Set it up once

1. **Make the owner key and the spaces** on a trusted machine: a feed space for posts, and a lobby space where everyone talks.
2. **Shape the feed's roster** with the owner's key: a Commenter role (invite, comment) as the newcomer role; the analysts as Members. The dashboard does this with "Leaders post, everyone comments".
3. **Make the desk's server key an admin** with the owner's key, then put the owner's key away.
4. **Run a keeper** for each space on the server, so newcomers always find the roster and the history.

##### Post each trade as a card

When an analyst opens a position, the server posts it with a card:

```
await chat.send('New position', { embeds: [{
  kind: 'trade',
  title: 'Long BTC-PERP',
  link: 'https://trade.example.com/t/42',       // a link the app claims
  color: '#22aa66',
  fields:  [{ name: 'Entry', value: '64,200' }, { name: 'Stop', value: '63,100' }],
  actions: [{ label: 'Open trade', id: 'open',
              link: 'https://trade.example.com/t/42/open' }],
  data: { trade: 42 },                          // for the app's own screens
}]});
```

An analyst can post from the desk's own interface too, if the desk gives each analyst a key of their own and a Member role; posting "on behalf of" an analyst from the server key works as well, under the analyst's display name, but every reader will see the server's id as the writer.

##### Open it in place

Inside the desk's web app, the feed is the web component in `feed` mode, and the page cancels `uplink-embed` for cards of kind `trade`, opening its own trade screen from the card's data and the button's id. Members using the Uplink app see the same cards; a tap there hands the `https://` link to the system, which opens the desk's mobile app where it is installed (it claims the link as a universal link or App Link) and its website where it is not.

```
  card tapped
     |
     +-- inside the desk's web app ---> uplink-embed, preventDefault
     |                                   -> trade screen, from kind + data
     |
     +-- in the Uplink app ------------> system opens the https link
                                         -> desk's mobile app if installed
                                         -> desk's site otherwise
```

> **Key idea.** Kind and data are for your screens; the link is for everywhere else. Design cards so the link alone is a good experience, and the data makes it better where your code is in control.

> **Not yet.** Until the Uplink app learns the `comment` permission, members commenting from the app cannot write in a feed, and their comments are dropped by the app. Commenting works between the web component and the SDK libraries today.

##### What the trading desk does not get

It is worth being plain about the limits. Everyone with a space's link can read it, so a paid channel's privacy rests on keeping its link to paying members; once shared, it cannot be withdrawn, only replaced with a new space. Uplink also has paid circles enforced on chain, which Part Six covers; the SDK does not reach circles yet.

#### Example 3: keeping a space

A space with no one in it is still readable from the relay's kept packets, but its roster can scroll out of them and history requests go unanswered. A keeper is a long-running participant that:

1. connects, opens the space, waits for the history to settle, and announces the roster;
2. answers newcomers' history requests, as any member present does;
3. says the same signed roster again after every 150 messages, edits or deletions, or every six hours;
4. reconnects when the connection drops, waiting 1 second, then doubling up to 60.

```
UPLINK_KEY=... UPLINK_SPACE=... uplink keep
```

The SDK's guide to a global chat includes a service unit for running it under the system's service manager.[^2]

> **Tip.** Any member's key can run a keeper, since re-announcing the same signed roster needs no standing. Only the owner or an admin can change the roster, though, so a keeper that also moderates runs under the bot's admin key.

#### How the libraries are kept honest

Four libraries written natively in four languages will drift unless something stops them. The SDK uses three layers of checks.

##### 1. Test vectors

A single file of fixed inputs and exact outputs, written by the Rust core from constant seeds so it comes out the same every time. Every library has a test that reads it and must reproduce it byte for byte.

| Vector | What it pins |
|---|---|
| Keys and ids | Two fixed secrets, their public keys and ids |
| Conversation key | The ECDH and HKDF-SHA256 key two installs share |
| Derived key | One HMAC-SHA256 derivation under a label |
| Signature | A deterministic ECDSA signature over fixed bytes |
| Sign-in | The v1 and v2 messages a hub sign-in signs |
| Space | A fixed space's link, rooms, tokens, key and read-only room |
| Seal | A fixed message sealed under a fixed nonce, including non-ASCII text |
| Roster | A signed roster with a ban and an admin grant |
| Comment | A feed's roster, what each kind of member may write, and which of six messages every library must accept or drop |
| Embeds | Cards as written and as every reader must read them, including what must be cut or left off |

> **Why it's built this way.** Vectors make a protocol a document, not an implementation. A fifth library, or a re-implementation inside another product, has a precise target to hit.

##### 2. Live tests against a real relay

With a relay running locally, each library's live tests run end to end: two installs talk in a space, a latecomer catches up on history, a ban holds, and the TypeScript, Go and Dart libraries each hear messages written by the Rust core. The web component's browser test drives a real Chrome: the dashboard makes a space, two visitors talk, reply, edit and delete while the owner sets who writes, bans and posts; a card's clicks reach the page; and in a feed a leader posts while a newcomer may only comment.

##### 3. The app and the docs

The vectors were checked against the Uplink app's own code when they were made, signatures included, and the app's reading of cards is held to the SDK's card vectors in the app's own tests.[^3] Every example in the developer docs is a piece of a file that is compiled against the libraries before the docs are published, so what a developer copies builds.

#### Shipped and planned

| Area | State |
|---|---|
| Core protocol in Rust: identity, hub sign-in, rooms, a space's seed to room, token and key, its chat and roles | Shipped |
| Test vectors shared by every language, checked against the app's own | Shipped |
| Headless libraries for Rust, TypeScript, Go and Dart, each held to the vectors and to the Rust core on a live relay | Shipped |
| Global chat: a space owned by a platform's key, with signed roles for moderators, plus the command line's keeper | Shipped |
| Web component and dashboard, hosted at satellite.im/sdk | Shipped |
| Cards in messages, in every library, the web component and the app | Shipped |
| Leader's feed (`comment` permission, `feed` mode) | Shipped in the SDK and web component; not yet understood by the app |
| API documentation with examples in each language | Shipped, growing with each feature |
| A circle's spaces as one object, opened from its invite | Planned |
| UI kits for Flutter, React Native, iOS and Android that match the app | Planned |
| Calls, files and direct messages | Planned |
| Releases on npm, crates.io and pub.dev, and a tagged Go module | Planned; today each library is added from the repository |
| All of the app's major features through the APIs | Planned |

> **Not yet.** The repository describes itself as early work built in the open. Version numbers are 0.1.0, and public names may still change; the docs' build checks every example against the libraries precisely so that such changes are caught.

#### In short

- A deployment is the owner's key kept offline, a server key made admin that posts and keeps, and users' own keys in their browsers or the app, all talking to the relay directly.
- A bot is four steps: load a key, connect, open the space, react to events. The command line does it with no code.
- To embed a community with cards, post cards with both a link your app claims and data for your own screens, and cancel `uplink-embed` where your page is in control.
- Libraries stay in agreement through shared test vectors, live tests on a real relay (including a browser test), and docs whose examples are compiled.
- Spaces, chat, roles, cards and the web pieces have shipped; circles, UI kits, calls, files, direct messages and published packages are still to come.

[^1]: The SDK's docs show each example in all four languages, with a picker; the guide "A global chat for your platform" walks through this bot in full.
[^2]: The same guide covers why a keeper matters in a busy space.
[^3]: The SDK's vectors note names a test in the app that checks the whole vectors file; at the time of writing, the app's tests include the card vectors but that whole-file test was not found in the app's repository.

## Part Six: On Monad

Uplink's messages never touch a blockchain. They are sealed on one device, carried by relays, and opened on another, as the earlier parts describe. But a few things are better kept somewhere nobody, Uplink included, can quietly rewrite: who holds a username, how much Stardust someone has, and who has paid to read a circle. For those, Uplink uses Monad, a fast chain that runs the same contract language as Ethereum.

This part covers that layer. The first chapter explains why there is a chain at all and why it is Monad, how the app reads it without trusting what it is told, and the wallet built into every account. The next three chapters cover the three contracts in turn: usernames as public records, Stardust as a token, and paid circles.

> **Not yet.** Everything in this part runs on Monad's **testnet**. The tokens there are worth nothing. Nothing goes to Monad's main network until the contracts have been audited by an outside firm.

### 21. Why a chain, and the wallet in every account

Most of Uplink is built so that no server has to be trusted with anything that matters. A relay carries sealed packets it cannot open. Keys live on devices. But some facts are not secrets, and the problem with them is the opposite one: everybody needs to agree on them, and nobody should be able to change them quietly. Who holds `@matt`? How much Stardust does this person have? Has this member paid for this circle? Until December 2026 the relay alone answered all three. This chapter explains what changed, why Monad was chosen, and the two pieces every later chapter relies on: the way the app reads the chain, and the wallet that is built into every Uplink account.

#### The shape of it

```
   ┌────────────── a device ──────────────┐
   │ the app                               │
   │  identity key (P-256)  ─ signs names  │
   │  built-in wallet (secp256k1)          │
   │    ─ signs Stardust spends, receipts, │
   │      its own transactions             │
   └───────┬───────────────────────┬───────┘
           │ signed asks           │ chain reads (JSON-RPC)
           ▼                       ▼
   ┌──────────── relay ────────────────────┐        ┌──────── Monad ────────┐
   │ the rules (who may claim, how much)   │        │ UplinkNames           │
   │ payer key ─ submits and pays gas ─────┼───────▶│ Stardust token + bridge│
   │ signer key ─ signs mint vouchers      │        │ CirclePass            │
   │ guardian key ─ can only pause         │        └───────────▲───────────┘
   │ chain pass ─ forwards reads ──────────┼────────────────────┘
   │ watcher ─ compares events with its own│
   └───────────────────────────────────────┘
```

Three kinds of party take part:

| Party | What it does on the chain |
|---|---|
| **The app** | Signs exactly what the person agreed to, and reads the chain to check what the relay says |
| **The relay** | Applies Uplink's rules, then submits the signed result and pays its gas from a key of its own; watches every event the contracts emit |
| **The contracts** | Hold the records, and refuse any change that lacks the right signature |

> **Key idea.** The relay still decides *whether* something may happen, as it always has. The chain decides *that it did*, and makes sure the relay could not have done it alone: almost every change needs a signature from the person's own key, which the relay never holds.

#### What goes on the chain, and what never does

| On the chain | Never on the chain |
|---|---|
| A username's hash and the identity key that holds it | The username's letters |
| Stardust balances, mints, spends and sends between wallets | Who a wallet belongs to in Uplink (the link is kept by the relay) |
| A paid circle's terms, under a random tag | Which circle a tag is, or what is said in it |
| That a member hash has paid, and until when | The member's Uplink id (only a hash of it with the tag) |
| | Messages, files, calls, contacts, phone numbers, IP addresses |

Messages are not on the chain in any form, sealed or not. The chain holds a few small public records; everything that is private stays where Parts Two and Three put it.

#### Why a chain at all

Each of the three uses has the same weakness when the relay alone keeps the record.

- **Usernames.** A relay that lied, or was broken into, could hand out its own key for `@matt`, and nobody would notice unless they compared safety numbers. On the chain, a name's record changes only with a signature from the holder's own identity key, and anyone can read it.
- **Stardust.** As app points kept on one server, Stardust was whatever that server said it was. As a token, a balance is held in a wallet whose key is on the person's own devices, and every mint and spend is public.
- **Paid circles.** Payment goes from a member's wallet to the circle owner's wallet in one transaction, with no Uplink account in the middle holding anyone's money.

> **Why it's built this way.** The relay could have signed records of its own and published them. But a record signed by the relay is only as good as the relay's key. A record that the contract refuses to change without the person's signature is good even if the relay's keys are stolen.

#### Why Monad

Monad is a blockchain that runs the Ethereum Virtual Machine, so ordinary Solidity contracts and ordinary Ethereum signatures work on it unchanged. The comparison made before the first contract was written looked at three chains[^1]:

| | Monad | Solana | Base |
|---|---|---|---|
| Moving a token | about $0.0001 | about $0.0003, plus a priority fee | about $0.001 to $0.02 |
| A new holder | nothing extra | about $0.09 of rent per token account | nothing extra |
| 10,000 people paid once | about $2 | about $900 in rent | about $20 to $300 |
| Finality | about 1 second | about 13 seconds | about 10 seconds on the sequencer |
| Contract language | Solidity (EVM) | Rust programs, a second signing scheme | Solidity (EVM) |

The deciding points:

- **Cost per person.** Many people holding small amounts is exactly the case where Solana's per-account rent dominates. Monad was about 400 times cheaper per person.
- **Speed.** A block lands in well under a second, and the app treats a transaction three blocks deep as final, which is about a second.
- **The least new work.** The relay could already recover Ethereum-style signatures, and the wallet plugin already spoke to Monad.
- **P-256 built in.** Monad checks P-256 signatures natively (the P256VERIFY precompile, EIP-7951 / RIP-7212), at about 7,000 gas a check. Uplink identities already sign with P-256, so the username contract can check a person's own identity key with no new key and no wallet.
- **A hedge.** The contracts are plain ERC-20 and EIP-712. They deploy unchanged on Base should Monad falter.

> **Careful.** Monad charges for the **gas limit** a transaction sets, not the gas it ends up using. Every transaction the app or the relay makes therefore sets its limit close to what it needs: exactly 21,000 for sending MON to an address with no code, and a tenth above the estimate for a contract call.

##### Fees are paid for people

For most actions the person never needs MON, Monad's coin, to pay gas:

| Action | Who pays the gas |
|---|---|
| A username put on the chain, released or moved | The relay's payer key |
| Stardust minted for something earned | The relay's payer key |
| Stardust spent in the shop or on VPN data, or sent to a friend | The relay's payer key |
| Buying into a paid circle, or putting Stardust aside for posts | The member's own wallet |
| Sending MON or tokens from the built-in wallet | The person's own wallet |

The relay pays from one key, kept apart from every other key it holds. On the testnet that MON comes from a faucet and costs nothing.

#### Reading the chain without trusting the answer

The app needs to read the chain often: a name's holder, a balance, whether a payment went through, whether a member's time has run out. How it does so decides who learns what.

##### Through the relay

A public chain server sees the network address of whoever asks, beside what they asked about. Asking it straight from a phone ties a person's IP address to their wallet or to the username they looked up. So by default every chain read goes through the relay in use, which passes it on with nothing of the device's.

```
 app ── one JSON-RPC request ──▶ relay's chain pass ──▶ a public Monad server
     ◀──────── the answer ───────                    ◀──
```

The pass is deliberately narrow[^2]:

- It forwards only to a fixed list of public chain servers, over HTTPS.
- It forwards only the methods the app uses: reading a block, a balance, a contract's code, a transaction, a receipt, a call trace, a read-only contract call; and, for the built-in wallet, a nonce, fee and gas estimate, and a transaction already signed on the device.
- It refuses anything that would sign on someone's behalf, and it does not offer log searches.
- A request is at most 64 KB and an answer at most 512 KB, with at most 120 requests a minute and 32 at once.

##### What an answer is worth

The app runs no node of its own and checks no proofs. It believes the answer it is given. That has a consequence the design says plainly: a relay that forged a username's record could forge the chain's answer about it too, since both come through the same relay.

So the place where it matters most has a second path. When a username lookup finds that the relay and the chain disagree, the app reads the chain again **straight from Monad's own public server**, from the device itself, and takes that answer[^3]. The person also has a "Check on Monad" control that does the same. That direct read reveals the device's address and the name's hash to Monad's server, which is why it is used only then.

> **Tip.** Anything the app shows as confirmed on the chain also offers its page on the block explorer (Monadscan). A reader who doubts the app, or the relay it read through, can look again from any browser.

#### The built-in wallet

Every Uplink account has a wallet built in. Nobody has to install a wallet app, write down a second phrase, or approve a prompt from another program to use Stardust, paid circles or the VPN.

##### Where its key comes from

An Uplink account is made from twelve recovery words (BIP-39). The words make a 64-byte seed (PBKDF2-HMAC-SHA512, 2,048 rounds), and from the seed, BIP-32 derives keys on Ethereum's curve, secp256k1.

```
  12 recovery words
        │  BIP-39 (PBKDF2-HMAC-SHA512, 2,048 rounds)
        ▼
     64-byte seed
        │  BIP-32
        ├── m/44'/60'/0'/0/0 ─▶ the account's own key  (its address is the account's id)
        └── m/44'/60'/0'/0/1 ─▶ the built-in wallet
```

The wallet is the account key's sibling, one index along. That has three effects:

- **The same wallet on every device** signed in to the account, and in any ordinary wallet app the words are typed into, where it appears as the second account.
- **No cross-use.** A signature by the account key can never stand for the wallet's, or the other way round.
- **Nothing extra to back up.** The recovery words already cover it.

The key is written nowhere. It is derived from the words the device already keeps when the wallet loads, held in memory while the app runs, and zeroed when the person signs out. A browser keeps no recovery words, so the web app has no built-in wallet.

> **Architecture.** There are two separate keys in an account, on two curves, for two jobs. The **identity key** (P-256) is who you are on Uplink's network: it seals and signs messages, and it signs your username's record on the chain. The **wallet key** (secp256k1) holds Stardust and signs transactions. Neither can do the other's job.

##### What it signs

The wallet signs four kinds of thing, and nothing else:

| What | Form | When |
|---|---|---|
| A line of words | EIP-191 "personal sign" | Linking the wallet to the account for Stardust (once, automatically), and the VPN's first connection |
| A Stardust spend or send | An EIP-712 digest, signed as it is | Buying in the shop or VPN data, sending to a friend; only after the app has checked the request itself |
| A paid circle's post receipt | An EIP-712 digest the app hashed itself | Each post in a circle that bills by the post |
| A transaction | EIP-1559 (type 2), signed on the device | Sending MON or Stardust, and paid-circle payments; only after an approval sheet |

Every signature is deterministic (RFC 6979), uses the low form of *s*, and carries a recovery byte of 27 or 28, the same shape a wallet app returns.

> **Careful.** The wallet never signs a digest handed to it from outside. Every typed message it signs is one the app rebuilt and checked first: from this device's own wallet, for the contract and chain the app already knows, for exactly the amount the person was shown, and not past its deadline. A relay that asked for something else gets a refusal and nothing is signed.

##### Sending from it

A transfer from the built-in wallet is worked out on the device: the next nonce, the base fee and tip, the gas, and whether the wallet holds enough MON for the amount and the highest fee it could cost. The maximum fee is set at twice the base fee plus the tip. An approval sheet then says to whom, how much, and the fee. Only once the person approves it is the transaction signed and handed to the relay's chain pass to send.

##### Monad only

The built-in wallet holds MON and Stardust on Monad and nothing else. Today that is Monad's testnet (chain 10143).

There is also a separate **Wallet plugin** that connects a wallet the person already has, such as MetaMask, Rainbow or Trust Wallet, over WalletConnect, and sends MON or USDC on Monad's main network (chain 143) to a friend from a chat. Uplink holds no keys for it: each transfer is approved in the person's own wallet app. A payment card in the chat says coins were sent only once the chain shows that exact transfer three blocks deep[^4]. The plugin once also sent on Ethereum, Base and Solana; those were taken out on 10 December 2026 so that the app speaks of one network only.

> **Not yet.** The Wallet plugin is unreleased, and has been tested only against stand-ins written from the WalletConnect specification, not against WalletConnect's real relay and a real wallet.

#### Where things stand

##### Testnet only

Every contract in this part is on Monad's testnet. The MON there comes from a faucet and the tokens are worth nothing. The planned route to the main network is an external audit of the contracts, a legal review, and then mainnet with low caps, withdrawals first, on Android and computers first[^5]. The contracts' owner on the testnet is a single deploying key; on mainnet it is meant to be a multisig (a Safe) or a hardware wallet.

##### Tested, reviewed, verified

- The contracts are written in Solidity 0.8.24 on OpenZeppelin 5.1 and tested with Foundry.
- The app, the relay and the contracts' own tests are held to **shared test vectors**: the same inputs must produce the same hashes and the same signatures in all three, so a disagreement between them fails a test rather than a transaction.
- Each contract was reviewed adversarially in-house before it was deployed, and redeployed where the review found something. None has had an outside audit.
- The contracts are verified on Sourcify, the open contract-verification service, so anyone can check that the code at an address is the code in the public repository. The deployment record notes an exact match for the username contract, both paid-circle contracts and the first Stardust token and bridge[^6].

##### The iPhone

The iPhone app keeps Stardust as app points. Spending and sending Stardust, moving it in or out as a token, and paying for circles are all left out there, because of the App Store's rules on in-app currency and crypto. The App Store build goes further and leaves out Stardust, the shop and the wallet entirely. Someone who paid for a circle on another device still reads it on an iPhone.

#### In short

- Messages never touch the chain. Monad keeps three kinds of public record: usernames, Stardust, and paid circles' access.
- The relay keeps deciding what is allowed and pays the gas, but the contracts refuse changes without the person's own signature.
- Monad was chosen for cost per holder, sub-second finality, EVM compatibility and native P-256 checks.
- The app reads the chain through the relay to hide its address, and goes straight to Monad when a username's record disagrees.
- Every account has a built-in wallet derived from its recovery words at m/44'/60'/0'/0/1, which signs only what the app has checked.
- It is all testnet, unaudited, and kept off the iPhone for now.

[^1]: Prices as of 7–8 December 2026, from the Stardust token design note: MON about $0.0104, SOL about $60, ETH about $1,450. Solana's figure is a token account's rent after the first steps of SIMD-0437.
[^2]: The pass lives in the relay, which is public at github.com/UplinkMessenger. A relay operator can turn it off or replace the list of servers it forwards to.
[^3]: This is Matt's choice of 10 December 2026: where the relay and the chain disagree about a username, the chain wins.
[^4]: Where a payment was made through a smart account (MetaMask sends this way on Monad), the coins move inside a call rather than in the transaction itself, so the app asks the chain's call tracer to find them.
[^5]: The rollout is in the design note on Stardust as a token, which proposes a mainnet daily cap of 100,000 Stardust to start.
[^6]: The contracts' licence changed to MIT on 10 December 2026, after they were deployed. Building them from today's source gives a partial match on Sourcify (the same code, with a different metadata hash at the end); Sourcify keeps the exact sources they were deployed from.

### 22. Usernames as public records

A username is how people find each other on Uplink: type `@maya`, and the app learns which identity key to seal messages for. Until December 2026 one directory on Uplink's main server answered that question, and nobody could check its answer. This chapter covers **UplinkNames**, the contract on Monad that keeps the same record where anyone can read it and nobody can change it without the holder's own key.

The contract is deployed on Monad's testnet at `0x012a2b1770c26b3134190013f3326D9935745407`.

#### The shape of it

```
            ┌──────────── relay's name directory ────────────┐
            │ name hash → identity, its rules, the 7-day wait │
            └───────┬─────────────────────────────▲──────────┘
     "name-chain"   │ submits, pays gas           │  whois
     signed claim   │ (payer key = registrar)     │
            ┌───────┴──────┐                ┌─────┴─────────────────┐
            │ the holder's │                │ someone looking it up │
            │ device       │                │ compares the two ─────┼──▶ Monad, direct,
            └──────────────┘                └─────┬─────────────────┘    if they disagree
                    │                             │ chain read
                    ▼                             ▼
            ┌────────────────── UplinkNames ─────────────────┐
            │ name hash → identity key, id, since            │
            │ checks every change with P-256 (P256VERIFY)    │
            └────────────────────────────────────────────────┘
```

> **Key idea.** No record changes without a signature from that identity's own key. The relay keeps its rules and pays the gas; the contract checks the person's signature itself. A relay that lies about `@maya` can now be caught, and a relay whose keys are stolen still cannot take her name.

#### Before the chain

The relay's directory keeps each username as a hash: SHA-256 of the words "ghost-name v1|" followed by the name. Against each hash it keeps the holder's hub id and P-256 identity key. Anyone connected can claim a free name, give it up, or ask who holds a name, at most 120 lookups an hour. When someone moves to new keys after a compromise, the name follows them[^1].

The weakness is simple. The relay alone said who `@matt` is. A relay that lied, or was broken into, could hand out its own key for `@matt`, and the person typing the name would seal their messages to it. Safety numbers catch that, but only for people who compare them.

#### What the contract keeps

For each name hash, one record:

| Field | What it is |
|---|---|
| The key | The holder's P-256 identity key, compressed (33 bytes: a prefix byte and the x coordinate) |
| The id | The holder's hub id: the first 16 bytes of the SHA-256 of that compressed key |
| Since | When the holder got it, in Unix seconds: the block's time for a claim, or the move statement's own time for a move |

Beside the records it keeps a reverse map from identity to name hash (one identity holds one name, as on the relay), a nonce for each identity, a list of identities that have moved to new keys, and any notice the owner has given of taking a name back.

The name's letters are never on the chain. Neither is anything else about the person.

##### Why P-256

Uplink identities sign with P-256 already. Monad checks P-256 signatures natively with the P256VERIFY precompile at address 0x100, at about 7,000 gas a check, so the contract can verify a person's own identity key directly[^2]. No new key and no wallet are involved, and nothing about the name record touches Stardust.

#### Changing a record

There are three ways a record changes, each with its own rule about who signs and who may send it.

| Change | Signed by | Sent by |
|---|---|---|
| **Claim** a free name | The claiming identity key | Only the registrar (the relay's payer key) |
| **Release** a name | The holder's identity key | Anyone |
| **Move** a name to new keys | The old key, and countersigned by the new key | Only the registrar |

And one exception: the contract's **owner** can take a name back, but only seven days after announcing it on the chain, for impersonation or a name that should never have been given.

##### What a claim or release signs

```
  "ghost-name-chain v1\n"
  chain id ............ 32 bytes
  contract address .... 20 bytes
  operation ........... 1 byte   (1 claim, 2 release)
  name hash ........... 32 bytes
  identity key ........ 33 bytes (compressed)
  nonce ............... 8 bytes
  deadline ............ 8 bytes  (Unix seconds)
```

The key signs the SHA-256 of these bytes. Each part has a job:

- **The chain id and the contract's address** stop a signature being replayed on another chain or another contract.
- **The nonce** belongs to the identity and goes up with every claim or release, so a signature works once.
- **The deadline** is set an hour ahead by the app, so a signature that sat unused goes stale.

The contract accepts either form of the signature's *s* value, because the app's P-256 signatures are not normalised to the low form.

##### Why only the registrar may claim

If anyone could submit a claim, people could claim names on the chain straight away, around the relay's rules: reserved names, rate limits, the seven-day wait. The chain and the relay would disagree from the first day. So a claim or a move goes through only when the relay's payer key sends it, and its sending one is the relay's word that its own rules held.

A release is different. It needs nothing but the holder's signature, so anyone may send it, and the relay cannot keep hold of a name its holder gave up.

> **Why it's built this way.** Consider a stolen payer key. The thief can claim **free** names for keys they invent, which is squatting, and costs them only Uplink's gas. They cannot take, move or release anyone's name, because every one of those needs the holder's key. The guardian key can pause the contract while the payer key is replaced.

##### Moves and retired keys

A move uses the same signed statement the app already makes when someone starts over with new keys: the old identity, its key, the new identity, its key, the time and an optional device id, signed by the old key and countersigned by the new one[^3]. The contract checks both signatures, checks that each key makes its stated id, and refuses a statement dated more than ten minutes ahead of the chain's clock.

The relay submits a move only once the move's 24-hour contest window has closed with no contest. A contested move goes to the chain only after one claimant gives up.

When a move goes through, the old identity is **retired** for good: it can never claim or hold a name again, so an old move statement cannot be played back.

##### Roles

| Role | Can |
|---|---|
| **Owner** | Name the registrar and guardian, unpause, take a name back after a seven-day notice; never give up ownership |
| **Registrar** | Send claims and moves. The first is named at once; any later one waits seven days, announced on the chain |
| **Guardian** | Pause, and nothing else. Paused, nothing is claimed, released or moved |

On the testnet the owner is the same key that owns the Stardust contracts; on mainnet it is meant to be a multisig.

#### A name's way onto the chain

Every username goes on the chain once it has been held for seven days. The delay keeps short-lived, throwaway names off a record where they would sit permanently. Putting a name on the chain is free to the person: the relay pays, within daily limits.

1. **The relay says it is ready.** When the app asks which name it holds, the relay's answer includes the name's chain state: on the chain already, on its way, not old enough yet, or ready, with the identity's current nonce.
2. **The app checks the contract.** It signs only for the contract and chain it already knows, whatever the relay names.
3. **The app signs in the background.** No prompt is shown. The identity key signs the claim bytes, with a deadline an hour ahead, and the app sends the signature to the relay.
4. **The relay checks and sends.** It checks the signature exactly as the contract will, tries the transaction as a read-only call first so it never sends one that would fail, then submits it from the payer key and watches for the receipt.
5. **The app watches.** While the name is on its way, the app asks again every 30 seconds, up to 20 times, because the relay's word that it is done goes only to the identity's newest connection, which may be another of the person's devices.

Settings shows the result as one of four states: waiting (not a week old), being put on Monad, on Monad, or failed (with a way to try again).

> **Note.** Once a name is on the chain, the relay will not let it go, whether by a release or by the person claiming another name, without the holder's signed release. Otherwise the relay would hand out a name the chain still gives to someone else.

#### Looking someone up

When someone adds a friend by username, the app asks the relay as before, then reads the chain's record for the same name hash and compares.

```
  relay says: @maya → id A, key K
  chain says (read through the relay):
     ├─ id A, key K ...................... same       → "On Monad"
     ├─ nobody ........................... not yet    → nothing alarming
     ├─ old id, and the relay shows a
     │  valid move from it to A .......... moving     → expected, on chain soon
     └─ a different key .................. differs    → read again straight
                                                         from Monad, and the
                                                         chain wins
```

The verdicts, and what each does:

| Verdict | Meaning | What the app does |
|---|---|---|
| **Same** | The chain's key is the relay's | Shows the name as on Monad |
| **Not on the chain** | A name less than a week old, or not yet signed | Uses the relay's answer; nothing alarming |
| **Moving** | The relay names new keys and holds a valid move from the chain's key | Uses the new keys; the chain catches up once the move's window closes |
| **Differs** | The chain names another key and there is no valid move | Reads Monad again directly; if it still differs, uses the chain's key and warns that the relay and Monad disagree |
| **Unknown** | The chain could not be read within 6 seconds | Goes on with the relay's word |

The direct read is the important step. A relay that forged its directory could also forge its relay of the chain's answer, so on a disagreement the app bypasses the relay and asks Monad's own public server from the device. That read shows Monad's server the device's address and the name's hash, which is why it happens only on a disagreement or when the person taps "Check on Monad".

If the chain's holder is an identity the app knows has moved to new keys, the chain is not taken at its word, since that identity is no one now. Verdicts are remembered for ten minutes.

> **Key idea.** Where the relay and the chain disagree, the chain wins. That is the point of the record.

#### The "Verified on Monad" pill

A person's profile card shows a **Verified on Monad** pill under their username when the chain says the name is held by that very identity. Pressing it opens the transaction that claimed the name on the block explorer. Settings shows the same for the person's own name, with Monad's logo.

Finding that transaction is harder than it sounds. The usual way would be to search the contract's event logs for the name, but the relay's chain pass offers no log search, and Monad's public servers return logs for at most 100 blocks a request. With blocks arriving more than twice a second, 100 blocks is under a minute of history.

So the app finds the claim from the record alone. The record's "since" is the claim block's timestamp. The app finds the first block with that timestamp, then reads that second's blocks in full.

##### Finding a block by its time

```
  latest block ─────────────────────────────────────────▶ now
       ◀── step back 1× ── 2× ──── 4× ──────── (gallop)
                      until a block is older than "since"
  then between the two:
       guess from the pace ─ halve ─ guess ─ halve ...
                      until two neighbours straddle "since"
```

1. **Gallop back.** From the newest block, step back by a guess based on about two and a half blocks a second, doubling the step each time, until a block is found that is older than the target time.
2. **Close in.** Between that block and the last one that was too new, alternate a guess interpolated from the blocks' pace with a plain halving. The halving guarantees the search ends however uneven the pace is.
3. **Read that second.** From the first block at the target time, read up to 16 blocks with their transactions, stopping when the timestamp changes. Look for a transaction to the contract whose input carries this name hash.
4. **Check the receipt.** The transaction counts only if its receipt succeeded and holds the contract's claim event for this name and this id.

The search reads at most 48 blocks and gives up after 40 seconds. For one real name it took about eleven reads[^4].

The record is read afresh each time a profile is shown, while a found transaction is remembered against the record's holder and time. A name that moves is therefore shown for its new holder only. A name that came by a move has a "since" that is the statement's time, not a block's; its pill opens the contract's page instead, where every name's events are listed.

> **Tip.** The pill asks nothing of a wallet or of Stardust, so it is the one part of this layer that also appears on an iPhone.

#### Privacy

| | |
|---|---|
| **Public before, public now** | A name's holder key, to anyone who knows the name. The relay's lookup already said this. |
| **Newly public** | The list of every identity that holds a name, and when each claimed, moved or released |
| **Newly possible** | Trying a dictionary of likely names against the hashes offline, with no 120-an-hour limit. Short or common names will be found |
| **Never on the chain** | Phone numbers, linked accounts, wallets, the account address, IP addresses |

Because the relay's payer key submits every transaction, no person's wallet is ever tied to their name.

> **Careful.** A hash keeps out casual readers, not a determined one. Anyone with a list of likely usernames can test it against the chain's hashes.

#### What is not done

- **Taking a name back** is done by hand by the owner, announcing it and then revoking it seven days later, together with a release on the relay. The relay does not yet watch for it.
- **No public lookup page.** Names can be read only by hash. A page where anyone types a username and sees its record would make "anyone can look it up" true for people without Uplink.
- **The relay is not corrected from the chain.** Where they differ, the app goes by the chain, but the relay keeps what it has.
- **The gas limits** set for claims, releases and moves were first estimates, to be tightened from testnet measurements.

#### In short

- UplinkNames maps a username's hash to the holder's P-256 identity key, on Monad's testnet at `0x012a2b1770c26b3134190013f3326D9935745407`.
- Every change is signed by the holder's own identity key and checked by Monad's native P-256 precompile; the relay only sends and pays.
- A name goes on the chain after seven days, signed in the background, for free.
- Lookups compare the relay's answer with the chain; on a disagreement the app asks Monad directly, and the chain wins.
- The "Verified on Monad" pill finds its claim transaction from the record's timestamp alone, by galloping and interpolating to the right block.

[^1]: Moving to new keys is Part Two's subject. On the relay, a contested move freezes the name until one claimant releases it.
[^2]: The precompile was checked on the testnet on 10 December 2026: a good signature returns 1, a bad one returns nothing. The contract reaches it through OpenZeppelin's P-256 library, which falls back to Solidity on chains without it.
[^3]: The contract is held to the same move test vectors as the app, so every good statement moves and every bad one is refused for the same reason. Claims and releases are held to a separate vector file made with Python's cryptography library. The contract has 38 Foundry tests.
[^4]: Deployed at block 87036086 on 10 December 2026, using 3,296,482 gas, and verified on Sourcify as an exact match. The design is the note on usernames as on-chain records.

### 23. Stardust

Stardust is Uplink's own points. People are given some when they join, earn more for finding bugs, bringing friends or running a relay, send it to friends as thanks, and spend it on how their profile looks or on extra VPN data. It cannot be bought with money.

Since 9 December 2026 Stardust is also a token on Monad's testnet, and the chain is its only ledger: a person's balance is what their wallet holds. This chapter covers what Stardust is for, how it is earned and spent, how the token and its bridge work, who pays for what, how it moved from app points to the chain, and what is still weak.

> **Not yet.** Stardust as a token exists only on Monad's testnet. It is worth nothing, it cannot be bought or sold anywhere, and Uplink sells none. Nothing goes to Monad's main network before an outside audit.

#### The shape of it

```
                 ┌─────────────────────── the app ───────────────────────┐
                 │ balance · shop · VPN data · send to a friend           │
                 │ built-in wallet: signs one exact Spend or Transfer     │
                 └──────────┬──────────────────────────────▲─────────────┘
           ask, then signed │                              │ balance, coming,
           Spend / Transfer │                              │ locked, held
                 ┌──────────▼──────────────── relay ───────┴─────────────┐
                 │ the rules: what was earned, prices, limits             │
                 │ signer key ── signs mint vouchers                      │
                 │ payer key ─── claims vouchers, submits spends (gas)    │
                 │ watcher ───── every event must be one it made          │
                 │ guardian key ─ pauses everything if not                │
                 └──────────┬────────────────────────────────────────────┘
                            ▼
          ┌─────────── Monad testnet ────────────┐
          │ Stardust token (v2)  ◀── mints ──  Stardust bridge (v2) │
          │ balances · burns · signed sends      voucher checks · mint budget │
          └──────────────────────────────────────┘
```

| Contract | Address on Monad's testnet |
|---|---|
| Stardust token (v2), symbol SDUST | `0xaeeA20c8B730bE209a62D8D82375662ac8A1D7ab` |
| Stardust bridge (v2) | `0x792F43eF83F90c3577ee06D5C96921568E7e948D` |

> **Key idea.** The relay decides what someone has earned and what things cost. The chain holds the result. Nobody's Stardust moves without either a voucher the relay's signer key signed (to mint it) or a signature from the holder's own wallet (to spend or send it).

#### What it is for

Stardust has three uses inside the app:

| Use | What it buys |
|---|---|
| **The shop** | Cosmetics: name effects at 500 each; nameplates, picture decorations and profile-card frames from 2,500 to 5,000, several with levels bought one at a time (the Galaxy nameplate is 5,000, then 1,000, 2,000, 3,000 and 5,000 for its four further levels) |
| **VPN data** | Beyond the free 5 GB a month, packs of 1, 5 or 20 GB at 200 Stardust a GB. Bought data is used after the free data and carries over |
| **Thanks to a friend** | Up to 100 at a time, with a short note, at most 300 a day in at most 10 sends |

Badges are separate: they are given by the Uplink team and never bought.

#### How it is earned

| Way | Amount | The catch |
|---|---|---|
| **Joining** | 1,000 | Locked until the account and its verified phone number are both 30 days old. Shown, with the days left, but not usable |
| **Bug bounties and gifts** | Set by the team, each with a reason | Given through the admin side; not something a person can trigger |
| **Referring a friend** | 50 when the friend enters your code, 200 when they have written to people on 15 different days, 500 when they verify a phone number never seen before | The first two stay locked until the friend's new number is verified. At most 10 friends in 30 days, 50 a year |
| **Running a relay** | A share of a daily pool (below) | Held 30 days before it is final, and taken back if the relay was faking |

> **Why it's built this way.** Every way to earn is shaped so that farming it is pointless. A new account costs nothing to make, so its welcome gift waits for a month-old account and phone. A referral pays out only when the friend verifies a phone number that has never been seen on any account, so a thousand fake sign-ups earn nothing and one number earns once, ever.

##### Relays and uptime rewards, briefly

Anyone can run a relay and link it with Uplink's network (Part Four covers hosting one). A relay that is up at least 90 percent of the day earns 20 Stardust a day, plus 1 for every 10 MB it carries, up to 200 a day. On top of that rule sit the defences added after the review of 8 December 2026[^1]:

- **A fixed daily pool.** All relays' days close together and the pool is shared by weight, no relay getting more than its own weight. Twice as many fake relays make smaller shares, not more Stardust.
- **A signed answer.** The relay proves it is the one claiming by signing a fresh challenge with its own federation key; a static file served from any web server no longer counts.
- **Keepers are people.** Only someone whose username and phone are a month old may claim, and one person's relays count together: at most five, weighted 1, ½, ¼, ⅛ and 1/16.
- **People carried, not bytes.** A day pays only if the relay carried packets for at least three established people, each counting for one relay a day and for at most 100 MB.
- **One machine, one relay.** Relays on the same IPv4 /24 or IPv6 /48 count once, judged by the address the answer actually came from.

The project's own relays are excluded.

#### The token

The Stardust token is an ERC-20 with 18 decimal places, so one Stardust is 10^18 of its smallest unit. The app counts whole Stardust only: an amount that is not a whole number of Stardust is refused, never rounded.

| Property | Rule |
|---|---|
| **Supply** | Capped at 1,000,000,000 outstanding |
| **Minting** | Only by its one minter, the bridge |
| **Spending** | A holder signs an EIP-712 *Spend*; only the spender (the relay's payer key) may submit it. The amount is burned and the event names what it bought |
| **Sending** | A holder signs an EIP-712 *Transfer*; only the spender may submit it |
| **Nonces** | One per holder, shared by spends and sends, used strictly in order. A holder can use up their next nonce themselves to void a signature they regret |
| **Permits and allowances** | No permits. Nothing in Uplink asks a holder to grant an allowance |
| **Roles** | The owner names the first minter and spender at once; any later one waits seven days, announced on the chain, even if the role was taken away in between. Removing a role is immediate |
| **Pause** | The guardian can pause minting, signed spends and signed sends; only the owner unpauses. Holders' own ordinary transfers carry on, because the pause guards the relay's keys, not the holders' |
| **Ownership** | Handed over in two steps, and can never be given up |

##### What a holder signs

Both kinds of signature are EIP-712 typed data under the token's own domain: name "Stardust", version "2", the chain id, and the token's address.

```
  Spend                          Transfer
    from      the holder           from      the holder
    amount    in units             to        the friend's wallet
    what      Keccak-256 of        amount    in units
              the item's id        nonce
    nonce                          deadline
    deadline
```

The *what* of a spend is the Keccak-256 hash of a short id for the item: a shop piece, a VPN purchase, or a send kept for someone who has no wallet yet.

> **Why it's built this way.** No permits and no allowances means there is no signature a phishing page could ask for that moves someone's Stardust in general. Every signature names one amount, one purpose and one deadline, and works once.

#### The bridge and its vouchers

The bridge is the only thing that can mint. It mints against **vouchers** signed by the relay's signer key.

```
  Voucher
    to         the wallet that receives
    amount     in units
    id         32 random bytes, used once
    deadline   Unix seconds
  signed under the domain ("Stardust Bridge", "2", chain id, bridge address)
```

A claim is refused if the bridge is paused, the deadline has passed, the id has been used or cancelled, the amount is zero or above the per-claim limit, or above what the mint budget holds. The signature must be the signer's, and in its low-*s* form so its bytes cannot be altered into a second valid signature. Each voucher id is open, claimed or cancelled, and anyone can ask which.

| Limit | Testnet value |
|---|---|
| Most in one claim | 50,000 Stardust |
| Daily mint cap | 500,000 Stardust |
| Hardest ceiling on that cap, fixed when deployed | 5,000,000 Stardust |

The daily cap is a **budget that refills**, not a calendar day. It refills at the cap's rate and never holds more than one day's worth. A fixed UTC day would let a stolen signer key mint two days' worth in a second either side of midnight; a refilling budget cannot.

> **Key idea.** The two EIP-712 domains carry the chain id and the contract's address. A voucher signed for this bridge on this chain is worthless on any other bridge or chain, and a spend signed for this token is worthless anywhere else.

#### The flows

##### Linking a wallet

An account's Stardust lives in the wallet linked to it. Normally that is the account's built-in wallet (Part Six's first chapter), which links itself with no prompt on any device that has the recovery words: it signs a line of the form "Uplink Stardust: link *address* to *id* at *time*", and the relay records the link. One wallet is linked to an account at a time.

Until a wallet is linked, the relay keeps the account's Stardust and the app shows it as **locked**. The moment a wallet links, what was kept is minted to it, once.

##### Earning

1. Something is earned: a relay's day, a referral milestone, a bounty, an unlocked welcome gift.
2. The relay writes it down first, then signs a voucher for the linked wallet with its signer key.
3. The relay claims the voucher itself, from its payer key, which pays the gas.
4. The app shows it as *coming* until the mint is final, then as part of the balance.

A relay's day waits its 30 days on the relay before any voucher is made, so taking it back never needs anything undone on the chain. If something already minted is later taken back, it is owed, and paid from what is earned next.

##### Spending and sending

```
  app                         relay                          token
   │ 1 "buy this" ───────────▶ │ checks price, limits           │
   │ ◀── 2 the Spend to sign ──│                                │
   │ 3 checks it, signs        │                                │
   │ ──── 4 the signature ───▶ │ ── 5 submits (payer pays) ───▶ │ burns, emits
   │ ◀── 7 yours ──────────────│ ◀── 6 three blocks deep ────── │
```

1. The app asks the relay for the item, or to send an amount to a friend.
2. The relay answers with the exact Spend or Transfer it wants signed.
3. The app checks it before its key is used: the domain is the token's on the chain the app knows, it is from this device's own wallet, the amount is exactly what the person was shown, a send is for the send asked for, and it is not past its deadline. Anything else is refused and nothing is signed.
4. The app signs the digest with the built-in wallet and hands the signature back.
5. The relay submits it from the payer key, which pays the gas. There is no fee sheet: what the person approved is what is spent.
6. The item is theirs once the burn (or transfer) is three blocks deep, about a second.

A send to someone with no wallet yet is a Spend whose purpose names the send. The relay keeps that amount for them, locked, until they link one.

> **Tip.** A relay that does not yet speak this version of Stardust still works: the app falls back to the older in-app routes for the shop, sends and VPN data, and uses the chain wherever the relay says it is on.

##### The watcher

The relay watches the chain for every mint, spend and signed send. Each must be one it made: a voucher it signed, for that wallet and amount, or a spend or send it submitted. Since only the payer key can submit spends, one it did not send means its key or its files were taken.

On anything it did not make, the relay stops all Stardust activity at once and pauses the token and the bridge with its guardian key, sending the pause through every chain server it knows. It stays stopped until an operator resumes it by hand.

> **Architecture.** The relay holds four separate keys with four separate powers. The **signer** can sign vouchers but pays for nothing. The **payer** pays gas and submits, but cannot mint by itself. The **guardian** can only pause. The **owner** changes roles and unpauses, and is not on any relay. No single stolen relay key can both mint and hide it.

#### Who pays the gas

The relay's payer key pays for every mint, spend and send, so a person never needs MON to use Stardust. On Monad's testnet a claim used about 146,000 gas for a new holder, and the design measured spends at 54,000 to 72,000 gas and sends at 57,000 to 89,000[^2]. Because Monad bills the gas limit set rather than the gas used, those limits are set tightly. The payer is kept topped up from the testnet faucet.

Paying for a paid circle is the exception: there the member's own wallet pays (the next chapter).

#### From app points to the chain

Stardust reached its present form in three steps over two days.

| When | What |
|---|---|
| **Before 8 December 2026** | A number per account on Uplink's main relay. Nothing on any chain |
| **8 December: v1** | Two layers. Earning and spending stayed in the relay's ledger; the chain came in only at the edges. *Withdraw* turned free Stardust into tokens through a voucher, and *deposit* burned tokens to credit the app. Stardust sat in three buckets: *bound* (gifts, welcome, invites, never withdrawable), *held* (earned, waiting 30 days) and *free* |
| **9 December: v2** | The chain as the only ledger. Bound Stardust moves on chain too; earning mints, spending burns by signature, and the relay pays all gas |

The first v1 contracts were deployed, reviewed adversarially the same day, and replaced twice before the day was out. The review found that the token's admin could grant itself the minting role and mint the whole cap at once; that permits let a signed message move tokens; that the UTC-day cap allowed two days' minting around midnight; and that the contract could not tell a cancelled voucher from a claimed one. A second replacement closed a path where taking the minter away and naming another skipped the seven-day wait[^3].

When v2 went live, v1's bridge was paused and every v1 balance (66,372 Stardust in all, most of it in two wallets) was moved across as the relay's own mints, once per holder.

##### The voucher slip

The first relay build for v2 signed its mint vouchers under **v1's** bridge domain, version "1", instead of v2's version "2". The v2 bridge rebuilt the digest under its own domain, recovered a different address from the signature, and refused every claim as signed by the wrong key. The relay sent them again, and each refused attempt still cost testnet MON in gas.

It had passed its tests because the stand-in chain the relay's tests used had the same slip: it checked the voucher under the wrong domain too. The fix signed vouchers under v2's domain, re-signed under a new id any voucher kept from before that did not check out, and made the test chain check the domain exactly as the contract does[^4].

> **Key idea.** A fake of a contract must check signatures exactly as the contract does, from the same test vectors the contract's own tests use. And after the first real transaction on a new contract, check that its receipt actually succeeded before walking away. The username contract's tests were written on this lesson.

#### Limits and known weaknesses

| Weakness | Where it stands |
|---|---|
| **Not audited** | Reviewed in-house only. An outside audit is a condition of mainnet |
| **Hot keys on a relay** | On the testnet the signer and guardian keys are files on the relay. For mainnet the signer should live in a hardware security module or a small separate signing service; the relay's own arithmetic is fine for checking signatures but not constant-time for signing on a shared host |
| **A stolen signer key** | Can mint at most what the budget holds, one day's cap, before the watcher sees a claim it never made and pauses everything |
| **The relay reads the chain through public servers** | A server that lied could mislead the watcher; the v1 design required every server to agree before counting anything |
| **A wallet is public** | Anyone who knows a wallet's address can see its balance and every spend and send it has made |
| **Market price** | There is no market today. If there were one, cheap tokens could buy VPN data, which is why bought data is capped at 100 GB per wallet in any 30 days |
| **Law** | Rewards that are tradable may draw scrutiny as securities in some places, and may be income for whoever receives them. These are to be read by counsel before mainnet |

##### The iPhone

On an iPhone, Stardust is earned and the balance shows, but the shop's buying, VPN data bought with Stardust, and sending Stardust are all left out, for the App Store's rules on in-app currency. Moving Stardust in or out as a token was never there. The App Store build leaves Stardust out entirely.

##### The VPN, briefly

The VPN (Part Three covers it) uses Stardust in one way: extra data is bought with a signed Spend like any shop item, at 200 a GB, up to 100 GB per wallet in any 30 days. The VPN also asks the wallet to sign once, on the first connection, to bind the wallet to the account. After that, new leases are asked with the account's key alone.

#### In short

- Stardust is Uplink's points, earned by joining, bounties, referrals and running a relay, and spent on cosmetics, VPN data and gifts.
- Since 9 December 2026 the token on Monad's testnet is the only ledger: earnings are minted through the bridge, spends are burned and sends moved by the holder's EIP-712 signature.
- The relay decides, signs vouchers and pays all gas from a payer key; it watches every event and pauses the contracts on any it did not make.
- Two domains, ("Stardust", "2") for the token and ("Stardust Bridge", "2") for the bridge, pin every signature to one contract on one chain; signing under v1's domain by mistake taught that test fakes must check exactly as the contract does.
- It is testnet-only, unaudited, worth nothing, and kept off the iPhone.

[^1]: The pool is a relay setting; when none is set the relay uses 5,000 a day. The design suggested 20,000.
[^2]: The spend and send figures come from Foundry's gas report, on Ethereum's schedule; the claim figure was measured on Monad's testnet for v1's bridge, which v2's matches.
[^3]: The replaced deployments, and the transactions that paused their bridges, are kept in the public deployment record beside the contracts.
[^4]: The fix is in the public relay repository's history at github.com/UplinkMessenger, dated 9 December 2026.

### 24. Paid circles

A circle is Uplink's home for a group: chat spaces, files, voice rooms, sealed end to end under a key the members share (Part Two covers circle keys). A **paid circle** charges for reading it. The first use in mind was a trader who shares trades with people who pay to see them, but nothing about it is specific to trading.

Payment is in Stardust, through a contract on Monad's testnet called **CirclePass**, at `0x0756914Af1A02F5bfaC391eAEDeCE4d1C57EFF05`. No Uplink server decides who has paid. Every member's device reads the chain before it hands on the circle's key.

#### The shape of it

```
   circle owner's device                       a member's device
   ┌──────────────────────┐                    ┌──────────────────────┐
   │ sets terms, signed   │                    │ pays from its wallet │
   │ by owner's identity  │                    │ asks for the key     │
   └──────────┬───────────┘                    └──────┬───────────────┘
              │ terms (owner's wallet)                 │ buy / deposit
              ▼                                        ▼
        ┌───────────────────────── CirclePass ─────────────────────────┐
        │ terms per (owner, tag) · access until · post balances        │
        │ payment straight to the payee, less 5% to the treasury       │
        └───────────────────────────────▲──────────────────────────────┘
                                        │ "until when has this member paid?"
   any member's device that holds the key ── hands it on only if paid
```

> **Key idea.** Reading a circle has always meant holding its key. A paid circle changes only who is handed the key: the device being asked checks the chain first. Payment goes from member to owner in one transaction; the contract keeps none of it.

#### Three ways to charge

| Way | How it works |
|---|---|
| **Once, for life** | A single price buys access forever |
| **By the period** | A price buys a number of days; buying more extends from when access would end, or from now if it has lapsed |
| **By the post** | The member puts a balance aside, and each post they make takes a set price from it. Posts in read-only spaces, such as announcements, are never billed, replies there included |

A circle can sell access, bill posts, or both. The owner, the circle's admins, and anyone the owner lets in free are never charged.

#### The contract

##### What it knows

CirclePass knows a circle only as the owner's wallet and a **tag**: 32 random bytes the app makes when the circle first goes paid. The chain cannot be read for which circle is which. A member is known only as the Keccak-256 hash of the tag joined to their Uplink id, so the chain shows that a wallet paid for something, never who it is in Uplink.

| Record | Set by |
|---|---|
| **Terms**: the payee, the price of access, the period in days (0 for life), the price of a post | The owner's wallet, and nobody else |
| **Access**: until when each member hash has paid | Anyone's payment |
| **Post balances**: per member and the wallet that deposited | That wallet |

##### Buying access

1. The member's wallet first allows the contract to take the price in Stardust, then calls the purchase.
2. The purchase names the period the member was shown and the most they will pay. If the owner shortened the period or raised the price while the transaction waited, it is refused.
3. The Stardust goes **straight to the payee**, less the fee to the treasury, in the same transaction.
4. Access runs on from when it would have ended. A period can be bought up to 3,650 times over.

Anyone may pay for anyone; the payment names the member hash it is for.

##### The fee

The fee is 5 percent, set when the contract was deployed, and can never be raised above 10 percent. The contract's owner sets the fee and the treasury that receives it; ownership is handed over in two steps and never given up.

> **Note.** The member pays their own gas here, a little MON twice (allowing, then paying). This is the one Stardust payment the relay does not pay for.

#### Paying by the post

A circle that bills posts needs a way to charge for each message without a transaction per message. CirclePass does it with **receipts**.

```
  Receipt (EIP-712, domain "Uplink Circle Pass", version "1", chain, contract)
    circle owner     the owner's wallet
    tag              the circle's tag
    member           the member hash
    epoch            which deposit period it belongs to
    total            all Stardust spent here so far
```

1. **Deposit.** The member puts Stardust aside. The contract holds it in an account of that member **and the wallet that deposited**. Only that wallet may sign receipts for it, add to it, leave or withdraw.
2. **Post.** With each post, the member's built-in wallet signs a receipt whose total is one post's price higher than the last. The receipt travels inside the sealed post.
3. **Read.** Every reader checks the receipt before showing the post: a whole number of posts, signed by the wallet it names, in the account's current epoch, within what is deposited, while the account is not leaving, and not a total already used for another post. A post without a good receipt is not shown.
4. **Collect.** Anyone may bring the newest receipt of an account to the contract. It pays the payee, less the fee, whatever the receipt says was spent beyond what was collected before.
5. **Leave.** The member announces they are leaving and their posting stops. After a seven-day notice they withdraw what is left. The week lets the owner collect receipts already given.

Each withdrawal moves the account to a new **epoch**. Receipts name their epoch, so none signed before a withdrawal can be collected after it, however much is deposited later.

> **Why it's built this way.** The receipt is a running total, not a per-post charge. The owner needs only the newest receipt to collect everything, and a receipt that goes missing costs nothing because the next one covers it.

The wallet signs a receipt only while the post price in the circle's settings matches the price on the chain, so a price raised in the settings alone is never signed for. When the balance will not cover one more post, the message box closes and offers to put aside 10, 50 or 200 posts' worth.

#### Who is handed the key

A circle's words are sealed under its newest key, and one rule decides who is handed it, whether the owner's device is giving it out or a member's device is asking for it. In a paid circle that rule asks the chain.

| Who | Handed the key |
|---|---|
| The owner and admins | Always |
| People the owner let in free | Always |
| Anyone else | Only while the chain says their paid time covers now |

The device asks the contract how long a member's access runs, through the relay's chain pass, and keeps the answer for five minutes. Where it has no answer yet, the answer is no; the asker's device asks again every 30 seconds, or at once after paying.

##### When things change

- **A circle turns paid** (or the owner stops letting someone in free): a new key is made at once. Members who have not paid keep what they read before and get nothing after.
- **Someone's time runs out**: every half hour the owner's or an admin's device looks for members whose time ran out after the newest key was made. If that key is an hour old, it makes a new one they are not given. So a lapsed member reads at most about an hour and a half past their time, and a circle gets at most one new key an hour however many people lapse.

> **Architecture.** No new server was added. The same key-handling every circle already uses gained one question, asked of the chain by whichever member device is handing out the key.

##### Terms anyone can trust

Someone who joins by an invite link and has not paid can still read the circle's name and its terms, so they can see the price and pay. The terms are acted on only where they carry a signature from the **owner's own identity**, and name the CirclePass this build of the app already knows, on its chain. An admin can change a circle's settings but cannot name where payments go. Terms that fail either check leave the circle paid with no way to pay, until the owner sets them again.

#### The review

CirclePass was reviewed adversarially before it was deployed. Nothing could take tokens the contract held, but several problems were fixed, each with a test[^1]:

| Found | Fixed |
|---|---|
| Anyone could lock a member out of paying by the post for one wei, by depositing first and so binding the member to their own wallet | Accounts are per member **and** wallet |
| Old receipts came back after a member withdrew and deposited again | Receipts carry an epoch, moved on by every withdrawal |
| A period shortened at the same price passed the price check (a month's price for a day) | The purchase names the period the payer was shown |
| An admin could point the terms at their own wallet or contract | Terms need the owner's identity signature and the known contract |
| A post price raised in the settings was signed for silently | The wallet signs only at the chain's price |
| Receipts with an invalid recovery byte were shown though the contract refuses them | They are no longer receipts |
| The payee could be the contract or the token, stranding what was collected | Refused |

#### Limits

- **Testnet only**, reviewed once in-house, not audited. Before it holds real money it needs an outside audit, and its owner should be a multisig.
- **The relay could lie.** Access is read through a relay's chain pass, and a relay that lied could say someone paid who did not. A second chain server or state proofs would close this.
- **Older builds** hand a paid circle's key to anyone who asks, as for any circle. A circle should go paid once most members run a build that checks.
- **Collecting is from the owner's device**, and only for receipts it saw. Posts made while it was away and never synced to it are not listed, and an owner who does not collect within a week of a member leaving loses that pay.
- **Two devices of one person posting at once** can sign the same total; readers take the first and drop the second.
- **Starting over with new keys** gives a new Uplink id, so a new member hash: what was paid under the old one does not carry over.
- **Smart-contract wallets** cannot sign receipts (there is no ERC-1271 support), though what they deposit can still be withdrawn.
- **The iPhone** cannot make a circle paid or pay for one, because the App Store wants content bought in an app paid through Apple. A member who paid on another device reads on an iPhone as normal.

#### In short

- CirclePass, at `0x0756914Af1A02F5bfaC391eAEDeCE4d1C57EFF05` on Monad's testnet, sells access to a circle for life or by the period, and bills posts from a deposit.
- Payment goes straight from member to owner, less a 5 percent fee capped at 10 percent; the member pays the gas.
- The chain knows only an owner's wallet, a random tag and member hashes, never who anyone is in Uplink.
- Posts are paid by running-total receipts the member's wallet signs, which every reader checks and the owner collects.
- Every device handing out a paid circle's key checks the chain first; lapsed members are cut off within about an hour and a half.

[^1]: The review is dated 9 December 2026. The first CirclePass, deployed that day on v1's token at `0xA42dd249d9744c80C6354B27045BBae2b0662Cb5`, was replaced the same day by the one on Stardust v2's token and is left unused. Both were verified on Sourcify as exact matches.

## Part Seven: Extending Uplink

The earlier parts describe a closed loop: a message sealed on one device, carried by relays that can't read it, and opened on another. This part is about the places where Uplink reaches outside that loop, or lets something else reach in.

There are four of them. **Plugins** add tabs, buttons and behaviour to the app, and the first chapter shows how one written by a stranger is held to a short list of things it may do. **Bridges** bring other chat networks into the same list of conversations, through small helper programs that run beside the app. **The browser extension** carries sign-ins to some of those networks from a browser to every device on an account. And **AI**: a small model that runs on the device for summaries and replies, and a Claude chat in which a phone hands work to a computer, which asks the Anthropic API.

Each of these trades a little of the loop's simplicity for reach. The chapters say plainly what each one sees, where its keys live, what leaves the device, and what has not yet been tried for real.

### 25. Plugins and their sandbox

Most of what Uplink does beyond sending and receiving is a plugin: the Codes tab, the spam filter, recording a call, live captions, the wallet in a chat, Claude in a circle, even the other chat networks. A person can also add plugins written by other developers, from a Marketplace inside the app. This chapter explains the one contract all of them meet, and then the much tighter box that a stranger's plugin is put in: what it is made of, what it may see, what it may do, how it is reviewed, and why a reviewed plugin can't be faked by a server.

#### The shape

Every screen in the app that can be extended asks one place, the plugin registry, what the plugins that are switched on have for it. The registry asks each plugin in turn and hands the answers back. A plugin is never given a screen or the app's state. It is given plain facts about a conversation or a message, and it answers with plain values that the app then draws or acts on itself.

```
   a screen (the list, a chat, a call, Settings)
        |  "what is there for this place?"
        v
   +-------------------- plugin registry --------------------+
   |  asks only the plugins that are on, in a fixed order    |
   +----+----------------------+------------------------+----+
        |                      |                        |
   built-in plugins     reviewed packs from       packs in development
   (compiled into       the Marketplace           (Developer mode,
    the app)            (data, checked,           this device only)
                         signature verified)
        |                      |                        |
        +----------> facts in, values out <-------------+
                     (tags, a tab, a button, a rule)
                               |
                     a host that does the work,
                     holding each verb to what
                     the plugin is allowed
```

Because the contract is data in and data out, a plugin that throws an error, or answers badly, costs only its own part: the registry leaves it out and logs it in the Developer log, and the list still draws.

##### The extension points

A plugin contributes through a handful of kinds of extension point.

| Extension point | What the plugin gives | Example |
|---|---|---|
| Classifier | Tags for a conversation or message, each with an optional detail | `code` with the code itself; `spam` with why |
| List section | A tab of its own, or a "kind" in the list's filter, that takes conversations with certain tags | Codes, Spam, a developer's Bills tab |
| Slot | Buttons and menu lines in named places, or (for built-ins only) widgets | "Copy the code" in a message's menu; Record in a call's controls |
| Incoming rule | What to do with a message the moment it arrives | Mark a receipt read; silence a notification |
| Text rule | What a message is *shown* as, in place of what it says | Translate's translation in the bubble |

The slots are named places: around the list, a conversation's header and menus, the composer, a message's menu, a call's controls, a space's header, a Slack or Discord workspace.

> **Architecture.** The registry is the only thing a screen talks to. Turning a plugin off doesn't need any screen to know about it: the registry simply stops asking it. That is why a plugin can be removed at any moment without leaving anything half-drawn.

#### The app's own features are plugins

The built-in plugins are compiled into the app and meet the same contract as everything else. Settings › Plugins lists them all, on or off, with what each does.[^1]

| Group | Built-in plugins | Starts |
|---|---|---|
| Sorting texts | Codes, Spam filter, Kinds of text, Unknown numbers, Quiet hours, Cleaner | On |
| Messages | Link previews, Quick actions, Replies | On |
| Messages | Translate, Human check | Off |
| Calls | Record call, Scribe, Live captions, Watch together, Soundboard, Auto leveler | Off |
| A circle only | Notion, Spotify, Claude | Off |
| Yourself | Voice changer, Wallet, Game activity, Music activity, Performance | Off |
| Other networks | WhatsApp, Matrix, Microsoft Teams, Google Chat, Messenger, Instagram, Discord, X, Slack | Off |

Built-in plugins are asked first, in that order, so a sign-in code is in Codes whatever the spam filter thinks; plugins from other developers come after. The network plugins are cards in the Marketplace whose switch is the network's own connection (Chapter 72); Telegram and Signal are the app's own connections, not plugins.

##### For a whole circle

Some built-ins can be switched on for everyone in a circle at once: Record call, Scribe, Live captions, Watch together, Soundboard and Auto leveler, and three that only exist in circles, Notion, Spotify and Claude. Whoever may change the circle turns them on, and the switch lives in the circle's signed page, the manifest every member holds (Part Two covers circles). In a circle's space, a plugin that a circle may hold is on exactly when the circle says so, whatever the person's own switch says.

Two of those circle plugins show the trade-off between convenience and secrecy in opposite directions:

- **Notion** keeps the circle's Notion integration token *in* the circle's page, so every member's device reads Notion itself and nobody else has to set anything up. The cost is that every member, and anyone given the invite, holds that token. Its settings say so, and say to share with the integration only what the whole circle may see.
- **Claude** keeps the Anthropic API key *out* of the circle's page, on the one device of the admin who set it up, because anyone holding the key could spend it. The cost is that Claude only answers while that device is running. Chapter 74 covers it.

> **Why it's built this way.** A circle's page is readable by everyone in it. A secret put there is shared with every member. Each circle plugin that needs a credential has to choose whether that is acceptable.

##### Which plugins are on, on every device

Which plugins a person has switched on is synced across their devices, in the account's one sealed slot on the relay beside the browser extension's sign-ins (Chapter 73).[^2] It carries only what the person did (a switch pressed, a pack added or removed), never a plugin's settings, a plugin in development, or a sign-in. The newer change wins; on a tie, "on" wins.

#### Plugins from other developers: data, not code

A built-in plugin is code that Uplink's own team wrote. A plugin from anyone else is not code at all. It is one file of JSON that describes rules, and the app compiles those rules into the same classifier, tabs, buttons and incoming rules its own plugins provide. Nothing in the file runs.

Everything else follows from that. A stranger's plugin can't reach the network, run a loop, read a file, or do anything the format has no word for, because there is no code to do it with.

##### The file

A plugin is a file named after its id with the extension `.uplinkplugin`, in a format called `ghost-plugin/1`.

```
a plugin file (one JSON object)
  format        "ghost-plugin/1"
  id            3-24 lower-case letters and digits
  version       three numbers, e.g. 1.2.0
  name, tagline, description, icon, symbol, hue
  shelf, labels             where it sits in the Marketplace
  permissions   exactly the verbs its rules use
  links         at most one https address
  developer, support, whatsNew, minApp
  settings      up to 24 switches, choices, word lists
  rules
    tags        up to 32 tag rules (phrases -> a tag)
    sections    up to 4 tabs or kinds
    actions     up to 12 buttons and menu lines
    incoming    up to 8 rules for texts as they arrive
```

The format is strict on purpose, so that a reviewer sees everything a plugin holds:

- At most 256 KB (262,144 bytes) and nested at most 8 deep. Numbers are whole numbers.
- A key the format doesn't define is an error at any depth. Nothing can be hidden in an extra field.
- Every string is one line (except a description, a what's-new note and setting hints), with no invisible characters: no zero-width spaces, direction overrides, private-use characters or blank-looking letters. Lengths are counted in UTF-16 code units, as Dart and JavaScript count them.
- A name can't be a built-in plugin's, or contain "uplink", "ghost" or "gogho", and names are compared with look-alikes folded first, so "Сodes" with a Cyrillic С is still Codes.
- The icon is a square PNG holding only eight named chunks: no animation, no text, no EXIF.
- A web address is https only, with no port, no user name and a fixed query; its host can't be an IP address or a local name.

A submitted plugin is written in one canonical form (keys sorted, no whitespace), so its SHA-256 names exactly one file, and changing one character means a new review.[^3]

> **Key idea.** A third-party plugin is a description, not a program. The app does all the work, and the description can only ask for things the app already knows how to do safely.

##### Phrases instead of regular expressions

A plugin finds words in a text with **phrases**: plain words, with tokens where something varies. "amount due {amount}" finds "$1,234.56" in "Amount due $1,234.56 by Friday". There are eleven tokens (digits, a number, an amount with a currency, a code of letters and digits, a word, a few words, a web address, an email address, a phone number, a date and a time), each with fixed bounds.

The app turns each phrase into a search of its own making with every repeat bounded, so no phrase can run away with a phone however strange the text. A regular expression could.[^4]

Two more limits keep many plugins quick together:

- **Only the first 2,000 characters** of a text are read.
- **Anchors.** Each phrase's longest run of plain letters and digits, at least three long, is its anchor. The phrase is only tried on a text that contains its anchor, which is how hundreds of phrases stay fast. A phrase with no anchor (like "{phone}") is tried on every text, so a plugin may have only 8 of them.

| Limit | At most |
|---|---|
| Phrases in one plugin | 200 |
| Anchorless phrases in one plugin | 8 |
| Tokens in one phrase | 4 |
| Plugins from outside on one device | 16 |
| Phrases across all of a device's plugins | 1,600 |

#### What a stranger's plugin sees

The app decides what a third-party plugin is shown, not the plugin. It sees only:

1. **Texts** (SMS and picture messages). Never chats on other networks, circles and spaces, or friends by username.
2. **From one person who isn't in the phone's contacts.** Never a group, never a contact.
3. **In words known to be theirs.** Never your own messages, and not a conversation you started that has had no reply yet.
4. **Not sent with Uplink's own encryption.**

While Uplink can't read the phone's contacts, no number has a name and a contact can't be told from a stranger, so a third-party plugin sees nothing at all.

##### Sign-in codes are off limits

Whatever a plugin sees, it does nothing to a text with a sign-in code in it. It may tag it, but its tabs won't take it, its rows won't draw it, a conversation moved into its tab by hand goes back, and its incoming rules leave it alone. The test for "a code" is deliberately wide: a word like code, password or verification anywhere in the text, with a run of four to ten letters and digits containing a digit. It also holds while a code waits unread under newer words, since the phone's notification still shows it.

> **Why it's built this way.** The texts a sorting plugin is for (bills, parcels, appointments) come from numbers people don't save. The texts that matter most (friends, family, groups, codes, anything sealed) are exactly the ones excluded.

#### What a stranger's plugin may do

Reading texts to tag them is always allowed. Everything else is a **permission**, and the list must be exact: every permission a rule uses must be listed, and every permission listed must be used. So the list is always precisely what the plugin does.

| Permission | Allows | What the person is told |
|---|---|---|
| `sort` | Tabs and kinds of its own | Texts leave Messages for its tab while it's added |
| `move` | A button that files a conversation | Only when you press it, into its own tabs or back |
| `markread` | Marking read, by a button or an incoming rule | Only the conversation pressed, or its own tabs once switched on |
| `mute` | Taking a notification away as a text arrives | Only its own tabs, once switched on |
| `copy` | A button that copies to the clipboard | Only when you press it |
| `write` | A button that writes a reply into the box | Nothing is sent until you send it |
| `links` | A button that opens its one web page | The address never changes; nothing from your texts goes with it |

Two lines are always shown as well: that it reads texts from numbers not in your contacts, and that it **can't reach the internet**.

##### The gated host

When a third-party plugin's button is pressed, the app makes a fresh host for that one press. Each request goes through only if the plugin lists that permission, only for the conversation the button was offered on, and only within limits: words shown at most once every 1.5 seconds, copies at most ten a minute and 200 characters, a written reply at most 300 characters and only into the box. Opening another conversation, showing a page of its own, and deleting are always refused. A refused request does nothing and is logged, so a developer can see what their plugin tried.

##### What no permission allows

Some things are out of reach whatever a plugin lists:

- **Change what a message says.** Translate does this, but a stranger's plugin rewriting someone's words could put words in their mouth.
- **Choose a conversation's name.** Otherwise anyone who texts could pick the name their conversation shows.
- **Draw anything of its own.** Its buttons go only in four places: a conversation's menu, a conversation's header, a message's menu, and its own rows.
- **Put words from a text into an address**, or open more than one address. A plugin with a link button can't sort by sender at all, because which texts offer the button would tell the page which numbers wrote.
- **Write words that came from a text into the app's menus.** Only a copy button's text, a row's value and its caption may hold placeholders. The words a button writes are exactly the words the reviewer read.

#### "On this phone alone"

Every third-party plugin is for the one device it's added on. It can't be turned on for a circle, and its choices don't travel. Its incoming rules (mark read, silence) run **only on an Android phone, only while the app is open**, after Android has shown the notification, which the rule then takes away; so the sound has already played. Nothing runs while the app is closed.

On a computer, the same plugin sorts and offers its buttons, but its incoming rules do nothing, and the lines it shows say so. Plugins from other developers aren't on iPhone at all.

An incoming rule's switch must start off, is switched off again when the plugin is removed, and starts off again whenever a new version gives it a job it didn't have.

> **Careful.** A rule that marks a conversation read marks every text in it read, and its one notification lists every unread text. So it acts only where every unread text is one it would mark read itself. A bank's alert unread under a receipt keeps a bills plugin from marking the receipt read.

##### A plugin that slows the app is paused

A plugin with 200 phrases on a busy phone could still be slow, so the app times each third-party plugin on each text. A text that takes 20 ms or more, twice running, is a strike; so is more than 100 ms of reading in one second, or more than half of any second. Five strikes in ten minutes pause the plugin, and the pause holds across restarts until the person turns it back on or a new version arrives.

#### Consent, drawn from the file

Before a third-party plugin is switched on, a sheet lists what it can do and what it adds. Those lines are generated by the app from the plugin file itself: never from the developer's own description, and never from anything the Marketplace's server says. A sheet for a bills plugin might read: a Bills tab in the list; a kind in the filter, Receipts; choices in a conversation's menu; it can mark Receipts texts as read as they arrive, once you switch it on; settings of its own.

The sheet shows again whenever a new copy can do more than was agreed to (a new permission, link, tab or kind), showing only what's new, and the plugin stays off until the person agrees.

#### Review, and why "Reviewed" can't be faked

The Marketplace is run from Uplink's own relay server, but the relay is not what makes a plugin trusted. A signature is.

##### Sending and reviewing

To submit, a developer needs a username claimed at least a week before and their Uplink identity on the sending device. A person then reviews every plugin, in the same app, with in front of them: what it can do in the same lines people will see; every rule that acts on texts gathered in one place, so none hides among the phrases (every number it names, every incoming rule, every reply it writes, its link, every anchorless phrase); a check that the file is the very one the Marketplace holds, in canonical form; Try it on samples and on texts of their own; the whole file with a diff against the last version; and the username's history. The outcome is Approve and list, Ask for changes, or Reject, the last two with a written reason.

##### The signature

Approving a plugin is a signature made on the reviewer's own device: ECDSA on P-256 with SHA-256, over a short text that names what is being signed and binds the plugin's id, its version, and the SHA-256 of its canonical file.

```
approval, as signed
  line 1   "ghost-market approve v1"
  line 2   the plugin's id
  line 3   its version
  line 4   the SHA-256 of its canonical file
  + the reviewer's public key (33 bytes) and signature (64 bytes)
```

Every copy of the app carries the reviewers' public keys, fixed at build time. It checks the approval when the plugin is added and **every time the app starts**. Changing the list of trusted keys is an app release.[^5]

Two other signed messages use the same keys. A **revocation** withdraws one exact file of one plugin, with the reason, which is signed too, so the reason a person sees is the reviewer's own words. A **retirement** is a review key saying, by its own signature, that it is no longer to be trusted. The app ships with the revocations and retirements known at its build and merges in what the relay sends, each one verified.

> **Key idea.** The relay can withhold plugins, withdrawals and retirements. It can never make a plugin "reviewed". A relay that is wrong, broken into or self-hosted can't pass off a changed file, or one nobody reviewed, as reviewed, because it doesn't hold a reviewer's key. Each signed text starts with a line naming its kind, so an approval can never pass as a withdrawal.

"Reviewed" means a person read that file and its listing and found it does what it says within the guidelines. It says nothing about who the developer is.

A developer can take a plugin off the Marketplace, and people who have it keep it. Review can withdraw a version that should never have been approved, and every device switches it off and says why. Anyone can report a plugin from its page, and every report is read by a person.

#### Building and testing one

A developer works in **Developer mode** (twelve taps on the app's version in Settings › About). A plugin in development loads only on that device, runs only while Developer mode is on, and is always marked "In development · not reviewed". **Try it** runs it on typed words as if from a stranger and reports the tags, tab, row, buttons, what it would do on arrival, and how long it took; it works on every platform, an iPhone's included, since nothing is sent. **Try the samples** runs it on sixteen fixed texts, among them a sign-in code, a dinner plan and a prize scam, which should come out untouched. A reload with errors never replaces a copy that works, and one that can do more is switched off until agreed to. Over USB, the app's local developer API can load and check a plugin, but never switches one on unseen: only where the phone has already agreed to all it can do, and the phone says it was loaded. Problems are reported as named codes with their place in the file, several dozen errors and four warnings.[^6]

#### Limits

> **Not yet.** Third-party plugins are declarative only. The contract was written so that a plugin loaded from outside the app (a script, or a package) could one day meet it, but nothing like that exists: no plugin from outside runs code, and the design notes list what that would still need.

> **Not yet.** Plugins from other developers aren't on iPhone, can't act for a circle, and see only strangers' texts. Chats on other networks, circles and spaces never reach them.

#### In short

- Every extensible screen asks one registry; plugins get facts and return values, and the app draws and acts. Most of the app's own features, and the other chat networks, are built-in plugins on that contract.
- A third-party plugin is a strict JSON file of rules, not code: phrases instead of regular expressions, an exact permission list, a host that holds every button to its permissions and to the conversation it was offered on.
- It sees only texts from strangers, in their own words, not sealed by Uplink, and never touches a sign-in code.
- It runs on the one device it's added to; its incoming rules run on an Android phone while the app is open, and a slow plugin is paused.
- "Reviewed" is a reviewer's P-256 signature over the plugin's id, version and file hash, checked against keys built into the app at every start, so no server can fake it.

[^1]: The full list, with what each one does and whether it starts on, is on the documentation's Plugins page.
[^2]: The same slot the browser extension uses, sealed with AES-256-GCM under a key derived by HKDF from a secret in the account's backup. Each device also keeps the whole list itself, so a write by something that doesn't know about plugins loses nothing for long.
[^3]: The documentation's "The plugin format" page lists every field and its rules; the two worked examples, Bills and Parcels, are published with it. Their ids load in Developer mode but can't be submitted, so nobody takes the id every reader starts with.
[^4]: The tokens and their bounds are on the documentation's "Phrases" page. For example, a code token is a whole word of 4 to 24 letters and digits with at least one digit; a words token is 0 to 4 words and must have a space on each side.
[^5]: The public key is 33 bytes, compressed, and the signature 64 bytes (r then s). The time an approval was made is kept beside it but not signed and never shown, since a relay could change it.
[^6]: The documentation's "Testing a plugin" page lists every error and warning code. The four warnings are a phrase that is too broad, a web address in the description, a tag nothing uses, and a plugin that opens a link.

### 26. Bridges to other chat networks

Uplink can show a person's other chats in the same list as their texts and their Uplink conversations: Signal, WhatsApp, Telegram, Matrix, Messenger, Instagram, Discord, X, Slack, Google Messages, Microsoft Teams and Google Chat. None of them goes through Uplink's relays. Each is reached from the device itself, either by a client built into the app or by a small helper program that runs beside it. This chapter describes those helpers, where their sessions and keys live, what stays end-to-end encrypted and what never was, and how Slack workspaces and Discord servers become places on the rail.

#### The shape

```
            one device (a Mac, or an Android phone)
   +-----------------------------------------------------+
   |   Uplink app                                        |
   |   the network's chats in Messages, a chat page,     |
   |   threads, sign-in pages                            |
   |        |  JSON lines over stdin / stdout            |
   |        v                                            |
   |   helper process, one per network  ---- folder ---  |
   |   (a Go program built on an open-   session file,   |
   |    source client library)           device keys,    |
   |                                     logs, pictures  |
   +--------|--------------------------------------------+
            |  the network's own protocol, as its website
            |  or desktop app speaks it
            v
     the network's servers    (no Uplink relay in the path)
```

The app starts one helper per network that is switched on, gives it a folder of its own, and talks to it over standard input and output, one JSON object a line. The helper speaks the network's own protocol, as that network's website or linked-device app would. Uplink's relays are nowhere in that path.

##### Three ways in

Not every network needs a helper. There are three families, depending on what the network allows.

| Family | Networks | How the app reaches them |
|---|---|---|
| Clients built into the app | Telegram, Microsoft Teams, Google Chat (Bluesky and Mastodon built, not yet offered) | The network's own client library or official API, called from the app |
| Linked-device helpers | Signal, WhatsApp, Matrix, Google Messages | A helper that becomes one more device of the account, as Signal Desktop or WhatsApp Web does |
| Browser-session helpers | Messenger, Instagram, Discord, X, Slack | A helper that signs in with the session of a browser already signed in, and then behaves as the website does |

Telegram runs on TDLib, Telegram's own client library, built from source and run inside the app. Teams goes through Microsoft Graph and Google Chat through Google's Chat API, both for work and school accounts only; for those two only a refresh token is kept, and access tokens live in memory.[^1]

The rest of this chapter is about the helpers, since they are the unusual part.

#### The helpers

Each helper is its own small Go program, built on the open-source client libraries that the mautrix bridges use. The mautrix projects bridge chat networks into Matrix; Uplink uses only their client libraries, not the bridges themselves, nor Matrix (except for the Matrix helper, which is a Matrix client).

| Network | Built on | Licence of what it is built on | Signs in by |
|---|---|---|---|
| Signal | signalmeow (from mautrix-signal) and Signal's libsignal | AGPL-3.0 | A QR code scanned in Signal's Linked devices |
| WhatsApp | whatsmeow | MPL-2.0 | A QR code, or an eight-character code typed in WhatsApp |
| Matrix | mautrix-go, with its pure-Go Olm and Megolm | MPL-2.0 | Single sign-on in the browser, or a password where the server takes one |
| Google Messages | libgm (from mautrix-gmessages) | AGPL-3.0 | A QR code in Google Messages, or a Google account sign-in |
| Messenger | mautrix-meta's Messenger client, and whatsmeow for encrypted chats | AGPL-3.0 | A browser's cookies |
| Instagram | mautrix-meta's Instagram client | AGPL-3.0 | A browser's cookies |
| Discord | Beeper's fork of discordgo, as mautrix-discord signs in | AGPL-3.0 | A browser's session token |
| X | mautrix-twitter's client, and its passcode library | AGPL-3.0 | A browser's cookies and the 4-digit X Chat passcode |
| Slack | mautrix-slack's client and Beeper's fork of slack-go | AGPL-3.0 | A browser's session token and cookie |

> **Why it's built this way.** A helper is a separate program, not a library linked into the app, for two reasons. The first is licensing: most of these libraries are under the AGPL, and the app is MIT. Running each as its own process, with nothing of Uplink linked into it, keeps the two apart, and each helper's source is published as the licence asks.[^2] The second is containment: a helper that crashes, hangs or misbehaves is one process the app can restart, not a fault inside the app.

##### One protocol for all of them

The browser-session helpers all speak the same protocol, so one part of the app drives every one of them; the linked-device helpers speak close relatives of it. A request carries a number the app picks and an operation; each is answered by exactly one line with that number, either a result or an error in words a person can read. Events arrive unasked.

```
requests (app -> helper)            events (helper -> app)
  status, sign_in, unlink             ready, linked, unlinked
  chats, history                      connected, disconnected
  send, send_media                    chat, message
  read, react, delete                 edited, deleted, reaction
  download, who                       receipt, name
  people, open   (where cheap)
```

Everything is named by the network's own ids, as strings. A helper says only what it knows: a field it has nothing for is left out, never guessed. An operation a helper can't do yet is an error in words, and is listed in that helper's own notes.[^3]

##### Where they run

| Device | Helpers it carries |
|---|---|
| A Mac | All of them, inside the app bundle |
| An Android phone | All of them, shipped among the app's native libraries and started as separate processes |
| Windows | Google Messages only, as the build scripts stand |
| Linux | None yet |
| iPhone, a browser | None: iOS and browsers don't let an app start a helper program |

##### Google Messages and RCS

Google Messages is a special case, because it is how RCS reaches Uplink. The helper pairs with Google Messages on the phone as messages.google.com does, and brings over its conversations whole: RCS and SMS, history, pictures, reactions, and delivered and read marks.

- **On the phone itself**, the helper runs beside the app, kept alive by the notification listener Android keeps running, and what it hears goes into the same store the phone's other texts feed. So everything downstream (the list, Uplink's notifications, replies, a paired computer) works the same, with more in it.
- **On a Mac or a Windows PC**, the computer can pair its own helper. Where a conversation the phone also has turns up from both, it is shown once.

Google Messages allows only one web session at a time. The phone's helper takes it back whenever a computer or messages.google.com takes it, and a computer paired with the phone then defers to the phone's, seeing those conversations through the phone (Part One covers that path).

#### Sessions and keys stay on the device

Every helper keeps what it needs in the folder the app gives it, inside the app's own storage on that device:

| Kind of helper | What is kept |
|---|---|
| Browser-session | A session file holding the cookies or token (and, for X, the X Chat keys), readable by the person's user alone |
| Linked-device | A SQLite store of the device's own encryption keys (Signal, WhatsApp, Matrix, Messenger's encrypted chats), readable by the person's user alone |
| All | A log, which never records what a message says at the normal level, and small cached pictures of people and chats |

The app itself keeps each network's chats and the newest 400 messages of each, so the list draws at once. Nothing a helper holds is sent to Uplink's servers.[^4]

> **Key idea.** A bridge's sign-in is a credential to someone else's service. It lives on the device that made it, in a file only the person's user can read, and is used only to talk to that service.

##### Signing in once, on every device

The browser-session sign-ins (Messenger, Instagram, Discord, X, Slack, and Google's for Google Messages) can follow a person to their other devices. When a device signs in, or the browser extension captures a sign-in (Chapter 73), the cookies are sealed with a key that only the account's devices can derive from its recovery words, and kept in one slot on the relay. Every other device reads it back as it reaches the relay and, for each network it isn't already signed in to, switches that plugin on and signs in. A device that was off, or whose first try failed, tries again after 5 minutes, 30 minutes, 3 hours and 20 hours. A network switched off on purpose stays off, and one the person signed out of isn't signed in again behind their back.

The linked-device networks don't travel this way. Each device links for itself, since each is a separate device as far as Signal, WhatsApp or Matrix is concerned, with its own keys.

> **Careful.** A shared sign-in is the same browser session used from several places. The network sees one session coming from several devices, which is exactly the kind of thing that can prompt a check or a sign-out.

#### What is end-to-end, and what isn't

Bridging changes what "end-to-end" means. On these networks, the far end of the encryption is now Uplink on the person's device, which then holds the messages in the clear, as that network's own desktop app would. Uplink's own sealing (Part Two) doesn't apply to these chats: they are the other network's messages, protected or not by that network.

| Network | Encrypted end to end by the network? | Where it is decrypted |
|---|---|---|
| Signal | Yes | In the helper, a linked device with its own keys |
| WhatsApp | Yes | In the helper, a linked device with its own keys |
| Matrix | Most direct messages, yes | In the helper, a full encryption device. With the person's recovery key it cross-signs itself so other devices trust it, and brings down the key backup so older messages open too |
| Messenger | Most one-to-one chats, yes | In the helper, which registers as another device of the account (Messenger lists it among the person's devices) |
| X | Yes (X Chat) | In the helper. The passcode opens the keys once and is never kept; the keys are kept in the session file |
| Google Messages | As Google Messages has it | In the helper, as messages.google.com does |
| Telegram | Not for ordinary chats | Telegram's servers can read them, as with Telegram's own apps |
| Instagram, Discord, Slack, Teams, Google Chat | No | The network's servers can read them anyway |

X locks X Chat after a few wrong passcodes, so the helper never retries one by itself. Signal keeps no history for a new linked device, so only messages from linking onward arrive.

> **Note.** Third-party plugins never see any of these chats (Chapter 71). A sorting plugin from the Marketplace reads strangers' texts only.

#### The warnings are part of the design

Most of these networks don't allow other apps. WhatsApp may suspend or ban accounts it finds using unofficial clients. Discord's terms forbid automating a user account and Discord can disable one that does. Meta may ask for a checkpoint, sign the session out, or restrict the account. X may lock or suspend. A Slack workspace's admins can see the session and sign it out.

So each of these networks is a plugin that is off until switched on, and before anything is asked of the network the app says plainly that the network doesn't allow it, that Uplink signs in as the person, and what the network may do; the person must agree. The same words stand on each network's page in Settings. The documentation's advice for WhatsApp is the right instinct for all of them: only link an account you could live without.

> **Why it's built this way.** These networks are reached the way their own websites reach them, with the person's own session, not with a faked client or a stolen key. Nothing is exposed to the network that a normal browser sign-in doesn't already expose. But the network didn't agree to it, and a person deserves to know that before they risk an account.

#### Slack workspaces and Discord servers on the rail

Slack and Discord aren't flat lists of chats; they're communities with channels, members and roles. So a Slack workspace or a Discord server the person is signed in to becomes a **workspace**: a face on the navigation rail that opens the way a circle does, with its channels, its direct messages and its people.

```
  rail              workspace (opens like a circle)
  +----+   +-------------------------------------------+
  | Me |   | channels       | #general                  |
  |----|   |  #general      |  messages, threads,       |
  | ◎  |   |  #design       |  reactions, files         |
  | ◎  |   |  (not joined)  |                           |
  |----|   | direct messages| topic, pins, search,      |
  | S  |<--|  Ana, Kim      | who's typing, presence,   |
  | D  |   | people         | profiles                  |
  +----+   +-------------------------------------------+
   S = a Slack workspace, D = a Discord server
```

The workspace's chats are the helper's own; the view adds what a flat list can't say: channels not joined, members, topics and pins, search, profiles, presence and typing.

A few details:

- **Threads stay threads.** A Slack thread's replies are kept off the channel under an "N replies" line, and a reply from Uplink goes into Slack's own thread, so people there see it where they expect it.
- **Mutes follow the service.** A Discord server muted in Discord is muted in Uplink: its chats count nothing on the rail and make no notification.
- **One sign-in, chosen servers.** One Discord sign-in covers every server the account is in; the person picks which ones to sync.
- **No voice.** A Discord server's voice channels aren't part of the workspace view, and Uplink has no other way into Discord voice.

> **Not yet.** The Slack and Discord helpers, and the workspace views on top of them, were written from the client libraries' source and tested against stand-ins for Slack and Discord that answer as the libraries expect. They have not yet been run against a real Slack workspace or Discord account. The same is true of the Messenger, Instagram and X helpers. The first real sign-in on each is its test.

> **Why it's built this way.** Uplink once had a separate Discord bot, run on a server beside a relay, that showed a server's voice channels as spaces and carried sound and chat between a Discord voice channel and an Uplink space. It was retired on 2026-12-10 in favour of relying on the Discord helper above for everything. So Discord is reached one way only, from the person's own device with their own sign-in, with no Uplink server in the middle and no voice.

#### In short

- Other networks are reached from the device, never through Uplink's relays: by clients built into the app (Telegram, Teams, Google Chat), or by one Go helper per network, run beside the app and spoken to in JSON lines.
- Helpers are separate processes built on the mautrix projects' client libraries, which keeps their AGPL code apart from the MIT app and a misbehaving helper contained. A Mac and an Android phone carry them all; Windows carries only Google Messages, and Linux none yet.
- Sessions and device keys stay in the helper's folder on the device, readable only by the person's user; browser-session sign-ins can follow the account to its other devices, sealed so the relay can't read them.
- Where a network is end-to-end encrypted, the helper is a device with its own keys, and the far end of that encryption is now the person's device; where it isn't, the network could always read it.
- Slack workspaces and Discord servers open as circles on the rail, but those helpers haven't yet met a real account. There is no Discord voice: the server-side voice bot was retired.

[^1]: Telegram needs Uplink's own API id from Telegram, one per developer, passed in at build time; a build without it says Telegram isn't in it. Teams and Google Chat ask for new messages on a timer, since neither offers the app a push.
[^2]: Each helper folder carries its own licence and the address where its source is published. The app has been MIT since December 2026; most of the bridges are AGPL because the libraries they're built on are. The public repositories are under github.com/UplinkMessenger.
[^3]: The shared protocol, and each helper's particulars and "Not yet" list, are documented beside the helpers in the bridges' repository.
[^4]: Messenger's helper loads the site afresh with the cookies at each start, as opening messenger.com does, and again every 20 hours, then holds one live connection (and a second for encrypted chats).

### 27. The browser extension and what it implies for trust

Five of the networks in Chapter 72 (Messenger, Instagram, Discord, X and Slack) have no way in for other apps, so Uplink signs in to them with a browser's own session. Doing that by hand means opening the site in a private window, copying a request out of the browser's developer tools, and pasting it into Uplink, on every device. The Uplink keys extension does it once, in the browser, for every device on the account. Google Messages' Google-account setup uses it too.

The extension is small, but it holds more than its size suggests, and the second half of this chapter is about what trusting it means.

#### The shape

```
  Chrome (or Edge, Brave ...)                       each device of the account
  +----------------------------------+              +------------------------+
  | the sites, signed in as usual    |              | reads the slot back    |
  |  messenger, instagram, discord,  |              | as it reaches the relay|
  |  x, slack                        |              |   |                    |
  |       | cookies; Discord's and   |              |   v                    |
  |       | Slack's token from their |              | for each network not   |
  |       v own requests             |              | signed in here: switch |
  | Uplink keys (background worker)  |              | it on, hand the helper |
  |  signed in to the Uplink account |              | the cookies            |
  |  seals the sign-ins              |              +-----------^------------+
  +----------------|-----------------+                          |
                   |  one sealed blob per account               |
                   v                                            |
        Uplink relay hub: keeps the sealed slot, can't open it -+
```

The extension signs in to the person's Uplink account, watches for sign-ins to the listed networks in the same browser, seals them, and keeps them in one slot on the relay. Every device of the account reads that slot back when it connects and, for each network it isn't signed in to yet, switches that network's plugin on and signs in with the cookies: exactly what a pasted sign-in does. The same slot carries sign-ins made in the app on one device, for the others, and the plugins sync of Chapter 71.

#### How it works

##### Joining the account

The extension is, in effect, another device of the account. The person signs in to it with their Uplink username and password, and a texted code where the account has a verified number. Recovery words aren't offered, by design.

To get there, the extension reimplements the app's account cryptography in the browser, constant for constant, so that it derives the same keys the app does:[^1]

1. The password is stretched with Argon2id, as the app does, and proves itself to the relay so the relay hands over the account's password-sealed backup.
2. The backup is opened locally. It carries the account's seed and the identity's private key, the P-256 identity that all the account's devices share, and the secret from which the key the sign-ins are sealed with is derived.
3. The extension connects to the relay's hub as that identity, as a device of the account.

The password is used the moment it is typed and never kept.

##### Reading the sign-ins

The extension asks for three browser permissions and no more:

| Permission | Why |
|---|---|
| Cookies, for the listed networks' domains only | To read their sign-in cookies, including the ones marked httpOnly, which a page's own scripts can't see |
| Web requests | Discord and Slack keep their sign-in in a token sent with each request, not in a cookie |
| Storage | To hold its own session |

It reads nothing from other sites and nothing from the pages themselves. Discord and Slack need one of their pages opened after signing in, so the extension sees the token in a request. A few seconds after a network's cookies change (a new sign-in, or the site rotating them), the extension seals and syncs again by itself, so a fresh sign-in reaches the other devices without a click.

Google Messages is set up apart. With the person's permission to run in Incognito, the extension opens a private window of its own on Google's sign-in, takes the Google sign-in from that window once the person has signed in, and closes it. It never reads the browser's own Google sign-in. On the device, the person then chooses to use the Google sign-in from the browser, and taps the emoji Google Messages on the phone asks for; that last tap is Google's and can't be skipped.

##### Sealing

The sign-ins are sealed with AES-256-GCM, under a key derived with HKDF from a secret held in the account's backup, which only the account's devices can open: a fresh 12-byte nonce, then the ciphertext and its tag. The relay keeps one sealed blob per account, keyed by the account's shared identity. Last writer wins, so the extension, and each device that shares a sign-in, reads the blob, merges its change, and writes it back.

> **Key idea.** The relay holds a sealed blob it can't open and can't forge, since AES-GCM is authenticated and the key comes from secrets the relay never has. The worst a relay can do is withhold the blob or keep an old one.

##### What the extension keeps

| What | Where | For how long |
|---|---|---|
| The account's identity key and the seal key | In memory (the browser's session storage), by default | Until the browser closes. With "Stay signed in", on disk in the extension's own storage, which no page can read |
| Discord's and Slack's tokens | In memory only | Until the browser closes, or Sign out, or that network's Forget |
| A SHA-256 of each network's cookies | The extension's own storage | To notice when a sign-in changes, without keeping the cookies themselves |
| The password | Nowhere | Used once and discarded |

Earlier versions kept the tokens and the synced cookies' values on disk; version 0.2.3 removes them as it starts.[^2]

Forget, on a network, stops it syncing until its Sync is pressed again. Signing out of the extension, or removing it, stops everything; the devices keep the sign-ins they already have until the person signs out of those networks in Uplink.

#### What trusting it means

The extension is convenient because it concentrates things. It is worth being exact about what that concentration is.

##### It is a device of the account

While signed in, the extension holds the account's identity key and the key that opens every synced sign-in. Anything that could read the extension's memory, or its storage with "Stay signed in" on, could connect to the relay as the account and open those sign-ins. That is the same power a stolen phone or computer of the account would give. Part Two's threat model applies to the browser exactly as it does to any other device.

> **Careful.** "Stay signed in" moves those keys from memory to disk. It saves typing a password after each browser restart, at the cost of leaving a device's worth of keys in the browser profile. On a shared or lightly protected computer, leave it off.

##### A synced sign-in is the account on that network

The cookies the extension carries are full sessions on Messenger, Instagram, Discord, X and Slack. Anyone holding them can act as the person there, until the network expires them or the person signs out of the browser. Sealing protects them in transit and on the relay. It doesn't make them less powerful once opened on a device. Every device of the account holds every synced session.

##### It reads what the browser already has

The extension adds no new exposure *to the networks*: it reads cookies the browser already holds, and they're used the way the sites use them. Any other extension in the same profile with cookie access to those domains could read them too. So the browser profile is the real boundary, and a profile with untrusted extensions in it is a weak place to keep these sign-ins, with or without Uplink's.

##### It isn't in a store

The extension isn't in the Chrome Web Store yet. A person downloads a zip from Uplink's site and loads it unpacked in Developer mode. No store review stands between the build and the person, and there are no automatic updates: a fix arrives only when they load a new copy. Its relay is fixed when it is built, so someone running their own relay builds their own copy.

> **Not yet.** A Chrome Web Store listing is prepared but not published, and the build has a Firefox target that isn't offered. The documentation page offers version 0.2.1, while the source is at 0.2.3.

##### Who can see what

| Party | Sees |
|---|---|
| The networks | The same sign-in a browser uses, now from several devices |
| Uplink's relay | That an account keeps a sealed blob, its size, and when it changes. Not what is in it |
| The extension | The listed networks' sign-ins in this browser, and, while signed in, the account's identity and seal keys |
| Each device of the account | Every synced sign-in |
| Other extensions in the same profile | Whatever their own permissions allow. Cookie access to those domains reaches the same cookies |

> **Why it's built this way.** The alternative was asking people to copy a request from developer tools onto every phone and computer. That is easy to get wrong, and the copied text sits in clipboards and notes apps in the clear. The extension trades that for one more device on the account, whose keys live in memory by default, and one sealed blob on a relay that can't read it.

#### In short

- The extension reads sign-ins to Messenger, Instagram, Discord, X and Slack in the browser (and a Google sign-in from a private window of its own), seals them with AES-256-GCM under a key only the account's devices can derive, and keeps them in one slot on the relay; every device of the account signs in from it.
- It joins the account with the username and password, reimplementing the app's account cryptography, and while signed in it holds the account's identity key and seal key: it is a device of the account.
- It asks only for cookie access to the listed domains, web requests (for Discord's and Slack's tokens) and storage. Keys and tokens live in memory unless "Stay signed in" is on.
- The relay can't read or forge the blob; it can only withhold it or keep an old copy.
- It is loaded unpacked, outside any store, with no automatic updates, and the browser profile it lives in is its real security boundary.

[^1]: The account's seed comes from its recovery words by BIP-39; the account key is secp256k1, the shared device identity P-256 by HKDF-SHA256; the password key is Argon2id. Part Two covers these keys. The extension's crypto is checked by tests against the same vectors, and was checked during development against the live relay, whose hub accepted the handshake.
[^2]: Version history and what each version keeps are in the extension's own notes in its repository. The extension's source is published under the MIT licence.

### 28. On-device AI and the Claude chat

Uplink uses language models in two very different ways. One is a small model that every device runs for itself, to write a one-line summary of a busy conversation or suggest three short replies. Nothing it reads leaves the device. The other is Claude, Anthropic's model, reached over the Anthropic API with the person's own key: in a circle, where anyone can ask @Claude a question, and in a chat of the person's own, where a task written on the phone is worked on by one of their computers. There, things do leave the device, and this chapter is precise about what, from where, and when.

#### The shape

```
  ON THE DEVICE ONLY                     TO ANTHROPIC, WITH YOUR KEY
  +------------------------------+       +---------------------------------+
  | Qwen2.5 1.5B, run by         |       | Claude in a circle              |
  | llama.cpp inside the app     |       |  the admin's device asks, for   |
  |  - one-line summaries        |       |  the whole circle               |
  |  - three suggested replies   |       |                                 |
  |  - the TL;DR dashboard       |       | The Claude chat                 |
  |                              |       |  the phone writes a task;       |
  | until it is fetched: the     |       |  a computer of the same account |
  | platform's own small model   |       |  asks the API and runs tools    |
  +------------------------------+       |  on that computer               |
     reads: what is on the device        +---------------------------------+
     sends: nothing                         sends: the question or task, the
                                            context, and tool results
```

The left side is private by construction. The right side is a deliberate choice the person makes by pasting an API key, and it always runs on a device the person controls, never on Uplink's servers. Uplink's relays carry Claude's questions and answers only in sealed form, like any other message, and never hold an Anthropic key.

#### The model on the device

##### Which model, and why

Every device that can runs the same small model: **Qwen2.5 1.5B Instruct**, Alibaba's, under the Apache 2.0 licence, quantised to 4 bits as a single file of about 1.1 GB. It was chosen by trying the candidates on the same real conversations. It was the smallest that kept straight who said what; the two smaller ones tried, Qwen2.5 0.5B and Qwen3 0.6B, both got facts backwards ("You picked up the cake").[^1]

The model is run by **llama.cpp**, compiled into the app, in a worker of its own so it never holds up the screen. It is loaded the first time it's asked something, holds about 1.3 GB of memory while loaded, and is let go after three minutes without a question. It answers one question at a time, in about half a second on a Mac.

> **Why it's built this way.** The platforms each offer a small model of their own (Apple Intelligence on a Mac or an iPhone, Gemini Nano on some Android phones, ML Kit's Smart Reply for English replies), and Uplink used those first. But each says things differently, and many devices have none. Running one model everywhere means a summary reads the same on a phone and a computer, and works on Windows and Linux, which have no built-in model at all.

##### Getting it

The model isn't in the app. It is fetched once, when the person asks for it (from the TL;DR dashboard, or Settings › Messages › Summaries):

1. It comes from Qwen's own page on Hugging Face, the way any outside request of the app goes, through the relay where the device's address is masked (Part Two covers the relay hop).
2. A fetch that is cut short carries on from where it stopped.
3. The file is used only once its SHA-256 matches the one built into the app.
4. It is kept in the app's own folder, and can be deleted again from the same setting.

Until it is fetched, the platform's own model stands in where there is one: Smart Reply and Gemini Nano on Android, Apple Intelligence on a Mac or an iPhone. Where there is none, summaries are simply not made and suggested replies come from simple rules about the words.

| Device | Model used |
|---|---|
| Android phone | Qwen once fetched; until then ML Kit's Smart Reply for replies and Gemini Nano for summaries, where the phone has it |
| Mac (macOS 13.3 or later) | Qwen once fetched; until then Apple Intelligence where it's on |
| Windows, Linux | Qwen once fetched; until then none |
| iPhone | Apple Intelligence where it's on. llama.cpp isn't in the iPhone build |
| A browser | None |

> **Not yet.** Qwen doesn't run on an iPhone, which would need iOS 16.4, or on a Mac older than macOS 13.3, which the library is built for. Those devices fall back to the platform's model or to none.

##### What it's asked

The model does three jobs, and each reads only what is already on the device:

- **Summaries.** A conversation with several unread messages in a row, or one long message, gets a one-sentence summary in the list, marked as a summary, in place of its last words. Reading the conversation puts the words back.
- **Suggested replies.** Up to three short replies to the newest message, over an empty composer. A press writes one into the box; nothing is sent.
- **The TL;DR dashboard.** A page that puts the last 24 hours of circles, direct messages and other chats on one screen, missed things first, each card with a summary. It's off until switched on, and only appears where there's room for it beside the list (a computer, a tablet or an unfolded phone).

A summary reads at most the newest 20 messages of a chat; older ones are never handed to the model. Each answer is kept against what was asked, so a conversation drawn again doesn't ask again, and a summary is kept across restarts until a new message arrives.

> **Key idea.** Nothing the on-device model reads or writes leaves the device. The only network traffic is the one-time download of the model file itself. The dashboard marks nothing read either, so friends see no read marks from it.

##### Its neighbours

**Translate** uses the phone's own on-device translation, fetching each language's model (about 30 MB) once; **Live captions** and **Scribe** write out speech on the device. The exception is the voice changer, which sends a voice message's audio to ElevenLabs with the person's own key, once one is pasted.

#### Claude in a circle

A circle's owner or admin can turn Claude on for the whole circle. Then anyone allowed can write "@Claude" and a question in any of its spaces, and Claude answers in a thread on the question, with its own face and an AI tag, for everyone to see.

##### Whose key, and whose device

A circle's spaces are sealed end to end, so the relay can't read a question and couldn't answer one even if it held a key. So Claude answers from one device: the device of the admin who turned it on and pasted an Anthropic API key.

```
  member's app          relay (sealed packets)        admin's device
  "@Claude why ..."  ->  ------------------------  ->  hears the question
                                                       + the chat before it
                                                            |
                                                            v
                                                     Anthropic API (the key)
                                                            |
  the answer, in the  <-  ------------------------  <-  writes the answer as
  question's thread                                     a reply, marked Claude
```

- **The key stays on that device**, in its keychain (Android's vault on a phone). It is never put in the circle's page, which every member and anyone with an invite holds, since anyone holding it could spend it.
- **The circle's page says only** that Claude is on, which device answers, what to call it, and which model, so every member's app offers @Claude and knows whose messages to draw as Claude's.
- **What goes to Anthropic**: the question, and as much of the chat before it as fits, from what the admin's device already holds. Where the circle also has Notion on, Claude can search and read what the circle's Notion integration was shared, and file items on a feedback board the admins name.
- **Only Claude can look like Claude.** A member's app draws a message as Claude's only if it carries Claude's mark *and* came from the device the circle names.

The model is one of Claude Opus 5.5 (the default), Sonnet 5.5 or Haiku 5.5.

##### Limits

- Claude answers only while the admin's app is open and connected there. A question asked while it was closed is heard later as history and left unanswered, since it's too old.
- Each person may ask 15 questions an hour, so nobody can run the key's bill up. Who may ask is a circle permission, everyone's by default.
- It isn't in the App Store build.

> **Careful.** Turning on Claude in a circle means the circle's conversation, as much as fits around each question, is sent from the admin's device to Anthropic under the admin's account. Members should know that before they ask. The relay never sees it, but Anthropic does.

#### The Claude chat: tasks from the phone

The Claude chat is a conversation of the person's own, called Claude, in Messages while the Claude plugin is on. Each message written in it is a **task**. A computer of the same account picks the task up, works on it with Claude through the Anthropic API, in the folder where the person keeps their code, and reports back in the task's thread. It is how a person can ask for a change, a fix, or a release from their phone and have their computer do it.

##### The shape

```
  phone (or any device of the account)        computer with "Run tasks here" on
  +-----------------------------------+       +----------------------------------+
  | writes a task; reads the thread   |       | takes the task; keeps its whole  |
  | sends pictures and files with it  |       | conversation; runs the tools:    |
  +----------------|------------------+       |  - a shell in the code's folder  |
                   | the account's own room   |  - a text editor, kept to it     |
                   | on the relay (sealed)    |  - a headless Chrome of its own  |
                   +------------------------->|  - "send files" to the thread    |
                   <--------------------------+                |                 |
                     progress, questions,     +----------------|-----------------+
                     the answer, files                         v
                                                  Anthropic Messages API
                                                  (the key in this computer's
                                                   keychain)
```

The phone only writes and reads. The chat travels between the account's own devices in the account's own room on the relay, sealed like everything else, so a device that was away catches up (Part Three covers that room). Pictures and files go up sealed and are kept on the relay as a friend's files are, and each device of the account brings them down: the phone that sent them, the computer that runs the task, and back again.

##### How a task runs

The computer drives Claude straight from the Anthropic API, not through any other Claude app. It asks the Messages API in a loop, offering tools that run on that computer:

| Tool | What it does |
|---|---|
| Anthropic's bash tool | One shell, kept between commands, in the folder of the person's code |
| Anthropic's text editor tool | View, create and edit files, confined to that folder. It can also show Claude a picture or a PDF there |
| Anthropic's browser use tool | Run in a headless Chrome started for the task, with a fresh profile of its own: no cookies, no sign-ins of the person's. Only http and https, no downloads, a fixed 1280×800 viewport |
| Send files | Puts files (a screenshot, a picture it made) in the task's thread |

The whole conversation of a task, every turn as Anthropic sent it and every tool's answer, is kept on that computer, so a reply in the thread carries the task on with everything before it. Long conversations are compacted by Anthropic.

Several tasks run at once, by default at most three, each in a git worktree of its own for each repository it changes, so two tasks in one repository never write over each other. The rest wait their turn.

While it works, what Claude says between steps appears in the thread as progress, and the thread shows that Claude is working and on what. Where it needs a decision ("Push to main, or open a PR?") it ends its turn with a question and waits for the person's answer in the thread. "Stop", in the thread or on the task's card, halts it.

A computer that can take tasks says so every 30 seconds, and a running task whose computer goes quiet for 90 seconds says so rather than looking busy.

##### What the person controls

Settings › Claude, on the computer, holds what that computer will do. It's kept on that computer alone.

| Setting | Default |
|---|---|
| Run tasks on this computer | On, where the plugin is on and a key is given |
| The folder the repositories are in | The home folder's Development folder, or the home folder |
| Model | Claude Opus 5.5 (Fable 5.2, Sonnet 5.5 and Haiku 5.5 are the others) |
| Effort | High (low to max) |
| Most one turn may spend | 20 US dollars, counted from Anthropic's usage |
| Most tasks at once | 3 |
| Push, open pull requests, merge, release | A switch each, all on by default |

Reading and editing the code and running commands are always allowed. A command that pushes, opens or merges a pull request, or releases, is refused when its switch is off, and Claude is told it was refused and not to try another way.

> **Careful.** Those four switches are checked against the text of each command, not enforced by a sandbox. They stop Claude doing something it was told not to; they would not stop a script that pushes from inside a build. The shell runs as the person, with their access to everything their account can reach, so treat the switches as instructions with a check, and point the folder at code you're willing to have changed.

##### What leaves which device

| Where | What leaves | To |
|---|---|---|
| The phone | The task's words and files | The account's own devices, sealed through the relay |
| The computer | The task, the conversation so far, files sent with it, and every tool's output: files read, command output, screenshots | Anthropic, under the person's key |
| The computer | Pages the headless browser opens | Those websites, from that computer |
| The computer | Progress, questions, the answer, files | The account's own devices, sealed through the relay |

The Anthropic key lives in that computer's keychain, alongside any circles' Claude keys, and never leaves it. The relay carries only sealed messages and never sees a task's words, the key, or anything Anthropic sends back.

> **Key idea.** Nothing about the Claude chat runs on Uplink's servers. The phone is a remote control for the person's own computer, and the computer is the only place that talks to Anthropic.

> **Note.** A narrower third feature, for a circle's owner on a computer with Uplink's own source, runs Claude Code on that computer when the owner writes "@Claude fix" in the circle. It's how Uplink's own team works; most circles won't need it.

> **Not yet.** The Claude chat is new. Reconnecting and resending after a dropped connection were reworked in 0.13.59. Each turn's cost is counted from Anthropic's own usage figures, so the limit is only as exact as those.

#### In short

- The on-device model is Qwen2.5 1.5B at 4 bits (about 1.1 GB), run by llama.cpp in the app, fetched once and checked by its SHA-256. It writes summaries, suggested replies and the TL;DR dashboard, and nothing it reads leaves the device. It doesn't run on an iPhone or a Mac before macOS 13.3.
- Claude in a circle answers from one admin's device, with a key kept in that device's keychain and never in the circle's page; the question and the chat before it go from there to Anthropic.
- The Claude chat sends tasks from any device of the account, sealed, to a computer of the same account, which runs them with the Anthropic API and tools on that computer: a shell, a file editor, a clean headless browser.
- What reaches Anthropic is the task, its context and every tool's output, from the computer, under the person's own key. Uplink's relays carry only sealed messages and never hold a key.
- The push, pull-request, merge and release switches are checks on command text, not a sandbox; the shell runs as the person.

[^1]: The model's exact size and hash are built into the app; the file is 1,117,320,736 bytes. The comparison of models was made on the same three chats.

---

This book on the web: https://uplinkmessenger.com/docs/under_the_hood/
