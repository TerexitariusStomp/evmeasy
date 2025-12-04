// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@layerzerolabs/solidity-examples/contracts/token/oft/v2/OFTV2.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

/// @title EASY Omnichain Reflective Token
/// @notice LayerZero OFT with a 2% transfer fee that is redistributed to holders.
contract EASY is OFTV2, Ownable, ReentrancyGuard {
    uint256 public constant MAX_SUPPLY = 21_000_000 * 10**6;
    uint16 public constant TRANSFER_FEE_BPS = 200; // 2%
    uint16 private constant BPS_DENOMINATOR = 10_000;
    uint256 private constant ACC_REWARD_PRECISION = 1e24;

    mapping(address => bool) public isFeeExempt;
    mapping(address => bool) public isRewardExempt;
    mapping(address => uint256) private rewardDebt;
    mapping(address => uint256) private pendingRewards;
    address[] private rewardExemptList;

    uint256 public rewardPerTokenStored;
    uint256 public totalFeesIndexed;

    event RewardsClaimed(address indexed account, address indexed to, uint256 amount);
    event FeesIndexed(uint256 feeAmount, uint256 rewardPerTokenStored);
    event FeeExemptionUpdated(address indexed account, bool isExempt);
    event RewardExemptionUpdated(address indexed account, bool isExempt);

    constructor(address layerZeroEndpoint) OFTV2("EASY", "EASY", 6, layerZeroEndpoint) {
        isFeeExempt[address(this)] = true;
        isFeeExempt[_msgSender()] = true;
        _addRewardExemption(address(this));
        _mint(_msgSender(), MAX_SUPPLY);
    }

    function decimals() public pure override returns (uint8) {
        return 6;
    }

    function pendingRewardsOf(address account) public view returns (uint256) {
        if (isRewardExempt[account]) {
            return pendingRewards[account];
        }
        uint256 accumulated = (balanceOf(account) * rewardPerTokenStored) / ACC_REWARD_PRECISION;
        return pendingRewards[account] + (accumulated - rewardDebt[account]);
    }

    function claimRewards(address to) external nonReentrant returns (uint256 amount) {
        address account = _msgSender();
        _updateAccountRewards(account);
        amount = pendingRewards[account];
        require(amount > 0, "EASY: no rewards to claim");

        pendingRewards[account] = 0;
        _refreshRewardDebt(account);

        require(balanceOf(address(this)) >= amount, "EASY: insufficient reward pool");
        super._transfer(address(this), to, amount);
        emit RewardsClaimed(account, to, amount);
    }

    function setFeeExemption(address account, bool exempt) external onlyOwner {
        isFeeExempt[account] = exempt;
        emit FeeExemptionUpdated(account, exempt);
    }

    function setRewardExemption(address account, bool exempt) external onlyOwner {
        if (exempt) {
            _addRewardExemption(account);
        } else {
            _removeRewardExemption(account);
        }

        _updateAccountRewards(account);
        isRewardExempt[account] = exempt;
        _refreshRewardDebt(account);
        emit RewardExemptionUpdated(account, exempt);
    }

    function _transfer(address from, address to, uint256 amount) internal override {
        require(from != address(0), "EASY: transfer from the zero address");
        require(to != address(0), "EASY: transfer to the zero address");

        if (isFeeExempt[from] || isFeeExempt[to] || amount == 0) {
            super._transfer(from, to, amount);
            return;
        }

        uint256 feeAmount = (amount * TRANSFER_FEE_BPS) / BPS_DENOMINATOR;
        uint256 amountAfterFee = amount - feeAmount;

        super._transfer(from, to, amountAfterFee);
        if (feeAmount > 0) {
            super._transfer(from, address(this), feeAmount);
            _distributeFee(feeAmount);
        }
    }

    function _mint(address account, uint256 amount) internal override {
        require(totalSupply() + amount <= MAX_SUPPLY, "EASY: cap exceeded");
        super._mint(account, amount);
    }

    function _beforeTokenTransfer(address from, address to, uint256 amount) internal override {
        super._beforeTokenTransfer(from, to, amount);
        _updateAccountRewards(from);
        _updateAccountRewards(to);
    }

    function _afterTokenTransfer(address from, address to, uint256 amount) internal override {
        super._afterTokenTransfer(from, to, amount);
        _refreshRewardDebt(from);
        _refreshRewardDebt(to);
    }

    function _distributeFee(uint256 feeAmount) internal {
        uint256 circulating = _rewardSupply();
        require(circulating > 0, "EASY: no circulating supply for rewards");
        rewardPerTokenStored += (feeAmount * ACC_REWARD_PRECISION) / circulating;
        totalFeesIndexed += feeAmount;
        emit FeesIndexed(feeAmount, rewardPerTokenStored);
    }

    function _rewardSupply() internal view returns (uint256) {
        uint256 supply = totalSupply();
        uint256 length = rewardExemptList.length;
        for (uint256 i = 0; i < length; i++) {
            supply -= balanceOf(rewardExemptList[i]);
        }
        return supply;
    }

    function _updateAccountRewards(address account) internal {
        if (account == address(0) || isRewardExempt[account]) {
            return;
        }
        uint256 accumulated = (balanceOf(account) * rewardPerTokenStored) / ACC_REWARD_PRECISION;
        uint256 owed = accumulated - rewardDebt[account];
        if (owed > 0) {
            pendingRewards[account] += owed;
        }
    }

    function _refreshRewardDebt(address account) internal {
        if (account == address(0) || isRewardExempt[account]) {
            rewardDebt[account] = 0;
        } else {
            rewardDebt[account] = (balanceOf(account) * rewardPerTokenStored) / ACC_REWARD_PRECISION;
        }
    }

    function _addRewardExemption(address account) internal {
        if (!isRewardExempt[account]) {
            rewardExemptList.push(account);
        }
        isRewardExempt[account] = true;
    }

    function _removeRewardExemption(address account) internal {
        if (!isRewardExempt[account]) {
            return;
        }
        uint256 length = rewardExemptList.length;
        for (uint256 i = 0; i < length; i++) {
            if (rewardExemptList[i] == account) {
                rewardExemptList[i] = rewardExemptList[length - 1];
                rewardExemptList.pop();
                break;
            }
        }
        isRewardExempt[account] = false;
    }
}
