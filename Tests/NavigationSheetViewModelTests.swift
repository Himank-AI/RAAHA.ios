import SwiftUI
import XCTest
@testable import Raaha

final class NavigationSheetViewModelTests: XCTestCase {

    func testModeTraitsAndArtworkContract() {
        XCTAssertNil(TransportMode.walk.vehicleImage, "Walk returns nil vehicleImage")
        XCTAssertFalse(TransportMode.walk.isTransfer, "Walk is never a transfer")
        XCTAssertEqual(TransportMode.walk.progressStyle, .path, "Walk uses .path progress")

        for mode in [TransportMode.auto, .bike, .bus, .cab, .metro, .train] {
            XCTAssertNotNil(mode.vehicleImage, "\(mode.displayName) provides vehicleImage")
            XCTAssertTrue(mode.isTransfer, "\(mode.displayName) is a transfer")
        }

        XCTAssertTrue(TransportMode.train.isLandscapeArtwork, "Train is flagged landscape")
        XCTAssertFalse(TransportMode.auto.isLandscapeArtwork, "Auto is square aspect")

        XCTAssertTrue(TransportMode.train.supportsMissedVehicleAction, "Train supports missed vehicle action")
        XCTAssertTrue(TransportMode.metro.supportsMissedVehicleAction, "Metro supports missed vehicle action")
        XCTAssertTrue(TransportMode.bus.supportsMissedVehicleAction, "Bus supports missed vehicle action")
        XCTAssertFalse(TransportMode.auto.supportsMissedVehicleAction, "Auto does not support missed vehicle action")
        XCTAssertFalse(TransportMode.cab.supportsMissedVehicleAction, "Cab does not support missed vehicle action")
        XCTAssertFalse(TransportMode.walk.supportsMissedVehicleAction, "Walk does not support missed vehicle action")
    }

