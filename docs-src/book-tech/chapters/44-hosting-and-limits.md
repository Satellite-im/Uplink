# 16. Running a relay, and keeping it standing

Anyone can run a relay and point their app at it. This chapter covers what that takes, what a relay of your own reaches and what it doesn't, and then the other side of being open to anyone: the limits that keep one person from wearing a relay down for everyone else, how abuse is handled when the server can't read what it carries, and the relay's small part in rewards, the VPN and the chain.

## The shape of a deployment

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

### Three ways to run it

| Way | What you get |
|---|---|
| A container | An image with nothing but the program, the C library and certificates, running as a non-root user, its state in one volume. Published for x64 and arm64. A Compose file adds Caddy for TLS and, optionally, coturn for calls |
| A service | The executable for Linux on x64 or arm64 with a checksum, installed under its own user with no shell, run by systemd with a strict file-system policy, writing only to its data folder |
| Built yourself | One compile command with Dart 3.11 or later; the build fetches nothing beyond Dart itself |

> **Tip.** Nothing in the settings file is required. With no file at all the relay runs the hub, pairing channels, Files and invite words. The sample file sets three things you should keep: your relay's own public address, an empty list of admin usernames (the built-in default is someone else's), and the Marketplace switched off (apps never read a community relay's Marketplace).

### Joining the network on first start

A relay started with no arguments, no settings file and nothing in its environment writes a settings file with Uplink's standard values, so a downloaded relay joins the network as it is. The same file can be written deliberately with an *init* command that takes the relay's public host name.

| Standard setting | Effect |
|---|---|
| Linking in list mode, with Uplink's official relays as the list | Friends on any official relay reach your relay's people, and yours reach them; no other relay links |
| A kept link to the Seattle relay | The link exists before the first message |
| The backlog kept on disk | A restart loses no held packets |
| Your public hub address (once given) | Other relays can dial you to check your key, and people add your relay in the app by it |

### Pointing apps at it

Each person types the relay's address in the app's relay settings. The app connects, waits for the hub's hello, and if an Uplink relay doesn't answer, nothing changes and it says why. If one does, it explains what moving means before switching, and a single row switches back to Uplink's relays.

## What a relay of your own reaches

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

### What the keeper can see

The same as any relay's keeper: which identities talk to which, when and how much, and with linking on, which of its people talk to people on which other relay. Never what. With the backlog on disk, that metadata survives restarts for up to a month.

## Optional parts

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

### A relay without a server

There is a lighter way to help: a **circle relay**, run from the app, a menu-bar app on a Mac, or a headless service on a Linux box or NAS. It is the same hub with a disk budget, upload and download caps, a monthly total, and a set of circles to serve (Chapter 43). It never takes more than its host chose; within 5% of a full drive it stops taking new files. It needs no open port: a headless one prints a pairing code, and is then managed from the app on another device, with every request signed by a paired device and carried through Uplink's relays.

> **Not yet.** A circle relay with a window of its own exists on the Mac; on Windows and Linux it runs inside the app or headless, not yet as its own windowed app. Hosting isn't offered on an iPhone or in a browser.

## Limits

A relay accepts connections from anyone who can make a key, and keys are free. Every allowance is therefore built so that no one party can use up a shared one, and so that people who have been around a while always have room.

### The shape of the rules

- **Counted by place, not just by key.** A place is an IPv4 address, or the first 48 bits of an IPv6 address. Many installs from one place share that place's allowance.
- **Established people are protected.** An install that has held a username here, or given its own home record here, for two days, as the relay saw it, is established. New installs share half of several allowances among all of them; the rest is always there for the established.
- **Cheap checks first.** A message's shape is checked before anything is counted, and a signature (the expensive part) last.
- **Memory is bounded everywhere.** Every table that strangers can grow has a ceiling and an eviction rule.

### The main numbers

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

### Between relays

| What | Default |
|---|---|
| Packets one linked relay may pass in a minute | 1,200 |
| Bytes one linked relay may pass in a day | 512 MB |
| Usernames one linked relay may ask after in an hour | 600 |
| An install's share across relays | A quarter of the minute's packets, an eighth of the day's bytes |
| New relays one install may make this relay dial | 8 an hour |
| Strangers' relay hellos | 30 a minute shared; a checked relay has its own 30 |

A linked relay's limits are counted by the address this relay checked it at, so a relay can't get more by making new keys. A relay told it is over its limit backs off 15 seconds, doubling each time to an hour, then sends one packet to test before the rest.

### Dialling out safely

Addresses a relay dials come from other people: a home record, a username typed after an `@`, an address another relay claims. Before anything is dialled, an address must be `wss://` on port 443 with a path ending in the hub, and **every** address its name resolves to must be public: not loopback, private, link-local, carrier NAT, documentation or reserved, nor an IPv4 address of those kinds written as IPv6. The connection goes to the address that was checked, never looked up a second time, with TLS still verifying the name. Only a successful upgrade is accepted, never a redirect, and all of it within ten seconds. The link-preview fetcher and the hop follow the same rule.

> **Why it's built this way.** A server that dials addresses strangers give it is a classic way into the server's own network. Resolving once, checking every answer and connecting to exactly what was checked closes the gap between check and use.

## Abuse and spam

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

## Rewards for running a relay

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

## The VPN and the chain, briefly

Both are covered elsewhere; here is only the relay's share.

- **The VPN's authority** can run inside a relay. It decides who may connect and how much they have: an account at least a week old, one wallet to an account, 5 GB a month free at 20 Mbit/s, each node at most 100 connections at once and 1 TB a month, and more bought with Stardust, up to 100 GB per wallet in 30 days. The WireGuard nodes are a separate program on separate addresses, meeting the authority only through signed messages, so they can move off the relays. Neither keeps where anyone goes, only bytes per lease. Part Three covers the tunnel.
- **Passed on for the app.** A wallet's questions to a chain's public servers, and the app's usage events, go through the relay so those services see the relay's address, not the device's. Each goes only to the services named, with nothing of the asker's attached, and nothing is kept or logged.
- **The chain features** (on-chain usernames, Stardust's bridge, paid circles) each have a relay side that is off unless configured, and live on Monad's test network. Part Six covers them.

## In short

- A relay runs behind a TLS proxy as one unprivileged executable, by container, service or a build of your own, and joins the network with standard settings on first start.
- A relay of your own reaches friends across the network, but circles, calls, usernames and accounts stay on it.
- Every allowance is counted by place and identity, protects established people, and checks cheap things before expensive ones.
- Abuse defences are structural, because the relay can't read content: proven senders, bounded tables, retired identities, blocked relays.
- Relay rewards are paid for real carriage for real people, held 30 days, on a test network; their remaining weakness is the cost of aged, verified accounts.

[^1]: The full list of what moves and what doesn't is on the self-hosting page of the docs, which also explains add-me links and invite words across relays.
