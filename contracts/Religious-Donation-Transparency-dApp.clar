(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-amount (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-not-found (err u103))
(define-constant err-already-registered (err u104))

(define-data-var total-donations uint u0)

(define-map religious-organizations
    principal
    {
        name: (string-ascii 50),
        verified: bool,
        total-received: uint,
        category: (string-ascii 20),
    }
)

(define-map donations
    uint
    {
        donor: principal,
        recipient: principal,
        amount: uint,
        timestamp: uint,
        purpose: (string-ascii 100),
    }
)

(define-data-var donation-counter uint u0)

(define-public (register-organization
        (name (string-ascii 50))
        (category (string-ascii 20))
    )
    (let ((caller tx-sender))
        (asserts! (is-none (map-get? religious-organizations caller))
            err-already-registered
        )
        (ok (map-set religious-organizations caller {
            name: name,
            verified: false,
            total-received: u0,
            category: category,
        }))
    )
)

(define-public (verify-organization (org principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (match (map-get? religious-organizations org)
            organization (ok (map-set religious-organizations org
                (merge organization { verified: true })
            ))
            err-not-found
        )
    )
)

(define-public (make-donation
        (recipient principal)
        (amount uint)
        (purpose (string-ascii 100))
    )
    (let (
            (donor tx-sender)
            (current-block burn-block-height)
            (new-id (+ (var-get donation-counter) u1))
        )
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (is-some (map-get? religious-organizations recipient))
            err-not-found
        )
        (try! (stx-transfer? amount donor recipient))
        (var-set donation-counter new-id)
        (var-set total-donations (+ (var-get total-donations) amount))
        (map-set donations new-id {
            donor: donor,
            recipient: recipient,
            amount: amount,
            timestamp: current-block,
            purpose: purpose,
        })
        (try! (match (map-get? religious-organizations recipient)
            org (ok (map-set religious-organizations recipient
                (merge org { total-received: (+ amount (get total-received org)) })
            ))
            err-not-found
        ))
        (ok new-id)
    )
)

(define-read-only (get-organization-details (org principal))
    (match (map-get? religious-organizations org)
        organization (ok organization)
        err-not-found
    )
)

(define-read-only (get-donation-details (donation-id uint))
    (match (map-get? donations donation-id)
        donation (ok donation)
        err-not-found
    )
)

(define-read-only (get-total-donations)
    (ok (var-get total-donations))
)

(define-public (update-organization-name (new-name (string-ascii 50)))
    (let ((caller tx-sender))
        (match (map-get? religious-organizations caller)
            organization (ok (map-set religious-organizations caller
                (merge organization { name: new-name })
            ))
            err-not-found
        )
    )
)

(define-private (get-matching-donations
        (donation-id uint)
        (result (list 100 uint))
        (org principal)
    )
    (match (map-get? donations donation-id)
        donation (if (is-eq (get recipient donation) org)
            (append result donation-id)
            result
        )
        result
    )
)
(define-map milestones
    uint
    {
        organization: principal,
        title: (string-ascii 100),
        target-amount: uint,
        current-amount: uint,
        deadline: uint,
        active: bool,
        completed: bool,
    }
)

(define-data-var milestone-counter uint u0)

(define-public (create-milestone
        (title (string-ascii 100))
        (target-amount uint)
        (deadline uint)
    )
    (let (
            (caller tx-sender)
            (new-id (+ (var-get milestone-counter) u1))
            (current-block burn-block-height)
        )
        (asserts! (> target-amount u0) err-invalid-amount)
        (asserts! (> deadline current-block) err-invalid-amount)
        (asserts! (is-some (map-get? religious-organizations caller))
            err-not-found
        )
        (var-set milestone-counter new-id)
        (ok (map-set milestones new-id {
            organization: caller,
            title: title,
            target-amount: target-amount,
            current-amount: u0,
            deadline: deadline,
            active: true,
            completed: false,
        }))
    )
)

(define-public (donate-to-milestone
        (milestone-id uint)
        (amount uint)
        (purpose (string-ascii 100))
    )
    (let (
            (donor tx-sender)
            (current-block burn-block-height)
        )
        (asserts! (> amount u0) err-invalid-amount)
        (match (map-get? milestones milestone-id)
            milestone (begin
                (asserts! (get active milestone) err-unauthorized)
                (asserts! (< current-block (get deadline milestone))
                    err-unauthorized
                )
                (let (
                        (recipient (get organization milestone))
                        (new-current (+ (get current-amount milestone) amount))
                        (is-completed (>= new-current (get target-amount milestone)))
                    )
                    (try! (stx-transfer? amount donor recipient))
                    (try! (make-donation recipient amount purpose))
                    (ok (map-set milestones milestone-id
                        (merge milestone {
                            current-amount: new-current,
                            completed: is-completed,
                        })
                    ))
                )
            )
            err-not-found
        )
    )
)

(define-public (deactivate-milestone (milestone-id uint))
    (match (map-get? milestones milestone-id)
        milestone (begin
            (asserts! (is-eq tx-sender (get organization milestone))
                err-unauthorized
            )
            (ok (map-set milestones milestone-id (merge milestone { active: false })))
        )
        err-not-found
    )
)

(define-read-only (get-milestone-details (milestone-id uint))
    (match (map-get? milestones milestone-id)
        milestone (ok milestone)
        err-not-found
    )
)

(define-read-only (get-milestone-progress (milestone-id uint))
    (match (map-get? milestones milestone-id)
        milestone (ok {
            progress-percentage: (/ (* (get current-amount milestone) u100)
                (get target-amount milestone)
            ),
            remaining-amount: (- (get target-amount milestone) (get current-amount milestone)),
            is-completed: (get completed milestone),
        })
        err-not-found
    )
)
(define-map donor-profiles
    principal
    {
        total-donated: uint,
        donation-count: uint,
        reputation-score: uint,
        first-donation-block: uint,
        last-donation-block: uint,
        favorite-category: (string-ascii 20),
    }
)

(define-map donor-achievements
    {
        donor: principal,
        achievement-type: (string-ascii 30),
    }
    {
        earned-at-block: uint,
        milestone-value: uint,
    }
)

(define-private (update-donor-profile
        (donor principal)
        (amount uint)
        (recipient-category (string-ascii 20))
    )
    (let ((current-block burn-block-height))
        (match (map-get? donor-profiles donor)
            profile (let (
                    (new-total (+ (get total-donated profile) amount))
                    (new-count (+ (get donation-count profile) u1))
                    (new-score (calculate-reputation-score new-total new-count))
                )
                (begin
                    (map-set donor-profiles donor
                        (merge profile {
                            total-donated: new-total,
                            donation-count: new-count,
                            reputation-score: new-score,
                            last-donation-block: current-block,
                            favorite-category: recipient-category,
                        })
                    )
                    (check-and-award-achievements donor new-total new-count)
                    (ok true)
                )
            )
            (begin
                (map-set donor-profiles donor {
                    total-donated: amount,
                    donation-count: u1,
                    reputation-score: u10,
                    first-donation-block: current-block,
                    last-donation-block: current-block,
                    favorite-category: recipient-category,
                })
                (check-and-award-achievements donor amount u1)
                (ok true)
            )
        )
    )
)

(define-private (calculate-reputation-score
        (total-donated uint)
        (donation-count uint)
    )
    (let (
            (base-score (* donation-count u10))
            (amount-bonus (/ total-donated u1000000))
        )
        (+ base-score amount-bonus)
    )
)

(define-private (check-and-award-achievements
        (donor principal)
        (total-donated uint)
        (donation-count uint)
    )
    (let ((current-block burn-block-height))
        (begin
            (if (and (>= donation-count u10) (is-none (map-get? donor-achievements {
                    donor: donor,
                    achievement-type: "frequent-donor",
                })))
                (map-set donor-achievements {
                    donor: donor,
                    achievement-type: "frequent-donor",
                } {
                    earned-at-block: current-block,
                    milestone-value: donation-count,
                })
                true
            )
            (if (and (>= total-donated u10000000) (is-none (map-get? donor-achievements {
                    donor: donor,
                    achievement-type: "generous-giver",
                })))
                (map-set donor-achievements {
                    donor: donor,
                    achievement-type: "generous-giver",
                } {
                    earned-at-block: current-block,
                    milestone-value: total-donated,
                })
                true
            )
            true
        )
    )
)

(define-public (enhanced-make-donation
        (recipient principal)
        (amount uint)
        (purpose (string-ascii 100))
    )
    (let (
            (donor tx-sender)
            (current-block burn-block-height)
            (new-id (+ (var-get donation-counter) u1))
        )
        (asserts! (> amount u0) err-invalid-amount)
        (match (map-get? religious-organizations recipient)
            org (begin
                (try! (stx-transfer? amount donor recipient))
                (var-set donation-counter new-id)
                (var-set total-donations (+ (var-get total-donations) amount))
                (map-set donations new-id {
                    donor: donor,
                    recipient: recipient,
                    amount: amount,
                    timestamp: current-block,
                    purpose: purpose,
                })
                (map-set religious-organizations recipient
                    (merge org { total-received: (+ amount (get total-received org)) })
                )
                (unwrap-panic (update-donor-profile donor amount (get category org)))
                (ok new-id)
            )
            err-not-found
        )
    )
)

(define-read-only (get-donor-profile (donor principal))
    (match (map-get? donor-profiles donor)
        profile (ok profile)
        err-not-found
    )
)

(define-read-only (get-donor-achievement
        (donor principal)
        (achievement-type (string-ascii 30))
    )
    (match (map-get? donor-achievements {
        donor: donor,
        achievement-type: achievement-type,
    })
        achievement (ok achievement)
        err-not-found
    )
)

(define-read-only (get-donor-rank (donor principal))
    (match (map-get? donor-profiles donor)
        profile (ok {
            reputation-score: (get reputation-score profile),
            rank-title: (get-rank-title (get reputation-score profile)),
        })
        err-not-found
    )
)

(define-private (get-rank-title (score uint))
    (if (>= score u1000)
        "Champion Donor"
        (if (>= score u500)
            "Distinguished Donor"
            (if (>= score u100)
                "Active Donor"
                "New Donor"
            )
        )
    )
)

(define-map recurring-donations
    uint
    {
        donor: principal,
        recipient: principal,
        amount: uint,
        interval-blocks: uint,
        purpose: (string-ascii 100),
        created-at: uint,
        last-executed: uint,
        next-due: uint,
        active: bool,
        total-executed: uint,
    }
)

(define-data-var recurring-donation-counter uint u0)

(define-public (create-recurring-donation
        (recipient principal)
        (amount uint)
        (interval-blocks uint)
        (purpose (string-ascii 100))
    )
    (let (
            (donor tx-sender)
            (current-block burn-block-height)
            (new-id (+ (var-get recurring-donation-counter) u1))
        )
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (> interval-blocks u0) err-invalid-amount)
        (asserts! (is-some (map-get? religious-organizations recipient))
            err-not-found
        )
        (var-set recurring-donation-counter new-id)
        (ok (map-set recurring-donations new-id {
            donor: donor,
            recipient: recipient,
            amount: amount,
            interval-blocks: interval-blocks,
            purpose: purpose,
            created-at: current-block,
            last-executed: u0,
            next-due: (+ current-block interval-blocks),
            active: true,
            total-executed: u0,
        }))
    )
)

