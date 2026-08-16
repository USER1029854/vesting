// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.17;

import {Vesting} from "./Vesting.sol";
import {IPriceEstimator} from "./interfaces/IPriceEstimator.sol";
import {IUniswapV2Router02} from "./interfaces/IUniswapV2Router02.sol";
import {IUniswapV2Pair} from "./interfaces/IUniswapV2Pair.sol";
import {SafeERC20} from "openzeppelin-contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC20} from "openzeppelin-contracts/token/ERC20/IERC20.sol";
import {Ownable} from "openzeppelin-contracts/access/Ownable.sol";
import {ReentrancyGuard} from "openzeppelin-contracts/security/ReentrancyGuard.sol";
import {AccessControl} from "openzeppelin-contracts/access/AccessControl.sol";

contract VestingFactory is Ownable, ReentrancyGuard, AccessControl {
    using SafeERC20 for IERC20;

    bool public isWethFirst;
    uint96 public feesInUSD;
    address public companyWallet;
    IUniswapV2Router02 public uniV2Router;
    IUniswapV2Pair public uniV2Pair;
    mapping(address => bool) public feelessTokens;
    mapping(address => bool) public whitelistedWallets;
    bytes32 public constant WHITELIST_ROLE = keccak256("WHITELIST_ROLE");
    address public priceEstimator;

    error NotContract();
    error ZeroAddress();
    error FeeNotMet(uint256 required, uint256 provided);
    error ZeroAmount();
    error EthTransferFailed();
    error NotAuthorizedToWhitelist(address sender);

    event VestingCreated(
        address indexed creator,
        address vestingAddr,
        address indexed token,
        bytes32 merkleRoot,
        uint256 totalAmount,
        uint256 fee
    );
    event FeesChange(address uniV2Router, address uniV2Pair, uint256 feesUsd, address companyWallet);
    event WhiteListUpdated(address wallet, bool noFee);

    constructor() {
        _setupRole(DEFAULT_ADMIN_ROLE, msg.sender);
    }

    modifier onlyContract(address account) {
        if (account.code.length == 0) revert NotContract();
        _;
    }

    /**
     * @notice Create a new vesting contract
     * @param token address of the token contract
     * @param merkleRoot bytes32 of the merkle root
     * @param totalAmount uint256 total amount of tokens
     */
    function createVesting(
        address token,
        bytes32 merkleRoot,
        uint256 totalAmount
    ) external payable nonReentrant {
        if (totalAmount == 0) revert ZeroAmount();
        uint256 fee = handleFees(token);

        Vesting vesting = new Vesting(token, merkleRoot, msg.sender);

        IERC20(token).safeTransferFrom(msg.sender, address(vesting), totalAmount);

        emit VestingCreated(msg.sender, address(vesting), token, merkleRoot, totalAmount, fee);
    }

    /**
     * @notice Safely transfer ETH
     * @param to address of the recipient
     * @param amount uint256 amount to transfer
     */
    function safeTransferETH(address to, uint256 amount) internal {
        bool success;

        assembly {
            // Transfer the ETH and store if it succeeded or not.
            success := call(gas(), to, amount, 0, 0, 0, 0)
        }

        if (!success) revert EthTransferFailed();
    }

    /**
     * @notice Handle fees for creating a vesting contract
     * @param token address of the token contract
     * @return feeInEth uint256 amount of fee in ETH
     */
    function handleFees(address token) internal returns (uint256) {
        uint256 feeInEth = getFeeInETH(token);
        if (feeInEth == 0) {
            return 0;
        }

        if (msg.value < feeInEth) {
            // allow 5% less fee due to price change
            if (((feeInEth - msg.value) * 100) / feeInEth > 5) revert FeeNotMet(feeInEth, msg.value);

            safeTransferETH(companyWallet, msg.value);

            return msg.value;
        }

        safeTransferETH(companyWallet, feeInEth);

        if (msg.value > feeInEth) {
            safeTransferETH(msg.sender, msg.value - feeInEth);
        }

        return feeInEth;
    }

    /**
     * @notice Set the fee parameters for the factory and decide if price oracle should be used (onlyOwner)
     * @param _priceEstimator address of the CL price feed contract
     * @param _uniV2Router address of the uniswap router
     * @param _uniV2Pair address of the uniswap pair
     * @param _feesInUSD fees in USD
     * @param _companyWallet address of the company wallet
     */
    function setFeeParams(
        address _priceEstimator,
        address _uniV2Router,
        address _uniV2Pair,
        uint96 _feesInUSD,
        address _companyWallet
    ) external onlyOwner onlyContract(_uniV2Router) onlyContract(_uniV2Pair) {
        if (_companyWallet == address(0)) revert ZeroAddress();

        uniV2Router = IUniswapV2Router02(_uniV2Router);
        uniV2Pair = IUniswapV2Pair(_uniV2Pair);

        feesInUSD = _feesInUSD;
        companyWallet = _companyWallet;
        priceEstimator = _priceEstimator;

        isWethFirst = uniV2Pair.token0() == uniV2Router.WETH();

        emit FeesChange(_uniV2Router, _uniV2Pair, _feesInUSD, companyWallet);
    }

    /**
     * @notice Update the whitelist of wallets that can create vesting contracts without fees
     * @param wallet address of the wallet
     * @param noFee bool if wallet should be feeless
     */
    function updateWhitelist(address wallet, bool noFee) external nonReentrant
    {
        if(
            !hasRole(WHITELIST_ROLE, msg.sender) && owner() != msg.sender
        )
        {
            revert NotAuthorizedToWhitelist(msg.sender);
        }
        whitelistedWallets[wallet] = noFee;
        emit WhiteListUpdated(wallet, noFee);
    }

    /**
     * TODO: this function needs to use an oracle to get the price of the token in USD
     * @param token address of the token contract
     */
    function getFeeInETH(address token) public view returns (uint256) {
        // check if token is listed as free or fee params not set
        if (!isFreeToken(token) && feesInUSD != 0 && !whitelistedWallets[msg.sender]) {
            if (priceEstimator != address(0) && IPriceEstimator(priceEstimator).getUseOracle()) {
                // use oracle
                IPriceEstimator _priceEstimator = IPriceEstimator(priceEstimator);
                return _priceEstimator.getFeeInETHWithOracle(feesInUSD);
            } else {
                // use uniswap
                (uint256 reserve0, uint256 reserve1, ) = uniV2Pair.getReserves();
                return
                    isWethFirst
                        ? uniV2Router.getAmountIn(feesInUSD, reserve0, reserve1)
                        : uniV2Router.getAmountIn(feesInUSD, reserve1, reserve0);
            }
        }
        return 0;
    }

    /**
     * @notice Set token as feeless
     * @param tokenAddress address of the token
     * @param feeless bool if token should be feeless
     */
    function setFeelessToken(address tokenAddress, bool feeless) public onlyOwner {
        feelessTokens[tokenAddress] = feeless;
    }

    /**
     * @dev Checks if token is in free list
     * @param token The address to check
     * @return bool true if token is free
    */
    function isFreeToken(address token)
    public
    view
    returns(bool)
    {
        return feelessTokens[token];
    }
}
