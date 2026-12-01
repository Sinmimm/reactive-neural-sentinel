// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

// Reactive contract: deploy on Reactive Network (Lasna).
// Generated from the official Reactive MCP get_rc_template
// (reactive-lib-omni@3ade0dcf1d27e67e5783ef807e73a1b9e0c0cce8);
// logic, features and model added on top — see ml/spec.md.
// Run check_rc_source after every change.

import { ISystemContract } from "@reactive/src/interfaces/ISystemContract.sol";
import { IReactive } from "@reactive/src/interfaces/IReactive.sol";
import { AbstractReactive } from "@reactive/src/base/AbstractReactive.sol";

/// @title NeuralSentinel — MLP 4→4→1 inference INSIDE a reactive contract.
/// @notice Subscribes to Transfer on the origin token (Base Sepolia), scores
///         each transfer from 4 on-chain features, emits Scored, and requests
///         a callback only when score >= FLAG (0.5). Score >= QUARANTINE (0.8)
///         makes the Guard pause the vault + quarantine the sender's funds.
///         Idempotent via logKey: the same log can never score twice.
/// @dev Never reverts in react(): a reverted reaction is still charged.
contract NeuralSentinel is AbstractReactive {
    error NotOwner(address caller_);

    uint64 private constant CALLBACK_GAS_LIMIT = 1000000;

    // ---- model constants (see ml/spec.md) ----
    uint256 public constant SCALE = 1_000_000;
    uint256 public constant FLAG_THRESHOLD = 500_000;
    uint256 public constant QUARANTINE_THRESHOLD = 800_000;
    uint256 public constant MEDIAN_WINDOW = 16;
    uint256 public constant BURST_WINDOW = 3600; // 1 hour
    uint256 public constant MAX_AGE = 86400; // 1 day
    uint256 public constant MAX_BURST = 10;

    bytes32 public constant TOPIC_TRANSFER =
        0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef;

    uint256 public constant ORIGIN_CHAIN_ID = 84532; // Base Sepolia

    // ---- model weights (fixed-point, SCALE) ----
    int256[4][4] public W1;
    int256[4] public b1;
    int256[4] public W2;
    int256 public b2;
    uint256 public weightsVersion;

    // ---- feature state ----
    mapping(address => uint256) public firstSeen;
    mapping(address => uint256) public burstCount;
    mapping(address => uint256) public burstWindowStart;
    uint256[16] public recentValues;
    uint256 public recentIndex;
    uint256 public recentCount;
    mapping(bytes32 => bool) public processed;

    address private immutable _owner;
    address public originContract;
    address private _callback;

    event Scored(address indexed from, address indexed to, uint256 value, uint256 score, bytes32 logKey);
    event WeightsUpdated(uint256 version);
    event OriginChanged(address indexed origin);
    event CallbackChanged(address indexed callback);

    // `payable` so the contract can be funded at deployment.
    constructor(
        address origin_,
        int256[4][4] memory w1_,
        int256[4] memory b1_,
        int256[4] memory w2_,
        int256 b2_
    ) payable {
        _owner = msg.sender;
        originContract = origin_;
        W1 = w1_;
        b1 = b1_;
        W2 = w2_;
        b2 = b2_;
        _subscribe();
    }

    modifier onlyOwner() {
        if (msg.sender != _owner) revert NotOwner(msg.sender);
        _;
    }

    /// @notice Set after deploying the callback contract with this contract's address.
    function setCallback(address callback_) external onlyOwner {
        _callback = callback_;
        emit CallbackChanged(callback_);
    }

    /// @notice Update the model weights (owner only, versioned for auditability).
    function setWeights(
        int256[4][4] calldata w1_,
        int256[4] calldata b1_,
        int256[4] calldata w2_,
        int256 b2_
    ) external onlyOwner {
        W1 = w1_;
        b1 = b1_;
        W2 = w2_;
        b2 = b2_;
        weightsVersion += 1;
        emit WeightsUpdated(weightsVersion);
    }

    /// @notice Narrow (or widen) the monitored origin contract. Re-subscribes.
    function setOrigin(address origin_) external onlyOwner {
        _unsubscribe();
        originContract = origin_;
        emit OriginChanged(origin_);
        _subscribe();
    }

    /// @notice Stop reacting, and paying for reactions.
    function pause() external onlyOwner {
        _unsubscribe();
    }

    /// @notice Resume. Settles debt from the balance first: a contract in debt receives nothing.
    function resume() external payable onlyOwner {
        _coverDebt();
        _subscribe();
    }

    // ---- public inference (transparency: anyone can verify a score) ----

    /// @notice Run the MLP on already-normalized features (each 0..SCALE).
    function score(uint256[4] calldata x) external view returns (uint256) {
        return _score(x);
    }

    // ---- reactive entry point ----

    /// @inheritdoc IReactive
    function react(LogRecord calldata log_) external onlySystem {
        if (log_.topic0 != uint256(TOPIC_TRANSFER)) return;

        // NOTE: the local test harness synthesizes LogRecords with txHash = 0
        // and logIndex = 0 for every log, so the key also covers the full log
        // content. On the real network txHash + logIndex alone are unique
        // per log; the extra fields can only collide for two byte-identical
        // deliveries of the same log — which is exactly what dedup must catch.
        bytes32 logKey = keccak256(
            abi.encode(
                log_.txHash,
                log_.logIndex,
                log_.chainId,
                log_.contractAddress,
                log_.topic0,
                log_.topic1,
                log_.topic2,
                log_.topic3,
                log_.data,
                log_.blockNumber
            )
        );
        if (processed[logKey]) return;
        processed[logKey] = true;

        address from = address(uint160(log_.topic1));
        address to = address(uint160(log_.topic2));
        uint256 value = abi.decode(log_.data, (uint256));

        uint256[4] memory features = _computeFeatures(from, to, value);
        uint256 s = _score(features);
        emit Scored(from, to, value, s, logKey);

        if (s < FLAG_THRESHOLD || _callback == address(0)) return;

        bytes memory payload = abi.encodeWithSignature(
            "onScored(address,address,address,uint256,uint256,bytes32)",
            address(this),
            from,
            to,
            value,
            s,
            logKey
        );
        SYSTEM.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: ORIGIN_CHAIN_ID,
                recipient: _callback,
                gasLimit: CALLBACK_GAS_LIMIT,
                payload: payload
            })
        );
    }

    // ---- features (mirror of ml/train.py feature_vector) ----

    function _computeFeatures(address from, address to, uint256 value)
        internal
        returns (uint256[4] memory f)
    {
        uint256 now_ = block.timestamp;

        if (firstSeen[from] == 0) firstSeen[from] = now_;
        if (firstSeen[to] == 0) firstSeen[to] = now_;
        uint256 ageFrom = now_ - firstSeen[from];
        uint256 ageTo = now_ - firstSeen[to];

        if (burstWindowStart[from] == 0 || now_ - burstWindowStart[from] > BURST_WINDOW) {
            burstWindowStart[from] = now_;
            burstCount[from] = 1;
        } else {
            burstCount[from] += 1;
        }

        recentValues[recentIndex] = value;
        recentIndex = (recentIndex + 1) % MEDIAN_WINDOW;
        if (recentCount < MEDIAN_WINDOW) recentCount += 1;

        uint256 f1 = 0;
        if (recentCount >= 4) {
            uint256 med = _median();
            if (med > 0) {
                if (value >= 4 * med) {
                    f1 = SCALE;
                } else {
                    f1 = (value * SCALE) / (4 * med);
                }
            }
        }
        uint256 f2 = ageFrom * SCALE / MAX_AGE;
        if (f2 > SCALE) f2 = SCALE;
        uint256 f3 = ageTo * SCALE / MAX_AGE;
        if (f3 > SCALE) f3 = SCALE;
        uint256 f4 = burstCount[from] * SCALE / MAX_BURST;
        if (f4 > SCALE) f4 = SCALE;

        f = [f1, f2, f3, f4];
    }

    function _median() internal view returns (uint256) {
        uint256 n = recentCount;
        uint256[] memory vals = new uint256[](n);
        for (uint256 i = 0; i < n; i++) vals[i] = recentValues[i];
        // Insertion sort (n <= 16 — cheap).
        for (uint256 i = 1; i < n; i++) {
            uint256 key = vals[i];
            uint256 j = i;
            while (j > 0 && vals[j - 1] > key) {
                vals[j] = vals[j - 1];
                j--;
            }
            vals[j] = key;
        }
        if (n % 2 == 1) return vals[n / 2];
        return (vals[n / 2 - 1] + vals[n / 2]) / 2;
    }

    // ---- MLP (mirror of ml/train.py forward, fixed-point SCALE) ----

    function _score(uint256[4] memory x) internal view returns (uint256) {
        int256[4] memory h;
        for (uint256 i = 0; i < 4; i++) {
            int256 acc = b1[i];
            int256 sum;
            for (uint256 j = 0; j < 4; j++) {
                sum += W1[i][j] * int256(x[j]);
            }
            acc += sum / int256(SCALE);
            h[i] = _act(acc);
        }
        int256 out = b2;
        int256 sum2;
        for (uint256 i = 0; i < 4; i++) {
            sum2 += W2[i] * h[i];
        }
        out += sum2 / int256(SCALE);
        return uint256(_act(out));
    }

    /// @notice Algebraic sigmoid: act(z) = 0.5 * (1 + z / (1 + |z|)), fixed-point.
    function _act(int256 z) internal pure returns (int256) {
        int256 t = (z * int256(SCALE)) / (int256(SCALE) + _abs(z));
        return (int256(SCALE) + t) / 2;
    }

    function _abs(int256 z) internal pure returns (int256) {
        return z >= 0 ? z : -z;
    }

    // subscribe() and unsubscribe() share the same six arguments: an unsubscribe that differs does nothing.
    function _subscribe() internal {
        SYSTEM.subscribe(
            ORIGIN_CHAIN_ID, // Base Sepolia
            originContract, // monitored token (address(0) = wildcard)
            uint256(TOPIC_TRANSFER), // Transfer(address,address,uint256)
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );
    }

    function _unsubscribe() internal {
        SYSTEM.unsubscribe(
            ORIGIN_CHAIN_ID, // Base Sepolia
            originContract, // monitored token (address(0) = wildcard)
            uint256(TOPIC_TRANSFER), // Transfer(address,address,uint256)
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );
    }
}
