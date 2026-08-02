//
//  Models.swift
//  Yonder — Provenance
//
//  Domain model for the flow: watchlist -> listing -> verification -> mandate
//  -> approval -> checkout -> receipt -> audit.
//

import Foundation

// MARK: - Watchlist

enum MinimumGrade: Int, CaseIterable, Identifiable, Hashable, Codable {
    case seven = 7, eight = 8, nine = 9, ten = 10

    var id: Int { rawValue }
    var label: String { "PSA \(rawValue)" }
}

enum WatchStatus: Hashable, Codable {
    case monitoring
    case listingFound
    case verifying
    /// Verification passed, awaiting the user's decision — the agent
    /// deliberately stops here and does not proceed to payment on its own.
    case awaitingReview
    case completed
    case blocked

    var label: String {
        switch self {
        case .monitoring:     "Monitoring"
        case .listingFound:   "Listing found"
        case .verifying:      "Verifying"
        case .awaitingReview: "Awaiting your decision"
        case .completed:      "Transaction completed"
        case .blocked:        "Blocked by guardrail"
        }
    }
}

struct Watchlist: Identifiable, Hashable, Codable {
    let id: UUID
    var cardName: String
    var minimumGrade: MinimumGrade
    var maximumPrice: Int
    var merchant: String
    var status: WatchStatus
    var lastCheckedAt: Date

    /// The demo scenario the poller will "discover" for this watchlist.
    /// The demo must cover both: the passing path and the blocked path.
    var scenario: DemoScenario

    init(
        id: UUID = UUID(),
        cardName: String,
        minimumGrade: MinimumGrade,
        maximumPrice: Int,
        merchant: String = Merchant.demo,
        status: WatchStatus = .monitoring,
        lastCheckedAt: Date = .now,
        scenario: DemoScenario = .authentic
    ) {
        self.id = id
        self.cardName = cardName
        self.minimumGrade = minimumGrade
        self.maximumPrice = maximumPrice
        self.merchant = merchant
        self.status = status
        self.lastCheckedAt = lastCheckedAt
        self.scenario = scenario
    }
}

enum Merchant {
    static let demo = "DemoStore Card Collectibles"
}

enum DemoScenario: Hashable, Codable {
    /// Certificate matches the official database — pipeline passes all 4 steps.
    case authentic
    /// Certificate number not found — fails fast at step 2.
    case forgedCertificate
}

// MARK: - Listing

struct Listing: Identifiable, Hashable {
    let id: UUID
    let watchlistID: UUID
    let cardName: String
    let certificateNumber: String
    let grade: Int
    let price: Int
    let merchant: String
    let sellerHandle: String
    let foundAt: Date
    let scenario: DemoScenario
    /// Raw listing description text, exactly as the seller wrote it —
    /// this is what step 4 of verification actually scans for red-flag
    /// phrases, not a placeholder.
    let sellerNote: String
    /// Real card data from the Pokémon TCG API. `nil` if the search failed
    /// or there's no connection — the UI must stay intact without this
    /// (see `SlabArtwork`'s fallback state).
    var art: PokemonCardArt?
}

// MARK: - Pokémon card (source: api.pokemontcg.io)

struct PokemonCardArt: Hashable {
    let id: String
    let name: String
    let setName: String
    let cardNumber: String
    let rarity: String
    let imageURLSmall: URL
    let imageURLLarge: URL
}

// MARK: - Marketplace tab

/// One listing in the Marketplace tab — a card currently for sale at
/// another store. Photo/price/rarity are real data from the Pokémon TCG
/// API; the store name is curated on our side (the public API has no
/// concept of a "store").
struct MarketplaceListing: Identifiable, Hashable {
    let id: String
    let cardName: String
    let setName: String
    let cardNumber: String
    let rarity: String
    /// Pokémon type (Fire/Water/etc.), used as the filter category.
    let category: String
    let imageURLSmall: URL
    let imageURLLarge: URL
    let price: Int
    let merchant: String
}

// MARK: - Verification pipeline

enum StepState: Hashable {
    case pending
    case running
    case passed
    case failed

    var symbol: String {
        switch self {
        case .pending: "circle.dotted"
        case .running: "circle.dashed"
        case .passed:  "checkmark.circle.fill"
        case .failed:  "xmark.circle.fill"
        }
    }
}

