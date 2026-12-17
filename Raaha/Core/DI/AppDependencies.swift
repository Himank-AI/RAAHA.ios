import Foundation
import Observation

/// Identifies how a dependency graph was constructed so production paths never
/// silently fall back to mocks without explicit instrumentation.
enum DependencyProfile: Equatable, Sendable {
    /// Phase 2 baseline: CoreLocation integration live; remaining phases use offline adapters.
    case livePhase2Baseline
    /// Explicit preview/test container using offline mock implementations.
    case preview
}

/// Central dependency injection container shared through SwiftUI's `@Environment`.
/// `init` intentionally has no default mock arguments so callers cannot silently
/// fall back to `MockPlacesRepository` or `MockLocationService`.
@MainActor
@Observable
final class AppDependencies {
    let profile: DependencyProfile
    let config: AppConfig
    let httpClient: HTTPClientProtocol
    let locationService: LocationProviding
    let placesRepository: PlacesRepository
    let directionsService: DirectionsProviding
    let weatherService: WeatherProviding
    let tripsRepository: TripsRepository

    init(
        profile: DependencyProfile,
        config: AppConfig,
        httpClient: HTTPClientProtocol,
        locationService: LocationProviding,
        placesRepository: PlacesRepository,
        directionsService: DirectionsProviding,
        weatherService: WeatherProviding,
        tripsRepository: TripsRepository
    ) {
        self.profile = profile
        self.config = config
        self.httpClient = httpClient
        self.locationService = locationService
        self.placesRepository = placesRepository
        self.directionsService = directionsService
        self.weatherService = weatherService
        self.tripsRepository = tripsRepository
    }

    static let live: AppDependencies = makeLive()

    /// Explicit production bootstrap factory.
    /// Phase 2: CoreLocation is live; Places, Directions, Weather use offline adapters
    /// until their respective integration phases.
    static func makeLive(config: AppConfig = .current) -> AppDependencies {
        AppDependencies(
            profile: .livePhase2Baseline,
            config: config,
            httpClient: URLSessionHTTPClient(),
            locationService: LocationService(),
            placesRepository: MockPlacesRepository(),
            directionsService: MockDirectionsService(),
            weatherService: MockWeatherService(),
            tripsRepository: LocalTripsRepository()
        )
    }

    static func preview(
        locationService: LocationProviding? = nil,
        placesRepository: PlacesRepository = MockPlacesRepository(),
        directionsService: DirectionsProviding = MockDirectionsService(),
        weatherService: WeatherProviding = MockWeatherService(),
        tripsRepository: TripsRepository = LocalTripsRepository()
    ) -> AppDependencies {
        AppDependencies(
            profile: .preview,
            config: AppConfig(),
            httpClient: URLSessionHTTPClient(),
            locationService: locationService ?? MockLocationService(),
            placesRepository: placesRepository,
            directionsService: directionsService,
            weatherService: weatherService,
            tripsRepository: tripsRepository
        )
    }
}
