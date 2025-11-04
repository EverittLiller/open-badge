;; badge-oracle
;; Feeds and aggregates off-chain data for badge

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-oracle-not-found (err u102))
(define-constant err-submission-not-found (err u103))
(define-constant err-invalid-data (err u104))
(define-constant err-stale-data (err u105))
(define-constant err-duplicate-submission (err u106))
(define-constant err-insufficient-confirmations (err u107))

;; Data Variables
(define-data-var submission-counter uint u0)
(define-data-var min-confirmations uint u3)
(define-data-var max-data-age uint u144) ;; ~1 day in blocks
(define-data-var total-oracles uint u0)

;; Data Maps
(define-map trusted-oracles
  { oracle: principal }
  {
    active: bool,
    submissions-count: uint,
    successful-submissions: uint,
    reputation-score: uint,
    added-at: uint
  }
)

(define-map data-submissions
  { submission-id: uint }
  {
    oracle: principal,
    data-key: (string-ascii 64),
    data-value: (buff 256),
    data-type: (string-ascii 32),
    submitted-at: uint,
    confirmed: bool,
    confirmations: uint
  }
)

(define-map aggregated-data
  { data-key: (string-ascii 64) }
  {
    current-value: (buff 256),
    last-updated: uint,
    update-count: uint,
    consensus-count: uint
  }
)

(define-map submission-confirmations
  { submission-id: uint, confirmer: principal }
  { confirmed-at: uint }
)

(define-map oracle-submissions
  { oracle: principal }
  { submission-ids: (list 100 uint) }
)

(define-map data-key-submissions
  { data-key: (string-ascii 64) }
  { submission-ids: (list 50 uint) }
)

;; Oracle Management Functions
(define-public (add-trusted-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set trusted-oracles
      { oracle: oracle }
      {
        active: true,
        submissions-count: u0,
        successful-submissions: u0,
        reputation-score: u100,
        added-at: stacks-block-height
      }
    )
    (var-set total-oracles (+ (var-get total-oracles) u1))
    (ok true)
  )
)

