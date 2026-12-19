import CoreLocation
import Foundation
import XCTest
@testable import Raaha

private final class AuthStubURLProtocol: URLProtocol, @unchecked Sendable {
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

private final class ThreadSafeSessionStore: SupabaseSessionStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: SupabaseSession?
    private(set) var saveCount = 0
    private(set) var clearCount = 0

    init(initial: SupabaseSession? = nil) {
        self.stored = initial
    }

    func loadSession() throws -> SupabaseSession? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func saveSession(_ session: SupabaseSession) throws {
        lock.lock()
        defer { lock.unlock() }
        stored = session
        saveCount += 1
    }

    func clearSession() throws {
        lock.lock()
        defer { lock.unlock() }
        stored = nil
        clearCount += 1
    }
}

final class SupabaseAuthServiceTests: XCTestCase {
    private var keychainServiceName = ""

    override func setUp() {
        super.setUp()
        keychainServiceName = "com.teamkahaani.raaha.test-auth.\(UUID().uuidString)"
        AuthStubURLProtocol.handler = nil
    }

    override func tearDown() {
        if !keychainServiceName.isEmpty {
            let store = KeychainSessionStore(service: keychainServiceName, account: "test_session")
            try? store.clearSession()
        }
        AuthStubURLProtocol.handler = nil
        super.tearDown()
    }

    private func makeStubbedHTTPClient() -> HTTPClientProtocol {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [AuthStubURLProtocol.self]
        cfg.urlCache = nil
        return URLSessionHTTPClient(session: URLSession(configuration: cfg))
    }

    private var sampleConfig: AppConfig {
        AppConfig(
            supabaseURL: URL(string: "https://example-project.supabase.co"),
            supabaseAnonKey: "sb_publishable_test_client_key",
            placesProxyFunctionName: "places-proxy"
        )
    }

    private func sessionJSON(
        accessToken: String,
        refreshToken: String,
        userID: String,
        expiresAt: TimeInterval
    ) -> Data {
        let raw = """
        {
          "access_token": "\(accessToken)",
          "refresh_token": "\(refreshToken)",
          "token_type": "bearer",
          "expires_in": 3600,
          "expires_at": \(Int(expiresAt)),
          "user": {
            "id": "\(userID)",
            "is_anonymous": true
          }
        }
        """
        return Data(raw.utf8)
    }

    func testKeychainSessionStoreSaveLoadUpdateAndClear() throws {
        let store = KeychainSessionStore(service: keychainServiceName, account: "test_session")
        XCTAssertNil(try store.loadSession())

        let first = SupabaseSession(
            accessToken: "hdr.payload1.sig",
            refreshToken: "refresh-1",
            expiresIn: 3600,
            expiresAt: Date(timeIntervalSince1970: 1_800_000_000),
            user: SupabaseUser(id: "user-1", isAnonymous: true)
        )
        try store.saveSession(first)
        XCTAssertEqual(try store.loadSession(), first)

        let updated = SupabaseSession(
            accessToken: "hdr.payload2.sig",
            refreshToken: "refresh-2",
            expiresIn: 3600,
            expiresAt: Date(timeIntervalSince1970: 1_800_003_600),
            user: SupabaseUser(id: "user-1", isAnonymous: true)
        )
        try store.saveSession(updated)
        XCTAssertEqual(try store.loadSession(), updated)

        try store.clearSession()
        XCTAssertNil(try store.loadSession())
    }

    func testAnonymousSignInPersistsAcrossServiceReinstantiationWithoutDuplicateSignup() async throws {
        let store = KeychainSessionStore(service: keychainServiceName, account: "test_session")
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        var signupCalls = 0
        var seenApikey: String?

        AuthStubURLProtocol.handler = { req in
            XCTAssertEqual(req.url?.path, "/auth/v1/signup")
            XCTAssertEqual(req.httpMethod, "POST")
            signupCalls += 1
            seenApikey = req.value(forHTTPHeaderField: "apikey")
            let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, self.sessionJSON(
                accessToken: "hdr.anonpayload.sig1",
                refreshToken: "ref-token-1",
                userID: "anon-uuid-123",
                expiresAt: now.timeIntervalSince1970 + 3600
            ))
        }

        let service1 = SupabaseAnonymousAuthService(
            config: sampleConfig,
            httpClient: makeStubbedHTTPClient(),
            sessionStore: store,
            now: { now }
        )

        let token1 = try await service1.validAccessToken()
        XCTAssertEqual(token1, "hdr.anonpayload.sig1")
        XCTAssertEqual(signupCalls, 1)
        XCTAssertEqual(seenApikey, "sb_publishable_test_client_key")

        // New instance simulating app relaunch reads persisted Keychain session with 0 network calls.
        let service2 = SupabaseAnonymousAuthService(
            config: sampleConfig,
            httpClient: makeStubbedHTTPClient(),
            sessionStore: store,
            now: { now.addingTimeInterval(120) }
        )

