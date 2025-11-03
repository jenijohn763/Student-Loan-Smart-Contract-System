(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_LOAN_NOT_FOUND (err u101))
(define-constant ERR_INSUFFICIENT_FUNDS (err u102))
(define-constant ERR_LOAN_ALREADY_EXISTS (err u103))
(define-constant ERR_INVALID_AMOUNT (err u104))
(define-constant ERR_LOAN_NOT_ACTIVE (err u105))
(define-constant ERR_PAYMENT_TOO_LOW (err u106))
(define-constant ERR_LOAN_FULLY_PAID (err u107))
(define-constant ERR_INVALID_INCOME (err u108))
(define-constant ERR_GRACE_LIMIT_EXCEEDED (err u109))
(define-constant ERR_GRACE_PERIOD_ACTIVE (err u110))
(define-constant ERR_NO_ACTIVE_GRACE_PERIOD (err u111))
(define-constant ERR_INVALID_GRACE_DURATION (err u112))

(define-constant ERR_INSUFFICIENT_COLLATERAL (err u113))
(define-constant ERR_COLLATERAL_ALREADY_EXISTS (err u114))
(define-constant ERR_NO_COLLATERAL (err u115))
(define-constant ERR_LIQUIDATION_NOT_REQUIRED (err u116))
(define-constant MIN_COLLATERAL_RATIO u15000)
(define-constant LIQUIDATION_THRESHOLD u12000)

(define-constant ERR_TRANSFER_UNAUTHORIZED (err u117))
(define-constant ERR_INVALID_TRANSFER_AMOUNT (err u118))
(define-constant ERR_BORROWER_CONSENT_REQUIRED (err u119))
(define-constant ERR_CANNOT_TRANSFER_TO_SELF (err u120))

(define-constant ERR_REFINANCE_RATE_TOO_HIGH (err u121))
(define-constant ERR_LOAN_RECENTLY_CREATED (err u122))
(define-constant ERR_MIN_BALANCE_REQUIRED (err u123))

(define-data-var refinancing-enabled bool true)
(define-constant MIN_REFINANCE_BALANCE u100000000)
(define-constant MIN_LOAN_AGE u1440)

(define-data-var next-loan-id uint u1)
(define-data-var total-loans-issued uint u0)
(define-data-var total-amount-repaid uint u0)
(define-data-var contract-balance uint u0)

(define-map loans
  { loan-id: uint }
  {
    borrower: principal,
    original-amount: uint,
    current-balance: uint,
    interest-rate: uint,
    monthly-income: uint,
    repayment-percentage: uint,
    status: (string-ascii 20),
    created-at: uint,
    last-payment: uint
  }
)

(define-map borrower-loans
  { borrower: principal }
  { loan-ids: (list 10 uint) }
)

(define-map income-reports
  { borrower: principal, month: uint }
  { reported-income: uint, verified: bool }
)

(define-public (create-loan (amount uint) (interest-rate uint) (monthly-income uint))
  (let
    (
      (loan-id (var-get next-loan-id))
      (repayment-rate (calculate-repayment-percentage monthly-income))
    )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> monthly-income u0) ERR_INVALID_INCOME)
    (asserts! (<= interest-rate u2000) ERR_INVALID_AMOUNT)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set loans
      { loan-id: loan-id }
      {
        borrower: tx-sender,
        original-amount: amount,
        current-balance: amount,
        interest-rate: interest-rate,
        monthly-income: monthly-income,
        repayment-percentage: repayment-rate,
        status: "active",
        created-at: stacks-block-height,
        last-payment: stacks-block-height
      }
    )
    
    (let
      (
        (current-loans (default-to { loan-ids: (list) } 
          (map-get? borrower-loans { borrower: tx-sender })))
        (updated-loans (unwrap! (as-max-len? 
          (append (get loan-ids current-loans) loan-id) u10) ERR_LOAN_ALREADY_EXISTS))
      )
      (map-set borrower-loans
        { borrower: tx-sender }
        { loan-ids: updated-loans }
      )
    )
    
    (var-set next-loan-id (+ loan-id u1))
    (var-set total-loans-issued (+ (var-get total-loans-issued) u1))
    (var-set contract-balance (+ (var-get contract-balance) amount))
    
    (ok loan-id)
  )
)

