# 27. The browser extension and what it implies for trust

Five of the networks in Chapter 72 (Messenger, Instagram, Discord, X and Slack) have no way in for other apps, so Uplink signs in to them with a browser's own session. Doing that by hand means opening the site in a private window, copying a request out of the browser's developer tools, and pasting it into Uplink, on every device. The Uplink keys extension does it once, in the browser, for every device on the account. Google Messages' Google-account setup uses it too.

The extension is small, but it holds more than its size suggests, and the second half of this chapter is about what trusting it means.

## The shape

```
  Chrome (or Edge, Brave ...)                       each device of the account
  +----------------------------------+              +------------------------+
  | the sites, signed in as usual    |              | reads the slot back    |
  |  messenger, instagram, discord,  |              | as it reaches the relay|
  |  x, slack                        |              |   |                    |
  |       | cookies; Discord's and   |              |   v                    |
  |       | Slack's token from their |              | for each network not   |
  |       v own requests             |              | signed in here: switch |
  | Uplink keys (background worker)  |              | it on, hand the helper |
  |  signed in to the Uplink account |              | the cookies            |
  |  seals the sign-ins              |              +-----------^------------+
  +----------------|-----------------+                          |
                   |  one sealed blob per account               |
                   v                                            |
        Uplink relay hub: keeps the sealed slot, can't open it -+
```

The extension signs in to the person's Uplink account, watches for sign-ins to the listed networks in the same browser, seals them, and keeps them in one slot on the relay. Every device of the account reads that slot back when it connects and, for each network it isn't signed in to yet, switches that network's plugin on and signs in with the cookies: exactly what a pasted sign-in does. The same slot carries sign-ins made in the app on one device, for the others, and the plugins sync of Chapter 71.

## How it works

### Joining the account

The extension is, in effect, another device of the account. The person signs in to it with their Uplink username and password, and a texted code where the account has a verified number. Recovery words aren't offered, by design.

To get there, the extension reimplements the app's account cryptography in the browser, constant for constant, so that it derives the same keys the app does:[^1]

1. The password is stretched with Argon2id, as the app does, and proves itself to the relay so the relay hands over the account's password-sealed backup.
2. The backup is opened locally. It carries the account's seed and the identity's private key, the P-256 identity that all the account's devices share, and the secret from which the key the sign-ins are sealed with is derived.
3. The extension connects to the relay's hub as that identity, as a device of the account.

The password is used the moment it is typed and never kept.

### Reading the sign-ins

The extension asks for three browser permissions and no more:

| Permission | Why |
|---|---|
| Cookies, for the listed networks' domains only | To read their sign-in cookies, including the ones marked httpOnly, which a page's own scripts can't see |
| Web requests | Discord and Slack keep their sign-in in a token sent with each request, not in a cookie |
| Storage | To hold its own session |

It reads nothing from other sites and nothing from the pages themselves. Discord and Slack need one of their pages opened after signing in, so the extension sees the token in a request. A few seconds after a network's cookies change (a new sign-in, or the site rotating them), the extension seals and syncs again by itself, so a fresh sign-in reaches the other devices without a click.

Google Messages is set up apart. With the person's permission to run in Incognito, the extension opens a private window of its own on Google's sign-in, takes the Google sign-in from that window once the person has signed in, and closes it. It never reads the browser's own Google sign-in. On the device, the person then chooses to use the Google sign-in from the browser, and taps the emoji Google Messages on the phone asks for; that last tap is Google's and can't be skipped.

### Sealing

The sign-ins are sealed with AES-256-GCM, under a key derived with HKDF from a secret held in the account's backup, which only the account's devices can open: a fresh 12-byte nonce, then the ciphertext and its tag. The relay keeps one sealed blob per account, keyed by the account's shared identity. Last writer wins, so the extension, and each device that shares a sign-in, reads the blob, merges its change, and writes it back.

> **Key idea.** The relay holds a sealed blob it can't open and can't forge, since AES-GCM is authenticated and the key comes from secrets the relay never has. The worst a relay can do is withhold the blob or keep an old one.

### What the extension keeps

