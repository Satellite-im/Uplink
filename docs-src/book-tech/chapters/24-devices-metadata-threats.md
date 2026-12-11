# 8. Devices, recovery, metadata and the threat model

The seal is strong; the edges are where security is usually lost. This chapter is about those edges: keys kept on a device, the app lock, noticing that a device has been copied, starting over with new keys when it has, hiding your network address with Tor or a second relay, what every party in the system can still see, and a plain threat model with the gaps that remain.

## The shape of it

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

## Keys at rest

| Platform | Where secrets are kept |
|---|---|
| iPhone, Mac | the Keychain |
| Android | the app's protected vault, backed by the Android Keystore |
| Windows | files in the person's own AppData folder |
| Linux, and a Mac build without Keychain access | files readable by the person's account alone (folder closed to others, each secret file closed too) |

Secrets here means the recovery words, the identity key, the password's derived key (so the backup can be re-sealed without asking for the password again), forward-secrecy prekeys with their ML-KEM seeds, circle inboxes and epoch keys, and the app lock's record. Prekeys and inboxes are never in the account backup.

> **Careful.** On Windows and Linux the secrets are protected by the operating system's file permissions, not by a hardware-backed store. Anyone who can read your account's files can read them. Full-disk encryption and a locked screen matter more there.

Message history is a different matter. It is kept readable on the device, because you need to read it. Forward secrecy protects traffic that was recorded, not what is stored.

## The app lock

The app lock is a PIN of four to eight digits, with the device's fingerprint or face in its place if the person turns that on.

- **The PIN is never stored.** Only a salted Argon2id hash of it (19 MiB, 2 passes) is kept, in the device's secret store, and compared in constant time.
- **Lock after**: at once, or after 1 minute, 5 minutes or an hour away. On a computer a window merely behind another counts as away, but locks no sooner than 10 seconds, so a file chooser or fingerprint prompt doesn't lock it.
- **Wrong tries**: the first four are free; then waits of 30 seconds, 1 minute, 5 minutes, 15 minutes, and an hour from the ninth. The count survives closing the app, and a clock set back can't make a wait longer than it earned.
- **While locked**, notifications say only "New message", and on Android the app switcher shows nothing and screenshots are off. A friend's call can still be answered.
- **It also guards** signing a new device in from your phone, and starting over with new keys.

> **Key idea.** The lock is a door on the screens, nothing more. Nothing is sealed under the PIN. A four-digit PIN can be guessed by anyone holding its hash and the time to try every one; the hash only makes each guess slow. Against someone who can read the device's files, rely on the device's own lock and disk encryption.

Forgetting the PIN means deleting what the app keeps on that device and signing in again with your words or password. Nobody can reset it.

## Noticing a copied device

Every device of an account holds the words and the identity key. Whoever copies one can sign in to the relay as one more device of the identity, under a device name they make up, and friends will seal to the prekeys it offers. Two checks make that visible.

### A device that isn't on your list

The account keeps a list of its devices on the relay, each with its name on the relay. Copies between your own devices carry each sender's prekey under that same name. So every 30 minutes, each device that holds the words compares the two, and warns of a device that:

1. isn't on the list, isn't the computer paired to this phone, and wasn't marked as yours;
2. was first heard from at least 6 hours ago (a device signing in lists itself well before then);
3. has offered a newer prekey since, so it is still in use.

The warning is a notification on Android, a row in Settings › Me, and a "Not on your list" section with "It's mine" to clear it.

### A friend's new device

To read anything a friend sends, a copied device must offer that friend a prekey under its own device name. So each app remembers the device names every friend's account has used (up to 24 per account), and when a new one appears, puts a quiet line in that friend's conversation: their account has a new device. It stays quiet for the first day after first hearing from an account, folds several new devices in a day into one line, and holds back for devices that look like an old build updating or a restore from backup.

| Check | Sees a copy that | Misses a copy that |
|---|---|---|
| Your own list | sends copies to its own account | never writes to its own account |
| A friend's new device | talks to that friend | only reads what the relay holds, or keeps the victim's own device name |

> **Not yet.** Only the relay knows every device signed in under an identity. Relays now note devices missing from their account's list in their logs, but refuse nothing yet; telling the account's devices, and then refusing unlisted ones, are later relay changes.

## Starting over with new keys

### Why only a new identity heals

The words, the identity key and the backups together are the whole account. A copier has all three. Anything the person can sign, the copier can sign too, so nothing done with the same identity shuts them out. The only cure is **new words, a new identity made from them, and a signed statement that the old identity is retired in favour of the new**, carried to everyone who knew the old one. As with Signal's and WhatsApp's re-registration, this heals the future, not the past.

### The move statement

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

### The flow

