;; title: healthy-intention-decay-curve
;; version: 1.0.0
;; summary: Tracks Wednesday's 'screw it, ordering pizza' timestamp
;; description: This contract analyzes temporal patterns of dietary commitment,
;;              tracking meal prep confidence levels, decay rates, and breaking points.

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_SESSION_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_BROKEN (err u202))
(define-constant ERR_INVALID_CONFIDENCE (err u203))
(define-constant ERR_SESSION_ACTIVE (err u204))
(define-constant ERR_INVALID_ORDER_TYPE (err u205))
(define-constant ERR_TOO_EARLY (err u206))

;; Confidence levels
(define-constant CONFIDENCE_SUPERHUMAN u100)
(define-constant CONFIDENCE_HIGH u80)
(define-constant CONFIDENCE_MEDIUM u50)
(define-constant CONFIDENCE_LOW u20)
(define-constant CONFIDENCE_DELUSIONAL u0)

;; Days of week (Sunday = 0, Wednesday = 3)
(define-constant DAY_SUNDAY u0)
(define-constant DAY_MONDAY u1)
(define-constant DAY_TUESDAY u2)
(define-constant DAY_WEDNESDAY u3)
(define-constant DAY_THURSDAY u4)
(define-constant DAY_FRIDAY u5)
(define-constant DAY_SATURDAY u6)

;; Data Variables
(define-data-var total-sessions uint u0)
(define-data-var total-breaks uint u0)
(define-data-var wednesday-breaks uint u0)
(define-data-var average-survival-time uint u0)
(define-data-var next-session-id uint u1)

;; Data Maps
(define-map meal-prep-sessions
  { session-id: uint }
  {
    user: principal,
    start-block: uint,
    initial-confidence: uint,
    current-confidence: uint,
    break-point-block: uint,
    days-survived: uint,
    breaking-day: uint,
    is-broken: bool,
    total-doordash-orders: uint,
    meal-prep-type: (string-ascii 50)
  }
)

(define-map user-statistics
  { user: principal }
  {
    total-sessions: uint,
    successful-weeks: uint,
    failed-sessions: uint,
    wednesday-failure-rate: uint,
    best-streak: uint,
    current-streak: uint,
    total-orders: uint
  }
)

(define-map doordash-orders
  { session-id: uint, order-id: uint }
  {
    order-block: uint,
    day-of-week: uint,
    order-type: (string-ascii 50),
    guilt-level: uint,
    justification: (string-ascii 200)
  }
)

(define-map decay-history
  { session-id: uint, check-id: uint }
  {
    check-block: uint,
    confidence-level: uint,
    days-elapsed: uint,
    notes: (string-ascii 150)
  }
)

;; Private Functions

(define-private (is-valid-confidence (confidence uint))
  (and (>= confidence u0) (<= confidence u100))
)

(define-private (calculate-decay-rate (initial uint) (current uint) (days uint))
  (if (is-eq days u0)
    u0
    (if (>= initial current)
      (/ (- initial current) days)
      u0
    )
  )
)

(define-private (is-wednesday-block (day uint))
  (is-eq day DAY_WEDNESDAY)
)

(define-private (calculate-days-elapsed (start-block uint) (current-block uint))
  (/ (- current-block start-block) u144)
)

(define-private (update-user-statistics-on-break (user principal) (day uint))
  (match (map-get? user-statistics { user: user })
    existing-stats
      (let
        (
          (is-wednesday (is-wednesday-block day))
          (new-wednesday-rate 
            (if is-wednesday
              (+ (get wednesday-failure-rate existing-stats) u1)
              (get wednesday-failure-rate existing-stats)
            )
          )
        )
        (map-set user-statistics
          { user: user }
          {
            total-sessions: (get total-sessions existing-stats),
            successful-weeks: (get successful-weeks existing-stats),
            failed-sessions: (+ (get failed-sessions existing-stats) u1),
            wednesday-failure-rate: new-wednesday-rate,
            best-streak: (get best-streak existing-stats),
            current-streak: u0,
            total-orders: (+ (get total-orders existing-stats) u1)
          }
        )
        true
      )
    (map-set user-statistics
      { user: user }
      {
        total-sessions: u1,
        successful-weeks: u0,
        failed-sessions: u1,
        wednesday-failure-rate: (if (is-wednesday-block day) u1 u0),
        best-streak: u0,
        current-streak: u0,
        total-orders: u1
      }
    )
  )
)

