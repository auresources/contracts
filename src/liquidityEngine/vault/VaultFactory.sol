//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

import "../../common/modules/AccessControlModule.sol";
import "./VaultV2.sol";
import "../../interfaces/IAuUSD.sol";

contract VaultFactory is AccessControlModule {
    // ========= Constants =========
    bytes32 public constant VAULT_ROLE = keccak256("VAULT_ROLE");

    // ========= State Variables =========
    address public admin;
    mapping(address => address[]) public userVaults; // user => their vaults
    mapping(address => bool) public isVault; // vault => is valid
    address[] public vaultsArray; // all vaults

    IAuUSD public immutable AuUSD;
    address public immutable issuedToken;
    address public vaultBeacon;
    address public polr;

    // ========= Events =========
    event VaultDeployed(
        address indexed owner,
        address indexed vaultAddress,
        uint256 vaultIndex
    );
    event VaultBeaconUpdated(
        address indexed oldBeacon,
        address indexed newBeacon
    );
    event POLRUpdated(address indexed oldPOLR, address indexed newPOLR);

    // ========= Errors =========
    error ZeroAddress();
    error NotAVault();

    // ========= Constructor =========
    constructor(address _issuedToken, address _vaultBeacon, address _polr) {
        if (_issuedToken == address(0)) revert ZeroAddress();
        if (_vaultBeacon == address(0)) revert ZeroAddress();
        if (_polr == address(0)) revert ZeroAddress();

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);

        issuedToken = _issuedToken;
        vaultBeacon = _vaultBeacon;
        polr = _polr;
        AuUSD = IAuUSD(_issuedToken);
        // Store the factory deployer as the admin for all vaults
        admin = msg.sender;
    }

    // ========= Vault Deployment =========

    /**
     * @notice Deploy a new vault for the caller
     * @return newVaultAddress Address of the deployed vault
     */
    function deployNewVault() external returns (address newVaultAddress) {
        // Create new vault with msg.sender as both owner and admin
        Vault newVault = new Vault(
            issuedToken,
            msg.sender,
            vaultBeacon,
            polr,
            admin
        );

        newVaultAddress = address(newVault);

        // Register vault
        userVaults[msg.sender].push(newVaultAddress);
        isVault[newVaultAddress] = true;
        vaultsArray.push(newVaultAddress);

        // Grant VAULT_ROLE to new vault so it can mint/burn AuUSD
        AuUSD.grantRole(VAULT_ROLE, newVaultAddress);

        emit VaultDeployed(msg.sender, newVaultAddress, vaultsArray.length - 1);
    }

    // ========= Admin Functions =========

    /**
     * @notice Update the vault beacon address
     * @param _newBeacon New beacon address
     */
    function setVaultBeacon(
        address _newBeacon
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_newBeacon == address(0)) revert ZeroAddress();
        address oldBeacon = vaultBeacon;
        vaultBeacon = _newBeacon;
        emit VaultBeaconUpdated(oldBeacon, _newBeacon);
    }

    /**
     * @notice Update the POLR address
     * @param _newPOLR New POLR address
     */
    function setPOLR(address _newPOLR) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_newPOLR == address(0)) revert ZeroAddress();
        address oldPOLR = polr;
        polr = _newPOLR;
        emit POLRUpdated(oldPOLR, _newPOLR);
    }

    // ========= View Functions =========

    /**
     * @notice Get all vaults for a specific user
     * @param user User address
     * @return Array of vault addresses owned by the user
     */
    function getUserVaults(
        address user
    ) external view returns (address[] memory) {
        return userVaults[user];
    }

    /**
     * @notice Get all vaults deployed by this factory
     * @return Array of all vault addresses
     */
    function getAllVaults() external view returns (address[] memory) {
        return vaultsArray;
    }

    /**
     * @notice Get total number of vaults deployed
     * @return Total vault count
     */
    function getVaultCount() external view returns (uint256) {
        return vaultsArray.length;
    }

    /**
     * @notice Check if an address is a valid vault from this factory
     * @param vault Address to check
     * @return True if address is a vault deployed by this factory
     */
    function isValidVault(address vault) external view returns (bool) {
        return isVault[vault];
    }

    /**
     * @notice Get number of vaults owned by a user
     * @param user User address
     * @return Number of vaults
     */
    function getUserVaultCount(address user) external view returns (uint256) {
        return userVaults[user].length;
    }
}
