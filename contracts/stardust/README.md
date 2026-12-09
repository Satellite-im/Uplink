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

The CirclePass (paid circles) is at `0xA42dd249d9744c80C6354B27045BBae2b0662Cb5` on the testnet, from block 86751123, deployed 9 December 2026 by
`script/DeployCirclePass.s.sol` and verified on Sourcify (exact match); its admin and treasury are the token's owner.

Deployed 8 December 2026 by `script/Deploy.s.sol`, both verified on Sourcify (exact match). The transactions, roles,
limits and the two earlier deployments it replaced (both bridges paused) are in
[deployments/monad-testnet.json](deployments/monad-testnet.json).

The keys are on the deploying Mac, in `~/.config/uplink/stardust/` (mode 700):

- `mnemonic.txt`, a 24-word phrase also kept on paper: index 0 owns the token and the bridge, and index 3 is the check
  tool's test wallet. No relay holds it.
- `signer.key` and `guardian.key`: random keys of their own, not derived from the phrase, so a relay that holds them
  holds nothing that leads to the owner. `setSigner` and `setGuardian` replace them without a new deployment.

Mainnet's owner should be a Safe or a hardware wallet, not a phrase on a computer.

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
