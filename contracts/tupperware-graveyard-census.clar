;; title: tupperware-graveyard-census
;; version: 1.0.0
;; summary: Tracks forgotten containers growing science experiments in the fridge
;; description: This contract maintains an on-chain ledger of container purchases,
;;              usage, and those lost to the back-of-fridge void with odor ratings.

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_CONTAINER_NOT_FOUND (err u101))
(define-constant ERR_INVALID_ODOR_RATING (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INVALID_STATUS (err u104))
(define-constant ERR_CANNOT_MODIFY (err u105))
(define-constant ERR_INVALID_QUANTITY (err u106))

;; Container status codes
(define-constant STATUS_PURCHASED u1)
(define-constant STATUS_IN_USE u2)
(define-constant STATUS_FORGOTTEN u3)
(define-constant STATUS_LOST_FOREVER u4)

;; Data Variables
(define-data-var total-containers-purchased uint u0)
(define-data-var containers-in-use uint u0)
(define-data-var containers-forgotten uint u0)
(define-data-var containers-lost uint u0)
(define-data-var next-container-id uint u1)

;; Data Maps
(define-map containers
  { container-id: uint }
  {
    owner: principal,
    purchase-date: uint,
    status: uint,
    odor-rating: uint,
    days-forgotten: uint,
    last-update: uint,
    container-type: (string-ascii 50),
    original-contents: (string-ascii 100)
  }
)

(define-map user-container-count
  { user: principal }
  {
    total: uint,
    in-use: uint,
    forgotten: uint,
    lost: uint
  }
)

(define-map container-history
  { container-id: uint, event-id: uint }
  {
    event-type: (string-ascii 50),
    timestamp: uint,
    description: (string-ascii 200)
  }
)

;; Private Functions

(define-private (is-valid-status (status uint))
  (or 
    (is-eq status STATUS_PURCHASED)
    (or
      (is-eq status STATUS_IN_USE)
      (or
        (is-eq status STATUS_FORGOTTEN)
        (is-eq status STATUS_LOST_FOREVER)
      )
    )
  )
)

(define-private (is-valid-odor-rating (rating uint))
  (and (>= rating u0) (<= rating u10))
)

(define-private (update-global-stats (old-status uint) (new-status uint))
  (begin
    ;; Decrement old status counter
    (if (is-eq old-status STATUS_IN_USE)
      (var-set containers-in-use (- (var-get containers-in-use) u1))
      (if (is-eq old-status STATUS_FORGOTTEN)
        (var-set containers-forgotten (- (var-get containers-forgotten) u1))
        (if (is-eq old-status STATUS_LOST_FOREVER)
          (var-set containers-lost (- (var-get containers-lost) u1))
          true
        )
      )
    )
    ;; Increment new status counter
    (if (is-eq new-status STATUS_IN_USE)
      (var-set containers-in-use (+ (var-get containers-in-use) u1))
      (if (is-eq new-status STATUS_FORGOTTEN)
        (var-set containers-forgotten (+ (var-get containers-forgotten) u1))
        (if (is-eq new-status STATUS_LOST_FOREVER)
          (var-set containers-lost (+ (var-get containers-lost) u1))
          true
        )
      )
    )
  )
)

;; Public Functions

(define-public (register-container-purchase 
    (container-type (string-ascii 50))
    (quantity uint))
  (let
    (
      (caller tx-sender)
      (current-stacks-block-height stacks-block-height)
      (start-id (var-get next-container-id))
    )
    (asserts! (> quantity u0) ERR_INVALID_QUANTITY)
    (asserts! (<= quantity u100) ERR_INVALID_QUANTITY)
    
    ;; Register each container
    (map register-single-container-helper 
      (list quantity)
    )
    
    ;; Update global stats
    (var-set total-containers-purchased 
      (+ (var-get total-containers-purchased) quantity))
    (var-set next-container-id (+ start-id quantity))
    
    ;; Update user stats
    (match (map-get? user-container-count { user: caller })
      existing-count
        (map-set user-container-count
          { user: caller }
          {
            total: (+ (get total existing-count) quantity),
            in-use: (get in-use existing-count),
            forgotten: (get forgotten existing-count),
            lost: (get lost existing-count)
          }
        )
      (map-set user-container-count
        { user: caller }
        { total: quantity, in-use: u0, forgotten: u0, lost: u0 }
      )
    )
    
    (ok start-id)
  )
)

(define-private (register-single-container-helper (qty uint))
  (let
    (
      (container-id (var-get next-container-id))
      (caller tx-sender)
    )
    (map-set containers
      { container-id: container-id }
      {
        owner: caller,
        purchase-date: stacks-block-height,
        status: STATUS_PURCHASED,
        odor-rating: u0,
        days-forgotten: u0,
        last-update: stacks-block-height,
        container-type: "plastic-container",
        original-contents: "meal-prep-dreams"
      }
    )
    (var-set next-container-id (+ container-id u1))
    true
  )
)

(define-public (mark-container-in-use (container-id uint) (contents (string-ascii 100)))
  (let
    (
      (container (unwrap! (map-get? containers { container-id: container-id }) ERR_CONTAINER_NOT_FOUND))
      (caller tx-sender)
    )
    (asserts! (is-eq (get owner container) caller) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status container) STATUS_PURCHASED) ERR_INVALID_STATUS)
    
    (map-set containers
      { container-id: container-id }
      (merge container {
        status: STATUS_IN_USE,
        original-contents: contents,
        last-update: stacks-block-height
      })
    )
    
    (update-global-stats (get status container) STATUS_IN_USE)
    
    ;; Update user stats
    (match (map-get? user-container-count { user: caller })
      existing-count
        (map-set user-container-count
          { user: caller }
          (merge existing-count { in-use: (+ (get in-use existing-count) u1) })
        )
      true
    )
    
    (ok true)
  )
)

