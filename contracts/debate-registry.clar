;; Debatix - Debate Registry Contract
;; Manages debates, participants, and arguments in the tokenized debate system

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_DEBATE_NOT_FOUND (err u101))
(define-constant ERR_DEBATE_EXPIRED (err u102))
(define-constant ERR_DEBATE_NOT_ACTIVE (err u103))
(define-constant ERR_ARGUMENT_NOT_FOUND (err u104))
(define-constant ERR_INVALID_POSITION (err u105))
(define-constant ERR_ALREADY_PARTICIPATED (err u106))
(define-constant ERR_INVALID_DURATION (err u107))
(define-constant ERR_EMPTY_CONTENT (err u108))

;; Token name constant
(define-constant DEBATE_TOKEN_REWARD u1000000) ;; 1 DEBATE token in micro units

;; Data Maps
(define-map Debates
  { debate-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    creator: principal,
    created-at: uint,
    ends-at: uint,
    status: (string-ascii 20),
    total-participants: uint,
    total-arguments: uint,
    reward-pool: uint
  }
)

(define-map Arguments
  { argument-id: uint }
  {
    debate-id: uint,
    author: principal,
    position: (string-ascii 10),
    content: (string-ascii 1000),
    submitted-at: uint,
    votes-for: uint,
    votes-against: uint,
    quality-score: uint
  }
)

(define-map DebateParticipants
  { debate-id: uint, participant: principal }
  {
    joined-at: uint,
    arguments-count: uint,
    reputation-gain: uint
  }
)

(define-map UserReputation
  { user: principal }
  {
    total-debates: uint,
    total-arguments: uint,
    reputation-score: uint,
    tokens-earned: uint
  }
)

;; Data Variables
(define-data-var debate-counter uint u0)
(define-data-var argument-counter uint u0)
(define-data-var contract-active bool true)

;; Private Functions
(define-private (is-valid-position (position (string-ascii 10)))
  (or (is-eq position "for") (is-eq position "against"))
)

(define-private (update-user-reputation (user principal) (reputation-gain uint) (tokens-earned uint))
  (let (
    (current-rep (default-to 
      { total-debates: u0, total-arguments: u0, reputation-score: u0, tokens-earned: u0 }
      (map-get? UserReputation { user: user })
    ))
  )
    (map-set UserReputation 
      { user: user }
      {
        total-debates: (get total-debates current-rep),
        total-arguments: (+ (get total-arguments current-rep) u1),
        reputation-score: (+ (get reputation-score current-rep) reputation-gain),
        tokens-earned: (+ (get tokens-earned current-rep) tokens-earned)
      }
    )
  )
)

(define-private (calculate-quality-score (votes-for uint) (votes-against uint))
  (if (> votes-for votes-against)
    (+ u100 (* (- votes-for votes-against) u10))
    (if (> votes-against votes-for)
      (let ((penalty (* (- votes-against votes-for) u10)))
        (if (> u100 penalty) (- u100 penalty) u0)
      )
      u50
    )
  )
)

;; Public Functions

;; Create a new debate
(define-public (create-debate (title (string-ascii 100)) (description (string-ascii 500)) (duration uint))
  (let (
    (debate-id (+ (var-get debate-counter) u1))
    (current-block-height stacks-block-height)
    (end-height (+ current-block-height duration))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (> duration u0) ERR_INVALID_DURATION)
    (asserts! (> (len title) u0) ERR_EMPTY_CONTENT)
    
    (map-set Debates
      { debate-id: debate-id }
      {
        title: title,
        description: description,
        creator: tx-sender,
        created-at: current-block-height,
        ends-at: end-height,
        status: "active",
        total-participants: u0,
        total-arguments: u0,
        reward-pool: DEBATE_TOKEN_REWARD
      }
    )
    
    ;; Update creator's reputation
    (let (
      (current-rep (default-to 
        { total-debates: u0, total-arguments: u0, reputation-score: u0, tokens-earned: u0 }
        (map-get? UserReputation { user: tx-sender })
      ))
    )
      (map-set UserReputation 
        { user: tx-sender }
        {
          total-debates: (+ (get total-debates current-rep) u1),
          total-arguments: (get total-arguments current-rep),
          reputation-score: (+ (get reputation-score current-rep) u50),
          tokens-earned: (get tokens-earned current-rep)
        }
      )
    )
    
    (var-set debate-counter debate-id)
    (ok debate-id)
  )
)

