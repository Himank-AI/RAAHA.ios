import CoreLocation
import UIKit
import XCTest
@testable import Raaha

private final class PlacesStubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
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

private final class RecordingProxyClient: PlacesProxyClientProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var _nearbyCallCount = 0
    private var _detailsCallCount = 0
    private var _photoCallCount = 0
    private var _lastDetailsToken: String?
    private var _lastPhotoToken: String?

    var nearbyCallCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return _nearbyCallCount
    }

    var detailsCallCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return _detailsCallCount
    }

    var photoCallCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return _photoCallCount
    }

    var lastDetailsToken: String? {
        lock.lock()
        defer { lock.unlock() }
        return _lastDetailsToken
    }

    var lastPhotoToken: String? {
        lock.lock()
        defer { lock.unlock() }
        return _lastPhotoToken
    }

    nonisolated(unsafe) var nearbyHandler: ((CLLocationCoordinate2D, Double, ExploreFilter) throws -> PlacesNearbyResponseDTO)?
    nonisolated(unsafe) var detailsHandler: ((String) throws -> PlaceDetailsResponseDTO)?
    nonisolated(unsafe) var photoHandler: ((String, Int) async throws -> Data)?

    func fetchNearby(
        center: CLLocationCoordinate2D,
        radiusMeters: Double,
        filter: ExploreFilter
    ) async throws -> PlacesNearbyResponseDTO {
        lock.lock()
        _nearbyCallCount += 1
        lock.unlock()
        if let nearbyHandler {
            return try nearbyHandler(center, radiusMeters, filter)
        }
        return PlacesNearbyResponseDTO(places: [], nextPageToken: nil)
    }

    func fetchDetails(placeId: String, detailsToken: String?) async throws -> PlaceDetailsResponseDTO {
        lock.lock()
        _detailsCallCount += 1
        _lastDetailsToken = detailsToken
        lock.unlock()
        if let detailsHandler {
            return try detailsHandler(placeId)
        }
        throw AppError.unavailable("Missing details stub")
    }

    func fetchPhotoData(photoName: String, maxWidthPx: Int, photoToken: String?) async throws -> Data {
        lock.lock()
        _photoCallCount += 1
        _lastPhotoToken = photoToken
        lock.unlock()
        if let photoHandler {
            return try await photoHandler(photoName, maxWidthPx)
        }
        throw AppError.unavailable("Missing photo stub")
    }
}

final class GooglePlacesRepositoryTests: XCTestCase {

    override func tearDown() {
        PlacesStubURLProtocol.handler = nil
        super.tearDown()
    }

    private func makeStubbedHTTPClient() -> URLSessionHTTPClient {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.protocolClasses = [PlacesStubURLProtocol.self]
        return URLSessionHTTPClient(session: URLSession(configuration: config))
    }

    private var configuredAppConfig: AppConfig {
        AppConfig(
            supabaseURL: URL(string: "https://example-project.supabase.co"),
            supabaseAnonKey: "public-anon-test-key",
            placesProxyFunctionName: "places-proxy"
        )
    }

    @MainActor
    func testAppDependenciesMakeLiveWiresGooglePlacesRepositoryAndPhotoLoader() {
        let deps = AppDependencies.makeLive()
        XCTAssertEqual(deps.profile, .livePhase3Baseline)
        XCTAssertTrue(deps.placesRepository is GooglePlacesRepository)
        XCTAssertTrue(deps.placesPhotoLoader is PlacesPhotoLoader)
    }

    func testUnconfiguredSupabaseThrowsUnavailableWithZeroNetworkCalls() async {
        var calls = 0
        PlacesStubURLProtocol.handler = { _ in
            calls += 1
            throw URLError(.badURL)
        }

        let client = SupabasePlacesProxyClient(
            config: AppConfig(),
            httpClient: makeStubbedHTTPClient(),
            authProvider: MockSupabaseSessionProvider()
        )
        let repo = GooglePlacesRepository(proxyClient: client)

        do {
            _ = try await repo.nearbyPlaces(
                center: ChennaiServiceArea.shared.defaultCenter,
                filter: .all,
                locality: nil
            )
            XCTFail("Expected unavailable error when Supabase is unconfigured")
        } catch let error as AppError {
            XCTAssertEqual(error, .unavailable("Live places service is not configured yet."))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertEqual(calls, 0)
    }

    private static func bodyData(from request: URLRequest) -> Data? {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: bufferSize)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }

