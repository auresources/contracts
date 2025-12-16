// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

import "./AccessControlModule.sol";

import { Pausable } from "@openzeppelin/contracts/utils/Pausable.sol";

abstract contract PauseModule is Pausable, AccessControlModule {
  /**
   * @dev Pauses all token transfers.
   *
   * See {ERC20Pausable} and {Pausable-_pause}.
   *
   * Requirements:
   *
   * - the caller must have the `PAUSER_ROLE`.
   */
  function pause() public onlyRole(PAUSER_ROLE) {
      _pause();
  }

  /**
   * @dev Unpauses all token transfers.
   *
   * See {ERC20Pausable} and {Pausable-_unpause}.
   *
   * Requirements:
   *
   * - the caller must have the `PAUSER_ROLE`.
   */
  function unpause() public onlyRole(PAUSER_ROLE) {
      _unpause();
  }

}