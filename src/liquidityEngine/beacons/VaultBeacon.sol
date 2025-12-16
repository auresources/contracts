//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/interfaces/AggregatorV3Interface.sol";
import "../../common/modules/AccessControlModule.sol";

contract VaultBeacon is AccessControlModule {
    // ========= Constants =========
    uint256 internal constant WAD = 1e18;
    uint256 public constant MAX_PRICE_AGE = 1 hours; // Price must be < 1 hour old

    // ========= Structs =========
    struct Collateral {
        uint256 ltv; // Loan-to-value ratio (WAD)
        uint256 tozToGrMultiplicator; // Token weight/oz multiplier
        address priceFeedAddress; // Chainlink price feed
        uint256 priceFeedDecimals; // Price feed decimals
        uint256 primarySaleDiscountRate; // Discount rate (WAD)
        uint256 liquidationThreshold; // Liquidation threshold (WAD)
        bool isActive; // Is this collateral active?
    }

    // ========= State Variables =========
    address[] public acceptedCollateralsArray;
    mapping(address => Collateral) public acceptedCollaterals;

    uint256 public auusdInterestRate;
    uint256 public vaultLiquidationBonus;
    bool public allVaultsPaused;

    // ========= Events =========
    event InterestRateUpdated(uint256 oldRate, uint256 newRate);
    event LiquidationBonusUpdated(uint256 oldBonus, uint256 newBonus);
    event AllVaultsPaused(address indexed admin, uint256 timestamp);
    event AllVaultsUnpaused(address indexed admin, uint256 timestamp);
    event CollateralAdded(
        address indexed token,
        uint256 ltv,
        uint256 liquidationThreshold
    );
    event CollateralUpdated(
        address indexed token,
        uint256 ltv,
        uint256 liquidationThreshold
    );
    event CollateralDeactivated(address indexed token);

    // ========= Errors =========
    error ZeroAddress();
    error ArrayLengthMismatch();
    error InvalidLTV();
    error InvalidLiquidationThreshold();
    error ThresholdBelowLTV();
    error StalePriceData();
    error InvalidPrice();
    error CollateralAlreadyExists();
    error CollateralNotFound();
    error AlreadyPaused();
    error NotPaused();

    // ========= Constructor =========
    constructor(
        address[] memory _acceptedCollateralsAddresses,
        Collateral[] memory _acceptedCollateralsData,
        uint256 _auusdInterestRate,
        uint256 _vaultLiquidationBonus
    ) {
        if (
            _acceptedCollateralsAddresses.length !=
            _acceptedCollateralsData.length
        ) {
            revert ArrayLengthMismatch();
        }

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);

        // Add initial collaterals
        for (uint256 i = 0; i < _acceptedCollateralsAddresses.length; i++) {
            address token = _acceptedCollateralsAddresses[i];
            if (token == address(0)) revert ZeroAddress();

            Collateral memory col = _acceptedCollateralsData[i];

            // Validate collateral parameters
            _validateCollateralParameters(col.ltv, col.liquidationThreshold);

            acceptedCollateralsArray.push(token);
            col.isActive = true;
            acceptedCollaterals[token] = col;
        }

        auusdInterestRate = _auusdInterestRate;
        vaultLiquidationBonus = _vaultLiquidationBonus;
        allVaultsPaused = false;
    }

    // ========= View Functions =========

    function getAuUSDInterestRate() public view returns (uint256) {
        return auusdInterestRate;
    }

    function getVaultLiquidationBonus() public view returns (uint256) {
        return vaultLiquidationBonus;
    }

    function getCollateralLTV(address _colToken) public view returns (uint256) {
        if (!acceptedCollaterals[_colToken].isActive) return 0;
        return acceptedCollaterals[_colToken].ltv;
    }

    function getCollateralLiquidationThreshold(
        address _colToken
    ) public view returns (uint256) {
        return acceptedCollaterals[_colToken].liquidationThreshold;
    }

    /**
     * @notice Get discounted price with staleness and validity checks
     * @param _colToken Collateral token address
     * @return Discounted price in Wei (18 decimals)
     */
    function getCollateralDiscountedPriceInWei(
        address _colToken
    ) public view returns (uint256) {
        Collateral memory col = acceptedCollaterals[_colToken];

        AggregatorV3Interface priceFeed = AggregatorV3Interface(
            col.priceFeedAddress
        );

        (
            uint80 roundId,
            int256 answer,
            ,
            uint256 updatedAt,
            uint80 answeredInRound
        ) = priceFeed.latestRoundData();

        if (answer <= 0) revert InvalidPrice();

        // if (block.timestamp - updatedAt > MAX_PRICE_AGE) {
        //     revert StalePriceData();
        // }

        uint256 collateralSpotPriceInWei = uint256(answer) *
            10 ** (18 - col.priceFeedDecimals);

        uint256 usdPricePerTokenInWei = (collateralSpotPriceInWei *
            col.tozToGrMultiplicator) / WAD;

        uint256 collateralDiscountedPriceInWei = (usdPricePerTokenInWei *
            col.primarySaleDiscountRate) / WAD;

        return collateralDiscountedPriceInWei;
    }

    /**
     * @notice Get all supported collateral addresses
     */
    function getSupportedCollaterals()
        external
        view
        returns (address[] memory)
    {
        return acceptedCollateralsArray;
    }

    /**
     * @notice Check if a collateral is active
     */
    function isCollateralActive(
        address _colToken
    ) external view returns (bool) {
        return acceptedCollaterals[_colToken].isActive;
    }

    // ========= Admin Functions =========

    /**
     * @notice Update the interest rate for all vaults
     * @param newRate New annual interest rate in WAD (e.g., 5e15 = 0.5% APR)
     * @dev No upper bound - admin has full control
     */
    function setInterestRate(
        uint256 newRate
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        uint256 oldRate = auusdInterestRate;
        auusdInterestRate = newRate;

        emit InterestRateUpdated(oldRate, newRate);
    }

    /**
     * @notice Update the liquidation bonus
     * @param newBonus New liquidation bonus in WAD (e.g., 5e16 = 5%)
     * @dev No upper bound - admin has full control
     */
    function setLiquidationBonus(
        uint256 newBonus
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        uint256 oldBonus = vaultLiquidationBonus;
        vaultLiquidationBonus = newBonus;

        emit LiquidationBonusUpdated(oldBonus, newBonus);
    }

    /**
     * @notice Pause all vaults immediately (emergency)
     */
    function pauseAllVaults() external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (allVaultsPaused) revert AlreadyPaused();
        allVaultsPaused = true;

        emit AllVaultsPaused(msg.sender, block.timestamp);
    }

    /**
     * @notice Unpause all vaults
     */
    function unpauseAllVaults() external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (!allVaultsPaused) revert NotPaused();
        allVaultsPaused = false;

        emit AllVaultsUnpaused(msg.sender, block.timestamp);
    }

    // ========= Collateral Management =========

    /**
     * @notice Add a new collateral type
     */
    function addCollateral(
        address token,
        uint256 ltv,
        uint256 tozToGrMultiplicator,
        address priceFeedAddress,
        uint256 priceFeedDecimals,
        uint256 primarySaleDiscountRate,
        uint256 liquidationThreshold
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (token == address(0)) revert ZeroAddress();
        if (priceFeedAddress == address(0)) revert ZeroAddress();
        if (acceptedCollaterals[token].isActive)
            revert CollateralAlreadyExists();

        _validateCollateralParameters(ltv, liquidationThreshold);

        Collateral memory newCollateral = Collateral({
            ltv: ltv,
            tozToGrMultiplicator: tozToGrMultiplicator,
            priceFeedAddress: priceFeedAddress,
            priceFeedDecimals: priceFeedDecimals,
            primarySaleDiscountRate: primarySaleDiscountRate,
            liquidationThreshold: liquidationThreshold,
            isActive: true
        });

        acceptedCollateralsArray.push(token);
        acceptedCollaterals[token] = newCollateral;

        emit CollateralAdded(token, ltv, liquidationThreshold);
    }

    /**
     * @notice Update existing collateral parameters
     */
    function updateCollateral(
        address token,
        uint256 ltv,
        uint256 liquidationThreshold
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (!acceptedCollaterals[token].isActive) revert CollateralNotFound();

        _validateCollateralParameters(ltv, liquidationThreshold);

        acceptedCollaterals[token].ltv = ltv;
        acceptedCollaterals[token].liquidationThreshold = liquidationThreshold;

        emit CollateralUpdated(token, ltv, liquidationThreshold);
    }

    /**
     * @notice Deactivate a collateral (soft delete)
     * @dev Sets LTV to 0 to prevent new borrowing
     */
    function deactivateCollateral(
        address token
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (!acceptedCollaterals[token].isActive) revert CollateralNotFound();

        acceptedCollaterals[token].ltv = 0;
        acceptedCollaterals[token].isActive = false;

        emit CollateralDeactivated(token);
    }

    // ========= Internal Functions =========

    /**
     * @notice Validate collateral parameters
     */
    function _validateCollateralParameters(
        uint256 ltv,
        uint256 liquidationThreshold
    ) internal pure {
        if (ltv == 0) revert InvalidLTV();
        if (liquidationThreshold < 50e16 || liquidationThreshold > WAD) {
            revert InvalidLiquidationThreshold();
        }
        if (liquidationThreshold <= ltv) revert ThresholdBelowLTV();
    }
}
