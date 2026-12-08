import SwiftUI

/// Red-tinted alert/recovery action strictly for scheduled transit modes (`bus`, `metro`, `train`).
/// Displays alternatives inline when the leg is `.missed`, and launches detailed schedules when tapped.
struct MissedVehicleAction: View {
    let leg: JourneyLeg
    let onOpenSchedules: () -> Void
    let onSelectAlternative: (MissedAlternative) -> Void

    init(
        leg: JourneyLeg,
        onOpenSchedules: @escaping () -> Void,
        onSelectAlternative: @escaping (MissedAlternative) -> Void = { _ in }
    ) {
        self.leg = leg
        self.onOpenSchedules = onOpenSchedules
        self.onSelectAlternative = onSelectAlternative
    }

    private var headline: String {
        switch leg.mode {
        case .train: return String(localized: "Missed my train?")
        case .metro: return String(localized: "Missed my metro?")
        case .bus: return String(localized: "Missed my bus?")
        default: return String(localized: "Find next available service")
        }
    }

    private var subtitle: String {
        switch leg.mode {
        case .train: return String(localized: "Find next available trains")
        case .metro: return String(localized: "Find next available metros")
        case .bus: return String(localized: "Find next available buses")
        default: return String(localized: "Check upcoming departures")
        }
    }

    var body: some View {
        if leg.mode.supportsMissedVehicleAction {
            VStack(alignment: .leading, spacing: NavigationSheetTheme.Spacing.sm) {
                Button(action: onOpenSchedules) {
                    HStack(spacing: NavigationSheetTheme.Spacing.sm) {
                        Image(systemName: "exclamationmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(NavigationSheetTheme.onAccent)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(NavigationSheetTheme.semanticAlert))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(headline)
                                .font(NavigationSheetTheme.Typography.sectionTitle)
                                .foregroundStyle(NavigationSheetTheme.textPrimary)
                            Text(subtitle)
                                .font(NavigationSheetTheme.Typography.caption)
                                .foregroundStyle(NavigationSheetTheme.textSecondary)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                        Spacer(minLength: NavigationSheetTheme.Spacing.xs)

                        Image(systemName: "chevron.right")
                            .font(NavigationSheetTheme.Typography.caption)
                            .foregroundStyle(NavigationSheetTheme.semanticAlert)
                    }
                }
                .buttonStyle(NavigationPressableStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(headline) \(subtitle)")
                .accessibilityAddTraits(.isButton)

                if leg.state == .missed && !leg.missedAlternatives.isEmpty {
                    Divider()
                        .background(NavigationSheetTheme.semanticAlert.opacity(0.22))

                    VStack(spacing: NavigationSheetTheme.Spacing.xs) {
                        ForEach(leg.missedAlternatives.prefix(3)) { option in
                            Button {
                                onSelectAlternative(option)
                            } label: {
                                HStack(spacing: NavigationSheetTheme.Spacing.sm) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(option.serviceName)
                                            .font(NavigationSheetTheme.Typography.footnote)
                                            .foregroundStyle(NavigationSheetTheme.textPrimary)
                                        Text(option.destination)
                                            .font(NavigationSheetTheme.Typography.micro)
                                            .foregroundStyle(NavigationSheetTheme.textSecondary)
                                    }

                                    Spacer()

                                    if let platform = option.platform {
                                        Text(platform)
                                            .font(NavigationSheetTheme.Typography.micro)
                                            .foregroundStyle(NavigationSheetTheme.textSecondary)
                                    }

                                    SheetTimeChip(
                                        text: "In \(option.minutesAway) min",
                                        systemImage: nil,
                                        tone: .active
                                    )
                                }
                                .padding(.horizontal, NavigationSheetTheme.Spacing.sm)
                                .padding(.vertical, NavigationSheetTheme.Spacing.xs)
                                .background(
                                    RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.badge, style: .continuous)
                                        .fill(NavigationSheetTheme.cardSurface)
                                )
                            }
                            .buttonStyle(NavigationPressableStyle())
                        }
                    }
                }
            }
            .padding(NavigationSheetTheme.Spacing.sm + 2)
            .background(
                RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.subcard + 2, style: .continuous)
                    .fill(NavigationSheetTheme.semanticAlertTint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.subcard + 2, style: .continuous)
                    .strokeBorder(NavigationSheetTheme.semanticAlert.opacity(0.28), lineWidth: NavigationSheetTheme.Border.hairline)
            )
        }
    }
}

#Preview("Missed Vehicle Action") {
    VStack(spacing: 14) {
        MissedVehicleAction(
            leg: JourneyLeg(
                id: "t1",
                mode: .train,
                from: "Potheri",
                to: "Guindy",
                startTime: "10:32 AM",
                endTime: "11:12 AM",
                durationMin: 40,
                distance: "18 km",
                state: .active
            ),
            onOpenSchedules: {}
        )
        MissedVehicleAction(
            leg: JourneyLeg(
                id: "t2",
                mode: .train,
                from: "Potheri",
                to: "Guindy",
                startTime: "10:32 AM",
                endTime: "11:12 AM",
                durationMin: 40,
                distance: "18 km",
                state: .missed,
                missedAlternatives: [
                    MissedAlternative(serviceName: "Chennai Local", destination: "To Guindy Station", minutesAway: 3, platform: "Platform 2"),
                    MissedAlternative(serviceName: "Chennai Local", destination: "To Tambaram", minutesAway: 7, platform: "Platform 1")
                ]
            ),
            onOpenSchedules: {}
        )
    }
    .padding()
    .background(NavigationSheetTheme.sheetBottomSurface)
}
