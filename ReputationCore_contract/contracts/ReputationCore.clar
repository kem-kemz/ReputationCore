;; title: ReputationCore
;; version: 1.0.0
;; summary: Cross-protocol reputation oracle for Stacks blockchain
;; description: Aggregates on-chain trustworthiness scores across all Stacks interactions
;;              with weighted scoring and historical performance tracking

;; ==================== TRAITS ====================

;; ==================== CONSTANTS ====================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-INITIALIZED (err u101))
(define-constant ERR-NOT-INITIALIZED (err u102))
(define-constant ERR-INVALID-WEIGHT (err u103))
(define-constant ERR-ORACLE-NOT-FOUND (err u104))
(define-constant ERR-USER-NOT-FOUND (err u105))
(define-constant ERR-INVALID-SCORE (err u106))
(define-constant ERR-ORACLE-ALREADY-EXISTS (err u107))
(define-constant ERR-SELF-ATTESTATION (err u108))
(define-constant ERR-COOLDOWN-ACTIVE (err u109))
(define-constant ERR-INVALID-DECAY-RATE (err u110))

;; Score boundaries (scores are in basis points: 0-10000 = 0-100%)
(define-constant MIN-SCORE u0)
(define-constant MAX-SCORE u10000)
(define-constant DEFAULT-SCORE u5000) ;; 50% default reputation

;; Weight boundaries (weights are in basis points)
(define-constant MIN-WEIGHT u0)
(define-constant MAX-WEIGHT u10000)
(define-constant DEFAULT-ORACLE-WEIGHT u1000) ;; 10% default weight

;; Time constants
(define-constant BLOCKS-PER-DAY u144) ;; ~10 min blocks
(define-constant ATTESTATION-COOLDOWN u144) ;; 1 day cooldown between attestations
(define-constant SCORE-DECAY-PERIOD u1008) ;; 7 days for decay calculation

;; ==================== DATA VARS ====================

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Initialization flag
(define-data-var initialized bool false)

;; Global parameters
(define-data-var decay-rate uint u100) ;; 1% decay per period (in basis points)
(define-data-var min-attestations-for-validity uint u3)
(define-data-var total-oracles uint u0)

;; ==================== DATA MAPS ====================

;; Registered oracle sources with their weights
(define-map oracles
    principal
    {
        weight: uint,
        name: (string-ascii 64),
        active: bool,
        total-attestations: uint,
        registered-at: uint
    }
)

;; User reputation profiles
(define-map user-reputation
    principal
    {
        aggregate-score: uint,
        total-attestations: uint,
        positive-attestations: uint,
        negative-attestations: uint,
        last-updated: uint,
        first-interaction: uint
    }
)

;; Individual attestations from oracles to users
(define-map attestations
    { oracle: principal, user: principal }
    {
        score: uint,
        timestamp: uint,
        context: (string-ascii 256)
    }
)

;; Historical score snapshots for trend analysis
(define-map score-history
    { user: principal, period: uint }
    {
        score: uint,
        attestation-count: uint
    }
)

;; Cooldown tracking for attestations
(define-map attestation-cooldowns
    { oracle: principal, user: principal }
    uint
)

;; Authorized admins (can add/remove oracles)
(define-map admins principal bool)

;; ==================== PRIVATE FUNCTIONS ====================

;; Check if caller is contract owner
(define-private (is-owner)
    (is-eq tx-sender (var-get contract-owner))
)

;; Check if caller is an admin
(define-private (is-admin (caller principal))
    (or (is-owner) (default-to false (map-get? admins caller)))
)

;; Check if oracle is registered and active
(define-private (is-valid-oracle (oracle principal))
    (match (map-get? oracles oracle)
        oracle-data (get active oracle-data)
        false
    )
)

;; Calculate weighted score contribution
(define-private (calculate-weighted-score (score uint) (weight uint))
    (/ (* score weight) MAX-WEIGHT)
)

;; Apply decay to a score based on time elapsed
(define-private (apply-decay (score uint) (last-updated uint))
    (let (
        (current-block stacks-block-height)
        (blocks-elapsed (- current-block last-updated))
        (periods-elapsed (/ blocks-elapsed SCORE-DECAY-PERIOD))
        (decay-amount (/ (* score (* periods-elapsed (var-get decay-rate))) MAX-SCORE))
    )
        (if (> decay-amount score)
            DEFAULT-SCORE
            (if (< (- score decay-amount) DEFAULT-SCORE)
                DEFAULT-SCORE
                (- score decay-amount)
            )
        )
    )
)

;; Get the current period number for historical tracking
(define-private (get-current-period)
    (/ stacks-block-height SCORE-DECAY-PERIOD)
)

;; ==================== PUBLIC FUNCTIONS ====================

