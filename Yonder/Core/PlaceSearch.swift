import Foundation
import MapKit

/// A real-world place discovered via MapKit — anywhere in Indonesia, any
/// category. This is deliberately separate from `CatalogueItem`: MapKit gives
/// a name, a location, a category — never a price or a bookable time window,
/// so nothing here can ever feed the Validator. That is not a gap to fix; it
/// is why `isBookable` is hardcoded false. This layer exists to make the app
/// feel grounded in real places, not to expand what Yonder can actually sell.
/// Only `Catalogue`'s five curated SKUs are ever payable through the mandate.
struct DiscoveredPlace: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let category: String?
    let address: String?
    let phoneNumber: String?
    let url: URL?
    let latitude: Double
    let longitude: Double

    /// Always false. MapKit results carry no price or operating-window data,
    /// so the Validator has nothing to check — these places can only ever be
    /// shown for context, never proposed by the Planner or charged.
    let isBookable = false

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

enum PlaceSearchError: LocalizedError {
    case noResults(query: String)
    case underlying(String)

    var errorDescription: String? {
        switch self {
        case .noResults(let query):
            "No places found for \"\(query)\"."
        case .underlying(let message):
            "Place search failed: \(message)"
        }
    }
}

/// Thin wrapper over `MKLocalSearch`. Nationwide by design — searches take a
/// free-text query like "homestay Kaliurang" or "restoran Bandung" rather
/// than a fixed region, so this works anywhere in Indonesia without needing
/// a hardcoded city list or CoreLocation/live-position permission.
struct PlaceSearchService: Sendable {

    /// Roughly all of Indonesia (Sabang to Merauke). Used only as a search
    /// *hint* to bias results toward Indonesia — MKLocalSearch still ranks by
    /// text relevance first, so a well-formed query ("... Jakarta") matters
    /// more than this region does.
    private static let indonesiaRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: -2.5, longitude: 118.0),
        span: MKCoordinateSpan(latitudeDelta: 35, longitudeDelta: 45)
    )

    func search(_ query: String) async throws -> [DiscoveredPlace] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.region = Self.indonesiaRegion
        request.resultTypes = [.pointOfInterest]

        let response: MKLocalSearch.Response
        do {
            response = try await MKLocalSearch(request: request).start()
        } catch {
            throw PlaceSearchError.underlying(error.localizedDescription)
        }

        guard !response.mapItems.isEmpty else {
            throw PlaceSearchError.noResults(query: query)
        }

        return response.mapItems.compactMap { item -> DiscoveredPlace? in
            guard let name = item.name else { return nil }
            let coordinate = item.location.coordinate
            return DiscoveredPlace(
                id: "\(name)-\(coordinate.latitude)-\(coordinate.longitude)",
                name: name,
                category: item.pointOfInterestCategory?.rawValue,
                address: item.address?.fullAddress,
                phoneNumber: item.phoneNumber,
                url: item.url,
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            )
        }
    }
}
