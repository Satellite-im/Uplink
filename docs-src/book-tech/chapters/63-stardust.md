# 23. Stardust

Stardust is Uplink's own points. People are given some when they join, earn more for finding bugs, bringing friends or running a relay, send it to friends as thanks, and spend it on how their profile looks or on extra VPN data. It cannot be bought with money.

Since 9 December 2026 Stardust is also a token on Monad's testnet, and the chain is its only ledger: a person's balance is what their wallet holds. This chapter covers what Stardust is for, how it is earned and spent, how the token and its bridge work, who pays for what, how it moved from app points to the chain, and what is still weak.

> **Not yet.** Stardust as a token exists only on Monad's testnet. It is worth nothing, it cannot be bought or sold anywhere, and Uplink sells none. Nothing goes to Monad's main network before an outside audit.

## The shape of it

```
                 ┌─────────────────────── the app ───────────────────────┐
                 │ balance · shop · VPN data · send to a friend           │
                 │ built-in wallet: signs one exact Spend or Transfer     │
                 └──────────┬──────────────────────────────▲─────────────┘
           ask, then signed │                              │ balance, coming,
           Spend / Transfer │                              │ locked, held
                 ┌──────────▼──────────────── relay ───────┴─────────────┐
                 │ the rules: what was earned, prices, limits             │
                 │ signer key ── signs mint vouchers                      │
                 │ payer key ─── claims vouchers, submits spends (gas)    │
                 │ watcher ───── every event must be one it made          │
                 │ guardian key ─ pauses everything if not                │
                 └──────────┬────────────────────────────────────────────┘
                            ▼
          ┌─────────── Monad testnet ────────────┐
          │ Stardust token (v2)  ◀── mints ──  Stardust bridge (v2) │
          │ balances · burns · signed sends      voucher checks · mint budget │
          └──────────────────────────────────────┘
```

| Contract | Address on Monad's testnet |
|---|---|
| Stardust token (v2), symbol SDUST | `0xaeeA20c8B730bE209a62D8D82375662ac8A1D7ab` |
| Stardust bridge (v2) | `0x792F43eF83F90c3577ee06D5C96921568E7e948D` |

> **Key idea.** The relay decides what someone has earned and what things cost. The chain holds the result. Nobody's Stardust moves without either a voucher the relay's signer key signed (to mint it) or a signature from the holder's own wallet (to spend or send it).

## What it is for

Stardust has three uses inside the app:

| Use | What it buys |
|---|---|
| **The shop** | Cosmetics: name effects at 500 each; nameplates, picture decorations and profile-card frames from 2,500 to 5,000, several with levels bought one at a time (the Galaxy nameplate is 5,000, then 1,000, 2,000, 3,000 and 5,000 for its four further levels) |
| **VPN data** | Beyond the free 5 GB a month, packs of 1, 5 or 20 GB at 200 Stardust a GB. Bought data is used after the free data and carries over |
| **Thanks to a friend** | Up to 100 at a time, with a short note, at most 300 a day in at most 10 sends |

Badges are separate: they are given by the Uplink team and never bought.

## How it is earned

| Way | Amount | The catch |
|---|---|---|
| **Joining** | 1,000 | Locked until the account and its verified phone number are both 30 days old. Shown, with the days left, but not usable |
| **Bug bounties and gifts** | Set by the team, each with a reason | Given through the admin side; not something a person can trigger |
| **Referring a friend** | 50 when the friend enters your code, 200 when they have written to people on 15 different days, 500 when they verify a phone number never seen before | The first two stay locked until the friend's new number is verified. At most 10 friends in 30 days, 50 a year |
| **Running a relay** | A share of a daily pool (below) | Held 30 days before it is final, and taken back if the relay was faking |

> **Why it's built this way.** Every way to earn is shaped so that farming it is pointless. A new account costs nothing to make, so its welcome gift waits for a month-old account and phone. A referral pays out only when the friend verifies a phone number that has never been seen on any account, so a thousand fake sign-ups earn nothing and one number earns once, ever.

### Relays and uptime rewards, briefly

