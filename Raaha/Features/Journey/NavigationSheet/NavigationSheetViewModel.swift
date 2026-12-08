import Foundation
import Observation

/// Pure, unit-testable presentation state manager for the multimodal navigation bottom sheet.
/// Derives current leg, next leg, next vehicle leg (skipping walk connectors), remaining legs, ETA, and progress.
@Observable
final class NavigationSheetViewModel {
    var legs: [JourneyLeg]
    var currentIndex: Int
    var isJourneyCompleted: Bool
    var isItineraryExpanded: Bool

    init(
        legs: [JourneyLeg],
        currentIndex: Int = 0,
        isJourneyCompleted: Bool = false,
        isItineraryExpanded: Bool = false
    ) {
        self.legs = legs
        self.currentIndex = legs.isEmpty ? 0 : min(max(currentIndex, 0), legs.count - 1)
        self.isJourneyCompleted = isJourneyCompleted || legs.isEmpty
        self.isItineraryExpanded = isItineraryExpanded
        synchronizeCompletionStates()
    }

    // MARK: - Derived Journey State

    var currentLeg: JourneyLeg? {
        guard !legs.isEmpty, currentIndex >= 0, currentIndex < legs.count else { return nil }
        return legs[currentIndex]
    }

    var nextLeg: JourneyLeg? {
        let idx = currentIndex + 1
        guard idx >= 0, idx < legs.count else { return nil }
        return legs[idx]
    }

    /// Next scheduled/road vehicle leg after the current index, skipping any intervening walk connectors.
    var nextVehicleLeg: JourneyLeg? {
        guard currentIndex + 1 < legs.count else { return nil }
        return legs[(currentIndex + 1)...].first { $0.mode.isTransfer }
    }

    /// Remaining legs strictly after `currentIndex`.
    var remainingLegs: [JourneyLeg] {
        guard currentIndex + 1 < legs.count else { return [] }
        return Array(legs[(currentIndex + 1)...])
    }

    var isLastLeg: Bool {
        legs.isEmpty || currentIndex >= legs.count - 1
    }

    var totalRemainingMinutes: Int {
        guard let current = currentLeg else { return 0 }
        let currentRemaining = max(Int((Double(current.durationMin) * (1.0 - current.progressFraction)).rounded()), 1)
        let upcomingMinutes = remainingLegs.reduce(0) { $0 + $1.durationMin }
        let delay = current.delayMinutes ?? 0
        return currentRemaining + upcomingMinutes + delay
    }

    var estimatedArrivalTime: String {
        legs.last?.endTime ?? currentLeg?.endTime ?? "--:--"
    }

    /// Overall journey progress normalized in `0...1`.
    var progress: Double {
        guard !legs.isEmpty else { return 0 }
        if isJourneyCompleted { return 1 }
        let totalDuration = legs.reduce(0.0) { $0 + Double(max($1.durationMin, 1)) }
        guard totalDuration > 0 else { return 0 }

        let completedDuration = legs.prefix(currentIndex).reduce(0.0) { $0 + Double(max($1.durationMin, 1)) }
        let currentWeight = Double(max(currentLeg?.durationMin ?? 0, 1)) * (currentLeg?.progressFraction ?? 0)
        return min(max((completedDuration + currentWeight) / totalDuration, 0), 1)
    }

    /// When the immediately upcoming leg is a walk, optionally returns the vehicle leg that follows that walk.
    var vehicleAfterNextWalk: JourneyLeg? {
        guard let next = nextLeg, !next.mode.isTransfer else { return nil }
        let afterWalkIndex = currentIndex + 2
        guard afterWalkIndex < legs.count else { return nil }
        return legs[afterWalkIndex...].first { $0.mode.isTransfer }
    }

    /// True when the sheet should display the final Destination card instead of a transfer/walk-next item.
    var shouldShowDestinationCard: Bool {
        nextLeg == nil || isJourneyCompleted
    }

    // MARK: - Actions & Lifecycle Transitions

    func advanceToNextLeg() {
        guard !legs.isEmpty else {
            isJourneyCompleted = true
            return
        }

        updateLeg(at: currentIndex) { leg in
            leg.with(state: .completed, progressFraction: 1.0, delayMinutes: nil, isRerouting: false)
        }

        if currentIndex < legs.count - 1 {
            currentIndex += 1
            updateLeg(at: currentIndex) { leg in
                let nextState: LegLifecycleState = leg.state == .completed ? .active : (leg.state == .upcoming ? .active : leg.state)
                return leg.with(state: nextState)
            }
        } else {
            isJourneyCompleted = true
        }
    }

    func selectLeg(at index: Int) {
        guard index >= 0, index < legs.count else { return }
        isJourneyCompleted = false
        currentIndex = index
        synchronizeCompletionStates()
    }

