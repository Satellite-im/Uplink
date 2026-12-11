# 21. Why a chain, and the wallet in every account

Most of Uplink is built so that no server has to be trusted with anything that matters. A relay carries sealed packets it cannot open. Keys live on devices. But some facts are not secrets, and the problem with them is the opposite one: everybody needs to agree on them, and nobody should be able to change them quietly. Who holds `@matt`? How much Stardust does this person have? Has this member paid for this circle? Until December 2026 the relay alone answered all three. This chapter explains what changed, why Monad was chosen, and the two pieces every later chapter relies on: the way the app reads the chain, and the wallet that is built into every Uplink account.

## The shape of it

```
   ┌────────────── a device ──────────────┐
   │ the app                               │
   │  identity key (P-256)  ─ signs names  │
   │  built-in wallet (secp256k1)          │
   │    ─ signs Stardust spends, receipts, │
   │      its own transactions             │
   └───────┬───────────────────────┬───────┘
           │ signed asks           │ chain reads (JSON-RPC)
           ▼                       ▼
   ┌──────────── relay ────────────────────┐        ┌──────── Monad ────────┐
   │ the rules (who may claim, how much)   │        │ UplinkNames           │
   │ payer key ─ submits and pays gas ─────┼───────▶│ Stardust token + bridge│
   │ signer key ─ signs mint vouchers      │        │ CirclePass            │
   │ guardian key ─ can only pause         │        └───────────▲───────────┘
   │ chain pass ─ forwards reads ──────────┼────────────────────┘
   │ watcher ─ compares events with its own│
   └───────────────────────────────────────┘
```

Three kinds of party take part:

| Party | What it does on the chain |
|---|---|
| **The app** | Signs exactly what the person agreed to, and reads the chain to check what the relay says |
| **The relay** | Applies Uplink's rules, then submits the signed result and pays its gas from a key of its own; watches every event the contracts emit |
| **The contracts** | Hold the records, and refuse any change that lacks the right signature |

> **Key idea.** The relay still decides *whether* something may happen, as it always has. The chain decides *that it did*, and makes sure the relay could not have done it alone: almost every change needs a signature from the person's own key, which the relay never holds.

## What goes on the chain, and what never does

| On the chain | Never on the chain |
|---|---|
| A username's hash and the identity key that holds it | The username's letters |
| Stardust balances, mints, spends and sends between wallets | Who a wallet belongs to in Uplink (the link is kept by the relay) |
| A paid circle's terms, under a random tag | Which circle a tag is, or what is said in it |
| That a member hash has paid, and until when | The member's Uplink id (only a hash of it with the tag) |
| | Messages, files, calls, contacts, phone numbers, IP addresses |

Messages are not on the chain in any form, sealed or not. The chain holds a few small public records; everything that is private stays where Parts Two and Three put it.

## Why a chain at all

Each of the three uses has the same weakness when the relay alone keeps the record.

- **Usernames.** A relay that lied, or was broken into, could hand out its own key for `@matt`, and nobody would notice unless they compared safety numbers. On the chain, a name's record changes only with a signature from the holder's own identity key, and anyone can read it.
- **Stardust.** As app points kept on one server, Stardust was whatever that server said it was. As a token, a balance is held in a wallet whose key is on the person's own devices, and every mint and spend is public.
- **Paid circles.** Payment goes from a member's wallet to the circle owner's wallet in one transaction, with no Uplink account in the middle holding anyone's money.

> **Why it's built this way.** The relay could have signed records of its own and published them. But a record signed by the relay is only as good as the relay's key. A record that the contract refuses to change without the person's signature is good even if the relay's keys are stolen.

## Why Monad

Monad is a blockchain that runs the Ethereum Virtual Machine, so ordinary Solidity contracts and ordinary Ethereum signatures work on it unchanged. The comparison made before the first contract was written looked at three chains[^1]:

| | Monad | Solana | Base |
|---|---|---|---|
| Moving a token | about $0.0001 | about $0.0003, plus a priority fee | about $0.001 to $0.02 |
| A new holder | nothing extra | about $0.09 of rent per token account | nothing extra |
| 10,000 people paid once | about $2 | about $900 in rent | about $20 to $300 |
| Finality | about 1 second | about 13 seconds | about 10 seconds on the sequencer |
| Contract language | Solidity (EVM) | Rust programs, a second signing scheme | Solidity (EVM) |

The deciding points:

- **Cost per person.** Many people holding small amounts is exactly the case where Solana's per-account rent dominates. Monad was about 400 times cheaper per person.
- **Speed.** A block lands in well under a second, and the app treats a transaction three blocks deep as final, which is about a second.
- **The least new work.** The relay could already recover Ethereum-style signatures, and the wallet plugin already spoke to Monad.
- **P-256 built in.** Monad checks P-256 signatures natively (the P256VERIFY precompile, EIP-7951 / RIP-7212), at about 7,000 gas a check. Uplink identities already sign with P-256, so the username contract can check a person's own identity key with no new key and no wallet.
- **A hedge.** The contracts are plain ERC-20 and EIP-712. They deploy unchanged on Base should Monad falter.

