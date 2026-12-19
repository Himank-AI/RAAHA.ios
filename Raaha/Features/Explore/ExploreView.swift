import SwiftUI

// MARK: - Explore Motion Policy

enum ExploreMotionPolicy {
    static func shouldAnimateShimmer(reduceMotion: Bool) -> Bool {
        !reduceMotion
    }

    static func resolvedAnimation(_ animation: Animation?, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }

    static func searchClearButtonTransition(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .scale.combined(with: .opacity)
    }

    static func performUpdate(
        reduceMotion: Bool,
        animation: Animation? = .default,
        _ updates: () -> Void
    ) {
        withAnimation(resolvedAnimation(animation, reduceMotion: reduceMotion), updates)
    }
}

// MARK: - Root Explore View

struct ExploreView: View {
    enum Segment { case places, planAhead }

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var vm: ExploreViewModel?
    private let injectedViewModel: ExploreViewModel?

    @State private var segment: Segment = .places
    @State private var selectedPlace: ExplorePlace?
    @State private var selectedEvent: EventModel?
    @State private var showAllNearby = false

    init(viewModel: ExploreViewModel? = nil) {
        self.injectedViewModel = viewModel
        _vm = State(initialValue: viewModel)
    }

    var body: some View {
        Group {
            if let vm {
                exploreBody(vm: vm)
            } else {
                Color.clear
                    .raahaScreenBackground()
                    .navyHeaderChrome()
            }
        }
        .onAppear {
            let activeVM = ensureViewModel()
            activeVM.onAppear()
        }
        .task(id: router.exploreRequest?.token) {
            guard router.exploreRequest != nil else { return }
            try? await Task.sleep(nanoseconds: 80_000_000)
            await openPendingExplorePlace()
        }
    }

