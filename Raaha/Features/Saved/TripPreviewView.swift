import CoreLocation
import OSLog
import SwiftUI

private enum ReminderDebug {
    static let log = Logger(subsystem: "com.teamkahaani.raaha", category: "RemindMe")
    static let fileName = "remind-me-debug.log"

    static func trace(_ message: String) {
        log.debug("\(message, privacy: .public)")
        print("[RemindMe] \(message)")
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let url = dir.appendingPathComponent(fileName)
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: url.path) {
                if let handle = try? FileHandle(forWritingTo: url) {
                    defer { try? handle.close() }
                    try? handle.seekToEnd()
                    try? handle.write(contentsOf: data)
                }
            } else {
                try? data.write(to: url, options: .atomic)
            }
        }
    }
}

struct TripPreviewView: View {
    @Environment(AppRouter.self) private var router

    @State private var weather: TripPreviewWeather?
    @State private var isLoadingWeather = false
    @State private var reminderAlert: ReminderAlert?
    @State private var isReminderSet = false
    @State private var isSchedulingReminder = false

    private enum ReminderAlert: Identifiable {
        case confirm
        case success
        case tooSoon
        case denied
        case failed(String)

        var id: String {
            switch self {
            case .confirm: return "confirm"
            case .success: return "success"
            case .tooSoon: return "tooSoon"
            case .denied: return "denied"
            case .failed(let message): return "failed-\(message)"
            }
        }
    }

    private var destinationPlace: ExplorePlace? {
        ExploreMockData.place(matching: router.plan.destination)
    }

    private var tripReminderKey: String {
        "\(router.plan.destination)|\(Int(router.plan.date.timeIntervalSince1970))"
    }

    private var sourcePlace: ExplorePlace? {
        ExploreMockData.place(matching: router.plan.source)
    }

    private var nearbyItems: [(place: ExplorePlace, distanceMeters: CLLocationDistance)] {
        guard let destinationPlace else {
            return ExploreMockData.allPlaces.prefix(6).map { ($0, $0.distance ?? 0) }
        }
        return ExploreMockData.nearbyPlaces(around: destinationPlace)
    }