> **Careful.** Monad charges for the **gas limit** a transaction sets, not the gas it ends up using. Every transaction the app or the relay makes therefore sets its limit close to what it needs: exactly 21,000 for sending MON to an address with no code, and a tenth above the estimate for a contract call.

### Fees are paid for people

For most actions the person never needs MON, Monad's coin, to pay gas:

| Action | Who pays the gas |
|---|---|
| A username put on the chain, released or moved | The relay's payer key |
| Stardust minted for something earned | The relay's payer key |
| Stardust spent in the shop or on VPN data, or sent to a friend | The relay's payer key |
| Buying into a paid circle, or putting Stardust aside for posts | The member's own wallet |
| Sending MON or tokens from the built-in wallet | The person's own wallet |

The relay pays from one key, kept apart from every other key it holds. On the testnet that MON comes from a faucet and costs nothing.

## Reading the chain without trusting the answer

The app needs to read the chain often: a name's holder, a balance, whether a payment went through, whether a member's time has run out. How it does so decides who learns what.

### Through the relay

A public chain server sees the network address of whoever asks, beside what they asked about. Asking it straight from a phone ties a person's IP address to their wallet or to the username they looked up. So by default every chain read goes through the relay in use, which passes it on with nothing of the device's.

```
 app ── one JSON-RPC request ──▶ relay's chain pass ──▶ a public Monad server
     ◀──────── the answer ───────                    ◀──
```

The pass is deliberately narrow[^2]:

- It forwards only to a fixed list of public chain servers, over HTTPS.
- It forwards only the methods the app uses: reading a block, a balance, a contract's code, a transaction, a receipt, a call trace, a read-only contract call; and, for the built-in wallet, a nonce, fee and gas estimate, and a transaction already signed on the device.
- It refuses anything that would sign on someone's behalf, and it does not offer log searches.
- A request is at most 64 KB and an answer at most 512 KB, with at most 120 requests a minute and 32 at once.

### What an answer is worth

The app runs no node of its own and checks no proofs. It believes the answer it is given. That has a consequence the design says plainly: a relay that forged a username's record could forge the chain's answer about it too, since both come through the same relay.

So the place where it matters most has a second path. When a username lookup finds that the relay and the chain disagree, the app reads the chain again **straight from Monad's own public server**, from the device itself, and takes that answer[^3]. The person also has a "Check on Monad" control that does the same. That direct read reveals the device's address and the name's hash to Monad's server, which is why it is used only then.

> **Tip.** Anything the app shows as confirmed on the chain also offers its page on the block explorer (Monadscan). A reader who doubts the app, or the relay it read through, can look again from any browser.

## The built-in wallet

Every Uplink account has a wallet built in. Nobody has to install a wallet app, write down a second phrase, or approve a prompt from another program to use Stardust, paid circles or the VPN.

### Where its key comes from

An Uplink account is made from twelve recovery words (BIP-39). The words make a 64-byte seed (PBKDF2-HMAC-SHA512, 2,048 rounds), and from the seed, BIP-32 derives keys on Ethereum's curve, secp256k1.

```
  12 recovery words
        │  BIP-39 (PBKDF2-HMAC-SHA512, 2,048 rounds)
        ▼
     64-byte seed
        │  BIP-32
        ├── m/44'/60'/0'/0/0 ─▶ the account's own key  (its address is the account's id)
        └── m/44'/60'/0'/0/1 ─▶ the built-in wallet
```

The wallet is the account key's sibling, one index along. That has three effects:

- **The same wallet on every device** signed in to the account, and in any ordinary wallet app the words are typed into, where it appears as the second account.
- **No cross-use.** A signature by the account key can never stand for the wallet's, or the other way round.
- **Nothing extra to back up.** The recovery words already cover it.

The key is written nowhere. It is derived from the words the device already keeps when the wallet loads, held in memory while the app runs, and zeroed when the person signs out. A browser keeps no recovery words, so the web app has no built-in wallet.

> **Architecture.** There are two separate keys in an account, on two curves, for two jobs. The **identity key** (P-256) is who you are on Uplink's network: it seals and signs messages, and it signs your username's record on the chain. The **wallet key** (secp256k1) holds Stardust and signs transactions. Neither can do the other's job.

### What it signs

The wallet signs four kinds of thing, and nothing else:

| What | Form | When |
|---|---|---|
| A line of words | EIP-191 "personal sign" | Linking the wallet to the account for Stardust (once, automatically), and the VPN's first connection |
| A Stardust spend or send | An EIP-712 digest, signed as it is | Buying in the shop or VPN data, sending to a friend; only after the app has checked the request itself |
| A paid circle's post receipt | An EIP-712 digest the app hashed itself | Each post in a circle that bills by the post |
| A transaction | EIP-1559 (type 2), signed on the device | Sending MON or Stardust, and paid-circle payments; only after an approval sheet |

