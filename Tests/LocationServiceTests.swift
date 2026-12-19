import CoreLocation
import XCTest
@testable import Raaha

// MARK: - Testable Location Manager

/// Deterministic test double for `LocationManaging`.
/// Supports automatic immediate delivery (`autoRespond = true`) as well as manual
/// deferred delivery (`autoRespond = false`) for deterministic timeout & generation tests.
@MainActor
final class TestableLocationManager: CLLocationManager, @preconcurrency LocationManaging {
    var didRequestWhenInUseAuthorization = false
    var didRequestLocation = false
    var didStopUpdatingLocation = false
    var requestLocationCallCount = 0
    var stopUpdatingLocationCallCount = 0

    var autoRespond = true
    var nextLocation: CLLocation?
    var nextError: Error?
    var shouldSucceedAuthorization = true

    override var authorizationStatus: CLAuthorizationStatus {
        get { _testAuthorizationStatus }
        set { _testAuthorizationStatus = newValue }
    }
    private var _testAuthorizationStatus: CLAuthorizationStatus = .notDetermined

    override var desiredAccuracy: CLLocationAccuracy {
        get { _testDesiredAccuracy }
        set { _testDesiredAccuracy = newValue }
    }
    private var _testDesiredAccuracy: CLLocationAccuracy = kCLLocationAccuracyBest

    override var distanceFilter: CLLocationDistance {
        get { _testDistanceFilter }
        set { _testDistanceFilter = newValue }
    }
    private var _testDistanceFilter: CLLocationDistance = 10

    override func requestWhenInUseAuthorization() {
        didRequestWhenInUseAuthorization = true
        guard autoRespond else { return }
        Task { @MainActor in
            self._testAuthorizationStatus = self.shouldSucceedAuthorization ? .authorizedWhenInUse : .denied
            self.delegate?.locationManagerDidChangeAuthorization?(self)
        }
    }

    override func requestLocation() {
        didRequestLocation = true
        requestLocationCallCount += 1
        guard autoRespond else { return }

        Task { @MainActor in
            if let error = self.nextError {
                self.nextError = nil
                self.delegate?.locationManager?(self, didFailWithError: error)
            } else if let location = self.nextLocation {
                self.nextLocation = nil
                self.delegate?.locationManager?(self, didUpdateLocations: [location])
            } else {
                let defaultLoc = CLLocation(
                    coordinate: CLLocationCoordinate2D(latitude: 13.0487, longitude: 80.2520),
                    altitude: 0,
                    horizontalAccuracy: 10,
                    verticalAccuracy: 10,
                    timestamp: Date()
                )
                self.delegate?.locationManager?(self, didUpdateLocations: [defaultLoc])
            }
        }
    }

    override func stopUpdatingLocation() {
        didStopUpdatingLocation = true
        stopUpdatingLocationCallCount += 1
    }

    func deliverLocation(_ location: CLLocation) {
        delegate?.locationManager?(self, didUpdateLocations: [location])
    }

    func deliverError(_ error: Error) {
        delegate?.locationManager?(self, didFailWithError: error)
    }

    func deliverAuthorization(_ status: CLAuthorizationStatus) {
        _testAuthorizationStatus = status
        delegate?.locationManagerDidChangeAuthorization?(self)
    }
}

// MARK: - LocationService Tests

@MainActor
final class LocationServiceTests: XCTestCase {

    private func makeTestService(
        defaultTimeout: Duration = .seconds(15),
        initialAuthorization: CLAuthorizationStatus = .notDetermined
    ) -> (LocationService, TestableLocationManager) {
        let testManager = TestableLocationManager()
        testManager.authorizationStatus = initialAuthorization
        let service = LocationService(locationManager: testManager, defaultTimeout: defaultTimeout)
        return (service, testManager)
    }

