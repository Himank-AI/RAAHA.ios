import SwiftUI

// MARK: - Root Explore View

struct ExploreView: View {
    enum Segment { case places, planAhead }

    @Environment(AppRouter.self) private var router
    @State private var vm = ExploreViewModel()

    @State private var segment: Segment = .places
    @State private var selectedPlace: ExplorePlace?
    @State private var selectedEvent: EventModel?
    @State private var showAllNearby = false

    var body: some View {
        @Bindable var vm = vm
        VStack(spacing: 0) {
            header

            Group {
                switch segment {
                case .places:
                    PlacesContent(
                        vm: vm,
                        selectedPlace: $selectedPlace,
                        showAllNearby: $showAllNearby
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .scrollDismissesKeyboard(.interactively)

                case .planAhead:
                    PlanAheadCard()
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .raahaScreenBackground()
        .navyHeaderChrome()
        .onAppear {
            vm.onAppear()
            if router.shouldOpenPlanAhead {
                segment = .planAhead
                router.shouldOpenPlanAhead = false
            }
        }
        .onChange(of: router.shouldOpenPlanAhead) { _, shouldOpen in
            guard shouldOpen else { return }
            segment = .planAhead
            router.shouldOpenPlanAhead = false
        }
        .onChange(of: vm.query) { _, newValue in vm.onQueryChange(newValue) }
        .onChange(of: vm.activeFilter) { _, filter in
            router.lastExploreFilter = filter == .all ? nil : filter
        }
        .task(id: router.exploreRequest?.token) {
            guard router.exploreRequest != nil else { return }
            try? await Task.sleep(nanoseconds: 80_000_000)
            openPendingExplorePlace()
        }
        .navigationDestination(item: $selectedPlace) { place in
            PlaceDetailView(place: place)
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

    private func openPendingExplorePlace() {
        guard let request = router.exploreRequest else { return }
        router.exploreRequest = nil
        segment = .places
        if vm.activeFilter != request.filter {
            vm.setFilter(request.filter)
        }
        guard let placeID = request.placeID,
              let place = ExploreMockData.allPlaces.first(where: { $0.id == placeID })
        else { return }
        selectedPlace = place
    }

    // MARK: Header

    private var header: some View {
        NavyHeader {
            VStack(alignment: .leading, spacing: 14) {
                Text("Explore")
                    .font(.raahaTitle)
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)

                HStack(spacing: 12) {
                    segmentButton("Places", asset: "icon_pin", value: .places)
                    segmentButton("Plan Ahead", symbol: "calendar", value: .planAhead)
                }

                searchField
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
            withAnimation(.snappy(duration: 0.25)) { segment = value }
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

    private var searchField: some View {
        HStack(spacing: 10) {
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
                    withAnimation { vm.clearSearch() }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.textSecondary)
                }
                .transition(.scale.combined(with: .opacity))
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
    @Binding var selectedPlace: ExplorePlace?
    @Binding var showAllNearby: Bool
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // ── Category filters ──
            categoryFilterChips

            // ── Search results (active search) ──
            if vm.isSearchActive {
                ScrollView(.vertical, showsIndicators: false) {
                    searchResults
                }
            } else {
                // ── Nearby spots ──
                SectionHeader(title: vm.activeFilter.nearbySectionTitle, action: "See all") {
                    showAllNearby = true
                }

                nearbySection
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
                        withAnimation(.snappy(duration: 0.22)) {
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
            NearbyPlaceCardSkeletonCarousel()

        case .loaded(let places):
            GeometryReader { geo in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(places.prefix(5)) { place in
                            NearbyPlaceFeatureCard(place: place) {
                                if place.isValidChennaiLocation {
                                    router.planJourney(from: "Current Location", to: place.name)
                                } else {
                                    vm.outsideBoundaryAlertMessage = "\(place.name) is outside the Chennai service area."
                                }
                            } onOpenDetails: {
                                if place.isValidChennaiLocation {
                                    selectedPlace = place
                                } else {
                                    vm.outsideBoundaryAlertMessage = "\(place.name) is outside the Chennai service area."
                                }
                            }
                            .frame(width: geo.size.width * 0.94, height: geo.size.height)
                            .id(place.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollClipDisabled()
                // Recreate the carousel when the category changes so horizontal
                // offset always starts on the first card.
                .id(vm.activeFilter)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .empty:
            CategoryEmptyState(categoryTitle: vm.activeFilter.title)

        case .error(let msg):
            ErrorBannerView(message: msg) { vm.loadNearby() }

        case .idle:
            EmptyView()
        }
    }

    // MARK: Search results

    @ViewBuilder
    private var searchResults: some View {
        // Autocomplete suggestions
        if !vm.autocompleteSuggestions.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Chennai Suggestions")
                    .font(.raahaCaption)
                    .foregroundStyle(Theme.textSecondary)

                ForEach(vm.autocompleteSuggestions.prefix(4), id: \.self) { suggestion in
                    Button {
                        vm.selectSuggestion(suggestion) { place in
                            selectedPlace = place
                        }
                    } label: {
                        HStack(spacing: 10) {
                            IconPin(size: 18)
                                .foregroundStyle(Theme.accentMuted)
                            Text(suggestion)
                                .font(.raahaSubheadlineMedium)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Image(systemName: "arrow.up.left")
                                .font(.raahaCaption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceElevated))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 6)
        }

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
                    RealNearbySpotRow(place: place) {
                        if place.isValidChennaiLocation {
                            selectedPlace = place
                        } else {
                            vm.outsideBoundaryAlertMessage = "\(place.name) is outside the Chennai service area."
                        }
                    }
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
            ErrorBannerView(message: msg) { vm.submitSearch(vm.query) }

        case .idle:
            EmptyView()
        }
    }
}

// MARK: - Nearby feature card (horizontal, event-card style)

private struct NearbyPlaceFeatureCard: View {
    let place: ExplorePlace
    let onGetBreakdown: () -> Void
    let onOpenDetails: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onOpenDetails) {
                GeometryReader { geo in
                    ZStack(alignment: .bottomLeading) {
                        PlaceImageView(
                            place: place,
                            style: .custom(width: nil, height: geo.size.height, cornerRadius: 0)
                        )
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()

                        LinearGradient(
                            colors: [Color.clear, Theme.shadowTint.opacity(0.42)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                        .allowsHitTesting(false)

                        Text(place.category.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Theme.surfaceElevated.opacity(0.92)))
                            .overlay(Capsule().stroke(Theme.border, lineWidth: 0.8))
                            .padding(12)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .layoutPriority(1)
            .accessibilityLabel("\(place.name) details")

            VStack(alignment: .leading, spacing: 10) {
                Text(place.name)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)

                VStack(alignment: .leading, spacing: 8) {
                    if let rating = place.ratingText {
                        placeFact(
                            symbol: "star.fill",
                            title: "Rating",
                            value: place.reviewCount.map { "\(rating) · \($0) reviews" } ?? rating
                        )
                    }

                    if let dist = place.distanceText {
                        placeFact(symbol: "figure.walk", title: "Distance", value: dist)
                    }

                    placeFact(
                        symbol: "icon_pin",
                        title: "Address",
                        value: place.displayAddress.isEmpty ? place.locality : place.displayAddress,
                        usesAsset: true
                    )
                }

                Button(action: onGetBreakdown) {
                    HStack(spacing: 6) {
                        Text("Get Breakdown")
                        Image(systemName: "arrow.right")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.surfaceElevated))
                    .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                }
                .buttonStyle(TactileButtonStyle())
                .accessibilityLabel("Get Breakdown to \(place.name)")
                .accessibilityHint("Plans a journey to this place and shows Fastest, Cheapest, and Comfort options")
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
        .shadow(color: Theme.shadowTint.opacity(0.08), radius: 12, y: 6)
        .accessibilityElement(children: .contain)
    }

    private func placeFact(symbol: String, title: String, value: String, usesAsset: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Group {
                if usesAsset {
                    IconPin(size: 15)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .semibold))
                }
            }
            .foregroundStyle(Theme.accentMuted)
            .frame(width: 20)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text(value)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Real Nearby Spot Row (list / sheet)

private struct RealNearbySpotRow: View {
    let place: ExplorePlace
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
                        if let dist = place.distanceText {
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
                    List(places) { place in
                        RealNearbySpotRow(place: place) {
                            dismiss()
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(300))
                                selectedPlace = place
                            }
                        }
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                    .listStyle(.plain)
                    .raahaScreenBackground()

                case .loading:
                    ProgressView("Loading nearby places…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .raahaScreenBackground()

                default:
                    ChennaiEmptyResultsView(
                        query: "Nearby",
                        suggestions: ChennaiServiceArea.shared.emptySearchSuggestions
                    ) { suggestion in
                        dismiss()
                        vm.query = suggestion
                        vm.submitSearch(suggestion)
                    }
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

private struct NearbyPlaceCardSkeletonCarousel: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(Theme.surfaceElevated)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .shimmer()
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

// MARK: - Error Banner

private struct ErrorBannerView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "wifi.slash")
                .foregroundStyle(Theme.danger)
            VStack(alignment: .leading, spacing: 2) {
                Text(message)
                    .font(.raahaFootnote)
                    .foregroundStyle(Theme.textPrimary)
            }
            Spacer()
            Button("Retry", action: retry)
                .font(.raahaFootnoteSemibold)
                .foregroundStyle(Theme.accent)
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
    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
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
    @State private var showSourceSheet = false
    @State private var showDestinationSheet = false
    @State private var showDateSheet = false
    @State private var showTimeSheet = false

    var body: some View {
        @Bindable var router = router
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Plan Ahead")
                    .font(.raahaTitle2)
                    .foregroundStyle(Theme.textPrimary)
                Text("Check travel conditions for your future trip.")
                    .font(.raahaSubheadline)
                    .foregroundStyle(Theme.textSecondary)
            }

            PlanFieldRow(symbol: "location.fill", label: "Source", compact: true) {
                Button { showSourceSheet = true } label: {
                    PlanFieldValue(text: router.plan.source)
                }
            }

            PlanFieldRow(asset: "icon_pin", label: "Destination", compact: true) {
                Button { showDestinationSheet = true } label: {
                    PlanFieldValue(text: router.plan.destination)
                }
            }

            PlanFieldRow(symbol: "calendar", label: "Date", compact: true) {
                Button { showDateSheet = true } label: {
                    PlanFieldValue(text: router.plan.dateText)
                }
            }

            PlanFieldRow(symbol: "clock", label: "Time", compact: true) {
                Button { showTimeSheet = true } label: {
                    PlanFieldValue(text: router.plan.timeText)
                }
            }

            Spacer(minLength: 0)

            Button("Check") {
                router.journeyFrom = router.plan.source
                router.journeyTo = router.plan.destination
                router.push(.tripPreview)
            }
            .buttonStyle(.pillLight)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .navyCard(radius: 30, gradient: .raahaHero)
        .sheet(isPresented: $showSourceSheet) {
            LocationPickerSheet(
                title: "Choose Origin",
                prompt: "Search locality or station…",
                current: router.plan.source,
                suggestions: LocationSuggestions.origins
            ) { chosen in
                router.plan.source = chosen
            }
        }
        .sheet(isPresented: $showDestinationSheet) {
            LocationPickerSheet(
                title: "Choose Destination",
                prompt: "Search Chennai destination…",
                current: router.plan.destination,
                suggestions: LocationSuggestions.destinations
            ) { chosen in
                router.plan.destination = chosen
            }
        }
        .sheet(isPresented: $showDateSheet) {
            PickerSheet(title: "Date") {
                DatePicker(
                    "Date",
                    selection: $router.plan.date,
                    in: TripPlan.selectableDateRange,
                    displayedComponents: .date
                )
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(Theme.accent)
                    .foregroundStyle(Theme.textPrimary)
                    .onAppear {
                        router.plan.date = TripPlan.clampedToSelectableRange(router.plan.date)
                    }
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
        .onAppear {
            router.plan.date = TripPlan.clampedToSelectableRange(router.plan.date)
        }
    }
}

private struct PlanFieldRow<Field: View>: View {
    var symbol: String? = nil
    var asset: String? = nil
    let label: String
    var compact: Bool = false
    @ViewBuilder var field: Field

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Group {
                if let asset {
                    Image(asset)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: compact ? 16 : 18, height: compact ? 16 : 18)
                } else if let symbol {
                    Image(systemName: symbol)
                        .font(compact ? .raahaFootnoteSemibold : .raahaSubheadlineMedium)
                }
            }
            .foregroundStyle(Theme.accentMuted)
            .frame(width: compact ? 30 : 34, height: compact ? 30 : 34)
            .background(
                Circle()
                    .fill(Theme.surface)
                    .background(.ultraThinMaterial, in: Circle())
            )
            .overlay(Circle().stroke(Theme.border, lineWidth: 1))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: compact ? 4 : 8) {
                Text(label)
                    .font(compact ? .raahaFootnoteSemibold : .raahaSubheadlineMedium)
                    .foregroundStyle(Theme.textPrimary)
                field
            }
        }
        .padding(compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: compact ? 18 : 24, style: .continuous)
                .fill(Theme.surfaceElevated.opacity(0.82))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 18 : 24, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: compact ? 18 : 24, style: .continuous)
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
        .environment(AppRouter())
        .environment(AdImpressionTracker.shared)
        .preferredColorScheme(.light)
}

#Preview("Explore - Dark") {
    ExploreView()
        .environment(AppRouter())
        .environment(AdImpressionTracker.shared)
        .preferredColorScheme(.dark)
}
