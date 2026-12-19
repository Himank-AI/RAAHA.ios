import CoreLocation
import Foundation

// MARK: - Location

enum LocationAuthorizationState: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

@MainActor
protocol LocationProviding: AnyObject {
    var authorizationStatus: LocationAuthorizationState { get }
    var currentLocation: CLLocation? { get }
    var isInsideChennai: Bool { get }

    func requestWhenInUseAuthorization()
    func requestCurrentLocation() async throws -> CLLocation
    func requestCurrentLocation(bypassCache: Bool) async throws -> CLLocation
}

extension LocationProviding {
    func requestCurrentLocation(bypassCache: Bool) async throws -> CLLocation {
        try await requestCurrentLocation()
    }
}

// MARK: - Places

struct PlaceAutocompleteSuggestion: Identifiable, Hashable, Sendable {
    let id: String
    let placeID: String?
    let primaryText: String
    let secondaryText: String?

    var fullText: String {
        guard let secondaryText, !secondaryText.isEmpty else { return primaryText }
        return "\(primaryText), \(secondaryText)"
    }

    init(
        id: String = UUID().uuidString,
        placeID: String? = nil,
        primaryText: String,
        secondaryText: String? = nil
    ) {
        self.id = id
        self.placeID = placeID
        self.primaryText = primaryText
        self.secondaryText = secondaryText
    }
}

struct PlacesPage: Equatable, Sendable {
    let places: [ExplorePlace]
    let nextPageToken: String?

    init(places: [ExplorePlace], nextPageToken: String? = nil) {
        self.places = places
        self.nextPageToken = nextPageToken
    }
}

protocol PlacesRepository: Sendable {
    func nearbyPlaces(
        center: CLLocationCoordinate2D?,
        filter: ExploreFilter,
        locality: String?
    ) async throws -> [ExplorePlace]

    func autocomplete(
        query: String,
        locality: String?,
        sessionToken: String?
    ) async throws -> [PlaceAutocompleteSuggestion]

    func autocomplete(
        query: String,
        locality: String?
    ) async throws -> [PlaceAutocompleteSuggestion]

    func searchPlacesPage(
        query: String,
        filter: ExploreFilter,
        locality: String?,
        pageToken: String?
    ) async throws -> PlacesPage

    func searchPlaces(
        query: String,
        filter: ExploreFilter,
        locality: String?
    ) async throws -> [ExplorePlace]

    func placeDetails(
        id: String,
        sessionToken: String?
    ) async throws -> ExplorePlace

    func placeDetails(id: String) async throws -> ExplorePlace
    func cachedPlace(id: String) async -> ExplorePlace?
}

extension PlacesRepository {
    func autocomplete(
        query: String,
        locality: String?,
        sessionToken: String?
    ) async throws -> [PlaceAutocompleteSuggestion] {
        try await autocomplete(query: query, locality: locality)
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

    func placeDetails(id: String, sessionToken: String?) async throws -> ExplorePlace {
        try await placeDetails(id: id)
    }
}

// MARK: - Directions

struct RouteEstimate: Equatable, Sendable {
    let distanceMeters: CLLocationDistance
    let expectedTravelTime: TimeInterval
    let coordinates: [CLLocationCoordinate2D]
    let isEstimated: Bool
    let note: String?

    static func == (lhs: RouteEstimate, rhs: RouteEstimate) -> Bool {
        lhs.distanceMeters == rhs.distanceMeters
            && lhs.expectedTravelTime == rhs.expectedTravelTime
            && lhs.isEstimated == rhs.isEstimated
            && lhs.note == rhs.note
            && lhs.coordinates.count == rhs.coordinates.count
    }
}

protocol DirectionsProviding: Sendable {
    func estimateRoute(
        from origin: CLLocationCoordinate2D,
        to destination: CLLocationCoordinate2D,
        mode: TransportMode
    ) async throws -> RouteEstimate
}

// MARK: - Weather

struct WeatherForecast: Equatable, Sendable {
    let temperatureCelsius: Double
    let precipitationProbability: Int?
    let conditionSummary: String
    let symbolName: String
    let isAvailable: Bool
    let note: String?
}

protocol WeatherProviding: Sendable {
    func forecast(
        for coordinate: CLLocationCoordinate2D,
        at date: Date
    ) async throws -> WeatherForecast
}

// MARK: - Trips Persistence

protocol TripsRepository: Sendable {
    func loadUpcomingTrips() async throws -> [PlannedTrip]
    func savePlannedTrip(_ trip: PlannedTrip) async throws
    func deletePlannedTrip(id: UUID) async throws
    func loadSavedJourneys() async throws -> [SavedJourney]
    func toggleSavedJourneyBookmark(id: UUID) async throws -> [SavedJourney]
    func loadRecentTrips() async throws -> [RecentTrip]
    func loadFrequentJourney() async throws -> FrequentJourney
}
