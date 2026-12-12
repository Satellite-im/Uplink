// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {StardustV2} from "../src/StardustV2.sol";
import {StardustBridgeV2} from "../src/StardustBridgeV2.sol";
import {CirclePass} from "../src/CirclePass.sol";
import {UplinkNames} from "../src/UplinkNames.sol";
import {TestBase, Vm} from "./Vm.sol";

/// The stateful fuzz campaigns of the 2026-12-11 audit, kept with the contracts: random calls against each, held to a
/// model written apart from it. Run with `forge test --match-contract InvariantTest`.

/// Random claims, waits, limits and signers on the bridge, beside a model of its token bucket and its waits.
contract BridgeHandler {
    Vm internal constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);
    uint256 internal constant SIGNER_KEY = 0x5167;
    uint256 internal constant EVIL_KEY = 0xE711;

    StardustV2 public token;
    StardustBridgeV2 public bridge;
    address public owner;
    uint256 public minted;
    uint256 public bucket; // the model's own bucket
    uint256 public bucketAt;
    uint256 public raiseAt; // when the raise proposed may be taken; 0: none
    uint256 public signerAt; // the same of a signer
    uint256 internal n;

    constructor(StardustV2 token_, StardustBridgeV2 bridge_, address owner_) {
        token = token_;
        bridge = bridge_;
        owner = owner_;
        bucket = bridge.dailyMintCap();
        bucketAt = block.timestamp;
    }

    function _refill() internal {
        uint256 cap = bridge.dailyMintCap();
        uint256 r = bucket + cap * (block.timestamp - bucketAt) / 1 days;
        bucket = r > cap ? cap : r;
        bucketAt = block.timestamp;
    }

    function claim(uint256 amount, address to, bool evil) external {
        if (to == address(0)) to = address(1);
        amount = amount % (bridge.maxPerClaim() + 1);
        StardustBridgeV2.Voucher memory v = StardustBridgeV2.Voucher(to, amount, bytes32(++n), uint64(block.timestamp));
        (uint8 vv, bytes32 r, bytes32 s) = vm.sign(evil ? EVIL_KEY : SIGNER_KEY, bridge.digest(v));
        _refill();
        try bridge.claim(v, abi.encodePacked(r, s, vv)) {
            require(bridge.signer() == vm.addr(evil ? EVIL_KEY : SIGNER_KEY), "minted for a key that isn't the signer");
            require(amount <= bucket, "minted past the model's bucket");
            bucket -= amount;
            minted += amount;
        } catch {}
    }

    function wait(uint32 dt) external {
        _refill();
        vm.warp(block.timestamp + dt % 3 days);
    }

    function limits(uint256 maxPerClaim, uint256 cap) external {
        _refill();
        cap = cap % (bridge.hardDailyCap() + 1);
        uint256 was = bridge.dailyMintCap();
        uint256 wasClaim = bridge.maxPerClaim();
        maxPerClaim = maxPerClaim % (cap + 1);
        vm.prank(owner);
        bridge.setLimits(maxPerClaim, cap);
        if (cap <= was && maxPerClaim <= wasClaim) {
            require(bridge.dailyMintCap() == cap && bridge.maxPerClaim() == maxPerClaim, "lower limits are at once");
            raiseAt = 0;
        } else {
            require(bridge.dailyMintCap() == was && bridge.maxPerClaim() == wasClaim, "a raise is not at once");
            raiseAt = block.timestamp + 7 days;
        }
        if (bucket > bridge.dailyMintCap()) bucket = bridge.dailyMintCap();
    }

    function accept() external {
        _refill();
        try bridge.acceptLimits() {
            require(raiseAt != 0 && block.timestamp >= raiseAt && block.timestamp <= raiseAt + 30 days, "a raise outside its window");
            raiseAt = 0;
            if (bucket > bridge.dailyMintCap()) bucket = bridge.dailyMintCap();
        } catch {}
    }

    function nameSigner(bool evil, bool none) external {
        address to = none ? address(0) : vm.addr(evil ? EVIL_KEY : SIGNER_KEY);
        address was = bridge.signer();
        vm.prank(owner);
        bridge.setSigner(to);
        if (none) {
            require(bridge.signer() == address(0), "taken away at once");
            signerAt = 0;
        } else {
            require(bridge.signer() == was, "a new signer is not at once");
            signerAt = block.timestamp + 7 days;
        }
    }

    function acceptSigner() external {
        try bridge.acceptSigner() {
            require(signerAt != 0 && block.timestamp >= signerAt && block.timestamp <= signerAt + 30 days, "a signer outside its window");
            signerAt = 0;
        } catch {}
    }
}

