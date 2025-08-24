;; meridian-patient-ledger
;; Built for distributed healthcare data integrity and access control

;; Core system administrator designation
(define-constant quantum-ledger-master tx-sender)

;; Operational status indicators for system responses
(define-constant ERR_PAYLOAD_EXCEEDS_LIMITS (err u400))
(define-constant ERR_AUTHENTICATION_FAILURE (err u401))
(define-constant ERR_UNREGISTERED_PRACTITIONER (err u402))
(define-constant ERR_INSUFFICIENT_PRIVILEGES (err u403))
(define-constant ERR_RECORD_NOT_FOUND (err u404))
(define-constant ERR_DUPLICATE_RECORD_EXISTS (err u405))
(define-constant ERR_INVALID_RECORD_FORMAT (err u406))
(define-constant ERR_CLASSIFICATION_ERROR (err u407))
(define-constant ERR_UNAUTHORIZED_ACCESS_ATTEMPT (err u408))

;; Global system metrics tracking
(define-data-var total-medical-records uint u0)

;; Primary medical record storage mapping
(define-map quantum-medical-vault
  { record-uuid: uint }
  {
    patient-code: (string-ascii 64),
    practitioner-principal: principal,
    data-size-bytes: uint,
    creation-block: uint,
    medical-notes: (string-ascii 128),
    record-tags: (list 10 (string-ascii 32))
  }
)

;; Access control matrix for medical records
(define-map vault-access-matrix
  { record-uuid: uint, accessor-principal: principal }
  { has-access-rights: bool }
)

;; Tag format validation utility
(define-private (is-valid-tag-format (tag-string (string-ascii 32)))
  (and 
    (> (len tag-string) u0)
    (< (len tag-string) u33)
  )
)

;; Comprehensive tag collection validator
(define-private (validate-tag-collection (tag-list (list 10 (string-ascii 32))))
  (and
    (> (len tag-list) u0)
    (<= (len tag-list) u10)
    (is-eq (len (filter is-valid-tag-format tag-list)) (len tag-list))
  )
)

;; Record existence verification function
(define-private (record-exists-in-vault? (record-uuid uint))
  (is-some (map-get? quantum-medical-vault { record-uuid: record-uuid }))
)

;; Practitioner ownership validation
(define-private (verify-practitioner-ownership? (record-uuid uint) (practitioner-principal principal))
  (match (map-get? quantum-medical-vault { record-uuid: record-uuid })
    vault-entry (is-eq (get practitioner-principal vault-entry) practitioner-principal)
    false
  )
)

;; Data size retrieval utility
(define-private (get-record-data-size (record-uuid uint))
  (default-to u0
    (get data-size-bytes
      (map-get? quantum-medical-vault { record-uuid: record-uuid })
    )
  )
)

;; Medical record creation and registration function
(define-public (create-medical-record 
  (patient-code (string-ascii 64))
  (data-size-bytes uint)
  (medical-notes (string-ascii 128))
  (record-tags (list 10 (string-ascii 32)))
)
  (let
    (
      (new-record-uuid (+ (var-get total-medical-records) u1))
    )
    (asserts! (> (len patient-code) u0) ERR_INVALID_RECORD_FORMAT)
    (asserts! (< (len patient-code) u65) ERR_INVALID_RECORD_FORMAT)
    (asserts! (> data-size-bytes u0) ERR_PAYLOAD_EXCEEDS_LIMITS)
    (asserts! (< data-size-bytes u1000000000) ERR_PAYLOAD_EXCEEDS_LIMITS)
    (asserts! (> (len medical-notes) u0) ERR_INVALID_RECORD_FORMAT)
    (asserts! (< (len medical-notes) u129) ERR_INVALID_RECORD_FORMAT)
    (asserts! (validate-tag-collection record-tags) ERR_CLASSIFICATION_ERROR)

    (map-insert quantum-medical-vault
      { record-uuid: new-record-uuid }
      {
        patient-code: patient-code,
        practitioner-principal: tx-sender,
        data-size-bytes: data-size-bytes,
        creation-block: block-height,
        medical-notes: medical-notes,
        record-tags: record-tags
      }
    )

    (map-insert vault-access-matrix
      { record-uuid: new-record-uuid, accessor-principal: tx-sender }
      { has-access-rights: true }
    )

    (var-set total-medical-records new-record-uuid)
    (ok new-record-uuid)
  )
)

