import Foundation
import UIKit

protocol PlacesPhotoLoading: Sendable {
    func loadPhotoData(photoReference: String, maxWidthPx: Int, photoToken: String?) async throws -> Data
    func loadImage(photoReference: String, maxWidthPx: Int, photoToken: String?) async -> UIImage?
}

extension PlacesPhotoLoading {
    func loadPhotoData(photoReference: String, maxWidthPx: Int) async throws -> Data {
        try await loadPhotoData(photoReference: photoReference, maxWidthPx: maxWidthPx, photoToken: nil)
    }

    func loadImage(photoReference: String, maxWidthPx: Int) async -> UIImage? {
        await loadImage(photoReference: photoReference, maxWidthPx: maxWidthPx, photoToken: nil)
    }
}

/// Uncached ephemeral photo loader for `PlaceDetailView` under Strategy P2.
/// Performs in-flight `Task` deduplication only; never stores photo bytes or resource names
/// in `NSCache`, `URLCache`, UserDefaults, or disk.
actor PlacesPhotoLoader: PlacesPhotoLoading {
    private let proxyClient: PlacesProxyClientProtocol
    private var inFlightTasks: [String: Task<Data, Error>] = [:]

    init(proxyClient: PlacesProxyClientProtocol) {
        self.proxyClient = proxyClient
    }

    static func makeEphemeralHTTPClient() -> HTTPClientProtocol {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSessionHTTPClient(session: URLSession(configuration: config))
    }

    func loadPhotoData(photoReference: String, maxWidthPx: Int = 900, photoToken: String? = nil) async throws -> Data {
        let trimmed = photoReference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard GooglePlacesMapper.isValidPhotoResourceName(trimmed) else {
            throw AppError.unavailable("Invalid photo reference.")
        }

        let clampedWidth = min(1000, max(100, maxWidthPx))
        let dedupKey = "\(trimmed)#\(clampedWidth)#\(photoToken ?? "")"

        if let existingTask = inFlightTasks[dedupKey] {
            return try await existingTask.value
        }

        let client = proxyClient
        let task = Task<Data, Error> {
            try await client.fetchPhotoData(photoName: trimmed, maxWidthPx: clampedWidth, photoToken: photoToken)
        }
        inFlightTasks[dedupKey] = task

        defer {
            inFlightTasks[dedupKey] = nil
        }

        return try await task.value
    }

    func loadImage(photoReference: String, maxWidthPx: Int = 900, photoToken: String? = nil) async -> UIImage? {
        guard let data = try? await loadPhotoData(
            photoReference: photoReference,
            maxWidthPx: maxWidthPx,
            photoToken: photoToken
        ) else {
            return nil
        }
        return UIImage(data: data)
    }
}

/// Offline no-op photo loader used by `AppDependencies.preview(...)`.
struct NoOpPlacesPhotoLoader: PlacesPhotoLoading {
    func loadPhotoData(photoReference: String, maxWidthPx: Int, photoToken: String? = nil) async throws -> Data {
        throw AppError.unavailable("Photos are unavailable in preview mode.")
    }

    func loadImage(photoReference: String, maxWidthPx: Int, photoToken: String? = nil) async -> UIImage? {
        nil
    }
}
