# 29. Under the hood

You don't need to know how Uplink is built to use it. But if you have read this far, you may be curious, and a little knowledge of the machinery explains a great deal of the behaviour described in earlier chapters: why some features exist on one platform and not another, why the relay can't read your messages, why a computer paired with a phone behaves differently from one on its own. This chapter is a tour for people who don't write code. Where it names a folder or a repository, that is only so you can find it if you want to look.

## One app, many places

Uplink is one app. The same program, written once, runs on Android phones, iPhones, Macs, Windows PCs, Linux computers and in a web browser. It is written in Dart, using Flutter, Google's toolkit for drawing the same screens on every platform. The screens themselves are drawn with **Glacier**, Uplink's own kit of buttons, rows, sheets and switches; the pictures in this book are drawn from the same pieces.

Around that one app sit a few other programs:

- **The relay**, a small server program, also written in Dart, with nothing beyond Dart's own library. It is what chapters 25 and 26 describe.
- **Native pieces** for each platform, for the things only the platform can do: on Android, reading and sending texts and showing notifications; on a Mac or a PC, recording calls, live captions and voice messages.
- **A network core in Rust**, a fast, careful systems language. It carries the Direct route's links between devices, runs Tor, runs the VPN's WireGuard tunnel, and does the heavy arithmetic of post-quantum encryption.
- **A voice library in C**, which removes noise from your microphone, evens out its level, and does the voice changer's effects.
- **Bridges** in Go, small helper programs the app runs beside itself, one for each chat network that needs one: Google Messages, Signal, WhatsApp, Matrix, Messenger, Instagram, Discord, X and Slack.
- **The browser extension**, which carries your sign-ins to those networks from your browser to your devices.

## The same screens, answered differently

Here is the idea that explains the most. Every screen in Uplink asks one object for what it needs: the conversations, a thread's messages, sending, the settings. That object passes each request on to whichever "answerer" is in charge on this device. The screens never know which one it is. Changing the answerer changes how the app works, while everything you see stays the same.

| On this device | Who answers the screens |
|---|---|
| An Android phone | Android itself, for texts, through the phone's own SMS database, with Uplink's own network wrapped round it for friends and circles |
| An iPhone, a computer on its own, or a browser | The app alone: its own network and nothing from a phone |
| A computer paired with a phone | The phone: each request becomes a sealed message to it |
| A paired computer given its own identity | The computer for friends and circles, the phone for texts |

That is why a computer paired with your phone shows your texts and one on its own doesn't, without the screens being any different. It is also why Uplink keeps **no copy of your texts** on Android: they live in Android's own SMS database, which is why you can switch texting apps without losing anything.

<figure>
<m-screen title="Computers" back>
  <m-section title="Paired computers">
    <m-row icon="laptop" hue="blue" label="MacBook Air" hint="Local network, then relay · paired today" chev/>
  </m-section>
  <m-section title="Staying reachable">
    <m-row icon="refresh-cw" hue="green" label="Battery use" hint="Let Uplink run in the background" chev tap/>
  </m-section>
</m-screen>
<figcaption>A paired computer asks the phone for its texts, which is why the phone needs to stay reachable.</figcaption>
</figure>

## A message's journey

Following one message from your thumb to your friend's screen shows how the parts fit together.

1. **You press Send.** The app stores the message in the conversation at once, so it is there whether or not it has gone yet. That is the clock you see beside it.
2. **It becomes an envelope**, a small structured message with a kind: a text, a reaction, a call's setup, a room's chat, and so on.
3. **The switchboard seals it.** The switchboard is the part that chooses how each thing travels. Before anything leaves the device, it seals the envelope. Where your friend's devices have offered fresh keys, it seals it for **forward secrecy**: a key pair made for this one message, wrapped for each of their devices, so that stealing a device later doesn't open old messages. Where post-quantum encryption is in use, a second, quantum-resistant key is agreed beside the usual one, and both are needed to open it. The sealed result is wrapped as a packet: a byte or two saying what it is, your app's 16-byte name, and the sealed envelope.
4. **A route is chosen.** The switchboard tries the routes in order: the relay, then Direct, then the local network, then SMS, then LoRa. It skips any that is off, isn't up, can't reach this person, can't hold a packet this size, or costs money for something not worth it.
5. **The relay passes it on, or keeps it.** The relay hands the packet to your friend's connected devices. If none are connected, it keeps the packet and says so, and your friend's closed app is woken: an Android phone by an empty data text, at most one every ten minutes, an iPhone by a push. If the friend is on another relay, the packet is passed across to it.
6. **It arrives.** Your friend's app joins the packet's pieces if it came in parts, opens it with the key it names, drops it if it has seen it before, and answers. Your app marks the message **delivered**: two ticks.
7. **Later**, if you both have Direct on, your two devices compare notes over a direct link on which messages went between you and when, and anything one never got is sent again straight.

