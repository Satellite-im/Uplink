# 18. Spaces, rosters and the chat

A space is where everything in the SDK happens. This chapter covers what a space is made of, how its link carries everything needed to join it, how its chat works when there is no server keeping the conversation, and how a signed roster decides who may do what, including the `comment` permission that turns a space into a leader's feed.

## The shape of a space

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

### Owner, kind and relay

Three more things describe a space:

- **The owner**, a public key. Its signature, or that of an admin it named, is what makes a roster believed. A space can have no owner, in which case everyone is a member and nobody can moderate.
- **The kind**: text (a chat; the SDK's default), voice (a call with a chat beside it), files (shared files with a chat beside them) or open (a floor people walk around). With the SDK today, every kind is reached through its chat; a files space's roles also carry the two file permissions.
- **The relay**, only when the space lives on a relay other than Uplink's own.

### The link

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

## The chat without a server

There is no Uplink server that stores a space's conversation. The chat is a set of devices in one room on a relay, each sealing what it says with the space's key and each keeping its own copy of what it has heard. The relay helps in two ways: it keeps a room's newest kept packets for latecomers, and it says who came and went.

### What gets said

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

### Joining and catching up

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

## The roster: signed roles, enforced by every reader

The relay checks nothing about who may write. A space's rules live in one document, its **roster**, and every device enforces it on what it hears.

### What a roster holds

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

### When a roster is believed

A device takes a roster only when all of these hold:

1. Its owner is the owner the space's link names.
2. Its version is higher than the one held.
3. The signer's public key hashes to the signer's id, and the signature verifies over the roster's exact bytes.
4. The signer may manage the space: the owner, or an admin whose admin grant carries the owner's valid signature.
5. Every admin it names has such a grant, so nobody can make themselves an admin by writing it in.
6. It does not ban or mute the owner, and its newcomer role exists and is not Admin.

> **Key idea.** Because the owner's public key is in the link and every admin's standing is the owner's own signature, any device can check any roster with nothing but the link. A relay cannot forge one, and neither can a member.

### How the rules are applied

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

### Keeping the roster findable

A newcomer learns the roster from the relay's kept packets or from someone present. In a busy space the roster can fall out of the relay's newest 300, and a newcomer alone in the room would not know who the moderators are. A **keeper** fixes this: a program that stays in the space, answers history requests, and says the same signed roster again now and then. Re-sending it changes nothing, since it is the same signed document. The command line's keeper does this after every 150 messages, edits or deletions, or every six hours, whichever comes first. Libraries can also open a space with a roster saved from before, which is believed if the owner's signature checks out.[^6]

## The `comment` permission and the leader's feed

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

## In short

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
