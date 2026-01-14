;; title: VibeTrade
;; version: 1.0.0
;; summary: Social sentiment oracle for tradeable synthetic instruments
;; description: Converts real-time sentiment data into tradeable synthetic instruments
;;              reflecting market-moving social signals on the Stacks blockchain

;; =============================================
;; TRAITS
;; =============================================

;; =============================================
;; TOKEN DEFINITIONS
;; =============================================

;; Sentiment token representing positions in sentiment instruments
(define-fungible-token vibe-token)

;; =============================================
;; CONSTANTS
;; =============================================

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ORACLE-NOT-FOUND (err u101))
(define-constant ERR-INVALID-SENTIMENT (err u102))
(define-constant ERR-INSTRUMENT-NOT-FOUND (err u103))
(define-constant ERR-INSUFFICIENT-BALANCE (err u104))
(define-constant ERR-POSITION-NOT-FOUND (err u105))
(define-constant ERR-INSTRUMENT-EXPIRED (err u106))
(define-constant ERR-INVALID-AMOUNT (err u107))
(define-constant ERR-ORACLE-EXISTS (err u108))
(define-constant ERR-INSTRUMENT-EXISTS (err u109))
(define-constant ERR-SETTLEMENT-NOT-READY (err u110))
(define-constant ERR-ALREADY-SETTLED (err u111))

;; Sentiment bounds (0-1000 representing 0.0 to 100.0%)
(define-constant MIN-SENTIMENT u0)
(define-constant MAX-SENTIMENT u1000)

;; Position types
(define-constant POSITION-LONG u1)
(define-constant POSITION-SHORT u2)

;; =============================================
;; DATA VARIABLES
;; =============================================

;; Oracle counter for unique IDs
(define-data-var oracle-nonce uint u0)

;; Instrument counter for unique IDs
(define-data-var instrument-nonce uint u0)

;; Protocol fee (basis points, e.g., 100 = 1%)
(define-data-var protocol-fee uint u100)

;; Protocol treasury
(define-data-var treasury-balance uint u0)

;; =============================================
;; DATA MAPS
;; =============================================

;; Authorized oracles that can submit sentiment data
(define-map oracles
    { oracle-id: uint }
    {
        name: (string-ascii 64),
        owner: principal,
        is-active: bool,
        total-submissions: uint,
        created-at: uint
    }
)

;; Sentiment data submissions from oracles
(define-map sentiment-data
    { oracle-id: uint, symbol: (string-ascii 16) }
    {
        sentiment-score: uint,
        volume: uint,
        mentions: uint,
        last-updated: uint,
        update-count: uint
    }
)

;; Synthetic instruments representing tradeable sentiment positions
(define-map instruments
    { instrument-id: uint }
    {
        symbol: (string-ascii 16),
        oracle-id: uint,
        strike-sentiment: uint,
        expiry-block: uint,
        total-long: uint,
        total-short: uint,
        is-settled: bool,
        settlement-price: uint,
        created-at: uint
    }
)

;; User positions in instruments
(define-map positions
    { instrument-id: uint, user: principal }
    {
        long-amount: uint,
        short-amount: uint,
        entry-sentiment: uint,
        last-modified: uint
    }
)

;; Oracle authorization mapping
(define-map oracle-principals
    { principal: principal }
    { oracle-id: uint }
)

;; =============================================
;; PRIVATE FUNCTIONS
;; =============================================

;; Check if caller is contract owner
(define-private (is-contract-owner)
    (is-eq tx-sender CONTRACT-OWNER)
)

;; Check if principal is authorized oracle
(define-private (is-authorized-oracle (caller principal))
    (match (map-get? oracle-principals { principal: caller })
        oracle-data true
        false
    )
)

;; Get oracle ID for principal
(define-private (get-oracle-id-for-principal (caller principal))
    (match (map-get? oracle-principals { principal: caller })
        oracle-data (some (get oracle-id oracle-data))
        none
    )
)

;; Calculate position value based on sentiment change
(define-private (calculate-position-value (amount uint) (entry-sentiment uint) (current-sentiment uint) (is-long bool))
    (if is-long
        ;; Long position profits when sentiment increases
        (if (> current-sentiment entry-sentiment)
            (+ amount (/ (* amount (- current-sentiment entry-sentiment)) u1000))
            (- amount (/ (* amount (- entry-sentiment current-sentiment)) u1000))
        )
        ;; Short position profits when sentiment decreases
        (if (< current-sentiment entry-sentiment)
            (+ amount (/ (* amount (- entry-sentiment current-sentiment)) u1000))
            (- amount (/ (* amount (- current-sentiment entry-sentiment)) u1000))
        )
    )
)

