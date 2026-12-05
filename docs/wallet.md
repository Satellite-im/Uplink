# Wallet: coins sent to a friend from a chat

Matt, 2026-11-28: "Is it possible to make a plugin to enable a crypto wallet in app through wallet connect or metamask
or something with the ability to send crypto between friends within the app?", then: "Support Monad and Ethereum
sends, go ahead with this and call the plugin whatever wallet provider we use or just Wallet".

The **Wallet** plugin connects a wallet the person already has (MetaMask, Rainbow, Trust Wallet and any other that
speaks WalletConnect) and sends ETH or USDC on Ethereum, or MON or USDC on Monad, to a friend from the chat with them. **Uplink holds
no keys and no coins**: a transfer is asked of the person's wallet, which shows it and signs it once they approve it
there. Not released; **it has not yet been run against WalletConnect's real relay or a real wallet** (see
[What has and hasn't been tried](#what-has-and-hasnt-been-tried)).

| Part | Where | What |
| --- | --- | --- |
| The plugin | `lib/plugins/wallet.dart` | Its place in the Marketplace: off until added, what it adds, what it reaches |
| Chains, coins, addresses | `lib/wallet/chains.dart` | Ethereum (1), Monad (143), Base (8453) and Solana (the app's 101); amounts as whole numbers; EIP-55 checksums |
| Solana | `lib/wallet/solana.dart` | base58 addresses, token accounts (ATA), SOL and USDC transfers made here for the wallet to sign |
| The wallet | `lib/wallet/wallet.dart` | One connection a device, kept in the device's vault; connecting, sending, what waits for an answer |
| WalletConnect | `lib/wallet/wc/` | `wc_relay.dart` the line to the relay, `wc_client.dart` pairing, the session and requests, `wc_crypto.dart` the sealing and the relay's token, `curve25519.dart` X25519 and Ed25519 |
| The cards as words | `lib/wallet/pay_card.dart` | An ask, an address, a payment: each a message anyone can read |
| Whether a card is true | `lib/wallet/payments.dart`, `lib/wallet/rpc.dart` | A payment looked up on its chain; friends' addresses and one's own |
| The pages and the cards | `lib/ui/wallet/` | `wallet_screen.dart` connecting, `wallet_send.dart` sending, `wallet_cards.dart` the cards and the +'s choices |
| In a conversation | `lib/ui/thread.dart` (`_walletFriend`, `_walletCard`) | The + of a chat with a friend, and the cards drawn in both lists |
| The project id | `tool/telegram-defines.mjs` | `WALLETCONNECT_PROJECT_ID` given to a release as it is built |

## What it does

- **Marketplace › Wallet**, off until added. Its card has **Your wallet**, which opens the wallet's page.
- **Connecting.** The page makes a pairing and shows it three ways: a QR code (a wallet on another device scans it,
  which is how a computer is connected), **Copy the link** (any wallet takes one pasted into its WalletConnect field),
  and on a phone **Open MetaMask**, **Open Trust Wallet** and **Open Rainbow**, each that wallet's own https link. The
  wallet asks the person, and its approval turns the page into the connected one: the wallet's name and the address
  it shared on each chain.
- **In a chat with a friend by username**, a **wallet** sits in the message bar beside Stickers, and the composer's
  **+** gains **Send coins**, **Request coins** and **Share my wallet address**.
- **The wallet's panel** (Matt, 2026-11-28: "I'd like to have a physical wallet icon in the chatbar that shows stats
  like balances send request etc"; `lib/ui/wallet/wallet_panel.dart`): what the connected wallet holds of each asset,
  network by network, read from the chains as it opens (and again from its refresh button); **With Maya**, what has
  gone each way in this chat by asset, counted once a transfer from the payment cards the chain confirmed, with how
  many are still on their way; Maya's requests still to pay, each a press from paying; and **Send**, **Request**,
  **Share my address** and the wallet's settings.
- **Requests** (`WalletRequest`, `lib/ui/wallet/wallet_request.dart`): ask a friend for an amount of one asset. The
  card carries the asker's own address on that network, from their connected wallet, so the friend pays with a press:
  the send page opens with that asset, amount and address and nothing else to choose. The payment names the request
  (`r`), and the request's card then says it was paid. A request is a message: nothing is asked of any wallet by it.
- **A friend's address comes from the friend.** Send coins with no address held for them offers **Ask Maya for it**,
  a message in the chat. Their app draws it as a card they answer with a press, which sends an address card. An
  address is never typed and never looked up.
- **Sending.** A chain the friend's address is good on and this wallet has an account on, an amount, a note. Send asks
  once more with the amount, the name and the whole address; then the wallet is asked and the page waits ("Approve it
  in MetaMask"). On a phone the wallet is brought to the front by its own link. Approved, a payment card goes into
  the chat and the page closes.
- **A payment card says coins were sent only once the chain shows it.** Until then it says where it stands. A press
  offers the transfer's page on Etherscan or Monadscan.

## USDC, and keeping the two apart

Matt, 2026-11-28: "Make sure we support USDC on Ethereum and Monad USDC with clear distinctions about how to deposit
each so we dont get confused".

Four things can be sent (`WalletAsset`, `lib/wallet/chains.dart`): **ETH** and **USDC on Ethereum**, **MON** and **USDC
on Monad**. Both USDCs are Circle's own (developers.circle.com, USDC contract addresses), and were read from the chains
on 2026-11-28: 6 places each, symbol `USDC`, the standard `Transfer` event.

| | Contract | Places |
| --- | --- | --- |
| USDC on Ethereum | `0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48` | 6 |
| USDC on Monad | `0x754704Bc059F8C67012fEd69BC8A327a5aafb603` | 6 |

**Why they get confused.** One address receives everything on both networks, so "my address" looks like enough. It
isn't: USDC sent on Ethereum is USDC on Ethereum, and never shows up as USDC on Monad, or the other way round. A wallet
looking at the wrong network shows nothing, and moving USDC across takes a bridge. So:

- **USDC is never named without its network**, anywhere: `WalletAsset.label` is "USDC on Monad", and the send page's
  choices, its question before sending, the cards ("Maya sent you 25 USDC on Monad"), the toasts and the notes all use
  it. ETH and MON are named with theirs too ("0.05 ETH on Ethereum"), so every amount reads the same way.
- **The send page groups by network.** Under **On Ethereum**: ETH, and USDC on Ethereum ("Not the same as USDC on
  Monad"); under **On Monad**: MON, and USDC on Monad. The amount's heading names what is chosen ("How much USDC on
  Monad"), and the last question says it again: "It goes to 0x… on Monad, as USDC on Monad, not USDC on Ethereum".
- **The wallet's page has How to receive**, a row a network: what it receives, and what an exchange calls that network
  when withdrawing ("Ethereum or ERC-20, not Base, Arbitrum or any other"; "Monad"). Under them: one address on both,
  each network keeps its own coins, tell the sender which you want.
- **An address card says what it receives**: "Receives ETH and USDC on Ethereum · MON and USDC on Monad".
- **The fee.** USDC is a token: its transfer's fee is paid in the network's own coin, and the send page says so ("pays
  the network's fee in MON, so it needs a little MON too").

**Sending USDC** is a call to that network's USDC contract, `transfer(friend, amount)`, carrying no coin; the wallet
works out its gas (on Monad too, where the limit is what is charged: a contract call's use varies). An address that is
the contract itself is refused.

**A USDC card as words** names its contract, which must be exactly the app's for that chain, and its first line must
say the same token on the same network:

    I sent you 25 USDC on Monad.
    Wallet payment: {"c":143,"t":"0x754704Bc059F8C67012fEd69BC8A327a5aafb603","to":"0x…","tx":"0x…","v":"25000000"}

**A USDC card is confirmed** by the receipt holding that contract's own `Transfer` event to the card's address for
exactly its amount, deep enough (the same depths as below). It is read from the event, not from who made the call, so
a transfer made through a contract wallet (a Safe, a smart account) confirms too, which a plain coin's can't.

## Why a plugin of the app's own

A pack from the Marketplace is data: no network, no screens, no code (docs/marketplace.md). A wallet needs all three,
so this is compiled in, as Spotify and Notion are, and added like any other.

## Why WalletConnect, and why written here

The person keeps their wallet; the app keeps none. WalletConnect is the one protocol nearly every wallet speaks, it
returns the transfer's hash (a payment link does not), and it works the same on a phone (a link) and a computer (a
code).

Its official Flutter kit would bring a tree of packages and native plugins into every build. The app adds none for
it: `lib/wallet/wc/` is about 1,200 lines on what was already here (pointycastle's ChaCha20-Poly1305, HKDF and Keccak;
the app's own WebSocket, `lib/net/hub_link.dart`), with X25519 and Ed25519 written on Dart's big integers and held to
the RFCs' test vectors. They are not constant-time, which matters less here than usual: they are used once a pairing
and once a connection, with keys that guard no money.

### The protocol, as built

From specs.walletconnect.com (2.0: Relay server RPC, Crypto envelopes, Relay client auth, Pairing URI, Sign RPC
methods) and WalletConnect's own clients, read 2026-11-28.

- **The relay**: `wss://relay.walletconnect.org/?auth=<token>&projectId=<id>&ua=<kind>` and one of `packageName`
  (Android), `bundleId` (iPhone) or `origin` (a computer), each with the app's id. The token is a JWT (EdDSA) signed
  by a key this install makes once: `iss` its `did:key`, `sub` 32 random bytes a connection, `aud` the relay,
  dated a minute back, good for a day.
- **Asked of the relay**: `irn_subscribe`, `irn_batchSubscribe`, `irn_unsubscribe`, `irn_publish` (`topic`,
  `message`, `ttl`, `tag`, `prompt`) and `irn_batchFetchMessages`. It asks `irn_subscription`, answered `true` with
  its own number digit for digit (the relay's numbers can be longer than a 64-bit integer).
- **An envelope**: base64 of `0 | nonce(12) | sealed`, ChaCha20-Poly1305 under the topic's key, no extra data. Kind 1
  (`1 | sender's key(32) | nonce | sealed`) is read, never written. A topic is the SHA-256 of its key.
- **Pairing**: `wc:<topic>@2?expiryTimestamp=…&relay-protocol=irn&symKey=…`. The proposal (`wc_sessionPropose`, tag
  1100, five minutes) has nothing required and, optional, `eip155` with chains `eip155:1` and `eip155:143`, the one
  method `eth_sendTransaction`, and the events `chainChanged` and `accountsChanged`. The wallet's answer carries its
  public key; the session's key is HKDF-SHA256 (no salt, no info) of the X25519 secret. `wc_sessionSettle` on the
  session's topic is answered `true` (tag 1103).
- **A request**: `wc_sessionRequest` (tag 1108, five minutes, `prompt`), `{request: {method, params, expiryTimestamp},
  chainId}`. The answer has the same number: a result, or an error (4001 and 5000 to 5003 are the person saying no).
- **From the wallet**: `wc_sessionDelete`, `wc_sessionUpdate`, `wc_sessionExtend`, `wc_sessionPing` and
  `wc_sessionEvent` are each answered. A session lasts a week; once less than half is left the app asks to extend it.

WalletConnect's newest clients publish the proposal and the approval through relay methods of their own
(`wc_proposeSession`, `wc_approveSession`). This uses the long-standing way, a subscription and a publish, which the
relay keeps for the many sites on older clients. A wallet on the newest client is expected to work with it, since the
relay turns its approval into the same two messages; that is one of the things not yet tried.

### The project id

The relay takes no connection without a **project id**: 32 hex digits, made once and free at
[dashboard.reown.com](https://dashboard.reown.com). It is public where it is used, but it is Matt's project, so it is
kept out of the repository as the Telegram and KLIPY keys are:

    ~/.config/ghostmessaging/walletconnect.env
    WALLETCONNECT_PROJECT_ID=0123456789abcdef0123456789abcdef

`tool/telegram-defines.mjs` hands it to a release as `--dart-define=WALLETCONNECT_PROJECT_ID=…`. For a run from
source: `flutter run --dart-define=WALLETCONNECT_PROJECT_ID=…`. A build without one says "Wallet connections aren't
set up in this build of Uplink" and dials nothing.

If the project is given an allowlist in the dashboard, it must name `com.infamousvague.ghostmessaging` (Android's
package and the iPhone's bundle) and `com.infamousvague.ghostmessaging.mac`, or be left empty. Windows and Linux are
built elsewhere (GitHub Actions) and need the define added to their builds.

## The cards

A message between friends is words, kept and copied to one's other devices as words, so each card is words: a first
line anyone can read, in a build without the plugin or from before it, and a last line for the app.

    What's your wallet address? I'd like to send you some coins.
    Wallet ask: 1

    My wallet address is 0x5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAed.
    Wallet address: {"a":"0x5aAe…","c":[1,143]}

    I sent you 0.05 ETH on Ethereum.
    for the pizza
    Wallet payment: {"c":1,"to":"0x5aAe…","tx":"0x…","v":"50000000000000000"}

    I'm asking for 25 USDC on Monad.
    concert tickets
    Wallet request: {"c":143,"id":"a1b2c3d4e5f60718","t":"0x7547…","to":"0xMine…","v":"25000000"}

A payment that answers a request also carries `"r"` with the request's `id`.

A card is the whole of a message or no card. The line a person reads must say what the line for the app says (the
same coins on the same chain, the same address), or the message is words. They are drawn only in a chat with one
friend by username, on a device that writes to them itself (`_soulsFriend`), and drawn whether or not the plugin is
added: without it, as what the friend says, with nothing asked of any chain.

**An address names its chains.** `c` is the chains the wallet shared that address on. A contract wallet's address can
be someone's on one chain and nobody's on another, so coins are offered only on a chain the owner named.

**Whose address.** A friend's is the newest address card they sent in the sealed chat with them, kept by their
Uplink id (`WalletBook`, `wallet_book`) as the card is drawn. Nothing checks that the friend controls it: it is their
word, in a conversation only they can write in.

## When a payment card is true

Anyone can write "I sent you 0.05 ETH". `Payments` asks the chain (`eth_getTransactionByHash`,
`eth_getTransactionReceipt`, `eth_blockNumber`), every few seconds while a card is on screen and its transfer is new:

| State | The chain says | The card says |
| --- | --- | --- |
| confirmed | That hash carried those coins straight to that address, went through, and is deep enough | "Maya sent you 0.05 ETH" |
| pending | Not in a block yet, or not deep enough | "On its way" |
| failed | In a block, and it did not go through | "Not sent. No coins moved." |
| unmatched | A transfer of that hash that does not show those coins going to that address, in itself or in its calls | "Not confirmed … look at it on Etherscan" |
| missing | Nothing of that hash, after ten minutes of asking | "Not confirmed … no such transfer" |
| unknown | The chain could not be reached | "Checking" |

Deep enough is two blocks on Ethereum (about half a minute) and three on Monad (about a second, past its finality).
What is confirmed is kept (`wallet_paid`), so a card is looked up once a device.

**Smart accounts.** A coin sent from a contract wallet (a Safe, a smart account) moves inside a call, not in the
transfer itself. MetaMask sends this way on Monad: a relayer's transfer to its Delegation Manager, carrying 0 MON,
whose calls reach the account, which pays (Matt's first real sends, 2026-11-29, all read "Not confirmed" for this).
So where the transfer doesn't carry the coins itself, the chain's call tracer is asked (`debug_traceTransaction` with
`callTracer`), and the card is confirmed where a call that went through, under none that failed, carried exactly
those coins to that address. Monad's own servers offer the tracer; of Ethereum's, dRPC does.

**What this cannot tell.** Where no server of the chain offers a tracer, a smart account's card reads as unmatched,
and some such wallets answer with a hash that is not a transfer's at all, which reads as missing. Either way the
coins may have moved. The card says only that it is not confirmed and offers the explorer; it never says a payment
is false.

**Who is believed.** The chains are read through public servers (`WalletChain.rpc`: publicnode, dRPC and Tenderly for
Ethereum; Monad's own), the next where one fails. Their answers are taken as they come: the app runs no node and
checks no proofs.

## The chains

| | Ethereum | Monad |
| --- | --- | --- |
| Chain | 1 (`eip155:1`) | 143 (`eip155:143`); its test network is 10143 and is not offered |
| Coin | ETH, 18 places | MON, 18 places |
| Explorer | etherscan.io | monadscan.com |
| Gas | The wallet works it out | The limit is what is charged, so a transfer to an address with no code asks for exactly 21,000; to a contract the wallet works it out |

Amounts are whole numbers of the smallest unit (`BigInt`) everywhere, never a double. What is typed takes one "." or
"," before the decimals and nothing else, and what is about to be sent is shown back exactly before it goes.

## What is kept, and who is told what

- **The device's vault** (`secretKeep('wallet')`: Android's vault, the Keychain): the key this install signs in to the
  relay with, the session (its topic and key, the wallet's name, the accounts it shared), and transfers asked for and
  not yet answered. Never in the preferences, never synced: each device connects a wallet of its own.
- **The preferences**: `wallet_book` (friends' addresses), `wallet_mine` (addresses this account shared),
  `wallet_paid` (payments found true). The plugin's switch syncs across the account's devices as every plugin's does.
- **WalletConnect's relay** (Reown) sees this device's internet address, the project id, and topics with sealed
  messages it cannot read. It is dialled only while the wallet's page or the send page is open, or an answer is
  waited for.
- **The chains' public servers** see this device's internet address and what is asked: a transfer's hash, or the
  person's own address for what it holds.
- **A friend** who is sent an address holds it for good, and anyone with an address can see what it holds and every
  transfer it has made. Sharing asks first, with the address in full.

**A request the wallet has not answered** is kept, so an approval given after the page stopped waiting, or while the
app was closed, still writes its card when the answer is heard (within the five minutes a request is good for).

## Where it works

- **Android, iPhone**: a wallet is another app, opened by an https link (the app opens nothing else:
  `Arriving.openLink`). Coming back to Uplink is by hand.
- **Mac, Windows, Linux**: the code is scanned with the wallet on a phone, and each transfer is approved there.
- **A browser** (`satellite.im/app`): not yet. Its page's policy allows no connection to the relay or the chains
  (`tool/deploy-site.mjs`, `APP_CSP`), and widening it is a decision of its own. The plugin says it can't connect.
- **A computer paired with a phone** that shows the phone's conversations leaves this to the phone (`Sms.ownNetwork`).

## What has and hasn't been tried

Tried, in tests, against stand-ins that keep to the protocol as specified (`test/support/wallet_harness.dart`):

- `test/wallet_curve25519_test.dart`: X25519 (RFC 7748), Ed25519 (RFC 8032), ChaCha20-Poly1305 (RFC 8439), HKDF, the
  `did:key`, the relay's token.
- `test/wallet_connect_test.dart`: pairing and what it asks for, a refusal, a wallet with neither chain, the session
  kept and read back, a transfer approved, refused and answered late or while the app was closed, a line that drops
  while the person is in their wallet, the wallet ending the session.
- `test/wallet_cards_test.dart`: amounts, checksums, the three cards as words, each payment state, the address book.
- `test/wallet_ui_test.dart`: the pages, the cards, and a conversation with the plugin added and not added
  (`test/shots/wallet-*`).

Not tried: **the real relay and a real wallet.** The stand-ins were written from the same reading of the
specification as the client, so a misreading would pass both. Before a release, with a project id in place:

1. Connect MetaMask on a phone from the Mac (the code) and from Android (the link).
2. Send a small amount on Monad and on Ethereum to a second account, and see both cards confirm.
3. Say no in the wallet; let a request run out; disconnect from the wallet's side.

## Before it ships

- **The stores.** Apple allows wallet features only from an app published by an organisation, and both stores have
  rules for crypto. Connecting to an outside wallet is the lightest case, and it still needs reading against the rules
  as they stand.
- **Law.** Never holding keys or funds keeps this out of most money-transmitter rules, but that differs by country
  and wants someone qualified to say so.

## Not yet

- Tokens beyond USDC, and USDC on other networks (Base, Arbitrum and the rest): each is another asset, and another
  way to be confused, so each wants its own place on the send page and in How to receive.
- A page in the public docs (`docs-src/pages/`), the words in other languages, and an icon of its own (it wears the
  coin: a new one needs the icon packs fetched, `tool/phosphor.mjs`).
- Android opening any installed wallet through the `wc:` scheme, in place of the three named.
- The browser.

## Base and Solana

Matt, 2026-12-03: "crypto sends in chat", with "Solana (SOL + USDC), Base".

**Base** (chain 8453) is one more Ethereum-style chain: ETH on Base and Circle's USDC on Base
(`0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913`, 6 places), read from the chain. A card is confirmed five blocks deep
(about ten seconds), and transfers are checked exactly as on Ethereum.

**Solana** works differently, and `lib/wallet/solana.dart` holds the difference:

- **Its own address.** A Solana address is base58 for a 32-byte key, so a wallet that shares accounts on both kinds
  of chain has two. The address card carries both (`a` and `s`): "My wallet address is 0x…, and 5Q54… on Solana.",
  or "My Solana address is 5Q54…." alone. A card with only `a` is written exactly as before, so older builds still
  read it.
- **Asked for over WalletConnect** in a `solana` namespace (`solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp`), beside
  `eip155`, with `solana_signAndSendTransaction` and `solana_signTransaction`.
- **The transfer is made here.** SOL is a System Program transfer. USDC (mint
  `EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v`, 6 places) goes to the recipient's associated token account, which
  is created first where they have none (CreateIdempotent, paid by the sender, about 0.002 SOL, once). A
  TransferChecked then moves the coins, checked against the mint's places. The legacy message is built on a recent
  blockhash with an empty signature and handed to the wallet. A wallet that only signs gives it back, and it is
  sent from here. `test/solana_test.dart` pins the bytes to what solana-py builds.
- **Checked by what it left.** A card is matched by the change in balances the transfer recorded: SOL at the
  address, or the owner's tokens of that mint. A transfer from a program or a smart wallet still counts. It is
  confirmed once the network has finalized it, about thirteen seconds.

