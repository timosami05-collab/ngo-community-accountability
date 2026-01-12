;; NGO-Community Accountability Contract
;; Establishes transparent, enforceable agreements between NGOs and communities
;; Tracks deliverables, manages funds, and maintains reputation scores

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-agreement-not-found (err u101))
(define-constant err-agreement-exists (err u102))
(define-constant err-invalid-party (err u103))
(define-constant err-already-funded (err u104))
(define-constant err-not-funded (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-deliverable-not-found (err u107))
(define-constant err-already-completed (err u108))
(define-constant err-invalid-amount (err u109))
(define-constant err-agreement-not-active (err u110))
(define-constant err-deadline-passed (err u111))
(define-constant err-complaint-not-found (err u112))
(define-constant err-invalid-resolution (err u113))
(define-constant err-reputation-not-found (err u114))
(define-constant err-invalid-status (err u115))

;; Agreement status constants
(define-constant status-draft u0)
(define-constant status-active u1)
(define-constant status-completed u2)
(define-constant status-disputed u3)
(define-constant status-cancelled u4)

;; Data Variables
(define-data-var agreement-nonce uint u0)
(define-data-var deliverable-nonce uint u0)
(define-data-var complaint-nonce uint u0)

;; Data Maps
(define-map agreements
  uint
  {
    ngo: principal,
    community: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    total-budget: uint,
    funded-amount: uint,
    disbursed-amount: uint,
    start-block: uint,
    end-block: uint,
    status: uint,
    created-at: uint,
    completed-at: uint
  }
)

(define-map deliverables
  { agreement-id: uint, deliverable-id: uint }
  {
    description: (string-ascii 300),
    responsible-party: principal,
    amount-allocated: uint,
    completion-deadline: uint,
    is-completed: bool,
    verified-by: (optional principal),
    completed-at: uint,
    evidence-hash: (optional (string-ascii 64))
  }
)

(define-map agreement-deliverable-count
  uint
  uint
)

(define-map reputation-scores
  principal
  {
    total-agreements: uint,
    completed-agreements: uint,
    total-value-managed: uint,
    disputes-filed: uint,
    disputes-against: uint,
    score: uint
  }
)

(define-map complaints
  uint
  {
    agreement-id: uint,
    filed-by: principal,
    against: principal,
    reason: (string-ascii 500),
    evidence: (string-ascii 64),
    filed-at: uint,
    resolved: bool,
    resolution: (optional (string-ascii 300)),
    resolved-at: uint
  }
)

(define-map agreement-participants
  { participant: principal, agreement-id: uint }
  bool
)

;; Private Functions
(define-private (is-agreement-party (agreement-id uint) (caller principal))
  (match (map-get? agreements agreement-id)
    agreement (or 
      (is-eq caller (get ngo agreement))
      (is-eq caller (get community agreement))
    )
    false
  )
)

(define-private (get-other-party (agreement-id uint) (caller principal))
  (match (map-get? agreements agreement-id)
    agreement 
      (if (is-eq caller (get ngo agreement))
        (some (get community agreement))
        (if (is-eq caller (get community agreement))
          (some (get ngo agreement))
          none
        )
      )
    none
  )
)

(define-private (calculate-reputation-score (total-agreements uint) (completed-agreements uint) (disputes-filed uint) (disputes-against uint))
  (let
    (
      (completion-rate (if (> total-agreements u0)
        (/ (* completed-agreements u100) total-agreements)
        u0
      ))
      (dispute-penalty (* disputes-against u10))
      (base-score (if (>= completion-rate dispute-penalty)
        (- completion-rate dispute-penalty)
        u0
      ))
    )
    base-score
  )
)

(define-private (update-participant-mapping (agreement-id uint) (ngo principal) (community principal))
  (begin
    (map-set agreement-participants { participant: ngo, agreement-id: agreement-id } true)
    (map-set agreement-participants { participant: community, agreement-id: agreement-id } true)
    true
  )
)

;; Public Functions

;; Create a new agreement between NGO and community
(define-public (create-agreement
  (community principal)
  (title (string-ascii 100))
  (description (string-ascii 500))
  (total-budget uint)
  (duration-blocks uint)
)
  (let
    (
      (new-agreement-id (+ (var-get agreement-nonce) u1))
      (current-block stacks-block-height)
    )
    (asserts! (> total-budget u0) err-invalid-amount)
    (asserts! (> duration-blocks u0) err-invalid-amount)
    (asserts! (not (is-eq tx-sender community)) err-invalid-party)
    
    (map-set agreements new-agreement-id {
      ngo: tx-sender,
      community: community,
      title: title,
      description: description,
      total-budget: total-budget,
      funded-amount: u0,
      disbursed-amount: u0,
      start-block: current-block,
      end-block: (+ current-block duration-blocks),
      status: status-draft,
      created-at: current-block,
      completed-at: u0
    })
    
    (update-participant-mapping new-agreement-id tx-sender community)
    (var-set agreement-nonce new-agreement-id)
    (ok new-agreement-id)
  )
)

;; Add deliverable to an agreement
(define-public (add-deliverable
  (agreement-id uint)
  (description (string-ascii 300))
  (responsible-party principal)
  (amount-allocated uint)
  (completion-deadline uint)
)
  (let
    (
      (agreement (unwrap! (map-get? agreements agreement-id) err-agreement-not-found))
      (current-deliverable-count (default-to u0 (map-get? agreement-deliverable-count agreement-id)))
      (new-deliverable-id (+ current-deliverable-count u1))
    )
    (asserts! (is-agreement-party agreement-id tx-sender) err-not-authorized)
    (asserts! (or 
      (is-eq responsible-party (get ngo agreement))
      (is-eq responsible-party (get community agreement))
    ) err-invalid-party)
    (asserts! (> amount-allocated u0) err-invalid-amount)
    (asserts! (> completion-deadline stacks-block-height) err-deadline-passed)
    
    (map-set deliverables 
      { agreement-id: agreement-id, deliverable-id: new-deliverable-id }
      {
        description: description,
        responsible-party: responsible-party,
        amount-allocated: amount-allocated,
        completion-deadline: completion-deadline,
        is-completed: false,
        verified-by: none,
        completed-at: u0,
        evidence-hash: none
      }
    )
    
    (map-set agreement-deliverable-count agreement-id new-deliverable-id)
    (ok new-deliverable-id)
  )
)

;; Fund an agreement
(define-public (fund-agreement (agreement-id uint) (amount uint))
  (let
    (
      (agreement (unwrap! (map-get? agreements agreement-id) err-agreement-not-found))
      (current-funded (get funded-amount agreement))
    )
    (asserts! (is-eq tx-sender (get ngo agreement)) err-not-authorized)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= (+ current-funded amount) (get total-budget agreement)) err-invalid-amount)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set agreements agreement-id
      (merge agreement {
        funded-amount: (+ current-funded amount),
        status: (if (is-eq (+ current-funded amount) (get total-budget agreement))
          status-active
          (get status agreement)
        )
      })
    )
    
    (ok true)
  )
)

