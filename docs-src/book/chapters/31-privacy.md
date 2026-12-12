# 24. Privacy and staying in control

The last chapter was about the seal on your messages. This one is about everything the seal does not cover, and the choices Uplink gives you over it. Even a perfectly sealed message travels from somewhere, at some time, to someone. Devices get lost and copied. Apps report how they are used. People misbehave. For each of these there is something in the app you can do, and most of it lives in one place: **Settings › Security**.

## The Security page

Settings › Security is one short page, laid out like a VPN app's. At the top, a shield counts how many protections are on: post-quantum encryption, your IP address masked, your address hidden from your relay, and the app lock. Below it, each protection is a row with a switch:

- **Post-quantum encryption**, on by default (previous chapter).
- **Mask my IP address**.
- **Route through Tor**.
- **Route through another relay**.
- **Lock the app**.

Pressing a row's switch turns it on or off. Pressing the row itself opens a page of its own that explains what it does, what it costs, and its finer choices. Below the switches are **Encrypted texts** (your key for sealing texts, and the hello that finds who has Uplink) and the row **I think a device of mine was copied**, which starts over with new keys.

<figure>
<m-screen title="Security" back>
  <m-section><m-row icon="shield-check" hue="purple" label="2 of 4 protections on"/></m-section>
  <m-section><m-row icon="atom" hue="purple" label="Post-quantum encryption" hint="ML-KEM-768 beside P-256 for every message" switch="on" chev/><m-row icon="eye-off" hue="purple" label="Mask my IP address" hint="Calls and links with friends can show your address" switch="on" chev/><m-row icon="hat-glasses" hue="purple" label="Route through Tor" hint="Hides your address from the relay too. Slower." switch="off" chev tap/><m-row icon="route" hue="purple" label="Route through another relay" switch="off" chev/><m-row icon="lock-keyhole" hue="purple" label="Lock the app" hint="A PIN when you open Uplink" switch="off" chev/></m-section>
  <m-section><m-row icon="key-round" hue="purple" label="I think a device of mine was copied" hint="Start over with new keys" chev/></m-section>
</m-screen>
<figcaption>Settings › Security: a shield counting what is on, then a switch for each protection.</figcaption>
</figure>

Search at the top of Settings finds all of these by name: type "Tor", "PIN" or "hop" and you land on the right switch.

The rest of this chapter goes through what each protects against, starting with the relay.

## What the relay sees, and what it doesn't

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

## Your address and the people you talk to

Your IP address says roughly where you are, which internet provider you use, and on a home connection, which house. Other people in a call, or friends connected directly, could learn it. Uplink is built so that, by default, only friends ever can, and you can close even that.

### Calls

Every call starts through the relay's **call server** (a TURN server, if you know the term). Your device sends the sealed sound and picture there and the relay passes them on. The others in the call see your name and picture, never your address.

Only a friend can ever learn your address. If the relay can't connect you to a friend, and **Direct** is on (it is, unless you switch it off), the call may go straight between your two devices. Then your friend's device learns your network address, as yours learns theirs. Anyone who isn't your friend, such as someone in a circle's voice space or an open space, always reaches you through the relay alone.

To find a direct path, your device asks your relay's own call server for its public address. Nobody else is asked: not Google, not any public server. Earlier versions asked Google's well-known servers, which told Google when you were calling. That stopped in 0.13.15. A call that will only go through the relay asks no one at all.

### Mask my IP address

**Mask my IP address** closes the last gap. With it on, every call, friends' too, goes through the relay, and Direct links your devices only through link helpers rather than straight. Nobody you talk to learns your network address. The cost is a little more delay on calls with friends, since the sound goes via the relay rather than straight across.

On an iPhone or in a browser, which have no Direct route, the same choice is **Calls with friends** in **Settings › Voice and video**, under **Straight to friends**.

## Your address and the relay itself

Masking keeps your address from other people. The relay still sees it, because you connect to the relay. Two switches hide it from the relay too, and the **Mask my IP address** page has the same choice as **Hide it from your relay too**. Only one way can be on at a time.

### Route through another relay

Your connection to your relay goes first through a **second relay**, which passes it on still sealed. The second relay sees your address and that you reached your relay, but never what you say or who you talk to. Your relay sees only the second relay's address.

