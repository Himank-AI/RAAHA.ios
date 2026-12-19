@preconcurrency import CoreLocation
import Foundation
import Observation

// MARK: - Location Manager Abstraction for Testability

/// Protocol abstracting CLLocationManager for deterministic testing.
protocol LocationManaging: AnyObject, Sendable {
    var delegate: CLLocationManagerDelegate? { get set }
    var desiredAccuracy: CLLocationAccuracy { get set }
    var distanceFilter: CLLocationDistance { get set }
    var authorizationStatus: CLAuthorizationStatus { get }

    func requestWhenInUseAuthorization()
    func requestLocation()
    func stopUpdatingLocation()
}

/// Default production implementation using real CLLocationManager.
final class SystemLocationManager: LocationManaging {
    private let manager = CLLocationManager()

    var delegate: CLLocationManagerDelegate? {
        get { manager.delegate }
        set { manager.delegate = newValue }
    }

    var desiredAccuracy: CLLocationAccuracy {
        get { manager.desiredAccuracy }
        set { manager.desiredAccuracy = newValue }
    }

    var distanceFilter: CLLocationDistance {
        get { manager.distanceFilter }
        set { manager.distanceFilter = newValue }
    }

    var authorizationStatus: CLAuthorizationStatus {
        manager.authorizationStatus
    }

    func requestWhenInUseAuthorization() {
        manager.requestWhenInUseAuthorization()
    }

    func requestLocation() {
        manager.requestLocation()
    }

    func stopUpdatingLocation() {
        manager.stopUpdatingLocation()
    }
}

// MARK: - Generation Snapshot Box

/// Thread-safe snapshot of the active CoreLocation request generation.
/// Allows `nonisolated` `CLLocationManagerDelegate` callbacks to capture the active
/// generation synchronously at arrival before hopping to `@MainActor` / `LocationRequestCoordinator`,
/// and allows authorization revocation to invalidate active generations synchronously before actor hops.
///
/// - Note: `CLLocationManagerDelegate` callbacks (`didUpdateLocations` / `didFailWithError`) carry no
///   per-`requestLocation()` correlation token. Once a newer generation starts and activates
///   `generationBox`, a delayed OS-level callback from an earlier OS request that only enters Swift
///   afterward cannot be distinguished from the active request's callback.
final class LocationGenerationBox: @unchecked Sendable {
    private let lock = NSLock()
    private var activeGeneration: UInt64?

    func setActive(_ generation: UInt64?) {
        lock.lock()
        activeGeneration = generation
        lock.unlock()
    }

    func snapshot() -> UInt64? {
        lock.lock()
        let value = activeGeneration
        lock.unlock()
        return value
    }

    /// Atomically verifies that `expectedGeneration` is still active (not invalidated or superseded)
    /// and clears it so at most one callback batch can consume the generation.
    func consumeIfActive(matching expectedGeneration: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard activeGeneration == expectedGeneration else {
            return false
        }
        activeGeneration = nil
        return true
    }
}

// MARK: - Request Coordinator

