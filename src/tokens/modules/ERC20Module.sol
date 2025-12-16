// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

import "./AccessControlModule.sol";
import "./EnforcementModule.sol";
import "./PauseModule.sol";

import {OFT} from "@layerzerolabs/oft-evm/contracts/OFT.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

abstract contract ERC20Module is
    OFT,
    AccessControlModule,
    PauseModule,
    EnforcementModule
{
    constructor(
        string memory _name,
        string memory _symbol,
        address _lzEndpoint,
        address _delegate
    ) OFT(_name, _symbol, _lzEndpoint, _delegate) Ownable(_delegate) {}

    function mint(address to, uint256 value) public onlyRole(MINTER_ROLE) {
        _mint(to, value);
    }

    function burn(address from, uint256 value) internal onlyRole(BURNER_ROLE) {
        _burn(from, value);
    }

    function transfer(
        address to,
        uint256 value
    ) public override returns (bool) {
        require(!paused(), "The token's contract is paused");
        require(!frozen(to), "The recipient address is frozen");

        address owner = _msgSender();
        _transfer(owner, to, value);
        return true;
    }

    function transferFrom(
        address from,
        address to,
        uint256 value
    ) public override returns (bool) {
        require(!paused(), "The token's contract is paused");
        require(!frozen(to), "The recipient address is frozen");
        require(!frozen(from), "The sender address is frozen");

        address spender = _msgSender();
        _spendAllowance(from, spender, value);
        _transfer(from, to, value);
        return true;
    }
}
