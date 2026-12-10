# Wallet

> Send and request coins in a chat, the Uplink wallet built from your account, and moving Stardust to it and back.

The **Wallet** plugin lets you send MON and USDC on Monad to a friend from your chat with them, ask them for some, and share your address. It works with two kinds of wallet: the **Uplink wallet**, made from your account with nothing to install, and a wallet app you already have, connected over WalletConnect. Either way, nothing moves until you approve it.

> **Coins sent can't be taken back.** A transfer is final once it's sent. Uplink can't undo one, and neither can your friend's app. Check who and how much on the approval before you press it.

## Add it

The Wallet is off until you add it: **Settings › Plugins**, find **Wallet** in Discover, and press **Add**. It is Uplink's own plugin. It reaches two outside services once used: Monad's public servers to read balances and transfers (through your relay, so they see the relay's address and not yours), and WalletConnect when you connect a wallet app.

## In a chat with a friend

Everything happens in a chat with a friend by username.

- **+** beside the message box has **Send coins** and **Share my wallet address**. Your friend shares their address with you first, or you ask for it: a card asks, and their answer comes back as a card with their address.
- A wallet button beside Stickers opens the **wallet drawer**: your balances; what the two of you have sent each other; your friend's unpaid requests with **Pay**; and **Send**, **Request** and **My address**.
- **A payment** shows as a card in the chat, marked sent only once the chain shows the transfer: until then it says it's pending, and it says so if a transfer failed or can't be found.
- **A request** is a card with an amount and the asker's address. Press it to pay with everything filled in; it says **Paid** once it is.

## The Uplink wallet

From 0.13.43, your account comes with a wallet of its own. It is made from your recovery words, so there's nothing to install and it's the same wallet on every device signed in to your account. It's on Monad, for **MON**, which pays each transfer's fee, and **Stardust**.

- **Test network for now.** It is on Monad's test network: its MON is worth nothing, and you can get some free from Monad's faucet. Stardust tokens are on the test network too.
- **Its key.** Made from your recovery words on your device and never sent anywhere; never kept in a browser, which has no Uplink wallet. Anyone with your recovery words has this wallet too. In another wallet app, your recovery words open it as their second account.
- **Every transfer is approved.** A sheet shows who it goes to, how much, and the fee, before anything is sent.
- **Its page** has your address and its QR code, what it holds, **Send MON to your address** (from an exchange or another wallet, on the network called Monad), and Stardust's withdraw and deposit. Open it from the wallet drawer's settings, or from **Settings › VPN**'s **Signed by**.
- **Another wallet.** **Connect another wallet** on its page uses a wallet app in its place until you choose **Use your Uplink wallet instead**.

The Uplink wallet also signs your [VPN](https://uplinkmessenger.com/docs/vpn/) connections, by itself, without asking: signing spends nothing.

## A wallet app, over WalletConnect

Connect MetaMask, Coinbase Wallet, Phantom, Trust Wallet, Binance Wallet, Kraken Wallet, OKX Wallet, Rainbow, Ledger Live or another wallet over WalletConnect: scan the code with it, open it from the button, or copy the link. An account at an exchange can't be connected, but it can send to your wallet. Your wallet app holds your keys and coins; Uplink never has them, and the app shows and asks for each transfer.

A connected wallet sends **MON** and **USDC on Monad**, on Monad alone: Uplink asks your wallet app for its account on Monad and nothing else, and a wallet app with no account on Monad can't be used.

USDC is always named "USDC on Monad". USDC sent on any other network never shows up as USDC on Monad, so the **How to receive** page says what to choose when sending from an exchange: the network called Monad. An exchange that doesn't offer Monad can't send to you.

## Moving Stardust to your wallet and back

Your [Stardust](https://uplinkmessenger.com/docs/stardust/) can leave the app as tokens in your Uplink wallet, and come back. Both are on the Uplink wallet's page. Not on an iPhone, under the App Store's rules on in-app currency.

1. **Link your Uplink wallet**

   Press **Link your Uplink wallet** once; the wallet signs the relay's own words. Stardust is only ever withdrawn to the wallet linked to your account, starting a week after it was linked. Linking another wallet starts the week again.
2. **Withdraw**

   Choose **Withdraw Stardust** and how much. The relay takes it from your free Stardust at once and gives the app a signed voucher. The app checks the voucher is from the bridge it knows, for this wallet and amount, and still in time, then you approve the claim, which costs a little MON. It reaches your wallet in a few seconds. Not claimed within 24 hours, it comes back to the app.
3. **Deposit**

   Choose **Deposit Stardust** and how much. The tokens are burned on Monad, and your Stardust in the app goes up by as many once Monad has made it final, in a minute or so.

| **What can be withdrawn** | Only free Stardust. Gifts, the 1,000 for joining, bounties and invite rewards stay in the app, and what a relay earned waits 30 days. See [Kept in the app, or yours to withdraw](https://uplinkmessenger.com/docs/stardust/#kinds). |
| --- | --- |
| **How much** | At least 1,000 at a time; at most 10,000 a day and 50,000 in 30 days for each person. |
| **Who** | An account at least 30 days old, with a phone number verified on it at least 30 days ago. |
| **After starting over** | Nothing can be withdrawn for 72 hours after an account [moves to new keys](https://uplinkmessenger.com/docs/start-over/). |

If something isn't met, the page says which, and when it will be.

> **Test network only.** The Stardust token and its bridge are on Monad's test network. They haven't been audited, and there's no Stardust on Monad's main network yet.

---

This page on the web: https://uplinkmessenger.com/docs/wallet/
