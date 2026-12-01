// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script, console } from "forge-std/Script.sol";
import { NeuralSentinel } from "../src/NeuralSentinel.sol";

/// Step B (Lasna 5318007): deploy NeuralSentinel with the trained weights.
/// Reads the token address from $TOKEN_ADDRESS and weights from ml/weights.json.
/// Writes deployments/lasna.json (sentinel).
/// Usage:
///   TOKEN_ADDRESS=0x... forge script script/DeployLasna.s.sol \
///     --rpc-url $LASNA_RPC --private-key $DEPLOYER_KEY --broadcast
contract DeployLasna is Script {
    function run() external {
        address token = vm.envAddress("TOKEN_ADDRESS");
        require(token != address(0), "TOKEN_ADDRESS not set");

        string memory weightsJson = vm.readFile("ml/weights.json");
        int256[4][4] memory w1 = abi.decode(vm.parseJson(weightsJson, ".W1"), (int256[4][4]));
        int256[4] memory b1 = abi.decode(vm.parseJson(weightsJson, ".b1"), (int256[4]));
        int256[4] memory w2 = abi.decode(vm.parseJson(weightsJson, ".W2"), (int256[4]));
        int256 b2 = abi.decode(vm.parseJson(weightsJson, ".b2"), (int256));

        vm.startBroadcast();
        NeuralSentinel sentinel = new NeuralSentinel(token, w1, b1, w2, b2);
        vm.stopBroadcast();

        console.log("NeuralSentinel:", address(sentinel));

        string memory json = vm.serializeAddress("root", "sentinel", address(sentinel));
        vm.writeJson(json, "deployments/lasna.json");
    }
}
