// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {P256} from "@openzeppelin/contracts/utils/cryptography/P256.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

/// @title Uplink's usernames, as records anyone can read
/// @notice Which identity key holds which Uplink username, kept where anyone can look it up without trusting Uplink's
/// relay (Matt, 2026-12-10: "Anyone could look up a username's owner without trusting the relay"). Design: the app's
/// docs/onchain_usernames.md.
///
/// - **A record** is a username's hash (`nameKey`: SHA-256 of `ghost-name v1|<name>`, the hash the relay keeps) →
///   the holder's P-256 identity key (compressed: `prefix`, `x`), its hub id (the first 16 bytes of SHA-256 of the
///   compressed key) and since when. The name itself is never on the chain. One identity holds one name.
/// - **No record changes without the identity's own key.** A claim and a release are signed by the identity key over
///   [signedBytes]; a move is the `ghost-move v1` statement the app already makes, signed by the old key and
///   countersigned by the new one. Every signature is checked here with P-256 (Monad's P256VERIFY precompile at
///   0x100, through OpenZeppelin's P256, which falls back to Solidity elsewhere).
/// - **Claims and moves come from `registrar`**, the relay's payer key, which pays their gas: its sending one is the
///   relay's word that its rules held (a name held 7 days, not reserved, the move's 24 hours over with no contest). A
///   stolen registrar key can claim free names for keys it makes up, and nothing else: it cannot take, move or
///   release anyone's name. **A release may be sent by anyone**, since the holder's signature is all it needs, so the
///   relay cannot hold a name someone gave up.
/// - **The owner can take a name back** only after announcing it on the chain `REVOKE_NOTICE` (7 days) before, for
///   impersonation or a name that should never have been given (Matt's choice, 2026-12-10).
/// - **A key that moved is retired** here for good, as on the relay: it can never claim or hold a name again, so an old
///   move statement can't be played back.
/// - **Roles** as Stardust v2's: the owner names the first registrar at once and every later one after `ROLE_DELAY`;
///   taking it away is at once. The guardian can only pause; only the owner unpauses. Paused, nothing is claimed,
///   released or moved.
contract UplinkNames is Ownable2Step, Pausable {
    struct Record {
        bytes32 x;
        uint8 prefix; // 2 or 3, the compressed key's first byte
        uint64 since; // Unix seconds: the block of a claim, or a move statement's own time
        bytes16 id;
    }

    /// @notice A move statement (the app's docs/COMPROMISE_RECOVERY.md, section 2), with each key given whole (x, y)
    /// so it can be checked; its compressed form is worked out here. `so` and `sn` are r then s, as the app signs.
    struct Move {
        bytes16 o;
        bytes32 okX;
        bytes32 okY;
        bytes16 n;
        bytes32 nkX;
        bytes32 nkY;
        uint64 t; // milliseconds
        bytes d; // the account device id, 32 ASCII hex, or empty
        bytes32 soR;
        bytes32 soS;
        bytes32 snR;
        bytes32 snS;
    }

    uint8 public constant CLAIM = 1;
    uint8 public constant RELEASE = 2;

    /// @notice What a claim or release signature starts with.
    bytes public constant WORDS = "ghost-name-chain v1\n";
    bytes public constant MOVE_WORDS = "ghost-move v1\n";

    /// @notice How long the owner's notice of taking a name back runs before it may be taken.
    uint256 public constant REVOKE_NOTICE = 7 days;

    /// @notice How long a new registrar waits between being proposed and acting.
    uint256 public constant ROLE_DELAY = 7 days;

    /// @notice How long after its wait a proposed registrar may still be accepted, and how long after its notice has
    /// run a name may still be taken back: left longer, either lapses (2026-12-11 audit, L1 and L6).
    uint256 public constant ROLE_WINDOW = 30 days;
    uint256 public constant REVOKE_WINDOW = 30 days;

    /// @notice How far ahead of the chain's clock a move statement's time may be, as the relay allows.
    uint256 public constant MOVE_AHEAD = 10 minutes;

    mapping(bytes32 nameKey => Record) internal _records;

    /// @notice The name hash an identity holds, or zero.
    mapping(bytes16 id => bytes32) public nameOf;

    /// @notice The nonce an identity's next claim or release signs. Used up by each.
    mapping(bytes16 id => uint64) public nonceOf;

    /// @notice Identities that moved to new keys: never holders again.
    mapping(bytes16 id => bool) public retired;

    /// @notice When the owner may take a name back (zero: no notice given).
    mapping(bytes32 nameKey => uint256) public revokeAt;

    address public registrar;
    bool public registrarNamed;
    address public pendingRegistrar;
    uint256 public pendingRegistrarAt;

    /// @notice The hot key that can pause, and nothing else.
    address public guardian;

    event Claimed(bytes32 indexed nameKey, bytes16 indexed id, bytes key);
    event Released(bytes32 indexed nameKey, bytes16 indexed id);
    event Moved(bytes32 indexed nameKey, bytes16 indexed from, bytes16 indexed to, bytes key);
    event RevokeAnnounced(bytes32 indexed nameKey, uint256 at);
    event RevokeCancelled(bytes32 indexed nameKey);
    event Revoked(bytes32 indexed nameKey, bytes16 indexed id);
    event RegistrarChanged(address indexed previous, address indexed next);
    event RegistrarProposed(address indexed next, uint256 at);
    event GuardianChanged(address indexed previous, address indexed next);

    error NotRegistrar(address caller);
    error NotGuardianOrOwner(address caller);
    error RoleNotReady(address pending, uint256 at);
    error ZeroAddress();
    error Expired(uint64 deadline);
    error BadKey();
    error BadSignature();
    error Taken(bytes32 nameKey, bytes16 holder);
    error AlreadyHeld(bytes32 nameKey);
    error NotHeld(bytes32 nameKey);
    error Retired(bytes16 id);
    error BadMove(string why);
    error NoNotice(bytes32 nameKey);
    error NoticeRunning(uint256 at);
    error NoticeLapsed(uint256 at);
    error BadName();

    /// @param owner_ Who names the registrar and guardian, and alone may take a name back: a multisig on mainnet.
    /// @param guardian_ The watcher's pausing key.
    constructor(address owner_, address guardian_) Ownable(owner_) {
        if (guardian_ == address(0)) revert ZeroAddress();
        guardian = guardian_;
        emit GuardianChanged(address(0), guardian_);
    }

    // --- reading ----------------------------------------------------------------------------------------------------

    /// @notice Who holds `nameKey`: their compressed key (33 bytes, empty for nobody), hub id and since when.
    function holderOf(bytes32 nameKey) external view returns (bytes memory key, bytes16 id, uint64 since) {
        Record storage r = _records[nameKey];
        if (r.id == bytes16(0)) return ("", bytes16(0), 0);
        return (abi.encodePacked(r.prefix, r.x), r.id, r.since);
    }

    /// @notice The hub id a compressed key makes: the first 16 bytes of its SHA-256.
    function idOf(uint8 prefix, bytes32 x) public pure returns (bytes16) {
        return bytes16(sha256(abi.encodePacked(prefix, x)));
    }

    /// @notice What a claim or release signs: the words, the chain, this contract, what it does, the name, the key (33
    /// bytes, compressed), the identity's nonce and the last second it is good in. The relay and the app make the same
    /// bytes (held to the vector in test/UplinkNames.t.sol); the key signs their SHA-256.
    function signedBytes(uint8 op, bytes32 nameKey, uint8 prefix, bytes32 x, uint64 nonce, uint64 deadline)
        public
        view
        returns (bytes memory)
    {
        return abi.encodePacked(
            abi.encodePacked(WORDS, block.chainid, address(this), op, nameKey), abi.encodePacked(prefix, x, nonce, deadline)
        );
    }

    // --- changing a record ------------------------------------------------------------------------------------------

    /// @notice Gives `nameKey` to the key (x, y), which signed it: the registrar only, the name free, the key not
    /// retired. A name the key held before is let go.
    function claim(bytes32 nameKey, bytes32 x, bytes32 y, uint64 deadline, bytes32 r, bytes32 s)
        external
        whenNotPaused
    {
        if (msg.sender != registrar || msg.sender == address(0)) revert NotRegistrar(msg.sender);
        if (block.timestamp > deadline) revert Expired(deadline);
        // The zero hash is "no name" in `nameOf`, and the zero id "nobody" in a record: neither is ever given.
        if (nameKey == bytes32(0)) revert BadName();
        uint8 prefix = _prefix(x, y);
        bytes16 id = idOf(prefix, x);
        if (id == bytes16(0)) revert BadKey();
        if (retired[id]) revert Retired(id);
        bytes16 holder = _records[nameKey].id;
        if (holder == id) revert AlreadyHeld(nameKey);
        if (holder != bytes16(0)) revert Taken(nameKey, holder);
        uint64 nonce = nonceOf[id];
        _check(signedBytes(CLAIM, nameKey, prefix, x, nonce, deadline), r, s, x, y);
        nonceOf[id] = nonce + 1;
        bytes32 before = nameOf[id];
        if (before != bytes32(0)) _drop(before, id);
        _records[nameKey] = Record({x: x, prefix: prefix, since: uint64(block.timestamp), id: id});
        nameOf[id] = nameKey;
        emit Claimed(nameKey, id, abi.encodePacked(prefix, x));
    }

    /// @notice Lets `nameKey` go, signed by its holder's key (x, y). Anyone may send it.
    function release(bytes32 nameKey, bytes32 y, uint64 deadline, bytes32 r, bytes32 s) external whenNotPaused {
        if (block.timestamp > deadline) revert Expired(deadline);
        Record memory rec = _records[nameKey];
        if (rec.id == bytes16(0)) revert NotHeld(nameKey);
        if (_prefix(rec.x, y) != rec.prefix) revert BadKey();
        uint64 nonce = nonceOf[rec.id];
        _check(signedBytes(RELEASE, nameKey, rec.prefix, rec.x, nonce, deadline), r, s, rec.x, y);
        nonceOf[rec.id] = nonce + 1;
        _drop(nameKey, rec.id);
    }

    /// @notice Hands the name the old identity of `m` holds to its new one: the registrar only, both signatures good,
    /// each key making its id, the new identity not retired. The old identity is retired; a name the new one held is
    /// let go, as the relay does.
    function move(Move calldata m) external whenNotPaused {
        if (msg.sender != registrar || msg.sender == address(0)) revert NotRegistrar(msg.sender);
        bytes32 nameKey = _checkMove(m);
        retired[m.o] = true;
        delete nameOf[m.o];
        bytes32 theirs = nameOf[m.n];
        if (theirs != bytes32(0)) _drop(theirs, m.n);
        uint8 nkPrefix = _prefix(m.nkX, m.nkY);
        // The statement's own time, which its signers chose, never dates the record before it was first held.
        uint64 held = _records[nameKey].since;
        uint64 said = uint64(m.t / 1000);
        _records[nameKey] = Record({x: m.nkX, prefix: nkPrefix, since: said > held ? said : held, id: m.n});
        nameOf[m.n] = nameKey;
        emit Moved(nameKey, m.o, m.n, abi.encodePacked(nkPrefix, m.nkX));
    }

    /// @notice What a move statement's old key signs (the app's lib/net/move_statement.dart, signedBytes): the words,
    /// the old id (16 bytes), the old key (33), the new id, the new key, the time (8 bytes) and the device id with its
    /// length (1 byte) in front. The new key signs these and the old signature (r then s).
    function moveBytes(Move calldata m) public pure returns (bytes memory) {
        return abi.encodePacked(
            abi.encodePacked(MOVE_WORDS, m.o, _prefix(m.okX, m.okY), m.okX),
            abi.encodePacked(m.n, _prefix(m.nkX, m.nkY), m.nkX, m.t, uint8(m.d.length), m.d)
        );
    }

    /// The name the old identity of `m` holds, where `m` is a good statement: the relay's rules for one
    /// (move.dart, read) and both signatures.
    function _checkMove(Move calldata m) private view returns (bytes32 nameKey) {
        if (idOf(_prefix(m.okX, m.okY), m.okX) != m.o || idOf(_prefix(m.nkX, m.nkY), m.nkX) != m.n) {
            revert BadMove("name");
        }
        if (m.o == m.n) revert BadMove("same");
        if (m.n == bytes16(0)) revert BadKey();
        if (m.d.length != 0 && m.d.length != 32) revert BadMove("device");
        if (uint256(m.t) > (block.timestamp + MOVE_AHEAD) * 1000) revert BadMove("future");
        if (retired[m.n]) revert Retired(m.n);
        nameKey = nameOf[m.o];
        if (nameKey == bytes32(0)) revert NotHeld(bytes32(m.o));
        bytes memory signed = moveBytes(m);
        _check(signed, m.soR, m.soS, m.okX, m.okY);
        _check(abi.encodePacked(signed, m.soR, m.soS), m.snR, m.snS, m.nkX, m.nkY);
    }

    // --- the owner taking a name back -------------------------------------------------------------------------------

    /// @notice Says on the chain that `nameKey` will be taken back once `REVOKE_NOTICE` has run.
    function announceRevoke(bytes32 nameKey) external onlyOwner {
        if (_records[nameKey].id == bytes16(0)) revert NotHeld(nameKey);
        uint256 at = block.timestamp + REVOKE_NOTICE;
        revokeAt[nameKey] = at;
        emit RevokeAnnounced(nameKey, at);
    }

    /// @notice Withdraws a notice.
    function cancelRevoke(bytes32 nameKey) external onlyOwner {
        if (revokeAt[nameKey] == 0) revert NoNotice(nameKey);
        delete revokeAt[nameKey];
        emit RevokeCancelled(nameKey);
    }

    /// @notice Takes `nameKey` back from whoever holds it, once its notice has run.
    function revoke(bytes32 nameKey) external onlyOwner {
        uint256 at = revokeAt[nameKey];
        if (at == 0) revert NoNotice(nameKey);
        if (block.timestamp < at) revert NoticeRunning(at);
        if (block.timestamp > at + REVOKE_WINDOW) revert NoticeLapsed(at);
        bytes16 id = _records[nameKey].id;
        if (id == bytes16(0)) revert NotHeld(nameKey);
        delete revokeAt[nameKey];
        delete _records[nameKey];
        delete nameOf[id];
        emit Revoked(nameKey, id);
    }

    // --- roles ------------------------------------------------------------------------------------------------------

    /// @notice Names the registrar: the first one, or nobody, at once; any other after `ROLE_DELAY` (`acceptRegistrar`).
    function setRegistrar(address next) external onlyOwner {
        if (next == address(0) || !registrarNamed) {
            delete pendingRegistrar;
            delete pendingRegistrarAt;
            emit RegistrarChanged(registrar, next);
            registrar = next;
            if (next != address(0)) registrarNamed = true;
            return;
        }
        pendingRegistrar = next;
        pendingRegistrarAt = block.timestamp + ROLE_DELAY;
        emit RegistrarProposed(next, pendingRegistrarAt);
    }

    /// @notice Makes the pending registrar the registrar once its wait is over. Anyone may send it.
    function acceptRegistrar() external {
        address next = pendingRegistrar;
        if (next == address(0) || block.timestamp < pendingRegistrarAt || block.timestamp > pendingRegistrarAt + ROLE_WINDOW) {
            revert RoleNotReady(next, pendingRegistrarAt);
        }
        delete pendingRegistrar;
        delete pendingRegistrarAt;
        emit RegistrarChanged(registrar, next);
        registrar = next;
    }

    function setGuardian(address next) external onlyOwner {
        if (next == address(0)) revert ZeroAddress();
        emit GuardianChanged(guardian, next);
        guardian = next;
    }

    /// @notice Stops claims, releases and moves: the guardian or the owner.
    function pause() external {
        if (msg.sender != guardian && msg.sender != owner()) revert NotGuardianOrOwner(msg.sender);
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    // --- inside -----------------------------------------------------------------------------------------------------

    function _drop(bytes32 nameKey, bytes16 id) private {
        delete _records[nameKey];
        delete nameOf[id];
        delete revokeAt[nameKey];
        emit Released(nameKey, id);
    }

    /// The compressed key's first byte for (x, y), which must be a point on P-256.
    function _prefix(bytes32 x, bytes32 y) private pure returns (uint8) {
        if (!P256.isValidPublicKey(x, y)) revert BadKey();
        return uint256(y) & 1 == 1 ? 3 : 2;
    }

    /// Reverts unless (r, s) is the key (x, y)'s P-256 signature over the SHA-256 of `message`. Either s of the pair is
    /// taken (the app's signatures aren't made low-s); a signature can't be used twice anyway, as each signs a nonce or
    /// retires a key.
    function _check(bytes memory message, bytes32 r, bytes32 s, bytes32 x, bytes32 y) internal view {
        uint256 si = uint256(s);
        if (si >= _N) revert BadSignature();
        if (si > _HALF_N) si = _N - si;
        if (!P256.verify(sha256(message), r, bytes32(si), x, y)) revert BadSignature();
    }

    uint256 private constant _N = 0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551;
    uint256 private constant _HALF_N = 0x7fffffff800000007fffffffffffffffde737d56d38bcf4279dce5617e3192a8;
}
