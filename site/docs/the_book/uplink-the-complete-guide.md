# Uplink: The Complete Guide

*Every part of the app, from your first message to the relays that carry it.*

By Matt Wisniewski. Written for Uplink 0.13.43. To read on the web: https://uplinkmessenger.com/docs/the_book/ · For a Kindle (EPUB): https://uplinkmessenger.com/docs/the_book/Uplink-The-Complete-Guide.epub

## Before you begin

This book is a long walk through Uplink, from the first screen you see after installing it down to the relays around the world that carry your messages. It is meant to be read from start to finish, the way you might read the manual of a camera you have just bought and want to know properly. By the end you should understand every part of the app: what each thing does, where it lives, why it was built that way, and what it costs you in data, privacy or effort. It is also meant for handing on. If you want someone else to understand Uplink as well as you do, give them this.

It describes **Uplink 0.13.43**, the version released on **8 December 2026**. Uplink changes quickly. In the three weeks before this book was written it went from 0.9.20 to 0.13.43, often with more than one release in a day. So some details here will have moved by the time you read them. The shape of the app changes far more slowly than its details, though, and the shape is what this book is really about. When a detail matters, the book gives the number or the exact place in Settings, so you can check whether it still holds.

### What the book covers

Uplink is one app for the people you talk to. That sounds simple, but it covers a lot of ground, because people talk in a lot of ways. In one app you get:

- your phone's ordinary text messages;
- private conversations with friends who also use Uplink;
- *circles*, which are groups with their own chats, voice rooms and shared files;
- calls with video and screen sharing;
- your chats from Telegram, Signal, WhatsApp, Slack, Discord and others, brought into the same inbox;
- plugins that add to all of the above;
- a points system called Stardust, with a shop for things to wear on your profile;
- a wallet;
- a VPN;
- a network of relays, including ones you can run yourself.

Under all of it sits encryption. Most of what you send is sealed on your device so that only the people it is meant for can open it.

The book takes these one at a time, in nine parts.

| Part | What it covers |
|---|---|
| One: Meeting Uplink | What the app is, installing it, your account and keys, your profile, and how to get around |
| Two: Talking | Texts, writing messages, friends, your other networks, notes, notifications and the dashboard |
| Three: Circles | Circles, spaces, roles, open spaces, SMS spaces, files, blends and Claude |
| Four: Calls | Calls and everything you can do in one |
| Five: Plugins | The plugins that come with Uplink, the Marketplace, and building your own |
| Six: Your look and Stardust | Appearance, Stardust, badges and the shop |
| Seven: Security and privacy | How messages are sealed, hiding where you are, locking the app and starting over |
| Eight: The network | Relays and routes, hosting a relay, the wallet and the VPN |
| Nine: Computers and beyond | The desktop apps, pairing, the browser extension, shortcuts, a look under the hood, and the appendices |

You can skip around if you like. Each chapter stands mostly on its own and says where to look for anything it only mentions. But the parts build on each other a little: the security chapters make more sense once you know what a circle and a relay are, and the network chapters make more sense once you have read about security.

*Picture of the app: Pictures like this one are drawn from the app's own pieces, so they match what you will see.*

### Which devices

Uplink runs on several kinds of device, and not every feature is on every one. The book says so when it matters, but here is the overall picture.

| Device | What you get |
|---|---|
| **Android phone** | Everything, including your text messages (SMS and picture messages, and RCS business messages through Google Messages). |
| **Mac** | Friends, circles, calls, files, your other networks and plugins. Your texts too, once it is paired with your Android phone. |
| **Windows PC** | The same as the Mac. A few network connections (Signal and WhatsApp) work on the Mac first. |
| **Linux** | The same again, for 64-bit PCs, as a `.deb` package or a folder you unpack. |
| **A web browser** | The app at satellite.im/app, with friends, circles, calls and Files spaces. It keeps less on the device, so it asks for your password more often. |
| **iPhone** | Built but **not out yet**. When it is, it will have friends, circles, calls and files, but not your texts. Apple does not let apps send or read text messages outside the EU. |

### Words used in this book

Uplink has a small vocabulary of its own. You will meet each word properly in its own chapter, but it helps to have them all in one place from the start.

| Word | What it means |
|---|---|
| **Conversation** | Any one-to-one or group chat in your Messages list: a text thread, a friend, a group, or a chat from another network. |
| **Friend** | Someone you talk to over Uplink itself rather than by text. You add a friend by their username. |
| **Username** | The name people find you by, like `@maya`. It is yours alone on Uplink's network. |
| **Circle** | A group of people with a sidebar of spaces, a little like a server on Discord or a workspace on Slack. You can be in as many as you like. |
| **Space** | A room in a circle: a chat with a voice room, a text-only chat, a shared folder of files, an open space you walk around in, or an SMS space for people without the app. |
| **Blend** | One space shared by several circles at once. |
| **Relay** | A server that passes sealed messages between Uplink apps. It cannot read them. Uplink runs twenty around the world, and you can run your own. |
| **Route** | A way a message can travel between two Uplink apps: through a relay, directly, over your local network, by text message, or even by LoRa radio. |
| **Recovery words** | Twelve words that *are* your account. Anyone with them is you; without them, or your password, nobody can get your account back. |
| **Connection** or **network** | Another chat service linked into Uplink, such as Telegram or Slack. |
| **Plugin** | An extra you add from Settings › Plugins, either for yourself or, for some, for everyone in a circle. |
| **Stardust** | Uplink's own points. You get some when you join, can send them to friends, and spend them in the shop or on VPN data. |
| **Sealed** | Encrypted so that only the intended people's devices can open it. The book uses "sealed" because that is the word the app uses. |

### How places in the app are written

When the book tells you where something is, it writes the path with a small arrow, like **Settings › Security › Lock the app**. That means: open Settings, then Security, then the row called Lock the app. On a phone you usually tap; on a computer you click. When something can be done by pressing and holding on a phone, the same thing can almost always be done by right-clicking on a computer. The book usually mentions both, but if it only says one, try the other.

*Picture of the app: Settings › Security › Lock the app: the ringed row is the one to press.*

Settings has a search box at the top. It finds any choice by its name, including choices buried several pages deep and choices inside plugins. If you ever cannot find something the book describes, search for it.

### What "not out yet" means

Uplink is in its alpha. A few things described here are built but not yet switched on for everyone, or work only on a test network. The book marks these plainly with phrases like *not out yet*, *coming soon* or *testnet only*. In particular:

- the iPhone app is not out yet;
- the Stardust token and the built-in wallet run on Monad's **test** network, where nothing has real money value;
- the VPN is new in 0.13.43, and does not yet run on iPhone or in a browser.

*Picture of the app: Where something is not out on a device yet, the app says so in place.*

Where a feature can be turned on or off, the book gives its default: what you get if you never touch the switch.

### A note on tone

Uplink's own words are plain, and this book tries to be plain too. It does not try to sell you anything. Where a feature has a cost, such as more data, less battery, or something a server can see, the book says so. Where Uplink is weaker than another app, the book says that too. The aim is for you to understand the app well enough to make your own choices in it.

---

Now, on to Part One.

## Part One: Meeting Uplink

Before you send a single message, it helps to know what kind of thing Uplink is: what it holds, where it keeps things, and who can see what. This part starts with that. Then it walks you through installing the app, making your account, filling in your profile and finding your way around the screen. By the end of it you will have Uplink set up, and you will know why each step asked what it did.

### 1. What Uplink is

Most of us talk to people through too many apps. Texts arrive in one, family in another, work in a third, and the friends you game with in a fourth. Each one has its own inbox, its own notifications, its own idea of who you are, and its own company reading over its shoulder. Uplink starts from a simple idea: one app for the people you talk to, however they reach you, with as little as possible seen by anyone else along the way.

This chapter explains what that means in practice. It describes the main pieces of the app, the principles behind them, how messages actually travel, and what Uplink deliberately does *not* do. Later chapters take each piece in detail.

#### One app for everyone you talk to

Open Uplink and your Messages list holds several kinds of conversation side by side.

**Your texts.** On an Android phone, Uplink can be your texting app, sending and receiving SMS and picture messages. Or it can sit beside Google Messages, showing your texts while Google Messages keeps handling them. Either way, your texts stay in Android's own message store. Uplink never moves them somewhere else.

**Your friends on Uplink.** Anyone else using Uplink can be your friend. You add them by their username, and from then on everything between you is sealed end to end and carried by Uplink's own network. Friend conversations have everything you would expect from a modern messenger: reactions, replies, edits, stickers, pictures, files, voice messages and calls.

**Groups of friends.** Several friends in one conversation, with the same sealing.

**Circles.** A circle is a group of people with a sidebar of *spaces*, much like a server on Discord or a workspace on Slack. A circle for your book club might have a General chat, a voice room for meetings, a Files space for the books, and an SMS space so the member who won't install an app can still join in by text. Circles have roles and permissions, invites, welcome messages, threads and pinned messages. They can host calls with dozens of people, and "open spaces" where you walk around a floor and hear whoever is near you.

*Picture of the app: A circle's sidebar of spaces: a chat, a voice room, files, an SMS space and an open space.*

**Your other networks.** Telegram, Signal, WhatsApp, Matrix, Slack, Discord, Microsoft Teams, Google Chat and others can be linked in, so their chats appear in the same list. You reply from Uplink and the message goes out through that network as usual.

**Notes and the dashboard.** A single note of your own, the same on every device. And, if you turn it on, a dashboard that sums up the last day of everything you missed.

*Picture of the app: One list: a friend on Uplink, a text, a Slack channel and a Telegram chat side by side.*

All of this sits in one list, sorted by what happened last, with the same search, the same notifications and the same keyboard shortcuts. You do not have to remember which app a person uses.

#### The principles behind it

Uplink is built around a handful of commitments. They explain a lot of choices you will meet later.

##### Sealed end to end

Anything one Uplink app sends to another is encrypted on the sending device. Only the receiving devices can open it. This covers friend conversations, groups, circles and their spaces, files, and the copies of your own messages that go to your other devices. The servers in the middle carry sealed packets they cannot open.

Since 0.13.18, Uplink also seals messages with **post-quantum** encryption by default. That protects today's messages even against a quantum computer that might exist years from now. Part Seven explains how the sealing works and what it costs.

There are honest limits. An ordinary text message (SMS) goes through your mobile carrier as SMS always does, so the carrier can read it, unless you and the other person both use Uplink's *encrypted texts* feature. A chat on Telegram or Slack is only as private as Telegram or Slack makes it: Uplink shows it to you, but the message still travels through that company. The book says which is which whenever it matters.

##### Your identity is yours

Your Uplink account is not a row in a company's database that the company can take away. It is a cryptographic key made from twelve *recovery words* that only you hold. Your username points at that key. The server keeps a backup of the key, sealed with your password, which it cannot open. If you lose your words and forget your password, nobody, including the people who make Uplink, can get your account back. Chapter 3 explains this properly. It is the most important thing to understand about the app.

##### The servers know as little as possible

Uplink needs servers. Phones go to sleep, laptops close, and people are on different networks, so something has to hold a message until its recipient comes back. Uplink's servers are called **relays**. A relay passes sealed packets along and holds them for someone who is away, for up to 30 days. It can see that *something* was sent and roughly when, but not what was in it.

Uplink goes further than most messengers to keep even that small amount from piling up:

- link previews are fetched by the relay, so the website never sees your address;
- you can hide your IP address from friends, from the relay, or from both, using Tor or a second relay;
- in a call, your address is never shown to anyone who is not your friend.

##### No ads, open source

Uplink has no ads and does not sell what it knows about you. Its source code is public on GitHub, so anyone can check what it does. The relay is open source too, and you can run your own.

There is one thing it does collect by default, and you should know about it. **Share usage**, in Settings › Privacy, sends anonymous-ish usage events: which buttons are pressed, which pages are opened, how long calls last, which errors happen. They go through the relay to a PostHog analytics project, under your username. They never include what you write, who you write to, phone numbers, or other people's names. The switch is on unless you turn it off, and turning it off stops it completely.

##### It is quick to change

Uplink is in its alpha, and it moves fast. A new version can arrive several times in a day. Each update installs itself, and the first time you open the app afterwards, **What's new** lists what changed, one line per change. You can read the whole history again in Settings › About. When a version becomes too old to work with the current relays, the app says so on a full screen ("Update Uplink to keep going") and updates before letting you carry on, rather than quietly losing messages.

#### How a message travels

To understand Uplink you need a rough picture of how a message gets from you to someone else. It is simpler than it sounds.

Suppose you send a message to your friend Maya. Your app:

1. **Seals it.** It looks up the keys of each of Maya's devices (her phone and her laptop, say) and seals a copy for each. It also seals a copy for each of *your* other devices, so your laptop shows what you sent from your phone.
2. **Picks a route.** Usually that means sending the sealed packets to the relay you are connected to. If Maya's device can be reached more directly (on the same Wi-Fi, or directly over the internet, if you both allow it), it may go that way instead. On an Android phone, if the internet is down, it can even travel as an ordinary text message, and with a LoRa radio board it can travel with no internet or phone signal at all.
3. **Hands it over.** The relay passes the packets to Maya's devices if they are connected. If they are not, it holds them for up to 30 days and delivers them when they come back.
4. **Opens it.** Maya's devices open their copies with their own keys, and her app sends back a receipt so your message shows as delivered, and later as read.

*Picture of the app: Settings › Routes: the ways a message can travel, tried from the top.*

Uplink runs **twenty official relays** around the world, from Seattle and Toronto to Frankfurt, Tokyo, Sydney, Johannesburg and Santiago. Since 0.13.24 they act as one network: your username, your circles, your Stardust and your files are the same whichever relay you are on. Your app picks the nearest relay automatically and moves to a faster one if it finds one, though never in the middle of a call. You can see them all on a world map in Settings › Routes, and pick one by hand if you like.

Anyone can also run a relay. There are two kinds:

- **A circle relay** donates disk space and bandwidth to your own circles. You can run one inside Uplink, in a small Mac app called Uplink Relay, or on a server at home.
- **A fully separate relay** is for people who want their own network entirely.

Part Eight covers all of this.

*Picture of the app: A conversation with a friend on Uplink, sealed end to end.*

#### What runs where

Uplink is one app built for many kinds of device. Most of what you see is the same everywhere, drawn by the same code. A few things differ, and the reasons are usually outside Uplink's control.

- **Android phone.** The fullest version. It is the only one that can send and receive your texts, because only Android lets an app do that. It can also be the "hub" that a computer pairs with to show those texts.
- **Mac, Windows and Linux.** Full Uplink of their own: friends, circles, calls, files, networks, plugins. They can also pair with an Android phone to show and send its texts. Computers have a few extras of their own: a title strip with privacy and VPN controls, a mini call window, and keyboard shortcuts for almost everything.
- **Web browser.** The app at satellite.im/app has friends, circles, calls and Files spaces. A browser cannot keep secrets as safely as an installed app, so it keeps neither your recovery words nor your password's key. It asks for your password more often, and it cannot use Tor, a built-in wallet or the VPN.
- **iPhone.** Built and waiting for the App Store, **not out yet**. When it comes it will have friends, circles, calls and files, but no texts and no Stardust shop, because of Apple's rules.

#### A day with Uplink

Abstract descriptions only go so far, so here is what an ordinary day might look like for someone who has moved their talking into Uplink. Nothing in it is unusual; it is meant to show how the pieces fit together.

In the morning, your phone shows a notification from your friend Maya: her name, her picture and her two unread messages, with **Reply**, **Mark as read** and **Mute** underneath. You reply from the notification without opening the app. Uplink was closed, but it woke up just long enough to open her messages and send yours.

Over breakfast you open the app. Your Messages list has a text from the dentist confirming an appointment (with a button to add it to your calendar, because a plugin spotted the date), a Telegram message from a cousin abroad, and a sign-in code from your bank, which went straight into the **Codes** tab instead of cluttering your conversations. A text from an unknown number offering a "prize" has been quietly moved aside by the spam filter, with no sound.

At work you open Uplink on your laptop. It shows the same conversations, read where you read them on the phone, and your texts too, because the laptop is paired with your phone. Your team's Slack is linked in, so you answer a thread there from the same window. At lunch the book club circle lights up: someone has posted the next reading list in the circle's Files space, and a line in General says a new member just joined, with a **Wave** button to welcome them.

In the evening the book club meets in the circle's voice space. Nine people join from phones and laptops, and one from a browser on a library computer. Someone records the call, with each voice on its own track, and the next morning the Scribe plugin turns the recording into a transcript, entirely on their own device.

Before bed you glance at the dashboard on your laptop, which has summed up the circles and chats you did not get to: three lines about what you missed in each, written by the laptop's own on-device model, with nothing sent anywhere.

At no point in that day did a server read anything you wrote to a friend or a circle. The Telegram and Slack messages went through Telegram and Slack as they always do, and the texts through your carrier. Everything that was Uplink to Uplink was sealed from end to end.

#### Speaking your language

Uplink is translated into 28 languages, chosen in Settings › Appearance › Language. Four of them (Arabic, Persian, Hebrew and Urdu) are read right to left. In those, the whole app is mirrored: the rail moves to the right, arrows point the other way, and drag handles work in reverse.

The app also respects your device's accessibility settings. If you have asked your device for reduced motion, animations stand still: the twinkling Stardust mark, the drifting colours of the walkthrough, the playing nameplates. Text size can be set from 80% to 150%, and it applies to every word in the app.

#### Where Uplink came from

Uplink grew out of an earlier project called Ghost Messaging. You will still see the occasional trace of that name. Plugin files used to end in `.ghostplugin` and look files in `.ghostlook`, and both are still accepted. In early December 2026 the app's home moved to **satellite.im**, which is where you download it, where its documentation lives, and where invites and shared links point. Older links on gogho.st still work. The website is also reachable at uplinkmessenger.com.

#### What Uplink is not

It is worth being clear about a few things Uplink does not try to be.

- **It is not a replacement for the networks it links.** Linking Telegram does not move your Telegram account into Uplink. Telegram still runs it, and its privacy is still Telegram's. Uplink is a window onto it.
- **It is not anonymous by default.** Your friends know your username, and the relay knows your device's address unless you hide it. Uplink gives you tools to hide more (masking your IP address, routing through Tor, the VPN), and Part Seven explains them. But none of them are on unless you choose them.
- **It is not finished.** It is an alpha. Things change, a few things break, and some parts are marked "coming soon". The best place to report something odd is the Alpha testers circle, or **Share feedback**, which is always one click away (Chapter 5).

#### A map of the rest of the book

Now that you know what the pieces are, the rest of Part One gets you set up:

- **Chapter 2** installs Uplink on each kind of device and walks through the first time you open it.
- **Chapter 3** explains your account: recovery words, password, devices, and what happens when you sign in somewhere new.
- **Chapter 4** covers your profile: the name, picture and status people see, your username and number, and the ways you can prove who you are.
- **Chapter 5** shows you how to get around: the rail, Home, the title strip, Settings, and the small gestures that make the app quicker to use.

### 2. Installing Uplink and the first run

Uplink does not come from an app store. You download it straight from **satellite.im**, and once it is installed it keeps itself up to date. This chapter covers installing it on each kind of device, keeping it updated, and what happens the first time you open it. Some of the screens you meet here are ones you will only ever see once, so it is worth knowing what they are for.

#### Why not an app store?

There are a few reasons, and they shape what you will see during installation.

- **Speed.** Uplink releases often, sometimes several times a day while a feature is being finished. An app store's review would hold each one back for days.
- **What the app is allowed to do.** On Android, an app installed from Google Play has to justify to Google why it reads text messages, and the rules make a full texting app hard to ship there. Installed directly, Uplink can be your texting app.
- **Control.** Every update is signed with Uplink's own release key, and the app checks that signature before installing anything. You are trusting Uplink's key, not a store's.

The cost is a few extra screens the first time, where your device asks whether you really meant to install something from the internet. They are normal, and the steps below say what to tap.

> **Note.** An App Store version for iPhone (and a store version for Mac) has been prepared. It leaves out a few things the store does not allow, such as the Stardust shop, and adds a way to delete your account from inside the app. As of this book it has **not** been released.

#### On an Android phone

1. On your phone, open **satellite.im/uplink.apk**, or go to satellite.im and tap **Download for Android**.
2. Open the downloaded file from your notifications, or from **Files › Downloads**.
3. The first time, Android says your browser is not allowed to install apps. Tap **Settings**, switch on **Allow from this source**, go back and tap **Install**. This permission is for your browser, not for Uplink, and you can switch it off again afterwards.
4. If **Play Protect** asks about an app it does not recognise, tap **More details**, then **Install anyway**. It asks because Uplink did not come from the Play Store, not because it found anything wrong.
5. Open Uplink.

*Picture of the app: Android asks once whether your browser may install apps; switch it on, then go back and tap Install.*

##### Restricted settings

Android treats apps installed from outside the Play Store with extra caution. Two powerful permissions, being your default texting app and reading other apps' notifications, are blocked for them until you unlock them. If you try to make Uplink your texting app and Android refuses, Uplink offers **Open Android's page for Uplink**. On that page, tap the **⋮** menu at the top right, choose **Allow restricted settings**, confirm with your fingerprint or PIN, and go back and try again. You only do this once.

##### Updates on Android

Uplink checks for new versions itself. The first time it has one to install, Android asks whether Uplink may install apps, just as it asked your browser. Say yes. From then on updates download in the background, and the app asks you to install each one.

#### On a Mac

1. Download **uplink-mac.dmg** from satellite.im. It runs on both Apple silicon and Intel Macs, with macOS 12 or later.
2. Open the disk image and drag **Uplink** into **Applications**.
3. Open it from Applications.

The app is signed with Uplink's developer certificate and notarised by Apple, so it opens without a warning. From then on it updates itself.

#### On Windows

1. Download **uplink-setup.exe** from satellite.im. It is for Windows 10 and 11.
2. Run the installer and follow it.
3. Open Uplink from the Start menu.

The installer is signed. Since early December, Windows and Linux updates are taken only if Uplink's release key has signed them; an unsigned update is never even downloaded.

#### On Linux

Uplink for Linux is built for 64-bit PCs (x86-64). There are two downloads.

- **uplink-linux.deb** for Ubuntu, Debian, Linux Mint, Pop!_OS and their relatives. Open it with your software centre, or run `sudo apt install ./uplink-linux.deb`. It works on Ubuntu 24.04, and it pulls in the graphics libraries it needs.
- **uplink-linux-x64.tar.gz** for any other distribution. Unpack it anywhere you own, such as a folder in your home directory, and run the program inside it. It needs GTK 3, libmpv (version 1 or 2, whichever is installed) and OpenGL ES, which most desktops already have.

On tiling Wayland desktops, Uplink hides its own header bar so it fits in like other windows.

##### Updates on Linux

The Linux app looks for a new version as it opens, and every hour after that, and downloads it by itself. What happens next depends on how you installed it.

- **The .tar.gz folder.** The new version is unpacked beside the old one. In **Settings › About › Updates**, press **Restart to update** and it swaps in the new one and opens it. If you do not, it swaps the next time you open the app.
- **The .deb package.** Installing a package needs your password, which the app does not have. It downloads and checks the new `.deb`, and then **Settings › About › Updates** shows the one command that installs it, with a **Copy the install command** button. Paste that into a terminal, then open Uplink again.

#### In a web browser

You can use Uplink without installing anything at **satellite.im/app**. It has friends, circles, calls and Files spaces. It is handy on a computer that is not yours, but it is the least capable version.

- A browser keeps neither your recovery words nor your password's key, so it asks for your password whenever it needs your key.
- It cannot route through Tor or use the VPN.
- It has no built-in wallet.
- Anything else running in the page, such as a browser extension you have allowed on it, could in principle read what the app keeps there.

On a shared computer, use a private window, and sign out when you are done. Signing out of a browser deletes everything Uplink kept in it.

#### On an iPhone

The iPhone app is **not out yet**. When it is, it will have friends, circles, calls and files, but not your texts.

#### Keeping Uplink up to date

Uplink's updates are meant to be something you hardly notice. On a computer, where it can install itself:

1. The update downloads silently in the background. Computers check every hour.
2. When it is ready, a small tab appears over the message box of whatever conversation you have open: **Uplink 0.13.43 is ready**, with **Relaunch now**. A cross closes the tab for that version.
3. If you ignore it, the update goes in the next time the app restarts. An update interrupted by a restart is fetched again when the app starts.

Where the app cannot install the update itself, the tab says the version **is out** and offers **Update now**, which opens the download.

**Settings › About › Updates** has the automatic-updates switch and a **Check now** button. **Settings › About** also has **What's new**, the full list of changes in every release, newest first. The first time the app opens after an update, it shows you the lines you have not seen yet.

*Picture of the app: On a computer, a finished update waits as a small tab over the message box.*

##### When an update is required

Sometimes a change to the relays means old versions can no longer work properly. Rather than letting an old app quietly miss messages, the relays can name a minimum version. An app older than that shows a full screen, **Update Uplink to keep going**, and nothing else is reachable until the update is in.

- On a computer it downloads the update and restarts into it by itself, unless installing needs your password. **Relaunch now** and **Try again** are there if it waits.
- On Android it asks Android to install the update.
- Where neither works, **Download from satellite.im** opens the website.

Nothing in the app underneath is lost; it is simply out of reach until you update.

#### The first time you open it

The first launch is deliberately short. Uplink's designers decided that a new app should ask for as little as possible before letting you in, so there are only two steps: a username, then your recovery words. Everything else waits in Settings until you want it.

##### The splash

As the app starts, Uplink's logo turns once on a plain background. It is capped at eight seconds and skipped entirely if you have asked your device for reduced motion.

##### Step one: pick a username

*Picture of the app: The first screen asks for one thing: your username.*

The first screen says: *Pick a username. It is how people find you, and the name they see.*

Your username is your handle on Uplink's network, like `@maya`. It must be unique, and the app checks that as you type. It also becomes your display name, the name people see on your messages, until you change it in **Settings › Me › Profile**. This was a deliberate simplification: earlier versions asked for a separate display name and password up front, and people stumbled.

If you already have an Uplink account, do not make a new one. Under the field is **Already have an account?** with **Sign in**. Chapter 3 explains the ways to sign in.

When you press **Continue**, Uplink claims the username on the relay's directory and makes your account on the spot. Your account is a key made from twelve recovery words, which come next.

> **Note.** In a web browser, this screen also asks for a **password**. A browser cannot safely keep your recovery words, so the password is how your account comes back to it. Installed apps make the account without a password; you can set one later.

##### Step two: your recovery words

Uplink now shows you **twelve words**. They are your account. Not a backup of it, not a hint for it: the actual key, written in a form people can copy down. Chapter 3 explains why this matters so much. For now:

1. **Write them down**, on paper, in order, and keep them somewhere safe. Make sure nobody can see your screen while you do.
2. Press **I've written them down**.
3. Check them, by tapping the words in order or typing three of them. **See the words again** takes you back if you need to look.

*Picture of the app: Your twelve recovery words. Yours will be different; write them on paper.*

There is also **Skip this check**. Uplink lets you skip because forcing people to write down twelve words before they have even seen the app makes many of them give up. But skipping has a cost: until you write the words down, losing your device can mean losing your account. You can see them again any time in **Settings › Me › Account › Show recovery words**. Do it soon.

That is the whole of the first run. You are in.

#### What happens next

A few things appear in the first minutes, once each.

**The Alpha testers banner.** A new install gets one banner across the top inviting you to the Alpha testers circle, with **Join**. That circle is where people testing Uplink talk to each other and to the team, and where problems get reported. It shows once, after you have a username.

**A welcome gift.** The relay gives every new account **1,000 Stardust**, Uplink's points, with a card saying "Welcome to Uplink". You get it once per account. Part Six explains what Stardust is for. You will notice its count, a small gold star, at the top of the window on a computer.

**Asking for a username later.** If you somehow reach the app without a username (an old phone set up before usernames were asked for, or one that gave its username up), a drawer slides up explaining what a username is for, with a field, **Save** and **Not now**. Not now puts it off for a week.

#### Your texts, on Android

On an Android phone, Uplink can handle your text messages, but it no longer asks about them on the first run. They stay off until you choose. The reasoning: many people try Uplink for its friends and circles first, and being asked to replace your texting app before you have seen anything else is a big ask.

When you are ready, open **Settings › This phone › Texts**. You have two choices.

| Choice | What happens | Good for |
|---|---|---|
| **Set as default SMS app** | Uplink sends and receives your texts and picture messages. Android asks you to confirm. | Making Uplink your one texting app. |
| **Use beside Google Messages** | Google Messages stays your texting app. Uplink reads your texts and its notifications and shows them alongside everything else. | Trying Uplink first, or keeping RCS chats working. |

*Picture of the app: Settings › This phone › Texts: be your texting app, or sit beside Google Messages.*

Either way, nothing is deleted. Your texts stay in Android's own message store, where any texting app can read them, so you can switch back at any time from **Settings › Messages** or from Android's **Settings › Apps › Default apps**.

##### Coming from Google Messages or Samsung Messages

If you make Uplink your texting app, a card appears: **Coming from Google Messages? Do this first.** Take it seriously. Google Messages uses RCS (Rich Communication Services) to send "chats" to other RCS phones over the internet instead of as SMS. While RCS is still switched on for your number, other RCS users' phones keep sending you RCS chats. Those never arrive as texts, so they seem to vanish. The card's button opens the right setting. In Google Messages that is your profile picture, then **Messages settings › RCS chats**, switched off.

Part Two goes into texts, RCS and living beside Google Messages in more detail.

##### What Uplink asks permission for

Android asks you to grant permissions as features need them, not all at once.

| Permission | Why |
|---|---|
| Texts (SMS and picture messages) | To show, send and receive them. Only if you turn texts on. |
| Contacts | For names and pictures, and to find which of your contacts use Uplink. Read on the phone only. |
| Notifications | To tell you when a message comes. |
| Microphone and camera | Only when you record a voice message, take a picture, or join a call. |
| Install apps | So Uplink can install its own updates. |

#### The walkthrough

Uplink has a short illustrated walkthrough of what the app does: a page at a time, each with a band of bright colour drifting behind its icon, and a friendly recorded voice reading each page aloud. You can switch the voice off with **Voice off** at the top. If you want to see it again, or never saw it, find it in **Settings › About**.

#### If something goes wrong

Two places help when the first run does not go smoothly.

- **Share feedback**, at the top of the window on a computer and in Settings on a phone, sends the Uplink team a report with up to three screenshots. Chapter 5 describes it.
- **Settings › Developer** (hidden until you tap Settings › About › Version twelve times) has **Copy report**, a log of what the app tried, which never includes what your messages said. If someone helping you asks for a report, this is it.

With the app installed and your account made, the next chapter explains what that account actually is.

### 3. Your account and your keys

You can use Uplink for months without thinking about how your account works. But a few minutes understanding it now will save you from the one mistake that cannot be undone, and it explains a lot of what the app does later: why signing in on a new device feels the way it does, why nobody can reset your password for you, and why your friends sometimes see a line saying you have a new device.

#### Three things: a key, a username, a password

Your Uplink account is made of three things that work together.

| Thing | What it is | What it is for |
|---|---|---|
| **Your key** | A cryptographic key pair, made from your twelve recovery words. | It *is* you. Everything you sign or seal is done with it, and everything sent to you is sealed for it. |
| **Your username** | A name like `@maya`, registered on Uplink's directory. | How people find you. It points at your key. |
| **Your password** | A secret you choose. | It unlocks a sealed backup of your key that the server keeps, so you can sign in with a username and password instead of twelve words. |

The key is the important one. The username is a signpost to it and the password is a convenience for reaching it. Many services work the other way round: the company's database is the account, and the password is just a way of proving you may use it, so the company can always reset it. In Uplink, if the key is lost, nothing can bring it back, because nobody else ever had it.

##### The recovery words

The key is made from **twelve recovery words**, chosen at random from a standard list of 2,048 English words when your account is made. The standard (BIP-39) is the same one cryptocurrency wallets use, so the words can be turned back into exactly the same key by any software that follows it.

Twelve words from a list of 2,048 give about 2 to the power of 128 possibilities. That is far too many to guess, even with every computer in the world working for longer than the universe has existed. So the words are perfectly safe as long as nobody sees them. And they are perfectly dangerous if somebody does, because anyone holding them *is* you.

A few rules follow from that.

- **Write them on paper**, in order, and keep the paper somewhere safe. A photo in your camera roll, a note in a cloud service or an email to yourself are all worse than paper, because they can be copied without you knowing.
- **Never type them anywhere except Uplink's own sign-in.** Uplink will never ask for them except to sign in. Neither will anyone from the Uplink team. Anyone who asks for them is trying to take your account.
- **If you skipped writing them down** during the first run, do it now: **Settings › Me › Account › Show recovery words**.

##### The password

Installed apps make your account without asking for a password. You can add one at any time in **Settings › Me › Account › Set a password**, whose hint says why you would: *To sign in on another device with your username*. Once you have one, the same row says **Change password**.

A password must be at least 10 characters. Your device *stretches* it before using it: it runs it through a deliberately slow calculation (Argon2id, using 64 MB of memory) that turns it into a key. That is why setting or using a password takes a moment. The slowness costs you a second and costs anyone trying to guess your password the same second for every guess, which makes guessing millions of passwords impractical.

The stretched password seals a backup of your key, and that sealed backup is what the server keeps. The server never sees the password itself. It cannot open the backup, and it cannot tell you your password if you forget it. If you do forget it, you can still sign in with your recovery words and set a new one.

Changing your password seals the backup again under the new one. Your recovery words do not change.

> **Note.** In a web browser, Uplink always asks for a password when you make an account, because the browser cannot safely keep your recovery words. The password is what brings your account back into the browser each time.

##### The account address

Your account also has an address starting with `0x`, shown when your account is made and in **Settings › Me › Account**. It is your key's public name written the way crypto wallets write addresses, and it is the same in any wallet app that takes your twelve words. Sharing it is safe; it is like sharing a public phone number for your key. It is not used for money.

There is a twist since 0.13.43. Uplink's **built-in wallet** is made from the same twelve words, but it uses the *next* address along (in wallet-app terms, the second account from those words). So your account address and your wallet's address are different, though one set of words makes both. Part Eight explains the wallet.

#### What the server keeps, and what it never sees

| Kept by Uplink's servers | Never sent to them |
|---|---|
| Your username, and the public key it points to | Your recovery words |
| Your sealed backup, which only your password opens | Your password |
| Your verified phone number, if you verify one, to text you codes | What you write, to anyone |
| The list of devices signed in to your account | |
| Your Stardust balance and what you have bought in the shop | Your texts (SMS and picture messages) |

The relays also hold sealed messages for your devices while they are away, for up to 30 days. They can see that a packet is for you, but not what is in it.

#### One you, on every device

Every device you sign in on becomes *the same you*. It does not become a separate identity linked to yours; it becomes you. Your friends see one person. A circle sees one member. A message sent to you reaches all your devices, and a message you send from one shows on the others.

Under the surface, each device also has keys of its own, used for sealing and for *forward secrecy*: fresh keys made every few hours and thrown away after about five weeks, so that a key stolen today cannot open old messages. Your account key vouches for each device's keys. That is how your friends' apps know a new device really is yours. Part Seven explains forward secrecy.

##### Devices on different relays

Since late November each device picks its own nearest relay, so your phone might be on Frankfurt while your laptop is on London. Since 0.13.39, all of an account's devices also share a private **own room**, which only your devices can join. Copies of your messages, read marks, profile changes, vouches and call signals travel both through your relay and through that room. Copies are re-sent until another of your devices confirms them, for up to half an hour. So whatever relays your devices happen to be on, they stay in step. Both devices need to be on 0.13.39 or newer.

Read marks follow you too. Read a conversation on your phone and it is read on your laptop as well.

#### Signing in on another device

On the new device, the sign-in is under **Already have an account?** on the first screen, or later in **Settings › Me › Account › Sign in to your Uplink account**. There are three ways in.

##### With your username and password

Type them, and the device fetches your sealed backup, opens it with your password, and becomes you. This only works if you have set a password.

##### With your recovery words

Type the twelve words. They are the key itself, so they work even if you never set a password, and even if you have forgotten it.

*Picture of the app: Signing in on another device: a username and password, your recovery words, or a code your phone scans.*

##### By scanning a code with your phone

If your Android phone is already signed in, it can sign the new device in with nothing to type.

1. On the new device's sign-in screen, choose **Phone**. It shows a QR code. The code contains nothing about your account; it is a one-time meeting point, and a new one replaces it every two minutes.
2. On your phone, open **Settings › Me › Account › Sign in a new device** and point the camera at the code. The scanner in **Settings › Computers** reads it too.
3. Both screens now show **six digits**. If they match, tap **They match, sign it in** on the phone. If they differ, tap **They don't match**, and nothing is sent.
4. The phone asks for its lock first: your Uplink PIN or fingerprint if you lock the app, otherwise the phone's own fingerprint or face. A phone with neither asks for your password.
5. The new device signs in.

*Picture of the app: Both screens show six digits; only if they match does the phone sign the new device in.*

The six digits are the important part. They prove that the code your phone scanned came from the device in front of you, not from someone else's screen. And because saying yes hands over everything of your account, **never do it for a code someone else shows or sends you**, whoever they say they are. A common trick on other messengers is to ask people to "scan this to verify your account". Uplink will never ask you to do that.

For now, both devices need to be on the same relay for scanning, and scanning is done from an Android phone.

##### What signing in replaces

Signing in makes the device your account. If the device was already being used as someone else (a new install that made its own account before you remembered you had one, say), that identity is replaced and the app starts again. Your texts are never touched.

##### A computer and your phone

A Mac or PC is a device of its own, with its own account. It can be *linked* with your Android phone to show the phone's texts as well (Part Nine), and linking changes nothing else. To be the same you on both, sign both in to one account. With a phone linked, **Settings › Your phone** on the computer says which account the phone is on, and offers **Use @name on this computer too** when it is another. A computer linked before version 0.13.62 may have taken on its phone's identity; it keeps it as its own account.

#### The devices list

**Settings › Me › Account › Signed in on these devices** lists every device using your account: phones, computers, and each browser and private window you signed in from. From here you can remove one you no longer have.

*Picture of the app: Settings › Me › Account: every device on your account, and any that is using it without being on the list.*

What a removed device does depends on what it is.

- **A browser** is signed out within a few minutes, or as soon as it is next opened.
- **An iPhone, a computer, or a browser** deletes everything of your account from itself the next time it starts: conversations, other networks' sign-ins, call recordings, all of it.
- **An Android phone, or a computer that took on its phone's identity before 0.13.62,** forgets your recovery words and its keys for circles and forward secrecy. It keeps its username, friends and conversation history, because those also belong to the phone's texting life.

##### A device that is not on your list

Removing devices only helps if you know about them. So since 0.13.19 Uplink watches for a device using your account that is *not* on your list.

Every 30 minutes, a device that holds your recovery words compares the devices it hears from with the account's list. An unlisted device that has been active for six hours or more, and has made fresh keys, raises a warning:

- a notification on Android;
- a row in **Settings › Me**;
- a section headed **Not on your list** on the devices page.

The section explains: *These use your account but aren't signed in to it.* A common innocent case is a computer that was linked to your phone before 0.13.62 and never signed in. If it is yours, sign in on it, or tap it and choose **It's mine**. If it is not yours, someone has your recovery words, and you should read the section on starting over below.

##### What your friends see

The same idea works in the other direction. When a friend's account gains a new device, a line appears in your conversation with them: *{name}'s account has a new device*, with **Press to compare the safety number** where you can. It stays silent for an account's first day, after restores, and for old versions, and several new devices within a day fold into one line. Most of the time the explanation is simply that your friend got a new laptop. The line is there for the rare time it isn't.

#### Signing out

**Settings › Me › Account** has two ways to leave.

- **Sign out of this device.** The device becomes someone new. Your friends and circles stay with your account and come back when you sign in again. On an iPhone or a computer, your conversations, spaces and choices stay on the device. On an Android phone your texts and conversations stay.
- **Sign out and delete everything here.** As above, but also deletes everything of your account from the device, signs out of your other networks there, and deletes its call recordings.

In a browser there is only **Sign out of this browser**, and it always deletes everything.

> **Tip.** A browser may keep deleted bytes among its own files for a while after Uplink deletes them. On a shared computer, use a private window, or clear the browser's data for the app afterwards.

#### Locking the app

Your account is safe from strangers on the internet, but not from someone who picks up your unlocked phone. **Settings › Security › Lock the app** adds a PIN of 4 to 8 digits, with your fingerprint or face where the device has them, and locks Uplink after a time you choose. Part Seven describes it fully. The PIN guards the screen; it does not encrypt anything.

#### If you lose a device

1. Sign in on another device, with your username and password or your recovery words.
2. In **Settings › Me › Account › Signed in on these devices**, remove the lost one. It is signed out the next time it connects. A lost iPhone, computer, or browser then deletes everything of your account from itself; a lost Android phone forgets your recovery words and keys.

If the lost device was not locked and might be in someone's hands, the next section is for you.

#### If someone has your words: starting over

For a long time the only advice for someone whose recovery words had leaked was "make a new account and tell your friends". Since 0.13.34 there is a proper way out: **Settings › Security › I think a device of mine was copied**, whose hint reads *Start over with new keys*.

*Picture of the app: Starting over with new keys begins in Settings › Security.*

In short, it gives your account entirely new keys and new recovery words, and then tells everyone about the move:

- your friends are told, and the move is signed with your old key, so their apps follow you to the new one;
- circles you own are handed to the new keys;
- your files are copied across;
- paired computers are forgotten;
- the old keys are deleted last.

Your other devices see *Your account moved to new keys* in Settings › Me, with **This wasn't me** for 24 hours, in case it was the thief who pressed the button. Part Seven walks through it step by step, including what it cannot yet do.

#### Deleting your account

The version prepared for Apple's App Store has a **Delete your account** option, as Apple requires. The versions from satellite.im do not have it as a single button. Instead you give up your username (**Settings › Me › Profile**), remove everything linked to you (**Remove everything about me**), and sign out and delete everything on each device.

---

With your account understood, the next chapter turns to what other people see of you: your profile.

### 4. Your profile

Your profile is what other people see of you: in a friend's conversation list, beside your messages in a circle, on the card that opens when someone taps your face. It lives in **Settings › Me › Profile**, and your own picture at the foot of the rail opens it too.

A profile in Uplink does more work than in most apps, for two reasons. First, Uplink has no central company vouching for who people are, so the profile carries its own ways of proving identity: a verified number, linked accounts, signed statements and vouches from friends. Second, Uplink is a social place, and the profile is where you dress up: banners, name effects, nameplates. This chapter covers all of it, apart from the shop's catalogue, which has its own chapter in Part Six.

#### Who sees what

Your profile is not one public page. Different parts go to different people, and the relay sees as little as possible.

| Part | Who sees it |
|---|---|
| Username | Anyone. It is how you are found. |
| Name, picture, status | Your friends, sealed. People in your spaces and circles see them when they open your card. Never sent to the relay as plain data. |
| Show me as (online, away, busy, invisible) | Friends and contacts, as a dot on your picture. |
| Number and linked accounts | Only friends, and only if you switch on **Show friends my number and linked accounts**. |
| Links of your own | Friends, on your card. |
| Vouches | Your friends, and their friends who are also your friends. |
| What you wear (nameplate, effects, banner, frame) | Everyone who sees your name or card. |
| Badges | Everyone who sees your card. |

*Picture of the app: Settings › Me › Profile, where your name, picture, status and username live.*

#### Name, picture and status

**Name** is the name people see on your messages. After sign-up it is simply your username. Change it whenever you like; your username stays the same, so people can still find you.

**Picture** is your face across the app. Pick one and crop it. The pictures you had before are kept under the current one, so you can go back to an earlier picture with a tap, or **Forget this earlier picture**. **Remove your picture** puts back the plain initials.

**Status** is a line of up to 80 characters: "Reading, back soon", "On holiday until Monday". It shows under your name on your card, and in spaces and circles.

Name, picture and status are sent to your friends sealed, like a message, and travel with your profile to wherever you appear. The relay never holds them as plain data. That has one small consequence: someone who is not your friend sees your picture only once they share a circle or space with you.

#### Show me as

Under your picture, **Show me as** chooses the dot that friends and contacts see on your face. The choices follow Discord's.

| Choice | What people see |
|---|---|
| **Online** | Green while you use the app; away when you put it away. The default. |
| **Away** | Away all the time. |
| **Busy** | A red mark, so people know you are heads down. |
| **Invisible** | Shown as offline. You can still send and get messages. |

The dot sits at the bottom corner of your picture wherever it appears. Offline is a plain grey disc; away and invisible are grey discs ringed in the page's colour. The dot is drawn at a size relative to the face, a little smaller in the conversation list and on your own face at the foot of the rail.

Presence also brings in your other networks. If a friend is offline on Uplink but online on Telegram, their dot can show that. Busy or away on Uplink always wins, because that is how they chose to be shown.

#### Your username

Your username is your handle, like `@alex`. It is how people add you as a friend, how they mention you in a circle, and what your add-me link carries. It is unique across Uplink's whole network: since the twenty official relays act as one, a username means the same person whichever relay you are on.

- **Change my username** swaps it for another free one. Your friends stay your friends, because they are friends with your key, not your name.
- **Give up @alex** releases it, with the warning *Anyone can take it after. Your friends stay your friends.*

If you reach the profile with no username at all, the top of the page offers **Start from an account you have**: **Sign up with Discord**, **with Telegram** or **with Signal**. Uplink signs in to that account and fills in your username, name, picture and status from what it says about you. Nothing is claimed or sent until you press Continue.

#### Your number

Verifying your phone number is optional. It does two things:

- friends who have your number in their contacts can find you;
- if a circle you are in has an SMS space, you can get its messages by text without anyone adding you.

*Picture of the app: Verifying a number: Uplink texts a six-digit code, which a phone reads by itself.*

1. **Settings › Me › Number** says **Not verified**. Tap it.
2. Check the number and tap **Text me a code**.
3. On a phone, the code is read from the text as it arrives; you can type it too. It lasts ten minutes. On a computer, the code is checked through your paired phone.

A verified number earns a small mark on your card. It is never shown to anyone unless you switch on **Show friends my number and linked accounts**, and even then only to friends. **Number › Remove verification** takes it off the server.

#### Linked accounts and friends joining

**Linked accounts** lets you prove that you are also, say, `@alex` on Discord. Link your **Discord**, **Telegram** or **X** account by signing in to it. Friends who search Uplink for that handle then find you. Linking **Bluesky**, **Mastodon** and **GitHub** is coming soon.

**Settings › Me › Friends joining** works the other way round. Add the handles of people you know on Discord, Telegram or X, and Uplink tells you when any of them join. Those apps do not let another app read your friend list, so you type the handles yourself.

**Remove everything about me** unlinks every account and your number, and clears your watch list, both on the device and on the server.

#### Links of your own

Under **Links**, add up to **five** links of your own, each with a short name: your website, a shop, a portfolio. Friends see them on your card. They are your word, not a checked fact, so the card says so: *Alex says these are theirs. Nothing checks them.* Pressing one shows its whole address before anything opens, so nobody can hide a bad link behind a friendly name. For a link that *is* checked, use a linked account or a signed statement.

#### Your add-me link

Once you have a username, the profile has **Your add-me link**: an address like `satellite.im/add/alex`, with **Copy**, **Share** and **Show the QR code**. Anyone who opens it gets Uplink's friend request to you, filled in. The link also carries the start of your key after a `#` mark, so whoever opens it adds *your* key and no other, even if a relay tried to point the name somewhere else.

*Picture of the app: Your add-me link and its QR code, for adding you in person.*

#### Proving who you are

On most messengers, you trust that a name belongs to a person because the company says so. Uplink has no company in that role, so it gives you tools to prove identity yourself, in ways anyone can check.

##### Your account key

**Settings › Me › Profile › Your account key** shows your key written as a **did:key**, a standard way of writing a public key as text, with **Copy** and **Share**. A friend's card shows theirs. The did:key is the most precise name you have. Your username can change and your display name can be anything, but the key is you.

##### Signing a statement

**Sign a statement** lets you write up to 280 characters, such as *I am @alex on Uplink*, and get back a block of text that proves those words came from your account, and when. Paste it in a bio, a post or a web page. Anyone who sees it can check it with **Check a statement**: paste the block in, and Uplink says whose it is, whether yours, a friend's, or an account you do not know. Nothing is sent anywhere to check it.

You do not even need Uplink to check one. The block names the account's key, and the signature is a standard one (ECDSA on P-256 with SHA-256). The format, and a short script that checks one, are in Uplink's public source.

*Picture of the app: Your account key, and statements signed with it that anyone can check.*

##### Vouching for friends

A vouch is a friend saying "this account really is this person". On a friend's card, **Vouch for @maya** does that, for a year. The card says when your vouch runs out; **Vouch for @maya again** renews it, and you can take it back whenever you like.

Vouches are designed so they cannot be faked or inflated.

- **A card counts only your own friends' vouches.** "Vouched for by 2 of your friends" means two people *you* know. Tap the count to see their names. There is no global count, so nobody can buy a thousand vouches from strangers.
- **Each vouch is signed with the voucher's key**, so nobody can make one up in your name, the relay included.
- **Vouches travel sealed.** Yours goes to that friend and with their profile to their friends, and each of those counts it only if you are their friend too.

In **Profile › Vouches** you see who vouches for you, and can hide them from your friends. Removing or blocking a friend drops their vouch. On a computer paired with your phone, vouching is done on the phone.

##### Safety numbers

The strongest check of all is comparing a **safety number** in person. Every friendship has one: 60 digits in twelve groups of five, made from both of your keys. If the numbers on your two screens match, nobody is sitting in the middle of your conversation. It is in a friend's conversation settings, and Part Two explains it.

#### How names are shown

Because people can appear in Uplink in several ways at once (as a friend, as a phone contact, as a member of a circle, as someone on Telegram), it is worth knowing which name you see.

- **In your texts**, a number you have saved in your phone's contacts shows under the name you saved, as in any texting app. A friend on Uplink shows under the name they chose.
- **In a circle**, everyone shows under the name they chose, so the whole circle sees the same name for the same person, whatever is in each member's address book.
- **Names never carry an @.** A person with no display name goes by their username, written plainly: "maya", not "@maya". The @ appears only where a handle is shown as a handle: on a profile, in an add-me link, in a mention.
- **A friend on another relay** that is not one of Uplink's own shows as `maya@their.relay`, so you can tell two people with the same username apart. Friends on any of Uplink's twenty official relays show plain names, because those relays act as one network.

#### How your profile reaches people

When you change your name, picture or status, the change is sealed and sent to each of your friends, the way a message is. Friends who are offline get it when they come back. People in your circles get it as they meet you in a space. Your other devices get it through your account's private room, so a picture changed on your phone appears on your laptop too.

This design has a deliberate side effect. There is no public profile page that strangers can look up. Someone who knows only your username can send you a friend request, and see your username, but not your picture or status until you are friends or share a circle. If you are used to social networks where anyone can see your picture, this can be a surprise. It is the point.

#### Badges

A few people have badges beside their name: small marks with their own icon and colour. There are six special badges, given by the Uplink team:

| Badge | Given to |
|---|---|
| **Uplink team** | People who make Uplink. Shown as Uplink's speech-bubble logo. |
| **Founder** | Uplink's founders. |
| **Bug hunter** | People who found and reported real bugs. |
| **Alpha tester** | People who tested the alpha. |
| **Helper** | People who help others in the community. |
| **Supporter** | People who support the project. |

If you have more than one, **Settings › Me › Profile › Badge** chooses which one shows beside your name; otherwise your highest is shown. All of them show on your card. On a computer, each badge has a tooltip saying what it is. The verified-number mark is separate from these.

#### Your look

Below **Show me as** is a button into the **shop**, and a **Look** section that chooses what you wear. There are six kinds of piece, one of each worn at a time:

- a **nameplate** behind your name, in a circle's members list and its chat;
- a **name effect** on the letters of your name;
- a **picture border** round your face;
- a **banner** across the top of your card;
- a **profile effect** that plays over your whole card;
- a **frame** round your whole profile card.

Some are free. Ten banners and eleven name effects cost nothing, and you can make a banner from your own picture. The rest are bought with Stardust. Everyone who joined during the alpha has the **Alpha pack**: a Space Station picture border and card frame, and the Ion Thruster name effect.

On a computer, Look opens as a panel beside your profile: every kind, with the pieces you own, put on or taken off with a press, and **More in the shop** if anything is still locked. On a phone, each kind has its own page. Whatever you wear is the same on every one of your devices, and a circle keeps showing what each member last wore even after they leave a space.

*Picture of the app: Look chooses what you wear, one piece of each kind.*

Part Six describes the shop, the prices, the levelled pieces like the Galaxy nameplate, and Stardust itself.

#### Activity beside your name

Two plugins can add a line about what you are doing to your card and members lists, if you add them:

- **Game activity** (Mac and Windows) shows the game you are playing.
- **Music activity** shows the song you are listening to, with a moving progress bar.

Each has switches for telling friends and telling circles. Part Five covers them.

#### Your profile card

When someone taps your face or your @name, your **card** opens. It shows, from the top:

1. your banner, frame and profile effect, if you wear them;
2. your picture, with its border and presence dot;
3. your name with its effect, your badges and your username;
4. your status, and any game or music activity;
5. in a circle, a **Roles** section listing your roles in their colours;
6. for friends, your number and linked accounts (if you allow it), your links and your vouches;
7. buttons to add you as a friend, write to you, or vouch for you.

*Picture of the app: A profile card, opened by tapping someone's face or name.*

A card for someone you know nothing about beyond their name stays small rather than showing empty panels. A space remembers the usernames said in it, so a person's card can offer **Add as a friend** even after they have left the space.

---

The last chapter of Part One is a tour of the screen itself: where everything is, and the quickest ways between places.

### 5. Finding your way around

Uplink holds a lot: texts, friends, circles, calls, files, other networks, plugins, a wallet, a VPN. An app with that much in it can easily become a maze. Uplink avoids that by laying everything out the same way on every page and every device, and by giving you several quick routes between places. This chapter is a tour of that layout. It is worth reading once even if you find your way around apps easily, because several of Uplink's shortcuts are easy to miss.

#### The layout in one sentence

Uplink has a **rail** of places down the left, a **list** beside it, and whatever you open beside that. On a phone, what you open slides over the list instead of sitting beside it.

*Picture of the app: The rail down the left, with Home at the top and your circles under it, beside your conversations.*

The arrangement is borrowed from Discord and Slack: a column of places on the left, a list of things in the chosen place, and the thing itself. If you have used either, Uplink will feel familiar at once.

#### The rail

The rail runs down the left of every page. From top to bottom:

- **Home**, the Uplink logo. It takes you back to your conversations from anywhere, closing Settings, the archive, a circle or an open chat on the way. Whatever you are lost in, Home gets you out.
- **Your circles**, each as its picture. A halo in the circle's own colour marks the one that is open. A dot means something in it is unread; a red number means someone mentioned you.
- **The circled plus** under the circles, which makes a new circle or joins one by its link.
- At the foot: **New**, **Contacts**, **Share feedback**, **your own picture** (which opens your profile and shows the dot people see), and **Settings**.

Rest a pointer on any of them for its name. Right-click one, or press and hold it on a phone, for its menu. A circle's menu has its settings, its members and **Mark as read**. Settings' menu jumps straight to a section.

##### New

**New** opens *Start something new*:

| Choice | What it starts |
|---|---|
| **New chat** | A conversation with a person: a friend by username, or a phone number for a text. |
| **New group** | A group of friends, or a group text. |
| **New space** | A space of your own, outside any circle. |
| **New circle** | A circle, with its first spaces. |
| **Join a circle by link** | Paste an invite link someone sent you, or a circle's invite word. |

##### Contacts

**Contacts** lists the people you know: your friends on Uplink, your phone's contacts, and the people in your other networks, with search. Press one for their card, from which you can write to them, call them, or add them as a friend.

##### A dock instead of a rail

The rail is the default, but **Settings › Developer › Navigation** has three ways round the app:

- **Rail with circles**, the one described here;
- **One dock**, a floating pill along the foot, the same on every page: New, Messages, Contacts, Archive and Settings, with a circle's places in its menu;
- **Changing dock**, the earlier way, where a circle had a dock of its own.

The Developer section is hidden until you tap **Settings › About › Version** twelve times. That is deliberate: these are choices for people who care, and most people never need them.

#### The list

Next to the rail is the list. With Home chosen, it is your conversations; with a circle open, it is the circle's spaces.

At the top of your conversations are three tabs:

- **Messages**: texts and chats of every kind;
- **Codes**: sign-in codes from texts, kept out of the way of real conversations;
- **Circles**: your circles as a list, with what is new in each.

Under the search box sit **My files** (your own sealed drive) and, on a phone, **Share feedback**. At the very end of the conversations is the **Archived** row, showing how many conversations are archived, with a red number while any of them are unread. Right-click or press and hold it to mark everything in it read, or open it with everything chosen.

On a computer, the button at the top of the window, or **Cmd+\** on a Mac (**Ctrl+\** on Windows and Linux), hides the list so a chat can have the whole window. The same keys bring it back.

##### The empty pane

With nothing open, the pane beside the list shows the Uplink logo and *Choose a conversation*. Under it is a switch: **Enable TL;DR Dashboard**. Turn it on and that pane becomes a summary of the last 24 hours of everything you missed. Part Two explains the dashboard.

#### Back and Forward

Uplink remembers where you have been, the way a browser does. It keeps a history of your conversations, the archive, a circle and its space, a section of Settings or Plugins, and the page beside the list. You can step through it:

- with the **arrows in the title bar** on a Mac or a Windows PC, just after the window's own buttons;
- with **Cmd+[** and **Cmd+]** on a Mac, or **Ctrl+[** and **Ctrl+]** elsewhere;
- with the **side buttons** on a mouse.

Back first closes whatever is open over the page, such as a sheet or a picture, before it goes anywhere. Going somewhere new from the middle of your history forgets what was ahead, as in a browser.

#### On a phone: swiping

On a phone the gestures do most of the work.

- **Swipe right anywhere** on a page that opened over the list, and it slides away to show the list again. A space goes back to its circle, a circle back to your conversations, and Settings, Plugins and the Archive back to where you were. You do not need to start the swipe at the edge of the screen. Anything inside the page that scrolls sideways itself, such as a wide code block or a row of pictures, keeps its own swipe.
- **Swipe a conversation** left for **Archive**, further for **Delete** (which asks first), or right for **Pin**. The phone gives a little tick as you pass each point, so you know what letting go will do.
- **Press and hold** a conversation, a circle, a space, a person or a message for its menu.

*Picture of the app: Press and hold a conversation, or right-click it on a computer, for its menu.*

On an Android phone there are also **home-screen widgets**: **Unread** (how many things are waiting), **Conversations** (your latest chats) and **People** (faces to tap). Add them as you would any widget.

#### With a mouse

On a computer, the pointer does a few things that are easy to miss.

- **Right-click** anything with a menu, and a small menu opens right at the pointer, flipping back from the window's edges. Menus opened by a left click, a key or a finger still come up as sheets from the foot.
- **Rest on a message** for half a second, and a small bar appears at its corner: three quick reactions, **Reply**, **Reply in thread** where threads are kept, a pencil to edit your own message, and **…** for the whole menu. A pointer just passing over brings nothing up, and a finger never does. On a message you received the bar sits at the top right; on one you sent, at the top left.
- **Rest on a reaction** for half a second to see who gave it, you first.
- **Select text** in any message box by dragging; double-click for a word, triple-click for the line, Shift-click to stretch the selection.

*Picture of the app: Resting the pointer on a message brings up its quick reactions, Reply and the rest.*

#### Inside a chat

A few things work the same in every chat, whether it is a text, a friend, a space or a Slack channel.

- **Where you left it.** A chat opens where you last were in it, for as long as the app runs. A down arrow at the foot takes you to the newest message, with a count of what is newer on its corner.
- **Dates on old messages.** A message from before today shows its date beside its time, like *Dec 2 · 3:59 AM*, with the year if it was not this year. Today's messages show only the time.
- **The chat map.** On a computer, a column of short lines runs down the chat's right edge: one line for each message, in the sender's colour. Your own lines come in from the right in your accent colour; others' come from the left. A line is longer where the conversation was quick and shorter where a message stood alone. The lines for what is on screen now are the bright ones. The map swells under the pointer the way the Mac's Dock magnifies its icons. Click a line to jump to that message, or hold the button and drag to scrub through the conversation. Resting on the map shows who was talking in that stretch.
- **Threads** open beside the chat on a wide window, with the chat's own message box; on a phone they open as a page of their own.
- **A circle's members** stand beside its chat when the window is wide enough (1,000 points beyond the rail), and open over the page on a phone or a narrower window, such as an unfolded Galaxy Z Fold. Drag the line between chat and members to make the panel wider or narrower. A double click puts it back.

#### The title bar on a computer

On a Mac and on Windows, Uplink draws its own title bar across the top of the window. In the middle it names what is open: the circle you are in, or the conversation you are reading, or just *Uplink*. The Window menu and Mission Control use the same name. Press and drag anywhere empty to move the window, and double-click to zoom it.

From left to right, after the window's buttons and Back and Forward, the right-hand side holds:

| What | What it does |
|---|---|
| **The globe** | The VPN. It is coloured by how the VPN stands, and shows the flag of where you appear while it is on. Press it for the switch, a world map of every place you can leave through, and this month's data. |
| **The shield** | Your privacy and your relay. Green while your address is hidden; ringed in a warning colour when the relay cannot be reached, or when you are on your circles' own relays. Press it and it grows to show the relay you are on, its city and its ping, above switches for **Mask my IP address** and **Route through Tor**, and the relay map. |
| **Stardust** | Your Stardust count, with a gold star that twinkles now and then. Press it for what Stardust is, your badges, and the shop. |
| **Share feedback** | Tell the Uplink team about a bug or an idea. |

*Picture of the app: Pressing the title bar's shield opens the privacy switches above the relays.*

On Windows, the window's own minimise, maximise and close buttons sit at the far right, drawn in Uplink's style. Linux keeps its own system title bar (and hides it on tiling Wayland desktops), so these controls live in Settings there instead.

##### The dock badge and the mini window

On a Mac, Uplink's Dock icon shows a red count of what is unread across messages, circles and the archive, counting only what the navigation itself shows. On Android, each conversation's notification carries its unread count, so launchers that number their icons show the total too.

During a call on a computer, **Cmd+Shift+O** (**Ctrl+Shift+O** on Windows) pops the call into a small window that floats above everything else, with faces, mute, deafen and leave. Part Four covers calls.

#### Settings

Every choice in Uplink lives in **Settings**, gathered under a handful of headings. The search at the top finds any choice by its name, even ones several pages deep (Tor, the PIN, a route) and ones inside plugins. Settings is the one place you never need to memorise.

| Heading | What is in it |
|---|---|
| **Plugins** | First of all: Discover, the plugins you have added, their updates, and making your own. Each plugin's choices are on its page. |
| **Me** | Your profile, number, account and devices, linked accounts, your account key, and **Friends joining**. |
| **Appearance** | The look, light or dark, your bubble colour, text size, the Readable font and custom CSS, and its parts: **Language**, **Chat background**, **Emoji**, **Effects** and **Sounds**. |
| **Keyboard shortcuts** | Every shortcut, push to talk, and moving each to other keys. |
| **Messages** | Your texting app, RCS setup, Enter to send, Faces to emoji, summaries and reactions, with **Receipts** and **Notifications** inside. |
| **Voice and video** | Microphone, speaker and camera, sound quality, noise removal, and lowering other sounds in calls. |
| **Security** | A shield counting the protections that are on, then a switch for each: post-quantum encryption, masking your IP address, Tor, another relay, locking the app, and starting over with new keys. Then Encrypted texts. |
| **VPN** | The VPN's switch, the cities to leave through, this month's data, buying more, and the wallet that signs. |
| **Privacy** | Share usage, Blocked, Reports you have made, and Archived. |
| **This phone** | On Android: Texts, Android's own settings, Ghost Keyboard, and Computers (pairing). |
| **Routes** | How messages travel between Uplink apps, with the relay map. |
| **Host Relay** | Giving your circles disk space and bandwidth from this device. |
| **About** | The version, What's new, the walkthrough again, the docs, and **Updates**. |
| **Developer** and **API** | Hidden until you tap the version twelve times. |

*Picture of the app: Settings, with its search at the top: plugins first, then Me, Appearance and the rest.*

On a computer, a few rows of its own take the place of the phone's: **Your phone** (pairing), and **Kept on this Mac** (or PC). On a computer paired with a phone, some settings belong to the phone and are changed there.

#### Share feedback

Uplink is in its alpha, and the team wants to hear about anything odd. **Share feedback** is always close by: at the right of the title bar on a computer, at the foot of the rail, or under the search in your conversations. After you have sent a few messages, a small strip over the message box says *Help us improve Uplink*, with the same button; its cross puts it away for good.

*Picture of the app: Share feedback sends a report, with up to three screenshots, to whoever runs your relay.*

1. Choose what it is: **Bug**, **Feature idea**, **Something confusing**, **Praise** or **Other**, with a few words for a title if you like.
2. For a bug, say what you did, what you expected and what happened instead. For an idea, say what you would like and what it would help with.
3. Add up to three screenshots. A browser cannot attach them yet.
4. Leave **Include my username** on if you want a reply, or credit for a bug bounty.
5. Send. You are told when it has gone, with its number if it has one.

Feedback holds what you write, the screenshots you choose, your username if you include it, and which device and version you use, and nothing else from the app. On Uplink's own relays it goes to the Uplink team. On someone else's relay it goes to that relay's own feedback board where there is one, and the page says which before you send. Real bugs can earn Stardust and the Bug hunter badge.

#### Where to go next

You now have the whole of the app's shape: the rail, the list, the pane, the title bar and Settings. Part Two starts using it, with the thing Uplink is mostly for: talking to people.

## Part Two: Talking

Most of what anyone does in a messaging app is talk: read what came in, answer it, and keep track of who is waiting on whom. This part covers that everyday work. It starts with the texts your phone already sends and receives, moves on to how a message is written, sent, changed and answered, then to friends who talk over Uplink itself. After that come the other networks Uplink gathers into the same list, and last, the tools that help you keep up with all of it: Notes, the TL;DR dashboard and notifications.

### 6. Texts and conversations

Uplink began as a texting app, and texts are still at its centre. On an Android phone it can do everything the phone's own messaging app does: send and receive SMS, send and receive picture messages (MMS), keep group texts together, and show delivery reports. On top of that it adds things a plain texting app doesn't have, such as reactions, edits, effects, stickers, voice messages, snoozing and export. It also puts your texts in the same list as everything else you talk on: friends on Uplink, circles, and your other chat networks.

This chapter is about that list and the texts in it. How a single message is written and changed is the next chapter; friends are the one after.

#### Where texts come from

A phone's texts belong to one app at a time. Android lets exactly one app be the *default SMS app*: the one that receives texts as they arrive, writes them to the phone's message store, and sends them on your behalf. Every other app can at most read that store. Uplink can work in two ways, and choosing between them is the first decision about texts you make.

##### Uplink as your texting app

In the first way Uplink becomes the default SMS app. Android asks you to confirm once, and from then on Uplink sends and receives your texts and picture messages itself. This is the simplest setup: there is one app, it does everything, and nothing else needs to be running.

What you give up is RCS. RCS is the richer form of texting carriers and Google run between Android phones, with typing dots, full-size pictures and group chats over the internet. On Android, RCS runs only inside Google Messages. No other app is allowed to send or receive it. If Uplink is your texting app, people who use RCS can still reach you, but only by ordinary text.

##### Beside Google Messages

In the second way, Google Messages stays your texting app and keeps RCS, and Uplink sits beside it. Uplink shows every conversation, texts and RCS alike, in its own list, next to your friends, circles and other networks. When you reply from Uplink, the reply goes out through Google Messages, as RCS where the conversation is RCS.

The setup is a short checklist in **Settings › Messages › Set up RCS**. Uplink ticks each step as it sees it done:

1. Google Messages is installed. It is free from the Play Store, and there is a button to get it if it isn't there.
2. Google Messages is the default SMS app, chosen in Android's **Settings › Apps › Default apps › SMS app**.
3. RCS chats are on in Google Messages. Tap your profile picture there, then **Messages settings › RCS chats**. It can take a few minutes to say Connected.
4. Uplink may read Google Messages' notifications. That is how RCS chats reach Uplink: Uplink reads Google Messages' notifications and nothing else. Every other app's notifications are ignored. If Android refuses to let you switch this on, use **Open Android's page for Uplink**, then the three-dot menu, then **Allow restricted settings**, and try again.
5. Google Messages' notifications stay allowed. Set them to Silent rather than off. Uplink hides each one as it arrives and shows its own in its place; turned off completely, Uplink would see nothing new.

*Picture of the app: Android's own page: Uplink may read notifications, which is how RCS chats from Google Messages reach it.*

When all the steps are ticked, the page says RCS is set up.

> **Note.** This way depends on what Google Messages shows in its notifications. Google can change that without warning, and if a change breaks something, Uplink can only follow after it.

There is a fuller way to connect as well. Instead of reading notifications, Uplink can be paired with Google Messages the way Google's own web client is, once, with another screen's help. Paired like this, Uplink gets each conversation whole: RCS and texts, pictures, reactions, and when your messages are delivered and read. Google Messages' own notifications are then no longer needed. On a Mac or a Windows PC the same pairing is how a computer gets your full text history: open **Settings › Google Messages** there and scan the code it shows with Google Messages on your phone, under **Device pairing** in its menu. Your phone needs to stay on and online. If you use the Uplink keys browser extension, it can do the Google sign-in part of this for you (see Chapter 9).

##### Which to choose

| | Uplink is your texting app | Beside Google Messages |
|---|---|---|
| RCS chats | No: RCS lives only inside Google Messages | Yes, through Google Messages |
| Who sends your texts | Uplink | Google Messages |
| Setup | Say yes once | A checklist of five steps |
| Apps that need to keep running | Uplink | Uplink and Google Messages |

If most of the people you text are on Android and use RCS, staying beside Google Messages keeps their chats rich. If you mostly text iPhones, or you want one app and nothing else, let Uplink be your texting app.

> **Tip.** If you choose Uplink as your texting app but leave RCS switched on in Google Messages, people who use RCS will keep sending you chats there that Uplink never sees. Turn RCS off in Google Messages so they fall back to ordinary texts.

##### Texts are off until you want them

The first time you open Uplink it doesn't ask about texts at all. It asks for a username and gets you talking. Texts stay off until you turn them on in Settings, from the Messages section, or by starting the RCS setup. A phone that can't send texts, such as a tablet without a SIM, simply never sees the question.

On a computer, texts come from your phone. Pairing a computer with your phone (see the chapter on computers) brings your texts, picture messages and RCS conversations to the computer's list, and replies typed there go out through the phone. An iPhone has no texts in Uplink at all: outside the EU, Apple doesn't let apps send or read texts.

#### The conversation list

Everything you talk on comes together in one list, called Messages: texts and RCS, chats with friends on Uplink, groups of friends, and conversations from your other networks. Circles sit in the rail beside it, each with its own sidebar of spaces. **Home**, the Uplink logo at the top of the navigation, brings you back to this list from anywhere.

##### Order

The list's order follows a simple rule. Pinned conversations come first. Then come unread conversations, newest first. Then everything you've read, newest first. A muted conversation keeps its place by date, so it doesn't jump the queue every time it gets a message.

The harder question is what happens when you read something. If the list re-sorted the moment you opened a conversation, the row you just tapped would leap out from under your finger, and so would everything below it. So Uplink holds rows in place while you are using the list:

- A conversation you open by pressing it in the list stays where it is for now.
- It is let go two minutes after you last touched the list. A finger on the screen, a turn of the scroll wheel, or the mouse pointer resting over the list all count as touching it.
- A new message always takes its conversation to the top, held or not.
- A new message in the conversation you have open goes above the chats you have just read, not below them.

The effect is that the list is calm while you work through it, and tidy again when you come back to it.

*Picture of the app: Messages: unread conversations first, newest at the top, with Mark all read beside the title.*

##### What a row shows

Each row shows the conversation's picture, its name, the time of its newest message and that message's first line, whichever way it came: an SMS, a picture message, RCS, a friend's message or a network's. A row can show something else on purpose:

- **Draft:** followed by what you typed and didn't send.
- A short summary in italics after a » mark, when several messages are unread and your device can sum them up (see Chapter 10).
- A small network logo beside the picture for conversations from Telegram, Signal and the rest. It sits behind the person's status dot and slides out when you hover over the row.

A status dot on a picture says whether a friend is online, away, busy or invisible. Offline friends show a grey disc. Away and invisible show as grey discs ringed in the page's colour.

##### Swipes and the menu

On a phone, swipes do the common things:

- **Swipe left** to archive. Keep swiping past the first stop to delete.
- **Swipe right** to pin to the top.

Each stop has a small vibration, so you can feel where you are without looking.

Press and hold a row, or right-click it on a computer, for its menu: Pin, Mute, Snooze, Archive, Block, Delete and more, and **Select** to choose several rows at once and act on all of them.

##### Archive

Archiving takes a conversation out of the list without deleting it. Archived conversations live behind an **Archived** row at the foot of Messages, with a count of how many there are and a red count of any unread among them. Press and hold or right-click that row for **Mark all as read** and **Select all**. A new message from a friend, or through Google Messages, brings an archived conversation back into the list.

##### Mute

A muted conversation arrives silently. It still shows in the list, keeps its place by date and still shows its unread count, but it makes no sound and sends no notification. Mute from the row's menu or from the conversation's settings. Many people mute busy group texts they want to read but don't want to be interrupted by.

##### Snooze

Snoozing is for a conversation you can't deal with now but don't want to forget. Press and hold it and choose **Snooze…**, then how long:

- For an hour
- For three hours
- This evening
- Until tomorrow, at 9 in the morning
- Until next week, Monday at 9 in the morning

The conversation leaves Messages until then. Its messages still arrive and search still finds it, but it doesn't take up a row. When the time comes it returns to the top with a notification, and it stays at the top until you open it. Press and hold it and choose **Unsnooze** to bring it back early.

*Picture of the app: Snoozing a conversation from its menu: it leaves the list until the time you choose.*

Snoozes are kept on the device where you set them. The app needs to be running for a snooze to end on time; if the app was closed, the conversation comes back as soon as it opens. Chapter 7 covers snoozing a single message, and spaces can be snoozed too.

##### Search and Mark all read

Search at the top of the list finds names, numbers and words across your conversations, snoozed ones included. The round button beside the list's title marks everything read: texts, friends, spaces and every network at once.

##### Read on one device, read on all

If you use Uplink on a phone and a computer, a conversation you read on one is read on the other. Each conversation and each space keeps a read mark that only ever moves forward, and your devices pass it between themselves:

- as it moves;
- when a connection comes back after being away;
- after the app was closed;
- to a device catching up.

A paired computer marks things read even while its phone is out of reach, and the phone catches up when they meet again. A conversation that is open on screen counts as read only while Uplink is the app in front. A window left open behind another app doesn't quietly mark everything read.

This works even when your phone and computer are connected to different relays, which can happen now that each device picks the nearest one. Since 0.13.39 your devices share a private room of their own on Uplink's relays, used for copies of what you send, read marks, profile changes and calls. Update every device to that version or newer for it to work.

#### Ticks: was it delivered?

Under each message you send is a small mark that says how far it got:

| Mark | Means |
|---|---|
| A clock | Sending. |
| One tick | Sent. |
| Two ticks | Delivered to their phone. |
| Two ticks in colour | Read. For texts, only picture and group messages from phones that report it. |
| A lock | Sealed end to end (see Chapter 8 and the chapter on how messages are sealed). |

Delivery reports and read receipts for texts are set in **Settings › Messages**, under receipts. Delivery reports ask the carrier to confirm each text reached the phone, which some carriers charge for. Read receipts work only where the other phone sends them.

Messages to friends on Uplink use the same marks, and there the colour means the friend's app has shown the message to them.

#### A conversation's settings

Tap the cog in a conversation's header, or its name at the top, for its settings:

- **Pin to top**: the same as swiping right in the list.
- **Mute notifications**: the conversation arrives silently.
- **Chat background**: a picture or pattern behind this conversation alone. If the other person uses Uplink too, the background is shared with them, so you both see it. Settings › Appearance has a background for every conversation.
- **Your bubbles here**: a colour for your own bubbles in this conversation, different from your usual colour.
- **Encryption**: sealing your texts with this one person (below).
- **Export conversation**: saving the whole conversation to a file (below).

*Picture of the app: A conversation's settings, opened from the cog or the name at the top.*

A group text also has **Group name**, **Add people** and **Leave group**. A conversation with a friend on Uplink has a **Safety number** row as well, covered in Chapter 8.

##### Encrypting texts with one person

Texts travel through your carrier as plain words: the carrier, and anyone who can get at its systems, can read them. With someone who also has Uplink, you can seal your texts end to end, so only your two phones can read them, whatever carries them.

1. In the conversation, open its settings, then **Encryption**.
2. Tap **Send my key**. This sends them one text that carries your key.
3. They see your key arrive, with **Turn on** and **Decline**. When they turn it on, your texts are sealed from then on and show a lock.

To find out who else uses Uplink, so it can offer this, Uplink sends an invisible hello to people you text. Switch that off in **Settings › Security › Encrypted texts** if you'd rather it didn't.

To be sure the key is really theirs and not someone in the middle, compare the **safety number**: 30 digits shown on both phones. Hold the phones side by side, or read the numbers to each other on a call. If they match, tap **They match: mark as verified**. If their key ever changes, perhaps because they got a new phone, perhaps for a worse reason, Uplink tells you, and the verified mark goes away until you compare again.

*Picture of the app: On the other phone: your key has arrived, and one tap seals your texts from then on.*

What sealing covers:

| Sealed | Not sealed |
|---|---|
| Your texts with that one person | Group texts |
| | Pictures and voice messages sent as picture messages (MMS) |
| | Who you text and when: your carrier still sees that |

To stop, open **Encryption** again and tap **Turn off encryption**. If their texts start arriving unsealed, say because they removed Uplink, Uplink warns you and offers to turn it off.

> **Note.** Messages between friends on Uplink, in groups of friends and in circles never go as texts. They go over the internet and are always sealed end to end, pictures and all. Encrypted texts are only for people you text by number.

#### Export

A conversation's settings have **Export conversation**. It saves every message to a file you keep, in one of two forms:

- **Markdown** (`.md`), which any notes app or text editor opens. It has the conversation's name, a heading for each day, and each message with who sent it and when, with any pictures or files named under it.
- **JSON**, for people who want to process the conversation with a program.

Either can be saved as a zip with the conversation's pictures and files inside, up to 1 GB of them. On a phone you choose where to save it. On a Mac a save panel opens. On Windows and Linux it goes to your Downloads folder.

A space's chat exports the same way, with its threads: **Export chat** in the space's settings, or press and hold the space in Messages.

#### Blocking and reporting

Blocking someone stops their messages and calls reaching you. Press and hold their conversation, or open their card, and choose **Block**. For a number, the texts are dropped as they arrive. For a friend on Uplink, their messages and calls are refused. Blocked people are listed in **Settings › Privacy › Blocked**, where you can unblock them.

Reporting goes further: it sends the message you report, and who sent it, to the Uplink team. It's for things that break the terms of use, such as abuse, threats and illegal content. Reports you have made are listed in **Settings › Privacy › Reports you've made**. The chapter on privacy covers what happens to a report.

Plugins handle unwanted texts that don't deserve a block. The Spam filter keeps likely spam out of the way, Kinds of text sorts strangers' texts by what they're about, Unknown numbers says what a number you don't know probably is, and Quiet hours keeps strangers silent at night. All of these are in the part on plugins.

#### The look of it all

How your conversations look is up to you. **Settings › Appearance** has the app's looks: Uplink, its own, with a dark Graphite ground in dark mode, and Sharp, crisper and squarer. It also has light and dark, your bubble colour, text size and fonts. Chat backgrounds, emoji style, screen effects and the app's sounds have their own headings there. The chapter on appearance covers all of it. The looks called Dial-Up and Runestone, which some older guides mention, were retired in 0.13.11; a device that had one chosen now opens as Uplink.

#### In short

- Uplink is either your texting app, or sits beside Google Messages so RCS keeps working. Choose by how the people you text use RCS.
- The list is pinned first, then unread, then read. Rows you read hold still while you work and settle two minutes later.
- Swipe left to archive or delete, right to pin. Press and hold for everything else.
- What you read on one device is read on all of them.
- Each conversation's settings hold its background, bubble colour, encryption and export.

### 7. Writing a message

A message is the smallest thing in Uplink and the one you'll make most. This chapter follows a message from the moment you start typing it to the moments after it's sent, when someone reacts to it, replies to it, or starts a thread under it. Almost everything here works the same in a text conversation, a chat with a friend, a group of friends and a circle's space. Where a place differs, the chapter says so.

#### The composer

The box you type into is called the composer. Uplink has one composer, and it's used everywhere you can write: a conversation, a space's chat, a thread, a network's chat. Whatever you can do in one of them, you can do in a thread of it too. That was a deliberate choice: a thread or any new place to write never gets a cut-down box with fewer buttons.

The composer keeps its height while you type. Its buttons stay on the same line as your text, Send fades in once there is something to send, and the box grows only as your words wrap onto more lines. Around the box are:

- **+**, which opens what can go in a message here: photos and files, a poll in a space, and in a chat with a friend, Send coins, Share my wallet address and Send Stardust.
- **Stickers, GIFs and emoji**, in one picker.
- **The microphone** for a voice message, in the place where Send will be once you've typed something.

On a computer, **Enter** sends and **Shift+Enter** starts a new line. On a phone the keyboard's return key adds a line, unless you turn on **Enter to send** in **Settings › Messages**.

*Picture of the app: The composer: + on the left, the microphone where Send will be once you type.*

The composer works with a mouse as well as you'd expect from a text editor on a computer: drag to select, double-click for a word, triple-click for a line, and Shift-click to extend a selection. That holds in every message box in the app.

#### Formatting

Uplink formats a message from plain marks you type around words, the way many chat apps do. The marks go out exactly as you typed them, so someone reading on a phone's ordinary texting app, on Telegram, or on an older Uplink sees the asterisks and can still read the message. Uplink draws them formatted:

| You write | You get |
|---|---|
| `**bold**` or `__bold__` | **bold** |
| `*italic*` or `_italic_` | *italic* |
| `~~strike~~` | struck through |
| `` `code` `` | `code` in a fixed-width font |
| three backticks on the lines before and after | a block of code |
| `>` at the start of a line | a quote |
| `\|\|spoiler\|\|` | hidden until tapped |
| `[words](https://…)` | a link under those words |
| `- ` or `1. ` at the start of lines | a list |

Links and @mentions still work inside formatting, and nothing inside code is formatted. Each kind of mark stays on one line, except code blocks. To type a mark itself without formatting, put a backslash before it: `\*`.

While you type to a friend or in a space, the marks are dimmed in the box, so you can see where formatting starts and stops. In a chat with a friend, selecting words offers **Bold**, **Italic** and **Code**. On a computer, the usual shortcuts work: bold, italic, strikethrough, spoiler and quote each have a key, listed in **Settings › Keyboard shortcuts**. Notifications show your words without the marks, and a spoiler as a solid block, so nothing is given away on a lock screen.

#### Emoji, faces and shortcodes

There are three ways to put an emoji in a message.

**The picker.** The emoji button opens a searchable picker. Your most recent emoji come first. You can set a skin tone once and it's used from then on.

**Shortcodes.** Type a colon and a name, such as `:joy:` or `:thumbsup:`, and the emoji goes in its place. Suggestions appear as you type after the colon, so `:pa` already offers party popper and palm tree.

**Faces to emoji.** Type a face in letters, such as `:D`, `:P`, `<3` or `;)`, and it becomes the matching emoji when you type the space after it, or when you send if it ends the message. Uplink is careful about where it does this: never inside a link, a time like 10:30, a word, `code` or anything you pasted. It's on by default; turn it off in **Settings › Messages › Writing › Faces to emoji** if you like your faces in letters.

*Picture of the app: Settings › Messages › Writing, where Faces to emoji can be turned off.*

A message of one to three emoji and nothing else is drawn large, about four or five times the size of text, with no bubble around it.

How emoji look is up to you, in **Settings › Appearance › Emoji**: your phone's own, Noto, Twemoji, OpenMoji, or Outline. The choice changes only how they look on your device; what you send is the same emoji either way.

#### Stickers and GIFs

Stickers are Uplink's own: five packs called ghost, love, mischief, party and sweet. A sticker sends as a picture, so anyone can see it, and in a chat with a friend it's drawn without a bubble.

GIFs come from a search in the same picker. The search goes through your relay, so the GIF service sees the relay's address rather than yours.

> **Note.** In a text conversation, a sticker or GIF is a picture message (MMS), which travels over mobile data even when your phone is on Wi-Fi, and may count against your plan.

#### Effects

Effects are short animations that play over the whole conversation, or change how a single bubble arrives. There are two kinds.

**Screen effects** fill the screen: confetti, balloons, hearts, fireworks, lasers, spotlight, echo, celebration, snow, kisses, and more, about twenty in all. Uplink plays the iPhone's effects, the ones Google Messages plays on certain phrases, and one of its own, ghosts.

**Bubble effects** change how one message arrives: **slam**, **loud**, **gentle** and **invisible ink**. Invisible ink hides the words until they're touched or hovered over.

An effect can be set off in three ways:

1. On purpose: press and hold a message, choose **Effects**, and pick one. It plays for anyone reading in Uplink.
2. By words: certain phrases set off their effect by themselves. "Happy birthday" brings balloons, "Congratulations" brings confetti, and so on.
3. By a key emoji: a message of nothing but certain emoji, a single balloon for instance, plays its effect.

Reacting with certain emoji plays an effect too, for both of you. Turn effects off, or choose which play, in **Settings › Appearance › Effects**. If your device is set to reduce motion, effects stay still.

When someone on an iPhone sends a text with an effect, their phone adds "(sent with Lasers)" for phones that can't play it. Uplink reads that note and plays the effect instead of showing the words.

#### Voice messages

Press and hold the microphone and talk; let go to send. Slide away to cancel. A voice message is a recording, shown as a wave with its length. The person you send it to presses play.

The **Voice changer** plugin can send your voice messages in another voice, keeping how you said them: your timing, emphasis and feeling. It works through ElevenLabs with your own key, and is covered in the part on plugins.

Voice messages work on every platform, Linux included.

#### Pictures and files

**+ › Photos** sends pictures, up to five in one message, and **+ › Files** sends any file. You can also paste a picture into the composer on a Mac or Windows PC, from a browser, a screenshot tool or an office app, or drag files onto the conversation.

In a chat with a friend, pictures are shown large. Press one to see it full screen, where **Copy** and **Save** are at hand. Pictures from an iPhone in HEIC format are shown on Android, iPhone and Mac.

Between friends and in circles, pictures and files go over Uplink sealed end to end, at their full size. In a text conversation they go as a picture message, which carriers shrink.

#### Replying

Swipe a message to the right on a phone, or use **Reply** in its menu or hover bar, and your next message is a reply to it. The message you replied to is quoted above yours, with who wrote it. Pressing the quote takes you to the original. Replies with quotes work in texts, chats with friends, spaces and most networks.

#### Reactions

A reaction is a quick answer without words: an emoji hung on someone's message. Press and hold a message for the six quick reactions, or open the full picker for any emoji.

How reactions look depends on where you are:

- **In a one-to-one chat**, they sit on the bubble's edge as small stickers.
- **Everywhere else**, in spaces, groups and network channels, they're pills under the message, each with its emoji and a count. Press a pill to add or take back your own reaction; the **+** at the end opens the full set.

On a computer, rest the pointer on a reaction for half a second and a small popup lists who gave it, with yourself first as "You". This works in spaces and texts, where who reacted is known.

In a text conversation, a reaction goes as a short text that every phone understands, such as *Reacted with a heart to "See you at 7"*. Google's and Samsung's apps show it as a reaction; Uplink does too.

*Picture of the app: Press and hold a message, or right-click it, for the quick reactions and its menu.*

#### The hover bar

On a computer, rest the mouse on a message for half a second and a small bar appears at its top corner: the top right of a message you received, the top left of one you sent. It holds:

- three quick reactions;
- **Reply**;
- **Reply in thread**, where threads exist;
- a pencil to **Edit**, on your own messages;
- **…** for the full menu.

The half-second wait is so that moving the mouse across a conversation doesn't flash bars at you. The bar never appears for touch. Where there's no room above a message, it tucks back over the bubble, and in right-to-left languages it's mirrored.

Right-clicking a message opens its full menu as a small menu at the pointer. Menus opened by a click, a key or a finger come up as a sheet from the bottom instead.

#### Editing

Everyone sends a message with a mistake in it sooner or later. How you fix it depends on where it went.

**To a friend, in a group or in a space**, an edit changes the message for everyone. Use the pencil on the hover bar, **Edit** in the message's menu, or the fastest way: press **Up** in an empty composer. That loads your newest message for editing, even if someone else wrote after you. In a space it's your newest message there; in a thread, your last reply in it. If the composer has text in it, Up moves through your text as usual. An edited message is marked as edited.

**In a text conversation**, a text can't change once it's on the other phone. So **Edit** offers two things:

- **Change on this phone only**, which corrects your own copy;
- **Send correction**, which sends the new words as a follow-up.

**Deleting** works the same way. Between friends and in spaces it removes the message for everyone. In texts it removes it from your phone.

#### Threads

A thread is a side conversation hanging off one message. Threads keep a chat readable: a long back-and-forth about one point can happen without burying everything else.

Start one with **Reply in thread** from a message's hover bar or menu. Under the message, a card appears, at most a column wide, with an accent bar down its side. Its first line shows the thread mark, how many replies there are, and when the last one came. Its second line shows the face and name of whoever replied last and the start of what they wrote.

Press the card to open the thread:

- **On a computer**, it opens in the aside at the window's end, beside the chat, the same place a circle's members list goes. You can keep reading the chat while the thread is open.
- **On a phone**, it opens as a page of its own.

The thread opens at its newest reply and follows new ones as they come in. A short thread shows from its top. Replies are drawn just as the chat draws them, and you can edit and delete your own. A thread's composer is the full composer: files, stickers and voice messages all go into a thread too.

In a circle, threads are also listed in the sidebar under their space, joined to it by a line, newest first. Each is named by the start of the message it hangs from, with its reply count. Pressing one opens the space with the thread beside it.

Marking a space read, or opening it, covers its threads' replies too.

Threads from other networks are kept as threads. Slack, Google Chat and Matrix threads stay off the main chat under an "N replies" card, and **Reply in thread** sends into the network's own thread, so people there see your reply where it belongs.

*Picture of the app: A thread on a phone, as its own page: the message it hangs from at the top, replies under it.*

#### Dates and times

Each message shows its time. A message from before today shows its date as well, such as "Dec 2 · 3:59 AM". The year is added when it's not this year. Today's messages show the time alone.

#### Typing

While a friend is writing to you, or someone is writing in a space you have open, a line above the composer says so and names them. Typing is never stored anywhere. To a friend or a group member, it's sent only while they're online. In a space, it rides the space's passing signal. Your device sends it every three seconds while there's text in your box, and it's forgotten six seconds after the last one.

Typing is shown only in Uplink's own chats: friends, groups of friends, spaces and their threads. It isn't shown for texts or other networks, and there's no setting to turn it off.

#### Scheduling a message

Sometimes the right moment to send something isn't now: a reminder for tomorrow morning, or a reply you'd rather not send at midnight. Write the message, then press and hold Send, or right-click it on a computer, and choose **Schedule message**. You're offered:

- In an hour
- This evening, at 6
- Tomorrow, at 9 in the morning
- Monday, at 9 in the morning, offered from Friday
- **Pick a time**: any time in the next eight days, in steps of five minutes

The message waits in a strip over the composer, with the time it will go. The strip has **Send now**, **Change the time** and **Cancel**.

Scheduling works for words only, not pictures or files. It works everywhere you can write: texts, friends, groups, network chats and spaces. The app sends the message itself while it's running. If the time passes while Uplink is closed, the message goes as soon as it opens.

*Picture of the app: Press and hold Send, or right-click it, to send a message later.*

#### Snoozing a message

The previous chapter covered snoozing a whole conversation. You can also snooze a single message, for something you need to come back to and don't want to lose in the scroll. Press and hold it and choose **Snooze**, then when. At that time it comes back as a notification, and as a reminder pinned at the top of its conversation that shows the message; the conversation itself comes to the top of Messages. **Show the snoozed message** in the reminder takes you to it. Snoozed messages are kept on the device where you snoozed them.

A space can be snoozed as well, from its menu, the same way a conversation is.

#### Smart replies and reminders

Where your device has a small AI model of its own, Uplink uses it to save you some typing. Everything runs on the device; nothing is sent anywhere to do this.

- **Smart replies.** When a message is waiting for an answer, three short replies appear over the composer. They're worked out from the conversation, so "Are you still coming tonight?" might offer "Yes, see you there", "Running late" and "Can't make it". Tap one to send it.
- **Remind me.** A message's menu has **Remind me**: pick when, and you're reminded to follow up. After you send something that promises a thing, such as "I'll send it tomorrow", Uplink offers a reminder by itself.

Which model does the work depends on the device:

| Device | Model |
|---|---|
| Android | Google's ML Kit Smart Reply, and Gemini Nano where the phone has it |
| Mac and iPhone | Apple Intelligence, on macOS 26 and iOS 26 |
| Windows, Linux, browser | none: these suggestions don't appear |

The **Replies** plugin, on from the start, is what offers these; its choices are on its page in **Settings › Plugins**. The same models write the summaries described in Chapter 10.

#### Links

A link in a message becomes a card with the page's picture and title. To make a card, your relay fetches the page, not your device, so the site sees the relay's address and not yours. Previews are on for every site by default. The **Link previews** plugin has the choices.

Some things in messages become buttons by themselves: a date offers to go in your calendar, an address to open in maps, a tracking number to track, a phone number to call. That's the **Quick actions** plugin.

#### The chat map

On a computer, down the right-hand side of a conversation runs a thin gutter called the chat map. It has one short line per message, coloured by who sent it, and longer where the talk was fast. It's a picture of the whole conversation at a glance.

- Hover over it and it magnifies around the pointer, like the Dock on a Mac.
- Press anywhere on it to jump there.
- Hold and drag to scrub through the conversation.
- Hovering or tapping shows the stretches of conversation with the faces of who was talking and a line about each.

When you come back to a conversation, it reopens where you left it, and an arrow at the bottom counts the messages newer than where you are. Press it to jump to the latest.

#### In short

- One composer everywhere. Enter sends on a computer; formatting is plain marks drawn formatted.
- Emoji by picker, by `:shortcode:` or by typing a face in letters.
- Press and hold, right-click, or hover on a computer for reactions, replies, threads, edits and the rest.
- Up in an empty box edits your last message, except in texts, which can only be corrected.
- Schedule from Send's hold menu; snooze a message from its own menu.
- Smart replies and reminders are worked out on your device, where it can.

### 8. Friends

A text goes through your phone company. A message to a friend doesn't. Friends are people you talk to over Uplink itself: messages go over the internet, sealed end to end on your device, and opened only on theirs. No texting plan is involved, so a friend's message reaches you on Wi-Fi with no signal, on a computer with no phone nearby, or on a tablet with no SIM at all.

Being friends is mutual. One of you asks, the other accepts, and from then on you have a conversation that carries everything Uplink can carry: words, pictures and files at full size, voice messages, calls, reactions, edits, replies, typing, read marks, Stardust and coins. This chapter is about becoming friends, what a friend's conversation can do, and how to be sure a friend is who they say they are.

#### Becoming friends by username

Every account has a username. You pick it the first time you open Uplink, and it's how people find you. To add a friend by theirs:

1. Open **Contacts** in the rail and tap **Add a friend**, beside the search.
2. Type their username. It's looked up as you type, and if it exists, their name and picture appear with **Add**.
3. Tap **Add**. Your request waits under **Waiting for them** in your Contacts; tap it there to **Take it back**.

*Picture of the app: Contacts › Add a friend: the username is looked up as you type.*

On their side, your request appears at the top of their Contacts with **Accept** and **Decline**. If you both ask each other, you become friends at once.

*Picture of the app: A request waiting at the top of Contacts.*

Friends are listed in Contacts under **On Uplink**. Tap one to write to them. To end a friendship, open your chat's settings or their card and remove them. Either of you can do it, and it ends for both.

> **Tip.** Before you send requests, add your name and picture in **Settings › Me › Profile**, so people recognise you when your request arrives. A request from a username they don't know, with no picture, is easy to decline.

##### Your add-me link

Typing a username isn't always convenient, so every account has an **add-me link** and the same link as a QR code, in **Settings › Me**. Send the link to someone, or let them scan the code with their phone, and it opens Uplink on your profile with a button to add you. It's the quickest way to become friends with someone sitting next to you.

##### Friends on other relays

Uplink's messages travel through relays: servers that pass sealed messages between devices. Uplink runs twenty of its own around the world, and since 0.13.24 they act as one network. A friend on any of them is just a friend with a plain name, and everything works between you: pictures, files, calls, presence, Stardust and invites. Your phone may be on the London relay while your friend's is on Tokyo's, and neither of you will notice.

Some people run their own relay instead, or use a community one. You can still be friends with someone there: type their username with their relay after it, such as `@maya@relay.example`. Your messages reach them, but some things don't cross to a relay outside Uplink's network, such as calls, presence and Stardust. The chapter on relays and routes says exactly what crosses.

#### Friends by number

Someone you already text, who also has Uplink, can become a friend by number. Their number is what proves who they are, so there's no username to look up.

1. Turn on encryption with them in your text conversation (its settings, then **Encryption**). This exchanges keys by text, which proves each number to the other phone.
2. The conversation then offers **Add friend**. Tap it, and they're asked as they would be for a username.

From then on your messages to them go over the internet instead of as texts, sealed the same way. If at some moment no internet route is up, say your phone has no data, a message goes as the encrypted text it would have been, so it still gets there.

#### Being found

People who already know you on another network or by your number can find you on Uplink, if you let them. In **Settings › Me**:

- **Verify your number.** A verified number lets people who have it in their contacts see that you're on Uplink. It also adds a small verified mark beside your name.
- **Link your other accounts.** Discord, X, Telegram and other accounts can be linked to your profile, so friends there can find you here.
- **Tell friends I'm here.** With this on, people whose contacts include you are told you've joined.

The other side of that is **Settings › Me › Friends joining**. Add the usernames or handles of people you'd like to know about, and Uplink tells you when they join. It's useful when you've persuaded someone to try it and want to say hello when they arrive.

#### Being seen: presence and status

Friends see each other's presence: a small dot on your picture that says whether you're around. You choose what it says in **Settings › Me**, under **Show me as**:

| Choice | What friends see |
|---|---|
| **Online** | A coloured dot while Uplink is open on any of your devices |
| **Away** | A grey dot ringed in the page's colour, so friends know you may be slow to answer |
| **Busy** | A dot that says not to expect an answer now |
| **Invisible** | Nothing: you look offline, though messages still reach you |

Presence is sent only to friends and to members of circles you share, never to strangers. Like typing, it isn't stored: it's passed along while you're connected, and forgotten when you're not. A friend on a relay outside Uplink's network doesn't see it.

Your profile carries the rest of what friends see about you: your name and picture, a status line, a banner, and whatever you wear from the shop, such as a nameplate behind your name or a border round your picture. The chapter on your profile covers these. Two optional activity plugins can add the game you're playing or the song you're listening to beside your name, each with switches for whether friends, circles or both are told.

#### Calling a friend

The phone and camera buttons in a friend's conversation start a voice or video call. Every device they're signed in on rings, with **Accept** and **Decline**, and the call is answered on whichever device they pick up. A call with a friend can go directly between your two devices once it's set up, which is faster, but never reveals your address to anyone who isn't your friend. With **Mask my IP address** on, even friends' calls go through the relay. The part on calls covers everything a call can do.

#### Groups of friends

**New › New group** makes a group from your friends. It isn't a group text. Messages go over Uplink, sealed for each member, and the group has a name, members and admins. Each group comes with a space of its own for calls, so a group of friends can talk as well as write. Admins can add and remove people and change the name; anyone can leave.

A group of friends is a lighter thing than a circle. It has no sidebar of spaces, no roles beyond admin, and no invite links. When a group grows into a community with several topics, make it a circle instead (Part Three).

#### What a friend's conversation carries

A friend's conversation looks like any other, but it carries much more than a text can.

| Thing | How it travels |
|---|---|
| Words, replies, reactions, edits, deletions | Sealed end to end, to every device of theirs |
| Pictures and files | Sealed end to end, at full size, up to five at a time from **+ › Photos** or **+ › Files** |
| Voice messages | Sealed, at full quality |
| Calls, voice and video | Set up sealed; sound and picture sealed by the call itself |
| Typing | Sent only while they're online, never stored |
| Read marks | Sent to them and to your own other devices |
| Stardust | Sent through the relay, which keeps the count |
| Coins | Sent by your wallet, on a blockchain, with a card in the chat |

Messages reach every device a friend is signed in on, and copies of what you send reach your own other devices, so a conversation is the same on your phone and your computer. If a friend is away, offline or with their phone off, the relay keeps their messages for up to 30 days and hands them over when they come back. In that time a device keeps each key it needs for 38 days, so even a message held for a month can still be opened.

Since 0.13.18, messages between friends are sealed with post-quantum encryption by default, so they stay sealed even against a future quantum computer. The chapter on how messages are sealed explains this, and what it costs.

On an Android phone with Uplink closed, a friend's message still arrives as a full notification: their name, their picture, every unread line, and **Reply**, **Mark as read** and **Mute** buttons. A reply typed into the notification is sent without opening the app. Chapter 10 covers notifications.

#### Safety numbers

Encryption is only as good as your certainty about whose key you're using. If someone could slip their own key in place of your friend's, they could read your messages and pass them on, and neither of you would notice. A **safety number** is how you rule that out.

Open your conversation with a friend, then its settings, then **Safety number**. You'll see 60 digits in twelve groups of five, and a QR code. The number is worked out from both your keys together, so your friend sees exactly the same number on their side. If the numbers match, nobody is in between.

*Picture of the app: Sixty digits and a code: the same on both phones when nobody is in between.*

There are two ways to compare:

- **In person, or on a call.** Read the groups to each other. It takes about a minute. The groups read left to right even in right-to-left languages, so you're both reading the same order.
- **By scanning.** On Android, scan the code on your friend's phone. A match is checked for you.

When they match, mark the friend as **verified**. If their key ever changes, the mark goes away and the conversation says so, and you can compare again.

Most people never compare safety numbers, and for everyday chat that's reasonable. It matters when the conversation does: when you're talking about something sensitive, or when you have reason to think someone might try to get in between.

> **Note.** Safety numbers for friends by username came in 0.13.25. Encrypted texts with someone by number have their own safety number of 30 digits, in the conversation's Encryption page. A computer that only shows its paired phone's friends doesn't show safety numbers; compare on the phone.

##### A friend's new device

When a friend signs in on a new device, their conversation says so: "*Maya's account has a new device*", with **Press to compare the safety number** where there is one. A new phone or a new laptop is normal, and most of the time that's all it is. The line is there so that if your friend hasn't got a new device, you'll notice.

*Picture of the app: A line in the conversation when a friend's account gains a device.*

To avoid crying wolf, the notice stays quiet for a friend's first day on Uplink, after a restore, and for friends on old versions, and several new devices within a day are folded into one line.

Your own devices are watched the same way. A device that holds your recovery words checks every 30 minutes that the devices it hears from are on your account's list. One that isn't, and has been active for six hours or more, raises a warning: a notification on Android, a row in **Settings › Me**, and a **Not on your list** section on the devices page, with **It's mine** to clear it. If it isn't yours, the chapter on security covers starting over with new keys.

#### Vouching

A friend can vouch that your account is really you, for a year. It's a signed statement, made from their account, that they know you. Your profile then shows that friend's vouch to people who have that friend too. Each person counts only vouches by their own friends, never a count of everyone, so vouches can't be farmed by strangers.

Vouches are on your profile card. **Show friends who vouches for me** in **Settings › Me** decides whether friends see them at all.

#### Stardust and coins

Two things in a friend's **+** menu move value from you to them.

**Send Stardust.** Stardust is Uplink's own points (the part on Stardust covers what they are and where they come from). In a friend's chat, **+ › Send Stardust** sends up to 100 at a time, with a note of up to 80 characters. You confirm before it goes. It shows as a card in the chat, drawn as sent only once the relay agrees it went through. A friend on an older version sees a plain line such as "I sent you 20 stardust".

*Picture of the app: The + menu in a friend's chat, with Stardust and coins beside photos and files.*

**Send coins.** With the Wallet plugin added, **+ › Send coins** sends MON or USDC on Monad from your wallet, and **Share my wallet address** sends your address. A wallet drawer beside the composer shows your balances, what you've sent each other, and **Send**, **Request** and **My address**. Every transfer is approved in your wallet before it goes. The chapter on the wallet covers this fully.

#### Notes to self

At the top of your conversations list is a chat with yourself. Many people use a chat with themselves as a scratchpad: a link to read later, a shopping list, a picture to find again. From 0.13.9 Uplink gave this a proper place as **Notes to self**, a conversation that was the same on every device.

From 0.13.43 it's **Notes**: a single Markdown note in a proper editor, synced line by line between your devices. The first time you open Notes, everything from the old conversation is folded into it, and the old conversation is kept behind **Earlier notes** in its header, read-only. Chapter 10 covers Notes.

#### In short

- Friends talk over Uplink, sealed end to end, with no texting plan.
- Add by username in Contacts, by your add-me link or QR code, or by number after turning on encryption.
- Friends on Uplink's twenty relays are one network; friends on other relays get messages but not everything.
- Groups of friends are lighter than circles, each with a space for calls.
- Compare the 60-digit safety number when it matters; watch for new-device notices.
- Vouches, Stardust and coins all live in a friend's conversation.

### 9. All your chats in one inbox

Most people don't talk on one app. There's a family group on WhatsApp, work on Slack or Teams, old friends on Telegram, a few privacy-minded people on Signal, a gaming crowd on Discord, and texts underneath it all. Every one of those is a separate app with its own notifications and its own unread counts.

Uplink can bring them into one list. Link your other chat accounts and their conversations appear in Messages beside your texts, friends and circles. You read, reply, react and search them in one place, with one set of notifications. Your messages travel between your device and each network directly, never through Uplink's servers, and each network still holds its own conversations, so nothing is moved or lost by linking.

This chapter covers which networks can be linked, how each signs in, what's honest to know about the ones that don't officially allow other apps, and two tools that make a busy inbox bearable: the browser extension that signs your devices in, and Human check, which holds strangers at the door.

#### Official networks and plugins

Networks come in two kinds.

**Official networks** are part of Uplink from the start: **Telegram** and **Signal**. They're under **Settings › Connections**, ready to sign in to. Your texts are separate from both, and on by default on Android.

**Network plugins** are the rest: **WhatsApp**, **Matrix**, **Microsoft Teams**, **Google Chat**, **Messenger**, **Instagram**, **Discord**, **X** and **Slack**. They're off until you switch them on, and while off they don't run, don't connect, and show no chats. Open one under **Settings › Connections › Plugins** and turn on **Use network** to connect it. Turn it off and it's signed out and left alone.

*Picture of the app: Settings › Connections: the official networks, and the plugins that stay off until you turn them on.*

The difference matters because many of these networks don't officially let other apps in. A plugin signs in the way the network's own website or app does. Some networks tolerate that; some forbid it in their terms and may limit or ban an account they catch doing it. So each plugin shows a plain warning before it connects, and you agree to it first. The rule of thumb is simple: only link an account you could live without.

| Network | How it signs in | What it brings |
|---|---|---|
| Telegram | Your number and a code | All your chats, with history |
| Signal | Linked as a device, by QR code | Everything from when you link |
| WhatsApp | Linked as a device, by QR code or an 8-character code | Your chats |
| Matrix | Any server, in your browser, or with a password | Rooms and direct messages, encrypted ones too |
| Microsoft Teams | Work or school account | Your Teams chats |
| Google Chat | Google Workspace account | Your Google Chat messages |
| Messenger, Instagram | Your browser's sign-in | Direct messages |
| Discord | Your browser's sign-in | Direct messages, group chats, and your servers on the rail |
| X | Your browser's sign-in, and your X Chat passcode | Direct messages |
| Slack | Your browser's sign-in | One workspace's channels and direct messages |

**Coming soon:** **Bluesky** and **Mastodon** direct messages are built but not yet offered; they show as Coming soon in Settings. LinkedIn was tried and removed, because LinkedIn signed the session out whenever another app used it.

#### Signing in, network by network

##### Telegram

1. Open **Settings › Connections › Telegram › Sign in to Telegram**.
2. Type the number of your Telegram account, with its country code, and tap **Next**.
3. Telegram sends a code to your Telegram app, or texts it. Type it in.
4. If your account has a cloud password, Uplink asks for it.

*Picture of the app: Signing in to Telegram with your number; a code follows in Telegram itself.*

Your chats arrive with their history. On a computer you can choose **Sign in with your phone** instead and approve it in Telegram on your phone, with no code to type.

Telegram is the most complete network in Uplink, because Telegram publishes an official library for other apps to use. Uplink uses that library, so what you do in Uplink is exactly what Telegram's own apps would do.

##### Signal

Signal has no way in for other apps, but it lets you link extra devices, the way Signal Desktop is linked. Uplink becomes one of those devices.

1. Open **Settings › Connections › Signal › Link Signal**. A QR code appears.
2. On the phone where Signal is set up, open Signal's **Settings › Linked devices › Link new device**, and scan the code.

Signal doesn't give a new linked device any history, so messages from before you linked don't come over; everything from then on does. Signal on a Mac works today; **Signal on Windows** is coming soon.

##### WhatsApp

WhatsApp has no official way for other apps to link, and it may ban accounts it sees using unofficial ones. Uplink tells you so before linking, and means it.

1. Open **Settings › Connections › WhatsApp** and turn on **Use WhatsApp**. The warning appears; tap **I understand, link WhatsApp** to go on.
2. Scan the QR code with WhatsApp's **Linked devices › Link a device**, or choose **Link with phone number instead** and type the 8-character code into WhatsApp on your phone.

*Picture of the app: Linking WhatsApp as another device, by its code or by an 8-character code typed on the phone.*

**WhatsApp on Windows** is coming soon; it works on Android and Mac.

##### Matrix

Matrix is an open network of many servers, and any of them works. Open **Settings › Connections › Matrix**, type your server or your whole user id, such as `@you:matrix.org` (empty means matrix.org), and sign in in your browser. Servers that still accept a password have **Or with a password**. Matrix rooms can be end-to-end encrypted; to read older encrypted messages, use **Unlock older messages** with your Matrix recovery key.

##### Microsoft Teams and Google Chat

Both are plugins, switched on under **Settings › Connections › Plugins** like the others. **Microsoft Teams** is for work or school accounts, and your organisation's IT may need to approve Uplink before it can connect. **Google Chat** is for Google Workspace accounts, not personal Gmail.

##### Messenger, Instagram, Discord, X and Slack

These five have no way in for other apps at all, so Uplink signs in with your browser's own session: the same cookies a browser uses to keep you signed in on their websites. There are two ways to give Uplink that session:

- **The browser extension**, which does it for every device of yours at once. This is the easy way, and the next section explains it.
- **Paste a request** copied from the site's developer tools, for people who'd rather not install an extension.

What each brings:

- **Messenger** and **Instagram**: your direct messages.
- **Discord**: your direct messages and group chats, and the servers you choose as workspaces on the rail, covered later in this chapter.
- **X**: your direct messages. They're end-to-end encrypted on X, so Uplink asks once for your 4-digit X Chat passcode, the one x.com/messages asks for, and doesn't keep it.
- **Slack**: one workspace's channels and direct messages.

None of them allows other apps. Discord's terms forbid automating a user account and Discord can disable an account that does it. X may lock or limit an account. A Slack workspace's admins can sign the session out. Uplink can't change any of that; it can only be honest about it.

#### The browser extension

Signing in with a browser session is fiddly: you'd have to copy a request out of developer tools, and do it again on every device, and again whenever the site refreshes your sign-in. The **Uplink keys** extension does all of that for you. You sign in to those networks in Chrome as you always do, and every device signed in to your Uplink account is signed in too.

##### Adding it

It isn't in the Chrome Web Store yet, so Chrome adds it from a folder you download. Edge, Brave and other browsers built on Chrome take it the same way.

1. Download `uplink-keys.zip` from the docs and unzip it. Keep the folder somewhere permanent, not a Downloads folder you clear: Chrome loads the extension from it each time it starts.
2. Go to `chrome://extensions` and turn on **Developer mode**, at the top right.
3. Click **Load unpacked** and choose the folder. **Uplink keys** appears in the list. Pin it from the puzzle piece in the toolbar.
4. Click it and sign in with your Uplink username and password. If your account has a verified phone number, choose **Text me a code** and type the code. That is what lets it seal your sign-ins so only your devices can open them.

##### Using it

Sign in to Messenger, Instagram, Discord, X or Slack in that browser. Discord and Slack need one of their pages opened once after you sign in, so the extension sees the sign-in they send with each request. A few seconds later the extension seals that sign-in and hands it to Uplink's relay. Each of your devices picks it up, switches on that plugin and signs in. When the sites refresh your sign-in, it's sent again by itself.

It also sets up **Google Messages** for a computer. Normally that means opening a private window, signing in to Google and copying a request out of developer tools. With the extension:

1. In `chrome://extensions`, open **Details** on Uplink keys and turn on **Allow in Incognito**. It only ever opens its own private window, for this.
2. In the extension, choose **Set up Google Messages**. A private window opens on Google's sign-in. Sign in with the Google account your Google Messages uses. The window closes by itself once Uplink has the sign-in.
3. On the device you want it on, open **Settings › Google Messages** and choose **Use the Google sign-in from your browser**. Google Messages on your phone asks you to tap an emoji: tap the one Uplink shows. That last tap is Google's own check and can't be skipped.

##### What it can and can't see

The extension is deliberately narrow:

- It reads only the sign-in cookies of Messenger, Instagram, Discord, X and Slack; the sign-in Discord and Slack send with their own requests; and Google's cookies from the private window it opens for Google Messages. Nothing from other sites, and nothing from the pages themselves.
- It never reads your browser's own Google sign-in, only the private window's.
- What it sends is sealed with a key made from your account's recovery words. Uplink's relay keeps one sealed copy for your account and can't open it.
- Discord and Slack tokens are kept in memory only while you're signed in; cookies are kept as a fingerprint, not themselves; both are dropped when you sign out.
- Your password is used the moment you type it and never kept. Unless you tick **Stay signed in**, the extension forgets your account when the browser closes.

To stop, sign out of the extension or remove it from Chrome. Your devices keep the sign-ins they already have until you sign out of those plugins in Uplink.

#### On every device

Sign in to a network once and your other devices follow, whether the sign-in came from the extension or from one device. A device that was off, or whose first try failed, tries again after 5 minutes, 30 minutes, 3 hours and 20 hours. A network you switched off on purpose stays off on that device, and one you signed out of isn't signed back in behind your back. Switching a network plugin on or off on one device syncs to the others.

#### Living with networks in Messages

Once linked, a network's conversations behave like any other row in Messages. They sort with everything else, show unread counts, can be pinned, muted, archived and snoozed, and search finds them. A small logo by each row's picture says which network it came from.

##### Formatting, reactions and edits

Uplink's formatting marks (Chapter 7) are drawn in network chats too, and sent as each network understands them where it can. Reactions appear as pills under messages in group chats and channels. Edits and deletions work where the network allows them.

##### Threads

A thread in Slack, Google Chat or Matrix stays a thread in Uplink. Its replies are kept off the main chat, under an "N replies" card on the message they answer. Press it to read the thread: beside the chat on a computer, as its own page on a phone. **Reply in thread** sends into the network's own thread, so people there see your reply where they expect it.

A reply in a Slack thread doesn't move its channel to the top of Messages. Busy Slack workspaces have threads going all day, and before 0.13.40 a channel would jump to the top every time someone replied deep in an old thread.

##### Pictures and files

Pictures and files from Discord, Slack, X, Messenger, Instagram, WhatsApp and Matrix are fetched once and kept, so they don't download again every time a chat is drawn.

##### Unlinking

Open the network in **Settings › Connections** and sign out or unlink. Its chats leave Uplink. Nothing is deleted from the network itself.

#### Human check: strangers wait at the door

Linking many networks has a cost: more ways for spam bots to reach you. A Telegram account can be messaged by anyone who has your username, and plenty of those messages come from bots. **Human check** is a plugin that holds a first message from someone new until its sender proves they're a person.

It's off until you add it, from **Settings › Plugins**. On its page you choose which networks it guards; each is off until chosen. For a guarded network, a new chat is one that:

- wasn't there when you turned the guard on;
- is one to one, unless you choose to guard groups too;
- isn't from the network's own account or a known bot;
- is from someone not in that network's contacts;
- you never wrote in yourself.

Such a chat is held at once. It appears in no list, in no unread count, and makes no notification. Uplink then sends one short question in that chat, saying plainly that it's an automatic check from your app. The question is easy for a person and hard for a bot that sends the same message to thousands: arithmetic written in words ("What is seven plus five?"), a word picked out of a sentence ("What is the third word of: …?"), or a small riddle.

The sender's next messages are judged on your device:

- A right answer lets the chat through. From then on it's a chat like any other.
- A wrong answer gets one more question.
- A second wrong answer leaves it held, and nothing more is sent.

A short answer with the right word in it passes: "12", "it's 12" and "twelve!" all count. A long reply that throws every number at the question doesn't.

*Picture of the app: Human check at work: one question in the chat, answered by a person, and the chat is let through.*

Held chats aren't lost. A **Held** row over Messages opens a page of everything waiting, where you can let a chat in or block it by hand. Writing in a held chat yourself lets it in too.

The questions are made and checked on your device; nothing about a chat leaves it except the question itself, sent in that chat. Two devices signed in to the same account ask the same question in the same chat, so a sender is never asked twice. Human check works on phones and computers alike.

#### Discord servers

Discord is more than a list of chats: it's servers, each with its channels, members and roles. So besides your direct messages and group chats, the Discord plugin brings each server you're in into Uplink as a **workspace**: a face on the rail, below your circles, that opens the way a circle does.

- Its channels are listed under their categories, in Discord's own order, with a thread or a forum's post under its channel. You read and write there with replies, reactions, pictures and files. A channel you may only read says so, and a channel's slow mode is kept.
- **People** lists who is in the server, with their profiles and whether they're on. You see who's typing. **Search** finds messages across the server, **Pinned messages** shows a channel's pins, and the server's own emoji are there to use. Where your role in the server allows, you can make a channel or change its topic.
- Mutes follow Discord. A server, category or channel muted in Discord counts nothing in Uplink and makes no notification.
- Your direct messages and group chats belong to your account, not to a server, so they stay among your conversations.

One sign-in covers every server you're in, and you choose which are in Uplink. Once you're signed in, Discord's page in **Settings › Connections** (and the plugin's own page) lists your servers under **Servers**, each with a switch. One switched off is left out: not on the rail, and nothing from it is loaded, counted or notified. Servers you join later are on.

There is no Discord voice in Uplink. Voice channels aren't shown, and calls on Discord stay in Discord.

Servers as workspaces arrived in 0.13.53, and following Discord's mutes and choosing servers in 0.13.54. They were built against a stand-in for Discord and haven't yet been tried on a real Discord account, so treat them as new, and send what goes wrong with **Share feedback**.

#### In short

- Telegram and Signal are built in; WhatsApp, Matrix, Teams, Google Chat, Messenger, Instagram, Discord, X and Slack are plugins, off until you switch them on.
- Networks without a way in for other apps may limit accounts that use one. Link only what you can afford to lose.
- The Uplink keys extension signs every device in from your browser, and seals what it sends.
- Threads from Slack, Google Chat and Matrix stay threads.
- Human check holds strangers' first messages until they answer a simple question.
- Discord servers open on the rail as workspaces, the ones you choose; there is no Discord voice in Uplink.

### 10. Notes, TL;DR and notifications

The last four chapters were about the conversations themselves. This one is about keeping up with them. When you talk in a dozen places, the hard part isn't writing; it's knowing what needs you, catching up after a day away, and keeping somewhere to put your own thoughts. Uplink has three tools for that. **Notes** is a single page of your own, the same on every device. The **TL;DR dashboard** sums up the last day of everything on one page. **Notifications** tell you when something arrives, with enough in them to act without opening the app. The chapter ends with summaries, widgets and the badge on the app's icon, which are smaller versions of the same idea.

#### Notes

##### Where Notes came from

People have always used messaging apps to talk to themselves. You send yourself a link to read later, a photo of a parking spot, a list for the shops. Uplink gave this a place early on with **Notes to self**, a conversation with yourself at the top of Messages that was the same on every device. It worked, but a chat is an awkward shape for notes: everything is a separate bubble in time order, you can't fix a line you wrote last week, and a list you keep adding to ends up scattered across forty messages.

So from 0.13.43, Notes is **one note**: a single page of Markdown in a proper editor, the same on every device.

##### Opening it

Notes sits where Notes to self did, at the top of Messages. It can also be opened from Contacts, from your own profile card, and from your entry in a person's sheet, all of which used to open the old chat.

The first time you open it, everything from the old Notes to self conversation is folded into the note, so nothing you kept there is lost. The old conversation is still there, read-only, behind **Earlier notes** in the note's header, for anything you want to see as it was, with its pictures and dates.

*Picture of the app: Notes: one page of Markdown, the same on every device, with Earlier notes behind the header.*

##### Writing in it

The editor is Ghost.md's, built for Markdown. You write plain text, and the marks are drawn as you type:

- `#`, `##` and `###` at the start of a line make headings.
- `-` or `*` starts a bullet list, `1.` a numbered one, and `- [ ]` a checklist you can tick.
- `**bold**`, `*italic*`, `` `code` `` and `[links](https://…)` work as they do in messages.
- `>` starts a quote, and three backticks fence a block of code.

Because it's Markdown, the note is also plain text. Copy it out and it reads fine anywhere; paste Markdown in from elsewhere and it's drawn properly.

There's no Save button. The note is saved a second and a half after you stop typing, and at once when you leave it or Uplink goes into the background.

##### The same on every device

Notes is the same on your phone, your computer and anywhere else you're signed in. Edits travel between your devices as changed lines, sealed for your devices alone, through your relay and through the private room your devices share.

That design is what lets two devices be edited apart and still agree afterwards. Suppose your phone is offline on a train and you add a line to your shopping list, while at home your computer adds a line to a different list in the same note. When the phone comes back, both lines are kept. Only when two devices changed the same line does one win, and then it's the newer edit. For a note that one person writes in, that's almost always what you'd want.

> **Note.** A computer that only shows its paired phone's conversations, rather than running its own account, keeps the old Notes to self conversation instead of the new note. A computer signed in to your account in its own right gets the note.

#### The TL;DR dashboard

Coming back after a day away is the worst moment in any messaging app. Every conversation has something in it, the unread counts don't say what matters, and the only way to find out is to open each one in turn. The TL;DR dashboard is for that moment: one page that shows the last 24 hours of your circles, your DMs and your other chats, with what you missed first.

##### Turning it on

On a computer, or a phone or tablet wide enough to show a pane beside the list, the empty pane says **Choose a conversation** under the Uplink logo. Under that is a switch: **Enable TL;DR Dashboard**. Turn it on and the dashboard takes the pane's place whenever no conversation is open, with the same switch in its header to turn it off.

It's off until you turn it on. A phone held upright has no side pane, so the switch isn't there.

*Picture of the app: The switch under the logo in the empty pane, on a computer.*

##### What it shows

At the top are three tiles: **Circles**, **DMs** and **Chats**. Each counts what you missed and how many messages there were today.

Under them is a card for each place that had something in the last day:

- each text conversation and each friend's DM;
- each conversation from your other networks;
- one card per circle, covering all its spaces;
- spaces of your own.

The cards are in a deliberate order. First come the ones you **missed**: unread and not muted, including unread messages older than a day. Among those, the ones that mention you come first. Missed cards are ringed, with their unread count, and an **@** where you're mentioned. After the missed cards come the rest, newest first.

Pressing a card opens its conversation, its network chat, or its circle at the space with unread messages.

*Picture of the app: The dashboard's cards: what you missed first, each summed up on your device.*

##### What a card says

Each card sums up its conversation in a sentence or two, written by your device's own AI model where it has one. That's Gemini Nano on Android, and Apple Intelligence on a Mac or an iPhone, on macOS 26 or iOS 26. It needs **Summaries** to be on, which it is by default, and the model to have finished downloading.

Where there's no model, as on Windows, Linux and in a browser, or while it's still being fetched, each card shows its newest three lines instead. That's less clever but still much faster than opening each conversation.

##### What it leaves alone

The dashboard is a reader, not an actor:

- It leaves out archived, blocked and snoozed conversations, conversations held as spam, and chats held by Human check. Each of those is somewhere you put a conversation on purpose to get it out of the way, and the dashboard respects that.
- It marks nothing as read. Looking at the dashboard doesn't change what's unread anywhere.
- It fetches nothing and sends nothing. Everything on it is what your device already has, and the summaries are written on your device.

#### Summaries

Summaries are the same on-device sum-ups the dashboard uses, offered in two more places:

- **In the list.** When several messages are waiting in a conversation, its row can show a short summary in italics after a » mark, in place of the newest message.
- **In a conversation.** When a burst of messages has come in, a tap over the composer sums it up. **Close the summary** puts it away.

They're switched in **Settings › Messages › Summaries** (**Summarize unread conversations**). The model they need comes with the operating system. On Android the phone fetches its model over Wi-Fi the first time, and Uplink says so while it waits. Nothing is ever sent anywhere to make a summary.

| Device | Summaries |
|---|---|
| Android | Gemini Nano, on phones that have it |
| Mac | Apple Intelligence, on macOS 26 |
| iPhone | Apple Intelligence, on iOS 26 |
| Windows, Linux, browser | Not available |

#### Notifications

A notification has one job: tell you something arrived, and say enough that you can decide whether it needs you now. Uplink's notifications try to give you the whole message and the means to answer it, so that often you don't need to open the app at all.

##### On an Android phone

A friend's message arrives as a notification with their **name**, their **picture**, and **every unread message** from them, not only the newest. Under it are three buttons:

- **Reply**, typed straight into the notification. It's sent with Uplink still closed.
- **Mark as read**, which marks it read on all your devices.
- **Mute**, which silences the conversation.

This works with Uplink fully closed. When a message arrives for a closed app, Android starts Uplink briefly without a screen, Uplink opens the sealed message, and posts the full notification. Only if that fails does it fall back to a plain "New message" notification. Before 0.13.36, a closed app could only say "New message".

You won't get a notification for a message you sent yourself from another device, or while a paired computer of yours is open and showing the conversation.

Texts, RCS, network chats and spaces notify too. A few rules decide what makes a sound:

- **Muted conversations** arrive without a notification.
- **Spam** never notifies. Later texts in a conversation that's in Spam arrive silently; **Not spam** turns its notifications back on.
- **Quiet hours** keeps strangers silent at night, and keeps spam, political texts, debt collectors and sales silent always. A quiet text is still shown, on its own notification channel; it just doesn't buzz. That's a plugin, covered in the part on plugins.
- **Spaces** notify only when someone writes **@** and your name. A space's other messages don't notify; you see them as unread instead.

**Settings › Messages › Notifications** holds the rest:

- **Message previews**: whether a notification shows the message's words. Off, it says "New message" and who it's from. Useful if your phone's lock screen is often seen by others.
- **The Copy code button**: texts with a sign-in code get a button on their notification to copy it. Four to eight digits in a text that talks about a code, a PIN, a password or signing in, from a number not in your contacts, count.
- **Mentions** in spaces and circles.
- **Joins in circles**: a notification when someone joins a circle you run.
- **Conversation bubbles**: a conversation's notification gets a bubble button. Press it to keep that conversation floating on the side of the screen, where it opens over whatever you're doing. Drag a bubble to the X to put it away. If Android has bubbles off for Uplink, this row says so and takes you to Android's setting.

A page in **Settings › Messages** lists which of Uplink's notifications still make a sound, with the way to silence each one.

> **Note.** Android stops an app a few minutes after the screen goes off unless it shows a notification. If you've linked networks like Telegram or Signal, whose connections live inside the app, or switched on **Ring when the app is closed** for calls, Uplink keeps running and shows one quiet line at the foot of your notifications to be allowed to. It's as quiet as Android allows, and Android won't let an app hide it. Friends' messages don't need it: those reach a closed app anyway.

*Picture of the app: Settings › Messages › Notifications on an Android phone.*

##### On a Mac

The Mac shows its own notifications for friends' messages and for texts from your paired phone, with the sender's name and the start of what they wrote. They appear only while Uplink is behind another window. If you're already looking at Uplink there's nothing to tell you. They clear themselves once the message is read anywhere, on the Mac or on another device. A friend's message also plays the message sound.

##### On Windows and Linux

Windows and Linux don't show Uplink's notifications yet: a message for a minimised Uplink doesn't pop up. Notifications for networks and mentions on all computers are still to come.

##### On an iPhone

The iPhone app isn't out yet. When it is, notifications that wake it while closed are among the things listed as coming soon.

##### When the app is locked

If you've set **Lock the app** (the chapter on security covers it), notifications still arrive but hide their words, so someone holding your locked phone learns that a message came and from whom, but not what it says. A friend's call can still be answered or declined from the lock screen.

#### The badge on the app's icon

Uplink's icon tells you how much is waiting:

- **On a Mac**, the Dock icon shows the number of unread items across what the navigation shows: messages, circles and the archive.
- **On Android**, each conversation's notification carries its unread count, so launchers that put numbers on icons show the total.

#### Widgets on Android

Three home-screen widgets put Uplink on your phone's home screen without opening it. Long-press the home screen, choose Widgets, and find Uplink:

| Widget | Shows |
|---|---|
| **Unread** | How many conversations are waiting, and who from |
| **Conversations** | Your newest conversations; press one to open it |
| **People** | The people you wrote with last, a press away |

*Picture of the app: Settings › Messages › Summaries, which the dashboard's cards use too.*

#### Putting it together

These tools work best together. A reasonable rhythm for a busy day looks like this:

1. Let notifications handle the urgent things: a friend's message you can answer from the notification, a call, a mention.
2. Mute busy groups and channels you want to read but don't need to be interrupted by. Their unread counts still show, and the dashboard still sums them up.
3. Snooze what you'll deal with later, so it comes back when you said.
4. When you sit down after time away, open the TL;DR dashboard and go through the missed cards first.
5. Put anything you need to remember in Notes, where it's on every device and stays put.

#### In short

- Notes is one Markdown note, saved as you type, merged line by line across your devices. The old Notes to self chat is behind Earlier notes.
- The TL;DR dashboard shows the last 24 hours, missed and mentioned first, summed up on your device. It's off until you switch it on in the empty pane, and it marks nothing read.
- Summaries in the list and over the composer use the same on-device models: Android and Apple devices only.
- On Android, friends' notifications show every unread line with Reply, Mark as read and Mute, even with the app closed. Macs notify while Uplink is in the background. Windows, Linux and iPhone notifications are still to come.
- The Mac's Dock badge and Android's launcher count what's unread; Android has three home-screen widgets.

## Part Three: Circles

A conversation is between people who already know each other. A circle is where a group lives: a club, a team, a family, a set of friends who play games together on a Thursday night. Everything in this part is about those groups: how a circle is made and joined, the spaces inside it, who may do what, the open floor you can walk around on, the shared drive, and the two ways a circle reaches past itself, blends with other circles and Claude.

### 11. Circles

If you have used Discord, a circle will feel familiar: a group of people with a sidebar of rooms, some for talking in writing, some for talking out loud, some for sharing files. If you have only used group chats, a circle is what a group chat becomes once it needs more than one thread of talk. The book club wants one place for the reading schedule, another to argue about chapter nine, and a voice room for the Sunday meeting. A circle holds all three, along with everyone in them.

Three things set a circle apart from the group chats you may know.

- **It is sealed end to end.** Every message, every file and every call is locked on the sender's device with a key only the circle's members hold. Uplink's relays carry the locked pieces and can open none of them. Chapter 13 explains the keys, and how they change when someone is removed.
- **It belongs to its members, not to a company's server.** The circle's description (its name, its spaces, its roles, who owns it) is a signed list every member's app holds. The relay passes it around, but no relay decides what it says.
- **It is not tied to one device.** A circle you join on your phone is on your computer as soon as that computer is signed in to your account, and on any other device you add later.

This chapter covers making a circle, getting people into it, what a newcomer sees, and the furniture around the spaces: the members panel, the circle's settings, its picture and banner, and leaving. The spaces themselves have Chapter 12 to themselves.

#### What a circle looks like

Down the left edge of the app is the rail. At its top is Home, Uplink's logo, which takes you back to your conversations from wherever you are. Under it, each circle you belong to has a round face: its picture, or its icon on its colour. A small bar beside a face says that circle is open; a dot or a number on one says something in it is unread.

*Picture of the app: A circle open beside the rail: its spaces, with who is talking in the Lounge and three unread in General.*

Press a circle's face and the circle opens in place of your list of conversations. At the top is its banner, a wide picture across the head of the sidebar, with the circle's name over it. Under that come its spaces, arranged in groupings: perhaps "Text" with General and Announcements, then "Voice" with Lounge and Gaming. Scroll the spaces up and the banner shrinks to a strip with just the name, then grows back when you reach the top again.

A voice space with people in its call lists them right there under its name, each with their picture. If you are in that call too, whoever is talking has a green ring. A camera or a shared screen shows as a small mark beside the person. So you can see at a glance, without opening anything, that four people are in the Lounge and one of them is sharing their screen.

Threads hang under their space as well. Each thread is a row joined to its space by a thin line, named by the start of the message it grew from, with its count of replies. The newest threads come first. Pressing one opens the space with the thread beside it. Chapter 12 has more on threads.

> **Note.** On a phone held upright, a circle takes the whole screen: its sidebar of spaces is a page, and opening a space slides its chat over it. Swipe right from anywhere on the page to go back: from a space to its circle, from a circle to your conversations.

#### Making a circle

There are two ways in. Press the circled plus under your circles in the rail and choose **New circle**, or use **New** at the rail's foot, which has New circle among its choices. Either opens the same short form.

*Picture of the app: The circled plus under your circles in the rail starts a new circle.*

1. **A name, a colour and an icon.** The name is what everyone sees. The colour and icon make the circle's face in the rail until it has a picture. You can choose a picture now, or later from Circle settings.
2. **First spaces.** The circle starts with a couple of spaces already made, usually a text chat and a voice space. Press one to rename it or change its kind. You can add more now, including a Files space, or come back for them later.
3. **Bring friends.** Your friends are listed with a tick box each. Tick the ones to invite straight away. Anyone else you can invite afterwards.

Press Create, and the circle is made on your device. Its first signed description goes up to the relay, and you are its owner. The owner is a single person, the one who made it, and that matters later: only the owner can delete the circle or make admins.

##### A picture and a banner

In **Circle settings**, whoever may change the circle can choose a picture and a banner.

- **Choose a picture** replaces the icon on the circle's face. After choosing a picture from your phone or computer, you position it: drag it, and pinch or scroll to make it larger, until the round window holds the part you want. **Use picture** sets it.
- **Choose a banner** works the same way, with a wide window instead of a round one. The banner is the strip across the top of the circle's sidebar.

What goes up is a copy the app makes at the picture's own size, so the face stays sharp on a large screen. Everyone sees a small copy at once and the full one as soon as it reaches their device. The picture you chose on your own device is left untouched where it was.

If a picture can't be used, the app says why: a file that isn't a picture the device can read (a JPEG or a PNG always works), a full-size copy that didn't reach the relay, or a role that doesn't allow changing the circle. **Use the icon instead** and **Remove the banner** undo them.

#### Getting people in

A circle with only its owner is a quiet place. There are four ways to bring people in, and the circle's roles decide who may use them: out of the box, everyone in the circle has the **Invite people** permission.

##### Inviting a friend

Open the circle and press its name at the top for the circle's menu, then **Invite people**. Your friends are listed; press **Invite** beside one. They get a card in their Messages saying who invited them to what, with the number of spaces and members, and two buttons: **Join** and **Not now**.

*Picture of the app: Invite people: friends in the app, a text, a link, or a QR code for someone beside you.*

This is the gentlest invitation, because it goes only to someone already your friend in Uplink, by their username, and nothing about it is public.

##### A link

The same Invite people page has **Copy invite link** and **Share link…**. The link is long and unguessable; it carries what an app needs to find and open the circle. Anyone holding it can join, so it is for people you know, sent the way you would send a house key.

When someone presses the link on a phone with Uplink, the app opens on the invite. If they don't have Uplink yet, the link takes them to a page at satellite.im/join that explains what Uplink is and where to get it. They install it, pick a username, and the app opens the circle for them. Nothing about the circle travels in the clear: the parts that matter are after the `#` in the link, which a browser never sends to any server.

##### Texting an invite

**Text an invite** puts a link in a text to anyone in your contacts. It is the same link, sent by your phone as an ordinary text, for the friend who doesn't use any messenger you share.

##### An invite word

Long links are hard to say out loud. In **Circle settings › Invites**, whoever may invite people can set an **invite word**, so the circle can be reached as satellite.im/c/bookclub. A word is 3 to 32 characters of letters, digits and hyphens.

It works like a Discord server's vanity invite, and it is just as open: anyone who knows the word can join, exactly as anyone with the link can. The relay keeps the word only as a scrambled fingerprint, beside the circle's link sealed with a key made from the word itself. So the relay can hand the sealed link to anyone who asks with the right word, but can't read a list of words or circles. The web page at /c/ does the same unsealing in the browser.

> **Tip.** Pick an invite word for a public community, and a plain link for a private one. If a word you chose starts getting passed around more than you meant, change it, and the old word stops working.

##### Joining

From the other side, joining is always one press.

- **From a friend's invite**, a card shows in Messages. Press **Join**.
- **From a link**, press it and Uplink opens on the invite. Or copy it, then use **New › Join a circle by link**, paste, and press Join.
- **From an invite word**, type the satellite.im/c/ address into a browser, or paste it into Join a circle by link.
- **Without the app yet**, the link's page gets you the app, and the app opens the circle once you have picked a username.

*Picture of the app: A friend's invite is a card in Messages: one press joins.*

When you join, your app fetches the circle's signed description, checks the owner's signature, and takes the circle's current key from the boxes the members' devices leave for newcomers. Within a moment the spaces fill in.

##### The Alpha testers circle

Uplink's own testers gather in a circle called Alpha testers. A fresh install shows a single banner across the top once it has a username, offering to **Join** it. The banner finds the circle by its invite word, and it shows only once. The same circle is where people ask for features, report bugs and hear about releases. The chapter on installing Uplink tells you more about the alpha.

#### What a newcomer sees

The first minutes in a circle set its tone. A circle can shape them in three ways, all in **Circle settings › Welcome**, for whoever has the Change the circle permission.

##### The welcome message and space

**Welcome message** is a few words every new member sees at the top of the welcome space. Write `{name}` and each newcomer sees their own name there: "Welcome, {name}! Say hello in #general, and read #rules first."

**Welcome space** answers "Where do new members land?" A newcomer's app opens the circle on that space rather than wherever the sidebar happens to start. Its chat begins with the welcome as a card addressed to the person reading it.

*Picture of the app: Circle settings › Welcome: the welcome, where newcomers land, where they are greeted, and the system space.*

Nothing is sent to make this happen. The words live in the circle's signed description, and every member's app draws the card from there. That is deliberate: a welcome that depended on an admin being online would be missing for anyone who joined at three in the morning.

##### Greeting with Wave

**Greet new members** answers "Where are new members greeted?" When someone joins, a line appears in that space for everyone already there: "Maya just joined. Say hello!", with a **Wave** button beside it. Pressing Wave sends a welcome in your own name, so the newcomer is greeted by real people rather than a bot.

Unless the circle chooses otherwise, greetings appear in the space named General. Choose another space, or **None** to turn greetings off. Wave stays on offer for three days after the join.

Like the welcome card, the line is drawn by each member's app as it hears the join, not sent by anyone. The newcomer's own app draws no greeting about themselves, and an app that joined after someone else does not show a greeting for that earlier join.

##### The system space

**System space** answers "Where are system messages written?" It is a read-only space where each member's app writes, for that member alone, the circle's comings and goings: who joined, who was kicked or banned, who was made an admin or stopped being one. When someone offers the circle a relay to host its files and messages (see the chapter on hosting a relay), that offer, its acceptance and its withdrawal are written here too.

Because it is read-only, only the owner and admins can post in it. Many circles use it for short announcements from the moderators as well.

##### Read-only spaces

Any space can be made **read-only**: only the owner and admins may write in it, and everyone else reads. The Welcome page lists the circle's read-only spaces, and each space's own settings have the switch (Chapter 12). Read-only is enforced in three places at once:

- the box to write in is not offered to anyone else;
- every member's app drops anything anyone else says there;
- the space's room on the relay is bound to the owner's key, so the relay itself refuses to keep or pass on anyone else's words.

So even a modified app can't post in an Announcements space it shouldn't.

#### The members panel

Every circle has a **Members** button. On a computer it toggles a panel at the window's far edge, beside the chat. It stays open as you move between the circle's spaces, so you can keep an eye on who is around.

The panel is grouped the way a Discord server's member list is:

| Group | Who is in it |
|---|---|
| Owner | The circle's owner |
| Admins | Those the owner made admins |
| Each role, in order | Members whose highest displayed role is that one |
| Online | Everyone on who has no displayed role |
| Offline | Everyone away, dimmed |

Each group shows its count. Each row has the person's picture with a small dot for whether they are online, away, busy or invisible, their name in the colour of their highest coloured role, and their status line. Nameplates bought in the shop are drawn behind names here, scaled to fit the line (see the chapter on the shop). A circle keeps showing what each member last wore, even after they leave a space.

Below the members, everyone can see the circle's **Circle relays**: computers or servers members have offered to give the circle disk space and traffic, listed by who hosts them, never by address.

##### Where the panel sits

On a wide window it stands beside the chat. You can drag the line between them to make the panel wider or narrower, from 200 points up to whatever still leaves the chat 360. The width is kept per device for all circles, and a double-click on the line resets it. In right-to-left languages the handle is on the mirrored side.

Where the window is narrower than about 1,000 points beyond the rail, such as on an unfolded Galaxy Z Fold, the Members button opens the panel over the page with the chat dimmed behind, as on a phone. On a phone held upright, the members come in from the right edge.

##### A member's card

Press anyone in the panel, or their name or face in a chat, for their card. It shows their picture, banner and name with any effects they wear, their status, their badges (each with a tooltip on a computer), and a **Roles** section listing their roles in their colours. Whoever may manage roles can change them right on the card. Admins and the owner see moderation actions there too: Kick, Ban, and Make admin for the owner. Chapter 13 explains each.

If you aren't friends yet, the card offers **Add as a friend**. A space remembers the usernames said in it, so this works even for someone who isn't in the space at the moment.

#### Circle settings

Press the circle's name at the top of its sidebar for its menu: Members, Invite people, New space (if your role may), Circle settings and Leave circle. Pressing and holding the circle's face in the rail, or right-clicking it, opens the same menu.

**Circle settings** shows only what you are allowed to change. The owner sees every section. Everyone else sees the sections their roles open:

| Section | What it holds | Needs |
|---|---|---|
| Overview | Name, colour, icon, picture, banner; encryption and Renew this circle's key | Change the circle (admins always see Overview, for the key) |
| Plugins | Built-in plugins for the whole circle; Claude | Change the circle |
| Welcome | Welcome message and space, greetings, system space, read-only spaces | Change the circle |
| Roles | Making, ordering and giving roles | Manage roles |
| Members | Everyone, with their roles | Manage roles |
| Spaces | Adding, arranging and changing spaces | Manage spaces |
| Invites | The invite link and the invite word | Invite people |

Someone with none of these sees a short note saying so, and Leave circle, which is always there. It is a small thing, but it means a new member opening Circle settings sees a calm page rather than a wall of switches that would refuse them anyway.

##### Plugins for the whole circle

In **Circle settings › Plugins**, the circle can turn on built-in plugins for everyone in it: Record call, Live captions, Watch together, Soundboard, Spotify, Notion, Claude and others. A plugin on for the circle is offered in its spaces and calls to every member, without each of them adding it. Part Five describes each plugin; Chapter 16 is about Claude.

#### Marking things read

A busy circle piles up unread marks fast. Its menu, and the press-and-hold menu of its face in the rail, have **Mark as read**, which clears the whole circle at once, threads included. A single space's menu has **Mark as read** for just that space.

What you read is read on every device of yours. Each space carries a mark that only moves forward, sent to your other devices as it moves, so reading General on the computer clears it on the phone too.

#### Leaving, and deleting

In Circle settings, **Leave circle** takes you out. Your app forgets the circle's spaces and keys, and the others see you go in the system space. You can come back with a new invite, if someone sends you one and you haven't been banned.

The owner has one more button: **Delete circle**, which takes the circle away for everyone. Members' apps remove it, and the relay lets go of its rooms. This can't be undone, so the app asks first.

> **Note.** An owner can't leave a circle without handing it on or deleting it. A circle always has exactly one owner. If the owner starts over with new keys (the chapter on starting over), their circles are handed to their new keys along with them.

#### A circle's life, in short

Here is the whole arc in a few lines. Maya makes a circle called Book Club with a General chat and a Lounge voice space, ticks three friends, and sets an invite word, `bookclub`. She writes a welcome, "Welcome, {name}! Introduce yourself in General", and leaves greetings in General as they are. Alex joins from the word on his laptop and lands in General with the welcome card at the top. Everyone else sees "Alex just joined. Say hello!" and two of them press Wave. On Sunday, four of them sit in the Lounge, their faces listed under it in everyone's sidebar. Later Maya makes Alex an admin, and the system space records it.

*Picture of the app: A greeting line in General, and the welcome a Wave sends in your own name.*

None of that needed a server that can read the club's messages. That is the trade a circle makes, and the next three chapters show what you can build on top of it.

### 12. Spaces

A circle is the group; spaces are its rooms. Each space has a chat, and what else it does depends on its kind. The book club from the last chapter might have a General chat for everything, an Announcements space only the organisers write in, a Lounge to talk in on Sundays, and a Files space with the reading list and the club's photos. This chapter goes through the kinds of space, how a circle arranges them, and everything a space's chat can do: threads, pins, polls, mentions, slow mode and the rest. Two kinds, open spaces and SMS spaces, are different enough to get Chapter 14, and Files spaces have Chapter 15.

#### The five kinds

| Kind | What it is | More |
|---|---|---|
| Chat and voice | A chat, and a call anyone can drop in and out of, like a Discord voice channel | Part Four |
| Texting | A chat on its own | This chapter |
| Files | Folders of files, sealed end to end, with a chat beside them | Chapter 15 |
| SMS space | A chat that people without the app are in by text, through one member's phone | Chapter 14 |
| Open space | A call you walk around in, hearing who is near you, with groups on the floor | Chapter 14 |

Every kind has a chat. A voice space's chat sits beside its call, so people who can't talk out loud can still follow along and paste links. A Files space's chat is where people say "I put the minutes in the March folder".

##### Adding a space

If your role may manage spaces, the circle's menu (press its name) has **New space**. Choose a kind, give it a name, and optionally a grouping to put it under. Right-clicking an empty part of the sidebar on a computer offers **New space** and **New grouping** too, and so does a grouping's own menu, which makes the new space inside that grouping.

*Picture of the app: The five kinds of space, as New space offers them.*

##### Joining a voice space

On a computer, clicking a voice space joins its call straight away, which is what you want nine times out of ten. To read its chat without joining, use **Open** from the space's menu. On a phone, opening a voice space shows its chat with a **Join voice** button, since joining a call by accident on a phone is more awkward. Part Four covers everything about the call itself.

#### Groupings and arranging

A circle with more than a handful of spaces needs order. Spaces sit under **groupings**, the labelled sections of the sidebar. (Older versions called them headings; the name changed everywhere, in every language.) A grouping can be empty, which is handy when you're setting up a structure before filling it.

Whoever may manage spaces can arrange them by dragging with the mouse:

- drop a space onto a grouping's name and it goes in at the top of that grouping;
- drop it onto another space and it goes just before or after it, whichever half you dropped on;
- drop it at the very top of the list and it goes first, outside any grouping.

A line shows where it will land before you let go. Groupings themselves drag the same way.

Right-click or press and hold a grouping's name for **New space in it**, **New grouping**, **Rename grouping** and **Remove grouping**. Removing a grouping doesn't remove its spaces: they simply move up, ungrouped.

Dragging is a mouse thing. On a phone, the same arranging is in **Circle settings › Spaces**, where each space can be renamed, moved, changed or deleted from a list.

> **Note.** The arrangement is part of the circle's signed description, so it is the same for every member. Someone who can't manage spaces sees it but can't change it.

#### A space's own settings

Press and hold a space, or right-click it, for its menu: Mark as read, Snooze and, for those who may manage spaces, **Space settings**. Settings has sections:

- **The space itself**: its name, kind, and grouping.
- **Call** (voice and open spaces): **Admins only**, which shuts the call to everyone but the owner and admins. Chapter 13 explains how it is enforced.
- **Chat**: slow mode and read-only, described below.
- **Permissions**: how this space changes the circle's roles for itself, on a page of its own. Chapter 13 covers this too.

*Picture of the app: A space's own settings: its name and grouping, slow mode, read-only, and its permissions.*

#### The chat

Every space's chat takes words, pictures, files, GIFs, stickers and voice messages, with the same composer you use with friends. That is a rule of the app: there is one composer everywhere, so formatting, emoji suggestions, scheduling, pasting a picture and recording a voice message work the same in a space as in a direct message. Part Two goes through the composer in detail. What follows is what's particular to spaces.

##### Reading a message

Each message shows the sender's picture (with any border they wear, shown when you hover on a computer), their name in their role's colour, any nameplate behind it, and the time. A message from before today shows its date too, "Dec 2 · 3:59 AM", and the year when it isn't this year.

Reactions in a space are **pills** under the message: an emoji and a count. Press a pill to add your own reaction of that kind, or take it back. The **+** at the end of the row opens the reaction picker. On a computer, rest the pointer on a pill for half a second and a small card lists who gave it, with yours first as "You".

While someone is writing, a line above the composer says so: "Maya is typing…". It is never stored. In a space it rides along with the room's passing signals, and it's forgotten six seconds after the last one.

##### Acting on a message

On a computer, rest the mouse on a message for half a second and a small bar appears at its corner: three quick reactions, **Reply**, **Reply in thread**, a pencil to **Edit** (on your own messages), and **…** for everything else. A mouse that merely passes over doesn't bring it up, and a finger never does. On a phone, press and hold a message for the same choices in a sheet; on a computer, right-clicking opens a small menu at the pointer.

The full menu has react, reply, reply in thread, copy, edit, delete (your own), pin (for admins), report, and snooze, which brings a message back to you later as a reminder.

##### Editing

Your own messages can be edited after sending. Use the pencil on the hover bar, Edit in the menu, or the quickest way: press the **Up arrow** in an empty composer, and your newest message in this space comes up for editing, even if someone else has written since. In a thread, Up edits your last reply in that thread. If there's already text in the box, Up moves through it as usual. An edited message is marked as edited for everyone.

#### Threads

A busy chat can lose a side conversation under everything else. A **thread** lets people talk about one message without filling the chat.

Choose **Reply in thread** on a message. On a computer the thread opens beside the chat, in the aside at the window's end where the members panel lives. On a phone it opens as a page of its own. Either way you see the message at the top, the replies under it, and a box at the bottom: the space's full composer, so files, stickers and voice messages go into a thread as easily as into the chat. A thread opens at its newest reply and follows new ones as they come in. A short thread just shows from its top.

Under the original message in the chat, a **thread card** appears: an accent bar down its side, the thread mark, the number of replies and the time of the last one, then the face and name of whoever replied last with the start of what they said. Press it to open the thread.

*Picture of the app: A thread's card under its message: how many replies, and who wrote last.*

Threads also appear in the circle's sidebar, hanging under their space on a thin line, named by the start of their first message with their reply count, newest first. That makes a lively thread easy to find again a day later.

Replies stay out of the main chat, and the space's preview line in the sidebar shows its newest chat message, never a thread reply. Mark as read, and simply opening the space, cover thread replies too, so a thread doesn't leave an unread mark behind it.

> **Note.** Threads from other networks are kept as threads too. When Slack, Google Chat or Matrix chats come into your inbox (Part Two), their threads sit under an "N replies" line, and Reply in thread sends your answer into that network's own thread.

#### Pinning a message

The owner or an admin can pin one message in a space: **Pin to top** in its menu. A bar appears over the chat with the author's name and the first line. Anyone can press it to jump to the message, and the person who pinned it (or any admin) can press its cross to unpin it. A new pin replaces the old one, so there is only ever one.

The pin is signed by whoever pinned it, kept on each member's device, and handed to newcomers when they join, so the rules or this week's meeting link are the first thing a new member sees.

#### Polls

In a space's chat, press **+**, then **Poll**. Write a question and between two and ten answers, and choose whether people may pick one answer or several.

*Picture of the app: A poll starts from the composer's plus.*

The poll becomes a card showing each answer's share of the votes. Press an answer to vote; press it again to take your vote back. Anyone arriving late sees the votes so far, so a poll works as a running tally as much as a one-off question.

*Picture of the app: A poll's card: press an answer to vote, press it again to take your vote back.*

#### Mentions

Type **@** at the start of a word and a list of the space's members comes up; pick someone. They get a notification even if the space is otherwise quiet for them, the message stands out in their chat, and the unread mark beside the space shows **@** rather than a plain number when something unread mentions them.

You can turn mention notifications off in **Settings › Notifications** if you'd rather check in your own time. In a circle with Claude on, @Claude is in the list too (Chapter 16).

#### Slow mode

A space with a lot of people can get noisy. **Slow mode** lets each person write only once in a set time, as a Discord channel's slow mode does. Set it in the space's settings, under Chat. The choices are:

| Off | 5 s | 10 s | 15 s | 30 s | 1 min | 2 min | 5 min | 10 min | 15 min | 30 min | 1 hour |
|---|---|---|---|---|---|---|---|---|---|---|---|

After you send, the composer shows a countdown, "0:12", until you may send again. People who manage spaces aren't held by it, so moderators can still step in. Slow mode is part of the circle's signed list, so every member's app keeps to it.

#### Read-only spaces

Switch **Read-only** on in a space's settings and only the owner and admins can write there; everyone else reads. It is the natural setting for Announcements, Rules, or a space where a bot posts updates. The circle's system space is always read-only. As described in the last chapter, this is enforced on every member's device and by the relay itself, not just by hiding the box.

#### A month of history

When you open a space, you see what was said while you were away. How far back?

- **The relay keeps a space's recent history** for 30 days, up to 5,000 messages or 32 MB, whichever comes first. It can't read any of it: these are the same sealed pieces it passed on at the time.
- **A device coming back** asks only for what it lacks since it was last there, so catching up is quick even in a busy space.
- **Your device keeps its own copy** of each space's history in a file of its own: up to 5,000 messages, and nothing older than 30 days beyond the newest 300. In a browser, which has less room, it keeps the newest 300.

Anything you write while disconnected is queued and sent as soon as the space is reachable again, and gaps in what you have are filled in as you catch up.

> **Tip.** A month is a long time for a chat, and a short one for a record. If something in a space must be kept, pin it, save it as a file in a Files space, or export the conversation (Part Two).

#### Unread, read and snoozed

A space with something unread has a dot or a count beside it in the sidebar, and the circle's face in the rail shows it too. **Mark as read** in the space's menu clears it; the circle's own menu clears all its spaces at once. What you read on one device is read on all of yours.

**Snooze** in a space's menu quiets it for a while: no notifications, and it stops pulling your attention, until the time you chose. You can also snooze a single message, which comes back with a notification, pinned at the top of its chat, when its time is up.

#### Spaces of your own

A space doesn't have to belong to a circle. **New › New space** makes one you can share with friends directly, without setting up a circle around it: a quick voice room for tonight's game, or a shared files folder for a trip. Every group of friends comes with its own space too.

Spaces of your own show in Messages like conversations, with their newest message. Swipe one left to archive it, as you would a conversation. They have no roles: whoever is in them can talk.

#### Putting it together

Here is a small circle's sidebar after a few weeks:

- **Info** (grouping): Announcements (read-only, with a pinned "Meeting link and rules"), Welcome (the welcome space).
- **Talk** (grouping): General (greetings land here; slow mode 5 seconds during busy evenings), Spoilers, and a thread under General called "Chapter 9 theories, 14 replies".
- **Voice** (grouping): Lounge, with three faces under it right now; Organisers (Admins only, with a lock).
- **Shared** (grouping): Club files.

Every one of those choices was a couple of presses by someone allowed to make them. Who that someone is, and how a circle decides, is the next chapter.

### 13. Roles, permissions and moderation

Every group needs some answer to "who decides?" In a group chat the answer is usually nobody, and that works until someone has to be removed, or the announcements fill up with chatter. A circle gives a fuller answer, modelled on the one Discord servers use: an owner, admins, roles you make and put in order, a short list of permissions, and the power for each space to change the rules for itself. This chapter explains all of it, then the tools for when things go wrong: kicking, banning, reporting. It ends with what happens to the circle's keys when someone leaves, which is where Uplink differs most from a server that can read everything.

#### The four layers

| Who | What they can do |
|---|---|
| **Owner** | Everything: give any role, make and unmake admins, and delete the circle. The person who made it, and only ever one. |
| **Admins** | Everything except deleting the circle or making admins. Made by the owner. |
| **Roles** | Whatever each role allows. Roles are in an order; a higher role outranks a lower one. |
| **@everyone** | What everyone in the circle may do, whatever else they have. Always at the bottom. |

Roles are found in **Circle settings › Roles**.

*Picture of the app: Circle settings › Roles: the owner, the circle's roles in order, and @everyone at the foot.*

##### Why the order matters

The order of roles does two jobs. First, it decides whose colour a name is drawn in: a person's name takes the colour of their highest role that has one. Second, and more important, it limits who can manage whom. **Nobody can manage a role at or above their own highest.** A Moderator can give someone the Member role but can't make anyone a Moderator, or touch the Lead Moderator above them. That one rule is what stops a junior moderator from quietly promoting themselves.

##### Why some roles make admins

A circle's description is a signed list: when someone renames a space, their device signs the new list, and every member's app checks that signature against the owner's grant before believing it. So a role that lets people change the circle's description has to let them sign it. In practice this means that a role with **Change the circle**, **Manage spaces** or **Manage roles** also makes its holders admins the owner has granted. Older versions of the app check a description exactly that way, which is why it was kept so.

#### The eight permissions

| Permission | Lets people | On for @everyone at first? |
|---|---|---|
| Change the circle | Change its name, picture, colour, icon and banner, its welcome, and turn plugins on for everyone | No |
| Manage spaces | Add, rename, change, arrange and delete spaces; set slow mode and read-only | No |
| Manage roles | Make and change roles, and give them to people | No |
| Invite people | Bring people in, and see the invite link and invite word | Yes |
| Write | Send messages in chat spaces | Yes |
| Talk | Join voice spaces and talk | Yes |
| Share files | Add files in Files spaces | Yes |
| Ask Claude | Mention @Claude for an answer, where the circle has Claude on | Yes |

The first three are the powerful ones, and nobody but the owner has them until the owner says so. The other five are on for everyone, so a new circle works straight away: everyone can invite, write, talk, share files and ask Claude. You then take away what you want to restrict, rather than having to remember to grant everything.

**Ask Claude** is the newest of the eight. A version of the app from before it simply keeps the letter it doesn't know and passes it on unchanged, so mixing versions in one circle doesn't break anything.

#### Making a role

1. In **Circle settings › Roles**, press **New role**. It is made at the bottom of the list, just above @everyone.
2. Under **Display**, rename it and pick a colour. You can leave a role colourless, for a role that grants permissions without changing how names look.
3. Under **Permissions**, switch on what the role lets people do. The switches are grouped the way Discord's role page groups them: the circle, members, chat, voice.
4. Under **Members**, tick who has it. Or, from anywhere, press someone in the members panel: their card has their roles, and whoever may manage roles can change them there.

To change a role's place in the order, drag it by its handle, or use **Move up** and **Move down** in its menu.

*Picture of the app: A role's permissions, each a switch.*

> **Tip.** Keep the role list short. Most circles need at most three roles: something like Moderator (a colour and Manage spaces), Regular (a colour, nothing extra) and perhaps Guest (no Write in certain spaces). Permissions that only matter in one place are better handled with that space's own permissions, below.

#### A space's own permissions

Each space can change the rules for itself. Open the space's settings, then **Permissions**. For each role, and for @everyone, each permission has three settings:

- **Deny**: not here, whatever the circle's roles say;
- **As the circle says**: leave it to the circle's roles, which is the default;
- **Allow**: yes here, even if the circle's roles say no.

The classic example is an Announcements space where only moderators can write: **Deny** Write for @everyone, **Allow** it for Moderators. Everyone can still read and react. Or a voice space for a weekly talk where only speakers may Talk: Deny Talk for @everyone, Allow it for Speakers.

*Picture of the app: An Announcements space where only Moderators write: Deny for @everyone, Allow for Moderators.*

Uplink works a space out the way Discord works a channel out. It starts from what the person may do in the circle as a whole, then applies the space's setting for @everyone, then the space's settings for the person's roles together, where one role's Allow outweighs another role's Deny, and either outweighs @everyone's. The owner and admins (including anyone whose role makes them one) are never held back by a space's permissions: they could take the setting away themselves anyway.

#### Admins-only voice spaces

Sometimes a call should be closed, full stop: the moderators' meeting, say. In a voice space's settings, under **Call**, switch on **Admins only**. Everyone still sees the space in the sidebar, with a lock beside its name, but the call is shut to all but the owner and admins (and anyone whose role makes them an admin), whatever any role or space permission says.

This isn't just the app hiding a button. The call's room on the relay is bound to the owner's key and joined with the owner's signed list of admins. The relay refuses anyone else, and if an admin is demoted while in the call, they're put out of it. (On a relay too old to know this, the call is joined as an ordinary one, so keep to Uplink's own relays or an up-to-date one of your own if it matters.)

#### Moderation

##### Kick

The owner or an admin can kick someone: press them in the members panel or on their card, then **Kick or ban**, then **Kick**. The app asks first: "Kick Alex from Book Club? They leave now, and can come back if someone invites them again." Their app leaves the circle at once, and nobody in it hears them again. If they are invited later, they can come back.

*Picture of the app: A member's moderation choices, for the owner and admins.*

##### Ban

**Ban** goes further: "They're removed now and can't come back." Invites no longer let them in, from a link, an invite word or a friend. The members list has a **Banned** section, where an admin can **Unban** someone.

Both kick and ban are recorded in the system space, so everyone can see that a moderator acted and on whom.

##### Reporting

Not everything is a circle's own business. If someone is abusive, threatening or posting something illegal, report them to Uplink: press and hold the message (or right-click it) and choose **Report**, or use **Report** on the person's card. Pick a reason and add a note if you like. For a message, the report carries that message and a little of the conversation around it, sealed so only Uplink's reviewers can read it. Nobody else in the circle sees that you reported.

Reporting a person also offers to block them. Your reports are listed in **Settings › Privacy › Reports you've made**, on that device. Uplink's terms say reports are acted on within 24 hours. The circle's own moderators can act faster, which is exactly why the circle has them.

##### Blocking

Blocking is personal: it hides someone from you everywhere, without affecting anyone else in the circle. It's in **Settings › Privacy › Blocked** and on any person's card. Part Seven covers it with the rest of privacy.

#### The circle's key, and when it changes

Here is where a sealed circle is different from a server-run one. On a server that reads everything, removing someone is simple: the server stops sending them messages. In a circle, the relay can't read anything, so it can't decide who may read what. The members' own devices have to make sure a removed person can't keep reading.

##### Seeds and keys

Every circle and every space has a secret seed, which every member's app holds; it's part of what an invite gives you. In the early days, a circle's messages were sealed with keys made from those seeds alone. That had a weakness: someone who was banned still had the seeds, and a modified app could have gone on reading everything said after, silently.

##### A new key when someone is removed

So now, **when the owner or an admin kicks or bans someone, their device makes the circle a new random key.** It signs a short header naming the key's number (its epoch: 1, 2, 3 and so on) and hands the key to each remaining member's device, sealed for that device alone. Every device keeps a key pair of its own for this, its circle inbox. The person who was removed gets no box.

From then on, everything said in the circle (its description, its joins, every space's chat, call setup, Files entries) is sealed under a key made from both the new epoch's key and the seed. The seed alone opens nothing new, and an older epoch's key opens nothing newer. Anything still arriving sealed the old way is dropped once the newer key is known, after a moment's grace.

The removed person may have kept what was said before they left; nothing can take back what a device already saw. But nothing said afterwards can be read by them, even with an old or altered app.

> **Note.** A device running a version of Uplink from before 26 November 2026 doesn't understand circle keys. Such a device is locked out of a circle at its first removal, until it updates.

##### A new key every week

Removals aren't the only risk. If someone copied a device's secrets once, a key that never changes would let them read forever. So circles also renew their key **every week**. The device of an owner or admin, online with the circle open, makes a new key once the newest one is 7 days old and something has been said under it. Larger circles renew less often, because each renewal means a sealed box for every member device:

| Member devices in the circle | Renewed every |
|---|---|
| Up to 1,000 | 7 days |
| Up to 10,000 | 14 days |
| More | 30 days |

Each device also renews its own circle inbox every 7 days, keeping old ones 38 days so late messages still open. Together, these mean a copy of a member's device can read a circle for about two weeks at most before it falls behind.

##### Renew it now

Owners and admins can also renew the key on demand: **Circle settings › Overview › Encryption › Renew this circle's key**. The app says "Making a new key…" and then confirms. Old messages stay readable for everyone still in; only what's said next uses the new key. Use it if you suspect a member's device has been compromised, or simply after a tense week.

*Picture of the app: Owners and admins can give the circle a new key at any time.*

##### Post-quantum boxes

When a circle's new key is handed out, each box is sealed with both ML-KEM-768 and P-256, the same hybrid that protects direct messages (Part Seven explains why). That covers the circle's room, its chats, its call setup and its Files. Devices on older builds or set to Standard encryption get P-256 boxes, and circles above 2,000 member devices use P-256 for everyone, to keep the boxes small.

##### Files under the key

A Files space's entries (each file's own key and thumbnail) are sealed under the circle's newest key as well. So someone removed can't open files added after they left. A device on a build before 0.13.23 stops seeing new files once the circle has a key, and the list may briefly show "Waiting for keys…" while a device catches up.

#### Moderation in practice

A few habits make a circle easy to run.

- **Give moderators Manage spaces, not Change the circle**, unless they need to edit the welcome or plugins. Manage spaces covers slow mode, read-only and arranging, which is most day-to-day moderation.
- **Use space permissions for one-off rules.** "Only Speakers talk in Stage" belongs on the Stage space, not on a new role.
- **Prefer kick to ban for a first offence.** A kick is a firm message that leaves the door open; a ban closes it.
- **Let the system space be your log.** Joins, kicks, bans and admin changes all land there, and so do circle relay offers. Read it now and then.
- **Renew the key after removing someone you're worried about.** It renews by itself on the removal, but an extra renewal costs nothing.

The next chapter turns to two unusual kinds of space: one you walk around in, and one that reaches people without the app.

### 14. Open spaces and SMS spaces

Most spaces are variations on a theme: a chat, perhaps with a call or a folder beside it. Two kinds break the pattern, and they break it in opposite directions. An **open space** takes the call and spreads it out over a floor, so a room full of people can hold several conversations at once, the way a party does. An **SMS space** takes the chat and reaches out past the app entirely, to people who will only ever see it as text messages. This chapter covers both.

#### Open spaces

Think about what happens on an ordinary group call once there are more than six or seven people in it. One person talks at a time, everyone else waits, and the quiet ones never get a word in. In a real room the same crowd would split into knots of three and four, drifting between them. An open space gives a call that shape.

Everyone in an open space stands somewhere on a single floor, seen from above. You hear people louder or quieter by how near they stand to you. Walk over to the group by the window and their conversation comes up; walk away and it fades to a murmur. Nobody joins or leaves anything to do this; it's only a matter of where you stand.

##### Making one and joining

Make a space as you make any other (**New space** in a circle's menu, or **New › New space** for one of your own) and choose **Open space** as its kind. Open it and press **Join voice**. The floor comes up straight away, saying "Connecting…" until the call is in, and you appear on it near the middle.

*Picture of the app: Just in: you near the middle, two others further off and drawn fainter.*

##### Walking

| On | How you move |
|---|---|
| A computer | Press the floor once to give it the keyboard, then walk with W A S D or the arrow keys. Two keys at once walk on a slant. Or press where you want to go. |
| A phone | Press where you want to go, or drag your finger and follow it. |

You stay in the middle of the view and the floor moves under you. The floor is a room with see-through walls in your accent colour. When the view reaches a wall it stops scrolling, so you never look past the room, and you keep walking towards the edge of the screen until you reach the wall itself.

At the foot of the floor is the chat's **Say something** box. While it has the keyboard, your keys type words rather than steps: press the floor again to walk.

##### Who you hear

How much you hear of each person depends on how far apart you stand, measured in picture-widths:

- **Close by, at full volume.** Within about three pictures of you, a person is as loud as in any call.
- **Further off, quieter.** Past that, they fade, quickly at first, as voices do across a room.
- **Past the ring, not at all.** A faint ring round you marks the edge of your hearing, about thirteen pictures out. Nobody beyond it is heard. On a large screen you see the ring as a circle round you; on a phone it mostly lies just past the edges of the view.

Someone you hear less of is drawn fainter, so you can still find them and walk over. The green ripple round a picture is that person talking, as in any call, and how faint it looks is how much of it reaches you. Nobody is cut off or removed from the call: it is only how loudly they are played to you.

*Picture of the app: Close by you hear someone whole; further off, faint; past your ring, not at all.*

Your own volume for each person still applies on top. Press and hold someone (right-click on a computer) for their volume slider, as in any call. If Jamie is always too loud, turn Jamie down, and distance still works beneath that.

> **Note.** Someone on an older version of the app, or a guest who joined from a browser link without an account, sends nothing about where they stand. They appear in the middle of the floor and are heard from there.

##### Groups

Distance alone gets you a room. **Groups** give it furniture. A group is a named circle on the floor: one for the people playing a game, one for a film, one for a quiet chat. Inside a group you hear everyone in it at full volume, wherever in the group they stand. Someone outside comes through the group's edge at under a third of what distance alone would give, so from outside, a group is a murmur until you step in. It's the difference between standing near a table and sitting at it.

To make one, stand where you want it and press **New group**. Choose **Game**, **Casual chat** or **Movie night**, or **Name it yourself**. The group's circle is drawn round where you stand, in a colour of its own.

*Picture of the app: Inside Game you hear Maya whole; Movie night across the room is only a murmur.*

Walk into the circle to join, and out to leave. Its name shows how many are in it. The circle grows as more people step in, so there's room for everyone, and shrinks as they go. If two circles overlap, you're in the one whose middle is nearer.

Press a group's name for **Walk there**, **Rename**, **Move it here** and **Remove**. Anyone in the space can do these, and a change is the same for everyone.

Groups stay with the space. They're there the next time anyone who has seen them comes back, even to an empty room, so a regular Friday group can keep its corner. A space holds up to 24 groups, and a group's name is up to 32 characters.

##### Chat on the floor

What people write in the space's chat comes up over the floor as speech bubbles, for about ten seconds each, fading out at the end.

- Someone standing in a group has their words stacked over that group's circle.
- Anyone else's words stack at the side of the view, above the box.
- Each stack shows its newest four.

Like voices, bubbles are fainter the further you are from whoever wrote them, or from the edge of their group. Your own are always clear. A sticker, a voice message or a file shows as a few words saying so.

Write from the **Say something** box and press Enter. Only what is written while you are on the floor comes up there. The full chat is still the space's ordinary chat: on a phone it's the call's other tab (the speech bubble above the floor); on a computer it's on the space's page again once you leave the call.

##### Phones and computers

On a phone, the floor fills the space's page under two tabs (the call, and the chat), with the call's controls over its foot. On a computer, or a phone opened out wide, joining leaves the circle's list beside the floor as it was: the floor is the space's own page, with the call's controls along its foot. Everything else about calls in Part Four applies here too: muting, deafening, screen sharing, the call's plugins.

##### On older versions

An older version of the app shows an open space on its own as an ordinary call, where everyone is heard at full volume, and an open space in a circle as a plain chat. Its people stand in the middle of everyone else's floor.

##### What it's good for

- **A community's weekly hangout**, where forty people turn up and split into five conversations without anyone organising it.
- **A party**, with a Movie night group watching something together (Watch together works here too) and the rest chatting near the edges.
- **Office hours**, with a host in a group and people walking up one or two at a time.
- **Game nights**, one group per game, with people wandering between tables.

> **Tip.** If an open space feels too quiet, it's usually because people are standing too far apart. Make a group in the middle and ask everyone to step in.

Today, everyone on the floor is drawn as their profile picture, with the ripple round it while they talk. A character of your own to walk around as, dressed in what you wear from the shop, is planned.

#### SMS spaces

Every group has someone who won't install another app. Maybe it's a parent, a neighbour, or the friend with an old phone. An **SMS space** lets them be part of a circle's chat anyway, through ordinary text messages.

##### How it works

One member's Android phone does the texting; it's called the space's **texter**.

- Every message written in the space is texted from the texter's phone to each person in it, as `Name: words`. A picture or file is described in words, like `(a file: menu.pdf)`.
- What they text back comes into the space marked with a phone sign, so everyone in the app sees it as part of the conversation.
- Each person is texted individually, so nobody's number goes to anybody else. The texter's phone is the only one that knows the numbers.
- The texts are sent from the texter's own number and count on their phone plan.

So the family circle's "Dinner plans" space might look like this. In the app: "Mum (by text): Dinner at 6?" and Alex replies "Yes, I'll bring dessert". On Mum's phone, a text from the texter's number: "Alex: Yes, I'll bring dessert".

*Picture of the app: An SMS space in the app: Mum's texts arrive marked as coming by text.*

##### Making one

1. In the circle, choose **New space** and pick **SMS space**. Your phone becomes its texter.
2. Your phone must be an Android phone with Uplink as its texting app, and Uplink must be running for texts to go out and come in. (Part Two explains making Uplink your texting app, and keeping Google Messages beside it if you like.)
3. Open the space and press **People by text** in its header. Under **Add someone by text**, enter a name and a number, then **Add and text them**. They get a text explaining what this is and how to leave.

*Picture of the app: Adding someone to an SMS space by their number.*

##### Members with a verified number

Members of the circle who have verified their phone number in their profile don't need adding. When their app comes into the space, it gives the texter's phone their number, sealed so only that phone can read it, and from then on they are texted too. They aren't texted their own messages. **People by text** marks them as a member, by their linked number.

Why would someone with the app want texts? Because they may not have the app open, or may be on a phone where it's not installed. A member who'd rather not get texts can leave the space's text list by texting STOP, like anyone else.

##### Leaving

- Anyone in it by text can text **STOP** to leave. They're told, and they stay out.
- The texter can take someone out: in **People by text**, press them, then **Take out of the space**. They stay out until added again by hand.

##### What to keep in mind

- **The texter's phone is the bridge.** If it's off, out of signal, or Uplink isn't running, texts wait. Choose as texter someone whose phone is usually on.
- **Texts aren't sealed.** Everything else in a circle is end-to-end encrypted, but an ordinary text message travels through phone carriers in the clear. Messages in an SMS space are read by the carriers involved, like any text. Don't use one for anything you wouldn't put in a text.
- **It costs what texts cost.** On most plans texts are free; on some, every message to every person counts.
- **It's for words.** Pictures, voice messages and files become short descriptions. People by text can't see reactions, threads or polls.

An SMS space is a small, practical bridge: the one space in a circle that bends Uplink's rules to reach people where they already are. The next chapter returns to something sealed end to end from start to finish, a circle's files.

### 15. Files

Most messengers treat a file as something attached to a message: it scrolls away with the chat, and a week later nobody can find the spreadsheet. Uplink gives files a home of their own. A **Files space** is a circle's shared folder; **My files** is a drive of your own that follows you to every device. Both are sealed end to end, both play videos without downloading them first, and on a computer both can keep a real folder on your disk in step. This chapter covers them, and the newest piece: sharing a file or folder as a link that anyone can open in a browser, with a watermark and a list of who looked.

#### Why files are sealed

Before any of the how, the one idea that shapes all of it. **Every file is sealed on your device before it leaves.** It's cut into pieces, each piece is locked with a key that only the space's members (or, for My files, only you) hold, and only then do the pieces go up to the relay. The relay keeps locked pieces it can't open, and hands them back to whoever asks. It doesn't know what the file is, only how big it is.

That has consequences you'll notice. Uploading a large file takes a moment of work on your device before the upload itself starts, because your device is doing the sealing. A thumbnail you see in the list was made on the uploader's device and sealed like everything else. And because nothing on the relay is readable, a lost key can't be recovered by anyone; the keys come from the circle (for a Files space) or from your recovery words (for My files), which is why those matter so much.

#### Files spaces

A Files space is one of the five kinds of space (Chapter 12). Make one with **New space** and choose **Files**. Like every space it has a chat, beside the files, for saying what you put where.

*Picture of the app: A Files space: folders and files, as a list or a grid, with Upload at the foot.*

##### Adding files

Open the space and press **Upload**, or on a computer drag files straight onto it. Big files go up in pieces, and an upload carries on after the app is closed and opened again: close the laptop on a 10 GB video and it resumes where it stopped.

Occasionally an upload stops part way and can't carry on, for example a file sent from a space's chat, or one started before the app was reinstalled. It shows at the top of the space as **Unfinished upload**, with how much of it arrived. It keeps its room in the space until it's removed, or for a day after its last piece arrived. Whoever started it, or the space's owner, can remove it to free the room, then add the file again.

##### Folders, moving and renaming

Make a folder with **New folder**; folders can sit inside folders. Press and hold a file or folder (right-click on a computer) for its menu.

*Picture of the app: A file's menu: move, rename, share, share as a link, play it for a call, or delete it.*

Who may do what follows the circle's roles (Chapter 13). People with **Share files**, which is everyone by default, can add files. Anyone can rename or delete their own. Moderators (those who manage spaces) can rename or delete anyone's.

##### Who can open them

A Files space's entries (the list of files, each file's own key and its thumbnail) are sealed under the circle's newest key. When someone is removed from the circle, the circle gets a new key, and files added after that are sealed under it. So the person removed can't open new files, even if they kept the space's address. Files that were there before they left, they may have downloaded already; nothing can undo that.

A member's device that hasn't yet received the newest key shows **Waiting for keys…** for a moment. A device on a build from before 0.13.23 stops seeing new files once the circle has a key at all, until it updates.

#### Videos

MP4 and MKV videos play in the app and start straight away, streaming as they play. There's no need to wait for a two-hour film to download before watching the first minute: the player fetches and opens the pieces it needs, in order, as it goes. Seeking jumps the fetching ahead.

Where a file has more than one soundtrack or subtitles, the player lets you choose. A video at full screen fills the screen with just the video; **Esc** leaves it. HEIC photos show as pictures on Android, iPhone and Mac, and Ogg and Opus sound files get the audio player.

In a call with **Watch together** on, any video or sound file in a Files space can be played for everyone in the call at once, in step: choose **Watch together in the call** from its menu. Part Four describes Watch together.

#### Downloads

When you open or save a file, it comes down several pieces at a time: 4 MB ranges, two to four at once depending on how many processor cores your device has. A piece that fails is tried again, and a download that is interrupted resumes. In practice this means a big file comes down as fast as your connection allows.

#### Sharing in from other apps

On a phone, share a file from another app to Uplink (from Photos, a file manager, a mail attachment) and pick a Files space to put it in. You need a Files space first; if you have none, Uplink says so.

#### Room, and where it comes from

Each space shows how much room it has left at the foot of its page. A single file can be large: up to 2 GB on Uplink's own relays, where a Files space holds 5 GB. On a relay of your own with standard settings a file can be 50 GB, and so can a space. Recordings from **Record call** can be saved straight into a Files space.

A circle can have more. When a member hosts a **circle relay** for it (their own computer or server, offering disk space and traffic to the circles they choose), that relay's room is added to the circle's Files spaces, and it keeps their files. A relay a member hosts at home gives a circle's files everything left on its drive after 100 GB for message history and 50 GB for held messages. The chapter on hosting a relay covers how; for this chapter, the point is that a circle's storage can grow with what its members give it, rather than with what a company charges.

#### My files

**My files** is a drive of your own, in no circle and no space. It's the row under the search at the top of your conversations, once you're signed in to an Uplink account.

It works like a Files space (upload, folders, videos, share as a link) with nobody else in it: no chat, no invites, no roles.

*Picture of the app: My files, on a computer: your own drive, with Sync a folder at the top.*

##### The same on every device

Every device signed in to your account shows the same files. The drive's keys are made from your account's recovery words, on each device separately, so nothing secret has to pass between your devices for them to agree. This is the same trick that makes your account itself work on several devices (Part One explains recovery words).

One consequence: a computer linked to your phone (paired to show your phone's texts) isn't given your words, so My files opens there only once you sign in to your account on that computer itself.

##### Sending a file to a chat

Press and hold a file in My files and choose **Send to a chat**. Pick a friend or a space, and the file is sent into that chat as any file is, sealed for whoever is in it. In a browser, save the file and add it to the chat from there.

##### How long it keeps

My files holds as much as one Files space does, shown at the foot of the page. The relay lets go of a drive that no device of yours has opened the app on for ninety days, so if you stop using Uplink altogether, your drive doesn't sit on a server indefinitely.

#### Keeping a folder in step

On a computer (Mac, Windows or Linux), **Sync a folder** at the top of My files, or of a Files space, keeps a folder on your disk in step with the drive. It's the feature that makes Uplink feel like a shared drive rather than a chat: put a file in the folder on your desktop, and a moment later it's in the circle's Files space on everyone's phones.

##### What goes where

- A file that is new or changed in the folder goes up.
- A file that is new or changed in the drive comes down into the folder, within a moment of being added. You don't need the space open.
- A changed file replaces the older version on the other side.
- What comes down is written under a temporary name first, and renamed only when it is whole and checked, so a half-written file never has the real name.

##### Removals, carefully

Deleting is where syncing gets dangerous, so Uplink is careful about it.

- A file the sync had in step and that you remove from the folder is removed from the drive, provided the drive's copy is still the one the sync recorded.
- A file the sync had in step and that someone removes from the drive is moved, on your computer, into a hidden folder called **.ghost-deleted** inside the synced folder. It's never deleted outright, so you can get it back.
- A file the sync never had in step is never removed, on either side.
- If more than 20 files disappear at once, or more than half of those in step, the sync stops and asks. That's what happens when a drive is unplugged or a folder is moved, and you wouldn't want that mirrored as mass deletion. Nothing is done to them until you say so.

##### Conflicts

A local file is replaced only where its content is exactly what the sync recorded last time: same size, same time, same fingerprint. If both sides changed, or there's no record, both are kept: the drive's version is written beside yours as "name (from My files).ext", and yours goes up.

##### What's left out

Hidden files and folders (a dot first, `desktop.ini`, `Thumbs.db`), links (never followed), files changed in the last few seconds (probably still being written), files too big for the drive or its room, and names another system can't hold. The line under the folder's path says what was left out.

For safety, the sync refuses your home folder itself or anything above it, the top of a disk, and the app's own folders. It never reads or writes outside the folder you chose.

The folder you chose is this computer's alone; your other computers can sync different folders, or none. **Stop syncing** ends it and removes nothing.

> **Tip.** A synced Files space is a good way to share a working folder with a small team: the design files, the band's stems, the family photo archive. Everyone edits in their usual apps, and Uplink moves the changes.

#### Sharing as a link

Sometimes the person who needs a file isn't in Uplink, and you'd rather not make them install anything. **Share as a link** turns a file or folder from a Files space into a link anyone can open in a browser, at satellite.im/d/.

##### Making a link

Press and hold the file or folder and choose **Share as a link**. Then decide:

- **Open for**: A day, A week, A month, or Until I turn it off.
- **Ask who's viewing**: viewers give their name and email first. You see who opened what, and their name is drawn across every file as a watermark. On by default.
- **Allow downloads**: whether the viewer offers each file to download. Off by default, so files can be read in the browser but not saved from it.

Press **Make the link**, then **Copy the link** and paste it wherever you like.

*Picture of the app: Making a link: how long it's open, whether viewers say who they are, and whether they may download.*

##### Who can read it

The link has the form satellite.im/d/#…, and the part that matters, the key, is after the `#`. A browser never sends that part to any server. The relay keeps only the sealed description of what the link names and when it runs out. So the relay can't open the files, and neither can anyone who intercepts the request: only someone holding the whole link can.

The files themselves aren't sealed or uploaded again; the link points at the space's own sealed pieces, with their keys in its sealed description. Making a link is instant even for a large folder.

##### Who opened it

In the Files space, **Shared links** lists the links made on this device. Each one shows **Who opened it**: each viewer's name and email (if you asked), which file they opened, and their browser. Each view is written by the viewer's browser, sealed with the same key, so even this list is unreadable to the relay.

From a link's page you can **Turn the link off** (nobody can open it until you turn it on again), **Turn the link on**, **Open it for another week**, or **Remove the link**, which stops it opening and forgets who opened it; the files stay in the space.

The keys of your links are kept on the device that made them, which alone can turn them off or read their views. Make links from the computer you'll want to manage them from.

##### What it's for

The team that built it called it a deal room, and that's the clearest example: a folder of documents for a buyer to read, open for a week, watermarked with the reader's name so a leaked page is traceable, with downloads off. It's equally good for sending a client a set of photos, a landlord a scanned lease, or a family the holiday videos without making them join anything.

#### Files, in short

| | Files space | My files |
|---|---|---|
| Who's in it | The circle (or the space's people) | You alone |
| Where | A space in a circle's sidebar | Under the search in Messages |
| Keys from | The circle's keys, renewed weekly | Your recovery words |
| Chat beside it | Yes | No |
| Folder sync on a computer | Yes | Yes |
| Share as a link | Yes | Yes |
| Room | The space's, plus circle relays' | As much as a Files space |

Both make the same promise: what you put there is locked before it leaves your hands, and only the people you meant can open it.

### 16. Blends and Claude

A circle is deliberately a closed room: sealed with its own keys, run by its own owner, invisible to everyone outside. That is right for most of what a circle does. But groups don't live in isolation. Two gaming clans want to play together on Saturday; a band's circle and its fans' circle want a shared listening party; a company's circle and a client's circle need one channel for a project. And sometimes a group wants a very different kind of participant: an assistant who knows things, reads the chat, and answers questions.

This chapter covers the two ways a circle reaches past itself. **Blends** let several circles share one space, without any of them giving up its own keys, members list or moderators. **Claude in a circle** lets members ask an AI model questions right in the chat, paid for with a key the circle's admin provides.

#### Blends

A blend is a single space shared by up to **eight circles**, the host included. Everyone in any of those circles is in one chat and one call. Each message, and each person in the call, carries a small tag naming the circle they came in by, in that circle's colour, so you always know who's from where.

The blend's mark is three overlapping circles in red, green and blue, like a colour blend. It's drawn beside the space's name in every circle that has it.

##### What each circle keeps

The interesting part of a blend is what it doesn't share. Each circle's description (its seed, its list of spaces, its members, its roles) stays within that circle. Joining a blend doesn't give the other circles a look at your sidebar or your member list. The blend appears in each circle's sidebar as one more space, and that's all.

The blend's chat and call are sealed under a **key of the blend's own**, never one of the circles' keys. No guest holds the host's circle key, and the host holds no guest's. The host circle's admin device announces the blend's key in a signed list, sealed once for each circle under a secret only that circle holds, so each circle opens only its own box. Guests believe that list only if it's signed by the host's owner or an admin the owner granted.

When a circle leaves a blend, or is taken out, the host makes a new key and hands it only to the circles still in. The circle that left reads nothing said afterwards, and keeps what it saw before: the same rule as removing a member from a circle (Chapter 13), applied one level up.

##### Opening a space to blend

Any space can be opened to blend by someone in its circle who may manage spaces. Press and hold the space (or right-click it), and choose **Open to blend**. The space doesn't look any different yet: it becomes a blend once another circle is in it.

*Picture of the app: Opening a space to blend, from its menu.*

##### Inviting a circle

Then choose **Invite a circle**. You can send the invite three ways, all from one drawer:

- **One of your own circles**, with a single press. If you're in both circles and may manage spaces in the other, it joins at once.
- **A friend in the app**, who must be able to manage spaces in their circle to accept it.
- **A link**, to hand over any way you like; **Show the link** displays it again.

Invites last a week. Until one is taken up, the drawer shows "One invite is waiting", with **Call it back** to cancel it.

*Picture of the app: Inviting another circle into a blend: one of yours, a friend's, or a link.*

##### Joining a blend

On the guest circle's side, someone who may manage spaces takes the invite up. From a friend's invite, it arrives as a card. From a link, open the guest circle and choose **New space › Join a blend**, then paste it. The blend is then listed among the guest circle's own spaces, and every member of the guest circle can see it, read it and talk in it, as their roles allow.

Members don't join a blend individually. They come into it with their circle: "People come into a blend with their circle." Add someone to your circle and they're in its blends too; remove them, and they're out.

##### Inside a blend

A strip under the blend's name in the chat says it's shared, "Hosted by Book Club", and opens the **blend's drawer**:

- **In the blend**: each circle with who is here from it right now ("Nobody here now", "One here now", or a list).
- **Invite a circle**, for the host's managers.
- **Leave the blend**, for a guest circle's managers.

*Picture of the app: In a blend, each message carries the name of the circle its writer came in by.*

If you're in more than one of the blend's circles, a **Writing as** chip beside the composer says which circle your messages are tagged with; press it to change. The blend then opens as that circle has it, with that circle's roles applying to you. While someone types, the chip slides to the end of the line so the typing indicator has room.

The call works like any voice space's, with each person's tile tagged by circle.

##### Moderating a blend

Each circle's admins moderate their own people in the blend: a Night Owls admin can remove a Night Owls member's message. The **host circle's** admins moderate everyone, and can **Take {circle} out** of the blend entirely.

The host can also **End the blend**, which takes every other circle out at once: "Turning it off takes every other circle out." A guest that has been taken out sees "Your circle is no longer in this blend", with **Remove it from the list** to tidy its sidebar.

##### What blends are for

- **Two communities meeting**: a tournament between clans, a joint book club meeting, a collaboration between two open-source projects.
- **A company and its clients**: one blended space per client project, where the client's circle sees that space and nothing else of yours.
- **A network of local groups**: up to eight chapters sharing one announcements or coordination space, each running its own circle.

> **Tip.** Blend a single space, not your General. A dedicated space for the shared purpose keeps each circle's own chat its own, and makes it obvious to everyone where they're talking in front of strangers.

#### Claude in a circle

Claude is an AI model made by Anthropic. A circle can bring Claude in as a participant: anyone allowed writes **@Claude** and a question in a space, and Claude answers in the chat, with the conversation so far as its context. It's useful for the questions a group asks itself: what did we decide about the venue, summarise the last hour, how do I fix this error, what's the capital of Burkina Faso.

##### Why it works the way it does

A circle is sealed end to end, so Uplink's relay can't read a question and can't answer one. Claude therefore answers **from a member's device**: the device of the owner or admin who set it up. That device reads the question like any member would, sends it with the chat before it to Anthropic, and writes Claude's answer back into the space.

This has three consequences worth understanding:

1. **Questions go to Anthropic.** When someone asks @Claude, the question and as much of the chat before it as fits are sent from the answering device to Anthropic's API. Everyone in a circle with Claude on should know that.
2. **The answering device must be on.** Like an SMS space's texting phone, the device that answers must be running Uplink and connected. A question older than five minutes when that device hears it (because it was asleep, say) is left unanswered rather than answered late.
3. **The circle pays.** The owner or admin provides their own Anthropic API key, and Anthropic bills that key for every answer.

##### Setting it up

Whoever has **Change the circle** opens **Circle settings › Plugins › Claude** on the device that should answer.

1. **Anthropic API key**: at console.anthropic.com, open API keys, make a key for Uplink, and paste it. The key is kept on this device alone, in its keychain, never in the circle's description, where every member (and anyone with an invite) could read it and spend it. The settings show only the key's last few characters: "Ends in …".
2. **Claude answers with**: the model. Claude Opus 5.5 is the default, "the most capable"; Claude Sonnet 5.5 is "fast and capable, for less"; Claude Haiku 5.5 is "the fastest, for the least".
3. **Answer from this device**: confirms this device as the one that answers. Only one device in the circle does.
4. **Everyone can ask**: on by default. Off means only roles given the **Ask Claude** permission can.

*Picture of the app: Circle settings › Plugins › Claude, on the device that answers.*

Once it's on, the circle says "Claude is in Book Club. Anyone who may ask can write @Claude in its spaces." **Take Claude out** stops it answering and forgets the key on that device.

##### Asking

In any space's chat, type **@Claude** (it's in the mention list, like a member) and your question. Claude answers **in the question's thread**: if you asked in the main chat, a thread starts on your message and the answer goes there, so a long answer never floods the chat. Follow-up questions in that thread see Claude's earlier answers as context.

Claude speaks as a member of its own, with its own picture (a clay-coloured spark on ivory) and an **AI** tag beside its name. It has its own key pair, made on the answering device, so its messages are signed as Claude's rather than as the admin's. A member's app draws a message as Claude's only if it comes from the identity the circle's description names, so nobody else can pretend to be Claude.

*Picture of the app: A question to @Claude; the answer arrives in the message's thread.*

##### What Claude knows

- **The chat**: the space's history before the question, as much of what the answering device holds as fits in the model's context.
- **The circle's Notion**, if the circle has the Notion plugin on: Claude can search it and read pages through the circle's Notion connection.
- **A feedback board**: admins can name a Notion database as the circle's **Feedback board**. Claude can then list what's on it and file new bugs and ideas there when someone asks: "@Claude file a bug: the invite link opens the wrong circle".

Claude doesn't see other spaces, private conversations, or anything on members' devices.

##### Limits

- **15 questions per person per hour**, so one member can't run up the key's bill.
- **Five minutes' freshness**: questions the answering device hears later than that are skipped.
- **One answering device**, which must be online.
- **Not in the App Store build** of Uplink.

The permission that controls asking is **Ask Claude**, the eighth circle permission, on for @everyone by default. To limit Claude to, say, a Members role, switch Everyone can ask off and give Ask Claude to that role, or deny it in particular spaces.

##### Fixes from chat

There's one more part, for an unusual case: a circle of people who work on Uplink's own source code. On a computer, the owner can switch on **Fixes from chat** (Circle settings › Plugins › Claude). Then:

- **@Claude fix** and a description runs Claude Code, Anthropic's coding tool, on that computer, in a fresh copy of the code on a branch of its own. It may read and edit files, run the project's tools and commit; it never pushes anything anywhere.
- **@Claude stop** halts a fix in progress.
- **@Claude land** brings the finished fixes together onto the main line.
- **@Claude release** lands them and runs a release.

The settings choose the code's folder (found automatically, or fetched if empty), whether fixes are taken from one space or any, which devices may ask (the owner and that computer by default), and the most one fix may spend: $5, $10, $25 or $50, with $10 by default. It pays with the circle's key first, and Claude Code's own sign-in only if there's no key.

This is a tool for building Uplink itself, and most circles will never see it. But it shows how far the idea stretches: a group chat where you can describe a bug, and a little later find a fix waiting on a branch.

#### Two ways out of the room

Blends and Claude both open a circle's door a little, and both are designed so that opening it doesn't hand anyone the keys. A blend shares one space under a key of its own, and each circle keeps its members and moderators. Claude answers through a single member's device, with a key that never leaves it, and sends only what's asked to Anthropic. Knowing where each door leads is what lets you open it with confidence.

## Part Four: Calls

Talking out loud is where Uplink began to feel different from a texting app. A circle's voice space is a room you can walk into at any time, a friend can be rung on every device they own at once, and a call can be recorded, captioned, scored with music or turned into a stage for a hundred listeners. This part follows a call from the moment you press Join to the moment you leave, then goes through the tools that plug into it.

### 17. Calls

Uplink has two kinds of call, and they turn out to be the same thing underneath. The first is the call that lives in a circle's voice space: it is always open, like a room with the door ajar, and people drift in and out of it. The second is the call you make to a friend: you press a button, their devices ring, and the two of you talk. Everything in this chapter, from muting to screen sharing to the layouts, works the same way in both. Where something differs, it says so.

Before going into the buttons, it helps to know three things about how a call is built, because they explain most of the choices you will meet.

- **Sound and picture are sealed end to end.** A call's audio and video are encrypted between the devices in it, using the same standard (DTLS-SRTP) that browsers use for video calls. Whatever carries the call along the way, the relay included, passes on sealed packets it cannot open.
- **Calls go through the relay first.** Every call starts by going through a TURN server that sits beside Uplink's relay. That is what lets a call get through almost any network: a phone on mobile data, a hotel's Wi-Fi, a school or office network that blocks most things. It is also what keeps your internet address away from people who are not your friends.
- **A call is not a phone call.** Uplink has no push service and no telephone network behind it. A device rings because it is connected to the relay at that moment. That one fact is why Android has a setting to keep the app connected after you close it, which comes up below.

#### Joining a space's call

A voice space in a circle (the docs call it a chat-and-voice space) has a call that never ends. Nobody has to start it. You open the space, you see who is already in it above the chat, and you press **Join voice**. On a phone, a space with people already talking opens straight onto its call, since that is almost always why you opened it. On a computer, clicking a voice space in the circle's list joins it at once; if you only want to read its chat without joining, the space's menu has **Open**.

The circle's list of spaces shows who is in each voice space, with small marks for anyone whose camera is on or who is sharing a screen. A stage (more on those below) shows how many are listening instead.

The call is on your screen as soon as you press, before anything is connected, and a line at its top tells you what it is still waiting for. It moves through **Connecting…**, with steps such as *Reaching the relay server*, *Starting the microphone* (which takes a few seconds on a Mac) and *Joining the call*, then *Reaching Maya* until somebody can actually be heard, and finally **Connected** for a moment. People already in the call are drawn in grey until each one is really there for you. If the relay is lost partway through, the same line says **Reconnecting…**, and anyone you were already connected to is still heard while it does.

Some voice spaces carry a small lock by their name. Those are **Admins only** spaces: the call is shut to everyone but the circle's owner and admins, whatever roles or space overrides say. The relay holds the line too, so a member who is not an admin cannot join by any trick, and an admin who is demoted is put out of the call. This is useful for a moderators' room inside a public circle.

*Picture of the app: A voice space shows who is already in its call, above the Join voice button.*

#### Calling a friend

Open a chat with a friend you know by username and press the phone or camera icon at its top: **Voice call** or **Video call**. No space is made for this; the call is between the two of you. A group of friends can be called the same way from the group's chat.

The call rings on every device of theirs that is connected, phone, Mac and PC alike, for 35 seconds, with **Answer** and **Decline**. On a locked Android phone it takes the whole screen, the way a phone call does, and a friend's call can be answered or declined from the app's lock screen even when you have Lock the app turned on. Answering on one device stops the others ringing. Afterwards, both of you keep a line in the chat saying what happened: a missed call, a declined one, or no answer.

##### Ringing when the app is closed

Here is where the lack of a push service shows. Android disconnects an app soon after you leave it, and a disconnected phone cannot ring. If you want to be rung anyway, switch on **Settings › Notifications › Ring when the app is closed**. The app then stays connected in the background:

- Android shows a small, quiet notification while it does, **Ready for calls**, and it costs some battery.
- Say yes when Android asks whether Uplink may run unrestricted, or press **Run while the phone sleeps** under the switch. Without that, a phone left untouched for a while may hold the app back, and a call can ring late or not at all.
- After the phone restarts, open Uplink once. A notification reminds you.

It is off until you turn it on. With it off, a call made while your app was closed simply shows as a missed call the next time you open the app. A computer rings whenever Uplink is open on it.

#### In the call

The controls are few, and they mean the same thing everywhere:

| Control | What it does |
|---|---|
| Mute | Stops your microphone. |
| Deafen | You hear nobody and say nothing. Hear again undoes it. |
| Camera | Turns your video on or off. |
| Share screen | Shows everyone your screen, or one window. |
| Leave | Leaves the call. The space and its chat stay where they are. |

*Picture of the app: The call's controls: mute, deafen, camera, share screen and leave.*

On a computer, a circle's space shows the call above its chat, and you can drag the line between them to give either more room. If you move to another chat while you are in a call, a small bubble of faces floats on top of everything; tap it to go back.

##### Push to talk and the keyboard

On a computer, **Settings › Keyboard shortcuts** has the call's commands: **Mute or unmute**, **Deafen or undeafen**, and **Push to talk**. Push to talk is off until you switch it on; with it on, your microphone stays off in a call unless you are holding its key, which is the backquote key to begin with. You can move any of these to other keys from the same page. Push to talk also plays a soft sound as it opens and closes, part of the app's Satellite HUD sound set.

##### Each person's volume, and the two mutes

Press and hold someone in the call (or right-click them on a computer) for their menu: **Mute for me**, **Volume for** them, **Add as a friend** and **Copy name**. The volume is yours alone, kept on your device.

*Picture of the app: Pressing and holding someone in a call gives you controls that affect only what you hear.*

There are two mutes, and it matters that they are different.

- **Mute for me** affects only you. You stop hearing them, they are not told, and nobody else's call changes. Their row shows a crossed speaker and the words *muted for you*.
- **Mute for everyone** is a moderator's tool in a space. It needs a role with *Mute others*, ranked above the other person's. Nobody in the space hears that person, and they cannot unmute themselves: their microphone button shows a lock and says why when they press it. Everyone sees a lock and *muted for everyone* on their row, so it is clear it was not their own choice. It does not depend on the muted person's app behaving: every other app in the call silences them by itself.

A moderator's mute lasts while the person stays in the space. An admin's or the owner's is written into the space's roles, so it still holds when they come back tomorrow.

##### A stage: a few speak, many listen

For a talk, a show or a town hall, whoever manages the space can open the call's menu and choose **Make it a stage**. From then on, everyone who joins listens: they hear the speakers and can write in the chat, but their microphone stays off. A listener can **Raise your hand**, which puts a hand by their name. A host presses and holds someone and chooses **Bring up to speak**, or **Move to the audience** to send them back. The menu counts how many are listening and how many hands are up, and **End the stage** lets everyone speak again.

Stages matter for more than manners. In an ordinary call every device connects to every other, which stops scaling somewhere past a dozen people. On a stage, listeners connect only to the speakers, never to each other, so a stage holds far more people.

#### How the call looks

The call page is black, in every look the app has. That was a deliberate choice: faces and video read best on black, and a call should not change colour when you change your theme. The chat beside it keeps the app's own colours.

##### Layouts and the view button

A call can be drawn four ways. You choose with the **view** button: in a space's call it sits in the header beside the menu button, and in a friend's or group call it sits at the far end of the call's bar.

| Layout | What it does |
|---|---|
| Automatic | Picks for you. This is the default. |
| Grid | Everyone the same size. |
| Speaker | Whoever is talking, large, with the others in a strip. |
| Faces | Round faces, for a big call. |

*Picture of the app: The view button's menu, with Automatic chosen as it is to begin with.*

Automatic is not a fifth layout but a rule for choosing one. It starts as a grid of tiles. When a call with no video outgrows its tiles (there would be an overflow count, or tiles narrower than about 110 points), it switches to Faces. On a phone, while someone shares a screen, it switches to Speaker, since a shared screen is unreadable in a small tile.

A few details are worth knowing. In Grid, tiles keep between a 4:3 and a 3:4 shape and never shrink below a minimum size; people who don't fit are gathered into a **+N** tile that opens the full list. In Speaker, the large tile holds on to whoever is talking for a little over a second, so it does not flicker between two people interrupting each other. In Faces, faces shrink from large to small as the call grows. On phones, camera tiles take the shape of the picture they show; on computers with cameras on, every tile is one size, between square and 4:3. Tiles mark a *guest* who joined from a browser, and a bridged origin such as *Discord*. Your choice is kept on the device for every call.

On a computer, when there is video or a shared screen, people sit in a column beside it rather than under it, and the bar over a large screen or camera sits on a dark wash that hides itself when the mouse is still.

##### Video and cameras

**Camera** turns your video on. Choose which camera in **Settings › Voice and video** or during the call. Phones have **Flip camera** to switch between front and back. You can pin anyone's video or shared screen so it stays large, and open it full screen.

#### Sharing your screen

Open the call's menu (the three dots at its top) and press **Share screen**. It works on Mac, Windows, Linux and Android. On a computer, **Share screen** also sits beside **Leave**.

- **On a computer**, you pick a whole screen or one window. On a Mac, the first time, you have to allow Uplink in System Settings › Privacy & Security › Screen Recording and try again. The picker fills in its thumbnails as they arrive rather than waiting for all of them; on Windows and Linux the list is ready almost at once.
- **Its sound too.** On a Windows PC and a Mac, leave **Share sound too** on and what the computer plays goes with the picture. On a PC that is the window's own sound, or everything the PC plays if you share a whole screen. On a Mac it is everything the Mac plays, whichever you pick (macOS 14.4 or later, and the Mac asks once whether Uplink may record system audio). The call's own voices are always taken out, so nobody hears themselves echoed back. Linux and Android share the picture alone for now.
- **On Android**, the phone asks before it shares, and you can choose one app or the whole screen. A notification says *Sharing your screen* while it is on.

Everyone else sees your screen large and whole, never cropped. **Back to call** puts it away, and a line over the call says who is sharing, with **View** to bring it back. While you share, a line says *You're sharing your screen*, with **Stop**.

Some behaviour here follows from how the share is built. Your screen goes out in place of your camera, so while you share, people see your screen and not your face; your camera returns when you stop. The screen's sound travels beside the call rather than through your microphone, which means muting yourself does not silence it, a recording of the call does not include it, and captions do not write it out. If your role in a space cannot show video, it cannot share a screen either.

Anyone watching a screen shared with sound gets a speaker button beside **Full screen**. It sets how loud that sound is on their own device, from nothing to everything, with a button to silence it. That level is theirs and is kept for the next share. Deafened, they hear none of it.

#### Keeping the call with you

A call rarely has your full attention, so Uplink tries hard to keep it within reach while you do other things.

##### The popped-out picture

In a call with video or a shared screen, go to another chat, the list or Settings, and the call's picture comes with you, small, floating over the app. It shows the picture that matters most: a shared screen first, then whoever is talking, then the latest camera to come on. Your own camera appears only when it is all there is. In an open space, only a shared screen pops out.

Tap it, or move the pointer over it, for **Back to the call**, **Mute**, **Leave** and **Close**. Drag it to any corner and it snaps there, clear of the title bar and the message box, and stays in that corner next time. On a computer its corner button makes it larger or smaller. **Close** puts the picture away for this call only; the call goes on, and its bar comes back with a **Pop out** button. Pop out is also among the call's own buttons, for leaving the call's page with the picture showing.

On Android, leave the app during a video call or a shared screen (with the home button, or by switching apps) and it shrinks to a picture-in-picture window over everything, with **Mute** and **Leave**. Tap the window to come back.

##### The mini window on a computer

The mini window is for playing a game or working full screen while you talk. In a call on a Mac or a Windows PC, choose **Mini window** from the call's dock, or press **Cmd+Shift+O** (**Ctrl+Shift+O** on a PC). The whole app window shrinks to a small one that stays above every other window, a full-screen game's included, showing the call's faces rippling as people talk, with **Mute**, **Deafen** and **Leave**. On a Mac it floats on every Space and beside full-screen apps. Pressing the shortcut again, going back to the full window, or the call ending puts the window back at its old size and place, with everything you had open still open.

Linux does not offer it. Most Linux desktops now run Wayland, where an app cannot keep its own window above others, so it would be a small window that falls behind the game.

##### Controlling a call from another device

If you have Uplink on more than one device, a call can be on one of them while you hold another. The device in the call tells your other devices its state (muted, deafened, how loud) and takes their commands. On those other devices, a pill over every page says which device the call is on, with a microphone toggle. Press it for a remote control: a large mute button, **Deafen**, the call's volume on that device, **Leave**, and **Switch to this device**, which moves the call to the one in your hand.

This is useful in more situations than it sounds. You join on your computer, walk to the kitchen, and mute yourself from your phone. Or you join on your phone, sit down at your desk, and press Switch to this device. When a call does move away from a device, that device keeps a note saying so, with **Bring it back here**.

*Picture of the app: The remote control on your phone while the call itself is on your Mac.*

#### Guests from a browser

Someone without the app can join a space's call from a web browser. Copy the space's link from its menu (**Invite people**) and send it. They open it, choose their microphone and camera, and press **Join** as a guest, or sign up with a username that the browser keeps. Guests are marked as such on their tiles. They are in the call like anyone else: they hear and are heard, and their volume and mute work for you as anyone's do.

The full web app at satellite.im/app is the same idea taken further: an Uplink you can sign in to from any browser, with calls and Files spaces included, though without the things a browser cannot do, such as Tor or the VPN.

#### How a call reaches the other person

This is the part of calls most people never think about, and it is also where Uplink has made its most careful choices about privacy.

##### Through the relay first

Every call starts through the relay's TURN server, which relays the sealed packets between you. The relay can see that two devices are talking and roughly how much, but not a word or a frame of what passes. Going through TURN means the people you call never learn your internet address, which would otherwise tell them roughly where you are.

##### Direct only with friends

A direct path between two devices is faster and lighter than one through the relay, so Uplink does use one where it is safe: only between friends, and only when both of you allow it. A device may connect straight to a friend's device when **Direct** is on (it is on by default on every device) and you have not chosen **Only through link helpers**. It never connects straight to somebody in a space who is not your friend, and a call that is relay-only and fails is not quietly retried some other way. Calls that may go direct ask only the STUN server that sits beside the relay's own TURN server, and calls that are relay-only ask no STUN server at all, so no outside company is told you are on a call.

On builds that have no Direct route at all, an iPhone or a browser, the same choice lives in **Settings › Voice and video › Calls with friends**, as a switch called **Straight to friends**.

##### Mask my IP address

If you would rather nobody learned your address, friends included, switch on **Settings › Security › Mask my IP address**. Every call, friends' too, then goes through TURN. It is the same choice as Direct's *Only through link helpers*, so turning on one turns on the other. The part of this book on security and privacy covers the further steps of hiding your address from the relay itself, with Tor or a second relay; even then, a call's sound still goes through the relay's TURN server, sealed.

#### Sound settings

**Settings › Voice and video** holds everything about how you sound and what you hear. The call's menu has **Voice settings…** to reach it in the middle of a call.

- **Microphone and speaker.** On Windows, *System default* means Windows' communications devices, which is usually what you want for a headset.
- **Quality, stereo and music mode.** Music mode is for playing an instrument: it turns off the processing that would otherwise treat a sustained note as noise to be removed.
- **Noise removal.** Two engines, RNNoise and DeepFilterNet, clean background noise off your voice before it is sent. DeepFilterNet is heavier and better at keyboards and fans.
- **Echo cancelling.** On a Mac, calls use WebRTC's own echo cancelling, noise suppression and gain control, with processing at 48 kHz.

##### Lower other sounds in calls

When a call starts, Apple's and Microsoft's systems like to turn down everything else the computer is playing. That is handy for a phone call and annoying when you are gaming or listening to music with friends. The switch **Lower other sounds in calls** (shown where the system supports it) is off unless you choose it.

*Picture of the app: Settings › Voice and video, where Lower other sounds in calls is off unless you choose it.*

On a Mac, with it off, Uplink does not use Apple's voice processing at all, so other apps keep their volume. One consequence is that with it off, a microphone or speaker chosen inside the call is not honoured; the call follows your macOS Sound settings instead. On Windows, the switch only keeps Uplink's own sounds up, because Windows lowers other apps by its own rule. The row **Open Windows' sound settings** takes you to the Communications tab, where *Do nothing* stops it.

##### Bluetooth headsets on a Mac

Bluetooth headsets have a well-known problem: when their microphone is in use, they drop into a low-quality call mode, and everything sounds like a phone line. On a Mac, Uplink notices when that has happened (the speaker is a Bluetooth device running below 44.1 kHz, the call is using the system microphone, that microphone is the headset's, and the Mac has a built-in one). It says so in a line under the call's status, and offers one press to make the Mac's own microphone the system input, which restores the headset's full quality for listening. A cross dismisses the line for that headset. Uplink also lets go of a Bluetooth headset's microphone a few seconds after you mute, so the headset can return to full quality while you only listen. Windows cannot tell an app about this, so the line is not shown there.

> **Tip.** If a call sounds thin on a Mac with AirPods, press the line that appears under the call's status. If it does not appear, choose the MacBook's microphone in System Settings › Sound yourself; your AirPods will go back to high-quality sound.

#### Plugins that add to calls

Several plugins put more into a call: **Record call**, **Scribe**, **Live captions**, **Watch together**, **Soundboard**, **Voice changer**, **Auto leveler** and **Spotify**. They show in the call's menu, and Record call, Soundboard and Spotify put a button in the space's header as well. The next chapter goes through each of them.

### 18. Tools for calls

A call on its own is people talking. The plugins in this chapter turn it into something you can keep, read, watch, play music into or tidy up. Each one is a plugin, which means two things. First, none of them is on until somebody adds it: you, from **Settings › Plugins › Discover**, or, for most of them, whoever may change a circle, from **Circle settings › Plugins**, which turns it on for every member in that circle's spaces without anyone adding anything. Second, each of them does its work on your device unless its own description says otherwise. Where one reaches an outside service, as Voice changer reaches ElevenLabs or Spotify reaches Spotify, that is said plainly.

Spotify is the exception to "you or the circle": it works only when a circle turns it on, because it only makes sense in a circle's call.

#### Record call

Record call records a space's call to a single video file, an MP4, with an unusual inside: first a track of everyone together, then each voice on a track of its own, named for the person. You can listen to the whole conversation as it happened, or open one person's voice alone, or edit one person's track without touching the others. Podcasters will recognise this as what they normally need a studio for.

It works on Android, Mac, iPhone and Windows.

##### Starting a recording

While you are in a space's call, a **Record** button sits in the space's header beside its settings, and it is in the call's menu too. Press it, and a red line goes over the call for everyone in it.

The important rule is consent. Each person's app asks them whether their voice may be in the recording: *Alex is recording this call. Include your voice?* with **Leave me out** and **Include me**. Until they press Include me, their voice is not in it. A line in the space's chat says a recording has started as well, so even someone on an older version of the app knows. Nobody's voice is ever recorded without their own yes. Laws on recording conversations differ from place to place, and asking is your responsibility as well as the app's; the app simply makes it impossible to skip.

*Picture of the app: Each person in the call is asked before their voice goes into a recording.*

##### The mixer

On your red line, press **Mixer**. It fills the screen with each voice as a track: its waveform growing as the call goes on, a level meter, and **M** (mute) and **S** (solo) buttons. Switch to the mixer face for a fader per voice, which sets how loud each person is in the "everyone" track. A typical use is bringing up the friend who sits far from their microphone, or bringing down the one who laughs into theirs. Close it with the arrow at the top; it closes by itself when the recording ends.

Press **Stop** (red, in the same place as Record) to end it. The file is made on your device, which takes a moment, and you are told where it went.

##### Where recordings go

On your device, always: in **Recordings**, reached from the call's menu, where you can play, share, save a copy or delete each one.

In a circle, a copy also goes into a folder in one of its Files spaces, so everyone in the circle can find it. Until the circle chooses, that is the first Files space, in a folder called *Recordings*. Whoever may change the circle can pick the space and folder in **Circle settings › Plugins › Call recordings**; use a slash for a folder within a folder, such as *Sessions/2026*. If the circle has no Files space, or you cannot add files to it, the recording stays on your device and the app says why.

##### Mixing again later

Press a recording, then **Open in the mixer**. It opens just like the mixer during a call, with every voice as a track and a fader each. Press **Play** to hear it as the faders are set, or tap anywhere on the tracks to jump there. **Save mix** keeps your mix as a new recording beside the first, still with each voice on its own track; the original is never changed, and the new one says *mixed again* in the list. The first time you open a recording, each voice takes a moment to prepare; after that it opens at once. On an iPhone a fader can turn a voice down but not up past how it was recorded.

*Picture of the app: A recording's menu: play it, mix it again, or have Scribe write out the words.*

A recording's menu also has **Write out the words**, which needs the next plugin.

#### Scribe

Scribe turns a recorded call into text: every line, with who said it and when, made on your device. Because Record call keeps each voice on its own track, Scribe never has to guess who is speaking, which is the part ordinary transcription gets wrong.

It needs Android 13 or later, or a Mac. Add it for yourself or for a circle.

From a recording, press **Write out the words**. When it is done, **Read the words** shows each line, named and timed. You can copy them, or send them into the space with **Send the words to** the space. Where your phone has its own summary model, a line at the top sums up the call. The words also appear as subtitles over the recording in the player. Nothing is sent anywhere to make them.

#### Live captions

Live captions shows what everyone in a call says, written out as they speak, each line named. The clever part is where the work happens: each person's words are written out on their own device and then shared with the call as text, so nobody's voice is sent to a transcription server, and your phone is never asked to transcribe a dozen voices at once.

In a call, open the call's menu and press **Show captions**; **Hide captions** turns them off. Captions are for you alone: other people choose for themselves.

With the **Translate** plugin added too, captions in another language are translated into yours, on your device. A shared screen's sound is never captioned, since it does not travel through anyone's microphone.

> **Note.** Captions across many real devices are still being tried. If you use them, the Alpha testers circle is the place to say how they did.

#### Watch together

Watch together plays a video or a song from a Files space on everyone's device in a call, in step. Pause it and it pauses for everyone; move through it and everyone moves.

Join the call of a voice space first. Then open a Files space in the same circle, press and hold a video or song, and choose **Watch together in the call**. A line over the call says who is watching what, with **Watch** to join in and **Stop** to end it. Everyone in the call needs to be able to open the Files space the file is in.

Notice that nothing is streamed from one person's screen. Each device plays its own copy of the file from the Files space, and the call only carries "play", "pause" and "jump to here". That is why the picture is sharp for everyone, however poor the person's connection who started it.

#### Soundboard

Soundboard puts pads in a call. Press one and everyone in the call hears it: an air horn, applause, a sad trombone, or a sound your circle added.

Join a voice space's call and press the megaphone in the space's header, or **Soundboard** in the call's menu. A line over the call says who played what. There are twelve sounds to start with. Outside a call, pressing a pad plays it only on your device, so you can try them without embarrassment.

*Picture of the app: Soundboard sits in the space's menu during a call, and a line says who played what.*

##### A circle's own sounds

Whoever may change a circle can add up to 16 sounds of its own in **Circle settings › Plugins › Soundboard › Its sounds**. Press **Add a sound**, choose an audio file (MP3, WAV, OGG, M4A, AAC, Opus or FLAC, at most 1 MB), and give it a name and a face. A few seconds is plenty; a sound stops after ten. Press and hold one of the circle's pads to rename or remove it. Everyone in the circle gets these sounds under the app's own in that circle's calls.

##### What you hear

Under the pads, **On this device** has the soundboard's loudness, and **Hear what others play**. With that off you hear none of it, but still see who played what. Deafened, you hear no sounds either.

Pressing a pad sends only which sound it was; each device plays its own copy. So only the app's sounds and the circle's can be played, nobody can sneak in an arbitrary noise, and nobody can play more than a few in a row.

#### Voice changer

Voice changer sends your voice messages in another voice, while keeping how you said it: your timing, your tone, a laugh or a whisper. It uses ElevenLabs, with your own ElevenLabs account.

This is one of the few plugins that sends something off your device, and it is worth being clear about what. While Voice changer is on, each voice message you record goes from your device to ElevenLabs to be changed, and then is sent. That recording is not private to you and the people you send it to, and it counts against your ElevenLabs plan. Uplink's servers never see your key or the recording.

##### Setting it up

1. At elevenlabs.io, open **Developers › API keys** and create a key. If you restrict it, let it use Voice Changer and read Voices.
2. In Uplink, open **Settings › Plugins › Discover › Voice changer › ElevenLabs key**, paste it and press **Keep this key**. The app checks it with ElevenLabs first, then keeps it on this device only and never shows it again.
3. You now see every voice in your ElevenLabs account, ElevenLabs' own and any you made or saved there. Press play to hear a sample, and press a voice to choose it.

##### Voice messages

Record a voice message as usual in a space or a chat on your Android phone. A line under the recording says whose voice it will go out in. When you send, it takes a few seconds to change, then goes. It works in spaces and in chats on other networks such as Telegram and Signal; voice messages in ordinary texts still go in your own voice.

If a recording cannot be changed, because there is no connection or your plan has run out, it is not sent, and you are told why. It never goes out in your own voice by mistake.

##### Live, in calls

Turn on **Change my voice in calls, live**, and everyone in a space's call hears you in the voice you chose. There is a catch built into how voice conversion works: ElevenLabs needs a whole phrase before it can change it, so each thing you say is heard a second or two after you say it, at your pauses, or every four seconds if you keep talking. A line over the call says so: *You sound like Rachel · about 1.8 s behind*.

*Picture of the app: Voice changer's page, with a voice chosen and live changing switched on.*

Your own voice is never heard in the call while this is on. Between phrases, people hear silence. Nothing is sent while you are muted, and what you say while muted is dropped. If a phrase cannot be changed, the line turns red and says why, and you stay silent rather than being heard as yourself; press **My own voice** to go back. It costs what your ElevenLabs plan charges per minute you talk.

**Forget the key** takes the key, the voice and the voice list off this device. To stop the key working anywhere, delete it in your ElevenLabs account as well.

#### Auto leveler

Every group call has the friend who always sounds far away and the one who shouts into their microphone. Auto leveler brings everyone to about the same loudness on your device, so you stop adjusting volumes mid-conversation.

Once someone has talked for a few seconds, it knows how loud they arrive and turns them up or down to match the others. It moves slowly, so a laugh or a cough does not swing anyone, and never more than about 9 dB either way, so a whisper stays a whisper. It changes only what your device plays; nothing is sent, and nobody else hears anything different. Press and hold someone in the call and their sheet says how far Auto leveler has moved them, such as *Auto leveler: up 6 dB*. Your own volume for them still works on top of it.

#### Spotify

Spotify plays music into a circle's call. One person's own Spotify app plays, everyone in the call hears it in stereo, and everyone who may speak can add songs to one shared queue. It is turned on for a whole circle, in **Circle settings › Plugins**, by whoever may change the circle; it does nothing outside a circle's spaces.

##### The DJ

Someone on a Mac or a Windows PC with the Spotify app plays the music; call them the DJ. Their own Spotify account plays, and Uplink never asks for its password. Choosing which song plays needs Spotify Premium.

1. Open the Spotify app on the same computer and sign in. Put on headphones.
2. In the space, press the note in the header, or **Spotify** in the call's menu, and press **Start**.

What Spotify was already playing is what the call hears first. One person plays at a time: whoever started first, until they press **Stop** or leave. On a stage, or anywhere your role cannot speak, you cannot play music or choose songs, and if a moderator mutes the DJ for everyone, the music stops too.

On a Mac (macOS 14.4 or later), macOS asks two things the first time, and the music needs both: whether Uplink may control Spotify (that is what presses play, pause and skip), and whether it may record system audio (that is what takes Spotify's sound, and only Spotify's). On Windows (Windows 10 version 2004 or later) nothing is asked, but Windows plays a song by opening it in Spotify, so Spotify may jump to the front, and occasionally it shows the song without starting it; Uplink then nudges it, and tells you if you need to press play yourself.

##### The queue

In Spotify, on any device, use **Share › Copy Song Link** and paste it under **Add a song**. Anyone whose role may speak can add songs, move them up and down, pause, play and skip. You can remove a song you added; the DJ can remove any. The queue holds 100 songs, at most 20 from each person, and it takes single songs only, not albums, playlists or podcasts. It lives on the DJ's computer and goes when they stop. While music plays, Spotify is listed among the people in the call, and a line over the call has the song, pause, skip and **Queue**.

*Picture of the app: The shared queue: anyone who may speak can paste a song's link and add it.*

##### Loudness and quality

Under **On this device**, the music has a loudness of its own, for you alone. At 0% it is not sent to you at all. Deafened, you hear none of it; muting your microphone changes nothing.

*Picture of the app: What you hear, how loud, and the switch for lossless music, all yours alone.*

Everyone hears the music in high quality: stereo at the highest rate a call's sound has. It can go further and arrive lossless, exactly as it left the DJ's Spotify, at 48 kHz and 16 bits. You hear high quality first, and lossless takes over once it has played cleanly for a second; where the two cross you may hear half a second of the song again, because lossless runs slightly behind. Lossless needs all of these at once:

- You wear headphones. On speakers your microphone would send the music back into the call. Where your device cannot tell, **I'm wearing headphones** lets you say so.
- Your headset is not in call mode. A Bluetooth headset whose microphone is in use plays everything at call quality; choose another microphone or wired headphones.
- You and the DJ are connected directly. Lossless music never goes through the relay, so to find a direct way the music's connection tries every path, which means the DJ's device and yours learn each other's internet address, as in any call that is not relayed.
- The connection keeps up. It takes about 1 Mbit/s and at most 1.5. If it stutters, you get high quality for a while and lossless is tried again.
- The DJ can send it. One DJ can feed up to six people lossless, fewer if their upload cannot take it.

A line, **You hear**, always says which you are getting and, if it is not lossless, why. The **Lossless music** switch is yours and is kept on your device. Nobody can hear better than the DJ's Spotify plays, so for real lossless the DJ sets Audio quality to Lossless in Spotify's own settings, which needs Premium.

| Device | Play to the call | Listen and queue | Hear it lossless |
|---|---|---|---|
| Mac | Yes, macOS 14.4 or later | Yes | With headphones |
| Windows | Yes, Windows 10 version 2004 or later | Yes | With headphones |
| Linux | No | Yes | No |
| Android | No | Yes | With a wired or USB headset |
| iPhone | No | Yes | With headphones |
| Browser | No | Yes, without covers | No |

##### What is and is not kept

The music is never in a recording of the call, its captions or Scribe's words, though without headphones the DJ's microphone can pick it up under their voice. Nothing of the music is stored anywhere: it goes live from the DJ's computer to each person, encrypted as the call is. What is said about the queue, songs and who added them, travels in the call, sealed. The device that adds a song asks Spotify what it is called, and each device loads the covers from Spotify.

Spotify's own terms are for personal use and do not allow rebroadcasting. This is built for a few friends in a private call, and the account of whoever plays carries that risk.

> **Tip.** If everyone hears the music twice, the DJ's microphone is hearing their speakers. The fix is always the same: headphones.

## Part Five: Plugins

Much of what Uplink does is not built into its core but added as plugins: the tab that catches your sign-in codes, the filter that keeps spam out of sight, the recorder, the soundboard, the wallet. This part explains what a plugin is, goes through every one the app ships with, and then shows how you can write one of your own and put it in the Marketplace for others.

### 19. Plugins

A plugin is an extra you choose. Some sort your texts, some add buttons to a call, some connect Uplink to another service. The idea behind them is simple: an app that tries to do everything for everyone ends up cluttered for each of them, so Uplink keeps its core small and lets you add what you want. A lot of what this book has described so far, from the Codes tab to call recording, is a plugin underneath.

There are three kinds, and it helps to keep them apart from the start.

- **Built-in plugins** are made by Uplink and ship with the app. Some are on from the start (the ones that tidy your texts); others you add when you want them (the ones for calls, and anything that reaches an outside service). They can do almost anything the app can do.
- **Plugins from other developers** are files anyone can write and send to the Marketplace, where a person at Uplink reviews each one before it is listed. They are deliberately limited: they read only some of your texts, they cannot reach the internet, and they are not code at all but a description the app follows. The next chapter is about writing one.
- **Circle plugins** are built-in plugins that a circle turns on for all its members at once, so everyone in that circle's spaces has them without adding anything.

Everything a plugin does happens on your device unless its own page says otherwise.

#### Settings › Plugins

All plugins live in **Settings › Plugins**, the first row of Settings. On a computer, **Cmd+5** (**Ctrl+5** on a PC) opens it directly. On a phone it opens over Settings' list; on a computer, or a folding phone opened out, it sits beside it.

Its page has **Search plugins** at the top, then:

*Picture of the app: Settings › Plugins, the first row of Settings.*

- **Discover**: every plugin, with featured ones first, then the ones you have added, then **More to add**, then those for circles. Chips pick a shelf: **All**, **Added**, **For circles**, **From developers**, and each category.
- **Added**: yours.
- **Updates**: shown while an update is waiting.
- **Make your own**: **Submit a plugin**, **My submissions** and **How to build a plugin**.

The search finds a plugin by its name, its words, its tags or who made it. Searching Settings for a plugin, or for one of a plugin's own settings, opens it here too, so you rarely need to remember where a choice lives.

*Picture of the app: Discover mixes built-in plugins with reviewed ones from other developers, each marked as which.*

Press a plugin for its page: what it adds, how it looks, **What it reads and keeps**, and **Add to Uplink** or **Remove**. Once added, its settings are on the same page. A tab that a plugin made leads back to it: press and hold the tab (or right-click it) for **About** and the plugin's name.

Removing a plugin from another developer asks first, and deletes it from that device. Your choices for it are kept, so adding it back later puts things as they were.

##### Updates

When a plugin you added has a new version, Settings' ring in the navigation shows a number, Plugins' row says how many, and **Updates** lists each one with what is new and **Update**. **Update all** updates every one that cannot do anything more than before. An update that can do more asks first, *Update Trips?*, listing only what it can now do. Updates are never put in without you, and an update keeps a plugin on or off as you had it.

A plugin withdrawn from the Marketplace switches itself off, and the app tells you; its page gives the reason and offers **Remove**.

##### What you are told before adding one

Adding a plugin from another developer brings up a sheet that says everything it can do. That sheet is made by the app from the plugin's own file, not written by the developer and not supplied by any server, so it cannot be dressed up. For a bill-sorting plugin, it might read: *Reads texts from numbers not in your contacts. Sorts texts into its own tabs and kinds. Can mark texts as read. Can't reach the internet. It adds: a Bills tab in the list…* and so on. The same lines are on its page under **What it reads and keeps**.

Such plugins only ever see texts from numbers not in your contacts, on the one device they are added on. Never your contacts' texts, never group texts, never encrypted texts, never your own messages, never chats on other networks, never circles and spaces. While Uplink cannot read your contacts at all, they see nothing, because a stranger could not then be told from a friend. They never act on a text with a sign-in code in it. And they cannot reach the internet: a button you press can open the plugin's own web page in your browser, or copy words to your clipboard, and that is all.

Built-in plugins sort first. A text that Codes, Spam filter or a kind of Kinds of text takes stays theirs. If you want a developer's plugin to have your bills or parcels, switch off that kind in **Kinds of text**.

Plugins from other developers are not on iPhone, because the App Store's rules do not allow apps to add other developers' features.

##### For a whole circle

Built-in plugins marked as circle plugins can be turned on for everyone in a circle by whoever may change it, in **Circle settings › Plugins**. Every member then has them in that circle's spaces without adding anything. Some (Notion and Spotify) work only this way. Plugins from other developers are for one device and cannot be turned on for a circle.

*Picture of the app: Turned on in Circle settings, a plugin works for every member in that circle's spaces.*

#### The built-in plugins at a glance

| Plugin | What it does | Starts |
|---|---|---|
| Codes | Sign-in codes in their own tab | On |
| Spam filter | Spam in its own tab | On |
| Kinds of text | Strangers' texts sorted by kind, with a filter | On |
| Unknown numbers | What an unknown number likely is | On |
| Quiet hours | Strangers silent at night | On |
| Link previews | Links as cards | On |
| Quick actions | Buttons for dates, addresses, tracking numbers | On |
| Replies | Suggested replies and reminders | On |
| Cleaner | Delete conversations by kind | On |
| Translate | Texts translated on your phone | Off |
| Performance | What the app is using, in a row at the top | Off |
| Human check | Strangers on chosen networks answer a question first | Off |
| Game activity | What you are playing, beside your name | Off |
| Music activity | What you are listening to, beside your name | Off |
| Wallet | Send and request coins in a chat | Off |
| Record call, Scribe, Live captions, Watch together, Soundboard, Auto leveler | Call tools (previous chapter) | Off; circle too |
| Voice changer | Voice messages in another voice | Off |
| Notion | Notion links opened out | Circle only |
| Spotify | Music in a call | Circle only |

Your other chat networks (WhatsApp, Matrix, Microsoft Teams, Google Chat, Messenger, Instagram, Discord, X and Slack) are listed in the Marketplace as plugins too, each with **Add**. Adding one is the same as switching it on in **Settings › Connections**, and removing it signs you out. Telegram and Signal are the app's own connections and are not listed there.

The rest of this chapter goes through each plugin not already covered in the chapter on call tools.

#### The plugins that tidy your texts

The first nine plugins in the table above exist because of one problem: a phone number is something anyone can text, and on most phones the result is a single list where your mother, your bank, a parcel company, a political campaign and a scammer all sit together. These plugins work only on texts (SMS and picture messages), and almost all of them only on texts from numbers not in your contacts. They are on from the start because they make the list readable the moment you install the app. All of them decide on your phone; none sends your texts anywhere.

##### Codes

Codes moves sign-in codes, the *your code is 482913* texts, out of your conversations into a **Codes** tab of their own, newest first. Tap one to copy it. A code's notification has a **Copy** button too, so you often never open the app at all.

*Picture of the app: The Codes tab, newest first, each code a tap away from your clipboard.*

What counts as a code: four to eight digits in a text that speaks of a code, a PIN, a password or signing in, from a number not in your contacts. A friend's *the door code is 4417* stays a conversation. Telegram's own sign-in codes go to the Codes tab as well. Press and hold a conversation for **Move to Codes** or **Keep in Messages** when it guesses wrong.

If you use Ghost Keyboard on your phone, **Settings › Ghost Keyboard** can offer it your codes, so the newest is a tap away as you type.

##### Spam filter

The spam filter moves texts that look like spam, from numbers not in your contacts, into a **Spam** tab. Nothing is deleted and nothing is blocked: a conversation in Spam opens like any other. **Not spam** on a conversation puts it back in Messages for good, and **Move to Spam** sends any conversation there.

On its page you can switch off any of the **Signs to look for** that catches texts you want. **Go easy on sign-in codes and short codes** makes real codes and company numbers need one sign more. **Where it looks** extends it to group chats with strangers, and to Signal and Telegram chats from people you have not added.

##### Kinds of text

Kinds of text sorts texts from numbers not in your contacts by what they are about: deliveries and tracking, food delivery, appointments, payment reminders, notifications and receipts, sales and solicitors, political texts, debt collectors, and likely scams. A filter beside the list's tabs shows or hides each kind in Messages. Tick the kinds you want to see; some, like political texts and debt collectors, start hidden. **All** at the top ticks or unticks every kind.

*Picture of the app: The filter beside the tabs: tick the kinds of text you want to see in Messages.*

What the filter hides is said at the foot of the list, with a way to see it, so nothing disappears quietly. **Not …** on a conversation (Not political, say) puts it back in Messages for good.

Its page has **How strict** (how many signs it takes), **Kinds** (switch one off to stop sorting into it), **Your own words** (words that sort a stranger's text into a kind), and **Spam before shown kinds**, which keeps a fake *your parcel is held, pay the fee* in Spam rather than in Deliveries.

A hidden kind also stays silent. A text in a kind you hide, or in Spam while Spam is hidden, still arrives and is kept, but its notification is never made, even with the app closed.

##### Unknown numbers

Unknown numbers puts a line at the top of a conversation with someone not in your contacts, saying what they likely are (*Not in your contacts · Looks like a delivery company*), with **Save**, **Block** and **Not now**. It is guessed from the number and the words, on your phone.

##### Quiet hours

Quiet hours keeps strangers silent at night, and makes sure spam, political texts, debt collectors and sales never make a sound. Its switches: silence those kinds always; quiet from 10 PM to 7 AM for anyone not in your contacts; and, if you want, **Everyone, in those hours**, which quiets your contacts too unless they write words like *urgent*, *emergency* or *call me*. A quiet text is still shown, on its own notification channel; it just does not buzz.

##### Link previews

Link previews shows a link in a message as a card, with its picture, its title and who made it. **Previews for every site** is on by default; off, only links to well-known media sites (YouTube, Spotify, SoundCloud, Vimeo, TikTok, X, Reddit and the like) get a card.

The interesting question is who fetches the preview. Your device does not visit the site. Your relay asks the site about the link and fetches its picture, giving it the link and nothing else, so the site sees the relay's address and never yours. The relay keeps strict limits on this: public addresses only, ordinary web ports, small pages and pictures, a rate limit, and nothing logged. A relay that cannot do this gives no preview, rather than your device fetching it directly.

##### Quick actions

Quick actions puts a button under a message for things in it:

| Button | For |
|---|---|
| Add to calendar | A day or time: *Friday at 7*, *tomorrow 9:30am*, *Nov 20*. The calendar opens with it filled in. |
| Open in Maps | A street address. |
| Track | A UPS, USPS or FedEx tracking number: the carrier's page for it. |
| Call and Copy | A phone number or a code. |

All found in the message's words, on your phone.

##### Replies

Replies offers three short replies over the composer when a text waits for an answer: *Are you still coming tonight?* brings up *Yes, see you there*, *Running late*, *Can't make it*. A message's menu has **Remind me**: pick when, and you are reminded to follow up. After you send something that promises a thing (*I'll send it tomorrow*), it offers a reminder by itself.

Its third switch, **Smarter replies and summaries**, uses a small AI model on the device where there is one: Smart Reply and Gemini Nano on Android, Apple Intelligence on a Mac or iPhone running the 26 releases. Then replies read the conversation rather than only the last line, a tap over the composer sums up a burst of messages you missed, and unread conversations can show a summary in the list. Windows, Linux and the browser have no such model, so they get the simpler replies. Either way, nothing is sent anywhere.

##### Cleaner

Cleaner deletes conversations in bulk, by kind: spam, codes, sales, deliveries and the rest. Press the brush in the list's header, tick kinds, and **Delete**. It deletes whole conversations from the phone, for every app that reads them. Archived conversations are left alone.

#### Translate

Translate reads messages in other languages for you. The translation is in the bubble, with the words as they were sent in a dimmed card above; tap the card to swap the two. A message's menu has **Translate** and **Copy translation**.

It works on texts, Telegram, Signal and space chats. Only messages that came to you are translated, never your own, and only ones with enough words to tell their language. On a paired computer, your phone does the translating.

It starts off because it downloads language models, about 30 MB each, once, the first time a message needs one. Its page has **Translate texts as they come** (off, you choose Translate from a message's menu instead), **Get languages on Wi-Fi only**, **Your language**, and **Languages you also read**, which are left as they are. Translation is on-device; nothing is sent to a translation service. With Live captions added too, call captions are translated the same way.

#### Performance

Performance is a tool for looking into the app, not something to leave on. It puts a small row across the top of the window: how much of a processor core the whole app used over the last two seconds, the memory it holds, how many frames a second it is drawing (zero when nothing on screen changes, as it should be), how many *spikes* there have been, and a little graph of the last three minutes.

A spike is half a core or more of processor, a frame that took a tenth of a second or more, or the app held up for three tenths of a second or more. **Log** reads the log and **Copy** puts it on the clipboard: a line per spike and one a minute summing up. It keeps reading while the app is in the background, more slowly, so the way to find out what Uplink does to your battery is to add Performance, use the phone for an hour, then copy the log and send it in with Share feedback. The log keeps the last 500 lines and is gone when the app closes. Windows and the browser do not tell an app its processor use, so there the row shows a dash for it.

#### Notion

Notion opens a Notion link out under its message in a circle's spaces: a page as its icon, title, status and first lines; a database as a board, its rows under the columns of its status. One person sets it up for the circle, and everyone in it sees the cards with nothing to set up.

1. In Notion, open **Settings › Connections › Develop or manage integrations** and make an internal integration. Leave only **Read content** on. Copy its secret, which starts with *ntn_*.
2. On each page or database the circle should see, open **••• › Connections** and add the integration. It can read those pages and the pages inside them, and nothing else.
3. In Uplink, open **Circle settings › Plugins › Notion › Notion token** and paste it. You need *Change the circle* to do this.

Up to three Notion links in one message are opened out, and what was read is shown again for five minutes before Notion is asked again. Each member's device asks Notion itself; the relay is never involved.

That design has a consequence you should understand before setting it up. The token is kept in the circle's own signed page, which every member's device holds. So everyone in the circle, and anyone given its invite, holds the token and could read whatever the integration was shared, whether or not anyone ever linked to it. Share with the integration only what the whole circle may see, give it read access only, and to cut someone off after they leave, delete the integration in Notion and make a new one.

#### Discord

The Discord plugin is one of the network plugins above: add it in the Marketplace, or switch it on in **Settings › Connections**, and sign in with your browser's Discord session. It brings your direct messages and group chats among your conversations, and each server you're in as a workspace on the rail that opens like a circle, with its channels, people, pins and search. Its page lists your servers under **Servers**, each with a switch, so you choose which are in Uplink; one switched off isn't loaded, counted or notified. Mutes set in Discord are kept. Chapter 9 covers it in full.

There is no Discord voice: voice channels aren't shown, and Uplink no longer has a bot that joins them. Discord's terms forbid automating a user account, and Discord can disable one that does, so link only an account you could live without. The servers on the rail haven't yet been tried on a real Discord account.

#### Human check

Human check is for the networks where strangers find you: Telegram, WhatsApp, Discord, X and the rest. On the networks you choose, a first message from someone new is held back, out of Messages and without a notification, until they answer a small question.

When such a message arrives, Human check sends one reply in that chat, saying it is an automatic check from your app, with a question: a small sum in words, a word to pick out of a sentence, or a riddle. A right answer lets the chat into Messages, and from then on it is a chat like any other. A wrong answer gets one more try; a second wrong one leaves it held, with nothing more sent. A **Held** row over Messages lists everyone waiting, where you can let a chat in without asking anything more, or block it. Writing in a held chat yourself lets it in too.

*Picture of the app: A Held row over Messages lists first messages still waiting for an answer.*

It never holds a chat that was already there when you switched the network on, your contacts on that network, a chat you have written in, the network's own account, or bots (sign-in codes come from those). Groups are left alone unless you switch on **Groups too**. Each network is off until you choose it. The question is made and judged on your device, and two devices on the same account ask the same question, so a stranger is never asked twice. It works on phones and computers alike.

#### Game activity and Music activity

These two put what you are doing beside your name, the way some gaming chat apps do.

**Game activity** works on a Mac or a Windows PC. About every 30 seconds it looks for a running game among your programs: anything in Steam's, Epic's, GOG's, Xbox's, Riot's, Ubisoft's or EA's folders, the Mac's game category, a list the app knows, and anything you name in **Also games**. It ignores programs that only look like games, such as wallpaper engines, frame-rate tools, recording software and 3D editors. It shows the game's name and how long you have been playing. **Never show these games** keeps any by name private.

**Music activity** shows the song you are playing, with its artist and a moving progress bar (*00:42 ——— 02:46*), on your profile card, and *Listening to* in members lists. On Windows it reads any music player that appears in Windows' media controls (Spotify, Deezer, Apple Music, TIDAL and others, but not browsers or video players). On a Mac it reads the Spotify app only, which macOS asks you about once. Nothing shows while a song is paused or an ad is playing, and a game you are playing outranks music.

Both have the same two switches: **Tell friends** (friends by username see it on your profile) and **Tell spaces and circles** (people in a space you are in see it there). It is forgotten 12 minutes after your device last mentions it. Phones cannot see what else is running, so they say nothing of their own, but they do show what your friends are playing and hearing whether or not you added the plugins.

#### Wallet

The Wallet plugin lets you send coins to a friend from your chat with them. It is off until added, because once used it reaches two outside services: WalletConnect's relay, and Monad's public servers (through your relay, so they do not learn your address).

Once added, a chat with a friend by username gains two lines in the composer's **+**: **Send coins** and **Share my wallet address**, and a wallet icon beside Stickers opens a drawer with your balances, what the two of you have sent each other, your friend's unpaid requests with **Pay**, and **Send**, **Request** and **My address**. Messages about money are drawn as cards: an ask for an address, an address, a payment (marked sent only once the chain shows it), and a request that is paid with one press and marked **Paid** afterwards.

It works with wallets you already have, connected over WalletConnect: MetaMask, Coinbase Wallet, Phantom, Trust Wallet, Rainbow, Ledger Live and others. It sends MON and USDC on Monad, the network Uplink runs on, and nothing else. USDC is always named "USDC on Monad", because USDC sent on any other network never arrives as USDC on Monad; a **How to receive** page explains this. Your wallet asks you to approve every transfer, and a transfer once sent cannot be taken back by anyone.

There is also the **Uplink wallet**, made from your account's own recovery words, with nothing to install, which carries MON and Stardust on Monad's test network and signs for the VPN. It, and moving Stardust between the app and the chain, are covered in the chapter on the wallet, Stardust and the VPN.

#### Claude in a circle

Claude is not in the Marketplace, but it plugs into a circle the same way: **Circle settings › Plugins › Claude**, set up by an owner or admin with an Anthropic API key that stays in that device's keychain. Members then write *@Claude* in a space and get an answer in a thread, from a member of its own with an AI tag. The chapter on blends and Claude explains it fully, including the permission **Ask Claude** that every role has by default, and the owner-only commands for fixing code from chat.

#### Plugins and the App Store build

The iPhone build that goes through the App Store leaves some things out to keep to Apple's rules: plugins from other developers, Claude in circles, and anything to do with Stardust. The built-in plugins that make sense on an iPhone are there.

### 20. Building a plugin

You do not have to be a programmer to write a plugin for Uplink, and that is not an accident. A plugin from another developer is not code. It is one small file that describes what to look for in a text and what to do with it, and the app follows the description. Nothing in the file runs. That single decision explains almost every rule in this chapter: because a plugin is a description and not a program, the app can check everything it says before letting it near your texts, show you exactly what it will do in words it writes itself, and guarantee that it can never reach the internet, hang your phone or read what it should not.

This chapter walks through what a plugin can do, the shape of the file, how it finds words, how you try it on your own device, and how it reaches the Marketplace. It finishes with a complete plugin built from scratch.

#### What a plugin can and cannot do

A plugin can:

- **Tag texts by their words.** *your bill is ready*, *amount due $45.20*, a tracking number. A tag can keep what it found, such as the amount.
- **Give texts a tab of their own** beside Messages and Codes, or a **kind** in the list's filter that people show or hide.
- **Draw its texts' rows**: a value large on the row (the amount, a tracking number), a short caption explaining why it is there, a face with a letter and a colour, and a button at the row's end.
- **Add buttons**: lines in a conversation's menu in the list, one button in a conversation's header, lines in a message's menu. A button can show a few words, copy text, write a reply for you to send, mark the conversation read, move it to one of the plugin's tabs or back to Messages, or open the plugin's own web page.
- **Act as texts arrive**: mark texts in its own tabs and kinds as read, or take their notification away, but only behind a switch in its settings that starts off.
- **Have settings of its own**: switches, choices, and words the person types, shown on its page in Plugins.

It cannot:

- Reach the internet, run code, or use regular expressions.
- See your contacts' texts, group texts, texts sent with Uplink's encryption, your own messages, chats on other networks, or circles and spaces.
- Act on a text with a sign-in code in it. It can tag one, but never sort it, mark it read or silence it.
- Change what a message says, or what a conversation is called. A row always keeps the conversation's own name; otherwise anyone who texted you could choose the name their conversation shows.
- Draw anything of its own beyond the four places it is given.
- Work for a whole circle, or run while the app is closed.

##### Where it runs

On an **Android phone**, everything works, as texts arrive. On a **computer paired with an Android phone**, a plugin added on the computer sorts the phone's texts there too, though marking read and silencing as texts come happen only on the phone. A Mac or Windows PC on its own has no texts, so a plugin does nothing there. Plugins from other developers are not on **iPhone** at all, though Developer mode can load your own there so you can try it with **Try it**.

#### The file

A plugin is one file named after its id, such as *mybills.uplinkplugin*. Inside it is JSON in a format called *ghost-plugin/1*: one object holding the plugin's name and description, its icon, what it may do, its settings and its rules. It may be at most 256 KB and nested at most 8 levels deep. Any key the format does not know is an error, anywhere in the file, so a reviewer always sees everything a plugin holds.

The fields at the top level:

| Field | What it is | Rules |
|---|---|---|
| format | The format | Exactly *ghost-plugin/1*. |
| id | Your plugin's id | 3 to 24 lower-case letters and digits, starting with a letter. |
| version | This version, like 1.0.0 | Three whole numbers with dots. 1.10.0 is newer than 1.9.0. |
| name | What it is called | 1 to 32 characters, one line, not a built-in plugin's. |
| tagline | The short line under its name | 1 to 60 characters. |
| description | What it does, on its page | Up to 1,500 characters; line breaks allowed. |
| icon | Its picture | A square PNG in base64. Needed only to submit. |
| symbol | A plain icon for rows and its tile | One of the app's icon names. |
| hue | Its colour | One of sixteen: amber, blue, coral, cyan, green, indigo, lime, magenta, mint, orange, purple, red, rose, slate, yellow, graphite. |
| shelf | Its Marketplace category | organise, safety, messages or tools. |
| labels | Its tags in the Marketplace | 1 to 4 of sixteen, such as bills, money, deliveries, travel. |
| permissions | What it may do beyond reading texts | Exactly the ones its rules use. |
| links | The one web page its buttons may open | 0 or 1 https address. |
| developer | Your username | Needed to submit; the form fills it in. |
| support | Where people get help | An https address or an email. Needed to submit. |
| whatsNew | What this version changed | Up to 500 characters. |
| minApp | The oldest Uplink it works in | A version. |
| settings | Its own settings | Up to 24. |
| rules | What it does | tags, sections, actions and incoming. |

A few of these deserve a word.

**Ids and names are protected.** An id cannot be one the app keeps for itself (codes, spam, kinds, translate, and so on), nor contain *uplink*, *ghost* or *gogho*. A name cannot be a built-in plugin's, compared after folding look-alike letters, so *Сodes* spelled with a Cyrillic С is still Codes. Inside the app, your plugin's id gets an *x* in front (Bills becomes *xbills*), and no built-in plugin's id starts with x, so the two can never be mixed up.

**Words are kept clean.** Every string in a plugin has no space at its start or end, is one line (only the description, whatsNew and settings' hints may have line breaks), and holds nothing invisible: no control characters, zero-width spaces, direction marks, private-use characters or blank-looking letters. That is what stops a plugin smuggling in a fake company logo or a name that looks empty.

**Web addresses are narrow.** A plugin's link is https, with no user name, port, # part or braces, never an IP address or a local name, and never one of Uplink's own domains. A query is allowed, but it is fixed: nothing from a text is ever put into an address.

#### Rules: tags, sections, actions and incoming

A plugin's rules have four parts, each optional, though it needs at least one tag rule or one section.

##### Tags

A tag rule gives a text a tag when its words match. Several rules may give the same tag, as different ways to earn it. A rule has:

- **any**: up to 30 phrases, of which at least **atLeast** (1 to 5, default 1) must match;
- **all**: up to 8 phrases that must all match;
- **none**: up to 20 phrases none of which may match;
- **wordsFrom**: the key of a words setting, whose entries join *any* as plain phrases;
- **when**: a condition, such as *untagged: paid*;
- **detail**: what the tag keeps. Either fixed words of your own, *from: token* (what the first token in the matching phrase found), or *from: match* (the whole of what the phrase matched).

Rules run in the order written. For each text, a rule is passed over if its condition does not hold with the tags given so far, if too few of its phrases match, or if an *all* phrase is missing or a *none* phrase is present. Otherwise the text gets the tag, with its detail. Whenever one of the plugin's settings changes, every conversation's tags are worked out again.

*atLeast* lets you demand more than one sign. A rule tagging *school* with any of *school*, *pupils*, *uniform*, *half term* and atLeast 2 tags *Half term starts Monday: uniform list attached* (two match) but not *School's out!* (one).

##### Sections: tabs and kinds

A section takes the conversations whose last text from the other person meets its **takes** condition. A **tab** is a tab of its own in the list; by default its conversations leave Messages for it (set *leavesMain* to false to keep them in both). A **kind** is a line in the list's filter, shown or hidden like the built-in kinds, and starts shown. A plugin may have up to 4 sections. Each needs a key, a label of up to 24 characters, an icon, and *takes*, which must use *tagged* or *from*.

A section's **row** decides how its conversations look in the list: a **value** (up to 24 characters, large where the last words would be), a **caption** (up to 60, a quiet line saying why it is here), a **face** (a letter on a colour, in place of the sender's picture), and an **end**, **word** or **tap** naming one of its actions. Value and caption are templates: *{tag:bill}* becomes whatever the *bill* tag kept, such as *$45.20*. A row's tap can only copy: tapping what looks like a conversation must never open a page or write anything.

Remember that built-in plugins sort first. Codes, the spam filter and the kinds of Kinds of text are asked before any developer's plugin, and Kinds of text's Payment reminders and Deliveries & tracking take most bill and parcel texts. Your plugin still tags them, but its tab only gets them where the person switches that kind off. Try it tells you when this happens, and every plugin page with tabs or kinds tells the person adding it.

##### Actions: buttons and menu lines

An action has an id, a label of up to 32 characters, an icon, one to four **slots**, an optional **when**, and what it does (**do**).

| Slot | Where it shows |
|---|---|
| row | On its sections' rows, where a row names it. |
| list.conversation.menu | A line in a conversation's menu in the list. At most 3. |
| conversation.header | A button in a texts conversation's header. At most 1. |
| conversation.message.menu | A line in a message's menu. At most 3. |

| do | What it does | Needs |
|---|---|---|
| say | Shows some words for a moment. | nothing |
| copy | Copies text (a template) to the clipboard. | copy |
| write | Writes text in the conversation's box for you to send or not. | write |
| markread | Marks the conversation read. | markread |
| move | Moves the conversation to one of its tabs, or back to Messages. | move |
| link | Opens the plugin's one web page. | links |

Only a copy's text may hold placeholders. Labels, *say* words and the words a *write* button writes have no braces at all, so a stranger's words never reach the app's menus, and the reply a button writes is exactly the reply the reviewer read. Buttons are also kept from running away: words are shown at most once every second and a half, and copying at most ten times a minute.

##### Incoming: acting as texts arrive

An incoming rule marks a text read or takes its notification away as it comes: *in* names one of the plugin's sections, *do* is *markread*, *mute* or both, and *setting* names the switch that turns it on. That switch must start off, so nothing is ever marked read or silenced until the person chooses it. It runs on the phone, while the app is open, after Android has shown the notification, which it then removes. It never acts on a text with a sign-in code in it, and if anything in the conversation's notification is a text it would not have handled itself (a bank's alert unread under a receipt, say), it leaves the whole thing alone.

Two combinations are forbidden outright. A plugin with an incoming rule cannot use *from* anywhere, because nobody could judge a rule that silences texts from numbers they do not know. And a plugin with a link button cannot use *from* anywhere either, because which texts offer the link would then tell the web page which numbers had written to you.

##### Conditions

A condition (a rule's *when*, or a section's *takes*) holds when all of its keys hold: **from** (the sender is one of up to 50 numbers or names, compared by digits alone for numbers), **tagged** and **untagged** (the text has all, or none, of some of the plugin's own tags), **setting** (a switch is on, or a choice has a given value), and for actions only, **section** (the conversation is in a given section, or *main* for Messages). There is no condition on groups, because a plugin never sees one.

#### Phrases and tokens

This is the heart of a plugin, and the reason it never needs regular expressions. A **phrase** is plain words, up to 120 characters, with **tokens** in braces where something varies. *your code is {digits:4-8}* matches *Your code is 123456.* and finds *123456*.

| Token | Matches | Example |
|---|---|---|
| {digits:N-M} | A run of N to M digits, not part of a longer run | your code is {digits:4-8} |
| {number} | A number such as 1,234 or 12.5 | order {number} |
| {amount} | A number with a currency sign or code: $45.20, 45,00 EUR, £30 | amount due {amount} |
| {code:N-M} | A word of letters and digits with at least one digit | code {code:4-8} |
| {word} | One word | {word} delivery |
| {words:N-M} | 0 to 4 words between two plain parts | your {words:0-3} has shipped |
| {url} | A web address | track {url} |
| {email} | An email address | from {email} |
| {phone} | A phone number of 7 to 15 digits | {phone} |
| {date} | A date: 12/03/2026, March 5th, 5 jan | on {date} |
| {time} | A time: 3pm, 10:30 a.m., 14:05 | at {time} |

Matching follows a few sensible rules. Words match whole: *bill* finds *Your bill is ready* but not *Your billing statement*. Case does not matter, accents included. Curly quotes, odd dashes and unusual spaces are straightened in both the text and the phrase first, so *don't forget* finds *Don’t forget* typed on a phone. A run of spaces in a phrase matches any run of space in the text, line breaks included. Everything else is matched as itself; a full stop is a full stop, never "any character". Only the first 2,000 characters of a text are read.

A phrase keeps some rules of its own: two tokens need something between them; a token cannot touch a letter or digit (but may touch punctuation, as in *#{digits:4-10}*); *{words}* needs a space on each side; *{url}* must be followed by a space or the end; at most four tokens, with only one *{words}* and one *{url}*; and a phrase with no token needs at least two letters or digits.

##### Why phrases are fast

Each phrase has an **anchor**: its longest run of plain letters and digits, at least three long. The phrase is only tried on texts that contain its anchor, which is how hundreds of phrases stay quick. *your code is {digits:4-8}* is anchored on *your*; *tracking no. {code:8-24}* on *tracking*. A phrase with no such run, like *{phone}* or *at {time}*, is anchorless and must be tried on every text, so a plugin may have only 8 of them. A plugin may have 200 phrases in all, and one device's plugins 1,600 together, with at most 16 plugins.

Even so, the app times every developer's plugin as it reads. A text that takes 20 milliseconds or more is read again; if it is slow twice, that is a strike. Too much reading in any one second is also a strike. Five strikes in ten minutes pause the plugin, and its page says *Paused: it was slowing the app down*, with **Turn it back on**.

##### The person's own words

A *words* setting lets the person type words of their own, a line each or with commas between. A tag rule's *wordsFrom* names it, and each of the first 50 entries becomes a plain phrase in that rule's *any*. Braces in them are plain braces, never tokens, so a person cannot accidentally write a broken phrase.

#### Settings

Settings are shown on the plugin's page in the order written:

| type | Shown as |
|---|---|
| toggle | A switch, with a default |
| choice | A choice of one, from 2 to 8 options |
| words | A field for the person's own words |
| note | A line of words |
| heading | A heading over the next group |

The person's choices are kept if they remove the plugin and are there again if they add it back. A toggle that an incoming rule uses must start off, and is switched off again when the plugin is removed.

#### Permissions

A plugin lists what it may do beyond reading texts, and the list must be exact: every permission a rule uses must be listed, and every one listed must be used. These become the lines people read before adding it, in this order:

| Permission | Needed for | What people see |
|---|---|---|
| (always) | — | Reads texts from numbers not in your contacts |
| sort | any tab or kind | Sorts texts into its own tabs and kinds |
| move | a move button | Moves a conversation when you ask |
| markread | a markread button or incoming rule | Can mark texts as read |
| mute | an incoming rule that silences | Can silence notifications |
| copy | a copy button | Copies to your clipboard when you ask |
| write | a write button | Writes a reply for you to send |
| links | a link button | Opens example.com in your browser |
| (always) | — | Can't reach the internet |

Under these, the sheet lists what the plugin adds: *A Bills tab in the list*, *A kind in the list's filter: Receipts*, *Choices in a message's menu*, and so on. Every line is made by the app from the file. Nothing the developer writes, and nothing the Marketplace's server says, goes into it.

#### Trying it: Developer mode

##### Turning it on

Open **Settings › About** and tap **Version** twelve times in a row (taps more than two seconds apart start again; from the eighth, a note counts down). **Settings › Developer** appears, and on an Android phone **Settings › API** too. The **Developer mode** switch at the top turns it off again; plugins in development stop while it is off and come back when it is on.

##### Loading a plugin

**Settings › Developer › Plugins in development** offers three ways: **Load a plugin from a file** (Android and Mac), **Paste a plugin** (its text, copied from anywhere, on every platform), and **Load a plugin from a link** (https anywhere, or plain http only to the device itself). The usual setup while writing is to serve the folder from your computer and reach it from a phone plugged in by USB:

*Picture of the app: Settings › Developer with a plugin loaded from a link, waiting to be switched on.*

- `python3 -m http.server 8080` in the plugin's folder, then
- `adb reverse tcp:8080 tcp:8080`, and load *http://127.0.0.1:8080/yours.uplinkplugin* on the phone.

On a Mac or PC, load *http://localhost:8080/…* the same way, or on a Mac load the file itself. A loaded plugin gets a row, switched off until you agree to what it can do: the first time you switch it on, the same sheet people see from the Marketplace appears, titled *Switch on Bills?*, with *Not reviewed by anyone: switch this on only if you made it.* While a plugin in development is on, the list of conversations says so in a quiet line, so its rows can never pass for a reviewed plugin's.

*Picture of the app: The sheet made from the plugin's own file, shown before it can do anything.*

##### Try it and the samples

Press the plugin's row for its page. **Try it** runs it on words you type, as if they had come from a number not in your contacts. Nothing is sent, no text has to arrive, and it works on every platform, iPhone included. It tells you the tags given and what each kept, the tab or kind the text goes to, the row's value and caption, the buttons offered in each place, what it would do as the text arrived, how long it took, and whether a built-in plugin would take the text first. **Every switch on** tries it with all its switches on. **Try the samples** runs it on sixteen ready-made texts (a bill, a receipt, a parcel, a sign-in code, a dinner plan, a scam, a political text and more) and lists what it made of each. A good plugin leaves the dinner plan and the sign-in code untouched.

*Picture of the app: Try it runs the plugin on words you type, with no text needing to arrive.*

##### Reload, problems and warnings

**Reload** fetches it again from where it came. A copy with problems never replaces one that works; the last good copy keeps running. A copy whose id changed is refused. A copy that can do more than you agreed to is switched off until you agree again.

The page lists **Problems**, each with a code, its place in the file (*rules.tags[0].any[2]*) and what is wrong in words, and **Lately**, what it ran into while running. Errors stop a plugin loading. Warnings do not, but reviewers see them: *broad_phrase* (a phrase of one short word, which matches far more than you mean), *description_link*, *unused_tag*, and *opens_links*.

From a computer, with **Settings › API › Serve the API** on, a script can load, check and remove plugins in development through the app's API (*plugins.devInstall*, *filters.classify*, *plugins.devRemove*). A plugin loaded that way is never switched on unseen: the phone has to have agreed to everything it can do already, and it says when one was loaded.

#### Submitting it to the Marketplace

When it works, send it from **Settings › Plugins › Submit a plugin**. You need a username claimed at least a week ago (*A username can submit plugins a week after it's claimed*), your own Uplink identity on the device you send from, the app on Uplink's own server, and not an iPhone.

Load your plugin into the form first; everything else is filled in from the file, and you can change any of it there: the **icon** (any picture; a square 256-pixel PNG is made from its middle), name, short line, description, category, colour, tags, version, what is new, a help link or email, up to four **screenshots** (or **Add a picture of the samples**, which draws the list's rows for the sample texts your plugin sorts, so nothing real is shown), **List it once it's approved**, notes for the reviewer, and the switch *I made this plugin, and it follows the Marketplace guidelines*. The form checks with the Marketplace as you go, so an id another developer has, or a version not newer than the listed one, shows up before you have filled in the rest. **Send for review** opens **My submissions** with the new one marked.

##### Review

A person at Uplink reviews it in the same app you have. In front of them: what it can do, in the lines people will see; **Look closely**, which gathers every rule that acts on texts, every number it names, every reply it writes, its link and every anchorless phrase, so none can hide among two hundred phrases; checks that the file is the very one the Marketplace holds; Try it on the samples and their own texts; the whole file, with what changed since your last version; and your listing. Then **Approve and list**, **Ask for changes** or **Reject**, the last two always with a note.

**My submissions** shows where each version stands: *Waiting for review*, *In review*, *Changes asked for*, *Approved* (listed or not), *Not accepted*, *Withdrawn*, *Replaced by a newer version*. The app tells you once when one changes. **Submit a new version** reopens the form with your listing's words kept. **Take it off the Marketplace** unlists it: people who have it keep it, nobody new can add it.

*Picture of the app: My submissions shows each version you sent and where its review stands.*

##### What "Reviewed" means

Approving a plugin is a signature, made on the reviewer's own device, over exactly that file: its id, its version and its SHA-256 hash. Every Uplink app carries the reviewer's key and checks that signature when the plugin is added and every time the app starts. So no server, Uplink's included, can pass off a changed file, or one nobody reviewed, as reviewed. A change of one character is a new file and needs a new review. That is also why the app sends a plugin in one fixed form, keys sorted and nothing spare, so one hash names exactly one file.

*Reviewed* says that a person read that file and its listing and found it does what it says within the guidelines. It says nothing about who you are.

##### The guidelines

What gets a plugin listed: it does what it says and nothing else; its phrases are precise; anything that marks texts read or silences them is clearly worded behind its switch; its help link works; its screenshots show it as it is, with made-up texts; its words are plain, with no web addresses in the description and no promises it cannot keep.

What keeps one out: another company's name, logo or marks anywhere, including your username and help address (a plugin that sorts a bank's texts can say "bank", not the bank's name); looking like Uplink or a built-in plugin; screenshots with real people's messages, names or numbers; links to anything but your own pages; anything hateful, sexual or harassing; replies that are not plain and polite.

Anyone can report a plugin from its page, and every report is read by a person. A version that should never have been approved can be withdrawn by review, which switches it off on every device that has it, with the reason shown. Blocking a developer stops them submitting and may take their plugins down.

#### A worked example: Bills

Let us build the example plugin the docs ship with, Bills, piece by piece, to see the parts fit together. Its aim: texts from companies about a bill go to a **Bills** tab with the amount large on the row and a press to copy it, while receipts for payments become a kind in the filter that can be marked read automatically.

**The header.** `"format": "ghost-plugin/1"`, `"id": "mybills"` (the examples' own ids, bills and parcels, cannot be submitted), `"version": "1.0.0"`, `"name": "Bills"`, a tagline, a description, `"symbol": "calculator"`, `"hue": "amber"`, `"shelf": "organise"`, `"labels": ["bills", "money", "sorting"]`.

**Permissions.** It will sort (a tab and a kind), copy (the amount) and markread (receipts as they come), so `"permissions": ["sort", "copy", "markread"]`. No more, no fewer.

**Settings.** Two. A toggle `autoread`, *Mark receipts as read*, which must start `false` because an incoming rule will use it. And a words setting `extra`, *More words for bills*, with the placeholder *council tax, water rates*, for bills the built-in phrases miss.

**Tags.** The first rule gives `bill` when any of *your bill is ready*, *your statement is ready*, *amount due {amount}*, *amount due: {amount}*, *payment of {amount} is due* or *minimum payment due* matches, plus the person's own words from `extra`, and keeps the first token's find: `"detail": {"from": "token"}`. So *Amount due: $45.20 by 3 Dec* is tagged `bill` with *$45.20*. Note the two forms of *amount due*: a phrase without the colon does not match text with one. The second rule gives `paid` for *payment received*, *thank you for your payment*, *payment of {amount} received* or *we've received your payment*.

**Sections.** A tab `bills`, labelled *Bills*, that takes texts tagged `bill` and untagged `paid` (a receipt mentioning the bill should not land in Bills), with the row `{"value": "{tag:bill}", "caption": "A bill", "end": "copyamount"}`. And a kind `receipts`, labelled *Receipts*, that takes texts tagged `paid`.

**Actions.** One: `copyamount`, *Copy the amount*, in the slots `row`, `list.conversation.menu` and `conversation.message.menu`, only when tagged `bill`, doing `copy` with the text `{tag:bill}` and saying *Amount copied*.

**Incoming.** One: `{"in": "receipts", "do": ["markread"], "setting": "autoread"}`.

Load it, open Try it, and type *Your bill is ready. Amount due: $45.20 by 3 Dec.* It answers that Bills tags the text `bill` with *$45.20*, puts it in the Bills tab with *$45.20* on the row, and offers Copy the amount. It also adds, on most phones: *In this app, Kinds of text › Payment reminders takes this text first.* That is built-in plugins sorting first, and it is the moment most first-time plugin writers learn about it. Switch off Payment reminders in Kinds of text's settings, and a real bill text now lands in your Bills tab, its row reading *$45.20 · A bill* under the sender's own name.

From here, the path is the same for any plugin: change a phrase, save, press **Reload**, try again, run the samples, and when the dinner plan and the sign-in code come out untouched, submit it.

> **Tip.** The complete example files, Bills and Parcels, are on the docs site at satellite.im/docs/examples, and Developer mode can load them straight from there. Parcels shows the features Bills does not: words between words, tracking codes, a choice setting, a reply to send, a link, moving a conversation back to Messages, and silencing behind a switch.

## Part Six: Your look and Stardust

An app you open a hundred times a day ought to look the way you want it to. This part covers both sides of that. The first chapter is the app's own appearance: its two looks, light and dark, colours, the size of the words, a font made for reading, and the ways to go further with a look of your own or a stylesheet. The second is how you look to other people: Stardust, Uplink's own points, the badges beside some names, and the shop where Stardust buys the nameplates, borders, frames and effects that follow you through every circle you are in.

### 21. Appearance

Everything about how the app itself is drawn lives in one place: **Settings › Appearance**. That page holds the look, light or dark, the colour of your bubbles, the size of the words and the font. Under it, in the same folded group, are Language, Chat background, Emoji, Effects and Sounds. This chapter goes through them in the order you meet them. As everywhere in Settings, the search box at the top finds any of these choices by name, so you never need to remember where one lives.

One thing to know before you start: nearly everything here is kept on the device you set it on. Your phone can be in Lamplight while your computer is in Sharp. The exceptions are said as they come: what your profile wears follows your account, and a chat background can be shared with the people in that chat.

#### The two looks

A look is the whole character of the app: the shapes of its cards and buttons, its corners, its type, and its palette. Uplink has two.

- **Uplink** is the app's own look, the one it opens in. In its dark half it is drawn in what the team calls Graphite (more on that below). In its light half it is an off-white page with soft cards.
- **Sharp** is the same app with square corners, tighter edges and a more technical feel. Some people find it easier to scan.

Tap one to use it. Each brings its own colour for your bubbles, which you can still change.

*Picture of the app: Settings › Appearance: the two looks, the theme, and the look's texture packs.*

If you have used Uplink for a while you may remember two more, Dial-Up and Runestone. Both were retired in 0.13.11. A device that was set to either one opens in Uplink now, and nothing else about it changes. Runestone's downloadable resource packs went with it, so the app no longer fetches anything from outside to draw itself.

##### Theme: light, dark or the system's

Both looks have a light and a dark half. **Theme** chooses between them: **System** follows your phone or computer (and changes with it at sunset, if your device does), **Light** always draws the light half, and **Dark** always the dark one.

##### Graphite

Since 0.13.10, Uplink's dark half is not black but a soft graphite. Each part of the window is its own shade, so the app reads as layers rather than one flat sheet:

| Part | Shade |
|---|---|
| The open page, where a chat is | a graphite grey, #141414 |
| Cards and fields | a step lighter, #1E1E1E |
| The side list of conversations | darker, #0E0E0E |
| The rail of circles at the far edge | nearly black, #080808 |

A hairline separates the rail from the list. Conversation rows have no dividers between them: a row you point at, or the one open, becomes a card with soft corners, and the open one carries a bar in the look's ink colour. On Android, the bar at the top with the time and the battery is one colour with the page, so nothing splits the screen under it.

The light half is a quiet off-white (#F8F8F8) with the same arrangement of tones.

> **Note.** A call is the one place that ignores all of this. Whatever look you use, a call's own page is black, so faces and video stand out the way they would on a television. A chat beside the call keeps your look.

##### Textures

Under the looks, **Textures** lists the packs of the look you are using. A pack is a different set of colours drawn on the same shapes. The first row is always the look as it comes.

Uplink has two packs:

- **Mist**: a pale aqua page with deep teal ink, always light.
- **Lamplight**: warm words on a brown-black page, made for reading late, always dark.

A look remembers its pack. Choose Sharp, come back to Uplink, and it is still in Lamplight if that is where you left it. Sharp has no packs yet.

#### Your bubbles

**Bubbles** sets the colour of the messages you send. Each look and pack comes with one, but you can pick another from the palette. The colour also tints Send and anything that is chosen, so the app feels like yours.

Other people's bubbles are drawn in the look's surface colour, so they are always easy to tell from yours.

#### Text: size and font

##### Text size

**Text size** scales every word in the app, not only messages: names, settings, buttons, menus and the composer. It runs from 80% to 150% in steps of 5. The app is laid out to hold together at every step, and call tiles, nameplates and the members list follow it too. If you need words larger than 150%, your device's own text-size setting adds to this one.

##### The Readable font

Under **Text**, **Font** can be set to **Readable**. That draws everything in Atkinson Hyperlegible Next, a typeface designed so that no two letters are easily confused: capital I, small l and the digit 1 all look different, as do O and 0, and b and d are not mirror images of each other. Many people with dyslexia or low vision find it easier to read, and plenty of others simply prefer it.

Readable replaces the look's own font everywhere, including in a look you made yourself. Code in messages, written between backticks, keeps its fixed-width font so columns still line up.

*Picture of the app: The Readable font and the text size, which scales every word in the app.*

#### Making a look of your own

If neither look suits you, make one. Tap **Make your own look** and choose four colours:

| Colour | What it paints |
|---|---|
| Background | the page behind everything |
| Surface | cards, fields and other people's bubbles |
| Text | the words |
| Accent | your bubbles, Send, and whatever is chosen |

Choose **Light** or **Dark** as well. A look you make is always drawn that way, whatever your device is set to. The preview at the top changes as you go. Give it a name and tap **Keep it and use it**. The app works out every other shade (pressed buttons, dividers, faint text, hover states) from your four colours.

There is one rule: the app won't keep a look whose words can't be read on its background or its surface. If you pick pale grey text on a white page, it tells you, and asks for a darker or lighter text colour. This is not fussiness. A look that can't be read can't be fixed either, because you would not be able to read the button that changes it.

Your looks sit after the app's own in the row of looks. Tap one to use it. Tap the one in use to **Edit** it, **Copy its code to share**, or **Remove** it.

*Picture of the app: Four colours and light or dark make a whole look; the app works out every other shade.*

##### Sharing a look as a code

A look travels as a short code that starts `GT1`, something like `GT1ARAUGBwiK-bq8Hqi90R1c2s`. Copy it from the look's menu and send it to anyone.

To use one someone sent you, copy the code, or the whole message it is in, and tap **Paste a look's code**. You see the look first and can change it before you keep it.

A code holds four colours, light or dark, and a name. Nothing else. It cannot run anything or change anything but colours, so taking a code from a stranger is safe. A code that isn't a look, or whose words couldn't be read, is turned away.

##### Sharing a look as a file

A look can also be saved as a file ending in `.uplinklook`, and opened from one. A look file holds more than a code: as well as the four colours, light or dark and the name, it carries the font (so a look can insist on Readable) and any custom CSS you were using beside it.

Look files are plain text in a format anyone can read and edit by hand, which makes them good for keeping looks in a folder, sharing them on a forum, or tweaking a colour without the app. When one is opened, every part is checked strictly: colours must be proper colours, the font must be one the app has (one that only a newer version knows is passed over, and the app says so), and the CSS is taken as text only and checked line by line before it is used, as described next. Files from older builds, ending `.ghostlook`, still open.

#### Custom CSS

For people who want to go further than four colours, **Settings › Appearance › Custom CSS** takes a stylesheet of your own and lays it over the look in use. A switch turns it on and off without losing what you wrote.

It helps to know how this works, because it is not a web page. Uplink is drawn by widgets that read named values, the same custom properties its own stylesheets set: things like `--app-accent` for the accent colour or `--glacier-radius-md` for the size of a medium corner. So the CSS that does anything here is rules that set those properties, for example:

- `:root { --app-accent: #ff5c8a; --glacier-radius-md: 2px; }` gives you pink accents and nearly square corners.
- `:root[data-theme='dark'] { --app-paper: #101418; }` changes the page colour in the dark half only.

Ordinary CSS that does not set one of these values (`color: red`, a rule about `button` or `div > p`, an `@media` block) is read by nothing. The editor says which rules were not used and why, rather than silently ignoring them.

What you write is put above the app's own rules, as your own stylesheet should be. Two safeguards keep you out of trouble:

- Each value is tried on the light page and the dark page before it is used. A value the app can't read as what it expects (a word where a colour is needed, a colour where a length is) is left out and named.
- Text that would no longer be readable on the page is left out the same way. The switch that turns custom CSS off can therefore always be seen.

The editor holds up to 20,000 characters and 400 declarations, which is far more than anyone needs to restyle the whole app.

*Picture of the app: Custom CSS sets the app's own named values, and says which rules it left out and why.*

#### Profile picture borders by messages

One switch on the Appearance page concerns what other people wear rather than your look. In a space's chat, each message has the sender's picture beside it, and many people wear a border round their picture (see the next chapter). Those borders show all the time by default. Turn **Profile picture borders** off to see one only while your pointer is over that picture. On a phone, borders are not drawn by messages in a chat at all, to keep things calm on a small screen.

#### Language

**Settings › Language** sets the language the app speaks. **Automatic** follows your device's language where the app has it, and English otherwise. You can also choose one yourself. The change takes effect at once, on every page.

Uplink speaks twenty-eight languages: English, Arabic, Bengali, Chinese (Simplified), Dutch, French, German, Greek, Hebrew, Hindi, Indonesian, Italian, Japanese, Korean, Marathi, Persian, Polish, Portuguese, Russian, Spanish, Swahili, Tamil, Telugu, Thai, Turkish, Ukrainian, Urdu and Vietnamese.

A few things stay as they are whatever you choose. Words the app puts together as it goes, such as a name, a count or a date, may stay in English where they have not yet been translated, and so may very new features. Only what you see changes: messages, names, and everything sent to other people are left exactly as they were written.

*Picture of the app: Settings › Language: Automatic, or any of twenty-eight languages.*

##### Right to left

In Arabic, Hebrew, Persian and Urdu the whole app is mirrored. The rail of circles moves to the right edge, the list sits beside it, back arrows point the other way, and swipes, drag handles and menus follow the reading direction. Messages from you sit on the left. A message written in a left-to-right language keeps its own direction inside a mirrored app, so a quote in English still reads correctly in the middle of a Hebrew conversation.

A few things deliberately do not mirror: a safety number's digits always read left to right, because they must be compared digit for digit with someone using the app in another language.

#### Chat background

**Chat background** puts a picture or pattern behind your conversations. You can set one for every chat at once here, or a different one for a single chat from that chat's settings.

A single chat's background can be shared. If everyone in a conversation uses Uplink, setting a background there offers to set it for them too, so you all see the same wall behind your messages. People who do not use Uplink see nothing of it.

#### Emoji

**Emoji** sets the style emoji are drawn in. The choices are **This phone's** (or this computer's: whatever your system draws), **Noto** (Google's), **Twemoji** (the set Twitter made), **OpenMoji** (an open, hand-drawn set) and **Outline**, a single-colour line style that sits quietly in text.

The style is yours alone. Someone else sees your emoji in whatever style they chose. A message of one to three emoji and nothing else is shown much larger, about four to five times the size of text, in every style.

The same page holds the switch for emoticons: faces typed as letters, like `:D`, `:P`, `;)` or `<3`, turn into emoji as you type the space after them. It is on by default and never touches links, times, code, words that happen to contain the letters, or pasted text.

#### Effects

Messages can set off full-screen effects over a conversation: balloons, confetti, fireworks, lasers, love hearts, snow, a spotlight and more. There are twenty, drawn from those iPhones, Google Messages and Uplink itself use. They are set off three ways:

- by a phrase in a message, matched as whole words: "happy birthday", "congratulations", "good night", "happy new year" and others;
- by a message that is nothing but emoji, with one of the key emoji among them (a balloon, a party popper, a heart);
- by reacting to a message with one of those emoji, which plays the effect for everyone in the chat.

There are also bubble effects, which change how one message arrives rather than painting the screen: **slam**, **loud**, **gentle** and **invisible ink** (which stays blurred until you touch it).

Effects travel as plain words, so they work with people on other apps. When an iPhone sends a message with an effect to a phone that can't play it, it writes "(sent with Lasers)" at the end. Uplink reads that, plays the effect, and hides the note.

**Settings › Effects** turns them off if you would rather have none. Where your device is set to reduce motion, effects are quieter or still.

#### Sounds

Uplink's sounds are one family, called Satellite HUD: seventeen short, quiet tones for a call ringing in and out, muting and unmuting, deafening and undeafening, someone joining, connecting and disconnecting, moving between calls, push to talk on and off, a screen share starting and ending, a new message, a message that failed and a notification.

**Settings › Sounds** keeps it simple:

- a switch for all of them;
- a list where you can play each one to hear it;
- the loudness of the quieter sounds.

By default everything except ringing and a new message plays at a third of full loudness, so the app is heard but never shouts. Some sounds were deliberately removed because nobody needed them: reactions, a copied code, someone leaving, and your computer finding your phone are all silent.

*Picture of the app: Settings › Sounds: one switch, the loudness of the quieter tones, and a list to hear each.*

Ringtones for calls and the sound a text makes on Android are your phone's own, set in its settings.

---

That is the app's own appearance. The next chapter is about how you appear: the Stardust you collect, the badges you may be given, and the pieces you wear.

### 22. Stardust, badges and the shop

Uplink has a small economy of its own. Its unit is **Stardust**: points you are given, earn and spend inside the app. Stardust buys the pieces people wear on their profiles and beside their names (nameplates, borders, frames, effects), and from 0.13.43 it can also buy extra VPN data and be moved out of the app as a token on a blockchain test network.

This chapter covers where Stardust comes from, how to send it, what the badges beside some names mean, everything the shop sells and at what price, how the pieces you buy are worn, and the rules that decide which Stardust can and can't leave the app. The token, the wallet and the VPN have their own chapter in Part Eight. Here we stay inside the app.

> **Note.** Everything in this chapter is missing from the iPhone App Store build. Apple's rules on in-app currencies and digital goods don't allow points like these to be earned, gifted and spent this way without its own payment system. So that build has no Stardust count, no shop and no gifting. Pieces other people wear are still drawn on their profiles there.

#### What Stardust is

Stardust is a number kept for your account by Uplink's relay, the server that carries messages between apps. Your app shows it, but the relay is the one that counts. That matters for two reasons. First, it can't be changed by editing anything on your device. Second, it is the same on every device you use: spend some on your phone and your computer's count goes down too.

Before 30 November 2026, Stardust was called Souls. The rename changed nothing else. Everyone kept what they had, and older messages that say "souls" mean the same thing.

##### Where you see it

On a computer, your count sits in the title bar at the top of the window, beside Share feedback, with a small gold star. On a phone it is in the sidebar. The star twinkles now and then, and again whenever the number goes up. Where your device is set to reduce motion it stays still.

Press the count and a sheet opens over the whole app. It says what Stardust is, shows your count and your badges, and has a button into the shop.

*Picture of the app: The Stardust sheet: your count, your badges, and the way into the shop.*

#### Where Stardust comes from

##### The welcome gift

Everyone new starts with **1,000 Stardust**, given the moment they pick a username. It is described as a "Welcome to Uplink" gift. It is given once per account and once per install, so making a second username on the same phone doesn't give it again. People who were already using Uplink when the gift started in late November didn't receive it.

Since sign-up asks only for a username (no password, no email), this means a new person can open the shop and wear something within a minute of installing the app.

##### Gifts from the Uplink team

The team gives Stardust by hand: a bug bounty for a well-reported bug, thanks for help in the testers' circle, a prize. Each gift arrives with its reason, shown as a line like "40 stardust · Bug bounty". A gift that arrives while your app is closed waits as a card and is shown to you the next time you open it.

This is the main reason Share feedback asks whether to include your username with a bug report. Without it, the team can't pay you.

##### Gift packs

Some gifts are pieces rather than points. The **Alpha cosmetic pack**, first given to alpha testers and since 0.12.82 to everyone, holds three pieces:

- the **Space Station** border for your profile picture,
- the **Space Station** frame round your whole profile card,
- the **Ion Thruster** name effect, a blue plume of exhaust off the end of your name, the letters fading from white to the flame's blue.

A pack arrives with a one-time sheet saying what you got, with a **Customize** button that takes you straight to wearing it. The team can give packs to everyone or to one person, without an app update.

##### Running a relay

People who keep a relay server of their own running, linked into Uplink's network, can be paid in Stardust for it. Open **Settings › Routes › Relay server** and find the section about community relays. It explains how a relay is paid and what its keeper has to set up, lets you claim your own relay (the claim is signed with your account's key, so nobody else can claim it for you), and lists the relays earning now with how each is doing today.

The rules are the relay's to set and can change, and the page always shows the current ones. As built, a relay is checked every ten minutes, and one that answers at least 90% of the day's checks earns a daily amount (20 Stardust by default). There is also a rule for paying by traffic carried. Today the payment is for being up, since that is the part that can be checked honestly from outside. Stardust earned this way is held for 30 days before it counts as fully yours (see "Bound, held and free" below).

#### Sending Stardust to a friend

In a chat with a friend, press **+** beside the composer and choose **Send stardust**. Pick an amount, at most **100** in one go, and add a note of up to 80 characters if you like ("for the pizza"). The app asks you to confirm before anything moves.

The gift appears in the chat as a card. It is drawn as sent only once the relay's receipt agrees that it went through, so a card that says sent really was. Under the card the gift is just words, so a friend on an old build that doesn't know the card sees a plain line: "I sent you 20 stardust."

*Picture of the app: Sending Stardust from the + beside the composer in a friend's chat.*

Stardust can be sent between friends on any of Uplink's relays, which act as one network for this.

#### Badges

A badge is a small mark beside someone's name that the Uplink team gives for a reason. There are six:

| Badge | Given to |
|---|---|
| Uplink team | the people who make Uplink. Its mark is Uplink's own speech-bubble logo. |
| Founder | those here from the very start |
| Bug hunter | people who found and reported bugs |
| Alpha tester | people who tried Uplink before anyone else |
| Helper | people who help others find their way |
| Supporter | people who support Uplink |

Each has its own icon and colour. If you have several, you choose one to show beside your name. If you haven't chosen, your highest is shown. All of them appear on your profile card, and pointing at any badge, anywhere, gives a short tip saying what it is.

*Picture of the app: The six badges the Uplink team gives, each with its own colour.*

Badges are not for sale and can't be earned by spending.

The blue verified mark is a different thing again. It means a person has verified a phone number with Uplink (see the chapter on your profile), and says nothing about who they are beyond that.

#### The shop

The shop is where Stardust turns into things to wear. Open it from your own profile (there is a button for it there), or by pressing your Stardust count and then the shop button in the sheet.

It is laid out like a small marketplace. At the top is a featured piece. Under it are chips, one for each kind of piece and one marked **Yours** for what you already own. Then comes a grid of cards. Every card plays its piece live, as it would look on you, so you are never buying from a still picture. Press a card to see it large, with its price and **Buy**. The button changes with what you own: **Buy** for something new, **Put on** for something you own but aren't wearing, **Worn** for what you have on, and **Level up** for a levelled piece with levels still to buy.

The relay sets the prices and charges them, sells each piece to you once, and keeps the record of what you own. So a purchase is on your account, not your device: sign in somewhere new and everything you bought is there.

*Picture of the app: The shop: chips for each kind and for what is yours, and a price or state on every piece.*

#### The kinds of piece

A profile wears up to one piece of each kind, at the same time:

| Kind | Where it goes |
|---|---|
| Nameplate | a sculpted plate behind your name, with an emblem and an effect of its own |
| Name effect | your name itself, drawn in light, flame, crystal or another effect |
| Profile picture border | a ring round your picture (in the app's code this is called a decoration) |
| Profile frame | a frame round your whole profile card |
| Banner | the wide picture at the top of your profile card |
| Profile effect | an effect that plays over your whole profile card when someone opens it |

##### What is for sale, and what it costs

Most pieces cost **500 Stardust** and are bought once. A few larger pieces cost more and come in levels, each level adding a part.

**Name effects, 500 each.** Twenty-three of them, each drawn by your graphics card as a small shader: Prism, Embers, Nebula, Quantum, Ghost Trail, Gold Drip, Kaleidoscope, Holo Card, Shadow Clones, Spotlight, Hearts, Shards, Blue Flame, God Rays, Rainbow Flame, 1-Bit, Chroma Pulse, Moonlight, Sakura, Crystal, Velvet, Scanner and Demo Plasma. Where your device is set to reduce motion they are drawn still.

**Profile picture borders, 500 each.** Eight: Aurora Ring, Fire Crown, Galaxy Swirl, Glitch, Corona, Saturn, Nebula Ring and Diamond Ring.

**Profile effects, 500 each.** Nine: Aurora, Nebula, Thunderstorm, God Rays, Meteor Shower, Ink Drift, Solar Wind, Fireworks and Love. Each plays when your profile is opened, winds down, rests, and comes back a while later, so it is noticed without being tiring.

**Nameplates.** Four are sold now:

- **Brackets**, 500;
- **Squiggle**, 500;
- **Galaxy**, 5,000, levelled (below);
- **Orbit**, 2,500, levelled.

When nameplates first came in, in 0.13.0, sixty of them were sold at 500 each. Since early December only the ones above are on sale. If you bought one of the other sixty, it is still yours, and you can go on wearing it as long as you like. The team chose to sell fewer, more distinctly Uplink plates rather than a large catalogue.

**Levelled pieces.** These are the showpieces. You buy the first level at the listed price, and each further level in turn:

| Piece | Kind | First level | Level 2 | Level 3 | Level 4 | Level 5 |
|---|---|---|---|---|---|---|
| Galaxy | nameplate | 5,000 | 1,000 | 2,000 | 3,000 | 5,000 |
| Lotus | picture border | 5,000 | 1,000 | 2,000 | 3,000 | 5,000 |
| Star Spine | profile frame | 5,000 | 1,000 | 2,000 | 3,000 | 5,000 |
| Orbit | picture border | 2,500 | 500 | 1,000 | 1,500 | 2,500 |
| Orbit | nameplate | 2,500 | 500 | 1,000 | 1,500 | 2,500 |

So a fully levelled Galaxy plate costs 16,000 Stardust in all, and a fully levelled Orbit plate 8,000.

Each level adds a piece of the same family. The **Galaxy nameplate** begins as a galaxy turning behind your name inside a frame. Level 2 adds silver rails, level 3 a glowing orb at its core, level 4 a pair of wings, and level 5 sparkling stars. In a space's chat, the wings reach toward the sender's picture rather than over the message. The **Lotus** border is built from the same parts round your picture: a silver rail, a core, two pairs of wings opening from under your chin, and stars. The **Star Spine** frame runs a galaxy down the edge of your whole profile card, then adds a galaxy round the card, a core, wings and stars. The **Orbit** set is a lighter take, sold as a border and a plate separately: rails, a core, an orbit circling it, and stars.

Levelled pieces also have choices, made when you wear them:

- the **wings**, from level 3, can be **Prismatic** or **Moonfae**;
- the Galaxy plate's **frame** can be **Uplink** or **Filigree**.

Every nameplate's motion loops in ten seconds, so a members list full of plates moves together in a calm rhythm rather than flickering.

##### Free pieces

Not everything costs Stardust. Some pieces are free to everyone:

- ten ready-made **banners**: Midnight fog, Dial-up dusk, Lamplight, Phosphor grid, Aurora, Paper ghosts, Deep space, Sunset dunes, City rain and Forest mist;
- a banner made from **your own picture**;
- eleven simpler **name effects**: Flame, Galaxy, Gold leaf, Ice, Holographic, Toxic, Sunrise, Ocean, Shimmer, Spectral glow and Rainbow.

Pieces from a pack you don't hold appear in your picker locked, marked as being in the shop or in a pack, so you can see what exists.

#### Wearing what you own: Profile › Look

You don't need the shop to change what you wear. Your profile has a **Look** section.

On a computer it is a panel beside the profile editor. It lists every kind (nameplate, picture border, name effect, banner, profile effect, frame) with the pieces you own under each. Put one on or take it off with a single press, and press a kind's row on the profile page to jump the panel to that kind. A link to the shop appears while anything is still locked.

On a phone, each kind's row opens a page of its own with the same choices.

In each kind, **None** comes first, then your pieces. For a levelled piece there is a panel with **Level up** and the next level's price, and the chips for its choices (wings, frame).

*Picture of the app: Profile › Look: wear a piece, choose its wings and frame, and buy its next level.*

What you wear is kept for your account, not your device. A device you sign in to later, or one that was switched off while you changed, wears the same things as soon as it catches up.

#### Where pieces show

A piece you wear is seen wherever your name and picture are:

- **Nameplates** are drawn behind your name in a circle's members list, over your messages in a space's chat, and on your profile card. In the members list a plate is scaled to the size of the name and never enlarged. Winged plates like Galaxy keep the full line.
- **Name effects** play on your name in chats, member lists and your card.
- **Picture borders** ring your picture beside your messages in a space's chat (all the time by default, or only while pointed at, as the Appearance switch sets; never on a phone), in calls, and on your card.
- **Profile frames, banners and profile effects** are on your profile card, which opens when someone presses your name or picture.

A circle remembers what each member last wore, so your plate and frame are still drawn for you in that circle after you have left a space or moved to another.

Pieces are drawn once and reused, so a busy chat full of nameplates still scrolls smoothly.

#### Yours, coming, locked and held

Since 0.13.52, Stardust is a token on Monad's test network, and the token is the only record of it: your Stardust is what your Uplink wallet holds (see the chapter on the wallet and the VPN). Your account's own wallet links itself, so there is nothing to set up. You see one number, with the rest of your Stardust shown beside it by where it stands:

| Kind | What it is | What it can do |
|---|---|---|
| Yours | in your wallet | spends anywhere in the app, and can be sent to friends |
| Coming | earned, on its way to your wallet | arrives by itself, usually within a minute |
| Locked | the welcome gift and invite rewards until their time is up, or anything kept for you until a wallet is linked | shown with the days left, and becomes yours by itself |
| Held | relay rewards, for their first 30 days | waits, and can be taken back if the earning turns out to be faked |

The welcome 1,000 unlocks once your account and your verified phone number are both 30 days old, and invite rewards once the friend you brought has verified a phone number never used on Uplink before.

The reason for all this is fairness rather than bookkeeping. If a welcome gift were yours the moment you joined, someone could make a thousand accounts and collect a thousand gifts. Because a gift waits for a month-old account and phone, and an invite pays only for a phone number never seen before, farming fresh accounts produces nothing.

Uplink pays every fee on Monad, so you never need MON for Stardust. Each purchase or send is one your wallet signs, for one amount and one purpose, and it is done in about a second.

#### What Stardust buys besides looks

Two more uses arrived in 0.13.43:

- **VPN data.** Uplink's VPN gives 5 GB free each month. More can be bought in packs of 1, 5 or 20 GB at 200 Stardust a GB, at most 100 GB in any 30 days. The app always asks before spending.
- **The token.** Your Stardust is a token in your Uplink wallet on Monad's test network, and anyone can see its mints, spends and sends on Monad's block explorer.

Both are covered in full in the chapter on the wallet, Stardust as a token and the VPN, in Part Eight.

#### Questions people ask

**Can I buy Stardust with money?** Not in the app. Stardust comes from gifts, the welcome, bringing friends and running a relay. Buying VPN data with money is also switched off for now.

**What happens to a piece I bought if it leaves the shop?** It stays yours. The sixty nameplates retired in December are the example: everyone who bought one can still wear it, and it is still drawn for everyone who sees them.

**Do other people need to own a piece to see it on me?** No. Anyone on a build that knows the piece sees it, whether or not they own it. Someone on an older build that doesn't know it yet simply sees your name without it.

**Can I give a piece to a friend?** Not directly. You can send them up to 100 Stardust at a time, and they can buy it themselves.

**Does wearing pieces slow the app down?** Pieces are drawn once and reused, and their motion stops where your device is set to reduce motion. A chat full of nameplates scrolls as smoothly as one without.

**Is anything I wear sent to people outside Uplink?** No. Pieces are drawn only by Uplink, for people using Uplink.

---

The shop is the playful side of Uplink. The next part turns to the serious side: how your messages are sealed, and what you can do to keep your privacy in your own hands.

## Part Seven: Security and privacy

Uplink is built on one promise: the people who run its servers can't read what you say. The next two chapters explain how that promise is kept, and where its edges are. The first is about the locks themselves: how a message is sealed on your device, why a key that leaks tomorrow doesn't open what you said today, what post-quantum means and costs, how circles change their keys, and how to check that the person you are talking to is really them. The second is about everything around the locks: what the relay can still see, how to hide your network address from the people you talk to and from the relay itself, what the app reports about its own use, and what to do if you lose control of a device, from locking the app to starting over with new keys.

Neither chapter needs any knowledge of cryptography. Where a technical name helps you look something up, it is given once.

### 23. How your messages are sealed

When you send a message to a friend on Uplink, it leaves your device already sealed. It crosses the internet, passes through a relay, may wait there for days, and is opened only on your friend's devices. Nobody in between can read it: not the relay, not whoever runs it, not someone who breaks into it, and not someone recording the traffic.

That is what "end to end" means, and it is the foundation of everything in this chapter. But "sealed end to end" on its own leaves important questions open. Sealed with what? What if the key leaks? What about a group? What if a device is stolen? This chapter takes those questions one at a time.

#### A short vocabulary

A few words come up again and again:

- A **key** is a secret number that seals and opens. Uplink uses keys in pairs: a **public** half you can hand to anyone, and a **private** half that never leaves your device. Anyone with your public half can seal something that only your private half can open.
- **Sealing** here always means two things at once: the message is scrambled so only the right key opens it, and it is stamped so any change in transit is detected and the message thrown away.
- A **device** is one install of Uplink: your phone, your laptop, a browser tab. One account can have several, and each has keys of its own.

#### Where your keys come from

When you make an account, Uplink makes twelve **recovery words**. Everything about your account grows from those words. They make your account's own keys, the key your devices use to seal copies to each other, the key to My files, and your account's identity. Write them down and keep them somewhere safe: with them, someone can be you. Without them, and without a password, nobody can bring your account back, not even the Uplink team.

Your account also has an **identity key**, the one that proves to the relay and to everyone you talk to that a message really came from you. It signs things: your vouches, a circle's settings if you own it, the statements that bind a device to your account.

On top of these long-term keys, every device makes short-lived keys of its own, which never leave it and are never made from your words. Those are what give Uplink forward secrecy, described below.

Your account backup, kept by the relay so you can sign in somewhere new with your username and password, is sealed on your device with your password before it is sent. The relay keeps it without being able to open it, and never sees the password.

#### Sealing a message to a friend

When you send a message to a friend, your device does roughly this:

1. It makes a fresh random key for this one message and seals the message with it, using AES-256-GCM, a standard, widely trusted cipher.
2. For each of your friend's devices, it seals that message key again, to the newest short-lived key that device has offered.
3. It does the same for each of your own other devices, so your laptop shows what you sent from your phone.
4. It sends one packet holding the sealed message and the sealed copies of its key.

Each device of your friend finds the entry meant for it, opens the message key with its own short-lived key, and opens the message. If your friend has a phone, a laptop and a tablet, each gets its own entry, and each can open the message without the others.

This "per device" sealing is why a new device doesn't see what was sent before it existed, unless one of your other devices catches it up. It is also why a friend's new device is worth knowing about, as we will see.

##### Who it really came from

How does your friend's device know the message came from you and not from someone pretending? The sealing of each copy mixes in a key that only the two of you can work out, from your two accounts' identity keys. A stranger, or the relay, cannot make a packet that opens as yours. A packet that has been altered in any way fails to open and is dropped.

#### Forward secrecy: why a leak tomorrow doesn't open today

Suppose someone records every packet you send for a year, and then one day gets your recovery words. Could they go back and open everything?

With Uplink, no. This property is called **forward secrecy**, and it comes from the short-lived keys.

Each of your devices makes a new short-lived key, called a **prekey**, every **6 hours** while you are talking. It is random, kept in the device's secret store (the iPhone's or Mac's Keychain, Android's protected vault), never put in your account backup, and impossible to work out from your recovery words. Your devices offer their newest prekey inside every message they send, so friends always have a fresh one to seal to.

The private half of each prekey is deleted **38 days** after it was made. That number is not arbitrary: it is the 7 days in which friends may still seal to it, plus the 30 days the relay may hold a message for someone who is away, plus a day of margin. Once a prekey is gone, nothing sealed to it can ever be opened again, by anyone, with anything. The recovery words don't help, because the prekey was never made from them.

So the recorder with your words, a year later, holds a pile of packets whose keys no longer exist.

The 6-hour cycle also limits a different kind of theft. If someone copies everything on your device at one moment, they hold the prekeys of the last few weeks and can open what was sent to those. But within about 6 hours of you talking again, your device has moved to a new prekey they don't have, and new messages are closed to them. (Before December 2026 the cycle was a day. It was shortened because a copier's window matters.)

> **Note.** Forward secrecy protects messages in transit. It does not protect the history saved on your device: whoever has your unlocked phone can scroll back through your conversations. That is what the app lock in the next chapter is for.

#### Post-quantum encryption

The keys that seal your messages today are agreed using elliptic curves (P-256, if you want the name). Nobody can break them today. But a large enough quantum computer, if one is ever built, could work out keys like these from their public halves. Someone could record your messages now and open them in fifteen years. For most conversations that doesn't matter. For some, it does.

**Post-quantum encryption** closes that door. Alongside P-256, Uplink uses **ML-KEM-768**, the United States' standard for post-quantum key agreement (FIPS 203). Every message key is then agreed both ways at once, and opening a message needs both. That design is deliberate: if ML-KEM ever turned out to have a flaw (it is new), P-256 still protects the message exactly as it does now. You lose nothing by having both.

##### On by default

From 0.13.18, post-quantum is on for everyone unless they choose otherwise. It is the first switch in **Settings › Security**. Pressing the row itself (not the switch) opens **Encryption method**, which sets the two choices side by side, **Standard** and **Post-quantum**, with what each costs. A device that someone deliberately set to Standard in 0.13.17, when post-quantum was first offered and off by default, stays Standard.

A few rules decide when it is used:

- **Either of you is enough.** Messages between you and a friend are post-quantum if either of you has it on, in both directions. So choosing Standard only saves data with friends who also chose Standard.
- **Every device must understand it.** It is used with a friend once all their devices have a version that can open it (0.13.17 or newer). Until then messages go the standard way, and nothing is lost.
- **One of your devices on post-quantum covers all of them.**

*Picture of the app: Encryption method, opened from Settings › Security: post-quantum is on unless you choose Standard.*

##### What it costs

Only with friends it is in use with, and only in data, not in speed:

| Cost | How much |
|---|---|
| Bigger messages | about 1.1 KB more for each device a message is sealed for. A short text to a friend with a phone and a computer grows from about 0.5 KB to 2.7 KB, still far below the 60 KB the relay will carry. |
| Keys offered | a new post-quantum key travels with the prekeys, re-offered a few times a day per friend, about 6 KB a day. |
| Time | a few more milliseconds per device to seal and open, done in the background, so nothing feels slower. |

For a hundred messages a day with one friend, that is a couple of hundred kilobytes a day more. On a phone plan it is invisible.

##### What it covers

- **Covered:** messages with friends and groups of friends, friend requests, the setting up of calls, the copies your devices send each other, and (since 0.13.25) the handing out of circles' keys, which means a circle's chat, its call setup and its files.
- **Not yet:** the live sound and picture of calls, which are sealed by the call itself using DTLS-SRTP, the standard for calls on the web; and texts that go over SMS or LoRa radio, where every byte counts.
- **Who you are** is still proven with P-256. That proof can't open old messages, and no quantum computer exists today to forge it in real time.

#### Circles: a key the members share

A circle can have hundreds or thousands of members. Sealing every message separately for each of their devices would be slow and huge. So a circle works differently: its members share a **circle key**, and messages, polls, call setup and files in the circle are sealed with that.

The interesting part is how that key changes.

##### A new key when someone is removed

When an owner or admin **bans** or **removes** someone, an owner's or admin's device makes a new circle key and hands it to every device still in the circle, each sealed to that device's own key. The person removed is not handed it. From then on, what is said can't be read by them, even with an old or altered copy of the app. What was said before, they may have kept; nothing can take that back.

##### A new key each week

Even without anyone being removed, a circle renews its key. Once the newest key is a week old and something has been said under it, the device of an owner or admin who is online makes a new one. Very large circles renew less often, because handing a key to every device takes time and data: weekly up to 1,000 member devices, every two weeks up to 10,000, and every 30 days beyond that.

Why bother? Because of copied devices again. Each of your devices also keeps a circle **inbox**, a mailbox its new circle keys are delivered to, and it renews that inbox every week too. Together, these mean that a copy someone took of a member's device stops being able to read the circle within about two weeks at most, without anyone having to notice the theft.

Owners and admins can also renew a key at once: **Circle settings › Overview › Encryption › Renew this circle's key**. The app says "Making a new key…" and then confirms. Old messages stay readable to members. Use it after someone leaves on bad terms, or whenever you want to be sure.

*Picture of the app: Circle settings › Overview: owners and admins can give the circle a new key at once.*

Since 0.13.25 new circle keys are handed over with post-quantum protection as well, except to devices on older builds or set to Standard, and in circles above 2,000 member devices, where the larger boxes would cost too much.

##### Files in a circle

A circle's Files space seals each file under its own random key. Since 0.13.25 the list of files, including each file's key and its thumbnail, is sealed under the circle's newest key. So someone removed from a circle can't open files added after they left. While a device is waiting for a new key it may briefly show "Waiting for keys…".

> **Note.** Members on builds from before 0.13.23 don't see newly added files once a circle has started renewing keys. Updating fixes it.

#### Encrypted texts over SMS

Texts sent through your carrier are plain words: the carrier, and anyone with access to its systems, can read them. Uplink can seal them too, with one person at a time, as long as they also use Uplink on Android.

In your conversation with them, open its settings (the cog, or their name) and choose **Encryption**, then **Send my key**. That sends them one text carrying your key. They see it arrive and press **Turn on**. From then on your texts with them are sealed and show a lock, whatever carries them.

Uplink finds out who else has it by sending an invisible hello in a text. If you'd rather it didn't, switch that off in **Settings › Security › Encrypted texts**.

*Picture of the app: Sealing texts with one person starts with a single text carrying your key.*

What this covers is your texts with that one person. Group texts aren't sealed, and nor are pictures and voice messages sent as picture messages (MMS). Your carrier still sees who you text and when; only the words are hidden.

If their texts start arriving unsealed (they removed Uplink, perhaps), the app warns you and offers to turn encryption off. You can turn it off yourself from the same page.

##### The 30-digit safety number

How do you know the key that arrived is really theirs, and not one someone in the middle swapped in? Compare **safety numbers**. Both phones show the same 30 digits, in six groups of five. Hold them side by side, or read them out on a call. If they match, press **They match: mark as verified**. If their key ever changes (a new phone, or someone else), the app tells you, and the verified mark goes.

#### Safety numbers with friends

Friends on Uplink (by username, not by text) have a safety number too, longer because it covers more: **60 digits**, in twelve groups of five. Open your conversation with a friend, its settings, then **Safety number**.

The number is worked out from both of your identity keys, so it is the same on both sides, and different for every pair of people. Compare it in person or on a call. On Android you can also scan the other person's code: a QR code of the number shown under it. A match marks the friend as verified at once. Otherwise mark it by hand once you have compared.

The digits always read left to right, even in Arabic or Hebrew, so two people using the app in different languages can still compare them group by group.

*Picture of the app: A friend's safety number: sixty digits and a code to scan, the same on both phones.*

If your friend's key changes, the verified mark is taken away, and you will want to compare again.

##### When does this matter?

For most friends, never. The relay can't swap keys for messages it can't open, and the sealing already proves who a message came from. But there is one attack no software can rule out alone: someone who controls the relay could, at the moment you first add a friend, hand you a key of their own instead of your friend's and sit in the middle. Comparing safety numbers once, in person or by voice, rules that out for good. If you talk to someone about things that matter, do it once.

#### A friend's new device

An account can have several devices, and a message is sealed to every one of them. So if someone copied your friend's account and signed it in on a device of their own, they would receive your messages too.

To make that visible, when a friend's account gains a device, their conversation says so: "{name}'s account has a new device." Where you have a safety number with them, the line offers **Press to compare the safety number**. It stays quiet for the first day after you become friends and after a restore, so a friend setting up does not trigger a wall of notices, and several new devices in one day fold into one line.

Most of the time it means exactly what it says: they got a new laptop. If they didn't, tell them.

*Picture of the app: When a friend's account gains a device, their conversation says so.*

#### A device that isn't on your list

The same question in reverse: what if someone is using your account on a device you don't know about?

Your account keeps a list of its devices. Every 30 minutes, each of your devices that holds your recovery words compares that list with the devices it actually hears from on your account. If one it doesn't recognise has been active for six hours or more, it warns you:

- a notification on Android;
- a row in **Settings › Me**;
- a section **Not on your list** on your devices page, naming the device, with **It's mine** to clear it.

A computer paired with your phone, and devices you have marked as yours, are never flagged. If you don't recognise one, the next chapter explains what to do: removing a device, and if necessary starting over with new keys.

*Picture of the app: A device using your account that isn't on your list is shown, with It's mine to clear it.*

#### Your phone and your computer

A computer paired with your Android phone (to show your texts on the bigger screen) talks to the phone over its own link. Since 0.13.23 the two agree a fresh key every time they connect, so a recording of one session's traffic can't be opened with what was used in another.

#### Calls

A call's sound and picture are sealed between the devices in it using DTLS-SRTP, the standard every browser uses for calls, with keys agreed fresh for each call. The setting up of a call (who is calling whom, and the details needed to connect) travels as an ordinary sealed message, post-quantum where that is on.

Calls go through the relay's call server by default. It passes the sealed sound and picture along without being able to open them. How calls protect your network address is covered in the next chapter.

#### What isn't covered

It is as important to know where the seal stops:

- **Who talks to whom, and when.** The relay needs to know where to deliver a packet. It sees which devices talk, when and how much, though not what is said. The next chapter covers ways to hide your address from it.
- **Your device, unlocked.** Everything is stored readable on your device so you can read it. Anyone holding it unlocked can too. Use the app lock.
- **Ordinary texts.** Texts and picture messages through your carrier are sealed only with the encrypted-texts feature, and only one to one.
- **Other networks.** Chats from Telegram, Signal, WhatsApp, Matrix, Slack, Discord and the rest that appear in your inbox are sealed as those networks seal them. They go between your device and that network, never through Uplink's relay.
- **Old builds.** A device on a version from before forward secrecy (before 22 November 2026) on an account with newer devices was still sent copies the old way. From 20 December 2026 it stops being sent anything new and must be updated to read again.

---

The seal is strong. The next chapter is about everything around it: what can still be learned from the outside, and the switches that put that in your hands.

### 24. Privacy and staying in control

The last chapter was about the seal on your messages. This one is about everything the seal does not cover, and the choices Uplink gives you over it. Even a perfectly sealed message travels from somewhere, at some time, to someone. Devices get lost and copied. Apps report how they are used. People misbehave. For each of these there is something in the app you can do, and most of it lives in one place: **Settings › Security**.

#### The Security page

Settings › Security is one short page, laid out like a VPN app's. At the top, a shield counts how many protections are on: post-quantum encryption, your IP address masked, your address hidden from your relay, and the app lock. Below it, each protection is a row with a switch:

- **Post-quantum encryption**, on by default (previous chapter).
- **Mask my IP address**.
- **Route through Tor**.
- **Route through another relay**.
- **Lock the app**.

Pressing a row's switch turns it on or off. Pressing the row itself opens a page of its own that explains what it does, what it costs, and its finer choices. Below the switches are **Encrypted texts** (your key for sealing texts, and the hello that finds who has Uplink) and the row **I think a device of mine was copied**, which starts over with new keys.

*Picture of the app: Settings › Security: a shield counting what is on, then a switch for each protection.*

Search at the top of Settings finds all of these by name: type "Tor", "PIN" or "hop" and you land on the right switch.

The rest of this chapter goes through what each protects against, starting with the relay.

#### What the relay sees, and what it doesn't

Uplink's apps reach each other through **relays**, servers that pass sealed packets along and hold them for people who are away. There are twenty official ones around the world acting as one network, and you can run your own (Part Eight). Whichever one you use, here is what it can and can't learn.

The relay **sees**:

- which installs talk to each other, and when, and how much, as any server that passes messages must;
- your device's network address (its IP address), as any server you connect to does, unless you hide it from the relay (below);
- your username, and your account backup, sealed with your password, which it never sees;
- your verified phone number, if you verify one, so it can text you a code. It shows it to nobody unless you choose;
- for a call it carries, the network addresses of the devices in it and how much they send;
- your Stardust and what you own in the shop, because it keeps those for you.

The relay **never sees**: what you write, what you send, your files, your recovery words or your password.

A relay also passes things on for you, so that others see its address rather than yours: the app's usage reports to PostHog (below), the Wallet's lookups on a blockchain's public servers, and the pages and pictures behind link previews. It keeps no copy and no record of who asked.

Usernames are the exception. Whose a username is, your device asks Monad's public server itself, so the relay can't change the answer. That server sees your device's address and a scrambled form of the name, which could be worked out if the name is easy to guess. With **Route through Tor** or the **VPN** on, it sees their address instead of yours; **Route through another relay** doesn't cover this.

Messages for someone who is away are held for up to 30 days, still sealed, then dropped.

#### Your address and the people you talk to

Your IP address says roughly where you are, which internet provider you use, and on a home connection, which house. Other people in a call, or friends connected directly, could learn it. Uplink is built so that, by default, only friends ever can, and you can close even that.

##### Calls

Every call starts through the relay's **call server** (a TURN server, if you know the term). Your device sends the sealed sound and picture there and the relay passes them on. The others in the call see your name and picture, never your address.

Only a friend can ever learn your address. If the relay can't connect you to a friend, and **Direct** is on (it is, unless you switch it off), the call may go straight between your two devices. Then your friend's device learns your network address, as yours learns theirs. Anyone who isn't your friend, such as someone in a circle's voice space or an open space, always reaches you through the relay alone.

To find a direct path, your device asks your relay's own call server for its public address. Nobody else is asked: not Google, not any public server. Earlier versions asked Google's well-known servers, which told Google when you were calling. That stopped in 0.13.15. A call that will only go through the relay asks no one at all.

##### Mask my IP address

**Mask my IP address** closes the last gap. With it on, every call, friends' too, goes through the relay, and Direct links your devices only through link helpers rather than straight. Nobody you talk to learns your network address. The cost is a little more delay on calls with friends, since the sound goes via the relay rather than straight across.

On an iPhone or in a browser, which have no Direct route, the same choice is **Calls with friends** in **Settings › Voice and video**, under **Straight to friends**.

#### Your address and the relay itself

Masking keeps your address from other people. The relay still sees it, because you connect to the relay. Two switches hide it from the relay too, and the **Mask my IP address** page has the same choice as **Hide it from your relay too**. Only one way can be on at a time.

##### Route through another relay

Your connection to your relay goes first through a **second relay**, which passes it on still sealed. The second relay sees your address and that you reached your relay, but never what you say or who you talk to. Your relay sees only the second relay's address.

This is worth it when the second relay is run by someone other than whoever runs yours. The first time, you type the second relay's address on the Mask my IP address page. It must be a relay that allows hops (its keeper switches that on). Only connections to relays go this way.

If you want more, **Two hops** sends you through two other relays in a row, so no single relay sees both your address and where you are going. The switch appears on the same page while you are going through another relay.

*Picture of the app: Hiding your address from your relay as well, through another relay or two.*

##### Route through Tor

**Route through Tor** sends everything Uplink connects to through the Tor network, using Tor built into the app (Arti, the Tor Project's own implementation in Rust). Nothing extra to install. Each service the app talks to gets separate routes through Tor, so no server can link them up and none learns where you are. A relay with an onion address is reached there, so the connection never leaves Tor at all. It also gets past networks that block messengers.

Tor is slower to connect and uses more battery. It isn't available in a browser or on an iPhone; the hop through another relay is.

##### Nothing goes around it

While a way is chosen but not working (Tor still finding its way in, or a second relay that doesn't answer), nothing it would carry goes any other way. The app waits, and says so. This is called failing closed, and it is the whole point: a privacy switch that quietly falls back to the open road when the hidden one is slow protects nobody.

Three things are exceptions, on purpose:

- **Call sound and picture** still go through your relay's call server, which sees your address for a call it carries. Tor can't carry live sound well.
- **Direct is off** while either way is on, so calls with friends also go through the relay.
- **Updates** on a computer are fetched straight from Uplink's server, so they arrive in seconds rather than minutes. They carry nothing about you.

Chats from other networks (Telegram, Signal, WhatsApp, Matrix and the rest) and your phone's own notifications travel as those networks and your device send them.

##### The shield in the title bar

On a Mac or a Windows PC, the title bar at the top of the window has a **shield**. It is green while your address is hidden, and ringed in a warning colour when the relay can't be reached or the app has fallen back to one of your circles' relays. Its tooltip says whether you are masked and which relay you are on.

Press it and it grows to show the relay you are using, its city and its ping, over a panel with **Mask my IP address** and **Route through Tor** as switches, and the map of Uplink's relays. Earlier versions had a separate bubble for the mask and an onion for Tor; since 0.13.38 they are all behind this one shield. Beside it, a globe does the same for the VPN.

*Picture of the app: The shield's panel on a computer: the privacy switches over Uplink's relays and their pings.*

#### Link previews

When a message contains a link, Uplink shows it as a card with the page's title and picture. Fetching that page would normally mean your device asking the site for it, and the site learning your address. Worse, the sender could have made the link themselves, just to see who opened it and from where.

So since 0.13.14, previews are fetched by the relay. The site sees the relay's address, never yours. The relay fetches only public addresses, on the web's ordinary ports, at most 512 KB of page and 8 MB of picture, never SVG, and logs nothing. A relay that doesn't offer this gives no preview, rather than falling back to your device. **Previews for every site** is on by default; turn it off for previews only from a few well-known sites, or none.

#### The VPN, briefly

The VPN (Part Eight) is a different tool for a different job: it makes Uplink's own connections appear to come from another city. It doesn't change what the seal covers, and it doesn't carry other apps. While it is on, Direct is off, and if Tor is on too, Tor goes first.

#### Share usage

Unless you turn it off, the app tells PostHog, an analytics service, how it is used. This is how the team learns what is used, what confuses people, and what breaks. It is worth knowing exactly what goes:

- which buttons you press, by the button's own name ("Send", "Mute"), and which pages you open and for how long;
- actions such as sending a message, starting a call, joining a circle, sharing a screen or syncing a folder;
- when the app is installed, updated, opened (and how long it took to start) and put away, and every few minutes while it is in front or you are in a call, that it is still in use;
- what didn't work: a message that didn't send, a call that couldn't be joined and why, whether notifications were allowed;
- the first time you sent a message, made a friend, were in a call or joined a circle;
- where something goes wrong, the kind of error and the place in the app's code, never its words;
- with each, your device type, its system version, the app's version, its language, the country your device's region is set to (such as US) and its time zone's offset; never your address or where you are;
- all of it under your username, or before you have one, an id made for your device.

What never goes: what you write, your files, your contacts, phone numbers, or anyone else's name or username. A page or button named for a person or a circle is sent as its kind only ("a conversation", "a circle").

Reports wait on your device until they can be sent (the newest few hundred at most), and go through your relay, which passes them on with nothing of your device's. PostHog sees the relay's address, never yours.

Turn it off in **Settings › Privacy › Share usage**. Nothing more is sent, and whatever was waiting is deleted.

#### Blocking, archiving and reporting

##### Blocking

Block someone from your conversation's settings, from their card (press their name or picture), or from Contacts. Blocking a friend ends the friendship: their requests and messages to you are dropped. **Settings › Privacy › Blocked** lists everyone you have blocked, Telegram and Signal people too, and unblocks them.

##### Archiving

Swipe a conversation left to archive it. It leaves your list without being deleted, and comes back if a new message arrives. **Archived** at the foot of your conversations (or Settings › Privacy › Archived) has them all.

##### Reporting

Report someone who sends spam, harasses you, pretends to be someone else, or shares something illegal. Uplink doesn't scan anyone's messages, so a report is the only way the team hears about it.

- A **message**: press and hold it (or right-click it) in a chat with a friend, a group or a space, and choose **Report**.
- A **person**: open their card and choose **Report**. Reporting a person also offers to block them.

Choose why, add a note if you like, and send. Since the server can't read your chats, a message report takes the message and up to five messages either side of it, because you choose to hand them over. The report is sealed on your device so that only Uplink's reviewers can open it. Your username goes with it, so reports can be told apart, but the person you report is never told who reported them. **Settings › Privacy › Reports you've made** lists what you have reported from this device: who, why and when, never the messages.

*Picture of the app: Reporting a message from its menu; the report is sealed so only Uplink's reviewers can open it.*

##### The terms

Using Uplink means agreeing to its terms of use, which are short on purpose. In plain words: no harassment, threats or stalking; no sexual content involving minors and no intimate pictures without consent; no promoting violence or hatred; no spam or scams; no impersonation; nothing illegal. And one rule specific to a calling app: don't use anyone's network address, or anything else you learn through a call, to find, track, attack or overwhelm them.

Every report is looked at within 24 hours. Where someone has broken the terms, their username is taken away and their account closed, and their device may be stopped from reaching the server. You must be at least 13, and old enough to agree to terms where you live.

#### Lock the app

Your conversations are stored on your device so you can read them. The seal protects them on the way, not on your desk. **Lock the app** puts a door in front of them.

Turn it on in Settings › Security and choose a **PIN** of 4 to 8 digits. Where the device has one, you can also unlock with your **fingerprint or face**. The PIN is kept only as a slow, salted hash (Argon2id), never as the digits.

**Lock after** decides how soon the app locks once you leave it: **At once**, after **1 minute**, **5 minutes** or **1 hour**. On a computer, the app counts as away only after it has been behind another window for at least 10 seconds, so switching to check something doesn't lock you out.

Wrong guesses are made slow:

| Wrong tries in a row | Wait before the next try |
|---|---|
| up to 4 | none |
| 5 | 30 seconds |
| 6 | 1 minute |
| 7 | 5 minutes |
| 8 | 15 minutes |
| 9 or more | 1 hour |

*Picture of the app: Lock the app: a PIN, your fingerprint or face, and how soon it locks.*

While locked, notifications hide their words, so a message on your lock screen doesn't give away what the app is hiding. A friend's call can still be answered or declined from the lock screen.

Be clear about what this is: a screen lock. It keeps someone who picks up your unlocked phone or sits at your computer out of the app. It does not encrypt anything under the PIN, and it is not a substitute for your device's own passcode.

#### Devices: signing out and removing

**Settings › Me › Account** lists your devices under **Signed in on these devices**. Remove one you no longer have and it is signed out: a browser within a few minutes, a phone or computer the next time it starts. An iPhone, a computer without a phone, or a browser deletes everything of your account from itself when it is removed. An Android phone, or a computer linked to one, keeps its texts and conversations, since those were never only Uplink's.

**Sign out of this device** turns the device into someone new. Your friends and circles stay with your account and return when you sign in again. On an iPhone or a computer without a phone, you are offered **Sign out and delete everything** too, and a browser always deletes everything.

**Remove everything about me** (Settings › Me) unlinks every account and your number and clears your watch list, on the device and on the server. In the App Store build, **Delete your account** gives up your username and deletes your account and its backup from the server. Messages you sent stay with the people you sent them to.

#### Start over with new keys

Removing a device works when the device is gone. It doesn't work when someone has **copied** a device: taken its recovery words and keys, perhaps with malware or a backup. A copier holds everything you hold. Anything you can sign, they can sign. No switch on the old keys can shut them out.

So Uplink has a way to start over: **new recovery words, a new identity, and a signed statement that the old one is retired**, carried to everyone and everything that knew you. Your friends, circles and files come along. It is in **Settings › Security**, on the row **I think a device of mine was copied**.

Do it on a device you trust: a phone that has been reset, or one that was never at risk. Starting over on a device that still has malware on it achieves nothing, and the app says so.

##### The steps

1. **What it does.** A page explains what will happen and what won't.
2. **Prove it's you.** The device's own lock (fingerprint, face, or the app's PIN) and your current password. These won't stop a thief who has their own copy, but they stop someone who has picked up your phone for a minute.
3. **New recovery words.** Twelve new words, shown, then three of them typed back to make sure you wrote them down.
4. **A new password.** Required, not optional: your old one may have been read on the copied device.
5. **Moving.** A page ticks off each step as it happens: new keys made, the relay told, friends told (so many of so many), circles handed over, My files copied (so many of so many).
6. **Done.**

You can leave the moving page. It carries on, retries every two minutes if something is out of reach, and picks up where it left off if the app is closed.

*Picture of the app: Starting over: each step ticks off as friends, circles and files move to your new keys.*

##### What changes

- **Your friends** get your move as a signed statement from the old you, naming the new you. Their app merges your old conversation into the new one. Friends on very old builds get no automatic request and need to add you again.
- **Circles you own** are handed to your new keys. In circles you are a member of, your membership moves across.
- **Paired computers** are forgotten; pair them again.
- **My files** are copied to your new keys. Files spaces outside circles aren't moved yet.
- **The old secrets** are deleted from this device last, once everything else is done.
- **Stardust** stays with you, in your wallet.

##### If it wasn't you

What if the thief starts over first, to lock you out? For 24 hours after a move, your other devices on the old keys show **Your account moved to new keys** in Settings › Me, with **This wasn't me**. Pressing it contests the move. The first valid move the relay sees normally wins, so if you think a device was copied, don't wait.

Your friends can help too. A friend who compared safety numbers with you will see the new number and can check it with you by voice.

> **Tip.** Starting over heals the future, not the past. The old keys still open what was recorded under them, which forward secrecy already limits to the last few weeks. It is the same trade Signal and WhatsApp make when you re-register.

#### Keeping up to date

Some protections only work if everyone's app understands them. So Uplink occasionally sets a minimum version. When a version is too old to keep working safely with Uplink's relays, it says **Update Uplink to keep going** and updates before you go on, rather than silently losing messages. Computers look for updates every hour.

One such line has a date: from **20 December 2026**, a device on a build from before 22 November 2026, on an account that also has newer devices, stops being sent new messages the old way and must update to read them. That is the end of the last messages sealed without forward secrecy.

---

That is the whole of Uplink's security and privacy: a seal that leaks nothing in transit, keys that move on so yesterday's leak doesn't open today, and around it a set of switches for your address, your device and your account that are yours to set. Part Eight turns to the network those messages travel on.

## Part Eight: The network

Everything so far has been about what you see: conversations, circles, calls, plugins, the look of your name. This part is about what carries it. Uplink is not one server somewhere with your messages on it. It is a family of small programs called relays, spread across twenty cities, that pass sealed packets they cannot open, plus several other ways for two devices to reach each other when no relay is in reach at all: straight across the internet, across the Wi-Fi you share, as a text message, or by radio. You can lend your own computer to your circles as a relay, run a whole relay of your own, and, through the same network, reach a wallet, a token and a VPN. None of it needs to be understood to use the app. All of it is worth understanding if you want to know why Uplink behaves the way it does when the internet doesn't.

### 25. Relays and routes

When you send a message to a friend, it leaves your device already sealed. Nothing that carries it from there can read it. This chapter is about the carrying: what a relay is, why Uplink has twenty of them, how the app picks one, and the other ways, called routes, that a message can take when a relay isn't the best way or isn't there at all.

#### What a relay is

A relay is a small server program whose job is to pass sealed packets between Uplink apps. When your phone sends a friend a message, it hands the sealed packet to the relay it is connected to, and the relay passes it to whichever of your friend's devices are connected. If none are, the relay holds the packet until one comes back.

That is most of what a relay does, but not all of it. The relay is also where several things live that need a meeting place:

- **Presence.** Who is online, away, busy or invisible, as each person's app reports it.
- **Rooms.** Every circle, every space and every call is a room on a relay. The members' apps join it, and the room passes what one says to the rest.
- **The directory.** Usernames, so that typing @maya finds Maya's account and not someone else's.
- **Sealed backups.** Your account's backup, sealed with your password, so you can sign in on a new device.
- **Files.** The sealed pieces of files in Files spaces and My files.
- **Small services.** Link previews fetched on your behalf, invite words like satellite.im/c/bookclub, the Marketplace's catalog, Stardust balances, and a few more.

What the relay can see is the same as any server: which installs connect, which talk to which, when, and how much. What it cannot see is what anyone says, writes, shares or hears. Everything that matters is sealed on the device before it reaches the relay, with keys the relay never holds.

> **Note.** The relay knows an install by a name made from its public key, not by your phone number or your email. Usernames, linked handles and numbers are kept as hashes where they need to be looked up.

##### How long a relay keeps things

Relays used to keep a week of messages for someone who was away. Since late 2026 they keep a month. The limits, per person who is away, are:

| What | How long | How much |
|---|---|---|
| Messages held for someone away | 30 days | 2,000 packets or 8 MB per person |
| A room's chat (a circle's space) | 30 days | 5,000 packets or 32 MB per room |
| Everything held, all people together | | 1 GB |
| All rooms together | | 2 GB |

A month is long enough that a phone left in a drawer over a holiday, or a computer that wasn't opened for a few weeks, still catches up on everything when it comes back. To make that possible, each device also keeps the daily keys that open old messages for 38 days, so a message held for a month can still be opened when it finally arrives.

When a device rejoins a space, it asks only for what it lacks since it last joined, so catching up is quick. Each space's history is kept on the device too, as a file of its own, up to 5,000 messages and no older than 30 days beyond the newest 300.

#### Uplink's twenty relays

For most of its early life Uplink had one relay, at satellite.im. Now it has twenty, spread round the world so that wherever you are there is one close by:

| Region | Cities |
|---|---|
| North America | Seattle, Newark, Toronto, Mexico City |
| South America | São Paulo, Santiago |
| Europe | London, Amsterdam, Paris, Frankfurt, Madrid, Stockholm, Warsaw |
| Africa and the Middle East | Johannesburg, Tel Aviv |
| Asia and Oceania | Mumbai, Singapore, Seoul, Tokyo, Sydney |

A packet only has to reach the nearest relay. From there it is passed on, over links between the relays themselves, to whichever relay your friend is connected to. So someone in Sydney and someone in London each talk to their own local relay and still reach each other.

##### Acting as one network

Twenty relays would be a nuisance if each were its own island, with its own usernames, its own circles and its own idea of how much Stardust you have. They are not. Uplink's official relays act as one network:

- **Your account and username** are the same whichever relay you are on. A friend on any official relay is shown by their plain name, never as name@relay.
- **Circles' rooms, presence, Stardust, Files and feedback** all live on one main server behind the relays, so it doesn't matter which relay a circle's members happen to use.
- **Direct messages, pictures, files, calls and invites** all work between friends on different official relays.

This is why, as a user, you can mostly forget that there are twenty. The app picks one, and everything works.

*Picture of the app: Settings › Routes › Relay server lists Uplink's relays with their pings; pressing one moves you to it and turns automatic choosing off.*

##### The fastest relay

The app picks the relay for you, and keeps picking. About eight seconds after it starts, and every fifteen minutes after that, it measures how long each official relay takes to answer, its ping. If another relay is clearly nearer than the one in use, it moves. "Clearly" means a quarter nearer, and at least 25 milliseconds nearer: small differences are ignored, so the app doesn't flit back and forth between two relays that are about the same.

It never moves in the middle of a call, because a call is a room on one relay and moving would drop it. And it never moves you off a relay you chose yourself.

If you pick a relay by hand, automatic choosing turns off, on the assumption that you had a reason. To turn it back on, open Settings › Routes › Relay server and switch on **Use the fastest relay**.

> **Tip.** Travelling is where this shows. Fly from Europe to Asia, open the app, and within a quarter of an hour it will have moved to Singapore or Tokyo without your asking.

##### The relay map

Settings › Routes › Relay server shows the relays on a world map: every relay at its city, the links between them, each one's ping, and the one in use ringed. Press any relay on the map to move to it.

The map is a real map, drawn from OpenStreetMap tiles that Uplink's own server serves, so looking at it tells no outside map company where you are. You can drag it, pinch or scroll to zoom, double-tap, or use its Zoom in, Zoom out and Whole map buttons.

A small version of the map sits behind the summary at the top of Settings › Routes. On a Mac or a Windows PC, the shield in the title bar opens a popunder with the same map beneath the privacy switches. Chapter 28 describes the title bar in full.

Three other kinds of marks can appear on the map:

- **Diamonds** for relays you added by hand that say where they are.
- **A diamond named "{host}'s relay"** for a circle's relay that someone hosts at home (chapter 26).
- **Your own relay**, if you host one from a computer, placed at your time zone's city: never your address, which the app doesn't know and wouldn't show. This only works on a Mac or Linux, and not when your time zone is UTC. You can take it off the map with the **On the relay map** switch under the hosted relay's settings.

##### Your relays

*Picture of the app: A relay you add by hand is kept only once an Uplink relay answers at its address, and shows on the map as a diamond.*

Below the official relays, Settings › Routes › Relay server has **Your relays**: relays other people run that you have added by their address. You can add up to twenty. A relay is added only once an Uplink relay actually answers at the address you typed, so a typo or a website that isn't a relay is refused. Each shows its ping and whether it is linked to the others, and pressing one moves you to it. **Remove** takes it off the list.

#### Relays run by other people

Anyone can run the relay program. A family, a team or a community might run one so that their circles live on a machine they control. Chapter 26 explains how. Here is what it means to be on one.

Under Settings › Routes › Relay server, type the relay's address (relay.example.com is enough) and press **Check it and use it**. Nothing changes unless an Uplink relay answers there. When one does, the app tells you what moving means and switches only when you say so. The page always shows which relay is in use, and **Go back to Uplink's relay** returns you in one press.

##### What crosses between relays

A community relay is not part of the official network. It is its own place. Relays can pass sealed messages to each other, but only if both keepers have switched that on. Settings › Routes says which yours is: **Passes messages to other relays** or **Doesn't pass messages to other relays**.

Where both relays talk:

- **Friends across relays work.** Add someone on another relay by typing their username with their relay after it, like @maya@relay.example. Nobody is asked while you type. Their relay is asked only when you press Add.
- **Everything friends write each other crosses**: requests, messages, reactions, edits, read marks. A message for someone who is away waits at their own relay.

What does not cross to a community relay:

- **Calls, circles and spaces.** Each is a room on one relay. The app says so instead of ringing a friend who is on another relay, keeps their ring as a missed call, and leaves them out of circles and spaces.
- **Who's online.**

What each relay keeps apart:

- **Usernames.** @maya on one relay and @maya@relay.example can be two different people.
- **Your account and its backup, invite words, and Files spaces.**

Your username follows you when you move. On the new relay the app claims the same name if it is free, and asks you to choose another if someone already has it. When you go back, the old one is still yours.

Texts, including encrypted ones, are unaffected by any of this: they go over the phone network, not through relays. The Marketplace always comes from Uplink's own server.

> **Note.** The upshot: a relay of your own suits a group that moves together, for its circles, spaces and calls. Its people can still be friends with people elsewhere, where both relays allow it.

#### Routes

A relay is the main way messages travel, but not the only one. Uplink calls each way a **route**. Settings › Routes shows them, tried from the top. If one fails or gets no answer, the next is tried.

The Routes page is a short page of switches. At the top, a summary card says whether you are **Connected**, **Connecting…**, **Off** or **Not set up**, how many routes are ready, and a mark for each. Below it, a row for each route with its switch, and below those, **Checking the relay**, **People you can reach** and **Lately**. Each row opens a page of its own.

*Picture of the app: Settings › Routes: a summary card, then a switch for each route; pressing a row, not its switch, opens that route's own page.*

There are five routes:

| Route | What it is | Where |
|---|---|---|
| Relay server | Through one of Uplink's relays, or your own | Everywhere |
| Direct | Straight from your device to another, across the internet | Android, Mac, Windows, Linux |
| Local network | Straight across the Wi-Fi or wired network you share | Android, Mac, Windows, Linux |
| SMS | As data texts over the phone network | Android phones |
| LoRa | By radio, through a Meshtastic board | Android, Mac, Linux |

The relay comes first because it is fast and holds messages for people who are away. The others are there for when it can't carry something, and, in Direct's case, to check that the relay is telling the truth.

##### Direct

Direct links your device straight to another device across the internet, with no server between. It is on by default on every device that has it.

Direct only ever links your device with your own other devices and with your friends' devices. A friend here means someone you and they both said yes to, by username or by number. People you only share a circle with, and people who have only asked to be friends, are never linked with and never told anything. Your friends' devices learn where yours is from sealed messages. Nothing goes into any public directory, and what crosses a direct link is sealed exactly as it would be through the relay.

A direct link does tell the friend's device your network address, as any direct connection does. If you'd rather it didn't, switch on **Only through link helpers**. From then on your friends see a helper's address instead of yours, at the cost of slower links. Link helpers are servers that help two devices find each other across networks and pass their sealed packets when no straight path can be made. The relay you use names them.

Calls follow the same rule, and it matters. Every call starts through the relay's call server, called TURN. Only a friend's device, with Direct on and **Only through link helpers** off, is ever allowed a direct connection. Anyone else in a call, such as a stranger in a circle's voice space, always reaches you through the relay, so they never learn your address. Switch Direct off and even calls with friends go through the relay alone.

On a phone, the direct network only runs for something of your own: a message you send, or the relay being unreachable while you use the app. It stops two minutes after, so it doesn't wear the battery down. On a computer it stays up while the route is on.

While you are shown as **Invisible**, your device makes no direct links with friends, since a link would show you are there. Your own devices still link with each other.

##### Local network

The local network route links devices on the same Wi-Fi or wired network, with no server and no internet at all. It is for a cabin with a router and no line, a plane's Wi-Fi with nothing behind it, or an office whose internet is down. It comes after the relay and Direct.

It starts off. Switch it on under Settings › Routes on an Android phone or a computer. The first time, a Mac asks whether Uplink may find devices on your local network, and Windows asks whether it may be reached on private networks. Say yes, or the route stays down.

Finding each other is done carefully. Every few seconds your device announces itself to the network in a way only your own devices and your friends' can recognise. The announcement carries a mark for each of them, made from the key you already share, good for ten minutes, and mixed with noise that looks the same. Anyone else on the network can tell that some copy of Uplink is at that address, and roughly how many people it could be for at most (under 8, under 16 and so on). They cannot tell who you are, who your friends are or how many you have.

Before anything is sent, each device proves to the other that it holds your shared key, and everything after is sealed for that link on top of the sealing every message already has. The route speaks only to private addresses on networks your device is actually on, never to the open internet.

With no internet, what you write in a group reaches the members on the same network with you. The others are owed it and get it as soon as any route reaches them, for up to a week.

> **Note.** Many guest and hotel networks keep devices apart. There nothing is found, and the other routes carry everything as before. The same happens on an Android phone joined to a Wi-Fi with no internet while mobile data is on: Android sends everything by mobile data.

##### SMS

On an Android phone, when the relay can't be reached, a message to a friend can go as a data text over the phone network. It is still sealed, needs no internet, and can reach a phone whose app is closed. Each piece is 133 bytes and a message can be six pieces at most. Because each one counts as a text on your plan, only small messages go this way, and the app never chooses it for something not worth the cost.

##### LoRa radio

The last route is radio. LoRa is a long-range, low-power radio, and Meshtastic is free software that turns small LoRa boards into a mesh network where every board passes packets on. Two boards reach each other a few kilometres apart in the open, and further where other Meshtastic boards are about. It needs no internet and no phone signal. It is slow and the air is shared, so it comes last and carries only what nothing else can reach.

You need a Meshtastic board for each of you, such as a Heltec WiFi LoRa 32, set to your country's region and to the same channel. Meshtastic's own flasher and app set a board up.

How you connect it depends on the device:

- **On an Android phone**, plug the board in with a USB cable (USB-C to USB-C, or through an OTG adapter). Android offers to open Uplink for it. Tick Always and Uplink can use it from then on without asking. With Uplink already open, it takes the board the moment you plug it in, and the route turns itself on.
- **On a Mac or Linux**, plug it in by USB, pick its port under Settings › Routes › LoRa board (a name like /dev/cu.usbserial-0001), and press **Use this board**.
- **A board on your Wi-Fi** works from any device: type its address, such as 192.168.1.20 or Meshtastic.local.

When a board comes up, Uplink says a short, sealed hello to the friends you were most recently in touch with. Each one whose board and app hear it answers, and the LoRa board page lists the friends heard on the mesh, each with their board. From then on, when nothing else reaches one of them, what you write goes to them by radio.

*Picture of the app: With a Meshtastic board plugged in, the LoRa page lists the friends whose boards answered the app's sealed hello.*

Some practical limits:

- **Size.** A radio packet holds about 200 bytes. A longer message crosses in up to six pieces and is put back together, so about 900 characters at most. Pictures, files and calls don't go this way.
- **Speed.** A text and its answer take a few seconds between two boards in range, about two seconds one way on Meshtastic's LongFast setting. Further across a mesh, or on a busy channel, it takes longer.
- **Addressing.** The first message to a friend goes to every board on the channel. Once their answer comes, the app knows their board and sends to it alone, with Meshtastic's confirmation that it arrived. A refused or lost packet is sent to all boards again.
- **Privacy.** What goes over the air is sealed between the two of you before it reaches the board, and the board adds its channel's encryption on top. Everyone on the channel hears every packet but only the friend it was sealed for can open it. Others can see that a packet came from a board, its size, and the 16-byte name your app is known by to your friends. On Meshtastic's default channel anyone with a board can see that much; a private channel shared only with friends hides it.
- **Not yet:** iPhones, which would need Bluetooth, and Windows serial ports. A board on Wi-Fi does work from Windows.

If the board is unplugged, the route says so and tries again every fifteen seconds.

#### Checking the relay

Because the relay comes first, it is worth asking what happens if a relay misbehaves: drops a message, holds one back, or hands someone's username to another key. Uplink checks.

**Usernames.** Each friend you added by username is looked up again once a day, and your own each time you connect. If the relay that once gave a friend's username to them now gives it to another account, their profile says so. Usually it means they changed or gave up the name and someone else took it. Either way you are still talking to the friend you added: the relay can't swap them for someone else, because your app holds their key, not just their name.

**Add-me links** carry your account's key after a # sign, which browsers never send to any server. Whoever opens your link adds that key and no other, whatever a relay says.

**Messages.** With Direct on, your device and a friend's compare over a direct link which messages went between them and when, never what they said. Anything your device never got is sent again straight. Only then is anything held against the relay, and only as the friend's device's word.

*Picture of the app: Checking the relay holds the relay's word up against what your friends' devices say.*

Under **Checking the relay**, **Check now** dials the friends the relay says are online, once a minute at most. It says **It got nothing wrong** when everything matched.

#### Seeing which route carried what

**People you can reach** lists each conversation the routes reach, the most recent first, with the route that last carried something to them and the one that last brought something back, and when. A group goes person by person, because one member might be on the relay while another, sitting beside you, is on the local network. Press someone to send a test: **By the relay server only**, **By a direct link only**, **By the local network only**, or **By SMS only** (one text on your plan). **Lately** shows how recent messages went.

This list is kept on your device for a week, in a file no backup takes, and deleted when you sign out. It holds which route and when, never anything that was said.

**Invite someone by text** opens a new chat with an invitation written, for people who don't have Uplink yet.

#### Your devices on different relays

With twenty relays and the app picking the nearest, your phone and your computer can end up on different relays: your phone on Frankfurt because you're on mobile data, your laptop on London. Early on this caused a problem. A relay passed an account's own traffic, the copies of messages you send so your other devices see them, only to that account's devices on the same relay. So a phone and a computer on different relays could miss each other's messages.

Since version 0.13.39 every device of an account also joins a private room that only that account's devices can enter, called its **own room**. Copies of the messages you send, read marks, catching up, vouches, profile changes and call signals go both by the relay and through that room. Copies are sent again until another of your devices confirms them, for up to half an hour, and every message carries its own id end to end so nothing is stored twice.

The result is that what you read on your phone is read on your laptop, and what you send from one appears on the other, whichever relays they happen to be on. Both devices need version 0.13.39 or newer.

> **Note.** Two gaps remain. A third device sometimes gets copies only when it catches up, rather than at once. And devices split between Uplink's relays and a self-hosted relay still don't meet in the own room.

#### When Uplink's relays are down

The last piece is resilience. If none of Uplink's official relays answers for thirty seconds, the app moves to a relay that one of your circles has, hosted by a member on their own computer (chapter 26 explains these circle relays). It goes through a hop, so that relay doesn't learn your address, and moves back as soon as an official relay answers again. It never moves during a call.

If a circle has only one relay up, a hop isn't possible, so the app asks first: "{host}'s relay will see your IP address. Go on?" While you are on a circle's relays, the title bar on a computer says **On {circle}'s relays** in the warning colour, so it is never a surprise.

#### In short

- A relay passes sealed packets it cannot read, holds them for a month for anyone away, and keeps the meeting places: presence, rooms, the directory, backups and files.
- Uplink has twenty relays that act as one network. The app picks the fastest, checks every fifteen minutes, and never moves during a call.
- The map in Settings › Routes › Relay server shows them all, lets you move by pressing one, and shows relays you added as diamonds.
- Community relays are separate places. Friends can cross between relays where both keepers allow it, but circles, spaces and calls stay on one relay.
- Besides the relay there are four other routes: Direct, Local network, SMS and LoRa radio. Each is tried in turn when the one before can't carry something.
- Your app checks the relay's word on usernames and messages.
- Your own devices stay in step through their own room, even on different relays.
- If the official relays go down, your circles' own relays carry on.

### 26. Hosting a relay

The previous chapter described relays as something Uplink runs. You can run one too, in two quite different senses.

The first is a **circle relay**: you lend some of your computer's drive and connection to the circles you belong to. Your circles go on using Uplink's relays as before, and yours works beside them. It keeps a month of their chats, adds room to their Files spaces, and carries on when Uplink's relays are down. This takes a few minutes in Settings and is meant for anyone.

The second is **running your own relay** in full: a server that apps connect to instead of Uplink's, for a family, a team or a community that wants its circles, spaces and calls on a machine it controls. This is a job for someone comfortable with a server and a domain name.

This chapter covers both, then explains how a relay's keeper can earn Stardust.

#### Circle relays

##### What a circle relay does

A circle relay gives the circles you choose some of your drive and your connection. In return for that, each circle gets:

- **A month of history.** It keeps the circle's chats for thirty days, so members who were away catch up from it.
- **Carrying.** It carries the circle's messages, direct messages and files, and keeps carrying them when Uplink's relays are down.
- **More room.** It adds space to the circle's Files spaces.
- **Hidden addresses.** It passes connections on, so no member ever sees another member's address.

Everything it carries is sealed on the sender's device. You can see how much each circle uses, but never what anyone says or shares.

There are three ways to run one. They are the same relay with the same key, so you can move it from one to another and your circles won't notice:

| Where | When it runs | Good for |
|---|---|---|
| In Uplink, Settings › Host Relay | While Uplink is open | Trying it, or a computer that is always on with Uplink open |
| Uplink Relay, on a Mac | In the menu bar, with Uplink closed | A Mac you use every day |
| The server program | As a service, all the time | A home server, a NAS, a Raspberry Pi |

##### Setting it up in Uplink

Open **Settings › Host Relay**. It is there on a Mac, Windows, Linux and Android, but not on an iPhone or in a browser. The first time, a short wizard walks through what the relay may use:

1. **Storage.** Pick a drive and, with a slider, how much of it. You can give up to everything that is free on the drive. The relay never takes more than you choose, and pausing it gives the space back.
2. **Traffic.** How fast it may upload and download, how much it may move in a month, and the day of the month that total resets. There is also a **Wi-Fi only** switch. On a phone it always pauses on mobile data, whatever you choose, so it never runs up a bill.
3. **Circles.** Each circle you are in, with a switch. Choose which ones get the relay. Below them is an opt-in: **Let my circles reach me directly if Uplink's relays are down (they'll see my IP address).** It is off unless you switch it on, because normally nobody learns your address.
4. **Shares.** How the drive space is split among the circles you chose, each with a slider, and the public share if you turned it on (below).
5. **A pass phrase**, which protects the relay's key, so that moving it to Uplink Relay or another device later needs you.

*Picture of the app: The first steps of Settings › Host Relay: how much of a drive, and how much traffic, the relay may use.*

When the wizard is done, the page becomes the relay's dashboard.

##### The dashboard

*Picture of the app: The dashboard says at a glance what the relay carries for each circle, never what anyone says.*

The dashboard is meant to be read at a glance:

- **At the top**, a hero with chips saying whether the relay is **Linked** to Uplink's relays, whether it is **Reachable**, and how much of the drive is free.
- **Six tiles**: upload, download, this month's total, storage, how many are connected, and hops (connections it passed on for someone).
- **A chart** of traffic over time, Up and Down, with a legend by kind of traffic.
- **Your circles**, each with the state of its offer (more on offers below).
- **The limits** as one row, behind **Edit**.
- **Four lines of activity**, the latest things it did.
- **How it is reached**, in a sentence.

If you moved the relay to Uplink Relay and then open this page in Uplink, it says **Uplink Relay isn't open** when the menu bar app isn't running, with **Open Uplink Relay** and **Run it here**.

##### Offers and grants

Choosing a circle in the wizard doesn't simply plug your relay into it. A circle's people would otherwise be routed through a stranger's computer without anyone agreeing. So choosing a circle posts a signed **offer** to it.

- If you are the circle's owner or an admin, your offer is accepted at once.
- Otherwise the owner and admins see it at the top of the circle's members list, worded like "Sam offered a circle relay: 20 GB, up to 5 MB/s", with **Accept** and **Decline**.

*Picture of the app: A member's offer waits at the top of the members list until the owner or an admin accepts it.*

An accepted offer becomes a **grant**. A grant lasts ninety days and renews itself while the relay is still offered. Offers, accepts, withdrawals and declines are also announced in the circle's system space, named by the host, so everyone can see what happened.

Every member sees the circle's relays listed under **Circle relays**, below the members, by host and never by address. The host, the owner or an admin can withdraw a grant at any time.

Once a grant is in place, members' apps use the relay by themselves. Nobody has to set anything up.

##### Storage caps and the Files room

A circle relay's room is added to its circles' Files spaces. A Files space has 5 GB of room on Uplink's relays, plus whatever the circle relays give it, and the relay keeps those files.

So that a very large drive isn't swallowed by history alone, a circle relay caps chat history at 100 GB and messages held for people who are away at 50 GB. The rest of the space you gave goes to circles' files.

##### Share with everyone on Uplink

There is one more choice, off by default: **Share with everyone on Uplink**. With it on, a share of your relay's room and traffic goes to the whole network, through an official relay, rather than to your circles only. It is a way to help Uplink in general rather than the circles you happen to be in.

##### Uplink Relay on a Mac

A relay running inside Uplink stops when you quit Uplink. To keep it running with Uplink closed, move it to **Uplink Relay**, a small Mac app that lives in the menu bar.

1. Download **uplink-relay-mac.dmg** from the site, or from Uplink: Settings › Host Relay › Uplink Relay › **Download Uplink Relay**. Open it and drag Uplink Relay to Applications. It needs Apple silicon and macOS 12 or later.
2. In Uplink, press **Settings › Host Relay › Uplink Relay › Run it in Uplink Relay**. Uplink hands over the relay, its key, its choices and its pass phrase, and stops running it. Uplink Relay opens in the menu bar and carries on.
3. In Uplink Relay's window, switch on **Start with this computer**. Closing the window leaves it running in the menu bar.

Uplink Relay has the same wizard and dashboard as the page in Uplink. To bring the relay back, press **Run it in Uplink instead** in either.

> **Note.** Uplink Relay for Windows, and a windowed version for Linux, are coming. Until then, host the relay in Uplink itself on those computers.

##### The server program

For a computer that stays on, such as a home server, a NAS or a Raspberry Pi 4 or 5, there is a command-line version with no window: **uplink_relay**. It comes for Linux on x64 and arm64, and for a Mac with no screen on Apple silicon:

| For | Download |
|---|---|
| A Linux server, x64 | uplink-relay-server-linux-x64.tar.gz |
| A Linux server, arm64 | uplink-relay-server-linux-arm64.tar.gz |
| A Mac with no screen | uplink-relay-server-macos-arm64.zip |

Each file's size and SHA-256 checksum are published beside it, so you can check what you downloaded.

The important thing about the server program is that **nothing listens on it**. It keeps one connection out to Uplink's relays, and your circles and your phone reach it through that. So a home router, or even the carrier-grade NAT many internet providers use, changes nothing. You don't open ports or forward anything.

Running it takes two commands:

1. `bin/uplink_relay run` starts it and prints a pairing code and its QR code.
2. `bin/uplink_relay install` makes it a service that starts by itself from then on. On Linux that is a systemd user unit (run `loginctl enable-linger` once so it runs with nobody logged in); on a Mac a LaunchAgent. `install --system` writes a system service instead.

`bin/uplink_relay help` lists the rest: **pair** for a new code, **status**, **managers** to see who manages it, and **unpair**.

##### Managing a relay from Uplink

*Picture of the app: Pairing with a relay on a server: codes last thirty minutes, and up to eight devices may manage it.*

A server has no screen, so you manage it from Uplink:

1. The relay prints a pairing code when it first runs; `uplink_relay pair` prints another. Each lasts thirty minutes.
2. In Uplink, open **Settings › Host Relay › Manage a relay on another device**. Scan the QR code, type the code, paste the **Link** line the relay printed, or type the relay's name and code. Press **Pair**.
3. You get the same dashboard as for a relay in Uplink: what it holds and carries for each circle, its limits, and pause. The managing device is offered every drive on the server at its whole size.

Your requests travel through the Uplink relay it is linked to, signed by your device. Only devices you paired are listened to, eight at most. Its grants stay in step even with Host Relay closed: at the app's start, whenever something changes, and every ten minutes.

#### Running your own relay

A circle relay helps your circles beside Uplink's relays. Running your own relay is different: a server that people point their apps at **instead** of Uplink's. Chapter 25 described what that means for the people using it: friends can cross between relays where both allow it, but circles, spaces and calls stay on one relay. It suits a group that moves together.

##### What the relay is

The relay is one small program on one port (8787 unless told otherwise), speaking plain HTTP and WebSockets, with no dependencies beyond Dart's own library. You put a web server in front of it for TLS, the encryption that puts the padlock in a browser's address bar.

The main paths it serves:

| Path | What |
|---|---|
| /hub | The hub, a WebSocket. Apps sign in with their key, find each other and pass sealed packets. It holds packets for people who are away, and keeps presence, rooms, usernames, sealed backups and invite words |
| /relay/… | A phone and its paired computer when they're on different networks |
| /files/… | Files spaces' sealed files, on disk |
| /word/… | A circle's invite word |
| /link/… | The pages a network sign-in returns to, where those networks are set up |
| /app/… | The app in a browser, where you give it a folder to serve |

It writes only under its data folder: pairings, usernames, sealed account backups, Files, invites and invite words. Back that folder up if you care about any of it. Nothing in it can be read without the apps' keys, but which installs talk to which is visible to whoever runs it, as with any server.

##### What you need

- A server with a domain name pointed at it.
- Ports 80 and 443 open.
- A few hundred megabytes of memory.
- The source, from the public repository, where every sample file is in relay/deploy.

##### Docker, or a single program

**With Docker Compose**, the relay runs with Caddy in front of it. Caddy gets and renews the TLS certificate by itself once your domain points at the server. You copy two sample files, put your domain into one, and run `docker compose up -d`. A quick check that it is up: fetching your relay's address answers with the words "Ghost Messaging relay". Every release publishes an image for x64 and arm64 machines.

**As a single program with systemd**, each release publishes the program for Linux on x64 and arm64 with a service file beside it. You download it, check its checksum, install it as a service with its own unprivileged user, and put Caddy or nginx in front of it. Whichever web server you use must pass WebSockets on, let a 10 MiB request body through (Files' pieces are up to 8 MiB), and not cut an open WebSocket off after a minute.

##### Its settings

The relay reads its settings from environment variables, one NAME=value a line. None is required: with no file at all it runs the hub, pairings, Files and invite words with their defaults. Three should always be set:

| Setting | Why |
|---|---|
| GHOST_PUBLIC_URL | Your relay's https address. The built-in default is not yours |
| GHOST_ADMIN_NAMES | Set it empty. Its built-in default is someone else's username |
| GHOST_MARKET_ON=0 | Closes the relay's own Marketplace, which apps never read |

Among the optional ones:

- **GHOST_HUB_NAMES** lists every host name the relay is reached at. Sign-ins are then bound to the name the app dialled, which stops a relay one of your people was pointed at from signing in to yours as them. Recommended, once everyone's app is up to date.
- **GHOST_HUB_KEEP_HELD=1** keeps what is held for people who are away on disk too, still sealed, so a restart doesn't lose it.
- **The TURN settings**, for calls (below).
- **GHOST_LINK_HELPERS**, where your link helpers are.
- **GHOST_FED and GHOST_PUBLIC_HUB**, to talk to other relays (below).
- **Files limits.** The defaults allow very large files; lower the total to fit your disk.
- **Twilio settings**, to verify phone numbers by text. Without them nobody can verify a number on your relay.
- **Settings for linking Discord, X, Telegram and GitHub** in Settings › Me, each needing your own app registered with that network.

Some features only work on Uplink's own relay: waking a closed iPhone needs Apple's push key, which only the app's publisher holds.

##### Calls through your own TURN server

Calls go straight between two devices where they can. Where they can't, because both are behind strict networks or on some mobile networks, they need a TURN server to pass through. Without one on your relay such calls won't connect. The TURN server is coturn. You install it, give it a secret and your domain, open UDP and TCP 3478 and UDP 49160 to 49200, and give the relay the same secret and coturn's address. The relay then hands each call short-lived credentials made from that secret.

##### A link helper

Optionally, you can run a link helper, iroh's relay server, so devices can make direct links across networks. Without one, devices on your relay make direct links only when they're on the same network. A link helper sees which device ids link, from which addresses, and how much they send, but never an account's name or what is said.

##### Talking to other relays

Off by default, a relay is an island: its people reach only each other. To let them be friends with people on other relays, set **GHOST_FED** to open (link with any relay that proves its key) or list (only those you name), and **GHOST_PUBLIC_HUB** to your hub's own address as the world reaches it. The other relay has to have it on too. Your relay then keeps a key of its own, which is who it is to the others: keep it, and keep it private. It sees one thing more than before: which of its people talk to people on which other relay, and when. Still never what.

##### Pointing the app at it

On each device, open Settings › Routes › Relay server, type the relay's address and press **Check it and use it**. Everyone you want in a circle, a space or a call with has to use the same relay.

##### Keeping it updated

With Compose, pull and restart. With systemd, install the newer program over the old one and restart the service. A restart drops whoever is connected; the apps reconnect by themselves. It also loses held packets and presence, which are only kept in memory unless you set GHOST_HUB_KEEP_HELD=1.

#### Earning Stardust for a relay

A relay that helps the network can earn its keeper Stardust, Uplink's points (chapter 22 explains Stardust itself). Settings › Routes › Relay server has a row, **Run a relay, earn Stardust**. It explains how a relay is paid, gives you the lines to add to your relay's settings, lets you claim your relay, and lists the relays earning now.

*Picture of the app: Run a relay, earn Stardust lists the relays earning, by name and host, never by keeper.*

The steps:

1. Run the relay on a server of yours, as above.
2. Add the lines the page gives you: GHOST_FED=open, GHOST_PUBLIC_HUB with your hub's address, and GHOST_REWARD_TO with your Uplink id. Restart the relay.
3. Back on the page, claim it. The claim is signed with your account's key, and Uplink's relay checks that your relay names you. Only whoever runs a relay can make it say that.

How payment works:

- **Uplink checks**, not your relay. It asks your relay regularly whether it is up, and the relay answers with a signature over a fresh number each time, so a file that merely claims to be a relay can't pass.
- **Paid daily** for the day before (by UTC), for being up most of the day, and in principle for traffic carried, counted by Uplink's own relay rather than taken from what yours says. Today the pay is for uptime.
- **A pool, not a price.** Every relay's day is shared out from one pool by weight, so twice as many relays means smaller shares, not more Stardust in total. Relays on the same network count once, and a keeper's extra relays count for less each.
- **Held for thirty days** before it can be withdrawn, so a relay found faking can be paid back.

The list of relays earning shows names of relays and their hosts only, never their keepers.

#### In short

- A circle relay lends your drive and connection to your circles: a month of history, more Files room, carrying when Uplink's relays are down, and nobody seeing anyone's address.
- Set it up in Settings › Host Relay, or move it to Uplink Relay in a Mac's menu bar, or run the uplink_relay server program on a home server, which needs no open ports.
- Choosing a circle sends an offer. The owner or an admin accepts it, and the grant lasts ninety days and renews itself.
- Running your own relay in full means a server, a domain, TLS in front, and TURN for calls. It suits a group that moves together.
- A relay's keeper can claim it and earn Stardust for keeping it up.

### 27. Wallet, Stardust tokens and the VPN

Three features in Uplink touch money, or something close to it. The **Wallet** lets you send and request MON and USDC on Monad in a chat with a friend. The **Uplink wallet** is a wallet made from your own account that you don't have to install. And the **VPN** sends Uplink's connections out through a relay in another city, signed for by that wallet. Stardust, Uplink's points, runs through all three: it can buy VPN data, and it can be withdrawn from the app as a token into your wallet and deposited back.

Some of this is new and some is still on a test network, and this chapter says plainly which.

> **Note.** None of this is investment advice, and the Stardust token is not money. As of version 0.13.43, the Uplink wallet and the Stardust token live only on Monad's **test network**, where coins have no value, and the token's contracts have not been audited. There is no main-network version yet.

#### The Wallet plugin

The Wallet started as a plugin, and it still is one: you add it from **Settings › Plugins**, where it is off until you add it. Once added, it appears in chats with friends you added by username. It doesn't appear in texts, in circles, or in chats from other networks.

##### Connecting a wallet you already have

The Wallet doesn't hold your coins. It connects to a wallet app you already use, over **WalletConnect**, the standard way for apps to talk to crypto wallets. Your wallet app shows and signs every transfer; Uplink only asks.

The connect sheet names wallets that work: Coinbase Wallet, MetaMask, Phantom, Trust Wallet, Binance Wallet, Kraken Wallet, OKX Wallet, Rainbow and Ledger Live, among others. It also notes that an exchange account, such as the one you buy coins on, can't connect this way, though it can send coins to your wallet. WalletConnect works on Android, Mac, Windows and Linux.

##### One network: Monad

Uplink runs on Monad, and so does the Wallet. It sends two coins:

| Coin | What it is |
|---|---|
| MON | Monad's own coin, which also pays each transfer's small fee |
| USDC on Monad | A coin meant to stay worth one US dollar |

The Wallet asks your wallet app for its account on Monad and nothing else; a wallet app with no account on Monad can't be used. USDC exists separately on many networks, and USDC sent on any other network never shows up as USDC on Monad. So the Wallet always says "USDC on Monad", and its **How to receive** page tells you what to choose when sending from an exchange: the network called Monad. An exchange that doesn't offer Monad can't send to you.

##### In a chat

In a friend's chat, the composer's **+** has two new choices: **Send coins** and **Share my wallet address**. A wallet button beside Stickers opens a drawer over the chat with:

- Your **balances** of MON and USDC on Monad.
- What the two of you have **sent each other**.
- Any **requests** from the friend still unpaid, each with **Pay**.
- Coloured **Send**, **Request** and **My address** buttons, and the Wallet's settings.

*Picture of the app: A request card is paid with one press, and the payment says sent only once the chain shows it.*

What you do appears in the chat as cards:

- **An ask for an address**, which the friend can answer with one press.
- **An address**, shared so the friend can pay you.
- **A payment.** This says "sent" only once the blockchain shows the transfer, not merely when you pressed Send. It can also show pending, failed, unmatched (the chain shows something different from what was said) or missing.
- **A request**, an amount and your address. The friend pays it with one press, with everything filled in, and the card then says it was paid.

Behind the scenes, looking up balances and transfers on the chain goes through Uplink's relay, so the chain's public servers don't learn your address from your app.

#### The Uplink wallet

The Wallet plugin needs a wallet app. Many people don't have one, and the VPN needs a wallet to sign with. So since version 0.13.43 every account has a wallet built in: the **Uplink wallet**.

##### Made from your words

When you made your account, you got twelve recovery words (chapter 3). Those words are, in the crypto world's terms, a seed: the same kind of seed a wallet app makes. From one seed you can make many accounts, each with its own address. Your Uplink account's own identity key is the first. The Uplink wallet is the second.

That has three consequences worth knowing:

- **Nothing to install.** The wallet exists as soon as your account does.
- **The same wallet on every device** where you are signed in with your words.
- **Any wallet app can open it.** Type your recovery words into MetaMask or another wallet app, and the Uplink wallet is the second account it shows. That is also the reason to guard your words: anyone who has them has the wallet.

The key is held in memory on your device and never leaves it. It is never made in a browser: the web app has no Uplink wallet, though a connected wallet works there.

##### What it holds

The Uplink wallet works on **Monad's test network** only, and holds two things there:

- **MON**, Monad's own coin, which pays the small fee every transaction on the network costs. On the test network MON is free from Monad's faucet at faucet.monad.xyz, and the wallet page points you there.
- **Stardust**, as a token (below).

It doesn't hold USDC; for that, connect a wallet app (above).

##### The wallet page

*Picture of the app: The Uplink wallet's page: its address, and what it holds on the test network, Stardust included.*

The Uplink wallet's page shows its address and QR code, how much MON and Stardust it holds, the faucet hint, and a plain statement of how it works: the key is made from your recovery words, never leaves the device, and anyone with your words has it.

Under **Another wallet** you can **Connect another wallet** over WalletConnect. A connected wallet takes over until you switch back with **Use your Uplink wallet instead**.

##### Every transfer approved by you

Nothing leaves the Uplink wallet without your say. Every send works out its fee first and then shows an approval sheet: to whom, how much, and the fee. Only when you approve does it go. Contract calls, such as claiming Stardust, are worked out the same way and worded for what they do.

#### Stardust as a token

Stardust is Uplink's points, earned and spent in the app (chapter 22). Since 0.13.52 it is a token on Monad's test network, and the token is the only record of it: your Stardust is what your Uplink wallet holds. Before that, from 0.13.43, it was a number on Uplink's relay that could be withdrawn as a token and deposited back; Uplink's relays no longer work that way.

##### Linking

Your Uplink wallet links itself to your account, on any device with your recovery words, by signing a short statement the relay gives it. One wallet is linked at a time. Until one is, anything you earn is kept for you and shown as **locked**, and the moment a wallet links it is sent there, once.

##### Earning

When you earn Stardust, the relay writes it down and signs a **voucher**: a promise that your wallet may receive this much, before a deadline. The relay claims the voucher on the Stardust bridge itself and pays the fee, and the bridge mints the tokens into your wallet. You see it as **coming** until it lands, usually within a minute.

##### Spending and sending

1. **You choose** something in the shop, VPN data, or an amount to send a friend.
2. **The relay answers** with exactly what it wants your wallet to sign: this amount, for this purpose, before this deadline.
3. **The app checks it** before the key is used: that it is for the real Stardust token on Monad, from your own wallet, for exactly the amount you were shown. Anything else is refused and nothing is signed.
4. **Your wallet signs it**, and the relay sends it to Monad and pays the fee. It is done once Monad has made it final, in about a second.

Nothing ever asks your wallet for general permission to move your Stardust: every signature covers one amount, one purpose, and works once.

*Picture of the app: Spending Stardust: your wallet signs this one purchase, and Uplink pays the fee.*

##### Where it can be seen

Your wallet's Stardust, and every mint, spend and send, are public on Monad's block explorer under your wallet's address: press Stardust on the wallet's page to see them. If another wallet is linked to your account instead, Stardust can't be spent from the Uplink wallet, and its page says so, with one press to link it back.

On an iPhone your Stardust shows, but buying, VPN data and sending it are left out, under the App Store's rules on in-app currency.

> **Note.** The token and its bridge are on Monad's test network, and their contracts have not had an outside audit. There is no main-network token, and Stardust is worth nothing. A relay of your own that doesn't keep Stardust on Monad still counts it in the app, with the older withdraw and deposit on the wallet's page.

#### The VPN

A VPN, or virtual private network, sends your internet traffic through a server elsewhere, so the sites you reach see that server's address and location instead of yours. Uplink's VPN, first released in 0.13.43, does this for **Uplink's own connections**, leaving through one of Uplink's twenty relays.

##### What it covers, and what it doesn't

This is the most important thing to understand about it: **it carries only Uplink's connections**. That means the relays, link previews and files. It does not carry your browser, your other apps, or anything else on the device. Those go out as they always do.

The reason is how it is built. On Android, Mac, Windows and Linux, the tunnel runs inside Uplink's own network core. WireGuard, a modern VPN protocol, runs behind a small proxy that only Uplink talks to. There is no system VPN, so there is no system prompt asking you to allow one, and no administrator step.

While the VPN is on, Direct is switched off (a direct link would go around it), updates still download straight, and if you also have Tor on, Tor goes first.

##### Settings › VPN

The VPN has its own page, **Settings › VPN**, beside Security. From top to bottom:

- **The switch and its state**: Off, Connecting…, Sign in your wallet, or On · {city}.
- **Exit relay**: the relays to leave through, each written as "Leave through {city}" with its ping. A relay with no room says **Full**; one that doesn't answer says **Not answering**.
- **This month**: a ring showing the month's data used, when it **starts again**, and any data you bought ("{n} bought, {left} left").
- **Buy more** (below).
- **Signed by**: the wallet that signs your connections. By default this is the Uplink wallet, which signs by itself with no prompt. A connected WalletConnect wallet asks you each time.
- A footnote on **what the exit relay sees**: how many bytes, never where they went.

*Picture of the app: Settings › VPN: the switch, where you leave through, the month's data, and the wallet that signs.*

##### What it costs

Every wallet gets **5 GB free each month**, at up to **20 Mbit/s**. That is plenty for messages, pictures and the occasional file; it isn't meant for streaming video.

When you need more, **Buy more** offers packs of 1, 5 and 20 GB at **200 Stardust a GB**, and asks before spending. Bought data is used after the month's free data runs out, and carries over to later months. A wallet can buy at most 100 GB in any thirty days. Buying with money isn't offered yet.

*Picture of the app: More VPN data costs 200 Stardust a gigabyte, asked before anything is spent.*

##### Who can use it

- **Your account must be a week old.**
- **One wallet per account.**
- **Each connection is signed by the wallet**, which is why the VPN lives beside the wallet in this chapter. A signed connection gets a **lease** of 24 hours. Within it, a dropped tunnel or a restart of the app reconnects without signing again. Turning the VPN off ends the lease.

Every minute the app checks how much has been used. The VPN turns itself off when the month's data runs out, or if the same wallet connects on another device. Each refusal, such as an account too new, a full relay or no data left, has its own message in the app.

On the server side, each relay takes up to 100 people at once and a terabyte a month. It counts bytes only and keeps no record of where traffic went.

##### The globe in the title bar

On a Mac or a Windows PC, the title bar has a **globe** beside the privacy shield. Its colour shows the VPN's state, and while it is on it shows the flag of the country you appear in. Pressed, it opens a popunder with:

- The switch.
- A world map with your exit ringed, and "You appear in {city}" while on.
- Every place you can leave through, with its flag, its ping, and **Full** where it has no room.
- This month's data.
- A link to VPN settings.

Linux has the settings page but not the title bar.

##### Where it isn't yet

- **iPhone**: the page says "The VPN is coming soon on this device." An iPhone needs Apple's signed tunnel extension, which isn't switched on yet.
- **The browser**: not offered.

#### In short

- The **Wallet plugin** connects a wallet you already have over WalletConnect and lets you send, request and share addresses in a friend's chat, with cards that only say "sent" once the chain agrees.
- The **Uplink wallet** is made from your recovery words, is the same on every device, and holds MON and Stardust on Monad's test network. Every transfer waits for your approval.
- **Stardust can be withdrawn** as a token and deposited back, under strict rules, and only free Stardust. It is testnet only and unaudited.
- The **VPN** carries only Uplink's own connections through a relay in another city: 5 GB a month free, more for Stardust, signed by your wallet, on Android, Mac, Windows and Linux.

## Part Nine: Computers and beyond

Uplink began on an Android phone, and the phone is still where texts live. But most of the app runs just as well, and sometimes better, on a Mac, a Windows PC or a Linux computer, with or without a phone beside it, and a good deal of it runs in a browser. This last part covers the app on a computer, then lifts the lid for a short, non-technical tour of how the whole thing is built. The appendices that close the book are for looking things up: every setting in order, a glossary of the words this book uses, and what is built but not out yet.

### 28. Uplink on a computer

On a computer, Uplink is the same app with more room. The list of conversations and the open chat sit side by side, a circle's members stand beside its chat, threads open at the window's edge, and there is a title bar with a few things in it a phone has no space for. This chapter covers what is particular to computers: installing, using one with or without a phone, pairing, the browser extension, the title bar, the mini window, keyboard shortcuts, the browser version of the app, and how updates work.

#### Installing

Uplink comes straight from its own website, not an app store, and keeps itself up to date once installed.

| Computer | Download | Needs |
|---|---|---|
| Mac | uplink-mac.dmg | Apple silicon or Intel, macOS 12 or later |
| Windows | uplink-setup.exe | Windows 10 or 11 |
| Linux (Ubuntu, Debian, Mint, Pop!_OS and family) | uplink-linux.deb | 64-bit PC |
| Any other Linux | uplink-linux-x64.tar.gz | 64-bit PC, GTK 3 and libmpv |

- **On a Mac**, open the disk image and drag Uplink to Applications. It is signed and checked by Apple, so it opens without a warning.
- **On Windows**, run the installer, then open Uplink from the Start menu. The installer is signed.
- **On Linux**, open the .deb with your software centre, or run `sudo apt install ./uplink-linux.deb`. With the .tar.gz, unpack it anywhere and run the program in its folder. It works on Ubuntu 24.04, using whichever version of the libmpv video library is installed.

#### With a phone, or without one

*Picture of the app: Settings › Your phone on a computer: linking a phone is an extra, for its texts.*

A computer is a whole Uplink device on its own. The first time, you choose a username or sign in to your Uplink account with your username and password, or your recovery words, and the app opens. It has everything that isn't a text message: your friends and direct messages, circles, spaces, calls, files, notes, plugins, and your chats from other networks, such as Telegram, Matrix, Slack or Discord. Signed in to the same account as your phone, it has the same friends and the same circles, kept in step over the network. This is how most people use Uplink on a computer, and the only way if your phone is an iPhone.

**Linking an Android phone is an optional extra, for your texts.** The phone does the texting, because it is the one with the SIM card. The computer shows the phone's text conversations in its list beside its own, sends what you type to a number through the phone, and keeps what it has read, sealed, so it opens quickly next time. Linking adds the texts and changes nothing else: the computer stays itself, with its own account, friends and circles. If the phone can't be reached, everything but the texts carries on.

**Use one account on both.** Your chats, friends and circles are the same on the computer and the phone when both are signed in to the same Uplink account, linked or not. Once a phone is linked, **Settings › Your phone** says which account it is on: the same one, none (sign the phone in, in its Settings › Me), or another, with **Use @name on this computer too** to sign the computer in to it.

Computers linked before version 0.13.62 may have taken on their phone's identity; they keep it, as their own account.

What works where:

| | Mac | Windows | Linux |
|---|---|---|---|
| Friends, circles, calls, files | Yes | Yes | Yes |
| Your texts | With a phone linked | With a phone linked | With a phone linked |
| Telegram, Matrix, Slack, Discord and others | Yes | Yes | Yes |
| Signal and WhatsApp | Yes | Not yet | |
| Google Messages (RCS) on the computer | Yes | Yes | |
| Record a call | Yes | Yes | |
| Live captions and Scribe | Yes | Where Windows has speech recognition for your language | |
| Voice messages | Yes | Yes | Yes |
| Title bar with shield and globe | Yes | Yes | No |

#### Linking your phone for texts

Linking (pairing) puts your phone's texts on your computer, next to everything the computer already has. Everything between the two is sealed with a key only they share.

1. **On the computer**, open **Settings › Your phone** and choose **Link an Android phone**. Choose how they'll talk, and a QR code appears.
2. **On the phone**, point the camera at the code, or open **Settings › Computers › Pair a computer** and press **Scan the code**. No camera? **Paste the code instead**.
3. **Both screens show six digits.** If they're the same, press **They match** on the phone, then confirm on the computer. If they're not, press **They don't match**: someone may be in between, and pairing stops.

*Picture of the app: Pairing ends with six digits on both screens; matching them is what proves nobody is in between.*

The six digits are the important part. They are worked out on each device from the key the two just agreed. If someone had slipped between the phone and the computer, each would have agreed a different key with them, and the digits wouldn't match. Comparing them with your own eyes is what makes pairing safe.

**Keeping the phone reachable.** Android stops apps it thinks are idle. So that texts keep reaching the computer overnight, let Uplink run in the background: **Settings › Computers › Battery use** explains how and opens the right Android page. While paired, a quiet "Paired with…" notification stays on the phone, because Android requires one for apps that keep running.

**Unpairing.** On the phone, Settings › Computers, press the computer, then **Unpair**. It stops showing your texts and its key is deleted. On the computer, the same is in Settings › Your phone, and **Clear what is kept** removes what it stored. Either way the computer opens again without the texts, and keeps everything else.

On the same Wi-Fi, the computer finds the phone by itself. Elsewhere, or on a network that blocks that, they talk through the relay. Each connection between them is freshly keyed.

#### The browser extension

Some chat networks have no official way in for other apps. Uplink signs in to those with your browser's own sign-in, the way their websites do, and the **Uplink keys** extension does that part for you. Sign in to them as you always do in Chrome, and every device signed in to your Uplink account is signed in too, with nothing to copy from one device to the next.

Today that covers Messenger, Instagram, Discord, X, Slack and Google Messages.

##### Adding it

The extension isn't in the Chrome Web Store yet, so Chrome adds it from a folder you download. Edge, Brave and other browsers built on Chrome take it the same way.

1. Download **uplink-keys.zip** from the site and unzip it somewhere it will stay, since Chrome loads it from there each time.
2. Go to chrome://extensions and turn on **Developer mode**.
3. Press **Load unpacked** and choose the folder. Pin Uplink keys from the puzzle-piece menu so it's at hand.
4. Click it and sign in with your Uplink username and password. If your account has a verified phone number, choose **Text me a code** and type the code it sends.

##### Using it

Sign in to a network in that browser. Discord and Slack need one of their pages opened once after signing in. A few seconds later the extension seals that sign-in and hands it to Uplink's relay. Each of your devices picks it up, switches on that network's plugin, and signs in. When the site refreshes your sign-in, it's sent again by itself. If a synced sign-in fails on a device, that device retries after five minutes, thirty minutes, three hours and twenty hours.

**Google Messages** has its own button, **Set up Google Messages**. After you allow the extension in Incognito, it opens its own private window on Google's sign-in, takes the sign-in once you have signed in, and closes the window. On the device you want it on, Google Messages' setup offers **Use the Google sign-in from your browser**, and Google Messages on your phone asks you to tap an emoji to confirm.

##### What it can see

- Only the sign-in cookies of those networks, and the sign-in Discord and Slack send with their own requests. Nothing from other sites, nothing from the pages themselves.
- Discord and Slack tokens are held only in memory while you are signed in; for cookies it keeps a fingerprint rather than the cookie, and it forgets them on Sign out.
- What it sends is sealed with a key made from your recovery words. The relay keeps one sealed copy and can't open it.
- Your password is used the moment you type it and never kept.

> **Note.** These are your own sign-ins to those services, used the way their websites use them. The services don't officially allow other apps, and may sign you out or limit your account.

#### Finding your way around on a computer

##### The rail and Home

Down the window's left side is the **rail**: at its top, the Uplink logo, which is **Home**. Pressing Home from anywhere closes a circle, Settings, the Archive or an open chat and shows your conversations. Below Home are your circles, as round pictures, and below those the rest of the app. Hover over any of them for its name.

##### Back and Forward

Like a browser, Uplink remembers where you've been: conversations, the Archive, a circle and its space, Settings and the Plugins page at a section. **Back** and **Forward** arrows sit in the title bar on a Mac and Windows; **Cmd+[** and **Cmd+]** (Ctrl on Windows and Linux) and a mouse's side buttons do the same. Back first closes whatever is open over the page, such as a picture or a menu.

##### The title bar

On a Mac and Windows, the strip across the top of the window is more than a title. On a Mac the window's name is whatever is open: the circle you're in or the conversation you're reading, or just Uplink. Windows gets the same strip, with Uplink's own minimise, maximise and close buttons.

From the window buttons along, the strip holds:

- **Back and Forward**, and a button to **hide the list** beside a conversation (also **Cmd+\**).
- **The VPN globe**, coloured by the VPN's state and showing the flag of where you appear while it's on. Chapter 27 describes its popunder.
- **The shield.** This is the privacy and relay indicator in one. It is green while your address is hidden from the people you talk to. It's ringed in the warning colour when the relay is down, or when the app has fallen back to your circles' relays. Its tooltip says whether your address is masked and which relay is in use. Pressed, it grows to show the relay's dot, city and ping, over a popunder with:
  - **Privacy**: switches for **Mask my IP address** and **Route through Tor** (where the build has Tor).
  - **The relay map**, where pressing a relay moves you to it.
  - **Your relays**, **Relay settings**, and **Show in the title bar**.
- **Your Stardust** count, with its twinkling star, which opens the Stardust sheet.
- **Share feedback**.

*Picture of the app: The shield's popunder in the title bar: the privacy switches over the relay in use and the map.*

Earlier versions had separate bubbles for the IP mask, Tor and the relay; since 0.13.38 they are one shield.

##### Menus and the mouse

A right-click opens a small menu at the pointer, flipping back from the window's edges. Menus opened another way, by a left click, a key or a finger, are sheets from the bottom as on a phone. Resting the mouse on a message for half a second brings up a small action bar: three quick reactions, Reply, Reply in thread, Edit on your own messages, and "…" for the full menu. Text in every message box can be selected with the mouse: drag to select, double-click for a word, triple-click for the line, shift-click to extend.

Drag files onto a Files space or a conversation to send them. Paste a picture to attach it.

#### Calls on a computer

Calls are covered in full earlier in the book, but a few things are particular to computers.

**The mini window.** **Cmd+Shift+O**, or the button in the call's dock, shrinks the call into a small window that floats above every other window, with faces, **Mute**, **Deafen** and **Leave**. Press it again to go back. It's for keeping a call in view while you work in other apps.

*Picture of the app: The remote control for a call running on another of your devices, with Switch to this device.*

**Controlling a call from another device.** If you're in a call on your phone and sitting at your computer, the computer shows a pill over every page saying which device the call is on, with a microphone toggle. Pressed, it opens a remote control with a large mute button, Deafen, the call's volume on that device, Leave, and **Switch to this device**, which moves the call to the computer. The same works the other way round.

**Sound on a Mac.** On a Mac, if you're using a Bluetooth headset that dropped into its low-quality call mode, a line under the call's status says so and offers one press to use the Mac's own microphone instead, which keeps the headset in its good mode. A headset's muted microphone is released after a few seconds so the headset can switch back.

**Lower other sounds in calls.** Off unless you choose it, under Settings › Voice and video. On a Mac, leaving it off means Apple's voice processing isn't used, so other apps aren't turned down during calls. On Windows, Windows itself turns other apps down during calls according to its own Communications setting; a row there, **Open Windows' sound settings**, points you to "Do nothing".

#### Voice messages

Click the microphone beside the message box, in any kind of chat. The box becomes a recorder: a red dot, the time it has run, a meter of how loud you are, and the most it can run. **Send** sends it, the bin throws it away; **Enter** and **Esc** do the same. The first time, the computer asks to let Uplink use the microphone. A text's voice message is sent by the phone and can be as long as the carrier allows; anywhere else, up to five minutes. They are the same kind of clip a phone records, so phones play them and the computer plays theirs. Linux records voice messages too.

#### Keyboard shortcuts

On a computer, and on a phone or tablet with a keyboard, the app can be driven from the keys. Below, Cmd is Ctrl on Windows, Linux and a phone, and Option is Alt.

| Shortcut | What it does |
|---|---|
| Cmd+K | Jump to a conversation, or to a place in the app, by typing its name |
| Option+Down / Option+Up | Next or previous conversation in the list |
| Cmd+F | Search the conversations |
| Cmd+N | Start something new: a chat, a group, a space or a circle |
| Cmd+Shift+R | Mark everything in the tab shown as read |
| Cmd+\ | Show or hide the list beside a conversation |
| Cmd+W | Close the conversation or page beside the list |
| Cmd+[ / Cmd+] | Back / Forward |
| Cmd+1, 2, 3, 4 | Messages, Contacts, Archive, Spaces |
| Cmd+5 | Plugins, in Settings |
| Cmd+, | Settings |
| Cmd+/ | The list of shortcuts |
| Cmd+B / Cmd+I / Cmd+E | Bold / italic / code |
| Cmd+Shift+X | Strikethrough |
| Cmd+Shift+P | Spoiler, hidden until pressed |
| Cmd+Shift+B | Quote the line |
| Cmd+Shift+M | Mute or unmute in a call |
| Cmd+Shift+D | Deafen or undeafen |
| Cmd+Shift+E | Leave the call |
| Cmd+Shift+O | The mini window |
| ` (backtick) | Push to talk, held, while push to talk is on |

Up in an empty message box loads your last message for editing. Enter sends and Shift+Enter starts a new line (or the other way round, if you change it in Settings › Messages). Esc closes a picture or menu.

*Picture of the app: Settings › Keyboard shortcuts; press any shortcut to give it other keys.*

Every shortcut can be moved in **Settings › Keyboard shortcuts**: press a shortcut, **Change the keys**, press the keys together, and **Save**. If another shortcut already has those keys, it says so; saving moves them over and leaves the other on no key. **Use no key** turns one off, **Put back** returns it, and **Put every shortcut back** resets them all. Copy, paste, cut, select all, undo, redo and quit can't be taken. A shortcut on a single key, like push to talk, waits while you're typing so the key still types. Shortcuts are kept per device.

#### Notifications on a computer

On a Mac, a message from a friend, or a text through your paired phone, shows a native notification with who wrote and what, but only while Uplink is behind another window: if you're looking at the app, a notification would be noise. Notifications clear themselves once the message is read on any of your devices. The Dock icon shows the number of unread items, counted the same way the app's own navigation counts them, and a friend's message plays the message sound.

Windows and Linux don't yet show notifications for messages, and networks and mentions don't notify on computers yet.

#### Opening links privately

Some networks, Google Messages in particular, need a browser sign-in to set up. Where that happens on a computer, Uplink opens the page in a private window of a browser you have, trying Firefox, Chrome, Edge, Brave and Vivaldi in turn, so the sign-in doesn't mix with your everyday browsing. Safari can't be opened privately from another app, so on a Mac with only Safari it tells you instead.

#### Uplink in a browser

Uplink also runs in a web browser, at satellite.im/app, with nothing to install. It has friends and direct messages, circles, spaces, calls and Files spaces. It is useful on a borrowed computer or a work machine where you can't install apps.

A browser is a more limited place, so a few things differ:

- **Signing up asks for a password**, because a browser keeps no recovery words. Everywhere else, sign-up asks only for a username.
- **No Uplink wallet**, since its key is never made in a browser; a connected WalletConnect wallet works.
- **No Tor, no Direct, no local network, no VPN, no hosted relay**: each needs the app's native core.
- **No Plugins page** for installing plugins.

#### Updates

Uplink updates itself.

- **Where automatic updates are on and the copy can install itself**, the update downloads quietly. When it's ready, "Uplink X is ready" appears with **Relaunch now**. On a computer's wide window this shows as a tab over the open chat's message box, with the version and its progress and a cross that dismisses it for that version. An update interrupted by a restart is fetched again when the app starts.
- **Where it can't install itself**, it says the update "is out" with **Update now**.
- Computers check **every hour**.
- On Windows and Linux an update is taken only if it is signed with Uplink's release key. An unsigned one is never downloaded.

Settings › About holds **Automatic updates** and **Check for updates**.

##### On Linux

How a Linux update finishes depends on how you installed it:

- **The .tar.gz**: the new version is unpacked beside the old. **Restart to update** in Settings swaps it in, or it happens the next time you open the app. The folder you unpacked into must be yours, such as one in your home folder.
- **The .deb**: installing a package needs your password, so the app can't do it alone. It downloads and checks the new package, then shows the one command that installs it, with **Copy the install command**. Paste it into a terminal, then open Uplink again.

On tiling Wayland desktops, Uplink hides its own header bar, since the desktop manages windows itself.

##### When an update is required

*Picture of the app: The rare full-screen page that covers a version too old to keep up, rather than letting messages go missing.*

Very occasionally, a version of the app becomes too old to keep working with Uplink's relays, usually because something about how messages are sealed changed. Rather than quietly losing messages, the app then covers itself with a full-screen page, **Update Uplink to keep going**, with **Update now**, **Relaunch now**, **Try again**, and **Download from satellite.im**. Computers restart into the update by themselves unless it needs a password. This applies on Android, Mac, Windows and Linux.

##### What's new

The first time the app opens after an update, **What's new** lists what the update brought, a line for each thing, in plain words. If you missed it, it's in **Settings › About › What's new**, along with every earlier release's lines.

#### In short

- Uplink runs on Mac, Windows and Linux as a device of its own. Linking an Android phone is optional and adds its texts; one account on both keeps the rest the same. Pairing is safe because you compare six digits.
- The Uplink keys browser extension signs your devices in to Messenger, Instagram, Discord, X, Slack and Google Messages from your browser.
- On a Mac and Windows the title bar holds Back and Forward, the VPN globe, the privacy shield with the relay map, Stardust and Share feedback.
- The mini window keeps a call above your other windows, and a call on one device can be controlled from another.
- Every shortcut can be moved. Updates install themselves and are signed. A too-old version says so and updates before going on.
- The browser version at satellite.im/app has most of the app, without the things that need the native core.

### 29. Under the hood

You don't need to know how Uplink is built to use it. But if you have read this far, you may be curious, and a little knowledge of the machinery explains a great deal of the behaviour described in earlier chapters: why some features exist on one platform and not another, why the relay can't read your messages, why a computer paired with a phone behaves differently from one on its own. This chapter is a tour for people who don't write code. Where it names a folder or a repository, that is only so you can find it if you want to look.

#### One app, many places

Uplink is one app. The same program, written once, runs on Android phones, iPhones, Macs, Windows PCs, Linux computers and in a web browser. It is written in Dart, using Flutter, Google's toolkit for drawing the same screens on every platform. The screens themselves are drawn with **Glacier**, Uplink's own kit of buttons, rows, sheets and switches; the pictures in this book are drawn from the same pieces.

Around that one app sit a few other programs:

- **The relay**, a small server program, also written in Dart, with nothing beyond Dart's own library. It is what chapters 25 and 26 describe.
- **Native pieces** for each platform, for the things only the platform can do: on Android, reading and sending texts and showing notifications; on a Mac or a PC, recording calls, live captions and voice messages.
- **A network core in Rust**, a fast, careful systems language. It carries the Direct route's links between devices, runs Tor, runs the VPN's WireGuard tunnel, and does the heavy arithmetic of post-quantum encryption.
- **A voice library in C**, which removes noise from your microphone, evens out its level, and does the voice changer's effects.
- **Bridges** in Go, small helper programs the app runs beside itself, one for each chat network that needs one: Google Messages, Signal, WhatsApp, Matrix, Messenger, Instagram, Discord, X and Slack.
- **The browser extension**, which carries your sign-ins to those networks from your browser to your devices.

#### The same screens, answered differently

Here is the idea that explains the most. Every screen in Uplink asks one object for what it needs: the conversations, a thread's messages, sending, the settings. That object passes each request on to whichever "answerer" is in charge on this device. The screens never know which one it is. Changing the answerer changes how the app works, while everything you see stays the same.

| On this device | Who answers the screens |
|---|---|
| An Android phone | Android itself, for texts, through the phone's own SMS database, with Uplink's own network wrapped round it for friends and circles |
| An iPhone, a computer on its own, or a browser | The app alone: its own network and nothing from a phone |
| A computer paired with a phone | The phone: each request becomes a sealed message to it |
| A paired computer given its own identity | The computer for friends and circles, the phone for texts |

That is why a computer paired with your phone shows your texts and one on its own doesn't, without the screens being any different. It is also why Uplink keeps **no copy of your texts** on Android: they live in Android's own SMS database, which is why you can switch texting apps without losing anything.

*Picture of the app: A paired computer asks the phone for its texts, which is why the phone needs to stay reachable.*

#### A message's journey

Following one message from your thumb to your friend's screen shows how the parts fit together.

1. **You press Send.** The app stores the message in the conversation at once, so it is there whether or not it has gone yet. That is the clock you see beside it.
2. **It becomes an envelope**, a small structured message with a kind: a text, a reaction, a call's setup, a room's chat, and so on.
3. **The switchboard seals it.** The switchboard is the part that chooses how each thing travels. Before anything leaves the device, it seals the envelope. Where your friend's devices have offered fresh keys, it seals it for **forward secrecy**: a key pair made for this one message, wrapped for each of their devices, so that stealing a device later doesn't open old messages. Where post-quantum encryption is in use, a second, quantum-resistant key is agreed beside the usual one, and both are needed to open it. The sealed result is wrapped as a packet: a byte or two saying what it is, your app's 16-byte name, and the sealed envelope.
4. **A route is chosen.** The switchboard tries the routes in order: the relay, then Direct, then the local network, then SMS, then LoRa. It skips any that is off, isn't up, can't reach this person, can't hold a packet this size, or costs money for something not worth it.
5. **The relay passes it on, or keeps it.** The relay hands the packet to your friend's connected devices. If none are connected, it keeps the packet and says so, and your friend's closed app is woken: an Android phone by an empty data text, at most one every ten minutes, an iPhone by a push. If the friend is on another relay, the packet is passed across to it.
6. **It arrives.** Your friend's app joins the packet's pieces if it came in parts, opens it with the key it names, drops it if it has seen it before, and answers. Your app marks the message **delivered**: two ticks.
7. **Later**, if you both have Direct on, your two devices compare notes over a direct link on which messages went between you and when, and anything one never got is sent again straight.

At no point did anything between the two devices hold a key that could open the message. The relay carried something it couldn't read, which is the whole design.

##### A call

A call works differently, because sound and video are a stream, not a message. When you join a call in a space, the app joins the space's room on the relay. The room tells it who is there and, where the relay has a call server, hands it short-lived credentials for it. Your app then makes a connection to each person in the call using WebRTC, the same technology browsers use for video calls, exchanging the details sealed with the space's key.

Every call starts through the relay's call server (TURN), which passes packets it can't open and hides each person's address from the others. Only between friends, with Direct on, may a call go straight from device to device. From there the sound and picture go between the members' devices, never through the relay's main program. The relay carried the setup and carries none of the call. Every two seconds each device looks at its connections and quietly repairs any that failed, which is why a call usually recovers by itself from a dropped connection without anyone leaving and rejoining.

#### Your account in the machine

Your identity is a key pair, made on your device from your twelve recovery words. The public half is who you are to everyone else: your account's address is made from it, and your friends' apps hold it, which is why a relay can't swap your friend for someone else. The private half never leaves your devices. Your password protects a sealed backup on the relay, so that a new device can sign in with your username and password instead of the words; the relay keeps the backup but can't open it.

Usernames, linked handles and phone numbers are kept on the relay as hashes, scrambled one-way, so the relay can answer "is this name taken" without holding a readable list.

#### The two APIs

An API is a way for one program to talk to another. Uplink has two, both documented in full in its developer docs, and both available as a Postman collection, a file that API tools can import to try every call.

##### The app's API

The app's own API lets a script or another program control a running copy of Uplink: list and read conversations, send a message, mark things read, archive, pin and mute, read your other networks' chats and reply in them, list and switch plugins, read presence, and even open screens or show a toast. There are about forty-five methods, each a simple request with a JSON body that answers with a result or an error.

It is off until you turn it on, and it lives in developer mode. Developer mode appears after you tap **Settings › About › Version** twelve times. Then **Settings › API** offers two ways in:

- **On this device**, at a local address (127.0.0.1, port 8765 unless you change it), for whoever holds its token. Copy the token from the API page; every request carries it.
- **Through the relay**, sealed, from anywhere, for whoever holds its connection string.

*Picture of the app: Settings › API, in developer mode: the app's API on this device, or through the relay, both off until turned on.*

##### The relay's API

The relay speaks plain web requests for most of what isn't the hub: Files spaces' pieces, invite words, sign-in links for networks, feedback, the Marketplace, bounties and Stardust, and serving the app in a browser. Anyone may read what is public, like the Marketplace's catalog. A Files space's routes need its token. Anything that changes something is signed with an install's own key over the request's method, path, time and body, so the relay knows it came from that install and wasn't altered.

The hub itself, where apps sign in and pass packets, is a WebSocket: a connection that stays open in both directions. Its protocol, signing in with a key, packets, presence, rooms and the directory, is written out in the developer docs too.

#### Plugins

Plugins are how Uplink grows without every feature living in the core. Some are built in, like Record call, Scribe or the Wallet, and simply off until you add them. Others come from other developers through the Marketplace.

A plugin from another developer is a single file in a format called ghost-plugin/1: a JSON document that describes, in data rather than code, what the plugin does. It can sort texts into tags and tabs, find phrases and tokens in incoming messages (a six-digit code, a tracking number), add buttons and menu lines, and say what it needs permission for. Because it is a description rather than a program, a plugin can only do what the format allows, and the app tells you exactly what before you add it. Chapter 20 covers building one.

*Picture of the app: Settings › Developer, where you load a plugin you are writing and read what went wrong.*

#### Where the source is

Uplink's source is public. The whole app is published as a snapshot with each release, at github.com/UplinkMessenger/Uplink, buildable as it is. Since December 2026 its parts are repositories of their own under UplinkMessenger, each where that part is written from then on, and the app holds them as it is built:

| Repository | What it is |
|---|---|
| glacier-flutter | Glacier, the kit the screens are drawn with |
| uplink-icons | The app's icon sets |
| uplink-notes | The Markdown editor the Notes page uses |
| uplink-crypto | The message cryptography: sealing, forward secrecy, post-quantum keys, the account's keys |
| uplink-routes | The routes that need no internet: the local network and LoRa radios |
| uplink-voice | The voice and video engine: calls' connections, the microphone's processing, a shared screen's sound, recordings' mixes and pictures |
| uplink-plugin-kit | The plugin file format, its checks, its phrases and the review signature |
| uplink-relay | The relay server |
| uplink-p2p | The Rust core: direct links, Tor and post-quantum keys |
| uplink-voicefx | The voice library in C: noise removal, gain, voice effects |
| uplink-bridges | The Go helpers for other chat networks |
| uplink-keys-extension | The browser extension |
| uplink-docs | These docs and this book |

What stays in the app's own repository is the app itself: its screens, texts, circles and spaces, Settings, the switchboard that picks a route with the relay and Direct routes, and the platforms' native pieces.

The app's design notes for its larger features live in a docs folder in the source: how the network works, forward secrecy, post-quantum encryption, circle relays, starting over with new keys, the Stardust token and more. They are written for maintainers, but they are plain prose, and the best next step for anyone who wants to go deeper than this chapter.

*Picture of the app: Settings › About: the Version row is the one to tap twelve times for developer mode.*

#### How it is tested

The app has a large suite of automated tests, run before every release, covering everything from the bytes of a sealed packet (checked against the Android side so both seal identically) to how screens look: screen tests are held to reference pictures, and the Figma design file of the app is generated from those same pictures, so the design and the app can't quietly drift apart. A test also checks that every language's translation is complete whenever a phrase is added, across the 28 languages the app speaks, four of which (Arabic, Persian, Hebrew and Urdu) are drawn right to left with the whole layout mirrored.

#### In short

- Uplink is one Flutter app for six platforms, plus a small Dart relay, a Rust network core, a C voice library, Go bridges for other networks, and a browser extension.
- Every screen asks one object for what it needs; which device answers is what makes a phone, a paired computer and a computer on its own behave differently.
- A message is sealed on your device, chosen a route by the switchboard, carried by a relay that can't read it, and opened only by your friend's devices.
- Calls are set up through the relay and carried by WebRTC, through the relay's call server unless both are friends with Direct on.
- The app's API and the relay's API are documented, with a Postman collection; the app's is off until turned on in developer mode.
- The source is public, in one snapshot repository and thirteen part repositories under UplinkMessenger.

### Appendix A: Every setting

This appendix walks through Settings from top to bottom as it stands in version 0.13.43, one line for each place and what it holds. It is meant for looking things up rather than reading straight through. Two things make Settings easier to use than any list:

- **Search.** The field at the top of Settings finds any choice by its name, including choices inside plugins and on pages several levels down. Typing "Tor", "PIN" or "fastest" goes straight to the row.
- **Rows open pages.** Where a row has a switch and also a page of its own, pressing the switch turns it on or off, and pressing the rest of the row opens its page.

Some sections appear only where they make sense. Sections about texts are on an Android phone only. A computer has its own sections in place of **This phone**. Developer and API appear only in developer mode.

*Picture of the app: The top of Settings, with search above everything; Plugins comes first.*

#### Plugins

The first row of Settings, and a whole page of its own. It used to be a separate Marketplace in the rail.

- **Discover**: plugins you can add, built in or from other developers, on shelves.
- **Yours**: the plugins you have added, each opening its own page of choices.
- **Updates**: new versions of your plugins waiting, with a count on the row.
- **Make your own**: how to build a plugin, and the submission form.
- Each plugin's settings live on its page here: the Wallet, Record call, Scribe, Translate, Spam filter, Human check, Game activity, Music activity, Notion, Spotify, Claude for a circle's admins, the networks such as Telegram and Signal, and the rest. Searching Settings for a plugin, or for one of its choices, opens it.

The Plugins page isn't offered in the browser version of the app.

#### Me

- **Me** holds you:
  - **Profile**: your name, picture, banner, status, and your look (nameplate, picture border, name effect, profile effect, frame).
  - **Show me as**: Online, Away, Busy or Invisible.
  - **Your number**: verifying your phone number with a texted code.
  - **Your handle**: your username.
  - **Account**: your password (or **Set a password** if you never chose one), your recovery words (**See the words again**), the devices signed in to your account, and signing out (**Sign out and delete everything here**).
  - **Linked accounts**: Discord, X, Telegram, GitHub and others you have linked, to show on your profile and help friends there find you.
  - **Encryption key** and **Being found**: whether people who have your number can find you on Uplink.
  - **Your data**: **Remove everything about me**.
  - A row saying **Your account moved to new keys** appears after you started over on another device, with "This wasn't me" for 24 hours.
  - A **Not on your list** warning appears if a device holding your words isn't on your account's list.
- **Friends joining**: handles you watch for on other networks, and who among them has joined Uplink.

#### Appearance

- **Appearance**:
  - **Look**: Uplink (with its Mist and Lamplight packs) or Sharp; **Make your own look**, **Paste a look's code**, **Open a look from a file**, and **Custom CSS**.
  - **Theme**: System, Light or Dark.
  - **Bubbles**: the colour of your own message bubbles.
  - **Text**: the font (Default, or Readable, drawn in Atkinson Hyperlegible Next) and **Text size**, from 80% to 150% in steps of 5, for every word in the app.
  - **Profile picture borders in chats**: on, or only while the pointer is over a picture.
- **Language**: the app's language, or Automatic to follow the device; 28 languages, four of them drawn right to left.
- **Chat background**: a background for every conversation.
- **Emoji**: the emoji set (this phone's own, Noto, Twemoji, OpenMoji or Outline), and **Large emoji** for messages that are only emoji.
- **Effects**: **Message effects** on or off, and every screen effect to preview.
- **Sounds**: on or off, a **New message** and **Ringing** preview, and **Loudness of the other sounds** with **Hear it**. Everything but ringing and a new message plays at a third of full loudness by default.

#### Keyboard shortcuts

Every shortcut in groups (Calls, Go to, Conversations, Writing), each pressable to give it other keys or none, and **Put every shortcut back**. Push to talk is switched on here too. Shortcuts are kept per device.

#### Messages

- **Messages**:
  - **RCS** (Android): Set up RCS, the Google Messages connection, and using it on a Mac or PC.
  - **Writing**: **Enter sends**, **Faces to emoji** (turns :D and <3 into emoji, on by default), and **Ask before a slide deletes**.
  - **Summaries**: **Summarize unread conversations**, using the device's own model where it has one.
  - **Reactions**: **Attach reactions to messages**, for texts with people who don't have Uplink.
- **Receipts** (Android): ask for **Delivery reports** and send **Read receipts**, and what the clock, one tick, two ticks and the lock beside a message mean.
- **Notifications** (Android): **Notifications** and **Sound and vibration**, **Message previews**, the **Copy code button** on sign-in codes, **Mentions in spaces**, **Joins in circles**, **Conversation bubbles**, and, beside Google Messages, showing Uplink's notifications in place of Google Messages' and making Google Messages' silent. **While the app is closed** explains keeping Uplink able to be reached.

#### Voice and video

- **Devices**: Microphone, Speaker or headset, and Camera.
- **Volume**: **Microphone level** and **Output**.
- **Sound**: **Noise suppression**, **Echo cancellation** (off for headphones only), **Automatic gain**, **Stereo**, **Music mode** (the microphone as it is, for music, with headphones), **Quality** and **Bit rate** (up to 510 kb/s stereo), and **Lower other sounds in calls** where the computer supports it, with **Open Windows' sound settings** on Windows.
- **Video quality**: the most a picture is sent at, up to 4K where the camera and connection allow.
- **Test**: **Hear yourself** through the chosen speaker.
- **Calls with friends**: **Straight to friends**, on devices without the Direct route.

Volume, noise suppression and devices change at once; the rest from the next call.

#### Security

One short page: a shield counting the protections that are on (post-quantum, IP masked, hidden from the relay, app lock), then a switch for each. Pressing a row opens its own page.

- **Post-quantum encryption**: on by default; its page, **Encryption method**, sets Post-quantum or Standard side by side, with what each costs.
- **Mask my IP address**: calls and links with friends only through the relay and link helpers, so nobody you talk to learns your address. Its page also holds **Hide it from your relay too** and, while going through another relay, **Two hops**.
- **Route through Tor**: everything Uplink connects to goes through Tor, so your relay doesn't learn your address either. Not in a browser or on an iPhone.
- **Route through another relay**: a second relay carries your connection to yours; its address is typed the first time.
- **Lock the app**: a PIN of 4 to 8 digits, **Unlock with fingerprint or face**, **Lock after** (at once, 1 minute, 5 minutes or 1 hour), **Change PIN** and **Lock now**.
- **I think a device of mine was copied**: **Start over with new keys**.
- **Encrypted texts** (Android): encryption for texts with one person, **Find people who have Uplink**, **This phone's key** and **New key for this phone**.

*Picture of the app: Settings › Security: a switch for each protection, and Start over with new keys below.*

#### VPN

Beside Security. The switch and its state, **Exit relay** (where you leave through, with pings), **This month** (data used, when it starts again, and data bought), **Buy more** (1, 5 or 20 GB for Stardust), and **Signed by** (the wallet that signs connections). On Android, Mac, Windows and Linux.

#### Privacy

- **Share usage**: whether the app tells Uplink's analytics what you do in it, never what you write. On unless you switch it off.
- **Blocked**: people you have blocked.
- **Reports you've made**: what you reported, and what happened.
- **Archived**: archived conversations.

#### This phone

On an Android phone:

- **Texts**: Uplink as your texting app, or beside Google Messages, coming from another texting app, and **Picture messages** with a report to copy when one fails.
- **Android**: default apps, **Allow restricted settings** until the app is on the Play Store, contacts and phone number permissions, and **Android's store of texts**.
- **Ghost Keyboard**: **Offer sign-in codes to Ghost Keyboard**.
- **Computers**: pair and unpair computers, and **Battery use** to keep the phone reachable.

On a computer, this group holds the computer's own section, with pairing to your phone.

#### Routes

A summary card, then a switch for each route; each row opens its own page.

- **Relay server**: Uplink's relays with their pings and the map, **Use the fastest relay**, **Your relays** (up to twenty added by address), a relay of your own by address with **Check it and use it** and **Go back to Uplink's relay**, **Show in the title bar**, and **Run a relay, earn Stardust**.
- **Direct**: on or off, and **Only through link helpers**.
- **Local network**: on or off, and what it has found.
- **SMS** (Android): data texts when the relay can't be reached.
- **LoRa**: the board, its port or address (**Use this board**), and the friends heard on the mesh.
- **Checking the relay**: what was checked and when, and **Check now**.
- **People you can reach**: each person with the routes that last carried something each way; press one to send a test.
- **Lately**: how recent messages went.
- **Invite someone by text**.

*Picture of the app: Settings › Routes, a short page of switches whose rows open each route's own page.*

#### Host Relay

On a Mac, Windows, Linux and Android. The wizard (storage, traffic, circles, shares, pass phrase) the first time, then the dashboard: chips, six tiles, the chart, your circles and their offers, **Limits** behind **Edit**, activity, and how it is reached. Also **Share with everyone on Uplink**, **Uplink Relay** (**Download Uplink Relay**, **Run it in Uplink Relay**, **Run it in Uplink instead**), **Manage a relay on another device**, and **On the relay map**.

#### About

- **About**: **Version** (tap it twelve times for developer mode), **What's new**, the welcome walkthrough again, **Help and docs**, **Privacy policy**, **Terms of use**, and **Licences** for the emoji sets, icons and the rest.
- **Updates**: **Automatic updates**, **Check for updates**, **Update now** when one is waiting, and on Android **Allow installing updates**. On Linux, **Restart to update** or **Copy the install command**.

#### Developer

Hidden until twelve taps on Version.

- **Developer mode** switch.
- **Plugins in development**: load a plugin from a file, a link or the clipboard, reload it, and read its errors.
- **Navigation**: how you move around the app: the rail with circles (the default), one dock, or a changing dock.
- **Report**: the app's log, with **Copy the report**, **Share the report** and **Clear the log**.

#### API

In developer mode. The app's API on this device (at 127.0.0.1, port 8765, with a token to copy), and through the relay from anywhere, each off until turned on.

### Appendix B: Glossary

The words this book uses, in alphabetical order. Where a word means something particular in Uplink, the definition gives that meaning.

**Add-me link.** A link, at satellite.im/add/, that adds you as a friend when someone opens it. It carries your account's key after a # sign, which browsers never send to any server, so whoever opens it adds you and nobody else.

**Admin.** A member of a circle given the power to manage most of it: spaces, roles below their own, members, invites. Only the owner is above an admin.

**Admins only.** A setting on a voice space that shuts its call to everyone but the owner and admins. The relay enforces it, not only the app.

**Alpha.** The testing stage Uplink is in. Alpha testers try new versions first and gather in the Alpha testers circle.

**API.** Application programming interface: a way for one program to talk to another. Uplink has two, the app's (to control a running app from a script) and the relay's.

**App lock.** A PIN, and optionally your fingerprint or face, that must be given before the app shows anything. It is a lock on the screen, not on the data.

**Archive.** Where conversations go when you archive them: out of the list but not deleted. A new message brings one back.

**Badge.** A small mark beside someone's name: the verified-number badge, or one of the special badges (Uplink team, Founder, Bug hunter, Alpha tester, Helper, Supporter).

**Blend.** One space shared by up to eight circles: one chat and one call, each person tagged with their circle's name in its colour.

**Bound Stardust.** Stardust you were given (gifts, the welcome 1,000, invite rewards) that can be spent in the app but not withdrawn as a token.

**Bridge (network).** A helper program the app runs beside itself to reach another chat network, such as Signal or WhatsApp.

**Bridge (token).** The contract on Monad's test network that turns a voucher from the relay into Stardust tokens in your wallet.

**Circle.** A group of people with a sidebar of spaces: Uplink's equivalent of a server or a workspace. You make one, invite people, and give them roles.

**Circle key.** The key a circle's chats, calls and files are sealed with. A new one is made each week, and whenever someone is removed or banned.

**Circle relay.** A relay that a member runs on their own computer for the circles they choose, adding history, Files room, and resilience.

**Community relay.** A relay run by someone other than Uplink. It is its own place: friends can cross to it where both relays allow, but circles and calls stay on one relay.

**Cosmetic.** A piece you wear on your profile: a nameplate, a name effect, a picture border, a profile frame, a banner or a profile effect.

**Developer mode.** A hidden part of Settings, opened by tapping Settings › About › Version twelve times, with plugin development tools, the log and the API.

**Direct.** The route that links your device straight to your own other devices and your friends' devices across the internet, without a server in between.

**DM.** Direct message: a conversation with one friend, or a small group of friends, outside any circle.

**Encrypted texts.** SMS texts with one person, sealed end to end between two Android phones that both have Uplink.

**End to end.** Sealed on the sender's device and opened only on the recipient's devices, so nothing in between, the relay included, can read it.

**Exit relay.** The relay your VPN traffic leaves through, which decides the city you appear in.

**Files space.** A kind of space that holds a circle's shared files, sealed end to end, and can sync with a folder on a computer.

**Forward secrecy.** The property that stealing a device's keys today doesn't open messages sent in the past. Uplink seals each message with a key made for it, and devices make fresh keys every six hours of talking.

**Free Stardust.** Stardust that can be withdrawn as a token: earned, not given, and past any holding period.

**Friend.** Someone you and they both said yes to, by username or by number. Only friends can link with your device directly or see your address.

**Glacier.** The kit of buttons, rows and screens Uplink is drawn with.

**Grant.** An accepted offer of a circle relay, lasting ninety days and renewing itself.

**Graphite.** Uplink's own dark look: panels told apart by tone, darker grounds, and accents in the ink colour.

**Grouping.** A heading in a circle's sidebar that gathers spaces together. Spaces and groupings can be dragged to arrange them.

**Guest.** Someone who joins a call from a browser through a link, without an Uplink account.

**Held Stardust.** Stardust a relay earned, which becomes free thirty days later.

**Home.** The Uplink logo at the top of the navigation. Pressing it from anywhere returns to your conversations.

**Hop.** Going through a second relay to reach yours, so your own relay doesn't learn your address. Two hops goes through two.

**Hub.** The part of a relay that apps sign in to and pass packets through, over a connection that stays open.

**Human check.** A plugin that holds first messages from strangers until they answer a question.

**Invite word.** A short word for a circle, like satellite.im/c/bookclub, that anyone can type or open to join.

**Invisible.** Being shown as offline while you are online. Your device makes no direct links with friends while you are invisible.

**Lease.** The 24 hours a signed VPN connection lasts, within which it reconnects without signing again.

**Link helper.** A server that helps two devices find each other across networks and passes their sealed packets when no straight path can be made.

**Local network.** The route that links devices on the same Wi-Fi or wired network, with no server and no internet.

**LoRa.** Long-range, low-power radio. With Meshtastic boards, a route for small messages with no internet or phone signal.

**Look.** The app's overall style: Uplink or Sharp, or one you make and share as a code or a file.

**Marketplace.** Where plugins from other developers are listed after review, now found in Settings › Plugins.

**Mask my IP address.** The setting that keeps your network address from everyone you talk to, by sending calls and links through the relay.

**Meshtastic.** Free software that turns small LoRa radio boards into a mesh where every board passes packets on.

**ML-KEM-768.** The US standard for post-quantum key agreement (FIPS 203), used beside P-256 in post-quantum encryption.

**MON.** The coin of the Monad network, used to pay transaction fees. On the test network it is free from a faucet.

**Monad.** A blockchain network. The Uplink wallet and the Stardust token are on its test network.

**Mini window.** A call shrunk into a small window that floats above every other window on a computer.

**My files.** Your own private storage, sealed end to end, the same on all your devices.

**Nameplate.** A sculpted plate drawn behind your name in a circle's chat and members list.

**Notes.** One Markdown note, the same on every device, merged line by line.

**Official relays.** Uplink's own twenty relays, which act as one network.

**Open space.** A kind of space that is a call you walk around in: you hear people near you and gather in groups.

**Own room.** A private room that only your account's devices can enter, used to keep them in step when they are on different relays.

**P-256.** The elliptic curve Uplink's standard key agreement and account signatures use.

**Pairing.** Linking a computer with an Android phone so the computer shows the phone's texts, confirmed by six matching digits.

**Pass phrase.** The phrase that protects a hosted relay's key, needed to move it to another device.

**Ping.** How long a relay takes to answer, in milliseconds. Lower is nearer.

**Plugin.** An add-on that gives Uplink a new ability, built in or from another developer.

**Post-quantum encryption.** Sealing that stays safe even against a future quantum computer, by needing both ML-KEM-768 and P-256 to open a message. On by default.

**Prekey.** A fresh public key a device offers its friends so they can seal messages to it with forward secrecy.

**Presence.** Whether someone is online, away, busy or invisible, shown as a dot on their picture.

**RCS.** Rich Communication Services, the modern form of texting. Uplink uses it through Google Messages.

**Recovery words.** The twelve words your account's keys are made from. Whoever has them is you; keep them written down and private.

**Relay.** A server program that passes sealed packets between Uplink apps and keeps the meeting places: presence, rooms, the directory and files.

**Role.** A named set of permissions in a circle, with a colour, given to members.

**Route.** One way a message can travel between apps: the relay, Direct, local network, SMS or LoRa.

**Safety number.** Digits worked out from two people's keys; if both see the same, nobody is in between. Sixty digits between friends by username, thirty for encrypted texts.

**Scribe.** A plugin that turns a recorded call into words on your device.

**Shield.** The privacy and relay indicator in a computer's title bar, green while your address is hidden.

**Slow mode.** A limit on how often each person may post in a space, from 5 seconds to an hour.

**SMS space.** A space whose members include people without the app, who take part by text.

**Space.** A room inside a circle: text, voice, open, files or SMS.

**Stardust.** Uplink's own points, earned, given and spent in the app, and on the test network withdrawable as a token.

**Start over with new keys.** Replacing your account's keys and recovery words when you think a device of yours was copied, with friends, circles and files brought along.

**Switchboard.** The part of the app that seals each thing sent and chooses its route.

**System space.** A circle's space that lists joins, kicks, bans, admin changes and relay offers.

**Testnet.** A test version of a blockchain network, where coins have no value. The Uplink wallet and Stardust token are on Monad's.

**Thread.** Replies to one message, kept beside the chat instead of in it.

**TL;DR dashboard.** A page summing up the last 24 hours of your circles, DMs and chats, what you missed first.

**Tor.** A network that hides where your connection comes from by passing it through several volunteers' relays. Uplink can send everything through it.

**TURN.** A call server that passes a call's packets when two devices can't reach each other straight, and hides each person's address.

**Uplink Relay.** The Mac menu bar app that runs a circle relay with Uplink closed.

**Uplink wallet.** The wallet made from your recovery words, built into the app, on Monad's test network.

**Username.** Your @name, how people find you. Kept on the relay as a hash.

**Voucher.** The relay's signed promise that a wallet may claim an amount of Stardust tokens before a deadline.

**VPN.** Virtual private network. Uplink's sends its own connections out through a relay in another city.

**WalletConnect.** The standard way for apps to ask a crypto wallet to sign a transfer.

**WebRTC.** The technology calls are carried by, between devices or through a TURN server.

**WireGuard.** The modern VPN protocol Uplink's VPN uses.

### Appendix C: What's coming

Uplink is in alpha, and it moves fast: about sixty releases went out in the first eight days of December 2026 alone. This appendix lists what is built but not out yet, out only on some platforms, switched off for now, or running on a test network, as of version 0.13.43. Some of it will be out by the time you read this. The app's What's new, in Settings › About, is always the place to check.

#### Platforms

**The iPhone app.** An iPhone version is built, with friends, circles, calls, files, Notes and the rest. Its App Store listing and screenshots are prepared, but it hasn't been submitted for review yet. Two things will always differ from Android:

- **No texts.** Apple doesn't let apps send or read text messages outside the EU, so the iPhone app has no SMS, no encrypted texts and none of the text plugins.
- **No Stardust economy in the store build.** Apple's rules on in-app currencies mean the App Store version leaves out Stardust, the shop, and withdrawing Stardust as a token. Accounts made in the App Store version can be deleted from within the app, as Apple requires.

**Notifications on a closed iPhone.** Waking a closed iPhone needs Apple's push service, and messages arriving while the app is closed are still to come. Until then, an iPhone gets what was held for it the next time the app opens.

**Notifications on Windows and Linux.** The Mac shows native notifications for friends' messages and texts through a paired phone; Windows and Linux don't yet. Networks such as Telegram, and mentions in circles, don't notify on any computer yet.

**Signal and WhatsApp on Windows.** They work on a Mac; Windows is next.

**The Play Store.** Uplink is installed from its own site. Until it is on the Play Store, Android asks you to **Allow restricted settings** before it can be your texting app.

**The browser extension in the Chrome Web Store.** For now it is added from a downloaded folder in developer mode.

*Picture of the app: On an iPhone, the VPN page says plainly that it isn't there yet.*

#### Networks

**Bluesky and Mastodon.** Direct messages from both are built into the list of networks, marked Coming soon, and not yet started.

**Linking more accounts to your profile.** Linking Bluesky and Mastodon to your profile, so friends there can find you, is planned beside them.

*Picture of the app: Networks still to come are listed as Coming soon and can't be started yet.*

#### The VPN

- **On an iPhone**, the VPN needs Apple's signed tunnel extension, which isn't switched on yet. The page says "The VPN is coming soon on this device."
- **In a browser**, it isn't offered.
- **Buying data with money.** More data can be bought with Stardust today. Buying it with money is built but off; the app says "More data can't be bought yet".

#### Stardust and the wallet

- **The main network.** The Uplink wallet and the Stardust token are on Monad's test network, where coins have no value, and the token's contracts haven't been audited. There is no main-network token yet.
- **Relay rewards for traffic.** Relays that help the network are paid for being up. Pay for what a relay carries is designed in but not used yet.

#### Relays

- **Uplink Relay for Windows and Linux.** The menu bar app is Mac only. A Windows version, and one with a window on Linux, are coming; until then, host a circle relay in Uplink itself on those computers.
- **Circles, spaces and calls across community relays.** Friends can cross between relays that talk to each other, but a circle, a space or a call is a room on one relay, and who's online doesn't cross either.
- **Devices split between relays.** Your devices stay in step through their own room on Uplink's relays. Two gaps remain: a third device sometimes catches up rather than getting copies at once, and devices split between Uplink's relays and a self-hosted relay don't meet in the own room.

#### Security

- **Post-quantum everywhere.** Post-quantum encryption covers messages between friends, copies to your devices, groups and circles. Still standard: the sound and picture of calls (sealed by the call itself), texts over SMS and LoRa, and the key that proves who you are.
- **Starting over with new keys** moves friends, circles and My files. Friends on very old versions don't get the new friend request, and Files spaces outside circles aren't moved yet.

#### Routes

- **LoRa on an iPhone**, which would need Bluetooth, and **on Windows by USB**. A board on Wi-Fi works from Windows today.
- **Direct and the local network on an iPhone and in a browser.** Both need the app's native core, which those builds don't have; a Straight to friends switch covers calls there.

*Picture of the app: Where a board can't be plugged in, one on your Wi-Fi still works by its address.*

#### Plugins and building them

- **The Marketplace for other developers' plugins** has its pages written; the developer docs mark each part Coming soon until the release that opens submissions to everyone.

#### Set aside

Not everything weighed is planned. I2P, another anonymity network like Tor, was looked at in December 2026 and left for now. Tor and the relay hop cover the same need.

#### Want something not on the list?

Say so in the Alpha testers circle, or with **Share feedback** from anywhere in the app. Many of the features in this book began as one person's request there.

---

This book on the web: https://uplinkmessenger.com/docs/the_book/
