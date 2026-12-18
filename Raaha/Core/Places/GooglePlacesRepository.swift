import CoreLocation
import Foundation

/// Policy-compliant production `PlacesRepository` backed by the Supabase `places-proxy` Edge Function.
///
/// Key Phase 3 guarantees:
/// - **Zero content or photo caching:** `cachedPlace(id:)` always returns `nil` per Google Places Terms.
/// - **B3 Boundary Governance:** Google Text Search & Autocomplete remain deferred pending written
///   Google policy/legal clearance. Nearby uses an unmodified first-party anchor and geodesic safe radius
///   measured against the canonical 17-edge Chennai polygon (skipping requests cleanly when `< 100 m`).
/// - **No point-in-polygon on Google coordinates:** Returned Google Places coordinates are never passed
///   into `ChennaiServiceArea.shared.contains(coordinate:)`.
actor GooglePlacesRepository: PlacesRepository {
    private let proxyClient: PlacesProxyClientProtocol
    private let defaultNearbyRadiusMeters: CLLocationDistance

    static let deferredSearchMessage =
        "Live Chennai keyword search and autocomplete are paused pending service-area policy clearance. Explore Nearby Spots and Chennai Localities below."

    init(
        proxyClient: PlacesProxyClientProtocol,
        defaultNearbyRadiusMeters: CLLocationDistance = 5_000
    ) {
        self.proxyClient = proxyClient
        self.defaultNearbyRadiusMeters = defaultNearbyRadiusMeters
    }

    func nearbyPlaces(
        center: CLLocationCoordinate2D?,
        filter: ExploreFilter,
        locality: String?
    ) async throws -> [ExplorePlace] {
        let anchor = center ?? ChennaiServiceArea.shared.defaultCenter

        guard let safeRadius = ChennaiServiceArea.shared.safeNearbyRadiusMeters(
            from: anchor,
            requestedRadius: defaultNearbyRadiusMeters
        ) else {
            return []
        }

        let response = try await proxyClient.fetchNearby(
            center: anchor,
            radiusMeters: safeRadius,
            filter: filter
        )

        return response.places.compactMap { dto in
            GooglePlacesMapper.mapToExplorePlace(dto, distanceOrigin: anchor)
        }
    }

    func autocomplete(
        query: String,
        locality: String?,
        sessionToken: String?
    ) async throws -> [PlaceAutocompleteSuggestion] {
        throw AppError.unavailable(Self.deferredSearchMessage)
    }

    func autocomplete(
        query: String,
        locality: String?
    ) async throws -> [PlaceAutocompleteSuggestion] {
        try await autocomplete(query: query, locality: locality, sessionToken: nil)
    }

    func searchPlacesPage(
        query: String,
        filter: ExploreFilter,
        locality: String?,
        pageToken: String?
    ) async throws -> PlacesPage {
        throw AppError.unavailable(Self.deferredSearchMessage)
    }

    func searchPlaces(
        query: String,
        filter: ExploreFilter,
        locality: String?
    ) async throws -> [ExplorePlace] {
        throw AppError.unavailable(Self.deferredSearchMessage)
    }

    func placeDetails(
        id: String,
        sessionToken: String?
    ) async throws -> ExplorePlace {
        let response = try await proxyClient.fetchDetails(placeId: id)
        guard let place = GooglePlacesMapper.mapToExplorePlace(response.place) else {
            throw AppError.outsideServiceArea
        }
        return place
    }

    func placeDetails(id: String) async throws -> ExplorePlace {
        try await placeDetails(id: id, sessionToken: nil)
    }

    /// Google Places content (names, hours, ratings, photos) cannot be cached across requests.
    func cachedPlace(id: String) async -> ExplorePlace? {
        nil
    }
}
