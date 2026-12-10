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
/// Refuses a registrar that is the owner or the guardian. Then put the address in deployments/monad-testnet.json
/// (`names`), the relay's GHOST_NAMES_CHAIN_CONTRACT and the app's OwnChain.names.
contract DeployNames {
    NamesScriptVm internal constant vm = NamesScriptVm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    error Mismatch(string what);

    function run() external returns (UplinkNames names) {
        address owner = vm.envAddress("NAMES_OWNER");
        address guardian = vm.envAddress("NAMES_GUARDIAN");
        address registrar = vm.envAddress("NAMES_REGISTRAR");
        if (registrar == owner || registrar == guardian) revert Mismatch("registrar is another role");

        vm.startBroadcast();
        names = new UplinkNames(owner, guardian);
        names.setRegistrar(registrar);
        vm.stopBroadcast();

        if (names.owner() != owner) revert Mismatch("owner");
        if (names.guardian() != guardian) revert Mismatch("guardian");
        if (names.registrar() != registrar) revert Mismatch("registrar");
    }
}
