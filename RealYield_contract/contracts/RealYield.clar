;; title: RealYield
;; version: 1.0.0
;; summary: Tokenized inflation hedge protocol using synthetic assets
;; description: Protocol for tracking real returns and purchasing power preservation across global markets
;;              Users can mint synthetic assets backed by collateral, track inflation-adjusted yields,
;;              and preserve purchasing power through basket-based asset tracking.

;; traits
;;

;; token definitions
;; SIP-010 compliant fungible token for RealYield governance and rewards
(define-fungible-token real-yield-token)

;; Synthetic asset tokens representing inflation-hedged positions
(define-fungible-token synthetic-asset)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-insufficient-collateral (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-position-not-found (err u103))
(define-constant err-insufficient-balance (err u104))
(define-constant err-oracle-not-authorized (err u105))
(define-constant err-invalid-ratio (err u106))
(define-constant err-position-undercollateralized (err u107))
(define-constant err-already-initialized (err u108))
(define-constant err-not-initialized (err u109))

;; Minimum collateralization ratio (150%)
(define-constant min-collateral-ratio u150)

;; Precision for calculations (100 = 100%)
(define-constant precision u100)

;; Liquidation penalty (10%)
(define-constant liquidation-penalty u10)

;; data vars
(define-data-var protocol-initialized bool false)
(define-data-var total-collateral uint u0)
(define-data-var total-synthetic-minted uint u0)
(define-data-var oracle-address principal contract-owner)
(define-data-var global-collateral-ratio uint u150)

;; Current CPI (Consumer Price Index) - base 100
(define-data-var current-cpi uint u100)

;; Last update timestamp
(define-data-var last-cpi-update uint u0)

;; Protocol fee (1%)
(define-data-var protocol-fee-rate uint u1)

;; Accumulated protocol fees
(define-data-var accumulated-fees uint u0)

;; data maps
;; Track user collateral positions
(define-map user-positions
    principal
    {
        collateral: uint,
        synthetic-debt: uint,
        entry-cpi: uint,
        last-update: uint
    }
)

;; Track authorized oracles
(define-map authorized-oracles principal bool)

;; Market data for different asset baskets
(define-map market-baskets
    (string-ascii 32)
    {
        weight: uint,
        last-price: uint,
        last-update: uint
    }
)

;; Track user real yield scores (based on inflation-adjusted returns)
(define-map user-yield-scores
    principal
    {
        total-yield: uint,
        adjusted-yield: uint,
        last-calculation: uint
    }
)

;; public functions

;; Initialize the protocol
(define-public (initialize)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (not (var-get protocol-initialized)) err-already-initialized)
        (var-set protocol-initialized true)
        (map-set authorized-oracles contract-owner true)
        (var-set last-cpi-update stacks-block-height)
        (ok true)
    )
)

;; Deposit collateral and mint synthetic assets
(define-public (mint-synthetic (collateral-amount uint) (synthetic-amount uint))
    (let
        (
            (sender tx-sender)
            (current-position (default-to
                {collateral: u0, synthetic-debt: u0, entry-cpi: (var-get current-cpi), last-update: stacks-block-height}
                (map-get? user-positions sender)
            ))
            (new-collateral (+ (get collateral current-position) collateral-amount))
            (new-debt (+ (get synthetic-debt current-position) synthetic-amount))
            (collateral-ratio (calculate-collateral-ratio new-collateral new-debt))
            (fee (/ (* synthetic-amount (var-get protocol-fee-rate)) precision))
            (synthetic-to-mint (- synthetic-amount fee))
        )
        (asserts! (var-get protocol-initialized) err-not-initialized)
        (asserts! (> collateral-amount u0) err-invalid-amount)
        (asserts! (> synthetic-amount u0) err-invalid-amount)
        (asserts! (>= collateral-ratio (var-get global-collateral-ratio)) err-insufficient-collateral)

        ;; Update position
        (map-set user-positions sender {
            collateral: new-collateral,
            synthetic-debt: new-debt,
            entry-cpi: (get entry-cpi current-position),
            last-update: stacks-block-height
        })

        ;; Update global state
        (var-set total-collateral (+ (var-get total-collateral) collateral-amount))
        (var-set total-synthetic-minted (+ (var-get total-synthetic-minted) synthetic-amount))
        (var-set accumulated-fees (+ (var-get accumulated-fees) fee))

        ;; Mint synthetic assets to user
        (try! (ft-mint? synthetic-asset synthetic-to-mint sender))

        ;; Mint governance tokens as rewards (1:1 ratio with collateral)
        (try! (ft-mint? real-yield-token collateral-amount sender))

        (ok {minted: synthetic-to-mint, fee: fee, collateral-ratio: collateral-ratio})
    )
)

