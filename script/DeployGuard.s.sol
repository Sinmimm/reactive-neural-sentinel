// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script, console } from "forge-std/Script.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { SentinelGuard } from "../src/SentinelGuard.sol";
import { SentinelVault } from "../src/SentinelVault.sol";

/// Step C (Base Sepolia 84532): deploy SentinelGuard + wire vault.setGuard.
/// Reads $RC_ADDRESS (NeuralSentinel on Lasna) and $VAULT_ADDRESS.
/// Writes deployments/guard.json (guard).
/// Usage:
///   RC_ADDRESS=0x... VAULT_ADDRESS=0x... forge script script/DeployGuard.s.sol \
///     --rpc-url $BASE_SEPOLIA_RPC --private-key $DEPLOYER_KEY --broadcast
contract DeployGuard is Script {
    // Base Sepolia callback proxy (MCP get_network_info, lasna, 1 Des 2026).
    address internal constant CALLBACK_PROXY = 0x476F44b11F5C942c58f4c8E3d0300E5710743585;

    function run() external {
        address rc = vm.envAddress("RC_ADDRESS");
        address vaultAddr = vm.envAddress("VAULT_ADDRESS");
        require(rc != address(0), "RC_ADDRESS not set");
        require(vaultAddr != address(0), "VAULT_ADDRESS not set");

        vm.startBroadcast();
        SentinelGuard guard = new SentinelGuard(IPayable(payable(CALLBACK_PROXY)), rc, vaultAddr);
        SentinelVault(vaultAddr).setGuard(address(guard));
        vm.stopBroadcast();

        console.log("SentinelGuard:", address(guard));

        string memory json = vm.serializeAddress("root", "guard", address(guard));
        vm.writeJson(json, "deployments/guard.json");
    }
}
