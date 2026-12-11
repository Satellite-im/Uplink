# 14. Rooms, presence and the backlog

The hub does three kinds of work for people. It passes a sealed packet from one identity to another, holding it if they are away. It runs **rooms**, shared places that circles, spaces, group chats and calls are built on. And it tracks **presence**, who is here and who is not, for people who asked to be told. This chapter takes each in turn, then the wake-ups the hub sends when something is held for a closed app.

## The packet kinds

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

## Holding for people who are away

When none of the recipient's devices is connected, the hub holds the packet in their **mailbox** and answers *here: false*. The next time a device of theirs signs in, what is held is handed over in order.

| Limit | Value |
|---|---|
| Packets in one person's mailbox | 2,000 |
| Bytes in one person's mailbox | 8 MB |
| Held for everyone together | 1 GB, each packet counted with 256 bytes for the cost of holding it |
| Longest a packet is held | 30 days |

These numbers are recent. Until December 2026 a mailbox was 200 packets, a megabyte and a week, and a busy account's own copies (an account's devices sending each other what they sent) filled it. The month-long backlog was raised deliberately, so devices that were off for a while can be brought back into step from the relay alone.[^1]

### Handing over at the reader's pace

A room's month of history, or a full mailbox, can be megabytes. Written in one go, that would sit in the relay's memory waiting for a slow phone to read it. So the hub hands over a piece at a time, only while less than 256 KB waits for that connection and the shared budget has room. Anything said live meanwhile waits behind the hand-over, in order, so nothing overtakes what is being handed over: a deletion never arrives before the message it deletes.

If the connection closes part way, whatever it wasn't handed is put back in the mailbox at once, before the same device's next connection can ask for it.

## Waking a closed app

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

## Rooms

A room is the hub's one shared primitive. A circle's spaces, a group chat, a voice channel and a call are all rooms.

### What a room is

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

### What a room keeps

A packet of kind 3 or 4 is kept as well as delivered, sealed exactly as it came. A space's words, deletions, roster, description and reactions are sent this way, so a phone that was closed sees what it missed when it next joins.

| Limit | Value |
|---|---|
| Packets kept per room | 5,000 |
| Bytes kept per room | 32 MB |
| Oldest kept | 30 days |
| All rooms together | 2 GB |
| Rooms at once | 50,000 |

Like the mailbox limits, these were raised in December 2026 from 300 packets and a week, which a busy space's reactions and edits overran in a day.

### How big a room can be

Until December 2026 a room took at most 64 members. The cap came from the app, not the hub: when someone joined, every member already there introduced themselves to the whole room. Each join cost the room's size squared in packets. A load test with 4,000 accounts in one circle found 64 online in its chat and no more.

The fix changed who an introduction goes to. A new packet kind, 9, carries a packet to one member of the room alone, delivered to them exactly as an ordinary room packet would be, so their app reads it as it always has. A newcomer is now greeted once by each member, directly, rather than everyone telling everyone.

| An app that... | May join a room of up to |
|---|---|
| Greets newcomers to the whole room (every build before the change) | 64 |
| Greets newcomers alone (says so when signing in) | 500 by default |

The higher ceiling is a relay setting, never below 64.[^2]

> **Why it's built this way.** The hub can't see what a greeting is, so it can't throttle greetings. What it can do is offer a cheaper way to send one and admit bigger rooms only to apps that use it. Old apps keep working in rooms below 64, and the cost of a message in a room is still bounded: it is written once for each device present.

### Read-only and admins-only rooms

A circle's announcement space must not let any member post. The hub enforces this without knowing anything about circles:

1. The room's name is derived from the circle owner's public key. A join must carry that key and what the name was made from, and the hub checks they produce the name. A room of the same name without this proof is a different room.
2. Only the owner and the admins the owner signed may post. The admin list is the circle's own, signed by the owner with a generation number; any member may hand it over, and the hub keeps the highest generation it has seen.
3. Anything anyone else would have kept is refused. Anything else they send goes only to the writers, so a modified app can't put words in front of the other members.
4. Reactions are the exception: anyone may react, since a packet of 512 bytes carries no post the apps would show.

An admins-only room goes one step further: only those on the signed list may join at all.

### Looking without joining

A device can **look** at a room, with its token, and be told who is in it now and as that changes, without joining. This is how a voice channel shows who is talking before you jump in. A connection may look at up to 200 rooms.

### The call relay

A call's sound and picture never pass through the hub; WebRTC carries them between devices, end-to-end encrypted with DTLS-SRTP. Where two devices can't reach each other directly, they fall back on a TURN server (coturn) beside the relay. The hub hands each device that joins a room a username and password for it, made with coturn's shared-secret scheme: the username is an expiry time and the identity, the password an HMAC-SHA1 of the username under a secret only the hub and coturn share. They work for 24 hours and say nothing about the room.[^3]

## Presence

A connection may **watch** up to 500 identities and be told when each comes, goes, puts the app away and comes back, with when they were last seen. A person may also choose how they appear: online, busy or invisible. Invisible is shown to watchers as gone, and their last-seen time doesn't move on while they are.

Presence lives in memory only, for at most 200,000 identities' last-seen times, so a restart forgets when anyone was last seen.

> **Note.** Presence is metadata in its purest form: a watcher learns when someone uses the app. The hub tells it only to connections that know the identity to ask about, and invisible mode is honoured on the relay, not just in the app.

## In short

- Everything between people is a sealed packet whose first byte says only how to route it; the hub stamps the sender and never reads the rest.
- Mailboxes hold up to 2,000 packets or 8 MB per person for 30 days, and are handed over at the reader's pace, in order.
- Rooms are a name and a token from the members' key; they keep 5,000 packets or 32 MB for 30 days, and admit 500 members for apps that greet newcomers one to one.
- Read-only rooms are enforced by the hub with the owner's key and a signed admin list, without the hub knowing what a circle is.
- An iPhone is woken by a content-free push at most once a minute; an Android phone looks for itself.

[^1]: The relay's own README still says "the last week" in one place; the code holds packets for 30 days, and the code wins.
[^2]: The setting's default is 500, and it is a ceiling, not a target: each message in a room is written once per device present, so a room of 500 makes one message cost 500 writes.
[^3]: Without the shared secret, no credentials are handed out and calls connect only where the devices can reach each other directly.
