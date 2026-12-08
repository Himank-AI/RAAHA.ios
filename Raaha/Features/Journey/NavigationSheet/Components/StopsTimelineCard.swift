import SwiftUI

/// Stop-by-stop timeline for scheduled transit modes (Bus, Metro, Train).
/// Highlights previous, current, and next stops, with optional expansion for 12+ stop lines.
struct StopsTimelineCard: View {
    let leg: JourneyLeg
    var onAdvanceStop: (() -> Void)? = nil

    @State private var showsAllStops = false

    private let railWidth: CGFloat = 30
    private var modeTint: Color { Theme.mode(leg.mode) }

    init(leg: JourneyLeg, onAdvanceStop: (() -> Void)? = nil) {
        self.leg = leg
        self.onAdvanceStop = onAdvanceStop
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let prev = leg.previousStop {
                stopRow(role: String(localized: "Previous Stop"), stop: prev, tone: .passed)
                connector(isTravelled: true)
            }

            if let current = leg.currentStop {
                currentRow(stop: current)
            } else {
                fallbackRow
            }

            if let next = leg.nextStop {
                connector(isTravelled: false)
                stopRow(role: String(localized: "Next Stop"), stop: next, tone: .upcoming)
            }

            if leg.stops.count > 3 {
                Divider()
                    .background(NavigationSheetTheme.divider)
                    .padding(.vertical, NavigationSheetTheme.Spacing.sm)

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        showsAllStops.toggle()
                    }
                } label: {
                    HStack {
                        Text(showsAllStops ? String(localized: "Hide full stop list") : "View all \(leg.stops.count) stops")
                            .font(NavigationSheetTheme.Typography.caption)
                        Spacer()
                        Image(systemName: showsAllStops ? "chevron.up" : "chevron.down")
                            .font(NavigationSheetTheme.Typography.micro)
                    }
                    .foregroundStyle(NavigationSheetTheme.textOnTint)
                    .padding(.horizontal, NavigationSheetTheme.Spacing.xs)
                }
                .buttonStyle(.plain)

