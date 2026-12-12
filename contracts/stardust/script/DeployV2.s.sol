// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {StardustV2} from "../src/StardustV2.sol";
import {StardustBridgeV2} from "../src/StardustBridgeV2.sol";

/// @notice The few Foundry cheatcodes the deploy uses (forge-std is not vendored, as in test/Vm.sol).
interface ScriptVmV2 {
    function envAddress(string calldata name) external view returns (address);
    function envOr(string calldata name, uint256 defaultValue) external view returns (uint256);
    function envOr(string calldata name, string calldata defaultValue) external view returns (string memory);
    function startBroadcast() external;
    function stopBroadcast() external;
}

/// @notice Deploys Stardust v2 (the chain as the only ledger): the token and its bridge. When the account sending them
/// is the owner (testnet), it also makes the bridge the minter and the relay's payer key the spender, both at once as
/// first namings are. With a multisig as owner (mainnet), `setMinter(bridge)` and `setSpender(payer)` are its to send.
///
///   STARDUST_ADMIN=0x… STARDUST_SIGNER=0x… STARDUST_GUARDIAN=0x… STARDUST_SPENDER=0x… \
///   forge script script/DeployV2.s.sol --rpc-url https://testnet-rpc.monad.xyz \
///     --mnemonics ~/.config/uplink/stardust/mnemonic.txt --mnemonic-indexes 0 --sender 0x… --broadcast
///
/// STARDUST_SPENDER is the payer key's address (payer.key beside signer.key): it submits signed spends and sends, and
/// claims earnings' vouchers. Optional, in whole Stardust: STARDUST_NAME, STARDUST_SYMBOL, STARDUST_CAP,
/// STARDUST_MAX_PER_CLAIM, STARDUST_DAILY_CAP, STARDUST_HARD_DAILY_CAP.
contract DeployV2 {
    ScriptVmV2 internal constant vm = ScriptVmV2(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    error Mismatch(string what);
    error NotWholeStardust(string what);

    function run() external returns (StardustV2 token, StardustBridgeV2 bridge) {
        address admin = vm.envAddress("STARDUST_ADMIN");
        address signer = vm.envAddress("STARDUST_SIGNER");
        address guardian = vm.envAddress("STARDUST_GUARDIAN");
        address spender = vm.envAddress("STARDUST_SPENDER");
        string memory name = vm.envOr("STARDUST_NAME", string("Stardust"));
        string memory symbol = vm.envOr("STARDUST_SYMBOL", string("SDUST"));
        uint256 whole = 1e18;
        uint256 cap = _whole("STARDUST_CAP", 1_000_000_000) * whole;
        uint256 maxPerClaim = _whole("STARDUST_MAX_PER_CLAIM", 50_000) * whole;
        uint256 dailyCap = _whole("STARDUST_DAILY_CAP", 500_000) * whole;
        uint256 hardDailyCap = _whole("STARDUST_HARD_DAILY_CAP", 5_000_000) * whole;
        if (!(maxPerClaim <= dailyCap && dailyCap <= hardDailyCap && hardDailyCap <= cap)) revert Mismatch("order of limits");
        // The keys are four, each for one thing: the payer holding the signer's or the guardian's power too would
        // mean one stolen key did two jobs.
        if (spender == signer || spender == guardian || spender == admin) revert Mismatch("the spender is a key of its own");
        if (signer == guardian || signer == admin || guardian == admin) revert Mismatch("each role is a key of its own");
        // Monad's mainnet (143): the owner is a contract (a Safe), never a phrase on a computer (2026-12-11 audit, M3).
        if (block.chainid == 143 && admin.code.length == 0) revert Mismatch("mainnet's owner is a multisig");

        vm.startBroadcast();
        token = new StardustV2(name, symbol, cap, admin, guardian);
        bridge = new StardustBridgeV2(token, signer, guardian, admin, maxPerClaim, dailyCap, hardDailyCap);
        if (admin == msg.sender) {
            token.setMinter(address(bridge));
            token.setSpender(spender);
        }
        vm.stopBroadcast();

        if (token.cap() != cap) revert Mismatch("cap");
        if (token.owner() != admin) revert Mismatch("token owner");
        if (token.guardian() != guardian) revert Mismatch("token guardian");
        if (address(bridge.token()) != address(token)) revert Mismatch("token");
        if (bridge.signer() != signer) revert Mismatch("signer");
        if (bridge.guardian() != guardian) revert Mismatch("guardian");
        if (bridge.owner() != admin) revert Mismatch("owner");
        if (bridge.maxPerClaim() != maxPerClaim || bridge.dailyMintCap() != dailyCap) revert Mismatch("limits");
        if (bridge.hardDailyCap() != hardDailyCap) revert Mismatch("hard daily cap");
        if (bridge.mintable() != dailyCap) revert Mismatch("budget");
        if (admin == msg.sender && token.minter() != address(bridge)) revert Mismatch("minter");
        if (admin == msg.sender && token.spender() != spender) revert Mismatch("spender");
    }

    /// @dev A count of whole Stardust from the environment, under a trillion (one already × 10^18 is caught).
    function _whole(string memory name, uint256 otherwise) private view returns (uint256 n) {
        n = vm.envOr(name, otherwise);
        if (n == 0 || n >= 1e12) revert NotWholeStardust(name);
    }
}
