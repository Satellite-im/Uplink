// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Capped} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Capped.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {Nonces} from "@openzeppelin/contracts/utils/Nonces.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

/// @title Stardust v2, where the chain is the only ledger
/// @notice In v1 the relay kept everyone's Stardust and the token was only what left the app. In v2 the token is the
/// balance (Matt, 2026-12-09: "yes make it the only ledger"): earnings are minted to each person's wallet through the
/// bridge, and the app spends and sends by having the wallet sign one exact thing, which the relay submits and pays the
/// gas for ("Relay pays"). Design: the app's docs/stardust_token.md, "v2".
///
/// - **Minted** only by `minter`, the bridge (StardustBridgeV2), against vouchers the relay signed, as in v1.
/// - **Spent** with `spendWithSig`: the holder signs `Spend{from, amount, what, nonce, deadline}` (EIP-712, this
///   contract's own domain), and `spender`, the relay's payer key, submits it. The amount is burned and `Spent` says
///   what it bought: `what` is the keccak of the item's id in the app (a shop piece, a VPN gigabyte, …).
/// - **Sent** with `transferWithSig`: the holder signs `Transfer{from, to, amount, nonce, deadline}` and `spender`
///   submits it, for a send between friends that the relay pays the gas of.
/// - **Nonces**: one per holder, shared by spends and sends and used up in order, so each signature works once and one
///   signed earlier can't be slipped in after a later one. A holder may use up their next nonce themselves
///   (`useNonce`) to void a signature they gave and regret.
/// - **Roles**, each with v1's rule: the owner names the first minter and the first spender at once; every later one
///   waits `ROLE_DELAY`, announced on the chain, even when the role was taken away in between. Taking either away (to
///   nobody) is at once: it only stops things. The guardian (the watcher's hot key) can pause and nothing else; only
///   the owner unpauses. Paused, nothing is minted, spent or sent by signature; holders' own transfers go on, since
///   the pause guards the relay's keys, not the holders'.
/// - Kept from v1: no `permit`, no allowance asked of anyone, so no signature a page could ask for moves tokens
///   without naming one amount, one purpose and one deadline. Capped; 18 decimals; an owner always, moved in two steps.
contract StardustV2 is ERC20, ERC20Capped, Ownable2Step, EIP712, Nonces, Pausable {
    /// @notice A spend the holder signed. `amount` in the token's units; `what` the keccak of the item's id; `deadline`
    /// a Unix time in seconds, the last one it is good in.
    struct Spend {
        address from;
        uint256 amount;
        bytes32 what;
        uint256 nonce;
        uint64 deadline;
    }

    /// @notice A send the holder signed (EIP-712 type `Transfer`; named so here because ERC-20's event has the name).
    struct SignedTransfer {
        address from;
        address to;
        uint256 amount;
        uint256 nonce;
        uint64 deadline;
    }

    /// @notice The EIP-712 type hashes. The app signs exactly these types and the relay checks them.
    bytes32 public constant SPEND_TYPEHASH =
        keccak256("Spend(address from,uint256 amount,bytes32 what,uint256 nonce,uint64 deadline)");
    bytes32 public constant TRANSFER_TYPEHASH =
        keccak256("Transfer(address from,address to,uint256 amount,uint256 nonce,uint64 deadline)");

    /// @notice One whole Stardust in the token's units.
    uint256 public constant WHOLE = 1e18;

    /// @notice How long a new minter or spender waits between being proposed and acting.
    uint256 public constant ROLE_DELAY = 7 days;

    /// @notice How long after its wait a proposed minter or spender may still be accepted: one left longer lapses, so a
    /// proposal forgotten can't be taken up years on (2026-12-11 audit, L1).
    uint256 public constant ROLE_WINDOW = 30 days;

    /// @notice Who may mint: the bridge. Nobody until the owner names it.
    address public minter;
    bool public minterNamed;
    address public pendingMinter;
    uint256 public pendingMinterAt;

    /// @notice Who may submit signed spends and sends: the relay's payer key. Nobody until the owner names it.
    address public spender;
    bool public spenderNamed;
    address public pendingSpender;
    uint256 public pendingSpenderAt;

    /// @notice The hot key that can pause, and nothing else.
    address public guardian;

    event MinterChanged(address indexed previous, address indexed next);
    event MinterProposed(address indexed next, uint256 at);
    event SpenderChanged(address indexed previous, address indexed next);
    event SpenderProposed(address indexed next, uint256 at);
    event GuardianChanged(address indexed previous, address indexed next);

    /// @notice A signed spend was burned: `what` says what for, `nonce` which of the holder's signatures it was.
    event Spent(address indexed from, uint256 amount, bytes32 indexed what, uint256 nonce);

    /// @notice A signed send was made (the ERC-20 `Transfer` event comes with it).
    event TransferredWithSig(address indexed from, address indexed to, uint256 amount, uint256 nonce);

    /// @notice A holder used up a nonce without spending, voiding whatever they had signed with it.
    event NonceUsed(address indexed holder, uint256 nonce);

    error NotMinter(address caller);
    error NotSpender(address caller);
    error NotGuardianOrOwner(address caller);
    error RoleNotReady(address pending, uint256 at);
    error OwnerRequired();
    error ZeroAddress();
    error Expired(uint64 deadline);
    error NothingToMove();
    error WrongSigner(address recovered, address from);

    /// @param name_ The token's name.
    /// @param symbol_ Its symbol.
    /// @param cap_ The most that may be outstanding at once, in the token's units.
    /// @param owner_ Who names the minter, the spender and the guardian: a multisig on mainnet.
    /// @param guardian_ The watcher's pausing key.
    constructor(string memory name_, string memory symbol_, uint256 cap_, address owner_, address guardian_)
        ERC20(name_, symbol_)
        ERC20Capped(cap_)
        Ownable(owner_)
        EIP712("Stardust", "2")
    {
        if (guardian_ == address(0)) revert ZeroAddress();
        guardian = guardian_;
        emit GuardianChanged(address(0), guardian_);
    }

    // --- the minter -------------------------------------------------------------------------------------------------

    /// @notice Names the minter: the first one, or nobody, at once; any other after `ROLE_DELAY` (`acceptMinter`).
    function setMinter(address next) external onlyOwner {
        if (next == address(0) || !minterNamed) {
            delete pendingMinter;
            delete pendingMinterAt;
            emit MinterChanged(minter, next);
            minter = next;
            if (next != address(0)) minterNamed = true;
            return;
        }
        pendingMinter = next;
        pendingMinterAt = block.timestamp + ROLE_DELAY;
        emit MinterProposed(next, pendingMinterAt);
    }

    /// @notice Makes the pending minter the minter once its wait is over. Anyone may send it.
    function acceptMinter() external {
        address next = pendingMinter;
        if (next == address(0) || block.timestamp < pendingMinterAt || block.timestamp > pendingMinterAt + ROLE_WINDOW) {
            revert RoleNotReady(next, pendingMinterAt);
        }
        delete pendingMinter;
        delete pendingMinterAt;
        emit MinterChanged(minter, next);
        minter = next;
    }

    /// @notice Mints `amount` to `to`: the minter only, never past the cap, not while paused.
    function mint(address to, uint256 amount) external whenNotPaused {
        if (msg.sender != minter || msg.sender == address(0)) revert NotMinter(msg.sender);
        _mint(to, amount);
    }

    // --- the spender ------------------------------------------------------------------------------------------------

    /// @notice Names the spender, as `setMinter` names the minter.
    function setSpender(address next) external onlyOwner {
        if (next == address(0) || !spenderNamed) {
            delete pendingSpender;
            delete pendingSpenderAt;
            emit SpenderChanged(spender, next);
            spender = next;
            if (next != address(0)) spenderNamed = true;
            return;
        }
        pendingSpender = next;
        pendingSpenderAt = block.timestamp + ROLE_DELAY;
        emit SpenderProposed(next, pendingSpenderAt);
    }

    /// @notice Makes the pending spender the spender once its wait is over. Anyone may send it.
    function acceptSpender() external {
        address next = pendingSpender;
        if (next == address(0) || block.timestamp < pendingSpenderAt || block.timestamp > pendingSpenderAt + ROLE_WINDOW) {
            revert RoleNotReady(next, pendingSpenderAt);
        }
        delete pendingSpender;
        delete pendingSpenderAt;
        emit SpenderChanged(spender, next);
        spender = next;
    }

    // --- signed spends and sends ------------------------------------------------------------------------------------

    /// @notice Burns a spend `s.from` signed. The spender only, not while paused, once per nonce, by the deadline.
    function spendWithSig(Spend calldata s, bytes calldata signature) external whenNotPaused {
        _checkSpender();
        if (block.timestamp > s.deadline) revert Expired(s.deadline);
        if (s.amount == 0) revert NothingToMove();
        _useCheckedNonce(s.from, s.nonce);
        _checkSigner(spendDigest(s), signature, s.from);
        _burn(s.from, s.amount);
        emit Spent(s.from, s.amount, s.what, s.nonce);
    }

    /// @notice Moves a send `t.from` signed to `t.to`. The spender only, not while paused, once per nonce, by the
    /// deadline.
    function transferWithSig(SignedTransfer calldata t, bytes calldata signature) external whenNotPaused {
        _checkSpender();
        if (block.timestamp > t.deadline) revert Expired(t.deadline);
        if (t.amount == 0) revert NothingToMove();
        if (t.to == address(0)) revert ZeroAddress();
        _useCheckedNonce(t.from, t.nonce);
        _checkSigner(transferDigest(t), signature, t.from);
        _transfer(t.from, t.to, t.amount);
        emit TransferredWithSig(t.from, t.to, t.amount, t.nonce);
    }

    /// @notice Uses up the caller's next nonce, voiding any spend or send they signed with it.
    function useNonce() external returns (uint256 used) {
        used = _useNonce(msg.sender);
        emit NonceUsed(msg.sender, used);
    }

    /// @notice What a holder signs for `s`: the EIP-712 digest, for the relay and the app to check their encoding.
    function spendDigest(Spend calldata s) public view returns (bytes32) {
        return _hashTypedDataV4(
            keccak256(abi.encode(SPEND_TYPEHASH, s.from, s.amount, s.what, s.nonce, s.deadline))
        );
    }

    /// @notice What a holder signs for `t`.
    function transferDigest(SignedTransfer calldata t) public view returns (bytes32) {
        return _hashTypedDataV4(
            keccak256(abi.encode(TRANSFER_TYPEHASH, t.from, t.to, t.amount, t.nonce, t.deadline))
        );
    }

    /// @notice The domain separator: ("Stardust", "2", chain id, this contract).
    function domainSeparator() external view returns (bytes32) {
        return _domainSeparatorV4();
    }

    function _checkSpender() private view {
        if (msg.sender != spender || msg.sender == address(0)) revert NotSpender(msg.sender);
    }

    function _checkSigner(bytes32 digest, bytes calldata signature, address from) private pure {
        address recovered = ECDSA.recover(digest, signature);
        if (recovered != from) revert WrongSigner(recovered, from);
    }

    // --- pausing and the guardian -----------------------------------------------------------------------------------

    /// @notice Stops minting, signed spends and signed sends: the guardian or the owner.
    function pause() external {
        if (msg.sender != guardian && msg.sender != owner()) revert NotGuardianOrOwner(msg.sender);
        _pause();
    }

    /// @notice Lets them go on again: the owner only, after the cause is found.
    function unpause() external onlyOwner {
        _unpause();
    }

    /// @notice A new pausing key.
    function setGuardian(address next) external onlyOwner {
        if (next == address(0)) revert ZeroAddress();
        emit GuardianChanged(guardian, next);
        guardian = next;
    }

    /// @notice Refused: the token always has an owner, or its roles could never change and a pause never lift.
    function renounceOwnership() public pure override {
        revert OwnerRequired();
    }

    /// @dev ERC20Capped checks the cap on every mint here; both bases define `_update`, so it is named for both.
    function _update(address from, address to, uint256 value) internal override(ERC20, ERC20Capped) {
        super._update(from, to, value);
    }
}