contract BridgeInvariantTest is TestBase {
    BridgeHandler internal h;
    StardustV2 internal token;
    StardustBridgeV2 internal bridge;

    function setUp() public {
        vm.warp(1_767_225_600);
        token = new StardustV2("Stardust", "SDUST", 1_000_000_000e18, address(this), address(0x6A));
        bridge = new StardustBridgeV2(token, vm.addr(0x5167), address(0x6A), address(this), 50_000e18, 500_000e18, 5_000_000e18);
        token.setMinter(address(bridge));
        h = new BridgeHandler(token, bridge, address(this));
    }

    function targetContracts() public view returns (address[] memory t) {
        t = new address[](1);
        t[0] = address(h);
    }

    /// The contract's bucket is the model's, and the supply is what vouchers minted, under the cap.
    function invariant_theBucketIsTheModels() public view {
        assertEq(token.totalSupply(), h.minted(), "supply is what vouchers minted");
        assertTrue(token.totalSupply() <= token.cap(), "under the cap");
        assertTrue(bridge.mintable() <= bridge.dailyMintCap(), "never more than a day's cap at once");
        assertTrue(bridge.dailyMintCap() <= bridge.hardDailyCap(), "never past the ceiling");
    }
}

/// Random deposits, receipts, collections, leaves and withdrawals in one circle, by three wallets.
contract PassHandler {
    Vm internal constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);
    address internal constant TRADER = address(0xC0);
    bytes32 internal constant TAG = keccak256("circle");

    StardustV2 public token;
    CirclePass public pass;
    address public owner;
    uint256[3] internal keys = [uint256(0xA11CE), 0xB0B, 0xCA201];
    bytes32[2] internal members = [keccak256("m0"), keccak256("m1")];
    uint256 public paidOut; // to the payee and treasury, from collections
    uint256 public feeAt; // when the fee proposed may be taken; 0: none
    uint256 public bought; // straight through, from buys

    constructor(StardustV2 token_, CirclePass pass_, address owner_) {
        token = token_;
        pass = pass_;
        owner = owner_;
        for (uint256 i = 0; i < 3; i++) {
            vm.prank(vm.addr(keys[i]));
            token.approve(address(pass), type(uint256).max);
        }
    }

    function owed() public view returns (uint256 sum) {
        for (uint256 i = 0; i < 3; i++) {
            for (uint256 m = 0; m < 2; m++) {
                CirclePass.Account memory a = pass.accountOf(TRADER, TAG, members[m], vm.addr(keys[i]));
                sum += a.deposited - a.collected;
            }
        }
    }

    function deposit(uint8 who, uint8 m, uint96 amount) external {
        vm.prank(vm.addr(keys[who % 3]));
        try pass.deposit(TRADER, TAG, members[m % 2], amount % 1_000e18) {} catch {}
    }

    function _sign(uint256 k, bytes32 member, uint32 epoch, uint256 t, bytes32 post) internal view returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(k, pass.spendDigest(TRADER, TAG, member, epoch, t, post));
        return abi.encodePacked(r, s, v);
    }

    function collect(uint8 who, uint8 m, uint96 total, bool rightEpoch, bool rightPost) external {
        address w = vm.addr(keys[who % 3]);
        bytes32 member = members[m % 2];
        CirclePass.Account memory a = pass.accountOf(TRADER, TAG, member, w);
        uint256 t = a.deposited == 0 ? total : total % (a.deposited + 2);
        bytes memory sig = _sign(keys[who % 3], member, rightEpoch ? a.epoch : a.epoch + 1, t, bytes32(t));
        try pass.collect(TRADER, TAG, member, w, t, rightPost ? bytes32(t) : keccak256("another"), sig) returns (uint256 paid) {
            require(rightEpoch, "a receipt of another epoch paid");
            require(rightPost, "a receipt of another post paid");
            paidOut += paid;
        } catch {}
    }

    function leave(uint8 who, uint8 m) external {
        vm.prank(vm.addr(keys[who % 3]));
        try pass.leave(TRADER, TAG, members[m % 2]) {} catch {}
    }

    function withdraw(uint8 who, uint8 m) external {
        vm.prank(vm.addr(keys[who % 3]));
        try pass.withdraw(TRADER, TAG, members[m % 2]) {} catch {}
    }

    function buy(uint8 who, uint8 m, uint8 periods) external {
        CirclePass.Terms memory t = pass.termsOf(TRADER, TAG);
        uint256 before = token.balanceOf(vm.addr(keys[who % 3]));
        vm.prank(vm.addr(keys[who % 3]));
        try pass.buy(TRADER, TAG, members[m % 2], periods, t.periodDays, type(uint256).max) {
            bought += before - token.balanceOf(vm.addr(keys[who % 3]));
        } catch {}
    }

    function terms(uint96 price, uint8 periodDays, uint96 postPrice, bool otherPayee) external {
        vm.prank(TRADER);
        pass.setTerms(TAG, otherPayee ? address(0xC1) : TRADER, price % 100e18, periodDays, postPrice % 10e18 + 1);
    }

    function fee(uint16 bps) external {
        uint16 was = pass.feeBps();
        vm.prank(owner);
        pass.setFee(bps % 1001, address(0x7A));
        require(pass.feeBps() <= was, "a fee raised at once");
        feeAt = bps % 1001 > was ? block.timestamp + 7 days : 0;
    }

    function acceptFee() external {
        try pass.acceptFee() {
            require(feeAt != 0 && block.timestamp >= feeAt, "a fee raised before its notice");
            feeAt = 0;
        } catch {}
    }

    function wait(uint32 dt) external {
        vm.warp(block.timestamp + dt % 10 days);
    }
}

