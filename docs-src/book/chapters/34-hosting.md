# 26. Hosting a relay

The previous chapter described relays as something Uplink runs. You can run one too, in two quite different senses.

The first is a **circle relay**: you lend some of your computer's drive and connection to the circles you belong to. Your circles go on using Uplink's relays as before, and yours works beside them. It keeps a month of their chats, adds room to their Files spaces, and carries on when Uplink's relays are down. This takes a few minutes in Settings and is meant for anyone.

The second is **running your own relay** in full: a server that apps connect to instead of Uplink's, for a family, a team or a community that wants its circles, spaces and calls on a machine it controls. This is a job for someone comfortable with a server and a domain name.

This chapter covers both, then explains how a relay's keeper can earn Stardust.

## Circle relays

### What a circle relay does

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

### Setting it up in Uplink

Open **Settings › Host Relay**. It is there on a Mac, Windows, Linux and Android, but not on an iPhone or in a browser. The first time, a short wizard walks through what the relay may use:

1. **Storage.** Pick a drive and, with a slider, how much of it. You can give up to everything that is free on the drive. The relay never takes more than you choose, and pausing it gives the space back.
2. **Traffic.** How fast it may upload and download, how much it may move in a month, and the day of the month that total resets. There is also a **Wi-Fi only** switch. On a phone it always pauses on mobile data, whatever you choose, so it never runs up a bill.
3. **Circles.** Each circle you are in, with a switch. Choose which ones get the relay. Below them is an opt-in: **Let my circles reach me directly if Uplink's relays are down (they'll see my IP address).** It is off unless you switch it on, because normally nobody learns your address.
4. **Shares.** How the drive space is split among the circles you chose, each with a slider, and the public share if you turned it on (below).
5. **A pass phrase**, which protects the relay's key, so that moving it to Uplink Relay or another device later needs you.

<figure>
<m-screen title="Host Relay" back>
  <m-section title="Storage" foot="It never takes more than you choose. Pausing it gives the space back.">
    <m-row icon="hard-drive" hue="blue" label="Macintosh HD" hint="412 GB free" value="50 GB" chev/>
  </m-section>
  <m-section title="Traffic">
    <m-row icon="hard-drive-upload" hue="teal" label="Upload" value="5 MB/s" chev/>
    <m-row icon="hard-drive-download" hue="teal" label="Download" value="10 MB/s" chev/>
    <m-row icon="calendar-days" hue="teal" label="Each month" hint="Starts again on the 1st" value="500 GB" chev/>
    <m-row icon="wifi" hue="teal" label="Wi-Fi only" switch="off"/>
  </m-section>
  <m-btn kind="primary" tap>Next</m-btn>
</m-screen>
<figcaption>The first steps of Settings › Host Relay: how much of a drive, and how much traffic, the relay may use.</figcaption>
</figure>

When the wizard is done, the page becomes the relay's dashboard.

### The dashboard

<figure>
<m-screen title="Host Relay" back>
  <m-chips items="Linked|Reachable|412 GB free" on="Linked|Reachable"/>
  <m-section title="Today">
    <m-row icon="arrow-up" hue="blue" label="Upload" value="1.2 GB"/>
    <m-row icon="arrow-down" hue="blue" label="Download" value="840 MB"/>
    <m-row icon="users" hue="green" label="Connected" value="14"/>
  </m-section>
  <m-section title="Circles">
    <m-row icon="users" hue="purple" label="Book club" hint="Granted · 20 GB, up to 5 MB/s" value="3.1 GB"/>
    <m-row icon="users" hue="rose" label="Climbing" hint="Offered · waiting for an admin" chev/>
  </m-section>
  <m-section>
    <m-row icon="sliders-horizontal" hue="slate" label="Limits" hint="50 GB · 5 MB/s up · 500 GB a month" chev tap/>
  </m-section>
</m-screen>
<figcaption>The dashboard says at a glance what the relay carries for each circle, never what anyone says.</figcaption>
</figure>

The dashboard is meant to be read at a glance:

- **At the top**, a hero with chips saying whether the relay is **Linked** to Uplink's relays, whether it is **Reachable**, and how much of the drive is free.
- **Six tiles**: upload, download, this month's total, storage, how many are connected, and hops (connections it passed on for someone).
- **A chart** of traffic over time, Up and Down, with a legend by kind of traffic.
- **Your circles**, each with the state of its offer (more on offers below).
- **The limits** as one row, behind **Edit**.
- **Four lines of activity**, the latest things it did.
- **How it is reached**, in a sentence.

