;; Educational Token Rewards System
;; A platform for rewarding educators who create and share open-source educational content

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-insufficient-balance (err u105))
(define-constant err-already-claimed (err u106))
(define-constant err-not-eligible (err u107))
(define-constant err-content-inactive (err u108))
(define-constant err-already-reviewed (err u109))
(define-constant err-self-review (err u110))
(define-constant err-not-verified (err u111))

;; Data Variables
(define-data-var contract-initialized bool false)
(define-data-var base-reward uint u1000)
(define-data-var verification-threshold uint u3)
(define-data-var total-content-count uint u0)
(define-data-var total-rewards-distributed uint u0)
(define-data-var platform-token-pool uint u10000000)
(define-data-var quality-bonus-multiplier uint u200)
(define-data-var engagement-weight uint u50)

;; Data Maps
(define-map educational-content
  { content-id: uint }
  {
    creator: principal,
    title: (string-ascii 100),
    subject: (string-ascii 50),
    difficulty-level: uint,
    created-at: uint,
    verification-count: uint,
    total-rating: uint,
    engagement-score: uint,
    status: (string-ascii 20),
    is-verified: bool,
    rewards-claimed: bool
  }
)

(define-map creator-profiles
  { creator: principal }
  {
    total-content: uint,
    total-rewards-earned: uint,
    reputation-score: uint,
    joined-at: uint,
    active-content: uint
  }
)

(define-map content-reviews
  { content-id: uint, reviewer: principal }
  {
    rating: uint,
    reviewed-at: uint,
    quality-score: uint
  }
)

(define-map reward-ledger
  { content-id: uint }
  {
    base-amount: uint,
    quality-bonus: uint,
    engagement-bonus: uint,
    total-reward: uint,
    calculated-at: uint,
    claimed: bool
  }
)

(define-map engagement-metrics
  { content-id: uint }
  {
    view-count: uint,
    download-count: uint,
    feedback-count: uint,
    last-updated: uint
  }
)

(define-map creator-claims
  { creator: principal, content-id: uint }
  {
    claimed-amount: uint,
    claimed-at: uint
  }
)

;; Private Functions
(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (calculate-quality-bonus (rating uint) (verification-count uint))
  (let
    (
      (avg-rating (/ rating verification-count))
      (bonus-percentage (if (>= avg-rating u8)
                          u500
                          (if (>= avg-rating u6)
                            u300
                            (if (>= avg-rating u4)
                              u150
                              u50))))
    )
    (/ (* (var-get base-reward) bonus-percentage) u100)
  )
)

(define-private (calculate-engagement-bonus (engagement-score uint))
  (let
    (
      (weight (var-get engagement-weight))
      (bonus (/ (* engagement-score weight) u100))
    )
    bonus
  )
)

(define-private (update-creator-stats (creator principal) (reward uint))
  (let
    (
      (current-profile (default-to
        { total-content: u0, total-rewards-earned: u0, reputation-score: u0, joined-at: u0, active-content: u0 }
        (map-get? creator-profiles { creator: creator })
      ))
    )
    (map-set creator-profiles
      { creator: creator }
      (merge current-profile {
        total-rewards-earned: (+ (get total-rewards-earned current-profile) reward),
        reputation-score: (+ (get reputation-score current-profile) u10)
      })
    )
    (ok true)
  )
)

;; Public Functions

;; Initialize the contract with default parameters
(define-public (initialize-contract)
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (not (var-get contract-initialized)) err-already-exists)
    (var-set contract-initialized true)
    (ok true)
  )
)

