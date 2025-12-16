//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/access/IAccessControl.sol";

// Interface for the various functions of a Future Token smart-contract
interface IAuUSD is IERC20, IAccessControl {
    function newTokensIssuance(address to, uint256 amount) external;

    function burnRepaid(address from, uint256 amount) external returns (bool);

    function burnShortfall(
        address from,
        uint256 amount
    ) external returns (bool);

    function burnLiquidation(
        address from,
        uint256 amount
    ) external returns (bool);
}
