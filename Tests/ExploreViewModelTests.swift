import CoreLocation
import SwiftUI
import XCTest
@testable import Raaha

@MainActor
private final class ExploreMockLocationProvider: LocationProviding {
    var authorizationStatus: LocationAuthorizationState
    var currentLocation: CLLocation?
    var simulatedAuthorizationOnRequest: LocationAuthorizationState?
    var simulatedLocationError: Error?
    private(set) var requestWhenInUseCalls = 0
    private(set) var requestCurrentLocationCalls = 0
    private(set) var bypassCacheFlags: [Bool] = []

    var isInsideChennai: Bool {
        ChennaiServiceArea.shared.isUserInChennai(location: currentLocation)
    }

    init(
        authorizationStatus: LocationAuthorizationState = .authorized,
        currentLocation: CLLocation? = nil
    ) {
        self.authorizationStatus = authorizationStatus
        self.currentLocation = currentLocation
    }

    func requestWhenInUseAuthorization() {
        requestWhenInUseCalls += 1
        if authorizationStatus == .notDetermined, let next = simulatedAuthorizationOnRequest {
            authorizationStatus = next
        }
    }

    func requestCurrentLocation() async throws -> CLLocation {
        try await requestCurrentLocation(bypassCache: false)
    }

    func requestCurrentLocation(bypassCache: Bool) async throws -> CLLocation {
        requestCurrentLocationCalls += 1
        bypassCacheFlags.append(bypassCache)
        if authorizationStatus == .notDetermined, let next = simulatedAuthorizationOnRequest {
            authorizationStatus = next
        }
        if authorizationStatus == .denied || authorizationStatus == .restricted {
            throw AppError.locationDenied
        }
        if let simulatedLocationError {
            throw simulatedLocationError
        }
        guard let currentLocation else { throw AppError.locationUnavailable }
        return currentLocation
    }
}

private actor ExploreMockPlacesRepository: PlacesRepository {
    private(set) var nearbyCenters: [CLLocationCoordinate2D] = []
    private(set) var nearbyFilters: [ExploreFilter] = []
    private(set) var nearbyLocalities: [String?] = []
    private(set) var autocompleteCalls: [(query: String, token: String?)] = []
    private(set) var searchPageCalls: [(query: String, pageToken: String?)] = []
    private(set) var detailCalls: [(id: String, token: String?)] = []

    var nearbyResult: [ExplorePlace] = []
    var nearbyErrorsQueue: [Error] = []
    var detailsResult: ExplorePlace?
    var detailsErrorsQueue: [Error] = []
    var searchDelayNanoseconds: UInt64 = 0
    var errorToThrow: Error?

    func setNearbyResult(_ places: [ExplorePlace]) {
        nearbyResult = places
    }

    func setNearbyErrorsQueue(_ errors: [Error]) {
        nearbyErrorsQueue = errors
    }

    func setDetailsErrorsQueue(_ errors: [Error]) {
        detailsErrorsQueue = errors
    }

    func setDetailsResult(_ place: ExplorePlace) {
        detailsResult = place
    }

    func setSearchDelayNanoseconds(_ delay: UInt64) {
        searchDelayNanoseconds = delay
    }

    func setErrorToThrow(_ error: Error?) {
        errorToThrow = error
    }

    func nearbyPlaces(
        center: CLLocationCoordinate2D?,
        filter: ExploreFilter,
        locality: String?
    ) async throws -> [ExplorePlace] {
        if let center { nearbyCenters.append(center) }
        nearbyFilters.append(filter)
        nearbyLocalities.append(locality)
        if !nearbyErrorsQueue.isEmpty {
            throw nearbyErrorsQueue.removeFirst()
        }
        if let errorToThrow { throw errorToThrow }
        return nearbyResult
    }

    func autocomplete(
        query: String,
        locality: String?,
        sessionToken: String?
    ) async throws -> [PlaceAutocompleteSuggestion] {
        autocompleteCalls.append((query, sessionToken))
        if let errorToThrow { throw errorToThrow }
        return []
    }

    func autocomplete(query: String, locality: String?) async throws -> [PlaceAutocompleteSuggestion] {
        try await autocomplete(query: query, locality: locality, sessionToken: nil)
    }

    func searchPlacesPage(
        query: String,
        filter: ExploreFilter,
        locality: String?,
        pageToken: String?
    ) async throws -> PlacesPage {
        searchPageCalls.append((query, pageToken))
        if searchDelayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: searchDelayNanoseconds)
        }
        if let errorToThrow { throw errorToThrow }
        return PlacesPage(places: nearbyResult, nextPageToken: nil)
    }

    func searchPlaces(
        query: String,
        filter: ExploreFilter,
        locality: String?
    ) async throws -> [ExplorePlace] {
        try await searchPlacesPage(query: query, filter: filter, locality: locality, pageToken: nil).places
    }

    func placeDetails(id: String, sessionToken: String?) async throws -> ExplorePlace {
        detailCalls.append((id, sessionToken))
        if !detailsErrorsQueue.isEmpty {
            throw detailsErrorsQueue.removeFirst()
        }
        if let errorToThrow { throw errorToThrow }
        if let detailsResult { return detailsResult }
        throw AppError.unavailable("Missing detail")
    }

    func placeDetails(id: String) async throws -> ExplorePlace {
        try await placeDetails(id: id, sessionToken: nil)
    }

    func cachedPlace(id: String) async -> ExplorePlace? {
        nil
    }
}

