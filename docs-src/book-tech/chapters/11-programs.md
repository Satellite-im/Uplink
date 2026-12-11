# 1. The programs and the layers

Uplink looks like one app, and for the person using it, it is one. Underneath, it is a family of programs written in five languages, each where its language does the job best, held together by a small number of clear boundaries. This chapter names them, shows how they connect, and then opens the biggest one, the app, to show how it is layered.

## The whole system at a glance

```
                       +-----------------------------+
                       |          The app            |   Dart / Flutter
                       |  screens . features . net   |   one codebase, six platforms
                       +--+-----------+-----------+--+
          native calls    |           |           |   child processes
       +------------------+   +-------+------+    +------------------+
       |                      |              |                       |
 +-----v------+        +------v-----+  +-----v------+         +------v------+
 | Network    |        | Voice      |  | Platform   |         | Bridges     |
 | core (Rust)|        | library (C)|  | halves     |         | (Go), one   |
 | Direct,Tor,|        | noise, gain|  | Kotlin,    |         | per network |
 | ML-KEM, VPN|        | voice FX   |  | Swift, C++ |         +-------------+
 +------------+        +------------+  +------------+
                                |
             WebSocket hub      |   HTTPS
       <------------------------+------------------------->
 +-------------+     +----------------------+
 | Browser     |     |      The relay       |
 | extension   |---->|  hub . rooms . files |
 | (sign-ins)  |     |  accounts . names    |
 +-------------+     +----------------------+
```

| Program | Language | What it does |
|---|---|---|
| The app | Dart, on Flutter | Every screen and feature, the network layer, the account, and the cryptography of messages (a part of its own, built into the app) |
| The relay | Dart, with nothing beyond Dart's own library | The hub devices sign in to; keeps sealed packets for devices that are away; rooms for circles and calls; account backups; usernames as hashes |
| The network core | Rust | The Direct route (built on iroh: QUIC with hole punching), Tor (Arti), ML-KEM-768 arithmetic, the VPN's WireGuard tunnel |
| The voice library | C | Noise suppression (RNNoise, or DeepFilterNet where built with it), gain up to 200% with a soft limiter, the voice changer's effects |
| Platform halves | Kotlin, Swift, C++ | What only a platform can do: Android's texts and notifications, the Mac's Keychain and recorder, Windows' audio |
| The bridges | Go | One helper program per outside chat network: Signal, WhatsApp, Matrix, Messenger, Instagram, LinkedIn, Slack, Discord, X, Google Messages |
| The browser extension | TypeScript | Captures sign-ins to outside networks in your browser and syncs them, sealed, to your devices |

> **Architecture.** Only two boundaries matter for security: the app's own process (where keys live and things are sealed) and the network (where only sealed bytes travel). Every other program is either inside the first, like the Rust core and the voice library, which are libraries loaded into the app, or outside the second, like the relay, which never holds a key that opens a message.

### Libraries inside the app

The Rust core and the C voice library are not separate processes. They are loaded into the app and called directly. The Rust core offers the app a narrow C interface: start a node, open a framed stream to another node, start and stop Tor, do an ML-KEM operation. It carries bytes and decides nothing; who may link, what a frame means and when a phone's node is allowed to run are all decided in Dart, above it.[^1]

The core is optional. A build without it simply has no Direct route, no Tor and the slower Dart fallback for post-quantum arithmetic, and the rest of the app works. If the library fails to load at run time, only those features are lost, and Settings says why.

> **Why it's built this way.** Keeping every rule in Dart, and the Rust core as a dumb byte-mover, means the rules are tested once, the same way on every platform, against a stand-in node. The native code that has to be trusted is small.

The voice library sits inside WebRTC's own capture pipeline. It is handed the microphone ten milliseconds at a time, in place, before the audio is encoded with Opus. It runs on Android, Mac and Windows; each platform hooks it in differently but the C is the same.

### Helpers beside the app

