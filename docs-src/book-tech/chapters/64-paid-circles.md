# 24. Paid circles

A circle is Uplink's home for a group: chat spaces, files, voice rooms, sealed end to end under a key the members share (Part Two covers circle keys). A **paid circle** charges for reading it. The first use in mind was a trader who shares trades with people who pay to see them, but nothing about it is specific to trading.

Payment is in Stardust, through a contract on Monad's testnet called **CirclePass**, at `0x0756914Af1A02F5bfaC391eAEDeCE4d1C57EFF05`. No Uplink server decides who has paid. Every member's device reads the chain before it hands on the circle's key.

## The shape of it

```
   circle owner's device                       a member's device
   ┌──────────────────────┐                    ┌──────────────────────┐
   │ sets terms, signed   │                    │ pays from its wallet │
   │ by owner's identity  │                    │ asks for the key     │
   └──────────┬───────────┘                    └──────┬───────────────┘
              │ terms (owner's wallet)                 │ buy / deposit
              ▼                                        ▼
        ┌───────────────────────── CirclePass ─────────────────────────┐
        │ terms per (owner, tag) · access until · post balances        │
        │ payment straight to the payee, less 5% to the treasury       │
        └───────────────────────────────▲──────────────────────────────┘
                                        │ "until when has this member paid?"
   any member's device that holds the key ── hands it on only if paid
```

> **Key idea.** Reading a circle has always meant holding its key. A paid circle changes only who is handed the key: the device being asked checks the chain first. Payment goes from member to owner in one transaction; the contract keeps none of it.

## Three ways to charge

| Way | How it works |
|---|---|
| **Once, for life** | A single price buys access forever |
| **By the period** | A price buys a number of days; buying more extends from when access would end, or from now if it has lapsed |
| **By the post** | The member puts a balance aside, and each post they make takes a set price from it. Posts in read-only spaces, such as announcements, are never billed, replies there included |

A circle can sell access, bill posts, or both. The owner, the circle's admins, and anyone the owner lets in free are never charged.

## The contract

### What it knows

CirclePass knows a circle only as the owner's wallet and a **tag**: 32 random bytes the app makes when the circle first goes paid. The chain cannot be read for which circle is which. A member is known only as the Keccak-256 hash of the tag joined to their Uplink id, so the chain shows that a wallet paid for something, never who it is in Uplink.

| Record | Set by |
|---|---|
| **Terms**: the payee, the price of access, the period in days (0 for life), the price of a post | The owner's wallet, and nobody else |
| **Access**: until when each member hash has paid | Anyone's payment |
| **Post balances**: per member and the wallet that deposited | That wallet |

### Buying access

1. The member's wallet first allows the contract to take the price in Stardust, then calls the purchase.
2. The purchase names the period the member was shown and the most they will pay. If the owner shortened the period or raised the price while the transaction waited, it is refused.
3. The Stardust goes **straight to the payee**, less the fee to the treasury, in the same transaction.
4. Access runs on from when it would have ended. A period can be bought up to 3,650 times over.

Anyone may pay for anyone; the payment names the member hash it is for.

### The fee

The fee is 5 percent, set when the contract was deployed, and can never be raised above 10 percent. The contract's owner sets the fee and the treasury that receives it; ownership is handed over in two steps and never given up.

> **Note.** The member pays their own gas here, a little MON twice (allowing, then paying). This is the one Stardust payment the relay does not pay for.

## Paying by the post

A circle that bills posts needs a way to charge for each message without a transaction per message. CirclePass does it with **receipts**.

```
  Receipt (EIP-712, domain "Uplink Circle Pass", version "1", chain, contract)
    circle owner     the owner's wallet
    tag              the circle's tag
    member           the member hash
    epoch            which deposit period it belongs to
    total            all Stardust spent here so far
```

1. **Deposit.** The member puts Stardust aside. The contract holds it in an account of that member **and the wallet that deposited**. Only that wallet may sign receipts for it, add to it, leave or withdraw.
2. **Post.** With each post, the member's built-in wallet signs a receipt whose total is one post's price higher than the last. The receipt travels inside the sealed post.
3. **Read.** Every reader checks the receipt before showing the post: a whole number of posts, signed by the wallet it names, in the account's current epoch, within what is deposited, while the account is not leaving, and not a total already used for another post. A post without a good receipt is not shown.
4. **Collect.** Anyone may bring the newest receipt of an account to the contract. It pays the payee, less the fee, whatever the receipt says was spent beyond what was collected before.
5. **Leave.** The member announces they are leaving and their posting stops. After a seven-day notice they withdraw what is left. The week lets the owner collect receipts already given.

Each withdrawal moves the account to a new **epoch**. Receipts name their epoch, so none signed before a withdrawal can be collected after it, however much is deposited later.

