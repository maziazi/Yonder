import Foundation
import CoreLocation

// MARK: - Money

/// Money is stored in minor units (cents) to keep arithmetic exact.
/// Currency is USD because that is what the Prava sandbox actually charges
/// (see scripts/spike/s1_create_session.sh). Displaying rupiah while charging
/// dollars would be dishonest on camera.
struct Money: Hashable, Sendable, Comparable {
    let minorUnits: Int
    let currencyCode: String

    init(minorUnits: Int, currencyCode: String = "USD") {
        self.minorUnits = minorUnits
        self.currencyCode = currencyCode
    }

    /// Convenience for literals: `Money(dollars: 40)` == $40.00
    init(dollars: Int) {
        self.init(minorUnits: dollars * 100)
    }

    static func < (lhs: Money, rhs: Money) -> Bool { lhs.minorUnits < rhs.minorUnits }

    static func + (lhs: Money, rhs: Money) -> Money {
        Money(minorUnits: lhs.minorUnits + rhs.minorUnits, currencyCode: lhs.currencyCode)
    }

    static func - (lhs: Money, rhs: Money) -> Money {
        Money(minorUnits: lhs.minorUnits - rhs.minorUnits, currencyCode: lhs.currencyCode)
    }

    static let zero = Money(minorUnits: 0)

    /// "$120.00" — pinned to en_US regardless of device locale. The Prava
    /// sandbox only ever charges USD; letting this follow the device's
    /// region would show e.g. "US$120,00" on an Indonesian-locale simulator
    /// while the actual charge amount stays in dollars — a mismatch between
    /// what's on screen and what's really billed.
    var formatted: String {
        let value = Decimal(minorUnits) / 100
        return value.formatted(
            .currency(code: currencyCode)
                .precision(.fractionLength(2))
                .locale(Locale(identifier: "en_US"))
        )
    }

    /// The exact string shape Prava expects in request bodies: "120.00"
    var apiAmount: String {
        String(format: "%d.%02d", minorUnits / 100, abs(minorUnits % 100))
    }
}

// MARK: - Destination

/// One entry in the small set of cities Yonder actually operates a
/// storefront in. Deliberately not free-text: the planner, validator and
/// executor all depend on a real, hand-curated `Catalogue` existing for
/// whatever destination is picked (see Catalogue.swift) — a city with no
/// catalogue has nothing real to charge for.
struct Destination: Identifiable, Hashable, Sendable {
    let id: String
    let city: String
    let country: String
    /// One line shown on the picker card — not marketing copy, a concrete
    /// reason this destination has a catalogue at all.
    let tagline: String
}

// MARK: - Intake

struct TripBrief: Hashable, Sendable {
    var destination: Destination
    var days: Int
    var budgetCap: Money
    var preference: Preference

    enum Preference: String, CaseIterable, Sendable, Identifiable {
        case culture   = "Culture"
        case nature    = "Nature"
        case food      = "Food"
        case slow      = "Slow travel"

        var id: String { rawValue }

        /// SF Symbol — never an emoji.
        var symbolName: String {
            switch self {
            case .culture: "building.columns"
            case .nature:  "mountain.2"
            case .food:    "fork.knife"
            case .slow:    "figure.walk"
            }
        }
    }

    /// Cap defaults to $120: the priciest valid 3-item Yogyakarta plan is
    /// $125 (homestay + jeep sunrise + Prambanan dusk), so this default
    /// reliably reproduces the planner's over-by-$5 first draft and its
    /// repair — the product's core differentiator — without the traveller
    /// having to type a specific number to see it. Other destinations' price
    /// bands are similar by design (see Catalogue.swift), so the same
    /// default works reasonably across all of them.
    static let empty = TripBrief(
        destination: Catalogue.yogyakarta.destination,
        days: 2,
        budgetCap: Money(dollars: 120),
        preference: .culture
    )
}

// MARK: - Catalogue

/// A single sellable item in the storefront we operate.
/// The planner may only ever emit ids that exist here — enforced in the
/// validator, and locked as a JSON-schema enum on the backend.
struct CatalogueItem: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let kind: Kind
    let price: Money
    let durationMinutes: Int
    /// Earliest permitted start, in minutes from midnight.
    let earliestStart: Int
    /// For same-day items this is the time the item must **finish** by.
    /// For items that run past midnight (`spansOvernight`) it is the latest
    /// permitted **start** — a check-in cutoff or a rental pickup cutoff.
    let latestBoundary: Int
    /// A stay or a 24-hour rental is a resource the traveller holds, not a
    /// scheduled commitment. It cannot finish "within the day", and it cannot
    /// clash with an activity.
    let spansOvernight: Bool
    /// The curation. One line that would not appear in a generic travel article.
    let localNote: String
    let tags: Set<TripBrief.Preference>
    /// Real Yogyakarta coordinates — for the static map card in Plan Preview.
    /// No CoreLocation, no live position: this is a fixed pin, not a "you are
    /// here" feature.
    let latitude: Double
    let longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    enum Kind: String, Sendable {
        case stay, activity, transport

        var symbolName: String {
            switch self {
            case .stay:      "bed.double"
            case .activity:  "figure.hiking"
            case .transport: "scooter"
            }
        }

        var label: String {
            switch self {
            case .stay:      "Stay"
            case .activity:  "Activity"
            case .transport: "Transport"
            }
        }
    }
}

