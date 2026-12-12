// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {StardustV2} from "../src/StardustV2.sol";
import {StardustBridgeV2} from "../src/StardustBridgeV2.sol";
import {CirclePass} from "../src/CirclePass.sol";
import {UplinkNames} from "../src/UplinkNames.sol";
import {TestBase, Vm} from "./Vm.sol";

/// @notice What the fixes proposed by the audit of 2026-12-11 hold to (audits/contracts/2026-12-11/AUDIT.md): each
/// test is the audit's proof of concept turned round. Local chain only.
contract AuditFixesTest is TestBase {
    uint256 internal constant ONE = 1e18;
    uint256 internal constant NOON = 1_767_225_600 + 12 hours;

    address internal constant OWNER = address(0x0E);
    address internal constant GUARDIAN = address(0x6A);
    address internal constant PAYER = address(0x9A);
    address internal constant TREASURY = address(0x7A);
    address internal constant TRADER = address(0xC0);
    address internal constant THIEF = address(0xBAD);
    uint256 internal constant SIGNER_KEY = 0x5167;
    uint256 internal constant EVIL_KEY = 0xE711;
    uint256 internal constant ALICE_KEY = 0xA11CE;
    uint256 internal constant CAROL_KEY = 0xCA201;

    bytes32 internal constant TAG = keccak256("circle");
    bytes32 internal constant MEMBER = keccak256("alice in the circle");
    bytes32 internal constant POST = keccak256("a post");
    bytes32 internal constant MATT = 0x8447b2b98167f944b326bc5c66f58dd588f642cbd0ae02824c5b7f55d36bb9ee;
    bytes32 internal constant OTHER = 0x9375a1ef16684140f5fc616e6c1f99536c66e15867503a03fecd51cddcce117b;

    StardustV2 internal token;
    StardustBridgeV2 internal bridge;
    CirclePass internal pass;
    UplinkNames internal names;
    address internal alice;

    function setUp() public {
        vm.warp(NOON);
        alice = vm.addr(ALICE_KEY);
        token = new StardustV2("Stardust", "SDUST", 1_000_000_000 * ONE, OWNER, GUARDIAN);
        bridge = new StardustBridgeV2(token, vm.addr(SIGNER_KEY), GUARDIAN, OWNER, 50_000 * ONE, 500_000 * ONE, 5_000_000 * ONE);
        pass = new CirclePass(token, OWNER, TREASURY, 500);
        names = new UplinkNames(OWNER, GUARDIAN);
        vm.startPrank(OWNER);
        token.setMinter(address(bridge));
        token.setSpender(PAYER);
        names.setRegistrar(PAYER);
        vm.stopPrank();
    }

    // --- helpers ----------------------------------------------------------------------------------------------------

    function _mint(uint256 key, address to, uint256 amount, bytes32 id) internal {
        StardustBridgeV2.Voucher memory v = StardustBridgeV2.Voucher(to, amount, id, uint64(block.timestamp + 1 hours));
        (uint8 vv, bytes32 r, bytes32 s) = vm.sign(key, bridge.digest(v));
        bridge.claim(v, abi.encodePacked(r, s, vv));
    }

    function _receipt(uint256 key, uint32 epoch, uint256 total) internal view returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, pass.spendDigest(TRADER, TAG, MEMBER, epoch, total, POST));
        return abi.encodePacked(r, s, v);
    }

    function _key(uint256 secret) internal pure returns (bytes32 x, bytes32 y) {
        (uint256 px, uint256 py) = vm.publicKeyP256(secret);
        return (bytes32(px), bytes32(py));
    }

    function _prefix(bytes32 y) internal pure returns (uint8) {
        return uint256(y) & 1 == 1 ? 3 : 2;
    }

    function _id(uint256 secret) internal view returns (bytes16) {
        (bytes32 x, bytes32 y) = _key(secret);
        return names.idOf(_prefix(y), x);
    }

    function _claimBytes(uint256 secret, bytes32 nameKey, uint64 deadline) internal view returns (bytes memory) {
        (bytes32 x, bytes32 y) = _key(secret);
        return names.signedBytes(1, nameKey, _prefix(y), x, names.nonceOf(_id(secret)), deadline);
    }

    function _claim(uint256 secret, bytes32 nameKey) internal {
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = vm.signP256(secret, sha256(_claimBytes(secret, nameKey, deadline)));
        (bytes32 x, bytes32 y) = _key(secret);
        vm.prank(PAYER);
        names.claim(nameKey, x, y, deadline, r, s);
    }

    function _move(uint256 oldSecret, uint256 newSecret, uint64 tMs) internal returns (UplinkNames.Move memory m) {
        (bytes32 ox, bytes32 oy) = _key(oldSecret);
        (bytes32 nx, bytes32 ny) = _key(newSecret);
        m.o = _id(oldSecret);
        m.okX = ox;
        m.okY = oy;
        m.n = _id(newSecret);
        m.nkX = nx;
        m.nkY = ny;
        m.t = tMs;
        bytes memory signed = names.moveBytes(m);
        (m.soR, m.soS) = vm.signP256(oldSecret, sha256(signed));
        (m.snR, m.snS) = vm.signP256(newSecret, sha256(abi.encodePacked(signed, m.soR, m.soS)));
    }

    // --- M1 ----------------------------------------------------------------------------------------------------------

    function test_M1_aNewSignerAndHigherLimitsWaitAWeek() public {
        vm.startPrank(OWNER);
        bridge.setSigner(vm.addr(EVIL_KEY));
        bridge.setLimits(500_000 * ONE, 5_000_000 * ONE);
        vm.stopPrank();
        StardustBridgeV2.Voucher memory v = StardustBridgeV2.Voucher(THIEF, 50_000 * ONE, keccak256("a"), uint64(block.timestamp + 1 hours));
        (uint8 vv, bytes32 r, bytes32 s) = vm.sign(EVIL_KEY, bridge.digest(v));
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.WrongSigner.selector, vm.addr(EVIL_KEY)));
        bridge.claim(v, abi.encodePacked(r, s, vv));
        assertEq(bridge.dailyMintCap(), 500_000 * ONE, "the cap is as it was");
        vm.warp(NOON + 7 days - 1);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotReady.selector, NOON + 7 days));
        bridge.acceptSigner();
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotReady.selector, NOON + 7 days));
        bridge.acceptLimits();
        assertEq(token.totalSupply(), 0, "nothing minted in the week");
        // The real owner, seeing it proposed, takes it back: lower limits and no signer are at once.
        vm.startPrank(OWNER);
        bridge.setLimits(50_000 * ONE, 500_000 * ONE);
        bridge.setSigner(address(0));
        vm.stopPrank();
        vm.warp(NOON + 8 days);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotReady.selector, uint256(0)));
        bridge.acceptSigner();
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotReady.selector, uint256(0)));
        bridge.acceptLimits();
    }

    // --- L1 ----------------------------------------------------------------------------------------------------------

    function test_L1_aProposalLapses() public {
        vm.startPrank(OWNER);
        token.setMinter(address(0xBEEF));
        token.setSpender(address(0xBEEF));
        names.setRegistrar(address(0xBEEF));
        vm.stopPrank();
        vm.warp(NOON + 7 days + 30 days + 1);
        vm.expectRevert(abi.encodeWithSelector(StardustV2.RoleNotReady.selector, address(0xBEEF), NOON + 7 days));
        token.acceptMinter();
        vm.expectRevert(abi.encodeWithSelector(StardustV2.RoleNotReady.selector, address(0xBEEF), NOON + 7 days));
        token.acceptSpender();
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.RoleNotReady.selector, address(0xBEEF), NOON + 7 days));
        names.acceptRegistrar();
        // Inside the window it is taken, as before.
        vm.prank(OWNER);
        token.setMinter(address(0xBEEF));
        vm.warp(block.timestamp + 7 days + 30 days);
        token.acceptMinter();
        assertEq(token.minter(), address(0xBEEF), "taken inside the window");
    }

    // --- CirclePass --------------------------------------------------------------------------------------------------

    function test_L2_aTreasuryThatWouldStrandTheFeeIsRefused() public {
        vm.startPrank(OWNER);
        vm.expectRevert(CirclePass.BadPayee.selector);
        pass.setFee(500, address(pass));
        vm.expectRevert(CirclePass.BadPayee.selector);
        pass.setFee(500, address(token));
        vm.stopPrank();
    }

    function test_L3_aFeeRaisedWaitsANoticeAndALowerOneIsAtOnce() public {
        _mint(SIGNER_KEY, alice, 1_000 * ONE, keccak256("a"));
        vm.prank(TRADER);
        pass.setTerms(TAG, TRADER, 0, 0, 1 * ONE);
        vm.startPrank(alice);
        token.approve(address(pass), 100 * ONE);
        pass.deposit(TRADER, TAG, MEMBER, 100 * ONE);
        vm.stopPrank();
        bytes memory receipt = _receipt(ALICE_KEY, 0, 100 * ONE);
        vm.prank(OWNER);
        pass.setFee(1000, TREASURY);
        assertEq(uint256(pass.feeBps()), 500, "the raise waits");
        vm.expectRevert(abi.encodeWithSelector(CirclePass.TooSoon.selector, uint64(NOON + 7 days)));
        pass.acceptFee();
        pass.collect(TRADER, TAG, MEMBER, alice, 100 * ONE, POST, receipt);
        assertEq(token.balanceOf(TRADER), 95 * ONE, "collected at the fee the posts were made under");
        vm.warp(NOON + 7 days);
        pass.acceptFee();
        assertEq(uint256(pass.feeBps()), 1000, "raised after the notice");
        vm.prank(OWNER);
        pass.setFee(100, TREASURY);
        assertEq(uint256(pass.feeBps()), 100, "lowered at once");
        vm.expectRevert(CirclePass.NoFeeProposed.selector);
        pass.acceptFee();
    }

    function test_L8_aReceiptIsForThePostItNames() public {
        _mint(SIGNER_KEY, alice, 1_000 * ONE, keccak256("a"));
        vm.prank(TRADER);
        pass.setTerms(TAG, TRADER, 0, 0, 1 * ONE);
        vm.startPrank(alice);
        token.approve(address(pass), 10 * ONE);
        pass.deposit(TRADER, TAG, MEMBER, 10 * ONE);
        vm.stopPrank();
        bytes memory receipt = _receipt(ALICE_KEY, 0, ONE);
        vm.expectRevert(CirclePass.BadReceipt.selector);
        pass.collect(TRADER, TAG, MEMBER, alice, ONE, keccak256("another post"), receipt);
        pass.collect(TRADER, TAG, MEMBER, alice, ONE, POST, receipt);
        assertEq(token.balanceOf(TRADER), 95 * ONE / 100, "paid for the post it names");
    }

    // --- UplinkNames -------------------------------------------------------------------------------------------------

    function test_L4_theZeroNameHashIsNeverGiven() public {
        (bytes32 x, bytes32 y) = _key(ALICE_KEY);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = vm.signP256(ALICE_KEY, sha256(_claimBytes(ALICE_KEY, bytes32(0), deadline)));
        vm.expectRevert(UplinkNames.BadName.selector);
        vm.prank(PAYER);
        names.claim(bytes32(0), x, y, deadline, r, s);
    }

    function test_L5_aMoveNeverDatesTheRecordBeforeItWasHeld() public {
        _claim(ALICE_KEY, MATT);
        UplinkNames.Move memory m = _move(ALICE_KEY, CAROL_KEY, 1000);
        vm.prank(PAYER);
        names.move(m);
        (, bytes16 id, uint64 since) = names.holderOf(MATT);
        assertEq(bytes32(id), bytes32(_id(CAROL_KEY)), "moved");
        assertEq(uint256(since), NOON, "held since the claim, not 1970");
    }

    function test_L5_aMovesOwnLaterTimeIsKept() public {
        _claim(ALICE_KEY, MATT);
        vm.warp(NOON + 3 days);
        UplinkNames.Move memory m = _move(ALICE_KEY, CAROL_KEY, uint64((NOON + 2 days) * 1000));
        vm.prank(PAYER);
        names.move(m);
        (,, uint64 since) = names.holderOf(MATT);
        assertEq(uint256(since), NOON + 2 days, "the statement's time, as before");
    }

    function test_L6_aNoticeLapsesAMonthAfterItHasRun() public {
        _claim(ALICE_KEY, MATT);
        vm.prank(OWNER);
        names.announceRevoke(MATT);
        vm.warp(NOON + 7 days + 30 days + 1);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.NoticeLapsed.selector, NOON + 7 days));
        vm.prank(OWNER);
        names.revoke(MATT);
        // Announced again, it runs again and takes.
        vm.prank(OWNER);
        names.announceRevoke(MATT);
        vm.warp(block.timestamp + 7 days);
        vm.prank(OWNER);
        names.revoke(MATT);
        (, bytes16 id,) = names.holderOf(MATT);
        assertEq(bytes32(id), bytes32(0), "taken inside the window");
    }
}
