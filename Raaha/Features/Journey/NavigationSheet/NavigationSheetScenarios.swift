#if DEBUG
import Foundation

/// Comprehensive test/preview scenarios covering all modes, pairs, lifecycle states, and edge cases.
struct NavigationSheetScenario: Identifiable, Hashable {
    let id: String
    let category: Category
    let title: String
    let subtitle: String
    let legs: [JourneyLeg]
    let initialIndex: Int
    let startCompleted: Bool

    enum Category: String, CaseIterable {
        case singleMode = "Modes"
        case chainsAndPairs = "Multimodal Chains & Pairs"
        case lifecycle = "Lifecycle & Alerts"
        case edgeCases = "Edge Cases"
    }

    init(
        id: String,
        category: Category,
        title: String,
        subtitle: String,
        legs: [JourneyLeg],
        initialIndex: Int = 0,
        startCompleted: Bool = false
    ) {
        self.id = id
        self.category = category
        self.title = title
        self.subtitle = subtitle
        self.legs = legs
        self.initialIndex = initialIndex
        self.startCompleted = startCompleted
    }
}

enum NavigationSheetScenarios {

    static let all: [NavigationSheetScenario] = [
        // 1. Every mode as current leg + different next legs
        NavigationSheetScenario(
            id: "walk_to_train",
            category: .singleMode,
            title: "Walk → Train → Auto",
            subtitle: "Walk hero + UpNextWalk / Transfer chain",
            legs: [
                sampleWalk(id: "w1", from: "Current Location", to: "Potheri Railway Station", start: "10:11 AM", end: "10:13 AM", min: 2, dist: "180 m", rem: "110 m"),
                sampleTrain(id: "t1", from: "Potheri", to: "Guindy", start: "10:32 AM", end: "11:12 AM", min: 40),
                sampleAuto(id: "a1", from: "Guindy Railway Station", to: "Phoenix Mall, Velachery", start: "11:16 AM", end: "11:26 AM", min: 10)
            ]
        ),
        NavigationSheetScenario(
            id: "train_to_auto",
            category: .singleMode,
            title: "Train → Auto",
            subtitle: "Active Chennai EMU + Auto transfer",
            legs: [
                sampleTrain(id: "t1", from: "Potheri", to: "Guindy", start: "10:32 AM", end: "11:12 AM", min: 40),
                sampleAuto(id: "a1", from: "Guindy Railway Station", to: "Phoenix Mall, Velachery", start: "11:16 AM", end: "11:26 AM", min: 10)
            ]
        ),
        NavigationSheetScenario(
            id: "train_to_bus",
            category: .singleMode,
            title: "Train → Bus",
            subtitle: "Suburban train to MTC M31 bus",
            legs: [
                sampleTrain(id: "t1", from: "Potheri", to: "Guindy", start: "10:32 AM", end: "11:12 AM", min: 40),
                sampleBus(id: "b1", from: "Guindy Bus Terminal", to: "Guru Nanak College", start: "11:18 AM", end: "11:36 AM", min: 18)
            ]
        ),
        NavigationSheetScenario(
            id: "auto_to_metro",
            category: .singleMode,
            title: "Auto → Metro",
            subtitle: "Auto feeder to Blue Line Metro",
            legs: [
                sampleAuto(id: "a1", from: "Your Location", to: "Tirusulam Metro Station", start: "10:05 AM", end: "10:57 AM", min: 52, dist: "29 km", rem: "21.2 km"),
                sampleMetro(id: "m1", from: "Tirusulam", to: "Guindy", start: "10:58 AM", end: "11:24 AM", min: 26)
            ]
        ),
        NavigationSheetScenario(
            id: "metro_to_walk",
            category: .singleMode,
            title: "Metro → Final Walk",
            subtitle: "Metro hero + UpNextWalkRow (no image)",
            legs: [
                sampleMetro(id: "m1", from: "Alandur", to: "Little Mount", start: "10:20 AM", end: "10:32 AM", min: 12),
                sampleWalk(id: "w_end", from: "Little Mount Metro", to: "Anna University Gate", start: "10:32 AM", end: "10:38 AM", min: 6, dist: "450 m", rem: "450 m")
            ]
        ),
        NavigationSheetScenario(
            id: "bike_to_metro",
            category: .singleMode,
            title: "Bike → Metro",
            subtitle: "Bike feeder ride + Metro transfer",
            legs: [
                JourneyLeg(
                    id: "bk1",
                    mode: .bike,
                    from: "Velachery Bypass",
                    to: "Alandur Metro",
                    startTime: "9:45 AM",
                    endTime: "9:57 AM",
                    durationMin: 12,
                    distance: "4.6 km",
                    remainingDistance: "2.1 km",
                    progressFraction: 0.54,
                    boardAtPlace: "Velachery Main Rd",
                    boardAtTime: "9:45 AM"
                ),
                sampleMetro(id: "m2", from: "Alandur", to: "Chennai Central", start: "10:00 AM", end: "10:28 AM", min: 28)
            ]
        ),
        NavigationSheetScenario(
            id: "single_cab",
            category: .singleMode,
            title: "Direct Cab (Single Leg)",
            subtitle: "Single-leg journey with Destination card",
            legs: [
                JourneyLeg(
                    id: "cab1",
                    mode: .cab,
                    from: "Your Location",
                    to: "Phoenix Mall, Velachery",
                    startTime: "9:40 AM",
                    endTime: "11:00 AM",
                    durationMin: 80,
                    distance: "24.0 km",
                    remainingDistance: "15.8 km",
                    progressFraction: 0.34,
                    boardAtPlace: "Main Entrance",
                    boardAtTime: "9:40 AM"
                )
            ]
        ),

        // 2. Chains & same-mode consecutive pairs
        NavigationSheetScenario(
            id: "six_leg_chain",
            category: .chainsAndPairs,
            title: "6-Leg Chain (Walk→Train→Walk→Metro→Auto→Walk)",
            subtitle: "Long multimodal itinerary + walk-to-vehicle hint",
            legs: [
                sampleWalk(id: "c1", from: "SRM Campus", to: "Potheri Station", start: "9:50 AM", end: "9:54 AM", min: 4, dist: "300 m", rem: "180 m"),
                sampleTrain(id: "c2", from: "Potheri", to: "Guindy", start: "10:00 AM", end: "10:36 AM", min: 36),
                sampleWalk(id: "c3", from: "Guindy Railway", to: "Guindy Metro", start: "10:36 AM", end: "10:40 AM", min: 4, dist: "280 m", rem: "280 m"),
                sampleMetro(id: "c4", from: "Guindy", to: "Alandur", start: "10:42 AM", end: "10:48 AM", min: 6),
                sampleAuto(id: "c5", from: "Alandur Metro", to: "Velachery Main", start: "10:50 AM", end: "11:02 AM", min: 12),
                sampleWalk(id: "c6", from: "Velachery Main", to: "Phoenix Mall", start: "11:02 AM", end: "11:05 AM", min: 3, dist: "210 m", rem: "210 m")
            ],
            initialIndex: 1
        ),
        NavigationSheetScenario(
            id: "bus_to_bus",
            category: .chainsAndPairs,
            title: "Bus → Bus Transfer",
            subtitle: "Same-mode consecutive pair (M31 → 21C)",
            legs: [
                sampleBus(id: "b1", from: "Tambaram", to: "Guindy", start: "10:00 AM", end: "10:30 AM", min: 30, routeName: "M31"),
                sampleBus(id: "b2", from: "Guindy", to: "Adyar Depot", start: "10:36 AM", end: "10:54 AM", min: 18, routeName: "21C")
            ]
        ),
        NavigationSheetScenario(
            id: "auto_to_auto",
            category: .chainsAndPairs,
            title: "Auto → Auto Transfer",
            subtitle: "Same-mode consecutive road pair",
            legs: [
                sampleAuto(id: "a1", from: "OMR Navalur", to: "Tidel Park", start: "10:00 AM", end: "10:25 AM", min: 25),
                sampleAuto(id: "a2", from: "Tidel Park", to: "Besant Nagar Beach", start: "10:28 AM", end: "10:40 AM", min: 12)
            ]
        ),
        NavigationSheetScenario(
            id: "metro_to_metro",
            category: .chainsAndPairs,
            title: "Metro → Metro Transfer",
            subtitle: "Interchange at Alandur (Blue → Green)",
            legs: [
                sampleMetro(id: "m1", from: "Chennai Airport", to: "Alandur", start: "10:00 AM", end: "10:08 AM", min: 8, routeName: "Blue Line"),
                sampleMetro(id: "m2", from: "Alandur", to: "St. Thomas Mount", start: "10:12 AM", end: "10:18 AM", min: 6, routeName: "Green Line")
            ]
        ),

        // 3. Lifecycle states
        NavigationSheetScenario(
            id: "waiting_platform",
            category: .lifecycle,
            title: "Waiting on Platform",
            subtitle: "Train arrives in 6 min, Platform 2",
            legs: [
                JourneyLeg(
                    id: "wt1",
                    mode: .train,
                    from: "Potheri Railway Station",
                    to: "Chennai Egmore",
                    startTime: "10:38 AM",
                    endTime: "11:28 AM",
                    durationMin: 50,
                    distance: "34 km",
                    progressFraction: 0.04,
                    routeName: "Beach–Tambaram Fast",
                    boardAtPlace: "Potheri",
                    boardAtTime: "In 6 min",
                    platform: "Platform 2",
                    stops: [
                        JourneyStop(name: "Potheri", timeCaption: "Boards in 6 min", status: .current),
                        JourneyStop(name: "Guduvancheri", timeCaption: "in 11 min", status: .upcoming)
                    ],
                    currentStopIndex: 0,
                    state: .waiting
                )
            ]
        ),
        NavigationSheetScenario(
            id: "delayed_rerouting",
            category: .lifecycle,
            title: "Delayed (+7 min) & Rerouting",
            subtitle: "Red delay chip + rerouting chip",
            legs: [
                JourneyLeg(
                    id: "dl1",
                    mode: .bus,
                    from: "T. Nagar Bus Stand",
                    to: "Adyar Signal",
                    startTime: "10:15 AM",
                    endTime: "10:48 AM",
                    durationMin: 33,
                    distance: "8.4 km",
                    progressFraction: 0.45,
                    routeName: "29C",
                    stops: [
                        JourneyStop(name: "T. Nagar", timeCaption: "Departed 10:15 AM", status: .passed),
                        JourneyStop(name: "Saidapet", timeCaption: "Arriving now", status: .current),
                        JourneyStop(name: "Kotturpuram", timeCaption: "in 8 min", status: .upcoming)
                    ],
                    currentStopIndex: 1,
                    state: .active,
                    delayMinutes: 7,
                    isRerouting: true
                )
            ]
        ),
        NavigationSheetScenario(
            id: "missed_train",
            category: .lifecycle,
            title: "Missed Train Recovery",
            subtitle: "Missed state + inline alternatives",
            legs: [
                JourneyLeg(
                    id: "ms1",
                    mode: .train,
                    from: "Potheri",
                    to: "Guindy",
                    startTime: "10:32 AM",
                    endTime: "11:12 AM",
                    durationMin: 40,
                    distance: "18 km",
                    progressFraction: 0.0,
                    state: .missed,
                    missedAlternatives: [
                        MissedAlternative(serviceName: "Chennai Local", destination: "To Guindy Station", minutesAway: 3, platform: "Platform 2"),
                        MissedAlternative(serviceName: "Chennai Local", destination: "To Tambaram", minutesAway: 7, platform: "Platform 1"),
                        MissedAlternative(serviceName: "Express EMU", destination: "To Chennai Beach", minutesAway: 12, platform: "Platform 3")
                    ]
                )
            ]
        ),
        NavigationSheetScenario(
            id: "journey_completed",
            category: .lifecycle,
            title: "Journey Completed",
            subtitle: "Final arrived state",
            legs: [
                sampleWalk(id: "done1", from: "Velachery Main Gate", to: "Phoenix Mall, Velachery", start: "11:02 AM", end: "11:05 AM", min: 3, dist: "210 m", rem: "0 m", progress: 1.0)
            ],
            initialIndex: 0,
            startCompleted: true
        ),

        // 4. Edge cases
        NavigationSheetScenario(
            id: "edge_long_names_short_walk",
            category: .edgeCases,
            title: "Long Place Names + 30m Walk",
            subtitle: "Ellipsis safety + missing optional metadata",
            legs: [
                JourneyLeg(
                    id: "e1",
                    mode: .walk,
                    from: "Puratchi Thalaivar Dr. M.G. Ramachandran Central Railway Station West Concourse",
                    to: "Rajiv Gandhi Government General Hospital North Pedestrian Subway Entrance",
                    startTime: "10:00 AM",
                    endTime: "10:01 AM",
                    durationMin: 1,
                    distance: "30 m",
                    remainingDistance: "12 m",
                    progressFraction: 0.6,
                    state: .arriving,
                    turnInstruction: TurnInstruction(symbolName: "arrow.turn.up.right", phrase: "Turn right in", distanceText: "12 m")
                ),
                JourneyLeg(
                    id: "e2",
                    mode: .auto,
                    from: "Government General Hospital Gate 4",
                    to: "Thiruvanmiyur Marundeeswarar Temple East Gopuram Road",
                    startTime: "10:03 AM",
                    endTime: "10:48 AM",
                    durationMin: 45,
                    distance: "21 km",
                    remainingDistance: "21 km",
                    progressFraction: 0.0
                )
            ]
        ),
        NavigationSheetScenario(
            id: "edge_14_stops_no_optional",
            category: .edgeCases,
            title: "14 Stops + Missing Platform/Route",
            subtitle: "Expandable stop list & graceful nil metadata",
            legs: [
                JourneyLeg(
                    id: "st14",
                    mode: .train,
                    from: "Chengalpattu",
                    to: "Chennai Beach",
                    startTime: "9:30 AM",
                    endTime: "10:55 AM",
                    durationMin: 85,
                    distance: "56 km",
                    progressFraction: 0.35,
                    routeName: nil,
                    direction: nil,
                    boardAtPlace: nil,
                    boardAtTime: nil,
                    platform: nil,
                    stops: (1...14).map { idx in
                        JourneyStop(
                            name: "Chennai Suburban Station \(idx)",
                            timeCaption: idx < 4 ? "Departed" : (idx == 4 ? "Arriving now" : "in \((idx - 4) * 5) min"),
                            status: idx < 4 ? .passed : (idx == 4 ? .current : .upcoming)
                        )
                    },
                    currentStopIndex: 3,
                    state: .active
                )
            ]
        )
    ]