;; Calculate protocol fee
(define-private (calculate-fee (amount uint))
    (/ (* amount (var-get protocol-fee)) u10000)
)

;; =============================================
;; PUBLIC FUNCTIONS - ORACLE MANAGEMENT
;; =============================================

;; Register a new oracle (owner only)
(define-public (register-oracle (name (string-ascii 64)) (oracle-owner principal))
    (let
        (
            (new-oracle-id (+ (var-get oracle-nonce) u1))
        )
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? oracle-principals { principal: oracle-owner })) ERR-ORACLE-EXISTS)

        (map-set oracles
            { oracle-id: new-oracle-id }
            {
                name: name,
                owner: oracle-owner,
                is-active: true,
                total-submissions: u0,
                created-at: stacks-block-height
            }
        )

        (map-set oracle-principals
            { principal: oracle-owner }
            { oracle-id: new-oracle-id }
        )

        (var-set oracle-nonce new-oracle-id)
        (ok new-oracle-id)
    )
)

;; Deactivate an oracle (owner only)
(define-public (deactivate-oracle (oracle-id uint))
    (let
        (
            (oracle (unwrap! (map-get? oracles { oracle-id: oracle-id }) ERR-ORACLE-NOT-FOUND))
        )
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)

        (map-set oracles
            { oracle-id: oracle-id }
            (merge oracle { is-active: false })
        )
        (ok true)
    )
)

;; =============================================
;; PUBLIC FUNCTIONS - SENTIMENT DATA
;; =============================================

;; Submit sentiment data (authorized oracles only)
(define-public (submit-sentiment
    (symbol (string-ascii 16))
    (sentiment-score uint)
    (volume uint)
    (mentions uint))
    (let
        (
            (oracle-id-opt (get-oracle-id-for-principal tx-sender))
            (oracle-id (unwrap! oracle-id-opt ERR-NOT-AUTHORIZED))
            (oracle (unwrap! (map-get? oracles { oracle-id: oracle-id }) ERR-ORACLE-NOT-FOUND))
            (existing-data (map-get? sentiment-data { oracle-id: oracle-id, symbol: symbol }))
        )
        (asserts! (get is-active oracle) ERR-NOT-AUTHORIZED)
        (asserts! (and (>= sentiment-score MIN-SENTIMENT) (<= sentiment-score MAX-SENTIMENT)) ERR-INVALID-SENTIMENT)

        (map-set sentiment-data
            { oracle-id: oracle-id, symbol: symbol }
            {
                sentiment-score: sentiment-score,
                volume: volume,
                mentions: mentions,
                last-updated: stacks-block-height,
                update-count: (+ (default-to u0 (match existing-data data (some (get update-count data)) none)) u1)
            }
        )

        ;; Update oracle submission count
        (map-set oracles
            { oracle-id: oracle-id }
            (merge oracle { total-submissions: (+ (get total-submissions oracle) u1) })
        )

        (ok true)
    )
)

;; =============================================
;; PUBLIC FUNCTIONS - INSTRUMENT MANAGEMENT
;; =============================================

;; Create a new synthetic instrument (owner only)
(define-public (create-instrument
    (symbol (string-ascii 16))
    (oracle-id uint)
    (strike-sentiment uint)
    (duration-blocks uint))
    (let
        (
            (new-instrument-id (+ (var-get instrument-nonce) u1))
            (oracle (unwrap! (map-get? oracles { oracle-id: oracle-id }) ERR-ORACLE-NOT-FOUND))
        )
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active oracle) ERR-ORACLE-NOT-FOUND)
        (asserts! (and (>= strike-sentiment MIN-SENTIMENT) (<= strike-sentiment MAX-SENTIMENT)) ERR-INVALID-SENTIMENT)

        (map-set instruments
            { instrument-id: new-instrument-id }
            {
                symbol: symbol,
                oracle-id: oracle-id,
                strike-sentiment: strike-sentiment,
                expiry-block: (+ stacks-block-height duration-blocks),
                total-long: u0,
                total-short: u0,
                is-settled: false,
                settlement-price: u0,
                created-at: stacks-block-height
            }
        )

        (var-set instrument-nonce new-instrument-id)
        (ok new-instrument-id)
    )
)

;; =============================================
;; PUBLIC FUNCTIONS - TRADING
;; =============================================

