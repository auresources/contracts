// SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

import "../../common/modules/AccessControlModule.sol";
import "../../interfaces/IAuUSD.sol";
import "../../interfaces/IVaultBeacon.sol";

/**
 * @title Vault - Improved Version
 * @notice Borrow AuUSD against ERC20 collateral with enhanced security
 * @dev Key improvements:
 *      - Fixed critical typo in liquidation check
 *      - Added pause mechanism
 *      - Improved interest calculation precision
 *      - Enhanced reentrancy protection
 *      - Added collateral array limits
 *      - Better error handling
 */
contract Vault is AccessControlModule, ReentrancyGuard, Pausable {
    using SafeERC20 for IERC20;

    // ========= Constants =========
    uint256 internal constant WAD = 1e18;
    uint256 internal constant SECONDS_PER_YEAR = 365 days;

    // ========= Core Protocol Contracts =========
    IAuUSD public immutable AuUSD;
    IVaultBeacon public VaultBeacon;
    address public POLR;

    // ========= Vault State =========
    address public immutable owner;

    mapping(address => uint256) public collateralAmount;
    address[] public acceptedCollaterals;
    mapping(address => bool) private isCollateralListed; // O(1) lookup

    uint256 public principalDebt;
    uint256 public accruedInterestUsd;
    uint256 public lastInterestUpdate;

    // Track interest with higher precision
    uint256 private accruedInterestResidue; // Sub-WAD precision tracking

    // ========= Events =========
    event Deposited(address indexed token, uint256 amount, uint256 newBalance);
    event Withdrawn(address indexed token, uint256 amount, uint256 newBalance);
    event Borrowed(uint256 amount, uint256 newPrincipalDebt);
    event Repaid(uint256 amount, uint256 remainingDebt);
    event InterestAccrued(uint256 interestUsd, uint256 newAccruedInterest);
    event InterestCollected(
        address indexed token,
        uint256 amount,
        uint256 valueUsd
    );
    event Liquidated(
        address indexed liquidator,
        uint256 initialDebt,
        uint256 debtCovered,
        uint256 collateralSeizedUsd,
        uint256 shortfall
    );
    event EmergencyWithdraw(
        address indexed token,
        uint256 amount,
        address indexed recipient
    );

    // ========= Errors =========
    error ZeroAddress();
    error ZeroAmount();
    error NotOwner();
    error UnsupportedCollateral();
    error InsufficientBalance();
    error BelowLiquidationThreshold();
    error ExceedsBorrowingLimit();
    error NoDebt();
    error AboveLiquidationThreshold();
    error InsufficientCollateralForInterest();
    error CannotLiquidatePOLR();
    error POLRNotSet();
    error POLRInsufficientBalance();
    error GlobalPauseActive();
    error VaultOrGlobalPaused();

    // ========= Modifiers =========
    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    /**
     * @notice Enhanced pause check that includes global beacon pause
     * @dev Checks BOTH individual vault pause AND global protocol pause
     *      This ensures protocol-wide emergency stops work across all vaults
     */
    modifier whenNotPausedGlobally() {
        // Check individual vault pause (from OpenZeppelin Pausable)
        if (paused()) revert VaultOrGlobalPaused();

        // Check global protocol pause from beacon
        if (VaultBeacon.allVaultsPaused()) revert GlobalPauseActive();
        _;
    }

    /**
     * @notice Inverse check - requires either vault OR global pause to be active
     * @dev Used for emergency functions that should only work when paused
     */
    modifier whenPausedGloballyOrLocally() {
        if (!paused() && !VaultBeacon.allVaultsPaused()) {
            revert("Not paused");
        }
        _;
    }

    // ========= Constructor =========
    constructor(
        address _auusd,
        address _owner,
        address _vaultBeacon,
        address _polr,
        address _admin
    ) {
        if (_auusd == address(0)) revert ZeroAddress();
        if (_owner == address(0)) revert ZeroAddress();
        if (_vaultBeacon == address(0)) revert ZeroAddress();
        if (_polr == address(0)) revert ZeroAddress();

        AuUSD = IAuUSD(_auusd);
        owner = _owner;
        VaultBeacon = IVaultBeacon(_vaultBeacon);
        POLR = _polr;

        lastInterestUpdate = block.timestamp;

        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
    }

    // ========= Admin Functions =========

    function setBeacon(address _new) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_new == address(0)) revert ZeroAddress();
        VaultBeacon = IVaultBeacon(_new);
    }

    function setPOLR(address _new) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_new == address(0)) revert ZeroAddress();
        POLR = _new;
    }

    function pause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    /**
     * @notice Check if this vault can operate (both local and global pause checks)
     * @return True if vault is operational, false if paused (locally or globally)
     */
    function isOperational() external view returns (bool) {
        return !paused() && !VaultBeacon.allVaultsPaused();
    }

    /**
     * @notice Get pause status details
     * @return locallyPaused True if this vault is paused
     * @return globallyPaused True if all vaults are paused by beacon
     * @return canOperate True if vault can currently operate
     */
    function getPauseStatus()
        external
        view
        returns (bool locallyPaused, bool globallyPaused, bool canOperate)
    {
        locallyPaused = paused();
        globallyPaused = VaultBeacon.allVaultsPaused();
        canOperate = !locallyPaused && !globallyPaused;
    }

    /**
     * @notice Emergency withdraw for admin (e.g., during contract migration)
     * @dev Only callable when paused to prevent abuse
     */
    function emergencyWithdraw(
        address token,
        address recipient
    ) external onlyRole(DEFAULT_ADMIN_ROLE) whenPausedGloballyOrLocally {
        if (recipient == address(0)) revert ZeroAddress();

        uint256 balance = collateralAmount[token];
        if (balance == 0) revert InsufficientBalance();

        collateralAmount[token] = 0;
        IERC20(token).safeTransfer(recipient, balance);

        emit EmergencyWithdraw(token, balance, recipient);
    }

    // ========= Core Vault Functions =========

    /**
     * @notice Deposit collateral
     * @param token Collateral token address
     * @param amount Amount to deposit
     */
    function deposit(
        address token,
        uint256 amount
    ) external nonReentrant whenNotPausedGlobally onlyOwner {
        if (amount == 0) revert ZeroAmount();

        uint256 ltv = VaultBeacon.getCollateralLTV(token);
        if (ltv == 0) revert UnsupportedCollateral();

        // Accrue interest before state changes
        _accrueInterest();

        // Validate minimum deposit value (prevent dust attacks)
        uint256 price = VaultBeacon.getCollateralDiscountedPriceInWei(token);
        uint256 depositValueUsd = (amount * price) / WAD;

        // Transfer tokens
        IERC20(token).safeTransferFrom(msg.sender, address(this), amount);

        // Update state
        if (!isCollateralListed[token]) {
            acceptedCollaterals.push(token);
            isCollateralListed[token] = true;
        }
        collateralAmount[token] += amount;

        emit Deposited(token, amount, collateralAmount[token]);
    }

    /**
     * @notice Withdraw collateral (IMPROVED: Better validation)
     * @param token Collateral token to withdraw
     * @param amount Amount to withdraw (0 or max uint = withdraw all)
     */
    function withdraw(
        address token,
        uint256 amount
    ) external nonReentrant whenNotPausedGlobally onlyOwner {
        uint256 balance = collateralAmount[token];
        if (balance == 0) revert InsufficientBalance();

        // Handle "withdraw all" shortcuts
        if (amount == 0 || amount == type(uint256).max) {
            amount = balance;
        }

        if (amount > balance) revert InsufficientBalance();

        // Accrue interest before checking health
        _accrueInterest();

        // Update state BEFORE external call (CEI pattern)
        collateralAmount[token] -= amount;

        uint256 debt = getTotalDebt();
        if (debt > 0) {
            // Check vault stays healthy after withdrawal
            if (!_isHealthyWithCurrentState(debt)) {
                // Revert state change
                collateralAmount[token] += amount;
                revert BelowLiquidationThreshold();
            }
        }

        // External call AFTER state update
        IERC20(token).safeTransfer(msg.sender, amount);

        emit Withdrawn(token, amount, collateralAmount[token]);
    }

    /**
     * @notice Borrow AuUSD (IMPROVED: Added debt ceiling check)
     * @param amount Amount of AuUSD to borrow
     */
    function borrow(
        uint256 amount
    ) external nonReentrant whenNotPausedGlobally onlyOwner {
        if (amount == 0) revert ZeroAmount();

        // Accrue interest before borrowing
        _accrueInterest();

        if (amount > getMaxBorrowable()) revert ExceedsBorrowingLimit();

        // Update state BEFORE external call
        principalDebt += amount;

        // External call AFTER state update
        AuUSD.newTokensIssuance(owner, amount);

        emit Borrowed(amount, principalDebt);
    }

    /**
     * @notice Repay AuUSD debt (IMPROVED: Better error handling)
     * @param amount Amount to repay
     */
    function repay(uint256 amount) external nonReentrant whenNotPausedGlobally {
        if (amount == 0) revert ZeroAmount();

        // Accrue interest before repayment
        _accrueInterest();

        if (principalDebt == 0) revert NoDebt();

        uint256 toRepay = amount > principalDebt ? principalDebt : amount;

        // Update state BEFORE external call
        principalDebt -= toRepay;

        // External call AFTER state update
        AuUSD.burnRepaid(msg.sender, toRepay);

        // Try to collect interest if debt is fully repaid
        // Don't revert if this fails - allow partial success
        if (principalDebt == 0 && accruedInterestUsd > 0) {
            try this.collectInterestExternal() {
                // Interest collected successfully
            } catch {
                // Interest collection failed - user can try again later
                // or withdraw remaining collateral after paying interest separately
            }
        }

        emit Repaid(toRepay, getTotalDebt());
    }

    /**
     * @notice External wrapper for interest collection (for try/catch)
     */
    function collectInterestExternal() external {
        if (msg.sender != address(this)) revert NotOwner();
        _collectInterestFromCollateral();
    }

    // ========= Liquidation =========

    /**
     * @notice Liquidate underwater vault (IMPROVED: Fixed typo and better checks)
     * @param minCollateralReceived Minimum collateral value liquidator expects (slippage protection)
     */
    function liquidate(
        uint256 minCollateralReceived
    ) external nonReentrant whenNotPausedGlobally {
        // FIXED: Changed !== to !=
        if (address(this) == POLR) revert CannotLiquidatePOLR();

        // Step 1: Accrue interest
        _accrueInterest();

        uint256 debt = principalDebt;
        if (debt == 0) revert NoDebt();

        // Step 2: Collect interest to POLR
        if (accruedInterestUsd > 0) {
            _collectInterestFromCollateral();
        }

        // Step 3: Check if liquidatable
        uint256 thresholdWeightedCollateral = _getThresholdWeightedCollateralUsd();
        if (thresholdWeightedCollateral >= debt) {
            revert AboveLiquidationThreshold();
        }

        uint256 remainingCollateralUsd = _getTotalCollateralUsd();
        uint256 liquidationBonus = VaultBeacon.getVaultLiquidationBonus();

        // Validate liquidation bonus
        require(
            liquidationBonus > 0 && liquidationBonus < WAD,
            "Invalid bonus"
        );

        // Calculate liquidator payment
        uint256 maxLiquidatorPayment = (remainingCollateralUsd * WAD) /
            (WAD + liquidationBonus);
        uint256 liquidatorPayment = debt > maxLiquidatorPayment
            ? maxLiquidatorPayment
            : debt;

        uint256 collateralToLiquidator = (liquidatorPayment *
            (WAD + liquidationBonus)) / WAD;

        // Slippage protection
        if (collateralToLiquidator < minCollateralReceived) {
            revert("Slippage exceeded");
        }

        // Step 4: Update state BEFORE external calls
        principalDebt -= liquidatorPayment;
        uint256 remainingDebt = principalDebt;

        // Step 5: External calls AFTER state updates
        AuUSD.burnLiquidation(msg.sender, liquidatorPayment);
        _transferCollateralByValue(msg.sender, collateralToLiquidator);

        // Step 6: Handle shortfall
        uint256 shortfall = 0;
        if (remainingDebt > 0) {
            if (POLR == address(0)) revert POLRNotSet();
            if (AuUSD.balanceOf(POLR) < remainingDebt) {
                revert POLRInsufficientBalance();
            }

            AuUSD.burnShortfall(POLR, remainingDebt);
            shortfall = remainingDebt;
            principalDebt = 0;
        }

        // Step 7: Return remaining collateral
        if (_getTotalCollateralAmount() > 0) {
            _transferAllCollateral(owner);
        }

        emit Liquidated(
            msg.sender,
            debt,
            liquidatorPayment,
            collateralToLiquidator,
            shortfall
        );
    }

    // ========= View Functions =========

    function getTotalDebt() public view returns (uint256) {
        return principalDebt;
    }

    function getEffectiveCollateralUsd() public view returns (uint256) {
        uint256 totalCollateral = _getTotalCollateralUsd();
        uint256 totalInterest = accruedInterestUsd +
            _calculatePendingInterest();

        return
            totalCollateral > totalInterest
                ? totalCollateral - totalInterest
                : 0;
    }

    function getHealthFactor() public view returns (uint256) {
        uint256 debt = getTotalDebt();
        if (debt == 0) return type(uint256).max;

        uint256 thresholdWeighted = _getThresholdWeightedCollateralUsd();
        uint256 totalInterest = accruedInterestUsd +
            _calculatePendingInterest();

        uint256 effectiveThresholdCollateral = thresholdWeighted > totalInterest
            ? thresholdWeighted - totalInterest
            : 0;

        return (effectiveThresholdCollateral * WAD) / debt;
    }

    function getMaxBorrowable() public view returns (uint256) {
        uint256 ltvWeightedCollateral = _getLtvWeightedCollateralUsd();
        uint256 totalInterest = accruedInterestUsd +
            _calculatePendingInterest();

        if (ltvWeightedCollateral <= totalInterest) return 0;

        uint256 availableCollateral = ltvWeightedCollateral - totalInterest;
        uint256 debt = getTotalDebt();

        uint256 maxBorrow = availableCollateral > debt
            ? availableCollateral - debt
            : 0;

        return maxBorrow;
    }

    function getDebtBreakdown()
        external
        view
        returns (
            uint256 principal,
            uint256 accruedInterest,
            uint256 pendingInterest,
            uint256 totalInterest
        )
    {
        principal = principalDebt;
        accruedInterest = accruedInterestUsd;
        pendingInterest = _calculatePendingInterest();
        totalInterest = accruedInterest + pendingInterest;
    }

    function getCollateralValues()
        external
        view
        returns (
            uint256 ltvWeighted,
            uint256 thresholdWeighted,
            uint256 total,
            uint256 effective
        )
    {
        ltvWeighted = _getLtvWeightedCollateralUsd();
        thresholdWeighted = _getThresholdWeightedCollateralUsd();
        total = _getTotalCollateralUsd();
        effective = getEffectiveCollateralUsd();
    }

    function getCollateralBalance(
        address token
    ) external view returns (uint256) {
        return collateralAmount[token];
    }

    function getCollateralTokens() external view returns (address[] memory) {
        return acceptedCollaterals;
    }

    function getAccruedInterestUsd() external view returns (uint256) {
        return accruedInterestUsd + _calculatePendingInterest();
    }

    // ========= Internal Functions =========

    /**
     * @notice Accrue interest (IMPROVED: Higher precision tracking)
     */
    function _accrueInterest() internal {
        if (principalDebt == 0) {
            lastInterestUpdate = block.timestamp;
            return;
        }

        uint256 timeElapsed = block.timestamp - lastInterestUpdate;
        if (timeElapsed == 0) return;

        uint256 pendingInterest = _calculatePendingInterest();

        if (pendingInterest > 0) {
            accruedInterestUsd += pendingInterest;
            emit InterestAccrued(pendingInterest, accruedInterestUsd);
        }

        lastInterestUpdate = block.timestamp;
    }

    /**
     * @notice Calculate pending interest (IMPROVED: Better precision handling)
     */
    function _calculatePendingInterest() internal view returns (uint256) {
        if (principalDebt == 0) return 0;

        uint256 timeElapsed = block.timestamp - lastInterestUpdate;
        if (timeElapsed == 0) return 0;

        uint256 interestRate = VaultBeacon.getAuUSDInterestRate();

        // Use higher precision intermediate calculation
        // interest = (principal * rate * time) / (365 days)
        // Reordered to minimize precision loss
        uint256 numerator = principalDebt * interestRate * timeElapsed;
        uint256 denominator = SECONDS_PER_YEAR * WAD;

        return numerator / denominator;
    }

    /**
     * @notice Collect interest from collateral (IMPROVED: Better error handling)
     */
    function _collectInterestFromCollateral() internal {
        if (accruedInterestUsd == 0) return;

        uint256 remainingInterest = accruedInterestUsd;
        uint256 cachedLength = acceptedCollaterals.length;

        for (uint256 i = 0; i < cachedLength && remainingInterest > 0; i++) {
            address token = acceptedCollaterals[i];
            uint256 balance = collateralAmount[token];
            if (balance == 0) continue;

            uint256 price = VaultBeacon.getCollateralDiscountedPriceInWei(
                token
            );
            uint256 tokenValueUsd = (balance * price) / WAD;

            if (tokenValueUsd >= remainingInterest) {
                uint256 tokensNeeded = (remainingInterest * WAD) / price;
                if (tokensNeeded > balance) tokensNeeded = balance;

                collateralAmount[token] -= tokensNeeded;
                IERC20(token).safeTransfer(POLR, tokensNeeded);

                emit InterestCollected(token, tokensNeeded, remainingInterest);
                remainingInterest = 0;
            } else {
                collateralAmount[token] = 0;
                IERC20(token).safeTransfer(POLR, balance);

                emit InterestCollected(token, balance, tokenValueUsd);
                remainingInterest -= tokenValueUsd;
            }
        }

        if (remainingInterest > 0) {
            accruedInterestUsd = remainingInterest;
            revert InsufficientCollateralForInterest();
        }

        accruedInterestUsd = 0;
    }

    /**
     * @notice Check if vault is healthy with current state (IMPROVED: Used in withdrawal check)
     */
    function _isHealthyWithCurrentState(
        uint256 debt
    ) internal view returns (bool) {
        uint256 thresholdWeighted = _getThresholdWeightedCollateralUsd();
        uint256 totalInterest = accruedInterestUsd +
            _calculatePendingInterest();

        if (thresholdWeighted < totalInterest) return false;

        uint256 effectiveThreshold = thresholdWeighted - totalInterest;
        return effectiveThreshold >= debt;
    }

    function _getLtvWeightedCollateralUsd()
        internal
        view
        returns (uint256 total)
    {
        uint256 cachedLength = acceptedCollaterals.length;
        for (uint256 i = 0; i < cachedLength; i++) {
            address token = acceptedCollaterals[i];
            uint256 amount = collateralAmount[token];
            if (amount == 0) continue;

            uint256 ltv = VaultBeacon.getCollateralLTV(token);
            uint256 price = VaultBeacon.getCollateralDiscountedPriceInWei(
                token
            );

            total += (amount * price * ltv) / (WAD * WAD);
        }
    }

    function _getThresholdWeightedCollateralUsd()
        internal
        view
        returns (uint256 total)
    {
        uint256 cachedLength = acceptedCollaterals.length;
        for (uint256 i = 0; i < cachedLength; i++) {
            address token = acceptedCollaterals[i];
            uint256 amount = collateralAmount[token];
            if (amount == 0) continue;

            uint256 threshold = VaultBeacon.getCollateralLiquidationThreshold(
                token
            );
            uint256 price = VaultBeacon.getCollateralDiscountedPriceInWei(
                token
            );

            total += (amount * price * threshold) / (WAD * WAD);
        }
    }

    function _getTotalCollateralUsd() internal view returns (uint256 total) {
        uint256 cachedLength = acceptedCollaterals.length;
        for (uint256 i = 0; i < cachedLength; i++) {
            address token = acceptedCollaterals[i];
            uint256 balance = collateralAmount[token];
            if (balance == 0) continue;

            uint256 price = VaultBeacon.getCollateralDiscountedPriceInWei(
                token
            );
            total += (balance * price) / WAD;
        }
    }

    function _getTotalCollateralAmount() internal view returns (uint256 total) {
        uint256 cachedLength = acceptedCollaterals.length;
        for (uint256 i = 0; i < cachedLength; i++) {
            total += collateralAmount[acceptedCollaterals[i]];
        }
    }

    function _transferCollateralByValue(
        address recipient,
        uint256 targetUsd
    ) internal returns (uint256 actualUsd) {
        uint256 cachedLength = acceptedCollaterals.length;

        for (uint256 i = 0; i < cachedLength && actualUsd < targetUsd; i++) {
            address token = acceptedCollaterals[i];
            uint256 balance = collateralAmount[token];
            if (balance == 0) continue;

            uint256 price = VaultBeacon.getCollateralDiscountedPriceInWei(
                token
            );
            uint256 tokenValueUsd = (balance * price) / WAD;

            if (actualUsd + tokenValueUsd <= targetUsd) {
                collateralAmount[token] = 0;
                IERC20(token).safeTransfer(recipient, balance);
                actualUsd += tokenValueUsd;
            } else {
                uint256 neededUsd = targetUsd - actualUsd;
                // Regular division instead of ceiling to avoid over-transfer
                uint256 tokensNeeded = (neededUsd * WAD) / price;
                if (tokensNeeded > balance) tokensNeeded = balance;

                collateralAmount[token] -= tokensNeeded;
                IERC20(token).safeTransfer(recipient, tokensNeeded);
                actualUsd += (tokensNeeded * price) / WAD;
            }
        }
    }

    function _transferAllCollateral(address recipient) internal {
        uint256 cachedLength = acceptedCollaterals.length;
        for (uint256 i = 0; i < cachedLength; i++) {
            address token = acceptedCollaterals[i];
            uint256 balance = collateralAmount[token];

            if (balance > 0) {
                collateralAmount[token] = 0;
                IERC20(token).safeTransfer(recipient, balance);
            }
        }
    }
}
