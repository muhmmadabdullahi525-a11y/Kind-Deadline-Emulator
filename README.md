# Kind-Deadline-Emulator

> Creates gentle urgency without stress, like a friendly pomodoro boss.

## Overview

Kind-Deadline-Emulator is a smart contract system built on the Stacks blockchain using Clarity. It helps users manage deadlines with compassion, creating motivation without overwhelming stress. The system predicts when you might lose focus and sends gentle reminders, while also allowing you to negotiate deadline extensions with your future self.

## Features

### 🎯 Motivation-Based Timing
- Predicts motivation dips based on user patterns
- Schedules soft notifications at optimal times
- Tracks task completion rates and adjusts accordingly

### ⏰ Grace Period Negotiation
- Bargain for extra time when you need it
- Calendar-aware deadline extensions
- Future-you accountability system

## Smart Contracts

### 1. nudge-timing-model
Predicts motivation dips and schedules soft pings. This contract manages:
- User motivation patterns and tracking
- Optimal notification timing
- Task completion statistics
- Gentle reminder scheduling

**Key Functions:**
- Register user motivation patterns
- Record task completions
- Calculate optimal nudge times
- Schedule soft reminders

### 2. grace-period-negotiator
Bargains extra time with future-you's calendar. This contract handles:
- Deadline extension requests
- Future availability checking
- Extension approval logic
- Accountability tracking

**Key Functions:**
- Request deadline extensions
- Evaluate calendar availability
- Approve/deny extension requests
- Track extension usage patterns

## Technology Stack

- **Blockchain:** Stacks
- **Smart Contract Language:** Clarity
- **Development Framework:** Clarinet
- **Testing:** Clarinet Test Suite

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity smart contracts

### Installation

```bash
# Clone the repository
git clone https://github.com/muhmmadabdullahi525-a11y/Kind-Deadline-Emulator.git

# Navigate to project directory
cd Kind-Deadline-Emulator

# Check contracts
clarinet check

# Run tests
clarinet test
```

## Usage

### Deploying Contracts

```bash
# Deploy to devnet
clarinet integrate

# Deploy to testnet
clarinet deploy --testnet
```

### Interacting with Contracts

#### Setting Up Motivation Tracking
```clarity
(contract-call? .nudge-timing-model register-user u24 u8)
```

#### Requesting a Grace Period
```clarity
(contract-call? .grace-period-negotiator request-extension u1 u48)
```

## Project Structure

```
Kind-Deadline-Emulator/
├── contracts/
│   ├── nudge-timing-model.clar
│   └── grace-period-negotiator.clar
├── tests/
│   ├── nudge-timing-model_test.ts
│   └── grace-period-negotiator_test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
├── package.json
└── README.md
```

## Development

### Running Tests
```bash
clarinet test
```

### Checking Contract Syntax
```bash
clarinet check
```

### Console Testing
```bash
clarinet console
```

## Design Philosophy

Kind-Deadline-Emulator embraces a compassionate approach to productivity:

1. **Gentle Nudges Over Harsh Alarms** - Reminders are designed to motivate, not stress
2. **Self-Negotiation** - Users can extend deadlines by committing future time
3. **Pattern Learning** - The system adapts to individual work patterns
4. **Accountability Without Judgment** - Track progress without punitive measures

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

MIT License - feel free to use this project for your own productivity needs.

## Support

For issues, questions, or suggestions, please open an issue on GitHub.

---

Built with ❤️ using Clarity on Stacks
