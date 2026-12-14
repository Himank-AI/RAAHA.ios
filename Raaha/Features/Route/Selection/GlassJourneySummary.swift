import SwiftUI

struct GlassJourneySummary: View {
    let option: RouteOption
    let origin: String
    let destination: String
    var namespace: Namespace.ID
    var ownsGeometry: Bool
    let onExpand: () -> Void
    let onConfirm: () -> Void
    var drag: AnyGesture<DragGesture.Value>? = nil

    private var transferCount: Int { max(option.chain.count - 1, 0) }

    private var transferText: String {
        transferCount == 1 ? "1 transfer" : "\(transferCount) transfers"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topSection
                .padding(.bottom, 14)

            middleSection
                .padding(.bottom, 16)

            Button(action: onConfirm) {
                Text("Confirm \(option.kind.title) Route")
            }
            .buttonStyle(.pillLight)
            .accessibilityHint("Navigates to the step-by-step route details")
            .padding(.top, 2)
        }
        .padding(.horizontal, 18)
        .padding(.top, 4)
        .padding(.bottom, 16)
        .modifier(RouteMatchedGeometry(active: ownsGeometry, namespace: namespace))
        .accessibilityElement(children: .contain)
    }

    // MARK: - Top: badge + duration / cost

    private var topSection: some View {
        HStack(alignment: .center, spacing: 12) {
            RouteBadge(kind: option.kind)

            Spacer(minLength: 10)

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(option.minutes) min")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                Text(option.fareText)
                    .font(.raahaSubheadlineMedium)
                    .foregroundStyle(Theme.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(option.minutes) minutes, \(option.fareText)")
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onExpand)
        .optionalDrag(drag)
        .accessibilityElement(children: .contain)
        .accessibilityHint("Expands all route options")
        .accessibilityAction(named: Text("Show all routes"), onExpand)
    }

    // MARK: - Middle: endpoints + modes / transfers

    private var middleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "circle.fill")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(Theme.accentMuted)
                    .accessibilityHidden(true)

                Text(origin)
                    .font(.raahaSubheadlineMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Image(systemName: "arrow.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)

                IconPin(size: 13)
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)

                Text(destination)
                    .font(.raahaSubheadlineMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(origin) to \(destination)")

            HStack(alignment: .center, spacing: 12) {
                RouteModeChain(modes: option.chain, diameter: 28)
                    .layoutPriority(1)

                Spacer(minLength: 8)

                Text(transferText)
                    .font(.raahaFootnoteSemibold)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(Theme.surfaceElevated.opacity(0.9))
                            .overlay(Capsule().stroke(Theme.border, lineWidth: 0.8))
                    )
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onExpand)
        .optionalDrag(drag)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(option.chain.map(\.title).joined(separator: ", ")), \(transferText)")
        .accessibilityHint("Expands all route options")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text("Show all routes"), onExpand)
    }
}

struct MinimizedJourneyBar: View {
    let option: RouteOption
    let onExpand: () -> Void
    var drag: AnyGesture<DragGesture.Value>? = nil

    var body: some View {
        HStack(spacing: 8) {
            Text(option.kind.title)
                .font(.raahaFootnoteSemibold)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Text("·")
                .foregroundStyle(Theme.textSecondary)
            Text("\(option.minutes) min")
                .font(.raahaFootnote)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(option.fareText)
                .font(.raahaFootnoteSemibold)
                .foregroundStyle(Theme.textPrimary)
            Image(systemName: "chevron.up")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.accentMuted)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .contentShape(Rectangle())
        .onTapGesture(perform: onExpand)
        .optionalDrag(drag)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(option.kind.title), \(option.minutes) minutes, \(option.fareText)")
        .accessibilityHint("Shows the journey summary")
        .accessibilityAddTraits(.isButton)
    }
}

private extension View {
    @ViewBuilder
    func optionalDrag(_ drag: AnyGesture<DragGesture.Value>?) -> some View {
        if let drag {
            self.gesture(drag)
        } else {
            self
        }
    }
}