/// Actor-isolated coordinator for location and authorization requests.
/// Ensures exactly-once completion, individual cancellation, timeout handling,
/// generation safety against stale delegate callbacks, and safe sharing of
/// underlying CoreLocation requests.
final actor LocationRequestCoordinator {
    // MARK: - Request State

    private struct LocationRequest {
        let id: UUID
        let continuation: CheckedContinuation<CLLocation, Error>
        let timeoutTask: Task<Void, Error>
        let generation: UInt64
        var isCancelled = false
        var isCompleted = false
    }

    private struct AuthorizationRequest {
        let id: UUID
        let continuation: CheckedContinuation<LocationAuthorizationState, Never>
        let timeoutTask: Task<Void, Error>
        var isCancelled = false
        var isCompleted = false
    }

    // MARK: - State

    private var pendingLocationRequests: [UUID: LocationRequest] = [:]
    private var pendingAuthorizationRequests: [UUID: AuthorizationRequest] = [:]
    private var nextLocationGeneration: UInt64 = 0
    private var activeLocationGeneration: UInt64?
    private let locationManager: LocationManaging
    private let defaultTimeout: Duration
    private let generationBox: LocationGenerationBox

    var currentActiveLocationGeneration: UInt64? {
        activeLocationGeneration
    }

    var timeoutDuration: Duration {
        defaultTimeout
    }

    // MARK: - Initialization

    init(
        locationManager: LocationManaging,
        defaultTimeout: Duration = .seconds(15),
        generationBox: LocationGenerationBox = LocationGenerationBox()
    ) {
        self.locationManager = locationManager
        self.defaultTimeout = defaultTimeout
        self.generationBox = generationBox
    }

    // MARK: - Location Requests

    /// Requests a location fix. Multiple callers share one underlying `requestLocation()` call.
    func requestLocation() async throws -> CLLocation {
        try Task.checkCancellation()

        let requestID = UUID()
        let timeout = defaultTimeout

        let timeoutTask = Task<Void, Error> {
            try await Task.sleep(for: timeout)
            self.timeoutLocationRequest(requestID)
        }
        defer { timeoutTask.cancel() }

        let location: CLLocation = try await withTaskCancellationHandler(
            operation: {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<CLLocation, Error>) in
                    if Task.isCancelled {
                        timeoutTask.cancel()
                        continuation.resume(throwing: CancellationError())
                        return
                    }

                    let isFirstRequest = (activeLocationGeneration == nil)
                    if isFirstRequest {
                        nextLocationGeneration &+= 1
                        if nextLocationGeneration == 0 {
                            nextLocationGeneration = 1
                        }
                        activeLocationGeneration = nextLocationGeneration
                        generationBox.setActive(nextLocationGeneration)
                    }

                    guard let requestGeneration = activeLocationGeneration else {
                        timeoutTask.cancel()
                        continuation.resume(throwing: AppError.locationUnavailable)
                        return
                    }

                    let request = LocationRequest(
                        id: requestID,
                        continuation: continuation,
                        timeoutTask: timeoutTask,
                        generation: requestGeneration
                    )
                    pendingLocationRequests[requestID] = request

                    if isFirstRequest {
                        locationManager.requestLocation()
                    }
                }
            },
            onCancel: {
                Task { await self.cancelLocationRequest(requestID) }
            }
        )

        return location
    }

    /// Cancels a specific location request by ID.
    /// Removes only that request; keeps underlying request running if others wait.
    func cancelLocationRequest(_ requestID: UUID) {
        guard var request = pendingLocationRequests.removeValue(forKey: requestID) else { return }
        guard !request.isCompleted else { return }

        request.isCancelled = true
        request.isCompleted = true
        request.timeoutTask.cancel()
        request.continuation.resume(throwing: CancellationError())

        if pendingLocationRequests.isEmpty {
            invalidateActiveLocationGeneration()
            locationManager.stopUpdatingLocation()
        }
    }

    /// Called when an individual caller's timeout expires.
    /// Only the expired caller is resumed; other pending callers remain unaffected.
    func timeoutLocationRequest(_ requestID: UUID) {
        guard var request = pendingLocationRequests.removeValue(forKey: requestID) else { return }
        guard !request.isCompleted, !request.isCancelled else { return }

        request.isCompleted = true
        request.timeoutTask.cancel()
        request.continuation.resume(throwing: AppError.locationUnavailable)

        if pendingLocationRequests.isEmpty {
            invalidateActiveLocationGeneration()
            locationManager.stopUpdatingLocation()
        }
    }

    /// Invalidates all pending location requests (e.g., when permission is revoked).
    func invalidateLocationRequests(error: Error) {
        let requests = Array(pendingLocationRequests.values)
        pendingLocationRequests.removeAll()
        invalidateActiveLocationGeneration()

        for var request in requests where !request.isCancelled && !request.isCompleted {
            request.isCompleted = true
            request.timeoutTask.cancel()
            request.continuation.resume(throwing: error)
        }

        if !requests.isEmpty {
            locationManager.stopUpdatingLocation()
        }
    }

    /// Called by `CLLocationManagerDelegate` on location update.
    /// Callbacks belonging to an invalidated or completed generation are ignored and return `false`.
    @discardableResult
    func resumeLocationRequests(with location: CLLocation, generation: UInt64) -> Bool {
        guard let activeGeneration = activeLocationGeneration,
              generation == activeGeneration,
              generationBox.consumeIfActive(matching: generation) else {
            return false
        }

        let requests = Array(pendingLocationRequests.values)
        pendingLocationRequests.removeAll()
        invalidateActiveLocationGeneration()

        var resumedAny = false
        for var request in requests where !request.isCancelled && !request.isCompleted && request.generation == generation {
            request.isCompleted = true
            request.timeoutTask.cancel()
            request.continuation.resume(returning: location)
            resumedAny = true
        }
        return resumedAny
    }

    /// Called by `CLLocationManagerDelegate` on location error.
    /// Callbacks belonging to an invalidated or completed generation are ignored and return `false`.
    @discardableResult
    func failLocationRequests(with error: Error, generation: UInt64) -> Bool {
        guard let activeGeneration = activeLocationGeneration,
              generation == activeGeneration,
              generationBox.consumeIfActive(matching: generation) else {
            return false
        }

        let requests = Array(pendingLocationRequests.values)
        pendingLocationRequests.removeAll()
        invalidateActiveLocationGeneration()

        var failedAny = false
        for var request in requests where !request.isCancelled && !request.isCompleted && request.generation == generation {
            request.isCompleted = true
            request.timeoutTask.cancel()
            request.continuation.resume(throwing: error)
            failedAny = true
        }
        return failedAny
    }

    private func invalidateActiveLocationGeneration() {
        activeLocationGeneration = nil
        generationBox.setActive(nil)
    }

    // MARK: - Authorization Requests

    /// Requests authorization. Multiple callers share one system authorization request.
    func requestAuthorization() async -> LocationAuthorizationState {
        if Task.isCancelled {
            return .restricted
        }

        let requestID = UUID()
        let timeout = defaultTimeout

        let timeoutTask = Task<Void, Error> {
            try await Task.sleep(for: timeout)
            self.timeoutAuthorizationRequest(requestID)
        }
        defer { timeoutTask.cancel() }

        let status: LocationAuthorizationState = await withTaskCancellationHandler(
            operation: {
                await withCheckedContinuation { (continuation: CheckedContinuation<LocationAuthorizationState, Never>) in
                    if Task.isCancelled {
                        timeoutTask.cancel()
                        continuation.resume(returning: .restricted)
                        return
                    }

                    let request = AuthorizationRequest(
                        id: requestID,
                        continuation: continuation,
                        timeoutTask: timeoutTask
                    )
                    pendingAuthorizationRequests[requestID] = request

                    if pendingAuthorizationRequests.count == 1 {
                        locationManager.requestWhenInUseAuthorization()
                    }
                }
            },
            onCancel: {
                Task { await self.cancelAuthorizationRequest(requestID) }
            }
        )

        return status
    }

    /// Cancels a specific authorization request by ID.
    func cancelAuthorizationRequest(_ requestID: UUID) {
        guard var request = pendingAuthorizationRequests.removeValue(forKey: requestID) else { return }
        guard !request.isCompleted else { return }

        request.isCancelled = true
        request.isCompleted = true
        request.timeoutTask.cancel()
        request.continuation.resume(returning: .restricted)
    }

    /// Called when an authorization request times out.
    func timeoutAuthorizationRequest(_ requestID: UUID) {
        guard var request = pendingAuthorizationRequests.removeValue(forKey: requestID) else { return }
        guard !request.isCompleted, !request.isCancelled else { return }

        request.isCompleted = true
        request.timeoutTask.cancel()
        request.continuation.resume(returning: .restricted)
    }

    /// Called by `CLLocationManagerDelegate` on authorization change.
    func resumeAuthorizationRequests(with status: LocationAuthorizationState) {
        let requests = Array(pendingAuthorizationRequests.values)
        pendingAuthorizationRequests.removeAll()

        for var request in requests where !request.isCancelled && !request.isCompleted {
            request.isCompleted = true
            request.timeoutTask.cancel()
            request.continuation.resume(returning: status)
        }
    }
}

