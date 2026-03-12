;; Blockchain-Verified Copyright Arbitration Platform
;; A decentralized system for resolving creative ownership disputes through on-chain evidence

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-COPYRIGHT-EXISTS (err u101))
(define-constant ERR-COPYRIGHT-NOT-FOUND (err u102))
(define-constant ERR-DISPUTE-EXISTS (err u103))
(define-constant ERR-DISPUTE-NOT-FOUND (err u104))
(define-constant ERR-INVALID-STATUS (err u105))
(define-constant ERR-NOT-ARBITRATOR (err u106))
(define-constant ERR-ARBITRATOR-EXISTS (err u107))
(define-constant ERR-INSUFFICIENT-STAKE (err u108))
(define-constant ERR-EVIDENCE-NOT-FOUND (err u109))
(define-constant ERR-INVALID-DECISION (err u110))
(define-constant ERR-APPEAL-PERIOD-EXPIRED (err u111))
(define-constant ERR-NOT-DISPUTE-PARTY (err u112))

(define-constant MIN-ARBITRATOR-STAKE u1000000)
(define-constant APPEAL-WINDOW-BLOCKS u144)
(define-constant MAX-EVIDENCE-PER-DISPUTE u50)

;; Status codes
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-DISPUTED u2)
(define-constant STATUS-IN-ARBITRATION u3)
(define-constant STATUS-RESOLVED u4)
(define-constant STATUS-APPEALED u5)

;; Decision types
(define-constant DECISION-UPHOLD-ORIGINAL u1)
(define-constant DECISION-TRANSFER-RIGHTS u2)
(define-constant DECISION-SPLIT-RIGHTS u3)
(define-constant DECISION-INVALIDATE u4)

;; Data Variables
(define-data-var copyright-nonce uint u0)
(define-data-var dispute-nonce uint u0)
(define-data-var evidence-nonce uint u0)
(define-data-var arbitrator-count uint u0)

;; Data Maps

;; Copyright registration records
(define-map copyrights
  { copyright-id: uint }
  {
    owner: principal,
    work-title: (string-ascii 256),
    work-hash: (buff 32),
    description: (string-utf8 512),
    registration-block: uint,
    status: uint,
    metadata-uri: (string-ascii 256),
    category: (string-ascii 64)
  }
)

;; Dispute cases
(define-map disputes
  { dispute-id: uint }
  {
    copyright-id: uint,
    challenger: principal,
    claim-description: (string-utf8 512),
    filed-block: uint,
    status: uint,
    assigned-arbitrator: (optional principal),
    resolution-block: (optional uint),
    decision: (optional uint),
    decision-rationale: (optional (string-utf8 512))
  }
)

;; Arbitrator registry
(define-map arbitrators
  { arbitrator: principal }
  {
    stake-amount: uint,
    registration-block: uint,
    cases-resolved: uint,
    active: bool,
    reputation-score: uint
  }
)

;; Evidence submissions
(define-map evidence
  { evidence-id: uint }
  {
    dispute-id: uint,
    submitter: principal,
    evidence-hash: (buff 32),
    description: (string-utf8 512),
    submission-block: uint,
    evidence-type: (string-ascii 64),
    verified: bool
  }
)

;; Mapping copyright to disputes
(define-map copyright-disputes
  { copyright-id: uint, dispute-index: uint }
  { dispute-id: uint }
)

;; Mapping disputes to evidence count
(define-map dispute-evidence-count
  { dispute-id: uint }
  { count: uint }
)

;; Appeal records
(define-map appeals
  { dispute-id: uint }
  {
    appellant: principal,
    appeal-block: uint,
    appeal-reason: (string-utf8 512),
    secondary-arbitrator: (optional principal),
    final-decision: (optional uint)
  }
)

;; Read-only functions

(define-read-only (get-copyright (copyright-id uint))
  (map-get? copyrights { copyright-id: copyright-id })
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-arbitrator (arbitrator principal))
  (map-get? arbitrators { arbitrator: arbitrator })
)

(define-read-only (get-evidence (evidence-id uint))
  (map-get? evidence { evidence-id: evidence-id })
)

(define-read-only (get-copyright-nonce)
  (ok (var-get copyright-nonce))
)

(define-read-only (get-dispute-nonce)
  (ok (var-get dispute-nonce))
)

(define-read-only (get-arbitrator-count)
  (ok (var-get arbitrator-count))
)

(define-read-only (is-arbitrator (address principal))
  (match (map-get? arbitrators { arbitrator: address })
    arbitrator-data (ok (get active arbitrator-data))
    (ok false)
  )
)

(define-read-only (get-dispute-evidence-count (dispute-id uint))
  (match (map-get? dispute-evidence-count { dispute-id: dispute-id })
    data (ok (get count data))
    (ok u0)
  )
)

;; Public functions

