// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

import {StardustV2} from "./StardustV2.sol";

/// @title StardustBridgeV2, where the relay's vouchers become tokens (Stardust v2)
/// @notice v1's bridge (StardustBridge.sol) for the v2 token, unchanged in kind. In v2 the relay is the usual claimer:
/// it signs a voucher for what someone earned and claims it at once from its payer key, minting to their wallet. The
/// domain's version is "2", so a v1 voucher is no good here.
///
/// @notice When someone withdraws Stardust in the app, the relay takes it from their free Stardust at once and signs a
/// voucher: "mint `amount` to `to`, once, by `deadline`". Anyone may bring the voucher here (the person's wallet, or
/// the relay paying the gas for them); only `to` receives. The bridge checks the signer, the deadline, that the
/// voucher's id is unused, and its own limits, then mints (docs/stardust_token.md, "Withdraw").
///
/// - The EIP-712 domain is ("Stardust Bridge", "2", chain id, this contract), so a voucher is good on one chain, at one
///   bridge, and nowhere else.
/// - What is marked used is the voucher's id, not its signature, and OpenZeppelin's ECDSA refuses the high-s twin of a
///   signature, so changing a signature's bytes gets nothing.
/// - What all vouchers together may mint is a budget that refills at `dailyMintCap` a day and never holds more than
///   `dailyMintCap` (a token bucket). A stolen signer key can mint at most one `dailyMintCap` at once and then
///   `dailyMintCap` a day, until the watcher, which compares every `Claimed` with the vouchers the relay issued, pauses
///   the bridge. A fixed UTC day would let it mint two caps in a second, either side of midnight (2026-12-08 audit).
///   The cap can be lowered at once, and raised only as far as `hardDailyCap`, which is fixed at deploy.
///
/// Roles: the owner (a multisig, handed over in two steps) changes the signer, the guardian and the limits, and
/// unpauses; the guardian (a hot key the watcher holds) can pause and nothing else; the signer (the relay's voucher
/// key) can cancel a voucher it issued. The bridge must be the token's `minter`.
contract StardustBridgeV2 is EIP712, Ownable2Step, Pausable {
    // A withdrawal the relay signed. `amount` is in the token's units (whole Stardust × 10^18); `id` is 32 random
    // bytes, never an Uplink id; `deadline` is a Unix time in seconds, the last one the voucher is good in.
    struct Voucher {
        address to;
        uint256 amount;
        bytes32 id;
        uint64 deadline;
    }

    /// @notice The voucher's EIP-712 type hash. The relay signs exactly this type, and the app checks it.
    bytes32 public constant VOUCHER_TYPEHASH = keccak256("Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)");

    /// @notice The token this bridge mints. The bridge must be its `minter`.
    StardustV2 public immutable token;

    /// @notice The most the owner may ever set `dailyMintCap` to, fixed at deploy.
    uint256 public immutable hardDailyCap;

    /// @notice How long a new signer, or higher limits, wait between being proposed and taking effect, and how long
    /// after that they may still be accepted (2026-12-11 audit, M1: the token makes a new minter wait a week, and the
    /// signer is what the minter obeys).
    uint256 public constant ROLE_DELAY = 7 days;
    uint256 public constant ROLE_WINDOW = 30 days;

    /// @notice The key vouchers must be signed with. Nobody while it is taken away: no voucher is good then.
    address public signer;

    /// @notice A signer proposed, and the time from which `acceptSigner` makes it the signer.
    address public pendingSigner;
    uint256 public pendingSignerAt;

    /// @notice Higher limits proposed, and the time from which `acceptLimits` sets them (zero: none proposed).
    uint256 public pendingMaxPerClaim;
    uint256 public pendingDailyMintCap;
    uint256 public pendingLimitsAt;

    /// @notice The hot key that can pause, and nothing else.
    address public guardian;

    /// @notice The most one voucher may mint.
    uint256 public maxPerClaim;

    /// @notice The rate all vouchers together may mint at, a day, and the most they may mint at once.
    uint256 public dailyMintCap;

    /// @notice The mint budget as it stood at `budgetAt` (a Unix time); `mintable()` is what it is now.
    uint256 public budget;
    uint256 public budgetAt;

    /// @notice A voucher id's state: `OPEN` (never seen), `CLAIMED` or `CANCELLED`.
    uint8 public constant OPEN = 0;
    uint8 public constant CLAIMED = 1;
    uint8 public constant CANCELLED = 2;
    mapping(bytes32 id => uint8) public statusOf;

    event Claimed(bytes32 indexed id, address indexed to, uint256 amount);
    event Cancelled(bytes32 indexed id);
    event SignerChanged(address indexed previous, address indexed next);
    event SignerProposed(address indexed next, uint256 at);
    event LimitsProposed(uint256 maxPerClaim, uint256 dailyMintCap, uint256 at);
    event GuardianChanged(address indexed previous, address indexed next);
    event LimitsChanged(uint256 maxPerClaim, uint256 dailyMintCap);

    error ZeroAddress();
    error VoucherExpired(uint64 deadline);
    error VoucherUsed(bytes32 id);
    error NoRecipient();
    error NothingToMint();
    error OverClaimLimit(uint256 amount, uint256 maxPerClaim);
    error OverDailyCap(uint256 amount, uint256 mintable);
    error WrongSigner(address recovered);
    error NotSignerOrOwner(address caller);
    error NotGuardianOrOwner(address caller);
    error OverHardCap(uint256 dailyMintCap, uint256 hardDailyCap);
    error OwnerRequired();
    error NotReady(uint256 at);

    /// @param token_ The Stardust token, deployed first.
    /// @param signer_ The relay's voucher key.
    /// @param guardian_ The watcher's pausing key.
    /// @param owner_ The multisig.
    /// @param maxPerClaim_ The most one voucher may mint, in the token's units.
    /// @param dailyMintCap_ The most all vouchers may mint at once, and a day, in the token's units.
    /// @param hardDailyCap_ The most `dailyMintCap` may ever be, fixed here for good.
    constructor(
        StardustV2 token_,
        address signer_,
        address guardian_,
        address owner_,
        uint256 maxPerClaim_,
        uint256 dailyMintCap_,
        uint256 hardDailyCap_
    ) EIP712("Stardust Bridge", "2") Ownable(owner_) {
        if (address(token_) == address(0) || signer_ == address(0) || guardian_ == address(0)) revert ZeroAddress();
        token = token_;
        hardDailyCap = hardDailyCap_;
        signer = signer_;
        emit SignerChanged(address(0), signer_);
        guardian = guardian_;
        emit GuardianChanged(address(0), guardian_);
        _setLimits(maxPerClaim_, dailyMintCap_, hardDailyCap_);
        budget = dailyMintCap_;
        budgetAt = block.timestamp;
    }

    // --- claiming --------------------------------------------------------------------------------------------------

    /// @notice Mints a voucher's tokens to the address it names. Anyone may send it.
    function claim(Voucher calldata v, bytes calldata signature) external whenNotPaused {
        if (block.timestamp > v.deadline) revert VoucherExpired(v.deadline);
        if (statusOf[v.id] != OPEN) revert VoucherUsed(v.id);
        if (v.to == address(0)) revert NoRecipient();
        if (v.amount == 0) revert NothingToMint();
        if (v.amount > maxPerClaim) revert OverClaimLimit(v.amount, maxPerClaim);

        uint256 left = mintable();
        if (v.amount > left) revert OverDailyCap(v.amount, left);

        address recovered = ECDSA.recover(_hashTypedDataV4(_structHash(v)), signature);
        if (recovered != signer || recovered == address(0)) revert WrongSigner(recovered);

        statusOf[v.id] = CLAIMED;
        budget = left - v.amount;
        budgetAt = block.timestamp;
        emit Claimed(v.id, v.to, v.amount);
        token.mint(v.to, v.amount);
    }

    /// @notice Closes a voucher without minting it: the relay, giving Stardust back for a voucher it no longer stands
    /// behind, or the owner. Refused for one already claimed, which is how the relay learns it was.
    function cancel(bytes32 id) external {
        if ((msg.sender != signer || msg.sender == address(0)) && msg.sender != owner()) revert NotSignerOrOwner(msg.sender);
        if (statusOf[id] != OPEN) revert VoucherUsed(id);
        statusOf[id] = CANCELLED;
        emit Cancelled(id);
    }

    /// @notice Whether a voucher id has been claimed or cancelled. `statusOf` says which: the relay gives Stardust back
    /// for a voucher cancelled, or one still open at a finalized block past its deadline, and never for one claimed.
    function isUsed(bytes32 id) external view returns (bool) {
        return statusOf[id] != OPEN;
    }

    /// @notice What all vouchers together may mint now: the budget as it stood, refilled at `dailyMintCap` a day since,
    /// never more than `dailyMintCap`.
    function mintable() public view returns (uint256) {
        uint256 cap = dailyMintCap;
        uint256 refilled = budget + (cap * (block.timestamp - budgetAt)) / 1 days;
        return refilled > cap ? cap : refilled;
    }

    /// @notice What the signer signs for `v`: the EIP-712 digest, for clients to check their own encoding against.
    function digest(Voucher calldata v) external view returns (bytes32) {
        return _hashTypedDataV4(_structHash(v));
    }

    /// @notice The domain separator, as EIP-712 and the relay compute it for this chain and this bridge.
    function domainSeparator() external view returns (bytes32) {
        return _domainSeparatorV4();
    }

    function _structHash(Voucher calldata v) private pure returns (bytes32) {
        return keccak256(abi.encode(VOUCHER_TYPEHASH, v.to, v.amount, v.id, v.deadline));
    }

    // --- pausing ---------------------------------------------------------------------------------------------------

    /// @notice Stops all claims: the guardian or the owner. Cancelling still works.
    function pause() external {
        if (msg.sender != guardian && msg.sender != owner()) revert NotGuardianOrOwner(msg.sender);
        _pause();
    }

    /// @notice Lets claims go on again: the owner only, after the cause is found.
    function unpause() external onlyOwner {
        _unpause();
    }

    // --- the owner's settings --------------------------------------------------------------------------------------

    /// @notice Takes the voucher key away (`next` the zero address) at once, which only stops claims: for a key lost
    /// or stolen. Any other key is proposed, and becomes the signer by `acceptSigner` after `ROLE_DELAY`, announced on
    /// the chain for anyone to see coming, as the token's minter is. Proposing again starts the wait over.
    function setSigner(address next) external onlyOwner {
        if (next == address(0)) {
            delete pendingSigner;
            delete pendingSignerAt;
            emit SignerChanged(signer, address(0));
            signer = address(0);
            return;
        }
        pendingSigner = next;
        pendingSignerAt = block.timestamp + ROLE_DELAY;
        emit SignerProposed(next, pendingSignerAt);
    }

    /// @notice Makes the proposed signer the signer, once its wait is over and before it lapses. Anyone may send it.
    function acceptSigner() external {
        address next = pendingSigner;
        uint256 at = pendingSignerAt;
        if (next == address(0) || block.timestamp < at || block.timestamp > at + ROLE_WINDOW) revert NotReady(at);
        delete pendingSigner;
        delete pendingSignerAt;
        emit SignerChanged(signer, next);
        signer = next;
    }

    /// @notice A new pausing key.
    function setGuardian(address next) external onlyOwner {
        if (next == address(0)) revert ZeroAddress();
        emit GuardianChanged(guardian, next);
        guardian = next;
    }

    /// @notice New limits, in the token's units. The cap never past `hardDailyCap`. Limits no higher than they are
    /// take effect at once (and drop any proposed); a limit raised is proposed, and set by `acceptLimits` after
    /// `ROLE_DELAY`. The budget is counted at the old rate up to the change, then refills at the new one: lowering the
    /// cap lowers it at once, raising it fills it no faster.
    function setLimits(uint256 maxPerClaim_, uint256 dailyMintCap_) external onlyOwner {
        if (dailyMintCap_ > hardDailyCap) revert OverHardCap(dailyMintCap_, hardDailyCap);
        delete pendingMaxPerClaim;
        delete pendingDailyMintCap;
        delete pendingLimitsAt;
        if (maxPerClaim_ <= maxPerClaim && dailyMintCap_ <= dailyMintCap) {
            _applyLimits(maxPerClaim_, dailyMintCap_);
            return;
        }
        pendingMaxPerClaim = maxPerClaim_;
        pendingDailyMintCap = dailyMintCap_;
        pendingLimitsAt = block.timestamp + ROLE_DELAY;
        emit LimitsProposed(maxPerClaim_, dailyMintCap_, pendingLimitsAt);
    }

    /// @notice Sets the proposed limits, once their wait is over and before they lapse. Anyone may send it.
    function acceptLimits() external {
        uint256 at = pendingLimitsAt;
        if (at == 0 || block.timestamp < at || block.timestamp > at + ROLE_WINDOW) revert NotReady(at);
        uint256 maxPerClaim_ = pendingMaxPerClaim;
        uint256 dailyMintCap_ = pendingDailyMintCap;
        delete pendingMaxPerClaim;
        delete pendingDailyMintCap;
        delete pendingLimitsAt;
        _applyLimits(maxPerClaim_, dailyMintCap_);
    }

    function _applyLimits(uint256 maxPerClaim_, uint256 dailyMintCap_) private {
        uint256 now_ = mintable();
        _setLimits(maxPerClaim_, dailyMintCap_, hardDailyCap);
        budget = now_ > dailyMintCap_ ? dailyMintCap_ : now_;
        budgetAt = block.timestamp;
    }

    /// @notice The bridge always has an owner: without one nobody could unpause it or change its signer.
    function renounceOwnership() public pure override {
        revert OwnerRequired();
    }

    function _setLimits(uint256 maxPerClaim_, uint256 dailyMintCap_, uint256 ceiling) private {
        if (dailyMintCap_ > ceiling) revert OverHardCap(dailyMintCap_, ceiling);
        maxPerClaim = maxPerClaim_;
        dailyMintCap = dailyMintCap_;
        emit LimitsChanged(maxPerClaim_, dailyMintCap_);
    }
}
