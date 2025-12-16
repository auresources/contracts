//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/utils/Context.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

contract ChainlinkCompliantManualPriceFeed is Context, AccessControl {
    int256 public currentPrice;
    uint80 public currentRound;
    uint256 public priceUpdatedAt;

    // Can update the current price
    bytes32 public constant PRICE_FEED_ROLE = keccak256("PRICE_FEED_ROLE"); // 0xda2b0f370bd2974923a71e73c465a6368d3708f6b738cc46b9a1ac650e1de010

    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, _msgSender());
        _grantRole(PRICE_FEED_ROLE, _msgSender());
    }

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

    function decimals() public pure returns (uint8) {
        return 8;
    }

    function description() public pure returns (string memory) {
        return "XAU / USD";
    }

    function updatePrice(int256 newPrice) public onlyRole(PRICE_FEED_ROLE) {
        currentRound++;
        priceUpdatedAt = block.timestamp;
        currentPrice = newPrice;
    }

    function latestRoundData()
        public
        view
        returns (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        )
    {
        return (currentRound, currentPrice, 0, priceUpdatedAt, currentRound);
    }
}
