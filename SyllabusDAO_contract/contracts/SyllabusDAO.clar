;; SyllabusDAO - Decentralized Curriculum Governance
;; Lets educators and stakeholders co-govern course design and pedagogy standards.

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED        (err u100))
(define-constant ERR-ALREADY-MEMBER        (err u101))
(define-constant ERR-NOT-MEMBER            (err u102))
(define-constant ERR-INVALID-PROPOSAL      (err u103))
(define-constant ERR-PROPOSAL-NOT-FOUND    (err u104))
(define-constant ERR-ALREADY-VOTED         (err u105))
(define-constant ERR-VOTING-CLOSED         (err u106))
(define-constant ERR-VOTING-OPEN           (err u107))
(define-constant ERR-PROPOSAL-EXECUTED     (err u108))
(define-constant ERR-QUORUM-NOT-MET        (err u109))
(define-constant ERR-PROPOSAL-REJECTED     (err u110))
(define-constant ERR-INVALID-AMOUNT        (err u111))
(define-constant ERR-COURSE-NOT-FOUND      (err u112))
(define-constant ERR-COURSE-LOCKED         (err u113))
(define-constant ERR-INSUFFICIENT-STAKE    (err u114))
(define-constant ERR-ALREADY-ENDORSED      (err u115))
(define-constant ERR-STAKE-LOCKED          (err u116))

;; Governance parameters (defaults)
(define-constant VOTING-PERIOD-BLOCKS      u1440)    ;; ~10 days at ~10 min/block
(define-constant MIN-PROPOSAL-STAKE        u1000000) ;; 1 STX in micro-STX
(define-constant QUORUM-PERCENT            u20)      ;; 20% of total voting power
(define-constant APPROVAL-PERCENT          u60)      ;; 60% yes votes to pass
(define-constant STAKE-LOCK-BLOCKS         u2880)    ;; ~20 days lock after unstake request

;; Proposal types
(define-constant PROPOSAL-TYPE-ADD-COURSE      u1)
(define-constant PROPOSAL-TYPE-UPDATE-COURSE   u2)
(define-constant PROPOSAL-TYPE-REMOVE-COURSE   u3)
(define-constant PROPOSAL-TYPE-ADD-STANDARD    u4)
(define-constant PROPOSAL-TYPE-UPDATE-STANDARD u5)
(define-constant PROPOSAL-TYPE-PARAM-CHANGE    u6)
(define-constant PROPOSAL-TYPE-GRANT           u7)

;; Member roles
(define-constant ROLE-EDUCATOR    u1)
(define-constant ROLE-STUDENT     u2)
(define-constant ROLE-STAKEHOLDER u3)
(define-constant ROLE-REVIEWER    u4)

;; ============================================================
;; DATA VARS
;; ============================================================

(define-data-var proposal-count   uint u0)
(define-data-var course-count     uint u0)
(define-data-var standard-count   uint u0)
(define-data-var member-count     uint u0)
(define-data-var total-staked     uint u0)
(define-data-var treasury-balance uint u0)

;; Governance tunable params stored on-chain
(define-data-var param-voting-period uint VOTING-PERIOD-BLOCKS)
(define-data-var param-quorum-pct    uint QUORUM-PERCENT)
(define-data-var param-approval-pct  uint APPROVAL-PERCENT)
(define-data-var param-min-stake     uint MIN-PROPOSAL-STAKE)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Member registry
(define-map members
  principal
  {
    role:            uint,
    stake:           uint,
    voting-power:    uint,
    joined-at:       uint,
    proposals-made:  uint,
    votes-cast:      uint,
    reputation:      uint,
    unstake-request: uint,  ;; block height of unstake request, 0 if none
    unstake-amount:  uint
  }
)

;; Proposals
(define-map proposals
  uint
  {
    id:              uint,
    proposer:        principal,
    proposal-type:   uint,
    title:           (string-ascii 100),
    description:     (string-ascii 500),
    target-id:       uint,   ;; course-id, standard-id, or 0 for generic
    param-key:       (string-ascii 50),
    param-value:     uint,
    grant-recipient: principal,
    grant-amount:    uint,
    votes-yes:       uint,
    votes-no:        uint,
    votes-abstain:   uint,
    start-block:     uint,
    end-block:       uint,
    executed:        bool,
    passed:          bool,
    cancelled:       bool
  }
)

;; Vote records - (proposal-id, voter) -> vote detail
(define-map vote-records
  { proposal-id: uint, voter: principal }
  {
    vote:     uint,  ;; 1=yes  2=no  3=abstain
    weight:   uint,
    voted-at: uint
  }
)