;; Public Functions

(define-public (start-meal-prep-session 
    (initial-confidence uint)
    (meal-type (string-ascii 50)))
  (let
    (
      (caller tx-sender)
      (session-id (var-get next-session-id))
    )
    (asserts! (is-valid-confidence initial-confidence) ERR_INVALID_CONFIDENCE)
    
    (map-set meal-prep-sessions
      { session-id: session-id }
      {
        user: caller,
        start-block: stacks-block-height,
        initial-confidence: initial-confidence,
        current-confidence: initial-confidence,
        break-point-block: u0,
        days-survived: u0,
        breaking-day: u0,
        is-broken: false,
        total-doordash-orders: u0,
        meal-prep-type: meal-type
      }
    )
    
    (var-set next-session-id (+ session-id u1))
    (var-set total-sessions (+ (var-get total-sessions) u1))
    
    ;; Update user stats
    (match (map-get? user-statistics { user: caller })
      existing-stats
        (map-set user-statistics
          { user: caller }
          (merge existing-stats {
            total-sessions: (+ (get total-sessions existing-stats) u1)
          })
        )
      (map-set user-statistics
        { user: caller }
        {
          total-sessions: u1,
          successful-weeks: u0,
          failed-sessions: u0,
          wednesday-failure-rate: u0,
          best-streak: u0,
          current-streak: u0,
          total-orders: u0
        }
      )
    )
    
    (ok session-id)
  )
)

(define-public (update-confidence-level 
    (session-id uint)
    (new-confidence uint)
    (notes (string-ascii 150)))
  (let
    (
      (session (unwrap! (map-get? meal-prep-sessions { session-id: session-id }) ERR_SESSION_NOT_FOUND))
      (caller tx-sender)
    )
    (asserts! (is-eq (get user session) caller) ERR_UNAUTHORIZED)
    (asserts! (not (get is-broken session)) ERR_ALREADY_BROKEN)
    (asserts! (is-valid-confidence new-confidence) ERR_INVALID_CONFIDENCE)
    
    (let
      (
        (days-elapsed (calculate-days-elapsed (get start-block session) stacks-block-height))
      )
      (map-set meal-prep-sessions
        { session-id: session-id }
        (merge session {
          current-confidence: new-confidence,
          days-survived: days-elapsed
        })
      )
      
      (ok true)
    )
  )
)

(define-public (record-breaking-point
    (session-id uint)
    (day-of-week uint)
    (order-type (string-ascii 50))
    (guilt-level uint)
    (justification (string-ascii 200)))
  (let
    (
      (session (unwrap! (map-get? meal-prep-sessions { session-id: session-id }) ERR_SESSION_NOT_FOUND))
      (caller tx-sender)
    )
    (asserts! (is-eq (get user session) caller) ERR_UNAUTHORIZED)
    (asserts! (not (get is-broken session)) ERR_ALREADY_BROKEN)
    (asserts! (<= day-of-week u6) ERR_INVALID_ORDER_TYPE)
    (asserts! (<= guilt-level u10) ERR_INVALID_CONFIDENCE)
    
    (let
      (
        (days-survived (calculate-days-elapsed (get start-block session) stacks-block-height))
        (order-id (get total-doordash-orders session))
      )
      ;; Update session
      (map-set meal-prep-sessions
        { session-id: session-id }
        (merge session {
          break-point-block: stacks-block-height,
          days-survived: days-survived,
          breaking-day: day-of-week,
          is-broken: true,
          current-confidence: u0,
          total-doordash-orders: (+ order-id u1)
        })
      )
      
      ;; Record order
      (map-set doordash-orders
        { session-id: session-id, order-id: order-id }
        {
          order-block: stacks-block-height,
          day-of-week: day-of-week,
          order-type: order-type,
          guilt-level: guilt-level,
          justification: justification
        }
      )
      
      ;; Update global stats
      (var-set total-breaks (+ (var-get total-breaks) u1))
      (if (is-wednesday-block day-of-week)
        (var-set wednesday-breaks (+ (var-get wednesday-breaks) u1))
        true
      )
      
      ;; Update user statistics
      (update-user-statistics-on-break caller day-of-week)
      
      (ok true)
    )
  )
)

