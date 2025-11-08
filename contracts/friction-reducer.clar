;; Friction Reducer
;; Auto-splits scary tasks into tiny, 5-minute subtasks

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-input (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-already-completed (err u104))
(define-constant err-invalid-status (err u105))

;; Task status constants
(define-constant status-pending u1)
(define-constant status-in-progress u2)
(define-constant status-completed u3)

;; Configuration constants
(define-constant subtask-duration u5) ;; 5 minutes per subtask
(define-constant max-subtasks-per-task u20)
(define-constant min-task-duration u10) ;; Minimum duration to split

;; Data Variables
(define-data-var parent-task-counter uint u0)
(define-data-var subtask-counter uint u0)
(define-data-var total-tasks-created uint u0)
(define-data-var total-subtasks-created uint u0)
(define-data-var total-completed uint u0)

;; Data Maps
(define-map parent-tasks
  { parent-id: uint }
  {
    owner: principal,
    title: (string-ascii 256),
    description: (string-ascii 512),
    total-duration: uint,
    subtask-count: uint,
    completed-subtasks: uint,
    status: uint,
    created-at: uint,
    completed-at: uint
  }
)

(define-map subtasks
  { subtask-id: uint }
  {
    parent-id: uint,
    owner: principal,
    description: (string-ascii 256),
    duration: uint,
    sequence-number: uint,
    status: uint,
    created-at: uint,
    started-at: uint,
    completed-at: uint
  }
)

(define-map user-parent-tasks
  { user: principal, parent-id: uint }
  { exists: bool }
)

(define-map user-subtasks
  { user: principal, subtask-id: uint }
  { exists: bool }
)

(define-map user-progress
  { user: principal }
  {
    total-parents: uint,
    total-subtasks: uint,
    completed-parents: uint,
    completed-subtasks: uint,
    active-tasks: uint
  }
)

;; Private Functions

(define-private (calculate-subtask-count (duration uint))
  (let
    (
      (calculated (/ duration subtask-duration))
    )
    (if (> calculated max-subtasks-per-task)
      max-subtasks-per-task
      (if (< calculated u1) u1 calculated)
    )
  )
)

(define-private (update-user-progress (user principal) (action (string-ascii 20)))
  (let
    (
      (current-progress (default-to
        { total-parents: u0, total-subtasks: u0, completed-parents: u0, completed-subtasks: u0, active-tasks: u0 }
        (map-get? user-progress { user: user })
      ))
    )
    (if (is-eq action "create-parent")
      (map-set user-progress { user: user }
        (merge current-progress {
          total-parents: (+ (get total-parents current-progress) u1),
          active-tasks: (+ (get active-tasks current-progress) u1)
        })
      )
      (if (is-eq action "create-subtask")
        (map-set user-progress { user: user }
          (merge current-progress {
            total-subtasks: (+ (get total-subtasks current-progress) u1)
          })
        )
        (if (is-eq action "complete-subtask")
          (map-set user-progress { user: user }
            (merge current-progress {
              completed-subtasks: (+ (get completed-subtasks current-progress) u1)
            })
          )
          (if (is-eq action "complete-parent")
            (map-set user-progress { user: user }
              (merge current-progress {
                completed-parents: (+ (get completed-parents current-progress) u1),
                active-tasks: (- (get active-tasks current-progress) u1)
              })
            )
            false
          )
        )
      )
    )
    true
  )
)

(define-private (check-and-complete-parent (parent-id uint))
  (let
    (
      (parent (unwrap! (map-get? parent-tasks { parent-id: parent-id }) false))
      (completed (get completed-subtasks parent))
      (total (get subtask-count parent))
    )
    (if (is-eq completed total)
      (begin
        (map-set parent-tasks
          { parent-id: parent-id }
          (merge parent {
            status: status-completed,
            completed-at: stacks-block-height
          })
        )
        (var-set total-completed (+ (var-get total-completed) u1))
        (update-user-progress (get owner parent) "complete-parent")
        true
      )
      false
    )
  )
)

;; Public Functions

(define-public (create-parent-task (title (string-ascii 256)) (description (string-ascii 512)) (total-duration uint))
  (let
    (
      (parent-id (+ (var-get parent-task-counter) u1))
      (subtask-count (calculate-subtask-count total-duration))
    )
    (asserts! (>= total-duration min-task-duration) err-invalid-input)
    
    (map-set parent-tasks
      { parent-id: parent-id }
      {
        owner: tx-sender,
        title: title,
        description: description,
        total-duration: total-duration,
        subtask-count: subtask-count,
        completed-subtasks: u0,
        status: status-pending,
        created-at: stacks-block-height,
        completed-at: u0
      }
    )
    
    (map-set user-parent-tasks
      { user: tx-sender, parent-id: parent-id }
      { exists: true }
    )
    
    (var-set parent-task-counter parent-id)
    (var-set total-tasks-created (+ (var-get total-tasks-created) u1))
    (update-user-progress tx-sender "create-parent")
    
    (ok { parent-id: parent-id, subtask-count: subtask-count })
  )
)

