(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u1))
(define-constant ERR_INVALID_AMOUNT (err u2))
(define-constant ERR_LOAN_NOT_FOUND (err u3))
(define-constant ERR_LOAN_ALREADY_EXISTS (err u4))
(define-constant ERR_INSUFFICIENT_COLLATERAL (err u5))
(define-constant ERR_LOAN_ACTIVE (err u6))
(define-constant ERR_LOAN_DEFAULTED (err u7))
(define-constant ERR_REPAYMENT_OVERDUE (err u8))
(define-constant ERR_INVALID_COLLATERAL_RATIO (err u9))
(define-constant ERR_LIQUIDATION_NOT_ALLOWED (err u10))

(define-constant MIN_COLLATERAL_RATIO u150)
(define-constant LIQUIDATION_THRESHOLD u120)
(define-constant INTEREST_RATE u5)
(define-constant LOAN_DURATION_BLOCKS u2160)
(define-constant LIQUIDATION_PENALTY u10)

(define-constant ERR_EXTENSION_NOT_ALLOWED (err u12))
(define-constant ERR_MAX_EXTENSIONS_REACHED (err u13))
(define-constant ERR_EXTENSION_FEE_INSUFFICIENT (err u14))

(define-constant EXTENSION_FEE_RATE u3)
(define-constant MAX_EXTENSIONS u3)
(define-constant EXTENSION_DURATION_BLOCKS u1440)


(define-data-var loan-id-counter uint u0)
(define-data-var total-loans uint u0)
(define-data-var total-collateral uint u0)

(define-constant ERR_TOPUP_NOT_ALLOWED (err u12))
(define-constant ERR_TOPUP_AMOUNT_INVALID (err u13))

(define-map loans uint {
    borrower: principal,
    collateral-amount: uint,
    loan-amount: uint,
    interest-rate: uint,
    start-block: uint,
    end-block: uint,
    repaid: bool,
    liquidated: bool,
    collateral-ratio: uint
})

(define-map user-loans principal (list 50 uint))
(define-map loan-repayments uint uint)

(define-private (calculate-interest (principal-amount uint) (rate uint) (blocks uint))
    (/ (* (* principal-amount rate) blocks) u100000)
)

(define-private (calculate-collateral-ratio (collateral uint) (loan uint))
    (if (> loan u0)
        (/ (* collateral u100) loan)
        u0
    )
)

(define-private (is-loan-defaulted (loan-id uint))
    (match (map-get? loans loan-id)
        loan-data (and 
            (not (get repaid loan-data))
            (not (get liquidated loan-data))
            (> stacks-block-height (get end-block loan-data))
        )
        false
    )
)

(define-private (can-liquidate (loan-id uint))
    (match (map-get? loans loan-id)
        loan-data (let ((current-ratio (calculate-collateral-ratio 
                                        (get collateral-amount loan-data) 
                                        (get loan-amount loan-data))))
            (and 
                (not (get repaid loan-data))
                (not (get liquidated loan-data))
                (or 
                    (< current-ratio LIQUIDATION_THRESHOLD)
                    (is-loan-defaulted loan-id)
                )
            )
        )
        false
    )
)

(define-private (add-loan-to-user (user principal) (loan-id uint))
    (let ((current-loans (default-to (list) (map-get? user-loans user))))
        (map-set user-loans user (unwrap! (as-max-len? (append current-loans loan-id) u50) false))
    )
)

(define-read-only (get-loan (loan-id uint))
    (map-get? loans loan-id)
)

(define-read-only (get-user-loans (user principal))
    (default-to (list) (map-get? user-loans user))
)

(define-read-only (get-loan-details (loan-id uint))
    (match (map-get? loans loan-id)
        loan-data (let ((total-interest (calculate-interest 
                                        (get loan-amount loan-data) 
                                        (get interest-rate loan-data)
                                        (- stacks-block-height (get start-block loan-data))))
                       (total-repayment (+ (get loan-amount loan-data) total-interest))
                       (paid-amount (default-to u0 (map-get? loan-repayments loan-id))))
            (ok {
                loan: loan-data,
                total-interest: total-interest,
                total-repayment: total-repayment,
                remaining-balance: (- total-repayment paid-amount),
                is-overdue: (> stacks-block-height (get end-block loan-data)),
                can-liquidate: (can-liquidate loan-id)
            })
        )
        ERR_LOAN_NOT_FOUND
    )
)

(define-read-only (get-contract-stats)
    (ok {
        total-loans: (var-get total-loans),
        total-collateral: (var-get total-collateral),
        next-loan-id: (var-get loan-id-counter)
    })
)