contract PassInvariantTest is TestBase {
    PassHandler internal h;
    StardustV2 internal token;
    CirclePass internal pass;
    uint256 internal constant START = 3 * 100_000e18;

    function setUp() public {
        vm.warp(1_767_225_600);
        token = new StardustV2("Stardust", "SDUST", 1_000_000_000e18, address(this), address(0x6A));
        token.setMinter(address(this));
        pass = new CirclePass(token, address(this), address(0x7A), 500);
        token.mint(vm.addr(0xA11CE), 100_000e18);
        token.mint(vm.addr(0xB0B), 100_000e18);
        token.mint(vm.addr(0xCA201), 100_000e18);
        h = new PassHandler(token, pass, address(this));
        vm.prank(address(0xC0));
        pass.setTerms(keccak256("circle"), address(0xC0), 10e18, 30, 1e18);
    }

    function targetContracts() public view returns (address[] memory t) {
        t = new address[](1);
        t[0] = address(h);
    }

    /// The contract holds exactly what members may still take back or payees collect: never less (insolvent), never
    /// more (stranded).
    function invariant_theContractHoldsExactlyWhatItOwes() public view {
        assertEq(token.balanceOf(address(pass)), h.owed(), "held is owed");
    }

    /// Nothing is made or lost: the three wallets, the payees, the treasury and the contract hold what was minted.
    function invariant_nothingIsMadeOrLost() public view {
        uint256 all = token.balanceOf(vm.addr(0xA11CE)) + token.balanceOf(vm.addr(0xB0B)) + token.balanceOf(vm.addr(0xCA201))
            + token.balanceOf(address(0xC0)) + token.balanceOf(address(0xC1)) + token.balanceOf(address(0x7A))
            + token.balanceOf(address(pass));
        assertEq(all, START, "conserved");
        assertEq(
            token.balanceOf(address(0xC0)) + token.balanceOf(address(0xC1)) + token.balanceOf(address(0x7A)),
            h.paidOut() + h.bought(),
            "payees and treasury hold what was collected and bought"
        );
    }
}

