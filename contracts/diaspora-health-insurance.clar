;; Diaspora Health Insurance Platform
;; A blockchain-based system for diaspora communities to provide health coverage for families

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-policy-inactive (err u104))
(define-constant err-insufficient-coverage (err u105))
(define-constant err-already-processed (err u106))
(define-constant err-invalid-status (err u107))
(define-constant err-payment-required (err u108))
(define-constant err-invalid-beneficiary (err u109))
(define-constant err-duplicate-claim (err u110))
(define-constant err-expired-policy (err u111))

;; Policy status codes
(define-constant status-active u1)
(define-constant status-suspended u2)
(define-constant status-expired u3)
(define-constant status-cancelled u4)

;; Claim status codes
(define-constant claim-pending u1)
(define-constant claim-approved u2)
(define-constant claim-rejected u3)
(define-constant claim-paid u4)

;; Payment frequency codes
(define-constant freq-monthly u1)
(define-constant freq-quarterly u3)
(define-constant freq-annually u12)

;; Data Variables
(define-data-var policy-nonce uint u0)
(define-data-var claim-nonce uint u0)
(define-data-var payment-nonce uint u0)
(define-data-var minimum-premium uint u1000000)
(define-data-var maximum-coverage uint u100000000)
(define-data-var grace-period-blocks uint u4320)
(define-data-var platform-fee-percent uint u5)

;; Data Maps

;; Policy information storage
(define-map policies
  { policy-id: uint }
  {
    policyholder: principal,
    beneficiary-name: (string-ascii 100),
    beneficiary-id: (string-ascii 50),
    coverage-amount: uint,
    premium-amount: uint,
    payment-frequency: uint,
    start-block: uint,
    end-block: uint,
    status: uint,
    total-paid: uint,
    coverage-used: uint,
    last-payment-block: uint,
    next-payment-due: uint
  }
)

;; Policyholder to policy IDs mapping
(define-map policyholder-policies
  { holder: principal, index: uint }
  { policy-id: uint }
)

(define-map policyholder-policy-count
  { holder: principal }
  { count: uint }
)

;; Claims storage
(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    claim-amount: uint,
    submission-block: uint,
    status: uint,
    processor: (optional principal),
    processing-block: (optional uint),
    rejection-reason: (optional (string-ascii 200)),
    disbursement-block: (optional uint),
    medical-facility: (string-ascii 100),
    treatment-description: (string-ascii 200)
  }
)

;; Policy to claims mapping
(define-map policy-claims
  { policy-id: uint, index: uint }
  { claim-id: uint }
)

(define-map policy-claim-count
  { policy-id: uint }
  { count: uint }
)

;; Payment history
(define-map payments
  { payment-id: uint }
  {
    policy-id: uint,
    payer: principal,
    amount: uint,
    payment-block: uint,
    coverage-period-start: uint,
    coverage-period-end: uint
  }
)

;; Policy to payments mapping
(define-map policy-payments
  { policy-id: uint, index: uint }
  { payment-id: uint }
)

(define-map policy-payment-count
  { policy-id: uint }
  { count: uint }
)

;; Administrator roles
(define-map administrators
  { admin: principal }
  { active: bool }
)

;; Private Functions

(define-private (is-administrator (user principal))
  (or
    (is-eq user contract-owner)
    (default-to false (get active (map-get? administrators { admin: user })))
  )
)

(define-private (calculate-period-blocks (frequency uint))
  (if (is-eq frequency freq-monthly)
    u4320
    (if (is-eq frequency freq-quarterly)
      u12960
      u51840
    )
  )
)

(define-private (is-policy-valid (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data
      (is-eq (get status policy-data) status-active)
    false
  )
)

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percent)) u100)
)

;; Read-Only Functions

