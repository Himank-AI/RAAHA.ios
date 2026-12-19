import CoreLocation
import Foundation
import Observation

// MARK: - Mock / Offline Location Service

@MainActor
@Observable
final class MockLocationService: LocationProviding {
    var authorizationStatus: LocationAuthorizationState
    var currentLocation: CLLocation?
    var shouldThrowUnavailable: Bool = false

    var isInsideChennai: Bool {
        ChennaiServiceArea.shared.isUserInChennai(location: currentLocation)
    }

    init(
        authorizationStatus: LocationAuthorizationState = .authorized,
        currentLocation: CLLocation? = CLLocation(
            latitude: ChennaiServiceArea.shared.defaultCenter.latitude,
            longitude: ChennaiServiceArea.shared.defaultCenter.longitude
        )
    ) {
        self.authorizationStatus = authorizationStatus
        self.currentLocation = currentLocation
    }

    func requestWhenInUseAuthorization() {
        if authorizationStatus == .notDetermined {
            authorizationStatus = .authorized
        }
    }

    func requestCurrentLocation() async throws -> CLLocation {
        switch authorizationStatus {
        case .denied, .restricted:
            throw AppError.locationDenied
        case .notDetermined, .authorized:
            if shouldThrowUnavailable {
                throw AppError.locationUnavailable
            }
            if let currentLocation {
                return currentLocation
            }
            let fallback = CLLocation(
                latitude: ChennaiServiceArea.shared.defaultCenter.latitude,
                longitude: ChennaiServiceArea.shared.defaultCenter.longitude
            )
            currentLocation = fallback
            return fallback
        }
    }
}

// MARK: - Mock / Offline Places Repository (ExploreMockData-backed)

actor MockPlacesRepository: PlacesRepository {
    private var cache: [String: ExplorePlace]
    private var lastOrigin: CLLocationCoordinate2D?

    init(places: [ExplorePlace] = ExploreMockData.allPlaces) {
        let validPlaces = ChennaiServiceArea.shared.filterPlaces(places)
        self.cache = Dictionary(uniqueKeysWithValues: validPlaces.map { ($0.id, $0) })
    }

    func nearbyPlaces(
        center: CLLocationCoordinate2D?,
        filter: ExploreFilter,
        locality: String?
    ) async throws -> [ExplorePlace] {
        let effectiveOrigin = center ?? Self.coordinate(forLocality: locality) ?? lastOrigin
        if let effectiveOrigin {
            lastOrigin = effectiveOrigin
        }
        let filtered = ExploreMockData.filter(query: "", filter: filter, locality: locality)
        let valid = ChennaiServiceArea.shared.filterPlaces(filtered)
        let recalculated = Self.recalculatingAndSorting(valid, from: effectiveOrigin)
        updateCache(with: recalculated)
        return recalculated
    }

    func autocomplete(
        query: String,
        locality: String?,
        sessionToken: String?
    ) async throws -> [PlaceAutocompleteSuggestion] {
        try await autocomplete(query: query, locality: locality)
    }

    func autocomplete(
        query: String,
        locality: String?
    ) async throws -> [PlaceAutocompleteSuggestion] {
        let strings = ExploreMockData.searchSuggestions(for: query)
        return strings.map { suggestion in
            let matchedPlace = ExploreMockData.allPlaces.first {
                $0.name.caseInsensitiveCompare(suggestion) == .orderedSame
            }
            return PlaceAutocompleteSuggestion(
                id: matchedPlace?.id ?? suggestion,
                placeID: matchedPlace?.id,
                primaryText: suggestion,
                secondaryText: matchedPlace?.locality
            )
        }
    }

    func searchPlacesPage(
        query: String,
        filter: ExploreFilter,
        locality: String?,
        pageToken: String?
    ) async throws -> PlacesPage {
        let places = try await searchPlaces(query: query, filter: filter, locality: locality)
        return PlacesPage(places: places, nextPageToken: nil)
    }

    func searchPlaces(
        query: String,
        filter: ExploreFilter,
        locality: String?
    ) async throws -> [ExplorePlace] {
        let effectiveOrigin = Self.coordinate(forLocality: locality) ?? lastOrigin
        let filtered = ExploreMockData.filter(query: query, filter: filter, locality: locality)
        let valid = ChennaiServiceArea.shared.filterPlaces(filtered)
        let recalculated = Self.recalculatingAndSorting(valid, from: effectiveOrigin)
        updateCache(with: recalculated)
        return recalculated
    }

    func placeDetails(
        id: String,
        sessionToken: String?
    ) async throws -> ExplorePlace {
        try await placeDetails(id: id)
    }

    func placeDetails(id: String) async throws -> ExplorePlace {
        if let cached = cache[id], ChennaiServiceArea.shared.validate(place: cached) {
            return cached
        }
        if let found = ExploreMockData.allPlaces.first(where: { $0.id == id }),
           ChennaiServiceArea.shared.validate(place: found) {
            cache[found.id] = found
            return found
        }
        throw AppError.unavailable("Place not found inside the Chennai service area.")
    }

    func cachedPlace(id: String) async -> ExplorePlace? {
        guard let place = cache[id], ChennaiServiceArea.shared.validate(place: place) else {
            return nil
        }
        return place
    }

    private func updateCache(with places: [ExplorePlace]) {
        for place in places {
            cache[place.id] = place
        }
    }

    private static func coordinate(forLocality locality: String?) -> CLLocationCoordinate2D? {
        guard let locality = locality?.trimmingCharacters(in: .whitespacesAndNewlines),
              !locality.isEmpty else {
            return nil
        }
        return ChennaiServiceArea.shared.approvedLocalities.first {
            $0.name.caseInsensitiveCompare(locality) == .orderedSame
        }?.coordinate
    }

    private static func recalculatingAndSorting(
        _ places: [ExplorePlace],
        from origin: CLLocationCoordinate2D?
    ) -> [ExplorePlace] {
        guard let origin else { return places }
        return places
            .map { place in
                let meters = ChennaiServiceArea.haversineDistanceMeters(
                    from: origin,
                    to: place.coordinate
                )
                return place.withDistance(meters)
            }
            .sorted {
                ($0.distance ?? .greatestFiniteMagnitude) < ($1.distance ?? .greatestFiniteMagnitude)
            }
    }
}

