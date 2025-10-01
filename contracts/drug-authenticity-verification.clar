;; Drug Authenticity Verification Smart Contract
;; Anti-counterfeiting platform for pharmaceuticals with NFC/QR code verification

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PRODUCT-NOT-FOUND (err u101))
(define-constant ERR-PRODUCT-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-BATCH (err u103))
(define-constant ERR-INVALID-MANUFACTURER (err u104))
(define-constant ERR-PRODUCT-EXPIRED (err u105))
(define-constant ERR-VERIFICATION-FAILED (err u106))
(define-constant ERR-INVALID-QR-CODE (err u107))
(define-constant ERR-ACCESS-DENIED (err u108))
(define-constant ERR-INVALID-STATUS (err u109))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data structures
(define-map manufacturers 
    { address: principal }
    {
        name: (string-ascii 100),
        license-number: (string-ascii 50),
        certification-level: uint,
        is-active: bool,
        registered-at: uint
    }
)

(define-map products
    { product-id: (string-ascii 64) }
    {
        manufacturer: principal,
        name: (string-ascii 100),
        active-ingredient: (string-ascii 100),
        dosage: (string-ascii 50),
        ndc-code: (string-ascii 20),
        approval-date: uint,
        expiry-date: uint,
        batch-size: uint,
        manufacture-date: uint,
        qr-code-hash: (buff 32),
        verification-count: uint,
        is-recalled: bool,
        created-at: uint
    }
)

(define-map product-batches
    { batch-id: (string-ascii 64) }
    {
        product-id: (string-ascii 64),
        manufacturer: principal,
        batch-number: (string-ascii 32),
        production-date: uint,
        expiry-date: uint,
        quantity: uint,
        remaining-quantity: uint,
        quality-score: uint,
        temperature-log: (string-ascii 200),
        distribution-status: (string-ascii 20),
        verification-hash: (buff 32),
        is-active: bool
    }
)

(define-map verification-logs
    { log-id: uint }
    {
        product-id: (string-ascii 64),
        batch-id: (string-ascii 64),
        verifier: principal,
        verification-type: (string-ascii 20),
        verification-result: bool,
        location: (string-ascii 100),
        timestamp: uint,
        qr-scan-data: (string-ascii 200)
    }
)

(define-map authorized-verifiers
    { verifier: principal }
    {
        organization: (string-ascii 100),
        verification-level: uint,
        is-active: bool,
        authorized-by: principal,
        authorized-at: uint
    }
)

;; Storage variables
(define-data-var next-log-id uint u1)
(define-data-var total-products uint u0)
(define-data-var total-verifications uint u0)
(define-data-var total-manufacturers uint u0)

;; Read-only functions
(define-read-only (get-product-info (product-id (string-ascii 64)))
    (map-get? products { product-id: product-id })
)

(define-read-only (get-manufacturer-info (manufacturer principal))
    (map-get? manufacturers { address: manufacturer })
)

(define-read-only (get-batch-info (batch-id (string-ascii 64)))
    (map-get? product-batches { batch-id: batch-id })
)

(define-read-only (get-verification-log (log-id uint))
    (map-get? verification-logs { log-id: log-id })
)

(define-read-only (is-authorized-verifier (verifier principal))
    (match (map-get? authorized-verifiers { verifier: verifier })
        auth-info (get is-active auth-info)
        false
    )
)

(define-read-only (verify-product-authenticity (product-id (string-ascii 64)) (qr-hash (buff 32)))
    (match (map-get? products { product-id: product-id })
        product-info 
        (if (is-eq (get qr-code-hash product-info) qr-hash)
            {
                authentic: true,
                manufacturer: (get manufacturer product-info),
                product-name: (get name product-info),
                expiry-date: (get expiry-date product-info),
                is-recalled: (get is-recalled product-info)
            }
            {
                authentic: false,
                manufacturer: (get manufacturer product-info),
                product-name: "",
                expiry-date: u0,
                is-recalled: true
            }
        )
        {
            authentic: false,
            manufacturer: CONTRACT-OWNER,
            product-name: "",
            expiry-date: u0,
            is-recalled: true
        }
    )
)

(define-read-only (get-product-statistics)
    {
        total-products: (var-get total-products),
        total-verifications: (var-get total-verifications),
        total-manufacturers: (var-get total-manufacturers)
    }
)

(define-read-only (check-product-expiry (product-id (string-ascii 64)))
    (match (map-get? products { product-id: product-id })
        product-info
        (> (get expiry-date product-info) stacks-block-height)
        false
    )
)

;; Public functions
(define-public (register-manufacturer 
    (manufacturer principal)
    (name (string-ascii 100))
    (license-number (string-ascii 50))
    (certification-level uint)
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? manufacturers { address: manufacturer })) ERR-PRODUCT-ALREADY-EXISTS)
        
        (map-set manufacturers
            { address: manufacturer }
            {
                name: name,
                license-number: license-number,
                certification-level: certification-level,
                is-active: true,
                registered-at: stacks-block-height
            }
        )
        
        (var-set total-manufacturers (+ (var-get total-manufacturers) u1))
        (ok true)
    )
)

