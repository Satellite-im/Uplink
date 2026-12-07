# Starting over with new keys: recovering from a copied device

Matt, 2026-12-05, of the gap "Keys heal after a device is broken into" (the comparison table on the site,
`site/index.html`): items A, B and D of the plan close what a copier who only records traffic can read, and make a
ghost device visible. Item C, the full recovery, "gets designed separately". This file is that design: what a person
does when they think a device of theirs was copied, what changes for them, their friends, their circles, the relay and
their files, how a thief who races them is handled, what older builds see, and how it ships. Stage 0 (safety numbers)
and stage 1 (the read side) are built, stage 2 (the relay) is on every official relay, and stage 3 (the write side) is
built; `Recovery.on` turned on for everyone 2026-12-07 (stage 4); see "What stage 1 built" and after at the end.

Code it touches: `lib/account/account.dart` (words, identity, the account's list), `lib/account/handover.dart` (a new
device signed in by QR), `lib/friends/handover.dart` and `lib/desktop/link/` (the paired computer),
`lib/friends/buddies.dart` (friends by id and key), `lib/circles/circles.dart` and `lib/circles/circle_keys.dart`
(`carryOver`, `sameAs`, epochs and inboxes), `lib/net/forward_secrecy.dart` (prekeys), `lib/files/drive.dart` and
`lib/me/me.dart` (`mineKey`), `lib/account/strangers.dart` and `lib/friends/friend_devices.dart` (A1, A2),
`relay/lib/hub.dart` (the hello), `relay/lib/accounts.dart` (accounts), `relay/lib/handles.dart` (usernames),
`lib/net/home_record.dart` and the relay's federation (where an account lives).

## Why only a new identity heals

Every device of an account holds three things that together are the whole account:

- **the recovery words** (`account_words` in the secure store, `Account._words`), from which come the account's
  secp256k1 key and address (`Account._keysOf`), the key the account's devices seal copies to each other with
  (`Me.mineKeyOf`, "ghost mine v1"), the cURL key (`Me.curlKeyOf`), the "My files" drive's seed and signer
  (`Drive.seedOf`, `Drive.keysOf`), the seed of files sent to friends (`FileCard.seedOf`), and, for an account made
  on a fresh install, the identity itself (`AccountCrypto.identityOf`, mode `seed`);
- **the identity key** (P-256, kept by `Sms.identityImport`), which the relay's hub lets in as any device of that
  identity (`hub.dart`, the hello checks only the signature), which every pair key with a friend comes from, and
  which signs circle manifests, inboxes, vouches and home records;
- **the account's sealed backups** on the relay, which hold both of the above and open with the words or the password.

Whoever copies a device once has all three. With them they can sign in as one more device, be offered every friend's
messages and every circle's keys, read and delete the drive, and add themselves to the account's list. A1 and A2 make
that visible, and B and D shorten what a passive copier reads, but nothing the person can do with the same identity
shuts the copier out: anything the person can sign, the copier can sign too. (docs/FORWARD_SECRECY.md, "Someone who
copied a device and signs in as one".)

So the recovery is: **new words, a new identity made from them, and a signed statement that the old identity is
retired in favour of the new one**, carried to everyone and everything that knew the old one. The old keys still open
what was recorded under them; this heals the future, not the past, as Signal's and WhatsApp's re-registration does.

## The threat, and what is assumed

- **The thief** holds a full copy of one device taken at some moment: words, identity, account key, prekeys, circle
  inboxes and keys, the drive's seed, the pairing key if it was a paired computer. They may keep reading the relay's
  traffic, sign in as a ghost device, and **race the person** by making a move statement of their own the moment they
  notice the person's.
- **The person** has, or can get, a device the thief doesn't control: a phone reset or reinstalled, or another device.
  Recovery on a device that is still compromised (malware still on it) is pointless, and the flow says so.
- **The relay** is honest but curious, as everywhere else in Uplink. It orders things (which move it saw first) but
  can't forge a move. A dishonest relay can hide a move from friends, which the in-person check covers.
- **Friends** can be reached by the app, by the relay keeping packets for them, or in person.

What can't be told apart by any key: the person and the thief both hold every old secret. The design therefore leans
on **order** (the first valid move seen wins), on **the account's list** (a move started from a listed device, with a
window in which other listed devices can say it wasn't them), and on **people** (a safety number compared in person,
friends' vouches). It is honest about the case where the thief moves first.

## 1. New words and a new identity

On the device the person trusts, Settings › Security › "I think a device of mine was copied" (wording below):

1. The app asks the device's own lock (as the QR sign-in's approve does, `lib/ui/handover_screens.dart`), then the
   current password where one is set. Neither stops a thief, who has their own copy; they stop someone holding this
   phone unlocked for a moment.
