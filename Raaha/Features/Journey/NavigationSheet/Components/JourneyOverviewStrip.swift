import SwiftUI

/// Compact multimodal stepper: vehicle legs display thumbnails, walk legs render as small `figure.walk` dot connectors.
/// Tapping expands the full itinerary so riders can review or jump to any leg.
struct JourneyOverviewStrip: View {
    let legs: [JourneyLeg]
    let currentIndex: Int
    @Binding var isExpanded: Bool
    let totalRemainingMinutes: Int
    let estimatedArrival: String
    let onSelectLeg: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        legs: [JourneyLeg],
        currentIndex: Int,
        isExpanded: Binding<Bool>,
        totalRemainingMinutes: Int,
        estimatedArrival: String,
        onSelectLeg: @escaping (Int) -> Void
    ) {
        self.legs = legs
        self.currentIndex = currentIndex
        self._isExpanded = isExpanded
        self.totalRemainingMinutes = totalRemainingMinutes
        self.estimatedArrival = estimatedArrival
        self.onSelectLeg = onSelectLeg
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NavigationSheetTheme.Spacing.sm) {
            Button {
                let anim: Animation = reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.34, dampingFraction: 0.84)
                withAnimation(anim) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: NavigationSheetTheme.Spacing.sm) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(legs.enumerated()), id: \.element.id) { idx, leg in
                                stepItem(leg: leg, index: idx)

                                if idx < legs.count - 1 && leg.mode.isTransfer && legs[idx + 1].mode.isTransfer {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(NavigationSheetTheme.textSecondary.opacity(0.6))
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    Spacer(minLength: NavigationSheetTheme.Spacing.xxs)

                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(totalRemainingMinutes) min left")
                            .font(NavigationSheetTheme.Typography.caption)
                            .foregroundStyle(NavigationSheetTheme.textPrimary)
                        Text("ETA \(estimatedArrival)")
                            .font(NavigationSheetTheme.Typography.micro)
                            .foregroundStyle(NavigationSheetTheme.textSecondary)
                    }
                    .monospacedDigit()

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(NavigationSheetTheme.Typography.micro)
                        .foregroundStyle(NavigationSheetTheme.textSecondary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Journey overview, \(totalRemainingMinutes) minutes left, estimated arrival \(estimatedArrival)")
            .accessibilityHint(String(localized: "Double-tap to toggle full itinerary"))

            if isExpanded {
                Divider()
                    .background(NavigationSheetTheme.divider)

                VStack(spacing: NavigationSheetTheme.Spacing.xs) {
                    ForEach(Array(legs.enumerated()), id: \.element.id) { idx, leg in
                        Button {
                            onSelectLeg(idx)
                        } label: {
                            HStack(spacing: NavigationSheetTheme.Spacing.sm) {
                                if leg.mode.isTransfer {
                                    VehicleArtworkSlot(
                                        mode: leg.mode,
                                        size: CGSize(width: 38, height: 30),
                                        stageCornerRadius: 8,
                                        showsStageBackground: true
                                    )
                                } else {
                                    Image(systemName: "figure.walk")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Theme.mode(.walk))
                                        .frame(width: 38, height: 30)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(Theme.mode(.walk).opacity(0.14))
                                        )
                                }

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(leg.headlineTitle)
                                        .font(NavigationSheetTheme.Typography.footnote)
                                        .foregroundStyle(NavigationSheetTheme.textPrimary)
                                    Text(leg.subtitle)
                                        .font(NavigationSheetTheme.Typography.micro)
                                        .foregroundStyle(NavigationSheetTheme.textSecondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if idx < currentIndex || leg.state == .completed {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 14))
                                        .foregroundStyle(NavigationSheetTheme.semanticSuccess)
                                } else if idx == currentIndex {
                                    LiveDot(color: Theme.mode(leg.mode))
                                } else {
                                    Text("\(leg.durationMin) min")
                                        .font(NavigationSheetTheme.Typography.micro)
                                        .monospacedDigit()
                                        .foregroundStyle(NavigationSheetTheme.textSecondary)
                                }
                            }
                            .padding(.vertical, 4)
                            .padding(.horizontal, NavigationSheetTheme.Spacing.xs)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(idx == currentIndex ? NavigationSheetTheme.accentTint.opacity(0.65) : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, NavigationSheetTheme.Spacing.sm + 2)
        .padding(.vertical, NavigationSheetTheme.Spacing.sm)
        .navigationCard(radius: NavigationSheetTheme.Radius.subcard)
    }

    @ViewBuilder
    private func stepItem(leg: JourneyLeg, index: Int) -> some View {
        let isCurrent = index == currentIndex
        let isCompleted = index < currentIndex || leg.state == .completed

        if leg.mode.isTransfer {
            ZStack(alignment: .topTrailing) {
                VehicleArtworkSlot(
                    mode: leg.mode,
                    size: CGSize(width: 36, height: 28),
                    stageCornerRadius: 9,
                    showsStageBackground: true
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(
                            isCurrent ? Theme.mode(leg.mode) : Color.clear,
                            lineWidth: 1.6
                        )
                )

                if isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(NavigationSheetTheme.semanticSuccess)
                        .background(Circle().fill(NavigationSheetTheme.cardSurface))
                        .offset(x: 3, y: -3)
                }
            }
        } else {
            // Walk legs render as compact figure.walk connector dots (never vehicle thumbnails)
            HStack(spacing: 3) {
                Circle()
                    .fill(isCompleted ? NavigationSheetTheme.semanticSuccess : NavigationSheetTheme.divider)
                    .frame(width: 4, height: 4)
                Image(systemName: "figure.walk")
                    .font(.system(size: 11, weight: isCurrent ? .bold : .semibold))
                    .foregroundStyle(
                        isCurrent ? Theme.mode(.walk) :
                        (isCompleted ? NavigationSheetTheme.semanticSuccess : NavigationSheetTheme.textSecondary)
                    )
                    .frame(width: 22, height: 22)
                    .background(
                        Circle()
                            .fill(isCurrent ? Theme.mode(.walk).opacity(0.14) : NavigationSheetTheme.neutralSurface)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(isCurrent ? Theme.mode(.walk) : Color.clear, lineWidth: 1.2)
                    )
                Circle()
                    .fill(isCompleted ? NavigationSheetTheme.semanticSuccess : NavigationSheetTheme.divider)
                    .frame(width: 4, height: 4)
            }
        }
    }
}