(define-public (report-income (monthly-income uint))
  (let
    (
      (current-month (/ stacks-block-height u144))
    )
    (asserts! (> monthly-income u0) ERR_INVALID_INCOME)
    
    (map-set income-reports
      { borrower: tx-sender, month: current-month }
      { reported-income: monthly-income, verified: false }
    )
    
    (ok true)
  )
)

(define-public (update-loan-terms (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (current-month (/ stacks-block-height u144))
      (income-data (map-get? income-reports 
        { borrower: (get borrower loan), month: current-month }))
    )
    (asserts! (is-eq tx-sender (get borrower loan)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status loan) "active") ERR_LOAN_NOT_ACTIVE)
    
    (match income-data
      income-info
      (let
        (
          (new-income (get reported-income income-info))
          (new-repayment-rate (calculate-repayment-percentage new-income))
        )
        (map-set loans
          { loan-id: loan-id }
          (merge loan {
            monthly-income: new-income,
            repayment-percentage: new-repayment-rate
          })
        )
        (ok true)
      )
      (ok false)
    )
  )
)

(define-public (make-payment (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (payment-amount (calculate-monthly-payment loan-id))
      (interest-amount (calculate-interest-amount loan-id))
      (principal-amount (- payment-amount interest-amount))
      (new-balance (if (>= principal-amount (get current-balance loan))
                     u0
                     (- (get current-balance loan) principal-amount)))
    )
    (asserts! (is-eq tx-sender (get borrower loan)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status loan) "active") ERR_LOAN_NOT_ACTIVE)
    (asserts! (> (get current-balance loan) u0) ERR_LOAN_FULLY_PAID)
    
    (try! (stx-transfer? payment-amount tx-sender (as-contract tx-sender)))
    
    (map-set loans
      { loan-id: loan-id }
      (merge loan {
        current-balance: new-balance,
        last-payment: stacks-block-height,
        status: (if (is-eq new-balance u0) "paid" "active")
      })
    )
    
    (var-set total-amount-repaid (+ (var-get total-amount-repaid) payment-amount))
    (var-set contract-balance (+ (var-get contract-balance) payment-amount))
    
    (ok payment-amount)
  )
)

(define-public (withdraw-funds (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= amount (var-get contract-balance)) ERR_INSUFFICIENT_FUNDS)
    
    (try! (as-contract (stx-transfer? amount tx-sender CONTRACT_OWNER)))
    (var-set contract-balance (- (var-get contract-balance) amount))
    
    (ok amount)
  )
)

(define-read-only (get-loan (loan-id uint))
  (map-get? loans { loan-id: loan-id })
)

(define-read-only (get-borrower-loans (borrower principal))
  (map-get? borrower-loans { borrower: borrower })
)

(define-read-only (get-income-report (borrower principal) (month uint))
  (map-get? income-reports { borrower: borrower, month: month })
)

(define-read-only (calculate-monthly-payment (loan-id uint))
  (match (map-get? loans { loan-id: loan-id })
    loan
    (let
      (
        (monthly-income (get monthly-income loan))
        (repayment-percentage (get repayment-percentage loan))
      )
      (/ (* monthly-income repayment-percentage) u10000)
    )
    u0
  )
)

(define-read-only (calculate-interest-amount (loan-id uint))
  (match (map-get? loans { loan-id: loan-id })
    loan
    (let
      (
        (current-balance (get current-balance loan))
        (annual-rate (get interest-rate loan))
        (monthly-rate (/ annual-rate u1200))
      )
      (/ (* current-balance monthly-rate) u10000)
    )
    u0
  )
)

(define-read-only (calculate-repayment-percentage (monthly-income uint))
  (if (<= monthly-income u300000000)
    u500
    (if (<= monthly-income u500000000)
      u750
      (if (<= monthly-income u800000000)
        u1000
        u1250
      )
    )
  )
)

(define-read-only (get-contract-stats)
  {
    total-loans: (var-get total-loans-issued),
    total-repaid: (var-get total-amount-repaid),
    contract-balance: (var-get contract-balance),
    next-loan-id: (var-get next-loan-id)
  }
)

(define-read-only (get-loan-status (loan-id uint))
(match (map-get? loans { loan-id: loan-id })
  loan
  (ok {
      loan-id: loan-id,
      borrower: (get borrower loan),
      original-amount: (get original-amount loan),
      current-balance: (get current-balance loan),
      monthly-payment: (calculate-monthly-payment loan-id),
      interest-portion: (calculate-interest-amount loan-id),
      principal-portion: (- (calculate-monthly-payment loan-id) (calculate-interest-amount loan-id)),
      status: (get status loan),
      repayment-rate: (get repayment-percentage loan)
  })
  (err none)
)
)