This is worth it when the second relay is run by someone other than whoever runs yours. The first time, you type the second relay's address on the Mask my IP address page. It must be a relay that allows hops (its keeper switches that on). Only connections to relays go this way.

If you want more, **Two hops** sends you through two other relays in a row, so no single relay sees both your address and where you are going. The switch appears on the same page while you are going through another relay.

<figure>
<m-screen title="Mask my IP address" back>
  <m-section><m-row icon="eye-off" hue="purple" label="Mask my IP address" hint="Every call goes through the relay, friends' too" switch="on"/></m-section>
  <m-section title="Hide it from your relay too"><m-tabs items="No|Tor|Another relay" active="Another relay"/><m-field label="Relay to go through" value="relay.example.org"/><m-row icon="route" hue="purple" label="Two hops" hint="Through two other relays in a row" switch="off" tap/></m-section>
</m-screen>
<figcaption>Hiding your address from your relay as well, through another relay or two.</figcaption>
</figure>

### Route through Tor

**Route through Tor** sends everything Uplink connects to through the Tor network, using Tor built into the app (Arti, the Tor Project's own implementation in Rust). Nothing extra to install. Each service the app talks to gets separate routes through Tor, so no server can link them up and none learns where you are. A relay with an onion address is reached there, so the connection never leaves Tor at all. It also gets past networks that block messengers.

Tor is slower to connect and uses more battery. It isn't available in a browser or on an iPhone; the hop through another relay is.

### Nothing goes around it

While a way is chosen but not working (Tor still finding its way in, or a second relay that doesn't answer), nothing it would carry goes any other way. The app waits, and says so. This is called failing closed, and it is the whole point: a privacy switch that quietly falls back to the open road when the hidden one is slow protects nobody.

Three things are exceptions, on purpose:

- **Call sound and picture** still go through your relay's call server, which sees your address for a call it carries. Tor can't carry live sound well.
- **Direct is off** while either way is on, so calls with friends also go through the relay.
- **Updates** on a computer are fetched straight from Uplink's server, so they arrive in seconds rather than minutes. They carry nothing about you.

Chats from other networks (Telegram, Signal, WhatsApp, Matrix and the rest) and your phone's own notifications travel as those networks and your device send them.

### The shield in the title bar

On a Mac or a Windows PC, the title bar at the top of the window has a **shield**. It is green while your address is hidden, and ringed in a warning colour when the relay can't be reached or the app has fallen back to one of your circles' relays. Its tooltip says whether you are masked and which relay you are on.

Press it and it grows to show the relay you are using, its city and its ping, over a panel with **Mask my IP address** and **Route through Tor** as switches, and the map of Uplink's relays. Earlier versions had a separate bubble for the mask and an onion for Tor; since 0.13.38 they are all behind this one shield. Beside it, a globe does the same for the VPN.

<figure>
<m-screen title="Frankfurt · 18 ms" back>
  <m-section title="Privacy"><m-row icon="eye-off" hue="green" label="Mask my IP address" switch="on"/><m-row icon="onion" hue="purple" label="Route through Tor" switch="off"/></m-section>
  <m-section title="Relays"><m-row icon="map-pin" hue="blue" label="Frankfurt" value="18 ms" tap/><m-row icon="map-pin" hue="blue" label="Amsterdam" value="24 ms"/><m-row icon="map-pin" hue="blue" label="London" value="27 ms"/></m-section>
  <m-row icon="settings" hue="slate" label="Relay settings" chev/>
</m-screen>
<figcaption>The shield's panel on a computer: the privacy switches over Uplink's relays and their pings.</figcaption>
</figure>

## Link previews

When a message contains a link, Uplink shows it as a card with the page's title and picture. Fetching that page would normally mean your device asking the site for it, and the site learning your address. Worse, the sender could have made the link themselves, just to see who opened it and from where.

So since 0.13.14, previews are fetched by the relay. The site sees the relay's address, never yours. The relay fetches only public addresses, on the web's ordinary ports, at most 512 KB of page and 8 MB of picture, never SVG, and logs nothing. A relay that doesn't offer this gives no preview, rather than falling back to your device. **Previews for every site** is on by default; turn it off for previews only from a few well-known sites, or none.

## The VPN, briefly

The VPN (Part Eight) is a different tool for a different job: it makes Uplink's own connections appear to come from another city. It doesn't change what the seal covers, and it doesn't carry other apps. While it is on, Direct is off, and if Tor is on too, Tor goes first.

## Share usage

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

## Blocking, archiving and reporting

### Blocking

Block someone from your conversation's settings, from their card (press their name or picture), or from Contacts. Blocking a friend ends the friendship: their requests and messages to you are dropped. **Settings › Privacy › Blocked** lists everyone you have blocked, Telegram and Signal people too, and unblocks them.

### Archiving

Swipe a conversation left to archive it. It leaves your list without being deleted, and comes back if a new message arrives. **Archived** at the foot of your conversations (or Settings › Privacy › Archived) has them all.

### Reporting

Report someone who sends spam, harasses you, pretends to be someone else, or shares something illegal. Uplink doesn't scan anyone's messages, so a report is the only way the team hears about it.

- A **message**: press and hold it (or right-click it) in a chat with a friend, a group or a space, and choose **Report**.
- A **person**: open their card and choose **Report**. Reporting a person also offers to block them.

Choose why, add a note if you like, and send. Since the server can't read your chats, a message report takes the message and up to five messages either side of it, because you choose to hand them over. The report is sealed on your device so that only Uplink's reviewers can open it. Your username goes with it, so reports can be told apart, but the person you report is never told who reported them. **Settings › Privacy › Reports you've made** lists what you have reported from this device: who, why and when, never the messages.

<figure>
<m-screen title="Lounge" back>
  <m-bubble from="them" name="spam_bot">Claim your free prize now at this link</m-bubble>
  <m-menu title="Message"><m-item icon="reply">Reply</m-item><m-item icon="copy">Copy</m-item><m-item icon="flag" tap danger>Report</m-item><m-item icon="ban" danger>Block spam_bot</m-item></m-menu>
</m-screen>
<figcaption>Reporting a message from its menu; the report is sealed so only Uplink's reviewers can open it.</figcaption>
</figure>

### The terms

Using Uplink means agreeing to its terms of use, which are short on purpose. In plain words: no harassment, threats or stalking; no sexual content involving minors and no intimate pictures without consent; no promoting violence or hatred; no spam or scams; no impersonation; nothing illegal. And one rule specific to a calling app: don't use anyone's network address, or anything else you learn through a call, to find, track, attack or overwhelm them.

Every report is looked at within 24 hours. Where someone has broken the terms, their username is taken away and their account closed, and their device may be stopped from reaching the server. You must be at least 13, and old enough to agree to terms where you live.

## Lock the app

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

<figure>
<m-screen title="Lock the app" back>
  <m-section><m-row icon="lock-keyhole" hue="purple" label="Lock the app" hint="A PIN when you open Uplink" switch="on"/><m-row icon="key-round" hue="purple" label="Change the PIN" chev/><m-row icon="hand" hue="purple" label="Fingerprint or face" switch="on"/></m-section>
  <m-section title="Lock after"><m-tabs items="At once|1 minute|5 minutes|1 hour" active="1 minute" tap="1 minute"/></m-section>
</m-screen>
<figcaption>Lock the app: a PIN, your fingerprint or face, and how soon it locks.</figcaption>
</figure>

While locked, notifications hide their words, so a message on your lock screen doesn't give away what the app is hiding. A friend's call can still be answered or declined from the lock screen.

Be clear about what this is: a screen lock. It keeps someone who picks up your unlocked phone or sits at your computer out of the app. It does not encrypt anything under the PIN, and it is not a substitute for your device's own passcode.

## Devices: signing out and removing

**Settings › Me › Account** lists your devices under **Signed in on these devices**. Remove one you no longer have and it is signed out: a browser within a few minutes, a phone or computer the next time it starts. An iPhone, a computer without a phone, or a browser deletes everything of your account from itself when it is removed. An Android phone, or a computer linked to one, keeps its texts and conversations, since those were never only Uplink's.

**Sign out of this device** turns the device into someone new. Your friends and circles stay with your account and return when you sign in again. On an iPhone or a computer without a phone, you are offered **Sign out and delete everything** too, and a browser always deletes everything.

**Remove everything about me** (Settings › Me) unlinks every account and your number and clears your watch list, on the device and on the server. In the App Store build, **Delete your account** gives up your username and deletes your account and its backup from the server. Messages you sent stay with the people you sent them to.

## Start over with new keys

Removing a device works when the device is gone. It doesn't work when someone has **copied** a device: taken its recovery words and keys, perhaps with malware or a backup. A copier holds everything you hold. Anything you can sign, they can sign. No switch on the old keys can shut them out.

So Uplink has a way to start over: **new recovery words, a new identity, and a signed statement that the old one is retired**, carried to everyone and everything that knew you. Your friends, circles and files come along. It is in **Settings › Security**, on the row **I think a device of mine was copied**.

Do it on a device you trust: a phone that has been reset, or one that was never at risk. Starting over on a device that still has malware on it achieves nothing, and the app says so.

### The steps

1. **What it does.** A page explains what will happen and what won't.
2. **Prove it's you.** The device's own lock (fingerprint, face, or the app's PIN) and your current password. These won't stop a thief who has their own copy, but they stop someone who has picked up your phone for a minute.
3. **New recovery words.** Twelve new words, shown, then three of them typed back to make sure you wrote them down.
4. **A new password.** Required, not optional: your old one may have been read on the copied device.
5. **Moving.** A page ticks off each step as it happens: new keys made, the relay told, friends told (so many of so many), circles handed over, My files copied (so many of so many).
6. **Done.**

You can leave the moving page. It carries on, retries every two minutes if something is out of reach, and picks up where it left off if the app is closed.

<figure>
<m-screen title="Moving to new keys" back>
  <m-section><m-row icon="check" hue="green" label="New keys made"/><m-row icon="check" hue="green" label="Relay told"/><m-row icon="users" hue="blue" label="Friends told" value="31 of 40"/><m-row icon="circle" hue="blue" label="Circles" value="3 of 5"/><m-row icon="folder" hue="blue" label="My files copied" value="120 of 412"/></m-section>
  <m-p>You can leave this page. It carries on, and tries again every two minutes.</m-p>
</m-screen>
<figcaption>Starting over: each step ticks off as friends, circles and files move to your new keys.</figcaption>
</figure>

### What changes

- **Your friends** get your move as a signed statement from the old you, naming the new you. Their app merges your old conversation into the new one. Friends on very old builds get no automatic request and need to add you again.
- **Circles you own** are handed to your new keys. In circles you are a member of, your membership moves across.
- **Paired computers** are forgotten; pair them again.
- **My files** are copied to your new keys. Files spaces outside circles aren't moved yet.
- **The old secrets** are deleted from this device last, once everything else is done.
- **Stardust** stays with you, in your wallet.

### If it wasn't you

What if the thief starts over first, to lock you out? For 24 hours after a move, your other devices on the old keys show **Your account moved to new keys** in Settings › Me, with **This wasn't me**. Pressing it contests the move. The first valid move the relay sees normally wins, so if you think a device was copied, don't wait.

Your friends can help too. A friend who compared safety numbers with you will see the new number and can check it with you by voice.

> **Tip.** Starting over heals the future, not the past. The old keys still open what was recorded under them, which forward secrecy already limits to the last few weeks. It is the same trade Signal and WhatsApp make when you re-register.

## Keeping up to date

Some protections only work if everyone's app understands them. So Uplink occasionally sets a minimum version. When a version is too old to keep working safely with Uplink's relays, it says **Update Uplink to keep going** and updates before you go on, rather than silently losing messages. Computers look for updates every hour.

One such line has a date: from **20 December 2026**, a device on a build from before 22 November 2026, on an account that also has newer devices, stops being sent new messages the old way and must update to read them. That is the end of the last messages sealed without forward secrecy.

---

That is the whole of Uplink's security and privacy: a seal that leaks nothing in transit, keys that move on so yesterday's leak doesn't open today, and around it a set of switches for your address, your device and your account that are yours to set. Part Eight turns to the network those messages travel on.
