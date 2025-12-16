//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

import "../Strategies/VariablePrice.sol";
import "../../interfaces/IUniswapV2Swapper.sol";

library SaleStrategyDeployer {

    function deployVariablePriceStrategy(address _tokenAddress) public returns (address) {

        SaleStrategyVariablePrice newVariablePriceStrategy = new SaleStrategyVariablePrice(msg.sender, _tokenAddress);    

        return address(newVariablePriceStrategy);
    }

}