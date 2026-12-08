// SPDX-License-Identifier: AGPL-3.0-only
pragma solidity ^0.8.24;

import {Stardust} from "../src/Stardust.sol";
import {StardustBridge} from "../src/StardustBridge.sol";

/// @notice The few Foundry cheatcodes the deploy uses (forge-std is not vendored, as in test/Vm.sol).
interface ScriptVm {
    function envAddress(string calldata name) external view returns (address);
    function envOr(string calldata name, uint256 defaultValue) external view returns (uint256);
    function envOr(string calldata name, string calldata defaultValue) external view returns (string memory);
    function startBroadcast() external;
    function stopBroadcast() external;
}

/// @notice Deploys the token and the bridge, and grants the bridge MINTER_ROLE when the account sending them is the
/// token's admin (testnet). With a multisig as admin (mainnet) the grant is the multisig's to send afterwards.
///
///   STARDUST_ADMIN=0x… STARDUST_SIGNER=0x… STARDUST_GUARDIAN=0x… \
///   forge script script/Deploy.s.sol --rpc-url https://testnet-rpc.monad.xyz \
///     --mnemonics ~/.config/uplink/stardust/mnemonic.txt --mnemonic-indexes 0 --sender 0x… --broadcast
///
/// Optional: STARDUST_NAME, STARDUST_SYMBOL, STARDUST_CAP, STARDUST_MAX_PER_CLAIM, STARDUST_DAILY_CAP,
/// STARDUST_HARD_DAILY_CAP, all in whole Stardust (the contracts take them × 10^18).
contract Deploy {
    ScriptVm internal constant vm = ScriptVm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    error Mismatch(string what);

    function run() external returns (Stardust token, StardustBridge bridge) {
        address admin = vm.envAddress("STARDUST_ADMIN");
        address signer = vm.envAddress("STARDUST_SIGNER");
        address guardian = vm.envAddress("STARDUST_GUARDIAN");
        string memory name = vm.envOr("STARDUST_NAME", string("Stardust"));
        string memory symbol = vm.envOr("STARDUST_SYMBOL", string("SDUST"));
        uint256 whole = 1e18;
        uint256 cap = vm.envOr("STARDUST_CAP", uint256(1_000_000_000)) * whole;
        uint256 maxPerClaim = vm.envOr("STARDUST_MAX_PER_CLAIM", uint256(50_000)) * whole;
        uint256 dailyCap = vm.envOr("STARDUST_DAILY_CAP", uint256(500_000)) * whole;
        uint256 hardDailyCap = vm.envOr("STARDUST_HARD_DAILY_CAP", uint256(5_000_000)) * whole;

        vm.startBroadcast();
        token = new Stardust(name, symbol, cap, admin);
        bridge = new StardustBridge(token, signer, guardian, admin, maxPerClaim, dailyCap, hardDailyCap);
        if (admin == msg.sender) token.grantRole(token.MINTER_ROLE(), address(bridge));
        vm.stopBroadcast();

        if (token.cap() != cap) revert Mismatch("cap");
        if (address(bridge.token()) != address(token)) revert Mismatch("token");
        if (bridge.signer() != signer) revert Mismatch("signer");
        if (bridge.guardian() != guardian) revert Mismatch("guardian");
        if (bridge.owner() != admin) revert Mismatch("owner");
        if (bridge.maxPerClaim() != maxPerClaim || bridge.dailyMintCap() != dailyCap) revert Mismatch("limits");
        if (admin == msg.sender && !token.hasRole(token.MINTER_ROLE(), address(bridge))) revert Mismatch("minter");
    }
}
