(define-constant ERR_INSURANCE_NOT_FOUND (err u100))
(define-constant ERR_INSUFFICIENT_POOL_FUNDS (err u101))
(define-constant ERR_INVALID_PREMIUM (err u102))
(define-constant ERR_ALREADY_INSURED (err u103))
(define-constant ERR_INSURANCE_EXPIRED (err u104))

(define-constant INSURANCE_PREMIUM_RATE u2)
(define-constant INSURANCE_DURATION_BLOCKS u4320)
(define-constant MIN_PROTECTION_RATIO u130)
(define-constant POOL_FEE_RATE u20)

(define-data-var insurance-pool-balance uint u0)
(define-data-var total-premiums-collected uint u0)
(define-data-var total-claims-paid uint u0)

(define-map loan-insurance uint {
    loan-id: uint,
    premium-paid: uint,
    coverage-start: uint,
    coverage-end: uint,
    protected-amount: uint,
    active: bool
})

(define-map insurance-contributors principal uint)

(define-private (calculate-insurance-premium (loan-amount uint) (coverage-blocks uint))
    (/ (* (* loan-amount INSURANCE_PREMIUM_RATE) coverage-blocks) u100000)
)

(define-private (is-insurance-active (loan-id uint))
    (match (map-get? loan-insurance loan-id)
        insurance-data (and 
            (get active insurance-data)
            (>= stacks-block-height (get coverage-start insurance-data))
            (<= stacks-block-height (get coverage-end insurance-data))
        )
        false
    )
)

(define-read-only (get-insurance-info (loan-id uint))
    (match (map-get? loan-insurance loan-id)
        insurance-data (ok {
            insurance: insurance-data,
            is-active: (is-insurance-active loan-id),
            blocks-remaining: (if (<= stacks-block-height (get coverage-end insurance-data))
                              (- (get coverage-end insurance-data) stacks-block-height)
                              u0)
        })
        ERR_INSURANCE_NOT_FOUND
    )
)

(define-read-only (get-pool-stats)
    (ok {
        pool-balance: (var-get insurance-pool-balance),
        total-premiums: (var-get total-premiums-collected),
        total-claims: (var-get total-claims-paid),
        net-profit: (- (var-get total-premiums-collected) (var-get total-claims-paid))
    })
)

(define-public (purchase-insurance (loan-id uint) (protected-amount uint))
    (let ((premium (calculate-insurance-premium protected-amount INSURANCE_DURATION_BLOCKS)))
        (asserts! (is-none (map-get? loan-insurance loan-id)) ERR_ALREADY_INSURED)
        (asserts! (> premium u0) ERR_INVALID_PREMIUM)
        (asserts! (> protected-amount u0) ERR_INVALID_PREMIUM)
        
        (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
        
        (map-set loan-insurance loan-id {
            loan-id: loan-id,
            premium-paid: premium,
            coverage-start: stacks-block-height,
            coverage-end: (+ stacks-block-height INSURANCE_DURATION_BLOCKS),
            protected-amount: protected-amount,
            active: true
        })
        
        (var-set insurance-pool-balance (+ (var-get insurance-pool-balance) premium))
        (var-set total-premiums-collected (+ (var-get total-premiums-collected) premium))
        
        (ok {
            insured: true,
            premium-paid: premium,
            coverage-end: (+ stacks-block-height INSURANCE_DURATION_BLOCKS),
            protected-amount: protected-amount
        })
    )
)

(define-public (auto-protect-loan (loan-id uint))
    (let ((insurance-data (unwrap! (map-get? loan-insurance loan-id) ERR_INSURANCE_NOT_FOUND)))
        (asserts! (is-insurance-active loan-id) ERR_INSURANCE_EXPIRED)
        
        (let ((protection-amount (get protected-amount insurance-data))
              (pool-balance (var-get insurance-pool-balance)))
            (asserts! (>= pool-balance protection-amount) ERR_INSUFFICIENT_POOL_FUNDS)
            
            (map-set loan-insurance loan-id (merge insurance-data {active: false}))
            
            (var-set insurance-pool-balance (- pool-balance protection-amount))
            (var-set total-claims-paid (+ (var-get total-claims-paid) protection-amount))
            
            (ok {
                protected: true,
                amount-used: protection-amount,
                remaining-pool: (- pool-balance protection-amount)
            })
        )
    )
)
