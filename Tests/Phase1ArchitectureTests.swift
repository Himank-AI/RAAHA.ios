import CoreLocation
import XCTest
@testable import Raaha

// MARK: - URLProtocol Stub for HTTPClient Tests

private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

// MARK: - Spy Services for DI Verification

@MainActor
private final class SpyLocationService: LocationProviding {
    var authorizationStatus: LocationAuthorizationState = .authorized
    var currentLocation: CLLocation?
    var isInsideChennai: Bool { ChennaiServiceArea.shared.isUserInChennai(location: currentLocation) }

    init(location: CLLocation) {
        self.currentLocation = location
    }

    func requestWhenInUseAuthorization() {}
    func requestCurrentLocation() async throws -> CLLocation {
        guard let currentLocation else { throw AppError.locationUnavailable }
        return currentLocation
    }
}

private actor SpyPlacesRepository: PlacesRepository {
    private(set) var nearbyCenterReceived: CLLocationCoordinate2D?
    private(set) var searchQueriesReceived: [String] = []
    private(set) var autocompleteQueriesReceived: [String] = []
    private(set) var detailIDsReceived: [String] = []

    let stubPlace = ExplorePlace(
        id: "spy_chennai_spot",
        name: "Spy Chennai Spot",
        category: .cafe,
        address: "10 Cathedral Road, Chennai",
        locality: "Gopalapuram",
        rating: 4.9,
        reviewCount: 42,
        openingStatus: "Open now",
        openNowFlag: true,
        businessStatus: .operational,
        coordinate: CLLocationCoordinate2D(latitude: 13.0487, longitude: 80.2520)
    )

    func nearbyPlaces(
        center: CLLocationCoordinate2D?,
        filter: ExploreFilter,
        locality: String?
    ) async throws -> [ExplorePlace] {
        nearbyCenterReceived = center
        return [stubPlace]
    }

    func autocomplete(
        query: String,
        locality: String?
    ) async throws -> [PlaceAutocompleteSuggestion] {
        autocompleteQueriesReceived.append(query)
        return [PlaceAutocompleteSuggestion(placeID: stubPlace.id, primaryText: stubPlace.name, secondaryText: stubPlace.locality)]
    }

    func searchPlaces(
        query: String,
        filter: ExploreFilter,
        locality: String?
    ) async throws -> [ExplorePlace] {
        searchQueriesReceived.append(query)
        return [stubPlace]
    }

    func placeDetails(id: String) async throws -> ExplorePlace {
        detailIDsReceived.append(id)
        return stubPlace
    }

    func cachedPlace(id: String) async -> ExplorePlace? {
        id == stubPlace.id ? stubPlace : nil
    }
}

// MARK: - Phase 1 Architecture Tests

final class Phase1ArchitectureTests: XCTestCase {

    override func tearDown() {
        StubURLProtocol.requestHandler = nil
        super.tearDown()
    }

    func testAppConfigDefaultsWithoutPlistSecrets() {
        let config = AppConfig(bundle: Bundle(for: Phase1ArchitectureTests.self))
        XCTAssertNil(config.supabaseURL)
        XCTAssertNil(config.supabaseAnonKey)
        XCTAssertFalse(config.isSupabaseConfigured)
        XCTAssertEqual(config.placesProxyFunctionName, "places-proxy")
        XCTAssertEqual(config.openMeteoBaseURL.absoluteString, "https://api.open-meteo.com/v1")
    }

    func testURLSessionHTTPClientDecodesAndMapsErrors() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = URLSessionHTTPClient(session: session)

        struct SamplePayload: Decodable, Equatable {
            let status: String
        }

