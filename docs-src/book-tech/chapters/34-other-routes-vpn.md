# 12. The other routes, and the VPN

The relay comes first because it is fast, reaches any network and keeps messages for people who are away. But Uplink was built with more than one way to move a packet, so the app keeps working when the relay is unreachable, when there is a network but no internet, or no network at all. This chapter covers those routes, how the switchboard chooses, and the VPN, which is not a route but changes how the app's own connections leave the device.

## The routes side by side

| Route | Largest piece | Pieces | Answer waited for | Costs money | Wakes a closed app | Where |
|---|---|---|---|---|---|---|
| Relay | 60 KiB | 1 | 4 s | no | via the platform (ch. 32) | everywhere |
| Direct | 60 KiB | 1 | 4 s | no | no | Android, Mac, Windows, Linux |
| Local network | 60 KiB | 1 | 4 s | no | no | Android, Mac, Windows, Linux |
| SMS | 133 bytes | 6 | no | yes | yes | Android phones |
| LoRa | 200 bytes | 6 | no | no | no | Android (USB), Mac, Linux, any (board on Wi-Fi) |

> **Architecture.** Every route carries the same sealed packets. Nothing above the routes knows which one was used, which is why a route can be added, removed or switched off without the rest of the app changing. The three big routes share one packet size so a packet made for one fits the others.

## How the switchboard chooses

The routes are tried in order: relay, Direct, local network, SMS, then any route not named (LoRa). For each message:

1. **Skip** a route that is switched off, not up, does not reach this person, cannot carry the packet even in pieces, or costs money when this message may not. Only a ringing call, a first greeting and a test may use a route that costs money.
2. **Hand** the packet to the first route left. If it throws, try the next.
3. **Wait** up to 4 seconds for the friend's acknowledgement on a route that can give one quickly. With none, try the next.
4. **Stop** when a route says it *kept* the packet (the person is away), unless the message is urgent, in which case keep going so a route that wakes a closed app gets its turn.
5. **Answers go back the way they came**: an acknowledgement goes by the route the message came by, on Direct by the very stream it came on, and never by a route that costs money.

Once the relay has only kept a packet, or got no answer in time, Direct is used only if a link to the friend is **already open**: nothing is dialled for someone who is away or slow. Settings shows, per conversation, which route last carried something each way; that list stays on the device for a week, holding route names and times only.

## Direct

### What it is

Direct is a peer-to-peer route between this device and the devices of the account's own siblings and its friends, with no relay in between. It runs on a networking core written in Rust on **iroh**, which connects devices by their public keys over QUIC, punches through routers where it can, and falls back to a **link helper** (iroh's relay server) where it cannot.[^1]

```
   my device                                         friend's device
   +--------+   QUIC, hole-punched where possible   +--------+
   | iroh   |<------------------------------------->| iroh   |
   | node   |                                       | node   |
   +--------+          or, failing that             +--------+
        \                                              /
         +------------> link helper <-----------------+
                  (sees node ids, addresses, sizes;
                   never accounts or content)
```

### Design decisions

- **Nothing public.** The node does no public address lookup at all: no DNS records, no DHT, no local discovery. Where a device is, only its friends' devices and its own siblings hear, in sealed envelopes of their own kind ("here is my device card and where I am"; "tell me yours"; "bring your node up and meet me").
- **Link helpers are the relay's.** iroh's public helpers are for development use only, so the app ships with none. The relay names up to four at sign-in. With none, links work only between devices that can reach each other as they are, such as two on one network.
- **A stream proves whose it is.** Each end sends a 16-byte nonce, then a proof: an HMAC-SHA256, under a key derived from what the two accounts already seal with, over both accounts, both node ids and both nonces. Nothing is sent or taken until the proof checks out. So a packet only ever goes to a device that proved it belongs to the right account.
- **A phone's node runs only for a reason.** A node keeps its paths warm every few seconds, which would cost a phone megabytes a day and a radio that never sleeps. So on a phone it starts for a send of its own, a meeting it asked for or answered, or the relay being down while the app is in use, and stops two minutes after the last. A computer's stays up.
- **On by default** wherever the build carries the core; not in the iPhone app or the browser yet. Only accepted friends (never group members or people who only asked) are linked with.

### Limits