;; Mark deliverable as complete
(define-public (mark-deliverable-complete
  (agreement-id uint)
  (deliverable-id uint)
  (evidence-hash (string-ascii 64))
)
  (let
    (
      (agreement (unwrap! (map-get? agreements agreement-id) err-agreement-not-found))
      (deliverable (unwrap! (map-get? deliverables { agreement-id: agreement-id, deliverable-id: deliverable-id }) err-deliverable-not-found))
    )
    (asserts! (is-eq tx-sender (get responsible-party deliverable)) err-not-authorized)
    (asserts! (not (get is-completed deliverable)) err-already-completed)
    (asserts! (<= stacks-block-height (get completion-deadline deliverable)) err-deadline-passed)
    (asserts! (is-eq (get status agreement) status-active) err-agreement-not-active)
    
    (map-set deliverables
      { agreement-id: agreement-id, deliverable-id: deliverable-id }
      (merge deliverable {
        is-completed: true,
        completed-at: stacks-block-height,
        evidence-hash: (some evidence-hash)
      })
    )
    
    (ok true)
  )
)

;; Verify and release funds for completed deliverable
(define-public (release-funds
  (agreement-id uint)
  (deliverable-id uint)
)
  (let
    (
      (agreement (unwrap! (map-get? agreements agreement-id) err-agreement-not-found))
      (deliverable (unwrap! (map-get? deliverables { agreement-id: agreement-id, deliverable-id: deliverable-id }) err-deliverable-not-found))
      (other-party (unwrap! (get-other-party agreement-id tx-sender) err-invalid-party))
      (amount (get amount-allocated deliverable))
      (current-disbursed (get disbursed-amount agreement))
    )
    (asserts! (is-agreement-party agreement-id tx-sender) err-not-authorized)
    (asserts! (not (is-eq tx-sender (get responsible-party deliverable))) err-not-authorized)
    (asserts! (get is-completed deliverable) err-invalid-status)
    (asserts! (is-none (get verified-by deliverable)) err-already-completed)
    (asserts! (>= (get funded-amount agreement) (+ current-disbursed amount)) err-insufficient-funds)
    
    (try! (as-contract (stx-transfer? amount tx-sender (get responsible-party deliverable))))
    
    (map-set deliverables
      { agreement-id: agreement-id, deliverable-id: deliverable-id }
      (merge deliverable {
        verified-by: (some tx-sender)
      })
    )
    
    (map-set agreements agreement-id
      (merge agreement {
        disbursed-amount: (+ current-disbursed amount)
      })
    )
    
    (ok true)
  )
)

;; File a complaint
(define-public (file-complaint
  (agreement-id uint)
  (reason (string-ascii 500))
  (evidence (string-ascii 64))
)
  (let
    (
      (agreement (unwrap! (map-get? agreements agreement-id) err-agreement-not-found))
      (other-party (unwrap! (get-other-party agreement-id tx-sender) err-invalid-party))
      (new-complaint-id (+ (var-get complaint-nonce) u1))
    )
    (asserts! (is-agreement-party agreement-id tx-sender) err-not-authorized)
    (asserts! (is-eq (get status agreement) status-active) err-agreement-not-active)
    
    (map-set complaints new-complaint-id {
      agreement-id: agreement-id,
      filed-by: tx-sender,
      against: other-party,
      reason: reason,
      evidence: evidence,
      filed-at: stacks-block-height,
      resolved: false,
      resolution: none,
      resolved-at: u0
    })
    
    (map-set agreements agreement-id
      (merge agreement { status: status-disputed })
    )
    
    (var-set complaint-nonce new-complaint-id)
    (ok new-complaint-id)
  )
)