    // MARK: - Sample Factories

    private static func sampleWalk(
        id: String,
        from: String,
        to: String,
        start: String,
        end: String,
        min: Int,
        dist: String,
        rem: String,
        progress: Double = 0.35
    ) -> JourneyLeg {
        JourneyLeg(
            id: id,
            mode: .walk,
            from: from,
            to: to,
            startTime: start,
            endTime: end,
            durationMin: min,
            distance: dist,
            remainingDistance: rem,
            progressFraction: progress,
            state: .active,
            turnInstruction: TurnInstruction(symbolName: "arrow.up", phrase: "Straight for", distanceText: "80 m", detailHint: "Toward \(to)")
        )
    }

    private static func sampleTrain(id: String, from: String, to: String, start: String, end: String, min: Int) -> JourneyLeg {
        JourneyLeg(
            id: id,
            mode: .train,
            from: from,
            to: to,
            startTime: start,
            endTime: end,
            durationMin: min,
            distance: "18 km",
            progressFraction: 0.25,
            direction: "Beach–Tambaram Fast",
            boardAtPlace: "\(from) Station",
            boardAtTime: start,
            platform: "Platform 1",
            stops: [
                JourneyStop(name: "Potheri", timeCaption: "Departed 10:32 AM", status: .passed),
                JourneyStop(name: "Guduvancheri", timeCaption: "Arriving now", status: .current),
                JourneyStop(name: "Urappakkam", timeCaption: "in 4 min", status: .upcoming),
                JourneyStop(name: "Vandalur", timeCaption: "in 9 min", status: .upcoming),
                JourneyStop(name: "Tambaram", timeCaption: "in 15 min", status: .upcoming),
                JourneyStop(name: "Chromepet", timeCaption: "in 24 min", status: .upcoming),
                JourneyStop(name: "Pallavaram", timeCaption: "in 30 min", status: .upcoming),
                JourneyStop(name: "Guindy", timeCaption: "in 40 min", status: .upcoming)
            ],
            currentStopIndex: 1,
            state: .active,
            missedAlternatives: [
                MissedAlternative(serviceName: "Chennai Local", destination: "To Guindy Station", minutesAway: 3, platform: "Platform 2"),
                MissedAlternative(serviceName: "Chennai Local", destination: "To Tambaram", minutesAway: 7, platform: "Platform 1")
            ]
        )
    }

