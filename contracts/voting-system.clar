;; Debatix - Voting System Contract
;; Handles voting mechanics, token staking, and outcome curation for debates

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_INSUFFICIENT_BALANCE (err u201))
(define-constant ERR_VOTE_NOT_FOUND (err u202))
(define-constant ERR_ALREADY_VOTED (err u203))
(define-constant ERR_VOTING_ENDED (err u204))
(define-constant ERR_INVALID_AMOUNT (err u205))
(define-constant ERR_OUTCOME_NOT_FOUND (err u206))
(define-constant ERR_DEBATE_NOT_READY (err u207))
(define-constant ERR_ALREADY_CLAIMED (err u208))
(define-constant ERR_CURATION_PERIOD_ACTIVE (err u209))
(define-constant ERR_INVALID_POSITION (err u210))

;; Token constants
(define-constant MICRO_STX_PER_STX u1000000)
(define-constant MIN_STAKE_AMOUNT u100000) ;; 0.1 STX minimum
(define-constant CURATION_PERIOD_BLOCKS u144) ;; ~24 hours
(define-constant VOTE_WEIGHT_MULTIPLIER u100)

;; Data Maps
(define-map UserBalances
  { user: principal }
  { 
    staked-amount: uint,
    available-rewards: uint,
    total-votes-cast: uint,
    successful-predictions: uint
  }
)

(define-map DebateVotes
  { debate-id: uint, voter: principal }
  {
    position: (string-ascii 10), ;; "for" or "against"
    stake-amount: uint,
    voted-at: uint,
    weight: uint,
    claimed: bool
  }
)

(define-map DebateOutcomes
  { debate-id: uint }
  {
    total-votes-for: uint,
    total-votes-against: uint,
    total-stake-for: uint,
    total-stake-against: uint,
    winning-position: (optional (string-ascii 10)),
    finalized-at: uint,
    curation-ends-at: uint,
    total-participants: uint
  }
)

(define-map CurationVotes
  { debate-id: uint, curator: principal }
  {
    quality-rating: uint, ;; 1-10 scale
    outcome-agreement: bool,
    stake-amount: uint,
    submitted-at: uint
  }
)

(define-map ArgumentQualityVotes
  { argument-id: uint, voter: principal }
  {
    quality-score: uint, ;; 1-100 scale
    relevance-score: uint, ;; 1-100 scale
    stake-amount: uint,
    voted-at: uint
  }
)

(define-map RewardPools
  { debate-id: uint }
  {
    total-pool: uint,
    quality-rewards: uint,
    prediction-rewards: uint,
    curation-rewards: uint,
    distributed: bool
  }
)

;; Data Variables
(define-data-var contract-active bool true)
(define-data-var total-staked uint u0)
(define-data-var platform-fee-percentage uint u250) ;; 2.5%
(define-data-var min-curation-stake uint u50000) ;; 0.05 STX

;; Private Functions
(define-private (is-valid-position (position (string-ascii 10)))
  (or (is-eq position "for") (is-eq position "against"))
)

(define-private (calculate-vote-weight (stake-amount uint) (user-reputation uint))
  (let (
    (base-weight (* stake-amount VOTE_WEIGHT_MULTIPLIER))
    (reputation-bonus (/ (* base-weight user-reputation) u1000))
  )
    (+ base-weight reputation-bonus)
  )
)

(define-private (update-user-balance (user principal) (stake-change int) (reward-change uint))
  (let (
    (current-balance (default-to 
      { staked-amount: u0, available-rewards: u0, total-votes-cast: u0, successful-predictions: u0 }
      (map-get? UserBalances { user: user })
    ))
    (new-staked (if (< stake-change 0)
      (if (>= (get staked-amount current-balance) (to-uint (- 0 stake-change)))
        (- (get staked-amount current-balance) (to-uint (- 0 stake-change)))
        u0
      )
      (+ (get staked-amount current-balance) (to-uint stake-change))
    ))
  )
    (map-set UserBalances
      { user: user }
      {
        staked-amount: new-staked,
        available-rewards: (+ (get available-rewards current-balance) reward-change),
        total-votes-cast: (get total-votes-cast current-balance),
        successful-predictions: (get successful-predictions current-balance)
      }
    )
  )
)

