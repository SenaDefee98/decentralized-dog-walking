;; Walker Registry Smart Contract
;; Manages dog walker profiles, availability, ratings, bookings, and payments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-rating (err u104))
(define-constant err-invalid-rate (err u105))
(define-constant err-walker-not-available (err u106))
(define-constant err-booking-not-found (err u107))
(define-constant err-booking-already-completed (err u108))
(define-constant err-insufficient-payment (err u109))

;; Data Variables
(define-data-var walker-id-nonce uint u0)
(define-data-var booking-id-nonce uint u0)
(define-data-var platform-fee-percentage uint u10) ;; 10% platform fee

;; Booking Status
(define-constant status-pending u1)
(define-constant status-confirmed u2)
(define-constant status-in-progress u3)
(define-constant status-completed u4)
(define-constant status-cancelled u5)

;; Data Maps
(define-map walkers
  { walker-id: uint }
  {
    wallet: principal,
    name: (string-utf8 100),
    bio: (string-utf8 500),
    experience-years: uint,
    service-area: (string-utf8 100),
    rate-per-30min: uint,
    is-available: bool,
    is-verified: bool,
    background-check-date: uint,
    total-walks: uint,
    total-ratings: uint,
    rating-sum: uint,
    average-rating: uint,
    reliability-score: uint,
    total-earned: uint,
    registered-at: uint,
    updated-at: uint
  }
)

(define-map walker-by-wallet
  { wallet: principal }
  { walker-id: uint }
)

(define-map walker-certifications
  { walker-id: uint, cert-type: (string-ascii 50) }
  {
    certification-name: (string-utf8 100),
    issuing-body: (string-utf8 100),
    issued-date: uint,
    expiry-date: uint,
    is-verified: bool
  }
)

(define-map bookings
  { booking-id: uint }
  {
    walker-id: uint,
    owner: principal,
    dog-name: (string-utf8 50),
    walk-duration-minutes: uint,
    total-amount: uint,
    platform-fee: uint,
    walker-payment: uint,
    status: uint,
    scheduled-at: uint,
    started-at: uint,
    completed-at: uint,
    gps-start-location: (string-utf8 100),
    gps-end-location: (string-utf8 100),
    distance-walked: uint,
    photo-hash: (string-ascii 64),
    notes: (string-utf8 500),
    created-at: uint
  }
)

(define-map booking-ratings
  { booking-id: uint }
  {
    rating: uint,
    review: (string-utf8 500),
    rated-at: uint
  }
)

(define-map walker-availability
  { walker-id: uint, date: uint }
  {
    available-slots: uint,
    booked-slots: uint
  }
)

(define-map walker-earnings
  { walker-id: uint }
  {
    total-earned: uint,
    total-withdrawn: uint,
    pending-balance: uint,
    total-walks-completed: uint
  }
)

(define-map escrow-funds
  { booking-id: uint }
  {
    amount: uint,
    deposited-by: principal,
    deposited-at: uint,
    is-released: bool
  }
)

;; Read-Only Functions

(define-read-only (get-walker (walker-id uint))
  (map-get? walkers { walker-id: walker-id })
)

(define-read-only (get-walker-by-wallet (wallet principal))
  (match (map-get? walker-by-wallet { wallet: wallet })
    walker-info (map-get? walkers { walker-id: (get walker-id walker-info) })
    none
  )
)

(define-read-only (get-booking (booking-id uint))
  (map-get? bookings { booking-id: booking-id })
)

(define-read-only (get-booking-rating (booking-id uint))
  (map-get? booking-ratings { booking-id: booking-id })
)

(define-read-only (get-walker-certification (walker-id uint) (cert-type (string-ascii 50)))
  (map-get? walker-certifications { walker-id: walker-id, cert-type: cert-type })
)

(define-read-only (get-walker-availability (walker-id uint) (date uint))
  (map-get? walker-availability { walker-id: walker-id, date: date })
)

(define-read-only (get-walker-earnings (walker-id uint))
  (map-get? walker-earnings { walker-id: walker-id })
)

(define-read-only (get-escrow (booking-id uint))
  (map-get? escrow-funds { booking-id: booking-id })
)

(define-read-only (calculate-booking-cost (rate-per-30min uint) (duration-minutes uint))
  (let
    (
      (slots (/ (+ duration-minutes u29) u30))
      (total (/ (* rate-per-30min duration-minutes) u30))
      (fee (/ (* total (var-get platform-fee-percentage)) u100))
      (walker-payment (- total fee))
    )
    (ok { total: total, platform-fee: fee, walker-payment: walker-payment })
  )
)

;; Public Functions

