;; title: FundScholar
;; version: 1.0.0
;; summary: Academic funding governance with proposal scoring, peer review mechanics, and transparent grant distribution
;; description: FundScholar enables decentralized academic grant management on Stacks.
;;              Researchers submit funding proposals that undergo structured peer review and scoring.
;;              Community members vote on proposals, and approved grants are distributed transparently.

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Proposal lifecycle statuses
(define-constant STATUS-PENDING u0)
(define-constant STATUS-UNDER-REVIEW u1)
(define-constant STATUS-APPROVED u2)
(define-constant STATUS-REJECTED u3)
(define-constant STATUS-FUNDED u4)

;; Peer review scoring bounds (inclusive)
(define-constant MIN-SCORE u1)
(define-constant MAX-SCORE u10)

;; Governance thresholds
(define-constant MIN-REVIEWS-REQUIRED u2)
;; Average score must be >= 6.0 (stored as score * 10, so threshold = 60)
(define-constant APPROVAL-SCORE-THRESHOLD u60)
(define-constant MIN-VOTES-REQUIRED u3)
;; At least 51% of votes must be in favour
(define-constant VOTE-APPROVAL-THRESHOLD u51)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-REVIEWED (err u102))
(define-constant ERR-NOT-A-REVIEWER (err u103))
(define-constant ERR-INVALID-SCORE (err u104))
(define-constant ERR-WRONG-STATUS (err u105))
(define-constant ERR-ALREADY-VOTED (err u106))
(define-constant ERR-INSUFFICIENT-FUNDS (err u107))
(define-constant ERR-ALREADY-REVIEWER (err u108))
(define-constant ERR-SELF-REVIEW (err u109))
(define-constant ERR-INVALID-AMOUNT (err u110))
(define-constant ERR-NOT-ENOUGH-REVIEWS (err u111))
(define-constant ERR-NOT-ENOUGH-VOTES (err u112))
(define-constant ERR-SCORE-THRESHOLD-NOT-MET (err u113))
(define-constant ERR-VOTE-THRESHOLD-NOT-MET (err u114))
(define-constant ERR-EMPTY-FIELD (err u115))

;; ============================================================
;; DATA VARIABLES
;; ============================================================

;; Monotonically increasing proposal ID counter
(define-data-var proposal-counter uint u0)

;; Total STX held in the contract treasury (in micro-STX)
(define-data-var total-treasury uint u0)

;; Total number of active reviewers added by the owner
(define-data-var reviewer-count uint u0)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Core proposal registry
(define-map proposals
  { proposal-id: uint }
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    requested-amount: uint,
    status: uint,
    total-score: uint,
    review-count: uint,
    vote-count: uint,
    votes-in-favour: uint,
    created-at: uint,
    funded-at: uint
  }
)

;; Allowlisted peer reviewers
(define-map reviewers
  { reviewer: principal }
  { active: bool, reviews-submitted: uint }
)

;; One review per (proposal, reviewer) pair
(define-map reviews
  { proposal-id: uint, reviewer: principal }
  {
    score: uint,
    comments: (string-ascii 500),
    submitted-at: uint
  }
)

;; One vote per (proposal, voter) pair
(define-map votes
  { proposal-id: uint, voter: principal }
  { in-favour: bool, voted-at: uint }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-active-reviewer (addr principal))
  (match (map-get? reviewers { reviewer: addr })
    reviewer-data (get active reviewer-data)
    false
  )
)

;; Returns (total-score * 10) / review-count - one decimal place without floats.
;; Example: total=35, count=5 -> 70 (represents an average of 7.0)
(define-private (calculate-average-score (total-score uint) (review-count uint))
  (if (is-eq review-count u0)
    u0
    (/ (* total-score u10) review-count)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS -OWNER / ADMIN
;; ============================================================

;; Add an address to the peer-reviewer allowlist
(define-public (add-reviewer (reviewer-addr principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? reviewers { reviewer: reviewer-addr })) ERR-ALREADY-REVIEWER)
    (map-set reviewers
      { reviewer: reviewer-addr }
      { active: true, reviews-submitted: u0 }
    )
    (var-set reviewer-count (+ (var-get reviewer-count) u1))
    (ok true)
  )
)