private actor CountingProxySpy: PlacesProxyClientProtocol {
    private(set) var nearbyCount = 0
    private(set) var detailsCount = 0
    private(set) var photoCount = 0
    private(set) var receivedDetailsTokens: [String?] = []
    private(set) var receivedNearbyCenters: [CLLocationCoordinate2D] = []
    private(set) var receivedNearbyRadii: [Double] = []

    var nearbyResponsesQueue: [PlacesNearbyResponseDTO] = []
    var detailsOutcomesQueue: [Result<PlaceDetailsResponseDTO, Error>] = []

    func enqueueNearbyResponse(_ response: PlacesNearbyResponseDTO) {
        nearbyResponsesQueue.append(response)
    }

    func enqueueDetailsOutcome(_ outcome: Result<PlaceDetailsResponseDTO, Error>) {
        detailsOutcomesQueue.append(outcome)
    }

    func fetchNearby(
        center: CLLocationCoordinate2D,
        radiusMeters: Double,
        filter: ExploreFilter
    ) async throws -> PlacesNearbyResponseDTO {
        nearbyCount += 1
        receivedNearbyCenters.append(center)
        receivedNearbyRadii.append(radiusMeters)
        if !nearbyResponsesQueue.isEmpty {
            return nearbyResponsesQueue.removeFirst()
        }
        return PlacesNearbyResponseDTO(places: [], nextPageToken: nil)
    }

    func fetchDetails(placeId: String, detailsToken: String?) async throws -> PlaceDetailsResponseDTO {
        detailsCount += 1
        receivedDetailsTokens.append(detailsToken)
        if !detailsOutcomesQueue.isEmpty {
            switch detailsOutcomesQueue.removeFirst() {
            case .success(let dto):
                return dto
            case .failure(let error):
                throw error
            }
        }
        throw AppError.unavailable("Not used in test")
    }

    func fetchPhotoData(photoName: String, maxWidthPx: Int, photoToken: String?) async throws -> Data {
        photoCount += 1
        throw AppError.unavailable("Not used in test")
    }
}

@MainActor
final class ExploreViewModelTests: XCTestCase {

    private func samplePlace(id: String, name: String) -> ExplorePlace {
        ExplorePlace(
            id: id,
            name: name,
            category: .cafe,
            address: "T. Nagar, Chennai",
            locality: "T. Nagar",
            coordinate: CLLocationCoordinate2D(latitude: 13.0418, longitude: 80.2341),
            source: .googlePlaces
        )
    }

    func testNearbyFallsBackToChennaiDefaultWhenUserIsOutsideChennai() async {
        let sfLocation = CLLocation(latitude: 37.7749, longitude: -122.4194)
        let locationProvider = ExploreMockLocationProvider(currentLocation: sfLocation)
        let repo = ExploreMockPlacesRepository()
        await repo.setNearbyResult([samplePlace(id: "p1", name: "Chennai Cafe")])

        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)
        await vm.loadNearbyAsync()