If you moved the relay to Uplink Relay and then open this page in Uplink, it says **Uplink Relay isn't open** when the menu bar app isn't running, with **Open Uplink Relay** and **Run it here**.

### Offers and grants

Choosing a circle in the wizard doesn't simply plug your relay into it. A circle's people would otherwise be routed through a stranger's computer without anyone agreeing. So choosing a circle posts a signed **offer** to it.

- If you are the circle's owner or an admin, your offer is accepted at once.
- Otherwise the owner and admins see it at the top of the circle's members list, worded like "Sam offered a circle relay: 20 GB, up to 5 MB/s", with **Accept** and **Decline**.

<figure>
<m-screen title="Members" back>
  <m-section title="Circle relay offered">
    <m-row icon="hard-drive" hue="blue" label="Sam offered a circle relay" hint="20 GB, up to 5 MB/s"/>
  </m-section>
  <m-btn kind="primary" icon="check" tap>Accept</m-btn>
  <m-btn kind="ghost">Decline</m-btn>
</m-screen>
<figcaption>A member's offer waits at the top of the members list until the owner or an admin accepts it.</figcaption>
</figure>

An accepted offer becomes a **grant**. A grant lasts ninety days and renews itself while the relay is still offered. Offers, accepts, withdrawals and declines are also announced in the circle's system space, named by the host, so everyone can see what happened.

Every member sees the circle's relays listed under **Circle relays**, below the members, by host and never by address. The host, the owner or an admin can withdraw a grant at any time.

Once a grant is in place, members' apps use the relay by themselves. Nobody has to set anything up.

### Storage caps and the Files room

A circle relay's room is added to its circles' Files spaces. A Files space has 5 GB of room on Uplink's relays, plus whatever the circle relays give it, and the relay keeps those files.

So that a very large drive isn't swallowed by history alone, a circle relay caps chat history at 100 GB and messages held for people who are away at 50 GB. The rest of the space you gave goes to circles' files.

### Share with everyone on Uplink

There is one more choice, off by default: **Share with everyone on Uplink**. With it on, a share of your relay's room and traffic goes to the whole network, through an official relay, rather than to your circles only. It is a way to help Uplink in general rather than the circles you happen to be in.

### Uplink Relay on a Mac

A relay running inside Uplink stops when you quit Uplink. To keep it running with Uplink closed, move it to **Uplink Relay**, a small Mac app that lives in the menu bar.

1. Download **uplink-relay-mac.dmg** from the site, or from Uplink: Settings › Host Relay › Uplink Relay › **Download Uplink Relay**. Open it and drag Uplink Relay to Applications. It needs Apple silicon and macOS 12 or later.
2. In Uplink, press **Settings › Host Relay › Uplink Relay › Run it in Uplink Relay**. Uplink hands over the relay, its key, its choices and its pass phrase, and stops running it. Uplink Relay opens in the menu bar and carries on.
3. In Uplink Relay's window, switch on **Start with this computer**. Closing the window leaves it running in the menu bar.

Uplink Relay has the same wizard and dashboard as the page in Uplink. To bring the relay back, press **Run it in Uplink instead** in either.

> **Note.** Uplink Relay for Windows, and a windowed version for Linux, are coming. Until then, host the relay in Uplink itself on those computers.

### The server program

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

### Managing a relay from Uplink

<figure>
<m-screen title="Manage a relay" back>
  <m-p>Type the code your relay printed, or scan its QR code.</m-p>
  <m-field label="Relay name" value="nas-attic"/>
  <m-field label="Code" value="4821-9930"/>
  <m-btn kind="primary" icon="link-2" tap>Pair</m-btn>
  <m-btn kind="ghost" icon="qr-code">Scan the code</m-btn>
</m-screen>
<figcaption>Pairing with a relay on a server: codes last thirty minutes, and up to eight devices may manage it.</figcaption>
</figure>

A server has no screen, so you manage it from Uplink:

1. The relay prints a pairing code when it first runs; `uplink_relay pair` prints another. Each lasts thirty minutes.
2. In Uplink, open **Settings › Host Relay › Manage a relay on another device**. Scan the QR code, type the code, paste the **Link** line the relay printed, or type the relay's name and code. Press **Pair**.
3. You get the same dashboard as for a relay in Uplink: what it holds and carries for each circle, its limits, and pause. The managing device is offered every drive on the server at its whole size.

Your requests travel through the Uplink relay it is linked to, signed by your device. Only devices you paired are listened to, eight at most. Its grants stay in step even with Host Relay closed: at the app's start, whenever something changes, and every ten minutes.