Anyone can run a relay and link it with Uplink's network (Part Four covers hosting one). A relay that is up at least 90 percent of the day earns 20 Stardust a day, plus 1 for every 10 MB it carries, up to 200 a day. On top of that rule sit the defences added after the review of 8 December 2026[^1]:

- **A fixed daily pool.** All relays' days close together and the pool is shared by weight, no relay getting more than its own weight. Twice as many fake relays make smaller shares, not more Stardust.
- **A signed answer.** The relay proves it is the one claiming by signing a fresh challenge with its own federation key; a static file served from any web server no longer counts.
- **Keepers are people.** Only someone whose username and phone are a month old may claim, and one person's relays count together: at most five, weighted 1, ½, ¼, ⅛ and 1/16.
- **People carried, not bytes.** A day pays only if the relay carried packets for at least three established people, each counting for one relay a day and for at most 100 MB.
- **One machine, one relay.** Relays on the same IPv4 /24 or IPv6 /48 count once, judged by the address the answer actually came from.

The project's own relays are excluded.

## The token

The Stardust token is an ERC-20 with 18 decimal places, so one Stardust is 10^18 of its smallest unit. The app counts whole Stardust only: an amount that is not a whole number of Stardust is refused, never rounded.

| Property | Rule |
|---|---|
| **Supply** | Capped at 1,000,000,000 outstanding |
| **Minting** | Only by its one minter, the bridge |
| **Spending** | A holder signs an EIP-712 *Spend*; only the spender (the relay's payer key) may submit it. The amount is burned and the event names what it bought |
| **Sending** | A holder signs an EIP-712 *Transfer*; only the spender may submit it |
| **Nonces** | One per holder, shared by spends and sends, used strictly in order. A holder can use up their next nonce themselves to void a signature they regret |
| **Permits and allowances** | No permits. Nothing in Uplink asks a holder to grant an allowance |
| **Roles** | The owner names the first minter and spender at once; any later one waits seven days, announced on the chain, even if the role was taken away in between. Removing a role is immediate |
| **Pause** | The guardian can pause minting, signed spends and signed sends; only the owner unpauses. Holders' own ordinary transfers carry on, because the pause guards the relay's keys, not the holders' |
| **Ownership** | Handed over in two steps, and can never be given up |

### What a holder signs

Both kinds of signature are EIP-712 typed data under the token's own domain: name "Stardust", version "2", the chain id, and the token's address.

```
  Spend                          Transfer
    from      the holder           from      the holder
    amount    in units             to        the friend's wallet
    what      Keccak-256 of        amount    in units
              the item's id        nonce
    nonce                          deadline
    deadline
```

The *what* of a spend is the Keccak-256 hash of a short id for the item: a shop piece, a VPN purchase, or a send kept for someone who has no wallet yet.

> **Why it's built this way.** No permits and no allowances means there is no signature a phishing page could ask for that moves someone's Stardust in general. Every signature names one amount, one purpose and one deadline, and works once.

## The bridge and its vouchers

The bridge is the only thing that can mint. It mints against **vouchers** signed by the relay's signer key.

```
  Voucher
    to         the wallet that receives
    amount     in units
    id         32 random bytes, used once
    deadline   Unix seconds
  signed under the domain ("Stardust Bridge", "2", chain id, bridge address)
```

A claim is refused if the bridge is paused, the deadline has passed, the id has been used or cancelled, the amount is zero or above the per-claim limit, or above what the mint budget holds. The signature must be the signer's, and in its low-*s* form so its bytes cannot be altered into a second valid signature. Each voucher id is open, claimed or cancelled, and anyone can ask which.

| Limit | Testnet value |
|---|---|
| Most in one claim | 50,000 Stardust |
| Daily mint cap | 500,000 Stardust |
| Hardest ceiling on that cap, fixed when deployed | 5,000,000 Stardust |

The daily cap is a **budget that refills**, not a calendar day. It refills at the cap's rate and never holds more than one day's worth. A fixed UTC day would let a stolen signer key mint two days' worth in a second either side of midnight; a refilling budget cannot.

> **Key idea.** The two EIP-712 domains carry the chain id and the contract's address. A voucher signed for this bridge on this chain is worthless on any other bridge or chain, and a spend signed for this token is worthless anywhere else.

## The flows

### Linking a wallet

An account's Stardust lives in the wallet linked to it. Normally that is the account's built-in wallet (Part Six's first chapter), which links itself with no prompt on any device that has the recovery words: it signs a line of the form "Uplink Stardust: link *address* to *id* at *time*", and the relay records the link. One wallet is linked to an account at a time.

Until a wallet is linked, the relay keeps the account's Stardust and the app shows it as **locked**. The moment a wallet links, what was kept is minted to it, once.

### Earning

1. Something is earned: a relay's day, a referral milestone, a bounty, an unlocked welcome gift.
2. The relay writes it down first, then signs a voucher for the linked wallet with its signer key.
3. The relay claims the voucher itself, from its payer key, which pays the gas.
4. The app shows it as *coming* until the mint is final, then as part of the balance.

A relay's day waits its 30 days on the relay before any voucher is made, so taking it back never needs anything undone on the chain. If something already minted is later taken back, it is owed, and paid from what is earned next.

### Spending and sending

```
  app                         relay                          token
   │ 1 "buy this" ───────────▶ │ checks price, limits           │
   │ ◀── 2 the Spend to sign ──│                                │
   │ 3 checks it, signs        │                                │
   │ ──── 4 the signature ───▶ │ ── 5 submits (payer pays) ───▶ │ burns, emits
   │ ◀── 7 yours ──────────────│ ◀── 6 three blocks deep ────── │
```

1. The app asks the relay for the item, or to send an amount to a friend.
2. The relay answers with the exact Spend or Transfer it wants signed.
3. The app checks it before its key is used: the domain is the token's on the chain the app knows, it is from this device's own wallet, the amount is exactly what the person was shown, a send is for the send asked for, and it is not past its deadline. Anything else is refused and nothing is signed.
4. The app signs the digest with the built-in wallet and hands the signature back.
5. The relay submits it from the payer key, which pays the gas. There is no fee sheet: what the person approved is what is spent.
6. The item is theirs once the burn (or transfer) is three blocks deep, about a second.

A send to someone with no wallet yet is a Spend whose purpose names the send. The relay keeps that amount for them, locked, until they link one.

> **Tip.** A relay that does not yet speak this version of Stardust still works: the app falls back to the older in-app routes for the shop, sends and VPN data, and uses the chain wherever the relay says it is on.

### The watcher

The relay watches the chain for every mint, spend and signed send. Each must be one it made: a voucher it signed, for that wallet and amount, or a spend or send it submitted. Since only the payer key can submit spends, one it did not send means its key or its files were taken.

On anything it did not make, the relay stops all Stardust activity at once and pauses the token and the bridge with its guardian key, sending the pause through every chain server it knows. It stays stopped until an operator resumes it by hand.

> **Architecture.** The relay holds four separate keys with four separate powers. The **signer** can sign vouchers but pays for nothing. The **payer** pays gas and submits, but cannot mint by itself. The **guardian** can only pause. The **owner** changes roles and unpauses, and is not on any relay. No single stolen relay key can both mint and hide it.

## Who pays the gas

The relay's payer key pays for every mint, spend and send, so a person never needs MON to use Stardust. On Monad's testnet a claim used about 146,000 gas for a new holder, and the design measured spends at 54,000 to 72,000 gas and sends at 57,000 to 89,000[^2]. Because Monad bills the gas limit set rather than the gas used, those limits are set tightly. The payer is kept topped up from the testnet faucet.

Paying for a paid circle is the exception: there the member's own wallet pays (the next chapter).

## From app points to the chain

Stardust reached its present form in three steps over two days.

| When | What |
|---|---|
| **Before 8 December 2026** | A number per account on Uplink's main relay. Nothing on any chain |
| **8 December: v1** | Two layers. Earning and spending stayed in the relay's ledger; the chain came in only at the edges. *Withdraw* turned free Stardust into tokens through a voucher, and *deposit* burned tokens to credit the app. Stardust sat in three buckets: *bound* (gifts, welcome, invites, never withdrawable), *held* (earned, waiting 30 days) and *free* |
| **9 December: v2** | The chain as the only ledger. Bound Stardust moves on chain too; earning mints, spending burns by signature, and the relay pays all gas |

The first v1 contracts were deployed, reviewed adversarially the same day, and replaced twice before the day was out. The review found that the token's admin could grant itself the minting role and mint the whole cap at once; that permits let a signed message move tokens; that the UTC-day cap allowed two days' minting around midnight; and that the contract could not tell a cancelled voucher from a claimed one. A second replacement closed a path where taking the minter away and naming another skipped the seven-day wait[^3].

When v2 went live, v1's bridge was paused and every v1 balance (66,372 Stardust in all, most of it in two wallets) was moved across as the relay's own mints, once per holder.

### The voucher slip

The first relay build for v2 signed its mint vouchers under **v1's** bridge domain, version "1", instead of v2's version "2". The v2 bridge rebuilt the digest under its own domain, recovered a different address from the signature, and refused every claim as signed by the wrong key. The relay sent them again, and each refused attempt still cost testnet MON in gas.

It had passed its tests because the stand-in chain the relay's tests used had the same slip: it checked the voucher under the wrong domain too. The fix signed vouchers under v2's domain, re-signed under a new id any voucher kept from before that did not check out, and made the test chain check the domain exactly as the contract does[^4].

> **Key idea.** A fake of a contract must check signatures exactly as the contract does, from the same test vectors the contract's own tests use. And after the first real transaction on a new contract, check that its receipt actually succeeded before walking away. The username contract's tests were written on this lesson.

## Limits and known weaknesses

| Weakness | Where it stands |
|---|---|
| **Not audited** | Reviewed in-house only. An outside audit is a condition of mainnet |
| **Hot keys on a relay** | On the testnet the signer and guardian keys are files on the relay. For mainnet the signer should live in a hardware security module or a small separate signing service; the relay's own arithmetic is fine for checking signatures but not constant-time for signing on a shared host |
| **A stolen signer key** | Can mint at most what the budget holds, one day's cap, before the watcher sees a claim it never made and pauses everything |
| **The relay reads the chain through public servers** | A server that lied could mislead the watcher; the v1 design required every server to agree before counting anything |
| **A wallet is public** | Anyone who knows a wallet's address can see its balance and every spend and send it has made |
| **Market price** | There is no market today. If there were one, cheap tokens could buy VPN data, which is why bought data is capped at 100 GB per wallet in any 30 days |
| **Law** | Rewards that are tradable may draw scrutiny as securities in some places, and may be income for whoever receives them. These are to be read by counsel before mainnet |

### The iPhone

On an iPhone, Stardust is earned and the balance shows, but the shop's buying, VPN data bought with Stardust, and sending Stardust are all left out, for the App Store's rules on in-app currency. Moving Stardust in or out as a token was never there. The App Store build leaves Stardust out entirely.

### The VPN, briefly

The VPN (Part Three covers it) uses Stardust in one way: extra data is bought with a signed Spend like any shop item, at 200 a GB, up to 100 GB per wallet in any 30 days. The VPN also asks the wallet to sign once, on the first connection, to bind the wallet to the account. After that, new leases are asked with the account's key alone.

## In short

- Stardust is Uplink's points, earned by joining, bounties, referrals and running a relay, and spent on cosmetics, VPN data and gifts.
- Since 9 December 2026 the token on Monad's testnet is the only ledger: earnings are minted through the bridge, spends are burned and sends moved by the holder's EIP-712 signature.
- The relay decides, signs vouchers and pays all gas from a payer key; it watches every event and pauses the contracts on any it did not make.
- Two domains, ("Stardust", "2") for the token and ("Stardust Bridge", "2") for the bridge, pin every signature to one contract on one chain; signing under v1's domain by mistake taught that test fakes must check exactly as the contract does.
- It is testnet-only, unaudited, worth nothing, and kept off the iPhone.

[^1]: The pool is a relay setting; when none is set the relay uses 5,000 a day. The design suggested 20,000.
[^2]: The spend and send figures come from Foundry's gas report, on Ethereum's schedule; the claim figure was measured on Monad's testnet for v1's bridge, which v2's matches.
[^3]: The replaced deployments, and the transactions that paused their bridges, are kept in the public deployment record beside the contracts.
[^4]: The fix is in the public relay repository's history at github.com/UplinkMessenger, dated 9 December 2026.
