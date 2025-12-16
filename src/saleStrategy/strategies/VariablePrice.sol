//SPDX-License-Identifier: MPL-2.0

pragma solidity ^0.8.22;

import "@openzeppelin/contracts/utils/Context.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/interfaces/AggregatorV3Interface.sol";
import "../../interfaces/IFutureToken.sol";
import "../../interfaces/IUniswapV2Swapper.sol";

contract SaleStrategyVariablePrice is
    Context,
    Ownable,
    Pausable,
    ReentrancyGuard
{
    using SafeERC20 for IERC20;

    // AccessControl
    address public immutable saleFactory;

    // Pricing
    AggregatorV3Interface internal commodityDataFeed;
    // Chainlink commodity price feed address
    address public commodityPFAddress;
    uint256 public commodityPFDecimals;

    // commodityMultiplicator
    // 18 decimals
    // To go from the commodity price to the token price
    // for Gold: troy ounce => gram = 0.03215074657 = 1 / 31.103477
    // If no conversion needed (eg: feed price is in troy ounce and token price is also in troy ounce), should be 1e18 (1000000000000000000)
    uint256 public commodityMultiplicator;
    uint256 public discountMultiplicator; // 1e18

    // uint public strategyType = 2; // Define the type of sale strategy, 1 = Fixed Price / 2 = variable price
    address public payee; // the address receiving the sales proceed
    address public tokenAddress;
    bool public active;
    string public name;
    string public description;
    uint256 public startDate;
    uint256 public endDate;
    uint256 public softCapInUSD; // 10**18
    uint256 public hardCapInUSD; // 10**18
    uint256 public totalValueSoldInUSD;
    uint256 public bufferTotalValueInUSD; // represent sales made outside this smart-contracts. Is used for caps calculations
    uint256 public minTicket; // minimum amount to invest per transaction

    // Currencies
    string[] public offchainSettlementCurrenciesArray;

    struct SaleSettings {
        address payee;
        address tokenAddress;
        IUniswapV2Swapper uniswapV2Swapper;
        bool active;
        string name;
        string description;
        uint256 startDate;
        uint256 endDate;
        uint256 softCapInUSD;
        uint256 hardCapInUSD;
        uint256 minTicket;
        string[] offchainSettlementCurrencies;
        SettlementCurrency[] onchainSettlementCurrencies;
        uint256 discount;
        address commodityPFAddress;
        uint256 commodityPFDecimals;
        uint256 commodityMultiplicator;
    }

    struct SettlementCurrency {
        bool active;
        address sourceCurrency;
        uint8 sourceCurrencyDecimals;
        address priceFeedAddress;
        uint8 priceFeedDecimals;
        address destinationCurrency;
        uint8 destinationCurrencyDecimals;
    }

    mapping(address => SettlementCurrency)
        public onchainSettlementCurrenciesMapping;
    SettlementCurrency[] public onchainSettlementCurrenciesArray;

    IUniswapV2Swapper public uniswapV2Swapper;

    /* Events */
    event SetSaleStrategySettings(address indexed from);

    event NewSale(
        address indexed recipient,
        SettlementCurrency sourceCurrency,
        uint256 amountIn,
        uint256 amountOut,
        uint256 quotePricePerToken,
        uint256 finalPricePerToken,
        int256 maxSlippage,
        int256 effectiveSlippage
    );

    event UpdatedBuffer(
        address indexed from,
        uint256 newBuffer,
        uint256 oldBuffer
    );

    constructor(
        address _originalDeployer,
        address _tokenAddress
    ) Ownable(_originalDeployer) {
        saleFactory = _msgSender();
        tokenAddress = _tokenAddress;
    }

    function setSaleStrategySettings(
        SaleSettings calldata s
    ) external onlyOwner {
        payee = s.payee;
        tokenAddress = s.tokenAddress;
        uniswapV2Swapper = s.uniswapV2Swapper;
        active = s.active;
        name = s.name;
        description = s.description;
        startDate = s.startDate;
        endDate = s.endDate;
        softCapInUSD = s.softCapInUSD;
        hardCapInUSD = s.hardCapInUSD;
        minTicket = s.minTicket;
        discountMultiplicator = s.discount;
        commodityPFDecimals = s.commodityPFDecimals;
        commodityPFAddress = s.commodityPFAddress;

        commodityDataFeed = AggregatorV3Interface(commodityPFAddress);

        commodityMultiplicator = s.commodityMultiplicator;

        offchainSettlementCurrenciesArray = s.offchainSettlementCurrencies;

        populateOnchainSettlementCurrencies(s.onchainSettlementCurrencies);

        emit SetSaleStrategySettings(_msgSender());
    }

    /// @notice Create a new sale of tokens
    /// @param _amountIn Amount of source currency to spend (in source currency decimals)
    /// @param _sourceCurrency Address of the currency being spent
    /// @param _quotePricePerToken Expected price per token in source/destination currency
    /// @param _quoteSlippage Maximum acceptable slippage (1e18 based)
    function newSale(
        uint256 _amountIn,
        address _sourceCurrency,
        uint256 _quotePricePerToken,
        int256 _quoteSlippage
    ) external nonReentrant whenNotPaused {
        // Cache commonly used storage variables
        uint256 currentTotalValueSold = totalValueSoldInUSD;
        uint256 currentBufferValue = bufferTotalValueInUSD;

        // CHECKS
        _validateSaleState();

        SettlementCurrency memory currency = onchainSettlementCurrenciesMapping[
            _sourceCurrency
        ];
        _validateCurrencyAndAmount(currency, _amountIn);

        // CALCULATIONS
        (
            uint256 finalAmountIn,
            address finalSourceCurrency,
            uint[] memory swapAmounts
        ) = _handleCurrencySwap(currency, _sourceCurrency, _amountIn);

        (
            uint256 commodityPriceInStable,
            uint256 commodityPriceInUSD,
            uint256 tokensToTransfer,
            uint256 saleValueInUSD
        ) = _calculateSaleAmounts(finalSourceCurrency, finalAmountIn);

        _validateSlippage(
            _quotePricePerToken,
            commodityPriceInStable,
            _quoteSlippage
        );
        _validateSaleLimits(
            saleValueInUSD,
            currentTotalValueSold,
            currentBufferValue
        );

        // EFFECTS
        totalValueSoldInUSD = currentTotalValueSold + saleValueInUSD;

        // INTERACTIONS
        _processCurrencyTransfer(
            currency,
            finalSourceCurrency,
            finalAmountIn,
            swapAmounts.length != 0
        );

        _processTokenIssuance(_msgSender(), tokensToTransfer);

        emit NewSale(
            _msgSender(),
            currency,
            finalAmountIn,
            tokensToTransfer,
            _quotePricePerToken,
            commodityPriceInStable,
            _quoteSlippage,
            getSlippage(_quotePricePerToken, commodityPriceInStable)
        );
    }

    // INTERNAL FUNCTIONS

    function _validateSaleState() internal view {
        require(active, "Sale: not active");
        require(block.timestamp >= startDate, "Sale: not started");
        require(endDate == 0 || block.timestamp <= endDate, "Sale: ended");
    }

    function _validateCurrencyAndAmount(
        SettlementCurrency memory currency,
        uint256 amount
    ) internal pure {
        require(currency.active, "Sale: currency not supported");
        require(amount > 0, "Sale: zero amount");
    }

    function _handleCurrencySwap(
        SettlementCurrency memory currency,
        address sourceCurrency,
        uint256 amountIn
    )
        internal
        returns (
            uint256 finalAmount,
            address finalCurrency,
            uint[] memory swapAmounts
        )
    {
        if (currency.sourceCurrency != currency.destinationCurrency) {
            swapAmounts = uniswapV2Swapper.executeConversion(
                _msgSender(),
                sourceCurrency,
                amountIn
            );
            return (
                swapAmounts[swapAmounts.length - 1],
                currency.destinationCurrency,
                swapAmounts
            );
        }
        return (amountIn, sourceCurrency, new uint[](0));
    }

    function _calculateSaleAmounts(
        address sourceCurrency,
        uint256 amountIn
    )
        internal
        view
        returns (
            uint256 priceInStable,
            uint256 priceInUSD,
            uint256 tokensToTransfer,
            uint256 totalValue
        )
    {
        (priceInStable, priceInUSD) = getCommodityPricesPerToken(
            sourceCurrency
        );

        tokensToTransfer = (amountIn * 1e18) / priceInStable;
        totalValue = (tokensToTransfer * priceInUSD) / 1e18;
    }

    function _validateSlippage(
        uint256 quotedPrice,
        uint256 finalPrice,
        int256 maxSlippage
    ) internal pure {
        int256 effectiveSlippage = getSlippage(quotedPrice, finalPrice);
        require(effectiveSlippage <= maxSlippage, "Sale: excessive slippage");
    }

    function _validateSaleLimits(
        uint256 saleValue,
        uint256 totalSold,
        uint256 bufferValue
    ) internal view {
        require(saleValue >= minTicket, "Sale: below minimum");
        require(
            totalSold + bufferValue + saleValue <= hardCapInUSD,
            "Sale: exceeds hard cap"
        );
    }

    function _processCurrencyTransfer(
        SettlementCurrency memory currency,
        address sourceCurrency,
        uint256 amount,
        bool isSwapped
    ) internal {
        if (isSwapped) {
            IERC20(sourceCurrency).safeTransfer(payee, amount);
        } else {
            IERC20(sourceCurrency).safeTransferFrom(
                _msgSender(),
                payee,
                amount
            );
        }
    }

    function _processTokenIssuance(address recipient, uint256 amount) internal {
        IFutureToken(tokenAddress).newTokensIssuance(recipient, amount);
    }

    function populateOnchainSettlementCurrencies(
        SettlementCurrency[] memory _onchainSettlementCurrenciesArray
    ) internal {
        // If any, disable all onchain settlement currencies
        if (onchainSettlementCurrenciesArray.length > 0) {
            for (uint i = 0; i < onchainSettlementCurrenciesArray.length; i++) {
                onchainSettlementCurrenciesMapping[
                    onchainSettlementCurrenciesArray[i].sourceCurrency
                ].active = false;
            }
            delete onchainSettlementCurrenciesArray;
        }

        // if there are new ones, repopulate the mapping
        if (_onchainSettlementCurrenciesArray.length > 0) {
            for (
                uint i = 0;
                i < _onchainSettlementCurrenciesArray.length;
                i++
            ) {
                onchainSettlementCurrenciesMapping[
                    _onchainSettlementCurrenciesArray[i].sourceCurrency
                ] = _onchainSettlementCurrenciesArray[i];
            }
            onchainSettlementCurrenciesArray = _onchainSettlementCurrenciesArray;
        }
    }

    function updateBuffer(uint256 _newAmount) external onlyOwner {
        uint256 oldBuffer = bufferTotalValueInUSD;
        bufferTotalValueInUSD = _newAmount;

        emit UpdatedBuffer(_msgSender(), bufferTotalValueInUSD, oldBuffer);
    }

    function getOnchainSettlementCurrencies()
        external
        view
        returns (SettlementCurrency[] memory)
    {
        return onchainSettlementCurrenciesArray;
    }

    function getOffchainSettlementCurrencies()
        external
        view
        returns (string[] memory)
    {
        return offchainSettlementCurrenciesArray;
    }

    function getCommodityPricesPerToken(
        address _sourceCurrency
    )
        public
        view
        returns (
            uint256 commodityPriceInStablePerToken,
            uint256 commodityPriceInUSDPerToken
        )
    {
        // Fetch the commmodity price through Chainlink
        // Commodity price is 10**(commodityPFDecimals)
        uint256 commoditySpotPriceInWei = getChainlinkCommodityPriceInWei();

        // as (commodityMultiplicator) is 1e18, divide the product by 1e18 (from 1e36)
        uint256 usdPricePerTokenInWei = (commoditySpotPriceInWei *
            commodityMultiplicator) / 10 ** 18;

        // Fetch the currency price through Chainlink
        // Commodity price is 10**(onchainSettlementCurrenciesMapping[_sourceCurrency].priceFeedAddress)
        uint256 currencySpotPriceInWei = getChainlinkCurrencyPriceInWei(
            _sourceCurrency
        );

        uint256 discountedUsdPricePerTokenInWei = (usdPricePerTokenInWei *
            discountMultiplicator) / 10 ** 18;

        // as (currencySpotPriceInWei) is 1e18, divide the product by 1e18 (from 1e36)
        // then divide by 10**(18-onchainSettlementCurrenciesMapping[_sourceCurrency].decimals) to get the amount of stablecoin with its proper number of decimals
        uint256 stablePricePerTokenInStableDecimals = ((discountedUsdPricePerTokenInWei *
                10 ** 18) / currencySpotPriceInWei) /
                10 **
                    (18 -
                        onchainSettlementCurrenciesMapping[_sourceCurrency]
                            .destinationCurrencyDecimals);

        // Return the token price in the selected stablecoin (currency) adjusted for the delta between USD and the stablecoin (USD pegged)
        return (
            stablePricePerTokenInStableDecimals,
            discountedUsdPricePerTokenInWei
        );
    }

    function getChainlinkCommodityPriceInWei() public view returns (uint256) {
        (
            ,
            /* uint80 roundID */ int answer /*uint startedAt*/ /*uint timeStamp*/ /*uint80 answeredInRound*/,
            ,
            ,

        ) = commodityDataFeed.latestRoundData();

        // Get it to 1e18
        uint256 commoditySpotPriceInWei = uint256(answer) *
            10 ** (18 - commodityPFDecimals);

        return commoditySpotPriceInWei;
    }

    function getChainlinkCurrencyPriceInWei(
        address _sourceCurrency
    ) public view returns (uint256) {
        AggregatorV3Interface currencyDataFeed = AggregatorV3Interface(
            onchainSettlementCurrenciesMapping[_sourceCurrency].priceFeedAddress
        );

        (
            ,
            /* uint80 roundID */ int answer /*uint startedAt*/ /*uint timeStamp*/ /*uint80 answeredInRound*/,
            ,
            ,

        ) = currencyDataFeed.latestRoundData();

        // Get it to 1e18
        uint256 currencySpotPriceInWei = uint256(answer) *
            10 **
                (18 -
                    onchainSettlementCurrenciesMapping[_sourceCurrency]
                        .priceFeedDecimals);

        return currencySpotPriceInWei;
    }

    function getQuote(
        address _sourceCurrency,
        uint256 _amountIn, // 10**18 The amount of source currency to be spent by the buyer // will quote the swapper if needed
        uint256 _amountOut // 10**18 The amount of gold token for the buyer to receive in exchange
    )
        public
        view
        returns (
            SettlementCurrency memory,
            uint256,
            uint256,
            uint256,
            uint256,
            uint256
        )
    {
        SettlementCurrency memory currency = onchainSettlementCurrenciesMapping[
            _sourceCurrency
        ];

        (
            uint256 commodityPriceInStablePerToken /* uint256 commodityPriceInUSDPerToken */,

        ) = getCommodityPricesPerToken(currency.destinationCurrency);

        if (_amountOut > 0) {
            uint256 amountInNeeded = (_amountOut *
                commodityPriceInStablePerToken) / 10 ** 18;

            if (currency.sourceCurrency != currency.destinationCurrency) {
                (
                    uint256 amountInToSwap /* uint256 amountOutFromSwap */,

                ) = getSwappedAmounts(
                        currency.sourceCurrency,
                        0,
                        amountInNeeded
                    );

                amountInNeeded = amountInToSwap;
            }

            return (
                currency,
                getChainlinkCurrencyPriceInWei(currency.destinationCurrency),
                getChainlinkCommodityPriceInWei(),
                discountMultiplicator,
                commodityMultiplicator,
                amountInNeeded
            );
        } else if (_amountIn > 0) {
            if (currency.sourceCurrency != currency.destinationCurrency) {
                (
                    ,
                    /* uint256 amountInToSwap */ uint256 amountOutFromSwap
                ) = getSwappedAmounts(currency.sourceCurrency, _amountIn, 0);

                _amountIn = amountOutFromSwap * 10 ** 18;
            }

            return (
                currency,
                getChainlinkCurrencyPriceInWei(currency.destinationCurrency),
                getChainlinkCommodityPriceInWei(),
                discountMultiplicator,
                commodityMultiplicator,
                _amountIn / commodityPriceInStablePerToken
            );
        } else {
            return (
                currency,
                getChainlinkCurrencyPriceInWei(currency.destinationCurrency),
                getChainlinkCommodityPriceInWei(),
                discountMultiplicator,
                commodityMultiplicator,
                0
            );
        }
    }

    function getSwappedAmounts(
        address _sourceCurrency,
        uint256 _amountIn,
        uint256 _amountOut
    ) public view returns (uint256, uint256) {
        return
            uniswapV2Swapper.getQuote(_sourceCurrency, _amountIn, _amountOut);
    }

    function getSlippage(
        uint256 _quotePricePerToken,
        uint256 _finalPricePerToken
    ) public pure returns (int256) {
        int256 quotePricePerToken = int256(_quotePricePerToken);
        int256 finalPricePerToken = int256(_finalPricePerToken);

        return
            (finalPricePerToken * 10 ** 18 - quotePricePerToken * 10 ** 18) /
            quotePricePerToken;
    }

    /**
     * @dev Pauses all token transfers.
     *
     * See {ERC20Pausable} and {Pausable-_pause}.
     *
     * Requirements:
     *
     * - the caller must have the `PAUSER_ROLE`.
     */
    function pause() public onlyOwner {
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
    function unpause() public onlyOwner {
        _unpause();
    }
}
