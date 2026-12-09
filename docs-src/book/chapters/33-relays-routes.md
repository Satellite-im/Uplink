# 25. Relays and routes

When you send a message to a friend, it leaves your device already sealed. Nothing that carries it from there can read it. This chapter is about the carrying: what a relay is, why Uplink has twenty of them, how the app picks one, and the other ways, called routes, that a message can take when a relay isn't the best way or isn't there at all.

## What a relay is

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

### How long a relay keeps things

Relays used to keep a week of messages for someone who was away. Since late 2026 they keep a month. The limits, per person who is away, are:

| What | How long | How much |
|---|---|---|
| Messages held for someone away | 30 days | 2,000 packets or 8 MB per person |
| A room's chat (a circle's space) | 30 days | 5,000 packets or 32 MB per room |
| Everything held, all people together | | 1 GB |
| All rooms together | | 2 GB |

A month is long enough that a phone left in a drawer over a holiday, or a computer that wasn't opened for a few weeks, still catches up on everything when it comes back. To make that possible, each device also keeps the daily keys that open old messages for 38 days, so a message held for a month can still be opened when it finally arrives.

When a device rejoins a space, it asks only for what it lacks since it last joined, so catching up is quick. Each space's history is kept on the device too, as a file of its own, up to 5,000 messages and no older than 30 days beyond the newest 300.

## Uplink's twenty relays

For most of its early life Uplink had one relay, at satellite.im. Now it has twenty, spread round the world so that wherever you are there is one close by:

| Region | Cities |
|---|---|
| North America | Seattle, Newark, Toronto, Mexico City |
| South America | São Paulo, Santiago |
| Europe | London, Amsterdam, Paris, Frankfurt, Madrid, Stockholm, Warsaw |
| Africa and the Middle East | Johannesburg, Tel Aviv |
| Asia and Oceania | Mumbai, Singapore, Seoul, Tokyo, Sydney |

A packet only has to reach the nearest relay. From there it is passed on, over links between the relays themselves, to whichever relay your friend is connected to. So someone in Sydney and someone in London each talk to their own local relay and still reach each other.

### Acting as one network

Twenty relays would be a nuisance if each were its own island, with its own usernames, its own circles and its own idea of how much Stardust you have. They are not. Uplink's official relays act as one network:

- **Your account and username** are the same whichever relay you are on. A friend on any official relay is shown by their plain name, never as name@relay.
- **Circles' rooms, presence, Stardust, Files and feedback** all live on one main server behind the relays, so it doesn't matter which relay a circle's members happen to use.
- **Direct messages, pictures, files, calls and invites** all work between friends on different official relays.

This is why, as a user, you can mostly forget that there are twenty. The app picks one, and everything works.

<figure>
<m-screen title="Relay server" back>
  <m-section title="Uplink's relays" foot="They pass messages to each other, so friends on any of them reach you. Press one to use it.">
    <m-row icon="globe" hue="blue" label="Frankfurt" hint="In use · 18 ms" value="18 ms"/>
    <m-row icon="globe" hue="blue" label="Amsterdam" hint="Linked" value="22 ms" tap/>
    <m-row icon="globe" hue="blue" label="London" hint="Linked" value="27 ms"/>
    <m-row icon="globe" hue="blue" label="Seattle" hint="Linked" value="161 ms"/>
  </m-section>
  <m-section>
    <m-row icon="gauge" hue="green" label="Use the fastest relay" hint="Checked every 15 minutes, never during a call" switch="on"/>
  </m-section>
</m-screen>
<figcaption>Settings › Routes › Relay server lists Uplink's relays with their pings; pressing one moves you to it and turns automatic choosing off.</figcaption>
</figure>

### The fastest relay

The app picks the relay for you, and keeps picking. About eight seconds after it starts, and every fifteen minutes after that, it measures how long each official relay takes to answer, its ping. If another relay is clearly nearer than the one in use, it moves. "Clearly" means a quarter nearer, and at least 25 milliseconds nearer: small differences are ignored, so the app doesn't flit back and forth between two relays that are about the same.