        let url = URL(string: "https://example.com/test")!
        StubURLProtocol.requestHandler = { req in
            let response = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"status":"ok"}"#.utf8))
        }

        let decoded = try await client.decode(SamplePayload.self, for: URLRequest(url: url))
        XCTAssertEqual(decoded, SamplePayload(status: "ok"))

        StubURLProtocol.requestHandler = { req in
            let response = HTTPURLResponse(url: req.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        do {
            _ = try await client.data(for: URLRequest(url: url))
            XCTFail("Expected rateLimited error")
        } catch let error as AppError {
            XCTAssertEqual(error, .rateLimited)
        }
    }

    func testExplorePlaceOpenNowAndLoadStateEquality() {
        let coord = CLLocationCoordinate2D(latitude: 13.05, longitude: 80.28)
        let explicitClosed = ExplorePlace(
            id: "p1",
            name: "Sample",
            category: .restaurant,
            address: "Chennai",
            locality: "Mylapore",
            openingStatus: "Open · 9 AM – 5 PM",
            openNowFlag: false,
            coordinate: coord
        )
        XCTAssertEqual(explicitClosed.isOpenNow, false)

        let museumClosedTue = ExplorePlace(
            id: "p2",
            name: "Museum",
            category: .attraction,
            address: "Egmore",
            locality: "Egmore",
            openingStatus: "Open · 9:30 AM – 5:00 PM (Closed Fri)",
            coordinate: coord
        )
        XCTAssertEqual(museumClosedTue.isOpenNow, true)

        let reopensLater = ExplorePlace(
            id: "p3",
            name: "Cafe",
            category: .cafe,
            address: "Adyar",
            locality: "Adyar",
            openingStatus: "Reopens at 4:00 PM",
            coordinate: coord
        )
        XCTAssertNil(reopensLater.isOpenNow)

        let closedPrefix = ExplorePlace(
            id: "p4",
            name: "Shop",
            category: .shopping,
            address: "T. Nagar",
            locality: "T. Nagar",
            openingStatus: "Closed now",
            coordinate: coord
        )
        XCTAssertEqual(closedPrefix.isOpenNow, false)

        let updatedPlace = ExplorePlace(
            id: "p1",
            name: "Sample",
            category: .restaurant,
            address: "Chennai",
            locality: "Mylapore",
            rating: 4.8,
            reviewCount: 250,
            openingStatus: "Open now",
            openNowFlag: true,
            coordinate: coord
        )
        XCTAssertNotEqual(PlacesLoadState.loaded([explicitClosed]), PlacesLoadState.loaded([updatedPlace]))
    }

    func testTripPlanAllowedDateRangeTodayThroughNext7DaysWithTimezoneAndDSTEdgeCases() {
        // 1. Asia/Kolkata (UTC+05:30) around UTC midnight:
        //    2026-12-17 19:00:00 UTC == 2026-12-18 00:30:00 IST
        var istCalendar = Calendar(identifier: .gregorian)
        istCalendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let utcMidnightCross = utcCalendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 19, minute: 0))!
        let istRange = TripPlan.allowedDateRange(relativeTo: utcMidnightCross, calendar: istCalendar)

        let istDay0Midnight = istCalendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 0, minute: 0, second: 0))!
        let istDay7End = istCalendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 23, minute: 59, second: 59))!
        let istYesterdayEnd = istCalendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 23, minute: 59, second: 59))!
        let istDay8Start = istCalendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 0, minute: 0, second: 0))!

        XCTAssertEqual(istRange.lowerBound, istDay0Midnight)
        XCTAssertEqual(istRange.upperBound, istDay7End)
        XCTAssertTrue(TripPlan.isDateAllowed(istDay0Midnight, relativeTo: utcMidnightCross, calendar: istCalendar))
        XCTAssertTrue(TripPlan.isDateAllowed(istDay7End, relativeTo: utcMidnightCross, calendar: istCalendar))
        XCTAssertFalse(TripPlan.isDateAllowed(istYesterdayEnd, relativeTo: utcMidnightCross, calendar: istCalendar))
        XCTAssertFalse(TripPlan.isDateAllowed(istDay8Start, relativeTo: utcMidnightCross, calendar: istCalendar))
        XCTAssertEqual(TripPlan.clampedDate(istYesterdayEnd, relativeTo: utcMidnightCross, calendar: istCalendar), istDay0Midnight)
        XCTAssertEqual(TripPlan.clampedDate(istDay8Start, relativeTo: utcMidnightCross, calendar: istCalendar), istDay7End)

        // 2. DST Spring-Forward (23-hour day in America/New_York on 2026-03-08)
        var nyCalendar = Calendar(identifier: .gregorian)
        nyCalendar.timeZone = TimeZone(identifier: "America/New_York")!
        let dstSpringRef = nyCalendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 10, minute: 0))!
        let dstSpringRange = TripPlan.allowedDateRange(relativeTo: dstSpringRef, calendar: nyCalendar)
        let expectedSpringEnd = nyCalendar.date(from: DateComponents(year: 2026, month: 3, day: 14, hour: 23, minute: 59, second: 59))!
        XCTAssertEqual(dstSpringRange.upperBound, expectedSpringEnd)
        XCTAssertTrue(TripPlan.isDateAllowed(expectedSpringEnd, relativeTo: dstSpringRef, calendar: nyCalendar))

        // 3. DST Fall-Back (25-hour day in America/New_York on 2026-11-01)
        let dstFallRef = nyCalendar.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 23, minute: 59))!
        let dstFallRange = TripPlan.allowedDateRange(relativeTo: dstFallRef, calendar: nyCalendar)
        let expectedFallEnd = nyCalendar.date(from: DateComponents(year: 2026, month: 11, day: 7, hour: 23, minute: 59, second: 59))!
        XCTAssertEqual(dstFallRange.upperBound, expectedFallEnd)
        XCTAssertTrue(TripPlan.isDateAllowed(expectedFallEnd, relativeTo: dstFallRef, calendar: nyCalendar))
    }

    func testMockPlacesRepositoryFiltersOutsideBoundaryPlaces() async throws {
        let sfPlace = ExplorePlace(
            id: "sf_outside",
            name: "San Francisco Spot",
            category: .restaurant,
            address: "Market St",
            locality: "SF",
            coordinate: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        )
        let repo = MockPlacesRepository(places: [ExploreMockData.marinaBeach, sfPlace])
        let cachedSF = await repo.cachedPlace(id: "sf_outside")
        let cachedMarina = await repo.cachedPlace(id: ExploreMockData.marinaBeach.id)

        XCTAssertNil(cachedSF)
        XCTAssertNotNil(cachedMarina)

        let nearby = try await repo.nearbyPlaces(center: nil, filter: .all, locality: nil)
        XCTAssertFalse(nearby.isEmpty)
        XCTAssertTrue(nearby.allSatisfy { ChennaiServiceArea.shared.validate(place: $0) })
    }

    @MainActor
    func testAppDependenciesAndExploreViewModelUseInjectedServicesWithoutMockFallback() async {
        let customCoord = CLLocation(latitude: 13.0487, longitude: 80.2520)
        let spyLocation = SpyLocationService(location: customCoord)
        let spyRepo = SpyPlacesRepository()

        let deps = AppDependencies(
            profile: .preview,
            config: AppConfig(),
            httpClient: URLSessionHTTPClient(),
            locationService: spyLocation,
            placesRepository: spyRepo,
            placesPhotoLoader: NoOpPlacesPhotoLoader(),
            directionsService: MockDirectionsService(),
            weatherService: MockWeatherService(),
            tripsRepository: LocalTripsRepository()
        )

        let vm = ExploreViewModel(
            placesRepository: deps.placesRepository,
            locationService: deps.locationService
        )

        await vm.loadNearbyAsync()
        let receivedCoord = await spyRepo.nearbyCenterReceived
        XCTAssertEqual(receivedCoord?.latitude ?? 0, customCoord.coordinate.latitude, accuracy: 0.0001)
        XCTAssertEqual(receivedCoord?.longitude ?? 0, customCoord.coordinate.longitude, accuracy: 0.0001)
        XCTAssertEqual(vm.nearbyState.places.map(\.id), [spyRepo.stubPlace.id])

        await vm.searchAsync(query: "spy")
        let queries = await spyRepo.searchQueriesReceived
        let autoQueries = await spyRepo.autocompleteQueriesReceived
        XCTAssertEqual(queries, ["spy"])
        XCTAssertEqual(autoQueries, ["spy"])
        XCTAssertEqual(vm.searchState.places.map(\.id), [spyRepo.stubPlace.id])

        let resolved = await vm.resolvePlace(id: spyRepo.stubPlace.id)
        XCTAssertEqual(resolved?.id, spyRepo.stubPlace.id)
    }
}
