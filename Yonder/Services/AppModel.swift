//
//  AppModel.swift
//  Yonder — Provenance
//
//  Single source of truth for flow state + navigation.
//

import Foundation
import Observation

/// Push destinations inside the "Watch" tab. The transaction flow is
/// linear, so a single NavigationStack with an explicit path is enough —
/// no separate coordinator needed.
enum AppTab: Hashable {
    case marketplace, watch, history
}

enum Route: Hashable {
    // Frame 4 (verifying) and Frame 5a/5b (result) are one merged modal now,
    // not stack routes — see `AppModel.verifyingListing`.
    case mandate(VerificationReport)  // Frame 6
    case processing(VerificationReport) // Frame 8
    case receipt(TransactionReceipt)  // Frame 9
}

@MainActor
@Observable
final class AppModel {

    // MARK: - State

    var selectedTab: AppTab = .marketplace
    var watchlists: [Watchlist] = AppModel.seedWatchlists
    var auditEvents: [AuditEvent] = []

    /// Reports that are done but not yet opened by the user, per watchlist.
    /// The agent must never yank the user to a result screen — the result
    /// waits on the watchlist row until the user chooses to open it.
    var reportsByWatchlist: [UUID: VerificationReport] = [:]

    /// Resolved real card art, used for the thumbnail in the dashboard row
    /// before the user opens any detail.
    var artByWatchlist: [UUID: PokemonCardArt] = [:]

    var path: [Route] = []
    var banner: ListingBannerPayload?
    /// Drives one merged modal for both verifying (Frame 4) and its result
    /// (Frame 5a/5b) — a single self-contained decision point, not a deeper
    /// place in the app to navigate into. The modal itself checks
    /// `reportsByWatchlist[listing.watchlistID]` to decide whether to show
    /// live progress or the finished result.
    var verifyingListing: Listing?
    var isPresentingAddWatchlist = false
    var prefillFromMarketplace: MarketplaceListing?
    var isPresentingApproval = false

    /// Real saved cards from Prava (`GET /v1/listCards`), fetched fresh —
    /// never cached/seeded locally. `nil` id in `selectedPaymentMethodID`
    /// means "let Prava's hosted page decide", not "no cards exist".
    var paymentMethods: [PaymentMethod] = []
    var selectedPaymentMethodID: String?
    var isLoadingPaymentMethods = false
    var paymentMethodsError: String?

    var shippingAddresses: [ShippingAddress] = AppModel.seedAddresses
    var selectedAddressID: UUID? = AppModel.seedAddresses.first?.id

    /// The real backend flow id for the checkout currently in progress —
    /// set once Frame 7's approval callback fires, consumed by `runCheckout`.
    var checkoutSessionID: String?
    /// Set when the real backend flow ends in `failed` — ProcessingCheckoutView
    /// surfaces this as an alert instead of silently hanging.
    var checkoutFailureMessage: String?

    /// Live update for the Frame 4 / Frame 8 step list.
    var verificationSteps: [VerificationStep] = VerificationStep.pipeline
    var checkoutSteps: [CheckoutStep] = CheckoutStep.pipeline

    // MARK: - Backend health (pre-demo sanity check)

    enum BackendHealth: Equatable {
        case checking
        case ready(cardCount: Int, syncedAt: String?)
        /// Reachable, but the mirror hasn't finished its first sync yet —
        /// distinct from `.unreachable` because the fix is "wait", not
        /// "check the URL".
        case syncing(cardCount: Int)
        case unreachable(String)
    }

    var backendHealth: BackendHealth = .checking

    /// Call before a demo instead of manually curling `/api/cards/status` —
    /// surfaced as a row in the Dashboard toolbar menu.
    func checkBackendHealth() async {
        backendHealth = .checking
        do {
            let status = try await BackendClient.shared.cardsStatus()
            // ~20,500 cards is the full catalog as of the last check against
            // pokemontcg.io (see backend/src/pokemonSync.ts) — well under
            // that means a sync is still in progress, not finished-but-small.
            if status.count < 15_000 {
                backendHealth = .syncing(cardCount: status.count)
            } else {
                backendHealth = .ready(cardCount: status.count, syncedAt: status.syncedAt)
            }
        } catch {
            backendHealth = .unreachable(error.localizedDescription)
        }
    }

