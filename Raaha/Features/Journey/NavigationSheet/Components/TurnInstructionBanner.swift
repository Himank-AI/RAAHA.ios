import SwiftUI

/// Compact turn guidance banner pinned over the map (outside the bottom sheet).
struct TurnInstructionBanner: View {
    let instruction: TurnInstruction

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isNudging = false

    init(instruction: TurnInstruction) {
        self.instruction = instruction
    }

    var body: some View {
        HStack(spacing: NavigationSheetTheme.Spacing.sm) {
            Image(systemName: instruction.symbolName)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(NavigationSheetTheme.onAccent)
                .offset(y: isNudging ? -1.5 : 1)
                .frame(width: 34, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: NavigationSheetTheme.Radius.badge - 4, style: .continuous)
                        .fill(NavigationSheetTheme.accent)
                )

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(instruction.phrase)
                        .foregroundStyle(NavigationSheetTheme.textPrimary)
                    Text(instruction.distanceText)
                        .foregroundStyle(NavigationSheetTheme.textOnTint)
                        .fontWeight(.bold)
                        .monospacedDigit()
                }
                .font(NavigationSheetTheme.Typography.sectionTitle)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

                if let hint = instruction.detailHint {
                    Text(hint)
                        .font(NavigationSheetTheme.Typography.micro)
                        .foregroundStyle(NavigationSheetTheme.textSecondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.leading, 5)
        .padding(.trailing, NavigationSheetTheme.Spacing.md)
        .padding(.vertical, 5)
        .navigationCard(radius: NavigationSheetTheme.Radius.subcard)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(instruction.phrase) \(instruction.distanceText)")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                isNudging = true
            }
        }
    }
}

#Preview("Turn Banner") {
    TurnInstructionBanner(
        instruction: TurnInstruction(
            symbolName: "arrow.up",
            phrase: "Straight for",
            distanceText: "80 m",
            detailHint: "Toward Potheri Railway Station"
        )
    )
    .padding()
    .background(NavigationSheetTheme.sheetBottomSurface)
}
