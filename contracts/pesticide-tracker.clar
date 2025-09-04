;; title: pesticide-tracker
;; version: 1.0.0
;; summary: Smart contract for tracking pesticide applications on agricultural land
;; description: Manages pesticide usage records, safety compliance, and residue testing for food safety

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-INVALID-INPUT (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-UNAUTHORIZED (err u104))

;; data vars
(define-data-var application-counter uint u0)
(define-data-var test-counter uint u0)

;; data maps
(define-map authorized-applicators principal bool)
(define-map pesticide-applications 
  uint 
  {
    applicator: principal,
    farm-id: (string-ascii 50),
    pesticide-name: (string-ascii 100),
    active-ingredient: (string-ascii 100),
    application-rate: uint,
    area-treated: uint,
    application-date: uint,
    pre-harvest-interval: uint,
    weather-conditions: (string-ascii 200),
    equipment-used: (string-ascii 100)
  }
)

(define-map residue-tests
  uint
  {
    application-id: uint,
    test-date: uint,
    lab-name: (string-ascii 100),
    residue-level: uint,
    mrl-limit: uint,
    compliant: bool,
    tester: principal
  }
)

(define-map farm-records
  (string-ascii 50)
  {
    owner: principal,
    location: (string-ascii 200),
    crop-type: (string-ascii 50),
    total-area: uint,
    certification-status: (string-ascii 50)
  }
)

;; public functions

;; Authorize a new pesticide applicator (owner only)
(define-public (authorize-applicator (applicator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (map-set authorized-applicators applicator true)
    (ok true)
  )
)

;; Register a new farm
(define-public (register-farm 
  (farm-id (string-ascii 50))
  (location (string-ascii 200))
  (crop-type (string-ascii 50))
  (total-area uint)
  (certification-status (string-ascii 50))
  )
  (begin
    (asserts! (is-none (map-get? farm-records farm-id)) ERR-ALREADY-EXISTS)
    (asserts! (> total-area u0) ERR-INVALID-INPUT)
    (map-set farm-records farm-id {
      owner: tx-sender,
      location: location,
      crop-type: crop-type,
      total-area: total-area,
      certification-status: certification-status
    })
    (ok farm-id)
  )
)

;; Record a pesticide application
(define-public (record-application
  (farm-id (string-ascii 50))
  (pesticide-name (string-ascii 100))
  (active-ingredient (string-ascii 100))
  (application-rate uint)
  (area-treated uint)
  (pre-harvest-interval uint)
  (weather-conditions (string-ascii 200))
  (equipment-used (string-ascii 100))
  )
  (let 
    (
      (application-id (+ (var-get application-counter) u1))
      (farm-data (unwrap! (map-get? farm-records farm-id) ERR-NOT-FOUND))
    )
    (begin
      (asserts! (default-to false (map-get? authorized-applicators tx-sender)) ERR-UNAUTHORIZED)
      (asserts! (> application-rate u0) ERR-INVALID-INPUT)
      (asserts! (> area-treated u0) ERR-INVALID-INPUT)
      (asserts! (<= area-treated (get total-area farm-data)) ERR-INVALID-INPUT)
      
      (map-set pesticide-applications application-id {
        applicator: tx-sender,
        farm-id: farm-id,
        pesticide-name: pesticide-name,
        active-ingredient: active-ingredient,
        application-rate: application-rate,
        area-treated: area-treated,
        application-date: burn-block-height,
        pre-harvest-interval: pre-harvest-interval,
        weather-conditions: weather-conditions,
        equipment-used: equipment-used
      })
      
      (var-set application-counter application-id)
      (ok application-id)
    )
  )
)

;; Record residue test results
(define-public (record-residue-test
  (application-id uint)
  (lab-name (string-ascii 100))
  (residue-level uint)
  (mrl-limit uint)
  )
  (let 
    (
      (test-id (+ (var-get test-counter) u1))
      (application-data (unwrap! (map-get? pesticide-applications application-id) ERR-NOT-FOUND))
    )
    (begin
      (asserts! (default-to false (map-get? authorized-applicators tx-sender)) ERR-UNAUTHORIZED)
      (asserts! (> mrl-limit u0) ERR-INVALID-INPUT)
      
      (map-set residue-tests test-id {
        application-id: application-id,
        test-date: burn-block-height,
        lab-name: lab-name,
        residue-level: residue-level,
        mrl-limit: mrl-limit,
        compliant: (<= residue-level mrl-limit),
        tester: tx-sender
      })
      
      (var-set test-counter test-id)
      (ok test-id)
    )
  )
)

;; read only functions

;; Get application details
(define-read-only (get-application (application-id uint))
  (map-get? pesticide-applications application-id)
)

;; Get farm details
(define-read-only (get-farm (farm-id (string-ascii 50)))
  (map-get? farm-records farm-id)
)

;; Get residue test details
(define-read-only (get-residue-test (test-id uint))
  (map-get? residue-tests test-id)
)

;; Check if applicator is authorized
(define-read-only (is-authorized-applicator (applicator principal))
  (default-to false (map-get? authorized-applicators applicator))
)

;; Get current application counter
(define-read-only (get-application-counter)
  (var-get application-counter)
)

;; Get current test counter
(define-read-only (get-test-counter)
  (var-get test-counter)
)

;; Check compliance status for an application
(define-read-only (check-compliance (application-id uint))
  (let 
    (
      (application-data (unwrap! (map-get? pesticide-applications application-id) ERR-NOT-FOUND))
      (harvest-safe-block (+ (get application-date application-data) (get pre-harvest-interval application-data)))
    )
    (ok {
      application-id: application-id,
      harvest-safe-after-block: harvest-safe-block,
      currently-safe-to-harvest: (>= burn-block-height harvest-safe-block)
    })
  )
)