;; Initialize the contract (can only be called once)
(define-public (initialize)
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (asserts! (not (var-get initialized)) ERR-ALREADY-INITIALIZED)
        (var-set initialized true)
        (map-set admins tx-sender true)
        (ok true)
    )
)

;; Transfer contract ownership
(define-public (transfer-ownership (new-owner principal))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (var-set contract-owner new-owner)
        (ok true)
    )
)

;; Add an admin
(define-public (add-admin (admin principal))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (map-set admins admin true)
        (ok true)
    )
)

;; Remove an admin
(define-public (remove-admin (admin principal))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (map-delete admins admin)
        (ok true)
    )
)

;; Register a new oracle source
(define-public (register-oracle (oracle principal) (name (string-ascii 64)) (weight uint))
    (begin
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? oracles oracle)) ERR-ORACLE-ALREADY-EXISTS)
        (asserts! (and (>= weight MIN-WEIGHT) (<= weight MAX-WEIGHT)) ERR-INVALID-WEIGHT)

        (map-set oracles oracle {
            weight: weight,
            name: name,
            active: true,
            total-attestations: u0,
            registered-at: stacks-block-height
        })
        (var-set total-oracles (+ (var-get total-oracles) u1))
        (ok true)
    )
)

;; Update oracle weight
(define-public (update-oracle-weight (oracle principal) (new-weight uint))
    (begin
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (and (>= new-weight MIN-WEIGHT) (<= new-weight MAX-WEIGHT)) ERR-INVALID-WEIGHT)

        (match (map-get? oracles oracle)
            oracle-data
            (begin
                (map-set oracles oracle (merge oracle-data { weight: new-weight }))
                (ok true)
            )
            ERR-ORACLE-NOT-FOUND
        )
    )
)

;; Deactivate an oracle
(define-public (deactivate-oracle (oracle principal))
    (begin
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)

        (match (map-get? oracles oracle)
            oracle-data
            (begin
                (map-set oracles oracle (merge oracle-data { active: false }))
                (ok true)
            )
            ERR-ORACLE-NOT-FOUND
        )
    )
)

;; Reactivate an oracle
(define-public (reactivate-oracle (oracle principal))
    (begin
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)

        (match (map-get? oracles oracle)
            oracle-data
            (begin
                (map-set oracles oracle (merge oracle-data { active: true }))
                (ok true)
            )
            ERR-ORACLE-NOT-FOUND
        )
    )
)

;; Submit an attestation for a user (called by registered oracles)
(define-public (submit-attestation (user principal) (score uint) (context (string-ascii 256)))
    (let (
        (oracle tx-sender)
        (cooldown-key { oracle: oracle, user: user })
        (last-attestation (default-to u0 (map-get? attestation-cooldowns cooldown-key)))
    )
        ;; Validations
        (asserts! (is-valid-oracle oracle) ERR-NOT-AUTHORIZED)
        (asserts! (not (is-eq oracle user)) ERR-SELF-ATTESTATION)
        (asserts! (and (>= score MIN-SCORE) (<= score MAX-SCORE)) ERR-INVALID-SCORE)
        (asserts! (>= stacks-block-height (+ last-attestation ATTESTATION-COOLDOWN)) ERR-COOLDOWN-ACTIVE)

        ;; Get oracle data
        (let (
            (oracle-data (unwrap! (map-get? oracles oracle) ERR-ORACLE-NOT-FOUND))
            (is-positive (> score DEFAULT-SCORE))
            (current-period (get-current-period))
        )
            ;; Update attestation record
            (map-set attestations
                { oracle: oracle, user: user }
                {
                    score: score,
                    timestamp: stacks-block-height,
                    context: context
                }
            )

            ;; Update cooldown
            (map-set attestation-cooldowns cooldown-key stacks-block-height)

            ;; Update oracle stats
            (map-set oracles oracle
                (merge oracle-data { total-attestations: (+ (get total-attestations oracle-data) u1) })
            )

            ;; Update user reputation
            (match (map-get? user-reputation user)
                existing-rep
                (let (
                    (new-total (+ (get total-attestations existing-rep) u1))
                    (new-positive (if is-positive
                        (+ (get positive-attestations existing-rep) u1)
                        (get positive-attestations existing-rep)))
                    (new-negative (if is-positive
                        (get negative-attestations existing-rep)
                        (+ (get negative-attestations existing-rep) u1)))
                    ;; Calculate new aggregate score (weighted average with oracle weight)
                    (old-weighted (calculate-weighted-score
                        (get aggregate-score existing-rep)
                        (- MAX-WEIGHT (get weight oracle-data))))
                    (new-weighted (calculate-weighted-score score (get weight oracle-data)))
                    (new-aggregate (+ old-weighted new-weighted))
                )
                    (map-set user-reputation user {
                        aggregate-score: new-aggregate,
                        total-attestations: new-total,
                        positive-attestations: new-positive,
                        negative-attestations: new-negative,
                        last-updated: stacks-block-height,
                        first-interaction: (get first-interaction existing-rep)
                    })
                    ;; Update history
                    (map-set score-history
                        { user: user, period: current-period }
                        { score: new-aggregate, attestation-count: new-total }
                    )
                )
                ;; First attestation for this user
                (begin
                    (map-set user-reputation user {
                        aggregate-score: score,
                        total-attestations: u1,
                        positive-attestations: (if is-positive u1 u0),
                        negative-attestations: (if is-positive u0 u1),
                        last-updated: stacks-block-height,
                        first-interaction: stacks-block-height
                    })
                    ;; Initialize history
                    (map-set score-history
                        { user: user, period: current-period }
                        { score: score, attestation-count: u1 }
                    )
                )
            )

            (ok true)
        )
    )
)