(define-public (revoke-oracle (oracle principal))
  (let
    (
      (oracle-data (unwrap! (map-get? trusted-oracles { oracle: oracle }) err-oracle-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set trusted-oracles
      { oracle: oracle }
      (merge oracle-data { active: false })
    ))
  )
)

(define-public (update-oracle-reputation (oracle principal) (new-score uint))
  (let
    (
      (oracle-data (unwrap! (map-get? trusted-oracles { oracle: oracle }) err-oracle-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set trusted-oracles
      { oracle: oracle }
      (merge oracle-data { reputation-score: new-score })
    ))
  )
)

;; Data Submission Functions
(define-public (submit-data
  (data-key (string-ascii 64))
  (data-value (buff 256))
  (data-type (string-ascii 32))
)
  (let
    (
      (oracle-data (unwrap! (map-get? trusted-oracles { oracle: tx-sender }) err-not-authorized))
      (submission-id (+ (var-get submission-counter) u1))
      (oracle-subs (default-to { submission-ids: (list) } (map-get? oracle-submissions { oracle: tx-sender })))
      (key-subs (default-to { submission-ids: (list) } (map-get? data-key-submissions { data-key: data-key })))
    )
    (asserts! (get active oracle-data) err-not-authorized)
    
    (map-set data-submissions
      { submission-id: submission-id }
      {
        oracle: tx-sender,
        data-key: data-key,
        data-value: data-value,
        data-type: data-type,
        submitted-at: stacks-block-height,
        confirmed: false,
        confirmations: u0
      }
    )
    
    (map-set oracle-submissions
      { oracle: tx-sender }
      { submission-ids: (unwrap-panic (as-max-len? (append (get submission-ids oracle-subs) submission-id) u100)) }
    )
    
    (map-set data-key-submissions
      { data-key: data-key }
      { submission-ids: (unwrap-panic (as-max-len? (append (get submission-ids key-subs) submission-id) u50)) }
    )
    
    (map-set trusted-oracles
      { oracle: tx-sender }
      (merge oracle-data { submissions-count: (+ (get submissions-count oracle-data) u1) })
    )
    
    (var-set submission-counter submission-id)
    (ok submission-id)
  )
)

(define-public (confirm-submission (submission-id uint))
  (let
    (
      (submission (unwrap! (map-get? data-submissions { submission-id: submission-id }) err-submission-not-found))
      (oracle-data (unwrap! (map-get? trusted-oracles { oracle: tx-sender }) err-not-authorized))
    )
    (asserts! (get active oracle-data) err-not-authorized)
    (asserts! (not (is-eq tx-sender (get oracle submission))) err-not-authorized)
    (asserts! (is-none (map-get? submission-confirmations { submission-id: submission-id, confirmer: tx-sender })) err-duplicate-submission)
    
    (map-set submission-confirmations
      { submission-id: submission-id, confirmer: tx-sender }
      { confirmed-at: stacks-block-height }
    )
    
    (let
      (
        (new-confirmations (+ (get confirmations submission) u1))
      )
      (map-set data-submissions
        { submission-id: submission-id }
        (merge submission { confirmations: new-confirmations })
      )
      
      (if (>= new-confirmations (var-get min-confirmations))
        (begin
          (map-set data-submissions
            { submission-id: submission-id }
            (merge submission { confirmed: true, confirmations: new-confirmations })
          )
          (update-aggregated-data (get data-key submission) (get data-value submission))
          (ok true)
        )
        (ok true)
      )
    )
  )
)

(define-private (update-aggregated-data (data-key (string-ascii 64)) (data-value (buff 256)))
  (let
    (
      (current-data (default-to 
        { current-value: 0x, last-updated: u0, update-count: u0, consensus-count: u0 }
        (map-get? aggregated-data { data-key: data-key })))
    )
    (begin
      (map-set aggregated-data
        { data-key: data-key }
        {
          current-value: data-value,
          last-updated: stacks-block-height,
          update-count: (+ (get update-count current-data) u1),
          consensus-count: (+ (get consensus-count current-data) u1)
        }
      )
      true
    )
  )
)

;; Configuration Functions
(define-public (set-min-confirmations (new-min uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set min-confirmations new-min))
  )
)

(define-public (set-max-data-age (new-age uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set max-data-age new-age))
  )
)

;; Read-only Functions
(define-read-only (get-oracle (oracle principal))
  (map-get? trusted-oracles { oracle: oracle })
)

(define-read-only (is-trusted-oracle (oracle principal))
  (match (map-get? trusted-oracles { oracle: oracle })
    oracle-data (get active oracle-data)
    false
  )
)

(define-read-only (get-submission (submission-id uint))
  (map-get? data-submissions { submission-id: submission-id })
)

(define-read-only (get-aggregated-data (data-key (string-ascii 64)))
  (map-get? aggregated-data { data-key: data-key })
)

(define-read-only (get-oracle-submissions (oracle principal))
  (map-get? oracle-submissions { oracle: oracle })
)

(define-read-only (get-data-key-submissions (data-key (string-ascii 64)))
  (map-get? data-key-submissions { data-key: data-key })
)

(define-read-only (get-submission-confirmation (submission-id uint) (confirmer principal))
  (map-get? submission-confirmations { submission-id: submission-id, confirmer: confirmer })
)

(define-read-only (get-submission-counter)
  (ok (var-get submission-counter))
)

(define-read-only (get-min-confirmations)
  (ok (var-get min-confirmations))
)

(define-read-only (get-max-data-age)
  (ok (var-get max-data-age))
)

(define-read-only (get-total-oracles)
  (ok (var-get total-oracles))
)

(define-read-only (is-data-fresh (data-key (string-ascii 64)))
  (match (map-get? aggregated-data { data-key: data-key })
    data
      (ok (< (- stacks-block-height (get last-updated data)) (var-get max-data-age)))
    (ok false)
  )
)

(define-read-only (is-submission-confirmed (submission-id uint))
  (match (map-get? data-submissions { submission-id: submission-id })
    submission (ok (get confirmed submission))
    err-submission-not-found
  )
)

;; title: badge-oracle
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

