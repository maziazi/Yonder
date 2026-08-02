//
//  BackendClient.swift
//  Yonder — Provenance
//
//  Talks to the real Node/TS backend (Yonder/backend), which itself makes
//  real calls to Prava's sandbox. No mocking on this side of the boundary —
//  every function here is a real HTTP round trip, and errors are surfaced
//  as thrown errors, never swallowed into a fake success.
//

import Foundation

enum BackendClientError: LocalizedError {
    case server(status: Int, message: String)
    case decoding(Error)
    case transport(Error)

    var errorDescription: String? {
        switch self {
        case .server(let status, let message):
            "Backend error (\(status)): \(message)"
        case .decoding(let error):
            "Failed to read the backend response: \(error.localizedDescription)"
        case .transport(let error):
            "Couldn't reach the backend: \(error.localizedDescription)"
        }
    }
}

struct CheckoutSessionResponse: Decodable {
    let id: String
    let iframeUrl: String
    let callbackUrl: String
}

struct CheckoutStatusResponse: Decodable {
    struct Steps: Decodable {
        let approvalReceived: Bool
        let cardIssued: Bool
        let checkoutDone: Bool
        let reported: Bool
    }
    struct Receipt: Decodable {
        let transactionNumber: String
        let pravaStatus: String
    }

    let status: String
    let steps: Steps
    let error: String?
    let receipt: Receipt?

    var isTerminal: Bool { status == "completed" || status == "failed" }
}

/// One card from the backend's pokemontcg.io mirror (backend/src/cardStore.ts
/// `MirroredCard`). Image fields stay `String` on the wire — `PokemonTCGService`
/// converts to `URL` the same way it always did, skipping cards with a bad URL
/// instead of failing the whole decode.
struct MirroredCardResponse: Decodable {
    let id: String
    let name: String
    let setName: String
    let cardNumber: String
    let rarity: String
    let category: String
    let imageURLSmall: String
    let imageURLLarge: String
    let price: Int
    let merchant: String
    let releaseDate: String
}

struct CardsQueryResponse: Decodable {
    let items: [MirroredCardResponse]
    let total: Int
    let page: Int
    let pageSize: Int
    let syncedAt: String?
}

struct CardsStatusResponse: Decodable {
    let syncedAt: String?
    let count: Int
}

/// One real saved card from Prava's `GET /v1/listCards` — never a full
/// number or CVV, just what's needed to tell cards apart and pre-select one.
struct SavedCardResponse: Decodable {
    let cardId: String
    let last4: String
    let brand: String
    let expMonth: Int
    let expYear: Int
    let maskedNumber: String
    let status: String
    let createdAt: String
}

struct ListCardsResponse: Decodable {
    let cards: [SavedCardResponse]
}

/// Real GPT-4o vision verdict on the listing photo (backend `/api/cards/inspect`,
/// backed by `visionClient.ts`'s `inspectCardPhoto`). Replaces the old local
/// dimension/aspect-ratio math for verification step 3.
struct PhotoInspectionResponse: Decodable {
    let authentic: Bool
    let confidence: String
    let reasoning: String
}

@MainActor
final class BackendClient {
    static let shared = BackendClient()

    /// Resolved once at launch, in priority order:
    ///
    ///   1. `-backendURL <url>` launch argument — no rebuild needed, the
    ///      fastest way to point a physical device at the Mac's LAN IP
    ///      right before a demo (`xcrun simctl launch ... -backendURL
    ///      http://192.168.1.23:4242`, or an Xcode scheme argument for a
    ///      real device run).
    ///   2. `BackendBaseURL` in Info.plist — a more permanent override,
    ///      same pattern as `PokemonTCGAPIKey`.
    ///   3. `http://127.0.0.1:4242` — only reachable from the Simulator
    ///      (it shares the Mac's loopback interface). A physical device
    ///      cannot reach this; step 1 or 2 is required for on-device demos.
    private(set) var baseURL: URL = BackendClient.resolveBaseURL()

    private let session = URLSession(configuration: .ephemeral)
    private let decoder = JSONDecoder()

    private init() {}

    /// Lets a settings screen or the demo-control menu override the URL at
    /// runtime without relaunching — useful if the Mac's IP changes mid-demo.
    func setBaseURL(_ url: URL) {
        baseURL = url
    }

    private static func resolveBaseURL() -> URL {
        let arguments = CommandLine.arguments
        if let flagIndex = arguments.firstIndex(of: "-backendURL"),
           arguments.indices.contains(flagIndex + 1),
           let url = URL(string: arguments[flagIndex + 1]) {
            return url
        }
        if let plistValue = Bundle.main.object(forInfoDictionaryKey: "BackendBaseURL") as? String,
           !plistValue.isEmpty,
           let url = URL(string: plistValue) {
            return url
        }
        return URL(string: "http://127.0.0.1:4242")!
    }

    /// Reachability + sync-completeness check — call this before a demo
    /// instead of manually curling `/api/cards/status`. Surfaced in
    /// DashboardView's toolbar menu.
    func cardsStatus() async throws -> CardsStatusResponse {
        try await get(path: "/api/cards/status")
    }