(define-public (record-additional-order
    (session-id uint)
    (day-of-week uint)
    (order-type (string-ascii 50))
    (guilt-level uint)
    (justification (string-ascii 200)))
  (let
    (
      (session (unwrap! (map-get? meal-prep-sessions { session-id: session-id }) ERR_SESSION_NOT_FOUND))
      (caller tx-sender)
    )
    (asserts! (is-eq (get user session) caller) ERR_UNAUTHORIZED)
    (asserts! (get is-broken session) ERR_SESSION_ACTIVE)
    (asserts! (<= day-of-week u6) ERR_INVALID_ORDER_TYPE)
    
    (let
      (
        (order-id (get total-doordash-orders session))
      )
      (map-set meal-prep-sessions
        { session-id: session-id }
        (merge session {
          total-doordash-orders: (+ order-id u1)
        })
      )
      
      (map-set doordash-orders
        { session-id: session-id, order-id: order-id }
        {
          order-block: stacks-block-height,
          day-of-week: day-of-week,
          order-type: order-type,
          guilt-level: guilt-level,
          justification: justification
        }
      )
      
      (ok true)
    )
  )
)

;; Read-Only Functions

(define-read-only (get-session-info (session-id uint))
  (map-get? meal-prep-sessions { session-id: session-id })
)

(define-read-only (get-user-stats (user principal))
  (map-get? user-statistics { user: user })
)

(define-read-only (get-global-stats)
  (ok {
    total-sessions: (var-get total-sessions),
    total-breaks: (var-get total-breaks),
    wednesday-breaks: (var-get wednesday-breaks),
    average-survival: (var-get average-survival-time)
  })
)

(define-read-only (get-order-details (session-id uint) (order-id uint))
  (map-get? doordash-orders { session-id: session-id, order-id: order-id })
)

(define-read-only (calculate-decay-for-session (session-id uint))
  (match (map-get? meal-prep-sessions { session-id: session-id })
    session
      (ok (calculate-decay-rate 
        (get initial-confidence session)
        (get current-confidence session)
        (get days-survived session)
      ))
    ERR_SESSION_NOT_FOUND
  )
)

(define-read-only (get-wednesday-failure-percentage)
  (let
    (
      (total-breaks-count (var-get total-breaks))
      (wednesday-count (var-get wednesday-breaks))
    )
    (if (is-eq total-breaks-count u0)
      (ok u0)
      (ok (/ (* wednesday-count u100) total-breaks-count))
    )
  )
)

(define-read-only (predict-breaking-day (session-id uint))
  (match (map-get? meal-prep-sessions { session-id: session-id })
    session
      (let
        (
          (initial (get initial-confidence session))
          (current (get current-confidence session))
          (days (get days-survived session))
        )
        (if (get is-broken session)
          (ok (get breaking-day session))
          (if (< current u30)
            (ok DAY_WEDNESDAY)
            (if (< current u50)
              (ok DAY_THURSDAY)
              (ok DAY_FRIDAY)
            )
          )
        )
      )
    ERR_SESSION_NOT_FOUND
  )
)

(define-read-only (get-reality-check (user principal))
  (match (map-get? user-statistics { user: user })
    stats
      (let
        (
          (total (get total-sessions stats))
          (failed (get failed-sessions stats))
        )
        (if (is-eq total u0)
          (ok { success-rate: u0, wednesday-curse: false, reality-score: u50 })
          (let
            (
              (success-rate (- u100 (/ (* failed u100) total)))
              (wednesday-rate (get wednesday-failure-rate stats))
              (is-cursed (>= wednesday-rate (/ failed u2)))
            )
            (ok {
              success-rate: success-rate,
              wednesday-curse: is-cursed,
              reality-score: (/ (+ success-rate (if is-cursed u0 u50)) u2)
            })
          )
        )
      )
    (ok { success-rate: u0, wednesday-curse: false, reality-score: u50 })
  )
)

(define-read-only (is-session-owner (session-id uint) (user principal))
  (match (map-get? meal-prep-sessions { session-id: session-id })
    session
      (ok (is-eq (get user session) user))
    (ok false)
  )
)


