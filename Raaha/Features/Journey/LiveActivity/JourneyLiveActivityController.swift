import ActivityKit
import Foundation

/// Starts, updates and ends the journey Live Activity (Dynamic Island + Lock Screen).
///
/// Lifecycle (see the RAAHA Dynamic Island design):
/// - `start(with:)` when the live journey screen opens (Start Journey).
/// - `update(with:)` whenever the leg, stop or leg state changes. Only the moments that matter
///   (get off next stop, transfer, missed vehicle) pop the island open with an alert.
/// - `finishArrived()` on Destination Reached: "You've arrived" for a few seconds, then it ends.
/// - `cancel()` when the rider leaves the journey early.
@MainActor
final class JourneyLiveActivityController {
    static let shared = JourneyLiveActivityController()

    typealias State = RaahaJourneyAttributes.ContentState

    /// How long the "You've arrived" island stays before the activity ends.
    private let arrivedHold: Duration = .seconds(5)

    private var activity: Activity<RaahaJourneyAttributes>?
    private var lastState: State?
    /// Leg whose missed-vehicle alert the rider dismissed with "I'm on it".
    private var dismissedMissedLegID: String?
    private var currentLegID: String?
    private var dismissObserver: NSObjectProtocol?

    private init() {
        dismissObserver = NotificationCenter.default.addObserver(
            forName: .raahaMissedAlertDismissed, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.dismissedMissedLegID = self.currentLegID
                if var state = self.lastState, state.phase == .missed {
                    state.phase = .riding
                    self.lastState = state
                }
            }
        }
    }

    var isRunning: Bool { activity != nil }

    // MARK: - Lifecycle

    func start(with viewModel: NavigationSheetViewModel) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              let state = makeState(from: viewModel) else { return }

        // Coming back to the journey screen (e.g. from Missed Train) reuses the running activity.
        if activity == nil {
            activity = Activity<RaahaJourneyAttributes>.activities.first { $0.activityState == .active }
        }
        if activity != nil {
            update(with: viewModel)
            return
        }

        let attributes = RaahaJourneyAttributes(
            originName: viewModel.legs.first?.from ?? "",
            destinationName: viewModel.legs.last?.to ?? ""
        )
        do {
            activity = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
            lastState = state
        } catch {
            #if DEBUG
            print("RAAHA Live Activity could not start: \(error)")
            #endif
        }
    }

    func update(with viewModel: NavigationSheetViewModel) {
        guard let activity, let state = makeState(from: viewModel), state != lastState else { return }

        let previousPhase = lastState?.phase
        lastState = state

        // Alert only when an alert phase *begins*, never on every progress tick.
        let alert: AlertConfiguration? = (state.phase.isAlert && state.phase != previousPhase)
            ? AlertConfiguration(title: "\(state.title)", body: "\(state.subtitle)", sound: .default)
            : nil

        Task {
            await activity.update(ActivityContent(state: state, staleDate: nil), alertConfiguration: alert)
        }
    }

    func finishArrived() {
        guard let activity, var state = lastState else { return }
        let alreadyShowingArrived = state.phase == .arrived
        self.activity = nil
        lastState = nil

        state.phase = .arrived
        state.title = String(localized: "You've arrived")
        state.subtitle = "\(activity.attributes.destinationName) · \(state.arrivalTime)"
        state.compactValue = String(localized: "Arrived")
        state.compactSymbol = nil
        state.trailingValue = state.arrivalTime
        state.trailingCaption = String(localized: "arrived")
        state.legProgress = 1
        state.currentLegIndex = max(state.legModes.count - 1, 0)
        state.nextText = nil

        let content = ActivityContent(state: state, staleDate: nil)
        let alert: AlertConfiguration? = alreadyShowingArrived
            ? nil
            : AlertConfiguration(title: "\(state.title)", body: "\(state.subtitle)", sound: .default)
        let hold = arrivedHold

        Task {
            await activity.update(content, alertConfiguration: alert)
            try? await Task.sleep(for: hold)
            // Leaves the Island now; the Lock Screen card clears itself after a minute.
            await activity.end(content, dismissalPolicy: .after(.now.addingTimeInterval(60)))
        }
    }

    func cancel() {
        guard let activity else { return }
        self.activity = nil
        lastState = nil
        dismissedMissedLegID = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    // MARK: - Journey → island content

    private func makeState(from viewModel: NavigationSheetViewModel) -> State? {
        guard let leg = viewModel.currentLeg else { return nil }
        currentLegID = leg.id

        let mode = RaahaLiveMode(leg.mode)
        let hasStops = leg.mode.supportsStopsTimeline && leg.stops.count > 1
        let stopsLeft = hasStops ? max(leg.stops.count - 1 - leg.currentStopIndex, 0) : 0
        let minutesLeft = max(Int((Double(leg.durationMin) * (1 - leg.progressFraction)).rounded()), 1)
        let next = viewModel.nextLeg

        var state = State(
            phase: .riding,
            mode: mode,
            title: mode.displayName,
            subtitle: "",
            fromName: leg.from,
            toName: leg.to,
            compactValue: "\(minutesLeft) min",
            compactSymbol: nil,
            trailingValue: "\(minutesLeft) min",
            trailingCaption: "ETA \(leg.endTime)",
            legProgress: leg.progressFraction,
            stopCount: hasStops ? leg.stops.count : 0,
            currentStopIndex: hasStops ? leg.currentStopIndex : 0,
            nextText: next.map(Self.nextText(for:)),
            arrivalTime: viewModel.estimatedArrivalTime,
            legModes: viewModel.legs.map { RaahaLiveMode($0.mode) },
            legMinutes: viewModel.legs.map(\.durationMin),
            currentLegIndex: viewModel.currentIndex
        )

        // Normal content per kind of leg.
        switch leg.mode.progressStyle {
        case .path:
            let turn = leg.turnInstruction
            state.title = turn.map { "\($0.phrase) \($0.distanceText)" } ?? String(localized: "Walk")
            state.subtitle = String(localized: "Toward \(leg.to)")
            state.compactValue = turn?.distanceText ?? leg.remainingDistance
            state.compactSymbol = turn?.symbolName
            state.trailingCaption = viewModel.isLastLeg ? String(localized: "to destination") : String(localized: "walking")
        case .stops:
            let name = [mode.displayName, leg.routeName].compactMap { $0 }.joined(separator: " ")
            state.title = name
            state.subtitle = leg.direction ?? String(localized: "Towards \(leg.to)")
            let stopsText = stopsLeft == 1 ? String(localized: "1 stop") : String(localized: "\(stopsLeft) stops")
            state.compactValue = stopsText
            state.trailingValue = stopsText
            state.trailingCaption = String(localized: "to get off")
        case .road:
            state.subtitle = String(localized: "\(leg.distance) ride")
        }

        // Alert phases, most urgent first.
        if viewModel.isJourneyCompleted {
            state.phase = .arrived
            state.title = String(localized: "You've arrived")
            state.subtitle = "\(leg.to) · \(viewModel.estimatedArrivalTime)"
            state.compactValue = String(localized: "Arrived")
            state.compactSymbol = nil
        } else if leg.state == .missed, dismissedMissedLegID != leg.id {
            state.phase = .missed
            state.title = String(localized: "Missed your \(mode.displayName.lowercased())?")
            state.subtitle = String(localized: "\(leg.boardAtTime ?? leg.startTime) from \(leg.from) has left")
            state.compactValue = String(localized: "Missed")
            state.trailingValue = String(localized: "Missed")
            state.trailingCaption = leg.boardAtTime ?? leg.startTime
        } else if hasStops, stopsLeft == 1 {
            state.phase = .getOffNext
            state.title = String(localized: "Get off at next stop")
            state.subtitle = leg.to
            state.compactValue = String(localized: "Next stop")
            state.trailingValue = String(localized: "1 stop")
            state.trailingCaption = leg.to
        } else if let next, (leg.state == .arriving || (hasStops && stopsLeft == 0)) {
            state.phase = .transfer
            let place = next.platform ?? next.boardAtPlace ?? next.to
            state.title = String(localized: "Change to \(next.mode.displayName)")
            state.subtitle = next.boardAtPlace.map { String(localized: "Board at \($0)") } ?? String(localized: "Walk to \(next.to)")
            state.compactValue = place
            state.compactSymbol = nil
            state.trailingValue = next.boardAtTime ?? next.startTime
            state.trailingCaption = String(localized: "departs")
        }

        if leg.state != .missed, dismissedMissedLegID == leg.id {
            dismissedMissedLegID = nil
        }
        return state
    }

    private static func nextText(for next: JourneyLeg) -> String {
        if next.mode == .walk {
            return String(localized: "Walk \(next.distance) to \(next.to)")
        }
        let time = next.boardAtTime ?? next.startTime
        return String(localized: "\(next.mode.displayName) · board \(time)")
    }
}

extension RaahaLiveMode {
    init(_ mode: TransportMode) {
        switch mode {
        case .walk: self = .walk
        case .metro: self = .metro
        case .bus: self = .bus
        case .auto: self = .auto
        case .bike: self = .bike
        case .train: self = .train
        case .cab, .car: self = .cab
        }
    }
}
