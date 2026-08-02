import Foundation

/// What the app needs from the payment layer.
///
/// Note on naming: the iOS app never talks to Prava directly — the secret key
/// is server-side only. Every call here goes to the Yonder backend, which then
/// calls Prava. The protocol is named for the capability, not the transport.
///
/// Everything in the app is written against this protocol, never against the
/// live implementation. That is what keeps UI work unblocked while sandbox
/// behaviour is still being verified by the spike scripts.
protocol PravaClient: Sendable {
    /// Creates a payment session with `mandate_setup`. Returns whatever the
    /// traveller must do next to approve it.
    func requestApproval(total: Money, merchantName: String) async throws -> ApprovalRequest

    /// Waits for the approval to settle into an active mandate.
    func confirmApproval(sessionID: String) async throws -> Mandate

    /// Charges the mandate. No fresh passkey — that is the entire point of a
    /// mandate, and the behaviour spike S5 exists to verify.
    func charge(
        mandateID: String,
        amount: Money,
        reference: String,
        description: String
    ) async throws -> ChargeOutcome
}

/// How the traveller approves. Kept explicit so a simulated approval can never
/// be quietly presented as a real one.
enum ApprovalRequest: Sendable {
    /// Live: open this URL in ASWebAuthenticationSession. Real WebAuthn, real Face ID.
    case web(sessionID: String, url: URL)
    /// Mock: no browser, no biometrics. The trace must label this as simulated.
    case simulated(sessionID: String)

    var sessionID: String {
        switch self {
        case .web(let id, _), .simulated(let id): id
        }
    }

    var isSimulated: Bool {
        if case .simulated = self { return true }
        return false
    }
}

enum PravaClientError: LocalizedError {
    case mandateNotFound
    case sessionExpired
    case backendUnreachable(underlying: String)

    var errorDescription: String? {
        switch self {
        case .mandateNotFound:
            "That mandate no longer exists."
        case .sessionExpired:
            "The approval session expired. Prava sessions last 15 minutes."
        case .backendUnreachable(let underlying):
            "Couldn't reach the Yonder backend: \(underlying)"
        }
    }
}

// MARK: - Mock

/// Deterministic, free, instant-ish. Build and demo-rehearse against this.
///
/// The live sandbox test card is capped at 30 transactions per day and retries
/// count against it, so hitting the real thing during development would burn
/// the budget long before the flow is finished.
actor MockPravaClient: PravaClient {

    /// Small delays so the UI's loading states are exercised honestly rather
    /// than never appearing because everything resolves instantly.
    var latency: Duration = .milliseconds(450)

    private var mandates: [String: Mandate] = [:]
    private var chargeCount = 0
    /// Idempotency: the same reference must never charge twice.
    private var seenReferences: [String: ChargeOutcome] = [:]

    init(latency: Duration = .milliseconds(450)) {
        self.latency = latency
    }

    func requestApproval(total: Money, merchantName: String) async throws -> ApprovalRequest {
        try await Task.sleep(for: latency)
        return .simulated(sessionID: "mock_sess_\(UUID().uuidString.prefix(8))")
    }

    func confirmApproval(sessionID: String) async throws -> Mandate {
        try await Task.sleep(for: latency)
        // The cap the traveller approved. Deliberately set so that a realistic
        // 3-item plan fits, but a 4th item would not — that is the refusal beat.
        let cap = Money(dollars: 150)
        let mandate = Mandate(
            id: "mock_mdt_\(UUID().uuidString.prefix(8))",
            cap: cap,
            remaining: cap,
            merchantName: "Yonder Trips"
        )
        mandates[mandate.id] = mandate
        return mandate
    }

    func charge(
        mandateID: String,
        amount: Money,
        reference: String,
        description: String
    ) async throws -> ChargeOutcome {
        if let already = seenReferences[reference] { return already }

        try await Task.sleep(for: latency)

        guard let mandate = mandates[mandateID] else {
            throw PravaClientError.mandateNotFound
        }

        let outcome: ChargeOutcome
        if amount > mandate.remaining {
            // Network-level refusal: no credential is ever minted.
            outcome = .refused(reason: .exceedsMandateCap, remaining: mandate.remaining)
        } else {
            chargeCount += 1
            let remaining = mandate.remaining - amount
            mandates[mandateID] = Mandate(
                id: mandate.id,
                cap: mandate.cap,
                remaining: remaining,
                merchantName: mandate.merchantName
            )
            outcome = .approved(
                transactionID: String(format: "mock_txn_%03d", chargeCount),
                remaining: remaining
            )
        }

        seenReferences[reference] = outcome
        return outcome
    }

    // MARK: Test helpers

    func remaining(for mandateID: String) -> Money? {
        mandates[mandateID]?.remaining
    }
}