#Preview("Journey Overview Strip") {
    @Previewable @State var expanded = true
    JourneyOverviewStrip(
        legs: [
            JourneyLeg(id: "1", mode: .walk, from: "Home", to: "Potheri", startTime: "10:11 AM", endTime: "10:13 AM", durationMin: 2, distance: "180 m", state: .completed),
            JourneyLeg(id: "2", mode: .train, from: "Potheri", to: "Guindy", startTime: "10:15 AM", endTime: "10:55 AM", durationMin: 40, distance: "18 km", state: .active),
            JourneyLeg(id: "3", mode: .walk, from: "Guindy", to: "Metro", startTime: "10:55 AM", endTime: "10:58 AM", durationMin: 3, distance: "220 m"),
            JourneyLeg(id: "4", mode: .metro, from: "Guindy", to: "Velachery", startTime: "11:00 AM", endTime: "11:12 AM", durationMin: 12, distance: "5.2 km"),
            JourneyLeg(id: "5", mode: .auto, from: "Velachery", to: "Phoenix Mall", startTime: "11:14 AM", endTime: "11:22 AM", durationMin: 8, distance: "2.1 km")
        ],
        currentIndex: 1,
        isExpanded: $expanded,
        totalRemainingMinutes: 46,
        estimatedArrival: "11:22 AM",
        onSelectLeg: { _ in }
    )
    .padding()
    .background(NavigationSheetTheme.sheetBottomSurface)
}
