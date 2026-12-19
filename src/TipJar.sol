// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract TipJar {
    address public immutable owner;
    event Tipped(address indexed from, uint256 amount);

    constructor() { owner = msg.sender; }

    receive() external payable {
        require(msg.value > 0, "no tip");
        emit Tipped(msg.sender, msg.value);
    }

    function withdraw() external {
        require(msg.sender == owner, "not owner");
        (bool ok, ) = owner.call{value: address(this).balance}("");
        require(ok, "withdraw failed");
    }
}