// SPDX-License-Identifier: AGPL-3.0-only
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Capped} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Capped.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";

/// @title Stardust, Uplink's points as a token
/// @notice Stardust is earned and spent in the Uplink app, on the relay's own ledger. This token is what free Stardust
/// becomes when someone withdraws it, and what is burned when they bring it back (docs/stardust_token.md).
///
/// - Minted only by `minter`, the bridge (StardustBridge), against a voucher the relay signed after it took the same
///   Stardust from the account. There is one minter. The owner names the first one at once; every later one only
///   after `MINTER_DELAY`, announced on the chain (`MinterProposed`) for anyone to see coming, even when the minter was
///   taken away in between. So the owner's key can't mint past the bridge's limits on a moment's notice (2026-12-08
///   audit). Taking the minter away (to nobody) is at once: it only stops minting.
/// - Burned by its holder with `sendToApp`, which the relay reads to credit the account the deposit code belongs to.
///   No allowance is involved: nothing in Uplink ever asks a wallet to approve anything. There are no permits
///   (EIP-2612), so no signature a page could ask for moves anyone's tokens.
/// - Capped: no more than `cap()` outstanding at once. Burned tokens make room again.
/// - 18 decimals, as ETH and MON have; the app counts whole Stardust, one being 10^18 units.
/// - The owner (a multisig) moves in two steps and is never given up.
contract Stardust is ERC20, ERC20Capped, Ownable2Step {
    /// @notice One whole Stardust in the token's units. `sendToApp` takes whole Stardust only, since the app's ledger
    /// counts nothing smaller and a part burned would be a part lost.
    uint256 public constant WHOLE = 1e18;

    /// @notice How long a new minter waits between being proposed and minting.
    uint256 public constant MINTER_DELAY = 7 days;

    /// @notice Who may mint: the bridge. Nobody until the owner names it.
    address public minter;

    /// @notice Whether a minter has ever been named. Only the first naming is at once: without this, taking the
    /// minter away and naming another would skip the wait.
    bool public minterNamed;

    /// @notice A minter proposed, and the time from which `acceptMinter` makes it the minter.
    address public pendingMinter;
    uint256 public pendingMinterAt;

    /// @notice Tokens burned for the app: `code` is the deposit code the relay gave the account, the only thing on the
    /// chain that ties the burn to anyone in Uplink, and only the relay knows whose it is.
    event SentToApp(address indexed from, bytes32 indexed code, uint256 amount);
    event MinterChanged(address indexed previous, address indexed next);
    event MinterProposed(address indexed next, uint256 at);

    /// @notice Only the minter mints.
    error NotMinter(address caller);

    /// @notice No minter was proposed, or its wait is not over.
    error MinterNotReady(address pending, uint256 at);

    /// @notice The token always has an owner: without one its minter could never change.
    error OwnerRequired();

    /// @notice `sendToApp` was asked to burn nothing.
    error NothingSent();

    /// @notice `sendToApp` was asked to burn a part of a Stardust.
    error NotWholeStardust(uint256 amount);

    /// @param name_ The token's name, chosen at deploy.
    /// @param symbol_ Its symbol, chosen at deploy.
    /// @param cap_ The most that may be outstanding at once, in the token's units (1,000,000,000 × 10^18 proposed).
    /// @param owner_ Who names the minter: a multisig.
    constructor(string memory name_, string memory symbol_, uint256 cap_, address owner_)
        ERC20(name_, symbol_)
        ERC20Capped(cap_)
        Ownable(owner_)
    {}

    // --- the minter -------------------------------------------------------------------------------------------------

    /// @notice Names the minter. The very first one, and taking it away (`next` the zero address), take effect at
    /// once; any other waits `MINTER_DELAY` and is made the minter by `acceptMinter`, even when there is none now.
    /// Proposing again replaces a pending proposal and starts its wait over.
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
        pendingMinterAt = block.timestamp + MINTER_DELAY;
        emit MinterProposed(next, pendingMinterAt);
    }

    /// @notice Makes the pending minter the minter, once its wait is over. Anyone may send it.
    function acceptMinter() external {
        address next = pendingMinter;
        if (next == address(0) || block.timestamp < pendingMinterAt) revert MinterNotReady(next, pendingMinterAt);
        delete pendingMinter;
        delete pendingMinterAt;
        emit MinterChanged(minter, next);
        minter = next;
    }

    /// @notice Mints `amount` to `to`. Only the minter, and never past the cap; nobody while there is none.
    function mint(address to, uint256 amount) external {
        if (msg.sender != minter || msg.sender == address(0)) revert NotMinter(msg.sender);
        _mint(to, amount);
    }

    // --- deposits ---------------------------------------------------------------------------------------------------

    /// @notice Burns `amount` (whole Stardust) of the caller's own tokens for the app to credit to the account whose
    /// deposit `code` it is. The tokens are gone either way: a code the relay doesn't know is kept on a list for
    /// support, never credited twice.
    function sendToApp(bytes32 code, uint256 amount) external {
        if (amount == 0) revert NothingSent();
        if (amount % WHOLE != 0) revert NotWholeStardust(amount);
        _burn(msg.sender, amount);
        emit SentToApp(msg.sender, code, amount);
    }

    /// @notice Refused: see `OwnerRequired`.
    function renounceOwnership() public pure override {
        revert OwnerRequired();
    }

    /// @dev ERC20Capped checks the cap on every mint here; both bases define `_update`, so it is named for both.
    function _update(address from, address to, uint256 value) internal override(ERC20, ERC20Capped) {
        super._update(from, to, value);
    }
}
