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
