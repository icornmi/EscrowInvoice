;; title: EscrowInvoice
;; version: 1.0.0
;; summary: Invoice protocol with built-in escrow functionality for secure payment holding
;; description: This contract manages invoices with escrow functionality, holding payments
;; until delivery confirmation. Supports creation, payment, delivery confirmation, and disputes.

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVOICE-NOT-FOUND (err u101))
(define-constant ERR-INVALID-STATUS (err u102))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u103))
(define-constant ERR-INVOICE-ALREADY-EXISTS (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-TRANSFER-FAILED (err u106))
(define-constant ERR-DISPUTE-ALREADY-RAISED (err u107))
(define-constant ERR-NO-DISPUTE (err u108))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Invoice status constants
(define-constant STATUS-PENDING u0)
(define-constant STATUS-PAID u1)
(define-constant STATUS-DELIVERED u2)
(define-constant STATUS-COMPLETED u3)
(define-constant STATUS-DISPUTED u4)
(define-constant STATUS-CANCELLED u5)

;; Data variables
(define-data-var invoice-nonce uint u0)
(define-data-var platform-fee-percentage uint u2) ;; 2% platform fee

;; Data maps
(define-map invoices
    uint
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
)

(define-map invoice-disputes
    uint
    {
        raised-by: principal,
        reason: (string-utf8 500),
        raised-at: uint,
        resolved: bool
    }
)

;; Track invoices by seller and buyer
(define-map seller-invoices principal (list 200 uint))
(define-map buyer-invoices principal (list 200 uint))

;; Read-only functions

(define-read-only (get-invoice (invoice-id uint))
    (map-get? invoices invoice-id)
)

(define-read-only (get-dispute (invoice-id uint))
    (map-get? invoice-disputes invoice-id)
)

(define-read-only (get-seller-invoices (seller principal))
    (default-to (list) (map-get? seller-invoices seller))
)

(define-read-only (get-buyer-invoices (buyer principal))
    (default-to (list) (map-get? buyer-invoices buyer))
)

(define-read-only (get-invoice-nonce)
    (var-get invoice-nonce)
)

(define-read-only (get-platform-fee-percentage)
    (var-get platform-fee-percentage)
)

(define-read-only (calculate-platform-fee (amount uint))
    (/ (* amount (var-get platform-fee-percentage)) u100)
)

(define-read-only (calculate-seller-amount (amount uint))
    (- amount (calculate-platform-fee amount))
)

;; Private functions

(define-private (add-invoice-to-seller (seller principal) (invoice-id uint))
    (let
        (
            (current-list (default-to (list) (map-get? seller-invoices seller)))
        )
        (map-set seller-invoices seller (unwrap-panic (as-max-len? (append current-list invoice-id) u200)))
    )
)

(define-private (add-invoice-to-buyer (buyer principal) (invoice-id uint))
    (let
        (
            (current-list (default-to (list) (map-get? buyer-invoices buyer)))
        )
        (map-set buyer-invoices buyer (unwrap-panic (as-max-len? (append current-list invoice-id) u200)))
    )
)

;; Public functions

;; Create a new invoice
(define-public (create-invoice (buyer principal) (amount uint) (description (string-utf8 500)))
    (let
        (
            (invoice-id (+ (var-get invoice-nonce) u1))
        )
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (is-none (map-get? invoices invoice-id)) ERR-INVOICE-ALREADY-EXISTS)

        (map-set invoices invoice-id {
            seller: tx-sender,
            buyer: buyer,
            amount: amount,
            description: description,
            status: STATUS-PENDING,
            created-at: stacks-block-height,
            paid-at: none,
            delivered-at: none,
            completed-at: none,
            dispute-raised: false
        })

        (add-invoice-to-seller tx-sender invoice-id)
        (add-invoice-to-buyer buyer invoice-id)
        (var-set invoice-nonce invoice-id)

        (ok invoice-id)
    )
)

;; Pay an invoice (buyer sends STX to escrow)
(define-public (pay-invoice (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) ERR-INVOICE-NOT-FOUND))
            (amount (get amount invoice))
        )
        (asserts! (is-eq tx-sender (get buyer invoice)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status invoice) STATUS-PENDING) ERR-INVALID-STATUS)

        ;; Transfer STX from buyer to contract (escrow)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

        ;; Update invoice status
        (map-set invoices invoice-id (merge invoice {
            status: STATUS-PAID,
            paid-at: (some stacks-block-height)
        }))

        (ok true)
    )
)

