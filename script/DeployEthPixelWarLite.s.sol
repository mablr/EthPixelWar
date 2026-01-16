// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {Script} from "forge-std-1.9.6/src/Script.sol";
import {console} from "forge-std-1.9.6/src/console.sol";
import {EthPixelWar} from "../src/EthPixelWar.sol";

contract DeployEthPixelWarLite is Script {
    uint16 public dimX = 10;
    uint16 public dimY = 10;
    bool public liteMode = true;
    uint256 public bidCooldown = 1 minutes;

    function run() external returns (EthPixelWar) {
        vm.startBroadcast();
        EthPixelWar ethPixelWar = new EthPixelWar(dimX, dimY, liteMode, bidCooldown, msg.sender);
        vm.stopBroadcast();
        console.log("Deployed EthPixelWar (lite) contract at:", address(ethPixelWar));
        return ethPixelWar;
    }
}
