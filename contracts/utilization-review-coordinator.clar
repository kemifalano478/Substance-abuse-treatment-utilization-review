;; utilization-review-coordinator
;; Assess treatment necessity, coordinate insurance approvals, monitor care appropriateness,
;; track patient progress, and ensure quality standards

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-data (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-not-authorized (err u105))
(define-constant err-invalid-status (err u106))

;; Care level constants
(define-constant level-outpatient u1)
(define-constant level-intensive-outpatient u2)
(define-constant level-partial-hospitalization u3)
(define-constant level-residential u4)
(define-constant level-inpatient u5)

;; Authorization status constants
(define-constant status-pending u0)
(define-constant status-approved u1)
(define-constant status-denied u2)
(define-constant status-under-review u3)
(define-constant status-expired u4)
(define-constant status-renewed u5)

;; Treatment status constants
(define-constant treatment-active u1)
(define-constant treatment-completed u2)
(define-constant treatment-discontinued u3)
(define-constant treatment-on-hold u4)

;; Data Variables
(define-data-var patient-counter uint u0)
(define-data-var authorization-counter uint u0)
(define-data-var assessment-counter uint u0)
(define-data-var progress-note-counter uint u0)
(define-data-var quality-audit-counter uint u0)

;; Data Maps
(define-map patients
    uint
    {
        patient-hash: (buff 32),
        enrolled-date: uint,
        primary-diagnosis: (string-ascii 100),
        current-care-level: uint,
        treatment-status: uint,
        treating-facility: principal,
        insurance-provider: principal,
        active: bool
    }
)

(define-map treatment-authorizations
    uint
    {
        patient-id: uint,
        requested-care-level: uint,
        requested-days: uint,
        justification: (string-ascii 500),
        clinical-criteria-met: (list 10 (string-ascii 100)),
        requesting-provider: principal,
        reviewing-coordinator: (optional principal),
        authorization-status: uint,
        approved-days: (optional uint),
        approval-date: (optional uint),
        expiration-date: (optional uint),
        denial-reason: (optional (string-ascii 500)),
        submission-date: uint
    }
)

(define-map necessity-assessments
    uint
    {
        patient-id: uint,
        authorization-id: uint,
        assessment-date: uint,
        assessor: principal,
        care-level-appropriate: bool,
        clinical-indicators: (list 10 (string-ascii 100)),
        risk-factors: (list 5 (string-ascii 100)),
        recommended-care-level: uint,
        assessment-notes: (string-ascii 500),
        meet-criteria: bool
    }
)

(define-map progress-tracking
    uint
    {
        patient-id: uint,
        authorization-id: uint,
        tracking-date: uint,
        recorded-by: principal,
        days-in-treatment: uint,
        milestones-achieved: (list 10 (string-ascii 100)),
        clinical-improvement: bool,
        continued-care-needed: bool,
        step-down-recommended: bool,
        notes: (string-ascii 500)
    }
)

(define-map quality-standards
    uint
    {
        patient-id: uint,
        authorization-id: uint,
        audit-date: uint,
        auditor: principal,
        documentation-complete: bool,
        criteria-adherence: bool,
        treatment-plan-followed: bool,
        outcomes-documented: bool,
        compliance-score: uint,
        findings: (string-ascii 500)
    }
)

(define-map authorized-coordinators
    principal
    {
        name: (string-ascii 100),
        role: (string-ascii 50),
        organization: (string-ascii 100),
        authorized: bool,
        specialization: (string-ascii 100)
    }
)

(define-map insurance-providers
    principal
    {
        provider-name: (string-ascii 100),
        active: bool,
        authorization-required: bool,
        max-days-per-auth: uint
    }
)

(define-map treatment-facilities
    principal
    {
        facility-name: (string-ascii 100),
        care-levels-offered: (list 5 uint),
        licensed: bool,
        accredited: bool,
        active: bool
    }
)

;; Authorization Functions
(define-private (is-contract-owner)
    (is-eq tx-sender contract-owner)
)