    @ViewBuilder
    private func exploreBody(vm: ExploreViewModel) -> some View {
        @Bindable var vm = vm
        let locationService = dependencies.locationService
        VStack(spacing: 0) {
            header(vm: vm)

            ScrollView(.vertical, showsIndicators: false) {
                Group {
                    switch segment {
                    case .places:
                        PlacesContent(
                            vm: vm,
                            locationService: locationService,
                            selectedPlace: $selectedPlace,
                            selectedEvent: $selectedEvent,
                            showAllNearby: $showAllNearby
                        )
                    case .planAhead:
                        PlanAheadCard()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await vm.refreshAsync() }
        }
        .raahaScreenBackground()
        .navyHeaderChrome()
        .onChange(of: vm.query) { _, newValue in vm.onQueryChange(newValue) }
        .onChange(of: vm.activeFilter) { _, filter in
            router.lastExploreFilter = filter == .all ? nil : filter
        }
        .navigationDestination(item: $selectedPlace) { place in
            PlaceDetailView(place: place, distanceOrigin: vm.distanceOrigin) {
                await vm.loadNearbyAsync(requestFreshLocation: false)
            }
            .toolbar(.hidden, for: .tabBar)
        }
        .navigationDestination(item: $selectedEvent) { event in
            EventDetailView(event: event)
        }
        .sheet(isPresented: $showAllNearby) {
            AllNearbySheet(vm: vm, selectedPlace: $selectedPlace, showAllNearby: $showAllNearby)
        }
        .alert(
            "Outside Service Area",
            isPresented: Binding(
                get: { vm.outsideBoundaryAlertMessage != nil },
                set: { if !$0 { vm.outsideBoundaryAlertMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { vm.outsideBoundaryAlertMessage = nil }
        } message: {
            if let msg = vm.outsideBoundaryAlertMessage {
                Text(msg)
            }
        }
    }

    @discardableResult
    private func ensureViewModel() -> ExploreViewModel {
        if let vm { return vm }
        let created = injectedViewModel ?? ExploreViewModel(
            placesRepository: dependencies.placesRepository,
            locationService: dependencies.locationService
        )
        vm = created
        return created
    }

    private func openPendingExplorePlace() async {
        guard let request = router.exploreRequest else { return }
        router.exploreRequest = nil
        segment = .places
        let activeVM = ensureViewModel()
        if activeVM.activeFilter != request.filter {
            activeVM.setFilter(request.filter)
        }
        guard let placeID = request.placeID,
              let place = await activeVM.resolvePlace(id: placeID)
        else { return }
        selectedPlace = place
    }

    // MARK: Header

    private func header(vm: ExploreViewModel) -> some View {
        NavyHeader {
            VStack(alignment: .leading, spacing: 14) {
                Text("Explore")
                    .font(.raahaTitle)
                    .foregroundStyle(Color.white)
                    .accessibilityAddTraits(.isHeader)

                HStack(spacing: 12) {
                    segmentButton("Places", asset: "icon_pin", value: .places)
                    segmentButton("Plan Ahead", symbol: "calendar", value: .planAhead)
                }

                searchField(vm: vm)
            }
        }
    }

    private func segmentButton(
        _ title: String,
        symbol: String? = nil,
        asset: String? = nil,
        value: Segment
    ) -> some View {
        let selected = segment == value
        return Button {
            ExploreMotionPolicy.performUpdate(
                reduceMotion: reduceMotion,
                animation: .snappy(duration: 0.25)
            ) {
                segment = value
            }
        } label: {
            HStack(spacing: 8) {
                if let asset {
                    Image(asset)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 16, height: 16)
                } else if let symbol {
                    Image(systemName: symbol)
                }
                Text(title)
            }
            .font(.raahaSubheadlineMedium)
            .foregroundStyle(selected ? Theme.onAccent : Theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                Capsule()
                    .fill(
                        selected
                        ? AnyShapeStyle(Theme.accent)
                        : AnyShapeStyle(Theme.surface.opacity(0.82))
                    )
                    .background(
                        .regularMaterial,
                        in: Capsule()
                    )
            )
            .overlay(
                Capsule()
                    .stroke(selected ? Theme.onAccent.opacity(0.15) : Theme.border, lineWidth: 1)
            )
            .shadow(color: selected ? Theme.accent.opacity(0.28) : Color.clear, radius: 8, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func searchField(vm: ExploreViewModel) -> some View {
        @Bindable var vm = vm
        return HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.raahaSubheadlineMedium)
                .foregroundStyle(Theme.accentMuted)
            TextField(
                "",
                text: $vm.query,
                prompt: Text(segment == .places ? "Search places, restaurants…" : "Search trips or places")
                    .foregroundStyle(Theme.textSecondary.opacity(0.75))
            )
            .font(.raahaBody)
            .foregroundStyle(Theme.textPrimary)
            .submitLabel(.search)
            .onSubmit { vm.submitSearch(vm.query) }
            .accessibilityLabel("Search")

            if !vm.query.isEmpty {
                Button {
                    ExploreMotionPolicy.performUpdate(reduceMotion: reduceMotion) {
                        vm.clearSearch()
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.textSecondary)
                }
                .accessibilityLabel("Clear search")
                .transition(ExploreMotionPolicy.searchClearButtonTransition(reduceMotion: reduceMotion))
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .background(
            Capsule()
                .fill(Theme.surface.opacity(0.84))
                .background(.regularMaterial, in: Capsule())
        )
        .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
    }
}

// MARK: - Places Content

private struct PlacesContent: View {
    let vm: ExploreViewModel
    let locationService: LocationProviding
    @Binding var selectedPlace: ExplorePlace?
    @Binding var selectedEvent: EventModel?
    @Binding var showAllNearby: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // ── Location Permission / Boundary Banners ──
            if locationService.authorizationStatus == .denied || locationService.authorizationStatus == .restricted {
                LocationDeniedBanner()
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
            } else if locationService.authorizationStatus == .authorized && !vm.isEffectiveLocationInChennai {
                OutsideChennaiBanner(exploreAction: {
                    vm.exploreCentralChennai()
                })
                .padding(.horizontal, 16)
                .padding(.top, 2)
            } else if let locationStatusMessage = vm.locationStatusMessage,
                      vm.selectedLocality == nil {
                ErrorBannerView(
                    message: locationStatusMessage,
                    symbol: "location.slash.fill",
                    tint: Theme.danger
                ) {
                    vm.retryLocationAndNearby()
                }
                .padding(.horizontal, 16)
                .padding(.top, 2)
            }

            // ── Category filters ──
            categoryFilterChips

            // ── Chennai Localities ──
            ChennaiLocalitySelector(selected: vm.selectedLocality) { locality in
                ExploreMotionPolicy.performUpdate(
                    reduceMotion: reduceMotion,
                    animation: .snappy(duration: 0.22)
                ) {
                    vm.selectLocality(locality)
                }
            }

            // ── Search results (active search) ──
            if vm.isSearchActive {
                searchResults
            } else {
                // ── Nearby spots ──
                VStack(alignment: .leading, spacing: 4) {
                    SectionHeader(title: nearbyHeaderTitle, action: "See all") {
                        showAllNearby = true
                    }
                    if let fallbackSubtitle {
                        Text(fallbackSubtitle)
                            .font(.raahaCaption)
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.horizontal, 2)
                    }
                }
                .padding(.top, 2)

                nearbySection
            }

            EventDiscoverySection(selectedEvent: $selectedEvent)
                .padding(.top, 8)
        }
    }

    private var nearbyHeaderTitle: String {
        if let locality = vm.selectedLocality {
            return "\(vm.activeFilter.nearbySectionTitle) · \(locality.name)"
        }
        if vm.isUsingFallbackLocationCenter {
            if vm.activeFilter == .all {
                return "Chennai highlights"
            }
            return "Chennai \(vm.activeFilter.title.lowercased())"
        }
        return vm.activeFilter.nearbySectionTitle
    }

    private var fallbackSubtitle: String? {
        guard vm.selectedLocality == nil, vm.isUsingFallbackLocationCenter else { return nil }
        switch vm.locationFallbackReason {
        case .permissionDenied:
            return "Centered on Central Chennai while location access is off."
        case .outsideChennai:
            return "Centered on Central Chennai because you're outside our service area."
        case .locationUnavailable, .none:
            return "Centered on Central Chennai while your live location is unavailable."
        }
    }

    // MARK: Category filter chips

    private var categoryFilterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ExploreFilter.allCases) { filter in
                    CategoryFilterChip(
                        filter: filter,
                        isSelected: vm.activeFilter == filter
                    ) {
                        ExploreMotionPolicy.performUpdate(
                            reduceMotion: reduceMotion,
                            animation: .snappy(duration: 0.22)
                        ) {
                            vm.setFilter(filter)
                        }
                    }
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
    }

    // MARK: Nearby section

    @ViewBuilder
    private var nearbySection: some View {
        switch vm.nearbyState {
        case .loading:
            PlacesSkeletonView(count: 3)

        case .loaded(let places):
            let visiblePlaces = Array(places.prefix(5))
            VStack(alignment: .leading, spacing: 8) {
                ForEach(visiblePlaces) { place in
                    RealNearbySpotRow(place: place, distanceOrigin: vm.distanceOrigin) {
                        if place.isApprovedForChennaiExplore {
                            selectedPlace = place
                        } else {
                            vm.outsideBoundaryAlertMessage = "\(place.name) is outside the Chennai service area."
                        }
                    }
                }

                if visiblePlaces.contains(where: { $0.source == .googlePlaces }) {
                    GoogleMapsAttributionBadge()
                        .padding(.horizontal, 4)
                        .padding(.top, 2)
                }
            }

        case .empty:
            NearbyEmptyRecoveryCard(
                categoryTitle: vm.activeFilter.title,
                activeFilter: vm.activeFilter,
                selectedLocality: vm.selectedLocality,
                onSelectFilter: { filter in
                    ExploreMotionPolicy.performUpdate(
                        reduceMotion: reduceMotion,
                        animation: .snappy(duration: 0.22)
                    ) {
                        vm.setFilter(filter)
                    }
                },
                onResetScope: {
                    ExploreMotionPolicy.performUpdate(
                        reduceMotion: reduceMotion,
                        animation: .snappy(duration: 0.22)
                    ) {
                        vm.exploreCentralChennai()
                    }
                },
                onRetry: { vm.loadNearby() }
            )

        case .error(let msg):
            ErrorBannerView(message: msg) { vm.loadNearby() }

        case .idle:
            EmptyView()
        }
    }

    // MARK: Search results

    @ViewBuilder
    private var searchResults: some View {
        if vm.isSearchDeferredUnderB3 {
            if vm.isSearchActive {
                ErrorBannerView(
                    message: GooglePlacesRepository.deferredSearchMessage,
                    symbol: "pause.circle.fill",
                    tint: Theme.accent,
                    retry: nil
                )
            }
        } else {
            switch vm.searchState {
            case .loading:
                VStack(alignment: .leading, spacing: 8) {
                    Text("Searching Chennai…")
                        .font(.raahaCaption)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.top, 4)
                    PlacesSkeletonView(count: 5)
                }

            case .loaded(let places):
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("\(places.count) results in Chennai")
                            .font(.raahaCaption)
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Label("Chennai Only", systemImage: "checkmark.shield.fill")
                            .font(.raahaCaption2)
                            .foregroundStyle(Theme.success)
                    }
                    ForEach(places) { place in
                        RealNearbySpotRow(place: place, distanceOrigin: vm.distanceOrigin) {
                            if place.isApprovedForChennaiExplore {
                                selectedPlace = place
                            } else {
                                vm.outsideBoundaryAlertMessage = "\(place.name) is outside the Chennai service area."
                            }
                        }
                    }
                    if places.contains(where: { $0.source == .googlePlaces }) {
                        GoogleMapsAttributionBadge()
                            .padding(.horizontal, 4)
                            .padding(.top, 2)
                    }
                }

            case .empty:
                ChennaiEmptyResultsView(
                    query: vm.query,
                    suggestions: ChennaiServiceArea.shared.emptySearchSuggestions
                ) { suggestion in
                    vm.query = suggestion
                    vm.submitSearch(suggestion)
                }

            case .error(let msg):
                ErrorBannerView(
                    message: msg,
                    symbol: "wifi.slash",
                    tint: Theme.danger,
                    retry: msg == GooglePlacesRepository.deferredSearchMessage ? nil : { vm.retrySearch() }
                )

            case .idle:
                EmptyView()
            }
        }
    }
}

