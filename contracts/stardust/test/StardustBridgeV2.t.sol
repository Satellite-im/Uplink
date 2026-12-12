// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

import {StardustV2} from "../src/StardustV2.sol";
import {StardustBridgeV2} from "../src/StardustBridgeV2.sol";
import {TestBase} from "./Vm.sol";

/// @notice The bridge: a voucher the signer signed mints once to the address it names, before its deadline, within the
/// limits; everything else is refused. The digest is held to EIP-712 written out by hand, and to the vector the app
/// (test/stardust_voucher_test.dart) and the relay (lib/eip712.dart) are held to.
contract StardustBridgeV2Test is TestBase {
    uint256 internal constant ONE = 1e18;
    uint256 internal constant MAX_PER_CLAIM = 50_000 * ONE;
    uint256 internal constant DAILY_CAP = 500_000 * ONE;
    uint256 internal constant HARD_DAILY_CAP = 5_000_000 * ONE;

    // secp256k1's order: s above half of it is the high-s twin OpenZeppelin refuses.
    uint256 internal constant N = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141;

    // 2026-01-01 00:00 UTC, the start of a UTC day, and noon that day.
    uint256 internal constant DAY_START = 1_767_225_600;
    uint256 internal constant NOON = DAY_START + 12 hours;

    uint256 internal constant SIGNER_KEY = 0x51;
    uint256 internal constant OTHER_KEY = 0x52;
    address internal constant OWNER = address(0x0E);
    address internal constant GUARDIAN = address(0x6A);
    address internal constant ALICE = address(0xA1);
    address internal constant RELAYER = address(0x7E);

    // The vector the relay and the app are held to: its bridge is where Anvil's first account (the well-known
    // test key 0xac09…ff80) puts its first contract.
    address internal constant ANVIL_FIRST = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
    address internal constant SHARED_BRIDGE = 0x5FbDB2315678afecb367f032d93F642f64180aa3;
    bytes32 internal constant SHARED_DIGEST = 0x53f1c9f7abc760d57bcfdf1650baf8eb284092b8ce0c26ae38b4395c4038e7ca;

    StardustV2 internal token;
    StardustBridgeV2 internal bridge;
    address internal signer;

    function setUp() public {
        vm.warp(NOON);
        signer = vm.addr(SIGNER_KEY);
        token = new StardustV2("Stardust", "SDUST", 1_000_000_000 * ONE, address(this), GUARDIAN);
        bridge = new StardustBridgeV2(token, signer, GUARDIAN, OWNER, MAX_PER_CLAIM, DAILY_CAP, HARD_DAILY_CAP);
        token.setMinter(address(bridge));
    }

    // --- helpers ---------------------------------------------------------------------------------------------------

    function _voucher(address to, uint256 amount, bytes32 id) internal view returns (StardustBridgeV2.Voucher memory) {
        return StardustBridgeV2.Voucher({to: to, amount: amount, id: id, deadline: uint64(block.timestamp + 1 days)});
    }

    function _sign(StardustBridgeV2.Voucher memory v, uint256 key) internal view returns (bytes memory) {
        (uint8 pv, bytes32 r, bytes32 s) = vm.sign(key, bridge.digest(v));
        return abi.encodePacked(r, s, pv);
    }

    function _structHash(StardustBridgeV2.Voucher memory v) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(keccak256("Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)"), v.to, v.amount, v.id, v.deadline)
        );
    }

    function _domain(uint256 chainId, address verifyingContract) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256("Stardust Bridge"),
                keccak256("2"),
                chainId,
                verifyingContract
            )
        );
    }

    // --- the digest ------------------------------------------------------------------------------------------------

    function test_digestIsEip712() public view {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, 1000 * ONE, keccak256("id"));
        assertEq(bridge.VOUCHER_TYPEHASH(), keccak256("Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)"), "type hash");
        assertEq(bridge.domainSeparator(), _domain(block.chainid, address(bridge)), "domain");
        assertEq(bridge.digest(v), keccak256(abi.encodePacked(hex"1901", _domain(block.chainid, address(bridge)), _structHash(v))), "digest");
        (, string memory name, string memory version, uint256 chainId, address verifying,,) = bridge.eip712Domain();
        assertEq(name, "Stardust Bridge", "name");
        assertEq(version, "2", "version");
        assertEq(chainId, block.chainid, "chain");
        assertEq(verifying, address(bridge), "contract");
    }

    /// The vector the app and the relay share: chain 10143, bridge 0x5FbD…0aa3, 1000 Stardust to 0x7E5F…5Bdf, id 0x0101…,
    /// deadline 2026-01-01. With test_digestIsEip712 this holds the bridge to the same digest.
    function test_sharedVector() public pure {
        StardustBridgeV2.Voucher memory v = _sharedVoucher();
        bytes32 domain = _domain(10143, SHARED_BRIDGE);
        assertEq(
            keccak256("Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)"),
            0x2b7d9577dd226d078a27d8c23d36f7b39d2092822f676dd48fb259326af35332,
            "type hash"
        );
        assertEq(domain, 0xca393770b3fd5883bc7c73488898cb15c1caf861f3e1a394ad6bdb879b75200b, "domain");
        assertEq(keccak256(abi.encodePacked(hex"1901", domain, _structHash(v))), SHARED_DIGEST, "digest");
    }

    /// The shared voucher, signed by the relay's own code (lib/secp256k1.dart signDigest, RFC 6979, key 2) and by the
    /// app's (pointycastle) to the same 65 bytes, is taken by this bridge deployed where the vector says: chain 10143,
    /// at the address Anvil's first account's first contract has. What the relay signs, the contract mints.
    function test_aVoucherTheRelaySignedIsTaken() public {
        vm.chainId(10143);
        vm.warp(DAY_START - 1 hours);
        StardustV2 t = new StardustV2("Stardust", "SDUST", 1_000_000_000 * ONE, address(this), GUARDIAN);
        vm.prank(ANVIL_FIRST);
        StardustBridgeV2 b = new StardustBridgeV2(t, vm.addr(2), GUARDIAN, OWNER, MAX_PER_CLAIM, DAILY_CAP, HARD_DAILY_CAP);
        assertEq(address(b), SHARED_BRIDGE, "deployed where the vector says");
        t.setMinter(address(b));

        StardustBridgeV2.Voucher memory v = _sharedVoucher();
        assertEq(b.domainSeparator(), 0xca393770b3fd5883bc7c73488898cb15c1caf861f3e1a394ad6bdb879b75200b, "the contract's domain");
        assertEq(b.digest(v), SHARED_DIGEST, "the contract's digest");
        vm.prank(RELAYER);
        b.claim(
            v,
            hex"33c44ba4dd82553a59dd22e6846f0e893d5eef5c9ee0f86c2b8b8c91fc85642f77859255664804733a3fc3e0de5935019fbba8f4850844aede21d0071d3e42e41c"
        );
        assertEq(t.balanceOf(v.to), 1000 * ONE, "minted");
        assertTrue(b.isUsed(v.id), "used");
    }

    function _sharedVoucher() internal pure returns (StardustBridgeV2.Voucher memory) {
        return StardustBridgeV2.Voucher({
            to: 0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf,
            amount: 1000 * ONE,
            id: 0x0101010101010101010101010101010101010101010101010101010101010101,
            deadline: 1_767_225_600
        });
    }

    // --- claiming --------------------------------------------------------------------------------------------------

    function test_claimMintsToWhomTheVoucherNames() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, 1000 * ONE, keccak256("one"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectEmit(true, true, false, true, address(bridge));
        emit StardustBridgeV2.Claimed(v.id, ALICE, 1000 * ONE);
        vm.prank(RELAYER); // anyone may send it; only `to` receives
        bridge.claim(v, sig);
        assertEq(token.balanceOf(ALICE), 1000 * ONE, "minted to Alice");
        assertEq(token.balanceOf(RELAYER), 0, "not to whoever sent it");
        assertTrue(bridge.isUsed(v.id), "used");
        assertEq(uint256(bridge.statusOf(v.id)), uint256(bridge.CLAIMED()), "claimed, not cancelled");
        assertEq(bridge.mintable(), DAILY_CAP - 1000 * ONE, "taken from the budget");
    }

    function test_aVoucherIsClaimedOnce() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, 1000 * ONE, keccak256("one"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        bridge.claim(v, sig);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.VoucherUsed.selector, v.id));
        bridge.claim(v, sig);

        // Nor is its id good for another voucher the signer signed.
        StardustBridgeV2.Voucher memory again = _voucher(ALICE, 5 * ONE, v.id);
        bytes memory sig2 = _sign(again, SIGNER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.VoucherUsed.selector, v.id));
        bridge.claim(again, sig2);
        assertEq(token.balanceOf(ALICE), 1000 * ONE, "minted once");
    }

    function test_aVoucherIsGoodUntilItsDeadlineAndNotAfter() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, ONE, keccak256("late"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.warp(uint256(v.deadline) + 1);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.VoucherExpired.selector, v.deadline));
        bridge.claim(v, sig);
        vm.warp(v.deadline);
        bridge.claim(v, sig);
        assertEq(token.balanceOf(ALICE), ONE, "the deadline's own second is still good");
    }

    function test_onlyTheSignersVouchers() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, ONE, keccak256("forged"));
        bytes memory sig = _sign(v, OTHER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.WrongSigner.selector, vm.addr(OTHER_KEY)));
        bridge.claim(v, sig);
    }

    function test_aChangedVoucherIsNotTheOneSigned() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, ONE, keccak256("changed"));
        (uint8 pv, bytes32 r, bytes32 s) = vm.sign(SIGNER_KEY, bridge.digest(v));
        v.amount = 50 * ONE;
        address recovered = ecrecover(bridge.digest(v), pv, r, s);
        assertTrue(recovered != signer, "another signer");
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.WrongSigner.selector, recovered));
        bridge.claim(v, abi.encodePacked(r, s, pv));
    }

    function test_theHighSTwinIsRefused() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, ONE, keccak256("malleable"));
        (uint8 pv, bytes32 r, bytes32 s) = vm.sign(SIGNER_KEY, bridge.digest(v));
        bytes32 highS = bytes32(N - uint256(s));
        uint8 flipped = pv == 27 ? uint8(28) : uint8(27);
        // The twin is the same signer by the curve's arithmetic...
        assertEq(ecrecover(bridge.digest(v), flipped, r, highS), signer, "the same signer");
        // ...and refused all the same.
        vm.expectRevert(abi.encodeWithSelector(ECDSA.ECDSAInvalidSignatureS.selector, highS));
        bridge.claim(v, abi.encodePacked(r, highS, flipped));
        // The signature itself still works: the id, not the signature, is what was at stake.
        bridge.claim(v, abi.encodePacked(r, s, pv));
    }

    function test_signaturesInOtherShapesAreRefused() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, ONE, keccak256("shapes"));
        (uint8 pv, bytes32 r, bytes32 s) = vm.sign(SIGNER_KEY, bridge.digest(v));
        vm.expectRevert(abi.encodeWithSelector(ECDSA.ECDSAInvalidSignatureLength.selector, 64));
        bridge.claim(v, abi.encodePacked(r, s));
        vm.expectRevert(ECDSA.ECDSAInvalidSignature.selector);
        bridge.claim(v, abi.encodePacked(r, s, pv - 27)); // v written 0 or 1
    }

    function test_noRecipientNoAmount() public {
        StardustBridgeV2.Voucher memory v = _voucher(address(0), ONE, keccak256("nobody"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(StardustBridgeV2.NoRecipient.selector);
        bridge.claim(v, sig);
        v = _voucher(ALICE, 0, keccak256("nothing"));
        sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(StardustBridgeV2.NothingToMint.selector);
        bridge.claim(v, sig);
    }

    // --- limits ----------------------------------------------------------------------------------------------------

    function test_perClaimLimit() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, MAX_PER_CLAIM + 1, keccak256("big"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.OverClaimLimit.selector, MAX_PER_CLAIM + 1, MAX_PER_CLAIM));
        bridge.claim(v, sig);
        v = _voucher(ALICE, MAX_PER_CLAIM, keccak256("just"));
        bridge.claim(v, _sign(v, SIGNER_KEY));
        assertEq(token.balanceOf(ALICE), MAX_PER_CLAIM, "the most one voucher may mint");
    }

    function test_theBudgetRefillsAtTheCapsRate() public {
        for (uint256 i = 0; i < DAILY_CAP / MAX_PER_CLAIM; i++) {
            StardustBridgeV2.Voucher memory each = _voucher(ALICE, MAX_PER_CLAIM, bytes32(i + 1));
            bridge.claim(each, _sign(each, SIGNER_KEY));
        }
        assertEq(bridge.mintable(), 0, "the cap minted at once, and no more");

        StardustBridgeV2.Voucher memory v = _voucher(ALICE, MAX_PER_CLAIM, keccak256("one more"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.OverDailyCap.selector, MAX_PER_CLAIM, 0));
        bridge.claim(v, sig);

        // A tenth of a day later, a tenth of the cap: exactly one more voucher of the most.
        vm.warp(NOON + 1 days / 10 - 1);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.OverDailyCap.selector, MAX_PER_CLAIM, (DAILY_CAP * (1 days / 10 - 1)) / 1 days));
        bridge.claim(v, sig);
        vm.warp(NOON + 1 days / 10);
        bridge.claim(v, sig);
        assertEq(bridge.mintable(), 0, "spent again");

        // Never more than the cap, however long it waits.
        vm.warp(NOON + 30 days);
        assertEq(bridge.mintable(), DAILY_CAP, "full, not more");
    }

    function test_noBurstAcrossMidnight() public {
        // The 2026-12-08 audit's case for the old UTC day: the cap at 23:59:59 and the cap again at 00:00:00. With a
        // budget, a second after the cap is spent a second's refill is all there is.
        vm.warp(DAY_START + 1 days - 1);
        for (uint256 i = 0; i < DAILY_CAP / MAX_PER_CLAIM; i++) {
            StardustBridgeV2.Voucher memory each = _voucher(ALICE, MAX_PER_CLAIM, bytes32(i + 1));
            bridge.claim(each, _sign(each, SIGNER_KEY));
        }
        vm.warp(DAY_START + 1 days);
        assertEq(bridge.mintable(), DAILY_CAP / 1 days, "a second's refill after midnight");
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, MAX_PER_CLAIM, keccak256("after midnight"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.OverDailyCap.selector, MAX_PER_CLAIM, DAILY_CAP / 1 days));
        bridge.claim(v, sig);
    }

    function test_changingTheCapCountsTheBudgetAtTheOldRateFirst() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, MAX_PER_CLAIM, keccak256("one"));
        bridge.claim(v, _sign(v, SIGNER_KEY));
        assertEq(bridge.mintable(), DAILY_CAP - MAX_PER_CLAIM, "after one");
        // Lowered under what is left: the budget is the new cap at once.
        vm.prank(OWNER);
        bridge.setLimits(MAX_PER_CLAIM, MAX_PER_CLAIM);
        assertEq(bridge.mintable(), MAX_PER_CLAIM, "lowered at once");
        // Raised: proposed, and set a week on; no fuller than it was then; it fills at the new rate from there.
        vm.prank(OWNER);
        bridge.setLimits(MAX_PER_CLAIM, HARD_DAILY_CAP);
        assertEq(bridge.dailyMintCap(), MAX_PER_CLAIM, "a raise waits");
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotReady.selector, NOON + 7 days));
        bridge.acceptLimits();
        vm.warp(NOON + 7 days);
        bridge.acceptLimits();
        assertEq(bridge.mintable(), MAX_PER_CLAIM, "raising fills nothing at once");
        vm.warp(NOON + 7 days + 1 hours);
        assertEq(bridge.mintable(), MAX_PER_CLAIM + HARD_DAILY_CAP / 24, "an hour at the new rate");
    }

    function test_theOwnerSetsLimitsUnderTheHardCap() public {
        vm.prank(OWNER);
        bridge.setLimits(10 * ONE, HARD_DAILY_CAP);
        assertEq(bridge.maxPerClaim(), MAX_PER_CLAIM, "a change that raises the cap waits whole");
        vm.warp(NOON + 7 days);
        vm.expectEmit(false, false, false, true, address(bridge));
        emit StardustBridgeV2.LimitsChanged(10 * ONE, HARD_DAILY_CAP);
        bridge.acceptLimits();
        assertEq(bridge.maxPerClaim(), 10 * ONE, "per claim");
        assertEq(bridge.dailyMintCap(), HARD_DAILY_CAP, "per day");

        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.OverHardCap.selector, HARD_DAILY_CAP + 1, HARD_DAILY_CAP));
        vm.prank(OWNER);
        bridge.setLimits(10 * ONE, HARD_DAILY_CAP + 1);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, GUARDIAN));
        vm.prank(GUARDIAN);
        bridge.setLimits(1, 1);

        StardustBridgeV2.Voucher memory v = _voucher(ALICE, 11 * ONE, keccak256("over the new limit"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.OverClaimLimit.selector, 11 * ONE, 10 * ONE));
        bridge.claim(v, sig);
    }

    function test_constructorChecks() public {
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.OverHardCap.selector, 2, 1));
        new StardustBridgeV2(token, signer, GUARDIAN, OWNER, 1, 2, 1);
        vm.expectRevert(StardustBridgeV2.ZeroAddress.selector);
        new StardustBridgeV2(token, address(0), GUARDIAN, OWNER, 1, 1, 1);
        vm.expectRevert(StardustBridgeV2.ZeroAddress.selector);
        new StardustBridgeV2(token, signer, address(0), OWNER, 1, 1, 1);
        vm.expectRevert(StardustBridgeV2.ZeroAddress.selector);
        new StardustBridgeV2(StardustV2(address(0)), signer, GUARDIAN, OWNER, 1, 1, 1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        new StardustBridgeV2(token, signer, GUARDIAN, address(0), 1, 1, 1);
        assertEq(bridge.hardDailyCap(), HARD_DAILY_CAP, "fixed at deploy");
        assertEq(address(bridge.token()), address(token), "token");
        assertEq(bridge.owner(), OWNER, "owner");
        assertEq(bridge.guardian(), GUARDIAN, "guardian");
        assertEq(bridge.signer(), signer, "signer");
    }

    // --- pausing ---------------------------------------------------------------------------------------------------

    function test_theGuardianPausesAndOnlyTheOwnerUnpauses() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, ONE, keccak256("paused"));
        bytes memory sig = _sign(v, SIGNER_KEY);

        vm.prank(GUARDIAN);
        bridge.pause();
        assertTrue(bridge.paused(), "paused");
        vm.expectRevert(Pausable.EnforcedPause.selector);
        bridge.claim(v, sig);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, GUARDIAN));
        vm.prank(GUARDIAN);
        bridge.unpause();

        vm.prank(OWNER);
        bridge.unpause();
        bridge.claim(v, sig);
        assertEq(token.balanceOf(ALICE), ONE, "claims go on");
    }

    function test_theOwnerPausesTooAndNobodyElse() public {
        vm.prank(OWNER);
        bridge.pause();
        assertTrue(bridge.paused(), "paused by the owner");
        vm.prank(OWNER);
        bridge.unpause();

        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotGuardianOrOwner.selector, ALICE));
        vm.prank(ALICE);
        bridge.pause();
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotGuardianOrOwner.selector, signer));
        vm.prank(signer);
        bridge.pause();
    }

    // --- cancelling ------------------------------------------------------------------------------------------------

    function test_theSignerCancels() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, ONE, keccak256("cancelled"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectEmit(true, false, false, false, address(bridge));
        emit StardustBridgeV2.Cancelled(v.id);
        vm.prank(signer);
        bridge.cancel(v.id);
        assertTrue(bridge.isUsed(v.id), "closed");
        assertEq(uint256(bridge.statusOf(v.id)), uint256(bridge.CANCELLED()), "cancelled, not claimed");
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.VoucherUsed.selector, v.id));
        bridge.claim(v, sig);
        assertEq(token.totalSupply(), 0, "nothing minted");
    }

    function test_theOwnerCancelsTooEvenPausedAndNobodyElse() public {
        vm.prank(GUARDIAN);
        bridge.pause();
        vm.prank(OWNER);
        bridge.cancel(keccak256("by the owner"));
        assertTrue(bridge.isUsed(keccak256("by the owner")), "closed while paused");

        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotSignerOrOwner.selector, ALICE));
        vm.prank(ALICE);
        bridge.cancel(keccak256("by Alice"));
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotSignerOrOwner.selector, GUARDIAN));
        vm.prank(GUARDIAN);
        bridge.cancel(keccak256("by the guardian"));
    }

    function test_aClaimedVoucherCanNotBeCancelled() public {
        StardustBridgeV2.Voucher memory v = _voucher(ALICE, ONE, keccak256("claimed"));
        bridge.claim(v, _sign(v, SIGNER_KEY));
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.VoucherUsed.selector, v.id));
        vm.prank(signer);
        bridge.cancel(v.id);
    }

    // --- keys and owners -------------------------------------------------------------------------------------------

    function test_aNewSignerRetiresTheOld() public {
        address next = vm.addr(OTHER_KEY);
        StardustBridgeV2.Voucher memory old = _voucher(ALICE, ONE, keccak256("old key"));
        bytes memory oldSig = _sign(old, SIGNER_KEY);

        vm.prank(OWNER);
        bridge.setSigner(next);
        assertEq(bridge.signer(), signer, "a new signer waits a week");
        StardustBridgeV2.Voucher memory early = _voucher(ALICE, ONE, keccak256("too early"));
        bytes memory earlySig = _sign(early, OTHER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.WrongSigner.selector, next));
        bridge.claim(early, earlySig);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotReady.selector, NOON + 7 days));
        bridge.acceptSigner();

        vm.warp(NOON + 7 days);
        old = _voucher(ALICE, ONE, keccak256("old key"));
        oldSig = _sign(old, SIGNER_KEY);
        vm.expectEmit(true, true, false, false, address(bridge));
        emit StardustBridgeV2.SignerChanged(signer, next);
        bridge.acceptSigner();

        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.WrongSigner.selector, signer));
        bridge.claim(old, oldSig);
        StardustBridgeV2.Voucher memory fresh = _voucher(ALICE, ONE, keccak256("new key"));
        bridge.claim(fresh, _sign(fresh, OTHER_KEY));
        assertEq(token.balanceOf(ALICE), ONE, "the new key's voucher");

        // Taken away at once, which only stops claims; the next one waits again, and lapses if left.
        vm.prank(OWNER);
        bridge.setSigner(address(0));
        assertEq(bridge.signer(), address(0), "taken away at once");
        StardustBridgeV2.Voucher memory none = _voucher(ALICE, ONE, keccak256("no signer"));
        bytes memory noneSig = _sign(none, OTHER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.WrongSigner.selector, next));
        bridge.claim(none, noneSig);
        vm.prank(OWNER);
        bridge.setSigner(next);
        vm.warp(NOON + 7 days + 7 days + 30 days + 1);
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotReady.selector, NOON + 14 days));
        bridge.acceptSigner();
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, next));
        vm.prank(next);
        bridge.setSigner(next);
    }

    function test_aNewGuardian() public {
        vm.expectEmit(true, true, false, false, address(bridge));
        emit StardustBridgeV2.GuardianChanged(GUARDIAN, ALICE);
        vm.prank(OWNER);
        bridge.setGuardian(ALICE);
        vm.prank(ALICE);
        bridge.pause();
        vm.prank(OWNER);
        bridge.unpause();
        vm.expectRevert(abi.encodeWithSelector(StardustBridgeV2.NotGuardianOrOwner.selector, GUARDIAN));
        vm.prank(GUARDIAN);
        bridge.pause();
        vm.expectRevert(StardustBridgeV2.ZeroAddress.selector);
        vm.prank(OWNER);
        bridge.setGuardian(address(0));
    }

    function test_ownershipMovesInTwoStepsAndIsNeverGivenUp() public {
        vm.prank(OWNER);
        bridge.transferOwnership(ALICE);
        assertEq(bridge.owner(), OWNER, "not until accepted");
        assertEq(bridge.pendingOwner(), ALICE, "pending");
        vm.prank(ALICE);
        bridge.acceptOwnership();
        assertEq(bridge.owner(), ALICE, "accepted");

        vm.expectRevert(StardustBridgeV2.OwnerRequired.selector);
        vm.prank(ALICE);
        bridge.renounceOwnership();
        assertEq(bridge.owner(), ALICE, "still owned");
    }
}
