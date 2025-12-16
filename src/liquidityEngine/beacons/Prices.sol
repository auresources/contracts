//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/access/AccessControl.sol";

contract PriceBeacon is AccessControl {
    // AccessControl Role
    // bytes32 public constant VAULT_FACTORY_DEPLOYER_ROLE =
    //     keccak256("VAULT_FACTORY_DEPLOYER_ROLE"); // 0x2f7cf64ea463f16a1d65a8e1cde3841165fe79826b79946c6234e03b071f32ee

    // Factory storage
    mapping(address => address[]) public vaults; // Mapping for fast fetching per token
    address[] public vaultsArray; // Array for exhaustive listing

    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        // _grantRole(VAULT_FACTORY_DEPLOYER_ROLE, msg.sender);
    }

    /*
     * @dev Returns `true` if `account` has been granted `role` or if is `DEFAULT_ADMIN_ROLE`.
     */
    function hasRole(
        bytes32 role,
        address account
    ) public view virtual override returns (bool) {
        // The Default Admin has all roles
        if (AccessControl.hasRole(DEFAULT_ADMIN_ROLE, account)) {
            return true;
        }
        return AccessControl.hasRole(role, account);
    }

    function updateTokenPrice() public {
        // Called by the admins
        // update the price of a future token by its address
    }

    function updateTokenLTV() public {
        // Called by the admins
        // update the LTV of a future token by its address
    }

    function updateTokenInterestRate() public {
        // Called by the admins
        // update the interest rate of a future token by its address
    }

    function getTokenData() public {
        // Called by the vault contract
        // Return the token price, LTV and interest rate
    }
}