(define-map grace-periods
  { loan-id: uint }
  {
    periods-used: uint,
    current-start: uint,
    current-end: uint,
    is-active: bool
  }
)

(define-public (request-grace-period (loan-id uint) (duration-months uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (grace-data (default-to 
        { periods-used: u0, current-start: u0, current-end: u0, is-active: false }
        (map-get? grace-periods { loan-id: loan-id })))
      (blocks-per-month u4320)
      (grace-end (+ stacks-block-height (* duration-months blocks-per-month)))
    )
    (asserts! (is-eq tx-sender (get borrower loan)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status loan) "active") ERR_LOAN_NOT_ACTIVE)
    (asserts! (not (get is-active grace-data)) ERR_GRACE_PERIOD_ACTIVE)
    (asserts! (< (get periods-used grace-data) u3) ERR_GRACE_LIMIT_EXCEEDED)
    (asserts! (and (>= duration-months u1) (<= duration-months u6)) ERR_INVALID_GRACE_DURATION)
    
    (map-set grace-periods
      { loan-id: loan-id }
      {
        periods-used: (+ (get periods-used grace-data) u1),
        current-start: stacks-block-height,
        current-end: grace-end,
        is-active: true
      }
    )
    
    (ok true)
  )
)

(define-public (end-grace-period (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (grace-data (unwrap! (map-get? grace-periods { loan-id: loan-id }) ERR_NO_ACTIVE_GRACE_PERIOD))
    )
    (asserts! (is-eq tx-sender (get borrower loan)) ERR_UNAUTHORIZED)
    (asserts! (get is-active grace-data) ERR_NO_ACTIVE_GRACE_PERIOD)
    
    (map-set grace-periods
      { loan-id: loan-id }
      (merge grace-data { is-active: false })
    )
    
    (ok true)
  )
)

(define-read-only (is-grace-period-active (loan-id uint))
  (match (map-get? grace-periods { loan-id: loan-id })
    grace-data
    (and 
      (get is-active grace-data)
      (<= stacks-block-height (get current-end grace-data))
    )
    false
  )
)

(define-read-only (get-grace-period-info (loan-id uint))
  (map-get? grace-periods { loan-id: loan-id })
)


(define-map loan-collateral
  { loan-id: uint }
  {
    collateral-amount: uint,
    collateral-ratio: uint,
    last-valuation: uint
  }
)

(define-public (deposit-collateral (loan-id uint) (collateral-amount uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (current-balance (get current-balance loan))
      (collateral-ratio (/ (* collateral-amount u10000) current-balance))
    )
    (asserts! (is-eq tx-sender (get borrower loan)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status loan) "active") ERR_LOAN_NOT_ACTIVE)
    (asserts! (>= collateral-ratio MIN_COLLATERAL_RATIO) ERR_INSUFFICIENT_COLLATERAL)
    (asserts! (is-none (map-get? loan-collateral { loan-id: loan-id })) ERR_COLLATERAL_ALREADY_EXISTS)
    
    (try! (stx-transfer? collateral-amount tx-sender (as-contract tx-sender)))
    
    (map-set loan-collateral
      { loan-id: loan-id }
      {
        collateral-amount: collateral-amount,
        collateral-ratio: collateral-ratio,
        last-valuation: stacks-block-height
      }
    )
    
    (ok collateral-amount)
  )
)

(define-public (withdraw-collateral (loan-id uint) (withdrawal-amount uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (collateral-data (unwrap! (map-get? loan-collateral { loan-id: loan-id }) ERR_NO_COLLATERAL))
      (remaining-collateral (- (get collateral-amount collateral-data) withdrawal-amount))
      (current-balance (get current-balance loan))
      (new-ratio (/ (* remaining-collateral u10000) current-balance))
    )
    (asserts! (is-eq tx-sender (get borrower loan)) ERR_UNAUTHORIZED)
    (asserts! (>= new-ratio MIN_COLLATERAL_RATIO) ERR_INSUFFICIENT_COLLATERAL)
    
    (try! (as-contract (stx-transfer? withdrawal-amount tx-sender (get borrower loan))))
    
    (map-set loan-collateral
      { loan-id: loan-id }
      (merge collateral-data {
        collateral-amount: remaining-collateral,
        collateral-ratio: new-ratio
      })
    )
    
    (ok withdrawal-amount)
  )
)

