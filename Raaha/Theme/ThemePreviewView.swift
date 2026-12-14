#if DEBUG
import SwiftUI

/// DEBUG palette inspector showing every semantic token swatch in Light and Dark mode,
/// its hex string, whether it was derived, and its WCAG contrast ratio against its usual background.
struct ThemePreviewView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerCard

                ForEach(Theme.allTokenSpecs) { spec in
                    tokenRow(spec)
                }
            }
            .padding(16)
        }
        .raahaScreenBackground()
        .navigationTitle("Theme Tokens")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(colorScheme == .dark ? "Deep Indigo — inverted light mode" : "Warm Beige & Indigo (Light Mode)")
                .font(.raahaTitle3)
                .foregroundStyle(Theme.textPrimary)

            Text("WCAG AA target: ≥4.5:1 body text, ≥3.0:1 large text & icons. Derived tokens are marked.")
                .font(.raahaFootnote)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .lightCard(radius: 20)
    }

    private func tokenRow(_ spec: Theme.TokenSpec) -> some View {
        let isDark = colorScheme == .dark
        let hexText = isDark ? spec.darkHexString : spec.lightHexString
        let isDerived = isDark ? spec.isDerivedDark : spec.isDerivedLight
        let ratio = isDark ? spec.darkContrastRatio : spec.lightContrastRatio

        return HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(spec.color)
                .frame(width: 48, height: 48)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Theme.border, lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(spec.name)
                        .font(.raahaHeadline)
                        .foregroundStyle(Theme.textPrimary)

                    if isDerived {
                        Text("DERIVED")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.accentSoft))
                    }
                }

                Text(spec.role)
                    .font(.raahaFootnote)
                    .foregroundStyle(Theme.textSecondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 3) {
                Text(hexText)
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)

                if let ratio {
                    let passesAA = ratio >= 4.5
                    let passesLarge = ratio >= 3.0
                    Text(String(format: "%.2f:1 %@", ratio, passesAA ? "AA" : (passesLarge ? "AA Large" : "Low")))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(passesAA ? Theme.success : (passesLarge ? Theme.warning : Theme.danger))
                }
            }
        }
        .padding(12)
        .lightCard(radius: 18)
    }
}

#Preview("Theme - Light (Warm Beige)") {
    NavigationStack {
        ThemePreviewView()
    }
    .preferredColorScheme(.light)
}

#Preview("Theme - Dark (Deep Indigo)") {
    NavigationStack {
        ThemePreviewView()
    }
    .preferredColorScheme(.dark)
}
#endif