(define-public (register-product
    (product-id (string-ascii 64))
    (name (string-ascii 100))
    (active-ingredient (string-ascii 100))
    (dosage (string-ascii 50))
    (ndc-code (string-ascii 20))
    (approval-date uint)
    (expiry-date uint)
    (batch-size uint)
    (qr-code-hash (buff 32))
)
    (begin
        (asserts! (is-some (map-get? manufacturers { address: tx-sender })) ERR-INVALID-MANUFACTURER)
        (asserts! (is-none (map-get? products { product-id: product-id })) ERR-PRODUCT-ALREADY-EXISTS)
        (asserts! (> expiry-date stacks-block-height) ERR-PRODUCT-EXPIRED)
        
        (map-set products
            { product-id: product-id }
            {
                manufacturer: tx-sender,
                name: name,
                active-ingredient: active-ingredient,
                dosage: dosage,
                ndc-code: ndc-code,
                approval-date: approval-date,
                expiry-date: expiry-date,
                batch-size: batch-size,
                manufacture-date: stacks-block-height,
                qr-code-hash: qr-code-hash,
                verification-count: u0,
                is-recalled: false,
                created-at: stacks-block-height
            }
        )
        
        (var-set total-products (+ (var-get total-products) u1))
        (ok product-id)
    )
)

(define-public (create-product-batch
    (batch-id (string-ascii 64))
    (product-id (string-ascii 64))
    (batch-number (string-ascii 32))
    (production-date uint)
    (expiry-date uint)
    (quantity uint)
    (quality-score uint)
    (verification-hash (buff 32))
)
    (let (
        (product-info (unwrap! (map-get? products { product-id: product-id }) ERR-PRODUCT-NOT-FOUND))
    )
        (asserts! (is-eq tx-sender (get manufacturer product-info)) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? product-batches { batch-id: batch-id })) ERR-PRODUCT-ALREADY-EXISTS)
        (asserts! (> expiry-date stacks-block-height) ERR-PRODUCT-EXPIRED)
        
        (map-set product-batches
            { batch-id: batch-id }
            {
                product-id: product-id,
                manufacturer: tx-sender,
                batch-number: batch-number,
                production-date: production-date,
                expiry-date: expiry-date,
                quantity: quantity,
                remaining-quantity: quantity,
                quality-score: quality-score,
                temperature-log: "",
                distribution-status: "produced",
                verification-hash: verification-hash,
                is-active: true
            }
        )
        
        (ok batch-id)
    )
)

(define-public (authorize-verifier
    (verifier principal)
    (organization (string-ascii 100))
    (verification-level uint)
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        
        (map-set authorized-verifiers
            { verifier: verifier }
            {
                organization: organization,
                verification-level: verification-level,
                is-active: true,
                authorized-by: tx-sender,
                authorized-at: stacks-block-height
            }
        )
        
        (ok true)
    )
)

(define-public (verify-and-log
    (product-id (string-ascii 64))
    (batch-id (string-ascii 64))
    (qr-code-hash (buff 32))
    (verification-type (string-ascii 20))
    (location (string-ascii 100))
    (qr-scan-data (string-ascii 200))
)
    (let (
        (current-log-id (var-get next-log-id))
        (product-info (unwrap! (map-get? products { product-id: product-id }) ERR-PRODUCT-NOT-FOUND))
        (batch-info (unwrap! (map-get? product-batches { batch-id: batch-id }) ERR-INVALID-BATCH))
        (verification-result (is-eq (get qr-code-hash product-info) qr-code-hash))
    )
        (asserts! (is-authorized-verifier tx-sender) ERR-ACCESS-DENIED)
        (asserts! (is-eq (get product-id batch-info) product-id) ERR-INVALID-BATCH)
        
        ;; Log the verification attempt
        (map-set verification-logs
            { log-id: current-log-id }
            {
                product-id: product-id,
                batch-id: batch-id,
                verifier: tx-sender,
                verification-type: verification-type,
                verification-result: verification-result,
                location: location,
                timestamp: stacks-block-height,
                qr-scan-data: qr-scan-data
            }
        )
        
        ;; Update counters
        (var-set next-log-id (+ current-log-id u1))
        (var-set total-verifications (+ (var-get total-verifications) u1))
        
        ;; Update product verification count
        (map-set products
            { product-id: product-id }
            (merge product-info { verification-count: (+ (get verification-count product-info) u1) })
        )
        
        ;; Always return success with verification result
        (ok { verified: verification-result, log-id: current-log-id })
    )
)

(define-public (recall-product (product-id (string-ascii 64)))
    (let (
        (product-info (unwrap! (map-get? products { product-id: product-id }) ERR-PRODUCT-NOT-FOUND))
    )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender (get manufacturer product-info))) ERR-NOT-AUTHORIZED)
        
        (map-set products
            { product-id: product-id }
            (merge product-info { is-recalled: true })
        )
        
        (ok true)
    )
)

(define-public (update-batch-distribution-status
    (batch-id (string-ascii 64))
    (new-status (string-ascii 20))
    (temperature-data (string-ascii 200))
)
    (let (
        (batch-info (unwrap! (map-get? product-batches { batch-id: batch-id }) ERR-INVALID-BATCH))
    )
        (asserts! (is-eq tx-sender (get manufacturer batch-info)) ERR-NOT-AUTHORIZED)
        
        (map-set product-batches
            { batch-id: batch-id }
            (merge batch-info {
                distribution-status: new-status,
                temperature-log: temperature-data
            })
        )
        
        (ok true)
    )
)

(define-public (deactivate-manufacturer (manufacturer principal))
    (let (
        (manufacturer-info (unwrap! (map-get? manufacturers { address: manufacturer }) ERR-INVALID-MANUFACTURER))
    )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        
        (map-set manufacturers
            { address: manufacturer }
            (merge manufacturer-info { is-active: false })
        )
        
        (ok true)
    )
)