2. **New words** (`AccountCrypto.newWords`, `Account.draft`), shown and confirmed as at sign-up.
3. **A new identity made from the new words** (`AccountCrypto.identityOf`, mode `seed`), never the device's current
   key and never a `bound` one: the words alone must rebuild it. A new account address comes with them, so a new
   account record on the relay (`acct-put`), which the relay requires anyway (one account to an identity, `_byId`).
4. **A new password**, required, not offered as optional: the old one may have been read on the copied device. The
   new backups are sealed with it and with the new words (`Account._put`).
5. **Every derived key changes with the words**: `mineKey`, the cURL key, the drive's seed, `FileCard.seedOf`. Every
   device-local secret is made fresh: forward-secrecy prekeys and their ML-KEM seeds (`ForwardSecrecy`, new store),
   the circle inbox (`CircleKeys.wipe`, which already makes a new one), the hub device name (`HubCarrier.device`) and
   the account device id (`Account._newDevice`).

The old words and identity are kept on this device only until every step below has been said where it needs to be
(each step can be retried, so a device that goes offline mid-way finishes later), then deleted. Like
`Account.finish`, the new identity is written before anything hangs off it and the app starts again, so no step can
leave the install between two identities. Unlike `finish`, **history stays**: conversations, circles and files on this
device are kept and re-addressed, not reloaded from a backup.

## 2. The move statement

The old identity signs that it moved, and the new identity countersigns, so neither half alone is a move:

    {"v": 1,
     "o": old identity's name (16 bytes hex),  "ok": old public key (33 bytes, base64),
     "n": new identity's name,                 "nk": new public key,
     "t": when (ms),
     "d": the account device id it was made on (32 hex), or "" from a device not on the list,
     "so": old key's signature,  "sn": new key's signature}

What each signs ([signedBytes], to be held to test vectors like `test/home_record_vectors.json`): the words
`ghost-move v1` and a newline, then `o`, `ok`, `n`, `nk`, `t` and `d` as fixed or length-prefixed fields. `sn` signs the
same bytes followed by `so`, so the new key agrees to this exact old signature. Both are P-256, as every identity
signature is. It is about 400 bytes as JSON.

Rules every reader applies:

- **Valid**: both signatures check, `ok` makes `o`, `nk` makes `n`, `o != n`, `t` not more than 10 minutes ahead.
- **First seen wins.** A reader keeps the first valid move it sees for an old identity, by old id, forever. A later
  valid move for the same old id to **the same** new id is a repeat. One to **a different** new id makes the old id
  **contested** on that reader: it keeps the first, stops taking anything from either new id as the old one's, and
  says so (below). Nothing switches silently from one claimant to the other.
- **A move is final.** An old id that moved is never taken as anyone again, whatever it signs afterwards. A new id can
  itself move later (a second copy); chains are followed like `Circles.sameAs`, at most 8 hops.
- **The account's part** is separate and goes only to the relay: `acct-move`, signed by the old account key and the
  new one (both secp256k1, EIP-191 as every `acct-` write), naming both addresses and carrying the move statement. It
  links the old account to the new one without telling friends the person's account address.

Carried by: the relay (kept against the old id, see 4), a sealed envelope of kind `moved` to each friend and each own
device (sealed with the **new** pair key, so a friend can open it only once they know the new key, which is in the
statement; the statement itself is also safe in the clear), each circle's room (as `was` is today), and the person's
home record, which gains an optional `"m"` (the move) in its last count signed by the old key, so relays that pass
packets on by home record learn it from federation.

## 3. The thief racing the person

