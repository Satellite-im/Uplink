# 1. What Uplink is

Most of us talk to people through too many apps. Texts arrive in one, family in another, work in a third, and the friends you game with in a fourth. Each one has its own inbox, its own notifications, its own idea of who you are, and its own company reading over its shoulder. Uplink starts from a simple idea: one app for the people you talk to, however they reach you, with as little as possible seen by anyone else along the way.

This chapter explains what that means in practice. It describes the main pieces of the app, the principles behind them, how messages actually travel, and what Uplink deliberately does *not* do. Later chapters take each piece in detail.

## One app for everyone you talk to

Open Uplink and your Messages list holds several kinds of conversation side by side.

**Your texts.** On an Android phone, Uplink can be your texting app, sending and receiving SMS and picture messages. Or it can sit beside Google Messages, showing your texts while Google Messages keeps handling them. Either way, your texts stay in Android's own message store. Uplink never moves them somewhere else.

**Your friends on Uplink.** Anyone else using Uplink can be your friend. You add them by their username, and from then on everything between you is sealed end to end and carried by Uplink's own network. Friend conversations have everything you would expect from a modern messenger: reactions, replies, edits, stickers, pictures, files, voice messages and calls.

**Groups of friends.** Several friends in one conversation, with the same sealing.

**Circles.** A circle is a group of people with a sidebar of *spaces*, much like a server on Discord or a workspace on Slack. A circle for your book club might have a General chat, a voice room for meetings, a Files space for the books, and an SMS space so the member who won't install an app can still join in by text. Circles have roles and permissions, invites, welcome messages, threads and pinned messages. They can host calls with dozens of people, and "open spaces" where you walk around a floor and hear whoever is near you.

<figure>
<m-screen title="Book Club" rail="circle" circles="Book Club:rose|Night Owls:indigo" open="Book Club">
  <m-space kind="text" name="General" line="Texting" unread="3"/>
  <m-space kind="voice" name="Lounge" line="Chat and voice"/>
  <m-space kind="files" name="Books" line="Files"/>
  <m-space kind="sms" name="Grandpa Joe" line="By text"/>
  <m-space kind="open" name="The café" line="Open space"/>
</m-screen>
<figcaption>A circle's sidebar of spaces: a chat, a voice room, files, an SMS space and an open space.</figcaption>
</figure>


**Your other networks.** Telegram, Signal, WhatsApp, Matrix, Slack, Discord, Microsoft Teams, Google Chat and others can be linked in, so their chats appear in the same list. You reply from Uplink and the message goes out through that network as usual.

**Notes and the dashboard.** A single note of your own, the same on every device. And, if you turn it on, a dashboard that sums up the last day of everything you missed.


<figure>
<m-screen rail="messages" circles="Book Club:rose|Night Owls:indigo">
  <m-convo name="Maya Chen" preview="See you at 7!" time="4:12" unread="2"/>
  <m-convo name="Dad" preview="Text: Call me when you land" time="3:50"/>
  <m-convo name="Design team" preview="Slack · Sam: shipped it" time="2:31"/>
  <m-convo name="Jonas" preview="Telegram · Photo" time="Yesterday"/>
  <m-convo name="Notes" preview="Groceries, call the bank" time="Mon"/>
</m-screen>
<figcaption>One list: a friend on Uplink, a text, a Slack channel and a Telegram chat side by side.</figcaption>
</figure>

All of this sits in one list, sorted by what happened last, with the same search, the same notifications and the same keyboard shortcuts. You do not have to remember which app a person uses.

## The principles behind it

Uplink is built around a handful of commitments. They explain a lot of choices you will meet later.

### Sealed end to end

Anything one Uplink app sends to another is encrypted on the sending device. Only the receiving devices can open it. This covers friend conversations, groups, circles and their spaces, files, and the copies of your own messages that go to your other devices. The servers in the middle carry sealed packets they cannot open.

Since 0.13.18, Uplink also seals messages with **post-quantum** encryption by default. That protects today's messages even against a quantum computer that might exist years from now. Part Seven explains how the sealing works and what it costs.

There are honest limits. An ordinary text message (SMS) goes through your mobile carrier as SMS always does, so the carrier can read it, unless you and the other person both use Uplink's *encrypted texts* feature. A chat on Telegram or Slack is only as private as Telegram or Slack makes it: Uplink shows it to you, but the message still travels through that company. The book says which is which whenever it matters.

### Your identity is yours

Your Uplink account is not a row in a company's database that the company can take away. It is a cryptographic key made from twelve *recovery words* that only you hold. Your username points at that key. The server keeps a backup of the key, sealed with your password, which it cannot open. If you lose your words and forget your password, nobody, including the people who make Uplink, can get your account back. Chapter 3 explains this properly. It is the most important thing to understand about the app.

