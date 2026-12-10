# 27. Wallet, Stardust tokens and the VPN

Three features in Uplink touch money, or something close to it. The **Wallet** lets you send and request MON and USDC on Monad in a chat with a friend. The **Uplink wallet** is a wallet made from your own account that you don't have to install. And the **VPN** sends Uplink's connections out through a relay in another city, signed for by that wallet. Stardust, Uplink's points, runs through all three: it can buy VPN data, and it can be withdrawn from the app as a token into your wallet and deposited back.

Some of this is new and some is still on a test network, and this chapter says plainly which.

> **Note.** None of this is investment advice, and the Stardust token is not money. As of version 0.13.43, the Uplink wallet and the Stardust token live only on Monad's **test network**, where coins have no value, and the token's contracts have not been audited. There is no main-network version yet.

## The Wallet plugin

The Wallet started as a plugin, and it still is one: you add it from **Settings › Plugins**, where it is off until you add it. Once added, it appears in chats with friends you added by username. It doesn't appear in texts, in circles, or in chats from other networks.

### Connecting a wallet you already have

The Wallet doesn't hold your coins. It connects to a wallet app you already use, over **WalletConnect**, the standard way for apps to talk to crypto wallets. Your wallet app shows and signs every transfer; Uplink only asks.

The connect sheet names wallets that work: Coinbase Wallet, MetaMask, Phantom, Trust Wallet, Binance Wallet, Kraken Wallet, OKX Wallet, Rainbow and Ledger Live, among others. It also notes that an exchange account, such as the one you buy coins on, can't connect this way, though it can send coins to your wallet. WalletConnect works on Android, Mac, Windows and Linux.

### One network: Monad

Uplink runs on Monad, and so does the Wallet. It sends two coins:

| Coin | What it is |
|---|---|
| MON | Monad's own coin, which also pays each transfer's small fee |
| USDC on Monad | A coin meant to stay worth one US dollar |

The Wallet asks your wallet app for its account on Monad and nothing else; a wallet app with no account on Monad can't be used. USDC exists separately on many networks, and USDC sent on any other network never shows up as USDC on Monad. So the Wallet always says "USDC on Monad", and its **How to receive** page tells you what to choose when sending from an exchange: the network called Monad. An exchange that doesn't offer Monad can't send to you.

### In a chat

In a friend's chat, the composer's **+** has two new choices: **Send coins** and **Share my wallet address**. A wallet button beside Stickers opens a drawer over the chat with:

- Your **balances** of MON and USDC on Monad.
- What the two of you have **sent each other**.
- Any **requests** from the friend still unpaid, each with **Pay**.
- Coloured **Send**, **Request** and **My address** buttons, and the Wallet's settings.

<figure>
<m-screen title="Maya Chen" back>
  <m-bubble from="them" name="Maya Chen" time="9:12">Dinner was 42 USDC, send me your half?</m-bubble>
  <m-bubble from="them" name="Maya Chen" time="9:12">Requested 21 USDC on Monad</m-bubble>
  <m-btn kind="primary" icon="circle-dollar-sign" tap>Pay 21 USDC</m-btn>
  <m-bubble from="me" time="9:14">Sent 21 USDC on Monad · confirmed</m-bubble>
</m-screen>
<figcaption>A request card is paid with one press, and the payment says sent only once the chain shows it.</figcaption>
</figure>

What you do appears in the chat as cards:

- **An ask for an address**, which the friend can answer with one press.
- **An address**, shared so the friend can pay you.
- **A payment.** This says "sent" only once the blockchain shows the transfer, not merely when you pressed Send. It can also show pending, failed, unmatched (the chain shows something different from what was said) or missing.
- **A request**, an amount and your address. The friend pays it with one press, with everything filled in, and the card then says it was paid.

Behind the scenes, looking up balances and transfers on the chain goes through Uplink's relay, so the chain's public servers don't learn your address from your app.

## The Uplink wallet

The Wallet plugin needs a wallet app. Many people don't have one, and the VPN needs a wallet to sign with. So since version 0.13.43 every account has a wallet built in: the **Uplink wallet**.

### Made from your words

When you made your account, you got twelve recovery words (chapter 3). Those words are, in the crypto world's terms, a seed: the same kind of seed a wallet app makes. From one seed you can make many accounts, each with its own address. Your Uplink account's own identity key is the first. The Uplink wallet is the second.

That has three consequences worth knowing:

- **Nothing to install.** The wallet exists as soon as your account does.
- **The same wallet on every device** where you are signed in with your words.
- **Any wallet app can open it.** Type your recovery words into MetaMask or another wallet app, and the Uplink wallet is the second account it shows. That is also the reason to guard your words: anyone who has them has the wallet.

The key is held in memory on your device and never leaves it. It is never made in a browser: the web app has no Uplink wallet, though a connected wallet works there.

### What it holds

The Uplink wallet works on **Monad's test network** only, and holds two things there:

- **MON**, Monad's own coin, which pays the small fee every transaction on the network costs. On the test network MON is free from Monad's faucet at faucet.monad.xyz, and the wallet page points you there.
- **Stardust**, as a token (below).