;; Burn synthetic assets and withdraw collateral
(define-public (burn-synthetic (synthetic-amount uint) (collateral-to-withdraw uint))
    (let
        (
            (sender tx-sender)
            (current-position (unwrap! (map-get? user-positions sender) err-position-not-found))
            (new-debt (- (get synthetic-debt current-position) synthetic-amount))
            (new-collateral (- (get collateral current-position) collateral-to-withdraw))
            (collateral-ratio (if (is-eq new-debt u0)
                u0
                (calculate-collateral-ratio new-collateral new-debt)
            ))
        )
        (asserts! (var-get protocol-initialized) err-not-initialized)
        (asserts! (> synthetic-amount u0) err-invalid-amount)
        (asserts! (>= (get synthetic-debt current-position) synthetic-amount) err-insufficient-balance)
        (asserts! (>= (get collateral current-position) collateral-to-withdraw) err-insufficient-balance)
        (asserts! (or (is-eq new-debt u0) (>= collateral-ratio (var-get global-collateral-ratio))) err-insufficient-collateral)

        ;; Burn synthetic tokens
        (try! (ft-burn? synthetic-asset synthetic-amount sender))

        ;; Update position
        (if (is-eq new-debt u0)
            (map-delete user-positions sender)
            (map-set user-positions sender {
                collateral: new-collateral,
                synthetic-debt: new-debt,
                entry-cpi: (get entry-cpi current-position),
                last-update: stacks-block-height
            })
        )

        ;; Update global state
        (var-set total-collateral (- (var-get total-collateral) collateral-to-withdraw))
        (var-set total-synthetic-minted (- (var-get total-synthetic-minted) synthetic-amount))

        (ok {burned: synthetic-amount, withdrawn: collateral-to-withdraw, new-ratio: collateral-ratio})
    )
)

;; Add collateral to existing position
(define-public (add-collateral (amount uint))
    (let
        (
            (sender tx-sender)
            (current-position (unwrap! (map-get? user-positions sender) err-position-not-found))
            (new-collateral (+ (get collateral current-position) amount))
        )
        (asserts! (var-get protocol-initialized) err-not-initialized)
        (asserts! (> amount u0) err-invalid-amount)

        ;; Update position
        (map-set user-positions sender (merge current-position {
            collateral: new-collateral,
            last-update: stacks-block-height
        }))

        ;; Update global state
        (var-set total-collateral (+ (var-get total-collateral) amount))

        ;; Mint governance tokens as rewards
        (try! (ft-mint? real-yield-token amount sender))

        (ok new-collateral)
    )
)

;; Liquidate undercollateralized position
(define-public (liquidate-position (target principal))
    (let
        (
            (position (unwrap! (map-get? user-positions target) err-position-not-found))
            (collateral-ratio (calculate-collateral-ratio
                (get collateral position)
                (get synthetic-debt position)
            ))
            (debt-to-cover (get synthetic-debt position))
            (collateral-to-seize (get collateral position))
            (penalty-amount (/ (* collateral-to-seize liquidation-penalty) precision))
            (liquidator-reward penalty-amount)
            (remaining-collateral (- collateral-to-seize penalty-amount))
        )
        (asserts! (var-get protocol-initialized) err-not-initialized)
        (asserts! (< collateral-ratio (var-get global-collateral-ratio)) err-position-undercollateralized)

        ;; Burn liquidator's synthetic tokens to cover debt
        (try! (ft-burn? synthetic-asset debt-to-cover tx-sender))

        ;; Transfer collateral reward to liquidator
        (try! (ft-mint? real-yield-token liquidator-reward tx-sender))

        ;; Clear position
        (map-delete user-positions target)

        ;; Update global state
        (var-set total-collateral (- (var-get total-collateral) collateral-to-seize))
        (var-set total-synthetic-minted (- (var-get total-synthetic-minted) debt-to-cover))
        (var-set accumulated-fees (+ (var-get accumulated-fees) penalty-amount))

        (ok {
            liquidated: target,
            debt-covered: debt-to-cover,
            collateral-seized: collateral-to-seize,
            liquidator-reward: liquidator-reward
        })
    )
)

;; Update CPI (Oracle function)
(define-public (update-cpi (new-cpi uint))
    (begin
        (asserts! (is-oracle tx-sender) err-oracle-not-authorized)
        (asserts! (> new-cpi u0) err-invalid-amount)
        (var-set current-cpi new-cpi)
        (var-set last-cpi-update stacks-block-height)
        (ok new-cpi)
    )
)

;; Update market basket data (Oracle function)
(define-public (update-market-basket (basket-name (string-ascii 32)) (weight uint) (price uint))
    (begin
        (asserts! (is-oracle tx-sender) err-oracle-not-authorized)
        (asserts! (> weight u0) err-invalid-amount)
        (asserts! (> price u0) err-invalid-amount)
        (map-set market-baskets basket-name {
            weight: weight,
            last-price: price,
            last-update: stacks-block-height
        })
        (ok true)
    )
)