// MARK: - Mock Directions Service

struct MockDirectionsService: DirectionsProviding {
    func estimateRoute(
        from origin: CLLocationCoordinate2D,
        to destination: CLLocationCoordinate2D,
        mode: TransportMode
    ) async throws -> RouteEstimate {
        let start = CLLocation(latitude: origin.latitude, longitude: origin.longitude)
        let end = CLLocation(latitude: destination.latitude, longitude: destination.longitude)
        let straightLineMeters = start.distance(from: end)
        let speedMetersPerSecond: Double
        switch mode {
        case .walk: speedMetersPerSecond = 1.35
        case .bike: speedMetersPerSecond = 4.2
        case .auto, .cab, .car: speedMetersPerSecond = 7.5
        case .bus: speedMetersPerSecond = 5.5
        case .train, .metro: speedMetersPerSecond = 10.0
        }
        let duration = max(straightLineMeters / speedMetersPerSecond, 180)
        return RouteEstimate(
            distanceMeters: straightLineMeters,
            expectedTravelTime: duration,
            coordinates: [origin, destination],
            isEstimated: true,
            note: "Offline estimate"
        )
    }
}

// MARK: - Mock Weather Service

struct MockWeatherService: WeatherProviding {
    func forecast(
        for coordinate: CLLocationCoordinate2D,
        at date: Date
    ) async throws -> WeatherForecast {
        WeatherForecast(
            temperatureCelsius: 34,
            precipitationProbability: 10,
            conditionSummary: "Sunny",
            symbolName: "sun.max.fill",
            isAvailable: true,
            note: "Offline preview forecast"
        )
    }
}

// MARK: - In-Memory Trips Repository (Phase 1 baseline; persistence wired in Phase 9)

actor LocalTripsRepository: TripsRepository {
    private var upcoming: [PlannedTrip]
    private var saved: [SavedJourney]
    private let recent: [RecentTrip]
    private let frequent: FrequentJourney

    init(
        upcoming: [PlannedTrip] = MockData.upcomingTrips,
        saved: [SavedJourney] = MockData.savedJourneys,
        recent: [RecentTrip] = MockData.recentTrips,
        frequent: FrequentJourney = MockData.frequentJourney
    ) {
        self.upcoming = upcoming
        self.saved = saved
        self.recent = recent
        self.frequent = frequent
    }

    func loadUpcomingTrips() async throws -> [PlannedTrip] {
        upcoming
    }

    func savePlannedTrip(_ trip: PlannedTrip) async throws {
        upcoming.removeAll { $0.id == trip.id }
        upcoming.insert(trip, at: 0)
    }

    func deletePlannedTrip(id: UUID) async throws {
        upcoming.removeAll { $0.id == id }
    }

    func loadSavedJourneys() async throws -> [SavedJourney] {
        saved
    }

    func toggleSavedJourneyBookmark(id: UUID) async throws -> [SavedJourney] {
        if let idx = saved.firstIndex(where: { $0.id == id }) {
            let current = saved[idx]
            saved[idx] = SavedJourney(
                id: current.id,
                name: current.name,
                route: current.route,
                imageName: current.imageName,
                isBookmarked: !current.isBookmarked
            )
        }
        return saved
    }

    func loadRecentTrips() async throws -> [RecentTrip] {
        recent
    }

    func loadFrequentJourney() async throws -> FrequentJourney {
        frequent
    }
}

// MARK: - Mock / Preview Supabase Session Provider

struct MockSupabaseSessionProvider: SupabaseSessionProviding {
    let token: String
    let userID: String

    init(
        token: String = "mock-header.mock-payload.mock-sig",
        userID: String = "mock-anon-user-id"
    ) {
        self.token = token
        self.userID = userID
    }

    func validAccessToken(forceRefresh: Bool) async throws -> String {
        token
    }

    func currentUserID() async -> String? {
        userID
    }

    func invalidateSession() async {}
}
