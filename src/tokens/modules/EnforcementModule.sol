// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

import "./AccessControlModule.sol";

abstract contract EnforcementModule is AccessControlModule {

  mapping(address => bool) private _frozen;

  /**
   * @notice Emitted when an address is frozen.
   */
  event Freeze(
      address indexed enforcer,
      address indexed owner,
      string indexed reasonIndexed,
      string reason
  );

  /**
   * @notice Emitted when an address is unfrozen.
   */
  event Unfreeze(
      address indexed enforcer,
      address indexed owner,
      string indexed reasonIndexed,
      string reason
  );

  /**
   * @dev Returns true if the account is frozen, and false otherwise.
   */
  function frozen(address account) public view returns (bool) {
    return _frozen[account];
  } 

  /**
   * @dev Freezes an address.
   * @param account the account to freeze
   * @param reason indicate why the account was frozen.
   *
   */
  function _freeze(
    address account,
    string memory reason
  ) internal returns (bool) {
    if (_frozen[account]) return false;
    _frozen[account] = true;
    emit Freeze(msg.sender, account, reason, reason);
    return true;
  }

  /**
   * @dev Unfreezes an address.
   * @param account the account to unfreeze
   * @param reason indicate why the account was unfrozen.
   */
  function _unfreeze(
    address account,
    string memory reason
  ) internal returns (bool) {
    if (!_frozen[account]) return false;
    _frozen[account] = false;
    emit Unfreeze(msg.sender, account, reason, reason);

    return true;
  }

    /**
   * @notice Freezes an address.
   * @param account the account to freeze
   * @param reason indicate why the account was frozen.
   */
  function freeze(
    address account,
    string memory reason
  ) public onlyRole(ENFORCER_ROLE) returns (bool) {
    return _freeze(account, reason);
  }

  /**
   * @notice Unfreezes an address.
   * @param account the account to unfreeze
   * @param reason indicate why the account was unfrozen.
   *
   *
   */
  function unfreeze(
    address account,
    string memory reason
  ) public onlyRole(ENFORCER_ROLE) returns (bool) {
    return _unfreeze(account, reason);
  }


}