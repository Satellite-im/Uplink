// SPDX-License-Identifier: AGPL-3.0-only
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {ERC20Capped} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Capped.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

/// @title Stardust, Uplink's points as a token
/// @notice Stardust is earned and spent in the Uplink app, on the relay's own ledger. This token is what free Stardust
/// becomes when someone withdraws it, and what is burned when they bring it back (docs/stardust_token.md).
///
/// - Minted only by the bridge (StardustBridge, which holds MINTER_ROLE), against a voucher the relay signed after it
///   took the same Stardust from the account.
/// - Burned by its holder with `sendToApp`, which the relay reads to credit the account the deposit code belongs to.
///   No allowance is involved, so there is nothing to approve and nothing for a phishing page to ask for.
/// - Capped: no more than `cap()` outstanding at once. Burned tokens make room again.
/// - 18 decimals, as ETH and MON have; the app counts whole Stardust, one being 10^18 units.
/// - ERC-2612 permits, so a wallet can sign an approval instead of sending one.
contract Stardust is ERC20, ERC20Permit, ERC20Capped, AccessControl {
    /// @notice Who may mint: the bridge, granted by the admin (a multisig) once both are deployed.
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");

    /// @notice One whole Stardust in the token's units. `sendToApp` takes whole Stardust only, since the app's ledger
    /// counts nothing smaller and a part burned would be a part lost.
    uint256 public constant WHOLE = 1e18;

    /// @notice Tokens burned for the app: `code` is the one-time deposit code the relay gave the account, the only
    /// thing on the chain that ties the burn to anyone in Uplink, and only the relay knows whose it is.
    event SentToApp(address indexed from, bytes32 indexed code, uint256 amount);

    /// @notice The admin can not be the zero address: nobody could then grant the bridge its role.
    error NoAdmin();

    /// @notice `sendToApp` was asked to burn nothing.
    error NothingSent();

    /// @notice `sendToApp` was asked to burn a part of a Stardust.
    error NotWholeStardust(uint256 amount);

    /// @param name_ The token's name, chosen at deploy.
    /// @param symbol_ Its symbol, chosen at deploy.
    /// @param cap_ The most that may be outstanding at once, in the token's units (1,000,000,000 × 10^18 proposed).
    /// @param admin Who grants and takes back MINTER_ROLE: a multisig.
    constructor(string memory name_, string memory symbol_, uint256 cap_, address admin)
        ERC20(name_, symbol_)
        ERC20Permit(name_)
        ERC20Capped(cap_)
    {
        if (admin == address(0)) revert NoAdmin();
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
    }

    /// @notice Mints `amount` to `to`. Only the bridge, and never past the cap.
    function mint(address to, uint256 amount) external onlyRole(MINTER_ROLE) {
        _mint(to, amount);
    }

    /// @notice Burns `amount` (whole Stardust) of the caller's own tokens for the app to credit to the account whose
    /// deposit `code` it is. The tokens are gone either way: a code the relay doesn't know is kept on a list for
    /// support, never credited twice.
    function sendToApp(bytes32 code, uint256 amount) external {
        if (amount == 0) revert NothingSent();
        if (amount % WHOLE != 0) revert NotWholeStardust(amount);
        _burn(msg.sender, amount);
        emit SentToApp(msg.sender, code, amount);
    }

    /// @dev ERC20Capped checks the cap on every mint here; both bases define `_update`, so it is named for both.
    function _update(address from, address to, uint256 value) internal override(ERC20, ERC20Capped) {
        super._update(from, to, value);
    }
}
