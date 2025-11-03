# 🎓 Student Loan Smart Contract System

A decentralized student loan platform built on Stacks blockchain that provides tuition loans with automatic, income-based repayments.

## 🌟 Features

- 💰 **Loan Creation**: Students can apply for tuition loans with competitive interest rates
- 📊 **Income-Based Repayments**: Monthly payments automatically adjust based on reported income
- 🔄 **Flexible Terms**: Loan terms update dynamically as income changes
- 📈 **Transparent Tracking**: Real-time loan status and payment history
- 🏦 **Automated Calculations**: Smart contract handles interest and payment calculations
- 🔒 **Secure**: Built on Stacks blockchain for transparency and security

## 🚀 Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Stacks wallet with STX tokens

### Installation

```bash
git clone <repository-url>
cd student-loan-contract
clarinet check
```

## 📋 Usage

### For Students (Borrowers)

#### 1. Create a Loan 🎯
```clarity
(contract-call? .student-loan create-loan u1000000000 u500 u400000000)
```
- `amount`: Loan amount in microSTX
- `interest-rate`: Annual interest rate (basis points, e.g., 500 = 5%)
- `monthly-income`: Current monthly income in microSTX

#### 2. Report Monthly Income 📊
```clarity
(contract-call? .student-loan report-income u450000000)
```
Update your income monthly to adjust payment terms.

#### 3. Update Loan Terms 🔄
```clarity
(contract-call? .student-loan update-loan-terms u1)
```
Apply new income data to adjust repayment percentage.

#### 4. Make Monthly Payment 💳
```clarity
(contract-call? .student-loan make-payment u1)
```
Payment amount is automatically calculated based on current income.

### For Lenders/Contract Owner

#### Withdraw Funds 💸
```clarity
(contract-call? .student-loan withdraw-funds u500000000)
```

## 📖 Read-Only Functions

### Get Loan Details 🔍
```clarity
(contract-call? .student-loan get-loan u1)
```

### Check Loan Status 📋
```clarity
(contract-call? .student-loan get-loan-status u1)
```

### View Contract Statistics 📈
```clarity
(contract-call? .student-loan get-contract-stats)
```

### Calculate Monthly Payment 🧮
```clarity
(contract-call? .student-loan calculate-monthly-payment u1)
```

## 💡 How It Works

### Income-Based Repayment Tiers 📊

| Monthly Income Range | Repayment Percentage |
|---------------------|---------------------|
| ≤ $3,000 | 5% |
| $3,001 - $5,000 | 7.5% |
| $5,001 - $8,000 | 10% |
| > $8,000 | 12.5% |

### Payment Calculation 🧮

Monthly Payment = (Monthly Income × Repayment Percentage) / 100

Each payment is split between:
- **Interest**: Based on current balance and annual rate
- **Principal**: Remainder goes toward loan balance

## 🔧 Contract Functions

### Public Functions
- `create-loan` - Apply for a new student loan
- `report-income` - Update monthly income information
- `update-loan-terms` - Adjust repayment terms based on new income
- `make-payment` - Make monthly loan payment
- `withdraw-funds` - Owner function to withdraw contract funds

### Read-Only Functions
- `get-loan` - Retrieve loan details
- `get-borrower-loans` - Get all loans for a borrower
- `get-loan-status` - Comprehensive loan status information
- `calculate-monthly-payment` - Preview payment amount
- `get-contract-stats` - Overall contract statistics

## 🛡️ Security Features

- ✅ Owner-only fund withdrawal
- ✅ Borrower-only loan operations
- ✅ Input validation and error handling
- ✅ Balance and status checks
- ✅ Overflow protection

## 🚨 Error Codes

- `u100` - Unauthorized access
- `u101` - Loan not found
- `u102` - Insufficient funds
- `u103` - Loan already exists
- `u104` - Invalid amount
- `u105` - Loan not active
- `u106` - Payment too low
- `u107` - Loan fully paid
- `u108` - Invalid income

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

## 📄 License

This project is licensed under the MIT License.

## 🆘 Support

For questions and support, please open an issue in the repository.

---

Built with ❤️ using Clarity and Stacks blockchain
```

**Git Commit Message:**
```
feat: implement student loan smart contract with income-based repayments
```

**GitHub Pull Request Title:**
```
🎓 Add Student Loan Smart Contract MVP with Income-Based Repayments
```

**GitHub Pull Request Description:**
```
## 🎓 Student Loan Smart Contract MVP

This PR introduces a complete student loan smart contract system that enables decentralized lending with automatic income
