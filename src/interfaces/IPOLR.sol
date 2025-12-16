//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

// Interface for the various functions of a Future Token smart-contract
interface IPOLR {
    function absorbDefaultedVault(uint256 seizedAmount) external returns (bool);

    function registerNewVault(address vault) external;
}