It never moves in the middle of a call, because a call is a room on one relay and moving would drop it. And it never moves you off a relay you chose yourself.

If you pick a relay by hand, automatic choosing turns off, on the assumption that you had a reason. To turn it back on, open Settings › Routes › Relay server and switch on **Use the fastest relay**.

> **Tip.** Travelling is where this shows. Fly from Europe to Asia, open the app, and within a quarter of an hour it will have moved to Singapore or Tokyo without your asking.

### The relay map

Settings › Routes › Relay server shows the relays on a world map: every relay at its city, the links between them, each one's ping, and the one in use ringed. Press any relay on the map to move to it.

The map is a real map, drawn from OpenStreetMap tiles that Uplink's own server serves, so looking at it tells no outside map company where you are. You can drag it, pinch or scroll to zoom, double-tap, or use its Zoom in, Zoom out and Whole map buttons.

A small version of the map sits behind the summary at the top of Settings › Routes. On a Mac or a Windows PC, the shield in the title bar opens a popunder with the same map beneath the privacy switches. Chapter 28 describes the title bar in full.

Three other kinds of marks can appear on the map:

- **Diamonds** for relays you added by hand that say where they are.
- **A diamond named "{host}'s relay"** for a circle's relay that someone hosts at home (chapter 26).
- **Your own relay**, if you host one from a computer, placed at your time zone's city: never your address, which the app doesn't know and wouldn't show. This only works on a Mac or Linux, and not when your time zone is UTC. You can take it off the map with the **On the relay map** switch under the hosted relay's settings.

### Your relays

<figure>
<m-screen title="Relay server" back>
  <m-section title="Your relays" foot="Relays other people run, added by their address. Press one to use it.">
    <m-row icon="map-pin" hue="amber" label="relay.example.com" hint="Linked · Lisbon" value="41 ms" chev/>
    <m-field label="Add a relay by its address" placeholder="relay.example.com"/>
    <m-btn kind="secondary" icon="plus" tap>Add</m-btn>
  </m-section>
</m-screen>
<figcaption>A relay you add by hand is kept only once an Uplink relay answers at its address, and shows on the map as a diamond.</figcaption>
</figure>

Below the official relays, Settings › Routes › Relay server has **Your relays**: relays other people run that you have added by their address. You can add up to twenty. A relay is added only once an Uplink relay actually answers at the address you typed, so a typo or a website that isn't a relay is refused. Each shows its ping and whether it is linked to the others, and pressing one moves you to it. **Remove** takes it off the list.

## Relays run by other people

Anyone can run the relay program. A family, a team or a community might run one so that their circles live on a machine they control. Chapter 26 explains how. Here is what it means to be on one.

Under Settings › Routes › Relay server, type the relay's address (relay.example.com is enough) and press **Check it and use it**. Nothing changes unless an Uplink relay answers there. When one does, the app tells you what moving means and switches only when you say so. The page always shows which relay is in use, and **Go back to Uplink's relay** returns you in one press.

### What crosses between relays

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

## Routes

A relay is the main way messages travel, but not the only one. Uplink calls each way a **route**. Settings › Routes shows them, tried from the top. If one fails or gets no answer, the next is tried.

The Routes page is a short page of switches. At the top, a summary card says whether you are **Connected**, **Connecting…**, **Off** or **Not set up**, how many routes are ready, and a mark for each. Below it, a row for each route with its switch, and below those, **Checking the relay**, **People you can reach** and **Lately**. Each row opens a page of its own.

<figure>
<m-screen title="Routes" back>
  <m-section foot="4 of 5 routes ready · 12 people">
    <m-row icon="network" hue="blue" label="Connected" hint="The ways this device reaches another, tried from the top." switch="on"/>
  </m-section>
  <m-section>
    <m-row icon="globe" hue="blue" label="Relay server" hint="Frankfurt · 18 ms" switch="on" chev/>
    <m-row icon="link-2" hue="blue" label="Direct" hint="Straight between your devices and your friends'" switch="on" chev/>
    <m-row icon="wifi" hue="blue" label="Local network" hint="Off" switch="off" chev tap/>
    <m-row icon="message-square" hue="blue" label="SMS" hint="As data texts over the phone network" switch="on" chev/>
    <m-row icon="waves-horizontal" hue="blue" label="LoRa" hint="No board plugged in" switch="on" chev/>
  </m-section>
