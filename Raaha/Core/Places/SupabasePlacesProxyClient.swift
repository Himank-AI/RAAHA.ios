import CoreLocation
import Foundation

protocol PlacesProxyClientProtocol: Sendable {
    func fetchNearby(
        center: CLLocationCoordinate2D,
        radiusMeters: Double,
        filter: ExploreFilter
    ) async throws -> PlacesNearbyResponseDTO

    func fetchDetails(placeId: String, detailsToken: String?) async throws -> PlaceDetailsResponseDTO
    func fetchPhotoData(photoName: String, maxWidthPx: Int, photoToken: String?) async throws -> Data
}

extension PlacesProxyClientProtocol {
    func fetchDetails(placeId: String) async throws -> PlaceDetailsResponseDTO {
        try await fetchDetails(placeId: placeId, detailsToken: nil)
    }

    func fetchPhotoData(photoName: String, maxWidthPx: Int) async throws -> Data {
        try await fetchPhotoData(photoName: photoName, maxWidthPx: maxWidthPx, photoToken: nil)
    }
}

/// Authenticated client for the Supabase `places-proxy` Edge Function.
/// Sends both the public project `apikey` and a real authenticated Supabase session JWT
/// in `Authorization: Bearer`, with single-flight automatic refresh on expiry or 401.
/// All requests disable local URL caching per Google Places policy.
struct SupabasePlacesProxyClient: PlacesProxyClientProtocol {
    private let config: AppConfig
    private let httpClient: HTTPClientProtocol
    private let authProvider: SupabaseSessionProviding
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    private static let allowedImageMIMEs: Set<String> = [
        "image/jpeg",
        "image/png",
        "image/webp",
    ]
    private static let maxPhotoBytes = 5 * 1024 * 1024

    init(
        config: AppConfig,
        httpClient: HTTPClientProtocol,
        authProvider: SupabaseSessionProviding,
        decoder: JSONDecoder = JSONDecoder(),
        encoder: JSONEncoder = JSONEncoder()
    ) {
        self.config = config
        self.httpClient = httpClient
        self.authProvider = authProvider
        self.decoder = decoder
        self.encoder = encoder
    }

    func fetchNearby(
        center: CLLocationCoordinate2D,
        radiusMeters: Double,
        filter: ExploreFilter
    ) async throws -> PlacesNearbyResponseDTO {
        let payload = PlacesProxyRequestDTO.nearby(
            center: center,
            radiusMeters: radiusMeters,
            filter: filter
        )
        return try await performJSONRequest(PlacesNearbyResponseDTO.self, body: payload, accept: "application/json")
    }

    func fetchDetails(placeId: String, detailsToken: String? = nil) async throws -> PlaceDetailsResponseDTO {
        let trimmedID = placeId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard GooglePlacesMapper.isValidPlaceID(trimmedID) else {
            throw AppError.unavailable("Invalid place identifier.")
        }
        let payload = PlacesProxyRequestDTO.details(placeId: trimmedID, detailsToken: detailsToken)
        return try await performJSONRequest(PlaceDetailsResponseDTO.self, body: payload, accept: "application/json")
    }

    func fetchPhotoData(photoName: String, maxWidthPx: Int, photoToken: String? = nil) async throws -> Data {
        let trimmed = photoName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard GooglePlacesMapper.isValidPhotoResourceName(trimmed) else {
            throw AppError.unavailable("Invalid photo reference.")
        }

        let clampedWidth = min(1000, max(100, maxWidthPx))
        let payload = PlacesProxyRequestDTO.photo(photoName: trimmed, maxWidthPx: clampedWidth, photoToken: photoToken)
        let (data, response) = try await performAuthenticatedRawRequest(
            body: payload,
            accept: "image/jpeg, image/png, image/webp"
        )

        let mime = (response.value(forHTTPHeaderField: "Content-Type") ?? "")
            .split(separator: ";")
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""

        guard Self.allowedImageMIMEs.contains(mime) else {
            throw AppError.invalidResponse
        }
        guard !data.isEmpty, data.count <= Self.maxPhotoBytes else {
            throw AppError.invalidResponse
        }
        return data
    }

    // MARK: - Private Helpers

    private func endpointURL() throws -> URL {
        guard config.isSupabaseConfigured, let base = config.supabaseURL else {
            throw AppError.unavailable("Live places service is not configured yet.")
        }
        let fnName = config.placesProxyFunctionName
            .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard !fnName.isEmpty else {
            throw AppError.invalidURL
        }
        return base
            .appendingPathComponent("functions")
            .appendingPathComponent("v1")
            .appendingPathComponent(fnName)
    }

    private func buildRequest(body: PlacesProxyRequestDTO, accept: String, accessToken: String) throws -> URLRequest {
        let url = try endpointURL()
        guard let anonKey = config.supabaseAnonKey else {
            throw AppError.unavailable("Live places service is not configured yet.")
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try encoder.encode(body)
        return request
    }

    private func performJSONRequest<T: Decodable>(
        _ type: T.Type,
        body: PlacesProxyRequestDTO,
        accept: String
    ) async throws -> T {
        let (data, _) = try await performAuthenticatedRawRequest(body: body, accept: accept)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw AppError.decodingFailed(error.localizedDescription)
        }
    }

    private func performAuthenticatedRawRequest(
        body: PlacesProxyRequestDTO,
        accept: String
    ) async throws -> (Data, HTTPURLResponse) {
        let initialToken = try await authProvider.validAccessToken(forceRefresh: false)
        let firstRequest = try buildRequest(body: body, accept: accept, accessToken: initialToken)

        do {
            return try await httpClient.data(for: firstRequest)
        } catch let appError as AppError {
            // Only HTTP 401 (`AppError.unauthorized`) indicates an expired/invalid session JWT
            // that should trigger a single forced refresh + retry; HTTP 403 capability/auth
            // refusals arrive as `.httpStatus(403, _)` and must never refresh the session.
            if case .unauthorized = appError {
                let refreshedToken = try await authProvider.validAccessToken(forceRefresh: true)
                if refreshedToken != initialToken {
                    let retryRequest = try buildRequest(body: body, accept: accept, accessToken: refreshedToken)
                    do {
                        return try await httpClient.data(for: retryRequest)
                    } catch let retryError as AppError {
                        throw mapServerError(retryError)
                    }
                }
            }
            throw mapServerError(appError)
        }
    }

    private func mapServerError(_ error: AppError) -> AppError {
        guard case let .httpStatus(status, snippet) = error,
              let snippet,
              let data = snippet.data(using: .utf8),
              let envelope = try? decoder.decode(PlacesProxyErrorEnvelopeDTO.self, from: data) else {
            return error
        }

        switch envelope.error.code {
        case "outside_service_area":
            return .outsideServiceArea
        case "rate_limited":
            return .rateLimited
        case "unauthorized", "unauthorized_place_id", "unauthorized_photo_token":
            return .unauthorized
        case "deferred_policy_clearance", "rate_limiter_unavailable", "proxy_unconfigured":
            return .unavailable(envelope.error.message)
        default:
            return .httpStatus(status, envelope.error.message)
        }
    }
}
