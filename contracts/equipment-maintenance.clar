;; Equipment Maintenance Tracking Contract
;; Schedules upkeep of playground equipment, sports facilities, and park infrastructure

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-EQUIPMENT-NOT-FOUND (err u201))
(define-constant ERR-INVALID-INPUT (err u202))
(define-constant ERR-MAINTENANCE-NOT-FOUND (err u203))
(define-constant ERR-INVALID-STATUS (err u204))

;; Data Variables
(define-data-var next-equipment-id uint u1)
(define-data-var next-maintenance-id uint u1)

;; Data Maps
(define-map equipment
  { equipment-id: uint }
  {
    name: (string-ascii 100),
    equipment-type: (string-ascii 50),
    location: (string-ascii 100),
    installation-date: uint,
    last-maintenance: uint,
    maintenance-interval: uint,
    condition: (string-ascii 20),
    is-active: bool
  }
)

(define-map maintenance-records
  { maintenance-id: uint }
  {
    equipment-id: uint,
    maintenance-type: (string-ascii 50),
    scheduled-date: uint,
    completed-date: (optional uint),
    technician: (optional principal),
    status: (string-ascii 20),
    cost: uint,
    notes: (string-ascii 500),
    created-at: uint
  }
)

(define-map equipment-maintenance-schedule
  { equipment-id: uint, scheduled-date: uint }
  { maintenance-id: uint, priority: (string-ascii 20) }
)

(define-map technician-assignments
  { technician: principal, maintenance-id: uint }
  { equipment-id: uint, scheduled-date: uint }
)

;; Authorization Functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-authorized-technician)
  ;; In a real implementation, this would check against a list of authorized technicians
  true
)

;; Equipment Management Functions
(define-public (add-equipment (name (string-ascii 100)) (equipment-type (string-ascii 50)) (location (string-ascii 100)) (maintenance-interval uint))
  (let ((equipment-id (var-get next-equipment-id)))
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> maintenance-interval u0) ERR-INVALID-INPUT)

    (map-set equipment
      { equipment-id: equipment-id }
      {
        name: name,
        equipment-type: equipment-type,
        location: location,
        installation-date: block-height,
        last-maintenance: block-height,
        maintenance-interval: maintenance-interval,
        condition: "good",
        is-active: true
      }
    )

    (var-set next-equipment-id (+ equipment-id u1))
    (ok equipment-id)
  )
)

(define-public (update-equipment-condition (equipment-id uint) (condition (string-ascii 20)))
  (let ((equip (unwrap! (map-get? equipment { equipment-id: equipment-id }) ERR-EQUIPMENT-NOT-FOUND)))
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)

    (map-set equipment
      { equipment-id: equipment-id }
      (merge equip { condition: condition })
    )
    (ok true)
  )
)

;; Maintenance Scheduling Functions
(define-public (schedule-maintenance (equipment-id uint) (maintenance-type (string-ascii 50)) (scheduled-date uint) (priority (string-ascii 20)))
  (let (
    (maintenance-id (var-get next-maintenance-id))
    (equip (unwrap! (map-get? equipment { equipment-id: equipment-id }) ERR-EQUIPMENT-NOT-FOUND))
  )
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active equip) ERR-EQUIPMENT-NOT-FOUND)
    (asserts! (>= scheduled-date block-height) ERR-INVALID-INPUT)

    (map-set maintenance-records
      { maintenance-id: maintenance-id }
      {
        equipment-id: equipment-id,
        maintenance-type: maintenance-type,
        scheduled-date: scheduled-date,
        completed-date: none,
        technician: none,
        status: "scheduled",
        cost: u0,
        notes: "",
        created-at: block-height
      }
    )

    (map-set equipment-maintenance-schedule
      { equipment-id: equipment-id, scheduled-date: scheduled-date }
      { maintenance-id: maintenance-id, priority: priority }
    )

    (var-set next-maintenance-id (+ maintenance-id u1))
    (ok maintenance-id)
  )
)

(define-public (assign-technician (maintenance-id uint) (technician principal))
  (let ((maintenance (unwrap! (map-get? maintenance-records { maintenance-id: maintenance-id }) ERR-MAINTENANCE-NOT-FOUND)))
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status maintenance) "scheduled") ERR-INVALID-STATUS)

    (map-set maintenance-records
      { maintenance-id: maintenance-id }
      (merge maintenance { technician: (some technician), status: "assigned" })
    )

    (map-set technician-assignments
      { technician: technician, maintenance-id: maintenance-id }
      { equipment-id: (get equipment-id maintenance), scheduled-date: (get scheduled-date maintenance) }
    )

    (ok true)
  )
)

(define-public (complete-maintenance (maintenance-id uint) (cost uint) (notes (string-ascii 500)))
  (let ((maintenance (unwrap! (map-get? maintenance-records { maintenance-id: maintenance-id }) ERR-MAINTENANCE-NOT-FOUND)))
    (asserts! (or (is-contract-owner) (is-authorized-technician)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status maintenance) "assigned") ERR-INVALID-STATUS)

    ;; Update maintenance record
    (map-set maintenance-records
      { maintenance-id: maintenance-id }
      (merge maintenance {
        completed-date: (some block-height),
        status: "completed",
        cost: cost,
        notes: notes
      })
    )

    ;; Update equipment last maintenance date
    (let ((equip (unwrap! (map-get? equipment { equipment-id: (get equipment-id maintenance) }) ERR-EQUIPMENT-NOT-FOUND)))
      (map-set equipment
        { equipment-id: (get equipment-id maintenance) }
        (merge equip { last-maintenance: block-height })
      )
    )

    (ok true)
  )
)

;; Automated Maintenance Scheduling
(define-public (check-and-schedule-routine-maintenance (equipment-id uint))
  (let (
    (equip (unwrap! (map-get? equipment { equipment-id: equipment-id }) ERR-EQUIPMENT-NOT-FOUND))
    (next-maintenance-due (+ (get last-maintenance equip) (get maintenance-interval equip)))
  )
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)

    (if (<= next-maintenance-due block-height)
      (schedule-maintenance equipment-id "routine" (+ block-height u1) "normal")
      (ok u0)
    )
  )
)

;; Read-only Functions
(define-read-only (get-equipment (equipment-id uint))
  (map-get? equipment { equipment-id: equipment-id })
)

(define-read-only (get-maintenance-record (maintenance-id uint))
  (map-get? maintenance-records { maintenance-id: maintenance-id })
)

(define-read-only (get-equipment-schedule (equipment-id uint) (scheduled-date uint))
  (map-get? equipment-maintenance-schedule { equipment-id: equipment-id, scheduled-date: scheduled-date })
)

(define-read-only (is-maintenance-due (equipment-id uint))
  (match (map-get? equipment { equipment-id: equipment-id })
    equip (let ((next-maintenance-due (+ (get last-maintenance equip) (get maintenance-interval equip))))
            (<= next-maintenance-due block-height))
    false
  )
)

(define-read-only (get-technician-assignment (technician principal) (maintenance-id uint))
  (map-get? technician-assignments { technician: technician, maintenance-id: maintenance-id })
)
