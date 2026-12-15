import MapKit
import SwiftUI

struct ProfileView: View {
    // MARK: - State
    @Environment(AppRouter.self) private var router
    @Environment(AdImpressionTracker.self) private var ads
    @Environment(AppearanceController.self) private var appearance
    @State private var selectedCommuteModes: Set<String> = ["Bus"]
    @State private var showLogoutDialog: Bool = false

    // Edit Profile state
    @State private var userName: String = "Akshaya Kumar"
    @State private var userEmail: String = "akshaya.kumar@gmail.com"
    @State private var userPhone: String = "+91 98765 43210"
    @State private var showEditSheet: Bool = false
    @State private var editingField: EditableField = .name
    @State private var editingPlace: SavedPlaceKind?
    @State private var homeLocation = FrequentLocation(
        address: "Chennai Central, Park Town",
        floor: "",
        landmark: "",
        latitude: 13.0827,
        longitude: 80.2755
    )
    @State private var workLocation = FrequentLocation(
        address: "T. Nagar Smart City Complex",
        floor: "",
        landmark: "",
        latitude: 13.0418,
        longitude: 80.2341
    )

    enum EditableField {
        case name, email, phone
        var title: String {
            switch self {
            case .name:  return "Full name"
            case .email: return "Email address"
            case .phone: return "Phone number"
            }
        }
        var symbol: String {
            switch self {
            case .name:  return "person"
            case .email: return "envelope"
            case .phone: return "phone"
            }
        }
        var keyboardType: UIKeyboardType {
            switch self {
            case .name:  return .default
            case .email: return .emailAddress
            case .phone: return .phonePad
            }
        }
    }