/// Random signed spends and sends, nonces used up, mints and plain transfers on the token.
contract TokenHandler {
    Vm internal constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);
    StardustV2 public token;
    uint256[3] internal keys = [uint256(0xA11CE), 0xB0B, 0xCA201];
    uint256 public minted;
    uint256 public burned;
    uint256[3] public used; // signatures and nonces used up, by holder

    constructor(StardustV2 token_) {
        token = token_;
    }

    function mint(uint8 who, uint96 amount) external {
        vm.prank(address(0x4111));
        try token.mint(vm.addr(keys[who % 3]), amount) {
            minted += amount;
        } catch {}
    }

    function spend(uint8 who, uint96 amount, uint8 nonceOff, bool wrongKey) external {
        uint256 k = keys[who % 3];
        address from = vm.addr(k);
        uint256 nonce = token.nonces(from) + nonceOff % 3;
        StardustV2.Spend memory sp = StardustV2.Spend(from, amount, keccak256("what"), nonce, uint64(block.timestamp + 60));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(wrongKey ? keys[(who + 1) % 3] : k, token.spendDigest(sp));
        vm.prank(address(0x9A));
        try token.spendWithSig(sp, abi.encodePacked(r, s, v)) {
            require(!wrongKey && nonceOff % 3 == 0, "a spend of another key or nonce went through");
            burned += amount;
            used[who % 3]++;
            // Played back: never twice.
            vm.prank(address(0x9A));
            try token.spendWithSig(sp, abi.encodePacked(r, s, v)) {
                revert("a spend went through twice");
            } catch {}
        } catch {}
    }

    function send(uint8 who, uint8 to, uint96 amount) external {
        uint256 k = keys[who % 3];
        address from = vm.addr(k);
        StardustV2.SignedTransfer memory t =
            StardustV2.SignedTransfer(from, vm.addr(keys[to % 3]), amount, token.nonces(from), uint64(block.timestamp + 60));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(k, token.transferDigest(t));
        vm.prank(address(0x9A));
        try token.transferWithSig(t, abi.encodePacked(r, s, v)) {
            used[who % 3]++;
        } catch {}
    }

    function useNonce(uint8 who) external {
        vm.prank(vm.addr(keys[who % 3]));
        token.useNonce();
        used[who % 3]++;
    }

    function nonceOf(uint256 i) external view returns (uint256) {
        return token.nonces(vm.addr(keys[i]));
    }

    function balances() external view returns (uint256 sum) {
        for (uint256 i = 0; i < 3; i++) sum += token.balanceOf(vm.addr(keys[i]));
    }
}

contract TokenInvariantTest is TestBase {
    TokenHandler internal h;
    StardustV2 internal token;

    function setUp() public {
        token = new StardustV2("Stardust", "SDUST", 1_000_000e18, address(this), address(0x6A));
        token.setMinter(address(0x4111));
        token.setSpender(address(0x9A));
        h = new TokenHandler(token);
    }

    function targetContracts() public view returns (address[] memory t) {
        t = new address[](1);
        t[0] = address(h);
    }

    function invariant_supplyIsMintedLessBurnedUnderTheCap() public view {
        assertEq(token.totalSupply(), h.minted() - h.burned(), "supply");
        assertEq(h.balances(), token.totalSupply(), "the holders have it all");
        assertTrue(token.totalSupply() <= token.cap(), "cap");
    }

    function invariant_aNonceForEachSignatureInOrder() public view {
        for (uint256 i = 0; i < 3; i++) assertEq(h.nonceOf(i), h.used(i), "nonce");
    }
}

