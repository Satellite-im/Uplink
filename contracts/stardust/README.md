# Stardust's contracts

The token and the bridge that let free Stardust leave the Uplink app as tokens and come back. The design, and why it
is built this way, is in [docs/stardust_token.md](../../docs/stardust_token.md).

> **Compiled, tested and on Monad's testnet; reviewed in-house, not audited.** `forge test` passes (66 tests, 23 of them CirclePass's, Foundry
> 1.10.1, solc 0.8.24, OpenZeppelin 5.1.0). Have them audited by someone else before mainnet. The testnet addresses are
> in `lib/stardust/stardust_chain.dart`; a relay uses them only with its `GHOST_STARDUST_*` settings.

| File | What |
| --- | --- |
| `src/Stardust.sol` | The token: ERC-20, 18 decimals, capped, no permits, minted only by its one `minter` (the bridge); a new minter waits a week. `sendToApp(code, amount)` burns whole tokens for the app to credit. |
| `src/StardustBridge.sol` | Mints against the relay's EIP-712 vouchers: one claim per voucher id, before its deadline, within a per-claim limit and a mint budget that refills at the daily cap. Pausable. `statusOf(id)` says open, claimed or cancelled. |
| `src/CirclePass.sol` | Paid circles (docs/paid_circles.md): a circle owner's terms; access bought for a number of days or for life, paid straight to the owner less Uplink's fee (5%, at most 10%); a balance for posts, paid out only against the member's own signed receipts and given back after a week's notice. Testnet: `0xA42dd249d9744c80C6354B27045BBae2b0662Cb5`. |
| `test/Stardust.t.sol`, `test/StardustBridge.t.sol`, `test/CirclePass.t.sol` | Foundry tests. |
| `test/Vm.sol` | The few Foundry cheatcodes the tests use, and their asserts (forge-std is not vendored). |
| `script/Deploy.s.sol` | Deploys both, names the bridge the token's minter, and checks them. |
| `script/DeployCirclePass.s.sol` | Deploys the CirclePass on the token already deployed, and checks it. |
| `deployments/` | What was deployed where: addresses, block, transactions, roles. |

## Running the tests