;; Confirm delivery (seller marks as delivered)
(define-public (confirm-delivery (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) ERR-INVOICE-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender (get seller invoice)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status invoice) STATUS-PAID) ERR-INVALID-STATUS)

        ;; Update invoice status
        (map-set invoices invoice-id (merge invoice {
            status: STATUS-DELIVERED,
            delivered-at: (some stacks-block-height)
        }))

        (ok true)
    )
)

;; Confirm receipt (buyer confirms they received the goods/services)
(define-public (confirm-receipt (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) ERR-INVOICE-NOT-FOUND))
            (amount (get amount invoice))
            (platform-fee (calculate-platform-fee amount))
            (seller-amount (calculate-seller-amount amount))
        )
        (asserts! (is-eq tx-sender (get buyer invoice)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status invoice) STATUS-DELIVERED) ERR-INVALID-STATUS)

        ;; Release funds from escrow to seller (minus platform fee)
        (try! (as-contract (stx-transfer? seller-amount tx-sender (get seller invoice))))

        ;; Transfer platform fee to contract owner
        (try! (as-contract (stx-transfer? platform-fee tx-sender CONTRACT-OWNER)))

        ;; Update invoice status
        (map-set invoices invoice-id (merge invoice {
            status: STATUS-COMPLETED,
            completed-at: (some stacks-block-height)
        }))

        (ok true)
    )
)

;; Raise a dispute
(define-public (raise-dispute (invoice-id uint) (reason (string-utf8 500)))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) ERR-INVOICE-NOT-FOUND))
        )
        (asserts! (or
            (is-eq tx-sender (get seller invoice))
            (is-eq tx-sender (get buyer invoice))
        ) ERR-NOT-AUTHORIZED)
        (asserts! (or
            (is-eq (get status invoice) STATUS-PAID)
            (is-eq (get status invoice) STATUS-DELIVERED)
        ) ERR-INVALID-STATUS)
        (asserts! (not (get dispute-raised invoice)) ERR-DISPUTE-ALREADY-RAISED)

        ;; Create dispute record
        (map-set invoice-disputes invoice-id {
            raised-by: tx-sender,
            reason: reason,
            raised-at: stacks-block-height,
            resolved: false
        })

        ;; Update invoice status
        (map-set invoices invoice-id (merge invoice {
            status: STATUS-DISPUTED,
            dispute-raised: true
        }))

        (ok true)
    )
)

;; Resolve dispute (only contract owner can resolve disputes)
(define-public (resolve-dispute (invoice-id uint) (refund-to-buyer bool))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) ERR-INVOICE-NOT-FOUND))
            (dispute (unwrap! (map-get? invoice-disputes invoice-id) ERR-NO-DISPUTE))
            (amount (get amount invoice))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status invoice) STATUS-DISPUTED) ERR-INVALID-STATUS)

        (if refund-to-buyer
            ;; Refund to buyer (no platform fee on refunds)
            (try! (as-contract (stx-transfer? amount tx-sender (get buyer invoice))))
            ;; Release to seller with platform fee deduction
            (begin
                (try! (as-contract (stx-transfer? (calculate-seller-amount amount) tx-sender (get seller invoice))))
                (try! (as-contract (stx-transfer? (calculate-platform-fee amount) tx-sender CONTRACT-OWNER)))
            )
        )

        ;; Mark dispute as resolved
        (map-set invoice-disputes invoice-id (merge dispute {
            resolved: true
        }))

        ;; Update invoice status
        (map-set invoices invoice-id (merge invoice {
            status: STATUS-COMPLETED,
            completed-at: (some stacks-block-height)
        }))

        (ok true)
    )
)

;; Cancel invoice (only if pending and by seller)
(define-public (cancel-invoice (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) ERR-INVOICE-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender (get seller invoice)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status invoice) STATUS-PENDING) ERR-INVALID-STATUS)

        ;; Update invoice status
        (map-set invoices invoice-id (merge invoice {
            status: STATUS-CANCELLED
        }))

        (ok true)
    )
)

;; Update platform fee (only contract owner)
(define-public (set-platform-fee-percentage (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (<= new-fee u10) ERR-INVALID-AMOUNT) ;; Max 10% fee
        (var-set platform-fee-percentage new-fee)
        (ok true)
    )
)
