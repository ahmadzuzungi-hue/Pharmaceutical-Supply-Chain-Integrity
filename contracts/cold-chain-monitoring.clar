;; Cold Chain Monitoring Smart Contract
;; Monitor temperature-sensitive drug transport with automated alerts

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-SHIPMENT-NOT-FOUND (err u201))
(define-constant ERR-SHIPMENT-ALREADY-EXISTS (err u202))
(define-constant ERR-INVALID-TEMPERATURE (err u203))
(define-constant ERR-INVALID-SENSOR (err u204))
(define-constant ERR-SHIPMENT-COMPLETED (err u205))
(define-constant ERR-TEMPERATURE-BREACH (err u206))
(define-constant ERR-INVALID-LOCATION (err u207))
(define-constant ERR-SENSOR-OFFLINE (err u208))
(define-constant ERR-INVALID-TIMESTAMP (err u209))
(define-constant ERR-ACCESS-DENIED (err u210))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Constants for temperature monitoring
(define-constant MAX-TEMPERATURE-CELSIUS u8)
(define-constant MIN-TEMPERATURE-CELSIUS u2)
(define-constant ALERT-THRESHOLD-MINUTES u30)
(define-constant CRITICAL-ALERT-THRESHOLD u60)

;; Data structures
(define-map cold-chain-shipments
    { shipment-id: (string-ascii 64) }
    {
        product-id: (string-ascii 64),
        batch-id: (string-ascii 64),
        shipper: principal,
        receiver: principal,
        origin-location: (string-ascii 100),
        destination-location: (string-ascii 100),
        departure-time: uint,
        expected-arrival: uint,
        actual-arrival: uint,
        current-temperature: int,
        min-temp-threshold: int,
        max-temp-threshold: int,
        humidity-level: uint,
        shipment-status: (string-ascii 20),
        transport-method: (string-ascii 50),
        sensor-id: (string-ascii 32),
        compliance-score: uint,
        alert-count: uint,
        is-temperature-breach: bool,
        created-at: uint
    }
)

(define-map temperature-readings
    { reading-id: uint }
    {
        shipment-id: (string-ascii 64),
        sensor-id: (string-ascii 32),
        temperature-celsius: int,
        humidity-percent: uint,
        location-coordinates: (string-ascii 50),
        location-name: (string-ascii 100),
        timestamp: uint,
        battery-level: uint,
        signal-strength: uint,
        is-anomaly: bool,
        reading-quality: uint
    }
)

(define-map temperature-alerts
    { alert-id: uint }
    {
        shipment-id: (string-ascii 64),
        sensor-id: (string-ascii 32),
        alert-type: (string-ascii 30),
        severity-level: uint,
        temperature-value: int,
        threshold-breached: int,
        duration-minutes: uint,
        location: (string-ascii 100),
        timestamp: uint,
        is-resolved: bool,
        resolution-time: uint,
        impact-assessment: (string-ascii 200)
    }
)

(define-map authorized-sensors
    { sensor-id: (string-ascii 32) }
    {
        owner: principal,
        sensor-type: (string-ascii 50),
        calibration-date: uint,
        accuracy-rating: uint,
        battery-life: uint,
        is-active: bool,
        location: (string-ascii 100),
        registered-at: uint
    }
)

(define-map authorized-shippers
    { shipper: principal }
    {
        company-name: (string-ascii 100),
        license-number: (string-ascii 50),
        certification-level: uint,
        is-active: bool,
        authorized-by: principal,
        authorized-at: uint
    }
)

(define-map compliance-reports
    { report-id: uint }
    {
        shipment-id: (string-ascii 64),
        report-date: uint,
        compliance-percentage: uint,
        temperature-violations: uint,
        humidity-violations: uint,
        duration-violations: uint,
        overall-grade: (string-ascii 10),
        recommendations: (string-ascii 300),
        generated-by: principal
    }
)

;; Storage variables
(define-data-var next-reading-id uint u1)
(define-data-var next-alert-id uint u1)
(define-data-var next-report-id uint u1)
(define-data-var total-shipments uint u0)
(define-data-var total-alerts uint u0)
(define-data-var total-readings uint u0)

