# Your account

> Create an account, keep your recovery words safe, and sign in on another device.

An Uplink account keeps who you are: your username, friends and circles. With it you can sign in on another device and be the same you there, or get everything back on a new phone. Your texts aren't part of it; they stay in your phone's own store.

## Create an account

You make one the first time you open Uplink: pick a username and tap **Continue**. Your account is made then and there, without a password. In a browser, the first screen asks for a password too, since a browser keeps no recovery words.

1. **Pick a username**

   The username is how people find you, and the name they see until you set another in **Settings › Me**.

   *Picture of the app: The first screen.*
2. **Write down your 12 recovery words**

   Uplink shows 12 words. Write them down, on paper, in this order, and keep them somewhere safe. Make sure nobody can see your screen.

   *Picture of the app: Your words will be different. Never type them into a website or tell them to anyone.*

   > **The words are the account.** Anyone with your 12 words can sign in as you, and without them (or your password) nobody, not even us, can get your account back. Uplink will never ask for them except to sign in.
3. **Check them, or skip**

   Tap them in order, or type three of them. **See the words again** takes you back. **Skip** goes straight on; you can see your words again any time with **Settings › Me › Account › Show recovery words**.

### Set a password, when you want one

Your words sign you in anywhere. To sign in with your username instead, set a password: **Settings › Me › Account › Set a password**, hinted **To sign in on another device with your username**. It's at least 10 characters and stretched on your device first, so this takes a moment. Once it's set, the row becomes **Change password**.

Set Uplink up long ago and have no account yet? Make one in **Settings › Me › Account › Create an account**.

No username yet? A drawer asks for one, with **Save** and **Not now**; after **Not now** it asks again a week later.

## Sign in on another device

On the new device: **Settings › Me › Account › Sign in to your Uplink account**. Sign in with your username and password, or with your 12 recovery words alone.

*Picture of the app: If your account has a verified number, a code is texted to it as well.*

### Or scan a code with your phone

If your Android phone is already signed in, it can sign the new device in for you, with nothing to type.

1. **Show the code on the new device**

   On its sign-in screen, choose **Phone**. It shows a QR code. The code holds nothing of your account, and a new one takes its place every two minutes.
2. **Scan it with your phone**

   On the phone: **Settings › Me › Account › Sign in a new device**, and point the camera at the code. The scanner in **Settings › Computers** reads it too.
3. **Compare the six digits**

   Both show six digits. If they are the same, tap **They match, sign it in** on the phone. If they differ, tap **They don't match**: nothing is sent.
4. **Unlock**

   The phone asks for its lock first: your Uplink PIN or fingerprint if you lock the app (**Settings › Security › Lock the app**), otherwise the phone's fingerprint or face. A phone with neither asks for your account's password. Then the new device signs in. No texted code is asked.

> **Only for a device in front of you.** Saying yes signs that device in as you, with everything of your account. Never do it for a code someone else shows you or sends you, whoever they say they are. A device signed in this way is listed under **Signed in on these devices**, where you can remove it.

Scanning works from an Android phone for now.

## Devices on different relays

Each device picks the nearest of [Uplink's relays](https://uplinkmessenger.com/docs/relays/), so your phone and your computer may be on different ones. From 0.13.39 that doesn't matter: every device of your account also meets in a room of its own that only your devices can join. Copies of what you send, read marks, catching up, vouches, profile changes and calls go both ways, by the relay and by that room. A copy is sent again until another of your devices says it has it. Update every device to 0.13.39 or newer for this.

> **Signing in replaces what's on the device.** Signing in makes the device your account. Anything on it from before, as someone else, is replaced, and the app starts again. Your texts are not touched.

## Devices, password and signing out

Everything is in **Settings › Me › Account**:

- **Set a password** or **Change password**: your backup is sealed again with the new one. Your recovery words stay the same.
- **Not on your list**: every half hour, a device holding your recovery words compares the devices it hears from with this list. A device that isn't on it, has been busy for six hours or more and has made fresh keys gets you a warning: a notification on Android, a row in **Settings › Me**, and a **Not on your list** section here. If it's yours after all, tap **It's mine**. If it isn't, see [Start over with new keys](https://uplinkmessenger.com/docs/start-over/).
- **Signed in on these devices**: remove a device you no longer have. A browser is signed out within a few minutes (or as soon as it's next opened), and a phone or computer the next time it starts: an iPhone, a computer without a phone or a browser deletes everything of your account from itself, other networks' sign-ins and call recordings included; an Android phone, or a computer linked to one, forgets your recovery words and its keys for circles and forward secrecy, and keeps its username, friends and conversations. Each browser you sign in on, and each private window, is a device here until it signs out or you remove it.
- **Sign out of this device**: the device becomes someone new. Your friends and circles stay with your account and come back when you sign in again. On an iPhone or a computer without a phone, your conversations, spaces and choices stay on the device unless you choose **Sign out and delete everything here**, which also signs out of your other networks there and deletes its call recordings; on an Android phone your texts and conversations stay.
- **Sign out of this browser**: in a browser, everything of your account is deleted from it, always.

> **In a browser.** A browser keeps neither your recovery words nor your password's key, so it asks for your password to show the words, change the password, list or remove your devices, and bring your backup up to date (**Update your backup**). Everything else it keeps is sealed with a key the browser holds for the page, but anything running in the page, such as a browser extension allowed on it, could open it. It keeps a copy of your backup sealed with your password, which someone who got it could try passwords against, so make your password long. Signing out deletes everything from the browser, but the browser may keep the deleted bytes among its own files for a while: on a computer others use, use a private window, or clear the browser's data for the app.

---

This page on the web: https://uplinkmessenger.com/docs/account/