    private let commuteModes: [(name: String, symbol: String, customAsset: String?)] = [
        ("Bike", "bicycle", "icon_bike"),
        ("Auto", "car.fill", "icon_auto"),
        ("Cab", "car.fill", nil),
        ("Bus", "bus.fill", nil),
        ("Train", "train.side.front.car", "icon_train"),
        ("Metro", "train.side.front.car", "icon_metro")
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Top card from ExploreView (NavyHeader)
            header

            ScrollView {
                VStack(spacing: 16) {
                    // 1. Personal details
                    editProfileSection

                    // 2. Commute preferences
                    commutePreferencesSection

                    // 3. Frequent locations
                    savedPlacesSection

                    // 4. Transit and support
                    transitSupportSection

                    // Version Footer
                    footerNote
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
            .contentMargins(.bottom, 20, for: .scrollContent)
        }
        .raahaScreenBackground()
        .navyHeaderChrome()
        .confirmationDialog(
            "Log out of RAAHA?",
            isPresented: $showLogoutDialog,
            titleVisibility: .visible
        ) {
            Button("Log Out", role: .destructive) {
                router.logout()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You will need to sign in again to sync your journeys.")
        }
        .sheet(isPresented: $showEditSheet) {
            EditFieldSheet(
                field: editingField,
                userName: $userName,
                userEmail: $userEmail,
                userPhone: $userPhone
            )
            .presentationDetents([.height(260)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
        }
        .sheet(item: $editingPlace) { kind in
            FrequentLocationEditor(
                title: kind.title,
                place: binding(for: kind)
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
        }
    }

    private func binding(for kind: SavedPlaceKind) -> Binding<FrequentLocation> {
        switch kind {
        case .home: return $homeLocation
        case .workplace: return $workLocation
        }
    }

    // MARK: - Header (navy profile header)
    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Profile")
                .font(.raahaTitle)
                .foregroundStyle(ProfilePalette.headerText)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 18) {
                // Avatar with verified badge
                ZStack(alignment: .bottomTrailing) {
                    Circle()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 72, height: 72)
                        .overlay(Circle().stroke(Color.white.opacity(0.55), lineWidth: 2))
                        .overlay(
                            Image(systemName: "person")
                                .font(.system(size: 28, weight: .medium))
                                .foregroundStyle(ProfilePalette.headerText)
                        )

                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 24, height: 24)
                        .overlay(
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                        )
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                        .offset(x: 3, y: 3)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(userName)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(ProfilePalette.headerText)
                        .lineLimit(1)

                    Text(userEmail)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ProfilePalette.headerText.opacity(0.78))
                        .lineLimit(1)

                    // Trips taken pill
                    HStack(spacing: 6) {
                        Image(systemName: "bus")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(ProfilePalette.pillAccent)

                        Text("25")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(ProfilePalette.pillAccent)

                        Text("Trips taken")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(ProfilePalette.navy)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white))
                    .padding(.top, 2)
                    .accessibilityElement(children: .combine)
                }

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            UnevenRoundedRectangle(bottomLeadingRadius: 32, bottomTrailingRadius: 32, style: .continuous)
                .fill(ProfilePalette.headerFill)
                .shadow(color: Theme.shadowTint.opacity(0.18), radius: 14, x: 0, y: 6)
                .ignoresSafeArea(edges: .top)
        }
    }

    // MARK: - Edit Profile Section
    private var editProfileSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(title: "Personal details")

            VStack(spacing: 0) {
                editRow(field: .name, value: userName)

                HairlineDivider()

                editRow(field: .email, value: userEmail)

                HairlineDivider()

                editRow(field: .phone, value: userPhone)
            }
            .padding(.horizontal, 14)
            .profileCard(radius: 24)
        }
    }

    // MARK: - Appearance Section
    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(title: "Appearance")

            HStack(spacing: 12) {
                Image(systemName: appearance.isDarkMode ? "moon.fill" : "sun.max.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accentMuted)
                    .frame(width: 32, height: 32)
                    .background(
                        Circle()
                            .fill(Theme.surfaceElevated)
                            .background(.ultraThinMaterial, in: Circle())
                    )
                    .overlay(Circle().stroke(Theme.border, lineWidth: 1))
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)

                Toggle(
                    "Dark Mode",
                    isOn: Binding(
                        get: { appearance.isDarkMode },
                        set: { appearance.isDarkMode = $0 }
                    )
                    .animation(.easeInOut(duration: 0.25))
                )
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .tint(Theme.accent)
                    .accessibilityLabel("Dark Mode")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .profileCard(radius: 24)

            #if DEBUG
            NavigationLink {
                ThemePreviewView()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "paintpalette.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Theme.accentSoft))
                        .overlay(Circle().stroke(Theme.border, lineWidth: 1))

                    Text("Theme Tokens & Contrast")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .profileCard(radius: 24)
            }
            .buttonStyle(.plain)
            #endif
        }
    }

    private func editRow(field: EditableField, value: String) -> some View {
        Button {
            editingField = field
            showEditSheet = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: field.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.accentSoft))

                VStack(alignment: .leading, spacing: 2) {
                    Text(field.title)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)

                    Text(value)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "pencil")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Commute Preferences Section
    private var commutePreferencesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(title: "Commute preferences")

            VStack(alignment: .leading, spacing: 12) {
                Text("Select your preferred Chennai transit options:")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3),
                    spacing: 8
                ) {
                    ForEach(commuteModes, id: \.name) { item in
                        modeChip(item.name, symbol: item.symbol, customAsset: item.customAsset)
                    }
                }
            }
            .padding(14)
            .profileCard(radius: 24)
        }
    }

    private func modeChip(_ name: String, symbol: String, customAsset: String?) -> some View {
        let isSelected = selectedCommuteModes.contains(name)
        let mode = TransportMode.mode(for: name)
        let modeColor = mode?.color ?? Theme.accentMuted

        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                if isSelected {
                    selectedCommuteModes.remove(name)
                } else {
                    selectedCommuteModes.insert(name)
                }
            }
        } label: {
            HStack(spacing: 6) {
                if let customAsset {
                    Image(customAsset)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 15, height: 15)
                        .foregroundStyle(isSelected ? Theme.onAccent : modeColor)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? Theme.onAccent : modeColor)
                }
                Text(name)
                    .font(.system(size: 13, weight: isSelected ? .bold : .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Theme.onAccent : Theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(
                Capsule()
                    .fill(
                        isSelected
                        ? AnyShapeStyle(Theme.accent)
                        : AnyShapeStyle(Theme.surface.opacity(0.85))
                    )
                    .background(.ultraThinMaterial, in: Capsule())
            )
            .overlay(
                Capsule()
                    .stroke(isSelected ? Theme.onAccent.opacity(0.15) : Theme.border, lineWidth: 1)
            )
            .shadow(
                color: isSelected ? Theme.accent.opacity(0.28) : Theme.shadowTint.opacity(0.04),
                radius: isSelected ? 8 : 4,
                x: 0,
                y: 2
            )
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isSelected)
    }

    // MARK: - Saved Places Section
    private var savedPlacesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(title: "Frequent locations")

            VStack(spacing: 0) {
                placeRow(
                    symbol: "house.fill",
                    title: "Home",
                    detail: homeLocation.detail,
                    accentColor: Theme.accent
                ) {
                    editingPlace = .home
                }
                HairlineDivider()
                placeRow(
                    symbol: "briefcase.fill",
                    title: "Workplace",
                    detail: workLocation.detail,
                    accentColor: Theme.accentMuted
                ) {
                    editingPlace = .workplace
                }
            }
            .padding(.horizontal, 14)
            .profileCard(radius: 24)
        }
    }

    private func placeRow(symbol: String, title: String, detail: String, accentColor: Color, edit: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(accentColor)
                .frame(width: 36, height: 36)
                .overlay(
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.onAccent)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)

                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }

            Spacer()

            Button(action: edit) {
                Text("Edit")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.accentSoft))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 10)
    }

    // MARK: - Sponsored discovery
    private var sponsoredDiscoverySection: some View {
        @Bindable var tracker = ads
        return VStack(alignment: .leading, spacing: 10) {
            sectionTitle(title: "Sponsored discovery")

            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $tracker.sponsoredDiscoveryEnabled) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Show sponsored discovery")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("Turns sponsored events and place placements on or off. Samples stay labelled, and hiding one placement keeps it hidden on this device.")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(Theme.accent)
            }
            .padding(14)
            .profileCard(radius: 24)
        }
    }

    // MARK: - Transit & Support Section
    private var transitSupportSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(title: "Transit and support")

            VStack(spacing: 0) {
                actionRow(
                    symbol: "questionmark.circle",
                    title: "Chennai transit FAQs and help",
                    trailing: "Guide"
                )

                HairlineDivider()

                Button {
                    showLogoutDialog = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Theme.danger)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Theme.danger.opacity(0.14)))

                        Text("Logout")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.danger)

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.raahaCaption)
                            .foregroundStyle(Theme.textSecondary.opacity(0.6))
                    }
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .profileCard(radius: 24)
        }
    }

    private func actionRow(symbol: String, title: String, trailing: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Theme.accentSoft))

            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            Text(trailing)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.textSecondary)

            Image(systemName: "chevron.right")
                .font(.raahaCaption)
                .foregroundStyle(Theme.textSecondary.opacity(0.6))
        }
        .padding(.vertical, 12)
    }

    // MARK: - Section Title Helper
    private func sectionTitle(title: String) -> some View {
        Text(title)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Theme.textPrimary)
            .padding(.leading, 4)
    }

    // MARK: - Footer Note
    private var footerNote: some View {
        VStack(spacing: 4) {
            Text("RAAHA Chennai · Multimodal Urban Transit")
                .font(.raahaCaption)
                .foregroundStyle(Theme.textSecondary)
            Text("Version 1.0.0 (Build 50) · Native SwiftUI")
                .font(.raahaCaption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}

// MARK: - Edit Field Sheet
struct EditFieldSheet: View {
    let field: ProfileView.EditableField
    @Binding var userName: String
    @Binding var userEmail: String
    @Binding var userPhone: String

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool

    private var binding: Binding<String> {
        switch field {
        case .name:  return $userName
        case .email: return $userEmail
        case .phone: return $userPhone
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Handle bar
            Capsule()
                .fill(Theme.border)
                .frame(width: 36, height: 4)
                .padding(.top, 12)
                .padding(.bottom, 20)

            VStack(alignment: .leading, spacing: 18) {
                // Title row
                HStack(spacing: 10) {
                    Image(systemName: field.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accentMuted)
                        .frame(width: 36, height: 36)
                        .background(
                            Circle()
                                .fill(Theme.surfaceElevated)
                        )

                    Text("Edit \(field.title)")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)

                    Spacer()

                    Button("Done") {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                }

                // Text field
                HStack(spacing: 10) {
                    TextField(field.title, text: binding)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .keyboardType(field.keyboardType)
                        .autocorrectionDisabled(field == .email || field == .phone)
                        .textInputAutocapitalization(field == .name ? .words : .never)
                        .focused($isFocused)
                        .submitLabel(.done)
                        .onSubmit { dismiss() }

                    if !binding.wrappedValue.isEmpty {
                        Button {
                            binding.wrappedValue = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Theme.textSecondary)
                                .font(.system(size: 16))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.surfaceElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(isFocused ? Theme.accent.opacity(0.75) : Theme.border, lineWidth: 1.5)
                        )
                )
            }
            .padding(.horizontal, 20)

            Spacer()
        }
        .background(Theme.surface)
        .onAppear { isFocused = true }
    }
}

// MARK: - Frequent locations

private enum SavedPlaceKind: String, Identifiable {
    case home
    case workplace

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .workplace: return "Workplace"
        }
    }
}