(define-public (execute-recurring-donation (recurring-id uint))
    (match (map-get? recurring-donations recurring-id)
        recurring (let (
                (current-block burn-block-height)
                (donor (get donor recurring))
                (recipient (get recipient recurring))
                (amount (get amount recurring))
                (purpose (get purpose recurring))
            )
            (asserts! (get active recurring) err-unauthorized)
            (asserts! (>= current-block (get next-due recurring))
                err-unauthorized
            )
            (try! (stx-transfer? amount donor recipient))
            (let ((donation-id (unwrap-panic (enhanced-make-donation recipient amount purpose))))
                (ok (map-set recurring-donations recurring-id
                    (merge recurring {
                        last-executed: current-block,
                        next-due: (+ current-block (get interval-blocks recurring)),
                        total-executed: (+ (get total-executed recurring) u1),
                    })
                ))
            )
        )
        err-not-found
    )
)

(define-public (cancel-recurring-donation (recurring-id uint))
    (match (map-get? recurring-donations recurring-id)
        recurring (begin
            (asserts! (is-eq tx-sender (get donor recurring)) err-unauthorized)
            (ok (map-set recurring-donations recurring-id
                (merge recurring { active: false })
            ))
        )
        err-not-found
    )
)

(define-public (update-recurring-donation-amount
        (recurring-id uint)
        (new-amount uint)
    )
    (match (map-get? recurring-donations recurring-id)
        recurring (begin
            (asserts! (is-eq tx-sender (get donor recurring)) err-unauthorized)
            (asserts! (> new-amount u0) err-invalid-amount)
            (ok (map-set recurring-donations recurring-id
                (merge recurring { amount: new-amount })
            ))
        )
        err-not-found
    )
)