(define-public (liquidate-collateral (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (collateral-data (unwrap! (map-get? loan-collateral { loan-id: loan-id }) ERR_NO_COLLATERAL))
      (current-ratio (get collateral-ratio collateral-data))
    )
    (asserts! (< current-ratio LIQUIDATION_THRESHOLD) ERR_LIQUIDATION_NOT_REQUIRED)
    
    (var-set contract-balance (+ (var-get contract-balance) (get collateral-amount collateral-data)))
    
    (map-delete loan-collateral { loan-id: loan-id })
    
    (ok (get collateral-amount collateral-data))
  )
)

(define-read-only (get-collateral-info (loan-id uint))
  (map-get? loan-collateral { loan-id: loan-id })
)

(define-read-only (calculate-collateral-ratio (loan-id uint))
  (match (map-get? loans { loan-id: loan-id })
    loan
    (match (map-get? loan-collateral { loan-id: loan-id })
      collateral-data
      (/ (* (get collateral-amount collateral-data) u10000) (get current-balance loan))
      u0
    )
    u0
  )
)


(define-map loan-ownership
  { loan-id: uint, owner: principal }
  { ownership-percentage: uint, acquired-at: uint }
)

(define-map transfer-consents
  { loan-id: uint }
  { borrower-approved: bool, expires-at: uint }
)

(define-public (approve-loan-transfer (loan-id uint) (duration-blocks uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (expiry (+ stacks-block-height duration-blocks))
    )
    (asserts! (is-eq tx-sender (get borrower loan)) ERR_UNAUTHORIZED)
    
    (map-set transfer-consents
      { loan-id: loan-id }
      { borrower-approved: true, expires-at: expiry }
    )
    
    (ok true)
  )
)

(define-public (transfer-loan-ownership (loan-id uint) (new-owner principal) (percentage uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (consent (map-get? transfer-consents { loan-id: loan-id }))
      (current-ownership (default-to { ownership-percentage: u10000, acquired-at: u0 }
        (map-get? loan-ownership { loan-id: loan-id, owner: tx-sender })))
    )
    (asserts! (not (is-eq tx-sender new-owner)) ERR_CANNOT_TRANSFER_TO_SELF)
    (asserts! (and (> percentage u0) (<= percentage u10000)) ERR_INVALID_TRANSFER_AMOUNT)
    (asserts! (>= (get ownership-percentage current-ownership) percentage) ERR_TRANSFER_UNAUTHORIZED)
    
    (match consent
      consent-data
      (asserts! (and 
        (get borrower-approved consent-data)
        (<= stacks-block-height (get expires-at consent-data)))
        ERR_BORROWER_CONSENT_REQUIRED)
      (asserts! false ERR_BORROWER_CONSENT_REQUIRED)
    )
    
    (let
      (
        (remaining-percentage (- (get ownership-percentage current-ownership) percentage))
        (new-ownership (default-to { ownership-percentage: u0, acquired-at: stacks-block-height }
          (map-get? loan-ownership { loan-id: loan-id, owner: new-owner })))
      )
      
      (if (> remaining-percentage u0)
        (map-set loan-ownership
          { loan-id: loan-id, owner: tx-sender }
          (merge current-ownership { ownership-percentage: remaining-percentage }))
        (map-delete loan-ownership { loan-id: loan-id, owner: tx-sender })
      )
      
      (map-set loan-ownership
        { loan-id: loan-id, owner: new-owner }
        {
          ownership-percentage: (+ (get ownership-percentage new-ownership) percentage),
          acquired-at: (get acquired-at new-ownership)
        }
      )
      
      (ok percentage)
    )
  )
)

(define-read-only (get-loan-owners (loan-id uint))
  (ok (list 
    { owner: CONTRACT_OWNER, percentage: 
      (get ownership-percentage (default-to { ownership-percentage: u10000, acquired-at: u0 }
        (map-get? loan-ownership { loan-id: loan-id, owner: CONTRACT_OWNER })))
    }
  ))
)

(define-read-only (get-ownership-details (loan-id uint) (owner principal))
  (map-get? loan-ownership { loan-id: loan-id, owner: owner })
)

(define-data-var next-payment-history-id uint u1)

(define-map payment-history
  { history-id: uint }
  {
    loan-id: uint,
    payment-amount: uint,
    principal-portion: uint,
    interest-portion: uint,
    remaining-balance: uint,
    payment-timestamp: uint,
    borrower: principal
  }
)