// MARK: - Production Location Service

/// Production implementation of `LocationProviding` using `CLLocationManager`.
/// Handles authorization, current location requests, and Chennai boundary validation.
/// Uses an actor-isolated `LocationRequestCoordinator` for safe concurrency.
@MainActor
@Observable
final class LocationService: NSObject, LocationProviding, CLLocationManagerDelegate {

    // MARK: - Private Properties

    private let coordinator: LocationRequestCoordinator
    private let locationManager: LocationManaging
    private let generationBox: LocationGenerationBox

    // MARK: - Published State

    var authorizationStatus: LocationAuthorizationState = .notDetermined
    var currentLocation: CLLocation?
    var isInsideChennai: Bool { ChennaiServiceArea.shared.isUserInChennai(location: currentLocation) }

    // MARK: - Configuration Constants

    private let locationCacheTTL: TimeInterval = 30 // seconds
    private let minimumHorizontalAccuracy: CLLocationAccuracy = 100 // meters

    // MARK: - Initialization

    convenience override init() {
        self.init(locationManager: SystemLocationManager(), defaultTimeout: .seconds(15))
    }

    init(locationManager: LocationManaging, defaultTimeout: Duration = .seconds(15)) {
        let generationBox = LocationGenerationBox()
        self.locationManager = locationManager
        self.generationBox = generationBox
        self.coordinator = LocationRequestCoordinator(
            locationManager: locationManager,
            defaultTimeout: defaultTimeout,
            generationBox: generationBox
        )
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 10
        authorizationStatus = mapCLAuthorization(managerStatus: locationManager.authorizationStatus)
    }