    func testProxyClientSendsExpectedAuthHeadersAndMapsNearbyResponse() async throws {
        var capturedHeaders: [String: String] = [:]
        var capturedAction: String?

        PlacesStubURLProtocol.handler = { req in
            capturedHeaders = req.allHTTPHeaderFields ?? [:]
            if let body = Self.bodyData(from: req),
               let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] {
                capturedAction = json["action"] as? String
            }
            let jsonPayload = """
            {
              "places": [
                {
                  "id": "ChIJ1234567890",
                  "name": "Saravana Bhavan",
                  "primaryType": "south_indian_restaurant",
                  "types": ["restaurant", "food"],
                  "address": "Tambaram West, Chengalpattu District, Chennai 600045",
                  "locality": "Tambaram",
                  "latitude": 12.9249,
                  "longitude": 80.1000,
                  "businessStatus": "OPERATIONAL",
                  "googleMapsUri": "https://maps.google.com/?cid=100",
                  "rating": null,
                  "reviewCount": null,
                  "openNow": null,
                  "weekdayHours": [],
                  "phoneNumber": null,
                  "websiteUrl": null,
                  "photo": null
                },
                {
                  "id": "ChIJ_OUTSIDE_MAHA",
                  "name": "Shore Temple",
                  "primaryType": "tourist_attraction",
                  "types": ["tourist_attraction"],
                  "address": "Mahabalipuram, Tamil Nadu",
                  "locality": "Mahabalipuram",
                  "latitude": 12.6165,
                  "longitude": 80.1993,
                  "businessStatus": "OPERATIONAL",
                  "googleMapsUri": "https://maps.google.com/?cid=200",
                  "rating": null,
                  "reviewCount": null,
                  "openNow": null,
                  "weekdayHours": [],
                  "phoneNumber": null,
                  "websiteUrl": null,
                  "photo": null
                }
              ],
              "nextPageToken": null
            }
            """
            let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, Data(jsonPayload.utf8))
        }

        let client = SupabasePlacesProxyClient(
            config: configuredAppConfig,
            httpClient: makeStubbedHTTPClient(),
            authProvider: MockSupabaseSessionProvider(token: "session.jwt.token", userID: "anon-user-1")
        )
        let repo = GooglePlacesRepository(proxyClient: client)

        let results = try await repo.nearbyPlaces(
            center: CLLocationCoordinate2D(latitude: 13.0418, longitude: 80.2341),
            filter: .restaurants,
            locality: nil
        )

        XCTAssertEqual(capturedAction, "nearby")
        XCTAssertEqual(capturedHeaders["apikey"], "public-anon-test-key")
        XCTAssertEqual(capturedHeaders["Authorization"], "Bearer session.jwt.token")
        // Tambaram (even when Chengalpattu District is mentioned in address) is preserved;
        // Mahabalipuram is excluded by administrative text checks.
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.id, "ChIJ1234567890")
        XCTAssertEqual(results.first?.source, .googlePlaces)
        XCTAssertNil(results.first?.rating)
        XCTAssertNil(results.first?.photoReference)
        XCTAssertEqual(results.first?.googleMapsURL?.absoluteString, "https://maps.google.com/?cid=100")
        XCTAssertTrue(results.first?.isApprovedForChennaiExplore ?? false)
    }

    func testProxyClientAlwaysSendsPublishableAPIKeyWithSessionBearerJWTNeverStaticKeyInBearer() async throws {
        var capturedHeaders: [String: String] = [:]
        PlacesStubURLProtocol.handler = { req in
            capturedHeaders = req.allHTTPHeaderFields ?? [:]
            let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, Data(#"{"places":[],"nextPageToken":null}"#.utf8))
        }

        let publishableConfig = AppConfig(
            supabaseURL: URL(string: "https://example-project.supabase.co"),
            supabaseAnonKey: "sb_publishable_test_key_value",
            placesProxyFunctionName: "places-proxy"
        )
        let sessionProvider = MockSupabaseSessionProvider(
            token: "eyJhbGciOiJFUzI1NiJ9.eyJzdWIiOiJhbm9uLTEiLCJyb2xlIjoiYXV0aGVudGljYXRlZCJ9.sig",
            userID: "anon-1"
        )
        let publishableClient = SupabasePlacesProxyClient(
            config: publishableConfig,
            httpClient: makeStubbedHTTPClient(),
            authProvider: sessionProvider
        )
        _ = try await publishableClient.fetchNearby(
            center: ChennaiServiceArea.shared.defaultCenter,
            radiusMeters: 2000,
            filter: .all
        )
        XCTAssertEqual(capturedHeaders["apikey"], "sb_publishable_test_key_value")
        XCTAssertEqual(
            capturedHeaders["Authorization"],
            "Bearer eyJhbGciOiJFUzI1NiJ9.eyJzdWIiOiJhbm9uLTEiLCJyb2xlIjoiYXV0aGVudGljYXRlZCJ9.sig"
        )
        XCTAssertFalse((capturedHeaders["Authorization"] ?? "").contains("sb_publishable_"))
    }

    func testNearbySkipsNetworkCallWhenAnchorIsWithin100MetersOfPolygonBoundary() async throws {
        let recording = RecordingProxyClient()
        let repo = GooglePlacesRepository(proxyClient: recording)

        // ~45 m north of southern E1-S6 polygon boundary (12.7620° N)
        let nearBoundary = CLLocationCoordinate2D(latitude: 12.76235, longitude: 80.23300)
        let results = try await repo.nearbyPlaces(center: nearBoundary, filter: .all, locality: nil)

        XCTAssertTrue(results.isEmpty)
        XCTAssertEqual(recording.nearbyCallCount, 0)
    }

    func testMapperAllowsSriperumbudurAndKanchipuramDistrictAddressesWhileExcludingOuterTowns() {
        let sriperumbudurDTO = PlaceDTO(
            id: "ChIJ_SRIPERUMBUDUR_1",
            name: "Sriperumbudur Highway Diner",
            primaryType: "restaurant",
            types: ["restaurant"],
            address: "NH48, Sriperumbudur, Kanchipuram District, Tamil Nadu 602105",
            locality: "Sriperumbudur",
            latitude: 12.96661,
            longitude: 79.94581
        )
        let oragadamDTO = PlaceDTO(
            id: "ChIJ_ORAGADAM_1",
            name: "Oragadam Tech Cafe",
            primaryType: "cafe",
            types: ["cafe"],
            address: "SH48, Oragadam, Kanchipuram, Tamil Nadu 602105",
            locality: "Oragadam",
            latitude: 12.83865,
            longitude: 79.94523
        )
        let kanchipuramCityDTO = PlaceDTO(
            id: "ChIJ_KANCHI_CITY",
            name: "Kanchipuram Silk House",
            primaryType: "store",
            types: ["store"],
            address: "Gandhi Road, Kanchipuram, Tamil Nadu",
            locality: "Kanchipuram",
            latitude: 12.8342,
            longitude: 79.7036
        )
        let thirukazhukundramDTO = PlaceDTO(
            id: "ChIJ_THIRUKAZHUKUNDRAM",
            name: "Vedagiriswarar Foothills",
            primaryType: "tourist_attraction",
            types: ["tourist_attraction"],
            address: "Thirukazhukundram, Tamil Nadu 603109",
            locality: "Thirukazhukundram",
            latitude: 12.60212,
            longitude: 80.05915
        )
        let thiruporurDTO = PlaceDTO(
            id: "ChIJ_THIRUPORUR",
            name: "Thiruporur Town Stop",
            primaryType: "restaurant",
            types: ["restaurant"],
            address: "OMR, Thiruporur, Tamil Nadu",
            locality: "Thiruporur",
            latitude: 12.72586,
            longitude: 80.18952
        )

        XCTAssertNotNil(GooglePlacesMapper.mapToExplorePlace(sriperumbudurDTO))
        XCTAssertNotNil(GooglePlacesMapper.mapToExplorePlace(oragadamDTO))
        XCTAssertNil(GooglePlacesMapper.mapToExplorePlace(kanchipuramCityDTO))
        XCTAssertNil(GooglePlacesMapper.mapToExplorePlace(thirukazhukundramDTO))
        XCTAssertNil(GooglePlacesMapper.mapToExplorePlace(thiruporurDTO))
    }

    func testMapperExcludesKancheepuramLocalityAndOuterAddressTextWithChennaiLocalityFallback() {
        let kancheepuramCityDTO = PlaceDTO(
            id: "ChIJ_KANCHEEPURAM_CITY",
            name: "Kancheepuram Heritage Temple",
            primaryType: "tourist_attraction",
            types: ["tourist_attraction"],
            address: "Sannadhi Street, Kancheepuram, Tamil Nadu 631502",
            locality: "Kancheepuram",
            latitude: 12.8342,
            longitude: 79.7036
        )
        let mamallapuramAddressFallbackDTO = PlaceDTO(
            id: "ChIJ_MAMALLAPURAM_ADDR",
            name: "Coastal Relief Carving",
            primaryType: "tourist_attraction",
            types: ["tourist_attraction"],
            address: "East Raja Street, Mamallapuram, Tamil Nadu 603104",
            locality: "Chennai",
            latitude: 12.61960,
            longitude: 80.19365
        )
        let thirukazhukundramAddressFallbackDTO = PlaceDTO(
            id: "ChIJ_THIRUKAZHUKUNDRAM_ADDR",
            name: "Hilltop Shrine Steps",
            primaryType: "tourist_attraction",
            types: ["tourist_attraction"],
            address: "Sannathi Street, Thirukazhukundram, Tamil Nadu 603109",
            locality: "Chennai",
            latitude: 12.60212,
            longitude: 80.05915
        )

        XCTAssertNil(GooglePlacesMapper.mapToExplorePlace(kancheepuramCityDTO))
        XCTAssertNil(GooglePlacesMapper.mapToExplorePlace(mamallapuramAddressFallbackDTO))
        XCTAssertNil(GooglePlacesMapper.mapToExplorePlace(thirukazhukundramAddressFallbackDTO))
    }

    func testPlaceDetailsNeverCachesContentAndHydratesAttributionsAndHours() async throws {
        let recording = RecordingProxyClient()
        recording.nearbyHandler = { _, _, _ in
            PlacesNearbyResponseDTO(
                places: [
                    PlaceDTO(
                        id: "ChIJ1234567890",
                        name: "Murugan Idli Shop",
                        primaryType: "restaurant",
                        types: ["restaurant"],
                        address: "T. Nagar, Chennai",
                        locality: "T. Nagar",
                        latitude: 13.0418,
                        longitude: 80.2341,
                        businessStatus: "OPERATIONAL",
                        googleMapsUri: "https://maps.google.com/?cid=555",
                        detailsToken: "1999999999.signed_details_token"
                    )
                ],
                nextPageToken: nil
            )
        }
        recording.detailsHandler = { placeID in
            PlaceDetailsResponseDTO(
                place: PlaceDTO(
                    id: placeID,
                    name: "Murugan Idli Shop",
                    primaryType: "restaurant",
                    types: ["restaurant"],
                    address: "T. Nagar, Chennai",
                    locality: "T. Nagar",
                    latitude: 13.0418,
                    longitude: 80.2341,
                    businessStatus: "OPERATIONAL",
                    googleMapsUri: "https://maps.google.com/?cid=555",
                    rating: 4.5,
                    reviewCount: 3200,
                    openNow: true,
                    weekdayHours: ["Monday: 7:00 AM – 10:30 PM"],
                    phoneNumber: "+91 44 2815 0000",
                    websiteUrl: "https://muruganidlishop.example",
                    photo: PlacePhotoDTO(
                        name: "places/ChIJ1234567890/photos/AX9876543210",
                        photoToken: "1999999999.signed_photo_token",
                        googleMapsUri: "https://www.google.com/maps/contrib/photo123",
                        flagContentUri: "https://www.google.com/local/imagery/report/?cb=1",
                        authorAttributions: [
                            PlaceAuthorAttributionDTO(
                                displayName: "Asha Photographer",
                                uri: "https://www.google.com/maps/contrib/author1"
                            )
                        ]
                    )
                )
            )
        }

        let repo = GooglePlacesRepository(proxyClient: recording)

        // Nearby authorizes the Place ID via ephemeral detailsToken before Details succeeds.
        _ = try await repo.nearbyPlaces(center: ChennaiServiceArea.shared.defaultCenter, filter: .all, locality: nil)

        let first = try await repo.placeDetails(id: "ChIJ1234567890")
        let cached = await repo.cachedPlace(id: "ChIJ1234567890")
        let second = try await repo.placeDetails(id: "ChIJ1234567890")

        XCTAssertNil(cached, "Google Places content must never be returned from cachedPlace(id:)")
        XCTAssertEqual(recording.detailsCallCount, 2, "Every details request must fetch fresh from server")
        XCTAssertEqual(recording.lastDetailsToken, "1999999999.signed_details_token")
        XCTAssertEqual(first.rating, 4.5)
        XCTAssertEqual(second.reviewCount, 3200)
        XCTAssertEqual(first.website?.absoluteString, "https://muruganidlishop.example")
        XCTAssertEqual(first.weekdayHours, ["Monday: 7:00 AM – 10:30 PM"])
        XCTAssertEqual(first.googleMapsURL?.absoluteString, "https://maps.google.com/?cid=555")
        XCTAssertEqual(first.photoReference, "places/ChIJ1234567890/photos/AX9876543210")
        XCTAssertEqual(first.photoToken, "1999999999.signed_photo_token")
        XCTAssertEqual(first.photoAttribution?.displayName, "Asha Photographer")
        XCTAssertEqual(first.photoAttribution?.authorURL?.absoluteString, "https://www.google.com/maps/contrib/author1")
        XCTAssertEqual(first.photoAttribution?.googleMapsPhotoURL?.absoluteString, "https://www.google.com/maps/contrib/photo123")
        XCTAssertEqual(first.photoAttribution?.flagContentURL?.absoluteString, "https://www.google.com/local/imagery/report/?cb=1")
    }

    func testPlaceDetailsRejectsArbitraryPlaceIDWithoutNearbyToken() async {
        let recording = RecordingProxyClient()
        let repo = GooglePlacesRepository(proxyClient: recording)

        do {
            _ = try await repo.placeDetails(id: "ChIJ_UNAPPROVED_PLACE")
            XCTFail("Expected unauthorized error for arbitrary Place ID without Nearby token")
        } catch let error as AppError {
            XCTAssertEqual(error, .unauthorized)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        XCTAssertEqual(recording.detailsCallCount, 0)
    }

    func testSearchAndAutocompleteAreDeferredUnderB3WithoutNetworkCalls() async {
        let recording = RecordingProxyClient()
        let repo = GooglePlacesRepository(proxyClient: recording)

        do {
            _ = try await repo.autocomplete(query: "coffee", locality: nil, sessionToken: "tok")
            XCTFail("Expected deferred search unavailability error")
        } catch let error as AppError {
            XCTAssertEqual(error, .unavailable(GooglePlacesRepository.deferredSearchMessage))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        do {
            _ = try await repo.searchPlacesPage(query: "coffee", filter: .cafes, locality: nil, pageToken: nil)
            XCTFail("Expected deferred search unavailability error")
        } catch let error as AppError {
            XCTAssertEqual(error, .unavailable(GooglePlacesRepository.deferredSearchMessage))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        XCTAssertEqual(recording.nearbyCallCount, 0)
        XCTAssertEqual(recording.detailsCallCount, 0)
    }

    func testPhotoLoaderValidatesResourceNamesAndDeduplicatesInFlightWithoutPostCompletionCache() async throws {
        let recording = RecordingProxyClient()
        let tinyPNG = Data([0x89, 0x50, 0x4E, 0x47])
        recording.photoHandler = { _, _ in
            try await Task.sleep(for: .milliseconds(30))
            return tinyPNG
        }

        let loader = PlacesPhotoLoader(proxyClient: recording)

        // Rejects invalid path-traversal or external URL photo references
        do {
            _ = try await loader.loadPhotoData(photoReference: "https://evil.example/a.jpg", maxWidthPx: 900)
            XCTFail("Expected invalid photo reference rejection")
        } catch let error as AppError {
            XCTAssertEqual(error, .unavailable("Invalid photo reference."))
        }

        let validRef = "places/ChIJ1234567890/photos/AX9876543210"

        // Concurrent in-flight calls share one request and forward photoToken
        async let d1 = loader.loadPhotoData(photoReference: validRef, maxWidthPx: 900, photoToken: "1999999999.tok")
        async let d2 = loader.loadPhotoData(photoReference: validRef, maxWidthPx: 900, photoToken: "1999999999.tok")
        let (r1, r2) = try await (d1, d2)
        XCTAssertEqual(r1, tinyPNG)
        XCTAssertEqual(r2, tinyPNG)
        XCTAssertEqual(recording.photoCallCount, 1)
        XCTAssertEqual(recording.lastPhotoToken, "1999999999.tok")

        // Subsequent call after completion fetches fresh (no persistent or NSCache storage)
        _ = try await loader.loadPhotoData(photoReference: validRef, maxWidthPx: 900, photoToken: "1999999999.tok")
        XCTAssertEqual(recording.photoCallCount, 2)
    }

    func testProxyClientRejectsNonImageMIMEAndMaps501And503Errors() async {
        let client = SupabasePlacesProxyClient(
            config: configuredAppConfig,
            httpClient: makeStubbedHTTPClient(),
            authProvider: MockSupabaseSessionProvider()
        )

        PlacesStubURLProtocol.handler = { req in
            let res = HTTPURLResponse(
                url: req.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "text/html"]
            )!
            return (res, Data("<html>bad</html>".utf8))
        }

        do {
            _ = try await client.fetchPhotoData(
                photoName: "places/ChIJ1234567890/photos/AX9876543210",
                maxWidthPx: 900
            )
            XCTFail("Expected invalidResponse for non-image MIME")
        } catch let error as AppError {
            XCTAssertEqual(error, .invalidResponse)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        PlacesStubURLProtocol.handler = { req in
            let res = HTTPURLResponse(url: req.url!, statusCode: 503, httpVersion: nil, headerFields: nil)!
            let json = #"{"error":{"code":"rate_limiter_unavailable","message":"Rate limiter down"}}"#
            return (res, Data(json.utf8))
        }

        do {
            _ = try await client.fetchDetails(placeId: "ChIJ1234567890")
            XCTFail("Expected unavailable error for 503 rate_limiter_unavailable")
        } catch let error as AppError {
            XCTAssertEqual(error, .unavailable("Rate limiter down"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testURLSessionHTTPClientMapsCancellationToCancellationError() async {
        PlacesStubURLProtocol.handler = { _ in
            throw URLError(.cancelled)
        }
        let httpClient = makeStubbedHTTPClient()
        let request = URLRequest(url: URL(string: "https://example.com")!)

        do {
            _ = try await httpClient.data(for: request)
            XCTFail("Expected CancellationError")
        } catch is CancellationError {
            // Expected
        } catch {
            XCTFail("Expected CancellationError, got \(error)")
        }
    }
}