(define-map loan-payment-history
  { loan-id: uint }
  { history-ids: (list 100 uint) }
)

(define-private (record-payment-history (loan-id uint) (payment-amt uint) (principal-amt uint) (interest-amt uint) (remaining-bal uint) (borrower-principal principal))
  (let
    (
      (history-id (var-get next-payment-history-id))
      (current-history (default-to { history-ids: (list) }
        (map-get? loan-payment-history { loan-id: loan-id })))
      (updated-history (unwrap! (as-max-len?
        (append (get history-ids current-history) history-id) u100) (err u199)))
    )
    (map-set payment-history
      { history-id: history-id }
      {
        loan-id: loan-id,
        payment-amount: payment-amt,
        principal-portion: principal-amt,
        interest-portion: interest-amt,
        remaining-balance: remaining-bal,
        payment-timestamp: stacks-block-height,
        borrower: borrower-principal
      }
    )
    (map-set loan-payment-history
      { loan-id: loan-id }
      { history-ids: updated-history }
    )
    (var-set next-payment-history-id (+ history-id u1))
    (ok true)
  )
)

(define-read-only (get-payment-history (loan-id uint))
  (map-get? loan-payment-history { loan-id: loan-id })
)

(define-read-only (get-payment-details (history-id uint))
  (map-get? payment-history { history-id: history-id })
)

(define-read-only (get-payment-count (loan-id uint))
  (match (map-get? loan-payment-history { loan-id: loan-id })
    history-data
    (len (get history-ids history-data))
    u0
  )
)

(define-map refinance-history
  { original-loan-id: uint }
  {
    new-loan-id: uint,
    original-rate: uint,
    new-rate: uint,
    refinanced-at: uint,
    balance-refinanced: uint
  }
)

(define-public (refinance-loan (loan-id uint) (new-interest-rate uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (loan-age (- stacks-block-height (get created-at loan)))
      (current-balance (get current-balance loan))
      (current-rate (get interest-rate loan))
      (new-loan-id (var-get next-loan-id))
    )
    (asserts! (is-eq tx-sender (get borrower loan)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status loan) "active") ERR_LOAN_NOT_ACTIVE)
    (asserts! (var-get refinancing-enabled) ERR_LOAN_NOT_ACTIVE)
    (asserts! (>= loan-age MIN_LOAN_AGE) ERR_LOAN_RECENTLY_CREATED)
    (asserts! (>= current-balance MIN_REFINANCE_BALANCE) ERR_MIN_BALANCE_REQUIRED)
    (asserts! (< new-interest-rate current-rate) ERR_REFINANCE_RATE_TOO_HIGH)
    
    (map-set loans
      { loan-id: loan-id }
      (merge loan { status: "refinanced" })
    )
    
    (map-set loans
      { loan-id: new-loan-id }
      {
        borrower: (get borrower loan),
        original-amount: current-balance,
        current-balance: current-balance,
        interest-rate: new-interest-rate,
        monthly-income: (get monthly-income loan),
        repayment-percentage: (get repayment-percentage loan),
        status: "active",
        created-at: stacks-block-height,
        last-payment: stacks-block-height
      }
    )
    
    (map-set refinance-history
      { original-loan-id: loan-id }
      {
        new-loan-id: new-loan-id,
        original-rate: current-rate,
        new-rate: new-interest-rate,
        refinanced-at: stacks-block-height,
        balance-refinanced: current-balance
      }
    )
    
    (var-set next-loan-id (+ new-loan-id u1))
    (ok new-loan-id)
  )
)

(define-read-only (get-refinance-history (original-loan-id uint))
  (map-get? refinance-history { original-loan-id: original-loan-id })
)

(define-read-only (calculate-refinance-savings (loan-id uint) (new-rate uint))
  (match (map-get? loans { loan-id: loan-id })
    loan
    (let
      (
        (current-balance (get current-balance loan))
        (old-monthly-interest (/ (* current-balance (get interest-rate loan)) u1200))
        (new-monthly-interest (/ (* current-balance new-rate) u1200))
      )
      (ok {
        old-interest: (/ (* old-monthly-interest u10000) u10000),
        new-interest: (/ (* new-monthly-interest u10000) u10000),
        monthly-savings: (- old-monthly-interest new-monthly-interest)
      })
    )
    ERR_LOAN_NOT_FOUND
  )
)