;; Deactivate a reviewer (their past reviews are preserved)
(define-public (remove-reviewer (reviewer-addr principal))
  (let ((reviewer-data (unwrap! (map-get? reviewers { reviewer: reviewer-addr }) ERR-NOT-A-REVIEWER)))
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (get active reviewer-data) ERR-NOT-A-REVIEWER)
    (map-set reviewers
      { reviewer: reviewer-addr }
      (merge reviewer-data { active: false })
    )
    (ok true)
  )
)

;; Advance a pending proposal into the peer-review phase
(define-public (open-for-review (proposal-id uint))
  (let ((proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND)))
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status proposal) STATUS-PENDING) ERR-WRONG-STATUS)
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: STATUS-UNDER-REVIEW })
    )
    (ok true)
  )
)

;; Approve a proposal once it satisfies both review-score and vote thresholds
(define-public (approve-proposal (proposal-id uint))
  (let (
    (proposal      (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (review-count  (get review-count proposal))
    (vote-count    (get vote-count proposal))
    (votes-favour  (get votes-in-favour proposal))
    (avg-score     (calculate-average-score (get total-score proposal) review-count))
  )
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status proposal) STATUS-UNDER-REVIEW) ERR-WRONG-STATUS)
    (asserts! (>= review-count MIN-REVIEWS-REQUIRED) ERR-NOT-ENOUGH-REVIEWS)
    (asserts! (>= vote-count MIN-VOTES-REQUIRED) ERR-NOT-ENOUGH-VOTES)
    (asserts! (>= avg-score APPROVAL-SCORE-THRESHOLD) ERR-SCORE-THRESHOLD-NOT-MET)
    ;; votes-favour / vote-count >= VOTE-APPROVAL-THRESHOLD / 100
    (asserts! (>= (* votes-favour u100) (* vote-count VOTE-APPROVAL-THRESHOLD)) ERR-VOTE-THRESHOLD-NOT-MET)
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: STATUS-APPROVED })
    )
    (ok true)
  )
)

;; Reject a proposal that is pending or under review
(define-public (reject-proposal (proposal-id uint))
  (let ((proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND)))
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts!
      (or (is-eq (get status proposal) STATUS-PENDING)
          (is-eq (get status proposal) STATUS-UNDER-REVIEW))
      ERR-WRONG-STATUS
    )
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: STATUS-REJECTED })
    )
    (ok true)
  )
)

;; Transfer the requested STX grant to the proposer from the contract treasury
(define-public (distribute-grant (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (amount   (get requested-amount proposal))
    (proposer (get proposer proposal))
  )
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status proposal) STATUS-APPROVED) ERR-WRONG-STATUS)
    (asserts! (>= (var-get total-treasury) amount) ERR-INSUFFICIENT-FUNDS)
    (try! (as-contract (stx-transfer? amount tx-sender proposer)))
    (var-set total-treasury (- (var-get total-treasury) amount))
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: STATUS-FUNDED, funded-at: stacks-block-height })
    )
    (ok amount)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS -RESEARCHERS
;; ============================================================

