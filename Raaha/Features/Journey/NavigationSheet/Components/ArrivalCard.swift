import SwiftUI

/// Reassurance & arrival card displayed on final-leg progress or journey completion.
struct ArrivalCard: View {
    let estimatedArrival: String
    var isCompleted: Bool = false
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isGlowing = false

    init(
        estimatedArrival: String,
        isCompleted: Bool = false,
        action: @escaping () -> Void
    ) {
        self.estimatedArrival = estimatedArrival
        self.isCompleted = isCompleted
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: NavigationSheetTheme.Spacing.md) {
                badge

                VStack(alignment: .leading, spacing: 2) {
                    Text(isCompleted ? String(localized: "You've arrived") : String(localized: "You're on your way!"))
                        .font(NavigationSheetTheme.Typography.sectionTitle)
                        .foregroundStyle(NavigationSheetTheme.textPrimary)

                    Text(isCompleted ? String(localized: "Tap to view your trip summary") : String(localized: "Reach your destination soon"))
                        .font(NavigationSheetTheme.Typography.footnote)
                        .foregroundStyle(NavigationSheetTheme.textSecondary)

                    Divider()
                        .background(NavigationSheetTheme.divider)
                        .padding(.vertical, NavigationSheetTheme.Spacing.xs)

                    HStack(spacing: 5) {
                        Image(systemName: "mappin.circle.fill")
                            .font(NavigationSheetTheme.Typography.micro)
                            .foregroundStyle(NavigationSheetTheme.semanticSuccess)
                        Text(String(localized: "Estimated Arrival"))
                            .font(NavigationSheetTheme.Typography.caption)
                            .foregroundStyle(NavigationSheetTheme.textSecondary)
                    }

                    Text(estimatedArrival)
                        .font(NavigationSheetTheme.Typography.heroMode)
                        .foregroundStyle(NavigationSheetTheme.textPrimary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(NavigationSheetTheme.Spacing.md)
            .background(
                LinearGradient(
                    colors: [
                        NavigationSheetTheme.semanticSuccessTint.opacity(0.65),
                        NavigationSheetTheme.cardSurface
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .navigationCard(radius: NavigationSheetTheme.Radius.card)
        }
        .buttonStyle(NavigationPressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(isCompleted ? "You've arrived" : "You're on your way"), Estimated Arrival \(estimatedArrival)")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                isGlowing = true
            }
        }
    }

    private var badge: some View {
        ZStack {
            Circle()
                .fill(NavigationSheetTheme.semanticSuccess.opacity(0.12))
                .frame(width: 72, height: 72)
                .scaleEffect(isGlowing ? 1.06 : 0.96)

            Circle()
                .fill(NavigationSheetTheme.semanticSuccess)
                .frame(width: 44, height: 44)

            Image(systemName: "checkmark")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(NavigationSheetTheme.onAccent)
        }
        .frame(width: 72, height: 72)
        .accessibilityHidden(true)
    }
}

#Preview("Arrival Card") {
    VStack(spacing: 12) {
        ArrivalCard(estimatedArrival: "10:13 AM", action: {})
        ArrivalCard(estimatedArrival: "10:13 AM", isCompleted: true, action: {})
    }
    .padding()
    .background(NavigationSheetTheme.sheetBottomSurface)
}