struct FrequentLocation: Equatable {
    var address: String
    var floor: String
    var landmark: String
    var latitude: Double
    var longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var detail: String {
        [address, floor, landmark]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}

private struct FrequentLocationEditor: View {
    let title: String
    @Binding var place: FrequentLocation

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var address: String
    @State private var floor: String
    @State private var landmark: String
    @State private var coordinate: CLLocationCoordinate2D
    @State private var camera: MapCameraPosition
    @State private var outsideMessage: String?
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case search, floor, landmark
    }

    init(title: String, place: Binding<FrequentLocation>) {
        self.title = title
        _place = place
        _address = State(initialValue: place.wrappedValue.address)
        _floor = State(initialValue: place.wrappedValue.floor)
        _landmark = State(initialValue: place.wrappedValue.landmark)
        let coordinate = place.wrappedValue.coordinate
        _coordinate = State(initialValue: coordinate)
        _camera = State(initialValue: .region(MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
        )))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    searchField
                    if let outsideMessage {
                        Label(outsideMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.danger)
                    }
                    if !results.isEmpty {
                        resultList
                    }
                    map
                    labeledField("Floor", text: $floor, field: .floor, prompt: "Floor, flat, or suite")
                    labeledField("Landmark", text: $landmark, field: .landmark, prompt: "Nearby landmark")
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.surface)
            .navigationTitle("Edit \(title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .task(id: query) { await search() }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.accentMuted)
            TextField("Search Chennai", text: $query)
                .foregroundStyle(Theme.textPrimary)
                .focused($focusedField, equals: .search)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !query.isEmpty {
                Button {
                    query = ""
                    results = []
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(fieldSurface(isFocused: focusedField == .search))
    }

    private var resultList: some View {
        VStack(spacing: 0) {
            let shown = Array(results.prefix(5))
            ForEach(Array(shown.enumerated()), id: \.offset) { index, item in
                Button {
                    choose(item)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name ?? "Place")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        if let subtitle = item.raahaAddressLine, subtitle != item.name {
                            Text(subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                if index < shown.count - 1 {
                    HairlineDivider()
                }
            }
        }
    }

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera) {
                Marker(title, systemImage: "mappin", coordinate: coordinate)
                    .tint(Theme.accent)
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .frame(height: 220)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .onTapGesture { point in
                guard let next = proxy.convert(point, from: .local) else { return }
                select(next, address: nil)
            }
        }
        .accessibilityLabel("Map of \(title). Tap to move the pin.")
    }

    private func labeledField(_ title: String, text: Binding<String>, field: Field, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            TextField(prompt, text: text)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .focused($focusedField, equals: field)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(fieldSurface(isFocused: focusedField == field))
        }
    }

    private func fieldSurface(isFocused: Bool) -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Theme.surfaceElevated)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isFocused ? Theme.accent.opacity(0.75) : Theme.border, lineWidth: 1.5)
            )
    }

    private func search() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            results = []
            return
        }
        try? await Task.sleep(for: .milliseconds(280))
        guard !Task.isCancelled else { return }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        request.region = ChennaiServiceArea.shared.defaultRegion
        request.resultTypes = [.address, .pointOfInterest]

        guard let response = try? await MKLocalSearch(request: request).start() else { return }
        guard !Task.isCancelled else { return }
        results = response.mapItems.filter {
            ChennaiServiceArea.shared.contains(coordinate: $0.raahaCoordinate)
        }
        if results.isEmpty {
            outsideMessage = "No matching places inside Chennai."
        }
    }

    private func choose(_ item: MKMapItem) {
        let next = item.raahaCoordinate
        let label = item.raahaAddressLine ?? item.name ?? address
        select(next, address: label)
        query = ""
        results = []
        focusedField = nil
    }

    private func select(_ next: CLLocationCoordinate2D, address chosen: String?) {
        guard ChennaiServiceArea.shared.contains(coordinate: next) else {
            outsideMessage = "Choose a place inside Chennai."
            return
        }
        outsideMessage = nil
        coordinate = next
        if let chosen, !chosen.isEmpty {
            address = chosen
        }
        withAnimation(.easeInOut(duration: 0.25)) {
            camera = .region(MKCoordinateRegion(
                center: next,
                span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
            ))
        }
        if chosen == nil {
            Task { await reverseGeocode(next) }
        }
    }

    private func reverseGeocode(_ next: CLLocationCoordinate2D) async {
        let location = CLLocation(latitude: next.latitude, longitude: next.longitude)
        let line: [String]
        if #available(iOS 26.0, *) {
            // MapKit reverse geocoding replaces the deprecated CLGeocoder on iOS 26+.
            guard let request = MKReverseGeocodingRequest(location: location),
                  let item = try? await request.mapItems.first else { return }
            line = [item.name, item.addressRepresentations?.cityName].compactMap { $0 }
        } else {
            guard let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first else { return }
            line = [placemark.name, placemark.locality].compactMap { $0 }
        }
        let unique = line
            .filter { !$0.isEmpty }
            .reduce(into: [String]()) { partial, part in
                if !partial.contains(part) { partial.append(part) }
            }
        if !unique.isEmpty {
            address = unique.joined(separator: ", ")
        }
    }

    private func save() {
        place = FrequentLocation(
            address: address.trimmingCharacters(in: .whitespacesAndNewlines),
            floor: floor.trimmingCharacters(in: .whitespacesAndNewlines),
            landmark: landmark.trimmingCharacters(in: .whitespacesAndNewlines),
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
        dismiss()
    }
}

