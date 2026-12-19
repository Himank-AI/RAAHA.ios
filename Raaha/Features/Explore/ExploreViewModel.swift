import CoreLocation
import Foundation
import Observation

enum ExploreLocationFallbackReason: Equatable, Sendable {
    case permissionDenied
    case outsideChennai
    case locationUnavailable
}

// MARK: - ExploreViewModel

/// Observable ViewModel for Explore, decoupled from static mock arrays behind `PlacesRepository`.
@Observable
@MainActor
final class ExploreViewModel {

    // MARK: - Dependencies

    private let placesRepository: PlacesRepository
    private let locationService: LocationProviding

    // MARK: - State

    private(set) var nearbyState: PlacesLoadState = .idle
    private(set) var searchState: PlacesLoadState = .idle
    private(set) var hasAttemptedInitialLoad = false
    private(set) var isUsingFallbackLocationCenter = false
    private(set) var locationFallbackReason: ExploreLocationFallbackReason?
    private(set) var locationStatusMessage: String?
    private(set) var distanceOrigin: ExploreDistanceOrigin = .centralChennaiFallback

    /// Effective Chennai boundary state used by Explore banners.
    var isEffectiveLocationInChennai: Bool {
        locationService.isInsideChennai
    }

    var activeFilter: ExploreFilter = .all
    var query: String = ""

    // Chennai locality selection & overrides
    var selectedLocality: ChennaiLocality? = nil
    var outsideBoundaryAlertMessage: String? = nil

    private var nearbyTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var lastHandledAuthorizationStatus: LocationAuthorizationState?

    var isSearchActive: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Live Google Text Search & Autocomplete remain disabled pending written policy clearance (B3).
    var isSearchDeferredUnderB3: Bool {
        placesRepository is GooglePlacesRepository
    }

    init(
        placesRepository: PlacesRepository,
        locationService: LocationProviding
    ) {
        self.placesRepository = placesRepository
        self.locationService = locationService
    }

    // MARK: - Lifecycle

    func onAppear() {
        guard shouldTriggerLoadOnAppear() else { return }
        loadNearby(requestFreshLocation: true)
    }

    func onAppearAsync() async {
        guard shouldTriggerLoadOnAppear() else { return }
        await loadNearbyAsync(requestFreshLocation: true)
    }

    func loadData() {
        loadNearby(requestFreshLocation: false)
    }

    func refresh() {
        nearbyTask?.cancel()
        nearbyTask = Task { [weak self] in
            await self?.refreshAsync()
        }
    }

    func refreshAsync() async {
        let shouldRefreshLocation = selectedLocality == nil
            && locationService.authorizationStatus != .denied
            && locationService.authorizationStatus != .restricted
        await loadNearbyAsync(
            requestFreshLocation: shouldRefreshLocation,
            bypassLocationCache: shouldRefreshLocation
        )
    }

    func retryLocationAndNearby() {
        nearbyTask?.cancel()
        nearbyTask = Task { [weak self] in
            await self?.retryLocationAndNearbyAsync()
        }
    }

    func retryLocationAndNearbyAsync() async {
        await loadNearbyAsync(
            requestFreshLocation: true,
            bypassLocationCache: true
        )
    }

    func exploreCentralChennai() {
        selectedLocality = nil
        activeFilter = .all
        loadNearby(requestFreshLocation: false)
    }

    // MARK: - Filter & Locality Actions

    func setFilter(_ filter: ExploreFilter) {
        guard activeFilter != filter else { return }
        activeFilter = filter
        loadNearby(requestFreshLocation: false)
        if isSearchActive {
            if isSearchDeferredUnderB3 {
                searchTask?.cancel()
                searchState = .error(GooglePlacesRepository.deferredSearchMessage)
            } else {
                performSearch(query: query.trimmingCharacters(in: .whitespaces))
            }
        }
    }

    func selectLocality(_ locality: ChennaiLocality?) {
        guard selectedLocality != locality else { return }
        selectedLocality = locality
        if locality != nil {
            locationStatusMessage = nil
        }
        loadNearby(requestFreshLocation: false)
    }

    // MARK: - Nearby Places

    func loadNearby(
        requestFreshLocation: Bool = false,
        bypassLocationCache: Bool = false
    ) {
        nearbyTask?.cancel()
        nearbyTask = Task { [weak self] in
            await self?.loadNearbyAsync(
                requestFreshLocation: requestFreshLocation,
                bypassLocationCache: bypassLocationCache
            )
        }
    }

    func loadNearbyAsync(
        requestFreshLocation: Bool = false,
        bypassLocationCache: Bool = false
    ) async {
        let currentFilter = activeFilter
        let currentLocality = selectedLocality

        nearbyState = .loading

        if requestFreshLocation && currentLocality == nil {
            await acquireFreshLocationIfPossible(bypassCache: bypassLocationCache)
            if Task.isCancelled { return }
        }

        let resolution = resolveSearchCenter(for: currentLocality)
        isUsingFallbackLocationCenter = resolution.usingFallback
        locationFallbackReason = resolution.reason
        distanceOrigin = resolution.origin
        if !resolution.usingFallback || resolution.reason != .locationUnavailable {
            locationStatusMessage = nil
        }

        do {
            let results = try await placesRepository.nearbyPlaces(
                center: resolution.coordinate,
                filter: currentFilter,
                locality: currentLocality?.name
            )
            guard !Task.isCancelled else { return }
            nearbyState = results.isEmpty ? .empty : .loaded(results)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            nearbyState = .error(error.localizedDescription)
        }
    }