;; Read-only functions
(define-read-only (get-shipment-info (shipment-id (string-ascii 64)))
    (map-get? cold-chain-shipments { shipment-id: shipment-id })
)

(define-read-only (get-temperature-reading (reading-id uint))
    (map-get? temperature-readings { reading-id: reading-id })
)

(define-read-only (get-alert-info (alert-id uint))
    (map-get? temperature-alerts { alert-id: alert-id })
)

(define-read-only (get-sensor-info (sensor-id (string-ascii 32)))
    (map-get? authorized-sensors { sensor-id: sensor-id })
)

(define-read-only (is-authorized-shipper (shipper principal))
    (match (map-get? authorized-shippers { shipper: shipper })
        shipper-info (get is-active shipper-info)
        false
    )
)

(define-read-only (check-temperature-compliance (temperature int) (min-threshold int) (max-threshold int))
    (and (>= temperature min-threshold) (<= temperature max-threshold))
)

(define-read-only (get-shipment-compliance-status (shipment-id (string-ascii 64)))
    (match (map-get? cold-chain-shipments { shipment-id: shipment-id })
        shipment-info
        {
            compliance-score: (get compliance-score shipment-info),
            alert-count: (get alert-count shipment-info),
            is-breach: (get is-temperature-breach shipment-info),
            current-temp: (get current-temperature shipment-info),
            status: (get shipment-status shipment-info)
        }
        {
            compliance-score: u0,
            alert-count: u0,
            is-breach: true,
            current-temp: 0,
            status: "not-found"
        }
    )
)

(define-read-only (calculate-compliance-score (alert-count uint) (total-reading-count uint))
    (if (is-eq total-reading-count u0)
        u100
        (let ((violation-rate (/ (* alert-count u100) total-reading-count)))
            (if (>= violation-rate u10)
                u0
                (- u100 (* violation-rate u10))
            )
        )
    )
)

(define-read-only (get-monitoring-statistics)
    {
        total-shipments: (var-get total-shipments),
        total-alerts: (var-get total-alerts),
        total-readings: (var-get total-readings),
        next-reading-id: (var-get next-reading-id)
    }
)

;; Public functions
(define-public (register-sensor
    (sensor-id (string-ascii 32))
    (sensor-type (string-ascii 50))
    (calibration-date uint)
    (accuracy-rating uint)
    (location (string-ascii 100))
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? authorized-sensors { sensor-id: sensor-id })) ERR-SHIPMENT-ALREADY-EXISTS)
        
        (map-set authorized-sensors
            { sensor-id: sensor-id }
            {
                owner: tx-sender,
                sensor-type: sensor-type,
                calibration-date: calibration-date,
                accuracy-rating: accuracy-rating,
                battery-life: u100,
                is-active: true,
                location: location,
                registered-at: stacks-block-height
            }
        )
        
        (ok sensor-id)
    )
)

(define-public (authorize-shipper
    (shipper principal)
    (company-name (string-ascii 100))
    (license-number (string-ascii 50))
    (certification-level uint)
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        
        (map-set authorized-shippers
            { shipper: shipper }
            {
                company-name: company-name,
                license-number: license-number,
                certification-level: certification-level,
                is-active: true,
                authorized-by: tx-sender,
                authorized-at: stacks-block-height
            }
        )
        
        (ok true)
    )
)

