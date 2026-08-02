import Foundation

/// Calls the real planner: `POST {baseURL}/v1/plan` on the Yonder backend,
/// which holds `OPENAI_API_KEY` and does the actual OpenAI structured-output
/// call (see backend/src/planner.ts). The app never talks to OpenAI directly
/// — same reasoning as `PravaClient`: a client-side API key is a leaked key.
///
/// This is the app's real default (`TripViewModel.init`). `MockPlanner`
/// still exists for Previews and anywhere a backend isn't reachable.
struct HTTPPlannerClient: PlannerClient {
    let baseURL: URL
    private let session: URLSession

    /// Defaults to localhost:8787, matching `backend/src/config.ts`'s
    /// default port. The iOS Simulator shares the Mac's network, so this
    /// works unmodified for local development. A physical device needs the
    /// Mac's LAN IP instead — there is no way to detect that automatically,
    /// so it has to be passed in explicitly for device testing.
    init(baseURL: URL = URL(string: "http://localhost:8787")!, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    func proposeInitialPlan(brief: TripBrief, catalogue: Catalogue) async throws -> Plan {
        try await requestPlan(brief: brief, previous: nil, issues: [])
    }

    func repairPlan(
        previous: Plan,
        issues: [ValidationIssue],
        brief: TripBrief,
        catalogue: Catalogue
    ) async throws -> Plan {
        try await requestPlan(brief: brief, previous: previous, issues: issues.map(\.message))
    }

    private func requestPlan(brief: TripBrief, previous: Plan?, issues: [String]) async throws -> Plan {
        var request = URLRequest(url: baseURL.appendingPathComponent("v1/plan"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body = PlanRequest(
            destinationId: brief.destination.id,
            days: brief.days,
            budgetCapCents: brief.budgetCap.minorUnits,
            preference: brief.preference.rawValue,
            previousPlan: previous.map(PlanPayload.init),
            issues: issues
        )
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        request.httpBody = try encoder.encode(body)

        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw PlannerNetworkError.unreachable
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode(BackendErrorBody.self, from: data))?.error
            throw PlannerNetworkError.server(status: http.statusCode, message: message)
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let payload = try decoder.decode(PlanPayload.self, from: data)
        return payload.asPlan
    }
}

enum PlannerNetworkError: LocalizedError {
    case unreachable
    case server(status: Int, message: String?)

    var errorDescription: String? {
        switch self {
        case .unreachable:
            "Couldn't reach the Yonder backend."
        case .server(let status, let message):
            message ?? "Backend returned an error (HTTP \(status))."
        }
    }
}

// MARK: - Wire types

private struct BackendErrorBody: Decodable {
    let error: String?
}

private struct PlanRequest: Encodable {
    let destinationId: String
    let days: Int
    let budgetCapCents: Int
    let preference: String
    let previousPlan: PlanPayload?
    let issues: [String]
}

private struct PlanPayload: Codable {
    let version: Int
    let items: [PlanItemPayload]

    init(version: Int, items: [PlanItemPayload]) {
        self.version = version
        self.items = items
    }

    init(_ plan: Plan) {
        version = plan.version
        items = plan.items.map(PlanItemPayload.init)
    }

    var asPlan: Plan {
        Plan(version: version, items: items.map(\.asPlanItem))
    }
}

private struct PlanItemPayload: Codable {
    let skuId: String
    let day: Int
    let startMinutes: Int
    let reason: String

    init(skuId: String, day: Int, startMinutes: Int, reason: String) {
        self.skuId = skuId
        self.day = day
        self.startMinutes = startMinutes
        self.reason = reason
    }

    init(_ item: PlanItem) {
        skuId = item.skuID
        day = item.day
        startMinutes = item.startMinutes
        reason = item.reason
    }

    var asPlanItem: PlanItem {
        PlanItem(skuID: skuId, day: day, startMinutes: startMinutes, reason: reason)
    }
}