(define-public (create-loan (collateral-amount uint) (loan-amount uint))
    (let ((loan-id (var-get loan-id-counter))
          (collateral-ratio (calculate-collateral-ratio collateral-amount loan-amount)))
        (asserts! (> collateral-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (> loan-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= collateral-ratio MIN_COLLATERAL_RATIO) ERR_INSUFFICIENT_COLLATERAL)
        
        (try! (stx-transfer? collateral-amount tx-sender (as-contract tx-sender)))
        
        (map-set loans loan-id {
            borrower: tx-sender,
            collateral-amount: collateral-amount,
            loan-amount: loan-amount,
            interest-rate: INTEREST_RATE,
            start-block: stacks-block-height,
            end-block: (+ stacks-block-height LOAN_DURATION_BLOCKS),
            repaid: false,
            liquidated: false,
            collateral-ratio: collateral-ratio
        })
        
        (try! (as-contract (stx-transfer? loan-amount tx-sender (get borrower (unwrap! (map-get? loans loan-id) ERR_LOAN_NOT_FOUND)))))
        
        (add-loan-to-user tx-sender loan-id)
        (var-set loan-id-counter (+ loan-id u1))
        (var-set total-loans (+ (var-get total-loans) u1))
        (var-set total-collateral (+ (var-get total-collateral) collateral-amount))
        
        (ok loan-id)
    )
)

(define-public (repay-loan (loan-id uint) (amount uint))
    (let ((loan-data (unwrap! (map-get? loans loan-id) ERR_LOAN_NOT_FOUND))
          (loan-details (unwrap! (get-loan-details loan-id) ERR_LOAN_NOT_FOUND))
          (remaining-balance (get remaining-balance loan-details))
          (current-repayment (default-to u0 (map-get? loan-repayments loan-id))))
        
        (asserts! (is-eq tx-sender (get borrower loan-data)) ERR_NOT_AUTHORIZED)
        (asserts! (not (get repaid loan-data)) ERR_LOAN_ACTIVE)
        (asserts! (not (get liquidated loan-data)) ERR_LOAN_ACTIVE)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        
        (let ((new-repayment (+ current-repayment amount)))
            (map-set loan-repayments loan-id new-repayment)
            
            (if (>= new-repayment remaining-balance)
                (begin
                    (map-set loans loan-id (merge loan-data {repaid: true}))
                    (try! (as-contract (stx-transfer? (get collateral-amount loan-data) tx-sender (get borrower loan-data))))
                    (var-set total-collateral (- (var-get total-collateral) (get collateral-amount loan-data)))
                    (ok {repaid: true, remaining: u0})
                )
                (ok {repaid: false, remaining: (- remaining-balance new-repayment)})
            )
        )
    )
)

(define-public (liquidate-loan (loan-id uint))
    (let ((loan-data (unwrap! (map-get? loans loan-id) ERR_LOAN_NOT_FOUND)))
        (asserts! (can-liquidate loan-id) ERR_LIQUIDATION_NOT_ALLOWED)
        (asserts! (not (get liquidated loan-data)) ERR_LOAN_ACTIVE)
        
        (let ((penalty-amount (/ (* (get collateral-amount loan-data) LIQUIDATION_PENALTY) u100))
              (liquidator-reward (- (get collateral-amount loan-data) penalty-amount)))
            
            (map-set loans loan-id (merge loan-data {liquidated: true}))
            
            (try! (as-contract (stx-transfer? liquidator-reward tx-sender tx-sender)))
            (try! (as-contract (stx-transfer? penalty-amount tx-sender CONTRACT_OWNER)))
            
            (var-set total-collateral (- (var-get total-collateral) (get collateral-amount loan-data)))
            
            (ok {
                liquidated: true,
                liquidator-reward: liquidator-reward,
                penalty: penalty-amount
            })
        )
    )
)

(define-public (emergency-pause)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (ok true)
    )
)

(define-read-only (get-liquidatable-loans)
    (ok (var-get loan-id-counter))
)

(define-read-only (calculate-loan-cost (collateral-amount uint) (loan-amount uint))
    (let ((collateral-ratio (calculate-collateral-ratio collateral-amount loan-amount))
          (total-interest (calculate-interest loan-amount INTEREST_RATE LOAN_DURATION_BLOCKS)))
        (ok {
            collateral-ratio: collateral-ratio,
            is-valid: (>= collateral-ratio MIN_COLLATERAL_RATIO),
            total-interest: total-interest,
            total-repayment: (+ loan-amount total-interest),
            loan-duration-blocks: LOAN_DURATION_BLOCKS
        })
    )
)

(define-map loan-extensions uint {
    extensions-used: uint,
    total-extension-fees: uint,
    last-extension-block: uint
})

(define-private (calculate-extension-fee (loan-amount uint) (remaining-balance uint))
    (/ (* remaining-balance EXTENSION_FEE_RATE) u100)
)