;; Register a new copyright claim
(define-public (register-copyright 
  (work-title (string-ascii 256))
  (work-hash (buff 32))
  (description (string-utf8 512))
  (metadata-uri (string-ascii 256))
  (category (string-ascii 64))
)
  (let
    (
      (new-id (+ (var-get copyright-nonce) u1))
    )
    (map-set copyrights
      { copyright-id: new-id }
      {
        owner: tx-sender,
        work-title: work-title,
        work-hash: work-hash,
        description: description,
        registration-block: stacks-block-height,
        status: STATUS-ACTIVE,
        metadata-uri: metadata-uri,
        category: category
      }
    )
    (var-set copyright-nonce new-id)
    (ok new-id)
  )
)

;; File a dispute against a copyright claim
(define-public (file-dispute
  (copyright-id uint)
  (claim-description (string-utf8 512))
)
  (let
    (
      (copyright-data (unwrap! (map-get? copyrights { copyright-id: copyright-id }) ERR-COPYRIGHT-NOT-FOUND))
      (new-dispute-id (+ (var-get dispute-nonce) u1))
    )
    (asserts! (not (is-eq tx-sender (get owner copyright-data))) ERR-NOT-AUTHORIZED)
    (map-set disputes
      { dispute-id: new-dispute-id }
      {
        copyright-id: copyright-id,
        challenger: tx-sender,
        claim-description: claim-description,
        filed-block: stacks-block-height,
        status: STATUS-DISPUTED,
        assigned-arbitrator: none,
        resolution-block: none,
        decision: none,
        decision-rationale: none
      }
    )
    (map-set copyrights
      { copyright-id: copyright-id }
      (merge copyright-data { status: STATUS-DISPUTED })
    )
    (map-set dispute-evidence-count
      { dispute-id: new-dispute-id }
      { count: u0 }
    )
    (var-set dispute-nonce new-dispute-id)
    (ok new-dispute-id)
  )
)

