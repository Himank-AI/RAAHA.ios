import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The journey Live Activity: Dynamic Island (compact, minimal, expanded) and the Lock Screen card.
/// All text arrives pre-formatted in `RaahaJourneyAttributes.ContentState`; this file only lays it out.
struct RaahaJourneyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RaahaJourneyAttributes.self) { context in
            JourneyLockScreenView(state: context.state)
                .activityBackgroundTint(RaahaLivePalette.lockScreenBackground)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(RaahaLiveLinks.journey)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PhaseBadge(state: state, size: 44, corner: 14)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ExpandedTrailing(state: state)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    ExpandedHeadline(state: state)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ExpandedBottom(state: state)
                        .padding(.horizontal, 4)
                        .padding(.top, 4)
                }
            } compactLeading: {
                PhaseBadge(state: state, size: 24, corner: 12)
            } compactTrailing: {
                CompactTrailing(state: state)
            } minimal: {
                PhaseBadge(state: state, size: 24, corner: 12)
            }
            .widgetURL(RaahaLiveLinks.journey)
            .keylineTint(state.badgeFill)
        }
    }
}

// MARK: - Phase styling

extension RaahaJourneyAttributes.ContentState {
    var badgeFill: Color {
        switch phase {
        case .riding: return mode.tint
        case .transfer, .getOffNext: return RaahaLivePalette.warning
        case .missed: return RaahaLivePalette.danger
        case .arrived: return RaahaLivePalette.success
        }
    }

    var badgeGlyphColor: Color {
        phase == .riding ? mode.glyphColor : RaahaLivePalette.ink
    }

    var badgeSymbol: String {
        switch phase {
        case .riding: return mode.symbolName
        case .transfer: return "arrow.left.arrow.right"
        case .getOffNext: return "arrow.down.to.line"
        case .missed: return "exclamationmark.triangle.fill"
        case .arrived: return "checkmark"
        }
    }

    var accentText: Color {
        switch phase {
        case .riding: return mode.textTint
        case .transfer, .getOffNext: return RaahaLivePalette.warningText
        case .missed: return RaahaLivePalette.dangerText
        case .arrived: return RaahaLivePalette.successText
        }
    }
}

// MARK: - Shared pieces

/// Coloured mode (or alert) badge. Round in the compact island, rounded-square when expanded.
private struct PhaseBadge: View {
    let state: RaahaJourneyAttributes.ContentState
    let size: CGFloat
    let corner: CGFloat

    var body: some View {
        Image(systemName: state.badgeSymbol)
            .font(.system(size: size * 0.48, weight: .bold))
            .foregroundStyle(state.badgeGlyphColor)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(state.badgeFill))
            .accessibilityLabel(state.phase == .riding ? state.mode.displayName : state.title)
    }
}

private struct CompactTrailing: View {
    let state: RaahaJourneyAttributes.ContentState

    var body: some View {
        HStack(spacing: 3) {
            if let symbol = state.compactSymbol {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .bold))
            }
            Text(state.compactValue)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(state.accentText)
        .frame(maxWidth: 84, alignment: .trailing)
    }
}

/// Stop-by-stop line for train, metro and bus legs. Long legs are scaled down to at most 10 dots.
private struct StopsTrack: View {
    let count: Int
    let current: Int
    let tint: Color

    private var shown: Int { min(max(count, 2), 10) }
    private var shownCurrent: Int {
        guard count > 1 else { return 0 }
        return Int((Double(current) / Double(count - 1) * Double(shown - 1)).rounded())
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<shown, id: \.self) { index in
                dot(index)
                if index < shown - 1 {
                    Rectangle()
                        .fill(index < shownCurrent ? tint : RaahaLivePalette.track)
                        .frame(height: 2)
                }
            }
        }
        .frame(height: 14)
        .accessibilityElement()
        .accessibilityLabel("Stop \(current + 1) of \(count)")
    }

    @ViewBuilder
    private func dot(_ index: Int) -> some View {
        if index == shown - 1 {
            RoundedRectangle(cornerRadius: 3).fill(RaahaLivePalette.warning).frame(width: 11, height: 11)
        } else if index == shownCurrent {
            Circle().fill(.white).frame(width: 13, height: 13).overlay(Circle().stroke(tint, lineWidth: 3))
        } else {
            Circle().fill(index < shownCurrent ? tint : RaahaLivePalette.track).frame(width: 8, height: 8)
        }
    }
}

private struct LegProgressBar: View {
    let progress: Double
    let tint: Color

    var body: some View {
        ProgressView(value: min(max(progress, 0), 1))
            .progressViewStyle(.linear)
            .tint(tint)
    }
}

// MARK: - Expanded island