### The servers know as little as possible

Uplink needs servers. Phones go to sleep, laptops close, and people are on different networks, so something has to hold a message until its recipient comes back. Uplink's servers are called **relays**. A relay passes sealed packets along and holds them for someone who is away, for up to 30 days. It can see that *something* was sent and roughly when, but not what was in it.

Uplink goes further than most messengers to keep even that small amount from piling up:

- link previews are fetched by the relay, so the website never sees your address;
- you can hide your IP address from friends, from the relay, or from both, using Tor or a second relay;
- in a call, your address is never shown to anyone who is not your friend.

### No ads, open source

Uplink has no ads and does not sell what it knows about you. Its source code is public on GitHub, so anyone can check what it does. The relay is open source too, and you can run your own.

There is one thing it does collect by default, and you should know about it. **Share usage**, in Settings › Privacy, sends anonymous-ish usage events: which buttons are pressed, which pages are opened, how long calls last, which errors happen. They go through the relay to a PostHog analytics project, under your username. They never include what you write, who you write to, phone numbers, or other people's names. The switch is on unless you turn it off, and turning it off stops it completely.

### It is quick to change

Uplink is in its alpha, and it moves fast. A new version can arrive several times in a day. Each update installs itself, and the first time you open the app afterwards, **What's new** lists what changed, one line per change. You can read the whole history again in Settings › About. When a version becomes too old to work with the current relays, the app says so on a full screen ("Update Uplink to keep going") and updates before letting you carry on, rather than quietly losing messages.

## How a message travels

To understand Uplink you need a rough picture of how a message gets from you to someone else. It is simpler than it sounds.

Suppose you send a message to your friend Maya. Your app:

1. **Seals it.** It looks up the keys of each of Maya's devices (her phone and her laptop, say) and seals a copy for each. It also seals a copy for each of *your* other devices, so your laptop shows what you sent from your phone.
2. **Picks a route.** Usually that means sending the sealed packets to the relay you are connected to. If Maya's device can be reached more directly (on the same Wi-Fi, or directly over the internet, if you both allow it), it may go that way instead. On an Android phone, if the internet is down, it can even travel as an ordinary text message, and with a LoRa radio board it can travel with no internet or phone signal at all.
3. **Hands it over.** The relay passes the packets to Maya's devices if they are connected. If they are not, it holds them for up to 30 days and delivers them when they come back.
4. **Opens it.** Maya's devices open their copies with their own keys, and her app sends back a receipt so your message shows as delivered, and later as read.


<figure>
<m-screen title="Routes" back>
  <m-section foot="3 of 4 routes ready · 12 people">
    <m-row icon="network" hue="blue" label="Connected" hint="The ways this device reaches another, tried from the top." switch="on"/>
  </m-section>
  <m-section>
    <m-row icon="globe" hue="blue" label="Relay server" hint="Frankfurt · 18 ms" switch="on" chev tap/>
    <m-row icon="link-2" hue="blue" label="Direct" hint="Straight between your devices and your friends'" switch="on" chev/>
    <m-row icon="wifi" hue="blue" label="Local network" hint="Off" switch="off" chev/>
    <m-row icon="message-square" hue="blue" label="SMS" hint="As data texts over the phone network" switch="on" chev/>
  </m-section>
</m-screen>
<figcaption>Settings › Routes: the ways a message can travel, tried from the top.</figcaption>
</figure>

Uplink runs **twenty official relays** around the world, from Seattle and Toronto to Frankfurt, Tokyo, Sydney, Johannesburg and Santiago. Since 0.13.24 they act as one network: your username, your circles, your Stardust and your files are the same whichever relay you are on. Your app picks the nearest relay automatically and moves to a faster one if it finds one, though never in the middle of a call. You can see them all on a world map in Settings › Routes, and pick one by hand if you like.

Anyone can also run a relay. There are two kinds:

- **A circle relay** donates disk space and bandwidth to your own circles. You can run one inside Uplink, in a small Mac app called Uplink Relay, or on a server at home.
- **A fully separate relay** is for people who want their own network entirely.

Part Eight covers all of this.


<figure>
<m-screen title="Maya Chen" back actions="phone,video">
  <m-bubble from="them" name="Maya" time="4:10">Sealed on my phone, opened on yours.</m-bubble>
  <m-bubble from="me" time="4:12">And the relay in the middle sees neither.</m-bubble>
  <m-field placeholder="Message Maya"/>
</m-screen>
<figcaption>A conversation with a friend on Uplink, sealed end to end.</figcaption>
</figure>

## What runs where

Uplink is one app built for many kinds of device. Most of what you see is the same everywhere, drawn by the same code. A few things differ, and the reasons are usually outside Uplink's control.