;; Register new educational content
(define-public (register-content (title (string-ascii 100)) (subject (string-ascii 50)) (difficulty uint))
  (let
    (
      (content-id (+ (var-get total-content-count) u1))
      (creator tx-sender)
      (current-profile (default-to
        { total-content: u0, total-rewards-earned: u0, reputation-score: u0, joined-at: u0, active-content: u0 }
        (map-get? creator-profiles { creator: creator })
      ))
    )
    (asserts! (> (len title) u0) err-invalid-input)
    (asserts! (> (len subject) u0) err-invalid-input)
    (asserts! (and (>= difficulty u1) (<= difficulty u5)) err-invalid-input)
    
    (map-set educational-content
      { content-id: content-id }
      {
        creator: creator,
        title: title,
        subject: subject,
        difficulty-level: difficulty,
        created-at: stacks-block-height,
        verification-count: u0,
        total-rating: u0,
        engagement-score: u0,
        status: "pending",
        is-verified: false,
        rewards-claimed: false
      }
    )
    
    (map-set engagement-metrics
      { content-id: content-id }
      {
        view-count: u0,
        download-count: u0,
        feedback-count: u0,
        last-updated: stacks-block-height
      }
    )
    
    (map-set creator-profiles
      { creator: creator }
      (merge current-profile {
        total-content: (+ (get total-content current-profile) u1),
        active-content: (+ (get active-content current-profile) u1),
        joined-at: (if (is-eq (get total-content current-profile) u0) stacks-block-height (get joined-at current-profile))
      })
    )
    
    (var-set total-content-count content-id)
    (ok content-id)
  )
)

;; Submit a peer review for content
(define-public (verify-content (content-id uint) (rating uint) (quality-score uint))
  (let
    (
      (content (unwrap! (map-get? educational-content { content-id: content-id }) err-not-found))
      (reviewer tx-sender)
    )
    (asserts! (not (is-eq reviewer (get creator content))) err-self-review)
    (asserts! (is-none (map-get? content-reviews { content-id: content-id, reviewer: reviewer })) err-already-reviewed)
    (asserts! (and (>= rating u1) (<= rating u10)) err-invalid-input)
    (asserts! (and (>= quality-score u1) (<= quality-score u10)) err-invalid-input)
    
    (map-set content-reviews
      { content-id: content-id, reviewer: reviewer }
      {
        rating: rating,
        reviewed-at: stacks-block-height,
        quality-score: quality-score
      }
    )
    
    (let
      (
        (new-verification-count (+ (get verification-count content) u1))
        (new-total-rating (+ (get total-rating content) rating))
        (is-now-verified (>= new-verification-count (var-get verification-threshold)))
      )
      (map-set educational-content
        { content-id: content-id }
        (merge content {
          verification-count: new-verification-count,
          total-rating: new-total-rating,
          is-verified: is-now-verified,
          status: (if is-now-verified "verified" "pending")
        })
      )
      (ok true)
    )
  )
)

;; Track engagement metrics for content
(define-public (track-engagement (content-id uint) (view-increment uint) (download-increment uint))
  (let
    (
      (content (unwrap! (map-get? educational-content { content-id: content-id }) err-not-found))
      (metrics (unwrap! (map-get? engagement-metrics { content-id: content-id }) err-not-found))
    )
    (asserts! (is-eq (get status content) "verified") err-not-verified)
    
    (let
      (
        (new-view-count (+ (get view-count metrics) view-increment))
        (new-download-count (+ (get download-count metrics) download-increment))
        (new-engagement-score (+ new-view-count (* new-download-count u5)))
      )
      (map-set engagement-metrics
        { content-id: content-id }
        (merge metrics {
          view-count: new-view-count,
          download-count: new-download-count,
          last-updated: stacks-block-height
        })
      )
      
      (map-set educational-content
        { content-id: content-id }
        (merge content {
          engagement-score: new-engagement-score
        })
      )
      (ok true)
    )
  )
)

;; Calculate rewards for specific content
(define-public (calculate-rewards (content-id uint))
  (let
    (
      (content (unwrap! (map-get? educational-content { content-id: content-id }) err-not-found))
    )
    (asserts! (get is-verified content) err-not-verified)
    (asserts! (> (get verification-count content) u0) err-not-eligible)
    
    (let
      (
        (base-amount (var-get base-reward))
        (quality-bonus (calculate-quality-bonus (get total-rating content) (get verification-count content)))
        (engagement-bonus (calculate-engagement-bonus (get engagement-score content)))
        (total-reward (+ (+ base-amount quality-bonus) engagement-bonus))
      )
      (map-set reward-ledger
        { content-id: content-id }
        {
          base-amount: base-amount,
          quality-bonus: quality-bonus,
          engagement-bonus: engagement-bonus,
          total-reward: total-reward,
          calculated-at: stacks-block-height,
          claimed: false
        }
      )
      (ok total-reward)
    )
  )
)

