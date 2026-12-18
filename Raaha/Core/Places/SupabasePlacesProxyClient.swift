import CoreLocation
import Foundation

protocol PlacesProxyClientProtocol: Sendable {
    func fetchNearby(
        center: CLLocationCoordinate2D,
        radiusMeters: Double,
        filter: ExploreFilter
    ) async throws -> PlacesNearbyResponseDTO

    func fetchDetails(placeId: String) async throws -> PlaceDetailsResponseDTO

    func fetchPhotoData(photoName: String, maxWidthPx: Int) async throws -> Data
}

/// Authenticated client for the Supabase `places-proxy` Edge Function.
/// Treats `AppConfig.supabaseAnonKey` as public client config (non-user auth).
/// All requests disable local URL caching per Google Places policy.
struct SupabasePlacesProxyClient: PlacesProxyClientProtocol {
    private let config: AppConfig
    private let httpClient: HTTPClientProtocol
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
        decoder: JSONDecoder = JSONDecoder(),
        encoder: JSONEncoder = JSONEncoder()
    ) {
        self.config = config
        self.httpClient = httpClient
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
        let request = try buildRequest(body: payload, accept: "application/json")
        return try await performJSONRequest(PlacesNearbyResponseDTO.self, request: request)
    }

    func fetchDetails(placeId: String) async throws -> PlaceDetailsResponseDTO {
        let trimmedID = placeId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard GooglePlacesMapper.isValidPlaceID(trimmedID) else {
            throw AppError.unavailable("Invalid place identifier.")
        }
        let payload = PlacesProxyRequestDTO.details(placeId: trimmedID)
        let request = try buildRequest(body: payload, accept: "application/json")
        return try await performJSONRequest(PlaceDetailsResponseDTO.self, request: request)
    }

    func fetchPhotoData(photoName: String, maxWidthPx: Int) async throws -> Data {
        let trimmed = photoName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard GooglePlacesMapper.isValidPhotoResourceName(trimmed) else {
            throw AppError.unavailable("Invalid photo reference.")
        }

        let clampedWidth = min(1000, max(100, maxWidthPx))
        let payload = PlacesProxyRequestDTO.photo(photoName: trimmed, maxWidthPx: clampedWidth)
        let request = try buildRequest(body: payload, accept: "image/jpeg, image/png, image/webp")

        let (data, response) = try await performRawRequest(request)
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

    private func buildRequest(body: PlacesProxyRequestDTO, accept: String) throws -> URLRequest {
        let url = try endpointURL()
        guard let anonKey = config.supabaseAnonKey else {
            throw AppError.unavailable("Live places service is not configured yet.")
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try encoder.encode(body)
        return request
    }

    private func performJSONRequest<T: Decodable>(_ type: T.Type, request: URLRequest) async throws -> T {
        let (data, _) = try await performRawRequest(request)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw AppError.decodingFailed(error.localizedDescription)
        }
    }

    private func performRawRequest(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            return try await httpClient.data(for: request)
        } catch let appError as AppError {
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
        case "unauthorized":
            return .unauthorized
        case "deferred_policy_clearance", "rate_limiter_unavailable", "proxy_unconfigured":
            return .unavailable(envelope.error.message)
        default:
            return .httpStatus(status, envelope.error.message)
        }
    }
}
