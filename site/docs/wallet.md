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
- **Its page** has your address and its QR code, what it holds, including your Stardust, and **Send MON to your address** (from an exchange or another wallet, on the network called Monad). Open it from the wallet drawer's settings, or from **Settings › VPN**'s **Signed by**.
- **Another wallet.** **Connect another wallet** on its page uses a wallet app in its place until you choose **Use your Uplink wallet instead**.

The Uplink wallet also signs your [VPN](https://uplinkmessenger.com/docs/vpn/) connections, by itself, without asking: signing spends nothing.

## A wallet app, over WalletConnect

Connect MetaMask, Coinbase Wallet, Phantom, Trust Wallet, Binance Wallet, Kraken Wallet, OKX Wallet, Rainbow, Ledger Live or another wallet over WalletConnect: scan the code with it, open it from the button, or copy the link. An account at an exchange can't be connected, but it can send to your wallet. Your wallet app holds your keys and coins; Uplink never has them, and the app shows and asks for each transfer.

A connected wallet sends **MON** and **USDC on Monad**, on Monad alone: Uplink asks your wallet app for its account on Monad and nothing else, and a wallet app with no account on Monad can't be used.

USDC is always named "USDC on Monad". USDC sent on any other network never shows up as USDC on Monad, so the **How to receive** page says what to choose when sending from an exchange: the network called Monad. An exchange that doesn't offer Monad can't send to you.

## Stardust in your wallet

Your [Stardust](https://uplinkmessenger.com/docs/stardust/) is a token held by your Uplink wallet on Monad's test network: since 0.13.52 the token is the only record of it. The Uplink wallet links itself to your account, on any device with your recovery words, so there's nothing to press.

- **Earned Stardust arrives by itself.** The relay mints it to your linked wallet and pays the fee. Until a wallet is linked, it is kept for you and shown as locked.
- **Spending and sending are signed.** Buying in the [shop](https://uplinkmessenger.com/docs/shop/), VPN data and sending to a friend each ask your wallet to sign that one amount for that one purpose. The relay sends it to Monad and pays the fee: you never need MON for Stardust.
- **On the wallet's page**, Stardust shows what your wallet holds; press it to see every mint, spend and send on Monad's block explorer.
- **Another wallet linked.** If a wallet app is linked to your account instead, Stardust can't be spent from this one; the page says so, with one press to link the Uplink wallet back.
- **Not on an iPhone**: buying, VPN data and sending Stardust are left out there, under the App Store's rules on in-app currency.

A relay that doesn't keep Stardust on Monad yet (one of your own, say) still counts it in the app, and the wallet's page then has **Withdraw Stardust from Uplink** and **Deposit Stardust into Uplink** to move it out as tokens and back.

> **Test network only.** The Stardust token and its bridge are on Monad's test network. They haven't had an outside audit, and there's no Stardust on Monad's main network yet.

---

This page on the web: https://uplinkmessenger.com/docs/wallet/
