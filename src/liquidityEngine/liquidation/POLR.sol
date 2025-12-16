//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

import "../../common/modules/AccessControlModule.sol";
import "../../interfaces/IVault.sol";

contract ProtocolOwnedLiquidationReserve is AccessControlModule {
    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        // _grantRole(VAULT_FACTORY_DEPLOYER_ROLE, msg.sender);
    }

    mapping(address => bool) public registeredVaults;
    address[] public registeredVaultsArray;

    function registerNewVault(
        address _vault
    ) public onlyRole(DEFAULT_ADMIN_ROLE) returns (bool) {
        // Register a new official vault to the POLR
        registeredVaultsArray.push(_vault);
        registeredVaults[_vault] = true;

        return true;
    }
}
