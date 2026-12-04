// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Script} from "forge-std/Script.sol";
import {Arisan} from "../src/Arisan.sol";
import {MockUSDT} from "../src/mocks/MockUSDT.sol";

contract ArisanScript is Script {
    Arisan public arisan;

    function setUp() public {}

    function run() public {
        vm.startBroadcast();

        MockUSDT usdt = new MockUSDT();
        arisan = new Arisan(address(usdt));

        vm.stopBroadcast();
    }
}