- **Android phone.** The fullest version. It is the only one that can send and receive your texts, because only Android lets an app do that. It can also be the "hub" that a computer pairs with to show those texts.
- **Mac, Windows and Linux.** Full Uplink of their own: friends, circles, calls, files, networks, plugins. They can also pair with an Android phone to show and send its texts. Computers have a few extras of their own: a title strip with privacy and VPN controls, a mini call window, and keyboard shortcuts for almost everything.
- **Web browser.** The app at satellite.im/app has friends, circles, calls and Files spaces. A browser cannot keep secrets as safely as an installed app, so it keeps neither your recovery words nor your password's key. It asks for your password more often, and it cannot use Tor, a built-in wallet or the VPN.
- **iPhone.** Built and waiting for the App Store, **not out yet**. When it comes it will have friends, circles, calls and files, but no texts and no Stardust shop, because of Apple's rules.

## A day with Uplink

Abstract descriptions only go so far, so here is what an ordinary day might look like for someone who has moved their talking into Uplink. Nothing in it is unusual; it is meant to show how the pieces fit together.

In the morning, your phone shows a notification from your friend Maya: her name, her picture and her two unread messages, with **Reply**, **Mark as read** and **Mute** underneath. You reply from the notification without opening the app. Uplink was closed, but it woke up just long enough to open her messages and send yours.

Over breakfast you open the app. Your Messages list has a text from the dentist confirming an appointment (with a button to add it to your calendar, because a plugin spotted the date), a Telegram message from a cousin abroad, and a sign-in code from your bank, which went straight into the **Codes** tab instead of cluttering your conversations. A text from an unknown number offering a "prize" has been quietly moved aside by the spam filter, with no sound.

At work you open Uplink on your laptop. It shows the same conversations, read where you read them on the phone, and your texts too, because the laptop is paired with your phone. Your team's Slack is linked in, so you answer a thread there from the same window. At lunch the book club circle lights up: someone has posted the next reading list in the circle's Files space, and a line in General says a new member just joined, with a **Wave** button to welcome them.

In the evening the book club meets in the circle's voice space. Eight people join from phones and laptops, one from a browser on a library computer, and one from Discord, through a linked server. Someone records the call, with each voice on its own track, and the next morning the Scribe plugin turns the recording into a transcript, entirely on their own device.

Before bed you glance at the dashboard on your laptop, which has summed up the circles and chats you did not get to: three lines about what you missed in each, written by the laptop's own on-device model, with nothing sent anywhere.

At no point in that day did a server read anything you wrote to a friend or a circle. The Telegram and Slack messages went through Telegram and Slack as they always do, and the texts through your carrier. Everything that was Uplink to Uplink was sealed from end to end.

## Speaking your language

Uplink is translated into 28 languages, chosen in Settings › Appearance › Language. Four of them (Arabic, Persian, Hebrew and Urdu) are read right to left. In those, the whole app is mirrored: the rail moves to the right, arrows point the other way, and drag handles work in reverse.

The app also respects your device's accessibility settings. If you have asked your device for reduced motion, animations stand still: the twinkling Stardust mark, the drifting colours of the walkthrough, the playing nameplates. Text size can be set from 80% to 150%, and it applies to every word in the app.

## Where Uplink came from

Uplink grew out of an earlier project called Ghost Messaging. You will still see the occasional trace of that name. Plugin files used to end in `.ghostplugin` and look files in `.ghostlook`, and both are still accepted. In early December 2026 the app's home moved to **satellite.im**, which is where you download it, where its documentation lives, and where invites and shared links point. Older links on gogho.st still work. The website is also reachable at uplinkmessenger.com.

## What Uplink is not

It is worth being clear about a few things Uplink does not try to be.

- **It is not a replacement for the networks it links.** Linking Telegram does not move your Telegram account into Uplink. Telegram still runs it, and its privacy is still Telegram's. Uplink is a window onto it.
- **It is not anonymous by default.** Your friends know your username, and the relay knows your device's address unless you hide it. Uplink gives you tools to hide more (masking your IP address, routing through Tor, the VPN), and Part Seven explains them. But none of them are on unless you choose them.
- **It is not finished.** It is an alpha. Things change, a few things break, and some parts are marked "coming soon". The best place to report something odd is the Alpha testers circle, or **Share feedback**, which is always one click away (Chapter 5).

## A map of the rest of the book

Now that you know what the pieces are, the rest of Part One gets you set up:

- **Chapter 2** installs Uplink on each kind of device and walks through the first time you open it.
- **Chapter 3** explains your account: recovery words, password, devices, and what happens when you sign in somewhere new.
- **Chapter 4** covers your profile: the name, picture and status people see, your username and number, and the ways you can prove who you are.
- **Chapter 5** shows you how to get around: the rail, Home, the title strip, Settings, and the small gestures that make the app quicker to use.