    func createCheckoutSession(
        itemName: String,
        amount: String,
        currency: String,
        merchantName: String,
        sellerHandle: String,
        cardId: String? = nil,
        address: ShippingAddress? = nil
    ) async throws -> CheckoutSessionResponse {
        var body: [String: Any] = [
            "itemName": itemName,
            "amount": amount,
            "currency": currency,
            "merchantName": merchantName,
            "sellerHandle": sellerHandle,
            "customerId": DeviceIdentity.customerId(),
        ]
        if let cardId {
            body["cardId"] = cardId
        }
        if let address {
            var addressBody: [String: Any] = [
                "recipientName": address.recipientName,
                "line1": address.line1,
                "city": address.city,
                "state": address.state,
                "postalCode": address.postalCode,
                "country": address.country,
            ]
            if !address.line2.isEmpty {
                addressBody["line2"] = address.line2
            }
            body["address"] = addressBody
        }
        return try await post(path: "/api/checkout/sessions", body: body)
    }

    /// Real saved cards from Prava (`GET /v1/listCards`, proxied so the
    /// device never holds the Prava secret key) — backs `PaymentMethodsView`.
    func fetchSavedCards() async throws -> [SavedCardResponse] {
        let response: ListCardsResponse = try await get(
            path: "/api/payment-methods",
            queryItems: [URLQueryItem(name: "customerId", value: DeviceIdentity.customerId())]
        )
        return response.cards
    }

    /// Tells the backend the hosted approval (real Face ID / passkey, inside
    /// Prava's own page) finished. Backend then runs poll -> checkout ->
    /// report-status in the background; poll `checkoutStatus` for progress.
    func completeCheckoutSession(id: String) async throws {
        let _: EmptyResponse = try await post(path: "/api/checkout/sessions/\(id)/complete", body: [:])
    }

    func checkoutStatus(id: String) async throws -> CheckoutStatusResponse {
        try await get(path: "/api/checkout/sessions/\(id)/status")
    }

    /// Best single-card match — backs `PokemonTCGService.search(cardName:setHint:)`,
    /// which is used for verification-flow art lookup.
    func lookupCard(name: String, setHint: String? = nil) async throws -> MirroredCardResponse {
        var queryItems = [URLQueryItem(name: "name", value: name)]
        if let setHint, !setHint.isEmpty {
            queryItems.append(URLQueryItem(name: "setHint", value: setHint))
        }
        return try await get(path: "/api/cards/lookup", queryItems: queryItems)
    }

    /// Real vision check on the listing photo — verification step 3.
    /// Throws on any backend/OpenAI failure; the caller (`ProvenanceAgent`)
    /// is responsible for treating that as a genuine step failure, never a
    /// silent pass.
    func inspectPhoto(imageUrl: String, cardName: String, setName: String) async throws -> PhotoInspectionResponse {
        try await post(path: "/api/cards/inspect", body: [
            "imageUrl": imageUrl,
            "cardName": cardName,
            "setName": setName,
        ])
    }

    /// Search + filter + sort + page over the backend's synced card mirror —
    /// backs `PokemonTCGService.searchMarketplace(query:)` and `browsePage(_:sort:)`.
    func queryCards(query: String? = nil, category: String? = nil, sort: String? = nil, page: Int? = nil, pageSize: Int? = nil) async throws -> CardsQueryResponse {
        var queryItems: [URLQueryItem] = []
        if let query, !query.isEmpty { queryItems.append(URLQueryItem(name: "q", value: query)) }
        if let category { queryItems.append(URLQueryItem(name: "category", value: category)) }
        if let sort { queryItems.append(URLQueryItem(name: "sort", value: sort)) }
        if let page { queryItems.append(URLQueryItem(name: "page", value: String(page))) }
        if let pageSize { queryItems.append(URLQueryItem(name: "pageSize", value: String(pageSize))) }
        return try await get(path: "/api/cards", queryItems: queryItems)
    }

    /// Registers this device's real APNs token so the backend can push a
    /// notification when a checkout flow reaches `completed`/`failed` —
    /// see `sessionStore.ts`'s `runFulfillment`. Safe to call every launch;
    /// the backend just re-stores the same token.
    func registerDeviceToken(_ token: String) async throws {
        let _: EmptyResponse = try await post(path: "/api/devices/register", body: ["deviceToken": token])
    }

    // MARK: - Plumbing

    private struct EmptyResponse: Decodable {}

    private func post<Response: Decodable>(
        path: String,
        body: [String: Any]
    ) async throws -> Response {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(request)
    }

    private func get<Response: Decodable>(path: String, queryItems: [URLQueryItem] = []) async throws -> Response {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)
        if !queryItems.isEmpty { components?.queryItems = queryItems }
        guard let url = components?.url else {
            throw BackendClientError.transport(URLError(.badURL))
        }
        let request = URLRequest(url: url)
        return try await send(request)
    }

    private func send<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw BackendClientError.transport(error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw BackendClientError.server(status: -1, message: "Invalid response")
        }

        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode([String: String].self, from: data))?["message"]
                ?? String(data: data, encoding: .utf8)
                ?? "Unknown error"
            throw BackendClientError.server(status: http.statusCode, message: message)
        }

        do {
            return try decoder.decode(Response.self, from: data)
        } catch {
            throw BackendClientError.decoding(error)
        }
    }
}