;; Submit a new academic funding proposal
(define-public (submit-proposal
    (title (string-ascii 100))
    (description (string-ascii 500))
    (requested-amount uint))
  (let ((new-id (+ (var-get proposal-counter) u1)))
    (asserts! (> (len title) u0) ERR-EMPTY-FIELD)
    (asserts! (> (len description) u0) ERR-EMPTY-FIELD)
    (asserts! (> requested-amount u0) ERR-INVALID-AMOUNT)
    (map-set proposals
      { proposal-id: new-id }
      {
        proposer:        tx-sender,
        title:           title,
        description:     description,
        requested-amount: requested-amount,
        status:          STATUS-PENDING,
        total-score:     u0,
        review-count:    u0,
        vote-count:      u0,
        votes-in-favour: u0,
        created-at:      stacks-block-height,
        funded-at:       u0
      }
    )
    (var-set proposal-counter new-id)
    (ok new-id)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS -PEER REVIEWERS
;; ============================================================

;; Submit a scored peer review for a proposal under review
(define-public (submit-review
    (proposal-id uint)
    (score uint)
    (comments (string-ascii 500)))
  (let (
    (proposal      (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (reviewer-data (unwrap! (map-get? reviewers { reviewer: tx-sender }) ERR-NOT-A-REVIEWER))
  )
    (asserts! (get active reviewer-data) ERR-NOT-A-REVIEWER)
    (asserts! (is-eq (get status proposal) STATUS-UNDER-REVIEW) ERR-WRONG-STATUS)
    (asserts! (not (is-eq tx-sender (get proposer proposal))) ERR-SELF-REVIEW)
    (asserts! (and (>= score MIN-SCORE) (<= score MAX-SCORE)) ERR-INVALID-SCORE)
    (asserts! (is-none (map-get? reviews { proposal-id: proposal-id, reviewer: tx-sender })) ERR-ALREADY-REVIEWED)
    ;; Record the review
    (map-set reviews
      { proposal-id: proposal-id, reviewer: tx-sender }
      { score: score, comments: comments, submitted-at: stacks-block-height }
    )
    ;; Update cumulative score on the proposal
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal {
        total-score:  (+ (get total-score proposal) score),
        review-count: (+ (get review-count proposal) u1)
      })
    )
    ;; Increment reviewer activity counter
    (map-set reviewers
      { reviewer: tx-sender }
      (merge reviewer-data { reviews-submitted: (+ (get reviews-submitted reviewer-data) u1) })
    )
    (ok true)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS -COMMUNITY GOVERNANCE
;; ============================================================

;; Cast a governance vote on a proposal that is under review.
;; Proposers cannot vote on their own proposals.
(define-public (cast-vote (proposal-id uint) (in-favour bool))
  (let ((proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND)))
    (asserts! (is-eq (get status proposal) STATUS-UNDER-REVIEW) ERR-WRONG-STATUS)
    (asserts! (not (is-eq tx-sender (get proposer proposal))) ERR-SELF-REVIEW)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR-ALREADY-VOTED)
    (map-set votes
      { proposal-id: proposal-id, voter: tx-sender }
      { in-favour: in-favour, voted-at: stacks-block-height }
    )
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal {
        vote-count:      (+ (get vote-count proposal) u1),
        votes-in-favour: (if in-favour
                           (+ (get votes-in-favour proposal) u1)
                           (get votes-in-favour proposal))
      })
    )
    (ok true)
  )
)

;; Deposit STX into the contract treasury to fund grants
(define-public (deposit-funds (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set total-treasury (+ (var-get total-treasury) amount))
    (ok amount)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

;; Retrieve full proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Retrieve a specific peer review
(define-read-only (get-review (proposal-id uint) (reviewer principal))
  (map-get? reviews { proposal-id: proposal-id, reviewer: reviewer })
)

;; Retrieve reviewer metadata
(define-read-only (get-reviewer-info (reviewer-addr principal))
  (map-get? reviewers { reviewer: reviewer-addr })
)

;; Retrieve a community member's vote on a proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Return the current average score for a proposal (scaled x10 for one decimal place)
;; e.g. return value 75 means an average score of 7.5
(define-read-only (get-proposal-score (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal (ok (calculate-average-score (get total-score proposal) (get review-count proposal)))
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; Check whether a proposal currently meets every approval criterion
(define-read-only (check-approval-eligibility (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
      (let (
        (review-count (get review-count proposal))
        (vote-count   (get vote-count proposal))
        (avg-score    (calculate-average-score (get total-score proposal) review-count))
        (votes-favour (get votes-in-favour proposal))
      )
        (ok {
          has-min-reviews:        (>= review-count MIN-REVIEWS-REQUIRED),
          has-min-votes:          (>= vote-count MIN-VOTES-REQUIRED),
          meets-score-threshold:  (>= avg-score APPROVAL-SCORE-THRESHOLD),
          meets-vote-threshold:   (>= (* votes-favour u100) (* vote-count VOTE-APPROVAL-THRESHOLD)),
          current-avg-score:      avg-score,
          vote-percentage:        (if (> vote-count u0)
                                    (/ (* votes-favour u100) vote-count)
                                    u0)
        })
      )
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; Current STX balance tracked in the treasury variable (micro-STX)
(define-read-only (get-treasury-balance)
  (var-get total-treasury)
)

;; Total proposals ever submitted
(define-read-only (get-proposal-count)
  (var-get proposal-counter)
)

;; Total reviewers registered (including inactive ones)
(define-read-only (get-reviewer-count)
  (var-get reviewer-count)
)

;; Address that deployed and controls this contract
(define-read-only (get-contract-owner)
  CONTRACT-OWNER
)
