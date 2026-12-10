# Lock the app

> A PIN, and your fingerprint or face, before anyone sees your messages.

Lock the app with a PIN, and your fingerprint or face where the device has one, so someone picking up your unlocked phone or sitting at your computer can't read your messages. It's in **Settings › Security › Lock the app**.

## Set a PIN

1. **Open Settings › Security**

   **Lock the app** is the last of the switches. Press the row for its page, then **Set a PIN**.
2. **Type it twice**

   Four to eight digits.
3. **Choose how soon it locks**

   **Lock after**: at once, after 1 minute, after 5 minutes or after 1 hour away. On a computer, that's how long the app is hidden or behind another window; behind another window it takes at least ten seconds.
4. **Add your fingerprint or face, if you like**

   **Unlock with fingerprint or face** uses the one your device already knows. Your PIN always works too.

*Picture of the app: With a PIN set.*

## While it's locked

- The app shows **Uplink is locked** and asks for your PIN, or your fingerprint or face.
- Notifications still arrive, but say **New message** without the words.
- On Android, while a PIN is set, the app switcher shows nothing of the app and screenshots of it are off.
- A friend's call can still be answered or declined from the lock screen.
- After five wrong tries you wait before trying again: 30 seconds, then a minute, 5 minutes, 15 minutes, and an hour from the ninth.

## What it is, and isn't

The lock is a door on the app's screens. It doesn't scramble what the app keeps: someone who can read the device's files isn't stopped by it. For that, use your device's own lock and disk encryption, which phones and most computers have on.

Your PIN is never kept. The app keeps only a scrambled check of it (a salted Argon2id hash), where the device keeps its secrets: Android's vault, the Keychain on a Mac or iPhone, the app's own folder on Windows and Linux. Nobody can read it back or reset it, not even Uplink.

The lock also guards a few things that matter: signing a new device in from your phone, and [starting over with new keys](https://uplinkmessenger.com/docs/start-over/), ask for it first.

## Forgot your PIN?

Tap **Forgot your PIN?** on the lock screen. Since nobody can reset it, the way back in is to delete what the app keeps on that device, and sign in again with your recovery words or password:

- **An iPhone, a computer on its own, or a browser**: **Sign out and delete everything here**. Your conversations, spaces and choices on that device go, with its sign-ins to other networks and its call recordings.
- **An Android phone**: in Android's **Settings › Apps › Uplink › Storage**, clear its storage. Your texts stay in Android's own store.
- **A computer paired with your phone**: close Uplink, delete its folder, open it and pair again. Your phone keeps everything of its own.

---

This page on the web: https://uplinkmessenger.com/docs/app-lock/
