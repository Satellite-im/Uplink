# Install the app

> Get Uplink on an Android phone, a Mac, a Windows PC or a Linux computer.

Uplink comes straight from [satellite.im](https://satellite.im/), not an app store, and keeps itself up to date once it's installed. Or open it in a browser with nothing to install: [In a browser](https://uplinkmessenger.com/docs/install/#web).

## On an Android phone

1. **Download it**

   On your phone, open [satellite.im/uplink.apk](https://uplinkmessenger.com/uplink.apk) (or tap **Download for Android** on satellite.im).
2. **Let your browser install it**

   Open the downloaded file from your notifications or **Files › Downloads**. The first time, Android says your browser can't install apps: tap **Settings**, switch on **Allow from this source**, go back, and tap **Install**.

   *Picture of the app: Android's own setting, per app.*
3. **Say yes to Play Protect**

   If Play Protect asks about an app it doesn't know, tap **More details**, then **Install anyway**. It asks because the app isn't from the Play Store, not because something is wrong.
4. **Open it**

   The welcome opens. Carry on with [The first time you open it](https://uplinkmessenger.com/docs/first-run/).

> **Android 13 and later: restricted settings.** Apps installed from outside the Play Store can't be your texting app, or read notifications, until you allow it. When Uplink asks, tap **Open Android's page for Uplink**, then **⋮ › Allow restricted settings**, and try again.

## On a Mac

1. **Download the disk image**

   Get [uplink-mac.dmg](https://uplinkmessenger.com/uplink-mac.dmg) from satellite.im. It runs on Apple silicon and Intel Macs, macOS 12 or later.
2. **Drag it to Applications**

   Open the disk image and drag **Uplink** onto **Applications**.
3. **Open it**

   Open it from Applications. It's signed and checked by Apple, so it opens without a warning. It updates itself from then on.

## On Windows

1. **Download the installer**

   Get [uplink-setup.exe](https://uplinkmessenger.com/uplink-setup.exe) from satellite.im. For Windows 10 and 11.
2. **Run it**

   Run the installer and follow it. Then open **Uplink** from the Start menu. It updates itself from then on.

## On Linux

1. **Download it**

   On Ubuntu, Debian, Linux Mint, Pop!_OS and their family, get [uplink-linux.deb](https://uplinkmessenger.com/uplink-linux.deb). On any other Linux, get [uplink-linux-x64.tar.gz](https://uplinkmessenger.com/uplink-linux-x64.tar.gz). For 64-bit PCs (x86-64).
2. **Install it**

   Open the .deb to install it with your software centre, or run `sudo apt install ./uplink-linux.deb`; it brings what it needs with it. With the .tar.gz, unpack it anywhere and run `ghost-messaging` in its folder; it needs GTK 3, libmpv (either version, 1 or 2) and OpenGL ES (`libgles2` and `libegl1`), which most desktops have. Ubuntu 22.04 and 24.04 both work.
3. **Open it**

   Open **Uplink** from your apps. It looks for updates itself from then on (see [Updates on Linux](https://uplinkmessenger.com/docs/install/#linux-updates)).

## In a browser

Open [satellite.im/app](https://uplinkmessenger.com/app) in a browser on any computer. It has your friends, circles, calls and Files spaces, with nothing to install. Sign in with your username and password (a browser doesn't keep your recovery words, so it asks for a password when you make an account there too).

Some things need the app: your texts, Tor, the VPN, a relay of your own, the Uplink wallet and screenshots in **Share feedback**. A browser is also a device of your account until it signs out: see [Devices, password and signing out](https://uplinkmessenger.com/docs/account/#manage).

## On an iPhone (Coming soon)

The iPhone app isn't out yet. When it is, it'll have friends, circles, calls and files, but not your texts: Apple doesn't let apps send or read texts outside the EU.

## Updates

The app checks for updates itself: a computer as it opens and every hour after. Where **Automatic updates** is on, it downloads the new version quietly, then says **Uplink 0.13.x is ready** with **Relaunch now**. On a computer's wide window that news is a tab over the open chat's compose box, with the download's progress and a cross that puts it away for that version. Where the app can't fetch it itself, it says the version **is out**, with **Update now**. After each update, **What's new** lists what changed; find it again in **Settings › About**.

Windows and Linux take an update only when it's signed with Uplink's release key: an unsigned one is never downloaded. A Mac's is signed and checked by Apple. Updates always download straight from Uplink, never through Tor, a relay hop or the VPN.

*Picture of the app: Settings › Updates on the phone.*

On Android, the first update asks you to allow Uplink to install updates; say yes, the same as for your browser above.

### When a version is too old

Now and then a version of Uplink gets too old to keep working with Uplink's relays. Rather than quietly losing messages, it covers the app with **Update Uplink to keep going**: "This version no longer works with Uplink's relays." **Update now** fetches the new version (then **Relaunch now**), **Try again** looks again, and **Download from satellite.im** opens the download page. A computer restarts into the update by itself unless installing it needs your password. This is on Android, Mac, Windows and Linux.

### Updates on Linux

Uplink for Linux looks for a new version as it opens and every hour, and downloads it by itself. What happens next depends on how you installed it:

- **The .tar.gz**: the new version is unpacked beside the old one. Click **Settings › Updates › Restart to update** and it swaps in the new one and opens it. If you don't, it does the same the next time you open the app. This needs the folder you unpacked it into to be yours, such as one in your home folder.
- **The .deb**: installing a package needs your password, so the app can't do it alone. It downloads and checks the new .deb, then **Settings › Updates** shows the one command that installs it, with **Copy the install command**. Paste it into a terminal, then open Uplink again.

Versions up to 0.12.12 didn't update themselves on Linux. Install the new one once by hand, and it updates itself from then on.

---

This page on the web: https://uplinkmessenger.com/docs/install/
