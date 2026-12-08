import SwiftUI

/// Next-leg transfer card shown strictly for vehicle legs (`nextLeg.mode.isTransfer == true`).
/// Never represents a walking leg (`UpNextWalkRow` handles walk legs).
struct NextTransferCard: View {
    let nextLeg: JourneyLeg
    let action: () -> Void

    init(nextLeg: JourneyLeg, action: @escaping () -> Void) {
        self.nextLeg = nextLeg
        self.action = action
    }

    private var artworkSize: CGSize {
        nextLeg.mode.isLandscapeArtwork
            ? CGSize(width: 112, height: 76)
            : CGSize(width: 88, height: 82)
    }

    var body: some View {
        if nextLeg.mode.isTransfer {
            Button(action: action) {
                VStack(alignment: .leading, spacing: NavigationSheetTheme.Spacing.xs) {
                    // Top header bar
                    HStack(spacing: NavigationSheetTheme.Spacing.xs) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(NavigationSheetTheme.Typography.micro)
                            Text(String(localized: "Next Transfer"))
                                .font(NavigationSheetTheme.Typography.caption)
                        }
                        .foregroundStyle(NavigationSheetTheme.textOnTint)
                        .padding(.horizontal, NavigationSheetTheme.Spacing.sm - 2)
                        .padding(.vertical, NavigationSheetTheme.Spacing.xxs + 2)
                        .background(Capsule().fill(NavigationSheetTheme.accentTint))

                        Spacer(minLength: NavigationSheetTheme.Spacing.xs)

                        SheetTimeChip(text: "\(nextLeg.durationMin) min", systemImage: "clock.fill")
                    }

                    // Details + fixed-aspect vehicle image
                    HStack(alignment: .center, spacing: NavigationSheetTheme.Spacing.sm) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(nextLeg.headlineTitle)
                                .font(NavigationSheetTheme.Typography.cardTitle)
                                .foregroundStyle(NavigationSheetTheme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            Text(nextLeg.subtitle)
                                .font(NavigationSheetTheme.Typography.footnote)
                                .foregroundStyle(NavigationSheetTheme.textSecondary)
                                .lineLimit(2)
                                .truncationMode(.tail)

                            if let boardTime = nextLeg.boardAtTime ?? Optional(nextLeg.startTime) {
                                let placeSuffix = nextLeg.boardAtPlace.map { ", \($0)" } ?? ""
                                Text("Board at: \(boardTime)\(placeSuffix)")
                                    .font(NavigationSheetTheme.Typography.caption)
                                    .foregroundStyle(NavigationSheetTheme.textPrimary)
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .padding(.top, 2)
                            }

                            if let direction = nextLeg.direction, !direction.isEmpty {
                                Text("Towards: \(direction)")
                                    .font(NavigationSheetTheme.Typography.caption)
                                    .foregroundStyle(NavigationSheetTheme.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        VehicleArtworkSlot(
                            mode: nextLeg.mode,
                            size: artworkSize,
                            stageCornerRadius: NavigationSheetTheme.Radius.subcard - 2,
                            showsStageBackground: true
                        )
                    }
                }
                .padding(NavigationSheetTheme.Spacing.md)
                .navigationCard(radius: NavigationSheetTheme.Radius.card)
            }
            .buttonStyle(NavigationPressableStyle())
            .sensoryFeedback(.impact(weight: .light), trigger: nextLeg.id)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Next transfer: \(nextLeg.headlineTitle), \(nextLeg.subtitle), \(nextLeg.durationMin) minutes")
            .accessibilityHint(String(localized: "Advances to the next leg of your journey"))
        }
    }
}

#Preview("Next Transfer Vehicle Modes") {
    ScrollView {
        VStack(spacing: 12) {
            ForEach([TransportMode.auto, .bike, .bus, .cab, .metro, .train], id: \.self) { mode in
                NextTransferCard(
                    nextLeg: JourneyLeg(
                        id: mode.displayName,
                        mode: mode,
                        from: "Guindy Station",
                        to: "Phoenix Mall, Velachery",
                        startTime: "10:37 AM",
                        endTime: "10:47 AM",
                        durationMin: 10,
                        distance: "3.2 km",
                        routeName: mode == .bus ? "M31" : nil,
                        direction: mode == .train ? "Tambaram Fast" : "Phoenix Marketcity",
                        boardAtPlace: "Guindy Gate 2",
                        boardAtTime: "10:37 AM"
                    ),
                    action: {}
                )
            }
        }
        .padding()
    }
    .background(NavigationSheetTheme.sheetBottomSurface)
}
