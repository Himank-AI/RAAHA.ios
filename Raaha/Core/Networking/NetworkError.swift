import Foundation

/// Typed application and networking errors mapped to user-safe messages.
enum AppError: LocalizedError, Equatable, Sendable {
    case invalidURL
    case invalidResponse
    case httpStatus(Int, String?)
    case decodingFailed(String)
    case transport(String)
    case unauthorized
    case rateLimited
    case outsideServiceArea
    case locationDenied
    case locationUnavailable
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid service URL configuration."
        case .invalidResponse:
            return "Received an unexpected response from the server."
        case .httpStatus(let code, let message):
            if let message, !message.isEmpty {
                return message
            }
            return "Request failed with status code \(code)."
        case .decodingFailed(let detail):
            return "Unable to read server data (\(detail))."
        case .transport(let detail):
            return "Network error: \(detail)"
        case .unauthorized:
            return "Service authorization failed."
        case .rateLimited:
            return "Too many requests. Please try again in a moment."
        case .outsideServiceArea:
            return "This location is outside the Chennai service area."
        case .locationDenied:
            return "Location access is turned off. Enable it in Settings for live distances."
        case .locationUnavailable:
            return "Unable to determine your current location right now."
        case .unavailable(let message):
            return message
        }
    }
}