(define-public (create-subtask (parent-id uint) (description (string-ascii 256)) (sequence-number uint))
  (let
    (
      (parent (unwrap! (map-get? parent-tasks { parent-id: parent-id }) err-not-found))
      (subtask-id (+ (var-get subtask-counter) u1))
    )
    (asserts! (is-eq (get owner parent) tx-sender) err-unauthorized)
    (asserts! (<= sequence-number (get subtask-count parent)) err-invalid-input)
    
    (map-set subtasks
      { subtask-id: subtask-id }
      {
        parent-id: parent-id,
        owner: tx-sender,
        description: description,
        duration: subtask-duration,
        sequence-number: sequence-number,
        status: status-pending,
        created-at: stacks-block-height,
        started-at: u0,
        completed-at: u0
      }
    )
    
    (map-set user-subtasks
      { user: tx-sender, subtask-id: subtask-id }
      { exists: true }
    )
    
    (var-set subtask-counter subtask-id)
    (var-set total-subtasks-created (+ (var-get total-subtasks-created) u1))
    (update-user-progress tx-sender "create-subtask")
    
    (ok subtask-id)
  )
)

(define-public (start-subtask (subtask-id uint))
  (let
    (
      (subtask (unwrap! (map-get? subtasks { subtask-id: subtask-id }) err-not-found))
    )
    (asserts! (is-eq (get owner subtask) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status subtask) status-pending) err-invalid-status)
    
    (map-set subtasks
      { subtask-id: subtask-id }
      (merge subtask {
        status: status-in-progress,
        started-at: stacks-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (complete-subtask (subtask-id uint))
  (let
    (
      (subtask (unwrap! (map-get? subtasks { subtask-id: subtask-id }) err-not-found))
      (parent (unwrap! (map-get? parent-tasks { parent-id: (get parent-id subtask) }) err-not-found))
    )
    (asserts! (is-eq (get owner subtask) tx-sender) err-unauthorized)
    (asserts! (or (is-eq (get status subtask) status-in-progress) (is-eq (get status subtask) status-pending)) err-invalid-status)
    
    (map-set subtasks
      { subtask-id: subtask-id }
      (merge subtask {
        status: status-completed,
        completed-at: stacks-block-height
      })
    )
    
    (map-set parent-tasks
      { parent-id: (get parent-id subtask) }
      (merge parent {
        completed-subtasks: (+ (get completed-subtasks parent) u1)
      })
    )
    
    (update-user-progress tx-sender "complete-subtask")
    (check-and-complete-parent (get parent-id subtask))
    
    (ok true)
  )
)

(define-public (start-parent-task (parent-id uint))
  (let
    (
      (parent (unwrap! (map-get? parent-tasks { parent-id: parent-id }) err-not-found))
    )
    (asserts! (is-eq (get owner parent) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status parent) status-pending) err-invalid-status)
    
    (map-set parent-tasks
      { parent-id: parent-id }
      (merge parent { status: status-in-progress })
    )
    
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-parent-task (parent-id uint))
  (ok (map-get? parent-tasks { parent-id: parent-id }))
)

(define-read-only (get-subtask (subtask-id uint))
  (ok (map-get? subtasks { subtask-id: subtask-id }))
)

(define-read-only (get-user-progress (user principal))
  (ok (map-get? user-progress { user: user }))
)

(define-read-only (get-parent-completion-percentage (parent-id uint))
  (match (map-get? parent-tasks { parent-id: parent-id })
    parent
      (let
        (
          (completed (get completed-subtasks parent))
          (total (get subtask-count parent))
          (percentage (if (> total u0) (/ (* completed u100) total) u0))
        )
        (ok percentage)
      )
    err-not-found
  )
)

(define-read-only (get-global-stats)
  (ok {
    total-parents: (var-get total-tasks-created),
    total-subtasks: (var-get total-subtasks-created),
    total-completed: (var-get total-completed)
  })
)

(define-read-only (calculate-subtasks-needed (duration uint))
  (ok (calculate-subtask-count duration))
)

(define-read-only (get-total-parent-tasks)
  (ok (var-get parent-task-counter))
)

(define-read-only (get-total-subtasks)
  (ok (var-get subtask-counter))
)
