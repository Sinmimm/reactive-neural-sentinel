// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script, console } from "forge-std/Script.sol";
import { NeuralSentinel } from "../src/NeuralSentinel.sol";

/// Step D (Lasna 5318007): point the reactive contract at its callback.
/// Reads $RC_ADDRESS and $GUARD_ADDRESS. Only the RC owner (deployer) can call.
/// Usage:
///   RC_ADDRESS=0x... GUARD_ADDRESS=0x... forge script script/SetCallback.s.sol \
///     --rpc-url $LASNA_RPC --private-key $DEPLOYER_KEY --broadcast
contract SetCallback is Script {
    function run() external {
        address rc = vm.envAddress("RC_ADDRESS");
        address guard = vm.envAddress("GUARD_ADDRESS");
        require(rc != address(0), "RC_ADDRESS not set");
        require(guard != address(0), "GUARD_ADDRESS not set");

        vm.startBroadcast();
        NeuralSentinel(payable(rc)).setCallback(guard);
        vm.stopBroadcast();

        console.log("setCallback done:", rc, "->", guard);
    }
}
