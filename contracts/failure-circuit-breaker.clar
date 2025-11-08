;; Failure Circuit Breaker
;; Stops assigning tasks when burnout risk exceeds threshold

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-circuit-open (err u102))
(define-constant err-invalid-threshold (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-input (err u105))

;; Circuit states
(define-constant circuit-closed u1)
(define-constant circuit-open u2)
(define-constant circuit-half-open u3)

;; Default thresholds
(define-constant default-burnout-threshold u80)
(define-constant default-recovery-threshold u50)
(define-constant default-failure-rate-limit u60)
(define-constant default-task-density-limit u20)

;; Time constants
(define-constant cooldown-period u144)
(define-constant recovery-window u72)

;; Data Variables
(define-data-var global-circuit-state uint circuit-closed)
(define-data-var global-burnout-threshold uint default-burnout-threshold)
(define-data-var global-recovery-threshold uint default-recovery-threshold)
(define-data-var total-circuit-trips uint u0)
(define-data-var last-global-trip-at uint u0)

;; Data Maps
(define-map user-circuits
  { user: principal }
  {
    state: uint,
    burnout-risk: uint,
    active-tasks: uint,
    completed-tasks: uint,
    failed-tasks: uint,
    last-trip-at: uint,
    trip-count: uint,
    recovery-attempts: uint,
    custom-threshold: uint
  }
)

(define-map user-task-history
  { user: principal, window: uint }
  {
    tasks-assigned: uint,
    tasks-completed: uint,
    tasks-failed: uint,
    timestamp: uint
  }
)

(define-map circuit-events
  { event-id: uint }
  {
    user: principal,
    event-type: (string-ascii 20),
    burnout-risk: uint,
    timestamp: uint,
    details: (string-ascii 256)
  }
)

(define-data-var event-counter uint u0)

;; Private Functions

(define-private (calculate-burnout-risk (active uint) (completed uint) (failed uint))
  (let
    (
      (total-attempted (+ completed failed))
      (failure-rate (if (> total-attempted u0) 
        (/ (* failed u100) total-attempted) 
        u0))
      (density-factor (if (> active default-task-density-limit)
        (/ (* (- active default-task-density-limit) u100) default-task-density-limit)
        u0))
      (base-risk (/ (+ failure-rate density-factor) u2))
    )
    (if (> base-risk u100) u100 base-risk)
  )
)

(define-private (should-trip-circuit (risk uint) (threshold uint))
  (>= risk threshold)
)

(define-private (can-attempt-recovery (last-trip uint) (current-time uint))
  (>= (- current-time last-trip) cooldown-period)
)

(define-private (log-circuit-event (user principal) (event-type (string-ascii 20)) (risk uint) (details (string-ascii 256)))
  (let
    (
      (event-id (+ (var-get event-counter) u1))
    )
    (map-set circuit-events
      { event-id: event-id }
      {
        user: user,
        event-type: event-type,
        burnout-risk: risk,
        timestamp: stacks-block-height,
        details: details
      }
    )
    (var-set event-counter event-id)
    true
  )
)

(define-private (get-user-circuit-or-default (user principal))
  (default-to
    {
      state: circuit-closed,
      burnout-risk: u0,
      active-tasks: u0,
      completed-tasks: u0,
      failed-tasks: u0,
      last-trip-at: u0,
      trip-count: u0,
      recovery-attempts: u0,
      custom-threshold: default-burnout-threshold
    }
    (map-get? user-circuits { user: user })
  )
)

;; Public Functions

(define-public (initialize-user-circuit)
  (let
    (
      (existing (map-get? user-circuits { user: tx-sender }))
    )
    (if (is-none existing)
      (begin
        (map-set user-circuits
          { user: tx-sender }
          {
            state: circuit-closed,
            burnout-risk: u0,
            active-tasks: u0,
            completed-tasks: u0,
            failed-tasks: u0,
            last-trip-at: u0,
            trip-count: u0,
            recovery-attempts: u0,
            custom-threshold: default-burnout-threshold
          }
        )
        (ok true)
      )
      (ok false)
    )
  )
)

(define-public (record-task-assignment)
  (let
    (
      (circuit (get-user-circuit-or-default tx-sender))
    )
    (asserts! (is-eq (get state circuit) circuit-closed) err-circuit-open)
    
    (let
      (
        (new-active (+ (get active-tasks circuit) u1))
        (new-risk (calculate-burnout-risk 
          new-active 
          (get completed-tasks circuit) 
          (get failed-tasks circuit)))
        (threshold (get custom-threshold circuit))
      )
      (map-set user-circuits
        { user: tx-sender }
        (merge circuit {
          active-tasks: new-active,
          burnout-risk: new-risk
        })
      )
      
      (if (should-trip-circuit new-risk threshold)
        (begin
          (map-set user-circuits
            { user: tx-sender }
            (merge circuit {
              state: circuit-open,
              active-tasks: new-active,
              burnout-risk: new-risk,
              last-trip-at: stacks-block-height,
              trip-count: (+ (get trip-count circuit) u1)
            })
          )
          (var-set total-circuit-trips (+ (var-get total-circuit-trips) u1))
          (log-circuit-event tx-sender "trip" new-risk "Burnout threshold exceeded")
          (ok false)
        )
        (ok true)
      )
    )
  )
)

(define-public (record-task-completion)
  (let
    (
      (circuit (get-user-circuit-or-default tx-sender))
      (new-active (if (> (get active-tasks circuit) u0) (- (get active-tasks circuit) u1) u0))
      (new-completed (+ (get completed-tasks circuit) u1))
      (new-risk (calculate-burnout-risk new-active new-completed (get failed-tasks circuit)))
    )
    (map-set user-circuits
      { user: tx-sender }
      (merge circuit {
        active-tasks: new-active,
        completed-tasks: new-completed,
        burnout-risk: new-risk
      })
    )
    
    (ok true)
  )
)

(define-public (record-task-failure)
  (let
    (
      (circuit (get-user-circuit-or-default tx-sender))
      (new-active (if (> (get active-tasks circuit) u0) (- (get active-tasks circuit) u1) u0))
      (new-failed (+ (get failed-tasks circuit) u1))
      (new-risk (calculate-burnout-risk new-active (get completed-tasks circuit) new-failed))
      (threshold (get custom-threshold circuit))
    )
    (map-set user-circuits
      { user: tx-sender }
      (merge circuit {
        active-tasks: new-active,
        failed-tasks: new-failed,
        burnout-risk: new-risk
      })
    )
    
    (if (and 
          (is-eq (get state circuit) circuit-closed)
          (should-trip-circuit new-risk threshold))
      (begin
        (map-set user-circuits
          { user: tx-sender }
          (merge circuit {
            state: circuit-open,
            active-tasks: new-active,
            failed-tasks: new-failed,
            burnout-risk: new-risk,
            last-trip-at: stacks-block-height,
            trip-count: (+ (get trip-count circuit) u1)
          })
        )
        (var-set total-circuit-trips (+ (var-get total-circuit-trips) u1))
        (log-circuit-event tx-sender "trip" new-risk "High failure rate detected")
        (ok false)
      )
      (ok true)
    )
  )
)

(define-public (attempt-circuit-recovery)
  (let
    (
      (circuit (get-user-circuit-or-default tx-sender))
    )
    (asserts! (is-eq (get state circuit) circuit-open) err-invalid-input)
    (asserts! (can-attempt-recovery (get last-trip-at circuit) stacks-block-height) err-invalid-input)
    
    (let
      (
        (current-risk (get burnout-risk circuit))
        (recovery-threshold (var-get global-recovery-threshold))
      )
      (if (<= current-risk recovery-threshold)
        (begin
          (map-set user-circuits
            { user: tx-sender }
            (merge circuit {
              state: circuit-half-open,
              recovery-attempts: (+ (get recovery-attempts circuit) u1)
            })
          )
          (log-circuit-event tx-sender "recovery-attempt" current-risk "Attempting recovery")
          (ok true)
        )
        err-circuit-open
      )
    )
  )
)

(define-public (close-circuit)
  (let
    (
      (circuit (get-user-circuit-or-default tx-sender))
    )
    (asserts! (is-eq (get state circuit) circuit-half-open) err-invalid-input)
    
    (map-set user-circuits
      { user: tx-sender }
      (merge circuit { state: circuit-closed })
    )
    
    (log-circuit-event tx-sender "close" (get burnout-risk circuit) "Circuit restored to normal")
    (ok true)
  )
)

(define-public (set-custom-threshold (threshold uint))
  (let
    (
      (circuit (get-user-circuit-or-default tx-sender))
    )
    (asserts! (and (> threshold u0) (<= threshold u100)) err-invalid-threshold)
    
    (map-set user-circuits
      { user: tx-sender }
      (merge circuit { custom-threshold: threshold })
    )
    
    (ok true)
  )
)

(define-public (reset-user-circuit)
  (let
    (
      (circuit (get-user-circuit-or-default tx-sender))
    )
    (map-set user-circuits
      { user: tx-sender }
      (merge circuit {
        active-tasks: u0,
        burnout-risk: u0,
        state: circuit-closed
      })
    )
    
    (log-circuit-event tx-sender "reset" u0 "Manual circuit reset")
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-user-circuit-status (user principal))
  (ok (map-get? user-circuits { user: user }))
)

(define-read-only (get-circuit-state (user principal))
  (let
    (
      (circuit (get-user-circuit-or-default user))
    )
    (ok (get state circuit))
  )
)

(define-read-only (get-burnout-risk (user principal))
  (let
    (
      (circuit (get-user-circuit-or-default user))
    )
    (ok (get burnout-risk circuit))
  )
)

(define-read-only (can-assign-task (user principal))
  (let
    (
      (circuit (get-user-circuit-or-default user))
    )
    (ok (is-eq (get state circuit) circuit-closed))
  )
)

(define-read-only (get-global-circuit-stats)
  (ok {
    total-trips: (var-get total-circuit-trips),
    global-threshold: (var-get global-burnout-threshold),
    recovery-threshold: (var-get global-recovery-threshold)
  })
)

(define-read-only (get-circuit-event (event-id uint))
  (ok (map-get? circuit-events { event-id: event-id }))
)

(define-read-only (get-total-events)
  (ok (var-get event-counter))
)