;; Course catalogue
(define-map courses
  uint
  {
    id:           uint,
    title:        (string-ascii 100),
    description:  (string-ascii 500),
    level:        (string-ascii 50),
    credits:      uint,
    creator:      principal,
    standard-ids: (list 10 uint),
    version:      uint,
    locked:       bool,
    created-at:   uint,
    updated-at:   uint,
    endorsements: uint
  }
)

;; Pedagogy standards
(define-map standards
  uint
  {
    id:          uint,
    title:       (string-ascii 100),
    description: (string-ascii 500),
    category:    (string-ascii 50),
    creator:     principal,
    version:     uint,
    active:      bool,
    created-at:  uint
  }
)

;; Track endorsements per course per member (one per member per course)
(define-map course-endorsements
  { course-id: uint, endorser: principal }
  bool
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-member (addr principal))
  (is-some (map-get? members addr))
)

(define-private (get-voting-power (addr principal))
  (match (map-get? members addr)
    m (get voting-power m)
    u0
  )
)

;; Recalculate voting power: stake * reputation multiplier (1x, 2x, or 3x)
(define-private (calc-voting-power (stake uint) (reputation uint))
  (let (
    (multiplier (if (>= reputation u100) u3
                  (if (>= reputation u50) u2
                    u1)))
  )
    (* stake multiplier)
  )
)

