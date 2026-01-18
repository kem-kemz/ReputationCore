# ReputationCore

Cross-protocol reputation oracle aggregating on-chain trustworthiness scores across all Stacks interactions with weighted scoring and historical performance tracking.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment](#deployment)
- [Security Considerations](#security-considerations)
- [License](#license)

## Overview

ReputationCore is a decentralized reputation system built on the Stacks blockchain using Clarity smart contracts. It enables multiple oracle sources to submit attestations about user behavior, which are aggregated into a weighted reputation score. The system includes time-based score decay, cooldown periods between attestations, and historical tracking for trend analysis.

The contract provides a trustless way for DeFi protocols, DAOs, and other Stacks applications to assess user trustworthiness based on their on-chain history across multiple protocols.

## Features

### Multi-Oracle Architecture
- Register multiple oracle sources with configurable weights
- Each oracle can independently attest to user reputation
- Oracle weights determine influence on aggregate scores (0-100% in basis points)
- Oracles can be activated/deactivated by administrators

### Weighted Scoring System
- Scores represented in basis points (0-10000 representing 0-100%)
- Default reputation score of 50% for new users
- Weighted average calculation based on oracle authority
- Aggregate score combines all attestations proportionally

### Time-Based Score Decay
- Configurable decay rate (default 1% per period)
- 7-day decay period (1008 blocks at ~10 min/block)
- Inactive scores gradually return to neutral (50%)
- Prevents stale high/low scores from persisting indefinitely

### Attestation Controls
- 1-day cooldown (144 blocks) between attestations per oracle-user pair
- Self-attestation prevention
- Context strings for attestation metadata (up to 256 characters)

### Historical Tracking
- Period-based score snapshots for trend analysis
- Track positive vs negative attestation counts
- First interaction timestamp recorded per user

### Reputation Tiers
- Tier 5 - Exceptional (90%+)
- Tier 4 - Trusted (75-89%)
- Tier 3 - Neutral (50-74%)
- Tier 2 - Questionable (25-49%)
- Tier 1 - Untrusted (0-24%)

### Access Control
- Contract owner with full administrative rights
- Multi-admin support for operational flexibility
- Ownership transfer capability

## Technical Specifications

| Parameter | Value | Description |
|-----------|-------|-------------|
| Clarity Version | 3 | Smart contract language version |
| Score Range | 0-10000 | Basis points (0-100%) |
| Default Score | 5000 | 50% neutral starting point |
| Attestation Cooldown | 144 blocks | ~1 day between attestations |
| Decay Period | 1008 blocks | ~7 days for decay calculation |
| Default Decay Rate | 100 bp | 1% per period |
| Max Decay Rate | 1000 bp | 10% maximum configurable |
| Default Oracle Weight | 1000 bp | 10% influence per oracle |
| Min Attestations for Validity | 3 | Required for valid score |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks permission |
| u101 | ERR-ALREADY-INITIALIZED | Contract already initialized |
| u102 | ERR-NOT-INITIALIZED | Contract not yet initialized |
| u103 | ERR-INVALID-WEIGHT | Weight outside valid range |
| u104 | ERR-ORACLE-NOT-FOUND | Oracle not registered |
| u105 | ERR-USER-NOT-FOUND | User has no reputation data |
| u106 | ERR-INVALID-SCORE | Score outside valid range |
| u107 | ERR-ORACLE-ALREADY-EXISTS | Oracle already registered |
| u108 | ERR-SELF-ATTESTATION | Cannot attest to self |
| u109 | ERR-COOLDOWN-ACTIVE | Attestation cooldown in effect |
| u110 | ERR-INVALID-DECAY-RATE | Decay rate exceeds maximum |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (optional, for deployment)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/ReputationCore.git
cd ReputationCore
```

2. Install dependencies and verify setup:
```bash
cd ReputationCore_contract
clarinet check
```

3. Run tests:
```bash
clarinet test
```

4. Start local development console:
```bash
clarinet console
```

## Usage

### Basic Workflow

1. **Initialize the contract** (owner only, one-time):
```clarity
(contract-call? .ReputationCore initialize)
```

2. **Register oracle sources**:
```clarity
(contract-call? .ReputationCore register-oracle
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
    "DeFi Protocol X"
    u2000)  ;; 20% weight
```

3. **Submit attestations** (as registered oracle):
```clarity
(contract-call? .ReputationCore submit-attestation
    'SP3FGQ8Z7JY9BWYZ5WM53E0M9NK7WHJF0691NZ159
    u7500  ;; 75% positive score
    "Completed 10 successful trades")
```

4. **Query reputation**:
```clarity
(contract-call? .ReputationCore get-reputation
    'SP3FGQ8Z7JY9BWYZ5WM53E0M9NK7WHJF0691NZ159)
```

### Integration Example

For protocols integrating ReputationCore:

```clarity
;; Check if user has sufficient reputation before allowing action
(define-public (protected-action (user principal))
    (let (
        (rep-result (contract-call? .ReputationCore get-reputation user))
    )
        (match rep-result
            rep-data
            (begin
                (asserts! (get is-valid rep-data) (err u1))
                (asserts! (>= (get score rep-data) u6000) (err u2))
                ;; Proceed with action
                (ok true)
            )
            err-code
            (err u3)  ;; User has no reputation
        )
    )
)
```

## Contract Functions

### Administrative Functions

#### `initialize`
Initializes the contract. Can only be called once by the contract owner.
```clarity
(define-public (initialize) -> (response bool uint))
```

#### `transfer-ownership`
Transfers contract ownership to a new principal.
```clarity
(define-public (transfer-ownership (new-owner principal)) -> (response bool uint))
```

#### `add-admin` / `remove-admin`
Manage administrator access.
```clarity
(define-public (add-admin (admin principal)) -> (response bool uint))
(define-public (remove-admin (admin principal)) -> (response bool uint))
```

### Oracle Management

#### `register-oracle`
Register a new oracle source with specified weight.
```clarity
(define-public (register-oracle
    (oracle principal)
    (name (string-ascii 64))
    (weight uint)) -> (response bool uint))
```

#### `update-oracle-weight`
Modify an existing oracle's weight.
```clarity
(define-public (update-oracle-weight
    (oracle principal)
    (new-weight uint)) -> (response bool uint))
```

#### `deactivate-oracle` / `reactivate-oracle`
Toggle oracle active status.
```clarity
(define-public (deactivate-oracle (oracle principal)) -> (response bool uint))
(define-public (reactivate-oracle (oracle principal)) -> (response bool uint))
```

### Attestation Functions

#### `submit-attestation`
Submit a reputation attestation for a user (oracle only).
```clarity
(define-public (submit-attestation
    (user principal)
    (score uint)
    (context (string-ascii 256))) -> (response bool uint))
```

### Configuration Functions

#### `set-decay-rate`
Update the global score decay rate (max 10%).
```clarity
(define-public (set-decay-rate (new-rate uint)) -> (response bool uint))
```

#### `set-min-attestations`
Set minimum attestations required for valid score.
```clarity
(define-public (set-min-attestations (min-count uint)) -> (response bool uint))
```

### Read-Only Functions

#### `get-reputation`
Get user reputation with decay applied.
```clarity
(define-read-only (get-reputation (user principal)) ->
    (response {
        score: uint,
        raw-score: uint,
        total-attestations: uint,
        positive-attestations: uint,
        negative-attestations: uint,
        last-updated: uint,
        first-interaction: uint,
        is-valid: bool
    } uint))
```

#### `get-raw-reputation`
Get user reputation data without decay calculation.
```clarity
(define-read-only (get-raw-reputation (user principal)) -> (optional {...}))
```

#### `get-oracle`
Get oracle registration details.
```clarity
(define-read-only (get-oracle (oracle principal)) ->
    (optional {
        weight: uint,
        name: (string-ascii 64),
        active: bool,
        total-attestations: uint,
        registered-at: uint
    }))
```

#### `get-attestation`
Get a specific oracle's attestation for a user.
```clarity
(define-read-only (get-attestation (oracle principal) (user principal)) ->
    (optional {
        score: uint,
        timestamp: uint,
        context: (string-ascii 256)
    }))
```

#### `get-historical-score`
Get score snapshot for a specific period.
```clarity
(define-read-only (get-historical-score (user principal) (period uint)) ->
    (optional { score: uint, attestation-count: uint }))
```

#### `can-attest`
Check if oracle can submit attestation (cooldown check).
```clarity
(define-read-only (can-attest (oracle principal) (user principal)) -> bool)
```

#### `get-cooldown-remaining`
Get blocks remaining until attestation allowed.
```clarity
(define-read-only (get-cooldown-remaining (oracle principal) (user principal)) -> uint)
```

#### `get-reputation-tier`
Get user's reputation tier classification.
```clarity
(define-read-only (get-reputation-tier (user principal)) ->
    (response { tier: uint, name: (string-ascii 32) } uint))
```

#### `get-parameters`
Get current contract configuration.
```clarity
(define-read-only (get-parameters) -> {
    decay-rate: uint,
    min-attestations: uint,
    total-oracles: uint,
    attestation-cooldown: uint,
    score-decay-period: uint,
    initialized: bool
})
```

#### `get-owner`
Get contract owner principal.
```clarity
(define-read-only (get-owner) -> principal)
```

#### `is-admin-check`
Check if address has admin privileges.
```clarity
(define-read-only (is-admin-check (address principal)) -> bool)
```

#### `get-period`
Get current period number for historical tracking.
```clarity
(define-read-only (get-period) -> uint)
```

## Deployment

### Devnet (Local Development)

```bash
cd ReputationCore_contract
clarinet integrate
```

### Testnet

1. Configure `settings/Testnet.toml` with your deployment wallet
2. Deploy:
```bash
clarinet deployments generate --testnet
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet

1. Configure `settings/Mainnet.toml` with your deployment wallet
2. Review deployment plan carefully
3. Deploy:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Setup

After deployment, execute these initialization steps:

1. Initialize the contract:
```clarity
(contract-call? '<deployed-contract> initialize)
```

2. Register initial oracles:
```clarity
(contract-call? '<deployed-contract> register-oracle '<oracle-address> "Oracle Name" u2000)
```

3. Configure parameters as needed:
```clarity
(contract-call? '<deployed-contract> set-decay-rate u50)
(contract-call? '<deployed-contract> set-min-attestations u5)
```

## Security Considerations

### Access Control
- Only the contract owner can transfer ownership and manage admins
- Only admins can register/modify oracles and update parameters
- Only registered, active oracles can submit attestations
- Self-attestation is explicitly prevented

### Rate Limiting
- Attestation cooldown prevents rapid score manipulation
- 144-block (~1 day) minimum between oracle attestations to same user

### Score Boundaries
- All scores bounded between 0-10000 basis points
- Decay rate capped at 10% maximum
- Weights validated within acceptable ranges

### Decay Mechanism
- Prevents permanent high/low scores from stale data
- Scores decay toward neutral (50%) over time
- Encourages ongoing participation and fresh attestations

### Oracle Trust Model
- Weighted oracle system distributes trust
- Single oracle cannot dominate aggregate score
- Oracles can be deactivated if compromised

### Best Practices for Integrators
- Always check `is-valid` flag before using reputation scores
- Consider minimum attestation thresholds for your use case
- Handle `ERR-USER-NOT-FOUND` gracefully for new users
- Monitor oracle health and attestation patterns

### Audit Recommendations
- Smart contract should undergo professional security audit before mainnet deployment
- Regular monitoring of oracle behavior for anomalies
- Implement off-chain monitoring for unusual attestation patterns

## Project Structure

```
ReputationCore/
├── README.md
└── ReputationCore_contract/
    ├── Clarinet.toml
    ├── contracts/
    │   └── ReputationCore.clar
    ├── settings/
    │   ├── Devnet.toml
    │   ├── Testnet.toml
    │   └── Mainnet.toml
    └── tests/
```

## License

This project is open source. See LICENSE file for details.

---

Built on Stacks | Clarity Version 3