        let token2 = try await service2.validAccessToken()
        let userID2 = await service2.currentUserID()
        XCTAssertEqual(token2, "hdr.anonpayload.sig1")
        XCTAssertEqual(userID2, "anon-uuid-123")
        XCTAssertEqual(signupCalls, 1)
    }

    func testExpiringSessionRefreshesAutomaticallyWithSingleFlightCoalescing() async throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let expiringSession = SupabaseSession(
            accessToken: "hdr.old.sig",
            refreshToken: "refresh-abc",
            expiresIn: 3600,
            expiresAt: now.addingTimeInterval(30), // Within 60s expiry leeway
            user: SupabaseUser(id: "anon-uuid-999", isAnonymous: true)
        )
        let store = ThreadSafeSessionStore(initial: expiringSession)

        let lock = NSLock()
        var refreshCalls = 0
        AuthStubURLProtocol.handler = { req in
            XCTAssertEqual(req.url?.path, "/auth/v1/token")
            XCTAssertEqual(req.url?.query, "grant_type=refresh_token")
            lock.lock()
            refreshCalls += 1
            lock.unlock()
            Thread.sleep(forTimeInterval: 0.03)
            let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, self.sessionJSON(
                accessToken: "hdr.refreshed.sig2",
                refreshToken: "refresh-def",
                userID: "anon-uuid-999",
                expiresAt: now.timeIntervalSince1970 + 3600
            ))
        }

        let service = SupabaseAnonymousAuthService(
            config: sampleConfig,
            httpClient: makeStubbedHTTPClient(),
            sessionStore: store,
            now: { now }
        )

        let results = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    try await service.validAccessToken()
                }
            }
            var collected: [String] = []
            for try await token in group {
                collected.append(token)
            }
            return collected
        }

        XCTAssertEqual(results.count, 8)
        XCTAssertTrue(results.allSatisfy { $0 == "hdr.refreshed.sig2" })
        XCTAssertEqual(refreshCalls, 1, "Concurrent callers must coalesce into one single-flight refresh")
        XCTAssertEqual(try store.loadSession()?.refreshToken, "refresh-def")
    }

    func testRejectedRefreshFallsBackToAnonymousSignupWhereasTransientFailurePreservesSession() async throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let staleSession = SupabaseSession(
            accessToken: "hdr.stale.sig",
            refreshToken: "stale-refresh",
            expiresIn: 3600,
            expiresAt: now.addingTimeInterval(-10),
            user: SupabaseUser(id: "old-user", isAnonymous: true)
        )
        let store = ThreadSafeSessionStore(initial: staleSession)
        let service = SupabaseAnonymousAuthService(
            config: sampleConfig,
            httpClient: makeStubbedHTTPClient(),
            sessionStore: store,
            now: { now }
        )

        // 1. Transient 503 during refresh must NOT clear stored session or create orphan user
        AuthStubURLProtocol.handler = { req in
            XCTAssertEqual(req.url?.path, "/auth/v1/token")
            let res = HTTPURLResponse(url: req.url!, statusCode: 503, httpVersion: nil, headerFields: nil)!
            return (res, Data("{\"error\":\"unavailable\"}".utf8))
        }

        do {
            _ = try await service.validAccessToken()
            XCTFail("Expected 503 failure")
        } catch let error as AppError {
            guard case .httpStatus(503, _) = error else {
                return XCTFail("Expected httpStatus 503, got \(error)")
            }
        }
        XCTAssertEqual(try store.loadSession()?.refreshToken, "stale-refresh")
        XCTAssertEqual(store.clearCount, 0)

        // 2. Permanent 401 refresh grant rejection clears stale session and performs fresh /signup
        AuthStubURLProtocol.handler = { req in
            if req.url?.path == "/auth/v1/token" {
                let res = HTTPURLResponse(url: req.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
                return (res, Data("{\"error\":\"invalid_grant\"}".utf8))
            }
            XCTAssertEqual(req.url?.path, "/auth/v1/signup")
            let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, self.sessionJSON(
                accessToken: "hdr.newanon.sig3",
                refreshToken: "new-refresh-3",
                userID: "new-anon-user",
                expiresAt: now.timeIntervalSince1970 + 3600
            ))
        }

        let newToken = try await service.validAccessToken()
        XCTAssertEqual(newToken, "hdr.newanon.sig3")
        XCTAssertEqual(store.clearCount, 1)
        XCTAssertEqual(try store.loadSession()?.user.id, "new-anon-user")
    }

    func testProxyClientRefreshesJWTAndRetriesOnceOn401() async throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let store = ThreadSafeSessionStore(
            initial: SupabaseSession(
                accessToken: "hdr.initial.sig1",
                refreshToken: "ref-1",
                expiresIn: 3600,
                expiresAt: now.addingTimeInterval(1800),
                user: SupabaseUser(id: "anon-user-1", isAnonymous: true)
            )
        )
        let http = makeStubbedHTTPClient()
        let auth = SupabaseAnonymousAuthService(
            config: sampleConfig,
            httpClient: http,
            sessionStore: store,
            now: { now }
        )
        let client = SupabasePlacesProxyClient(
            config: sampleConfig,
            httpClient: http,
            authProvider: auth
        )

        var seenProxyAuthHeaders: [String] = []
        AuthStubURLProtocol.handler = { req in
            if req.url?.path == "/auth/v1/token" {
                let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (res, self.sessionJSON(
                    accessToken: "hdr.refreshed.sig2",
                    refreshToken: "ref-2",
                    userID: "anon-user-1",
                    expiresAt: now.timeIntervalSince1970 + 3600
                ))
            }
            XCTAssertEqual(req.url?.path, "/functions/v1/places-proxy")
            let authHeader = req.value(forHTTPHeaderField: "Authorization") ?? ""
            seenProxyAuthHeaders.append(authHeader)
            if seenProxyAuthHeaders.count == 1 {
                let res = HTTPURLResponse(url: req.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
                return (res, Data(#"{"error":{"code":"unauthorized","message":"JWT expired"}}"#.utf8))
            }
            let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, Data(#"{"places":[],"nextPageToken":null}"#.utf8))
        }

        let response = try await client.fetchNearby(
            center: ChennaiServiceArea.shared.defaultCenter,
            radiusMeters: 2000,
            filter: .all
        )
        XCTAssertTrue(response.places.isEmpty)
        XCTAssertEqual(seenProxyAuthHeaders, [
            "Bearer hdr.initial.sig1",
            "Bearer hdr.refreshed.sig2",
        ])
    }

    func testHTTP403DoesNotTriggerSessionRefreshOrRetryWhilePreservingStatusMapping() async throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let store = ThreadSafeSessionStore(
            initial: SupabaseSession(
                accessToken: "hdr.initial.sig1",
                refreshToken: "ref-1",
                expiresIn: 3600,
                expiresAt: now.addingTimeInterval(1800),
                user: SupabaseUser(id: "anon-user-1", isAnonymous: true)
            )
        )
        let http = makeStubbedHTTPClient()
        let auth = SupabaseAnonymousAuthService(
            config: sampleConfig,
            httpClient: http,
            sessionStore: store,
            now: { now }
        )
        let client = SupabasePlacesProxyClient(
            config: sampleConfig,
            httpClient: http,
            authProvider: auth
        )

        var proxyCalls = 0
        var tokenRefreshCalls = 0
        AuthStubURLProtocol.handler = { req in
            if req.url?.path == "/auth/v1/token" {
                tokenRefreshCalls += 1
                XCTFail("HTTP 403 must not trigger a session token refresh")
            }
            XCTAssertEqual(req.url?.path, "/functions/v1/places-proxy")
            proxyCalls += 1
            let res = HTTPURLResponse(url: req.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!
            return (res, Data(#"{"error":{"code":"unauthorized_place_id","message":"Capability token rejected"}}"#.utf8))
        }

        do {
            _ = try await client.fetchDetails(placeId: "ChIJ1234567890", detailsToken: "1800000000.bad")
            XCTFail("Expected unauthorized error on 403 capability refusal")
        } catch let error as AppError {
            XCTAssertEqual(error, .unauthorized)
        }

        XCTAssertEqual(tokenRefreshCalls, 0, "HTTP 403 must never trigger session refresh")
        XCTAssertEqual(proxyCalls, 1, "HTTP 403 must never retry the request")

        // Also verify HTTPClient status mapping directly: 401 -> .unauthorized, 403 -> .httpStatus(403, _), 429 -> .rateLimited
        AuthStubURLProtocol.handler = { req in
            let res = HTTPURLResponse(url: req.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!
            return (res, Data(#"{"error":{"code":"forbidden","message":"Blocked"}}"#.utf8))
        }
        do {
            _ = try await http.data(for: URLRequest(url: URL(string: "https://example.com")!))
            XCTFail("Expected httpStatus(403, ...)")
        } catch let error as AppError {
            guard case let .httpStatus(status, snippet) = error else {
                return XCTFail("Expected httpStatus(403, ...), got \(error)")
            }
            XCTAssertEqual(status, 403)
            XCTAssertTrue(snippet?.contains("forbidden") ?? false)
        }

        AuthStubURLProtocol.handler = { req in
            let res = HTTPURLResponse(url: req.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (res, Data())
        }
        do {
            _ = try await http.data(for: URLRequest(url: URL(string: "https://example.com")!))
            XCTFail("Expected .unauthorized on 401")
        } catch let error as AppError {
            XCTAssertEqual(error, .unauthorized)
        }
    }
}