It doesn't hold USDC; for that, connect a wallet app (above).

### The wallet page

<figure>
<m-screen title="Uplink wallet" back>
  <m-qr/>
  <m-section title="On Monad's test network" foot="Made from your recovery words. It never leaves this device, and anyone with your words has it.">
    <m-row icon="wallet" hue="purple" label="MON" value="0.84"/>
    <m-row icon="sparkles" hue="amber" label="Stardust" value="1,000"/>
  </m-section>
  <m-section>
    <m-row icon="arrow-up" hue="amber" label="Withdraw Stardust from Uplink" chev tap/>
    <m-row icon="arrow-down" hue="amber" label="Deposit Stardust into Uplink" chev/>
    <m-row icon="link-2" hue="slate" label="Connect another wallet" chev/>
  </m-section>
</m-screen>
<figcaption>The Uplink wallet's page: its address, what it holds on the test network, and the Stardust moves.</figcaption>
</figure>

The Uplink wallet's page shows its address and QR code, how much MON and Stardust it holds, the faucet hint, and a plain statement of how it works: the key is made from your recovery words, never leaves the device, and anyone with your words has it.

Under **Another wallet** you can **Connect another wallet** over WalletConnect. A connected wallet takes over until you switch back with **Use your Uplink wallet instead**.

### Every transfer approved by you

Nothing leaves the Uplink wallet without your say. Every send works out its fee first and then shows an approval sheet: to whom, how much, and the fee. Only when you approve does it go. Contract calls, such as claiming Stardust, are worked out the same way and worded for what they do.

## Stardust as a token

Stardust is Uplink's points, earned and spent in the app (chapter 22). Normally it lives on Uplink's relay as a number next to your account, like air miles. Since 0.13.43 you can also **withdraw** Stardust from the app as a token in your Uplink wallet, and **deposit** tokens back to spend in the app.

Both are on the Uplink wallet's page: **Withdraw Stardust from Uplink** and **Deposit Stardust into Uplink**. They are not offered on an iPhone, because the App Store's rules don't allow an in-app currency to be cashed out.

### Withdrawing

1. **Link your wallet**, once, by signing a short statement the relay gives you. This proves the wallet is yours.
2. **Ask for a voucher.** The relay takes the Stardust off your balance and signs a voucher: a promise that this wallet may claim this much, until a deadline.
3. **The app checks the voucher** before spending anything: that it is for the bridge the app knows, signed by the bridge's real signer, paying this wallet, for the whole amount, and still in time. A voucher that fails any of these is refused with the reason, before any MON is spent on a fee.
4. **Claim it** on the bridge contract, which mints the tokens into your wallet. This is a transaction, so it costs a little test MON.

<figure>
<m-screen title="Approve">
  <m-section title="Claim Stardust" foot="A small fee in test MON pays the network.">
    <m-row icon="sparkles" hue="amber" label="Amount" value="2,000 Stardust"/>
    <m-row icon="wallet" hue="purple" label="To" value="Your Uplink wallet"/>
    <m-row icon="gauge" hue="slate" label="Fee" value="0.002 MON"/>
  </m-section>
  <m-btn kind="primary" tap>Approve</m-btn>
  <m-btn kind="ghost">Cancel</m-btn>
</m-screen>
<figcaption>Every transfer from the Uplink wallet waits on an approval sheet showing to whom, how much and the fee.</figcaption>
</figure>

### Depositing

Deposit runs the other way. The app asks the relay for a one-time code, then calls the token's deposit function with it. The tokens are taken out of circulation, and the relay adds the same amount to your in-app balance.

### The rules

Because Stardust can be earned by doing things in the app, the rules for taking it out are strict, to stop anyone farming it with fake accounts:

| Rule | Default |
|---|---|
| Least you can withdraw at once | 1,000 |
| Most in a day | 10,000 |
| Most in 30 days | 50,000 |
| Your account's age | At least 30 days |
| Your phone number | Verified on the account at least 30 days ago |
| After linking a wallet | Wait 7 days (changing wallet starts the week again) |
| After starting over with new keys | 72-hour freeze |
| A voucher lasts | 24 hours |

And only **free** Stardust can be withdrawn:

- **Bound** Stardust, such as gifts, the welcome 1,000 and invite rewards, can be spent in the app but not withdrawn.
- **Held** Stardust, such as what a relay earns, becomes free thirty days after it was earned.

When a withdrawal isn't possible yet, the page says which of these is missing, in plain words, in every language the app speaks.

> **Note.** The token and its bridge are on Monad's test network, and their contracts have not been audited. There is no main-network token. Treat withdrawing as a way to try the flow, not to move value.

## The VPN

A VPN, or virtual private network, sends your internet traffic through a server elsewhere, so the sites you reach see that server's address and location instead of yours. Uplink's VPN, first released in 0.13.43, does this for **Uplink's own connections**, leaving through one of Uplink's twenty relays.

### What it covers, and what it doesn't