(define-private (is-authorized-coordinator)
    (match (map-get? authorized-coordinators tx-sender)
        coordinator (get authorized coordinator)
        false
    )
)

(define-private (is-facility)
    (match (map-get? treatment-facilities tx-sender)
        facility (get active facility)
        false
    )
)

(define-private (is-insurance-provider)
    (match (map-get? insurance-providers tx-sender)
        provider (get active provider)
        false
    )
)

;; Public Functions

;; Register coordinator
(define-public (register-coordinator (coordinator-address principal)
                                    (name (string-ascii 100))
                                    (role (string-ascii 50))
                                    (organization (string-ascii 100))
                                    (specialization (string-ascii 100)))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (map-set authorized-coordinators coordinator-address
            {
                name: name,
                role: role,
                organization: organization,
                authorized: true,
                specialization: specialization
            }
        )
        (ok true)
    )
)

;; Register insurance provider
(define-public (register-insurance-provider (provider-address principal)
                                          (provider-name (string-ascii 100))
                                          (authorization-required bool)
                                          (max-days-per-auth uint))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (map-set insurance-providers provider-address
            {
                provider-name: provider-name,
                active: true,
                authorization-required: authorization-required,
                max-days-per-auth: max-days-per-auth
            }
        )
        (ok true)
    )
)

;; Register treatment facility
(define-public (register-facility (facility-address principal)
                                 (facility-name (string-ascii 100))
                                 (care-levels-offered (list 5 uint))
                                 (licensed bool)
                                 (accredited bool))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (map-set treatment-facilities facility-address
            {
                facility-name: facility-name,
                care-levels-offered: care-levels-offered,
                licensed: licensed,
                accredited: accredited,
                active: true
            }
        )
        (ok true)
    )
)

;; Enroll patient
(define-public (enroll-patient (patient-hash (buff 32))
                              (primary-diagnosis (string-ascii 100))
                              (initial-care-level uint)
                              (insurance-provider principal))
    (let
        (
            (patient-id (+ (var-get patient-counter) u1))
        )
        (asserts! (is-facility) err-unauthorized)
        (asserts! (<= initial-care-level level-inpatient) err-invalid-data)
        (map-set patients patient-id
            {
                patient-hash: patient-hash,
                enrolled-date: stacks-block-height,
                primary-diagnosis: primary-diagnosis,
                current-care-level: initial-care-level,
                treatment-status: treatment-active,
                treating-facility: tx-sender,
                insurance-provider: insurance-provider,
                active: true
            }
        )
        (var-set patient-counter patient-id)
        (ok patient-id)
    )
)

;; Submit authorization request
(define-public (submit-authorization (patient-id uint)
                                   (requested-care-level uint)
                                   (requested-days uint)
                                   (justification (string-ascii 500))
                                   (clinical-criteria (list 10 (string-ascii 100))))
    (let
        (
            (auth-id (+ (var-get authorization-counter) u1))
            (patient (unwrap! (map-get? patients patient-id) err-not-found))
        )
        (asserts! (is-facility) err-unauthorized)
        (asserts! (<= requested-care-level level-inpatient) err-invalid-data)
        (asserts! (> requested-days u0) err-invalid-data)
        (map-set treatment-authorizations auth-id
            {
                patient-id: patient-id,
                requested-care-level: requested-care-level,
                requested-days: requested-days,
                justification: justification,
                clinical-criteria-met: clinical-criteria,
                requesting-provider: tx-sender,
                reviewing-coordinator: none,
                authorization-status: status-pending,
                approved-days: none,
                approval-date: none,
                expiration-date: none,
                denial-reason: none,
                submission-date: stacks-block-height
            }
        )
        (var-set authorization-counter auth-id)
        (ok auth-id)
    )
)