;; Update global decay rate (admin only)
(define-public (set-decay-rate (new-rate uint))
    (begin
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (<= new-rate u1000) ERR-INVALID-DECAY-RATE) ;; Max 10% decay
        (var-set decay-rate new-rate)
        (ok true)
    )
)

;; Update minimum attestations for validity
(define-public (set-min-attestations (min-count uint))
    (begin
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (var-set min-attestations-for-validity min-count)
        (ok true)
    )
)

;; ==================== READ-ONLY FUNCTIONS ====================

;; Get the current reputation score for a user (with decay applied)
(define-read-only (get-reputation (user principal))
    (match (map-get? user-reputation user)
        rep-data
        (ok {
            score: (apply-decay (get aggregate-score rep-data) (get last-updated rep-data)),
            raw-score: (get aggregate-score rep-data),
            total-attestations: (get total-attestations rep-data),
            positive-attestations: (get positive-attestations rep-data),
            negative-attestations: (get negative-attestations rep-data),
            last-updated: (get last-updated rep-data),
            first-interaction: (get first-interaction rep-data),
            is-valid: (>= (get total-attestations rep-data) (var-get min-attestations-for-validity))
        })
        ERR-USER-NOT-FOUND
    )
)

;; Get raw user reputation data without decay
(define-read-only (get-raw-reputation (user principal))
    (map-get? user-reputation user)
)

;; Get oracle information
(define-read-only (get-oracle (oracle principal))
    (map-get? oracles oracle)
)

;; Get a specific attestation
(define-read-only (get-attestation (oracle principal) (user principal))
    (map-get? attestations { oracle: oracle, user: user })
)

;; Get historical score for a specific period
(define-read-only (get-historical-score (user principal) (period uint))
    (map-get? score-history { user: user, period: period })
)

;; Check if an oracle can attest to a user (cooldown check)
(define-read-only (can-attest (oracle principal) (user principal))
    (let (
        (last-attestation (default-to u0 (map-get? attestation-cooldowns { oracle: oracle, user: user })))
    )
        (and
            (is-valid-oracle oracle)
            (not (is-eq oracle user))
            (>= stacks-block-height (+ last-attestation ATTESTATION-COOLDOWN))
        )
    )
)

;; Get the current period number
(define-read-only (get-period)
    (get-current-period)
)

;; Get contract parameters
(define-read-only (get-parameters)
    {
        decay-rate: (var-get decay-rate),
        min-attestations: (var-get min-attestations-for-validity),
        total-oracles: (var-get total-oracles),
        attestation-cooldown: ATTESTATION-COOLDOWN,
        score-decay-period: SCORE-DECAY-PERIOD,
        initialized: (var-get initialized)
    }
)

;; Get contract owner
(define-read-only (get-owner)
    (var-get contract-owner)
)

;; Check if address is admin
(define-read-only (is-admin-check (address principal))
    (is-admin address)
)

;; Calculate a reputation tier based on score
(define-read-only (get-reputation-tier (user principal))
    (match (map-get? user-reputation user)
        rep-data
        (let (
            (score (apply-decay (get aggregate-score rep-data) (get last-updated rep-data)))
        )
            (ok (if (>= score u9000)
                { tier: u5, name: "Exceptional" }
                (if (>= score u7500)
                    { tier: u4, name: "Trusted" }
                    (if (>= score u5000)
                        { tier: u3, name: "Neutral" }
                        (if (>= score u2500)
                            { tier: u2, name: "Questionable" }
                            { tier: u1, name: "Untrusted" }
                        )
                    )
                )
            ))
        )
        ERR-USER-NOT-FOUND
    )
)

;; Get time until an oracle can attest to a user again
(define-read-only (get-cooldown-remaining (oracle principal) (user principal))
    (let (
        (last-attestation (default-to u0 (map-get? attestation-cooldowns { oracle: oracle, user: user })))
        (cooldown-end (+ last-attestation ATTESTATION-COOLDOWN))
    )
        (if (>= stacks-block-height cooldown-end)
            u0
            (- cooldown-end stacks-block-height)
        )
    )
)
