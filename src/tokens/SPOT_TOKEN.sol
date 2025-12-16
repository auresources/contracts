// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/utils/Context.sol";

import "./modules/ERC20Module.sol";
import "./modules/AccessControlModule.sol";
import "./modules/PauseModule.sol";
import "./modules/EnforcementModule.sol";

import "../interfaces/IFutureToken.sol";

contract SPOT_TOKEN is ERC20Module {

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

  mapping(address => bool) public _ActiveFutureTokens;
  address[] public _AllFutureTokens;
  string public image;
  string public information;

  /* Events */
  event AddedFutureTokenContract(
    address indexed from,
    address FutureTokenContract
  );

  event RemovedFutureTokenContract(
    address indexed from,
    address FutureTokenContract
  );

  event ConvertedFutureTokenToSpotToken(
    address indexed FutureTokenContract,
    address from,
    uint256 amount
  );

  event UpdatedImage(
    address indexed from,
    string oldImage,
    string newImage
  );

  event UpdatedInformation(
    address indexed from,
    string oldInformation,
    string newInformation
  );


  /**
   * @notice Add a FutureToken contract to the list of active contracts
   * @dev Set `FutureTokenContract` address in the `_ActiveFutureTokens` mapping to `true`
   *
   * Requirements:
   * - Can only be called by `FUTURE_TOKENS_ROLE`
   * - `_ActiveFutureTokens[FutureTokenContract]` must be false   
   *
   * Events:
   * - Emits a `AddedFutureTokencontract` event
   *
   * @param   FutureTokenContract The address of the FutureToken contract to be added
   */
  function addFutureTokenContract(address FutureTokenContract) external onlyRole(FUTURE_TOKENS_ROLE) {
    require(!_ActiveFutureTokens[FutureTokenContract], "This FutureToken contract is already registered");
    _ActiveFutureTokens[FutureTokenContract] = true;
    _AllFutureTokens.push(FutureTokenContract);

    emit AddedFutureTokenContract(
        _msgSender(),
        FutureTokenContract
    );
  }

  /**
   * @notice  Removes a FutureToken contract from the list of active contracts.
   * @dev     Set `_FutureTokenContract` address in the `_ActiveFutureTokens` mapping to `false`
   *
   * Requirements:
   * - Can only be called by `FUTURE_TOKENS_ROLE`
   * - `ActiveFutureTokens[_FutureTokenContract]` must be false   
   *
   * Events:
   * - Emits a `RemovedFutureTokenContract` event
   *
   * @param   FutureTokenContract The address of the FutureToken contract to be removed
   */
  function removeFutureTokenContract(address FutureTokenContract) external onlyRole(FUTURE_TOKENS_ROLE) {
      require(_ActiveFutureTokens[FutureTokenContract], "This FutureToken contract is not registered");

      _ActiveFutureTokens[FutureTokenContract] = false;

      emit RemovedFutureTokenContract(
          _msgSender(),
          FutureTokenContract
      );
      
  }

  /**
  * @notice Converts a certain amount of FutureToken tokens into SpotToken tokens.
  * @dev Converts `amount` of `FutureTokenContract` tokens into SpotToken tokens
  *
  * Requirements:
  * - `FutureTokenContract` must be registered in `_ActiveFutureTokens`
  * - `FutureTokenContract`'s `maturityDate` must be greater than `block.timestamp`
  *
  * Events:
  * - Emits a `ConvertedFutureTokenToSpotToken` event
  *
  * @param FutureTokenContract The Address of the FutureToken contract to convert tokens from
  * @param amount The Amount of FutureToken tokens to convert
  */
  function convertFutureTokenToSpotToken(
      address FutureTokenContract, 
      uint256 amount
  ) 
      external 
  {
      require(_ActiveFutureTokens[FutureTokenContract], "This FutureToken contract is not valid");
      IFutureToken FutureToken = IFutureToken(FutureTokenContract);

      // Check if the FutureToken contract is mature
      require(block.timestamp >= FutureToken.maturityDate(), "This FutureToken contract is not mature yet");

      // Transfer the requiered amount of FutureToken from the sender balance to the SpotToken contract
      // The FutureToken's transfer() function will take care of checking the wallet's balance and the wallet's state (frozen)
      bool transferSuccess;
      transferSuccess = FutureToken.transferFrom(
          _msgSender(), 
          address(this), 
          amount
      );
      require(transferSuccess, "Couldn't transfer your Future tokens");
      // If the transfer is successful, burn the FutureToken received
      // Require the SpotToken contract to have SPOT_TOKEN_ROLE of the FutureToken contract
      bool burnSuccess;
      burnSuccess = FutureToken.burnConvertedFutureToken(_msgSender(), amount);
      require(burnSuccess, "Couldn't burn the transfered Future tokens");

      // if the burning is successful, mint new SpotToken to the sender
      _mint(_msgSender(), amount);
      
      emit ConvertedFutureTokenToSpotToken(
        FutureTokenContract,
        _msgSender(),
        amount
      );  
  }

  /**
   * Update the token image url
   * @notice The image will be changed even if the new value is the same as the current one
   */
  function updateImage(string memory _image) public onlyRole(SETTINGS_ROLE) {
    string memory oldImage = image;
    image = _image;

    emit UpdatedImage(
      _msgSender(),
      oldImage,
      _image
    );
  }

  /**
   * Update the token information
   * @notice The information will be changed even if the new value is the same as the current one
   */
  function updateInformation(string memory _information) public onlyRole(SETTINGS_ROLE) {
    string memory oldInformation = information;
    information = _information;

    emit UpdatedInformation(
      _msgSender(),
      oldInformation,
      _information
    );
  }

}