        let centers = await repo.nearbyCenters
        XCTAssertEqual(centers.count, 1)
        XCTAssertEqual(centers.first?.latitude ?? 0, ChennaiServiceArea.shared.defaultCenter.latitude, accuracy: 0.0001)
        XCTAssertEqual(centers.first?.longitude ?? 0, ChennaiServiceArea.shared.defaultCenter.longitude, accuracy: 0.0001)
        XCTAssertEqual(vm.nearbyState.places.map(\.id), ["p1"])
    }

    func testSelectingLocalityCentersNearbyOnLocalityAndReturnsEmptyStateWhenResultsEmpty() async {
        let locationProvider = ExploreMockLocationProvider(currentLocation: nil)
        let repo = ExploreMockPlacesRepository()
        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)

        let mylapore = ChennaiServiceArea.shared.approvedLocalities.first { $0.name == "Mylapore" }!
        vm.selectedLocality = mylapore
        await vm.loadNearbyAsync()

        let centers = await repo.nearbyCenters
        let localities = await repo.nearbyLocalities
        XCTAssertEqual(centers.first?.latitude ?? 0, mylapore.coordinate.latitude, accuracy: 0.0001)
        XCTAssertEqual(localities, ["Mylapore"])
        XCTAssertEqual(vm.nearbyState, .empty)
    }

    func testOnQueryChangeDoesNotTriggerAutocompleteDebounceOrSearchNetworkCalls() async throws {
        let locationProvider = ExploreMockLocationProvider()
        let repo = ExploreMockPlacesRepository()
        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)

        vm.onQueryChange("f")
        vm.onQueryChange("filter coffee")
        try await Task.sleep(for: .milliseconds(420))

        let autoCalls = await repo.autocompleteCalls
        let searchCalls = await repo.searchPageCalls
        XCTAssertTrue(autoCalls.isEmpty, "B3 deferral: typing must not issue autocomplete calls")
        XCTAssertTrue(searchCalls.isEmpty, "B3 deferral: typing must not issue text search calls")

        vm.onQueryChange("")
        XCTAssertEqual(vm.searchState, .idle)
    }

    func testGooglePlacesRepositoryTypingSubmitRetryAndSearchAsyncSurfacePausedNoticeWithZeroProxyCalls() async throws {
        let locationProvider = ExploreMockLocationProvider()
        let spyProxy = CountingProxySpy()
        let repo = GooglePlacesRepository(proxyClient: spyProxy)
        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)

        XCTAssertTrue(vm.isSearchDeferredUnderB3)

        vm.query = "dosa"
        vm.onQueryChange("dosa")
        XCTAssertEqual(vm.searchState, .error(GooglePlacesRepository.deferredSearchMessage))

        vm.submitSearch("dosa")
        XCTAssertEqual(vm.searchState, .error(GooglePlacesRepository.deferredSearchMessage))

        vm.retrySearch()
        XCTAssertEqual(vm.searchState, .error(GooglePlacesRepository.deferredSearchMessage))

        await vm.searchAsync(query: "dosa")
        XCTAssertEqual(vm.searchState, .error(GooglePlacesRepository.deferredSearchMessage))

        // Changing category filter while search text is present refreshes Nearby
        // while keeping search paused without entering loading.
        vm.setFilter(.cafes)
        XCTAssertEqual(vm.searchState, .error(GooglePlacesRepository.deferredSearchMessage))

        try await Task.sleep(for: .milliseconds(40))

        let nearbyCount = await spyProxy.nearbyCount
        let detailsCount = await spyProxy.detailsCount
        let photoCount = await spyProxy.photoCount
        XCTAssertEqual(nearbyCount, 1, "Only setFilter(.cafes) Nearby refresh may touch the proxy")
        XCTAssertEqual(detailsCount, 0)
        XCTAssertEqual(photoCount, 0)

        vm.clearSearch()
        XCTAssertEqual(vm.searchState, .idle)
        XCTAssertEqual(vm.query, "")
    }

    func testDeferredB3SearchErrorSetsHonestErrorBannerWithoutCrash() async {
        let locationProvider = ExploreMockLocationProvider()
        let repo = ExploreMockPlacesRepository()
        await repo.setErrorToThrow(AppError.unavailable(GooglePlacesRepository.deferredSearchMessage))

        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)
        await vm.searchAsync(query: "dosa")

        XCTAssertEqual(vm.searchState, .error(GooglePlacesRepository.deferredSearchMessage))
    }

    func testResolvePlaceFetchesDetailsWhenUncachedAndReturnsNilOnFailure() async {
        let locationProvider = ExploreMockLocationProvider()
        let repo = ExploreMockPlacesRepository()
        let detail = samplePlace(id: "place_123", name: "Madras Coffee House")
        await repo.setDetailsResult(detail)

        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)
        let resolved = await vm.resolvePlace(id: "place_123")
        XCTAssertEqual(resolved?.id, "place_123")

        let detailCalls = await repo.detailCalls
        XCTAssertEqual(detailCalls.count, 1)
        XCTAssertEqual(detailCalls.first?.id, "place_123")
        XCTAssertNil(detailCalls.first?.token)

        await repo.setErrorToThrow(AppError.unavailable("Missing detail"))
        let failed = await vm.resolvePlace(id: "place_404")
        XCTAssertNil(failed)
    }

    func testClearSearchCancelsInFlightSearchAndResetsToIdle() async throws {
        let locationProvider = ExploreMockLocationProvider()
        let repo = ExploreMockPlacesRepository()
        await repo.setNearbyResult([samplePlace(id: "p1", name: "Coffee")])
        await repo.setSearchDelayNanoseconds(250_000_000)

        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)
        vm.query = "coffee"
        vm.submitSearch("coffee")
        try await Task.sleep(for: .milliseconds(20))

        vm.clearSearch()
        XCTAssertEqual(vm.searchState, .idle)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(vm.searchState, .idle)
    }

    // MARK: - P0 Location Permission, Refresh & Recovery Tests

    func testFirstAppearNotDeterminedRequestsPermissionAndLoadsFreshChennaiLocation() async {
        let tNagar = CLLocation(latitude: 13.0418, longitude: 80.2341)
        let locationProvider = ExploreMockLocationProvider(
            authorizationStatus: .notDetermined,
            currentLocation: tNagar
        )
        locationProvider.simulatedAuthorizationOnRequest = .authorized
        let repo = ExploreMockPlacesRepository()
        await repo.setNearbyResult([samplePlace(id: "p1", name: "T. Nagar Spot")])

        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)
        await vm.onAppearAsync()

        XCTAssertEqual(locationProvider.authorizationStatus, .authorized)
        XCTAssertEqual(locationProvider.requestCurrentLocationCalls, 1)
        XCTAssertFalse(vm.isUsingFallbackLocationCenter)
        XCTAssertNil(vm.locationFallbackReason)
        let centers = await repo.nearbyCenters
        XCTAssertEqual(centers.count, 1)
        XCTAssertEqual(centers.first?.latitude ?? 0, tNagar.coordinate.latitude, accuracy: 0.0001)

        // Subsequent onAppear should NOT re-prompt or repeatedly poll GPS.
        await vm.onAppearAsync()
        XCTAssertEqual(locationProvider.requestCurrentLocationCalls, 1)
        let centersAfterReappear = await repo.nearbyCenters
        XCTAssertEqual(centersAfterReappear.count, 1)
    }

    func testAuthorizedLocationAcquiresFreshGPSOnceAndSupportsExplicitRefreshAndRetry() async {
        let initialGPS = CLLocation(latitude: 13.0604, longitude: 80.2496) // Nungambakkam
        let updatedGPS = CLLocation(latitude: 13.0012, longitude: 80.2565) // Adyar
        let locationProvider = ExploreMockLocationProvider(
            authorizationStatus: .authorized,
            currentLocation: initialGPS
        )
        let repo = ExploreMockPlacesRepository()
        await repo.setNearbyResult([samplePlace(id: "p1", name: "Adyar Spot")])

        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)
        await vm.onAppearAsync()
        XCTAssertEqual(locationProvider.requestCurrentLocationCalls, 1)
        XCTAssertFalse(vm.isUsingFallbackLocationCenter)

        // Reappearing does not hammer GPS.
        await vm.onAppearAsync()
        XCTAssertEqual(locationProvider.requestCurrentLocationCalls, 1)

        // Simulate GPS moving and user pulling to refresh.
        locationProvider.currentLocation = updatedGPS
        await vm.refreshAsync()

        XCTAssertEqual(locationProvider.requestCurrentLocationCalls, 2)
        let centers = await repo.nearbyCenters
        XCTAssertEqual(centers.count, 2)
        XCTAssertEqual(centers.last?.latitude ?? 0, updatedGPS.coordinate.latitude, accuracy: 0.0001)
    }

    func testAuthorizedLocationFailureSurfacesHonestFallbackAndSupportsRetry() async {
        let tNagar = CLLocation(latitude: 13.0418, longitude: 80.2341)
        let locationProvider = ExploreMockLocationProvider(
            authorizationStatus: .authorized,
            currentLocation: nil
        )
        locationProvider.simulatedLocationError = AppError.locationUnavailable
        let repo = ExploreMockPlacesRepository()
        await repo.setNearbyResult([samplePlace(id: "p1", name: "Chennai Spot")])

        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)
        await vm.onAppearAsync()

        XCTAssertTrue(vm.isUsingFallbackLocationCenter)
        XCTAssertEqual(vm.locationFallbackReason, .locationUnavailable)
        XCTAssertEqual(vm.locationStatusMessage, AppError.locationUnavailable.errorDescription)

        // Fix becomes available -> manual Retry Location acquires GPS and clears fallback notice.
        locationProvider.simulatedLocationError = nil
        locationProvider.currentLocation = tNagar
        await vm.retryLocationAndNearbyAsync()

        XCTAssertFalse(vm.isUsingFallbackLocationCenter)
        XCTAssertNil(vm.locationFallbackReason)
        XCTAssertNil(vm.locationStatusMessage)
        let centers = await repo.nearbyCenters
        XCTAssertEqual(centers.last?.latitude ?? 0, tNagar.coordinate.latitude, accuracy: 0.0001)
    }

    func testDeniedAndRestrictedLocationNeverSilentlyClaimUserGPS() async {
        for status in [LocationAuthorizationState.denied, .restricted] {
            let locationProvider = ExploreMockLocationProvider(
                authorizationStatus: status,
                currentLocation: nil
            )
            let repo = ExploreMockPlacesRepository()
            await repo.setNearbyResult([samplePlace(id: "p1", name: "Central Chennai")])

            let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)
            await vm.onAppearAsync()

            XCTAssertEqual(locationProvider.requestCurrentLocationCalls, 0)
            XCTAssertTrue(vm.isUsingFallbackLocationCenter)
            XCTAssertEqual(vm.locationFallbackReason, .permissionDenied)
            XCTAssertEqual(vm.nearbyState.places.map(\.id), ["p1"])
        }
    }

    func testOutsideChennaiMarksFallbackAndExploreCentralChennaiReloadsCleanly() async {
        let bengaluru = CLLocation(latitude: 12.9716, longitude: 77.5946)
        let locationProvider = ExploreMockLocationProvider(
            authorizationStatus: .authorized,
            currentLocation: bengaluru
        )
        let repo = ExploreMockPlacesRepository()
        await repo.setNearbyResult([samplePlace(id: "p1", name: "Chennai Highlight")])

        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)
        await vm.onAppearAsync()

        XCTAssertTrue(vm.isUsingFallbackLocationCenter)
        XCTAssertEqual(vm.locationFallbackReason, .outsideChennai)

        vm.exploreCentralChennai()
        try? await Task.sleep(for: .milliseconds(40))

        XCTAssertNil(vm.selectedLocality)
        XCTAssertEqual(vm.activeFilter, .all)
        let centers = await repo.nearbyCenters
        XCTAssertEqual(centers.count, 2, "Explore Chennai action must reload Nearby even when already on .all")
    }

    func testNearbyRetryRecoversWithoutTriggeringDeferredB3Search() async throws {
        let chennai = CLLocation(latitude: 13.0418, longitude: 80.2341)
        let locationProvider = ExploreMockLocationProvider(
            authorizationStatus: .authorized,
            currentLocation: chennai
        )
        let spyProxy = CountingProxySpy()
        let repo = GooglePlacesRepository(proxyClient: spyProxy)
        let vm = ExploreViewModel(placesRepository: repo, locationService: locationProvider)

        let mockRepo = ExploreMockPlacesRepository()
        await mockRepo.setNearbyErrorsQueue([AppError.unavailable("Temporarily down")])
        await mockRepo.setNearbyResult([samplePlace(id: "p1", name: "Recovered Cafe")])
        let retryVM = ExploreViewModel(placesRepository: mockRepo, locationService: locationProvider)

        await retryVM.loadNearbyAsync()
        XCTAssertEqual(retryVM.nearbyState, .error("Temporarily down"))

        // Retrying Nearby succeeds without invoking autocomplete/search
        await retryVM.loadNearbyAsync()
        XCTAssertEqual(retryVM.nearbyState.places.map(\.id), ["p1"])
        let autocompleteCalls = await mockRepo.autocompleteCalls
        let searchCalls = await mockRepo.searchPageCalls
        XCTAssertTrue(autocompleteCalls.isEmpty)
        XCTAssertTrue(searchCalls.isEmpty)

        // With GooglePlacesRepository, deferred search remains off while Nearby works
        XCTAssertTrue(vm.isSearchDeferredUnderB3)
        XCTAssertEqual(vm.searchState, .idle)
    }

    func testPlaceDetailViewModelPreservesNearbyDataOnErrorAndSupportsManualRetry() async {
        let nearbyPlace = samplePlace(id: "p_detail_1", name: "Kapaleeshwarar Filter Coffee")
        let hydrated = ExplorePlace(
            id: "p_detail_1",
            name: "Kapaleeshwarar Filter Coffee",
            category: .cafe,
            address: "Mylapore, Chennai",
            locality: "Mylapore",
            phoneNumber: "+91 44 2464 1111",
            rating: 4.7,
            coordinate: nearbyPlace.coordinate,
            source: .googlePlaces
        )

        let repo = ExploreMockPlacesRepository()
        await repo.setDetailsErrorsQueue([AppError.transport("Offline")])
        await repo.setDetailsResult(hydrated)

        let detailVM = PlaceDetailViewModel()
        await detailVM.loadInitialDetailsIfNeeded(for: nearbyPlace, repository: repo)

        XCTAssertNil(detailVM.hydratedPlace)
        XCTAssertEqual(detailVM.detailsErrorKind, .network)
        XCTAssertNotNil(detailVM.detailsErrorMessage)
        XCTAssertFalse(detailVM.isLoadingDetails)

        // Must NOT auto-retry: still only 1 call
        let firstCallCount = await repo.detailCalls.count
        XCTAssertEqual(firstCallCount, 1)

        // Explicit manual retry recovers full hydrated place while Nearby fields were preserved
        await detailVM.retryDetails(for: nearbyPlace, repository: repo)
        let secondCallCount = await repo.detailCalls.count
        XCTAssertEqual(secondCallCount, 2)
        XCTAssertEqual(detailVM.hydratedPlace?.phoneNumber, "+91 44 2464 1111")
        XCTAssertNil(detailVM.detailsErrorMessage)
        XCTAssertNil(detailVM.detailsErrorKind)
    }

    func testPlaceDetailViewModelRefreshesCapabilityTokenOnExpiredTokenRetryAndMaps429And503() async {
        let nearbyPlace = samplePlace(id: "p_expired_1", name: "Marina Promenade")
        let hydrated = ExplorePlace(
            id: "p_expired_1",
            name: "Marina Promenade",
            category: .park,
            address: "Marina, Chennai",
            locality: "Marina",
            coordinate: nearbyPlace.coordinate,
            source: .googlePlaces
        )

        let repo = ExploreMockPlacesRepository()
        await repo.setDetailsErrorsQueue([AppError.unauthorized])
        await repo.setDetailsResult(hydrated)

        let detailVM = PlaceDetailViewModel()
        await detailVM.loadInitialDetailsIfNeeded(for: nearbyPlace, repository: repo)
        XCTAssertEqual(detailVM.detailsErrorKind, .expiredToken)

        actor RefreshCounter {
            var count = 0
            func increment() { count += 1 }
        }
        let refreshCounter = RefreshCounter()
        await detailVM.retryDetails(for: nearbyPlace, repository: repo) {
            await refreshCounter.increment()
        }
        let refreshedTokenCount = await refreshCounter.count
        XCTAssertEqual(refreshedTokenCount, 1)
        XCTAssertEqual(detailVM.hydratedPlace?.id, "p_expired_1")
        XCTAssertNil(detailVM.detailsErrorKind)

        // Verify explicit 401/403, 429, and 503 mappings
        XCTAssertEqual(PlaceDetailViewModel.classify(error: AppError.unauthorized).kind, .expiredToken)
        XCTAssertEqual(PlaceDetailViewModel.classify(error: AppError.httpStatus(401, nil)).kind, .expiredToken)
        XCTAssertEqual(PlaceDetailViewModel.classify(error: AppError.httpStatus(403, nil)).kind, .expiredToken)
        XCTAssertEqual(PlaceDetailViewModel.classify(error: AppError.rateLimited).kind, .rateLimited)
        XCTAssertEqual(PlaceDetailViewModel.classify(error: AppError.httpStatus(429, nil)).kind, .rateLimited)
        XCTAssertEqual(PlaceDetailViewModel.classify(error: AppError.httpStatus(503, "Backend busy")).kind, .serverUnavailable)
        XCTAssertEqual(PlaceDetailViewModel.classify(error: AppError.unavailable("Down")).kind, .serverUnavailable)
    }

    func testGooglePlacesRepositoryEndToEndExpiredTokenRetryRefreshesTokenViaNearby() async throws {
        let initialPlaceDTO = PlaceDTO(
            id: "ChIJ_chennai_retry",
            name: "Mylapore Express",
            primaryType: "cafe",
            types: ["cafe"],
            address: "Mylapore, Chennai",
            locality: "Mylapore",
            latitude: 13.0339,
            longitude: 80.2699,
            businessStatus: "OPERATIONAL",
            detailsToken: "tok_old_1"
        )
        let refreshedPlaceDTO = PlaceDTO(
            id: "ChIJ_chennai_retry",
            name: "Mylapore Express",
            primaryType: "cafe",
            types: ["cafe"],
            address: "Mylapore, Chennai",
            locality: "Mylapore",
            latitude: 13.0339,
            longitude: 80.2699,
            businessStatus: "OPERATIONAL",
            detailsToken: "tok_fresh_2"
        )
        let hydratedDTO = PlaceDTO(
            id: "ChIJ_chennai_retry",
            name: "Mylapore Express",
            primaryType: "cafe",
            types: ["cafe"],
            address: "12 Luz Church Rd, Mylapore, Chennai",
            locality: "Mylapore",
            latitude: 13.0339,
            longitude: 80.2699,
            businessStatus: "OPERATIONAL",
            rating: 4.8,
            reviewCount: 210,
            openNow: true,
            weekdayHours: ["Monday: 7:00 AM - 9:00 PM"],
            phoneNumber: "044 2498 0000",
            websiteUrl: "https://example.com"
        )

        let spyProxy = CountingProxySpy()
        await spyProxy.enqueueNearbyResponse(PlacesNearbyResponseDTO(places: [initialPlaceDTO], nextPageToken: nil))
        await spyProxy.enqueueNearbyResponse(PlacesNearbyResponseDTO(places: [refreshedPlaceDTO], nextPageToken: nil))
        await spyProxy.enqueueDetailsOutcome(.failure(AppError.unauthorized))
        await spyProxy.enqueueDetailsOutcome(.success(PlaceDetailsResponseDTO(place: hydratedDTO)))

        let repo = GooglePlacesRepository(proxyClient: spyProxy)
        let chennai = CLLocation(latitude: 13.0339, longitude: 80.2699)
        let locationProvider = ExploreMockLocationProvider(authorizationStatus: .authorized, currentLocation: chennai)
        let exploreVM = ExploreViewModel(placesRepository: repo, locationService: locationProvider)

        await exploreVM.onAppearAsync()
        let loadedPlace = try XCTUnwrap(exploreVM.nearbyState.places.first)

        let detailVM = PlaceDetailViewModel()
        await detailVM.loadInitialDetailsIfNeeded(for: loadedPlace, repository: repo)
        XCTAssertEqual(detailVM.detailsErrorKind, .expiredToken)

        await detailVM.retryDetails(for: loadedPlace, repository: repo) {
            await exploreVM.loadNearbyAsync(requestFreshLocation: false)
        }

        XCTAssertNil(detailVM.detailsErrorMessage)
        XCTAssertEqual(detailVM.hydratedPlace?.rating, 4.8)
        let tokens = await spyProxy.receivedDetailsTokens
        XCTAssertEqual(tokens, ["tok_old_1", "tok_fresh_2"])
    }

    // MARK: - Xcode GPX Location Simulation & CoreLocation Integration Tests

    func testSRMKattankulathurGPXFileExistsAndContainsValidWaypointInsideChennai() throws {
        let gpxURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("SRM_Kattankulathur.gpx")
        XCTAssertTrue(FileManager.default.fileExists(atPath: gpxURL.path), "Expected SRM_Kattankulathur.gpx at repository root")

        let data = try Data(contentsOf: gpxURL)
        final class GPXWaypointParser: NSObject, XMLParserDelegate {
            var rootElement: String?
            var waypoints: [(lat: String, lon: String, name: String)] = []
            private var inWpt = false
            private var inName = false
            private var currentLat = ""
            private var currentLon = ""
            private var currentName = ""

            func parser(
                _ parser: XMLParser,
                didStartElement elementName: String,
                namespaceURI: String?,
                qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]
            ) {
                if rootElement == nil {
                    rootElement = elementName
                }
                if elementName == "wpt" {
                    inWpt = true
                    currentLat = attributeDict["lat"] ?? ""
                    currentLon = attributeDict["lon"] ?? ""
                    currentName = ""
                } else if inWpt && elementName == "name" {
                    inName = true
                }
            }

            func parser(_ parser: XMLParser, foundCharacters string: String) {
                if inName {
                    currentName += string
                }
            }

            func parser(
                _ parser: XMLParser,
                didEndElement elementName: String,
                namespaceURI: String?,
                qualifiedName qName: String?
            ) {
                if elementName == "name" {
                    inName = false
                } else if elementName == "wpt" {
                    waypoints.append((currentLat, currentLon, currentName.trimmingCharacters(in: .whitespacesAndNewlines)))
                    inWpt = false
                }
            }
        }

        let delegate = GPXWaypointParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        XCTAssertTrue(parser.parse(), "SRM_Kattankulathur.gpx must parse as valid XML")
        XCTAssertEqual(delegate.rootElement, "gpx")
        XCTAssertEqual(delegate.waypoints.count, 1)

        let waypoint = try XCTUnwrap(delegate.waypoints.first)
        XCTAssertEqual(waypoint.name, "SRM Institute of Science and Technology, Kattankulathur")
        let lat = try XCTUnwrap(Double(waypoint.lat))
        let lon = try XCTUnwrap(Double(waypoint.lon))
        XCTAssertEqual(lat, 12.82344, accuracy: 1e-6)
        XCTAssertEqual(lon, 80.04504, accuracy: 1e-6)
        XCTAssertTrue(
            ChennaiServiceArea.shared.contains(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)),
            "SRM Kattankulathur GPX coordinate must fall inside the approved Chennai service boundary"
        )
    }

    func testSimulatedSRMLocationThroughCoreLocationDrivesNearbyDistancesAndPreservesMockDataset() async throws {
        let srmCoordinate = CLLocationCoordinate2D(latitude: 12.82344, longitude: 80.04504)
        let srmLocation = CLLocation(latitude: srmCoordinate.latitude, longitude: srmCoordinate.longitude)
        let locationProvider = ExploreMockLocationProvider(
            authorizationStatus: .authorized,
            currentLocation: srmLocation
        )

        // 1. MockPlacesRepository retains full ExploreMockData dataset and recalculates/sorts from SRM
        let mockRepo = MockPlacesRepository()
        let mockVM = ExploreViewModel(placesRepository: mockRepo, locationService: locationProvider)
        await mockVM.onAppearAsync()

        XCTAssertTrue(mockVM.isEffectiveLocationInChennai)
        XCTAssertFalse(mockVM.isUsingFallbackLocationCenter)
        XCTAssertNil(mockVM.locationFallbackReason)
        XCTAssertEqual(mockVM.distanceOrigin, .liveGPS)

        let expectedMockCount = ChennaiServiceArea.shared.filterPlaces(ExploreMockData.allPlaces).count
        let srmPlaces = mockVM.nearbyState.places
        XCTAssertEqual(srmPlaces.count, expectedMockCount)

        for idx in srmPlaces.indices {
            let expectedMeters = ChennaiServiceArea.haversineDistanceMeters(
                from: srmCoordinate,
                to: srmPlaces[idx].coordinate
            )
            XCTAssertEqual(srmPlaces[idx].distance ?? -1, expectedMeters, accuracy: 0.01)
            if idx > 0 {
                XCTAssertGreaterThanOrEqual(srmPlaces[idx].distance ?? 0, srmPlaces[idx - 1].distance ?? 0)
            }
        }

        // Changing simulated GPS location updates distances while preserving the mock dataset
        let tNagarCoordinate = CLLocationCoordinate2D(latitude: 13.0418, longitude: 80.2341)
        locationProvider.currentLocation = CLLocation(latitude: tNagarCoordinate.latitude, longitude: tNagarCoordinate.longitude)
        await mockVM.refreshAsync()

        let tNagarPlaces = mockVM.nearbyState.places
        XCTAssertEqual(tNagarPlaces.count, expectedMockCount)
        XCTAssertEqual(tNagarPlaces.first?.id, ExploreMockData.muruganIdliShop.id)
        XCTAssertEqual(tNagarPlaces.first?.distance ?? -1, 0, accuracy: 0.01)

        // 2. Live GooglePlacesRepository receives SRM as its live GPS search center
        locationProvider.currentLocation = srmLocation
        let targetPlaceDTO = PlaceDTO(
            id: "ChIJ_mylapore_spot",
            name: "Kapaleeshwarar Temple",
            primaryType: "tourist_attraction",
            types: ["tourist_attraction"],
            address: "Mylapore, Chennai",
            locality: "Mylapore",
            latitude: 13.0337,
            longitude: 80.2699,
            businessStatus: "OPERATIONAL",
            detailsToken: "tok_mylapore_1"
        )
        let spyProxy = CountingProxySpy()
        await spyProxy.enqueueNearbyResponse(PlacesNearbyResponseDTO(places: [targetPlaceDTO], nextPageToken: nil))

        let liveRepo = GooglePlacesRepository(proxyClient: spyProxy)
        let liveVM = ExploreViewModel(placesRepository: liveRepo, locationService: locationProvider)
        await liveVM.onAppearAsync()

        XCTAssertTrue(liveVM.isEffectiveLocationInChennai)
        XCTAssertEqual(liveVM.distanceOrigin, .liveGPS)

        let receivedCenters = await spyProxy.receivedNearbyCenters
        let receivedRadii = await spyProxy.receivedNearbyRadii
        XCTAssertEqual(receivedCenters.count, 1)
        XCTAssertEqual(receivedCenters[0].latitude, srmCoordinate.latitude, accuracy: 0.0001)
        XCTAssertEqual(receivedCenters[0].longitude, srmCoordinate.longitude, accuracy: 0.0001)
        XCTAssertGreaterThanOrEqual(receivedRadii[0], 100)

        let livePlace = try XCTUnwrap(liveVM.nearbyState.places.first)
        let expectedLiveMeters = ChennaiServiceArea.haversineDistanceMeters(
            from: srmCoordinate,
            to: CLLocationCoordinate2D(latitude: 13.0337, longitude: 80.2699)
        )
        XCTAssertEqual(livePlace.distance ?? -1, expectedLiveMeters, accuracy: 0.01)
    }

    // MARK: - Accessibility & Reduce Motion Tests

    func testExploreMotionPolicyRespectsReduceMotionSetting() {
        XCTAssertTrue(ExploreMotionPolicy.shouldAnimateShimmer(reduceMotion: false))
        XCTAssertFalse(ExploreMotionPolicy.shouldAnimateShimmer(reduceMotion: true))

        let snappy = Animation.snappy(duration: 0.25)
        XCTAssertNotNil(ExploreMotionPolicy.resolvedAnimation(snappy, reduceMotion: false))
        XCTAssertNil(ExploreMotionPolicy.resolvedAnimation(snappy, reduceMotion: true))

        var updatedValue = false
        ExploreMotionPolicy.performUpdate(reduceMotion: true, animation: snappy) {
            updatedValue = true
        }
        XCTAssertTrue(updatedValue)
    }

    func testPhotoAttributionAndGoogleMapsBadgeAccessibilityLabels() {
        let attribution = PlacePhotoAttribution(
            displayName: "Arjun Rao",
            authorURL: URL(string: "https://maps.google.com/maps/contrib/123"),
            googleMapsPhotoURL: URL(string: "https://maps.google.com/?cid=123"),
            flagContentURL: nil
        )
        XCTAssertEqual(
            PlaceDetailView.photoAttributionAccessibilityLabel(for: attribution),
            "Photo attribution: Arjun Rao"
        )
        XCTAssertEqual(
            PlaceDetailView.photoAttributionAccessibilityHint,
            "Opens source photo attribution on Google Maps"
        )
        XCTAssertEqual(
            GoogleMapsAttributionBadge.accessibilityLabelText,
            "Place data via Google Maps"
        )
    }

    // MARK: - Dynamic Mock Distance & Origin Labeling Tests

    func testMockPlacesRepositoryRecalculatesAndSortsDistancesFromTNagarAndAdyar() async throws {
        let repo = MockPlacesRepository()
        let tNagar = CLLocationCoordinate2D(latitude: 13.0418, longitude: 80.2341)
        let adyar = CLLocationCoordinate2D(latitude: 13.0012, longitude: 80.2565)

        let fromTNagar = try await repo.nearbyPlaces(center: tNagar, filter: .all, locality: nil)
        XCTAssertEqual(fromTNagar.first?.id, ExploreMockData.muruganIdliShop.id)
        XCTAssertEqual(fromTNagar.first?.distance ?? -1, 0, accuracy: 0.01)
        XCTAssertEqual(fromTNagar.first?.distanceText, "0 m away")

        // Verify strictly ascending distances matching Haversine formula
        for index in fromTNagar.indices {
            let place = fromTNagar[index]
            let expected = ChennaiServiceArea.haversineDistanceMeters(from: tNagar, to: place.coordinate)
            XCTAssertEqual(place.distance ?? -1, expected, accuracy: 0.01)
            if index > 0 {
                XCTAssertGreaterThanOrEqual(place.distance ?? 0, fromTNagar[index - 1].distance ?? 0)
            }
        }

        // Static fixture values remain untouched
        XCTAssertEqual(ExploreMockData.muruganIdliShop.distance, 1100)

        // Switching coordinate origin to Adyar recalculates & re-sorts dynamically
        let fromAdyar = try await repo.nearbyPlaces(center: adyar, filter: .all, locality: nil)
        let muruganFromAdyar = try XCTUnwrap(fromAdyar.first { $0.id == ExploreMockData.muruganIdliShop.id })
        let expectedMuruganFromAdyar = ChennaiServiceArea.haversineDistanceMeters(
            from: adyar,
            to: ExploreMockData.muruganIdliShop.coordinate
        )
        XCTAssertEqual(muruganFromAdyar.distance ?? -1, expectedMuruganFromAdyar, accuracy: 0.01)
        XCTAssertGreaterThan(muruganFromAdyar.distance ?? 0, 4000)

        // Search results reuse locality coordinate / active origin consistently
        let searchFromAdyar = try await repo.searchPlaces(query: "idli", filter: .all, locality: nil)
        let searchedMurugan = try XCTUnwrap(searchFromAdyar.first { $0.id == ExploreMockData.muruganIdliShop.id })
        XCTAssertEqual(searchedMurugan.distance ?? -1, expectedMuruganFromAdyar, accuracy: 0.01)
    }

    func testDistanceOriginLabelsForGPSDeniedOutsideChennaiAndLocality() async {
        // Live GPS inside Chennai
        let chennaiProvider = ExploreMockLocationProvider(
            authorizationStatus: .authorized,
            currentLocation: CLLocation(latitude: 13.0418, longitude: 80.2341)
        )
        let liveVM = ExploreViewModel(placesRepository: MockPlacesRepository(), locationService: chennaiProvider)
        await liveVM.onAppearAsync()
        XCTAssertEqual(liveVM.distanceOrigin, .liveGPS)
        XCTAssertEqual(ExploreMockData.marinaBeach.distanceText(for: liveVM.distanceOrigin), "1.2 km away")
        XCTAssertEqual(liveVM.distanceOrigin.detailCaption, "from you")

        // Selecting a Chennai locality uses the locality as the labeled origin
        let marina = ChennaiServiceArea.shared.approvedLocalities.first { $0.name == "Marina Beach" }
        liveVM.selectLocality(marina)
        try? await Task.sleep(for: .milliseconds(40))
        XCTAssertEqual(liveVM.distanceOrigin, .locality("Marina Beach"))
        XCTAssertEqual(ExploreMockData.marinaBeach.distanceText(for: liveVM.distanceOrigin), "1.2 km from Marina Beach")
        XCTAssertEqual(liveVM.distanceOrigin.detailCaption, "from Marina Beach")

        // Denied permission uses Central Chennai fallback (never .liveGPS)
        let deniedProvider = ExploreMockLocationProvider(authorizationStatus: .denied, currentLocation: nil)
        let deniedVM = ExploreViewModel(placesRepository: MockPlacesRepository(), locationService: deniedProvider)
        await deniedVM.onAppearAsync()
        XCTAssertEqual(deniedVM.distanceOrigin, .centralChennaiFallback)
        XCTAssertEqual(deniedVM.distanceOrigin.detailCaption, "from Central Chennai")
        XCTAssertEqual(
            ExploreMockData.marinaBeach.distanceText(for: deniedVM.distanceOrigin),
            "1.2 km from Central Chennai"
        )

        // Outside-Chennai GPS (Jharkhand) uses Central Chennai fallback cleanly
        let outsideProvider = ExploreMockLocationProvider(
            authorizationStatus: .authorized,
            currentLocation: CLLocation(latitude: 23.3441, longitude: 85.3096)
        )
        let outsideVM = ExploreViewModel(placesRepository: MockPlacesRepository(), locationService: outsideProvider)
        await outsideVM.onAppearAsync()
        XCTAssertEqual(outsideVM.distanceOrigin, .centralChennaiFallback)
        XCTAssertEqual(
            ExploreMockData.marinaBeach.distanceText(for: outsideVM.distanceOrigin),
            "1.2 km from Central Chennai"
        )
    }

    func testPlaceDetailViewModelPreservesNearbyDistanceWhenDetailsOmitsDistance() async {
        let nearbyPlace = ExplorePlace(
            id: "ChIJ_preserve_dist",
            name: "Buhari Hotel",
            category: .restaurant,
            address: "Mount Road, Chennai",
            locality: "Royapettah",
            distance: 2450,
            coordinate: CLLocationCoordinate2D(latitude: 13.0600, longitude: 80.2640),
            source: .googlePlaces
        )
        let detailsWithoutDistance = ExplorePlace(
            id: "ChIJ_preserve_dist",
            name: "Buhari Hotel",
            category: .restaurant,
            address: "Mount Road, Chennai",
            locality: "Royapettah",
            phoneNumber: "+91 44 2855 0000",
            distance: nil,
            rating: 4.5,
            coordinate: nearbyPlace.coordinate,
            source: .googlePlaces
        )

        let repo = ExploreMockPlacesRepository()
        await repo.setDetailsResult(detailsWithoutDistance)

        let detailVM = PlaceDetailViewModel()
        await detailVM.loadInitialDetailsIfNeeded(for: nearbyPlace, repository: repo)

        XCTAssertEqual(detailVM.hydratedPlace?.rating, 4.5)
        XCTAssertEqual(detailVM.hydratedPlace?.phoneNumber, "+91 44 2855 0000")
        XCTAssertEqual(detailVM.hydratedPlace?.distance, 2450)
        XCTAssertEqual(detailVM.hydratedPlace?.shortDistanceText, "2.5 km")
    }

    func testOnAppearUsesCacheWhileRefreshAndRetryBypassLocationCache() async {
        let provider = ExploreMockLocationProvider(
            authorizationStatus: .authorized,
            currentLocation: CLLocation(latitude: 13.0418, longitude: 80.2341)
        )
        let repo = ExploreMockPlacesRepository()
        let vm = ExploreViewModel(placesRepository: repo, locationService: provider)

        await vm.onAppearAsync()
        XCTAssertEqual(provider.bypassCacheFlags, [false])

        await vm.refreshAsync()
        XCTAssertEqual(provider.bypassCacheFlags, [false, true])

        await vm.retryLocationAndNearbyAsync()
        XCTAssertEqual(provider.bypassCacheFlags, [false, true, true])
    }

    func testPullToRefreshBypassesCacheAcrossTNagarBengaluruAndSRM() async {
        let testManager = TestableLocationManager()
        testManager.authorizationStatus = .authorizedWhenInUse
        testManager.nextLocation = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 13.0418, longitude: 80.2341),
            altitude: 0,
            horizontalAccuracy: 10,
            verticalAccuracy: 10,
            timestamp: Date()
        )
        let locationService = LocationService(locationManager: testManager)
        let mockRepo = MockPlacesRepository()
        let vm = ExploreViewModel(placesRepository: mockRepo, locationService: locationService)

        // 1. Initial load acquires T. Nagar location and populates cache
        await vm.onAppearAsync()
        XCTAssertEqual(testManager.requestLocationCallCount, 1)
        XCTAssertEqual(vm.distanceOrigin, .liveGPS)
        XCTAssertTrue(vm.isEffectiveLocationInChennai)
        XCTAssertNil(vm.locationFallbackReason)
        guard case .loaded(let tNagarSpots) = vm.nearbyState,
              let firstTNagar = tNagarSpots.first else {
            return XCTFail("Expected loaded mock spots at T. Nagar")
        }
        let marinaAtTNagar = tNagarSpots.first { $0.id == ExploreMockData.marinaBeach.id }?.distance ?? .greatestFiniteMagnitude
        XCTAssertLessThan(marinaAtTNagar, 7_000)
        XCTAssertNotNil(firstTNagar.distance)

        // 2. Switch GPX/location to Bengaluru within the 30s window and pull to refresh
        testManager.nextLocation = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 12.9716, longitude: 77.5946),
            altitude: 0,
            horizontalAccuracy: 10,
            verticalAccuracy: 10,
            timestamp: Date()
        )
        await vm.refreshAsync()

        XCTAssertEqual(testManager.requestLocationCallCount, 2)
        XCTAssertFalse(locationService.isInsideChennai)
        XCTAssertFalse(vm.isEffectiveLocationInChennai)
        XCTAssertEqual(vm.locationFallbackReason, .outsideChennai)
        XCTAssertEqual(vm.distanceOrigin, .centralChennaiFallback)

        // 3. Switch GPX/location back to SRM Kattankulathur within the 30s window and pull to refresh
        testManager.nextLocation = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 12.82344, longitude: 80.04504),
            altitude: 0,
            horizontalAccuracy: 10,
            verticalAccuracy: 10,
            timestamp: Date()
        )
        await vm.refreshAsync()

        XCTAssertEqual(testManager.requestLocationCallCount, 3)
        XCTAssertTrue(locationService.isInsideChennai)
        XCTAssertTrue(vm.isEffectiveLocationInChennai)
        XCTAssertNil(vm.locationFallbackReason)
        XCTAssertEqual(vm.distanceOrigin, .liveGPS)

        guard case .loaded(let srmSpots) = vm.nearbyState else {
            return XCTFail("Expected loaded mock spots at SRM")
        }
        let srmDistances = srmSpots.compactMap(\.distance)
        XCTAssertEqual(srmDistances, srmDistances.sorted(), "SRM spots should stay sorted by distance")
        let marinaFromSRM = srmSpots.first { $0.id == ExploreMockData.marinaBeach.id }?.distance ?? 0
        XCTAssertGreaterThan(marinaFromSRM, 30_000, "Marina Beach should reflect ~36 km distance from SRM")
    }
}