;; Register as a walker
(define-public (register-walker (name (string-utf8 100)) (bio (string-utf8 500))
                                (experience-years uint) (service-area (string-utf8 100))
                                (rate-per-30min uint))
  (let
    (
      (new-walker-id (+ (var-get walker-id-nonce) u1))
    )
    (asserts! (is-none (map-get? walker-by-wallet { wallet: tx-sender })) err-already-exists)
    (asserts! (> rate-per-30min u0) err-invalid-rate)
    
    (map-set walkers
      { walker-id: new-walker-id }
      {
        wallet: tx-sender,
        name: name,
        bio: bio,
        experience-years: experience-years,
        service-area: service-area,
        rate-per-30min: rate-per-30min,
        is-available: true,
        is-verified: false,
        background-check-date: u0,
        total-walks: u0,
        total-ratings: u0,
        rating-sum: u0,
        average-rating: u0,
        reliability-score: u100,
        total-earned: u0,
        registered-at: stacks-block-height,
        updated-at: stacks-block-height
      }
    )
    
    (map-set walker-by-wallet
      { wallet: tx-sender }
      { walker-id: new-walker-id }
    )
    
    (map-set walker-earnings
      { walker-id: new-walker-id }
      {
        total-earned: u0,
        total-withdrawn: u0,
        pending-balance: u0,
        total-walks-completed: u0
      }
    )
    
    (var-set walker-id-nonce new-walker-id)
    (ok new-walker-id)
  )
)