At no point did anything between the two devices hold a key that could open the message. The relay carried something it couldn't read, which is the whole design.

### A call

A call works differently, because sound and video are a stream, not a message. When you join a call in a space, the app joins the space's room on the relay. The room tells it who is there and, where the relay has a call server, hands it short-lived credentials for it. Your app then makes a connection to each person in the call using WebRTC, the same technology browsers use for video calls, exchanging the details sealed with the space's key.

Every call starts through the relay's call server (TURN), which passes packets it can't open and hides each person's address from the others. Only between friends, with Direct on, may a call go straight from device to device. From there the sound and picture go between the members' devices, never through the relay's main program. The relay carried the setup and carries none of the call. Every two seconds each device looks at its connections and quietly repairs any that failed, which is why a call usually recovers by itself from a dropped connection without anyone leaving and rejoining.

## Your account in the machine

Your identity is a key pair, made on your device from your twelve recovery words. The public half is who you are to everyone else: your account's address is made from it, and your friends' apps hold it, which is why a relay can't swap your friend for someone else. The private half never leaves your devices. Your password protects a sealed backup on the relay, so that a new device can sign in with your username and password instead of the words; the relay keeps the backup but can't open it.

Usernames, linked handles and phone numbers are kept on the relay as hashes, scrambled one-way, so the relay can answer "is this name taken" without holding a readable list.

## The two APIs

An API is a way for one program to talk to another. Uplink has two, both documented in full in its developer docs, and both available as a Postman collection, a file that API tools can import to try every call.

### The app's API

The app's own API lets a script or another program control a running copy of Uplink: list and read conversations, send a message, mark things read, archive, pin and mute, read your other networks' chats and reply in them, list and switch plugins, read presence, and even open screens or show a toast. There are about forty-five methods, each a simple request with a JSON body that answers with a result or an error.

It is off until you turn it on, and it lives in developer mode. Developer mode appears after you tap **Settings › About › Version** twelve times. Then **Settings › API** offers two ways in:

- **On this device**, at a local address (127.0.0.1, port 8765 unless you change it), for whoever holds its token. Copy the token from the API page; every request carries it.
- **Through the relay**, sealed, from anywhere, for whoever holds its connection string.

<figure>
<m-screen title="API" back>
  <m-section title="On this device" foot="Off until you turn it on. Whoever holds the token can read and send as you.">
    <m-row icon="code" hue="indigo" label="Serve the API here" hint="http://127.0.0.1:8765" switch="on"/>
    <m-row icon="copy" hue="slate" label="Copy the token" chev tap/>
  </m-section>
  <m-section title="Through the relay">
    <m-row icon="globe" hue="blue" label="Reach it from anywhere" hint="Sealed, with its connection string" switch="off"/>
  </m-section>
</m-screen>
<figcaption>Settings › API, in developer mode: the app's API on this device, or through the relay, both off until turned on.</figcaption>
</figure>

### The relay's API

The relay speaks plain web requests for most of what isn't the hub: Files spaces' pieces, invite words, sign-in links for networks, feedback, the Marketplace, bounties and Stardust, and serving the app in a browser. Anyone may read what is public, like the Marketplace's catalog. A Files space's routes need its token. Anything that changes something is signed with an install's own key over the request's method, path, time and body, so the relay knows it came from that install and wasn't altered.

The hub itself, where apps sign in and pass packets, is a WebSocket: a connection that stays open in both directions. Its protocol, signing in with a key, packets, presence, rooms and the directory, is written out in the developer docs too.

## Plugins

Plugins are how Uplink grows without every feature living in the core. Some are built in, like Record call, Scribe or the Wallet, and simply off until you add them. Others come from other developers through the Marketplace.

