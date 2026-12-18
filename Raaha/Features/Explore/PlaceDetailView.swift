import SwiftUI
import MapKit

// MARK: - Place Details View

/// Editorial place page. A full-bleed photograph gives way to floating facts,
/// a visit card, and a neighbourhood map, then hands off to RAAHA directions.
struct PlaceDetailView: View {
    let place: ExplorePlace
    @Environment(AppDependencies.self) private var dependencies: AppDependencies?
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL
    @State private var camera: MapCameraPosition
    @State private var hydratedPlace: ExplorePlace?

    private var activePlace: ExplorePlace { hydratedPlace ?? place }

    init(place: ExplorePlace) {
        self.place = place
        _camera = State(initialValue: .region(MKCoordinateRegion(
            center: place.coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012)
        )))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                ScrollView {
                    VStack(spacing: 16) {
                        hero(width: geo.size.width)
                        details
                    }
                    .frame(width: geo.size.width, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .scrollContentBackground(.hidden)
                .ignoresSafeArea(edges: .top)

                BackButton()
                    .padding(.leading, 16)
                    .padding(.top, 8)
            }
        }
        .raahaScreenBackground()
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task(id: place.id) {
            guard place.source == .googlePlaces,
                  let repo = dependencies?.placesRepository else { return }
            if let fetched = try? await repo.placeDetails(id: place.id, sessionToken: nil) {
                hydratedPlace = fetched
            }
        }
    }

    // MARK: - Hero

    private func hero(width: CGFloat) -> some View {
        let height: CGFloat = 360
        return ZStack(alignment: .bottomLeading) {
            PlaceImageView(place: activePlace, style: .hero(height: height))
                .frame(width: width, height: height)
                .clipped()
                .allowsHitTesting(false)

            LinearGradient(
                stops: [
                    .init(color: Theme.background.opacity(0.12), location: 0),
                    .init(color: Color.clear, location: 0.34),
                    .init(color: Theme.background.opacity(0.75), location: 0.72),
                    .init(color: Theme.background.opacity(0.96), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: width, height: height)
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 8) {
                Label {
                    Text(activePlace.category.title)
                } icon: {
                    if activePlace.symbolName == "icon_pin" {
                        IconPin(size: 13)
                    } else {
                        Image(systemName: activePlace.symbolName)
                    }
                }
                    .font(.raahaFootnoteSemibold)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Theme.surfaceElevated.opacity(0.90)))
                    .overlay(Capsule().stroke(Theme.border, lineWidth: 1))

                Text(activePlace.name)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)

                if !activePlace.locality.isEmpty {
                    Label {
                        Text(activePlace.locality)
                    } icon: {
                        IconPin(size: 14)
                    }
                        .font(.raahaSubheadlineMedium)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
            .frame(width: width, alignment: .leading)

            if activePlace.source == .googlePlaces,
               let attribution = activePlace.photoAttribution,
               !attribution.displayName.isEmpty {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button {
                            if let link = attribution.authorURL ?? attribution.googleMapsPhotoURL {
                                openURL(link)
                            }
                        } label: {
                            Text("Photo: \(attribution.displayName)")
                                .font(.raahaCaption2)
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(Theme.surfaceElevated.opacity(0.88)))
                                .overlay(Capsule().stroke(Theme.border, lineWidth: 0.8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Photo attribution: \(attribution.displayName)")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .frame(width: width, height: height)
            }
        }
        .frame(width: width, height: height)
        .clipShape(
            UnevenRoundedRectangle(
                bottomLeadingRadius: 32,
                bottomTrailingRadius: 32,
                style: .continuous
            )
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - Details

    private var details: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !stats.isEmpty {
                HStack(spacing: 10) {
                    ForEach(stats) { stat in
                        StatTile(stat: stat)
                    }
                }
            }

            if !displayTags.isEmpty {
                ChipFlow(spacing: 8) {
                    ForEach(displayTags, id: \.self) { tag in
                        Text(tag)
                            .font(.raahaFootnoteSemibold)
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Theme.surfaceElevated))
                            .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Tags: \(displayTags.joined(separator: ", "))")
            }

            visitCard

            mapCard

            Button {
                router.planJourney(from: "Current Location", to: activePlace.name)
            } label: {
                Label("Get Directions via RAAHA", systemImage: "arrow.triangle.turn.up.right.circle.fill")
            }
            .buttonStyle(PillButtonStyle(kind: .light))
            .accessibilityHint("Plans a journey to this place inside RAAHA")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var visitCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Plan a visit")
                .font(.raahaHeadline)
                .foregroundStyle(Theme.textPrimary)

            if let opening = activePlace.openingStatus, !opening.isEmpty {
                DetailFactRow(
                    symbol: "clock.fill",
                    title: hoursHeadline,
                    value: opening,
                    tint: activePlace.isOpenNow == false ? Theme.danger : Theme.success
                )
            }

            if !activePlace.weekdayHours.isEmpty {
                DetailFactRow(
                    symbol: "calendar.badge.clock",
                    title: "Opening Hours",
                    value: activePlace.weekdayHours.joined(separator: "\n"),
                    tint: Theme.accentMuted
                )
            }

            if !activePlace.displayAddress.isEmpty {
                DetailFactRow(
                    symbol: "icon_pin",
                    title: "Address",
                    value: activePlace.displayAddress,
                    tint: Theme.accentMuted,
                    usesAsset: true
                )
            }

            if activePlace.shouldDisplayPhoneSection, let phone = activePlace.phoneNumber {
                Button(action: dialPhone) {
                    DetailFactRow(
                        symbol: "phone.fill",
                        title: "Call",
                        value: phone,
                        tint: Theme.accentMuted,
                        showsChevron: true
                    )
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the Phone app to call this number")
            }

            if let website = activePlace.website {
                Button {
                    openURL(website)
                } label: {
                    DetailFactRow(
                        symbol: "safari.fill",
                        title: "Website",
                        value: website.host ?? website.absoluteString,
                        tint: Theme.accentMuted,
                        showsChevron: true
                    )
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the website for this place in Safari")
            }

            if activePlace.source == .googlePlaces {
                if let mapsURL = activePlace.googleMapsURL {
                    Button {
                        openURL(mapsURL)
                    } label: {
                        DetailFactRow(
                            symbol: "map.fill",
                            title: "Google Maps",
                            value: "View place on Google Maps",
                            tint: Theme.accentMuted,
                            showsChevron: true
                        )
                    }
                    .buttonStyle(.plain)
                }

                if let photoURL = activePlace.photoAttribution?.googleMapsPhotoURL {
                    Button {
                        openURL(photoURL)
                    } label: {
                        DetailFactRow(
                            symbol: "photo.on.rectangle.angled",
                            title: "Source Photo",
                            value: "View original photo on Google Maps",
                            tint: Theme.accentMuted,
                            showsChevron: true
                        )
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 12) {
                    GoogleMapsAttributionBadge()
                    Spacer()
                    if let flagURL = activePlace.photoAttribution?.flagContentURL {
                        Button("Report photo") {
                            openURL(flagURL)
                        }
                        .font(.raahaCaption2)
                        .foregroundStyle(Theme.textSecondary)
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel()
    }

    private var mapCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("On the map")
                    .font(.raahaHeadline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 8)
                Text(activePlace.locality.isEmpty ? "Chennai" : activePlace.locality)
                    .font(.raahaCaption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }

            Map(position: $camera, interactionModes: []) {
                Annotation(activePlace.name, coordinate: activePlace.coordinate) {
                    PlaceMapPin()
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .frame(height: 196)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
            .disabled(true)
            .accessibilityLabel("Map preview of \(activePlace.name)")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel()
    }

    // MARK: - Facts

    private var stats: [PlaceStat] {
        var items: [PlaceStat] = []
        if let rating = activePlace.ratingText {
            let reviews = reviewText.map { "\($0) reviews" } ?? "Rating"
            items.append(PlaceStat(id: "rating", symbol: "star.fill", value: rating, caption: reviews, tint: Theme.warning))
        }
        if let distance = distanceValue {
            items.append(PlaceStat(id: "distance", symbol: "location.fill", value: distance, caption: "from you", tint: Theme.accentMuted))
        }
        if let opening = activePlace.openingStatus, !opening.isEmpty {
            items.append(PlaceStat(
                id: "hours",
                symbol: "clock.fill",
                value: hoursHeadline,
                caption: hoursCaption,
                tint: activePlace.isOpenNow == false ? Theme.danger : Theme.success
            ))
        }
        return items
    }

    private var hoursHeadline: String {
        guard let status = activePlace.openingStatus?.lowercased() else { return "Hours" }
        if status.contains("24") { return "All day" }
        if activePlace.isOpenNow == false { return "Closed" }
        return "Open"
    }

    private var hoursCaption: String {
        guard let status = activePlace.openingStatus else { return "Hours" }
        if status.lowercased().contains("24") { return "Open 24 hours" }
        return activePlace.isOpenNow == false ? "Check hours" : "Welcoming now"
    }

    private var distanceValue: String? {
        activePlace.distanceText?.replacingOccurrences(of: " away", with: "")
    }

    private var reviewText: String? {
        guard let count = activePlace.reviewCount, count > 0 else { return nil }
        if count >= 1000 {
            let compact = String(format: "%.1f", Double(count) / 1000)
            let trimmed = compact.hasSuffix(".0") ? String(compact.dropLast(2)) : compact
            return "\(trimmed)k"
        }
        return "\(count)"
    }

    private var displayTags: [String] {
        var seen = Set<String>()
        return activePlace.tags.compactMap { raw in
            let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { return nil }
            let titled = cleaned.capitalized
            let key = titled.lowercased()
            guard seen.insert(key).inserted else { return nil }
            return titled
        }
        .prefix(6)
        .map { $0 }
    }

    private func dialPhone() {
        guard let dialable = activePlace.dialablePhoneNumber,
              let url = URL(string: "tel:\(dialable)") else { return }
        openURL(url)
    }
}

// MARK: - Fact row

struct DetailFactRow: View {
    let symbol: String
    let title: String
    let value: String
    let tint: Color
    var showsChevron: Bool = false
    var usesAsset: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if usesAsset {
                    Image(symbol)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 16, height: 16)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .semibold))
                }
            }
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(Circle().fill(tint.opacity(0.14)))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.raahaCaption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                Text(value)
                    .font(.raahaBody)
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 8)

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 10)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Stat tile

struct PlaceStat: Identifiable {
    let id: String
    let symbol: String
    let value: String
    let caption: String
    let tint: Color
}

struct StatTile: View {
    let stat: PlaceStat

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: stat.symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(stat.tint)
                .accessibilityHidden(true)
            Text(stat.value)
                .font(.raahaHeadline)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(stat.caption)
                .font(.raahaCaption2)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .glassPanel(radius: 18)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Glass

extension View {
    func glassPanel(radius: CGFloat = 24) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Theme.surface.opacity(0.84))
                .background(
                    .regularMaterial,
                    in: RoundedRectangle(cornerRadius: radius, style: .continuous)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
        .shadow(color: Theme.shadowTint.opacity(0.08), radius: 14, y: 8)
    }
}

// MARK: - Wrapping chips

struct ChipFlow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        guard width > 0 else {
            let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
            return CGSize(width: 0, height: height)
        }
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: size.width, height: size.height))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
    }
}

// MARK: - Place Map Pin

struct PlaceMapPin: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.surface)
                .frame(width: 42, height: 42)
            Circle()
                .fill(Theme.accent)
                .frame(width: 32, height: 32)
            Image(systemName: "mappin")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.onAccent)
        }
        .shadow(color: Theme.shadowTint.opacity(0.24), radius: 8, y: 4)
    }
}

#Preview("Restaurant") {
    NavigationStack {
        PlaceDetailView(place: ExploreMockData.muruganIdliShop)
    }
    .environment(AppRouter())
}

#Preview("Beach") {
    NavigationStack {
        PlaceDetailView(place: ExploreMockData.marinaBeach)
    }
    .environment(AppRouter())
}

#Preview("Shopping") {
    NavigationStack {
        PlaceDetailView(place: ExploreMockData.ranganathanStreet)
    }
    .environment(AppRouter())
}