;; Update walker profile
(define-public (update-walker-profile (bio (string-utf8 500)) (service-area (string-utf8 100))
                                     (rate-per-30min uint))
  (let
    (
      (walker-info (unwrap! (map-get? walker-by-wallet { wallet: tx-sender }) err-not-found))
      (walker-id (get walker-id walker-info))
      (walker-data (unwrap! (map-get? walkers { walker-id: walker-id }) err-not-found))
    )
    (asserts! (> rate-per-30min u0) err-invalid-rate)
    
    (map-set walkers
      { walker-id: walker-id }
      (merge walker-data {
        bio: bio,
        service-area: service-area,
        rate-per-30min: rate-per-30min,
        updated-at: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Toggle walker availability
(define-public (toggle-availability)
  (let
    (
      (walker-info (unwrap! (map-get? walker-by-wallet { wallet: tx-sender }) err-not-found))
      (walker-id (get walker-id walker-info))
      (walker-data (unwrap! (map-get? walkers { walker-id: walker-id }) err-not-found))
    )
    (map-set walkers
      { walker-id: walker-id }
      (merge walker-data {
        is-available: (not (get is-available walker-data)),
        updated-at: stacks-block-height
      })
    )
    (ok (not (get is-available walker-data)))
  )
)

;; Verify walker (owner only)
(define-public (verify-walker (walker-id uint) (background-check-date uint))
  (let
    (
      (walker-data (unwrap! (map-get? walkers { walker-id: walker-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set walkers
      { walker-id: walker-id }
      (merge walker-data {
        is-verified: true,
        background-check-date: background-check-date,
        updated-at: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Add certification
(define-public (add-certification (cert-type (string-ascii 50)) (certification-name (string-utf8 100))
                                  (issuing-body (string-utf8 100)) (issued-date uint) (expiry-date uint))
  (let
    (
      (walker-info (unwrap! (map-get? walker-by-wallet { wallet: tx-sender }) err-not-found))
      (walker-id (get walker-id walker-info))
    )
    (map-set walker-certifications
      { walker-id: walker-id, cert-type: cert-type }
      {
        certification-name: certification-name,
        issuing-body: issuing-body,
        issued-date: issued-date,
        expiry-date: expiry-date,
        is-verified: false
      }
    )
    (ok true)
  )
)

;; Create booking
(define-public (create-booking (walker-id uint) (dog-name (string-utf8 50)) 
                              (walk-duration-minutes uint) (scheduled-at uint))
  (let
    (
      (walker-data (unwrap! (map-get? walkers { walker-id: walker-id }) err-not-found))
      (new-booking-id (+ (var-get booking-id-nonce) u1))
      (cost-calc (unwrap! (calculate-booking-cost (get rate-per-30min walker-data) walk-duration-minutes) err-invalid-rate))
      (total-amount (get total cost-calc))
      (platform-fee (get platform-fee cost-calc))
      (walker-payment (get walker-payment cost-calc))
    )
    (asserts! (get is-available walker-data) err-walker-not-available)
    (asserts! (>= walk-duration-minutes u30) err-invalid-rate)
    
    ;; Transfer funds to escrow
    (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))
    
    (map-set bookings
      { booking-id: new-booking-id }
      {
        walker-id: walker-id,
        owner: tx-sender,
        dog-name: dog-name,
        walk-duration-minutes: walk-duration-minutes,
        total-amount: total-amount,
        platform-fee: platform-fee,
        walker-payment: walker-payment,
        status: status-pending,
        scheduled-at: scheduled-at,
        started-at: u0,
        completed-at: u0,
        gps-start-location: u"",
        gps-end-location: u"",
        distance-walked: u0,
        photo-hash: "",
        notes: u"",
        created-at: stacks-block-height
      }
    )
    
    (map-set escrow-funds
      { booking-id: new-booking-id }
      {
        amount: total-amount,
        deposited-by: tx-sender,
        deposited-at: stacks-block-height,
        is-released: false
      }
    )
    
    (var-set booking-id-nonce new-booking-id)
    (ok new-booking-id)
  )
)

;; Start walk
(define-public (start-walk (booking-id uint) (gps-start-location (string-utf8 100)))
  (let
    (
      (booking-data (unwrap! (map-get? bookings { booking-id: booking-id }) err-booking-not-found))
      (walker-info (unwrap! (map-get? walker-by-wallet { wallet: tx-sender }) err-unauthorized))
      (walker-id (get walker-id walker-info))
    )
    (asserts! (is-eq (get walker-id booking-data) walker-id) err-unauthorized)
    (asserts! (is-eq (get status booking-data) status-pending) err-unauthorized)
    
    (map-set bookings
      { booking-id: booking-id }
      (merge booking-data {
        status: status-in-progress,
        started-at: stacks-block-height,
        gps-start-location: gps-start-location
      })
    )
    (ok true)
  )
)

;; Complete walk
(define-public (complete-walk (booking-id uint) (gps-end-location (string-utf8 100))
                             (distance-walked uint) (photo-hash (string-ascii 64)) (notes (string-utf8 500)))
  (let
    (
      (booking-data (unwrap! (map-get? bookings { booking-id: booking-id }) err-booking-not-found))
      (walker-info (unwrap! (map-get? walker-by-wallet { wallet: tx-sender }) err-unauthorized))
      (walker-id (get walker-id walker-info))
      (walker-data (unwrap! (map-get? walkers { walker-id: walker-id }) err-not-found))
      (earnings-data (unwrap! (map-get? walker-earnings { walker-id: walker-id }) err-not-found))
      (escrow (unwrap! (map-get? escrow-funds { booking-id: booking-id }) err-booking-not-found))
    )
    (asserts! (is-eq (get walker-id booking-data) walker-id) err-unauthorized)
    (asserts! (is-eq (get status booking-data) status-in-progress) err-unauthorized)
    (asserts! (not (get is-released escrow)) err-booking-already-completed)
    
    ;; Release payment to walker
    (try! (as-contract (stx-transfer? (get walker-payment booking-data) tx-sender (get wallet walker-data))))
    
    (map-set bookings
      { booking-id: booking-id }
      (merge booking-data {
        status: status-completed,
        completed-at: stacks-block-height,
        gps-end-location: gps-end-location,
        distance-walked: distance-walked,
        photo-hash: photo-hash,
        notes: notes
      })
    )
    
    (map-set escrow-funds
      { booking-id: booking-id }
      (merge escrow { is-released: true })
    )
    
    (map-set walker-earnings
      { walker-id: walker-id }
      {
        total-earned: (+ (get total-earned earnings-data) (get walker-payment booking-data)),
        total-withdrawn: (get total-withdrawn earnings-data),
        pending-balance: (+ (get pending-balance earnings-data) (get walker-payment booking-data)),
        total-walks-completed: (+ (get total-walks-completed earnings-data) u1)
      }
    )
    
    (map-set walkers
      { walker-id: walker-id }
      (merge walker-data {
        total-walks: (+ (get total-walks walker-data) u1)
      })
    )
    
    (ok true)
  )
)

;; Rate walker
(define-public (rate-walker (booking-id uint) (rating uint) (review (string-utf8 500)))
  (let
    (
      (booking-data (unwrap! (map-get? bookings { booking-id: booking-id }) err-booking-not-found))
      (walker-id (get walker-id booking-data))
      (walker-data (unwrap! (map-get? walkers { walker-id: walker-id }) err-not-found))
      (new-rating-sum (+ (get rating-sum walker-data) rating))
      (new-total-ratings (+ (get total-ratings walker-data) u1))
      (new-average (/ new-rating-sum new-total-ratings))
    )
    (asserts! (is-eq (get owner booking-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status booking-data) status-completed) err-unauthorized)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
    
    (map-set booking-ratings
      { booking-id: booking-id }
      {
        rating: rating,
        review: review,
        rated-at: stacks-block-height
      }
    )
    
    (map-set walkers
      { walker-id: walker-id }
      (merge walker-data {
        total-ratings: new-total-ratings,
        rating-sum: new-rating-sum,
        average-rating: new-average
      })
    )
    
    (ok true)
  )
)

;; Cancel booking
(define-public (cancel-booking (booking-id uint))
  (let
    (
      (booking-data (unwrap! (map-get? bookings { booking-id: booking-id }) err-booking-not-found))
      (escrow (unwrap! (map-get? escrow-funds { booking-id: booking-id }) err-booking-not-found))
    )
    (asserts! (is-eq (get owner booking-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status booking-data) status-pending) err-unauthorized)
    (asserts! (not (get is-released escrow)) err-booking-already-completed)
    
    ;; Refund to owner
    (try! (as-contract (stx-transfer? (get total-amount booking-data) tx-sender (get owner booking-data))))
    
    (map-set bookings
      { booking-id: booking-id }
      (merge booking-data {
        status: status-cancelled
      })
    )
    
    (map-set escrow-funds
      { booking-id: booking-id }
      (merge escrow { is-released: true })
    )
    
    (ok true)
  )
)

