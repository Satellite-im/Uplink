// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {CirclePass} from "../src/CirclePass.sol";

/// @notice The few Foundry cheatcodes the deploy uses (forge-std is not vendored, as in test/Vm.sol).
interface PassScriptVm {
    function envAddress(string calldata name) external view returns (address);
    function envOr(string calldata name, uint256 defaultValue) external view returns (uint256);
    function startBroadcast() external;
    function stopBroadcast() external;
}

/// @notice Deploys the CirclePass that paid circles are paid through (docs/paid_circles.md), on the token already
/// deployed. Run on Monad's testnet 2026-12-09 (deployments/monad-testnet.json, circlePass).
///
///   CIRCLE_PASS_TOKEN=0x8df96Ad3F991B50A23D94b5ab51ed87a266b5adB CIRCLE_PASS_ADMIN=0x… CIRCLE_PASS_TREASURY=0x… \
///   forge script script/DeployCirclePass.s.sol --rpc-url https://testnet-rpc.monad.xyz \
///     --mnemonics ~/.config/uplink/stardust/mnemonic.txt --mnemonic-indexes 0 --sender 0x… --broadcast
///
/// Optional: CIRCLE_PASS_FEE_BPS, Uplink's share in hundredths of a percent (500, 5%, unless said; at most 1000).
/// Then set `OwnChain.circlePass` in lib/wallet/chains.dart to the address it prints.
contract DeployCirclePass {
    PassScriptVm internal constant vm = PassScriptVm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    error Mismatch(string what);

    function run() external returns (CirclePass pass) {
        address token = vm.envAddress("CIRCLE_PASS_TOKEN");
        address admin = vm.envAddress("CIRCLE_PASS_ADMIN");
        address treasury = vm.envAddress("CIRCLE_PASS_TREASURY");
        uint256 fee = vm.envOr("CIRCLE_PASS_FEE_BPS", uint256(500));
        if (fee > 1000) revert Mismatch("fee above 10%");
        if (block.chainid == 143 && admin.code.length == 0) revert Mismatch("mainnet's owner is a multisig");
        // The fees go somewhere the owner's power isn't (Matt, 2026-12-11; audit M3).
        if (block.chainid == 143 && treasury == admin) revert Mismatch("mainnet's treasury is an address of its own");

        vm.startBroadcast();
        pass = new CirclePass(IERC20(token), admin, treasury, uint16(fee));
        vm.stopBroadcast();

        if (address(pass.token()) != token) revert Mismatch("token");
        if (pass.owner() != admin) revert Mismatch("owner");
        if (pass.treasury() != treasury || pass.feeBps() != fee) revert Mismatch("fee");
    }
}