;; Public Functions

;; Stake STX to participate in voting
(define-public (stake-for-voting (amount uint))
  (begin
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (>= amount MIN_STAKE_AMOUNT) ERR_INVALID_AMOUNT)
    
    ;; Transfer STX from user to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update user balance
    (update-user-balance tx-sender (to-int amount) u0)
    
    ;; Update total staked
    (var-set total-staked (+ (var-get total-staked) amount))
    
    (ok amount)
  )
)

;; Vote on debate outcome
(define-public (vote-on-debate (debate-id uint) (position (string-ascii 10)) (stake-amount uint))
  (let (
    (user-balance (default-to 
      { staked-amount: u0, available-rewards: u0, total-votes-cast: u0, successful-predictions: u0 }
      (map-get? UserBalances { user: tx-sender })
    ))
    (current-outcome (default-to
      { total-votes-for: u0, total-votes-against: u0, total-stake-for: u0, total-stake-against: u0,
        winning-position: none, finalized-at: u0, curation-ends-at: u0, total-participants: u0 }
      (map-get? DebateOutcomes { debate-id: debate-id })
    ))
    (vote-weight (calculate-vote-weight stake-amount u100))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-position position) ERR_INVALID_POSITION)
    (asserts! (>= (get staked-amount user-balance) stake-amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (>= stake-amount MIN_STAKE_AMOUNT) ERR_INVALID_AMOUNT)
    (asserts! (is-none (map-get? DebateVotes { debate-id: debate-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    (asserts! (is-none (get winning-position current-outcome)) ERR_VOTING_ENDED)
    
    ;; Record vote
    (map-set DebateVotes
      { debate-id: debate-id, voter: tx-sender }
      {
        position: position,
        stake-amount: stake-amount,
        voted-at: stacks-block-height,
        weight: vote-weight,
        claimed: false
      }
    )
    
    ;; Update outcome totals
    (if (is-eq position "for")
      (map-set DebateOutcomes
        { debate-id: debate-id }
        (merge current-outcome {
          total-votes-for: (+ (get total-votes-for current-outcome) u1),
          total-stake-for: (+ (get total-stake-for current-outcome) stake-amount),
          total-participants: (+ (get total-participants current-outcome) u1)
        })
      )
      (map-set DebateOutcomes
        { debate-id: debate-id }
        (merge current-outcome {
          total-votes-against: (+ (get total-votes-against current-outcome) u1),
          total-stake-against: (+ (get total-stake-against current-outcome) stake-amount),
          total-participants: (+ (get total-participants current-outcome) u1)
        })
      )
    )
    
    ;; Update user voting stats
    (map-set UserBalances
      { user: tx-sender }
      (merge user-balance {
        total-votes-cast: (+ (get total-votes-cast user-balance) u1)
      })
    )
    
    (ok vote-weight)
  )
)

;; Finalize debate outcome
(define-public (finalize-debate-outcome (debate-id uint))
  (let (
    (outcome (unwrap! (map-get? DebateOutcomes { debate-id: debate-id }) ERR_OUTCOME_NOT_FOUND))
    (winning-pos (if (> (get total-stake-for outcome) (get total-stake-against outcome))
      (some "for")
      (if (> (get total-stake-against outcome) (get total-stake-for outcome))
        (some "against")
        none
      )
    ))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (get winning-position outcome)) ERR_VOTING_ENDED)
    
    ;; Set winning position and finalization time
    (map-set DebateOutcomes
      { debate-id: debate-id }
      (merge outcome {
        winning-position: winning-pos,
        finalized-at: stacks-block-height,
        curation-ends-at: (+ stacks-block-height CURATION_PERIOD_BLOCKS)
      })
    )
    
    ;; Initialize reward pool
    (let (
      (total-stake (+ (get total-stake-for outcome) (get total-stake-against outcome)))
      (platform-fee (/ (* total-stake (var-get platform-fee-percentage)) u10000))
      (reward-pool (- total-stake platform-fee))
    )
      (map-set RewardPools
        { debate-id: debate-id }
        {
          total-pool: reward-pool,
          quality-rewards: (/ (* reward-pool u40) u100), ;; 40%
          prediction-rewards: (/ (* reward-pool u40) u100), ;; 40%
          curation-rewards: (/ (* reward-pool u20) u100), ;; 20%
          distributed: false
        }
      )
    )
    
    (ok winning-pos)
  )
)

;; Submit curation vote on debate quality
(define-public (submit-curation-vote (debate-id uint) (quality-rating uint) (outcome-agreement bool) (stake-amount uint))
  (let (
    (outcome (unwrap! (map-get? DebateOutcomes { debate-id: debate-id }) ERR_OUTCOME_NOT_FOUND))
    (user-balance (default-to 
      { staked-amount: u0, available-rewards: u0, total-votes-cast: u0, successful-predictions: u0 }
      (map-get? UserBalances { user: tx-sender })
    ))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-some (get winning-position outcome)) ERR_DEBATE_NOT_READY)
    (asserts! (< stacks-block-height (get curation-ends-at outcome)) ERR_CURATION_PERIOD_ACTIVE)
    (asserts! (and (>= quality-rating u1) (<= quality-rating u10)) ERR_INVALID_AMOUNT)
    (asserts! (>= (get staked-amount user-balance) stake-amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (>= stake-amount (var-get min-curation-stake)) ERR_INVALID_AMOUNT)
    
    ;; Record curation vote
    (map-set CurationVotes
      { debate-id: debate-id, curator: tx-sender }
      {
        quality-rating: quality-rating,
        outcome-agreement: outcome-agreement,
        stake-amount: stake-amount,
        submitted-at: stacks-block-height
      }
    )
    
    (ok true)
  )
)

;; Vote on argument quality
(define-public (vote-on-argument-quality (argument-id uint) (quality-score uint) (relevance-score uint) (stake-amount uint))
  (let (
    (user-balance (default-to 
      { staked-amount: u0, available-rewards: u0, total-votes-cast: u0, successful-predictions: u0 }
      (map-get? UserBalances { user: tx-sender })
    ))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (and (>= quality-score u1) (<= quality-score u100)) ERR_INVALID_AMOUNT)
    (asserts! (and (>= relevance-score u1) (<= relevance-score u100)) ERR_INVALID_AMOUNT)
    (asserts! (>= (get staked-amount user-balance) stake-amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (>= stake-amount MIN_STAKE_AMOUNT) ERR_INVALID_AMOUNT)
    
    ;; Record quality vote
    (map-set ArgumentQualityVotes
      { argument-id: argument-id, voter: tx-sender }
      {
        quality-score: quality-score,
        relevance-score: relevance-score,
        stake-amount: stake-amount,
        voted-at: stacks-block-height
      }
    )
    
    (ok true)
  )
)

;; Claim rewards for successful predictions
(define-public (claim-prediction-rewards (debate-id uint))
  (let (
    (vote (unwrap! (map-get? DebateVotes { debate-id: debate-id, voter: tx-sender }) ERR_VOTE_NOT_FOUND))
    (outcome (unwrap! (map-get? DebateOutcomes { debate-id: debate-id }) ERR_OUTCOME_NOT_FOUND))
    (reward-pool (unwrap! (map-get? RewardPools { debate-id: debate-id }) ERR_OUTCOME_NOT_FOUND))
    (winning-pos (unwrap! (get winning-position outcome) ERR_DEBATE_NOT_READY))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (not (get claimed vote)) ERR_ALREADY_CLAIMED)
    (asserts! (is-eq (get position vote) winning-pos) ERR_NOT_AUTHORIZED)
    (asserts! (> stacks-block-height (get curation-ends-at outcome)) ERR_CURATION_PERIOD_ACTIVE)
    
    ;; Calculate reward based on stake proportion
    (let (
      (total-winning-stake (if (is-eq winning-pos "for") 
        (get total-stake-for outcome) 
        (get total-stake-against outcome)
      ))
      (user-stake (get stake-amount vote))
      (user-reward (/ (* (get prediction-rewards reward-pool) user-stake) total-winning-stake))
    )
      ;; Mark as claimed
      (map-set DebateVotes
        { debate-id: debate-id, voter: tx-sender }
        (merge vote { claimed: true })
      )
      
      ;; Update user rewards
      (update-user-balance tx-sender 0 user-reward)
      
      ;; Update successful predictions count
      (let (
        (user-balance (unwrap! (map-get? UserBalances { user: tx-sender }) ERR_INSUFFICIENT_BALANCE))
      )
        (map-set UserBalances
          { user: tx-sender }
          (merge user-balance {
            successful-predictions: (+ (get successful-predictions user-balance) u1)
          })
        )
      )
      
      (ok user-reward)
    )
  )
)

;; Withdraw available rewards
(define-public (withdraw-rewards (amount uint))
  (let (
    (user-balance (unwrap! (map-get? UserBalances { user: tx-sender }) ERR_INSUFFICIENT_BALANCE))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (>= (get available-rewards user-balance) amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer rewards to user
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    ;; Update user balance
    (map-set UserBalances
      { user: tx-sender }
      (merge user-balance {
        available-rewards: (- (get available-rewards user-balance) amount)
      })
    )
    
    (ok amount)
  )
)

;; Read-only Functions

;; Get user balance information
(define-read-only (get-user-balance (user principal))
  (default-to 
    { staked-amount: u0, available-rewards: u0, total-votes-cast: u0, successful-predictions: u0 }
    (map-get? UserBalances { user: user })
  )
)

;; Get debate outcome information
(define-read-only (get-debate-outcome (debate-id uint))
  (map-get? DebateOutcomes { debate-id: debate-id })
)

;; Get user's vote on a debate
(define-read-only (get-debate-vote (debate-id uint) (voter principal))
  (map-get? DebateVotes { debate-id: debate-id, voter: voter })
)

;; Get reward pool information
(define-read-only (get-reward-pool (debate-id uint))
  (map-get? RewardPools { debate-id: debate-id })
)

;; Get curation vote
(define-read-only (get-curation-vote (debate-id uint) (curator principal))
  (map-get? CurationVotes { debate-id: debate-id, curator: curator })
)

;; Get argument quality vote
(define-read-only (get-argument-quality-vote (argument-id uint) (voter principal))
  (map-get? ArgumentQualityVotes { argument-id: argument-id, voter: voter })
)

;; Get total staked amount
(define-read-only (get-total-staked)
  (var-get total-staked)
)

;; Calculate user's voting power based on stake and reputation
(define-read-only (get-voting-power (user principal) (stake-amount uint))
  (let (
    (user-balance (get-user-balance user))
    (reputation (get successful-predictions user-balance))
  )
    (calculate-vote-weight stake-amount reputation)
  )
)

;; Admin Functions

;; Update platform fee percentage
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= new-fee u1000) ERR_INVALID_AMOUNT) ;; Max 10%
    (var-set platform-fee-percentage new-fee)
    (ok new-fee)
  )
)

;; Update minimum curation stake
(define-public (set-min-curation-stake (new-amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set min-curation-stake new-amount)
    (ok new-amount)
  )
)

;; Emergency pause contract
(define-public (toggle-contract-active)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set contract-active (not (var-get contract-active)))
    (ok (var-get contract-active))
  )
)

;; title: voting-system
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

