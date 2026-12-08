import SwiftUI

/// Shared “Not sure where to go?” card. Both Home and Trips open the existing Explore tab.
struct SmartRoutePlannerCard: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            router.explorePath = []
            router.tab = .explore
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Not sure where to go?")
                        .font(.system(size: 18.5, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)

                    Text("Try our Smart Route Planner")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }

                Spacer(minLength: 8)

                SmartRoutePlannerArrow()
            }
            .padding(.leading, 22)
            .padding(.trailing, 16)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: 88)
            .background { SmartRoutePlannerBackground(animated: !reduceMotion) }
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(Theme.divider, lineWidth: 1.1)
            }
            .shadow(color: Color.black.opacity(0.10), radius: 14, y: 6)
        }
        .buttonStyle(SmartRoutePlannerStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Not sure where to go? Try our Smart Route Planner")
        .accessibilityHint("Opens Explore")
    }
}

private struct SmartRoutePressedKey: EnvironmentKey {
    static let defaultValue = false
}

private extension EnvironmentValues {
    var smartRoutePressed: Bool {
        get { self[SmartRoutePressedKey.self] }
        set { self[SmartRoutePressedKey.self] = newValue }
    }
}

private struct SmartRoutePlannerStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.smartRoutePressed, configuration.isPressed)
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.985 : 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }
}

private struct SmartRoutePlannerArrow: View {
    @Environment(\.smartRoutePressed) private var pressed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var highlighted: Bool { pressed && !reduceMotion }

    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.accentEnd.opacity(highlighted ? 0.35 : 0.16))
                .frame(width: 62, height: 62)
                .blur(radius: 8)

            Circle()
                .fill(Theme.surface)
            Circle()
                .stroke(Theme.divider, lineWidth: 1.2)

            Image(systemName: "arrow.right")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.iconTint)
                .offset(x: highlighted ? 3.5 : 0)
        }
        .frame(width: 50, height: 50)
        .scaleEffect(highlighted ? 0.93 : 1)
        .shadow(color: Color.black.opacity(0.10), radius: 8, y: 4)
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.68), value: pressed)
        .accessibilityHidden(true)
    }
}

private struct SmartRoutePlannerBackground: View {
    var animated: Bool

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            ZStack {
                Theme.surfaceElevated
                    .background(.regularMaterial)

                Circle()
                    .fill(Theme.accentEnd.opacity(0.18))
                    .frame(width: 150, height: 150)
                    .blur(radius: 28)
                    .offset(x: w * 0.32, y: -h * 0.15)

                if animated {
                    TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
                        let cycle = context.date.timeIntervalSinceReferenceDate
                            .truncatingRemainder(dividingBy: 8) / 8
                        LinearGradient(
                            colors: [Color.clear, Theme.surface.opacity(0.28), Color.clear],
                            startPoint: UnitPoint(x: cycle * 1.5 - 0.4, y: 0),
                            endPoint: UnitPoint(x: cycle * 1.5 - 0.05, y: 1)
                        )
                    }
                    .allowsHitTesting(false)
                }
            }
        }
    }
}
