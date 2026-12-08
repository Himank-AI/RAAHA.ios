import SwiftUI

/// Lightweight, image-free row displayed whenever the immediately upcoming leg is a walk.
/// Optionally surfaces the following vehicle leg (`Then Train at 10:32 AM`) so riders know what awaits after the walk.
struct UpNextWalkRow: View {
    let walkLeg: JourneyLeg
    let followingVehicle: JourneyLeg?
    let action: () -> Void

    init(
        walkLeg: JourneyLeg,
        followingVehicle: JourneyLeg? = nil,
        action: @escaping () -> Void
    ) {
        self.walkLeg = walkLeg
        self.followingVehicle = followingVehicle
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: NavigationSheetTheme.Spacing.sm) {
                Image(systemName: "figure.walk")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.mode(.walk))
                    .frame(width: 38, height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.badge - 2, style: .continuous)
                            .fill(Theme.mode(.walk).opacity(0.14))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.badge - 2, style: .continuous)
                            .strokeBorder(Theme.mode(.walk).opacity(0.28), lineWidth: NavigationSheetTheme.Border.hairline)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("Then walk \(walkLeg.distance) to \(walkLeg.to) · \(walkLeg.durationMin) min")
                        .font(NavigationSheetTheme.Typography.subtitle)
                        .foregroundStyle(NavigationSheetTheme.textPrimary)
                        .monospacedDigit()
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if let vehicle = followingVehicle, vehicle.mode.isTransfer {
                        Text("Then \(vehicle.headlineTitle) at \(vehicle.boardAtTime ?? vehicle.startTime)")
                            .font(NavigationSheetTheme.Typography.caption)
                            .foregroundStyle(NavigationSheetTheme.textOnTint)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(NavigationSheetTheme.Typography.caption)
                    .foregroundStyle(NavigationSheetTheme.textSecondary)
            }
            .padding(.horizontal, NavigationSheetTheme.Spacing.md)
            .padding(.vertical, NavigationSheetTheme.Spacing.sm + 2)
            .background(
                RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.subcard, style: .continuous)
                    .fill(NavigationSheetTheme.neutralSurface.opacity(0.9))
            )
            .overlay(
                RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.subcard, style: .continuous)
                    .strokeBorder(NavigationSheetTheme.divider, lineWidth: NavigationSheetTheme.Border.hairline)
            )
        }
        .buttonStyle(NavigationPressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "Switches to the walking leg"))
    }
}

#Preview("Up Next Walk Row") {
    VStack(spacing: 12) {
        UpNextWalkRow(
            walkLeg: JourneyLeg(
                id: "w1",
                mode: .walk,
                from: "Guindy Gate",
                to: "Potheri Railway Station",
                startTime: "10:28 AM",
                endTime: "10:32 AM",
                durationMin: 4,
                distance: "300 m"
            ),
            followingVehicle: JourneyLeg(
                id: "t1",
                mode: .train,
                from: "Potheri Railway Station",
                to: "Guindy Railway Station",
                startTime: "10:32 AM",
                endTime: "11:12 AM",
                durationMin: 40,
                distance: "18 km"
            ),
            action: {}
        )

        UpNextWalkRow(
            walkLeg: JourneyLeg(
                id: "w2",
                mode: .walk,
                from: "Guru Nanak College",
                to: "Phoenix Mall, Velachery",
                startTime: "11:10 AM",
                endTime: "11:16 AM",
                durationMin: 6,
                distance: "400 m"
            ),
            followingVehicle: nil,
            action: {}
        )
    }
    .padding()
    .background(NavigationSheetTheme.sheetBottomSurface)
}
