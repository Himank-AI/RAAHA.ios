import SwiftUI

/// Progress visualization treatment for each leg type.
enum NavigationProgressStyle: Hashable, Sendable {
    case path
    case road
    case stops
}

extension TransportMode {

    /// Single source of truth for bundled vehicle artwork.
    /// Returns `nil` for walking legs (which are always represented by `figure.walk`).
    var vehicleImage: Image? {
        switch self {
        case .walk:
            return nil
        case .auto:
            return Image("vehicle_auto")
        case .bike:
            return Image("vehicle_bike")
        case .bus:
            return Image("vehicle_bus")
        case .cab, .car:
            return Image("vehicle_cab")
        case .metro:
            return Image("vehicle_metro")
        case .train:
            return Image("vehicle_train")
        }
    }

    /// Canonical display name used across the navigation bottom sheet.
    var displayName: String {
        switch self {
        case .walk: return String(localized: "Walk")
        case .auto: return String(localized: "Auto")
        case .bike: return String(localized: "Bike")
        case .cab, .car: return String(localized: "Cab")
        case .bus: return String(localized: "Bus")
        case .metro: return String(localized: "Metro")
        case .train: return String(localized: "Train")
        }
    }

    /// SF Symbol fallback / inline icon for chips and overview connectors.
    var navSymbolName: String {
        switch self {
        case .walk: return "figure.walk"
        case .auto: return "car.side.fill"
        case .bike: return "bicycle"
        case .cab, .car: return "car.fill"
        case .bus: return "bus.fill"
        case .metro: return "tram.fill"
        case .train: return "train.side.front.car"
        }
    }

    /// Walking legs are connectors, never vehicle transfers.
    var isTransfer: Bool {
        self != .walk
    }

    /// Progress style tailored to how the rider moves during this leg.
    var progressStyle: NavigationProgressStyle {
        switch self {
        case .walk:
            return .path
        case .auto, .bike, .cab, .car:
            return .road
        case .bus, .metro, .train:
            return .stops
        }
    }

    /// Only scheduled transit legs support missed-vehicle recovery actions.
    var supportsMissedVehicleAction: Bool {
        switch self {
        case .bus, .metro, .train: return true
        case .walk, .auto, .bike, .cab, .car: return false
        }
    }

    /// Only scheduled stop-based legs render the stops timeline card.
    var supportsStopsTimeline: Bool {
        progressStyle == .stops
    }

    /// Road legs display pickup & drop endpoints; walk displays current location -> destination.
    var supportsRouteEndpoints: Bool {
        progressStyle == .road || self == .walk
    }

    /// Walk legs always show the top map turn banner; road modes may show it optionally.
    var supportsTurnBanner: Bool {
        self == .walk || progressStyle == .road
    }

    /// Train asset is 3:2 landscape while all other vehicles are 1:1 square.
    var isLandscapeArtwork: Bool {
        self == .train
    }
}