(define-read-only (get-policy-by-id (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-claim-by-id (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-payment-by-id (payment-id uint))
  (map-get? payments { payment-id: payment-id })
)

(define-read-only (get-policyholder-policy-at-index (holder principal) (index uint))
  (map-get? policyholder-policies { holder: holder, index: index })
)

(define-read-only (get-policyholder-policy-count-data (holder principal))
  (default-to { count: u0 } (map-get? policyholder-policy-count { holder: holder }))
)

(define-read-only (get-policy-claim-at-index (policy-id uint) (index uint))
  (map-get? policy-claims { policy-id: policy-id, index: index })
)

(define-read-only (get-policy-claim-count-data (policy-id uint))
  (default-to { count: u0 } (map-get? policy-claim-count { policy-id: policy-id }))
)

(define-read-only (get-policy-payment-at-index (policy-id uint) (index uint))
  (map-get? policy-payments { policy-id: policy-id, index: index })
)

(define-read-only (get-policy-payment-count-data (policy-id uint))
  (default-to { count: u0 } (map-get? policy-payment-count { policy-id: policy-id }))
)

(define-read-only (check-policy-validity (policy-id uint))
  (ok (is-policy-valid policy-id))
)

(define-read-only (calculate-coverage-utilization (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data
      (ok {
        coverage-amount: (get coverage-amount policy-data),
        coverage-used: (get coverage-used policy-data),
        coverage-remaining: (- (get coverage-amount policy-data) (get coverage-used policy-data)),
        utilization-percent: (if (> (get coverage-amount policy-data) u0)
          (/ (* (get coverage-used policy-data) u100) (get coverage-amount policy-data))
          u0
        )
      })
    err-not-found
  )
)

(define-read-only (get-policy-details (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data
      (ok {
        policy-id: policy-id,
        policyholder: (get policyholder policy-data),
        beneficiary-name: (get beneficiary-name policy-data),
        beneficiary-id: (get beneficiary-id policy-data),
        coverage-amount: (get coverage-amount policy-data),
        premium-amount: (get premium-amount policy-data),
        payment-frequency: (get payment-frequency policy-data),
        status: (get status policy-data),
        coverage-used: (get coverage-used policy-data),
        coverage-remaining: (- (get coverage-amount policy-data) (get coverage-used policy-data)),
        next-payment-due: (get next-payment-due policy-data),
        is-valid: (is-policy-valid policy-id)
      })
    err-not-found
  )
)

(define-read-only (get-claim-status (claim-id uint))
  (match (map-get? claims { claim-id: claim-id })
    claim-data
      (ok {
        claim-id: claim-id,
        policy-id: (get policy-id claim-data),
        claimant: (get claimant claim-data),
        claim-amount: (get claim-amount claim-data),
        status: (get status claim-data),
        submission-block: (get submission-block claim-data),
        processing-block: (get processing-block claim-data),
        rejection-reason: (get rejection-reason claim-data)
      })
    err-not-found
  )
)

(define-read-only (is-admin (user principal))
  (ok (is-administrator user))
)

(define-read-only (get-contract-stats)
  (ok {
    total-policies: (var-get policy-nonce),
    total-claims: (var-get claim-nonce),
    total-payments: (var-get payment-nonce),
    minimum-premium: (var-get minimum-premium),
    maximum-coverage: (var-get maximum-coverage),
    platform-fee-percent: (var-get platform-fee-percent)
  })
)

;; Public Functions

(define-public (register-policy
  (beneficiary-name (string-ascii 100))
  (beneficiary-id (string-ascii 50))
  (coverage-amount uint)
  (premium-amount uint)
  (payment-frequency uint)
  (coverage-duration-blocks uint)
)
  (let
    (
      (policy-id (+ (var-get policy-nonce) u1))
      (policyholder tx-sender)
      (holder-count (get count (get-policyholder-policy-count-data policyholder)))
      (current-block burn-block-height)
    )
    (asserts! (>= premium-amount (var-get minimum-premium)) err-invalid-amount)
    (asserts! (<= coverage-amount (var-get maximum-coverage)) err-invalid-amount)
    (asserts! (> coverage-amount u0) err-invalid-amount)
    (asserts! (or (is-eq payment-frequency freq-monthly)
                  (is-eq payment-frequency freq-quarterly)
                  (is-eq payment-frequency freq-annually))
              err-invalid-status)
    
    (try! (stx-transfer? premium-amount tx-sender (as-contract tx-sender)))
    
    (map-set policies
      { policy-id: policy-id }
      {
        policyholder: policyholder,
        beneficiary-name: beneficiary-name,
        beneficiary-id: beneficiary-id,
        coverage-amount: coverage-amount,
        premium-amount: premium-amount,
        payment-frequency: payment-frequency,
        start-block: current-block,
        end-block: (+ current-block coverage-duration-blocks),
        status: status-active,
        total-paid: premium-amount,
        coverage-used: u0,
        last-payment-block: current-block,
        next-payment-due: (+ current-block (calculate-period-blocks payment-frequency))
      }
    )
    
    (map-set policyholder-policies
      { holder: policyholder, index: holder-count }
      { policy-id: policy-id }
    )
    
    (map-set policyholder-policy-count
      { holder: policyholder }
      { count: (+ holder-count u1) }
    )
    
    (var-set policy-nonce policy-id)
    (ok policy-id)
  )
)

(define-public (pay-premium (policy-id uint))
  (let
    (
      (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
      (payment-id (+ (var-get payment-nonce) u1))
      (payment-count (get count (get-policy-payment-count-data policy-id)))
      (period-blocks (calculate-period-blocks (get payment-frequency policy-data)))
      (current-block burn-block-height)
    )
    (asserts! (is-eq tx-sender (get policyholder policy-data)) err-unauthorized)
    (asserts! (not (is-eq (get status policy-data) status-cancelled)) err-policy-inactive)
    
    (try! (stx-transfer? (get premium-amount policy-data) tx-sender (as-contract tx-sender)))
    
    (map-set payments
      { payment-id: payment-id }
      {
        policy-id: policy-id,
        payer: tx-sender,
        amount: (get premium-amount policy-data),
        payment-block: current-block,
        coverage-period-start: current-block,
        coverage-period-end: (+ current-block period-blocks)
      }
    )
    
    (map-set policy-payments
      { policy-id: policy-id, index: payment-count }
      { payment-id: payment-id }
    )
    
    (map-set policy-payment-count
      { policy-id: policy-id }
      { count: (+ payment-count u1) }
    )
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy-data {
        total-paid: (+ (get total-paid policy-data) (get premium-amount policy-data)),
        last-payment-block: current-block,
        next-payment-due: (+ current-block period-blocks),
        status: status-active
      })
    )
    
    (var-set payment-nonce payment-id)
    (ok payment-id)
  )
)

(define-public (submit-claim
  (policy-id uint)
  (claim-amount uint)
  (medical-facility (string-ascii 100))
  (treatment-description (string-ascii 200))
)
  (let
    (
      (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
      (claim-id (+ (var-get claim-nonce) u1))
      (claim-count (get count (get-policy-claim-count-data policy-id)))
      (current-block burn-block-height)
    )
    (asserts! (is-policy-valid policy-id) err-policy-inactive)
    (asserts! (> claim-amount u0) err-invalid-amount)
    (asserts! (<= (+ (get coverage-used policy-data) claim-amount) (get coverage-amount policy-data))
              err-insufficient-coverage)
    
    (map-set claims
      { claim-id: claim-id }
      {
        policy-id: policy-id,
        claimant: tx-sender,
        claim-amount: claim-amount,
        submission-block: current-block,
        status: claim-pending,
        processor: none,
        processing-block: none,
        rejection-reason: none,
        disbursement-block: none,
        medical-facility: medical-facility,
        treatment-description: treatment-description
      }
    )
    
    (map-set policy-claims
      { policy-id: policy-id, index: claim-count }
      { claim-id: claim-id }
    )
    
    (map-set policy-claim-count
      { policy-id: policy-id }
      { count: (+ claim-count u1) }
    )
    
    (var-set claim-nonce claim-id)
    (ok claim-id)
  )
)

(define-public (process-claim (claim-id uint) (approve bool) (rejection-reason (optional (string-ascii 200))))
  (let
    (
      (claim-data (unwrap! (map-get? claims { claim-id: claim-id }) err-not-found))
      (policy-data (unwrap! (map-get? policies { policy-id: (get policy-id claim-data) }) err-not-found))
      (current-block burn-block-height)
    )
    (asserts! (is-administrator tx-sender) err-unauthorized)
    (asserts! (is-eq (get status claim-data) claim-pending) err-already-processed)
    (asserts! (is-policy-valid (get policy-id claim-data)) err-policy-inactive)
    
    (if approve
      (begin
        (map-set claims
          { claim-id: claim-id }
          (merge claim-data {
            status: claim-approved,
            processor: (some tx-sender),
            processing-block: (some current-block)
          })
        )
        (map-set policies
          { policy-id: (get policy-id claim-data) }
          (merge policy-data {
            coverage-used: (+ (get coverage-used policy-data) (get claim-amount claim-data))
          })
        )
        (ok true)
      )
      (begin
        (map-set claims
          { claim-id: claim-id }
          (merge claim-data {
            status: claim-rejected,
            processor: (some tx-sender),
            processing-block: (some current-block),
            rejection-reason: rejection-reason
          })
        )
        (ok false)
      )
    )
  )
)

(define-public (disburse-claim (claim-id uint) (recipient principal))
  (let
    (
      (claim-data (unwrap! (map-get? claims { claim-id: claim-id }) err-not-found))
      (policy-data (unwrap! (map-get? policies { policy-id: (get policy-id claim-data) }) err-not-found))
      (platform-fee (calculate-platform-fee (get claim-amount claim-data)))
      (disbursement-amount (- (get claim-amount claim-data) platform-fee))
      (current-block burn-block-height)
    )
    (asserts! (is-administrator tx-sender) err-unauthorized)
    (asserts! (is-eq (get status claim-data) claim-approved) err-invalid-status)
    
    (try! (as-contract (stx-transfer? disbursement-amount tx-sender recipient)))
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    
    (map-set claims
      { claim-id: claim-id }
      (merge claim-data {
        status: claim-paid,
        disbursement-block: (some current-block)
      })
    )
    
    (ok disbursement-amount)
  )
)

(define-public (update-policy-status (policy-id uint) (new-status uint))
  (let
    (
      (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
    )
    (asserts! (is-administrator tx-sender) err-unauthorized)
    (asserts! (or (is-eq new-status status-active)
                  (is-eq new-status status-suspended)
                  (is-eq new-status status-expired)
                  (is-eq new-status status-cancelled))
              err-invalid-status)
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy-data { status: new-status })
    )
    
    (ok true)
  )
)

(define-public (renew-policy (policy-id uint) (additional-blocks uint))
  (let
    (
      (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get policyholder policy-data)) err-unauthorized)
    (asserts! (>= (get total-paid policy-data) (get premium-amount policy-data)) err-payment-required)
    
    (try! (stx-transfer? (get premium-amount policy-data) tx-sender (as-contract tx-sender)))
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy-data {
        end-block: (+ (get end-block policy-data) additional-blocks),
        total-paid: (+ (get total-paid policy-data) (get premium-amount policy-data)),
        status: status-active
      })
    )
    
    (ok true)
  )
)

(define-public (add-administrator (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set administrators { admin: new-admin } { active: true })
    (ok true)
  )
)

(define-public (remove-administrator (admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set administrators { admin: admin } { active: false })
    (ok true)
  )
)

(define-public (update-minimum-premium (new-minimum uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set minimum-premium new-minimum)
    (ok true)
  )
)

(define-public (update-maximum-coverage (new-maximum uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set maximum-coverage new-maximum)
    (ok true)
  )
)

(define-public (update-platform-fee (new-fee-percent uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee-percent u20) err-invalid-amount)
    (var-set platform-fee-percent new-fee-percent)
    (ok true)
  )
)

(define-public (update-grace-period (new-grace-period uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set grace-period-blocks new-grace-period)
    (ok true)
  )
)

;; title: diaspora-health-insurance
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

