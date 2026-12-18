import MapKit
import SwiftUI

// MARK: - HomeView

/// Creative, premium, interactive Home screen for RAAHA Chennai multimodal journey planner.
struct HomeView: View {
    @Environment(AppRouter.self) private var router
    @Environment(LaunchTransitionManager.self) private var launch
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var deviceLocation = DeviceLocation()
    @State private var origin = JourneyPlace.unresolvedHere
    @State private var destination = JourneyPlace.phoenixMall

    // Sheet states
    @State private var editingFrom = false
    @State private var editingTo   = false

    // Swap rotation state
    @State private var swapRotation: Double = 0

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(spacing: 18) {
                    plannerCard
                        .opacity(launch.homeReveal)
                        .offset(y: (1 - launch.homeReveal) * 36)
                        .animation(reduceMotion ? nil : .spring(response: 0.58, dampingFraction: 0.86), value: launch.homeReveal)
                    smartRouteCard
                        .opacity(launch.smartReveal)
                        .offset(y: (1 - launch.smartReveal) * 52)
                        .animation(reduceMotion ? nil : .spring(response: 0.64, dampingFraction: 0.74).delay(0.08), value: launch.smartReveal)
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)
            }
            .contentMargins(.bottom, 20, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
        }
        .raahaScreenBackground()
        .lightHeaderChrome()
        // Origin picker sheet
        .sheet(isPresented: $editingFrom) {
            LocationPickerSheet(
                title: "Choose Origin",
                prompt: "Search locality or station…",
                current: origin,
                suggestions: LocationSuggestions.origins,
                deviceLocation: deviceLocation
            ) { chosen in
                origin = chosen
            }
        }
        // Destination picker sheet
        .sheet(isPresented: $editingTo) {
            LocationPickerSheet(
                title: "Choose Destination",
                prompt: "Search Chennai destination…",
                current: destination,
                suggestions: LocationSuggestions.destinations,
                deviceLocation: deviceLocation
            ) { chosen in
                destination = chosen
            }
        }
        .onAppear { launch.revealContent() }
        .onChange(of: launch.handoffStarted) { _, _ in
            launch.revealContent()
        }
        .task {
            await loadPlaces()
        }
        .onChange(of: deviceLocation.resolved) { _, place in
            applyGPS(place)
        }
        .onChange(of: deviceLocation.isLocating) { _, locating in
            if locating {
                if origin.isCurrentLocation, origin.coordinate == nil {
                    origin = .locating
                }
                if destination.isCurrentLocation, destination.coordinate == nil {
                    destination = .locating
                }
            } else if deviceLocation.resolved == nil {
                if origin.title == JourneyPlace.locating.title {
                    origin = .unresolvedHere
                }
                if destination.title == JourneyPlace.locating.title {
                    destination = .unresolvedHere
                }
            }
        }
        .onChange(of: origin.title) { _, title in
            if title != JourneyPlace.locating.title {
                router.journeyFrom = title
            }
        }
        .onChange(of: destination.title) { _, title in
            if title != JourneyPlace.locating.title {
                router.journeyTo = title
            }
        }
    }

    /// Asks the device for a GPS fix and resolves the default destination through MapKit.
    private func loadPlaces() async {
        deviceLocation.start()
        let seed = JourneyPlace.phoenixMall.title
        guard destination.title == seed, destination.coordinate == nil else { return }
        guard let place = await PlaceLookup.search(naturalLanguage: seed, near: deviceLocation.coordinate) else { return }
        guard destination.title == seed, destination.coordinate == nil else { return }
        destination = place
    }

    private func applyGPS(_ place: JourneyPlace?) {
        guard let place else { return }
        if let coordinate = place.coordinate,
           !ChennaiServiceArea.shared.contains(coordinate: coordinate) {
            return
        }
        if origin.isCurrentLocation {
            origin = place
        }
        if destination.isCurrentLocation {
            destination = place
        }
    }

    private var fromTitle: String {
        origin.title == JourneyPlace.locating.title ? JourneyPlace.locating.title : origin.title
    }

    private var toTitle: String {
        destination.title == JourneyPlace.locating.title ? JourneyPlace.locating.title : destination.title
    }

    // MARK: - Dynamic Greeting Header

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(greeting), Akshaya")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)

            Text("Where to in\nChennai?")
                .font(.system(size: 48, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(1)
                .fixedSize(horizontal: false, vertical: true)

            Text("Plan your journey across Chennai with all modes, in one place.")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 260, alignment: .leading)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .padding(.top, 8)
        .opacity(launch.homeReveal)
        .offset(y: (1 - launch.homeReveal) * 12)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.55), value: launch.homeReveal)
        .background(alignment: .topTrailing) {
            headerGlow
                .opacity(launch.homeReveal)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.7), value: launch.homeReveal)
                .ignoresSafeArea(edges: .top)
        }
    }

    private var headerGlow: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [
                        Theme.accentMuted.opacity(0.25),
                        Theme.surfaceElevated.opacity(0.22),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 10,
                    endRadius: 140
                )
            )
            .frame(width: 260, height: 260)
            .offset(x: 60, y: -50)
            .blur(radius: 36)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: - Journey Planner Card

    private var plannerCard: some View {
        VStack(spacing: 16) {
            VStack(spacing: 0) {
                // FROM row
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Theme.surfaceElevated)
                            .frame(width: 38, height: 38)
                            .overlay(Circle().stroke(Theme.border, lineWidth: 1))
                        Image(systemName: "location.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.accentMuted)
                    }

                    Button {
                        editingFrom = true
                    } label: {
                        fieldRow(label: "FROM", value: fromTitle, locating: origin.isCurrentLocation && deviceLocation.isLocating)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("From: \(fromTitle). Tap to change origin.")
                }

                // Middle connector & swap button
                HStack(spacing: 14) {
                    VStack(spacing: 3) {
                        ForEach(0..<4, id: \.self) { _ in
                            Circle()
                                .fill(Theme.textSecondary.opacity(0.45))
                                .frame(width: 3, height: 3)
                        }
                    }
                    .frame(width: 38)

                    Rectangle()
                        .fill(Theme.border)
                        .frame(height: 1)

                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.72)) {
                            if !reduceMotion { swapRotation += 180 }
                            let temp = origin
                            origin = destination
                            destination = temp
                        }
                    } label: {
                        SwapLocationButton(rotation: swapRotation)
                    }
                    .buttonStyle(SwapLocationButtonStyle())
                    .sensoryFeedback(.impact(weight: .light), trigger: swapRotation)
                    .accessibilityLabel("Swap origin and destination")
                }
                .frame(height: 38)
                .padding(.vertical, 2)

                // TO row
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Theme.surfaceElevated)
                            .frame(width: 38, height: 38)
                            .overlay(Circle().stroke(Theme.border, lineWidth: 1))
                        Image("icon_pin")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 15, height: 15)
                            .foregroundStyle(Theme.accentMuted)
                    }

                    Button {
                        editingTo = true
                    } label: {
                        fieldRow(label: "TO", value: toTitle, locating: destination.isCurrentLocation && deviceLocation.isLocating)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("To: \(toTitle). Tap to change destination.")
                }
            }

            // Start Journey Call-To-Action Button
            Button {
                router.planJourney(
                    from: origin.title == JourneyPlace.locating.title ? JourneyPlace.unresolvedHere.title : origin.title,
                    to: destination.title == JourneyPlace.locating.title ? JourneyPlace.unresolvedHere.title : destination.title,
                    fromCoordinate: origin.coordinate,
                    toCoordinate: destination.coordinate
                )
            } label: {
                Text("Find Best Routes")
                    .font(.raahaHeadline)
            }
            .buttonStyle(.pillLight)
            .sensoryFeedback(.impact(weight: .medium), trigger: origin.title)
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Theme.surface.opacity(0.84))
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Theme.border, lineWidth: 1.2)
        )
        .shadow(color: Theme.shadowTint.opacity(0.10), radius: 18, x: 0, y: 8)
    }

    private func fieldRow(label: String, value: String, locating: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.raahaCaption2)
                .foregroundStyle(Theme.textSecondary)

            HStack {
                Text(value)
                    .font(.raahaSubheadlineMedium)
                    .foregroundStyle(locating ? Theme.textSecondary : Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if locating {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer(minLength: 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    // MARK: - Smart Planner Banner

    private var smartRouteCard: some View {
        SmartRoutePlannerCard()
    }
}

// MARK: - LocationPickerSheet

struct LocationPickerSheet: View {
    let title: String
    let prompt: String
    let current: JourneyPlace
    let suggestions: [String]
    let deviceLocation: DeviceLocation
    let onSelect: (JourneyPlace) -> Void

    @State private var query = ""
    @State private var completer = ChennaiPlaceCompleter()
    @State private var isResolving = false
    @State private var awaitingGPS = false
    @State private var message: String?
    @Environment(\.dismiss) private var dismiss

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredSuggestions: [String] {
        let places = suggestions.filter { $0.localizedCaseInsensitiveCompare("Current Location") != .orderedSame }
        if trimmedQuery.isEmpty { return places }
        return places.filter { $0.localizedCaseInsensitiveContains(trimmedQuery) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Theme.accentMuted)

                    TextField("", text: $query,
                              prompt: Text(prompt).foregroundStyle(Theme.textSecondary.opacity(0.75)))
                        .font(.raahaBody)
                        .foregroundStyle(Theme.textPrimary)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit {
                            guard !trimmedQuery.isEmpty else { return }
                            Task { await resolveQuery(trimmedQuery) }
                        }

                    if isResolving {
                        ProgressView()
                            .controlSize(.small)
                    } else if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.surface.opacity(0.82))
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.border, lineWidth: 1)
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Button {
                    useCurrentLocation()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "location.fill")
                            .font(.raahaHeadline)
                            .foregroundStyle(Theme.accentMuted)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Use Current Location")
                                .font(.raahaHeadline)
                                .foregroundStyle(Theme.textPrimary)
                            Text(currentLocationSubtitle)
                                .font(.raahaCaption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        if awaitingGPS || deviceLocation.isLocating {
                            ProgressView()
                                .controlSize(.small)
                        } else if current.isCurrentLocation {
                            Image(systemName: "checkmark")
                                .font(.raahaCaption)
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.plain)

                if let message {
                    Text(message)
                        .font(.raahaCaption)
                        .foregroundStyle(Theme.danger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                }

                HairlineDivider()
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)

                List {
                    if trimmedQuery.count >= 2, !completer.results.isEmpty {
                        ForEach(Array(completer.results.enumerated()), id: \.offset) { _, completion in
                            Button {
                                Task { await resolve(completion) }
                            } label: {
                                suggestionRow(
                                    title: completion.title,
                                    subtitle: completion.subtitle,
                                    selected: completion.title == current.title
                                )
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(Color.clear)
                        }
                    } else {
                        ForEach(filteredSuggestions, id: \.self) { place in
                            Button {
                                Task { await resolveQuery(place) }
                            } label: {
                                suggestionRow(
                                    title: place,
                                    subtitle: "Chennai",
                                    selected: place == current.title
                                )
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(Color.clear)
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .raahaScreenBackground()
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Theme.accentMuted)
                }
            }
            .onAppear {
                completer.update(query: query, near: deviceLocation.coordinate)
            }
            .onChange(of: query) { _, newValue in
                message = nil
                completer.update(query: newValue, near: deviceLocation.coordinate)
            }
            .onChange(of: deviceLocation.coordinate?.latitude) { _, _ in
                completer.update(query: query, near: deviceLocation.coordinate)
            }
            .onChange(of: deviceLocation.resolved) { _, place in
                guard awaitingGPS, let place else { return }
                awaitingGPS = false
                commit(place)
            }
            .onChange(of: deviceLocation.isOutsideServiceArea) { _, outside in
                guard outside, awaitingGPS else { return }
                awaitingGPS = false
                message = "Your current location is outside Chennai. Search for a place in Chennai."
            }
            .onChange(of: deviceLocation.isDenied) { _, denied in
                guard denied, awaitingGPS else { return }
                awaitingGPS = false
                message = "Location access is off. Turn it on in Settings to use your current location."
            }
            .onChange(of: deviceLocation.isLocating) { _, locating in
                guard awaitingGPS, !locating, deviceLocation.resolved == nil, !deviceLocation.isDenied else { return }
                awaitingGPS = false
                message = "Couldn't find your location. Try again, or search for a place."
            }
        }
    }

    private var currentLocationSubtitle: String {
        if deviceLocation.isDenied {
            return "Location access is off"
        }
        if deviceLocation.isOutsideServiceArea {
            return "Outside Chennai — search for a place"
        }
        if let place = deviceLocation.resolved, place.title != JourneyPlace.unresolvedHere.title {
            return place.title
        }
        if deviceLocation.isLocating || awaitingGPS {
            return "Finding your location…"
        }
        return "Uses GPS, like Maps"
    }

    private func suggestionRow(title: String, subtitle: String, selected: Bool) -> some View {
        HStack(spacing: 12) {
            IconPin(size: 18)
                .foregroundStyle(Theme.accentMuted)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.raahaSubheadlineMedium)
                    .foregroundStyle(Theme.textPrimary)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.raahaCaption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            if selected {
                Image(systemName: "checkmark")
                    .font(.raahaCaption)
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(.vertical, 6)
    }

    private func useCurrentLocation() {
        message = nil
        if deviceLocation.isOutsideServiceArea {
            message = "Your current location is outside Chennai. Search for a place in Chennai."
            return
        }
        if let place = deviceLocation.resolved {
            commit(place)
            return
        }
        awaitingGPS = true
        deviceLocation.start()
    }

    private func resolve(_ completion: MKLocalSearchCompletion) async {
        isResolving = true
        defer { isResolving = false }
        guard let place = await PlaceLookup.resolve(completion) else {
            message = "That place is outside Chennai, or couldn't be found."
            return
        }
        commit(place)
    }

    private func resolveQuery(_ text: String) async {
        if text.localizedCaseInsensitiveCompare("Current Location") == .orderedSame {
            useCurrentLocation()
            return
        }
        isResolving = true
        defer { isResolving = false }
        guard let place = await PlaceLookup.search(naturalLanguage: text, near: deviceLocation.coordinate) else {
            message = "No matching place inside Chennai."
            return
        }
        commit(place)
    }

    private func commit(_ place: JourneyPlace) {
        onSelect(place)
        dismiss()
    }
}

// MARK: - Location Suggestions (Strict Chennai Only)

enum LocationSuggestions {
    static let origins: [String] = [
        "Current Location",
        "Chennai Central",
        "Egmore Railway Station",
        "Chennai Airport",
        "T. Nagar",
        "Alandur Metro Station",
        "Adyar",
        "Guindy",
        "Anna Nagar",
        "Tambaram",
        "Koyambedu CMBT",
            "Velachery",
            "Tondiarpet",
            "Perambur",
            "Ambattur",
            "Avadi",
            "Poonamallee",
            "Porur",
            "Chromepet",
            "Pallavaram",
            "Sholinganallur",
            "Thiruvanmiyur",
            "Mylapore",
            "Royapuram",
            "Madhavaram",
            "Red Hills",
            "Ennore"
    ]

    static let destinations: [String] = [
        "Phoenix Mall, Velachery",
        "Marina Beach",
        "Besant Nagar Beach",
        "Kapaleeshwarar Temple, Mylapore",
        "Chennai Airport",
        "T. Nagar",
        "Anna Nagar",
        "San Thome Basilica",
        "Egmore Museum",
        "Guindy National Park"
    ]
}

private struct SwapLocationButton: View {
    var rotation: Double

    var body: some View {
        ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle().fill(Theme.surfaceElevated.opacity(0.85))
            Circle()
                .stroke(Theme.border, lineWidth: 1)
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accentMuted)
                .rotationEffect(.degrees(rotation))
        }
        .frame(width: 40, height: 40)
        .shadow(color: Theme.shadowTint.opacity(0.10), radius: 6, y: 2)
    }
}

private struct SwapLocationButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.26, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

#Preview("Home - Light") {
    let launch = LaunchTransitionManager()
    launch.homeReveal = 1
    launch.smartReveal = 1
    launch.chromeReveal = 1
    launch.isPresenting = false
    return HomeView()
        .environment(AppRouter())
        .environment(launch)
        .preferredColorScheme(.light)
}

#Preview("Home - Dark") {
    let launch = LaunchTransitionManager()
    launch.homeReveal = 1
    launch.smartReveal = 1
    launch.chromeReveal = 1
    launch.isPresenting = false
    return HomeView()
        .environment(AppRouter())
        .environment(launch)
        .preferredColorScheme(.dark)
}
