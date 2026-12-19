// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {TipJar} from "../src/TipJar.sol";

// Deploys a TipJar and then refuses ETH, so withdraw's low-level call fails.
contract RejectingOwner {
    TipJar public jar;

    constructor() { jar = new TipJar(); }

    function withdraw() external { jar.withdraw(); }
    // no receive()/fallback: any ETH sent here reverts
}

contract TipJarTest is Test {
    event Tipped(address indexed from, uint256 amount);

    TipJar jar;
    address owner = makeAddr("owner");
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    function setUp() public {
        vm.prank(owner);
        jar = new TipJar();
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
    }

    function _tip(address from, uint256 amount) internal {
        vm.prank(from);
        (bool ok, ) = address(jar).call{value: amount}("");
        assertTrue(ok);
    }

    // The deployer becomes the owner.
    function test_OwnerIsDeployer() public view {
        assertEq(jar.owner(), owner);
    }

    // A tip raises the jar's balance and emits Tipped(from, amount).
    function test_TipIncreasesBalanceAndEmits() public {
        vm.expectEmit(true, false, false, true, address(jar));
        emit Tipped(alice, 1 ether);
        _tip(alice, 1 ether);

        assertEq(address(jar).balance, 1 ether);
        assertEq(alice.balance, 99 ether);
    }

    // A zero-value tip is rejected.
    function test_ZeroTipReverts() public {
        vm.prank(alice);
        vm.expectRevert(bytes("no tip"));
        (bool ok, ) = address(jar).call{value: 0}("");
        ok; // silence unused warning; expectRevert already asserts the revert
    }

    // The owner can pull the whole balance out, leaving the jar empty.
    function test_OwnerWithdrawsAll() public {
        _tip(alice, 1 ether);
        _tip(bob, 2 ether);
        uint256 before = owner.balance;

        vm.prank(owner);
        jar.withdraw();

        assertEq(owner.balance, before + 3 ether);
        assertEq(address(jar).balance, 0);
    }

    // Anyone other than the owner cannot withdraw, and funds stay put.
    function test_NonOwnerWithdrawReverts() public {
        _tip(alice, 1 ether);

        vm.prank(alice);
        vm.expectRevert(bytes("not owner"));
        jar.withdraw();

        assertEq(address(jar).balance, 1 ether);
    }

    // Withdrawing from an empty jar succeeds and moves nothing.
    function test_WithdrawEmptyIsNoop() public {
        uint256 before = owner.balance;

        vm.prank(owner);
        jar.withdraw();

        assertEq(owner.balance, before);
        assertEq(address(jar).balance, 0);
    }

    // A second withdraw right after the first gets nothing extra.
    function test_DoubleWithdrawPaysOnce() public {
        _tip(alice, 1 ether);
        uint256 before = owner.balance;

        vm.startPrank(owner);
        jar.withdraw();
        jar.withdraw();
        vm.stopPrank();

        assertEq(owner.balance, before + 1 ether);
    }

    // Tips from several people add up in the jar.
    function test_MultipleTippersSum() public {
        _tip(alice, 1 ether);
        _tip(bob, 2 ether);
        _tip(alice, 0.5 ether);

        assertEq(address(jar).balance, 3.5 ether);
        assertEq(alice.balance, 98.5 ether);
        assertEq(bob.balance, 98 ether);
    }

    // Any tip from 1 wei to 100 ether is accepted and fully recorded.
    function testFuzz_TipAccepted(uint256 amount) public {
        amount = bound(amount, 1, 100 ether);

        vm.expectEmit(true, false, false, true, address(jar));
        emit Tipped(alice, amount);
        _tip(alice, amount);

        assertEq(address(jar).balance, amount);
    }

    // Whatever was tipped, the owner withdraws exactly that and the jar ends at 0.
    function testFuzz_WithdrawReturnsEverything(uint256 a, uint256 b) public {
        a = bound(a, 1, 50 ether);
        b = bound(b, 1, 50 ether);
        _tip(alice, a);
        _tip(bob, b);
        uint256 before = owner.balance;

        vm.prank(owner);
        jar.withdraw();

        assertEq(owner.balance, before + a + b);
        assertEq(address(jar).balance, 0);
    }

    // If the owner can't receive ETH, withdraw reverts instead of losing funds.
    function test_WithdrawRevertsIfOwnerRejectsEth() public {
        RejectingOwner ro = new RejectingOwner();
        TipJar badJar = ro.jar();
        vm.deal(alice, 1 ether);
        vm.prank(alice);
        (bool ok, ) = address(badJar).call{value: 1 ether}("");
        assertTrue(ok);

        vm.expectRevert(bytes("withdraw failed"));
        ro.withdraw();

        assertEq(address(badJar).balance, 1 ether);
    }
}
