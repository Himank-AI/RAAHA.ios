import Foundation

/// Thin presentation adapter mapping existing `RouteOption` and `MockData.live` domain values
/// into mode-agnostic `[JourneyLeg]` items without altering domain models or routing logic.
enum JourneyLegAdapter {

    /// Builds an ordered journey of `[JourneyLeg]` from a `RouteOption` and endpoint labels.
    ///
    /// Presentation-layer synthesis notes (where `RouteOption` lacks explicit live metadata):
    /// - Start/end clock strings and platform numbers are synthesized cleanly from `MockData.live` defaults when missing.
    /// - Stop arrays for stop-based routes synthesize realistic intermediate stations from the leg's stop count.
    static func legs(
        from option: RouteOption,
        origin: String,
        destination: String
    ) -> [JourneyLeg] {
        var clockMinutes = 10 * 60 + 11 // 10:11 AM start matching existing MockData walk arrival (10:13 AM for 2 min walk)
        let total = option.legs.count

        return option.legs.enumerated().map { index, rawLeg in
            let endpoints = parseEndpoints(
                description: rawLeg.description,
                fallbackFrom: index == 0 ? origin : "Transfer Point",
                fallbackTo: index == total - 1 ? destination : "Next Stop"
            )
            let duration = parseLeadingMinutes(from: rawLeg.detail)
            let distance = parseDistance(from: rawLeg.detail) ?? defaultDistance(for: rawLeg.mode, duration: duration)
            let stopCount = parseStopCount(from: rawLeg.detail)
            let routeName = parseRouteName(from: rawLeg.title)

            let startStr = formatClock(totalMinutes: clockMinutes)
            clockMinutes += duration
            let endStr = formatClock(totalMinutes: clockMinutes)

            let matchingLive = matchingLiveContent(for: rawLeg.mode, kind: option.kind, isLast: index == total - 1)
            let stops = buildStops(
                mode: rawLeg.mode,
                from: endpoints.from,
                to: endpoints.to,
                count: stopCount,
                startTime: startStr,
                matchingLive: matchingLive
            )

            let remaining = matchingLive?.ride?.remaining ?? remainingEstimate(for: rawLeg.mode, distance: distance)
            let turn = buildTurnInstruction(mode: rawLeg.mode, matchingLive: matchingLive, nextTarget: endpoints.to)
            let directionText = directionText(for: rawLeg.mode, to: endpoints.to, matchingLive: matchingLive)
            let alternatives = rawLeg.mode.supportsMissedVehicleAction ? defaultAlternatives(for: rawLeg.mode, destination: endpoints.to) : []

            return JourneyLeg(
                id: rawLeg.id,
                mode: rawLeg.mode,
                from: endpoints.from,
                to: endpoints.to,
                startTime: startStr,
                endTime: endStr,
                durationMin: duration,
                distance: distance,
                remainingDistance: remaining,
                progressFraction: 0.35,
                routeName: routeName,
                direction: directionText,
                boardAtPlace: rawLeg.mode.isTransfer ? endpoints.from : nil,
                boardAtTime: rawLeg.mode.isTransfer ? startStr : nil,
                platform: platformLabel(for: rawLeg.mode),
                fare: rawLeg.fare,
                stops: stops,
                currentStopIndex: stops.isEmpty ? 0 : min(1, stops.count - 1),
                state: index == 0 ? .active : .upcoming,
                delayMinutes: nil,
                isRerouting: false,
                turnInstruction: turn,
                missedAlternatives: alternatives,
                tips: matchingLive?.tips ?? []
            )
        }
    }

    /// Maps an index in `RouteOption.liveScreens` (legacy step index) to the matching index inside `[JourneyLeg]`.
    static func initialLegIndex(for legacyStep: Int, in option: RouteOption, legs: [JourneyLeg]) -> Int {
        let screens = option.liveScreens
        guard !screens.isEmpty, !legs.isEmpty else { return 0 }
        let clampedStep = min(max(legacyStep, 0), screens.count - 1)
        let targetMode = MockData.live(screens[clampedStep], kind: option.kind).mode

        if let match = legs.firstIndex(where: { $0.mode == targetMode }) {
            return match
        }
        return min(clampedStep, legs.count - 1)
    }

