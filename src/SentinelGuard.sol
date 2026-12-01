// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

// Callback contract: deploy on the destination chain (Base Sepolia), after the reactive contract.
// Generated from the official Reactive MCP get_rc_template
// (reactive-lib-omni@3ade0dcf1d27e67e5783ef807e73a1b9e0c0cce8);
// quarantine logic added on top — see README.
// Run check_rc_source after every change.

import { AbstractCallback } from "@reactive/src/base/AbstractCallback.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { SentinelVault } from "./SentinelVault.sol";

/// @title SentinelGuard — executes what NeuralSentinel decides.
/// @notice score >= 0.8 → quarantine sender's vault funds + pause vault.
///         0.5 <= score < 0.8 → flag only (event, no state change).
///         Idempotent via logKey: a duplicate callback is a no-op.
///         The vault can only be unpaused by releasing every quarantine
///         after its 1-hour timelock (owner-only release through here).
contract SentinelGuard is AbstractCallback {
    uint256 public constant FLAG_THRESHOLD = 500_000;
    uint256 public constant QUARANTINE_THRESHOLD = 800_000;

    SentinelVault public immutable vault;
    address public owner;

    mapping(bytes32 => bool) public seenLogKey;

    event Flagged(address indexed from, address indexed to, uint256 value, uint256 score, bytes32 logKey);
    event Quarantined(address indexed from, address indexed to, uint256 value, uint256 score, bytes32 logKey);
    event QuarantineReleased(address indexed user);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    // `payable` so the contract can be funded at deployment.
    // callbackProxy_: the callback proxy on this chain. callbackSender_: the reactive contract (immutable).
    constructor(IPayable callbackProxy_, address callbackSender_, address vault_)
        payable
        AbstractCallback(callbackProxy_, callbackSender_)
    {
        vault = SentinelVault(vault_);
        owner = msg.sender;
    }

    /// @notice The callback; callable only by the service provider,
    ///         and only when the sender is the expected reactive contract.
    /// @dev Never reverts on a duplicate logKey — a duplicate callback is a no-op.
    function onScored(address rc, address from, address to, uint256 value, uint256 score, bytes32 logKey)
        external
        onlyServiceProvider
        onlyCallbackSender(rc)
    {
        if (seenLogKey[logKey]) return;
        seenLogKey[logKey] = true;

        if (score >= QUARANTINE_THRESHOLD) {
            vault.quarantine(from);
            emit Quarantined(from, to, value, score, logKey);
        } else if (score >= FLAG_THRESHOLD) {
            emit Flagged(from, to, value, score, logKey);
        }
    }

    /// @notice Release a quarantine after its timelock (owner only).
    /// @dev NOT a callback entry point: only the owner calls it directly, so
    ///      it deliberately has onlyOwner (not onlyServiceProvider /
    ///      onlyCallbackSender — those would make it uncallable). The MCP
    ///      check_rc_source flags this function as CALLBACK_UNGUARDED; that is
    ///      a false positive of its static pattern match (see work/day1-receipt.md).
    function release(address user) external onlyOwner {
        vault.releaseQuarantine(user);
        emit QuarantineReleased(user);
    }
}
