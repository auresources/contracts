//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

interface IERC20WithFeeOnTransfer {

    function getFeeFor(uint256 _value) external view returns (uint256);
    
}
