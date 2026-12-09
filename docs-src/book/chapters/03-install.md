# 2. Installing Uplink and the first run

Uplink does not come from an app store. You download it straight from **satellite.im**, and once it is installed it keeps itself up to date. This chapter covers installing it on each kind of device, keeping it updated, and what happens the first time you open it. Some of the screens you meet here are ones you will only ever see once, so it is worth knowing what they are for.

## Why not an app store?

There are a few reasons, and they shape what you will see during installation.

- **Speed.** Uplink releases often, sometimes several times a day while a feature is being finished. An app store's review would hold each one back for days.
- **What the app is allowed to do.** On Android, an app installed from Google Play has to justify to Google why it reads text messages, and the rules make a full texting app hard to ship there. Installed directly, Uplink can be your texting app.
- **Control.** Every update is signed with Uplink's own release key, and the app checks that signature before installing anything. You are trusting Uplink's key, not a store's.

The cost is a few extra screens the first time, where your device asks whether you really meant to install something from the internet. They are normal, and the steps below say what to tap.

> **Note.** An App Store version for iPhone (and a store version for Mac) has been prepared. It leaves out a few things the store does not allow, such as the Stardust shop, and adds a way to delete your account from inside the app. As of this book it has **not** been released.

## On an Android phone

1. On your phone, open **satellite.im/uplink.apk**, or go to satellite.im and tap **Download for Android**.
2. Open the downloaded file from your notifications, or from **Files › Downloads**.
3. The first time, Android says your browser is not allowed to install apps. Tap **Settings**, switch on **Allow from this source**, go back and tap **Install**. This permission is for your browser, not for Uplink, and you can switch it off again afterwards.
4. If **Play Protect** asks about an app it does not recognise, tap **More details**, then **Install anyway**. It asks because Uplink did not come from the Play Store, not because it found anything wrong.
5. Open Uplink.


<figure>
<m-screen title="Install unknown apps" back>
  <m-section>
    <m-row icon="globe" hue="blue" label="Chrome" hint="Your browser"/>
    <m-row icon="shield-check" hue="green" label="Allow from this source" switch="on" tap/>
  </m-section>
</m-screen>
<figcaption>Android asks once whether your browser may install apps; switch it on, then go back and tap Install.</figcaption>
</figure>

### Restricted settings

Android treats apps installed from outside the Play Store with extra caution. Two powerful permissions, being your default texting app and reading other apps' notifications, are blocked for them until you unlock them. If you try to make Uplink your texting app and Android refuses, Uplink offers **Open Android's page for Uplink**. On that page, tap the **⋮** menu at the top right, choose **Allow restricted settings**, confirm with your fingerprint or PIN, and go back and try again. You only do this once.

### Updates on Android

Uplink checks for new versions itself. The first time it has one to install, Android asks whether Uplink may install apps, just as it asked your browser. Say yes. From then on updates download in the background, and the app asks you to install each one.

## On a Mac

1. Download **uplink-mac.dmg** from satellite.im. It runs on both Apple silicon and Intel Macs, with macOS 12 or later.
2. Open the disk image and drag **Uplink** into **Applications**.
3. Open it from Applications.

The app is signed with Uplink's developer certificate and notarised by Apple, so it opens without a warning. From then on it updates itself.

## On Windows

1. Download **uplink-setup.exe** from satellite.im. It is for Windows 10 and 11.
2. Run the installer and follow it.
3. Open Uplink from the Start menu.

The installer is signed. Since early December, Windows and Linux updates are taken only if Uplink's release key has signed them; an unsigned update is never even downloaded.

## On Linux

Uplink for Linux is built for 64-bit PCs (x86-64). There are two downloads.

- **uplink-linux.deb** for Ubuntu, Debian, Linux Mint, Pop!_OS and their relatives. Open it with your software centre, or run `sudo apt install ./uplink-linux.deb`. It works on Ubuntu 24.04, and it pulls in the graphics libraries it needs.
- **uplink-linux-x64.tar.gz** for any other distribution. Unpack it anywhere you own, such as a folder in your home directory, and run the program inside it. It needs GTK 3, libmpv (version 1 or 2, whichever is installed) and OpenGL ES, which most desktops already have.

On tiling Wayland desktops, Uplink hides its own header bar so it fits in like other windows.

### Updates on Linux

The Linux app looks for a new version as it opens, and every hour after that, and downloads it by itself. What happens next depends on how you installed it.

