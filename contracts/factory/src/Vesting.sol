// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.17;

import "openzeppelin-contracts/utils/cryptography/MerkleProof.sol";
import "openzeppelin-contracts/token/ERC20/utils/SafeERC20.sol";
import "openzeppelin-contracts/token/ERC20/IERC20.sol";
import "openzeppelin-contracts/utils/structs/BitMaps.sol";

contract Vesting {
    using BitMaps for BitMaps.BitMap;
    using SafeERC20 for IERC20;

    address public immutable token;
    bytes32 public immutable merkleRoot;
    uint256 public constant MAX_PERCENTAGE = 1e4;

    address public owner;

    mapping(uint256 => uint256) public claimed;
    bool internal _brokenMerkleRootEmergencyWithdrawPossible;
    BitMaps.BitMap private _revokedBitmap;

    error InvalidProof();
    error NothingToClaim();
    error EmptyMerkleRoot();
    error OnlyOwner();
    error AlreadyRevoked();
    error ZeroAddress();
    error CantRevokeEndedVesting();
    error UnrevocableVesting();
    error ClaimAmountGtClaimable();
    error Revoked();
    error NoBrokenRootEmergency();
    error InvalidSender();

    event Claim(address indexed account, uint256 amount);
    event VestingRevoked(address indexed account, uint256 amountUnvested);

    constructor(
        address _token,
        bytes32 _merkleRoot,
        address _owner
    ) {
        if (_merkleRoot == "") revert EmptyMerkleRoot();

        token = _token;
        merkleRoot = _merkleRoot;
        owner = _owner;
        _brokenMerkleRootEmergencyWithdrawPossible = true;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) revert OnlyOwner();
        _;
    }

    function claim(
        uint256 index,
        address account,
        uint256 amount,
        bool revocable,
        uint256 start,
        uint256 end,
        uint256 cadence,
        uint256 percentageOnStart,
        bytes32[] calldata merkleProof,
        uint256 claimAmount
    ) public {
        bytes32 node = keccak256(
            abi.encodePacked(index, account, amount, revocable, start, end, cadence, percentageOnStart)
        );
        if (!MerkleProof.verifyCalldata(merkleProof, merkleRoot, node)) revert InvalidProof();

        if (getRevoked(index)) revert Revoked();

        // prevent DDOS attacks by claiming for other users
        //if (msg.sender != account) revert InvalidSender();

        uint256 claimable = getClaimable(index, amount, start, end, cadence, percentageOnStart);

        if (claimable == 0) revert NothingToClaim();
        if (claimAmount > claimable) revert ClaimAmountGtClaimable();

        claimed[index] += claimAmount;
        _brokenMerkleRootEmergencyWithdrawPossible = false;

        IERC20(token).safeTransfer(account, claimAmount);

        emit Claim(account, claimAmount);
    }

    function stopVesting(
        uint256 index,
        address account,
        uint256 amount,
        bool revocable,
        uint256 start,
        uint256 end,
        uint256 cadence,
        uint256 percentageOnStart,
        bytes32[] calldata merkleProof
    ) external onlyOwner {
        bytes32 node = keccak256(
            abi.encodePacked(index, account, amount, revocable, start, end, cadence, percentageOnStart)
        );
        if (!MerkleProof.verifyCalldata(merkleProof, merkleRoot, node)) revert InvalidProof();

        if (!revocable) revert UnrevocableVesting();

        if (getRevoked(index)) revert AlreadyRevoked();

        if (block.timestamp >= end) revert CantRevokeEndedVesting();

        setRevoked(index);

        // transfer the vesting progress and the leftover amount to the contract owner
        uint256 rest = amount - claimed[index];
        IERC20(token).safeTransfer(owner, rest);

        emit VestingRevoked(account, rest);
    }

    /**
     * @dev in case of a deployment with a broken merkle root, the owner can emergeny-withdraw all funds
     * @notice this can only be called if no tokens where ever successfully claimed!
     */
    function emergencyWithdraw() external onlyOwner {
        if (!_brokenMerkleRootEmergencyWithdrawPossible) revert NoBrokenRootEmergency();
        uint256 totalAmount = IERC20(token).balanceOf(address(this));
        IERC20(token).safeTransfer(owner, totalAmount);
    }

    function getClaimable(
        uint256 index,
        uint256 amount,
        uint256 start,
        uint256 end,
        uint256 cadence,
        uint256 percentageOnStart
    ) public view returns (uint256) {
        if (block.timestamp < start) return 0;
        if (block.timestamp > end) return amount - claimed[index];

        uint256 elapsed = ((block.timestamp - start) / cadence) * cadence;

        if (percentageOnStart != 0) {
            uint256 claimableOnStart = (percentageOnStart * amount) / MAX_PERCENTAGE;
            uint256 claimableRest = (elapsed * (amount - claimableOnStart)) / (end - start);

            return claimableRest + claimableOnStart - claimed[index];
        }

        return (elapsed * amount) / (end - start) - claimed[index];
    }

    function transferOwnership(address newOwner) public virtual onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        owner = newOwner;
    }

    function getRevoked(uint256 index) public view returns (bool) {
        return _revokedBitmap.get(index);
    }

    function setRevoked(uint256 index) internal {
        _revokedBitmap.set(index);
    }
}
