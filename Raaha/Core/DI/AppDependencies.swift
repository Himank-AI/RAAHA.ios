import Foundation
import Observation

/// Identifies how a dependency graph was constructed so production paths never
/// silently fall back to mocks without explicit instrumentation.
enum DependencyProfile: Equatable, Sendable {
    /// Phase 3 baseline: CoreLocation and Google Places Explore (Nearby, Details, Photos) live;
    /// Directions, Weather, and Trips persistence use offline adapters until their phases.
    case livePhase3Baseline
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
    let placesPhotoLoader: PlacesPhotoLoading
    let directionsService: DirectionsProviding
    let weatherService: WeatherProviding
    let tripsRepository: TripsRepository

    init(
        profile: DependencyProfile,
        config: AppConfig,
        httpClient: HTTPClientProtocol,
        locationService: LocationProviding,
        placesRepository: PlacesRepository,
        placesPhotoLoader: PlacesPhotoLoading,
        directionsService: DirectionsProviding,
        weatherService: WeatherProviding,
        tripsRepository: TripsRepository
    ) {
        self.profile = profile
        self.config = config
        self.httpClient = httpClient
        self.locationService = locationService
        self.placesRepository = placesRepository
        self.placesPhotoLoader = placesPhotoLoader
        self.directionsService = directionsService
        self.weatherService = weatherService
        self.tripsRepository = tripsRepository
    }

    static let live: AppDependencies = makeLive()

    /// Explicit production bootstrap factory.
    /// Phase 3: CoreLocation and Google Places Explore (via Supabase `places-proxy`) are live;
    /// Directions, Weather, and Trips use offline adapters until their respective phases.
    static func makeLive(config: AppConfig = .current) -> AppDependencies {
        let httpClient = URLSessionHTTPClient()
        let authService = SupabaseAnonymousAuthService(
            config: config,
            httpClient: httpClient,
            sessionStore: KeychainSessionStore()
        )
        let proxyClient = SupabasePlacesProxyClient(
            config: config,
            httpClient: httpClient,
            authProvider: authService
        )
        let photoLoader = PlacesPhotoLoader(
            proxyClient: SupabasePlacesProxyClient(
                config: config,
                httpClient: PlacesPhotoLoader.makeEphemeralHTTPClient(),
                authProvider: authService
            )
        )

        #if DEBUG
        let useMockPlaces = ProcessInfo.processInfo.arguments.contains("-RAAHAUseMockPlaces")
        let placesRepository: PlacesRepository = useMockPlaces
            ? MockPlacesRepository()
            : GooglePlacesRepository(proxyClient: proxyClient)
        #else
        let placesRepository: PlacesRepository = GooglePlacesRepository(proxyClient: proxyClient)
        #endif

        return AppDependencies(
            profile: .livePhase3Baseline,
            config: config,
            httpClient: httpClient,
            locationService: LocationService(),
            placesRepository: placesRepository,
            placesPhotoLoader: photoLoader,
            directionsService: MockDirectionsService(),
            weatherService: MockWeatherService(),
            tripsRepository: LocalTripsRepository()
        )
    }

    static func preview(
        locationService: LocationProviding? = nil,
        placesRepository: PlacesRepository = MockPlacesRepository(),
        placesPhotoLoader: PlacesPhotoLoading = NoOpPlacesPhotoLoader(),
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
            placesPhotoLoader: placesPhotoLoader,
            directionsService: directionsService,
            weatherService: weatherService,
            tripsRepository: tripsRepository
        )
    }
}
