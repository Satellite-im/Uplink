# 22. Usernames as public records

A username is how people find each other on Uplink: type `@maya`, and the app learns which identity key to seal messages for. Until December 2026 one directory on Uplink's main server answered that question, and nobody could check its answer. This chapter covers **UplinkNames**, the contract on Monad that keeps the same record where anyone can read it and nobody can change it without the holder's own key.

The contract is deployed on Monad's testnet at `0x012a2b1770c26b3134190013f3326D9935745407`.

## The shape of it

```
            ┌──────────── relay's name directory ────────────┐
            │ name hash → identity, its rules, the 7-day wait │
            └───────┬─────────────────────────────▲──────────┘
     "name-chain"   │ submits, pays gas           │  whois
     signed claim   │ (payer key = registrar)     │
            ┌───────┴──────┐                ┌─────┴─────────────────┐
            │ the holder's │                │ someone looking it up │
            │ device       │                │ compares the two ─────┼──▶ Monad, direct,
            └──────────────┘                └─────┬─────────────────┘    if they disagree
                    │                             │ chain read
                    ▼                             ▼
            ┌────────────────── UplinkNames ─────────────────┐
            │ name hash → identity key, id, since            │
            │ checks every change with P-256 (P256VERIFY)    │
            └────────────────────────────────────────────────┘
```

> **Key idea.** No record changes without a signature from that identity's own key. The relay keeps its rules and pays the gas; the contract checks the person's signature itself. A relay that lies about `@maya` can now be caught, and a relay whose keys are stolen still cannot take her name.

## Before the chain

The relay's directory keeps each username as a hash: SHA-256 of the words "ghost-name v1|" followed by the name. Against each hash it keeps the holder's hub id and P-256 identity key. Anyone connected can claim a free name, give it up, or ask who holds a name, at most 120 lookups an hour. When someone moves to new keys after a compromise, the name follows them[^1].

The weakness is simple. The relay alone said who `@matt` is. A relay that lied, or was broken into, could hand out its own key for `@matt`, and the person typing the name would seal their messages to it. Safety numbers catch that, but only for people who compare them.

## What the contract keeps

For each name hash, one record:

| Field | What it is |
|---|---|
| The key | The holder's P-256 identity key, compressed (33 bytes: a prefix byte and the x coordinate) |
| The id | The holder's hub id: the first 16 bytes of the SHA-256 of that compressed key |
| Since | When the holder got it, in Unix seconds: the block's time for a claim, or the move statement's own time for a move |

Beside the records it keeps a reverse map from identity to name hash (one identity holds one name, as on the relay), a nonce for each identity, a list of identities that have moved to new keys, and any notice the owner has given of taking a name back.

The name's letters are never on the chain. Neither is anything else about the person.

### Why P-256

Uplink identities sign with P-256 already. Monad checks P-256 signatures natively with the P256VERIFY precompile at address 0x100, at about 7,000 gas a check, so the contract can verify a person's own identity key directly[^2]. No new key and no wallet are involved, and nothing about the name record touches Stardust.

## Changing a record

There are three ways a record changes, each with its own rule about who signs and who may send it.