(define-private (can-extend-loan (loan-id uint))
    (match (map-get? loans loan-id)
        loan-data (let ((extension-data (default-to {extensions-used: u0, total-extension-fees: u0, last-extension-block: u0} 
                                         (map-get? loan-extensions loan-id)))
                       (current-ratio (calculate-collateral-ratio 
                                     (get collateral-amount loan-data) 
                                     (get loan-amount loan-data))))
            (and 
                (not (get repaid loan-data))
                (not (get liquidated loan-data))
                (< (get extensions-used extension-data) MAX_EXTENSIONS)
                (>= current-ratio MIN_COLLATERAL_RATIO)
                (< stacks-block-height (get end-block loan-data))
            )
        )
        false
    )
)

(define-public (extend-loan (loan-id uint))
    (let ((loan-data (unwrap! (map-get? loans loan-id) ERR_LOAN_NOT_FOUND))
          (loan-details (unwrap! (get-loan-details loan-id) ERR_LOAN_NOT_FOUND))
          (extension-data (default-to {extensions-used: u0, total-extension-fees: u0, last-extension-block: u0} 
                          (map-get? loan-extensions loan-id)))
          (extension-fee (calculate-extension-fee (get loan-amount loan-data) (get remaining-balance loan-details))))
        
        (asserts! (is-eq tx-sender (get borrower loan-data)) ERR_NOT_AUTHORIZED)
        (asserts! (can-extend-loan loan-id) ERR_EXTENSION_NOT_ALLOWED)
        
        (try! (stx-transfer? extension-fee tx-sender (as-contract tx-sender)))
        
        (map-set loans loan-id (merge loan-data {
            end-block: (+ (get end-block loan-data) EXTENSION_DURATION_BLOCKS)
        }))
        
        (map-set loan-extensions loan-id {
            extensions-used: (+ (get extensions-used extension-data) u1),
            total-extension-fees: (+ (get total-extension-fees extension-data) extension-fee),
            last-extension-block: stacks-block-height
        })
        
        (ok {
            extended: true,
            new-end-block: (+ (get end-block loan-data) EXTENSION_DURATION_BLOCKS),
            extension-fee: extension-fee,
            extensions-remaining: (- MAX_EXTENSIONS (+ (get extensions-used extension-data) u1))
        })
    )
)

(define-read-only (get-extension-info (loan-id uint))
    (let ((extension-data (default-to {extensions-used: u0, total-extension-fees: u0, last-extension-block: u0} 
                          (map-get? loan-extensions loan-id))))
        (ok {
            extensions-used: (get extensions-used extension-data),
            extensions-remaining: (- MAX_EXTENSIONS (get extensions-used extension-data)),
            total-extension-fees: (get total-extension-fees extension-data),
            can-extend: (can-extend-loan loan-id)
        })
    )
)


(define-private (can-topup-loan (loan-id uint))
    (match (map-get? loans loan-id)
        loan-data (and 
            (not (get repaid loan-data))
            (not (get liquidated loan-data))
        )
        false
    )
)

(define-read-only (calculate-topup-benefit (loan-id uint) (additional-collateral uint))
    (match (map-get? loans loan-id)
        loan-data (let ((current-collateral (get collateral-amount loan-data))
                       (loan-amount (get loan-amount loan-data))
                       (new-collateral (+ current-collateral additional-collateral))
                       (current-ratio (calculate-collateral-ratio current-collateral loan-amount))
                       (new-ratio (calculate-collateral-ratio new-collateral loan-amount)))
            (ok {
                current-ratio: current-ratio,
                new-ratio: new-ratio,
                improvement: (- new-ratio current-ratio),
                will-avoid-liquidation: (and 
                    (< current-ratio LIQUIDATION_THRESHOLD)
                    (>= new-ratio LIQUIDATION_THRESHOLD)
                )
            })
        )
        ERR_LOAN_NOT_FOUND
    )
)

(define-public (topup-collateral (loan-id uint) (additional-amount uint))
    (let ((loan-data (unwrap! (map-get? loans loan-id) ERR_LOAN_NOT_FOUND)))
        
        (asserts! (is-eq tx-sender (get borrower loan-data)) ERR_NOT_AUTHORIZED)
        (asserts! (can-topup-loan loan-id) ERR_TOPUP_NOT_ALLOWED)
        (asserts! (> additional-amount u0) ERR_TOPUP_AMOUNT_INVALID)
        
        (try! (stx-transfer? additional-amount tx-sender (as-contract tx-sender)))
        
        (let ((new-collateral (+ (get collateral-amount loan-data) additional-amount))
              (new-ratio (calculate-collateral-ratio 
                         (+ (get collateral-amount loan-data) additional-amount) 
                         (get loan-amount loan-data))))
            
            (map-set loans loan-id (merge loan-data {
                collateral-amount: new-collateral,
                collateral-ratio: new-ratio
            }))
            
            (var-set total-collateral (+ (var-get total-collateral) additional-amount))
            
            (ok {
                success: true,
                new-collateral-amount: new-collateral,
                new-collateral-ratio: new-ratio,
                topup-amount: additional-amount
            })
        )
    )
)