</m-screen>
<figcaption>Settings › Routes: a summary card, then a switch for each route; pressing a row, not its switch, opens that route's own page.</figcaption>
</figure>

There are five routes:

| Route | What it is | Where |
|---|---|---|
| Relay server | Through one of Uplink's relays, or your own | Everywhere |
| Direct | Straight from your device to another, across the internet | Android, Mac, Windows, Linux |
| Local network | Straight across the Wi-Fi or wired network you share | Android, Mac, Windows, Linux |
| SMS | As data texts over the phone network | Android phones |
| LoRa | By radio, through a Meshtastic board | Android, Mac, Linux |

The relay comes first because it is fast and holds messages for people who are away. The others are there for when it can't carry something, and, in Direct's case, to check that the relay is telling the truth.

### Direct

Direct links your device straight to another device across the internet, with no server between. It is on by default on every device that has it.

Direct only ever links your device with your own other devices and with your friends' devices. A friend here means someone you and they both said yes to, by username or by number. People you only share a circle with, and people who have only asked to be friends, are never linked with and never told anything. Your friends' devices learn where yours is from sealed messages. Nothing goes into any public directory, and what crosses a direct link is sealed exactly as it would be through the relay.

A direct link does tell the friend's device your network address, as any direct connection does. If you'd rather it didn't, switch on **Only through link helpers**. From then on your friends see a helper's address instead of yours, at the cost of slower links. Link helpers are servers that help two devices find each other across networks and pass their sealed packets when no straight path can be made. The relay you use names them.

Calls follow the same rule, and it matters. Every call starts through the relay's call server, called TURN. Only a friend's device, with Direct on and **Only through link helpers** off, is ever allowed a direct connection. Anyone else in a call, such as a stranger in a circle's voice space, always reaches you through the relay, so they never learn your address. Switch Direct off and even calls with friends go through the relay alone.

On a phone, the direct network only runs for something of your own: a message you send, or the relay being unreachable while you use the app. It stops two minutes after, so it doesn't wear the battery down. On a computer it stays up while the route is on.

While you are shown as **Invisible**, your device makes no direct links with friends, since a link would show you are there. Your own devices still link with each other.

### Local network

The local network route links devices on the same Wi-Fi or wired network, with no server and no internet at all. It is for a cabin with a router and no line, a plane's Wi-Fi with nothing behind it, or an office whose internet is down. It comes after the relay and Direct.

It starts off. Switch it on under Settings › Routes on an Android phone or a computer. The first time, a Mac asks whether Uplink may find devices on your local network, and Windows asks whether it may be reached on private networks. Say yes, or the route stays down.

Finding each other is done carefully. Every few seconds your device announces itself to the network in a way only your own devices and your friends' can recognise. The announcement carries a mark for each of them, made from the key you already share, good for ten minutes, and mixed with noise that looks the same. Anyone else on the network can tell that some copy of Uplink is at that address, and roughly how many people it could be for at most (under 8, under 16 and so on). They cannot tell who you are, who your friends are or how many you have.

Before anything is sent, each device proves to the other that it holds your shared key, and everything after is sealed for that link on top of the sealing every message already has. The route speaks only to private addresses on networks your device is actually on, never to the open internet.

With no internet, what you write in a group reaches the members on the same network with you. The others are owed it and get it as soon as any route reaches them, for up to a week.

> **Note.** Many guest and hotel networks keep devices apart. There nothing is found, and the other routes carry everything as before. The same happens on an Android phone joined to a Wi-Fi with no internet while mobile data is on: Android sends everything by mobile data.

### SMS

