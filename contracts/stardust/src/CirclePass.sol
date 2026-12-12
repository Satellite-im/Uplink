// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";

/// @title CirclePass, paying in Stardust to be in an Uplink circle
/// @notice Matt, 2026-12-09: "paid circles where users can deposit crypto into a contract (for now use stardust) in
/// able to get access forever or for time gated (x tokens per days) so that traders and such can share trades with
/// users that pay to view the content", and of paying by the post: "deposit a disposable balance and each post a member
/// makes takes a fraction of stardust". docs/paid_circles.md is the design.
///
/// A circle's owner, from their wallet, sets its terms under a tag of their choosing (the app makes it from the
/// circle). Terms are kept per (owner, tag), so nobody else can set or change another's. They say any of:
/// - **access**: `price` for `periodDays` days, bought any number of periods ahead; or, with `periodDays` 0, `price`
///   once for access forever;
/// - **posts**: `postPrice` for each post a member makes, drawn from a balance they deposit here.
///
/// **Access** is paid straight on: the payer's Stardust goes to the circle's `payee`, less the fee to `treasury`, in
/// the same transaction, and `accessUntil` moves on. This contract holds none of it.
///
/// **Posts** are paid as a one-way channel. A member deposits from a wallet; the deposit is held here, in an account of
/// that member and that wallet (so nobody can take a member's place by depositing first: their deposit makes an account
/// of their own wallet's). Each post the member makes carries a receipt the wallet signed (EIP-712 `Spend`): "with
/// `post` I have spent `total` in this circle, all told, in this `epoch` of my account". Readers check it, so a post
/// without one is not shown, and one copied from another post is no receipt for this one (2026-12-11 audit, L8).
/// The circle's payee, or anyone, brings the newest receipt to `collect` and is paid what it says beyond what
/// was collected before. A member who wants the rest back says `leave`, waits `NOTICE` (so the payee can collect the
/// receipts already given), and then `withdraw`s it, which ends the account's epoch: no receipt of it pays after.
///
/// Reviewed 2026-12-09 (docs/paid_circles.md, "Review"): accounts per wallet, epochs in receipts, the period checked in
/// `buy`, and no payee that strands tokens came of it.
///
/// The app never holds an Uplink id on the chain: `member` is a hash of the circle's tag and the member's id, so the
/// chain shows that a wallet paid for something, not who it is in Uplink.
///
/// Roles: the owner (a multisig, in two steps) sets the fee, at most `MAX_FEE_BPS`, and the treasury. Nothing here
/// can move a member's deposit but the member's own wallet and their own receipts.
contract CirclePass is EIP712, Ownable2Step {
    using SafeERC20 for IERC20;

    struct Terms {
        address payee; // who is paid; address(0): no terms set
        uint256 price; // for access, in the token's units; 0: access is not sold
        uint32 periodDays; // days a `price` buys; 0: `price` once buys access forever
        uint256 postPrice; // for each post, in the token's units; 0: posts cost nothing
    }

    struct Account {
        uint256 deposited; // all told
        uint256 collected; // all told, paid out against receipts
        uint64 leavingAt; // when `withdraw` may run; 0: not leaving
        uint32 epoch; // receipts are good only in the epoch they name; one on from each `withdraw`
    }

    /// @notice A receipt's EIP-712 type hash: what a member's wallet signs for each post.
    bytes32 public constant SPEND_TYPEHASH =
        keccak256("Spend(address circleOwner,bytes32 tag,bytes32 member,uint32 epoch,uint256 total,bytes32 post)");

    /// @notice How long after `leave` the rest of a deposit may be withdrawn: time for the payee to collect.
    uint64 public constant NOTICE = 7 days;

    /// @notice The highest fee, in hundredths of a percent (10%).
    uint16 public constant MAX_FEE_BPS = 1000;

    /// @notice The most periods bought at once, so `accessUntil` can't overflow.
    uint256 public constant MAX_PERIODS = 3650;

    /// @notice Forever, as `accessUntil` says it.
    uint64 public constant FOREVER = type(uint64).max;

    /// @notice The token paid in (Stardust).
    IERC20 public immutable token;

    /// @notice Uplink's share of every payment, in hundredths of a percent, and where it goes.
    uint16 public feeBps;
    address public treasury;

    /// @notice A higher fee proposed, and the time from which `acceptFee` sets it (zero: none). A fee raised waits
    /// `NOTICE`, as long as a member's leave, so receipts already given are collected at the fee they were given under
    /// (2026-12-11 audit, L3).
    uint16 public pendingFeeBps;
    uint64 public pendingFeeAt;

    mapping(bytes32 circle => Terms) internal _terms;
    mapping(bytes32 circle => mapping(bytes32 member => uint64)) internal _until;
    mapping(bytes32 circle => mapping(bytes32 member => mapping(address wallet => Account))) internal _accounts;

    event TermsSet(address indexed circleOwner, bytes32 indexed tag, address payee, uint256 price, uint32 periodDays, uint256 postPrice);
    event Bought(address indexed circleOwner, bytes32 indexed tag, bytes32 indexed member, address payer, uint256 cost, uint64 until);
    event Deposited(address indexed circleOwner, bytes32 indexed tag, bytes32 indexed member, address wallet, uint256 amount);
    event Collected(address indexed circleOwner, bytes32 indexed tag, bytes32 indexed member, address wallet, uint256 total, uint256 paid);
    event Leaving(address indexed circleOwner, bytes32 indexed tag, bytes32 indexed member, address wallet, uint64 at);
    event Withdrawn(address indexed circleOwner, bytes32 indexed tag, bytes32 indexed member, address wallet, uint256 amount, uint32 epoch);
    event FeeChanged(uint16 feeBps, address treasury);
    event FeeProposed(uint16 feeBps, uint64 at);

    error ZeroAddress();
    error FeeTooHigh(uint16 feeBps);
    error NoTerms();
    error NotSold();
    error BadPeriods(uint256 periods);
    error AlreadyForever();
    error CostAbove(uint256 cost, uint256 maxCost);
    error PeriodChanged(uint32 periodDays, uint32 expected);
    error BadPayee();
    error NotPostPaid();
    error NothingDeposited();
    error ReceiptAboveDeposit(uint256 total, uint256 deposited);
    error NothingNew(uint256 total, uint256 collected);
    error BadReceipt();
    error NotLeaving();
    error TooSoon(uint64 at);
    error NoFeeProposed();

    constructor(IERC20 token_, address owner_, address treasury_, uint16 feeBps_)
        EIP712("Uplink Circle Pass", "2")
        Ownable(owner_)
    {
        if (address(token_) == address(0) || treasury_ == address(0)) revert ZeroAddress();
        if (treasury_ == address(token_)) revert BadPayee();
        if (feeBps_ > MAX_FEE_BPS) revert FeeTooHigh(feeBps_);
        token = token_;
        treasury = treasury_;
        feeBps = feeBps_;
        emit FeeChanged(feeBps_, treasury_);
    }

    // ---- the circle's owner -----------------------------------------------------------------------------------------

    /// @notice Sets (or changes) the terms of the caller's circle `tag`. Time already bought and deposits already made
    /// are kept as they are; a new price counts from the next payment. `payee` address(0) takes the terms away.
    function setTerms(bytes32 tag, address payee, uint256 price, uint32 periodDays, uint256 postPrice) external {
        // Paid to this contract or the token, collected tokens would be stuck for good.
        if (payee == address(this) || payee == address(token)) revert BadPayee();
        _terms[circleOf(msg.sender, tag)] = Terms(payee, price, periodDays, postPrice);
        emit TermsSet(msg.sender, tag, payee, price, periodDays, postPrice);
    }

    // ---- access -----------------------------------------------------------------------------------------------------

    /// @notice Buys `member` access to `circleOwner`'s circle `tag`: `periods` periods on from when it now ends (or from
    /// now), or forever where the terms sell it once. `maxCost` is the most the payer agreed to, so terms changed while
    /// the transaction waited cost nothing unexpected, and `periodDays` the period the payer was shown (0 for life), so
    /// a period shortened meanwhile at the same price is refused. The caller must have approved this contract for the
    /// cost.
    function buy(address circleOwner, bytes32 tag, bytes32 member, uint256 periods, uint32 periodDays, uint256 maxCost) external returns (uint64 until) {
        bytes32 c = circleOf(circleOwner, tag);
        Terms memory t = _terms[c];
        if (t.payee == address(0)) revert NoTerms();
        if (t.price == 0) revert NotSold();
        if (t.periodDays != periodDays) revert PeriodChanged(t.periodDays, periodDays);
        uint64 had = _until[c][member];
        uint256 cost;
        if (t.periodDays == 0) {
            if (had == FOREVER) revert AlreadyForever();
            cost = t.price;
            until = FOREVER;
        } else {
            if (periods == 0 || periods > MAX_PERIODS) revert BadPeriods(periods);
            if (had == FOREVER) revert AlreadyForever();
            cost = t.price * periods;
            uint64 from = had > block.timestamp ? had : uint64(block.timestamp);
            until = from + uint64(periods) * uint64(t.periodDays) * 1 days;
        }
        if (cost > maxCost) revert CostAbove(cost, maxCost);
        _until[c][member] = until;
        emit Bought(circleOwner, tag, member, msg.sender, cost, until);
        _pay(msg.sender, t.payee, cost);
    }

    /// @notice When `member`'s access to the circle ends (a Unix time in seconds): 0 never bought, `FOREVER` forever.
    function accessUntil(address circleOwner, bytes32 tag, bytes32 member) external view returns (uint64) {
        return _until[circleOf(circleOwner, tag)][member];
    }

    // ---- posts ------------------------------------------------------------------------------------------------------

    /// @notice Puts `amount` in the account of `member` and the calling wallet, for posts in the circle. The wallet
    /// signs that account's receipts and alone may add to it, leave and withdraw. A deposit calls off a `leave`.
    function deposit(address circleOwner, bytes32 tag, bytes32 member, uint256 amount) external {
        bytes32 c = circleOf(circleOwner, tag);
        if (_terms[c].payee == address(0)) revert NoTerms();
        if (_terms[c].postPrice == 0) revert NotPostPaid();
        if (amount == 0) revert NothingDeposited();
        Account storage a = _accounts[c][member][msg.sender];
        a.deposited += amount;
        a.leavingAt = 0;
        emit Deposited(circleOwner, tag, member, msg.sender, amount);
        token.safeTransferFrom(msg.sender, address(this), amount);
    }

    /// @notice Pays the circle's payee what `wallet`'s receipt for `member` says was spent beyond what was collected
    /// before, in the account's current epoch. `post` is the post it was signed for (a hash the app makes): the contract
    /// only checks it was signed. Anyone may bring it; only the payee (and the treasury) are paid.
    function collect(address circleOwner, bytes32 tag, bytes32 member, address wallet, uint256 total, bytes32 post, bytes calldata signature)
        external
        returns (uint256 paid)
    {
        bytes32 c = circleOf(circleOwner, tag);
        Account storage a = _accounts[c][member][wallet];
        if (a.deposited == 0) revert NothingDeposited();
        if (total > a.deposited) revert ReceiptAboveDeposit(total, a.deposited);
        if (total <= a.collected) revert NothingNew(total, a.collected);
        if (ECDSA.recover(spendDigest(circleOwner, tag, member, a.epoch, total, post), signature) != wallet) revert BadReceipt();
        address payee = _terms[c].payee;
        if (payee == address(0)) revert NoTerms();
        paid = total - a.collected;
        a.collected = total;
        emit Collected(circleOwner, tag, member, wallet, total, paid);
        _payFromHere(payee, paid);
    }

    /// @notice Starts the notice on the caller's account for `member`: after `NOTICE`, `withdraw` gives back what was
    /// never collected.
    function leave(address circleOwner, bytes32 tag, bytes32 member) external {
        Account storage a = _accounts[circleOf(circleOwner, tag)][member][msg.sender];
        if (a.deposited == 0) revert NothingDeposited();
        a.leavingAt = uint64(block.timestamp) + NOTICE;
        emit Leaving(circleOwner, tag, member, msg.sender, a.leavingAt);
    }

    /// @notice After the notice, gives the caller back what was never collected, and ends the account's epoch: every
    /// receipt given in it is worth nothing after, whatever is deposited later.
    function withdraw(address circleOwner, bytes32 tag, bytes32 member) external returns (uint256 amount) {
        Account storage a = _accounts[circleOf(circleOwner, tag)][member][msg.sender];
        if (a.leavingAt == 0) revert NotLeaving();
        if (block.timestamp < a.leavingAt) revert TooSoon(a.leavingAt);
        amount = a.deposited - a.collected;
        a.deposited = a.collected;
        a.leavingAt = 0;
        a.epoch += 1;
        emit Withdrawn(circleOwner, tag, member, msg.sender, amount, a.epoch);
        token.safeTransfer(msg.sender, amount);
    }

    /// @notice The account of `member` and `wallet` for posts, as readers check receipts against it.
    function accountOf(address circleOwner, bytes32 tag, bytes32 member, address wallet) external view returns (Account memory) {
        return _accounts[circleOf(circleOwner, tag)][member][wallet];
    }

    /// @notice The digest a member's wallet signs for a receipt.
    function spendDigest(address circleOwner, bytes32 tag, bytes32 member, uint32 epoch, uint256 total, bytes32 post) public view returns (bytes32) {
        return _hashTypedDataV4(keccak256(abi.encode(SPEND_TYPEHASH, circleOwner, tag, member, epoch, total, post)));
    }

    function domainSeparator() external view returns (bytes32) {
        return _domainSeparatorV4();
    }

    // ---- reading ----------------------------------------------------------------------------------------------------

    /// @notice A circle's key here: its owner's wallet and their tag.
    function circleOf(address circleOwner, bytes32 tag) public pure returns (bytes32) {
        return keccak256(abi.encode(circleOwner, tag));
    }

    function termsOf(address circleOwner, bytes32 tag) external view returns (Terms memory) {
        return _terms[circleOf(circleOwner, tag)];
    }

    // ---- the fee ----------------------------------------------------------------------------------------------------

    /// @notice The treasury, and a fee no higher than it is, at once; a fee raised is proposed, and set by `acceptFee`
    /// after `NOTICE`. A treasury that is this contract or the token is refused: the fee would be stuck there.
    function setFee(uint16 feeBps_, address treasury_) external onlyOwner {
        if (treasury_ == address(0)) revert ZeroAddress();
        if (treasury_ == address(this) || treasury_ == address(token)) revert BadPayee();
        if (feeBps_ > MAX_FEE_BPS) revert FeeTooHigh(feeBps_);
        treasury = treasury_;
        delete pendingFeeBps;
        delete pendingFeeAt;
        if (feeBps_ <= feeBps) {
            feeBps = feeBps_;
            emit FeeChanged(feeBps_, treasury_);
            return;
        }
        emit FeeChanged(feeBps, treasury_);
        pendingFeeBps = feeBps_;
        pendingFeeAt = uint64(block.timestamp) + NOTICE;
        emit FeeProposed(feeBps_, pendingFeeAt);
    }

    /// @notice Sets the proposed fee once its notice has run. Anyone may send it.
    function acceptFee() external {
        uint64 at = pendingFeeAt;
        if (at == 0) revert NoFeeProposed();
        if (block.timestamp < at) revert TooSoon(at);
        feeBps = pendingFeeBps;
        delete pendingFeeBps;
        delete pendingFeeAt;
        emit FeeChanged(feeBps, treasury);
    }

    /// @notice Ownership is handed over, never given up: the fee would be stuck as it is.
    function renounceOwnership() public pure override {
        revert ZeroAddress();
    }

    function _fee(uint256 amount) internal view returns (uint256) {
        return amount * feeBps / 10_000;
    }

    function _pay(address from, address payee, uint256 amount) internal {
        uint256 fee = _fee(amount);
        if (fee > 0) token.safeTransferFrom(from, treasury, fee);
        token.safeTransferFrom(from, payee, amount - fee);
    }

    function _payFromHere(address payee, uint256 amount) internal {
        uint256 fee = _fee(amount);
        if (fee > 0) token.safeTransfer(treasury, fee);
        token.safeTransfer(payee, amount - fee);
    }
}
