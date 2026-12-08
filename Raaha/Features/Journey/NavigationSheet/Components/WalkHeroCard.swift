import SwiftUI

/// Icon-based hero card for walking legs (never uses vehicle illustrations).
/// Uses the coral `figure.walk` glyph inside a soft coral tile and maintains consistent height parity with `VehicleHeroCard`.
struct WalkHeroCard: View {
    let leg: JourneyLeg
    var isFinalLeg: Bool = false

    init(leg: JourneyLeg, isFinalLeg: Bool = false) {
        self.leg = leg
        self.isFinalLeg = isFinalLeg
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NavigationSheetTheme.Spacing.sm) {
            HStack(spacing: NavigationSheetTheme.Spacing.xs) {
                StatusChip(state: leg.state, isRerouting: leg.isRerouting)

                Spacer(minLength: NavigationSheetTheme.Spacing.xs)

                SheetTimeChip(text: "\(leg.durationMin) min", systemImage: "clock.fill", tone: .active)
            }

            HStack(alignment: .center, spacing: NavigationSheetTheme.Spacing.md) {
                VStack(alignment: .leading, spacing: NavigationSheetTheme.Spacing.xxs) {
                    Text(leg.mode.displayName)
                        .font(NavigationSheetTheme.Typography.heroMode)
                        .foregroundStyle(NavigationSheetTheme.textPrimary)

                    Text(leg.subtitle)
                        .font(NavigationSheetTheme.Typography.subtitle)
                        .foregroundStyle(NavigationSheetTheme.textSecondary)
                        .lineLimit(2)
                        .truncationMode(.tail)

                    if isFinalLeg {
                        Label("Reach by \(leg.endTime)", systemImage: "flag.checkered")
                            .font(NavigationSheetTheme.Typography.caption)
                            .foregroundStyle(NavigationSheetTheme.semanticSuccess)
                            .monospacedDigit()
                            .padding(.top, 2)
                    } else {
                        Text("\(leg.distance) walk")
                            .font(NavigationSheetTheme.Typography.caption)
                            .foregroundStyle(NavigationSheetTheme.textOnTint)
                            .monospacedDigit()
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Soft mode-tinted tile with figure.walk glyph (never a photo or illustration)
                ZStack {
                    RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.subcard, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [Theme.mode(.walk).opacity(0.18), NavigationSheetTheme.artworkStageStart, Color.clear],
                                center: .center,
                                startRadius: 6,
                                endRadius: 72
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.subcard, style: .continuous)
                                .strokeBorder(Theme.mode(.walk).opacity(0.28), lineWidth: NavigationSheetTheme.Border.hairline)
                        )

                    Image(systemName: "figure.walk")
                        .font(.system(size: 38, weight: .semibold))
                        .foregroundStyle(Theme.mode(.walk))
                }
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            }

            LegProgressView(leg: leg)
                .padding(.top, NavigationSheetTheme.Spacing.xxs)
        }
        .padding(NavigationSheetTheme.Spacing.md)
        .navigationCard(radius: NavigationSheetTheme.Radius.card, emphasized: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(leg.state.chipTitle), Walk from \(leg.from) to \(leg.to), \(leg.durationMin) minutes, \(leg.remainingDistance) remaining")
    }
}

#Preview("Walk Hero Card") {
    VStack(spacing: 16) {
        WalkHeroCard(
            leg: JourneyLeg(
                id: "w1",
                mode: .walk,
                from: "Current Location",
                to: "Potheri Railway Station",
                startTime: "10:11 AM",
                endTime: "10:13 AM",
                durationMin: 2,
                distance: "180 m",
                remainingDistance: "110 m",
                progressFraction: 0.39,
                state: .active
            )
        )
        WalkHeroCard(
            leg: JourneyLeg(
                id: "w2",
                mode: .walk,
                from: "Guru Nanak College",
                to: "Phoenix Mall, Velachery",
                startTime: "11:10 AM",
                endTime: "11:16 AM",
                durationMin: 6,
                distance: "400 m",
                remainingDistance: "140 m",
                progressFraction: 0.65,
                state: .arriving
            ),
            isFinalLeg: true
        )
    }
    .padding()
    .background(NavigationSheetTheme.sheetBottomSurface)
}
