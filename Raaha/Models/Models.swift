import SwiftUI

// MARK: - Transport

enum TransportMode: Hashable {
    case walk, metro, bus, auto, bike, train, cab, car

    var title: String {
        switch self {
        case .walk: return "Walk"
        case .metro: return "Metro"
        case .bus: return "Bus"
        case .auto: return "Auto Rickshaw"
        case .bike: return "Bike"
        case .train: return "Local Train"
        case .cab: return "Cab"
        case .car: return "Car"
        }
    }

    /// Dedicated Transport Mode Colour mapped to centralized Theme tokens
    var color: Color {
        Theme.mode(self)
    }

    /// Soft, light-tinted circular background derived from respective colour
    var tintedBackground: Color {
        color.opacity(0.14)
    }

    /// Subtle rim stroke derived from respective colour
    var strokeColor: Color {
        switch self {
        case .bus: return color.opacity(0.35)
        default:   return color.opacity(0.28)
        }
    }

    /// SF Symbol used for the mode. Modes with a `customAssetName` must render that asset instead (see `ModeGlyph`).
    var symbolName: String {
        switch self {
        case .walk: return "figure.walk"
        case .metro: return "train.side.front.car"
        case .bus: return "bus.fill"
        case .auto: return "car.fill"
        case .bike: return "bicycle"
        case .train: return "train.side.front.car"
        case .cab, .car: return "car.fill"
        }
    }

    /// Bundled asset name for modes that use custom glyphs.
    var customAssetName: String? {
        switch self {
        case .auto:  return "icon_auto"
        case .bike:  return "icon_bike"
        case .train: return "icon_train"
        case .metro: return "icon_metro"
        default:     return nil
        }
    }

    /// Match mode from string identifier
    static func mode(for name: String) -> TransportMode? {
        let lower = name.lowercased()
        if lower.contains("walk") { return .walk }
        if lower.contains("bike") || lower.contains("bicycle") { return .bike }
        if lower.contains("auto") { return .auto }
        if lower.contains("bus") { return .bus }
        if lower.contains("cab") || lower.contains("taxi") || lower.contains("car") { return .cab }
        if lower.contains("train") { return .train }
        if lower.contains("metro") { return .metro }
        return nil
    }
}

// MARK: - Routes

enum RouteKind: String, CaseIterable, Hashable, Identifiable {
    case fastest, cheapest, comfortable

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fastest: return "Fastest"
        case .cheapest: return "Cheapest"
        case .comfortable: return "Most Comfortable"
        }
    }

    var badgeFill: Color {
        switch self {
        case .fastest:     return Theme.accentSoft
        case .cheapest:    return Theme.success.opacity(0.14)
        case .comfortable: return Theme.surfaceElevated
        }
    }

    var badgeText: Color {
        switch self {
        case .fastest:     return Theme.accent
        case .cheapest:    return Theme.success
        case .comfortable: return Theme.textPrimary
        }
    }
}

enum Lighting {
    case wellLit, notWellLit
}

struct RouteLeg: Identifiable, Hashable {
    let id: String
    let mode: TransportMode
    let title: String
    let detail: String
    let description: String
    var fare: String? = nil
    var lighting: Lighting? = nil
}

struct RouteOption: Identifiable {
    let kind: RouteKind
    let minutes: Int
    let fare: Int
    let chain: [TransportMode]
    let legs: [RouteLeg]
    let liveScreens: [LiveScreen]
    var modeCountOverride: Int? = nil

    var id: RouteKind { kind }
    var modeCount: Int { modeCountOverride ?? Set(chain).count }
    var fareText: String { "₹ \(fare)" }
    var modesText: String { "\(modeCount) modes" }
}

// MARK: - Live journey

enum LiveScreen: Hashable {
    case walk, walkEnd, metro, auto, autoToMetro, autoEnd, bus, train, cab
}

enum StopState {
    case boarded, next, upcoming, arriving
}

struct StopItem: Identifiable {
    let id = UUID()
    let name: String
    let caption: String
    let state: StopState
}

struct WalkTimeline {
    let startTitle: String
    let startCaption: String
    let walkTitle: String
    let walkCaption: String
    let walkChip: String
    let endTitle: String
    let endCaption: String
}

struct PickupDrop {
    let pickup: String
    let drop: String
}

/// Previous / current / next stop around the rider on a ride leg.
struct RideStopsTimeline {
    struct Stop {
        let name: String
        let caption: String
    }

    let previous: Stop
    let current: Stop
    let next: Stop
}

enum LiveTimeline {
    case walk(WalkTimeline)
    case stops([StopItem])
    case pickupDrop(PickupDrop)
    case rideStops(RideStopsTimeline)
}

/// Detail lines and stop progress for an illustrated ride card (e.g. Train).
struct RideProgress {
    let lines: [String]
    let totalStops: Int
    /// Zero-based index of the stop the vehicle is currently at.
    let currentStopIndex: Int
    /// Distance still ahead, shown on the road progress. Defaults to a short walk remainder.
    var remaining: String? = nil

    var stopsRemaining: Int { max(totalStops - currentStopIndex - 1, 0) }
}

struct NextLine: Identifiable {
    let id = UUID()
    let text: String
    var trailing: String? = nil
}