The thief sees the move as soon as anything carrying it passes (the relay tells the old id's devices, below), and can
make their own move from the old key to a key of theirs. Three things are set against that:

1. **Order at the relay.** The relay keeps the first valid move per old id (4) and hands it to everyone who asks after
   the old id: a friend sending to it, a `whois` for its username, a circle room hearing from it. Most friends are
   offline at the moment of the move, so the relay's first is what most of them see first. The person's app sends its
   move to the relay **before** telling any device or friend, so the relay hears it before anything the thief could
   have learned it from.
2. **The account's list.** A move whose `d` is a device on the old account's list (`acct-devices`) and whose
   connection is that device's listed hub name (`h`, GMFB-53) is **listed**; any other is **unlisted**. The relay
   orders a listed move ahead of an unlisted one heard within the window (next point). A thief's ghost device isn't
   listed unless they added themselves, which A1 already warns of on every listed device.
3. **A short window.** For 24 hours after the relay takes a move, any other device still on the old account's list
   can press "This wasn't me" (signed by the old account key **and** that device's own listed device id, from a
   listed hub name). Doing so marks the move **contested** at the relay, which then serves both claims. Out of the
   window, a later claim is contested only by readers who saw it, never at the relay.

**What a contest looks like**: the relay answers `whois` for the username with `contested` and both new keys, refuses
to give the username to either until one claimant gives it up (`release`), and friends' apps show the "two new keys"
line (7). Resolution is human: each friend compares a safety number in person (or on a call they trust) and presses
which one is the person; circle owners and admins do the same. Nothing can do better: both sides hold every old
secret.

**If the thief moves first and the person never contests**, the thief has the person's friends' trust going forward.
That is the same as a phone thief re-registering a number with Signal before its owner: the in-person check is the
answer, and the person's own move, made later, will show to every friend as contested rather than be silently lost.

**A thief who keeps the old identity** (doesn't race) loses everything at the moment of the move: the relay refuses
the old id (4), friends stop sealing to it (5), circles stop handing it keys (6).

## 4. The relay: retiring the old id, moving the username and the account

All of this is new relay code (`relay/lib/hub.dart`, `accounts.dart`, `handles.dart`, federation), and **every
official relay** (the box and every relay listed in `~/.config/uplink`, more than eight since 2026-12-06) must run it before step 3 of the rollout,
since a thief could otherwise sign in through one that doesn't.

- **Retired ids** (`moves.json`, kept like `handles.json`): old id to its move, listed or not, contested or not, and
  when. At most one move per old id, plus a contesting one. Kept for good (a few hundred bytes each).
- **The hello**: an identity that has moved is refused, `{"ok": false, "err": "moved", "move": <statement>}`, and
  every connection it has is closed at the moment the move is taken. **This is what shuts out a ghost device**: the
  hub never checked the account's list, but it does check the identity, and the identity is now dead. An honest
  device of the person that was offline learns of the move from the refusal.
- **Packets to a retired id** aren't kept for it. The sender is told once per connection, `{"moved": old, "move":
  <statement>}`, so a friend learns the move by trying to write (5). Packets the relay already held for the old id are
  dropped when it is retired (the thief could have collected them; the person's devices already have them, or never
  will).
- **The username** (`handles.dart`, `_names`, `_nameOf`): moved from the old id to the new one in the same step,
  keeping the day it was first claimed (`at`, which the Marketplace's week counts from) and the previous names
  (`_was`, for bug bounties). Linked handles and the verified phone number move too. A contested old id's username is
  frozen, as above.
- **Things the relay keeps per hub id** move to the new id **once the 24-hour window has closed with no contest**
  (Matt, 2026-12-05): souls, badges, nameplates and items bought (`shopPrices`, `itemPrices`, Galaxy), relay rewards'
  uptime claims. A contested move moves none of them until one claimant gives it up. The profile blobs (`keep`/`kept`)
  and the cURL blob are the app's to re-seal under the new key, and go at once.
- **The account** (`acct-move`): the old account record keeps only a tombstone (its address, the new address, the move,
  the day); both its sealed blobs are deleted (they hold the old words and identity), and so is its device list. A
  sign-in to the old account by its words (`acct-seed`) or by the username's old password is answered "This account
  moved to new keys on <day>. Sign in with your new recovery words or your new password." The username now finds the
  new account.
- **Federation**: a move is a home record with `"m"`, which relays already pass to each other and believe only when
  signed. A relay that learns a move retires the id as above. A relay that has never heard of the person learns it
  the first time anyone asks it to pass something to the old id. `@name@relay` lookups go to the home relay, which
  answers with the new id.

## 5. Friends

**What a friend's app does** on its first valid move for a friend's id (from the relay, a `moved` envelope, a circle
room, or a home record):

- In `Buddies`, the friend's record keeps its username, name and everything they said, with `id` and `key` replaced by
  the new ones; the old id is kept in a `moved` list on the record so packets and circle members under it fold into
  this person (as `onePerUsername` and `Circles.sameAs` fold duplicates today). The conversation is the same
  conversation: history stays, and new messages are sealed only to the new key.
- Forward secrecy starts over with them: the new pair key, no prekeys known, so the first packets go old-sealed with
  the new key until their devices offer prekeys (docs/FORWARD_SECRECY.md, "When it falls back"). Post-quantum likewise.
- A2's device list for that account (`friend_devices`) is cleared and starts again without lines for a day, since
  every device of the new id is new.
- Vouches for the old key (`Vouch`, which signs the key) don't carry over: they vouched for a key the thief also holds.
  The friend is asked to vouch again after checking.
- Any packet still arriving under the old id is dropped, and if it carries anything that looks like a message the
  friend sees nothing of it.

**What the friend sees**, a line in the conversation where it falls, like A2's:

> **Maya started over with new keys.** Messages now go to the new ones. Compare the safety number to be sure it's
> Maya. *[Compare]*

Contested:

> **Maya's old keys were moved twice, to two different new keys.** One of them isn't Maya. Check with Maya in person
> which is hers. Until then nothing is sent to either. *[Compare the first] [Compare the second]*

Choosing one after comparing makes it the friend, puts the other on `blocked` (`Buddy.state`, GMFB-40) and drops the
"two keys" line to an ordinary "started over" one.

**Safety numbers for friends by username are a prerequisite.** Today only friends by number (`E2e.kt`, the SMS
encryption) have one (`lib/ui/encryption.dart`); a friend by username has nothing to compare. This design needs one
for every friend: 60 digits and a QR from both identity keys, as Signal's, shown in the friend's chat settings and
from the line above. It is worth having on its own and should ship first (stage 0).

**Friends by number on Android** (`E2e.kt`, "Send my key"): their key lived on the copied phone too. The flow makes a
new one and offers to send it again to each number it was sent to.

**Groups of friends** follow from the friend records: a member whose id moved is the same member under the new id.

## 6. Circles

A circle knows people by identity: its owner by the key in its link (`Circle.fromLink`, `c.owner`), its admins by
grants the owner signs (`adminGrants`), its members by who it has seen (`_seen`), and its keys go to inboxes signed by
an identity (`CircleKeys.inboxOf`). Today's `carryOver` already moves a paired computer's old key to its identity:
signed `was` statements in each room, folded by `sameAs`, admin granted by the old key as owner. Recovery extends it,
with one difference that matters: **the old key must lose its powers**, not only share them.

The new identity says the move in every circle room it was in (a `was` carrying the full move statement; builds that
know only `was` read its old/new pair). Each circle's devices then fold the old id into the new as `sameAs` does, and:

**A circle where the person is a member.** Any owner or admin device that takes the move, sees the old id as a member
not banned, and isn't contested:

1. bans the old id (`Circles.removeMember`), which makes a new epoch (`rotateKey`) boxed to everyone's inboxes but the old id's.
   The thief's copied inbox is the old id's, so they get no box. This is automatic: the person can't do it, and an
   admin who waits leaves the thief reading;
2. lets the new id in as the same member: its inbox (signed by the new id, which the move ties to the old) is handed
   the new key, and its roles (`roles` in the manifest) are carried to it.

The circle sees a quiet line: "Maya started over with new keys." Members' apps show her history under one name.

**A circle the person administers.** The admin grant is the owner's to sign. The owner's device asks rather than does:
"Maya started over with new keys. Give the new keys her admin role?" Until pressed, the new id is a member (as above,
with the old id banned and so no longer an admin). Matt chose asking over doing it automatically (2026-12-05).

**A circle the person owns.** The owner is the key in every link and every manifest is judged by it, so the thief
holding the old key would stay the owner for ever. A new manifest field moves it:

- `owner-move`: the move statement, plus the old owner's signature over the circle's seed and the new owner's key
  (`ghost-circle-owner v1`). Members' devices take the first such field seen for a circle, and from then on judge
  every manifest by the new owner and refuse any signed by the old key, at any version. A competing one is contested,
  and the circle stops taking manifest changes from either until a member device that saw both is told which by its
  person. Matt chose this field over making a new circle (2026-12-05).
- Links shared before keep working: a link names the old owner, and a device joining by it takes the manifest whose
  chain shows the move.
- The new owner then rekeys at once (B6's "renew this circle's key"), with the old id banned, and re-grants every admin
  (the grants list is re-signed by the new owner, `grantsVersion` up by one).

The circle's **seed** is still known to the thief, so they can come back into the room under some other identity
through an old link, as a banned member can (docs/FORWARD_SECRECY.md, "A banned member can still see the circle's
traffic"). Members see them join and can ban them. Rotating a circle's seed and links is listed under "Not built yet"
there and isn't part of this.

**Files spaces in a circle** stay sealed with the seed until D10 (Files spaces under epochs) is built, so the thief
goes on reading and adding files there. The flow says so.

## 7. The person's other devices and the desktop pairing

**Signing out every other device.** The new account starts with one device on its list: this one. The old account's
list is cleared by the tombstone (4). Each other device of the person then learns the move: from the relay's refusal
of the old id, from an `acct-hello` (whose answer gains `moved` with the tombstone), or from a `moved` envelope. A
device that sees a valid move of its own identity:

- **doesn't wipe** what it keeps (as a removal with proof does today, `Account.removalProven`), because it is very
  likely the person's own iPad or computer, with history worth keeping;
- stops sending and receiving, and shows: "Your account moved to new keys from <device name> on <day>. Sign in again
  on this device with your new recovery words, or scan the code from <device name>." Signing in (by QR,
  `lib/account/handover.dart`, or the words) takes the new identity, keeps local history, and re-addresses it as the
  recovering device did;
- or, if the person didn't do this, offers "This wasn't me" while the relay's window is open (3).

A thief's ghost device never sees any of this as an instruction; it is simply refused by the relay.

**A paired computer** (`lib/desktop/link/`) holds the phone's identity (`desk-own-identity`, handed over by
`answerHandover`) and `mineKey`. Two cases:

- **The phone recovers**: the pairing key (`PairedPhone.key`) doesn't come from the identity, so a copied computer's
  pairing key would still let it talk to the phone and be handed the **new** identity on its next handover. So the
  phone **forgets every pairing** during recovery, and the computer is paired again (new QR, new six digits). With D7
  (re-keying the link on each connection) a copied pairing key fails after the next real connection, but forgetting
  the pairing doesn't depend on D7.
- **The computer recovers** with no phone (a computer of its own): as any device. A computer paired to a phone
  recovers on the phone, since the identity is the phone's; the computer's screen says so and offers to do it there.

## 8. Files

- **My files** (`lib/files/drive.dart`): its seed and signer come from `mineKey`, so from the old words; the thief can
  read, add and delete. The new words make a new, empty drive. The app copies every file across (read from the old
  drive, sealed and uploaded to the new, folders kept), resumably through the upload queue, then removes the old
  drive's files as its signer. The thief may delete files from the old drive before the copy finishes, and can keep
  copies of what they already read; the flow says "Copying your files to new keys: 340 of 1,200". The drive's room
  is the relay's one quota per space, so for a while two drives count; the relay's quota should allow both during a
  move (`FilesConfig`).
- **Files sent to friends** (`FileCard.seedOf(mineKey)`): past files stay on the old seed, which the thief can open
  and remove; new ones go under the new seed. Friends' cards keep pointing at the old place, so those files may
  disappear. Accepted and said.
- **Files spaces outside circles** the person owns: like a circle they own, sealed with the space's seed; a new space
  and a copy is the only heal. Offered per space ("Make a new space and copy its files"), not automatic, since others
  use the old one. Spaces in circles: see 6.

## 9. What older builds see

| Who | On a build without this | What happens |
| --- | --- | --- |
| A friend | can't read `moved` | The relay drops packets to the old id and tells them `moved`, which they ignore; their messages go nowhere. The new id sends them an ordinary friend request (`buddy` ask) under the same username, which they see as a request from Maya; once they say yes, `onePerUsername` shows one Maya. Their old record keeps the old id, so the thief's ghost can still write to them as Maya until they update. Said in the person's flow: "3 friends are on an older Uplink. They'll get a friend request from your new keys." |
| A circle member's device | understands `was` (since 2026-11-19) but not a move | Folds the old id into the new for names, if the old id was known there. Doesn't refuse the old owner's manifests after an `owner-move`, so a thief owner could still change the circle for them. Takes the new epoch only if it holds CircleKeys (since 2026-11-26) |
| A circle's owner or admin device | as above | Doesn't ban the old id automatically. The person's new id is a stranger until someone up to date does it |
| One of the person's own devices | can't read the refusal's `move` | Is refused by the relay as a bad hello; the app says it can't connect. Updating shows the move |
| A relay | no `moves.json` | Lets the old id in. Every official relay is updated before the flow ships (stage 2); a third-party relay that isn't is a hole for people on it, said in the flow if the person's friends live on one |

The read side (stage 1) ships weeks before anyone can move, so by then most friends' builds understand it.

## 10. The flow and its words

Settings › Security, after "Encryption method": **"I think a device of mine was copied"**. Also offered from A1's
warning ("A device that isn't on your list is using your account" › "Start over with new keys").

**Page 1, what it does:**

> **Start over with new keys**
>
> If someone may have copied this phone or another device of yours, new keys shut them out of your account from now
> on. They can still read what they already copied.
>
> - You'll get new recovery words and choose a new password.
> - Your friends and circles move to your new keys. They'll see that you started over, and should compare a safety
>   number with you.
> - Your other devices are signed out. Sign in on them again with your new words.
> - Your computer will need to be paired again.
> - Your files in My files are copied to the new keys.
>
> Do this on a device you trust. If this device may be the one that was copied, reset it first.
>
> *[Start over]* *[Not now]*

**Page 2**, the device lock, the current password. **Page 3**, new words, written down and confirmed. **Page 4**, a
new password.

**Page 5, while it works**, a list that ticks: "New keys made", "Your relay knows", "Friends told: 41 of 52",
"Circles: 6 of 7", "Files copied: 340 of 1,200". Leaving the page is fine; it goes on, and Settings › Security shows
where it is. Friends and circles still to be told are retried as they come online.

**Page 6, done:**

> **You've started over.** Anyone with your old keys can't use your account any more.
>
> Compare safety numbers with the people you talk to most. *[Friends to check]*
>
> Some things couldn't move: files in 2 circles' Files spaces are still on the old keys until their circles get new
> ones. 3 friends are on an older Uplink and will get a friend request.

**On the person's other devices**, during the window: a notification "Your account is moving to new keys from Pixel 9.
If this wasn't you, say so now." *[This wasn't me]*. After: the "sign in again" page (7).

**When the relay already has a move** the person didn't make: "Your keys were already moved to other new keys on
<day>, from a device that isn't yours." The flow still goes ahead; the person's move is contested, friends see the
"two new keys" line, and the done page says: "Ask your friends to check in person which keys are yours."

All of these are new phrases in all 28 languages, counted per the l10n test (and mirrored in ar, fa, he, ur).

## 11. Rollout

| Stage | What | Ships when |
| --- | --- | --- |
| 0 | Safety numbers for friends by username (60 digits and a QR from both identity keys), in chat settings. **Built 2026-12-06** (lib/friends/safety_number.dart) | first, on its own |
| 1 | **Read side**: every build verifies move statements, takes the first seen, folds old into new for friends, circles and own devices, shows the lines, contests; owner and admin devices ban and re-admit; `owner-move` judged. Nothing makes a move | with stage 0 or the release after |
| 2 | **Relay**: `moves.json`, refusing and closing the old id, `moved` to senders, username and kept things moved, `acct-move` and the tombstone, the window and "This wasn't me", federation by home record. Deployed to the box and every official relay | 2 to 4 weeks after stage 1, once most active builds have it (PostHog's version counts) |
| 3 | **Write side** behind a switch (`Recovery.on`, off as `CircleKeys.renews` shipped): the flow, the drive copy, re-pairing, re-addressing local history. **Built 2026-12-07**, off | after stage 2 is on every official relay |
| 4 | The switch on for Matt's own test accounts, then for everyone. **On for everyone 2026-12-07** (Matt chose it over test accounts first, before an end-to-end run on real accounts); the site's table row and docs/FORWARD_SECRECY.md updated ("Only a new identity shuts such a device out" now has a way) | after stage 3 has run on test accounts end to end |

The read side costs nothing until someone moves, so it can ship early and wait.

## 12. Test plan

**Units** (Dart, `test/`):

- `move_statement_test.dart`: signing and checking, each field changed fails, the countersignature binds the old
  signature, the clock rule; vectors in `test/vectors/move_v1.json` shared with the relay's tests (and Kotlin, if the
  native side ever checks one).
- `friends_move_test.dart`: first seen wins; a repeat changes nothing; a second new id contests and stops sealing to
  either; choosing one blocks the other; history and username kept; vouches dropped; A2's list cleared; old id's
  packets dropped.
- `circles_move_test.dart`: member re-admitted with the old id banned and the new epoch boxed to no inbox of the old
  id; admin asked of the owner; `owner-move` taken first seen, old owner's later manifests refused at any version,
  links from before still join; contested owner freezes changes; builds knowing only `was` fold names.
- `recovery_flow_test.dart`: every derived key changes (`mineKey`, cURL, drive seed, `FileCard` seed); the flow
  resumes after being stopped at each step; the old words are deleted only after the last step; local history kept.
- `drive_move_test.dart`: files and folders copied, resumable, old drive emptied.
- Own devices: a device seeing its identity moved keeps its history, stops, and signs in again by QR.

**Relay** (`relay/test/`): `moves_test.dart`, the old id refused and its connections closed; packets to it not kept
and the sender told; username, claimed day, `_was`, handles, phone, souls, items moved; contested freezes the username;
the window takes a listed device's "This wasn't me" and refuses an unlisted one; `acct-move` tombstones and deletes
both blobs; sign-in to the old account says it moved; a move learnt by federation retires the id on a second relay.

**The thief, end to end** (`test/` with two installs in memory, as `test/strangers_test.dart` sets up devices): copy
every secret of install A into install T; T signs in as a ghost device. A recovers. Check T: refused by the hub; can't
open a new 1:1 message from a friend; gets no box for any circle's next epoch; can't read the new drive; its race (a
move to its own key, made after A's) is contested at the relay and at every friend, and wins nowhere. Then the other
order: T moves first, A second; A's friends see "two new keys", and choosing A works.

**By hand**, on the three Simulators and a Mac against a local relay (as the App Store shots were made): a phone with
friends, two circles (one owned), a paired Mac and a full drive starts over; a friend on the release before stage 1
gets the friend request; the Mac is paired again; then on the official relays with Matt's test accounts before
stage 4.

## Decided (Matt, 2026-12-05)

Matt answered the open questions the same day, each with the choice this design had recommended:

1. **The window** is 24 hours, in which another device on the account's list can press "This wasn't me".
2. **A move from an unlisted device** (someone whose only device was stolen, signing in fresh with the words) is
   allowed, ranked behind a move from a listed device within the window.
3. **A moved admin's role** comes back only when the circle's owner presses to give it; until then the new keys are a
   member.
4. **Owned circles** move by the `owner-move` field in the manifest, not by making a new circle.
5. **Souls, badges, nameplates and relay rewards** move once the window closes with no contest, not straight away.
6. **Friends on older builds** get a friend request from the new keys; packets to the old id are dropped.
7. **A contested friend** is sent nothing, under either new key, until their person compares a safety number and
   picks one.
8. **My files** is copied automatically, resumably, and the relay counts two drives for the account while it copies.
9. **Safety numbers for friends by username** (stage 0) are built now, before A3.
10. **The site's table**, once stage 4 ships, says "Yes, by starting over", with a note that Files spaces in circles
    wait for D10.

## What stage 1 built (2026-12-06)

Every build reads moves and nothing makes one; the relay doesn't say them until stage 2.

- **The statement**: `lib/net/move_statement.dart` (`MoveStatement.make`, `check`), held to `test/vectors/move_v1.json`
  (`test/move_statement_test.dart` writes it; the relay's tests are to read it in stage 2).
- **The rules**: `lib/net/moves.dart` (`Moves`): first seen wins, repeats, contested, final, chains of up to 8; kept in
  the app's choices (`net_moves`) and put back before any route starts (`lib/people.dart`).
- **Friends**: `Buddies.foldMoves` (`lib/friends/buddies.dart`) moves a friend's record to the new id and key, the old
  ids in `Buddy.was` (`w`), username, name and conversation kept, vouches and A2's devices for the old id dropped; a
  contested friend is `contested`, sent nothing, until `chooseMove` after comparing (the claimant not picked is
  blocked). A move comes in an envelope of kind `moved` (in the clear or sealed), in a home record's `m`, or from the
  relay (`lib/net/hub_carrier.dart`: the hello refused with `moved`, and `{"moved", "move"}` to a sender). The lines in
  the conversation: `lib/ui/thread.dart` (`moved`, `contested`), pressed to compare (`lib/ui/safety_number_ui.dart`,
  `showContestedFriend`).
- **The routes**: `Switchboard` (`lib/net/switchboard.dart`) seals nothing to an id that moved and drops what comes from
  one (a `moved` envelope aside), and sends nothing once this device's own identity has moved.
- **This device's own identity moved**: a notification once, and Settings › Me says to sign in again with the new
  words (`lib/ui/account_screens.dart`). Signing in again, and "This wasn't me", come with stages 2 and 3.
- **Circles**: see `lib/circles/` and `test/circles_move_test.dart`.

Tests: `test/move_statement_test.dart`, `test/friends_move_test.dart`, `test/own_move_test.dart`,
`test/circles_move_test.dart`.


## What stage 2 built (2026-12-06, deployed)

Relay 490d1dc (stage 2 on top of a04e230), prepared at Matt's "go ahead and prep stage 2 as well, we'll deploy it
after we fix the missing messages issue" and deployed the same day to uplink-main and every listed relay (Matt: "ship
the relay part"). relay/lib/move.dart checks statements
against the same vectors (relay/test/vectors/move_v1.json, a copy of test/vectors/move_v1.json: copy it again when the
app's changes); relay/lib/moves.dart keeps them (`moves.json`).

What the relay says, and the app reads:

- A move handed in: `{"dir":"move","move":…}` from the new id; `{"dir":"move","ok":true,"o","n","listed","contested"}`
  or `{"ok":false,"err":"bad"|"not yours"|"late"|"taken"}`. Listed: `d` on the old account's list, and the
  connection's hello `device` its `h` where the list has one. (Stage 3 sends it.)
- The old id's hello: `{"ok":false,"err":"moved","move":…}`, closed with 4410; every connection of it closed when the
  move is taken, on every relay that learns it. lib/net/hub_carrier.dart takes it and stops dialling.
- A packet to the old id: `{"nak":seq,"err":"moved"}`, then `{"moved":old,"move":…}` once a connection; nothing kept for
  it, what was held dropped. lib/net/hub_carrier.dart says "they started over with new keys".
- `whois`: with `"move"` for a name that came with a move; `{"contested":true,"old","claims":[{"id","key"}],"moves":[…]}`
  and no id for a frozen name. lib/me/me.dart takes the moves and finds nobody for a frozen name. A claimant's
  `{"dir":"release"}` gives its claim up.
- "This wasn't me": `{"dir":"acct-wasnt","body":{op:"wasnt",a,by,at,d},"sig"}` by the old account key, within 24 hours,
  from a listed device. (Stage 3 offers it.)
- `acct-move`: `{"dir":"acct-move","body":{op:"move",a,to,by,at,move},"sig","sig2"}` by the old and new account keys;
  the old account a tombstone `{a,to,day,move}`, its blobs and list deleted. Asked of the old account afterwards:
  `{"dir":"err","err":"This account moved to new keys on <day>. …","moved":<tombstone>}`; acct-hello adds `"moved"`,
  which lib/account/account.dart takes without forgetting anything on the device.
- Between relays: `{"fed":"move","entry":…}` to every link (the last 31 days as one links); a home record may carry
  `"m"`, outside its signed bytes. The box ignores a near relay's frames for a retired id (joins, room packets,
  presence), so a moved id can't read circle rooms through a near relay's link to the box. Rooms are joined by token, so
  a copier under a fresh identity with copied tokens is kept out by the circles' new epoch (stage 1), not by the relay.
- Usernames, claimed day, previous names, handles and phone move at once (back to the old id, frozen, while
  contested); souls, badges, items and rewards' claims once the 24 hours close with no contest (settled every 10
  minutes and at start).

Not moved: the Marketplace's records and push tokens (nothing is held for the old id). Every official relay must run it
before stage 3.

## What stage 3 built (2026-12-07, behind `Recovery.on`, off)

Matt, 2026-12-07, relayed by Crypto Plugin: "start it now". Nothing is offered until `Recovery.on` (stage 4).

- **The flow** (`lib/account/recovery.dart`, `Recovery`, a part of `lib/account/account.dart`): `begin` makes the new
  words' identity, a new password and the move statement (`d` this device's number on the old account), and keeps them
  with the old words, identity and number in the secure store (`recovery`). Then, through the old identity's connection,
  the new account is put on the relay (`acct-put`) and this device listed under it with a new number; forward secrecy's
  prekeys and the circle inbox are wiped (`RecoveryWorld.wipeIdentityKeys`); the new words, password key and identity
  are made this install's; the app starts again. `run` (from `Recovery.start` in `lib/people.dart`, then every two
  minutes) hands the move to the relay from the new identity (`dir: move`) before anything else, then `acct-move` signed
  by both account keys, takes its own move into `Moves`, and tells friends, circles, computers and the drive, each part
  kept as it is done. Once all are done the old words and identity are deleted. A start cut short before the identity
  switched is finished as the app starts; one where the relay says the old keys were moved first (`late`, `taken`) goes
  on as `beaten`, contested wherever it is heard.
- **Friends** (`Buddies.tellMoved`): a `moved` envelope to each friend, **in the clear**, not sealed as section 2 had it:
  a friend can open nothing sealed by the new identity until they know its key, and the statement is what carries it.
- **Circles** (`Circles.sayMoved`): the statement said in each room as a `was`, signed by the old key. A circle the old
  key owns is first handed over (`_handOver`): a manifest under the new owner carrying `om` (after any earlier hops),
  every admin's grant signed again by the new owner a generation up, then the old id banned, which makes a new key boxed
  to everyone but the copier's inbox.
- **Computers** (`AppRecoveryWorld.forgetComputers`): every pairing on an Android phone forgotten.
- **My files** (`DriveMove` in `lib/account/recovery_world.dart`): folders made on the new drive, each file brought down
  and put in the upload queue, and removed from the old drive once the new one lists a file of the same name, size and
  folder.
- **The person's other devices**: "This wasn't me" (`Account.wasntMe`, `acct-wasnt`), offered from Settings › Me's
  "Your account moved to new keys" row within the day.
- **The pages** (`lib/ui/start_over_screens.dart`): Settings › Security's row while `Recovery.on`, then what it does, the
  device's lock (fingerprint or face, or the app's PIN) and the password now, the new words and three of them typed, a
  new password; then a page that ticks off each step and the done page.

Left from the design, for a later pass: the hub device name is kept, not made anew, so the relay counts the move as made
from a listed device (`listedMove` checks the connection's device against the old list); no friend request is sent for
friends on builds before stage 1 (nothing tells the app which they are); Files spaces outside circles aren't offered a
new space and copy; friends by number on Android aren't sent a new key; a friend isn't asked to vouch again. Tests:
`test/recovery_flow_test.dart` (against the relay's own accounts and moves), `test/start_over_ui_test.dart`, and the
write side's cases in `test/friends_move_test.dart` and `test/circles_move_test.dart`.
