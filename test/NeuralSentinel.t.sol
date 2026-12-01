// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ReactiveTest, FeeMode, CallbackResult } from "reactive-test-lib/ReactiveTest.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { NeuralSentinel } from "../src/NeuralSentinel.sol";
import { SentinelGuard } from "../src/SentinelGuard.sol";

/// Minimal origin token emitting ERC-20 Transfer (demo only).
contract MockToken {
    event Transfer(address indexed from, address indexed to, uint256 value);

    mapping(address => uint256) public balanceOf;

    /// Mint WITHOUT emitting (keeps the reactive cycle to one Transfer per test).
    function deal(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function transfer(address to, uint256 amount) external {
        require(balanceOf[msg.sender] >= amount, "insufficient");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        emit Transfer(msg.sender, to, amount);
    }
}

/// Hari 0 skeleton: deploy + satu siklus penuh (Transfer -> react -> callback).
/// Logika skor (Hari 1) belum ada: template RC selalu meminta callback.
contract NeuralSentinelTest is ReactiveTest {
    uint256 internal constant REACTIVE_CHAIN = 0x512512;
    uint256 internal constant BASE_SEPOLIA = 84532;

    MockToken internal token;
    NeuralSentinel internal sentinel;
    SentinelGuard internal guard;
    address payable internal proxy;

    function setUp() public {
        _reactiveSetUp(REACTIVE_CHAIN);
        proxy = payable(_registerChain(BASE_SEPOLIA));
        token = new MockToken();
        sentinel = new NeuralSentinel();
        guard = new SentinelGuard(IPayable(proxy), address(sentinel));
        sentinel.setCallback(address(guard));
        _registerContract(REACTIVE_CHAIN, address(sentinel));
        _registerContract(BASE_SEPOLIA, address(token));
        _registerContract(BASE_SEPOLIA, address(guard));
    }

    function testTransferTriggersOneCallback() public {
        _switchToChain(BASE_SEPOLIA);
        token.deal(address(this), 1000);
        token.transfer(address(0x1234), 100);

        _switchToChain(REACTIVE_CHAIN);
        CallbackResult[] memory results = _react(FeeMode.Subsidized);

        assertEq(results.length, 1, "one callback expected");
        assertTrue(results[0].success, "callback must succeed");
        assertEq(results[0].recipient, address(guard), "callback target is guard");
        assertEq(results[0].sender, address(sentinel), "callback sender is sentinel");
    }

    function testGuardRejectsNonProviderCall() public {
        vm.expectRevert();
        guard.onScored(address(sentinel), address(1), address(2), 100, 0, bytes32(0));
    }

    function testSetCallbackRejectsNonOwner() public {
        vm.prank(address(0xBEEF));
        vm.expectRevert();
        sentinel.setCallback(address(0xBEEF));
    }
}