/// Random claims, releases, moves and revokes among six keys and three names the zero hash among what is tried.
contract NamesHandler {
    Vm internal constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);
    UplinkNames public names;
    address public owner;
    uint256[6] internal secrets = [uint256(0xA11CE), 0xB0B, 0xCA201, 0xD00D, 0xE66, 0xF00];
    bytes32[4] internal hashes = [keccak256("n0"), keccak256("n1"), keccak256("n2"), bytes32(0)];
    bytes32[6] internal xs;
    bytes32[6] internal ys;
    uint8[6] internal prefixes;
    bytes16[6] public ids;

    constructor(UplinkNames names_, address owner_) {
        names = names_;
        owner = owner_;
        for (uint256 i = 0; i < 6; i++) {
            (uint256 px, uint256 py) = vm.publicKeyP256(secrets[i]);
            xs[i] = bytes32(px);
            ys[i] = bytes32(py);
            prefixes[i] = py & 1 == 1 ? 3 : 2;
            ids[i] = names.idOf(prefixes[i], xs[i]);
        }
    }

    function hashOf(uint256 i) external view returns (bytes32) {
        return hashes[i % 4];
    }

    function _hashToSign(uint8 op, uint256 i, bytes32 h, uint64 deadline) internal view returns (bytes32) {
        uint64 nonce = names.nonceOf(ids[i]);
        return sha256(names.signedBytes(op, h, prefixes[i], xs[i], nonce, deadline));
    }

    function claim(uint8 who, uint8 n) external {
        uint256 i = who % 6;
        uint64 deadline = uint64(block.timestamp + 60);
        (bytes32 r, bytes32 s) = vm.signP256(secrets[i], _hashToSign(1, i, hashes[n % 4], deadline));
        vm.prank(address(0x9A));
        try names.claim(hashes[n % 4], xs[i], ys[i], deadline, r, s) {} catch {}
    }

    function release(uint8 who, uint8 n) external {
        uint256 i = who % 6;
        uint64 deadline = uint64(block.timestamp + 60);
        (bytes32 r, bytes32 s) = vm.signP256(secrets[i], _hashToSign(2, i, hashes[n % 4], deadline));
        (, bytes16 holder,) = names.holderOf(hashes[n % 4]);
        try names.release(hashes[n % 4], ys[i], deadline, r, s) {
            require(holder == ids[i], "released by a key that didn't hold it");
        } catch {}
    }

    function move(uint8 from, uint8 to) external {
        UplinkNames.Move memory m;
        m.o = ids[from % 6];
        m.okX = xs[from % 6];
        m.okY = ys[from % 6];
        m.n = ids[to % 6];
        m.nkX = xs[to % 6];
        m.nkY = ys[to % 6];
        m.t = uint64(block.timestamp * 1000);
        bytes memory signed = names.moveBytes(m);
        (m.soR, m.soS) = vm.signP256(secrets[from % 6], sha256(signed));
        (m.snR, m.snS) = vm.signP256(secrets[to % 6], sha256(abi.encodePacked(signed, m.soR, m.soS)));
        vm.prank(address(0x9A));
        try names.move(m) {} catch {}
    }

    function announce(uint8 n) external {
        vm.prank(owner);
        try names.announceRevoke(hashes[n % 4]) {} catch {}
    }

    function revoke(uint8 n) external {
        vm.prank(owner);
        try names.revoke(hashes[n % 4]) {} catch {}
    }

    function wait(uint32 dt) external {
        vm.warp(block.timestamp + dt % 9 days);
    }
}

contract NamesInvariantTest is TestBase {
    NamesHandler internal h;
    UplinkNames internal names;

    function setUp() public {
        vm.warp(1_767_225_600);
        names = new UplinkNames(address(this), address(0x6A));
        names.setRegistrar(address(0x9A));
        h = new NamesHandler(names, address(this));
    }

    function targetContracts() public view returns (address[] memory t) {
        t = new address[](1);
        t[0] = address(h);
    }

    /// A name's record and its holder's `nameOf` always say the same; an identity holds one name at most; a retired
    /// identity holds none.
    function invariant_recordsAndHoldersAgree() public view {
        uint256 held;
        for (uint256 n = 0; n < 4; n++) {
            (bytes memory k, bytes16 id,) = names.holderOf(h.hashOf(n));
            if (id == bytes16(0)) continue;
            held++;
            assertEq(names.nameOf(id), h.hashOf(n), "the holder's name is this one");
            assertTrue(!names.retired(id), "a retired identity holds a name");
            assertEq(bytes32(bytes16(sha256(k))), bytes32(id), "the key makes the id");
        }
        uint256 holders;
        for (uint256 i = 0; i < 6; i++) {
            bytes16 id = h.ids(i);
            bytes32 name = names.nameOf(id);
            if (name == bytes32(0)) continue;
            holders++;
            (, bytes16 holder,) = names.holderOf(name);
            assertEq(bytes32(holder), bytes32(id), "the name's holder is this identity");
        }
        assertEq(holders, held, "as many holders as names held");
    }
}