// MARK: - Plan

struct PlanItem: Identifiable, Hashable, Sendable {
    let skuID: String
    /// 1-indexed day within the trip.
    let day: Int
    /// Start time in minutes from midnight.
    let startMinutes: Int
    /// One line from the planner explaining why this was chosen.
    let reason: String

    var id: String { "\(skuID)-d\(day)-t\(startMinutes)" }
}

struct Plan: Hashable, Sendable {
    /// v1 is the planner's first draft, v2+ are repairs after validator rejection.
    let version: Int
    let items: [PlanItem]

    func total(using catalogue: Catalogue) -> Money {
        items.reduce(Money.zero) { running, item in
            guard let sku = catalogue.item(id: item.skuID) else { return running }
            return running + sku.price
        }
    }
}

// MARK: - Validation

struct ValidationIssue: Identifiable, Hashable, Sendable {
    let id = UUID()
    let kind: Kind
    /// Written for a human watching the demo, not for a developer log.
    let message: String

    enum Kind: String, Sendable {
        case unknownSKU
        case itemCountOutOfRange
        case dayOutOfRange
        case outsideOperatingWindow
        case timeClash
        case overBudgetCap
    }
}

enum ValidationResult: Sendable {
    case passed(Plan)
    case rejected([ValidationIssue])

    var issues: [ValidationIssue] {
        if case .rejected(let issues) = self { return issues }
        return []
    }
}

// MARK: - Payments

struct Mandate: Hashable, Sendable {
    let id: String
    let cap: Money
    let remaining: Money
    let merchantName: String
}

struct PurchaseRecord: Identifiable, Hashable, Sendable {
    let id: String          // idempotency reference — never reused
    let skuID: String
    let title: String
    let amount: Money
    var status: Status
    /// Honesty flag per AGENTS.md rule 5 — set for the guardrail
    /// demonstration purchase, which is a staged scenario even though the
    /// refusal it produces is a real `MockPravaClient` consequence.
    var isSimulated: Bool = false

    enum Status: Hashable, Sendable {
        case pending
        case charged(transactionID: String)
        case refused(reason: String)
        case failed(reason: String)

        var isTerminal: Bool {
            if case .pending = self { return false }
            return true
        }
    }
}

enum ChargeOutcome: Sendable {
    case approved(transactionID: String, remaining: Money)
    case refused(reason: RefusalReason, remaining: Money)
}

enum RefusalReason: String, Sendable {
    case exceedsMandateCap  = "Exceeds the approved spending cap"
    case merchantNotAllowed = "Merchant is outside this mandate"
    case mandateInactive    = "Mandate is no longer active"
}

// MARK: - Trace

/// Append-only log. This is a product surface, not a debug log — every entry
/// must read clearly to someone watching the demo.
struct TraceEvent: Identifiable, Hashable, Sendable {
    let id = UUID()
    let at: Date
    let kind: Kind
    let summary: String
    /// Optional second line carrying the concrete detail (amount, reason, id).
    let detail: String?
    /// Honesty flag — required by the rule that a simulated step must say so.
    let isSimulated: Bool

    init(kind: Kind, summary: String, detail: String? = nil, isSimulated: Bool = false, at: Date = .now) {
        self.at = at
        self.kind = kind
        self.summary = summary
        self.detail = detail
        self.isSimulated = isSimulated
    }

    enum Kind: Sendable {
        case planProposed
        case planRejected
        case planRepaired
        case planAccepted
        case mandateCreated
        case chargeStarted
        case chargeApproved
        case chargeRefused
        case chargeFailed
        case executionFinished

        var symbolName: String {
            switch self {
            case .planProposed:      "sparkles"
            case .planRejected:      "xmark.circle"
            case .planRepaired:      "arrow.triangle.2.circlepath"
            case .planAccepted:      "checkmark.seal"
            case .mandateCreated:    "lock.shield"
            case .chargeStarted:     "arrow.up.circle"
            case .chargeApproved:    "checkmark.circle"
            case .chargeRefused:     "hand.raised"
            case .chargeFailed:      "exclamationmark.triangle"
            case .executionFinished: "flag.checkered"
            }
        }
    }
}