| Limit | Value |
|---|---|
| Streams with one device | 2 proved, 2 proving; 10 new a minute |
| Frames on one stream | 100 at once, then 10 a second (an account's devices: 150, then 15) |
| Meetings answered | 6 an hour per friend, 12 in all |
| A silent stream | closed after 90 seconds |

Frames beyond those rates are dropped and counted; anything that matters is sent again until answered.

> **Key idea.** Direct also checks the relay. Over an open direct link, two friends' devices compare which messages went between them and when (never what was said); anything one never got by the relay is sent again straight, and only what then arrives straight is held against the relay, as the other device's word.[^2]

### What a friend learns

A friend's device learns this device's network address, as with any direct connection, and on a phone only while the app is in use. "Only through link helpers" hides it: friends then see the helper's address, at the cost of slower links. While the person is shown as Invisible, no direct links are made with friends at all, because a link would show the device is there.

## The local network

### What it is

Two devices on the same Wi-Fi or wired network find each other and exchange sealed packets directly, with no server and no internet: a cabin, a plane's Wi-Fi with nothing behind it, an office whose line is down. It is all in the app (no Rust core needed), on Android, Mac, Windows and Linux. It starts **off**; switching it on is what makes a Mac ask about the local network and Windows about its firewall.[^3]

### Finding each other without naming anyone

Every five seconds a device broadcasts a beacon over UDP on each private IPv4 network it has an address on:

```
beacon
  "GL", a version byte
  this run's random name          8 bytes
  the TCP port it listens on      2 bytes
  the current ten-minute window   4 bytes
  how many marks follow           1 byte
  marks                           8 bytes each
```

A **mark** is 8 bytes of an HMAC, under a key derived from what two accounts already seal with, over both accounts, the window, the run, the port and the sending address. Only the other account's devices can compute it, and only for that address, so a beacon replayed from elsewhere is recognised by nobody. Noise marks pad the count to 8, 16, 32, 64, 128 or 160, the same whether or not the person is Invisible. The network learns that a copy of Uplink is at an address and roughly how many people it could have, not who.

### Linking

One device connects to the other's TCP port: the one whose run has the lesser name at once, the other after two seconds if nothing came, so it works even where only one direction hears broadcasts.

1. The one connecting sends its run, a 16-byte nonce, the time window and a **knock**, an HMAC that only one of the listener's people could make.
2. The listener, if the knock is one of its people's, answers with its own nonce and a proof.
3. The one connecting answers with its proof.
4. Every frame after that is sealed again with AES-256-GCM under a key made for this link and this direction, and counted: a frame repeated or out of turn ends the link.

A knock that is nobody's is closed without a word.

### What it holds itself to

It speaks only at private IPv4 addresses (10/8, 172.16/12, 192.168/16) on a network the device is on, links only with the account's own devices and friends, and on a phone runs only while the app is in use. Every input is rate-limited (datagrams read, beacons from unknown runs, connections per address), and a link that sends more than 400 frames at once or 200 a second is closed.

> **Not yet.** Not on the iPhone (it needs a multicast entitlement Apple grants app by app, not yet asked for). Guest networks that isolate devices find nothing, and a phone on an internet-less Wi-Fi with mobile data on sends everything by mobile data. IPv4 only. Two copies on one Mac were seen linking; two separate devices on a real Wi-Fi had not been seen when the design note was written.

## SMS

An Android phone can send a packet as a **data text**: an SMS addressed to port 16962, which Android hands to the app listening there and to no other. It never appears in the phone's messages, and works whether or not Uplink is the default texting app.

- **Size**: 133 bytes a text (140, less 7 for the port header), up to six texts for one packet. A sealed call ring is 123 bytes: one text.
- **Sealing**: always the older pair sealing; the forward-secrecy prekey would not fit.
- **Cost**: each text counts on the plan, so only a ringing call, a first greeting or a test goes this way.
- **It wakes a closed app.** A data text that arrives while the app is closed is kept (up to sixty, for a day) and handed over when it opens.
- **A wake-up**: when the relay only *kept* a message for a friend added by phone number, the app may send them an empty, unsealed "wake" data text (at most every ten minutes per friend), so their phone can say a message is waiting without the app running.

> **Note.** Some carriers do not pass data texts at all. One crossing between two real phones had not been confirmed when the network design note was written; it was seen only on emulators.

## LoRa radio

The slowest route carries Uplink's packets by radio through a **Meshtastic** board: no internet, no phone signal, a few kilometres between boards in the open, further where other boards relay packets.

### How it fits

```
  app --sealed packet--> board (USB, serial, or TCP 4403 over Wi-Fi)
                           |  Meshtastic: channel encryption on top,
                           v  PRIVATE_APP port, mesh relays it
                         friend's board --> friend's app
```

- A mesh packet holds 233 bytes; Uplink uses **200** per piece and up to **six** pieces, so about 900 characters at most. Pictures, files and calls never go this way.
- Packets are sealed before they reach the board, with the older pair sealing; the board adds its channel's encryption on top. Everyone on the channel hears every packet, but only the friend it was sealed for can open it.
- **Whom to send to.** The first message to a friend goes to every board on the channel. When the route starts, it sends a short sealed hello to recent friends; each answer tells it which board that friend is on, and from then on packets go to that board alone, with Meshtastic's delivery confirmation. Which board someone was heard from is only ever a guess; nothing is trusted from it.
- **Speed**: about two seconds one way on Meshtastic's LongFast setting. Unplugged, the route retries every 15 seconds.

> **Careful.** On Meshtastic's default channel, anyone with a board can see that a packet came from a board, its size, and the sender's 16-byte install name in the packet header. That name is a hash of a key, not a person, but a private channel shared only with friends hides even that.

> **Not yet.** iPhones (which would need Bluetooth), Windows serial ports, and finding boards on the network automatically.

## The way out: one exit for the app's connections

Separately from the routes, every internet connection the app makes (the relay's WebSocket and the file store's HTTPS included) asks one place how to leave the device: straight, through **Tor**, through **another relay** (a hop that carries connections to relays only), or through the **VPN**. All of them fail closed: with a way chosen but not working yet, nothing goes straight in its place. Local addresses always go straight. While any of them is on, Direct is off, so no friend's device learns the address and calls go through the relay alone. None carries call media, which WebRTC sends from its own sockets. Part Two covers Tor and the hop as privacy tools.[^4]

## The VPN

### What it is

Uplink's VPN tunnels **the app's own traffic** through WireGuard to an exit on one of Uplink's relays, and nothing else on the device. It was made app-only on purpose, so the free allowance is spent on Uplink and not on every other program.

```
   Uplink's connections
          |
   SOCKS5 proxy on loopback      (only this app's username accepted)
          |
   WireGuard in the app's core   (boringtun for the protocol,
          |                       a TCP/IP stack in Rust inside)
          |  UDP
   VPN node on a relay  --->  the internet
```

There is no system tunnel and no permission prompt. Each stream the app asks the proxy for becomes a TCP connection inside the tunnel, its name looked up through the tunnel, never on the device. The proxy insists on the app's own username, so no other program can spend the allowance. IPv4 only, as the exits are.

### Three parties, joined by signed words

| Party | Role |
|---|---|
| The authority | Lists the nodes, checks the account and the wallet, signs a lease |
| A node | Takes a signed lease and lets this device's WireGuard key in |
| The app | Makes a fresh WireGuard key per lease, brings up the tunnel |

Turning it on:

1. The app fetches the nodes and asks the authority for a challenge, signing with the account's identity key.
2. **The first time only**, the built-in wallet signs a plain-text statement naming the relay, wallet, device, account and challenge; after that the wallet is bound, and leases are asked with the account's key alone.
3. The authority signs a **lease** good for a day; the node admits the lease's fresh WireGuard key; the tunnel comes up and the app's connections switch to it.

A dropped tunnel comes back with the same lease while it lasts; usage is reported each minute; turning the VPN off ends the lease. Lease requests and app updates go straight, not through the tunnel.

### Limits

| Limit | Default |
|---|---|
| Free data | 5 GB a month per wallet |
| Speed | 20 Mbit/s |
| Account age, wallets | at least 7 days; one wallet per account |
| One node | 100 people at once, 1 TB a month |
| More data | 200 Stardust a GB, at most 100 GB bought in 30 days; bought data is spent after the free month and carries over |

> **Not yet.** The core's VPN runs on Android, the Mac, Windows and Linux. An iPhone has no core; its system tunnel is built but switched off until it is signed for one, and the app says "coming soon" there. A browser has none. Stardust is on a test network (Part Six).

## In short

- Five routes carry the same sealed packets: relay, Direct, local network, SMS and LoRa, tried in that order, with an answer waited for 4 seconds on the fast ones.
- Direct is iroh over QUIC between friends' and siblings' devices, with no public lookup, relay-named link helpers, proved streams, and a phone node that runs only when needed.
- The local network route finds friends by beacons only they can recognise, padded with noise, and seals each link a second time.
- SMS (133 bytes a text, up to six) is the only route that costs money and the only one that wakes a closed phone by itself; LoRa (200 bytes a piece, up to six) reaches where nothing else does.
- The app's own connections leave by one exit, straight, through Tor, a relay hop, or the VPN: app-only WireGuard in the core behind a loopback SOCKS proxy, 5 GB a month free at 20 Mbit/s.

[^1]: The design of the direct network, including what a link helper sees, is in the repository's OPEN_NETWORK design note, section 2. The core uses iroh 1.5 with port mapping on routers and iroh's metrics turned off.
[^2]: The ledger keeps, per friend, what was sent and received (names and times, never words) for seven days and at most 500 of each, in files outside any backup. Without Direct, the relay is checked only by looking up friends' usernames again once a day.
[^3]: The local network route's full design, including every rate limit and the findings of an independent review in November 2026, is in the repository's network design note under "The local network route".
[^4]: Tor runs as Arti inside the same Rust core; the relay hop is a SOCKS proxy whose connections are WebSockets through another relay. An iPhone has no core, so no Tor, but it can use a relay hop.
