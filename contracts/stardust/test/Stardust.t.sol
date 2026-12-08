// SPDX-License-Identifier: AGPL-3.0-only
pragma solidity ^0.8.24;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {ERC20Capped} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Capped.sol";

import {Stardust} from "../src/Stardust.sol";
import {TestBase} from "./Vm.sol";

/// @notice The token: only the minter mints, never past the cap; `sendToApp` burns whole Stardust from the caller's
/// own balance and says so; permits sign as EIP-2612 says.
contract StardustTest is TestBase {
    uint256 internal constant ONE = 1e18;
    uint256 internal constant CAP = 1_000_000_000 * ONE;

    address internal constant ADMIN = address(0xAD);
    address internal constant MINTER = address(0xB1);
    address internal constant ALICE = address(0xA1);

    Stardust internal token;

    function setUp() public {
        token = new Stardust("Stardust", "SDUST", CAP, ADMIN);
        bytes32 role = token.MINTER_ROLE();
        vm.prank(ADMIN);
        token.grantRole(role, MINTER);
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
        assertEq(token.MINTER_ROLE(), keccak256("MINTER_ROLE"), "role");
        assertTrue(token.hasRole(token.DEFAULT_ADMIN_ROLE(), ADMIN), "the admin is the admin");
        assertTrue(!token.hasRole(token.DEFAULT_ADMIN_ROLE(), address(this)), "the deployer is not");
    }

    function test_constructorRefusesNoAdminAndNoCap() public {
        vm.expectRevert(Stardust.NoAdmin.selector);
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
        bytes32 role = token.MINTER_ROLE();
        vm.expectRevert(abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, ALICE, role));
        vm.prank(ALICE);
        token.mint(ALICE, ONE);

        // Not the admin either: the admin grants the role, it doesn't hold it.
        vm.expectRevert(abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, ADMIN, role));
        vm.prank(ADMIN);
        token.mint(ADMIN, ONE);
    }

    function test_theAdminTakesTheRoleBack() public {
        bytes32 role = token.MINTER_ROLE();
        vm.prank(ADMIN);
        token.revokeRole(role, MINTER);
        vm.expectRevert(abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, MINTER, role));
        vm.prank(MINTER);
        token.mint(ALICE, ONE);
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

    // --- permits ---------------------------------------------------------------------------------------------------

    function test_permit() public {
        uint256 key = 0xA11CE;
        address holder = vm.addr(key);
        uint256 deadline = block.timestamp + 1 hours;
        bytes32 structHash = keccak256(
            abi.encode(
                keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"),
                holder,
                ALICE,
                5 * ONE,
                token.nonces(holder),
                deadline
            )
        );
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, keccak256(abi.encodePacked(hex"1901", token.DOMAIN_SEPARATOR(), structHash)));
        token.permit(holder, ALICE, 5 * ONE, deadline, v, r, s);
        assertEq(token.allowance(holder, ALICE), 5 * ONE, "allowance");
        assertEq(token.nonces(holder), 1, "nonce used");
    }
}
