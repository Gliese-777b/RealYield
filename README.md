# RealYield

A tokenized inflation hedge protocol using synthetic assets to track real returns and purchasing power preservation across global markets. Built on the Stacks blockchain using Clarity smart contracts.

## Overview

RealYield enables users to mint synthetic assets backed by collateral while tracking inflation-adjusted yields and preserving purchasing power through basket-based asset tracking. The protocol uses Consumer Price Index (CPI) data to calculate real returns and provides mechanisms for maintaining healthy collateralization ratios through liquidation incentives.

## Features

- **Collateralized Synthetic Assets**: Mint synthetic assets by depositing collateral with a minimum 150% collateralization ratio
- **Inflation Tracking**: Real-time CPI integration for accurate inflation-adjusted return calculations
- **Purchasing Power Preservation**: Track and maintain purchasing power across different market conditions
- **Market Basket Tracking**: Support for multiple asset baskets with customizable weights and pricing
- **Governance Token Rewards**: Earn RealYield governance tokens proportional to collateral deposits
- **Liquidation Mechanism**: Automated liquidation of undercollateralized positions with liquidator rewards
- **Real Yield Scoring**: Calculate and track inflation-adjusted yields for user positions
- **Oracle Integration**: Authorized oracles can update CPI and market basket data
- **Protocol Fees**: 1% fee on synthetic asset minting to support protocol sustainability
- **Position Management**: Add collateral, mint, burn, and withdraw with flexible position management

## Technical Specifications

### Blockchain Platform
- **Network**: Stacks blockchain
- **Language**: Clarity
- **Contract Version**: 1.0.0

### Token Standards
- **Synthetic Assets**: SIP-010 compliant fungible token
- **Governance Token**: SIP-010 compliant fungible token (real-yield-token)

### Key Parameters
- **Minimum Collateralization Ratio**: 150%
- **Liquidation Penalty**: 10%
- **Protocol Fee**: 1%
- **Precision**: 100 (represents 100% for calculations)
- **Initial CPI**: 100 (base index)

### Error Codes
- `u100`: Owner-only operation
- `u101`: Insufficient collateral
- `u102`: Invalid amount
- `u103`: Position not found
- `u104`: Insufficient balance
- `u105`: Oracle not authorized
- `u106`: Invalid ratio
- `u107`: Position undercollateralized
- `u108`: Already initialized
- `u109`: Not initialized

## Installation

### Prerequisites

