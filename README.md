# FundScholar

Academic funding governance with proposal scoring, peer review mechanics, and transparent grant distribution on the Stacks blockchain.

FundScholar is a decentralized grant management protocol that brings rigor and transparency to academic funding. Researchers submit funding proposals that progress through a structured lifecycle: community members cast governance votes, credentialed peer reviewers score the work on a 1-10 scale, and the contract owner finalizes decisions and disburses STX grants directly from an on-chain treasury. Every action is permanently recorded on the Stacks blockchain, creating an auditable trail from proposal submission through fund distribution.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Project Structure](#project-structure)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
- [Proposal Lifecycle](#proposal-lifecycle)
- [Governance Thresholds](#governance-thresholds)
- [Error Reference](#error-reference)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

**Structured Proposal Lifecycle**
Proposals move through five discrete states: Pending, Under Review, Approved, Rejected, and Funded. Each state transition is enforced by the contract, preventing unauthorized or out-of-order changes.

**Peer Review Scoring**
An allowlisted set of peer reviewers submit scored assessments (1-10) with written comments for any proposal in the Under Review phase. Scores are accumulated on-chain and the contract calculates a scaled average (multiplied by 10 to preserve one decimal place without floating-point arithmetic). A proposal must reach a minimum average score of 6.0 before it can be approved.

**Community Governance Voting**
Any principal except the proposer can cast a yes/no vote on a proposal while it is under review. One vote per address per proposal is enforced. Approval requires both a minimum of three total votes and at least 51 percent of votes in favour.

**Dual-Threshold Approval**
Approval is only possible when a proposal simultaneously satisfies the minimum review count (2), the minimum vote count (3), the score threshold (average >= 6.0), and the vote threshold (>= 51 percent in favour). All four conditions are validated atomically by the contract.

**On-Chain Treasury**
Any principal can deposit STX into the contract treasury via `deposit-funds`. Grant disbursements are drawn exclusively from this balance, and the treasury balance is always queryable on-chain.

**Transparent Audit Trail**
All proposals, reviews, and votes are stored in contract maps and readable by anyone using the read-only functions. The contract owner address is also publicly queryable.

**Self-Review Prevention**
Both the peer review and governance vote functions explicitly reject transactions where the caller is the proposal's original submitter.

**Reviewer Allowlist Management**
The contract owner can add new reviewers and deactivate existing ones at any time. Past reviews submitted by a deactivated reviewer remain on-chain and continue to count toward a proposal's score.

---

## Technical Specifications

| Property              | Value                                      |
|-----------------------|--------------------------------------------|
| Blockchain            | Stacks                                     |
| Smart Contract Language | Clarity 3                                |
| Contract Version      | 1.0.0                                      |
| Clarity Epoch         | Latest                                     |
| Development Framework | Clarinet                                   |
| Test Runner           | Vitest + vitest-environment-clarinet       |
| STX Denomination      | micro-STX (1 STX = 1,000,000 micro-STX)   |
| Score Range           | 1 to 10 (inclusive)                        |
| Score Approval Threshold | Average >= 6.0 (stored as scaled integer 60) |
| Minimum Reviews       | 2                                          |
| Minimum Votes         | 3                                          |
| Vote Approval Threshold | >= 51 percent in favour                  |
| Title Max Length      | 100 ASCII characters                       |
| Description Max Length | 500 ASCII characters                      |
| Review Comments Max Length | 500 ASCII characters                 |

---

## Project Structure

```
FundScholar/
├── README.md
├── .gitignore
└── FundScholar_contract/
    ├── Clarinet.toml                  # Project configuration
    ├── package.json                   # Node dependencies for testing
    ├── vitest.config.js               # Vitest configuration
    ├── tsconfig.json                  # TypeScript configuration
    ├── contracts/
    │   └── FundScholar.clar           # Main smart contract
    ├── tests/
    │   └── FundScholar.test.ts        # Test suite
    └── settings/
        ├── Devnet.toml                # Local development network settings
        ├── Testnet.toml               # Stacks Testnet settings
        └── Mainnet.toml               # Stacks Mainnet settings
```

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://docs.hiro.so/stacks/clarinet) v2 or later

Install Clarinet via the Hiro installer or Homebrew:

```bash
# macOS
brew install clarinet

# or via the install script
curl -L https://install.clarinet.dev | sh
```

### Setup

1. Clone the repository:

```bash
git clone <repository-url>
cd FundScholar/FundScholar_contract
```

2. Install Node dependencies for the test suite:

```bash
npm install
```

3. Verify the Clarinet project is valid:

```bash
clarinet check
```

---

## Usage Examples

All examples use the Clarinet console (`clarinet console`) connected to a local Devnet, or the Clarinet JS SDK inside the test suite. STX amounts are expressed in micro-STX.

### Depositing Funds into the Treasury

Any principal can fund the treasury. The example deposits 1,000 STX (1,000,000,000 micro-STX):

```clarity
(contract-call? .FundScholar deposit-funds u1000000000)
```

### Adding a Peer Reviewer

Only the contract owner can add reviewers. Replace `ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM` with the reviewer's Stacks address:

```clarity
(contract-call? .FundScholar add-reviewer 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Submitting a Funding Proposal

Any researcher can submit a proposal. The requested amount is in micro-STX:

```clarity
(contract-call? .FundScholar submit-proposal
  "Decentralized Peer Publication Protocol"
  "Research into replacing centralized journal gatekeeping with a transparent on-chain peer-publication model using Stacks smart contracts."
  u50000000000)
```

The function returns `(ok proposal-id)` where `proposal-id` is the new proposal's unique identifier.

### Opening a Proposal for Review

The contract owner transitions a pending proposal into the review phase:

```clarity
(contract-call? .FundScholar open-for-review u1)
```

### Submitting a Peer Review

An active reviewer submits a score and comments. Scores must be between 1 and 10:

```clarity
(contract-call? .FundScholar submit-review u1 u8
  "Strong methodology and clear impact statement. The budget justification is thorough and the timeline is realistic.")
```

### Casting a Governance Vote

Any principal other than the proposer can vote while the proposal is under review:

```clarity
;; Vote in favour
(contract-call? .FundScholar cast-vote u1 true)

;; Vote against
(contract-call? .FundScholar cast-vote u1 false)
```

### Checking Approval Eligibility

Before calling `approve-proposal`, verify all thresholds are met:

```clarity
(contract-call? .FundScholar check-approval-eligibility u1)
```

Returns a structured response:

```clarity
(ok {
  has-min-reviews: true,
  has-min-votes: true,
  meets-score-threshold: true,
  meets-vote-threshold: true,
  current-avg-score: u80,        ;; represents 8.0 average
  vote-percentage: u66           ;; 66% in favour
})
```

### Approving and Distributing a Grant

Once all thresholds are confirmed, the owner approves and then distributes the grant:

```clarity
;; Approve the proposal
(contract-call? .FundScholar approve-proposal u1)

;; Distribute the grant to the proposer
(contract-call? .FundScholar distribute-grant u1)
```

`distribute-grant` returns `(ok amount)` where `amount` is the micro-STX transferred.

### Reading Proposal Details

```clarity
(contract-call? .FundScholar get-proposal u1)
```

### Querying the Treasury Balance

```clarity
(contract-call? .FundScholar get-treasury-balance)
```

---

## Contract Functions Documentation

### Admin Functions (Contract Owner Only)

---

#### `add-reviewer`

Adds a principal to the peer-reviewer allowlist.

```clarity
(define-public (add-reviewer (reviewer-addr principal))
```

| Parameter      | Type      | Description                            |
|----------------|-----------|----------------------------------------|
| reviewer-addr  | principal | The Stacks address to grant reviewer status |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-AUTHORIZED` (u100) if caller is not the contract owner. `ERR-ALREADY-REVIEWER` (u108) if the address is already registered.

---

#### `remove-reviewer`

Deactivates an existing reviewer. Their historical reviews remain on-chain and continue to contribute to proposal scores.

```clarity
(define-public (remove-reviewer (reviewer-addr principal))
```

| Parameter      | Type      | Description                              |
|----------------|-----------|------------------------------------------|
| reviewer-addr  | principal | The Stacks address to deactivate         |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-AUTHORIZED` (u100), `ERR-NOT-A-REVIEWER` (u103) if the address has never been registered or is already inactive.

---

#### `open-for-review`

Transitions a Pending proposal to the Under Review state, enabling peer reviews and votes.

```clarity
(define-public (open-for-review (proposal-id uint))
```

| Parameter   | Type | Description                         |
|-------------|------|-------------------------------------|
| proposal-id | uint | The unique identifier of the proposal |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-AUTHORIZED` (u100), `ERR-PROPOSAL-NOT-FOUND` (u101), `ERR-WRONG-STATUS` (u105) if not in Pending state.

---

#### `approve-proposal`

Approves a proposal that is Under Review and satisfies all four governance thresholds. This is a validation-only state transition; funds are not disbursed until `distribute-grant` is called.

```clarity
(define-public (approve-proposal (proposal-id uint))
```

| Parameter   | Type | Description                         |
|-------------|------|-------------------------------------|
| proposal-id | uint | The unique identifier of the proposal |

**Returns:** `(ok true)` on success.

**Errors:**
- `ERR-NOT-AUTHORIZED` (u100)
- `ERR-PROPOSAL-NOT-FOUND` (u101)
- `ERR-WRONG-STATUS` (u105) if not Under Review
- `ERR-NOT-ENOUGH-REVIEWS` (u111) if fewer than 2 reviews submitted
- `ERR-NOT-ENOUGH-VOTES` (u112) if fewer than 3 votes cast
- `ERR-SCORE-THRESHOLD-NOT-MET` (u113) if average score is below 6.0
- `ERR-VOTE-THRESHOLD-NOT-MET` (u114) if fewer than 51 percent voted in favour

---

#### `reject-proposal`

Rejects a proposal in either the Pending or Under Review state.

```clarity
(define-public (reject-proposal (proposal-id uint))
```

| Parameter   | Type | Description                         |
|-------------|------|-------------------------------------|
| proposal-id | uint | The unique identifier of the proposal |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-AUTHORIZED` (u100), `ERR-PROPOSAL-NOT-FOUND` (u101), `ERR-WRONG-STATUS` (u105).

---

#### `distribute-grant`

Transfers the requested grant amount in micro-STX from the contract treasury to the proposer's address. Marks the proposal as Funded and records the block height of disbursement.

```clarity
(define-public (distribute-grant (proposal-id uint))
```

| Parameter   | Type | Description                         |
|-------------|------|-------------------------------------|
| proposal-id | uint | The unique identifier of the proposal |

**Returns:** `(ok amount)` where `amount` is the micro-STX transferred.

**Errors:** `ERR-NOT-AUTHORIZED` (u100), `ERR-PROPOSAL-NOT-FOUND` (u101), `ERR-WRONG-STATUS` (u105) if not Approved, `ERR-INSUFFICIENT-FUNDS` (u107) if the treasury balance is below the requested amount.

---

### Researcher Functions

---

#### `submit-proposal`

Registers a new funding proposal. The proposal is created in the Pending state with a unique auto-incremented ID.

```clarity
(define-public (submit-proposal
    (title (string-ascii 100))
    (description (string-ascii 500))
    (requested-amount uint))
```

| Parameter        | Type              | Description                                         |
|------------------|-------------------|-----------------------------------------------------|
| title            | string-ascii 100  | Short title of the research proposal                |
| description      | string-ascii 500  | Detailed description of the research and its goals  |
| requested-amount | uint              | Amount of micro-STX requested                       |

**Returns:** `(ok proposal-id)` where `proposal-id` is the newly assigned identifier.

**Errors:** `ERR-EMPTY-FIELD` (u115) if title or description is empty. `ERR-INVALID-AMOUNT` (u110) if `requested-amount` is zero.

---

### Peer Reviewer Functions

---

#### `submit-review`

Submits a scored peer review for a proposal in the Under Review state. Each reviewer may submit exactly one review per proposal. Self-review is prohibited.

```clarity
(define-public (submit-review
    (proposal-id uint)
    (score uint)
    (comments (string-ascii 500)))
```

| Parameter   | Type              | Description                                      |
|-------------|-------------------|--------------------------------------------------|
| proposal-id | uint              | The proposal to review                           |
| score       | uint              | Integer score between 1 and 10 (inclusive)       |
| comments    | string-ascii 500  | Written assessment and justification             |

**Returns:** `(ok true)` on success.

**Errors:**
- `ERR-NOT-A-REVIEWER` (u103) if caller is not an active reviewer
- `ERR-PROPOSAL-NOT-FOUND` (u101)
- `ERR-WRONG-STATUS` (u105) if proposal is not Under Review
- `ERR-SELF-REVIEW` (u109) if caller is the proposer
- `ERR-INVALID-SCORE` (u104) if score is outside 1-10
- `ERR-ALREADY-REVIEWED` (u102) if caller has already reviewed this proposal

---

### Community Governance Functions

---

#### `cast-vote`

Casts a governance vote on a proposal in the Under Review state. Each address may vote once per proposal. Proposers cannot vote on their own proposals.

```clarity
(define-public (cast-vote (proposal-id uint) (in-favour bool))
```

| Parameter   | Type | Description                                         |
|-------------|------|-----------------------------------------------------|
| proposal-id | uint | The proposal to vote on                             |
| in-favour   | bool | `true` for approval, `false` to oppose              |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-PROPOSAL-NOT-FOUND` (u101), `ERR-WRONG-STATUS` (u105), `ERR-SELF-REVIEW` (u109) if caller is the proposer, `ERR-ALREADY-VOTED` (u106).

---

#### `deposit-funds`

Transfers STX from the caller into the contract treasury to fund future grants. Open to any principal.

```clarity
(define-public (deposit-funds (amount uint))
```

| Parameter | Type | Description                            |
|-----------|------|----------------------------------------|
| amount    | uint | micro-STX to deposit into the treasury |

**Returns:** `(ok amount)` on success.

**Errors:** `ERR-INVALID-AMOUNT` (u110) if amount is zero.

---

### Read-Only Functions

---

#### `get-proposal`

Returns the full state of a proposal, or `none` if not found.

```clarity
(define-read-only (get-proposal (proposal-id uint))
```

**Returns:** `(optional { proposer, title, description, requested-amount, status, total-score, review-count, vote-count, votes-in-favour, created-at, funded-at })`

---

#### `get-review`

Returns a specific peer review record.

```clarity
(define-read-only (get-review (proposal-id uint) (reviewer principal))
```

**Returns:** `(optional { score, comments, submitted-at })`

---

#### `get-reviewer-info`

Returns the activity record for a registered reviewer address.

```clarity
(define-read-only (get-reviewer-info (reviewer-addr principal))
```

**Returns:** `(optional { active, reviews-submitted })`

---

#### `get-vote`

Returns a principal's vote on a specific proposal.

```clarity
(define-read-only (get-vote (proposal-id uint) (voter principal))
```

**Returns:** `(optional { in-favour, voted-at })`

---

#### `get-proposal-score`

Returns the current average score for a proposal scaled by 10. A return value of `75` represents an average of 7.5.

```clarity
(define-read-only (get-proposal-score (proposal-id uint))
```

**Returns:** `(ok uint)` or `ERR-PROPOSAL-NOT-FOUND`.

---

#### `check-approval-eligibility`

Returns a detailed breakdown of whether a proposal currently meets each of the four approval criteria. Useful for querying eligibility before calling `approve-proposal`.

```clarity
(define-read-only (check-approval-eligibility (proposal-id uint))
```

**Returns:**

```clarity
(ok {
  has-min-reviews:       bool,   ;; true if review-count >= 2
  has-min-votes:         bool,   ;; true if vote-count >= 3
  meets-score-threshold: bool,   ;; true if avg score >= 6.0
  meets-vote-threshold:  bool,   ;; true if >= 51% in favour
  current-avg-score:     uint,   ;; scaled by 10 (e.g. 65 = 6.5)
  vote-percentage:       uint    ;; percentage of in-favour votes (0-100)
})
```

---

#### `get-treasury-balance`

Returns the current STX balance tracked in the treasury variable (micro-STX).

```clarity
(define-read-only (get-treasury-balance)
```

**Returns:** `uint`

---

#### `get-proposal-count`

Returns the total number of proposals ever submitted.

```clarity
(define-read-only (get-proposal-count)
```

**Returns:** `uint`

---

#### `get-reviewer-count`

Returns the total number of reviewer addresses registered (including inactive ones).

```clarity
(define-read-only (get-reviewer-count)
```

**Returns:** `uint`

---

#### `get-contract-owner`

Returns the principal that deployed and controls this contract.

```clarity
(define-read-only (get-contract-owner)
```

**Returns:** `principal`

---

## Proposal Lifecycle

```
[Pending] ──(open-for-review)──> [Under Review] ──(approve-proposal)──> [Approved] ──(distribute-grant)──> [Funded]
    |                                  |
    └──(reject-proposal)──────────────> [Rejected]
```

| Status Code | Name         | Description                                                       |
|-------------|--------------|-------------------------------------------------------------------|
| u0          | Pending      | Proposal submitted, awaiting owner to open for review             |
| u1          | Under Review | Active review and voting phase                                    |
| u2          | Approved     | Passed all thresholds, awaiting grant distribution                |
| u3          | Rejected     | Rejected by the contract owner                                    |
| u4          | Funded       | Grant disbursed; proposal complete                                |

---

## Governance Thresholds

| Threshold               | Value  | Description                                                     |
|-------------------------|--------|-----------------------------------------------------------------|
| Minimum reviews         | 2      | At least 2 distinct peer reviews must be submitted              |
| Minimum votes           | 3      | At least 3 community votes must be cast                         |
| Score approval threshold | 6.0   | Average peer review score must be >= 6.0 (stored as 60 x10)    |
| Vote approval threshold | 51%    | At least 51 percent of votes must be in favour                  |

All four thresholds are evaluated atomically inside `approve-proposal`. A proposal that fails any single criterion cannot advance to the Approved state.

### Score Calculation

Scores are accumulated as a running total in `total-score`. The average is calculated as:

```
average = (total-score * 10) / review-count
```

This produces an integer result scaled by 10 to preserve one decimal of precision without floating-point arithmetic. For example:
- 3 reviews with scores 7, 8, 6: total = 21, average = (21 * 10) / 3 = 70, representing 7.0
- The approval threshold of 60 represents a minimum average of 6.0

---

## Error Reference

| Constant                      | Code | Meaning                                                       |
|-------------------------------|------|---------------------------------------------------------------|
| ERR-NOT-AUTHORIZED            | u100 | Caller is not the contract owner                              |
| ERR-PROPOSAL-NOT-FOUND        | u101 | No proposal exists with the given ID                          |
| ERR-ALREADY-REVIEWED          | u102 | Reviewer has already submitted a review for this proposal     |
| ERR-NOT-A-REVIEWER            | u103 | Caller is not an active, registered reviewer                  |
| ERR-INVALID-SCORE             | u104 | Score is outside the 1-10 range                               |
| ERR-WRONG-STATUS              | u105 | Proposal is not in the required state for this operation      |
| ERR-ALREADY-VOTED             | u106 | Caller has already voted on this proposal                     |
| ERR-INSUFFICIENT-FUNDS        | u107 | Treasury balance is below the requested grant amount          |
| ERR-ALREADY-REVIEWER          | u108 | Address is already registered as a reviewer                   |
| ERR-SELF-REVIEW               | u109 | Proposers cannot review or vote on their own proposals        |
| ERR-INVALID-AMOUNT            | u110 | Amount must be greater than zero                              |
| ERR-NOT-ENOUGH-REVIEWS        | u111 | Fewer than 2 reviews have been submitted                      |
| ERR-NOT-ENOUGH-VOTES          | u112 | Fewer than 3 votes have been cast                             |
| ERR-SCORE-THRESHOLD-NOT-MET   | u113 | Average review score is below 6.0                             |
| ERR-VOTE-THRESHOLD-NOT-MET    | u114 | Fewer than 51 percent of votes are in favour                  |
| ERR-EMPTY-FIELD               | u115 | Title or description field is empty                           |

---

## Deployment Guide

### Running Tests

Run the full test suite against a simulated network:

```bash
cd FundScholar_contract
npm test
```

Run with coverage and cost analysis:

```bash
npm run test:report
```

Watch mode for active development:

```bash
npm run test:watch
```

### Deploying to Devnet

Start a local Devnet environment:

```bash
clarinet integrate
```

This spins up a local Stacks blockchain using the configuration in `settings/Devnet.toml`. The contract owner address is the deployer wallet configured in Devnet.toml.

### Deploying to Testnet

Configure your deployer wallet in `settings/Testnet.toml`, then use the Hiro wallet or the Stacks CLI to broadcast the contract:

```bash
clarinet deployments generate --low-cost --testnet
clarinet deployments apply -p deployments/<generated-plan>.yaml
```

Alternatively, use the Hiro Platform at [platform.hiro.so](https://platform.hiro.so) to deploy directly from the Clarinet project.

### Deploying to Mainnet

1. Ensure `settings/Mainnet.toml` contains the correct deployer principal.
2. Generate and review the deployment plan:

```bash
clarinet deployments generate --low-cost --mainnet
```

3. Verify the plan, then apply:

```bash
clarinet deployments apply -p deployments/<generated-plan>.yaml
```

After deployment, the deployer address becomes the immutable `CONTRACT-OWNER`. There is no owner transfer mechanism in this version of the contract, so use a secure, recoverable address.

### Post-Deployment Setup

Once deployed, the following steps are recommended before opening the contract to the public:

1. **Fund the treasury** by calling `deposit-funds` with the initial grant pool.
2. **Add peer reviewers** by calling `add-reviewer` for each trusted academic reviewer.
3. **Verify setup** by calling `get-contract-owner`, `get-treasury-balance`, and `get-reviewer-count` to confirm state.

---

## Security Notes

**Immutable Contract Owner**
The contract owner is set to `tx-sender` at deployment time and cannot be changed. Losing access to the deployment wallet means permanently losing the ability to add reviewers, advance proposals, approve grants, and distribute funds. Deploy from a secure, backed-up address.

**No Owner Transfer Mechanism**
There is intentionally no function to transfer ownership. This eliminates the risk of ownership being transferred to a malicious principal but also means operational continuity depends entirely on the security of the deployer address.

**Treasury Custody**
All STX held in the treasury is custodied by the contract itself. The contract owner can only disburse funds to approved proposers via `distribute-grant`; there is no general withdrawal function that allows arbitrary extraction of treasury funds.

**Reviewer Deactivation Does Not Invalidate Past Reviews**
When a reviewer is deactivated via `remove-reviewer`, their previously submitted review scores remain in the `total-score` tally. Only their ability to submit future reviews is revoked. This is by design to prevent retroactive score manipulation, but administrators should be aware that removing a reviewer does not alter a proposal's score history.

**Single Vote and Single Review Per Address**
The contract enforces one vote and one review per address per proposal. These are not currently Sybil-resistant at the identity layer; a single actor controlling multiple Stacks addresses can bypass this constraint. For production deployments with significant grant values, off-chain identity verification or on-chain reputation mechanisms should be considered.

**Proposal Amounts Are Not Capped**
There is no upper bound on the `requested-amount` in a proposal. A proposer can request an amount exceeding the treasury balance. The contract will allow the proposal to proceed through review and voting but `distribute-grant` will fail with `ERR-INSUFFICIENT-FUNDS` if the treasury cannot cover the payout at distribution time.

**Integer Arithmetic for Score Averaging**
The score average is computed using integer division. Results are scaled by a factor of 10, meaning precision is limited to one decimal place. Any fractional remainder beyond one decimal place is truncated, not rounded. This is a known and accepted property of the implementation.

**No Timeouts or Expiration**
Proposals do not expire. A proposal can remain in the Under Review state indefinitely if the owner does not advance or reject it. Similarly, there is no deadline for peer reviewers or voters. Governance coordination is assumed to happen off-chain.

**Clarity Safety**
Clarity's design eliminates entire categories of Solidity vulnerabilities: there are no reentrancy risks (Clarity does not allow contract calls to re-enter the calling contract), no integer overflow/underflow (Clarity uses checked arithmetic), and no ambiguous execution paths. All functions are either explicitly public or private.
