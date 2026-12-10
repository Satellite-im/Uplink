# VPN

> Uplink's connections through a relay in another city: 5 GB free each month, signed by your wallet.

Uplink has a VPN of its own, from 0.13.43. Turn it on and Uplink's connections leave through one of Uplink's relays in a city you pick, so the relays, link previews and files Uplink reaches see the relay's address, not yours. 5 GB a month are free. Your wallet signs each connection; nothing is spent.

*Picture of the app: Settings › VPN.*

## Turn it on

1. **Open Settings › VPN**

   It's beside Security. On a Mac or PC, the globe in the title bar opens the same.
2. **Pick a city**

   Under **Leave through**, each of Uplink's relays has its ping from you, **Full** where it has no room just now, or **Not answering**. Press one.
3. **Switch it on**

   It says **Connecting…**, then **On** with the city. Your [Uplink wallet](https://uplinkmessenger.com/docs/wallet/#own) signs the connection by itself. A wallet app you connected instead asks you to sign it: **Sign in your wallet**. Signing spends nothing.

Once on, it stays on for a day without signing again: a dropped connection or the app restarting reconnects by itself. Turning it off ends that.

## Only Uplink's connections

Only Uplink goes through the VPN: the relays, link previews and files it reaches. Other apps on your device go out as usual, so there's no system VPN to allow and no icon in your status bar. While it's on, Direct is off (friends' devices are reached through the relay instead), and if [Tor](https://uplinkmessenger.com/docs/privacy/#hide) is on too, Tor comes first. The VPN's own sign-in and app updates go straight.

The relay passes Uplink's traffic on and counts how much, never where it went, and keeps no logs of it.

## Your data each month

- **5 GB free** each month, at up to 20 Mbit/s. The page shows what's used on a ring, and the day it starts again.
- When it's used up, the VPN turns itself off and says so.
- The free 5 GB is for each wallet, and each account has one wallet for the VPN: a wallet already used by another account is refused.

### More data

Buy more with [Stardust](https://uplinkmessenger.com/docs/stardust/): packs of 1, 5 or 20 GB at 200 Stardust a GB, asked before anything is spent. Bought data is used after the free data and carries over from month to month. At most 100 GB can be bought for a wallet in any 30 days. Buying with money is coming later.

## Who can use it

- **An account a week old**, with recovery words. A newer one is told to try again in a few days.
- **One device at a time** for each wallet: turning it on on another device with the same wallet turns it off here, and says so.
- **Where:** Android, Mac, Windows and Linux, inside the app. On an iPhone it's **coming soon**, and it isn't offered in a browser.

## The globe in the title bar

On a Mac and on Windows, a globe beside the shield shows the VPN: grey while off, coloured while connecting, and with the flag of the country you appear in while on. Press it for its switch, a world map with every city, its flag and its ping and the one you chose ringed, **You appear in Frankfurt**, this month's data, and the VPN's settings.

## How it differs from the other ways

| **Mask my IP address** | Keeps your address from the people you talk to: calls and links with friends go through the relay. Your relay still sees it. |
| --- | --- |
| **Route through Tor** or **another relay** | Keeps your address from your relay too. Tor is slower. |
| **VPN** | Everything Uplink reaches sees the VPN relay's address, in the city you pick. The VPN relay sees yours and how much you send. |

See [Hiding your address](https://uplinkmessenger.com/docs/privacy/#hide).

---

This page on the web: https://uplinkmessenger.com/docs/vpn/