(define-public (create-shipment
    (shipment-id (string-ascii 64))
    (product-id (string-ascii 64))
    (batch-id (string-ascii 64))
    (receiver principal)
    (origin-location (string-ascii 100))
    (destination-location (string-ascii 100))
    (expected-arrival uint)
    (min-temp-threshold int)
    (max-temp-threshold int)
    (sensor-id (string-ascii 32))
    (transport-method (string-ascii 50))
)
    (begin
        (asserts! (is-authorized-shipper tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? cold-chain-shipments { shipment-id: shipment-id })) ERR-SHIPMENT-ALREADY-EXISTS)
        (asserts! (is-some (map-get? authorized-sensors { sensor-id: sensor-id })) ERR-INVALID-SENSOR)
        
        (map-set cold-chain-shipments
            { shipment-id: shipment-id }
            {
                product-id: product-id,
                batch-id: batch-id,
                shipper: tx-sender,
                receiver: receiver,
                origin-location: origin-location,
                destination-location: destination-location,
                departure-time: stacks-block-height,
                expected-arrival: expected-arrival,
                actual-arrival: u0,
                current-temperature: 0,
                min-temp-threshold: min-temp-threshold,
                max-temp-threshold: max-temp-threshold,
                humidity-level: u50,
                shipment-status: "in-transit",
                transport-method: transport-method,
                sensor-id: sensor-id,
                compliance-score: u100,
                alert-count: u0,
                is-temperature-breach: false,
                created-at: stacks-block-height
            }
        )
        
        (var-set total-shipments (+ (var-get total-shipments) u1))
        (ok shipment-id)
    )
)

(define-public (record-temperature-reading
    (shipment-id (string-ascii 64))
    (sensor-id (string-ascii 32))
    (temperature-celsius int)
    (humidity-percent uint)
    (location-coordinates (string-ascii 50))
    (location-name (string-ascii 100))
    (battery-level uint)
    (signal-strength uint)
)
    (let (
        (current-reading-id (var-get next-reading-id))
        (shipment-info (unwrap! (map-get? cold-chain-shipments { shipment-id: shipment-id }) ERR-SHIPMENT-NOT-FOUND))
        (sensor-info (unwrap! (map-get? authorized-sensors { sensor-id: sensor-id }) ERR-INVALID-SENSOR))
        (is-temp-compliant (check-temperature-compliance 
            temperature-celsius 
            (get min-temp-threshold shipment-info) 
            (get max-temp-threshold shipment-info)
        ))
    )
        (asserts! (get is-active sensor-info) ERR-SENSOR-OFFLINE)
        (asserts! (is-eq (get sensor-id shipment-info) sensor-id) ERR-INVALID-SENSOR)
        
        ;; Record the temperature reading
        (map-set temperature-readings
            { reading-id: current-reading-id }
            {
                shipment-id: shipment-id,
                sensor-id: sensor-id,
                temperature-celsius: temperature-celsius,
                humidity-percent: humidity-percent,
                location-coordinates: location-coordinates,
                location-name: location-name,
                timestamp: stacks-block-height,
                battery-level: battery-level,
                signal-strength: signal-strength,
                is-anomaly: (not is-temp-compliant),
                reading-quality: (if (>= signal-strength u80) u100 u50)
            }
        )
        
        ;; Update shipment with current temperature
        (map-set cold-chain-shipments
            { shipment-id: shipment-id }
            (merge shipment-info {
                current-temperature: temperature-celsius,
                humidity-level: humidity-percent,
                is-temperature-breach: (or (get is-temperature-breach shipment-info) (not is-temp-compliant))
            })
        )
        
        ;; Create alert if temperature is out of range
        (if (not is-temp-compliant)
            (unwrap-panic (create-temperature-alert shipment-id sensor-id temperature-celsius location-name))
            u0
        )
        
        ;; Update counters
        (var-set next-reading-id (+ current-reading-id u1))
        (var-set total-readings (+ (var-get total-readings) u1))
        
        (ok current-reading-id)
    )
)

