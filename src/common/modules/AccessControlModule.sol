// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

abstract contract AccessControlModule is AccessControl {
    // Can Deploy Vaults
    bytes32 public constant VAULT_FACTORY_DEPLOYER_ROLE =
        keccak256("VAULT_FACTORY_DEPLOYER_ROLE"); // 0x2f7cf64ea463f16a1d65a8e1cde3841165fe79826b79946c6234e03b071f32ee
    // Owner (user) of the vault
    bytes32 public constant VAULT_OWNER_ROLE = keccak256("VAULT_OWNER_ROLE"); // 0x23fd38559e5bc5d48d4fe97ea7e96b5e646536cf03a1d076a414d85aea0920e4
    bytes32 public constant VAULT_LIQUIDATOR_ROLE =
        keccak256("VAULT_LIQUIDATOR_ROLE"); // 0xafada17232b556099b5f59c16df0b055282d2338204fe8052e2677d948e27d56
    // Can freeze and unfreeze wallet addresses
    bytes32 public constant ENFORCER_ROLE = keccak256("ENFORCER_ROLE"); // 0x973ef39d76cc2c6090feab1c030bec6ab5db557f64df047a4c4f9b5953cf1df3
    // Can pause and unpause the transfers
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE"); // 0x65d7a28e3265b37a6474929f336521b332c1681b933f6cb9f3376673440d862a

    /*
     * @dev Returns `true` if `account` has been granted `role`.
     */
    function hasRole(
        bytes32 role,
        address account
    ) public view override returns (bool) {
        // The Default Admin has all roles
        if (AccessControl.hasRole(DEFAULT_ADMIN_ROLE, account)) {
            return true;
        }

        return AccessControl.hasRole(role, account);
    }
}