    func testMultiLegChainAndTransitions() {
        let chainLegs: [JourneyLeg] = [
            JourneyLeg(id: "l0", mode: .walk, from: "Home", to: "Potheri", startTime: "9:50 AM", endTime: "9:54 AM", durationMin: 4, distance: "300 m", progressFraction: 0.5),
            JourneyLeg(id: "l1", mode: .train, from: "Potheri", to: "Guindy", startTime: "10:00 AM", endTime: "10:36 AM", durationMin: 36, distance: "18 km", stops: [
                JourneyStop(name: "Potheri", timeCaption: "10:00 AM", status: .passed),
                JourneyStop(name: "Tambaram", timeCaption: "Arriving now", status: .current),
                JourneyStop(name: "Guindy", timeCaption: "in 18 min", status: .upcoming)
            ], currentStopIndex: 1),
            JourneyLeg(id: "l2", mode: .walk, from: "Guindy Railway", to: "Guindy Metro", startTime: "10:36 AM", endTime: "10:40 AM", durationMin: 4, distance: "280 m"),
            JourneyLeg(id: "l3", mode: .metro, from: "Guindy", to: "Alandur", startTime: "10:42 AM", endTime: "10:48 AM", durationMin: 6, distance: "3.1 km"),
            JourneyLeg(id: "l4", mode: .auto, from: "Alandur", to: "Velachery", startTime: "10:50 AM", endTime: "11:02 AM", durationMin: 12, distance: "4.5 km"),
            JourneyLeg(id: "l5", mode: .walk, from: "Velachery", to: "Phoenix Mall", startTime: "11:02 AM", endTime: "11:05 AM", durationMin: 3, distance: "210 m")
        ]

        let vm = NavigationSheetViewModel(legs: chainLegs, currentIndex: 0)
        XCTAssertEqual(vm.currentLeg?.id, "l0", "Initial leg is walk l0")
        XCTAssertEqual(vm.nextLeg?.id, "l1", "Next leg from l0 is train l1")
        XCTAssertEqual(vm.nextVehicleLeg?.id, "l1", "Next vehicle leg from l0 is train l1")
        XCTAssertEqual(vm.remainingLegs.count, 5, "5 remaining legs from index 0")
        XCTAssertEqual(vm.estimatedArrivalTime, "11:05 AM", "Estimated arrival comes from final leg")
        XCTAssertFalse(vm.shouldShowDestinationCard, "Multi-leg start does not show destination card")

        // Advance from Walk(l0) -> Train(l1)
        vm.advanceToNextLeg()
        XCTAssertTrue(vm.currentIndex == 1 && vm.currentLeg?.id == "l1", "Advances to train l1")
        XCTAssertTrue(vm.legs[0].state == .completed && vm.legs[0].progressFraction == 1.0, "Previous walk leg marked completed")
        XCTAssertTrue(vm.nextLeg?.id == "l2" && vm.nextLeg?.mode == .walk, "Next leg from train is walk l2")
        XCTAssertTrue(vm.nextVehicleLeg?.id == "l3" && vm.nextVehicleLeg?.mode == .metro, "nextVehicleLeg skips walk l2 to metro l3")
        XCTAssertEqual(vm.vehicleAfterNextWalk?.id, "l3", "vehicleAfterNextWalk identifies metro l3 after walk l2")

        // Advance stops inside Train(l1)
        vm.advanceStop()
        XCTAssertEqual(vm.currentLeg?.currentStopIndex, 2, "advanceStop increments stop index to final stop")
        XCTAssertEqual(vm.currentLeg?.state, .arriving, "Final stop transitions leg state to .arriving")

        // Delay & Missed Vehicle transitions
        let baseRemaining = vm.totalRemainingMinutes
        vm.updateCurrentLegState(.active, delayMinutes: 6, isRerouting: true)
        XCTAssertTrue(vm.currentLeg?.isDelayed == true && vm.totalRemainingMinutes == baseRemaining + 6, "Delay adds to totalRemainingMinutes")
        XCTAssertEqual(vm.currentLeg?.isRerouting, true, "Rerouting flag updates")

        vm.markMissedCurrentVehicle()
        XCTAssertEqual(vm.currentLeg?.state, .missed, "Scheduled mode transitions to .missed")

        let alt = MissedAlternative(serviceName: "Express EMU", destination: "Guindy", minutesAway: 5, platform: "Platform 2")
        vm.rerouteWithAlternative(alt)
        XCTAssertTrue(vm.currentLeg?.state == .waiting && vm.currentLeg?.platform == "Platform 2", "Rerouting with alternative resets to waiting on Platform 2")

        // Missed action should be ignored for non-scheduled modes (e.g. Auto)
        vm.selectLeg(at: 4)
        XCTAssertEqual(vm.currentLeg?.mode, .auto, "selectLeg jumps to auto l4")
        vm.markMissedCurrentVehicle()
        XCTAssertNotEqual(vm.currentLeg?.state, .missed, "Road mode ignores markMissedCurrentVehicle")
        XCTAssertTrue(vm.nextLeg?.id == "l5" && vm.nextVehicleLeg == nil, "From final vehicle before walk, nextVehicleLeg is nil")
        XCTAssertNil(vm.vehicleAfterNextWalk, "Final walk has no following vehicle")

        // Complete final walk leg
        vm.advanceToNextLeg()
        XCTAssertTrue(vm.isLastLeg && vm.shouldShowDestinationCard, "Final leg flags isLastLeg & destination card")
        let progressBeforeDone = vm.progress
        vm.advanceToNextLeg()
        XCTAssertTrue(vm.isJourneyCompleted && vm.progress == 1.0 && progressBeforeDone <= 1.0, "Advancing past final leg completes journey")
    }

    func testSingleLegJourney() {
        let singleCab = JourneyLeg(id: "cab", mode: .cab, from: "Home", to: "Phoenix Mall", startTime: "10:00 AM", endTime: "11:00 AM", durationMin: 60, distance: "20 km")
        let singleVM = NavigationSheetViewModel(legs: [singleCab])
        XCTAssertTrue(singleVM.isLastLeg && singleVM.nextLeg == nil && singleVM.nextVehicleLeg == nil, "Single-leg journey has no next leg")
        XCTAssertTrue(singleVM.shouldShowDestinationCard, "Single-leg journey surfaces destination card")
    }

    func testDomainAdapterCoverageAcrossRouteKinds() {
        for kind in RouteKind.allCases {
            let option = MockData.route(kind)
            let adapted = JourneyLegAdapter.legs(from: option, origin: "Current Location", destination: "Phoenix Mall, Velachery")
            XCTAssertEqual(adapted.count, option.legs.count, "Adapter preserves leg count for \(kind.rawValue)")
        }
    }
}