struct VerificationStep: Identifiable, Hashable {
    let id: Int
    let title: String
    let symbol: String
    var state: StepState = .pending
    /// Filled in once the step completes — becomes evidence in the report,
    /// not just an "OK".
    var evidence: String?

    static let pipeline: [VerificationStep] = [
        .init(id: 1, title: "OCR certificate number",       symbol: "text.viewfinder"),
        .init(id: 2, title: "Cross-check PSA database",     symbol: "checkmark.shield"),
        .init(id: 3, title: "Check photo vs. description",  symbol: "photo.badge.checkmark"),
        .init(id: 4, title: "Scan for red-flag words",      symbol: "exclamationmark.magnifyingglass")
    ]
}

struct VerificationReport: Identifiable, Hashable {
    let id: UUID
    let listing: Listing
    let steps: [VerificationStep]
    let passed: Bool
    let completedAt: Date

    var failedStep: VerificationStep? {
        steps.first { $0.state == .failed }
    }
}

// MARK: - Checkout

struct CheckoutStep: Identifiable, Hashable {
    let id: Int
    let title: String
    let symbol: String
    var state: StepState = .pending

    static let pipeline: [CheckoutStep] = [
        .init(id: 1, title: "Approval received",     symbol: "faceid"),
        .init(id: 2, title: "Virtual card issued",   symbol: "creditcard"),
        .init(id: 3, title: "Checkout at merchant",  symbol: "bag"),
        .init(id: 4, title: "Confirm result",        symbol: "arrow.triangle.2.circlepath")
    ]
}

struct TransactionReceipt: Identifiable, Hashable {
    let id: UUID
    let report: VerificationReport
    let transactionNumber: String
    let pravaStatus: String
    let settledAt: Date

    var listing: Listing { report.listing }
}

// MARK: - Audit

struct AuditDetail: Identifiable, Hashable, Codable {
    var id: String { key }
    let key: String
    let value: String
}

struct AuditEvent: Identifiable, Hashable, Codable {
    enum Kind: Hashable, Codable {
        case listingFound
        case verificationPassed
        case verificationBlocked
        case mandateApproved
        case checkoutCompleted
        case checkoutFailed

        var symbol: String {
            switch self {
            case .listingFound:       "sparkle.magnifyingglass"
            case .verificationPassed: "checkmark.seal.fill"
            case .verificationBlocked: "hand.raised.fill"
            case .mandateApproved:    "faceid"
            case .checkoutCompleted:  "checkmark.circle.fill"
            case .checkoutFailed:     "xmark.octagon.fill"
            }
        }
    }

    let id: UUID
    let timestamp: Date
    let kind: Kind
    /// Shown as the row's primary line in History — the card the event is
    /// about, not the event type (that's `title`, shown secondary).
    let cardName: String
    let title: String
    let subtitle: String
    let details: [AuditDetail]
}

// MARK: - Payment method (real Prava card — never a full number or CVV)

/// A real card connected to the user's Prava account, fetched from
/// `GET /v1/listCards` (see `BackendClient.fetchSavedCards`). `id` is
/// Prava's own `card_id` — the same value sent back as `card.card_id` when
/// creating a session, so picking one here genuinely selects the funding
/// source Prava charges. Only brand/last4/expiry ever reach this app;
/// the full number and CVV never leave Prava's own hosted page.
struct PaymentMethod: Identifiable, Hashable, Codable {
    let id: String
    var brand: String
    var last4: String
    var expMonth: Int
    var expYear: Int
    var status: String

    var maskedNumber: String { "•••• •••• •••• \(last4)" }
    var expiryLabel: String { String(format: "%02d/%02d", expMonth, expYear % 100) }
}

// MARK: - Shipping address

struct ShippingAddress: Identifiable, Hashable, Codable {
    let id: UUID
    var label: String
    var recipientName: String
    var line1: String
    var line2: String
    var city: String
    var state: String
    var postalCode: String
    var country: String

    var singleLineSummary: String {
        "\(line1), \(city), \(state) \(postalCode)"
    }
}

// MARK: - Banner (Frame 3)

struct ListingBannerPayload: Identifiable, Hashable {
    let id: UUID
    let listing: Listing
}
