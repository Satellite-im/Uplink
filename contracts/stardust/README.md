# Stardust's contracts

The token and the bridge that let free Stardust leave the Uplink app as tokens and come back. The design, and why it
is built this way, is in [docs/stardust_token.md](../../docs/stardust_token.md).

> **Compiled, tested and on Monad's testnet; not audited.** `forge test` passes (35 tests, Foundry 1.10.1, solc 0.8.24,
> OpenZeppelin 5.1.0). Have them audited before mainnet. The testnet addresses are in `lib/stardust/stardust_chain.dart`;
> a relay uses them only with its `GHOST_STARDUST_*` settings.

| File | What |
| --- | --- |
| `src/Stardust.sol` | The token: ERC-20 with permits (EIP-2612), 18 decimals, capped, minted only by the bridge. `sendToApp(code, amount)` burns whole tokens for the app to credit. |
| `src/StardustBridge.sol` | Mints against the relay's EIP-712 vouchers: one claim per voucher id, before its deadline, within a per-claim limit and a daily cap. Pausable. |
| `test/Stardust.t.sol`, `test/StardustBridge.t.sol` | Foundry tests. |
| `test/Vm.sol` | The few Foundry cheatcodes the tests use, and their asserts (forge-std is not vendored). |
| `script/Deploy.s.sol` | Deploys both, grants the bridge its role, and checks them. |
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

Gas, on Ethereum's schedule (`forge test --gas-report`): a claim 88k typically and 159k at most (a new holder, the day's
first claim); `sendToApp` 24–36k. Monad charges for the gas limit a transaction sets, and prices cold storage its own
way: take the limits from a testnet run, not from these.

## Roles

| Role | Held by | Can |
| --- | --- | --- |
| Token admin (`DEFAULT_ADMIN_ROLE`) | a multisig | grant and take back `MINTER_ROLE` |
| Minter (`MINTER_ROLE`) | the bridge, and nothing else | mint, never past the cap |
| Bridge owner (`Ownable2Step`) | the same multisig | change the signer, the guardian and the limits (the daily cap never past `hardDailyCap`); unpause; cancel a voucher. It can not give ownership up. |
| Guardian | a hot key the watcher holds | pause, and nothing else |
| Signer | the relay's voucher key (testnet: the relay; mainnet: a KMS, HSM or a small signing service) | sign vouchers; cancel one it issued |

A **watcher** compares every `Claimed` event with the vouchers the relay issued, and pauses the bridge on any it never
did. A stolen signer key can then mint at most one day's cap before the bridge stops.

## Deployed

| Chain | Token | Bridge | From block |
| --- | --- | --- | --- |
| Monad testnet (10143) | `0xe91003a0DB71E25B705B2f97fDD03739B4C30ee6` | `0x76210Ae6b7b7527da46ec1211ef656bB95590203` | 86458635 |

Deployed 8 December 2026 by `script/Deploy.s.sol`, both verified on Sourcify (exact match). The transactions, roles and
limits are in [deployments/monad-testnet.json](deployments/monad-testnet.json). The keys are on the deploying Mac
(`~/.config/uplink/stardust/`, a 24-word phrase kept on paper too): index 0 the token's admin and bridge's owner, index 1
the voucher signer, index 2 the guardian. Mainnet's owner and guardian should be keys of their own (a Safe, a hardware
wallet); `setSigner` and `setGuardian` move them without a new deployment.

Measured on Monad's testnet, which bills the whole gas limit: deploying both and granting the role 3.55M gas, a claim
189k (a new holder, the day's first claim), `sendToApp` 49k.

## Deploying

```sh
STARDUST_ADMIN=0x… STARDUST_SIGNER=0x… STARDUST_GUARDIAN=0x… \
forge script script/Deploy.s.sol --rpc-url https://testnet-rpc.monad.xyz \
  --mnemonics ~/.config/uplink/stardust/mnemonic.txt --mnemonic-indexes 0 --sender <index 0's address> --broadcast --slow
```

It deploys both, grants the bridge `MINTER_ROLE` where the sender is the admin, and checks what it deployed. The steps,
in this order, on Monad's testnet (chain 10143) first:

1. **`Stardust(name, symbol, cap, admin)`**: the name and symbol chosen then, `cap` 1,000,000,000 × 10^18, `admin` the
   multisig.
2. **`StardustBridge(token, signer, guardian, owner, maxPerClaim, dailyMintCap, hardDailyCap)`**: `owner` the multisig;
   proposed limits 50,000, 500,000 and 5,000,000 Stardust (each × 10^18), with mainnet starting at a daily cap of
   100,000.
3. **The multisig grants the bridge `MINTER_ROLE`** on the token.
4. **Check**: `bridge.domainSeparator()` and `bridge.digest(v)` for a test voucher match what the relay computes for
   the same chain and address; one voucher claims; a second claim of it is refused.
5. **Write the two addresses in**: `StardustChain` in `lib/stardust/stardust_chain.dart`, and the relay's settings.
   Start the watcher.

The contracts are plain ERC-20 and EIP-712 and deploy unchanged on any EVM chain (Base being the fallback).