With [Foundry](https://book.getfoundry.sh) and Node installed:

```sh
cd contracts/stardust
npm ci        # OpenZeppelin Contracts 5.1, into node_modules (ignored)
forge test -vvv
```

`foundry.toml` pins solc 0.8.24 with the optimizer on, and maps `@openzeppelin/` to `node_modules/@openzeppelin/`.

The bridge's tests hold its digest to the same vector as the app's (`test/stardust_voucher_test.dart`) and the
relay's (`lib/eip712.dart` in uplink-relay): chain 10143, bridge `0x5FbDB2315678afecb367f032d93F642f64180aa3`, a voucher
of 1000 Stardust to `0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf`, id `0x0101…01`, deadline 1767225600, digest
`0x927a67dc752abaf9e3490739683a5b2abf00d638e5e4211bbcb9e69416035926`. `test_aVoucherTheRelaySignedIsTaken` deploys the
bridge at that address on chain 10143 and claims with the signature the relay's own code makes of it (key 2), so what the
relay signs is what this contract mints.

Gas, on Ethereum's schedule (`forge test --gas-report`): a claim 88k typically and 125k at most (a new holder);
`sendToApp` 24–36k. Monad charges for the gas limit a transaction sets, and prices cold storage its own way: take the
limits from a testnet run (below), not from these.

## Stardust v2: the chain as the only ledger (2026-12-09)

Matt, 2026-12-09: "yes make it the only ledger", gas "Relay pays". In v1 the relay kept balances and the token was only
what left the app. In v2 the token is the balance: earnings are minted to each person's wallet through the bridge, and
the app spends and sends by having the wallet sign one exact thing, which the relay submits from its payer key.

| File | What |
| --- | --- |
| `src/StardustV2.sol` | v1's token plus `spendWithSig(Spend, sig)` (burns, `Spent(from, amount, what, nonce)`) and `transferWithSig(Transfer, sig)` (`TransferredWithSig`), submitted only by `spender`; one nonce per holder, in order, shared by both, which a holder can use up (`useNonce`) to void a signature; a guardian that pauses minting, spends and sends. The spender, like the minter, is named at once the first time and after `ROLE_DELAY` (7 days) every other. No `sendToApp`, no permits, no allowances asked. EIP-712 domain ("Stardust", "2", chain, token). |
| `src/StardustBridgeV2.sol` | v1's bridge for the v2 token, domain ("Stardust Bridge", "2", …). The relay is now its usual claimer. |
| `test/StardustV2.t.sol`, `test/StardustBridgeV2.t.sol` | Foundry tests (54 together). |
| `script/DeployV2.s.sol` | Deploys both; with the owner sending, names the bridge the minter and the payer key (`STARDUST_SPENDER`) the spender. Refuses a spender that is also the signer, guardian or owner. |

The types the app signs:

```
Spend(address from,uint256 amount,bytes32 what,uint256 nonce,uint64 deadline)      what = keccak256(item id)
Transfer(address from,address to,uint256 amount,uint256 nonce,uint64 deadline)
```

Shared vectors (chain 10143, token `0x5FbDB2315678afecb367f032d93F642f64180aa3`, key 1, deadline 1767225600), held by
`test_sharedVectors` and `test_signaturesTheAppMakesAreTaken`, and by the relay's and the app's tests:

- domain `0xa420ebacf65921e8ce726e65d5db62e138bff47b458ab0679f377e72abacc0b8`
- spend of 250 for `keccak256("shop:frame-galaxy")`, nonce 0: digest `0x3865ab0cd6b6225d6debdf3a62b19e0bc7dc5da6fb8d45095f87f6677f095547`
- send of 100 to key 2's `0x2B5A…D6cF`, nonce 1: digest `0xe586be3a60cd8d497f4a8fb3beb8ee79098281b98519b86d07d206e72faa7219`
- bridge v2 voucher (as v1's vector, at bridge `0x5FbD…0aa3`): digest `0x53f1c9f7abc760d57bcfdf1650baf8eb284092b8ce0c26ae38b4395c4038e7ca`

Gas (`forge test --gas-report`): `spendWithSig` 54k typically, 72k at most; `transferWithSig` 57k–89k; a claim as v1's.
The deploy is about 4.4M gas (an Anvil run of the script). Deployed to Monad testnet 2026-12-10 at `0x012a2b1770c26b3134190013f3326D9935745407` (3,296,482 gas; Sourcify exact match; `deployments/monad-testnet.json`, `names`).

## What the 2026-12-08 review changed

The first testnet deployment was replaced the same day, after a review of the contracts and the relay:

- **One minter, and a week's notice for a new one.** The token had an admin who could grant `MINTER_ROLE` to anyone,
  itself included, and mint the cap at once. Now the token has a single `minter`. The owner names the first one at
  once; every later one is announced on the chain (`MinterProposed`) and takes effect only after `MINTER_DELAY` (7
  days), even when the minter was taken away in between. Taking the minter away is at once, since it only stops
  minting.
- **No permits.** EIP-2612 let a signed message move tokens. Nothing in Uplink needs it, and a page asking a wallet to
  sign one is a common way tokens are stolen.
- **A mint budget, not a UTC day.** A fixed day let a stolen signer key mint two days' caps in a second either side of
  midnight. The budget refills at `dailyMintCap` a day and never holds more than one cap. `setLimits` counts the budget
  at the old rate up to the change, so raising the cap fills it no faster.
- **`statusOf(id)`** says whether a voucher is open, claimed or cancelled. The relay gives Stardust back only for one
  cancelled, or still open at a finalized block after its deadline. `isUsed(id)` stays, as `statusOf(id) != OPEN`.
- **`Claimed` before the mint** (one transaction either way), and the owner can't give ownership up on either contract.

## Roles

| Role | Held by | Can |
| --- | --- | --- |
| Token owner (`Ownable2Step`) | a multisig (testnet: the deploying Mac's key) | name the minter (the first at once, any later one after 7 days), take it away at once; never give ownership up |
| Minter | the bridge, and nothing else | mint, never past the cap |
| Bridge owner (`Ownable2Step`) | the same multisig | change the signer, the guardian and the limits (the daily cap never past `hardDailyCap`); unpause; cancel a voucher; never give ownership up |
| Guardian | the relay's guardian key, a hot key of its own | pause, and nothing else |
| Signer | the relay's voucher key (testnet: a file on the relay; mainnet: a KMS, HSM or a small signing service) | sign vouchers; cancel one it issued |

**The watcher is the relay.** It reads every `Claimed` event and compares it with the vouchers it issued. On a claim it
never signed it stops its own bridge at once (no withdrawals, no reading of the chain) until someone puts a
`stardust-resume` file in its data folder, and pauses the contract with the guardian key (`GHOST_STARDUST_GUARDIAN_KEY_FILE`).
A stolen signer key can therefore mint at most what the budget holds (one day's cap) before the bridge stops.

## Deployed

| Chain | Token | Bridge | From block |
| --- | --- | --- | --- |
| Monad testnet (10143) | `0x8df96Ad3F991B50A23D94b5ab51ed87a266b5adB` | `0x930E25719b31b4FF3f3F6169518409bfd3Fe2693` | 86469255 |

The contracts in `src/` are ahead of what is deployed since 2026-12-11: the audit of that day (waits for a new signer,
raised limits and a raised fee, proposals that lapse after 30 days, receipts that name their post, and more; see
`test/Audit20261211.t.sol`) reaches the chain only with new deployments. `StardustBridgeV2`, `CirclePass`, `StardustV2` and
`UplinkNames` each changed.

The CirclePass (paid circles) is at `0xA42dd249d9744c80C6354B27045BBae2b0662Cb5` on the testnet, from block 86751123, deployed 9 December 2026 by
`script/DeployCirclePass.s.sol` and verified on Sourcify (exact match); its admin and treasury are the token's owner.

Deployed 8 December 2026 by `script/Deploy.s.sol`, both verified on Sourcify (exact match). The transactions, roles,
limits and the two earlier deployments it replaced (both bridges paused) are in
[deployments/monad-testnet.json](deployments/monad-testnet.json).

These testnet contracts were compiled when the files' SPDX line said `AGPL-3.0-only`; the files say `MIT` since
2026-12-10, so a build from this source matches them on Sourcify partially (the same code; only the metadata hash at
the end differs). Sourcify keeps the exact sources they were deployed from.

The keys are on the deploying Mac, in `~/.config/uplink/stardust/` (mode 700):

- `mnemonic.txt`, a 24-word phrase also kept on paper: index 0 owns the token and the bridge, and index 3 is the check
  tool's test wallet. No relay holds it.
- `signer.key` and `guardian.key`: random keys of their own, not derived from the phrase, so a relay that holds them
  holds nothing that leads to the owner. `setSigner` and `setGuardian` replace them without a new deployment.

Mainnet's owner is a Safe, not a phrase on a computer; the treasury is an address of its own; and the relay spends with
one key and registers names with another (Matt, 2026-12-11). The V2, names and CirclePass scripts refuse anything else on
chain 143.

Measured on Monad's testnet, which bills the whole gas limit: deploying both and naming the minter 3.15M gas, a claim
146k (a new holder), `sendToApp` 49k.

## Deploying

```sh
STARDUST_ADMIN=0x… STARDUST_SIGNER=0x… STARDUST_GUARDIAN=0x… \
forge script script/Deploy.s.sol --rpc-url https://testnet-rpc.monad.xyz \
  --mnemonics ~/.config/uplink/stardust/mnemonic.txt --mnemonic-indexes 0 --sender <index 0's address> --broadcast --slow
```

It deploys both, names the bridge the token's minter where the sender is the owner, and checks what it deployed. The
steps, in this order, on Monad's testnet (chain 10143) first:

1. **`Stardust(name, symbol, cap, owner)`**: the name and symbol chosen then, `cap` 1,000,000,000 × 10^18, `owner` the
   multisig.
2. **`StardustBridge(token, signer, guardian, owner, maxPerClaim, dailyMintCap, hardDailyCap)`**: `owner` the multisig;
   proposed limits 50,000, 500,000 and 5,000,000 Stardust (each × 10^18), with mainnet starting at a daily cap of
   100,000.
3. **The owner names the bridge the minter**: `token.setMinter(bridge)`, at once since it is the first.
4. **Check**: `dart run tool/stardust_check.dart` in uplink-relay, against the two addresses. It checks the signer and
   guardian, a claim, the same voucher refused, a deposit credited once, an unknown code kept aside, a cancel, a lapse
   given back, and the alarm on a claim the relay never signed, which must stop the relay and pause the contract.
5. **Write the two addresses in**: `StardustChain` in `lib/stardust/stardust_chain.dart`, and the relay's settings
   (`GHOST_STARDUST_TOKEN`, `_BRIDGE`, `_FROM_BLOCK`, `_SIGNER_KEY_FILE`, `_GUARDIAN_KEY_FILE`).

The contracts are plain ERC-20 and EIP-712 and deploy unchanged on any EVM chain (Base being the fallback).

## UplinkNames: usernames as records (2026-12-10)

A username's hash (`sha256("ghost-name v1|<name>")`, the relay's) mapped to the identity's P-256 key, changed only with
that key's own signature, checked with Monad's P256VERIFY precompile (0x100) through OpenZeppelin's `P256`. The relay's
payer key is the registrar, sending claims (a name held 7 days) and moves (the app's `ghost-move v1` statement). Anyone
may send a holder's signed release. The owner can take a name back only 7 days after announcing it on the chain. The
design is in [docs/onchain_usernames.md](../../docs/onchain_usernames.md).

| File | What |
| --- | --- |
| `src/UplinkNames.sol` | `claim`, `release`, `move`, `holderOf`, `nameOf`, `nonceOf`, `retired`, `announceRevoke`/`revoke`; registrar, guardian and pause as Stardust v2's. |
| `test/UplinkNames.t.sol` | 38 tests. Moves are held to `test/vectors/move_v1.json` (the app's); claims and releases to `test/vectors/name_chain_v1.json`. |
| `script/DeployNames.s.sol` | Deploys it and names the registrar (`NAMES_OWNER`, `NAMES_GUARDIAN`, `NAMES_REGISTRAR`). |

What a claim or release signs (SHA-256 of these bytes, P-256, either `s`):

```
"ghost-name-chain v1\n" ‖ chainId (32) ‖ contract (20) ‖ op (1: claim, 2: release) ‖ nameKey (32) ‖ key (33, compressed) ‖ nonce (8) ‖ deadline (8)
```