| Change | Signed by | Sent by |
|---|---|---|
| **Claim** a free name | The claiming identity key | Only the registrar (the relay's payer key) |
| **Release** a name | The holder's identity key | Anyone |
| **Move** a name to new keys | The old key, and countersigned by the new key | Only the registrar |

And one exception: the contract's **owner** can take a name back, but only seven days after announcing it on the chain, for impersonation or a name that should never have been given.

### What a claim or release signs

```
  "ghost-name-chain v1\n"
  chain id ............ 32 bytes
  contract address .... 20 bytes
  operation ........... 1 byte   (1 claim, 2 release)
  name hash ........... 32 bytes
  identity key ........ 33 bytes (compressed)
  nonce ............... 8 bytes
  deadline ............ 8 bytes  (Unix seconds)
```

The key signs the SHA-256 of these bytes. Each part has a job:

- **The chain id and the contract's address** stop a signature being replayed on another chain or another contract.
- **The nonce** belongs to the identity and goes up with every claim or release, so a signature works once.
- **The deadline** is set an hour ahead by the app, so a signature that sat unused goes stale.

The contract accepts either form of the signature's *s* value, because the app's P-256 signatures are not normalised to the low form.

### Why only the registrar may claim

If anyone could submit a claim, people could claim names on the chain straight away, around the relay's rules: reserved names, rate limits, the seven-day wait. The chain and the relay would disagree from the first day. So a claim or a move goes through only when the relay's payer key sends it, and its sending one is the relay's word that its own rules held.

A release is different. It needs nothing but the holder's signature, so anyone may send it, and the relay cannot keep hold of a name its holder gave up.

> **Why it's built this way.** Consider a stolen payer key. The thief can claim **free** names for keys they invent, which is squatting, and costs them only Uplink's gas. They cannot take, move or release anyone's name, because every one of those needs the holder's key. The guardian key can pause the contract while the payer key is replaced.

### Moves and retired keys

A move uses the same signed statement the app already makes when someone starts over with new keys: the old identity, its key, the new identity, its key, the time and an optional device id, signed by the old key and countersigned by the new one[^3]. The contract checks both signatures, checks that each key makes its stated id, and refuses a statement dated more than ten minutes ahead of the chain's clock.

The relay submits a move only once the move's 24-hour contest window has closed with no contest. A contested move goes to the chain only after one claimant gives up.

When a move goes through, the old identity is **retired** for good: it can never claim or hold a name again, so an old move statement cannot be played back.

### Roles

| Role | Can |
|---|---|
| **Owner** | Name the registrar and guardian, unpause, take a name back after a seven-day notice; never give up ownership |
| **Registrar** | Send claims and moves. The first is named at once; any later one waits seven days, announced on the chain |
| **Guardian** | Pause, and nothing else. Paused, nothing is claimed, released or moved |

On the testnet the owner is the same key that owns the Stardust contracts; on mainnet it is meant to be a multisig.

## A name's way onto the chain

Every username goes on the chain once it has been held for seven days. The delay keeps short-lived, throwaway names off a record where they would sit permanently. Putting a name on the chain is free to the person: the relay pays, within daily limits.

1. **The relay says it is ready.** When the app asks which name it holds, the relay's answer includes the name's chain state: on the chain already, on its way, not old enough yet, or ready, with the identity's current nonce.
2. **The app checks the contract.** It signs only for the contract and chain it already knows, whatever the relay names.
3. **The app signs in the background.** No prompt is shown. The identity key signs the claim bytes, with a deadline an hour ahead, and the app sends the signature to the relay.
4. **The relay checks and sends.** It checks the signature exactly as the contract will, tries the transaction as a read-only call first so it never sends one that would fail, then submits it from the payer key and watches for the receipt.
5. **The app watches.** While the name is on its way, the app asks again every 30 seconds, up to 20 times, because the relay's word that it is done goes only to the identity's newest connection, which may be another of the person's devices.

Settings shows the result as one of four states: waiting (not a week old), being put on Monad, on Monad, or failed (with a way to try again).

> **Note.** Once a name is on the chain, the relay will not let it go, whether by a release or by the person claiming another name, without the holder's signed release. Otherwise the relay would hand out a name the chain still gives to someone else.

## Looking someone up

When someone adds a friend by username, the app asks the relay as before, then reads the chain's record for the same name hash and compares.

```
  relay says: @maya → id A, key K
  chain says (read through the relay):
     ├─ id A, key K ...................... same       → "On Monad"
     ├─ nobody ........................... not yet    → nothing alarming
     ├─ old id, and the relay shows a
     │  valid move from it to A .......... moving     → expected, on chain soon
     └─ a different key .................. differs    → read again straight
                                                         from Monad, and the
                                                         chain wins
```

The verdicts, and what each does:

| Verdict | Meaning | What the app does |
|---|---|---|
| **Same** | The chain's key is the relay's | Shows the name as on Monad |
| **Not on the chain** | A name less than a week old, or not yet signed | Uses the relay's answer; nothing alarming |
| **Moving** | The relay names new keys and holds a valid move from the chain's key | Uses the new keys; the chain catches up once the move's window closes |
| **Differs** | The chain names another key and there is no valid move | Reads Monad again directly; if it still differs, uses the chain's key and warns that the relay and Monad disagree |
| **Unknown** | The chain could not be read within 6 seconds | Goes on with the relay's word |

The direct read is the important step. A relay that forged its directory could also forge its relay of the chain's answer, so on a disagreement the app bypasses the relay and asks Monad's own public server from the device. That read shows Monad's server the device's address and the name's hash, which is why it happens only on a disagreement or when the person taps "Check on Monad".

If the chain's holder is an identity the app knows has moved to new keys, the chain is not taken at its word, since that identity is no one now. Verdicts are remembered for ten minutes.

> **Key idea.** Where the relay and the chain disagree, the chain wins. That is the point of the record.

## The "Verified on Monad" pill

A person's profile card shows a **Verified on Monad** pill under their username when the chain says the name is held by that very identity. Pressing it opens the transaction that claimed the name on the block explorer. Settings shows the same for the person's own name, with Monad's logo.

Finding that transaction is harder than it sounds. The usual way would be to search the contract's event logs for the name, but the relay's chain pass offers no log search, and Monad's public servers return logs for at most 100 blocks a request. With blocks arriving more than twice a second, 100 blocks is under a minute of history.

So the app finds the claim from the record alone. The record's "since" is the claim block's timestamp. The app finds the first block with that timestamp, then reads that second's blocks in full.

### Finding a block by its time

```
  latest block ─────────────────────────────────────────▶ now
       ◀── step back 1× ── 2× ──── 4× ──────── (gallop)
                      until a block is older than "since"
  then between the two:
       guess from the pace ─ halve ─ guess ─ halve ...
                      until two neighbours straddle "since"
```

1. **Gallop back.** From the newest block, step back by a guess based on about two and a half blocks a second, doubling the step each time, until a block is found that is older than the target time.
2. **Close in.** Between that block and the last one that was too new, alternate a guess interpolated from the blocks' pace with a plain halving. The halving guarantees the search ends however uneven the pace is.
3. **Read that second.** From the first block at the target time, read up to 16 blocks with their transactions, stopping when the timestamp changes. Look for a transaction to the contract whose input carries this name hash.
4. **Check the receipt.** The transaction counts only if its receipt succeeded and holds the contract's claim event for this name and this id.

The search reads at most 48 blocks and gives up after 40 seconds. For one real name it took about eleven reads[^4].

The record is read afresh each time a profile is shown, while a found transaction is remembered against the record's holder and time. A name that moves is therefore shown for its new holder only. A name that came by a move has a "since" that is the statement's time, not a block's; its pill opens the contract's page instead, where every name's events are listed.

> **Tip.** The pill asks nothing of a wallet or of Stardust, so it is the one part of this layer that also appears on an iPhone.

## Privacy

| | |
|---|---|
| **Public before, public now** | A name's holder key, to anyone who knows the name. The relay's lookup already said this. |
| **Newly public** | The list of every identity that holds a name, and when each claimed, moved or released |
| **Newly possible** | Trying a dictionary of likely names against the hashes offline, with no 120-an-hour limit. Short or common names will be found |
| **Never on the chain** | Phone numbers, linked accounts, wallets, the account address, IP addresses |

Because the relay's payer key submits every transaction, no person's wallet is ever tied to their name.

> **Careful.** A hash keeps out casual readers, not a determined one. Anyone with a list of likely usernames can test it against the chain's hashes.

## What is not done

- **Taking a name back** is done by hand by the owner, announcing it and then revoking it seven days later, together with a release on the relay. The relay does not yet watch for it.
- **No public lookup page.** Names can be read only by hash. A page where anyone types a username and sees its record would make "anyone can look it up" true for people without Uplink.
- **The relay is not corrected from the chain.** Where they differ, the app goes by the chain, but the relay keeps what it has.
- **The gas limits** set for claims, releases and moves were first estimates, to be tightened from testnet measurements.

## In short

- UplinkNames maps a username's hash to the holder's P-256 identity key, on Monad's testnet at `0x012a2b1770c26b3134190013f3326D9935745407`.
- Every change is signed by the holder's own identity key and checked by Monad's native P-256 precompile; the relay only sends and pays.
- A name goes on the chain after seven days, signed in the background, for free.
- Lookups compare the relay's answer with the chain; on a disagreement the app asks Monad directly, and the chain wins.
- The "Verified on Monad" pill finds its claim transaction from the record's timestamp alone, by galloping and interpolating to the right block.

[^1]: Moving to new keys is Part Two's subject. On the relay, a contested move freezes the name until one claimant releases it.
[^2]: The precompile was checked on the testnet on 10 December 2026: a good signature returns 1, a bad one returns nothing. The contract reaches it through OpenZeppelin's P-256 library, which falls back to Solidity on chains without it.
[^3]: The contract is held to the same move test vectors as the app, so every good statement moves and every bad one is refused for the same reason. Claims and releases are held to a separate vector file made with Python's cryptography library. The contract has 38 Foundry tests.
[^4]: Deployed at block 87036086 on 10 December 2026, using 3,296,482 gas, and verified on Sourcify as an exact match. The design is the note on usernames as on-chain records.
