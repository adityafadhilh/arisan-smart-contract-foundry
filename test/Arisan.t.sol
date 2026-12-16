// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {Arisan} from "../src/Arisan.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

import {MockUSDT} from "../src/mocks/MockUSDT.sol";

contract ArisanTest is Test {
    Arisan arisan;
    MockUSDT usdt;

    bytes16 constant ID = bytes16("group-1");
    uint256 constant AMOUNT = 10e6; // 10 USDT
    uint256 constant PERIOD = 60;

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address carol = makeAddr("carol");

    // Runs before every test, so each one starts from a fresh contract
    function setUp() public {
        usdt = new MockUSDT();
        arisan = new Arisan(address(usdt));
        usdt.mint(alice, 100e6);
        usdt.mint(bob, 100e6);
        usdt.mint(carol, 100e6);
    }

    // ---------- helpers ----------

    function _members() internal view returns (address[] memory list) {
        list = new address[](2);
        list[0] = alice;
        list[1] = bob;
    }

    function _create() internal {
        arisan.createGroup(ID, AMOUNT, _members(), PERIOD);
    }

    function _depositAs(address who) internal {
        vm.startPrank(who);
        usdt.approve(address(arisan), AMOUNT);
        arisan.deposit(ID);
        vm.stopPrank();
    }

    function _playRound() internal {
        _depositAs(alice);
        _depositAs(bob);
        vm.warp(arisan.getGroupInfo(ID).currentGroupTime + PERIOD);
        arisan.withdraw(ID);
    }

    // ---------- createGroup ----------

    function test_CreateGroup() public {
        _create();
        Arisan.Group memory g = arisan.getGroupInfo(ID);

        assertEq(g.depositPerMonth, AMOUNT);
        assertEq(g.leader, address(this));
        assertEq(g.members.length, 2);
        assertEq(g.balance, 0);
        assertEq(g.indexReceiver, 0);
    }

    function test_RevertWhen_GroupAlreadyExists() public {
        _create();
        address[] memory list = _members();

        vm.expectRevert("Group already exist");
        arisan.createGroup(ID, AMOUNT, list, PERIOD);
    }

    function test_RevertWhen_GroupIdIsZero() public {
        address[] memory list = _members();

        vm.expectRevert("GroupId must not be zero");
        arisan.createGroup(bytes16(0), AMOUNT, list, PERIOD);
    }

    function test_RevertWhen_MembersEmpty() public {
        address[] memory list = new address[](0);

        vm.expectRevert("Members must not be empty");
        arisan.createGroup(ID, AMOUNT, list, PERIOD);
    }

    function test_RevertWhen_PeriodIsZero() public {
        address[] memory list = _members();

        vm.expectRevert("Period must not be zero");
        arisan.createGroup(ID, AMOUNT, list, 0);
    }

    function test_RevertWhen_DuplicateMember() public {
        address[] memory list = _members();
        list[1] = alice;

        vm.expectRevert("Duplicate member");
        arisan.createGroup(ID, AMOUNT, list, PERIOD);
    }

    // ---------- joinGroup ----------

    function test_JoinGroup() public {
        _create();

        arisan.joinGroup(ID, carol);

        Arisan.Group memory g = arisan.getGroupInfo(ID);
        assertEq(g.members.length, 3);
        assertEq(g.members[2], carol);
    }

    function test_RevertWhen_JoinTwice() public {
        _create();

        vm.expectRevert("Already a member");
        arisan.joinGroup(ID, alice);
    }

    function test_RevertWhen_JoinUnknownGroup() public {
        vm.expectRevert("Group not exist");
        arisan.joinGroup(ID, carol);
    }

    function test_RevertWhen_ReadUnknownGroup() public {
        vm.expectRevert("Group not exist");
        arisan.getGroupInfo(ID);
    }

    function test_RevertWhen_NotLeader() public {
        _create();

        vm.prank(alice);
        vm.expectRevert("Only leader can add member");
        arisan.joinGroup(ID, carol);
    }

    // ---------- deposit ----------

    function test_Deposit() public {
        _create();
        _depositAs(alice);

        assertEq(arisan.getGroupInfo(ID).balance, AMOUNT);
        assertEq(usdt.balanceOf(address(arisan)), AMOUNT);
        assertEq(usdt.balanceOf(alice), 100e6 - AMOUNT);
    }

    function test_RevertWhen_NotMember() public {
        _create();

        vm.prank(carol);
        vm.expectRevert("You are not part of this group");
        arisan.deposit(ID);
    }

    function test_RevertWhen_NotApproved() public {
        _create();

        vm.prank(alice);
        vm.expectRevert();
        arisan.deposit(ID);
    }

    function test_RevertWhen_NotEnoughUsdt() public {
        _create();

        vm.startPrank(alice);
        usdt.transfer(carol, 100e6); // alice now has nothing
        usdt.approve(address(arisan), AMOUNT);
        vm.expectRevert();
        arisan.deposit(ID);
        vm.stopPrank();

        assertEq(arisan.getGroupInfo(ID).balance, 0);
    }

    // ---------- withdraw ----------

    function test_RevertWhen_WithdrawTooEarly() public {
        _create();
        _depositAs(alice);
        _depositAs(bob);

        vm.expectRevert(bytes("")); // your require has an empty message
        arisan.withdraw(ID);
    }

    function test_WithdrawPaysReceiverAndRotates() public {
        _create();
        _depositAs(alice);
        _depositAs(bob);
        uint256 before = usdt.balanceOf(alice);

        vm.warp(block.timestamp + PERIOD);
        arisan.withdraw(ID);

        Arisan.Group memory g = arisan.getGroupInfo(ID);
        assertEq(usdt.balanceOf(alice), before + 2 * AMOUNT);
        assertEq(usdt.balanceOf(address(arisan)), 0);
        assertEq(g.balance, 0);
        assertEq(g.indexReceiver, 1);
    }

    function test_ReceiverWrapsAfterLastMember() public {
        _create();

        _playRound();
        _playRound();

        assertEq(arisan.getGroupInfo(ID).indexReceiver, 0);
        assertEq(usdt.balanceOf(alice), 100e6);
        assertEq(usdt.balanceOf(bob), 100e6);
    }

    function test_RevertWhen_WithdrawNotEnoughBalance() public {
        _create();
        _depositAs(alice);

        vm.warp(block.timestamp + PERIOD);
        vm.expectRevert("Insufficient balance to withdraw");
        arisan.withdraw(ID);
    }

    // ---------- your turn ----------
    // Write these two BEFORE adding the features. Both should fail at first.
    //
    // 1. test_RevertWhen_DepositTwiceInOneRound
    // 2. test_RevertWhen_PotIsNotFull
}