    private static func sampleMetro(
        id: String,
        from: String,
        to: String,
        start: String,
        end: String,
        min: Int,
        routeName: String? = "Blue Line"
    ) -> JourneyLeg {
        JourneyLeg(
            id: id,
            mode: .metro,
            from: from,
            to: to,
            startTime: start,
            endTime: end,
            durationMin: min,
            distance: "9.4 km",
            progressFraction: 0.35,
            routeName: routeName,
            direction: "Towards \(to)",
            boardAtPlace: "\(from) Metro",
            boardAtTime: start,
            platform: "Platform 2",
            stops: [
                JourneyStop(name: from, timeCaption: "Departed \(start)", status: .passed),
                JourneyStop(name: "Meenambakkam", timeCaption: "Arriving now", status: .current),
                JourneyStop(name: "Nanganallur Road", timeCaption: "in 4 min", status: .upcoming),
                JourneyStop(name: to, timeCaption: "in \(min) min", status: .upcoming)
            ],
            currentStopIndex: 1,
            state: .active
        )
    }

    private static func sampleBus(
        id: String,
        from: String,
        to: String,
        start: String,
        end: String,
        min: Int,
        routeName: String? = "M31"
    ) -> JourneyLeg {
        JourneyLeg(
            id: id,
            mode: .bus,
            from: from,
            to: to,
            startTime: start,
            endTime: end,
            durationMin: min,
            distance: "6.2 km",
            progressFraction: 0.35,
            routeName: routeName,
            direction: "Via Anna Salai",
            boardAtPlace: from,
            boardAtTime: start,
            platform: "Bay 4",
            stops: [
                JourneyStop(name: from, timeCaption: "Departed \(start)", status: .passed),
                JourneyStop(name: "Saidapet", timeCaption: "Arriving now", status: .current),
                JourneyStop(name: "Velachery", timeCaption: "in 6 min", status: .upcoming),
                JourneyStop(name: to, timeCaption: "in \(min) min", status: .upcoming)
            ],
            currentStopIndex: 1,
            state: .active
        )
    }

    private static func sampleAuto(
        id: String,
        from: String,
        to: String,
        start: String,
        end: String,
        min: Int,
        dist: String = "3.2 km",
        rem: String = "1.9 km"
    ) -> JourneyLeg {
        JourneyLeg(
            id: id,
            mode: .auto,
            from: from,
            to: to,
            startTime: start,
            endTime: end,
            durationMin: min,
            distance: dist,
            remainingDistance: rem,
            progressFraction: 0.4,
            direction: "Towards \(to)",
            boardAtPlace: from,
            boardAtTime: start
        )
    }
}
#endif
