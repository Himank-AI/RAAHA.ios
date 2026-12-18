import CoreLocation
import Foundation
import Observation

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
    var activeFilter: ExploreFilter = .all
    var query: String = ""

    // Chennai locality selection & overrides
    var selectedLocality: ChennaiLocality? = nil
    var outsideBoundaryAlertMessage: String? = nil

    private var nearbyTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?

    var isSearchActive: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    init(
        placesRepository: PlacesRepository,
        locationService: LocationProviding
    ) {
        self.placesRepository = placesRepository
        self.locationService = locationService
    }

    // MARK: - Lifecycle

    func onAppear() {
        loadData()
    }

    func loadData() {
        loadNearby()
    }

    func refresh() {
        loadData()
    }

    // MARK: - Filter & Locality Actions

    func setFilter(_ filter: ExploreFilter) {
        guard activeFilter != filter else { return }
        activeFilter = filter
        loadNearby()
        if isSearchActive {
            performSearch(query: query.trimmingCharacters(in: .whitespaces))
        }
    }

    func selectLocality(_ locality: ChennaiLocality?) {
        guard selectedLocality != locality else { return }
        selectedLocality = locality
        loadNearby()
    }

    // MARK: - Nearby Places

    func loadNearby() {
        nearbyTask?.cancel()
        nearbyTask = Task { [weak self] in
            await self?.loadNearbyAsync()
        }
    }

    func loadNearbyAsync() async {
        let currentFilter = activeFilter
        let currentLocality = selectedLocality?.name
        let searchCenter: CLLocationCoordinate2D = {
            if let localityCoord = selectedLocality?.coordinate {
                return localityCoord
            }
            if locationService.isInsideChennai, let userCoord = locationService.currentLocation?.coordinate {
                return userCoord
            }
            return ChennaiServiceArea.shared.defaultCenter
        }()

        nearbyState = .loading

        do {
            let results = try await placesRepository.nearbyPlaces(
                center: searchCenter,
                filter: currentFilter,
                locality: currentLocality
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
        // issuing debounced network calls or creating session tokens.
        if placesRepository is GooglePlacesRepository {
            searchState = .error(GooglePlacesRepository.deferredSearchMessage)
        }
    }

    func submitSearch(_ q: String) {
        let trimmed = q.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            searchTask?.cancel()
            searchState = .idle
            return
        }
        performSearch(query: trimmed)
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
