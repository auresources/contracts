// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

import "./modules/ERC20Module.sol";
import "./modules/AccessControlModule.sol";
import "./modules/PauseModule.sol";
import "./modules/EnforcementModule.sol";

contract FUTURE_TOKEN is ERC20Module {
    constructor(
        string memory _name,
        string memory _symbol,
        string memory _image,
        string memory _information,
        address _spotTokenAddress,
        uint256 _maturityDate,
        address _lzEndpoint,
        address _delegate
    ) ERC20Module(_name, _symbol, _lzEndpoint, _delegate) {
        _grantRole(DEFAULT_ADMIN_ROLE, _msgSender());
        image = _image;
        information = _information;
        spotTokenAddress = _spotTokenAddress;
        maturityDate = _maturityDate;
    }

    address public spotTokenAddress;
    uint256 public maturityDate;
    string public image;
    string public information;

    /* Events */
    event NewMaturityDate(
        uint256 indexed newMaturityDateIndexed,
        uint256 newMaturityDate
    );

    event NewIssuance(address indexed to, uint256 amount);

    event BurnedConvertedFutureToken(address indexed from, uint256 amount);

    event SetSpotTokenContract(address indexed from, address SpotTokenContract);

    event UpdatedImage(address indexed from, string oldImage, string newImage);

    event UpdatedInformation(
        address indexed from,
        string oldInformation,
        string newInformation
    );

    /**
     * @notice  Set a new maturity date for this FutureToken contract
     * @dev     Set `newMaturityDate` as new value for `maturityDate` for this FutureToken contract
     *
     * Requirements:
     *
     * - Can only be called by `FUTURES_ROLE`
     * - Must be a unix timestamp
     * - `newMaturityDate` must be different than `maturityDate`
     *
     * Events:
     *
     * - Emits a `NewMaturityDate` event
     *
     * @param   newMaturityDate  The new maturity date as a Unix timestamp
     */
    function setMaturityDate(
        uint256 newMaturityDate
    ) external onlyRole(SETTINGS_ROLE) {
        require(
            newMaturityDate != maturityDate,
            "New maturity date must be different than the current one"
        );
        maturityDate = newMaturityDate;
        emit NewMaturityDate(newMaturityDate, newMaturityDate);
    }

    /**
     * @notice  Set a new SpotToken contract for this FutureToken contract
     * @dev     Set `newSpotToken` as new value for `SpotToken` for this FutureToken contract
     *
     * Requirements:
     *
     * - Can only be called by `FUTURES_ROLE`
     * - `newFutureToken` can't be `address zero`
     * - `newSpotToken` must be different than `SpotToken`
     *
     * Events:
     *
     * - Emits a `SetSpotTokenContract` event
     *
     * @param   newSpotToken  The address of the new SpotToken contract
     * @return  bool  .
     */
    function setSpotTokenContract(
        address newSpotToken
    ) external onlyRole(SETTINGS_ROLE) returns (bool) {
        require(
            newSpotToken != address(0),
            "The new SpotToken contract can't be address zero"
        );
        require(
            newSpotToken != spotTokenAddress,
            "The new SpotToken contract must be different than the current one"
        );
        spotTokenAddress = newSpotToken;

        emit SetSpotTokenContract(_msgSender(), newSpotToken);

        return true;
    }

    /**
     * @notice  Issue new unlocked tokens to the specified wallet address
     * @dev     Mint `amount` of FutureToken tokens to `to` address and add the details of the issuance (`date` = `0`) to the `_issuances` array
     *
     * Requirements:
     *
     * - Can only be called by `FUTURES_ROLE`
     * - FutureToken contract `flag` value must be equal to `1`
     *
     * Events:
     *
     * - Emits a `NewUnlockedIssuance` event
     *
     * @param   to  Wallet address to send the tokens to
     * @param   amount  Amount of tokens to send to the wallet address
     */
    function newTokensIssuance(
        address to,
        uint256 amount
    ) external onlyRole(MINTER_ROLE) {
        _mint(to, amount);

        emit NewIssuance(to, amount);
    }

    function newTokensBulkIssuance(
        address[] memory to,
        uint256[] memory amount
    ) external onlyRole(MINTER_ROLE) {
        // Check that the 'to' and 'amount' arrays have the same length
        require(
            to.length == amount.length,
            "Addresses and amounts arrays must have the same length"
        );

        for (uint256 i = 0; i < to.length; i++) {
            _mint(to[i], amount[i]);

            emit NewIssuance(to[i], amount[i]);
        }
    }

    /**
     * @notice  Burn FutureToken tokens that has been converted into SpotToken tokens
     * @dev     Burn the specified `_amount` of FutureToken tokens from the `_from` address
     *
     * Requirements:
     *
     * - Can only be called by the `SpotToken` contract address
     *
     * Events:
     *
     * - Emits a `BurnedConvertedFutureToken` event
     *
     * @param   _from  .
     * @param   _amount  .
     * @return  bool  .
     */
    function burnConvertedFutureToken(
        address _from,
        uint256 _amount
    ) external onlyRole(SPOT_TOKEN_ROLE) returns (bool) {
        _burn(spotTokenAddress, _amount);

        emit BurnedConvertedFutureToken(_from, _amount);

        return true;
    }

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
}
