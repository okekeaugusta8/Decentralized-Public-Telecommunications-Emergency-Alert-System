;; Cell Tower Backup Power Monitoring Contract
;; Ensures communication infrastructure remains operational during outages

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-TOWER-NOT-FOUND (err u201))
(define-constant ERR-INVALID-INPUT (err u202))
(define-constant ERR-INVALID-POWER-LEVEL (err u203))

;; Data Variables
(define-data-var monitoring-active bool true)
(define-data-var alert-threshold uint u20)

;; Data Maps
(define-map towers
  { tower-id: (string-ascii 20) }
  {
    location: (string-ascii 100),
    backup-power-level: uint,
    main-power-status: bool,
    last-updated: uint,
    maintenance-due: uint,
    status: (string-ascii 15),
    operator: principal
  }
)

(define-map authorized-operators principal bool)
(define-map power-alerts
  { tower-id: (string-ascii 20) }
  {
    alert-level: uint,
    created-at: uint,
    resolved: bool
  }
)

;; Authorization Functions
(define-public (add-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-operators operator true))
  )
)

(define-public (remove-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-delete authorized-operators operator))
  )
)

;; Tower Management Functions
(define-public (register-tower
  (tower-id (string-ascii 20))
  (location (string-ascii 100))
  (maintenance-interval uint))
  (let
    (
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (default-to false (map-get? authorized-operators tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> maintenance-interval u0) ERR-INVALID-INPUT)

    (map-set towers
      { tower-id: tower-id }
      {
        location: location,
        backup-power-level: u100,
        main-power-status: true,
        last-updated: current-time,
        maintenance-due: (+ current-time maintenance-interval),
        status: "OPERATIONAL",
        operator: tx-sender
      }
    )
    (ok true)
  )
)

(define-public (update-power-status
  (tower-id (string-ascii 20))
  (power-level uint)
  (main-power-active bool))
  (let
    (
      (tower-data (unwrap! (map-get? towers { tower-id: tower-id }) ERR-TOWER-NOT-FOUND))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (default-to false (map-get? authorized-operators tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (<= power-level u100) ERR-INVALID-POWER-LEVEL)

    ;; Create alert if power level is below threshold
    (if (< power-level (var-get alert-threshold))
      (map-set power-alerts
        { tower-id: tower-id }
        {
          alert-level: power-level,
          created-at: current-time,
          resolved: false
        }
      )
      true
    )

    (map-set towers
      { tower-id: tower-id }
      (merge tower-data {
        backup-power-level: power-level,
        main-power-status: main-power-active,
        last-updated: current-time,
        status: (if main-power-active "OPERATIONAL" "BACKUP-POWER")
      })
    )
    (ok true)
  )
)

(define-public (update-maintenance-status (tower-id (string-ascii 20)) (next-maintenance uint))
  (let
    (
      (tower-data (unwrap! (map-get? towers { tower-id: tower-id }) ERR-TOWER-NOT-FOUND))
    )
    (asserts! (or
      (default-to false (map-get? authorized-operators tx-sender))
      (is-eq tx-sender (get operator tower-data))
    ) ERR-NOT-AUTHORIZED)

    (map-set towers
      { tower-id: tower-id }
      (merge tower-data { maintenance-due: next-maintenance })
    )
    (ok true)
  )
)

(define-public (resolve-power-alert (tower-id (string-ascii 20)))
  (let
    (
      (alert-data (unwrap! (map-get? power-alerts { tower-id: tower-id }) ERR-TOWER-NOT-FOUND))
    )
    (asserts! (default-to false (map-get? authorized-operators tx-sender)) ERR-NOT-AUTHORIZED)

    (map-set power-alerts
      { tower-id: tower-id }
      (merge alert-data { resolved: true })
    )
    (ok true)
  )
)

;; System Control Functions
(define-public (set-alert-threshold (threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (and (> threshold u0) (<= threshold u100)) ERR-INVALID-INPUT)
    (var-set alert-threshold threshold)
    (ok threshold)
  )
)

(define-public (toggle-monitoring (active bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set monitoring-active active)
    (ok active)
  )
)

;; Read-only Functions
(define-read-only (get-tower-status (tower-id (string-ascii 20)))
  (map-get? towers { tower-id: tower-id })
)

(define-read-only (get-power-alert (tower-id (string-ascii 20)))
  (map-get? power-alerts { tower-id: tower-id })
)

(define-read-only (get-alert-threshold)
  (var-get alert-threshold)
)

(define-read-only (is-monitoring-active)
  (var-get monitoring-active)
)

(define-read-only (is-authorized-operator (operator principal))
  (default-to false (map-get? authorized-operators operator))
)

(define-read-only (needs-maintenance (tower-id (string-ascii 20)))
  (match (map-get? towers { tower-id: tower-id })
    tower-data
    (let
      (
        (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
      )
      (>= current-time (get maintenance-due tower-data))
    )
    false
  )
)