;; Practitioner reassignment functionality
(define-public (transfer-record-ownership (record-uuid uint) (new-practitioner-principal principal))
  (let
    (
      (vault-entry (unwrap! (map-get? quantum-medical-vault { record-uuid: record-uuid }) ERR_RECORD_NOT_FOUND))
    )
    (asserts! (record-exists-in-vault? record-uuid) ERR_RECORD_NOT_FOUND)
    (asserts! (is-eq (get practitioner-principal vault-entry) tx-sender) ERR_AUTHENTICATION_FAILURE)

    (map-set quantum-medical-vault
      { record-uuid: record-uuid }
      (merge vault-entry { practitioner-principal: new-practitioner-principal })
    )
    (ok true)
  )
)

;; Record classification tags retrieval
(define-public (fetch-record-tags (record-uuid uint))
  (let
    (
      (vault-entry (unwrap! (map-get? quantum-medical-vault { record-uuid: record-uuid }) ERR_RECORD_NOT_FOUND))
    )
    (ok (get record-tags vault-entry))
  )
)

;; Practitioner information lookup
(define-public (get-record-practitioner (record-uuid uint))
  (let
    (
      (vault-entry (unwrap! (map-get? quantum-medical-vault { record-uuid: record-uuid }) ERR_RECORD_NOT_FOUND))
    )
    (ok (get practitioner-principal vault-entry))
  )
)

;; Creation timestamp retrieval
(define-public (get-record-creation-block (record-uuid uint))
  (let
    (
      (vault-entry (unwrap! (map-get? quantum-medical-vault { record-uuid: record-uuid }) ERR_RECORD_NOT_FOUND))
    )
    (ok (get creation-block vault-entry))
  )
)

;; System-wide record count query
(define-public (get-total-records-count)
  (ok (var-get total-medical-records))
)

;; Record size information retrieval
(define-public (get-record-size-info (record-uuid uint))
  (let
    (
      (vault-entry (unwrap! (map-get? quantum-medical-vault { record-uuid: record-uuid }) ERR_RECORD_NOT_FOUND))
    )
    (ok (get data-size-bytes vault-entry))
  )
)

;; Medical notes extraction function
(define-public (extract-medical-notes (record-uuid uint))
  (let
    (
      (vault-entry (unwrap! (map-get? quantum-medical-vault { record-uuid: record-uuid }) ERR_RECORD_NOT_FOUND))
    )
    (ok (get medical-notes vault-entry))
  )
)

;; Access rights verification service
(define-public (check-access-permissions (record-uuid uint) (accessor-principal principal))
  (let
    (
      (access-entry (unwrap! (map-get? vault-access-matrix { record-uuid: record-uuid, accessor-principal: accessor-principal }) ERR_UNAUTHORIZED_ACCESS_ATTEMPT))
    )
    (ok (get has-access-rights access-entry))
  )
)

;; Comprehensive record metadata update function
(define-public (modify-record-metadata 
  (record-uuid uint)
  (updated-patient-code (string-ascii 64))
  (updated-data-size uint)
  (updated-medical-notes (string-ascii 128))
  (updated-record-tags (list 10 (string-ascii 32)))
)
  (let
    (
      (current-vault-entry (unwrap! (map-get? quantum-medical-vault { record-uuid: record-uuid }) ERR_RECORD_NOT_FOUND))
    )
    (asserts! (record-exists-in-vault? record-uuid) ERR_RECORD_NOT_FOUND)
    (asserts! (is-eq (get practitioner-principal current-vault-entry) tx-sender) ERR_AUTHENTICATION_FAILURE)
    (asserts! (> (len updated-patient-code) u0) ERR_INVALID_RECORD_FORMAT)
    (asserts! (< (len updated-patient-code) u65) ERR_INVALID_RECORD_FORMAT)
    (asserts! (> updated-data-size u0) ERR_PAYLOAD_EXCEEDS_LIMITS)
    (asserts! (< updated-data-size u1000000000) ERR_PAYLOAD_EXCEEDS_LIMITS)
    (asserts! (> (len updated-medical-notes) u0) ERR_INVALID_RECORD_FORMAT)
    (asserts! (< (len updated-medical-notes) u129) ERR_INVALID_RECORD_FORMAT)
    (asserts! (validate-tag-collection updated-record-tags) ERR_CLASSIFICATION_ERROR)

    (map-set quantum-medical-vault
      { record-uuid: record-uuid }
      (merge current-vault-entry { 
        patient-code: updated-patient-code, 
        data-size-bytes: updated-data-size, 
        medical-notes: updated-medical-notes, 
        record-tags: updated-record-tags 
      })
    )
    (ok true)
  )
)

