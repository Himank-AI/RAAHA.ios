import SwiftUI
import CoreLocation

// MARK: - HomeView

/// Creative, premium, interactive Home screen for RAAHA Chennai multimodal journey planner.
struct HomeView: View {
    @Environment(AppRouter.self) private var router
    @Environment(LaunchTransitionManager.self) private var launch
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var from: String = "Current Location"
    @State private var to: String   = "Phoenix Mall, Velachery"
    @State private var fromCoordinate: CLLocationCoordinate2D?
    @State private var toCoordinate: CLLocationCoordinate2D?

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
                current: from,
                suggestions: LocationSuggestions.origins,
                onSelect: { chosen in
                    from = chosen
                    if chosen != "Current Location" {
                        fromCoordinate = nil
                    }
                },
                onCurrentLocation: { [locationService = dependencies.locationService] in
                    await handleCurrentLocationSelection(locationService: locationService) { coordinate in
                        fromCoordinate = coordinate
                    }
                }
            )
        }
        // Destination picker sheet
        .sheet(isPresented: $editingTo) {
            LocationPickerSheet(
                title: "Choose Destination",
                prompt: "Search Chennai destination…",
                current: to,
                suggestions: LocationSuggestions.destinations,
                onSelect: { chosen in
                    to = chosen
                    if chosen != "Current Location" {
                        toCoordinate = nil
                    }
                }
            )
        }
        .onAppear { launch.revealContent() }
        .onChange(of: launch.handoffStarted) { _, _ in
            launch.revealContent()
        }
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
                        fieldRow(label: "FROM", value: from)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("From: \(from). Tap to change origin.")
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
                            let temp = from
                            from = to
                            to = temp
                            let tempCoord = fromCoordinate
                            fromCoordinate = toCoordinate
                            toCoordinate = tempCoord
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
                        fieldRow(label: "TO", value: to)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("To: \(to). Tap to change destination.")
                }
            }

            // Start Journey Call-To-Action Button
            Button {
                router.planJourney(
                    from: from,
                    to: to,
                    fromCoordinate: fromCoordinate,
                    toCoordinate: toCoordinate
                )
            } label: {
                Text("Find Best Routes")
                    .font(.raahaHeadline)
            }
            .buttonStyle(.pillLight)
            .sensoryFeedback(.impact(weight: .medium), trigger: from)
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

    private func fieldRow(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.raahaCaption2)
                .foregroundStyle(Theme.textSecondary)

            HStack {
                Text(value)
                    .font(.raahaSubheadlineMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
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

    // MARK: - Current Location Handler

    private func handleCurrentLocationSelection(
        locationService: LocationProviding,
        onCoordinateResolved: @escaping (CLLocationCoordinate2D) -> Void
    ) async {
        do {
            let location = try await locationService.requestCurrentLocation()
            onCoordinateResolved(location.coordinate)
        } catch AppError.locationDenied {
            // LocationDeniedBanner will be shown in ExploreView; here we just don't set coordinate
            // The string "Current Location" stays as the label
        } catch AppError.locationUnavailable {
            // Could show an error banner; for now, fail silently and keep string label
        } catch {
            // Unexpected error; fail silently
        }
    }
}

// MARK: - LocationPickerSheet

struct LocationPickerSheet: View {
    let title: String
    let prompt: String
    let current: String
    let suggestions: [String]
    let onSelect: (String) -> Void
    var onCurrentLocation: (() async -> Void)? = nil

    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var filtered: [String] {
        if query.isEmpty { return suggestions }
        return suggestions.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Search bar
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Theme.accentMuted)

                    TextField("", text: $query,
                              prompt: Text(prompt).foregroundStyle(Theme.textSecondary.opacity(0.75)))
                        .font(.raahaBody)
                        .foregroundStyle(Theme.textPrimary)
                        .submitLabel(.search)
                        .onSubmit {
                            if !query.isEmpty {
                                commit(query)
                            }
                        }

                    if !query.isEmpty {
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

                // Current location shortcut
                Button {
                    Task {
                        await onCurrentLocation?()
                        commit("Current Location")
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "location.fill")
                            .font(.raahaHeadline)
                            .foregroundStyle(Theme.accentMuted)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Use Current Location")
                                .font(.raahaHeadline)
                                .foregroundStyle(Theme.textPrimary)
                            Text("Chennai Metropolitan Area")
                                .font(.raahaCaption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.plain)

                HairlineDivider()
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)

                // Suggestions List
                List(filtered, id: \.self) { place in
                    Button {
                        commit(place)
                    } label: {
                        HStack(spacing: 12) {
                            IconPin(size: 18)
                                .foregroundStyle(Theme.accentMuted)
                            Text(place)
                                .font(.raahaSubheadlineMedium)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            if place == current {
                                Image(systemName: "checkmark")
                                    .font(.raahaCaption)
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear)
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
        }
    }

    private func commit(_ value: String) {
        onSelect(value)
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
        "Velachery"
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