;; Open or increase a long position
(define-public (open-long (instrument-id uint) (amount uint))
    (let
        (
            (instrument (unwrap! (map-get? instruments { instrument-id: instrument-id }) ERR-INSTRUMENT-NOT-FOUND))
            (current-position (default-to
                { long-amount: u0, short-amount: u0, entry-sentiment: u0, last-modified: u0 }
                (map-get? positions { instrument-id: instrument-id, user: tx-sender })
            ))
            (fee (calculate-fee amount))
            (net-amount (- amount fee))
            (sentiment-data-opt (map-get? sentiment-data { oracle-id: (get oracle-id instrument), symbol: (get symbol instrument) }))
            (current-sentiment (default-to (get strike-sentiment instrument)
                (match sentiment-data-opt data (some (get sentiment-score data)) none)))
        )
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (< stacks-block-height (get expiry-block instrument)) ERR-INSTRUMENT-EXPIRED)
        (asserts! (not (get is-settled instrument)) ERR-ALREADY-SETTLED)

        ;; Mint vibe tokens for the position
        (try! (ft-mint? vibe-token net-amount tx-sender))

        ;; Update position
        (map-set positions
            { instrument-id: instrument-id, user: tx-sender }
            {
                long-amount: (+ (get long-amount current-position) net-amount),
                short-amount: (get short-amount current-position),
                entry-sentiment: (if (is-eq (get long-amount current-position) u0)
                    current-sentiment
                    (/ (+ (* (get entry-sentiment current-position) (get long-amount current-position))
                          (* current-sentiment net-amount))
                       (+ (get long-amount current-position) net-amount))
                ),
                last-modified: stacks-block-height
            }
        )

        ;; Update instrument totals
        (map-set instruments
            { instrument-id: instrument-id }
            (merge instrument { total-long: (+ (get total-long instrument) net-amount) })
        )

        ;; Add fee to treasury
        (var-set treasury-balance (+ (var-get treasury-balance) fee))

        (ok net-amount)
    )
)

;; Open or increase a short position
(define-public (open-short (instrument-id uint) (amount uint))
    (let
        (
            (instrument (unwrap! (map-get? instruments { instrument-id: instrument-id }) ERR-INSTRUMENT-NOT-FOUND))
            (current-position (default-to
                { long-amount: u0, short-amount: u0, entry-sentiment: u0, last-modified: u0 }
                (map-get? positions { instrument-id: instrument-id, user: tx-sender })
            ))
            (fee (calculate-fee amount))
            (net-amount (- amount fee))
            (sentiment-data-opt (map-get? sentiment-data { oracle-id: (get oracle-id instrument), symbol: (get symbol instrument) }))
            (current-sentiment (default-to (get strike-sentiment instrument)
                (match sentiment-data-opt data (some (get sentiment-score data)) none)))
        )
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (< stacks-block-height (get expiry-block instrument)) ERR-INSTRUMENT-EXPIRED)
        (asserts! (not (get is-settled instrument)) ERR-ALREADY-SETTLED)

        ;; Mint vibe tokens for the position
        (try! (ft-mint? vibe-token net-amount tx-sender))

        ;; Update position
        (map-set positions
            { instrument-id: instrument-id, user: tx-sender }
            {
                long-amount: (get long-amount current-position),
                short-amount: (+ (get short-amount current-position) net-amount),
                entry-sentiment: (if (is-eq (get short-amount current-position) u0)
                    current-sentiment
                    (/ (+ (* (get entry-sentiment current-position) (get short-amount current-position))
                          (* current-sentiment net-amount))
                       (+ (get short-amount current-position) net-amount))
                ),
                last-modified: stacks-block-height
            }
        )

        ;; Update instrument totals
        (map-set instruments
            { instrument-id: instrument-id }
            (merge instrument { total-short: (+ (get total-short instrument) net-amount) })
        )

        ;; Add fee to treasury
        (var-set treasury-balance (+ (var-get treasury-balance) fee))

        (ok net-amount)
    )
)

;; Close a position and claim settlement
(define-public (close-position (instrument-id uint))
    (let
        (
            (instrument (unwrap! (map-get? instruments { instrument-id: instrument-id }) ERR-INSTRUMENT-NOT-FOUND))
            (position (unwrap! (map-get? positions { instrument-id: instrument-id, user: tx-sender }) ERR-POSITION-NOT-FOUND))
            (sentiment-data-opt (map-get? sentiment-data { oracle-id: (get oracle-id instrument), symbol: (get symbol instrument) }))
            (current-sentiment (default-to (get strike-sentiment instrument)
                (match sentiment-data-opt data (some (get sentiment-score data)) none)))
            (long-value (calculate-position-value (get long-amount position) (get entry-sentiment position) current-sentiment true))
            (short-value (calculate-position-value (get short-amount position) (get entry-sentiment position) current-sentiment false))
            (total-tokens (+ (get long-amount position) (get short-amount position)))
        )
        (asserts! (or (> (get long-amount position) u0) (> (get short-amount position) u0)) ERR-POSITION-NOT-FOUND)

        ;; Burn the position tokens
        (try! (ft-burn? vibe-token total-tokens tx-sender))

        ;; Clear position
        (map-delete positions { instrument-id: instrument-id, user: tx-sender })

        ;; Update instrument totals
        (map-set instruments
            { instrument-id: instrument-id }
            (merge instrument {
                total-long: (- (get total-long instrument) (get long-amount position)),
                total-short: (- (get total-short instrument) (get short-amount position))
            })
        )

        (ok { long-pnl: long-value, short-pnl: short-value, sentiment: current-sentiment })
    )
)

