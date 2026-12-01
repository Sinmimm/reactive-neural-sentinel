// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { SentinelToken } from "./SentinelToken.sol";

/// @title SentinelVault — holds demo SENT; pausable/quarantinable ONLY via SentinelGuard.
/// @notice Withdrawals are blocked while the vault is paused or while the
///         caller's funds are quarantined. A quarantine lasts 1 hour, after
///         which the Guard (owner) may release it. No AI, keeper, or EOA can
///         move funds — only the on-chain callback path can pause/quarantine.
contract SentinelVault {
    SentinelToken public immutable token;

    address public owner;
    address public guard;

    bool public paused;
    mapping(address => uint256) public deposits;
    mapping(address => uint256) public quarantinedAmount;
    mapping(address => uint256) public quarantinedUntil;
    uint256 public quarantineCount;

    uint256 public constant QUARANTINE_DURATION = 1 hours;

    event Deposited(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event Paused(address indexed by);
    event Unpaused(address indexed by);
    event Quarantined(address indexed user, uint256 amount, uint256 releaseAfter);
    event QuarantineReleased(address indexed user, uint256 amount);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    modifier onlyGuard() {
        require(msg.sender == guard, "not guard");
        _;
    }

    constructor(address token_) {
        token = SentinelToken(token_);
        owner = msg.sender;
    }

    /// @notice One-time wiring of the Guard (the callback contract).
    function setGuard(address guard_) external onlyOwner {
        require(guard == address(0), "guard set");
        require(guard_ != address(0), "zero guard");
        guard = guard_;
    }

    function deposit(uint256 amount) external {
        require(amount > 0, "zero");
        require(token.transferFrom(msg.sender, address(this), amount), "transfer failed");
        deposits[msg.sender] += amount;
        emit Deposited(msg.sender, amount);
    }

    function withdraw(uint256 amount) external {
        require(!paused, "vault paused");
        require(quarantinedAmount[msg.sender] == 0, "funds quarantined");
        require(deposits[msg.sender] >= amount, "insufficient");
        deposits[msg.sender] -= amount;
        require(token.transfer(msg.sender, amount), "transfer failed");
        emit Withdrawn(msg.sender, amount);
    }

    /// @notice Called by the Guard when the Sentinel scores >= 0.8.
    /// @dev Idempotent: a second quarantine of the same user is a no-op
    ///      (two different origin events can both flag the same user).
    function quarantine(address user) external onlyGuard {
        uint256 amount = deposits[user];
        require(amount > 0, "nothing to quarantine");
        if (quarantinedAmount[user] != 0) return;
        quarantinedAmount[user] = amount;
        quarantinedUntil[user] = block.timestamp + QUARANTINE_DURATION;
        quarantineCount += 1;
        if (!paused) {
            paused = true;
            emit Paused(msg.sender);
        }
        emit Quarantined(user, amount, quarantinedUntil[user]);
    }

    /// @notice Called by the Guard (owner) after the timelock expires.
    function releaseQuarantine(address user) external onlyGuard {
        uint256 amount = quarantinedAmount[user];
        require(amount > 0, "not quarantined");
        require(block.timestamp >= quarantinedUntil[user], "timelock active");
        quarantinedAmount[user] = 0;
        quarantinedUntil[user] = 0;
        quarantineCount -= 1;
        emit QuarantineReleased(user, amount);
        if (quarantineCount == 0 && paused) {
            paused = false;
            emit Unpaused(msg.sender);
        }
    }
}
