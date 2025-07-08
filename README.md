# 🪙 Bitcoin-Backed Microloan Contract

A decentralized microloan platform built on the Stacks blockchain that enables users to borrow STX tokens by locking Bitcoin as collateral through smart contracts.

## 🎯 Features

- 🔒 **Collateral-Backed Loans**: Lock STX as collateral to borrow funds
- 📈 **Interest Calculation**: Automatic interest accrual over loan duration
- ⏰ **Repayment Deadlines**: Time-bound loans with default penalties
- 🔥 **Liquidation System**: Automated liquidation for under-collateralized loans
- 📊 **Real-time Monitoring**: Track loan status and collateral ratios
- 🛡️ **Security**: Built-in safety mechanisms and emergency controls

## 📋 Contract Parameters

| Parameter | Value | Description |
|-----------|--------|-------------|
| **Minimum Collateral Ratio** | 150% | Required collateral-to-loan ratio |
| **Liquidation Threshold** | 120% | Ratio below which loans can be liquidated |
| **Interest Rate** | 5% | Annual interest rate on loans |
| **Loan Duration** | 2,160 blocks | ~15 days loan period |
| **Liquidation Penalty** | 10% | Penalty fee for liquidated loans |

## 🚀 Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Stacks wallet with STX tokens
- Basic understanding of Clarity smart contracts

### Installation

1. Clone the repository:
```bash
git clone https://github.com/your-username/Bitcoin-Backed-Microloan-Contract
cd Bitcoin-Backed-Microloan-Contract
```

2. Install dependencies:
```bash
npm install
```

3. Check contract syntax:
```bash
clarinet check
```

4. Run tests:
```bash
clarinet test
```

## 💰 Usage Guide

### Creating a Loan

To create a new loan, you need to provide collateral that's at least 150% of the loan amount:

```clarity
(contract-call? .Bitcoin-Backed-Microloan-Contract create-loan u1500 u1000)
```

This creates a loan with:
- **Collateral**: 1,500 STX
- **Loan Amount**: 1,000 STX
- **Collateral Ratio**: 150%

### Repaying a Loan

Make partial or full repayments on your loan:

```clarity
(contract-call? .Bitcoin-Backed-Microloan-Contract repay-loan u0 u500)
```

### Checking Loan Details

Get comprehensive loan information:

```clarity
(contract-call? .Bitcoin-Backed-Microloan-Contract get-loan-details u0)
```

### Liquidating Under-collateralized Loans

Anyone can liquidate loans that fall below the threshold:

```clarity
(contract-call? .Bitcoin-Backed-Microloan-Contract liquidate-loan u0)
```

## 📊 Contract Functions

### Public Functions

| Function | Purpose | Parameters |
|----------|---------|------------|
| `create-loan` | 📝 Create new collateral-backed loan | `collateral-amount`, `loan-amount` |
| `repay-loan` | 💳 Make loan repayments | `loan-id`, `amount` |
| `liquidate-loan` | ⚡ Liquidate defaulted/under-collateralized loans | `loan-id` |

### Read-Only Functions

| Function | Purpose | Returns |
|----------|---------|---------|
| `get-loan` | 🔍 Get basic loan information | Loan data structure |
| `get-loan-details` | 📈 Get comprehensive loan analysis | Detailed loan metrics |
| `get-user-loans` | 👤 Get all loans for a user | List of loan IDs |
| `calculate-loan-cost` | 🧮 Preview loan costs before creation | Cost breakdown |
| `get-contract-stats` | 📊 Get platform statistics | Total loans and collateral |

## 🔐 Security Features

- **Ownership Controls**: Only contract owner can pause operations
- **Collateral Protection**: Automatic collateral release on full repayment
- **Liquidation Incentives**: Rewards for liquidators maintaining platform health
- **Interest Calculation**: Precise block-based interest computation
- **Input Validation**: Comprehensive parameter checking

## 📈 Loan Lifecycle

```mermaid
graph TD
    A[💰 Deposit Collateral] --> B[📝 Create Loan]
    B --> C[💸 Receive Loan Amount]
    C --> D{💳 Make Repayments?}
    D -->|Yes| E[✅ Full Repayment]
    D -->|No| F{⏰ Overdue?}
    E --> G[🔓 Collateral Released]
    F -->|Yes| H[⚡ Liquidation Available]
    F -->|No| D
    H --> I[💸 Liquidator Reward]
    I --> J[📉 Borrower Penalized]
```

## 🧪 Testing

Run the complete test suite:

```bash
# Run all tests
clarinet test

# Check contract syntax
clarinet check

# Interactive console
clarinet console
```

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## ⚠️ Disclaimer

This smart contract is for educational and experimental purposes. Use at your own risk. Always conduct thorough testing before deploying to mainnet.

## 🆘 Support

- 📖 [Stacks Documentation](https://docs.stacks.co/)
- 💬 [Stacks Discord](https://discord.gg/stacks)
- 🐛 [Report Issues](https://github.com/your-username/Bitcoin-Backed-Microloan-Contract/issues)

---

Built with ❤️ on the Stacks blockchain