- Node.js (v18 or higher)
- Clarinet CLI
- Git

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd RealYield
```

2. Install dependencies:
```bash
cd RealYield_contract
npm install
```

3. Run tests:
```bash
npm test
```

4. Run tests with coverage and cost analysis:
```bash
npm run test:report
```

5. Run tests in watch mode:
```bash
npm run test:watch
```

## Usage Examples

### Initialize the Protocol

The contract owner must initialize the protocol before any operations can be performed:

```clarity
(contract-call? .RealYield initialize)
```

### Mint Synthetic Assets

Users can deposit collateral and mint synthetic assets. The protocol requires a minimum 150% collateralization ratio:

```clarity
;; Deposit 1000 units of collateral and mint 600 synthetic assets
;; Collateralization ratio: (1000/600) * 100 = 166.67%
(contract-call? .RealYield mint-synthetic u1000 u600)
```

Returns:
```clarity
{
  minted: u594,           ;; Amount after 1% fee
  fee: u6,                ;; Protocol fee (1% of 600)
  collateral-ratio: u166  ;; Collateralization percentage
}
```

### Add Collateral to Position

Strengthen your position by adding more collateral:

```clarity
(contract-call? .RealYield add-collateral u500)
```

### Burn Synthetic Assets and Withdraw

Burn synthetic assets to reduce debt and withdraw collateral:

```clarity
;; Burn 300 synthetic assets and withdraw 400 collateral
(contract-call? .RealYield burn-synthetic u300 u400)
```

### Update Yield Score

Calculate your inflation-adjusted yield:

```clarity
(contract-call? .RealYield update-yield-score)
```

Returns:
```clarity
{
  nominal-yield: u25,      ;; Nominal yield percentage
  real-yield: u15,         ;; Inflation-adjusted yield
  inflation-rate: u10      ;; Current inflation rate
}
```

### Query Position Details

Check your current position:

```clarity
(contract-call? .RealYield get-position tx-sender)
```

Returns:
```clarity
{
  collateral: u1000,
  synthetic-debt: u600,
  entry-cpi: u100,
  last-update: u12345
}
```

### Check Collateral Ratio

View your current collateralization ratio:

```clarity
(contract-call? .RealYield get-user-collateral-ratio tx-sender)
```

### Calculate Purchasing Power

See how well your position preserves purchasing power:

```clarity
(contract-call? .RealYield calculate-purchasing-power tx-sender)
```

Returns:
```clarity
{
  nominal-value: u1000,
  real-value: u950,
  preservation-ratio: u95,  ;; 95% preservation
  entry-cpi: u100,
  current-cpi: u105
}
```

### View Protocol Statistics

Get overall protocol metrics:

```clarity
(contract-call? .RealYield get-protocol-stats)
```

Returns:
```clarity
{
  total-collateral: u50000,
  total-synthetic: u30000,
  global-ratio: u150,
  current-cpi: u105,
  accumulated-fees: u300,
  protocol-fee-rate: u1
}
```

## Contract Functions Documentation

### Public Functions

#### Initialization

**initialize()**
- Initializes the protocol (owner-only, one-time operation)
- Sets up the contract owner as an authorized oracle
- Must be called before any other operations

#### Position Management

**mint-synthetic(collateral-amount uint, synthetic-amount uint)**
- Deposits collateral and mints synthetic assets
- Charges 1% protocol fee on minted amount
- Mints governance tokens equal to collateral deposited
- Requires minimum 150% collateralization ratio
- Returns: `{minted: uint, fee: uint, collateral-ratio: uint}`

**burn-synthetic(synthetic-amount uint, collateral-to-withdraw uint)**
- Burns synthetic assets to reduce debt
- Withdraws specified amount of collateral
- Maintains minimum collateralization ratio
- Deletes position if debt reaches zero
- Returns: `{burned: uint, withdrawn: uint, new-ratio: uint}`

**add-collateral(amount uint)**
- Adds collateral to existing position
- Improves collateralization ratio
- Mints governance tokens as rewards
- Returns: new total collateral amount

**liquidate-position(target principal)**
- Liquidates undercollateralized positions (below 150%)
- Liquidator must burn synthetic tokens equal to target's debt
- Liquidator receives 10% of collateral as reward
- Removes position from the system
- Returns: `{liquidated: principal, debt-covered: uint, collateral-seized: uint, liquidator-reward: uint}`

#### Oracle Functions

**update-cpi(new-cpi uint)**
- Updates the Consumer Price Index (oracle-only)
- Records timestamp of update
- Used for inflation calculations
- Returns: new CPI value

**update-market-basket(basket-name string-ascii-32, weight uint, price uint)**
- Updates market basket data (oracle-only)
- Tracks different asset baskets with weights
- Records price and update timestamp
- Returns: success boolean

**authorize-oracle(oracle principal)**
- Authorizes a new oracle address (owner-only)
- Grants permission to update CPI and market data
- Returns: success boolean

**revoke-oracle(oracle principal)**
- Revokes oracle authorization (owner-only)
- Removes permission to update data
- Returns: success boolean

#### Yield and Rewards

**update-yield-score()**
- Calculates user's real yield score
- Computes nominal yield and adjusts for inflation
- Stores result in user yield scores map
- Returns: `{nominal-yield: uint, real-yield: uint, inflation-rate: uint}`

#### Administration

**set-collateral-ratio(new-ratio uint)**
- Updates global minimum collateralization ratio (owner-only)
- Must be at least 150%
- Affects all new positions and withdrawals
- Returns: new ratio

**withdraw-fees(amount uint)**
- Withdraws accumulated protocol fees (owner-only)
- Mints governance tokens to owner
- Cannot exceed accumulated fees
- Returns: withdrawn amount

### Read-Only Functions

**get-position(user principal)**
- Returns user's position details
- Shows collateral, debt, entry CPI, and last update

**get-user-collateral-ratio(user principal)**
- Calculates and returns user's current collateralization ratio
- Returns error if position not found

**get-current-cpi()**
- Returns current CPI value and last update timestamp

**get-yield-score(user principal)**
- Returns user's yield score data
- Shows total yield, adjusted yield, and last calculation time

**get-market-basket(basket-name string-ascii-32)**
- Returns market basket data
- Shows weight, last price, and last update

**get-protocol-stats()**
- Returns comprehensive protocol statistics
- Includes total collateral, synthetic supply, ratios, CPI, and fees

**is-oracle(address principal)**
- Checks if an address is an authorized oracle
- Returns boolean

**get-real-value(nominal-value uint, entry-cpi uint)**
- Calculates inflation-adjusted value
- Compares entry CPI to current CPI

**calculate-purchasing-power(user principal)**
- Calculates purchasing power preservation for user
- Returns nominal value, real value, and preservation ratio

**get-balance(account principal)**
- Returns synthetic asset balance for account

**get-governance-balance(account principal)**
- Returns governance token balance for account

**get-total-supply()**
- Returns total supply of synthetic assets

**get-governance-supply()**
- Returns total supply of governance tokens

## Deployment Guide

### Local Development

1. Start Clarinet console:
```bash
clarinet console
```

2. Initialize the protocol:
```clarity
(contract-call? .RealYield initialize)
```

3. Test basic operations in the console

### Testnet Deployment

1. Configure your Clarinet.toml with testnet settings

2. Check contract:
```bash
clarinet check
```

3. Deploy to testnet:
```bash
clarinet deploy --testnet
```

4. Verify deployment and initialize:
```bash
clarinet console --testnet
(contract-call? .RealYield initialize)
```

### Mainnet Deployment

1. Audit the contract thoroughly

2. Configure mainnet deployment parameters in Clarinet.toml

3. Deploy to mainnet:
```bash
clarinet deploy --mainnet
```

4. Initialize the protocol as contract owner

5. Set up authorized oracles:
```bash
(contract-call? .RealYield authorize-oracle 'ST...)
```

6. Monitor initial positions and ensure oracles are updating CPI data regularly

## Security Notes

### Collateralization Requirements

- All positions must maintain at least 150% collateralization ratio
- Positions below this threshold are subject to liquidation
- Users should monitor their collateral ratios regularly
- Adding collateral can prevent liquidation

### Oracle Trust Model

- The protocol relies on authorized oracles for CPI and market data
- Only the contract owner can authorize or revoke oracles
- Oracle data directly impacts yield calculations and purchasing power metrics
- Consider using multiple independent oracle sources in production

### Liquidation Risks

- Undercollateralized positions can be liquidated by any user
- Liquidators must hold sufficient synthetic assets to cover the debt
- 10% of collateral is seized as liquidator reward
- Rapid market movements may result in liquidations

### Access Control

- Contract owner has privileged access to:
  - Initialize protocol
  - Authorize/revoke oracles
  - Set collateralization ratios
  - Withdraw protocol fees
- Owner address should be secured with multi-sig or time-locked mechanisms

### Smart Contract Risks

- No upgradability mechanism - contract is immutable once deployed
- Ensure thorough testing before mainnet deployment
- Consider formal verification for production use
- Protocol fees accumulate in the contract and require manual withdrawal

### Economic Considerations

- 1% fee on all synthetic asset minting
- Fee structure may need adjustment based on market conditions
- Large liquidations could impact protocol stability
- Monitor total collateral vs synthetic asset supply ratios

### Best Practices for Users

1. Maintain collateralization ratio well above 150% (recommend 200%+)
2. Monitor CPI updates and inflation rates regularly
3. Update yield scores periodically to track real returns
4. Consider market volatility when setting position sizes
5. Keep synthetic assets liquid for potential liquidation opportunities
6. Verify oracle authorization before trusting data

### Audit Recommendations

Before production deployment, consider:
- Formal security audit by reputable firm
- Economic modeling and stress testing
- Oracle failure scenario testing
- Gas optimization review
- Integration testing with frontend applications

## License

This project is licensed under the ISC License.

## Contributing

Contributions are welcome. Please ensure all tests pass before submitting pull requests.

## Support

For issues, questions, or contributions, please refer to the project repository.
