# Usernames as on-chain records

A design (2026-12-10), agreed the same day (see Decided). Matt: "work on Usernames as on-chain records. Anyone could look up a username's
owner without trusting the relay." Ticket: Uplink Feedback & Bugs, https://app.notion.com/p/4322ecf7f3ac81b4aaebeb12ab60aee5.

## Where it stands

A username lives in one place: `handles.json` on uplink-main, the box every official relay sends username messages to
(docs/USERNAME_DIRECTORY.md). `relay/lib/handles.dart` keeps `nameKey(name)` (SHA-256 of `ghost-name v1|<name>`) →
`{id, key, at}`. The letters are kept apart, for the admin page only. `claim` gives a free name to whoever asks over a
connection, `release` gives it up, and `whois` hands back the holder's hub id and P-256 key, 120 lookups an hour.
A move to new keys (docs/COMPROMISE_RECOVERY.md, section 4) passes the name to the new id. A contested move freezes it
until one claimant releases.

So today the relay alone says who `@matt` is. A relay that lied, or was broken into, could hand out its own key for
`@matt`, and nobody could tell. Safety numbers catch that only for people who compare them.

## The idea in one line

A contract on Monad keeps the same record (name hash → identity key). **No change to a record goes through without a
signature from that identity's own key.** The relay keeps its rules and pays the gas. The app checks the chain beside
the relay and says so when they disagree.

Monad checks P-256 signatures natively: the P256VERIFY precompile at `0x0100` (EIP-7951 / RIP-7212). I checked it on
testnet on 2026-12-10: a good signature answers 1, a bad one answers nothing, and it costs about 7,000 gas inside a
call. Uplink identities already sign with P-256 (home records, move statements), so the contract can check the
person's key itself. No new key and no wallet are needed.

## The contract: `UplinkNames`

In `contracts/stardust/src/UplinkNames.sol`, Foundry, the same layout as StardustV2 and CirclePass.

**Kept per name:** `nameKey` (bytes32, the hash the relay already uses) → `{x, yParity, since, nonce}`. Here
`x, yParity` is the identity's compressed P-256 key (the same 33 bytes as `whois`'s `key`). The hub id is the first
16 bytes of its SHA-256, so it isn't stored twice. There is also a reverse map, `id → nameKey`, because one identity
holds one name, as on the relay.

**Changes.** Each one is signed by the identity key and submitted by `registrar`, the relay's payer key, which pays
the gas:

| call | who signs | what it does |
|---|---|---|
| `claim(nameKey, key, deadline, sig)` | the claiming key | Takes a free name. Any name the key held before is let go, as `claim` does on the relay. |
| `release(nameKey, deadline, sig)` | the holder's key | Lets the name go. |
| `move(nameKey, statement)` | old key **and** new key (the `ghost-move v1` statement, unchanged) | Hands the name to the new key. |

- **What is signed** for claim and release: `ghost-name-chain v1\n`, chain id, contract address, the operation, the
  name hash, the key, the record's nonce and the deadline. The contract hashes it with SHA-256 and calls P256VERIFY.
  The chain id and address stop a signature being reused on another chain or contract. The nonce stops it being
  replayed. The app and the relay build the same bytes, held to a shared test vector file.
- **Why the registrar is required.** Only the relay's payer key may submit. Its submitting a change is the relay's
  word that its own rules passed: reserved names, rate limits, who is moving. Without that, anyone could claim names
  on the chain straight away, around the relay's rules, and the two would split at once.
- **The registrar's key** is the payer's on the testnet. On mainnet it is a key of its own
  (`GHOST_NAMES_REGISTRAR_KEY_FILE`, Matt, 2026-12-11), so one stolen key can't both spend and register: the relay keeps
  names off the chain there without one, and `script/DeployNames.s.sol` refuses the spender's address.
- **If the registrar's key is stolen,** the thief can claim *free* names for keys they make up (squatting, which costs them
  nothing but our gas). They cannot take, move or release anyone's name, because that needs the holder's key. The
  guardian can pause, as on Stardust.