    // MARK: - Private Parsing Helpers

    private static func matchingLiveContent(for mode: TransportMode, kind: RouteKind, isLast: Bool) -> LiveContent? {
        switch mode {
        case .walk:
            return MockData.live(isLast ? .walkEnd : .walk, kind: kind)
        case .train:
            return MockData.live(.train, kind: kind)
        case .metro:
            return MockData.live(.metro, kind: kind)
        case .bus:
            return MockData.live(.bus, kind: kind)
        case .cab, .car:
            return MockData.live(.cab, kind: kind)
        case .auto:
            if kind == .comfortable && !isLast {
                return MockData.live(.autoToMetro, kind: kind)
            }
            return MockData.live(isLast ? .autoEnd : .auto, kind: kind)
        case .bike:
            return nil
        }
    }

    private static func parseEndpoints(
        description: String,
        fallbackFrom: String,
        fallbackTo: String
    ) -> (from: String, to: String) {
        let normalized = description.replacingOccurrences(of: "\n", with: " ")
        if let arrowRange = normalized.range(of: "→") {
            let left = String(normalized[..<arrowRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let right = String(normalized[arrowRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return (cleanPlace(left, fallback: fallbackFrom), cleanPlace(right, fallback: fallbackTo))
        }
        if let toRange = normalized.range(of: " to ", options: .caseInsensitive) {
            let left = String(normalized[..<toRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let right = String(normalized[toRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return (cleanPlace(left, fallback: fallbackFrom), cleanPlace(right, fallback: fallbackTo))
        }
        return (fallbackFrom, fallbackTo)
    }

    private static func cleanPlace(_ text: String, fallback: String) -> String {
        var cleaned = text
        for prefix in ["From ", "from "] where cleaned.hasPrefix(prefix) {
            cleaned = String(cleaned.dropFirst(prefix.count))
        }
        if cleaned.caseInsensitiveCompare("your location") == .orderedSame {
            return "Current Location"
        }
        return cleaned.isEmpty ? fallback : cleaned
    }

    private static func parseLeadingMinutes(from detail: String) -> Int {
        let numbers = detail.split { !$0.isNumber }
        return Int(numbers.first ?? "") ?? 10
    }

    private static func parseDistance(from detail: String) -> String? {
        let parts = detail.components(separatedBy: "·").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count > 1 else { return nil }
        let trailing = parts[1]
        if trailing.localizedCaseInsensitiveContains("km") || trailing.localizedCaseInsensitiveContains("m") {
            return trailing
        }
        return nil
    }

    private static func parseStopCount(from detail: String) -> Int? {
        let lower = detail.lowercased()
        guard lower.contains("stop") else { return nil }
        let parts = lower.components(separatedBy: "·")
        if parts.count > 1, let number = parts[1].split(whereSeparator: { !$0.isNumber }).first {
            return Int(number)
        }
        return nil
    }

    private static func parseRouteName(from title: String) -> String? {
        guard let open = title.firstIndex(of: "("),
              let close = title.firstIndex(of: ")"),
              open < close else {
            return nil
        }
        return String(title[title.index(after: open)..<close]).trimmingCharacters(in: .whitespaces)
    }

    private static func defaultDistance(for mode: TransportMode, duration: Int) -> String {
        switch mode {
        case .walk: return "\(max(duration * 80, 120)) m"
        case .train, .metro: return "\(max(duration / 2, 2)) km"
        default: return "\(max(duration / 3, 1)) km"
        }
    }

    private static func remainingEstimate(for mode: TransportMode, distance: String) -> String {
        if mode == .walk { return distance }
        return distance
    }

    private static func buildStops(
        mode: TransportMode,
        from: String,
        to: String,
        count: Int?,
        startTime: String,
        matchingLive: LiveContent?
    ) -> [JourneyStop] {
        guard mode.supportsStopsTimeline else { return [] }

        if let live = matchingLive, case .rideStops(let rideStops) = live.timeline {
            let total = max(count ?? live.ride?.totalStops ?? 4, 3)
            var items: [JourneyStop] = [
                JourneyStop(name: rideStops.previous.name, timeCaption: rideStops.previous.caption, status: .passed),
                JourneyStop(name: rideStops.current.name, timeCaption: rideStops.current.caption, status: .current),
                JourneyStop(name: rideStops.next.name, timeCaption: rideStops.next.caption, status: .upcoming)
            ]
            if total > 3 {
                for step in 3..<total {
                    let stopName = step == total - 1 ? to : "\(from) Sector \(step)"
                    items.append(JourneyStop(name: stopName, timeCaption: "in \((step - 1) * 5) min", status: .upcoming))
                }
            }
            return items
        }

        let total = max(count ?? 4, 3)
        return (0..<total).map { index in
            let name = index == 0 ? from : (index == total - 1 ? to : "Stop \(index + 1)")
            let status: JourneyStopStatus = index == 0 ? .passed : (index == 1 ? .current : .upcoming)
            let caption = index == 0 ? "Departed \(startTime)" : (index == 1 ? "Arriving now" : "in \(index * 4) min")
            return JourneyStop(name: name, timeCaption: caption, status: status)
        }
    }

    private static func buildTurnInstruction(
        mode: TransportMode,
        matchingLive: LiveContent?,
        nextTarget: String
    ) -> TurnInstruction? {
        if let dir = matchingLive?.direction {
            return TurnInstruction(
                symbolName: dir.turn.symbolName,
                phrase: dir.turn.phrase,
                distanceText: dir.distance,
                detailHint: "Toward \(nextTarget)"
            )
        }
        guard mode == .walk else { return nil }
        return TurnInstruction(
            symbolName: "arrow.up",
            phrase: "Straight for",
            distanceText: "80 m",
            detailHint: "Toward \(nextTarget)"
        )
    }

    private static func directionText(for mode: TransportMode, to: String, matchingLive: LiveContent?) -> String? {
        if mode == .train { return "Beach–Tambaram Fast" }
        if mode == .metro { return "Towards \(to)" }
        if mode == .bus { return "Via Anna Salai" }
        if let lines = matchingLive?.next.lines, let match = lines.first(where: { $0.text.contains("Towards:") }) {
            return match.text.replacingOccurrences(of: "Towards:", with: "").trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    private static func platformLabel(for mode: TransportMode) -> String? {
        switch mode {
        case .train: return "Platform 1"
        case .metro: return "Platform 2"
        case .bus: return "Bay 4"
        default: return nil
        }
    }

    private static func defaultAlternatives(for mode: TransportMode, destination: String) -> [MissedAlternative] {
        switch mode {
        case .train:
            return MockData.nextTrains.map {
                MissedAlternative(
                    serviceName: $0.name,
                    destination: $0.destination,
                    minutesAway: $0.minutesAway,
                    platform: "Platform \($0.platform)"
                )
            }
        case .metro:
            return [
                MissedAlternative(serviceName: "Blue Line Metro", destination: "To \(destination)", minutesAway: 4, platform: "Platform 2"),
                MissedAlternative(serviceName: "Blue Line Metro", destination: "To Washermanpet", minutesAway: 9, platform: "Platform 2")
            ]
        case .bus:
            return [
                MissedAlternative(serviceName: "MTC M31", destination: "To \(destination)", minutesAway: 6, platform: "Bay 4"),
                MissedAlternative(serviceName: "MTC 21C", destination: "To Guindy", minutesAway: 11, platform: "Bay 2")
            ]
        default:
            return []
        }
    }

    private static func formatClock(totalMinutes: Int) -> String {
        let minutesInDay = ((totalMinutes % 1440) + 1440) % 1440
        let hour24 = minutesInDay / 60
        let minute = minutesInDay % 60
        let period = hour24 >= 12 ? "PM" : "AM"
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        return String(format: "%d:%02d %@", hour12, minute, period)
    }
}