;; Resolve dispute
(define-public (resolve-dispute
  (complaint-id uint)
  (resolution (string-ascii 300))
  (new-status uint)
)
  (let
    (
      (complaint (unwrap! (map-get? complaints complaint-id) err-complaint-not-found))
      (agreement (unwrap! (map-get? agreements (get agreement-id complaint)) err-agreement-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
    (asserts! (not (get resolved complaint)) err-already-completed)
    (asserts! (or (is-eq new-status status-active) (is-eq new-status status-cancelled)) err-invalid-resolution)
    
    (map-set complaints complaint-id
      (merge complaint {
        resolved: true,
        resolution: (some resolution),
        resolved-at: stacks-block-height
      })
    )
    
    (map-set agreements (get agreement-id complaint)
      (merge agreement { status: new-status })
    )
    
    (ok true)
  )
)

;; Update reputation score
(define-public (update-reputation (participant principal) (agreement-id uint))
  (let
    (
      (agreement (unwrap! (map-get? agreements agreement-id) err-agreement-not-found))
      (current-reputation (default-to 
        { total-agreements: u0, completed-agreements: u0, total-value-managed: u0, disputes-filed: u0, disputes-against: u0, score: u0 }
        (map-get? reputation-scores participant)
      ))
      (is-completed (is-eq (get status agreement) status-completed))
      (new-total-agreements (+ (get total-agreements current-reputation) u1))
      (new-completed-agreements (if is-completed
        (+ (get completed-agreements current-reputation) u1)
        (get completed-agreements current-reputation)
      ))
      (new-total-value (+ (get total-value-managed current-reputation) (get total-budget agreement)))
    )
    (asserts! (is-agreement-party agreement-id participant) err-not-authorized)
    
    (map-set reputation-scores participant {
      total-agreements: new-total-agreements,
      completed-agreements: new-completed-agreements,
      total-value-managed: new-total-value,
      disputes-filed: (get disputes-filed current-reputation),
      disputes-against: (get disputes-against current-reputation),
      score: (calculate-reputation-score 
        new-total-agreements 
        new-completed-agreements 
        (get disputes-filed current-reputation)
        (get disputes-against current-reputation)
      )
    })
    
    (ok true)
  )
)

;; Complete agreement
(define-public (complete-agreement (agreement-id uint))
  (let
    (
      (agreement (unwrap! (map-get? agreements agreement-id) err-agreement-not-found))
    )
    (asserts! (is-agreement-party agreement-id tx-sender) err-not-authorized)
    (asserts! (is-eq (get status agreement) status-active) err-agreement-not-active)
    (asserts! (>= (get disbursed-amount agreement) (get total-budget agreement)) err-invalid-status)
    
    (map-set agreements agreement-id
      (merge agreement {
        status: status-completed,
        completed-at: stacks-block-height
      })
    )
    
    (try! (update-reputation (get ngo agreement) agreement-id))
    (try! (update-reputation (get community agreement) agreement-id))
    
    (ok true)
  )
)

;; Read-only functions

(define-read-only (get-agreement (agreement-id uint))
  (ok (map-get? agreements agreement-id))
)

(define-read-only (get-deliverable (agreement-id uint) (deliverable-id uint))
  (ok (map-get? deliverables { agreement-id: agreement-id, deliverable-id: deliverable-id }))
)

(define-read-only (get-deliverable-count (agreement-id uint))
  (ok (default-to u0 (map-get? agreement-deliverable-count agreement-id)))
)

(define-read-only (get-reputation (participant principal))
  (ok (map-get? reputation-scores participant))
)

(define-read-only (get-complaint (complaint-id uint))
  (ok (map-get? complaints complaint-id))
)

(define-read-only (calculate-completion-rate (agreement-id uint))
  (let
    (
      (agreement (unwrap! (map-get? agreements agreement-id) err-agreement-not-found))
      (funded (get funded-amount agreement))
      (disbursed (get disbursed-amount agreement))
    )
    (ok (if (> funded u0)
      (/ (* disbursed u100) funded)
      u0
    ))
  )
)

(define-read-only (is-participant (participant principal) (agreement-id uint))
  (ok (default-to false (map-get? agreement-participants { participant: participant, agreement-id: agreement-id })))
)

(define-read-only (get-agreement-status (agreement-id uint))
  (match (map-get? agreements agreement-id)
    agreement (ok (get status agreement))
    err-agreement-not-found
  )
)

(define-read-only (get-total-agreements)
  (ok (var-get agreement-nonce))
)

(define-read-only (get-total-complaints)
  (ok (var-get complaint-nonce))
)

;; title: ngo-community-contract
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