| What | Where | For how long |
|---|---|---|
| The account's identity key and the seal key | In memory (the browser's session storage), by default | Until the browser closes. With "Stay signed in", on disk in the extension's own storage, which no page can read |
| Discord's and Slack's tokens | In memory only | Until the browser closes, or Sign out, or that network's Forget |
| A SHA-256 of each network's cookies | The extension's own storage | To notice when a sign-in changes, without keeping the cookies themselves |
| The password | Nowhere | Used once and discarded |

Earlier versions kept the tokens and the synced cookies' values on disk; version 0.2.3 removes them as it starts.[^2]

Forget, on a network, stops it syncing until its Sync is pressed again. Signing out of the extension, or removing it, stops everything; the devices keep the sign-ins they already have until the person signs out of those networks in Uplink.

## What trusting it means

The extension is convenient because it concentrates things. It is worth being exact about what that concentration is.

### It is a device of the account

While signed in, the extension holds the account's identity key and the key that opens every synced sign-in. Anything that could read the extension's memory, or its storage with "Stay signed in" on, could connect to the relay as the account and open those sign-ins. That is the same power a stolen phone or computer of the account would give. Part Two's threat model applies to the browser exactly as it does to any other device.

> **Careful.** "Stay signed in" moves those keys from memory to disk. It saves typing a password after each browser restart, at the cost of leaving a device's worth of keys in the browser profile. On a shared or lightly protected computer, leave it off.

### A synced sign-in is the account on that network

The cookies the extension carries are full sessions on Messenger, Instagram, Discord, X and Slack. Anyone holding them can act as the person there, until the network expires them or the person signs out of the browser. Sealing protects them in transit and on the relay. It doesn't make them less powerful once opened on a device. Every device of the account holds every synced session.

### It reads what the browser already has

The extension adds no new exposure *to the networks*: it reads cookies the browser already holds, and they're used the way the sites use them. Any other extension in the same profile with cookie access to those domains could read them too. So the browser profile is the real boundary, and a profile with untrusted extensions in it is a weak place to keep these sign-ins, with or without Uplink's.

### It isn't in a store

The extension isn't in the Chrome Web Store yet. A person downloads a zip from Uplink's site and loads it unpacked in Developer mode. No store review stands between the build and the person, and there are no automatic updates: a fix arrives only when they load a new copy. Its relay is fixed when it is built, so someone running their own relay builds their own copy.

> **Not yet.** A Chrome Web Store listing is prepared but not published, and the build has a Firefox target that isn't offered. The documentation page offers version 0.2.6, built from the source as it stands.

### Who can see what

| Party | Sees |
|---|---|
| The networks | The same sign-in a browser uses, now from several devices |
| Uplink's relay | That an account keeps a sealed blob, its size, and when it changes. Not what is in it |
| The extension | The listed networks' sign-ins in this browser, and, while signed in, the account's identity and seal keys |
| Each device of the account | Every synced sign-in |
| Other extensions in the same profile | Whatever their own permissions allow. Cookie access to those domains reaches the same cookies |

> **Why it's built this way.** The alternative was asking people to copy a request from developer tools onto every phone and computer. That is easy to get wrong, and the copied text sits in clipboards and notes apps in the clear. The extension trades that for one more device on the account, whose keys live in memory by default, and one sealed blob on a relay that can't read it.

## In short

- The extension reads sign-ins to Messenger, Instagram, Discord, X and Slack in the browser (and a Google sign-in from a private window of its own), seals them with AES-256-GCM under a key only the account's devices can derive, and keeps them in one slot on the relay; every device of the account signs in from it.
- It joins the account with the username and password, reimplementing the app's account cryptography, and while signed in it holds the account's identity key and seal key: it is a device of the account.
- It asks only for cookie access to the listed domains, web requests (for Discord's and Slack's tokens) and storage. Keys and tokens live in memory unless "Stay signed in" is on.
- The relay can't read or forge the blob; it can only withhold it or keep an old copy.
- It is loaded unpacked, outside any store, with no automatic updates, and the browser profile it lives in is its real security boundary.

[^1]: The account's seed comes from its recovery words by BIP-39; the account key is secp256k1, the shared device identity P-256 by HKDF-SHA256; the password key is Argon2id. Part Two covers these keys. The extension's crypto is checked by tests against the same vectors, and was checked during development against the live relay, whose hub accepted the handshake.
[^2]: Version history and what each version keeps are in the extension's own notes in its repository. The extension's source is published under the MIT licence.
