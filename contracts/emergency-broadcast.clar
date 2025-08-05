;; Emergency Broadcast Coordination Contract
;; Manages Amber Alerts, weather warnings, and public safety notifications

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALERT-NOT-FOUND (err u101))
(define-constant ERR-INVALID-SEVERITY (err u102))
(define-constant ERR-INVALID-INPUT (err u103))
(define-constant ERR-ALERT-EXPIRED (err u104))

;; Data Variables
(define-data-var alert-counter uint u0)
(define-data-var system-active bool true)

;; Data Maps
(define-map alerts
  { alert-id: uint }
  {
    alert-type: (string-ascii 20),
    severity: uint,
    message: (string-utf8 500),
    geographic-area: (string-ascii 100),
    created-at: uint,
    expires-at: uint,
    status: (string-ascii 10),
    created-by: principal
  }
)

(define-map authorized-broadcasters principal bool)

;; Authorization Functions
(define-public (add-broadcaster (broadcaster principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-broadcasters broadcaster true))
  )
)

(define-public (remove-broadcaster (broadcaster principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-delete authorized-broadcasters broadcaster))
  )
)

;; Alert Management Functions
(define-public (create-alert
  (alert-type (string-ascii 20))
  (severity uint)
  (message (string-utf8 500))
  (geographic-area (string-ascii 100))
  (duration uint))
  (let
    (
      (alert-id (+ (var-get alert-counter) u1))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (asserts! (default-to false (map-get? authorized-broadcasters tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= severity u1) (<= severity u5)) ERR-INVALID-SEVERITY)
    (asserts! (> duration u0) ERR-INVALID-INPUT)
    (asserts! (var-get system-active) ERR-NOT-AUTHORIZED)

    (map-set alerts
      { alert-id: alert-id }
      {
        alert-type: alert-type,
        severity: severity,
        message: message,
        geographic-area: geographic-area,
        created-at: current-time,
        expires-at: (+ current-time duration),
        status: "ACTIVE",
        created-by: tx-sender
      }
    )
    (var-set alert-counter alert-id)
    (ok alert-id)
  )
)

(define-public (update-alert-status (alert-id uint) (new-status (string-ascii 10)))
  (let
    (
      (alert-data (unwrap! (map-get? alerts { alert-id: alert-id }) ERR-ALERT-NOT-FOUND))
    )
    (asserts! (default-to false (map-get? authorized-broadcasters tx-sender)) ERR-NOT-AUTHORIZED)

    (map-set alerts
      { alert-id: alert-id }
      (merge alert-data { status: new-status })
    )
    (ok true)
  )
)

(define-public (cancel-alert (alert-id uint))
  (let
    (
      (alert-data (unwrap! (map-get? alerts { alert-id: alert-id }) ERR-ALERT-NOT-FOUND))
    )
    (asserts! (or
      (default-to false (map-get? authorized-broadcasters tx-sender))
      (is-eq tx-sender (get created-by alert-data))
    ) ERR-NOT-AUTHORIZED)

    (map-set alerts
      { alert-id: alert-id }
      (merge alert-data { status: "CANCELLED" })
    )
    (ok true)
  )
)

;; System Control Functions
(define-public (toggle-system (active bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set system-active active)
    (ok active)
  )
)

;; Read-only Functions
(define-read-only (get-alert (alert-id uint))
  (map-get? alerts { alert-id: alert-id })
)

(define-read-only (get-alert-counter)
  (var-get alert-counter)
)

(define-read-only (is-system-active)
  (var-get system-active)
)

(define-read-only (is-authorized-broadcaster (broadcaster principal))
  (default-to false (map-get? authorized-broadcasters broadcaster))
)

(define-read-only (is-alert-active (alert-id uint))
  (match (map-get? alerts { alert-id: alert-id })
    alert-data
    (let
      (
        (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
      )
      (and
        (is-eq (get status alert-data) "ACTIVE")
        (< current-time (get expires-at alert-data))
      )
    )
    false
  )
)
