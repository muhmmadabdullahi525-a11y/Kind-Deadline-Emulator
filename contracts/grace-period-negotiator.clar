;; grace-period-negotiator.clar
;; Bargains extra time with future-you's calendar
;; Enables compassionate deadline extensions with accountability

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-DEADLINE-NOT-FOUND (err u201))
(define-constant ERR-INVALID-PARAMETERS (err u202))
(define-constant ERR-EXTENSION-DENIED (err u203))
(define-constant ERR-ALREADY-APPROVED (err u204))
(define-constant ERR-CALENDAR-CONFLICT (err u205))
(define-constant ERR-USER-NOT-FOUND (err u206))
(define-constant ERR-INSUFFICIENT-CREDITS (err u207))

;; Maximum values for validation
(define-constant MAX-EXTENSION-HOURS u72)  ;; Max 3 days extension
(define-constant MAX-GRACE-CREDITS u10)
(define-constant INITIAL-GRACE-CREDITS u5)
(define-constant MIN-HOURS-BETWEEN-DEADLINES u4)

;; Data Variables
(define-data-var total-deadlines uint u0)
(define-data-var total-extensions-requested uint u0)
(define-data-var total-extensions-approved uint u0)
(define-data-var total-extensions-denied uint u0)

;; User grace credit tracking
(define-map user-accounts
  principal
  {
    grace-credits: uint,
    total-extensions-used: uint,
    total-commitments-kept: uint,
    total-commitments-broken: uint,
    accountability-score: uint,  ;; 0-100
    registered-at: uint
  }
)

;; Deadline tracking
(define-map deadlines
  uint
  {
    owner: principal,
    original-deadline: uint,
    current-deadline: uint,
    description: (string-ascii 256),
    completed: bool,
    extensions-count: uint,
    created-at: uint
  }
)

;; Extension requests
(define-map extension-requests
  uint
  {
    deadline-id: uint,
    requester: principal,
    requested-hours: uint,
    requested-at: uint,
    status: (string-ascii 20),  ;; "pending", "approved", "denied"
    reason: (string-ascii 256),
    future-commitment: (optional uint)  ;; block height of commitment
  }
)

;; Calendar availability tracking
(define-map calendar-slots
  { user: principal, time-slot: uint }
  {
    available: bool,
    committed-to-deadline: (optional uint),
    priority: uint  ;; 1-5, higher is more important
  }
)

;; Commitment tracking for accountability
(define-map commitments
  uint
  {
    user: principal,
    deadline-id: uint,
    committed-time: uint,
    completion-deadline: uint,
    fulfilled: bool,
    created-at: uint
  }
)

;; Read-only functions

(define-read-only (get-user-account (user principal))
  (ok (map-get? user-accounts user))
)

(define-read-only (get-deadline (deadline-id uint))
  (ok (map-get? deadlines deadline-id))
)

(define-read-only (get-extension-request (request-id uint))
  (ok (map-get? extension-requests request-id))
)

(define-read-only (get-calendar-slot (user principal) (time-slot uint))
  (ok (map-get? calendar-slots { user: user, time-slot: time-slot }))
)

(define-read-only (get-total-deadlines)
  (ok (var-get total-deadlines))
)

(define-read-only (get-total-extensions-approved)
  (ok (var-get total-extensions-approved))
)

(define-read-only (calculate-accountability-score (user principal))
  (let
    (
      (account (unwrap! (map-get? user-accounts user) ERR-USER-NOT-FOUND))
      (kept (get total-commitments-kept account))
      (broken (get total-commitments-broken account))
      (total (+ kept broken))
    )
    (if (is-eq total u0)
      (ok u100)
      (ok (/ (* kept u100) total))
    )
  )
)

(define-read-only (check-calendar-availability (user principal) (start-time uint) (end-time uint))
  (let
    (
      (start-slot (map-get? calendar-slots { user: user, time-slot: start-time }))
      (end-slot (map-get? calendar-slots { user: user, time-slot: end-time }))
    )
    (ok (and 
      (get available (default-to { available: true, committed-to-deadline: none, priority: u1 } start-slot))
      (get available (default-to { available: true, committed-to-deadline: none, priority: u1 } end-slot))
    ))
  )
)

