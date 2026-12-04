// SPDX-License-Identifier: MIT

pragma solidity ^0.8.16;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

contract Arisan {
    using SafeERC20 for IERC20;

    address private immutable owner;

    IERC20 public immutable usdt;

    struct Group {
        bytes16 groupId;
        uint256 depositPerMonth;
        address leader;
        address[] members;
        uint256 indexReceiver;
        uint256 balance;
        uint256 currentGroupTime;
        uint256 period;
    }

    mapping(bytes16 => Group) public groupList;
    mapping(bytes16 => mapping(address => bool)) inGroup;

    constructor(address _usdt) {
        owner = msg.sender;
        usdt = IERC20(_usdt);
    }

    modifier groupNotExist(bytes16 _groupId) {
        require(groupList[_groupId].groupId == 0, "Group already exist");
        _;
    }

    modifier groupExist(bytes16 _groupId) {
        require(groupList[_groupId].groupId != 0, "Group not exist");
        _;
    }

    function createGroup(
        bytes16 _groupId,
        uint256 _depositPerMonth,
        address[] memory _members,
        uint256 _period
    ) public groupNotExist(_groupId) {
        // require(groupList[_groupId].groupId == 0, "Group already exist");
        require(_groupId != 0, "GroupId must not be zero");
        require(_members.length > 0, "Members must not be empty");
        require(_period > 0, "Period must not be zero");
        groupList[_groupId] = Group(
            _groupId,
            _depositPerMonth,
            msg.sender,
            _members,
            0,
            0,
            block.timestamp,
            _period
        );
        for (uint256 i = 0; i < _members.length; i++) {
            require(!inGroup[_groupId][_members[i]], "Duplicate member");
            inGroup[_groupId][_members[i]] = true;
        }
    }

    function joinGroup(bytes16 _groupId) public groupExist(_groupId) {
        // require(groupList[_groupId].groupId != 0, "Group not exist");
        require(!inGroup[_groupId][msg.sender], "You already joined the group");
        Group storage currentGroup = groupList[_groupId];
        currentGroup.members.push(msg.sender);
        inGroup[_groupId][msg.sender] = true;
    }

    function getGroupInfo(
        bytes16 _groupId
    ) public view groupExist(_groupId) returns (Group memory) {
        // require(groupList[_groupId].groupId != 0, "Group not exist");
        return groupList[_groupId];
    }

    function deposit(bytes16 _groupId) public groupExist(_groupId) {
        // require(groupList[_groupId].groupId != 0, "Group not exist");
        require(
            inGroup[_groupId][msg.sender],
            "You are not part of this group"
        );
        // require(msg.value == groupList[_groupId].depositPerMonth, "Deposit value must equal depositPerMonth");

        Group storage currentGroup = groupList[_groupId];
        uint256 amount = groupList[_groupId].depositPerMonth;

        currentGroup.balance += amount;
        usdt.safeTransferFrom(msg.sender, address(this), amount);
    }

    function withdraw(bytes16 _groupId) public groupExist(_groupId) {
        // require(groupList[_groupId].groupId != 0, "Group not exist");
        Group storage currentGroup = groupList[_groupId];
        require(
            block.timestamp >=
                currentGroup.currentGroupTime + currentGroup.period,
            ""
        );
        address currentReceiver = currentGroup.members[
            currentGroup.indexReceiver
        ];
        uint256 amount = currentGroup.balance;
        currentGroup.currentGroupTime = block.timestamp;
        currentGroup.balance = 0;
        currentGroup.indexReceiver = (currentGroup.indexReceiver + 1) % currentGroup.members.length;
        
        usdt.safeTransfer(currentReceiver, amount);
    }
}
