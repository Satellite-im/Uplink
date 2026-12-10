# Host a relay for your circles

> Give your circles drive space and traffic: in Uplink, in Uplink Relay with Uplink closed, or on a server behind a home router. Downloads and pairing.

A relay of yours gives the circles you're in some of your drive and your connection. It keeps a month of their chats so members who were away catch up, carries their messages, DMs and files (and carries on when Uplink's relays are down), adds room to their Files spaces, and passes connections on so no member sees another's address. Everything it carries is sealed on the sender's device: you see how much each circle uses, never what anyone says.

There are three ways to run it. They are the same relay with the same key, so you can move it from one to another and your circles don't notice.

[**In Uplink**Settings › Host Relay. It runs while Uplink is open.](https://uplinkmessenger.com/docs/host-relay/#in-uplink) [**Uplink Relay, on a Mac**In the menu bar, running with Uplink closed.](https://uplinkmessenger.com/docs/host-relay/#uplink-relay) [**On a server**Linux or a Mac with no screen, behind a home router too.](https://uplinkmessenger.com/docs/host-relay/#server)

## Download

| For | Download |
| --- | --- |
| A Mac, in the menu bar (Apple silicon, macOS 12 or later) | [uplink-relay-mac.dmg](https://uplinkmessenger.com/uplink-relay-mac.dmg) |
| A Linux server, x64 | [uplink-relay-server-linux-x64.tar.gz](https://uplinkmessenger.com/uplink-relay-server-linux-x64.tar.gz) |
| A Linux server, arm64 (a Raspberry Pi 4 or 5, most NAS boxes) | [uplink-relay-server-linux-arm64.tar.gz](https://uplinkmessenger.com/uplink-relay-server-linux-arm64.tar.gz) |
| A Mac with no screen (Apple silicon) | [uplink-relay-server-macos-arm64.zip](https://uplinkmessenger.com/uplink-relay-server-macos-arm64.zip) |

Each file's size and SHA-256 are in [relay-apps.json](https://uplinkmessenger.com/relay-apps.json). Uplink Relay for Windows, and with a window on Linux, are coming; until then, host it in Uplink on those computers. Hosting a relay isn't offered on an iPhone or in a browser.

## In Uplink

1. **Open Host Relay**

   In Uplink on a computer, or an Android phone, open **Settings › Host Relay**.
2. **Choose what to give**

   Pick a drive and how much of it (a slider up to everything free on it), how fast it may upload and download, and how much a month with the day it starts again. **Only on Wi-Fi or Ethernet** keeps it off mobile data; on a phone it always pauses there. It never takes more than you choose, and pausing it gives the space back to you. If the drive gets within 5% of full, it stops taking new files and says so.
3. **Offer it to your circles**

   Switch on the circles that get it, and give each a share of the disk: evenly unless you choose, and a share not used lends its room to the others until it needs it back. Where you are the circle's owner or an admin, it's accepted at once. Otherwise the owner or an admin is asked (see [Offers](https://uplinkmessenger.com/docs/host-relay/#offers)).
4. **Set a pass phrase, if you like**

   A pass phrase is needed only by those who use your relay directly; your circles reach it either way.

It runs while Uplink is open. To keep it running with Uplink closed, move it to Uplink Relay. If Uplink Relay is installed but not running, Host Relay says **Uplink Relay isn't open**, with **Open Uplink Relay** and **Run it here**.

## The dashboard

Once it runs, **Settings › Host Relay** is its dashboard: whether it's **Linked** and **Reachable** and how much disk is free, then tiles for upload, download, this month, storage, who is connected and the hops it passes on, a chart of traffic over time (by circle and by kind, never by person), each circle with its state and share, its limits behind **Edit**, a few lines of what happened lately, and how it is reached.

- **What it does for a circle:** keeps its history (a month of chats, so members who were away catch up), carries its messages, DMs and files, adds room to its Files spaces (a circle relay adds its share to the 5 GB each Files space has), and hides members' addresses from each other by passing connections on.
- **On a big drive** history stops at 100 GB and held DMs at 50 GB; the rest of your share goes to the circles' files.
- **On the relay map.** A relay hosted here is placed on the [relay map](https://uplinkmessenger.com/docs/relays/#map) at your time zone's city, never your address (on a Mac or Linux). Switch **On the relay map** off under its settings to leave it off.
- **Let my circles reach me directly if Uplink's relays are down (they'll see my IP address).** Off unless you switch it on. See [When Uplink's relays are down](https://uplinkmessenger.com/docs/host-relay/#fallback).

## Offers

Choosing a circle posts a signed offer to it. If you're its owner or an admin, it's accepted at once. If not, the owner and admins see it in the circle's members list, **Ana offered a circle relay: 20 GB, up to 5 MB/s**, with **Accept** and **Decline**. Offers, accepts, withdrawals and declines are also told in the circle's system space, by the host's name.

- An accepted relay is good for 90 days and renews itself while both stay.
- Everyone in the circle sees **Circle relays** below the members, by whose relay it is, never by its address.
- The host, the owner or an admin can withdraw it at any time.

## Share with everyone on Uplink

**Share with everyone on Uplink**, off unless you switch it on, gives part of your relay to the whole network, not just your circles. People reach it through one of Uplink's relays first, so it never sees their addresses, and everything it holds is sealed. Uplink's relays watch how much each such relay takes and never leave one of them the only copy of anything.

## When Uplink's relays are down

If none of Uplink's relays answers for 30 seconds, the app moves by itself to a relay one of your circles has been given, reached through a hop so the relay doesn't see your address, and moves back as soon as one of Uplink's answers. It never moves during a call. If a circle's only relay up is one you'd reach straight, the app asks first: **Ana's relay will see your IP address. Go on?** While you're there, the title bar's shield says **On Book club's relays** in a warning colour, and **Settings › Routes › Relay server** says which relay and what doesn't work there.

## Uplink Relay, on a Mac

1. **Install it**

   Open [uplink-relay-mac.dmg](https://uplinkmessenger.com/uplink-relay-mac.dmg) and drag Uplink Relay to Applications. Or, from Uplink: **Settings › Host Relay › Uplink Relay › Download Uplink Relay**.
2. **Move the relay to it**

   In Uplink, **Settings › Host Relay › Uplink Relay › Run it in Uplink Relay**. Uplink hands the relay over (its key, its choices and its pass phrase) and stops running it; Uplink Relay opens in the menu bar and carries on. To bring it back, press **Run it in Uplink instead** in either.
3. **Start it with the Mac, if you like**

   Switch on **Start with this computer** in Uplink Relay's window. Closing the window leaves it running in the menu bar.

## On a server

For a computer that stays on, such as a home server or a NAS. Nothing listens on it: it keeps one link out to Uplink's relays, and your circles and your phone reach it through that, so a home router or CGNAT changes nothing.

```
tar xzf uplink-relay-server-linux-x64.tar.gz
cd uplink-relay-server-linux-x64
bin/uplink_relay run        # prints a pairing code and its QR code
bin/uplink_relay install    # runs it as a service from now on
```

`install` writes a systemd user unit on Linux (run `loginctl enable-linger` once, so it runs with nobody logged in) or a LaunchAgent on a Mac; `install --system` writes a system service instead. `bin/uplink_relay help` lists everything else: `pair` for a new code, `status`, `managers` and `unpair`.

## Manage it from Uplink

1. **Get a code**

   A new relay prints a pairing code when it first runs; `bin/uplink_relay pair` prints another. Each lasts 30 minutes.
2. **Pair**

   In Uplink, **Settings › Host Relay › Manage a relay on another device**. Paste the **Link** line the relay printed, or type its relay name and code, or scan its QR code, and press **Pair**. Pairing goes through Uplink's relays, so the relay can be anywhere.
3. **Use the dashboard**

   The same dashboard as for a relay in Uplink: what it holds and carries for each circle, its limits, and pause. The device that manages it is offered every drive on the server, at its whole size. Your requests travel through the Uplink relay it is linked to, signed by your device, and only devices you paired are listened to (eight at most).

> **Your own relay server is something else.** This relay helps the circles you're in, beside Uplink's relays. To run a whole relay of your own that apps connect to instead of Uplink's, see [Run your own relay](https://uplinkmessenger.com/docs/self-hosting/).

---

This page on the web: https://uplinkmessenger.com/docs/host-relay/