struct NextTransfer {
    let icon: TransportMode
    let chip: String
    let headline: String
    let lines: [NextLine]
}

struct WalkDirection {
    enum Turn {
        case straight, left, right, slightLeft, slightRight

        var phrase: String {
            switch self {
            case .straight: return "Straight for"
            case .left: return "Turn left in"
            case .right: return "Turn right in"
            case .slightLeft: return "Bear left in"
            case .slightRight: return "Bear right in"
            }
        }

        var symbolName: String {
            switch self {
            case .straight: return "arrow.up"
            case .left: return "arrow.turn.up.left"
            case .right: return "arrow.turn.up.right"
            case .slightLeft: return "arrow.up.left"
            case .slightRight: return "arrow.up.right"
            }
        }
    }

    let turn: Turn
    let distance: String
}

struct LiveContent {
    let mode: TransportMode
    let title: String
    let subtitle: String
    let chips: [String]
    let timeline: LiveTimeline
    let showsMissedAlert: Bool
    let next: NextTransfer
    let tips: [String]
    var direction: WalkDirection? = nil
    var ride: RideProgress? = nil
    /// Estimated arrival shown in place of the next transfer when this is the journey's final leg.
    var arrival: String? = nil
}

// MARK: - Trips, places, plan

struct Place: Identifiable {
    let id = UUID()
    let name: String
    let subtitle: String
    let imageName: String
}

struct SavedJourney: Identifiable {
    let id: UUID
    let name: String
    let route: String
    let imageName: String
    let isBookmarked: Bool

    init(id: UUID = UUID(), name: String, route: String, imageName: String, isBookmarked: Bool) {
        self.id = id
        self.name = name
        self.route = route
        self.imageName = imageName
        self.isBookmarked = isBookmarked
    }
}

struct RecentTrip: Identifiable {
    let id = UUID()
    let route: String
    let mode: String
    let symbol: String
    var customAsset: String? = nil
    let day: String
    let time: String
}

struct MissedOption: Identifiable {
    let id = UUID()
    let name: String
    let destination: String
    let minutesAway: Int
    let platform: Int
}

struct PlannedTrip: Identifiable {
    let id = UUID()
    let title: String
    let origin: String
    let destination: String
    let scheduledDate: String
    let countdownText: String
    let primaryMode: TransportMode
    let estimatedDuration: String
    let estimatedFare: String
}

/// The regular commute shown above the Trips filters.
struct FrequentJourney: Identifiable {
    let id: String
    let homeName: String
    let workName: String
    let origin: String
    let destination: String
    let modes: [TransportMode]
    let minutes: Int
    let badge: String

    var durationText: String { "\(minutes) min" }

    var modeSummary: String {
        modes.map { mode in
            mode == .walk ? "Walking" : mode.title
        }.joined(separator: " + ")
    }
}

struct TripPlan {
    var source: String = "Current Location"
    var destination: String = "Chennai Beach"
    var date: Date = TripPlan.nextSaturdayAtTen()

    static let sources = [
        "Current Location",
        "Chennai Central",
        "Egmore Railway Station",
        "Chennai Airport",
        "T. Nagar",
        "Alandur Metro Station",
        "Adyar",
        "Guindy",
        "Anna Nagar",
        "Tambaram",
        "Koyambedu CMBT",
        "Velachery"
    ]

    static let destinations = [
        "Chennai Beach",
        "Marina Beach",
        "Kapaleeshwarar Temple",
        "Besant Nagar Beach",
        "Phoenix Mall, Velachery",
        "T. Nagar",
        "Chennai Airport",
        "Anna Nagar"
    ]

    var dateText: String { Self.format(date, "EEE, d MMM yyyy") }
    var timeText: String { Self.format(date, "h:mm a") }
    var combinedText: String { "\(dateText) · \(timeText)" }
    var routeText: String { "\(source) → \(destination)" }

    /// Inclusive travel window: start of today through start of today + 7 days.
    static var selectableDateRange: ClosedRange<Date> {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let end = cal.date(byAdding: .day, value: 7, to: start) ?? start
        return start...end
    }

    /// Keeps the selected date/time inside the 7-day travel window while preserving time-of-day when possible.
    static func clampedToSelectableRange(_ date: Date, calendar: Calendar = .current) -> Date {
        let range = selectableDateRange
        let day = calendar.startOfDay(for: date)
        let clampedDay: Date
        if day < range.lowerBound {
            clampedDay = range.lowerBound
        } else if day > range.upperBound {
            clampedDay = range.upperBound
        } else {
            return date
        }
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: clampedDay) ?? clampedDay
    }

    private static func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = pattern
        return f.string(from: date)
    }

    private static func nextSaturdayAtTen() -> Date {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: start) // 1 = Sunday … 7 = Saturday
        let delta = (7 - weekday + 7) % 7
        let add = delta == 0 ? 7 : delta
        let saturday = cal.date(byAdding: .day, value: add, to: start) ?? start
        let atTen = cal.date(bySettingHour: 10, minute: 0, second: 0, of: saturday) ?? saturday
        return clampedToSelectableRange(atTen, calendar: cal)
    }
}
