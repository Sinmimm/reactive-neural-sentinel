// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ReactiveTest, FeeMode, CallbackResult } from "reactive-test-lib/ReactiveTest.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { NeuralSentinel } from "../src/NeuralSentinel.sol";
import { SentinelGuard } from "../src/SentinelGuard.sol";
import { SentinelToken } from "../src/SentinelToken.sol";
import { SentinelVault } from "../src/SentinelVault.sol";
import { TrainedWeights } from "./TrainedWeights.sol";
import { AgreementVectors, AgreementVector } from "./AgreementVectors.sol";

/// Hari 1: full test suite for Neural Sentinel.
/// Phases (each test runs them in order; setUp gives a fresh state):
///   Phase 0 — first transfer ever (new addresses) → FLAG callback, vault untouched.
///   Phase 1 — 16 normal transfers from 2-day-old addresses → no callback.
///   Phase 2 — big transfer from a new address (after a vault deposit) → QUARANTINE.
contract NeuralSentinelTest is ReactiveTest {
    uint256 internal constant REACTIVE_CHAIN = 0x512512;
    uint256 internal constant BASE_SEPOLIA = 84532;
    uint256 internal constant T0 = 1_700_000_000;

    SentinelToken internal token;
    SentinelVault internal vault;
    NeuralSentinel internal sentinel;
    SentinelGuard internal guard;
    address payable internal proxy;

    address internal oldA;
    address internal oldB;
    address internal newC;
    address internal newD;

    function setUp() public {
        oldA = makeAddr("oldA");
        oldB = makeAddr("oldB");
        newC = makeAddr("newC");
        newD = makeAddr("newD");

        token = new SentinelToken();
        // Mint BEFORE _reactiveSetUp so these Transfer events are not recorded.
        token.mint(address(this), 1_000_000 ether);
        token.mint(oldA, 10_000 ether);
        token.mint(oldB, 10_000 ether);
        token.mint(newC, 10_000 ether);

        _reactiveSetUp(REACTIVE_CHAIN);
        proxy = payable(_registerChain(BASE_SEPOLIA));

        vault = new SentinelVault(address(token));
        sentinel = new NeuralSentinel(
            address(token), TrainedWeights.W1(), TrainedWeights.B1(), TrainedWeights.W2(), TrainedWeights.B2()
        );
        guard = new SentinelGuard(IPayable(proxy), address(sentinel), address(vault));
        vault.setGuard(address(guard));
        sentinel.setCallback(address(guard));

        _registerContract(REACTIVE_CHAIN, address(sentinel));
        _registerContract(BASE_SEPOLIA, address(token));
        _registerContract(BASE_SEPOLIA, address(vault));
        _registerContract(BASE_SEPOLIA, address(guard));
    }

    // ---- phase helpers ----

    /// Phase 0: one first-ever transfer (100 SENT, oldA -> oldB).
    function _phase0() internal returns (CallbackResult[] memory) {
        vm.warp(T0);
        _switchToChain(BASE_SEPOLIA);
        vm.prank(oldA);
        token.transfer(oldB, 100 ether);
        _switchToChain(REACTIVE_CHAIN);
        return _react(FeeMode.Subsidized);
    }

    /// Phase 1: 16 normal transfers (100 SENT each, oldA -> oldB) 2 days later.
    /// NOTE: each transfer differs by 1 wei — the local test harness gives
    /// every log txHash = 0 / logIndex = 0, so byte-identical transfers would
    /// share a logKey and be (correctly) deduped. Real logs are unique.
    function _phase1() internal returns (CallbackResult[] memory) {
        vm.warp(T0 + 2 days);
        _switchToChain(BASE_SEPOLIA);
        for (uint256 i = 0; i < 16; i++) {
            vm.prank(oldA);
            token.transfer(oldB, 100 ether + (i + 1));
        }
        _switchToChain(REACTIVE_CHAIN);
        return _react(FeeMode.Subsidized);
    }

    /// Phase 2: newC deposits 5000 SENT, then transfers 5000 SENT to newD.
    /// Both transfers score >= 0.8 (huge value vs median 100, new addresses).
    function _phase2() internal returns (CallbackResult[] memory) {
        vm.warp(T0 + 2 days + 1 hours);
        _switchToChain(BASE_SEPOLIA);
        vm.startPrank(newC);
        token.approve(address(vault), 5000 ether);
        vault.deposit(5000 ether);
        token.transfer(newD, 5000 ether);
        vm.stopPrank();
        _switchToChain(REACTIVE_CHAIN);
        return _react(FeeMode.Subsidized);
    }

    function _runToPhase2() internal returns (CallbackResult[] memory) {
        _phase0();
        _phase1();
        return _phase2();
    }

    // ---- agreement: Solidity vs Python (20 vectors) ----

    function testAgreementSolidityVsPython() public {
        AgreementVector[20] memory vecs = AgreementVectors.all();
        uint256 maxDiff;
        for (uint256 i = 0; i < 20; i++) {
            uint256 s = sentinel.score(vecs[i].x);
            uint256 diff = s > vecs[i].scorePy ? s - vecs[i].scorePy : vecs[i].scorePy - s;
            if (diff > maxDiff) maxDiff = diff;
            assertLe(diff, 2000, "Solidity/Python score mismatch");
        }
        assertGt(maxDiff, 0, "agreement trivially zero - vectors not exercised");
        emit log_named_uint("max |solidity - python| (SCALE=1e6)", maxDiff);
    }

    function testScoreBands() public view {
        // Normal: old addresses, median-sized, no burst -> < 0.5 (no callback).
        assertLt(sentinel.score([uint256(250_000), uint256(1_000_000), uint256(1_000_000), uint256(100_000)]), 500_000);
        // Anomalous: huge value, new addresses -> >= 0.8 (quarantine).
        assertGe(sentinel.score([uint256(1_000_000), uint256(0), uint256(0), uint256(100_000)]), 800_000);
        // First-ever: no history, new addresses -> flag band [0.5, 0.8).
        uint256 first = sentinel.score([uint256(0), uint256(0), uint256(0), uint256(100_000)]);
        assertGe(first, 500_000);
        assertLt(first, 800_000);
    }

    // ---- full cycle ----

    function testFirstTransferFlagsOnly() public {
        CallbackResult[] memory results = _phase0();
        assertEq(results.length, 1, "first transfer should request one callback");
        assertTrue(results[0].success, "flag callback must succeed");
        assertEq(results[0].recipient, address(guard));
        assertFalse(vault.paused(), "flag must NOT pause the vault");
        assertEq(vault.quarantinedAmount(oldA), 0);
        // Feature state was recorded on-chain.
        assertEq(sentinel.firstSeen(oldA), T0);
        assertEq(sentinel.burstCount(oldA), 1);
        assertEq(sentinel.recentCount(), 1);
    }

    function testNormalTransfersNoCallback() public {
        _phase0();
        CallbackResult[] memory results = _phase1();
        assertEq(results.length, 0, "normal transfers must not request callbacks");
        assertEq(sentinel.recentCount(), 16);
        assertFalse(vault.paused());
    }

    function testAnomalousTransferQuarantines() public {
        CallbackResult[] memory results = _runToPhase2();
        // Two origin events score >= 0.8: the deposit (newC -> vault) and the
        // transfer (newC -> newD). Both callbacks succeed (vault quarantine is
        // idempotent on the second one).
        assertEq(results.length, 2, "deposit + transfer should both quarantine");
        assertTrue(results[0].success);
        assertTrue(results[1].success);
        assertTrue(vault.paused(), "vault must be paused");
        assertEq(vault.quarantinedAmount(newC), 5000 ether);
        assertEq(vault.quarantinedUntil(newC), T0 + 2 days + 1 hours + 1 hours);
    }

    function testWithdrawBlockedWhilePaused() public {
        _runToPhase2();
        vm.prank(newC);
        vm.expectRevert("vault paused");
        vault.withdraw(1 ether);
    }

    function testReleaseAfterTimelock() public {
        _runToPhase2();
        vm.warp(T0 + 2 days + 1 hours + 1 hours + 1);
        guard.release(newC);
        assertFalse(vault.paused(), "vault must unpause after last release");
        assertEq(vault.quarantinedAmount(newC), 0);
        vm.prank(newC);
        vault.withdraw(5000 ether);
        assertEq(token.balanceOf(newC), 5000 ether);
    }

    function testReleaseBeforeTimelockReverts() public {
        _runToPhase2();
        vm.expectRevert("timelock active");
        guard.release(newC);
    }

    function testDuplicateReactIsNoop() public {
        _runToPhase2();
        CallbackResult[] memory again = _react(FeeMode.Subsidized);
        assertEq(again.length, 0, "replaying the same logs must not re-callback");
    }

    // ---- guard access control & idempotency ----

    function testGuardDuplicateLogKeyIsNoop() public {
        // Fund + deposit so a quarantine has something to hold.
        vm.startPrank(newC);
        token.approve(address(vault), 100 ether);
        vault.deposit(100 ether);
        vm.stopPrank();

        address sp = address(guard._SERVICE_PROVIDER());
        bytes32 key = keccak256("dup");
        vm.prank(sp);
        guard.onScored(address(sentinel), newC, newD, 100 ether, 900_000, key);
        assertTrue(vault.paused());
        // Same logKey again: no-op, no revert, no state change.
        vm.prank(sp);
        guard.onScored(address(sentinel), newC, newD, 100 ether, 900_000, key);
        assertEq(vault.quarantinedAmount(newC), 100 ether);
        assertTrue(vault.paused());
    }

    function testGuardRejectsNonProviderCall() public {
        vm.expectRevert();
        guard.onScored(address(sentinel), address(1), address(2), 100, 0, bytes32(0));
    }

    function testGuardRejectsWrongCallbackSender() public {
        address sp = address(guard._SERVICE_PROVIDER());
        vm.prank(sp);
        vm.expectRevert();
        guard.onScored(address(0xBEEF), newC, newD, 100 ether, 900_000, keccak256("x"));
    }

    function testGuardReleaseOnlyOwner() public {
        vm.prank(address(0xBEEF));
        vm.expectRevert("not owner");
        guard.release(newC);
    }

    // ---- sentinel admin ----

    function testSetCallbackRejectsNonOwner() public {
        vm.prank(address(0xBEEF));
        vm.expectRevert();
        sentinel.setCallback(address(0xBEEF));
    }

    function testSetWeightsOnlyOwnerAndChangesScore() public {
        vm.prank(address(0xBEEF));
        vm.expectRevert();
        sentinel.setWeights(TrainedWeights.W1(), TrainedWeights.B1(), TrainedWeights.W2(), TrainedWeights.B2());

        uint256 before = sentinel.score([uint256(1_000_000), uint256(0), uint256(0), uint256(100_000)]);
        assertGe(before, 800_000);
        // Zero weights -> score = act(0) = 0.5 exactly.
        int256[4][4] memory w1;
        int256[4] memory b1;
        int256[4] memory w2;
        sentinel.setWeights(w1, b1, w2, 0);
        assertEq(sentinel.weightsVersion(), 1);
        assertEq(sentinel.score([uint256(1_000_000), uint256(0), uint256(0), uint256(100_000)]), 500_000);
    }

    function testSetOriginOnlyOwner() public {
        vm.prank(address(0xBEEF));
        vm.expectRevert();
        sentinel.setOrigin(address(0xBEEF));
    }

    // ---- token & vault basics ----

    function testTokenBasics() public {
        assertEq(token.name(), "Sentinel Token");
        assertEq(token.symbol(), "SENT");
        assertEq(token.decimals(), 18);
        assertEq(token.totalSupply(), 1_030_000 ether);
        token.transfer(oldB, 10 ether);
        assertEq(token.balanceOf(oldB), 10_010 ether);
    }

    function testVaultDepositWithdraw() public {
        vm.startPrank(oldA);
        token.approve(address(vault), 500 ether);
        vault.deposit(500 ether);
        assertEq(vault.deposits(oldA), 500 ether);
        vault.withdraw(200 ether);
        assertEq(vault.deposits(oldA), 300 ether);
        assertEq(token.balanceOf(oldA), 10_000 ether - 300 ether);
        vm.stopPrank();
    }

    function testVaultQuarantineOnlyGuard() public {
        vm.expectRevert("not guard");
        vault.quarantine(oldA);
    }

    function testVaultReleaseOnlyGuard() public {
        vm.expectRevert("not guard");
        vault.releaseQuarantine(oldA);
    }
}
