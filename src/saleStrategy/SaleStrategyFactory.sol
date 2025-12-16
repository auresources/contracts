//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "./libraries/SaleStrategyDeployerLibrary.sol";
import "../interfaces/IFutureToken.sol";
import "../interfaces/IUniswapV2Swapper.sol";


contract SaleStrategyFactory is AccessControl {

    // AccessControl Role
    bytes32 public constant SALE_STRATEGY_FACTORY_DEPLOYER_ROLE = keccak256("SALE_STRATEGY_FACTORY_DEPLOYER_ROLE"); // 0xf4e7419e6883089295242781675b977dcf6a80893979832d82e5bdf6846f54e9

    // Factory storage
    mapping(address => address[]) public saleStrategies; // Mapping for fast fetching per token
    address[] public saleStrategiesArray; // Array for exhaustive listing

    /* Events */
    event newSaleStrategyDeployed(
        address indexed underlyingTokenAddress,
        address newSaleStrategyContractAddress
    );

    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(SALE_STRATEGY_FACTORY_DEPLOYER_ROLE, msg.sender);
    } 

    /*
    * @dev Returns `true` if `account` has been granted `role` or if is `DEFAULT_ADMIN_ROLE`.
     */
    function hasRole(bytes32 role, address account) public view virtual override returns (bool) {
        // The Default Admin has all roles
        if(AccessControl.hasRole(DEFAULT_ADMIN_ROLE, account)){
            return true;
        }
        return AccessControl.hasRole(role, account);
    }

    function deployNewSaleStrategy(
        address _tokenAddress
     ) external onlyRole(SALE_STRATEGY_FACTORY_DEPLOYER_ROLE) returns (address) {
        
        address newSaleStrategyAddress;

        newSaleStrategyAddress = SaleStrategyDeployer.deployVariablePriceStrategy(_tokenAddress);
        

        registerSaleStrategy(_tokenAddress, newSaleStrategyAddress);

        return newSaleStrategyAddress;
    }

    function getSaleStrategies(address _address) external view returns (address[] memory) {
        return saleStrategies[_address];
    }

    function getAllSaleStrategies() external view returns (address[] memory) {
        return saleStrategiesArray;
    }

    function registerSaleStrategy(address tokenAddress, address saleStrategyAddress) internal {
        saleStrategies[tokenAddress].push(saleStrategyAddress);
        saleStrategiesArray.push(saleStrategyAddress);

        // Grant underlying token MINTER_ROLE to the strategy
        IFutureToken(tokenAddress).grantRole(0x9f2df0fed2c77648de5860a4cc508cd0818c85b8b8a1ab4ceeef8d981c8956a6, saleStrategyAddress);

        emit newSaleStrategyDeployed(
            tokenAddress,
            saleStrategyAddress
        );
    }


}
