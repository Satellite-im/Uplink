// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {UplinkNames} from "../src/UplinkNames.sol";

/// @notice The few Foundry cheatcodes the deploy uses (forge-std is not vendored, as in test/Vm.sol).
interface NamesScriptVm {
    function envAddress(string calldata name) external view returns (address);
    function startBroadcast() external;
    function stopBroadcast() external;
}

/// @notice Deploys UplinkNames, usernames as records (docs/onchain_usernames.md), and, sent by its owner, names the
/// relay's payer key its registrar.
///
///   NAMES_OWNER=0x… NAMES_GUARDIAN=0x… NAMES_REGISTRAR=0x… \
///   forge script script/DeployNames.s.sol --rpc-url https://testnet-rpc.monad.xyz \
///     --mnemonics ~/.config/uplink/stardust/mnemonic.txt --mnemonic-indexes 0 --sender <NAMES_OWNER> --broadcast
///
/// Refuses any two roles that are one key. On Monad's mainnet (143) the owner must be a contract (a Safe), and
/// STARDUST_SPENDER=0x… is asked for too: the registrar must be another key (the relay's GHOST_NAMES_REGISTRAR_KEY_FILE). Then put the address in deployments/monad-testnet.json
/// (`names`), the relay's GHOST_NAMES_CHAIN_CONTRACT and the app's OwnChain.names.
contract DeployNames {
    NamesScriptVm internal constant vm = NamesScriptVm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    error Mismatch(string what);

    function run() external returns (UplinkNames names) {
        address owner = vm.envAddress("NAMES_OWNER");
        address guardian = vm.envAddress("NAMES_GUARDIAN");
        address registrar = vm.envAddress("NAMES_REGISTRAR");
        if (registrar == owner || registrar == guardian || owner == guardian) revert Mismatch("each role is a key of its own");
        if (block.chainid == 143 && owner.code.length == 0) revert Mismatch("mainnet's owner is a multisig");
        // One relay key for spending and another for names (Matt, 2026-12-11; audit M3): STARDUST_SPENDER is the first.
        if (block.chainid == 143 && registrar == vm.envAddress("STARDUST_SPENDER")) revert Mismatch("mainnet's registrar is not the spender");

        // Sent by the owner (testnet), the registrar is named here; a multisig names it itself afterwards.
        vm.startBroadcast();
        names = new UplinkNames(owner, guardian);
        if (owner == msg.sender) names.setRegistrar(registrar);
        vm.stopBroadcast();

        if (names.owner() != owner) revert Mismatch("owner");
        if (names.guardian() != guardian) revert Mismatch("guardian");
        if (owner == msg.sender && names.registrar() != registrar) revert Mismatch("registrar");
    }
}