private struct ExpandedHeadline: View {
    let state: RaahaJourneyAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(state.title)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(state.phase == .riding ? .white : state.accentText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(state.subtitle)
                .font(.system(size: 13))
                .foregroundStyle(RaahaLivePalette.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ExpandedTrailing: View {
    let state: RaahaJourneyAttributes.ContentState

    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(state.trailingValue)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(state.accentText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(state.trailingCaption)
                .font(.system(size: 12))
                .foregroundStyle(RaahaLivePalette.secondaryText)
                .lineLimit(1)
        }
    }
}

private struct ExpandedBottom: View {
    let state: RaahaJourneyAttributes.ContentState

    var body: some View {
        switch state.phase {
        case .riding, .transfer:
            VStack(alignment: .leading, spacing: 10) {
                (Text("\(state.fromName) → ") + Text(state.toName).bold())
                    .font(.system(size: 13))
                    .foregroundStyle(Color(white: 0.85))
                    .lineLimit(1)
                progress
                nextLine
            }
        case .getOffNext:
            VStack(alignment: .leading, spacing: 8) {
                progress
                if let next = state.nextText {
                    Text("Then: \(next)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.1)))
                }
            }
        case .missed:
            HStack(spacing: 10) {
                Link(destination: RaahaLiveLinks.missedTrain) {
                    Text("See new route")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Capsule().fill(.white))
                }
                Button(intent: DismissMissedAlertIntent()) {
                    Text("I'm on it")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Capsule().fill(Color(white: 0.16)))
                }
                .buttonStyle(.plain)
            }
        case .arrived:
            HStack(spacing: 6) {
                ForEach(Array(state.legModes.enumerated()), id: \.offset) { index, mode in
                    Circle().fill(mode.tint).frame(width: 20, height: 20)
                        .overlay(Image(systemName: mode.symbolName).font(.system(size: 9, weight: .bold)).foregroundStyle(mode.glyphColor))
                    if index < state.legModes.count - 1 {
                        Rectangle().fill(RaahaLivePalette.track).frame(width: 12, height: 2)
                    }
                }
                Text("\(state.legModes.count) legs done")
                    .font(.system(size: 13))
                    .foregroundStyle(Color(white: 0.85))
                    .padding(.leading, 4)
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private var progress: some View {
        if state.stopCount > 1 {
            StopsTrack(count: state.stopCount, current: state.currentStopIndex, tint: state.mode.textTint)
        } else {
            LegProgressBar(progress: state.legProgress, tint: state.mode.textTint)
        }
    }

    private var nextLine: some View {
        Group {
            if let next = state.nextText {
                Text("Next: ").foregroundStyle(RaahaLivePalette.secondaryText)
                    + Text(next).foregroundStyle(.white).bold()
            } else {
                Text("Last leg · ").foregroundStyle(RaahaLivePalette.secondaryText)
                    + Text("arriving \(state.arrivalTime)").foregroundStyle(.white).bold()
            }
        }
        .font(.system(size: 13))
        .lineLimit(1)
    }
}

// MARK: - Lock Screen

private struct JourneyLockScreenView: View {
    let state: RaahaJourneyAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("RAAHA")
                    .font(.system(size: 13, weight: .heavy))
                    .tracking(1.2)
                    .foregroundStyle(RaahaLiveMode.metro.textTint)
                Spacer()
                (Text("Arrive ").foregroundStyle(Color(white: 0.8)) + Text(state.arrivalTime).bold().foregroundStyle(.white))
                    .font(.system(size: 13))
            }

            HStack(spacing: 12) {
                PhaseBadge(state: state, size: 46, corner: 14)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.title)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(state.phase == .riding ? .white : state.accentText)
                        .lineLimit(1)
                    Text(state.subtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(Color(white: 0.78))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(state.trailingValue)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(state.accentText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            JourneyBar(state: state)
                .frame(height: 6)

            if state.phase == .missed {
                Link(destination: RaahaLiveLinks.missedTrain) {
                    Text("See new route")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(Capsule().fill(.white))
                }
            }
        }
        .padding(16)
    }
}

/// Whole journey as one bar: a segment per leg, sized by its duration; the current one fills up.
private struct JourneyBar: View {
    let state: RaahaJourneyAttributes.ContentState

    var body: some View {
        GeometryReader { geo in
            let count = state.legModes.count
            let spacing: CGFloat = 4
            let total = max(state.legMinutes.reduce(0) { $0 + max($1, 1) }, 1)
            let usable = max(geo.size.width - spacing * CGFloat(max(count - 1, 0)), 0)

            HStack(spacing: spacing) {
                ForEach(0..<count, id: \.self) { index in
                    let minutes = index < state.legMinutes.count ? max(state.legMinutes[index], 1) : 1
                    let width = usable * CGFloat(minutes) / CGFloat(total)
                    let fill: Double = state.phase == .arrived || index < state.currentLegIndex
                        ? 1
                        : (index == state.currentLegIndex ? state.legProgress : 0)

                    ZStack(alignment: .leading) {
                        Capsule().fill(RaahaLivePalette.track)
                        Capsule().fill(state.legModes[index].textTint)
                            .frame(width: width * CGFloat(min(max(fill, 0), 1)))
                    }
                    .frame(width: width)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Leg \(state.currentLegIndex + 1) of \(state.legModes.count)")
    }
}

// MARK: - Previews (Xcode canvas: select the RaahaLiveActivity scheme)

private extension RaahaJourneyAttributes {
    static let preview = RaahaJourneyAttributes(originName: "Current Location", destinationName: "Anna Nagar")
}

private extension RaahaJourneyAttributes.ContentState {
    static let walking = Self(
        phase: .riding, mode: .walk,
        title: "Turn left in 80 m", subtitle: "Toward Potheri Railway Station",
        fromName: "Your location", toName: "Potheri Railway Station",
        compactValue: "80 m", compactSymbol: "arrow.turn.up.left",
        trailingValue: "2 min", trailingCaption: "to station",
        legProgress: 0.55, stopCount: 0, currentStopIndex: 0,
        nextText: "Train · board 10:32 AM", arrivalTime: "10:45 AM",
        legModes: [.walk, .train, .auto], legMinutes: [2, 40, 10], currentLegIndex: 0
    )

    static let onTrain = Self(
        phase: .riding, mode: .train,
        title: "Local Train", subtitle: "Towards Guindy",
        fromName: "Potheri", toName: "Guindy",
        compactValue: "5 stops", compactSymbol: nil,
        trailingValue: "5 stops", trailingCaption: "to get off",
        legProgress: 0.3, stopCount: 9, currentStopIndex: 3,
        nextText: "Auto from Guindy · 10 min", arrivalTime: "10:45 AM",
        legModes: [.walk, .train, .auto], legMinutes: [2, 40, 10], currentLegIndex: 1
    )

    static let getOffNext = Self(
        phase: .getOffNext, mode: .train,
        title: "Get off at next stop", subtitle: "Guindy · about 2 min",
        fromName: "Potheri", toName: "Guindy",
        compactValue: "Next stop", compactSymbol: nil,
        trailingValue: "1 stop", trailingCaption: "Guindy",
        legProgress: 0.9, stopCount: 9, currentStopIndex: 7,
        nextText: "Auto to Anna Nagar · 10 min", arrivalTime: "10:45 AM",
        legModes: [.walk, .train, .auto], legMinutes: [2, 40, 10], currentLegIndex: 1
    )

    static let missed = Self(
        phase: .missed, mode: .train,
        title: "Missed your train?", subtitle: "10:32 AM from Potheri has left",
        fromName: "Potheri", toName: "Guindy",
        compactValue: "Missed", compactSymbol: nil,
        trailingValue: "Missed", trailingCaption: "10:32 AM",
        legProgress: 0, stopCount: 9, currentStopIndex: 0,
        nextText: nil, arrivalTime: "10:45 AM",
        legModes: [.walk, .train, .auto], legMinutes: [2, 40, 10], currentLegIndex: 1
    )

    static let arrived = Self(
        phase: .arrived, mode: .auto,
        title: "You've arrived", subtitle: "Anna Nagar · 10:45 AM",
        fromName: "Guindy", toName: "Anna Nagar",
        compactValue: "Arrived", compactSymbol: nil,
        trailingValue: "10:45", trailingCaption: "arrived",
        legProgress: 1, stopCount: 0, currentStopIndex: 0,
        nextText: nil, arrivalTime: "10:45 AM",
        legModes: [.walk, .train, .auto], legMinutes: [2, 40, 10], currentLegIndex: 2
    )
}

#Preview("Expanded", as: .dynamicIsland(.expanded), using: RaahaJourneyAttributes.preview) {
    RaahaJourneyLiveActivity()
} contentStates: {
    RaahaJourneyAttributes.ContentState.walking
    RaahaJourneyAttributes.ContentState.onTrain
    RaahaJourneyAttributes.ContentState.getOffNext
    RaahaJourneyAttributes.ContentState.missed
    RaahaJourneyAttributes.ContentState.arrived
}

#Preview("Compact", as: .dynamicIsland(.compact), using: RaahaJourneyAttributes.preview) {
    RaahaJourneyLiveActivity()
} contentStates: {
    RaahaJourneyAttributes.ContentState.walking
    RaahaJourneyAttributes.ContentState.onTrain
    RaahaJourneyAttributes.ContentState.arrived
}

#Preview("Minimal", as: .dynamicIsland(.minimal), using: RaahaJourneyAttributes.preview) {
    RaahaJourneyLiveActivity()
} contentStates: {
    RaahaJourneyAttributes.ContentState.onTrain
}

#Preview("Lock Screen", as: .content, using: RaahaJourneyAttributes.preview) {
    RaahaJourneyLiveActivity()
} contentStates: {
    RaahaJourneyAttributes.ContentState.onTrain
    RaahaJourneyAttributes.ContentState.missed
}
