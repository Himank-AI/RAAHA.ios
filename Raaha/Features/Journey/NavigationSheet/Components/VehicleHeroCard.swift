import SwiftUI

/// Premium hero card for ANY vehicle leg (Auto, Bike, Cab, Bus, Metro, Train).
/// Displays vehicle artwork breaking subtly past the card edge on a tinted coral radial stage,
/// status & ETA chips, leg title, route subtitle, and progress visualization.
struct VehicleHeroCard: View {
    let leg: JourneyLeg
    var matchNamespace: Namespace.ID? = nil
    var onAdvanceTap: (() -> Void)? = nil

    init(
        leg: JourneyLeg,
        matchNamespace: Namespace.ID? = nil,
        onAdvanceTap: (() -> Void)? = nil
    ) {
        self.leg = leg
        self.matchNamespace = matchNamespace
        self.onAdvanceTap = onAdvanceTap
    }

    private var artworkSlotSize: CGSize {
        leg.mode.isLandscapeArtwork
            ? CGSize(width: 142, height: 96)
            : CGSize(width: 112, height: 102)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NavigationSheetTheme.Spacing.sm) {
            // Top chips row
            HStack(spacing: NavigationSheetTheme.Spacing.xs) {
                StatusChip(state: leg.state, isRerouting: leg.isRerouting)

                if let delay = leg.delayMinutes, delay > 0 {
                    SheetTimeChip(
                        text: "+\(delay) min",
                        systemImage: "exclamationmark.triangle.fill",
                        tone: .alert
                    )
                }

                Spacer(minLength: NavigationSheetTheme.Spacing.xs)

                SheetTimeChip(text: "\(leg.durationMin) min", systemImage: "clock.fill")
            }

            // Middle: mode title + subtitle on left, vehicle artwork on right
            HStack(alignment: .center, spacing: NavigationSheetTheme.Spacing.sm) {
                VStack(alignment: .leading, spacing: NavigationSheetTheme.Spacing.xxs) {
                    Text(leg.headlineTitle)
                        .font(NavigationSheetTheme.Typography.heroMode)
                        .foregroundStyle(NavigationSheetTheme.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)

                    Text(leg.subtitle)
                        .font(NavigationSheetTheme.Typography.subtitle)
                        .foregroundStyle(NavigationSheetTheme.textSecondary)
                        .lineLimit(2)
                        .truncationMode(.tail)

                    if let statusNote = contextualStatusNote {
                        Text(statusNote)
                            .font(NavigationSheetTheme.Typography.caption)
                            .foregroundStyle(leg.state == .missed ? NavigationSheetTheme.semanticAlert : NavigationSheetTheme.textOnTint)
                            .monospacedDigit()
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VehicleArtworkSlot(
                    mode: leg.mode,
                    size: artworkSlotSize,
                    stageCornerRadius: NavigationSheetTheme.Radius.subcard,
                    showsStageBackground: true,
                    matchNamespace: matchNamespace,
                    matchId: "navigation.hero.artwork"
                )
                .offset(x: 6)
            }

            // Bottom progress strip
            LegProgressView(leg: leg)
                .padding(.top, NavigationSheetTheme.Spacing.xxs)
        }
        .padding(NavigationSheetTheme.Spacing.md)
        .navigationCard(radius: NavigationSheetTheme.Radius.card, emphasized: true)
        .contentShape(RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.card, style: .continuous))
        .onTapGesture {
            onAdvanceTap?()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(leg.state.chipTitle), \(leg.headlineTitle), \(leg.subtitle), \(leg.durationMin) minutes")
    }

    private var contextualStatusNote: String? {
        switch leg.state {
        case .waiting:
            if let platform = leg.platform {
                return "\(platform) · Boards \(leg.boardAtTime ?? leg.startTime)"
            }
            return "Arrives at \(leg.boardAtTime ?? leg.startTime)"
        case .boarding:
            return leg.platform.map { "Boarding at \($0)" } ?? String(localized: "Boarding at stop")
        case .arriving:
            return String(localized: "Arriving in under 1 min")
        case .missed:
            return String(localized: "Service departed · Check alternatives below")
        default:
            return leg.direction
        }
    }
}

#Preview("All Vehicle Hero Cards") {
    ScrollView {
        VStack(spacing: 14) {
            ForEach([TransportMode.train, .metro, .bus, .auto, .cab, .bike], id: \.self) { mode in
                VehicleHeroCard(
                    leg: JourneyLeg(
                        id: mode.displayName,
                        mode: mode,
                        from: "Potheri Station",
                        to: "Guindy Station",
                        startTime: "10:32 AM",
                        endTime: "11:12 AM",
                        durationMin: 40,
                        distance: "18.4 km",
                        remainingDistance: "11.2 km",
                        progressFraction: 0.42,
                        routeName: mode == .bus ? "M31" : (mode == .metro ? "Blue Line" : nil),
                        direction: mode == .train ? "Beach–Tambaram Fast" : nil,
                        platform: "Platform 2",
                        stops: [
                            JourneyStop(name: "Potheri", timeCaption: "Departed 10:32 AM", status: .passed),
                            JourneyStop(name: "Guduvancheri", timeCaption: "Arriving now", status: .current),
                            JourneyStop(name: "Urappakkam", timeCaption: "in 4 min", status: .upcoming),
                            JourneyStop(name: "Tambaram", timeCaption: "in 14 min", status: .upcoming)
                        ],
                        currentStopIndex: 1,
                        state: mode == .metro ? .waiting : .active
                    )
                )
            }
        }
        .padding()
    }
    .background(NavigationSheetTheme.sheetBottomSurface)
}