(define-public (report-forgotten-container 
    (container-id uint) 
    (odor-rating uint)
    (days-forgotten uint))
  (let
    (
      (container (unwrap! (map-get? containers { container-id: container-id }) ERR_CONTAINER_NOT_FOUND))
      (caller tx-sender)
    )
    (asserts! (is-eq (get owner container) caller) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status container) STATUS_IN_USE) ERR_INVALID_STATUS)
    (asserts! (is-valid-odor-rating odor-rating) ERR_INVALID_ODOR_RATING)
    
    (map-set containers
      { container-id: container-id }
      (merge container {
        status: STATUS_FORGOTTEN,
        odor-rating: odor-rating,
        days-forgotten: days-forgotten,
        last-update: stacks-block-height
      })
    )
    
    (update-global-stats (get status container) STATUS_FORGOTTEN)
    
    ;; Update user stats
    (match (map-get? user-container-count { user: caller })
      existing-count
        (map-set user-container-count
          { user: caller }
          {
            total: (get total existing-count),
            in-use: (- (get in-use existing-count) u1),
            forgotten: (+ (get forgotten existing-count) u1),
            lost: (get lost existing-count)
          }
        )
      true
    )
    
    (ok true)
  )
)

(define-public (declare-container-lost (container-id uint))
  (let
    (
      (container (unwrap! (map-get? containers { container-id: container-id }) ERR_CONTAINER_NOT_FOUND))
      (caller tx-sender)
    )
    (asserts! (is-eq (get owner container) caller) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status container) STATUS_FORGOTTEN) ERR_INVALID_STATUS)
    
    (map-set containers
      { container-id: container-id }
      (merge container {
        status: STATUS_LOST_FOREVER,
        last-update: stacks-block-height
      })
    )
    
    (update-global-stats (get status container) STATUS_LOST_FOREVER)
    
    ;; Update user stats
    (match (map-get? user-container-count { user: caller })
      existing-count
        (map-set user-container-count
          { user: caller }
          {
            total: (get total existing-count),
            in-use: (get in-use existing-count),
            forgotten: (- (get forgotten existing-count) u1),
            lost: (+ (get lost existing-count) u1)
          }
        )
      true
    )
    
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-container-info (container-id uint))
  (map-get? containers { container-id: container-id })
)

(define-read-only (get-global-stats)
  (ok {
    total-purchased: (var-get total-containers-purchased),
    in-use: (var-get containers-in-use),
    forgotten: (var-get containers-forgotten),
    lost: (var-get containers-lost)
  })
)

(define-read-only (get-user-stats (user principal))
  (map-get? user-container-count { user: user })
)

(define-read-only (get-forgotten-percentage)
  (let
    (
      (total (var-get total-containers-purchased))
      (forgotten (var-get containers-forgotten))
    )
    (if (is-eq total u0)
      (ok u0)
      (ok (/ (* forgotten u100) total))
    )
  )
)

(define-read-only (get-reality-check-score (user principal))
  (match (map-get? user-container-count { user: user })
    stats
      (let
        (
          (total (get total stats))
          (forgotten (get forgotten stats))
          (lost (get lost stats))
          (failure-count (+ forgotten lost))
        )
        (if (is-eq total u0)
          (ok u100)
          (ok (- u100 (/ (* failure-count u100) total)))
        )
      )
    (ok u100)
  )
)

(define-read-only (is-container-owner (container-id uint) (user principal))
  (match (map-get? containers { container-id: container-id })
    container
      (ok (is-eq (get owner container) user))
    (ok false)
  )
)

(define-read-only (get-next-container-id)
  (ok (var-get next-container-id))
)