;; Conduct necessity assessment
(define-public (conduct-assessment (patient-id uint)
                                 (authorization-id uint)
                                 (care-level-appropriate bool)
                                 (clinical-indicators (list 10 (string-ascii 100)))
                                 (risk-factors (list 5 (string-ascii 100)))
                                 (recommended-care-level uint)
                                 (assessment-notes (string-ascii 500))
                                 (meet-criteria bool))
    (let
        (
            (assessment-id (+ (var-get assessment-counter) u1))
            (patient (unwrap! (map-get? patients patient-id) err-not-found))
            (authorization (unwrap! (map-get? treatment-authorizations authorization-id) err-not-found))
        )
        (asserts! (is-authorized-coordinator) err-unauthorized)
        (map-set necessity-assessments assessment-id
            {
                patient-id: patient-id,
                authorization-id: authorization-id,
                assessment-date: stacks-block-height,
                assessor: tx-sender,
                care-level-appropriate: care-level-appropriate,
                clinical-indicators: clinical-indicators,
                risk-factors: risk-factors,
                recommended-care-level: recommended-care-level,
                assessment-notes: assessment-notes,
                meet-criteria: meet-criteria
            }
        )
        (var-set assessment-counter assessment-id)
        (ok assessment-id)
    )
)

;; Approve authorization
(define-public (approve-authorization (authorization-id uint)
                                    (approved-days uint)
                                    (validity-period uint))
    (let
        (
            (authorization (unwrap! (map-get? treatment-authorizations authorization-id) err-not-found))
            (expiration (+ stacks-block-height validity-period))
        )
        (asserts! (or (is-authorized-coordinator) (is-insurance-provider)) err-unauthorized)
        (asserts! (is-eq (get authorization-status authorization) status-pending) err-invalid-status)
        (map-set treatment-authorizations authorization-id
            (merge authorization {
                authorization-status: status-approved,
                approved-days: (some approved-days),
                approval-date: (some stacks-block-height),
                expiration-date: (some expiration),
                reviewing-coordinator: (some tx-sender)
            })
        )
        (ok true)
    )
)

;; Deny authorization
(define-public (deny-authorization (authorization-id uint)
                                 (denial-reason (string-ascii 500)))
    (let
        (
            (authorization (unwrap! (map-get? treatment-authorizations authorization-id) err-not-found))
        )
        (asserts! (or (is-authorized-coordinator) (is-insurance-provider)) err-unauthorized)
        (asserts! (is-eq (get authorization-status authorization) status-pending) err-invalid-status)
        (map-set treatment-authorizations authorization-id
            (merge authorization {
                authorization-status: status-denied,
                denial-reason: (some denial-reason),
                reviewing-coordinator: (some tx-sender)
            })
        )
        (ok true)
    )
)

;; Track patient progress
(define-public (record-progress (patient-id uint)
                               (authorization-id uint)
                               (days-in-treatment uint)
                               (milestones (list 10 (string-ascii 100)))
                               (clinical-improvement bool)
                               (continued-care-needed bool)
                               (step-down-recommended bool)
                               (notes (string-ascii 500)))
    (let
        (
            (progress-id (+ (var-get progress-note-counter) u1))
            (patient (unwrap! (map-get? patients patient-id) err-not-found))
        )
        (asserts! (is-facility) err-unauthorized)
        (map-set progress-tracking progress-id
            {
                patient-id: patient-id,
                authorization-id: authorization-id,
                tracking-date: stacks-block-height,
                recorded-by: tx-sender,
                days-in-treatment: days-in-treatment,
                milestones-achieved: milestones,
                clinical-improvement: clinical-improvement,
                continued-care-needed: continued-care-needed,
                step-down-recommended: step-down-recommended,
                notes: notes
            }
        )
        (var-set progress-note-counter progress-id)
        (ok progress-id)
    )
)

;; Update care level
(define-public (update-care-level (patient-id uint) (new-care-level uint))
    (let
        (
            (patient (unwrap! (map-get? patients patient-id) err-not-found))
        )
        (asserts! (is-facility) err-unauthorized)
        (asserts! (<= new-care-level level-inpatient) err-invalid-data)
        (map-set patients patient-id
            (merge patient { current-care-level: new-care-level })
        )
        (ok true)
    )
)