A plugin from another developer is a single file in a format called ghost-plugin/1: a JSON document that describes, in data rather than code, what the plugin does. It can sort texts into tags and tabs, find phrases and tokens in incoming messages (a six-digit code, a tracking number), add buttons and menu lines, and say what it needs permission for. Because it is a description rather than a program, a plugin can only do what the format allows, and the app tells you exactly what before you add it. Chapter 20 covers building one.

<figure>
<m-screen title="Developer" back>
  <m-section foot="Hidden until twelve taps on Settings › About › Version.">
    <m-row icon="flask-conical" hue="amber" label="Developer mode" switch="on"/>
  </m-section>
  <m-section title="Plugins in development">
    <m-row icon="puzzle" hue="indigo" label="Bills" hint="Loaded from a file · reloads when it changes" chev tap/>
    <m-row icon="file-plus" hue="slate" label="Load a plugin" hint="From a file, a link or the clipboard" chev/>
  </m-section>
  <m-section title="Report">
    <m-row icon="copy" hue="slate" label="Copy the report" chev/>
  </m-section>
</m-screen>
<figcaption>Settings › Developer, where you load a plugin you are writing and read what went wrong.</figcaption>
</figure>

## Where the source is

Uplink's source is public. The whole app is published as a snapshot with each release, at github.com/UplinkMessenger/Uplink, buildable as it is. Since December 2026 its parts are repositories of their own under UplinkMessenger, each where that part is written from then on, and the app holds them as it is built:

| Repository | What it is |
|---|---|
| glacier-flutter | Glacier, the kit the screens are drawn with |
| uplink-icons | The app's icon sets |
| uplink-notes | The Markdown editor the Notes page uses |
| uplink-crypto | The message cryptography: sealing, forward secrecy, post-quantum keys, the account's keys |
| uplink-routes | The routes that need no internet: the local network and LoRa radios |
| uplink-voice | The voice and video engine: calls' connections, the microphone's processing, a shared screen's sound, recordings' mixes and pictures |
| uplink-plugin-kit | The plugin file format, its checks, its phrases and the review signature |
| uplink-relay | The relay server |
| uplink-p2p | The Rust core: direct links, Tor and post-quantum keys |
| uplink-voicefx | The voice library in C: noise removal, gain, voice effects |
| uplink-bridges | The Go helpers for other chat networks |
| uplink-keys-extension | The browser extension |
| uplink-docs | These docs and this book |

What stays in the app's own repository is the app itself: its screens, texts, circles and spaces, Settings, the switchboard that picks a route with the relay and Direct routes, and the platforms' native pieces.

The app's design notes for its larger features live in a docs folder in the source: how the network works, forward secrecy, post-quantum encryption, circle relays, starting over with new keys, the Stardust token and more. They are written for maintainers, but they are plain prose, and the best next step for anyone who wants to go deeper than this chapter.

<figure>
<m-screen title="About" back>
  <m-section title="Uplink">
    <m-row icon="ghost" hue="slate" label="Version" value="0.13.43" tap/>
    <m-row icon="sparkles" hue="amber" label="What's new" hint="What the last update brought." chev/>
    <m-row icon="book-open" hue="blue" label="Help and docs" hint="How everything works, step by step, at satellite.im/docs." chev/>
  </m-section>
</m-screen>
<figcaption>Settings › About: the Version row is the one to tap twelve times for developer mode.</figcaption>
</figure>

## How it is tested

The app has a large suite of automated tests, run before every release, covering everything from the bytes of a sealed packet (checked against the Android side so both seal identically) to how screens look: screen tests are held to reference pictures, and the Figma design file of the app is generated from those same pictures, so the design and the app can't quietly drift apart. A test also checks that every language's translation is complete whenever a phrase is added, across the 28 languages the app speaks, four of which (Arabic, Persian, Hebrew and Urdu) are drawn right to left with the whole layout mirrored.

## In short

- Uplink is one Flutter app for six platforms, plus a small Dart relay, a Rust network core, a C voice library, Go bridges for other networks, and a browser extension.
- Every screen asks one object for what it needs; which device answers is what makes a phone, a paired computer and a computer on its own behave differently.
- A message is sealed on your device, chosen a route by the switchboard, carried by a relay that can't read it, and opened only by your friend's devices.
- Calls are set up through the relay and carried by WebRTC, through the relay's call server unless both are friends with Direct on.
- The app's API and the relay's API are documented, with a Postman collection; the app's is off until turned on in developer mode.
- The source is public, in one snapshot repository and thirteen part repositories under UplinkMessenger.