This is the most important thing to understand about it: **it carries only Uplink's connections**. That means the relays, link previews and files. It does not carry your browser, your other apps, or anything else on the device. Those go out as they always do.

The reason is how it is built. On Android, Mac, Windows and Linux, the tunnel runs inside Uplink's own network core. WireGuard, a modern VPN protocol, runs behind a small proxy that only Uplink talks to. There is no system VPN, so there is no system prompt asking you to allow one, and no administrator step.

While the VPN is on, Direct is switched off (a direct link would go around it), updates still download straight, and if you also have Tor on, Tor goes first.

### Settings › VPN

The VPN has its own page, **Settings › VPN**, beside Security. From top to bottom:

- **The switch and its state**: Off, Connecting…, Sign in your wallet, or On · {city}.
- **Exit relay**: the relays to leave through, each written as "Leave through {city}" with its ping. A relay with no room says **Full**; one that doesn't answer says **Not answering**.
- **This month**: a ring showing the month's data used, when it **starts again**, and any data you bought ("{n} bought, {left} left").
- **Buy more** (below).
- **Signed by**: the wallet that signs your connections. By default this is the Uplink wallet, which signs by itself with no prompt. A connected WalletConnect wallet asks you each time.
- A footnote on **what the exit relay sees**: how many bytes, never where they went.

<figure>
<m-screen title="VPN" back>
  <m-section>
    <m-row icon="globe" hue="green" label="VPN" hint="On · Stockholm" switch="on"/>
  </m-section>
  <m-section title="Exit relay">
    <m-row icon="map-pin" hue="blue" label="Leave through Stockholm" value="31 ms" tap/>
    <m-row icon="map-pin" hue="blue" label="Leave through Tokyo" value="Full"/>
  </m-section>
  <m-section title="This month" foot="Starts again on the 1st.">
    <m-row icon="chart-column" hue="teal" label="1.4 GB of 5 GB used"/>
  </m-section>
  <m-section title="Signed by">
    <m-row icon="wallet" hue="purple" label="Your wallet" hint="Signs by itself, with no prompt" chev/>
  </m-section>
</m-screen>
<figcaption>Settings › VPN: the switch, where you leave through, the month's data, and the wallet that signs.</figcaption>
</figure>

### What it costs

Every wallet gets **5 GB free each month**, at up to **20 Mbit/s**. That is plenty for messages, pictures and the occasional file; it isn't meant for streaming video.

When you need more, **Buy more** offers packs of 1, 5 and 20 GB at **200 Stardust a GB**, and asks before spending. Bought data is used after the month's free data runs out, and carries over to later months. A wallet can buy at most 100 GB in any thirty days. Buying with money isn't offered yet.

<figure>
<m-screen title="Buy more">
  <m-p>Buy 5 GB of VPN data for 1,000 Stardust? It's used after this month's free data, and carries over.</m-p>
  <m-tabs items="1 GB|5 GB|20 GB" active="5 GB"/>
  <m-btn kind="primary" icon="sparkles" tap>Buy for 1,000</m-btn>
  <m-btn kind="ghost">Not now</m-btn>
</m-screen>
<figcaption>More VPN data costs 200 Stardust a gigabyte, asked before anything is spent.</figcaption>
</figure>

### Who can use it

- **Your account must be a week old.**
- **One wallet per account.**
- **Each connection is signed by the wallet**, which is why the VPN lives beside the wallet in this chapter. A signed connection gets a **lease** of 24 hours. Within it, a dropped tunnel or a restart of the app reconnects without signing again. Turning the VPN off ends the lease.

Every minute the app checks how much has been used. The VPN turns itself off when the month's data runs out, or if the same wallet connects on another device. Each refusal, such as an account too new, a full relay or no data left, has its own message in the app.

On the server side, each relay takes up to 100 people at once and a terabyte a month. It counts bytes only and keeps no record of where traffic went.

### The globe in the title bar

On a Mac or a Windows PC, the title bar has a **globe** beside the privacy shield. Its colour shows the VPN's state, and while it is on it shows the flag of the country you appear in. Pressed, it opens a popunder with:

- The switch.
- A world map with your exit ringed, and "You appear in {city}" while on.
- Every place you can leave through, with its flag, its ping, and **Full** where it has no room.
- This month's data.
- A link to VPN settings.

Linux has the settings page but not the title bar.

### Where it isn't yet

- **iPhone**: the page says "The VPN is coming soon on this device." An iPhone needs Apple's signed tunnel extension, which isn't switched on yet.
- **The browser**: not offered.

## In short

- The **Wallet plugin** connects a wallet you already have over WalletConnect and lets you send, request and share addresses in a friend's chat, with cards that only say "sent" once the chain agrees.
- The **Uplink wallet** is made from your recovery words, is the same on every device, and holds MON and Stardust on Monad's test network. Every transfer waits for your approval.
- **Stardust can be withdrawn** as a token and deposited back, under strict rules, and only free Stardust. It is testnet only and unaudited.
- The **VPN** carries only Uplink's own connections through a relay in another city: 5 GB a month free, more for Stardust, signed by your wallet, on Android, Mac, Windows and Linux.
