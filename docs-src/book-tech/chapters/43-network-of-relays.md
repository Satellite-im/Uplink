# 15. The network of relays

A single relay is an island: its people reach only each other. Since November 2026, relays can link and pass sealed packets to one another, so two people whose apps use different relays can be friends and write to each other. Uplink's own twenty relays use the same mechanism to behave as one network, and circle relays and public relays hang off it.

This chapter describes how a relay proves who it is, how it learns where someone lives, what crosses a link, and how the pieces are arranged in Uplink's official network.

## The shape of it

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

## Off unless switched on

Linking is the keeper's choice, with three modes.

| Mode | Links with |
|---|---|
| Off (the default) | Nobody. No key is made, no record kept; another relay's hello is refused as a bad hello |
| Open | Any relay that proves its key, except those on a block list |
| List | Only the relays named, by host or by relay name |

Two people on two relays reach each other only where both relays link and neither blocks the other.

## A relay's identity

A relay that links makes a P-256 key pair on first start and keeps it in its data folder, readable only by the relay's own user. Its **relay name** is the first 16 bytes of the SHA-256 of its public key, in hex, exactly as an account's is. It prints the name as it starts, so another keeper can put it on a list.

> **Careful.** The key file is the relay's identity. Lose it and the relay has a new name, and every other relay's list that named it no longer does. A file that can't be read is set aside, never written over.

### The link handshake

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

### Links come and go

A link is opened when first needed, kept while used, and closed after ten minutes idle. A relay that can't be reached is tried again after 5 seconds, then twice as long each time, up to ten minutes. One that refused isn't asked again for ten minutes. A relay holds at most 64 links, except those it is told to keep.

## Home records

A home record is where an account lives, signed by the account.

```
version, account name (16 bytes), public key (33 bytes),
1 to 3 addresses, count, time made, signature
```

The signature covers a fixed phrase, the name, the count, the time, and each address with its length. A relay keeps a record only where the name is the key's, the signature is good, each address is at most 200 printable characters, and the time is no more than five minutes ahead. A record is **good for thirty days** from its time; the app makes the next well before. Of two records for one account, every relay believes the same one: the higher count, then the later time, then the greater signature byte by byte.

An address is either a public relay's hub or a relay hosted inside someone's app, reached through the public relay it stays linked to.

> **Why it's built this way.** The thirty-day life means a relay someone left can't speak for them by an old record, however long ago the newer one was forgotten. The count means moving is just signing a record with the next number.

Records are handed over by apps as they sign in (their own, and friends' so the relay can route to them). A relay answers a question about where someone lives only for the asker's own record; nobody is told where anyone else lives, except over a link, or alongside a username they chose to be found by. Records are checked in a deliberate order: shape and time first, then the giver's allowance, then everyone's, and only then the signature, the expensive part.

## What crosses a link

| Message | What it does |
|---|---|
| Kind 5: to someone, from someone, sealed packet | Pass a packet to a person who lives on the receiving relay |
| Kind 6: the same, naming a relay | Pass a packet to someone on a relay that stays linked to the receiver |
| Home record | Whom the sender speaks for, or where someone lives |
| Who-is | Ask the other relay who holds a username there |
| Ping | Keep a link alive and time it (sixty a minute at most) |

### How a packet crosses

1. Ana's app sends a packet to Ben. Ben isn't connected to Ana's relay.
2. Ana's relay finds Ben's home record naming relay B, and passes the packet over its link to B, after first giving B Ana's record.
3. B checks that Ana's record names the relay that sent it. **A relay speaks only for its own people**: a packet whose sender has no record naming the sending relay is refused, and the sender's relay gives the record and tries once more.
4. B hands the packet to Ben's connected devices or holds it in his mailbox, exactly as for one of its own, under the same limits. It does this only for someone who has actually signed in there: a made-up name gets a refusal.
5. Ana's app is told the packet was taken by Ben's relay. Whether Ben was connected is not said across relays.

If Ben's record names a third relay, B doesn't forward. It returns the record and says *moved*, and Ana's relay routes the packet there itself, once.

### When the other relay is down

The packet waits on the sender's relay, and the sender is told it is waiting.

| Waiting for other relays | Limit |
|---|---|
| For one relay | 2,000 packets or 16 MB, seven days |
| For all relays together | 32 MB (a quarter at most for what other relays asked to be kept) |
| For one sender, or one recipient | 200 packets or 1 MB |
| For an address never once reached | A minute or two, then senders are told it can't be reached |

What waits for another relay lives in memory; a restart loses it, and apps resend.

## Uplink's official network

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

### Kept links

A relay can be told to stay linked to certain relays all the time. Each is dialled as the relay starts and whenever its link drops, never closed for being idle, and pinged. The official relays keep each other; a downloaded relay with Uplink's standard settings keeps a link to the Seattle relay, so the link is there before the first message.

### One network, not twenty islands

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

## Moves to new keys

When someone starts over with a new identity because they fear a device was copied, the old identity signs a move statement countersigned by the new key (Part Two covers why and how). A relay that takes a move tells every linked relay as it changes, and each relay newly linked gets the last month's moves. A packet passed on for the retired identity is refused, and its sender told where they went. Relays that keep each other believe each other's whole view of a contested move; any other relay is believed only in the signed statements themselves.

## Circle relays and public relays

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

## Hops and onion addresses

A relay can carry an app's connection on to another relay, so the far relay sees the near relay's address, not the device's. The app speaks TLS to the far relay inside the hop, so the hop sees an address, a destination, timing and volume, never content. A hop goes only to the relays its keeper names, only on port 443, and only to public addresses; it is never a way into the relay's own network or a general proxy. A relay can also announce an onion address, so an app using Tor reaches it without leaving Tor. Part Two covers what each of these protects against.

## In short

- Relays link only where their keepers allow; each proves its key over the exact address it was dialled at.
- Where someone lives is decided by a home record they signed, good for thirty days; a relay speaks only for its own people, and a packet crosses one link at most.
- Uplink's twenty official relays keep each other linked, carry connections and mailboxes near the person, and keep usernames and rooms on the main server.
- Circle and public relays add storage, history copies and hops from members' own machines, reached only through others, never directly.
- Community relays can befriend people across the network, but their circles, names and presence stay their own.

[^1]: The nearest relay became the default in app version 0.13.26. The status page is at each relay's address under /mesh, readable by anyone.
[^2]: The link rule was added after two devices on the same near relay stopped seeing each other's messages in a circle: two kept links existed between the near relay and the main server, and words went over whichever was newest.
[^3]: On a big drive a circle relay stops keeping history at 100 GB and held DMs at 50 GB, and gives the rest of a share to the circle's files. A circle relay's share is added to the limit each of its circle's Files spaces already has on the official relays.
