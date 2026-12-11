# Stardust and badges

> Uplink's own points: where they come from, sending them to friends, and the badges beside names.

Stardust is Uplink's own points. You get some when you join and more for finding bugs, bringing friends or running a relay, send it to friends to say thanks, and spend it in the [shop](https://uplinkmessenger.com/docs/shop/) on how you look, or on more [VPN](https://uplinkmessenger.com/docs/vpn/) data. It isn't money and can't be bought. It is kept as a token on [Monad's test network](https://uplinkmessenger.com/docs/stardust/#chain), in your account's own [wallet](https://uplinkmessenger.com/docs/wallet/), and Uplink pays every fee. Your count is the gold star beside **Share feedback**: at the top of a computer's window, and at the top of the page on a phone.

*Picture of the app: Your Stardust, pressed: what it is, how much you have, and your badges.*

## Where it comes from

| **Joining** | 1,000 when you first pick a username, once per account, told as a gift from Uplink. It shows at once, **locked** with the days left, and becomes yours to spend once your account and your verified phone number are both 30 days old. |
| --- | --- |
| **Bug bounties and gifts** | The Uplink team gives Stardust for bugs found through [Share feedback](https://uplinkmessenger.com/docs/feedback/) (include your username) and for helping out, each with a reason: "40 stardust · Bug bounty". One that arrives while the app is closed waits for you as a card. |
| **Friends** | Stardust a friend sends you. |
| **Bringing friends** | 50 when a friend enters your invite code, 200 when they've written to people on 15 different days, and 500 when they verify a phone number never used on Uplink before. The first two stay locked until that number is verified. Up to 10 friends in 30 days, and 50 a year. |
| **Running a relay** | A relay of yours kept up and linked with Uplink's ([below](https://uplinkmessenger.com/docs/stardust/#relays)). |

The star twinkles now and then, and as your count goes up. It stays still where your device asks for less motion.

## Send some to a friend

1. **Open a chat with a friend**

   In a chat with a friend by username, press **+** beside the message box and choose **Send stardust**.
2. **Say how much**

   Up to 100 at a time, with a note if you like ("Thanks for the help"), up to 80 characters. You're asked once more before it goes.
3. **It shows as a card**

   A card in the chat tells them. Your wallet signs that one send, for that amount, and it is drawn as sent once it is on Monad, in about a second; until then it says **Not confirmed yet**. Someone on an older version sees "I sent you 20 stardust."

At most 300 a day, in at most 10 sends. A friend who has no wallet linked yet gets theirs kept for them, locked, until they do. Stardust goes only between people counted by the same relay network: Uplink's relays are one, and a relay of your own counts apart.

## What it's spent on

- [The shop](https://uplinkmessenger.com/docs/shop/): nameplates, name effects, picture borders, profile effects and frames, from 500 to 5,000, with levels.
- [VPN data](https://uplinkmessenger.com/docs/vpn/#more) beyond the free 5 GB a month: 200 a GB, in packs of 1, 5 or 20 GB, up to 100 GB a month.

Before anything is spent, the app shows you what it costs, and your wallet signs that one purchase: that amount, for that item, once. The relay sends it to Monad and pays the fee, and it's yours in about a second.

## Badges

Badges are given by the Uplink team, never bought.

| **Uplink team** | Makes Uplink. |
| --- | --- |
| **Founder** | Here from the very start. |
| **Bug hunter** | Found and reported bugs. |
| **Alpha tester** | Tried it before anyone else. |
| **Helper** | Helps others find their way. |
| **Supporter** | Supports Uplink. |

Choose which one shows beside your name from your Stardust sheet (otherwise your highest is shown). All of yours show on your profile card, each with a tip saying what it's for. The tick for a verified number is something else: see [Your profile](https://uplinkmessenger.com/docs/profile/).

## Stardust for running a relay

**Settings › Routes › Relay server › Run a relay, earn Stardust** says how. Run the relay on a server of yours ([Run your own relay](https://uplinkmessenger.com/docs/self-hosting/)), add the lines it shows to its settings, restart it, and claim it there, signed with your account's key. The page lists the relays earning now.

- A relay that is up at least 90% of the day earns 20 a day, plus 1 for every 10 MB it carries, at most 200 a day. All relays share a fixed pool each day, so more relays make smaller shares, not more Stardust.
- A day counts only if the relay carried messages for at least three established people. Relays on the same machine or network block count once, and a person's relays count together: up to five, each worth half the one before.
- To claim, your username and verified phone number must be a month old, and the relay must answer a fresh challenge signed with its own key.
- What a relay earns waits 30 days before it reaches your wallet, and is taken back if the relay was found faking.

## Kept on Monad

Since 0.13.52, Stardust is a token on Monad's test network, and the token is the only record of it: your Stardust is what your wallet holds. Your account's own [Uplink wallet](https://uplinkmessenger.com/docs/wallet/) is linked to it by itself, on any device with your recovery words, so there's nothing to set up.

| **Yours** | In your wallet, to spend or send. |
| --- | --- |
| **Coming** | Earned and on its way to your wallet, usually within a minute. |
| **Locked** | The gift for joining or for bringing friends, until its time is up; or anything kept for you until a wallet is linked. |
| **Held** | What a relay of yours earned, for its 30 days. |

- **Uplink pays the fees.** You never need MON to earn, spend or send Stardust.
- **Only you can spend it.** Each purchase or send is one your wallet signs, for one amount and one purpose. Nothing ever asks your wallet for general permission to move your Stardust.
- **Anyone can check it.** Your wallet's Stardust and every spend and send are public on Monad's block explorer, under your wallet's address. Press Stardust on your wallet's page to see them.
- **Nothing to withdraw or deposit.** It's in your wallet already. A relay that doesn't hold Stardust on Monad yet still counts it in the app, with withdraw and deposit on the wallet's page.

| **Stardust token (SDUST)** | `0xaeeA20c8B730bE209a62D8D82375662ac8A1D7ab` |
| --- | --- |
| **Stardust bridge** | `0x792F43eF83F90c3577ee06D5C96921568E7e948D` |

> **Test network.** Stardust is on Monad's test network for now. It is worth nothing, can't be bought or sold anywhere, and Uplink sells none. The contracts haven't had an outside audit yet, and nothing moves to Monad's main network before one. How it works, in depth: [Uplink: Under the Hood](https://uplinkmessenger.com/docs/under_the_hood/), Part Six.

> **Not in every build.** The App Store's build for iPhone has no Stardust, shop or badges, under Apple's rules on in-app currency. Other iPhone builds show your Stardust but leave out buying in the shop, VPN data and sending it. A relay of your own counts Stardust apart from Uplink's: the sheet says whose count it shows.

---

This page on the web: https://uplinkmessenger.com/docs/stardust/
