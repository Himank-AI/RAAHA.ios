import Foundation

struct SupabaseUser: Codable, Equatable, Sendable {
    let id: String
    let isAnonymous: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case isAnonymous = "is_anonymous"
    }
}

struct SupabaseSession: Codable, Equatable, Sendable {
    let accessToken: String
    let refreshToken: String
    let tokenType: String
    let expiresIn: TimeInterval
    let expiresAt: Date
    let user: SupabaseUser

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case expiresAt = "expires_at"
        case user
    }

    init(
        accessToken: String,
        refreshToken: String,
        tokenType: String = "bearer",
        expiresIn: TimeInterval = 3600,
        expiresAt: Date,
        user: SupabaseUser
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.tokenType = tokenType
        self.expiresIn = expiresIn
        self.expiresAt = expiresAt
        self.user = user
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.accessToken = try container.decode(String.self, forKey: .accessToken)
        self.refreshToken = try container.decode(String.self, forKey: .refreshToken)
        self.tokenType = try container.decodeIfPresent(String.self, forKey: .tokenType) ?? "bearer"
        let decodedExpiresIn = try container.decodeIfPresent(TimeInterval.self, forKey: .expiresIn) ?? 3600
        self.expiresIn = decodedExpiresIn
        if let epochSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .expiresAt) {
            self.expiresAt = Date(timeIntervalSince1970: epochSeconds)
        } else {
            self.expiresAt = Date().addingTimeInterval(decodedExpiresIn)
        }
        self.user = try container.decode(SupabaseUser.self, forKey: .user)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(accessToken, forKey: .accessToken)
        try container.encode(refreshToken, forKey: .refreshToken)
        try container.encode(tokenType, forKey: .tokenType)
        try container.encode(expiresIn, forKey: .expiresIn)
        try container.encode(expiresAt.timeIntervalSince1970, forKey: .expiresAt)
        try container.encode(user, forKey: .user)
    }

    func isExpiringSoon(now: Date = Date(), leeway: TimeInterval = 60) -> Bool {
        now.addingTimeInterval(leeway) >= expiresAt
    }
}

protocol SupabaseSessionStoring: Sendable {
    func loadSession() throws -> SupabaseSession?
    func saveSession(_ session: SupabaseSession) throws
    func clearSession() throws
}

protocol SupabaseSessionProviding: Sendable {
    func validAccessToken(forceRefresh: Bool) async throws -> String
    func currentUserID() async -> String?
    func invalidateSession() async
}

extension SupabaseSessionProviding {
    func validAccessToken() async throws -> String {
        try await validAccessToken(forceRefresh: false)
    }
}
