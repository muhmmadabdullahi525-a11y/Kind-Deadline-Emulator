;; nudge-timing-model.clar
;; Predicts motivation dips and schedules soft pings
;; Creates gentle urgency without stress, like a friendly pomodoro boss

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-USER-NOT-FOUND (err u101))
(define-constant ERR-INVALID-PARAMETERS (err u102))
(define-constant ERR-TASK-NOT-FOUND (err u103))
(define-constant ERR-ALREADY-REGISTERED (err u104))
(define-constant ERR-NUDGE-NOT-FOUND (err u105))

;; Maximum values for validation
(define-constant MAX-HOURS u24)
(define-constant MAX-MOTIVATION-SCORE u100)
(define-constant MIN-HOURS-BETWEEN-NUDGES u1)

;; Data Variables
(define-data-var total-users uint u0)
(define-data-var total-tasks uint u0)
(define-data-var total-nudges-sent uint u0)

;; User motivation profile structure
(define-map user-profiles
  principal
  {
    registered-at: uint,
    peak-hours-start: uint,
    peak-hours-end: uint,
    avg-motivation-score: uint,
    total-tasks-completed: uint,
    total-tasks-created: uint,
    last-active: uint,
    nudge-frequency: uint  ;; hours between nudges
  }
)

;; Task tracking
(define-map tasks
  uint
  {
    owner: principal,
    created-at: uint,
    deadline: uint,
    completed: bool,
    completed-at: (optional uint),
    estimated-hours: uint,
    motivation-level-at-creation: uint
  }
)

;; Nudge scheduling
(define-map scheduled-nudges
  uint
  {
    user: principal,
    task-id: uint,
    scheduled-time: uint,
    sent: bool,
    motivation-predicted: uint
  }
)

;; Motivation history for pattern analysis
(define-map motivation-history
  { user: principal, timestamp: uint }
  {
    motivation-score: uint,
    hour-of-day: uint,
    tasks-completed-today: uint
  }
)

;; Read-only functions

(define-read-only (get-user-profile (user principal))
  (ok (map-get? user-profiles user))
)

(define-read-only (get-task (task-id uint))
  (ok (map-get? tasks task-id))
)

(define-read-only (get-scheduled-nudge (nudge-id uint))
  (ok (map-get? scheduled-nudges nudge-id))
)

(define-read-only (get-total-users)
  (ok (var-get total-users))
)

(define-read-only (get-total-tasks)
  (ok (var-get total-tasks))
)

(define-read-only (get-total-nudges-sent)
  (ok (var-get total-nudges-sent))
)

(define-read-only (calculate-completion-rate (user principal))
  (let
    (
      (profile (unwrap! (map-get? user-profiles user) ERR-USER-NOT-FOUND))
      (completed (get total-tasks-completed profile))
      (created (get total-tasks-created profile))
    )
    (if (is-eq created u0)
      (ok u0)
      (ok (/ (* completed u100) created))
    )
  )
)

(define-read-only (is-peak-hours (user principal) (hour uint))
  (let
    (
      (profile (unwrap! (map-get? user-profiles user) ERR-USER-NOT-FOUND))
      (start (get peak-hours-start profile))
      (end (get peak-hours-end profile))
    )
    (ok (and (>= hour start) (<= hour end)))
  )
)

;; Public functions

(define-public (register-user (peak-start uint) (peak-end uint))
  (let
    (
      (sender tx-sender)
    )
    ;; Validate parameters
    (asserts! (< peak-start MAX-HOURS) ERR-INVALID-PARAMETERS)
    (asserts! (< peak-end MAX-HOURS) ERR-INVALID-PARAMETERS)
    (asserts! (< peak-start peak-end) ERR-INVALID-PARAMETERS)
    (asserts! (is-none (map-get? user-profiles sender)) ERR-ALREADY-REGISTERED)
    
    ;; Create user profile
    (map-set user-profiles sender
      {
        registered-at: stacks-block-height,
        peak-hours-start: peak-start,
        peak-hours-end: peak-end,
        avg-motivation-score: u50,
        total-tasks-completed: u0,
        total-tasks-created: u0,
        last-active: stacks-block-height,
        nudge-frequency: u4
      }
    )
    
    ;; Increment total users
    (var-set total-users (+ (var-get total-users) u1))
    (ok true)
  )
)

