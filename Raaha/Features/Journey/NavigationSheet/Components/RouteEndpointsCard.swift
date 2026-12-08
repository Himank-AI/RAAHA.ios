import SwiftUI

/// Displays endpoints for road modes (`Pick up` / `Drop`) and walking legs (`Current Location` -> Walk -> Destination).
struct RouteEndpointsCard: View {
    let leg: JourneyLeg
    var isFinalWalk: Bool = false

    private let railWidth: CGFloat = 28
    private var modeTint: Color { Theme.mode(leg.mode) }

    init(leg: JourneyLeg, isFinalWalk: Bool = false) {
        self.leg = leg
        self.isFinalWalk = isFinalWalk
    }

    var body: some View {
        if leg.mode == .walk {
            walkEndpoints
        } else {
            roadPickupDrop
        }
    }

    // MARK: - Walk Timeline (From -> Walking Now -> Destination)

    private var walkEndpoints: some View {
        VStack(spacing: 0) {
            endpointRow(
                title: leg.from,
                caption: "Start your walk from \(leg.from)",
                isDestination: false
            )
            connector
            activeWalkRow
            connector
            endpointRow(
                title: leg.to,
                caption: isFinalWalk
                    ? "You will reach your destination by \(leg.endTime)"
                    : "Arrive by \(leg.endTime)",
                isDestination: true
            )
        }
        .padding(.vertical, NavigationSheetTheme.Spacing.sm + 2)
        .padding(.horizontal, NavigationSheetTheme.Spacing.sm)
        .navigationCard(radius: NavigationSheetTheme.Radius.card)
    }

    private func endpointRow(title: String, caption: String, isDestination: Bool) -> some View {
        HStack(spacing: NavigationSheetTheme.Spacing.sm) {
            Group {
                if isDestination {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(modeTint)
                } else {
                    Circle()
                        .fill(NavigationSheetTheme.cardSurface)
                        .overlay(Circle().strokeBorder(modeTint, lineWidth: 3.5))
                        .frame(width: 16, height: 16)
                }
            }
            .frame(width: railWidth)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(NavigationSheetTheme.Typography.subtitle)
                    .foregroundStyle(NavigationSheetTheme.textPrimary)
                    .lineLimit(2)

                Text(caption)
                    .font(NavigationSheetTheme.Typography.caption)
                    .foregroundStyle(NavigationSheetTheme.textSecondary)
                    .monospacedDigit()
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, NavigationSheetTheme.Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    private var activeWalkRow: some View {
        HStack(spacing: NavigationSheetTheme.Spacing.sm) {
            Image(systemName: "figure.walk")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(NavigationSheetTheme.onAccent)
                .frame(width: railWidth, height: railWidth)
                .background(Circle().fill(modeTint))

            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "Walking"))
                    .font(NavigationSheetTheme.Typography.subtitle)
                    .foregroundStyle(NavigationSheetTheme.textPrimary)

                Text("\(leg.distance) · \(leg.durationMin) min")
                    .font(NavigationSheetTheme.Typography.caption)
                    .monospacedDigit()
                    .foregroundStyle(NavigationSheetTheme.textSecondary)
            }

            Spacer(minLength: NavigationSheetTheme.Spacing.xs)

            StatusChip(title: String(localized: "Now"), tone: .active, showsLiveDot: true)
        }
        .padding(.horizontal, NavigationSheetTheme.Spacing.xs)
        .padding(.vertical, NavigationSheetTheme.Spacing.sm - 2)
        .background(
            RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.subcard - 2, style: .continuous)
                .fill(NavigationSheetTheme.accentTint.opacity(0.65))
                .overlay(
                    RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.subcard - 2, style: .continuous)
                        .strokeBorder(NavigationSheetTheme.accentTintStrong, lineWidth: NavigationSheetTheme.Border.hairline)
                )
        )
    }

    private var connector: some View {
        HStack(spacing: 0) {
            EndpointLine()
                .stroke(
                    modeTint.opacity(0.45),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 4])
                )
                .frame(width: railWidth, height: 14)
            Spacer()
        }
        .padding(.horizontal, NavigationSheetTheme.Spacing.xs)
    }

    // MARK: - Road Pickup & Drop (Auto / Cab / Bike)

    private var roadPickupDrop: some View {
        VStack(alignment: .leading, spacing: NavigationSheetTheme.Spacing.sm) {
            roadRow(role: String(localized: "Pick up"), place: leg.from) {
                Circle()
                    .fill(NavigationSheetTheme.cardSurface)
                    .overlay(Circle().strokeBorder(modeTint, lineWidth: 4))
                    .frame(width: 15, height: 15)
            }

            Divider()
                .background(NavigationSheetTheme.divider)
                .padding(.leading, railWidth + NavigationSheetTheme.Spacing.sm)

            roadRow(role: String(localized: "Drop"), place: leg.to) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(modeTint)
            }
        }
        .background(alignment: .topLeading) {
            EndpointLine()
                .stroke(
                    modeTint.opacity(0.45),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2.5, 4])
                )
                .frame(width: 2)
                .padding(.top, 20)
                .padding(.bottom, 22)
                .offset(x: railWidth / 2 - 1)
        }
        .padding(.horizontal, NavigationSheetTheme.Spacing.md)
        .padding(.vertical, NavigationSheetTheme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .navigationCard(radius: NavigationSheetTheme.Radius.card)
    }

    private func roadRow<Icon: View>(role: String, place: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(alignment: .top, spacing: NavigationSheetTheme.Spacing.sm) {
            icon()
                .frame(width: railWidth)

            VStack(alignment: .leading, spacing: 2) {
                Text(role)
                    .font(NavigationSheetTheme.Typography.caption)
                    .foregroundStyle(NavigationSheetTheme.textSecondary)

                Text(place)
                    .font(NavigationSheetTheme.Typography.subtitle)
                    .foregroundStyle(NavigationSheetTheme.textPrimary)
                    .lineLimit(2)
                    .truncationMode(.tail)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct EndpointLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}

#Preview("Route Endpoints Card") {
    VStack(spacing: 16) {
        RouteEndpointsCard(
            leg: JourneyLeg(
                id: "w1",
                mode: .walk,
                from: "Current Location",
                to: "Potheri Railway Station",
                startTime: "10:11 AM",
                endTime: "10:13 AM",
                durationMin: 2,
                distance: "180 m"
            ),
            isFinalWalk: true
        )
        RouteEndpointsCard(
            leg: JourneyLeg(
                id: "a1",
                mode: .auto,
                from: "Guindy Railway Station",
                to: "Phoenix Mall, Velachery",
                startTime: "10:37 AM",
                endTime: "10:47 AM",
                durationMin: 10,
                distance: "3.2 km"
            )
        )
    }
    .padding()
    .background(NavigationSheetTheme.sheetBottomSurface)
}