    private let agent = ProvenanceAgent()
    private var pollingTask: Task<Void, Never>?

    // MARK: - Init / persistence

    /// Restores watchlists, the audit log, and saved payment/address labels
    /// from disk — an app kill or crash mid-demo doesn't erase them.
    /// Falls back to fresh seed data on first launch or a corrupt file.
    init() {
        guard let saved = PersistenceStore.load() else { return }
        watchlists = saved.watchlists
        auditEvents = saved.auditEvents
        selectedPaymentMethodID = saved.selectedPaymentMethodID
        if !saved.shippingAddresses.isEmpty {
            shippingAddresses = saved.shippingAddresses
            selectedAddressID = shippingAddresses.first?.id
        }
    }

    private func persist() {
        PersistenceStore.save(
            PersistedState(
                watchlists: watchlists,
                auditEvents: auditEvents,
                selectedPaymentMethodID: selectedPaymentMethodID,
                shippingAddresses: shippingAddresses
            )
        )
    }

    // MARK: - Polling (FR-2)

    /// The poller's heartbeat. Updates `lastCheckedAt` so the Dashboard can
    /// prove the agent is genuinely working, not just showing a static label.
    ///
    /// Deliberately does NOT auto-discover a listing for whichever watchlist
    /// happens to be first — that used to fire once, 9 seconds after launch,
    /// for whatever was at the top of the list at that exact moment. In
    /// practice that's almost always a leftover seed watchlist, not whatever
    /// the user just added from Browse, which read as the wrong card
    /// "hijacking" History/the tab bar. Discovery now only ever happens from
    /// an explicit action — user-added watchlists via their normal flow, or
    /// "Trigger a listing now" in the toolbar menu for the seed ones.
    func startPolling() {
        guard pollingTask == nil else { return }
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard let self else { return }

                for index in self.watchlists.indices
                where self.watchlists[index].status == .monitoring {
                    self.watchlists[index].lastCheckedAt = .now
                }
            }
        }
    }

    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    // MARK: - Frame 3: listing found

    func discoverListing(for watchlist: Watchlist) async {
        guard let index = watchlists.firstIndex(where: { $0.id == watchlist.id }) else { return }
        let listing = await agent.buildListing(for: watchlists[index])
        watchlists[index].status = .listingFound

        if let art = listing.art {
            artByWatchlist[watchlist.id] = art
        }

        banner = ListingBannerPayload(id: UUID(), listing: listing)
        Haptics.selection()

        record(
            kind: .listingFound,
            cardName: listing.cardName,
            title: "Listing found",
            subtitle: "\(listing.cardName) — \(listing.price.usd)",
            details: [
                .init(key: "Merchant", value: listing.merchant),
                .init(key: "Seller", value: listing.sellerHandle),
                .init(key: "Certificate", value: "#\(listing.certificateNumber)")
            ]
        )

        // Verification starts automatically behind the scenes even if the
        // banner is never tapped.
        Task { await self.verify(listing) }
    }

    // MARK: - Frame 4: verification

    func openVerification(for listing: Listing) {
        banner = nil
        verifyingListing = listing
    }

    private func verify(_ listing: Listing) async {
        setStatus(.verifying, forWatchlist: listing.watchlistID)
        verificationSteps = VerificationStep.pipeline

        let report = await agent.runVerification(on: listing) { [weak self] steps in
            self?.verificationSteps = steps
            Haptics.stepAdvance()
        }

        try? await Task.sleep(for: .milliseconds(450))

        if report.passed {
            Haptics.success()
            record(
                kind: .verificationPassed,
                cardName: listing.cardName,
                title: "Verification passed",
                subtitle: "\(listing.cardName) — 4/4 steps PASSED",
                details: report.steps.compactMap { step in
                    step.evidence.map { .init(key: step.title, value: $0) }
                }
            )
        } else {
            Haptics.guardrailStop()
            setStatus(.blocked, forWatchlist: listing.watchlistID)
            record(
                kind: .verificationBlocked,
                cardName: listing.cardName,
                title: "Transaction blocked",
                subtitle: report.failedStep?.title ?? "Verification failed",
                details: [
                    .init(key: "Reason", value: report.failedStep?.evidence ?? "—"),
                    .init(key: "Prava session", value: "Not created"),
                    .init(key: "Funds moved", value: "$0")
                ]
            )
        }

        reportsByWatchlist[listing.watchlistID] = report
        banner = nil
        // Always set — whether or not the merged modal happens to be open
        // right now, the dashboard row's status needs to reflect "done."
        // The modal itself (if open) picks this up automatically, since it
        // switches from progress to result the moment a report exists for
        // this listing — no explicit hand-off needed.
        if report.passed {
            setStatus(.awaitingReview, forWatchlist: listing.watchlistID)
        }
    }

    /// Opens a result from a watchlist row on the dashboard.
    func openResult(for watchlist: Watchlist) {
        guard let report = reportsByWatchlist[watchlist.id] else { return }
        Haptics.selection()
        verifyingListing = report.listing
    }

    // MARK: - Frame 5b: guardrail blocks

    func returnToWatchlist() {
        verifyingListing = nil
        path.removeAll()
    }

    // MARK: - Frame 6 -> 7: mandate & approval

    /// Dismisses the merged modal and pushes Mandate onto the main stack —
    /// the push is already queued by the time the sheet's dismiss animation
    /// finishes, so it appears right behind it with no visible gap.
    func openMandate(for report: VerificationReport) {
        verifyingListing = nil
        path.append(.mandate(report))
    }

    func presentApproval() {
        Haptics.selection()
        isPresentingApproval = true
    }

    /// Called once the real Prava approval (Frame 7's WKWebView, real
    /// passkey/Face ID on Prava's own hosted page) reports back via callback.
    func approvalSucceeded(for report: VerificationReport, sessionID: String) {
        isPresentingApproval = false
        checkoutSessionID = sessionID
        checkoutFailureMessage = nil
        record(
            kind: .mandateApproved,
            cardName: report.listing.cardName,
            title: "Mandate approved",
            subtitle: "Face ID — \(report.listing.price.usd)",
            details: [
                .init(key: "Amount cap", value: "\(report.listing.price.usd) (exact)"),
                .init(key: "Merchant locked", value: report.listing.merchant),
                .init(key: "Card", value: "Virtual, single-use")
            ]
        )
        path.append(.processing(report))
    }

    // MARK: - Frame 8 -> 9: checkout

    /// Drives the 4-step UI by polling the backend's real flow state —
    /// poll -> merchant checkout -> report-status all happen server-side,
    /// this just reflects real progress, never a simulated one.
    func runCheckout(for report: VerificationReport) async {
        checkoutSteps = CheckoutStep.pipeline
        checkoutFailureMessage = nil

        guard let sessionID = checkoutSessionID else {
            checkoutFailureMessage = "No checkout session — approval didn't complete correctly."
            return
        }

        while true {
            let status: CheckoutStatusResponse
            do {
                status = try await BackendClient.shared.checkoutStatus(id: sessionID)
            } catch {
                checkoutFailureMessage = error.localizedDescription
                return
            }

            applyCheckoutSteps(status.steps)

            if status.status == "completed", let receiptInfo = status.receipt {
                setStatus(.completed, forWatchlist: report.listing.watchlistID)
                let receipt = TransactionReceipt(
                    id: UUID(),
                    report: report,
                    transactionNumber: receiptInfo.transactionNumber,
                    pravaStatus: receiptInfo.pravaStatus,
                    settledAt: .now
                )
                record(
                    kind: .checkoutCompleted,
                    cardName: report.listing.cardName,
                    title: "Transaction completed",
                    subtitle: "\(receipt.transactionNumber) — \(report.listing.price.usd)",
                    details: [
                        .init(key: "Prava status", value: receipt.pravaStatus),
                        .init(key: "Merchant", value: report.listing.merchant),
                        .init(key: "Virtual card", value: "Destroyed after transaction")
                    ]
                )
                try? await Task.sleep(for: .milliseconds(350))
                path.append(.receipt(receipt))
                return
            }

            if status.status == "failed" {
                let reason = status.error ?? "Checkout failed."
                record(
                    kind: .checkoutFailed,
                    cardName: report.listing.cardName,
                    title: "Checkout failed",
                    subtitle: reason,
                    details: [
                        .init(key: "Merchant", value: report.listing.merchant),
                        .init(key: "Funds moved", value: "$0 — Prava never reports APPROVED on failure")
                    ]
                )
                checkoutFailureMessage = reason
                return
            }

            try? await Task.sleep(for: .milliseconds(900))
        }
    }

    private func applyCheckoutSteps(_ steps: CheckoutStatusResponse.Steps) {
        checkoutSteps[0].state = steps.approvalReceived ? .passed : .running
        checkoutSteps[1].state = steps.cardIssued ? .passed : (steps.approvalReceived ? .running : .pending)
        checkoutSteps[2].state = steps.checkoutDone ? .passed : (steps.cardIssued ? .running : .pending)
        checkoutSteps[3].state = steps.reported ? .passed : (steps.checkoutDone ? .running : .pending)
    }

    // MARK: - Marketplace tab

    /// Watch status for a card named `name` (from the Marketplace tab), if
    /// it's currently being watched. `nil` means there's no watchlist for
    /// it yet — used by MarketplaceView for the "watching" badge.
    func watchlistStatus(forCardNamed name: String) -> WatchStatus? {
        watchlists.first { $0.cardName.localizedCaseInsensitiveContains(name) }?.status
    }

    /// Prefills Frame 1 from the Marketplace tab — the user tapped "Add to
    /// Watchlist" on a listing instead of typing a name from scratch.
    func beginWatching(_ listing: MarketplaceListing) {
        prefillFromMarketplace = listing
        isPresentingAddWatchlist = true
    }

    // MARK: - Frame 1: new watchlist

    func addWatchlist(
        cardName: String,
        grade: MinimumGrade,
        maximumPrice: Int,
        scenario: DemoScenario
    ) {
        let watchlist = Watchlist(
            cardName: cardName,
            minimumGrade: grade,
            maximumPrice: maximumPrice,
            scenario: scenario
        )
        watchlists.insert(watchlist, at: 0)
        Haptics.success()
        persist()

        // The scenario picker on this form only means anything if it
        // actually drives discovery — previously it didn't, so every new
        // watchlist just sat in "Monitoring" forever with nothing to ever
        // move it forward. Discovery targets this specific watchlist by id,
        // not "whichever is first" (that's the bug startPolling's comment
        // already flags and deliberately avoids), so this can't hijack any
        // other card's flow. Delay matches the polling heartbeat, so it
        // reads as "the agent found something," not an instant fake result.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, self.watchlists.contains(where: { $0.id == watchlist.id }) else { return }
            await self.discoverListing(for: watchlist)
        }
    }

    func deleteWatchlist(_ watchlist: Watchlist) {
        watchlists.removeAll { $0.id == watchlist.id }
        persist()
    }

    // MARK: - Payment methods (real Prava cards, see `PaymentMethod`)

    var selectedPaymentMethod: PaymentMethod? {
        paymentMethods.first { $0.id == selectedPaymentMethodID }
    }

    /// Fetches the account's real saved cards from Prava. Called from
    /// `PaymentMethodsView.task` and from Frame 6 before approval, so the
    /// list is never more than one screen-visit stale.
    func loadPaymentMethods() async {
        isLoadingPaymentMethods = true
        paymentMethodsError = nil
        do {
            let cards = try await BackendClient.shared.fetchSavedCards()
            paymentMethods = cards.map {
                PaymentMethod(
                    id: $0.cardId,
                    brand: $0.brand,
                    last4: $0.last4,
                    expMonth: $0.expMonth,
                    expYear: $0.expYear,
                    status: $0.status
                )
            }
            // Carry the persisted selection forward only if that card still
            // exists; otherwise fall back to the first real card.
            if selectedPaymentMethodID == nil || !paymentMethods.contains(where: { $0.id == selectedPaymentMethodID }) {
                selectedPaymentMethodID = paymentMethods.first?.id
            }
        } catch {
            paymentMethodsError = error.localizedDescription
        }
        isLoadingPaymentMethods = false
    }

    func selectPaymentMethod(_ method: PaymentMethod) {
        selectedPaymentMethodID = method.id
        Haptics.selection()
        persist()
    }

    // MARK: - Shipping addresses

    var selectedAddress: ShippingAddress? {
        shippingAddresses.first { $0.id == selectedAddressID }
    }

    func addAddress(
        label: String,
        recipientName: String,
        line1: String,
        line2: String,
        city: String,
        state: String,
        postalCode: String,
        country: String
    ) {
        let address = ShippingAddress(
            id: UUID(), label: label, recipientName: recipientName, line1: line1,
            line2: line2, city: city, state: state, postalCode: postalCode, country: country
        )
        shippingAddresses.append(address)
        selectedAddressID = address.id
        Haptics.success()
        persist()
    }

    func selectAddress(_ address: ShippingAddress) {
        selectedAddressID = address.id
        Haptics.selection()
        persist()
    }

    func deleteAddress(_ address: ShippingAddress) {
        shippingAddresses.removeAll { $0.id == address.id }
        if selectedAddressID == address.id {
            selectedAddressID = shippingAddresses.first?.id
        }
        persist()
    }

    // MARK: - Demo controls

    /// Full reset so the demo can be replayed in front of judges without
    /// restarting the app.
    func resetDemo() {
        path.removeAll()
        banner = nil
        auditEvents.removeAll()
        reportsByWatchlist.removeAll()
        artByWatchlist.removeAll()
        watchlists = AppModel.seedWatchlists
        verificationSteps = VerificationStep.pipeline
        checkoutSteps = CheckoutStep.pipeline
        shippingAddresses = AppModel.seedAddresses
        selectedAddressID = shippingAddresses.first?.id
        Haptics.selection()
        persist()
    }

    // MARK: - Helpers

    private func setStatus(_ status: WatchStatus, forWatchlist id: UUID) {
        guard let index = watchlists.firstIndex(where: { $0.id == id }) else { return }
        watchlists[index].status = status
        persist()
    }

    private func record(
        kind: AuditEvent.Kind,
        cardName: String,
        title: String,
        subtitle: String,
        details: [AuditDetail]
    ) {
        auditEvents.insert(
            AuditEvent(
                id: UUID(),
                timestamp: .now,
                kind: kind,
                cardName: cardName,
                title: title,
                subtitle: subtitle,
                details: details
            ),
            at: 0
        )
        persist()
    }

    // MARK: - Seed data

    /// Two watchlists: one ends PASSED, one ends BLOCKED.
    /// Both must be demoable — the guardrail is the proof, not a footnote
    /// to the happy path.
    static var seedWatchlists: [Watchlist] {
        [
            Watchlist(
                cardName: "Charizard Base Set 1999",
                minimumGrade: .nine,
                maximumPrice: 350,
                scenario: .authentic
            ),
            Watchlist(
                cardName: "Blastoise Base Set 1999",
                minimumGrade: .eight,
                maximumPrice: 220,
                scenario: .forgedCertificate
            )
        ]
    }

    static var seedAddresses: [ShippingAddress] {
        [
            ShippingAddress(
                id: UUID(),
                label: "Home",
                recipientName: "Jordan Lee",
                line1: "1200 Market St",
                line2: "",
                city: "San Francisco",
                state: "CA",
                postalCode: "94102",
                country: "United States"
            )
        ]
    }
}
