# 13. The relay program

A relay is one program. It is written in Dart, like the app, and it uses nothing beyond Dart's own standard library: no web framework, no database, no cryptography package. The few primitives it needs (SHA-256, P-256 signature checks, the hashing and signature recovery Ethereum uses, a WebSocket handshake) are written into it and tested against published vectors. Compiled, it is a single executable of a few megabytes that runs anywhere Dart can target.

That choice shapes everything else in this chapter. A relay has a small surface, starts in a moment, and can be audited without first auditing a dependency tree. It also means every limit, every file it writes and every message it answers is in one place.

## The shape of it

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

### Everything off unless switched on

A relay started with no settings at all runs the hub, the pairing channels, Files and circle invite words, with their defaults. Everything else is off until its keeper turns it on: talking to other relays, keeping the backlog on disk, push notifications, a TURN server for calls, phone-number checks, the VPN, rewards, the onion address. Each one, switched off, does nothing at all: no key is made, no file written, and the hello the hub sends says nothing about it.

The settings come from a plain file of `NAME=value` lines, with the process environment taking precedence over the file. A relay started with no arguments, no file and nothing in the environment writes that file with Uplink's standard settings, so a downloaded relay joins the network as it is (Chapter 44).

> **Why it's built this way.** A server that is open to anyone who can generate a key pair is attacked by anyone who can generate a key pair. Every feature is a surface, so a feature nobody asked for should not exist on that server. The off switch is complete rather than cosmetic: off really means absent.

### One mistake never ends it

An error that nothing else caught is written as one line to standard error, and the relay carries on. This was not always so: in its first weeks one request's unexpected input could end the process, and with it every connection to the hub. A review in November 2026 changed it, and each service still guards its own work. Only a mistake in how the relay was started (a port already in use, a malformed option) still stops it, before it has begun listening.

## The doors

Every WebSocket the relay takes passes through what the code calls a door: a guard placed in front of Dart's own WebSocket parser. Dart's parser holds a whole message in memory before anything can see how long it is, and will keep reading a frame that claims to be a terabyte long. So the relay performs the WebSocket upgrade itself, as the standard (RFC 6455) describes, and reads the header of every frame before the parser sees it. A message that would be longer than the door allows ends the connection before a byte of it is held.

| Door | Longest message |
|---|---|
| The first message at any door (the hello) | 16 KB |
| The hub | 1 MB |
| A phone-and-computer pairing channel | 1 MB and 64 KB |
| A link this relay dialled to another relay | 128 KB |

On top of length, no message may come in more than 1,024 pieces, no control frame may carry more than 125 bytes, and no frame may use the bits an extension would use. Compression is off at every door.[^1]

### One budget for every connection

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

## Signing in to the hub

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

### Bound to the host that was dialled

The first form of the signature covered only a fixed phrase and the hub's number. That left a hole: a relay an app was pointed at, or merely asked a username of, could relay the number from the app's own relay, collect the signature and sign in there as the app. The second form binds the signature to the host the app dialled:

```
signed: "ghost-hub v2 " | length of host (1 byte) | host | the hub's number (32)
```

A hub that knows the names it is reached at says so in its hello, and takes a v2 signature only for one of those names. More importantly, once a key has signed in with v2, that hub takes no older-style signature from it again: a signature made anywhere else is worth nothing there.[^2]

The list of keys that have signed in this way is itself something an attacker could try to flood, so it is bounded: at most 200,000 kept, a key that has held a username for two days kept longest, and at most 30 new keys an hour from one network place (an IPv4 address, or the first 48 bits of an IPv6 one) and 5,000 an hour in all.

> **Careful.** Binding sign-ins is switched on by listing the relay's host names. An app that dialled a name not on the list is refused and does not fall back, and a name must stay registered to its keeper for as long as it is listed. Turning the list on is a one-way door for each account: from its first bound sign-in, older builds of that account are refused and told to update.

### Up to eight devices, one name

An account's devices all sign in as the same identity. The hub keeps up to eight connections per name; a reconnect from the same device takes its own place, and past eight the longest-connected goes. Packets to that name go to every connected device, except the one that sent them when an account writes to itself.

### A closed app's look

An app that is closed can sign in just to ask whether anything is waiting. This is a **look**: the hub answers with a count and whether another device of the account is connected, hands nothing over, takes nothing, and closes the connection. Android's background check uses it. A packet marked quiet (a profile change, a status, a read receipt) doesn't count towards the number, so a phone is not told it has a message when nobody wrote one.

## The pairing channels

Older than the hub is a much simpler service: a channel between a phone and the computer paired with it, for when the two are on different networks. A channel is named by 32 hex digits and guarded by a token of 64, both derived by the two devices from a key only they hold. The first to name a channel sets its token; from then on only holders of it get in, one phone and one computer at a time.

What one end sends goes to the other as it is. Nothing is held: with the other end away, the frame is dropped and its sender told. The relay keeps, for each channel, the SHA-256 of its token and the day it was last used. A channel goes when either end unpairs, or after ninety days unused; one made only for pairing lives ten minutes and is never written to disk.

## What it keeps, and for how long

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

### The backlog on disk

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

## In short

- A relay is one dependency-free Dart program behind a TLS-terminating web server, with every optional feature truly absent until switched on.
- Every connection passes a guard that refuses an over-long message before holding it, and all connections share one memory budget judged by cost, not content.
- Signing in is proving a P-256 key; the newer signature is bound to the host dialled, so it can't be replayed at another relay.
- Packets for people away are kept up to 30 days, in memory or also in a crash-safe append-only log on disk.
- What the relay keeps is sealed or hashed; what it can see is who talks to whom and when.

[^1]: The longest message an app legitimately sends the hub is a watch list of 5,000 keys, about 340 KB; the 1 MB ceiling leaves room for that and for a 256 KB sealed blob.
[^2]: An older app keeps signing the first way and keeps working for any account none of whose devices has yet signed in the newer way. An app refused for this within the hour is answered two minutes late, with at most 1,000 such answers waiting, so old builds retrying every half minute come back only a few times an hour.
[^3]: Measured on the relay's own benchmark: keeping the backlog on disk costs about 5 microseconds more per held packet, and about 2 milliseconds per megabyte written.