On an Android phone, when the relay can't be reached, a message to a friend can go as a data text over the phone network. It is still sealed, needs no internet, and can reach a phone whose app is closed. Each piece is 133 bytes and a message can be six pieces at most. Because each one counts as a text on your plan, only small messages go this way, and the app never chooses it for something not worth the cost.

### LoRa radio

The last route is radio. LoRa is a long-range, low-power radio, and Meshtastic is free software that turns small LoRa boards into a mesh network where every board passes packets on. Two boards reach each other a few kilometres apart in the open, and further where other Meshtastic boards are about. It needs no internet and no phone signal. It is slow and the air is shared, so it comes last and carries only what nothing else can reach.

You need a Meshtastic board for each of you, such as a Heltec WiFi LoRa 32, set to your country's region and to the same channel. Meshtastic's own flasher and app set a board up.

How you connect it depends on the device:

- **On an Android phone**, plug the board in with a USB cable (USB-C to USB-C, or through an OTG adapter). Android offers to open Uplink for it. Tick Always and Uplink can use it from then on without asking. With Uplink already open, it takes the board the moment you plug it in, and the route turns itself on.
- **On a Mac or Linux**, plug it in by USB, pick its port under Settings › Routes › LoRa board (a name like /dev/cu.usbserial-0001), and press **Use this board**.
- **A board on your Wi-Fi** works from any device: type its address, such as 192.168.1.20 or Meshtastic.local.

When a board comes up, Uplink says a short, sealed hello to the friends you were most recently in touch with. Each one whose board and app hear it answers, and the LoRa board page lists the friends heard on the mesh, each with their board. From then on, when nothing else reaches one of them, what you write goes to them by radio.

<figure>
<m-screen title="LoRa" back>
  <m-section>
    <m-row icon="waves-horizontal" hue="amber" label="LoRa" hint="Ready. By radio, through a Meshtastic board. Slow, so only small things go this way." switch="on"/>
    <m-row icon="usb" hue="amber" label="LoRa board" hint="Heltec V3 · USB"/>
  </m-section>
  <m-section title="Heard on the mesh">
    <m-row icon="users" hue="rose" label="Maya Chen" hint="Her board, heard 2 min ago"/>
    <m-row icon="users" hue="teal" label="Sam Ortiz" hint="His board, heard 9 min ago"/>
  </m-section>
</m-screen>
<figcaption>With a Meshtastic board plugged in, the LoRa page lists the friends whose boards answered the app's sealed hello.</figcaption>
</figure>

Some practical limits:

- **Size.** A radio packet holds about 200 bytes. A longer message crosses in up to six pieces and is put back together, so about 900 characters at most. Pictures, files and calls don't go this way.
- **Speed.** A text and its answer take a few seconds between two boards in range, about two seconds one way on Meshtastic's LongFast setting. Further across a mesh, or on a busy channel, it takes longer.
- **Addressing.** The first message to a friend goes to every board on the channel. Once their answer comes, the app knows their board and sends to it alone, with Meshtastic's confirmation that it arrived. A refused or lost packet is sent to all boards again.
- **Privacy.** What goes over the air is sealed between the two of you before it reaches the board, and the board adds its channel's encryption on top. Everyone on the channel hears every packet but only the friend it was sealed for can open it. Others can see that a packet came from a board, its size, and the 16-byte name your app is known by to your friends. On Meshtastic's default channel anyone with a board can see that much; a private channel shared only with friends hides it.
- **Not yet:** iPhones, which would need Bluetooth, and Windows serial ports. A board on Wi-Fi does work from Windows.

If the board is unplugged, the route says so and tries again every fifteen seconds.

## Checking the relay

Because the relay comes first, it is worth asking what happens if a relay misbehaves: drops a message, holds one back, or hands someone's username to another key. Uplink checks.

**Usernames.** Each friend you added by username is looked up again once a day, and your own each time you connect. If the relay that once gave a friend's username to them now gives it to another account, their profile says so. Usually it means they changed or gave up the name and someone else took it. Either way you are still talking to the friend you added: the relay can't swap them for someone else, because your app holds their key, not just their name.

