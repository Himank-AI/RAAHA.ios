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
    private(set) var autocompleteSuggestions: [String] = []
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
        let searchCenter = selectedLocality?.coordinate ?? locationService.currentLocation?.coordinate

        if case .idle = nearbyState {
            nearbyState = .loading
        }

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
        let trimmed = newQuery.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            searchTask?.cancel()
            searchState = .idle
            autocompleteSuggestions = []
            return
        }

        performSearch(query: trimmed)
    }

    func submitSearch(_ q: String) {
        let trimmed = q.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        performSearch(query: trimmed)
    }

    func selectSuggestion(_ suggestion: String, onResolved: @escaping (ExplorePlace) -> Void) {
        query = suggestion
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            guard let self else { return }
            if let first = await self.selectSuggestionAsync(suggestion) {
                onResolved(first)
            }
        }
    }

    func selectSuggestionAsync(_ suggestion: String) async -> ExplorePlace? {
        let trimmed = suggestion.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        do {
            let matches = try await placesRepository.searchPlaces(
                query: trimmed,
                filter: activeFilter,
                locality: selectedLocality?.name
            )
            guard !Task.isCancelled else { return nil }
            searchState = matches.isEmpty ? .empty : .loaded(matches)
            return matches.first
        } catch is CancellationError {
            return nil
        } catch {
            guard !Task.isCancelled else { return nil }
            searchState = .error(error.localizedDescription)
            return nil
        }
    }

    func clearSearch() {
        searchTask?.cancel()
        query = ""
        searchState = .idle
        autocompleteSuggestions = []
    }

    func resolvePlace(id: String) async -> ExplorePlace? {
        if let cached = await placesRepository.cachedPlace(id: id) {
            return cached
        }
        return try? await placesRepository.placeDetails(id: id)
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
            autocompleteSuggestions = []
            return
        }

        let currentFilter = activeFilter
        let currentLocality = selectedLocality?.name

        do {
            async let suggestionsTask = placesRepository.autocomplete(
                query: trimmed,
                locality: currentLocality
            )
            async let placesTask = placesRepository.searchPlaces(
                query: trimmed,
                filter: currentFilter,
                locality: currentLocality
            )

            let (suggestions, results) = try await (suggestionsTask, placesTask)
            guard !Task.isCancelled else { return }
            autocompleteSuggestions = suggestions.map(\.primaryText)
            searchState = results.isEmpty ? .empty : .loaded(results)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            searchState = .error(error.localizedDescription)
        }
    }
}
