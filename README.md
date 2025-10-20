# EscrowInvoice

EscrowInvoice is a decentralized invoice protocol with built-in escrow functionality for secure payment holding until delivery confirmation. Built on the Stacks blockchain using Clarity smart contracts, it enables trustless transactions between buyers and sellers with automated fund management and dispute resolution.

## Overview

EscrowInvoice creates a secure payment infrastructure where funds are held in escrow until both parties fulfill their obligations. Sellers create invoices, buyers pay into escrow, and funds are released only after delivery confirmation. The protocol includes a built-in dispute resolution system managed by the contract owner and charges a configurable platform fee.

## Features

- **Escrow-Based Payments**: Funds are held securely in the smart contract until delivery is confirmed
- **Invoice Management**: Create, track, and manage invoices with unique identifiers
- **Multi-Status Workflow**: Support for pending, paid, delivered, completed, disputed, and cancelled states
- **Delivery Confirmation**: Two-step verification process requiring both seller and buyer confirmation
- **Dispute Resolution**: Built-in dispute mechanism with contract owner arbitration
- **Platform Fee System**: Configurable platform fee (default 2%, max 10%) automatically deducted on completion
- **Invoice Tracking**: Separate lists for seller and buyer invoice histories
- **Automatic Fund Distribution**: Smart contract handles fund transfers to sellers and platform fees
- **Cancellation Support**: Sellers can cancel unpaid invoices

## Technical Specifications

### Blockchain Details
- **Blockchain**: Stacks
- **Language**: Clarity
- **Contract Version**: 1.0.0
- **Clarity Version**: 3
- **Epoch**: Latest

### Invoice States
- `STATUS-PENDING (0)`: Invoice created, awaiting payment
- `STATUS-PAID (1)`: Payment received and held in escrow
- `STATUS-DELIVERED (2)`: Seller confirmed delivery
- `STATUS-COMPLETED (3)`: Transaction completed, funds released
- `STATUS-DISPUTED (4)`: Dispute raised by either party
- `STATUS-CANCELLED (5)`: Invoice cancelled by seller

### Data Structures

**Invoice Schema**:
```clarity
{
    seller: principal,
    buyer: principal,
    amount: uint,
    description: (string-utf8 500),
    status: uint,
    created-at: uint,
    paid-at: (optional uint),
    delivered-at: (optional uint),
    completed-at: (optional uint),
    dispute-raised: bool
}
```

**Dispute Schema**:
```clarity
{
    raised-by: principal,
    reason: (string-utf8 500),
    raised-at: uint,
    resolved: bool
}
```