    func updateCurrentLegState(
        _ state: LegLifecycleState,
        delayMinutes: Int? = nil,
        isRerouting: Bool = false
    ) {
        guard currentLeg != nil else { return }
        if state == .completed && isLastLeg {
            isJourneyCompleted = true
        } else {
            isJourneyCompleted = false
        }
        updateLeg(at: currentIndex) { leg in
            leg.with(
                state: state,
                progressFraction: state == .completed ? 1.0 : leg.progressFraction,
                delayMinutes: delayMinutes,
                isRerouting: isRerouting
            )
        }
    }

    func markMissedCurrentVehicle() {
        guard let leg = currentLeg, leg.mode.supportsMissedVehicleAction else { return }
        updateLeg(at: currentIndex) { current in
            current.with(state: .missed, delayMinutes: nil, isRerouting: false)
        }
    }

    func rerouteWithAlternative(_ alternative: MissedAlternative) {
        guard let leg = currentLeg, leg.mode.supportsMissedVehicleAction else { return }
        updateLeg(at: currentIndex) { current in
            JourneyLeg(
                id: current.id,
                mode: current.mode,
                from: current.from,
                to: current.to,
                startTime: "In \(alternative.minutesAway) min",
                endTime: current.endTime,
                durationMin: current.durationMin,
                distance: current.distance,
                remainingDistance: current.remainingDistance,
                progressFraction: 0.05,
                routeName: alternative.serviceName,
                direction: alternative.destination,
                boardAtPlace: current.boardAtPlace,
                boardAtTime: "In \(alternative.minutesAway) min",
                platform: alternative.platform ?? current.platform,
                fare: current.fare,
                stops: current.stops,
                currentStopIndex: 0,
                state: .waiting,
                delayMinutes: nil,
                isRerouting: false,
                turnInstruction: current.turnInstruction,
                missedAlternatives: current.missedAlternatives,
                tips: current.tips
            )
        }
    }

    func advanceStop() {
        guard let leg = currentLeg, !leg.stops.isEmpty else { return }
        let nextStopIndex = min(leg.currentStopIndex + 1, leg.stops.count - 1)
        let updatedStops = leg.stops.enumerated().map { idx, stop in
            let status: JourneyStopStatus
            if idx < nextStopIndex {
                status = .passed
            } else if idx == nextStopIndex {
                status = .current
            } else {
                status = .upcoming
            }
            return JourneyStop(
                id: stop.id,
                name: stop.name,
                timeCaption: idx == nextStopIndex ? String(localized: "Arriving now") : stop.timeCaption,
                platform: stop.platform,
                status: status
            )
        }

        let fraction = leg.stops.count > 1
            ? Double(nextStopIndex) / Double(leg.stops.count - 1)
            : 1.0
        let nextState: LegLifecycleState = nextStopIndex >= leg.stops.count - 1 ? .arriving : .active

        updateLeg(at: currentIndex) { current in
            JourneyLeg(
                id: current.id,
                mode: current.mode,
                from: current.from,
                to: current.to,
                startTime: current.startTime,
                endTime: current.endTime,
                durationMin: current.durationMin,
                distance: current.distance,
                remainingDistance: current.remainingDistance,
                progressFraction: fraction,
                routeName: current.routeName,
                direction: current.direction,
                boardAtPlace: current.boardAtPlace,
                boardAtTime: current.boardAtTime,
                platform: current.platform,
                fare: current.fare,
                stops: updatedStops,
                currentStopIndex: nextStopIndex,
                state: nextState,
                delayMinutes: current.delayMinutes,
                isRerouting: current.isRerouting,
                turnInstruction: current.turnInstruction,
                missedAlternatives: current.missedAlternatives,
                tips: current.tips
            )
        }
    }

    // MARK: - Private Helpers

    private func updateLeg(at index: Int, transform: (JourneyLeg) -> JourneyLeg) {
        guard index >= 0, index < legs.count else { return }
        legs[index] = transform(legs[index])
    }

    private func synchronizeCompletionStates() {
        for index in legs.indices {
            if index < currentIndex {
                updateLeg(at: index) { $0.with(state: .completed, progressFraction: 1.0) }
            } else if index == currentIndex && legs[index].state == .upcoming {
                updateLeg(at: index) { $0.with(state: .active) }
            }
        }
    }
}

private extension JourneyLeg {
    func with(
        state: LegLifecycleState? = nil,
        progressFraction: Double? = nil,
        delayMinutes: Int?? = nil,
        isRerouting: Bool? = nil
    ) -> JourneyLeg {
        JourneyLeg(
            id: id,
            mode: mode,
            from: from,
            to: to,
            startTime: startTime,
            endTime: endTime,
            durationMin: durationMin,
            distance: distance,
            remainingDistance: remainingDistance,
            progressFraction: progressFraction ?? self.progressFraction,
            routeName: routeName,
            direction: direction,
            boardAtPlace: boardAtPlace,
            boardAtTime: boardAtTime,
            platform: platform,
            fare: fare,
            stops: stops,
            currentStopIndex: currentStopIndex,
            state: state ?? self.state,
            delayMinutes: delayMinutes ?? self.delayMinutes,
            isRerouting: isRerouting ?? self.isRerouting,
            turnInstruction: turnInstruction,
            missedAlternatives: missedAlternatives,
            tips: tips
        )
    }
}