    // MARK: - Test Inspection Helpers

    var requestCoordinatorForTesting: LocationRequestCoordinator {
        coordinator
    }

    // MARK: - LocationProviding

    func requestWhenInUseAuthorization() {
        guard authorizationStatus == .notDetermined else { return }
        locationManager.requestWhenInUseAuthorization()
    }

    func requestCurrentLocation() async throws -> CLLocation {
        try await requestCurrentLocation(bypassCache: false)
    }

    func requestCurrentLocation(bypassCache: Bool) async throws -> CLLocation {
        try Task.checkCancellation()

        switch authorizationStatus {
        case .denied, .restricted:
            throw AppError.locationDenied
        case .notDetermined:
            _ = await requestWhenInUseAuthorizationAsync()
            if authorizationStatus == .denied || authorizationStatus == .restricted {
                throw AppError.locationDenied
            }
        case .authorized:
            break
        }

        try Task.checkCancellation()

        if !bypassCache,
           let loc = currentLocation,
           Date().timeIntervalSince(loc.timestamp) < locationCacheTTL,
           loc.horizontalAccuracy >= 0,
           loc.horizontalAccuracy <= minimumHorizontalAccuracy {
            return loc
        }

        let location = try await coordinator.requestLocation()
        guard authorizationStatus != .denied && authorizationStatus != .restricted else {
            currentLocation = nil
            throw AppError.locationDenied
        }
        currentLocation = location
        return location
    }

    // MARK: - Additional Async APIs

    func requestWhenInUseAuthorizationAsync() async -> LocationAuthorizationState {
        if authorizationStatus != .notDetermined {
            return authorizationStatus
        }

        let status = await coordinator.requestAuthorization()
        authorizationStatus = status
        return status
    }

    // MARK: - Private Helpers

    private func mapCLAuthorization(managerStatus status: CLAuthorizationStatus) -> LocationAuthorizationState {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorizedWhenInUse, .authorizedAlways: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .restricted
        }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last,
              let callbackGeneration = generationBox.snapshot() else {
            return
        }

        Task { @MainActor in
            let accepted = await self.coordinator.resumeLocationRequests(with: loc, generation: callbackGeneration)
            if accepted,
               self.authorizationStatus != .denied,
               self.authorizationStatus != .restricted {
                self.currentLocation = loc
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard let callbackGeneration = generationBox.snapshot() else {
            return
        }

        Task { @MainActor in
            _ = await self.coordinator.failLocationRequests(with: AppError.locationUnavailable, generation: callbackGeneration)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let rawStatus = manager.authorizationStatus
        if rawStatus == .denied || rawStatus == .restricted {
            // Invalidate synchronously before any actor hop so an in-flight location callback
            // cannot win the coordinator race ahead of invalidation.
            generationBox.setActive(nil)
        }

        Task { @MainActor in
            let newStatus = self.mapCLAuthorization(managerStatus: rawStatus)
            self.authorizationStatus = newStatus

            if newStatus == .denied || newStatus == .restricted {
                self.generationBox.setActive(nil)
                self.currentLocation = nil
                await self.coordinator.invalidateLocationRequests(error: AppError.locationDenied)
            }

            if newStatus != .notDetermined {
                await self.coordinator.resumeAuthorizationRequests(with: newStatus)
            }
        }
    }
}
