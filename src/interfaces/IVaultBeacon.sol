//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

interface IVaultBeacon {
    function getCollateralLTV(address colToken) external view returns (uint256);

    function getCollateralDiscountedPriceInWei(
        address _colToken
    ) external view returns (uint256);

    function getCollateralLiquidationThreshold(
        address _colToken
    ) external view returns (uint256);

    function getAuUSDInterestRate() external view returns (uint256);

    function getVaultLiquidationBonus() external view returns (uint256);

    function allVaultsPaused() external view returns (bool);
}
