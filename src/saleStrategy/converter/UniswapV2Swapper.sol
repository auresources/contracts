//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/Context.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@uniswap/v2-periphery/contracts/interfaces/IUniswapV2Router02.sol";
import "../../interfaces/IERC20WithFeeOnTransfer.sol";

contract UniswapV2Swapper is Context, Ownable {
  using SafeERC20 for IERC20;

  IUniswapV2Router02 public uniswapV2Router02;

  struct AllowedCurrency {
      uint8 sourceDecimals;
      uint8 destinationDecimals;
      address[] uniswapV2SwapPath;
  }

  mapping(address => AllowedCurrency) public allowedCurrencies;

  /* Events */
  event ExecutedConversion(
      address indexed payer,
      address sourceCurrency,    
      AllowedCurrency currencyDetails,                            
      uint256 amountIn,
      uint[] amounts
  );

  event UpdatedAllowedCurrency(
      address indexed from,
      address sourceCurrency, 
      AllowedCurrency currencyDetails
  );

  event AddedAllowedCurrency( 
      address indexed from,
      address sourceCurrency, 
      AllowedCurrency currencyDetails
  );

  event RemovedAllowedCurrency( 
      address indexed from,
      address sourceCurrency
  );

  event UpdatedUniswapRouter( 
      address indexed from,
      address newRouter,
      address oldRouter
  );

  constructor(  
    IUniswapV2Router02 _uniswapV2Router02
  ) Ownable(_msgSender()) {
    uniswapV2Router02 = _uniswapV2Router02;
  }

  function executeConversion(   
    address _payer, 
    address _sourceCurrency,                                
    uint256 _amountIn
  ) external returns (uint[] memory) {
    require(allowedCurrencies[_sourceCurrency].uniswapV2SwapPath.length > 0, "This currency is not allowed");

    uint[] memory amounts = swapERC20Tokens(
      _payer,
      _sourceCurrency,                                 
      _amountIn
    );

    emit ExecutedConversion(
        _payer,
        _sourceCurrency,    
        allowedCurrencies[_sourceCurrency],                            
        _amountIn,
        amounts
    );

    return amounts;
  }

  function swapERC20Tokens(
    address _payer,
    address _sourceCurrency,     
    uint256 _amountIn
  ) public returns (uint[] memory) {
    uint256 swapperBalanceBefore = IERC20(_sourceCurrency).balanceOf(address(this));
    IERC20(_sourceCurrency).safeTransferFrom(address(_payer), address(this), _amountIn);
    uint256 swapperBalanceAfter = IERC20(_sourceCurrency).balanceOf(address(this));

    uint256 netQuantityReceived = swapperBalanceAfter - swapperBalanceBefore;

    uint256 feeOnTransfer = IERC20WithFeeOnTransfer(_sourceCurrency).getFeeFor(netQuantityReceived);

    uint256 netAmountToSwap = netQuantityReceived - feeOnTransfer;
 
    (/* uint256 amountIn */, uint256 amountOut) = getQuote(
      _sourceCurrency, 
      netAmountToSwap,
      0
    );

    uniswapV2Router02.swapExactTokensForTokensSupportingFeeOnTransferTokens(
      netQuantityReceived,
      amountOut,
      allowedCurrencies[_sourceCurrency].uniswapV2SwapPath,
      _msgSender(),
      block.timestamp + 120
    );


    uint[] memory amounts = new uint[](2);
    amounts[0] = netAmountToSwap;
    amounts[1] = amountOut;

    return amounts;
  }


  function getQuote(
    address _sourceCurrency, 
    uint256 _amountIn,
    uint256 _amountOut 
  ) public view returns (uint256, uint256) {
    require(_amountIn > 0 || _amountOut > 0, "require amountIn OR amountOut");

    if(_amountOut > 0) {
      uint256[] memory amountsIn = uniswapV2Router02.getAmountsIn(_amountOut, allowedCurrencies[_sourceCurrency].uniswapV2SwapPath);
      return (amountsIn[0], _amountOut);
    } else {
      uint256[] memory amountsOut = uniswapV2Router02.getAmountsOut(_amountIn, allowedCurrencies[_sourceCurrency].uniswapV2SwapPath);
      return ( _amountIn, amountsOut[amountsOut.length  - 1]);
    }

  }

  function viewAllowedCurrency(address _sourceCurrency) public view returns (address, uint8, uint8, address[] memory) {
    AllowedCurrency memory currency = allowedCurrencies[_sourceCurrency];
    return (_sourceCurrency, currency.sourceDecimals, currency.destinationDecimals, currency.uniswapV2SwapPath);
  }

  function changeAllowedCurrency(    
    address _sourceCurrency,
    uint8 _sourceDecimals,
    uint8 _destinationDecimals,
    address[] memory _uniswapV2SwapPath
  ) external onlyOwner {
    require(_sourceCurrency != address(0), "Source address can't be zero");
    require(_uniswapV2SwapPath.length > 1, "Swap path length must be > 1");

    allowedCurrencies[_sourceCurrency] = AllowedCurrency({
        sourceDecimals: _sourceDecimals,
        destinationDecimals: _destinationDecimals,
        uniswapV2SwapPath: _uniswapV2SwapPath
    });

    emit UpdatedAllowedCurrency(
      _msgSender(),
      _sourceCurrency,
      allowedCurrencies[_sourceCurrency]
    );
  }

  function addAllowedCurrency(  
    address _sourceCurrency,
    uint8 _sourceDecimals,
    uint8 _destinationDecimals,
    address[] memory _uniswapV2SwapPath
  ) external onlyOwner {
    require(_sourceCurrency != address(0), "Source address can't be zero");
    require(_uniswapV2SwapPath.length > 1, "Swap path length must be > 1");

    allowedCurrencies[_sourceCurrency] = AllowedCurrency({
        sourceDecimals: _sourceDecimals,
        destinationDecimals: _destinationDecimals,
        uniswapV2SwapPath: _uniswapV2SwapPath
    });

    IERC20(_sourceCurrency).approve(address(uniswapV2Router02), type(uint256).max);

    emit AddedAllowedCurrency(
      _msgSender(),
      _sourceCurrency,
      allowedCurrencies[_sourceCurrency]
    );
  }

  function removeAllowedCurrency(address _sourceCurrency) external onlyOwner {
    delete allowedCurrencies[_sourceCurrency];

    emit RemovedAllowedCurrency( 
        _msgSender(),
        _sourceCurrency
    );
  }

  function updateUniswapRouter(  
    IUniswapV2Router02 _uniswapV2Router02
  ) external onlyOwner {
    require(address(_uniswapV2Router02) != address(0), "Router address can't be zero");
    require(address(_uniswapV2Router02) != address(uniswapV2Router02), "Must be different from current router");

    address oldRouter = address(uniswapV2Router02);
    uniswapV2Router02 = _uniswapV2Router02;

    emit UpdatedUniswapRouter( 
      _msgSender(),
      address(_uniswapV2Router02),
      oldRouter
    );
  }

  function sweep(address _currency, uint256 _amount, address _to) public onlyOwner {
    IERC20(_currency).safeTransfer(address(_to), _amount);
  }

}
