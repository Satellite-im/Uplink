// SPDX-License-Identifier: AGPL-3.0-only
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {Nonces} from "@openzeppelin/contracts/utils/Nonces.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

import {StardustV2} from "../src/StardustV2.sol";
import {TestBase} from "./Vm.sol";

/// @notice Stardust v2: signed spends and sends that only the spender submits, once each, in nonce order, by their
/// deadline; the spender and minter named at once the first time and after a week every other; the guardian pauses.
/// The digests are held to EIP-712 written out by hand, and to the vectors the relay (test/stardust_v2_test.dart) and
/// the app (test/stardust_v2_sign_test.dart) are held to.
contract StardustV2Test is TestBase {
    uint256 internal constant ONE = 1e18;
    uint256 internal constant CAP = 1_000_000_000 * ONE;
    uint256 internal constant N = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141;

    uint256 internal constant NOON = 1_767_225_600 + 12 hours;

    address internal constant OWNER = address(0x0E);
    address internal constant GUARDIAN = address(0x6A);
    address internal constant MINTER = address(0xB1);
    address internal constant SPENDER = address(0x5E);
    address internal constant BOB = address(0xB0B);

    uint256 internal constant ALICE_KEY = 0xA11CE;
    address internal alice;

    // The shared vectors: chain 10143, the token where Anvil's first account puts its first contract, signed with key 1.
    address internal constant ANVIL_FIRST = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
    address internal constant SHARED_TOKEN = 0x5FbDB2315678afecb367f032d93F642f64180aa3;
    address internal constant KEY1 = 0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf;
    address internal constant KEY2 = 0x2B5AD5c4795c026514f8317c7a215E218DcCD6cF;
    bytes32 internal constant SHARED_DOMAIN = 0xa420ebacf65921e8ce726e65d5db62e138bff47b458ab0679f377e72abacc0b8;
    bytes32 internal constant SHARED_SPEND_DIGEST = 0x3865ab0cd6b6225d6debdf3a62b19e0bc7dc5da6fb8d45095f87f6677f095547;
    bytes32 internal constant SHARED_TRANSFER_DIGEST = 0xe586be3a60cd8d497f4a8fb3beb8ee79098281b98519b86d07d206e72faa7219;

    StardustV2 internal token;

    function setUp() public {
        vm.warp(NOON);
        alice = vm.addr(ALICE_KEY);
        token = new StardustV2("Stardust", "SDUST", CAP, OWNER, GUARDIAN);
        vm.startPrank(OWNER);
        token.setMinter(MINTER);
        token.setSpender(SPENDER);
        vm.stopPrank();
        vm.prank(MINTER);
        token.mint(alice, 1000 * ONE);
    }

    // --- helpers ---------------------------------------------------------------------------------------------------

    function _spend(uint256 amount, uint256 nonce) internal view returns (StardustV2.Spend memory) {
        return StardustV2.Spend({
            from: alice, amount: amount, what: keccak256("shop:frame-galaxy"), nonce: nonce, deadline: uint64(block.timestamp + 1 hours)
        });
    }

    function _transfer(uint256 amount, uint256 nonce) internal view returns (StardustV2.SignedTransfer memory) {
        return StardustV2.SignedTransfer({
            from: alice, to: BOB, amount: amount, nonce: nonce, deadline: uint64(block.timestamp + 1 hours)
        });
    }

    function _signSpend(StardustV2.Spend memory s, uint256 key) internal view returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 ss) = vm.sign(key, token.spendDigest(s));
        return abi.encodePacked(r, ss, v);
    }

    function _signTransfer(StardustV2.SignedTransfer memory t, uint256 key) internal view returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 ss) = vm.sign(key, token.transferDigest(t));
        return abi.encodePacked(r, ss, v);
    }

    function _domain(uint256 chainId, address verifying) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256("Stardust"),
                keccak256("2"),
                chainId,
                verifying
            )
        );
    }

    function _spendHash(StardustV2.Spend memory s) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("Spend(address from,uint256 amount,bytes32 what,uint256 nonce,uint64 deadline)"),
                s.from, s.amount, s.what, s.nonce, s.deadline
            )
        );
    }

    function _transferHash(StardustV2.SignedTransfer memory t) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("Transfer(address from,address to,uint256 amount,uint256 nonce,uint64 deadline)"),
                t.from, t.to, t.amount, t.nonce, t.deadline
            )
        );
    }

    // --- what it is ------------------------------------------------------------------------------------------------

    function test_whatItIs() public view {
        assertEq(token.name(), "Stardust", "name");
        assertEq(token.symbol(), "SDUST", "symbol");
        assertEq(token.decimals(), 18, "decimals");
        assertEq(token.cap(), CAP, "cap");
        assertEq(token.owner(), OWNER, "owner");
        assertEq(token.guardian(), GUARDIAN, "guardian");
        assertEq(token.minter(), MINTER, "minter");
        assertEq(token.spender(), SPENDER, "spender");
        assertEq(token.ROLE_DELAY(), 7 days, "a week's notice");
        assertEq(token.nonces(alice), 0, "nonces start at 0");
    }

    function test_constructorRefusesNoOwnerOrGuardian() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        new StardustV2("Stardust", "SDUST", CAP, address(0), GUARDIAN);
        vm.expectRevert(StardustV2.ZeroAddress.selector);
        new StardustV2("Stardust", "SDUST", CAP, OWNER, address(0));
    }

    function test_noPermitNoSendToApp() public {
        // Neither `permit(...)` nor v1's `sendToApp(bytes32,uint256)` is there to call.
        (bool ok,) = address(token).call(
            abi.encodeWithSignature("permit(address,address,uint256,uint256,uint8,bytes32,bytes32)", alice, BOB, 1, 1, 0, 0, 0)
        );
        assertTrue(!ok, "no permit");
        (ok,) = address(token).call(abi.encodeWithSignature("sendToApp(bytes32,uint256)", bytes32(0), ONE));
        assertTrue(!ok, "no sendToApp");
    }

    // --- the digests -----------------------------------------------------------------------------------------------

    function test_digestsAreEip712() public view {
        StardustV2.Spend memory s = _spend(10 * ONE, 0);
        StardustV2.SignedTransfer memory t = _transfer(10 * ONE, 0);
        bytes32 domain = _domain(block.chainid, address(token));
        assertEq(token.domainSeparator(), domain, "domain");
        assertEq(token.spendDigest(s), keccak256(abi.encodePacked(hex"1901", domain, _spendHash(s))), "spend digest");
        assertEq(token.transferDigest(t), keccak256(abi.encodePacked(hex"1901", domain, _transferHash(t))), "transfer digest");
        (, string memory name, string memory version, uint256 chainId, address verifying,,) = token.eip712Domain();
        assertEq(name, "Stardust", "name");
        assertEq(version, "2", "version");
        assertEq(chainId, block.chainid, "chain");
        assertEq(verifying, address(token), "contract");
    }

    function _sharedSpend() internal pure returns (StardustV2.Spend memory) {
        return StardustV2.Spend({
            from: KEY1, amount: 250 * ONE, what: keccak256("shop:frame-galaxy"), nonce: 0, deadline: 1_767_225_600
        });
    }

    function _sharedTransfer() internal pure returns (StardustV2.SignedTransfer memory) {
        return StardustV2.SignedTransfer({from: KEY1, to: KEY2, amount: 100 * ONE, nonce: 1, deadline: 1_767_225_600});
    }

    /// The vectors the app and the relay share: chain 10143, token 0x5FbD…0aa3, key 1 spends 250 on
    /// "shop:frame-galaxy" (nonce 0), then sends key 2 100 (nonce 1), both by 2026-01-01.
    function test_sharedVectors() public pure {
        assertEq(_domain(10143, SHARED_TOKEN), SHARED_DOMAIN, "domain");
        assertEq(keccak256(abi.encodePacked(hex"1901", SHARED_DOMAIN, _spendHash(_sharedSpend()))), SHARED_SPEND_DIGEST, "spend");
        assertEq(
            keccak256(abi.encodePacked(hex"1901", SHARED_DOMAIN, _transferHash(_sharedTransfer()))),
            SHARED_TRANSFER_DIGEST,
            "transfer"
        );
    }

    /// The shared spend and send, signed to these 65 bytes by `cast wallet sign --no-hash` (RFC 6979, key 1) as the
    /// relay's secp256k1.dart and the app's signer do, are taken by the token deployed where the vector says.
    function test_signaturesTheAppMakesAreTaken() public {
        vm.chainId(10143);
        vm.warp(1_767_225_600 - 1 hours);
        vm.prank(ANVIL_FIRST);
        StardustV2 t = new StardustV2("Stardust", "SDUST", CAP, OWNER, GUARDIAN);
        assertEq(address(t), SHARED_TOKEN, "deployed where the vector says");
        vm.startPrank(OWNER);
        t.setMinter(MINTER);
        t.setSpender(SPENDER);
        vm.stopPrank();
        vm.prank(MINTER);
        t.mint(KEY1, 1000 * ONE);

        assertEq(t.spendDigest(_sharedSpend()), SHARED_SPEND_DIGEST, "the contract's spend digest");
        assertEq(t.transferDigest(_sharedTransfer()), SHARED_TRANSFER_DIGEST, "the contract's transfer digest");
        vm.startPrank(SPENDER);
        t.spendWithSig(
            _sharedSpend(),
            hex"6d18c1f0e538c0e3f42ed1377656d3b873a8b5eb4e3b6d3e283bc84c24d2574c4f33c444ce5ff671ad785f568e2857d82be472b899382499fe2e4b11d480c0741b"
        );
        t.transferWithSig(
            _sharedTransfer(),
            hex"6ccb6b8601b48d9c8760517290b8e434153e54f99acf3a8c85f16fa8d4feec9d63057148ca2fad081262993fe426a63ac4e1b17a7a4624c2b4342ef04444759f1c"
        );
        vm.stopPrank();
        assertEq(t.balanceOf(KEY1), 650 * ONE, "250 spent, 100 sent");
        assertEq(t.balanceOf(KEY2), 100 * ONE, "100 received");
        assertEq(t.totalSupply(), 750 * ONE, "the spend burned");
        assertEq(t.nonces(KEY1), 2, "both nonces used");
    }

    // --- spending --------------------------------------------------------------------------------------------------

    function test_spendBurnsAndSaysWhat() public {
        StardustV2.Spend memory s = _spend(250 * ONE, 0);
        bytes memory sig = _signSpend(s, ALICE_KEY);
        vm.expectEmit(true, true, false, true, address(token));
        emit StardustV2.Spent(alice, 250 * ONE, keccak256("shop:frame-galaxy"), 0);
        vm.prank(SPENDER);
        token.spendWithSig(s, sig);
        assertEq(token.balanceOf(alice), 750 * ONE, "burned from Alice");
        assertEq(token.totalSupply(), 750 * ONE, "gone from the supply");
        assertEq(token.balanceOf(SPENDER), 0, "nothing to the spender");
        assertEq(token.nonces(alice), 1, "nonce used");
    }

    function test_onlyTheSpenderSubmits() public {
        StardustV2.Spend memory s = _spend(ONE, 0);
        bytes memory sig = _signSpend(s, ALICE_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustV2.NotSpender.selector, BOB));
        vm.prank(BOB);
        token.spendWithSig(s, sig);
        // Not Alice herself, nor the owner: a spend goes through the relay or not at all.
        vm.expectRevert(abi.encodeWithSelector(StardustV2.NotSpender.selector, alice));
        vm.prank(alice);
        token.spendWithSig(s, sig);
        vm.expectRevert(abi.encodeWithSelector(StardustV2.NotSpender.selector, OWNER));
        vm.prank(OWNER);
        token.spendWithSig(s, sig);
    }

    function test_aSpendIsTakenOnce() public {
        StardustV2.Spend memory s = _spend(ONE, 0);
        bytes memory sig = _signSpend(s, ALICE_KEY);
        vm.startPrank(SPENDER);
        token.spendWithSig(s, sig);
        vm.expectRevert(abi.encodeWithSelector(Nonces.InvalidAccountNonce.selector, alice, 1));
        token.spendWithSig(s, sig);
        vm.stopPrank();
    }

    function test_noncesGoInOrder() public {
        StardustV2.Spend memory later = _spend(ONE, 1);
        bytes memory sig = _signSpend(later, ALICE_KEY);
        vm.expectRevert(abi.encodeWithSelector(Nonces.InvalidAccountNonce.selector, alice, 0));
        vm.prank(SPENDER);
        token.spendWithSig(later, sig);

        // A spend and a send share the one count.
        StardustV2.SignedTransfer memory first = _transfer(ONE, 0);
        bytes memory tsig = _signTransfer(first, ALICE_KEY);
        vm.startPrank(SPENDER);
        token.transferWithSig(first, tsig);
        token.spendWithSig(later, sig);
        vm.stopPrank();
        assertEq(token.nonces(alice), 2, "two used");
    }

    function test_aSpendSignedByAnotherIsRefused() public {
        StardustV2.Spend memory s = _spend(ONE, 0);
        bytes memory sig = _signSpend(s, 0xBAD);
        vm.expectRevert(abi.encodeWithSelector(StardustV2.WrongSigner.selector, vm.addr(0xBAD), alice));
        vm.prank(SPENDER);
        token.spendWithSig(s, sig);
        assertEq(token.balanceOf(alice), 1000 * ONE, "nothing taken");
        assertEq(token.nonces(alice), 0, "nonce not used");
    }

    function test_aChangedSpendIsRefused() public {
        StardustV2.Spend memory s = _spend(ONE, 0);
        bytes memory sig = _signSpend(s, ALICE_KEY);
        s.amount = 900 * ONE; // more than was signed
        vm.prank(SPENDER);
        vm.expectRevert();
        token.spendWithSig(s, sig);
        s.amount = ONE;
        s.what = keccak256("vpn:gb"); // for something else
        vm.prank(SPENDER);
        vm.expectRevert();
        token.spendWithSig(s, sig);
        assertEq(token.balanceOf(alice), 1000 * ONE, "nothing taken");
    }

    function test_theHighSTwinIsRefused() public {
        StardustV2.Spend memory s = _spend(ONE, 0);
        (uint8 v, bytes32 r, bytes32 ss) = vm.sign(ALICE_KEY, token.spendDigest(s));
        bytes32 high = bytes32(N - uint256(ss));
        bytes memory twin = abi.encodePacked(r, high, v == 27 ? uint8(28) : uint8(27));
        vm.expectRevert(abi.encodeWithSelector(ECDSA.ECDSAInvalidSignatureS.selector, high));
        vm.prank(SPENDER);
        token.spendWithSig(s, twin);
    }

    function test_anExpiredSpendIsRefused() public {
        StardustV2.Spend memory s = _spend(ONE, 0);
        bytes memory sig = _signSpend(s, ALICE_KEY);
        vm.warp(s.deadline + 1);
        vm.expectRevert(abi.encodeWithSelector(StardustV2.Expired.selector, s.deadline));
        vm.prank(SPENDER);
        token.spendWithSig(s, sig);
        vm.warp(s.deadline); // the deadline itself is still good
        vm.prank(SPENDER);
        token.spendWithSig(s, sig);
    }

    function test_noSpendingMoreThanHeldOrNothing() public {
        StardustV2.Spend memory s = _spend(1001 * ONE, 0);
        bytes memory sig = _signSpend(s, ALICE_KEY);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, 1000 * ONE, 1001 * ONE)
        );
        vm.prank(SPENDER);
        token.spendWithSig(s, sig);
        s = _spend(0, 0);
        sig = _signSpend(s, ALICE_KEY);
        vm.expectRevert(StardustV2.NothingToMove.selector);
        vm.prank(SPENDER);
        token.spendWithSig(s, sig);
    }

    function test_aSpendOnAnotherChainOrTokenIsRefused() public {
        StardustV2.Spend memory s = _spend(ONE, 0);
        bytes memory sig = _signSpend(s, ALICE_KEY);
        StardustV2 other = new StardustV2("Stardust", "SDUST", CAP, OWNER, GUARDIAN);
        vm.startPrank(OWNER);
        other.setMinter(MINTER);
        other.setSpender(SPENDER);
        vm.stopPrank();
        vm.prank(MINTER);
        other.mint(alice, 1000 * ONE);
        vm.prank(SPENDER);
        vm.expectRevert();
        other.spendWithSig(s, sig);
        vm.chainId(1);
        vm.prank(SPENDER);
        vm.expectRevert();
        token.spendWithSig(s, sig);
    }

    // --- sending ---------------------------------------------------------------------------------------------------

    function test_aSignedSendMoves() public {
        StardustV2.SignedTransfer memory t = _transfer(40 * ONE, 0);
        bytes memory sig = _signTransfer(t, ALICE_KEY);
        vm.expectEmit(true, true, false, true, address(token));
        emit StardustV2.TransferredWithSig(alice, BOB, 40 * ONE, 0);
        vm.prank(SPENDER);
        token.transferWithSig(t, sig);
        assertEq(token.balanceOf(alice), 960 * ONE, "from Alice");
        assertEq(token.balanceOf(BOB), 40 * ONE, "to Bob");
        assertEq(token.totalSupply(), 1000 * ONE, "nothing burned");
    }

    function test_aSendIsCheckedAsASpendIs() public {
        StardustV2.SignedTransfer memory t = _transfer(ONE, 0);
        bytes memory sig = _signTransfer(t, ALICE_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustV2.NotSpender.selector, BOB));
        vm.prank(BOB);
        token.transferWithSig(t, sig);

        t.to = address(0xE7E);
        vm.prank(SPENDER);
        vm.expectRevert(); // sent somewhere else than signed
        token.transferWithSig(t, sig);

        t.to = address(0);
        sig = _signTransfer(t, ALICE_KEY);
        vm.expectRevert(StardustV2.ZeroAddress.selector);
        vm.prank(SPENDER);
        token.transferWithSig(t, sig);

        t = _transfer(ONE, 0);
        sig = _signTransfer(t, ALICE_KEY);
        vm.warp(t.deadline + 1);
        vm.expectRevert(abi.encodeWithSelector(StardustV2.Expired.selector, t.deadline));
        vm.prank(SPENDER);
        token.transferWithSig(t, sig);
    }

    function test_aSpendSignatureIsNoSend() public {
        // The same fields signed as a Spend don't make a Transfer: the type hashes differ.
        StardustV2.Spend memory s = _spend(ONE, 0);
        bytes memory sig = _signSpend(s, ALICE_KEY);
        StardustV2.SignedTransfer memory t = _transfer(ONE, 0);
        vm.prank(SPENDER);
        vm.expectRevert();
        token.transferWithSig(t, sig);
    }

    // --- voiding a nonce -------------------------------------------------------------------------------------------

    function test_aHolderVoidsTheirOwnSignature() public {
        StardustV2.Spend memory s = _spend(ONE, 0);
        bytes memory sig = _signSpend(s, ALICE_KEY);
        vm.expectEmit(true, false, false, true, address(token));
        emit StardustV2.NonceUsed(alice, 0);
        vm.prank(alice);
        assertEq(token.useNonce(), 0, "used 0");
        vm.expectRevert(abi.encodeWithSelector(Nonces.InvalidAccountNonce.selector, alice, 1));
        vm.prank(SPENDER);
        token.spendWithSig(s, sig);
    }

    // --- the roles -------------------------------------------------------------------------------------------------

    function test_aNewSpenderWaitsAWeek() public {
        vm.prank(OWNER);
        token.setSpender(BOB);
        assertEq(token.spender(), SPENDER, "the old one stays meanwhile");
        assertEq(token.pendingSpender(), BOB, "proposed");
        vm.expectRevert(abi.encodeWithSelector(StardustV2.RoleNotReady.selector, BOB, NOON + 7 days));
        token.acceptSpender();
        vm.warp(NOON + 7 days);
        token.acceptSpender();
        assertEq(token.spender(), BOB, "after a week");
    }

    function test_takingTheSpenderAwayIsAtOnceAndSkipsNoWait() public {
        vm.prank(OWNER);
        token.setSpender(address(0));
        assertEq(token.spender(), address(0), "gone at once");
        StardustV2.Spend memory s = _spend(ONE, 0);
        bytes memory sig = _signSpend(s, ALICE_KEY);
        vm.expectRevert(abi.encodeWithSelector(StardustV2.NotSpender.selector, address(0)));
        vm.prank(address(0));
        token.spendWithSig(s, sig);
        // Naming another after taking it away still waits.
        vm.prank(OWNER);
        token.setSpender(BOB);
        assertEq(token.spender(), address(0), "still nobody");
        assertEq(token.pendingSpender(), BOB, "waiting");
    }

    function test_onlyTheOwnerNamesRoles() public {
        vm.startPrank(BOB);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, BOB));
        token.setSpender(BOB);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, BOB));
        token.setMinter(BOB);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, BOB));
        token.setGuardian(BOB);
        vm.stopPrank();
    }

    function test_aNewMinterWaitsAWeek() public {
        vm.prank(OWNER);
        token.setMinter(BOB);
        vm.expectRevert(abi.encodeWithSelector(StardustV2.NotMinter.selector, BOB));
        vm.prank(BOB);
        token.mint(BOB, ONE);
        vm.warp(NOON + 7 days);
        token.acceptMinter();
        vm.prank(BOB);
        token.mint(BOB, ONE);
        assertEq(token.balanceOf(BOB), ONE, "minted after a week");
    }

    function test_neverPastTheCap() public {
        vm.expectRevert();
        vm.prank(MINTER);
        token.mint(alice, CAP);
    }

    function test_theOwnerStays() public {
        vm.expectRevert(StardustV2.OwnerRequired.selector);
        vm.prank(OWNER);
        token.renounceOwnership();
    }

    // --- pausing ---------------------------------------------------------------------------------------------------

    function test_theGuardianPausesSpendsSendsAndMints() public {
        StardustV2.Spend memory s = _spend(ONE, 0);
        bytes memory sig = _signSpend(s, ALICE_KEY);
        StardustV2.SignedTransfer memory t = _transfer(ONE, 0);
        bytes memory tsig = _signTransfer(t, ALICE_KEY);
        vm.prank(GUARDIAN);
        token.pause();

        vm.startPrank(SPENDER);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        token.spendWithSig(s, sig);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        token.transferWithSig(t, tsig);
        vm.stopPrank();
        vm.expectRevert(Pausable.EnforcedPause.selector);
        vm.prank(MINTER);
        token.mint(alice, ONE);

        // A holder's own transfer goes on: the pause guards the relay's keys, not theirs.
        vm.prank(alice);
        token.transfer(BOB, ONE);
        assertEq(token.balanceOf(BOB), ONE, "own transfer");

        // Only the owner lifts it.
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, GUARDIAN));
        vm.prank(GUARDIAN);
        token.unpause();
        vm.prank(OWNER);
        token.unpause();
        vm.prank(SPENDER);
        token.spendWithSig(s, sig);
    }

    function test_nobodyElsePauses() public {
        vm.expectRevert(abi.encodeWithSelector(StardustV2.NotGuardianOrOwner.selector, SPENDER));
        vm.prank(SPENDER);
        token.pause();
        vm.prank(OWNER);
        token.pause();
        assertTrue(token.paused(), "the owner can too");
    }

    function test_aNewGuardian() public {
        vm.prank(OWNER);
        token.setGuardian(BOB);
        assertEq(token.guardian(), BOB, "at once");
        vm.expectRevert(abi.encodeWithSelector(StardustV2.NotGuardianOrOwner.selector, GUARDIAN));
        vm.prank(GUARDIAN);
        token.pause();
        vm.expectRevert(StardustV2.ZeroAddress.selector);
        vm.prank(OWNER);
        token.setGuardian(address(0));
    }
}