;; Claim accumulated rewards for content
(define-public (claim-rewards (content-id uint))
  (let
    (
      (content (unwrap! (map-get? educational-content { content-id: content-id }) err-not-found))
      (creator (get creator content))
      (reward-info (unwrap! (map-get? reward-ledger { content-id: content-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender creator) err-unauthorized)
    (asserts! (not (get claimed reward-info)) err-already-claimed)
    (asserts! (get is-verified content) err-not-verified)
    (asserts! (<= (get total-reward reward-info) (var-get platform-token-pool)) err-insufficient-balance)
    
    (map-set reward-ledger
      { content-id: content-id }
      (merge reward-info { claimed: true })
    )
    
    (map-set educational-content
      { content-id: content-id }
      (merge content { rewards-claimed: true })
    )
    
    (map-set creator-claims
      { creator: creator, content-id: content-id }
      {
        claimed-amount: (get total-reward reward-info),
        claimed-at: stacks-block-height
      }
    )
    
    (var-set platform-token-pool (- (var-get platform-token-pool) (get total-reward reward-info)))
    (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) (get total-reward reward-info)))
    
    (unwrap-panic (update-creator-stats creator (get total-reward reward-info)))
    (ok (get total-reward reward-info))
  )
)

;; Update content status
(define-public (update-content-status (content-id uint) (new-status (string-ascii 20)))
  (let
    (
      (content (unwrap! (map-get? educational-content { content-id: content-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator content)) err-unauthorized)
    
    (map-set educational-content
      { content-id: content-id }
      (merge content { status: new-status })
    )
    (ok true)
  )
)

;; Administrative function to update base reward rate
(define-public (update-reward-rate (new-rate uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (> new-rate u0) err-invalid-input)
    (var-set base-reward new-rate)
    (ok true)
  )
)

;; Administrative function to set verification threshold
(define-public (set-verification-threshold (new-threshold uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (> new-threshold u0) err-invalid-input)
    (var-set verification-threshold new-threshold)
    (ok true)
  )
)

;; Administrative function to add tokens to platform pool
(define-public (add-to-token-pool (amount uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-input)
    (var-set platform-token-pool (+ (var-get platform-token-pool) amount))
    (ok true)
  )
)

;; Read-only Functions

;; Get content details
(define-read-only (get-content-details (content-id uint))
  (map-get? educational-content { content-id: content-id })
)

;; Get creator profile information
(define-read-only (get-creator-stats (creator principal))
  (map-get? creator-profiles { creator: creator })
)

;; Get engagement metrics for content
(define-read-only (get-engagement-metrics (content-id uint))
  (map-get? engagement-metrics { content-id: content-id })
)

;; Get reward information
(define-read-only (get-reward-info (content-id uint))
  (map-get? reward-ledger { content-id: content-id })
)

;; Get review details
(define-read-only (get-review (content-id uint) (reviewer principal))
  (map-get? content-reviews { content-id: content-id, reviewer: reviewer })
)

;; Check if content is eligible for rewards
(define-read-only (check-eligibility (content-id uint))
  (match (map-get? educational-content { content-id: content-id })
    content
      (ok {
        is-verified: (get is-verified content),
        verification-count: (get verification-count content),
        meets-threshold: (>= (get verification-count content) (var-get verification-threshold)),
        already-claimed: (get rewards-claimed content)
      })
    err-not-found
  )
)

;; Get total rewards for a creator
(define-read-only (get-total-creator-rewards (creator principal))
  (match (map-get? creator-profiles { creator: creator })
    profile (ok (get total-rewards-earned profile))
    err-not-found
  )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  (ok {
    total-content: (var-get total-content-count),
    total-rewards-distributed: (var-get total-rewards-distributed),
    platform-pool: (var-get platform-token-pool),
    base-reward: (var-get base-reward),
    verification-threshold: (var-get verification-threshold)
  })
)

;; Get claim information
(define-read-only (get-claim-info (creator principal) (content-id uint))
  (map-get? creator-claims { creator: creator, content-id: content-id })
)

;; Check if user has reviewed content
(define-read-only (has-reviewed (content-id uint) (reviewer principal))
  (is-some (map-get? content-reviews { content-id: content-id, reviewer: reviewer }))
)

;; title: educational-rewards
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