- **The .tar.gz folder.** The new version is unpacked beside the old one. In **Settings › About › Updates**, press **Restart to update** and it swaps in the new one and opens it. If you do not, it swaps the next time you open the app.
- **The .deb package.** Installing a package needs your password, which the app does not have. It downloads and checks the new `.deb`, and then **Settings › About › Updates** shows the one command that installs it, with a **Copy the install command** button. Paste that into a terminal, then open Uplink again.

## In a web browser

You can use Uplink without installing anything at **satellite.im/app**. It has friends, circles, calls and Files spaces. It is handy on a computer that is not yours, but it is the least capable version.

- A browser keeps neither your recovery words nor your password's key, so it asks for your password whenever it needs your key.
- It cannot route through Tor or use the VPN.
- It has no built-in wallet.
- Anything else running in the page, such as a browser extension you have allowed on it, could in principle read what the app keeps there.

On a shared computer, use a private window, and sign out when you are done. Signing out of a browser deletes everything Uplink kept in it.

## On an iPhone

The iPhone app is **not out yet**. When it is, it will have friends, circles, calls and files, but not your texts.

## Keeping Uplink up to date

Uplink's updates are meant to be something you hardly notice. On a computer, where it can install itself:

1. The update downloads silently in the background. Computers check every hour.
2. When it is ready, a small tab appears over the message box of whatever conversation you have open: **Uplink 0.13.43 is ready**, with **Relaunch now**. A cross closes the tab for that version.
3. If you ignore it, the update goes in the next time the app restarts. An update interrupted by a restart is fetched again when the app starts.

Where the app cannot install the update itself, the tab says the version **is out** and offers **Update now**, which opens the download.

**Settings › About › Updates** has the automatic-updates switch and a **Check now** button. **Settings › About** also has **What's new**, the full list of changes in every release, newest first. The first time the app opens after an update, it shows you the lines you have not seen yet.


<figure>
<m-screen title="Maya Chen" back wide>
  <m-bubble from="them" name="Maya" time="4:10">Did the update come through?</m-bubble>
  <m-section><m-row icon="download" hue="green" label="Uplink 0.13.43 is ready" hint="Restart to use it" value="Relaunch now" tap/></m-section>
  <m-field placeholder="Message Maya"/>
</m-screen>
<figcaption>On a computer, a finished update waits as a small tab over the message box.</figcaption>
</figure>

### When an update is required

Sometimes a change to the relays means old versions can no longer work properly. Rather than letting an old app quietly miss messages, the relays can name a minimum version. An app older than that shows a full screen, **Update Uplink to keep going**, and nothing else is reachable until the update is in.

- On a computer it downloads the update and restarts into it by itself, unless installing needs your password. **Relaunch now** and **Try again** are there if it waits.
- On Android it asks Android to install the update.
- Where neither works, **Download from satellite.im** opens the website.

Nothing in the app underneath is lost; it is simply out of reach until you update.

## The first time you open it

The first launch is deliberately short. Uplink's designers decided that a new app should ask for as little as possible before letting you in, so there are only two steps: a username, then your recovery words. Everything else waits in Settings until you want it.

### The splash

As the app starts, Uplink's logo turns once on a plain background. It is capped at eight seconds and skipped entirely if you have asked your device for reduced motion.

### Step one: pick a username

<figure>
<m-screen>
  <m-p>Pick a username. It is how people find you, and the name they see.</m-p>
  <m-field label="Username" value="alex"/>
  <m-btn kind="primary" tap>Continue</m-btn>
  <m-p>Already have an account?</m-p>
  <m-btn kind="secondary">Sign in</m-btn>
</m-screen>
<figcaption>The first screen asks for one thing: your username.</figcaption>
</figure>


The first screen says: *Pick a username. It is how people find you, and the name they see.*

Your username is your handle on Uplink's network, like `@maya`. It must be unique, and the app checks that as you type. It also becomes your display name, the name people see on your messages, until you change it in **Settings › Me › Profile**. This was a deliberate simplification: earlier versions asked for a separate display name and password up front, and people stumbled.

If you already have an Uplink account, do not make a new one. Under the field is **Already have an account?** with **Sign in**. Chapter 3 explains the ways to sign in.

When you press **Continue**, Uplink claims the username on the relay's directory and makes your account on the spot. Your account is a key made from twelve recovery words, which come next.

> **Note.** In a web browser, this screen also asks for a **password**. A browser cannot safely keep your recovery words, so the password is how your account comes back to it. Installed apps make the account without a password; you can set one later.

### Step two: your recovery words

Uplink now shows you **twelve words**. They are your account. Not a backup of it, not a hint for it: the actual key, written in a form people can copy down. Chapter 3 explains why this matters so much. For now:

