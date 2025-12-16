//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

interface IUniswapV2Swapper {

  function executeConversion(    
    address _payer, 
    address _sourceCurrency,                                
    uint256 _amountIn
  ) external returns (uint[] memory);

  function getQuote(
    address _sourceCurrency, 
    uint256 _amountIn,
    uint256 _amountOut 
  ) external view returns (uint256, uint256);  

}