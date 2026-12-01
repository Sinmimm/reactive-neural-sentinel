// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script, console } from "forge-std/Script.sol";
import { SentinelToken } from "../src/SentinelToken.sol";
import { SentinelVault } from "../src/SentinelVault.sol";

/// Step A (Base Sepolia 84532): deploy SentinelToken + SentinelVault.
/// Writes deployments/base-sepolia.json (token, vault).
/// Usage:
///   forge script script/DeployBase.s.sol --rpc-url $BASE_SEPOLIA_RPC \
///     --private-key $DEPLOYER_KEY --broadcast
contract DeployBase is Script {
    function run() external {
        vm.startBroadcast();
        SentinelToken token = new SentinelToken();
        SentinelVault vault = new SentinelVault(address(token));
        vm.stopBroadcast();

        console.log("SentinelToken:", address(token));
        console.log("SentinelVault:", address(vault));

        string memory json = vm.serializeAddress("root", "token", address(token));
        json = vm.serializeAddress("root", "vault", address(vault));
        vm.writeJson(json, "deployments/base-sepolia.json");
    }
}