;; Submit evidence for a dispute
(define-public (submit-evidence
  (dispute-id uint)
  (evidence-hash (buff 32))
  (description (string-utf8 512))
  (evidence-type (string-ascii 64))
)
  (let
    (
      (dispute-data (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
      (copyright-data (unwrap! (map-get? copyrights { copyright-id: (get copyright-id dispute-data) }) ERR-COPYRIGHT-NOT-FOUND))
      (current-evidence-count (unwrap! (get-dispute-evidence-count dispute-id) ERR-DISPUTE-NOT-FOUND))
      (new-evidence-id (+ (var-get evidence-nonce) u1))
    )
    (asserts! (< current-evidence-count MAX-EVIDENCE-PER-DISPUTE) ERR-INVALID-STATUS)
    (asserts! 
      (or 
        (is-eq tx-sender (get owner copyright-data))
        (is-eq tx-sender (get challenger dispute-data))
      )
      ERR-NOT-DISPUTE-PARTY
    )
    (map-set evidence
      { evidence-id: new-evidence-id }
      {
        dispute-id: dispute-id,
        submitter: tx-sender,
        evidence-hash: evidence-hash,
        description: description,
        submission-block: stacks-block-height,
        evidence-type: evidence-type,
        verified: false
      }
    )
    (map-set dispute-evidence-count
      { dispute-id: dispute-id }
      { count: (+ current-evidence-count u1) }
    )
    (var-set evidence-nonce new-evidence-id)
    (ok new-evidence-id)
  )
)

;; Register as an arbitrator
(define-public (register-arbitrator (stake-amount uint))
  (begin
    (asserts! (>= stake-amount MIN-ARBITRATOR-STAKE) ERR-INSUFFICIENT-STAKE)
    (asserts! (is-none (map-get? arbitrators { arbitrator: tx-sender })) ERR-ARBITRATOR-EXISTS)
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
    (map-set arbitrators
      { arbitrator: tx-sender }
      {
        stake-amount: stake-amount,
        registration-block: stacks-block-height,
        cases-resolved: u0,
        active: true,
        reputation-score: u100
      }
    )
    (var-set arbitrator-count (+ (var-get arbitrator-count) u1))
    (ok true)
  )
)

;; Assign an arbitrator to a dispute
(define-public (assign-arbitrator (dispute-id uint) (arbitrator principal))
  (let
    (
      (dispute-data (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
      (arbitrator-data (unwrap! (map-get? arbitrators { arbitrator: arbitrator }) ERR-NOT-ARBITRATOR))
    )
    (asserts! (get active arbitrator-data) ERR-NOT-ARBITRATOR)
    (asserts! (is-eq (get status dispute-data) STATUS-DISPUTED) ERR-INVALID-STATUS)
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute-data 
        { 
          assigned-arbitrator: (some arbitrator),
          status: STATUS-IN-ARBITRATION
        }
      )
    )
    (ok true)
  )
)

;; Resolve a dispute (arbitrator only)
(define-public (resolve-dispute
  (dispute-id uint)
  (decision uint)
  (rationale (string-utf8 512))
)
  (let
    (
      (dispute-data (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
      (arbitrator-data (unwrap! (map-get? arbitrators { arbitrator: tx-sender }) ERR-NOT-ARBITRATOR))
      (copyright-data (unwrap! (map-get? copyrights { copyright-id: (get copyright-id dispute-data) }) ERR-COPYRIGHT-NOT-FOUND))
    )
    (asserts! (is-eq (some tx-sender) (get assigned-arbitrator dispute-data)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status dispute-data) STATUS-IN-ARBITRATION) ERR-INVALID-STATUS)
    (asserts! 
      (or 
        (is-eq decision DECISION-UPHOLD-ORIGINAL)
        (or
          (is-eq decision DECISION-TRANSFER-RIGHTS)
          (or
            (is-eq decision DECISION-SPLIT-RIGHTS)
            (is-eq decision DECISION-INVALIDATE)
          )
        )
      )
      ERR-INVALID-DECISION
    )
    
    ;; Update dispute with resolution
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute-data
        {
          status: STATUS-RESOLVED,
          resolution-block: (some stacks-block-height),
          decision: (some decision),
          decision-rationale: (some rationale)
        }
      )
    )
    
    ;; Update copyright based on decision
    (if (is-eq decision DECISION-TRANSFER-RIGHTS)
      (map-set copyrights
        { copyright-id: (get copyright-id dispute-data) }
        (merge copyright-data 
          { 
            owner: (get challenger dispute-data),
            status: STATUS-RESOLVED
          }
        )
      )
      (map-set copyrights
        { copyright-id: (get copyright-id dispute-data) }
        (merge copyright-data { status: STATUS-RESOLVED })
      )
    )
    
    ;; Update arbitrator stats
    (map-set arbitrators
      { arbitrator: tx-sender }
      (merge arbitrator-data
        {
          cases-resolved: (+ (get cases-resolved arbitrator-data) u1),
          reputation-score: (+ (get reputation-score arbitrator-data) u10)
        }
      )
    )
    
    (ok true)
  )
)

;; Appeal a dispute resolution
(define-public (appeal-dispute
  (dispute-id uint)
  (appeal-reason (string-utf8 512))
)
  (let
    (
      (dispute-data (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
      (copyright-data (unwrap! (map-get? copyrights { copyright-id: (get copyright-id dispute-data) }) ERR-COPYRIGHT-NOT-FOUND))
      (resolution-block (unwrap! (get resolution-block dispute-data) ERR-INVALID-STATUS))
    )
    (asserts! (is-eq (get status dispute-data) STATUS-RESOLVED) ERR-INVALID-STATUS)
    (asserts! 
      (or
        (is-eq tx-sender (get owner copyright-data))
        (is-eq tx-sender (get challenger dispute-data))
      )
      ERR-NOT-DISPUTE-PARTY
    )
    (asserts! (<= (- stacks-block-height resolution-block) APPEAL-WINDOW-BLOCKS) ERR-APPEAL-PERIOD-EXPIRED)
    
    (map-set appeals
      { dispute-id: dispute-id }
      {
        appellant: tx-sender,
        appeal-block: stacks-block-height,
        appeal-reason: appeal-reason,
        secondary-arbitrator: none,
        final-decision: none
      }
    )
    
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute-data { status: STATUS-APPEALED })
    )
    
    (ok true)
  )
)

;; Verify evidence (arbitrator only)
(define-public (verify-evidence (evidence-id uint))
  (let
    (
      (evidence-data (unwrap! (map-get? evidence { evidence-id: evidence-id }) ERR-EVIDENCE-NOT-FOUND))
      (dispute-data (unwrap! (map-get? disputes { dispute-id: (get dispute-id evidence-data) }) ERR-DISPUTE-NOT-FOUND))
    )
    (asserts! (is-eq (some tx-sender) (get assigned-arbitrator dispute-data)) ERR-NOT-AUTHORIZED)
    (map-set evidence
      { evidence-id: evidence-id }
      (merge evidence-data { verified: true })
    )
    (ok true)
  )
)

;; Deactivate arbitrator status
(define-public (deactivate-arbitrator)
  (let
    (
      (arbitrator-data (unwrap! (map-get? arbitrators { arbitrator: tx-sender }) ERR-NOT-ARBITRATOR))
    )
    (map-set arbitrators
      { arbitrator: tx-sender }
      (merge arbitrator-data { active: false })
    )
    (ok true)
  )
)

;; Reactivate arbitrator status
(define-public (reactivate-arbitrator)
  (let
    (
      (arbitrator-data (unwrap! (map-get? arbitrators { arbitrator: tx-sender }) ERR-NOT-ARBITRATOR))
    )
    (map-set arbitrators
      { arbitrator: tx-sender }
      (merge arbitrator-data { active: true })
    )
    (ok true)
  )
)

;; Update copyright metadata
(define-public (update-copyright-metadata
  (copyright-id uint)
  (metadata-uri (string-ascii 256))
)
  (let
    (
      (copyright-data (unwrap! (map-get? copyrights { copyright-id: copyright-id }) ERR-COPYRIGHT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get owner copyright-data)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status copyright-data) STATUS-ACTIVE) ERR-INVALID-STATUS)
    (map-set copyrights
      { copyright-id: copyright-id }
      (merge copyright-data { metadata-uri: metadata-uri })
    )
    (ok true)
  )
)

;; title: copyright-arbitration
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