;; Settle an expired instrument (anyone can call after expiry)
(define-public (settle-instrument (instrument-id uint))
    (let
        (
            (instrument (unwrap! (map-get? instruments { instrument-id: instrument-id }) ERR-INSTRUMENT-NOT-FOUND))
            (sentiment-data-opt (map-get? sentiment-data { oracle-id: (get oracle-id instrument), symbol: (get symbol instrument) }))
            (final-sentiment (default-to (get strike-sentiment instrument)
                (match sentiment-data-opt data (some (get sentiment-score data)) none)))
        )
        (asserts! (>= stacks-block-height (get expiry-block instrument)) ERR-SETTLEMENT-NOT-READY)
        (asserts! (not (get is-settled instrument)) ERR-ALREADY-SETTLED)

        (map-set instruments
            { instrument-id: instrument-id }
            (merge instrument {
                is-settled: true,
                settlement-price: final-sentiment
            })
        )

        (ok { instrument-id: instrument-id, settlement-sentiment: final-sentiment })
    )
)

;; =============================================
;; PUBLIC FUNCTIONS - ADMIN
;; =============================================

;; Update protocol fee (owner only)
(define-public (set-protocol-fee (new-fee uint))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (<= new-fee u1000) ERR-INVALID-AMOUNT) ;; Max 10%
        (var-set protocol-fee new-fee)
        (ok new-fee)
    )
)

;; Withdraw treasury funds (owner only)
(define-public (withdraw-treasury (amount uint))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (<= amount (var-get treasury-balance)) ERR-INSUFFICIENT-BALANCE)
        (var-set treasury-balance (- (var-get treasury-balance) amount))
        (ok amount)
    )
)

;; =============================================
;; READ-ONLY FUNCTIONS
;; =============================================

;; Get oracle information
(define-read-only (get-oracle (oracle-id uint))
    (map-get? oracles { oracle-id: oracle-id })
)

;; Get sentiment data for a symbol from an oracle
(define-read-only (get-sentiment (oracle-id uint) (symbol (string-ascii 16)))
    (map-get? sentiment-data { oracle-id: oracle-id, symbol: symbol })
)

;; Get instrument information
(define-read-only (get-instrument (instrument-id uint))
    (map-get? instruments { instrument-id: instrument-id })
)

;; Get user position in an instrument
(define-read-only (get-position (instrument-id uint) (user principal))
    (map-get? positions { instrument-id: instrument-id, user: user })
)

;; Get current oracle nonce
(define-read-only (get-oracle-count)
    (var-get oracle-nonce)
)

;; Get current instrument nonce
(define-read-only (get-instrument-count)
    (var-get instrument-nonce)
)

;; Get protocol fee
(define-read-only (get-protocol-fee)
    (var-get protocol-fee)
)

;; Get treasury balance
(define-read-only (get-treasury-balance)
    (var-get treasury-balance)
)

;; Get vibe token balance
(define-read-only (get-vibe-balance (account principal))
    (ft-get-balance vibe-token account)
)

;; Calculate unrealized PnL for a position
(define-read-only (get-position-pnl (instrument-id uint) (user principal))
    (let
        (
            (instrument-opt (map-get? instruments { instrument-id: instrument-id }))
            (position-opt (map-get? positions { instrument-id: instrument-id, user: user }))
        )
        (match instrument-opt
            instrument
            (match position-opt
                position
                (let
                    (
                        (sentiment-data-opt (map-get? sentiment-data { oracle-id: (get oracle-id instrument), symbol: (get symbol instrument) }))
                        (current-sentiment (default-to (get strike-sentiment instrument)
                            (match sentiment-data-opt data (some (get sentiment-score data)) none)))
                        (long-value (calculate-position-value (get long-amount position) (get entry-sentiment position) current-sentiment true))
                        (short-value (calculate-position-value (get short-amount position) (get entry-sentiment position) current-sentiment false))
                    )
                    (some {
                        long-pnl: long-value,
                        short-pnl: short-value,
                        current-sentiment: current-sentiment,
                        entry-sentiment: (get entry-sentiment position)
                    })
                )
                none
            )
            none
        )
    )
)

;; Check if principal is an authorized oracle
(define-read-only (is-oracle (principal-to-check principal))
    (is-some (map-get? oracle-principals { principal: principal-to-check }))
)