(define-private (is-voting-open (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (and
        (not (get cancelled p))
        (not (get executed p))
        (>= stacks-block-height (get start-block p))
        (<= stacks-block-height (get end-block p)))
    false
  )
)

(define-private (check-quorum (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (let (
        (total-votes   (+ (+ (get votes-yes p) (get votes-no p)) (get votes-abstain p)))
        (quorum-needed (/ (* (var-get total-staked) (var-get param-quorum-pct)) u100))
      )
        (>= total-votes quorum-needed)
      )
    false
  )
)

(define-private (check-approval (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (let (
        (yes   (get votes-yes p))
        (no    (get votes-no p))
        (total (+ yes no))
      )
        (if (is-eq total u0)
          false
          (>= (* yes u100) (* total (var-get param-approval-pct)))
        )
      )
    false
  )
)

;; Apply a governance parameter change by key name
(define-private (apply-param-change (key (string-ascii 50)) (value uint))
  (if (is-eq key "voting-period")
    (var-set param-voting-period value)
    (if (is-eq key "quorum-pct")
      (var-set param-quorum-pct value)
      (if (is-eq key "approval-pct")
        (var-set param-approval-pct value)
        (if (is-eq key "min-stake")
          (var-set param-min-stake value)
          false
        )
      )
    )
  )
)

;; Disburse a grant from the treasury
(define-private (apply-grant (recipient principal) (amount uint))
  (begin
    (asserts! (<= amount (var-get treasury-balance)) ERR-INVALID-AMOUNT)
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (ok true)
  )
)

;; ============================================================
;; MEMBERSHIP
;; ============================================================

;; Join the DAO with a chosen role (1=educator 2=student 3=stakeholder 4=reviewer)
(define-public (join-dao (role uint))
  (begin
    (asserts! (not (is-member tx-sender)) ERR-ALREADY-MEMBER)
    (asserts! (and (>= role u1) (<= role u4)) ERR-NOT-AUTHORIZED)
    (map-set members tx-sender {
      role:            role,
      stake:           u0,
      voting-power:    u0,
      joined-at:       stacks-block-height,
      proposals-made:  u0,
      votes-cast:      u0,
      reputation:      u10,
      unstake-request: u0,
      unstake-amount:  u0
    })
    (var-set member-count (+ (var-get member-count) u1))
    (ok true)
  )
)

;; Stake STX to gain voting power
(define-public (stake-tokens (amount uint))
  (let (
    (member (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
  )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (let (
      (new-stake (+ (get stake member) amount))
      (new-vp    (calc-voting-power new-stake (get reputation member)))
    )
      (map-set members tx-sender (merge member {
        stake:        new-stake,
        voting-power: new-vp
      }))
      (var-set total-staked (+ (var-get total-staked) amount))
      (ok new-stake)
    )
  )
)

;; Begin a time-locked unstake request
(define-public (request-unstake (amount uint))
  (let (
    (member (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
  )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= amount (get stake member)) ERR-INSUFFICIENT-STAKE)
    (asserts! (is-eq (get unstake-request member) u0) ERR-STAKE-LOCKED)
    (map-set members tx-sender (merge member {
      unstake-request: stacks-block-height,
      unstake-amount:  amount
    }))
    (ok true)
  )
)

;; Claim STX back after the lock period has elapsed
(define-public (finalize-unstake)
  (let (
    (member    (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
    (req-block (get unstake-request member))
    (amount    (get unstake-amount member))
  )
    (asserts! (> req-block u0) ERR-INVALID-AMOUNT)
    (asserts! (>= stacks-block-height (+ req-block STAKE-LOCK-BLOCKS)) ERR-STAKE-LOCKED)
    (let (
      (new-stake (- (get stake member) amount))
      (new-vp    (calc-voting-power new-stake (get reputation member)))
    )
      (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
      (map-set members tx-sender (merge member {
        stake:           new-stake,
        voting-power:    new-vp,
        unstake-request: u0,
        unstake-amount:  u0
      }))
      (var-set total-staked (- (var-get total-staked) amount))
      (ok amount)
    )
  )
)

;; ============================================================
;; PROPOSALS
;; ============================================================

;; Submit a governance proposal
(define-public (submit-proposal
    (proposal-type   uint)
    (title           (string-ascii 100))
    (description     (string-ascii 500))
    (target-id       uint)
    (param-key       (string-ascii 50))
    (param-value     uint)
    (grant-recipient principal)
    (grant-amount    uint))
  (let (
    (member (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
    (pid    (+ (var-get proposal-count) u1))
  )
    (asserts! (>= (get stake member) (var-get param-min-stake)) ERR-INSUFFICIENT-STAKE)
    (asserts! (and (>= proposal-type u1) (<= proposal-type u7)) ERR-INVALID-PROPOSAL)
    (asserts! (> (len title) u0) ERR-INVALID-PROPOSAL)
    (map-set proposals pid {
      id:              pid,
      proposer:        tx-sender,
      proposal-type:   proposal-type,
      title:           title,
      description:     description,
      target-id:       target-id,
      param-key:       param-key,
      param-value:     param-value,
      grant-recipient: grant-recipient,
      grant-amount:    grant-amount,
      votes-yes:       u0,
      votes-no:        u0,
      votes-abstain:   u0,
      start-block:     stacks-block-height,
      end-block:       (+ stacks-block-height (var-get param-voting-period)),
      executed:        false,
      passed:          false,
      cancelled:       false
    })
    (map-set members tx-sender (merge member {
      proposals-made: (+ (get proposals-made member) u1)
    }))
    (var-set proposal-count pid)
    (ok pid)
  )
)

;; Cast a vote: 1=yes  2=no  3=abstain
(define-public (cast-vote (proposal-id uint) (vote uint))
  (let (
    (member   (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    (vp       (get voting-power member))
  )
    (asserts! (is-voting-open proposal-id) ERR-VOTING-CLOSED)
    (asserts! (and (>= vote u1) (<= vote u3)) ERR-INVALID-PROPOSAL)
    (asserts! (is-none (map-get? vote-records { proposal-id: proposal-id, voter: tx-sender }))
              ERR-ALREADY-VOTED)
    (asserts! (> vp u0) ERR-INSUFFICIENT-STAKE)
    (map-set vote-records
      { proposal-id: proposal-id, voter: tx-sender }
      { vote: vote, weight: vp, voted-at: stacks-block-height }
    )
    (map-set proposals proposal-id
      (if (is-eq vote u1)
        (merge proposal { votes-yes:     (+ (get votes-yes proposal) vp) })
        (if (is-eq vote u2)
          (merge proposal { votes-no:      (+ (get votes-no proposal) vp) })
          (merge proposal { votes-abstain: (+ (get votes-abstain proposal) vp) })
        )
      )
    )
    (map-set members tx-sender (merge member {
      votes-cast: (+ (get votes-cast member) u1)
    }))
    (ok true)
  )
)

;; Execute a proposal after voting ends - applies on-chain effects
(define-public (execute-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (not (get executed proposal))  ERR-PROPOSAL-EXECUTED)
    (asserts! (not (get cancelled proposal)) ERR-PROPOSAL-EXECUTED)
    (asserts! (> stacks-block-height (get end-block proposal)) ERR-VOTING-OPEN)
    (asserts! (check-quorum proposal-id)   ERR-QUORUM-NOT-MET)
    (asserts! (check-approval proposal-id) ERR-PROPOSAL-REJECTED)
    (let (
      (ptype (get proposal-type proposal))
    )
      ;; Direct on-chain effects for param changes and grants;
      ;; course/standard mutations are gated by the passed proposal in their own functions.
      (if (is-eq ptype PROPOSAL-TYPE-PARAM-CHANGE)
        (begin (apply-param-change (get param-key proposal) (get param-value proposal)) true)
        (if (is-eq ptype PROPOSAL-TYPE-GRANT)
          (try! (apply-grant (get grant-recipient proposal) (get grant-amount proposal)))
          true
        )
      )
    )
    (map-set proposals proposal-id (merge proposal {
      executed: true,
      passed:   true
    }))
    (ok true)
  )
)

;; Cancel a proposal (proposer or contract owner only, before execution)
(define-public (cancel-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender (get proposer proposal))
                  (is-eq tx-sender CONTRACT-OWNER))
              ERR-NOT-AUTHORIZED)
    (asserts! (not (get executed proposal))  ERR-PROPOSAL-EXECUTED)
    (asserts! (not (get cancelled proposal)) ERR-PROPOSAL-EXECUTED)
    (map-set proposals proposal-id (merge proposal { cancelled: true }))
    (ok true)
  )
)

;; ============================================================
;; TREASURY
;; ============================================================

;; Anyone may fund the DAO treasury
(define-public (fund-treasury (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok (var-get treasury-balance))
  )
)

;; ============================================================
;; COURSE MANAGEMENT
;; ============================================================

;; Create a new course backed by an approved ADD-COURSE proposal
(define-public (create-course
    (title        (string-ascii 100))
    (description  (string-ascii 500))
    (level        (string-ascii 50))
    (credits      uint)
    (standard-ids (list 10 uint))
    (proposal-id  uint))
  (let (
    (member   (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    (cid      (+ (var-get course-count) u1))
  )
    (asserts! (get executed proposal) ERR-NOT-AUTHORIZED)
    (asserts! (get passed proposal)   ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get proposal-type proposal) PROPOSAL-TYPE-ADD-COURSE) ERR-INVALID-PROPOSAL)
    (asserts! (is-eq (get proposer proposal) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-PROPOSAL)
    (map-set courses cid {
      id:           cid,
      title:        title,
      description:  description,
      level:        level,
      credits:      credits,
      creator:      tx-sender,
      standard-ids: standard-ids,
      version:      u1,
      locked:       false,
      created-at:   stacks-block-height,
      updated-at:   stacks-block-height,
      endorsements: u0
    })
    (var-set course-count cid)
    (ok cid)
  )
)

;; Update course content - requires an approved UPDATE-COURSE proposal targeting this course
(define-public (update-course
    (course-id    uint)
    (title        (string-ascii 100))
    (description  (string-ascii 500))
    (level        (string-ascii 50))
    (credits      uint)
    (standard-ids (list 10 uint))
    (proposal-id  uint))
  (let (
    (course   (unwrap! (map-get? courses course-id) ERR-COURSE-NOT-FOUND))
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (not (get locked course))   ERR-COURSE-LOCKED)
    (asserts! (get executed proposal)     ERR-NOT-AUTHORIZED)
    (asserts! (get passed proposal)       ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get proposal-type proposal) PROPOSAL-TYPE-UPDATE-COURSE) ERR-INVALID-PROPOSAL)
    (asserts! (is-eq (get target-id proposal) course-id) ERR-INVALID-PROPOSAL)
    (map-set courses course-id (merge course {
      title:        title,
      description:  description,
      level:        level,
      credits:      credits,
      standard-ids: standard-ids,
      version:      (+ (get version course) u1),
      updated-at:   stacks-block-height
    }))
    (ok true)
  )
)

;; Lock (archive) a course via an approved REMOVE-COURSE proposal
(define-public (lock-course (course-id uint) (proposal-id uint))
  (let (
    (course   (unwrap! (map-get? courses course-id) ERR-COURSE-NOT-FOUND))
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (get executed proposal) ERR-NOT-AUTHORIZED)
    (asserts! (get passed proposal)   ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get proposal-type proposal) PROPOSAL-TYPE-REMOVE-COURSE) ERR-INVALID-PROPOSAL)
    (asserts! (is-eq (get target-id proposal) course-id) ERR-INVALID-PROPOSAL)
    (map-set courses course-id (merge course { locked: true }))
    (ok true)
  )
)

;; Endorse a course - any member may endorse once; boosts creator reputation
(define-public (endorse-course (course-id uint))
  (let (
    (course (unwrap! (map-get? courses course-id) ERR-COURSE-NOT-FOUND))
    (key    { course-id: course-id, endorser: tx-sender })
  )
    (asserts! (is-member tx-sender) ERR-NOT-MEMBER)
    (asserts! (not (get locked course)) ERR-COURSE-LOCKED)
    (asserts! (is-none (map-get? course-endorsements key)) ERR-ALREADY-ENDORSED)
    (map-set course-endorsements key true)
    (map-set courses course-id (merge course {
      endorsements: (+ (get endorsements course) u1)
    }))
    ;; Boost the course creator's reputation and recalculate their voting power
    (match (map-get? members (get creator course))
      creator-member
        (map-set members (get creator course)
          (merge creator-member {
            reputation:   (+ (get reputation creator-member) u1),
            voting-power: (calc-voting-power
                            (get stake creator-member)
                            (+ (get reputation creator-member) u1))
          }))
      false
    )
    (ok true)
  )
)

;; ============================================================
;; PEDAGOGY STANDARDS
;; ============================================================

;; Register a new pedagogy standard backed by an approved ADD-STANDARD proposal
(define-public (create-standard
    (title       (string-ascii 100))
    (description (string-ascii 500))
    (category    (string-ascii 50))
    (proposal-id uint))
  (let (
    (member   (unwrap! (map-get? members tx-sender) ERR-NOT-MEMBER))
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    (sid      (+ (var-get standard-count) u1))
  )
    (asserts! (get executed proposal) ERR-NOT-AUTHORIZED)
    (asserts! (get passed proposal)   ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get proposal-type proposal) PROPOSAL-TYPE-ADD-STANDARD) ERR-INVALID-PROPOSAL)
    (asserts! (is-eq (get proposer proposal) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-PROPOSAL)
    (map-set standards sid {
      id:          sid,
      title:       title,
      description: description,
      category:    category,
      creator:     tx-sender,
      version:     u1,
      active:      true,
      created-at:  stacks-block-height
    })
    (var-set standard-count sid)
    (ok sid)
  )
)

;; Update a standard backed by an approved UPDATE-STANDARD proposal
(define-public (update-standard
    (standard-id uint)
    (title       (string-ascii 100))
    (description (string-ascii 500))
    (category    (string-ascii 50))
    (proposal-id uint))
  (let (
    (standard (unwrap! (map-get? standards standard-id) ERR-COURSE-NOT-FOUND))
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (get active standard)   ERR-COURSE-LOCKED)
    (asserts! (get executed proposal) ERR-NOT-AUTHORIZED)
    (asserts! (get passed proposal)   ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get proposal-type proposal) PROPOSAL-TYPE-UPDATE-STANDARD) ERR-INVALID-PROPOSAL)
    (asserts! (is-eq (get target-id proposal) standard-id) ERR-INVALID-PROPOSAL)
    (map-set standards standard-id (merge standard {
      title:       title,
      description: description,
      category:    category,
      version:     (+ (get version standard) u1)
    }))
    (ok true)
  )
)

;; Deactivate a standard backed by an approved REMOVE-COURSE proposal (reused type)
(define-public (deactivate-standard (standard-id uint) (proposal-id uint))
  (let (
    (standard (unwrap! (map-get? standards standard-id) ERR-COURSE-NOT-FOUND))
    (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (get executed proposal) ERR-NOT-AUTHORIZED)
    (asserts! (get passed proposal)   ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get proposal-type proposal) PROPOSAL-TYPE-REMOVE-COURSE) ERR-INVALID-PROPOSAL)
    (asserts! (is-eq (get target-id proposal) standard-id) ERR-INVALID-PROPOSAL)
    (map-set standards standard-id (merge standard { active: false }))
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

(define-read-only (get-member (addr principal))
  (map-get? members addr)
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? vote-records { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-course (course-id uint))
  (map-get? courses course-id)
)

(define-read-only (get-standard (standard-id uint))
  (map-get? standards standard-id)
)

(define-read-only (get-dao-stats)
  {
    member-count:   (var-get member-count),
    proposal-count: (var-get proposal-count),
    course-count:   (var-get course-count),
    standard-count: (var-get standard-count),
    total-staked:   (var-get total-staked),
    treasury:       (var-get treasury-balance)
  }
)

(define-read-only (get-governance-params)
  {
    voting-period: (var-get param-voting-period),
    quorum-pct:    (var-get param-quorum-pct),
    approval-pct:  (var-get param-approval-pct),
    min-stake:     (var-get param-min-stake)
  }
)

(define-read-only (is-proposal-passing (proposal-id uint))
  {
    quorum-met:  (check-quorum proposal-id),
    approved:    (check-approval proposal-id),
    voting-open: (is-voting-open proposal-id)
  }
)

(define-read-only (has-endorsed (course-id uint) (addr principal))
  (default-to false
    (map-get? course-endorsements { course-id: course-id, endorser: addr }))
)
