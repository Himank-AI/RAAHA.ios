import Foundation

/// Manages Supabase Anonymous Sign-Ins (`POST /auth/v1/signup`), Keychain persistence,
/// single-flight coalesced automatic refresh (`POST /auth/v1/token?grant_type=refresh_token`),
/// and safe recovery when a refresh grant is rejected.
actor SupabaseAnonymousAuthService: SupabaseSessionProviding {
    private let config: AppConfig
    private let httpClient: HTTPClientProtocol
    private let sessionStore: SupabaseSessionStoring
    private let now: @Sendable () -> Date
    private let expiryLeewaySeconds: TimeInterval
    private let decoder = JSONDecoder()

    private var cachedSession: SupabaseSession?
    private var hasLoadedFromStore = false
    private var refreshTask: Task<SupabaseSession, Error>?

    init(
        config: AppConfig,
        httpClient: HTTPClientProtocol,
        sessionStore: SupabaseSessionStoring,
        now: @Sendable @escaping () -> Date = Date.init,
        expiryLeewaySeconds: TimeInterval = 60
    ) {
        self.config = config
        self.httpClient = httpClient
        self.sessionStore = sessionStore
        self.now = now
        self.expiryLeewaySeconds = expiryLeewaySeconds
    }

    func currentUserID() async -> String? {
        loadStoredSessionIfNeeded()
        return cachedSession?.user.id
    }

    func invalidateSession() async {
        refreshTask?.cancel()
        refreshTask = nil
        cachedSession = nil
        hasLoadedFromStore = true
        try? sessionStore.clearSession()
    }

    func validAccessToken(forceRefresh: Bool = false) async throws -> String {
        guard config.isSupabaseConfigured,
              let baseURL = config.supabaseURL,
              let anonKey = config.supabaseAnonKey else {
            throw AppError.unavailable("Live places service is not configured yet.")
        }

        loadStoredSessionIfNeeded()

        if !forceRefresh,
           let session = cachedSession,
           !session.isExpiringSoon(now: now(), leeway: expiryLeewaySeconds),
           Self.isUsableUserJWT(session.accessToken, anonKey: anonKey) {
            return session.accessToken
        }

        // Single-flight coalescing prevents concurrent requests from racing single-use refresh tokens.
        if let activeTask = refreshTask {
            let session = try await activeTask.value
            return session.accessToken
        }

        let existingSession = cachedSession
        let task = Task<SupabaseSession, Error> {
            try await obtainFreshSession(
                existing: existingSession,
                baseURL: baseURL,
                anonKey: anonKey
            )
        }
        refreshTask = task

        defer {
            refreshTask = nil
        }

        let freshSession = try await task.value
        cachedSession = freshSession
        hasLoadedFromStore = true
        try? sessionStore.saveSession(freshSession)
        return freshSession.accessToken
    }

    // MARK: - Private Helpers

    private func loadStoredSessionIfNeeded() {
        guard !hasLoadedFromStore else { return }
        hasLoadedFromStore = true
        cachedSession = try? sessionStore.loadSession()
    }

    private func obtainFreshSession(
        existing: SupabaseSession?,
        baseURL: URL,
        anonKey: String
    ) async throws -> SupabaseSession {
        if let existing, !existing.refreshToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            do {
                return try await refreshSession(
                    refreshToken: existing.refreshToken,
                    baseURL: baseURL,
                    anonKey: anonKey
                )
            } catch let error as AppError where Self.isPermanentAuthRejection(error) {
                cachedSession = nil
                try? sessionStore.clearSession()
            }
        }

        return try await signInAnonymously(baseURL: baseURL, anonKey: anonKey)
    }

    private func signInAnonymously(baseURL: URL, anonKey: String) async throws -> SupabaseSession {
        let url = baseURL
            .appendingPathComponent("auth")
            .appendingPathComponent("v1")
            .appendingPathComponent("signup")

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.httpBody = Data("{}".utf8)

        let data: Data
        do {
            (data, _) = try await httpClient.data(for: request)
        } catch let appError as AppError {
            throw Self.mapAuthError(appError)
        }

        return try decodeAndValidateSession(from: data, anonKey: anonKey)
    }

    private func refreshSession(
        refreshToken: String,
        baseURL: URL,
        anonKey: String
    ) async throws -> SupabaseSession {
        var components = URLComponents(
            url: baseURL
                .appendingPathComponent("auth")
                .appendingPathComponent("v1")
                .appendingPathComponent("token"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")]
        guard let url = components?.url else {
            throw AppError.invalidURL
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.httpBody = try JSONEncoder().encode(["refresh_token": refreshToken])

        let (data, _) = try await httpClient.data(for: request)
        return try decodeAndValidateSession(from: data, anonKey: anonKey)
    }

    private func decodeAndValidateSession(from data: Data, anonKey: String) throws -> SupabaseSession {
        let session: SupabaseSession
        do {
            session = try decoder.decode(SupabaseSession.self, from: data)
        } catch {
            throw AppError.decodingFailed(error.localizedDescription)
        }

        guard Self.isUsableUserJWT(session.accessToken, anonKey: anonKey),
              !session.user.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AppError.unauthorized
        }
        return session
    }

    private static func isUsableUserJWT(_ token: String, anonKey: String) -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed != anonKey,
              !trimmed.hasPrefix("sb_publishable_"),
              !trimmed.hasPrefix("sb_secret_") else {
            return false
        }
        let parts = trimmed.split(separator: ".")
        return parts.count == 3 && parts.allSatisfy { !$0.isEmpty }
    }

    private static func isPermanentAuthRejection(_ error: AppError) -> Bool {
        switch error {
        case .unauthorized:
            return true
        case .httpStatus(let code, _):
            return code == 400 || code == 401 || code == 403 || code == 422
        default:
            return false
        }
    }

    private static func mapAuthError(_ error: AppError) -> AppError {
        if case let .httpStatus(code, snippet) = error,
           (code == 400 || code == 422),
           let snippet,
           snippet.lowercased().contains("anonymous") {
            return .unavailable("Anonymous sign-in is disabled on Supabase Auth.")
        }
        return error
    }
}
