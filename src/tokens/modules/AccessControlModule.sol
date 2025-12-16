// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

abstract contract AccessControlModule is AccessControl {
    // Can access the spot token's functions.Can only be the attached spot token
    bytes32 public constant FUTURE_TOKENS_ROLE =
        keccak256("FUTURE_TOKENS_ROLE"); // 0xfbc80f084f70accdf2d332b815b7d4d5863b151403a3e8643836912f88c18fc5
    // Can access the spot token's functions.Can only be the attached spot token
    bytes32 public constant SPOT_TOKEN_ROLE = keccak256("SPOT_TOKEN_ROLE"); // 0x9600572f173fe970529f1ac2ecc3d611a999fae262ba850ab01f5fd0d368b7fb
    // Can mint and burn AuUSD
    bytes32 public constant VAULT_ROLE = keccak256("VAULT_ROLE"); // 0x31e0210044b4f6757ce6aa31f9c6e8d4896d24a755014887391a926c5224d959
    // Can change the token's settings
    bytes32 public constant SETTINGS_ROLE = keccak256("SETTINGS_ROLE"); // 0xfaf9b26485088dee58863e57c46603d6cdcbadc7475ac6d8910fab0ecf603095
    // Can mint tokens
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE"); // 0x9f2df0fed2c77648de5860a4cc508cd0818c85b8b8a1ab4ceeef8d981c8956a6
    // Can burn tokens
    bytes32 public constant BURNER_ROLE = keccak256("BURNER_ROLE"); // 0x3c11d16cbaffd01df69ce1c404f6340ee057498f5f00246190ea54220576a848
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