    private var travelDurationText: String {
        Self.estimatedDurationText(
            from: sourcePlace?.coordinate,
            to: destinationPlace?.coordinate
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar

            VStack(spacing: 10) {
                heroCard
                durationWeatherCard
                nearbySection
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                router.push(.tripSaved)
            } label: {
                ChevronLabel(title: "Save Trip")
            }
            .buttonStyle(.pillLight)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .raahaScreenBackground()
        .toolbar(.hidden, for: .navigationBar)
        .task(id: weatherTaskID) {
            await loadWeather()
        }
        .alert(
            reminderAlertTitle,
            isPresented: Binding(
                get: { reminderAlert != nil },
                set: { if !$0 { reminderAlert = nil } }
            )
        ) {
            reminderAlertActions
        } message: {
            Text(reminderAlertMessage)
        }
    }

    private var reminderAlertTitle: String {
        switch reminderAlert {
        case .confirm: return "Set Journey Reminder?"
        case .success: return "Reminder Set"
        case .tooSoon: return "Reminder Unavailable"
        case .denied: return "Notifications Disabled"
        case .failed: return "Couldn't Set Reminder"
        case .none: return ""
        }
    }

    private var reminderAlertMessage: String {
        switch reminderAlert {
        case .confirm:
            return "We'll remind you about your journey to \(router.plan.destination) 12 hours before your planned departure."
        case .success:
            return "Journey reminder set! We'll notify you 12 hours before departure."
        case .tooSoon:
            return "A 12-hour reminder can no longer be set for this journey because that time is already in the past."
        case .denied:
            return "Enable notifications for RAAHA in iPhone Settings to receive journey reminders."
        case .failed(let message):
            return message
        case .none:
            return ""
        }
    }

    @ViewBuilder
    private var reminderAlertActions: some View {
        switch reminderAlert {
        case .confirm:
            Button("Set Reminder") {
                ReminderDebug.trace("Alert action: Set Reminder")
                Task { await setReminder() }
            }
            Button("Cancel", role: .cancel) {
                ReminderDebug.trace("Alert action: Cancel")
                reminderAlert = nil
            }
        default:
            Button("OK", role: .cancel) {
                ReminderDebug.trace("Alert action: OK (result dismiss)")
                reminderAlert = nil
            }
        }
    }

    private var weatherTaskID: String {
        "\(router.plan.destination)|\(router.plan.date.timeIntervalSince1970)"
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            BackButton {
                // Pop Trip Preview and land back on Plan Ahead with plan state intact.
                router.shouldOpenPlanAhead = true
                router.pop()
            }
            Text("Trip Preview")
                .font(.raahaTitle3)
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 8)
            Button {
                print("Remind Me button tapped")
                ReminderDebug.trace("Remind Me button tapped")
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "bell")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Remind Me")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(Theme.surfaceElevated.opacity(0.92))
                        .background(.ultraThinMaterial, in: Capsule())
                )
                .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remind Me")
            .accessibilityHint("Sets a reminder 12 hours before your planned journey")
            .accessibilityAddTraits(.isButton)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 4)
    }

    // MARK: Hero

    private var heroCard: some View {
        VStack(spacing: 0) {
            destinationImage
                .frame(maxWidth: .infinity)
                .frame(height: 132)
                .clipped()
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(router.plan.destination)
                    .font(.raahaTitle2)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text(router.plan.combinedText)
                    .font(.raahaFootnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Theme.surfaceElevated)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
        .shadow(color: Theme.shadowTint.opacity(0.10), radius: 10, x: 0, y: 5)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var destinationImage: some View {
        if let place = destinationPlace {
            PlaceImageView(
                place: place,
                style: .custom(width: nil, height: 132, cornerRadius: 0)
            )
        } else {
            ZStack {
                Theme.surfaceElevated
                VStack(spacing: 8) {
                    Image(systemName: "photo")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(Theme.accentMuted)
                    Text(router.plan.destination)
                        .font(.raahaCaption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
            }
        }
    }

    // MARK: Duration + Weather

    private var durationWeatherCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "clock")
                    .font(.raahaTitle3)
                    .foregroundStyle(Theme.accentMuted)
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(Theme.surfaceElevated)
                            .background(.ultraThinMaterial, in: Circle())
                    )
                    .overlay(Circle().stroke(Theme.border, lineWidth: 1))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Expected Travel Time")
                        .font(.raahaCaption)
                        .foregroundStyle(Theme.textSecondary)
                    Text(travelDurationText)
                        .font(.raahaTitle)
                        .foregroundStyle(Theme.textPrimary)
                    Text("(from \(router.plan.source))")
                        .font(.raahaFootnote)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 0)
            }

            HairlineDivider(color: Theme.border)

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: weatherIconName)
                    .font(.raahaTitle3)
                    .foregroundStyle(Theme.warning)
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(Theme.surfaceElevated)
                            .background(.ultraThinMaterial, in: Circle())
                    )
                    .overlay(Circle().stroke(Theme.border, lineWidth: 1))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Weather Forecast")
                        .font(.raahaCaption)
                        .foregroundStyle(Theme.textSecondary)
                    if isLoadingWeather && weather == nil {
                        Text("Updating…")
                            .font(.raahaBody)
                            .foregroundStyle(Theme.textSecondary)
                    } else if let weather {
                        Text(weather.summaryLine)
                            .font(.raahaBody)
                            .foregroundStyle(Theme.textPrimary)
                        Text(weather.rainLine)
                            .font(.raahaSubheadline)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        Text("Weather unavailable")
                            .font(.raahaBody)
                            .foregroundStyle(Theme.textSecondary)
                        Text("Check again when you're online.")
                            .font(.raahaSubheadline)
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Theme.surface.opacity(0.84))
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
        .shadow(color: Theme.shadowTint.opacity(0.08), radius: 8, x: 0, y: 4)
        .accessibilityElement(children: .combine)
    }

    private var weatherIconName: String {
        guard let weather else { return "cloud.sun" }
        let lower = weather.condition.lowercased()
        if lower.contains("rain") || lower.contains("drizzle") { return "cloud.rain" }
        if lower.contains("thunder") { return "cloud.bolt.rain" }
        if lower.contains("clear") { return "sun.max" }
        if lower.contains("fog") { return "cloud.fog" }
        return "cloud.sun"
    }

    // MARK: Nearby

    private var nearbySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Explore Nearby")
                .font(.raahaHeadline)
                .foregroundStyle(Theme.textPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(nearbyItems, id: \.place.id) { item in
                        NearbyPreviewCard(
                            place: item.place,
                            distanceMeters: item.distanceMeters
                        ) {
                            selectNearbyDestination(item.place)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollClipDisabled()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func selectNearbyDestination(_ place: ExplorePlace) {
        router.plan.destination = place.name
        router.journeyTo = place.name
        router.shouldOpenPlanAhead = true
        router.popToRoot()
    }

    private func loadWeather() async {
        isLoadingWeather = true
        defer { isLoadingWeather = false }
        let coordinate = destinationPlace?.coordinate
            ?? CLLocationCoordinate2D(latitude: 13.0827, longitude: 80.2707)
        weather = await TripPreviewWeatherService.forecast(
            for: coordinate,
            on: router.plan.date
        )
    }

    private func refreshReminderState() async {
        isReminderSet = await JourneyReminderScheduler.hasPendingReminder(
            destination: router.plan.destination,
            departure: router.plan.date
        )
    }

    @MainActor
    private func setReminder() async {
        guard !isSchedulingReminder else {
            ReminderDebug.trace("setReminder skipped — already scheduling")
            return
        }
        isSchedulingReminder = true
        defer { isSchedulingReminder = false }

        let departure = router.plan.date
        let destination = router.plan.destination
        let fire = JourneyReminderScheduler.fireDate(for: departure)
        ReminderDebug.trace(
            "setReminder start · destination=\(destination) · departure=\(departure) · fire=\(String(describing: fire))"
        )

        // Let the confirmation alert finish dismissing before presenting the result.
        try? await Task.sleep(for: .milliseconds(350))

        let result = await JourneyReminderScheduler.scheduleReminder(
            destination: destination,
            departure: departure
        )
        ReminderDebug.trace("setReminder result=\(String(describing: result))")

        switch result {
        case .scheduled:
            isReminderSet = true
            reminderAlert = .success
        case .tooSoon:
            isReminderSet = false
            reminderAlert = .tooSoon
        case .denied:
            isReminderSet = false
            reminderAlert = .denied
        case .failed(let message):
            isReminderSet = false
            reminderAlert = .failed(message)
        }
    }

    static func estimatedDurationText(
        from origin: CLLocationCoordinate2D?,
        to destination: CLLocationCoordinate2D?
    ) -> String {
        guard let origin, let destination else {
            return "40–55 min"
        }
        let start = CLLocation(latitude: origin.latitude, longitude: origin.longitude)
        let end = CLLocation(latitude: destination.latitude, longitude: destination.longitude)
        let meters = start.distance(from: end)
        // Multimodal Chennai estimate: roughly 12–22 km/h door-to-door.
        let lowMinutes = max(12, Int((meters / 1000.0 / 22.0 * 60.0).rounded()))
        let highMinutes = max(lowMinutes + 8, Int((meters / 1000.0 / 12.0 * 60.0).rounded()))
        let cappedLow = min(lowMinutes, 95)
        let cappedHigh = min(max(highMinutes, cappedLow + 5), 120)
        return "\(cappedLow)–\(cappedHigh) min"
    }
}

// MARK: - Nearby card

private struct NearbyPreviewCard: View {
    let place: ExplorePlace
    let distanceMeters: CLLocationDistance
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                PlaceImageView(
                    place: place,
                    style: .custom(width: 168, height: 96, cornerRadius: 14)
                )
                .frame(width: 168, height: 96)
                .clipped()

                Text(place.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Text(place.category.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)

                Text(Self.distanceLabel(distanceMeters))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.accentMuted)
                    .lineLimit(1)
            }
            .padding(10)
            .frame(width: 188, alignment: .leading)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
            .shadow(color: Theme.shadowTint.opacity(0.08), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(place.name), \(place.category.title), \(Self.distanceLabel(distanceMeters))")
        .accessibilityHint("Plans ahead to this destination")
    }

    private static func distanceLabel(_ meters: CLLocationDistance) -> String {
        if meters < 1000 {
            return "\(Int(meters.rounded())) m away"
        }
        return String(format: "%.1f km away", meters / 1000)
    }
}

#Preview {
    TripPreviewView()
        .environment(AppRouter())
}