(define-public (create-task (deadline uint) (estimated-hours uint) (motivation-level uint))
  (let
    (
      (sender tx-sender)
      (task-id (var-get total-tasks))
      (profile (unwrap! (map-get? user-profiles sender) ERR-USER-NOT-FOUND))
    )
    ;; Validate parameters
    (asserts! (> deadline stacks-block-height) ERR-INVALID-PARAMETERS)
    (asserts! (> estimated-hours u0) ERR-INVALID-PARAMETERS)
    (asserts! (<= motivation-level MAX-MOTIVATION-SCORE) ERR-INVALID-PARAMETERS)
    
    ;; Create task
    (map-set tasks task-id
      {
        owner: sender,
        created-at: stacks-block-height,
        deadline: deadline,
        completed: false,
        completed-at: none,
        estimated-hours: estimated-hours,
        motivation-level-at-creation: motivation-level
      }
    )
    
    ;; Update user profile
    (map-set user-profiles sender
      (merge profile { 
        total-tasks-created: (+ (get total-tasks-created profile) u1),
        last-active: stacks-block-height
      })
    )
    
    ;; Increment total tasks
    (var-set total-tasks (+ task-id u1))
    (ok task-id)
  )
)

(define-public (complete-task (task-id uint))
  (let
    (
      (sender tx-sender)
      (task (unwrap! (map-get? tasks task-id) ERR-TASK-NOT-FOUND))
      (profile (unwrap! (map-get? user-profiles sender) ERR-USER-NOT-FOUND))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner task) sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get completed task)) ERR-INVALID-PARAMETERS)
    
    ;; Mark task as completed
    (map-set tasks task-id
      (merge task {
        completed: true,
        completed-at: (some stacks-block-height)
      })
    )
    
    ;; Update user profile
    (map-set user-profiles sender
      (merge profile {
        total-tasks-completed: (+ (get total-tasks-completed profile) u1),
        last-active: stacks-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (schedule-nudge (task-id uint) (scheduled-time uint) (predicted-motivation uint))
  (let
    (
      (sender tx-sender)
      (task (unwrap! (map-get? tasks task-id) ERR-TASK-NOT-FOUND))
      (nudge-id (var-get total-nudges-sent))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner task) sender) ERR-NOT-AUTHORIZED)
    (asserts! (> scheduled-time stacks-block-height) ERR-INVALID-PARAMETERS)
    (asserts! (<= predicted-motivation MAX-MOTIVATION-SCORE) ERR-INVALID-PARAMETERS)
    
    ;; Create nudge schedule
    (map-set scheduled-nudges nudge-id
      {
        user: sender,
        task-id: task-id,
        scheduled-time: scheduled-time,
        sent: false,
        motivation-predicted: predicted-motivation
      }
    )
    
    (ok nudge-id)
  )
)

(define-public (mark-nudge-sent (nudge-id uint))
  (let
    (
      (sender tx-sender)
      (nudge (unwrap! (map-get? scheduled-nudges nudge-id) ERR-NUDGE-NOT-FOUND))
    )
    ;; Verify ownership
    (asserts! (is-eq (get user nudge) sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get sent nudge)) ERR-INVALID-PARAMETERS)
    
    ;; Mark as sent
    (map-set scheduled-nudges nudge-id
      (merge nudge { sent: true })
    )
    
    ;; Increment counter
    (var-set total-nudges-sent (+ (var-get total-nudges-sent) u1))
    (ok true)
  )
)

(define-public (update-motivation-score (hour uint) (score uint) (tasks-today uint))
  (let
    (
      (sender tx-sender)
      (profile (unwrap! (map-get? user-profiles sender) ERR-USER-NOT-FOUND))
    )
    ;; Validate parameters
    (asserts! (< hour MAX-HOURS) ERR-INVALID-PARAMETERS)
    (asserts! (<= score MAX-MOTIVATION-SCORE) ERR-INVALID-PARAMETERS)
    
    ;; Record motivation history
    (map-set motivation-history
      { user: sender, timestamp: stacks-block-height }
      {
        motivation-score: score,
        hour-of-day: hour,
        tasks-completed-today: tasks-today
      }
    )
    
    ;; Update average motivation score
    (let
      (
        (current-avg (get avg-motivation-score profile))
        (new-avg (/ (+ current-avg score) u2))
      )
      (map-set user-profiles sender
        (merge profile {
          avg-motivation-score: new-avg,
          last-active: stacks-block-height
        })
      )
    )
    
    (ok true)
  )
)

(define-public (update-nudge-frequency (new-frequency uint))
  (let
    (
      (sender tx-sender)
      (profile (unwrap! (map-get? user-profiles sender) ERR-USER-NOT-FOUND))
    )
    ;; Validate frequency
    (asserts! (>= new-frequency MIN-HOURS-BETWEEN-NUDGES) ERR-INVALID-PARAMETERS)
    (asserts! (<= new-frequency MAX-HOURS) ERR-INVALID-PARAMETERS)
    
    ;; Update profile
    (map-set user-profiles sender
      (merge profile { nudge-frequency: new-frequency })
    )
    
    (ok true)
  )
)

;; title: nudge-timing-model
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