- **Roles** copy StardustV2: an owner (`0xe988…e815` now, a multisig on mainnet), a guardian that can only pause, and
  a registrar. A new registrar after the first waits 7 days, announced on the chain.
- **Events:** `Claimed(nameKey, id, key)`, `Released(nameKey, id)`, `Moved(nameKey, fromId, toId, key)`. Anyone can
  follow every change from these.
- **Reading:** `holderOf(nameKey) → (key, since)` and `nameOf(id) → nameKey`.

## The relay

Off by default (`GHOST_NAMES_CHAIN=1`, on uplink-main only, the one directory), with the contract and payer from the
same settings as Stardust v2.

- **Claim:** the app adds `chain: {sig, deadline}` to `claim`. The relay checks the name as it does now, then checks
  the signature exactly as the contract will (same bytes, same rules). Only then does it take the name and queue the
  transaction from the payer key. The receipt is watched as Stardust's mints are. A claim whose transaction fails is
  said to the app (`chain: failed`); the relay's own record stays.
- **Release:** the same, with the holder's release signature.
- **Move:** the relay already holds the move statement. It submits `move` **once the 24-hour window closes with no
  contest**, as it does for souls. Inside the window the relay says the new key and the chain still says the old one,
  and the app knows that is expected (below). For a contest, nothing goes to the chain until one claimant releases.
  Then the other claimant's own statement is submitted.
- **Names held before this:** these can't be put on the chain without the holder's signature. The app signs one in
  the background the next time it connects (`dir: name-chain`), and the relay submits it.
- **Limits:** at most N chain writes per identity a day and M a day in all. A day's gas is capped, so a flood of
  claims spends a known amount.
- **`whois`** gains `chain: true/false` (whether this record is on the chain yet). That is only a hint: the app reads
  the chain itself.

## The app

- **Looking someone up** (adding a friend by username, the name watch): after `whois`, the app reads
  `holderOf(nameKey)` from the chain and compares:
  - **Same key:** a small "On Monad" tick beside the name, linking to the record on the explorer.
  - **Not on the chain yet:** nothing alarming. "Not on chain yet" in the profile's details.
  - **Moving:** the relay names the new key with a `move` whose old key is the chain's key. The app checks the
    statement itself and says "Moved to new keys, on chain once confirmed".
  - **Different key and no valid move:** a warning: "Uplink's relay and Monad disagree about who @name is." What
    happens next is question 3.
- **Your own name:** Settings › Profile shows whether your name is on the chain, with a link to its record. A failed
  write says so and offers to try again.
- **Signing:** the identity key signs the claim and release bytes (lib/net, beside move_statement.dart). There is no
  wallet prompt and no gas, so it works on iPhone too. This isn't Stardust, so it needn't be hidden there, but see
  question 5.
- **Tests:** a fake chain (test/support) that checks claim, release and move signatures **exactly** as the contract
  does, from the same vector file the Foundry tests read. That way a slip like the v1-domain voucher fails a test
  rather than costing MON.

## Privacy

The relay keeps only name hashes, and `whois` is limited to 120 an hour so the names can't be walked through. On the
chain:

- **Public, as now:** a name's holder key, to anyone who knows the name. `whois` already says this.
- **New:** (a) the list of every identity that holds a name, and when it claimed, moved or released; (b) anyone can
  try a dictionary of likely names against the hashes offline, with no 120-an-hour limit. Short or common names will
  be found. A hash keeps out casual readers, not a determined one.
- **Never on the chain:** phone numbers, linked accounts, wallets, the account address, IP addresses. The payer key
  submits every transaction, so no person's wallet is tied to their name.

That is why question 1 matters.

**Reading without trusting the relay** (as first written; since 2026-12-11 every read of a name goes straight to Monad,
see Decided). The app reads chains through the relay's `/chain` pass-through, which closed
the IP leak. But a relay that forged `whois` could forge `/chain` answers too. So the "disagree" check is only as
strong as where the app reads from (question 4).

## Squatting and price

- On testnet, gas is free to us. On mainnet a claim is about 100–150k gas, a fraction of a cent on Monad, paid by
  the payer key.