(define-read-only (get-recurring-donation-details (recurring-id uint))
    (match (map-get? recurring-donations recurring-id)
        recurring (ok recurring)
        err-not-found
    )
)

(define-read-only (get-recurring-donation-status (recurring-id uint))
    (match (map-get? recurring-donations recurring-id)
        recurring (ok {
            is-due: (>= burn-block-height (get next-due recurring)),
            blocks-until-due: (if (>= burn-block-height (get next-due recurring))
                u0
                (- (get next-due recurring) burn-block-height)
            ),
            total-executed: (get total-executed recurring),
            total-donated: (* (get amount recurring) (get total-executed recurring)),
            active: (get active recurring),
        })
        err-not-found
    )
)

(define-map matching-campaigns
    uint
    {
        sponsor: principal,
        target-organization: principal,
        match-ratio: uint,
        max-match-amount: uint,
        current-matched: uint,
        deadline: uint,
        active: bool,
        total-donations-matched: uint,
    }
)

(define-data-var matching-campaign-counter uint u0)

(define-public (create-matching-campaign
        (target-organization principal)
        (match-ratio uint)
        (max-match-amount uint)
        (deadline uint)
    )
    (let (
            (sponsor tx-sender)
            (current-block burn-block-height)
            (new-id (+ (var-get matching-campaign-counter) u1))
        )
        (asserts! (> match-ratio u0) err-invalid-amount)
        (asserts! (<= match-ratio u200) err-invalid-amount)
        (asserts! (> max-match-amount u0) err-invalid-amount)
        (asserts! (> deadline current-block) err-invalid-amount)
        (asserts!
            (is-some (map-get? religious-organizations target-organization))
            err-not-found
        )
        (try! (stx-transfer? max-match-amount sponsor (as-contract tx-sender)))
        (var-set matching-campaign-counter new-id)
        (ok (map-set matching-campaigns new-id {
            sponsor: sponsor,
            target-organization: target-organization,
            match-ratio: match-ratio,
            max-match-amount: max-match-amount,
            current-matched: u0,
            deadline: deadline,
            active: true,
            total-donations-matched: u0,
        }))
    )
)

