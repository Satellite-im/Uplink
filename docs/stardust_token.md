# Stardust as a token

The design for letting Stardust, Uplink's points, leave the app as a token on a chain and come back, without making
the ways Stardust is earned worth farming. Written 8 December 2026. **On Monad's testnet only**: the contracts are
compiled and tested (Foundry, 35 tests) but not audited, and deployed on the testnet (chain 10143) on 8 December 2026:
the token `0xe91003a0DB71E25B705B2f97fDD03739B4C30ee6`, the bridge `0x76210Ae6b7b7527da46ec1211ef656bB95590203`, both
verified on Sourcify ([the record](../contracts/stardust/deployments/monad-testnet.json)). Every part of the relay's
side is off until a setting turns it on, and no relay has it on.

Code:

| Where | What |
| --- | --- |
| `contracts/stardust/` (this repo) | `src/Stardust.sol` the token, `src/StardustBridge.sol` the bridge, with Foundry tests; [its README](../contracts/stardust/README.md) says how to run them, the roles and the order of deployment |
| `lib/stardust/stardust_chain.dart` | Where the token lives (Monad's testnet, then its main network), the two addresses once deployed, whole Stardust to the token's units and back |
| `lib/stardust/stardust_voucher.dart` | A voucher as the relay sends it; its EIP-712 hashing; who signed it; the call data for `claim` and `sendToApp` |
| `test/stardust_voucher_test.dart` | The hashing held to EIP-712's own example, and the voucher to the vector the relay is held to |
| [uplink-relay](https://github.com/Satellite-im/uplink-relay) `lib/stardust_buckets.dart` | Bound, held and free Stardust, and debt |
| uplink-relay `lib/stardust_bridge.dart` | Linking a wallet, withdrawals and their vouchers, deposit codes, reading `SentToApp` and `isUsed` |
| uplink-relay `lib/eip712.dart` | The relay's EIP-712 hashing and signing, held to the same vectors as the app's |
| uplink-relay `lib/invite_rewards.dart` | Who invited whom, the milestones, the caps and taking back |
| uplink-relay `lib/rewards.dart` | The signed `/reward` challenge, the daily pool for relays, and the per-network and per-keeper weights |

## In short

- **Network: Monad.** It is the cheapest place to hold and move a token today: about $0.0001 for a transfer and nothing
  extra for a new holder. Solana is cheap to send on, but each new holder costs about $0.09 in rent. Monad is already in
  the Wallet plugin, and the relay can already check Ethereum-style signatures. The contracts are plain ERC-20, so they
  move to Base unchanged if Monad stumbles.
- **Two layers.** Earning and spending stay in the app's own ledger on the relay, as now: free, instant, private, and
  reversible when someone cheats. The chain only comes in at the edges. **Withdraw** turns app Stardust into tokens:
  the relay signs a voucher and the wallet claims it. **Deposit** turns tokens back into app Stardust: the wallet burns
  them and the relay credits the account.
- **Earn** by running a relay, from a fixed daily pool split by how well each relay did, or by inviting people who stay
  and use Uplink. **Spend** on cosmetics, VPN data, and gifts to friends.
- **Gaming is closed mostly by deciding which Stardust can leave an account.** Every account's Stardust sits in three
  buckets:
  - *bound*: gifts, welcome Stardust, invite rewards. It spends anywhere in the app but never becomes a token.
  - *held*: earned, and waiting 30 days before it is final. It can be taken back if the earning was fake.
  - *free*: the only Stardust that can be withdrawn.

  Farming fresh accounts or fake invites only ever produces bound Stardust, which is worth nothing outside the app.

## 1. What Stardust is today

- An integer balance per install on the main relay (`relay/lib/handles.dart`). Nothing is on a chain.
- **Earned** from:
  - a welcome gift of 1,000 per new install or account;
  - bounties (feedback);
  - admin gifts;
  - relay rewards: 20 a day for a relay that is up at least 90% of the time, plus 1 for every 10 MB it carries, at most
    200 a day and 5 relays per keeper.
- **Spent** on cosmetics: plates, frames and decorations, 500 to 5,000 each with levels. The VPN, when it comes to the
  app, sells data for Stardust too, at 200 per GB.
- **Sent** between friends: at most 100 at a time, 300 a day, and 10 sends a day.

What would become real money the day Stardust can be withdrawn, and so has to be closed first:

1. **Welcome farming.** A new identity costs nothing and brings 1,000, which can be sent on to one main account.
2. **Relay reward farming.** The reward check reads a static `/reward` file, which any web server can serve, and one
   machine can pose as several relays.
3. **Invites pay nothing today**, so there is nothing to game yet. Paying for them naively ("Stardust per person who
   signs up") would be the biggest hole of all.

## 2. Which network

Prices are as of 7–8 December 2026: SOL ≈ $60, ETH ≈ $1,450, MON ≈ $0.0104 (it has traded up to about $0.02).

| | Monad | Solana | Base |
|---|---|---|---|
| Token transfer | ~65k gas × 100 gwei minimum = **0.0065 MON ≈ $0.00007–0.00013**. Monad charges for the gas limit, not the gas used, so the limit has to be set tightly. | 5,000 lamports a signature = **0.000005 SOL ≈ $0.0003**, plus any priority fee | ~65k gas at the 0.005 gwei minimum, plus the Ethereum data fee, which dominates: **≈ $0.001–0.02** |
| A new holder | **Nothing extra.** The first write to a new storage slot costs more gas, still well under a tenth of a cent. | **A token account's rent: 0.00148844 SOL ≈ $0.09** (after SIMD-0437's first two steps, Sept 2026). The later steps toward about 0.0002 SOL have no date. ZK-compressed accounts cost about 0.000004 SOL but need an indexer and a prover. | Nothing extra |
| Minting by voucher (one claim) | **189k gas on Monad's testnet** at most (a new holder, the day's first claim; 88–159k on Ethereum's schedule) ≈ 0.019 MON ≈ **$0.0002**; a deposit (`sendToApp`) 49k ≈ $0.00005. Monad bills the whole limit, so a wallet should set it close to these | ~$0.09 for each new holder, plus the fee | ≈ $0.002–0.03 |
| 10,000 people withdrawing once | **≈ $2** | **≈ $900** in rent (gone unless each account is closed later) | ≈ $20–300 |
| Already in Uplink | Wallet plugin (chain 143); secp256k1 and Keccak in the relay | Wallet plugin (send only) | Wallet plugin |
| Finality | ~1 s (the app treats 3 blocks as final) | ~13 s to finalized | ~10 s on the sequencer, longer to L1 |
| Risk | Young chain (mainnet since Nov 2025). MON is volatile and its liquidity is thin. | Rent cost for every holder. A different stack (Rust programs, a second signing scheme) to write and audit. | Fees rise and fall with Ethereum's |

**Monad**, its testnet (chain 10143) first, then its main network (chain 143):

- It is the cheapest per person by about 400×. The holder rent is what makes Solana expensive for a token that many
  people hold in small amounts.
- It is the least new work. The wallet already speaks EVM, and the relay already recovers secp256k1 signatures with
  Keccak (`relay/lib/secp256k1.dart`, `keccak.dart`).
- Solidity and ERC-20 are the best-audited token stack there is.
- **The hedge:** the same two contracts deploy unchanged to Base. If Monad falters, the bridge can be deployed there and
  withdrawals switched. Balances in the app never depend on a chain.

## 3. Architecture

```
            ┌──────────────────────── the app ────────────────────────┐
            │ shop · VPN · send to a friend · withdraw · deposit      │
            └───────────────┬───────────────────────────┬─────────────┘
                            │ signed by the hub key      │ WalletConnect
                            ▼                            ▼
   ┌──────────────── main relay ───────────────────┐   ┌────── Monad ──────┐
   │ ledger: total per account                     │   │ Stardust (ERC-20)  │
   │ buckets: bound · held(until) · free           │   │  sendToApp(code,n) │
   │ earn:  relay pool · invite milestones          │   │   → burns, event   │
   │ spend: shop · VPN · sends                     │   │ StardustBridge     │
   │ exits: withdraw → EIP-712 voucher ────────────┼──▶│  claim(voucher,sig)│
   │        deposit  ← SentToApp event (3 blocks) ◀┼───│   → mints to `to`  │
   └───────────────────────────────────────────────┘   └────────────────────┘
```

### 3.1 The three buckets

Each account has one total, as now. The ledger also notes how much of that total is **bound** and how much is
**held**, with a date for each held amount. **Free** is whatever is left:

`free = total − bound − held − debt` (never below 0)

| Comes in as | Bucket |
|---|---|
| Welcome gift, bounties, admin gifts, invite rewards (at launch) | bound |
| Relay rewards | held for 30 days, then free |
| Deposits from the chain | free |
| Stardust a friend sent | arrives in the same split it left: bound stays bound, free stays free |

Spending in the app takes **bound first, then free, then held**. That way the most restricted Stardust gets used
first, and held Stardust stays put in case it has to be taken back.

| Way out | What it may use |
|---|---|
| Shop, VPN | everything |
| Sending to a friend | bound and free (not held) |
| Withdrawing | **free only** |

**Taking back.** If an earning turns out to be fake, its held amount is removed. Any part of it already spent in the
app becomes *debt*: it blocks withdrawals and sends until new earnings pay it off.

**Switching it on.** Every balance that exists then starts as bound. It keeps all its uses in the app. An admin step
can free amounts that the grant log shows were really earned, such as past relay rewards.

### 3.2 Withdraw (app → token)

1. **Link a wallet.** The wallet personal-signs `Uplink Stardust: link <address> to <id> at <time>`. One wallet per
   account. Changing it starts a 7-day wait before the next withdrawal.
2. **Ask.** The app sends a signed request: `POST /stardust/withdraw {n, to, id}`. The relay checks every rule in
   section 4.4, takes `n` from free Stardust **at once**, and answers with an EIP-712 voucher:
   `Voucher(address to, uint256 amount, bytes32 id, uint64 deadline)`, signed by the bridge's signer, with a deadline
   24 hours out. `amount` is in the token's units, `n × 10¹⁸`.
3. **Claim.** Anyone may submit `claim(voucher, sig)`: the person's wallet, or the relay itself so the person needs no
   MON. The bridge checks the signer, the deadline, that the id is unused, and its own limits, then mints `amount` to
   `to`.
4. **If it is never claimed,** the relay gives the Stardust back only after the deadline has passed **and**
   `isUsed(id)` reads false at a block the chain has finalized (or after its own `cancel(id)` went through). Nothing
   can be both claimed and given back.

The voucher's `id` is a fresh random number. The chain therefore never sees an Uplink id, and two withdrawals by the
same person can't be tied together through it.

The voucher as the relay sends it to the app (`lib/stardust/stardust_voucher.dart` reads it):

```json
{"to": "0x…", "amount": "1000000000000000000000", "id": "0x…64 hex…", "deadline": 1767225600,
 "sig": "0x…130 hex…", "chain": 10143, "bridge": "0x…"}
```

`amount` is a decimal string, since JSON's numbers can't carry a uint256. Before asking a wallet to send anything, the
app checks that the voucher is for a chain and bridge it knows and recovers its signer from the EIP-712 digest. High-s
signatures are refused, as the bridge refuses them.

**The shared vector.** The app, the relay and the bridge's tests all hold their hashing to one voucher: chain 10143,
bridge `0x5FbDB2315678afecb367f032d93F642f64180aa3`, 1000 Stardust to `0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf`, id
`0x0101…01` (32 bytes), deadline 1767225600.

| | |
|---|---|
| Voucher type hash | `0x2b7d9577dd226d078a27d8c23d36f7b39d2092822f676dd48fb259326af35332` |
| Domain separator | `0x9ec160005453366dba69942a0f3bb4ddf0f86ab1ab0055fe7335915a119695e0` |
| Digest | `0x927a67dc752abaf9e3490739683a5b2abf00d638e5e4211bbcb9e69416035926` |

### 3.3 Deposit (token → app)

1. The app asks the relay for a one-time **deposit code** (32 bytes, valid 7 days), linked to the account only on the
   relay.
2. The wallet calls `Stardust.sendToApp(code, amount)`. It burns whole tokens from the caller and emits
   `SentToApp(from, code, amount)`. No approval is involved, so there is no allowance to phish.
3. The relay reads `SentToApp` logs from the token's address only, waits 3 blocks, and credits free Stardust once per
   (transaction, log index).
4. Unknown or expired codes are kept on a list for support. The tokens are burned either way, so nothing can be
   credited twice.

### 3.4 The contracts (`contracts/stardust/`)

**`Stardust.sol`**
- ERC-20 with Permit (EIP-2612), 18 decimals. The name and symbol are set when it is deployed.
- Capped at 1,000,000,000 outstanding. Only the bridge may mint (`MINTER_ROLE`); a multisig is the admin that grants it.
- `sendToApp(bytes32 code, uint256 amount)` takes whole tokens only, burns them from the caller, and emits
  `SentToApp(address indexed from, bytes32 indexed code, uint256 amount)`.

**`StardustBridge.sol`**
- EIP-712 domain `("Stardust Bridge", "1", chainId, bridge)`; `VOUCHER_TYPEHASH` is
  `keccak256("Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)")`.
- `claim(voucher, signature)`: refused when paused, past the deadline, for a used id, for no recipient or nothing to
  mint, above `maxPerClaim`, or past the UTC day's `dailyMintCap`; the signature (OpenZeppelin's ECDSA, low s only)
  must be the signer's. Then the id is marked used, the day's total counted, the tokens minted, and `Claimed` emitted.
- Limits: `maxPerClaim`, and `dailyMintCap` under a ceiling fixed at deploy (`hardDailyCap`).
- `used`, `isUsed(id)`, and `digest(voucher)` and `domainSeparator()` for clients to check their own encoding.
- `cancel(id)` lets the signer (or the owner) close a voucher without minting it; it is refused for one already
  claimed.
- Roles:

  | Role | Holder | Can |
  |---|---|---|
  | **owner** | a multisig, handed over in two steps | change the signer, the guardian and the limits within the ceiling, unpause, cancel; never give ownership up |
  | **guardian** | a hot key held by the watcher | pause, and nothing else |
  | **signer** | the relay's voucher key | sign vouchers, cancel one |

**What a stolen signer key can do:** mint at most one day's cap before the watcher sees a claim the relay never issued
and pauses the bridge. A **watcher** compares every `Claimed` event with the relay's own list of vouchers it issued.

**The signer key.** On testnet the relay may hold it, in a file outside any repository named by
`GHOST_STARDUST_SIGNER_KEY_FILE`.
For mainnet it should live in a KMS/HSM or a small separate signing service. The relay's arithmetic is Dart BigInt,
which is fine for checking signatures but is not constant-time for signing on a shared host.

## 4. Earning

### 4.1 Running a relay

| | Today | Proposed |
|---|---|---|
| Proof the relay is theirs | a static `/reward` JSON file | `GET /reward?c=<nonce>`, answered with the relay's **federation key** signing `ghost-reward v2`, the nonce, its name and the keeper's id. The name must be the key's hash. A static file can't answer a fresh nonce. Old relays still count until `GHOST_REWARDS_SIGNED=1`. |
| Amount | each relay up to 200 a day, with no cap overall | **a fixed daily pool** (`GHOST_STARDUST_RELAY_POOL`, suggested 20,000). Each relay's weight is today's formula. The pool is shared in proportion to weight, and no relay gets more than its own weight. Twice as many fake relays means smaller shares, not more Stardust. |
| One keeper, many relays | 5 relays, each paid in full | the same 5, weighted ×1, ×½, ×¼, ×⅛, ×1/16 in order of weight |
| One machine, many relays | each counted | relays on the same IPv4 /24 (or IPv6 /48) count once: only the best one |
| When it is final | at once | **held for 30 days**, and taken back if the relay is found faking |
| The project's own relays | could claim | excluded (an `official` list) |

Later:
- **Pay for distinct people served instead of bytes.** Bytes can be made by a keeper's own clients.
- **A bond.** About 10,000 Stardust locked to earn, and lost for cheating. This makes each extra fake relay cost
  something.
- **Probes from more than one place**, so a relay can't answer only the main relay's address.

### 4.2 Inviting people

Rewards are paid on **milestones**, never on sign-up.

**Who invited whom** is decided by the relay, not claimed by the app. The inviter is whoever first left an invite
(`invites.dart`) for the phone number the new person verified, *before* that number was first verified.

**Who counts as a new person:**
- the number is verified, and its hash has never been seen on any account before;
- the person's account is new;
- the inviter is not the same "someone" (`whoOf`).

| Milestone | When | Inviter gets | Invitee gets |
|---|---|---|---|
| **A** | 7 different active days within their first 30 | 250 | 250 (bound) |
| **B** | at day 30: still active, and has talked with **3 or more established people other than the inviter** (each with a verified phone, an account at least 30 days old, and active this week) | 250 | — |

**Limits:**
- An inviter must be 30 days old with a verified phone.
- At most 10 rewarded invites in 30 days, and 50 a year.
- Rewards can be taken back for 90 days if the person invited turns out to be fake.

**At launch every invite reward is bound.** It spends in the app (cosmetics, VPN) but can never be withdrawn. This one
rule takes the cash out of invite farming. It also keeps the iOS app clear of Apple's rule against crypto paid for
getting other people to download an app (section 8). Making invite rewards withdrawable can come later, once there is
data on how much fraud gets through.

**What the relay keeps:** the counterpart check needs to know that the person talked with three established people,
not who they were. It keeps only a count of salted hashes per invitee, for at most 30 days, and then deletes it.

### 4.3 Everything else

- **Welcome gift:** 1,000, bound.
- **Bounties and admin gifts:** bound. Freeing them takes a deliberate admin step.

### 4.4 Withdrawal rules

| Rule | Proposed default | Setting |
|---|---|---|
| Least per withdrawal | 1,000 | `GHOST_STARDUST_MIN_WITHDRAW` |
| Most per person per day / per 30 days, counted by `whoOf` (a verified phone or linked account), not by key | 10,000 / 50,000 | `GHOST_STARDUST_DAY_LIMIT`, `GHOST_STARDUST_MONTH_LIMIT` |
| Account age, verified phone | 30 days, required | `GHOST_STARDUST_MIN_AGE_DAYS` |
| Wallet linked for | 7 days | `GHOST_STARDUST_WALLET_WAIT_DAYS` |
| After the account moves to new keys | 72 h with no withdrawals | `GHOST_STARDUST_MOVE_FREEZE_HOURS` |
| Voucher lifetime | 24 h | `GHOST_STARDUST_VOUCHER_HOURS` |
| On chain, per claim / per day (owner-set) / hardest daily ceiling (fixed at deploy) | 50,000 / 500,000 / 5,000,000 | bridge |
| Sanctions | refuse addresses on the OFAC crypto-address list | (list file) |

## 5. Spending

- **Cosmetics:** as now, from any bucket. It costs the project nothing, so bound Stardust is fine here.
- **VPN data:** 200 Stardust a GB, from any bucket. Stardust-bought data is capped at **100 GB per wallet per 30 days**
  (`GHOST_VPN_STARDUST_GB_MONTH`), because each GB costs real bandwidth. If the token's market price falls, the cap
  limits what cheap tokens can buy. The price per GB is a setting (`GHOST_VPN_STARDUST_PER_GB`). The VPN's hook into
  the buckets (`buckets.spent`) lands with the VPN's relay code.
- **Gifts to friends:** limits unchanged. Held Stardust can't be sent. Bound Stardust arrives bound, so welcome farms
  produce nothing withdrawable.

## 6. Edge cases and what closes each

| Abuse | What stops it |
|---|---|
| Many fresh installs farming the welcome gift | Bound. It never leaves the app, and sends keep it bound. |
| Invite rings (A invites B, B invites C, …) | A real phone number each, 7 active days, 3 *established* counterparts other than the inviter, caps, a 90-day take-back, and bound rewards |
| Virtual or recycled phone numbers | A number hash pays once, ever. Optional: refuse VoIP numbers via Twilio Lookup when checking an invite. |
| Emulator and device farms | Milestones need weeks of real activity. Play Integrity / App Attest can be a signal (later). |
| Static `/reward` files posing as relays | A signed challenge with the relay's own key |
| One machine posing as many relays | /24 and /48 counting, per-keeper weights, the pool, and later a bond |
| A keeper sending their own traffic through their relay | A pool cap on bytes, holding plus take-back. Later: count distinct established people, not bytes. |
| Selling cheap tokens for VPN data | Cap per wallet per 30 days; the price is a setting |
| Withdrawing, then saying it never arrived (double spend) | Debited when the voucher is issued; given back only after the deadline **and** `isUsed` reads false at a finalized block |
| Reusing a voucher, or using it on another chain | `used[id]` in the contract; the EIP-712 domain carries the chain id and the bridge address |
| Changing the signature's bytes (malleability) | OpenZeppelin ECDSA refuses high-s signatures; the voucher id, not the signature, is what is marked used |
| Someone submitting the claim before the owner does | Harmless: the voucher names `to`, and only `to` receives |
| Faked or reorganised deposit events | Logs from the token's own address only, 3 blocks deep, read the same from two RPCs, credited once per (tx, log index) |
| A stolen signer key | Daily cap under a fixed ceiling; the watcher pauses on any voucher the relay never issued; the multisig changes the signer |
| A stolen account | 72 h freeze after a key move, 7 days after a wallet change, every device told of each withdrawal |
| An admin giving themselves Stardust | Admin gifts are bound; freeing them is a separate, logged step |
| Debt dodging (spend held Stardust, then get caught) | The unspent part is taken back; the spent part becomes debt that blocks withdrawals and sends |
| Price swings | Prices in the app are in Stardust. The project sells no tokens and runs no liquidity pool. |
| Gas griefing (many tiny claims) | Least withdrawal of 1,000, limits per person, and `maxPerClaim` |

**Daily check:** the sum of every app balance plus the token's supply on chain must equal everything ever granted,
minus everything spent and burned. Any difference is an alarm.

## 7. Privacy

- The chain never sees an Uplink id. Vouchers carry a random id, and deposits carry a one-time code.
- The tie between a wallet and an account is kept only on the relay.
- Invite checks keep salted hash counts for at most 30 days. No social graph is stored.
- A withdrawal address is public on the chain, and anyone who sees it can watch what it does next. The app should say
  so when someone links a wallet.

## 8. App Store, Google Play, and law

These are to be read by counsel before anything goes to mainnet.

**Apple**
- **Guideline 3.1.1** lists cryptocurrencies among the ways an app may not use to unlock content or features. The
  answer here: in the iOS app, Stardust stays app points. No deposit button on iOS; deposited Stardust can't be spent
  in the iOS app (still open: either mark it apart, or drop deposits on iOS).
- **Guideline 3.1.5(b)** (cryptocurrencies): apps may not offer currency for tasks such as getting other people to
  download apps. This is why invite rewards are bound and the iOS app shows no withdraw button at first.

**Google Play:** check the blockchain-based content and tokenized digital asset policies. Fill in the Financial
features declaration if it applies.

**Securities and money transmission**
- A token earned for work and tradeable may draw scrutiny, in the US under Howey and in the EU under MiCA's rules for
  offering tokens to the public.
- Mitigations: the project sells no tokens, runs no liquidity pool, and makes no promises about value or returns. It
  is a utility for paying inside Uplink.
- Uplink never holds anyone's tokens: wallets keep their own keys.

**Tax:** rewards may be income to the person who receives them. A short note in the app's terms.

**Sanctions:** screen withdrawal addresses.

## 9. Rollout

| Phase | What | Chain |
|---|---|---|
| **0** | Buckets, invite milestones (bound), signed relay checks, the relay pool. This already closes today's holes. | none |
| **1** | Deploy to Monad testnet (10143): done 8 December 2026, and the relay's own code checked against it (`tool/stardust_check.dart` in the relay: a claim, the same voucher refused, a deposit credited once, a cancel, a lapse, the alarm). Next: withdraw and deposit with testnet tokens, internal testers only, and run the watcher. | testnet |
| **2** | External audit of the two contracts. Legal review. Mainnet with low caps (100,000 a day). Withdraw only, Android and desktop only, relay keepers first. | Monad 143 |
| **3** | Deposits, sponsored claims (the relay pays the MON), higher caps. Consider making invite rewards withdrawable. | Monad 143 |

## 10. Open questions

1. **Symbol.** DUST is used by DUST Protocol on Solana. Some options: `SDUST`, `STARD`, `UPDUST`. The contracts take
   name and symbol at deploy, so nothing is baked in.
2. **Supply cap.** 1,000,000,000 outstanding is proposed. Is there any reason to fix total issuance instead of letting
   the pool run?
3. **The daily relay pool.** 20,000 to start? It replaces "200 per relay with no overall cap".
4. **Invite amounts** (250 / 250 / 250) and whether they should ever become withdrawable.
5. **Who holds the signer key** (KMS, HSM, or a separate signing box) and who signs as the multisig owner.
6. **iOS:** drop deposits there, or keep deposited Stardust apart?
7. **Existing balances:** all bound when this is switched on, with past relay rewards freed by hand?

## Sources (checked 7–8 December 2026)

- **Monad:** docs.monad.xyz, *Gas pricing* (charged by gas limit; base fee minimum) and *Opcode pricing* (storage and
  account access costs); *Network information* (chain ids 143 and 10143).
- **MON price:** DefiLlama and Coinbase listings, 7–8 Dec 2026.
- **Solana:** solana.com, *Fees* and *Reduced rent* (SIMD-0437); Solana Compass on SIMD-0437's steps; Solana docs,
  *Token extensions* (Token-2022); Light Protocol docs on ZK compression.
- **Base:** docs.base.org, *Network fees*.
- **Apple:** App Store Review Guidelines 3.1.1 and 3.1.5(b).
- **EIP-712:** eips.ethereum.org/EIPS/eip-712, whose "Mail" example `test/stardust_voucher_test.dart` reproduces.
- **Uplink's own code:** `relay/lib/handles.dart`, `rewards.dart`, `invites.dart`, `secp256k1.dart`, `souls_send.dart`;
  `lib/wallet/chains.dart`.
