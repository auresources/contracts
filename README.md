# AuResources DeFi Protocol

A comprehensive decentralized finance protocol built on Ethereum-compatible chains featuring collateralized stablecoins, tokenized futures, and cross-chain capabilities.

## Overview

AuResources is a DeFi protocol that enables users to:
- Borrow AuUSD stablecoin against ERC20 collateral
- Trade tokenized future contracts with maturity dates
- Convert future tokens to spot tokens
- Participate in variable price token sales
- Transfer tokens across multiple chains via LayerZero

## Architecture

### Core Components

#### 1. **Tokens**
- **AuUSD (AUUSD_TOKEN.sol)**: Collateral-backed stablecoin
  - Mintable/burnable by authorized vaults
  - LayerZero OFT for cross-chain transfers
  - Role-based access control
  - Pausable for emergency situations

- **Future Token (FUTURE_TOKEN.sol)**: Tokenized futures with maturity dates
  - Configurable maturity timestamps
  - Convertible to spot tokens
  - Bulk issuance capabilities
  - Cross-chain enabled

- **Spot Token (SPOT_TOKEN.sol)**: Underlying asset tokens
  - Convertible from future tokens
  - Standard ERC20 with OFT extensions

#### 2. **Vault System (V2)**
- **Vault (VaultV2.sol)**: Enhanced collateralized debt positions
  - Multi-collateral support
  - Interest accrual with precision tracking
  - Liquidation mechanism
  - Emergency pause functionality
  - Reentrancy protection
  - Improved security over V1

- **VaultFactory**: Deploys individual user vaults
- **VaultBeacon**: Centralized protocol parameters and oracle integration

#### 3. **Liquidation Engine**
- **POLR**: Protocol of Last Resort
  - Liquidates undercollateralized positions
  - Covers bad debt
  - Protects protocol solvency

#### 4. **Price Feeds**
- Chainlink-compliant oracle adapters for asset pricing
- Integration with multiple oracle providers (Chainlink, Pyth, RedStone)

#### 5. **Sale Strategy System**
- **SaleStrategyFactory**: Deploys token sale contracts
- **VariablePrice**: Dynamic pricing strategies
- **UniswapV2Swapper**: DEX integration for conversions

## Tech Stack

- **Solidity**: ^0.8.22
- **Foundry**: Primary development framework
- **Hardhat**: Alternative tooling
- **OpenZeppelin**: Security-audited contract libraries
- **LayerZero V2**: Cross-chain messaging
- **Chainlink/Pyth/RedStone**: Price oracles
- **Uniswap V2**: DEX integration

## Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation)
- [Node.js](https://nodejs.org/) >= 18.16.0
- [pnpm](https://pnpm.io/) or npm

## Installation

```bash
# Clone the repository
git clone <repository-url>
cd contracts

# Install dependencies
pnpm install

# Install Foundry dependencies
forge install
```

## Configuration

1. Create a `.env` file in the root directory
2. Add required environment variables:
   ```bash
   TENDERLY_RPC=<your-tenderly-rpc-url>
   POLYGON_RPC=<your-polygon-rpc-url>
   PRIVATE_KEY=<deployment-private-key>
   TENDERLY_ACCESS_TOKEN=<tenderly-token>
   TENDERLY_VERIFIER_URL=<tenderly-verifier-url>
   POLYGON_FORK_RPC=<polygon-fork-rpc-url>
   ```

**Important**: Never commit `.env` files or private keys to version control.

## Development

### Build

```bash
# Foundry build
forge build

# Or using npm scripts
pnpm compile
```

### Testing

```bash
# Run Foundry tests
forge test

# Run with verbosity
forge test -vvv

# Run specific test
forge test --match-test testBorrow

# Run Hardhat tests
pnpm test:hardhat
```

### Linting

```bash
# Lint all
pnpm lint

# Lint and fix
pnpm lint:fix
```

## Deployment

### Local Deployment

```bash
# Start local Anvil node
anvil

# Deploy to local network (in another terminal)
forge script script/deployment/<deployment-script>.s.sol \
  --rpc-url localhost \
  --broadcast
```

### Testnet/Mainnet Deployment

```bash
# Deploy to specific network
forge script script/deployment/<deployment-script>.s.sol \
  --rpc-url $NETWORK_RPC \
  --private-key $PRIVATE_KEY \
  --broadcast \
  --verify
```

## Project Structure

```
contracts/
├── src/
│   ├── tokens/              # Token implementations
│   │   ├── AUUSD_TOKEN.sol
│   │   ├── FUTURE_TOKEN.sol
│   │   ├── SPOT_TOKEN.sol
│   │   └── modules/         # Shared token modules
│   ├── liquidityEngine/
│   │   ├── vault/           # Vault system
│   │   ├── beacons/         # Protocol beacons
│   │   └── liquidation/     # Liquidation engine
│   ├── saleStrategy/        # Token sale mechanisms
│   │   ├── converter/       # DEX integration
│   │   ├── libraries/       # Sale strategy utilities
│   │   ├── strategies/      # Pricing strategies
│   │   └── SaleStrategyFactory.sol
│   ├── priceFeed/           # Oracle adapters
│   ├── interfaces/          # Contract interfaces
│   └── common/              # Shared utilities
├── foundry.toml            # Foundry configuration
└── package.json            # Node dependencies
```

## Key Features

### Security Features
- Role-based access control (OpenZeppelin AccessControl)
- Reentrancy protection
- Pausable emergency stops
- Multi-signature admin controls
- Safe math (Solidity 0.8+)

### Vault Features
- Multi-collateral support
- Interest accrual with high precision
- Over-collateralization requirements
- Automated liquidation
- Global and per-vault pause mechanisms

### Cross-Chain Features
- LayerZero OFT (Omnichain Fungible Token) standard
- Secure cross-chain token transfers
- Multi-chain deployment support

### Oracle Integration
- Multiple oracle sources (Chainlink, Pyth, RedStone)
- Fallback mechanisms
- Customizable price feeds

## Smart Contract Roles

### Global Roles
- `DEFAULT_ADMIN_ROLE`: Protocol administrator
- `SETTINGS_ROLE`: Configuration management
- `PAUSER_ROLE`: Emergency pause authority

### Token-Specific Roles
- `MINTER_ROLE`: Token issuance authority
- `VAULT_ROLE`: Vault operations
- `SPOT_TOKEN_ROLE`: Spot token conversion

## Testing

The protocol includes comprehensive test coverage for:
- Individual contract functionality
- System-wide interactions
- Edge cases and error conditions
- Gas optimization validation

Run tests with various verbosity levels to see detailed execution:
```bash
forge test -vvvv  # Maximum verbosity with stack traces
```

## Gas Optimization

- Uses Solidity's `via_ir` optimizer
- 200 optimizer runs configured
- Efficient storage patterns
- Minimal external calls
- Batch operations where possible

## Compiler Configuration

The project uses:
- Solidity compiler ^0.8.22
- Via IR compilation for better optimization
- Multiple remappings for clean imports

See `foundry.toml` for complete configuration.

## Audit Status

**Important**: Before deploying to production, ensure comprehensive security audits are completed. This is critical for DeFi protocols handling user funds.

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## License

- VaultV2.sol: MPL-2.0
- Other contracts: Check individual file headers

## Security Considerations

### Deployment Best Practices
- Always test deployments on testnet first
- Use multi-signature wallets for admin roles
- Monitor liquidation health factors
- Implement gradual parameter changes
- Set up emergency pause mechanisms
- Regular security audits recommended

### Operational Security
- Rotate API keys regularly
- Use hardware wallets for production deployments
- Implement timelock for critical operations
- Monitor on-chain events continuously

## Support & Documentation

For detailed documentation on specific components:
- **Vault System**: Check contracts in `src/liquidityEngine/vault/`
- **Token Standards**: See `src/tokens/`
- **Oracle Integration**: Review `src/priceFeed/`
- **LayerZero Setup**: Configure in `layerzero.config.ts`

## Monitoring & Maintenance

### Important Events to Monitor
- `Liquidated`: Track vault liquidations
- `Borrowed`/`Repaid`: Monitor debt positions
- `InterestAccrued`: Track interest accumulation
- Cross-chain transfers via LayerZero

### Recommended Dashboards
- Total debt vs. total collateral ratio
- Interest rates and accrual metrics
- Liquidation queue health
- Oracle price feed freshness
- Cross-chain message delivery status

## Resources

- [Foundry Book](https://book.getfoundry.sh/)
- [LayerZero Documentation](https://docs.layerzero.network/)
- [OpenZeppelin Contracts](https://docs.openzeppelin.com/contracts/)
- [Chainlink Price Feeds](https://docs.chain.link/data-feeds)
- [Hardhat Documentation](https://hardhat.org/docs)

## Troubleshooting

### Common Issues

**Build Errors**
```bash
# Clean and rebuild
forge clean
forge build
```

**Dependency Issues**
```bash
# Reinstall dependencies
rm -rf node_modules lib
pnpm install
forge install
```

**Gas Estimation Failures**
- Increase gas limit in configuration
- Check RPC endpoint rate limits
- Verify sufficient funds for gas

**RPC Connection Issues**
- Verify environment variables are set
- Check RPC endpoint availability
- Ensure network connectivity

### Getting Help

If you encounter issues:
1. Check existing GitHub issues
2. Review the Foundry documentation
3. Verify your environment configuration
4. Ensure all dependencies are up to date

## Development Roadmap

This is an actively developed protocol. Check the repository for:
- Feature requests
- Planned improvements
- Known issues
- Upcoming audits

## Network Support

The protocol is designed to work on:
- Ethereum Mainnet
- Polygon
- Other EVM-compatible chains

Configure appropriate RPC endpoints in your `.env` file for each network.
