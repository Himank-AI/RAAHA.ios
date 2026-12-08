import SwiftUI

/// Mode-adaptive progress track supporting `.path` (walk footsteps), `.road` (auto/cab/bike lane), and `.stops` (bus/metro/train stops).
struct LegProgressView: View {
    let leg: JourneyLeg

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animatedProgress: Double = 0

    private let trackHeight: CGFloat = 24

    init(leg: JourneyLeg) {
        self.leg = leg
    }

    var body: some View {
        Group {
            switch leg.mode.progressStyle {
            case .path:
                pathProgress
            case .road:
                roadProgress
            case .stops:
                stopsProgress
            }
        }
        .onAppear {
            updateProgress(leg.progressFraction)
        }
        .onChange(of: leg.progressFraction) { _, newValue in
            updateProgress(newValue)
        }
    }

    private var modeTint: Color {
        Theme.mode(leg.mode)
    }

    private func updateProgress(_ target: Double) {
        if reduceMotion {
            animatedProgress = target
        } else {
            withAnimation(.spring(response: 0.65, dampingFraction: 0.85)) {
                animatedProgress = target
            }
        }
    }

    // MARK: - .path (Walk footsteps)

    private var pathProgress: some View {
        let pct = Int((leg.progressFraction * 100).rounded())
        return VStack(spacing: NavigationSheetTheme.Spacing.xxs + 2) {
            HStack(spacing: NavigationSheetTheme.Spacing.xs) {
                GeometryReader { geo in
                    let w = geo.size.width
                    let stepPitch: CGFloat = 11
                    let count = max(Int(w / stepPitch), 4)
                    let puckSize: CGFloat = 22
                    let puckX = min(max(w * animatedProgress - puckSize / 2, 0), max(w - puckSize, 0))

                    ZStack(alignment: .leading) {
                        HStack(spacing: 0) {
                            ForEach(0..<count, id: \.self) { index in
                                let fraction = (Double(index) + 0.5) / Double(count)
                                let isWalked = fraction <= animatedProgress
                                Capsule()
                                    .fill(isWalked ? modeTint : NavigationSheetTheme.divider)
                                    .frame(width: 4, height: 6.5)
                                    .rotationEffect(.degrees(90 + (index.isMultiple(of: 2) ? -12 : 12)))
                                    .offset(y: index.isMultiple(of: 2) ? -2 : 2)
                                    .frame(maxWidth: .infinity)
                            }
                        }

                        puckBadge(symbol: "figure.walk", size: puckSize)
                            .offset(x: puckX)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: trackHeight)

                finishBadge
            }

            HStack {
                Text("\(pct)% walked")
                    .foregroundStyle(NavigationSheetTheme.textOnTint)
                    .contentTransition(.numericText())
                Spacer()
                Text("\(leg.remainingDistance) to go")
                    .foregroundStyle(NavigationSheetTheme.textSecondary)
            }
            .font(NavigationSheetTheme.Typography.caption)
            .monospacedDigit()
        }
    }

    // MARK: - .road (Auto / Cab / Bike)

    private var roadProgress: some View {
        let pct = Int((leg.progressFraction * 100).rounded())
        return VStack(spacing: NavigationSheetTheme.Spacing.xxs + 2) {
            HStack(spacing: NavigationSheetTheme.Spacing.xs) {
                GeometryReader { geo in
                    let w = geo.size.width
                    let puckSize: CGFloat = 22
                    let puckX = min(max(w * animatedProgress - puckSize / 2, 0), max(w - puckSize, 0))

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(NavigationSheetTheme.neutralSurface)
                            .frame(height: 8)
                        Capsule()
                            .fill(modeTint)
                            .frame(width: max(w * animatedProgress, 10), height: 8)

                        RoadDashLine()
                            .stroke(
                                NavigationSheetTheme.onAccent.opacity(0.78),
                                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 5])
                            )
                            .frame(height: 2)
                            .padding(.horizontal, 4)

                        puckBadge(symbol: leg.mode.navSymbolName, size: puckSize)
                            .offset(x: puckX)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: trackHeight)

                finishBadge
            }

            HStack {
                Text("\(pct)% travelled")
                    .foregroundStyle(NavigationSheetTheme.textOnTint)
                    .contentTransition(.numericText())
                Spacer()
                Text("\(leg.remainingDistance) to go")
                    .foregroundStyle(NavigationSheetTheme.textSecondary)
            }
            .font(NavigationSheetTheme.Typography.caption)
            .monospacedDigit()
        }
    }

    // MARK: - .stops (Bus / Metro / Train)

    private var stopsProgress: some View {
        let total = max(leg.stops.count, 2)
        let remaining = leg.stops.isEmpty ? max(total - 1, 0) : leg.stopsRemaining
        let stationProgress = leg.stops.isEmpty
            ? animatedProgress
            : Double(min(leg.currentStopIndex + 1, total)) / Double(total)

        return VStack(alignment: .leading, spacing: NavigationSheetTheme.Spacing.xxs + 2) {
            HStack(spacing: NavigationSheetTheme.Spacing.xs) {
                GeometryReader { geo in
                    let w = geo.size.width
                    let puckSize: CGFloat = 22
                    let clampedProgress = min(max(stationProgress, 0.08), 1.0)
                    let puckX = min(max(w * clampedProgress - puckSize / 2, 0), max(w - puckSize, 0))

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(NavigationSheetTheme.neutralSurface)
                            .frame(height: 4)

                        Capsule()
                            .fill(modeTint)
                            .frame(width: max(w * clampedProgress, 8), height: 4)

                        ForEach(0..<min(total, 14), id: \.self) { idx in
                            let pos = CGFloat(idx + 1) / CGFloat(min(total, 14) + 1)
                            let passed = Double(pos) <= clampedProgress + 0.01
                            Circle()
                                .fill(passed ? modeTint : NavigationSheetTheme.cardSurface)
                                .overlay(
                                    Circle()
                                        .strokeBorder(modeTint.opacity(passed ? 1 : 0.45), lineWidth: 1.5)
                                )
                                .frame(width: 7, height: 7)
                                .offset(x: w * pos - 3.5)
                        }

                        puckBadge(symbol: leg.mode.navSymbolName, size: puckSize)
                            .offset(x: puckX)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: trackHeight)

                finishBadge
            }

            HStack {
                Text(
                    remaining == 0
                        ? String(localized: "Arriving at destination stop")
                        : "\(remaining) \(remaining == 1 ? String(localized: "stop") : String(localized: "stops")) remaining"
                )
                .foregroundStyle(remaining == 0 ? NavigationSheetTheme.semanticSuccess : NavigationSheetTheme.textOnTint)
                .contentTransition(.numericText())

                Spacer()

                Text(leg.distance)
                    .foregroundStyle(NavigationSheetTheme.textSecondary)
            }
            .font(NavigationSheetTheme.Typography.caption)
            .monospacedDigit()
        }
    }

    // MARK: - Subviews

    private func puckBadge(symbol: String, size: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(NavigationSheetTheme.cardSurface)
            Circle()
                .strokeBorder(modeTint, lineWidth: 2)
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(modeTint)
        }
        .frame(width: size, height: size)
        .shadow(color: NavigationSheetTheme.cardShadow, radius: 3, x: 0, y: 1)
    }

    private var finishBadge: some View {
        Image(systemName: "flag.checkered")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(NavigationSheetTheme.textPrimary)
            .frame(width: 22, height: 22)
            .background(Circle().fill(NavigationSheetTheme.neutralSurface))
            .overlay(Circle().strokeBorder(NavigationSheetTheme.divider, lineWidth: 1))
    }
}

