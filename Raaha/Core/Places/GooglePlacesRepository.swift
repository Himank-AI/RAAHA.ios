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
    private let maxStoredTokenCount = 200
    /// Ephemeral capability tokens minted by Nearby responses (`placeId -> HMAC token`).
    /// Retained strictly in memory (FIFO-bounded), never storing Google Places business content.
    private var detailsTokensByPlaceID: [String: String] = [:]
    private var detailsTokenOrder: [String] = []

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

        var mappedPlaces: [ExplorePlace] = []
        mappedPlaces.reserveCapacity(response.places.count)
        for dto in response.places {
            guard let place = GooglePlacesMapper.mapToExplorePlace(dto, distanceOrigin: anchor) else {
                continue
            }
            if let token = dto.detailsToken?.trimmingCharacters(in: .whitespacesAndNewlines),
               !token.isEmpty {
                storeDetailsToken(token, for: place.id)
            }
            mappedPlaces.append(place)
        }
        return mappedPlaces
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
        let trimmedID = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let detailsToken = detailsTokensByPlaceID[trimmedID], !detailsToken.isEmpty else {
            throw AppError.unauthorized
        }
        do {
            let response = try await proxyClient.fetchDetails(placeId: trimmedID, detailsToken: detailsToken)
            guard let place = GooglePlacesMapper.mapToExplorePlace(response.place) else {
                throw AppError.outsideServiceArea
            }
            return place
        } catch AppError.unauthorized {
            removeDetailsToken(for: trimmedID)
            throw AppError.unauthorized
        }
    }

    func placeDetails(id: String) async throws -> ExplorePlace {
        try await placeDetails(id: id, sessionToken: nil)
    }

    /// Google Places content (names, hours, ratings, photos) cannot be cached across requests.
    func cachedPlace(id: String) async -> ExplorePlace? {
        nil
    }

    private func storeDetailsToken(_ token: String, for placeID: String) {
        if detailsTokensByPlaceID[placeID] == nil {
            detailsTokenOrder.append(placeID)
        }
        detailsTokensByPlaceID[placeID] = token

        while detailsTokenOrder.count > maxStoredTokenCount {
            let oldest = detailsTokenOrder.removeFirst()
            detailsTokensByPlaceID.removeValue(forKey: oldest)
        }
    }

    private func removeDetailsToken(for placeID: String) {
        detailsTokensByPlaceID.removeValue(forKey: placeID)
        detailsTokenOrder.removeAll { $0 == placeID }
    }
}