### Error Codes
- `ERR-NOT-AUTHORIZED (100)`: Caller not authorized for this action
- `ERR-INVOICE-NOT-FOUND (101)`: Invoice ID does not exist
- `ERR-INVALID-STATUS (102)`: Invalid status for requested operation
- `ERR-INSUFFICIENT-PAYMENT (103)`: Payment amount insufficient
- `ERR-INVOICE-ALREADY-EXISTS (104)`: Invoice ID already exists
- `ERR-INVALID-AMOUNT (105)`: Amount must be greater than zero
- `ERR-TRANSFER-FAILED (106)`: STX transfer failed
- `ERR-DISPUTE-ALREADY-RAISED (107)`: Dispute already exists for this invoice
- `ERR-NO-DISPUTE (108)`: No dispute found for this invoice

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity runtime for development
- [Node.js](https://nodejs.org/) (v14 or higher)
- [Stacks Wallet](https://www.hiro.so/wallet) for testnet/mainnet deployment

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd EscrowInvoice
```

2. Navigate to the contract directory:
```bash
cd EscrowInvoice_contract
```

3. Install dependencies:
```bash
npm install
```

4. Verify the contract:
```bash
clarinet check
```

5. Run tests (if available):
```bash
clarinet test
```

## Usage Examples

### Creating an Invoice

As a seller, create an invoice for a buyer:

```clarity
(contract-call? .EscrowInvoice create-invoice
    'ST1BUYER_ADDRESS
    u1000000  ;; 1 STX in microSTX
    u"Website development services")
```

Returns the invoice ID on success.

### Paying an Invoice

As a buyer, pay an invoice to escrow:

```clarity
(contract-call? .EscrowInvoice pay-invoice u1)
```

This transfers the invoice amount from the buyer to the contract's escrow.

### Confirming Delivery

As a seller, mark goods/services as delivered:

```clarity
(contract-call? .EscrowInvoice confirm-delivery u1)
```

### Confirming Receipt

As a buyer, confirm receipt and release funds:

```clarity
(contract-call? .EscrowInvoice confirm-receipt u1)
```

This triggers:
- Platform fee transfer to contract owner
- Remaining amount transfer to seller
- Invoice marked as completed

### Raising a Dispute

Either buyer or seller can raise a dispute:

```clarity
(contract-call? .EscrowInvoice raise-dispute
    u1
    u"Product not as described")
```

### Resolving a Dispute

As contract owner, resolve a dispute:

```clarity
;; Refund to buyer
(contract-call? .EscrowInvoice resolve-dispute u1 true)

;; Release to seller
(contract-call? .EscrowInvoice resolve-dispute u1 false)
```

### Cancelling an Invoice

As a seller, cancel an unpaid invoice:

```clarity
(contract-call? .EscrowInvoice cancel-invoice u1)
```

## Contract Functions Documentation

### Read-Only Functions

#### `get-invoice`
Returns invoice details by ID.
- **Parameters**: `invoice-id (uint)`
- **Returns**: `(optional invoice-data)`

#### `get-dispute`
Returns dispute details by invoice ID.
- **Parameters**: `invoice-id (uint)`
- **Returns**: `(optional dispute-data)`

#### `get-seller-invoices`
Returns list of invoice IDs for a seller.
- **Parameters**: `seller (principal)`
- **Returns**: `(list 200 uint)`

#### `get-buyer-invoices`
Returns list of invoice IDs for a buyer.
- **Parameters**: `buyer (principal)`
- **Returns**: `(list 200 uint)`

#### `get-invoice-nonce`
Returns the current invoice counter.
- **Returns**: `uint`

#### `get-platform-fee-percentage`
Returns the current platform fee percentage.
- **Returns**: `uint`

#### `calculate-platform-fee`
Calculates platform fee for a given amount.
- **Parameters**: `amount (uint)`
- **Returns**: `uint`

#### `calculate-seller-amount`
Calculates seller's net amount after platform fee.
- **Parameters**: `amount (uint)`
- **Returns**: `uint`

### Public Functions

#### `create-invoice`
Creates a new invoice.
- **Parameters**:
  - `buyer (principal)`: Buyer's address
  - `amount (uint)`: Invoice amount in microSTX
  - `description (string-utf8 500)`: Invoice description
- **Returns**: `(response uint uint)` - Invoice ID on success
- **Authorization**: Any user (becomes seller)

#### `pay-invoice`
Pay an invoice, transferring funds to escrow.
- **Parameters**: `invoice-id (uint)`
- **Returns**: `(response bool uint)`
- **Authorization**: Invoice buyer only

#### `confirm-delivery`
Mark invoice as delivered.
- **Parameters**: `invoice-id (uint)`
- **Returns**: `(response bool uint)`
- **Authorization**: Invoice seller only

#### `confirm-receipt`
Confirm receipt and release escrowed funds.
- **Parameters**: `invoice-id (uint)`
- **Returns**: `(response bool uint)`
- **Authorization**: Invoice buyer only

#### `raise-dispute`
Raise a dispute for an invoice.
- **Parameters**:
  - `invoice-id (uint)`
  - `reason (string-utf8 500)`: Dispute reason
- **Returns**: `(response bool uint)`
- **Authorization**: Invoice buyer or seller

#### `resolve-dispute`
Resolve a dispute (refund or release).
- **Parameters**:
  - `invoice-id (uint)`
  - `refund-to-buyer (bool)`: True to refund, false to release to seller
- **Returns**: `(response bool uint)`
- **Authorization**: Contract owner only

#### `cancel-invoice`
Cancel a pending invoice.
- **Parameters**: `invoice-id (uint)`
- **Returns**: `(response bool uint)`
- **Authorization**: Invoice seller only

#### `set-platform-fee-percentage`
Update the platform fee percentage.
- **Parameters**: `new-fee (uint)`: New fee percentage (max 10)
- **Returns**: `(response bool uint)`
- **Authorization**: Contract owner only

## Deployment Guide

### Local Development (Devnet)

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy and interact with the contract in the REPL:
```clarity
(contract-call? .EscrowInvoice create-invoice 'ST1... u1000000 u"Test invoice")
```

### Testnet Deployment

1. Configure your testnet settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

3. Verify deployment on [Stacks Explorer Testnet](https://explorer.hiro.so/?chain=testnet)

### Mainnet Deployment

1. Configure your mainnet settings in `settings/Mainnet.toml`

2. Ensure thorough testing on testnet before mainnet deployment

3. Deploy to mainnet:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```

4. Verify deployment on [Stacks Explorer](https://explorer.hiro.so/)

## Security Notes

### Smart Contract Security

- **Escrow Safety**: Funds are held in the contract and can only be released through proper authorization flows
- **Authorization Checks**: All state-changing functions verify caller identity
- **Status Validation**: State transitions are validated to prevent unauthorized actions
- **Immutable Contract Owner**: Contract owner is set at deployment and cannot be changed
- **Platform Fee Cap**: Maximum platform fee is capped at 10% to prevent excessive fees
- **No Emergency Withdrawals**: Only the defined workflows can release escrowed funds

### Best Practices

1. **Amount Validation**: Always verify invoice amounts before creation and payment
2. **Description Clarity**: Provide clear, detailed invoice descriptions (max 500 characters)
3. **Timely Confirmations**: Confirm delivery and receipt promptly to avoid unnecessary disputes
4. **Dispute Documentation**: Provide detailed reasons when raising disputes
5. **Invoice Tracking**: Use `get-seller-invoices` and `get-buyer-invoices` to track your transactions
6. **Status Monitoring**: Check invoice status before attempting operations
7. **Fee Awareness**: Factor in the 2% platform fee when pricing goods/services

### Known Limitations

- **Invoice Limit**: Each user can have up to 200 invoices as seller and 200 as buyer
- **No Partial Payments**: Invoices must be paid in full
- **Single Currency**: Only STX token is supported
- **No Automatic Timeouts**: Disputes require manual resolution by contract owner
- **Description Length**: Invoice and dispute descriptions limited to 500 UTF-8 characters
- **No Invoice Modification**: Once created, invoice amounts and descriptions cannot be changed

### Audit Recommendations

Before production use, consider:
- Third-party security audit of the smart contract
- Extensive testing of all state transitions
- Load testing for concurrent transactions
- Review of dispute resolution processes
- Monitoring and alerting system for unusual activity

## License

This project is provided as-is for educational and commercial purposes. Please review the license file for specific terms and conditions.

## Support

For issues, questions, or contributions, please refer to the project repository.
