//SPDX-License-Identifier: MPL-2.0
pragma solidity ^0.8.22;

contract ChainlinkCompliantManualPriceFeed {
    int256 public currentPrice;
    uint80 public currentRound;
    uint256 public priceUpdatedAt;

    constructor() {}

    function decimals() public pure returns (uint8) {
        return 8;
    }

    function description() public pure returns (string memory) {
        return "XAU / USD";
    }

    function updatePrice(int256 newPrice) public {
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
