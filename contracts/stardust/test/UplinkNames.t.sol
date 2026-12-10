// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

import {UplinkNames} from "../src/UplinkNames.sol";
import {TestBase} from "./Vm.sol";

/// @notice What the tests need beyond the contract: a record put in place for a key whose secret only the app's
/// vectors had (the move statements' old key), and the signature check on its own.
contract UplinkNamesHarness is UplinkNames {
    constructor(address owner_, address guardian_) UplinkNames(owner_, guardian_) {}

    function seed(bytes32 nameKey, uint8 prefix, bytes32 x) external {
        bytes16 id = idOf(prefix, x);
        _records[nameKey] = Record({x: x, prefix: prefix, since: uint64(block.timestamp), id: id});
        nameOf[id] = nameKey;
    }

    function check(bytes memory message, bytes32 r, bytes32 s, bytes32 x, bytes32 y) external view {
        _check(message, r, s, x, y);
    }
}

/// @notice Usernames as records: claimed and released only with the identity key's own P-256 signature, claims and
/// moves sent only by the registrar, a move only with the app's `ghost-move v1` statement (held to the app's own
/// test/vectors/move_v1.json), the owner taking a name back only after its notice, and the roles. The claim and release
/// bytes are held to test/vectors/name_chain_v1.json, which the relay and the app are held to too.
contract UplinkNamesTest is TestBase {
    uint256 internal constant NOON = 1_767_225_600 + 12 hours;

    address internal constant OWNER = address(0x0E);
    address internal constant GUARDIAN = address(0x6A);
    address internal constant REGISTRAR = address(0x9A);
    address internal constant BOB = address(0xB0);

    uint256 internal constant ALICE = 0xA11CE;
    uint256 internal constant CAROL = 0xCA201;

    bytes32 internal constant MATT = 0x8447b2b98167f944b326bc5c66f58dd588f642cbd0ae02824c5b7f55d36bb9ee; // sha256("ghost-name v1|matt")
    bytes32 internal constant OTHER = 0x9375a1ef16684140f5fc616e6c1f99536c66e15867503a03fecd51cddcce117b; // sha256("ghost-name v1|other")

    // test/vectors/name_chain_v1.json: chain 10143, contract 0x5FbDB2315678afecb367f032d93F642f64180aa3, key 0xa11ce.
    address internal constant SHARED = 0x5FbDB2315678afecb367f032d93F642f64180aa3;
    bytes internal constant SHARED_CLAIM =
        hex"67686f73742d6e616d652d636861696e2076310a000000000000000000000000000000000000000000000000000000000000279f5fbdb2315678afecb367f032d93f642f64180aa3018447b2b98167f944b326bc5c66f58dd588f642cbd0ae02824c5b7f55d36bb9ee027268876e19db7d7a651d55d5f3cd08b0f14f0f2d99ac383d56e705cc58b2de090000000000000000000000006955b900";
    bytes32 internal constant SHARED_R = 0xdfbf91b0ad7a80cbe278b176c2c074edc9960d1ab15fb91d11e155cbf96b29b4;
    bytes32 internal constant SHARED_S = 0x69ea3d7b65d276bafe973dba8aaf552807f1c70e522b951d7310eb3b7b65848e;
    bytes32 internal constant SHARED_S_HIGH = 0x9615c2839a2d89460168c2457550aad7b4f5339f54ec096780a8df8780fda0c3;
    bytes32 internal constant ALICE_X = 0x7268876e19db7d7a651d55d5f3cd08b0f14f0f2d99ac383d56e705cc58b2de09;
    bytes32 internal constant ALICE_Y = 0x272f3460d10844d9d8a77c0f6f5754c8e1c7fa3a58c6671f9199d8710af43878;
    bytes16 internal constant ALICE_ID = bytes16(0xb9ca0ffbbd8ccb7fcbcff12bfe5194e4);

    // test/vectors/move_v1.json's clock.
    uint256 internal constant MOVE_NOW = 1_796_558_400;

    UplinkNamesHarness internal names;

    function setUp() public {
        vm.warp(NOON);
        names = new UplinkNamesHarness(OWNER, GUARDIAN);
        vm.prank(OWNER);
        names.setRegistrar(REGISTRAR);
    }

    // --- helpers ----------------------------------------------------------------------------------------------------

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

    function _sign(uint256 secret, uint8 op, bytes32 nameKey, uint64 nonce, uint64 deadline)
        internal
        view
        returns (bytes32 r, bytes32 s)
    {
        (bytes32 x, bytes32 y) = _key(secret);
        return vm.signP256(secret, sha256(names.signedBytes(op, nameKey, _prefix(y), x, nonce, deadline)));
    }

    function _claim(uint256 secret, bytes32 nameKey) internal {
        (bytes32 x, bytes32 y) = _key(secret);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(secret, names.CLAIM(), nameKey, names.nonceOf(names.idOf(_prefix(y), x)), deadline);
        vm.prank(REGISTRAR);
        names.claim(nameKey, x, y, deadline, r, s);
    }

    function _release(uint256 secret, bytes32 nameKey) internal {
        (, bytes32 y) = _key(secret);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(secret, names.RELEASE(), nameKey, names.nonceOf(_id(secret)), deadline);
        vm.prank(BOB);
        names.release(nameKey, y, deadline, r, s);
    }

    function _holder(bytes32 nameKey) internal view returns (bytes16 id) {
        (, id,) = names.holderOf(nameKey);
    }

    // --- the shared vector ------------------------------------------------------------------------------------------

    function test_theSharedClaimIsLaidOutAsSigned() public view {
        bytes memory laid = abi.encodePacked(
            names.WORDS(), uint256(10143), SHARED, uint8(1), MATT, uint8(2), ALICE_X, uint64(0), uint64(1767225600)
        );
        assertEq(keccak256(laid), keccak256(SHARED_CLAIM), "the vector's bytes");
        (bytes32 x, bytes32 y) = _key(ALICE);
        assertEq(x, ALICE_X, "alice's x");
        assertEq(y, ALICE_Y, "alice's y");
        assertEq(bytes32(names.idOf(2, ALICE_X)), bytes32(ALICE_ID), "alice's id");
    }

    function test_theContractSignsTheSameLayoutAtItsOwnAddress() public {
        vm.chainId(10143);
        bytes memory own = names.signedBytes(1, MATT, 2, ALICE_X, 0, 1767225600);
        bytes memory want = abi.encodePacked(
            names.WORDS(), uint256(10143), address(names), uint8(1), MATT, uint8(2), ALICE_X, uint64(0), uint64(1767225600)
        );
        assertEq(keccak256(own), keccak256(want), "signedBytes");
    }

    function test_theSharedSignatureChecksEitherS() public view {
        names.check(SHARED_CLAIM, SHARED_R, SHARED_S, ALICE_X, ALICE_Y);
        names.check(SHARED_CLAIM, SHARED_R, SHARED_S_HIGH, ALICE_X, ALICE_Y);
    }

    function test_theSharedSignatureFailsOnOtherBytes() public {
        bytes memory other = abi.encodePacked(SHARED_CLAIM, uint8(0));
        vm.expectRevert(UplinkNames.BadSignature.selector);
        names.check(other, SHARED_R, SHARED_S, ALICE_X, ALICE_Y);
    }

    // --- claims -----------------------------------------------------------------------------------------------------

    function test_aSignedClaimIsHeld() public {
        _claim(ALICE, MATT);
        (bytes memory key, bytes16 id, uint64 since) = names.holderOf(MATT);
        assertEq(keccak256(key), keccak256(abi.encodePacked(uint8(2), ALICE_X)), "key");
        assertEq(bytes32(id), bytes32(ALICE_ID), "id");
        assertEq(uint256(since), NOON, "since");
        assertEq(names.nameOf(ALICE_ID), MATT, "nameOf");
        assertEq(uint256(names.nonceOf(ALICE_ID)), 1, "nonce used");
    }

    function test_onlyTheRegistrarClaims() public {
        (bytes32 x, bytes32 y) = _key(ALICE);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(ALICE, 1, MATT, 0, deadline);
        vm.prank(BOB);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.NotRegistrar.selector, BOB));
        names.claim(MATT, x, y, deadline, r, s);
    }

    function test_aClaimPastItsDeadlineIsRefused() public {
        (bytes32 x, bytes32 y) = _key(ALICE);
        uint64 deadline = uint64(block.timestamp - 1);
        (bytes32 r, bytes32 s) = _sign(ALICE, 1, MATT, 0, deadline);
        vm.prank(REGISTRAR);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.Expired.selector, deadline));
        names.claim(MATT, x, y, deadline, r, s);
    }

    function test_aClaimSignedByAnotherKeyIsRefused() public {
        (bytes32 x, bytes32 y) = _key(ALICE);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(CAROL, 1, MATT, 0, deadline);
        vm.prank(REGISTRAR);
        vm.expectRevert(UplinkNames.BadSignature.selector);
        names.claim(MATT, x, y, deadline, r, s);
    }

    function test_aClaimSignedForAnotherNameIsRefused() public {
        (bytes32 x, bytes32 y) = _key(ALICE);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(ALICE, 1, OTHER, 0, deadline);
        vm.prank(REGISTRAR);
        vm.expectRevert(UplinkNames.BadSignature.selector);
        names.claim(MATT, x, y, deadline, r, s);
    }

    function test_aReleaseSignatureIsNotAClaim() public {
        (bytes32 x, bytes32 y) = _key(ALICE);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(ALICE, 2, MATT, 0, deadline);
        vm.prank(REGISTRAR);
        vm.expectRevert(UplinkNames.BadSignature.selector);
        names.claim(MATT, x, y, deadline, r, s);
    }

    function test_aKeyOffTheCurveIsRefused() public {
        (bytes32 x, bytes32 y) = _key(ALICE);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(ALICE, 1, MATT, 0, deadline);
        vm.prank(REGISTRAR);
        vm.expectRevert(UplinkNames.BadKey.selector);
        names.claim(MATT, x, bytes32(uint256(y) ^ 4), deadline, r, s);
    }

    function test_aNameAnotherHoldsIsTaken() public {
        _claim(ALICE, MATT);
        (bytes32 x, bytes32 y) = _key(CAROL);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(CAROL, 1, MATT, 0, deadline);
        vm.prank(REGISTRAR);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.Taken.selector, MATT, ALICE_ID));
        names.claim(MATT, x, y, deadline, r, s);
    }

    function test_claimingTheNameHeldAgainIsRefused() public {
        _claim(ALICE, MATT);
        (bytes32 x, bytes32 y) = _key(ALICE);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(ALICE, 1, MATT, 1, deadline);
        vm.prank(REGISTRAR);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.AlreadyHeld.selector, MATT));
        names.claim(MATT, x, y, deadline, r, s);
    }

    function test_aSecondNameLetsTheFirstGo() public {
        _claim(ALICE, MATT);
        _claim(ALICE, OTHER);
        assertEq(bytes32(_holder(MATT)), bytes32(0), "the first let go");
        assertEq(bytes32(_holder(OTHER)), bytes32(ALICE_ID), "the second held");
        assertEq(names.nameOf(ALICE_ID), OTHER, "nameOf");
    }

    function test_aClaimCantBePlayedBack() public {
        (bytes32 x, bytes32 y) = _key(ALICE);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(ALICE, 1, MATT, 0, deadline);
        vm.prank(REGISTRAR);
        names.claim(MATT, x, y, deadline, r, s);
        _release(ALICE, MATT);
        vm.prank(REGISTRAR);
        vm.expectRevert(UplinkNames.BadSignature.selector);
        names.claim(MATT, x, y, deadline, r, s);
    }

    // --- releases ---------------------------------------------------------------------------------------------------

    function test_anyoneSendsTheHoldersRelease() public {
        _claim(ALICE, MATT);
        _release(ALICE, MATT);
        assertEq(bytes32(_holder(MATT)), bytes32(0), "let go");
        assertEq(names.nameOf(ALICE_ID), bytes32(0), "nameOf");
        assertEq(uint256(names.nonceOf(ALICE_ID)), 2, "nonce used");
        _claim(CAROL, MATT);
        assertEq(bytes32(_holder(MATT)), bytes32(_id(CAROL)), "free for the next");
    }

    function test_aReleaseTakesTheHighS() public {
        _claim(ALICE, MATT);
        (, bytes32 y) = _key(ALICE);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(ALICE, 2, MATT, 1, deadline);
        uint256 n = 0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551;
        names.release(MATT, y, deadline, r, bytes32(n - uint256(s)));
        assertEq(bytes32(_holder(MATT)), bytes32(0), "let go");
    }

    function test_aReleaseByAnotherKeyIsRefused() public {
        _claim(ALICE, MATT);
        (, bytes32 y) = _key(ALICE);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(CAROL, 2, MATT, 1, deadline);
        vm.expectRevert(UplinkNames.BadSignature.selector);
        names.release(MATT, y, deadline, r, s);
    }

    function test_aReleaseWithTheOtherYIsRefused() public {
        _claim(ALICE, MATT);
        (, bytes32 y) = _key(ALICE);
        uint256 p = 0xffffffff00000001000000000000000000000000ffffffffffffffffffffffff;
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(ALICE, 2, MATT, 1, deadline);
        vm.expectRevert(UplinkNames.BadKey.selector);
        names.release(MATT, bytes32(p - uint256(y)), deadline, r, s);
    }

    function test_releasingNobodysNameIsRefused() public {
        (, bytes32 y) = _key(ALICE);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.NotHeld.selector, MATT));
        names.release(MATT, y, uint64(block.timestamp + 1), bytes32(uint256(1)), bytes32(uint256(1)));
    }

    function test_aReleaseCantBePlayedBack() public {
        _claim(ALICE, MATT);
        (, bytes32 y) = _key(ALICE);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(ALICE, 2, MATT, 1, deadline);
        names.release(MATT, y, deadline, r, s);
        _claim(ALICE, MATT);
        vm.expectRevert(UplinkNames.BadSignature.selector);
        names.release(MATT, y, deadline, r, s);
    }

    // --- moves (test/vectors/move_v1.json) --------------------------------------------------------------------------

    function _seedOld() internal {
        UplinkNames.Move memory m = _mv0();
        names.seed(MATT, _prefix(m.okY), m.okX);
        vm.warp(MOVE_NOW);
    }

    function test_aMoveTheAppMadeHandsTheNameOn() public {
        _seedOld();
        UplinkNames.Move memory m = _mv0();
        vm.prank(REGISTRAR);
        names.move(m);
        (bytes memory key, bytes16 id, uint64 since) = names.holderOf(MATT);
        assertEq(bytes32(id), bytes32(m.n), "the new id");
        assertEq(keccak256(key), keccak256(abi.encodePacked(_prefix(m.nkY), m.nkX)), "the new key");
        assertEq(uint256(since), uint256(m.t) / 1000, "since the statement");
        assertTrue(names.retired(m.o), "the old retired");
        assertEq(names.nameOf(m.o), bytes32(0), "the old holds nothing");
        assertEq(names.nameOf(m.n), MATT, "the new holds it");
    }

    function test_aMoveFromAnUnlistedDeviceHandsTheNameOn() public {
        _seedOld();
        vm.prank(REGISTRAR);
        names.move(_mv1());
        assertEq(bytes32(_holder(MATT)), bytes32(_mv1().n), "moved");
    }

    function test_onlyTheRegistrarMoves() public {
        _seedOld();
        UplinkNames.Move memory m = _mv0();
        vm.prank(BOB);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.NotRegistrar.selector, BOB));
        names.move(m);
    }

    function test_aRaceAfterTheMoveFindsNothing() public {
        _seedOld();
        vm.prank(REGISTRAR);
        names.move(_mv0());
        UplinkNames.Move memory race = _mv2();
        vm.prank(REGISTRAR);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.NotHeld.selector, bytes32(race.o)));
        names.move(race);
    }

    function test_aMoveCantBePlayedBackAndTheOldKeyCantClaim() public {
        _seedOld();
        UplinkNames.Move memory m = _mv0();
        vm.prank(REGISTRAR);
        names.move(m);
        vm.prank(REGISTRAR);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.NotHeld.selector, bytes32(m.o)));
        names.move(m);
        vm.prank(REGISTRAR);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.Retired.selector, m.o));
        names.claim(OTHER, m.okX, m.okY, uint64(block.timestamp + 1), bytes32(uint256(1)), bytes32(uint256(1)));
    }

    function test_aMoveLetsGoTheNameTheNewKeysHeld() public {
        _seedOld();
        UplinkNames.Move memory m = _mv0();
        names.seed(OTHER, _prefix(m.nkY), m.nkX);
        vm.prank(REGISTRAR);
        names.move(m);
        assertEq(bytes32(_holder(OTHER)), bytes32(0), "theirs let go");
        assertEq(bytes32(_holder(MATT)), bytes32(m.n), "the moved one held");
    }

    function test_aMoveOfNoNameIsRefused() public {
        vm.warp(MOVE_NOW);
        UplinkNames.Move memory m = _mv0();
        vm.prank(REGISTRAR);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.NotHeld.selector, bytes32(m.o)));
        names.move(m);
    }

    function _refused(UplinkNames.Move memory m, bytes memory err) internal {
        vm.prank(REGISTRAR);
        vm.expectRevert(err);
        names.move(m);
    }

    function test_theVectorsBadMovesAreRefused() public {
        _seedOld();
        bytes memory bad = abi.encodeWithSelector(UplinkNames.BadSignature.selector);
        _refused(_mv5(), abi.encodeWithSelector(UplinkNames.BadMove.selector, "device"));
        _refused(_mv6(), abi.encodeWithSelector(UplinkNames.BadMove.selector, "same"));
        _refused(_mv7(), abi.encodeWithSelector(UplinkNames.BadMove.selector, "name"));
        _refused(_mv8(), abi.encodeWithSelector(UplinkNames.BadMove.selector, "name"));
        _refused(_mv9(), abi.encodeWithSelector(UplinkNames.BadMove.selector, "future"));
        _refused(_mv10(), bad);
        _refused(_mv11(), bad);
        _refused(_mv12(), bad);
        _refused(_mv13(), bad);
        _refused(_mv14(), bad);
        _refused(_mv15(), bad);
        assertEq(bytes32(_holder(MATT)), bytes32(_mv0().o), "still the old");
    }

    function test_aMoveToARetiredKeyIsRefused() public {
        _seedOld();
        UplinkNames.Move memory m = _mv0();
        vm.prank(REGISTRAR);
        names.move(m);
        // The new keys hold it now; seed the old keys a name again as if from before, and try moving to the retired.
        names.seed(OTHER, _prefix(m.nkY), m.nkX);
        UplinkNames.Move memory back = _mv0();
        (back.o, back.n) = (back.n, back.o);
        (back.okX, back.nkX) = (back.nkX, back.okX);
        (back.okY, back.nkY) = (back.nkY, back.okY);
        vm.prank(REGISTRAR);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.Retired.selector, m.o));
        names.move(back);
    }

    // --- the owner taking a name back -------------------------------------------------------------------------------

    function test_aNameIsTakenBackOnlyAfterItsNotice() public {
        _claim(ALICE, MATT);
        vm.prank(OWNER);
        names.announceRevoke(MATT);
        assertEq(names.revokeAt(MATT), NOON + 7 days, "notice");
        vm.warp(NOON + 7 days - 1);
        vm.prank(OWNER);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.NoticeRunning.selector, NOON + 7 days));
        names.revoke(MATT);
        vm.warp(NOON + 7 days);
        vm.prank(OWNER);
        names.revoke(MATT);
        assertEq(bytes32(_holder(MATT)), bytes32(0), "taken back");
        assertEq(names.nameOf(ALICE_ID), bytes32(0), "nameOf");
    }

    function test_onlyTheOwnerTakesNamesBack() public {
        _claim(ALICE, MATT);
        vm.prank(REGISTRAR);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, REGISTRAR));
        names.announceRevoke(MATT);
    }

    function test_aCancelledNoticeTakesNothing() public {
        _claim(ALICE, MATT);
        vm.startPrank(OWNER);
        names.announceRevoke(MATT);
        names.cancelRevoke(MATT);
        vm.warp(NOON + 8 days);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.NoNotice.selector, MATT));
        names.revoke(MATT);
        vm.stopPrank();
    }

    function test_aNoticeEndsWithTheHoldersRelease() public {
        _claim(ALICE, MATT);
        vm.prank(OWNER);
        names.announceRevoke(MATT);
        _release(ALICE, MATT);
        _claim(CAROL, MATT);
        vm.warp(NOON + 8 days);
        vm.prank(OWNER);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.NoNotice.selector, MATT));
        names.revoke(MATT);
    }

    // --- roles and pausing ------------------------------------------------------------------------------------------

    function test_aSecondRegistrarWaitsAWeek() public {
        vm.prank(OWNER);
        names.setRegistrar(BOB);
        assertEq(names.registrar(), REGISTRAR, "not yet");
        vm.warp(NOON + 7 days - 1);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.RoleNotReady.selector, BOB, NOON + 7 days));
        names.acceptRegistrar();
        vm.warp(NOON + 7 days);
        names.acceptRegistrar();
        assertEq(names.registrar(), BOB, "after the week");
    }

    function test_theRegistrarIsTakenAwayAtOnceAndComesBackOnlyAfterAWeek() public {
        vm.prank(OWNER);
        names.setRegistrar(address(0));
        assertEq(names.registrar(), address(0), "gone");
        vm.prank(OWNER);
        names.setRegistrar(REGISTRAR);
        assertEq(names.registrar(), address(0), "still waiting");
        assertEq(names.pendingRegistrar(), REGISTRAR, "pending");
    }

    function test_theGuardianPausesAndOnlyTheOwnerUnpauses() public {
        _claim(ALICE, MATT);
        vm.prank(GUARDIAN);
        names.pause();
        (bytes32 x, bytes32 y) = _key(CAROL);
        uint64 deadline = uint64(block.timestamp + 1 hours);
        (bytes32 r, bytes32 s) = _sign(CAROL, 1, OTHER, 0, deadline);
        vm.prank(REGISTRAR);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        names.claim(OTHER, x, y, deadline, r, s);
        (, bytes32 ay) = _key(ALICE);
        (bytes32 rr, bytes32 rs) = _sign(ALICE, 2, MATT, 1, deadline);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        names.release(MATT, ay, deadline, rr, rs);
        vm.prank(GUARDIAN);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, GUARDIAN));
        names.unpause();
        vm.prank(OWNER);
        names.unpause();
        vm.prank(REGISTRAR);
        names.claim(OTHER, x, y, deadline, r, s);
        assertEq(bytes32(_holder(OTHER)), bytes32(_id(CAROL)), "claimed after");
    }

    function test_nobodyElsePauses() public {
        vm.prank(BOB);
        vm.expectRevert(abi.encodeWithSelector(UplinkNames.NotGuardianOrOwner.selector, BOB));
        names.pause();
    }

    // --- the app's move statements, from test/vectors/move_v1.json --------------------------------------------------

    // good made on a listed device
    function _mv0() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x52f50667e2ca598ce63152e112e1de9a), nkX: 0xd65a93977caa3d1b081852ff57a79e465f1660577304baead505dd3a48589cf3, nkY: 0x50185e895372df6221ea3a137557e473fddb6755f05bd507c3c533fce9c91285, t: 1796554800000, d: bytes("abababababababababababababababab"), soR: 0x09770bbbfe6787957b82438ca486cb28fe62ef62adc763e62857db7be1596ad5, soS: 0x95035be80a2986745f18153c6b3c58bc673da8a0bff8af463328b626101e3ea0, snR: 0xbabf789f153fe2ce15fc3dc6af724273d491e8ea6e4035ecdadf965e34356636, snS: 0x2d1de34efcbc396cf56d0685aaae4a5d3933a88fdaf59521991e63ca68c9ac31});
    }

    // good made on a device not on the list
    function _mv1() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x52f50667e2ca598ce63152e112e1de9a), nkX: 0xd65a93977caa3d1b081852ff57a79e465f1660577304baead505dd3a48589cf3, nkY: 0x50185e895372df6221ea3a137557e473fddb6755f05bd507c3c533fce9c91285, t: 1796554800000, d: bytes(""), soR: 0x2b63c8ba8f34cdc887bdf69aad594b2f85088438d95dc7a202f2b39437fad92a, soS: 0x2fd80351309b568934ab696ecbf84044012b39d34e839db738b9751d0009d4e8, snR: 0x272f6ad690e020796f9ed61fade390ec313e4164eb2b5ca25c7e77a7bc9f62d7, snS: 0xa3ebf0e3e6589d7ba11d6b603b05267e29adea63642c173bc01c4957695c4a9c});
    }

    // good the same old keys moved to someone else's (a race; valid on its own)
    function _mv2() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x7d936993a368a6a5b4e232914bdd032a), nkX: 0x2464a2f8813e007299b9c0beef9c8d6d8d17470b32bba0329c145f0cfc60b683, nkY: 0xf831a35205868db984da728a6a0e1129e8940e8b735798e65360dada93457645, t: 1796554860000, d: bytes(""), soR: 0xc713eabf0a6e38acd6fa3acbe1b02a0dd7f9efac1ed6eff00542b9c7b6391919, soS: 0x2044696545b024da397103442864747e38a8be730c7a8620965d9b2fa388f848, snR: 0xf41053eafbab5da577b82e46521f0043304f0669ac2172e5c8f62074fdcc0664, snS: 0x02d500dcc71b144552e1b0c0b870d487e385e2a89b072f93741e06fd696cc087});
    }

    // bad:shape a device id that isn't one
    function _mv5() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x52f50667e2ca598ce63152e112e1de9a), nkX: 0xd65a93977caa3d1b081852ff57a79e465f1660577304baead505dd3a48589cf3, nkY: 0x50185e895372df6221ea3a137557e473fddb6755f05bd507c3c533fce9c91285, t: 1796554800000, d: bytes("phone"), soR: 0x09770bbbfe6787957b82438ca486cb28fe62ef62adc763e62857db7be1596ad5, soS: 0x95035be80a2986745f18153c6b3c58bc673da8a0bff8af463328b626101e3ea0, snR: 0xbabf789f153fe2ce15fc3dc6af724273d491e8ea6e4035ecdadf965e34356636, snS: 0x2d1de34efcbc396cf56d0685aaae4a5d3933a88fdaf59521991e63ca68c9ac31});
    }

    // bad:shape moved to itself
    function _mv6() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x5d2e88780d378f3435118e2051971d6d), nkX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, nkY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, t: 1796554800000, d: bytes("abababababababababababababababab"), soR: 0x09770bbbfe6787957b82438ca486cb28fe62ef62adc763e62857db7be1596ad5, soS: 0x95035be80a2986745f18153c6b3c58bc673da8a0bff8af463328b626101e3ea0, snR: 0xbabf789f153fe2ce15fc3dc6af724273d491e8ea6e4035ecdadf965e34356636, snS: 0x2d1de34efcbc396cf56d0685aaae4a5d3933a88fdaf59521991e63ca68c9ac31});
    }

    // bad:name the old name not its key's
    function _mv7() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x7d936993a368a6a5b4e232914bdd032a), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x52f50667e2ca598ce63152e112e1de9a), nkX: 0xd65a93977caa3d1b081852ff57a79e465f1660577304baead505dd3a48589cf3, nkY: 0x50185e895372df6221ea3a137557e473fddb6755f05bd507c3c533fce9c91285, t: 1796554800000, d: bytes("abababababababababababababababab"), soR: 0x09770bbbfe6787957b82438ca486cb28fe62ef62adc763e62857db7be1596ad5, soS: 0x95035be80a2986745f18153c6b3c58bc673da8a0bff8af463328b626101e3ea0, snR: 0xbabf789f153fe2ce15fc3dc6af724273d491e8ea6e4035ecdadf965e34356636, snS: 0x2d1de34efcbc396cf56d0685aaae4a5d3933a88fdaf59521991e63ca68c9ac31});
    }

    // bad:name the new name not its key's
    function _mv8() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x7d936993a368a6a5b4e232914bdd032a), nkX: 0xd65a93977caa3d1b081852ff57a79e465f1660577304baead505dd3a48589cf3, nkY: 0x50185e895372df6221ea3a137557e473fddb6755f05bd507c3c533fce9c91285, t: 1796554800000, d: bytes("abababababababababababababababab"), soR: 0x09770bbbfe6787957b82438ca486cb28fe62ef62adc763e62857db7be1596ad5, soS: 0x95035be80a2986745f18153c6b3c58bc673da8a0bff8af463328b626101e3ea0, snR: 0xbabf789f153fe2ce15fc3dc6af724273d491e8ea6e4035ecdadf965e34356636, snS: 0x2d1de34efcbc396cf56d0685aaae4a5d3933a88fdaf59521991e63ca68c9ac31});
    }

    // bad:future made eleven minutes ahead of the clock
    function _mv9() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x52f50667e2ca598ce63152e112e1de9a), nkX: 0xd65a93977caa3d1b081852ff57a79e465f1660577304baead505dd3a48589cf3, nkY: 0x50185e895372df6221ea3a137557e473fddb6755f05bd507c3c533fce9c91285, t: 1796559060000, d: bytes(""), soR: 0x8a046eeece1f52f338c91db9b40e41733326d74f28935da1eafde5585e6040be, soS: 0x2ae9092b74102defe34a2c1693af5e6c7bf9e2dba79027885ceb240a3b7bb5ff, snR: 0x91cdda60bf11f7f315c1bc01b6f9137cea58b77f7051ab2e84eb15500820f0ad, snS: 0x83a19abf68db0dc17644632e11387faed246dbe2a00cb1aff25ea86f3fc4436e});
    }

    // bad:signature the time changed after it was signed
    function _mv10() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x52f50667e2ca598ce63152e112e1de9a), nkX: 0xd65a93977caa3d1b081852ff57a79e465f1660577304baead505dd3a48589cf3, nkY: 0x50185e895372df6221ea3a137557e473fddb6755f05bd507c3c533fce9c91285, t: 1796554800001, d: bytes("abababababababababababababababab"), soR: 0x09770bbbfe6787957b82438ca486cb28fe62ef62adc763e62857db7be1596ad5, soS: 0x95035be80a2986745f18153c6b3c58bc673da8a0bff8af463328b626101e3ea0, snR: 0xbabf789f153fe2ce15fc3dc6af724273d491e8ea6e4035ecdadf965e34356636, snS: 0x2d1de34efcbc396cf56d0685aaae4a5d3933a88fdaf59521991e63ca68c9ac31});
    }

    // bad:signature the device changed after it was signed
    function _mv11() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x52f50667e2ca598ce63152e112e1de9a), nkX: 0xd65a93977caa3d1b081852ff57a79e465f1660577304baead505dd3a48589cf3, nkY: 0x50185e895372df6221ea3a137557e473fddb6755f05bd507c3c533fce9c91285, t: 1796554800000, d: bytes(""), soR: 0x09770bbbfe6787957b82438ca486cb28fe62ef62adc763e62857db7be1596ad5, soS: 0x95035be80a2986745f18153c6b3c58bc673da8a0bff8af463328b626101e3ea0, snR: 0xbabf789f153fe2ce15fc3dc6af724273d491e8ea6e4035ecdadf965e34356636, snS: 0x2d1de34efcbc396cf56d0685aaae4a5d3933a88fdaf59521991e63ca68c9ac31});
    }

    // bad:signature the new key swapped for another
    function _mv12() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x7d936993a368a6a5b4e232914bdd032a), nkX: 0x2464a2f8813e007299b9c0beef9c8d6d8d17470b32bba0329c145f0cfc60b683, nkY: 0xf831a35205868db984da728a6a0e1129e8940e8b735798e65360dada93457645, t: 1796554800000, d: bytes("abababababababababababababababab"), soR: 0x09770bbbfe6787957b82438ca486cb28fe62ef62adc763e62857db7be1596ad5, soS: 0x95035be80a2986745f18153c6b3c58bc673da8a0bff8af463328b626101e3ea0, snR: 0xbabf789f153fe2ce15fc3dc6af724273d491e8ea6e4035ecdadf965e34356636, snS: 0x2d1de34efcbc396cf56d0685aaae4a5d3933a88fdaf59521991e63ca68c9ac31});
    }

    // bad:signature the old signature broken
    function _mv13() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x52f50667e2ca598ce63152e112e1de9a), nkX: 0xd65a93977caa3d1b081852ff57a79e465f1660577304baead505dd3a48589cf3, nkY: 0x50185e895372df6221ea3a137557e473fddb6755f05bd507c3c533fce9c91285, t: 1796554800000, d: bytes("abababababababababababababababab"), soR: 0x09770bbbfe6787957b82428ca486cb28fe62ef62adc763e62857db7be1596ad5, soS: 0x95035be80a2986745f18153c6b3c58bc673da8a0bff8af463328b626101e3ea0, snR: 0xbabf789f153fe2ce15fc3dc6af724273d491e8ea6e4035ecdadf965e34356636, snS: 0x2d1de34efcbc396cf56d0685aaae4a5d3933a88fdaf59521991e63ca68c9ac31});
    }

    // bad:signature the new signature broken
    function _mv14() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x52f50667e2ca598ce63152e112e1de9a), nkX: 0xd65a93977caa3d1b081852ff57a79e465f1660577304baead505dd3a48589cf3, nkY: 0x50185e895372df6221ea3a137557e473fddb6755f05bd507c3c533fce9c91285, t: 1796554800000, d: bytes("abababababababababababababababab"), soR: 0x09770bbbfe6787957b82438ca486cb28fe62ef62adc763e62857db7be1596ad5, soS: 0x95035be80a2986745f18153c6b3c58bc673da8a0bff8af463328b626101e3ea0, snR: 0xbabf789f153fe2ce15fc3cc6af724273d491e8ea6e4035ecdadf965e34356636, snS: 0x2d1de34efcbc396cf56d0685aaae4a5d3933a88fdaf59521991e63ca68c9ac31});
    }

    // bad:signature the new key countersigned another old signature
    function _mv15() internal pure returns (UplinkNames.Move memory) {
        return UplinkNames.Move({o: bytes16(0x5d2e88780d378f3435118e2051971d6d), okX: 0x462dba1ae4fc1a968b4dacf20cdd6dbe1fae34aa971514a63d3405c3d1cfd383, okY: 0xb58bbb08c13383428c5853c71c4c851e134b056821e468fe0a977abf4313dde1, n: bytes16(0x52f50667e2ca598ce63152e112e1de9a), nkX: 0xd65a93977caa3d1b081852ff57a79e465f1660577304baead505dd3a48589cf3, nkY: 0x50185e895372df6221ea3a137557e473fddb6755f05bd507c3c533fce9c91285, t: 1796554800000, d: bytes("abababababababababababababababab"), soR: 0x09770bbbfe6787957b82438ca486cb28fe62ef62adc763e62857db7be1596ad5, soS: 0x95035be80a2986745f18153c6b3c58bc673da8a0bff8af463328b626101e3ea0, snR: 0x272f6ad690e020796f9ed61fade390ec313e4164eb2b5ca25c7e77a7bc9f62d7, snS: 0xa3ebf0e3e6589d7ba11d6b603b05267e29adea63642c173bc01c4957695c4a9c});
    }
}