// MARK: - Profile header palette
private enum ProfilePalette {
    /// Deep indigo navy (#1E1B4B) used by the profile header in light mode.
    static let navy = Color(red: 0x1E / 255, green: 0x1B / 255, blue: 0x4B / 255)

    /// Navy in light mode; a slightly lifted indigo in dark mode so the header
    /// still separates from the dark screen background.
    static let headerFill = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x2C / 255, green: 0x27 / 255, blue: 0x61 / 255, alpha: 1)
            : UIColor(red: 0x1E / 255, green: 0x1B / 255, blue: 0x4B / 255, alpha: 1)
    })

    static let headerText = Color.white

    /// Accent used inside the white trips pill (always on a white surface).
    static let pillAccent = Color(red: 0x43 / 255, green: 0x38 / 255, blue: 0xCA / 255)
}

// MARK: - Profile Card Surface Extension
private extension View {
    func profileCard(radius: CGFloat = 24) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.surface.opacity(0.84))
                    .background(
                        .ultraThinMaterial,
                        in: RoundedRectangle(cornerRadius: radius, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .stroke(Theme.border, lineWidth: 1.2)
                    )
                    .shadow(color: Theme.shadowTint.opacity(0.08), radius: 12, x: 0, y: 4)
            )
    }
}

#Preview("Profile - Light") {
    ProfileView()
        .environment(AppearanceController())
        .environment(AppRouter())
        .environment(AdImpressionTracker.shared)
        .preferredColorScheme(.light)
}

#Preview("Profile - Dark") {
    ProfileView()
        .environment(AppearanceController())
        .environment(AppRouter())
        .environment(AdImpressionTracker.shared)
        .preferredColorScheme(.dark)
}