// MARK: - Real Nearby Spot Row (MapKit-backed)

private struct RealNearbySpotRow: View {
    let place: ExplorePlace
    var distanceOrigin: ExploreDistanceOrigin = .liveGPS
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                // Real Place Image Thumbnail with fallback
                PlaceImageView(place: place, style: .thumbnail(size: 54))
                    .shadow(color: Theme.shadowTint.opacity(0.14), radius: 4, x: 0, y: 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text(place.name)
                        .font(.system(.subheadline).weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(place.category.title)
                            .font(.system(.caption).weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                        if let rating = place.ratingText {
                            Text("·")
                                .foregroundStyle(Theme.textSecondary)
                                .font(.system(.caption).weight(.medium))
                            Text("★ \(rating)")
                                .font(.system(.caption).weight(.medium))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        if let dist = place.distanceText(for: distanceOrigin) {
                            Text("·")
                                .foregroundStyle(Theme.textSecondary)
                                .font(.system(.caption).weight(.medium))
                            Text(dist)
                                .font(.system(.caption).weight(.medium))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }

                    if !place.address.isEmpty {
                        Text(place.address)
                            .font(.system(.caption2).weight(.regular))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.raahaFootnoteSemibold)
                    .foregroundStyle(Theme.accentMuted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .navyCard(radius: 18, gradient: .raahaNavyGlow)
        }
        .buttonStyle(TactileButtonStyle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Category Filter Chip

private struct CategoryFilterChip: View {
    let filter: ExploreFilter
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: filter.symbol)
                    .font(.raahaCaption2)
                Text(filter.title)
                    .font(.raahaFootnoteSemibold)
            }
            .foregroundStyle(isSelected ? Theme.onAccent : Theme.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(
                        isSelected
                        ? AnyShapeStyle(Theme.accent)
                        : AnyShapeStyle(Theme.surface.opacity(0.84))
                    )
                    .background(.regularMaterial, in: Capsule())
            )
            .overlay(
                Capsule()
                    .stroke(
                        isSelected ? Theme.onAccent.opacity(0.15) : Theme.border,
                        lineWidth: 1
                    )
            )
            .shadow(
                color: isSelected ? Theme.accent.opacity(0.28) : Color.clear,
                radius: 6, x: 0, y: 2
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(filter.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Category Empty State

private struct CategoryEmptyState: View {
    let categoryTitle: String

    var body: some View {
        VStack(spacing: 8) {
            IconPin(size: 22)
                .foregroundStyle(Theme.accentMuted)
            Text("No places found in this category.")
                .font(.system(.subheadline).weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
            Text(categoryTitle == "All" ? "Try refreshing nearby spots." : "Nothing nearby for \(categoryTitle) yet.")
                .font(.system(.caption).weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 16)
        .navyCard(radius: 18)
    }
}

// MARK: - All Nearby Sheet

private struct AllNearbySheet: View {
    let vm: ExploreViewModel
    @Binding var selectedPlace: ExplorePlace?
    @Binding var showAllNearby: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                switch vm.nearbyState {
                case .loaded(let places):
                    List {
                        ForEach(places) { place in
                            RealNearbySpotRow(place: place, distanceOrigin: vm.distanceOrigin) {
                                dismiss()
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(300))
                                    selectedPlace = place
                                }
                            }
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                        if places.contains(where: { $0.source == .googlePlaces }) {
                            GoogleMapsAttributionBadge()
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                    }
                    .listStyle(.plain)
                    .raahaScreenBackground()

                case .loading:
                    ProgressView("Loading nearby places…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .raahaScreenBackground()

                case .error(let msg):
                    VStack(spacing: 16) {
                        ErrorBannerView(message: msg) {
                            vm.loadNearby()
                        }
                        Spacer(minLength: 0)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .raahaScreenBackground()

                default:
                    ScrollView {
                        NearbyEmptyRecoveryCard(
                            categoryTitle: vm.activeFilter.title,
                            activeFilter: vm.activeFilter,
                            selectedLocality: vm.selectedLocality,
                            onSelectFilter: { filter in
                                vm.setFilter(filter)
                            },
                            onResetScope: {
                                vm.exploreCentralChennai()
                            },
                            onRetry: { vm.loadNearby() }
                        )
                        .padding()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .raahaScreenBackground()
                }
            }
            .navigationTitle(vm.activeFilter.nearbySectionTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }
}

// MARK: - Skeleton Loader

private struct PlacesSkeletonView: View {
    let count: Int

    var body: some View {
        VStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { _ in
                HStack(spacing: 14) {
                    Circle()
                        .fill(Theme.surfaceElevated)
                        .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 6) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Theme.surfaceElevated)
                            .frame(width: 140, height: 14)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Theme.surfaceElevated.opacity(0.65))
                            .frame(width: 90, height: 12)
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
                .navyCard(radius: 18, gradient: .raahaNavyGlow)
                .shimmer()
            }
        }
    }
}

// MARK: - Outside Chennai Banner

private struct OutsideChennaiBanner: View {
    let exploreAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "location.slash.fill")
                    .font(.raahaTitle2)
                    .foregroundStyle(Theme.danger)

                VStack(alignment: .leading, spacing: 4) {
                    Text("RAAHA is currently available only in Chennai.")
                        .font(.raahaHeadline)
                        .foregroundStyle(Theme.textPrimary)

                    Text("We detected you are outside our service area. Nearby results for your current location are not available.")
                        .font(.raahaCaption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            Button {
                exploreAction()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "safari.fill")
                    Text("Explore Chennai Instead")
                }
                .font(.raahaSubheadlineMedium)
                .foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Capsule().fill(Theme.surfaceElevated))
                .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(16)
        .navyCard(radius: 20, gradient: .raahaNavyGlow)
    }
}

// MARK: - Chennai Locality Selector

private struct ChennaiLocalitySelector: View {
    let selected: ChennaiLocality?
    let onSelect: (ChennaiLocality?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Chennai Localities")
                    .font(.raahaFootnoteSemibold)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if selected != nil {
                    Button("All Chennai") {
                        onSelect(nil)
                    }
                    .font(.raahaCaption)
                    .foregroundStyle(Theme.accentMuted)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        onSelect(nil)
                    } label: {
                        HStack(spacing: 4) {
                            IconPin(size: 12)
                            Text("All Chennai")
                                .font(.raahaFootnoteSemibold)
                        }
                        .foregroundStyle(selected == nil ? Theme.onAccent : Theme.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(
                                    selected == nil
                                    ? AnyShapeStyle(Theme.accent)
                                    : AnyShapeStyle(Theme.surface.opacity(0.84))
                                )
                                .background(.regularMaterial, in: Capsule())
                        )
                        .overlay(
                            Capsule()
                                .stroke(selected == nil ? Theme.onAccent.opacity(0.15) : Theme.border, lineWidth: 1)
                        )
                        .shadow(color: selected == nil ? Theme.accent.opacity(0.28) : Color.clear, radius: 6, x: 0, y: 2)
                    }
                    .buttonStyle(.plain)

                    ForEach(ChennaiServiceArea.shared.approvedLocalities) { locality in
                        let isCurSelected = selected?.name == locality.name
                        Button {
                            onSelect(locality)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: locality.symbol)
                                    .font(.raahaCaption2)
                                Text(locality.name)
                                    .font(.raahaFootnoteSemibold)
                            }
                            .foregroundStyle(isCurSelected ? Theme.onAccent : Theme.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(
                                        isCurSelected
                                        ? AnyShapeStyle(Theme.accent)
                                        : AnyShapeStyle(Theme.surface.opacity(0.84))
                                    )
                                    .background(.regularMaterial, in: Capsule())
                            )
                            .overlay(
                                Capsule()
                                    .stroke(isCurSelected ? Theme.onAccent.opacity(0.15) : Theme.border, lineWidth: 1)
                            )
                            .shadow(color: isCurSelected ? Theme.accent.opacity(0.28) : Color.clear, radius: 6, x: 0, y: 2)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}

// MARK: - Chennai Empty Results View

private struct ChennaiEmptyResultsView: View {
    let query: String
    let suggestions: [String]
    let onSelectSuggestion: (String) -> Void

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 8) {
                IconPin(size: 44)
                    .foregroundStyle(Theme.danger)

                Text("No places found in Chennai")
                    .font(.raahaHeadline)
                    .foregroundStyle(Theme.textPrimary)

                if !query.isEmpty {
                    Text("No results for \"\(query)\" inside the approved Chennai service boundary.")
                        .font(.raahaCaption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                }

                Text("RAAHA is currently available only in Chennai, Tamil Nadu.")
                    .font(.raahaCaption2)
                    .foregroundStyle(Theme.textSecondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Popular Chennai categories:")
                    .font(.raahaFootnoteSemibold)
                    .foregroundStyle(Theme.textSecondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestions, id: \.self) { suggestion in
                            Button {
                                onSelectSuggestion(suggestion)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "sparkle")
                                        .font(.raahaCaption2)
                                    Text(suggestion)
                                        .font(.raahaFootnoteSemibold)
                                }
                                .foregroundStyle(Theme.textPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(Theme.surfaceElevated))
                                .overlay(Capsule().stroke(Theme.border, lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .lightCard(radius: 20)
    }
}

// MARK: - Nearby Empty Recovery Card

private struct NearbyEmptyRecoveryCard: View {
    let categoryTitle: String
    let activeFilter: ExploreFilter
    let selectedLocality: ChennaiLocality?
    let onSelectFilter: (ExploreFilter) -> Void
    let onResetScope: () -> Void
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            CategoryEmptyState(categoryTitle: categoryTitle)

            VStack(spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ExploreFilter.allCases.filter { $0 != activeFilter }) { filter in
                            Button {
                                onSelectFilter(filter)
                            } label: {
                                Label(filter.title, systemImage: filter.symbol)
                                    .font(.raahaFootnoteSemibold)
                                    .foregroundStyle(Theme.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(Theme.surfaceElevated))
                                    .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 2)
                }

                HStack(spacing: 10) {
                    Button {
                        onRetry()
                    } label: {
                        Label("Retry Nearby", systemImage: "arrow.clockwise")
                            .font(.raahaFootnoteSemibold)
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(Theme.accent))
                    }
                    .buttonStyle(.plain)

                    if activeFilter != .all || selectedLocality != nil {
                        Button("Show All Chennai", action: onResetScope)
                            .font(.raahaFootnoteSemibold)
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(Theme.surfaceElevated))
                            .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

// MARK: - Error Banner

private struct ErrorBannerView: View {
    let message: String
    var symbol: String = "wifi.slash"
    var tint: Color = Theme.danger
    let retry: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(message)
                    .font(.raahaFootnote)
                    .foregroundStyle(Theme.textPrimary)
            }
            Spacer()
            if let retry {
                Button("Retry", action: retry)
                    .font(.raahaFootnoteSemibold)
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(14)
        .navyCard(radius: 18)
    }
}

// MARK: - Location Denied Banner

private struct LocationDeniedBanner: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "location.slash.fill")
                .foregroundStyle(Theme.danger)
            VStack(alignment: .leading, spacing: 2) {
                Text("Location access denied")
                    .font(.raahaFootnoteSemibold)
                    .foregroundStyle(Theme.textPrimary)
                Text("Showing Chennai results. Enable in Settings.")
                    .font(.raahaCaption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button {
                if let url = URL(string: "app-settings:") {
                    openURL(url)
                }
            } label: {
                Text("Settings")
                    .font(.raahaFootnoteSemibold)
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(14)
        .navyCard(radius: 18)
    }
}

// MARK: - Shimmer modifier

struct ShimmerModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
        if ExploreMotionPolicy.shouldAnimateShimmer(reduceMotion: reduceMotion) {
            content
                .overlay(
                    LinearGradient(
                        gradient: Gradient(colors: [
                            Theme.surface.opacity(0),
                            Theme.surface.opacity(0.35),
                            Theme.surface.opacity(0)
                        ]),
                        startPoint: UnitPoint(x: phase - 0.3, y: 0),
                        endPoint: UnitPoint(x: phase, y: 0)
                    )
                    .animation(.linear(duration: 1.2).repeatForever(autoreverses: false), value: phase)
                )
                .onAppear { phase = 1.3 }
                .clipped()
        } else {
            content
        }
    }
}

extension View {
    func shimmer() -> some View { modifier(ShimmerModifier()) }
}

// MARK: - CompactPillStyle (preserved)

private struct CompactPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.raahaHeadline)
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Capsule().fill(Theme.accent))
            .overlay(Capsule().stroke(Theme.onAccent.opacity(0.15), lineWidth: 1))
            .shadow(color: Theme.accent.opacity(0.28), radius: 6, x: 0, y: 2)
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

// MARK: - Plan Ahead

private struct PlanAheadCard: View {
    @Environment(AppRouter.self) private var router
    @State private var showDateSheet = false
    @State private var showTimeSheet = false

    var body: some View {
        @Bindable var router = router
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Plan Ahead")
                    .font(.raahaTitle2)
                    .foregroundStyle(Theme.textPrimary)
                Text("Check travel conditions for your future trip.")
                    .font(.raahaSubheadline)
                    .foregroundStyle(Theme.textSecondary)
            }

            PlanFieldRow(asset: "icon_pin", label: "Destination") {
                Menu {
                    ForEach(TripPlan.destinations, id: \.self) { name in
                        Button(name) { router.plan.destination = name }
                    }
                } label: {
                    PlanFieldValue(text: router.plan.destination)
                }
            }

            PlanFieldRow(symbol: "calendar", label: "Date") {
                Button { showDateSheet = true } label: {
                    PlanFieldValue(text: router.plan.dateText)
                }
            }

            PlanFieldRow(symbol: "clock", label: "Time") {
                Button { showTimeSheet = true } label: {
                    PlanFieldValue(text: router.plan.timeText)
                }
            }

            Button("Check") { router.push(.tripPreview) }
                .buttonStyle(.pillLight)
                .padding(.top, 14)
        }
        .padding(18)
        .navyCard(radius: 30, gradient: .raahaHero)
        .sheet(isPresented: $showDateSheet) {
            PickerSheet(title: "Date") {
                DatePicker("Date", selection: $router.plan.date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(Theme.accent)
                    .foregroundStyle(Theme.textPrimary)
            }
        }
        .sheet(isPresented: $showTimeSheet) {
            PickerSheet(title: "Time") {
                DatePicker("Time", selection: $router.plan.date, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .tint(Theme.accent)
                    .foregroundStyle(Theme.textPrimary)
            }
        }
    }
}

private struct PlanFieldRow<Field: View>: View {
    var symbol: String? = nil
    var asset: String? = nil
    let label: String
    @ViewBuilder var field: Field

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if let asset {
                    Image(asset)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 18, height: 18)
                } else if let symbol {
                    Image(systemName: symbol)
                        .font(.raahaSubheadlineMedium)
                }
            }
            .foregroundStyle(Theme.accentMuted)
            .frame(width: 34, height: 34)
            .background(
                Circle()
                    .fill(Theme.surface)
                    .background(.ultraThinMaterial, in: Circle())
            )
            .overlay(Circle().stroke(Theme.border, lineWidth: 1))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                Text(label)
                    .font(.raahaSubheadlineMedium)
                    .foregroundStyle(Theme.textPrimary)
                field
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Theme.surfaceElevated.opacity(0.82))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }
}

private struct PlanFieldValue: View {
    let text: String
    var body: some View {
        HStack {
            Text(text)
                .font(.raahaSubheadline)
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.raahaSubheadlineMedium)
                .foregroundStyle(Theme.accentMuted)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.surface.opacity(0.84))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
        .contentShape(Rectangle())
    }
}

private struct PickerSheet<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack {
                content
                Spacer(minLength: 0)
            }
            .padding()
            .raahaScreenBackground()
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
            .tint(Theme.accent)
        }
        .presentationDetents([.medium])
    }
}

#Preview("Explore - Light") {
    ExploreView()
        .environment(AppDependencies.preview())
        .environment(AppRouter())
        .environment(AdImpressionTracker.shared)
        .preferredColorScheme(.light)
}

#Preview("Explore - Dark") {
    ExploreView()
        .environment(AppDependencies.preview())
        .environment(AppRouter())
        .environment(AdImpressionTracker.shared)
        .preferredColorScheme(.dark)
}
