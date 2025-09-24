// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity ^0.8.26;

import  "forge-std/Test.sol";
import {StakingRewards, IERC20} from "src/Staking.sol";
import {MockERC20} from "test/MockErc20.sol";

contract StakingTest is Test {
    StakingRewards staking;
    MockERC20 stakingToken;
    MockERC20 rewardToken;

    address owner = makeAddr("owner");
    address bob = makeAddr("bob");
    address dso = makeAddr("dso");

    function setUp() public {
        vm.startPrank(owner);
        stakingToken = new MockERC20();
        rewardToken = new MockERC20();
        staking = new StakingRewards(address(stakingToken), address(rewardToken));
        vm.stopPrank();
    }

    function test_alwaysPass() public view {
        assertEq(staking.owner(), owner, "Wrong owner set");
        assertEq(address(staking.stakingToken()), address(stakingToken), "Wrong staking token address");
        assertEq(address(staking.rewardsToken()), address(rewardToken), "Wrong reward token address");

        assertTrue(true);
    }

    function test_cannot_stake_amount0() public {
        deal(address(stakingToken), bob, 10e18);
        // start prank to assume user is making subsequent calls
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);

        // we are expecting a revert if we deposit/stake zero
        vm.expectRevert("amount = 0");
        staking.stake(0);
        vm.stopPrank();
    }

    function test_can_stake_successfully() public {
        deal(address(stakingToken), bob, 10e18);
        // start prank to assume user is making subsequent calls
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);
        uint256 _totalSupplyBeforeStaking = staking.totalSupply();
        staking.stake(5e18);
        assertEq(staking.balanceOf(bob), 5e18, "Amounts do not match");
        assertEq(staking.totalSupply(), _totalSupplyBeforeStaking + 5e18, "totalsupply didnt update correctly");
        vm.stopPrank(); // FIX: Stop the prank
    }

    function test_cannot_withdraw_amount0() public {
        vm.prank(bob);
        vm.expectRevert("amount = 0");
        staking.withdraw(0);
    }

    function test_can_withdraw_deposited_amount() public {
        test_can_stake_successfully();

        vm.startPrank(bob); // FIX: Use startPrank instead of continuing previous prank
        uint256 userStakebefore = staking.balanceOf(bob);
        uint256 totalSupplyBefore = staking.totalSupply();
        staking.withdraw(2e18);
        assertEq(staking.balanceOf(bob), userStakebefore - 2e18, "Balance didnt update correctly");
        assertLt(staking.totalSupply(), totalSupplyBefore, "total supply didnt update correctly");
        vm.stopPrank();
    }

    function test_notify_Rewards() public {
        // check that it reverts if non owner tried to set duration
        vm.expectRevert("not authorized");
        staking.setRewardsDuration(1 weeks);

        // simulate owner calls setReward successfully
        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        assertEq(staking.duration(), 1 weeks, "duration not updated correctly");
        // log block.timestamp
        console.log("current time", block.timestamp);
        // move time foward 
        vm.warp(block.timestamp + 200);
        // notify rewards 
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner); 
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        
        // trigger revert
        vm.expectRevert("reward rate = 0");
        staking.notifyRewardAmount(1);
    
        // trigger second revert
        vm.expectRevert("reward amount > balance");
        staking.notifyRewardAmount(200 ether);

        // trigger first type of flow success
        staking.notifyRewardAmount(100 ether);
        assertEq(staking.rewardRate(), uint256(100 ether)/uint256(1 weeks));
        assertEq(staking.finishAt(), uint256(block.timestamp) + uint256(1 weeks));
        assertEq(staking.updatedAt(), block.timestamp);
    
        // trigger setRewards distribution revert
        vm.expectRevert("reward duration not finished");
        staking.setRewardsDuration(1 weeks);
    
    }

    // NEW TESTS FOR 100% COVERAGE

    function test_getReward() public {
        // First stake some tokens
        deal(address(stakingToken), bob, 10e18);
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);
        staking.stake(5e18);
        vm.stopPrank();
        
        // Set rewards duration and notify rewards
        vm.startPrank(owner);
        staking.setRewardsDuration(1 weeks);
        
        deal(address(rewardToken), owner, 100 ether);
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        staking.notifyRewardAmount(100 ether);
        vm.stopPrank();
        
        // Fast forward time to earn rewards
        vm.warp(block.timestamp + 3 days);
        
        // Check rewards earned before claiming
        uint256 rewardsEarned = staking.earned(bob);
        console.log("Rewards earned:", rewardsEarned);
        assertGt(rewardsEarned, 0, "Should have earned some rewards");
        
        // Check contract has reward tokens
        uint256 contractRewardBalance = IERC20(address(rewardToken)).balanceOf(address(staking));
        console.log("Contract reward balance:", contractRewardBalance);
        assertGt(contractRewardBalance, 0, "Contract should have reward tokens");
        
        // Claim rewards
        vm.startPrank(bob);
        uint256 balanceBefore = IERC20(address(rewardToken)).balanceOf(bob);
        console.log("Bob's balance before:", balanceBefore);
        
        staking.getReward();
        
        uint256 balanceAfter = IERC20(address(rewardToken)).balanceOf(bob);
        console.log("Bob's balance after:", balanceAfter);
        
        assertGt(balanceAfter, balanceBefore, "Should have received reward tokens");
        vm.stopPrank();
    }

    function test_rewardPerToken() public {
        // Test with no stakers (should return 0)
        assertEq(staking.rewardPerToken(), 0, "Should be 0 with no stakers");
        
        // Stake some tokens
        test_can_stake_successfully();
        
        // Set rewards
        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner);
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        staking.notifyRewardAmount(100 ether);
        vm.stopPrank();
        
        // Fast forward time
        vm.warp(block.timestamp + 1 days);
        
        uint256 rewardPerToken = staking.rewardPerToken();
        assertGt(rewardPerToken, 0, "Should have reward per token");
    }

    function test_earned() public {
        // Should be 0 initially
        assertEq(staking.earned(bob), 0, "Should start with 0 earned");
        
        // Stake and set up rewards
        test_can_stake_successfully();
        
        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner);
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        staking.notifyRewardAmount(100 ether);
        vm.stopPrank();
        
        // Fast forward time
        vm.warp(block.timestamp + 2 days);
        
        uint256 earned = staking.earned(bob);
        assertGt(earned, 0, "Should have earned rewards");
    }

    function test_edge_cases() public {
        // Test withdrawing more than balance (should revert)
        test_can_stake_successfully();
        
        vm.prank(bob);
        vm.expectRevert(); // Add specific revert message if known
        staking.withdraw(10e18); // More than staked amount
        
        // Test staking after rewards period ends
        vm.prank(owner);
        staking.setRewardsDuration(1 days);
        
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner);
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        staking.notifyRewardAmount(100 ether);
        vm.stopPrank();
        
        // Move past rewards period
        vm.warp(block.timestamp + 2 days);
        
        // Should still be able to stake
        deal(address(stakingToken), dso, 10e18);
        vm.startPrank(dso);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);
        staking.stake(1e18);
        vm.stopPrank();
    }
}