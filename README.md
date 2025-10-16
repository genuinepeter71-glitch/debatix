
## Overview

Debatix is a decentralized debate platform built on Stacks blockchain that enables tokenized discussions with curated outcomes. The system allows participants to create debates, contribute arguments, vote on positions, and earn tokens based on the quality and impact of their contributions.

## Core Features

### 🗣️ **Debate Creation & Management**
- Create structured debates with clear topics and positions
- Set debate duration and participation rules
- Track debate lifecycle from creation to resolution

### 🪙 **Tokenized Participation**
- Earn DEBATE tokens for quality contributions
- Stake tokens to vote on debate outcomes
- Reward system for constructive participation

### 🎯 **Curated Outcomes**
- Community-driven curation of debate results
- Quality-based ranking of arguments and positions
- Transparent outcome determination through voting

### 📊 **Reputation System**
- Track participant reputation scores
- Reward consistent quality contributions
- Build trust through verified participation history

## Smart Contracts

### 1. **debate-registry.clar**
The main contract handling:
- Debate creation and metadata storage
- Participant registration and tracking
- Argument submission and organization
- Debate state management (active, voting, resolved)

### 2. **voting-system.clar**
The voting mechanism contract handling:
- Vote collection and tallying
- Token staking for voting power
- Outcome curation and finalization
- Reward distribution to participants

## Key Data Structures

### Debates
```clarity
{
  id: uint,
  title: (string-ascii 100),
  description: (string-ascii 500),
  creator: principal,
  created-at: uint,
  ends-at: uint,
  status: (string-ascii 20),
  total-participants: uint,
  total-arguments: uint
}
```

### Arguments
```clarity
{
  id: uint,
  debate-id: uint,
  author: principal,
  position: (string-ascii 10), ;; "for" or "against"
  content: (string-ascii 1000),
  submitted-at: uint,
  votes-for: uint,
  votes-against: uint
}
```

### Votes
```clarity
{
  voter: principal,
  debate-id: uint,
  argument-id: uint,
  position: (string-ascii 10),
  stake-amount: uint,
  voted-at: uint
}
```

## Usage Flow

1. **Create Debate**: Users can create new debates with topics and time limits
2. **Submit Arguments**: Participants submit arguments supporting their positions
3. **Community Voting**: Other users vote on argument quality and relevance
4. **Outcome Curation**: Final results are determined through weighted voting
5. **Reward Distribution**: Tokens are distributed to quality contributors

## Token Economics

- **DEBATE Token**: Native utility token for platform participation
- **Earning Mechanisms**: 
  - Creating popular debates
  - Submitting high-quality arguments
  - Accurate outcome voting
- **Staking Requirements**: Vote with staked tokens for weighted influence
- **Reputation Rewards**: Additional tokens for consistent quality contributions

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Stacks wallet for testnet interaction

### Installation
```bash
# Clone the project
git clone <repository-url>
cd debatix

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
clarinet test
```

### Contract Deployment
```bash
# Deploy to devnet
clarinet deploy --devnet

# Deploy to testnet
clarinet deploy --testnet
```

## Testing

The project includes comprehensive test suites for both contracts:
- Unit tests for individual functions
- Integration tests for cross-contract interactions
- Edge case testing for security validation

## Contributing

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass with `clarinet test`
5. Submit a pull request

## Security Considerations

- All user inputs are validated and sanitized
- Proper access controls on administrative functions
- Reentrancy protection in token operations
- Time-based security for debate phases

## License

MIT License - See LICENSE file for details

## Support

For questions and support:
- Create an issue on GitHub
- Join our Discord community
- Read the documentation at [docs link]

---

**Debatix** - *Democratizing discourse through tokenized debates* 🗂️