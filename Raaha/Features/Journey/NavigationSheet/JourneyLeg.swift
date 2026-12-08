import Foundation

/// Lifecycle state of an individual multimodal leg during active navigation.
enum LegLifecycleState: String, CaseIterable, Hashable, Sendable {
    case upcoming
    case waiting
    case boarding
    case active
    case arriving
    case completed
    case missed

    var chipTitle: String {
        switch self {
        case .upcoming: return String(localized: "Upcoming")
        case .waiting: return String(localized: "Waiting")
        case .boarding: return String(localized: "Boarding Now")
        case .active: return String(localized: "Currently On")
        case .arriving: return String(localized: "Arriving Soon")
        case .completed: return String(localized: "Completed")
        case .missed: return String(localized: "Missed")
        }
    }
}

/// Stop state along a scheduled transit leg (Bus, Metro, Train).
enum JourneyStopStatus: String, Hashable, Sendable {
    case passed
    case current
    case upcoming
}

/// Single stop in a stop-based transit timeline.
struct JourneyStop: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let timeCaption: String
    let platform: String?
    let status: JourneyStopStatus

    init(
        id: String = UUID().uuidString,
        name: String,
        timeCaption: String,
        platform: String? = nil,
        status: JourneyStopStatus
    ) {
        self.id = id
        self.name = name
        self.timeCaption = timeCaption
        self.platform = platform
        self.status = status
    }
}

/// Turn-by-turn guidance pinned above the map.
struct TurnInstruction: Hashable, Sendable {
    let symbolName: String
    let phrase: String
    let distanceText: String
    let detailHint: String?

    init(
        symbolName: String,
        phrase: String,
        distanceText: String,
        detailHint: String? = nil
    ) {
        self.symbolName = symbolName
        self.phrase = phrase
        self.distanceText = distanceText
        self.detailHint = detailHint
    }
}

/// Alternative scheduled service shown when a rider misses a train, metro, or bus.
struct MissedAlternative: Identifiable, Hashable, Sendable {
    let id: String
    let serviceName: String
    let destination: String
    let minutesAway: Int
    let platform: String?

    init(
        id: String = UUID().uuidString,
        serviceName: String,
        destination: String,
        minutesAway: Int,
        platform: String? = nil
    ) {
        self.id = id
        self.serviceName = serviceName
        self.destination = destination
        self.minutesAway = minutesAway
        self.platform = platform
    }
}

/// Presentation-layer model for any multimodal journey leg (walk or vehicle).
struct JourneyLeg: Identifiable, Hashable, Sendable {
    let id: String
    let mode: TransportMode
    let from: String
    let to: String
    let startTime: String
    let endTime: String
    let durationMin: Int
    let distance: String
    let remainingDistance: String
    let progressFraction: Double
    let routeName: String?
    let direction: String?
    let boardAtPlace: String?
    let boardAtTime: String?
    let platform: String?
    let fare: String?
    let stops: [JourneyStop]
    let currentStopIndex: Int
    let state: LegLifecycleState
    let delayMinutes: Int?
    let isRerouting: Bool
    let turnInstruction: TurnInstruction?
    let missedAlternatives: [MissedAlternative]
    let tips: [String]

    init(
        id: String,
        mode: TransportMode,
        from: String,
        to: String,
        startTime: String,
        endTime: String,
        durationMin: Int,
        distance: String,
        remainingDistance: String? = nil,
        progressFraction: Double = 0.35,
        routeName: String? = nil,
        direction: String? = nil,
        boardAtPlace: String? = nil,
        boardAtTime: String? = nil,
        platform: String? = nil,
        fare: String? = nil,
        stops: [JourneyStop] = [],
        currentStopIndex: Int = 0,
        state: LegLifecycleState = .active,
        delayMinutes: Int? = nil,
        isRerouting: Bool = false,
        turnInstruction: TurnInstruction? = nil,
        missedAlternatives: [MissedAlternative] = [],
        tips: [String] = []
    ) {
        self.id = id
        self.mode = mode
        self.from = from
        self.to = to
        self.startTime = startTime
        self.endTime = endTime
        self.durationMin = max(0, durationMin)
        self.distance = distance
        self.remainingDistance = remainingDistance ?? distance
        self.progressFraction = min(max(progressFraction, 0), 1)
        self.routeName = routeName
        self.direction = direction
        self.boardAtPlace = boardAtPlace
        self.boardAtTime = boardAtTime
        self.platform = platform
        self.fare = fare
        self.stops = stops
        self.currentStopIndex = max(0, currentStopIndex)
        self.state = state
        self.delayMinutes = delayMinutes
        self.isRerouting = isRerouting
        self.turnInstruction = turnInstruction
        self.missedAlternatives = missedAlternatives
        self.tips = tips
    }

    var subtitle: String {
        "\(from) → \(to)"
    }

    var headlineTitle: String {
        if let routeName, !routeName.isEmpty {
            return "\(mode.displayName) (\(routeName))"
        }
        return mode.displayName
    }

    var stopsRemaining: Int {
        guard !stops.isEmpty else { return 0 }
        return max(stops.count - currentStopIndex - 1, 0)
    }

    var previousStop: JourneyStop? {
        guard currentStopIndex > 0, currentStopIndex - 1 < stops.count else { return nil }
        return stops[currentStopIndex - 1]
    }

    var currentStop: JourneyStop? {
        guard currentStopIndex >= 0, currentStopIndex < stops.count else { return nil }
        return stops[currentStopIndex]
    }

    var nextStop: JourneyStop? {
        let nextIndex = currentStopIndex + 1
        guard nextIndex >= 0, nextIndex < stops.count else { return nil }
        return stops[nextIndex]
    }

    var isDelayed: Bool {
        (delayMinutes ?? 0) > 0
    }
}
