//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

// Interface for the various functions of a Future Token smart-contract
interface IVault {
    function borrow(uint256 borrowValue) external;

    function deposit(address colToken, uint256 colAmount) external;

    function repay(uint256 debtValue) external;

    function withdraw(address colToken, uint256 colAmount) external;

    function getHealthFactor() external returns (uint256);

    function liquidateDefaultedVault() external;

    function getMaxBorrowable() external returns (uint256);
}