(define-public (donate-with-matching
        (recipient principal)
        (amount uint)
        (purpose (string-ascii 100))
        (campaign-id uint)
    )
    (let (
            (donor tx-sender)
            (current-block burn-block-height)
        )
        (asserts! (> amount u0) err-invalid-amount)
        (match (map-get? matching-campaigns campaign-id)
            campaign (begin
                (asserts! (get active campaign) err-unauthorized)
                (asserts! (< current-block (get deadline campaign))
                    err-unauthorized
                )
                (asserts! (is-eq recipient (get target-organization campaign))
                    err-unauthorized
                )
                (let (
                        (match-amount (/ (* amount (get match-ratio campaign)) u100))
                        (available-match (- (get max-match-amount campaign)
                            (get current-matched campaign)
                        ))
                        (actual-match (if (<= match-amount available-match)
                            match-amount
                            available-match
                        ))
                        (new-matched (+ (get current-matched campaign) actual-match))
                    )
                    (try! (enhanced-make-donation recipient amount purpose))
                    (if (> actual-match u0)
                        (try! (as-contract (stx-transfer? actual-match tx-sender recipient)))
                        true
                    )
                    (map-set matching-campaigns campaign-id
                        (merge campaign {
                            current-matched: new-matched,
                            total-donations-matched: (+ (get total-donations-matched campaign) u1),
                        })
                    )
                    (ok {
                        donation-id: u0,
                        matched-amount: actual-match,
                        total-impact: (+ amount actual-match),
                    })
                )
            )
            err-not-found
        )
    )
)

(define-public (end-matching-campaign (campaign-id uint))
    (match (map-get? matching-campaigns campaign-id)
        campaign (begin
            (asserts! (is-eq tx-sender (get sponsor campaign)) err-unauthorized)
            (let ((remaining-funds (- (get max-match-amount campaign) (get current-matched campaign))))
                (if (> remaining-funds u0)
                    (try! (as-contract (stx-transfer? remaining-funds tx-sender
                        (get sponsor campaign)
                    )))
                    true
                )
                (ok (map-set matching-campaigns campaign-id
                    (merge campaign { active: false })
                ))
            )
        )
        err-not-found
    )
)

(define-read-only (get-matching-campaign-details (campaign-id uint))
    (match (map-get? matching-campaigns campaign-id)
        campaign (ok campaign)
        err-not-found
    )
)

(define-read-only (get-matching-campaign-status (campaign-id uint))
    (match (map-get? matching-campaigns campaign-id)
        campaign (ok {
            remaining-match: (- (get max-match-amount campaign) (get current-matched campaign)),
            match-percentage-used: (/ (* (get current-matched campaign) u100)
                (get max-match-amount campaign)
            ),
            is-expired: (>= burn-block-height (get deadline campaign)),
            donations-matched: (get total-donations-matched campaign),
            active: (get active campaign),
        })
        err-not-found
    )
)

(define-read-only (calculate-match-preview
        (amount uint)
        (campaign-id uint)
    )
    (match (map-get? matching-campaigns campaign-id)
        campaign (let (
                (match-amount (/ (* amount (get match-ratio campaign)) u100))
                (available-match (- (get max-match-amount campaign) (get current-matched campaign)))
                (actual-match (if (<= match-amount available-match)
                    match-amount
                    available-match
                ))
            )
            (ok {
                original-donation: amount,
                matched-amount: actual-match,
                total-impact: (+ amount actual-match),
                match-ratio-used: (get match-ratio campaign),
            })
        )
        err-not-found
    )
)
