// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script, console } from "forge-std/Script.sol";
import { NeuralSentinel } from "../src/NeuralSentinel.sol";
import { TrainedWeights } from "../test/TrainedWeights.sol";

/// Step B (Lasna 5318007): deploy NeuralSentinel with the trained weights.
/// Reads the token address from $TOKEN_ADDRESS.
/// Writes deployments/lasna.json (sentinel).
///
/// WEIGHTS: use the generated TrainedWeights literals (same source the
/// forge tests use). DO NOT load weights via vm.parseJson + abi.decode:
/// parseJson returns the DYNAMIC-array ABI encoding, so decoding it as
/// int256[4][4] yields the encoding header words (32, 4, 128, 288, ...)
/// instead of the real weights — the first RC deploy (0xF673... on Lasna)
/// shipped with those garbage weights and was abandoned + paused.
/// Usage:
///   TOKEN_ADDRESS=0x... forge script script/DeployLasna.s.sol \
///     --rpc-url $LASNA_RPC --private-key $DEPLOYER_KEY --broadcast
contract DeployLasna is Script {
    function run() external {
        address token = vm.envAddress("TOKEN_ADDRESS");
        require(token != address(0), "TOKEN_ADDRESS not set");

        vm.startBroadcast();
        NeuralSentinel sentinel = new NeuralSentinel(
            token,
            TrainedWeights.W1(),
            TrainedWeights.B1(),
            TrainedWeights.W2(),
            TrainedWeights.B2()
        );
        vm.stopBroadcast();

        console.log("NeuralSentinel:", address(sentinel));

        string memory json = vm.serializeAddress("root", "sentinel", address(sentinel));
        vm.writeJson(json, "deployments/lasna.json");
    }
}