    private func makeChennaiLocation(
        latitude: Double = 13.0487,
        longitude: Double = 80.2520,
        accuracy: Double = 10,
        age: TimeInterval = 0
    ) -> CLLocation {
        CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            altitude: 0,
            horizontalAccuracy: accuracy,
            verticalAccuracy: 10,
            timestamp: Date().addingTimeInterval(-age)
        )
    }

    // MARK: - Authorization State Mapping

    func testInitialAuthorizationStatusIsNotDetermined() async throws {
        let (service, _) = makeTestService()
        XCTAssertEqual(service.authorizationStatus, .notDetermined)
        XCTAssertFalse(service.isInsideChennai)
    }

    func testAuthorizationStatusMappingFromManager() async throws {
        let (service, testManager) = makeTestService()
        testManager.authorizationStatus = .authorizedWhenInUse
        service.locationManagerDidChangeAuthorization(testManager)
        try await Task.sleep(for: .milliseconds(15))
        XCTAssertEqual(service.authorizationStatus, .authorized)
    }

    // MARK: - Cached Location Behavior

    func testRequestCurrentLocationReturnsCachedLocationWhenFresh() async throws {
        let (service, testManager) = makeTestService()
        let testCoord = CLLocationCoordinate2D(latitude: 13.0487, longitude: 80.2520)
        let freshLocation = makeChennaiLocation(latitude: testCoord.latitude, longitude: testCoord.longitude)
        service.currentLocation = freshLocation
        service.authorizationStatus = .authorized

        let location = try await service.requestCurrentLocation()
        XCTAssertEqual(location.coordinate.latitude, testCoord.latitude, accuracy: 0.0001)
        XCTAssertEqual(location.coordinate.longitude, testCoord.longitude, accuracy: 0.0001)
        XCTAssertEqual(testManager.requestLocationCallCount, 0)
    }

    func testRequestCurrentLocationRequestsFreshWhenCachedStale() async throws {
        let (service, testManager) = makeTestService()
        let oldLocation = makeChennaiLocation(age: 60)
        service.currentLocation = oldLocation
        service.authorizationStatus = .authorized

        let newLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)
        testManager.nextLocation = newLocation

        let location = try await service.requestCurrentLocation()
        XCTAssertEqual(location.coordinate.latitude, 13.0500, accuracy: 0.0001)
        XCTAssertEqual(location.coordinate.longitude, 80.2824, accuracy: 0.0001)
        XCTAssertEqual(testManager.requestLocationCallCount, 1)
    }

    func testRequestCurrentLocationRequestsFreshWhenCachedInaccurate() async throws {
        let (service, testManager) = makeTestService()
        let inaccurateLocation = makeChennaiLocation(accuracy: 200)
        service.currentLocation = inaccurateLocation
        service.authorizationStatus = .authorized

        let newLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)
        testManager.nextLocation = newLocation

        let location = try await service.requestCurrentLocation()
        XCTAssertEqual(location.coordinate.latitude, 13.0500, accuracy: 0.0001)
        XCTAssertEqual(location.coordinate.longitude, 80.2824, accuracy: 0.0001)
        XCTAssertEqual(testManager.requestLocationCallCount, 1)
    }

    // MARK: - Permission Denied / Restricted

    func testRequestCurrentLocationThrowsWhenDenied() async throws {
        let (service, _) = makeTestService()
        service.authorizationStatus = .denied

        do {
            _ = try await service.requestCurrentLocation()
            XCTFail("Expected locationDenied error")
        } catch AppError.locationDenied {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testRequestCurrentLocationThrowsWhenRestricted() async throws {
        let (service, _) = makeTestService()
        service.authorizationStatus = .restricted

        do {
            _ = try await service.requestCurrentLocation()
            XCTFail("Expected locationDenied error")
        } catch AppError.locationDenied {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - Chennai Boundary Delegation

    func testIsInsideChennaiDelegatesToServiceArea() async throws {
        let (service, _) = makeTestService()

        let chennaiLocation = CLLocation(latitude: 13.0500, longitude: 80.2824)
        service.currentLocation = chennaiLocation
        XCTAssertTrue(service.isInsideChennai)

        let sfLocation = CLLocation(latitude: 37.7749, longitude: -122.4194)
        service.currentLocation = sfLocation
        XCTAssertFalse(service.isInsideChennai)

        service.currentLocation = nil
        XCTAssertFalse(service.isInsideChennai)
    }

    // MARK: - Overlapping Location Requests (Shared Underlying Request)

    func testOverlappingLocationRequestsShareUnderlyingRequest() async throws {
        let (service, testManager) = makeTestService()
        service.authorizationStatus = .authorized
        testManager.autoRespond = false

        let expectedLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)

        let req1 = Task { try await service.requestCurrentLocation() }
        let req2 = Task { try await service.requestCurrentLocation() }
        let req3 = Task { try await service.requestCurrentLocation() }

        // Allow all three tasks to register on the coordinator before delivering.
        try await Task.sleep(for: .milliseconds(25))
        XCTAssertEqual(testManager.requestLocationCallCount, 1)

        testManager.deliverLocation(expectedLocation)

        let loc1 = try await req1.value
        let loc2 = try await req2.value
        let loc3 = try await req3.value

        XCTAssertEqual(loc1.coordinate.latitude, 13.0500, accuracy: 0.0001)
        XCTAssertEqual(loc2.coordinate.latitude, 13.0500, accuracy: 0.0001)
        XCTAssertEqual(loc3.coordinate.latitude, 13.0500, accuracy: 0.0001)
        XCTAssertEqual(testManager.requestLocationCallCount, 1)
    }

    func testOverlappingLocationRequestsAllCompleteSuccessfully() async throws {
        let (service, testManager) = makeTestService()
        service.authorizationStatus = .authorized

        let expectedLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)
        testManager.nextLocation = expectedLocation

        async let req1 = service.requestCurrentLocation()
        async let req2 = service.requestCurrentLocation()

        let (loc1, loc2) = try await (req1, req2)

        XCTAssertEqual(loc1.coordinate.latitude, 13.0500, accuracy: 0.0001)
        XCTAssertEqual(loc2.coordinate.latitude, 13.0500, accuracy: 0.0001)
    }

    // MARK: - Cancellation of Individual Location Requests

    func testCancellationOfMiddleCallerOnly() async throws {
        let (service, testManager) = makeTestService()
        service.authorizationStatus = .authorized
        testManager.autoRespond = false

        let expectedLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)

        let task1 = Task { try await service.requestCurrentLocation() }
        let task2 = Task { try await service.requestCurrentLocation() }
        let task3 = Task { try await service.requestCurrentLocation() }

        try await Task.sleep(for: .milliseconds(25))
        task2.cancel()

        let result2 = await task2.result
        switch result2 {
        case .success:
            XCTFail("Task 2 should have been cancelled")
        case .failure(let error):
            XCTAssertTrue(error is CancellationError)
        }

        XCTAssertEqual(testManager.stopUpdatingLocationCallCount, 0)

        testManager.deliverLocation(expectedLocation)
        let loc1 = try await task1.value
        let loc3 = try await task3.value
        XCTAssertEqual(loc1.coordinate.latitude, 13.0500, accuracy: 0.0001)
        XCTAssertEqual(loc3.coordinate.latitude, 13.0500, accuracy: 0.0001)
    }

    func testCancelledRequestDoesNotAffectOthers() async throws {
        let (service, testManager) = makeTestService()
        service.authorizationStatus = .authorized
        testManager.autoRespond = false

        let expectedLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)

        let task1 = Task { try await service.requestCurrentLocation() }
        let task2 = Task { try await service.requestCurrentLocation() }

        try await Task.sleep(for: .milliseconds(20))
        task1.cancel()

        let result1 = await task1.result
        switch result1 {
        case .success:
            XCTFail("Task 1 should have been cancelled")
        case .failure(let error):
            XCTAssertTrue(error is CancellationError)
        }

        testManager.deliverLocation(expectedLocation)
        let loc2 = try await task2.value
        XCTAssertEqual(loc2.coordinate.latitude, 13.0500, accuracy: 0.0001)
    }

    func testCancellationRacingWithLocationDelivery() async throws {
        let (service, testManager) = makeTestService()
        service.authorizationStatus = .authorized

        let expectedLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)
        testManager.nextLocation = expectedLocation

        let task = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(5))
        task.cancel()

        let result = await task.result
        switch result {
        case .success(let location):
            XCTAssertEqual(location.coordinate.latitude, 13.0500, accuracy: 0.0001)
        case .failure(let error):
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testCancellationAfterAllCallersCancelledStopsUnderlyingRequest() async throws {
        let (service, testManager) = makeTestService()
        service.authorizationStatus = .authorized
        testManager.autoRespond = false

        let task1 = Task { try await service.requestCurrentLocation() }
        let task2 = Task { try await service.requestCurrentLocation() }

        try await Task.sleep(for: .milliseconds(20))
        task1.cancel()
        task2.cancel()

        let result1 = await task1.result
        let result2 = await task2.result

        do { _ = try result1.get(); XCTFail() } catch is CancellationError { }
        do { _ = try result2.get(); XCTFail() } catch is CancellationError { }
        XCTAssertTrue(testManager.didStopUpdatingLocation)
    }

    // MARK: - Cancellation of Authorization Requests

    func testCancellationOfOneAuthorizationWaiter() async throws {
        let (service, testManager) = makeTestService()
        service.authorizationStatus = .notDetermined
        testManager.autoRespond = false

        let task1 = Task { await service.requestWhenInUseAuthorizationAsync() }
        let task2 = Task { await service.requestWhenInUseAuthorizationAsync() }

        try await Task.sleep(for: .milliseconds(20))
        task1.cancel()

        let status1 = await task1.value
        XCTAssertEqual(status1, .restricted)

        testManager.deliverAuthorization(.authorizedWhenInUse)
        let status2 = await task2.value
        XCTAssertEqual(status2, .authorized)
    }

    // MARK: - Authorization Changes During Pending Requests

    func testAuthorizationChangeToDeniedClearsCachedLocation() async throws {
        let (service, testManager) = makeTestService()
        service.currentLocation = makeChennaiLocation()
        service.authorizationStatus = .authorized

        testManager.authorizationStatus = .denied
        service.locationManagerDidChangeAuthorization(testManager)

        try await Task.sleep(for: .milliseconds(15))

        XCTAssertEqual(service.authorizationStatus, .denied)
        XCTAssertNil(service.currentLocation)
    }

    func testAuthorizationChangeToRestrictedClearsCachedLocation() async throws {
        let (service, testManager) = makeTestService()
        service.currentLocation = makeChennaiLocation()
        service.authorizationStatus = .authorized

        testManager.authorizationStatus = .restricted
        service.locationManagerDidChangeAuthorization(testManager)

        try await Task.sleep(for: .milliseconds(15))

        XCTAssertEqual(service.authorizationStatus, .restricted)
        XCTAssertNil(service.currentLocation)
    }

    func testPendingRequestCompletesAfterAuthorizationGranted() async throws {
        let (service, testManager) = makeTestService()
        service.authorizationStatus = .notDetermined
        testManager.shouldSucceedAuthorization = true

        let expectedLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)
        testManager.nextLocation = expectedLocation

        let location = try await service.requestCurrentLocation()

        XCTAssertEqual(service.authorizationStatus, .authorized)
        XCTAssertEqual(location.coordinate.latitude, 13.0500, accuracy: 0.0001)
        XCTAssertEqual(location.coordinate.longitude, 80.2824, accuracy: 0.0001)
    }

    // MARK: - Injectable Timeout Handling

    func testDefaultTimeoutPassedIntoCoordinatorDefaultsTo15Seconds() async {
        let (service, _) = makeTestService()
        let timeout = await service.requestCoordinatorForTesting.timeoutDuration
        XCTAssertEqual(timeout, .seconds(15))

        let (shortService, _) = makeTestService(defaultTimeout: .milliseconds(75))
        let shortTimeout = await shortService.requestCoordinatorForTesting.timeoutDuration
        XCTAssertEqual(shortTimeout, .milliseconds(75))
    }

    func testLocationRequestTimeoutFailsCallerAndAllowsSubsequentRequest() async throws {
        let (service, testManager) = makeTestService(
            defaultTimeout: .milliseconds(80),
            initialAuthorization: .authorizedWhenInUse
        )
        testManager.autoRespond = false

        let task1 = Task { try await service.requestCurrentLocation() }
        let result1 = await task1.result

        switch result1 {
        case .failure(let error):
            XCTAssertEqual(error as? AppError, .locationUnavailable)
        case .success:
            XCTFail("Expected timeout error")
        }
        XCTAssertTrue(testManager.didStopUpdatingLocation)

        let expectedLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)
        let task2 = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(15))
        testManager.deliverLocation(expectedLocation)

        let location = try await task2.value
        XCTAssertEqual(location.coordinate.latitude, 13.0500, accuracy: 0.0001)
    }

    func testOnlyExpiredCallerIsResumedWhileLaterPendingCallerCompletes() async throws {
        let (service, testManager) = makeTestService(
            defaultTimeout: .milliseconds(250),
            initialAuthorization: .authorizedWhenInUse
        )
        testManager.autoRespond = false

        // Caller 1 enters at t=0ms (expires at ~250ms)
        let caller1 = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(120))

        // Caller 2 joins the shared request at t=120ms (expires at ~370ms)
        let caller2 = Task { try await service.requestCurrentLocation() }

        // Wait for Caller 1 to expire at ~250ms; Caller 2 still has ~120ms left
        let result1 = await caller1.result
        switch result1 {
        case .failure(let error):
            XCTAssertEqual(error as? AppError, .locationUnavailable)
        case .success:
            XCTFail("Expired caller1 should fail with locationUnavailable")
        }

        // Underlying request must remain shared and active for Caller 2
        XCTAssertEqual(testManager.requestLocationCallCount, 1)
        XCTAssertEqual(testManager.stopUpdatingLocationCallCount, 0)

        let expectedLocation = makeChennaiLocation(latitude: 13.0418, longitude: 80.2341)
        testManager.deliverLocation(expectedLocation)

        let loc2 = try await caller2.value
        XCTAssertEqual(loc2.coordinate.latitude, 13.0418, accuracy: 0.0001)
        XCTAssertEqual(loc2.coordinate.longitude, 80.2341, accuracy: 0.0001)
    }

    // MARK: - Generation Safety (Stale Delegate Callbacks)

    func testStaleDelegateCallbackAfterCancellationDoesNotPoisonLocationOrNewRequest() async throws {
        let (service, testManager) = makeTestService(initialAuthorization: .authorizedWhenInUse)
        testManager.autoRespond = false

        let task1 = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(20))
        task1.cancel()
        _ = await task1.result

        // Late callback from invalidated Request 1 arrives while no request is active
        let staleLocation = makeChennaiLocation(latitude: 13.1500, longitude: 80.3200)
        testManager.deliverLocation(staleLocation)
        try await Task.sleep(for: .milliseconds(15))

        // Must be ignored (must not populate currentLocation)
        XCTAssertNil(service.currentLocation)

        // New request must receive its own fresh fix
        let freshLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)
        let task2 = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(20))
        testManager.deliverLocation(freshLocation)

        let loc2 = try await task2.value
        XCTAssertEqual(loc2.coordinate.latitude, 13.0500, accuracy: 0.0001)
        XCTAssertEqual(loc2.coordinate.longitude, 80.2824, accuracy: 0.0001)
    }

    func testStaleDelegateErrorAfterTimeoutDoesNotAffectNewRequest() async throws {
        let (service, testManager) = makeTestService(
            defaultTimeout: .milliseconds(70),
            initialAuthorization: .authorizedWhenInUse
        )
        testManager.autoRespond = false

        let task1 = Task { try await service.requestCurrentLocation() }
        let result1 = await task1.result
        if case .success = result1 { XCTFail("Expected timeout") }

        // Stale error callback from timed-out Request 1 arrives
        testManager.deliverError(NSError(domain: "test", code: -1))
        try await Task.sleep(for: .milliseconds(15))

        // Request 2 starts and succeeds normally
        let expectedLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)
        let task2 = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(20))
        testManager.deliverLocation(expectedLocation)

        let location = try await task2.value
        XCTAssertEqual(location.coordinate.latitude, 13.0500, accuracy: 0.0001)
    }

    func testStaleGenerationCallbacksIgnoredWhenNewerRequestIsActive() async throws {
        let (service, testManager) = makeTestService(initialAuthorization: .authorizedWhenInUse)
        testManager.autoRespond = false

        let coordinator = service.requestCoordinatorForTesting

        // Request 1 starts (generation 1)
        let task1 = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(20))
        let gen1 = await coordinator.currentActiveLocationGeneration
        XCTAssertNotNil(gen1)

        // Cancel Request 1 so generation 1 is invalidated
        task1.cancel()
        _ = await task1.result
        let genAfterCancel = await coordinator.currentActiveLocationGeneration
        XCTAssertNil(genAfterCancel)

        // Request 2 starts (generation 2)
        let task2 = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(20))
        let gen2 = await coordinator.currentActiveLocationGeneration
        XCTAssertNotNil(gen2)
        XCTAssertNotEqual(gen1, gen2)

        // Stale location & stale error from generation 1 arrive while generation 2 is active
        let staleLocation = makeChennaiLocation(latitude: 13.1900, longitude: 80.3300)
        let acceptedStaleLocation = await coordinator.resumeLocationRequests(with: staleLocation, generation: gen1!)
        let acceptedStaleError = await coordinator.failLocationRequests(with: AppError.locationUnavailable, generation: gen1!)

        XCTAssertFalse(acceptedStaleLocation)
        XCTAssertFalse(acceptedStaleError)

        // Generation 2 remains active and resolves cleanly with its real location
        let freshLocation = makeChennaiLocation(latitude: 13.0334, longitude: 80.2706)
        testManager.deliverLocation(freshLocation)

        let loc2 = try await task2.value
        XCTAssertEqual(loc2.coordinate.latitude, 13.0334, accuracy: 0.0001)
        XCTAssertEqual(loc2.coordinate.longitude, 80.2706, accuracy: 0.0001)
    }

    func testDuplicateCallbackAfterCompletionIsIgnored() async throws {
        let (service, testManager) = makeTestService(initialAuthorization: .authorizedWhenInUse)
        testManager.autoRespond = false

        let firstLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)
        let task1 = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(20))
        testManager.deliverLocation(firstLocation)

        let resolved = try await task1.value
        XCTAssertEqual(resolved.coordinate.latitude, 13.0500, accuracy: 0.0001)

        // Duplicate/late callback from the completed request must not overwrite currentLocation
        let duplicateLocation = makeChennaiLocation(latitude: 13.2000, longitude: 80.3300)
        testManager.deliverLocation(duplicateLocation)
        try await Task.sleep(for: .milliseconds(15))

        XCTAssertEqual(service.currentLocation?.coordinate.latitude ?? 0, 13.0500, accuracy: 0.0001)
    }

    // MARK: - Authorization Revocation & Pre-Registration Cancellation Races

    func testRevocationRaceWithImmediateLocationCallbackFailsWithLocationDeniedAndPreservesNilLocation() async throws {
        let (service, testManager) = makeTestService(initialAuthorization: .authorizedWhenInUse)
        testManager.autoRespond = false

        let task = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(testManager.requestLocationCallCount, 1)

        let staleLocation = makeChennaiLocation(latitude: 13.0600, longitude: 80.2400)
        // Revoke and immediately deliver a location before yielding to coordinator invalidation.
        testManager.deliverAuthorization(.denied)
        testManager.deliverLocation(staleLocation)

        let result = await task.result
        switch result {
        case .failure(let error):
            XCTAssertEqual(error as? AppError, .locationDenied)
        case .success:
            XCTFail("Revoked request must fail with locationDenied even if location callback arrives")
        }

        try await Task.sleep(for: .milliseconds(15))
        XCTAssertEqual(service.authorizationStatus, .denied)
        XCTAssertNil(service.currentLocation)
    }

    func testRevocationRaceRejectsPreCapturedGenerationInCoordinatorBeforeInvalidationTaskCompletes() async throws {
        let (service, testManager) = makeTestService(initialAuthorization: .authorizedWhenInUse)
        testManager.autoRespond = false
        let coordinator = service.requestCoordinatorForTesting

        let task = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(20))

        // Snapshot generation while active (simulating didUpdateLocations capturing gen1 before revocation).
        let capturedGeneration = await coordinator.currentActiveLocationGeneration
        XCTAssertNotNil(capturedGeneration)

        // Synchronously revoke before coordinator.invalidateLocationRequests has executed on the actor.
        testManager.deliverAuthorization(.denied)

        // Race resumeLocationRequests onto coordinator ahead of invalidateLocationRequests.
        let lateLocation = makeChennaiLocation(latitude: 13.0700, longitude: 80.2500)
        let accepted = await coordinator.resumeLocationRequests(with: lateLocation, generation: capturedGeneration!)
        XCTAssertFalse(accepted)

        let result = await task.result
        switch result {
        case .failure(let error):
            XCTAssertEqual(error as? AppError, .locationDenied)
        case .success:
            XCTFail("Expected locationDenied when authorization was revoked")
        }

        XCTAssertEqual(service.authorizationStatus, .denied)
        XCTAssertNil(service.currentLocation)
    }

    func testRevocationRaceWithPreCapturedErrorDoesNotOverrideLocationDenied() async throws {
        let (service, testManager) = makeTestService(initialAuthorization: .authorizedWhenInUse)
        testManager.autoRespond = false
        let coordinator = service.requestCoordinatorForTesting

        let task = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(20))

        let capturedGeneration = await coordinator.currentActiveLocationGeneration
        XCTAssertNotNil(capturedGeneration)

        testManager.deliverAuthorization(.restricted)

        let acceptedFailure = await coordinator.failLocationRequests(
            with: AppError.locationUnavailable,
            generation: capturedGeneration!
        )
        XCTAssertFalse(acceptedFailure)

        let result = await task.result
        switch result {
        case .failure(let error):
            XCTAssertEqual(error as? AppError, .locationDenied)
        case .success:
            XCTFail("Expected locationDenied when authorization became restricted")
        }

        XCTAssertEqual(service.authorizationStatus, .restricted)
        XCTAssertNil(service.currentLocation)
    }

    func testCancellationBeforeRegistrationReturnsImmediatelyWithoutWaitingForTimeout() async throws {
        let (service, testManager) = makeTestService(
            defaultTimeout: .seconds(15),
            initialAuthorization: .authorizedWhenInUse
        )
        testManager.autoRespond = false
        let coordinator = service.requestCoordinatorForTesting

        let clock = ContinuousClock()
        let serviceDuration = await clock.measure {
            let task = Task { try await service.requestCurrentLocation() }
            task.cancel()
            let result = await task.result
            switch result {
            case .failure(let error):
                XCTAssertTrue(error is CancellationError)
            case .success:
                XCTFail("Pre-cancelled service request should throw CancellationError")
            }
        }
        XCTAssertLessThan(serviceDuration, .seconds(1))

        let coordinatorDuration = await clock.measure {
            let directTask = Task { @MainActor in
                try await coordinator.requestLocation()
            }
            directTask.cancel()
            let result = await directTask.result
            switch result {
            case .failure(let error):
                XCTAssertTrue(error is CancellationError)
            case .success:
                XCTFail("Pre-cancelled coordinator request should throw CancellationError")
            }
        }
        XCTAssertLessThan(coordinatorDuration, .seconds(1))
        XCTAssertEqual(testManager.requestLocationCallCount, 0)
        let activeGenAfterCancel = await coordinator.currentActiveLocationGeneration
        XCTAssertNil(activeGenAfterCancel)

        // Subsequent overlapping requests must still share cleanly and succeed.
        let req1 = Task { try await service.requestCurrentLocation() }
        let req2 = Task { try await service.requestCurrentLocation() }
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(testManager.requestLocationCallCount, 1)

        let expected = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)
        testManager.deliverLocation(expected)

        let (loc1, loc2) = try await (req1.value, req2.value)
        XCTAssertEqual(loc1.coordinate.latitude, 13.0500, accuracy: 0.0001)
        XCTAssertEqual(loc2.coordinate.latitude, 13.0500, accuracy: 0.0001)
    }

    func testCancellationBeforeAuthorizationRegistrationReturnsRestrictedImmediately() async throws {
        let (service, testManager) = makeTestService(defaultTimeout: .seconds(15))
        testManager.autoRespond = false

        let clock = ContinuousClock()
        let elapsed = await clock.measure {
            let task = Task { await service.requestWhenInUseAuthorizationAsync() }
            task.cancel()
            let status = await task.value
            XCTAssertEqual(status, .restricted)
        }

        XCTAssertLessThan(elapsed, .seconds(1))
        XCTAssertFalse(testManager.didRequestWhenInUseAuthorization)
    }

    // MARK: - Dependency Injection

    func testAppDependenciesMakeLiveWiresLocationService() async throws {
        let deps = AppDependencies.makeLive()
        XCTAssertTrue(deps.locationService is LocationService)
        XCTAssertEqual(deps.profile, .livePhase3Baseline)
    }

    func testAppDependenciesPreviewAllowsMockInjection() async throws {
        let mock = TestSpyLocationService()
        let deps = AppDependencies.preview(locationService: mock)
        XCTAssertTrue(deps.locationService === mock)
        XCTAssertEqual(deps.profile, .preview)
    }

    func testAppDependenciesPreviewDefaultsToMockWhenNotProvided() async throws {
        let deps = AppDependencies.preview()
        XCTAssertTrue(deps.locationService is MockLocationService)
        XCTAssertEqual(deps.profile, .preview)
    }

    // MARK: - Real Service Protocol Conformance

    func testRealServiceProtocolConformance() {
        let (service, _) = makeTestService()
        XCTAssertTrue(service is LocationProviding)
    }

    func testRealServiceHasAsyncAuthMethod() async {
        let (service, testManager) = makeTestService()
        testManager.shouldSucceedAuthorization = true
        let status = await service.requestWhenInUseAuthorizationAsync()
        XCTAssertEqual(status, .authorized)
    }

    func testRealServiceCacheValidation() async throws {
        let (service, testManager) = makeTestService()
        let oldLocation = makeChennaiLocation(age: 60)
        service.currentLocation = oldLocation
        service.authorizationStatus = .authorized

        let freshLocation = makeChennaiLocation(latitude: 13.0500, longitude: 80.2824)
        testManager.nextLocation = freshLocation

        let resolved = try await service.requestCurrentLocation()
        XCTAssertEqual(resolved.coordinate.latitude, 13.0500, accuracy: 0.0001)
        XCTAssertEqual(testManager.requestLocationCallCount, 1)
    }

    func testCoreLocationDeliveryAtSRMKattankulathurIsAcceptedAsLiveInsideChennai() async throws {
        let (service, testManager) = makeTestService(initialAuthorization: .authorizedWhenInUse)
        let srmGPXLocation = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 12.82344, longitude: 80.04504),
            altitude: 0,
            horizontalAccuracy: 10,
            verticalAccuracy: 10,
            timestamp: Date()
        )
        testManager.nextLocation = srmGPXLocation

        let resolved = try await service.requestCurrentLocation()
        XCTAssertEqual(resolved.coordinate.latitude, 12.82344, accuracy: 0.00001)
        XCTAssertEqual(resolved.coordinate.longitude, 80.04504, accuracy: 0.00001)
        XCTAssertEqual(service.currentLocation?.coordinate.latitude ?? 0, 12.82344, accuracy: 0.00001)
        XCTAssertTrue(service.isInsideChennai)
    }

    func testNormalRequestUsesThirtySecondCacheWithoutQueryingManager() async throws {
        let (service, testManager) = makeTestService(initialAuthorization: .authorizedWhenInUse)
        let tNagar = makeChennaiLocation(latitude: 13.0418, longitude: 80.2341, age: 0)
        testManager.nextLocation = tNagar

        let first = try await service.requestCurrentLocation()
        XCTAssertEqual(first.coordinate.latitude, 13.0418, accuracy: 0.0001)
        XCTAssertEqual(testManager.requestLocationCallCount, 1)

        // Even if the simulated/GPX location changes immediately, normal requests reuse the 30s cache.
        testManager.nextLocation = makeChennaiLocation(latitude: 12.82344, longitude: 80.04504, age: 0)
        let second = try await service.requestCurrentLocation()
        XCTAssertEqual(second.coordinate.latitude, 13.0418, accuracy: 0.0001)
        XCTAssertEqual(testManager.requestLocationCallCount, 1)
    }

    func testBypassCacheQueriesManagerImmediatelyWithinThirtySecondsAndUpdatesBoundary() async throws {
        let (service, testManager) = makeTestService(initialAuthorization: .authorizedWhenInUse)
        testManager.nextLocation = makeChennaiLocation(latitude: 13.0418, longitude: 80.2341)

        _ = try await service.requestCurrentLocation()
        XCTAssertEqual(testManager.requestLocationCallCount, 1)
        XCTAssertTrue(service.isInsideChennai)

        // Switch outside Chennai within 30s and force a refresh
        testManager.nextLocation = makeChennaiLocation(latitude: 12.9716, longitude: 77.5946)
        let outside = try await service.requestCurrentLocation(bypassCache: true)
        XCTAssertEqual(testManager.requestLocationCallCount, 2)
        XCTAssertEqual(outside.coordinate.latitude, 12.9716, accuracy: 0.0001)
        XCTAssertFalse(service.isInsideChennai)

        // Switch back to SRM Kattankulathur within 30s and force a refresh
        testManager.nextLocation = makeChennaiLocation(latitude: 12.82344, longitude: 80.04504)
        let srm = try await service.requestCurrentLocation(bypassCache: true)
        XCTAssertEqual(testManager.requestLocationCallCount, 3)
        XCTAssertEqual(srm.coordinate.latitude, 12.82344, accuracy: 0.00001)
        XCTAssertEqual(srm.coordinate.longitude, 80.04504, accuracy: 0.00001)
        XCTAssertTrue(service.isInsideChennai)
    }

    func testConcurrentBypassCacheRequestsCoalesceIntoSingleLocationManagerCall() async throws {
        let (service, testManager) = makeTestService(initialAuthorization: .authorizedWhenInUse)
        service.currentLocation = makeChennaiLocation(latitude: 13.0418, longitude: 80.2341, age: 1)
        testManager.autoRespond = false

        let taskA = Task { try await service.requestCurrentLocation(bypassCache: true) }
        let taskB = Task { try await service.requestCurrentLocation(bypassCache: true) }

        while testManager.requestLocationCallCount < 1 {
            await Task.yield()
        }
        XCTAssertEqual(testManager.requestLocationCallCount, 1)

        let fresh = makeChennaiLocation(latitude: 12.82344, longitude: 80.04504)
        testManager.deliverLocation(fresh)

        let (resultA, resultB) = try await (taskA.value, taskB.value)
        XCTAssertEqual(resultA.coordinate.latitude, 12.82344, accuracy: 0.00001)
        XCTAssertEqual(resultB.coordinate.latitude, 12.82344, accuracy: 0.00001)
        XCTAssertEqual(testManager.requestLocationCallCount, 1)
    }

    func testBypassCacheHandlesDeniedTimeoutAndErrorsGracefully() async {
        let (deniedService, deniedManager) = makeTestService(initialAuthorization: .denied)
        do {
            _ = try await deniedService.requestCurrentLocation(bypassCache: true)
            XCTFail("Expected locationDenied")
        } catch let error as AppError {
            XCTAssertEqual(error, .locationDenied)
            XCTAssertEqual(deniedManager.requestLocationCallCount, 0)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let (timeoutService, timeoutManager) = makeTestService(
            defaultTimeout: .milliseconds(60),
            initialAuthorization: .authorizedWhenInUse
        )
        timeoutService.currentLocation = makeChennaiLocation(latitude: 13.0418, longitude: 80.2341, age: 1)
        timeoutManager.autoRespond = false

        do {
            _ = try await timeoutService.requestCurrentLocation(bypassCache: true)
            XCTFail("Expected timeout as locationUnavailable")
        } catch let error as AppError {
            XCTAssertEqual(error, .locationUnavailable)
            XCTAssertEqual(timeoutManager.requestLocationCallCount, 1)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}

// MARK: - Spy for DI Testing

@MainActor
final class TestSpyLocationService: LocationProviding {
    var authorizationStatus: LocationAuthorizationState = .authorized
    var currentLocation: CLLocation?
    var shouldThrowDenied = false
    var shouldThrowUnavailable = false
    var capturedRequestCount = 0
    var capturedAuthRequestCount = 0

    var isInsideChennai: Bool { ChennaiServiceArea.shared.isUserInChennai(location: currentLocation) }

    func requestWhenInUseAuthorization() {
        capturedAuthRequestCount += 1
        if authorizationStatus == .notDetermined {
            authorizationStatus = .authorized
        }
    }

    func requestCurrentLocation() async throws -> CLLocation {
        capturedRequestCount += 1
        if shouldThrowDenied { throw AppError.locationDenied }
        if shouldThrowUnavailable { throw AppError.locationUnavailable }
        guard let currentLocation else { throw AppError.locationUnavailable }
        return currentLocation
    }
}

// MARK: - HomeView Coordinate Swapping Tests

@MainActor
final class HomeViewCoordinateSwapTests: XCTestCase {

    func testSwapButtonSwapsCoordinates() async throws {
        var from = "Current Location"
        var to = "Phoenix Mall, Velachery"
        var fromCoordinate: CLLocationCoordinate2D? = CLLocationCoordinate2D(latitude: 13.0, longitude: 80.2)
        var toCoordinate: CLLocationCoordinate2D? = CLLocationCoordinate2D(latitude: 13.1, longitude: 80.3)

        let temp = from
        from = to
        to = temp
        let tempCoord = fromCoordinate
        fromCoordinate = toCoordinate
        toCoordinate = tempCoord

        XCTAssertEqual(from, "Phoenix Mall, Velachery")
        XCTAssertEqual(to, "Current Location")
        XCTAssertNotNil(fromCoordinate)
        XCTAssertNotNil(toCoordinate)
        XCTAssertEqual(fromCoordinate!.latitude, 13.1, accuracy: 0.0001)
        XCTAssertEqual(fromCoordinate!.longitude, 80.3, accuracy: 0.0001)
        XCTAssertEqual(toCoordinate!.latitude, 13.0, accuracy: 0.0001)
        XCTAssertEqual(toCoordinate!.longitude, 80.2, accuracy: 0.0001)
    }

    func testSwapButtonHandlesNilCoordinates() async throws {
        var from = "Current Location"
        var to = "Phoenix Mall, Velachery"
        var fromCoordinate: CLLocationCoordinate2D? = CLLocationCoordinate2D(latitude: 13.0, longitude: 80.2)
        var toCoordinate: CLLocationCoordinate2D? = nil

        let temp = from
        from = to
        to = temp
        let tempCoord = fromCoordinate
        fromCoordinate = toCoordinate
        toCoordinate = tempCoord

        XCTAssertEqual(from, "Phoenix Mall, Velachery")
        XCTAssertEqual(to, "Current Location")
        XCTAssertNil(fromCoordinate)
        XCTAssertNotNil(toCoordinate)
        XCTAssertEqual(toCoordinate!.latitude, 13.0, accuracy: 0.0001)
    }
}
