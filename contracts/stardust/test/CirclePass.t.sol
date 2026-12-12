// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

import {Stardust} from "../src/Stardust.sol";
import {CirclePass} from "../src/CirclePass.sol";
import {TestBase} from "./Vm.sol";

/// @notice Paid circles: terms only their owner sets; access bought for a period or forever, paid straight to the
/// payee less the fee; a balance for posts, paid out only against the member's own signed receipts and given back
/// after notice. The receipt's digest is held to EIP-712 written out by hand, and to the vector the app
/// (test/paid_circle_test.dart) is held to.
contract CirclePassTest is TestBase {
    uint256 internal constant ONE = 1e18;
    uint256 internal constant NOON = 1_767_225_600 + 12 hours;

    address internal constant OWNER = address(0x0E); // the contract's (the multisig)
    address internal constant TREASURY = address(0x7A);
    address internal constant TRADER = address(0xC0); // a circle's owner
    address internal constant PAYEE = address(0xC1);
    address internal constant BOB = address(0xB0);
    uint256 internal constant ALICE_KEY = 0xA11CE;
    uint256 internal constant OTHER_KEY = 0x0BAD;

    bytes32 internal constant TAG = keccak256("circle");
    bytes32 internal constant MEMBER = keccak256("alice in the circle");
    bytes32 internal constant POST = keccak256("a post");

    // The vector the app is held to: chain 10143, the contract at 0x5FbDB2315678afecb367f032d93F642f64180aa3, a
    // receipt from circle owner 0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf, tag and member 0x0101…01 and 0x0202…02, epoch 2,
    // total 1.5 Stardust, post 0x0303…03.
    address internal constant SHARED_PASS = 0x5FbDB2315678afecb367f032d93F642f64180aa3;
    address internal constant SHARED_OWNER = 0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf;
    bytes32 internal constant SHARED_DIGEST = 0xdf9c887865261c1316578b48e334ec255f721ae211ae050fa6c3e91c069935b3;

    Stardust internal token;
    CirclePass internal pass;
    address internal alice;

    function setUp() public {
        vm.warp(NOON);
        alice = vm.addr(ALICE_KEY);
        token = new Stardust("Stardust", "SDUST", 1_000_000_000 * ONE, address(this));
        token.setMinter(address(this));
        token.mint(alice, 10_000 * ONE);
        token.mint(BOB, 10_000 * ONE);
        pass = new CirclePass(token, OWNER, TREASURY, 500);
        vm.prank(alice);
        token.approve(address(pass), type(uint256).max);
        vm.prank(BOB);
        token.approve(address(pass), type(uint256).max);
    }

    function _receipt(uint256 key, bytes32 member, uint32 epoch, uint256 total) internal view returns (bytes memory) {
        // Worked out here, not asked of the contract, so an expectRevert before a collect meets the collect.
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, _digest(_domain(block.chainid, address(pass)), TRADER, TAG, member, epoch, total, POST));
        return abi.encodePacked(r, s, v);
    }

    // --- terms ---------------------------------------------------------------------------------------------------------

    function test_termsAreKeptPerOwner() public {
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 100 * ONE, 30, 0);
        // Someone else setting the same tag sets their own circle's, not the trader's.
        vm.prank(BOB);
        pass.setTerms(TAG, BOB, 1, 1, 0);
        CirclePass.Terms memory t = pass.termsOf(TRADER, TAG);
        assertEq(t.payee, PAYEE, "payee");
        assertEq(t.price, 100 * ONE, "price");
        assertEq(uint256(t.periodDays), 30, "period");
    }

    function test_noTermsNothingSold() public {
        vm.prank(alice);
        vm.expectRevert(CirclePass.NoTerms.selector);
        pass.buy(TRADER, TAG, MEMBER, 1, 0, type(uint256).max);
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 0, 0, ONE);
        vm.prank(alice);
        vm.expectRevert(CirclePass.NotSold.selector);
        pass.buy(TRADER, TAG, MEMBER, 1, 0, type(uint256).max);
    }

    // --- access --------------------------------------------------------------------------------------------------------

    function test_buyingForeverPaysThePayeeLessTheFee() public {
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 1000 * ONE, 0, 0);
        vm.prank(alice);
        uint64 until = pass.buy(TRADER, TAG, MEMBER, 1, 0, 1000 * ONE);
        assertEq(uint256(until), uint256(pass.FOREVER()), "forever");
        assertEq(uint256(pass.accessUntil(TRADER, TAG, MEMBER)), uint256(pass.FOREVER()), "kept");
        assertEq(token.balanceOf(PAYEE), 950 * ONE, "payee 95%");
        assertEq(token.balanceOf(TREASURY), 50 * ONE, "treasury 5%");
        assertEq(token.balanceOf(address(pass)), 0, "holds nothing");
        vm.prank(alice);
        vm.expectRevert(CirclePass.AlreadyForever.selector);
        pass.buy(TRADER, TAG, MEMBER, 1, 0, 1000 * ONE);
    }

    function test_periodsAddOnFromWhenAccessEnds() public {
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 10 * ONE, 7, 0);
        vm.prank(alice);
        uint64 first = pass.buy(TRADER, TAG, MEMBER, 2, 7, 20 * ONE);
        assertEq(uint256(first), NOON + 14 days, "two weeks");
        vm.warp(NOON + 3 days);
        vm.prank(alice);
        uint64 second = pass.buy(TRADER, TAG, MEMBER, 1, 7, 10 * ONE);
        assertEq(uint256(second), NOON + 21 days, "on from the end, not from now");
        // Lapsed: on from now.
        vm.warp(NOON + 40 days);
        vm.prank(alice);
        uint64 third = pass.buy(TRADER, TAG, MEMBER, 1, 7, 10 * ONE);
        assertEq(uint256(third), NOON + 47 days, "from now once lapsed");
        assertEq(token.balanceOf(PAYEE), 38 * ONE, "4 periods less 5%");
    }

    function test_anyoneMayPayForAMember() public {
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 10 * ONE, 7, 0);
        vm.prank(BOB);
        pass.buy(TRADER, TAG, MEMBER, 1, 7, 10 * ONE);
        assertEq(uint256(pass.accessUntil(TRADER, TAG, MEMBER)), NOON + 7 days, "a gift");
    }

    function test_aPriceRaisedWhileWaitingIsRefused() public {
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 10 * ONE, 7, 0);
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 500 * ONE, 7, 0);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(CirclePass.CostAbove.selector, 500 * ONE, 10 * ONE));
        pass.buy(TRADER, TAG, MEMBER, 1, 7, 10 * ONE);
    }

    function test_badPeriodsAreRefused() public {
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, ONE, 1, 0);
        vm.startPrank(alice);
        vm.expectRevert(abi.encodeWithSelector(CirclePass.BadPeriods.selector, 0));
        pass.buy(TRADER, TAG, MEMBER, 0, 1, type(uint256).max);
        vm.expectRevert(abi.encodeWithSelector(CirclePass.BadPeriods.selector, 3651));
        pass.buy(TRADER, TAG, MEMBER, 3651, 1, type(uint256).max);
        vm.stopPrank();
    }

    // Review M-2: a period shortened at the same price while the payment waited is refused.
    function test_aPeriodChangedMeanwhileIsRefused() public {
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 10 * ONE, 30, 0);
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 10 * ONE, 1, 0);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(CirclePass.PeriodChanged.selector, uint32(1), uint32(30)));
        pass.buy(TRADER, TAG, MEMBER, 1, 30, 10 * ONE);
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 10 * ONE, 0, 0);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(CirclePass.PeriodChanged.selector, uint32(0), uint32(30)));
        pass.buy(TRADER, TAG, MEMBER, 1, 30, 10 * ONE);
    }

    // Review I-2: no payee that would strand what is collected.
    function test_thePassOrTheTokenIsNoPayee() public {
        vm.startPrank(TRADER);
        vm.expectRevert(CirclePass.BadPayee.selector);
        pass.setTerms(TAG, address(pass), ONE, 0, 0);
        vm.expectRevert(CirclePass.BadPayee.selector);
        pass.setTerms(TAG, address(token), ONE, 0, 0);
        vm.stopPrank();
    }

    // --- posts ---------------------------------------------------------------------------------------------------------

    function _postPaid() internal {
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 0, 0, ONE / 10);
        vm.prank(alice);
        pass.deposit(TRADER, TAG, MEMBER, 5 * ONE);
    }

    function test_aDepositIsHeldInTheAccountOfItsWallet() public {
        _postPaid();
        CirclePass.Account memory a = pass.accountOf(TRADER, TAG, MEMBER, alice);
        assertEq(a.deposited, 5 * ONE, "deposited");
        assertEq(token.balanceOf(address(pass)), 5 * ONE, "held");
    }

    // Review H-1: someone depositing first for a member makes an account of their own wallet's, not the member's.
    function test_nobodyTakesAMembersPlaceByDepositingFirst() public {
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 0, 0, ONE / 10);
        vm.prank(BOB);
        pass.deposit(TRADER, TAG, MEMBER, 1);
        vm.prank(alice);
        pass.deposit(TRADER, TAG, MEMBER, 5 * ONE);
        assertEq(pass.accountOf(TRADER, TAG, MEMBER, alice).deposited, 5 * ONE, "hers");
        assertEq(pass.accountOf(TRADER, TAG, MEMBER, BOB).deposited, 1, "his own");
        // His receipt can't draw on hers.
        bytes memory r = _receipt(OTHER_KEY, MEMBER, 0, ONE);
        vm.expectRevert(CirclePass.BadReceipt.selector);
        pass.collect(TRADER, TAG, MEMBER, alice, ONE, POST, r);
    }

    function test_noDepositWhereThePostsCostNothing() public {
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, ONE, 0, 0);
        vm.prank(alice);
        vm.expectRevert(CirclePass.NotPostPaid.selector);
        pass.deposit(TRADER, TAG, MEMBER, ONE);
    }

    function test_collectingPaysWhatTheReceiptAddsOnly() public {
        _postPaid();
        // Three posts at 0.1: a receipt for 0.3 all told.
        vm.prank(PAYEE);
        uint256 paid = pass.collect(TRADER, TAG, MEMBER, alice, 3 * ONE / 10, POST, _receipt(ALICE_KEY, MEMBER, 0, 3 * ONE / 10));
        assertEq(paid, 3 * ONE / 10, "paid");
        assertEq(token.balanceOf(PAYEE), 285 * ONE / 1000, "payee less 5%");
        assertEq(token.balanceOf(TREASURY), 15 * ONE / 1000, "fee");
        // The same receipt again pays nothing.
        bytes memory again = _receipt(ALICE_KEY, MEMBER, 0, 3 * ONE / 10);
        vm.expectRevert(abi.encodeWithSelector(CirclePass.NothingNew.selector, 3 * ONE / 10, 3 * ONE / 10));
        pass.collect(TRADER, TAG, MEMBER, alice, 3 * ONE / 10, POST, again);
        // Anyone may bring a newer one; the payee is paid.
        vm.prank(BOB);
        pass.collect(TRADER, TAG, MEMBER, alice, ONE, POST, _receipt(ALICE_KEY, MEMBER, 0, ONE));
        assertEq(token.balanceOf(PAYEE), 95 * ONE / 100, "payee for 1.0 less 5%");
        assertEq(token.balanceOf(BOB), 10_000 * ONE, "the bringer gets nothing");
    }

    function test_aReceiptNotTheMembersPaysNothing() public {
        _postPaid();
        bytes memory other = _receipt(OTHER_KEY, MEMBER, 0, ONE);
        vm.expectRevert(CirclePass.BadReceipt.selector);
        pass.collect(TRADER, TAG, MEMBER, alice, ONE, POST, other);
        // Signed for another member: a different digest, so a different signer comes out.
        bytes memory elsewhere = _receipt(ALICE_KEY, keccak256("someone else"), 0, ONE);
        vm.expectRevert(CirclePass.BadReceipt.selector);
        pass.collect(TRADER, TAG, MEMBER, alice, ONE, POST, elsewhere);
    }

    function test_aReceiptAboveTheDepositPaysNothing() public {
        _postPaid();
        bytes memory r = _receipt(ALICE_KEY, MEMBER, 0, 6 * ONE);
        vm.expectRevert(abi.encodeWithSelector(CirclePass.ReceiptAboveDeposit.selector, 6 * ONE, 5 * ONE));
        pass.collect(TRADER, TAG, MEMBER, alice, 6 * ONE, POST, r);
    }

    function test_leavingGivesBackTheRestAfterNotice() public {
        _postPaid();
        vm.prank(alice);
        vm.expectRevert(CirclePass.NotLeaving.selector);
        pass.withdraw(TRADER, TAG, MEMBER);
        vm.prank(alice);
        pass.leave(TRADER, TAG, MEMBER);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(CirclePass.TooSoon.selector, uint64(NOON + 7 days)));
        pass.withdraw(TRADER, TAG, MEMBER);
        // During the notice the payee collects what was spent.
        vm.warp(NOON + 6 days);
        pass.collect(TRADER, TAG, MEMBER, alice, 2 * ONE, POST, _receipt(ALICE_KEY, MEMBER, 0, 2 * ONE));
        vm.warp(NOON + 7 days);
        // Someone else's withdraw is of their own (empty) account.
        vm.prank(BOB);
        vm.expectRevert(CirclePass.NotLeaving.selector);
        pass.withdraw(TRADER, TAG, MEMBER);
        uint256 before = token.balanceOf(alice);
        vm.prank(alice);
        uint256 back = pass.withdraw(TRADER, TAG, MEMBER);
        assertEq(back, 3 * ONE, "the rest");
        assertEq(token.balanceOf(alice), before + 3 * ONE, "given back");
        assertEq(token.balanceOf(address(pass)), 0, "holds nothing");
        assertEq(uint256(pass.accountOf(TRADER, TAG, MEMBER, alice).epoch), 1, "a new epoch");
        // A receipt given before, above what was collected, is worth nothing now.
        bytes memory old = _receipt(ALICE_KEY, MEMBER, 0, 3 * ONE);
        vm.expectRevert(abi.encodeWithSelector(CirclePass.ReceiptAboveDeposit.selector, 3 * ONE, 2 * ONE));
        pass.collect(TRADER, TAG, MEMBER, alice, 3 * ONE, POST, old);
    }

    // Review M-1: an old receipt stays worth nothing after the member deposits again.
    function test_aReceiptOfAnEndedEpochNeverComesBack() public {
        _postPaid();
        pass.collect(TRADER, TAG, MEMBER, alice, 2 * ONE, POST, _receipt(ALICE_KEY, MEMBER, 0, 2 * ONE));
        bytes memory old = _receipt(ALICE_KEY, MEMBER, 0, 4 * ONE);
        vm.prank(alice);
        pass.leave(TRADER, TAG, MEMBER);
        vm.warp(NOON + 7 days);
        vm.prank(alice);
        pass.withdraw(TRADER, TAG, MEMBER);
        vm.warp(NOON + 90 days);
        vm.prank(alice);
        pass.deposit(TRADER, TAG, MEMBER, 5 * ONE);
        vm.expectRevert(CirclePass.BadReceipt.selector);
        pass.collect(TRADER, TAG, MEMBER, alice, 4 * ONE, POST, old);
        // The new epoch's receipts count on from what was collected.
        uint256 paid = pass.collect(TRADER, TAG, MEMBER, alice, 2 * ONE + ONE / 10, POST, _receipt(ALICE_KEY, MEMBER, 1, 2 * ONE + ONE / 10));
        assertEq(paid, ONE / 10, "one post of the new epoch");
    }

    function test_aDepositCallsOffLeaving() public {
        _postPaid();
        vm.prank(alice);
        pass.leave(TRADER, TAG, MEMBER);
        vm.prank(alice);
        pass.deposit(TRADER, TAG, MEMBER, ONE);
        assertEq(uint256(pass.accountOf(TRADER, TAG, MEMBER, alice).leavingAt), 0, "not leaving");
    }

    function test_depositsComeBackAfterTheTermsAreTakenAway() public {
        _postPaid();
        vm.prank(TRADER);
        pass.setTerms(TAG, address(0), 0, 0, 0);
        vm.prank(alice);
        pass.leave(TRADER, TAG, MEMBER);
        vm.warp(NOON + 7 days);
        vm.prank(alice);
        assertEq(pass.withdraw(TRADER, TAG, MEMBER), 5 * ONE, "all of it");
    }

    // --- the fee -------------------------------------------------------------------------------------------------------

    function test_onlyTheOwnerSetsTheFeeAndNeverAboveTenPercent() public {
        vm.prank(BOB);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, BOB));
        pass.setFee(0, BOB);
        vm.prank(OWNER);
        vm.expectRevert(abi.encodeWithSelector(CirclePass.FeeTooHigh.selector, uint16(1001)));
        pass.setFee(1001, TREASURY);
        vm.prank(OWNER);
        pass.setFee(0, TREASURY);
        vm.prank(TRADER);
        pass.setTerms(TAG, PAYEE, 10 * ONE, 0, 0);
        vm.prank(alice);
        pass.buy(TRADER, TAG, MEMBER, 1, 0, 10 * ONE);
        assertEq(token.balanceOf(PAYEE), 10 * ONE, "no fee");
    }

    function test_ownershipIsNeverGivenUp() public {
        vm.prank(OWNER);
        vm.expectRevert(CirclePass.ZeroAddress.selector);
        pass.renounceOwnership();
    }

    // --- the receipt's digest ------------------------------------------------------------------------------------------

    function _domain(uint256 chainId, address at) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256("Uplink Circle Pass"),
                keccak256("2"),
                chainId,
                at
            )
        );
    }

    function _digest(bytes32 domain, address circleOwner, bytes32 tag, bytes32 member, uint32 epoch, uint256 total, bytes32 post) internal pure returns (bytes32) {
        bytes32 h = keccak256(
            abi.encode(
                keccak256("Spend(address circleOwner,bytes32 tag,bytes32 member,uint32 epoch,uint256 total,bytes32 post)"), circleOwner, tag, member, epoch, total, post
            )
        );
        return keccak256(abi.encodePacked("\x19\x01", domain, h));
    }

    function test_theDigestIsEip712() public view {
        assertEq(pass.domainSeparator(), _domain(block.chainid, address(pass)), "domain");
        assertEq(pass.spendDigest(TRADER, TAG, MEMBER, 3, ONE, POST), _digest(_domain(block.chainid, address(pass)), TRADER, TAG, MEMBER, 3, ONE, POST), "digest");
    }

    function test_theSharedVector() public pure {
        bytes32 d = _digest(
            _domain(10143, SHARED_PASS), SHARED_OWNER, bytes32(uint256(0x0101010101010101010101010101010101010101010101010101010101010101)),
            bytes32(uint256(0x0202020202020202020202020202020202020202020202020202020202020202)), 2, 15 * ONE / 10,
            bytes32(uint256(0x0303030303030303030303030303030303030303030303030303030303030303))
        );
        assertEq(d, SHARED_DIGEST, "the app's vector");
    }
}