Every signature is deterministic (RFC 6979), uses the low form of *s*, and carries a recovery byte of 27 or 28, the same shape a wallet app returns.

> **Careful.** The wallet never signs a digest handed to it from outside. Every typed message it signs is one the app rebuilt and checked first: from this device's own wallet, for the contract and chain the app already knows, for exactly the amount the person was shown, and not past its deadline. A relay that asked for something else gets a refusal and nothing is signed.

### Sending from it

A transfer from the built-in wallet is worked out on the device: the next nonce, the base fee and tip, the gas, and whether the wallet holds enough MON for the amount and the highest fee it could cost. The maximum fee is set at twice the base fee plus the tip. An approval sheet then says to whom, how much, and the fee. Only once the person approves it is the transaction signed and handed to the relay's chain pass to send.

### Monad only

The built-in wallet holds MON and Stardust on Monad and nothing else. Today that is Monad's testnet (chain 10143).

There is also a separate **Wallet plugin** that connects a wallet the person already has, such as MetaMask, Rainbow or Trust Wallet, over WalletConnect, and sends MON or USDC on Monad's main network (chain 143) to a friend from a chat. Uplink holds no keys for it: each transfer is approved in the person's own wallet app. A payment card in the chat says coins were sent only once the chain shows that exact transfer three blocks deep[^4]. The plugin once also sent on Ethereum, Base and Solana; those were taken out on 10 December 2026 so that the app speaks of one network only.

> **Not yet.** The Wallet plugin is unreleased, and has been tested only against stand-ins written from the WalletConnect specification, not against WalletConnect's real relay and a real wallet.

## Where things stand

### Testnet only

Every contract in this part is on Monad's testnet. The MON there comes from a faucet and the tokens are worth nothing. The planned route to the main network is an external audit of the contracts, a legal review, and then mainnet with low caps, withdrawals first, on Android and computers first[^5]. The contracts' owner on the testnet is a single deploying key; on mainnet it is meant to be a multisig (a Safe) or a hardware wallet.

### Tested, reviewed, verified

- The contracts are written in Solidity 0.8.24 on OpenZeppelin 5.1 and tested with Foundry.
- The app, the relay and the contracts' own tests are held to **shared test vectors**: the same inputs must produce the same hashes and the same signatures in all three, so a disagreement between them fails a test rather than a transaction.
- Each contract was reviewed adversarially in-house before it was deployed, and redeployed where the review found something. None has had an outside audit.
- The contracts are verified on Sourcify, the open contract-verification service, so anyone can check that the code at an address is the code in the public repository. The deployment record notes an exact match for the username contract, both paid-circle contracts and the first Stardust token and bridge[^6].

### The iPhone

The iPhone app keeps Stardust as app points. Spending and sending Stardust, moving it in or out as a token, and paying for circles are all left out there, because of the App Store's rules on in-app currency and crypto. The App Store build goes further and leaves out Stardust, the shop and the wallet entirely. Someone who paid for a circle on another device still reads it on an iPhone.

## In short

- Messages never touch the chain. Monad keeps three kinds of public record: usernames, Stardust, and paid circles' access.
- The relay keeps deciding what is allowed and pays the gas, but the contracts refuse changes without the person's own signature.
- Monad was chosen for cost per holder, sub-second finality, EVM compatibility and native P-256 checks.
- The app reads the chain through the relay to hide its address, and goes straight to Monad when a username's record disagrees.
- Every account has a built-in wallet derived from its recovery words at m/44'/60'/0'/0/1, which signs only what the app has checked.
- It is all testnet, unaudited, and kept off the iPhone for now.

[^1]: Prices as of 7–8 December 2026, from the Stardust token design note: MON about $0.0104, SOL about $60, ETH about $1,450. Solana's figure is a token account's rent after the first steps of SIMD-0437.
[^2]: The pass lives in the relay, which is public at github.com/UplinkMessenger. A relay operator can turn it off or replace the list of servers it forwards to.
[^3]: This is Matt's choice of 10 December 2026: where the relay and the chain disagree about a username, the chain wins.
[^4]: Where a payment was made through a smart account (MetaMask sends this way on Monad), the coins move inside a call rather than in the transaction itself, so the app asks the chain's call tracer to find them.
[^5]: The rollout is in the design note on Stardust as a token, which proposes a mainnet daily cap of 100,000 Stardust to start.
[^6]: The contracts' licence changed to MIT on 10 December 2026, after they were deployed. Building them from today's source gives a partial match on Sourcify (the same code, with a different metadata hash at the end); Sourcify keeps the exact sources they were deployed from.
