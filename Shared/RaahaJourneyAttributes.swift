import ActivityKit
import AppIntents
import SwiftUI

// Compiled into BOTH the Raaha app and the RaahaLiveActivity widget extension.
// The app fills `ContentState` from the live journey; the extension only draws it.

/// The Live Activity shown in the Dynamic Island and on the Lock Screen during a live journey.
struct RaahaJourneyAttributes: ActivityAttributes {

    /// Everything the island needs, already formatted, so the extension never computes journey logic.
    struct ContentState: Codable, Hashable {
        /// What the island is telling the rider right now. Drives icon, colour and layout.
        var phase: Phase
        /// Mode of the current leg.
        var mode: RaahaLiveMode

        /// Expanded headline, e.g. "Local Train", "Turn left in 80 m", "Get off at next stop".
        var title: String
        /// Line under the headline, e.g. "Towards Guindy", "Toward Potheri".
        var subtitle: String
        var fromName: String
        var toName: String

        /// The single value shown on the right of the compact island ("5 stops", "80 m", "6 min").
        var compactValue: String
        /// Optional SF Symbol drawn before `compactValue` (walking turns).
        var compactSymbol: String?
        /// Big value on the right of the expanded island, and its caption.
        var trailingValue: String
        var trailingCaption: String

        /// Progress through the current leg, 0...1.
        var legProgress: Double
        /// Stops on the current leg (0 when the leg has no stops) and where the vehicle is now.
        var stopCount: Int
        var currentStopIndex: Int

        /// "Next: …" line at the bottom of the expanded island. Nil on the last leg.
        var nextText: String?
        /// Final arrival time for the whole journey.
        var arrivalTime: String

        /// Whole journey, for the Lock Screen bar: one entry per leg.
        var legModes: [RaahaLiveMode]
        var legMinutes: [Int]
        var currentLegIndex: Int
    }

    enum Phase: String, Codable, Hashable {
        /// Normal riding / walking.
        case riding
        /// Current leg is ending; tells the rider where to go for the next one.
        case transfer
        /// One stop before the rider must get off.
        case getOffNext
        /// The scheduled vehicle was missed.
        case missed
        /// Destination reached. Shown for a few seconds, then the activity ends.
        case arrived

        /// Phases that pop the island open with an alert when they begin.
        var isAlert: Bool {
            switch self {
            case .getOffNext, .missed, .arrived, .transfer: return true
            case .riding: return false
            }
        }
    }

    var originName: String
    var destinationName: String
}

/// Transport mode as the extension sees it (the app's `TransportMode` lives only in the app target).
enum RaahaLiveMode: String, Codable, Hashable, CaseIterable {
    case walk, metro, bus, auto, bike, train, cab

    var displayName: String {
        switch self {
        case .walk: return "Walk"
        case .metro: return "Metro"
        case .bus: return "Bus"
        case .auto: return "Auto"
        case .bike: return "Bike"
        case .train: return "Train"
        case .cab: return "Cab"
        }
    }

    /// Same symbols as `TransportMode.navSymbolName` in the app.
    var symbolName: String {
        switch self {
        case .walk: return "figure.walk"
        case .metro: return "tram.fill"
        case .bus: return "bus.fill"
        case .auto: return "car.side.fill"
        case .bike: return "bicycle"
        case .train: return "train.side.front.car"
        case .cab: return "car.fill"
        }
    }

    /// Badge fill: the dark-mode value of the app's `modeWalk`, `modeMetro`… colour sets.
    var tint: Color {
        switch self {
        case .walk: return Color(raahaHex: 0x4F8A7A)
        case .metro: return Color(raahaHex: 0x8F89FF)
        case .bus: return Color(raahaHex: 0x5B7FA6)
        case .auto: return Color(raahaHex: 0xC4A35A)
        case .bike: return Color(raahaHex: 0x6366A0)
        case .train: return Color(raahaHex: 0x4A5F8C)
        case .cab: return Color(raahaHex: 0x7A6A9A)
        }
    }

    /// Text on black: the dark high-contrast value of the same colour sets.
    var textTint: Color {
        switch self {
        case .walk: return Color(raahaHex: 0x6BA99A)
        case .metro: return Color(raahaHex: 0xA8A3FF)
        case .bus: return Color(raahaHex: 0x80A3C4)
        case .auto: return Color(raahaHex: 0xDEC07A)
        case .bike: return Color(raahaHex: 0x898CC7)
        case .train: return Color(raahaHex: 0xA8B8E0)
        case .cab: return Color(raahaHex: 0x9A8CB8)
        }
    }

    /// Icon colour on top of `tint` (the auto's light gold needs a dark glyph).
    var glyphColor: Color {
        self == .auto ? Color(raahaHex: 0x1E1B3A) : .white
    }
}

/// Status colours for alert phases, matching `success`, `warning` and `danger` in dark mode.
enum RaahaLivePalette {
    static let warning = Color(raahaHex: 0xFBBF24)
    static let warningText = Color(raahaHex: 0xFCD34D)
    static let danger = Color(raahaHex: 0xF87171)
    static let dangerText = Color(raahaHex: 0xFCA5A5)
    static let success = Color(raahaHex: 0x4ADE80)
    static let successText = Color(raahaHex: 0x6EE7A0)
    static let ink = Color(raahaHex: 0x1E1B3A)
    static let secondaryText = Color(raahaHex: 0xA1A1AA)
    static let lockScreenBackground = Color(raahaHex: 0x1C1B2E)
    static let track = Color(raahaHex: 0x3F3F46)
}

/// Links the island opens. The app handles them in `AppRouter.handleLiveActivityLink(_:)`.
enum RaahaLiveLinks {
    static let journey = URL(string: "raaha://journey")!
    static let missedTrain = URL(string: "raaha://missed-train")!
}

extension Color {
    /// `0xRRGGBB` → Color. Named so it never clashes with a hex initialiser elsewhere in the app.
    init(raahaHex hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension Notification.Name {
    /// Posted (in the app process) when the rider taps "I'm on it" on the missed-train alert.
    static let raahaMissedAlertDismissed = Notification.Name("raahaMissedAlertDismissed")
}

/// "I'm on it" button on the missed-train alert. Runs in the app process, clears the alert in place.
struct DismissMissedAlertIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "I'm on it"
    static var description = IntentDescription("Hides the missed-vehicle alert in the Dynamic Island.")

    init() {}

    func perform() async throws -> some IntentResult {
        for activity in Activity<RaahaJourneyAttributes>.activities {
            var state = activity.content.state
            guard state.phase == .missed else { continue }
            state.phase = .riding
            state.title = state.mode.displayName
            state.subtitle = "Catch the next \(state.mode.displayName.lowercased())"
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
        await MainActor.run {
            NotificationCenter.default.post(name: .raahaMissedAlertDismissed, object: nil)
        }
        return .result()
    }
}