- The relay's rules decide who gets on the chain, so squatting there is no easier than squatting on the relay today
  (anyone connected can claim a free name). The chain makes a squat *permanent*, though, since only the holder can
  release. Options are in question 2.

## Questions for Matt

1. **Who goes on the chain?** (a) Everyone with a username, automatically. (b) Opt-in: a switch in Settings ›
   Profile, "Put my username on Monad", off by default. (c) Everyone, but only once the name has been held 7 days
   (fewer throwaway names on the chain). *Recommended: (c). The chain is only useful if most names are on it, and the
   delay keeps out spam claims.*
2. **Price.** Free (the relay pays the gas, limited per day), or a Stardust price for a name on the chain. *Recommended:
   free.*
3. **Who can release a name?** (a) Only its holder's key. (b) The holder, plus the contract owner after a 7-day notice
   on the chain (for impersonation, trademarks, or reserved words added later). *Recommended: (b). Without it,
   a squatter on `@uplink_support` can never be removed, and the notice means nobody's name disappears quietly.*
4. **When the relay and the chain disagree, who wins?** (a) The chain: the app uses the chain's key and warns. (b) The
   relay: the app warns but uses the relay's key. (c) Neither: the app writes to nobody under that name until the
   person compares a safety number. *Recommended: (a). That is the point of the record.* And where does the app read
   the chain from: through the relay's `/chain` (private, but trusts the relay), or straight from Monad's public RPC
   for this one check (the RPC sees your IP and the name hash you asked about)? *Recommended: straight to the RPC,
   only when there is a disagreement or the person taps "Check on Monad".*
5. **iPhone.** Show the "On Monad" tick on iPhone? It asks nothing of a wallet or Stardust. *Recommended: yes.*

## Decided (Matt, 2026-12-10)

Matt picked the recommended answer to each of questions 1–4:

1. **Every name goes on the chain once it has been held 7 days.** The app signs it in the background once the
   relay says the name is old enough, so names held before this are covered by the same path.
2. **Free.** The relay's payer key pays the gas, within daily limits.
3. **The holder's key at any time, or the contract owner after a 7-day notice announced on the chain.**
4. **The chain wins.** The app uses the chain's key and warns. On a disagreement, or when the person taps "Check on
   Monad", it reads Monad's public RPC directly; routine reads go through the relay's `/chain`. **Changed 2026-12-11**
   (Matt, on the contracts' audit's M2: "Straight from Monad"): every read of a name goes straight to Monad's RPC, never
   through the relay, since a relay that lied in `whois` could lie in `/chain` and no disagreement would ever show.
   Monad's server sees the device's address and the hash of the name.

Question 5 (iPhone) wasn't asked. The tick shows there, as recommended, because it involves no wallet or Stardust.

What follows from 1: there is no chain signature in `claim` itself. Once the name is 7 days old, the relay says so in
`name` (`chainReady`), and the app sends `{"dir": "name-chain", "op": "claim", sig, deadline}`. The app signs for its
own username and no other, whichever hash the relay says, and asks Monad itself first (`nameOf` and `nonceOf` its id):
it signs nothing while its key holds another name there, or while Monad can't be read. A name already on the
chain needs the holder's release signature before the relay lets it go, whether by `release` or by claiming another
name. Otherwise the relay would hand out a name the chain still gives to someone else.

## Plan once agreed

1. `UplinkNames.sol` with Foundry tests, including P-256 vectors made by the app's own signing code, and a fork test
   against the testnet precompile.
2. Relay branch `onchain-usernames` (from relay main a551da0): signing bytes, checks, payer queue, receipts, `whois`
   hint, tests with a fake chain that checks the same way.
3. App branch: signing, the chain read, the four states, Settings › Profile, phrases in all 28 arb files, tests.
4. Deploy to Monad testnet with Matt's word. Record it in `deployments/monad-testnet.json` (`names`), verify on
   Sourcify, and check the receipt of the first real claim.
5. Not merged, released or deployed to a relay without Matt's word.

## What was built (2026-12-10, branch claude/onchain-usernames-82620d; relay branch onchain-usernames)

