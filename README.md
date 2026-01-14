# VibeTrade

Social sentiment oracle converting real-time sentiment data into tradeable synthetic instruments reflecting market-moving social signals on the Stacks blockchain.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment](#deployment)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

VibeTrade is a decentralized protocol built on the Stacks blockchain that enables users to trade synthetic instruments based on social sentiment data. The protocol connects off-chain sentiment oracles with on-chain trading mechanisms, allowing participants to take long or short positions on market sentiment for various assets.

The system uses authorized oracles to submit sentiment scores, which are then used to price synthetic instruments. Users can open positions, track unrealized PnL, and settle their positions based on sentiment movements.

## Features

### Oracle System
- Authorized oracle registration and management
- Multi-symbol sentiment data submission
- Oracle activity tracking and deactivation controls
- Support for multiple concurrent oracles

### Synthetic Instruments
- Creation of tradeable sentiment instruments with configurable parameters
- Strike sentiment levels for position pricing
- Block-based expiry mechanism
- Automated settlement at expiry

### Trading Functionality
- Long positions (profit when sentiment increases)
- Short positions (profit when sentiment decreases)
- Weighted average entry pricing for position additions
- Real-time unrealized PnL calculations

### Token System
- Native VIBE fungible token for position representation
- Automatic minting on position opening
- Token burning on position closure

### Protocol Economics
- Configurable protocol fee (basis points)
- Treasury management for fee collection
- Owner-controlled fee adjustments (max 10%)

## Technical Specifications

| Specification | Value |
|--------------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Token Standard | SIP-010 Fungible Token |
| Sentiment Range | 0-1000 (representing 0.0% - 100.0%) |
| Default Protocol Fee | 100 basis points (1%) |
| Maximum Protocol Fee | 1000 basis points (10%) |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| u101 | ERR-ORACLE-NOT-FOUND | Oracle ID does not exist |
| u102 | ERR-INVALID-SENTIMENT | Sentiment score outside valid range |
| u103 | ERR-INSTRUMENT-NOT-FOUND | Instrument ID does not exist |
| u104 | ERR-INSUFFICIENT-BALANCE | Insufficient token balance |
| u105 | ERR-POSITION-NOT-FOUND | User has no position in instrument |
| u106 | ERR-INSTRUMENT-EXPIRED | Instrument has passed expiry block |
| u107 | ERR-INVALID-AMOUNT | Invalid amount specified |
| u108 | ERR-ORACLE-EXISTS | Oracle principal already registered |
| u109 | ERR-INSTRUMENT-EXISTS | Instrument already exists |
| u110 | ERR-SETTLEMENT-NOT-READY | Instrument not yet expired |
| u111 | ERR-ALREADY-SETTLED | Instrument already settled |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v1.0.0 or higher)
- [Node.js](https://nodejs.org/) (v16 or higher)
- [npm](https://www.npmjs.com/) or [yarn](https://yarnpkg.com/)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/VibeTrade.git
cd VibeTrade
```

2. Install dependencies:
```bash
cd VibeTrade_contract
npm install
```

3. Verify the installation:
```bash
clarinet check
```

4. Run tests:
```bash
clarinet test
```

## Usage

### Oracle Management

#### Register an Oracle (Contract Owner Only)
```clarity
(contract-call? .VibeTrade register-oracle "SentimentProvider" 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

#### Deactivate an Oracle
```clarity
(contract-call? .VibeTrade deactivate-oracle u1)
```

### Submitting Sentiment Data

Authorized oracles submit sentiment data for tracked symbols:
```clarity
(contract-call? .VibeTrade submit-sentiment
    "BTC"      ;; symbol
    u750       ;; sentiment score (75.0%)
    u1000000   ;; volume
    u50000     ;; mentions
)
```

### Creating Instruments

Create a synthetic instrument with specified parameters:
```clarity
(contract-call? .VibeTrade create-instrument
    "BTC"      ;; symbol
    u1         ;; oracle-id
    u500       ;; strike sentiment (50.0%)
    u1000      ;; duration in blocks
)
```

### Trading

#### Open a Long Position
```clarity
(contract-call? .VibeTrade open-long u1 u1000000)
```

#### Open a Short Position
```clarity
(contract-call? .VibeTrade open-short u1 u1000000)
```

#### Close Position
```clarity
(contract-call? .VibeTrade close-position u1)
```

#### Settle Expired Instrument
```clarity
(contract-call? .VibeTrade settle-instrument u1)
```

### Reading Contract State

```clarity
;; Get oracle information
(contract-call? .VibeTrade get-oracle u1)

;; Get sentiment data
(contract-call? .VibeTrade get-sentiment u1 "BTC")

;; Get instrument details
(contract-call? .VibeTrade get-instrument u1)

;; Get user position
(contract-call? .VibeTrade get-position u1 tx-sender)

;; Calculate unrealized PnL
(contract-call? .VibeTrade get-position-pnl u1 tx-sender)

;; Get VIBE token balance
(contract-call? .VibeTrade get-vibe-balance tx-sender)
```

## Contract Functions

### Administrative Functions

| Function | Access | Description |
|----------|--------|-------------|
| `register-oracle` | Owner | Register a new sentiment oracle |
| `deactivate-oracle` | Owner | Deactivate an existing oracle |
| `create-instrument` | Owner | Create a new synthetic instrument |
| `set-protocol-fee` | Owner | Update the protocol fee |
| `withdraw-treasury` | Owner | Withdraw accumulated fees |

### Oracle Functions

| Function | Access | Description |
|----------|--------|-------------|
| `submit-sentiment` | Oracle | Submit sentiment data for a symbol |

### Trading Functions

| Function | Access | Description |
|----------|--------|-------------|
| `open-long` | Public | Open or increase a long position |
| `open-short` | Public | Open or increase a short position |
| `close-position` | Public | Close position and calculate PnL |
| `settle-instrument` | Public | Settle an expired instrument |

### Read-Only Functions

| Function | Description |
|----------|-------------|
| `get-oracle` | Get oracle information by ID |
| `get-sentiment` | Get sentiment data for oracle/symbol |
| `get-instrument` | Get instrument details by ID |
| `get-position` | Get user position in instrument |
| `get-oracle-count` | Get total number of oracles |
| `get-instrument-count` | Get total number of instruments |
| `get-protocol-fee` | Get current protocol fee |
| `get-treasury-balance` | Get treasury balance |
| `get-vibe-balance` | Get VIBE token balance for account |
| `get-position-pnl` | Calculate unrealized PnL for position |
| `is-oracle` | Check if principal is authorized oracle |

## Deployment

### Local Development (Devnet)

1. Start the Clarinet console:
```bash
cd VibeTrade_contract
clarinet console
```

2. Deploy and test functions interactively in the REPL.

### Testnet Deployment

1. Configure your deployment settings in `settings/Testnet.toml`

2. Ensure you have testnet STX for deployment fees

3. Deploy using Clarinet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure your deployment settings in `settings/Mainnet.toml`

2. Ensure your deployer wallet has sufficient STX

3. Generate and review deployment plan:
```bash
clarinet deployments generate --mainnet
```

4. Apply deployment:
```bash
clarinet deployments apply --mainnet
```

### Post-Deployment Setup

1. Register authorized oracles:
```clarity
(contract-call? .VibeTrade register-oracle "PrimaryOracle" 'ORACLE_PRINCIPAL)
```

2. Create initial instruments:
```clarity
(contract-call? .VibeTrade create-instrument "BTC" u1 u500 u4320)
```

## Security Notes

### Access Control
- The contract implements role-based access control with contract owner and oracle roles
- Only the contract owner (deployer) can register oracles, create instruments, and manage protocol parameters
- Oracle permissions are validated on each sentiment submission

### Oracle Trust Model
- Sentiment data integrity depends on trusted oracle operators
- The contract does not validate off-chain sentiment data accuracy
- Recommend implementing multi-oracle consensus for production use

### Position Management
- Positions are represented by VIBE tokens minted to users
- Token burning occurs on position closure to prevent double-claiming
- Protocol fees are deducted at position opening

### Known Considerations
- No pause mechanism implemented; consider adding for emergency situations
- Settlement is permissionless after expiry; anyone can trigger settlement
- Integer arithmetic may result in minor rounding in PnL calculations
- No slippage protection on position entry

### Recommendations for Production
- Implement a multi-sig owner pattern for administrative functions
- Add emergency pause functionality
- Consider oracle reputation/staking mechanisms
- Implement position size limits
- Add events/prints for off-chain indexing
- Conduct formal security audit before mainnet deployment

## License

This project is licensed under the MIT License. See the LICENSE file for details.

---

Built on [Stacks](https://www.stacks.co/) | Smart Contracts in [Clarity](https://clarity-lang.org/)
