# SyllabusDAO

SyllabusDAO is a decentralized autonomous organization built on the Stacks blockchain that democratizes curriculum development. It enables educators, students, reviewers, and institutional stakeholders to collectively govern course design and pedagogy standards through on-chain proposals, token-weighted voting, and transparent execution of governance decisions.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
- [Governance Parameters](#governance-parameters)
- [Roles](#roles)
- [Proposal Types](#proposal-types)
- [Error Codes](#error-codes)
- [Contract Functions](#contract-functions)
  - [Membership](#membership-functions)
  - [Proposals](#proposal-functions)
  - [Treasury](#treasury-functions)
  - [Course Management](#course-management-functions)
  - [Pedagogy Standards](#pedagogy-standards-functions)
  - [Read-Only](#read-only-functions)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Governance Workflow](#governance-workflow)
- [Security Considerations](#security-considerations)

---

## Overview

SyllabusDAO replaces centralized curriculum committees with a transparent, stake-weighted governance system. Any educator or stakeholder can join the DAO, stake STX to acquire voting power, propose changes to the course catalogue or pedagogy standards, and vote on active proposals. Passed proposals are executed on-chain, making their effects immediate and auditable.

---

## Features

- **Stake-weighted voting** — Voting power scales with staked STX and is amplified by a reputation multiplier (up to 3x for highly-endorsed contributors).
- **Multi-role membership** — Four distinct roles (Educator, Student, Stakeholder, Reviewer) allow granular governance participation.
- **Proposal lifecycle** — Full proposal lifecycle: submission, open voting, execution, and cancellation, all enforced on-chain.
- **Seven proposal types** — Covering course creation, course updates, course removal, standard creation, standard updates, parameter changes, and treasury grants.
- **On-chain course catalogue** — Courses are versioned records stored in a Clarity map, gated behind approved proposals.
- **Pedagogy standards registry** — A versioned registry of pedagogy standards that courses can reference.
- **Course endorsements** — Members may endorse courses once; each endorsement increases the course creator's reputation and recalculates their voting power.
- **Time-locked unstaking** — A configurable lock period (default ~20 days) prevents stake withdrawal immediately after voting.
- **On-chain treasury** — A shared STX treasury funded by any contributor and disbursed via governance-approved grant proposals.
- **Tunable governance parameters** — Voting period, quorum threshold, approval threshold, and minimum proposal stake are all adjustable through parameter-change proposals without redeploying the contract.

---

## Architecture

```
SyllabusDAO
├── Membership & Staking
│   ├── members map          (principal → member record)
│   └── total-staked var
├── Governance
│   ├── proposals map        (uint → proposal record)
│   ├── vote-records map     ({proposal-id, voter} → vote detail)
│   └── governance param vars
├── Course Catalogue
│   ├── courses map          (uint → course record)
│   └── course-endorsements  ({course-id, endorser} → bool)
└── Pedagogy Standards
    └── standards map        (uint → standard record)
```

All state mutations that affect the course catalogue or standards registry require a prior, on-chain-executed proposal. Parameter changes and treasury grants are applied automatically during `execute-proposal`.

---

## Governance Parameters

| Parameter | Default | Description |
|---|---|---|
| `VOTING-PERIOD-BLOCKS` | 1440 blocks (~10 days) | Duration a proposal accepts votes |
| `MIN-PROPOSAL-STAKE` | 1,000,000 uSTX (1 STX) | Minimum stake required to submit a proposal |
| `QUORUM-PERCENT` | 20% | Share of total staked voting power that must participate |
| `APPROVAL-PERCENT` | 60% | Share of yes/(yes+no) votes required to pass |
| `STAKE-LOCK-BLOCKS` | 2880 blocks (~20 days) | Cooldown after requesting an unstake |

All parameters except `STAKE-LOCK-BLOCKS` are tunable at runtime via a `PROPOSAL-TYPE-PARAM-CHANGE` proposal.

---

## Roles

| Constant | Value | Description |
|---|---|---|
| `ROLE-EDUCATOR` | 1 | Course designers and instructors |
| `ROLE-STUDENT` | 2 | Learners participating in governance |
| `ROLE-STAKEHOLDER` | 3 | Industry partners and institutional actors |
| `ROLE-REVIEWER` | 4 | Curriculum auditors and quality reviewers |

All roles have equal access to staking, voting, and proposal submission. Role values are stored on-chain and may be used by front-ends or future contract extensions to restrict certain actions.

---

## Proposal Types

| Constant | Value | Effect |
|---|---|---|
| `PROPOSAL-TYPE-ADD-COURSE` | 1 | Authorizes creation of a new course |
| `PROPOSAL-TYPE-UPDATE-COURSE` | 2 | Authorizes updates to an existing course |
| `PROPOSAL-TYPE-REMOVE-COURSE` | 3 | Authorizes locking (archiving) a course |
| `PROPOSAL-TYPE-ADD-STANDARD` | 4 | Authorizes creation of a new pedagogy standard |
| `PROPOSAL-TYPE-UPDATE-STANDARD` | 5 | Authorizes updates to an existing standard |
| `PROPOSAL-TYPE-PARAM-CHANGE` | 6 | Changes a governance parameter immediately on execution |
| `PROPOSAL-TYPE-GRANT` | 7 | Disburses STX from the treasury to a recipient |

---

## Error Codes

| Constant | Code | Meaning |
|---|---|---|
| `ERR-NOT-AUTHORIZED` | u100 | Caller lacks permission for this action |
| `ERR-ALREADY-MEMBER` | u101 | Principal is already a DAO member |
| `ERR-NOT-MEMBER` | u102 | Principal is not a DAO member |
| `ERR-INVALID-PROPOSAL` | u103 | Proposal type, title, or parameters are invalid |
| `ERR-PROPOSAL-NOT-FOUND` | u104 | No proposal exists with the given ID |
| `ERR-ALREADY-VOTED` | u105 | Caller has already voted on this proposal |
| `ERR-VOTING-CLOSED` | u106 | Voting period has ended or proposal is inactive |
| `ERR-VOTING-OPEN` | u107 | Voting period is still active; execution blocked |
| `ERR-PROPOSAL-EXECUTED` | u108 | Proposal has already been executed or cancelled |
| `ERR-QUORUM-NOT-MET` | u109 | Participation threshold was not reached |
| `ERR-PROPOSAL-REJECTED` | u110 | Approval threshold was not reached |
| `ERR-INVALID-AMOUNT` | u111 | Amount is zero, negative, or exceeds available balance |
| `ERR-COURSE-NOT-FOUND` | u112 | No course (or standard) exists with the given ID |
| `ERR-COURSE-LOCKED` | u113 | Course is archived; mutations are forbidden |
| `ERR-INSUFFICIENT-STAKE` | u114 | Staked amount is below the required minimum |
| `ERR-ALREADY-ENDORSED` | u115 | Caller has already endorsed this course |
| `ERR-STAKE-LOCKED` | u116 | An unstake request is pending or the lock period has not elapsed |

---

## Contract Functions

### Membership Functions

---

#### `join-dao`

```
(join-dao (role uint)) -> (response bool uint)
```

Registers the caller as a new DAO member. Assigns initial reputation of 10 and zero voting power.

| Parameter | Type | Description |
|---|---|---|
| `role` | uint | Member role: 1 = Educator, 2 = Student, 3 = Stakeholder, 4 = Reviewer |

Preconditions: Caller must not already be a member. Role must be between 1 and 4.

---

#### `stake-tokens`

```
(stake-tokens (amount uint)) -> (response uint uint)
```

Transfers STX from the caller to the contract and increases their stake and voting power. Voting power is computed as `stake * reputation-multiplier`.

| Parameter | Type | Description |
|---|---|---|
| `amount` | uint | Amount of uSTX to stake (must be greater than 0) |

Returns the caller's updated total stake on success.

---

#### `request-unstake`

```
(request-unstake (amount uint)) -> (response bool uint)
```

Initiates a time-locked unstake request. The caller cannot submit another request while one is pending. Voting power and stake are not yet reduced at this stage.

| Parameter | Type | Description |
|---|---|---|
| `amount` | uint | Amount of uSTX to queue for withdrawal |

---

#### `finalize-unstake`

```
(finalize-unstake) -> (response uint uint)
```

Completes a pending unstake request after the lock period (`STAKE-LOCK-BLOCKS`) has elapsed. Returns the withdrawn amount and reduces the caller's stake and voting power.

No parameters.

---

### Proposal Functions

---

#### `submit-proposal`

```
(submit-proposal
  (proposal-type   uint)
  (title           (string-ascii 100))
  (description     (string-ascii 500))
  (target-id       uint)
  (param-key       (string-ascii 50))
  (param-value     uint)
  (grant-recipient principal)
  (grant-amount    uint))
-> (response uint uint)
```

Creates a new governance proposal and opens the voting window immediately. Returns the new proposal ID.

| Parameter | Type | Description |
|---|---|---|
| `proposal-type` | uint | One of the seven proposal type constants (1–7) |
| `title` | string-ascii 100 | Human-readable proposal title (non-empty) |
| `description` | string-ascii 500 | Full description of the proposed change |
| `target-id` | uint | ID of the course or standard targeted by this proposal; 0 for generic proposals |
| `param-key` | string-ascii 50 | Governance parameter name for type-6 proposals: `"voting-period"`, `"quorum-pct"`, `"approval-pct"`, or `"min-stake"` |
| `param-value` | uint | New value for the parameter (type-6 only) |
| `grant-recipient` | principal | Recipient address for type-7 grant proposals |
| `grant-amount` | uint | uSTX amount to disburse for type-7 grant proposals |

Preconditions: Caller must be a member with stake >= `param-min-stake`.

---

#### `cast-vote`

```
(cast-vote (proposal-id uint) (vote uint)) -> (response bool uint)
```

Records the caller's vote on an open proposal, weighted by their current voting power.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | uint | ID of the proposal to vote on |
| `vote` | uint | 1 = Yes, 2 = No, 3 = Abstain |

Preconditions: Proposal must be open. Caller must not have already voted. Caller must have voting power > 0.

---

#### `execute-proposal`

```
(execute-proposal (proposal-id uint)) -> (response bool uint)
```

Finalizes a proposal after its voting window has closed. Verifies quorum and approval thresholds. For type-6 proposals, applies the parameter change immediately. For type-7 proposals, transfers STX from the treasury to the recipient. For all other types, marks the proposal as passed so that course/standard mutation functions can reference it.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | uint | ID of the proposal to execute |

Preconditions: Voting window must be closed. Proposal must not be executed or cancelled. Quorum and approval thresholds must be satisfied.

---

#### `cancel-proposal`

```
(cancel-proposal (proposal-id uint)) -> (response bool uint)
```

Cancels a proposal before it is executed. Only the original proposer or the contract owner may cancel.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | uint | ID of the proposal to cancel |

---

### Treasury Functions

---

#### `fund-treasury`

```
(fund-treasury (amount uint)) -> (response uint uint)
```

Transfers STX from the caller into the DAO treasury. Open to any principal, not just members. Returns the updated treasury balance.

| Parameter | Type | Description |
|---|---|---|
| `amount` | uint | Amount of uSTX to deposit (must be greater than 0) |

---

### Course Management Functions

All course-mutating functions require a reference to an already-executed, passed proposal of the matching type.

---

#### `create-course`

```
(create-course
  (title        (string-ascii 100))
  (description  (string-ascii 500))
  (level        (string-ascii 50))
  (credits      uint)
  (standard-ids (list 10 uint))
  (proposal-id  uint))
-> (response uint uint)
```

Registers a new course in the on-chain catalogue. Returns the new course ID.

| Parameter | Type | Description |
|---|---|---|
| `title` | string-ascii 100 | Course title |
| `description` | string-ascii 500 | Course description |
| `level` | string-ascii 50 | Academic level (e.g., "Undergraduate", "Graduate") |
| `credits` | uint | Credit hours |
| `standard-ids` | list of up to 10 uint | IDs of pedagogy standards this course follows |
| `proposal-id` | uint | ID of an executed, passed `PROPOSAL-TYPE-ADD-COURSE` proposal |

Preconditions: The referenced proposal must be executed, passed, of type `ADD-COURSE`, and the caller must be the original proposer.

---

#### `update-course`

```
(update-course
  (course-id    uint)
  (title        (string-ascii 100))
  (description  (string-ascii 500))
  (level        (string-ascii 50))
  (credits      uint)
  (standard-ids (list 10 uint))
  (proposal-id  uint))
-> (response bool uint)
```

Updates the metadata of an existing, unlocked course. Increments the course version counter.

| Parameter | Type | Description |
|---|---|---|
| `course-id` | uint | ID of the course to update |
| `title` | string-ascii 100 | New course title |
| `description` | string-ascii 500 | New course description |
| `level` | string-ascii 50 | New academic level |
| `credits` | uint | New credit hours |
| `standard-ids` | list of up to 10 uint | Updated list of standard IDs |
| `proposal-id` | uint | ID of an executed, passed `PROPOSAL-TYPE-UPDATE-COURSE` proposal targeting this course |

---

#### `lock-course`

```
(lock-course (course-id uint) (proposal-id uint)) -> (response bool uint)
```

Archives a course by setting its `locked` flag to `true`. Locked courses cannot be updated or endorsed.

| Parameter | Type | Description |
|---|---|---|
| `course-id` | uint | ID of the course to lock |
| `proposal-id` | uint | ID of an executed, passed `PROPOSAL-TYPE-REMOVE-COURSE` proposal targeting this course |

---

#### `endorse-course`

```
(endorse-course (course-id uint)) -> (response bool uint)
```

Records a single endorsement from the caller for a course. Each endorsement increments the course's endorsement counter, increases the course creator's reputation by 1, and recalculates the creator's voting power. Each member may endorse a given course only once.

| Parameter | Type | Description |
|---|---|---|
| `course-id` | uint | ID of the course to endorse |

Preconditions: Caller must be a member. Course must exist and not be locked. Caller must not have previously endorsed this course.

---

### Pedagogy Standards Functions

---

#### `create-standard`

```
(create-standard
  (title       (string-ascii 100))
  (description (string-ascii 500))
  (category    (string-ascii 50))
  (proposal-id uint))
-> (response uint uint)
```

Registers a new pedagogy standard. Returns the new standard ID.

| Parameter | Type | Description |
|---|---|---|
| `title` | string-ascii 100 | Standard title |
| `description` | string-ascii 500 | Standard description |
| `category` | string-ascii 50 | Classification category (e.g., "Assessment", "Delivery") |
| `proposal-id` | uint | ID of an executed, passed `PROPOSAL-TYPE-ADD-STANDARD` proposal |

Preconditions: The referenced proposal must be executed, passed, of type `ADD-STANDARD`, and the caller must be the original proposer.

---

#### `update-standard`

```
(update-standard
  (standard-id uint)
  (title       (string-ascii 100))
  (description (string-ascii 500))
  (category    (string-ascii 50))
  (proposal-id uint))
-> (response bool uint)
```

Updates an existing, active pedagogy standard. Increments the standard version counter.

| Parameter | Type | Description |
|---|---|---|
| `standard-id` | uint | ID of the standard to update |
| `title` | string-ascii 100 | New title |
| `description` | string-ascii 500 | New description |
| `category` | string-ascii 50 | New category |
| `proposal-id` | uint | ID of an executed, passed `PROPOSAL-TYPE-UPDATE-STANDARD` proposal targeting this standard |

---

#### `deactivate-standard`

```
(deactivate-standard (standard-id uint) (proposal-id uint)) -> (response bool uint)
```

Deactivates a pedagogy standard. Deactivated standards can no longer be updated.

| Parameter | Type | Description |
|---|---|---|
| `standard-id` | uint | ID of the standard to deactivate |
| `proposal-id` | uint | ID of an executed, passed `PROPOSAL-TYPE-REMOVE-COURSE` proposal targeting this standard |

---

### Read-Only Functions

---

#### `get-member`

```
(get-member (addr principal)) -> (optional {...})
```

Returns the full member record for a principal, or `none` if not a member. The record includes role, stake, voting power, reputation, join block, proposal count, vote count, and any pending unstake request.

---

#### `get-proposal`

```
(get-proposal (proposal-id uint)) -> (optional {...})
```

Returns the full proposal record for a given ID, or `none` if not found. Includes all vote tallies, block windows, execution status, and proposal metadata.

---

#### `get-vote`

```
(get-vote (proposal-id uint) (voter principal)) -> (optional {...})
```

Returns the vote record (choice, weight, block height) cast by a specific voter on a specific proposal, or `none` if no vote was cast.

---

#### `get-course`

```
(get-course (course-id uint)) -> (optional {...})
```

Returns the full course record including title, description, level, credits, associated standard IDs, version, lock status, creation block, update block, and endorsement count.

---

#### `get-standard`

```
(get-standard (standard-id uint)) -> (optional {...})
```

Returns the full pedagogy standard record including title, description, category, version, active status, and creation block.

---

#### `get-dao-stats`

```
(get-dao-stats) -> {...}
```

Returns a summary of DAO state: member count, proposal count, course count, standard count, total staked uSTX, and treasury balance.

---

#### `get-governance-params`

```
(get-governance-params) -> {...}
```

Returns the current values of all tunable governance parameters: voting period, quorum percentage, approval percentage, and minimum proposal stake.

---

#### `is-proposal-passing`

```
(is-proposal-passing (proposal-id uint)) -> {...}
```

Returns a live snapshot of a proposal's status: whether quorum is currently met, whether the approval threshold is currently met, and whether the voting window is still open.

---

#### `has-endorsed`

```
(has-endorsed (course-id uint) (addr principal)) -> bool
```

Returns `true` if the given principal has already endorsed the given course, `false` otherwise.

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later

### Install Clarinet

```bash
brew install clarinet
```

Or using the installer script on Linux:

```bash
curl -L https://www.clarinet.io/install.sh | bash
```

Verify the installation:

```bash
clarinet --version
```

### Clone and Initialize the Project

```bash
git clone <your-repository-url>
cd syllabus-dao
clarinet check
```

`clarinet check` parses all Clarity contracts and reports any syntax or type errors. A clean run confirms the contract is valid.

---

## Testing

### Run the Test Suite

```bash
clarinet test
```

### Run the Console for Manual Interaction

```bash
clarinet console
```

Inside the console you can call functions directly against a simulated chain:

```clarity
(contract-call? .syllabus-dao join-dao u1)
(contract-call? .syllabus-dao stake-tokens u5000000)
(contract-call? .syllabus-dao get-dao-stats)
```

### Useful Console Sequences

**Submit and vote on a proposal:**

```clarity
;; Join as an educator
(contract-call? .syllabus-dao join-dao u1)

;; Stake 2 STX
(contract-call? .syllabus-dao stake-tokens u2000000)

;; Submit an add-course proposal
(contract-call? .syllabus-dao submit-proposal u1 "Intro to Blockchain" "Foundations of decentralized systems" u0 "" u0 'ST000000000000000000002AMW42H u0)

;; Vote yes on proposal 1
(contract-call? .syllabus-dao cast-vote u1 u1)
```

---

## Deployment

### Deploy to Devnet (Local)

Start a local Stacks devnet:

```bash
clarinet integrate
```

This spins up a local Bitcoin and Stacks node along with the Stacks API and Explorer. Contracts are automatically deployed from the `Clarinet.toml` configuration.

### Deploy to Testnet

1. Configure your deployer account in `settings/Testnet.toml` with a funded testnet address.

2. Deploy using the Clarinet deployment plan:

```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

3. Confirm the deployment by looking up your contract on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Deploy to Mainnet

1. Configure your deployer account in `settings/Mainnet.toml` with a funded mainnet address. Ensure the account holds enough STX to cover deployment fees.

2. Generate and review the mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Inspect the generated plan file in `deployments/` before applying.

4. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

5. Verify on the [Stacks Explorer](https://explorer.hiro.so/).

### Clarinet.toml Reference Entry

```toml
[contracts.syllabus-dao]
path = "contracts/syllabus-dao.clar"
clarity_version = 2
epoch = "2.5"
```

---

## Governance Workflow

The following end-to-end sequence illustrates how a new course enters the catalogue:

1. **Join** — Call `join-dao` with your chosen role.
2. **Stake** — Call `stake-tokens` with enough uSTX to meet `param-min-stake` (default 1 STX).
3. **Propose** — Call `submit-proposal` with type `u1` (ADD-COURSE) and a descriptive title and description. Record the returned proposal ID.
4. **Vote** — All staked members call `cast-vote` with the proposal ID and their choice (1/2/3) during the voting window.
5. **Execute** — After the voting window closes, any caller invokes `execute-proposal`. The contract checks quorum and approval thresholds and marks the proposal as passed.
6. **Create** — The original proposer calls `create-course`, passing the metadata and the executed proposal ID. The course is written to the on-chain catalogue.
7. **Endorse** — Other members call `endorse-course` to signal quality. Endorsements increase the creator's reputation and their future voting power.

For parameter changes (type `u6`), the new value is applied automatically during step 5. For treasury grants (type `u7`), the STX transfer to the recipient occurs automatically during step 5.

---

## Security Considerations

- **Stake before voting closes** — Voting power is read at vote-cast time. Staking after submitting a vote has no retroactive effect.
- **Unstake lock period** — The `STAKE-LOCK-BLOCKS` constant (2880 blocks, ~20 days) is hardcoded and cannot be changed by governance. This prevents flash-stake attacks around vote finalization.
- **Proposal authorization** — `create-course` and `create-standard` verify that the caller is the original proposer of the referenced proposal, preventing unauthorized parties from claiming an approved proposal.
- **Treasury safety** — `apply-grant` asserts that the requested amount does not exceed the recorded treasury balance before issuing the STX transfer.
- **One vote per address** — The `vote-records` map enforces a strict one-vote-per-principal-per-proposal constraint.
- **Quorum is stake-proportional** — Quorum is calculated against `total-staked`, not `member-count`, so low participation by small stakers cannot artificially satisfy the threshold.
- **Contract owner** — `CONTRACT-OWNER` is captured at deploy time as `tx-sender`. The owner can cancel proposals but cannot unilaterally modify state, execute proposals, or access the treasury outside of governance.