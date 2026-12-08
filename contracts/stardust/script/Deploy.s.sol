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

/// @notice Deploys the token and the bridge, and makes the bridge the token's minter when the account sending them is
/// the owner (testnet). With a multisig as owner (mainnet) `setMinter(bridge)` is the multisig's to send afterwards.
///
///   STARDUST_ADMIN=0x… STARDUST_SIGNER=0x… STARDUST_GUARDIAN=0x… \
///   forge script script/Deploy.s.sol --rpc-url https://testnet-rpc.monad.xyz \
///     --mnemonics ~/.config/uplink/stardust/mnemonic.txt --mnemonic-indexes 0 --sender 0x… --broadcast
///
/// Optional: STARDUST_NAME, STARDUST_SYMBOL, STARDUST_CAP, STARDUST_MAX_PER_CLAIM, STARDUST_DAILY_CAP,
/// STARDUST_HARD_DAILY_CAP, all in whole Stardust (the contracts take them × 10^18; a number that looks multiplied
/// already is refused).
contract Deploy {
    ScriptVm internal constant vm = ScriptVm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    error Mismatch(string what);
    error NotWholeStardust(string what);

    function run() external returns (Stardust token, StardustBridge bridge) {
        address admin = vm.envAddress("STARDUST_ADMIN");
        address signer = vm.envAddress("STARDUST_SIGNER");
        address guardian = vm.envAddress("STARDUST_GUARDIAN");
        string memory name = vm.envOr("STARDUST_NAME", string("Stardust"));
        string memory symbol = vm.envOr("STARDUST_SYMBOL", string("SDUST"));
        uint256 whole = 1e18;
        uint256 cap = _whole("STARDUST_CAP", 1_000_000_000) * whole;
        uint256 maxPerClaim = _whole("STARDUST_MAX_PER_CLAIM", 50_000) * whole;
        uint256 dailyCap = _whole("STARDUST_DAILY_CAP", 500_000) * whole;
        uint256 hardDailyCap = _whole("STARDUST_HARD_DAILY_CAP", 5_000_000) * whole;
        if (!(maxPerClaim <= dailyCap && dailyCap <= hardDailyCap && hardDailyCap <= cap)) revert Mismatch("order of limits");

        vm.startBroadcast();
        token = new Stardust(name, symbol, cap, admin);
        bridge = new StardustBridge(token, signer, guardian, admin, maxPerClaim, dailyCap, hardDailyCap);
        if (admin == msg.sender) token.setMinter(address(bridge));
        vm.stopBroadcast();

        if (token.cap() != cap) revert Mismatch("cap");
        if (address(bridge.token()) != address(token)) revert Mismatch("token");
        if (bridge.signer() != signer) revert Mismatch("signer");
        if (bridge.guardian() != guardian) revert Mismatch("guardian");
        if (bridge.owner() != admin) revert Mismatch("owner");
        if (token.owner() != admin) revert Mismatch("token owner");
        if (bridge.maxPerClaim() != maxPerClaim || bridge.dailyMintCap() != dailyCap) revert Mismatch("limits");
        if (bridge.hardDailyCap() != hardDailyCap) revert Mismatch("hard daily cap");
        if (bridge.mintable() != dailyCap) revert Mismatch("budget");
        if (admin == msg.sender && token.minter() != address(bridge)) revert Mismatch("minter");
    }

    /// @dev A count of whole Stardust from the environment: under a trillion, so one given in the token's units
    /// (× 10^18 already) is caught rather than multiplied again into a ceiling that bounds nothing.
    function _whole(string memory name, uint256 otherwise) private view returns (uint256 n) {
        n = vm.envOr(name, otherwise);
        if (n == 0 || n >= 1e12) revert NotWholeStardust(name);
    }
}