The bridges are separate programs the app starts beside itself on a computer, one per network, each speaking JSON lines over its standard input and output. That keeps each network's protocol, and its dependencies and licence, out of the app. Most of the bridges are built on the mautrix family of bridges, which is why that repository is under the AGPL while the rest of Uplink is MIT.[^2]

### The relay

The relay is the one program people don't run on their own device (though they can: anyone may host one, and a computer can host one from inside the app). It is also written in Dart, deliberately with nothing beyond the language's standard library, so it is small to audit and easy to deploy. Its hub is a WebSocket that devices sign into with their key; around it sit plain HTTPS routes for files, invites, the marketplace and the rest. Part Four is about the relay in full.

### The extension

The extension exists because some networks can only be reached with a browser's sign-in cookies. Signing in once in your browser lets the extension seal those cookies with a key made from your account's recovery seed and keep the sealed blob on the relay, where every device of your account picks it up. The extension re-implements Uplink's account cryptography to do this, and connects to the hub as one more device of your account.[^3]

## Where the code lives

Uplink is one main repository, with thirteen of its parts split out as public repositories of their own and included in the main one. Each part is developed in its own repository; the main one pins a commit of each.[^4]

| Part | What it holds |
|---|---|
| The UI kit (Glacier) | The components every screen is drawn with |
| The icon sets | Every icon the app draws |
| Notes | The Markdown editor and the line-by-line merge behind the Notes page |
| The message cryptography | Sealing, forward secrecy, hybrid ML-KEM-768 + P-256, AES-GCM, file sealing, packets and the account's keys, in plain Dart |
| The offline routes | The carrier interface every route meets, and the routes that need no internet: the local network, and LoRa through Meshtastic |
| The voice and video engine | Calls' WebRTC, the microphone's processing settings, a shared screen's sound, the leveller's arithmetic, and what a call's recording is made of |
| The plugin kit | The plugin format, reading and checking a plugin file, its phrase language, and the review signature |
| The relay | The server program |
| The Rust core | Direct, Tor, ML-KEM arithmetic, the VPN tunnel |
| The C voice library | Noise suppression, gain, the voice changer's effects |
| The bridges | The Go helpers for outside networks |
| The browser extension | Sign-ins carried, sealed, from the browser |
| The documentation | These docs and both books |

> **Architecture.** What the main repository keeps is the app itself: the screens and the calls object behind them, the features (friends, groups, circles and spaces, the wallet, plugins as the app runs them, the outside networks), the switchboard with the relay's hub route, Direct and SMS, identity and storage, and the platform halves. Each split part was cut free of the app before it moved, so the app depends on it and not the other way round.

## Inside the app: the layers

The app is the largest program by far, and it has a simple shape once you see it.

```
 +--------------------------------------------------------------+
 |  Screens         conversations, spaces, settings, calls...   |
 +--------------------------------------------------------------+
 |  The calls object   "the conversations", "send this",        |
 |                     "mark read", "who am I"...               |
 +-----------+--------------+--------------+--------------------+
 | Android's | This device  | A paired     | A paired computer  |
 | own side  | on its own   | phone, over  | with its own       |
 | (texts)   | (no texts)   | a sealed link| identity           |
 +-----------+--------------+--------------+--------------------+
 |  Features   friends . groups . circles . spaces . voice .    |
 |             notes . wallet . plugins . bridges               |
 +--------------------------------------------------------------+
 |  Identity   account . keys . device names                    |
 +--------------------------------------------------------------+
 |  Network    switchboard . routes . sealing . own room        |
 +--------------------------------------------------------------+
 |  Storage    choices . secret store . files . databases       |
 +--------------------------------------------------------------+
```

### The screens ask one object

Every screen asks one object for what it needs: the list of conversations, a thread's messages, sending, marking read, the person's own number, a contact's photo. That object passes each request to whichever "answerer" is in charge on this device. The screens never know which one it is.

