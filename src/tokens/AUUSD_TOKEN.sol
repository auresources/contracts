// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/utils/Context.sol";

import "./modules/ERC20Module.sol";
import "./modules/AccessControlModule.sol";
import "./modules/PauseModule.sol";
import "./modules/EnforcementModule.sol";

import "../interfaces/IFutureToken.sol";

contract AUUSD_TOKEN is ERC20Module {
    constructor(
        string memory _name,
        string memory _symbol,
        string memory _image,
        string memory _information,
        address _lzEndpoint,
        address _delegate
    ) ERC20Module(_name, _symbol, _lzEndpoint, _delegate) {
        _grantRole(DEFAULT_ADMIN_ROLE, _msgSender());
        image = _image;
        information = _information;
    }

    string public image;
    string public information;

    /* Events */
    event NewIssuance(address indexed to, uint256 amount);

    event BurnedRepaidCollateral(
        address indexed vault,
        address from,
        uint256 amount
    );

    event BurnedShortfallCovered(
        address indexed vault,
        address from,
        uint256 amount
    );

    event BurnedLiquidationCovered(
        address indexed vault,
        address from,
        uint256 amount
    );

    event UpdatedImage(address indexed from, string oldImage, string newImage);

    event UpdatedInformation(
        address indexed from,
        string oldInformation,
        string newInformation
    );

    /**
     * Update the token image url
     * @notice The image will be changed even if the new value is the same as the current one
     */
    function updateImage(string memory _image) public onlyRole(SETTINGS_ROLE) {
        string memory oldImage = image;
        image = _image;

        emit UpdatedImage(_msgSender(), oldImage, _image);
    }

    /**
     * Update the token information
     * @notice The information will be changed even if the new value is the same as the current one
     */
    function updateInformation(
        string memory _information
    ) public onlyRole(SETTINGS_ROLE) {
        string memory oldInformation = information;
        information = _information;

        emit UpdatedInformation(_msgSender(), oldInformation, _information);
    }

    function newTokensIssuance(
        address to,
        uint256 amount
    ) external onlyRole(VAULT_ROLE) {
        _mint(to, amount);

        emit NewIssuance(to, amount);
    }

    function burnRepaid(
        address _from,
        uint256 _amount
    ) external onlyRole(VAULT_ROLE) returns (bool) {
        _burn(_from, _amount);

        emit BurnedRepaidCollateral(msg.sender, _from, _amount);

        return true;
    }

    function burnShortfall(
        address _from,
        uint256 _amount
    ) external onlyRole(VAULT_ROLE) returns (bool) {
        _burn(_from, _amount);

        emit BurnedShortfallCovered(msg.sender, _from, _amount);

        return true;
    }

    function burnLiquidation(
        address _from,
        uint256 _amount
    ) external onlyRole(VAULT_ROLE) returns (bool) {
        _burn(_from, _amount);

        emit BurnedLiquidationCovered(msg.sender, _from, _amount);

        return true;
    }
}