1. On a device the person trusts, Settings › Security › "I think a device of mine was copied". The device's lock and the current password are asked for.
2. **New words**, shown and confirmed; a **new identity** made from them (never the device's current key), and a new account address.
3. **A new password**, required: the old one may have been read on the copied device.
4. **Every derived key changes** with the words, and every per-device secret is made fresh: prekeys, circle inbox, device id.
5. The move goes to the **relay first**, before any device or friend is told, so the relay hears it before anything the thief could learn it from.
6. The relay links the old account to the new with a record signed by both account keys, keeps only a tombstone of the old account, and deletes its sealed backups and device list.
7. **Friends** get the statement (in the clear, since they can't open anything from the new identity until they learn its key from it). **Circles** get it in each room. A circle the old key owns is first handed to the new owner, then the old identity is banned, which makes a new epoch key boxed to everyone but the copier's inbox.
8. **Paired computers** are forgotten and must be paired again. **My files** are copied to a new drive under the new keys and removed from the old.
9. Once every step is done, the old words and identity are deleted. Each step is retried until it succeeds, and history on the device is kept.

### What the relay does

- Refuses the old identity's sign-in, with the move, and closes every connection it has. **This is what shuts out a ghost device**: the relay never checked the account's list, but it does check the identity, and the identity is now dead.
- Keeps nothing for the old identity, drops what it held, and tells anyone writing to it that it moved.
- Moves the username, its claimed day, linked handles and verified number at once; souls, badges, items and reward claims only after 24 hours with no contest.
- Passes the move to other relays by federation.

### Racing the thief

The thief sees the move and can make one of their own. Three things are set against that: the relay keeps the **first** valid move per identity; a move made from a device on the account's list ranks ahead of one from an unlisted device; and for **24 hours** any other listed device can press "This wasn't me", which marks the move contested at the relay. A contest is settled by people: each friend compares a safety number and picks.

> **Careful.** If the thief moves first and the person never contests, the thief keeps the friends' trust going forward, just as with a phone thief re-registering a number. The person's own later move will show to every friend as contested rather than be lost silently.

### Where it stands

The read side (every build checks and follows moves), the relay side (on every official relay) and the write side are built, and starting over is offered to everyone since 7 December 2026.[^1]

> **Not yet.** Some parts of the design are left for later: no friend request is sent automatically to friends on builds too old to read a move; Files spaces outside circles aren't offered a fresh space and copy; friends by phone number aren't sent a new SMS key; and friends aren't asked to vouch again.

## Hiding your address

The relay sees your device's network address, as any server you connect to does. "Mask my IP address" keeps it from the people you talk to (every call through the relay, direct links only through helpers). Two further ways hide it from the relay itself.

```
  Through another relay              Through Tor
  device --TLS--> hop relay          device --> Arti (in the app) --> Tor circuits
          (sees your address,                 one circuit per service
           not the content)                    .onion relays reached inside Tor
          ----> your relay
          (sees the hop's address)
```

### Through another relay

The app's connections to its relay go through a second relay, the **hop**, with TLS to your relay inside, so the hop sees your address and which relay you reached, never what you say. Your relay sees the hop's address. A hop goes only to relays on its keeper's list, only on port 443, only to public addresses, and reads, keeps and logs nothing. A second hop can be added so no single relay sees both your address and your relay.

> **Tip.** A hop hides something only if someone other than your relay's keeper runs it. Choose a hop relay run by a different person or organisation.

### Through Tor

Every connection the app itself makes goes through Tor, using **Arti**, the Tor Project's own Tor in Rust, built into the app's core. Arti runs behind a SOCKS5 proxy on the device's loopback, started only when chosen. Names are resolved at the far end of Tor, never on the device. Each service gets circuits of its own (isolation by the host being reached), so no exit can tie two services together. A relay with an onion address is reached as an onion service, so the connection never leaves Tor.

Tor is in the Android, Mac, Windows and Linux builds, not an iPhone or a browser.

### What neither way carries

- **Nothing goes around.** While a way is chosen but not working, nothing it would carry goes straight in its place: the app waits.
- **Call media** still goes to the relay's TURN server, which sees your address for a call it carries; Tor carries TCP streams, not live sound. Direct is off while either way is on.
- **App updates** on a computer download directly, never through Tor or a hop; they are checked against a signature, not trusted on the server's word.
- **Other networks' chats** and **push notifications** go as those networks and the system send them.

## What each party can see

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

## The threat model

### Who it defends against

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

### What it doesn't defend against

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

## In short

- Secrets live in the platform's secret store, or behind file permissions on Windows and Linux; history is readable when the device is unlocked.
- The app lock is an Argon2id-checked PIN guarding the screens, not encryption.
- Your devices and your friends' warn of a device that may be a copy; starting over with new keys is the only cure, and it is live.
- Tor (Arti) or a hop relay hides your address from the relay; call media and updates still go directly.
- The relay sees metadata but no content; the chain sees usernames and transfers; known gaps are listed, not hidden.

[^1]: The design is in the repository's compromise recovery note. It was built in stages: safety numbers for friends by username, then reading moves, then the relay's side, then the flow itself.