;; Conduct quality audit
(define-public (conduct-quality-audit (patient-id uint)
                                     (authorization-id uint)
                                     (documentation-complete bool)
                                     (criteria-adherence bool)
                                     (treatment-plan-followed bool)
                                     (outcomes-documented bool)
                                     (compliance-score uint)
                                     (findings (string-ascii 500)))
    (let
        (
            (audit-id (+ (var-get quality-audit-counter) u1))
            (patient (unwrap! (map-get? patients patient-id) err-not-found))
        )
        (asserts! (is-authorized-coordinator) err-unauthorized)
        (asserts! (<= compliance-score u100) err-invalid-data)
        (map-set quality-standards audit-id
            {
                patient-id: patient-id,
                authorization-id: authorization-id,
                audit-date: stacks-block-height,
                auditor: tx-sender,
                documentation-complete: documentation-complete,
                criteria-adherence: criteria-adherence,
                treatment-plan-followed: treatment-plan-followed,
                outcomes-documented: outcomes-documented,
                compliance-score: compliance-score,
                findings: findings
            }
        )
        (var-set quality-audit-counter audit-id)
        (ok audit-id)
    )
)

;; Update treatment status
(define-public (update-treatment-status (patient-id uint) (new-status uint))
    (let
        (
            (patient (unwrap! (map-get? patients patient-id) err-not-found))
        )
        (asserts! (is-facility) err-unauthorized)
        (asserts! (<= new-status treatment-on-hold) err-invalid-data)
        (map-set patients patient-id
            (merge patient { treatment-status: new-status })
        )
        (ok true)
    )
)

;; Request authorization renewal
(define-public (request-renewal (patient-id uint)
                               (previous-auth-id uint)
                               (additional-days uint)
                               (continuation-justification (string-ascii 500))
                               (updated-criteria (list 10 (string-ascii 100))))
    (let
        (
            (new-auth-id (+ (var-get authorization-counter) u1))
            (patient (unwrap! (map-get? patients patient-id) err-not-found))
            (previous-auth (unwrap! (map-get? treatment-authorizations previous-auth-id) err-not-found))
        )
        (asserts! (is-facility) err-unauthorized)
        (map-set treatment-authorizations new-auth-id
            {
                patient-id: patient-id,
                requested-care-level: (get current-care-level patient),
                requested-days: additional-days,
                justification: continuation-justification,
                clinical-criteria-met: updated-criteria,
                requesting-provider: tx-sender,
                reviewing-coordinator: none,
                authorization-status: status-pending,
                approved-days: none,
                approval-date: none,
                expiration-date: none,
                denial-reason: none,
                submission-date: stacks-block-height
            }
        )
        (var-set authorization-counter new-auth-id)
        (ok new-auth-id)
    )
)

;; Read-only Functions

(define-read-only (get-patient (patient-id uint))
    (ok (map-get? patients patient-id))
)

(define-read-only (get-authorization (authorization-id uint))
    (ok (map-get? treatment-authorizations authorization-id))
)

(define-read-only (get-assessment (assessment-id uint))
    (ok (map-get? necessity-assessments assessment-id))
)

(define-read-only (get-progress-note (progress-id uint))
    (ok (map-get? progress-tracking progress-id))
)

(define-read-only (get-quality-audit (audit-id uint))
    (ok (map-get? quality-standards audit-id))
)

(define-read-only (get-coordinator-info (coordinator-address principal))
    (ok (map-get? authorized-coordinators coordinator-address))
)

(define-read-only (get-insurance-provider-info (provider-address principal))
    (ok (map-get? insurance-providers provider-address))
)

(define-read-only (get-facility-info (facility-address principal))
    (ok (map-get? treatment-facilities facility-address))
)

(define-read-only (get-patient-counter)
    (ok (var-get patient-counter))
)

(define-read-only (get-authorization-counter)
    (ok (var-get authorization-counter))
)

(define-read-only (get-assessment-counter)
    (ok (var-get assessment-counter))
)

(define-read-only (get-progress-note-counter)
    (ok (var-get progress-note-counter))
)

(define-read-only (get-quality-audit-counter)
    (ok (var-get quality-audit-counter))
)

(define-read-only (get-contract-owner)
    (ok contract-owner)
)