> **Why it's built this way.** The receipt is a running total, not a per-post charge. The owner needs only the newest receipt to collect everything, and a receipt that goes missing costs nothing because the next one covers it.

The wallet signs a receipt only while the post price in the circle's settings matches the price on the chain, so a price raised in the settings alone is never signed for. When the balance will not cover one more post, the message box closes and offers to put aside 10, 50 or 200 posts' worth.

## Who is handed the key

A circle's words are sealed under its newest key, and one rule decides who is handed it, whether the owner's device is giving it out or a member's device is asking for it. In a paid circle that rule asks the chain.

| Who | Handed the key |
|---|---|
| The owner and admins | Always |
| People the owner let in free | Always |
| Anyone else | Only while the chain says their paid time covers now |

The device asks the contract how long a member's access runs, through the relay's chain pass, and keeps the answer for five minutes. Where it has no answer yet, the answer is no; the asker's device asks again every 30 seconds, or at once after paying.

### When things change

- **A circle turns paid** (or the owner stops letting someone in free): a new key is made at once. Members who have not paid keep what they read before and get nothing after.
- **Someone's time runs out**: every half hour the owner's or an admin's device looks for members whose time ran out after the newest key was made. If that key is an hour old, it makes a new one they are not given. So a lapsed member reads at most about an hour and a half past their time, and a circle gets at most one new key an hour however many people lapse.

> **Architecture.** No new server was added. The same key-handling every circle already uses gained one question, asked of the chain by whichever member device is handing out the key.

### Terms anyone can trust

Someone who joins by an invite link and has not paid can still read the circle's name and its terms, so they can see the price and pay. The terms are acted on only where they carry a signature from the **owner's own identity**, and name the CirclePass this build of the app already knows, on its chain. An admin can change a circle's settings but cannot name where payments go. Terms that fail either check leave the circle paid with no way to pay, until the owner sets them again.

## The review

CirclePass was reviewed adversarially before it was deployed. Nothing could take tokens the contract held, but several problems were fixed, each with a test[^1]:

| Found | Fixed |
|---|---|
| Anyone could lock a member out of paying by the post for one wei, by depositing first and so binding the member to their own wallet | Accounts are per member **and** wallet |
| Old receipts came back after a member withdrew and deposited again | Receipts carry an epoch, moved on by every withdrawal |
| A period shortened at the same price passed the price check (a month's price for a day) | The purchase names the period the payer was shown |
| An admin could point the terms at their own wallet or contract | Terms need the owner's identity signature and the known contract |
| A post price raised in the settings was signed for silently | The wallet signs only at the chain's price |
| Receipts with an invalid recovery byte were shown though the contract refuses them | They are no longer receipts |
| The payee could be the contract or the token, stranding what was collected | Refused |

## Limits

- **Testnet only**, reviewed once in-house, not audited. Before it holds real money it needs an outside audit, and its owner should be a multisig.
- **The relay could lie.** Access is read through a relay's chain pass, and a relay that lied could say someone paid who did not. A second chain server or state proofs would close this.
- **Older builds** hand a paid circle's key to anyone who asks, as for any circle. A circle should go paid once most members run a build that checks.
- **Collecting is from the owner's device**, and only for receipts it saw. Posts made while it was away and never synced to it are not listed, and an owner who does not collect within a week of a member leaving loses that pay.
- **Two devices of one person posting at once** can sign the same total; readers take the first and drop the second.
- **Starting over with new keys** gives a new Uplink id, so a new member hash: what was paid under the old one does not carry over.
- **Smart-contract wallets** cannot sign receipts (there is no ERC-1271 support), though what they deposit can still be withdrawn.
- **The iPhone** cannot make a circle paid or pay for one, because the App Store wants content bought in an app paid through Apple. A member who paid on another device reads on an iPhone as normal.

## In short

- CirclePass, at `0x0756914Af1A02F5bfaC391eAEDeCE4d1C57EFF05` on Monad's testnet, sells access to a circle for life or by the period, and bills posts from a deposit.
- Payment goes straight from member to owner, less a 5 percent fee capped at 10 percent; the member pays the gas.
- The chain knows only an owner's wallet, a random tag and member hashes, never who anyone is in Uplink.
- Posts are paid by running-total receipts the member's wallet signs, which every reader checks and the owner collects.
- Every device handing out a paid circle's key checks the chain first; lapsed members are cut off within about an hour and a half.

[^1]: The review is dated 9 December 2026. The first CirclePass, deployed that day on v1's token at `0xA42dd249d9744c80C6354B27045BBae2b0662Cb5`, was replaced the same day by the one on Stardust v2's token and is left unused. Both were verified on Sourcify as exact matches.