;; Public functions

(define-public (register-user)
  (let
    (
      (sender tx-sender)
    )
    ;; Check if user already registered
    (asserts! (is-none (map-get? user-accounts sender)) ERR-INVALID-PARAMETERS)
    
    ;; Create user account
    (map-set user-accounts sender
      {
        grace-credits: INITIAL-GRACE-CREDITS,
        total-extensions-used: u0,
        total-commitments-kept: u0,
        total-commitments-broken: u0,
        accountability-score: u100,
        registered-at: stacks-block-height
      }
    )
    
    (ok true)
  )
)

(define-public (create-deadline (deadline uint) (description (string-ascii 256)))
  (let
    (
      (sender tx-sender)
      (deadline-id (var-get total-deadlines))
    )
    ;; Validate parameters
    (asserts! (> deadline stacks-block-height) ERR-INVALID-PARAMETERS)
    
    ;; Ensure user is registered
    (asserts! (is-some (map-get? user-accounts sender)) ERR-USER-NOT-FOUND)
    
    ;; Create deadline
    (map-set deadlines deadline-id
      {
        owner: sender,
        original-deadline: deadline,
        current-deadline: deadline,
        description: description,
        completed: false,
        extensions-count: u0,
        created-at: stacks-block-height
      }
    )
    
    ;; Increment total deadlines
    (var-set total-deadlines (+ deadline-id u1))
    (ok deadline-id)
  )
)

(define-public (request-extension (deadline-id uint) (hours uint) (reason (string-ascii 256)))
  (let
    (
      (sender tx-sender)
      (deadline (unwrap! (map-get? deadlines deadline-id) ERR-DEADLINE-NOT-FOUND))
      (account (unwrap! (map-get? user-accounts sender) ERR-USER-NOT-FOUND))
      (request-id (var-get total-extensions-requested))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner deadline) sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get completed deadline)) ERR-INVALID-PARAMETERS)
    
    ;; Validate extension hours
    (asserts! (> hours u0) ERR-INVALID-PARAMETERS)
    (asserts! (<= hours MAX-EXTENSION-HOURS) ERR-INVALID-PARAMETERS)
    
    ;; Check grace credits
    (asserts! (> (get grace-credits account) u0) ERR-INSUFFICIENT-CREDITS)
    
    ;; Create extension request
    (map-set extension-requests request-id
      {
        deadline-id: deadline-id,
        requester: sender,
        requested-hours: hours,
        requested-at: stacks-block-height,
        status: "pending",
        reason: reason,
        future-commitment: none
      }
    )
    
    ;; Increment counter
    (var-set total-extensions-requested (+ request-id u1))
    (ok request-id)
  )
)

(define-public (approve-extension (request-id uint) (commitment-deadline uint))
  (let
    (
      (sender tx-sender)
      (request (unwrap! (map-get? extension-requests request-id) ERR-DEADLINE-NOT-FOUND))
      (deadline-id (get deadline-id request))
      (deadline (unwrap! (map-get? deadlines deadline-id) ERR-DEADLINE-NOT-FOUND))
      (account (unwrap! (map-get? user-accounts sender) ERR-USER-NOT-FOUND))
    )
    ;; Verify ownership
    (asserts! (is-eq (get requester request) sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status request) "pending") ERR-ALREADY-APPROVED)
    
    ;; Validate commitment deadline
    (asserts! (> commitment-deadline stacks-block-height) ERR-INVALID-PARAMETERS)
    
    ;; Calculate new deadline
    (let
      (
        (new-deadline (+ (get current-deadline deadline) (get requested-hours request)))
      )
      ;; Update deadline
      (map-set deadlines deadline-id
        (merge deadline {
          current-deadline: new-deadline,
          extensions-count: (+ (get extensions-count deadline) u1)
        })
      )
      
      ;; Update request status
      (map-set extension-requests request-id
        (merge request {
          status: "approved",
          future-commitment: (some commitment-deadline)
        })
      )
      
      ;; Deduct grace credit
      (map-set user-accounts sender
        (merge account {
          grace-credits: (- (get grace-credits account) u1),
          total-extensions-used: (+ (get total-extensions-used account) u1)
        })
      )
      
      ;; Increment approved counter
      (var-set total-extensions-approved (+ (var-get total-extensions-approved) u1))
      (ok new-deadline)
    )
  )
)