;; Calculate and update user's real yield score
(define-public (update-yield-score)
    (let
        (
            (sender tx-sender)
            (position (unwrap! (map-get? user-positions sender) err-position-not-found))
            (entry-cpi (get entry-cpi position))
            (current-cpi-value (var-get current-cpi))
            (inflation-rate (/ (* (- current-cpi-value entry-cpi) precision) entry-cpi))
            (nominal-yield (calculate-nominal-yield sender))
            (real-yield (if (> nominal-yield inflation-rate)
                (- nominal-yield inflation-rate)
                u0
            ))
        )
        (map-set user-yield-scores sender {
            total-yield: nominal-yield,
            adjusted-yield: real-yield,
            last-calculation: stacks-block-height
        })
        (ok {nominal-yield: nominal-yield, real-yield: real-yield, inflation-rate: inflation-rate})
    )
)

;; Authorize oracle
(define-public (authorize-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set authorized-oracles oracle true)
        (ok true)
    )
)

;; Revoke oracle authorization
(define-public (revoke-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-delete authorized-oracles oracle)
        (ok true)
    )
)

;; Update global collateral ratio
(define-public (set-collateral-ratio (new-ratio uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (>= new-ratio min-collateral-ratio) err-invalid-ratio)
        (var-set global-collateral-ratio new-ratio)
        (ok new-ratio)
    )
)

;; Withdraw protocol fees (owner only)
(define-public (withdraw-fees (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= amount (var-get accumulated-fees)) err-insufficient-balance)
        (var-set accumulated-fees (- (var-get accumulated-fees) amount))
        (try! (ft-mint? real-yield-token amount contract-owner))
        (ok amount)
    )
)

;; read only functions

;; Get user position details
(define-read-only (get-position (user principal))
    (map-get? user-positions user)
)

;; Get user's collateral ratio
(define-read-only (get-user-collateral-ratio (user principal))
    (match (map-get? user-positions user)
        position (ok (calculate-collateral-ratio
            (get collateral position)
            (get synthetic-debt position)
        ))
        (err err-position-not-found)
    )
)

;; Get current CPI
(define-read-only (get-current-cpi)
    (ok {cpi: (var-get current-cpi), last-update: (var-get last-cpi-update)})
)

;; Get user's real yield score
(define-read-only (get-yield-score (user principal))
    (map-get? user-yield-scores user)
)

;; Get market basket data
(define-read-only (get-market-basket (basket-name (string-ascii 32)))
    (map-get? market-baskets basket-name)
)

;; Get protocol stats
(define-read-only (get-protocol-stats)
    (ok {
        total-collateral: (var-get total-collateral),
        total-synthetic: (var-get total-synthetic-minted),
        global-ratio: (var-get global-collateral-ratio),
        current-cpi: (var-get current-cpi),
        accumulated-fees: (var-get accumulated-fees),
        protocol-fee-rate: (var-get protocol-fee-rate)
    })
)

;; Check if address is authorized oracle
(define-read-only (is-oracle (address principal))
    (default-to false (map-get? authorized-oracles address))
)

;; Get inflation-adjusted value
(define-read-only (get-real-value (nominal-value uint) (entry-cpi uint))
    (let
        (
            (current-cpi-value (var-get current-cpi))
            (real-value (/ (* nominal-value entry-cpi) current-cpi-value))
        )
        (ok real-value)
    )
)

;; Calculate purchasing power preservation
(define-read-only (calculate-purchasing-power (user principal))
    (match (map-get? user-positions user)
        position (let
            (
                (entry-cpi (get entry-cpi position))
                (current-cpi-value (var-get current-cpi))
                (collateral (get collateral position))
                (real-value (/ (* collateral entry-cpi) current-cpi-value))
                (preservation-ratio (/ (* real-value precision) collateral))
            )
            (ok {
                nominal-value: collateral,
                real-value: real-value,
                preservation-ratio: preservation-ratio,
                entry-cpi: entry-cpi,
                current-cpi: current-cpi-value
            })
        )
        (err err-position-not-found)
    )
)

;; Get token balance
(define-read-only (get-balance (account principal))
    (ok (ft-get-balance synthetic-asset account))
)

;; Get governance token balance
(define-read-only (get-governance-balance (account principal))
    (ok (ft-get-balance real-yield-token account))
)

;; Get total supply of synthetic assets
(define-read-only (get-total-supply)
    (ok (ft-get-supply synthetic-asset))
)

;; Get total supply of governance tokens
(define-read-only (get-governance-supply)
    (ok (ft-get-supply real-yield-token))
)

;; private functions

;; Calculate collateral ratio (percentage)
(define-private (calculate-collateral-ratio (collateral uint) (debt uint))
    (if (is-eq debt u0)
        u0
        (/ (* collateral precision) debt)
    )
)

;; Calculate nominal yield for a user
(define-private (calculate-nominal-yield (user principal))
    (match (map-get? user-positions user)
        position (let
            (
                (collateral (get collateral position))
                (debt (get synthetic-debt position))
                (yield-value (if (> collateral debt)
                    (- collateral debt)
                    u0
                ))
            )
            (if (is-eq collateral u0)
                u0
                (/ (* yield-value precision) collateral)
            )
        )
        u0
    )
)
