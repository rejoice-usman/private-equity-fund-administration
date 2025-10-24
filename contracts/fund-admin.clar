;; title: fund-admin
;; version: 1.0.0
;; summary: Private equity fund management platform
;; description: Handles capital calls, distribution processing, investor reporting, and compliance for PE fund administrators

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-paid (err u102))
(define-constant err-unauthorized (err u103))

(define-data-var capital-call-nonce uint u0)
(define-data-var distribution-nonce uint u0)

(define-map investors
  { investor: principal }
  {
    commitment-amount: uint,
    total-contributed: uint,
    total-distributions: uint,
    active: bool
  }
)

(define-map capital-calls
  { call-id: uint }
  {
    call-amount: uint,
    due-date: uint,
    purpose: (string-ascii 100),
    status: (string-ascii 20)
  }
)

(define-map capital-call-responses
  { call-id: uint, investor: principal }
  {
    amount-paid: uint,
    payment-date: uint,
    completed: bool
  }
)

(define-map distributions
  { distribution-id: uint }
  {
    total-amount: uint,
    distribution-date: uint,
    distribution-type: (string-ascii 50),
    completed: bool
  }
)

(define-map investor-distributions
  { distribution-id: uint, investor: principal }
  { amount: uint, claimed: bool }
)

(define-public (register-investor (investor principal) (commitment uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set investors
      { investor: investor }
      {
        commitment-amount: commitment,
        total-contributed: u0,
        total-distributions: u0,
        active: true
      }
    )
    (ok true)
  )
)

(define-public (issue-capital-call (amount uint) (due-date uint) (purpose (string-ascii 100)))
  (let
    (
      (call-id (+ (var-get capital-call-nonce) u1))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set capital-calls
      { call-id: call-id }
      {
        call-amount: amount,
        due-date: due-date,
        purpose: purpose,
        status: "pending"
      }
    )
    (var-set capital-call-nonce call-id)
    (ok call-id)
  )
)

(define-public (respond-to-capital-call (call-id uint) (amount uint))
  (let
    (
      (call (unwrap! (map-get? capital-calls { call-id: call-id }) err-not-found))
      (investor-data (unwrap! (map-get? investors { investor: tx-sender }) err-unauthorized))
      (existing-response (map-get? capital-call-responses { call-id: call-id, investor: tx-sender }))
    )
    (asserts! (get active investor-data) err-unauthorized)
    (asserts! (is-none existing-response) err-already-paid)
    (map-set capital-call-responses
      { call-id: call-id, investor: tx-sender }
      {
        amount-paid: amount,
        payment-date: stacks-block-height,
        completed: true
      }
    )
    (map-set investors
      { investor: tx-sender }
      (merge investor-data { total-contributed: (+ (get total-contributed investor-data) amount) })
    )
    (ok true)
  )
)

(define-public (create-distribution (total-amount uint) (dist-type (string-ascii 50)))
  (let
    (
      (dist-id (+ (var-get distribution-nonce) u1))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set distributions
      { distribution-id: dist-id }
      {
        total-amount: total-amount,
        distribution-date: stacks-block-height,
        distribution-type: dist-type,
        completed: false
      }
    )
    (var-set distribution-nonce dist-id)
    (ok dist-id)
  )
)

(define-public (allocate-distribution (dist-id uint) (investor principal) (amount uint))
  (let
    (
      (dist (unwrap! (map-get? distributions { distribution-id: dist-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set investor-distributions
      { distribution-id: dist-id, investor: investor }
      { amount: amount, claimed: false }
    )
    (ok true)
  )
)

(define-public (claim-distribution (dist-id uint))
  (let
    (
      (allocation (unwrap! (map-get? investor-distributions { distribution-id: dist-id, investor: tx-sender }) err-not-found))
      (investor-data (unwrap! (map-get? investors { investor: tx-sender }) err-unauthorized))
    )
    (asserts! (not (get claimed allocation)) err-already-paid)
    (map-set investor-distributions
      { distribution-id: dist-id, investor: tx-sender }
      (merge allocation { claimed: true })
    )
    (map-set investors
      { investor: tx-sender }
      (merge investor-data { total-distributions: (+ (get total-distributions investor-data) (get amount allocation)) })
    )
    (ok true)
  )
)

(define-read-only (get-investor (investor principal))
  (ok (map-get? investors { investor: investor }))
)

(define-read-only (get-capital-call (call-id uint))
  (ok (map-get? capital-calls { call-id: call-id }))
)

(define-read-only (get-distribution (dist-id uint))
  (ok (map-get? distributions { distribution-id: dist-id }))
)

(define-read-only (get-investor-distribution (dist-id uint) (investor principal))
  (ok (map-get? investor-distributions { distribution-id: dist-id, investor: investor }))
)
