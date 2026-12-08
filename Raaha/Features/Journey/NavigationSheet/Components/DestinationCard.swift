import SwiftUI

/// Final destination card shown when there is no next leg (or as the next element during the final walk).
struct DestinationCard: View {
    let destination: String
    let arrivalTime: String
    var isCompleted: Bool = false
    let action: () -> Void

    init(
        destination: String,
        arrivalTime: String,
        isCompleted: Bool = false,
        action: @escaping () -> Void
    ) {
        self.destination = destination
        self.arrivalTime = arrivalTime
        self.isCompleted = isCompleted
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: NavigationSheetTheme.Spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.badge, style: .continuous)
                        .fill(isCompleted ? NavigationSheetTheme.semanticSuccessTint : NavigationSheetTheme.accentTint)
                        .frame(width: 48, height: 48)
                        .overlay(
                            RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.badge, style: .continuous)
                                .strokeBorder(
                                    (isCompleted ? NavigationSheetTheme.semanticSuccess : NavigationSheetTheme.accent).opacity(0.28),
                                    lineWidth: NavigationSheetTheme.Border.hairline
                                )
                        )

                    Image(systemName: isCompleted ? "checkmark.seal.fill" : "flag.checkered")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(isCompleted ? NavigationSheetTheme.semanticSuccess : NavigationSheetTheme.accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(isCompleted ? String(localized: "You've arrived") : String(localized: "Destination"))
                        .font(NavigationSheetTheme.Typography.caption)
                        .foregroundStyle(isCompleted ? NavigationSheetTheme.semanticSuccess : NavigationSheetTheme.textOnTint)

                    Text(destination)
                        .font(NavigationSheetTheme.Typography.sectionTitle)
                        .foregroundStyle(NavigationSheetTheme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Text("Estimated Arrival · \(arrivalTime)")
                        .font(NavigationSheetTheme.Typography.footnote)
                        .foregroundStyle(NavigationSheetTheme.textSecondary)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(NavigationSheetTheme.Typography.caption)
                    .foregroundStyle(NavigationSheetTheme.textSecondary)
            }
            .padding(NavigationSheetTheme.Spacing.md)
            .navigationCard(radius: NavigationSheetTheme.Radius.card)
        }
        .buttonStyle(NavigationPressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Destination \(destination), Estimated Arrival \(arrivalTime)")
    }
}

#Preview("Destination Card") {
    VStack(spacing: 12) {
        DestinationCard(destination: "Phoenix Mall, Velachery", arrivalTime: "11:03 AM", action: {})
        DestinationCard(destination: "Phoenix Mall, Velachery", arrivalTime: "11:03 AM", isCompleted: true, action: {})
    }
    .padding()
    .background(NavigationSheetTheme.sheetBottomSurface)
}