(define-public (create-temperature-alert
    (shipment-id (string-ascii 64))
    (sensor-id (string-ascii 32))
    (temperature-value int)
    (location (string-ascii 100))
)
    (let (
        (current-alert-id (var-get next-alert-id))
        (shipment-info (unwrap! (map-get? cold-chain-shipments { shipment-id: shipment-id }) ERR-SHIPMENT-NOT-FOUND))
        (alert-type (if (> temperature-value (get max-temp-threshold shipment-info)) 
                       "high-temperature" 
                       "low-temperature"))
        (severity (if (or (> temperature-value (+ (get max-temp-threshold shipment-info) 5))
                         (< temperature-value (- (get min-temp-threshold shipment-info) 5)))
                     u3
                     u2))
    )
        (map-set temperature-alerts
            { alert-id: current-alert-id }
            {
                shipment-id: shipment-id,
                sensor-id: sensor-id,
                alert-type: alert-type,
                severity-level: severity,
                temperature-value: temperature-value,
                threshold-breached: (if (is-eq alert-type "high-temperature")
                                       (get max-temp-threshold shipment-info)
                                       (get min-temp-threshold shipment-info)),
                duration-minutes: u0,
                location: location,
                timestamp: stacks-block-height,
                is-resolved: false,
                resolution-time: u0,
                impact-assessment: "Temperature breach detected - immediate attention required"
            }
        )
        
        ;; Update shipment alert count
        (map-set cold-chain-shipments
            { shipment-id: shipment-id }
            (merge shipment-info { alert-count: (+ (get alert-count shipment-info) u1) })
        )
        
        ;; Update counters
        (var-set next-alert-id (+ current-alert-id u1))
        (var-set total-alerts (+ (var-get total-alerts) u1))
        
        (ok current-alert-id)
    )
)

(define-public (resolve-alert
    (alert-id uint)
    (impact-assessment (string-ascii 200))
)
    (let (
        (alert-info (unwrap! (map-get? temperature-alerts { alert-id: alert-id }) ERR-SHIPMENT-NOT-FOUND))
    )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-authorized-shipper tx-sender)) ERR-NOT-AUTHORIZED)
        
        (map-set temperature-alerts
            { alert-id: alert-id }
            (merge alert-info {
                is-resolved: true,
                resolution-time: stacks-block-height,
                impact-assessment: impact-assessment
            })
        )
        
        (ok true)
    )
)

(define-public (complete-shipment
    (shipment-id (string-ascii 64))
    (final-compliance-score uint)
)
    (let (
        (shipment-info (unwrap! (map-get? cold-chain-shipments { shipment-id: shipment-id }) ERR-SHIPMENT-NOT-FOUND))
    )
        (asserts! (or (is-eq tx-sender (get shipper shipment-info)) (is-eq tx-sender (get receiver shipment-info))) ERR-NOT-AUTHORIZED)
        
        (map-set cold-chain-shipments
            { shipment-id: shipment-id }
            (merge shipment-info {
                shipment-status: "delivered",
                actual-arrival: stacks-block-height,
                compliance-score: final-compliance-score
            })
        )
        
        (ok true)
    )
)

(define-public (generate-compliance-report
    (shipment-id (string-ascii 64))
    (temperature-violations uint)
    (humidity-violations uint)
    (duration-violations uint)
    (overall-grade (string-ascii 10))
    (recommendations (string-ascii 300))
)
    (let (
        (current-report-id (var-get next-report-id))
        (shipment-info (unwrap! (map-get? cold-chain-shipments { shipment-id: shipment-id }) ERR-SHIPMENT-NOT-FOUND))
        (compliance-percentage (calculate-compliance-score (get alert-count shipment-info) (var-get total-readings)))
    )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender (get shipper shipment-info))) ERR-NOT-AUTHORIZED)
        
        (map-set compliance-reports
            { report-id: current-report-id }
            {
                shipment-id: shipment-id,
                report-date: stacks-block-height,
                compliance-percentage: compliance-percentage,
                temperature-violations: temperature-violations,
                humidity-violations: humidity-violations,
                duration-violations: duration-violations,
                overall-grade: overall-grade,
                recommendations: recommendations,
                generated-by: tx-sender
            }
        )
        
        (var-set next-report-id (+ current-report-id u1))
        (ok current-report-id)
    )
)

(define-public (deactivate-sensor (sensor-id (string-ascii 32)))
    (let (
        (sensor-info (unwrap! (map-get? authorized-sensors { sensor-id: sensor-id }) ERR-INVALID-SENSOR))
    )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        
        (map-set authorized-sensors
            { sensor-id: sensor-id }
            (merge sensor-info { is-active: false })
        )
        
        (ok true)
    )
)

;; title: cold-chain-monitoring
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