**Add-me links** carry your account's key after a # sign, which browsers never send to any server. Whoever opens your link adds that key and no other, whatever a relay says.

**Messages.** With Direct on, your device and a friend's compare over a direct link which messages went between them and when, never what they said. Anything your device never got is sent again straight. Only then is anything held against the relay, and only as the friend's device's word.

<figure>
<m-screen title="Checking the relay" back>
  <m-section foot="Usernames are looked up once a day; messages are compared over direct links, never what they said.">
    <m-row icon="shield-check" hue="green" label="It got nothing wrong" hint="Last checked 5 min ago, with 3 devices"/>
    <m-row icon="refresh-cw" hue="blue" label="Check now" hint="Dials the friends the relay says are online" chev tap/>
  </m-section>
</m-screen>
<figcaption>Checking the relay holds the relay's word up against what your friends' devices say.</figcaption>
</figure>

Under **Checking the relay**, **Check now** dials the friends the relay says are online, once a minute at most. It says **It got nothing wrong** when everything matched.

## Seeing which route carried what

**People you can reach** lists each conversation the routes reach, the most recent first, with the route that last carried something to them and the one that last brought something back, and when. A group goes person by person, because one member might be on the relay while another, sitting beside you, is on the local network. Press someone to send a test: **By the relay server only**, **By a direct link only**, **By the local network only**, or **By SMS only** (one text on your plan). **Lately** shows how recent messages went.

This list is kept on your device for a week, in a file no backup takes, and deleted when you sign out. It holds which route and when, never anything that was said.

**Invite someone by text** opens a new chat with an invitation written, for people who don't have Uplink yet.

## Your devices on different relays

With twenty relays and the app picking the nearest, your phone and your computer can end up on different relays: your phone on Frankfurt because you're on mobile data, your laptop on London. Early on this caused a problem. A relay passed an account's own traffic, the copies of messages you send so your other devices see them, only to that account's devices on the same relay. So a phone and a computer on different relays could miss each other's messages.

Since version 0.13.39 every device of an account also joins a private room that only that account's devices can enter, called its **own room**. Copies of the messages you send, read marks, catching up, vouches, profile changes and call signals go both by the relay and through that room. Copies are sent again until another of your devices confirms them, for up to half an hour, and every message carries its own id end to end so nothing is stored twice.

The result is that what you read on your phone is read on your laptop, and what you send from one appears on the other, whichever relays they happen to be on. Both devices need version 0.13.39 or newer.

> **Note.** Two gaps remain. A third device sometimes gets copies only when it catches up, rather than at once. And devices split between Uplink's relays and a self-hosted relay still don't meet in the own room.

## When Uplink's relays are down

The last piece is resilience. If none of Uplink's official relays answers for thirty seconds, the app moves to a relay that one of your circles has, hosted by a member on their own computer (chapter 26 explains these circle relays). It goes through a hop, so that relay doesn't learn your address, and moves back as soon as an official relay answers again. It never moves during a call.

If a circle has only one relay up, a hop isn't possible, so the app asks first: "{host}'s relay will see your IP address. Go on?" While you are on a circle's relays, the title bar on a computer says **On {circle}'s relays** in the warning colour, so it is never a surprise.

## In short

- A relay passes sealed packets it cannot read, holds them for a month for anyone away, and keeps the meeting places: presence, rooms, the directory, backups and files.
- Uplink has twenty relays that act as one network. The app picks the fastest, checks every fifteen minutes, and never moves during a call.
- The map in Settings › Routes › Relay server shows them all, lets you move by pressing one, and shows relays you added as diamonds.
- Community relays are separate places. Friends can cross between relays where both keepers allow it, but circles, spaces and calls stay on one relay.
- Besides the relay there are four other routes: Direct, Local network, SMS and LoRa radio. Each is tried in turn when the one before can't carry something.
- Your app checks the relay's word on usernames and messages.
- Your own devices stay in step through their own room, even on different relays.
- If the official relays go down, your circles' own relays carry on.
