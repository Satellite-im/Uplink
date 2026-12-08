// SPDX-License-Identifier: AGPL-3.0-only
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {ERC20Capped} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Capped.sol";

import {Stardust} from "../src/Stardust.sol";
import {TestBase} from "./Vm.sol";

/// @notice The token: only the minter mints, never past the cap; a new minter only after a week's notice;
/// `sendToApp` burns whole Stardust from the caller's own balance and says so; no permits.
contract StardustTest is TestBase {
    uint256 internal constant ONE = 1e18;
    uint256 internal constant CAP = 1_000_000_000 * ONE;

    address internal constant ADMIN = address(0xAD);
    address internal constant MINTER = address(0xB1);
    address internal constant ALICE = address(0xA1);

    Stardust internal token;

    function setUp() public {
        token = new Stardust("Stardust", "SDUST", CAP, ADMIN);
        vm.prank(ADMIN);
        token.setMinter(MINTER);
    }

    function _mint(address to, uint256 amount) internal {
        vm.prank(MINTER);
        token.mint(to, amount);
    }

    // --- what it is ------------------------------------------------------------------------------------------------

    function test_nameSymbolDecimalsCap() public view {
        assertEq(token.name(), "Stardust", "name");
        assertEq(token.symbol(), "SDUST", "symbol");
        assertEq(token.decimals(), 18, "decimals");
        assertEq(token.cap(), CAP, "cap");
        assertEq(token.totalSupply(), 0, "nothing at first");
        assertEq(token.owner(), ADMIN, "the owner is the admin");
        assertEq(token.minter(), MINTER, "the first minter at once");
        assertEq(token.MINTER_DELAY(), 7 days, "a week's notice");
    }

    function test_constructorRefusesNoAdminAndNoCap() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        new Stardust("Stardust", "SDUST", CAP, address(0));
        vm.expectRevert(abi.encodeWithSelector(ERC20Capped.ERC20InvalidCap.selector, 0));
        new Stardust("Stardust", "SDUST", 0, ADMIN);
    }

    // --- minting ---------------------------------------------------------------------------------------------------

    function test_minterMints() public {
        _mint(ALICE, 1000 * ONE);
        assertEq(token.balanceOf(ALICE), 1000 * ONE, "balance");
        assertEq(token.totalSupply(), 1000 * ONE, "supply");
    }

    function test_onlyTheMinterMints() public {
        vm.expectRevert(abi.encodeWithSelector(Stardust.NotMinter.selector, ALICE));
        vm.prank(ALICE);
        token.mint(ALICE, ONE);

        // Not the owner either: the owner names the minter, it isn't one.
        vm.expectRevert(abi.encodeWithSelector(Stardust.NotMinter.selector, ADMIN));
        vm.prank(ADMIN);
        token.mint(ADMIN, ONE);
    }

    function test_nobodyMintsBeforeTheMinterIsNamed() public {
        Stardust fresh = new Stardust("Stardust", "SDUST", CAP, ADMIN);
        assertEq(fresh.minter(), address(0), "no minter at first");
        vm.expectRevert(abi.encodeWithSelector(Stardust.NotMinter.selector, address(0)));
        vm.prank(address(0));
        fresh.mint(ALICE, ONE);
    }

    function test_aNewMinterWaitsAWeekAndTheOldMintsMeanwhile() public {
        address next = address(0xB2);
        vm.prank(ADMIN);
        token.setMinter(next);
        assertEq(token.minter(), MINTER, "still the old one");
        assertEq(token.pendingMinter(), next, "proposed");
        uint256 at = block.timestamp + 7 days;
        assertEq(token.pendingMinterAt(), at, "after a week");

        vm.expectRevert(abi.encodeWithSelector(Stardust.MinterNotReady.selector, next, at));
        token.acceptMinter();
        vm.expectRevert(abi.encodeWithSelector(Stardust.NotMinter.selector, next));
        vm.prank(next);
        token.mint(ALICE, ONE);
        _mint(ALICE, ONE);

        vm.warp(at - 1);
        vm.expectRevert(abi.encodeWithSelector(Stardust.MinterNotReady.selector, next, at));
        token.acceptMinter();

        vm.warp(at);
        vm.prank(ALICE); // anyone may make it so, once the week is over
        token.acceptMinter();
        assertEq(token.minter(), next, "the new one");
        assertEq(token.pendingMinter(), address(0), "nothing pending");
        vm.expectRevert(abi.encodeWithSelector(Stardust.NotMinter.selector, MINTER));
        vm.prank(MINTER);
        token.mint(ALICE, ONE);
        vm.prank(next);
        token.mint(ALICE, ONE);
        assertEq(token.balanceOf(ALICE), 2 * ONE, "one from each");
    }

    function test_theOwnerCanNotMintAtOnce() public {
        // The 2026-12-08 audit's case: the owner's key alone names itself minter and mints the cap. It must wait a
        // week, on the chain where anyone can see it coming.
        vm.prank(ADMIN);
        token.setMinter(ADMIN);
        vm.expectRevert(abi.encodeWithSelector(Stardust.NotMinter.selector, ADMIN));
        vm.prank(ADMIN);
        token.mint(ADMIN, CAP);
        vm.expectRevert(abi.encodeWithSelector(Stardust.MinterNotReady.selector, ADMIN, block.timestamp + 7 days));
        token.acceptMinter();
    }

    function test_takingTheMinterAwayIsAtOnceAndCancelsAProposal() public {
        vm.prank(ADMIN);
        token.setMinter(address(0xB2));
        vm.prank(ADMIN);
        token.setMinter(address(0));
        assertEq(token.minter(), address(0), "nobody mints");
        assertEq(token.pendingMinter(), address(0), "the proposal is gone");
        vm.expectRevert(abi.encodeWithSelector(Stardust.NotMinter.selector, MINTER));
        vm.prank(MINTER);
        token.mint(ALICE, ONE);
        vm.warp(block.timestamp + 8 days);
        vm.expectRevert(abi.encodeWithSelector(Stardust.MinterNotReady.selector, address(0), 0));
        token.acceptMinter();
    }

    function test_takingTheMinterAwayDoesNotSkipTheWait() public {
        // Taking the minter away is at once, and there is then none; naming the owner after that must still wait the
        // week, or the two steps together would be the instant mint the delay is there to stop.
        vm.prank(ADMIN);
        token.setMinter(address(0));
        vm.prank(ADMIN);
        token.setMinter(ADMIN);
        assertEq(token.minter(), address(0), "still nobody");
        assertEq(token.pendingMinter(), ADMIN, "proposed");
        vm.expectRevert(abi.encodeWithSelector(Stardust.NotMinter.selector, ADMIN));
        vm.prank(ADMIN);
        token.mint(ADMIN, CAP);
        vm.warp(block.timestamp + 7 days);
        token.acceptMinter();
        assertEq(token.minter(), ADMIN, "after the week");
    }

    function test_onlyTheFirstNamingIsAtOnce() public {
        Stardust fresh = new Stardust("Stardust", "SDUST", CAP, ADMIN);
        assertTrue(!fresh.minterNamed(), "none yet");
        vm.prank(ADMIN);
        fresh.setMinter(MINTER);
        assertEq(fresh.minter(), MINTER, "the first at once");
        assertTrue(fresh.minterNamed(), "named");
    }

    function test_onlyTheOwnerNamesTheMinterAndOwnershipIsNeverGivenUp() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, ALICE));
        vm.prank(ALICE);
        token.setMinter(ALICE);
        vm.expectRevert(Stardust.OwnerRequired.selector);
        vm.prank(ADMIN);
        token.renounceOwnership();
        // Two steps: the new owner must accept.
        vm.prank(ADMIN);
        token.transferOwnership(ALICE);
        assertEq(token.owner(), ADMIN, "not yet");
        vm.prank(ALICE);
        token.acceptOwnership();
        assertEq(token.owner(), ALICE, "accepted");
    }

    function test_neverPastTheCap() public {
        _mint(ALICE, CAP);
        vm.expectRevert(abi.encodeWithSelector(ERC20Capped.ERC20ExceededCap.selector, CAP + 1, CAP));
        vm.prank(MINTER);
        token.mint(ALICE, 1);
    }

    function test_theCapCountsWhatIsOutstanding() public {
        _mint(ALICE, CAP);
        vm.prank(ALICE);
        token.sendToApp(bytes32(uint256(1)), 10 * ONE);
        _mint(ALICE, 10 * ONE);
        assertEq(token.totalSupply(), CAP, "burned tokens make room again");
    }

    // --- sendToApp -------------------------------------------------------------------------------------------------

    function test_sendToAppBurnsAndSaysSo() public {
        _mint(ALICE, 1000 * ONE);
        bytes32 code = keccak256("a deposit code");
        vm.expectEmit(true, true, false, true, address(token));
        emit Stardust.SentToApp(ALICE, code, 250 * ONE);
        vm.prank(ALICE);
        token.sendToApp(code, 250 * ONE);
        assertEq(token.balanceOf(ALICE), 750 * ONE, "balance");
        assertEq(token.totalSupply(), 750 * ONE, "burned, not moved");
    }

    function test_sendToAppNeedsNoAllowance() public {
        _mint(ALICE, ONE);
        assertEq(token.allowance(ALICE, address(token)), 0, "nothing approved");
        vm.prank(ALICE);
        token.sendToApp(bytes32(0), ONE);
        assertEq(token.balanceOf(ALICE), 0, "burned all the same");
    }

    function test_sendToAppTakesWholeStardustOnly() public {
        _mint(ALICE, 10 * ONE);
        vm.expectRevert(abi.encodeWithSelector(Stardust.NotWholeStardust.selector, ONE + ONE / 2));
        vm.prank(ALICE);
        token.sendToApp(bytes32(0), ONE + ONE / 2);

        vm.expectRevert(abi.encodeWithSelector(Stardust.NotWholeStardust.selector, 1));
        vm.prank(ALICE);
        token.sendToApp(bytes32(0), 1);

        vm.expectRevert(Stardust.NothingSent.selector);
        vm.prank(ALICE);
        token.sendToApp(bytes32(0), 0);

        assertEq(token.balanceOf(ALICE), 10 * ONE, "nothing burned");
    }

    function test_sendToAppBurnsOnlyTheCallersOwn() public {
        _mint(ALICE, ONE);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, address(this), 0, ONE));
        token.sendToApp(bytes32(0), ONE);

        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, ALICE, ONE, 2 * ONE));
        vm.prank(ALICE);
        token.sendToApp(bytes32(0), 2 * ONE);
    }

    // --- no permits --------------------------------------------------------------------------------------------------

    function test_noPermits() public {
        // EIP-2612's permit(address,address,uint256,uint256,uint8,bytes32,bytes32): a signature a page could ask for
        // that moves tokens without a transaction. Not here.
        (bool ok,) = address(token).call(abi.encodeWithSelector(bytes4(keccak256("permit(address,address,uint256,uint256,uint8,bytes32,bytes32)")), ALICE, ADMIN, ONE, block.timestamp, uint8(27), bytes32(0), bytes32(0)));
        assertTrue(!ok, "no permit function");
        (ok,) = address(token).call(abi.encodeWithSelector(bytes4(keccak256("DOMAIN_SEPARATOR()"))));
        assertTrue(!ok, "no permit domain");
    }
}
