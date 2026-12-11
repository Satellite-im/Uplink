# 26. Bridges to other chat networks

Uplink can show a person's other chats in the same list as their texts and their Uplink conversations: Signal, WhatsApp, Telegram, Matrix, Messenger, Instagram, Discord, X, Slack, Google Messages, Microsoft Teams and Google Chat. None of them goes through Uplink's relays. Each is reached from the device itself, either by a client built into the app or by a small helper program that runs beside it. This chapter describes those helpers, where their sessions and keys live, what stays end-to-end encrypted and what never was, and how Slack workspaces and Discord servers become places on the rail.

## The shape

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

### Three ways in

Not every network needs a helper. There are three families, depending on what the network allows.

| Family | Networks | How the app reaches them |
|---|---|---|
| Clients built into the app | Telegram, Microsoft Teams, Google Chat (Bluesky and Mastodon built, not yet offered) | The network's own client library or official API, called from the app |
| Linked-device helpers | Signal, WhatsApp, Matrix, Google Messages | A helper that becomes one more device of the account, as Signal Desktop or WhatsApp Web does |
| Browser-session helpers | Messenger, Instagram, Discord, X, Slack | A helper that signs in with the session of a browser already signed in, and then behaves as the website does |

Telegram runs on TDLib, Telegram's own client library, built from source and run inside the app. Teams goes through Microsoft Graph and Google Chat through Google's Chat API, both for work and school accounts only; for those two only a refresh token is kept, and access tokens live in memory.[^1]

The rest of this chapter is about the helpers, since they are the unusual part.

## The helpers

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

### One protocol for all of them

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

### Where they run

| Device | Helpers it carries |
|---|---|
| A Mac | All of them, inside the app bundle |
| An Android phone | All of them, shipped among the app's native libraries and started as separate processes |
| Windows | Google Messages only, as the build scripts stand |
| Linux | None yet |
| iPhone, a browser | None: iOS and browsers don't let an app start a helper program |

### Google Messages and RCS

Google Messages is a special case, because it is how RCS reaches Uplink. The helper pairs with Google Messages on the phone as messages.google.com does, and brings over its conversations whole: RCS and SMS, history, pictures, reactions, and delivered and read marks.

- **On the phone itself**, the helper runs beside the app, kept alive by the notification listener Android keeps running, and what it hears goes into the same store the phone's other texts feed. So everything downstream (the list, Uplink's notifications, replies, a paired computer) works the same, with more in it.
- **On a Mac or a Windows PC**, the computer can pair its own helper. Where a conversation the phone also has turns up from both, it is shown once.

Google Messages allows only one web session at a time. The phone's helper takes it back whenever a computer or messages.google.com takes it, and a computer paired with the phone then defers to the phone's, seeing those conversations through the phone (Part One covers that path).

## Sessions and keys stay on the device

Every helper keeps what it needs in the folder the app gives it, inside the app's own storage on that device:

| Kind of helper | What is kept |
|---|---|
| Browser-session | A session file holding the cookies or token (and, for X, the X Chat keys), readable by the person's user alone |
| Linked-device | A SQLite store of the device's own encryption keys (Signal, WhatsApp, Matrix, Messenger's encrypted chats), readable by the person's user alone |
| All | A log, which never records what a message says at the normal level, and small cached pictures of people and chats |

The app itself keeps each network's chats and the newest 400 messages of each, so the list draws at once. Nothing a helper holds is sent to Uplink's servers.[^4]

> **Key idea.** A bridge's sign-in is a credential to someone else's service. It lives on the device that made it, in a file only the person's user can read, and is used only to talk to that service.

### Signing in once, on every device

The browser-session sign-ins (Messenger, Instagram, Discord, X, Slack, and Google's for Google Messages) can follow a person to their other devices. When a device signs in, or the browser extension captures a sign-in (Chapter 73), the cookies are sealed with a key that only the account's devices can derive from its recovery words, and kept in one slot on the relay. Every other device reads it back as it reaches the relay and, for each network it isn't already signed in to, switches that plugin on and signs in. A device that was off, or whose first try failed, tries again after 5 minutes, 30 minutes, 3 hours and 20 hours. A network switched off on purpose stays off, and one the person signed out of isn't signed in again behind their back.

The linked-device networks don't travel this way. Each device links for itself, since each is a separate device as far as Signal, WhatsApp or Matrix is concerned, with its own keys.

> **Careful.** A shared sign-in is the same browser session used from several places. The network sees one session coming from several devices, which is exactly the kind of thing that can prompt a check or a sign-out.

## What is end-to-end, and what isn't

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

## The warnings are part of the design

Most of these networks don't allow other apps. WhatsApp may suspend or ban accounts it finds using unofficial clients. Discord's terms forbid automating a user account and Discord can disable one that does. Meta may ask for a checkpoint, sign the session out, or restrict the account. X may lock or suspend. A Slack workspace's admins can see the session and sign it out.

So each of these networks is a plugin that is off until switched on, and before anything is asked of the network the app says plainly that the network doesn't allow it, that Uplink signs in as the person, and what the network may do; the person must agree. The same words stand on each network's page in Settings. The documentation's advice for WhatsApp is the right instinct for all of them: only link an account you could live without.

> **Why it's built this way.** These networks are reached the way their own websites reach them, with the person's own session, not with a faked client or a stolen key. Nothing is exposed to the network that a normal browser sign-in doesn't already expose. But the network didn't agree to it, and a person deserves to know that before they risk an account.

## Slack workspaces and Discord servers on the rail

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

## In short

- Other networks are reached from the device, never through Uplink's relays: by clients built into the app (Telegram, Teams, Google Chat), or by one Go helper per network, run beside the app and spoken to in JSON lines.
- Helpers are separate processes built on the mautrix projects' client libraries, which keeps their AGPL code apart from the MIT app and a misbehaving helper contained. A Mac and an Android phone carry them all; Windows carries only Google Messages, and Linux none yet.
- Sessions and device keys stay in the helper's folder on the device, readable only by the person's user; browser-session sign-ins can follow the account to its other devices, sealed so the relay can't read them.
- Where a network is end-to-end encrypted, the helper is a device with its own keys, and the far end of that encryption is now the person's device; where it isn't, the network could always read it.
- Slack workspaces and Discord servers open as circles on the rail, but those helpers haven't yet met a real account. There is no Discord voice: the server-side voice bot was retired.

[^1]: Telegram needs Uplink's own API id from Telegram, one per developer, passed in at build time; a build without it says Telegram isn't in it. Teams and Google Chat ask for new messages on a timer, since neither offers the app a push.
[^2]: Each helper folder carries its own licence and the address where its source is published. The app has been MIT since December 2026; most of the bridges are AGPL because the libraries they're built on are. The public repositories are under github.com/UplinkMessenger.
[^3]: The shared protocol, and each helper's particulars and "Not yet" list, are documented beside the helpers in the bridges' repository.
[^4]: Messenger's helper loads the site afresh with the cookies at each start, as opening messenger.com does, and again every 20 hours, then holds one live connection (and a second for encrypted chats).