private struct RoadDashLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

#Preview("Leg Progress Styles") {
    VStack(spacing: 20) {
        LegProgressView(leg: JourneyLeg(id: "p", mode: .walk, from: "A", to: "B", startTime: "10:00", endTime: "10:02", durationMin: 2, distance: "180 m", remainingDistance: "110 m", progressFraction: 0.38))
        LegProgressView(leg: JourneyLeg(id: "r", mode: .auto, from: "A", to: "B", startTime: "10:00", endTime: "10:15", durationMin: 15, distance: "4.2 km", remainingDistance: "2.4 km", progressFraction: 0.43))
        LegProgressView(leg: JourneyLeg(id: "s", mode: .train, from: "A", to: "B", startTime: "10:00", endTime: "10:40", durationMin: 40, distance: "18 km", stops: [
            JourneyStop(name: "Potheri", timeCaption: "Departed 10:32 AM", status: .passed),
            JourneyStop(name: "Guduvancheri", timeCaption: "Arriving now", status: .current),
            JourneyStop(name: "Urappakkam", timeCaption: "in 4 min", status: .upcoming),
            JourneyStop(name: "Guindy", timeCaption: "in 34 min", status: .upcoming)
        ], currentStopIndex: 1))
    }
    .padding()
    .navigationCard()
    .padding()
    .background(NavigationSheetTheme.sheetBottomSurface)
}
