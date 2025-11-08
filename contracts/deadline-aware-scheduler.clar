;; Deadline-Aware Scheduler
;; Prioritizes tasks as deadlines approach using exponential backoff

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-deadline (err u102))
(define-constant err-invalid-priority (err u103))
(define-constant err-task-already-exists (err u104))
(define-constant err-unauthorized (err u105))

;; Task status constants
(define-constant status-pending u1)
(define-constant status-in-progress u2)
(define-constant status-completed u3)
(define-constant status-failed u4)

;; Priority multipliers for exponential backoff
(define-constant base-priority u100)
(define-constant urgency-multiplier u2)
(define-constant retry-penalty u150)

;; Data Variables
(define-data-var task-counter uint u0)
(define-data-var total-tasks-scheduled uint u0)
(define-data-var total-tasks-completed uint u0)
(define-data-var total-tasks-failed uint u0)

;; Data Maps
(define-map tasks
  { task-id: uint }
  {
    owner: principal,
    description: (string-ascii 256),
    deadline: uint,
    created-at: uint,
    priority: uint,
    status: uint,
    retry-count: uint,
    effort-estimate: uint,
    last-retry-at: uint
  }
)

(define-map user-task-list
  { user: principal, task-id: uint }
  { active: bool }
)

(define-map user-stats
  { user: principal }
  {
    total-tasks: uint,
    completed-tasks: uint,
    failed-tasks: uint,
    current-active: uint
  }
)

;; Private Functions

(define-private (calculate-priority (deadline uint) (current-time uint) (retry-count uint))
  (let
    (
      (time-remaining (if (> deadline current-time) (- deadline current-time) u0))
      (urgency-factor (if (<= time-remaining u1000) (* base-priority urgency-multiplier) base-priority))
      (retry-factor (* retry-count retry-penalty))
    )
    (+ urgency-factor retry-factor)
  )
)

(define-private (update-user-stats (user principal) (stat-type (string-ascii 20)))
  (let
    (
      (current-stats (default-to 
        { total-tasks: u0, completed-tasks: u0, failed-tasks: u0, current-active: u0 }
        (map-get? user-stats { user: user })
      ))
    )
    (if (is-eq stat-type "create")
      (map-set user-stats { user: user }
        (merge current-stats { 
          total-tasks: (+ (get total-tasks current-stats) u1),
          current-active: (+ (get current-active current-stats) u1)
        })
      )
      (if (is-eq stat-type "complete")
        (map-set user-stats { user: user }
          (merge current-stats { 
            completed-tasks: (+ (get completed-tasks current-stats) u1),
            current-active: (- (get current-active current-stats) u1)
          })
        )
        (if (is-eq stat-type "fail")
          (map-set user-stats { user: user }
            (merge current-stats { 
              failed-tasks: (+ (get failed-tasks current-stats) u1),
              current-active: (- (get current-active current-stats) u1)
            })
          )
          false
        )
      )
    )
    true
  )
)

;; Public Functions

(define-public (create-task (description (string-ascii 256)) (deadline uint) (effort-estimate uint))
  (let
    (
      (task-id (+ (var-get task-counter) u1))
      (current-time stacks-block-height)
      (priority (calculate-priority deadline current-time u0))
    )
    (asserts! (> deadline current-time) err-invalid-deadline)
    (asserts! (> effort-estimate u0) err-invalid-priority)
    
    (map-set tasks
      { task-id: task-id }
      {
        owner: tx-sender,
        description: description,
        deadline: deadline,
        created-at: current-time,
        priority: priority,
        status: status-pending,
        retry-count: u0,
        effort-estimate: effort-estimate,
        last-retry-at: u0
      }
    )
    
    (map-set user-task-list
      { user: tx-sender, task-id: task-id }
      { active: true }
    )
    
    (var-set task-counter task-id)
    (var-set total-tasks-scheduled (+ (var-get total-tasks-scheduled) u1))
    (update-user-stats tx-sender "create")
    
    (ok task-id)
  )
)

(define-public (start-task (task-id uint))
  (let
    (
      (task (unwrap! (map-get? tasks { task-id: task-id }) err-not-found))
    )
    (asserts! (is-eq (get owner task) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status task) status-pending) err-invalid-priority)
    
    (map-set tasks
      { task-id: task-id }
      (merge task { status: status-in-progress })
    )
    
    (ok true)
  )
)

(define-public (complete-task (task-id uint))
  (let
    (
      (task (unwrap! (map-get? tasks { task-id: task-id }) err-not-found))
    )
    (asserts! (is-eq (get owner task) tx-sender) err-unauthorized)
    (asserts! (or (is-eq (get status task) status-in-progress) (is-eq (get status task) status-pending)) err-invalid-priority)
    
    (map-set tasks
      { task-id: task-id }
      (merge task { status: status-completed })
    )
    
    (map-set user-task-list
      { user: tx-sender, task-id: task-id }
      { active: false }
    )
    
    (var-set total-tasks-completed (+ (var-get total-tasks-completed) u1))
    (update-user-stats tx-sender "complete")
    
    (ok true)
  )
)

(define-public (fail-task (task-id uint))
  (let
    (
      (task (unwrap! (map-get? tasks { task-id: task-id }) err-not-found))
      (new-retry-count (+ (get retry-count task) u1))
      (current-time stacks-block-height)
      (new-priority (calculate-priority (get deadline task) current-time new-retry-count))
    )
    (asserts! (is-eq (get owner task) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status task) status-in-progress) err-invalid-priority)
    
    (map-set tasks
      { task-id: task-id }
      (merge task { 
        status: status-pending,
        retry-count: new-retry-count,
        priority: new-priority,
        last-retry-at: current-time
      })
    )
    
    (var-set total-tasks-failed (+ (var-get total-tasks-failed) u1))
    
    (ok true)
  )
)

(define-public (reschedule-task (task-id uint) (new-deadline uint))
  (let
    (
      (task (unwrap! (map-get? tasks { task-id: task-id }) err-not-found))
      (current-time stacks-block-height)
      (new-priority (calculate-priority new-deadline current-time (get retry-count task)))
    )
    (asserts! (is-eq (get owner task) tx-sender) err-unauthorized)
    (asserts! (> new-deadline current-time) err-invalid-deadline)
    (asserts! (is-eq (get status task) status-pending) err-invalid-priority)
    
    (map-set tasks
      { task-id: task-id }
      (merge task { 
        deadline: new-deadline,
        priority: new-priority
      })
    )
    
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-task (task-id uint))
  (ok (map-get? tasks { task-id: task-id }))
)

(define-read-only (get-task-priority (task-id uint))
  (match (map-get? tasks { task-id: task-id })
    task (ok (get priority task))
    err-not-found
  )
)

(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-stats { user: user }))
)

(define-read-only (get-global-stats)
  (ok {
    total-scheduled: (var-get total-tasks-scheduled),
    total-completed: (var-get total-tasks-completed),
    total-failed: (var-get total-tasks-failed),
    total-active: (- (var-get total-tasks-scheduled) (+ (var-get total-tasks-completed) (var-get total-tasks-failed)))
  })
)

(define-read-only (is-task-urgent (task-id uint))
  (match (map-get? tasks { task-id: task-id })
    task 
      (let
        (
          (time-remaining (if (> (get deadline task) stacks-block-height) (- (get deadline task) stacks-block-height) u0))
        )
        (ok (<= time-remaining u1000))
      )
    err-not-found
  )
)

(define-read-only (get-total-tasks)
  (ok (var-get task-counter))
)
