import CoreLocation
import XCTest
@testable import Raaha

@MainActor
private final class ExploreMockLocationProvider: LocationProviding {
    var authorizationStatus: LocationAuthorizationState
    var currentLocation: CLLocation?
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

    func requestWhenInUseAuthorization() {}

    func requestCurrentLocation() async throws -> CLLocation {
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
    var detailsResult: ExplorePlace?
    var searchDelayNanoseconds: UInt64 = 0
    var errorToThrow: Error?

    func setNearbyResult(_ places: [ExplorePlace]) {
        nearbyResult = places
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

    func fetchNearby(
        center: CLLocationCoordinate2D,
        radiusMeters: Double,
        filter: ExploreFilter
    ) async throws -> PlacesNearbyResponseDTO {
        nearbyCount += 1
        return PlacesNearbyResponseDTO(places: [], nextPageToken: nil)
    }

    func fetchDetails(placeId: String) async throws -> PlaceDetailsResponseDTO {
        detailsCount += 1
        throw AppError.unavailable("Not used in test")
    }

    func fetchPhotoData(photoName: String, maxWidthPx: Int) async throws -> Data {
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
}