| On this device | Who answers the screens |
|---|---|
| An Android phone | Android itself for texts, through the phone's own SMS database, with Uplink's network around it for friends, circles and spaces |
| An iPhone, or a computer with no phone | The app alone: its own network, its own store, no texts |
| A page in a browser | The same as an iPhone, with the browser's own database for storage |
| A computer paired with an Android phone | The phone: each request becomes a sealed message across the pairing |
| A paired computer that took the phone's identity | The computer for friends, circles and its own network; the phone for texts |

> **Key idea.** Changing the answerer changes how the app works while every screen stays the same. That is why a computer paired with a phone shows texts and one on its own doesn't, without a single screen being written twice.

The answerer on an iPhone, a lone computer and a browser is the same code, which speaks the same calls by the same names as Android's side, so the phone's start-up and screens run unchanged on all of them. Only where it keeps things differs: a folder and the Keychain on Apple devices, a folder on Windows and Linux, the browser's IndexedDB in a page (the last chapter of this part).

### The features

Above the network sit the features, each a self-contained part of the app: friends by username, groups, circles and their spaces, calls, notes, the wallet, plugins, the outside networks. Each feature speaks to the network through one narrow surface: send this envelope to that person, or to my own devices, and tell me what arrives. None of them chooses a route or seals anything itself.

### The network layer

At the bottom of the stack is the network layer, which the next chapter covers in full. Its central part is the **switchboard**: it seals each outgoing envelope, picks a route for it, falls back to another when the first can't carry it, opens what arrives, tells copies apart and answers. Below it are the **routes** (the code calls them carriers): the relay's hub, Direct, the local network, SMS and LoRa, each a plug-in that knows how to move bytes and nothing else.

### Storage

Under everything is storage: the app's choices, a secret store for keys, files for larger things, and, on Android, the phone's own databases. The last chapter of this part is a tour of it.

## One app, started differently

Each platform starts the same app with a few switches set before the first screen is drawn:

1. **Is there a phone's channel behind the calls?** On Android, yes. Everywhere else, no.
2. **Is a phone paired?** On a computer, the start-up checks for a saved pairing. With none, the computer becomes a device of its own, exactly as an iPhone is.
3. **Has the paired phone handed over its identity?** If so, the computer runs its own network under that identity and asks the phone only for texts.
4. **Is this a browser?** If so, there is no folder, no helper programs, nothing native, and storage is the browser's.

Then the network is set up, the routes start, and the screens draw.

> **Tip.** If you are trying to understand why a feature exists on one platform and not another, ask two questions: which answerer is in charge here, and which native piece does the feature need? Almost every difference falls out of those two.

## In short

- Uplink is one Dart/Flutter app on six platforms, plus a Rust network core, a C voice library, Go bridges, a browser extension and a Dart relay.
- The Rust core and voice library are libraries inside the app; the bridges are helper processes beside it; the relay is a separate server that never holds a key to a message.
- All rules live in Dart. Native code moves bytes and does arithmetic, which keeps the trusted native surface small.
- Every screen asks one object, and which answerer stands behind it (Android, the device alone, a paired phone) is what makes the platforms differ.
- The network layer sits at the bottom: features hand it envelopes; it seals, routes and opens them.

[^1]: The core's own README lists what it never does: no address lookups, no DHT, no talking to servers the app did not name. The Direct route itself is covered in Part Three.
[^2]: All of Uplink's repositories have been MIT-licensed since 2026-12-10, except most of the bridges repository, which is AGPL because it is built on mautrix.
[^3]: By default the extension holds its keys only in the browser's session storage, gone when the browser closes; "Stay signed in" keeps them on disk in the extension's own area. It never keeps your password.
[^4]: The public repositories are under github.com/UplinkMessenger (formerly Satellite-im). The first parts were split out on 2026-12-05; the cryptography, the offline routes, the plugin kit and the voice engine followed on 2026-12-10. The Discord voice bot, which once had a repository here too, was retired the same day.
