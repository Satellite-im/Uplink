// SPDX-License-Identifier: AGPL-3.0-only
pragma solidity ^0.8.24;

import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

import {Stardust} from "../src/Stardust.sol";
import {StardustBridge} from "../src/StardustBridge.sol";
import {TestBase} from "./Vm.sol";

/// @notice The bridge: a voucher the signer signed mints once to the address it names, before its deadline, within the
/// limits; everything else is refused. The digest is held to EIP-712 written out by hand, and to the vector the app
/// (test/stardust_voucher_test.dart) and the relay (lib/eip712.dart) are held to.
contract StardustBridgeTest is TestBase {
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
    bytes32 internal constant SHARED_DIGEST = 0x927a67dc752abaf9e3490739683a5b2abf00d638e5e4211bbcb9e69416035926;

    Stardust internal token;
    StardustBridge internal bridge;
    address internal signer;

    function setUp() public {
        vm.warp(NOON);
        signer = vm.addr(SIGNER_KEY);
        token = new Stardust("Stardust", "SDUST", 1_000_000_000 * ONE, address(this));
        bridge = new StardustBridge(token, signer, GUARDIAN, OWNER, MAX_PER_CLAIM, DAILY_CAP, HARD_DAILY_CAP);
        token.setMinter(address(bridge));
    }

    // --- helpers ---------------------------------------------------------------------------------------------------

    function _voucher(address to, uint256 amount, bytes32 id) internal view returns (StardustBridge.Voucher memory) {
        return StardustBridge.Voucher({to: to, amount: amount, id: id, deadline: uint64(block.timestamp + 1 days)});
    }

    function _sign(StardustBridge.Voucher memory v, uint256 key) internal view returns (bytes memory) {
        (uint8 pv, bytes32 r, bytes32 s) = vm.sign(key, bridge.digest(v));
        return abi.encodePacked(r, s, pv);
    }

    function _structHash(StardustBridge.Voucher memory v) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(keccak256("Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)"), v.to, v.amount, v.id, v.deadline)
        );
    }

    function _domain(uint256 chainId, address verifyingContract) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256("Stardust Bridge"),
                keccak256("1"),
                chainId,
                verifyingContract
            )
        );
    }

    // --- the digest ------------------------------------------------------------------------------------------------

    function test_digestIsEip712() public view {
        StardustBridge.Voucher memory v = _voucher(ALICE, 1000 * ONE, keccak256("id"));
        assertEq(bridge.VOUCHER_TYPEHASH(), keccak256("Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)"), "type hash");
        assertEq(bridge.domainSeparator(), _domain(block.chainid, address(bridge)), "domain");
        assertEq(bridge.digest(v), keccak256(abi.encodePacked(hex"1901", _domain(block.chainid, address(bridge)), _structHash(v))), "digest");
        (, string memory name, string memory version, uint256 chainId, address verifying,,) = bridge.eip712Domain();
        assertEq(name, "Stardust Bridge", "name");
        assertEq(version, "1", "version");
        assertEq(chainId, block.chainid, "chain");
        assertEq(verifying, address(bridge), "contract");
    }

    /// The vector the app and the relay share: chain 10143, bridge 0x5FbD…0aa3, 1000 Stardust to 0x7E5F…5Bdf, id 0x0101…,
    /// deadline 2026-01-01. With test_digestIsEip712 this holds the bridge to the same digest.
    function test_sharedVector() public pure {
        StardustBridge.Voucher memory v = _sharedVoucher();
        bytes32 domain = _domain(10143, SHARED_BRIDGE);
        assertEq(
            keccak256("Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)"),
            0x2b7d9577dd226d078a27d8c23d36f7b39d2092822f676dd48fb259326af35332,
            "type hash"
        );
        assertEq(domain, 0x9ec160005453366dba69942a0f3bb4ddf0f86ab1ab0055fe7335915a119695e0, "domain");
        assertEq(keccak256(abi.encodePacked(hex"1901", domain, _structHash(v))), SHARED_DIGEST, "digest");
    }

    /// The shared voucher, signed by the relay's own code (lib/secp256k1.dart signDigest, RFC 6979, key 2) and by the
    /// app's (pointycastle) to the same 65 bytes, is taken by this bridge deployed where the vector says: chain 10143,
    /// at the address Anvil's first account's first contract has. What the relay signs, the contract mints.
    function test_aVoucherTheRelaySignedIsTaken() public {
        vm.chainId(10143);
        vm.warp(DAY_START - 1 hours);
        Stardust t = new Stardust("Stardust", "SDUST", 1_000_000_000 * ONE, address(this));
        vm.prank(ANVIL_FIRST);
        StardustBridge b = new StardustBridge(t, vm.addr(2), GUARDIAN, OWNER, MAX_PER_CLAIM, DAILY_CAP, HARD_DAILY_CAP);
        assertEq(address(b), SHARED_BRIDGE, "deployed where the vector says");
        t.setMinter(address(b));

        StardustBridge.Voucher memory v = _sharedVoucher();
        assertEq(b.domainSeparator(), 0x9ec160005453366dba69942a0f3bb4ddf0f86ab1ab0055fe7335915a119695e0, "the contract's domain");
        assertEq(b.digest(v), SHARED_DIGEST, "the contract's digest");
        vm.prank(RELAYER);
        b.claim(
            v,
            hex"8a0dbcd3d8dc39bbef014b7046b1685339124164bfb5ddb73a8e6b137f35cec02c760ae992945ec1bb3e462c3c33d513d418ea5b0896568f77f86673ccd956091b"
        );
        assertEq(t.balanceOf(v.to), 1000 * ONE, "minted");
        assertTrue(b.isUsed(v.id), "used");
    }

    function _sharedVoucher() internal pure returns (StardustBridge.Voucher memory) {
        return StardustBridge.Voucher({
            to: 0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf,
            amount: 1000 * ONE,
            id: 0x0101010101010101010101010101010101010101010101010101010101010101,
            deadline: 1_767_225_600
        });
    }

    // --- claiming --------------------------------------------------------------------------------------------------

    function test_claimMintsToWhomTheVoucherNames() public {
        StardustBridge.Voucher memory v = _voucher(ALICE, 1000 * ONE, keccak256("one"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectEmit(true, true, false, true, address(bridge));
        emit StardustBridge.Claimed(v.id, ALICE, 1000 * ONE);
        vm.prank(RELAYER); // anyone may send it; only `to` receives
        bridge.claim(v, sig);
        assertEq(token.balanceOf(ALICE), 1000 * ONE, "minted to Alice");
        assertEq(token.balanceOf(RELAYER), 0, "not to whoever sent it");
        assertTrue(bridge.isUsed(v.id), "used");
        assertEq(uint256(bridge.statusOf(v.id)), uint256(bridge.CLAIMED()), "claimed, not cancelled");
        assertEq(bridge.mintable(), DAILY_CAP - 1000 * ONE, "taken from the budget");
    }

    function test_aVoucherIsClaimedOnce() public {
        StardustBridge.Voucher memory v = _voucher(ALICE, 1000 * ONE, keccak256("one"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        bridge.claim(v, sig);
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.VoucherUsed.selector, v.id));
        bridge.claim(v, sig);

        // Nor is its id good for another voucher the signer signed.
        StardustBridge.Voucher memory again = _voucher(ALICE, 5 * ONE, v.id);
        bytes memory sig2 = _sign(again, SIGNER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.VoucherUsed.selector, v.id));
        bridge.claim(again, sig2);
        assertEq(token.balanceOf(ALICE), 1000 * ONE, "minted once");
    }

    function test_aVoucherIsGoodUntilItsDeadlineAndNotAfter() public {
        StardustBridge.Voucher memory v = _voucher(ALICE, ONE, keccak256("late"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.warp(uint256(v.deadline) + 1);
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.VoucherExpired.selector, v.deadline));
        bridge.claim(v, sig);
        vm.warp(v.deadline);
        bridge.claim(v, sig);
        assertEq(token.balanceOf(ALICE), ONE, "the deadline's own second is still good");
    }

    function test_onlyTheSignersVouchers() public {
        StardustBridge.Voucher memory v = _voucher(ALICE, ONE, keccak256("forged"));
        bytes memory sig = _sign(v, OTHER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.WrongSigner.selector, vm.addr(OTHER_KEY)));
        bridge.claim(v, sig);
    }

    function test_aChangedVoucherIsNotTheOneSigned() public {
        StardustBridge.Voucher memory v = _voucher(ALICE, ONE, keccak256("changed"));
        (uint8 pv, bytes32 r, bytes32 s) = vm.sign(SIGNER_KEY, bridge.digest(v));
        v.amount = 50 * ONE;
        address recovered = ecrecover(bridge.digest(v), pv, r, s);
        assertTrue(recovered != signer, "another signer");
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.WrongSigner.selector, recovered));
        bridge.claim(v, abi.encodePacked(r, s, pv));
    }

    function test_theHighSTwinIsRefused() public {
        StardustBridge.Voucher memory v = _voucher(ALICE, ONE, keccak256("malleable"));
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
        StardustBridge.Voucher memory v = _voucher(ALICE, ONE, keccak256("shapes"));
        (uint8 pv, bytes32 r, bytes32 s) = vm.sign(SIGNER_KEY, bridge.digest(v));
        vm.expectRevert(abi.encodeWithSelector(ECDSA.ECDSAInvalidSignatureLength.selector, 64));
        bridge.claim(v, abi.encodePacked(r, s));
        vm.expectRevert(ECDSA.ECDSAInvalidSignature.selector);
        bridge.claim(v, abi.encodePacked(r, s, pv - 27)); // v written 0 or 1
    }

    function test_noRecipientNoAmount() public {
        StardustBridge.Voucher memory v = _voucher(address(0), ONE, keccak256("nobody"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(StardustBridge.NoRecipient.selector);
        bridge.claim(v, sig);
        v = _voucher(ALICE, 0, keccak256("nothing"));
        sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(StardustBridge.NothingToMint.selector);
        bridge.claim(v, sig);
    }

    // --- limits ----------------------------------------------------------------------------------------------------

    function test_perClaimLimit() public {
        StardustBridge.Voucher memory v = _voucher(ALICE, MAX_PER_CLAIM + 1, keccak256("big"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.OverClaimLimit.selector, MAX_PER_CLAIM + 1, MAX_PER_CLAIM));
        bridge.claim(v, sig);
        v = _voucher(ALICE, MAX_PER_CLAIM, keccak256("just"));
        bridge.claim(v, _sign(v, SIGNER_KEY));
        assertEq(token.balanceOf(ALICE), MAX_PER_CLAIM, "the most one voucher may mint");
    }

    function test_theBudgetRefillsAtTheCapsRate() public {
        for (uint256 i = 0; i < DAILY_CAP / MAX_PER_CLAIM; i++) {
            StardustBridge.Voucher memory each = _voucher(ALICE, MAX_PER_CLAIM, bytes32(i + 1));
            bridge.claim(each, _sign(each, SIGNER_KEY));
        }
        assertEq(bridge.mintable(), 0, "the cap minted at once, and no more");

        StardustBridge.Voucher memory v = _voucher(ALICE, MAX_PER_CLAIM, keccak256("one more"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.OverDailyCap.selector, MAX_PER_CLAIM, 0));
        bridge.claim(v, sig);

        // A tenth of a day later, a tenth of the cap: exactly one more voucher of the most.
        vm.warp(NOON + 1 days / 10 - 1);
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.OverDailyCap.selector, MAX_PER_CLAIM, (DAILY_CAP * (1 days / 10 - 1)) / 1 days));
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
            StardustBridge.Voucher memory each = _voucher(ALICE, MAX_PER_CLAIM, bytes32(i + 1));
            bridge.claim(each, _sign(each, SIGNER_KEY));
        }
        vm.warp(DAY_START + 1 days);
        assertEq(bridge.mintable(), DAILY_CAP / 1 days, "a second's refill after midnight");
        StardustBridge.Voucher memory v = _voucher(ALICE, MAX_PER_CLAIM, keccak256("after midnight"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.OverDailyCap.selector, MAX_PER_CLAIM, DAILY_CAP / 1 days));
        bridge.claim(v, sig);
    }

    function test_changingTheCapCountsTheBudgetAtTheOldRateFirst() public {
        StardustBridge.Voucher memory v = _voucher(ALICE, MAX_PER_CLAIM, keccak256("one"));
        bridge.claim(v, _sign(v, SIGNER_KEY));
        assertEq(bridge.mintable(), DAILY_CAP - MAX_PER_CLAIM, "after one");
        // Lowered under what is left: the budget is the new cap at once.
        vm.prank(OWNER);
        bridge.setLimits(MAX_PER_CLAIM, MAX_PER_CLAIM);
        assertEq(bridge.mintable(), MAX_PER_CLAIM, "lowered at once");
        // Raised: no fuller than it was; it fills at the new rate from now.
        vm.prank(OWNER);
        bridge.setLimits(MAX_PER_CLAIM, HARD_DAILY_CAP);
        assertEq(bridge.mintable(), MAX_PER_CLAIM, "raising fills nothing at once");
        vm.warp(NOON + 1 hours);
        assertEq(bridge.mintable(), MAX_PER_CLAIM + HARD_DAILY_CAP / 24, "an hour at the new rate");
    }

    function test_theOwnerSetsLimitsUnderTheHardCap() public {
        vm.expectEmit(false, false, false, true, address(bridge));
        emit StardustBridge.LimitsChanged(10 * ONE, HARD_DAILY_CAP);
        vm.prank(OWNER);
        bridge.setLimits(10 * ONE, HARD_DAILY_CAP);
        assertEq(bridge.maxPerClaim(), 10 * ONE, "per claim");
        assertEq(bridge.dailyMintCap(), HARD_DAILY_CAP, "per day");

        vm.expectRevert(abi.encodeWithSelector(StardustBridge.OverHardCap.selector, HARD_DAILY_CAP + 1, HARD_DAILY_CAP));
        vm.prank(OWNER);
        bridge.setLimits(10 * ONE, HARD_DAILY_CAP + 1);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, GUARDIAN));
        vm.prank(GUARDIAN);
        bridge.setLimits(1, 1);

        StardustBridge.Voucher memory v = _voucher(ALICE, 11 * ONE, keccak256("over the new limit"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.OverClaimLimit.selector, 11 * ONE, 10 * ONE));
        bridge.claim(v, sig);
    }

    function test_constructorChecks() public {
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.OverHardCap.selector, 2, 1));
        new StardustBridge(token, signer, GUARDIAN, OWNER, 1, 2, 1);
        vm.expectRevert(StardustBridge.ZeroAddress.selector);
        new StardustBridge(token, address(0), GUARDIAN, OWNER, 1, 1, 1);
        vm.expectRevert(StardustBridge.ZeroAddress.selector);
        new StardustBridge(token, signer, address(0), OWNER, 1, 1, 1);
        vm.expectRevert(StardustBridge.ZeroAddress.selector);
        new StardustBridge(Stardust(address(0)), signer, GUARDIAN, OWNER, 1, 1, 1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        new StardustBridge(token, signer, GUARDIAN, address(0), 1, 1, 1);
        assertEq(bridge.hardDailyCap(), HARD_DAILY_CAP, "fixed at deploy");
        assertEq(address(bridge.token()), address(token), "token");
        assertEq(bridge.owner(), OWNER, "owner");
        assertEq(bridge.guardian(), GUARDIAN, "guardian");
        assertEq(bridge.signer(), signer, "signer");
    }

    // --- pausing ---------------------------------------------------------------------------------------------------

    function test_theGuardianPausesAndOnlyTheOwnerUnpauses() public {
        StardustBridge.Voucher memory v = _voucher(ALICE, ONE, keccak256("paused"));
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

        vm.expectRevert(abi.encodeWithSelector(StardustBridge.NotGuardianOrOwner.selector, ALICE));
        vm.prank(ALICE);
        bridge.pause();
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.NotGuardianOrOwner.selector, signer));
        vm.prank(signer);
        bridge.pause();
    }

    // --- cancelling ------------------------------------------------------------------------------------------------

    function test_theSignerCancels() public {
        StardustBridge.Voucher memory v = _voucher(ALICE, ONE, keccak256("cancelled"));
        bytes memory sig = _sign(v, SIGNER_KEY);
        vm.expectEmit(true, false, false, false, address(bridge));
        emit StardustBridge.Cancelled(v.id);
        vm.prank(signer);
        bridge.cancel(v.id);
        assertTrue(bridge.isUsed(v.id), "closed");
        assertEq(uint256(bridge.statusOf(v.id)), uint256(bridge.CANCELLED()), "cancelled, not claimed");
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.VoucherUsed.selector, v.id));
        bridge.claim(v, sig);
        assertEq(token.totalSupply(), 0, "nothing minted");
    }

    function test_theOwnerCancelsTooEvenPausedAndNobodyElse() public {
        vm.prank(GUARDIAN);
        bridge.pause();
        vm.prank(OWNER);
        bridge.cancel(keccak256("by the owner"));
        assertTrue(bridge.isUsed(keccak256("by the owner")), "closed while paused");

        vm.expectRevert(abi.encodeWithSelector(StardustBridge.NotSignerOrOwner.selector, ALICE));
        vm.prank(ALICE);
        bridge.cancel(keccak256("by Alice"));
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.NotSignerOrOwner.selector, GUARDIAN));
        vm.prank(GUARDIAN);
        bridge.cancel(keccak256("by the guardian"));
    }

    function test_aClaimedVoucherCanNotBeCancelled() public {
        StardustBridge.Voucher memory v = _voucher(ALICE, ONE, keccak256("claimed"));
        bridge.claim(v, _sign(v, SIGNER_KEY));
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.VoucherUsed.selector, v.id));
        vm.prank(signer);
        bridge.cancel(v.id);
    }

    // --- keys and owners -------------------------------------------------------------------------------------------

    function test_aNewSignerRetiresTheOld() public {
        address next = vm.addr(OTHER_KEY);
        StardustBridge.Voucher memory old = _voucher(ALICE, ONE, keccak256("old key"));
        bytes memory oldSig = _sign(old, SIGNER_KEY);

        vm.expectEmit(true, true, false, false, address(bridge));
        emit StardustBridge.SignerChanged(signer, next);
        vm.prank(OWNER);
        bridge.setSigner(next);

        vm.expectRevert(abi.encodeWithSelector(StardustBridge.WrongSigner.selector, signer));
        bridge.claim(old, oldSig);
        StardustBridge.Voucher memory fresh = _voucher(ALICE, ONE, keccak256("new key"));
        bridge.claim(fresh, _sign(fresh, OTHER_KEY));
        assertEq(token.balanceOf(ALICE), ONE, "the new key's voucher");

        vm.expectRevert(StardustBridge.ZeroAddress.selector);
        vm.prank(OWNER);
        bridge.setSigner(address(0));
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, next));
        vm.prank(next);
        bridge.setSigner(next);
    }

    function test_aNewGuardian() public {
        vm.expectEmit(true, true, false, false, address(bridge));
        emit StardustBridge.GuardianChanged(GUARDIAN, ALICE);
        vm.prank(OWNER);
        bridge.setGuardian(ALICE);
        vm.prank(ALICE);
        bridge.pause();
        vm.prank(OWNER);
        bridge.unpause();
        vm.expectRevert(abi.encodeWithSelector(StardustBridge.NotGuardianOrOwner.selector, GUARDIAN));
        vm.prank(GUARDIAN);
        bridge.pause();
        vm.expectRevert(StardustBridge.ZeroAddress.selector);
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

        vm.expectRevert(StardustBridge.OwnerRequired.selector);
        vm.prank(ALICE);
        bridge.renounceOwnership();
        assertEq(bridge.owner(), ALICE, "still owned");
    }
}
