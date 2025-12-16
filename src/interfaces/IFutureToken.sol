//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/access/IAccessControl.sol";

// Interface for the various functions of a Future Token smart-contract
interface IFutureToken is IERC20, IAccessControl {

    function maturityDate() external view returns (uint256);

    function burnConvertedFutureToken(address _from, uint256 _amount) external returns (bool);

    function newTokensIssuance(address to, uint256 amount) external;
    
}