;; Submit an argument to a debate
(define-public (submit-argument (debate-id uint) (position (string-ascii 10)) (content (string-ascii 1000)))
  (let (
    (debate (unwrap! (map-get? Debates { debate-id: debate-id }) ERR_DEBATE_NOT_FOUND))
    (argument-id (+ (var-get argument-counter) u1))
    (current-block-height stacks-block-height)
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status debate) "active") ERR_DEBATE_NOT_ACTIVE)
    (asserts! (<= current-block-height (get ends-at debate)) ERR_DEBATE_EXPIRED)
    (asserts! (is-valid-position position) ERR_INVALID_POSITION)
    (asserts! (> (len content) u0) ERR_EMPTY_CONTENT)
    
    ;; Create argument
    (map-set Arguments
      { argument-id: argument-id }
      {
        debate-id: debate-id,
        author: tx-sender,
        position: position,
        content: content,
        submitted-at: current-block-height,
        votes-for: u0,
        votes-against: u0,
        quality-score: u50
      }
    )
    
    ;; Update or create participant record
    (let (
      (participant-record (map-get? DebateParticipants { debate-id: debate-id, participant: tx-sender }))
    )
      (match participant-record
        existing-record
        (map-set DebateParticipants
          { debate-id: debate-id, participant: tx-sender }
          {
            joined-at: (get joined-at existing-record),
            arguments-count: (+ (get arguments-count existing-record) u1),
            reputation-gain: (get reputation-gain existing-record)
          }
        )
        (map-set DebateParticipants
          { debate-id: debate-id, participant: tx-sender }
          {
            joined-at: current-block-height,
            arguments-count: u1,
            reputation-gain: u0
          }
        )
      )
    )
    
    ;; Update debate statistics
    (map-set Debates
      { debate-id: debate-id }
      (merge debate { total-arguments: (+ (get total-arguments debate) u1) })
    )
    
    ;; Update user reputation
    (update-user-reputation tx-sender u25 u0)
    
    (var-set argument-counter argument-id)
    (ok argument-id)
  )
)

;; Vote on an argument's quality
(define-public (vote-on-argument (argument-id uint) (support bool))
  (let (
    (argument (unwrap! (map-get? Arguments { argument-id: argument-id }) ERR_ARGUMENT_NOT_FOUND))
    (debate-id (get debate-id argument))
    (debate (unwrap! (map-get? Debates { debate-id: debate-id }) ERR_DEBATE_NOT_FOUND))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status debate) "active") ERR_DEBATE_NOT_ACTIVE)
    (asserts! (<= stacks-block-height (get ends-at debate)) ERR_DEBATE_EXPIRED)
    (asserts! (not (is-eq tx-sender (get author argument))) ERR_NOT_AUTHORIZED)
    
    ;; Update vote counts
    (if support
      (map-set Arguments
        { argument-id: argument-id }
        (merge argument { votes-for: (+ (get votes-for argument) u1) })
      )
      (map-set Arguments
        { argument-id: argument-id }
        (merge argument { votes-against: (+ (get votes-against argument) u1) })
      )
    )
    
    ;; Recalculate quality score
    (let (
      (updated-arg (unwrap! (map-get? Arguments { argument-id: argument-id }) ERR_ARGUMENT_NOT_FOUND))
      (new-quality-score (calculate-quality-score 
        (get votes-for updated-arg) 
        (get votes-against updated-arg)
      ))
    )
      (map-set Arguments
        { argument-id: argument-id }
        (merge updated-arg { quality-score: new-quality-score })
      )
    )
    
    (ok true)
  )
)

;; Close a debate (can be called by creator or when time expires)
(define-public (close-debate (debate-id uint))
  (let (
    (debate (unwrap! (map-get? Debates { debate-id: debate-id }) ERR_DEBATE_NOT_FOUND))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (or 
      (is-eq tx-sender (get creator debate))
      (> stacks-block-height (get ends-at debate))
    ) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status debate) "active") ERR_DEBATE_NOT_ACTIVE)
    
    ;; Update debate status
    (map-set Debates
      { debate-id: debate-id }
      (merge debate { status: "closed" })
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get debate information
(define-read-only (get-debate (debate-id uint))
  (map-get? Debates { debate-id: debate-id })
)

;; Get argument information
(define-read-only (get-argument (argument-id uint))
  (map-get? Arguments { argument-id: argument-id })
)

;; Get participant information
(define-read-only (get-participant-info (debate-id uint) (participant principal))
  (map-get? DebateParticipants { debate-id: debate-id, participant: participant })
)

;; Get user reputation
(define-read-only (get-user-reputation (user principal))
  (default-to 
    { total-debates: u0, total-arguments: u0, reputation-score: u0, tokens-earned: u0 }
    (map-get? UserReputation { user: user })
  )
)

;; Get current debate counter
(define-read-only (get-debate-counter)
  (var-get debate-counter)
)

;; Get current argument counter
(define-read-only (get-argument-counter)
  (var-get argument-counter)
)

;; Check if debate is active
(define-read-only (is-debate-active (debate-id uint))
  (match (map-get? Debates { debate-id: debate-id })
    debate (and 
      (is-eq (get status debate) "active")
      (<= stacks-block-height (get ends-at debate))
    )
    false
  )
)

;; Get debate statistics
(define-read-only (get-debate-stats (debate-id uint))
  (match (map-get? Debates { debate-id: debate-id })
    debate (some {
      total-participants: (get total-participants debate),
      total-arguments: (get total-arguments debate),
      time-remaining: (if (> (get ends-at debate) stacks-block-height) 
        (- (get ends-at debate) stacks-block-height) 
        u0
      ),
      status: (get status debate)
    })
    none
  )
)

;; Admin Functions

;; Toggle contract active state (emergency pause)
(define-public (toggle-contract-active)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set contract-active (not (var-get contract-active)))
    (ok (var-get contract-active))
  )
)