(define-public (deny-extension (request-id uint))
  (let
    (
      (sender tx-sender)
      (request (unwrap! (map-get? extension-requests request-id) ERR-DEADLINE-NOT-FOUND))
    )
    ;; Verify ownership
    (asserts! (is-eq (get requester request) sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status request) "pending") ERR-ALREADY-APPROVED)
    
    ;; Update request status
    (map-set extension-requests request-id
      (merge request { status: "denied" })
    )
    
    ;; Increment denied counter
    (var-set total-extensions-denied (+ (var-get total-extensions-denied) u1))
    (ok true)
  )
)

(define-public (complete-deadline (deadline-id uint))
  (let
    (
      (sender tx-sender)
      (deadline (unwrap! (map-get? deadlines deadline-id) ERR-DEADLINE-NOT-FOUND))
      (account (unwrap! (map-get? user-accounts sender) ERR-USER-NOT-FOUND))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner deadline) sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get completed deadline)) ERR-INVALID-PARAMETERS)
    
    ;; Mark as completed
    (map-set deadlines deadline-id
      (merge deadline { completed: true })
    )
    
    ;; Reward grace credit if completed on time
    (if (<= stacks-block-height (get current-deadline deadline))
      (if (< (get grace-credits account) MAX-GRACE-CREDITS)
        (map-set user-accounts sender
          (merge account {
            grace-credits: (+ (get grace-credits account) u1),
            total-commitments-kept: (+ (get total-commitments-kept account) u1)
          })
        )
        (map-set user-accounts sender
          (merge account {
            total-commitments-kept: (+ (get total-commitments-kept account) u1)
          })
        )
      )
      ;; Deadline missed, record broken commitment
      (map-set user-accounts sender
        (merge account {
          total-commitments-broken: (+ (get total-commitments-broken account) u1)
        })
      )
    )
    
    (ok true)
  )
)

(define-public (block-calendar-slot (time-slot uint) (priority uint))
  (let
    (
      (sender tx-sender)
    )
    ;; Validate priority
    (asserts! (and (>= priority u1) (<= priority u5)) ERR-INVALID-PARAMETERS)
    (asserts! (> time-slot stacks-block-height) ERR-INVALID-PARAMETERS)
    
    ;; Block calendar slot
    (map-set calendar-slots
      { user: sender, time-slot: time-slot }
      {
        available: false,
        committed-to-deadline: none,
        priority: priority
      }
    )
    
    (ok true)
  )
)

(define-public (free-calendar-slot (time-slot uint))
  (let
    (
      (sender tx-sender)
    )
    ;; Free calendar slot
    (map-set calendar-slots
      { user: sender, time-slot: time-slot }
      {
        available: true,
        committed-to-deadline: none,
        priority: u1
      }
    )
    
    (ok true)
  )
)

(define-public (update-accountability-score)
  (let
    (
      (sender tx-sender)
      (account (unwrap! (map-get? user-accounts sender) ERR-USER-NOT-FOUND))
      (kept (get total-commitments-kept account))
      (broken (get total-commitments-broken account))
      (total (+ kept broken))
    )
    (if (is-eq total u0)
      (ok u100)
      (let
        (
          (new-score (/ (* kept u100) total))
        )
        (map-set user-accounts sender
          (merge account { accountability-score: new-score })
        )
        (ok new-score)
      )
    )
  )
)

;; title: grace-period-negotiator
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

