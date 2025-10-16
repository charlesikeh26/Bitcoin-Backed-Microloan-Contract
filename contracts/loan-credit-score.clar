(define-constant ERR_NO_CREDIT_HISTORY (err u200))
(define-constant ERR_INVALID_SCORE_UPDATE (err u201))
(define-constant ERR_UNAUTHORIZED_CALLER (err u202))

(define-constant SCORE_REPAYMENT_BOOST u20)
(define-constant SCORE_DEFAULT_PENALTY u50)
(define-constant SCORE_LIQUIDATION_PENALTY u30)
(define-constant SCORE_EXTENSION_PENALTY u10)
(define-constant MAX_CREDIT_SCORE u1000)
(define-constant MIN_CREDIT_SCORE u0)
(define-constant DEFAULT_STARTING_SCORE u500)

(define-data-var total-users-tracked uint u0)

(define-map credit-profiles principal {
    score: uint,
    total-loans: uint,
    successful-repayments: uint,
    defaults: uint,
    liquidations: uint,
    extensions-used: uint,
    last-updated: uint
})

(define-map authorized-contracts principal bool)

(define-private (adjust-score (current-score uint) (adjustment int))
    (let ((new-score-int (+ (to-int current-score) adjustment)))
        (if (< new-score-int (to-int MIN_CREDIT_SCORE))
            MIN_CREDIT_SCORE
            (if (> new-score-int (to-int MAX_CREDIT_SCORE))
                MAX_CREDIT_SCORE
                (to-uint new-score-int)
            )
        )
    )
)

(define-private (calculate-credit-rating (score uint))
    (if (>= score u800)
        "excellent"
        (if (>= score u650)
            "good"
            (if (>= score u500)
                "fair"
                (if (>= score u350)
                    "poor"
                    "very-poor"
                )
            )
        )
    )
)

(define-read-only (get-credit-profile (user principal))
    (match (map-get? credit-profiles user)
        profile (let ((rating (calculate-credit-rating (get score profile))))
            (ok {
                profile: profile,
                credit-rating: rating,
                reliability-percentage: (/ (* (get score profile) u100) MAX_CREDIT_SCORE)
            })
        )
        ERR_NO_CREDIT_HISTORY
    )
)

(define-read-only (compare-borrowers (user-a principal) (user-b principal))
    (let ((profile-a (default-to {score: u0, total-loans: u0, successful-repayments: u0, defaults: u0, liquidations: u0, extensions-used: u0, last-updated: u0} 
                                  (map-get? credit-profiles user-a)))
          (profile-b (default-to {score: u0, total-loans: u0, successful-repayments: u0, defaults: u0, liquidations: u0, extensions-used: u0, last-updated: u0} 
                                  (map-get? credit-profiles user-b))))
        (ok {
            user-a-score: (get score profile-a),
            user-b-score: (get score profile-b),
            better-borrower: (if (> (get score profile-a) (get score profile-b))
                                user-a
                                user-b)
        })
    )
)

(define-public (record-loan-creation (borrower principal))
    (let ((profile (default-to {score: DEFAULT_STARTING_SCORE, total-loans: u0, successful-repayments: u0, defaults: u0, liquidations: u0, extensions-used: u0, last-updated: u0} 
                    (map-get? credit-profiles borrower))))
        (if (is-none (map-get? credit-profiles borrower))
            (var-set total-users-tracked (+ (var-get total-users-tracked) u1))
            true
        )
        (map-set credit-profiles borrower (merge profile {
            total-loans: (+ (get total-loans profile) u1),
            last-updated: stacks-block-height
        }))
        (ok true)
    )
)

(define-public (record-successful-repayment (borrower principal))
    (let ((profile (unwrap! (map-get? credit-profiles borrower) ERR_NO_CREDIT_HISTORY))
          (new-score (adjust-score (get score profile) (to-int SCORE_REPAYMENT_BOOST))))
        (map-set credit-profiles borrower (merge profile {
            score: new-score,
            successful-repayments: (+ (get successful-repayments profile) u1),
            last-updated: stacks-block-height
        }))
        (ok new-score)
    )
)

(define-public (record-default (borrower principal))
    (let ((profile (unwrap! (map-get? credit-profiles borrower) ERR_NO_CREDIT_HISTORY))
          (new-score (adjust-score (get score profile) (- (to-int SCORE_DEFAULT_PENALTY)))))
        (map-set credit-profiles borrower (merge profile {
            score: new-score,
            defaults: (+ (get defaults profile) u1),
            last-updated: stacks-block-height
        }))
        (ok new-score)
    )
)

(define-public (record-liquidation (borrower principal))
    (let ((profile (unwrap! (map-get? credit-profiles borrower) ERR_NO_CREDIT_HISTORY))
          (new-score (adjust-score (get score profile) (- (to-int SCORE_LIQUIDATION_PENALTY)))))
        (map-set credit-profiles borrower (merge profile {
            score: new-score,
            liquidations: (+ (get liquidations profile) u1),
            last-updated: stacks-block-height
        }))
        (ok new-score)
    )
)

(define-public (record-extension (borrower principal))
    (let ((profile (unwrap! (map-get? credit-profiles borrower) ERR_NO_CREDIT_HISTORY))
          (new-score (adjust-score (get score profile) (- (to-int SCORE_EXTENSION_PENALTY)))))
        (map-set credit-profiles borrower (merge profile {
            score: new-score,
            extensions-used: (+ (get extensions-used profile) u1),
            last-updated: stacks-block-height
        }))
        (ok new-score)
    )
)

(define-read-only (get-system-stats)
    (ok {
        total-users: (var-get total-users-tracked),
        max-score: MAX_CREDIT_SCORE,
        min-score: MIN_CREDIT_SCORE,
        default-score: DEFAULT_STARTING_SCORE
    })
)