1. **Write them down**, on paper, in order, and keep them somewhere safe. Make sure nobody can see your screen while you do.
2. Press **I've written them down**.
3. Check them, by tapping the words in order or typing three of them. **See the words again** takes you back if you need to look.


<figure>
<m-screen title="Write these down" back>
  <m-words/>
  <m-btn kind="primary" tap>I've written them down</m-btn>
</m-screen>
<figcaption>Your twelve recovery words. Yours will be different; write them on paper.</figcaption>
</figure>

There is also **Skip this check**. Uplink lets you skip because forcing people to write down twelve words before they have even seen the app makes many of them give up. But skipping has a cost: until you write the words down, losing your device can mean losing your account. You can see them again any time in **Settings › Me › Account › Show recovery words**. Do it soon.

That is the whole of the first run. You are in.

## What happens next

A few things appear in the first minutes, once each.

**The Alpha testers banner.** A new install gets one banner across the top inviting you to the Alpha testers circle, with **Join**. That circle is where people testing Uplink talk to each other and to the team, and where problems get reported. It shows once, after you have a username.

**A welcome gift.** The relay gives every new account **1,000 Stardust**, Uplink's points, with a card saying "Welcome to Uplink". You get it once per account. Part Six explains what Stardust is for. You will notice its count, a small gold star, at the top of the window on a computer.

**Asking for a username later.** If you somehow reach the app without a username (an old phone set up before usernames were asked for, or one that gave its username up), a drawer slides up explaining what a username is for, with a field, **Save** and **Not now**. Not now puts it off for a week.

## Your texts, on Android

On an Android phone, Uplink can handle your text messages, but it no longer asks about them on the first run. They stay off until you choose. The reasoning: many people try Uplink for its friends and circles first, and being asked to replace your texting app before you have seen anything else is a big ask.

When you are ready, open **Settings › This phone › Texts**. You have two choices.

| Choice | What happens | Good for |
|---|---|---|
| **Set as default SMS app** | Uplink sends and receives your texts and picture messages. Android asks you to confirm. | Making Uplink your one texting app. |
| **Use beside Google Messages** | Google Messages stays your texting app. Uplink reads your texts and its notifications and shows them alongside everything else. | Trying Uplink first, or keeping RCS chats working. |


<figure>
<m-screen title="Texts" back>
  <m-p>How should Uplink handle your texts?</m-p>
  <m-btn kind="primary" tap>Set as default SMS app</m-btn>
  <m-btn kind="secondary">Use beside Google Messages</m-btn>
</m-screen>
<figcaption>Settings › This phone › Texts: be your texting app, or sit beside Google Messages.</figcaption>
</figure>

Either way, nothing is deleted. Your texts stay in Android's own message store, where any texting app can read them, so you can switch back at any time from **Settings › Messages** or from Android's **Settings › Apps › Default apps**.

### Coming from Google Messages or Samsung Messages

If you make Uplink your texting app, a card appears: **Coming from Google Messages? Do this first.** Take it seriously. Google Messages uses RCS (Rich Communication Services) to send "chats" to other RCS phones over the internet instead of as SMS. While RCS is still switched on for your number, other RCS users' phones keep sending you RCS chats. Those never arrive as texts, so they seem to vanish. The card's button opens the right setting. In Google Messages that is your profile picture, then **Messages settings › RCS chats**, switched off.

Part Two goes into texts, RCS and living beside Google Messages in more detail.

### What Uplink asks permission for

Android asks you to grant permissions as features need them, not all at once.

| Permission | Why |
|---|---|
| Texts (SMS and picture messages) | To show, send and receive them. Only if you turn texts on. |
| Contacts | For names and pictures, and to find which of your contacts use Uplink. Read on the phone only. |
| Notifications | To tell you when a message comes. |
| Microphone and camera | Only when you record a voice message, take a picture, or join a call. |
| Install apps | So Uplink can install its own updates. |

## The walkthrough

Uplink has a short illustrated walkthrough of what the app does: a page at a time, each with a band of bright colour drifting behind its icon, and a friendly recorded voice reading each page aloud. You can switch the voice off with **Voice off** at the top. If you want to see it again, or never saw it, find it in **Settings › About**.

## If something goes wrong

Two places help when the first run does not go smoothly.

- **Share feedback**, at the top of the window on a computer and in Settings on a phone, sends the Uplink team a report with up to three screenshots. Chapter 5 describes it.
- **Settings › Developer** (hidden until you tap Settings › About › Version twelve times) has **Copy report**, a log of what the app tried, which never includes what your messages said. If someone helping you asks for a report, this is it.

With the app installed and your account made, the next chapter explains what that account actually is.