- **Contract:** `contracts/stardust/src/UplinkNames.sol`, 38 Foundry tests (`test/UplinkNames.t.sol`). The moves are
  held to the app's own `test/vectors/move_v1.json` (every good statement moves, every bad one is refused for the same
  reason). Claims and releases are held to the new `test/vectors/name_chain_v1.json`, made with Python's cryptography
  library. Monad testnet's P256VERIFY was checked against that vector. The contract takes either `s` of a signature,
  since the app's signatures aren't made low-s. `script/DeployNames.s.sol` deploys it and names the registrar.
- **Relay:** `lib/names_chain.dart`, wired in `bin/relay.dart` behind `GHOST_NAMES_CHAIN_CONTRACT` (it needs Stardust
  v2's payer). `test/names_chain_test.dart` has 11 tests against a fake UplinkNames written from the contract, which
  checks every signature over its own bytes and counts any reverted transaction sent (none are: each write is tried as
  a call first). The full relay suite passes.
- **App:** `lib/me/name_chain.dart` (bytes, reading a record, comparing it with the relay, reading Monad directly on a
  disagreement), hooks in `lib/me/me.dart` (signing once a name is a week old, release signatures, the chain winning a
  lookup unless its holder is known to have moved), the line in Settings › Profile, the warning on adding a friend, and
  five phrases in all 28 languages. `test/name_chain_test.dart` has 9 tests.
- **Deployed** to Monad testnet 2026-12-10 (Matt: "Yes, deploy"): `0x012a2b1770c26b3134190013f3326D9935745407`, block
  87036086, 3,296,482 gas, registrar the relay's payer `0xb53c…6528`, verified on Sourcify (exact match); recorded in
  `contracts/stardust/deployments/monad-testnet.json` (`names`). `OwnChain.names` names it. Turning it on showed that
  the app's hello asked the relay `name` twice at once and the second took the first's answer; the asks now share one.

- **Shown on profiles** (Matt, 2026-12-10: "dress up the 'username on monad' with a link to the block explorer and
  use the monad logo, additionally please make it so when a username is backed on monad the profile shows a verified
  pill with a link to open the transaction on monad"): `lib/ui/name_on_monad.dart`. Settings › Profile's line wears
  Monad's mark (`NetworkIcon`) and, once the name is on, opens the claim's transaction on Monadscan. A profile card shows
  "Verified on Monad" where `holderOf` gives the username to that very account, and opens the same. The transaction is
  found from the chain alone, since the relay's `/chain` passes no `eth_getLogs` (and Monad's servers allow only 100
  blocks a call): `holderOf`'s `since` is the claim's block time, so `NameChain.firstBlockAt` finds that second's first
  block by its time (about 11 reads), the blocks of that second are read whole for a call to the contract for this
  name, and its receipt must say `Claimed` for the name and id (`NameChain.claimTx`). A name moved to new keys has its
  statement's time, not a block's, so its pill opens the contract's page instead. `test/name_on_monad_test.dart`.

### Left to do

- The relay side is live (Matt, 2026-12-10: "Yes, merge and deploy"): relay main fast-forwarded to b12d80b, the line
  `GHOST_NAMES_CHAIN_CONTRACT=0x012a…5407` appended to uplink-main's env (backup env.before-names-20261210; binary
  ghost-relay.before-names), deployed 20:34 UTC; the log says "usernames on the chain", VPN 20 nodes, 19/19 links,
  live_relays_test 380/380. The edge relays need nothing: every `dir` goes to uplink-main. Left: no released app
  signs yet (this branch isn't in a release), so the first real claim and its receipt, and the real gas, wait for one. The gas limits (400k claim, 250k release, 500k
  move) are guesses until a testnet run measures them.
- The owner taking a name back is done by hand (`cast send … announceRevoke`, then `revoke` 7 days later), together
  with the relay's admin release. The relay doesn't watch for it yet.
- Names can only be read by hash. A page where anyone can type a username and see its record (on the site, or in the
  SDK) would make "anyone can look it up" true for people without Uplink.
- The relay's own record isn't corrected from the chain. Where they differ, the app goes by the chain, but the relay
  keeps what it has.
