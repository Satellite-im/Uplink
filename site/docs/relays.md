# Uplink's relays and the map

> Twenty relays around the world acting as one, the fastest picked for you, the map, and relays you add.

A relay passes sealed messages between Uplink apps. Uplink runs twenty of them around the world, and they act as one: whichever you're on, you're the same you, with the same friends, circles, Stardust and files. Your app uses the fastest by itself. You can see them all on a map, move to another, and add relays other people run.

## Twenty relays, one network

| Where | Relays |
| --- | --- |
| The Americas | Seattle, New Jersey, Toronto, Mexico City, São Paulo, Santiago |
| Europe | London, Paris, Madrid, Amsterdam, Frankfurt, Stockholm, Warsaw |
| Africa and the Middle East | Johannesburg, Tel Aviv |
| Asia and Oceania | Mumbai, Singapore, Seoul, Tokyo, Sydney |

- **One network.** Accounts, usernames, circles' rooms, who's online, Stardust, files and feedback live on Uplink's main server behind them, so they're the same on every relay. Friends on different relays have plain usernames (never `name@relay`), and calls, circles, pictures, files, Stardust and invites all reach them.
- **Your own devices.** Your phone and your computer can each be on a different relay and still stay in step: see [Your own devices on different relays](https://uplinkmessenger.com/docs/routes/#devices).
- **What a relay sees.** Which installs talk and when, and your device's network address, never what is said. To keep your address from it too, see [Hiding your address](https://uplinkmessenger.com/docs/privacy/#hide).
- **What it keeps.** Messages for someone who is away, for up to 30 days, and a month of each space's chat, so a device that was away catches up.

## The fastest relay

Eight seconds after the app starts, and every 15 minutes after, it times Uplink's relays from your device. It moves to one that is a quarter nearer than yours (and at least 25 ms nearer). It never moves during a call, and never away from a relay of your own.

Choosing a relay by hand turns this off. **Settings › Routes › Relay server › Use the fastest relay** turns it on again.

## The relay map

*Picture of the app: Settings › Routes › Relay server.*

**Settings › Routes › Relay server** draws the relays on a world map: each with its ping from your device, the links between them, and the one you're on ringed. Press a relay to move to it.

- **Move around it:** drag it, pinch or scroll to zoom, double-tap, or use its zoom buttons; **Whole map** shows everything again.
- **Diamonds** are relays that aren't Uplink's: one you added that says where it is, and a relay someone in your circles [hosts for them](https://uplinkmessenger.com/docs/host-relay/), named as theirs and placed at their time zone's city, never their address.
- **On a Mac or PC**, the shield in the title bar opens the same map, with your privacy switches above it. **Show in the title bar** takes the relay's city and ping off the bar.

The map is drawn from OpenStreetMap, served by Uplink's own server, so looking at it tells no map company where you are.

## Your relays

Relays other people run can be added by their address under **Settings › Routes › Relay server › Your relays**: up to twenty, each added only once an Uplink relay answers there. Each shows how it answers, its ping, and whether it links with other relays. Press one to move to it (the app says what moving means first), or **Remove** it. They're listed in the title bar's card too. Moving to one of them is moving to a community relay: see [Friends on another relay](https://uplinkmessenger.com/docs/routes/#across) for what crosses.

## Run a relay, earn Stardust

A relay of your own on a server, linked with Uplink's, can be paid in Stardust for being up. See [Stardust for running a relay](https://uplinkmessenger.com/docs/stardust/#relays).

---

This page on the web: https://uplinkmessenger.com/docs/relays/