                if showsAllStops {
                    ScrollView {
                        VStack(alignment: .leading, spacing: NavigationSheetTheme.Spacing.xs) {
                            ForEach(Array(leg.stops.enumerated()), id: \.element.id) { idx, stop in
                                HStack(spacing: NavigationSheetTheme.Spacing.sm) {
                                    Circle()
                                        .fill(idx <= leg.currentStopIndex ? modeTint : NavigationSheetTheme.divider)
                                        .frame(width: 7, height: 7)
                                    Text(stop.name)
                                        .font(NavigationSheetTheme.Typography.footnote)
                                        .foregroundStyle(idx == leg.currentStopIndex ? NavigationSheetTheme.textPrimary : NavigationSheetTheme.textSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(stop.timeCaption)
                                        .font(NavigationSheetTheme.Typography.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(NavigationSheetTheme.textSecondary)
                                }
                            }
                        }
                        .padding(.top, NavigationSheetTheme.Spacing.sm)
                        .padding(.horizontal, NavigationSheetTheme.Spacing.xs)
                    }
                    .frame(maxHeight: 170)
                }
            }
        }
        .padding(.vertical, NavigationSheetTheme.Spacing.sm + 2)
        .padding(.horizontal, NavigationSheetTheme.Spacing.sm)
        .navigationCard(radius: NavigationSheetTheme.Radius.card)
    }

    private func stopRow(role: String, stop: JourneyStop, tone: JourneyStopStatus) -> some View {
        let isPassed = tone == .passed
        return HStack(spacing: NavigationSheetTheme.Spacing.sm) {
            ZStack {
                if isPassed {
                    Circle()
                        .fill(modeTint)
                        .frame(width: 18, height: 18)
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(NavigationSheetTheme.onAccent)
                } else {
                    Circle()
                        .fill(NavigationSheetTheme.cardSurface)
                        .overlay(Circle().strokeBorder(modeTint, lineWidth: 3))
                        .frame(width: 18, height: 18)
                }
            }
            .frame(width: railWidth)

            VStack(alignment: .leading, spacing: 2) {
                Text(role.uppercased())
                    .font(NavigationSheetTheme.Typography.micro)
                    .tracking(0.6)
                    .foregroundStyle(NavigationSheetTheme.textSecondary)

                Text(stop.name)
                    .font(NavigationSheetTheme.Typography.subtitle)
                    .foregroundStyle(isPassed ? NavigationSheetTheme.textSecondary : NavigationSheetTheme.textPrimary)
                    .lineLimit(2)
            }

            Spacer(minLength: NavigationSheetTheme.Spacing.xs)

            SheetTimeChip(
                text: stop.timeCaption,
                systemImage: isPassed ? "checkmark.circle.fill" : "clock.fill",
                tone: isPassed ? .neutral : .active
            )
        }
        .padding(.horizontal, NavigationSheetTheme.Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    private func currentRow(stop: JourneyStop) -> some View {
        HStack(spacing: NavigationSheetTheme.Spacing.sm) {
            ZStack {
                Circle()
                    .fill(modeTint)
                Image(systemName: leg.mode.navSymbolName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(NavigationSheetTheme.onAccent)
            }
            .frame(width: railWidth, height: railWidth)

            VStack(alignment: .leading, spacing: 2) {
                Text(stop.name)
                    .font(NavigationSheetTheme.Typography.sectionTitle)
                    .foregroundStyle(NavigationSheetTheme.textPrimary)
                    .lineLimit(2)

                HStack(spacing: 5) {
                    LiveDot(color: modeTint, size: 6)
                    Text(stop.timeCaption)
                        .font(NavigationSheetTheme.Typography.caption)
                        .foregroundStyle(NavigationSheetTheme.textOnTint)
                        .monospacedDigit()
                }
            }

            Spacer(minLength: NavigationSheetTheme.Spacing.xs)

            if let onAdvanceStop, leg.stopsRemaining > 0 {
                Button(action: onAdvanceStop) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NavigationSheetTheme.textOnTint)
                        .padding(8)
                        .background(Circle().fill(NavigationSheetTheme.accentTintStrong))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Simulate next stop"))
            }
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
        .accessibilityElement(children: .combine)
    }

    private var fallbackRow: some View {
        HStack(spacing: NavigationSheetTheme.Spacing.sm) {
            ZStack {
                Circle().fill(modeTint.opacity(0.14))
                Image(systemName: leg.mode.navSymbolName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(modeTint)
            }
            .frame(width: railWidth, height: railWidth)

            VStack(alignment: .leading, spacing: 2) {
                Text(leg.from)
                    .font(NavigationSheetTheme.Typography.subtitle)
                    .foregroundStyle(NavigationSheetTheme.textPrimary)
                Text("Heading to \(leg.to)")
                    .font(NavigationSheetTheme.Typography.caption)
                    .foregroundStyle(NavigationSheetTheme.textSecondary)
            }
            Spacer()
        }
        .padding(.horizontal, NavigationSheetTheme.Spacing.xs)
    }

    private func connector(isTravelled: Bool) -> some View {
        HStack(spacing: 0) {
            Group {
                if isTravelled {
                    Capsule()
                        .fill(modeTint.opacity(0.75))
                        .frame(width: 3, height: 14)
                } else {
                    StopTimelineLine()
                        .stroke(
                            modeTint.opacity(0.55),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 4])
                        )
                        .frame(width: 3, height: 14)
                }
            }
            .frame(width: railWidth)
            Spacer()
        }
        .padding(.horizontal, NavigationSheetTheme.Spacing.xs)
    }
}

private struct StopTimelineLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}

#Preview("Stops Timeline Card") {
    StopsTimelineCard(
        leg: JourneyLeg(
            id: "train1",
            mode: .train,
            from: "Potheri",
            to: "Guindy",
            startTime: "10:32 AM",
            endTime: "11:12 AM",
            durationMin: 40,
            distance: "18 km",
            stops: [
                JourneyStop(name: "Potheri", timeCaption: "Departed 10:32 AM", status: .passed),
                JourneyStop(name: "Guduvancheri", timeCaption: "Arriving now", status: .current),
                JourneyStop(name: "Urappakkam", timeCaption: "in 4 min", status: .upcoming),
                JourneyStop(name: "Tambaram", timeCaption: "in 14 min", status: .upcoming),
                JourneyStop(name: "Guindy", timeCaption: "in 40 min", status: .upcoming)
            ],
            currentStopIndex: 1
        )
    )
    .padding()
    .background(NavigationSheetTheme.sheetBottomSurface)
}
