# 4. What is kept where, and on which platform

The last two chapters described what moves. This one describes what stays: what each device keeps, in which of its stores, what is backed up and what deliberately isn't, and what never leaves the device at all. Then it turns to the platforms, because where things are kept, and what a device can do, is exactly where Android, iPhone, computers and browsers differ.

## The shape of it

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

## The four stores

### Choices

The app's choices are a flat set of named strings: settings, the look, what was switched on, small lists, the routes switched off, a device's names on the network. On Android they are the platform's own preferences file, which the native side reads too where a choice is its to act on (whether to send delivery reports, what a notification previews). On other platforms they live inside the app's own store.

Writes are batched: several changes made together become one write of the newest values, because writing the whole file for each change once made the app slow.[^1]

### The secret store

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

### Conversations

Where conversations live is the clearest difference between platforms.

- **On Android, texts live only in Android's own SMS and MMS database.** Uplink keeps no copy of them. That is why switching texting apps loses nothing, and why a paired computer has to ask the phone for every text.
- **Friends' chats by username, on every platform, and everything on an iPhone, a lone computer or a browser,** live in the app's own state: one JSON document holding the conversations, the choices, friends and the circles' and spaces' keys. On an iPhone or a computer it is a file in the app's folder, written beside itself and moved into place so it is never half written; in a browser it is a record in the page's database.

If that state is there but can't be read, the app refuses to start rather than write over it, and keeps the unreadable copy aside.

### Files out of any backup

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

## The browser: a special case

A page in a browser has no folder and no secret store. It keeps everything in its own IndexedDB database, and every record there (the state, the identity's key, every secret) is sealed with AES-256-GCM under a key the browser made for the page as *non-extractable*: the page's own code can use it but can't read its bytes.

That is real protection against some things and not others, and the app says so plainly:

| It protects against | It does not protect against |
|---|---|
| Reading the database's files without the browser | A script slipped into the page, or an extension allowed to read and change pages on that address: either can ask the browser to open every record, just as the app does |
| | A copy of the browser profile, in Chrome, Edge and Firefox, which keep the key among the profile's files (Safari wraps it with a Keychain key) |

So a browser keeps less. It never keeps the recovery words or the password's key; they are opened from the backup with the password each time they are needed and forgotten again. It does keep the password-sealed copy of the backup (so a long password matters there) and the copies key, which opens the copies the account's devices pass each other and never changes. Signing out deletes the whole database and asks the server to clear the site's storage.

> **Tip.** On a shared computer, use a private window for the web app, or clear the browser's data for it afterwards. The browser may keep a deleted database's bytes among its files for a while.

## What never leaves the device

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

## The platforms

The same app runs everywhere, but each platform allows different things. This is where the answerers from the first chapter of this part, and the routes from the second, meet the real world.

### At a glance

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

### Android

Android is the only platform where Uplink can be a texting app. It asks to hold Android's **SMS role**, the default texting app, which grants reading and sending texts without further asks; a phone that skipped texts during setup runs without it, with friends, circles and the other networks as usual. It can also sit beside Google Messages, reading the SMS database and Google Messages' notifications with the permissions asked for that.

Android is also the phone that can be woken best. A friend's app can send a bare **wake** data text, unsealed and at most once every ten minutes per person, and a background check can look at the relay for anything held.[^4]

> **Careful.** Android cuts background network access hard, and after a long deep sleep the app may not get its network at all until opened. A paired computer shows what is waiting as "Waiting for your phone". Letting Uplink run in the background, from Settings › Computers › Battery use, is what keeps a paired computer's texts flowing overnight.

A phone's Direct node runs only when there is a reason (a send of its own, a meeting it asked for or answered, the relay gone while the app is in use), and stops two minutes after the last. Its local network route runs only while the app is in use, and has to hold a multicast lock while it listens, because Android's Wi-Fi drops broadcasts otherwise.

### iPhone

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

### Computers

A Mac, Windows or Linux computer starts in one of three modes, decided before the first screen:

1. **Of its own**: no phone paired. It is exactly an iPhone's answerer, with friends, circles, calls, files and the outside networks.
2. **Paired, following the phone**: texts, friends and settings are all asked of the phone.
3. **Paired, with the phone's identity**: texts from the phone, everything else its own (the previous chapter).

Computers are where the helpers live: the Go bridges run as child processes, the Direct node stays up whenever the route is on, and the local network route runs whenever it is switched on. Some platform details differ: Signal and WhatsApp are on the Mac; live captions on Windows depend on its speech recognition for the language; Linux records voice messages through whichever recorder the desktop has, and has no title bar of Uplink's own. All three update themselves, checking every hour.

### The browser

The web app is a full client in a page. It behaves as a device of its own with the storage described above, and leaves out what would need a folder, a helper program, native code, or a loopback proxy: no Direct, no local network route, no Tor or hop, no bridges, and calls only where its build has them. With no Direct route to compare it over, it keeps no ledger either.

> **Why it's built this way.** One codebase on six platforms is only possible because each missing piece fails soft. A route that can't exist here simply isn't made, a feature that needs a native piece asks whether it is there, and every screen leaves out what the device can't do rather than offering it and failing.

## In short

- Every device has choices, a secret store, its conversations, and files out of any backup; only the choices may be copied by the operating system.
- Keys, recovery words, forward-secrecy keys and the Direct node key live in the secret store: Keystore on Android, Keychain on Apple devices, closed files on Windows and Linux, sealed records in a browser.
- Android's texts live only in Android's own database; everything else lives in the app's own state.
- A browser keeps less (no words, no password key) and says honestly what its sealed storage can't protect against.
- Android texts and wakes by data text; an iPhone has no texts, no Direct, no local network and is woken by push; computers host the bridges and the always-on routes; the browser leaves out anything native.

[^1]: The performance audit found that every write of a choice rewrote the whole file and redrew the whole app. Now a change to a value it already has does nothing, and several changes together are one write.
[^2]: Before 2026-12-05 a device kept a space's newest 300 messages in its choices, thumbnails included, all rewritten on every message. A browser still keeps them in its choices.
[^3]: A verified phone number is the exception the design notes call out: it is kept as a hash too, but phone numbers are few enough that a hash can be worked back, so the server should be thought of as knowing a verified number.
[^4]: The wake text carries nothing: it is not sealed, asks for no answer and goes only by SMS. It exists to get a closed Android app to connect and collect what the relay holds.