    private func shouldTriggerLoadOnAppear() -> Bool {
        let currentStatus = locationService.authorizationStatus
        if !hasAttemptedInitialLoad {
            hasAttemptedInitialLoad = true
            lastHandledAuthorizationStatus = currentStatus
            return true
        }

        // If permission transitioned to authorized while away (e.g. via Settings),
        // acquire a fresh GPS fix once without re-requesting on normal tab switches.
        if selectedLocality == nil,
           lastHandledAuthorizationStatus != .authorized,
           currentStatus == .authorized {
            lastHandledAuthorizationStatus = currentStatus
            return true
        }

        lastHandledAuthorizationStatus = currentStatus
        return false
    }

    private func acquireFreshLocationIfPossible(bypassCache: Bool = false) async {
        let status = locationService.authorizationStatus
        lastHandledAuthorizationStatus = status

        switch status {
        case .notDetermined, .authorized:
            do {
                _ = try await locationService.requestCurrentLocation(bypassCache: bypassCache)
                lastHandledAuthorizationStatus = locationService.authorizationStatus
                locationStatusMessage = nil
            } catch is CancellationError {
                return
            } catch AppError.locationDenied {
                lastHandledAuthorizationStatus = locationService.authorizationStatus
                locationStatusMessage = nil
            } catch {
                lastHandledAuthorizationStatus = locationService.authorizationStatus
                locationStatusMessage = (error as? AppError)?.errorDescription ?? AppError.locationUnavailable.errorDescription
            }
        case .denied, .restricted:
            locationStatusMessage = nil
        }
    }

    private func resolveSearchCenter(
        for locality: ChennaiLocality?
    ) -> (
        coordinate: CLLocationCoordinate2D,
        usingFallback: Bool,
        reason: ExploreLocationFallbackReason?,
        origin: ExploreDistanceOrigin
    ) {
        if let locality {
            return (locality.coordinate, false, nil, .locality(locality.name))
        }

        switch locationService.authorizationStatus {
        case .denied, .restricted:
            return (ChennaiServiceArea.shared.defaultCenter, true, .permissionDenied, .centralChennaiFallback)
        case .authorized:
            if locationService.isInsideChennai, let userCoord = locationService.currentLocation?.coordinate {
                return (userCoord, false, nil, .liveGPS)
            }
            if locationService.currentLocation != nil && !locationService.isInsideChennai {
                return (ChennaiServiceArea.shared.defaultCenter, true, .outsideChennai, .centralChennaiFallback)
            }
            return (ChennaiServiceArea.shared.defaultCenter, true, .locationUnavailable, .centralChennaiFallback)
        case .notDetermined:
            return (ChennaiServiceArea.shared.defaultCenter, true, .locationUnavailable, .centralChennaiFallback)
        }
    }

    // MARK: - Search Actions

    func onQueryChange(_ newQuery: String) {
        searchTask?.cancel()
        let trimmed = newQuery.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            searchState = .idle
            return
        }

        // B3 policy deferral: live Text Search / Autocomplete remain paused pending
        // written Google policy/legal clearance; surface the explicit notice without
        // entering loading state or issuing network calls.
        if isSearchDeferredUnderB3 {
            searchState = .error(GooglePlacesRepository.deferredSearchMessage)
        }
    }

    func submitSearch(_ q: String) {
        searchTask?.cancel()
        let trimmed = q.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            searchState = .idle
            return
        }

        if isSearchDeferredUnderB3 {
            searchState = .error(GooglePlacesRepository.deferredSearchMessage)
            return
        }
        performSearch(query: trimmed)
    }

    func retrySearch() {
        submitSearch(query)
    }

    func clearSearch() {
        searchTask?.cancel()
        query = ""
        searchState = .idle
    }

    func resolvePlace(id: String) async -> ExplorePlace? {
        if let cached = await placesRepository.cachedPlace(id: id) {
            return cached
        }
        return try? await placesRepository.placeDetails(id: id, sessionToken: nil)
    }

    // MARK: - Private Search Helper

    private func performSearch(query: String) {
        searchTask?.cancel()
        if isSearchDeferredUnderB3 {
            searchState = .error(GooglePlacesRepository.deferredSearchMessage)
            return
        }
        searchTask = Task { [weak self] in
            await self?.searchAsync(query: query)
        }
    }

    func searchAsync(query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            searchState = .idle
            return
        }

        if isSearchDeferredUnderB3 {
            searchState = .error(GooglePlacesRepository.deferredSearchMessage)
            return
        }

        let currentFilter = activeFilter
        let currentLocality = selectedLocality?.name
        searchState = .loading

        do {
            async let suggestionsTask = placesRepository.autocomplete(
                query: trimmed,
                locality: currentLocality,
                sessionToken: nil
            )
            async let placesTask = placesRepository.searchPlaces(
                query: trimmed,
                filter: currentFilter,
                locality: currentLocality
            )

            let (_, places) = try await (suggestionsTask, placesTask)
            guard !Task.isCancelled else { return }
            searchState = places.isEmpty ? .empty : .loaded(places)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            searchState = .error(error.localizedDescription)
        }
    }
}