## Running your own relay

A circle relay helps your circles beside Uplink's relays. Running your own relay is different: a server that people point their apps at **instead** of Uplink's. Chapter 25 described what that means for the people using it: friends can cross between relays where both allow it, but circles, spaces and calls stay on one relay. It suits a group that moves together.

### What the relay is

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

### What you need

- A server with a domain name pointed at it.
- Ports 80 and 443 open.
- A few hundred megabytes of memory.
- The source, from the public repository, where every sample file is in relay/deploy.

### Docker, or a single program

**With Docker Compose**, the relay runs with Caddy in front of it. Caddy gets and renews the TLS certificate by itself once your domain points at the server. You copy two sample files, put your domain into one, and run `docker compose up -d`. A quick check that it is up: fetching your relay's address answers with the words "Ghost Messaging relay". Every release publishes an image for x64 and arm64 machines.

**As a single program with systemd**, each release publishes the program for Linux on x64 and arm64 with a service file beside it. You download it, check its checksum, install it as a service with its own unprivileged user, and put Caddy or nginx in front of it. Whichever web server you use must pass WebSockets on, let a 10 MiB request body through (Files' pieces are up to 8 MiB), and not cut an open WebSocket off after a minute.

### Its settings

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

### Calls through your own TURN server

Calls go straight between two devices where they can. Where they can't, because both are behind strict networks or on some mobile networks, they need a TURN server to pass through. Without one on your relay such calls won't connect. The TURN server is coturn. You install it, give it a secret and your domain, open UDP and TCP 3478 and UDP 49160 to 49200, and give the relay the same secret and coturn's address. The relay then hands each call short-lived credentials made from that secret.

### A link helper

Optionally, you can run a link helper, iroh's relay server, so devices can make direct links across networks. Without one, devices on your relay make direct links only when they're on the same network. A link helper sees which device ids link, from which addresses, and how much they send, but never an account's name or what is said.

### Talking to other relays

Off by default, a relay is an island: its people reach only each other. To let them be friends with people on other relays, set **GHOST_FED** to open (link with any relay that proves its key) or list (only those you name), and **GHOST_PUBLIC_HUB** to your hub's own address as the world reaches it. The other relay has to have it on too. Your relay then keeps a key of its own, which is who it is to the others: keep it, and keep it private. It sees one thing more than before: which of its people talk to people on which other relay, and when. Still never what.

### Pointing the app at it

On each device, open Settings › Routes › Relay server, type the relay's address and press **Check it and use it**. Everyone you want in a circle, a space or a call with has to use the same relay.

### Keeping it updated

With Compose, pull and restart. With systemd, install the newer program over the old one and restart the service. A restart drops whoever is connected; the apps reconnect by themselves. It also loses held packets and presence, which are only kept in memory unless you set GHOST_HUB_KEEP_HELD=1.

## Earning Stardust for a relay

A relay that helps the network can earn its keeper Stardust, Uplink's points (chapter 22 explains Stardust itself). Settings › Routes › Relay server has a row, **Run a relay, earn Stardust**. It explains how a relay is paid, gives you the lines to add to your relay's settings, lets you claim your relay, and lists the relays earning now.

<figure>
<m-screen title="Run a relay, earn Stardust" back>
  <m-p>Add these lines to your relay's settings and restart it. Then claim it here.</m-p>
  <m-section title="Relays earning now">
    <m-row icon="globe" hue="amber" label="relay.example.com" hint="Up 99% today" value="20"/>
    <m-row icon="globe" hue="amber" label="mesh.example.org" hint="Up 94% today" value="20"/>
  </m-section>
  <m-btn kind="primary" icon="sparkles" tap>Claim my relay</m-btn>
</m-screen>
<figcaption>Run a relay, earn Stardust lists the relays earning, by name and host, never by keeper.</figcaption>
</figure>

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

## In short

- A circle relay lends your drive and connection to your circles: a month of history, more Files room, carrying when Uplink's relays are down, and nobody seeing anyone's address.
- Set it up in Settings › Host Relay, or move it to Uplink Relay in a Mac's menu bar, or run the uplink_relay server program on a home server, which needs no open ports.
- Choosing a circle sends an offer. The owner or an admin accepts it, and the grant lasts ninety days and renews itself.
- Running your own relay in full means a server, a domain, TLS in front, and TURN for calls. It suits a group that moves together.
- A relay's keeper can claim it and earn Stardust for keeping it up.
