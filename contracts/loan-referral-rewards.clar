(define-constant ERR_NO_REFERRAL (err u300))
(define-constant ERR_SELF_REFERRAL (err u301))
(define-constant ERR_REFERRAL_EXISTS (err u302))
(define-constant ERR_LOAN_NOT_ELIGIBLE (err u303))
(define-constant ERR_REWARD_CLAIMED (err u304))
(define-constant ERR_INSUFFICIENT_BALANCE (err u305))

(define-constant REFERRAL_REWARD_RATE u15)
(define-constant MIN_LOAN_FOR_REWARD u100)
(define-constant REWARD_UNLOCK_BLOCKS u2160)

(define-data-var total-referrals uint u0)
(define-data-var total-rewards-paid uint u0)
(define-data-var rewards-pool-balance uint u0)

(define-map referral-links principal {
    referrer: principal,
    referred-at: uint,
    loan-id: uint,
    loan-completed: bool,
    reward-claimed: bool
})

(define-map referrer-stats principal {
    total-referrals: uint,
    successful-referrals: uint,
    total-rewards-earned: uint,
    pending-rewards: uint
})

(define-map loan-referral-rewards uint {
    loan-id: uint,
    referrer: principal,
    reward-amount: uint,
    unlock-block: uint,
    claimed: bool
})

(define-private (calculate-referral-reward (interest-earned uint))
    (/ (* interest-earned REFERRAL_REWARD_RATE) u100)
)

(define-read-only (get-referral-info (borrower principal))
    (match (map-get? referral-links borrower)
        referral (ok referral)
        ERR_NO_REFERRAL
    )
)

(define-read-only (get-referral-stats (referrer principal))
    (ok (default-to 
        {total-referrals: u0, successful-referrals: u0, total-rewards-earned: u0, pending-rewards: u0}
        (map-get? referrer-stats referrer)
    ))
)

(define-read-only (get-system-metrics)
    (ok {
        total-referrals: (var-get total-referrals),
        total-rewards-distributed: (var-get total-rewards-paid),
        rewards-pool: (var-get rewards-pool-balance)
    })
)

(define-public (record-referral (borrower principal) (referrer principal) (loan-id uint))
    (begin
        (asserts! (not (is-eq borrower referrer)) ERR_SELF_REFERRAL)
        (asserts! (is-none (map-get? referral-links borrower)) ERR_REFERRAL_EXISTS)
        
        (map-set referral-links borrower {
            referrer: referrer,
            referred-at: stacks-block-height,
            loan-id: loan-id,
            loan-completed: false,
            reward-claimed: false
        })
        
        (let ((stats (default-to {total-referrals: u0, successful-referrals: u0, total-rewards-earned: u0, pending-rewards: u0}
                      (map-get? referrer-stats referrer))))
            (map-set referrer-stats referrer (merge stats {
                total-referrals: (+ (get total-referrals stats) u1)
            }))
        )
        
        (var-set total-referrals (+ (var-get total-referrals) u1))
        (ok true)
    )
)

(define-public (record-loan-completion (borrower principal) (loan-id uint) (interest-paid uint))
    (let ((referral (unwrap! (map-get? referral-links borrower) ERR_NO_REFERRAL)))
        (asserts! (not (get loan-completed referral)) ERR_LOAN_NOT_ELIGIBLE)
        (asserts! (>= interest-paid MIN_LOAN_FOR_REWARD) ERR_LOAN_NOT_ELIGIBLE)
        
        (let ((reward (calculate-referral-reward interest-paid))
              (referrer (get referrer referral)))
            
            (map-set referral-links borrower (merge referral {loan-completed: true}))
            
            (map-set loan-referral-rewards loan-id {
                loan-id: loan-id,
                referrer: referrer,
                reward-amount: reward,
                unlock-block: (+ stacks-block-height REWARD_UNLOCK_BLOCKS),
                claimed: false
            })
            
            (let ((stats (unwrap! (map-get? referrer-stats referrer) ERR_NO_REFERRAL)))
                (map-set referrer-stats referrer (merge stats {
                    successful-referrals: (+ (get successful-referrals stats) u1),
                    pending-rewards: (+ (get pending-rewards stats) reward)
                }))
            )
            
            (ok reward)
        )
    )
)

(define-public (claim-referral-reward (loan-id uint))
    (let ((reward-data (unwrap! (map-get? loan-referral-rewards loan-id) ERR_NO_REFERRAL)))
        (asserts! (is-eq tx-sender (get referrer reward-data)) ERR_NO_REFERRAL)
        (asserts! (not (get claimed reward-data)) ERR_REWARD_CLAIMED)
        (asserts! (>= stacks-block-height (get unlock-block reward-data)) ERR_LOAN_NOT_ELIGIBLE)
        
        (let ((reward-amount (get reward-amount reward-data))
              (stats (unwrap! (map-get? referrer-stats tx-sender) ERR_NO_REFERRAL)))
            
            (map-set loan-referral-rewards loan-id (merge reward-data {claimed: true}))
            
            (map-set referrer-stats tx-sender (merge stats {
                total-rewards-earned: (+ (get total-rewards-earned stats) reward-amount),
                pending-rewards: (- (get pending-rewards stats) reward-amount)
            }))
            
            (var-set total-rewards-paid (+ (var-get total-rewards-paid) reward-amount))
            
            (ok reward-amount)
        )
    )
)
